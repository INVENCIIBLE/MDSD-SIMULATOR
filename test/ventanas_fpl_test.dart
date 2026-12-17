import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/screens/juego/torre_screen.dart';

/// Hora actual + 31 min, leída del aviso de la Planning Window («hora actual HHMM + 30 min»).
String propuesta(WidgetTester t) {
  final aviso = t.widget<Text>(find.byKey(const Key('avisoPlanning'))).data!;
  final h = RegExp(r'actual (\d{4})').firstMatch(aviso)!.group(1)!;
  final m = (int.parse(h.substring(0, 2)) * 60 + int.parse(h.substring(2)) + 31) % 1440;
  return '${(m ~/ 60).toString().padLeft(2, '0')}${(m % 60).toString().padLeft(2, '0')}';
}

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
      expect(find.text('STAND'), findsNothing, reason: 'la posición va en la tirilla');
      expect((t.widget<Text>(find.descendant(of: find.byKey(const Key('ssrPlanning')), matching: find.byType(Text)))).data, matches(RegExp(r'^[0-7]{4}$')));
      expect((t.widget<Text>(find.byKey(const Key('rutaPlanning')))).data, isNotEmpty);
      await t.ensureVisible(find.byKey(const Key('etdPlanning')));
      await t.tap(find.byKey(const Key('etdPlanning')));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('INACTIVE'), findsOneWidget, reason: 'tocar ETD solo deja escribir la hora');
      expect(find.byKey(const Key('etdEntrada')), findsOneWidget);
      final hora = propuesta(t);
      // Una hora incompleta no vale.
      await t.enterText(find.byKey(const Key('etdEntrada')), '12');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pump(const Duration(milliseconds: 200));
      expect(find.text('INACTIVE'), findsOneWidget);
      expect(find.textContaining('cuatro cifras'), findsOneWidget);
      await t.enterText(find.byKey(const Key('etdEntrada')), hora);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('ACTIVE'), findsOneWidget);
      expect(find.textContaining('tira impresa'), findsOneWidget);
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
      // CFL y OP TEXT se escriben en la misma ventana.
      await t.enterText(find.byKey(ValueKey('cfl_$id')), '390');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pump(const Duration(milliseconds: 100));
      await t.enterText(find.byKey(ValueKey('op_$id')), 'pide 370');
      await t.pump(const Duration(milliseconds: 300));
      expect(find.descendant(of: find.byKey(ValueKey('dep_$id')), matching: find.text('390')), findsOneWidget);
      expect(find.descendant(of: find.byKey(ValueKey('dep_$id')), matching: find.text('pide 370')), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.byKey(const Key('pausa')));
      await t.pump(const Duration(milliseconds: 100));
    });
  }
}
