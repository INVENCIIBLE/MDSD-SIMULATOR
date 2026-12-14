import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';
import 'package:mdsd_simulator/juego/torre/situaciones.dart';
import 'package:mdsd_simulator/screens/juego/torre_screen.dart';

/// Arma el ejercicio en la pista dada, da las órdenes y deja correr el reloj.
EvaluadorSituacion jugar(String pista, List<String> ordenes) {
  final s = situaciones.first;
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
      'jetblue 254 retroceso y encendido aprobado pista 18 efectúe retroceso largo',
      'copa 242 tránsito próximo a rodar detrás, luego del tránsito retroceso y encendido aprobado pista 18 efectúe retroceso corto',
    ]);
    expect(e.resultado?.aprobado, isTrue, reason: e.resultado?.motivo);
    expect(e.resultado!.puntaje, 100, reason: e.resultado!.motivo);
  });

  test('pista 18: orden correcto y el corto sin condición también vale', () {
    final e = jugar('18', [
      'jetblue 254 retroceso y encendido aprobado pista 18 efectúe retroceso largo',
      'copa 242 retroceso y encendido aprobado pista 18 efectúe retroceso corto',
    ]);
    expect(e.resultado?.aprobado, isTrue);
    expect(e.resultado!.puntaje, 100, reason: e.resultado!.desglose.join(' / '));
  });

  for (final pista in ['18', '36']) {
    test('pista $pista: corto a la vez que el largo del vecino, sin falta ni choque', () {
      final s = situaciones.first;
      final m = MotorTorre(s.config(pista));
      s.preparar(m);
      final largo = pista == '18' ? 'jetblue 254' : 'copa 242';
      final corto = pista == '18' ? 'copa 242' : 'jetblue 254';
      m.ejecutar('$largo retroceso y encendido aprobado pista $pista efectúe retroceso largo');
      m.tick(1);
      m.ejecutar('$corto retroceso y encendido aprobado pista $pista efectúe retroceso corto, tránsito boeing 738 retrocediendo cerca de su posición');
      expect(m.faltas, 0, reason: m.ultimoError);
      for (var i = 0; i < 400; i++) {
        m.tick(0.5);
      }
      expect(m.terminado, isFalse, reason: m.motivoFin);
      expect(m.avion('JBU254')!.fase, Fase.listoRodar);
      expect(m.avion('CMP242')!.fase, Fase.listoRodar);
    });
  }

  test('pista 18: el largo de P-15 pasa por detrás de P-14, el corto de P-14 sigue siendo falta', () {
    final s = situaciones.first;
    final m = MotorTorre(s.config('18'));
    s.preparar(m);
    m.ejecutar('copa 242 retroceso y encendido aprobado pista 18 efectúe retroceso largo');
    m.tick(1);
    m.ejecutar('jetblue 254 retroceso y encendido aprobado pista 18 efectúe retroceso corto');
    expect(m.faltas, 1);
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
      'jetblue 254 retroceso y encendido aprobado pista 18 efectúe retroceso largo',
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
      'jetblue 254 tránsito próximo a rodar detrás, luego del tránsito retroceso y encendido aprobado pista 36 efectúe retroceso corto',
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
    final e = jugar('18', ['jetblue 254 retroceso y encendido aprobado pista 18 efectúe retroceso corto']);
    expect(e.resultado?.aprobado, isFalse);
    expect(e.resultado!.motivo, contains('largo'));
  });

  test('sin órdenes: se acaba el tiempo', () {
    final e = jugar('36', []);
    expect(e.resultado?.aprobado, isFalse);
    expect(e.resultado!.motivo, 'Se acabó el tiempo.');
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
    await t.tap(find.byKey(const Key('situacion_retroceso_p14_p15')));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('analisisSituacion')), findsOneWidget);
    // Durante el análisis no se aceptan órdenes.
    await t.enterText(find.byKey(const Key('orden')), 'jetblue 254 retroceso aprobado');
    await t.tap(find.byKey(const Key('enviar')));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Retroceso y encendido aprobado'), findsNothing);
    final pista = RegExp(r'Pista en uso (\d\d)').firstMatch(t.widget<Text>(find.descendant(of: find.byKey(const Key('analisisSituacion')), matching: find.textContaining('Pista en uso'))).data!)!.group(1)!;
    await t.tap(find.byKey(const Key('empezarSituacion')));
    await t.pump(const Duration(milliseconds: 100));
    final primero = pista == '18' ? 'jetblue 254' : 'copa 242';
    final segundo = pista == '18' ? 'copa 242' : 'jetblue 254';
    for (final o in [
      '$primero retroceso y encendido aprobado pista $pista efectúe retroceso largo',
      '$segundo tránsito próximo a rodar detrás, luego del tránsito retroceso y encendido aprobado pista $pista efectúe retroceso corto',
    ]) {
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
}
