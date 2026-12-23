import 'dart:math';

// Intérprete de frases de torre: texto oído -> Orden.
// Dart puro (sin Flutter) para poder probarlo con tests.
//
// No exige la frase exacta: busca palabras clave en cualquier orden y tolera
// errores del micrófono.

/// Nombre de la torre en las llamadas.
const String nombreTorre = 'Las Américas Torre';

/// Frecuencia de salida para la transferencia (APP 119.300 del AD 2-15).
const String frecuenciaSalida = '119 decimal 3';

/// Lo mismo, para los pilotos que operan en inglés.
const String torreEn = 'Las Americas Tower';
const String frecuenciaSalidaEn = '119.3';

class Aerolinea {
  final String codigo; // OACI
  final String nombre; // como se muestra y se dice
  final List<String> alias; // cómo la escribe el micrófono (normalizado)
  final bool carga;
  final bool pesada;
  /// Sus pilotos hablan en inglés y la torre debe hablarles en inglés.
  /// Si no, en español. Hablarles en el otro idioma es falta.
  final bool ingles;
  const Aerolinea(this.codigo, this.nombre, this.alias, {this.carga = false, this.pesada = false, this.ingles = false});
}

/// Aerolíneas que operan en MDSD (supuesto inicial, ajustable).
/// Inglés (pedido por wellington): JetBlue, American, Dominican, Delta y
/// United; además Spirit, Frontier y las de carga (decisión nuestra).
/// Español: Avianca, Copa, Air Europa, República, Sky High e Iberia.
const List<Aerolinea> aerolineas = [
  Aerolinea('DWI', 'Dominican', ['dominican', 'dominicana', 'dominicano', 'dominica', 'dominiquen', 'dominikan', 'dominicain', 'domenican', 'arajet', 'ara jet', 'arayet', 'ara yet', 'arajed', 'araget', 'ara get', 'aragec', 'harajet', 'a rajet', 'aradjet', 'arachet'], ingles: true),
  Aerolinea('JBU', 'JetBlue', ['jetblue', 'jet blue', 'yet blue', 'yetblue', 'yet blu', 'jet blu', 'jetblu', 'yetblu', 'chet blue', 'get blue', 'jed blue', 'yeblu', 'ye blu', 'yeblue', 'jetbull', 'jet bloom', 'llet blu', 'llet blue'], ingles: true),
  Aerolinea('AAL', 'American', ['american', 'american airlines', 'american airline', 'americano', 'americana', 'america', 'americans', 'americam', 'amerikan'], ingles: true),
  Aerolinea('DAL', 'Delta', ['delta', 'delta airlines', 'delta air lines', 'del ta', 'derta'], ingles: true),
  Aerolinea('UAL', 'United', ['united', 'iunaited', 'yunaited', 'yunait', 'yunaite', 'yu naited', 'iu naited', 'unaited', 'you nighted', 'junaited', 'yunaitet', 'unite', 'yonaited'], ingles: true),
  Aerolinea('NKS', 'Spirit', ['spirit', 'spirit wings', 'espirit', 'espiritu', 'espirit wings', 'espiri', 'spiri', 'espirid', 'spirid', 'esperit', 'espiritual'], ingles: true),
  Aerolinea('CMP', 'Copa', ['copa', 'copa airlines', 'kopa', 'copas', 'cop a', 'copper', 'coppa', 'koppa']),
  Aerolinea('AVA', 'Avianca', ['avianca', 'abianca', 'a vianca', 'avianka', 'abianka', 'avi anca', 'habianca', 'aviancas']),
  Aerolinea('SHH', 'Sky High', ['sky high', 'skyhigh', 'skay jai', 'eskay jai', 'escai jai', 'skai hai', 'sky hai', 'escay hay', 'eskai hai', 'sky jai', 'escai hai', 'eskay hay', 'skay hay', 'skaijai', 'sky hi', 'escaijai']),
  Aerolinea('RPB', 'República', ['republica', 'republic', 'republicas', 'la republica', 'repubica', 'republika', 'ripoblic', 'ripablic', 'republico']),
  Aerolinea('FFT', 'Frontier', ['frontier', 'frontier flight', 'frontir', 'frontiar', 'frontera', 'fronter', 'front tier', 'frontier flag', 'frontiel'], ingles: true),
  Aerolinea('IBE', 'Iberia', ['iberia', 'i beria', 'hiberia', 'iveria', 'liberia', 'iberias'], pesada: true),
  Aerolinea('AEA', 'Europa', ['europa', 'air europa', 'er europa', 'aire europa', 'air uropa', 'eropa', 'aer europa', 'ir europa'], pesada: true),
  Aerolinea('UPS', 'UPS', ['ups', 'u p s', 'iu pi es', 'yu pi es', 'yupies', 'iupies', 'upe ese', 'u pe ese', 'upese', 'yu pi s', 'you pee s', 'upies', 'u ps'], carga: true, pesada: true, ingles: true),
  Aerolinea('AJT', 'Amerijet', ['amerijet', 'ameri jet', 'ameriyet', 'ameri yet', 'amerigen', 'ameriget', 'amery jet', 'amerijed', 'america jet', 'american jet', 'americhet'], carga: true, pesada: true, ingles: true),
  Aerolinea('FDX', 'FedEx', ['fedex', 'fed ex', 'defex', 'de fex', 'defes', 'fedes', 'federex', 'fede ex', 'fe de ex', 'fedec', 'fedecs', 'fetex', 'fedx', 'feder ex'], carga: true, pesada: true, ingles: true),
];

Aerolinea? aerolineaPorCodigo(String c) {
  for (final a in aerolineas) {
    if (a.codigo == c) return a;
  }
  return null;
}

/// Calles de rodaje que existen en la carta (A, C y D llegan a la pista 18/36
/// desde la plataforma; el resto queda al este, hacia la 17/35 cerrada).
const List<String> callesExistentes = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];
const List<String> callesNavegables = ['A', 'C', 'D'];
const List<String> pistasValidas = ['18', '36'];

const Map<String, String> _fonetico = {
  'alfa': 'A', 'alpha': 'A', 'alba': 'A', 'alfas': 'A', 'alf': 'A', 'halfa': 'A',
  'bravo': 'B', 'brabo': 'B',
  'charlie': 'C', 'charli': 'C', 'charly': 'C', 'charlye': 'C', 'chali': 'C', 'chari': 'C', 'charles': 'C', 'yarli': 'C', 'sharli': 'C', 'charlis': 'C',
  'delta': 'D', 'derta': 'D', 'deltas': 'D',
  'eco': 'E', 'echo': 'E', 'hecho': 'E', 'ego': 'E',
  'foxtrot': 'F', 'fox': 'F', 'foxtro': 'F', 'fostrot': 'F',
  'golf': 'G', 'golfo': 'G', 'gol': 'G',
  'hotel': 'H', 'otel': 'H',
  'lima': 'L', 'limas': 'L',
  'papa': 'P', 'papá': 'P', 'papas': 'P', 'paba': 'P',
};

/// Alfabeto fonético completo, para llamar por el designador OACI
/// («alfa alfa lima» = AAL, «charlie mike papa» = CMP).
const Map<String, String> _alfabeto = {
  'alfa': 'A', 'alpha': 'A', 'alba': 'A', 'bravo': 'B', 'brabo': 'B', 'charlie': 'C', 'charli': 'C', 'charly': 'C', 'chali': 'C',
  'delta': 'D', 'eco': 'E', 'echo': 'E', 'hecho': 'E', 'ego': 'E', 'foxtrot': 'F', 'fox': 'F', 'golf': 'G', 'golfo': 'G', 'gol': 'G',
  'hotel': 'H', 'otel': 'H', 'india': 'I', 'juliett': 'J', 'juliet': 'J', 'julieta': 'J', 'yuliet': 'J', 'julie': 'J', 'kilo': 'K', 'quilo': 'K',
  'lima': 'L', 'mike': 'M', 'maik': 'M', 'mai': 'M', 'maic': 'M', 'mayk': 'M', 'november': 'N', 'noviembre': 'N', 'novemver': 'N',
  'oscar': 'O', 'papa': 'P', 'quebec': 'Q', 'kebec': 'Q', 'romeo': 'R', 'sierra': 'S', 'tango': 'T', 'uniform': 'U', 'uniforme': 'U',
  'victor': 'V', 'whiskey': 'W', 'whisky': 'W', 'wiski': 'W', 'guiski': 'W', 'xray': 'X', 'equis': 'X', 'yankee': 'Y', 'yanqui': 'Y', 'yanki': 'Y', 'zulu': 'Z',
};

/// Lo aprendido de las frases dichas en este dispositivo: alias de aerolínea
/// y correcciones de palabras. La pantalla lo guarda y lo vuelve a cargar.
class Aprendizaje {
  final Map<String, String> alias = {}; // «tropa» -> CMP
  final Map<String, String> correcciones = {}; // palabra mal oída -> palabra buena
  final Map<String, int> _cuenta = {};
  final List<String> noEntendidas = [];
  int get total => alias.length + correcciones.length;

  /// Se llamó a un avión solo por el número: lo oído antes del número puede
  /// ser el nombre de la aerolínea mal reconocido. A la segunda vez se aprende.
  void anotarAlias(String frase, String codigo) {
    final f = frase.trim();
    if (f.isEmpty || f.length < 3 || RegExp(r'\d').hasMatch(f)) return;
    if (_conocidas.contains(f) && !f.contains(' ')) return;
    final k = 'a|$f|$codigo';
    _cuenta[k] = (_cuenta[k] ?? 0) + 1;
    if (_cuenta[k]! >= 2) alias[f] = codigo;
  }

  /// Una frase no entendida seguida de otra entendida para el mismo avión:
  /// si difieren en una sola palabra, se aprende la corrección.
  void anotarCorreccion(String mala, String buena) {
    final a = mala.split(' '), b = buena.split(' ');
    if (a.length != b.length) return;
    String? de, por;
    for (var i = 0; i < a.length; i++) {
      if (a[i] == b[i]) continue;
      if (de != null) return;
      de = a[i];
      por = b[i];
    }
    if (de == null || de.length < 4 || _conocidas.contains(de) || RegExp(r'\d').hasMatch(de)) return;
    correcciones[de] = por!;
  }

  void anotarNoEntendida(String frase) {
    noEntendidas.add(frase);
    if (noEntendidas.length > 200) noEntendidas.removeAt(0);
  }

  void borrar() {
    alias.clear();
    correcciones.clear();
    _cuenta.clear();
    noEntendidas.clear();
  }

  Map<String, dynamic> aJson() => {'alias': alias, 'correcciones': correcciones, 'cuenta': _cuenta, 'noEntendidas': noEntendidas};

  void deJson(Map<String, dynamic> j) {
    borrar();
    (j['alias'] as Map?)?.forEach((k, v) => alias['$k'] = '$v');
    (j['correcciones'] as Map?)?.forEach((k, v) => correcciones['$k'] = '$v');
    (j['cuenta'] as Map?)?.forEach((k, v) => _cuenta['$k'] = (v as num).toInt());
    for (final x in (j['noEntendidas'] as List?) ?? const []) {
      noEntendidas.add('$x');
    }
  }
}

final Aprendizaje aprendizaje = Aprendizaje();

/// Letras de posición dichas de varias formas.
const Map<String, String> _letraPosicion = {
  'p': 'P', 'pe': 'P', 'papa': 'P', 'papas': 'P', 'paba': 'P', 'pi': 'P',
  'l': 'L', 'ele': 'L', 'lima': 'L', 'limas': 'L', 'el': 'L',
  'c': 'C', 'ce': 'C', 'se': 'C', 'charlie': 'C', 'charli': 'C', 'charly': 'C', 'chali': 'C', 'chari': 'C', 'si': 'C', 'carga': 'C',
};

const Set<String> _palabrasPosicion = {'posicion', 'puesto', 'estacionamiento', 'parqueo', 'stand', 'gate', 'puerta', 'posiciones', 'parqueadero'};

enum Clave {
  retroceso,
  encendido,
  aterrizar,
  despegar,
  aproximacion,
  autorizado,
  continuar,
  rodar,
  transito,
  vista,
  detras,
  alinear,
  puntoEspera,
  mantener,
  finalCorta,
  abandonar,
  idaAlAire,
  contacte,
  cruce,
  mantengaFuera,
  backtrack,
  porPista,
  giro180,
  expedite,
  rampa,
  siga,
  listoDespegue, // «confirm, ready for departure? traffic 10 miles final»
}

class Orden {
  final String texto; // lo oído
  final String normalizado;
  final String? indicativo; // p. ej. JBU1164, de entre los activos
  final Set<Clave> claves;
  final List<String> calles; // letras dictadas, en orden
  final String? pista; // 18 / 36
  final String? posicion; // P13, L4, C12
  final List<String> ruta; // calles y 'RWY' (pista) en el orden dictado
  final String? esperaEn; // «punto de espera alfa» -> A
  final String? cara; // retroceso: 'N' (cara norte) o 'S' (cara sur)
  final String? retroceso; // 'L' (largo) o 'C' (corto)
  final bool soloNumero; // el indicativo salió solo por el número
  final int trasTransitos; // retroceso condicionado: cuántos tránsitos deben pasar antes (0 = ninguno)
  final bool recibido; // solo acusó recibo
  final String antesDelNumero; // palabras oídas justo antes del número
  final String? sigueDesde; // «siga tránsito retrocedido desde P-16» -> P16
  final int? numeroSalida; // «como número 2 para la salida»
  final bool ingles; // la frase se dijo en inglés: la colación también
  final int? altitud; // ida al aire: «3000 pies» / «two thousand feet»
  final int? qnh; // «QNH 2995» / «QNH two niner niner five» -> 2995
  const Orden({
    required this.texto,
    required this.normalizado,
    required this.indicativo,
    required this.claves,
    required this.calles,
    required this.pista,
    required this.posicion,
    this.ruta = const [],
    this.esperaEn,
    this.cara,
    this.retroceso,
    this.soloNumero = false,
    this.trasTransitos = 0,
    this.recibido = false,
    this.antesDelNumero = '',
    this.sigueDesde,
    this.numeroSalida,
    this.ingles = false,
    this.altitud,
    this.qnh,
  });
  bool tiene(Clave c) => claves.contains(c);
}

// ---------------------------------------------------------------------------
// Normalización
// ---------------------------------------------------------------------------

const Map<String, String> _tildes = {
  'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ñ': 'n', 'à': 'a', 'è': 'e', 'ì': 'i', 'ò': 'o', 'ù': 'u',
};

const Map<String, int> _unidades = {
  'zero': 0, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'niner': 9,
  'cero': 0, 'un': 1, 'uno': 1, 'una': 1, 'dos': 2, 'tres': 3, 'cuatro': 4, 'cinco': 5, 'seis': 6, 'siete': 7, 'ocho': 8, 'nueve': 9,
};
const Map<String, int> _especiales = {
  'diez': 10, 'once': 11, 'doce': 12, 'trece': 13, 'catorce': 14, 'quince': 15, 'dieciseis': 16, 'diecisiete': 17,
  'dieciocho': 18, 'diecinueve': 19, 'veinte': 20, 'veintiuno': 21, 'veintiun': 21, 'veintidos': 22, 'veintitres': 23,
  'veinticuatro': 24, 'veinticinco': 25, 'veintiseis': 26, 'veintisiete': 27, 'veintiocho': 28, 'veintinueve': 29,
};
const Map<String, int> _decenas = {
  'treinta': 30, 'cuarenta': 40, 'cincuenta': 50, 'sesenta': 60, 'setenta': 70, 'ochenta': 80, 'noventa': 90,
};
const Map<String, int> _centenas = {
  'cien': 100, 'ciento': 100, 'doscientos': 200, 'trescientos': 300, 'cuatrocientos': 400, 'quinientos': 500,
  'seiscientos': 600, 'setecientos': 700, 'ochocientos': 800, 'novecientos': 900,
};

/// Errores cortos del micrófono que no se arreglan por distancia.
const Map<String, String> _fijo = {
  'pisa': 'pista', 'pita': 'pista', 'pizza': 'pista', 'pistas': 'pista', 'lista': 'pista',
  'rueda': 'ruede', 'ruedas': 'ruede', 'puede': 'ruede', 'ruedo': 'ruede', 'rueden': 'ruede', 'rodar': 'ruede', 'rodando': 'ruede', 'ruedes': 'ruede', 'rode': 'ruede', 'rodaje': 'ruede', 'taxi': 'ruede', 'taxee': 'ruede',
  'aterrice': 'aterrizar', 'aterriza': 'aterrizar', 'aterrizaje': 'aterrizar', 'aterrise': 'aterrizar', 'aterrizo': 'aterrizar', 'land': 'aterrizar', 'aterrizado': 'aterrizar',
  'despegue': 'despegar', 'despega': 'despegar', 'despego': 'despegar', 'despeje': 'despegar', 'takeoff': 'despegar', 'despegues': 'despegar',
  'autorizada': 'autorizado', 'autorizados': 'autorizado', 'autoriza': 'autorizado', 'autorizo': 'autorizado', 'cleared': 'autorizado', 'aprobado': 'aprobado', 'aprobada': 'aprobado',
  'continua': 'continue', 'continuo': 'continue', 'continuar': 'continue', 'continuen': 'continue',
  'mantenga': 'mantenga', 'mantener': 'mantenga', 'manten': 'mantenga', 'mantengo': 'mantenga', 'mantengan': 'mantenga', 'espere': 'mantenga', 'esperen': 'mantenga', 'aguarde': 'mantenga',
  'alinee': 'alinear', 'alinea': 'alinear', 'alineese': 'alinear', 'aline': 'alinear', 'alinie': 'alinear', 'alineado': 'alinear', 'alineen': 'alinear', 'lineup': 'alinear',
  'abandone': 'abandonar', 'abandona': 'abandonar', 'libere': 'abandonar', 'liberar': 'abandonar', 'libre': 'abandonar', 'salga': 'abandonar', 'desaloje': 'abandonar', 'vacate': 'abandonar',
  'contacta': 'contacte', 'contacto': 'contacte', 'contactar': 'contacte', 'comunique': 'contacte', 'llame': 'contacte', 'contact': 'contacte',
  'cruza': 'cruce', 'cruzar': 'cruce', 'cruzo': 'cruce', 'cruse': 'cruce', 'cross': 'cruce',
  'atras': 'detras', 'behind': 'detras',
  'transitos': 'transito', 'trafico': 'transito', 'traficos': 'transito', 'traffic': 'transito', 'trasito': 'transito', 'trancito': 'transito',
  'segunda': 'segundo', 'second': 'segundo', 'tercera': 'tercero', 'third': 'tercero', 'ultimo': 'segundo', 'primer': 'primero', 'primera': 'primero', 'recibida': 'recibido', 'copiado': 'recibido', 'enterado': 'recibido', 'roger': 'recibido',
  'pushback': 'retroceso', 'remolque': 'retroceso', 'empuje': 'retroceso', 'retrocede': 'retroceso', 'retroceda': 'retroceso',
  'encendidos': 'encendido', 'arranque': 'encendido', 'startup': 'encendido', 'puesta': 'encendido',
  'via': 'via', 'bia': 'via', 'vía': 'via',
  'bactrack': 'backtrack', 'bactra': 'backtrack', 'backtrak': 'backtrack', 'batrack': 'backtrack', 'bactrac': 'backtrack', 'baktrak': 'backtrack', 'bactrak': 'backtrack',
  'goaround': 'frustrada', 'frustre': 'frustrada', 'frustrar': 'frustrada',
  'numero': 'numero', 'nro': 'numero',
  'expedito': 'expedite', 'expedita': 'expedite', 'expedit': 'expedite', 'agilice': 'expedite', 'agilizar': 'expedite', 'apresure': 'expedite', 'rapido': 'expedite', 'espedite': 'expedite', 'expidite': 'expedite', 'expedid': 'expedite', 'expedir': 'expedite', 'expeditar': 'expedite', 'spedite': 'expedite',
  // «Siga tránsito»
  'sigue': 'siga', 'sigan': 'siga', 'seguir': 'siga', 'sigo': 'siga', 'follow': 'siga',
  'retrocedido': 'retrocedido', 'retrocediendo': 'retrocedido', 'retrocedio': 'retrocedido', 'pushed': 'retrocedido',
  'adelante': 'enfrente', 'delante': 'enfrente', 'ahead': 'enfrente',
  // Inglés
  'runway': 'pista', 'ranway': 'pista', 'ronwey': 'pista', 'runwey': 'pista', 'ronway': 'pista', 'ranwey': 'pista', 'ronguey': 'pista', 'ranguey': 'pista', 'runways': 'pista',
  'teikof': 'despegar', 'teikoff': 'despegar', 'takeof': 'despegar', 'takeoof': 'despegar', 'teycof': 'despegar', 'tekoff': 'despegar', 'tekof': 'despegar', 'teicof': 'despegar', 'taikof': 'despegar',
  'klir': 'autorizado', 'clir': 'autorizado', 'cliar': 'autorizado', 'klier': 'autorizado', 'clier': 'autorizado', 'cleard': 'autorizado', 'clearer': 'autorizado', 'clearance': 'autorizado', 'number': 'numero', 'welcome': 'bienvenido', 'position': 'posicion', 'approved': 'aprobado', 'clear': 'autorizado',
  'departure': 'salida', 'wait': 'mantenga', 'hold': 'mantenga', 'the': 'la', 'to': 'a', 'and': 'y', 'of': 'de', 'for': 'para', 'from': 'desde', 'with': 'con',
  'larga': 'largo', 'corta': 'corto', 'efectue': 'efectue', 'efecture': 'efectue',
  // Backtrack, expedite e ida al aire (pista 36, vía delta)
  'backtaxi': 'backtrack', 'backtracking': 'backtrack', 'backtaxiing': 'backtrack', 'backtaxing': 'backtrack', 'bactaxi': 'backtrack',
  'ramp': 'rampa', 'thousand': 'mil', 'tousand': 'mil', 'feet': 'pies', 'pie': 'pies', 'heading': 'rumbo',
  'expediting': 'expedite', 'expedited': 'expedite', 'expediate': 'expedite', 'expedait': 'expedite', 'ekspedite': 'expedite', 'agilizando': 'expedite', 'agilize': 'expedite',
  'lainap': 'alinear',
  'turn': 'giro', 'trun': 'giro', 'turns': 'giro', 'tern': 'giro', 'torn': 'giro', 'tarn': 'giro', 'turning': 'giro', 'turnin': 'giro', 'uturn': 'giro',
  'qnh': 'qnh', 'qnhs': 'qnh', 'kuneh': 'qnh',
  'foxtrop': 'foxtrot', 'foxtrott': 'foxtrot', 'foxtrok': 'foxtrot',
  'gire': 'giro', 'gira': 'giro', 'girar': 'giro', 'giros': 'giro', 'vire': 'giro', 'viraje': 'giro', 'vuelta': 'giro',
  'nariz': 'cara', 'morro': 'cara', 'mirando': 'cara', 'apuntando': 'cara', 'frente': 'cara', 'kara': 'cara',
};

/// Vocabulario de torre para corregir por distancia de Levenshtein.
const List<String> _vocabulario = [
  'pista', 'autorizado', 'aterrizar', 'despegar', 'retroceso', 'encendido', 'aprobado', 'ruede', 'posicion', 'puesto',
  'mantenga', 'continue', 'aproximacion', 'alinear', 'espera', 'punto', 'contacte', 'salida', 'transito', 'detras',
  'abandonar', 'prevea', 'torre', 'norte', 'presente', 'bienvenido', 'efectue', 'rampa', 'largo', 'corto', 'millas', 'afirmativo', 'viento', 'calma', 'nudos', 'decimal', 'cruce', 'backtrack', 'plataforma',
  'charlie', 'delta', 'bravo', 'hotel', 'foxtrot', 'final', 'vista', 'listo', 'frustrada', 'estacionamiento',
  'parqueo', 'puerta', 'corto', 'fuera', 'derecha', 'izquierda', 'calle', 'numero', 'hasta', 'luego', 'desde',
  'antes', 'despues', 'cuando', 'sobre', 'entre', 'buenas', 'tardes', 'noches', 'buenos', 'gracias', 'favor',
  'grados', 'altimetro', 'recibido', 'segundo', 'primero', 'proximo', 'proximos', 'tendra', 'motores', 'tipoavion', 'rumbo', 'aire', 'inmediato', 'ahora', 'tiene', 'tenga', 'directo', 'entrada',
  // aerolíneas de una palabra (5+ letras)
  'arajet', 'jetblue', 'american', 'united', 'spirit', 'avianca', 'frontier', 'iberia', 'europa', 'amerijet', 'fedex', 'republica',
];

final Set<String> _conocidas = {
  ..._vocabulario,
  ..._fijo.keys,
  ..._fijo.values,
  ..._unidades.keys,
  ..._especiales.keys,
  ..._decenas.keys,
  ..._centenas.keys,
  ..._fonetico.keys,
  ..._letraPosicion.keys,
  ..._palabrasPosicion,
  'rodando', 'pase', 'pasen', 'libre', 'tercero', 'tercer',
  'mil', 'y', 'a', 'la', 'el', 'de', 'del', 'por', 'en', 'al', 'via', 'con', 'para', 'los', 'las', 'su', 'que',
  for (final a in aerolineas) ...a.alias.expand((x) => x.split(' ')),
};

int _levenshtein(String a, String b, int tope) {
  if ((a.length - b.length).abs() > tope) return tope + 1;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0);
    cur[0] = i;
    var minimo = cur[0];
    for (var j = 1; j <= b.length; j++) {
      final costo = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      var v = prev[j] + 1;
      if (cur[j - 1] + 1 < v) v = cur[j - 1] + 1;
      if (prev[j - 1] + costo < v) v = prev[j - 1] + costo;
      cur[j] = v;
      if (v < minimo) minimo = v;
    }
    if (minimo > tope) return tope + 1;
    prev = cur;
  }
  return prev[b.length];
}

String _corregir(String p) {
  final fijo = _fijo[p];
  if (fijo != null) return fijo;
  final aprendida = aprendizaje.correcciones[p];
  if (aprendida != null) return aprendida;
  if (_conocidas.contains(p) || p.length < 5 || RegExp(r'^\d+$').hasMatch(p)) return p;
  final tope = p.length >= 8 ? 2 : 1;
  String? mejor;
  var mejorD = tope + 1;
  var empate = false;
  for (final v in _vocabulario) {
    final d = _levenshtein(p, v, tope);
    if (d < mejorD) {
      mejorD = d;
      mejor = v;
      empate = false;
    } else if (d == mejorD && d <= tope) {
      empate = true;
    }
  }
  if (mejor != null && !empate) return mejor;
  return p;
}

/// Frases de varias palabras que se unen en una sola.
final List<List<String>> _uniones = [
  // Backtrack por la pista (antes de que «por la pista» y «retroceso» se unan solos).
  ['back taxi', 'backtrack'], ['back taxiing', 'backtrack'], ['back taxing', 'backtrack'], ['back tracking', 'backtrack'], ['bak taxi', 'backtrack'], ['bac taxi', 'backtrack'], ['back taxis', 'backtrack'], ['back texi', 'backtrack'],
  ['retroceda por la pista', 'backtrack porpista'], ['retroceso por la pista', 'backtrack porpista'], ['retroceso en la pista', 'backtrack porpista'], ['regrese por la pista', 'backtrack porpista'],
  ['rodaje en sentido contrario', 'backtrack'], ['ruede en sentido contrario', 'backtrack'], ['en sentido contrario', 'backtrack'],
  ['taxi into position and hold', 'alinear y mantenga'], ['taxi into position', 'alinear'], ['position and hold', 'alinear y mantenga'],
  ['lain up', 'alinear'], ['line app', 'alinear'], ['lain ap and wait', 'alinear y mantenga'], ['line up an wait', 'alinear y mantenga'], ['line of and wait', 'alinear y mantenga'],
  ['rumbo de pista', 'rumbopista'], ['rumbo de la pista', 'rumbopista'], ['runway heading', 'rumbopista'], ['ronwey heading', 'rumbopista'], ['runway hading', 'rumbopista'],
  ['go round', 'frustrada'], ['go arround', 'frustrada'], ['goes around', 'frustrada'], ['go aroun', 'frustrada'],
  ['push back from', 'retrocedido desde'], ['pushed back from', 'retrocedido desde'], ['pushed back', 'retrocedido'],
  ['retro seso', 'retroceso'], ['retro ceso', 'retroceso'], ['retro ceso', 'retroceso'], ['retro seco', 'retroceso'],
  // «long/short push back» = retroceso largo/corto.
  ['long push back', 'retroceso largo'], ['short push back', 'retroceso corto'], ['long pushback', 'retroceso largo'], ['short pushback', 'retroceso corto'],
  // «make a long push» (sin «back») y lo que entiende el micrófono.
  for (final (oidos, orden) in const [
    (['long', 'longer', 'lung', 'along'], 'retroceso largo'),
    (['short', 'shorter'], 'retroceso corto'),
  ])
    for (final o in oidos)
      for (final p in const ['pushed back', 'pushed', 'push', 'bush']) ['$o $p', orden],
  ['push back', 'retroceso'], ['pus bac', 'retroceso'], ['pusbac', 'retroceso'], ['puch back', 'retroceso'],
  ['start up', 'encendido'], ['puesta en marcha', 'encendido'],
  ['ida al aire', 'frustrada'], ['ida al ire', 'frustrada'], ['vida al aire', 'frustrada'], ['idea al aire', 'frustrada'], ['haga motor y al aire', 'frustrada'], ['motor y al aire', 'frustrada'],
  ['go around', 'frustrada'], ['aproximacion frustrada', 'frustrada'], ['al aire', 'frustrada'],
  ['line up', 'alinear'], ['lain ap', 'alinear'], ['line up and wait', 'alinear'],
  ['hold position', 'mantenga posicion'], ['hold short', 'mantenga fuera'],
  ['back track', 'backtrack'], ['bac trac', 'backtrack'], ['bak trak', 'backtrack'], ['bac track', 'backtrack'], ['bag track', 'backtrack'], ['bad track', 'backtrack'],
  ['take off', 'despegar'], ['teik of', 'despegar'], ['take of', 'despegar'], ['take de', 'despegar'], ['teik off', 'despegar'], ['teik de', 'despegar'],
  ['tey cof', 'despegar'], ['tei cof', 'despegar'], ['tech off', 'despegar'], ['tek off', 'despegar'], ['tek of', 'despegar'], ['tey of', 'despegar'], ['tey off', 'despegar'],
  ['tey kof', 'despegar'], ['teik ofe', 'despegar'], ['take ofe', 'despegar'], ['clear four', 'autorizado para'], ['run way', 'pista'], ['ron wey', 'pista'], ['ran way', 'pista'],
  ['cleared to land', 'autorizado aterrizar'],
  ['rodaje en posicion', 'alinear'], ['ruede a posicion y mantenga', 'alinear y mantenga'], ['ruede en posicion', 'alinear'], ['ruede a posicion y', 'alinear y'],
  ['entre a pista', 'alinear'], ['ingrese a pista', 'alinear'], ['entre y mantenga', 'alinear y mantenga'], ['ingrese y mantenga', 'alinear y mantenga'],
  ['en frente', 'enfrente'], ['al frente', 'enfrente'], ['de frente', 'enfrente'], ['in front', 'enfrente'],
  ['holding point', 'puntoespera'], ['holding position', 'puntoespera'],
  ['via the pista', 'porpista'], ['via la pista', 'porpista'],
  ['punto de espera', 'puntoespera'], ['punto espera', 'puntoespera'], ['puntos de espera', 'puntoespera'],
  ['corta final', 'final'],
  ['mantenga fuera', 'mantengafuera'], ['mantenga corto', 'mantengafuera'], ['mantenga antes', 'mantengafuera'],
  ['ruede on la pista', 'ruede porpista'], ['ruede down la pista', 'ruede porpista'], ['ruede along la pista', 'ruede porpista'], ['ruede en la pista', 'ruede porpista'], ['ruede sobre la pista', 'ruede porpista'],
  ['rodaje via pista', 'ruede porpista'], ['ruede via pista', 'ruede porpista'],
  ['por la pista', 'porpista'], ['por pista', 'porpista'], ['sobre la pista', 'porpista'], ['via pista', 'porpista'], ['via la pista', 'porpista'],
  ['a la vista', 'vista'], ['in sight', 'vista'],
  ['cara al norte', 'caranorte'], ['cara norte', 'caranorte'], ['cara hacia el norte', 'caranorte'], ['cara a norte', 'caranorte'], ['hacia el norte', 'caranorte'], ['al norte', 'caranorte'],
  ['cara al sur', 'carasur'], ['cara sur', 'carasur'], ['cara hacia el sur', 'carasur'], ['cara a sur', 'carasur'], ['hacia el sur', 'carasur'], ['al sur', 'carasur'],
  ['media giro', 'giro 180'], ['ciento ochenta', '180'], ['uno ocho cero', '180'], ['1 8 0', '180'],
  // «Make 180 degrees turn at foxtrot» y lo que entiende el micrófono.
  ['one hundred and eighty', '180'], ['one hundred eighty', '180'], ['a hundred and eighty', '180'], ['a hundred eighty', '180'],
  ['hundred eighty', '180'], ['one eighty', '180'], ['one eight zero', '180'], ['wan eighty', '180'], ['won eighty', '180'], ['1 eighty', '180'],
  ['180 degree', '180'], ['180 degrees', '180'], ['180 degress', '180'], ['180 grados', '180'], ['u turn', 'giro 180'],
  ['fox trot', 'foxtrot'], ['fox trop', 'foxtrot'],
  ['q n h', 'qnh'], ['cu ene hache', 'qnh'], ['qu ene hache', 'qnh'], ['kiu en eich', 'qnh'], ['q en h', 'qnh'], ['k n h', 'qnh'],
];

String _numeros(List<String> t) {
  final out = <String>[];
  var i = 0;
  int? sub100(int j, void Function(int) avanzar) {
    // Lee un valor menor de 100 que empieza en j.
    if (j >= t.length) return null;
    final w = t[j];
    if (_especiales.containsKey(w)) {
      avanzar(1);
      return _especiales[w];
    }
    if (_decenas.containsKey(w)) {
      var v = _decenas[w]!;
      if (j + 2 < t.length && t[j + 1] == 'y' && _unidades.containsKey(t[j + 2]) && _unidades[t[j + 2]]! > 0) {
        v += _unidades[t[j + 2]]!;
        avanzar(3);
      } else {
        avanzar(1);
      }
      return v;
    }
    return null;
  }

  while (i < t.length) {
    final w = t[i];
    var usado = 0;
    void av(int n) => usado += n;
    if (w == 'mil' || (_unidades.containsKey(w) && i + 1 < t.length && t[i + 1] == 'mil' && _unidades[w]! > 0)) {
      var v = 1000;
      if (w != 'mil') {
        v = _unidades[w]! * 1000;
        usado = 2;
      } else {
        usado = 1;
      }
      if (i + usado < t.length && _centenas.containsKey(t[i + usado])) {
        v += _centenas[t[i + usado]]!;
        usado++;
      }
      final s = sub100(i + usado, av);
      if (s != null) {
        v += s;
      } else if (i + usado < t.length && _unidades.containsKey(t[i + usado]) && _unidades[t[i + usado]]! > 0) {
        v += _unidades[t[i + usado]]!;
        usado++;
      }
      out.add('$v');
      i += usado;
      continue;
    }
    if (_centenas.containsKey(w)) {
      var v = _centenas[w]!;
      usado = 1;
      final s = sub100(i + 1, av);
      if (s != null) {
        v += s;
      } else if (i + 1 < t.length && _unidades.containsKey(t[i + 1]) && _unidades[t[i + 1]]! > 0) {
        v += _unidades[t[i + 1]]!;
        usado++;
      }
      out.add('$v');
      i += usado;
      continue;
    }
    final s = sub100(i, av);
    if (s != null) {
      out.add('$s');
      i += usado;
      continue;
    }
    if (_unidades.containsKey(w) && w != 'un' && w != 'una') {
      out.add('${_unidades[w]}');
      i++;
      continue;
    }
    out.add(w);
    i++;
  }
  return out.join(' ');
}

/// Minúsculas, sin tildes ni signos, números en cifras y palabras corregidas.
String normalizar(String texto) {
  var s = texto.toLowerCase();
  final sb = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    sb.write(_tildes[c] ?? c);
  }
  s = sb.toString();
  // Tipos de avión («B738», «Airbus 320»): no son números de vuelo.
  s = s.replaceAll(RegExp(r'\b(boeing|airbus|embraer|b|a|e)[ -]?(7[0-9]{2}|3[0-9]{2}|38m|20n|21n|19[05]|17[05]|75l)( ?max)?\b'), ' tipoavion ');
  // "119.3" y "119,3" son frecuencias: se quedan como palabras sueltas.
  s = s.replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');
  s = s.replaceAllMapped(RegExp(r'([a-z])(\d)'), (m) => '${m[1]} ${m[2]}');
  s = s.replaceAllMapped(RegExp(r'(\d)([a-z])'), (m) => '${m[1]} ${m[2]}');
  var palabras = s.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  s = ' ${palabras.join(' ')} ';
  for (final u in _uniones) {
    s = s.replaceAll(' ${u[0]} ', ' ${u[1]} ');
  }
  palabras = s.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).map(_corregir).toList();
  s = ' ${palabras.join(' ')} ';
  for (final u in _uniones) {
    s = s.replaceAll(' ${u[0]} ', ' ${u[1]} ');
  }
  palabras = s.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  return _numeros(palabras);
}

/// Minúsculas, sin tildes ni signos y los números dichos en palabras en
/// cifras («trescientos treinta» -> «330»), sin corregir palabras: para
/// textos con letras del alfabeto y nombres de puntos (autorizaciones).
List<String> palabrasConCifras(String texto) {
  final sb = StringBuffer();
  for (final r in texto.toLowerCase().runes) {
    final c = String.fromCharCode(r);
    sb.write(_tildes[c] ?? c);
  }
  var s = sb.toString().replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');
  s = s.replaceAllMapped(RegExp(r'([a-z])(\d)'), (m) => '${m[1]} ${m[2]}');
  s = s.replaceAllMapped(RegExp(r'(\d)([a-z])'), (m) => '${m[1]} ${m[2]}');
  final palabras = s.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  final r = _numeros(palabras);
  return r.isEmpty ? <String>[] : r.split(' ');
}

/// Distancia de edición entre dos palabras (se corta pasado [tope]).
int distanciaPalabras(String a, String b, int tope) => _levenshtein(a, b, tope);

bool _esNumero(String p) => RegExp(r'^\d+$').hasMatch(p);

class _Hallazgo {
  final Aerolinea aerolinea;
  final int ini; // índice donde empieza el alias
  final String numero; // cifras que le siguen
  final int finNumero;
  _Hallazgo(this.aerolinea, this.ini, this.numero, this.finNumero);
}

/// Interpreta la frase. [activos] son los indicativos en juego (p. ej. JBU1164).
Orden interpretar(String texto, Iterable<String> activos) {
  final norm = normalizar(texto);
  final t = norm.isEmpty ? <String>[] : norm.split(' ');
  // El viento («viento 180 grados 10 nudos») no es parte de la instrucción.
  for (var i = 0; i < t.length; i++) {
    if (t[i] != 'viento') continue;
    var j = i + 1;
    while (j < t.length && (_esNumero(t[j]) || const {'grados', 'nudos', 'con', 'de', 'a', 'en', 'calma', 'rafagas', 'los', 'del'}.contains(t[j]))) {
      j++;
    }
    t.removeRange(i, j);
    i--;
  }
  // El QNH («QNH 2995», «QNH 29.95») tampoco: se guarda aparte.
  int? qnh;
  for (var i = 0; i < t.length; i++) {
    if (t[i] != 'qnh') continue;
    var j = i + 1;
    final cifras = StringBuffer();
    while (j < t.length && cifras.length < 4 && (RegExp(r'^[\d.,]+$').hasMatch(t[j]) || const {'point', 'decimal', 'punto', 'de'}.contains(t[j]))) {
      cifras.write(t[j].replaceAll(RegExp(r'[^\d]'), ''));
      j++;
    }
    final c = cifras.toString();
    if (c.length == 4) qnh = int.parse(c);
    t.removeRange(i, j);
    i--;
  }
  final usados = List<bool>.filled(t.length, false);

  // ---- Indicativo ----
  final hallazgos = <_Hallazgo>[];
  for (final a in aerolineas) {
    for (final al in a.alias) {
      final partes = al.split(' ');
      for (var i = 0; i + partes.length <= t.length; i++) {
        var ok = true;
        for (var k = 0; k < partes.length; k++) {
          if (t[i + k] != partes[k]) {
            ok = false;
            break;
          }
        }
        if (!ok) continue;
        var j = i + partes.length;
        // "delta" seguido de número es Delta; sin número es la calle.
        final num = StringBuffer();
        while (j < t.length && _esNumero(t[j]) && num.length + t[j].length <= 4) {
          num.write(t[j]);
          j++;
        }
        hallazgos.add(_Hallazgo(a, i, num.toString(), j));
      }
    }
  }
  String numeroTras(int j0, void Function(int) fin) {
    final num = StringBuffer();
    var j = j0;
    while (j < t.length && _esNumero(t[j]) && num.length + t[j].length <= 4) {
      num.write(t[j]);
      j++;
    }
    fin(j);
    return num.toString();
  }

  // Designador OACI deletreado: «alfa alfa lima 119».
  for (var i = 0; i + 2 < t.length; i++) {
    final l0 = _alfabeto[t[i]], l1 = _alfabeto[t[i + 1]], l2 = _alfabeto[t[i + 2]];
    if (l0 == null || l1 == null || l2 == null) continue;
    final al = aerolineaPorCodigo('$l0$l1$l2');
    if (al == null) continue;
    var fin = i + 3;
    final n = numeroTras(i + 3, (j) => fin = j);
    hallazgos.insert(0, _Hallazgo(al, i, n, fin));
  }
  // Alias aprendidos en este dispositivo.
  aprendizaje.alias.forEach((frase, codigo) {
    final al = aerolineaPorCodigo(codigo);
    if (al == null) return;
    final partes = frase.split(' ');
    for (var i = 0; i + partes.length <= t.length; i++) {
      var ok = true;
      for (var k = 0; k < partes.length; k++) {
        if (t[i + k] != partes[k]) ok = false;
      }
      if (!ok) continue;
      var fin = i + partes.length;
      final n = numeroTras(i + partes.length, (j) => fin = j);
      hallazgos.add(_Hallazgo(al, i, n, fin));
    }
  });

  String? indicativo;
  _Hallazgo? usado;
  var soloNumero = false;
  var antesDelNumero = '';
  final lista = activos.toList();
  // 1) aerolínea + número exacto
  for (final h in hallazgos) {
    if (h.numero.isEmpty) continue;
    final cand = '${h.aerolinea.codigo}${h.numero}';
    // Si se nombra más de un avión, el destinatario es el primero dicho.
    if (lista.contains(cand) && (usado == null || h.ini < usado.ini)) {
      indicativo = cand;
      usado = h;
    }
  }
  // 2) aerolínea + número que empieza igual (el micro juntó cifras de más o de menos)
  if (indicativo == null) {
    for (final h in hallazgos) {
      if (h.numero.isEmpty) continue;
      final c = lista.where((x) => x.startsWith(h.aerolinea.codigo) && (x.substring(3).startsWith(h.numero) || h.numero.startsWith(x.substring(3)))).toList();
      if (c.length == 1) {
        indicativo = c.first;
        usado = h;
        break;
      }
    }
  }
  // 3) solo el número entre los activos
  if (indicativo == null) {
    for (var i = 0; i < t.length && indicativo == null; i++) {
      if (!_esNumero(t[i])) continue;
      if (i > 0 && (t[i - 1] == 'pista' || _palabrasPosicion.contains(t[i - 1]) || t[i - 1] == 'decimal' || t[i - 1] == 'salida' || t[i - 1] == 'giro' || t[i - 1] == 'contacte' || t[i - 1] == 'frecuencia' || (i + 1 < t.length && t[i + 1] == 'pies') || t[i] == '180')) continue;
      final num = StringBuffer();
      var j = i;
      while (j < t.length && _esNumero(t[j]) && num.length + t[j].length <= 4) {
        num.write(t[j]);
        j++;
        final c = lista.where((x) => x.substring(3) == num.toString()).toList();
        if (c.length == 1 && num.length >= 3) {
          indicativo = c.first;
          soloNumero = true;
          // Lo oído antes del número: quizá la aerolínea mal reconocida.
          final antes = <String>[];
          for (var k = i - 1; k >= 0 && k >= i - 2; k--) {
            if (_esNumero(t[k]) || _conocidas.contains(t[k]) && !aerolineas.any((al) => al.alias.contains(t[k]))) break;
            antes.insert(0, t[k]);
          }
          antesDelNumero = antes.join(' ');
          for (var k = i; k < j; k++) {
            usados[k] = true;
          }
          break;
        }
      }
    }
  }
  // 4) solo la aerolínea, si hay un único avión suyo activo
  if (indicativo == null) {
    for (final h in hallazgos) {
      if (h.aerolinea.codigo == 'DAL' && h.numero.isEmpty) continue; // «delta» suelto es la calle
      final c = lista.where((x) => x.startsWith(h.aerolinea.codigo)).toList();
      if (c.length == 1) {
        indicativo = c.first;
        usado = h;
        break;
      }
    }
  }
  if (usado != null) {
    for (var k = usado.ini; k < usado.finNumero && k < t.length; k++) {
      usados[k] = true;
    }
  }

  // ---- Pista ----
  String? pista;
  var porPista = false;
  final pistaIdx = <int>{};
  for (var i = 0; i < t.length; i++) {
    if (t[i] != 'pista' && t[i] != 'porpista') continue;
    if (t[i] == 'porpista') porPista = true;
    usados[i] = true;
    final num = StringBuffer();
    var j = i + 1;
    while (j < t.length && _esNumero(t[j]) && num.length + t[j].length <= 2) {
      num.write(t[j]);
      usados[j] = true;
      j++;
    }
    var n = num.toString();
    if (n.length == 1) n = '0$n';
    if (pistasValidas.contains(n)) {
      pista = n;
      pistaIdx.add(i);
    }
  }

  // ---- Posición ----
  String? posicion;
  var posIdx = -1;
  String? letraDe(String p) => _letraPosicion[p];
  for (var i = 0; i < t.length && posicion == null; i++) {
    if (usados[i]) continue;
    if (_palabrasPosicion.contains(t[i])) {
      var j = i + 1;
      while (j < t.length && (t[j] == 'numero' || t[j] == 'la' || t[j] == 'de' || t[j] == 'asignada')) {
        j++;
      }
      String? letra;
      if (j < t.length && letraDe(t[j]) != null && j + 1 < t.length && _esNumero(t[j + 1])) {
        letra = letraDe(t[j]);
        usados[j] = true;
        j++;
      }
      if (j < t.length && _esNumero(t[j])) {
        final num = StringBuffer(t[j]);
        usados[j] = true;
        if (t[j].length == 1 && j + 1 < t.length && _esNumero(t[j + 1]) && t[j + 1].length == 1) {
          num.write(t[j + 1]);
          usados[j + 1] = true;
        }
        posicion = '${letra ?? '?'}${int.parse(num.toString())}';
        usados[i] = true;
        posIdx = i;
      }
    }
  }
  if (posicion == null) {
    // Letra + número sin la palabra «posición»: «charlie 12», «papa 13».
    for (var i = 0; i + 1 < t.length; i++) {
      if (usados[i] || usados[i + 1]) continue;
      final l = _fonetico[t[i]] ?? (t[i] == 'pe' ? 'P' : (t[i] == 'ele' ? 'L' : null));
      if (l != null && (l == 'P' || l == 'L' || l == 'C') && _esNumero(t[i + 1])) {
        posicion = '$l${int.parse(t[i + 1])}';
        posIdx = i;
        usados[i] = true;
        usados[i + 1] = true;
        break;
      }
    }
  }

  // «Siga tránsito retrocedido desde P-16»: la posición es la del tránsito.
  String? sigueDesde;
  if (posicion != null && t.contains('siga')) {
    final desde = (posIdx > 0 && t[posIdx - 1] == 'desde') || (posIdx > 1 && t[posIdx - 2] == 'desde');
    if (desde || t.contains('retrocedido')) {
      sigueDesde = posicion;
      posicion = null;
    }
  }
  // «Como número 2 para la salida».
  int? numeroSalida;
  for (var i = 0; i + 1 < t.length; i++) {
    if (t[i] != 'numero' || !_esNumero(t[i + 1]) || usados[i + 1]) continue;
    if (i > 0 && _palabrasPosicion.contains(t[i - 1])) continue;
    numeroSalida = int.parse(t[i + 1]);
    usados[i + 1] = true;
    break;
  }

  // Altitud de la ida al aire: «3000 pies», «two thousand feet», «mantenga 2000».
  int? altitud;
  for (var i = 0; i < t.length; i++) {
    if (!_esNumero(t[i]) || usados[i]) continue;
    final v = int.parse(t[i]);
    if (v < 1000 || v > 9000 || v % 100 != 0) continue;
    final pies = i + 1 < t.length && t[i + 1] == 'pies';
    if (pies || t.contains('frustrada')) {
      altitud = v;
      usados[i] = true;
      break;
    }
  }

  // ---- Ruta: calles y pista en el orden dictado ----
  final ruta = <String>[];
  String? esperaEn;
  var vioVia = false;
  var idxPE = -100;
  bool relleno(int desde, int hasta) {
    for (var k = desde; k < hasta; k++) {
      if (!(const {'de', 'la', 'del', 'a', 'el', 'calle', 'en'}.contains(t[k]) || _fonetico.containsKey(t[k]))) return false;
    }
    return true;
  }

  void agrega(String x) {
    if (ruta.isEmpty || ruta.last != x) ruta.add(x);
  }

  for (var i = 0; i < t.length; i++) {
    if (t[i] == 'puntoespera') {
      idxPE = i;
      continue;
    }
    if (t[i] == 'via' || t[i] == 'por') vioVia = true;
    if (t[i] == 'porpista') {
      vioVia = true;
      agrega('RWY');
      continue;
    }
    if (t[i] == 'pista') {
      if (!pistaIdx.contains(i)) continue;
      final cercaPE = i - idxPE <= 4 && relleno(idxPE + 1, i);
      if (!cercaPE && vioVia) agrega('RWY');
      continue;
    }
    if (usados[i]) continue;
    var l = _fonetico[t[i]];
    if (l == null && i > 0 && (t[i - 1] == 'via' || t[i - 1] == 'calle' || t[i - 1] == 'por') && t[i].length == 1 && callesExistentes.contains(t[i].toUpperCase())) {
      l = t[i].toUpperCase();
    }
    if (l == null || !callesExistentes.contains(l)) continue;
    usados[i] = true;
    if (esperaEn == null && i - idxPE <= 3 && relleno(idxPE + 1, i)) {
      esperaEn = l; // «punto de espera alfa»
      continue;
    }
    agrega(l);
  }
  final calles = <String>[];
  for (final x in ruta) {
    if (x != 'RWY' && (calles.isEmpty || calles.last != x)) calles.add(x);
  }
  if (ruta.contains('RWY')) porPista = true;
  String? retro;
  if (t.contains('retroceso') && t.contains('largo')) retro = 'L';
  if (t.contains('retroceso') && t.contains('corto')) retro = 'C';
  String? cara;
  if (t.contains('caranorte')) cara = 'N';
  if (t.contains('carasur')) cara = 'S';

  // ---- Claves ----
  final claves = <Clave>{};
  bool hay(String p) => t.contains(p);
  if (hay('retroceso')) claves.add(Clave.retroceso);
  if (hay('encendido')) claves.add(Clave.encendido);
  if (hay('aterrizar')) claves.add(Clave.aterrizar);
  if (hay('despegar')) claves.add(Clave.despegar);
  if (hay('aproximacion')) claves.add(Clave.aproximacion);
  if (hay('autorizado') || hay('aprobado')) claves.add(Clave.autorizado);
  if (hay('continue')) claves.add(Clave.continuar);
  if (hay('ruede')) claves.add(Clave.rodar);
  if (hay('transito')) claves.add(Clave.transito);
  if (hay('vista')) claves.add(Clave.vista);
  if (hay('detras')) claves.add(Clave.detras);
  if (hay('alinear')) claves.add(Clave.alinear);
  // «Ruede a posición … mantenga» mal oído (sin número de posición) sigue
  // siendo rodar a posición y mantener en la pista.
  if (!claves.contains(Clave.alinear) && posicion == null && hay('posicion') && hay('mantenga') && (hay('ruede') || hay('detras'))) {
    claves.add(Clave.alinear);
    claves.remove(Clave.rodar);
  }
  if (hay('rampa') || hay('plataforma')) claves.add(Clave.rampa);
  if (hay('puntoespera')) claves.add(Clave.puntoEspera);
  if (hay('mantenga')) claves.add(Clave.mantener);
  if (hay('final')) claves.add(Clave.finalCorta);
  if (hay('abandonar')) claves.add(Clave.abandonar);
  if (hay('frustrada')) claves.add(Clave.idaAlAire);
  if (hay('contacte')) claves.add(Clave.contacte);
  if (hay('cruce')) claves.add(Clave.cruce);
  if (hay('mantengafuera')) claves.add(Clave.mantengaFuera);
  if (hay('backtrack')) claves.add(Clave.backtrack);
  if (porPista) claves.add(Clave.porPista);
  if (hay('giro') && (hay('180') || hay('media'))) claves.add(Clave.giro180);
  if (hay('expedite')) claves.add(Clave.expedite);
  if (hay('siga')) claves.add(Clave.siga);
  // «ALL191 confirm, ready for departure? traffic 10 miles final» / «confirme
  // listo para despegue, tránsito a 10 millas en final»: es una pregunta, no
  // la autorización de despegue (salvo que también diga «autorizado»).
  if ((hay('ready') || hay('listo') || hay('listos')) && (hay('salida') || hay('despegar')) && !hay('autorizado')) {
    claves.add(Clave.listoDespegue);
    claves.remove(Clave.despegar);
  }

  // Retroceso condicionado: «luego del tránsito… retroceso aprobado».
  var tras = 0;
  if (claves.contains(Clave.retroceso) && (hay('transito') || hay('detras')) && (hay('luego') || hay('despues') || hay('after') || hay('detras') || hay('cuando') || hay('pase') || hay('pasen'))) {
    tras = 1;
    for (var i = 0; i < t.length; i++) {
      if (t[i] == 'segundo') tras = max(tras, 2);
      if (t[i] == 'tercero' || t[i] == 'tercer') tras = max(tras, 3);
      if ((t[i] == '2' || t[i] == '3') && i + 1 < t.length && t[i + 1] == 'transito') tras = max(tras, int.parse(t[i]));
    }
  }

  return Orden(
    texto: texto,
    normalizado: norm,
    indicativo: indicativo,
    claves: claves,
    calles: calles,
    pista: pista,
    posicion: posicion,
    ruta: ruta,
    esperaEn: esperaEn,
    cara: cara,
    retroceso: retro,
    soloNumero: soloNumero,
    trasTransitos: tras,
    recibido: hay('recibido'),
    antesDelNumero: antesDelNumero,
    sigueDesde: sigueDesde,
    numeroSalida: numeroSalida,
    ingles: esIngles(texto),
    altitud: altitud,
    qnh: qnh,
  );
}

const Set<String> _palabrasIngles = {
  'runway', 'taxi', 'cleared', 'vacate', 'welcome', 'follow', 'holding', 'approved', 'line', 'up', 'takeoff', 'traffic', 'behind', 'hold', 'wait',
  'ahead', 'number', 'position', 'land', 'contact', 'departure', 'push', 'back', 'start', 'short', 'approach', 'go', 'around', 'sight', 'in',
  'turn', 'at', 'present', 'ramp', 'give', 'way', 'then', 'to', 'and', 'the', 'for', 'of', 'from', 'after', 'second', 'facing', 'north', 'south',
  'long', 'wind', 'knots', 'due', 'heading', 'feet', 'thousand', 'miles', 'climb', 'maintain', 'confirm', 'ready', 'affirm', 'negative', 'you', 'your', 'do', 'have', 'on', 'via', 'continue', 'pushed', 'point', 'good', 'day', 'roger', 'copied',
  'ranway', 'ronwey', 'runwey', 'ronway', 'ranwey', 'klir', 'clir', 'clear', 'teikof', 'teikoff', 'takeof', 'tekoff', 'off', 'degrees', 'degress',
};
const Set<String> _palabrasEspanol = {
  'pista', 'autorizado', 'autorizada', 'aterrizar', 'despegar', 'despegue', 'ruede', 'rodar', 'rodando', 'rodaje', 'retroceso', 'encendido', 'aprobado',
  'mantenga', 'abandone', 'abandonar', 'alinee', 'posicion', 'punto', 'espera', 'contacte', 'salida', 'viento', 'nudos', 'detras', 'transito', 'giro',
  'presente', 'siga', 'ceda', 'paso', 'rampa', 'fuera', 'luego', 'del', 'de', 'la', 'el', 'y', 'a', 'al', 'por', 'con', 'su', 'en', 'vista', 'tiene',
  'bienvenido', 'numero', 'continue', 'aproximacion', 'efectue', 'prevea', 'cara', 'norte', 'sur', 'largo', 'corto', 'segundo', 'tras', 'frustrada',
  'aire', 'ida', 'confirme', 'listo', 'afirmativo', 'negativo', 'buenas', 'tardes', 'noches', 'hasta', 'via', 'recibido', 'copiado',
};

/// En qué idioma habló la torre: 'en', 'es', o null si no se sabe (cuentan
/// las palabras propias de cada idioma; «vía» y «continue» valen en los dos).
String? idiomaDe(String texto) {
  var t = texto.toLowerCase();
  _tildes.forEach((k, v) => t = t.replaceAll(k, v));
  final palabras = t.split(RegExp(r'[^a-z]+')).where((p) => p.isNotEmpty).toList();
  var en = 0, es = 0;
  for (final p in palabras) {
    final ingles = _palabrasIngles.contains(p), espanol = _palabrasEspanol.contains(p);
    if (ingles && espanol) continue;
    if (ingles) en++;
    if (espanol) es++;
  }
  if (en == es) return null;
  return en > es ? 'en' : 'es';
}

const Set<String> _marcasIngles = {
  'runway', 'taxi', 'cleared', 'vacate', 'welcome', 'follow', 'holding', 'approved', 'line', 'takeoff', 'traffic', 'behind', 'hold', 'wait', 'ahead', 'number', 'position', 'land',
  'heading', 'feet', 'thousand', 'around', 'due', 'maintain',
};

/// ¿La frase se dijo en inglés? («line up and wait runway 36 via delta»).
bool esIngles(String texto) {
  final palabras = texto.toLowerCase().split(RegExp(r'[^a-z]+'));
  return palabras.where(_marcasIngles.contains).isNotEmpty;
}

// ---------------------------------------------------------------------------
// Cómo se dicen las cosas (para las voces de los pilotos)
// ---------------------------------------------------------------------------

const Map<String, String> _letraHablada = {
  'A': 'alfa', 'B': 'bravo', 'C': 'charlie', 'D': 'delta', 'E': 'eco', 'F': 'foxtrot', 'G': 'golf', 'H': 'hotel', 'L': 'lima', 'P': 'papa',
};

String calleHablada(String c) => _letraHablada[c] ?? c;

/// «P13» -> «papa 13».
String posicionHablada(String p) => p.isEmpty ? 'sin asignar' : '${_letraHablada[p[0]] ?? p[0]} ${p.substring(1)}';

/// «P13» -> «P-13».
String posicionEscrita(String p) => p.isEmpty ? 'sin asignar' : '${p[0]}-${p.substring(1)}';

/// «18» -> «uno ocho».
String pistaHablada(String p) {
  const d = ['cero', 'uno', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', 'ocho', 'nueve'];
  return p.split('').map((c) => d[int.parse(c)]).join(' ');
}

/// Número de vuelo dicho cifra por cifra: 1582 -> «uno cinco ocho dos».
String numeroHablado(String n) {
  const cifras = ['cero', 'uno', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', 'ocho', 'nueve'];
  return [for (final c in n.split('')) int.tryParse(c) == null ? c : cifras[int.parse(c)]].join(' ');
}

/// «JBU1164» -> «JetBlue uno uno seis cuatro».
String indicativoHablado(String id) {
  final a = aerolineaPorCodigo(id.substring(0, 3));
  return '${a?.nombre ?? id.substring(0, 3)} ${numeroHablado(id.substring(3))}';
}

const List<String> _cifrasEn = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'niner'];
const Map<String, String> _letrasEn = {
  'A': 'alfa', 'B': 'bravo', 'C': 'charlie', 'D': 'delta', 'E': 'echo', 'F': 'foxtrot', 'G': 'golf', 'H': 'hotel', 'L': 'lima', 'P': 'papa',
};

/// Cómo lee la voz inglesa una frase escrita: números cifra por cifra
/// («runway one eight», «JetBlue one one six four»), «three thousand»,
/// «one one niner decimal three» y «P-13» como «papa one three».
String habladoIngles(String texto) {
  String cifras(String n) => [for (final c in n.split('')) _cifrasEn[int.parse(c)]].join(' ');
  var t = texto.replaceAllMapped(RegExp(r'\b([ABCDEFGHLP])-(\d+)'), (m) => '${_letrasEn[m[1]]} ${m[2]}');
  t = t.replaceAllMapped(RegExp(r'(\d+)\.(\d+)'), (m) => '${cifras(m[1]!)} decimal ${cifras(m[2]!)}');
  return t.replaceAllMapped(RegExp(r'\d+'), (m) {
    final n = m[0]!;
    if (n.length == 4 && n.endsWith('000')) return '${_cifrasEn[int.parse(n[0])]} thousand';
    return cifras(n);
  });
}

/// «JBU1164» -> «JetBlue 1164».
String indicativoEscrito(String id) {
  final a = aerolineaPorCodigo(id.substring(0, 3));
  return '${a?.nombre ?? id.substring(0, 3)} ${id.substring(3)}';
}

/// true si la frase que arregló el intérprete pregunta «¿tiene el tránsito a
/// la vista?» y el controlador no dijo nada de eso: «confirm ready for
/// departure? traffic 10 miles final» o una autorización de despegue no son
/// esa pregunta, aunque mencionen el tránsito en final.
bool inventaVista(String oido, String corregida) {
  final o = ' ${normalizar(oido)} ';
  final dijo = o.contains('vista') || o.contains('sight') || o.contains(' site') || o.contains('visual') || o.contains(' ve ');
  return !dijo && interpretar(corregida, const <String>[]).tiene(Clave.vista);
}
