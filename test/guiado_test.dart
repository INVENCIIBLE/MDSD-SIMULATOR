// Ejercicio guiado por el instructor: él mueve los aviones (retroceso y
// rodaje tradicionales o con puntos, llegadas, VFR) y les indica qué decir.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/clase.dart';
import 'package:mdsd_simulator/juego/torre/fraseologia.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';
import 'package:mdsd_simulator/screens/juego/torre_screen.dart';

MotorTorre guiado([String pista = '18']) => MotorTorre(ConfigTorre(pistaEnUso: pista, semilla: 3, traficoAutomatico: false, guiado: true));

P nodo(MotorTorre m, String n) => m.grafo.nodos[n]!;

/// Corre el motor hasta que se cumpla [fin] (o falla a los [max] segundos).
void hasta(MotorTorre m, bool Function() fin, {double max = 900}) {
  for (var t = 0.0; t < max && !fin(); t += 0.5) {
    m.tick(0.5);
  }
  expect(fin(), isTrue, reason: 'no se cumplió en $max s');
}

Avion salidaEn(MotorTorre m, String puesto, [String aerolinea = 'JBU']) {
  m.estacionarEn(puesto, aerolinea: aerolineaPorCodigo(aerolinea));
  final r = m.aviones.firstWhere((a) => a.puesto == puesto);
  return m.pedirSalida(r.id)!;
}

/// Deja que abran o cierren menús y diálogos (la pantalla tiene animaciones
/// que no paran, así que no vale pumpAndSettle).
Future<void> asentar(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump(const Duration(milliseconds: 400));
}

void main() {
  test('en el ejercicio guiado los pilotos no hablan solos y la voz del estudiante no mueve nada', () {
    final m = guiado();
    m.tomarTransmisiones();
    final a = salidaEn(m, 'P14');
    expect(a.fase, Fase.enPuesto);
    expect(m.tomarTransmisiones().where((t) => t.quien == a.id), isEmpty);
    // El estudiante habla: queda en el registro, sin puntos ni faltas, y el avión no se mueve.
    expect(m.ejecutar('${indicativoEscrito(a.id)}, retroceso y encendido aprobado'), isTrue);
    final tx = m.tomarTransmisiones();
    expect(tx.single.controlador, isTrue);
    m.tick(30);
    expect(a.fase, Fase.enPuesto);
    expect(m.puntos, 0);
    expect(m.faltas, 0);
  });

  test('retroceso guiado: retrocede de cola en línea recta hasta el punto', () {
    final m = guiado();
    final a = salidaEn(m, 'P14');
    final ini = a.pos;
    final rumbo0 = a.rumbo;
    // Un punto en el carril, detrás de la posición.
    final c = nodo(m, 'C_P14');
    final punto = c + (c - ini) * 0.3;
    expect(m.enPavimento(punto), isTrue);
    expect(aplicarOrden(m, ordenInstructor('gRetroceso', {'id': a.id, 'modo': 'G', 'x': punto.x, 'y': punto.y})), isNull);
    expect(a.fase, Fase.retrocediendo);
    m.tick(5);
    // Va de cola: se aleja del puesto con la nariz todavía hacia el edificio.
    expect(a.pos.dist(ini), closeTo(5 * velRetroceso, 0.5));
    expect(cos(a.rumbo - rumbo0), greaterThan(0.95));
    hasta(m, () => a.fase == Fase.listoRodar);
    expect(a.pos.dist(punto), lessThan(1));
    expect(m.puestoOcupado('P14'), isFalse);
  });

  test('retroceso guiado: el punto tiene que estar en la rampa, la pista o las calles', () {
    final m = guiado();
    final a = salidaEn(m, 'P14');
    final r = aplicarOrden(m, ordenInstructor('gRetroceso', {'id': a.id, 'modo': 'G', 'x': 2500.0, 'y': 2500.0}));
    expect(r, contains('fuera de la rampa'));
    expect(a.fase, Fase.enPuesto);
  });

  test('retroceso tradicional: el de siempre', () {
    final m = guiado();
    final a = salidaEn(m, 'P14');
    expect(aplicarOrden(m, ordenInstructor('gRetroceso', {'id': a.id, 'modo': 'T', 'cara': 'N'})), isNull);
    expect(a.fase, Fase.retrocediendo);
    hasta(m, () => a.fase == Fase.listoRodar);
    expect(a.cara, 'N');
    // No habló al terminar.
    expect(m.tomarTransmisiones().where((t) => t.quien == a.id), isEmpty);
  });

  for (final (pista, espera) in [('18', 'A_H'), ('36', 'D_H')]) {
    test('rodaje tradicional pista $pista: rueda solo al punto de espera ${espera[0]}', () {
      final m = guiado(pista);
      final a = salidaEn(m, 'P14');
      aplicarOrden(m, ordenInstructor('gRetroceso', {'id': a.id, 'modo': 'T'}));
      hasta(m, () => a.fase == Fase.listoRodar);
      expect(aplicarOrden(m, ordenInstructor('gRodar', {'id': a.id, 'modo': 'T'})), isNull);
      expect(a.fase, Fase.rodandoSalida);
      hasta(m, () => a.fase == Fase.puntoEspera);
      expect(a.pos.dist(nodo(m, espera)), lessThan(1));
    });
  }

  test('rodaje guiado: sigue los puntos y termina en el último; luego line up y despegue como siempre', () {
    final m = guiado();
    final a = salidaEn(m, 'P14');
    final c = nodo(m, 'C_P14');
    aplicarOrden(m, ordenInstructor('gRetroceso', {'id': a.id, 'modo': 'G', 'x': c.x, 'y': c.y}));
    hasta(m, () => a.fase == Fase.listoRodar);
    // Por el carril hasta el punto de espera alfa, con los nodos como puntos.
    final ruta = m.grafo.ruta('C_P14', 'A_H')!;
    final pts = [for (final n in ruta.skip(1)) ...[nodo(m, n).x, nodo(m, n).y]];
    expect(aplicarOrden(m, ordenInstructor('gRodar', {'id': a.id, 'modo': 'G', 'pts': pts})), isNull);
    expect(a.fase, Fase.rodandoSalida);
    expect(m.descripcionFase(a), contains('Rodaje guiado'));
    m.tick(10);
    expect(a.vel, velRodaje);
    hasta(m, () => a.guia.isEmpty);
    expect(a.fase, Fase.puntoEspera);
    expect(a.pos.dist(nodo(m, 'A_H')), lessThan(1));
    // Line up and wait y despegue: como funcionan ahora.
    expect(aplicarOrden(m, ordenInstructor('gAccion', {'id': a.id, 'a': 'alinear'})), isNull);
    hasta(m, () => a.fase == Fase.alineado);
    expect(aplicarOrden(m, ordenInstructor('gAccion', {'id': a.id, 'a': 'despegar'})), isNull);
    hasta(m, () => a.fase == Fase.enVuelo);
    // Nadie lo transfiere por voz: se va sin penalizar.
    hasta(m, () => m.aviones.isEmpty);
    expect(m.faltas, 0);
    expect(m.terminado, isFalse);
  });

  test('rodaje guiado: no acepta puntos fuera del pavimento', () {
    final m = guiado();
    final a = salidaEn(m, 'P14');
    final c = nodo(m, 'C_P14');
    aplicarOrden(m, ordenInstructor('gRetroceso', {'id': a.id, 'modo': 'G', 'x': c.x, 'y': c.y}));
    hasta(m, () => a.fase == Fase.listoRodar);
    final r = aplicarOrden(m, ordenInstructor('gRodar', {
      'id': a.id,
      'modo': 'G',
      'pts': [c.x, c.y + 40, 3000.0, 3000.0],
    }));
    expect(r, contains('El punto 2 está fuera'));
    expect(a.fase, Fase.listoRodar);
  });

  test('rodaje guiado a medio camino y luego tradicional: se incorpora al grafo sin saltos', () {
    final m = guiado();
    final a = salidaEn(m, 'P14');
    final c = nodo(m, 'C_P14');
    aplicarOrden(m, ordenInstructor('gRetroceso', {'id': a.id, 'modo': 'G', 'x': c.x, 'y': c.y}));
    hasta(m, () => a.fase == Fase.listoRodar);
    // Lo deja a mitad de un tramo del carril.
    final sig = nodo(m, m.grafo.ruta('C_P14', 'A_H')![1]);
    final medio = c + (sig - c) * 0.5;
    aplicarOrden(m, ordenInstructor('gRodar', {'id': a.id, 'modo': 'G', 'pts': [medio.x, medio.y]}));
    hasta(m, () => a.guia.isEmpty);
    expect(a.fase, Fase.listoRodar);
    expect(aplicarOrden(m, ordenInstructor('gRodar', {'id': a.id, 'modo': 'T'})), isNull);
    var antes = a.pos;
    for (var i = 0; i < 2400 && a.fase != Fase.puntoEspera; i++) {
      m.tick(0.25);
      expect(a.pos.dist(antes), lessThan(velRodaje * 0.25 + 0.5), reason: 'salto en ${m.tiempo}');
      antes = a.pos;
    }
    expect(a.fase, Fase.puntoEspera);
    expect(a.pos.dist(nodo(m, 'A_H')), lessThan(1));
  });

  test('detener y continuar a mano', () {
    final m = guiado();
    final a = salidaEn(m, 'P14');
    final c = nodo(m, 'C_P14');
    aplicarOrden(m, ordenInstructor('gRetroceso', {'id': a.id, 'modo': 'G', 'x': c.x, 'y': c.y}));
    m.tick(3);
    aplicarOrden(m, ordenInstructor('gAccion', {'id': a.id, 'a': 'detener'}));
    final p = a.pos;
    m.tick(10);
    expect(a.pos.dist(p), lessThan(0.01));
    aplicarOrden(m, ordenInstructor('gAccion', {'id': a.id, 'a': 'continuar'}));
    m.tick(3);
    expect(a.pos.dist(p), greaterThan(5));
  });

  group('llegadas pista 18', () {
    Avion llegada(MotorTorre m, [String puesto = 'P13']) {
      aplicarOrden(m, ordenInstructor('llegada', {'aerolinea': 'DWI', 'millas': 4, 'puesto': puesto}));
      return m.aviones.firstWhere((a) => a.esLlegada);
    }

    test('aterriza sin autorización por voz (el instructor decide la ida al aire)', () {
      final m = guiado();
      final a = llegada(m);
      hasta(m, () => a.fase == Fase.enPista);
      expect(m.faltas, 0);
    });

    test('ida al aire a mano', () {
      final m = guiado();
      final a = llegada(m);
      m.tick(5);
      expect(aplicarOrden(m, ordenInstructor('gAccion', {'id': a.id, 'a': 'idaAlAire'})), isNull);
      expect(a.fase, Fase.frustrada);
      expect(m.faltas, 0);
    });

    test('180 en F y abandonar por delta: queda detenido con la pista libre', () {
      final m = guiado();
      final a = llegada(m);
      hasta(m, () => a.fase == Fase.enPista);
      expect(aplicarOrden(m, ordenInstructor('gLlegada', {'id': a.id, 'giro': 'F', 'via': 'D', 'directo': false})), isNull);
      var maxS = 0.0;
      hasta(m, () {
        maxS = max(maxS, a.sPista);
        return a.fase == Fase.pistaLibre;
      });
      expect(maxS, closeTo(a.pista.sGiro, 2)); // giró frente a foxtrot
      expect(a.pos.dist(nodo(m, 'D_H')), lessThan(1));
      // Rodaje tradicional a la posición.
      expect(aplicarOrden(m, ordenInstructor('gRodar', {'id': a.id, 'modo': 'T'})), isNull);
      hasta(m, () => a.fase == Fase.estacionado);
      expect(a.puesto, 'P13');
    });

    test('180 al final de la pista y directo a la posición', () {
      final m = guiado();
      final a = llegada(m);
      m.tick(5);
      // Se puede escoger desde que está en final.
      expect(aplicarOrden(m, ordenInstructor('gLlegada', {'id': a.id, 'giro': 'FIN', 'via': 'D', 'directo': true})), isNull);
      var llegoAlFinal = false;
      hasta(m, () {
        if (a.fase == Fase.enPista && a.pos.dist(nodo(m, 'T36')) < 2) llegoAlFinal = true;
        return a.fase == Fase.estacionado;
      }, max: 1500);
      expect(llegoAlFinal, isTrue);
      expect(a.pos.dist(nodo(m, 'P_P13')), lessThan(1));
      expect(m.terminado, isFalse);
    });

    test('180 al final escogido cuando ya esperaba frente a F', () {
      final m = guiado();
      final a = llegada(m);
      hasta(m, () => a.fase == Fase.enPista && a.vel == 0 && a.sPista >= a.pista.sGiro - 1);
      expect(aplicarOrden(m, ordenInstructor('gLlegada', {'id': a.id, 'giro': 'FIN', 'via': 'D'})), isNull);
      hasta(m, () => a.fase == Fase.pistaLibre);
      expect(a.pos.dist(nodo(m, 'D_H')), lessThan(1));
    });

    test('rodaje guiado hasta un puesto: queda estacionado ahí', () {
      final m = guiado();
      final a = llegada(m);
      aplicarOrden(m, ordenInstructor('gLlegada', {'id': a.id, 'giro': 'F', 'via': 'D'}));
      hasta(m, () => a.fase == Fase.pistaLibre);
      final ruta = m.grafo.ruta('D_H', 'P_P15')!;
      final pts = [for (final n in ruta.skip(1)) ...[nodo(m, n).x, nodo(m, n).y]];
      expect(aplicarOrden(m, ordenInstructor('gRodar', {'id': a.id, 'modo': 'G', 'pts': pts})), isNull);
      hasta(m, () => a.fase == Fase.estacionado);
      // Terminó en P-15 aunque tenía asignada la P-13: toma la posición donde lo dejaron.
      expect(a.puesto, 'P15');
      expect(m.puestoOcupado('P15'), isTrue);
    });
  });

  test('llegada pista 36: abandona por la calle escogida y sigue directo a la posición', () {
    final m = guiado('36');
    aplicarOrden(m, ordenInstructor('llegada', {'aerolinea': 'DWI', 'millas': 4, 'puesto': 'P13'}));
    final a = m.aviones.single;
    expect(aplicarOrden(m, ordenInstructor('gLlegada', {'id': a.id, 'via': 'C', 'directo': true})), isNull);
    var porCharlie = false;
    hasta(m, () {
      if (a.fase == Fase.librando && a.salida?.calle == 'C') porCharlie = true;
      return a.fase == Fase.estacionado;
    }, max: 1500);
    expect(porCharlie, isTrue);
  });

  group('que diga', () {
    test('frase de la lista en español o en inglés', () {
      final m = guiado();
      final a = salidaEn(m, 'P14');
      m.tomarTransmisiones();
      expect(aplicarOrden(m, ordenInstructor('decir', {'id': a.id, 'clave': 'retroceso', 'en': false})), isNull);
      var t = m.tomarTransmisiones().single;
      expect(t.quien, a.id);
      expect(t.ingles, isFalse);
      expect(t.texto, contains('listos para retroceso y encendido'));
      expect(t.hablado, contains(indicativoHablado(a.id)));
      aplicarOrden(m, ordenInstructor('decir', {'id': a.id, 'clave': 'retroceso', 'en': true}));
      t = m.tomarTransmisiones().single;
      expect(t.ingles, isTrue);
      expect(t.texto, contains('ready for push back and start up'));
    });

    test('texto libre', () {
      final m = guiado();
      final a = salidaEn(m, 'P14');
      m.tomarTransmisiones();
      aplicarOrden(m, ordenInstructor('decir', {'id': a.id, 'texto': 'Tower, request taxi', 'en': true}));
      final t = m.tomarTransmisiones().single;
      expect(t.texto, 'Tower, request taxi');
      expect(t.ingles, isTrue);
    });

    test('las frases cambian con lo que hace el avión', () {
      final m = guiado();
      final a = salidaEn(m, 'P14');
      expect(m.frasesAvion(a).first.clave, 'retroceso');
      aplicarOrden(m, ordenInstructor('llegada', {'aerolinea': 'DWI', 'millas': 6, 'puesto': 'P13'}));
      final b = m.aviones.firstWhere((x) => x.esLlegada);
      expect(m.frasesAvion(b).map((f) => f.clave), containsAll(['final', 'finalCorto']));
      expect(aplicarOrden(m, ordenInstructor('decir', {'id': a.id, 'clave': 'final', 'en': false})), contains('no vale'));
    });
  });

  group('sobrevuelos (VFR)', () {
    test('callados hasta que el instructor indica que llaman a la torre', () {
      final m = guiado();
      aplicarOrden(m, ordenInstructor('vfr', {'lado': 'oeste'}));
      final v = m.vfr.single;
      m.tomarTransmisiones();
      m.tick(200);
      expect(m.tomarTransmisiones().where((t) => t.quien == v.id), isEmpty);
      expect(aplicarOrden(m, ordenInstructor('decir', {'id': v.id, 'clave': 'llamada', 'en': true})), isNull);
      final t = m.tomarTransmisiones().single;
      expect(t.texto, contains('transitioning from El Higuero to La Romana'));
      expect(t.ingles, isTrue);
    });

    test('vector: vuela hacia el punto y sigue con ese rumbo', () {
      final m = guiado();
      aplicarOrden(m, ordenInstructor('vfr', {'lado': 'oeste'}));
      final v = m.vfr.single;
      final destino = P(v.pos.x + 3000, v.pos.y + 3000);
      expect(aplicarOrden(m, ordenInstructor('vfrVector', {'id': v.id, 'x': destino.x, 'y': destino.y})), isNull);
      expect(v.manual, isTrue);
      var cerca = double.infinity;
      for (var i = 0; i < 400; i++) {
        m.tick(0.5);
        cerca = min(cerca, v.pos.dist(destino));
      }
      expect(cerca, lessThan(300));
      // Lo pasó y sigue hacia el noreste.
      expect(v.pos.x, greaterThan(destino.x));
      expect(v.pos.y, greaterThan(destino.y));
      expect(v.vector, isNull);
    });

    test('espera visual donde está, y continuar', () {
      final m = guiado();
      aplicarOrden(m, ordenInstructor('vfr', {'lado': 'este'}));
      final v = m.vfr.single;
      m.tick(20);
      final centro = v.pos;
      expect(aplicarOrden(m, ordenInstructor('vfrEspera', {'id': v.id})), isNull);
      for (var i = 0; i < 600; i++) {
        m.tick(0.5);
        expect(v.pos.dist(centro), lessThan(2200));
      }
      expect(FotoClase.de(m).vfr.single.espera, isTrue);
      aplicarOrden(m, ordenInstructor('vfrEspera', {'id': v.id, 'v': false}));
      m.tick(120);
      expect(v.pos.dist(centro), greaterThan(2500));
    });

    test('quitar', () {
      final m = guiado();
      aplicarOrden(m, ordenInstructor('vfr', {'lado': 'este'}));
      aplicarOrden(m, ordenInstructor('vfrQuitar', {'id': m.vfr.single.id}));
      m.tick(1);
      expect(m.vfr, isEmpty);
    });
  });

  test('la foto lleva el modo, la guía de cada avión y el vector de los VFR', () {
    final m = guiado();
    final a = salidaEn(m, 'P14');
    final c = nodo(m, 'C_P14');
    aplicarOrden(m, ordenInstructor('gRetroceso', {'id': a.id, 'modo': 'G', 'x': c.x, 'y': c.y}));
    aplicarOrden(m, ordenInstructor('vfr', {'lado': 'oeste'}));
    aplicarOrden(m, ordenInstructor('vfrVector', {'id': m.vfr.single.id, 'x': 100.0, 'y': 200.0}));
    final f = FotoClase.deJson(jsonDecode(jsonEncode(FotoClase.de(m).aJson())) as Map<String, dynamic>);
    expect(f.guiado, isTrue);
    expect(f.aviones.single.guia, [c.x.round(), c.y.round()]);
    expect(f.vfr.single.vector, [100, 200]);
    final espejo = MotorTorre(const ConfigTorre(traficoAutomatico: false));
    f.aplicar(espejo);
    expect(espejo.guiado, isTrue);
    expect(espejo.aviones.single.guia.single.dist(c), lessThan(1));
    expect(espejo.vfr.single.vector!.dist(const P(100, 200)), lessThan(1));
  });

  test('se puede encender y apagar a mitad del turno', () {
    final m = MotorTorre(const ConfigTorre(traficoAutomatico: false, idiomaPorAerolinea: false));
    expect(m.guiado, isFalse);
    expect(aplicarOrden(m, ordenInstructor('guiado', {'v': true})), contains('guiado'));
    expect(m.guiado, isTrue);
    aplicarOrden(m, ordenInstructor('guiado', {'v': false}));
    final a = salidaEn(m, 'P14');
    // De vuelta por voz: el avión obedece al estudiante.
    m.ejecutar('${indicativoEscrito(a.id)}, retroceso y encendido aprobado');
    expect(a.fase, Fase.retrocediendo);
  });

  testWidgets('panel del instructor: menú del avión, retroceso guiado con un clic en el mapa y «que diga»', (t) async {
    t.view.physicalSize = const Size(1400, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final m = MotorTorre(const ConfigTorre(pistaEnUso: '18', semilla: 3, traficoAutomatico: false));
    final entrada = StreamController<String>();
    final enviados = <Map<String, dynamic>>[];
    String? resultado;
    void foto() => entrada.add(jsonEncode(FotoClase.de(m).aJson()));
    await t.pumpWidget(MaterialApp(
      home: InstructorScreen(
        codigoPrueba: 'ABC23',
        entradaPrueba: entrada.stream,
        enviarPrueba: (s) {
          final j = jsonDecode(s) as Map<String, dynamic>;
          enviados.add(j);
          if (j['t'] == 'orden') resultado = aplicarOrden(m, j);
        },
      ),
    ));
    Future<void> refrescar() async {
      foto();
      await t.pump(const Duration(milliseconds: 50));
    }

    final a = salidaEn(m, 'P14');
    await refrescar();
    // Por voz no hay menú de los aviones.
    expect(find.byKey(Key('menu-${a.id}')), findsNothing);
    await t.tap(find.byKey(const Key('guiadoSwitch')));
    await t.pump();
    expect(m.guiado, isTrue);
    await refrescar();
    expect(find.textContaining('Guiado: usted mueve'), findsOneWidget);

    // Menú del avión que pide retroceso.
    await t.ensureVisible(find.byKey(Key('menu-${a.id}')));
    await t.tap(find.byKey(Key('menu-${a.id}')));
    await asentar(t);
    expect(find.text('Retroceso tradicional'), findsOneWidget);
    await t.tap(find.text('Retroceso guiado: marcar hasta dónde'));
    await asentar(t);
    expect(find.textContaining('Retroceso guiado de ${a.id}'), findsOneWidget);

    // Un clic fuera del pavimento no vale; uno en el carril, sí.
    final mapa = t.getRect(find.byKey(const Key('mapaInstructor')));
    await t.tapAt(mapa.topLeft + const Offset(6, 6));
    await t.pump();
    expect(find.textContaining('fuera de la rampa'), findsOneWidget);
    expect(a.fase, Fase.enPuesto);
    // Busca en la pantalla un punto del carril detrás de P-14.
    Offset? clic;
    final c = nodo(m, 'C_P14');
    for (var x = mapa.left + 4; x < mapa.right && clic == null; x += 3) {
      for (var y = mapa.top + 60; y < mapa.bottom; y += 3) {
        // El mapa apaisado va girado: se prueba el clic y se mira qué punto mandó.
        final antes = enviados.length;
        if ((x - mapa.center.dx).abs() > 260 || (y - mapa.center.dy).abs() > 200) continue;
        await t.tapAt(Offset(x, y));
        await t.pump();
        if (enviados.length > antes && enviados.last['c'] == 'gRetroceso') {
          clic = Offset(x, y);
          break;
        }
      }
    }
    expect(clic, isNotNull);
    expect(enviados.last['modo'], 'G');
    expect(resultado, isNull);
    expect(a.fase, Fase.retrocediendo);
    expect(m.enPavimento(P((enviados.last['x'] as num).toDouble(), (enviados.last['y'] as num).toDouble())), isTrue);
    expect(c.dist(a.guia.last), lessThan(2500));
    await refrescar();
    expect(find.byKey(const Key('textoTrazo')), findsNothing);

    // «Que diga…» en inglés.
    m.tomarTransmisiones();
    await t.ensureVisible(find.byKey(Key('menu-${a.id}')));
    await t.tap(find.byKey(Key('menu-${a.id}')));
    await asentar(t);
    await t.tap(find.text('Que diga…'));
    await asentar(t);
    await t.tap(find.text('Español'));
    await asentar(t);
    await t.tap(find.byKey(const Key('frase-listoRodar')));
    await asentar(t);
    final tx = m.tomarTransmisiones().single;
    expect(tx.quien, a.id);
    expect(tx.ingles, isFalse);
    expect(tx.texto, contains('retroceso completado'));
    await entrada.close();
  });

  testWidgets('panel del instructor: rodaje guiado con puntos y «Terminar», y menú de un VFR', (t) async {
    t.view.physicalSize = const Size(1400, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final m = guiado();
    final entrada = StreamController<String>();
    final enviados = <Map<String, dynamic>>[];
    await t.pumpWidget(MaterialApp(
      home: InstructorScreen(
        codigoPrueba: 'ABC23',
        guiadoPrueba: true,
        entradaPrueba: entrada.stream,
        enviarPrueba: (s) {
          final j = jsonDecode(s) as Map<String, dynamic>;
          enviados.add(j);
          if (j['t'] == 'orden') aplicarOrden(m, j);
        },
      ),
    ));
    Future<void> refrescar() async {
      entrada.add(jsonEncode(FotoClase.de(m).aJson()));
      await t.pump(const Duration(milliseconds: 50));
    }

    final a = salidaEn(m, 'P14');
    m.retrocesoTradicional(a.id);
    hasta(m, () => a.fase == Fase.listoRodar);
    aplicarOrden(m, ordenInstructor('vfr', {'lado': 'oeste'}));
    final v = m.vfr.single;
    await refrescar();

    await t.ensureVisible(find.byKey(Key('menu-${a.id}')));
    await t.tap(find.byKey(Key('menu-${a.id}')));
    await asentar(t);
    expect(find.text('Rodaje normal al punto de espera alfa'), findsOneWidget);
    await t.tap(find.text('Rodaje guiado: marcar los puntos en el mapa'));
    await asentar(t);
    expect(find.textContaining('0 puntos'), findsOneWidget);
    // Marca puntos válidos haciendo clic cerca del centro del mapa.
    final mapa = t.getRect(find.byKey(const Key('mapaInstructor')));
    var puestos = 0;
    for (var dx = -200.0; dx <= 200 && puestos < 2; dx += 7) {
      for (var dy = -150.0; dy <= 150 && puestos < 2; dy += 7) {
        await t.tapAt(mapa.center + Offset(dx, dy));
        await t.pump();
        if (find.textContaining('${puestos + 1} punto').evaluate().isNotEmpty) puestos++;
      }
    }
    expect(puestos, 2);
    await t.tap(find.byKey(const Key('trazoTerminar')));
    await t.pump();
    expect(enviados.last['c'], 'gRodar');
    expect((enviados.last['pts'] as List).length, 4);
    expect(a.guia.length, 2);
    expect(a.fase, Fase.rodandoSalida);

    // VFR: espera visual y llamada a la torre desde su fila.
    await refrescar();
    m.tomarTransmisiones();
    await t.ensureVisible(find.byKey(Key('menu-${v.id}')));
    await t.tap(find.byKey(Key('menu-${v.id}')));
    await asentar(t);
    await t.tap(find.text('Espera visual aquí'));
    await asentar(t);
    expect(v.espera, isTrue);
    await refrescar();
    expect(find.textContaining('en espera visual'), findsOneWidget);
    await t.ensureVisible(find.byKey(Key('menu-${v.id}')));
    await t.tap(find.byKey(Key('menu-${v.id}')));
    await asentar(t);
    await t.tap(find.text('Llama a la torre (en inglés)'));
    await asentar(t);
    expect(m.tomarTransmisiones().single.texto, contains('transitioning from'));
    await t.ensureVisible(find.byKey(Key('menu-${v.id}')));
    await t.tap(find.byKey(Key('menu-${v.id}')));
    await asentar(t);
    await t.tap(find.text('Vector: marcar hacia dónde se dirige'));
    await asentar(t);
    await t.tapAt(mapa.center);
    await t.pump();
    expect(enviados.last['c'], 'vfrVector');
    expect(v.vector, isNotNull);
    expect(v.espera, isFalse);
    await entrada.close();
  });

  testWidgets('al abrir la sala se escoge el tipo de ejercicio', (t) async {
    await t.pumpWidget(const MaterialApp(home: InstructorScreen()));
    expect(find.byKey(const Key('tipoEjercicio')), findsOneWidget);
    await t.tap(find.text('Guiado por el instructor'));
    await t.pump();
    expect(find.textContaining('Usted mueve los aviones'), findsOneWidget);
  });

  testWidgets('el interruptor manda: si el turno del estudiante va distinto, se le repite la orden', (t) async {
    t.view.physicalSize = const Size(1400, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    // El estudiante ya estaba en un turno por voz; el instructor abrió la sala en guiado.
    final m = MotorTorre(const ConfigTorre(pistaEnUso: '18', semilla: 3, traficoAutomatico: false));
    final entrada = StreamController<String>();
    final enviados = <Map<String, dynamic>>[];
    await t.pumpWidget(MaterialApp(
      home: InstructorScreen(
        codigoPrueba: 'ABC23',
        guiadoPrueba: true,
        entradaPrueba: entrada.stream,
        enviarPrueba: (s) {
          final j = jsonDecode(s) as Map<String, dynamic>;
          enviados.add(j);
          if (j['t'] == 'orden') aplicarOrden(m, j);
        },
      ),
    ));
    entrada.add(jsonEncode(FotoClase.de(m).aJson()));
    await t.pump(const Duration(milliseconds: 50));
    expect(t.widget<Switch>(find.byKey(const Key('guiadoSwitch'))).value, isTrue);
    expect(m.guiado, isTrue, reason: 'el instructor repite la orden al ver la foto por voz');

    // Lo apaga: queda apagado aunque llegue una foto atrasada que diga guiado.
    final atrasada = jsonEncode(FotoClase.de(m).aJson());
    await t.tap(find.byKey(const Key('guiadoSwitch')));
    await t.pump();
    expect(m.guiado, isFalse);
    entrada.add(atrasada);
    await t.pump(const Duration(milliseconds: 50));
    expect(t.widget<Switch>(find.byKey(const Key('guiadoSwitch'))).value, isFalse);
    expect(m.guiado, isFalse);
    await entrada.close();
  });

  testWidgets('el interruptor avisa si el estudiante tiene una versión vieja', (t) async {
    t.view.physicalSize = const Size(1400, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final m = MotorTorre(const ConfigTorre(pistaEnUso: '18', semilla: 3, traficoAutomatico: false));
    final entrada = StreamController<String>();
    final enviados = <Map<String, dynamic>>[];
    await t.pumpWidget(MaterialApp(
      home: InstructorScreen(codigoPrueba: 'ABC23', entradaPrueba: entrada.stream, enviarPrueba: (s) => enviados.add(jsonDecode(s) as Map<String, dynamic>)),
    ));
    // Foto de una versión anterior al ejercicio guiado (sin el campo).
    final vieja = FotoClase.de(m).aJson()..remove('guiado')..remove('ver');
    entrada.add(jsonEncode(vieja));
    await t.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('avisoVersionVieja')), findsOneWidget);
    await t.tap(find.byKey(const Key('guiadoSwitch')));
    await t.pump();
    // El interruptor se mueve igual y explica por qué el estudiante no cambia.
    expect(t.widget<Switch>(find.byKey(const Key('guiadoSwitch'))).value, isTrue);
    expect(find.textContaining('recargue la página'), findsWidgets);
    await entrada.close();
  });

  test('la foto lleva la versión de la clase; sin ella es una versión anterior', () {
    final m = MotorTorre(const ConfigTorre(traficoAutomatico: false));
    final j = FotoClase.de(m).aJson();
    expect(FotoClase.deJson(j).version, versionClase);
    expect(FotoClase.deJson(j..remove('ver')).version, 1);
  });
}
