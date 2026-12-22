import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/autorizaciones.dart';
import 'package:mdsd_simulator/juego/torre/operaciones.dart';
import 'package:mdsd_simulator/screens/juego/autorizaciones_screen.dart';
import 'package:mdsd_simulator/services/voz_torre.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('la ronda trae 3 en español y 3 en inglés, todos distintos', () {
    for (var s = 0; s < 50; s++) {
      final r = nuevaRonda(azar: Random(s));
      expect(r.length, 6);
      expect(r.where((a) => a.ingles).length, 3);
      expect(r.map((a) => a.id).toSet().length, 6);
      expect(r.map((a) => a.aerolinea).toSet().length, 6);
      for (final a in r) {
        expect(a.sid, endsWith('5L'));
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

  test('el ejemplo en español, dicho como lo pide wellington, sale completo', () {
    final r = revisarAutorizacion(ejemploEspanol,
        'COPA 242 AUTORIZADO A MIKE PAPA TANGO OSCAR RUTA PLAN DE VUELO, ASCIENDA VIA LA SALIDA IPSIX 5 LIMA A NIVEL DE VUELO TRES TRES CERO, CODIGO CUATRO CERO DOS UNO, FRECUENCIA DE SALIDA UNO DOS CUATRO DECIMAL TRES');
    expect(r.faltan, isEmpty, reason: '${r.motivos}');
  });

  test('el ejemplo en inglés sale completo, también como lo escribe el reconocedor', () {
    final r = revisarAutorizacion(ejemploIngles,
        'jetblue one one niner cleared to kilo mike india alfa as filed, climb via the SID nubix five lima to one five thousand feet, squawk 4031 departure frequency one one niner decimal three');
    expect(r.faltan, isEmpty, reason: '${r.motivos}');
    final w = revisarAutorizacion(ejemploIngles,
        'JetBlue 119, cleared to KMIA as filed. Climb via the SID NUBIX 5L to 15,000 feet, squawk 4031, departure frequency 119.3.');
    expect(w.faltan, isEmpty, reason: '${w.motivos}');
  });

  test('cifras en palabras compuestas y frase generada', () {
    final r = revisarAutorizacion(ejemploEspanol,
        'Copa doscientos cuarenta y dos autorizado a MPTO ruta plan de vuelo ascienda vía la salida ipsix cinco lima a nivel de vuelo trescientos treinta código cuatro mil veintiuno frecuencia de salida 124,3');
    expect(r.faltan, isEmpty, reason: '${r.motivos}');
    for (final a in nuevaRonda(azar: Random(9))) {
      final f = revisarAutorizacion(a, a.frase());
      expect(f.faltan, isEmpty, reason: '${a.id}: ${a.frase()} ${f.motivos}');
    }
  });

  test('errores: idioma, nivel, código, salida y frecuencia equivocados', () {
    final mal = revisarAutorizacion(ejemploEspanol,
        'Copa 242 cleared to mike papa tango oscar as filed climb via the SID IPSIX 5 lima to flight level 330 squawk 4021 departure frequency 124.3');
    expect(mal.partes[Parte.idioma], isFalse);

    final r = revisarAutorizacion(ejemploEspanol,
        'Copa 242 autorizado a mike papa tango oscar ruta plan de vuelo ascienda vía la salida baces 5 lima a nivel de vuelo 350 código 4012 frecuencia de salida 119.3');
    expect(r.faltan, containsAll([Parte.sid, Parte.nivel, Parte.codigo, Parte.frecuencia]));
    expect(r.partes[Parte.indicativo], isTrue);
    expect(r.partes[Parte.limite], isTrue);

    final sinRuta = revisarAutorizacion(ejemploIngles, 'JetBlue 119 cleared to kilo mike india alfa climb via the SID nubix 5 lima to one five thousand feet squawk 4031 departure frequency 119.3');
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
    final r = revisarAutorizacion(ejemploIngles, 'jet blue 119 cleared to kilo mike india alfa as filed climb via the sid noo bicks five lima to fifteen thousand feet squawk 4031 departure frequency 119.3');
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
    expect(find.textContaining('COPA 242, AUTORIZADO A MIKE PAPA TANGO OSCAR'), findsOneWidget);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.textContaining('CLEARED TO KILO MIKE INDIA ALFA AS FILED'), findsOneWidget);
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
}
