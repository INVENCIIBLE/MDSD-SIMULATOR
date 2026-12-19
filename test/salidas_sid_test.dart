import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/fraseologia.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';
import 'package:mdsd_simulator/juego/torre/salidas_sid.dart';

void main() {
  test('distancias de las SID coinciden con la carta', () {
    final m = MotorTorre(const ConfigTorre(pistaEnUso: '36', traficoAutomatico: false));
    final p = m.sids.puntos;
    double nm(String a, String b) => p[a]!.dist(p[b]!) / 1852;
    expect(nm('RW36', 'KNAPS'), closeTo(11.74, 0.15));
    expect(nm('RW36', 'COSCO'), closeTo(6.74, 0.15));
    expect(nm('KNAPS', 'SD216'), closeTo(14.75, 0.15));
    expect(nm('COSCO', 'SD214'), closeTo(16.0, 0.15));
    expect(nm('SD214', 'NUBIX'), closeTo(3.9, 0.15));
    expect(nm('KNAPS', 'BACES'), closeTo(26.97, 0.2));
  });

  test('distancias de las SID 5J coinciden con la carta', () {
    final m = MotorTorre(const ConfigTorre(pistaEnUso: '18', traficoAutomatico: false));
    final p = m.sids18.puntos;
    double nm(String a, String b) => p[a]!.dist(p[b]!) / 1852;
    expect(p['RW18']!.dist(m.grafo.nodos['T18']!), lessThan(1));
    expect(nm('RW18', 'REXOL'), closeTo(4.69, 0.15));
    expect(nm('REXOL', 'SD202'), closeTo(16.0, 0.15));
    expect(nm('SD202', 'NUBIX'), closeTo(4.3, 0.15));
    expect(nm('NUBIX', 'SD203'), closeTo(26.0, 0.2));
    expect(nm('SD203', 'BACES'), closeTo(21.02, 0.2));
    expect(nm('REXOL', 'SD204'), closeTo(12.0, 0.15));
    expect(nm('REXOL', 'SERTI'), closeTo(33.62, 0.2));
    expect(nm('REXOL', 'SD201'), closeTo(18.0, 0.15));
    expect(nm('SD201', 'BRURY'), closeTo(7.52, 0.15));
  });

  test('primer viraje de cada SID como en la carta', () {
    final giros = {for (final s in todasLasSid) s.nombre: s.giro};
    expect(giros, {
      'BACES5J': GiroSalida.rumboPista, 'BRURY5J': GiroSalida.derecha, 'NUBIX5J': GiroSalida.izquierda,
      'TIBEK5J': GiroSalida.izquierda, 'SERTI5J': GiroSalida.derecha,
      'IPSIX5L': GiroSalida.izquierda, 'OVUNA5L': GiroSalida.izquierda, 'SERTI5L': GiroSalida.izquierda,
      'BACES5L': GiroSalida.izquierda, 'NUBIX5L': GiroSalida.derecha, 'TIBEK5L': GiroSalida.derecha,
    });
    expect(sidPorNombre('NUBIX5J')!.escrito, 'NUBIX 5J');
  });

  test('la trayectoria completa pasa por todos los puntos y vira en arco', () {
    final m = MotorTorre(const ConfigTorre(pistaEnUso: '36', traficoAutomatico: false));
    for (final g in [m.sids, m.sids18]) {
      for (final s in g.lista) {
        final v = g.vuelo(s);
        expect(v.last.dist(g.puntos[s.fin]!), lessThan(1), reason: s.nombre);
        for (final p in s.puntos) {
          final cerca = v.map((q) => q.dist(g.puntos[p.nombre]!)).reduce(min);
          expect(cerca, lessThan(p.sobrevuelo ? 400 : 3500), reason: '${s.nombre} ${p.nombre}');
        }
      }
    }
    // NUBIX 5L: sobrevuela COSCO y vira a la derecha en arco hacia SD214
    // (no en una esquina): después de COSCO el rumbo cambia de a poco.
    final g = m.sids;
    final v = g.vuelo(sidPorNombre('NUBIX5L')!);
    final iC = List.generate(v.length, (i) => i).reduce((a, b) => v[a].dist(g.puntos['COSCO']!) < v[b].dist(g.puntos['COSCO']!) ? a : b);
    double rumbo(int i) => atan2(v[i + 1].y - v[i].y, v[i + 1].x - v[i].x);
    var maxCambio = 0.0;
    for (var i = iC; i < iC + 20; i++) {
      var d = (rumbo(i + 1) - rumbo(i)).abs();
      if (d > pi) d = 2 * pi - d;
      maxCambio = max(maxCambio, d);
    }
    expect(maxCambio, lessThan(0.5)); // cada 150 m gira poco: es un arco
    expect(rumbo(iC + 20) - rumbo(iC), lessThan(0)); // a la derecha (en x/y es horario)
  });

  test('tirilla de salida lleva la SID de la pista en uso', () {
    final t = Tira(id: 'DAL1863', esLlegada: false, tipo: 'A21N', pesada: false, origen: 'MDSD', destino: 'KJFK', puesto: 'P14', impresa: true, hora: '0103');
    final d36 = datosTirilla(t, pista: '36', fecha: '261216');
    expect(d36.sid, 'NUBIX5L');
    expect(d36.fijo, 'CHUMA');
    expect(d36.ruta, startsWith('NUBIX5L NUBIX DCT CHUMA'));
    expect(RegExp(r'^[0-7]{4}$').hasMatch(d36.transpondedor), isTrue);
    final d18 = datosTirilla(t, pista: '18', fecha: '261216');
    expect(d18.sid, 'NUBIX5J');
    expect(d18.ruta, startsWith('NUBIX5J NUBIX DCT CHUMA'));
    for (final d in destinosPorAerolinea.values.expand((x) => x)) {
      expect(sidPorNombre(sidPara(d, pista: '18'))?.pista, '18', reason: d);
    }
  });

  test('cada destino tiene su SID y el avión vuela toda la NUBIX 5L', () {
    for (final d in destinosPorAerolinea.values.expand((x) => x)) {
      expect(sidPorNombre(sidPara(d)), isNotNull, reason: d);
    }
    final m = MotorTorre(const ConfigTorre(pistaEnUso: '36', traficoAutomatico: false));
    final s = sidPorNombre('NUBIX5L')!;
    final a = Avion(
      id: 'DAL1863', aerolinea: aerolineas.first, pesada: false, esLlegada: false, orden: 0,
      fase: Fase.enVuelo, pos: m.sids.puntos['RW36']!, rumbo: m.enUso.angulo, puesto: 'P14', pista: m.enUso,
    )..vel = 80;
    var t = 0.0;
    var minCosco = double.infinity, minSd214 = double.infinity;
    while (!volarSid(a, s, m.sids, 0.1) && t < 1800) {
      t += 0.1;
      minCosco = minCosco < a.pos.dist(m.sids.puntos['COSCO']!) ? minCosco : a.pos.dist(m.sids.puntos['COSCO']!);
      minSd214 = minSd214 < a.pos.dist(m.sids.puntos['SD214']!) ? minSd214 : a.pos.dist(m.sids.puntos['SD214']!);
    }
    expect(t, lessThan(1800));
    expect(minCosco, lessThan(400)); // sobrevuelo
    expect(minSd214, lessThan(2500)); // fly-by
    expect(a.altitud, lessThanOrEqualTo(17000));
  });

  test('con la 36 el que despega sigue su SID y la tirilla sale al transferirlo', () {
    final m = MotorTorre(const ConfigTorre(pistaEnUso: '36', traficoAutomatico: false, transitosVfr: false));
    final a = m.crearSalida(aerolinea: aerolineaPorCodigo('DAL'), puesto: 'P15', id: 'DAL1863')!;
    final sidEsperada = sidPara(m.tira('DAL1863')!.destino);
    a
      ..fase = Fase.despegando
      ..pista = m.enUso
      ..sPista = m.enUso.sAlinear
      ..pos = m.enUso.punto(m.enUso.sAlinear)
      ..vel = 0;
    var t = 0.0;
    while (a.fase == Fase.despegando && t < 120) {
      m.tick(0.1);
      t += 0.1;
    }
    expect(a.sid, sidEsperada);
    // Sigue recto por la pista: no vira hasta pasar el final de la 36.
    final rumbo = a.rumbo, fin = m.sids.finPista;
    var lejos = 0.0;
    while (a.sidEnRecta && lejos < 200) {
      m.tick(0.1);
      lejos += 0.1;
      if (a.sidEnRecta) expect(a.rumbo, rumbo);
    }
    expect(a.sidEnRecta, isFalse);
    expect(a.pos.dist(fin), lessThan(300), reason: 'empieza la SID al final de la pista');
    a.transferido = true;
    for (var i = 0; i < 200; i++) {
      m.tick(0.1);
    }
    expect(m.tira('DAL1863'), isNull); // la tirilla ya salió del tablero
    expect(m.avion('DAL1863'), isNotNull); // pero sigue volando
    expect(a.pos.dist(m.sids.puntos['RW36']!), greaterThan(3000));
    for (var i = 0; i < 30000 && m.avion('DAL1863') != null; i++) {
      m.tick(0.1);
    }
    expect(m.avion('DAL1863'), isNull); // terminó la SID
  });

  test('con la 18 el que despega sigue su SID 5J y vira donde dice la carta', () {
    final m = MotorTorre(const ConfigTorre(pistaEnUso: '18', traficoAutomatico: false, transitosVfr: false));
    final a = m.crearSalida(aerolinea: aerolineaPorCodigo('DAL'), puesto: 'P15', id: 'DAL1863')!;
    a
      ..fase = Fase.despegando
      ..pista = m.enUso
      ..sPista = m.enUso.sAlinear
      ..pos = m.enUso.punto(m.enUso.sAlinear)
      ..vel = 0;
    final sidEsperada = sidPara(m.tira('DAL1863')!.destino, pista: '18');
    var minRexol = double.infinity;
    for (var i = 0; i < 1500; i++) {
      m.tick(0.1);
      if (a.fase == Fase.enVuelo) minRexol = min(minRexol, a.pos.dist(m.sids18.puntos['REXOL']!));
    }
    expect(a.sid, sidEsperada);
    expect(sidPorNombre(a.sid!)!.pista, '18');
    expect(minRexol, lessThan(400)); // sobrevuela REXOL
    a.transferido = true;
    for (var i = 0; i < 40000 && m.avion('DAL1863') != null; i++) {
      m.tick(0.1);
    }
    expect(m.avion('DAL1863'), isNull); // terminó la SID
  });
}
