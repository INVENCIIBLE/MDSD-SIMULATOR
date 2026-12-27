import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';
import 'package:mdsd_simulator/juego/torre/operaciones.dart';
import 'package:mdsd_simulator/juego/torre/planes_vfr.dart';
import 'package:mdsd_simulator/screens/juego/planes_vfr_screen.dart';
import 'package:mdsd_simulator/services/voz_torre.dart';

LugarVfr lugar(String n) => n == 'Las Américas' ? lasAmericas : lugaresVfr.firstWhere((l) => l.nombre == n);

PlanVfr plan({String desde = 'El Higüero', String hacia = 'La Romana', int forma = 0, int altitud = 1500}) => PlanVfr(
      id: 'HI1097',
      nombre: 'Hotel India 1097',
      habladoId: 'Hotel India uno cero nueve siete',
      tipo: tipoVfrPorCodigo('B407')!,
      desde: lugar(desde),
      hacia: lugar(hacia),
      altitud: altitud,
      pasajeros: 4,
      horas: 2,
      capitan: 'José Jiménez',
      forma: forma,
      ssr: '1215',
    );

Map<CasillaVfr, String> bueno(PlanVfr p) => {for (final c in CasillaVfr.values) c: p.valor(c)};
List<ParteVfr> faltan(PlanVfr p, Map<CasillaVfr, String> cambios) => revisarPlanVfr(p, {...bueno(p), ...cambios}).faltan;

void main() {
  group('casillas', () {
    test('las reglas de wellington', () {
      final p = plan();
      expect([for (final c in CasillaVfr.values) p.valor(c)], ['HI1097', 'V', 'G', 'B407', 'L', 'MDJB', 'MDLR', 'N0150', '015', 'CDO LRN', 'CAP JOSE JIMENEZ P/5 F/2']);
      expect(plan(hacia: 'El Higüero', desde: 'La Romana').ruta, 'CDO DHG');
      expect(plan(hacia: 'Punta Cana').ruta, 'CDO LRN PNA');
      expect(plan(desde: 'Las Américas').adep, 'MDSD');
      expect(plan(altitud: 800).rfl, '008');
      final h = plan(desde: 'Helipuerto Santo Domingo', hacia: 'Casa de Campo');
      expect((h.adep, h.ades), ('HELIPUERTO SANTO DOMINGO', 'ZZZZ'));
      expect(h.otra, contains('HELIPUERTO CASA DE CAMPO'));
    });

    test('la llamada trae todo', () {
      for (var f = 0; f < 3; f++) {
        final (t, h) = plan(desde: 'Helipuerto Santo Domingo', hacia: 'Cap Cana', forma: f).llamada;
        expect(t, stringContainsInOrder(['Hotel India 1097', 'Bravo 407', 'del Helipuerto Santo Domingo al Helipuerto Cap Cana', '1500 pies', 'José Jiménez', 'más 4', '2 horas']));
        expect(h, contains('uno cero nueve siete'));
      }
    });

    test('OTHER INFORMATION sin formato fijo', () {
      final p = plan(hacia: 'Cap Cana');
      for (final o in const ['CAP JOSE JIMENEZ P/5 F/2 HELIPUERTO CAP CANA', 'F/2 P/5 CAPCANA PIC: GIMENES JOSE', 'CAPT/JOSÉ JIMENEZ, P/ 05, F/2H, HELIP. CAP CANA']) {
        expect(faltan(p, {CasillaVfr.otra: o}), isEmpty, reason: o);
      }
      expect(faltan(p, {CasillaVfr.otra: 'CAP JIMENEZ P/4 F/3 HELIPUERTO CASA DE CAMPO'}), [ParteVfr.capitan, ParteVfr.personas, ParteVfr.combustible, ParteVfr.helipuerto]);
      expect(faltan(p, {CasillaVfr.otra: ''}).length, 4);
      expect(revisarPlanVfr(p, {...bueno(p), CasillaVfr.otra: 'CAP JOSE JIMENEZ P/4 F/2 CAP CANA'}).motivos[ParteVfr.personas], contains('capitán'));
    });

    test('cada casilla mal se nota, y vacías todas faltan', () {
      final p = plan(desde: 'Casa de Campo', hacia: 'El Higüero');
      expect(faltan(p, {}), isEmpty);
      expect(faltan(p, {CasillaVfr.adep: 'casa de campo'}), isEmpty);
      expect(faltan(p, {CasillaVfr.adep: 'ZZZZ'}), [ParteVfr.adep]);
      expect(faltan(p, {CasillaVfr.adep: 'HELIPUERTO'}), [ParteVfr.adep]);
      expect(faltan(p, {CasillaVfr.ruta: 'DHG'}), [ParteVfr.ruta]);
      expect(faltan(p, {CasillaVfr.rfl: '1500', CasillaVfr.tas: 'N150', CasillaVfr.fr: 'I'}), [ParteVfr.fr, ParteVfr.tas, ParteVfr.rfl]);
      expect(revisarPlanVfr(p, {}).buenas, 0);
      expect(faltan(plan(hacia: 'Casa de Campo'), {CasillaVfr.ades: 'CASA'}), [ParteVfr.ades]);
    });
  });

  test('rondas: seis matrículas, helicóptero a los helipuertos, SSR 12xx, y el plan bueno pasa', () {
    for (var s = 0; s < 200; s++) {
      for (final con in [false, true]) {
        final l = nuevaRondaPlanesVfr(conTransito: con, azar: Random(s));
        expect(l.map((p) => p.id).toSet(), indicativosPlanesVfr.map((x) => x.$1).toSet());
        expect(l.map((p) => p.hacia.nombre).toSet().length, 6);
        expect(l.map((p) => p.ssr).toSet().length, 6);
        if (con) {
          expect(l[0].desdeOeste, isNot(l[1].desdeOeste));
          expect(l.take(2).every((p) => p.desde != lasAmericas), isTrue);
        }
        for (final p in [...l, ...planesDeEjemplo(azar: Random(s))]) {
          expect(p.ssr, matches(r'^12[0-7]{2}$'));
          expect(p.horas, inInclusiveRange(1, 4));
          expect(p.altitud, inInclusiveRange(800, 1500));
          expect(p.desde.lado, isNot(p.hacia.lado));
          if (p.desde.helipuerto || p.hacia.helipuerto) expect(p.tipo.helicoptero, isTrue);
          expect(revisarPlanVfr(p, bueno(p)).completa, isTrue, reason: p.otra);
        }
      }
    }
  });

  test('con tránsito: siempre dos de frente, y cuenta la información antes de cruzarse', () {
    for (var s = 1; s < 6; s++) {
      final e = EjercicioPlanesVfr(conTransito: true, azar: Random(s));
      final m = e.motor!;
      final llamaron = <String>[];
      e.alLlamar = (p) => llamaron.add(p.id);
      var dada = false;
      for (var t = 0; t < 2400; t++) {
        e.tick(1);
        final vivos = m.vfr.where((v) => v.fase != FaseVfr.despedida).toList();
        expect(vivos.length, 2, reason: 'semilla $s, segundo $t');
        expect(vivos[0].desdeOeste, isNot(vivos[1].desdeOeste));
        if (!dada && t > 90) {
          dada = true;
          final a = m.transitoVfr(e.planes[0].id)!, b = m.transitoVfr(e.planes[1].id)!;
          expect(e.avances[a.id]!.llamo && e.avances[b.id]!.llamo, isTrue);
          final frase = '${a.nombre}, tránsito ${b.tipo.hablado}, ${(b.pos.largo / nm).round()} millas al ${b.ladoEs} de la estación, manteniendo ${b.altitud.round()} pies, sentido opuesto';
          expect(m.ejecutar(frase), isTrue);
          expect(a.infoDada[b]!.completa, isTrue, reason: frase);
        }
        if (t == 200) {
          expect(llamaron, [e.planes[2].id], reason: 'no llama otro hasta crear ese');
          e.crear(e.planes[2]);
        }
      }
      expect(llamaron.length, 2);
      final de = {for (final x in e.encuentros.take(2)) x.avion: x.bien};
      expect(de, {e.planes[0].id: true, e.planes[1].id: false});
      expect(e.encuentros.length, greaterThanOrEqualTo(4));
    }
  });

  Future<void> abrir(WidgetTester t, Size tam, {Operaciones? ops, bool transito = false}) async {
    t.view.physicalSize = tam;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: PlanesVfrScreen(voz: VozTorre(activa: false), ops: ops ?? Operaciones(servidor: ''), semilla: 4)));
    if (transito) await t.tap(find.text('Con información de tránsito'));
    await t.pump();
    await t.ensureVisible(find.byKey(const Key('empezarPlanesVfr')));
    await t.tap(find.byKey(const Key('empezarPlanesVfr')));
    await t.pump();
  }

  Future<void> llenar(WidgetTester t, PlanVfr p, {Map<CasillaVfr, String> cambios = const {}}) async {
    for (final c in CasillaVfr.values) {
      await t.enterText(find.byKey(ValueKey('casilla_${c.name}')), (cambios[c] ?? p.valor(c)).toLowerCase());
    }
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump(const Duration(milliseconds: 100));
  }

  String ssr(WidgetTester t) => t.widget<Text>(find.byKey(const Key('ssrVfr'))).data!;

  for (final tam in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('solo tiras: F3, llenar los seis y ver el resultado (${tam.width.toInt()} px)', (t) async {
      await abrir(t, tam);
      final ronda = nuevaRondaPlanesVfr(azar: Random(4));
      for (final (i, p) in ronda.indexed) {
        expect(find.byKey(ValueKey('oir_${p.id}')), findsOneWidget);
        await t.sendKeyEvent(LogicalKeyboardKey.f3);
        await t.pump();
        expect(t.widget<TextField>(find.byKey(const ValueKey('casilla_callsign'))).controller!.text, isEmpty);
        if (i == 0) {
          await llenar(t, p, cambios: {CasillaVfr.rfl: '1500'});
          expect(ssr(t), isEmpty);
          expect(find.byKey(const Key('faltanVfr')), findsOneWidget);
        }
        await llenar(t, p);
        expect(ssr(t), p.ssr);
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await t.pump();
        expect(find.byKey(const Key('planningVfr')), findsNothing);
      }
      await t.tap(find.byKey(const Key('terminarPlanesVfr')));
      await t.pump();
      expect(find.text('5 de 6 planes bien al primer intento'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('abrir un plan lleno y borrarlo con CREATE; lo que se deja a medias no se pierde al cerrar', (t) async {
    await abrir(t, const Size(1280, 800));
    await t.tap(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('ejemplo_')).first);
    await t.pump();
    expect(t.widget<Text>(find.byKey(const ValueKey('texto_tas'))).data, 'N0150');
    expect(ssr(t), startsWith('12'));
    await t.tap(find.byKey(const Key('fplCreate')));
    await t.pump();
    for (final c in CasillaVfr.values) {
      expect(t.widget<TextField>(find.byKey(ValueKey('casilla_${c.name}'))).controller!.text, isEmpty);
    }
    expect(ssr(t), isEmpty);
    expect(find.text('FPL'), findsOneWidget);
    // Todos los campos de la Planning Window del simulador, aunque no se llenen.
    for (final c in const [
      'ORIG', 'CALLSIGN', 'SSR', 'FR', 'FT', 'NR', 'TYPE', 'WTC', 'COMMS/APP/NAV EQUIP', 'SURV EQUIP', //
      'ADEP', 'ETD', 'ATD', 'ADES', 'EET', 'ALTN', 'TAS', 'RFL', 'SID', 'DRW', 'GND-DEP', 'DSEQ',
      'STAR', 'ARW', 'GND-ARR', 'ASEQ', 'ETA', 'ROUTE', 'OTHER INFORMATION', 'SUPPLEMENTARY INFORMATION',
      'BPN', 'ETB', 'EFL', 'CFL', 'BPX', 'ETX', 'XFL', 'COORD/LAM', 'SECTORS', 'STATUS', 'U-FIR', 'D-FIR', 'COORD', 'OP TEXT', 'FMT',
    ]) {
      expect(find.descendant(of: find.byKey(const Key('planningVfr')), matching: find.text(c)), findsOneWidget, reason: c);
    }
    expect(find.descendant(of: find.byKey(const Key('planningVfr')), matching: find.text('EOBT')), findsNWidgets(2));
    await t.enterText(find.byKey(const ValueKey('casilla_rfl')), '015');
    await t.tap(find.byKey(const Key('cerrarPlanning')));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.f3);
    await t.pump();
    expect(t.widget<TextField>(find.byKey(const ValueKey('casilla_rfl'))).controller!.text, '015');
  });

  testWidgets('Haiku lee el capitán cuando el simulador no lo reconoce', (t) async {
    Map<String, dynamic>? pedido;
    final ops = Operaciones(
        servidor: 'https://x.test',
        cliente: MockClient((r) async {
          pedido = jsonDecode(r.body) as Map<String, dynamic>;
          return http.Response('{"partes":{"capitan":true,"personas":true}}', 200);
        }));
    await abrir(t, const Size(1280, 800), ops: ops);
    final p = nuevaRondaPlanesVfr(azar: Random(4)).first;
    await t.sendKeyEvent(LogicalKeyboardKey.f3);
    await t.pump();
    final resto = p.otra.substring(p.otra.indexOf('P/'));
    await llenar(t, p, cambios: {CasillaVfr.otra: 'CAP XXXXXX $resto'});
    await t.pump(const Duration(milliseconds: 100));
    expect(pedido!['escrito'], isTrue);
    expect((pedido!['partes'] as Map).keys, ['capitan']);
    expect(ssr(t), p.ssr);
  });

  for (final tam in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('con tránsito: mapa, radio y ventana (${tam.width.toInt()} px)', (t) async {
      await abrir(t, tam, transito: true);
      expect(find.byKey(const Key('qnhPlanes')), findsOneWidget);
      if (tam.width > 900) {
        expect(find.byKey(const Key('mapaVfr')), findsOneWidget);
        await t.enterText(find.byKey(const Key('escribirVfr')), 'Hotel India 9999 recibido');
        await t.testTextInput.receiveAction(TextInputAction.done);
        await t.pump(const Duration(milliseconds: 200));
        expect(find.textContaining('TORRE: '), findsOneWidget);
      }
      await t.sendKeyEvent(LogicalKeyboardKey.f3);
      await t.pump();
      // Escribiendo, la barra es un espacio; con Ctrl habla.
      await t.ensureVisible(find.byKey(const ValueKey('casilla_ruta')));
      await t.tap(find.byKey(const ValueKey('casilla_ruta')));
      await t.pump();
      final s = t.state(find.byType(PlanesVfrScreen)) as dynamic;
      expect(s.escribiendo, isTrue);
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
    });
  }
}
