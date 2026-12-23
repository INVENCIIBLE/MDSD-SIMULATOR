import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/armar_sid.dart';
import 'package:mdsd_simulator/juego/torre/prueba_sid.dart';
import 'package:mdsd_simulator/juego/torre/salidas_sid.dart';
import 'package:mdsd_simulator/screens/juego/ejercicios_salidas_screen.dart';

List<GiroSalida> giros(PreguntaSid q) {
  final v = virajesDe(q.plan!.salida);
  return v.isEmpty ? [GiroSalida.rumboPista] : [for (final x in v) x.giro];
}

void main() {
  test('20 preguntas: 10 por pista, los virajes de todas las salidas, mezcladas y sin repetir', () {
    var mezcladas = 0;
    for (var i = 0; i < 300; i++) {
      final l = armarPrueba(Random(i));
      expect(l.length, 20);
      for (final pista in ['36', '18']) {
        final suyas = l.where((q) => q.pista == pista);
        expect(suyas.length, 10);
        expect({for (final q in suyas) if (q.tipo == TipoPregunta.virajes) q.plan!.sid}, {for (final s in sidsDe(pista)) s.nombre});
        for (final t in [TipoPregunta.puntos, TipoPregunta.rutas]) {
          expect(suyas.where((q) => q.tipo == t).length, inInclusiveRange(2, 3));
        }
        for (final q in suyas) {
          expect(q.tipo == TipoPregunta.puntos ? puntosSid(pista).contains(q.punto) : q.plan!.salida.pista == pista, isTrue);
        }
      }
      expect({for (final q in l) '${q.pista} ${q.tipo} ${q.plan?.sid ?? q.punto}'}.length, 20);
      if (l.take(10).any((q) => q.pista == '36') && l.take(10).any((q) => q.pista == '18')) mezcladas++;
    }
    expect(mezcladas, greaterThan(290));
  });

  test('corrige: bien, mal y en blanco', () {
    for (var i = 0; i < 40; i++) {
      for (final q in armarPrueba(Random(i))) {
        // En blanco nunca vale, ni siquiera en BACES 5L, que sigue recto.
        expect(q.correcta, isFalse);
        expect(q.explicacion, startsWith('La dejó en blanco.'));
        switch (q.tipo) {
          case TipoPregunta.puntos:
            q.nombre = q.punto;
          case TipoPregunta.rutas:
            q.marcada.addAll(q.plan!.salida.puntos.map((p) => p.nombre));
          case TipoPregunta.virajes:
            q.dichos.addAll(giros(q));
        }
        expect(q.correcta, isTrue);
        q.borrar();
        expect(q.contestada, isFalse);
        switch (q.tipo) {
          case TipoPregunta.puntos:
            q.nombre = puntosSid(q.pista).firstWhere((n) => n != q.punto);
          case TipoPregunta.rutas:
            q.marcada.add('SERTI');
          case TipoPregunta.virajes:
            q.dichos.addAll([GiroSalida.derecha, GiroSalida.izquierda]);
        }
        expect(q.correcta, isFalse);
        expect(q.explicacion, isNot(contains('en blanco')));
      }
    }
  });

  for (final tam in [const Size(1280, 800), const Size(390, 844)]) {
    testWidgets('examen completo (${tam.width.round()} px): corrige cada pregunta, la vuela y la cuenta', (t) async {
      t.view.physicalSize = tam;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: ArmarSidScreen(semilla: 3)));
      Future<void> tocar(String k) async {
        await t.ensureVisible(find.byKey(Key(k)));
        await t.pump();
        await t.tap(find.byKey(Key(k)));
        await t.pump();
      }

      await tocar('pruebaIniciar');
      await t.pumpAndSettle();
      dynamic estado() => t.state(find.byType(PruebaSidScreen));

      // Volver atrás a mitad de la prueba pregunta primero.
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await t.tap(find.text('Seguir'));
      await t.pumpAndSettle();

      final l = estado().preguntas as List<PreguntaSid>;
      final malas = <int>{};
      for (var i = 0; i < 20; i++) {
        final q = l[i];
        expect(find.text('${i + 1} / 20'), findsOneWidget);
        final blanco = i == 4, mal = i.isEven && i < 8;
        if (mal) malas.add(i);
        if (!blanco) {
          switch (q.tipo) {
            case TipoPregunta.puntos:
              await tocar('punto_${mal ? puntosSid(q.pista).firstWhere((n) => n != q.punto) : q.punto}');
            case TipoPregunta.rutas:
              for (final n in mal ? ['SERTI'] : [for (final p in q.plan!.salida.puntos) p.nombre]) {
                await tocar('armarPunto_$n');
              }
            case TipoPregunta.virajes:
              for (final g in mal ? [GiroSalida.derecha, GiroSalida.izquierda] : giros(q)) {
                await tocar('viraje_${g.name}');
              }
          }
        }
        expect(find.textContaining('orrecto'), findsNothing);
        await tocar(blanco ? 'pruebaBlanco' : 'pruebaComprobar');
        if (q.plan != null && !blanco) {
          // Mientras vuela no corrige ni deja cambiar la respuesta.
          await t.pump(const Duration(milliseconds: 100));
          expect(find.textContaining('orrecto'), findsNothing);
          expect(t.widget<ButtonStyleButton>(find.byKey(const Key('pruebaBorrar'))).onPressed, isNull);
          await t.pump(const Duration(milliseconds: 700));
          await t.pump();
        }
        expect(find.textContaining(mal ? '✗ Incorrecto' : '✓ Correcto'), findsOneWidget, reason: '$i');
        expect(find.text('✓ ${i + 1 - malas.length}'), findsOneWidget);
        expect(find.text('✗ ${malas.length}'), findsOneWidget);
        await tocar('pruebaSiguiente');
      }
      expect(find.text('${20 - malas.length} de 20 · ${(20 - malas.length) * 5} %'), findsOneWidget);
      expect(estado().actual, malas.first);
      for (var i = 0; i < 20; i++) {
        await tocar('pruebaRevisar_$i');
        expect(find.textContaining(malas.contains(i) ? '✗ Incorrecto' : '✓ Correcto'), findsOneWidget, reason: '$i');
      }
      await t.pumpAndSettle();
      await tocar('pruebaOtra');
      expect(find.byKey(const Key('pruebaComprobar')), findsOneWidget);
      expect(find.text('1 / 20'), findsOneWidget);
      expect(identical(estado().preguntas, l), isFalse);
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await tocar('pruebaSalir');
      await t.pumpAndSettle();
      expect(find.byType(PruebaSidScreen), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
