// Ejercicio de autorizaciones ATC (pedido de wellington, 2026-12-17).
//
// Como si la pista en uso fuera la 36. Cada tránsito trae su tirilla de papel,
// como las reales de la torre, y cada ronda usa las seis SID 5L (IPSIX, OVUNA,
// SERTI, BACES, NUBIX, TIBEK), una por tránsito. El estudiante dice seis
// autorizaciones, tres en español y tres en inglés, con este formato (pedido
// de wellington, 2026-12-28):
//
//   COPA 464 AUTORIZADO A MIKE PAPA TANGO OSCAR VÍA SERTI 5 LIMA TRANSICIÓN
//   PALAS, RUTA PLAN DE VUELO, ASCIENDA VÍA LA SALIDA A NIVEL DE VUELO 380,
//   CÓDIGO 4025, FRECUENCIA DE SALIDA 124 DECIMAL 3
//
//   COPA 464 CLEARED TO MIKE PAPA TANGO OSCAR VIA SERTI 5 LIMA, TRANSITION
//   PALAS, FLIGHT PLAN ROUTE, CLIMB VIA THE SID TO FLIGHT LEVEL 380, SQUAWK
//   4025, DEPARTURE FREQUENCY 124 DECIMAL 3
//
// Con Control Santo Domingo (124.3) se autoriza al nivel de la tirilla; con
// Aproximación (119.3), a 15 000 pies. Dos casos especiales (2026-12-28): si
// la tirilla pide menos de 15 000 pies se da ese nivel, y por LERED Control
// no autoriza por encima del 260.
//
// Apartado de salidas no estandarizadas (2026-12-29): la tirilla no trae SID
// (CDO UT20 POKAK DCT…) y se autoriza directo al punto de salida:
//
//   DOMINICAN 3260 AUTORIZADO A SIERRA ALFA ECO ZULU VÍA DIRECTO POKAK, RUTA
//   PLAN DE VUELO, ASCIENDA A NIVEL DE VUELO 360. DESPUÉS DE LA SALIDA MANTENGA
//   RUMBO DE PISTA, ASCIENDA 3000 PIES HASTA 10 MILLAS DME. CÓDIGO 4061,
//   FRECUENCIA DE SALIDA 124 DECIMAL 3
//
//   DOMINICAN 3260 CLEARED TO SIERRA ALFA ECHO ZULU VIA DIRECT POKAK, FLIGHT
//   PLAN ROUTE, CLIMB TO FLIGHT LEVEL 360. AFTER DEPARTURE MAINTAIN RUNWAY
//   HEADING, CLIMB 3000 FEET UNTIL 10 DME. SQUAWK 4061, DEPARTURE FREQUENCY
//   124 DECIMAL 3 El turno libre no lleva tirilla aquí y
// conserva el formato anterior (sin transición, «as filed»).
//
// La revisión es local (palabra por palabra, tolerante a los errores comunes
// del reconocedor). Si algo no aparece y hay servidor, Haiku lee lo que se
// oyó por si fue el reconocedor el que lo escribió mal.

import 'dart:math';

import 'fraseologia.dart';
import 'motor_torre.dart' show Tira, tipoPorAerolinea;
import 'salidas_sid.dart';

/// Ciudad de cada destino (para la llamada del piloto).
const Map<String, String> ciudadDestino = {
  'MPTO': 'Tocumen', 'SKBO': 'Bogotá', 'SKRG': 'Medellín', 'SPJC': 'Lima', 'SEQM': 'Quito', 'MMMX': 'México',
  'MGGT': 'Guatemala', 'MROC': 'San José', 'MKJP': 'Kingston', 'TNCC': 'Curazao', 'TNCA': 'Aruba', 'TNCM': 'San Martín',
  'TJSJ': 'San Juan', 'KJFK': 'New York', 'KEWR': 'Newark', 'KBOS': 'Boston', 'KPHL': 'Philadelphia', 'KMIA': 'Miami',
  'KFLL': 'Fort Lauderdale', 'KMCO': 'Orlando', 'KATL': 'Atlanta', 'KCLT': 'Charlotte', 'KIAD': 'Washington',
  'KSDF': 'Louisville', 'KMEM': 'Memphis', 'LEMD': 'Madrid', 'MMSM': 'Santa Lucía', 'SAEZ': 'Buenos Aires',
};

/// Nombres con que también se puede decir cada destino, en vez de deletrearlo
/// (pedido de wellington, 2026-12-28): ciudad, país o aeropuerto, y cómo los
/// escribe a veces el reconocedor. En minúsculas y sin tildes.
const Map<String, List<String>> nombresDestino = {
  'MPTO': ['tocumen', 'panama', 'panama city', 'tucumen'],
  'SKBO': ['bogota', 'el dorado'],
  'SKRG': ['medellin', 'rionegro', 'rio negro'],
  'SPJC': ['lima', 'jorge chavez'],
  'SEQM': ['quito'],
  'MMMX': ['mexico', 'ciudad de mexico', 'mexico city', 'benito juarez'],
  'MMSM': ['santa lucia', 'felipe angeles'],
  'MGGT': ['guatemala', 'la aurora'],
  'MROC': ['san jose', 'costa rica', 'juan santamaria'],
  'MKJP': ['kingston', 'jamaica'],
  'TNCC': ['curazao', 'curacao', 'curasao'],
  'TNCA': ['aruba'],
  'TNCM': ['san martin', 'saint martin', 'saint maarten', 'st maarten', 'st martin', 'sint maarten', 'san marten'],
  'TJSJ': ['san juan', 'puerto rico'],
  'KJFK': ['new york', 'nueva york', 'kennedy', 'jfk'],
  'KEWR': ['newark', 'new ark', 'nuark', 'niuark', 'neuark'],
  'KBOS': ['boston'],
  'KPHL': ['philadelphia', 'filadelfia'],
  'KMIA': ['miami', 'mayami'],
  'KFLL': ['fort lauderdale', 'for lauderdale', 'fort loderdale'],
  'KMCO': ['orlando'],
  'KATL': ['atlanta'],
  'KCLT': ['charlotte', 'charlot'],
  'KIAD': ['washington', 'dulles'],
  'KSDF': ['louisville', 'luisville'],
  'KMEM': ['memphis', 'menfis'],
  'LEMD': ['madrid', 'barajas'],
  'SAEZ': ['buenos aires', 'ezeiza', 'argentina'],
};

/// Aerolíneas del ejercicio por idioma (de la lista del simulador).
const List<String> aerolineasEspanol = ['CMP', 'AVA', 'SHH', 'RPB', 'IBE', 'AEA'];
const List<String> aerolineasIngles = ['JBU', 'AAL', 'DAL', 'UAL', 'NKS', 'FFT', 'DWI', 'UPS', 'FDX', 'AJT'];

/// Frecuencias de salida que se reparten (las dos de los ejemplos de wellington).
const List<String> frecuenciasSalida = ['119.3', '124.3'];

const List<String> _cifrasEs = ['cero', 'uno', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', 'ocho', 'nueve'];
const List<String> _cifrasEn = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'niner'];

/// Alfabeto aeronáutico (OACI).
const Map<String, String> alfabetoOaci = {
  'A': 'Alfa', 'B': 'Bravo', 'C': 'Charlie', 'D': 'Delta', 'E': 'Echo', 'F': 'Foxtrot', 'G': 'Golf', 'H': 'Hotel',
  'I': 'India', 'J': 'Juliett', 'K': 'Kilo', 'L': 'Lima', 'M': 'Mike', 'N': 'November', 'O': 'Oscar', 'P': 'Papa',
  'Q': 'Quebec', 'R': 'Romeo', 'S': 'Sierra', 'T': 'Tango', 'U': 'Uniform', 'V': 'Victor', 'W': 'Whiskey', 'X': 'X-ray',
  'Y': 'Yankee', 'Z': 'Zulu',
};

String cifrasDichas(String n, bool ingles) => [
      for (final c in n.split(''))
        if (c == '.') 'decimal' else if (int.tryParse(c) != null) (ingles ? _cifrasEn : _cifrasEs)[int.parse(c)]
    ].join(' ');

String letrasOaci(String icao) => [for (final c in icao.split('')) alfabetoOaci[c] ?? c].join(' ');

/// «IPSIX5L» -> «IPSIX 5 Lima».
String sidEscrita(String sid) {
  final m = RegExp(r'^([A-Z]+)(\d)([A-Z])$').firstMatch(sid);
  if (m == null) return sid;
  return '${m[1]} ${m[2]} ${alfabetoOaci[m[3]] ?? m[3]}';
}

/// «IPSIX5L» -> «IPSIX cinco Lima» / «IPSIX five Lima».
String _sidHablada(String sid, bool ingles) {
  final m = RegExp(r'^([A-Z]+)(\d)([A-Z])$').firstMatch(sid);
  if (m == null) return sid;
  return '${m[1]} ${cifrasDichas(m[2]!, ingles)} ${alfabetoOaci[m[3]] ?? m[3]}';
}

/// Punto como se pronuncia (MALVN -> Malvin).
String _puntoHablado(String p) => p == 'MALVN' ? 'Malvin' : '${p[0]}${p.substring(1).toLowerCase()}';

/// Lo que va impreso en la tirilla de papel, además de lo que ya trae la
/// [Autorizacion].
class TirillaSalida {
  final String fijo; // punto de transición (PALAS)
  final String ruta; // SERTI5L SERTI DCT PALAS UM597…
  final String nivel; // el solicitado (380), aunque Aproximación autorice a 15 000 pies
  final String hora; // ETD
  final String velocidad;
  final String matricula;
  final String fecha; // AAMMDD
  final String reglas; // S: regular, N: no regular
  const TirillaSalida({
    required this.fijo,
    required this.ruta,
    required this.nivel,
    required this.hora,
    required this.velocidad,
    required this.matricula,
    required this.fecha,
    this.reglas = 'S',
  });
}

/// Con quién se practica: mezcladas (lo normal) o solo una.
enum Dependencia { aleatoria, aproximacion, control }

/// Nivel que se autoriza para lo que pide la tirilla, según la dependencia.
String nivelAutorizadoPara({required String solicitado, required String fijo, required bool aproximacion}) {
  final n = int.parse(solicitado);
  if (aproximacion) return n < 150 ? solicitado : '150';
  return fijo == 'LERED' && n > 260 ? '260' : solicitado;
}

/// Un tránsito que pide su autorización.
class Autorizacion {
  final String aerolinea; // código OACI (CMP)
  final String numero; // 242
  final String tipo;
  final String destino; // MPTO
  final String sid; // IPSIX5L
  final String nivel; // 330
  final String codigo; // 4021
  final String frecuencia; // 124.3
  /// Idioma en que se da (null: el de la aerolínea). En el turno libre manda
  /// el idioma del ejercicio (mixto, solo inglés o solo español).
  final bool? idiomaIngles;
  /// La tirilla de papel del ejercicio (null en el turno libre). Con ella se
  /// pide la transición y el formato nuevo.
  final TirillaSalida? tirilla;
  const Autorizacion({
    required this.aerolinea,
    required this.numero,
    required this.tipo,
    required this.destino,
    required this.sid,
    required this.nivel,
    required this.codigo,
    required this.frecuencia,
    this.idiomaIngles,
    this.tirilla,
  });

  /// Punto de transición, si la autorización la lleva.
  String? get transicion => conSid ? tirilla?.fijo : null;

  /// Salida no estandarizada: tirilla sin SID, directo al punto de salida.
  bool get noEstandar => tirilla != null && !conSid;

  /// Por dónde sale: la SID, o el punto si va directo.
  String get salida => noEstandar ? tirilla!.fijo : sid;

  /// Dependencia que recibe al tránsito después de la salida.
  String get dependencia => frecuencia == '119.3' ? 'Aproximación' : 'Control Santo Domingo (ACC)';

  /// La misma salida trabajando con la otra dependencia (o la misma).
  Autorizacion conDependencia({required bool aproximacion}) => copiaCon(
      frecuencia: aproximacion ? '119.3' : '124.3',
      nivel: nivelAutorizadoPara(solicitado: tirilla!.nivel, fijo: tirilla!.fijo, aproximacion: aproximacion));

  /// La tirilla pide menos de 15 000 pies.
  bool get nivelBajo => tirilla != null && int.parse(tirilla!.nivel) < 150;

  /// Por qué el nivel no es el de siempre (null si no hay caso especial).
  String? get casoEspecial {
    final pide = tirilla?.nivel;
    if (pide == null) return null;
    if (nivelBajo && frecuencia == '119.3') return 'La tirilla pide $pide, menos de 15000 pies: se autoriza a ese nivel, no a 15000.';
    if (tirilla!.fijo == 'LERED' && frecuencia != '119.3' && nivel != pide) {
      return 'Por LERED, Control autoriza como máximo a nivel de vuelo 260, aunque la tirilla pida $pide.';
    }
    return null;
  }

  /// Con la pista 18 no hay SID: «ascienda a nivel de vuelo…».
  bool get conSid => sid.isNotEmpty;

  /// La misma autorización con otro nivel (o en otro idioma o
  /// con otra dependencia).
  Autorizacion copiaCon({String? nivel, String? frecuencia, bool? idiomaIngles}) => Autorizacion(
      aerolinea: aerolinea,
      numero: numero,
      tipo: tipo,
      destino: destino,
      sid: sid,
      nivel: nivel ?? this.nivel,
      codigo: codigo,
      frecuencia: frecuencia ?? this.frecuencia,
      idiomaIngles: idiomaIngles ?? this.idiomaIngles,
      tirilla: tirilla);

  String get id => '$aerolinea$numero';

  /// Con la frecuencia 119.3 se autoriza siempre a 15 000 pies (nivel 150),
  /// que se dice «uno cinco mil pies» / «one five thousand feet» (pedido de
  /// wellington, 2026-12-17).
  bool get enPies => nivel == '150';

  /// Lo que se ve en la tirilla: «FL330» o «15000 ft».
  String get nivelTirilla => enPies ? '15000 ft' : 'FL$nivel';

  /// «a nivel de vuelo tres tres cero» / «a uno cinco mil pies» (o en inglés).
  String _nivelDicho(bool en) => enPies
      ? (en ? 'one five thousand feet' : 'uno cinco mil pies')
      : (en ? 'flight level ${cifrasDichas(nivel, true)}' : 'nivel de vuelo ${cifrasDichas(nivel, false)}');
  Aerolinea get datosAerolinea => aerolineaPorCodigo(aerolinea)!;
  String get nombreAerolinea => datosAerolinea.nombre;
  bool get ingles => idiomaIngles ?? datosAerolinea.ingles;
  String get ciudad => ciudadDestino[destino] ?? destino;

  /// Indicativo como se escribe: «Copa 242».
  String get indicativo => '$nombreAerolinea $numero';

  /// La autorización completa, escrita, en el idioma de la aerolínea (o en
  /// el que se pida).
  String frase({bool? enIngles}) {
    final en = enIngles ?? ingles;
    final sidTxt = sidEscrita(sid);
    if (noEstandar) {
      return en
          ? '$nombreAerolinea ${cifrasDichas(numero, true)}, cleared to ${letrasOaci(destino)} via direct ${tirilla!.fijo}, flight plan route, '
              'climb to ${_nivelDicho(true)}. After departure, maintain runway heading, climb 3000 feet until 10 DME, '
              'squawk ${cifrasDichas(codigo, true)}, departure frequency ${cifrasDichas(frecuencia, true)}.'
          : '$nombreAerolinea $numero, autorizado a ${letrasOaci(destino)} vía directo ${tirilla!.fijo}, ruta plan de vuelo, '
              'ascienda a ${_nivelDicho(false)}. Después de la salida, mantenga rumbo de pista, ascienda 3000 pies hasta 10 millas DME, '
              'código ${cifrasDichas(codigo, false)}, frecuencia de salida ${cifrasDichas(frecuencia, false)}.';
    }
    if (transicion != null) {
      return en
          ? '$nombreAerolinea ${cifrasDichas(numero, true)}, cleared to ${letrasOaci(destino)} via $sidTxt, transition $transicion, '
              'flight plan route, climb via the SID to ${_nivelDicho(true)}, squawk ${cifrasDichas(codigo, true)}, '
              'departure frequency ${cifrasDichas(frecuencia, true)}.'
          : '$nombreAerolinea $numero, autorizado a ${letrasOaci(destino)} vía $sidTxt transición $transicion, '
              'ruta plan de vuelo, ascienda vía la salida a ${_nivelDicho(false)}, código ${cifrasDichas(codigo, false)}, '
              'frecuencia de salida ${cifrasDichas(frecuencia, false)}.';
    }
    if (en) {
      return '$nombreAerolinea ${cifrasDichas(numero, true)}, cleared to ${letrasOaci(destino)} as filed, '
          'climb ${conSid ? 'via the SID $sidTxt ' : ''}to ${_nivelDicho(true)}, squawk ${cifrasDichas(codigo, true)}, '
          'departure frequency ${cifrasDichas(frecuencia, true)}.';
    }
    return '$nombreAerolinea $numero, autorizado a ${letrasOaci(destino)} ruta plan de vuelo, '
        'ascienda ${conSid ? 'vía la salida $sidTxt ' : ''}a ${_nivelDicho(false)}, código ${cifrasDichas(codigo, false)}, '
        'frecuencia de salida ${cifrasDichas(frecuencia, false)}.';
  }

  /// Llamada del piloto pidiendo la autorización (texto, hablado).
  (String, String) llamada() {
    if (ingles) {
      final t = '$torreEn, $nombreAerolinea $numero, request IFR clearance to $ciudad.';
      return (t, '$torreEn, $nombreAerolinea ${cifrasDichas(numero, true)}, request I F R clearance to $ciudad.');
    }
    final t = '$nombreTorre, $nombreAerolinea $numero, solicito autorización IFR a $ciudad.';
    return (t, '$nombreTorre, $nombreAerolinea ${cifrasDichas(numero, false)}, solicito autorización I F R a $ciudad.');
  }

  /// Colación del piloto cuando la autorización salió completa (texto, hablado).
  (String, String) colacion() {
    if (noEstandar) {
      String armar(String dest, String punto, String nivel, String pies, String millas, String cod, String frec, String ind) => ingles
          ? 'Cleared to $dest via direct $punto, flight plan route, climb to $nivel. After departure, runway heading, climb $pies until $millas, squawk $cod, departure frequency $frec, $ind.'
          : 'Autorizado a $dest vía directo $punto, ruta plan de vuelo, ascendemos a $nivel. Después de la salida, rumbo de pista, ascendemos $pies hasta $millas, código $cod, frecuencia de salida $frec, $ind.';
      final nivelTxt = enPies ? (ingles ? '15000 feet' : '15000 pies') : (ingles ? 'flight level $nivel' : 'nivel de vuelo $nivel');
      return (
        armar(destino, tirilla!.fijo, nivelTxt, ingles ? '3000 feet' : '3000 pies', ingles ? '10 DME' : '10 millas DME', codigo, frecuencia, indicativo),
        armar(letrasOaci(destino), _puntoHablado(tirilla!.fijo), _nivelDicho(ingles), ingles ? 'three thousand feet' : 'tres mil pies',
            ingles ? 'ten D M E' : 'diez millas D M E', cifrasDichas(codigo, ingles), cifrasDichas(frecuencia, ingles),
            '$nombreAerolinea ${cifrasDichas(numero, ingles)}'),
      );
    }
    if (transicion != null) {
      String armar(String dest, String salida, String punto, String nivel, String cod, String frec, String ind) => ingles
          ? 'Cleared to $dest via $salida, transition $punto, flight plan route, climb via the SID to $nivel, squawk $cod, departure frequency $frec, $ind.'
          : 'Autorizado a $dest vía $salida transición $punto, ruta plan de vuelo, ascendemos vía la salida a $nivel, código $cod, frecuencia de salida $frec, $ind.';
      final nivelTxt = enPies ? (ingles ? '15000 feet' : '15000 pies') : (ingles ? 'flight level $nivel' : 'nivel de vuelo $nivel');
      return (
        armar(destino, sidEscrita(sid), transicion!, nivelTxt, codigo, frecuencia, indicativo),
        armar(letrasOaci(destino), _sidHablada(sid, ingles), _puntoHablado(transicion!), _nivelDicho(ingles), cifrasDichas(codigo, ingles),
            cifrasDichas(frecuencia, ingles), '$nombreAerolinea ${cifrasDichas(numero, ingles)}'),
      );
    }
    if (ingles) {
      final t = 'Cleared to $destino as filed, climb ${conSid ? 'via the SID ${sidEscrita(sid)} ' : ''}to ${enPies ? '15000 feet' : 'flight level $nivel'}, '
          'squawk $codigo, departure frequency $frecuencia, $indicativo.';
      final h = 'Cleared to ${letrasOaci(destino)} as filed, climb ${conSid ? 'via the SID ${_sidHablada(sid, true)} ' : ''}to ${_nivelDicho(true)}, '
          'squawk ${cifrasDichas(codigo, true)}, departure frequency ${cifrasDichas(frecuencia, true)}, $nombreAerolinea ${cifrasDichas(numero, true)}.';
      return (t, h);
    }
    final t = 'Autorizado a $destino ruta plan de vuelo, ascendemos ${conSid ? 'vía la salida ${sidEscrita(sid)} ' : ''}a ${enPies ? '15000 pies' : 'nivel de vuelo $nivel'}, '
        'código $codigo, frecuencia de salida $frecuencia, $indicativo.';
    final h = 'Autorizado a ${letrasOaci(destino)} ruta plan de vuelo, ascendemos ${conSid ? 'vía la salida ${_sidHablada(sid, false)} ' : ''}'
        'a ${_nivelDicho(false)}, código ${cifrasDichas(codigo, false)}, frecuencia de salida ${cifrasDichas(frecuencia, false)}, '
        '$nombreAerolinea ${cifrasDichas(numero, false)}.';
    return (t, h);
  }

  Map<String, String> esperadoJson() => {
        'indicativo': indicativo,
        'destino': '$destino (${letrasOaci(destino)}) o $ciudad',
        'ruta': ingles ? (tirilla == null ? 'as filed' : 'flight plan route') : 'ruta plan de vuelo',
        if (conSid) 'sid': sidEscrita(sid),
        if (transicion != null) 'transicion': '${ingles ? 'transition' : 'transición'} $transicion (${_puntoHablado(transicion!)})',
        if (noEstandar) 'directo': '${ingles ? 'via direct' : 'vía directo'} ${tirilla!.fijo} (${_puntoHablado(tirilla!.fijo)})',
        if (noEstandar) 'rumbo': ingles ? 'after departure, maintain runway heading' : 'después de la salida, mantenga rumbo de pista',
        if (noEstandar) 'restriccion': ingles ? 'climb 3000 feet until 10 DME' : 'ascienda 3000 pies hasta 10 millas (DME)',
        if (transicion != null) 'ascenso': ingles ? 'climb via the SID' : 'ascienda vía la salida',
        'nivel': enPies ? (ingles ? '15000 feet (one five thousand feet)' : '15000 pies (uno cinco mil pies)') : 'nivel de vuelo $nivel${nivelBajo ? ' o ${int.parse(nivel)}00 ${ingles ? 'feet' : 'pies'}' : ''}',
        'codigo': codigo,
        'frecuencia': frecuencia,
      };
}

/// Ejemplo del cuadro de ayuda: la tirilla y la autorización de wellington.
const ejemploControl = Autorizacion(
    aerolinea: 'CMP', numero: '464', tipo: 'B738', destino: 'MPTO', sid: 'SERTI5L', nivel: '380', codigo: '4025', frecuencia: '124.3',
    tirilla: TirillaSalida(
        fijo: 'PALAS', ruta: 'SERTI5L SERTI DCT PALAS UM597 AGUJA MEVID1', nivel: '380', hora: '2257', velocidad: '439', matricula: 'HP1724', fecha: '261225'));

/// Ejemplo de salida no estandarizada: la tirilla real del DWI3260.
const ejemploDirecto = Autorizacion(
    aerolinea: 'DWI', numero: '3260', tipo: 'B38M', destino: 'SAEZ', sid: '', nivel: '360', codigo: '4061', frecuencia: '124.3',
    tirilla: TirillaSalida(
        fijo: 'POKAK', ruta: 'CDO UT20 POKAK DCT OLAXA DCT PAGAK/N0454F380', nivel: '360', hora: '2333', velocidad: '462', matricula: 'HI1027', fecha: '261225'));

/// El ejemplo con la dependencia, el idioma y el tipo de salida elegidos.
Autorizacion ejemplo({required bool aproximacion, required bool ingles, bool noEstandar = false}) =>
    (noEstandar ? ejemploDirecto : ejemploControl).conDependencia(aproximacion: aproximacion).copiaCon(idiomaIngles: ingles);

/// Código de transpondedor al azar: cuatro cifras octales, nunca 00xx ni de
/// emergencia (7500, 7600, 7700).
String codigoAlAzar(Random r) {
  while (true) {
    final c = [for (var i = 0; i < 4; i++) r.nextInt(8)].join();
    if (c.startsWith('00') || c == '7500' || c == '7600' || c == '7700' || c == '1200' || c == '2000') continue;
    return c;
  }
}

/// Una ruta de salida: destino, SID de la 36, punto de transición y lo que
/// sigue en la tirilla.
class RutaSalida {
  final String destino, sid, fijo, resto;
  final List<String> niveles;
  /// Lo que va antes del punto en las rutas sin SID (CDO UT20).
  final String antes;
  const RutaSalida(this.destino, this.sid, this.fijo, this.resto, this.niveles) : antes = '';
  const RutaSalida.directa(this.destino, this.antes, this.fijo, this.resto, this.niveles) : sid = '';

  /// Por dónde sale: la SID, o el punto si va directo.
  String get salida => sid.isEmpty ? fijo : sid;
  String get texto => sid.isEmpty ? '$antes $fijo $resto' : '$sid ${sidPorNombre(sid)!.fin} DCT $fijo $resto';
}

/// Rutas del ejercicio. Las de KEWR, MMSM, SKBO, SKRG y MPTO son las de las
/// tirillas reales del 2026-12-25 (las que decían BRURY llevan aquí la SID de
/// la 36 hacia el mismo punto); las demás, las que ya usaba el simulador.
const List<RutaSalida> rutasSalida = [
  RutaSalida('KEWR', 'IPSIX5L', 'MALVN', 'Y396 RUMFO Y374 WEDE', ['340', '360', '380']),
  RutaSalida('KMIA', 'IPSIX5L', 'MALVN', 'DCT BOOZY DCT MADIZ', ['320', '340', '360']),
  RutaSalida('KMCO', 'IPSIX5L', 'MALVN', 'DCT RUMFO Y4', ['320', '340', '360']),
  RutaSalida('MMSM', 'OVUNA5L', 'ETBOD', 'UL577 AVALU/N0470F360 UL577', ['320', '340']),
  RutaSalida('MMMX', 'OVUNA5L', 'ETBOD', 'UL577 AVALU/N0470F360 UL577', ['320', '340']),
  RutaSalida('SKBO', 'SERTI5L', 'BEROX', 'DCT AMBAS DCT', ['320', '340', '360']),
  RutaSalida('SKRG', 'SERTI5L', 'BEROX', 'DCT AMBAS DCT VUP DCT', ['340', '360', '380']),
  RutaSalida('MPTO', 'SERTI5L', 'PALAS', 'UM597 AGUJA MEVID1', ['340', '360', '380']),
  RutaSalida('KATL', 'BACES5L', 'LERED', 'DCT', ['240', '320', '340', '360']),
  RutaSalida('KCLT', 'BACES5L', 'LERED', 'DCT', ['220', '320', '340', '360']),
  RutaSalida('KIAD', 'BACES5L', 'LERED', 'DCT', ['260', '340', '360', '380']),
  RutaSalida('KJFK', 'NUBIX5L', 'CHUMA', 'DCT 2000N06728W DCT', ['340', '360', '380']),
  RutaSalida('KBOS', 'NUBIX5L', 'CHUMA', 'DCT 2000N06728W DCT', ['340', '360', '380']),
  RutaSalida('LEMD', 'NUBIX5L', 'CHUMA', 'DCT OPAUL DCT KAVAX', ['370', '390']),
  RutaSalida('TJSJ', 'TIBEK5L', 'POKAK', 'DCT', ['110', '130', '210', '230']),
  RutaSalida('TNCM', 'TIBEK5L', 'POKAK', 'DCT', ['130', '210', '230', '250']),
];

/// Rutas de salidas no estandarizadas (sin SID en la tirilla). Las de SAEZ,
/// KEWR y MMSM son las de las tirillas reales; las demás, las del simulador
/// sin la SID. Hay siete puntos: cada ronda usa seis distintos.
const List<RutaSalida> rutasDirectas = [
  RutaSalida.directa('SAEZ', 'CDO UT20', 'POKAK', 'DCT OLAXA DCT PAGAK/N0454F380', ['340', '360']),
  RutaSalida.directa('TJSJ', 'CDO UT20', 'POKAK', 'DCT', ['110', '130', '210', '230']),
  RutaSalida.directa('KEWR', 'BRURY DCT SGO DCT', 'MALVN', 'Y396 RUMFO Y374 WEDE', ['340', '360', '380']),
  RutaSalida.directa('KMIA', 'BRURY DCT SGO DCT', 'MALVN', 'DCT BOOZY DCT MADIZ', ['320', '340', '360']),
  RutaSalida.directa('MMSM', 'BRURY DCT', 'ETBOD', 'UL577 AVALU/N0470F360 UL577', ['320', '340']),
  RutaSalida.directa('SKBO', 'DCT', 'BEROX', 'DCT AMBAS DCT', ['320', '340', '360']),
  RutaSalida.directa('SKRG', 'DCT', 'BEROX', 'DCT AMBAS DCT VUP DCT', ['340', '360', '380']),
  RutaSalida.directa('MPTO', 'DCT', 'PALAS', 'UM597 AGUJA MEVID1', ['340', '360', '380']),
  RutaSalida.directa('KATL', 'DCT', 'LERED', 'DCT', ['240', '320', '340', '360']),
  RutaSalida.directa('KIAD', 'DCT', 'LERED', 'DCT', ['260', '340', '360', '380']),
  RutaSalida.directa('KJFK', 'DCT', 'CHUMA', 'DCT 2000N06728W DCT', ['340', '360', '380']),
  RutaSalida.directa('LEMD', 'DCT', 'CHUMA', 'DCT OPAUL DCT KAVAX', ['370', '390']),
];

/// Vuelos de las tirillas reales: número, matrícula (vacía si no se veía) y
/// letra S/N, por aerolínea.
const Map<String, List<(String, String, String)>> vuelosReales = {
  'IBE': [('0263', 'ECMNK', 'S')],
  'DWI': [('2362', 'HI1078', 'S'), ('4162', 'HI1118', 'S'), ('1738', 'HI1133', 'S'), ('3260', 'HI1027', 'S')],
  'SHH': [('801', 'HI1074', 'N')],
  'JBU': [('5', 'N517JB', 'S')],
  'AVA': [('251', 'N755AV', 'S')],
  'AEA': [('089', '', 'S')],
  'CMP': [('464', 'HP1724', 'S')],
};

/// Un vuelo de la aerolínea: uno de las tirillas reales si no salió hace poco;
/// si no, uno inventado.
(String, String, String) _vuelo(Aerolinea al, Random r, Set<String> evitar) {
  final reales = [for (final v in vuelosReales[al.codigo] ?? const <(String, String, String)>[]) if (!evitar.contains('${al.codigo}${v.$1}')) v];
  if (reales.isNotEmpty) return reales[r.nextInt(reales.length)];
  while (true) {
    final numero = al.carga || r.nextInt(3) == 0 ? '${1000 + r.nextInt(9000)}' : '${100 + r.nextInt(900)}';
    if (!evitar.contains('${al.codigo}$numero')) return (numero, '', 'S');
  }
}

/// Seis tránsitos distintos, en orden mezclado: tres que hablan español y tres
/// que hablan inglés, tres con Control y tres con Aproximación (o todos con la
/// [dependencia] elegida), y cada uno por una SID distinta
/// (o, con [noEstandar], directo a un punto distinto). [evitar]: indicativos de rondas anteriores que no deben
/// repetirse. [salidasAntes]: última SID de cada indicativo; si vuelve a
/// salir, le toca otra.
List<Autorizacion> nuevaRonda({Random? azar, Set<String> evitar = const {}, Map<String, String> salidasAntes = const {}, Dependencia dependencia = Dependencia.aleatoria, bool noEstandar = false}) {
  final r = azar ?? Random();
  List<String> tres(List<String> lista) => ([...lista]..shuffle(r)).take(3).toList();
  final vuelos = [
    for (final c in [...tres(aerolineasEspanol), ...tres(aerolineasIngles)]) (c, _vuelo(aerolineaPorCodigo(c)!, r, evitar)),
  ]..shuffle(r);
  final rutas = noEstandar ? rutasDirectas : rutasSalida;
  final salidas = {for (final x in rutas) x.salida}.toList();
  do {
    salidas.shuffle(r);
  } while ([for (var i = 0; i < vuelos.length; i++) salidasAntes['${vuelos[i].$1}${vuelos[i].$2.$1}'] == salidas[i]].contains(true));
  final frecuencias = switch (dependencia) {
    Dependencia.aleatoria => [for (var i = 0; i < vuelos.length; i++) frecuenciasSalida[i % 2]]..shuffle(r),
    Dependencia.aproximacion => List.filled(vuelos.length, '119.3'),
    Dependencia.control => List.filled(vuelos.length, '124.3'),
  };
  final codigos = <String>{};
  while (codigos.length < vuelos.length) {
    codigos.add(codigoAlAzar(r));
  }
  return [
    for (var i = 0; i < vuelos.length; i++) _transito(vuelos[i].$1, vuelos[i].$2, [for (final x in rutas) if (x.salida == salidas[i]) x], frecuencias[i], codigos.elementAt(i), r),
  ];
}

Autorizacion _transito(String aerolinea, (String, String, String) vuelo, List<RutaSalida> rutas, String frecuencia, String codigo, Random r) {
  final (numero, matricula, reglas) = vuelo;
  final ruta = rutas[r.nextInt(rutas.length)];
  final nivel = ruta.niveles[r.nextInt(ruta.niveles.length)];
  final tipo = tipoPorAerolinea[aerolinea] ?? 'A320';
  String dos(int n) => '$n'.padLeft(2, '0');
  final hora = '${dos(r.nextInt(24))}${dos(r.nextInt(60))}';
  // Velocidad y matrícula, como en las tirillas del turno libre.
  final d = datosTirilla(
      Tira(
          id: '$aerolinea$numero',
          esLlegada: false,
          tipo: tipo,
          pesada: aerolineaPorCodigo(aerolinea)!.pesada,
          origen: 'MDSD',
          destino: ruta.destino,
          puesto: '',
          impresa: true,
          hora: hora),
      pista: '36');
  return Autorizacion(
    aerolinea: aerolinea,
    numero: numero,
    tipo: tipo,
    destino: ruta.destino,
    sid: ruta.sid,
    nivel: nivelAutorizadoPara(solicitado: nivel, fijo: ruta.fijo, aproximacion: frecuencia == '119.3'),
    codigo: codigo,
    frecuencia: frecuencia,
    tirilla: TirillaSalida(
      fijo: ruta.fijo,
      ruta: ruta.texto,
      nivel: nivel,
      hora: hora,
      velocidad: d.velocidad,
      matricula: matricula.isEmpty ? d.matricula : matricula,
      fecha: d.fecha,
      reglas: reglas,
    ),
  );
}

// ---------------------------------------------------------------------------
// Revisión de lo que dijo el estudiante
// ---------------------------------------------------------------------------

/// Partes de una autorización que se revisan, en orden.
enum Parte { idioma, indicativo, limite, sid, transicion, directo, ruta, ascenso, nivel, rumbo, restriccion, codigo, frecuencia }

String nombreParte(Parte p) => switch (p) {
      Parte.idioma => 'Idioma de la aerolínea',
      Parte.indicativo => 'Indicativo',
      Parte.limite => 'Autorizado a (destino)',
      Parte.sid => 'Vía la salida (SID)',
      Parte.transicion => 'Transición',
      Parte.directo => 'Vía directo al punto / via direct',
      Parte.rumbo => 'Después de la salida, rumbo de pista / runway heading',
      Parte.restriccion => '3000 pies hasta 10 millas / 3000 feet until 10 DME',
      Parte.ruta => 'Ruta plan de vuelo / flight plan route',
      Parte.ascenso => 'Ascienda vía la salida / climb via the SID',
      Parte.nivel => 'Nivel de vuelo / altitud',
      Parte.codigo => 'Código / squawk',
      Parte.frecuencia => 'Frecuencia de salida',
    };

class Revision {
  final Map<Parte, bool> partes;
  final Map<Parte, String> motivos; // por qué falló cada parte
  final bool porHaiku; // Haiku confirmó alguna parte que lo local no encontró
  const Revision(this.partes, this.motivos, {this.porHaiku = false});
  bool get completa => partes.values.every((v) => v);
  int get buenas => partes.values.where((v) => v).length;
  int get total => partes.length;
  List<Parte> get faltan => [for (final e in partes.entries) if (!e.value) e.key];

  /// Junta la revisión local con la de Haiku: cuenta como dicha la parte que
  /// cualquiera de las dos encontró (el idioma lo decide solo lo local).
  Revision conHaiku(Map<String, bool> haiku) {
    final p = {...partes};
    final m = {...motivos};
    var cambio = false;
    for (final parte in Parte.values) {
      if (parte == Parte.idioma || p[parte] != false) continue; // solo lo que faltaba
      if (haiku[parte.name] == true) {
        p[parte] = true;
        m.remove(parte);
        cambio = true;
      }
    }
    return Revision(p, m, porHaiku: porHaiku || cambio);
  }
}

class TokVoz {
  final String w; // palabra como se oyó (o la cifra)
  final String? cifra; // si es una cifra
  final String? letra; // si es una letra del alfabeto (o una letra suelta)
  const TokVoz(this.w, {this.cifra, this.letra});
}

const Map<String, String> _letrasHabladas = {
  'alfa': 'a', 'alpha': 'a', 'bravo': 'b', 'charlie': 'c', 'charly': 'c', 'chali': 'c', 'delta': 'd', 'echo': 'e', 'eco': 'e',
  'foxtrot': 'f', 'golf': 'g', 'hotel': 'h', 'india': 'i', 'juliet': 'j', 'juliett': 'j', 'julieta': 'j', 'kilo': 'k',
  'quilo': 'k', 'lima': 'l', 'mike': 'm', 'my': 'm', 'maik': 'm', 'maic': 'm', 'november': 'n', 'noviembre': 'n', 'oscar': 'o',
  'papa': 'p', 'quebec': 'q', 'romeo': 'r', 'sierra': 's', 'tango': 't', 'uniform': 'u', 'uniforme': 'u', 'victor': 'v',
  'whiskey': 'w', 'whisky': 'w', 'wiski': 'w', 'xray': 'x', 'yankee': 'y', 'yanki': 'y', 'zulu': 'z',
};

/// Cifras que el reconocedor escribe como suenan en inglés aeronáutico.
const Map<String, String> _cifrasRaras = {'tree': '3', 'fife': '5', 'fower': '4', 'nainer': '9', 'naina': '9', 'too': '2', 'won': '1', 'fifteen': '15', 'quince': '15'};

List<TokVoz> tokensVoz(String texto) {
  var palabras = palabrasConCifras(texto);
  // «x ray» -> xray.
  final unidas = <String>[];
  for (var i = 0; i < palabras.length; i++) {
    if (palabras[i] == 'x' && i + 1 < palabras.length && palabras[i + 1] == 'ray') {
      unidas.add('xray');
      i++;
    } else {
      unidas.add(palabras[i]);
    }
  }
  palabras = unidas;
  final out = <TokVoz>[];
  for (final p in palabras) {
    if (RegExp(r'^\d+$').hasMatch(p)) {
      for (final c in p.split('')) {
        out.add(TokVoz(p, cifra: c));
      }
    } else if (_cifrasRaras.containsKey(p)) {
      for (final c in _cifrasRaras[p]!.split('')) {
        out.add(TokVoz(p, cifra: c));
      }
    } else if (_letrasHabladas.containsKey(p)) {
      out.add(TokVoz(p, letra: _letrasHabladas[p]));
    } else if (p.length == 1) {
      out.add(TokVoz(p, letra: p));
    } else {
      out.add(TokVoz(p));
    }
  }
  return out;
}

const Set<String> _saltarEnCifras = {'decimal', 'punto', 'point', 'coma', 'dot', 'con', 'er'}; // «er»: «119er», de niner

/// Posición donde empiezan las cifras [digitos] seguidas (desde [desde]
/// hasta [hasta]); -1 si no están. Con [decimal] se saltan «decimal»/«punto».
int buscarCifras(List<TokVoz> t, String digitos, {int desde = 0, int? hasta, bool decimal = false}) {
  final fin = min(hasta ?? t.length, t.length);
  for (var i = max(0, desde); i < fin; i++) {
    var j = i, k = 0;
    while (j < t.length && k < digitos.length) {
      if (t[j].cifra == digitos[k]) {
        j++;
        k++;
      } else if (decimal && k > 0 && _saltarEnCifras.contains(t[j].w)) {
        j++;
      } else {
        break;
      }
    }
    if (k == digitos.length) return i;
  }
  return -1;
}

int buscarLetras(List<TokVoz> t, String letras, {int desde = 0}) {
  final l = letras.toLowerCase();
  for (var i = max(0, desde); i < t.length; i++) {
    // La palabra entera («mpto»).
    if (t[i].w == l) return i;
    var k = 0;
    while (i + k < t.length && k < l.length && t[i + k].letra == l[k]) {
      k++;
    }
    if (k == l.length) return i;
  }
  return -1;
}

/// Primera palabra que se parece a alguna de [claves] (distancia ≤ [tope]).
int buscarPalabra(List<TokVoz> t, Iterable<String> claves, {int tope = 1, int desde = 0}) {
  for (var i = max(0, desde); i < t.length; i++) {
    for (final c in claves) {
      final w = t[i].w;
      if (w == c || (c.length >= 5 && distanciaPalabras(w, c, tope) <= tope)) return i;
    }
  }
  return -1;
}

/// Busca una frase de varias palabras seguidas.
int buscarFrase(List<TokVoz> t, List<String> frase) {
  for (var i = 0; i + frase.length <= t.length; i++) {
    var ok = true;
    for (var k = 0; k < frase.length && ok; k++) {
      ok = t[i + k].w == frase[k];
    }
    if (ok) return i;
  }
  return -1;
}

/// ¿Se nombró el destino («Miami», «Tocumen, Panamá») justo después de
/// «autorizado a»? Se mira solo hasta la salida o la ruta, para que «Lima» no
/// se confunda con la letra de la SID.
bool _nombraDestino(List<TokVoz> t, String destino, int desde) {
  var fin = desde;
  while (fin < t.length && fin < desde + 8 && !const {'via', 'ruta', 'as', 'flight', 'plan', 'transicion', 'transition', 'ascienda', 'climb'}.contains(t[fin].w)) {
    fin++;
  }
  for (final nombre in nombresDestino[destino] ?? const <String>[]) {
    final junto = nombre.replaceAll(' ', '');
    for (var i = desde; i < fin; i++) {
      var dicho = '';
      for (var k = i; k < fin && dicho.length < junto.length; k++) {
        dicho += t[k].w;
        if (dicho == junto || (junto.length >= 6 && distanciaPalabras(dicho, junto, 1) <= 1)) return true;
      }
    }
  }
  return false;
}

/// Revisa lo que dijo el estudiante para el tránsito [a].
Revision revisarAutorizacion(Autorizacion a, String oido) {
  final t = tokensVoz(oido);
  final partes = <Parte, bool>{};
  final motivos = <Parte, String>{};
  final en = a.ingles;
  void marcar(Parte p, bool ok, String motivo) {
    partes[p] = ok;
    if (!ok) motivos[p] = motivo;
  }

  // Idioma: el de la aerolínea.
  final idioma = idiomaDe(oido);
  final esperado = en ? 'en' : 'es';
  marcar(Parte.idioma, idioma == null || idioma == esperado,
      en ? '${a.nombreAerolinea} habla inglés: la autorización va en inglés.' : '${a.nombreAerolinea} habla español: la autorización va en español.');

  // Indicativo: la aerolínea y su número.
  final texto = ' ${t.map((x) => x.w).join(' ')} ';
  var posAerolinea = -1;
  for (final alias in [a.nombreAerolinea.toLowerCase(), ...a.datosAerolinea.alias]) {
    final palabras = palabrasConCifras(alias);
    if (palabras.isEmpty || !texto.contains(' ${palabras.join(' ')} ')) continue;
    posAerolinea = buscarFrase(t, palabras);
    if (posAerolinea >= 0) {
      posAerolinea += palabras.length;
      break;
    }
  }
  // El cero de adelante (IBE0263) se puede decir o no.
  final sinCeros = a.numero.replaceFirst(RegExp('^0+'), '');
  final posNumero = posAerolinea < 0 ? -1 : buscarCifras(t, sinCeros, desde: posAerolinea, hasta: posAerolinea + 3);
  marcar(Parte.indicativo, posAerolinea >= 0 && posNumero >= 0,
      posAerolinea < 0 ? 'No se oyó «${a.nombreAerolinea}».' : 'No se oyó el número de vuelo ${a.numero}.');

  // Autorizado a + destino, en letras OACI o por su nombre.
  final posAut = buscarPalabra(t, en ? const ['cleared', 'clear', 'clearance', 'clean'] : const ['autorizado', 'autorizada', 'autorizo'], tope: 2);
  final destinoDicho = buscarLetras(t, a.destino) >= 0 || (posAut >= 0 && _nombraDestino(t, a.destino, posAut + 1));
  marcar(Parte.limite, posAut >= 0 && destinoDicho,
      posAut < 0
          ? (en ? 'Falta «cleared to».' : 'Falta «autorizado a».')
          : 'El destino es ${a.destino}: ${letrasOaci(a.destino)}, o ${a.ciudad}.');

  // Ruta.
  final bool ruta;
  if (en && a.tirilla != null) {
    ruta = buscarFrase(t, const ['flight', 'plan']) >= 0;
  } else if (en) {
    ruta = buscarPalabra(t, const ['filed', 'file', 'filled', 'fild', 'failed', 'field', 'fired', 'filet', 'fail']) >= 0;
  } else {
    ruta = buscarFrase(t, const ['plan', 'de', 'vuelo']) >= 0 || buscarFrase(t, const ['plan', 'vuelo']) >= 0;
  }
  marcar(Parte.ruta, ruta, en ? (a.tirilla == null ? 'Falta «as filed».' : 'Falta «flight plan route».') : 'Falta «ruta plan de vuelo».');

  // SID: nombre del punto, 5 y Lima, con «ascienda vía la salida» / «climb via the SID».
  // Con la pista 18 no hay SID y no se revisa.
  if (a.conSid) _revisarSid(a, t, en, marcar);
  if (a.transicion != null) _revisarTransicionAscenso(a, t, en, marcar);
  if (a.noEstandar) _revisarNoEstandar(a, t, en, marcar);

  _revisarNivelCodigoFrecuencia(a, t, en, marcar);
  return Revision(partes, motivos);
}

void _revisarSid(Autorizacion a, List<TokVoz> t, bool en, void Function(Parte, bool, String) marcar) {
  final nombre = sidPorNombre(a.sid) == null ? a.sid : RegExp(r'^[A-Z]+').firstMatch(a.sid)![0]!.toLowerCase();
  var posSid = -1;
  for (var i = 0; i < t.length && posSid < 0; i++) {
    var junto = '';
    for (var k = 0; k < 3 && i + k < t.length; k++) {
      junto += t[i + k].w;
      if (junto.length > nombre.length + 2) break;
      if (distanciaPalabras(junto, nombre, 2) <= 2 && junto.length >= nombre.length - 1) {
        posSid = i + k + 1;
        break;
      }
    }
  }
  final digitoSid = RegExp(r'\d').firstMatch(a.sid)![0]!;
  final letraSid = a.sid.substring(a.sid.length - 1).toLowerCase();
  var serie = false;
  if (posSid >= 0) {
    final p5 = buscarCifras(t, digitoSid, desde: posSid, hasta: posSid + 3);
    if (p5 >= 0) {
      final pl = buscarLetras(t, letraSid, desde: p5 + 1);
      serie = pl >= 0 && pl <= p5 + 2;
    }
  }
  // Con transición, «ascienda vía la salida» se revisa aparte.
  final asciende = a.transicion != null || buscarPalabra(t, en ? const ['climb', 'clime', 'climbing'] : const ['ascienda', 'asciende', 'ascender', 'suba'], tope: 2) >= 0;
  marcar(Parte.sid, posSid >= 0 && serie && asciende,
      posSid < 0
          ? 'La salida es la ${sidEscrita(a.sid)}.'
          : !serie
              ? 'Diga la salida completa: ${sidEscrita(a.sid)}.'
              : (en ? 'Falta «climb via the SID».' : 'Falta «ascienda vía la salida».'));
}

/// Lo propio de una salida no estandarizada: directo al punto, rumbo de pista
/// y 3000 pies hasta 10 millas.
void _revisarNoEstandar(Autorizacion a, List<TokVoz> t, bool en, void Function(Parte, bool, String) marcar) {
  final fijo = a.tirilla!.fijo;
  final pos = buscarPalabra(t, const ['directo', 'directa', 'direct'], tope: 1);
  var dicho = false;
  if (pos >= 0) {
    dicho = buscarLetras(t, fijo, desde: pos + 1) == pos + 1; // deletreado
    // «directo POKAK» o «directo a POKAK».
    for (var i = pos + 1; i <= pos + 2 && !dicho; i++) {
      var junto = '';
      for (var k = i; k < i + 3 && k < t.length; k++) {
        junto += t[k].w;
        if (distanciaPalabras(junto, fijo.toLowerCase(), 2) <= 2) dicho = true;
      }
    }
  }
  marcar(Parte.directo, dicho, pos < 0 ? (en ? 'Falta «via direct $fijo».' : 'Falta «vía directo $fijo».') : 'Va directo a $fijo.');

  // «después de la salida, mantenga rumbo de pista» / «after departure,
  // maintain runway heading». La salida se busca cerca: también está en la
  // frecuencia.
  var rumbo = false, trasSalida = false;
  for (var i = 0; i < t.length && !(rumbo && trasSalida); i++) {
    final es = distanciaPalabras(t[i].w, 'rumbo', 1) <= 1 && t.skip(i + 1).take(3).any((x) => x.w == 'pista');
    final ingles = t[i].w == 'runway' && t.skip(i + 1).take(2).any((x) => distanciaPalabras(x.w, 'heading', 2) <= 2);
    if (!(en ? ingles : es)) continue;
    rumbo = true;
    trasSalida = t.sublist(max(0, i - 6), i).any((x) => (en ? const ['departure', 'departing'] : const ['salida', 'despegue']).contains(x.w));
  }
  marcar(Parte.rumbo, rumbo && trasSalida,
      rumbo ? (en ? 'Falta «after departure».' : 'Falta «después de la salida».') : (en ? 'Falta «maintain runway heading».' : 'Falta «mantenga rumbo de pista».'));

  // «ascienda 3000 pies hasta 10 millas» / «climb 3000 feet until 10 DME».
  const unidades = {'dme', 'dm', 'dmi', 'd', 'de', 'millas', 'milla', 'miles', 'mile', 'nautical', 'nauticas'};
  var restriccion = false;
  for (var p = buscarMiles(t, 3000); p >= 0 && !restriccion; p = buscarMiles(t, 3000, desde: p + 1)) {
    for (var q = buscarCifras(t, '10', desde: p + 2, hasta: p + 9); q >= 0 && !restriccion; q = buscarCifras(t, '10', desde: q + 1, hasta: p + 9)) {
      restriccion = q + 2 < t.length && unidades.contains(t[q + 2].w);
    }
  }
  marcar(Parte.restriccion, restriccion, en ? 'Falta «climb 3000 feet until 10 DME».' : 'Falta «ascienda 3000 pies hasta 10 millas».');
}

void _revisarTransicionAscenso(Autorizacion a, List<TokVoz> t, bool en, void Function(Parte, bool, String) marcar) {
  // «transición PALAS»: el punto justo después de la palabra.
  final punto = a.transicion!.toLowerCase();
  final pos = buscarPalabra(t, const ['transicion', 'transition'], tope: 2);
  var dicho = false;
  if (pos >= 0) {
    var junto = '';
    for (var k = pos + 1; k <= pos + 3 && k < t.length; k++) {
      junto += t[k].w;
      if (distanciaPalabras(junto, punto, 2) <= 2) dicho = true;
    }
    final letras = buscarLetras(t, punto, desde: pos + 1); // deletreado
    dicho = dicho || letras == pos + 1;
  }
  marcar(Parte.transicion, dicho,
      pos < 0 ? (en ? 'Falta «transition ${a.transicion}».' : 'Falta «transición ${a.transicion}».') : 'La transición es ${a.transicion}.');

  // «ascienda vía la salida» / «climb via the SID» (el reconocedor escribe
  // «client» por «climb» y «hacienda» por «ascienda»).
  final sube = buscarPalabra(t, en ? const ['climb', 'clime', 'climbing', 'client'] : const ['ascienda', 'asciende', 'ascender'], tope: en ? 1 : 2);
  final via = sube >= 0 && t.skip(sube + 1).take(3).any((x) => const {'via', 'salida', 'sid', 'by', 'bia'}.contains(x.w));
  marcar(Parte.ascenso, via, en ? 'Falta «climb via the SID».' : 'Falta «ascienda vía la salida».');
}

void _revisarNivelCodigoFrecuencia(Autorizacion a, List<TokVoz> t, bool en, void Function(Parte, bool, String) marcar) {
  // Nivel de vuelo (o 15 000 pies con la 119.3).
  if (a.enPies) {
    // «uno cinco mil pies», «quince mil pies», «15000 feet», «one five thousand feet».
    // Se prueban todos los «15»: el primero puede ser del número de vuelo (United 156).
    var miles = buscarCifras(t, '15000') >= 0 || buscarCifras(t, '151000') >= 0; // «quince mil» sale 15 1000
    for (var p15 = buscarCifras(t, '15'); !miles && p15 >= 0; p15 = buscarCifras(t, '15', desde: p15 + 1)) {
      final pm = buscarPalabra(t, const ['thousand', 'tousand', 'thousands', 'mil'], tope: 2, desde: p15 + 2);
      miles = pm >= 0 && pm <= p15 + 3;
    }
    final pies = buscarPalabra(t, en ? const ['feet', 'fit', 'feat', 'fee'] : const ['pies', 'pie'], tope: 1) >= 0;
    marcar(Parte.nivel, miles && pies, en ? 'Diga «to one five thousand feet».' : 'Diga «a uno cinco mil pies».');
  } else {
    final posNivel = buscarPalabra(t, en ? const ['level', 'fl'] : const ['nivel'], tope: 1);
    // Por debajo de 15 000 pies también vale decirlo en pies («uno tres mil pies»).
    final enMiles = a.nivelBajo && buscarMiles(t, int.parse(a.nivel) * 100) >= 0 && buscarPalabra(t, en ? const ['feet', 'fit', 'feat', 'fee'] : const ['pies', 'pie']) >= 0;
    final nivelOk = enMiles || posNivel >= 0 && buscarCifras(t, a.nivel, desde: posNivel, hasta: posNivel + 5) >= 0;
    marcar(Parte.nivel, nivelOk,
        a.casoEspecial ?? (posNivel < 0 ? (en ? 'Falta «flight level ${a.nivel}».' : 'Falta «a nivel de vuelo ${a.nivel}».') : 'El nivel es ${a.nivel}.'));
  }

  // Código.
  final clavesCodigo = en ? const ['squawk', 'squak', 'squack', 'squad', 'squat', 'squark', 'skuak', 'scuac'] : const ['codigo', 'transpondedor'];
  final posCodigo = buscarPalabra(t, clavesCodigo, tope: 2);
  // Se prueban todas: «nuark» (Newark) también se parece a «squark».
  var codigoOk = false;
  for (var pc = posCodigo; !codigoOk && pc >= 0; pc = buscarPalabra(t, clavesCodigo, tope: 2, desde: pc + 1)) {
    codigoOk = buscarCifras(t, a.codigo, desde: pc, hasta: pc + 6) >= 0;
  }
  marcar(Parte.codigo, codigoOk, posCodigo < 0 ? (en ? 'Falta «squawk ${a.codigo}».' : 'Falta «código ${a.codigo}».') : 'El código es ${a.codigo}.');

  // Frecuencia de salida.
  final posFrec = buscarPalabra(t, en ? const ['frequency', 'frecuency', 'frequence'] : const ['frecuencia'], tope: 2);
  final digitos = a.frecuencia.replaceAll('.', '');
  final frecOk = posFrec >= 0 && buscarCifras(t, digitos, desde: posFrec, hasta: posFrec + 8, decimal: true) >= 0;
  marcar(Parte.frecuencia, frecOk,
      posFrec < 0 ? (en ? 'Falta «departure frequency ${a.frecuencia}».' : 'Falta «frecuencia de salida ${a.frecuencia}».') : 'La frecuencia es ${a.frecuencia}.');
}

// ---------------------------------------------------------------------------
// Autorización ATC en el turno libre (pedido de wellington, 2026-12-18)
// ---------------------------------------------------------------------------

/// Elementos que cuentan en el turno libre: autorizado a, ruta, SID (solo con
/// la 36), nivel, código y frecuencia. El indicativo ya sirvió para saber a
/// quién se le habla y el idioma lo juzga el motor.
const List<Parte> partesTurno = [Parte.limite, Parte.ruta, Parte.sid, Parte.nivel, Parte.codigo, Parte.frecuencia];

/// Elementos buenos que bastan para dar por buena la autorización, aunque
/// alguno se haya dicho mal.
const int minimoAtcTurno = 3;

/// Resultado de revisar una autorización del turno libre.
class RevisionTurno {
  final List<Parte> bien;
  final List<Parte> mal;
  final Map<Parte, String> motivos;
  /// Se autorizó a 15 000 pies (regla de la 119.3) en vez del nivel de la tirilla.
  final bool enPies;
  const RevisionTurno(this.bien, this.mal, this.motivos, {this.enPies = false});
  int get buenas => bien.length;
  int get total => bien.length + mal.length;
  bool get aceptada => buenas >= minimoAtcTurno;

  /// Suma lo que ya se había dicho bien en transmisiones anteriores.
  RevisionTurno conLoDicho(Set<Parte> antes, {bool enPiesAntes = false}) => RevisionTurno(
        [for (final p in partesTurno) if (bien.contains(p) || (mal.contains(p) && antes.contains(p))) p],
        [for (final p in mal) if (!antes.contains(p)) p],
        motivos,
        enPies: enPies || (enPiesAntes && mal.contains(Parte.nivel)),
      );
}

/// Revisa la autorización dicha en el turno libre. El nivel vale si es el de
/// la tirilla (CFL) o 15 000 pies (lo que se pide con la frecuencia 119.3).
RevisionTurno revisarAtcTurno(Autorizacion a, String oido) {
  final r = revisarAutorizacion(a, oido);
  var enPies = false;
  final partes = {...r.partes};
  final motivos = {...r.motivos};
  if (partes[Parte.nivel] == false && !a.enPies) {
    final r150 = revisarAutorizacion(a.copiaCon(nivel: '150'), oido);
    if (r150.partes[Parte.nivel] == true) {
      partes[Parte.nivel] = true;
      motivos.remove(Parte.nivel);
      enPies = true;
    }
  }
  final bien = <Parte>[], mal = <Parte>[];
  for (final p in partesTurno) {
    final v = partes[p];
    if (v == null) continue;
    (v ? bien : mal).add(p);
  }
  return RevisionTurno(bien, mal, {for (final p in mal) p: motivos[p] ?? nombreParte(p)}, enPies: enPies);
}

/// ¿Parece una autorización ATC? (autorizado a / cleared to, plan de vuelo /
/// as filed, código / squawk, frecuencia de salida / departure frequency).
bool pareceAutorizacionAtc(String texto) {
  final w = palabrasConCifras(texto).toSet();
  bool hay(Iterable<String> claves) => claves.any(w.contains);
  final aut = hay(const ['autorizado', 'autorizada', 'cleared', 'clearance']);
  final resto = [
    hay(const ['filed', 'file', 'filled']) || texto.toLowerCase().contains('plan de vuelo'),
    hay(const ['squawk', 'squak', 'codigo', 'código']),
    hay(const ['salida', 'departure']) && hay(const ['frecuencia', 'frequency']),
    hay(const ['nivel', 'level', 'pies', 'feet']),
    hay(const ['ascienda', 'climb']),
  ].where((x) => x).length;
  return (aut && resto >= 1) || resto >= 2;
}

// ---------------------------------------------------------------------------
// Ayudas compartidas con los ejercicios de reautorización y cambio de pista
// ---------------------------------------------------------------------------

/// ¿Se dijo el indicativo (aerolínea, o uno de sus alias, y su número)?
/// Devuelve la posición donde termina, o -1.
int buscarIndicativo(List<TokVoz> t, Aerolinea al, String numero, {bool soloAerolinea = false}) {
  final texto = ' ${t.map((x) => x.w).join(' ')} ';
  for (final alias in [al.nombre.toLowerCase(), ...al.alias]) {
    final palabras = palabrasConCifras(alias);
    if (palabras.isEmpty || !texto.contains(' ${palabras.join(' ')} ')) continue;
    var desde = 0;
    while (true) {
      final rel = buscarFrase(t.sublist(desde), palabras);
      if (rel < 0) break;
      final pos = desde + rel + palabras.length;
      if (soloAerolinea) return pos;
      final pn = buscarCifras(t, numero, desde: pos, hasta: pos + 3);
      if (pn >= 0) return pn + numero.length;
      desde = desde + rel + 1;
    }
  }
  return -1;
}

/// ¿Se dijo esta altitud en pies? Vale «5000», «cinco mil», «five thousand»,
/// «5 1000» (como lo deja el reconocedor). Devuelve la posición o -1.
int buscarMiles(List<TokVoz> t, int pies, {int desde = 0}) {
  final p = buscarCifras(t, '$pies', desde: desde);
  if (p >= 0) return p;
  if (pies % 1000 != 0) return -1;
  final miles = '${pies ~/ 1000}';
  var i = desde;
  while (true) {
    final pm = buscarCifras(t, miles, desde: i);
    if (pm < 0) return -1;
    final sig = pm + miles.length;
    if (sig < t.length && (t[sig].w == '1000' || const {'mil', 'thousand', 'tousand', 'thousands'}.contains(t[sig].w))) return pm;
    i = pm + 1;
  }
}
