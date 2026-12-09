// Motor del simulador de torre MDSD. Dart puro (sin Flutter).
//
// Avanza con tick(dt). Nunca llama al TTS: emite Transmision y la pantalla
// decide si la lee, la muestra o toca un sonido.

import 'dart:math';

import 'fraseologia.dart';
import 'mdsd_datos.dart';

// ---------------------------------------------------------------------------
// Geometría y grafo
// ---------------------------------------------------------------------------

class P {
  final double x, y;
  const P(this.x, this.y);
  P operator +(P o) => P(x + o.x, y + o.y);
  P operator -(P o) => P(x - o.x, y - o.y);
  P operator *(double k) => P(x * k, y * k);
  double get largo => sqrt(x * x + y * y);
  double dist(P o) => (this - o).largo;
  @override
  String toString() => '(${x.toStringAsFixed(0)}, ${y.toStringAsFixed(0)})';
}

class Arista {
  final String a, b, calle;
  final int pista;
  final double largo;
  const Arista(this.a, this.b, this.calle, this.pista, this.largo);
}

class Grafo {
  final Map<String, P> nodos = {};
  final Map<String, List<Arista>> ady = {};
  final List<Arista> aristas = [];

  Grafo.mdsd() {
    mdsdNodos.forEach((k, v) => nodos[k] = P(v[0], v[1]));
    for (final e in mdsdAristas) {
      final a = e[0] as String, b = e[1] as String;
      final ar = Arista(a, b, e[2] as String, e[3] as int, nodos[a]!.dist(nodos[b]!));
      aristas.add(ar);
      ady.putIfAbsent(a, () => []).add(ar);
      ady.putIfAbsent(b, () => []).add(Arista(b, a, ar.calle, ar.pista, ar.largo));
    }
  }

  Arista? arista(String a, String b) {
    for (final e in ady[a] ?? const <Arista>[]) {
      if (e.b == b) return e;
    }
    return null;
  }

  /// Dijkstra por capas. Las calles [dictadas] se recorren en ese orden; antes
  /// de la primera y después de la última vale cualquier calle. Por la pista
  /// solo se rueda si se dicta 'RWY' o con [permitirPista]. [sinVolverA]
  /// impide que el primer paso sea devolverse.
  List<String>? ruta(
    String desde,
    String hasta, {
    List<String> dictadas = const [],
    String? sinVolverA,
    bool permitirPista = false,
    Set<String> cerradas = const {},
  }) {
    final n = dictadas.length;
    final dist = <String, double>{};
    final prev = <String, String>{};
    final abiertos = <String>{};
    // Estado: nodo, capa (calles dictadas ya tomadas) y nodo del que viene,
    // para que nunca se devuelva por donde venía.
    String clave(String nodo, int capa, String de) => '$nodo|$capa|$de';
    final ini = clave(desde, 0, sinVolverA ?? '');
    dist[ini] = 0;
    abiertos.add(ini);
    while (abiertos.isNotEmpty) {
      String? u;
      var du = double.infinity;
      for (final k in abiertos) {
        if (dist[k]! < du) {
          du = dist[k]!;
          u = k;
        }
      }
      abiertos.remove(u);
      final partes = u!.split('|');
      final nodo = partes[0];
      final capa = int.parse(partes[1]);
      final de = partes[2];
      if (nodo == hasta && capa == n) {
        final r = <String>[nodo];
        var k = u;
        while (prev.containsKey(k)) {
          k = prev[k]!;
          r.add(k.split('|')[0]);
        }
        return r.reversed.toList();
      }
      for (final e in ady[nodo] ?? const <Arista>[]) {
        if (e.b == de) continue; // sin giros en U
        // Un puesto solo es origen o destino, nunca paso.
        if (e.calle == 'PUESTO' && e.b.startsWith('P_') && e.b != hasta) continue;
        final dictada = dictadas.contains(e.calle);
        if (cerradas.contains(e.calle) && !dictada) continue;
        int? nueva;
        if (capa < n && e.calle == dictadas[capa]) {
          nueva = capa + 1;
        } else if (capa > 0 && e.calle == dictadas[capa - 1]) {
          nueva = capa;
        } else if (e.calle == 'RWY') {
          // Por la pista solo se rueda en el tramo en que se dictó.
          if (!permitirPista) continue;
          nueva = capa;
        } else if (capa == 0 || capa == n) {
          nueva = capa;
        } else if (e.calle == 'PLAT' || e.calle == 'PUESTO') {
          nueva = capa;
        }
        if (nueva == null) continue;
        final k = clave(e.b, nueva, nodo);
        final d = du + e.largo;
        if (d < (dist[k] ?? double.infinity)) {
          dist[k] = d;
          prev[k] = u;
          abiertos.add(k);
        }
      }
    }
    return null;
  }
}

// ---------------------------------------------------------------------------
// Pistas
// ---------------------------------------------------------------------------

class SalidaPista {
  final String calle;
  final double s; // distancia desde el umbral
  final List<String> rutaLibrar; // del nodo de pista al punto ya libre
  const SalidaPista(this.calle, this.s, this.rutaLibrar);
}

/// Una pista en un sentido.
class Pista {
  final String nombre;
  final P umbral;
  final P dir; // vector unitario del sentido de aterrizaje/despegue
  final double largo;
  final List<SalidaPista> salidas; // en el orden en que se encuentran
  final String salidaDefecto; // calle por la que libra el que aterriza
  final String nodoAlinear; // punto de alineación
  final double sAlinear; // s del punto de alineación
  final String nodoFinal; // extremo opuesto
  final String esperaDefecto; // punto de espera habitual de las salidas
  final double velAproximacion;
  const Pista({
    required this.nombre,
    required this.umbral,
    required this.dir,
    required this.largo,
    required this.salidas,
    required this.salidaDefecto,
    required this.nodoAlinear,
    required this.sAlinear,
    required this.nodoFinal,
    required this.esperaDefecto,
    required this.velAproximacion,
  });

  P punto(double s) => umbral + dir * s;
  double sDe(P p) => (p.x - umbral.x) * dir.x + (p.y - umbral.y) * dir.y;
  double get angulo => atan2(dir.y, dir.x);
  SalidaPista? salida(String calle) {
    for (final s in salidas) {
      if (s.calle == calle) return s;
    }
    return null;
  }
}

const double nm = 1852.0;
const double distEntrada = 10 * nm;
const double distCortaFinal = 3700;
const double distFrustrada = 900;
const double sToque = 300;
const double velRodaje = 10, velLibrando = 12, velRetroceso = 3, velAlinear = 5, velBacktrack = 15;
const double acelDespegue = 1.6, velRotacion = 78;
const double tiempoDiezMillas = 310; // 10 NM -> pista libre: 5 min 10 s

// ---------------------------------------------------------------------------
// Aviones
// ---------------------------------------------------------------------------

enum Fase {
  enFinal,
  frustrada,
  enPista,
  librando,
  pistaLibre,
  rodandoLlegada,
  estacionado,
  enPuesto,
  retrocediendo,
  listoRodar,
  rodandoSalida,
  puntoEspera,
  alineando,
  alineado,
  despegando,
  enVuelo,
}

const Set<Fase> _enTierraFuera = {
  Fase.enPista,
  Fase.librando,
  Fase.pistaLibre,
  Fase.rodandoLlegada,
  Fase.retrocediendo,
  Fase.listoRodar,
  Fase.rodandoSalida,
  Fase.puntoEspera,
  Fase.alineando,
  Fase.alineado,
  Fase.despegando,
};

class Avion {
  final String id; // JBU1164
  final Aerolinea aerolinea;
  final bool pesada;
  final bool esLlegada;
  final int orden; // prioridad en empates de paso
  Fase fase;
  P pos;
  double rumbo; // ángulo matemático (rad): 0 = este, antihorario
  double vel = 0;
  double altitud = 0; // pies, solo para mostrar
  String puesto; // P13, L4, C12
  Pista pista;

  // Aproximación y pista
  double distFinal = 0;
  double sPista = 0;
  bool autAterrizar = false;
  bool avisoCorta = false;
  bool revisado900 = false;
  String? salidaPedida;
  SalidaPista? salida;
  double giro = 0; // s que faltan del giro de 180°
  double rumboGiro = 0;

  // Rodaje
  List<String> ruta = [];
  int iRuta = 0;
  double dTramo = 0;
  bool mantener = false;
  bool autPista = false;
  bool autDespegar = false;
  String? detrasDe;
  bool tieneRodaje = false;
  List<String> callesRodaje = [];
  bool retrocesoPendiente = false;
  String? nodoEspera; // punto de espera al que va la salida
  bool avisoBloqueo = false;
  String? cara; // 'N' o 'S' tras el retroceso
  String? caraPedida;
  String? nodoAtras; // nodo que queda a la cola: no se devuelve por ahí
  double giroRampa = 0; // s que faltan del giro de 180° en rampa

  // Vuelo
  double tFase = 0;
  bool transferido = false;
  bool fuera = false; // para quitarlo de la lista

  Avion({
    required this.id,
    required this.aerolinea,
    required this.pesada,
    required this.esLlegada,
    required this.orden,
    required this.fase,
    required this.pos,
    required this.rumbo,
    required this.puesto,
    required this.pista,
  });

  String get etiqueta => pesada ? '$id (H)' : id;
  String get nodoActual => ruta.isEmpty ? '' : ruta[min(iRuta, ruta.length - 1)];
}

// ---------------------------------------------------------------------------
// Transmisiones y configuración
// ---------------------------------------------------------------------------

enum Sonido { ninguno, alerta, mareo, completado }

class Transmision {
  final String quien; // indicativo, 'TORRE' o 'SISTEMA'
  final String texto; // lo que se muestra
  final String hablado; // lo que se lee (vacío = no se lee)
  final bool sistema;
  final bool controlador;
  final Sonido sonido;
  final double t;
  const Transmision({
    required this.quien,
    required this.texto,
    this.hablado = '',
    this.sistema = false,
    this.controlador = false,
    this.sonido = Sonido.ninguno,
    this.t = 0,
  });
}

/// Tira de progreso de vuelo.
class Tira {
  final String id; // indicativo
  final bool esLlegada;
  final String tipo; // A320, B763…
  final bool pesada;
  final String origen, destino; // OACI
  final String puesto; // gate
  bool impresa;
  String hora; // HHMM: ETA en llegadas, hora puesta al imprimir en salidas
  Tira({
    required this.id,
    required this.esLlegada,
    required this.tipo,
    required this.pesada,
    required this.origen,
    required this.destino,
    required this.puesto,
    required this.impresa,
    required this.hora,
  });
  String get categoria => pesada ? 'H' : 'M';
}

class _Plan {
  final Tira tira;
  final Aerolinea aerolinea;
  double tSalida;
  _Plan(this.tira, this.aerolinea, this.tSalida);
}

const Map<String, String> tipoPorAerolinea = {
  'DWI': 'B38M', 'JBU': 'A320', 'AAL': 'B738', 'DAL': 'B738', 'UAL': 'B739', 'NKS': 'A320', 'CMP': 'B738', 'AVA': 'A320',
  'SHH': 'E190', 'REA': 'MD82', 'RPB': 'B738', 'FFT': 'A20N', 'IBE': 'A332', 'AEA': 'B789', 'UPS': 'B763', 'AJT': 'B763', 'FDX': 'B763',
};
const Map<String, List<String>> destinosPorAerolinea = {
  'DWI': ['SKBO', 'MMMX', 'SPJC', 'SKRG', 'MGGT', 'SEQM'], 'JBU': ['KJFK', 'KFLL', 'KBOS', 'KMCO', 'KEWR'],
  'AAL': ['KMIA', 'KCLT', 'KPHL'], 'DAL': ['KATL', 'KJFK'], 'UAL': ['KEWR', 'KIAD'], 'NKS': ['KFLL', 'KMCO'],
  'CMP': ['MPTO'], 'AVA': ['SKBO', 'SKRG'], 'SHH': ['TNCC', 'MKJP', 'TNCM', 'TNCA'], 'REA': ['KMIA'],
  'RPB': ['SKBO', 'SKRG'], 'FFT': ['KMCO', 'TJSJ'], 'IBE': ['LEMD'], 'AEA': ['LEMD'],
  'UPS': ['KMIA', 'KSDF'], 'AJT': ['KMIA'], 'FDX': ['KMEM', 'KMIA'],
};

enum Dificultad { facil, normal, dificil }

class AjustesDificultad {
  final double intervaloLlegadas, intervaloSalidas;
  final int maxActivos, maxSalidas, premio;
  const AjustesDificultad(this.intervaloLlegadas, this.intervaloSalidas, this.maxActivos, this.maxSalidas, this.premio);
}

const Map<Dificultad, AjustesDificultad> ajustesDificultad = {
  Dificultad.facil: AjustesDificultad(240, 220, 4, 2, 100),
  Dificultad.normal: AjustesDificultad(170, 150, 6, 3, 150),
  Dificultad.dificil: AjustesDificultad(110, 100, 8, 4, 200),
};

class ConfigTorre {
  final Dificultad dificultad;
  final String pistaEnUso; // '18' o '36'
  final int semilla;
  final bool traficoAutomatico;
  final int horaInicio; // segundos desde medianoche (UTC) al empezar el turno
  const ConfigTorre({
    this.dificultad = Dificultad.facil,
    this.pistaEnUso = '18',
    this.semilla = 0,
    this.traficoAutomatico = true,
    this.horaInicio = 12 * 3600,
  });
}

enum Accion {
  ninguna,
  aterrizar,
  continuarAprox,
  idaAlAire,
  abandonar,
  rodar,
  retroceso,
  mantener,
  continuarRodaje,
  alinear,
  despegar,
  contacte,
  giro180,
}

// ---------------------------------------------------------------------------
// Motor
// ---------------------------------------------------------------------------

class MotorTorre {
  final ConfigTorre config;
  final Grafo grafo = Grafo.mdsd();
  late final Map<String, Pista> pistas;
  late final Pista enUso;
  late final Random _rnd;
  late final AjustesDificultad aj;

  final List<Avion> aviones = [];
  final List<Transmision> _cola = [];
  double tiempo = 0;
  int puntos = 0;
  int faltas = 0;
  int aterrizados = 0;
  int despegados = 0;
  bool terminado = false;
  String motivoFin = '';
  P? posChoque;
  String ultimoError = '';
  double tUltimoError = -100;
  late int vientoDir;
  late int vientoVel;

  double _tLlegada = 5;
  double _tSalida = 25;
  int _orden = 0;
  final Set<String> _reservados = {};
  final List<Tira> tiras = [];
  final List<_Plan> _plan = [];

  /// Minutos del reloj del turno (0–1439).
  int get minutosReloj => ((config.horaInicio + tiempo) ~/ 60) % 1440;
  String _hhmm(int minutos) {
    final m = ((minutos % 1440) + 1440) % 1440;
    return '${(m ~/ 60).toString().padLeft(2, '0')}${(m % 60).toString().padLeft(2, '0')}';
  }

  String get horaTexto => _hhmm(minutosReloj);

  Tira? tira(String id) {
    for (final t in tiras) {
      if (t.id == id) return t;
    }
    return null;
  }

  Tira _crearTira(Aerolinea al, String id, String puesto, bool llegada, {double enSegundos = 0}) {
    final otros = destinosPorAerolinea[al.codigo] ?? const ['KMIA'];
    final otro = otros[_rnd.nextInt(otros.length)];
    final t = Tira(
      id: id,
      esLlegada: llegada,
      tipo: tipoPorAerolinea[al.codigo] ?? (al.pesada ? 'B763' : 'A320'),
      pesada: al.pesada,
      origen: llegada ? otro : 'MDSD',
      destino: llegada ? 'MDSD' : otro,
      puesto: puesto,
      impresa: llegada,
      hora: llegada ? _hhmm(minutosReloj + (enSegundos / 60).round()) : '',
    );
    tiras.add(t);
    return t;
  }

  /// «Imprime» la tira de una salida. La hora (HHMM) debe ser al menos 30
  /// minutos después de la hora actual. Devuelve null si quedó impresa, o el
  /// motivo si no.
  String? imprimirTira(String id, String hhmm) {
    final t = tira(id);
    if (t == null) return 'Esa tira ya no existe.';
    final limpio = hhmm.replaceAll(RegExp(r'[^0-9]'), '');
    if (limpio.length != 4) return 'Escriba la hora con cuatro cifras, por ejemplo ${_hhmm(minutosReloj + 30)}.';
    final h = int.parse(limpio.substring(0, 2)), m = int.parse(limpio.substring(2));
    if (h > 23 || m > 59) return 'Hora no válida.';
    var dif = h * 60 + m - minutosReloj;
    if (dif < -720) dif += 1440; // pasa la medianoche
    if (dif < 30) return 'La hora debe ser al menos 30 minutos después de la actual (${_hhmm(minutosReloj + 30)} o más).';
    t.impresa = true;
    t.hora = limpio;
    return null;
  }

  MotorTorre([this.config = const ConfigTorre()]) {
    _rnd = Random(config.semilla == 0 ? null : config.semilla);
    aj = ajustesDificultad[config.dificultad]!;
    final t18 = grafo.nodos['T18']!, t36 = grafo.nodos['T36']!;
    final largo = t18.dist(t36);
    final d18 = (t36 - t18) * (1 / largo);
    final d36 = d18 * -1;
    double s18(String n) => (grafo.nodos[n]!.x - t18.x) * d18.x + (grafo.nodos[n]!.y - t18.y) * d18.y;
    final sC = s18('R_C'), sD = s18('R_D'), sN = s18('R_N');
    double vel(double sSalida, double largoLibrar) {
      // Calibra la aproximación para que de 10 NM a pista libre pasen 5 min 10 s.
      final rodada = sToque / 70 + (sSalida - sToque) / ((70 + velLibrando) / 2) + largoLibrar / velLibrando;
      return distEntrada / (tiempoDiezMillas - rodada);
    }

    pistas = {
      '18': Pista(
        nombre: '18',
        umbral: t18,
        dir: d18,
        largo: largo,
        salidas: [
          SalidaPista('C', sC, const ['R_C', 'C_H']),
          SalidaPista('D', sD, const ['R_D', 'D_H']),
        ],
        salidaDefecto: 'D',
        nodoAlinear: 'T18', // se posa en el umbral, listo para despegar
        sAlinear: 0,
        nodoFinal: 'T36',
        esperaDefecto: 'A_H',
        velAproximacion: vel(sD, 90),
      ),
      '36': Pista(
        nombre: '36',
        umbral: t36,
        dir: d36,
        largo: largo,
        salidas: [
          SalidaPista('D', largo - sD, const ['R_D', 'D_H']),
          SalidaPista('C', largo - sC, const ['R_C', 'C_H']),
          SalidaPista('A', largo - sN, const ['R_N', 'A_2', 'A_H']),
        ],
        salidaDefecto: 'C',
        nodoAlinear: 'T36',
        sAlinear: 0,
        nodoFinal: 'R_N',
        esperaDefecto: 'D_H',
        velAproximacion: vel(largo - sC, 90),
      ),
    };
    enUso = pistas[config.pistaEnUso] ?? pistas['18']!;
    final base = enUso.nombre == '18' ? 170 : 350;
    vientoDir = ((base + _rnd.nextInt(5) * 10 - 20) % 360);
    if (vientoDir == 0) vientoDir = 360;
    vientoVel = 5 + _rnd.nextInt(9);
    _sistema('Turno iniciado. Pista en uso ${enUso.nombre}. Viento ${vientoDir.toString().padLeft(3, '0')}° a $vientoVel nudos.');
  }

  // ------------------------------------------------------------ utilidades

  List<Transmision> tomarTransmisiones() {
    final r = List<Transmision>.from(_cola);
    _cola.clear();
    return r;
  }

  Iterable<String> get activos => aviones.where((a) => !a.fuera && a.fase != Fase.estacionado).map((a) => a.id);

  Avion? avion(String id) {
    for (final a in aviones) {
      if (a.id == id && !a.fuera) return a;
    }
    return null;
  }

  void _sistema(String texto, {Sonido sonido = Sonido.ninguno}) {
    _cola.add(Transmision(quien: 'SISTEMA', texto: texto, sistema: true, sonido: sonido, t: tiempo));
  }

  void _alerta(String texto) {
    ultimoError = texto;
    tUltimoError = tiempo;
    _sistema(texto, sonido: Sonido.alerta);
  }

  void _falta(String texto) {
    faltas++;
    puntos -= 50;
    ultimoError = 'Falta: $texto (−50)';
    tUltimoError = tiempo;
    _sistema('Falta: $texto (−50)', sonido: Sonido.mareo);
  }

  void _piloto(Avion a, String texto, [String? hablado]) {
    _cola.add(Transmision(quien: a.id, texto: texto, hablado: hablado ?? texto, t: tiempo));
  }

  String _ind(Avion a) => indicativoEscrito(a.id);
  String _indH(Avion a) => indicativoHablado(a.id);

  /// Colación: muestra «texto, JetBlue 1164.» y lee con el número en pares.
  void _colacion(Avion a, String texto, [String? hablado]) {
    _piloto(a, '$texto, ${_ind(a)}.', '${hablado ?? texto}, ${_indH(a)}.');
  }

  String _pistaTxt(Pista p) => 'pista ${p.nombre}';
  String _pistaH(Pista p) => 'pista ${pistaHablada(p.nombre)}';

  bool _puestoOcupado(String puesto, [Avion? excepto]) {
    for (final b in aviones) {
      if (b == excepto || b.fuera || b.puesto != puesto) continue;
      if (b.fase == Fase.enPuesto || b.fase == Fase.estacionado || b.fase == Fase.retrocediendo) return true;
    }
    return false;
  }

  bool _sobrePista(Avion b) {
    switch (b.fase) {
      case Fase.enPista:
      case Fase.alineado:
        return true;
      case Fase.despegando:
        return b.vel < 50;
      case Fase.librando:
      case Fase.alineando:
      case Fase.rodandoSalida:
      case Fase.rodandoLlegada:
        if (b.ruta.length < 2 || b.iRuta >= b.ruta.length - 1) {
          return b.ruta.isNotEmpty && b.ruta.last.startsWith('R_') || (b.ruta.isNotEmpty && b.ruta.last.startsWith('T'));
        }
        final e = grafo.arista(b.ruta[b.iRuta], b.ruta[b.iRuta + 1]);
        return e != null && e.pista == 1;
      default:
        return false;
    }
  }

  bool pistaOcupada([Avion? excepto]) => aviones.any((b) => b != excepto && !b.fuera && _sobrePista(b));

  // ------------------------------------------------------------ tráfico

  String? _puestoLibre(Aerolinea al) {
    final lista = List<String>.from(al.carga ? mdsdPuestosCarga : mdsdPuestosTerminal)..shuffle(_rnd);
    for (final p in lista) {
      if (_reservados.contains(p) || _puestoOcupado(p)) continue;
      return p;
    }
    return null;
  }

  Aerolinea _aerolineaAlAzar() {
    // Arajet y JetBlue pesan más; carga y pesadas, menos.
    final bolsa = <Aerolinea>[];
    for (final a in aerolineas) {
      var peso = 3;
      if (a.codigo == 'DWI' || a.codigo == 'JBU') peso = 7;
      if (a.carga || a.pesada) peso = 1;
      for (var i = 0; i < peso; i++) {
        bolsa.add(a);
      }
    }
    return bolsa[_rnd.nextInt(bolsa.length)];
  }

  String _idNuevo(Aerolinea al) {
    while (true) {
      final n = _rnd.nextBool() ? 100 + _rnd.nextInt(900) : 1000 + _rnd.nextInt(2000);
      final s = '$n';
      // Evita números que se confundan con las pistas o entre sí.
      if (s.contains('18') || s.contains('36')) continue;
      final usados = [...aviones.map((a) => a.id), ...tiras.map((t) => t.id)];
      if (usados.any((x) => x.substring(3) == s || x.substring(3).startsWith(s) || s.startsWith(x.substring(3)))) continue;
      return '${al.codigo}$s';
    }
  }

  Avion? crearLlegada({Aerolinea? aerolinea, String? puesto, double? distancia, String? id}) {
    final al = aerolinea ?? _aerolineaAlAzar();
    final p = puesto ?? _puestoLibre(al);
    if (p == null) return null;
    _reservados.add(p);
    final d = distancia ?? distEntrada;
    final a = Avion(
      id: id ?? _idNuevo(al),
      aerolinea: al,
      pesada: al.pesada,
      esLlegada: true,
      orden: _orden++,
      fase: Fase.enFinal,
      pos: enUso.punto(-d),
      rumbo: enUso.angulo,
      puesto: p,
      pista: enUso,
    )
      ..distFinal = d
      ..vel = enUso.velAproximacion;
    aviones.add(a);
    _crearTira(al, a.id, p, true, enSegundos: d / enUso.velAproximacion);
    _piloto(
      a,
      '$nombreTorre, ${_ind(a)}, en final ${_pistaTxt(enUso)}, posición asignada ${posicionEscrita(p)}.',
      '$nombreTorre, ${_indH(a)}, en final ${_pistaH(enUso)}, posición asignada ${posicionHablada(p)}.',
    );
    return a;
  }

  Avion? crearSalida({Aerolinea? aerolinea, String? puesto, String? id}) {
    final al = aerolinea ?? _aerolineaAlAzar();
    final p = puesto ?? _puestoLibre(al);
    if (p == null) return null;
    _reservados.add(p);
    final pp = grafo.nodos['P_$p']!, pc = grafo.nodos['C_$p']!;
    final a = Avion(
      id: id ?? _idNuevo(al),
      aerolinea: al,
      pesada: al.pesada,
      esLlegada: false,
      orden: _orden++,
      fase: Fase.enPuesto,
      pos: pp,
      rumbo: atan2(pp.y - pc.y, pp.x - pc.x), // nariz hacia el edificio
      puesto: p,
      pista: enUso,
    );
    aviones.add(a);
    if (tira(a.id) == null) _crearTira(al, a.id, p, false);
    _piloto(
      a,
      '$nombreTorre, ${_ind(a)}, en posición ${posicionEscrita(p)}, listos para retroceso y encendido.',
      '$nombreTorre, ${_indH(a)}, en posición ${posicionHablada(p)}, listos para retroceso y encendido.',
    );
    return a;
  }

  void _trafico(double dt) {
    if (!config.traficoAutomatico) return;
    final vivos = aviones.where((a) => !a.fuera && a.fase != Fase.estacionado && a.fase != Fase.enVuelo).toList();
    _tLlegada -= dt;
    if (_tSalida > 0) _tSalida -= dt;
    if (_tLlegada <= 0) {
      if (vivos.length < aj.maxActivos && _separacionFinalOk()) {
        if (crearLlegada() != null) _tLlegada = aj.intervaloLlegadas * (0.85 + _rnd.nextDouble() * 0.3);
      } else {
        _tLlegada = 5;
      }
    }
    // Plan de salidas: sus tiras aparecen en la lista antes de que llamen.
    while (_plan.length < 3) {
      final al = _aerolineaAlAzar();
      final p = _puestoLibre(al);
      if (p == null) break;
      _reservados.add(p);
      final id = _idNuevo(al);
      final base = _plan.isEmpty ? max(tiempo + _tSalida, tiempo + 5) : _plan.last.tSalida;
      final t = _plan.isEmpty ? base : base + aj.intervaloSalidas * (0.85 + _rnd.nextDouble() * 0.3);
      _plan.add(_Plan(_crearTira(al, id, p, false), al, t));
    }
    if (_plan.isNotEmpty && tiempo >= _plan.first.tSalida) {
      final salidas = vivos.where((a) => !a.esLlegada).length;
      if (vivos.length < aj.maxActivos && salidas < aj.maxSalidas) {
        final pl = _plan.removeAt(0);
        crearSalida(aerolinea: pl.aerolinea, puesto: pl.tira.puesto, id: pl.tira.id);
      } else {
        for (final pl in _plan) {
          pl.tSalida += 5;
        }
      }
    }
  }

  bool _separacionFinalOk() {
    final llegando = aviones.where((a) => !a.fuera && (a.fase == Fase.enFinal || a.fase == Fase.enPista || a.fase == Fase.frustrada));
    switch (config.dificultad) {
      case Dificultad.facil:
        return llegando.isEmpty;
      case Dificultad.normal:
        return llegando.every((a) => a.fase == Fase.enPista || (a.fase == Fase.enFinal && a.distFinal <= 2 * nm));
      case Dificultad.dificil:
        return llegando.every((a) => a.fase == Fase.enPista || (a.fase == Fase.enFinal && a.distFinal <= 4 * nm));
    }
  }

  // ------------------------------------------------------------ tick

  void tick(double dt) {
    if (terminado) return;
    var resto = dt;
    while (resto > 1e-9 && !terminado) {
      final paso = min(resto, 0.25);
      _paso(paso);
      resto -= paso;
    }
  }

  void _paso(double dt) {
    tiempo += dt;
    _trafico(dt);
    for (final a in List<Avion>.from(aviones)) {
      if (a.fuera) continue;
      a.tFase += dt;
      _mover(a, dt);
    }
    _choques();
    for (final a in aviones) {
      if (a.fuera) tiras.removeWhere((t) => t.id == a.id);
    }
    aviones.removeWhere((a) => a.fuera);
  }

  void _fase(Avion a, Fase f) {
    a.fase = f;
    a.tFase = 0;
  }

  void _mover(Avion a, double dt) {
    final p = a.pista;
    if (a.giroRampa > 0) {
      a.giroRampa -= dt;
      a.vel = 0;
      a.rumbo += pi * dt / 15;
      if (a.giroRampa <= 0) _finGiroRampa(a);
      return;
    }
    switch (a.fase) {
      case Fase.enFinal:
        a.vel = p.velAproximacion;
        a.distFinal -= a.vel * dt;
        a.pos = p.punto(-a.distFinal);
        a.rumbo = p.angulo;
        a.altitud = max(0, a.distFinal * 0.0524 * 3.281);
        if (!a.avisoCorta && a.distFinal < distCortaFinal && !a.autAterrizar) {
          a.avisoCorta = true;
          _piloto(a, '${_ind(a)}, corta final ${_pistaTxt(p)}.', '${_indH(a)}, corta final ${_pistaH(p)}.');
        }
        if (!a.revisado900 && a.distFinal < distFrustrada) {
          a.revisado900 = true;
          if (!a.autAterrizar) {
            _frustrar(a, 'no autorizó a ${_ind(a)} a aterrizar a tiempo');
            return;
          }
          if (pistaOcupada(a)) {
            _frustrar(a, 'pista ocupada con ${_ind(a)} en corta final');
            return;
          }
        }
        if (a.distFinal <= 0) {
          _fase(a, Fase.enPista);
          a.sPista = -a.distFinal;
          a.altitud = 0;
          _elegirSalida(a);
        }
        break;

      case Fase.frustrada:
        a.vel = min(90, a.vel + 2 * dt);
        a.sPista += a.vel * dt;
        a.pos = p.punto(a.sPista);
        a.altitud = min(3000, a.altitud + 30 * dt);
        if (a.sPista > p.largo + 5000) {
          // Vuelve a entrar en final.
          _fase(a, Fase.enFinal);
          a.distFinal = 6 * nm;
          a.autAterrizar = false;
          a.avisoCorta = false;
          a.revisado900 = false;
          a.salidaPedida = null;
          a.pos = p.punto(-a.distFinal);
          _piloto(
            a,
            '$nombreTorre, ${_ind(a)}, de nuevo en final ${_pistaTxt(p)}.',
            '$nombreTorre, ${_indH(a)}, de nuevo en final ${_pistaH(p)}.',
          );
        }
        break;

      case Fase.enPista:
        if (a.giro > 0) {
          // Giro de 180° al final de la pista.
          a.giro -= dt;
          a.rumbo = a.rumboGiro + pi * (1 - max(0, a.giro) / 12);
          a.vel = 0;
          if (a.giro <= 0) {
            final ultima = p.salidas.last;
            a.salida = ultima;
            a.ruta = grafo.ruta(p.nodoFinal, ultima.rutaLibrar.last, permitirPista: true) ?? [p.nodoFinal, ...ultima.rutaLibrar];
            a.iRuta = 0;
            a.dTramo = 0;
            a.autPista = true;
            _fase(a, Fase.librando);
          }
          break;
        }
        final objetivoS = a.salida?.s ?? p.largo - 20;
        final vFin = a.salida != null ? velLibrando : 3.0;
        if (a.sPista > sToque && a.vel > vFin) {
          final queda = max(1.0, objetivoS - a.sPista);
          final dec = (a.vel * a.vel - vFin * vFin) / (2 * queda);
          a.vel = max(vFin, a.vel - dec * dt);
        }
        a.sPista += a.vel * dt;
        a.pos = p.punto(a.sPista);
        a.rumbo = p.angulo;
        if (a.sPista >= objetivoS) {
          if (a.salida != null) {
            a.ruta = List<String>.from(a.salida!.rutaLibrar);
            a.iRuta = 0;
            a.dTramo = 0;
            a.autPista = true;
            a.pos = grafo.nodos[a.ruta.first]!;
            _fase(a, Fase.librando);
          } else {
            a.giro = 12;
            a.rumboGiro = a.rumbo;
            a.pos = grafo.nodos[p.nodoFinal]!;
          }
        }
        break;

      case Fase.librando:
        if (_avanzar(a, dt)) {
          a.autPista = false;
          aterrizados++;
          if (a.tieneRodaje) {
            _iniciarRodajeLlegada(a);
          } else {
            a.vel = 0;
            _fase(a, Fase.pistaLibre);
          }
        }
        break;

      case Fase.pistaLibre:
      case Fase.listoRodar:
      case Fase.alineado:
        a.vel = 0;
        break;

      case Fase.rodandoLlegada:
        if (_avanzar(a, dt)) {
          a.vel = 0;
          _fase(a, Fase.estacionado);
          puntos += aj.premio;
          _sistema('${_ind(a)} estacionado en ${posicionEscrita(a.puesto)}. +${aj.premio} puntos.', sonido: Sonido.completado);
        }
        break;

      case Fase.estacionado:
        if (a.tFase > 40) {
          a.fuera = true;
          _reservados.remove(a.puesto);
        }
        break;

      case Fase.enPuesto:
        if (a.retrocesoPendiente && !_carrilOcupado(a)) {
          a.retrocesoPendiente = false;
          _iniciarRetroceso(a);
        }
        break;

      case Fase.retrocediendo:
        final destino = grafo.nodos['C_${a.puesto}']!;
        final d = a.pos.dist(destino);
        a.vel = a.mantener ? 0 : velRetroceso;
        final paso = a.vel * dt;
        if (paso >= d) {
          a.pos = destino;
          a.vel = 0;
          a.ruta = ['C_${a.puesto}'];
          a.iRuta = 0;
          a.dTramo = 0;
          _orientarTrasRetroceso(a);
          _reservados.remove(a.puesto);
          _fase(a, Fase.listoRodar);
          _piloto(a, '${_ind(a)}, retroceso completado, listos para rodar.', '${_indH(a)}, retroceso completado, listos para rodar.');
        } else if (paso > 0) {
          final u = (destino - a.pos) * (1 / d);
          a.pos = a.pos + u * paso;
        }
        break;

      case Fase.rodandoSalida:
        if (_avanzar(a, dt)) {
          a.vel = 0;
          if (a.autPista && a.detrasDe == null) {
            _iniciarAlineacion(a);
          } else {
            _fase(a, Fase.puntoEspera);
          }
        }
        break;

      case Fase.puntoEspera:
        a.vel = 0;
        if (a.detrasDe != null && _transitoPaso(a)) {
          a.detrasDe = null;
          a.autPista = true;
        }
        if (a.autPista && a.detrasDe == null && !a.mantener) _iniciarAlineacion(a);
        break;

      case Fase.alineando:
        if (a.giro > 0) {
          a.giro -= dt;
          a.vel = 0;
          final t = 1 - max(0, a.giro) / 10;
          a.rumbo = a.rumboGiro + _difAng(a.rumboGiro, p.angulo) * t;
          if (a.giro <= 0) _alineado(a);
          break;
        }
        if (_avanzar(a, dt)) {
          a.vel = 0;
          a.sPista = p.sAlinear;
          a.pos = grafo.nodos[p.nodoAlinear]!;
          if (_difAng(a.rumbo, p.angulo).abs() > pi / 2) {
            a.giro = 10;
            a.rumboGiro = a.rumbo;
          } else {
            _alineado(a);
          }
        }
        break;

      case Fase.despegando:
        a.vel += acelDespegue * dt;
        a.sPista += a.vel * dt;
        a.pos = p.punto(a.sPista);
        a.rumbo = p.angulo;
        if (a.vel >= velRotacion) {
          _fase(a, Fase.enVuelo);
          despegados++;
          puntos += aj.premio;
          _sistema('${_ind(a)} en el aire. +${aj.premio} puntos. Transfiéralo a salida.');
        }
        break;

      case Fase.enVuelo:
        a.vel = min(95, a.vel + 1.0 * dt);
        a.sPista += a.vel * dt;
        a.pos = p.punto(a.sPista);
        a.altitud = min(5000, a.altitud + 35 * dt);
        if (!a.transferido && a.tFase > 50) {
          puntos -= 25;
          ultimoError = 'No transfirió a tiempo a ${_ind(a)} (−25)';
          tUltimoError = tiempo;
          _sistema('No transfirió a tiempo a ${_ind(a)} (−25).', sonido: Sonido.mareo);
          a.fuera = true;
        } else if (a.transferido && a.tFase > 8) {
          a.fuera = true;
        }
        break;
    }
  }

  double _difAng(double de, double a) {
    var d = (a - de) % (2 * pi);
    if (d > pi) d -= 2 * pi;
    if (d < -pi) d += 2 * pi;
    return d;
  }

  void _alineado(Avion a) {
    a.rumbo = a.pista.angulo;
    a.giro = 0;
    _fase(a, Fase.alineado);
    if (a.autDespegar) _rodarDespegue(a);
  }

  void _rodarDespegue(Avion a) {
    a.autDespegar = false;
    a.autPista = false;
    a.vel = 0;
    _fase(a, Fase.despegando);
  }

  double minimoCarrera(Avion a) => a.pesada ? 1900 : 1300;

  void _elegirSalida(Avion a) {
    final p = a.pista;
    final minimo = minimoCarrera(a);
    SalidaPista? s;
    if (a.salidaPedida != null) {
      final ped = p.salida(a.salidaPedida!);
      if (ped != null && ped.s >= minimo) s = ped;
    }
    if (s == null) {
      final def = p.salida(p.salidaDefecto);
      if (def != null && def.s >= minimo) {
        s = def;
      } else {
        for (final x in p.salidas) {
          if (x.s >= minimo && (def == null || x.s >= def.s)) {
            s = x;
            break;
          }
        }
      }
    }
    a.salida = s; // null = pista completa, giro de 180° y backtrack
  }

  void _frustrar(Avion a, String? falta) {
    _fase(a, Fase.frustrada);
    a.sPista = -a.distFinal;
    a.autAterrizar = false;
    _colacion(a, 'Ida al aire, rumbo de pista, 3000 pies', 'Ida al aire, rumbo de pista, tres mil pies');
    if (falta != null) _falta(falta);
  }

  bool _transitoPaso(Avion a) {
    final b = avion(a.detrasDe!);
    if (b == null) return true;
    if (b.fase == Fase.enFinal) return false;
    if (b.fase == Fase.frustrada) return b.sPista > 500;
    if (b.fase == Fase.enPista) {
      final entrada = a.pista.sDe(grafo.nodos[_nodoEntradaPista(a)]!);
      return b.sPista > entrada + 80 && b.giro <= 0;
    }
    return true;
  }

  String _nodoEntradaPista(Avion a) {
    switch (a.nodoEspera ?? a.pista.esperaDefecto) {
      case 'C_H':
        return 'R_C';
      case 'D_H':
        return 'R_D';
      default:
        return 'R_N';
    }
  }

  void _iniciarAlineacion(Avion a) {
    final desde = a.nodoActual;
    final r = grafo.ruta(desde, a.pista.nodoAlinear, permitirPista: true);
    if (r == null || r.length < 2) {
      _alerta('${_ind(a)} no tiene camino a la cabecera ${a.pista.nombre}.');
      a.autPista = false;
      return;
    }
    a.ruta = r;
    a.iRuta = 0;
    a.dTramo = 0;
    a.autPista = true;
    a.mantener = false;
    _fase(a, Fase.alineando);
  }

  bool _necesitaBacktrack(Avion a) {
    final espera = a.nodoEspera ?? a.pista.esperaDefecto;
    return a.pista.nombre == '36' || espera != 'A_H';
  }

  /// Vecinos del nodo por el carril o la calle (no hacia un puesto).
  List<String> _vecinosCarril(String nodo) => [
        for (final e in grafo.ady[nodo] ?? const <Arista>[])
          if (e.calle != 'PUESTO') e.b,
      ];

  /// Tras el retroceso la nariz queda hacia el norte o el sur del carril
  /// (cara pedida) o, si no se dijo, hacia el punto de espera de su pista.
  void _orientarTrasRetroceso(Avion a) {
    final nodo = 'C_${a.puesto}';
    final vec = _vecinosCarril(nodo);
    if (vec.isEmpty) return;
    final aqui = grafo.nodos[nodo]!;
    String adelante;
    if (a.caraPedida != null && vec.length > 1) {
      vec.sort((x, y) => grafo.nodos[y]!.y.compareTo(grafo.nodos[x]!.y)); // de norte a sur
      adelante = a.caraPedida == 'N' ? vec.first : vec.last;
    } else {
      final r = grafo.ruta(nodo, a.pista.esperaDefecto);
      adelante = (r != null && r.length > 1 && vec.contains(r[1])) ? r[1] : vec.first;
    }
    final otros = vec.where((v) => v != adelante).toList();
    a.nodoAtras = otros.isEmpty ? null : otros.first;
    final ad = grafo.nodos[adelante]!;
    a.rumbo = atan2(ad.y - aqui.y, ad.x - aqui.x);
    a.cara = ad.y >= aqui.y ? 'N' : 'S';
  }

  /// El giro de 180° en su posición solo cabe en la rampa entre P-18 y L-6.
  bool _puedeGirarEnRampa(Avion a) {
    final i0 = mdsdCarrilTerminal.indexOf('C_P18'), i1 = mdsdCarrilTerminal.indexOf('C_L6');
    bool dentro(String n) {
      final i = mdsdCarrilTerminal.indexOf(n);
      return i >= i0 && i <= i1;
    }

    if (a.ruta.isEmpty) return false;
    if (a.ruta.length >= 2 && a.iRuta < a.ruta.length - 1 && a.dTramo > 0) {
      return dentro(a.ruta[a.iRuta]) && dentro(a.ruta[a.iRuta + 1]);
    }
    return dentro(a.nodoActual);
  }

  void _finGiroRampa(Avion a) {
    a.giroRampa = 0;
    if (a.ruta.length >= 2 && a.iRuta < a.ruta.length - 1 && a.dTramo > 0) {
      // En medio de un tramo: queda mirando al nodo del que venía.
      final n0 = a.ruta[a.iRuta], n1 = a.ruta[a.iRuta + 1];
      final l = grafo.arista(n0, n1)!.largo;
      a.ruta = [n1, n0];
      a.iRuta = 0;
      a.dTramo = l - a.dTramo;
      a.nodoAtras = n1;
    } else {
      final nodo = a.nodoActual;
      String? antes = a.nodoAtras;
      if (a.ruta.length >= 2 && a.iRuta < a.ruta.length - 1) {
        a.nodoAtras = a.ruta[a.iRuta + 1]; // iba hacia allá: ahora queda a la cola
      } else {
        final vec = _vecinosCarril(nodo).where((v) => v != antes).toList();
        a.nodoAtras = vec.isEmpty ? null : vec.first;
      }
      a.ruta = [nodo];
      a.iRuta = 0;
      a.dTramo = 0;
    }
    a.cara = a.cara == 'N' ? 'S' : 'N';
    a.vel = 0;
    if (a.esLlegada) {
      _iniciarRodajeLlegada(a);
    } else {
      _fase(a, Fase.listoRodar);
    }
  }

  // ------------------------------------------------------------ rodaje

  double _velEnArista(Avion a, Arista e) {
    switch (a.fase) {
      case Fase.librando:
        return e.calle == 'RWY' ? velBacktrack : velLibrando;
      case Fase.alineando:
        return e.calle == 'RWY' && e.largo > 100 ? velBacktrack : velAlinear;
      default:
        return e.calle == 'RWY' ? velBacktrack : velRodaje;
    }
  }

  /// Puntos del camino que el avión va a recorrer en los próximos [largo] m.
  List<P> _caminoDelante(Avion a, double largo) {
    final pts = <P>[];
    var i = a.iRuta;
    var d = a.dTramo;
    var acum = 0.0;
    while (i < a.ruta.length - 1 && acum <= largo) {
      final n0 = grafo.nodos[a.ruta[i]]!, n1 = grafo.nodos[a.ruta[i + 1]]!;
      final l = n0.dist(n1);
      while (d <= l && acum <= largo) {
        if (acum >= 12) pts.add(n0 + (n1 - n0) * (l == 0 ? 0 : d / l));
        d += 8;
        acum += 8;
      }
      d -= l;
      i++;
    }
    return pts;
  }

  Avion? _bloqueadoPor(Avion a) {
    final pts = _caminoDelante(a, 80);
    if (pts.isEmpty) return null;
    for (final b in aviones) {
      if (b == a || b.fuera || !_enTierraFuera.contains(b.fase)) continue;
      if (b.fase == Fase.despegando || b.fase == Fase.enPista) continue; // eso es asunto de pista
      var dmin = double.infinity;
      for (final q in pts) {
        final d = q.dist(b.pos);
        if (d < dmin) dmin = d;
      }
      if (dmin < 14) return b; // está sobre mi camino
      if (dmin < 45 && b.vel > 0 && b.orden < a.orden) return b; // converge: cede el más nuevo
    }
    return null;
  }

  /// Avanza por la ruta. Devuelve true al llegar al final.
  bool _avanzar(Avion a, double dt) {
    if (a.ruta.length < 2 || a.iRuta >= a.ruta.length - 1) return true;
    var e = grafo.arista(a.ruta[a.iRuta], a.ruta[a.iRuta + 1])!;
    var v = _velEnArista(a, e);
    if (a.mantener) v = 0;
    if (v > 0 && a.fase != Fase.librando) {
      final b = _bloqueadoPor(a);
      if (b != null) {
        v = 0;
        if (!a.avisoBloqueo && a.tFase > 1) {
          a.avisoBloqueo = true;
          _sistema('${_ind(a)} espera: tránsito ${_ind(b)} en su camino.');
        }
      } else {
        a.avisoBloqueo = false;
      }
    }
    a.vel = v;
    var resto = v * dt;
    while (resto > 0) {
      e = grafo.arista(a.ruta[a.iRuta], a.ruta[a.iRuta + 1])!;
      if (a.dTramo == 0) {
        // Punto de espera: no entra a la pista sin autorización (en silencio).
        final veniaDePista = a.iRuta > 0 && grafo.arista(a.ruta[a.iRuta - 1], a.ruta[a.iRuta])!.pista == 1;
        if (e.pista == 1 && !a.autPista && !veniaDePista) {
          a.vel = 0;
          if (a.fase == Fase.rodandoSalida) _fase(a, Fase.puntoEspera);
          break;
        }
        // Posición ocupada: espera antes de entrar, en silencio.
        if (e.calle == 'PUESTO' && e.b.startsWith('P_') && _puestoOcupado(e.b.substring(2), a)) {
          a.vel = 0;
          break;
        }
      }
      final queda = e.largo - a.dTramo;
      if (resto < queda) {
        a.dTramo += resto;
        resto = 0;
      } else {
        resto -= queda;
        a.iRuta++;
        a.dTramo = 0;
        // Al terminar de cruzar o de salir de la pista, la autorización caduca.
        if (e.pista == 1 && a.fase == Fase.rodandoSalida && a.iRuta < a.ruta.length - 1 && grafo.arista(a.ruta[a.iRuta], a.ruta[a.iRuta + 1])!.pista == 0) {
          a.autPista = false;
        }
        if (a.iRuta >= a.ruta.length - 1) {
          a.pos = grafo.nodos[a.ruta.last]!;
          return true;
        }
      }
    }
    final n0 = grafo.nodos[a.ruta[a.iRuta]]!, n1 = grafo.nodos[a.ruta[a.iRuta + 1]]!;
    final l = n0.dist(n1);
    a.pos = n0 + (n1 - n0) * (l == 0 ? 0 : a.dTramo / l);
    if (l > 0) a.rumbo = atan2(n1.y - n0.y, n1.x - n0.x);
    return false;
  }

  /// Fija una ruta nueva desde donde está el avión, sin devolverse.
  bool _fijarRuta(Avion a, String destino, List<String> dictadas) {
    String desde;
    String? atras;
    List<String> prefijo = [];
    if (a.ruta.length >= 2 && a.iRuta < a.ruta.length - 1 && a.dTramo > 0) {
      // En medio de un tramo: sigue hasta el próximo nodo.
      atras = a.ruta[a.iRuta];
      desde = a.ruta[a.iRuta + 1];
      prefijo = [atras];
    } else {
      desde = a.nodoActual;
      if (a.ruta.length >= 2 && a.iRuta > 0) {
        atras = a.ruta[a.iRuta - 1];
      } else {
        atras = a.nodoAtras;
      }
    }
    if (desde.isEmpty) return false;
    var r = grafo.ruta(desde, destino, dictadas: dictadas, sinVolverA: atras);
    if (r == null && !dictadas.contains('RWY')) r = grafo.ruta(desde, destino, sinVolverA: atras);
    if (r == null) return false;
    final d = a.dTramo;
    a.ruta = [...prefijo, ...r];
    a.iRuta = 0;
    a.dTramo = prefijo.isEmpty ? 0 : d;
    a.nodoAtras = null;
    return true;
  }

  void _iniciarRodajeLlegada(Avion a) {
    a.tieneRodaje = false;
    if (_fijarRuta(a, 'P_${a.puesto}', a.callesRodaje)) {
      a.mantener = false;
      _fase(a, Fase.rodandoLlegada);
    } else {
      _alerta('${_ind(a)} no encuentra camino a ${posicionEscrita(a.puesto)}.');
      _fase(a, Fase.pistaLibre);
    }
  }

  bool _carrilOcupado(Avion a) {
    final c = grafo.nodos['C_${a.puesto}']!;
    for (final b in aviones) {
      if (b == a || b.fuera || !_enTierraFuera.contains(b.fase)) continue;
      if (b.pos.dist(c) < 90) return true;
    }
    return false;
  }

  void _iniciarRetroceso(Avion a) {
    _fase(a, Fase.retrocediendo);
  }

  // ------------------------------------------------------------ choques

  void _choques() {
    bool cuenta(Avion a) => !a.fuera && (_enTierraFuera.contains(a.fase) || (a.fase == Fase.enFinal && a.distFinal < 200));
    bool rapido(Avion a) => a.fase == Fase.enFinal || ((a.fase == Fase.enPista || a.fase == Fase.despegando) && a.vel > 30);
    final lista = aviones.where(cuenta).toList();
    for (var i = 0; i < lista.length; i++) {
      for (var j = i + 1; j < lista.length; j++) {
        final a = lista[i], b = lista[j];
        // Cruzarse delante de quien aterriza o despega también es choque.
        final radio = rapido(a) || rapido(b) ? 65.0 : 45.0;
        if (a.pos.dist(b.pos) < radio) {
          terminado = true;
          posChoque = (a.pos + b.pos) * 0.5;
          final donde = _sobrePista(a) || _sobrePista(b) ? 'la pista ${a.pista.nombre}' : _zona(a);
          motivoFin = 'Choque entre ${_ind(a)} y ${_ind(b)} en $donde.';
          ultimoError = motivoFin;
          tUltimoError = tiempo;
          _sistema('$motivoFin Fin del turno.', sonido: Sonido.mareo);
          return;
        }
      }
    }
  }

  String _zona(Avion a) {
    if (a.ruta.length >= 2 && a.iRuta < a.ruta.length - 1) {
      final e = grafo.arista(a.ruta[a.iRuta], a.ruta[a.iRuta + 1]);
      if (e != null) {
        if (e.calle == 'PLAT' || e.calle == 'PUESTO') return 'la plataforma';
        if (e.calle == 'RWY') return 'la pista';
        return 'la calle ${calleHablada(e.calle)}';
      }
    }
    return 'la plataforma';
  }

  // ------------------------------------------------------------ órdenes

  Accion deducir(Avion a, Orden o) {
    final f = a.fase;
    final enAire = f == Fase.enFinal || f == Fase.frustrada;
    if (o.tiene(Clave.idaAlAire)) return Accion.idaAlAire;
    if (o.tiene(Clave.giro180) && !enAire) return Accion.giro180;
    if (o.tiene(Clave.contacte)) return Accion.contacte;
    if (o.tiene(Clave.retroceso) || (o.tiene(Clave.encendido) && f == Fase.enPuesto)) return Accion.retroceso;
    if (o.tiene(Clave.aterrizar)) return Accion.aterrizar;
    if (o.tiene(Clave.despegar)) return Accion.despegar;
    if (o.tiene(Clave.alinear) || o.tiene(Clave.backtrack)) return Accion.alinear;
    if (o.tiene(Clave.aproximacion) || (o.tiene(Clave.continuar) && enAire)) return Accion.continuarAprox;
    if (o.tiene(Clave.abandonar) && (enAire || f == Fase.enPista)) return Accion.abandonar;
    if ((o.tiene(Clave.mantener) || o.tiene(Clave.mantengaFuera)) && !o.tiene(Clave.rodar)) return Accion.mantener;
    if (o.tiene(Clave.rodar)) return Accion.rodar;
    if (o.tiene(Clave.puntoEspera) && !enAire) return Accion.rodar;
    if (o.tiene(Clave.continuar)) return Accion.continuarRodaje;
    if (o.tiene(Clave.autorizado)) {
      if (f == Fase.enFinal) return Accion.aterrizar;
      if (f == Fase.alineado) return Accion.despegar;
      if (f == Fase.enPuesto) return Accion.retroceso;
    }
    if ((o.calles.isNotEmpty || o.posicion != null) && (f == Fase.pistaLibre || f == Fase.listoRodar || f == Fase.librando)) {
      return Accion.rodar;
    }
    return Accion.ninguna;
  }

  /// Devuelve null si la acción vale en la fase actual; si no, el porqué.
  String? _noVale(Accion acc, Avion a) {
    final f = a.fase;
    final ind = _ind(a);
    switch (acc) {
      case Accion.aterrizar:
      case Accion.continuarAprox:
        return f == Fase.enFinal ? null : '$ind no está en final.';
      case Accion.idaAlAire:
        return f == Fase.enFinal ? null : '$ind no está en final.';
      case Accion.abandonar:
        return (f == Fase.enFinal || (f == Fase.enPista && a.sPista < sToque)) ? null : '$ind ya no puede cambiar de salida.';
      case Accion.retroceso:
        return f == Fase.enPuesto ? null : '$ind no está en su posición para retroceso.';
      case Accion.rodar:
        if (f == Fase.enPista) return a.vel < 40 && a.giro <= 0 ? null : '$ind sigue en la carrera de aterrizaje: espere a que reduzca.';
        if (f == Fase.enPuesto) return null; // contesta negativo
        const ok = {Fase.librando, Fase.pistaLibre, Fase.rodandoLlegada, Fase.listoRodar, Fase.rodandoSalida, Fase.puntoEspera};
        return ok.contains(f) ? null : '$ind no puede recibir rodaje ahora.';
      case Accion.mantener:
        const ok = {Fase.librando, Fase.pistaLibre, Fase.rodandoLlegada, Fase.listoRodar, Fase.rodandoSalida, Fase.puntoEspera, Fase.alineado, Fase.retrocediendo, Fase.enPuesto, Fase.alineando};
        return ok.contains(f) ? null : '$ind no está en tierra.';
      case Accion.continuarRodaje:
        const ok = {Fase.rodandoLlegada, Fase.rodandoSalida, Fase.retrocediendo, Fase.puntoEspera};
        return ok.contains(f) ? null : '$ind no está rodando.';
      case Accion.alinear:
        return (f == Fase.rodandoSalida || f == Fase.puntoEspera) ? null : '$ind no está en el punto de espera ni rodando hacia él.';
      case Accion.despegar:
        const ok = {Fase.rodandoSalida, Fase.puntoEspera, Fase.alineando, Fase.alineado};
        return ok.contains(f) ? null : '$ind no está listo para despegar.';
      case Accion.contacte:
        return (f == Fase.enVuelo || (f == Fase.despegando && a.vel > 50)) ? null : '$ind aún no está en el aire.';
      case Accion.giro180:
        const ok = {Fase.listoRodar, Fase.rodandoSalida, Fase.rodandoLlegada, Fase.pistaLibre};
        return ok.contains(f) ? null : '$ind no puede girar ahora.';
      case Accion.ninguna:
        return 'No se entendió la instrucción para $ind.';
    }
  }

  /// Pausa (s) tras la cual una frase ya completa se ejecuta sola, o null si
  /// todavía no es una orden válida.
  double? pausaParaCortar(String texto) {
    final o = interpretar(texto, activos);
    if (o.indicativo == null) return null;
    final a = avion(o.indicativo!);
    if (a == null) return null;
    final acc = deducir(a, o);
    if (acc == Accion.ninguna || _noVale(acc, a) != null) return null;
    if (acc == Accion.rodar) {
      if (o.calles.isEmpty && o.posicion == null && o.pista == null && !o.tiene(Clave.puntoEspera)) return null;
      return 1.4;
    }
    if (acc == Accion.alinear && o.tiene(Clave.backtrack)) return 1.4;
    return 0.75;
  }

  /// Ejecuta lo dicho por el controlador. Devuelve true si se entendió.
  bool ejecutar(String texto) {
    if (terminado) return false;
    _cola.add(Transmision(quien: 'TORRE', texto: texto, controlador: true, t: tiempo));
    final o = interpretar(texto, activos);
    if (o.indicativo == null) {
      _alerta('No se identificó el indicativo. Diga la aerolínea y el número de vuelo.');
      return false;
    }
    final a = avion(o.indicativo!)!;
    final acc = deducir(a, o);
    final no = _noVale(acc, a);
    if (no != null) {
      _alerta(acc == Accion.ninguna ? '$no Falta la instrucción (aterrizar, rodar, retroceso, despegar…).' : no);
      return false;
    }
    final p = a.pista;
    switch (acc) {
      case Accion.aterrizar:
        if (o.pista != null && o.pista != p.nombre) {
          _colacion(a, 'Negativo, estamos en final ${_pistaTxt(p)}, confirme', 'Negativo, estamos en final ${_pistaH(p)}, confirme');
          return true;
        }
        a.autAterrizar = true;
        var extra = '', extraH = '';
        if (o.tiene(Clave.abandonar) && o.calles.isNotEmpty) {
          if (_pedirSalida(a, o.calles.last)) {
            extra = ', abandonaremos por ${calleHablada(o.calles.last)}';
            extraH = extra;
          }
        }
        _colacion(a, '${_cap(_pistaTxt(p))} autorizado para aterrizar$extra', '${_cap(_pistaH(p))} autorizado para aterrizar$extraH');
        break;

      case Accion.continuarAprox:
        _colacion(a, 'Continúo aproximación ${_pistaTxt(p)}', 'Continúo aproximación ${_pistaH(p)}');
        break;

      case Accion.idaAlAire:
        _frustrar(a, null);
        break;

      case Accion.abandonar:
        if (o.calles.isEmpty) {
          _alerta('Falta la calle por la que debe abandonar ${_ind(a)}.');
          return false;
        }
        if (_pedirSalida(a, o.calles.last)) {
          _colacion(a, 'Abandonaremos pista por ${calleHablada(o.calles.last)}');
          if (a.fase == Fase.enPista) _elegirSalida(a);
        } else {
          _colacion(a, 'Negativo, incapaz por ${calleHablada(o.calles.last)}');
        }
        break;

      case Accion.retroceso:
        a.caraPedida = o.cara;
        if (o.cara == null && o.pista != null) {
          a.pista = pistas[o.pista!]!;
          a.caraPedida = o.pista == '18' ? 'N' : 'S';
        }
        if (_carrilOcupado(a)) {
          a.retrocesoPendiente = true;
          _colacion(a, 'Hay un tránsito en plataforma, mantenemos posición hasta que salga');
        } else {
          final c = o.cara == null ? '' : (o.cara == 'N' ? ', cara norte' : ', cara sur');
          _colacion(a, 'Retroceso y encendido aprobado$c');
          _iniciarRetroceso(a);
        }
        break;

      case Accion.giro180:
        if (!_puedeGirarEnRampa(a)) {
          _colacion(a, 'Negativo, no hay espacio para girar 180 en esta posición');
          break;
        }
        a.mantener = false;
        a.giroRampa = 15;
        _colacion(a, 'Giro de 180 en presente posición');
        break;

      case Accion.rodar:
        return _ordenRodar(a, o);

      case Accion.mantener:
        if (o.tiene(Clave.mantengaFuera) || (o.pista != null && !o.tiene(Clave.alinear) && a.fase != Fase.alineado)) {
          a.autPista = false;
          a.autDespegar = false;
          a.detrasDe = null;
          _colacion(a, 'Mantengo fuera de ${_pistaTxt(p)}', 'Mantengo fuera de ${_pistaH(p)}');
          break;
        }
        if (a.fase == Fase.alineado) {
          a.autDespegar = false;
          _colacion(a, 'Mantengo en posición ${_pistaTxt(p)}', 'Mantengo en posición ${_pistaH(p)}');
          break;
        }
        if (a.fase == Fase.alineando) {
          a.autDespegar = false;
          _colacion(a, 'Mantengo en posición ${_pistaTxt(p)}', 'Mantengo en posición ${_pistaH(p)}');
          break;
        }
        a.mantener = true;
        a.retrocesoPendiente = false;
        if (a.fase == Fase.rodandoSalida || a.fase == Fase.puntoEspera) {
          a.autPista = false;
          a.autDespegar = false;
          a.detrasDe = null;
        }
        _colacion(a, 'Mantengo posición');
        break;

      case Accion.continuarRodaje:
        a.mantener = false;
        _colacion(a, 'Continúo rodaje');
        break;

      case Accion.alinear:
        if (o.pista != null && o.pista != p.nombre) {
          _colacion(a, 'Negativo, vamos para la ${_pistaTxt(p)}, confirme', 'Negativo, vamos para la ${_pistaH(p)}, confirme');
          return true;
        }
        a.mantener = false;
        final bt = _necesitaBacktrack(a);
        if (o.tiene(Clave.detras)) {
          Avion? transito;
          for (final b in aviones) {
            if (b.fase == Fase.enFinal && !b.fuera && (transito == null || b.distFinal < transito.distFinal)) transito = b;
          }
          if (transito != null) {
            a.detrasDe = transito.id;
            a.autPista = false;
            _colacion(a, 'Detrás del tránsito en final, ruedo a posición y mantengo detrás');
            break;
          }
        }
        a.detrasDe = null;
        a.autPista = true;
        if (bt) {
          _colacion(a, 'Backtrack ${_pistaTxt(p)}, ruedo a posición y mantengo', 'Backtrack ${_pistaH(p)}, ruedo a posición y mantengo');
        } else {
          _colacion(a, 'Ruedo a posición y mantengo ${_pistaTxt(p)}', 'Ruedo a posición y mantengo ${_pistaH(p)}');
        }
        if (a.fase == Fase.puntoEspera) _iniciarAlineacion(a);
        break;

      case Accion.despegar:
        if (o.pista != null && o.pista != p.nombre) {
          _colacion(a, 'Negativo, vamos para la ${_pistaTxt(p)}, confirme', 'Negativo, vamos para la ${_pistaH(p)}, confirme');
          return true;
        }
        if (a.fase == Fase.alineado && pistaOcupada(a)) {
          _colacion(a, 'Negativo, pista ocupada');
          _falta('autorizó el despegue de ${_ind(a)} con la pista ocupada');
          return true;
        }
        a.mantener = false;
        a.detrasDe = null;
        a.autPista = true;
        a.autDespegar = true;
        _colacion(a, '${_cap(_pistaTxt(p))} autorizado a despegar', '${_cap(_pistaH(p))} autorizado a despegar');
        if (a.fase == Fase.alineado) {
          _rodarDespegue(a);
        } else if (a.fase == Fase.puntoEspera) {
          _iniciarAlineacion(a);
        }
        break;

      case Accion.contacte:
        a.transferido = true;
        a.tFase = 0;
        _piloto(a, '$frecuenciaSalida, ${_ind(a)}, hasta luego.', '$frecuenciaSalida, ${_indH(a)}, hasta luego.');
        break;

      case Accion.ninguna:
        break;
    }
    return true;
  }

  String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  bool _pedirSalida(Avion a, String calle) {
    final s = a.pista.salida(calle);
    if (s == null || s.s < minimoCarrera(a)) return false;
    a.salidaPedida = calle;
    return true;
  }

  bool _mismaPosicion(String dicha, String asignada) {
    if (dicha.startsWith('?')) return dicha.substring(1) == asignada.substring(1);
    return dicha == asignada;
  }

  String _viaTxt(List<String> calles) => calles.isEmpty ? '' : ' vía ${calles.map(calleHablada).join(', ')}';

  bool _ordenRodar(Avion a, Orden o) {
    final p = a.pista;
    final calles = o.calles.toList();
    for (final c in calles) {
      if (!callesNavegables.contains(c)) {
        _colacion(a, 'Negativo, la calle ${calleHablada(c)} no conecta con la ${_pistaTxt(p)}', 'Negativo, la calle ${calleHablada(c)} no conecta con la ${_pistaH(p)}');
        return true;
      }
    }
    final dictadas = [
      for (final x in o.ruta)
        if (x == 'RWY' || callesNavegables.contains(x)) x,
    ];

    if (a.fase == Fase.enPuesto) {
      _colacion(a, 'Negativo, necesitamos retroceso');
      return true;
    }

    if (a.esLlegada) {
      if (o.posicion != null && !_mismaPosicion(o.posicion!, a.puesto)) {
        _colacion(
          a,
          'Negativo, tenemos asignada la posición ${posicionEscrita(a.puesto)}, confirme',
          'Negativo, tenemos asignada la posición ${posicionHablada(a.puesto)}, confirme',
        );
        return true;
      }
      a.callesRodaje = dictadas;
      a.mantener = false;
      _colacion(
        a,
        'Ruedo a posición ${posicionEscrita(a.puesto)}${_viaTxt(calles)}',
        'Ruedo a posición ${posicionHablada(a.puesto)}${_viaTxt(calles)}',
      );
      if (a.fase == Fase.pistaLibre || a.fase == Fase.rodandoLlegada) {
        _iniciarRodajeLlegada(a);
      } else {
        a.tieneRodaje = true;
      }
      return true;
    }

    // Salida: rueda al punto de espera.
    if (o.pista != null && o.pista != p.nombre) {
      a.pista = pistas[o.pista!]!;
    }
    final pp = a.pista;
    final porPista = dictadas.contains('RWY');
    var espera = pp.esperaDefecto;
    if (o.esperaEn != null) {
      if (!callesNavegables.contains(o.esperaEn)) {
        _colacion(a, 'Negativo, no hay punto de espera ${calleHablada(o.esperaEn!)} para la ${_pistaTxt(pp)}', 'Negativo, no hay punto de espera ${calleHablada(o.esperaEn!)} para la ${_pistaH(pp)}');
        return true;
      }
      espera = '${o.esperaEn}_H';
    } else if (calles.isNotEmpty && !porPista) {
      espera = '${calles.last}_H';
    }
    final ordenRuta = [
      for (final x in o.ruta)
        if (x == 'RWY' || callesNavegables.contains(x)) x,
    ];
    final previa = List<String>.from(a.ruta), pi0 = a.iRuta, pd0 = a.dTramo, atras0 = a.nodoAtras;
    if (!_fijarRuta(a, espera, ordenRuta)) {
      a.ruta = previa;
      a.iRuta = pi0;
      a.dTramo = pd0;
      a.nodoAtras = atras0;
      final c = a.cara == null ? '' : ' con cara ${a.cara == 'N' ? 'norte' : 'sur'}';
      _colacion(a, 'Negativo, incapaz por esa ruta$c, confirme');
      return true;
    }
    a.nodoEspera = espera;
    a.mantener = false;
    a.autPista = porPista; // dictar la pista autoriza a entrar a ella
    a.autDespegar = false;
    a.detrasDe = null;
    String nombre(String x) => x == 'RWY' ? _pistaTxt(pp) : calleHablada(x);
    String nombreH(String x) => x == 'RWY' ? _pistaH(pp) : calleHablada(x);
    final via = ordenRuta.isEmpty ? '' : ' vía ${ordenRuta.map(nombre).join(', ')}';
    final viaH = ordenRuta.isEmpty ? '' : ' vía ${ordenRuta.map(nombreH).join(', ')}';
    final pe = calleHablada(espera[0]);
    _colacion(
      a,
      'Ruedo a punto de espera $pe ${_pistaTxt(pp)}$via',
      'Ruedo a punto de espera $pe ${_pistaH(pp)}$viaH',
    );
    _fase(a, Fase.rodandoSalida);
    return true;
  }

  // ------------------------------------------------------------ pantalla

  String descripcionFase(Avion a) {
    String calle() {
      if (a.ruta.length >= 2 && a.iRuta < a.ruta.length - 1) {
        final e = grafo.arista(a.ruta[a.iRuta], a.ruta[a.iRuta + 1]);
        if (e != null) {
          if (e.calle == 'PLAT' || e.calle == 'PUESTO') return 'plataforma';
          if (e.calle == 'RWY') return 'pista';
          return e.calle;
        }
      }
      return 'plataforma';
    }

    final det = a.vel == 0 && a.mantener ? ' (mantiene)' : (a.vel == 0 ? ' (detenido)' : '');
    switch (a.fase) {
      case Fase.enFinal:
        return 'En final ${(a.distFinal / nm).toStringAsFixed(1)} NM${a.autAterrizar ? ' · autorizado' : ''}';
      case Fase.frustrada:
        return 'Ida al aire';
      case Fase.enPista:
        return a.giro > 0 ? 'Giro de 180° en pista' : 'En pista, aterrizando';
      case Fase.librando:
        return 'Librando por ${calle()}';
      case Fase.pistaLibre:
        return 'Pista libre en ${a.salida?.calle ?? ''}, espera rodaje';
      case Fase.rodandoLlegada:
        return 'Rodando por ${calle()} a ${posicionEscrita(a.puesto)}$det';
      case Fase.estacionado:
        return 'Estacionado en ${posicionEscrita(a.puesto)}';
      case Fase.enPuesto:
        return 'En ${posicionEscrita(a.puesto)}, pide retroceso';
      case Fase.retrocediendo:
        return 'Retrocediendo de ${posicionEscrita(a.puesto)}';
      case Fase.listoRodar:
        return 'Listo para rodar (${posicionEscrita(a.puesto)})';
      case Fase.rodandoSalida:
        return 'Rodando por ${calle()}$det';
      case Fase.puntoEspera:
        return 'En punto de espera ${(a.nodoEspera ?? a.pista.esperaDefecto)[0]}';
      case Fase.alineando:
        return 'Entrando a pista ${a.pista.nombre}';
      case Fase.alineado:
        return 'Alineado pista ${a.pista.nombre}';
      case Fase.despegando:
        return 'Despegando';
      case Fase.enVuelo:
        return a.transferido ? 'En el aire, transferido' : 'En el aire: transfiera a salida';
    }
  }
}
