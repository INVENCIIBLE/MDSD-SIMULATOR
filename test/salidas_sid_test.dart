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

  test('tirilla de salida lleva SID solo con la 36', () {
    final t = Tira(id: 'DAL1863', esLlegada: false, tipo: 'A21N', pesada: false, origen: 'MDSD', destino: 'KJFK', puesto: 'P14', impresa: true, hora: '0103');
    final d36 = datosTirilla(t, pista: '36', fecha: '261216');
    expect(d36.sid, 'NUBIX5L');
    expect(d36.fijo, 'CHUMA');
    expect(d36.ruta, startsWith('NUBIX5L NUBIX DCT CHUMA'));
    expect(RegExp(r'^[0-7]{4}$').hasMatch(d36.transpondedor), isTrue);
    final d18 = datosTirilla(t, pista: '18', fecha: '261216');
    expect(d18.sid, '');
    expect(d18.ruta, startsWith('DCT CHUMA'));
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

  test('con la 18 se va como antes, sin SID', () {
    final m = MotorTorre(const ConfigTorre(pistaEnUso: '18', traficoAutomatico: false, transitosVfr: false));
    final a = m.crearSalida(aerolinea: aerolineaPorCodigo('DAL'), puesto: 'P15', id: 'DAL1863')!;
    a
      ..fase = Fase.despegando
      ..pista = m.enUso
      ..sPista = m.enUso.sAlinear
      ..pos = m.enUso.punto(m.enUso.sAlinear)
      ..vel = 0;
    for (var i = 0; i < 1500; i++) {
      m.tick(0.1);
    }
    expect(a.sid, isNull);
    expect(m.avion('DAL1863'), isNull);
  });
}
