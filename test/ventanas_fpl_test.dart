import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/screens/juego/torre_screen.dart';

void main() {
  TorreScreen.servidorOps = '';
  for (final tam in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('Non Active FPL → Planning Window → ETD → Departure FPL → GND-DEP (${tam.width.toInt()} px)', (t) async {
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
      await t.tap(find.byKey(tam.width < 1000 ? const Key('verFplPestana') : const Key('verFpl')));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('nonActiveFpl')), findsOneWidget);
      expect(find.byKey(const Key('departureFpl')), findsOneWidget);
      final tarjeta = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('fpl_')).first;
      final id = (t.widget(tarjeta).key as ValueKey<String>).value.substring(4);
      await t.tap(tarjeta);
      await t.pump(const Duration(milliseconds: 50));
      await t.tap(tarjeta);
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('planningWindow')), findsOneWidget);
      expect(find.text('INACTIVE'), findsOneWidget);
      await t.ensureVisible(find.byKey(const Key('etdPlanning')));
      await t.tap(find.byKey(const Key('etdPlanning')));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('ACTIVE'), findsOneWidget);
      expect(find.textContaining('pasado a Departure FPL'), findsOneWidget);
      await t.tap(find.byKey(const Key('cerrarPlanning')));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byKey(ValueKey('fpl_$id')), findsNothing);
      expect(find.byKey(ValueKey('dep_$id')), findsOneWidget);
      await t.ensureVisible(find.byKey(ValueKey('gnd_$id')));
      await t.pump(const Duration(milliseconds: 100));
      await t.tap(find.byKey(ValueKey('gnd_$id')));
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.byKey(const ValueKey('gndOpcion_TAKE OFF')));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.descendant(of: find.byKey(ValueKey('dep_$id')), matching: find.text('TAKE OFF')), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.byKey(const Key('pausa')));
      await t.pump(const Duration(milliseconds: 100));
    });
  }
}
