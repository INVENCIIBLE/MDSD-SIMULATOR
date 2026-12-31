import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/fraseologia_twr.dart';
import 'package:mdsd_simulator/juego/torre/operaciones.dart';
import 'package:mdsd_simulator/screens/juego/fraseologia_twr_screen.dart';
import 'package:mdsd_simulator/services/voz_torre.dart';

PreguntaTwr de(String id, [int semilla = 1]) => bancoTwr(Random(semilla)).singleWhere((q) => q.id == id);

bool vale(PreguntaTwr q, String frase) => revisarTwr(q, frase).completa;

void main() {
  test('la frase del documento siempre vale, escrita y como la lee la voz', () {
    for (var s = 0; s < 30; s++) {
      final banco = bancoTwr(Random(s));
      expect(banco.map((q) => q.id).toSet().length, banco.length);
      for (final q in banco) {
        for (final f in [q.modelo, habladoTwr(q.modelo), q.modelo.toLowerCase().replaceAll(',', '')]) {
          final r = revisarTwr(q, f);
          expect(r.completa, isTrue, reason: '${q.id}: $f ${r.partes}');
        }
        expect(vale(q, 'hola'), isFalse);
        expect(vale(q, q.indicativo), isFalse, reason: q.id);
      }
    }
  });

  test('elegir: cuatro distintas y una sola correcta', () {
    for (var s = 0; s < 30; s++) {
      for (final q in bancoTwr(Random(s))) {
        final o = q.opciones(Random(s));
        expect(o.toSet().length, 4, reason: '${q.id}: $o');
        expect(o, contains(q.modelo));
        for (final m in q.malas) {
          expect(m, startsWith(q.indicativo));
          // Lo que se falla al elegir tampoco vale al decirlo. «Correcto» y
          // después otra instrucción lo revisa solo la lista.
          if (q.fase != FaseTwr.colacion) expect(vale(q, m), isFalse, reason: '${q.id}: $m');
        }
      }
    }
  });

  test('la frase de una situación no vale en otra', () {
    // Pares que sí se parecen: la misma orden, o una dentro de otra.
    const parecidas = {'despegue', 'aterrizaje', 'mantenga_posicion', 'fuera_pista', 'corta', 'larga', 'viento'};
    for (var s = 0; s < 4; s++) {
      final banco = bancoTwr(Random(s)).where((q) => q.fase != FaseTwr.colacion).toList();
      for (final q in banco) {
        for (final otra in banco) {
          if (q.id == otra.id || parecidas.contains(q.id)) continue;
          final dicho = '${q.indicativo}, ${otra.modelo.substring(otra.indicativo.length)}';
          expect(vale(q, dicho), isFalse, reason: '${q.id} acepta «$dicho»');
        }
      }
    }
  });

  test('distintivo: basta el número, pero no otra aerolínea ni otro número', () {
    final q = de('mantenga_posicion');
    final n = q.indicativo.split(' ').last;
    expect(vale(q, '$n mantenga posición'), isTrue);
    expect(vale(q, 'tropa $n mantenga posición'), isTrue);
    expect(vale(q, 'Delta $n mantenga posición'), isFalse);
    expect(vale(q, 'mantenga posición'), isFalse);
    expect(vale(q, '${q.indicativo}9 mantenga posición'), isFalse);
  });

  test('pista equivocada, orden de más y negación', () {
    final q = de('despegue');
    final p = q.modelo.contains('pista 18') ? '18' : '36', otra = p == '18' ? '36' : '18';
    expect(vale(q, '${q.indicativo} pista $otra autorizado a despegar'), isFalse);
    expect(vale(q, '${q.indicativo} autorizado a despegar'), isFalse);
    expect(vale(q, '${q.indicativo} pista $p no autorizado a despegar'), isFalse);
    final f = de('fuera_pista');
    final pf = f.modelo.contains('pista 18') ? '18' : '36';
    expect(vale(f, '${f.modelo} cruce pista $pf'), isFalse);
    // La pista ocupada: autorizar a aterrizar no toca.
    final c = de('continue');
    expect(vale(c, '${c.modelo} autorizado a aterrizar'), isFalse);
  });

  test('números: escritos, dichos y pegados', () {
    final q = de('contacte_app');
    for (final n in ['119.3', '119 3', 'uno uno nueve decimal tres', 'ciento diecinueve punto tres']) {
      expect(vale(q, '${q.indicativo} contacte aproximación $n'), isTrue, reason: n);
    }
    for (final n in ['119.35', '118.3', '19.3']) {
      expect(vale(q, '${q.indicativo} contacte aproximación $n'), isFalse, reason: n);
    }
    final c = de('cruce_expedito');
    expect(vale(c, c.modelo.replaceAll('4 millas', '14 millas')), isFalse);
    expect(vale(c, c.modelo.replaceAll('4 millas', 'cuatro millas').replaceAll(',', '')), isTrue);
  });

  test('la condicional va en orden y repite la condición', () {
    final q = de('condicional');
    final tipo = RegExp(r'detrás del (.+?) en').firstMatch(q.modelo)![1]!;
    expect(vale(q, '${q.indicativo} ruede a posición detrás del $tipo en final corta'), isFalse);
    expect(vale(q, '${q.indicativo} detrás del $tipo en final corta ruede a posición'), isFalse);
    expect(vale(q, '${q.indicativo} detrás del ${tipo.split(' ').last} en final corto ruede a posición y mantenga detrás'), isTrue);
  });

  test('«a aterrizar» también vale; al vehículo no se le dice «ruede»', () {
    final q = de('aterrizaje');
    expect(vale(q, q.modelo.replaceAll('para aterrizar', 'a aterrizar')), isTrue);
    expect(vale(de('vehiculo'), 'Mike 22 ruede vía delta'), isFalse);
  });

  test('colaciones: salen buenas y malas, y contestar al revés no vale', () {
    var buenas = 0, malas = 0;
    for (var s = 0; s < 60; s++) {
      for (final q in bancoTwr(Random(s)).where((q) => q.fase == FaseTwr.colacion && q.id != 'col_recibido')) {
        final bien = !q.modelo.contains('negativo');
        bien ? buenas++ : malas++;
        expect(vale(q, '${q.indicativo} ${bien ? 'negativo' : 'correcto'}'), isFalse, reason: q.id);
        // «Negativo» a secas no corrige nada.
        expect(vale(q, '${q.indicativo} negativo'), isFalse, reason: q.id);
        if (!bien) {
          // Lo que dijo mal el piloto no trae la parte corregida.
          final repetida = revisarTwr(q, '${q.indicativo} negativo ${q.piloto}');
          expect(repetida.completa, isFalse, reason: '${q.id}: ${q.piloto}');
        }
      }
    }
    expect(buenas, greaterThan(50));
    expect(malas, greaterThan(buenas));
    final r = de('col_recibido');
    expect(vale(r, '${r.indicativo} mantenga posición'), isTrue);
    expect(vale(r, '${r.indicativo} correcto'), isFalse);
  });

  test('rondas: doce mezcladas con tres colaciones, o la fase entera', () {
    for (var s = 0; s < 30; s++) {
      final m = armarTwr(azar: Random(s));
      expect(m.length, 12);
      expect(m.where((q) => q.fase == FaseTwr.colacion).length, 3);
      expect(m.map((q) => q.id).toSet().length, 12);
    }
    final banco = bancoTwr(Random(1));
    for (final f in FaseTwr.values) {
      expect(armarTwr(fase: f, azar: Random(1)).map((q) => q.id).toSet(), banco.where((q) => q.fase == f).map((q) => q.id).toSet());
    }
  });

  for (final ancho in [375.0, 1280.0]) {
    testWidgets('pantalla: la fallada vuelve al final y la nota cuenta el primer intento ($ancho px)', (t) async {
      t.view.physicalSize = Size(ancho, 812);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: FraseologiaTwrScreen(voz: VozTorre(activa: false), ops: Operaciones(servidor: ''), semilla: 3)));
      Future<void> toca(String k) async {
        await t.ensureVisible(find.byKey(Key(k)));
        await t.tap(find.byKey(Key(k)));
        await t.pumpAndSettle();
      }

      Future<void> dice(String s) async {
        await t.ensureVisible(find.byKey(const Key('twrEscribir')));
        await t.enterText(find.byKey(const Key('twrEscribir')), s);
        await t.testTextInput.receiveAction(TextInputAction.done);
        await t.pumpAndSettle();
      }

      PreguntaTwr q() => (t.state(find.byType(FraseologiaTwrScreen)) as dynamic).q as PreguntaTwr;

      await toca('twrFase_avisos');
      await toca('twrEmpezar');
      for (var i = 0; i < 8; i++) {
        await dice(i == 0 ? 'hola' : q().modelo);
        expect(find.text(i == 0 ? 'Incorrecto' : 'Correcto'), findsOneWidget);
        expect(t.takeException(), isNull);
        await toca('twrSiguiente');
      }
      expect(t.widget<Text>(find.byKey(const Key('twrNota'))).data, '6 de 7 · 86 %');

      // Lo mismo eligiendo entre cuatro.
      await toca('twrVolver');
      await t.tap(find.text('Elegir'));
      await t.pumpAndSettle();
      await toca('twrEmpezar');
      expect(find.byKey(const Key('twrEscribir')), findsNothing);
      for (var i = 0; i < 8; i++) {
        final buena = q().modelo;
        await t.ensureVisible(find.widgetWithText(OutlinedButton, i == 0 ? q().malas.first : buena));
        await t.tap(find.widgetWithText(OutlinedButton, i == 0 ? q().malas.first : buena));
        await t.pumpAndSettle();
        expect(find.text(i == 0 ? 'Incorrecto' : 'Correcto'), findsOneWidget);
        expect(t.takeException(), isNull);
        await toca('twrSiguiente');
      }
      expect(t.widget<Text>(find.byKey(const Key('twrNota'))).data, '6 de 7 · 86 %');
      await toca('twrVolver');
      await t.tap(find.text('Hablar o escribir'));
      await t.pumpAndSettle();
      await toca('twrEmpezar');
      await dice('hola');
      await toca('twrSiguiente');
      for (var i = 0; i < 6; i++) {
        await dice(q().modelo);
        await toca('twrSiguiente');
      }
      await toca('twrSaltar');

      // Se puede dejar el repaso sin acertarla.
      await toca('twrSoloFalladas');
      await dice('hola');
      await toca('twrSiguiente');
      await toca('twrSaltar');
      expect(t.widget<Text>(find.byKey(const Key('twrNota'))).data, '0 de 1 · 0 %');
      await toca('twrVolver');
      expect(find.byKey(const Key('twrFuente')), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
