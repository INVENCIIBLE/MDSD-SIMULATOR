// Ejercicio de autorizaciones ATC (pedido de wellington, 2026-12-17).
//
// Como si la pista en uso fuera la 36: cada tránsito sale por una de las SID
// 5L (IPSIX, OVUNA, SERTI, BACES, NUBIX, TIBEK). El estudiante dice seis
// autorizaciones, tres en español y tres en inglés, cada una en el idioma de
// la aerolínea, con este formato:
//
//   COPA 242 AUTORIZADO A MIKE PAPA TANGO OSCAR RUTA PLAN DE VUELO, ASCIENDA
//   VÍA LA SALIDA IPSIX 5 LIMA A NIVEL DE VUELO TRES TRES CERO, CÓDIGO CUATRO
//   CERO DOS UNO, FRECUENCIA DE SALIDA UNO DOS CUATRO DECIMAL TRES
//
//   JETBLUE ONE ONE NINER CLEARED TO KILO MIKE INDIA ALFA AS FILED, CLIMB VIA
//   THE SID NUBIX FIVE LIMA TO FLIGHT LEVEL 320, SQUAWK 4031, DEPARTURE
//   FREQUENCY ONE ONE NINER DECIMAL THREE
//
// La revisión es local (palabra por palabra, tolerante a los errores comunes
// del reconocedor). Si algo no aparece y hay servidor, Haiku lee lo que se
// oyó por si fue el reconocedor el que lo escribió mal.

import 'dart:math';

import 'fraseologia.dart';
import 'motor_torre.dart' show destinosPorAerolinea, tipoPorAerolinea;
import 'salidas_sid.dart';

/// Ciudad de cada destino (para la llamada del piloto).
const Map<String, String> ciudadDestino = {
  'MPTO': 'Tocumen', 'SKBO': 'Bogotá', 'SKRG': 'Medellín', 'SPJC': 'Lima', 'SEQM': 'Quito', 'MMMX': 'México',
  'MGGT': 'Guatemala', 'MROC': 'San José', 'MKJP': 'Kingston', 'TNCC': 'Curazao', 'TNCA': 'Aruba', 'TNCM': 'San Martín',
  'TJSJ': 'San Juan', 'KJFK': 'New York', 'KEWR': 'Newark', 'KBOS': 'Boston', 'KPHL': 'Philadelphia', 'KMIA': 'Miami',
  'KFLL': 'Fort Lauderdale', 'KMCO': 'Orlando', 'KATL': 'Atlanta', 'KCLT': 'Charlotte', 'KIAD': 'Washington',
  'KSDF': 'Louisville', 'KMEM': 'Memphis', 'LEMD': 'Madrid',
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
  });

  /// Con la pista 18 no hay SID: «ascienda a nivel de vuelo…».
  bool get conSid => sid.isNotEmpty;

  /// La misma autorización con otro nivel (o en otro idioma).
  Autorizacion copiaCon({String? nivel, bool? idiomaIngles}) => Autorizacion(
      aerolinea: aerolinea,
      numero: numero,
      tipo: tipo,
      destino: destino,
      sid: sid,
      nivel: nivel ?? this.nivel,
      codigo: codigo,
      frecuencia: frecuencia,
      idiomaIngles: idiomaIngles ?? this.idiomaIngles);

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
        'destino': '$destino (${letrasOaci(destino)})',
        'ruta': ingles ? 'as filed' : 'ruta plan de vuelo',
        if (conSid) 'sid': sidEscrita(sid),
        'nivel': enPies ? (ingles ? '15000 feet (one five thousand feet)' : '15000 pies (uno cinco mil pies)') : 'nivel de vuelo $nivel',
        'codigo': codigo,
        'frecuencia': frecuencia,
      };
}

/// Ejemplos fijos del cuadro de ayuda (los de wellington).
const ejemploEspanol = Autorizacion(
    aerolinea: 'CMP', numero: '242', tipo: 'B738', destino: 'MPTO', sid: 'IPSIX5L', nivel: '330', codigo: '4021', frecuencia: '124.3');
const ejemploIngles = Autorizacion(
    aerolinea: 'JBU', numero: '119', tipo: 'A320', destino: 'KMIA', sid: 'NUBIX5L', nivel: '150', codigo: '4031', frecuencia: '119.3');

/// Código de transpondedor al azar: cuatro cifras octales, nunca 00xx ni de
/// emergencia (7500, 7600, 7700).
String codigoAlAzar(Random r) {
  while (true) {
    final c = [for (var i = 0; i < 4; i++) r.nextInt(8)].join();
    if (c.startsWith('00') || c == '7500' || c == '7600' || c == '7700' || c == '1200' || c == '2000') continue;
    return c;
  }
}

String _nivelPara(String destino, Random r) {
  const corto = {'TJSJ', 'TNCM', 'TNCC', 'TNCA', 'MKJP'};
  const largo = {'LEMD', 'SPJC', 'SEQM', 'MMMX'};
  final opciones = corto.contains(destino)
      ? ['210', '230', '250', '270']
      : largo.contains(destino)
          ? ['350', '360', '370', '380', '390']
          : ['300', '310', '320', '330', '340', '350', '360', '370'];
  return opciones[r.nextInt(opciones.length)];
}

Autorizacion _transito(String aerolinea, Random r, Set<String> usados) {
  final al = aerolineaPorCodigo(aerolinea)!;
  while (true) {
    final numero = al.carga ? '${1000 + r.nextInt(9000)}' : '${r.nextInt(3) == 0 ? 1000 + r.nextInt(9000) : 100 + r.nextInt(900)}';
    if (usados.contains('$aerolinea$numero')) continue;
    final destinos = destinosPorAerolinea[aerolinea] ?? const ['KMIA'];
    final destino = destinos[r.nextInt(destinos.length)];
    final frecuencia = frecuenciasSalida[r.nextInt(frecuenciasSalida.length)];
    return Autorizacion(
      aerolinea: aerolinea,
      numero: numero,
      tipo: tipoPorAerolinea[aerolinea] ?? 'A320',
      destino: destino,
      sid: sidPara(destino),
      nivel: frecuencia == '119.3' ? '150' : _nivelPara(destino, r),
      codigo: codigoAlAzar(r),
      frecuencia: frecuencia,
    );
  }
}

/// Seis tránsitos distintos: tres que hablan español y tres que hablan
/// inglés, en orden mezclado. [evitar]: indicativos de rondas anteriores que
/// no deben repetirse.
List<Autorizacion> nuevaRonda({Random? azar, Set<String> evitar = const {}}) {
  final r = azar ?? Random();
  final usados = {...evitar};
  final codigos = <String>{};
  List<String> tres(List<String> lista) => ([...lista]..shuffle(r)).take(3).toList();
  final lista = <Autorizacion>[];
  for (final al in [...tres(aerolineasEspanol), ...tres(aerolineasIngles)]) {
    var a = _transito(al, r, usados);
    while (codigos.contains(a.codigo)) {
      a = _transito(al, r, usados);
    }
    usados.add(a.id);
    codigos.add(a.codigo);
    lista.add(a);
  }
  lista.shuffle(r);
  return lista;
}

// ---------------------------------------------------------------------------
// Revisión de lo que dijo el estudiante
// ---------------------------------------------------------------------------

/// Partes de una autorización que se revisan, en orden.
enum Parte { idioma, indicativo, limite, ruta, sid, nivel, codigo, frecuencia }

String nombreParte(Parte p) => switch (p) {
      Parte.idioma => 'Idioma de la aerolínea',
      Parte.indicativo => 'Indicativo',
      Parte.limite => 'Autorizado a (destino en letras OACI)',
      Parte.ruta => 'Ruta plan de vuelo / as filed',
      Parte.sid => 'Ascienda vía la salida (SID)',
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
      if (parte == Parte.idioma || p[parte] == true) continue;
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
  'quilo': 'k', 'lima': 'l', 'mike': 'm', 'maik': 'm', 'maic': 'm', 'november': 'n', 'noviembre': 'n', 'oscar': 'o',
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

const Set<String> _saltarEnCifras = {'decimal', 'punto', 'point', 'coma', 'dot', 'con'};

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
  final posNumero = posAerolinea < 0 ? -1 : buscarCifras(t, a.numero, desde: posAerolinea, hasta: posAerolinea + 3);
  marcar(Parte.indicativo, posAerolinea >= 0 && posNumero >= 0,
      posAerolinea < 0 ? 'No se oyó «${a.nombreAerolinea}».' : 'No se oyó el número de vuelo ${a.numero}.');

  // Autorizado a + destino en letras OACI.
  final posAut = buscarPalabra(t, en ? const ['cleared', 'clear', 'clearance', 'clean'] : const ['autorizado', 'autorizada', 'autorizo'], tope: 2);
  final posDestino = buscarLetras(t, a.destino);
  marcar(Parte.limite, posAut >= 0 && posDestino >= 0,
      posAut < 0
          ? (en ? 'Falta «cleared to».' : 'Falta «autorizado a».')
          : 'El destino es ${a.destino}: ${letrasOaci(a.destino)}.');

  // Ruta.
  final bool ruta;
  if (en) {
    ruta = buscarPalabra(t, const ['filed', 'file', 'filled', 'fild', 'failed', 'field', 'fired', 'filet', 'fail']) >= 0;
  } else {
    ruta = buscarFrase(t, const ['plan', 'de', 'vuelo']) >= 0 || buscarFrase(t, const ['plan', 'vuelo']) >= 0;
  }
  marcar(Parte.ruta, ruta, en ? 'Falta «as filed».' : 'Falta «ruta plan de vuelo».');

  // SID: nombre del punto, 5 y Lima, con «ascienda vía la salida» / «climb via the SID».
  // Con la pista 18 no hay SID y no se revisa.
  if (a.conSid) _revisarSid(a, t, en, marcar);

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
  final asciende = buscarPalabra(t, en ? const ['climb', 'clime', 'climbing'] : const ['ascienda', 'asciende', 'ascender', 'suba'], tope: 2) >= 0;
  marcar(Parte.sid, posSid >= 0 && serie && asciende,
      posSid < 0
          ? 'La salida es la ${sidEscrita(a.sid)}.'
          : !serie
              ? 'Diga la salida completa: ${sidEscrita(a.sid)}.'
              : (en ? 'Falta «climb via the SID».' : 'Falta «ascienda vía la salida».'));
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
    final nivelOk = posNivel >= 0 && buscarCifras(t, a.nivel, desde: posNivel, hasta: posNivel + 5) >= 0;
    marcar(Parte.nivel, nivelOk,
        posNivel < 0 ? (en ? 'Falta «flight level ${a.nivel}».' : 'Falta «a nivel de vuelo ${a.nivel}».') : 'El nivel es ${a.nivel}.');
  }

  // Código.
  final posCodigo = buscarPalabra(t, en ? const ['squawk', 'squak', 'squack', 'squad', 'squat', 'squark', 'skuak', 'scuac'] : const ['codigo', 'transpondedor'], tope: 2);
  final codigoOk = posCodigo >= 0 && buscarCifras(t, a.codigo, desde: posCodigo, hasta: posCodigo + 6) >= 0;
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
