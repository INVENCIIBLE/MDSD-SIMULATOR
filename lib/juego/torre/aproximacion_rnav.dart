// Aproximaciones RNAV (GNSS) de MDSD, pistas 18 y 36.
//
// Fuentes: AIP República Dominicana (AMDT AIRAC 9-26, efectiva 29 OCT 26)
//   - MDSD AD 2-35-23 a 2-35-26, «IAC RNAV (GNSS) MDSD RWY 18».
//   - MDSD AD 2-35-27 a 2-35-30, «IAC RNAV (GNSS) MDSD RWY 36».
//
// Las coordenadas de los puntos son las de la carta. Se pasan a metros
// (x al este, y al norte) tomando como referencia el umbral de la pista,
// que en el simulador es el nodo T18 o T36, así la final termina justo en
// el umbral.
//
// Distancias que salen de esas coordenadas (coinciden con las cartas):
//   RWY 18: KOHIL–ITMIN 6,0, ITMIN–SD150 6,0, HAGED–SD150 6,0,
//     XOXON–SD150 6,0, SD150–SD182 5,1, SD182–umbral 18 5,0 NM.
//     SD150 queda a 10,1 NM del umbral por la trayectoria; HAGED y XOXON a 16,1.
//   RWY 36: MEDAD–JBREE 6,0, JBREE–SD160 6,0, SUSUS–SD160 6,0,
//     ILELU–SD160 6,0, SD160–SD361 5,0, SD361–umbral 36 5,0 NM.
//     SD160 queda a 10,0 NM del umbral; SUSUS e ILELU a 16,0; MEDAD a 22,0.

import 'dart:math';

import 'motor_torre.dart';

/// Grados, minutos y segundos a grados.
double _g(int g, int m, double s) => g + m / 60 + s / 3600;

/// Una línea de la carta: puntos por los que pasa y el rótulo de cada tramo.
class LineaRnav {
  final List<String> puntos;
  final List<String> rotulos;
  const LineaRnav(this.puntos, this.rotulos);
}

/// Circuito de espera: fijo, punto hacia el que va el tramo de acercamiento
/// (da el rumbo) y lado del viraje.
class EsperaRnav {
  final String fijo, hacia;
  final bool izquierda;
  final String rotuloAcercamiento, rotuloAlejamiento;
  const EsperaRnav(this.fijo, this.hacia, {required this.izquierda, required this.rotuloAcercamiento, required this.rotuloAlejamiento});
}

/// Parte del procedimiento que se puede encender o apagar desde el menú.
class ParteRnav {
  final String id, titulo;
  final List<LineaRnav> lineas;
  final List<EsperaRnav> esperas;
  final bool circulo;
  const ParteRnav(this.id, this.titulo, {this.lineas = const [], this.esperas = const [], this.circulo = false});
}

/// Datos de una carta IAC RNAV.
class CartaRnav {
  final String pista; // '18' o '36'
  final String umbral; // nombre del punto del umbral en [coordenadas]
  final Map<String, List<double>> coordenadas; // latitud N, longitud W
  /// Ramas de entrada: nombre de la rama y puntos hasta el umbral.
  final Map<String, List<String>> ramas;
  final List<ParteRnav> partes;
  const CartaRnav({
    required this.pista,
    required this.umbral,
    required this.coordenadas,
    required this.ramas,
    required this.partes,
  });
}

const _circulo = ParteRnav('circulo', 'Círculo de 10 NM', circulo: true);

const CartaRnav cartaRnav18 = CartaRnav(
  pista: '18',
  umbral: 'THR18',
  coordenadas: {
    'KOHIL': [18 + 47 / 60 + 25.64 / 3600, 69 + 48 / 60 + 11.05 / 3600],
    'ITMIN': [18 + 41 / 60 + 45.00 / 3600, 69 + 46 / 60 + 4.31 / 3600],
    'XOXON': [18 + 38 / 60 + 4.89 / 3600, 69 + 38 / 60 + 0.36 / 3600],
    'HAGED': [18 + 34 / 60 + 3.61 / 3600, 69 + 49 / 60 + 54.94 / 3600],
    'SD150': [18 + 36 / 60 + 4.34 / 3600, 69 + 43 / 60 + 57.72 / 3600],
    'SD182': [18 + 31 / 60 + 13.24 / 3600, 69 + 42 / 60 + 15.21 / 3600],
    'THR18': [18 + 26 / 60 + 29.03 / 3600, 69 + 40 / 60 + 30.76 / 3600],
  },
  ramas: {
    'HAGED': ['HAGED', 'SD150', 'SD182', 'THR18'],
    'XOXON': ['XOXON', 'SD150', 'SD182', 'THR18'],
    'ITMIN': ['KOHIL', 'ITMIN', 'SD150', 'SD182', 'THR18'],
  },
  partes: [
    ParteRnav('final', 'Final SD150 – SD182 – pista 18', lineas: [
      LineaRnav(['SD150', 'SD182', 'THR18'], ['173° 5.1', '173° 5.0']),
    ]),
    ParteRnav('HAGED', 'Entrada por HAGED (oeste)', lineas: [
      LineaRnav(['HAGED', 'SD150'], ['083° 6.0']),
    ]),
    ParteRnav('XOXON', 'Entrada por XOXON (este)', lineas: [
      LineaRnav(['XOXON', 'SD150'], ['263° 6.0']),
    ]),
    ParteRnav('ITMIN', 'Entrada de frente por ITMIN (KOHIL – ITMIN – SD150)', lineas: [
      LineaRnav(['KOHIL', 'ITMIN', 'SD150'], ['173° 6.0', '173° 6.0']),
    ]),
    _circulo,
  ],
);

final CartaRnav cartaRnav36 = CartaRnav(
  pista: '36',
  umbral: 'THR36',
  coordenadas: {
    'ILELU': [_g(18, 17, 31.14), _g(69, 30, 23.28)],
    'SUSUS': [_g(18, 13, 29.85), _g(69, 42, 16.45)],
    'JBREE': [_g(18, 9, 49.89), _g(69, 34, 13.73)],
    'MEDAD': [_g(18, 4, 9.16), _g(69, 32, 7.66)],
    'SD160': [_g(18, 15, 30.59), _g(69, 36, 19.93)],
    'SD361': [_g(18, 20, 12.97), _g(69, 38, 12.69)],
    'THR36': [_g(18, 24, 57.20), _g(69, 39, 57.03)],
  },
  ramas: const {
    'SUSUS': ['SUSUS', 'SD160', 'SD361', 'THR36'],
    'ILELU': ['ILELU', 'SD160', 'SD361', 'THR36'],
    'JBREE': ['MEDAD', 'JBREE', 'SD160', 'SD361', 'THR36'],
  },
  partes: const [
    ParteRnav('final', 'Final SD160 – SD361 – pista 36', lineas: [
      LineaRnav(['SD160', 'SD361', 'THR36'], ['351° 5.0', '353° 5.0']),
    ]),
    ParteRnav('SUSUS', 'Entrada por SUSUS (oeste)', lineas: [
      LineaRnav(['SUSUS', 'SD160'], ['083° 6.0']),
    ]),
    ParteRnav('ILELU', 'Entrada por ILELU (este)', lineas: [
      LineaRnav(['ILELU', 'SD160'], ['263° 6.0']),
    ]),
    ParteRnav('JBREE', 'Entrada de frente por JBREE (MEDAD – JBREE – SD160)', lineas: [
      LineaRnav(['MEDAD', 'JBREE', 'SD160'], ['353° 6.0', '353° 6.0']),
    ]),
    ParteRnav('esperas', 'Esperas en ILELU y SUSUS (3000 ft)', esperas: [
      EsperaRnav('ILELU', 'SD160', izquierda: true, rotuloAcercamiento: '263°', rotuloAlejamiento: '083°'),
      EsperaRnav('SUSUS', 'SD160', izquierda: false, rotuloAcercamiento: '083°', rotuloAlejamiento: '263°'),
    ]),
    _circulo,
  ],
);

class AproximacionRnav {
  /// Radio del círculo de la carta («D 2000 ft MSL», 10 NM).
  static const double radioCirculo = 10 * 1852.0;

  /// Largo del tramo recto de las esperas (1 min a unos 230 kt ≈ 3,8 NM)
  /// y separación entre acercamiento y alejamiento, en metros.
  static const double largoEspera = 3.8 * 1852.0, anchoEspera = 1.8 * 1852.0;

  final CartaRnav carta;

  /// Partes encendidas (por defecto, todas).
  late final Set<String> _activas = {for (final p in carta.partes) p.id};

  /// Umbral del simulador (nodo T18 o T36) y puntos en metros.
  final P umbral;
  late final Map<String, P> puntos;
  late final Map<String, List<P>> _trazas;
  late final Map<String, List<double>> _acum; // distancia de cada punto al umbral

  AproximacionRnav(this.carta, this.umbral) {
    final ref = carta.coordenadas[carta.umbral]!;
    final cosLat = cos(ref[0] * pi / 180);
    puntos = {
      for (final e in carta.coordenadas.entries)
        e.key: umbral + P(-(e.value[1] - ref[1]) * 60 * 1852 * cosLat, (e.value[0] - ref[0]) * 60 * 1852),
    };
    _trazas = {for (final e in carta.ramas.entries) e.key: [for (final n in e.value) puntos[n]!]};
    _acum = {};
    _trazas.forEach((r, t) {
      final a = List<double>.filled(t.length, 0);
      for (var i = t.length - 2; i >= 0; i--) {
        a[i] = a[i + 1] + t[i].dist(t[i + 1]);
      }
      _acum[r] = a;
    });
  }

  String get pista => carta.pista;
  List<ParteRnav> get partes => carta.partes;
  ParteRnav parte(String id) => carta.partes.firstWhere((p) => p.id == id);

  bool activa(String id) => _activas.contains(id);
  bool get todas => _activas.length == carta.partes.length;
  bool get ninguna => _activas.isEmpty;

  void cambiar(String id, bool on) => on ? _activas.add(id) : _activas.remove(id);
  void cambiarTodas(bool on) {
    _activas.clear();
    if (on) _activas.addAll(carta.partes.map((p) => p.id));
  }

  /// Máscara de bits (en el orden de [partes]) para mandarla por la clase.
  int get mascara {
    var m = 0;
    for (var i = 0; i < carta.partes.length; i++) {
      if (activa(carta.partes[i].id)) m |= 1 << i;
    }
    return m;
  }

  set mascara(int m) {
    _activas.clear();
    for (var i = 0; i < carta.partes.length; i++) {
      if (m & (1 << i) != 0) _activas.add(carta.partes[i].id);
    }
  }

  int get mascaraTodas => (1 << carta.partes.length) - 1;

  /// Nombres de las ramas de entrada (HAGED, XOXON, ITMIN o SUSUS, ILELU, JBREE).
  List<String> get ramas => carta.ramas.keys.toList();

  List<P> traza(String r) => _trazas[r]!;
  List<String> nombres(String r) => carta.ramas[r]!;

  /// Distancia por la trayectoria del primer punto de la rama al umbral.
  double largo(String r) => _acum[r]!.first;

  /// Distancia por la trayectoria de un punto con nombre al umbral.
  double distanciaDe(String r, String punto) => _acum[r]![carta.ramas[r]!.indexOf(punto)];

  /// Posición del avión que va por la rama [r] y le faltan [d] metros por la
  /// trayectoria hasta el umbral. Antes del primer punto viene en línea recta
  /// alineado con el primer tramo.
  P posicion(String r, double d) {
    final t = _trazas[r]!, a = _acum[r]!;
    if (d <= 0) return t.last + (t.last - t[t.length - 2]) * (-d / a[a.length - 2]);
    if (d >= a.first) {
      final v = t.first - t[1];
      return t.first + v * ((d - a.first) / v.largo);
    }
    for (var i = 0; i < t.length - 1; i++) {
      if (d <= a[i] && d >= a[i + 1]) {
        final f = (a[i] - d) / (a[i] - a[i + 1]);
        return t[i] + (t[i + 1] - t[i]) * f;
      }
    }
    return t.last;
  }

  /// Rumbo (ángulo matemático, rad) que lleva en ese punto de la trayectoria.
  double rumbo(String r, double d) {
    final p1 = posicion(r, d + 20), p2 = posicion(r, d - 20);
    return atan2(p2.y - p1.y, p2.x - p1.x);
  }

  /// Contorno del circuito de espera, en metros: tramo de acercamiento que
  /// termina en el fijo, viraje, alejamiento y viraje de vuelta.
  List<P> contornoEspera(EsperaRnav e) {
    final f = puntos[e.fijo]!, h = puntos[e.hacia]!;
    final u = (h - f) * (1 / (h - f).largo); // sentido del acercamiento
    // Lado del alejamiento: a la izquierda o derecha del acercamiento.
    final n = e.izquierda ? P(-u.y, u.x) : P(u.y, -u.x);
    final r = anchoEspera / 2;
    final res = <P>[];
    const pasos = 24;
    // Acercamiento.
    res.add(f - u * largoEspera);
    res.add(f);
    // Viraje en el fijo hacia el lado del alejamiento.
    var c = f + n * r;
    for (var i = 1; i <= pasos; i++) {
      final a = pi * i / pasos;
      res.add(c + n * (-r * cos(a)) + u * (r * sin(a)));
    }
    // Alejamiento.
    final fin = f + n * anchoEspera - u * largoEspera;
    res.add(fin);
    // Viraje de vuelta al inicio del acercamiento.
    c = f - u * largoEspera + n * r;
    for (var i = 1; i <= pasos; i++) {
      final a = pi * i / pasos;
      res.add(c + n * (r * cos(a)) - u * (r * sin(a)));
    }
    return res;
  }
}
