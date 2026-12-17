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
      expect(find.byKey(const Key('pttTwrEs')), findsOneWidget);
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
      // El botón (o doble clic en la tira) abre la Planning Window; la ETD se escribe a mano.
      await t.tap(find.byIcon(Icons.print).first);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('planningWindow')), findsOneWidget);
      await t.ensureVisible(find.byKey(const Key('etdPlanning')));
      await t.tap(find.byKey(const Key('etdPlanning')));
      await t.pump(const Duration(milliseconds: 300));
      expect(t.widget<TextField>(find.byKey(const Key('etdEntrada'))).controller!.text, isEmpty, reason: 'la hora no viene puesta');
      final actual = RegExp(r'actual (\d{4})').firstMatch(t.widget<Text>(find.byKey(const Key('avisoPlanning'))).data!)!.group(1)!;
      await t.enterText(find.byKey(const Key('etdEntrada')), '99');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('INACTIVE'), findsOneWidget, reason: 'hora inválida: no imprime');
      final mins = (int.parse(actual.substring(0, 2)) * 60 + int.parse(actual.substring(2)) + 31) % 1440;
      await t.enterText(find.byKey(const Key('etdEntrada')), '${(mins ~/ 60).toString().padLeft(2, '0')}${(mins % 60).toString().padLeft(2, '0')}');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.byKey(const Key('cerrarPlanning')));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('SALIDAS (1)'), findsOneWidget);
      expect(t.takeException(), isNull);
      // Botón de la barra de parada de delta (en la 18 arranca apagada).
      expect(find.text('BARRA D OFF'), findsOneWidget);
      await t.tap(find.byKey(const Key('barraDelta')));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('BARRA D ON'), findsOneWidget);
      expect(t.takeException(), isNull);
      if (tam.width >= 1000) {
        // Marca de idioma en una tira de aire: al tocar EN se va ES y vuelve al tocarla otra vez.
        Finder marca(String op) => find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('marca_idioma_${op}_') && !(w.key! as ValueKey<String>).value.contains('muestra'));
        final antesEs = marca('ES').evaluate().length;
        expect(antesEs, greaterThan(0));
        expect(find.text('LAND'), findsWidgets);
        await t.tap(marca('EN').first);
        await t.pump();
        expect(marca('ES').evaluate().length, antesEs - 1);
        await t.tap(marca('EN').first);
        await t.pump();
        expect(marca('ES').evaluate().length, antesEs);
        // Registro de radio flotante sobre el radar: crece, se mueve y se minimiza.
        final chat = find.byKey(const Key('chatFlotante'));
        final antes = t.getSize(chat);
        await t.drag(find.byKey(const Key('alzarChat')), const Offset(0, -60));
        await t.drag(find.byKey(const Key('ensancharChat')), const Offset(40, 0));
        await t.pump();
        expect(t.getSize(chat).width, greaterThan(antes.width + 10));
        expect(t.getSize(chat).height, greaterThan(antes.height + 30));
        final x = t.getTopLeft(chat).dx;
        await t.drag(find.byKey(const Key('moverChat')), const Offset(30, 0));
        await t.pump();
        expect(t.getTopLeft(chat).dx, greaterThan(x));
        await t.tap(find.byKey(const Key('minimizarChat')));
        await t.pump();
        expect(chat, findsNothing);
        await t.tap(find.byKey(const Key('abrirChat')));
        await t.pump();
        expect(chat, findsOneWidget);
      }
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
    await t.tap(find.byKey(const Key('ajustes')));
    await t.pump(const Duration(milliseconds: 300));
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

  test('tira de salida impresa: encima de la última, o la vacía más cercana', () {
    List<String?> tablero(Map<int, String> ocupadas) => [for (var i = 0; i < 11; i++) ocupadas[i + 1]];
    // Vacío: casilla 4.
    expect(casillaParaSalida(tablero({})) + 1, 4);
    // Encima de la última.
    expect(casillaParaSalida(tablero({4: 'A', 5: 'B'})) + 1, 6);
    expect(casillaParaSalida(tablero({1: 'A'})) + 1, 2);
    expect(casillaParaSalida(tablero({2: 'A', 7: 'B'})) + 1, 8);
    // La última en la 10: la vacía más cercana (hacia abajo primero).
    expect(casillaParaSalida(tablero({8: 'A', 10: 'B'})) + 1, 9);
    expect(casillaParaSalida(tablero({3: 'A', 8: 'B', 9: 'C', 10: 'D'})) + 1, 7);
    // Todas de la 1 a la 10 ocupadas: la 11.
    expect(casillaParaSalida(tablero({for (var i = 1; i <= 10; i++) i: 'T$i'})) + 1, 11);
  });

  test('tira que sale: las de encima bajan una casilla', () {
    List<String?> tablero(Map<int, String> ocupadas) => [for (var i = 0; i < 11; i++) ocupadas[i + 1]];
    Map<int, String> ver(List<String?> c) => {for (var i = 0; i < c.length; i++) if (c[i] != null) i + 1: c[i]!};
    // Sale B (casilla 5): C y D bajan una; A, debajo, no se mueve.
    final c = tablero({4: 'A', 5: 'B', 6: 'C', 9: 'D'});
    final movidas = quitarYBajarTiras(c, (id) => id != 'B');
    expect(ver(c), {4: 'A', 5: 'C', 8: 'D'});
    expect(movidas, {'C': 5, 'D': 8}); // índice de donde venían
    expect(c.length, 11);
    // Salen dos: cada una hace bajar a las de encima.
    final d = tablero({1: 'A', 2: 'B', 3: 'C', 4: 'D'});
    quitarYBajarTiras(d, (id) => id != 'A' && id != 'C');
    expect(ver(d), {1: 'B', 2: 'D'});
    // Sin salidas, nada se mueve.
    final e = tablero({4: 'A'});
    expect(quitarYBajarTiras(e, (_) => true), isEmpty);
    expect(ver(e), {4: 'A'});
  });

  test('botón bajar: todas abajo, sin huecos y en el mismo orden', () {
    final c = <String?>[null, null, null, 'A', null, 'B', null, null, 'C', null];
    final movidas = bajarTodasLasTiras(c);
    expect(c, ['A', 'B', 'C', null, null, null, null, null, null, null]);
    expect(movidas, {'A': 3, 'B': 5, 'C': 8});
  });
}
