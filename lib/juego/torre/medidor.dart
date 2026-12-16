// Medidor de distancias del mapa (clic central): distancia en millas
// náuticas entre dos puntos y en cuánto tiempo se encuentran.
//
// Cada extremo es un avión, un tránsito VFR o un punto fijo (el aeródromo,
// una cabecera, la torre o cualquier punto del mapa). Si un extremo es un
// avión, la medida lo sigue en tiempo real.

import 'dart:math';

import 'motor_torre.dart';

class PuntoMedida {
  /// Distintivo del avión o del VFR que se sigue; null = punto fijo.
  final String? id;
  final P fijo;
  final String nombre;
  const PuntoMedida.avion(String this.id, this.nombre) : fijo = const P(0, 0);
  const PuntoMedida.fijo(this.fijo, this.nombre) : id = null;

  bool get esAvion => id != null;
}

/// Puntos con nombre a los que se pega el medidor.
List<PuntoMedida> puntosFijosMedidor(MotorTorre m) => [
      const PuntoMedida.fijo(P(0, 0), 'MDSD'),
      PuntoMedida.fijo(m.grafo.nodos['T18']!, 'Cabecera 18'),
      PuntoMedida.fijo(m.grafo.nodos['T36']!, 'Cabecera 36'),
      const PuntoMedida.fijo(posTorreControl, 'Torre'),
    ];

/// Aviones y VFR que se pueden medir (con su posición actual).
List<(PuntoMedida, P)> avionesMedibles(MotorTorre m) => [
      for (final a in m.aviones)
        if (!a.residente) (PuntoMedida.avion(a.id, a.id), a.pos),
      for (final v in m.vfr)
        if (!v.fuera) (PuntoMedida.avion(v.id, v.id), v.pos),
    ];

/// Dónde está ahora el extremo; null si el avión ya no está.
P? posicionMedida(MotorTorre m, PuntoMedida p) {
  if (!p.esAvion) return p.fijo;
  for (final a in m.aviones) {
    if (a.id == p.id) return a.pos;
  }
  for (final v in m.vfr) {
    if (v.id == p.id && !v.fuera) return v.pos;
  }
  return null;
}

/// Velocidad del extremo en m/s (vector este, norte).
P velocidadMedida(MotorTorre m, PuntoMedida p) {
  if (!p.esAvion) return const P(0, 0);
  for (final a in m.aviones) {
    if (a.id == p.id) return P(cos(a.rumbo), sin(a.rumbo)) * a.vel;
  }
  for (final v in m.vfr) {
    if (v.id == p.id) return P(cos(v.rumbo), sin(v.rumbo)) * v.vel;
  }
  return const P(0, 0);
}

class Medicion {
  final double nm;
  /// Segundos hasta encontrarse al ritmo actual; null si no se acercan.
  final double? segundos;
  const Medicion(this.nm, this.segundos);

  String get texto {
    final d = '${nm.toStringAsFixed(1)} NM';
    final s = segundos;
    if (s == null) return d;
    final t = s.round();
    if (t >= 3600) return '$d · más de 1 h';
    return '$d · ${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}';
  }
}

/// Distancia entre dos extremos y en cuánto tiempo se encuentran, con la
/// velocidad a la que se acercan ahora. null si algún avión ya no está.
Medicion? medir(MotorTorre m, PuntoMedida a, PuntoMedida b) {
  final pa = posicionMedida(m, a), pb = posicionMedida(m, b);
  if (pa == null || pb == null) return null;
  final d = pb - pa;
  final largo = d.largo;
  final nm = largo / 1852.0;
  if (largo < 1) return Medicion(nm, null);
  final rel = velocidadMedida(m, b) - velocidadMedida(m, a);
  final acerca = -(d.x * rel.x + d.y * rel.y) / largo; // m/s
  return Medicion(nm, acerca > 0.5 ? largo / acerca : null);
}
