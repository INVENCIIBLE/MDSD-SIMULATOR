import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/frecuencias.dart';
import 'package:mdsd_simulator/screens/juego/frecuencias_screen.dart';

void main() {
  test('están las principales y ninguna secundaria', () {
    String de(String d) => frecuencias.singleWhere((f) => f.dependencia == d).mhz;
    expect(de('Torre Las Américas'), '118.1');
    expect(de('Aproximación Las Américas'), '119.3');
    expect(de('Control Santo Domingo, sector norte'), '124.3');
    expect(de('Control Santo Domingo, sector sur'), '125.65');
    const secundarias = ['122.95', '118.85', '118.775', '119.85', '119.95', '122.2', '124.8', '123.75'];
    expect(frecuencias.where((f) => secundarias.contains(f.mhz)), isEmpty);
    expect(frecuencias.map((f) => f.dependencia).toSet().length, frecuencias.length);
  });

  test('formas de escribirla', () {
    final f = frecuencias.first; // 118.1
    for (final s in ['118.1', '118,1', '118.10', '118.100', '1181', '118 decimal 1', ' 118.1 MHz']) {
      expect(frecuenciaCorrecta(f, s), isTrue, reason: s);
    }
    for (final s in ['118.15', '118.01', '18.1', '11.81', '119.3', '', 'hola', '118']) {
      expect(frecuenciaCorrecta(f, s), isFalse, reason: s);
    }
    expect(frecuenciaCorrecta(const Frecuencia(GrupoFrec.torre, 'x', '', '118.0'), '118'), isTrue);
  });

  test('cada pregunta de elegir tiene cuatro opciones y una sola correcta', () {
    for (var s = 0; s < 100; s++) {
      for (final g in [null, ...GrupoFrec.values]) {
        final l = armarFrecuencias(grupo: g, azar: Random(s));
        expect(l.map((p) => p.frec).toSet(), frecuenciasDe(g).toSet());
        for (final p in l) {
          expect(p.opciones.toSet().length, 4);
          final validas = p.opciones.where((o) => p.alReves
              ? frecuencias.singleWhere((f) => f.dependencia == o).mhz == p.frec.mhz
              : o == p.frec.mhz);
          expect(validas, [p.respuesta]);
        }
      }
    }
  });

  for (final ancho in [375.0, 1280.0]) {
    testWidgets('pantalla: la fallada vuelve al final y la nota cuenta el primer intento ($ancho px)', (t) async {
      t.view.physicalSize = Size(ancho, 812);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: FrecuenciasScreen(semilla: 3)));
      Future<void> toca(String k) async {
        await t.ensureVisible(find.byKey(Key(k)));
        await t.tap(find.byKey(Key(k)));
        await t.pumpAndSettle();
      }

      for (final modoEscribir in [false, true]) {
        await toca('frecGrupo_acc');
        await t.tap(find.text(modoEscribir ? 'Escribir' : 'Elegir'));
        await t.pumpAndSettle();
        await toca('frecEmpezar');
        for (var i = 0; i < 4; i++) {
          final p = (t.state(find.byType(FrecuenciasScreen)) as dynamic).q as PreguntaFrec;
          final mala = i == 0;
          if (modoEscribir) {
            await t.enterText(find.byKey(const Key('frecEscribir')), mala ? '118.1' : p.frec.mhz);
            await t.testTextInput.receiveAction(TextInputAction.done);
            await t.pumpAndSettle();
          } else {
            await toca('frecOpcion_${p.opciones.indexWhere((o) => p.correcta(o) != mala)}');
          }
          expect(find.textContaining(mala ? 'Incorrecto' : '✓ Correcto'), findsOneWidget);
          await toca('frecSiguiente');
        }
        expect(t.widget<Text>(find.byKey(const Key('frecNota'))).data, '2 de 3 · 67 %');
        expect(t.takeException(), isNull);
        await toca('frecVolver');
      }
    });
  }
}
