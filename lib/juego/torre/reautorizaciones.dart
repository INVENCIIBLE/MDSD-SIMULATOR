// Ejercicio de reautorizaciones de salida (pedido de wellington, 2026-12-20,
// a partir de sus «Apuntes de torre Las Américas», parte 3).
//
// Un avión ya tiene puesta su salida normalizada (SID de la 18 o de la 36) y
// llega al punto de espera. Aproximación pide que se le dé otra salida: es una
// restricción de salida y se le dice al avión, en el idioma de su aerolínea:
//
//   «Avianca 121, reautorizado después de la salida, vire derecha rumbo 210
//    grados, mantenga 5000 pies inicial.»
//   «American 119, recleared after departure, right turn, heading 210,
//    maintain 5000 initially.»  (o «… maintain 5000 feet.»)
//
// o, en la variación, directo a un punto:
//
//   «… después de la salida, vire izquierda, directo a Malvin, ascienda a
//    5000 pies.»
//
// La revisión es local (palabra por palabra) y, si falta algo y hay
// servidor, Haiku lee lo que se oyó por si fue el reconocedor.

import 'dart:math';

import 'autorizaciones.dart';
import 'fraseologia.dart';
import 'motor_torre.dart' show destinosPorAerolinea, tipoPorAerolinea;
import 'salidas_sid.dart';

/// Qué pide Aproximación.
enum TipoReautorizacion { rumbo, directo }

/// Rumbo verdadero de cada pista (el de la carta: 18→36 ≈ 161° verdadero).
const Map<String, double> rumboVerdaderoPista = {'18': 161, '36': 341};

/// Rumbo magnético de la pista (lo que se ve en la brújula: 172° / 352°).
const Map<String, int> rumboMagneticoPista = {'18': 172, '36': 352};

/// Puntos a los que Aproximación puede mandar directo (los de las cartas SID
/// que tienen coordenadas; ni los SDxxx ni REXOL).
const List<String> puntosDirecto = ['IPSIX', 'OVUNA', 'SERTI', 'BACES', 'NUBIX', 'TIBEK', 'BRURY', 'KNAPS', 'COSCO'];

/// Altitudes iniciales que se piden.
const List<int> altitudesReautorizacion = [3000, 4000, 5000, 6000, 7000];

/// Cómo puede escribir el reconocedor cada punto (además del nombre).
const Map<String, List<String>> _puntoOido = {
  'IPSIX': ['ipsix', 'ipsics', 'ipsis', 'ipsiks', 'ip six', 'ip 6', 'ips 6', 'hips six', 'epsix'],
  'OVUNA': ['ovuna', 'obuna', 'o vuna', 'ovina', 'ovuma', 'oh buna'],
  'SERTI': ['serti', 'sorti', 'certi', 'sertí', 'serty', 'sir tea', 'sir t'],
  'BACES': ['baces', 'bases', 'basis', 'baceys', 'vases', 'bace', 'base'],
  'NUBIX': ['nubix', 'nubics', 'nubis', 'new bix', 'nubiks', 'new bics', 'nobix'],
  'TIBEK': ['tibek', 'tibeck', 'tibet', 'ti bek', 'teabek', 'tibec', 'tybek'],
  'BRURY': ['brury', 'brewery', 'brury', 'bruri', 'brori', 'bury', 'brurry'],
  'KNAPS': ['knaps', 'naps', 'snaps', 'knap', 'knabs', 'nabs'],
  'COSCO': ['cosco', 'costco', 'cosko', 'kosko', 'kosco', 'cos co'],
};

/// Ángulo de [desde] a [hasta] (grados verdaderos), con coordenadas de la carta.
double _marcacion(List<double> desde, List<double> hasta) {
  final lat1 = desde[0] * pi / 180, lat2 = hasta[0] * pi / 180;
  final dLon = -(hasta[1] - desde[1]) * pi / 180; // longitudes W
  final y = sin(dLon) * cos(lat2);
  final x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon);
  return (atan2(y, x) * 180 / pi + 360) % 360;
}

/// Hacia qué lado vira un avión que despega de [pista] para ir directo a
/// [punto]: 'derecha', 'izquierda', o null si queda casi de frente o atrás
/// (no sirve para el ejercicio).
String? giroHaciaPunto(String pista, String punto) {
  final umbral = coordenadasSid[pista == '18' ? 'RW18' : 'RW36'];
  final c = coordenadasSid[punto];
  if (umbral == null || c == null) return null;
  var rel = _marcacion(umbral, c) - rumboVerdaderoPista[pista]!;
  rel = (rel + 540) % 360 - 180; // (-180, 180]
  if (rel.abs() < 25 || rel.abs() > 165) return null;
  return rel > 0 ? 'derecha' : 'izquierda';
}

/// Un avión al que hay que reautorizar.
class Reautorizacion {
  final String aerolinea; // CMP
  final String numero; // 242
  final String tipo;
  final String destino;
  final String pista; // 18 o 36
  final String sid; // la que ya tenía (BRURY5J)
  final TipoReautorizacion clase;
  final String giro; // 'derecha' o 'izquierda'
  final int rumbo; // si clase == rumbo
  final String punto; // si clase == directo
  final int altitud; // pies
  const Reautorizacion({
    required this.aerolinea,
    required this.numero,
    required this.tipo,
    required this.destino,
    required this.pista,
    required this.sid,
    required this.clase,
    required this.giro,
    this.rumbo = 0,
    this.punto = '',
    required this.altitud,
  });

  String get id => '$aerolinea$numero';
  Aerolinea get datosAerolinea => aerolineaPorCodigo(aerolinea)!;
  String get nombreAerolinea => datosAerolinea.nombre;
  bool get ingles => datosAerolinea.ingles;
  String get indicativo => '$nombreAerolinea $numero';
  bool get esRumbo => clase == TipoReautorizacion.rumbo;
  bool get derecha => giro == 'derecha';
  String get rumboTxt => rumbo.toString().padLeft(3, '0');

  /// Punto como se pronuncia (MALVN → Malvin; el resto igual, en mayúsculas
  /// iniciales).
  String get puntoDicho => punto.isEmpty ? '' : '${punto[0]}${punto.substring(1).toLowerCase()}';

  /// Lo que pide Aproximación (siempre en español: es la coordinación con
  /// la torre).
  String pedidoAproximacion() => esRumbo
      ? 'Torre, Aproximación: el $indicativo, después de la salida que vire a la $giro rumbo $rumboTxt, inicial $altitud pies.'
      : 'Torre, Aproximación: el $indicativo, después de la salida que vire a la $giro directo a $punto, que ascienda a $altitud pies.';

  /// La reautorización correcta, escrita.
  String frase() {
    if (ingles) {
      final lado = derecha ? 'right' : 'left';
      return esRumbo
          ? '$indicativo, recleared after departure, $lado turn, heading $rumboTxt, maintain $altitud feet initially.'
          : '$indicativo, recleared after departure, $lado turn, direct $puntoDicho, climb $altitud feet.';
    }
    return esRumbo
        ? '$indicativo, reautorizado después de la salida, vire $giro rumbo $rumboTxt grados, mantenga $altitud pies inicial.'
        : '$indicativo, reautorizado después de la salida, vire $giro, directo a $puntoDicho, ascienda a $altitud pies.';
  }

  /// Colación del piloto (texto, hablado).
  (String, String) colacion() {
    final num = cifrasDichas(numero, ingles);
    final alt = ingles ? '${cifrasDichas('${altitud ~/ 1000}', true)} thousand' : altitud ~/ 1000 == 1 ? 'mil' : '${cifrasDichas('${altitud ~/ 1000}', false)} mil';
    if (ingles) {
      final lado = derecha ? 'right' : 'left';
      final t = esRumbo
          ? 'Recleared after departure, $lado turn heading $rumboTxt, maintain $altitud initially, $indicativo.'
          : 'Recleared after departure, $lado turn direct $puntoDicho, climb $altitud feet, $indicativo.';
      final h = esRumbo
          ? 'Recleared after departure, $lado turn heading ${cifrasDichas(rumboTxt, true)}, maintain $alt initially, $nombreAerolinea $num.'
          : 'Recleared after departure, $lado turn direct $puntoDicho, climb $alt feet, $nombreAerolinea $num.';
      return (t, h);
    }
    final t = esRumbo
        ? 'Reautorizado después de la salida, viramos $giro rumbo $rumboTxt, mantenemos $altitud pies inicial, $indicativo.'
        : 'Reautorizado después de la salida, viramos $giro directo a $puntoDicho, ascendemos a $altitud pies, $indicativo.';
    final h = esRumbo
        ? 'Reautorizado después de la salida, viramos $giro rumbo ${cifrasDichas(rumboTxt, false)}, mantenemos $alt pies inicial, $nombreAerolinea $num.'
        : 'Reautorizado después de la salida, viramos $giro directo a $puntoDicho, ascendemos a $alt pies, $nombreAerolinea $num.';
    return (t, h);
  }

  /// El piloto avisa que está listo en el punto de espera (texto, hablado).
  (String, String) llamada() {
    final num = cifrasDichas(numero, ingles);
    final sidTxt = sidEscrita(sid);
    if (ingles) {
      return (
        '$torreEn, $indicativo, holding point runway $pista, ready, $sidTxt departure.',
        '$torreEn, $nombreAerolinea $num, holding point runway ${cifrasDichas(pista, true)}, ready, ${sidTxt.replaceAll(RegExp(r'\d'), cifrasDichas(RegExp(r'\d').firstMatch(sid)?[0] ?? '', true))} departure.'
      );
    }
    return (
      '$nombreTorre, $indicativo, en punto de espera pista $pista, listos, salida $sidTxt.',
      '$nombreTorre, $nombreAerolinea $num, en punto de espera pista ${cifrasDichas(pista, false)}, listos, salida ${sidTxt.replaceAll(RegExp(r'\d'), cifrasDichas(RegExp(r'\d').firstMatch(sid)?[0] ?? '', false))}.'
    );
  }

  /// Lo esperado de cada parte, para Haiku.
  Map<String, String> esperadoHaiku() => {
        'indicativo': 'nombra al $indicativo (aerolínea $nombreAerolinea, vuelo $numero; las cifras pueden ir juntas o una por una)',
        'reautorizado': ingles
            ? 'dice que está reautorizado después de la salida: recleared after departure (o re-cleared, after the departure)'
            : 'dice que está reautorizado después de la salida (o re autorizado, después de salida)',
        'giro': 'dice que el viraje es a la ${derecha ? 'derecha (right)' : 'izquierda (left)'}; vale vire, gire o turn; no vale el otro lado',
        'destino': esRumbo
            ? 'da el rumbo $rumboTxt (heading); vale $rumbo, ${rumboTxt.split('').join(' ')} o en palabras, con o sin «grados»; no vale otro rumbo'
            : 'manda directo al punto $punto (direct $punto); vale el nombre escrito como suena; no vale otro punto',
        'altitud': 'da la altitud $altitud pies: ${ingles ? 'maintain o climb' : 'mantenga o ascienda'} $altitud (o ${altitud ~/ 1000} mil, ${altitud ~/ 1000} thousand), con o sin pies/feet y con o sin inicial/initially; no vale otra altitud',
      };
}

/// Ejemplos fijos (los de los apuntes).
const ejemploReautEspanol = Reautorizacion(
    aerolinea: 'AVA', numero: '121', tipo: 'A320', destino: 'SKBO', pista: '36', sid: 'SERTI5L',
    clase: TipoReautorizacion.rumbo, giro: 'derecha', rumbo: 210, altitud: 5000);
const ejemploReautIngles = Reautorizacion(
    aerolinea: 'AAL', numero: '119', tipo: 'B738', destino: 'KMIA', pista: '36', sid: 'IPSIX5L',
    clase: TipoReautorizacion.rumbo, giro: 'derecha', rumbo: 210, altitud: 5000);

/// Rumbo al azar hacia ese lado, entre 30° y 120° de la pista, en decenas.
int rumboAlAzar(String pista, String giro, Random r) {
  final base = rumboMagneticoPista[pista]!;
  final grados = 30 + r.nextInt(10) * 10; // 30…120
  var h = giro == 'derecha' ? base + grados : base - grados;
  h = ((h / 10).round() * 10) % 360;
  return h == 0 ? 360 : h;
}

Reautorizacion _nueva(String aerolinea, String pista, TipoReautorizacion clase, Random r, Set<String> usados) {
  final al = aerolineaPorCodigo(aerolinea)!;
  while (true) {
    final numero = al.carga ? '${1000 + r.nextInt(9000)}' : '${r.nextInt(3) == 0 ? 1000 + r.nextInt(9000) : 100 + r.nextInt(900)}';
    if (usados.contains('$aerolinea$numero')) continue;
    final destinos = destinosPorAerolinea[aerolinea] ?? const ['KMIA'];
    final destino = destinos[r.nextInt(destinos.length)];
    final sid = sidPara(destino, pista: pista);
    final altitud = altitudesReautorizacion[r.nextInt(altitudesReautorizacion.length)];
    if (clase == TipoReautorizacion.rumbo) {
      final giro = r.nextBool() ? 'derecha' : 'izquierda';
      return Reautorizacion(
          aerolinea: aerolinea, numero: numero, tipo: tipoPorAerolinea[aerolinea] ?? 'A320', destino: destino, pista: pista, sid: sid,
          clase: clase, giro: giro, rumbo: rumboAlAzar(pista, giro, r), altitud: altitud);
    }
    // Directo a un punto que no sea el final de su propia SID.
    final fin = sidPorNombre(sid)?.fin;
    final puntos = [for (final p in puntosDirecto) if (p != fin && giroHaciaPunto(pista, p) != null) p];
    final punto = puntos[r.nextInt(puntos.length)];
    return Reautorizacion(
        aerolinea: aerolinea, numero: numero, tipo: tipoPorAerolinea[aerolinea] ?? 'A320', destino: destino, pista: pista, sid: sid,
        clase: clase, giro: giroHaciaPunto(pista, punto)!, punto: punto, altitud: altitud);
  }
}

/// Una ronda de [cantidad] aviones al azar, en inglés o en español (al menos
/// uno de cada idioma), mitad con rumbo y mitad directo a un punto.
/// [pista]: '18', '36' o null (las dos, al azar por avión).
List<Reautorizacion> nuevaRondaReautorizaciones({Random? azar, String? pista, int cantidad = 6, Set<String> evitar = const {}}) {
  final r = azar ?? Random();
  final usados = {...evitar};
  final todas = [...aerolineasEspanol, ...aerolineasIngles];
  final aerolineas = <String>[
    aerolineasEspanol[r.nextInt(aerolineasEspanol.length)],
    aerolineasIngles[r.nextInt(aerolineasIngles.length)],
    for (var i = 2; i < cantidad; i++) todas[r.nextInt(todas.length)],
  ]..shuffle(r);
  final clases = [for (var i = 0; i < cantidad; i++) i.isEven ? TipoReautorizacion.rumbo : TipoReautorizacion.directo]..shuffle(r);
  final lista = <Reautorizacion>[];
  for (var i = 0; i < cantidad; i++) {
    final p = pista ?? (r.nextBool() ? '18' : '36');
    final a = _nueva(aerolineas[i], p, clases[i], r, usados);
    usados.add(a.id);
    lista.add(a);
  }
  return lista;
}

// ---------------------------------------------------------------------------
// Revisión
// ---------------------------------------------------------------------------

/// Partes de una reautorización que se revisan, en orden.
enum ParteReaut { idioma, indicativo, reautorizado, giro, destino, altitud }

String nombreParteReaut(ParteReaut p, Reautorizacion a) => switch (p) {
      ParteReaut.idioma => 'Idioma de la aerolínea',
      ParteReaut.indicativo => 'Indicativo',
      ParteReaut.reautorizado => a.ingles ? 'Recleared after departure' : 'Reautorizado después de la salida',
      ParteReaut.giro => a.ingles ? 'Right / left turn' : 'Vire derecha / izquierda',
      ParteReaut.destino => a.esRumbo ? (a.ingles ? 'Heading' : 'Rumbo') : (a.ingles ? 'Direct (punto)' : 'Directo a (punto)'),
      ParteReaut.altitud => a.ingles ? 'Maintain / climb (altitud)' : 'Mantenga / ascienda (altitud)',
    };

/// Resultado de revisar una reautorización (o cualquier llamada por partes).
class RevisionPartes<P extends Enum> {
  final Map<P, bool> partes;
  final Map<P, String> motivos;
  final bool porHaiku;
  const RevisionPartes(this.partes, this.motivos, {this.porHaiku = false});
  bool get completa => partes.values.every((v) => v);
  int get buenas => partes.values.where((v) => v).length;
  int get total => partes.length;
  List<P> get faltan => [for (final e in partes.entries) if (!e.value) e.key];

  /// Cuenta como dicha la parte que Haiku encontró (menos las de [noHaiku]).
  RevisionPartes<P> conHaiku(Map<String, bool> haiku, {Set<P> noHaiku = const {}}) {
    final p = {...partes};
    final m = {...motivos};
    var cambio = false;
    for (final parte in p.keys.toList()) {
      if (noHaiku.contains(parte) || p[parte] == true) continue;
      if (haiku[parte.name] == true) {
        p[parte] = true;
        m.remove(parte);
        cambio = true;
      }
    }
    return RevisionPartes<P>(p, m, porHaiku: porHaiku || cambio);
  }
}

/// ¿Se dijo el punto [punto]? (nombre o como lo suele escribir el
/// reconocedor; une hasta tres palabras seguidas).
bool dijoPunto(List<TokVoz> t, String punto) {
  final nombre = punto.toLowerCase();
  final formas = {nombre, ...?_puntoOido[punto]}.map((f) => palabrasConCifras(f).join('')).toSet();
  for (var i = 0; i < t.length; i++) {
    var junto = '';
    for (var k = 0; k < 3 && i + k < t.length; k++) {
      junto += t[i + k].w;
      for (final f in formas) {
        if (junto == f) return true;
        if (f.length >= 5 && (junto.length - f.length).abs() <= 1 && distanciaPalabras(junto, f, 1) <= 1) return true;
      }
    }
  }
  return false;
}

/// Revisa lo que dijo el estudiante para la reautorización [a].
RevisionPartes<ParteReaut> revisarReautorizacion(Reautorizacion a, String oido) {
  final t = tokensVoz(oido);
  final partes = <ParteReaut, bool>{};
  final motivos = <ParteReaut, String>{};
  final en = a.ingles;
  void marcar(ParteReaut p, bool ok, String motivo) {
    partes[p] = ok;
    if (!ok) motivos[p] = motivo;
  }

  final idioma = idiomaDe(oido);
  marcar(ParteReaut.idioma, idioma == null || idioma == (en ? 'en' : 'es'),
      en ? '${a.nombreAerolinea} habla inglés: va en inglés.' : '${a.nombreAerolinea} habla español: va en español.');

  final pi = buscarIndicativo(t, a.datosAerolinea, a.numero);
  final soloAl = buscarIndicativo(t, a.datosAerolinea, a.numero, soloAerolinea: true);
  marcar(ParteReaut.indicativo, pi >= 0, soloAl < 0 ? 'No se oyó «${a.nombreAerolinea}».' : 'No se oyó el número de vuelo ${a.numero}.');

  // Reautorizado después de la salida / recleared after departure.
  final bool reaut, despues;
  if (en) {
    reaut = buscarPalabra(t, const ['recleared', 'recleard', 'recleaned', 'reclear', 'recliared'], tope: 2) >= 0 ||
        buscarFrase(t, const ['re', 'cleared']) >= 0 ||
        buscarFrase(t, const ['re', 'clear']) >= 0;
    despues = buscarFrase(t, const ['after', 'departure']) >= 0 || buscarFrase(t, const ['after', 'the', 'departure']) >= 0;
  } else {
    reaut = buscarPalabra(t, const ['reautorizado', 'reautorizada', 'reautorizo', 'rautorizado'], tope: 2) >= 0 ||
        buscarFrase(t, const ['re', 'autorizado']) >= 0;
    despues = buscarFrase(t, const ['despues', 'de', 'la', 'salida']) >= 0 || buscarFrase(t, const ['despues', 'de', 'salida']) >= 0;
  }
  marcar(ParteReaut.reautorizado, reaut && despues,
      !reaut
          ? (en ? 'Falta «recleared».' : 'Falta «reautorizado».')
          : (en ? 'Falta «after departure».' : 'Falta «después de la salida».'));

  // Giro.
  final lado = en ? (a.derecha ? 'right' : 'left') : (a.derecha ? 'derecha' : 'izquierda');
  final otro = en ? (a.derecha ? 'left' : 'right') : (a.derecha ? 'izquierda' : 'derecha');
  final pLado = buscarPalabra(t, [lado], tope: a.derecha || en ? 1 : 2);
  final pOtro = buscarPalabra(t, [otro], tope: 1);
  marcar(ParteReaut.giro, pLado >= 0 && pOtro < 0,
      pOtro >= 0 ? 'El giro es a la ${a.giro}${en ? ' ($lado turn)' : ''}, no a la ${a.derecha ? 'izquierda' : 'derecha'}.' : 'Falta el giro: ${en ? '$lado turn' : 'vire $lado'}.');

  // Rumbo o punto.
  if (a.esRumbo) {
    final pr = buscarPalabra(t, en ? const ['heading', 'hedding', 'heding', 'header'] : const ['rumbo', 'rumba', 'rumbos'], tope: 2);
    final valor = pr >= 0 && (buscarCifras(t, a.rumboTxt, desde: pr, hasta: pr + 5) >= 0 || buscarCifras(t, '${a.rumbo}', desde: pr, hasta: pr + 5) >= 0);
    marcar(ParteReaut.destino, valor,
        pr < 0 ? (en ? 'Falta «heading ${a.rumboTxt}».' : 'Falta «rumbo ${a.rumboTxt} grados».') : 'El rumbo es ${a.rumboTxt}.');
  } else {
    final pd = buscarPalabra(t, en ? const ['direct', 'directly', 'derect'] : const ['directo', 'directa', 'direct'], tope: 1);
    final punto = dijoPunto(t, a.punto);
    marcar(ParteReaut.destino, pd >= 0 && punto,
        pd < 0 ? (en ? 'Falta «direct ${a.punto}».' : 'Falta «directo a ${a.punto}».') : 'El punto es ${a.punto}.');
  }

  // Altitud con mantenga/ascienda.
  final pv = buscarPalabra(t, en ? const ['maintain', 'maintained', 'mantain', 'climb', 'clime', 'climbing'] : const ['mantenga', 'mantener', 'mantengo', 'ascienda', 'asciende', 'ascender', 'suba'], tope: 2);
  final palt = buscarMiles(t, a.altitud);
  marcar(ParteReaut.altitud, pv >= 0 && palt >= 0,
      pv < 0
          ? (en ? 'Falta «${a.esRumbo ? 'maintain' : 'climb'} ${a.altitud}».' : 'Falta «${a.esRumbo ? 'mantenga' : 'ascienda a'} ${a.altitud} pies».')
          : 'La altitud es ${a.altitud} pies.');
  return RevisionPartes<ParteReaut>(partes, motivos);
}
