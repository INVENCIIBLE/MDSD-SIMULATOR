// Ejercicio «Arme la salida», en tres pasos: primero los puntos de la carta
// (se señala uno y se dice su nombre) y después las rutas: el estudiante arma,
// punto por punto, la SID que trae el plan de vuelo, y el avión
// la vuela. Por último, los virajes: sale un avión al azar y se dice hacia dónde
// vira después de despegar, que es para lo que la torre usa la carta.
//
// Hay uno por pista en uso: la 36 (serie 5L) y la 18 (serie 5J).
//
// Fuente: AIP República Dominicana, AIRAC 9-26: MDSD AD 2-27-4 a 2-27-7 (RWY 36)
// y 2-27-1 a 2-27-3 (RWY 18). Los puntos y las restricciones están en
// salidas_sid.dart.

import 'dart:math';

import 'fraseologia.dart' show Aerolinea, aerolineas;
import 'motor_torre.dart' show P, destinosPorAerolinea, tipoPorAerolinea;
import 'salidas_sid.dart';

final Map<String, SalidasSid> _mapas = {};

/// Geometría de una pista con su umbral en (0,0): x al este, y al norte.
SalidasSid mapaSid(String pista) => _mapas[pista] ??= () {
      final a = coordenadasSid['RW$pista']!, b = coordenadasSid[pista == '18' ? 'RW36' : 'RW18']!;
      return SalidasSid(const P(0, 0), P(-(b[1] - a[1]) * 60 * 1852 * cos(a[0] * pi / 180), (b[0] - a[0]) * 60 * 1852), pista: pista);
    }();

/// Puntos que se pueden marcar: los de las SID de la pista, en orden alfabético.
List<String> puntosSid(String pista) => {for (final s in sidsDe(pista)) for (final p in s.puntos) p.nombre}.toList()..sort();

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

/// Las SID de la pista que pasan por un punto, según la tabla.
List<Sid> sidsPor(String punto, String pista) => [for (final s in sidsDe(pista)) if (s.puntos.any((p) => p.nombre == punto)) s];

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

  RondaPuntos(String pista, [Random? azar]) : _fila = puntosSid(pista)..shuffle(azar ?? Random());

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
List<PlanSid> planesSid(String pista) => pista == '18' ? _planes18 : _planes36;

const List<PlanSid> _planes18 = [
  PlanSid('DAL1863', 'B739', 'KJFK', 'NUBIX5J'),
  PlanSid('JBU1534', 'A320', 'TJSJ', 'TIBEK5J'),
  PlanSid('DAL1905', 'B738', 'KATL', 'BACES5J'),
  PlanSid('JBU106', 'A320', 'KMCO', 'BRURY5J'),
  PlanSid('CMP820', 'B738', 'MPTO', 'SERTI5J'),
];

const List<PlanSid> _planes36 = [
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
/// carta de la 36 pasa por COSCO, pero la tabla solo lo lleva en NUBIX y TIBEK.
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
  final mapa = mapaSid(s.pista), g = mapa.puntos;
  final aqui = n == 0 ? mapa.finPista : g[marcada[n - 1]]!;
  final antes = n == 0 ? mapa.umbral : (n == 1 ? mapa.finPista : g[marcada[n - 2]]!);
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
  final puntos = [for (final n in hasta) PuntoSid(n, '', sobrevuelo: n == 'COSCO' || n == 'REXOL')];
  return trayectoriaSid(Sid('marcada', puntos, pista: s.pista, giro: s.giro), mapaSid(s.pista));
}

/// Datos de la carta para llegar a un punto: derrota, distancia y altitud.
String datosTramo(PuntoSid p) {
  final [derrota, millas] = p.rotulo.split(' ');
  final alt = p.maxima > 0 ? ' · a ${p.maxima} ft o por debajo' : (p.minima > 0 ? ' · a ${p.minima} ft o por encima' : '');
  return '$derrota · $millas NM$alt';
}

// ---------------------------------------------------------------------------
// Virajes: ¿qué hace el avión después de despegar?
// ---------------------------------------------------------------------------

/// Avión al azar que sale por la SID [sid]: aerolínea y destino que en el
/// simulador usan esa salida, con número de vuelo al azar.
PlanSid avionAlAzar(String sid, Random azar) {
  final pista = sidPorNombre(sid)!.pista;
  final vuelos = [
    for (final e in destinosPorAerolinea.entries)
      for (final d in e.value)
        if (sidPara(d, pista: pista) == sid) (e.key, d),
  ];
  final (codigo, destino) = vuelos[azar.nextInt(vuelos.length)];
  return PlanSid('$codigo${100 + azar.nextInt(2400)}', tipoPorAerolinea[codigo]!, destino, sid);
}

/// Aerolínea de un plan, para escribir su nombre.
Aerolinea? aerolineaDe(PlanSid p) => aerolineas.where((a) => p.indicativo.startsWith(a.codigo)).firstOrNull;

typedef VirajeSid = ({String punto, GiroSalida giro});

/// Punto anterior a [n] en la SID (el final de la pista si es el primero).
P _antesDe(Sid s, String n) {
  final i = s.puntos.indexWhere((p) => p.nombre == n), mapa = mapaSid(s.pista);
  return i == 0 ? mapa.finPista : mapa.puntos[s.puntos[i - 1].nombre]!;
}

/// Virajes de una SID en orden y dónde se hacen. Vacío si sigue recto.
List<VirajeSid> virajesDe(Sid s) => [
      for (var i = 0; i + 1 < s.puntos.length; i++)
        if (giroEn(_antesDe(s, s.puntos[i].nombre), mapaSid(s.pista).puntos[s.puntos[i].nombre]!, mapaSid(s.pista).puntos[s.puntos[i + 1].nombre]!) case final g
            when g != GiroSalida.rumboPista)
          (punto: s.puntos[i].nombre, giro: g),
    ];

/// «vira a la izquierda en KNAPS, a la derecha en SD216 y sigue hasta IPSIX».
String describirVirajes(Sid s) {
  final v = virajesDe(s);
  if (v.isEmpty) return 'sigue recto hasta ${s.fin}';
  return 'vira ${v.map((x) => 'a la ${x.giro.nombre.toLowerCase()} en ${x.punto}').join(', ')} y sigue hasta ${s.fin}';
}

class RevisionVirajes {
  /// Punto donde está el error (null si está bien).
  final String? punto;
  final String mensaje;

  /// Lo que vuela el avión: la SID o, si hay error, hasta [punto] y de ahí lo
  /// que dijo el estudiante.
  final List<P> vuelo;
  const RevisionVirajes(this.punto, this.mensaje, this.vuelo);
  bool get correcta => punto == null;
}

/// Compara los virajes dichos con los de la SID. «Recto» es [GiroSalida.rumboPista].
RevisionVirajes revisarVirajes(Sid s, List<GiroSalida> dichos) {
  final buenos = virajesDe(s);
  final dijo = [for (final g in dichos) if (g != GiroSalida.rumboPista) g];
  var k = 0;
  while (k < buenos.length && k < dijo.length && buenos[k].giro == dijo[k]) {
    k++;
  }
  if (k == buenos.length && k == dijo.length) {
    return RevisionVirajes(null, 'La ${s.escrito} ${describirVirajes(s)}.', mapaSid(s.pista).vuelo(s));
  }
  final suyo = k < dijo.length ? dijo[k] : GiroSalida.rumboPista;
  final String punto, mensaje;
  if (k < buenos.length) {
    punto = buenos[k].punto;
    mensaje = '${k == 0 ? '' : 'Hasta $punto iba bien. '}En $punto usted ${_hizo(suyo)} y la ${s.escrito} ${_hace(buenos[k].giro)}.';
  } else if (buenos.isEmpty) {
    punto = s.puntos.first.nombre;
    mensaje = 'La ${s.escrito} no lleva virajes: sigue recto hasta ${s.fin}.';
  } else {
    punto = s.fin;
    mensaje = 'Sobra un viraje: después de virar en ${buenos.last.punto}, la ${s.escrito} sigue hasta ${s.fin} y ahí termina.';
  }
  return RevisionVirajes(punto, mensaje, _vueloDesviado(s, punto, suyo));
}

/// Vuela la SID hasta [punto] y ahí hace [giro] (90° o recto) unas 8 NM.
List<P> _vueloDesviado(Sid s, String punto, GiroSalida giro) {
  final aqui = mapaSid(s.pista).puntos[punto]!;
  final v = aqui - _antesDe(s, punto);
  final u = v * (15000 / v.largo);
  final g = SalidasSid(mapaSid(s.pista).umbral, mapaSid(s.pista).finPista, pista: s.pista);
  g.puntos['DESVIO'] = aqui +
      switch (giro) {
        GiroSalida.izquierda => P(-u.y, u.x),
        GiroSalida.derecha => P(u.y, -u.x),
        GiroSalida.rumboPista => u,
      };
  final hasta = s.puntos.indexWhere((p) => p.nombre == punto) + 1;
  return trayectoriaSid(Sid('desviada', [...s.puntos.take(hasta), const PuntoSid('DESVIO', '')], pista: s.pista, giro: s.giro), g);
}
