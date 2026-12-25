import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/destinos_sid.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart' show destinosPorAerolinea;
import 'package:mdsd_simulator/juego/torre/salidas_sid.dart';
import 'package:mdsd_simulator/screens/juego/ejercicios_salidas_screen.dart';

Set<String> buena(PreguntaDestino q) => q.punto != null ? {sidsHacia(q.punto!, q.pista).last.nombre} : {...destinosSid[q.sid!.nombre]!};

void main() {
  test('todas las SID tienen destinos y cada punto sale por las dos pistas', () {
    expect(destinosSid.keys.toSet(), {for (final s in todasLasSid) s.nombre});
    expect(puntosDestino.length, 12);
    for (final pista in ['36', '18']) {
      for (final p in puntosDestino) {
        expect(sidsHacia(p, pista).length, p == 'CHUMA' ? 2 : 1, reason: '$p $pista');
      }
      expect(sidsHacia('PALAS', pista).single.fin, 'SERTI');
    }
    expect(sidsHacia('MALVN', '18').single.nombre, 'BRURY5J');
    expect(sidsHacia('MALVN', '36').single.nombre, 'IPSIX5L');
    expect(sidsHacia('DCR', '36').single.nombre, 'OVUNA5L');
  });

  test('las tirillas del simulador concuerdan con el recuadro', () {
    for (final d in destinosPorAerolinea.values.expand((l) => l)) {
      for (final pista in ['36', '18']) {
        expect(sidsHacia(fijoSalida(d), pista).map((s) => s.nombre), contains(sidPara(d, pista: pista)), reason: '$d $pista');
      }
    }
  });

  test('corrige y explica', () {
    const chuma = PreguntaDestino.salida('36', 'CHUMA');
    expect(chuma.correcta({'NUBIX5L'}) && chuma.correcta({'TIBEK5L'}), isTrue);
    expect(chuma.explicacion({'NUBIX5L'}), contains('NUBIX 5L o la TIBEK 5L'));
    const malvn = PreguntaDestino.salida('36', 'MALVN');
    expect(malvn.correcta({'OVUNA5L'}), isFalse);
    expect(malvn.explicacion({'OVUNA5L'}), 'La OVUNA 5L va a ONPAD, DCR, ETBOD. Con la pista 36, MALVN sale por la IPSIX 5L.');
    final ipsix = PreguntaDestino.puntos('36', sidPorNombre('IPSIX5L')!);
    expect(ipsix.correcta({'RETAK', 'MALVN'}), isTrue);
    expect(ipsix.correcta({'MALVN'}), isFalse);
    expect(ipsix.explicacion({'MALVN', 'DCR'}), 'Le faltó RETAK. Sobra DCR. La IPSIX 5L va a MALVN, RETAK.');
    expect(const PreguntaDestino.salida('18', 'PALAS').explicacion({'SERTI5J'}), contains('última instancia'));
  });

  test('ronda: lo que se falla vuelve al final', () {
    final r = RondaDestinos('18', Random(1));
    expect(r.total, 18);
    final q = r.actual;
    r.siguiente(bien: false);
    expect(r.hechas, 0);
    PreguntaDestino? ultima;
    while (!r.terminada) {
      ultima = r.actual;
      expect(ultima.correcta(buena(ultima)), isTrue);
      r.siguiente(bien: true);
    }
    expect(ultima, same(q));
  });

  for (final tam in [const Size(1280, 900), const Size(390, 844)]) {
    testWidgets('modo destinos (${tam.width.round()} px): falla una, completa la ronda y cambia de pista', (t) async {
      t.view.physicalSize = tam;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: ArmarSidScreen(semilla: 2)));
      RondaDestinos ronda() => (t.state(find.byType(ArmarSidScreen)) as dynamic).rondaDestinos as RondaDestinos;
      Future<void> tocar(Finder f) async {
        await t.scrollUntilVisible(f, 150, scrollable: find.byType(Scrollable).first);
        await t.ensureVisible(f);
        await t.pump();
        await t.tap(f);
        await t.pump();
      }

      Future<void> contestar(Set<String> l) async {
        final aSalida = ronda().actual.punto != null;
        for (final x in l) {
          await tocar(find.byKey(Key('destino_$x')));
        }
        if (!aSalida) await tocar(find.byKey(const Key('destinosComprobar')));
        expect(find.byKey(const Key('destinosResultado')), findsNothing);
        await t.pump(const Duration(milliseconds: 750));
        await t.pump();
      }

      Future<void> arriba() async {
        await t.drag(find.byType(Scrollable).first, const Offset(0, 3000));
        await t.pumpAndSettle();
      }

      await tocar(find.text('Destinos'));
      expect(find.text('0 / 19'), findsOneWidget);
      await tocar(find.byKey(const Key('destinosRecuadro')));
      await arriba();
      await tocar(find.byKey(const Key('armarMemoria')));
      expect(find.byKey(const Key('destinosRecuadro'), skipOffstage: false), findsNothing);

      final q = ronda().actual;
      await contestar(q.punto != null ? {sidsDe('36').firstWhere((s) => !q.correcta({s.nombre})).nombre} : {puntosDestino.firstWhere((p) => !q.correcta({p}))});
      expect(find.textContaining('✗ Incorrecto'), findsOneWidget);
      // Salir del modo con la corrección a la vista no deja contestarla otra vez.
      await arriba();
      await tocar(find.text('Puntos'));
      await tocar(find.text('Destinos'));
      expect(ronda().actual, isNot(same(q)));
      expect(find.text('0 / 19'), findsOneWidget);
      while (!ronda().terminada) {
        await contestar(buena(ronda().actual));
        expect(find.textContaining('✓ Correcto'), findsOneWidget);
        await tocar(find.byKey(const Key('destinosSiguiente')));
      }
      expect(find.text('19 / 19'), findsOneWidget);
      await arriba();
      await tocar(find.text('Pista 18'));
      expect(find.text('0 / 18'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
