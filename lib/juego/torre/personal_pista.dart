// Ejercicio «Personal en pista»: Juliet Tango, Vigilancia, los tractores Mike
// 22 y Mike 23 y Mantenimiento de pista piden entrar al área de maniobras
// mientras llegan y salen aviones. El alumno los deja entrar, marca la pista
// ocupada, los saca a tiempo y los deja reingresar.
//
// Los aviones los lleva el motor de siempre ([MotorTorre]); aquí están los
// vehículos, lo que dicen, lo que entienden y las faltas del ejercicio.

import 'dart:math';

import 'fraseologia.dart';
import 'motor_torre.dart';

// ---------------------------------------------------------------------------
// El terreno, medido a lo largo de la pista
// ---------------------------------------------------------------------------

/// Coordenadas de pista: [s] metros desde el umbral 18 hacia el 36 y [lado]
/// metros al oeste (positivo) o al este (negativo) del eje.
class Terreno {
  final P _t18, _d;
  final double largo;
  Terreno._(this._t18, this._d, this.largo);

  factory Terreno(Grafo g) {
    final a = g.nodos['T18']!, b = g.nodos['T36']!;
    final l = a.dist(b);
    return Terreno._(a, (b - a) * (1 / l), l);
  }

  P punto(double s, [double lado = 0]) => _t18 + _d * s + P(_d.y, -_d.x) * lado;
  double s(P p) => (p.x - _t18.x) * _d.x + (p.y - _t18.y) * _d.y;
  double lado(P p) => (p.x - _t18.x) * _d.y - (p.y - _t18.y) * _d.x;

  /// Dentro de la pista o de su área de seguridad (hasta poco antes de los
  /// puntos de espera, que están entre 83 y 106 m del eje).
  bool enFranja(P p) {
    final x = s(p);
    return lado(p).abs() < anchoFranja && x > -extremoFranja && x < largo + extremoFranja;
  }
}

const double anchoFranja = 75, extremoFranja = 140;

/// Por dónde se sale de la pista y en qué punto verde se espera.
class SalidaPersonal {
  final String calle;
  final List<(double, double)> via; // de la pista hacia fuera, en (s, lado)
  final (double, double) verde;
  const SalidaPersonal(this.calle, this.via, this.verde);
}

/// Alfa, charlie y delta salen al oeste (a la plataforma); bravo, eco,
/// foxtrot y golf, al este.
const List<SalidaPersonal> salidasPersonal = [
  SalidaPersonal('A', [(-60, 0), (-90, 43), (-82, 106)], (20, 150)),
  SalidaPersonal('B', [(-40, 0), (-95, -60), (-140, -110)], (60, -118)),
  SalidaPersonal('C', [(752, 0), (768, 89), (780, 150)], (870, 140)),
  SalidaPersonal('D', [(1401, 0), (1365, 83), (1340, 140)], (1450, 140)),
  SalidaPersonal('E', [(2100, 0), (2140, -60)], (2060, -118)),
  SalidaPersonal('F', [(2200, 0), (2268, -33), (2340, -95)], (2420, -118)),
  SalidaPersonal('G', [(2875, 0), (2929, -54), (2950, -95)], (2850, -118)),
];

SalidaPersonal? salidaPersonal(String calle) => salidasPersonal.where((x) => x.calle == calle).firstOrNull;

// ---------------------------------------------------------------------------
// Las órdenes
// ---------------------------------------------------------------------------

enum AccionPersonal { informarPista, aprobar, abandonar, reingreso, mantener, posicion }

class OrdenPersonal {
  final Set<String> ids; // JT, VIG, M22, M23, MTO
  final AccionPersonal? accion;
  final String? calle, pista;
  final bool motivo; // dijo por qué (tránsito en final, para la salida…)
  final bool expedite;
  const OrdenPersonal(this.ids, this.accion, {this.calle, this.pista, this.motivo = false, this.expedite = false});
  OrdenPersonal con(AccionPersonal a) => OrdenPersonal(ids, a, calle: calle, pista: pista, motivo: motivo, expedite: expedite);
}

bool _parecida(String w, List<String> modelos, [int tope = 1]) => modelos.any((m) => w == m || (w.length > 3 && distanciaPalabras(w, m, tope) <= tope));

/// Palabras sin tildes, con las cifras sueltas seguidas unidas (1 8 -> 18).
List<String> _palabras(String texto) {
  final r = <String>[];
  var cifra = false;
  for (final w in palabrasConCifras(texto)) {
    final n = RegExp(r'^\d+$').hasMatch(w);
    if (n && cifra && w.length == 1 && r.last.length == 1) {
      r.last = r.last + w;
    } else {
      r.add(w);
    }
    cifra = n;
  }
  return r;
}

const Map<String, List<String>> _calles = {
  'A': ['alfa', 'alpha', 'alba', 'halfa'],
  'B': ['bravo', 'brabo'],
  'C': ['charlie', 'charli', 'charly', 'chali', 'sharli', 'yarli', 'charles'],
  'D': ['delta', 'derta'],
  'E': ['eco', 'echo'],
  'F': ['foxtrot', 'fox', 'foxtro'],
  'G': ['golf', 'golfo'],
};

String? _calleDe(String w) {
  for (final e in _calles.entries) {
    if (_parecida(w, e.value)) return e.key;
  }
  return null;
}

/// A quiénes nombra, con la posición de la primera palabra que los nombra.
(Set<String>, int) personalNombrado(String texto) {
  final p = _palabras(texto);
  final ids = <String>{};
  var primera = 1 << 20;
  void anotar(int i, String id) {
    ids.add(id);
    primera = min(primera, i);
  }

  for (var i = 0; i < p.length; i++) {
    final w = p[i];
    final sig = i + 1 < p.length ? p[i + 1] : '';
    if (w == 'jt' || (w == 'j' && sig == 't') || (_parecida(w, const ['juliet', 'juliett', 'julieta', 'yuliet', 'yulieta', 'julie', 'yulie']) && _parecida(sig, const ['tango', 'tengo']))) {
      anotar(i, 'JT');
    }
    if (_parecida(w, const ['vigilancia', 'vigilante'], 2)) anotar(i, 'VIG');
    if (_parecida(w, const ['mantenimiento'], 3)) anotar(i, 'MTO');
    if (const ['tractores', 'podadores', 'mikes', 'maikes'].contains(w)) {
      anotar(i, 'M22');
      anotar(i, 'M23');
    }
    if (const ['mike', 'maik', 'mai', 'maic', 'mic', 'mik', 'miki', 'miky', 'micke', 'mayk', 'myke', 'maiki', 'mikel', 'migue'].contains(w)) {
      // «Mike 22», «Mike 22 y 23», «Mike 22 23».
      for (var k = i + 1; k < p.length && k <= i + 4; k++) {
        if (p[k] == 'y') continue;
        if (!RegExp(r'^\d+$').hasMatch(p[k])) break;
        if (p[k].startsWith('22')) anotar(i, 'M22');
        if (p[k].endsWith('23')) anotar(i, 'M23');
      }
    }
  }
  return (ids, primera);
}

/// Interpreta una frase dirigida al personal. Null si no nombra a nadie al
/// principio (entonces va para un avión).
OrdenPersonal? interpretarPersonal(String texto) {
  final (ids, primera) = personalNombrado(texto);
  if (ids.isEmpty || primera > 5) return null;
  final p = _palabras(texto);
  bool hay(List<String> raices) => p.any((w) => raices.any(w.startsWith));
  bool frase(String f) => ' ${p.join(' ')} '.contains(' $f');

  String? pista;
  for (final w in p) {
    if (w == '18' || w == '36') pista = w;
  }

  // La calle: la que va tras «vía» o «por»; si no, la primera, sin contar la
  // de «punto de espera alfa».
  String? tras, suelta;
  for (var i = 0; i < p.length; i++) {
    final c = _calleDe(p[i]);
    if (c == null) continue;
    final antes = i > 0 ? p[i - 1] : '';
    final antes2 = i > 1 ? p[i - 2] : '';
    if (antes == 'espera' || antes == 'para') continue;
    if (const ['via', 'por', 'bia', 'vias'].contains(antes) || (const ['via', 'por'].contains(antes2) && const ['la', 'calle', 'rodaje'].contains(antes))) {
      tras ??= c;
    } else {
      suelta ??= c;
    }
  }

  final negado = hay(const ['negativ']) || frase('no aprobado') || frase('no autorizado');
  final escucha = hay(const ['escucha']);
  AccionPersonal? a;
  if (negado) {
    a = AccionPersonal.mantener;
  } else if (hay(const ['abandon', 'salga', 'salgan', 'retir', 'desaloj', 'despej', 'evacu', 'libere', 'liberen'])) {
    a = AccionPersonal.abandonar;
  } else if (hay(const ['reingres', 'reingre', 'reintegr', 'retom', 'reanud']) || frase('re ingres') || frase('vuelva a entrar') || frase('continue') || frase('continu') || frase('prosiga')) {
    a = AccionPersonal.reingreso;
  } else if (hay(const ['aprob', 'autoriz', 'proced', 'ingres', 'afirm']) || frase('entre a ') || frase('entren ') || frase('como solicit') || frase('puede entrar') || frase('puede salir')) {
    a = AccionPersonal.aprobar;
  } else if (hay(const ['esper', 'deteng']) || frase('stand by') || (hay(const ['manteng']) && !escucha)) {
    a = AccionPersonal.mantener;
  } else if (frase('posicion') || frase('donde') || frase('ubicacion') || frase('notifique')) {
    a = AccionPersonal.posicion;
  } else if (pista != null) {
    a = AccionPersonal.informarPista;
  }
  return OrdenPersonal(
    ids,
    a,
    calle: tras ?? suelta,
    pista: pista,
    motivo: p.contains('final') || hay(const ['transito', 'trafic', 'despeg', 'aeronave', 'avion', 'llegada']) || frase('para la salida'),
    expedite: hay(const ['exped', 'rapid', 'inmediat', 'apur']),
  );
}

// ---------------------------------------------------------------------------
// Las personas
// ---------------------------------------------------------------------------

enum EstadoPersonal {
  porLlamar,
  pidePista, // JT y Vigilancia preguntan la pista en uso
  pideIngreso,
  entrando,
  trabajando,
  retirando, // va hacia el área verde
  enVerde, // fuera de la pista, a la escucha
  reingresando,
  pideSalir, // terminó y pide abandonar el área
  saliendo,
  fuera,
}

enum TipoPersonal { chequeo, tractor, mantenimiento }

class Persona {
  final String id, nombre;
  final TipoPersonal tipo;
  Persona(this.id, this.nombre, this.tipo, this.pos);

  EstadoPersonal estado = EstadoPersonal.porLlamar;
  P pos;
  double rumbo = -pi / 2;
  List<P> camino = []; // lo que le falta por recorrer
  bool detenido = false; // «mantenga posición»
  bool expedite = false;
  bool avisoEspera = false; // ya dijo que espera fuera por un avión
  double tReclamo = double.infinity; // cuándo vuelve a llamar

  // El trabajo
  String entrada = 'D', salida = 'A'; // calles que pide
  String? verdeEn; // por dónde se retiró (null: directo a la grama)
  List<double> metas = []; // chequeo: a qué s le falta ir
  double sGuardada = 0; // dónde iba cuando lo sacaron
  String desde = 'C', hasta = 'D'; // tramo de trabajo
  double sTrabajo = 0, ladoTrabajo = 0;
  double resto = 0; // segundos de trabajo que le faltan
  double _ida = 1;
  bool luces = false; // mantenimiento: luces de pista, ocupando el borde

  bool get visible => estado.index >= EstadoPersonal.entrando.index && estado != EstadoPersonal.fuera;
  bool get activa => estado != EstadoPersonal.fuera && estado != EstadoPersonal.porLlamar;
  bool get enBorde => ladoTrabajo.abs() < anchoFranja;
}

class FaltaPersonal {
  final double t;
  final String texto;
  final bool grave;
  const FaltaPersonal(this.t, this.texto, this.grave);
  int get puntos => grave ? 15 : 5;
}

enum NivelPersonal {
  facil('Fácil', 'Llama una sola persona. De vez en cuando sale o llega un avión.'),
  medio('Medio', 'Llaman tres, uno detrás del otro, y hay más aviones.'),
  dificil('Difícil', 'Pueden llamar todos a la vez, con aviones llegando y saliendo.');

  final String nombre, detalle;
  const NivelPersonal(this.nombre, this.detalle);
}

/// Los que pueden llamar. Los dos tractores llaman juntos.
const Map<String, String> gruposPersonal = {
  'JT': 'Juliet Tango',
  'VIG': 'Vigilancia',
  'MIKE': 'Mike 22 y 23',
  'MTO': 'Mantenimiento',
};

/// Segundos de margen para poner y para quitar el marcador de pista ocupada.
const double margenMarcar = 25, margenDesmarcar = 40;

/// Segundos que el que aterrizó espera a que le digan el gate antes de rodar
/// solo a uno libre.
const double esperaGate = 40;

/// Un avión en final a menos de esto no deja entrar a nadie a la pista.
const double finalCerca = 4 * nm;

String _calleTxt(String c) => c == 'E' ? 'eco' : calleHablada(c);
String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
String _y(Iterable<String> l) {
  final x = l.toList();
  return x.length < 2 ? x.join() : '${x.sublist(0, x.length - 1).join(', ')} y ${x.last}';
}

// ---------------------------------------------------------------------------
// El ejercicio
// ---------------------------------------------------------------------------

class EjercicioPersonal {
  final NivelPersonal nivel;
  final MotorTorre m;
  late final Terreno terreno = Terreno(m.grafo);
  final Random _rnd;
  final bool _mixto;

  final List<Persona> gente = [];
  final List<(double, List<Persona>)> _porLlamar = [];
  final List<Transmision> _cola = [];
  final List<FaltaPersonal> faltas = [];
  int retiros = 0, retirosConMotivo = 0, idasAlAire = 0;

  /// El marcador de «pista ocupada» que pone el alumno.
  bool marcada = false;
  double _tDesajuste = 0;

  /// Cuántas veces más rápido que el reloj corre el ejercicio (1 a 4). Los
  /// plazos del alumno (marcador, reclamos) se cuentan en tiempo real.
  double velocidad = 1;
  static const velocidadMaxima = 4;

  /// Por qué estuvo mal la última autorización a aterrizar (null = nada que
  /// explicar). La pantalla la muestra encima del mapa.
  String? explicacion;
  bool _desajusteAnotado = false;

  bool sinTrafico = false; // pruebas: que no aparezcan aviones solos
  double _tAvion = double.infinity; // cuándo aparece el próximo avión
  int _oleada = 1; // aviones que faltan de la oleada
  int _puestos = 0; // los que ya aparecieron
  bool? _ultimoFueLlegada;
  final Set<String> _incursiones = {};
  final Set<String> _enVuelo = {};
  final Set<String> _esperanFuera = {}; // la torre les dijo que mantengan

  EjercicioPersonal._(this.nivel, this.m, this._rnd, this._mixto);

  /// [soloGrupo]: en fácil, quién llama (null = al azar).
  factory EjercicioPersonal({required NivelPersonal nivel, String? pista, String? soloGrupo, bool mixto = false, Random? azar}) {
    final r = azar ?? Random();
    final m = MotorTorre(ConfigTorre(
      semilla: 1 + r.nextInt(1 << 20),
      pistaEnUso: pista ?? (r.nextBool() ? '18' : '36'),
      traficoAutomatico: false,
      transitosVfr: false,
      posicionesOcultas: false,
      idioma: mixto ? IdiomaPractica.mixto : IdiomaPractica.espanol,
    ));
    m.rnav.cambiarTodas(false);
    m.rnav36.cambiarTodas(false);
    m.sids18.visibles.clear();
    m.sids.visibles.clear();
    m.barraDelta = false;
    m.gateLibre = true;
    m.tomarTransmisiones();
    final e = EjercicioPersonal._(nivel, m, r, mixto);
    m.personalEnPista = () => [for (final p in e.gente) if (e.dentro(p)) p.nombre];
    e._preparar(soloGrupo);
    return e;
  }

  String get pista => m.enUso.nombre;
  double get tiempo => m.tiempo;

  // -------------------------------------------------------------- preparación

  void _preparar(String? solo) {
    final grupos = gruposPersonal.keys.toList()..shuffle(_rnd);
    final elegidos = switch (nivel) {
      NivelPersonal.facil => [solo ?? grupos.first],
      NivelPersonal.medio => grupos.take(3).toList(),
      NivelPersonal.dificil => grupos,
    };
    var t = 4.0;
    for (final g in elegidos) {
      final l = _crear(g);
      gente.addAll(l);
      _porLlamar.add((t, l));
      t += nivel == NivelPersonal.medio ? 35 + _rnd.nextInt(50) : _rnd.nextInt(12);
    }
    _sistema('Pista en uso $pista. Viento ${m.vientoDir.toString().padLeft(3, '0')}° a ${m.vientoVel} nudos. QNH ${m.qnhTexto}.');
  }

  List<Persona> _crear(String grupo) {
    P nodo(String n) => m.grafo.nodos[n]!;
    switch (grupo) {
      case 'JT':
      case 'VIG':
        final p = Persona(grupo, grupo == 'JT' ? 'Juliet Tango' : 'Vigilancia', TipoPersonal.chequeo, nodo('C_P14'));
        // Empieza por la cabecera contraria a la pista en uso, para ver de
        // frente al que venga en final.
        if (pista == '18') {
          p
            ..entrada = 'D'
            ..salida = 'A'
            ..metas = [terreno.largo, 0];
        } else {
          p
            ..entrada = 'C'
            ..salida = 'D'
            ..metas = [0, terreno.largo, 1401];
        }
        return [p];
      case 'MTO':
        final p = Persona('MTO', 'Mantenimiento de pista', TipoPersonal.mantenimiento, nodo('C_P14'));
        final (a, b, s0, s1) = const [('A', 'C', 120, 680), ('B', 'C', 120, 680), ('C', 'D', 830, 1320), ('D', 'F', 1480, 2120)][_rnd.nextInt(4)];
        p
          ..desde = a
          ..hasta = b
          ..luces = _rnd.nextBool()
          ..sTrabajo = s0 + _rnd.nextInt(s1 - s0).toDouble()
          ..entrada = b == 'F' || (b == 'D' && _rnd.nextBool()) ? 'D' : 'C'
          ..resto = 300 + _rnd.nextInt(61).toDouble();
        p
          ..ladoTrabajo = p.luces ? 25 : 0
          ..salida = p.entrada;
        return [p];
      default:
        final entreCD = _rnd.nextBool();
        final oeste = _rnd.nextBool();
        final solo = nivel == NivelPersonal.facil;
        // Quién queda dentro del área de seguridad: los dos, uno o (pocas
        // veces) ninguno. En fácil, el que llama siempre queda dentro.
        final caso = solo ? 0 : _rnd.nextInt(7);
        final dentro = {'M22': caso <= 1 || caso == 2 || caso == 3, 'M23': caso <= 1 || caso == 4 || caso == 5};
        final base = entreCD ? 1000 + _rnd.nextInt(200) : 250 + _rnd.nextInt(250);
        final resto = 180 + _rnd.nextInt(80).toDouble();
        return [
          for (final (i, id) in [if (true) 'M22', if (!solo) 'M23'].indexed)
            Persona(id, 'Mike ${id.substring(1)}', TipoPersonal.tractor, nodo('C_L1'))
              ..entrada = 'D'
              ..salida = 'D'
              ..desde = entreCD ? 'C' : 'A'
              ..hasta = entreCD ? 'D' : 'C'
              ..sTrabajo = base + i * 170.0
              ..ladoTrabajo = (dentro[id]! ? 45.0 : 125.0) * (oeste ? 1 : -1)
              ..resto = resto,
        ];
    }
  }

  // ------------------------------------------------------------------- radio

  List<Transmision> tomarTransmisiones() {
    _revisarMotor();
    final r = List<Transmision>.of(_cola);
    _cola.clear();
    return r;
  }

  void _sistema(String t, {Sonido sonido = Sonido.ninguno}) => _cola.add(Transmision(quien: 'SISTEMA', texto: t, sistema: true, sonido: sonido, t: tiempo));

  void _dice(List<Persona> l, String texto) {
    final quien = _y(l.map((p) => p.nombre));
    _cola.add(Transmision(quien: quien, texto: texto, hablado: texto, t: tiempo));
  }

  void _falta(String texto, {bool grave = true}) {
    faltas.add(FaltaPersonal(tiempo, _cap(texto), grave));
    _sistema('Falta: $texto (−${faltas.last.puntos})', sonido: grave ? Sonido.mareo : Sonido.alerta);
  }

  /// Lo que dicen los aviones pasa a la misma radio; las faltas del motor
  /// cuentan aquí y se quitan los avisos que este ejercicio no usa.
  void _revisarMotor() {
    for (final t in m.tomarTransmisiones()) {
      if (t.sistema) {
        final f = RegExp(r'^Falta: (.*) \(−50\)$').firstMatch(t.texto);
        if (f != null) {
          final leve = f[1]!.startsWith('le habló en');
          _falta(f[1]!, grave: !leve);
          if (f[1]!.contains('final corto') || f[1]!.contains('aterrizar a tiempo')) idasAlAire++;
          continue;
        }
        if (t.texto.contains('No transfirió') || t.texto.contains(' estacionado en ')) continue;
        if (t.texto.contains(' en el aire.')) {
          _sistema('${t.texto.split(' en el aire.').first} en el aire.', sonido: Sonido.completado);
          continue;
        }
      }
      _cola.add(t);
    }
  }

  String _tramo(Persona p) => 'entre ${_calleTxt(p.desde)} y ${_calleTxt(p.hasta)}';

  /// La llamada (o el reclamo) según en qué está cada quien.
  void _llamar(List<Persona> l) {
    final p = l.first;
    final yo = _y(l.map((x) => x.nombre));
    final varios = l.length > 1;
    for (final x in l) {
      x.tReclamo = tiempo + (x.estado == EstadoPersonal.enVerde ? 90 : 60) * velocidad;
    }
    switch (p.estado) {
      case EstadoPersonal.porLlamar:
        for (final x in l) {
          x.estado = x.tipo == TipoPersonal.chequeo ? EstadoPersonal.pidePista : EstadoPersonal.pideIngreso;
        }
        _dice(
            l,
            switch (p.tipo) {
              TipoPersonal.chequeo => 'Buenos días, Torre, $yo, queremos realizar el chequeo de la pista, ¿me puede indicar cuál pista tiene en uso?',
              TipoPersonal.tractor => 'Torre, buenos días, $yo, ${varios ? 'queremos' : 'quiero'} ingresar a cortar grama ${_tramo(p)}, al ${p.ladoTrabajo > 0 ? 'oeste' : 'este'} de la pista. '
                  '${_dondeCortan(l)}.',
              TipoPersonal.mantenimiento => p.luces
                  ? 'Torre, buenos días, mantenimiento de pista, queremos chequear las luces de pista ${_tramo(p)}, ocupando el borde, ingresando vía ${_calleTxt(p.entrada)}.'
                  : 'Torre, buenos días, mantenimiento de pista, queremos realizar un chequeo ${_tramo(p)}, ingresando vía ${_calleTxt(p.entrada)}.',
            });
      case EstadoPersonal.pidePista:
        _dice(l, 'Torre, $yo, ¿me confirma la pista en uso?');
      case EstadoPersonal.pideIngreso:
        _dice(l, p.tipo == TipoPersonal.chequeo ? 'Torre, $yo, cuando listo, autoríceme el ingreso vía ${_calleTxt(p.entrada)} para iniciar el chequeo.' : 'Torre, $yo, a la espera de su aprobación para ingresar.');
      case EstadoPersonal.enVerde:
        _dice(l, 'Torre, $yo, en el área verde, ${varios ? 'listos' : 'listo'} para reingresar cuando autorice.');
      case EstadoPersonal.pideSalir:
        _dice(
            l,
            switch (p.tipo) {
              TipoPersonal.chequeo => 'Torre, $yo, chequeo de pista finalizado sin novedad, autoríceme a abandonar el área vía ${_calleTxt(p.salida)} plataforma.',
              TipoPersonal.tractor => 'Torre, $yo, terminamos de cortar ${_tramo(p)}, solicitamos abandonar el área vía ${_calleTxt(p.salida)}.',
              TipoPersonal.mantenimiento => 'Torre, mantenimiento de pista, chequeo finalizado, solicitamos abandonar la pista vía ${_calleTxt(p.salida)}.',
            });
      default:
        break;
    }
  }

  String _dondeCortan(List<Persona> l) {
    final borde = l.where((x) => x.enBorde).map((x) => x.nombre), libre = l.where((x) => !x.enBorde).map((x) => x.nombre);
    if (libre.isEmpty) return l.length > 1 ? 'Los dos en el borde de pista' : 'En el borde de pista';
    if (borde.isEmpty) return 'Los dos fuera del área de seguridad';
    return '${_y(borde)} en el borde de pista y ${_y(libre)} fuera del área de seguridad';
  }

  // --------------------------------------------------------------- situación

  /// Está ahora mismo en la pista o en su área de seguridad.
  bool dentro(Persona p) => p.visible && terreno.enFranja(p.pos);

  /// Ya aprobado, su camino lo mete en la pista dentro de poco (600 m).
  bool _vaAEntrar(Persona p) {
    if (!p.visible || p.detenido) return false;
    var d = 0.0;
    var antes = p.pos;
    for (final q in p.camino) {
      d += antes.dist(q);
      if (d > 600) return false;
      if (terreno.enFranja(q)) return true;
      antes = q;
    }
    return false;
  }

  /// La verdad con la que se compara el marcador: hay personal dentro, o ya
  /// aprobado para entrar.
  bool get ocupada => gente.any((p) => dentro(p) || _vaAEntrar(p));

  bool get personalTerminado => gente.every((p) => p.estado == EstadoPersonal.fuera);
  bool get terminado => m.terminado || (personalTerminado && !m.aviones.any((a) => _pendientes.contains(a.fase)));
  static const _pendientes = {Fase.enFinal, Fase.frustrada, Fase.enPista, Fase.librando, Fase.rodandoSalida, Fase.puntoEspera, Fase.alineando, Fase.alineado, Fase.despegando};

  int get nota => max(0, 100 - faltas.fold<int>(0, (a, f) => a + f.puntos));

  /// Una salida que va por esa calle o espera en ella.
  Avion? _avionEn(String calle) {
    for (final a in m.aviones) {
      if (a.fuera) continue;
      if ((a.fase == Fase.rodandoSalida || a.fase == Fase.puntoEspera) && a.nodoEspera == '${calle}_H') return a;
    }
    return null;
  }

  /// Un avión que está usando la pista o está por usarla.
  Avion? _avionEnPista({double cerca = 0}) {
    for (final a in m.aviones) {
      if (a.fuera) continue;
      const usan = {Fase.enPista, Fase.librando, Fase.alineando, Fase.alineado, Fase.despegando};
      if (usan.contains(a.fase) || (a.fase == Fase.enFinal && a.distFinal < cerca)) return a;
      if (a.fase == Fase.frustrada && a.sPista < m.enUso.largo) return a;
    }
    return null;
  }

  // ----------------------------------------------------------------- órdenes

  /// Oye una frase de la torre. Devuelve false si no la entendió nadie.
  /// [forzada]: la acción que entendió Haiku cuando aquí no se encontró.
  bool ejecutar(String texto, {String? oido, AccionPersonal? forzada}) {
    if (m.terminado) return false;
    var o = interpretarPersonal(texto);
    if (o == null) return _alAvion(texto, oido);
    if (o.accion == null && forzada != null) o = o.con(forzada);
    _cola.add(Transmision(quien: 'TORRE', texto: texto, controlador: true, t: tiempo));
    final l = [for (final p in gente) if (o.ids.contains(p.id) && p.activa) p];
    if (l.isEmpty) {
      _sistema('Ese personal no está en la frecuencia ahora.', sonido: Sonido.alerta);
      return false;
    }
    if (o.accion == null) {
      _sistema('No se entendió la instrucción para ${_y(l.map((p) => p.nombre))}. Diga si aprueba el ingreso, que abandone la pista, el reingreso…', sonido: Sonido.alerta);
      return false;
    }
    // Cada estado contesta por su lado: si les toca lo mismo, hablan juntos.
    final hechos = <Persona>{};
    for (final p in l) {
      if (hechos.contains(p)) continue;
      final iguales = [for (final q in l) if (q.estado == p.estado && !hechos.contains(q)) q];
      hechos.addAll(iguales);
      _cumplir(iguales, o);
    }
    return true;
  }

  bool _alAvion(String texto, String? oido) {
    final ok = m.ejecutar(texto, oido: oido);
    final acc = m.ultimaAccion;
    final ind = m.ultimaOrden?.indicativo;
    if (ok && ind != null && m.avion(ind) != null) {
      _revisarMotor();
      if (acc == Accion.continuarAprox) explicacion = null;
      if (m.avion(ind)!.fueraRampa || acc == Accion.mantener) {
        _esperanFuera.add(ind);
      } else if (acc != null) {
        _esperanFuera.remove(ind);
      }
      if (acc == Accion.aterrizar && ocupada && m.avion(ind)!.autAterrizar) {
        // La autorización no vale: el avión sigue en final sin ella.
        m.avion(ind)!.autAterrizar = false;
        final av = indicativoEscrito(ind);
        _falta('autorizó a aterrizar a $av con personal en la pista: debía instruirlo a continuar la aproximación');
        explicacion = 'No autorice a aterrizar con personal todavía en la pista. Instruya al avión a continuar la aproximación: «${fraseContinue(av)}». '
            'El personal de tierra está oyendo y puede entender que mandó a aterrizar el avión con ellos aún en la pista. '
            'La autorización quedó anulada: désela de nuevo cuando la pista esté libre.';
        _sistema(explicacion!);
      } else if ((acc == Accion.despegar || acc == Accion.alinear) && ocupada && m.avion(ind)!.autPista) {
        _falta('autorizó a ${indicativoEscrito(ind)} a entrar a la pista con personal que ya tenía aprobado el ingreso');
      } else if ((acc == Accion.aterrizar || acc == Accion.despegar) && marcada && !ocupada) {
        _falta('autorizó a ${indicativoEscrito(ind)} con el marcador de pista ocupada todavía puesto', grave: false);
      }
    }
    return ok;
  }

  /// Lo que se le dice al que llega mientras la pista está ocupada.
  String fraseContinue(String avion) => '$avion, continúe aproximación pista $pista, viento ${m.vientoDir.toString().padLeft(3, '0')} grados ${m.vientoVel} nudos, QNH ${m.qnhTexto.replaceAll('.', ' decimal ')}';

  /// ¿Aprobarles la entrada es un error? Lo dicen ellos y queda la falta.
  bool _entradaMala(List<Persona> l) {
    final a = _avionEnPista(cerca: finalCerca);
    if (a == null) return false;
    final id = indicativoEscrito(a.id), yo = _y(l.map((p) => p.nombre));
    if (a.fase == Fase.enFinal) {
      _dice(l, 'Negativo, Torre, tránsito en final a la vista, mantengo fuera de pista, $yo.');
      _falta('aprobó el ingreso de $yo con $id a ${(a.distFinal / nm).toStringAsFixed(1)} millas en final');
    } else {
      _dice(l, 'Negativo, Torre, hay un tránsito en la pista, mantengo fuera, $yo.');
      _falta('aprobó el ingreso de $yo con $id en la pista');
    }
    return true;
  }

  void _cumplir(List<Persona> l, OrdenPersonal o) {
    final p = l.first;
    final yo = _y(l.map((x) => x.nombre));
    final varios = l.length > 1;
    void aLaEscucha(double seg) {
      for (final x in l) {
        x.tReclamo = tiempo + seg * velocidad;
      }
    }

    void recibido() {
      aLaEscucha(120);
      _dice(l, 'Recibido, ${varios ? 'mantenemos' : 'mantengo'} la escucha, $yo.');
    }

    void noAplica(String t) => _sistema('$yo: $t', sonido: Sonido.alerta);

    if (o.accion == AccionPersonal.posicion) {
      _dice(l, 'Torre, ${l.map((x) => '${x.nombre}, ${_donde(x)}').join('; ')}.');
      return;
    }

    switch (p.estado) {
      case EstadoPersonal.pidePista:
        if (o.accion == AccionPersonal.mantener) return recibido();
        if (o.pista == null) {
          _dice(l, 'Torre, $yo, ¿me confirma la pista en uso?');
          return aLaEscucha(60);
        }
        if (o.pista != pista) {
          _falta('le dio a $yo la pista ${o.pista} y la pista en uso es la $pista');
          _dice(l, 'Torre, $yo, ¿me confirma la pista en uso?');
          return aLaEscucha(60);
        }
        for (final x in l) {
          x.estado = EstadoPersonal.pideIngreso;
        }
        if (o.accion == AccionPersonal.aprobar) return _entrar(l, o);
        aLaEscucha(60);
        _dice(l, 'Recibido, Torre, cuando listo, autoríceme el ingreso vía ${_calleTxt(p.entrada)} para iniciar el chequeo, $yo.');

      case EstadoPersonal.pideIngreso:
        if (o.accion == AccionPersonal.aprobar || o.accion == AccionPersonal.reingreso) return _entrar(l, o);
        if (o.accion == AccionPersonal.informarPista) return aLaEscucha(20);
        recibido();

      case EstadoPersonal.entrando:
      case EstadoPersonal.reingresando:
      case EstadoPersonal.trabajando:
      case EstadoPersonal.saliendo:
        if (o.accion == AccionPersonal.abandonar) {
          if (p.estado != EstadoPersonal.saliendo) return _retirar(l, o);
          for (final x in l) {
            x.expedite = true;
          }
          _dice(l, 'Abandonando el área, $yo.');
          return;
        }
        if (o.accion == AccionPersonal.mantener) {
          for (final x in l) {
            x.detenido = true;
          }
          _dice(l, '${varios ? 'Mantenemos' : 'Mantengo'} posición, $yo.');
          return;
        }
        if (o.accion == AccionPersonal.informarPista) return;
        final parados = [for (final x in l) if (x.detenido) x];
        if (parados.isEmpty) return noAplica(p.estado == EstadoPersonal.saliendo ? 'ya va saliendo.' : 'ya tiene aprobado el ingreso.');
        if (parados.any((x) => !dentro(x) && x.camino.any(terreno.enFranja)) && _entradaMala(parados)) return;
        for (final x in parados) {
          x.detenido = false;
        }
        _dice(l, 'Recibido, ${varios ? 'continuamos' : 'continúo'}, $yo.');

      case EstadoPersonal.retirando:
      case EstadoPersonal.enVerde:
        if (o.accion == AccionPersonal.reingreso || o.accion == AccionPersonal.aprobar) return _reingresar(l);
        if (o.accion == AccionPersonal.abandonar && p.estado == EstadoPersonal.retirando) {
          if (o.expedite) {
            for (final x in l) {
              x.expedite = true;
            }
          }
          _dice(l, 'Abandonando la pista, $yo.');
          return;
        }
        recibido();

      case EstadoPersonal.pideSalir:
        // Los tractores ya terminaron, pero primero los quiere fuera del borde.
        if (p.tipo == TipoPersonal.tractor && o.accion == AccionPersonal.abandonar && o.calle == null && l.any(dentro)) return _retirar(l, o);
        if (o.accion == AccionPersonal.aprobar || o.accion == AccionPersonal.abandonar) return _salir(l, o);
        recibido();

      default:
        break;
    }
  }

  List<P> _rampa(P desde, String calle) {
    // De donde esté la gente en plataforma al punto antes de la pista.
    var origen = 'C_P14';
    for (final n in const ['C_P14', 'C_L1']) {
      if (m.grafo.nodos[n]!.dist(desde) < 5) origen = n;
    }
    return [for (final n in m.grafo.ruta(origen, '${calle}_1') ?? const <String>[]) m.grafo.nodos[n]!];
  }

  P _p((double, double) q) => terreno.punto(q.$1, q.$2);

  /// De la calle al lugar de trabajo.
  List<P> _alTrabajo(Persona p, String calle) {
    final v = salidaPersonal(calle)!.via;
    if (p.tipo == TipoPersonal.chequeo) return [for (final q in v.reversed) _p(q)];
    if (p.tipo == TipoPersonal.mantenimiento) return [for (final q in v.reversed) _p(q), terreno.punto(p.sTrabajo), if (p.ladoTrabajo != 0) terreno.punto(p.sTrabajo, p.ladoTrabajo)];
    // Los tractores van por la grama; si trabajan al este, cruzan la pista.
    final signo = p.ladoTrabajo.sign;
    if (signo > 0) return [_p(v.last), terreno.punto(v.last.$1 - 60, 125), terreno.punto(p.sTrabajo, 125), terreno.punto(p.sTrabajo, p.ladoTrabajo)];
    return [for (final q in v.reversed) _p(q), terreno.punto(v.first.$1, -125), terreno.punto(p.sTrabajo, -125), terreno.punto(p.sTrabajo, p.ladoTrabajo)];
  }

  void _entrar(List<Persona> l, OrdenPersonal o) {
    final yo = _y(l.map((x) => x.nombre));
    final calle = const ['A', 'C', 'D'].contains(o.calle) ? o.calle! : l.first.entrada;
    final caminos = {
      for (final x in l) x: [if (calle == 'A') ..._porAlfa() else ..._rampa(x.pos, calle), ..._alTrabajo(x, calle)]
    };
    if (caminos.values.any((c) => c.any(terreno.enFranja)) && _entradaMala(l)) {
      for (final x in l) {
        x.tReclamo = tiempo + 90 * velocidad;
      }
      return;
    }
    for (final (i, x) in l.indexed) {
      x
        ..camino = caminos[x]!
        ..pos = caminos[x]!.first
        ..estado = EstadoPersonal.entrando
        ..detenido = false
        ..avisoEspera = false
        ..tReclamo = double.infinity;
      // En fila, no uno encima del otro.
      if (i > 0) x.pos = x.pos + const P(0, -25) * i.toDouble();
    }
    _dice(l, 'Ingreso aprobado vía ${_calleTxt(calle)}, $yo.');
    if (_tAvion == double.infinity) _tAvion = tiempo + (nivel == NivelPersonal.dificil ? 10 : 60 + _rnd.nextInt(70));
  }

  List<P> _porAlfa() => [for (final n in m.grafo.ruta('C_P14', 'A_PL') ?? const <String>[]) m.grafo.nodos[n]!];

  void _retirar(List<Persona> l, OrdenPersonal o) {
    // Los que no estorban lo dicen y siguen.
    final libres = [for (final x in l) if ((x.estado == EstadoPersonal.trabajando || x.estado == EstadoPersonal.pideSalir) && !dentro(x)) x];
    if (libres.isNotEmpty) _dice(libres, 'Torre, ${_y(libres.map((x) => x.nombre))}, ${libres.length > 1 ? 'estamos' : 'estoy'} fuera del área de seguridad.');
    final van = [for (final x in l) if (!libres.contains(x)) x];
    if (van.isEmpty) return;
    final yo = _y(van.map((x) => x.nombre));

    // Todavía no habían entrado: se quedan donde están.
    if (van.every((x) => !dentro(x))) {
      for (final x in van) {
        x
          ..detenido = true
          ..tReclamo = double.infinity;
      }
      _dice(van, 'Recibido, ${van.length > 1 ? 'mantenemos' : 'mantengo'} fuera de pista, $yo.');
      return;
    }
    final c = o.calle == null ? null : salidaPersonal(o.calle!);
    if (o.calle != null && c == null) {
      _dice(van, 'Negativo, Torre, esa calle no sale de la pista, confirme, $yo.');
      return;
    }
    if (c != null && _estorboEn(c.calle, van)) return;
    retiros++;
    if (o.motivo) retirosConMotivo++;
    for (final x in van) {
      x.sGuardada = terreno.s(x.pos);
      final directo = x.tipo == TipoPersonal.tractor || (c == null && x.tipo == TipoPersonal.mantenimiento);
      if (directo) {
        // Los tractores y el de mantenimiento salen derecho a la grama.
        final lado = terreno.lado(x.pos) < -5 || (terreno.lado(x.pos).abs() <= 5 && x.ladoTrabajo < 0) ? -1 : 1;
        x
          ..verdeEn = null
          ..camino = [terreno.punto(x.sGuardada, 130.0 * lado)];
      } else {
        final sal = c ?? _salidaCercana(x.sGuardada);
        x
          ..verdeEn = sal.calle
          ..camino = [for (final q in sal.via) _p(q), _p(sal.verde)];
      }
      x
        ..expedite = true
        ..detenido = false
        ..estado = EstadoPersonal.retirando;
    }
    final v = van.first.verdeEn;
    _dice(van, 'Recibido, ${van.length > 1 ? 'abandonamos' : 'abandono'} ${v != null ? 'pista vía ${_calleTxt(v)}' : (van.first.tipo == TipoPersonal.tractor ? 'el borde de pista' : 'la pista')}, $yo.');
  }

  /// La salida más cercana sin un avión delante.
  SalidaPersonal _salidaCercana(double s) {
    final l = [for (final x in salidasPersonal) if (_avionEn(x.calle) == null) x]..sort((a, b) => (a.via.first.$1 - s).abs().compareTo((b.via.first.$1 - s).abs()));
    return l.first;
  }

  /// Lo mandaron por una calle con un avión de frente.
  bool _estorboEn(String calle, List<Persona> l) {
    final a = _avionEn(calle);
    if (a == null) return false;
    final yo = _y(l.map((x) => x.nombre));
    _dice(l, 'Negativo, Torre, hay un tránsito en ${_calleTxt(calle)}, ¿por dónde abandono?, $yo.');
    _falta('mandó a $yo a salir por ${_calleTxt(calle)} con ${indicativoEscrito(a.id)} rodando o esperando ahí');
    for (final x in l) {
      if (x.estado == EstadoPersonal.pideSalir) x.tReclamo = tiempo + 60 * velocidad;
    }
    return true;
  }

  void _reingresar(List<Persona> l) {
    final yo = _y(l.map((x) => x.nombre));
    if (_entradaMala(l)) return;
    for (final x in l) {
      final s = x.sGuardada;
      final sal = x.verdeEn == null ? null : salidaPersonal(x.verdeEn!)!;
      // Si aún no había salido de la pista, sigue desde donde está.
      final regreso = sal == null || dentro(x) ? <P>[] : [for (final q in sal.via.reversed) _p(q)];
      x
        ..camino = [
          ...regreso,
          if (x.tipo == TipoPersonal.chequeo) terreno.punto(s.clamp(0, terreno.largo)) else terreno.punto(x.sTrabajo, x.ladoTrabajo),
        ]
        ..estado = EstadoPersonal.reingresando
        ..expedite = false
        ..detenido = false
        ..avisoEspera = false
        ..tReclamo = double.infinity;
    }
    _dice(l, 'Reingreso aprobado, ${l.length > 1 ? 'continuamos' : 'continúo'} con ${l.first.tipo == TipoPersonal.tractor ? 'la grama' : 'el chequeo'}, $yo.');
  }

  /// Terminó: abandona el área del todo.
  void _salir(List<Persona> l, OrdenPersonal o) {
    final yo = _y(l.map((x) => x.nombre));
    final calle = o.calle ?? l.first.salida;
    final c = salidaPersonal(calle);
    if (c == null) return _dice(l, 'Negativo, Torre, esa calle no sale de la pista, confirme, $yo.');
    if (_estorboEn(calle, l)) return;
    final v = c.via;
    final oeste = v.last.$2 > 0;
    final cruza = [for (final x in l) if (x.tipo == TipoPersonal.tractor && (x.ladoTrabajo > 0) != oeste) x];
    if (cruza.isNotEmpty && _entradaMala(cruza)) {
      for (final x in l) {
        x.tReclamo = tiempo + 60 * velocidad;
      }
      return;
    }
    for (final x in l) {
      final tractor = x.tipo == TipoPersonal.tractor;
      final base = switch (calle) {
        'C' || 'D' => [for (final n in m.grafo.ruta('${calle}_1', tractor ? 'C_L1' : 'C_P14') ?? const <String>[]) m.grafo.nodos[n]!],
        'A' => [m.grafo.nodos['A_PL']!],
        _ => <P>[],
      };
      final lado = x.ladoTrabajo.sign;
      x
        ..camino = [
          if (tractor) ...[
            // Por la grama hasta la calle, y si hace falta cruza la pista.
            terreno.punto(terreno.s(x.pos), 125 * lado),
            terreno.punto(v.first.$1 + (lado < 0 || !oeste ? 0 : -60), 125 * lado),
            if ((lado > 0) != oeste) ...[for (final q in v) _p(q)] else _p(v.last),
          ] else
            for (final q in v) _p(q),
          ...base,
        ]
        ..estado = EstadoPersonal.saliendo
        ..tReclamo = double.infinity
        ..detenido = false;
    }
    _dice(l, 'Recibido, ${l.length > 1 ? 'abandonamos' : 'abandono'} el área vía ${_calleTxt(calle)}, $yo.');
  }

  String _donde(Persona p) {
    if (!p.visible) return 'en plataforma';
    if (!dentro(p)) {
      if (p.estado == EstadoPersonal.enVerde) return p.verdeEn == null ? 'en el área verde, fuera del área de seguridad' : 'en el área verde próximo a ${_calleTxt(p.verdeEn!)}, pista libre';
      if (p.estado == EstadoPersonal.trabajando) return 'fuera del área de seguridad, ${_tramo(p)}';
      return p.estado == EstadoPersonal.saliendo ? 'abandonando el área' : 'fuera de pista';
    }
    final s = terreno.s(p.pos);
    final tramo = s < 0
        ? 'en la cabecera 18'
        : s < 752
            ? 'entre alfa y charlie'
            : s < 1401
                ? 'entre charlie y delta'
                : s < 2200
                    ? 'entre delta y foxtrot'
                    : 'entre foxtrot y la cabecera 36';
    return '${p.tipo == TipoPersonal.tractor ? 'en el borde de pista' : 'en la pista'}, $tramo';
  }

  // ------------------------------------------------------------------ tiempo

  void tick(double dt) {
    if (m.terminado) return;
    var resto = dt * velocidad;
    while (resto > 1e-9) {
      final paso = min(resto, 0.25);
      _paso(paso);
      resto -= paso;
    }
  }

  void _paso(double dt) {
    m.tick(dt);
    for (final x in List.of(_porLlamar)) {
      if (tiempo < x.$1) continue;
      _porLlamar.remove(x);
      _llamar(x.$2);
    }
    // Reclamos: los que están en lo mismo llaman juntos.
    for (final p in gente) {
      if (tiempo < p.tReclamo) continue;
      _llamar([for (final q in gente) if (q.tipo == p.tipo && (q == p || p.tipo == TipoPersonal.tractor) && q.estado == p.estado) q]);
    }
    for (final p in gente) {
      _mover(p, dt);
    }
    _terminaron();
    _aviones();
    _marcador(dt);
  }

  /// Quien va a entrar a la pista mira primero: si hay un avión encima,
  /// espera fuera aunque lo hayan aprobado.
  bool _esperaAfuera(Persona p) {
    if (dentro(p) || p.camino.isEmpty) return false;
    final a = p.camino.first;
    final d = p.pos.dist(a);
    final cerca = d < 20 ? a : p.pos + (a - p.pos) * (20 / d);
    if (!terreno.enFranja(cerca)) return false;
    if (_avionEnPista(cerca: 2 * nm) == null) {
      if (p.avisoEspera) p.avisoEspera = false;
      return false;
    }
    if (!p.avisoEspera) {
      p.avisoEspera = true;
      _dice([p], 'Torre, ${p.nombre}, mantengo fuera de pista, tránsito a la vista.');
    }
    return true;
  }

  double _velocidad(Persona p) {
    final pista = terreno.lado(p.pos).abs() < 60;
    if (p.tipo == TipoPersonal.tractor) return 9;
    if (!pista) return p.expedite ? 14 : 11;
    return p.expedite ? 24 : (p.tipo == TipoPersonal.chequeo ? 20 : 14);
  }

  /// Avanza hacia [meta]; true si llegó.
  bool _hacia(Persona p, P meta, double paso) {
    final d = p.pos.dist(meta);
    if (d > 0.5) p.rumbo = atan2(meta.y - p.pos.y, meta.x - p.pos.x);
    if (d <= paso) {
      p.pos = meta;
      return true;
    }
    p.pos = p.pos + (meta - p.pos) * (paso / d);
    return false;
  }

  void _mover(Persona p, double dt) {
    if (!p.visible || p.detenido) return;
    if (p.camino.isNotEmpty) {
      if (_esperaAfuera(p)) return;
      if (_hacia(p, p.camino.first, _velocidad(p) * dt)) p.camino.removeAt(0);
      if (p.camino.isEmpty) _llego(p);
      return;
    }
    if (p.estado != EstadoPersonal.trabajando) return;
    switch (p.tipo) {
      case TipoPersonal.chequeo:
        if (p.metas.isNotEmpty && _hacia(p, terreno.punto(p.metas.first), _velocidad(p) * dt)) p.metas.removeAt(0);
      case TipoPersonal.mantenimiento:
        p.resto -= dt;
      case TipoPersonal.tractor:
        p.resto -= dt;
        // De un lado a otro, cortando.
        if (_hacia(p, terreno.punto(p.sTrabajo + 70 * p._ida, p.ladoTrabajo), 2.5 * dt)) p._ida = -p._ida;
    }
  }

  void _llego(Persona p) {
    switch (p.estado) {
      case EstadoPersonal.entrando:
      case EstadoPersonal.reingresando:
        p.estado = EstadoPersonal.trabajando;
        if (p.tipo == TipoPersonal.tractor) {
          _dice([p], 'Torre, ${p.nombre}, ${p.enBorde ? 'en el borde de pista' : 'fuera del área de seguridad'}, ${_tramo(p)}.');
        } else if (p.tipo == TipoPersonal.mantenimiento) {
          _dice([p], 'Torre, mantenimiento, en ${p.luces ? 'el borde de la pista' : 'la pista'}, ${_tramo(p)}.');
        }
      case EstadoPersonal.retirando:
        p
          ..estado = p.tipo == TipoPersonal.tractor && p.resto <= 0 ? EstadoPersonal.pideSalir : EstadoPersonal.enVerde
          ..expedite = false
          ..tReclamo = tiempo + 90 * velocidad;
        _dice([p], 'Torre, ${p.nombre}, pista libre, en el área verde${p.verdeEn == null ? '' : ' próximo a ${_calleTxt(p.verdeEn!)}'}, a la escucha.');
      case EstadoPersonal.saliendo:
        p.estado = EstadoPersonal.fuera;
        _sistema('${p.nombre} ya está fuera del área de maniobras.', sonido: Sonido.completado);
      default:
        break;
    }
  }

  void _terminaron() {
    final l = [
      for (final p in gente)
        if (p.estado == EstadoPersonal.trabajando && (p.tipo == TipoPersonal.chequeo ? p.metas.isEmpty : p.resto <= 0)) p
    ];
    while (l.isNotEmpty) {
      final p = l.first;
      final juntos = [for (final q in l) if (q == p || (p.tipo == TipoPersonal.tractor && q.tipo == p.tipo)) q];
      l.removeWhere(juntos.contains);
      for (final x in juntos) {
        x.estado = EstadoPersonal.pideSalir;
      }
      _llamar(juntos);
    }
  }

  // ----------------------------------------------------------------- aviones

  List<Aerolinea> get _aerolineas => [for (final a in aerolineas) if (!a.carga && !a.pesada && (_mixto || !a.ingles)) a];

  void _aviones() {
    // El que ya se fue o ya se estacionó no hace falta.
    for (final a in m.aviones) {
      if (a.fase == Fase.enVuelo) {
        if (_enVuelo.add(a.id)) a.transferido = true; // aquí no se practica la transferencia
        if (a.tFase > 60) a.fuera = true;
      }
      if (a.fase == Fase.estacionado && a.tFase > 30) a.fuera = true;
      // Libró la pista y nadie le dice a qué gate: al rato rueda a uno.
      if (a.fase == Fase.pistaLibre && a.tFase > esperaGate * velocidad && !_esperanFuera.contains(a.id)) m.rodarSola(a);
      // Tocó o corre por la pista con gente dentro.
      final corre = (a.fase == Fase.enPista && a.vel > 30) || a.fase == Fase.despegando;
      if (corre && gente.any(dentro) && _incursiones.add(a.id)) {
        _falta('${indicativoEscrito(a.id)} usó la pista con ${_y(gente.where(dentro).map((p) => p.nombre))} dentro');
      }
    }
    // Solo corre el reloj del próximo avión mientras alguien trabaja.
    if (_oleada == 0 && !gente.any((p) => p.estado == EstadoPersonal.trabajando || p.estado == EstadoPersonal.entrando)) _tAvion += 0.25;
    if (sinTrafico || personalTerminado || tiempo < _tAvion) return;
    final vivos = m.aviones.where((a) => !a.fuera && _pendientes.contains(a.fase)).toList();
    // Vienen por oleadas y entre una y otra queda un rato para trabajar: si
    // no, el personal nunca terminaría.
    final (porOleada, pausa, total) = switch (nivel) {
      NivelPersonal.facil => (1, 130, 3),
      NivelPersonal.medio => (2, 120, 5),
      NivelPersonal.dificil => (3, 100, 8),
    };
    if (_puestos >= total) return; // y con un tope, para que todos terminen
    if (_oleada == 0 && vivos.isNotEmpty) {
      _tAvion = tiempo + pausa + _rnd.nextInt(50);
      return;
    }
    if (_oleada == 0) _oleada = porOleada;
    final finales = vivos.where((a) => a.fase == Fase.enFinal || a.fase == Fase.frustrada).toList();
    final salidas = vivos.where((a) => a.fase == Fase.rodandoSalida || a.fase == Fase.puntoEspera).length;
    final cabeLlegada = finales.every((a) => a.fase == Fase.enFinal && a.distFinal < 4 * nm);
    var llegada = _ultimoFueLlegada == null ? _rnd.nextBool() : (_rnd.nextDouble() < 0.8 ? !_ultimoFueLlegada! : _ultimoFueLlegada!);
    if (llegada && !cabeLlegada) llegada = false;
    if (!llegada && salidas >= 2) {
      _tAvion = tiempo + 15;
      return;
    }
    if (_ponerAvion(llegada)) {
      _ultimoFueLlegada = llegada;
      _oleada--;
      _puestos++;
    }
    _tAvion = tiempo + 15 + _rnd.nextInt(30);
  }

  /// Las llegadas van a posiciones que no se cruzan con las salidas.
  bool _ponerAvion(bool llegada) {
    final al = _aerolineas[_rnd.nextInt(_aerolineas.length)];
    final p18 = pista == '18';
    final puestos = List.of(llegada == p18 ? const ['L1', 'L2', 'L3', 'L4'] : (p18 ? const ['P13', 'P14', 'P15', 'P16', 'P17'] : const ['P16', 'P17', 'P18']))..shuffle(_rnd);
    for (final p in puestos) {
      if (m.aviones.any((a) => !a.fuera && a.puesto == p)) continue;
      if (llegada) {
        final a = m.crearLlegada(aerolinea: al, puesto: p, distancia: (12 + _rnd.nextInt(3)) * nm);
        if (a == null) return false;
        // Abandona solo y espera un momento a que la torre le diga el gate.
        if (p18) a.giroVia = 'D';
        return true;
      }
      if (m.aviones.any((a) => !a.fuera && a.pos.dist(m.grafo.nodos['C_$p']!) < 120)) continue;
      return m.ponerRodando(aerolinea: al, puesto: p) != null;
    }
    return false;
  }

  /// Para pruebas y para la foto de portada.
  bool ponerAvion({required bool llegada}) => _ponerAvion(llegada);

  void _marcador(double dt) {
    if (marcada == ocupada) {
      _tDesajuste = 0;
      _desajusteAnotado = false;
      return;
    }
    _tDesajuste += dt / velocidad;
    if (_desajusteAnotado || _tDesajuste < (marcada ? margenDesmarcar : margenMarcar)) return;
    _desajusteAnotado = true;
    _falta(marcada ? 'la pista ya está libre y sigue marcada como ocupada' : 'hay personal en la pista y no puso el marcador de pista ocupada', grave: false);
  }

  void marcar(bool v) {
    marcada = v;
    _tDesajuste = 0;
    _desajusteAnotado = false;
  }

  /// ¿Se entiende tal como se oyó? Si no, vale la pena preguntarle a Haiku.
  bool entiende(String texto) {
    final o = interpretarPersonal(texto);
    return o == null ? m.entiende(texto) : o.accion != null;
  }
}
