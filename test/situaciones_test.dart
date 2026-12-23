import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/fraseologia.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';
import 'package:mdsd_simulator/juego/torre/situaciones.dart';
import 'package:mdsd_simulator/screens/juego/torre_screen.dart';

/// Arma el ejercicio en la pista dada, da las órdenes y deja correr el reloj.
EvaluadorSituacion jugar(String pista, List<String> ordenes, {String id = 'retroceso_p14_p15'}) {
  final s = situaciones.firstWhere((x) => x.id == id);
  final m = MotorTorre(s.config(pista));
  s.preparar(m);
  final e = EvaluadorSituacion(s, pista);
  for (final o in ordenes) {
    e.registrar(m, o, m.ejecutar(o));
    for (var i = 0; i < 6; i++) {
      m.tick(0.5);
      e.tick(m, 0.5);
    }
  }
  for (var i = 0; i < 400 && !e.terminado; i++) {
    m.tick(0.5);
    e.tick(m, 0.5);
  }
  return e;
}

void main() {
  test('el ejercicio arranca con las dos salidas y sus tirillas impresas', () {
    final s = situaciones.first;
    final m = MotorTorre(s.config('18'));
    s.preparar(m);
    expect(m.avion('JBU254')?.puesto, 'P14');
    expect(m.avion('CMP242')?.puesto, 'P15');
    expect(m.tiras.where((t) => t.impresa).length, 2);
  });

  test('pista 18: primero P-14 largo y luego P-15 corto, aprueba', () {
    final e = jugar('18', [
      'jetblue 254 push back and start up approved runway 18 long push back',
      'copa 242 tránsito próximo a rodar detrás, luego del tránsito retroceso y encendido aprobado pista 18 efectúe retroceso corto',
    ]);
    expect(e.resultado?.aprobado, isTrue, reason: e.resultado?.motivo);
    expect(e.resultado!.puntaje, 100, reason: e.resultado!.motivo);
  });

  test('«make a long push» y «make a short push», sin «back», valen igual', () {
    String? retro(String fin) =>
        interpretar('JetBlue 254, pushback and startup approved, runway 18, $fin.', ['JBU254', 'CMP242']).retroceso;
    for (final f in ['make a long push', 'long push', 'make a longer push', 'make a lung push', 'make along push', 'make a long bush', 'make a long pushback', 'make a long push back']) {
      expect(retro(f), 'L', reason: f);
    }
    for (final f in ['make a short push', 'short push', 'make a short bush', 'make a short push back']) {
      expect(retro(f), 'C', reason: f);
    }
    expect(retro('facing north'), isNull);
    final e = jugar('18', [
      'JetBlue 254, pushback and startup approved, runway 18, make a long push',
      'copa 242 tránsito próximo a rodar detrás, luego del tránsito retroceso y encendido aprobado pista 18 efectúe retroceso corto',
    ]);
    expect(e.resultado!.puntaje, 100, reason: e.resultado!.motivo);
  });

  test('pista 18: el corto sin condición justo después del largo retrocede ya y choca', () {
    final e = jugar('18', [
      'jetblue 254 push back and start up approved runway 18 long push back',
      'copa 242 retroceso y encendido aprobado pista 18 efectúe retroceso corto',
    ]);
    expect(e.resultado?.aprobado, isFalse);
  });

  for (final pista in ['18', '36']) {
    test('pista $pista: corto a la vez que el largo del vecino: retroceden los dos y chocan', () {
      final s = situaciones.first;
      final m = MotorTorre(s.config(pista));
      s.preparar(m);
      final largo = pista == '18' ? 'jetblue 254' : 'copa 242';
      final corto = pista == '18' ? 'copa 242' : 'jetblue 254';
      final orden = {
        'jetblue 254 L': 'jetblue 254 push back and start up approved runway $pista long push back',
        'jetblue 254 C': 'jetblue 254 push back and start up approved runway $pista short push back, traffic boeing 738 pushing back close to your position',
        'copa 242 L': 'copa 242 retroceso y encendido aprobado pista $pista efectúe retroceso largo',
        'copa 242 C': 'copa 242 retroceso y encendido aprobado pista $pista efectúe retroceso corto, tránsito boeing 738 retrocediendo cerca de su posición',
      };
      m.ejecutar(orden['$largo L']!);
      m.tick(1);
      m.ejecutar(orden['$corto C']!);
      expect(m.avion('JBU254')!.fase, Fase.retrocediendo);
      expect(m.avion('CMP242')!.fase, Fase.retrocediendo);
      for (var i = 0; i < 400 && !m.terminado; i++) {
        m.tick(0.5);
      }
      expect(m.motivoFin, contains('Choque'));
    });
  }

  test('pista 18: el largo de P-15 pasa por detrás de P-14, el corto de P-14 sigue siendo falta', () {
    final s = situaciones.first;
    final m = MotorTorre(s.config('18'));
    s.preparar(m);
    m.ejecutar('copa 242 retroceso y encendido aprobado pista 18 efectúe retroceso largo');
    m.tick(1);
    m.ejecutar('jetblue 254 push back and start up approved runway 18 short push back');
    expect(m.faltas, 1);
  });

  /// P-14 y P-16 (con P-15 vacío en medio) retroceden con las órdenes dadas.
  MotorTorre p14p16(String pista, String l1, String l2) {
    final m = MotorTorre(situaciones.first.config(pista));
    m.crearSalida(aerolinea: aerolineaPorCodigo('JBU')!, puesto: 'P14', id: 'JBU254');
    m.crearSalida(aerolinea: aerolineaPorCodigo('CMP')!, puesto: 'P16', id: 'CMP242');
    // JetBlue opera en inglés: hablarle en español sería falta.
    final l1En = l1.replaceAll(' efectúe retroceso corto', ' short push back').replaceAll(' efectúe retroceso largo', ' long push back');
    m.ejecutar('jetblue 254 push back and start up approved runway $pista$l1En');
    m.tick(1);
    m.ejecutar('copa 242 retroceso y encendido aprobado pista $pista$l2');
    return m;
  }

  for (final pista in ['18', '36']) {
    for (final (l1, l2) in [('', ''), (' efectúe retroceso corto', ' efectúe retroceso corto'), ('', ' efectúe retroceso corto')]) {
      test('pista $pista: P-14 y P-16 retroceden a la vez sin condición [$l1|$l2]', () {
        final m = p14p16(pista, l1, l2);
        expect(m.faltas, 0, reason: m.ultimoError);
        expect(m.avion('CMP242')!.fase, Fase.retrocediendo);
        for (var i = 0; i < 400; i++) {
          m.tick(0.5);
        }
        expect(m.terminado, isFalse, reason: m.motivoFin);
        expect(m.avion('JBU254')!.fase, Fase.listoRodar);
        expect(m.avion('CMP242')!.fase, Fase.listoRodar);
      });
    }
  }

  test('pista 18: P-16 largo pasaría por donde termina P-14, es falta', () {
    expect(p14p16('18', '', ' efectúe retroceso largo').faltas, 1);
  });

  test('pista 36: P-14 largo pasa por detrás de P-16, el retroceso de P-16 es falta', () {
    expect(p14p16('36', ' efectúe retroceso largo', '').faltas, 1);
  });

  test('«after the second traffic»: el UPS de C-13 espera a que pase también el segundo', () {
    final m = MotorTorre(situaciones.first.config('18'));
    m.crearSalida(aerolinea: aerolineaPorCodigo('UPS')!, puesto: 'C13', id: 'UPS2448');
    m.crearSalida(aerolinea: aerolineaPorCodigo('CMP')!, puesto: 'C10', id: 'CMP820');
    m.crearSalida(aerolinea: aerolineaPorCodigo('AVA')!, puesto: 'C5', id: 'AVA629');
    m.ejecutar('copa 820 retroceso y encendido aprobado pista 18');
    m.ejecutar('avianca 629 retroceso y encendido aprobado pista 18');
    for (var i = 0; i < 200; i++) {
      m.tick(0.5);
    }
    m.ejecutar('copa 820 ruede al punto de espera alfa pista 18');
    for (var i = 0; i < 10; i++) {
      m.tick(0.5);
    }
    m.ejecutar('avianca 629 ruede al punto de espera alfa pista 18');
    for (var i = 0; i < 10; i++) {
      m.tick(0.5);
    }
    m.ejecutar('UPS 2448 traffic Copa 820 taxiing behind your position, additional traffic Avianca 629 about to taxi behind your '
        'position, after the second traffic pushback and start up approved runway 18');
    expect(m.faltas, 0, reason: m.ultimoError);
    final u = m.avion('UPS2448')!, a = m.avion('AVA629')!;
    for (var i = 0; i < 600 && u.fase == Fase.enPuesto; i++) {
      m.tick(0.5);
    }
    expect(u.fase, Fase.retrocediendo);
    // Avianca (el segundo) ya pasó C-13 rumbo a alfa: está más al norte.
    expect(a.pos.y, greaterThan(1143));
    expect(m.terminado, isFalse, reason: m.motivoFin);
  });

  test('«second» y «third» cuentan los tránsitos en inglés', () {
    expect(interpretar('ups 2448 after the second traffic pushback and start up approved', ['UPS2448']).trasTransitos, 2);
    expect(interpretar('ups 2448 after the third traffic pushback and start up approved', ['UPS2448']).trasTransitos, 3);
  });

  test('desglose: explica los puntos que faltan', () {
    final s = situaciones.first;
    final m = MotorTorre(s.config('18'));
    s.preparar(m);
    final e = EvaluadorSituacion(s, '18');
    e.registrar(m, 'bla bla', m.ejecutar('bla bla'));
    for (var i = 0; i < 90; i++) {
      m.tick(0.5);
      e.tick(m, 0.5); // 45 s sin hacer nada: −5 por tiempo
    }
    for (final o in [
      'jetblue 254 push back and start up approved runway 18 long push back',
      'copa 242 tránsito próximo a rodar detrás, luego del tránsito retroceso y encendido aprobado pista 18 efectúe retroceso corto',
    ]) {
      e.registrar(m, o, m.ejecutar(o));
    }
    for (var i = 0; i < 20 && !e.terminado; i++) {
      m.tick(0.5);
      e.tick(m, 0.5);
    }
    final r = e.resultado!;
    expect(r.aprobado, isTrue);
    expect(r.puntaje, 90);
    expect(r.desglose[0], startsWith('Tiempo: 45 s (−5)'));
    expect(r.desglose[1], 'Frases no entendidas o rechazadas: 1 (−5)');
    expect(r.desglose[2], 'Faltas: 0');
  });

  test('la pista sale al azar: aparecen las dos', () {
    final s = situaciones.first;
    final vistas = {for (var i = 0; i < 40; i++) s.pistaAlAzar()};
    expect(vistas, {'18', '36'});
  });

  test('pista 36: primero P-15 largo y luego P-14 corto, aprueba', () {
    final e = jugar('36', [
      'copa 242 retroceso y encendido aprobado pista 36 efectúe retroceso largo',
      'jetblue 254 traffic about to taxi behind your position, after the traffic push back and start up approved runway 36 short push back',
    ]);
    expect(e.resultado?.aprobado, isTrue, reason: e.resultado?.motivo);
    expect(e.resultado!.puntaje, 100, reason: e.resultado!.motivo);
  });

  test('orden al revés: falla en la primera orden', () {
    final e = jugar('18', ['copa 242 retroceso y encendido aprobado pista 18 efectúe retroceso corto']);
    expect(e.resultado?.aprobado, isFalse);
    expect(e.resultado!.motivo, contains('JetBlue 254'));
  });

  test('largo y corto cambiados: falla', () {
    final e = jugar('18', ['jetblue 254 push back and start up approved runway 18 short push back']);
    expect(e.resultado?.aprobado, isFalse);
    expect(e.resultado!.motivo, contains('largo'));
  });

  test('sin órdenes: se acaba el tiempo', () {
    final e = jugar('36', []);
    expect(e.resultado?.aprobado, isFalse);
    expect(e.resultado!.motivo, 'Se acabó el tiempo.');
  });

  testWidgets('botón bajar: las tiras bajan con un movimiento suave', (t) async {
    TorreScreen.sonidosActivos = false;
    TorreScreen.servidorOps = '';
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: TorreScreen()));
    await t.tap(find.byKey(const Key('modo_situaciones')));
    await t.pump();
    await t.ensureVisible(find.byKey(const Key('situacion_retroceso_p14_p15')));
    await t.tap(find.byKey(const Key('situacion_retroceso_p14_p15')));
    await t.pump(const Duration(milliseconds: 100));
    final tira = find.text('JBU 254').first;
    final antes = t.getTopLeft(tira).dy;
    await t.tap(find.byKey(const Key('bajarSalidas')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    final medio = t.getTopLeft(tira).dy;
    await t.pump(const Duration(milliseconds: 600));
    final despues = t.getTopLeft(tira).dy;
    // Baja (más abajo en pantalla) y a mitad de camino está entre las dos.
    expect(despues, greaterThan(antes));
    expect(medio, greaterThan(antes));
    expect(medio, lessThan(despues));
    expect(t.takeException(), isNull);
  });

  testWidgets('pantalla: análisis, órdenes por escrito y resultado', (t) async {
    TorreScreen.sonidosActivos = false;
    TorreScreen.servidorOps = '';
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: TorreScreen()));
    await t.tap(find.byKey(const Key('modo_situaciones')));
    await t.pump();
    await t.ensureVisible(find.byKey(const Key('situacion_retroceso_p14_p15')));
    await t.tap(find.byKey(const Key('situacion_retroceso_p14_p15')));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('analisisSituacion')), findsOneWidget);
    // Durante el análisis no se aceptan órdenes.
    await t.enterText(find.byKey(const Key('orden')), 'jetblue 254 push back approved');
    await t.tap(find.byKey(const Key('enviar')));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Retroceso y encendido aprobado'), findsNothing);
    final pista = RegExp(r'Pista en uso (\d\d)').firstMatch(t.widget<Text>(find.descendant(of: find.byKey(const Key('analisisSituacion')), matching: find.textContaining('Pista en uso'))).data!)!.group(1)!;
    await t.tap(find.byKey(const Key('empezarSituacion')));
    await t.pump(const Duration(milliseconds: 100));
    final primero = pista == '18' ? 'jetblue 254' : 'copa 242';
    final segundo = pista == '18' ? 'copa 242' : 'jetblue 254';
    // JetBlue en inglés, Copa en español.
    final largo = primero == 'jetblue 254'
        ? 'jetblue 254 push back and start up approved runway $pista long push back'
        : 'copa 242 retroceso y encendido aprobado pista $pista efectúe retroceso largo';
    final corto = segundo == 'jetblue 254'
        ? 'jetblue 254 traffic about to taxi behind your position, after the traffic push back and start up approved runway $pista short push back'
        : 'copa 242 tránsito próximo a rodar detrás, luego del tránsito retroceso y encendido aprobado pista $pista efectúe retroceso corto';
    for (final o in [largo, corto]) {
      await t.enterText(find.byKey(const Key('orden')), o);
      await t.tap(find.byKey(const Key('enviar')));
      await t.pump(const Duration(milliseconds: 100));
    }
    for (var i = 0; i < 120 && find.byKey(const Key('resultadoSituacion')).evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('Aprobado'), findsOneWidget);
    expect(find.byKey(const Key('desglosePuntaje')), findsOneWidget);
    await t.tap(find.text('Menú'));
    await t.pumpAndSettle();
    expect(find.text('Torre MDSD'), findsOneWidget);
  });

  group('final_espera_alfa', () {
    final s = situaciones.firstWhere((x) => x.id == 'final_espera_alfa');
    EvaluadorSituacion jugarFinal(List<String> ordenes) => jugar('18', ordenes, id: 'final_espera_alfa');
    const aprox = 'jetblue 254 continue approach runway 18';
    const despegue = 'united 241 runway 18 cleared for takeoff wind calm';
    const rodaje = 'avianca 119 ruede al punto de espera alfa pista 18 vía alfa';
    const retroceso = 'copa 242 retroceso y encendido aprobado pista 18';

    test('la escena: final a 10 NM, alfa, retrocedido en P-16 y L-1 pidiendo retroceso', () {
      expect(s.pistas, ['18']);
      final m = MotorTorre(s.config('18'));
      s.preparar(m);
      expect(m.avion('JBU254')!.fase, Fase.enFinal);
      expect(m.avion('JBU254')!.distFinal, closeTo(10 * nm, 1));
      expect(m.avion('UAL241')!.fase, Fase.puntoEspera);
      expect(m.avion('UAL241')!.nodoActual, 'A_H');
      expect(m.avion('AVA119')!.fase, Fase.listoRodar);
      expect(m.avion('AVA119')!.puesto, 'P16');
      expect(m.avion('CMP242')!.fase, Fase.enPuesto);
      expect(m.avion('CMP242')!.puesto, 'L1');
      expect(m.tiras.where((t) => t.impresa).length, 4);
      expect(m.faltas, 0);
      expect(m.puntos, 0);
      // En la radio solo quedan los que llaman ahora: L-1 y el de final.
      final radio = m.tomarTransmisiones().map((t) => t.quien).toList();
      expect(radio, containsAll(['CMP242', 'JBU254']));
      expect(radio, isNot(contains('UAL241')));
      expect(radio, isNot(contains('AVA119')));
    });

    test('orden correcto, primero continuar aproximación: aprueba', () {
      final e = jugarFinal([aprox, despegue, rodaje, retroceso]);
      expect(e.resultado?.aprobado, isTrue, reason: e.resultado?.motivo);
      expect(e.resultado!.puntaje, 100, reason: e.resultado!.desglose.join(' / '));
    });

    test('orden correcto, primero el despegue: también aprueba', () {
      final e = jugarFinal([despegue, aprox, rodaje, retroceso]);
      expect(e.resultado?.aprobado, isTrue, reason: e.resultado?.motivo);
      expect(e.resultado!.puntaje, 100, reason: e.resultado!.desglose.join(' / '));
    });

    test('con «confirm ready for departure» antes y la autorización de aterrizaje después: aprueba', () {
      final e = jugarFinal([
        'united 241 confirm, ready for departure? traffic 10 miles final',
        aprox,
        despegue,
        rodaje,
        'jetblue 254 runway 18 cleared to land wind calm',
        retroceso,
      ]);
      expect(e.resultado?.aprobado, isTrue, reason: e.resultado?.motivo);
      expect(e.resultado!.puntaje, 100, reason: e.resultado!.desglose.join(' / '));
    });

    test('orden incorrecto: el rodaje antes del despegue falla', () {
      final e = jugarFinal([aprox, rodaje]);
      expect(e.resultado?.aprobado, isFalse);
      expect(e.resultado!.motivo, contains('United 241 (despegue)'));
    });

    test('orden incorrecto: el retroceso de L-1 antes del rodaje de P-16 falla', () {
      final e = jugarFinal([despegue, aprox, retroceso]);
      expect(e.resultado?.aprobado, isFalse);
      expect(e.resultado!.motivo, contains('Avianca 119 (rodaje al punto de espera alfa vía alfa)'));
    });

    test('orden incorrecto: empezar por el rodaje falla y nombra los dos primeros', () {
      final e = jugarFinal([rodaje]);
      expect(e.resultado?.aprobado, isFalse);
      expect(e.resultado!.motivo, contains('JetBlue 254 (continuar aproximación) o United 241 (despegue)'));
    });

    test('instrucción equivocada: autorizar el aterrizaje en vez de continuar la aproximación falla', () {
      final e = jugarFinal(['jetblue 254 runway 18 cleared to land wind calm']);
      expect(e.resultado?.aprobado, isFalse);
      expect(e.resultado!.motivo, 'JetBlue 254 debía recibir continuar aproximación, no autorización de aterrizaje.');
    });

    test('instrucción equivocada: alinear y mantener en vez de despegar falla', () {
      final e = jugarFinal([aprox, 'united 241 line up and wait runway 18']);
      expect(e.resultado?.aprobado, isFalse);
      expect(e.resultado!.motivo, contains('debía recibir despegue'));
    });

    test('variante incorrecta: rodaje de P-16 por charlie falla', () {
      final e = jugarFinal([aprox, despegue, 'avianca 119 ruede al punto de espera alfa pista 18 vía charlie']);
      expect(e.resultado?.aprobado, isFalse);
      expect(e.resultado!.motivo, contains('alfa vía alfa'));
      expect(e.resultado!.motivo, contains('charlie'));
    });

    for (final v in ['largo', 'corto']) {
      test('variante incorrecta: retroceso $v en L-1 falla (debe ser normal)', () {
        final e = jugarFinal([aprox, despegue, rodaje, 'copa 242 retroceso y encendido aprobado pista 18 efectúe retroceso $v']);
        expect(e.resultado?.aprobado, isFalse);
        expect(e.resultado!.motivo, 'Copa 242 debía hacer retroceso normal (ni largo ni corto), no $v.');
      });
    }

    test('cada aerolínea habla solo su idioma: el micrófono la escucha en el suyo', () {
      final m = MotorTorre(s.config('18'));
      s.preparar(m);
      expect(m.inglesPara('jetblue 254 continue', siempre: true), isTrue);
      expect(m.inglesPara('united 241 confirm', siempre: true), isTrue);
      expect(m.inglesPara('copa 242 retroceso', siempre: true), isFalse);
      expect(m.inglesPara('avianca 119 ruede', siempre: true), isFalse);
    });

    test('«ready for departure?» y luego «cleared for takeoff»: despega sin hablar del tránsito', () {
      final m = MotorTorre(s.config('18'));
      s.preparar(m);
      m.tomarTransmisiones();
      m.ejecutar('united 241 confirm, ready for departure? traffic 10 miles final');
      m.tick(1);
      m.tomarTransmisiones();
      expect(m.ejecutar('united 241 runway 18 cleared for takeoff'), isTrue);
      expect(m.ultimaAccion, Accion.despegar);
      final dicho = m.tomarTransmisiones().where((t) => t.quien == 'UAL241').map((t) => t.texto).toList();
      expect(dicho, ['Runway 18 cleared for takeoff, United 241.']);
      expect(m.faltas, 0);
    });

    test('Dominican no entiende español: falta y no cumple', () {
      final m = MotorTorre(s.config('18'));
      s.preparar(m);
      m.tomarTransmisiones();
      m.ejecutar('united 241 pista 18 autorizado a despegar');
      expect(m.faltas, 1);
      expect(m.avion('UAL241')!.fase, Fase.puntoEspera);
      final dicho = m.tomarTransmisiones().where((t) => t.quien == 'UAL241').map((t) => t.texto).join(' ');
      expect(dicho, contains('Request instructions in English'));
    });

    test('Haiku no puede convertir la pregunta de «listo» en «¿tránsito a la vista?»', () {
      expect(inventaVista('united 241 confirm ready for the partir traffic 10 miles final', 'United 241, ¿tiene el tránsito en final a la vista?'), isTrue);
      expect(inventaVista('united 241 runway 18 clear for take of', 'United 241, do you have traffic on final in sight?'), isTrue);
      expect(inventaVista('united 241 confirm traffic on short final in site', 'United 241, do you have traffic on final in sight?'), isFalse);
      expect(inventaVista('copa 242 tiene el tránsito en final a la vista', 'Copa 242, ¿tiene el tránsito en final a la vista?'), isFalse);
      expect(inventaVista('united 241 runway 18 clear for take of', 'United 241 runway 18 cleared for takeoff'), isFalse);
    });

    test('«confirm ready for departure»: el piloto contesta y no despega', () {
      final m = MotorTorre(s.config('18'));
      s.preparar(m);
      m.tomarTransmisiones();
      expect(m.ejecutar('united 241 confirm, ready for departure? traffic 10 miles final'), isTrue);
      expect(m.ultimaAccion, Accion.listoDespegue);
      final dicho = m.tomarTransmisiones().where((t) => t.quien == 'UAL241').map((t) => t.texto).toList();
      expect(dicho, ['Ready for departure, United 241.']);
      for (var i = 0; i < 20; i++) {
        m.tick(0.5);
      }
      expect(m.avion('UAL241')!.fase, Fase.puntoEspera);
    });
  });

  group('fraseología: ¿listo para despegue?', () {
    for (final f in [
      'all191 confirm, ready for departure? traffic 10 miles final',
      'JBU191 confirm ready for departure traffic 7 miles on final',
      'JBU191 ready for departure? traffic on final',
      'JBU191 confirme listo para despegue, tránsito a 10 millas en final',
      'JBU191 confirme listos para la salida',
    ]) {
      test(f, () {
        final o = interpretar(f, const ['JBU191']);
        expect(o.tiene(Clave.listoDespegue), isTrue);
        expect(o.tiene(Clave.despegar), isFalse);
      });
    }
    test('«cleared for takeoff» sigue siendo despegue', () {
      final o = interpretar('JBU191 runway 18 cleared for takeoff', const ['JBU191']);
      expect(o.tiene(Clave.despegar), isTrue);
      expect(o.tiene(Clave.listoDespegue), isFalse);
    });
  });

  group('retroceso tras el segundo tránsito', () {
    final s = situaciones.firstWhere((x) => x.id == 'retroceso_segundo_transito');
    const buena = 'UPS 2448 traffic Copa 820 taxiing behind your position, additional traffic Avianca 629 about to taxi '
        'behind your position, after the second traffic pushback and start up approved runway 18';

    (MotorTorre, EvaluadorSituacion) armar() {
      final m = MotorTorre(s.config('18'));
      s.preparar(m);
      return (m, EvaluadorSituacion(s, '18'));
    }

    void correr(MotorTorre m, EvaluadorSituacion e, [int pasos = 400]) {
      for (var i = 0; i < pasos && !e.terminado; i++) {
        m.tick(0.5);
        e.tick(m, 0.5);
      }
    }

    test('arranca con el UPS estacionado y los dos ya rodando cerca', () {
      final (m, _) = armar();
      expect(m.avion('UPS2448')!.fase, Fase.enPuesto);
      for (final id in ['CMP820', 'AVA629']) {
        final a = m.avion(id)!;
        expect(a.fase, Fase.rodandoSalida, reason: id);
        expect(a.vel, greaterThan(0), reason: id);
        expect(a.pos.y, lessThan(1143), reason: '$id todavía no pasó C-13');
      }
      expect(m.faltas, 0);
      expect(m.puntos, 0);
    });

    test('con la condición del segundo tránsito aprueba, y el UPS espera al segundo', () {
      final (m, e) = armar();
      correr(m, e, 10);
      e.registrar(m, buena, m.ejecutar(buena));
      correr(m, e);
      expect(e.resultado?.aprobado, isTrue, reason: e.resultado?.motivo);
      expect(e.resultado!.puntaje, 100, reason: e.resultado!.desglose.join(' / '));
      final u = m.avion('UPS2448')!, a = m.avion('AVA629')!;
      for (var i = 0; i < 600 && u.fase == Fase.enPuesto; i++) {
        m.tick(0.5);
      }
      expect(u.fase, Fase.retrocediendo);
      expect(a.pos.y, greaterThan(1143));
      expect(m.terminado, isFalse, reason: m.motivoFin);
    });

    test('con los tipos de avión en vez de los indicativos también vale', () {
      final (m, e) = armar();
      const o = 'UPS 2448 traffic Boeing 737 taxiing behind your position, additional traffic Airbus 320 about to taxi behind '
          'your position, after the second traffic pushback and start up approved runway 18';
      e.registrar(m, o, m.ejecutar(o));
      correr(m, e);
      expect(e.resultado?.aprobado, isTrue, reason: e.resultado?.motivo);
    });

    test('«after the traffic» (solo el primero) falla', () {
      final (m, e) = armar();
      const o = 'UPS 2448 traffic Copa 820 taxiing behind your position, after the traffic pushback and start up approved runway 18';
      e.registrar(m, o, m.ejecutar(o));
      correr(m, e);
      expect(e.resultado?.aprobado, isFalse);
      expect(e.resultado!.motivo, contains('después del segundo tránsito'));
    });

    test('retroceso sin condición falla', () {
      final (m, e) = armar();
      const o = 'UPS 2448 pushback and start up approved runway 18';
      e.registrar(m, o, m.ejecutar(o));
      correr(m, e);
      expect(e.resultado?.aprobado, isFalse);
    });

    test('sin orden: falla recién cuando pasa también el segundo', () {
      final (m, e) = armar();
      correr(m, e);
      expect(e.resultado?.aprobado, isFalse);
      expect(e.resultado!.motivo, contains('Los dos tránsitos ya pasaron'));
      expect(m.avion('AVA629')!.pos.y, greaterThan(1143));
      expect(e.tiempo, greaterThan(30));
    });

    /// Deja correr hasta que Copa pasó C-13 y Avianca todavía no.
    void hastaQuePaseCopa(MotorTorre m, EvaluadorSituacion e) {
      for (var i = 0; i < 400 && m.avion('CMP820')!.pos.y <= 1143; i++) {
        m.tick(0.5);
        e.tick(m, 0.5);
      }
      expect(e.terminado, isFalse);
      expect(m.avion('AVA629')!.pos.y, lessThan(1143));
    }

    test('ya pasó Copa: queda uno, «after the traffic» vale', () {
      final (m, e) = armar();
      hastaQuePaseCopa(m, e);
      const o = 'UPS 2448 traffic Avianca 629 taxiing behind your position, after the traffic pushback and start up approved runway 18';
      e.registrar(m, o, m.ejecutar(o));
      correr(m, e);
      expect(e.resultado?.aprobado, isTrue, reason: e.resultado?.motivo);
    });

    test('ya pasó Copa: «after the second traffic» ya no vale', () {
      final (m, e) = armar();
      hastaQuePaseCopa(m, e);
      e.registrar(m, buena, m.ejecutar(buena));
      correr(m, e);
      expect(e.resultado?.aprobado, isFalse);
      expect(e.resultado!.motivo, contains('después del tránsito'));
    });
  });
}
