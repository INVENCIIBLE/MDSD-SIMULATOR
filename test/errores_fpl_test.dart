import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/errores_fpl.dart';
import 'package:mdsd_simulator/screens/juego/errores_fpl_screen.dart';

final hoy = DateTime(2026, 12, 26, 15, 10);

RevisionFpl revisar(PlanConError p, {String? callsign, String etd = '1540', String? ruta, String? otra, bool copia = false, DateTime? ahora}) =>
    revisarFpl(p, callsign: callsign ?? p.id, etd: etd, ruta: ruta ?? p.rutaInicial, otra: otra ?? p.otraInicial, copia: copia, ahora: ahora ?? hoy);

PlanConError con(ErrorFpl e, [int semilla = 1]) => nuevaRondaErroresFpl(hoy: hoy, azar: Random(semilla)).firstWhere((p) => p.error == e);

void main() {
  test('rondas: diez planes, las cuatro tirillas reales, los tres errores y SSR 40xx o 30xx', () {
    for (var s = 0; s < 80; s++) {
      final l = nuevaRondaErroresFpl(hoy: hoy, azar: Random(s));
      expect(l.length, 10);
      expect(l.map((p) => p.id).toSet().length, 10);
      expect(l.map((p) => p.id), containsAll(['AVA209', 'CMP129', 'LNE515', 'ACA1381']));
      expect(l.map((p) => p.sid).toSet(), {'NUBIX5L', 'IPSIX5L', 'BACES5L', 'OVUNA5L', 'SERTI5L', 'TIBEK5L'});
      expect(l.map((p) => p.ssr).toSet().length, 10);
      expect(l.map((p) => p.orden).toSet().length, 5, reason: 'el DOF cambia de sitio');
      for (final e in ErrorFpl.values) {
        expect(l.where((p) => p.error == e).length, greaterThanOrEqualTo(3));
      }
      for (final p in l) {
        expect(p.ssr, matches(RegExp(r'^(40|30)[0-7]{2}$')));
        expect(p.eet.length, 4);
        expect(p.sid, startsWith(p.ruta.split(' ').first));
        expect(p.dof == '261226', p.error != ErrorFpl.dof);
        expect(p.rutaInicial == p.rutaTirilla, p.error != ErrorFpl.ruta);
        expect(p.otraInicial, contains('REG/${p.matricula}'));
        // Tal como llega no imprime; corregido, sí.
        expect(revisar(p).impresa, isFalse);
        final r = revisar(p, ruta: p.ruta, otra: p.otraInfo('261226'), copia: p.error == ErrorFpl.trabada);
        expect(r.impresa, isTrue, reason: '${p.id} ${p.error}');
      }
    }
  });

  test('la fecha mala va uno o dos días adelantada y nunca cambia de mes', () {
    for (var s = 0; s < 40; s++) {
      expect(['261227', '261228'], contains(dofErrado(hoy, Random(s))));
      expect(dofErrado(DateTime(2026, 12, 30), Random(s)), '261231');
      expect(['261230', '261229'], contains(dofErrado(DateTime(2026, 12, 31), Random(s))));
    }
  });

  test('ETD: al menos 30 minutos, cuatro cifras y pasa la medianoche', () {
    final p = con(ErrorFpl.ruta);
    expect(revisar(p, ruta: p.ruta, etd: '1539').impresa, isFalse);
    expect(revisar(p, ruta: p.ruta, etd: '').aviso, contains('Falta la ETD'));
    expect(revisar(p, ruta: p.ruta, etd: '154').impresa, isFalse);
    expect(revisar(p, ruta: p.ruta, etd: '1575').impresa, isFalse);
    final noche = DateTime(2026, 12, 26, 23, 50);
    expect(revisar(p, ruta: p.ruta, etd: '0020', ahora: noche).impresa, isTrue);
    expect(revisar(p, ruta: p.ruta, etd: '0020', otra: p.otraInfo('261227'), ahora: noche).impresa, isTrue, reason: 'también vale el día en que sale');
    expect(revisar(p, ruta: p.ruta, etd: '0019', ahora: noche).impresa, isFalse);
  });

  test('ruta: hay que quitar todo lo de antes y no dañar el resto', () {
    final p = con(ErrorFpl.ruta);
    expect(revisar(p).aviso, noImprimio);
    expect(revisar(p, ruta: p.rutaInicial.substring(4)).impresa, isFalse, reason: 'quitó solo el primero');
    expect(revisar(p, ruta: p.rutaTirilla).impresa, isTrue);
    expect(revisar(p, ruta: p.ruta.split(' ').skip(1).join(' ')).aviso, contains('RESET'));
  });

  test('DOF: solo cambia la fecha', () {
    final p = con(ErrorFpl.dof);
    expect(revisar(p, otra: p.otraInfo('261226').replaceFirst('REG/', 'REG')).aviso, contains('RESET'));
    expect(revisar(p, otra: p.otraInfo('2612')).impresa, isFalse);
    expect(revisar(p, otra: p.otraInfo('261226')).etd, '1540');
  });

  test('trabada: con EDIT no imprime ni cuenta como fallo; con COPY y el mismo indicativo, sí', () {
    final p = con(ErrorFpl.trabada);
    final r = revisar(p);
    expect((r.impresa, r.falta, r.aviso), (false, false, noImprimio));
    expect(revisar(p, copia: true, callsign: '').impresa, isFalse);
    expect(revisar(p, copia: true, callsign: 'XXX1').impresa, isFalse);
    expect(revisar(p, copia: true, etd: '').etd, '1540', reason: 'sin ETD pone la actual + 30');
  });

  for (final tam in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('pantalla: corregir los diez planes (${tam.width.toInt()} px)', (t) async {
      t.view.physicalSize = tam;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: ErroresFplScreen(semilla: 4, reloj: () => hoy)));
      Future<void> tocar(Key k) async {
        await t.ensureVisible(find.byKey(k));
        await t.pump();
        await t.tap(find.byKey(k));
        await t.pump(const Duration(milliseconds: 100));
      }

      await tocar(const Key('empezarErroresFpl'));
      final ronda = nuevaRondaErroresFpl(hoy: hoy, azar: Random(4));
      for (final p in ronda) {
        await t.ensureVisible(find.byKey(const Key('nonActiveErrores')));
        await t.pump();
        await t.drag(find.descendant(of: find.byKey(const Key('nonActiveErrores')), matching: find.byType(Scrollable)), const Offset(0, 2000));
        await t.pump(const Duration(milliseconds: 400));
        await tocar(ValueKey('plan_${p.id}'));
        String ssr() => t.widget<Text>(find.byKey(const Key('fplSsr'))).data!;
        expect(ssr(), isEmpty, reason: 'sin SSR hasta corregirlo');
        if (p.error == ErrorFpl.trabada) {
          await tocar(const Key('fplCopy'));
          expect(t.widget<TextField>(find.byKey(const Key('fplCallsign'))).controller!.text, isEmpty);
          await t.enterText(find.byKey(const Key('fplCallsign')), p.id.toLowerCase());
        } else {
          await tocar(const Key('fplEdit'));
          if (p.error == ErrorFpl.ruta) await t.enterText(find.byKey(const Key('fplRuta')), p.ruta);
          if (p.error == ErrorFpl.dof) await t.enterText(find.byKey(const Key('fplOtra')), p.otraInfo('261226'));
          await t.enterText(find.byKey(const Key('fplEtd')), '1545');
        }
        await t.testTextInput.receiveAction(TextInputAction.done);
        await t.pump(const Duration(seconds: 2));
        expect(ssr(), p.ssr);
        expect(find.byKey(ValueKey('impresa_${p.id}')), findsOneWidget);
        expect(find.byKey(ValueKey('plan_${p.id}')), findsNothing);
      }
      await tocar(const Key('fplVerResultado'));
      expect(find.text('10 de 10 planes corregidos al primer intento'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
