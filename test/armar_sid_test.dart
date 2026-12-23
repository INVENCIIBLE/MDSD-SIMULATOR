import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/armar_sid.dart';
import 'package:mdsd_simulator/juego/torre/salidas_sid.dart';
import 'package:mdsd_simulator/screens/juego/ejercicios_salidas_screen.dart';

Sid sid(String n) => sidPorNombre(n)!;
List<String> buena(String n) => [for (final p in sid(n).puntos) p.nombre];

void main() {
  test('hay un plan por SID y su destino usa esa salida', () {
    expect(planesSid.map((p) => p.sid).toSet(), sids36.map((s) => s.nombre).toSet());
    for (final p in planesSid) {
      expect(sidPara(p.destino), p.sid);
    }
  });

  test('la ruta de la carta es correcta, con y sin COSCO antes de KNAPS', () {
    for (final s in sids36) {
      expect(revisarRuta(s, buena(s.nombre)).correcta, isTrue, reason: s.nombre);
      if (s.puntos.first.nombre == 'KNAPS') {
        expect(revisarRuta(s, ['COSCO', ...buena(s.nombre)]).correcta, isTrue, reason: s.nombre);
      }
    }
    // En NUBIX y TIBEK, COSCO es obligatorio.
    expect(revisarRuta(sid('NUBIX5L'), ['SD214', 'NUBIX']).bien, 0);
  });

  test('señala el tramo exacto del error', () {
    var r = revisarRuta(sid('OVUNA5L'), ['KNAPS', 'SD216', 'IPSIX']);
    expect((r.bien, r.fallo), (2, FalloRuta.punto));
    expect(r.mensaje, contains('de SD216 a IPSIX: usted viró a la derecha y la OVUNA 5L sigue recto'));

    r = revisarRuta(sid('TIBEK5L'), ['COSCO', 'SD214', 'NUBIX']);
    expect(r.mensaje, contains('usted siguió recto y la TIBEK 5L vira a la derecha'));

    r = revisarRuta(sid('SERTI5L'), ['KNAPS', 'OVUNA']);
    expect((r.bien, r.fallo), (1, FalloRuta.punto));
    expect(r.mensaje, contains('se saltó un punto'));

    r = revisarRuta(sid('SERTI5L'), ['KNAPS', 'SD216', 'OVUNA']);
    expect((r.bien, r.fallo), (3, FalloRuta.corta));

    r = revisarRuta(sid('OVUNA5L'), ['KNAPS', 'SD216', 'OVUNA', 'SD217']);
    expect((r.bien, r.fallo), (3, FalloRuta.sobra));
  });

  test('cualquier par de puntos se vuela y termina donde se marcó', () {
    for (final a in puntosSid36) {
      for (final b in puntosSid36.where((x) => x != a)) {
        final v = vueloMarcado(sid('SERTI5L'), [a, b], const RevisionRuta(2, FalloRuta.corta, ''));
        expect(v.length, lessThan(3000), reason: '$a $b');
        expect(v.last.dist(mapaSid36.puntos[b]!), lessThan(1), reason: '$a $b');
      }
    }
  });

  for (final (nombre, tam) in [('computadora', const Size(1280, 800)), ('teléfono', const Size(390, 844))]) {
    testWidgets('pantalla en $nombre: error, repetir, correcta y otra', (t) async {
      t.view.physicalSize = tam;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: ArmarSidScreen(semilla: 1)));

      Future<void> tocar(String k) async {
        await t.scrollUntilVisible(find.byKey(Key(k)), 150, scrollable: find.byType(Scrollable).first);
        await t.ensureVisible(find.byKey(Key(k)));
        await t.pump();
        await t.tap(find.byKey(Key(k)));
        await t.pump();
      }

      Future<void> volar(List<String> puntos) async {
        for (final p in puntos) {
          await tocar('armarPunto_$p');
        }
        await tocar('armarComprobar');
        expect(find.byKey(const Key('armarResultado')), findsNothing);
        await t.pump(const Duration(seconds: 7));
        await t.pump();
      }

      await t.tap(find.text('Rutas'));
      await t.pump();
      await tocar('armarElegir_OVUNA5L');
      await volar(['KNAPS', 'SD216', 'IPSIX']);
      expect(find.textContaining('✗ Incorrecto'), findsOneWidget);
      await tocar('armarVerCarta');
      await tocar('armarRepetir');
      await volar(['KNAPS', 'SD216', 'OVUNA']);
      expect(find.textContaining('✓ Correcto'), findsOneWidget);
      expect(find.text('1 / 6'), findsOneWidget);
      await tocar('armarOtra');
      expect(find.byKey(const Key('armarResultado')), findsNothing);
      expect(t.widget<ButtonStyleButton>(find.byKey(const Key('armarComprobar'), skipOffstage: false)).onPressed, isNull);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('de memoria: el mapa no se toca, cambiar de modo empieza de nuevo y se cuenta aparte', (t) async {
    t.view.physicalSize = const Size(1280, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: ArmarSidScreen(semilla: 1)));
    Future<void> tocar(String k) async {
      await t.ensureVisible(find.byKey(Key(k)));
      await t.tap(find.byKey(Key(k)));
      await t.pump();
    }

    await t.tap(find.text('Rutas'));
    await t.pump();
    // Busca en el mapa un lugar que marque un punto.
    final mapa = t.getRect(find.byKey(const Key('armarMapa')));
    Offset? lugar;
    for (var y = mapa.top + 20; y < mapa.bottom && lugar == null; y += 40) {
      for (var x = mapa.left + 20; x < mapa.right && lugar == null; x += 40) {
        await t.tapAt(Offset(x, y));
        await t.pump();
        if (find.byKey(const Key('armarRuta_0')).evaluate().isNotEmpty) lugar = Offset(x, y);
      }
    }
    expect(lugar, isNotNull);

    await tocar('armarMemoria');
    expect(find.byKey(const Key('armarRuta_0')), findsNothing);
    await t.tapAt(lugar!);
    await t.pump();
    expect(find.byKey(const Key('armarRuta_0')), findsNothing);

    await tocar('armarElegir_BACES5L');
    await tocar('armarPunto_KNAPS');
    await tocar('armarPunto_BACES');
    await tocar('armarComprobar');
    await t.pump(const Duration(seconds: 7));
    await t.pump();
    expect(find.textContaining('✓ Correcto'), findsOneWidget);
    expect(find.text('1 / 6'), findsOneWidget);
    await tocar('armarMemoria');
    expect(find.text('0 / 6'), findsOneWidget);
  });

  test('ronda de puntos: el que falla vuelve al final y todos salen a la primera', () {
    final q = RondaPuntos(Random(2));
    final primero = q.actual;
    q.responder(puntosSid36.firstWhere((n) => n != primero));
    expect(q.resuelto, isFalse);
    q.siguiente(); // sin resolver no avanza
    expect(q.actual, primero);
    q.responder(primero);
    q.siguiente();
    expect(q.sabidos, isEmpty);
    q.ver();
    q.siguiente();
    expect(q.sabidos, isEmpty);
    var n = 0;
    while (!q.terminada) {
      q.responder(q.actual);
      q.siguiente();
      n++;
    }
    expect(n, puntosSid36.length);
    expect(q.sabidos, puntosSid36.toSet());
  });

  for (final tam in [const Size(1280, 900), const Size(390, 844)]) {
    testWidgets('puntos (${tam.width.round()} px): empieza ahí, falla, acierta y pasa a las rutas', (t) async {
      t.view.physicalSize = tam;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: ArmarSidScreen(semilla: 1)));
      expect(find.text('0 / 13'), findsOneWidget);
      RondaPuntos ronda() => (t.state(find.byType(ArmarSidScreen)) as dynamic).ronda as RondaPuntos;
      Future<void> tocar(String k) async {
        await t.scrollUntilVisible(find.byKey(Key(k)), 150, scrollable: find.byType(Scrollable).first);
        await t.ensureVisible(find.byKey(Key(k)));
        await t.pump();
        await t.tap(find.byKey(Key(k)));
        await t.pump();
      }

      await tocar('armarMemoria');
      final malo = puntosSid36.firstWhere((n) => n != ronda().actual);
      await tocar('punto_$malo');
      expect(find.textContaining('No es $malo'), findsOneWidget);
      while (!ronda().terminada) {
        await tocar('punto_${ronda().actual}');
        expect(find.textContaining('✓ Correcto'), findsOneWidget);
        await tocar('puntosSiguiente');
      }
      expect(find.text('13 / 13'), findsOneWidget);
      await tocar('puntosARutas');
      expect(find.byKey(const Key('armarComprobar'), skipOffstage: false), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
