import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/fraseologia_twr.dart';
import 'package:mdsd_simulator/juego/torre/operaciones.dart';
import 'package:mdsd_simulator/juego/torre/radiotelefonia.dart';
import 'package:mdsd_simulator/screens/juego/fraseologia_twr_screen.dart';
import 'package:mdsd_simulator/services/voz_torre.dart';

bool vale(PreguntaTwr q, String frase) => revisarTwr(q, frase).completa;
PreguntaTwr de(String id) => bancoRtf(Random(1)).singleWhere((q) => q.id == id);

void main() {
  test('cuatro opciones distintas; al decirla vale la buena y ninguna mala', () {
    for (var s = 0; s < 40; s++) {
      final banco = bancoRtf(Random(s));
      expect(banco.map((q) => q.id).toSet().length, banco.length);
      for (final q in banco) {
        expect(q.opciones(Random(s)).toSet().length, 4, reason: q.id);
        if (!q.hablada) continue;
        for (final f in [q.modelo, habladoTwr(q.modelo), q.modelo.toLowerCase().replaceAll(',', '')]) {
          expect(vale(q, f), isTrue, reason: '${q.id}: $f ${revisarTwr(q, f).partes}');
        }
        for (final m in q.malas) {
          expect(vale(q, m), isFalse, reason: '${q.id} acepta «$m»');
        }
      }
    }
  });

  test('contestar una llamada: primero el avión, después la torre, sin «prosiga»', () {
    final q = de('contestar');
    expect(vale(q, '${q.indicativo} Torre Las Américas'), isTrue);
    expect(vale(q, 'Las Américas Torre ${q.indicativo}'), isFalse);
    expect(vale(q, '${q.indicativo} Las Américas Torre prosiga'), isFalse);
  });

  test('«repita» no es «repito», y el deletreo admite cómo escribe el micrófono', () {
    final q = de('repita');
    expect(vale(q, '${q.indicativo} repita su posición'), isTrue);
    expect(vale(q, '${q.indicativo} repito su posición'), isFalse);
    final d = [for (var s = 0; s < 40; s++) ...bancoRtf(Random(s))].firstWhere((q) => q.situacion.contains('HPJ'));
    expect(vale(d, 'hotel papa julieta'), isTrue);
    expect(vale(d, 'papa hotel julieta'), isFalse);
    expect(alfabetoRtf.length, 26);
    expect(alfabetoRtf.entries.every((e) => e.value.startsWith(e.key)), isTrue);
  });

  test('rondas: dos de cada tema, también hablando', () {
    for (var s = 0; s < 30; s++) {
      for (final habladas in [false, true]) {
        final m = ejercicioRadiotelefonia.armar(null, Random(s), habladas);
        for (final t in TemaRtf.values) {
          expect(m.where((q) => q.fase == t).length, 2, reason: '$t $habladas');
        }
        if (habladas) expect(m.every((q) => q.hablada), isTrue);
      }
    }
  });

  for (final ancho in [375.0, 1280.0]) {
    testWidgets('pantalla: eligiendo y hablando ($ancho px)', (t) async {
      t.view.physicalSize = Size(ancho, 812);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
          home: FraseologiaTwrScreen(voz: VozTorre(activa: false), ops: Operaciones(servidor: ''), ejercicio: ejercicioRadiotelefonia, semilla: 3)));
      Future<void> tocar(Finder f) async {
        await t.ensureVisible(f);
        await t.tap(f);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }

      PreguntaTwr q() => (t.state(find.byType(FraseologiaTwrScreen)) as dynamic).q as PreguntaTwr;

      expect(find.textContaining('A Alfa · B Bravo'), findsOneWidget);
      // Viene en «Elegir».
      await tocar(find.byKey(const Key('twrEmpezar')));
      for (var i = 0; i < 13; i++) {
        await tocar(find.widgetWithText(OutlinedButton, i == 0 ? q().malas.first : q().modelo));
        expect(find.textContaining('RAD 10 Vol. II, '), findsOneWidget);
        await tocar(find.byKey(const Key('twrSiguiente')));
      }
      expect(t.widget<Text>(find.byKey(const Key('twrNota'))).data, '11 de 12 · 92 %');

      await tocar(find.byKey(const Key('twrVolver')));
      await tocar(find.text('Hablar o escribir'));
      await tocar(find.byKey(const Key('twrFase_socorro')));
      expect(find.text('Practicar 2 situaciones'), findsOneWidget);
      await tocar(find.byKey(const Key('twrEmpezar')));
      for (var i = 0; i < 2; i++) {
        await t.ensureVisible(find.byKey(const Key('twrEscribir')));
        await t.enterText(find.byKey(const Key('twrEscribir')), q().modelo);
        await t.testTextInput.receiveAction(TextInputAction.done);
        await t.pumpAndSettle();
        await tocar(find.byKey(const Key('twrSiguiente')));
      }
      expect(t.widget<Text>(find.byKey(const Key('twrNota'))).data, '2 de 2 · 100 %');
    });
  }
}
