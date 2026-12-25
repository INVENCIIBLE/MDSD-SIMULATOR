import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/armar_sid.dart';
import 'package:mdsd_simulator/juego/torre/destinos_sid.dart';
import 'package:mdsd_simulator/juego/torre/mapa_fir.dart';
import 'package:mdsd_simulator/juego/torre/salidas_sid.dart';

/// Distancia en NM de un punto al límite de la FIR.
double alLimite(List<double> p) {
  final c = cos(p[0] * pi / 180);
  var mejor = double.infinity;
  for (var i = 0; i < limiteFir.length; i++) {
    final a = limiteFir[i], b = limiteFir[(i + 1) % limiteFir.length];
    final ax = (a[1] - p[1]) * 60 * c, ay = (a[0] - p[0]) * 60, dx = (b[1] - a[1]) * 60 * c, dy = (b[0] - a[0]) * 60;
    final t = (-(ax * dx + ay * dy) / (dx * dx + dy * dy)).clamp(0.0, 1.0);
    mejor = min(mejor, sqrt(pow(ax + t * dx, 2) + pow(ay + t * dy, 2)));
  }
  return mejor;
}

void main() {
  test('todos los puntos del ejercicio están en el mapa y los limítrofes sobre el límite', () {
    expect(puntosFir.keys, containsAll([...puntosDestino, 'PALAS']));
    for (final e in puntosFir.entries) {
      expect(alLimite(e.value), lessThan(e.key == 'DCR' ? 6 : 1.5), reason: e.key);
    }
    expect(puntosFir['LERED']![0], closeTo(20 + 23 / 60 + 55 / 3600, 1e-9));
    expect(puntosFir['LERED']![1], closeTo(70 + 27 / 60 + 4 / 3600, 1e-9));
  });

  test('el avión vuela la SID y termina en el punto', () {
    for (final s in todasLasSid) {
      for (final p in destinosSid[s.nombre]!) {
        final v = vueloHasta(s, p);
        expect(v.last.dist(firEnMapa(p, s.pista)), 0);
        expect(v.length, mapaSid(s.pista).vuelo(s).length + 1);
      }
    }
  });

  test('dónde queda cada punto', () {
    expect(dondeQueda('LERED'), contains('al norte'));
    expect(dondeQueda('SATOE'), contains('sureste'));
    expect(dondeQueda('VESKA'), contains('suroeste'));
    expect(dondeQueda('ETBOD'), contains('al oeste'));
  });
}
