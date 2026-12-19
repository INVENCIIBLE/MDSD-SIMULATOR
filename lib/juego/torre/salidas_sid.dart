// Salidas normalizadas (SID) RNAV (GNSS) de MDSD: serie 5L de la pista 36 y
// serie 5J de la pista 18, y los datos que van impresos en las tirillas de
// llegada y de salida.
//
// Fuentes: AIP República Dominicana, AMDT AIRAC 9-26 (efectiva 29 OCT 26),
//   MDSD AD 2-27-4 a 2-27-7, «SID RNAV (GNSS) RWY 35 / RWY 36», y
//   MDSD AD 2-27-1 a 2-27-3, «SID RNAV (GNSS) RWY 17 / RWY 18».
// Las coordenadas de los puntos son las de las tablas de cada carta. Se pasan
// a metros (x al este, y al norte) tomando como referencia el umbral de la
// pista (RW36 = nodo T36, RW18 = nodo T18 del simulador).
//
// La serie 5L se agregó el 2026-12-17 y la 5J el 2026-12-19, las dos a pedido
// de wellington; cada pista usa la suya.

import 'dart:math';

import 'motor_torre.dart';

double _g(int g, int m, double s) => g + m / 60 + s / 3600;

/// Coordenadas de los puntos de la carta (latitud N, longitud W).
final Map<String, List<double>> coordenadasSid = {
  'RW36': [_g(18, 24, 57.20), _g(69, 39, 57.03)],
  'KNAPS': [_g(18, 36, 6.66), _g(69, 43, 56.04)],
  'COSCO': [_g(18, 31, 22.47), _g(69, 42, 11.49)],
  'SD216': [_g(18, 35, 34.53), _g(69, 59, 27.02)],
  'IPSIX': [_g(18, 43, 44.74), _g(70, 5, 34.23)],
  'OVUNA': [_g(18, 35, 12.27), _g(70, 9, 58.27)],
  'SD217': [_g(18, 22, 23.69), _g(70, 7, 21.22)],
  'SD218': [_g(18, 10, 34.18), _g(70, 4, 56.59)],
  'SERTI': [_g(17, 56, 46.36), _g(70, 2, 8.26)],
  'BACES': [_g(19, 1, 37.23), _g(69, 53, 28.16)],
  'SD214': [_g(18, 33, 9.50), _g(69, 25, 27.36)],
  'NUBIX': [_g(18, 33, 58.75), _g(69, 21, 26.32)],
  'SD215': [_g(18, 20, 5.16), _g(69, 16, 33.67)],
  'TIBEK': [_g(18, 16, 2.19), _g(69, 13, 27.35)],
  // Serie 5J, pista 18 (AD 2-27-3).
  'RW18': [_g(18, 26, 29.03), _g(69, 40, 30.76)],
  'REXOL': [_g(18, 22, 4.78), _g(69, 38, 46.60)],
  'SD201': [_g(18, 20, 22.94), _g(69, 57, 37.05)],
  'BRURY': [_g(18, 25, 46.10), _g(70, 3, 10.09)],
  'SD202': [_g(18, 31, 27.64), _g(69, 25, 6.87)],
  'SD203': [_g(18, 58, 13.66), _g(69, 31, 34.67)],
  'SD204': [_g(18, 20, 58.35), _g(69, 26, 12.80)],
  'SD205': [_g(18, 20, 30.46), _g(69, 20, 58.76)],
};

/// Un punto de la SID con su restricción de altitud (pies; 0 = ninguna).
class PuntoSid {
  final String nombre;
  final int maxima; // «A o inferior» (-5000 en la carta)
  final int minima; // «A o superior» (+9000)
  final bool sobrevuelo; // fly-over (COSCO)
  final String rotulo; // derrota y distancia del tramo que llega a este punto
  const PuntoSid(this.nombre, this.rotulo, {this.maxima = 0, this.minima = 0, this.sobrevuelo = false});
}

/// Giro de una salida vista desde la torre: hacia dónde vira al dejar el
/// primer tramo recto (columna «Turn direction» de la carta), o rumbo de
/// pista. También es la respuesta del estudiante en los ejercicios.
enum GiroSalida { izquierda, derecha, rumboPista }

extension GiroSalidaTexto on GiroSalida {
  String get nombre => switch (this) {
        GiroSalida.izquierda => 'Izquierda',
        GiroSalida.derecha => 'Derecha',
        GiroSalida.rumboPista => 'Rumbo de pista',
      };
}

/// Una SID: nombre (NUBIX5L), sus puntos desde la pista, la pista de la que
/// sale y su primer viraje.
class Sid {
  final String nombre;
  final List<PuntoSid> puntos;
  final String pista;
  final GiroSalida giro;
  const Sid(this.nombre, this.puntos, {this.pista = '36', required this.giro});
  String get fin => puntos.last.nombre;

  /// Nombre como se lee en la carta: «NUBIX 5J».
  String get escrito => nombre.replaceFirstMapped(RegExp(r'(\d\w)$'), (m) => ' ${m[1]}');

  /// Recorrido de la carta (para los menús).
  String get recorrido => puntos.map((p) => p.sobrevuelo ? '${p.nombre} (sobrevuelo)' : p.nombre).join(' – ');
}

const _knaps = PuntoSid('KNAPS', '353° 11.7', maxima: 5000);
const _sd216 = PuntoSid('SD216', '280° 14.8', maxima: 7000);
const _cosco = PuntoSid('COSCO', '354° 6.7', maxima: 6000, sobrevuelo: true);
const _sd214 = PuntoSid('SD214', '096° 16.0', maxima: 6000);

/// Las seis SID de la serie 5L desde la pista 36, como en la tabla AD 2-27-5/6.
/// Primer viraje: las cuatro que pasan por KNAPS viran a la izquierda; las
/// dos de COSCO, a la derecha.
const List<Sid> sids36 = [
  Sid('IPSIX5L', [_knaps, _sd216, PuntoSid('IPSIX', '337° 10.0', minima: 9000)], giro: GiroSalida.izquierda),
  Sid('OVUNA5L', [_knaps, _sd216, PuntoSid('OVUNA', '280° 10.0', minima: 9000)], giro: GiroSalida.izquierda),
  Sid('SERTI5L', giro: GiroSalida.izquierda, [
    _knaps,
    _sd216,
    PuntoSid('OVUNA', '280° 10.0', minima: 9000),
    PuntoSid('SD217', '181° 13.0', minima: 12000),
    PuntoSid('SD218', '181° 12.0', minima: 15000),
    PuntoSid('SERTI', '181° 14.0'),
  ]),
  Sid('BACES5L', [_knaps, PuntoSid('BACES', '352° 27.0')], giro: GiroSalida.izquierda),
  Sid('NUBIX5L', [_cosco, _sd214, PuntoSid('NUBIX', '090° 3.9')], giro: GiroSalida.derecha),
  Sid('TIBEK5L', [_cosco, _sd214, PuntoSid('SD215', '159° 15.5', maxima: 6000), PuntoSid('TIBEK', '156° 5.0')],
      giro: GiroSalida.derecha),
];

const _rexol = PuntoSid('REXOL', '171° 4.7', maxima: 6000, sobrevuelo: true);
const _sd202 = PuntoSid('SD202', '066° 16.0', maxima: 6000);

/// Las cinco SID de la serie 5J desde la pista 18, como en la tabla AD 2-27-2.
/// Todas siguen recto hasta REXOL (sobrevuelo); NUBIX y TIBEK viran a la
/// izquierda; SERTI y BRURY, a la derecha. La BACES 5J, para la torre, sale
/// con rumbo de pista (wellington, 2026-12-19), aunque después de REXOL la
/// carta la lleve a la izquierda.
const List<Sid> sids18 = [
  Sid('BACES5J', pista: '18', giro: GiroSalida.rumboPista, [
    _rexol,
    _sd202,
    PuntoSid('NUBIX', '066° 4.3', minima: 7000),
    PuntoSid('SD203', '350° 26.0', minima: 17000),
    PuntoSid('BACES', '291° 21.0'),
  ]),
  Sid('BRURY5J', pista: '18', giro: GiroSalida.derecha, [
    _rexol,
    PuntoSid('SD201', '277° 18.0', maxima: 6000),
    PuntoSid('BRURY', '328° 7.5'),
  ]),
  Sid('NUBIX5J', pista: '18', giro: GiroSalida.izquierda, [_rexol, _sd202, PuntoSid('NUBIX', '066° 4.3')]),
  Sid('TIBEK5J', pista: '18', giro: GiroSalida.izquierda, [
    _rexol,
    PuntoSid('SD204', '107° 12.0', maxima: 6000),
    PuntoSid('SD205', '107° 5.0'),
    PuntoSid('SD215', '108° 4.2'),
    PuntoSid('TIBEK', '156° 5.0'),
  ]),
  Sid('SERTI5J', pista: '18', giro: GiroSalida.derecha, [_rexol, PuntoSid('SERTI', '234° 33.6')]),
];

/// SID de una pista (vacío si no tiene).
List<Sid> sidsDe(String pista) => switch (pista) {
      '36' => sids36,
      '18' => sids18,
      _ => const [],
    };

/// Todas las SID de MDSD (las de la 18 y las de la 36).
const List<Sid> todasLasSid = [...sids18, ...sids36];

Sid? sidPorNombre(String n) => todasLasSid.where((s) => s.nombre == n).firstOrNull;

// ---------------------------------------------------------------------------
// Rutas por destino (supuestos nuestros, a partir del recuadro de referencia
// de la torre y de las tirillas reales que mandó wellington).
// ---------------------------------------------------------------------------

/// Punto de salida (columna del fijo en la tirilla) y SID de la 36 según destino.
/// - CHUMA (NUBIX 5L): costa este de EE. UU. y Europa (DAL1863 KJFK, IBE/AEA LEMD).
/// - MALVN (IPSIX 5L): Florida y Jamaica (JBU106 KMCO, AJT8234 KMIA).
/// - LERED (BACES 5L): resto de EE. UU. hacia el norte.
/// - ETBOD (OVUNA 5L): Centroamérica y México.
/// - VESKA (SERTI 5L): Sudamérica, Panamá y Curazao/Aruba.
/// - POKAK (TIBEK 5L): Puerto Rico y el este del Caribe.
const Map<String, (String, String)> _salidaPorDestino = {
  'KJFK': ('CHUMA', 'NUBIX5L'), 'KEWR': ('CHUMA', 'NUBIX5L'), 'KBOS': ('CHUMA', 'NUBIX5L'), 'KPHL': ('CHUMA', 'NUBIX5L'),
  'LEMD': ('CHUMA', 'NUBIX5L'),
  'KMIA': ('MALVN', 'IPSIX5L'), 'KFLL': ('MALVN', 'IPSIX5L'), 'KMCO': ('MALVN', 'IPSIX5L'), 'MKJP': ('MALVN', 'IPSIX5L'),
  'KATL': ('LERED', 'BACES5L'), 'KCLT': ('LERED', 'BACES5L'), 'KIAD': ('LERED', 'BACES5L'), 'KSDF': ('LERED', 'BACES5L'),
  'KMEM': ('LERED', 'BACES5L'),
  'MMMX': ('ETBOD', 'OVUNA5L'), 'MGGT': ('ETBOD', 'OVUNA5L'), 'MROC': ('ETBOD', 'OVUNA5L'),
  'MPTO': ('VESKA', 'SERTI5L'), 'SKBO': ('VESKA', 'SERTI5L'), 'SKRG': ('VESKA', 'SERTI5L'), 'SPJC': ('VESKA', 'SERTI5L'),
  'SEQM': ('VESKA', 'SERTI5L'), 'TNCC': ('VESKA', 'SERTI5L'), 'TNCA': ('VESKA', 'SERTI5L'),
  'TJSJ': ('POKAK', 'TIBEK5L'), 'TNCM': ('POKAK', 'TIBEK5L'),
};

/// Resto de la ruta después del punto de salida (texto de la tirilla).
const Map<String, String> _restoRuta = {
  'KJFK': 'DCT 2000N06728W DCT', 'KEWR': 'DCT 2000N06728W DCT', 'KBOS': 'DCT 2000N06728W DCT', 'KPHL': 'DCT 2000N06728W DCT',
  'LEMD': 'DCT OPAUL DCT KAVAX', 'KMIA': 'DCT BOOZY DCT MADIZ', 'KFLL': 'DCT BOOZY DCT', 'KMCO': 'DCT RUMFO Y4',
  'MKJP': 'DCT', 'TJSJ': 'DCT', 'TNCM': 'DCT',
};

/// Punto de entrada de las llegadas según origen (tirillas reales: MPTO por
/// PALAS, MROC por ETBOD, KJFK por BETIR; el resto es supuesto nuestro).
const Map<String, String> _entradaPorOrigen = {
  'MPTO': 'PALAS', 'SKBO': 'PALAS', 'SKRG': 'PALAS', 'SPJC': 'PALAS', 'SEQM': 'PALAS', 'TNCC': 'PALAS', 'TNCA': 'PALAS',
  'MROC': 'ETBOD', 'MGGT': 'ETBOD', 'MMMX': 'ETBOD', 'MKJP': 'ETBOD',
  'TJSJ': 'NUBIX', 'TNCM': 'NUBIX',
};

/// Punto de salida (fijo) de un destino.
String fijoSalida(String destino) => _salidaPorDestino[destino]?.$1 ?? 'CHUMA';

/// SID de la pista 18 que corresponde a cada SID de la 36. La 18 no tiene
/// IPSIX ni OVUNA: los que van al oeste (Florida, Jamaica, Centroamérica)
/// salen por BRURY 5J (supuesto nuestro).
const Map<String, String> _sid18Por36 = {
  'IPSIX5L': 'BRURY5J',
  'OVUNA5L': 'BRURY5J',
  'SERTI5L': 'SERTI5J',
  'BACES5L': 'BACES5J',
  'NUBIX5L': 'NUBIX5J',
  'TIBEK5L': 'TIBEK5J',
};

/// SID para ese destino desde la pista [pista] (36 por defecto). Vacío si la
/// pista no tiene SID.
String sidPara(String destino, {String pista = '36'}) {
  final s36 = _salidaPorDestino[destino]?.$2 ?? 'NUBIX5L';
  return switch (pista) {
    '36' => s36,
    '18' => _sid18Por36[s36]!,
    _ => '',
  };
}

/// Punto de entrada de una llegada desde ese origen.
String fijoEntrada(String origen) => _entradaPorOrigen[origen] ?? 'BETIR';

// ---------------------------------------------------------------------------
// Datos de la tirilla
// ---------------------------------------------------------------------------

/// Velocidad verdadera de crucero por tipo (nudos), como en la tirilla.
const Map<String, int> _velPorTipo = {
  'A320': 456, 'A20N': 450, 'A21N': 452, 'A321': 452, 'B738': 458, 'B38M': 453, 'B739': 455,
  'E190': 447, 'E75L': 440, 'A332': 476, 'A339': 476, 'B789': 485, 'B763': 473,
};

/// Prefijo de matrícula por aerolínea.
const Map<String, String> _matriculaPorAerolinea = {
  'DWI': 'HI', 'RPB': 'HI', 'SHH': 'HI', 'CMP': 'HP', 'AVA': 'N', 'IBE': 'EC', 'AEA': 'EC',
};

/// Lo que va impreso en una tirilla, sacado de la tira del motor. Todo sale
/// del indicativo y del plan (sin azar), así el instructor y el estudiante ven
/// la misma tirilla sin mandar nada más por la clase.
class DatosTirilla {
  final String velocidad; // nudos, tres cifras
  final String fijo; // punto de entrada (llegadas) o de salida
  final String horaFijo; // estimada sobre el fijo
  final String nivel; // solicitado
  final String nivelAutorizado; // recuadro negro (llegadas)
  final String ruta; // texto de ruta (salidas)
  final String sid; // SID de la 36 o vacío
  final String matricula;
  final String transpondedor;
  final String fecha; // AAMMDD
  final String reglas; // S: vuelo regular
  final String equipo; // W: RVSM
  const DatosTirilla({
    required this.velocidad,
    required this.fijo,
    required this.horaFijo,
    required this.nivel,
    required this.nivelAutorizado,
    required this.ruta,
    required this.sid,
    required this.matricula,
    required this.transpondedor,
    required this.fecha,
    this.reglas = 'S',
    this.equipo = 'W',
  });
}

int _hash(String s) {
  var h = 2166136261;
  for (final c in s.codeUnits) {
    h = ((h ^ c) * 16777619) & 0x7fffffff;
  }
  return h;
}

String _hhmmMas(String hhmm, int minutos) {
  if (hhmm.length != 4) return '';
  final h = int.tryParse(hhmm.substring(0, 2)), m = int.tryParse(hhmm.substring(2));
  if (h == null || m == null) return '';
  final t = (((h * 60 + m + minutos) % 1440) + 1440) % 1440;
  return '${(t ~/ 60).toString().padLeft(2, '0')}${(t % 60).toString().padLeft(2, '0')}';
}

/// Fecha UTC del día en formato de la tirilla (AAMMDD).
String fechaTirilla([DateTime? d]) {
  final f = (d ?? DateTime.now()).toUtc();
  String dos(int n) => n.toString().padLeft(2, '0');
  return '${dos(f.year % 100)}${dos(f.month)}${dos(f.day)}';
}

DatosTirilla datosTirilla(Tira t, {required String pista, String? fecha}) {
  final h = _hash(t.id);
  final codigo = t.id.length >= 3 ? t.id.substring(0, 3) : t.id;
  final pre = _matriculaPorAerolinea[codigo] ?? 'N';
  final String matricula;
  if (pre == 'N') {
    matricula = 'N${100 + h % 899}${String.fromCharCodes([65 + (h >> 10) % 26, 65 + (h >> 15) % 26])}';
  } else if (pre == 'EC') {
    matricula = 'EC${String.fromCharCodes([65 + h % 26, 65 + (h >> 5) % 26, 65 + (h >> 10) % 26])}';
  } else {
    matricula = '$pre${1000 + h % 8999}';
  }
  // Código del transpondedor: cuatro cifras octales.
  final sq = [for (var i = 0; i < 4; i++) (h >> (3 * i + 2)) % 8];
  if (sq[0] == 0 && sq[1] == 0) sq[1] = 1 + h % 7; // nunca 00xx
  final transpondedor = sq.join();
  final vel = (_velPorTipo[t.tipo] ?? (t.pesada ? 473 : 455)).toString();
  final otro = t.esLlegada ? t.origen : t.destino;
  final largo = const {'LEMD', 'SPJC', 'SEQM', 'MMMX'}.contains(otro);
  final corto = const {'TJSJ', 'TNCM', 'TNCC', 'TNCA', 'MKJP'}.contains(otro);
  final nivel = largo ? (t.pesada ? '370' : '360') : (corto ? '250' : ['330', '350', '370'][h % 3]);
  if (t.esLlegada) {
    final fijo = fijoEntrada(t.origen);
    final antes = corto ? 12 : 20 + h % 8; // minutos del fijo al aterrizaje
    // El autorizado casi siempre es el pedido; a veces otro (como DWI4461 370/390).
    final aut = h % 5 == 0 ? (int.parse(nivel) + 20).toString() : nivel;
    return DatosTirilla(
      velocidad: vel,
      fijo: fijo,
      horaFijo: _hhmmMas(t.hora, -antes),
      nivel: nivel,
      nivelAutorizado: aut,
      ruta: '',
      sid: '',
      matricula: matricula,
      transpondedor: transpondedor,
      fecha: fecha ?? fechaTirilla(),
    );
  }
  final fijo = fijoSalida(t.destino);
  final sid = sidPara(t.destino, pista: pista);
  final resto = _restoRuta[t.destino] ?? 'DCT';
  final String ruta;
  if (sid.isEmpty) {
    ruta = 'DCT $fijo $resto';
  } else {
    final fin = sidPorNombre(sid)!.fin;
    ruta = fin == fijo ? '$sid $fin $resto' : '$sid $fin DCT $fijo $resto';
  }
  return DatosTirilla(
    velocidad: vel,
    fijo: fijo,
    horaFijo: _hhmmMas(t.hora, 12 + h % 6),
    nivel: nivel,
    nivelAutorizado: '',
    ruta: ruta,
    sid: sid,
    matricula: matricula,
    transpondedor: transpondedor,
    fecha: fecha ?? fechaTirilla(),
  );
}

// ---------------------------------------------------------------------------
// Geometría de las SID en el mapa y vuelo por ellas
// ---------------------------------------------------------------------------

class SalidasSid {
  /// Pista de estas salidas ('36' o '18').
  final String pista;

  /// Umbral de la pista en el simulador (T36 para la 36, T18 para la 18).
  final P umbral;

  /// Final de la pista (el umbral opuesto). Las SID empiezan aquí: el que
  /// despega sigue recto por la pista hasta pasarlo y luego vira.
  final P finPista;
  late final Map<String, P> puntos;

  /// Las SID de esta pista.
  List<Sid> get lista => sidsDe(pista);

  /// SID que se dibujan en el mapa (todas encendidas al empezar).
  late final Set<String> visibles = {for (final s in lista) s.nombre};

  SalidasSid(this.umbral, this.finPista, {this.pista = '36'}) {
    final ref = coordenadasSid['RW$pista']!;
    final cosLat = cos(ref[0] * pi / 180);
    puntos = {
      for (final e in coordenadasSid.entries)
        e.key: umbral + P(-(e.value[1] - ref[1]) * 60 * 1852 * cosLat, (e.value[0] - ref[0]) * 60 * 1852),
      'FIN': finPista,
    };
  }

  bool get todas => visibles.length == lista.length;
  bool get ninguna => visibles.isEmpty;
  void cambiar(String sid, bool on) => on ? visibles.add(sid) : visibles.remove(sid);
  void cambiarTodas(bool on) {
    visibles.clear();
    if (on) visibles.addAll(lista.map((s) => s.nombre));
  }

  /// Máscara de las SID encendidas (para la clase), en el orden de [lista].
  int get mascara {
    var m = 0;
    for (var i = 0; i < lista.length; i++) {
      if (visibles.contains(lista[i].nombre)) m |= 1 << i;
    }
    return m;
  }

  set mascara(int m) {
    visibles.clear();
    for (var i = 0; i < lista.length; i++) {
      if (m & (1 << i) != 0) visibles.add(lista[i].nombre);
    }
  }

  /// Puntos (en metros) de una SID, desde el final de la pista.
  List<P> traza(Sid s) => [finPista, for (final p in s.puntos) puntos[p.nombre]!];

  final Map<String, List<P>> _vuelo = {};

  /// Lo que vuela un avión por la SID, con los virajes en arco (guardado).
  List<P> vuelo(Sid s) => _vuelo[s.nombre] ??= trayectoriaSid(s, this);
}

/// Velocidad de crucero de la salida por la SID (m/s, unos 250 kt).
const double velSid = 128;

/// Régimen de viraje (rad/s): viraje estándar de 3°/s.
const double virajeSid = 3 * pi / 180;

/// Estado de vuelo por una SID (lo que [volarSid] mueve).
class EstadoSid {
  P pos;
  double rumbo; // radianes, x al este, y al norte
  double vel; // m/s
  double altitud; // pies
  int iSid = 0;
  bool enRecta = true;
  EstadoSid(this.pos, this.rumbo, {this.vel = 80, this.altitud = 0});
}

/// Un paso de vuelo por la SID. Devuelve true cuando pasó el último punto.
bool pasoSid(EstadoSid a, Sid s, SalidasSid g, double dt) {
  if (a.iSid >= s.puntos.length) return true;
  a.vel = min(velSid, a.vel + 1.5 * dt);
  if (a.enRecta) {
    // Recto por el rumbo de la pista hasta pasar su final; ahí empieza la SID.
    a.pos = a.pos + P(cos(a.rumbo), sin(a.rumbo)) * (a.vel * dt);
    a.altitud = a.altitud + 35 * dt;
    final falta = g.finPista - a.pos;
    if (falta.x * cos(a.rumbo) + falta.y * sin(a.rumbo) <= 0) a.enRecta = false;
    return false;
  }
  final wp = s.puntos[a.iSid];
  final destino = g.puntos[wp.nombre]!;
  final v = destino - a.pos;
  final d = v.largo;
  // Rumbo deseado hacia el punto; gira como mucho 3°/s (así los virajes
  // salen en arco, como en la carta).
  final deseado = atan2(v.y, v.x);
  var dif = (deseado - a.rumbo) % (2 * pi);
  if (dif > pi) dif -= 2 * pi;
  final paso = virajeSid * dt;
  a.rumbo += dif.clamp(-paso, paso);
  a.pos = a.pos + P(cos(a.rumbo), sin(a.rumbo)) * (a.vel * dt);
  // Altitud: sube hasta la restricción «a o inferior» que quede por delante.
  var techo = 17000;
  for (final p in s.puntos.skip(a.iSid)) {
    if (p.maxima > 0) {
      techo = min(techo, p.maxima);
      break;
    }
  }
  a.altitud = min(techo.toDouble(), a.altitud + 35 * dt);
  // Paso por el punto: fly-by anticipa el viraje al siguiente; fly-over lo
  // sobrevuela y luego vira en arco.
  var anticipo = 250.0;
  if (!wp.sobrevuelo && a.iSid + 1 < s.puntos.length) {
    final sig = g.puntos[s.puntos[a.iSid + 1].nombre]! - destino;
    var giro = (atan2(sig.y, sig.x) - atan2(v.y, v.x)).abs() % (2 * pi);
    if (giro > pi) giro = 2 * pi - giro;
    final radio = a.vel / virajeSid;
    anticipo = max(anticipo, min(radio * tan(min(giro, 2.6) / 2), 6000));
  }
  final atras = cos(dif) < 0 && d < 3000; // ya lo pasó
  if (d < anticipo || atras) a.iSid++;
  return a.iSid >= s.puntos.length;
}

/// Mueve un avión que va por su SID. Devuelve true cuando pasó el último punto.
bool volarSid(Avion a, Sid s, SalidasSid g, double dt) {
  final e = EstadoSid(a.pos, a.rumbo, vel: a.vel, altitud: a.altitud)
    ..iSid = a.iSid
    ..enRecta = a.sidEnRecta;
  final fin = pasoSid(e, s, g, dt);
  a
    ..pos = e.pos
    ..rumbo = e.rumbo
    ..vel = e.vel
    ..altitud = e.altitud
    ..iSid = e.iSid
    ..sidEnRecta = e.enRecta;
  return fin;
}

/// Trayectoria que vuela un avión por la SID completa, desde el umbral (con
/// los arcos de los virajes), cada [cada] metros aprox. Para dibujarla.
List<P> trayectoriaSid(Sid s, SalidasSid g, {double cada = 150}) {
  final e = EstadoSid(g.umbral, atan2((g.finPista - g.umbral).y, (g.finPista - g.umbral).x), vel: velSid);
  final out = [e.pos];
  var recorrido = 0.0;
  for (var i = 0; i < 20000; i++) {
    final antes = e.pos;
    final fin = pasoSid(e, s, g, 1);
    recorrido += e.pos.dist(antes);
    if (recorrido >= cada) {
      out.add(e.pos);
      recorrido = 0;
    }
    if (fin) break;
  }
  // Termina justo sobre el último punto de la carta.
  final ult = g.puntos[s.fin]!;
  if (out.last.dist(ult) > 1) out.add(ult);
  return out;
}

/// Indicativo como se escribe en la tirilla: compañía y número separados
/// (FDX1387 → FDX 1387).
String indicativoSeparado(String id) {
  final p = RegExp(r'^([A-Z]{3})(\d.*)$').firstMatch(id);
  return p == null ? id : '${p.group(1)} ${p.group(2)}';
}
