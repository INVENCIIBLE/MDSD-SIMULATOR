import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/ejercicios_salidas.dart';
import 'package:mdsd_simulator/juego/torre/salidas_sid.dart';
import 'package:mdsd_simulator/screens/juego/ejercicios_salidas_screen.dart';

SalidaFila ifr(String tipo, String sid, {String punto = 'A'}) => SalidaFila(
      indicativo: 'X$tipo',
      tipo: [...tiposRapidos, ...tiposLentos].firstWhere((t) => t.codigo == tipo),
      sid: sid,
      punto: punto,
    );

SalidaFila vfr(String destino, {String punto = 'A'}) =>
    SalidaFila(indicativo: 'HI1234', tipo: tiposVfr.first, vfrDestino: destino, punto: punto);

void main() {
  test('la ronda de giros trae las 11 SID sin repetir', () {
    final r = rondaGiros(Random(1));
    expect(r.length, 11);
    expect(r.map((s) => s.nombre).toSet().length, 11);
  });

  test('la traza empieza en el umbral y sigue por la pista', () {
    final t = trazaSid(sidPorNombre('SERTI5J')!);
    expect(t.first.largo, 0);
    expect(t[1].largo / 1852, closeTo(1.6, 0.2)); // largo de la pista
    expect(t[2].largo / 1852, closeTo(4.69, 0.15)); // REXOL
  });

  test('giro: SID, rumbo de pista y VFR', () {
    // Con SID vira hacia donde vira la SID; la BACES 5J, rumbo de pista.
    expect(giroCorrecto(ifr('B738', 'BRURY5J'), null), GiroSalida.derecha);
    expect(giroCorrecto(ifr('B738', 'TIBEK5J'), null), GiroSalida.izquierda);
    expect(giroCorrecto(ifr('B738', 'BACES5J'), null), GiroSalida.rumboPista);
    // Jet que viraría al mismo lado que el lento de adelante: rumbo de pista.
    expect(giroCorrecto(ifr('B738', 'NUBIX5J'), ifr('AT72', 'NUBIX5J')), GiroSalida.rumboPista);
    expect(giroCorrecto(ifr('B738', 'NUBIX5J'), ifr('AT72', 'TIBEK5J')), GiroSalida.rumboPista);
    expect(giroCorrecto(ifr('JS32', 'SERTI5J'), ifr('C208', 'BRURY5J')), GiroSalida.rumboPista);
    expect(giroCorrecto(ifr('A320', 'BRURY5J'), vfr('MDJB')), GiroSalida.rumboPista);
    // Lado contrario, el de adelante también es jet, o el que despega es lento: vira como la SID.
    expect(giroCorrecto(ifr('B738', 'NUBIX5J'), ifr('AT72', 'SERTI5J')), GiroSalida.izquierda);
    expect(giroCorrecto(ifr('B738', 'NUBIX5J'), ifr('A320', 'NUBIX5J')), GiroSalida.izquierda);
    expect(giroCorrecto(ifr('AT72', 'SERTI5J'), ifr('B738', 'SERTI5J')), GiroSalida.derecha);
    // VFR: MDJB derecha, MDLR izquierda.
    expect(giroCorrecto(vfr('MDJB'), null), GiroSalida.derecha);
    expect(giroCorrecto(vfr('MDLR'), ifr('B789', 'BACES5J')), GiroSalida.izquierda);
  });

  test('demora por estela', () {
    final pesado = ifr('B789', 'BACES5J');
    expect(demoraCorrecta(ifr('B738', 'NUBIX5J'), null), 0);
    expect(demoraCorrecta(ifr('B738', 'NUBIX5J'), pesado), 2);
    expect(demoraCorrecta(vfr('MDJB'), pesado), 2);
    expect(demoraCorrecta(vfr('MDJB', punto: 'C'), pesado), 3);
    expect(demoraCorrecta(vfr('MDLR', punto: 'C'), ifr('B738', 'NUBIX5J')), 2);
    expect(demoraCorrecta(vfr('MDLR'), ifr('B738', 'NUBIX5J')), 2);
    expect(demoraCorrecta(ifr('A332', 'NUBIX5J'), pesado), 0);
    expect(demoraCorrecta(ifr('B738', 'NUBIX5J'), ifr('A320', 'SERTI5J')), 0);
  });

  test('la fila cubre todas las reglas y trae muchos jets', () {
    for (var s = 0; s < 30; s++) {
      final f = filaDespegues(r: Random(s));
      expect(f.length, 10);
      final giros = <GiroSalida>{}, demoras = <int>{};
      for (var i = 0; i < f.length; i++) {
        final antes = i == 0 ? null : f[i - 1];
        giros.add(giroCorrecto(f[i], antes));
        demoras.add(demoraCorrecta(f[i], antes));
        if (f[i].punto == 'C') expect(f[i].estela, Estela.ligera);
      }
      expect(giros, contains(GiroSalida.rumboPista));
      expect(demoras, containsAll([2, 3]));
      expect(demoras, isNot(contains(4)));
      expect(f.where((x) => x.rapido && !x.vfr).length, greaterThanOrEqualTo(5));
      expect(f.any((x) => x.vfrDestino == 'MDJB') && f.any((x) => x.vfrDestino == 'MDLR'), isTrue);
    }
  });

  testWidgets('pantalla de giros: responder todas da el porcentaje', (t) async {
    t.view.physicalSize = const Size(1280, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: GirosSidScreen(semilla: 3)));
    final ronda = rondaGiros(Random(3));
    for (var i = 0; i < ronda.length; i++) {
      expect(find.text(ronda[i].escrito), findsOneWidget);
      // Las pares bien, las impares mal.
      final bien = ronda[i].giro;
      final g = i.isEven ? bien : (bien == GiroSalida.izquierda ? GiroSalida.derecha : GiroSalida.izquierda);
      await t.tap(find.byKey(Key(switch (g) {
        GiroSalida.izquierda => 'girosIzquierda',
        GiroSalida.derecha => 'girosDerecha',
        GiroSalida.rumboPista => 'girosRumbo',
      })));
      await t.pump(const Duration(seconds: 5));
      expect(find.textContaining(i.isEven ? '✓ Correcto' : '✗ Incorrecto'), findsOneWidget);
      await t.tap(find.byKey(const Key('girosSiguiente')));
      await t.pump();
    }
    expect(find.text('${porcentaje(6, 11)} %'), findsOneWidget);
  });

  testWidgets('pantalla de secuencia: todo bien da 100 %', (t) async {
    t.view.physicalSize = const Size(1280, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: SecuenciaDespeguesScreen(semilla: 5, aviones: 10)));
    final f = filaDespegues(n: 10, r: Random(5));
    for (var i = 0; i < f.length; i++) {
      final antes = i == 0 ? null : f[i - 1];
      expect(find.text(f[i].indicativo), findsWidgets);
      await t.tap(find.byKey(Key('giro_${giroCorrecto(f[i], antes).name}')));
      await t.tap(find.byKey(Key('demora_${demoraCorrecta(f[i], antes)}')));
      await t.pump();
      await t.ensureVisible(find.byKey(const Key('filaDespegar')));
      await t.tap(find.byKey(const Key('filaDespegar')));
      await t.pump(const Duration(milliseconds: 500));
      // No se puede seguir hasta que termine el giro.
      final b = t.widget<ButtonStyleButton>(find.byKey(const Key('filaSiguiente')));
      expect(b.onPressed, isNull);
      await t.pump(const Duration(seconds: 4));
      await t.ensureVisible(find.byKey(const Key('filaSiguiente')));
      await t.tap(find.byKey(const Key('filaSiguiente')));
      await t.pump();
    }
    expect(find.text('100 %'), findsOneWidget);
  });
}
