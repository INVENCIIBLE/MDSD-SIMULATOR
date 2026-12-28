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

LugarVfr lugar(String n) => n == 'Las Américas' ? lasAmericas : destinosVfr.firstWhere((l) => l.nombre == n);

PlanVfr plan({String desde = 'Las Américas', String hacia = 'La Romana', int forma = 0, int altitud = 1500, int pasajeros = 4}) => PlanVfr(
      id: 'HI1097',
      nombre: 'Hotel India 1097',
      habladoId: 'Hotel India uno cero nueve siete',
      tipo: tipoVfrPorCodigo('B407')!,
      desde: lugar(desde),
      hacia: lugar(hacia),
      altitud: altitud,
      pasajeros: pasajeros,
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
      expect([for (final c in CasillaVfr.values) p.valor(c)], ['HI1097', 'V', 'G', 'B407', 'L', 'MDSD', 'MDLR', 'N0150', '015', 'CDO LRN', 'CAP JOSE JIMENEZ P/5 F/2']);
      expect(plan(hacia: 'El Higüero').ruta, 'CDO DHG');
      expect(plan(hacia: 'Punta Cana').ruta, 'CDO LRN PNA');
      expect((plan(hacia: 'Santiago').ades, plan(hacia: 'Santiago').ruta), ('MDST', 'CDO SGO'));
      expect(plan(altitud: 800).rfl, '008');
    });

    test('la llamada trae todo', () {
      for (var f = 0; f < 3; f++) {
        final (t, h) = plan(hacia: 'Santiago', forma: f).llamada;
        expect(t, stringContainsInOrder(['Hotel India 1097', 'Bravo 407', 'de Las Américas a Santiago', '1500 pies', 'José Jiménez', 'más 4', '2 horas']));
        expect(h, contains('uno cero nueve siete'));
      }
    });

    test('si solo nombra al capitán, va solo: P/1', () {
      for (var f = 0; f < 3; f++) {
        final p = plan(pasajeros: 0, forma: f);
        expect(p.llamada.$1, isNot(contains('más')));
        expect(p.llamada.$1, contains('capitán José Jiménez, '));
        expect(plan(pasajeros: 3, forma: f).llamada.$2, contains('capitán José Jiménez, más tres personas, '));
        expect(plan(pasajeros: 1, forma: f).llamada.$2, contains('más una persona, '));
      }
      final p = plan(pasajeros: 0);
      expect(p.otra, 'CAP JOSE JIMENEZ P/1 F/2');
      expect(faltan(p, {}), isEmpty);
      expect(faltan(p, {CasillaVfr.otra: 'CAP JOSE JIMENEZ P/2 F/2'}), [ParteVfr.personas]);
      expect(respuestaRepita(p, {DatoVfr.personas}).$1, 'Solo el capitán.');
      expect(revisarPlanVfr(plan(), {CasillaVfr.otra: 'CAP JOSE JIMENEZ P/1 F/2'}).motivos[ParteVfr.personas], contains('más 4 personas'));
      final rondas = [for (var s = 0; s < 50; s++) ...nuevaRondaPlanesVfr(azar: Random(s))];
      expect(rondas.where((p) => p.pasajeros == 0).length, inInclusiveRange(40, 110));
    });

    test('OTHER INFORMATION sin formato fijo', () {
      final p = plan();
      for (final o in const ['CAP JOSE JIMENEZ P/5 F/2', 'F/2 P/5 PIC: GIMENES JOSE', 'CAPT/JOSÉ JIMENEZ, P/ 05, F/2H']) {
        expect(faltan(p, {CasillaVfr.otra: o}), isEmpty, reason: o);
      }
      expect(faltan(p, {CasillaVfr.otra: 'CAP JIMENEZ P/4 F/3'}), [ParteVfr.capitan, ParteVfr.personas, ParteVfr.combustible]);
      expect(faltan(p, {CasillaVfr.otra: ''}).length, 3);
      expect(revisarPlanVfr(p, {...bueno(p), CasillaVfr.otra: 'CAP JOSE JIMENEZ P/4 F/2'}).motivos[ParteVfr.personas], contains('capitán'));
    });

    test('cada casilla mal se nota, y vacías todas faltan', () {
      final p = plan(hacia: 'El Higüero');
      expect(faltan(p, {}), isEmpty);
      expect(faltan(p, {CasillaVfr.adep: 'ZZZZ'}), [ParteVfr.adep]);
      expect(faltan(p, {CasillaVfr.ruta: 'DHG'}), [ParteVfr.ruta]);
      expect(faltan(p, {CasillaVfr.rfl: '1500', CasillaVfr.tas: 'N150', CasillaVfr.fr: 'I'}), [ParteVfr.fr, ParteVfr.tas, ParteVfr.rfl]);
      expect(revisarPlanVfr(p, {}).buenas, 0);
      expect(faltan(plan(hacia: 'Santiago'), {CasillaVfr.ades: 'SGO'}), [ParteVfr.ades]);
    });
  });

  test('«repita»: el piloto dice solo la parte que se le pide', () {
    final p = plan(hacia: 'Santiago');
    for (final (frase, dicho) in const [
      ('Repita destino', 'Destino Santiago.'),
      ('Hotel India 1097, repita altitud', '1500 pies.'),
      ('repita el tipo de aeronave', 'Bravo 407.'),
      ('repítame el distintivo de llamada', 'Hotel India 1097.'),
      ('repita personas a bordo de la aeronave', 'El capitán más 4 personas.'),
      ('repita combustible', '2 horas de combustible.'),
      ('repita el nombre del capitán', 'Capitán José Jiménez.'),
      ('repita destino y altitud', 'Destino Santiago, 1500 pies.'),
    ]) {
      expect(pideRepetir(frase), isTrue, reason: frase);
      expect(respuestaRepita(p, datosPedidos(frase)).$1, dicho, reason: frase);
    }
    expect(respuestaRepita(p, datosPedidos('repita distintivo')).$2, 'Hotel India uno cero nueve siete.');
    expect(respuestaRepita(p, datosPedidos('Hotel India 1097, repita')), p.llamada);
    expect(respuestaRepita(p, datosPedidos('repita el plan de vuelo')), p.llamada);
    expect(datosPedidos('repita el testigo'), isEmpty);
    expect(pideRepetir('confirme destino'), isFalse);
    expect(pideRepetir('confirme destino', otras: true), isTrue);
  });

  test('«repita» con el mapa: va al del plan, salvo que se nombre a uno del mapa', () {
    for (var s = 1; s < 30; s++) {
      final e = EjercicioPlanesVfr(modo: ModoPlanes.transito, azar: Random(s));
      expect(e.aQuienRepetir('repita destino'), isNull, reason: 'no ha llamado nadie');
      e.llamarSiguiente();
      final p = e.planes.first;
      expect(e.aQuienRepetir('repita destino'), p);
      expect(e.aQuienRepetir('${p.nombre}, repita destino'), p, reason: p.id);
      expect(e.aQuienRepetir('${p.habladoId}, confirme altitud'), p, reason: p.id);
      expect(e.aQuienRepetir('${e.transitos[0].nombre}, repita altitud'), isNull);
      expect(e.aQuienRepetir('${e.transitos[0].nombre}, notifique 3 millas'), isNull);
    }
  });

  test('modo libre: vale cualquier dato, pero tienen que estar todos', () {
    const mio = {
      CasillaVfr.callsign: 'HI22', CasillaVfr.fr: 'V', CasillaVfr.ft: 'G', CasillaVfr.type: 'BE20', CasillaVfr.wtc: 'L', CasillaVfr.adep: 'MDBH', //
      CasillaVfr.ades: 'TJSJ', CasillaVfr.tas: 'N0210', CasillaVfr.rfl: '095', CasillaVfr.ruta: 'DCT', CasillaVfr.otra: 'CAP ANA PEÑA P/3 F/5',
    };
    expect(revisarPlanLibre(mio).completa, isTrue);
    for (final c in CasillaVfr.values) {
      final f = revisarPlanLibre({...mio, c: ''}).faltan;
      expect(f.map((k) => k.casilla).toSet(), {c}, reason: c.name);
    }
    expect(revisarPlanLibre({...mio, CasillaVfr.otra: 'CAP ANA P/3 F/5'}).faltan, [ParteVfr.capitan]);
    expect(revisarPlanLibre({...mio, CasillaVfr.otra: 'ANA PEÑA F/5'}).faltan, [ParteVfr.personas]);
    expect(revisarPlanLibre({...mio, CasillaVfr.rfl: '95'}).faltan, [ParteVfr.rfl]);
    expect(revisarPlanLibre(mio, usados: {'HI22'}).motivos[ParteVfr.callsign], contains('ya hay'));
    expect([for (final x in const [1, 45, 65]) tiempoDicho(Duration(seconds: x))], ['1 segundo', '45 segundos', '1 min 5 s']);
  });

  test('rondas: seis matrículas, todos de Las Américas a los cuatro destinos, SSR 12xx, y el plan bueno pasa', () {
    for (var s = 0; s < 200; s++) {
      final l = nuevaRondaPlanesVfr(azar: Random(s));
      expect(l.map((p) => p.id).toSet(), indicativosPlanesVfr.map((x) => x.$1).toSet());
      expect(l.map((p) => p.adep).toSet(), {'MDSD'});
      expect(l.map((p) => p.ades).toSet(), {'MDJB', 'MDST', 'MDLR', 'MDPC'});
      expect(l.map((p) => p.ssr).toSet().length, 6);
      for (final p in l) {
        expect(p.ssr, matches(r'^12[0-7]{2}$'));
        expect(p.horas, inInclusiveRange(1, 4));
        expect(p.altitud, inInclusiveRange(800, 1500));
        expect(revisarPlanVfr(p, bueno(p)).completa, isTrue, reason: p.otra);
      }
      final mapa = transitosDelMapa(azar: Random(s));
      expect([for (final p in mapa) p.desdeOeste], [true, false, true, false]);
      expect(mapa.every((p) => p.desde.lado == -p.hacia.lado && !l.any((x) => x.id == p.id)), isTrue);
    }
  });

  test('con tránsito: siempre dos de frente, y cuenta la información antes de cruzarse', () {
    for (var s = 1; s < 6; s++) {
      final e = EjercicioPlanesVfr(modo: ModoPlanes.transito, azar: Random(s));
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
          final a = m.transitoVfr(e.transitos[0].id)!, b = m.transitoVfr(e.transitos[1].id)!;
          final frase = '${a.nombre}, tránsito ${b.tipo.hablado}, ${(b.pos.largo / nm).round()} millas al ${b.ladoEs} de la estación, manteniendo ${b.altitud.round()} pies, sentido opuesto';
          expect(m.ejecutar(frase), isTrue);
          expect(a.infoDada[b]!.completa, isTrue, reason: frase);
        }
        if (t == 200) {
          expect(llamaron, [e.planes[0].id], reason: 'no llama otro hasta crear ese');
          e.crear(e.planes[0]);
        }
      }
      expect(llamaron.length, 2);
      final de = {for (final x in e.encuentros.take(2)) x.avion: x.bien};
      expect(de, {e.transitos[0].id: true, e.transitos[1].id: false});
      expect(e.encuentros.length, greaterThanOrEqualTo(4));
    }
  });

  Future<void> abrir(WidgetTester t, Size tam, {Operaciones? ops, bool transito = false, bool libre = false}) async {
    t.view.physicalSize = tam;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: PlanesVfrScreen(voz: VozTorre(activa: false), ops: ops ?? Operaciones(servidor: ''), semilla: 4)));
    if (libre) await t.tap(find.text('Libre'));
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
        expect(find.text('Planes de vuelo creados (${i + 1})'), findsOneWidget);
        expect(find.byKey(ValueKey('creado_${p.id}')), findsOneWidget);
      }
      expect(find.textContaining('Non Active'), findsNothing);
      await t.tap(find.byKey(const Key('terminarPlanesVfr')));
      await t.pump();
      expect(find.text('5 de 6 planes bien al primer intento'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('abrir un plan ya creado y borrarlo con CREATE; lo que se deja a medias no se pierde al cerrar', (t) async {
    await abrir(t, const Size(1280, 800));
    expect(find.text('Planes de vuelo creados (0)'), findsOneWidget);
    final p = nuevaRondaPlanesVfr(azar: Random(4)).first;
    await t.sendKeyEvent(LogicalKeyboardKey.f3);
    await t.pump();
    await llenar(t, p, cambios: {CasillaVfr.otra: '${p.otra} hola'});
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    await t.tap(find.byKey(ValueKey('creado_${p.id}')));
    await t.pump();
    expect(t.widget<Text>(find.byKey(const ValueKey('texto_tas'))).data, 'N0150');
    expect(t.widget<Text>(find.byKey(const ValueKey('texto_otra'))).data, endsWith('HOLA'), reason: 'tal como lo escribió');
    expect(ssr(t), p.ssr);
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

  testWidgets('solo tiras: pedir que repita una parte, también mientras se llena el plan', (t) async {
    await abrir(t, const Size(1280, 800));
    final p = nuevaRondaPlanesVfr(azar: Random(4)).first;
    final s = t.state(find.byType(PlanesVfrScreen)) as dynamic;
    await t.sendKeyEvent(LogicalKeyboardKey.f3);
    await t.pump();
    await t.enterText(find.byKey(const ValueKey('casilla_rfl')), '01');
    await t.enterText(find.byKey(const Key('escribirVfr')), 'repita altitud');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    expect((s.registro as List<Transmision>).last.texto, '${p.altitud} pies.');
    expect(find.textContaining('repite: altitud'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const ValueKey('casilla_rfl'))).controller!.text, '01');
    await t.enterText(find.byKey(const Key('escribirVfr')), 'repita el testigo');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    expect(find.textContaining('Diga qué parte'), findsOneWidget);
    expect((s.registro as List<Transmision>).length, 2);
  });

  for (final tam in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('modo libre: nadie llama, se imprime con todo puesto y dice el tiempo (${tam.width.toInt()} px)', (t) async {
      await abrir(t, tam, libre: true);
      final s = t.state(find.byType(PlanesVfrScreen)) as dynamic;
      expect(find.byKey(const Key('llamadasVfr')), findsNothing);
      for (final (i, p) in [plan(), plan(hacia: 'Santiago')].indexed) {
        await t.sendKeyEvent(LogicalKeyboardKey.f3);
        await t.pump();
        if (i == 0) {
          await llenar(t, p, cambios: {CasillaVfr.otra: 'cap jose jimenez f/2'});
          expect(find.textContaining('falta P/', findRichText: true), findsOneWidget);
          await llenar(t, p);
        } else {
          await llenar(t, p); // el mismo distintivo
          expect(ssr(t), isEmpty);
          await llenar(t, p, cambios: {CasillaVfr.callsign: 'HI22'});
        }
        expect(ssr(t), startsWith('12'));
        expect(find.textContaining('Plan creado en '), findsOneWidget);
        expect((s.creados as List<PlanCreado>).length, i + 1);
      }
      expect(s.registro, isEmpty);
      await t.tap(find.byKey(const Key('terminarPlanesVfr')));
      await t.pump();
      expect(find.text('Planes creados: 2'), findsOneWidget);
      expect(find.byKey(const Key('tiempoMedio')), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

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
