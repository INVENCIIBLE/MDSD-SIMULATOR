import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/screens/juego/torre_screen.dart';

void main() {
  TorreScreen.servidorOps = '';
  testWidgets('opción de VFR en el menú y medidor con el clic central', (t) async {
    TorreScreen.sonidosActivos = false;
    t.view.physicalSize = const Size(1280, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: TorreScreen()));
    await t.pump(const Duration(milliseconds: 100));
    // Las opciones de duración y descanso se ven con los VFR activos.
    expect(find.text('7 min (rápido)'), findsOneWidget);
    expect(find.text('10 min (real)'), findsOneWidget);
    expect(find.text('2 min'), findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const Key('vfrActivos')), 200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.byKey(const Key('vfrActivos')));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('7 min (rápido)'), findsNothing);
    await t.tap(find.byKey(const Key('vfrActivos')));
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.text('7 min (rápido)'));
    await t.tap(find.text('2 min'));
    await t.pump(const Duration(milliseconds: 100));

    await t.scrollUntilVisible(find.byKey(const Key('empezar')), 200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.byKey(const Key('empezar')));
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    // Arrastre con el botón central sobre el mapa.
    final centro = t.getCenter(find.byKey(const Key('mapa')));
    final g = await t.startGesture(centro, kind: PointerDeviceKind.mouse, buttons: kMiddleMouseButton);
    await t.pump();
    await g.moveBy(const Offset(60, 40));
    await t.pump();
    await g.moveBy(const Offset(60, 40));
    await t.pump();
    await g.up();
    await t.pump(const Duration(milliseconds: 100));
    // Un clic central sin arrastrar borra.
    final g2 = await t.startGesture(centro, kind: PointerDeviceKind.mouse, buttons: kMiddleMouseButton);
    await g2.up();
    await t.pump(const Duration(milliseconds: 100));
    expect(t.takeException(), isNull);
    await t.tap(find.byKey(const Key('pausa')));
    await t.pump(const Duration(milliseconds: 100));
  });
}
