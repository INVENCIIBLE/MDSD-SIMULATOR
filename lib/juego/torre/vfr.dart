// Tránsitos VFR que cruzan el aeropuerto de este a oeste o de oeste a este
// (pedido de wellington, 2026-12-14). Aparecen a unas 12-13 NM, llaman a la
// torre a 10 NM, notifican a 3 millas de la estación, cruzan vertical de la
// cabecera 18 o de la torre de control y notifican 10 millas al otro lado.
// Si la torre no les dice cómo cruzar, al llegar a 3 millas cruzan solos por
// la cabecera o la torre, al azar; si la torre nunca les contesta, cruzan
// callados (pedido de wellington, 2026-12-18: ya no orbitan ni insisten).
// Hablan al azar en inglés o en español. Con un avión a 6 NM o menos en
// final, la torre les da el tránsito y cruzan detrás.

part of 'motor_torre.dart';

/// Distancias de los tránsitos VFR (desde la estación, el ARP).
const double distAparicionVfr = 12.5 * nm;
const double distLlamadaVfr = 10 * nm;
const double distReporteVfr = 3 * nm;
/// Con un avión a esta distancia o menos en final, hay que darle el tránsito
/// al VFR y que cruce detrás. A más de 7 NM se le autoriza sin problema.
const double distTransitoVfr = 6 * nm;

/// Torre de control de MDSD (posición aproximada, entre la terminal y la pista).
const P posTorreControl = P(-560, -250);

/// Camino de un cruce, de 10 NM a 10 NM (con el desvío a la cabecera o la torre).
const double caminoCruceVfr = 20.5 * nm;

/// Altitudes permitidas a los VFR (pies).
const int altMinVfr = 800, altMaxVfr = 1500;

class TipoVfr {
  final String codigo; // C172, R44…
  final String hablado; // «Charlie 172», «Robinson 44»
  final bool helicoptero;
  final double nudos;
  const TipoVfr(this.codigo, this.hablado, this.helicoptero, this.nudos);
}

/// Aeronaves ligeras y helicópteros (dictados por wellington). «Charlie Hotel
/// 2 Tango» se tomó como Cessna 182T (Charlie 182 Tango).
const List<TipoVfr> tiposVfr = [
  TipoVfr('C172', 'Charlie 172', false, 105),
  TipoVfr('PA32', 'Papa Alfa 32', false, 130),
  TipoVfr('C182', 'Charlie 182 Tango', false, 120),
  TipoVfr('C208', 'Charlie 208', false, 150),
  TipoVfr('R66', 'Robinson 66', true, 110),
  TipoVfr('R44', 'Robinson 44', true, 100),
  TipoVfr('B407', 'Bravo 407', true, 120),
];

/// Los del ejercicio «Planes de vuelo visuales» que no salen en el turno libre.
const List<TipoVfr> tiposVfrPlanes = [
  TipoVfr('CH2T', 'Charlie Hotel 2 Tango', false, 95),
  TipoVfr('SR22', 'Sierra Romeo 22', false, 150),
];

TipoVfr? tipoVfrPorCodigo(String c) {
  for (final t in [...tiposVfr, ...tiposVfrPlanes]) {
    if (t.codigo == c) return t;
  }
  return null;
}

/// Indicativos de los tránsitos: matrícula, como se dice y como se lee en
/// español (cifra por cifra).
const List<(String, String, String)> indicativosVfr = [
  ('N130CR', 'November 130 Charlie Romeo', 'November uno tres cero Charlie Romeo'),
  ('N512VB', 'November 512 Victor Bravo', 'November cinco uno dos Victor Bravo'),
  ('HI1099', 'Hotel India 1099', 'Hotel India uno cero nueve nueve'),
  ('HI565', 'Hotel India 565', 'Hotel India cinco seis cinco'),
  ('HI303', 'Hotel India 303', 'Hotel India tres cero tres'),
  ('N407PV', 'November 407 Papa Victor', 'November cuatro cero siete Papa Victor'),
];

/// Matrículas del ejercicio «Planes de vuelo visuales» (dictadas por
/// wellington). No salen al azar en el turno libre: solo si se piden.
const List<(String, String, String)> indicativosPlanesVfr = [
  ('N512VB', 'November 512 Victor Bravo', 'November cinco uno dos Victor Bravo'),
  ('N130CR', 'November 130 Charlie Romeo', 'November uno tres cero Charlie Romeo'),
  ('HI1097', 'Hotel India 1097', 'Hotel India uno cero nueve siete'),
  ('N7PZ', 'November 7 Papa Zulu', 'November siete Papa Zulu'),
  ('N403LV', 'November 403 Lima Victor', 'November cuatro cero tres Lima Victor'),
  ('HI595', 'Hotel India 595', 'Hotel India cinco nueve cinco'),
];

/// Información de tránsito dada a un VFR sobre otro VFR: qué partes se dijeron
/// bien («tránsito Bravo 407, 10 millas al este de la estación, manteniendo
/// 1500 pies, sentido opuesto»).
class InfoTransito {
  final bool tipo, posicion, altitud, sentido;
  const InfoTransito({required this.tipo, required this.posicion, required this.altitud, required this.sentido});
  bool get completa => tipo && posicion && altitud && sentido;
  int get buenas => [tipo, posicion, altitud, sentido].where((x) => x).length;

  /// Suma lo que cada una tiene bien.
  InfoTransito mas(InfoTransito o) =>
      InfoTransito(tipo: tipo || o.tipo, posicion: posicion || o.posicion, altitud: altitud || o.altitud, sentido: sentido || o.sentido);
}

/// Millas de más o de menos que se aceptan en la posición del tránsito.
const double toleranciaInfoVfr = 2;

enum FaseVfr {
  entrando, // todavía no ha llamado
  llamando, // llamó y espera respuesta (sin respuesta, a 3 millas cruza callado)
  autorizado, // va a notificar a 3 millas (luego cruza, autorizado o no)
  esperaTransito, // espera a que el avión en final pase la cabecera
  cruzando,
  saliendo, // va hacia las 10 millas del otro lado
  despedida, // notificó las 10 millas: se va
}

class TransitoVfr {
  final String id; // N130CR
  final String nombre; // November 130 Charlie Romeo
  final String habladoEs; // November uno tres cero Charlie Romeo
  final TipoVfr tipo;
  final bool ingles;
  final bool desdeOeste;
  final double yRuta; // por dónde viene antes de saber el cruce
  /// Velocidad de crucero (m/s): la que tarda en ir de 10 NM de un lado a
  /// 10 NM del otro el tiempo elegido antes de empezar (10 o 7 minutos).
  final double velCrucero;
  double vel = 0; // velocidad actual (m/s), para el medidor de distancias
  P pos;
  double rumbo;
  double altitud;
  int altObjetivo;
  FaseVfr fase = FaseVfr.entrando;
  double tFase = 0;
  String? cruce; // 'cabecera' o 'torre'
  bool cruceAutorizado = false; // al llegar a las 3 millas sigue y cruza
  bool detras = false; // cruza detrás del avión en final
  String? transitoId; // el avión en final que debe pasar antes
  bool vistaPendiente = false; // la torre le pidió notificar el tránsito a la vista
  bool vistaNotificada = false;
  double tVista = 0;
  bool espera = false; // espera visual ordenada por la torre
  /// Dónde hace la espera visual («3 millas al este de la estación»); null =
  /// en el sitio donde estaba.
  P? puntoEspera;
  double tLlamada = 0;
  /// La torre nunca le contestó: cruza sin volver a hablar.
  bool sinContacto = false;
  bool fuera = false;

  /// Lo que dice al llamar a 10 millas (texto y hablado), si no es la llamada
  /// de siempre: en «Planes de vuelo visuales» da su plan completo.
  (String, String)? llamada;
  /// De dónde viene y adónde va, si no es entre El Higüero y La Romana.
  String? desdeLugar, haciaLugar;
  /// La información de tránsito que la torre le dio sobre cada uno de los otros.
  final Map<TransitoVfr, InfoTransito> infoDada = Map.identity();

  /// Ejercicio guiado: lo lleva el instructor (vector y espera visual).
  bool manual = false;
  /// Punto hacia el que vuela con el vector del instructor; al pasarlo sigue
  /// con ese rumbo.
  P? vector;

  TransitoVfr({
    required this.id,
    required this.nombre,
    required this.habladoEs,
    required this.tipo,
    required this.ingles,
    required this.desdeOeste,
    required this.yRuta,
    required this.velCrucero,
    required this.pos,
    required this.rumbo,
    required this.altitud,
  }) : altObjetivo = altitud.round();

  /// -1 si viene del oeste (x negativa), +1 si viene del este.
  double get lado => desdeOeste ? -1 : 1;
  String get origen => desdeLugar ?? (desdeOeste ? 'El Higüero' : 'La Romana');
  String get destino => haciaLugar ?? (desdeOeste ? 'La Romana' : 'El Higüero');
  String get ladoEs => desdeOeste ? 'oeste' : 'este';
  String get otroLadoEs => desdeOeste ? 'este' : 'oeste';
  String get ladoEn => desdeOeste ? 'west' : 'east';
  String get otroLadoEn => desdeOeste ? 'east' : 'west';
  double get velocidad => velCrucero;
  /// Distintivo del mapa: «N130CR 010 R44».
  String get etiqueta => '$id ${(altitud / 100).round().toString().padLeft(3, '0')} ${tipo.codigo}';
}

/// Tira rosa de un tránsito VFR: sale vacía y el controlador la llena a mano.
class TiraVfr {
  final int n;
  String indicativo = '';
  String tipo = '';
  String altitud = '';
  String procedencia = '';
  String destino = '';
  String horaContacto = '';
  String horaTransferencia = '';
  TiraVfr(this.n);
}

/// Normaliza para los VFR: los tokens del intérprete y también los crudos
/// (sin tildes), para no perder palabras que el intérprete corrige.
List<String> _tokensVfr(String texto) {
  final norm = normalizar(texto).split(' ').where((p) => p.isNotEmpty).toList();
  return norm;
}

Set<String> _palabrasVfr(String texto) {
  var t = texto.toLowerCase();
  const tildes = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ñ': 'n'};
  tildes.forEach((k, v) => t = t.replaceAll(k, v));
  return {...t.split(RegExp(r'[^a-z0-9]+')).where((p) => p.isNotEmpty), ..._tokensVfr(texto)};
}

const Set<String> _vfrIngles = {
  'roger', 'report', 'expect', 'cross', 'crossing', 'overhead', 'threshold', 'tower', 'miles', 'west', 'east', 'station', 'climb', 'descend', 'feet',
  'traffic', 'sight', 'behind', 'hold', 'orbit', 'maintain', 'the', 'of', 'to', 'and', 'on', 'final', 'proceed', 'continue', 'good', 'day',
};
const Set<String> _vfrEspanol = {
  'recibido', 'notifique', 'prevea', 'cruce', 'cruzar', 'vertical', 'cabecera', 'torre', 'millas', 'oeste', 'este', 'estacion', 'ascienda', 'descienda',
  'pies', 'transito', 'vista', 'detras', 'espera', 'mantenga', 'la', 'de', 'el', 'y', 'en', 'final', 'continue', 'proceda', 'circule',
};

/// ¿En qué idioma se le habló al VFR? 'en', 'es' o null si no se sabe.
String? idiomaVfr(String texto) {
  final d = idiomaDe(texto);
  if (d != null) return d;
  final p = _palabrasVfr(texto);
  final en = p.where((w) => _vfrIngles.contains(w) && !_vfrEspanol.contains(w)).length;
  final es = p.where((w) => _vfrEspanol.contains(w) && !_vfrIngles.contains(w)).length;
  if (en == es) return null;
  return en > es ? 'en' : 'es';
}

const Map<String, String> _letrasVfr = {
  'charlie': 'C', 'charli': 'C', 'romeo': 'R', 'victor': 'V', 'bravo': 'B', 'papa': 'P', 'cr': 'CR', 'vb': 'VB', 'pv': 'PV',
  'zulu': 'Z', 'sulu': 'Z', 'lima': 'L', 'pz': 'PZ', 'lv': 'LV',
};

/// «Hotel India» (HI) o «November» (N) al empezar la frase, también como lo
/// junta o lo deforma el micrófono («telindia», «hotel indio»): el prefijo de
/// la matrícula, dónde empieza y dónde sigue lo demás.
(String, int, int)? _prefijoVfr(List<String> t) {
  for (var i = 0; i < t.length && i <= 4; i++) {
    final w = t[i], sig = i + 1 < t.length ? t[i + 1] : '';
    if (w == 'november' || w == 'noviembre') return ('N', i, i + 1);
    if (const {'hotel', 'otel', 'tel'}.contains(w)) {
      if (sig.startsWith('indi') || sig.endsWith('india')) return ('HI', i, i + 2);
      if (sig == 'en' && i + 2 < t.length && t[i + 2] == 'dia') return ('HI', i, i + 3);
    }
    if (w.length > 5 && w.endsWith('india')) return ('HI', i, i + 1); // «telindia»
    if (w == 'hi') return ('HI', i, i + 1);
  }
  return null;
}

/// Los VFR a los que puede ir la frase por su prefijo, aunque el número no se
/// haya oído todavía.
List<TransitoVfr> vfrPorPrefijo(String texto, Iterable<TransitoVfr> activos) {
  final p = _prefijoVfr(_tokensVfr(texto));
  if (p == null) return const [];
  return [for (final v in activos) if (v.id.replaceAll(RegExp(r'\d.*$'), '') == p.$1) v];
}

/// El número no se oyó bien («33», «3003», nada): vale el tránsito de ese
/// prefijo que más se le parezca, si no hay duda de cuál es.
(TransitoVfr, int)? _vfrParecido(List<String> t, String texto, List<TransitoVfr> lista) {
  final p = _prefijoVfr(t);
  if (p == null) return null;
  final c = vfrPorPrefijo(texto, lista);
  if (c.isEmpty) return null;
  final sb = StringBuffer();
  for (var j = p.$3; j < t.length && j < p.$3 + 4 && t[j] != 'qnh'; j++) {
    if (!RegExp(r'^\d+$').hasMatch(t[j])) continue;
    if (j + 1 < t.length && const {'pies', 'feet', 'millas', 'miles', 'grados'}.contains(t[j + 1])) break;
    sb.write(t[j]);
  }
  var oido = sb.toString();
  if (RegExp(r'^(29|30)\d\d$').hasMatch(oido)) oido = ''; // es el QNH
  if (oido.isEmpty) return c.length == 1 ? (c.first, p.$2) : null;
  String cifras(String id) => id.replaceAll(RegExp(r'[^0-9]'), '');
  // El número exacto de otro tránsito que no está: no es para este.
  if (indicativosVfr.any((x) => cifras(x.$1) == oido)) return null;
  final d = [for (final v in c) (v, distanciaPalabras(oido, cifras(v.id), 2))]..sort((a, b) => a.$2.compareTo(b.$2));
  if (d.first.$2 > 2 || (d.length > 1 && d[1].$2 == d.first.$2)) return null;
  return (d.first.$1, p.$2);
}

/// El tránsito VFR nombrado en [texto] entre [activos] y la posición de la
/// palabra donde empieza su indicativo, o null.
(TransitoVfr, int)? vfrNombrado(String texto, Iterable<TransitoVfr> activos) {
  final lista = activos.toList();
  if (lista.isEmpty) return null;
  final t = _tokensVfr(texto);
  bool num(String s) => RegExp(r'^\d+$').hasMatch(s);
  const prefijos = {'november', 'noviembre', 'n', 'hotel', 'india', 'hi', 'otel'};
  const despues = {'pies', 'feet', 'millas', 'miles', 'nm', 'grados', 'nudos', 'pie'};
  const antes = {'qnh', 'cabecera', 'pista', 'runway', 'threshold', 'umbral', 'tipoavion'};
  (TransitoVfr, int)? mejor;
  var i = 0;
  while (i < t.length) {
    if (!num(t[i])) {
      i++;
      continue;
    }
    var j = i;
    final sb = StringBuffer();
    while (j < t.length && num(t[j]) && sb.length < 4) {
      sb.write(t[j]);
      j++;
    }
    final grupo = sb.toString();
    final conPrefijo = i > 0 && (prefijos.contains(t[i - 1]) || t[i - 1].endsWith('india'));
    final malo = (j < t.length && despues.contains(t[j])) || (i > 0 && antes.contains(t[i - 1]));
    if (conPrefijo || !malo) {
      for (final v in lista) {
        final n = v.id.replaceAll(RegExp(r'[^0-9]'), '');
        // Con «Hotel India» delante pueden venir más cifras pegadas: el número
        // repetido o el QNH («303 29 98»).
        if (n != grupo && !(conPrefijo && grupo.length > 4 && grupo.startsWith(n))) continue;
        var ini = i;
        while (ini > 0 && prefijos.contains(t[ini - 1])) {
          ini--;
        }
        if (mejor == null || ini < mejor.$2) mejor = (v, ini);
      }
    }
    i = j;
  }
  if (mejor != null) return mejor;
  // Solo las letras del final («Charlie Romeo»), si es uno solo.
  for (var k = 0; k + 1 < t.length && k <= 3; k++) {
    final a = _letrasVfr[t[k]], b = _letrasVfr[t[k + 1]];
    final letras = a != null && a.length == 2 ? a : (a != null && b != null ? '$a$b' : null);
    if (letras == null) continue;
    final c = lista.where((v) => v.id.endsWith(letras)).toList();
    if (c.length == 1) return (c.first, k);
  }
  return _vfrParecido(t, texto, lista);
}

/// Altitud en pies dicha en la orden («1500 pies», «one thousand feet»).
int? altitudVfr(String texto) {
  final t = _tokensVfr(texto);
  for (var i = 1; i < t.length; i++) {
    if (t[i] != 'pies' && t[i] != 'feet' && t[i] != 'ft') continue;
    final n = int.tryParse(t[i - 1]);
    if (n != null) return n;
  }
  return null;
}

/// QNH dicho a un VFR («QNH 29.92», «QNH en la estación 29.92»), en centésimas.
int? qnhVfr(String texto) {
  final t = _tokensVfr(texto);
  for (var i = 0; i < t.length; i++) {
    if (t[i] != 'qnh') continue;
    final sb = StringBuffer();
    for (var j = i + 1; j < t.length && j <= i + 6 && sb.length < 4; j++) {
      if (RegExp(r'^\d+$').hasMatch(t[j])) sb.write(t[j]);
    }
    if (sb.length == 4) return int.parse(sb.toString());
  }
  return null;
}

/// Quita la razón de una espera visual («… due to traffic», «… debido al
/// tránsito»): no cambia nada y sus palabras podrían leerse como otra orden.
String sinRazonVfr(String texto) {
  final t = texto.toLowerCase();
  final e = RegExp(r'\b(espera|orbite|orbita|orbitar|circule|hold|holding|orbit)\b').firstMatch(t);
  if (e == null) return texto;
  final r = RegExp(r'\b(due|debido|because|por|causa|motivo|owing|razon|razón)\b').firstMatch(t.substring(e.end));
  if (r == null) return texto;
  return texto.substring(0, e.end + r.start).trim();
}

/// Rumbos para la espera visual: (x, y) con el este hacia +x y el norte hacia +y.
const Map<String, (String, String, double, double)> _rumbosVfr = {
  'E': ('este', 'east', 1, 0),
  'W': ('oeste', 'west', -1, 0),
  'N': ('norte', 'north', 0, 1),
  'S': ('sur', 'south', 0, -1),
  'NE': ('noreste', 'northeast', 0.7071, 0.7071),
  'NW': ('noroeste', 'northwest', -0.7071, 0.7071),
  'SE': ('sureste', 'southeast', 0.7071, -0.7071),
  'SW': ('suroeste', 'southwest', -0.7071, -0.7071),
};
const Map<String, String> _palabraRumboVfr = {
  'este': 'E', 'east': 'E', 'eco': 'E', 'echo': 'E',
  'oeste': 'W', 'west': 'W',
  'norte': 'N', 'north': 'N', 'caranorte': 'N',
  'sur': 'S', 'south': 'S', 'carasur': 'S',
  'noreste': 'NE', 'nordeste': 'NE', 'northeast': 'NE',
  'noroeste': 'NW', 'northwest': 'NW',
  'sureste': 'SE', 'sudeste': 'SE', 'southeast': 'SE',
  'suroeste': 'SW', 'sudoeste': 'SW', 'southwest': 'SW',
};

/// «3 millas al este (de la estación)», «orbit 2.5 miles north west»:
/// (millas, rumbo 'E', 'NE'…) o null.
(double, String)? puntoEsperaVfr(String texto) {
  final crudo = RegExp(r'(\d+)[.,](\d)\s*(millas|milla|miles|mile|nm)\b').firstMatch(texto.toLowerCase());
  final t = _tokensVfr(texto);
  const millas = {'millas', 'milla', 'miles', 'mile', 'nm'};
  for (var i = 1; i < t.length; i++) {
    if (!millas.contains(t[i])) continue;
    var n = double.tryParse(t[i - 1]);
    if (n == null) continue;
    if (crudo != null && crudo.group(2) == t[i - 1]) n = double.parse('${crudo.group(1)}.${crudo.group(2)}');
    String? rumbo;
    for (var j = i + 1; j < t.length && j <= i + 3; j++) {
      final r = _palabraRumboVfr[t[j]];
      if (r == null) continue;
      rumbo = r;
      final sig = j + 1 < t.length ? _palabraRumboVfr[t[j + 1]] : null;
      if ((r == 'N' || r == 'S') && (sig == 'E' || sig == 'W')) rumbo = '$r$sig';
      break;
    }
    if (rumbo == null || n <= 0 || n > 20) continue;
    return (n, rumbo);
  }
  return null;
}

bool _dijoOpuesto(String texto) =>
    RegExp(r'opuest|contrari|opposite|de frente|encontrad|converg', caseSensitive: false).hasMatch(texto);

/// ¿Se nombró el tipo [codigo] («Bravo 407», «B407», «Bell 407»)?
bool dijoTipoVfr(String texto, String codigo) {
  final t = palabrasConCifras(texto);
  if (t.join().contains(codigo.toLowerCase())) return true;
  bool hay(Iterable<String> ws) => ws.any(t.contains);
  // El modelo no puede ser la distancia ni la altitud.
  bool numero(String n) {
    for (var i = 0; i < t.length; i++) {
      if (t[i] == n && !(i + 1 < t.length && const {'millas', 'milla', 'miles', 'nm', 'pies', 'feet'}.contains(t[i + 1]))) return true;
    }
    return false;
  }

  return switch (codigo) {
    'CH2T' => (hay(const ['tango']) && hay(const ['hotel', 'otel', 'h', 'ch'])) || hay(const ['zenair', 'zenith']),
    'C208' => numero('208') || hay(const ['caravan']),
    'PA32' => numero('32'),
    _ => numero(codigo.replaceAll(RegExp(r'[^0-9]'), '')),
  };
}

/// Qué partes de la información sobre [otro] están bien en [texto]. La
/// posición se compara con la de ahora mismo ([toleranciaInfoVfr] millas).
InfoTransito revisarInfoTransito(String texto, TransitoVfr otro) {
  final punto = puntoEsperaVfr(texto);
  final millas = otro.pos.largo / nm;
  final lado = otro.pos.x >= 0 ? 'E' : 'W';
  final alt = altitudVfr(texto);
  return InfoTransito(
    tipo: dijoTipoVfr(texto, otro.tipo.codigo),
    posicion: punto != null && punto.$2.contains(lado) && (punto.$1 - millas).abs() <= toleranciaInfoVfr,
    altitud: alt != null && (alt - otro.altitud).abs() <= 100,
    sentido: _dijoOpuesto(texto),
  );
}

String _millasTexto(double n) => n == n.roundToDouble() ? n.round().toString() : n.toStringAsFixed(1);

String _altEn(int ft) {
  const u = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine'];
  final miles = ft ~/ 1000, cientos = (ft % 1000) ~/ 100;
  return [if (miles > 0) '${u[miles]} thousand', if (cientos > 0) '${u[cientos]} hundred'].join(' ');
}

extension _MotorVfr on MotorTorre {
  // ------------------------------------------------------------ voz

  /// Habla el piloto VFR: en su idioma, o (con el idioma por aerolínea
  /// apagado) en español y colaciona en el idioma en que se le habló.
  void _vozVfr(TransitoVfr v, String es, String en, {bool colacion = false}) {
    if (guiado) return; // en el ejercicio guiado solo habla si el instructor lo indica
    final ingles = config.idiomaPorAerolinea ? v.ingles : colacion && _ingles;
    if (ingles) {
      final h = habladoIngles(en.replaceAllMapped(RegExp(r'(\d+) feet'), (m) => '${_altEn(int.parse(m[1]!))} feet'));
      _cola.add(Transmision(quien: v.id, texto: en, hablado: h, t: tiempo, ingles: true));
      return;
    }
    _cola.add(Transmision(quien: v.id, texto: es, hablado: es.replaceAll(v.nombre, v.habladoEs), t: tiempo));
  }

  void _colacionVfr(TransitoVfr v, String es, String en) => _vozVfr(v, '$es, ${v.nombre}.', '$en, ${v.nombre}.', colacion: true);

  String _cruceEs(TransitoVfr v) => v.cruce == 'torre' ? 'vertical torre de control' : 'vertical cabecera 18';
  String _cruceEn(TransitoVfr v) => v.cruce == 'torre' ? 'overhead control tower' : 'overhead threshold 18';

  // ------------------------------------------------------------ tráfico

  TransitoVfr? _crearVfr({String? id, String? tipo, bool? desdeOeste, bool? ingles, int? altitud, double distancia = distAparicionVfr}) {
    final usados = vfr.where((v) => !v.fuera).map((v) => v.id).toSet();
    final libres = [
      ...indicativosVfr,
      if (id != null && !indicativosVfr.any((c) => c.$1 == id)) ...indicativosPlanesVfr,
    ].where((c) => !usados.contains(c.$1) && (id == null || c.$1 == id)).toList();
    if (libres.isEmpty) return null;
    final c = libres[_rndVfr.nextInt(libres.length)];
    final tp = (tipo == null ? null : tipoVfrPorCodigo(tipo)) ?? tiposVfr[_rndVfr.nextInt(tiposVfr.length)];
    final oeste = desdeOeste ?? _rndVfr.nextBool();
    final bool habla = switch (config.idioma) {
      IdiomaPractica.ingles => true,
      IdiomaPractica.espanol => false,
      IdiomaPractica.mixto => ingles ?? _rndVfr.nextBool(),
    };
    final alt = altitud ?? (altMinVfr + _rndVfr.nextInt((altMaxVfr - altMinVfr) ~/ 100 + 1) * 100);
    final y = -900.0 + _rndVfr.nextDouble() * 2400;
    final lado = oeste ? -1.0 : 1.0;
    final v = TransitoVfr(
      id: c.$1,
      nombre: c.$2,
      habladoEs: c.$3,
      tipo: tp,
      ingles: config.idiomaPorAerolinea ? habla : false,
      desdeOeste: oeste,
      yRuta: y,
      velCrucero: caminoCruceVfr / config.duracionCruceVfr,
      pos: P(lado * distancia, y),
      rumbo: oeste ? 0 : pi,
      altitud: alt.toDouble(),
    );
    vfr.add(v);
    return v;
  }

  /// Al empezar el turno sale uno por el oeste, uno por el este o dos a la
  /// vez. Cada uno, al completar su ciclo, vuelve a salir (con el mismo
  /// indicativo u otro) desde el lado opuesto tras el descanso elegido.
  void _traficoVfr() {
    if (!vfrAutomatico) {
      _vfrEstuvoApagado = true;
      return;
    }
    // El instructor puede apagarlos y volver a encenderlos: si al encenderlos
    // ya no queda ninguno en el aire ni por salir, se empieza de nuevo.
    if (_vfrEstuvoApagado) {
      _vfrEstuvoApagado = false;
      if (_primerosVfr && _vfrPorSalir.isEmpty && !vfr.any((v) => !v.fuera)) {
        _primerosVfr = false;
        if (_proximoVfr < tiempo) _proximoVfr = tiempo + 30;
      }
    }
    if (!_primerosVfr && tiempo >= _proximoVfr) {
      _primerosVfr = true;
      final r = _rndVfr.nextDouble();
      if (r < 0.2) {
        _crearVfr(desdeOeste: true);
        _crearVfr(desdeOeste: false, distancia: distAparicionVfr + _rndVfr.nextDouble() * 0.5 * nm);
      } else {
        _crearVfr(desdeOeste: r < 0.6);
      }
    }
    for (final pv in List.of(_vfrPorSalir)) {
      if (tiempo < pv.$1) continue;
      _vfrPorSalir.remove(pv);
      _crearVfr(desdeOeste: pv.$2);
    }
  }

  /// Un VFR completó su ciclo: tras el descanso sale otro por el lado al que llegó.
  void _vfrTermino(TransitoVfr v) {
    if (!vfrAutomatico) return;
    _vfrPorSalir.add((tiempo + config.descansoVfr, !v.desdeOeste));
  }

  // ------------------------------------------------------------ vuelo

  void _volarHacia(TransitoVfr v, P dest, double dt, {double? vel}) {
    final d = dest - v.pos;
    final quiere = atan2(d.y, d.x);
    final dif = _difAng(v.rumbo, quiere);
    final maxGiro = 0.11 * dt; // ~6°/s
    v.rumbo += dif.clamp(-maxGiro, maxGiro);
    final u = vel ?? v.velocidad;
    v.vel = u;
    v.pos = v.pos + P(cos(v.rumbo), sin(v.rumbo)) * (u * dt);
  }

  /// Espera visual: circula en el sitio (el helicóptero, además, más lento).
  void _orbitar(TransitoVfr v, double dt) {
    final u = v.tipo.helicoptero ? 40 * 0.5144 : v.velocidad;
    v.vel = u;
    final radio = v.tipo.helicoptero ? 450.0 : 900.0;
    v.rumbo += (u / radio) * dt * (v.desdeOeste ? -1 : 1);
    v.pos = v.pos + P(cos(v.rumbo), sin(v.rumbo)) * (u * dt);
  }

  /// Espera visual en un punto: va hasta allí y circula alrededor.
  void _orbitarEn(TransitoVfr v, P centro, double dt) {
    final radio = v.tipo.helicoptero ? 450.0 : 900.0;
    final d = v.pos - centro;
    final lejos = d.largo > radio * 1.6;
    final u = lejos || !v.tipo.helicoptero ? v.velocidad : 40 * 0.5144;
    final sentido = v.desdeOeste ? -1 : 1;
    final ang = atan2(d.y, d.x) + sentido * 0.6;
    final objetivo = lejos ? centro : centro + P(cos(ang), sin(ang)) * radio;
    _volarHacia(v, objetivo, dt, vel: u);
  }

  String _cruceAlAzar() => _rndVfr.nextBool() ? 'cabecera' : 'torre';

  P _puntoCruce(TransitoVfr v) => v.cruce == 'torre' ? posTorreControl : grafo.nodos['T18']!;

  /// El avión en final al que debe dejar pasar (null si ya pasó la cabecera).
  Avion? _transitoEnFinal(TransitoVfr v) {
    final id = v.transitoId;
    if (id == null) return null;
    final a = avion(id);
    if (a == null || a.fase != Fase.enFinal || a.distFinal <= 0) return null;
    return a;
  }

  /// El avión en final más cercano a la cabecera.
  Avion? _primeroEnFinal() {
    Avion? r;
    for (final a in aviones) {
      if (a.fuera || a.fase != Fase.enFinal || a.distFinal <= 0) continue;
      if (r == null || a.distFinal < r.distFinal) r = a;
    }
    return r;
  }

  void _faseVfr(TransitoVfr v, FaseVfr f) {
    v.fase = f;
    v.tFase = 0;
  }

  void _moverVfr(TransitoVfr v, double dt) {
    v.tFase += dt;
    // Altitud: 500 pies por minuto.
    final dAlt = v.altObjetivo - v.altitud;
    v.altitud += dAlt.clamp(-8.4 * dt, 8.4 * dt);

    final dist = v.pos.largo;
    if (v.manual) {
      _moverVfrManual(v, dt);
      return;
    }
    final reporte = P(v.lado * distReporteVfr, v.cruce == null ? v.yRuta : _puntoCruce(v).y);

    // Notifica el tránsito a la vista unos segundos después de que se lo piden.
    if (v.vistaPendiente && !v.vistaNotificada && tiempo >= v.tVista) {
      v.vistaNotificada = true;
      _vozVfr(v, '${v.nombre}, tránsito a la vista.', '${v.nombre}, traffic in sight.');
    }

    if (v.espera && v.fase != FaseVfr.despedida && v.fase != FaseVfr.saliendo) {
      final pe = v.puntoEspera;
      pe == null ? _orbitar(v, dt) : _orbitarEn(v, pe, dt);
      return;
    }

    switch (v.fase) {
      case FaseVfr.entrando:
        _volarHacia(v, reporte, dt);
        if (dist <= distLlamadaVfr) {
          _faseVfr(v, FaseVfr.llamando);
          v.tLlamada = tiempo;
          final alt = v.altObjetivo;
          final propia = v.llamada;
          if (propia != null) {
            _cola.add(Transmision(quien: v.id, texto: propia.$1, hablado: propia.$2, t: tiempo));
            break;
          }
          _vozVfr(
            v,
            'Torre Américas, ${v.nombre}, ${v.tipo.hablado}, en transición desde ${v.origen} hacia ${v.destino}, $alt pies.',
            '$torreEn, ${v.nombre}, ${v.tipo.hablado}, transitioning from ${v.origen.replaceAll('ü', 'u')} to ${v.destino.replaceAll('ü', 'u')}, $alt feet.',
          );
        }
      case FaseVfr.llamando:
        // Sin respuesta de la torre: no insiste ni orbita; a 3 millas cruza
        // callado por la cabecera 18 o la torre, al azar.
        _volarHacia(v, reporte, dt);
        if (dist <= distReporteVfr + 150 || v.pos.dist(reporte) < 250) {
          v.sinContacto = true;
          v.cruce ??= _cruceAlAzar();
          _faseVfr(v, FaseVfr.cruzando);
        }
      case FaseVfr.autorizado:
        _volarHacia(v, reporte, dt);
        if (dist <= distReporteVfr + 150 || v.pos.dist(reporte) < 250) {
          _vozVfr(
            v,
            '${v.nombre}, nos encontramos a tres millas al ${v.ladoEs} de la estación.',
            '${v.nombre}, we are three miles ${v.ladoEn} of the station.',
          );
          if (v.detras) {
            _faseVfr(v, FaseVfr.esperaTransito);
          } else {
            // Sin instrucción de cruce sigue de largo por donde se le dijo
            // que previera, o al azar por la cabecera o la torre.
            v.cruce ??= _cruceAlAzar();
            _faseVfr(v, FaseVfr.cruzando);
          }
        }
      case FaseVfr.esperaTransito:
        if (_transitoEnFinal(v) == null && (!v.vistaPendiente || v.vistaNotificada)) {
          // El avión ya pasó la cabecera: cruza como se le autorizó.
          v.cruce ??= 'cabecera';
          v.cruceAutorizado = true;
          _faseVfr(v, FaseVfr.cruzando);
        } else {
          _orbitar(v, dt);
        }
      case FaseVfr.cruzando:
        final c = _puntoCruce(v);
        _volarHacia(v, c, dt);
        if (v.pos.dist(c) < 250) _faseVfr(v, FaseVfr.saliendo);
      case FaseVfr.saliendo:
        final c = _puntoCruce(v);
        _volarHacia(v, P(-v.lado * 14 * nm, c.y), dt);
        if (dist >= distLlamadaVfr && v.pos.x * v.lado < 0) {
          _faseVfr(v, FaseVfr.despedida);
          if (v.sinContacto) break;
          _vozVfr(
            v,
            '${v.nombre}, 10 millas al ${v.otroLadoEs} de la estación.',
            '${v.nombre}, 10 miles ${v.otroLadoEn} of the station.',
          );
        }
      case FaseVfr.despedida:
        _volarHacia(v, P(-v.lado * 14 * nm, v.pos.y), dt);
        if (dist >= distAparicionVfr) v.fuera = true;
    }
  }

  // ------------------------------------------------------------ órdenes

  /// Orden de la torre a un tránsito VFR. Devuelve true si se entendió.
  /// ¿La frase es una instrucción que [_ordenVfr] sabe cumplir? (sin ejecutarla)
  bool _vfrEntiende(TransitoVfr v, String texto) {
    if (_infoEntreVfr(v, texto) != null) return true;
    final p = _palabrasVfr(texto);
    bool hay(Iterable<String> ws) => ws.any(p.contains);
    if (v.fase == FaseVfr.despedida) return true;
    final antesDeAutorizar = v.fase == FaseVfr.entrando || v.fase == FaseVfr.llamando || v.sinContacto;
    final prevea = hay(const ['prevea', 'prevenga', 'expect', 'espere']);
    final cruce = hay(const ['cabecera', 'cabezera', 'threshold', 'umbral', 'control']) || v.cruce != null;
    return altitudVfr(texto) != null ||
        hay(const ['detras', 'behind']) ||
        (hay(const ['transito', 'traffic']) && hay(const ['vista', 'sight'])) ||
        (hay(const ['cruce', 'cruzar', 'cruza', 'cross', 'crossing']) && !prevea) ||
        (antesDeAutorizar && (prevea || qnhVfr(texto) != null || hay(const ['notifique', 'report', 'reporte', 'notifica']))) ||
        (prevea && cruce) ||
        hay(const ['espera', 'orbite', 'orbita', 'circule', 'hold', 'orbit', 'holding']) ||
        (v.espera && hay(const ['continue', 'proceda', 'proceed', 'prosiga'])) ||
        hay(const ['recibido', 'roger', 'copiado']);
  }

  /// Estado del VFR en palabras, para el intérprete de voz.
  String descripcionVfr(TransitoVfr v) {
    final que = v.tipo.helicoptero ? 'helicóptero' : 'avioneta';
    final fase = switch (v.fase) {
      FaseVfr.entrando => 'todavía no ha llamado',
      FaseVfr.llamando => 'llamó, espera QNH e instrucciones de cruce',
      FaseVfr.autorizado => 'va a notificar a 3 millas al ${v.ladoEs} de la estación',
      FaseVfr.esperaTransito => 'esperando el tránsito en final para cruzar detrás',
      FaseVfr.cruzando => v.sinContacto
          ? 'cruzando ${_cruceEs(v)} sin respuesta de la torre'
          : 'cruzando ${_cruceEs(v)}, va a notificar 10 millas al ${v.otroLadoEs}',
      FaseVfr.saliendo || FaseVfr.despedida => 'saliendo, ya notificó 10 millas',
    };
    final pe = v.puntoEspera;
    final espera = !v.espera
        ? ''
        : (pe == null ? ', en espera visual' : ', en espera visual a ${_millasTexto(pe.largo / nm)} millas de la estación');
    return 'tránsito VFR, $que ${v.tipo.codigo}, de ${v.origen} a ${v.destino}, ${v.altitud.round()} pies, $fase$espera';
  }

  /// Información de tránsito para [v] sobre otro VFR en el aire: de cuál
  /// habla, lo que se dijo de él y el resto de la frase (otras órdenes). null
  /// si no es eso: con «final» o «detrás» es el avión que viene a aterrizar.
  (TransitoVfr, String, String)? _infoEntreVfr(TransitoVfr v, String texto) {
    final corte = RegExp(r'\b(tr[aá]nsitos?|traffic)(?![a-záéíóú])', caseSensitive: false).firstMatch(texto);
    if (corte == null) return null;
    final p = _palabrasVfr(texto);
    if (const ['final', 'detras', 'behind'].any(p.contains)) return null;
    final otros = [for (final o in vfr) if (!identical(o, v) && !o.fuera) o];
    if (otros.isEmpty) return null;
    // Lo que venga después de la información («…, notifique 3 millas…»).
    var info = texto.substring(corte.end);
    final sigue = RegExp(r'\b(prevea|notifi\w+|reporte|report|expect|cruce|cross|ascienda|descienda|climb|descend|qnh|recibido|roger)\b', caseSensitive: false).firstMatch(info);
    var resto = texto.substring(0, corte.start);
    if (sigue != null) {
      resto = '$resto ${info.substring(sigue.start)}';
      info = info.substring(0, sigue.start);
    }
    final opuesto = _dijoOpuesto(info);
    final tipos = [for (final o in otros) if (dijoTipoVfr(info, o.tipo.codigo)) o];
    if (tipos.isEmpty && !opuesto && puntoEsperaVfr(info) == null) return null;
    // De los que cuadran, el que viene de frente; si no, el más cercano.
    final candidatos = (tipos.isEmpty ? otros : tipos)
      ..sort((a, b) {
        final fa = a.desdeOeste != v.desdeOeste ? 0 : 1, fb = b.desdeOeste != v.desdeOeste ? 0 : 1;
        return fa != fb ? fa - fb : a.pos.dist(v.pos).compareTo(b.pos.dist(v.pos));
      });
    return (candidatos.first, info, resto);
  }

  bool _ordenVfr(TransitoVfr v, String texto, String? idioma) {
    texto = sinRazonVfr(texto);
    final deTransito = _infoEntreVfr(v, texto);
    var pideVista = false;
    if (deTransito != null) {
      texto = deTransito.$3;
      final vista = RegExp(r'\b(notifi\w+|reporte|report)\b[^,.;]*\b(vista|sight)\b', caseSensitive: false);
      pideVista = vista.hasMatch(texto);
      texto = texto.replaceAll(vista, ' ');
    }
    final p = _palabrasVfr(texto);
    bool hay(Iterable<String> ws) => ws.any(p.contains);
    _ingles = idioma == 'en';

    if (config.idiomaPorAerolinea && idioma != null && (idioma == 'en') != v.ingles) {
      _falta('le habló en ${idioma == 'en' ? 'inglés' : 'español'} a ${v.nombre}, que habla ${v.ingles ? 'inglés' : 'español'}');
      _colacionVfr(v, 'Solicitamos las instrucciones en español', 'Request instructions in English');
      return true;
    }

    if (v.fase == FaseVfr.despedida) {
      _colacionVfr(v, 'Hasta luego', 'Good day');
      return true;
    }

    final cabecera = hay(const ['cabecera', 'cabezera', 'threshold', 'umbral']);
    final torreCtl = hay(const ['control']) || (hay(const ['torre', 'tower']) && hay(const ['vertical', 'overhead', 'sobre']));
    final prevea = hay(const ['prevea', 'prevenga', 'expect', 'espere']);
    final cruza = hay(const ['cruce', 'cruzar', 'cruza', 'cross', 'crossing']);
    final notifique = hay(const ['notifique', 'report', 'reporte', 'notifica']);
    final detras = hay(const ['detras', 'behind']);
    final vista = hay(const ['vista', 'sight']);
    final transito = hay(const ['transito', 'traffic']);
    final espera = hay(const ['espera', 'orbite', 'orbita', 'circule', 'hold', 'orbit', 'holding']);
    final continuar = hay(const ['continue', 'proceda', 'proceed', 'prosiga']);
    final alt = altitudVfr(texto);
    final qnh = qnhVfr(texto);

    final es = <String>[], en = <String>[];

    // Ascender / descender entre 800 y 1500 pies.
    if (alt != null) {
      if (alt < altMinVfr || alt > altMaxVfr) {
        _negada = true;
        _sistema('Los tránsitos VFR vuelan entre $altMinVfr y $altMaxVfr pies.');
        _colacionVfr(v, 'Negativo, debemos mantenernos entre $altMinVfr y $altMaxVfr pies', 'Unable, we must remain between $altMinVfr and $altMaxVfr feet');
        return true;
      }
      final verboEs = alt > v.altitud + 50 ? 'Ascendemos a' : (alt < v.altitud - 50 ? 'Descendemos a' : 'Mantenemos');
      final verboEn = alt > v.altitud + 50 ? 'Climbing to' : (alt < v.altitud - 50 ? 'Descending to' : 'Maintaining');
      v.altObjetivo = alt;
      es.add('$verboEs $alt pies');
      en.add('$verboEn $alt feet');
    }

    // Aún en camino a las 3 millas, o ya cruzando por su cuenta sin que la
    // torre le hubiera contestado (entonces no se devuelve: sigue cruzando).
    final porLlegar = v.fase == FaseVfr.entrando || v.fase == FaseVfr.llamando;
    final antesDeAutorizar = porLlegar || v.sinContacto;
    v.sinContacto = false; // la torre ya le habló: vuelve a notificar
    final yaCruzo = v.fase == FaseVfr.saliendo || v.fase == FaseVfr.despedida;
    if (cabecera && !yaCruzo) v.cruce = 'cabecera';
    if (torreCtl && !cabecera && !yaCruzo) v.cruce = 'torre';

    // Tránsito en final: notificar a la vista y cruzar detrás.
    if (detras || (transito && vista)) {
      final a = _primeroEnFinal();
      v.transitoId = a?.id;
      v.detras = true;
      v.cruceAutorizado = true;
      v.espera = false;
      if (vista && !v.vistaNotificada) {
        v.vistaPendiente = true;
        v.tVista = tiempo + 4 + _rndVfr.nextDouble() * 3;
      }
      es.add(vista ? 'Notificaremos tránsito a la vista, cruzaremos detrás' : 'Cruzaremos detrás del tránsito');
      en.add(vista ? 'Will report traffic in sight, will cross behind' : 'Will cross behind the traffic');
      if (porLlegar) {
        _faseVfr(v, FaseVfr.autorizado);
      } else if (v.fase == FaseVfr.cruzando && _transitoEnFinal(v) != null) {
        _faseVfr(v, FaseVfr.esperaTransito);
      }
    } else if (cruza && !prevea) {
      // Cruce autorizado: con un avión a 6 NM o menos en final, sin darle el tránsito, es falta.
      v.cruce ??= 'cabecera';
      final a = _primeroEnFinal();
      if (a != null && a.distFinal <= distTransitoVfr && !v.cruceAutorizado) {
        _falta('autorizó a ${v.nombre} a cruzar con ${_ind(a)} a ${(a.distFinal / nm).toStringAsFixed(1)} millas en final; dele el tránsito y que cruce detrás');
      }
      v.cruceAutorizado = true;
      v.espera = false;
      if (qnh != null) es.add('QNH ${(qnh / 100).toStringAsFixed(2)}');
      if (qnh != null) en.add('QNH ${(qnh / 100).toStringAsFixed(2)}');
      es.add('Cruzamos ${_cruceEs(v)}, notificaremos 10 millas al ${v.otroLadoEs} de la estación');
      en.add('Crossing ${_cruceEn(v)}, will report 10 miles ${v.otroLadoEn} of the station');
      if (porLlegar) _faseVfr(v, FaseVfr.autorizado);
    } else if (antesDeAutorizar && (notifique || prevea || qnh != null || hay(const ['recibido', 'roger']))) {
      // Primera respuesta de la torre: QNH, cómo prevé cruzar y que notifique a 3 millas.
      if (qnh == null) {
        _sistema('A ${v.nombre} le faltó el QNH (el del turno es $qnhTexto).');
      } else if (qnh != this.qnh) {
        _sistema('Ojo: le dio QNH ${(qnh / 100).toStringAsFixed(2)} a ${v.nombre}; el QNH del turno es $qnhTexto.');
      }
      if (qnh != null) {
        es.add('QNH ${(qnh / 100).toStringAsFixed(2)}');
        en.add('QNH ${(qnh / 100).toStringAsFixed(2)}');
      }
      v.espera = false;
      if (porLlegar) {
        if (v.cruce != null) {
          es.add('prevemos cruzar ${_cruceEs(v)}');
          en.add('expect to cross ${_cruceEn(v)}');
        }
        es.add('notificaremos 3 millas al ${v.ladoEs} de la estación');
        en.add('will report three miles ${v.ladoEn} of the station');
        _faseVfr(v, FaseVfr.autorizado);
      } else {
        // Ya iba cruzando por su cuenta: lo dice y sigue.
        es.add('cruzando ${_cruceEs(v)}, notificaremos 10 millas al ${v.otroLadoEs} de la estación');
        en.add('crossing ${_cruceEn(v)}, will report 10 miles ${v.otroLadoEn} of the station');
      }
    } else if (prevea && v.cruce != null) {
      es.add('Prevemos cruzar ${_cruceEs(v)}');
      en.add('Expect to cross ${_cruceEn(v)}');
    }

    if (!detras && vista && transito && !v.vistaNotificada) {
      v.vistaPendiente = true;
      v.tVista = tiempo + 4 + _rndVfr.nextDouble() * 3;
    }
    if (espera && !cruza && !detras) {
      v.espera = true;
      final punto = puntoEsperaVfr(texto);
      if (punto != null) {
        final (n, r) = punto;
        final (rEs, rEn, x, y) = _rumbosVfr[r]!;
        v.puntoEspera = P(x, y) * (n * nm);
        final m = _millasTexto(n);
        es.add('Efectuaremos espera visual $m ${n == 1 ? 'milla' : 'millas'} al $rEs de la estación');
        en.add('Orbiting $m ${n == 1 ? 'mile' : 'miles'} $rEn of the station');
      } else {
        v.puntoEspera = null;
        es.add('Espera visual');
        en.add('Holding visual');
      }
    } else if (continuar && v.espera) {
      v.espera = false;
      v.puntoEspera = null;
      es.add('Continuamos');
      en.add('Continuing');
    }

    if (deTransito != null) {
      final (otro, dicho, _) = deTransito;
      final info = revisarInfoTransito(dicho, otro);
      v.infoDada[otro] = v.infoDada[otro]?.mas(info) ?? info;
      ultimaInfoVfr = (v, otro);
      v.sinContacto = false;
      if (v.pos.dist(otro.pos) <= 4 * nm) {
        es.add('tránsito a la vista');
        en.add('traffic in sight');
      } else {
        es.add(pideVista ? 'notificaremos el tránsito a la vista' : 'buscando el tránsito');
        en.add(pideVista ? 'will report traffic in sight' : 'looking out for the traffic');
        if (pideVista) {
          v.vistaPendiente = true;
          v.vistaNotificada = false;
          v.tVista = tiempo + 12 + _rndVfr.nextDouble() * 10;
        }
      }
    }

    if (es.isEmpty) {
      if (hay(const ['recibido', 'roger', 'copiado'])) {
        _negada = true; // acusa recibo y nada más
        return true;
      }
      _alerta('No se entendió la instrucción para ${v.nombre}.');
      return false;
    }
    final primeraEs = es.first[0].toUpperCase() + es.first.substring(1);
    final primeraEn = en.first[0].toUpperCase() + en.first.substring(1);
    _colacionVfr(v, [primeraEs, ...es.skip(1)].join(', '), [primeraEn, ...en.skip(1)].join(', '));
    return true;
  }

  /// «Copa 242, como información, tránsito 3 millas al oeste…»: el avión
  /// acusa recibo y busca el tránsito.
  bool _informacionVfr(Avion a, String texto, String? idioma) {
    if (!vfr.any((v) => !v.fuera)) return false;
    final p = _palabrasVfr(texto);
    if (!(p.contains('informacion') || p.contains('information'))) return false;
    if (!(p.contains('transito') || p.contains('traffic'))) return false;
    if (_idiomaEquivocado(a, idioma ?? idiomaVfr(texto))) return true;
    _colacion(a, 'Recibido, buscando el tránsito', null, 'Roger, looking out for the traffic');
    return true;
  }
}
