import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/config_tiras.dart';
import 'package:mdsd_simulator/screens/juego/torre_screen.dart';

void main() {
  group('ConfigTiras', () {
    test('por defecto: idioma encendido arriba a la derecha en las dos; C+APP apagado', () {
      final c = ConfigTiras();
      expect(c.enLugar(true, Lugar.arribaDer)?.id, ConfigTiras.idioma);
      expect(c.enLugar(false, Lugar.arribaDer)?.id, ConfigTiras.idioma);
      expect(c.aire.firstWhere((m) => m.id == ConfigTiras.condiciones).activa, isFalse);
      expect(c.aire.first.opciones, ['EN', 'ES']);
    });

    test('aire: 4 esquinas y nunca dos marcas en la misma; sin lugar no enciende', () {
      final c = ConfigTiras();
      c.activar(true, c.aire[1], true);
      final p1 = c.agregarPropia(true)..texto = 'RNV';
      final p2 = c.agregarPropia(true);
      expect([for (final m in c.aire) m.activa], everyElement(isTrue));
      expect({for (final m in c.aire) m.lugar}.length, 4);
      final p3 = c.agregarPropia(true);
      expect(p3.activa, isFalse, reason: 'no queda esquina libre');
      // Mover a un lugar ocupado: cambian de lugar.
      final de = p1.lugar, a = p2.lugar;
      c.mover(true, p1, a);
      expect(p1.lugar, a);
      expect(p2.lugar, de);
      // El medio no existe en las de aire.
      c.mover(true, p1, Lugar.medioIzq);
      expect(p1.lugar, a);
      expect(p1.opciones, ['RNV']);
    });

    test('tierra: seis lugares para varias marcas', () {
      final c = ConfigTiras();
      for (var i = 0; i < 5; i++) {
        expect(c.agregarPropia(false).activa, isTrue);
      }
      expect(c.agregarPropia(false).activa, isFalse);
      expect({for (final m in c.tierra.where((m) => m.activa)) m.lugar}.length, 6);
    });

    test('se guarda y se recupera igual', () {
      final c = ConfigTiras();
      c.activar(true, c.aire[1], true);
      c.agregarPropia(true).texto = 'OK';
      c.mover(false, c.tierra.first, Lugar.medioIzq);
      c.agregarPropia(false).texto = 'HOLD';
      final d = ConfigTiras()..deJson(c.aJson());
      expect(d.aJson(), c.aJson());
      // Una marca nueva no repite el número de otra ya guardada.
      expect(d.agregarPropia(true).id, isNot(anyOf('p1', 'p2')));
    });
  });

  testWidgets('menú Tiras: interruptores, lugar, marca propia y guardar', (t) async {
    TorreScreen.servidorOps = '';
    TorreScreen.sonidosActivos = false;
    t.view.physicalSize = const Size(1280, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: TorreScreen()));
    await t.tap(find.byKey(const Key('modo_tiras')));
    await t.pump();
    expect(find.byKey(const Key('marca_idioma_EN_muestraLlegada')), findsOneWidget);
    expect(find.byKey(const Key('marca_condiciones_C+APP_muestraLlegada')), findsNothing);
    // Encender C+APP en las de aire: sale en la muestra.
    await t.tap(find.byKey(const Key('activar_aire_condiciones')));
    await t.pump();
    expect(find.byKey(const Key('marca_condiciones_C+APP_muestraLlegada')), findsOneWidget);
    // Apagar el idioma en las de tierra: deja de salir.
    await t.tap(find.byKey(const Key('activar_tierra_idioma')));
    await t.pump();
    expect(find.byKey(const Key('marca_idioma_EN_muestraSalida')), findsNothing);
    // Mover el idioma de aire abajo a la izquierda.
    await t.tap(find.byKey(const Key('lugar_aire_idioma_abajoIzq')));
    await t.pump();
    final muestra = t.getRect(find.byKey(const Key('muestraLlegada')));
    expect(t.getCenter(find.byKey(const Key('marca_idioma_EN_muestraLlegada'))).dy, greaterThan(muestra.center.dy));
    // Dos marcas propias en la de tierra.
    await t.tap(find.byKey(const Key('agregarMarca_tierra')));
    await t.pump();
    await t.tap(find.byKey(const Key('agregarMarca_tierra')));
    await t.pump();
    final textos = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('texto_tierra_'));
    expect(textos, findsNWidgets(2));
    await t.enterText(textos.first, 'hold');
    await t.pump();
    expect(find.text('HOLD'), findsWidgets);
    // Tocar la marca en la muestra: queda en negrita y sola.
    await t.tap(find.byKey(const Key('marca_idioma_ES_muestraLlegada')));
    await t.pump();
    expect(find.byKey(const Key('marca_idioma_EN_muestraLlegada')), findsNothing);
    // Guardar.
    expect(find.text('Hay cambios sin guardar'), findsOneWidget);
    await t.tap(find.byKey(const Key('guardarTiras')));
    await t.pump();
    expect(find.text('Hay cambios sin guardar'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
