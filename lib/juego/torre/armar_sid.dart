// Ejercicio «Arme la salida», en dos pasos: primero los puntos de la carta
// (se señala uno y se dice su nombre) y después las rutas: el estudiante arma,
// punto por punto, la SID de la pista 36 que trae el plan de vuelo, y el avión
// la vuela.
//
// Fuente: AIP República Dominicana, MDSD AD 2-27-4 a 2-27-7 (AIRAC 9-26). Los
// puntos y las restricciones están en salidas_sid.dart.

import 'dart:math';

import 'motor_torre.dart' show P;
import 'salidas_sid.dart';

/// Geometría de la pista 36 con el umbral en (0,0): x al este, y al norte.
final SalidasSid mapaSid36 = () {
  final a = coordenadasSid['RW36']!, b = coordenadasSid['RW18']!;
  return SalidasSid(const P(0, 0), P(-(b[1] - a[1]) * 60 * 1852 * cos(a[0] * pi / 180), (b[0] - a[0]) * 60 * 1852));
}();

/// Puntos que se pueden marcar: los de las seis SID, en orden alfabético.
final List<String> puntosSid36 = {for (final s in sids36) for (final p in s.puntos) p.nombre}.toList()..sort();

/// Costa de la carta, de oeste a este (latitud N, longitud W). Aproximada:
/// medida sobre el dibujo, solo para orientarse.
const List<List<double>> costaSid = [
  [18.298, 70.163], [18.359, 70.122], [18.385, 70.097], [18.406, 70.063], [18.416, 70.015], [18.432, 69.965],
  [18.439, 69.916], [18.446, 69.873], [18.432, 69.823], [18.439, 69.781], [18.455, 69.741], [18.442, 69.720],
  [18.410, 69.702], [18.394, 69.681], [18.390, 69.660], [18.403, 69.656], [18.435, 69.661], [18.449, 69.649],
  [18.450, 69.610], [18.435, 69.578], [18.408, 69.546], [18.401, 69.507], [18.410, 69.468], [18.426, 69.432],
  [18.430, 69.383], [18.432, 69.344], [18.440, 69.329], [18.423, 69.305], [18.419, 69.255], [18.420, 69.198],
  [18.408, 69.138],
];

/// Las SID de la 36 que pasan por un punto, según la tabla.
List<Sid> sidsPor(String punto) => [for (final s in sids36) if (s.puntos.any((p) => p.nombre == punto)) s];

/// Ronda para aprenderse los puntos. El que no sale a la primera vuelve al
/// final de la fila; termina cuando todos salieron a la primera.
class RondaPuntos {
  final List<String> _fila;
  final Set<String> sabidos = {};

  /// Último nombre equivocado para el punto actual.
  String? fallado;

  /// Ya se sabe cuál es: acertó o pidió verlo ([visto]).
  bool resuelto = false, visto = false;
  bool _aLaPrimera = true;

  RondaPuntos([Random? azar]) : _fila = [...puntosSid36]..shuffle(azar ?? Random());

  bool get terminada => _fila.isEmpty;
  String get actual => _fila.first;

  void responder(String nombre) {
    if (terminada || resuelto) return;
    if (nombre == actual) {
      resuelto = true;
      fallado = null;
    } else {
      fallado = nombre;
      _aLaPrimera = false;
    }
  }

  void ver() {
    if (terminada || resuelto) return;
    resuelto = visto = true;
    _aLaPrimera = false;
    fallado = null;
  }

  void siguiente() {
    if (terminada || !resuelto) return;
    final n = _fila.removeAt(0);
    _aLaPrimera ? sabidos.add(n) : _fila.add(n);
    resuelto = visto = false;
    _aLaPrimera = true;
  }
}

/// Plan de vuelo del ejercicio.
class PlanSid {
  final String indicativo, tipo, destino, sid;
  const PlanSid(this.indicativo, this.tipo, this.destino, this.sid);
  Sid get salida => sidPorNombre(sid)!;
  String get ruta => '$sid ${salida.fin} DCT ${fijoSalida(destino)} DCT';
}

/// Uno por SID; el destino usa la misma salida que en el simulador.
const List<PlanSid> planesSid = [
  PlanSid('DAL1863', 'B739', 'KJFK', 'NUBIX5L'),
  PlanSid('JBU1534', 'A320', 'TJSJ', 'TIBEK5L'),
  PlanSid('DAL1905', 'B738', 'KATL', 'BACES5L'),
  PlanSid('JBU106', 'A320', 'KMCO', 'IPSIX5L'),
  PlanSid('AVA641', 'A320', 'MGGT', 'OVUNA5L'),
  PlanSid('CMP820', 'B738', 'MPTO', 'SERTI5L'),
];

/// Viraje en [aqui] viniendo de [antes] hacia [luego]. Menos de 10° cuenta
/// como recto (KNAPS–BACES cambia 1° y SD214–NUBIX, 6°).
GiroSalida giroEn(P antes, P aqui, P luego) {
  final a = aqui - antes, b = luego - aqui;
  final g = atan2(a.x * b.y - a.y * b.x, a.x * b.x + a.y * b.y) * 180 / pi;
  return g.abs() < 10 ? GiroSalida.rumboPista : (g > 0 ? GiroSalida.izquierda : GiroSalida.derecha);
}

enum FalloRuta { ninguno, punto, corta, sobra }

class RevisionRuta {
  /// Cuántos de los puntos marcados están bien, desde el primero.
  final int bien;
  final FalloRuta fallo;
  final String mensaje;
  const RevisionRuta(this.bien, this.fallo, this.mensaje);
  bool get correcta => fallo == FalloRuta.ninguno;
}

/// Compara la ruta marcada con la SID y dice dónde está el primer error.
///
/// COSCO antes de KNAPS vale igual que ir directo a KNAPS: el dibujo de la
/// carta pasa por COSCO, pero la tabla solo lo lleva en NUBIX y TIBEK.
RevisionRuta revisarRuta(Sid s, List<String> marcada) {
  final buena = [for (final p in s.puntos) p.nombre];
  if (buena.first == 'KNAPS' && marcada.isNotEmpty && marcada.first == 'COSCO') buena.insert(0, 'COSCO');
  var n = 0;
  while (n < marcada.length && n < buena.length && marcada[n] == buena[n]) {
    n++;
  }
  if (n == buena.length && n == marcada.length) {
    return RevisionRuta(n, FalloRuta.ninguno, 'La ${s.escrito} es así.');
  }
  final desde = n == 0 ? 'la pista' : marcada[n - 1];
  if (n == marcada.length) {
    return RevisionRuta(n, FalloRuta.corta, n == 0 ? 'No marcó ningún punto.' : 'Iba bien, pero la ruta se queda corta: termina en $desde y la ${s.escrito} sigue.');
  }
  final mal = marcada[n];
  if (n == buena.length) {
    return RevisionRuta(n, FalloRuta.sobra, 'La ${s.escrito} termina en $desde. Sobra $mal.');
  }
  final g = mapaSid36.puntos;
  final aqui = n == 0 ? mapaSid36.finPista : g[marcada[n - 1]]!;
  final antes = n == 0 ? mapaSid36.umbral : (n == 1 ? mapaSid36.finPista : g[marcada[n - 2]]!);
  final suyo = giroEn(antes, aqui, g[mal]!), carta = giroEn(antes, aqui, g[buena[n]]!);
  final String porque;
  if (buena.skip(n).contains(mal)) {
    porque = 'se saltó un punto antes de $mal.';
  } else if (suyo != carta) {
    porque = 'usted ${_hizo(suyo)} y la ${s.escrito} ${_hace(carta)}.';
  } else {
    porque = '$mal no es el punto que sigue.';
  }
  return RevisionRuta(n, FalloRuta.punto, '${n == 0 ? '' : 'Hasta $desde iba bien. '}El error está en el tramo de $desde a $mal: $porque');
}

String _hizo(GiroSalida g) => g == GiroSalida.rumboPista ? 'siguió recto' : 'viró a la ${g.nombre.toLowerCase()}';
String _hace(GiroSalida g) => g == GiroSalida.rumboPista ? 'sigue recto' : 'vira a la ${g.nombre.toLowerCase()}';

/// Lo que vuela el avión por los puntos marcados, con los virajes en arco.
/// Vuela hasta el primer punto equivocado, no más allá.
List<P> vueloMarcado(Sid s, List<String> marcada, RevisionRuta r) {
  final hasta = marcada.take(r.fallo == FalloRuta.punto || r.fallo == FalloRuta.sobra ? r.bien + 1 : r.bien);
  if (hasta.isEmpty) return const [P(0, 0)];
  final puntos = [for (final n in hasta) PuntoSid(n, '', sobrevuelo: n == 'COSCO')];
  return trayectoriaSid(Sid('marcada', puntos, giro: s.giro), mapaSid36);
}

/// Datos de la carta para llegar a un punto: derrota, distancia y altitud.
String datosTramo(PuntoSid p) {
  final [derrota, millas] = p.rotulo.split(' ');
  final alt = p.maxima > 0 ? ' · a ${p.maxima} ft o por debajo' : (p.minima > 0 ? ' · a ${p.minima} ft o por encima' : '');
  return '$derrota · $millas NM$alt';
}
