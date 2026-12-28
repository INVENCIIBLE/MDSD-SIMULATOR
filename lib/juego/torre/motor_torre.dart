// Motor del simulador de torre MDSD. Dart puro (sin Flutter).
//
// Avanza con tick(dt). Nunca llama al TTS: emite Transmision y la pantalla
// decide si la lee, la muestra o toca un sonido.

import 'dart:math';

import 'aproximacion_rnav.dart';
import 'autorizaciones.dart';
import 'salidas_sid.dart';
import 'fraseologia.dart';
import 'mdsd_datos.dart';

part 'vfr.dart';
part 'guiado.dart';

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
  final String? giroEn; // nodo de pista donde se hace el giro de 180° tras aterrizar
  final double sGiro; // s de ese nodo
  final double sOrdenGiro; // desde aquí ya se le puede ordenar el giro
  final double sOrdenLibrar; // sin giro (36): desde aquí ya se le dice por dónde abandonar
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
    this.giroEn,
    this.sGiro = 0,
    this.sOrdenGiro = 0,
    this.sOrdenLibrar = 0,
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
const double distEntrada = 15 * nm; // aquí se establece en final y llama
const double distVisible = 50 * nm; // desde aquí se ve aproximando
const double velLejos = 130; // m/s antes de establecerse en final
const double distTransitoVista = 6 * nm;
const double distCortaFinal = 3700;
const double distFrustrada = 900;
const double sToque = 300;
const double velRodaje = 10, velLibrando = 12, velRetroceso = 3, velAlinear = 5, velBacktrack = 15, velExpedito = 22;
const double acelDespegue = 1.6, velRotacion = 78;
/// De 15 NM a tocar el umbral: 4 min 50 s (wellington, 2026-12-14). Antes se
/// calibraba con 10 NM -> pista libre en 5 min 10 s.
const double tiempoQuinceMillas = 290;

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
  double distFinal = 0; // distancia por recorrer hasta el umbral
  double radial = 0; // de qué cuadrante viene antes de establecerse (rad)
  String? rama; // rama RNAV por la que entra (HAGED, SUSUS…), según la pista
  bool llamo = false; // ya llamó en final
  bool residente = false; // estacionado, ocupa el puesto hasta que le toque salir
  double tListo = 0; // desde cuándo puede pedir retroceso
  bool conflictoHecho = false;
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
  bool esperaLargo = false; // retroceso corto aprobado tras el largo del vecino: sale cuando el largo deje libre el carril
  String? nodoEspera; // punto de espera al que va la salida
  bool avisoBloqueo = false;
  String? cara; // 'N' o 'S' tras el retroceso
  String? caraPedida;
  String? nodoAtras; // nodo que queda a la cola: no se devuelve por ahí
  double giroRampa = 0; // s que faltan del giro de 180° en rampa
  String? giroVia; // calle por la que abandona tras el giro de 180° en pista
  bool expedite = false;
  double altitudFrustrada = 3000; // pies de la ida al aire ordenada
  String? largoRetroceso; // 'L' o 'C'
  String? transitoVista; // tránsito en final que dijo tener a la vista
  int retrocesoTras = 0; // retroceso condicionado: tránsitos que deben pasar antes
  final Set<String> estorbosVistos = {}; // tránsitos que ha tenido por detrás mientras espera
  double tSinEstorbo = 0; // s seguidos sin nadie por detrás mientras espera
  double tTrabado = 0; // s esperando con la condición cumplida (o sin condición)
  bool avisoTrabado = false; // ya avisó a la torre de quién lo tiene trabado
  bool fueraRampa = false; // al librar sigue hasta antes de la rampa y mantiene
  String? sigueA; // «siga tránsito…»: no arranca hasta que ese tránsito ruede
  bool pideAtc = false; // espera su autorización ATC (aún no pidió retroceso)
  final Set<Parte> atcDicho = {}; // lo que ya se le dijo bien de su autorización ATC
  bool atcEnPies = false; // el nivel dicho bien fue 15 000 pies
  double tAtcIncompleta = -1000; // cuándo se le dio una autorización incompleta
  double tLlamaRetroceso = -1; // con la autorización dada: cuándo pide el retroceso

  // Ejercicio guiado por el instructor (ver guiado.dart)
  List<P> guia = []; // puntos que le faltan por recorrer, en línea recta
  bool guiaReversa = false; // los recorre de cola (retroceso)
  String guiaFin = ''; // qué pasa al terminar: 'retroceso', 'rodaje' o 'empalme'
  bool libre = false; // está fuera de los nodos del grafo (lo dejó ahí una guía)
  bool giroFinal = false; // tras aterrizar hace el 180 al final de la pista, no en F

  // Vuelo
  double tFase = 0;
  bool transferido = false;
  bool fuera = false; // para quitarlo de la lista
  String? sid; // salida normalizada que vuela tras despegar (solo pista 36)
  int iSid = 0; // punto de la SID hacia el que va
  bool sidEnRecta = true; // aún sobre la pista: la SID empieza al final de la 36
  bool sinTira = false; // su tirilla ya salió del tablero aunque siga volando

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

enum Sonido { ninguno, alerta, mareo, completado, impresora }

class Transmision {
  final String quien; // indicativo, 'TORRE' o 'SISTEMA'
  final String texto; // lo que se muestra
  final String hablado; // lo que se lee (vacío = no se lee)
  final bool sistema;
  final bool controlador;
  final Sonido sonido;
  final double t;
  final bool ingles; // la dice un piloto que opera en inglés (voz en inglés)
  const Transmision({
    required this.quien,
    required this.texto,
    this.hablado = '',
    this.sistema = false,
    this.controlador = false,
    this.sonido = Sonido.ninguno,
    this.t = 0,
    this.ingles = false,
  });
}

/// Tira de progreso de vuelo.
class Tira {
  final String id; // indicativo
  final bool esLlegada;
  final String tipo; // A320, B763…
  final bool pesada;
  final String origen, destino; // OACI
  String puesto; // gate (vacío: el instructor aún no lo asignó)
  bool impresa;
  bool puestoVisible; // llegadas: oculto hasta pedirlo a Operaciones
  String hora; // HHMM: ETA en llegadas, hora puesta al imprimir en salidas
  /// Estado en tierra de la salida en la ventana Departure FPL (GND-DEP):
  /// PENDING, RQ-ATC, PUSH-BACK, TAXYING, RELEASED o TAKE OFF.
  String gndDep;
  /// Nivel autorizado (CFL) de Departure FPL; vacío = el de la tirilla.
  String cfl;
  /// Texto libre de la columna OP TEXT.
  String opText;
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
    this.puestoVisible = true,
    this.gndDep = 'PENDING',
    this.cfl = '',
    this.opText = '',
  });
  String get categoria => pesada ? 'H' : 'M';
}

class _Plan {
  final Tira tira;
  final Aerolinea aerolinea;
  double tSalida;
  final Avion? residente; // el estacionado que va a salir
  _Plan(this.tira, this.aerolinea, this.tSalida, [this.residente]);
}

const Map<String, String> tipoPorAerolinea = {
  'DWI': 'B38M', 'JBU': 'A320', 'AAL': 'B738', 'DAL': 'B738', 'UAL': 'B739', 'NKS': 'A320', 'CMP': 'B738', 'AVA': 'A320',
  'SHH': 'E190', 'RPB': 'E75L', 'FFT': 'A20N', 'IBE': 'A332', 'AEA': 'B789', 'UPS': 'B763', 'AJT': 'B763', 'FDX': 'B763',
};
const Map<String, List<String>> destinosPorAerolinea = {
  'DWI': ['SKBO', 'MMMX', 'SPJC', 'SKRG', 'MGGT', 'SEQM'], 'JBU': ['KJFK', 'KFLL', 'KBOS', 'KMCO', 'KEWR'],
  'AAL': ['KMIA', 'KCLT', 'KPHL'], 'DAL': ['KATL', 'KJFK'], 'UAL': ['KEWR', 'KIAD'], 'NKS': ['KFLL', 'KMCO'],
  'CMP': ['MPTO'], 'AVA': ['SKBO', 'SKRG'], 'SHH': ['TNCC', 'MKJP', 'TNCM', 'TNCA'],
  'RPB': ['KMIA', 'KJFK'], 'FFT': ['KMCO', 'TJSJ'], 'IBE': ['LEMD'], 'AEA': ['LEMD'],
  'UPS': ['KMIA', 'KSDF'], 'AJT': ['KMIA'], 'FDX': ['KMEM', 'KMIA'],
};

enum Dificultad { facil, normal, dificil }

/// Idioma del ejercicio, elegido antes de empezar: cada aerolínea en el suyo
/// (mixto), todos en inglés o todos en español.
enum IdiomaPractica { mixto, ingles, espanol }

class AjustesDificultad {
  final double intervaloLlegadas, intervaloSalidas;
  final int maxActivos, maxSalidas, premio;
  final double ocupacion; // parte de los puestos que arranca ocupada
  final double conflicto; // probabilidad de un retroceso en conflicto con el que llega
  final double escala; // s que el que llega pasa estacionado antes de pedir salida
  const AjustesDificultad(this.intervaloLlegadas, this.intervaloSalidas, this.maxActivos, this.maxSalidas, this.premio, this.ocupacion, this.conflicto, this.escala);
}

const Map<Dificultad, AjustesDificultad> ajustesDificultad = {
  Dificultad.facil: AjustesDificultad(240, 220, 5, 2, 100, 0.35, 0.4, 420),
  Dificultad.normal: AjustesDificultad(170, 150, 7, 3, 150, 0.65, 0.7, 270),
  Dificultad.dificil: AjustesDificultad(110, 100, 9, 4, 200, 1.0, 1.0, 150),
};

class ConfigTorre {
  final Dificultad dificultad;
  final String pistaEnUso; // '18' o '36'
  final int semilla;
  final bool traficoAutomatico;
  final int horaInicio; // segundos desde medianoche (UTC) al empezar el turno
  final bool posicionesOcultas; // la posición de las llegadas se pide a Operaciones
  /// Cada aerolínea habla su idioma (inglés o español) y la torre debe usar
  /// ese; si no, falta. Apagado: todos en español y colacionan en el idioma
  /// en que se les habló.
  final bool idiomaPorAerolinea;
  /// Con [idiomaPorAerolinea]: mixto (cada aerolínea en el suyo), solo
  /// inglés o solo español.
  final IdiomaPractica idioma;
  /// Tránsitos VFR que cruzan el aeropuerto (solo con el tráfico automático).
  final bool transitosVfr;
  /// Segundos que tarda un VFR de 10 NM de un lado a 10 NM del otro (sin
  /// contar las esperas): 600 (real) o 420 (más rápido).
  final double duracionCruceVfr;
  /// Segundos de descanso antes de que vuelva a salir un VFR que completó su ciclo.
  final double descansoVfr;
  /// Ejercicio guiado: el instructor mueve los aviones a mano y los pilotos
  /// no hablan solos (ver guiado.dart).
  final bool guiado;
  /// Turno libre con autorizaciones ATC: las salidas llaman primero pidiendo
  /// la autorización y [minutosRetrocesoAtc] minutos después de recibirla
  /// piden el retroceso (pedido de wellington, 2026-12-18).
  final bool autorizacionesAtc;
  final int minutosRetrocesoAtc;
  const ConfigTorre({
    this.dificultad = Dificultad.facil,
    this.pistaEnUso = '18',
    this.semilla = 0,
    this.traficoAutomatico = true,
    this.horaInicio = 12 * 3600,
    this.posicionesOcultas = true,
    this.idiomaPorAerolinea = true,
    this.idioma = IdiomaPractica.mixto,
    this.transitosVfr = true,
    this.duracionCruceVfr = 600,
    this.descansoVfr = 300,
    this.guiado = false,
    this.autorizacionesAtc = false,
    this.minutosRetrocesoAtc = 2,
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
  transitoVista,
  expedite,
  listoDespegue, // «confirm, ready for departure?»: el piloto contesta y nada más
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
  int instruccionesBuenas = 0; // +1 punto cada una, sin sonido
  bool _negada = false;
  Orden? _ultimaOrden;
  Accion? _ultimaAccion;
  String? _fallida;
  double _tFallida = -100;
  int aterrizados = 0;
  int despegados = 0;
  bool terminado = false;
  String motivoFin = '';
  P? posChoque;
  String ultimoError = '';
  double tUltimoError = -100;
  late int vientoDir;
  late int vientoVel;

  /// QNH del turno en centésimas de pulgada (2990 a 3000 = 29.90 a 30.00).
  late int qnh;
  String get qnhTexto => (qnh / 100).toStringAsFixed(2);

  /// Barra de parada roja en el punto de espera delta. Encendida, nadie
  /// entra a la pista por delta; ordenarlo con ella encendida es falta.
  /// Arranca encendida con la pista 36 en uso (en la 18 apagada).
  bool barraDelta = false;

  /// Ejercicio de personal en pista: quiénes están dentro del área de
  /// seguridad. Con alguien, nadie entra a la pista ni aterriza.
  List<String> Function()? personalEnPista;
  List<String> get _personal => personalEnPista?.call() ?? const [];

  /// La torre manda a las llegadas a la posición que quiera, sin pedirla a
  /// Operaciones: el piloto acepta cualquiera que esté libre.
  bool gateLibre = false;

  /// Aproximaciones RNAV (GNSS) pistas 18 y 36: lo que se dibuja y por dónde
  /// entran las llegadas. Todo encendido por defecto.
  late final AproximacionRnav rnav = AproximacionRnav(cartaRnav18, grafo.nodos['T18']!);
  late final AproximacionRnav rnav36 = AproximacionRnav(cartaRnav36, grafo.nodos['T36']!);

  /// Salidas normalizadas (SID 5L) de la pista 36: dibujo y vuelo.
  late final SalidasSid sids = SalidasSid(grafo.nodos['T36']!, grafo.nodos['T18']!);

  /// Salidas normalizadas (SID 5J) de la pista 18: dibujo y vuelo.
  late final SalidasSid sids18 = SalidasSid(grafo.nodos['T18']!, grafo.nodos['T36']!, pista: '18');

  /// SID de la pista [pista] (null si no tiene).
  SalidasSid? sidsDePista(String pista) => switch (pista) {
        '36' => sids,
        '18' => sids18,
        _ => null,
      };

  /// SID de la pista en uso.
  SalidasSid? get sidsEnUso => sidsDePista(enUso.nombre);

  /// RNAV de la pista [p] (o null si no tiene).
  AproximacionRnav? rnavDe(Pista p) => switch (p.nombre) {
        '18' => rnav,
        '36' => rnav36,
        _ => null,
      };

  /// RNAV de la pista en uso.
  AproximacionRnav? get rnavEnUso => rnavDe(enUso);

  /// RNAV de la pista [p] si [rama] es una de sus ramas.
  AproximacionRnav? _rnavRama(Pista p, String? rama) {
    final r = rnavDe(p);
    return rama != null && r != null && r.ramas.contains(rama) ? r : null;
  }
  bool _ingles = false; // la orden en curso se dijo en inglés

  /// Ejercicio guiado por el instructor: él mueve los aviones (retroceso,
  /// rodaje, llegadas, VFR) y los pilotos solo hablan cuando él lo indica.
  /// Lo que dice el estudiante se anota en el registro y nada más.
  late bool guiado = config.guiado;
  String _callado = ''; // lo último que un piloto habría dicho (ejercicio guiado)

  double _etaLlegada = 5 + distEntrada / 68; // cuándo toca el umbral la próxima llegada
  double _tSalida = 25;
  final Set<String> _paraLlegada = {}; // puestos prometidos a llegadas
  final List<(double, Avion)> _conflictos = []; // retrocesos provocados
  int _orden = 0;
  final Set<String> _reservados = {};
  final List<Tira> tiras = [];
  final List<_Plan> _plan = [];

  /// Tránsitos VFR en el aire y tiras rosas del panel (ver vfr.dart).
  final List<TransitoVfr> vfr = [];
  final List<TiraVfr> tirasVfr = [];
  /// La última orden fue información de tránsito: a quién y sobre quién.
  (TransitoVfr, TransitoVfr)? ultimaInfoVfr;
  int _nTiraVfr = 0;
  late final Random _rndVfr;
  double _proximoVfr = 0;
  bool _primerosVfr = false;
  bool _vfrEstuvoApagado = false;
  final List<(double, bool)> _vfrPorSalir = []; // (cuándo, desde el oeste)
  /// VFR que aparecen solos. Arranca según la config; en la clase con
  /// instructor (sin tráfico automático) el instructor lo enciende.
  late bool vfrAutomatico = config.traficoAutomatico && config.transitosVfr;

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

  /// ¿Ya se sabe a qué posición va? Las salidas siempre; las llegadas cuando
  /// Operaciones la dio (o el controlador la dijo bien).
  bool puestoConocido(Avion a) => !a.esLlegada || (tira(a.id)?.puestoVisible ?? true);

  /// Operaciones dio la posición de ese vuelo: ya se ve en su tirilla.
  void revelarPuesto(String id) {
    final t = tira(id);
    if (t != null && t.puesto.isNotEmpty) t.puestoVisible = true;
  }

  String _puestoTxt(Avion a) => puestoConocido(a) && a.puesto.isNotEmpty ? posicionEscrita(a.puesto) : 'su posición';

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
      puestoVisible: !llegada || !config.posicionesOcultas,
      hora: llegada ? _hhmm(minutosReloj + (enSegundos / 60).round()) : '',
    );
    tiras.add(t);
    return t;
  }

  /// «Imprime» la tira de una salida. La hora (HHMM) debe ser al menos 30
  /// minutos después de la hora actual. Devuelve null si quedó impresa, o el
  /// motivo si no. [desde]: minuto del día desde el que se cuentan los 30
  /// (por defecto, la hora actual; la Planning Window pasa la de cuando se
  /// empezó a escribir, para que no falle si el reloj avanzó mientras tanto).
  String? imprimirTira(String id, String hhmm, {int? desde}) {
    final t = tira(id);
    if (t == null) return 'Esa tira ya no existe.';
    final limpio = hhmm.replaceAll(RegExp(r'[^0-9]'), '');
    if (limpio.length != 4) return 'Escriba la hora con cuatro cifras, por ejemplo ${_hhmm(minutosReloj + 30)}.';
    final h = int.parse(limpio.substring(0, 2)), m = int.parse(limpio.substring(2));
    if (h > 23 || m > 59) return 'Hora no válida.';
    final base = desde ?? minutosReloj;
    var dif = h * 60 + m - base;
    if (dif < -720) dif += 1440; // pasa la medianoche
    if (dif < 30) return 'La hora debe ser al menos 30 minutos después de la actual (${_hhmm(base + 30)} o más).';
    t.impresa = true;
    t.hora = limpio;
    return null;
  }

  MotorTorre([this.config = const ConfigTorre()]) {
    _rnd = Random(config.semilla == 0 ? null : config.semilla);
    // Aparte de _rnd, para no cambiar el tráfico de las semillas de siempre.
    _rndVfr = Random(config.semilla == 0 ? null : config.semilla * 17 + 3);
    _proximoVfr = 45 + _rndVfr.nextDouble() * 60;
    aj = ajustesDificultad[config.dificultad]!;
    final t18 = grafo.nodos['T18']!, t36 = grafo.nodos['T36']!;
    final largo = t18.dist(t36);
    final d18 = (t36 - t18) * (1 / largo);
    final d36 = d18 * -1;
    double s18(String n) => (grafo.nodos[n]!.x - t18.x) * d18.x + (grafo.nodos[n]!.y - t18.y) * d18.y;
    final sC = s18('R_C'), sD = s18('R_D'), sN = s18('R_N');
    // Velocidad constante en final: de 15 NM al umbral en 4 min 50 s.
    double vel(double sSalida, double largoLibrar) => distEntrada / tiempoQuinceMillas;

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
        giroEn: 'R_F', // pasa de delta y gira 180° frente a foxtrot
        sGiro: s18('R_F'),
        sOrdenGiro: sD - 30,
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
        sOrdenLibrar: largo - sD + 20, // ya cruzó delta
      ),
    };
    enUso = pistas[config.pistaEnUso] ?? pistas['18']!;
    barraDelta = enUso.nombre == '36';
    final base = enUso.nombre == '18' ? 170 : 350;
    vientoDir = ((base + _rnd.nextInt(5) * 10 - 20) % 360);
    if (vientoDir == 0) vientoDir = 360;
    vientoVel = 5 + _rnd.nextInt(9);
    // Aparte de _rnd, para no cambiar el tráfico de las semillas de siempre.
    qnh = 2990 + Random(config.semilla == 0 ? null : config.semilla * 31 + 7).nextInt(11);
    _etaLlegada = 5 + distEntrada / enUso.velAproximacion;
    _poblar();
    _sistema('Turno iniciado. Pista en uso ${enUso.nombre}. Viento ${vientoDir.toString().padLeft(3, '0')}° a $vientoVel nudos. QNH $qnhTexto.');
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
    _negada = true;
    faltas++;
    puntos -= 50;
    ultimoError = 'Falta: $texto (−50)';
    tUltimoError = tiempo;
    _sistema('Falta: $texto (−50)', sonido: Sonido.mareo);
  }

  /// ¿Opera en inglés este avión? Depende del idioma del ejercicio: mixto
  /// (el de su aerolínea), solo inglés o solo español.
  bool hablaIngles(Avion a) {
    switch (config.idioma) {
      case IdiomaPractica.ingles:
        return true;
      case IdiomaPractica.espanol:
        return false;
      case IdiomaPractica.mixto:
        return a.aerolinea.ingles;
    }
  }

  /// Habla el piloto en el idioma de su aerolínea: [en] si opera en inglés.
  void _piloto(Avion a, String texto, [String? hablado, String? en, bool colacion = false]) {
    if (guiado) {
      _callado = texto; // en el ejercicio guiado solo habla si el instructor lo indica
      return;
    }
    final ingles = config.idiomaPorAerolinea ? hablaIngles(a) : colacion && _ingles;
    if (ingles && en != null) {
      _cola.add(Transmision(quien: a.id, texto: en, hablado: habladoIngles(en), t: tiempo, ingles: true));
      return;
    }
    _cola.add(Transmision(quien: a.id, texto: texto, hablado: hablado ?? texto, t: tiempo));
  }

  String _ind(Avion a) => indicativoEscrito(a.id);
  String _indH(Avion a) => indicativoHablado(a.id);

  /// Colación: muestra «texto, JetBlue 1164.» y lee con el número en pares.
  /// [en]: la colación en inglés, para las aerolíneas que operan en inglés.
  void _colacion(Avion a, String texto, [String? hablado, String? en]) {
    if (texto.startsWith('Negativo') || texto.startsWith('Hay un tránsito')) _negada = true;
    // Si la torre le dio el QNH, el piloto lo colaciona tal como lo oyó.
    final q = _ultimaOrden?.qnh;
    if (q != null && !_negada && !_qnhColacionado) {
      _qnhColacionado = true;
      final cifras = '$q'.split('');
      hablado = '${hablado ?? texto}, QNH ${cifras.map((c) => _cifrasEs[int.parse(c)]).join(' ')}';
      texto = '$texto, QNH $q';
      if (en != null) en = '$en, QNH ${cifras.map((c) => _cifrasIn[int.parse(c)]).join(' ')}';
      if (q != qnh) _sistema('Ojo: dio QNH $q a ${_ind(a)}; el QNH del turno es $qnh.');
    }
    _piloto(a, '$texto, ${_ind(a)}.', '${hablado ?? texto}, ${_indH(a)}.', en == null ? null : '$en, ${_ind(a)}.', true);
  }

  /// Enciende o apaga la barra de parada de delta.
  void cambiarBarraDelta([bool? encendida]) {
    barraDelta = encendida ?? !barraDelta;
    _sistema(barraDelta ? 'Barra de parada en delta ENCENDIDA.' : 'Barra de parada en delta apagada.');
  }

  /// ¿Esta autorización lo hace entrar a la pista por delta?
  bool _entraPorDelta(Avion a) {
    if (a.fase != Fase.puntoEspera && a.fase != Fase.rodandoSalida) return false;
    if (a.fase == Fase.puntoEspera) return a.nodoActual == 'D_H';
    return a.nodoEspera == 'D_H';
  }

  /// Con la barra de delta encendida el piloto no entra: falta para la torre.
  bool _barraEncendidaPara(Avion a) {
    if (!barraDelta) return false;
    _falta('ordenó a ${_ind(a)} entrar a la pista por delta con la barra de parada encendida');
    _colacion(a, 'Negativo, barra de parada encendida en delta', null, 'Negative, stop bar lit at delta');
    return true;
  }

  /// Quiso meter a [a] en la pista con personal dentro.
  bool _pistaConPersonal(Avion a) {
    _falta('autorizó a ${_ind(a)} a entrar a la pista con ${_personal.join(' y ')} dentro');
    _colacion(a, 'Negativo, hay vehículos en la pista', null, 'Negative, vehicles on the runway');
    return true;
  }

  String _pistaTxt(Pista p) => 'pista ${p.nombre}';
  String _pistaH(Pista p) => 'pista ${pistaHablada(p.nombre)}';
  String _pistaEn(Pista p) => 'runway ${p.nombre}';

  bool _puestoOcupado(String puesto, [Avion? excepto]) {
    for (final b in aviones) {
      if (b == excepto || b.fuera || b.puesto != puesto) continue;
      if (b.fase == Fase.enPuesto || b.fase == Fase.estacionado || b.fase == Fase.retrocediendo) return true;
    }
    return false;
  }

  bool _sobrePista(Avion b) {
    if (b.libre && _enTierraFuera.contains(b.fase)) return _sobrePistaGeom(b.pos);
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
        if (e != null && barraDelta && b.dTramo == 0 && e.a == 'D_H') return false; // detenido en la barra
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
      if (_reservados.contains(p) || _paraLlegada.contains(p) || _puestoOcupado(p)) continue;
      return p;
    }
    return null;
  }

  /// Aeropuerto lleno: a la llegada se le promete el puesto de uno que va a
  /// salir. Tendrá que sacarlo antes de que el otro entre.
  String? _puestoPorLiberar(Aerolinea al) {
    for (final pl in _plan) {
      final p = pl.tira.puesto;
      if (pl.residente != null && pl.aerolinea.carga == al.carga && !_paraLlegada.contains(p)) return p;
    }
    final res = aviones.where((a) => a.residente && !a.fuera && a.aerolinea.carga == al.carga && !_paraLlegada.contains(a.puesto)).toList();
    if (res.isEmpty) return null;
    final r = res[_rnd.nextInt(res.length)];
    if (!_plan.any((pl) => pl.residente == r)) _planear(r, tiempo + 30 + _rnd.nextInt(60));
    return r.puesto;
  }

  Aerolinea _aerolineaAlAzar({bool? carga}) {
    // Dominican y JetBlue pesan más; luego Delta, American, Avianca, Air Europa,
    // UPS y FedEx; el resto de carga y pesadas, menos.
    const pesos = {'DWI': 7, 'JBU': 7, 'DAL': 5, 'AAL': 5, 'AVA': 5, 'AEA': 3, 'UPS': 3, 'FDX': 3};
    final bolsa = <Aerolinea>[];
    for (final a in aerolineas) {
      if (carga != null && a.carga != carga) continue;
      final peso = pesos[a.codigo] ?? (a.carga || a.pesada ? 1 : 3);
      for (var i = 0; i < peso; i++) {
        bolsa.add(a);
      }
    }
    return bolsa[_rnd.nextInt(bolsa.length)];
  }

  /// Al empezar, parte de los puestos (todos en difícil) ya tiene un avión.
  void _poblar() {
    if (!config.traficoAutomatico) return;
    for (final lista in [mdsdPuestosTerminal, mdsdPuestosCarga]) {
      final puestos = List<String>.from(lista)..shuffle(_rnd);
      final n = (puestos.length * aj.ocupacion).round();
      for (final p in puestos.take(n)) {
        _estacionar(_aerolineaAlAzar(carga: lista == mdsdPuestosCarga), p);
      }
    }
  }

  Avion _estacionar(Aerolinea al, String p) {
    final pp = grafo.nodos['P_$p']!, pc = grafo.nodos['C_$p']!;
    final a = Avion(
      id: _idNuevo(al),
      aerolinea: al,
      pesada: al.pesada,
      esLlegada: false,
      orden: _orden++,
      fase: Fase.estacionado,
      pos: pp,
      rumbo: atan2(pp.y - pc.y, pp.x - pc.x),
      puesto: p,
      pista: enUso,
    )..residente = true;
    aviones.add(a);
    return a;
  }

  _Plan _planear(Avion r, double t) {
    final pl = _Plan(_crearTira(r.aerolinea, _idSalida(r), r.puesto, false), r.aerolinea, t, r);
    _plan.add(pl);
    _plan.sort((a, b) => a.tSalida.compareTo(b.tSalida));
    return pl;
  }

  /// Para pruebas: planea ya la salida de un estacionado y devuelve su tira.
  Tira planearSalida(Avion r) => _planear(r, tiempo).tira;

  /// El estacionado pide retroceso: pasa a ser una salida.
  Avion? _sacar(_Plan pl) {
    _plan.remove(pl);
    pl.residente?.fuera = true;
    return crearSalida(aerolinea: pl.aerolinea, puesto: pl.tira.puesto, id: pl.tira.id, conAtc: config.autorizacionesAtc);
  }

  /// Para evaluar al controlador: cuando una llegada va hacia su puesto, un
  /// vecino pide retroceso justo entonces.
  void _provocarConflicto(Avion a) {
    if (!config.traficoAutomatico || a.conflictoHecho) return;
    a.conflictoHecho = true;
    if (_rnd.nextDouble() > aj.conflicto) return;
    final lista = a.aerolinea.carga ? mdsdPuestosCarga : mdsdPuestosTerminal;
    final i = lista.indexOf(a.puesto);
    final cerca = <Avion>[];
    for (final b in aviones) {
      if (!b.residente || b.fuera) continue;
      final k = lista.indexOf(b.puesto);
      if (k >= 0 && k != i && (k - i).abs() <= 3) cerca.add(b);
    }
    if (cerca.isEmpty) return;
    cerca.sort((x, y) => (lista.indexOf(x.puesto) - i).abs().compareTo((lista.indexOf(y.puesto) - i).abs()));
    _conflictos.add((tiempo + 5 + _rnd.nextInt(8), cerca.first));
  }

  /// El que llegó sale con el número siguiente (llegó 212, sale 213).
  String _idSalida(Avion r) {
    final n = r.esLlegada ? int.tryParse(r.id.substring(3)) : null;
    if (n != null) {
      final s = '${n + 1}';
      final usados = [...aviones.where((a) => a != r).map((a) => a.id), ...tiras.map((t) => t.id)];
      final choca = usados.any((x) => x.substring(3) == s || x.substring(3).startsWith(s) || s.startsWith(x.substring(3)));
      if (s.length <= 4 && !s.contains('18') && !s.contains('36') && !choca) return '${r.aerolinea.codigo}$s';
    }
    return _idNuevo(r.aerolinea);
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

  /// Rama RNAV al azar de la pista [p]. Las llegadas siempre siguen la RNAV;
  /// el menú solo decide qué se dibuja.
  String? _ramaAlAzar(Pista p) {
    final r = rnavDe(p);
    if (r == null) return null;
    return r.ramas[_rnd.nextInt(r.ramas.length)];
  }

  P _posAprox(Pista p, double d, double radial, [String? rama]) {
    final r = _rnavRama(p, rama);
    if (r != null) return r.posicion(rama!, d);
    if (d <= distEntrada) return p.punto(-d);
    final base = p.punto(-distEntrada);
    final ang = atan2(-p.dir.y, -p.dir.x) + radial;
    return base + P(cos(ang), sin(ang)) * (d - distEntrada);
  }

  void _llamarEnFinal(Avion a) {
    a.llamo = true;
    _piloto(
      a,
      '$nombreTorre, ${_ind(a)}, en final ${_pistaTxt(a.pista)}.',
      '$nombreTorre, ${_indH(a)}, en final ${_pistaH(a.pista)}.',
      '$torreEn, ${_ind(a)}, on final ${_pistaEn(a.pista)}.',
    );
  }

  Avion? crearLlegada({Aerolinea? aerolinea, String? puesto, double? distancia, String? id, double radial = 0, bool sinPuesto = false}) {
    final al = aerolinea ?? _aerolineaAlAzar();
    final p = sinPuesto ? '' : (puesto ?? _puestoLibre(al) ?? _puestoPorLiberar(al));
    if (p == null) return null;
    if (p.isNotEmpty) _paraLlegada.add(p);
    final d = distancia ?? distEntrada;
    final rama = _ramaAlAzar(enUso);
    final a = Avion(
      id: id ?? _idNuevo(al),
      aerolinea: al,
      pesada: al.pesada,
      esLlegada: true,
      orden: _orden++,
      fase: Fase.enFinal,
      pos: _posAprox(enUso, d, radial, rama),
      rumbo: rama != null ? rnavDe(enUso)!.rumbo(rama, d) : enUso.angulo,
      puesto: p,
      pista: enUso,
    )
      ..distFinal = d
      ..radial = radial
      ..rama = rama
      ..vel = enUso.velAproximacion;
    aviones.add(a);
    final t15 = distEntrada / enUso.velAproximacion;
    _crearTira(al, a.id, p, true, enSegundos: d <= distEntrada ? d / enUso.velAproximacion : t15 + (d - distEntrada) / velLejos);
    if (d <= distEntrada) _llamarEnFinal(a);
    return a;
  }

  /// Con [conAtc] el piloto pide primero la autorización ATC y el retroceso
  /// lo pide después (ver [ConfigTorre.autorizacionesAtc]).
  Avion? crearSalida({Aerolinea? aerolinea, String? puesto, String? id, bool conAtc = false}) {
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
    final atc = conAtc ? autorizacionAtc(a) : null;
    if (atc != null) {
      a.pideAtc = true;
      final (es, esH) = atc.copiaCon(idiomaIngles: false).llamada();
      final (en, _) = atc.copiaCon(idiomaIngles: true).llamada();
      _piloto(a, es, esH, en);
    } else {
      _pedirRetroceso(a);
    }
    return a;
  }

  /// Una salida que ya va rodando desde detrás de [puesto] al punto de espera
  /// de la pista en uso, sin decir nada (ejercicio de personal en pista).
  Avion? ponerRodando({required Aerolinea aerolinea, required String puesto}) {
    final desde = 'C_$puesto', espera = enUso.esperaDefecto;
    final ruta = grafo.ruta(desde, espera);
    if (ruta == null || ruta.length < 2) return null;
    final p0 = grafo.nodos[ruta[0]]!, p1 = grafo.nodos[ruta[1]]!;
    final a = Avion(
      id: _idNuevo(aerolinea),
      aerolinea: aerolinea,
      pesada: aerolinea.pesada,
      esLlegada: false,
      orden: _orden++,
      fase: Fase.rodandoSalida,
      pos: p0,
      rumbo: atan2(p1.y - p0.y, p1.x - p0.x),
      puesto: puesto,
      pista: enUso,
    )
      ..ruta = ruta
      ..nodoEspera = espera;
    aviones.add(a);
    _crearTira(aerolinea, a.id, puesto, false);
    return a;
  }

  void _pedirRetroceso(Avion a) {
    final p = a.puesto;
    _piloto(
      a,
      '$nombreTorre, ${_ind(a)}, en posición ${posicionEscrita(p)}, listos para retroceso y encendido.',
      '$nombreTorre, ${_indH(a)}, en posición ${posicionHablada(p)}, listos para retroceso y encendido.',
      '$torreEn, ${_ind(a)}, position ${posicionEscrita(p)}, ready for push back and start up.',
    );
  }

  /// La autorización ATC que le corresponde a la salida [a], con los datos de
  /// su tirilla: destino, SID (5L con la 36, 5J con la 18), nivel (CFL o el pedido),
  /// código del transpondedor y frecuencia de salida 119.3.
  Autorizacion? autorizacionAtc(Avion a) {
    final t = tira(a.id);
    if (t == null || a.id.length < 4) return null;
    final d = datosTirilla(t, pista: enUso.nombre);
    return Autorizacion(
      aerolinea: a.aerolinea.codigo,
      numero: a.id.substring(3),
      tipo: t.tipo,
      destino: t.destino,
      sid: d.sid,
      nivel: t.cfl.isNotEmpty ? t.cfl : d.nivel,
      codigo: d.transpondedor,
      frecuencia: '119.3',
      idiomaIngles: hablaIngles(a),
    );
  }

  /// La torre le da la autorización ATC a [a]. Vale si tiene al menos
  /// [minimoAtcTurno] elementos bien, aunque alguno se haya dicho mal.
  bool _ordenAtc(Avion a, String texto) {
    final atc = autorizacionAtc(a);
    if (atc == null) return false;
    // Lo dicho en varias transmisiones se suma: el micrófono puede cortar la
    // autorización en una pausa.
    final r = revisarAtcTurno(atc, texto).conLoDicho(a.atcDicho, enPiesAntes: a.atcEnPies);
    String lista(List<Parte> l) => l.map((p) => r.motivos[p] ?? nombreParte(p)).join(' ');
    if (!r.aceptada) {
      a.atcDicho.addAll(r.bien);
      a.atcEnPies = r.enPies;
      a.tAtcIncompleta = tiempo;
      _colacion(a, 'Negativo, confirme la autorización', null, 'Negative, confirm the clearance');
      _alerta('Autorización ATC de ${_ind(a)} incompleta: ${r.buenas} de ${r.total} elementos bien (hacen falta $minimoAtcTurno). ${lista(r.mal)}');
      return true;
    }
    a.pideAtc = false;
    a.tLlamaRetroceso = tiempo + config.minutosRetrocesoAtc * 60;
    final dada = r.enPies ? atc.copiaCon(nivel: '150') : atc;
    final (es, esH) = dada.copiaCon(idiomaIngles: false).colacion();
    final (en, _) = dada.copiaCon(idiomaIngles: true).colacion();
    _piloto(a, es, esH, en, true);
    _sistema(r.mal.isEmpty
        ? 'Autorización ATC de ${_ind(a)} correcta (${r.buenas} de ${r.total}).'
        : 'Autorización ATC de ${_ind(a)} aceptada (${r.buenas} de ${r.total} bien). Revise: ${lista(r.mal)}');
    return true;
  }

  /// Distancia por recorrer de quien tocará el umbral dentro de [t] segundos.
  double _distanciaA(double t) {
    final t15 = distEntrada / enUso.velAproximacion;
    return t <= t15 ? t * enUso.velAproximacion : distEntrada + (t - t15) * velLejos;
  }

  void _trafico(double dt) {
    if (!config.traficoAutomatico) return;
    final vivos = aviones.where((a) => !a.fuera && a.fase != Fase.estacionado && a.fase != Fase.enVuelo && !(a.fase == Fase.enFinal && a.distFinal > distEntrada)).toList();
    if (_tSalida > 0) _tSalida -= dt;
    // Llegadas: un tren con 15 millas entre una y otra. Cuando la primera toca
    // el umbral, la siguiente está a 15 millas. Se ven desde 50 millas.
    final t15 = distEntrada / enUso.velAproximacion;
    final horizonte = t15 + (distVisible - distEntrada) / velLejos;
    while (_etaLlegada - tiempo <= horizonte) {
      if (aviones.where((a) => !a.fuera && (a.fase == Fase.enFinal || a.fase == Fase.frustrada)).length >= 4) {
        _etaLlegada += 60; // el cielo ya está lleno: la siguiente se demora
        break;
      }
      final falta = max(_etaLlegada - tiempo, t15);
      final a = crearLlegada(distancia: _distanciaA(falta), radial: (_rnd.nextDouble() * 2 - 1) * 2.1);
      if (a == null) {
        _etaLlegada += 60;
        break;
      }
      _etaLlegada = tiempo + falta + t15;
    }
    // Retrocesos provocados por una llegada.
    for (final c in List.of(_conflictos)) {
      if (tiempo < c.$1) continue;
      _conflictos.remove(c);
      final r = c.$2;
      if (r.fuera || !r.residente) continue;
      final ya = _plan.where((pl) => pl.residente == r).toList();
      _sacar(ya.isNotEmpty ? ya.first : _planear(r, tiempo));
    }
    // Plan de salidas: sus tiras aparecen en la lista antes de que llamen.
    // Salen los que están estacionados (también los de carga).
    while (_plan.length < 3) {
      final libres = aviones.where((a) => a.residente && !a.fuera && a.tListo <= tiempo && !_plan.any((pl) => pl.residente == a)).toList();
      final base = _plan.isEmpty ? max(tiempo + _tSalida, tiempo + 5) : _plan.last.tSalida;
      final t = _plan.isEmpty ? base : base + aj.intervaloSalidas * (0.85 + _rnd.nextDouble() * 0.3);
      if (libres.isNotEmpty) {
        _planear(libres[_rnd.nextInt(libres.length)], t);
        continue;
      }
      if (aviones.any((a) => a.residente && !a.fuera)) break;
      final al = _aerolineaAlAzar();
      final p = _puestoLibre(al);
      if (p == null) break;
      _reservados.add(p);
      _plan.add(_Plan(_crearTira(al, _idNuevo(al), p, false), al, t));
    }
    if (_plan.isNotEmpty && tiempo >= _plan.first.tSalida) {
      final salidas = vivos.where((a) => !a.esLlegada).length;
      if (vivos.length < aj.maxActivos && salidas < aj.maxSalidas) {
        _sacar(_plan.first);
      } else {
        for (final pl in _plan) {
          pl.tSalida += 5;
        }
      }
    }
  }

  // ------------------------------------------------------------ instructor
  // En la clase con instructor no hay tráfico automático: el instructor pone
  // las llegadas, decide quién pide salida y qué puestos están ocupados.

  /// Puesto con un avión (estacionado, pidiendo retroceso o retrocediendo).
  bool puestoOcupado(String puesto) => _puestoOcupado(puesto);

  /// Puesto prometido a una llegada o reservado para una salida.
  bool puestoComprometido(String puesto) => _paraLlegada.contains(puesto) || _reservados.contains(puesto);

  /// El instructor le da (o cambia) el puesto a una llegada. Devuelve null si
  /// quedó asignado, o el motivo si no.
  String? asignarPuesto(String id, String puesto) {
    final a = avion(id);
    if (a == null || !a.esLlegada) return 'Ese vuelo no es una llegada activa.';
    if (a.fase == Fase.estacionado || (a.fase == Fase.rodandoLlegada && a.ruta.isNotEmpty && a.ruta.last.startsWith('P_'))) {
      return '${_ind(a)} ya va a su posición.';
    }
    if (!mdsdPuestosTerminal.contains(puesto) && !mdsdPuestosCarga.contains(puesto)) return 'Esa posición no existe.';
    if (puesto != a.puesto) {
      if (_llegadaVaA(puesto, a)) return '${posicionEscrita(puesto)} ya es de otra llegada.';
      // En el aire se le puede dar una posición ocupada: el que está ahí
      // tendrá que salir antes de que llegue.
      final enAire = a.fase == Fase.enFinal || a.fase == Fase.frustrada;
      if (!enAire && (_puestoOcupado(puesto) || puestoComprometido(puesto))) return '${posicionEscrita(puesto)} no está libre.';
    }
    if (a.puesto.isNotEmpty) _paraLlegada.remove(a.puesto);
    final cambio = a.puesto.isNotEmpty && a.puesto != puesto;
    a.puesto = puesto;
    _paraLlegada.add(puesto);
    final t = tira(id);
    if (t != null) {
      t.puesto = puesto;
      if (cambio) t.puestoVisible = !config.posicionesOcultas;
    }
    return null;
  }

  /// Otra llegada (aún no estacionada) va a ese puesto.
  bool _llegadaVaA(String puesto, [Avion? excepto]) =>
      aviones.any((b) => b != excepto && !b.fuera && b.esLlegada && b.fase != Fase.estacionado && b.puesto == puesto);

  /// El instructor hace que un avión estacionado llame para salir.
  Avion? pedirSalida(String id) {
    for (final r in aviones) {
      if (r.id != id || r.fuera || r.fase != Fase.estacionado) continue;
      if (!r.residente) {
        // Recién llegado: ya puede salir.
        r.residente = true;
        _paraLlegada.remove(r.puesto);
        tiras.removeWhere((t) => t.id == r.id);
      }
      final ya = _plan.where((pl) => pl.residente == r).toList();
      return _sacar(ya.isNotEmpty ? ya.first : _planear(r, tiempo));
    }
    return null;
  }

  /// Pone un avión estacionado en un puesto libre.
  Avion? estacionarEn(String puesto, {Aerolinea? aerolinea}) {
    if (grafo.nodos['P_$puesto'] == null) return null;
    if (_puestoOcupado(puesto) || puestoComprometido(puesto)) return null;
    final carga = mdsdPuestosCarga.contains(puesto);
    return _estacionar(aerolinea ?? _aerolineaAlAzar(carga: carga), puesto);
  }

  /// Quita el avión estacionado de un puesto (si no está ya pidiendo salida).
  bool vaciarPuesto(String puesto) {
    var hecho = false;
    for (final a in aviones) {
      if (a.fuera || a.puesto != puesto || a.fase != Fase.estacionado) continue;
      a.fuera = true;
      _plan.removeWhere((pl) => pl.residente == a);
      tiras.removeWhere((t) => t.id == a.id);
      if (!_llegadaVaA(puesto)) _paraLlegada.remove(puesto);
      hecho = true;
    }
    return hecho;
  }

  /// Llegada puesta por el instructor a [millas] del umbral. [puesto] vacío =
  /// sin puesto todavía; null = uno libre al azar.
  Avion? ponerEnFinal({Aerolinea? aerolinea, double millas = 10, String? puesto}) {
    // Ocupado sí vale (la llegada está en el aire); de otra llegada, no.
    if (puesto != null && puesto.isNotEmpty && _llegadaVaA(puesto)) return null;
    return crearLlegada(
      aerolinea: aerolinea,
      puesto: puesto == null || puesto.isEmpty ? null : puesto,
      sinPuesto: puesto != null && puesto.isEmpty,
      distancia: millas.clamp(3, 50) * nm,
      radial: millas > 15 ? (_rnd.nextDouble() * 2 - 1) * 1.2 : 0,
    );
  }

  // ------------------------------------------------------------ VFR

  /// Pone un tránsito VFR (para el instructor y las pruebas). [distancia]:
  /// a qué distancia de la estación aparece (llama a 10 NM).
  String descripcionVfrDe(TransitoVfr v) => descripcionVfr(v);

  TransitoVfr? crearVfr({String? id, String? tipo, bool? desdeOeste, bool? ingles, int? altitud, double distancia = distAparicionVfr}) =>
      _crearVfr(id: id, tipo: tipo, desdeOeste: desdeOeste, ingles: ingles, altitud: altitud, distancia: distancia);

  TransitoVfr? transitoVfr(String id) {
    for (final v in vfr) {
      if (v.id == id && !v.fuera) return v;
    }
    return null;
  }

  /// Tira rosa nueva, vacía: el controlador la llena a mano.
  TiraVfr nuevaTiraVfr() {
    final t = TiraVfr(++_nTiraVfr);
    tirasVfr.add(t);
    return t;
  }

  void quitarTiraVfr(TiraVfr t) => tirasVfr.remove(t);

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
    _traficoVfr();
    for (final v in List<TransitoVfr>.from(vfr)) {
      if (!v.fuera) _moverVfr(v, dt);
    }
    for (final v in vfr.where((v) => v.fuera)) {
      _vfrTermino(v);
    }
    vfr.removeWhere((v) => v.fuera);
    for (final a in List<Avion>.from(aviones)) {
      if (a.fuera) continue;
      a.tFase += dt;
      _mover(a, dt);
    }
    _choques();
    for (final a in aviones) {
      if (a.fuera || a.sinTira) tiras.removeWhere((t) => t.id == a.id);
    }
    aviones.removeWhere((a) => a.fuera);
  }

  void _fase(Avion a, Fase f) {
    a.fase = f;
    a.tFase = 0;
    // «Expedite» vale hasta que se detiene donde iba.
    const paradas = {Fase.puntoEspera, Fase.estacionado, Fase.alineado, Fase.pistaLibre, Fase.enPuesto, Fase.despegando};
    if (paradas.contains(f)) a.expedite = false;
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
    if (_moverGuia(a, dt)) return;
    switch (a.fase) {
      case Fase.enFinal:
        if (a.distFinal > distEntrada) {
          // Aproximando desde su cuadrante hacia el final de 15 millas.
          a.vel = velLejos;
          a.distFinal -= a.vel * dt;
          final antes = a.pos;
          a.pos = _posAprox(p, a.distFinal, a.radial, a.rama);
          if (a.distFinal > distEntrada) a.rumbo = atan2(a.pos.y - antes.y, a.pos.x - antes.x);
          a.altitud = min(12000, a.distFinal * 0.0524 * 3.281);
          break;
        }
        if (!a.llamo) _llamarEnFinal(a);
        a.vel = p.velAproximacion;
        a.distFinal -= a.vel * dt;
        final rn = _rnavRama(p, a.rama);
        if (rn != null && a.distFinal > 0) {
          // Sigue la RNAV: rama, punto intermedio, punto de final y umbral.
          a.pos = rn.posicion(a.rama!, a.distFinal);
          a.rumbo = rn.rumbo(a.rama!, a.distFinal);
        } else {
          a.pos = p.punto(-a.distFinal);
          a.rumbo = p.angulo;
        }
        a.altitud = max(0, a.distFinal * 0.0524 * 3.281);
        if (!a.avisoCorta && a.distFinal < distCortaFinal && !a.autAterrizar) {
          a.avisoCorta = true;
          _piloto(a, '${_ind(a)}, final corto ${_pistaTxt(p)}.', '${_indH(a)}, final corto ${_pistaH(p)}.', '${_ind(a)}, short final ${_pistaEn(p)}.');
        }
        if (!a.revisado900 && a.distFinal < distFrustrada) {
          a.revisado900 = true;
          if (guiado) {
            // El instructor decide: si no ordena la ida al aire, aterriza.
          } else if (!a.autAterrizar) {
            _frustrar(a, 'no autorizó a ${_ind(a)} a aterrizar a tiempo', sinAutorizacion: true);
            return;
          }
          if (!guiado && pistaOcupada(a)) {
            _frustrar(a, 'pista ocupada con ${_ind(a)} en final corto');
            return;
          }
          if (_personal.isNotEmpty) {
            _frustrar(a, '${_personal.join(' y ')} en la pista con ${_ind(a)} en final corto');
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
        a.altitud = min(a.altitudFrustrada, a.altitud + 30 * dt);
        if (a.sPista > p.largo + 5000) {
          // Vuelve a entrar en final. Si se transfirió a salida (119.3), la
          // aproximación lo vectoriza más largo y lo devuelve a la torre.
          _fase(a, Fase.enFinal);
          a.distFinal = a.transferido ? 10 * nm : 6 * nm;
          a.transferido = false;
          a.autAterrizar = false;
          a.avisoCorta = false;
          a.revisado900 = false;
          a.salidaPedida = null;
          a.pos = _posAprox(p, a.distFinal, 0, a.rama);
          if (_rnavRama(p, a.rama) != null) a.rumbo = _rnavRama(p, a.rama)!.rumbo(a.rama!, a.distFinal);
          _piloto(
            a,
            '$nombreTorre, ${_ind(a)}, de nuevo en final ${_pistaTxt(p)}.',
            '$nombreTorre, ${_indH(a)}, de nuevo en final ${_pistaH(p)}.',
            '$torreEn, ${_ind(a)}, back on final ${_pistaEn(p)}.',
          );
        }
        break;

      case Fase.enPista:
        if (a.giro > 0) {
          // Giro de 180° al final de la pista.
          a.giro -= dt * (a.expedite ? 1.5 : 1);
          a.rumbo = a.rumboGiro + pi * (1 - max(0, a.giro) / 12);
          a.vel = 0;
          if (a.giro <= 0) {
            if (p.giroEn != null) {
              final sal = p.salida(a.giroVia ?? p.salidaDefecto) ?? p.salidas.last;
              a.salida = sal;
              final desde = a.giroFinal ? p.nodoFinal : p.giroEn!;
              a.giroFinal = false;
              final r = grafo.ruta(desde, sal.rutaLibrar.first, permitirPista: true) ?? [desde, sal.rutaLibrar.first];
              a.ruta = [...r, ...sal.rutaLibrar.skip(1)];
            } else {
              final ultima = p.salidas.last;
              a.salida = ultima;
              a.ruta = grafo.ruta(p.nodoFinal, ultima.rutaLibrar.last, permitirPista: true) ?? [p.nodoFinal, ...ultima.rutaLibrar];
            }
            a.iRuta = 0;
            a.dTramo = 0;
            a.autPista = true;
            _fase(a, Fase.librando);
          }
          break;
        }
        if (p.giroEn != null && a.salida == null && a.giroFinal) {
          // Ejercicio guiado: sigue hasta el final de la pista y gira allí.
          if (a.sPista >= p.largo - 0.5) {
            a.vel = 0;
            a.sPista = p.largo;
            a.pos = grafo.nodos[p.nodoFinal]!;
            a.giro = 12;
            a.rumboGiro = a.rumbo;
            a.giroVia ??= p.salidaDefecto;
            break;
          }
          final vRod = a.expedite ? velExpedito : velBacktrack;
          if (a.sPista > sToque) {
            if (a.vel > vRod) {
              final queda = max(1.0, p.sOrdenGiro + 90 - a.sPista);
              final dec = (a.vel * a.vel - vRod * vRod) / (2 * queda);
              a.vel = max(vRod, a.vel - dec * dt);
            } else {
              a.vel = vRod;
            }
            a.vel = min(a.vel, max(3.0, (p.largo - a.sPista) * 0.5));
          }
          a.sPista = min(p.largo, a.sPista + a.vel * dt);
          a.pos = p.punto(a.sPista);
          a.rumbo = p.angulo;
          break;
        }
        if (p.giroEn != null && a.salida == null) {
          // Pasa de delta rodando por la pista hasta foxtrot y ahí espera la
          // instrucción del giro de 180° (en silencio).
          if (a.sPista >= p.sGiro - 0.5) {
            a.vel = 0;
            a.pos = grafo.nodos[p.giroEn!]!;
            if (a.giroVia != null) {
              a.giro = 12;
              a.rumboGiro = a.rumbo;
            }
            break;
          }
          final vRod = a.expedite ? velExpedito : velBacktrack;
          if (a.sPista > sToque) {
            if (a.vel > vRod) {
              final queda = max(1.0, p.sOrdenGiro + 90 - a.sPista);
              final dec = (a.vel * a.vel - vRod * vRod) / (2 * queda);
              a.vel = max(vRod, a.vel - dec * dt);
            } else {
              a.vel = vRod;
            }
            a.vel = min(a.vel, max(3.0, (p.sGiro - a.sPista) * 0.5));
          }
          a.sPista = min(p.sGiro, a.sPista + a.vel * dt);
          a.pos = p.punto(a.sPista);
          a.rumbo = p.angulo;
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
          a.expedite = false;
          aterrizados++;
          _provocarConflicto(a);
          if (a.tieneRodaje) {
            _iniciarRodajeLlegada(a);
          } else if (a.fueraRampa && _irFueraRampa(a)) {
            // sigue por la calle hasta antes de la rampa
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
          if (!a.ruta.last.startsWith('P_')) {
            // Llegó al punto de mantener fuera de rampa.
            a.fueraRampa = false;
            _fase(a, Fase.pistaLibre);
            break;
          }
          tiras.removeWhere((t) => t.id == a.id); // su tirilla azul ya no hace falta
          _fase(a, Fase.estacionado);
          puntos += aj.premio;
          _sistema('${_ind(a)} estacionado en ${posicionEscrita(a.puesto)}. +${aj.premio} puntos.', sonido: Sonido.completado);
        }
        break;

      case Fase.estacionado:
        if (!a.residente && a.tFase > 40) {
          // Se queda ocupando el puesto; más tarde pedirá retroceso para salir.
          a.residente = true;
          a.tListo = tiempo + aj.escala * (0.7 + _rnd.nextDouble() * 0.6);
          _paraLlegada.remove(a.puesto);
          tiras.removeWhere((t) => t.id == a.id);
        }
        break;

      case Fase.enPuesto:
        if (a.tLlamaRetroceso >= 0 && tiempo >= a.tLlamaRetroceso) {
          a.tLlamaRetroceso = -1;
          _pedirRetroceso(a);
        }
        if (a.retrocesoPendiente) {
          final ruta = _rutaRetroceso(a);
          final est = _estorbosRetroceso(a, ruta, simultaneo: a.retrocesoTras == 0);
          var listo = est.isEmpty && (!a.esperaLargo || _bloqueoRetroceso(a, ruta).isEmpty);
          var cumplido = true; // ya no espera a nadie que deba pasar
          if (a.retrocesoTras > 0) {
            // Retroceso condicionado: espera a que pasen por detrás los
            // tránsitos que dijo el controlador (uno, dos…).
            final ids = est.map((b) => b.id).toSet();
            a.estorbosVistos.addAll(ids);
            a.tSinEstorbo = est.isEmpty ? a.tSinEstorbo + dt : 0;
            final pasados = a.estorbosVistos.where((x) => !ids.contains(x)).length;
            // Si faltan tránsitos por pasar y hay llegadas en camino que
            // pasarán por detrás, no se cansa de esperar.
            final faltan = a.retrocesoTras - pasados;
            final porVenir = faltan > 0 ? _transitosPorVenir(a, ruta) : 0;
            final quietos = faltan > 0 ? _transitosPorVenir(a, ruta, quietos: true) : 0;
            // Sin nadie más por pasar, a los 90 s sale igual; si hay salidas
            // aún sin retroceso que pasarían por detrás, espera hasta 4 min.
            cumplido = pasados >= a.retrocesoTras || (a.tSinEstorbo > 90 && porVenir == 0 && (quietos == 0 || a.tSinEstorbo > 240));
            // Con la condición cumplida retrocede ya, haya lo que haya detrás:
            // si choca, es cosa del controlador.
            listo = cumplido;
          }
          if (listo) {
            a.retrocesoPendiente = false;
            a.esperaLargo = false;
            a.retrocesoTras = 0;
            a.tTrabado = 0;
            _iniciarRetroceso(a);
          } else if (cumplido) {
            a.tTrabado += dt;
            final quien = a.retrocesoTras > 0 ? _bloqueoRetroceso(a, ruta) : est;
            if (a.tTrabado > 45 && !a.avisoTrabado && quien.isNotEmpty) {
              // No se queda callado para siempre: dice quién lo tiene trabado.
              a.avisoTrabado = true;
              final b = quien.first;
              _piloto(a, '$nombreTorre, ${_ind(a)}, seguimos en posición, tenemos al tránsito ${_ind(b)} detrás.',
                  '$nombreTorre, ${_indH(a)}, seguimos en posición, tenemos al tránsito ${_indH(b)} detrás.',
                  '$torreEn, ${_ind(a)}, still holding position, traffic ${_ind(b)} behind us.');
            }
          }
        }
        break;

      case Fase.retrocediendo:
        _moverRetroceso(a, dt);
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
          final sp = sidPara(tira(a.id)?.destino ?? '', pista: p.nombre);
          if (sp.isNotEmpty) a.sid = sp;
          despegados++;
          puntos += aj.premio;
          _sistema('${_ind(a)} en el aire. +${aj.premio} puntos. Transfiéralo a salida.');
        }
        break;

      case Fase.enVuelo:
        final sid = a.sid == null ? null : sidPorNombre(a.sid!);
        if (sid != null) {
          // Pistas 36 y 18: sigue su salida normalizada hasta el último punto
          // y ahí sale del mapa. La tirilla se quita como antes (al transferirlo).
          if (volarSid(a, sid, sidsDePista(sid.pista)!, dt)) a.fuera = true;
          if (a.sinTira) break;
          if (guiado) {
            if (a.tFase > 25) a.sinTira = true;
          } else if (!a.transferido && a.tFase > 50) {
            puntos -= 25;
            ultimoError = 'No transfirió a tiempo a ${_ind(a)} (−25)';
            tUltimoError = tiempo;
            _sistema('No transfirió a tiempo a ${_ind(a)} (−25).', sonido: Sonido.mareo);
            a.sinTira = true;
          } else if (a.transferido && a.tFase > 8) {
            a.sinTira = true;
          }
          break;
        }
        a.vel = min(95, a.vel + 1.0 * dt);
        a.sPista += a.vel * dt;
        a.pos = p.punto(a.sPista);
        a.altitud = min(5000, a.altitud + 35 * dt);
        if (guiado && a.tFase > 25) {
          a.fuera = true; // sin penalizar: aquí nadie lo transfiere por voz
        } else if (!a.transferido && a.tFase > 50) {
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
    if (s == null && p.giroEn == null) {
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
    a.salida = s; // null = sigue por la pista, giro de 180° y backtrack
  }

  void _frustrar(Avion a, String? falta, {bool sinAutorizacion = false, int altitud = 3000, bool contacto = false}) {
    _fase(a, Fase.frustrada);
    a.sPista = -a.distFinal;
    a.autAterrizar = false;
    a.altitudFrustrada = altitud.toDouble();
    a.transferido = contacto;
    if (sinAutorizacion) {
      // Nadie lo autorizó: lo avisa él mismo.
      _piloto(a, '${_ind(a)}, efectuando ida al aire, no teníamos instrucción de aterrizaje.', '${_indH(a)}, efectuando ida al aire, no teníamos instrucción de aterrizaje.',
          '${_ind(a)}, going around, we had no landing clearance.');
    } else {
      final miles = _milesHablado(altitud);
      final c = contacto ? ', contacto $frecuenciaSalida' : '', cEn = contacto ? ', contact $frecuenciaSalidaEn' : '';
      _colacion(a, 'Ida al aire, rumbo de pista, $altitud pies$c', 'Ida al aire, rumbo de pista, $miles pies$c', 'Going around, runway heading, $altitud feet$cEn');
    }
    if (falta != null) _falta(falta);
  }

  /// 3000 -> «tres mil», 2500 -> «dos mil quinientos».
  String _milesHablado(int n) {
    const u = ['', 'un', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', 'ocho', 'nueve'];
    const c = ['', 'cien', 'doscientos', 'trescientos', 'cuatrocientos', 'quinientos', 'seiscientos', 'setecientos', 'ochocientos', 'novecientos'];
    final m = n ~/ 1000, r = (n % 1000) ~/ 100;
    final miles = m == 1 ? 'mil' : '${u[m]} mil';
    return r == 0 ? miles : '$miles ${c[r]}';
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

  /// Camino del retroceso: del puesto al carril y luego de cola por el carril.
  /// La nariz queda hacia el norte o el sur (cara pedida) o, si no se dijo,
  /// hacia el punto de espera de su pista. Corto: hasta la posición vecina de
  /// atrás. Largo: en la terminal, hasta L-6 (o P-18); en el resto, unos 170 m.
  List<String> _rutaRetroceso(Avion a) {
    final nodo = 'C_${a.puesto}';
    final r = <String>['P_${a.puesto}', nodo];
    final vec = _vecinosCarril(nodo);
    if (vec.isEmpty) return r;
    String adelante;
    final iSat = mdsdCarrilTerminal.indexOf('J_D'), iNodo = mdsdCarrilTerminal.indexOf(nodo);
    if (iNodo > iSat && vec.length > 1) {
      // Satélite (L-1 a L-4): el carril no tiene salida por el fondo, así que
      // la nariz queda siempre hacia delta, que es por donde se rueda.
      vec.sort((x, y) => mdsdCarrilTerminal.indexOf(x).compareTo(mdsdCarrilTerminal.indexOf(y)));
      adelante = vec.first;
    } else if (a.caraPedida != null && vec.length > 1) {
      vec.sort((x, y) => grafo.nodos[y]!.y.compareTo(grafo.nodos[x]!.y)); // de norte a sur
      adelante = a.caraPedida == 'N' ? vec.first : vec.last;
    } else {
      final rr = grafo.ruta(nodo, a.pista.esperaDefecto);
      adelante = (rr != null && rr.length > 1 && vec.contains(rr[1])) ? rr[1] : vec.first;
    }
    final otros = vec.where((v) => v != adelante).toList();
    if (otros.isEmpty) return r;
    final largo = a.largoRetroceso == 'L';
    String? meta;
    final i0 = mdsdCarrilTerminal.indexOf('C_P18'), i1 = mdsdCarrilTerminal.indexOf('C_L6');
    final iN = mdsdCarrilTerminal.indexOf(nodo), iO = mdsdCarrilTerminal.indexOf(otros.first);
    if (largo && iN >= i0 && iN <= i1 && iO >= i0 && iO <= i1) meta = iO > iN ? 'C_L6' : 'C_P18';
    var prev = nodo, cur = otros.first;
    var acum = 0.0;
    while (true) {
      if (_vecinosCarril(cur).length > 2) break; // no se mete en un cruce
      r.add(cur);
      acum += grafo.nodos[prev]!.dist(grafo.nodos[cur]!);
      if (meta != null) {
        if (cur == meta) break;
      } else if (largo) {
        if (acum >= 170) break;
      } else if (cur.startsWith('C_') || acum >= 60) {
        break;
      }
      final sig = _vecinosCarril(cur).where((v) => v != prev).toList();
      if (sig.length != 1) break;
      prev = cur;
      cur = sig.first;
    }
    return r;
  }

  List<P> _puntosRuta(List<String> nodos, int desde) {
    final pts = <P>[];
    for (var i = desde; i < nodos.length; i++) {
      final n1 = grafo.nodos[nodos[i]]!;
      if (i > desde) {
        final n0 = grafo.nodos[nodos[i - 1]]!;
        final l = n0.dist(n1);
        for (var d = 15.0; d < l; d += 15) {
          pts.add(n0 + (n1 - n0) * (d / l));
        }
      }
      pts.add(n1);
    }
    return pts;
  }

  /// Tránsito que estorba el retroceso de [a] por [ruta]: otro avión que va a
  /// pasar por detrás (en movimiento) o que está parado en ese tramo.
  Avion? _conflictoRetroceso(Avion a, List<String> ruta) {
    final e = _estorbosRetroceso(a, ruta, simultaneo: true);
    return e.isEmpty ? null : e.first;
  }

  /// Vecino en retroceso largo que se aleja: el retroceso corto de [a] puede
  /// ir a la vez (el corto termina detrás de la posición vecina, que el largo
  /// ya deja libre). Es lo que se hace con dos salidas vecinas: el primero
  /// largo, el segundo corto. Solo estorba si el largo pasa por detrás de [a].
  bool _largoQueSeAleja(Avion a, Avion b, List<String> ruta) {
    if (a.largoRetroceso != 'C' || b.fase != Fase.retrocediendo || b.largoRetroceso != 'L') return false;
    final suyos = b.ruta.sublist(min(b.iRuta, b.ruta.length));
    return !suyos.contains('C_${a.puesto}');
  }

  /// Si [a] empezara ya su retroceso por [ruta] mientras [b] sigue el suyo,
  /// ¿se chocarían o [a] tendría que pararse por tenerlo encima? Se avanza a
  /// los dos a la vez, a la velocidad de retroceso, hasta que ambos terminan.
  bool _chocanRetrocesos(Avion a, List<String> ruta, Avion b) {
    final pa = [for (final n in ruta) grafo.nodos[n]!];
    final pb = [b.pos, for (var i = min(b.iRuta + 1, b.ruta.length); i < b.ruta.length; i++) grafo.nodos[b.ruta[i]]!];
    double largo(List<P> l) {
      var t = 0.0;
      for (var i = 1; i < l.length; i++) {
        t += l[i - 1].dist(l[i]);
      }
      return t;
    }

    P en(List<P> l, double d) {
      for (var i = 1; i < l.length; i++) {
        final s = l[i - 1].dist(l[i]);
        if (d <= s) return s == 0 ? l[i] : l[i - 1] + (l[i] - l[i - 1]) * (d / s);
        d -= s;
      }
      return l.last;
    }

    final fin = max(largo(pa), largo(pb)) + 2 * velRetroceso;
    var antes = double.infinity;
    for (var d = 0.0; d <= fin; d += velRetroceso * 0.5) {
      final x = en(pa, d).dist(en(pb, d));
      if (x < 45 || (x < 50 && x < antes - 0.05)) return true;
      antes = x;
    }
    return false;
  }

  /// Con [simultaneo] (retroceso sin condición) un vecino que ya retrocede
  /// solo estorba si de verdad se chocarían yendo los dos a la vez.
  List<Avion> _estorbosRetroceso(Avion a, List<String> ruta, {bool simultaneo = false}) {
    final res = <Avion>[];
    void pon(Avion b) {
      if (!res.contains(b)) res.add(b);
    }

    final mio = _puntosRuta(ruta, 1);
    final todo = _puntosRuta(ruta, 0); // con su propia posición
    double cerca(Iterable<P> otros, [List<P>? pts]) {
      var m = double.infinity;
      for (final q in otros) {
        for (final x in pts ?? mio) {
          final d = q.dist(x);
          if (d < m) m = d;
        }
      }
      return m;
    }

    for (final b in aviones) {
      if (b == a || b.fuera || !_enTierraFuera.contains(b.fase)) continue;
      if (b.fase == Fase.enPista || b.fase == Fase.despegando || b.fase == Fase.alineado) continue;
      if (_largoQueSeAleja(a, b, ruta)) continue;
      if (simultaneo && b.fase == Fase.retrocediendo) {
        if (_chocanRetrocesos(a, ruta, b)) pon(b);
        continue;
      }
      if (cerca([b.pos]) < 45) {
        pon(b);
        continue;
      }
      if (b.fase == Fase.retrocediendo) {
        if (cerca(_puntosRuta(b.ruta, min(b.iRuta + 1, b.ruta.length - 1))) < 40) pon(b);
      } else if (_seMueve(b) && cerca(_caminoDelante(b, 170)) < 35) {
        pon(b);
      } else if (b.fase == Fase.rodandoLlegada && b.ruta.isNotEmpty && b.ruta.last.startsWith('P_')) {
        // Llegada que se mete en una posición vecina: hasta que no esté
        // estacionada (parada del todo) su entrada, que puede pasar a pocos
        // metros de la cola del que retrocede, sigue estorbando.
        final resto = _puntosRuta(b.ruta, min(b.iRuta + 1, b.ruta.length - 1));
        if (cerca([b.pos, ...resto], todo) < 50) pon(b);
      }
    }
    // Una llegada que todavía viene, pero cuyo rodaje pasa por detrás.
    final nodos = ruta.skip(1).toSet();
    for (final b in aviones) {
      if (b == a || b.fuera || !b.esLlegada || b.puesto == a.puesto) continue;
      List<String>? r;
      if (b.fase == Fase.rodandoLlegada) {
        r = b.ruta.sublist(min(b.iRuta, b.ruta.length - 1));
      } else if ((b.fase == Fase.librando || b.fase == Fase.enPista) && b.tieneRodaje) {
        final sal = b.salida ?? b.pista.salida(b.giroVia ?? b.pista.salidaDefecto);
        if (sal != null) r = grafo.ruta(sal.rutaLibrar.last, 'P_${b.puesto}');
      }
      if (r != null && r.any(nodos.contains)) pon(b);
    }
    return res;
  }

  /// Lo que de verdad impide empezar el retroceso ya: alguien en tierra sobre
  /// su camino (o a menos de 45 m) o rodando ahora mismo hacia él.
  List<Avion> _bloqueoRetroceso(Avion a, List<String> ruta) {
    final todo = _puntosRuta(ruta, 0);
    double cerca(Iterable<P> otros) {
      var m = double.infinity;
      for (final q in otros) {
        for (final x in todo) {
          final d = q.dist(x);
          if (d < m) m = d;
        }
      }
      return m;
    }

    final res = <Avion>[];
    for (final b in aviones) {
      if (b == a || b.fuera || !_enTierraFuera.contains(b.fase)) continue;
      if (b.fase == Fase.enPista || b.fase == Fase.despegando || b.fase == Fase.alineado) continue;
      if (cerca([b.pos]) < 45) {
        res.add(b);
      } else if (b.fase == Fase.retrocediendo) {
        if (cerca(_puntosRuta(b.ruta, min(b.iRuta + 1, b.ruta.length - 1))) < 40) res.add(b);
      } else if (b.vel > 0 && cerca(_caminoDelante(b, 120)) < 40) {
        res.add(b);
      } else if (b.fase == Fase.rodandoLlegada && b.ruta.isNotEmpty && b.ruta.last.startsWith('P_') &&
          cerca(_puntosRuta(b.ruta, min(b.iRuta + 1, b.ruta.length - 1))) < 50) {
        res.add(b); // se está metiendo en una posición vecina
      }
    }
    return res;
  }

  /// Tránsitos que aún no han pasado pero pasarán por detrás de [a]:
  /// llegadas que no han librado y salidas a punto de rodar.
  int _transitosPorVenir(Avion a, List<String> ruta, {bool quietos = false}) {
    final nodos = ruta.skip(1).toSet();
    var n = 0;
    for (final b in aviones) {
      if (b == a || b.fuera || b.puesto.isEmpty || b.puesto == a.puesto) continue;
      if (!b.esLlegada && !a.estorbosVistos.contains(b.id)) {
        // Salida que ya va a rodar (retrocediendo, lista o con el retroceso
        // pendiente): si su rodaje a la pista pasa por detrás, viene.
        // Con [quietos], las que siguen en su posición sin retroceso aprobado.
        String? desde;
        if (quietos) {
          if (b.fase == Fase.enPuesto && !b.retrocesoPendiente) desde = 'C_${b.puesto}';
        } else {
          if (b.fase == Fase.retrocediendo) desde = b.ruta.last;
          if (b.fase == Fase.listoRodar) desde = b.nodoActual;
          if (b.fase == Fase.enPuesto && b.retrocesoPendiente) desde = 'C_${b.puesto}';
        }
        if (desde == null) continue;
        final r = grafo.ruta(desde, b.pista.esperaDefecto);
        if (r != null && r.any(nodos.contains)) n++;
        continue;
      }
      if (a.estorbosVistos.contains(b.id)) continue;
      if (!b.esLlegada || quietos) continue;
      if (b.fase != Fase.enFinal && b.fase != Fase.enPista && b.fase != Fase.librando && b.fase != Fase.pistaLibre) continue;
      // Si todavía no se sabe por dónde libra, vale cualquier salida.
      final fija = b.salida ?? (b.giroVia != null ? b.pista.salida(b.giroVia!) : null);
      for (final sal in fija != null ? [fija] : b.pista.salidas) {
        final r = grafo.ruta(sal.rutaLibrar.last, 'P_${b.puesto}');
        if (r != null && r.any(nodos.contains)) {
          n++;
          break;
        }
      }
    }
    return n;
  }

  bool _seMueve(Avion b) =>
      b.giroRampa <= 0 && !b.mantener && (b.fase == Fase.rodandoLlegada || b.fase == Fase.rodandoSalida || b.fase == Fase.retrocediendo || b.fase == Fase.librando || b.fase == Fase.alineando);

  void _moverRetroceso(Avion a, double dt) {
    // No se detiene por lo que tenga detrás: retrocede hasta el final.
    a.vel = a.mantener ? 0 : velRetroceso;
    var resto = a.vel * dt;
    while (resto > 0 && a.iRuta < a.ruta.length - 1) {
      final l = grafo.nodos[a.ruta[a.iRuta]]!.dist(grafo.nodos[a.ruta[a.iRuta + 1]]!);
      final queda = l - a.dTramo;
      if (resto < queda) {
        a.dTramo += resto;
        resto = 0;
      } else {
        resto -= queda;
        a.iRuta++;
        a.dTramo = 0;
      }
    }
    final fin = a.iRuta >= a.ruta.length - 1;
    final i = fin ? a.ruta.length - 2 : a.iRuta;
    final n0 = grafo.nodos[a.ruta[i]]!, n1 = grafo.nodos[a.ruta[i + 1]]!;
    final l = n0.dist(n1);
    a.pos = fin ? n1 : n0 + (n1 - n0) * (l == 0 ? 0 : a.dTramo / l);
    // Va de cola: la nariz mira hacia donde venía.
    if (i > 0 && a.vel > 0) {
      final objetivo = atan2(n0.y - n1.y, n0.x - n1.x);
      final dif = _difAng(a.rumbo, objetivo);
      final maxGiro = 0.2 * dt;
      a.rumbo += dif.abs() <= maxGiro ? dif : maxGiro * dif.sign;
    }
    if (!fin) return;
    a.vel = 0;
    final ultimo = a.ruta.last, antes = a.ruta[a.ruta.length - 2];
    if (a.ruta.length > 2) {
      final ad = grafo.nodos[antes]!;
      a.rumbo = atan2(ad.y - n1.y, ad.x - n1.x);
      a.cara = ad.y >= n1.y ? 'N' : 'S';
      final otros = _vecinosCarril(ultimo).where((v) => v != antes).toList();
      a.nodoAtras = otros.isEmpty ? null : otros.first;
    } else {
      a.nodoAtras = null;
    }
    a.ruta = [ultimo];
    a.iRuta = 0;
    a.dTramo = 0;
    _reservados.remove(a.puesto);
    _fase(a, Fase.listoRodar);
    _piloto(a, '${_ind(a)}, retroceso completado, listos para rodar.', '${_indH(a)}, retroceso completado, listos para rodar.', '${_ind(a)}, push back completed, ready to taxi.');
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
        if (a.expedite) return e.calle == 'RWY' ? velExpedito : velLibrando + 4;
        return e.calle == 'RWY' ? velBacktrack : velLibrando;
      case Fase.alineando:
        if (a.expedite) return e.calle == 'RWY' && e.largo > 100 ? velExpedito : velAlinear * 1.6;
        return e.calle == 'RWY' && e.largo > 100 ? velBacktrack : velAlinear;
      default:
        // «Expedite taxi»: rueda un poco más rápido que de costumbre.
        if (a.expedite) return e.calle == 'RWY' ? velExpedito : velRodaje * 1.5;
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

  /// Metros que le faltan para terminar su ruta.
  double _restante(Avion a) {
    var d = 0.0;
    for (var i = a.iRuta; i + 1 < a.ruta.length; i++) {
      d += grafo.arista(a.ruta[i], a.ruta[i + 1])?.largo ?? 0;
    }
    return d - a.dTramo;
  }

  /// Avanza por la ruta. Devuelve true al llegar al final.
  bool _avanzar(Avion a, double dt) {
    if (a.ruta.length < 2 || a.iRuta >= a.ruta.length - 1) return true;
    var e = grafo.arista(a.ruta[a.iRuta], a.ruta[a.iRuta + 1])!;
    var v = _velEnArista(a, e);
    if (a.mantener) v = 0;
    if (a.sigueA != null) {
      // «Siga tránsito»: no arranca hasta que el otro ruede; luego lo sigue.
      final l = avion(a.sigueA!);
      const yaSalio = {Fase.alineando, Fase.alineado, Fase.despegando, Fase.enVuelo, Fase.estacionado};
      if (l == null || yaSalio.contains(l.fase)) {
        a.sigueA = null;
      } else if (l.fase == Fase.enPuesto || l.fase == Fase.retrocediendo || l.fase == Fase.listoRodar) {
        v = 0;
      } else if (l.ruta.isNotEmpty && a.ruta.isNotEmpty && l.ruta.last == a.ruta.last && _restante(l) > _restante(a) - 30 && _bloqueadoPor(l) != a) {
        v = 0; // va al mismo sitio y aún no lo ha pasado: lo deja ir delante
      }
    }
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
        // Barra de parada de delta encendida: no la cruza.
        if (barraDelta && e.a == 'D_H' && e.b == 'R_D' && !veniaDePista) {
          a.vel = 0;
          break;
        }
        // Posición ocupada: espera antes de entrar, en silencio.
        if (e.calle == 'PUESTO' && e.b.startsWith('P_') && _puestoOcupado(e.b.substring(2), a)) {
          a.vel = 0;
          break;
        }
        // …y con un nodo de margen, para dejarle sitio al que tiene que salir.
        if (a.iRuta + 2 < a.ruta.length && a.ruta[a.iRuta + 2].startsWith('P_') && _puestoOcupado(a.ruta[a.iRuta + 2].substring(2), a)) {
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

  void _iniciarRetroceso(Avion a) {
    a.ruta = _rutaRetroceso(a);
    a.iRuta = 0;
    a.dTramo = 0;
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
    if (o.tiene(Clave.listoDespegue) && !enAire) return Accion.listoDespegue;
    if (o.tiene(Clave.vista) && !o.tiene(Clave.alinear) && !o.tiene(Clave.rodar) && !enAire) return Accion.transitoVista;
    if (o.tiene(Clave.giro180) && !enAire) return Accion.giro180;
    if (o.tiene(Clave.expedite) && (f == Fase.enPista || f == Fase.librando) && !(_libra36(a) && (o.calles.isNotEmpty || o.posicion != null))) return Accion.expedite;
    // «Expedite taxi (due to traffic 7 miles on final)»: rodando, solo apura.
    if (o.tiene(Clave.expedite) && _rodando.contains(f) && o.calles.isEmpty && o.posicion == null && o.esperaEn == null && !o.tiene(Clave.puntoEspera) &&
        !o.tiene(Clave.alinear) && !o.tiene(Clave.despegar) && !o.tiene(Clave.backtrack) && !o.tiene(Clave.porPista) && !o.tiene(Clave.siga) && !_pideFueraRampa(o)) {
      return Accion.expedite;
    }
    // Pista 36, tras cruzar delta: «bienvenido, abandone pista vía charlie,
    // continúe a posición X | mantenga fuera de rampa».
    if (_libra36(a) && (o.tiene(Clave.abandonar) || o.tiene(Clave.rodar) || o.tiene(Clave.continuar) || o.posicion != null || _pideFueraRampa(o))) {
      return Accion.abandonar;
    }
    // «Siga tránsito en frente…»: rodaje detrás de otro.
    if (o.tiene(Clave.siga) && !enAire && !o.tiene(Clave.alinear) && !o.tiene(Clave.despegar)) return Accion.rodar;
    // En el punto de espera, «ruede a posición… mantenga» es entrar a la pista.
    if (f == Fase.puntoEspera && o.posicion == null && o.tiene(Clave.rodar) && (o.tiene(Clave.mantener) || o.normalizado.contains('posicion')) && !o.tiene(Clave.puntoEspera)) {
      return Accion.alinear;
    }
    // En el punto de espera, «taxi via the runway (approved)» o «backtrack
    // approved» es entrar a la pista y rodar por ella hasta la cabecera.
    if (f == Fase.puntoEspera && o.posicion == null && o.esperaEn == null && !o.tiene(Clave.puntoEspera) && !o.tiene(Clave.despegar) && (o.tiene(Clave.porPista) || o.tiene(Clave.backtrack))) {
      return Accion.alinear;
    }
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
    if (o.tiene(Clave.continuar)) {
      // «Continúe rodando vía delta a posición papa 16» es una instrucción de
      // rodaje, aunque el avión esté detenido tras abandonar la pista.
      if (o.calles.isNotEmpty || o.posicion != null || f == Fase.pistaLibre) return Accion.rodar;
      return Accion.continuarRodaje;
    }
    if (o.tiene(Clave.autorizado)) {
      if (f == Fase.enFinal) return Accion.aterrizar;
      if (f == Fase.alineado) return Accion.despegar;
      if (f == Fase.enPuesto) return Accion.retroceso;
    }
    if ((o.calles.isNotEmpty || o.posicion != null) && (f == Fase.pistaLibre || f == Fase.listoRodar || f == Fase.librando)) {
      return Accion.rodar;
    }
    // «Copa 242, vaya al gate 5», aunque ya vaya rodando a otro.
    if (gateLibre && a.esLlegada && !enAire && o.posicion != null) return Accion.rodar;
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
        if (_esperaGiroPista(a)) return _noGiroPista(a);
        if (_libra36(a)) return _noLibra36(a);
        return (f == Fase.enFinal || (f == Fase.enPista && a.sPista < sToque)) ? null : '$ind ya no puede cambiar de salida.';
      case Accion.retroceso:
        return f == Fase.enPuesto ? null : '$ind no está en su posición para retroceso.';
      case Accion.rodar:
        if (_esperaGiroPista(a)) return _noGiroPista(a);
        if (_libra36(a)) return _noLibra36(a);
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
        return (f == Fase.enVuelo || f == Fase.frustrada || (f == Fase.despegando && a.vel > 50)) ? null : '$ind aún no está en el aire.';
      case Accion.expedite:
        if (_rodando.contains(f)) return a.vel > 0 || !a.mantener ? null : '$ind está detenido: primero dígale que continúe.';
        return a.giroVia != null || a.salida != null || f == Fase.librando ? null : '$ind todavía no tiene instrucciones para abandonar la pista.';
      case Accion.listoDespegue:
        const ok = {Fase.rodandoSalida, Fase.puntoEspera, Fase.alineando, Fase.alineado};
        return ok.contains(f) && !a.esLlegada ? null : '$ind no está listo para despegar.';
      case Accion.transitoVista:
        return (f == Fase.enPuesto || _enTierraFuera.contains(f)) && !a.esLlegada ? null : '$ind no es una salida en tierra.';
      case Accion.giro180:
        if (f == Fase.enPista) return _esperaGiroPista(a) ? _noGiroPista(a) : '$ind no puede girar ahora.';
        const ok = {Fase.listoRodar, Fase.rodandoSalida, Fase.rodandoLlegada, Fase.pistaLibre};
        return ok.contains(f) ? null : '$ind no puede girar ahora.';
      case Accion.ninguna:
        return 'No se entendió la instrucción para $ind.';
    }
  }

  /// Fases en las que rueda y un «expedite taxi» lo apura.
  static const Set<Fase> _rodando = {Fase.rodandoSalida, Fase.rodandoLlegada, Fase.alineando};

  /// En pista tras aterrizar, rumbo a foxtrot para el giro de 180°.
  bool _esperaGiroPista(Avion a) => a.fase == Fase.enPista && a.pista.giroEn != null && a.salida == null && a.giro <= 0;

  /// En la 36 (sin giro de 180) rodando en pista tras aterrizar.
  bool _libra36(Avion a) => a.fase == Fase.enPista && a.pista.giroEn == null && a.pista.sOrdenLibrar > 0 && a.giro <= 0;

  String? _noLibra36(Avion a) => gateLibre || a.sPista >= a.pista.sOrdenLibrar
      ? null
      : '${_ind(a)} aún no ha cruzado delta: espere para indicarle por dónde abandonar la pista.';

  String? _noGiroPista(Avion a) =>
      gateLibre || a.sPista >= a.pista.sOrdenGiro ? null : '${_ind(a)} aún no ha cruzado delta: espere para ordenarle el giro de 180.';

  /// A quién va la orden. «Detrás del tránsito ruede a posición y mantenga»
  /// vale sin distintivo para el que acaba de notificar el tránsito a la vista.
  Avion? _destinatario(Orden o) {
    // Sigue la autorización ATC que quedó a medias, sin repetir el indicativo:
    // «squawk 2604, departure frequency 119.3» (esas cifras no son un vuelo).
    if ((o.indicativo == null || o.soloNumero) && !o.tiene(Clave.autorizado) && pareceAutorizacionAtc(o.texto)) {
      Avion? ultimo;
      for (final b in aviones) {
        if (!b.fuera && b.pideAtc && tiempo - b.tAtcIncompleta < 60 && (ultimo == null || b.tAtcIncompleta > ultimo.tAtcIncompleta)) ultimo = b;
      }
      if (ultimo != null) return ultimo;
    }
    if (o.indicativo != null) return avion(o.indicativo!);
    if (o.tiene(Clave.detras) && o.tiene(Clave.alinear)) {
      for (final b in aviones) {
        if (!b.fuera && b.transitoVista != null && (b.fase == Fase.puntoEspera || b.fase == Fase.rodandoSalida)) return b;
      }
    }
    return null;
  }

  /// Mientras la torre habla: si ya se oye el indicativo, ¿ese avión opera en
  /// inglés? null si todavía no se sabe a quién va (o el modo está apagado).
  /// [siempre]: escuchar en el idioma de la aerolínea aunque hablarle en el
  /// otro no sea falta (Situaciones).
  bool? inglesPara(String oido, {bool siempre = false}) {
    if (!config.idiomaPorAerolinea && !siempre) return null;
    final nv = vfrNombrado(oido, vfr.where((v) => !v.fuera));
    if (nv != null && nv.$2 <= 2) return nv.$1.ingles;
    // «Hotel India…»: basta para saber el idioma si todos los que hay hablan el mismo.
    if (nv == null) {
      final c = {for (final v in vfrPorPrefijo(oido, vfr.where((v) => !v.fuera))) v.ingles};
      if (c.length == 1) return c.first;
    }
    final o = interpretar(oido, activos);
    if (o.indicativo == null) return null;
    final a = avion(o.indicativo!);
    return a == null ? null : hablaIngles(a);
  }

  /// ¿Le está dando a [a] su autorización ATC? A quien la espera, un
  /// «autorizado a…» / «cleared to…» suelto (la frase aún va a medias) es la
  /// autorización, no el retroceso.
  bool _leDanAtc(Avion a, Orden o, String texto) {
    if (!a.pideAtc || a.fase != Fase.enPuesto) return false;
    return pareceAutorizacionAtc(texto) || (o.tiene(Clave.autorizado) && !o.tiene(Clave.retroceso) && !o.tiene(Clave.encendido));
  }

  /// true si la frase trae un avión y una instrucción reconocibles (aunque
  /// luego no valga en la fase del avión). Si no, vale la pena pedir ayuda
  /// al intérprete.
  bool entiende(String texto) {
    if (guiado) return true; // nada que corregir: el instructor mueve los aviones
    final o = interpretar(texto, activos);
    final nv = vfrNombrado(texto, vfr.where((v) => !v.fuera));
    if (nv != null && (nv.$2 <= 2 || o.indicativo == null)) return _vfrEntiende(nv.$1, texto);
    final a = _destinatario(o);
    if (a != null && _leDanAtc(a, o, texto)) return true;
    return a != null && deducir(a, o) != Accion.ninguna;
  }

  /// Pausa (s) tras la cual una frase ya completa se ejecuta sola, o null si
  /// todavía no es una orden válida.
  double? pausaParaCortar(String texto) {
    if (guiado) return null;
    final o = interpretar(texto, activos);
    final a = _destinatario(o);
    if (a == null) return null;
    if (_leDanAtc(a, o, texto)) return null; // larga: se ejecuta al soltar
    final acc = deducir(a, o);
    if (acc == Accion.ninguna || _noVale(acc, a) != null) return null;
    if (acc == Accion.rodar) {
      if (o.calles.isEmpty && o.posicion == null && o.pista == null && !o.tiene(Clave.puntoEspera)) return null;
      return 1.4;
    }
    if (acc == Accion.alinear && o.tiene(Clave.backtrack)) return 1.4;
    if (a.fase == Fase.enPista && (acc == Accion.giro180 || acc == Accion.abandonar)) return 1.6;
    if (acc == Accion.retroceso) return 1.2;
    return 0.75;
  }

  /// Ejecuta lo dicho por el controlador. Devuelve true si se entendió.
  /// Cada instrucción buena suma 1 punto (sin sonido). Además alimenta el
  /// aprendizaje de frases. [oido]: lo que oyó el micrófono, si la frase
  /// viene corregida por el intérprete (el idioma se juzga por lo oído).
  bool _qnhColacionado = false;
  static const _cifrasEs = ['cero', 'uno', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', 'ocho', 'nueve'];
  static const _cifrasIn = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'niner'];

  /// La orden de la última llamada a [ejecutar] (null si no se interpretó).
  Orden? get ultimaOrden => _ultimaOrden;

  /// Lo que hizo la última orden aceptada (null si no se aceptó). Las
  /// Situaciones lo usan para saber qué tipo de orden dio el controlador.
  Accion? get ultimaAccion => _ultimaAccion;

  bool ejecutar(String texto, {String? oido}) {
    if (terminado) return false;
    _negada = false;
    ultimaInfoVfr = null;
    _qnhColacionado = false;
    _ultimaOrden = null;
    _ultimaAccion = null;
    if (guiado) {
      // Ejercicio guiado: lo dicho queda en el registro; el instructor lo oye
      // y mueve los aviones.
      _cola.add(Transmision(quien: 'TORRE', texto: texto, controlador: true, t: tiempo));
      return true;
    }
    final ok = _ejecutar(texto, idiomaDe(oido ?? texto));
    final o = _ultimaOrden;
    if (ok) {
      if (!_negada) {
        puntos += 1;
        instruccionesBuenas++;
      }
      if (o != null && o.soloNumero && o.indicativo != null) aprendizaje.anotarAlias(o.antesDelNumero, o.indicativo!.substring(0, 3));
      if (o != null && _fallida != null && tiempo - _tFallida < 40) aprendizaje.anotarCorreccion(_fallida!, o.normalizado);
      _fallida = null;
    } else if (o != null) {
      aprendizaje.anotarNoEntendida(texto);
      _fallida = o.normalizado;
      _tFallida = tiempo;
    }
    return ok;
  }

  /// Cada aerolínea opera en un idioma ([Aerolinea.ingles]). Si la torre le
  /// habla en el otro, es falta y el piloto no cumple: pide la instrucción en
  /// su idioma.
  bool _idiomaEquivocado(Avion a, String? idioma) {
    if (!config.idiomaPorAerolinea || idioma == null) return false; // apagado, o no se sabe en qué idioma se dijo
    final enIngles = idioma == 'en';
    if (enIngles == hablaIngles(a)) return false;
    _falta('le habló en ${enIngles ? 'inglés' : 'español'} a ${_ind(a)}, que opera en ${hablaIngles(a) ? 'inglés' : 'español'}');
    _colacion(a, 'Solicitamos las instrucciones en español', null, 'Request instructions in English');
    return true;
  }

  bool _ejecutar(String texto, String? idioma) {
    _cola.add(Transmision(quien: 'TORRE', texto: texto, controlador: true, t: tiempo));
    final o = interpretar(texto, activos);
    _ultimaOrden = o;
    _ingles = o.ingles;
    // A un tránsito VFR: su indicativo al principio, o ningún avión nombrado.
    final nv = vfrNombrado(texto, vfr.where((v) => !v.fuera));
    if (nv != null && (nv.$2 <= 2 || o.indicativo == null)) return _ordenVfr(nv.$1, texto, idioma ?? idiomaVfr(texto));
    final a = _destinatario(o);
    if (a == null) {
      if (o.recibido && o.claves.isEmpty) {
        _negada = true; // «recibido» suelto: costumbre del controlador, no es un error
        return true;
      }
      _alerta('No se identificó el indicativo. Diga la aerolínea y el número de vuelo.');
      return false;
    }
    return _cumplir(a, o, texto, idioma);
  }

  /// Cumple la orden [o] ya dirigida al avión [a].
  bool _cumplir(Avion a, Orden o, String texto, String? idioma) {
    if (texto.isNotEmpty && _informacionVfr(a, texto, idioma)) return true;
    if (_leDanAtc(a, o, texto)) {
      if (_idiomaEquivocado(a, idioma)) return true;
      return _ordenAtc(a, texto);
    }
    final acc = deducir(a, o);
    if (acc == Accion.ninguna && o.recibido) {
      _negada = true; // «Avianca 119, recibido»: acusa recibo y nada más
      return true;
    }
    if (_idiomaEquivocado(a, idioma)) return true;
    final no = _noVale(acc, a);
    if (no != null) {
      _alerta(acc == Accion.ninguna ? '$no Falta la instrucción (aterrizar, rodar, retroceso, despegar…).' : no);
      return false;
    }
    _ultimaAccion = acc;
    final p = a.pista;
    if (_esperaGiroPista(a) && (acc == Accion.giro180 || acc == Accion.abandonar || acc == Accion.rodar)) {
      return _ordenGiroPista(a, o);
    }
    if (_libra36(a) && acc == Accion.abandonar) return _ordenLibrar36(a, o);
    switch (acc) {
      case Accion.listoDespegue:
        _colacion(a, 'Listos para despegue', null, 'Ready for departure');
        break;

      case Accion.transitoVista:
        Avion? transito;
        for (final b in aviones) {
          if (b.fase == Fase.enFinal && !b.fuera && (transito == null || b.distFinal < transito.distFinal)) transito = b;
        }
        if (transito != null && transito.distFinal <= distTransitoVista) {
          a.transitoVista = transito.id;
          _colacion(a, 'Afirmativo, tránsito en final a la vista', null, 'Affirm, traffic on final in sight');
        } else {
          a.transitoVista = null;
          _colacion(a, 'Negativo, tránsito no a la vista', null, 'Negative, traffic not in sight');
        }
        break;

      case Accion.aterrizar:
        if (o.pista != null && o.pista != p.nombre) {
          _colacion(a, 'Negativo, estamos en final ${_pistaTxt(p)}, confirme', 'Negativo, estamos en final ${_pistaH(p)}, confirme', 'Negative, we are on final ${_pistaEn(p)}, confirm');
          return true;
        }
        a.autAterrizar = true;
        if (_pideFueraRampa(o)) a.fueraRampa = true;
        var extra = '', extraH = '', extraEn = '';
        if (o.tiene(Clave.abandonar) && o.calles.isNotEmpty) {
          if (_otraPosicion(a, o)) return true;
          if (_pedirSalida(a, o.calles.last)) {
            extra = ', abandonaremos por ${calleHablada(o.calles.last)}';
            extraH = extra;
            extraEn = ', will vacate via ${calleHablada(o.calles.last)}';
            final (c, cH, cEn) = _trasLibrar(a, o);
            extra += c;
            extraH += cH;
            extraEn += cEn;
          }
        } else if (gateLibre && o.posicion != null) {
          if (_otraPosicion(a, o)) {
            a.autAterrizar = false;
            return true;
          }
          (extra, extraH, extraEn) = _trasLibrar(a, o);
        }
        _colacion(a, '${_cap(_pistaTxt(p))} autorizado para aterrizar$extra', '${_cap(_pistaH(p))} autorizado para aterrizar$extraH', '${_cap(_pistaEn(p))} cleared to land$extraEn');
        break;

      case Accion.continuarAprox:
        if (o.pista != null && o.pista != p.nombre) {
          _colacion(a, 'Negativo, estamos en final ${_pistaTxt(p)}, confirme', 'Negativo, estamos en final ${_pistaH(p)}, confirme', 'Negative, we are on final ${_pistaEn(p)}, confirm');
          return true;
        }
        _colacion(a, 'Continúo aproximación ${_pistaTxt(p)}', 'Continúo aproximación ${_pistaH(p)}', 'Continue approach ${_pistaEn(p)}');
        break;

      case Accion.idaAlAire:
        // «Ida al aire, continúe rumbo de pista, 3000 pies[, contacte 119.3]».
        _frustrar(a, null, altitud: o.altitud ?? 3000, contacto: o.tiene(Clave.contacte));
        break;

      case Accion.abandonar:
        if (o.calles.isEmpty) {
          _alerta('Falta la calle por la que debe abandonar ${_ind(a)}.');
          return false;
        }
        if (_otraPosicion(a, o)) return true;
        if (_pedirSalida(a, o.calles.last)) {
          final (c, cH, cEn) = _trasLibrar(a, o);
          _colacion(a, 'Abandonaremos pista por ${calleHablada(o.calles.last)}$c', 'Abandonaremos pista por ${calleHablada(o.calles.last)}$cH',
              'Will vacate via ${calleHablada(o.calles.last)}$cEn');
          if (a.fase == Fase.enPista) _elegirSalida(a);
        } else {
          _colacion(a, 'Negativo, incapaz por ${calleHablada(o.calles.last)}', null, 'Negative, unable ${calleHablada(o.calles.last)}');
        }
        break;

      case Accion.retroceso:
        if (a.pideAtc) {
          // Sin autorización ATC no se mueve: la pide primero.
          _colacion(a, 'Negativo, aún no tenemos la autorización ATC', null, 'Negative, we have not received our ATC clearance yet');
          _alerta('${_ind(a)} todavía espera su autorización ATC.');
          return true;
        }
        a.tLlamaRetroceso = -1; // ya no necesita pedirlo
        a.caraPedida = o.cara;
        if (o.cara == null && o.pista != null) {
          a.pista = pistas[o.pista!]!;
          a.caraPedida = o.pista == '18' ? 'N' : 'S';
        }
        a.largoRetroceso = o.retroceso;
        if (o.trasTransitos > 0) {
          // «Luego del tránsito (o del segundo tránsito) por detrás, retroceso
          // y encendido aprobado»: espera a que pasen y retrocede solo.
          a.retrocesoTras = o.trasTransitos;
          a.estorbosVistos.clear();
          a.tSinEstorbo = 0;
          a.tTrabado = 0;
          a.avisoTrabado = false;
          a.retrocesoPendiente = true;
          a.mantener = false;
          final cuando = o.trasTransitos == 1 ? 'Luego del tránsito' : (o.trasTransitos == 2 ? 'Luego del segundo tránsito' : 'Luego del tercer tránsito');
          final cuandoEn = o.trasTransitos == 1 ? 'After the traffic' : (o.trasTransitos == 2 ? 'After the second traffic' : 'After the third traffic');
          final pt = o.pista == null ? '' : ', ${_pistaTxt(a.pista)}', ph = o.pista == null ? '' : ', ${_pistaH(a.pista)}';
          final pe = o.pista == null ? '' : ', ${_pistaEn(a.pista)}';
          _colacion(a, '$cuando, retroceso y encendido aprobado$pt', '$cuando, retroceso y encendido aprobado$ph', '$cuandoEn, push back and start up approved$pe');
          break;
        }
        a.retrocesoTras = 0;
        a.esperaLargo = false;
        // El piloto retrocede siempre que se le aprueba: si hay alguien
        // detrás y chocan, es cosa del controlador (queda la falta).
        final rutaR = _rutaRetroceso(a);
        final estorbo = _conflictoRetroceso(a, rutaR);
        if (estorbo != null) {
          if (estorbo.esLlegada && !_seMueve(estorbo) || estorbo.esLlegada && estorbo.fase != Fase.rodandoLlegada) {
            _falta('aprobó el retroceso de ${_ind(a)} con ${_ind(estorbo)} en camino a ${posicionEscrita(estorbo.puesto)} por detrás');
          } else if (_seMueve(estorbo)) {
            _falta('aprobó el retroceso de ${_ind(a)} con ${_ind(estorbo)} cruzando por detrás');
          }
        }
        final c = o.cara == null ? '' : (o.cara == 'N' ? ', cara norte' : ', cara sur');
        final l = o.retroceso == null ? '' : (o.retroceso == 'L' ? ', retroceso largo' : ', retroceso corto');
        final cEn = o.cara == null ? '' : (o.cara == 'N' ? ', facing north' : ', facing south');
        final lEn = o.retroceso == null ? '' : (o.retroceso == 'L' ? ', long push back' : ', short push back');
        _colacion(a, 'Retroceso y encendido aprobado$c$l', null, 'Push back and start up approved$cEn$lEn');
        a.retrocesoPendiente = false;
        _iniciarRetroceso(a);
        break;

      case Accion.giro180:
        if (!_puedeGirarEnRampa(a)) {
          _colacion(a, 'Negativo, no hay espacio para girar 180 en esta posición', null, 'Negative, unable to turn 180 at this position');
          break;
        }
        a.mantener = false;
        a.giroRampa = 15;
        _colacion(a, 'Giro de 180 en presente posición', null, 'Turning 180 at present position');
        break;

      case Accion.rodar:
        return _ordenRodar(a, o);

      case Accion.mantener:
        if (a.esLlegada && _pideFueraRampa(o)) {
          a.tieneRodaje = false;
          a.fueraRampa = true;
          _colacion(a, 'Mantengo fuera de rampa', null, 'Holding short of ramp');
          if (a.fase == Fase.pistaLibre) {
            _irFueraRampa(a);
          } else if (a.fase == Fase.rodandoLlegada) {
            final i = a.ruta.indexWhere((n) => n.endsWith('_1'), a.iRuta + (a.dTramo > 0 ? 1 : 0));
            if (i >= 0) {
              a.ruta = a.ruta.sublist(0, i + 1);
            } else {
              a.mantener = true;
            }
          }
          break;
        }
        if (o.tiene(Clave.mantengaFuera) || (o.pista != null && !o.tiene(Clave.alinear) && a.fase != Fase.alineado)) {
          a.autPista = false;
          a.autDespegar = false;
          a.detrasDe = null;
          _colacion(a, 'Mantengo fuera de ${_pistaTxt(p)}', 'Mantengo fuera de ${_pistaH(p)}', 'Holding short ${_pistaEn(p)}');
          break;
        }
        if (a.fase == Fase.alineado) {
          a.autDespegar = false;
          _colacion(a, 'Mantengo en posición ${_pistaTxt(p)}', 'Mantengo en posición ${_pistaH(p)}', 'Holding in position ${_pistaEn(p)}');
          break;
        }
        if (a.fase == Fase.alineando) {
          a.autDespegar = false;
          _colacion(a, 'Mantengo en posición ${_pistaTxt(p)}', 'Mantengo en posición ${_pistaH(p)}', 'Holding in position ${_pistaEn(p)}');
          break;
        }
        a.mantener = true;
        a.retrocesoPendiente = false;
        if (a.fase == Fase.rodandoSalida || a.fase == Fase.puntoEspera) {
          a.autPista = false;
          a.autDespegar = false;
          a.detrasDe = null;
        }
        _colacion(a, 'Mantengo posición', null, 'Holding position');
        break;

      case Accion.continuarRodaje:
        a.mantener = false;
        _colacion(a, 'Continúo rodaje', null, 'Continue taxi');
        break;

      case Accion.alinear:
        if (o.pista != null && o.pista != p.nombre) {
          _colacion(a, 'Negativo, vamos para la ${_pistaTxt(p)}, confirme', 'Negativo, vamos para la ${_pistaH(p)}, confirme', 'Negative, we are planned for ${_pistaEn(p)}, confirm');
          return true;
        }
        if (_personal.isNotEmpty) return _pistaConPersonal(a);
        if (_entraPorDelta(a) && _barraEncendidaPara(a)) return true;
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
            a.transitoVista = null;
            _colacion(a, 'Ruedo a posición y mantengo detrás', null, 'Behind, line up and wait ${_pistaEn(p)}, behind');
            break;
          }
        }
        a.detrasDe = null;
        a.autPista = true;
        final porDelta = _entraPorDelta(a) || o.calles.contains('D');
        final viaD = porDelta ? ' vía delta' : '';
        final viaDEn = porDelta ? ' via delta' : '';
        if (o.tiene(Clave.expedite)) a.expedite = true;
        if (bt && o.tiene(Clave.porPista)) {
          // «Ruede a posición y mantenga pista 36 vía delta, rodaje vía pista aprobado».
          _colacion(
            a,
            'Ruedo a posición y mantengo ${_pistaTxt(p)}$viaD, rodaje vía pista',
            'Ruedo a posición y mantengo ${_pistaH(p)}$viaD, rodaje vía pista',
            'Line up and wait ${_pistaEn(p)}$viaDEn, taxi via the runway',
          );
        } else if (bt) {
          _colacion(a, 'Ruedo a posición y mantengo ${_pistaTxt(p)}$viaD, backtrack aprobado', 'Ruedo a posición y mantengo ${_pistaH(p)}$viaD, backtrack aprobado',
              'Line up and wait ${_pistaEn(p)}$viaDEn, backtrack approved');
        } else {
          _colacion(a, 'Ruedo a posición y mantengo ${_pistaTxt(p)}', 'Ruedo a posición y mantengo ${_pistaH(p)}', 'Line up and wait ${_pistaEn(p)}');
        }
        if (a.fase == Fase.puntoEspera) _iniciarAlineacion(a);
        break;

      case Accion.despegar:
        if (o.pista != null && o.pista != p.nombre) {
          _colacion(a, 'Negativo, vamos para la ${_pistaTxt(p)}, confirme', 'Negativo, vamos para la ${_pistaH(p)}, confirme', 'Negative, we are planned for ${_pistaEn(p)}, confirm');
          return true;
        }
        if (_personal.isNotEmpty) return _pistaConPersonal(a);
        if (a.fase == Fase.alineado && pistaOcupada(a)) {
          _colacion(a, 'Negativo, pista ocupada', null, 'Negative, runway occupied');
          _falta('autorizó el despegue de ${_ind(a)} con la pista ocupada');
          return true;
        }
        if (_entraPorDelta(a) && _barraEncendidaPara(a)) return true;
        a.mantener = false;
        a.detrasDe = null;
        a.autPista = true;
        a.autDespegar = true;
        if (a.fase != Fase.alineado && a.fase != Fase.alineando && _necesitaBacktrack(a) && (o.tiene(Clave.backtrack) || o.tiene(Clave.porPista))) {
          // Rodar por la pista y despegar: «vía delta, backtrack aprobado,
          // pista 36 autorizado a despegar».
          final d = _entraPorDelta(a) || o.calles.contains('D');
          final bt = o.tiene(Clave.porPista) ? 'rodaje vía pista' : 'backtrack aprobado';
          final btEn = o.tiene(Clave.porPista) ? 'taxi via the runway' : 'backtrack approved';
          _colacion(a, '${_cap(_pistaTxt(p))}${d ? ' vía delta' : ''}, $bt, autorizado a despegar', '${_cap(_pistaH(p))}${d ? ' vía delta' : ''}, $bt, autorizado a despegar',
              '${_cap(_pistaEn(p))}${d ? ' via delta' : ''}, $btEn, cleared for takeoff');
        } else {
          _colacion(a, '${_cap(_pistaTxt(p))} autorizado a despegar', '${_cap(_pistaH(p))} autorizado a despegar', '${_cap(_pistaEn(p))} cleared for takeoff');
        }
        if (a.fase == Fase.alineado) {
          _rodarDespegue(a);
        } else if (a.fase == Fase.puntoEspera) {
          _iniciarAlineacion(a);
        }
        break;

      case Accion.expedite:
        a.expedite = true;
        if (_rodando.contains(a.fase)) {
          a.mantener = false;
          _colacion(a, 'Expedito rodaje', null, 'Expediting taxi');
          break;
        }
        _colacion(a, 'Expedite, pista libre', null, 'Expediting, runway vacated');
        break;

      case Accion.contacte:
        a.transferido = true;
        if (a.fase == Fase.frustrada) {
          // Ida al aire: pasa a la aproximación, que lo devolverá a final.
          _piloto(a, '$frecuenciaSalida, ${_ind(a)}.', '$frecuenciaSalida, ${_indH(a)}.', '$frecuenciaSalidaEn, ${_ind(a)}.');
          break;
        }
        a.tFase = 0;
        _piloto(a, '$frecuenciaSalida, ${_ind(a)}, hasta luego.', '$frecuenciaSalida, ${_indH(a)}, hasta luego.', '$frecuenciaSalidaEn, ${_ind(a)}, good day.');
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

  /// «Efectúe giro de 180 en foxtrot, abandone pista vía delta (o charlie)
  /// [a posición X | mantenga fuera de rampa | expedite]».
  bool _ordenGiroPista(Avion a, Orden o) {
    final p = a.pista;
    // Ya tiene la instrucción del giro: «expedite, pista libre» solo lo apura.
    if (a.giroVia != null && o.calles.isEmpty && o.posicion == null && !o.tiene(Clave.giro180) && !o.tiene(Clave.rodar) && !_pideFueraRampa(o)) {
      a.expedite = true;
      _colacion(a, 'Expedite, pista libre', null, 'Expediting, runway vacated');
      return true;
    }
    if (_otraPosicion(a, o)) return true;
    var via = p.salidaDefecto;
    for (final c in o.calles) {
      if (p.salida(c) != null) via = c;
    }
    a.giroVia = via;
    a.expedite = o.tiene(Clave.expedite);
    final fuera = o.tiene(Clave.mantengaFuera) || (o.tiene(Clave.mantener) && !o.tiene(Clave.rodar) && o.posicion == null);
    if (o.posicion != null) revelarPuesto(a.id); // la dijo bien
    a.fueraRampa = fuera;
    // Sin posición conocida no hay rodaje hasta la rampa: al librar la pedirá.
    a.tieneRodaje = !fuera && (o.posicion != null || o.tiene(Clave.rodar)) && puestoConocido(a);
    a.callesRodaje = [];
    if (a.tieneRodaje) _provocarConflicto(a);
    final f = calleHablada(p.giroEn!.substring(2));
    var cola = '', colaH = '', colaEn = '';
    if (a.tieneRodaje) {
      cola = ', a posición ${posicionEscrita(a.puesto)}';
      colaH = ', a posición ${posicionHablada(a.puesto)}';
      colaEn = ', to position ${posicionEscrita(a.puesto)}';
    } else if (fuera) {
      cola = colaH = ', mantengo fuera de rampa';
      colaEn = ', holding short of ramp';
    }
    if (a.expedite) {
      cola += ', expedito';
      colaH += ', expedito';
      colaEn += ', expediting';
    }
    _colacion(a, 'Giro de 180 en $f, abandono pista vía ${calleHablada(via)}$cola', 'Giro de ciento ochenta en $f, abandono pista vía ${calleHablada(via)}$colaH',
        'Turning 180 at $f, vacating via ${calleHablada(via)}$colaEn');
    return true;
  }

  /// Pista 36, ya cruzó delta: «bienvenido, abandone pista vía charlie,
  /// continúe a posición X» o «… mantenga fuera de rampa».
  bool _ordenLibrar36(Avion a, Orden o) {
    final p = a.pista;
    if (_otraPosicion(a, o)) return true;
    for (final c in o.calles) {
      final sal = p.salida(c);
      if (sal == null) continue;
      if (sal.s < a.sPista + 15) {
        _colacion(a, 'Negativo, ya pasamos ${calleHablada(c)}, confirme', null, 'Negative, already past ${calleHablada(c)}, confirm');
        return true;
      }
      if (sal.s < minimoCarrera(a)) {
        _colacion(a, 'Negativo, incapaz por ${calleHablada(c)}', null, 'Negative, unable ${calleHablada(c)}');
        return true;
      }
      a.salida = sal;
      a.salidaPedida = c;
    }
    final via = a.salida?.calle ?? p.salidas.last.calle;
    final fuera = _pideFueraRampa(o) || (o.tiene(Clave.mantener) && !o.tiene(Clave.rodar) && !o.tiene(Clave.continuar) && o.posicion == null);
    if (o.posicion != null) revelarPuesto(a.id); // la dijo bien
    a.fueraRampa = fuera;
    a.tieneRodaje = !fuera && (o.posicion != null || o.tiene(Clave.rodar) || o.tiene(Clave.continuar)) && puestoConocido(a);
    a.callesRodaje = [];
    if (o.tiene(Clave.expedite)) a.expedite = true;
    if (a.tieneRodaje) _provocarConflicto(a);
    var cola = '', colaH = '', colaEn = '';
    if (a.tieneRodaje) {
      cola = ', continúo a posición ${posicionEscrita(a.puesto)}';
      colaH = ', continúo a posición ${posicionHablada(a.puesto)}';
      colaEn = ', continue to position ${posicionEscrita(a.puesto)}';
    } else if (fuera) {
      cola = colaH = ', mantengo fuera de rampa';
      colaEn = ', holding short of ramp';
    }
    _colacion(
      a,
      'Abandono pista vía ${calleHablada(via)}$cola',
      'Abandono pista vía ${calleHablada(via)}$colaH',
      'Vacate runway via ${calleHablada(via)}$colaEn',
    );
    return true;
  }

  /// Llegada (en final o en pista): lo que hará tras abandonar la pista.
  /// «… and hold short of the ramp» o «… and taxi to position L-6».
  /// Devuelve la cola de la colación en español escrito, hablado e inglés.
  (String, String, String) _trasLibrar(Avion a, Orden o) {
    if (_pideFueraRampa(o)) {
      a.fueraRampa = true;
      a.tieneRodaje = false;
      return (', mantendremos fuera de rampa', ', mantendremos fuera de rampa', ', holding short of ramp');
    }
    if (o.posicion != null && a.puesto.isNotEmpty) {
      revelarPuesto(a.id); // la dijo bien (_otraPosicion ya revisó)
      a.fueraRampa = false;
      a.tieneRodaje = true;
      a.callesRodaje = [];
      return (', luego a posición ${posicionEscrita(a.puesto)}', ', luego a posición ${posicionHablada(a.puesto)}', ', then to position ${posicionEscrita(a.puesto)}');
    }
    return ('', '', '');
  }

  bool _pideFueraRampa(Orden o) => o.tiene(Clave.mantengaFuera) || (o.tiene(Clave.rampa) && o.tiene(Clave.mantener));

  /// Tras librar, sigue por la calle hasta el último punto antes de la rampa
  /// (D_1 en delta, C_1 en charlie) y ahí mantiene.
  bool _irFueraRampa(Avion a) {
    final nodo = a.nodoActual;
    if (!nodo.endsWith('_H')) return false;
    final meta = '${nodo.substring(0, nodo.length - 2)}_1';
    if (grafo.arista(nodo, meta) == null) return false;
    a.ruta = [nodo, meta];
    a.iRuta = 0;
    a.dTramo = 0;
    a.mantener = false;
    _fase(a, Fase.rodandoLlegada);
    return true;
  }

  /// El controlador dijo una posición que no es la del avión.
  bool _otraPosicion(Avion a, Orden o) {
    if (o.posicion == null) return false;
    if (gateLibre) return !_darPosicion(a, o.posicion!);
    if (a.puesto.isEmpty) {
      _negada = true;
      _alerta('${_ind(a)} aún no tiene posición asignada. Pídasela a Operaciones.');
      return true;
    }
    if (_mismaPosicion(o.posicion!, a.puesto)) return false;
    _negada = true;
    if (puestoConocido(a)) {
      _colacion(
        a,
        'Negativo, tenemos asignada la posición ${posicionEscrita(a.puesto)}, confirme',
        'Negativo, tenemos asignada la posición ${posicionHablada(a.puesto)}, confirme',
        'Negative, we are assigned position ${posicionEscrita(a.puesto)}, confirm',
      );
    } else {
      _alerta('Esa no es la posición de ${_ind(a)}. Pídasela a Operaciones.');
    }
    return true;
  }

  /// [gateLibre]: le cambia la posición a la que dijo la torre. Si no existe
  /// o no está libre, el piloto lo dice y devuelve false. «?5» = dijo solo el
  /// número («gate 5»): vale la que lo tenga.
  bool _darPosicion(Avion a, String dicha) {
    final todas = [...mdsdPuestosTerminal, ...mdsdPuestosCarga];
    final p = todas.where((x) => dicha.startsWith('?') ? x.substring(1) == dicha.substring(1) : x == dicha).firstOrNull;
    if (p == null) {
      _colacion(a, 'Negativo, esa posición no existe, confirme', null, 'Negative, that position does not exist, confirm');
      return false;
    }
    if (p == a.puesto) return true;
    if (_puestoOcupado(p, a) || _llegadaVaA(p, a)) {
      _colacion(a, 'Negativo, la posición ${posicionEscrita(p)} está ocupada, confirme', 'Negativo, la posición ${posicionHablada(p)} está ocupada, confirme',
          'Negative, position ${posicionEscrita(p)} is occupied, confirm');
      return false;
    }
    _paraLlegada.remove(a.puesto);
    a.puesto = p;
    _paraLlegada.add(p);
    tira(a.id)?.puesto = p;
    return true;
  }

  /// Una llegada que ya libró la pista rueda sola a su posición.
  void rodarSola(Avion a) {
    if (a.esLlegada && a.fase == Fase.pistaLibre) _iniciarRodajeLlegada(a);
  }

  bool _mismaPosicion(String dicha, String asignada) {
    if (asignada.isEmpty) return false;
    if (dicha.startsWith('?')) return dicha.substring(1) == asignada.substring(1);
    return dicha == asignada;
  }

  String _viaTxtEn(List<String> calles) => calles.isEmpty ? '' : ' via ${calles.map(calleHablada).join(', ')}';

  /// La ruta entra a la pista por delta (del punto de espera D a la pista).
  bool _cruzaDelta(List<String> ruta) {
    for (var i = 0; i + 1 < ruta.length; i++) {
      if (ruta[i] == 'D_H' && ruta[i + 1] == 'R_D') return true;
    }
    return false;
  }

  /// El tránsito que se le dijo que siga: el que retrocedió de esa posición, o
  /// el que tiene en frente (a menos de 600 m y delante de la nariz).
  Avion? _transitoASeguir(Avion a, Orden o) {
    const rodando = {Fase.retrocediendo, Fase.listoRodar, Fase.rodandoSalida, Fase.puntoEspera, Fase.rodandoLlegada, Fase.pistaLibre, Fase.librando};
    if (o.sigueDesde != null) {
      for (final b in aviones) {
        if (b == a || b.fuera || !rodando.contains(b.fase)) continue;
        if (_mismaPosicion(o.sigueDesde!, b.puesto)) return b;
      }
      return null;
    }
    Avion? mejor;
    var dMejor = 600.0;
    final nariz = P(cos(a.rumbo), sin(a.rumbo));
    for (final b in aviones) {
      if (b == a || b.fuera || !rodando.contains(b.fase)) continue;
      final v = b.pos - a.pos;
      final d = v.largo;
      if (d < 1 || d >= dMejor) continue;
      if ((v.x * nariz.x + v.y * nariz.y) / d < 0.2) continue; // detrás o de lado
      mejor = b;
      dMejor = d;
    }
    return mejor;
  }

  String _viaTxt(List<String> calles) => calles.isEmpty ? '' : ' vía ${calles.map(calleHablada).join(', ')}';

  bool _ordenRodar(Avion a, Orden o) {
    final p = a.pista;
    final calles = o.calles.toList();
    for (final c in calles) {
      if (!callesNavegables.contains(c)) {
        _colacion(a, 'Negativo, la calle ${calleHablada(c)} no conecta con la ${_pistaTxt(p)}', 'Negativo, la calle ${calleHablada(c)} no conecta con la ${_pistaH(p)}',
            'Negative, taxiway ${calleHablada(c)} does not connect with ${_pistaEn(p)}');
        return true;
      }
    }
    final dictadas = [
      for (final x in o.ruta)
        if (x == 'RWY' || callesNavegables.contains(x)) x,
    ];

    if (a.fase == Fase.enPuesto) {
      _colacion(a, 'Negativo, necesitamos retroceso', null, 'Negative, we need push back');
      return true;
    }

    // «Siga tránsito en frente» / «siga tránsito retrocedido desde P-16».
    Avion? lider;
    var siga = '', sigaEn = '';
    if (o.tiene(Clave.siga)) {
      lider = _transitoASeguir(a, o);
      if (lider == null) {
        _colacion(a, 'Negativo, no identificamos el tránsito a seguir, confirme', null, 'Negative, unable to identify the traffic to follow, confirm');
        return true;
      }
      if (o.sigueDesde != null) {
        siga = 'Sigo tránsito retrocedido desde ${posicionEscrita(lider.puesto)}';
        sigaEn = 'Follow traffic pushed back from ${posicionEscrita(lider.puesto)}';
      } else {
        siga = 'Sigo tránsito en frente';
        sigaEn = 'Follow traffic ahead';
      }
    }
    final numero = o.numeroSalida == null ? '' : ', número ${o.numeroSalida} para la salida';
    final numeroEn = o.numeroSalida == null ? '' : ', number ${o.numeroSalida} for departure';

    if (a.esLlegada) {
      if (lider != null) a.sigueA = lider.id;
      if (lider != null && a.fase == Fase.rodandoLlegada && o.posicion == null && o.calles.isEmpty) {
        a.mantener = false;
        _colacion(a, siga, null, sigaEn);
        return true;
      }
      if (_otraPosicion(a, o)) return true;
      if (o.posicion != null) revelarPuesto(a.id); // la dijo bien
      if (!puestoConocido(a)) {
        // El piloto no sabe su puesto: se lo tiene que dar la torre.
        _negada = true;
        _colacion(a, 'Confirme posición de estacionamiento', null, 'Confirm parking position');
        return true;
      }
      a.fueraRampa = false;
      a.callesRodaje = dictadas;
      a.mantener = false;
      if (o.tiene(Clave.expedite)) a.expedite = true;
      final pre = siga.isEmpty ? '' : '$siga, ';
      final preEn = sigaEn.isEmpty ? '' : '$sigaEn, ';
      _colacion(
        a,
        _cap('${pre}ruedo a posición ${posicionEscrita(a.puesto)}${_viaTxt(calles)}'),
        _cap('${pre}ruedo a posición ${posicionHablada(a.puesto)}${_viaTxt(calles)}'),
        _cap('${preEn}taxi to position ${posicionEscrita(a.puesto)}${_viaTxtEn(calles)}'),
      );
      _provocarConflicto(a);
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
    if (lider != null) {
      a.sigueA = lider.id;
      // Solo «siga tránsito en frente», ya rodando: sigue su ruta detrás del otro.
      if (o.esperaEn == null && calles.isEmpty && o.pista == null && !o.tiene(Clave.puntoEspera) && (a.fase == Fase.rodandoSalida || a.fase == Fase.puntoEspera) && a.nodoEspera != null) {
        a.mantener = false;
        _colacion(a, '$siga$numero', null, '$sigaEn$numeroEn');
        return true;
      }
    }
    var espera = pp.esperaDefecto;
    if (lider != null && !lider.esLlegada && lider.nodoEspera != null && lider.pista == pp) espera = lider.nodoEspera!;
    if (o.esperaEn != null) {
      if (!callesNavegables.contains(o.esperaEn)) {
        _colacion(a, 'Negativo, no hay punto de espera ${calleHablada(o.esperaEn!)} para la ${_pistaTxt(pp)}', 'Negativo, no hay punto de espera ${calleHablada(o.esperaEn!)} para la ${_pistaH(pp)}',
            'Negative, no holding point ${calleHablada(o.esperaEn!)} for ${_pistaEn(pp)}');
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
    if (a.fase == Fase.puntoEspera && a.nodoActual == espera) {
      _negada = true;
      _colacion(a, 'Ya estamos en punto de espera ${calleHablada(espera[0])} ${_pistaTxt(pp)}', 'Ya estamos en punto de espera ${calleHablada(espera[0])} ${_pistaH(pp)}',
          'Already at holding point ${calleHablada(espera[0])} ${_pistaEn(pp)}');
      return true;
    }
    final previa = List<String>.from(a.ruta), pi0 = a.iRuta, pd0 = a.dTramo, atras0 = a.nodoAtras;
    if (!_fijarRuta(a, espera, ordenRuta)) {
      a.ruta = previa;
      a.iRuta = pi0;
      a.dTramo = pd0;
      a.nodoAtras = atras0;
      final c = a.cara == null ? '' : ' con cara ${a.cara == 'N' ? 'norte' : 'sur'}';
      final cEn = a.cara == null ? '' : ' facing ${a.cara == 'N' ? 'north' : 'south'}';
      _colacion(a, 'Negativo, incapaz por esa ruta$c, confirme', null, 'Negative, unable that route$cEn, confirm');
      return true;
    }
    if (porPista && barraDelta && _cruzaDelta(a.ruta)) {
      a.ruta = previa;
      a.iRuta = pi0;
      a.dTramo = pd0;
      a.nodoAtras = atras0;
      _barraEncendidaPara(a);
      return true;
    }
    a.nodoEspera = espera;
    a.mantener = false;
    if (o.tiene(Clave.expedite)) a.expedite = true;
    a.autPista = porPista; // dictar la pista autoriza a entrar a ella
    a.autDespegar = false;
    a.detrasDe = null;
    String nombre(String x) => x == 'RWY' ? _pistaTxt(pp) : calleHablada(x);
    String nombreH(String x) => x == 'RWY' ? _pistaH(pp) : calleHablada(x);
    final rampa = o.tiene(Clave.rampa) ? 'rampa' : '';
    final via = ordenRuta.isEmpty && rampa.isEmpty ? '' : ' vía ${[if (rampa.isNotEmpty) rampa, ...ordenRuta.map(nombre)].join(', ')}';
    final viaH = ordenRuta.isEmpty && rampa.isEmpty ? '' : ' vía ${[if (rampa.isNotEmpty) rampa, ...ordenRuta.map(nombreH)].join(', ')}';
    final pe = calleHablada(espera[0]);
    final viaEn = ordenRuta.isEmpty && rampa.isEmpty ? '' : ' via ${[if (rampa.isNotEmpty) 'ramp', ...ordenRuta.map((x) => x == 'RWY' ? _pistaEn(pp) : calleHablada(x))].join(', ')}';
    final fuera = o.tiene(Clave.mantengaFuera) ? ', mantengo fuera de pista' : '';
    final fueraEn = o.tiene(Clave.mantengaFuera) ? ', holding short' : '';
    final pre = siga.isEmpty ? '' : '$siga, ';
    final preEn = sigaEn.isEmpty ? '' : '$sigaEn, ';
    _colacion(
      a,
      _cap('${pre}ruedo a punto de espera $pe ${_pistaTxt(pp)}$via$numero$fuera'),
      _cap('${pre}ruedo a punto de espera $pe ${_pistaH(pp)}$viaH$numero$fuera'),
      _cap('${preEn}taxi to holding point $pe ${_pistaEn(pp)}$viaEn$numeroEn$fueraEn'),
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
    if (a.guia.isNotEmpty && a.guiaFin != 'empalme') return '${a.guiaReversa ? 'Retroceso guiado' : 'Rodaje guiado'}$det';
    switch (a.fase) {
      case Fase.enFinal:
        if (a.distFinal > distEntrada) return 'Aproximando, ${(a.distFinal / nm).toStringAsFixed(0)} NM';
        return 'En final ${(a.distFinal / nm).toStringAsFixed(1)} NM${a.autAterrizar ? ' · autorizado' : ''}';
      case Fase.frustrada:
        return 'Ida al aire';
      case Fase.enPista:
        if (a.giro > 0) return 'Giro de 180° en pista';
        if (a.giroFinal && a.salida == null) return 'En pista, al final para giro de 180';
        if (_esperaGiroPista(a) && a.vel == 0) return 'En pista frente a F, espera instrucción';
        if (_esperaGiroPista(a) && a.sPista >= a.pista.sOrdenGiro) return a.giroVia == null ? 'En pista, pasó D: ordene giro de 180' : 'En pista hacia F para giro de 180';
        return 'En pista, aterrizando';
      case Fase.librando:
        return 'Librando por ${calle()}';
      case Fase.pistaLibre:
        return a.nodoActual.endsWith('_1') ? 'Fuera de rampa en ${a.salida?.calle ?? ''}, espera rodaje' : 'Pista libre en ${a.salida?.calle ?? ''}, espera rodaje';
      case Fase.rodandoLlegada:
        return a.ruta.isNotEmpty && !a.ruta.last.startsWith('P_') ? 'Rodando por ${calle()}, mantendrá fuera de rampa$det' : 'Rodando por ${calle()} a ${_puestoTxt(a)}$det';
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
