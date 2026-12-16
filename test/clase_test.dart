// Clase con instructor: órdenes del instructor en el motor, foto del turno y
// panel del instructor conectado a un motor de prueba.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/clase.dart';
import 'package:mdsd_simulator/juego/torre/fraseologia.dart';
import 'package:mdsd_simulator/juego/torre/mdsd_datos.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';
import 'package:mdsd_simulator/juego/torre/operaciones.dart';
import 'package:mdsd_simulator/screens/juego/torre_screen.dart';
import 'package:mdsd_simulator/services/sala/sala_tipos.dart';

MotorTorre turnoClase() => MotorTorre(const ConfigTorre(idiomaPorAerolinea: false, pistaEnUso: '18', semilla: 3, traficoAutomatico: false));

void main() {
  test('el turno de clase empieza vacío', () {
    final m = turnoClase();
    expect(m.aviones, isEmpty);
    m.tick(120);
    expect(m.aviones, isEmpty);
  });

  test('llegada sin puesto: Operaciones dice que aún no tiene, y luego la da', () {
    final m = turnoClase();
    final r = aplicarOrden(m, ordenInstructor('llegada', {'aerolinea': 'DWI', 'millas': 8, 'puesto': ''}));
    expect(r, contains('sin puesto'));
    final a = m.aviones.single;
    expect(a.esLlegada, isTrue);
    expect(a.puesto, isEmpty);
    expect(a.distFinal, closeTo(8 * nm, 1));
    // Llama en final enseguida (está dentro de 15 NM).
    expect(m.tomarTransmisiones().any((t) => t.quien == a.id && t.texto.contains('en final')), isTrue);
    final nombre = indicativoEscrito(a.id);
    final sin = Operaciones.respaldo('posición $nombre', m);
    expect(sin.texto, contains('aún no tiene posición asignada'));
    m.revelarPuesto(a.id);
    expect(m.puestoConocido(a), isFalse);
    // Decir una posición antes de que exista no rompe nada.
    for (var i = 0; i < 2000 && !(a.fase == Fase.enPista && a.sPista >= a.pista.sOrdenGiro); i++) {
      if (i == 4) m.ejecutar('$nombre, pista 18, autorizado a aterrizar');
      m.tick(0.5);
    }
    m.ejecutar('$nombre, efectúe giro de 180 en foxtrot, abandone pista vía delta, a posición papa 13');
    expect(m.ultimoError, contains('aún no tiene posición'));
    // El instructor la asigna.
    expect(aplicarOrden(m, ordenInstructor('puesto', {'id': a.id, 'puesto': 'P13'})), contains('P-13'));
    expect(a.puesto, 'P13');
    final con = Operaciones.respaldo('posición $nombre', m);
    expect(con.texto, contains('posición P-13'));
  });

  test('VFR del este y del oeste en clase: el instructor los pone y los enciende', () {
    final m = turnoClase();
    expect(m.vfrAutomatico, isFalse);
    m.tick(600);
    expect(m.vfr, isEmpty);
    expect(aplicarOrden(m, ordenInstructor('vfr', {'lado': 'oeste'})), contains('desde el oeste'));
    expect(aplicarOrden(m, ordenInstructor('vfr', {'lado': 'este'})), contains('desde el este'));
    expect(m.vfr.map((v) => v.desdeOeste), [true, false]);
    // La foto los lleva y el espejo del instructor los pinta.
    final f = FotoClase.deJson(jsonDecode(jsonEncode(FotoClase.de(m).aJson())) as Map<String, dynamic>);
    expect(f.vfr.length, 2);
    final espejo = MotorTorre(const ConfigTorre(idiomaPorAerolinea: false, traficoAutomatico: false));
    f.aplicar(espejo);
    expect(espejo.vfr.map((v) => v.id), m.vfr.map((v) => v.id));
    expect(espejo.vfr.first.pos.x, closeTo(m.vfr.first.pos.x, 1));
    // Automáticos.
    final n = turnoClase();
    expect(aplicarOrden(n, ordenInstructor('vfrAuto', {'v': true})), contains('encendidos'));
    expect(FotoClase.de(n).vfrAutomatico, isTrue);
    for (var i = 0; i < 240 && n.vfr.isEmpty; i++) {
      n.tick(1);
    }
    expect(n.vfr, isNotEmpty);
    aplicarOrden(n, ordenInstructor('vfrAuto', {'v': false}));
    expect(n.vfrAutomatico, isFalse);
  });

  test('ocupar, vaciar, llenar y pedir salida', () {
    final m = turnoClase();
    expect(aplicarOrden(m, ordenInstructor('ocupar', {'puesto': 'P15'})), isNull);
    expect(m.puestoOcupado('P15'), isTrue);
    expect(aplicarOrden(m, ordenInstructor('ocupar', {'puesto': 'P15'})), contains('no está libre'));
    aplicarOrden(m, ordenInstructor('vaciar', {'puesto': 'P15'}));
    m.tick(0.25);
    expect(m.puestoOcupado('P15'), isFalse);
    aplicarOrden(m, ordenInstructor('llenarTodo', {'grupo': 'terminal'}));
    for (final p in mdsdPuestosTerminal) {
      expect(m.puestoOcupado(p), isTrue, reason: p);
    }
    expect(m.puestoOcupado('C1'), isFalse);
    // En el aire se le puede dar una posición ocupada, pero no la de otra llegada.
    final llega = m.ponerEnFinal(aerolinea: aerolineaPorCodigo('JBU'), puesto: 'P13');
    expect(llega, isNotNull);
    expect(llega!.puesto, 'P13');
    expect(m.ponerEnFinal(aerolinea: aerolineaPorCodigo('JBU'), puesto: 'P13'), isNull);
    expect(m.asignarPuesto(llega.id, 'P14'), isNull, reason: 'P-14 está ocupada, pero la llegada está en el aire');
    expect(m.puestoOcupado('P14'), isTrue);
    final quieto = m.aviones.firstWhere((a) => a.puesto == 'L4');
    final r = aplicarOrden(m, ordenInstructor('salida', {'id': quieto.id}));
    expect(r, contains('pide retroceso en L-4'));
    m.tick(0.25);
    final sale = m.aviones.firstWhere((a) => a.puesto == 'L4' && !a.fuera);
    expect(sale.fase, Fase.enPuesto);
    expect(m.tomarTransmisiones().any((t) => t.texto.contains('listos para retroceso')), isTrue);
    aplicarOrden(m, ordenInstructor('vaciarTodo'));
    m.tick(0.25);
    // Queda solo el que pidió salida.
    expect(m.aviones.where((a) => !a.fuera && !a.esLlegada).map((a) => a.puesto), ['L4']);
    expect(m.puestoComprometido('P14'), isTrue, reason: 'vaciar no le quita el puesto a la llegada');
  });

  test('la foto llega igual al motor espejo del instructor', () {
    final m = turnoClase();
    aplicarOrden(m, ordenInstructor('llenarTodo', {'grupo': 'carga'}));
    aplicarOrden(m, ordenInstructor('llegada', {'aerolinea': 'AAL', 'millas': 25, 'puesto': null}));
    m.tick(5);
    final texto = jsonEncode(FotoClase.de(m, pausa: true).aJson());
    final f = FotoClase.deJson(jsonDecode(texto) as Map<String, dynamic>);
    expect(f.pausa, isTrue);
    expect(f.aviones.length, m.aviones.length);
    final espejo = MotorTorre(const ConfigTorre(idiomaPorAerolinea: false, traficoAutomatico: false));
    f.aplicar(espejo);
    expect(espejo.aviones.map((a) => a.id), m.aviones.map((a) => a.id));
    final lleg = espejo.aviones.firstWhere((a) => a.esLlegada);
    expect(lleg.fase, Fase.enFinal);
    expect(f.puestosOcupados, containsAll(mdsdPuestosCarga));
    expect(f.puestosDeLlegadas, {lleg.puesto});
    expect(texto.length, lessThan(6000));
  });

  test('códigos de sala', () {
    final c = codigoSalaNuevo();
    expect(c, hasLength(5));
    expect(c, isNot(contains('O')));
    expect(limpiarCodigo(' ab-c 12 '), 'ABC12');
  });

  testWidgets('panel del instructor maneja el turno del estudiante', (t) async {
    TorreScreen.sonidosActivos = false;
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final m = turnoClase();
    final entrada = StreamController<String>();
    final enviados = <Map<String, dynamic>>[];
    void foto() => entrada.add(jsonEncode(FotoClase.de(m).aJson()));
    await t.pumpWidget(MaterialApp(
      home: InstructorScreen(
        codigoPrueba: 'ABC23',
        entradaPrueba: entrada.stream,
        enviarPrueba: (s) {
          final j = jsonDecode(s) as Map<String, dynamic>;
          enviados.add(j);
          if (j['t'] == 'orden') aplicarOrden(m, j);
        },
      ),
    ));
    expect(find.text('ABC23'), findsOneWidget);
    foto();
    await t.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('mapaInstructor')), findsOneWidget);
    // Llenar la terminal y hacer que uno pida salida.
    // Un VFR desde el oeste y encender los automáticos.
    await t.tap(find.byKey(const Key('vfrOeste')));
    await t.pump();
    expect(enviados.last, {'t': 'orden', 'c': 'vfr', 'lado': 'oeste'});
    expect(m.vfr.single.desdeOeste, isTrue);
    await t.tap(find.byKey(const Key('vfrAuto')));
    await t.pump();
    expect(m.vfrAutomatico, isTrue);
    foto();
    await t.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('desde el oeste'), findsOneWidget);
    await t.ensureVisible(find.text('Llenar todas').first);
    await t.pump();
    await t.tap(find.text('Llenar todas').first);
    await t.pump();
    foto();
    await t.pump(const Duration(milliseconds: 50));
    expect(find.byIcon(Icons.flight_takeoff), findsNWidgets(mdsdPuestosTerminal.length));
    await t.ensureVisible(find.byType(ActionChip).first);
    await t.pump();
    await t.tap(find.byType(ActionChip).first);
    await t.pump();
    expect(enviados.last['c'], 'salida');
    // Poner una llegada sin puesto.
    await t.scrollUntilVisible(find.byKey(const Key('ponerLlegada')), -300, scrollable: find.byType(Scrollable).last);
    await t.tap(find.byKey(const Key('ponerLlegada')));
    await t.pump();
    m.tick(0.25);
    foto();
    entrada.add(jsonEncode({'t': 'radio', 'quien': 'DWI1', 'texto': 'prueba de radio', 'hablado': '', 'sistema': false, 'controlador': false}));
    await t.pump(const Duration(milliseconds: 50));
    expect(find.text('Sin puesto'), findsOneWidget);
    await t.scrollUntilVisible(find.textContaining('prueba de radio'), 300, scrollable: find.byType(Scrollable).last);
    expect(find.textContaining('prueba de radio'), findsOneWidget);
    expect(m.aviones.where((a) => a.esLlegada && a.puesto.isEmpty), hasLength(1));
    // Pausa.
    await t.tap(find.byKey(const Key('pausaInstructor')));
    await t.pump();
    expect(enviados.last, {'t': 'orden', 'c': 'pausa', 'v': true});
    expect(t.takeException(), isNull);
    await entrada.close();
  });

  testWidgets('el menú tiene la clase con instructor', (t) async {
    TorreScreen.sonidosActivos = false;
    TorreScreen.servidorOps = '';
    await t.pumpWidget(const MaterialApp(home: TorreScreen()));
    expect(find.byKey(const Key('nombreUsuario')), findsOneWidget);
    await t.tap(find.byKey(const Key('modo_clase')));
    await t.pump();
    expect(find.byKey(const Key('sinClasesPublicas')), findsNothing); // sin página web: aviso de «solo en la web»
    await t.scrollUntilVisible(find.byKey(const Key('entrarInvitado')), 200, scrollable: find.byType(Scrollable).first);
    expect(find.byKey(const Key('entrarClase')), findsOneWidget);
    expect(find.byKey(const Key('entrarInvitado')), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('entrarClase')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('entrarClase')));
    await t.pump();
    expect(find.text('Escriba el código que le dio el instructor.'), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('soyInstructor')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('soyInstructor')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('abrirSala')), findsOneWidget);
    expect(find.byKey(const Key('salaPublica')), findsOneWidget);
    expect(find.text('Solo entra quien tenga el código.'), findsOneWidget);
    await t.tap(find.text('Pública'));
    await t.pump();
    expect(find.textContaining('Aparece en el menú de todos'), findsOneWidget);
    expect(find.textContaining('solo funciona en la página web'), findsOneWidget);
  });

  testWidgets('menú por modos: cada tarjeta muestra su panel y los ajustes van aparte', (t) async {
    TorreScreen.sonidosActivos = false;
    TorreScreen.servidorOps = '';
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: TorreScreen()));
    await t.pump();
    expect(find.byKey(const Key('empezar')), findsOneWidget); // turno libre por defecto
    expect(find.byKey(const Key('codigoClase')), findsNothing);
    expect(find.byKey(const Key('configMic')), findsNothing);
    await t.tap(find.byKey(const Key('modo_situaciones')));
    await t.pump();
    expect(find.byKey(const Key('situacion_retroceso_p14_p15')), findsOneWidget);
    expect(find.byKey(const Key('empezar')), findsNothing);
    await t.tap(find.byKey(const Key('modo_clase')));
    await t.pump();
    expect(find.byKey(const Key('codigoClase')), findsOneWidget);
    expect(find.text('Clases públicas'), findsOneWidget);
    await t.tap(find.byKey(const Key('modo_vivo')));
    await t.pump();
    expect(find.byKey(const Key('enLinea')), findsNothing); // fuera de la web: solo el aviso
    expect(find.text('Solo en la página web (Chrome o Edge).'), findsOneWidget);
    await t.tap(find.byKey(const Key('ajustes')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('configMic')), findsOneWidget);
    expect(find.byKey(const Key('configOps')), findsOneWidget);
    expect(find.byKey(const Key('comoSeJuega')), findsOneWidget);
  });

  testWidgets('nombre de usuario: se cambia desde el menú', (t) async {
    TorreScreen.sonidosActivos = false;
    TorreScreen.servidorOps = '';
    await t.pumpWidget(const MaterialApp(home: TorreScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('nombreUsuario')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('nombreClase')), 'Torre Ana');
    await t.tap(find.byKey(const Key('guardarNombre')));
    await t.pumpAndSettle();
    expect(find.text('Torre Ana'), findsOneWidget);
  });

  test('nombre al azar: ave y número', () {
    for (var i = 0; i < 20; i++) {
      expect(nombreAlAzar(Random(i)), matches(RegExp(r'^\S+ \d{3}$')));
    }
  });

  test('vestíbulo: clases públicas aparte de los turnos que dejan mirar', () {
    final v = Vestibulo([
      EnLinea.deJson({'id': 'a', 'nombre': 'Profe', 'estado': 'instructor', 'sala': 'ABCDE', 'espectadores': true, 'libre': true, 'pista': '18'}),
      EnLinea.deJson({'id': 'b', 'nombre': 'Luis', 'estado': 'practicando', 'sala': 'FGHJK', 'espectadores': true, 'pista': '36'}),
      EnLinea.deJson({'id': 'c', 'nombre': 'Privada', 'estado': 'instructor', 'sala': 'MNPQR', 'espectadores': false}),
    ]);
    expect(v.clasesPublicas.map((p) => p.sala), ['ABCDE']);
    expect(v.clasesPublicas.single.libre, isTrue);
    expect(v.salasAbiertas.map((p) => p.sala), ['FGHJK']);
  });

  testWidgets('diagnóstico de voz: dice qué falla, persona por persona', (t) async {
    Map<String, dynamic> persona(String nombre, {bool meOye = false, Map? salida}) => {
          'id': 'x$nombre', 'nombre': nombre, 'rol': 'invitado', 'salida': salida,
          'entrada': {'ice': 'connected', 'bytes': 900, 'fluye': true, 'ruta': 'directa'}, 'nivel': 0.3, 'sonando': true,
          'meOye': {'recibiendo': meOye, 'sonando': meOye, 'nivel': meOye ? 0.4 : 0}, 'suMic': 'listo', 'suSilencio': false,
        };
    var d = <String, dynamic>{
      'rol': 'instructor', 'estado': 'conectado', 'datos': true, 'micEstado': 'error', 'micError': 'El navegador no tiene permiso para el micrófono.',
      'micNombre': '', 'micViva': false, 'silenciado': false, 'nivelMic': 0, 'errorSonido': '',
      'gente': [persona('Ana'), persona('Luis')],
    };
    expect(problemaVoz(d), 'Su micrófono no funciona');
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) => TextButton(onPressed: () => mostrarDiagnosticoVoz(c, fuente: () => d), child: const Text('abrir')))));
    await t.tap(find.text('abrir'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('no tiene permiso'), findsWidgets);
    expect(find.textContaining('Ana'), findsWidgets);
    expect(find.textContaining('Luis'), findsWidgets);
    expect(find.text('Lo oigo'), findsNWidgets(2));
    const sal = {'ice': 'connected', 'bytes': 500, 'fluye': true, 'ruta': 'relay'};
    d = {...d, 'micEstado': 'listo', 'micError': '', 'micViva': true, 'gente': [persona('Ana', meOye: true, salida: sal), persona('Luis', salida: sal)]};
    expect(problemaVoz(d), 'Su voz no le llega a Luis');
    d = {...d, 'gente': [persona('Ana', meOye: true, salida: sal), persona('Luis', meOye: true, salida: sal)]};
    expect(problemaVoz(d), isNull);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Todo en orden'), findsOneWidget);
    await t.tap(find.text('Cerrar'));
    await t.pumpAndSettle();
  });
}
