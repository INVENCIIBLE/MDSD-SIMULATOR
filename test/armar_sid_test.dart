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
    expect(planesSid('36').map((p) => p.sid).toSet(), sids36.map((s) => s.nombre).toSet());
    for (final p in planesSid('36')) {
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
    for (final a in puntosSid('36')) {
      for (final b in puntosSid('36').where((x) => x != a)) {
        final v = vueloMarcado(sid('SERTI5L'), [a, b], const RevisionRuta(2, FalloRuta.corta, ''));
        expect(v.length, lessThan(3000), reason: '$a $b');
        expect(v.last.dist(mapaSid('36').puntos[b]!), lessThan(1), reason: '$a $b');
      }
    }
  });

  for (final (nombre, tam) in [('computadora', const Size(1280, 800)), ('teléfono', const Size(390, 844))]) {
    testWidgets('pantalla en $nombre: error, repetir, correcta y otra', (t) async {
      t.view.physicalSize = tam;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: ArmarSidScreen(pista: '36', semilla: 1)));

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
        await t.pump(const Duration(milliseconds: 750));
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
    await t.pumpWidget(const MaterialApp(home: ArmarSidScreen(pista: '36', semilla: 1)));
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
    await t.pump(const Duration(milliseconds: 750));
    await t.pump();
    expect(find.textContaining('✓ Correcto'), findsOneWidget);
    expect(find.text('1 / 6'), findsOneWidget);
    await tocar('armarMemoria');
    expect(find.text('0 / 6'), findsOneWidget);
  });

  test('ronda de puntos: el que falla vuelve al final y todos salen a la primera', () {
    final q = RondaPuntos('36', Random(2));
    final primero = q.actual;
    q.responder(puntosSid('36').firstWhere((n) => n != primero));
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
    expect(n, puntosSid('36').length);
    expect(q.sabidos, puntosSid('36').toSet());
  });

  for (final tam in [const Size(1280, 900), const Size(390, 844)]) {
    testWidgets('puntos (${tam.width.round()} px): empieza ahí, falla, acierta y pasa a las rutas', (t) async {
      t.view.physicalSize = tam;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: ArmarSidScreen(pista: '36', semilla: 1)));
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
      final malo = puntosSid('36').firstWhere((n) => n != ronda().actual);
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

  test('virajes de cada SID según la carta', () {
    const izq = GiroSalida.izquierda, der = GiroSalida.derecha;
    final esperado = {
      'BACES5L': <(String, GiroSalida)>[],
      'OVUNA5L': [('KNAPS', izq)],
      'IPSIX5L': [('KNAPS', izq), ('SD216', der)],
      'SERTI5L': [('KNAPS', izq), ('OVUNA', izq)],
      'NUBIX5L': [('COSCO', der)],
      'TIBEK5L': [('COSCO', der), ('SD214', der)],
    };
    for (final s in sids36) {
      expect([for (final v in virajesDe(s)) (v.punto, v.giro)], esperado[s.nombre], reason: s.nombre);
      final bien = virajesDe(s).isEmpty ? [GiroSalida.rumboPista] : [for (final v in virajesDe(s)) v.giro];
      expect(revisarVirajes(s, bien).correcta, isTrue, reason: s.nombre);
    }
  });

  test('virajes: señala dónde está el error y lo vuela', () {
    const izq = GiroSalida.izquierda, der = GiroSalida.derecha, recto = GiroSalida.rumboPista;
    expect(revisarVirajes(sid('TIBEK5L'), [izq, izq]).punto, 'COSCO');
    expect(revisarVirajes(sid('TIBEK5L'), [der, izq]).punto, 'SD214');
    expect(revisarVirajes(sid('IPSIX5L'), [izq]).mensaje, contains('En SD216 usted siguió recto y la IPSIX 5L vira a la derecha'));
    expect(revisarVirajes(sid('NUBIX5L'), [recto]).punto, 'COSCO');
    expect(revisarVirajes(sid('BACES5L'), [izq]).punto, 'KNAPS');
    expect(revisarVirajes(sid('OVUNA5L'), [izq, izq]).punto, 'OVUNA');
    for (final s in sids36) {
      for (final dichos in [[recto], [izq], [der], [izq, izq], [izq, der], [der, izq], [der, der], [der, der, der]]) {
        final r = revisarVirajes(s, dichos);
        expect(r.vuelo.length, inInclusiveRange(10, 3000), reason: '${s.nombre} $dichos');
      }
    }
  });

  test('avión al azar: su destino sale por esa SID', () {
    final azar = Random(4);
    for (final s in sids36) {
      final ids = <String>{};
      for (var i = 0; i < 40; i++) {
        final a = avionAlAzar(s.nombre, azar);
        expect(sidPara(a.destino), s.nombre);
        expect(a.indicativo, matches(RegExp(r'^[A-Z]{3}\d{3,4}$')));
        expect(aerolineaDe(a), isNotNull);
        ids.add(a.indicativo);
      }
      expect(ids.length, greaterThan(20));
    }
  });

  for (final tam in [const Size(1280, 900), const Size(390, 844)]) {
    testWidgets('virajes (${tam.width.round()} px): error, repetir y otro avión; solo cuenta el primer intento', (t) async {
      t.view.physicalSize = tam;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: ArmarSidScreen(pista: '36', semilla: 1)));
      await t.ensureVisible(find.text('Virajes'));
      await t.pump();
      await t.tap(find.text('Virajes'));
      await t.pump();
      Sid actual() => ((t.state(find.byType(ArmarSidScreen)) as dynamic).avion as PlanSid).salida;
      Future<void> tocar(String k) async {
        await t.scrollUntilVisible(find.byKey(Key(k)), 150, scrollable: find.byType(Scrollable).first);
        await t.ensureVisible(find.byKey(Key(k)));
        await t.pump();
        await t.tap(find.byKey(Key(k)));
        await t.pump();
      }

      Future<void> decir(List<GiroSalida> l) async {
        for (final g in l) {
          await tocar('viraje_${g.name}');
        }
        await tocar('virajesComprobar');
        await t.pump(const Duration(milliseconds: 750));
        await t.pump();
      }

      List<GiroSalida> bien() => virajesDe(actual()).isEmpty ? [GiroSalida.rumboPista] : [for (final v in virajesDe(actual())) v.giro];

      await tocar('armarMemoria');
      await decir([GiroSalida.derecha, GiroSalida.izquierda]); // ninguna SID es así
      expect(find.textContaining('✗ Incorrecto'), findsOneWidget);
      expect(find.text('Aciertos: 0 de 1'), findsOneWidget);
      await tocar('virajesVer');
      await tocar('virajesRepetir');
      await decir(bien());
      expect(find.textContaining('✓ Correcto'), findsOneWidget);
      expect(find.text('Aciertos: 0 de 1'), findsOneWidget);
      final antes = actual().nombre;
      await tocar('virajesOtro');
      expect(actual().nombre, isNot(antes));
      await decir(bien());
      expect(find.text('Aciertos: 1 de 2'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  group('pista 18', () {
    const izq = GiroSalida.izquierda, der = GiroSalida.derecha;

    test('un plan por SID, y las rutas de la tabla son correctas', () {
      expect(planesSid('18').map((p) => p.sid).toSet(), sids18.map((s) => s.nombre).toSet());
      for (final p in planesSid('18')) {
        expect(sidPara(p.destino, pista: '18'), p.sid);
        expect(revisarRuta(p.salida, buena(p.sid)).correcta, isTrue);
      }
      expect(puntosSid('18').length, 12);
      // REXOL es obligatorio en todas.
      expect(revisarRuta(sid('SERTI5J'), ['SERTI']).fallo, FalloRuta.punto);
    });

    test('derrotas y distancias dibujadas coinciden con la tabla (AD 2-27-2)', () {
      const tabla = {
        'REXOL>SD202': (54.23, 16.0), 'SD202>NUBIX': (54.30, 4.3), 'NUBIX>SD203': (338.31, 26.0), 'SD203>BACES': (279.31, 21.02),
        'REXOL>SD204': (95.24, 12.0), 'SD204>SD205': (95.30, 5.0), 'SD205>SD215': (95.7, 4.22), 'SD215>TIBEK': (143.77, 5.0),
        'REXOL>SERTI': (221.49, 33.62), 'REXOL>SD201': (264.66, 18.0), 'SD201>BRURY': (315.48, 7.52),
      };
      for (final e in tabla.entries) {
        final [a, b] = e.key.split('>');
        final v = mapaSid('18').puntos[b]! - mapaSid('18').puntos[a]!;
        expect((atan2(v.x, v.y) * 180 / pi) % 360, closeTo(e.value.$1, 1), reason: e.key);
        expect(v.largo / 1852, closeTo(e.value.$2, 0.15), reason: e.key);
      }
    });

    test('virajes de cada SID según la carta', () {
      final esperado = {
        'BACES5J': [('REXOL', izq), ('NUBIX', izq), ('SD203', izq)],
        'NUBIX5J': [('REXOL', izq)],
        'TIBEK5J': [('REXOL', izq), ('SD215', der)],
        'SERTI5J': [('REXOL', der)],
        'BRURY5J': [('REXOL', der), ('SD201', der)],
      };
      final azar = Random(7);
      for (final s in sids18) {
        expect([for (final v in virajesDe(s)) (v.punto, v.giro)], esperado[s.nombre], reason: s.nombre);
        for (final dichos in [[GiroSalida.rumboPista], [izq], [der], [izq, izq], [izq, der], [der, der], [izq, izq, izq], [izq, izq, izq, izq]]) {
          final r = revisarVirajes(s, dichos);
          expect(r.correcta, dichos.join() == [for (final v in virajesDe(s)) v.giro].join(), reason: '${s.nombre} $dichos');
          expect(r.vuelo.length, inInclusiveRange(10, 3000));
        }
        expect(sidPara(avionAlAzar(s.nombre, azar).destino, pista: '18'), s.nombre);
      }
    });

    for (final tam in [const Size(1280, 900), const Size(390, 844)]) {
      testWidgets('pantalla (${tam.width.round()} px): los tres modos', (t) async {
        t.view.physicalSize = tam;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(const MaterialApp(home: ArmarSidScreen(pista: '18', semilla: 1)));
        dynamic estado() => t.state(find.byType(ArmarSidScreen));
        Future<void> tocar(String k) async {
          await t.scrollUntilVisible(find.byKey(Key(k)), 150, scrollable: find.byType(Scrollable).first);
          await t.ensureVisible(find.byKey(Key(k)));
          await t.pump();
          await t.tap(find.byKey(Key(k)));
          await t.pump();
        }

        Future<void> volar() async {
          await t.pump(const Duration(milliseconds: 750));
          await t.pump();
          expect(find.textContaining('✓ Correcto'), findsOneWidget);
        }

        expect(find.text('Puntos de la carta · pista 18'), findsOneWidget);
        await tocar('armarMemoria');
        while (!(estado().ronda as RondaPuntos).terminada) {
          await tocar('punto_${estado().ronda.actual}');
          await tocar('puntosSiguiente');
        }
        expect(find.text('12 / 12'), findsOneWidget);
        await tocar('puntosARutas');
        for (final s in sids18) {
          await tocar('armarElegir_${s.nombre}');
          for (final p in buena(s.nombre)) {
            await tocar('armarPunto_$p');
          }
          await tocar('armarComprobar');
          await volar();
        }
        expect(find.text('5 / 5'), findsOneWidget);
        await t.ensureVisible(find.text('Virajes', skipOffstage: false));
        await t.pump();
        await t.tap(find.text('Virajes'));
        await t.pump();
        for (var i = 0; i < 5; i++) {
          for (final v in virajesDe((estado().avion as PlanSid).salida)) {
            await tocar('viraje_${v.giro.name}');
          }
          await tocar('virajesComprobar');
          await volar();
          await tocar('virajesOtro');
        }
        expect(find.text('Aciertos: 5 de 5'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  });

  testWidgets('cambiar de pista guarda la cuenta de cada una', (t) async {
    t.view.physicalSize = const Size(1280, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: ArmarSidScreen(semilla: 1)));
    RondaPuntos ronda() => (t.state(find.byType(ArmarSidScreen)) as dynamic).ronda as RondaPuntos;
    Future<void> tocar(Finder f) async {
      await t.ensureVisible(f);
      await t.tap(f);
      await t.pump();
    }

    await tocar(find.byKey(Key('punto_${ronda().actual}')));
    await tocar(find.byKey(const Key('puntosSiguiente')));
    expect(find.text('1 / 13'), findsOneWidget);
    await tocar(find.text('Pista 18'));
    expect(find.text('Puntos de la carta · pista 18'), findsOneWidget);
    expect(find.text('0 / 12'), findsOneWidget);
    await tocar(find.text('Rutas'));
    expect(((t.state(find.byType(ArmarSidScreen)) as dynamic).plan as PlanSid).salida.pista, '18');
    expect(find.byKey(const Key('armarElegir_BRURY5J')), findsOneWidget);
    await tocar(find.text('Pista 36').first);
    expect(find.byKey(const Key('armarElegir_IPSIX5L')), findsOneWidget);
    await tocar(find.text('Puntos'));
    expect(find.text('1 / 13'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
