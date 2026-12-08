import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/screens/juego/torre_screen.dart';

void main() {
  for (final tam in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('menú, empezar turno y escribir una orden (${tam.width.toInt()} px)', (t) async {
      TorreScreen.sonidosActivos = false;
      t.view.physicalSize = tam;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: TorreScreen()));
      expect(find.text('Torre MDSD'), findsOneWidget);
      await t.ensureVisible(find.byKey(const Key('empezar')));
      await t.tap(find.byKey(const Key('empezar')));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('mapa')), findsOneWidget);
      expect(find.textContaining('Turno iniciado'), findsOneWidget);
      // Pasan unos segundos: llega el primer avión y llama.
      for (var i = 0; i < 80; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.textContaining('en final pista 18'), findsWidgets);
      await t.enterText(find.byKey(const Key('orden')), 'buenas tardes');
      await t.tap(find.byKey(const Key('enviar')));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('No se identificó el indicativo'), findsWidgets);
      expect(t.takeException(), isNull);
      await t.tap(find.byKey(const Key('pausa')));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byTooltip('Reanudar'), findsOneWidget);
      await t.tap(find.byTooltip('Salir del turno'));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('Torre MDSD'), findsOneWidget);
    });
  }
}
