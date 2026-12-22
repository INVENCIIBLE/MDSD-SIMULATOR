import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/estudio/banco_preguntas.dart';
import 'package:mdsd_simulator/screens/juego/estudio_screen.dart';
import 'package:mdsd_simulator/screens/juego/torre_screen.dart';

/// Baja hasta «Siguiente» (la cita del RAD puede empujarlo fuera) y lo toca.
Future<void> siguiente(WidgetTester t) async {
  final b = find.byKey(const Key('estudioSiguiente'));
  await t.scrollUntilVisible(b, 200, scrollable: find.byType(Scrollable).first);
  await t.tap(b);
}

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

  test('Carta de Acuerdo APP Las Américas: 50 preguntas de 4 opciones', () {
    final carta = leerGuia(File(rutaCartaApp).readAsStringSync());
    expect([for (final p in carta) p.n], [for (var i = 1; i <= 50; i++) i]);
    expect(carta.every((p) => p.opciones.length == 4 && p.origen == 'Carta'), isTrue);
    expect(materiasDe(carta), ['Carta de Acuerdo APP Las Américas']);
    String r(int n) => carta[n - 1].opciones[carta[n - 1].correcta];
    expect(r(1), 'Rumbo de pista y 3,000 pies hasta 10 NM');
    expect(r(27), '"RQ" en el Texto Operativo y la hora estimada en el aire en ETB');
    expect(r(44), 'Después del aterrizaje');
    expect(r(50), 'IDAC/ATS-8000');
    // Mezcladas: mismas opciones, misma correcta, y la letra ya no se repite.
    final azar = Random(1);
    final letras = [0, 0, 0, 0];
    for (final p in carta) {
      final m = p.mezclada(azar);
      expect(m.opciones.toSet(), p.opciones.toSet());
      expect(m.opciones[m.correcta], p.opciones[p.correcta]);
      expect((m.n, m.pregunta, m.origen), (p.n, p.pregunta, p.origen));
      letras[m.correcta]++;
    }
    expect(letras.every((c) => c >= 5 && c <= 20), isTrue, reason: '$letras');
  });

  for (final tam in [const Size(390, 844), const Size(1280, 1000)]) {
    testWidgets('Estudio: elegir la Carta de Acuerdo y empezar (${tam.width.toInt()} px)', (t) async {
      TorreScreen.servidorOps = '';
      TorreScreen.sonidosActivos = false;
      t.view.physicalSize = tam;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.runAsync(() async {
        await cargarGuia();
        await cargarGuia(ruta: rutaCartaApp);
      });
      await t.pumpWidget(const MaterialApp(home: TorreScreen()));
      await t.pump();
      Future<void> tocar(String k) async {
        await t.ensureVisible(find.byKey(Key(k)));
        await t.tap(find.byKey(Key(k)));
        await t.pump(const Duration(milliseconds: 300));
      }

      await tocar('modo_estudio');
      expect(find.text('Materia'), findsOneWidget);
      await tocar('estudioCantidad_100');
      await tocar('estudioSeccion_carta');
      expect(find.text('Materia'), findsNothing);
      expect(t.widget<ChoiceChip>(find.byKey(const Key('estudioCantidad_todas'))).selected, isTrue);
      expect(find.text('Todas (50)'), findsOneWidget);
      await tocar('empezarEstudio');
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Pregunta 1 de 50'), findsOneWidget);
      expect(find.textContaining('Carta #'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  test('las preguntas de definiciones citan el RAD 1', () {
    bool rad1(CitaReglamento c) => c.fuente.startsWith('RAD 1 (');
    final citadas = banco.where((p) => p.citas.any(rad1)).toList();
    expect(citadas.length, 127);
    for (final p in citadas) {
      final c = p.citas.firstWhere(rad1);
      expect(c.fuente, startsWith('RAD 1 (Enm. 6), 1.'), reason: 'guía #${p.n}');
      expect(c.fuente, matches(RegExp(r'pág\. \d+$')), reason: 'guía #${p.n}');
      expect(c.texto.trim(), isNotEmpty, reason: 'guía #${p.n}');
    }
    PreguntaGuia n(int i) => banco.firstWhere((p) => p.n == i);
    expect(n(134).citas.single.termino, 'Umbral');
    expect(n(134).citas.single.texto, 'Comienzo de la parte de pista utilizable para el aterrizaje.');
    expect(n(134).citas.single.fuente, 'RAD 1 (Enm. 6), 1.1 Definiciones, pág. 96');
    expect(n(213).citas.single.termino, 'IFR'); // de la sección de abreviaturas
    expect(n(3).citas.where(rad1), isEmpty); // separaciones por minutos: no es una definición del RAD 1
  });

  test('las preguntas de tránsito aéreo citan el RAD 11', () {
    bool rad11(CitaReglamento c) => c.fuente.startsWith('RAD 11 (');
    final citadas = banco.where((p) => p.citas.any(rad11)).toList();
    expect(citadas.length, 38);
    for (final p in citadas) {
      for (final c in p.citas.where(rad11)) {
        expect(c.fuente, matches(RegExp(r'^RAD 11 \(Enm\. 10\), 11\.\d+.*, pág\. \d+$')), reason: 'guía #${p.n}');
        expect(c.texto.trim(), isNotEmpty, reason: 'guía #${p.n}');
      }
    }
    PreguntaGuia n(int i) => banco.firstWhere((p) => p.n == i);
    final c = n(246).citas.firstWhere(rad11); // contenido de las autorizaciones
    expect(c.fuente, 'RAD 11 (Enm. 10), 11.69 b), pág. 28');
    expect(c.texto, contains('2) El límite de la autorización.'));
    expect(n(246).citas.where(rad11).length, 1);
  });

  test('las preguntas de reglas del aire citan el RAD 2', () {
    bool rad2(CitaReglamento c) => c.fuente.startsWith('RAD 2 (');
    final citadas = banco.where((p) => p.citas.any(rad2)).toList();
    expect(citadas.length, 20);
    for (final p in citadas) {
      for (final c in p.citas.where(rad2)) {
        expect(c.fuente, matches(RegExp(r'^RAD 2 \(Enm\. 6\), .+, pág\. (AP-[A-D] )?\d+$')), reason: 'guía #${p.n}');
        expect(c.texto.trim(), isNotEmpty, reason: 'guía #${p.n}');
      }
    }
    PreguntaGuia n(int i) => banco.firstWhere((p) => p.n == i);
    final socorro = n(7).citas.single; // MAYDAY, no PAN PAN
    expect(socorro.fuente, 'RAD 2 (Enm. 6), Apéndice A, 1.1, pág. AP-A 1');
    expect(socorro.texto, contains('MAYDAY'));
    expect(n(54).citas.single.texto, contains('Verde fija: autorizado para aterrizar.'));
    expect(n(177).citas.length, 2); // RAD 11 y RAD 2
  });

  test('las preguntas de procedimientos citan el Doc 4444', () {
    bool doc(CitaReglamento c) => c.fuente.startsWith('Doc 4444 (');
    final citadas = banco.where((p) => p.citas.any(doc)).toList();
    expect(citadas.length, 132);
    for (final p in citadas) {
      for (final c in p.citas.where(doc)) {
        expect(c.fuente, matches(RegExp(r'^Doc 4444 \(PANS-ATM, 15\.ª ed\.\), .+, pág\. \d{1,2}-\d+$')), reason: 'guía #${p.n}');
        expect(c.texto.trim(), isNotEmpty, reason: 'guía #${p.n}');
      }
    }
    PreguntaGuia n(int i) => banco.firstWhere((p) => p.n == i);
    final c = n(33).citas.single; // 2 minutos si la precedente va 40 kt más rápido
    expect(c.fuente, 'Doc 4444 (PANS-ATM, 15.ª ed.), 5.6.2, pág. 5-33');
    expect(c.texto, startsWith('Se requieren 2 minutos entre despegues'));
    expect(n(36).citas.single.texto, contains('“IMPOSIBLE”'));
    // Solo quedan sin cita las que ningún documento recibido responde.
    expect(banco.where((p) => p.citas.isEmpty).map((p) => p.n), [171, 185, 201, 202, 286, 293]);
  });

  testWidgets('al responder, bien o mal, se ve la cita del reglamento', (t) async {
    PreguntaGuia n(int i) => banco.firstWhere((p) => p.n == i);
    final ps = [n(134), n(246)]; // Umbral (RAD 1) y autorizaciones (RAD 11)
    final cita = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('estudioCita_'));
    await t.pumpWidget(MaterialApp(home: EstudioScreen(preguntas: ps)));
    expect(cita, findsNothing);
    await t.tap(find.byKey(Key('estudioOpcion_${ps[0].correcta}')));
    await t.pump();
    expect(cita, findsOneWidget);
    expect(find.textContaining('pág. 96'), findsOneWidget);
    await siguiente(t);
    await t.pump();
    await t.tap(find.byKey(Key('estudioOpcion_${ps[1].correcta == 0 ? 1 : 0}')));
    await t.pump();
    expect(find.textContaining('Incorrecto'), findsOneWidget);
    expect(cita, findsNWidgets(ps[1].citas.length));
    expect(find.textContaining('RAD 11 (Enm. 10), 11.69 b)'), findsOneWidget);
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
    await siguiente(t);
    await t.pump();
    // Segunda: elige una incorrecta.
    final mala = ps[1].correcta == 0 ? 1 : 0;
    await t.tap(find.byKey(Key('estudioOpcion_$mala')));
    await t.pump();
    expect(find.textContaining('Incorrecto'), findsOneWidget);
    await siguiente(t);
    await t.pump();
    expect(find.text('50%'), findsOneWidget);
    expect(find.byKey(const Key('estudioRepasar')), findsOneWidget);
  });
}
