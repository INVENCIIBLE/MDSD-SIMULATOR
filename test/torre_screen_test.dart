import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/screens/juego/torre_screen.dart';

void main() {
  // Sin red en las pruebas: el modo de respaldo de Operaciones.
  TorreScreen.servidorOps = '';
  for (final tam in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('menú, empezar turno y escribir una orden (${tam.width.toInt()} px)', (t) async {
      TorreScreen.sonidosActivos = false;
      t.view.physicalSize = tam;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: TorreScreen()));
      expect(find.text('Torre MDSD'), findsOneWidget);
      await t.scrollUntilVisible(find.byKey(const Key('empezar')), 200, scrollable: find.byType(Scrollable).first);
      await t.tap(find.byKey(const Key('empezar')));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('mapa')), findsOneWidget);
      expect(find.textContaining('Turno iniciado'), findsOneWidget);
      // Pasan unos segundos: llega el primer avión y llama.
      for (var i = 0; i < 80; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      // Cada piloto llama en el idioma de su aerolínea.
      expect(find.textContaining(RegExp(r'en final pista 18|on final runway 18')), findsWidgets);
      expect(find.byKey(const Key('pttTwrEn')), findsOneWidget);
      await t.enterText(find.byKey(const Key('orden')), 'buenas tardes');
      await t.tap(find.byKey(const Key('enviar')));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('No se identificó el indicativo'), findsWidgets);
      expect(t.takeException(), isNull);
      // Radio de Operaciones por texto (modo de respaldo).
      await t.tap(find.byKey(const Key('canalOps')));
      await t.pump();
      await t.enterText(find.byKey(const Key('orden')), 'adelante operaciones torre américas');
      await t.tap(find.byKey(const Key('enviar')));
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('Torre Américas, Operaciones, adelante'), findsWidgets);
      await t.tap(find.byKey(const Key('canalOps')));
      await t.pump();
      expect(find.byKey(const Key('ptt')), findsOneWidget);
      // Tiras: la llegada aparece sola; la salida se imprime con hora +30 min.
      if (tam.width < 1000) {
        await t.tap(find.byKey(const Key('verTiras')));
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('LLEGADAS (2)'), findsOneWidget);
      expect(find.text('SALIDAS (0)'), findsOneWidget);
      await t.tap(find.byIcon(Icons.print).first);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Imprimir tira de'), findsOneWidget);
      await t.enterText(find.byKey(const Key('horaTira')), '99');
      await t.tap(find.byKey(const Key('imprimir')));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('Imprimir tira de'), findsOneWidget, reason: 'hora inválida: no imprime');
      await t.tap(find.text('Cancelar'));
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.byIcon(Icons.print).first);
      await t.pump(const Duration(milliseconds: 300));
      // La hora no viene puesta: sin escribirla no imprime y dice un ejemplo.
      expect(t.widget<TextField>(find.byKey(const Key('horaTira'))).controller!.text, isEmpty);
      await t.tap(find.byKey(const Key('imprimir')));
      await t.pump(const Duration(milliseconds: 100));
      final aviso = t.widget<TextField>(find.byKey(const Key('horaTira'))).decoration!.errorText!;
      final ejemplo = RegExp(r'\d{4}').firstMatch(aviso)!.group(0)!;
      await t.enterText(find.byKey(const Key('horaTira')), ejemplo);
      await t.tap(find.byKey(const Key('imprimir')));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('SALIDAS (1)'), findsOneWidget);
      expect(t.takeException(), isNull);
      // Botón de la barra de parada de delta (en la 18 arranca apagada).
      expect(find.text('BARRA D OFF'), findsOneWidget);
      await t.tap(find.byKey(const Key('barraDelta')));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('BARRA D ON'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.byKey(const Key('pausa')));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byTooltip('Reanudar'), findsOneWidget);
      await t.tap(find.byTooltip('Salir del turno'));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('Torre MDSD'), findsOneWidget);
    });
  }

  testWidgets('pantalla de micrófono: probar una frase escrita y volver', (t) async {
    TorreScreen.sonidosActivos = false;
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: TorreScreen()));
    await t.scrollUntilVisible(find.byKey(const Key('configMic')), 200, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.byKey(const Key('configMic')));
    await t.pump(const Duration(milliseconds: 200));
    await t.tap(find.byKey(const Key('configMic')));
    await t.pump(const Duration(milliseconds: 200));
    await t.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('probarMic')), findsOneWidget);
    expect(find.textContaining('0 de 6 reconocidas'), findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const Key('fraseMic')), 200, scrollable: find.byType(Scrollable).first);
    await t.enterText(find.byKey(const Key('fraseMic')), 'yet blu 1164 pista 18 autorizado a aterrizar');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump(const Duration(milliseconds: 200));
    await t.scrollUntilVisible(find.textContaining('Avión: JetBlue 1164'), -200, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('Instrucción:'), findsOneWidget);
    expect(find.textContaining('1 de 6 reconocidas'), findsOneWidget);
    await t.enterText(find.byKey(const Key('fraseMic')), 'hola qué tal');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump(const Duration(milliseconds: 200));
    expect(find.text('No se reconoció el avión'), findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const Key('volverMic')), -200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.byKey(const Key('volverMic')));
    await t.pump(const Duration(milliseconds: 200));
    expect(find.text('Torre MDSD'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
