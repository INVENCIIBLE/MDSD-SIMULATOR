import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/autorizaciones.dart';
import 'package:mdsd_simulator/juego/torre/destinos_sid.dart';
import 'package:mdsd_simulator/juego/torre/operaciones.dart';
import 'package:mdsd_simulator/screens/juego/autorizaciones_screen.dart';
import 'package:mdsd_simulator/services/voz_torre.dart';
import 'package:shared_preferences/shared_preferences.dart';

const ejemploEspanol = ejemploControl;
final ejemploIngles = ejemplo(aproximacion: true, ingles: true);

void main() {
  test('la ronda trae 3 en español y 3 en inglés, todos distintos', () {
    for (var s = 0; s < 50; s++) {
      final r = nuevaRonda(azar: Random(s));
      expect(r.length, 6);
      expect(r.where((a) => a.ingles).length, 3);
      expect(r.map((a) => a.id).toSet().length, 6);
      expect(r.map((a) => a.aerolinea).toSet().length, 6);
      expect(r.map((a) => a.sid).toSet().length, 6, reason: 'una SID distinta por tirilla');
      expect(r.where((a) => a.enPies).length, 3);
      for (final a in r) {
        expect(destinosSid[a.sid]!.contains(a.transicion) || a.transicion == 'PALAS', isTrue, reason: '${a.sid} ${a.transicion}');
        expect(a.tirilla!.ruta, startsWith('${a.sid} '));
        expect(a.tirilla!.ruta, contains(' ${a.transicion} '));
        expect(RegExp(r'^[0-7]{4}$').hasMatch(a.codigo), isTrue);
      }
    }
  });

  test('la autorización bien dicha siempre sale completa, con cualquier vuelo', () {
    // El «15» de United 156 no es el de «one five thousand feet».
    const ual156 = Autorizacion(
        aerolinea: 'UAL', numero: '156', tipo: 'B738', destino: 'KEWR', sid: 'NUBIX5L', nivel: '150', codigo: '1150', frecuencia: '119.3');
    expect(revisarAutorizacion(ual156, ual156.frase()).faltan, isEmpty);
    expect(revisarAutorizacion(ual156, ual156.frase().replaceAll('one five thousand feet', 'one four thousand feet')).faltan, [Parte.nivel]);
    for (var s = 0; s < 1500; s++) {
      for (final a in nuevaRonda(azar: Random(s))) {
        final r = revisarAutorizacion(a, a.frase());
        expect(r.faltan, isEmpty, reason: '${a.frase()} ${r.motivos}');
      }
    }
  });

  test('no repite los indicativos de la ronda anterior', () {
    final a = nuevaRonda(azar: Random(1));
    final b = nuevaRonda(azar: Random(1), evitar: a.map((x) => x.id).toSet());
    expect(b.map((x) => x.id).toSet().intersection(a.map((x) => x.id).toSet()), isEmpty);
  });

  test('un indicativo que vuelve sale por otra SID', () {
    var antes = <String, String>{};
    var repetidos = 0;
    for (var s = 0; s < 300; s++) {
      final ronda = nuevaRonda(azar: Random(s), salidasAntes: antes);
      for (final a in ronda) {
        if (antes.containsKey(a.id)) repetidos++;
        expect(a.sid, isNot(antes[a.id]));
        antes[a.id] = a.sid;
      }
    }
    expect(repetidos, greaterThan(100));
  });

  test('las dos frases de wellington, con Control y con Aproximación', () {
    String f(bool ap, bool en) => ejemplo(aproximacion: ap, ingles: en).frase();
    expect(f(false, false), 'Copa 464, autorizado a Mike Papa Tango Oscar vía SERTI 5 Lima transición PALAS, ruta plan de vuelo, '
        'ascienda vía la salida a nivel de vuelo tres ocho cero, código cuatro cero dos cinco, frecuencia de salida uno dos cuatro decimal tres.');
    expect(f(true, false), endsWith('ascienda vía la salida a uno cinco mil pies, código cuatro cero dos cinco, frecuencia de salida uno uno nueve decimal tres.'));
    expect(f(false, true), 'Copa four six four, cleared to Mike Papa Tango Oscar via SERTI 5 Lima, transition PALAS, flight plan route, '
        'climb via the SID to flight level three eight zero, squawk four zero two five, departure frequency one two four decimal three.');
    expect(f(true, true), contains('climb via the SID to one five thousand feet'));
  });

  test('como lo escribió de verdad un reconocedor al dictarlo wellington', () {
    for (final (ap, en, dicho) in [
      (false, false, 'Copa 464 autorizado a My Papa Tango Oscar vía Certi 5 Lima Transición Palas ruta plan de vuelo Hacienda vía la salida a nivel de vuelo 380 código 4025 frecuencia de salida 124 decimal 3'),
      (true, false, 'Copa 464 autorizado a My Papa Tango Oscar vía Certi 5 Lima Transición Palas ruta plan de vuelo Hacienda vía la salida a 15.000 pies código 4025 frecuencia de salida 119 decimal 3'),
      (true, true, 'Copa 464, clear to Mike Papa Tango Oscar, vía Certi 5 Lima, Transition Palace, Flight Plan Route, Client via the SID to 15,000 feet, Squad 4025, Departing Frequency 119er decimal 3'),
      (false, true, 'Copa 464, clear to Mike Papa Tango Oscar, vía Certi 5 Lima, Transition Palace, Flight Plan Route, Client via the SID, to Flight Level 380, Squad 4025, Departing Frequency 124 decimal 3'),
    ]) {
      final r = revisarAutorizacion(ejemplo(aproximacion: ap, ingles: en), dicho);
      expect(r.faltan, isEmpty, reason: '$dicho ${r.motivos}');
    }
  });

  test('transición, ascenso y ruta se revisan aparte', () {
    final f = ejemploControl.frase();
    expect(revisarAutorizacion(ejemploControl, f.replaceAll(' transición PALAS', '')).faltan, [Parte.transicion]);
    expect(revisarAutorizacion(ejemploControl, f.replaceAll('PALAS', 'BEROX')).faltan, [Parte.transicion]);
    expect(revisarAutorizacion(ejemploControl, f.replaceAll('ascienda vía la salida a ', '')).faltan, [Parte.ascenso]);
    expect(revisarAutorizacion(ejemploControl, f.replaceAll('SERTI', 'BACES')).faltan, [Parte.sid]);
    final en = ejemplo(aproximacion: false, ingles: true);
    expect(revisarAutorizacion(en, en.frase().replaceAll('flight plan route', 'as filed')).faltan, [Parte.ruta]);
    // Un punto nunca pasa por otro.
    final puntos = {for (final x in rutasSalida) x.fijo};
    for (final x in puntos) {
      expect(revisarAutorizacion(ejemploControl, f.replaceAll('PALAS', x)).partes[Parte.transicion], x == 'PALAS', reason: x);
    }
  });

  test('el ejemplo en español, dicho como lo pide wellington, sale completo', () {
    final r = revisarAutorizacion(ejemploEspanol,
        'COPA 464 AUTORIZADO A MIKE PAPA TANGO OSCAR VIA SERTI 5 LIMA TRANSICION PALAS RUTA PLAN DE VUELO, ASCIENDA VIA LA SALIDA A NIVEL DE VUELO TRES OCHO CERO, CODIGO CUATRO CERO DOS CINCO, FRECUENCIA DE SALIDA UNO DOS CUATRO DECIMAL TRES');
    expect(r.faltan, isEmpty, reason: '${r.motivos}');
  });

  test('el ejemplo en inglés sale completo, también como lo escribe el reconocedor', () {
    final r = revisarAutorizacion(ejemploIngles,
        'copa four six four cleared to mike papa tango oscar via serti five lima transition palas flight plan route, climb via the SID to one five thousand feet, squawk 4025 departure frequency one one niner decimal three');
    expect(r.faltan, isEmpty, reason: '${r.motivos}');
    final w = revisarAutorizacion(ejemploIngles,
        'Copa 464, cleared to MPTO via SERTI 5L, transition PALAS, flight plan route. Climb via the SID to 15,000 feet, squawk 4025, departure frequency 119.3.');
    expect(w.faltan, isEmpty, reason: '${w.motivos}');
  });

  test('cifras en palabras compuestas y frase generada', () {
    final r = revisarAutorizacion(ejemploEspanol,
        'Copa cuatrocientos sesenta y cuatro autorizado a MPTO vía serti cinco lima transición palas ruta plan de vuelo ascienda vía la salida a nivel de vuelo trescientos ochenta código cuatro mil veinticinco frecuencia de salida 124,3');
    expect(r.faltan, isEmpty, reason: '${r.motivos}');
    for (final a in nuevaRonda(azar: Random(9))) {
      final f = revisarAutorizacion(a, a.frase());
      expect(f.faltan, isEmpty, reason: '${a.id}: ${a.frase()} ${f.motivos}');
    }
  });

  test('errores: idioma, nivel, código, salida y frecuencia equivocados', () {
    final mal = revisarAutorizacion(ejemploEspanol,
        'Copa 464 cleared to mike papa tango oscar via SERTI 5 lima transition PALAS flight plan route climb via the SID to flight level 380 squawk 4025 departure frequency 124.3');
    expect(mal.partes[Parte.idioma], isFalse);

    final r = revisarAutorizacion(ejemploEspanol,
        'Copa 464 autorizado a mike papa tango oscar vía baces 5 lima transición palas ruta plan de vuelo ascienda vía la salida a nivel de vuelo 350 código 4012 frecuencia de salida 119.3');
    expect(r.faltan, containsAll([Parte.sid, Parte.nivel, Parte.codigo, Parte.frecuencia]));
    expect(r.partes[Parte.indicativo], isTrue);
    expect(r.partes[Parte.limite], isTrue);

    final sinRuta = revisarAutorizacion(ejemploIngles, 'Copa 464 cleared to mike papa tango oscar via serti 5 lima transition palas climb via the SID to one five thousand feet squawk 4025 departure frequency 119.3');
    expect(sinRuta.faltan, [Parte.ruta]);
  });

  test('con la 119.3 siempre 15000 pies, dicho uno cinco mil pies / one five thousand feet', () {
    for (var s = 0; s < 40; s++) {
      for (final a in nuevaRonda(azar: Random(s))) {
        expect(a.enPies, a.frecuencia == '119.3', reason: a.id);
        if (a.enPies) {
          expect(a.frase(), contains(a.ingles ? 'to one five thousand feet' : 'a uno cinco mil pies'));
          expect(a.frase(), isNot(contains(a.ingles ? 'flight level' : 'nivel de vuelo')));
        }
      }
    }
    const es = Autorizacion(aerolinea: 'AVA', numero: '909', tipo: 'A320', destino: 'SKRG', sid: 'SERTI5L', nivel: '150', codigo: '7122', frecuencia: '119.3');
    for (final dicho in [
      'Avianca 909 autorizado a sierra kilo romeo golf ruta plan de vuelo ascienda vía la salida serti 5 lima a uno cinco mil pies código 7122 frecuencia de salida 119.3',
      'Avianca 909 autorizado a sierra kilo romeo golf ruta plan de vuelo ascienda vía la salida serti 5 lima a quince mil pies código 7122 frecuencia de salida 119.3',
      'Avianca 909 autorizado a SKRG ruta plan de vuelo ascienda vía la salida serti 5 lima a 15000 pies código 7122 frecuencia de salida 119.3',
    ]) {
      expect(revisarAutorizacion(es, dicho).faltan, isEmpty, reason: dicho);
    }
    // Decir un nivel de vuelo con la 119.3 queda mal.
    final mal = revisarAutorizacion(es,
        'Avianca 909 autorizado a sierra kilo romeo golf ruta plan de vuelo ascienda vía la salida serti 5 lima a nivel de vuelo 350 código 7122 frecuencia de salida 119.3');
    expect(mal.faltan, [Parte.nivel]);
  });

  test('Haiku solo suma partes, nunca cambia el idioma', () {
    final r = revisarAutorizacion(ejemploIngles, 'copa 464 cleared to mike papa tango oscar via sweaty tea five lima transition palas flight plan route climb via the sid to fifteen thousand feet squawk 4025 departure frequency 119.3');
    final h = r.conHaiku({'sid': true, 'idioma': true, 'nivel': false});
    expect(h.partes[Parte.sid], isTrue);
    expect(h.partes[Parte.nivel], r.partes[Parte.nivel]);
  });

  testWidgets('pantalla: ejemplo movible ES/EN, seis tránsitos y resumen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: AutorizacionesScreen(voz: VozTorre(activa: false), ops: Operaciones(servidor: ''))));
    await tester.pumpAndSettle();

    // El cuadro de ejemplo está antes de empezar y cambia de idioma.
    expect(find.textContaining('COPA 464, AUTORIZADO A MIKE PAPA TANGO OSCAR VÍA SERTI 5 LIMA TRANSICIÓN PALAS'), findsOneWidget);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.textContaining('TRANSITION PALAS, FLIGHT PLAN ROUTE'), findsOneWidget);
    await tester.tap(find.text('Aproximación 119.3'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ONE FIVE THOUSAND FEET'), findsOneWidget);
    // Se mueve arrastrando la barra de título.
    final antes = tester.getTopLeft(find.byKey(const Key('cuadroEjemplo')));
    await tester.drag(find.text('Ejemplo de autorización'), const Offset(-200, 150));
    await tester.pumpAndSettle();
    expect((tester.getTopLeft(find.byKey(const Key('cuadroEjemplo'))) - (antes + const Offset(-200, 150))).distance, lessThan(1));
    // Se esconde y se vuelve a abrir.
    await tester.tap(find.byTooltip('Esconder (se vuelve a abrir arriba)'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cuadroEjemplo')), findsNothing);
    await tester.tap(find.text('Ver ejemplo'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cuadroEjemplo')), findsOneWidget);

    // Durante el ejercicio queda arriba a la derecha, fuera del camino.
    await tester.drag(find.text('Ejemplo de autorización'), const Offset(900, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('empezarAutorizaciones')));
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(AutorizacionesScreen)) as dynamic;
    final ronda = (state.ronda as List).cast<Autorizacion>();
    expect(ronda.length, 6);
    for (var i = 0; i < 6; i++) {
      final a = ronda[i];
      expect(tester.widget<Text>(find.byKey(const Key('indicativoTransito'))).data, a.id, reason: 'tránsito $i');
      // La primera se dice bien; la segunda en el otro idioma.
      final dicho = i == 1 ? a.frase(enIngles: !a.ingles) : a.frase();
      await tester.enterText(find.byKey(const Key('escribirAutorizacion')), dicho);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      final res = tester.widget<Text>(find.byKey(const Key('resultadoAutorizacion'))).data!;
      expect(res, i == 1 ? startsWith('Le faltó algo') : 'Autorización completa', reason: dicho);
      await tester.ensureVisible(find.byKey(const Key('siguienteAutorizacion')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('siguienteAutorizacion')));
      await tester.pumpAndSettle();
    }
    expect(find.text('5 de 6 autorizaciones completas al primer intento'), findsOneWidget);
  });

  testWidgets('celular (375 px): al empezar el ejemplo se esconde y se ve la tirilla', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: AutorizacionesScreen(voz: VozTorre(activa: false), ops: Operaciones(servidor: ''))));
    await tester.pumpAndSettle();
    tester.widget<FilledButton>(find.byKey(const Key('empezarAutorizaciones'))).onPressed!();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cuadroEjemplo')), findsNothing);
    expect(find.byKey(const Key('tirillaPapel')), findsOneWidget);
    // Partida en dos renglones, cada uno dentro de la pantalla.
    expect(tester.getRect(find.byKey(const Key('tirillaPapel2'))).right, lessThanOrEqualTo(375));
    expect(tester.takeException(), isNull);
  });
}
