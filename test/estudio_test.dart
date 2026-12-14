import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/estudio/banco_preguntas.dart';
import 'package:mdsd_simulator/screens/juego/estudio_screen.dart';

void main() {
  final banco = leerGuia(File(rutaGuiaIdac).readAsStringSync());

  test('el banco de la guía trae 300 preguntas, todas con respuesta válida', () {
    expect(banco.length, 300);
    for (final p in banco) {
      expect(p.opciones.length, greaterThanOrEqualTo(2), reason: 'guía #${p.n}');
      expect(p.correcta, inInclusiveRange(0, p.opciones.length - 1), reason: 'guía #${p.n}');
      expect(p.pregunta.trim(), isNotEmpty);
    }
    expect(materiasDe(banco).length, 3);
  });

  test('respuestas puntuales de la guía', () {
    PreguntaGuia n(int i) => banco.firstWhere((p) => p.n == i);
    expect(n(3).opciones[n(3).correcta], '1 minuto de separación');
    expect(n(162).opciones[n(162).correcta], 'Servicio de tránsito aéreo (ATS)'); // marcado en amarillo
    expect(n(197).opciones[n(197).correcta], 'Plan de vuelo presentado');
  });

  test('elegir preguntas: cantidad pedida, sin repetir, filtrando materia', () {
    final r = elegirPreguntas(banco, 50, azar: Random(1));
    expect(r.length, 50);
    expect(r.map((p) => p.n).toSet().length, 50);
    final m = materiasDe(banco).first;
    final todas = elegirPreguntas(banco, 9999, materia: m);
    expect(todas.every((p) => p.materia == m), isTrue);
    expect(todas.length, banco.where((p) => p.materia == m).length);
  });

  testWidgets('responder marca correcta/incorrecta y da el resultado', (t) async {
    final ps = banco.take(2).toList();
    await t.pumpWidget(MaterialApp(home: EstudioScreen(preguntas: ps)));
    // Primera: elige la correcta.
    await t.tap(find.byKey(Key('estudioOpcion_${ps[0].correcta}')));
    await t.pump();
    expect(find.text('¡Correcto!'), findsOneWidget);
    await t.tap(find.byKey(const Key('estudioSiguiente')));
    await t.pump();
    // Segunda: elige una incorrecta.
    final mala = ps[1].correcta == 0 ? 1 : 0;
    await t.tap(find.byKey(Key('estudioOpcion_$mala')));
    await t.pump();
    expect(find.textContaining('Incorrecto'), findsOneWidget);
    await t.tap(find.byKey(const Key('estudioSiguiente')));
    await t.pump();
    expect(find.text('50%'), findsOneWidget);
    expect(find.byKey(const Key('estudioRepasar')), findsOneWidget);
  });
}
