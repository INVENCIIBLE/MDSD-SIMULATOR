import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/ingles/examen_ingles.dart';
import 'package:mdsd_simulator/screens/juego/examen_ingles_screen.dart';

Future<void> tocar(WidgetTester t, String clave) async {
  final b = find.byKey(Key(clave));
  await t.scrollUntilVisible(b, 200, scrollable: find.byType(Scrollable).first);
  await t.tap(b);
  await t.pump();
}

void main() {
  test('el examen trae 50 preguntas válidas, numeradas 1..50', () {
    expect(examenIngles.length, 50);
    expect([for (final p in examenIngles) p.n], List.generate(50, (i) => i + 1));
    for (final p in examenIngles) {
      expect(p.opciones.length, 4, reason: '#${p.n}');
      expect(p.correctas, isNotEmpty, reason: '#${p.n}');
      expect(p.correctas.every((c) => c >= 0 && c < p.opciones.length), isTrue, reason: '#${p.n}');
      expect(p.enunciado, contains('___'), reason: '#${p.n}');
      expect(p.explicacion.trim(), isNotEmpty, reason: '#${p.n}');
    }
  });

  test('respuestas corregidas en rojo en el examen', () {
    String r(int n) => examenIngles[n - 1].opciones[examenIngles[n - 1].correcta];
    expect(r(7), 'Did… eat');
    expect(r(10), 'There… any');
    expect(r(13), 'themselves');
    expect(r(32), 'wants… doctor');
    expect(r(48), 'rather');
    expect(examenIngles[37].correctas, {1, 3}); // men y women
  });

  test('el código secreto es 252500', () {
    expect(codigoSecretoValido('252500'), isTrue);
    expect(codigoSecretoValido('123456'), isFalse);
    expect(codigoSecretoValido(''), isFalse);
  });

  test('mezclar opciones conserva la respuesta correcta', () {
    final m = mezclarExamen(examenIngles, opciones: true, azar: Random(7));
    expect(m.length, 50);
    for (final p in m) {
      final o = examenIngles.firstWhere((x) => x.n == p.n);
      expect({for (final c in p.correctas) p.opciones[c]}, {for (final c in o.correctas) o.opciones[c]});
    }
  });

  testWidgets('modo examen: se corrige al terminar', (t) async {
    final ps = examenIngles.take(2).toList();
    await t.pumpWidget(MaterialApp(home: ExamenInglesScreen(preguntas: ps)));
    await tocar(t, 'inglesEmpezar');
    await tocar(t, 'inglesOpcion_${ps[0].correcta}');
    expect(find.byKey(const Key('inglesVeredicto')), findsNothing); // sin pistas en examen
    await tocar(t, 'inglesSiguiente');
    await tocar(t, 'inglesOpcion_${ps[1].correcta == 0 ? 1 : 0}');
    await tocar(t, 'inglesTerminar');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('confirmarTerminar')));
    await t.pumpAndSettle();
    expect(find.text('50%'), findsOneWidget);
    expect(find.byKey(const Key('inglesRepasar')), findsOneWidget);
  });

  testWidgets('modo práctica: explicación al momento', (t) async {
    final ps = examenIngles.take(1).toList();
    await t.pumpWidget(MaterialApp(home: ExamenInglesScreen(preguntas: ps)));
    await t.tap(find.text('Práctica'));
    await t.pump();
    await tocar(t, 'inglesEmpezar');
    await tocar(t, 'inglesOpcion_${ps[0].correcta}');
    expect(find.text('¡Correcto!'), findsOneWidget);
    expect(find.text(ps[0].explicacion), findsOneWidget);
  });
}
