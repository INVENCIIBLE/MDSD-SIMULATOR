import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/screens/juego/torre_screen.dart';

void main() {
  TorreScreen.servidorOps = '';
  for (final tam in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('tira rosa vacía para un tránsito VFR (${tam.width.toInt()} px)', (t) async {
      TorreScreen.sonidosActivos = false;
      t.view.physicalSize = tam;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: TorreScreen()));
      await t.scrollUntilVisible(find.byKey(const Key('empezar')), 200, scrollable: find.byType(Scrollable).first);
      await t.tap(find.byKey(const Key('empezar')));
      for (var i = 0; i < 30; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      if (tam.width < 1000) {
        await t.tap(find.byKey(const Key('verTiras')));
        await t.pump(const Duration(milliseconds: 100));
      }
      await t.tap(find.byKey(const ValueKey('nuevaTiraVfr')));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('tiraVfr_1')), findsOneWidget);
      // Sale vacía: se llena a mano.
      final campo = find.byKey(const ValueKey('vfr_indicativo_1'));
      expect((t.widget<TextFormField>(campo)).initialValue, isEmpty);
      await t.enterText(campo, 'n130cr');
      await t.enterText(find.byKey(const ValueKey('vfr_tipo_1')), 'r44');
      await t.tap(find.byKey(const ValueKey('vfr_sello_contacto_1')));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('N130CR'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.byKey(const ValueKey('quitarTiraVfr_1')));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('tiraVfr_1')), findsNothing);
      await t.tap(find.byKey(const Key('pausa')));
      await t.pump(const Duration(milliseconds: 100));
    });
  }
}
