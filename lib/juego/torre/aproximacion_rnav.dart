// Aproximación RNAV (GNSS) pista 18 de MDSD.
//
// Fuente: AIP República Dominicana, MDSD AD 2-35-23 a 2-35-26 (AMDT AIRAC 9-26,
// efectiva 29 OCT 26), «IAC RNAV (GNSS) MDSD RWY 18».
//
// Las coordenadas de los puntos son las de la carta. Se pasan a metros
// (x al este, y al norte) tomando como referencia el umbral 18, que en el
// simulador es el nodo T18, así la final termina justo en el umbral.
//
// Distancias que salen de esas coordenadas (coinciden con la carta):
//   KOHIL–ITMIN 6,0 NM, ITMIN–SD150 6,0 NM, HAGED–SD150 6,0 NM,
//   XOXON–SD150 6,0 NM, SD150–SD182 5,1 NM, SD182–umbral 18 5,0 NM.
//   SD150 queda a 10,1 NM del umbral por la trayectoria; HAGED y XOXON a 16,1.

import 'dart:math';

import 'motor_torre.dart';

/// Puntos de la carta: latitud norte y longitud oeste en grados.
const Map<String, List<double>> rnavCoordenadas = {
  'KOHIL': [18 + 47 / 60 + 25.64 / 3600, 69 + 48 / 60 + 11.05 / 3600],
  'ITMIN': [18 + 41 / 60 + 45.00 / 3600, 69 + 46 / 60 + 4.31 / 3600],
  'XOXON': [18 + 38 / 60 + 4.89 / 3600, 69 + 38 / 60 + 0.36 / 3600],
  'HAGED': [18 + 34 / 60 + 3.61 / 3600, 69 + 49 / 60 + 54.94 / 3600],
  'SD150': [18 + 36 / 60 + 4.34 / 3600, 69 + 43 / 60 + 57.72 / 3600],
  'SD182': [18 + 31 / 60 + 13.24 / 3600, 69 + 42 / 60 + 15.21 / 3600],
  'THR18': [18 + 26 / 60 + 29.03 / 3600, 69 + 40 / 60 + 30.76 / 3600],
};

/// Ramas de entrada al procedimiento.
enum RamaRnav { haged, xoxon, itmin }

extension RamaRnavNombre on RamaRnav {
  String get nombre => switch (this) {
        RamaRnav.haged => 'HAGED',
        RamaRnav.xoxon => 'XOXON',
        RamaRnav.itmin => 'ITMIN',
      };
}

/// Partes que se pueden encender o apagar desde el menú.
enum ParteRnav { finalSd150, haged, xoxon, itmin, circulo }

extension ParteRnavTexto on ParteRnav {
  String get titulo => switch (this) {
        ParteRnav.finalSd150 => 'Final SD150 – SD182 – pista 18',
        ParteRnav.haged => 'Entrada por HAGED (oeste)',
        ParteRnav.xoxon => 'Entrada por XOXON (este)',
        ParteRnav.itmin => 'Entrada de frente por ITMIN (KOHIL – ITMIN – SD150)',
        ParteRnav.circulo => 'Círculo de 10 NM',
      };
  int get bit => 1 << index;
}

class AproximacionRnav {
  /// Radio del círculo de la carta («D 2000 ft MSL», 10 NM).
  static const double radioCirculo = 10 * 1852.0;

  /// Partes encendidas (por defecto, todas).
  final Set<ParteRnav> activas = {...ParteRnav.values};

  /// Umbral 18 del simulador (nodo T18) y puntos en metros.
  final P umbral;
  late final Map<String, P> puntos;
  late final Map<RamaRnav, List<String>> _nombres;
  late final Map<RamaRnav, List<P>> _trazas;
  late final Map<RamaRnav, List<double>> _acum; // distancia de cada punto al umbral

  AproximacionRnav(this.umbral) {
    final ref = rnavCoordenadas['THR18']!;
    final cosLat = cos(ref[0] * pi / 180);
    puntos = {
      for (final e in rnavCoordenadas.entries)
        e.key: umbral + P(-(e.value[1] - ref[1]) * 60 * 1852 * cosLat, (e.value[0] - ref[0]) * 60 * 1852),
    };
    _nombres = {
      RamaRnav.haged: ['HAGED', 'SD150', 'SD182', 'THR18'],
      RamaRnav.xoxon: ['XOXON', 'SD150', 'SD182', 'THR18'],
      RamaRnav.itmin: ['KOHIL', 'ITMIN', 'SD150', 'SD182', 'THR18'],
    };
    _trazas = {for (final e in _nombres.entries) e.key: [for (final n in e.value) puntos[n]!]};
    _acum = {};
    _trazas.forEach((r, t) {
      final a = List<double>.filled(t.length, 0);
      for (var i = t.length - 2; i >= 0; i--) {
        a[i] = a[i + 1] + t[i].dist(t[i + 1]);
      }
      _acum[r] = a;
    });
  }

  bool activa(ParteRnav p) => activas.contains(p);
  bool get todas => activas.length == ParteRnav.values.length;
  bool get ninguna => activas.isEmpty;

  void cambiar(ParteRnav p, bool on) => on ? activas.add(p) : activas.remove(p);
  void cambiarTodas(bool on) {
    activas.clear();
    if (on) activas.addAll(ParteRnav.values);
  }

  int get mascara => activas.fold(0, (m, p) => m | p.bit);
  set mascara(int m) {
    activas
      ..clear()
      ..addAll(ParteRnav.values.where((p) => m & p.bit != 0));
  }

  /// Ramas que usan las llegadas (las que están encendidas).
  List<RamaRnav> get ramasActivas => [
        if (activa(ParteRnav.haged)) RamaRnav.haged,
        if (activa(ParteRnav.xoxon)) RamaRnav.xoxon,
        if (activa(ParteRnav.itmin)) RamaRnav.itmin,
      ];

  List<P> traza(RamaRnav r) => _trazas[r]!;
  List<String> nombres(RamaRnav r) => _nombres[r]!;

  /// Distancia por la trayectoria del primer punto de la rama al umbral.
  double largo(RamaRnav r) => _acum[r]!.first;

  /// Distancia por la trayectoria de un punto con nombre al umbral.
  double distanciaDe(RamaRnav r, String punto) => _acum[r]![_nombres[r]!.indexOf(punto)];

  /// Posición del avión que va por la rama [r] y le faltan [d] metros por la
  /// trayectoria hasta el umbral. Antes del primer punto viene en línea recta
  /// alineado con el primer tramo.
  P posicion(RamaRnav r, double d) {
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
  double rumbo(RamaRnav r, double d) {
    final p1 = posicion(r, d + 20), p2 = posicion(r, d - 20);
    return atan2(p2.y - p1.y, p2.x - p1.x);
  }
}
