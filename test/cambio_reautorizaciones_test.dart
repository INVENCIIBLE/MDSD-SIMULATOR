import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/cambio_pista.dart';
import 'package:mdsd_simulator/juego/torre/operaciones.dart';
import 'package:mdsd_simulator/juego/torre/reautorizaciones.dart';
import 'package:mdsd_simulator/screens/juego/cambio_pista_screen.dart';
import 'package:mdsd_simulator/screens/juego/reautorizaciones_screen.dart';
import 'package:mdsd_simulator/services/voz_torre.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('reautorizaciones', () {
    test('los ejemplos de los apuntes salen completos', () {
      final es = revisarReautorizacion(ejemploReautEspanol,
          'Avianca 121, reautorizado después de la salida, vire derecha rumbo 210 grados, mantenga 5000 pies inicial.');
      expect(es.faltan, isEmpty, reason: '${es.motivos}');
      final en = revisarReautorizacion(ejemploReautIngles, 'American 119, recleared after departure, right turn, heading 210, maintain 5000 initially.');
      expect(en.faltan, isEmpty, reason: '${en.motivos}');
      final en2 = revisarReautorizacion(ejemploReautIngles, 'american one one niner recleared after departure right turn heading two one zero maintain five thousand feet');
      expect(en2.faltan, isEmpty, reason: '${en2.motivos}');
      final es2 = revisarReautorizacion(ejemploReautEspanol,
          'avianca uno dos uno reautorizado despues de la salida vire derecha rumbo dos uno cero grados mantenga cinco mil pies inicial');
      expect(es2.faltan, isEmpty, reason: '${es2.motivos}');
    });

    test('directo a un punto', () {
      const a = Reautorizacion(
          aerolinea: 'CMP', numero: '242', tipo: 'B738', destino: 'MPTO', pista: '18', sid: 'SERTI5J',
          clase: TipoReautorizacion.directo, giro: 'izquierda', punto: 'NUBIX', altitud: 5000);
      final r = revisarReautorizacion(a, 'Copa 242, reautorizado después de la salida, vire izquierda, directo a Nubics, ascienda a 5000 pies');
      expect(r.faltan, isEmpty, reason: '${r.motivos}');
      final mal = revisarReautorizacion(a, 'Copa 242, reautorizado después de la salida, vire derecha, directo a TIBEK, ascienda a 6000 pies');
      expect(mal.faltan, containsAll([ParteReaut.giro, ParteReaut.destino, ParteReaut.altitud]));
    });

    test('errores: idioma, sin «reautorizado», rumbo y lado equivocados', () {
      final r = revisarReautorizacion(ejemploReautEspanol, 'Avianca 121, after departure, left turn heading 120, maintain 5000');
      expect(r.partes[ParteReaut.idioma], isFalse);
      expect(r.partes[ParteReaut.reautorizado], isFalse);
      expect(r.partes[ParteReaut.giro], isFalse);
      expect(r.partes[ParteReaut.destino], isFalse);
      expect(r.partes[ParteReaut.indicativo], isTrue);
    });

    test('rondas al azar: los dos idiomas, mitad rumbo y mitad directo, giros con sentido y frase propia completa', () {
      for (var s = 0; s < 60; s++) {
        final ronda = nuevaRondaReautorizaciones(azar: Random(s));
        expect(ronda.length, 6);
        expect(ronda.any((a) => a.ingles), isTrue);
        expect(ronda.any((a) => !a.ingles), isTrue);
        expect(ronda.where((a) => a.esRumbo).length, 3);
        expect(ronda.map((a) => a.id).toSet().length, 6);
        for (final a in ronda) {
          expect(a.sid, a.pista == '18' ? endsWith('5J') : endsWith('5L'));
          if (a.esRumbo) {
            // Derecha = rumbo mayor que el de la pista (en el círculo).
            final base = rumboMagneticoPista[a.pista]!;
            final dif = ((a.rumbo - base) % 360 + 360) % 360;
            expect(a.derecha ? dif > 0 && dif < 180 : dif > 180, isTrue, reason: '${a.pista} ${a.giro} ${a.rumbo}');
          } else {
            expect(giroHaciaPunto(a.pista, a.punto), a.giro);
          }
          final f = revisarReautorizacion(a, a.frase());
          expect(f.faltan, isEmpty, reason: '${a.frase()} ${f.motivos}');
        }
      }
      expect(nuevaRondaReautorizaciones(azar: Random(3), pista: '18').every((a) => a.pista == '18'), isTrue);
    });

    test('lados hacia los puntos: desde la 36 NUBIX a la derecha e IPSIX a la izquierda; desde la 18 BRURY a la derecha', () {
      expect(giroHaciaPunto('36', 'NUBIX'), 'derecha');
      expect(giroHaciaPunto('36', 'IPSIX'), 'izquierda');
      expect(giroHaciaPunto('18', 'BRURY'), 'derecha');
      expect(giroHaciaPunto('18', 'TIBEK'), 'izquierda');
    });

    test('Haiku puede confirmar partes, pero no el idioma', () {
      final r = revisarReautorizacion(ejemploReautEspanol, 'Avianca 121, re autorizado después de la salida, vire derecha rumbo dos diez, mantenga cinco mil pies');
      final h = RevisionPartes<ParteReaut>({ParteReaut.idioma: false, ParteReaut.destino: false}, {})
          .conHaiku({'idioma': true, 'destino': true}, noHaiku: {ParteReaut.idioma});
      expect(h.partes[ParteReaut.idioma], isFalse);
      expect(h.partes[ParteReaut.destino], isTrue);
      expect(h.porHaiku, isTrue);
      expect(r.partes[ParteReaut.reautorizado], isTrue);
    });
  });

  group('cambio de pista', () {
    test('el viento decide la pista (rangos de los apuntes)', () {
      expect(pistaPorViento(90), '18');
      expect(pistaPorViento(180), '18');
      expect(pistaPorViento(270), '18');
      expect(pistaPorViento(280), '36');
      expect(pistaPorViento(360), '36');
      expect(pistaPorViento(80), '36');
      for (var s = 0; s < 40; s++) {
        final c = nuevoCambioPista(azar: Random(s));
        expect(pistaPorViento(c.vientoDir), c.pistaNueva);
        expect(c.propios.any((a) => a.saleAntes), isTrue);
        expect(c.propios.any((a) => !a.saleAntes), isTrue);
        expect(c.ultimoIndice, inInclusiveRange(1, 2));
      }
    });

    const c = CambioPista(
      pistaActual: '36',
      vientoDir: 190,
      vientoNudos: 12,
      propios: [
        AvionPropio('CMP', '242', '', EstadoTierra.rodando),
        AvionPropio('JBU', '119', 'P-14', EstadoTierra.retrocedido),
        AvionPropio('AVA', '33', 'L-2', EstadoTierra.pidioRetroceso),
        AvionPropio('AAL', '1027', 'P-16', EstadoTierra.estacionado),
      ],
      llegadas: [LlegadaApp('DAL', '411', 8), LlegadaApp('UAL', '920', 17), LlegadaApp('RPB', '651', 28), LlegadaApp('NKS', '305', 38)],
      ultimoIndice: 1,
    );

    test('llamada a Aproximación: cambio, pista, viento, intensidad y último avión', () {
      final r = revisarLlamadaApp(c,
          'Aproximación, Torre, vamos a hacer cambio de pista a la 18, viento uno nueve cero grados doce nudos, cuál es el último avión con el que pueden seguir a la 36');
      expect(r.faltan, isEmpty, reason: '${r.motivos}');
      final mal = revisarLlamadaApp(c, 'Aproximación, vamos a cambiar a la pista 18');
      expect(mal.faltan, containsAll([ParteLlamadaApp.viento, ParteLlamadaApp.intensidad, ParteLlamadaApp.ultimo]));
      expect(revisarLlamadaApp(c, c.ejemploLlamada).faltan, isEmpty);
    });

    test('frases de wellington y el viento como lo escriben Whisper y el navegador', () {
      for (final f in [
        'Queremos hacer el cambio de pista a la pista 18, viento 190 grados 12 nudos, cuál es el último que puede aproximar a la pista 36',
        'queremos hacer el cambio de pista a la pista dieciocho viento ciento noventa grados doce nudos cual es el ultimo que puede aproximar a la pista treinta y seis',
        'Aproximación, queremos hacer el cambio de pista a la pista 18. Viento 190°, 12 nudos. ¿Cuál es el último que puede aproximar a la pista 36?',
        'queremos hacer el cambio de pista a la pista 18 el viento esta de 190 con 12 nudos cual es el ultimo que puede aproximar a la 36',
        'queremos hacer el cambio de pista a la pista 18 viento uno nueve cero grados intensidad uno dos nudos cual es el ultimo',
        'queremos hacer el cambio de pista a la pista 18, tenemos 190 grados 12 nudos, cuál es el último que puede aproximar',
        'queremos hacer el cambio de pista a la pista 18 viento 190/12 cual es el ultimo que puede aproximar a la pista 36',
      ]) {
        final r = revisarLlamadaApp(c, f);
        expect(r.faltan, isEmpty, reason: '$f ${r.motivos}');
      }
      // Otro viento u otra intensidad no valen.
      final mal = revisarLlamadaApp(c, 'queremos hacer el cambio de pista a la pista 18 viento 200 grados 15 nudos cual es el ultimo');
      expect(mal.faltan, containsAll([ParteLlamadaApp.viento, ParteLlamadaApp.intensidad]));
      // Que 190 no se confunda con 1900 ni 12 con otra cosa sin nudos lejos del viento.
      expect(revisarLlamadaApp(c, 'cambio de pista a la pista 18 viento 1900 grados cual es el ultimo').partes[ParteLlamadaApp.viento], isFalse);
    });

    test('salidas propias: las que ruedan o retrocedieron, ni más ni menos', () {
      expect(revisarSalidas(c, 'Por la 36 me salen el Copa 242 y el JetBlue 119').completa, isTrue);
      final falta = revisarSalidas(c, 'Por la 36 me sale el Copa 242');
      expect(falta.faltan.map((a) => a.id), ['JBU119']);
      final sobra = revisarSalidas(c, 'Salen Copa 242, JetBlue 119 y Avianca 33');
      expect(sobra.sobran.map((a) => a.id), ['AVA33']);
      expect(revisarSalidas(c, c.ejemploSalidas).completa, isTrue);
    });

    test('anular y meñique', () {
      expect(revisarAnular(c, 'Cambio de pista en Las Américas. Ahora pista en uso 18.').faltan, isEmpty);
      expect(revisarAnular(c, 'cambio de pista en las americas ahora pista en uso uno ocho').faltan, isEmpty);
      expect(revisarAnular(c, 'Cambio de pista en Las Américas. Ahora pista en uso 36.').faltan, [ParteAnular.pista]);
      expect(revisarSupervisor(c, c.ejemploSupervisor).faltan, isEmpty);
      expect(revisarSupervisor(c, 'Supervisor, ya estamos con la 36').completa, isFalse);
    });
  });

  testWidgets('pantalla de cambio de pista: de principio a fin escribiendo', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1100, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const c = CambioPista(
      pistaActual: '18',
      vientoDir: 340,
      vientoNudos: 9,
      propios: [AvionPropio('CMP', '242', '', EstadoTierra.rodando), AvionPropio('AVA', '33', 'L-2', EstadoTierra.pidioRetroceso)],
      llegadas: [LlegadaApp('DAL', '411', 8), LlegadaApp('UAL', '920', 17), LlegadaApp('RPB', '651', 28), LlegadaApp('NKS', '305', 38)],
      ultimoIndice: 2,
    );
    await tester.pumpWidget(MaterialApp(home: CambioPistaScreen(voz: VozTorre(activa: false), ops: Operaciones(servidor: ''), fijo: c)));
    await tester.pumpAndSettle();
    Future<void> tocar(String k) async {
      await tester.ensureVisible(find.byKey(Key(k)));
      await tester.tap(find.byKey(Key(k)));
      await tester.pumpAndSettle();
    }

    Future<void> decir(String t) async {
      await tester.enterText(find.byKey(const Key('escribirCambio')), t);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Bien dicho'), findsOneWidget, reason: t);
    }

    await tocar('empezarCambio');
    await tocar('pistaViento_36');
    expect(find.textContaining('Bien: con viento de 340°'), findsOneWidget);
    await tocar('siguienteCambio');
    await tocar('propio_CMP242');
    await tocar('comprobarCondicion');
    await tocar('siguienteCambio');
    await decir('Aproximación, Torre, cambio de pista a la 36, viento 340 grados 9 nudos, cuál es el último avión');
    expect(find.byKey(const Key('respuestaOtroLado')), findsOneWidget);
    await tocar('siguienteCambio');
    await decir('Por la 18 me sale el Copa 242');
    await tocar('siguienteCambio');
    for (final p in PasoCambio.values) {
      await tocar('opcionDedo_${nombrePaso(p)}');
    }
    await tocar('comprobarDedos');
    expect(find.textContaining('Bien: PAPI, ATIS, METAR'), findsOneWidget);
    await tocar('siguienteCambio');
    await tocar('papi_36');
    await tocar('siguienteCambio');
    await decir('Cambio de pista en Las Américas. Ahora pista en uso 36.');
    await tocar('siguienteCambio');
    await decir('Supervisor, el cambio de pista ya se hizo efectivo, ahora pista en uso la 36');
    await tocar('siguienteCambio');
    expect(find.text('8 de 8 pasos bien al primer intento'), findsOneWidget);
  });

  testWidgets('pantalla de reautorizaciones: seis aviones y resumen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1100, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: ReautorizacionesScreen(voz: VozTorre(activa: false), ops: Operaciones(servidor: ''))));
    await tester.pumpAndSettle();
    // Solo el micrófono tradicional: no se puede elegir Whisper.
    expect(find.byKey(const Key('soloTradicional')), findsOneWidget);
    expect(find.byKey(const Key('motorAudio')), findsNothing);
    await tester.tap(find.byKey(const Key('empezarReautorizaciones')));
    await tester.pumpAndSettle();
    for (var i = 0; i < 6; i++) {
      expect(find.byKey(const Key('pedidoAproximacion')), findsOneWidget);
      // Primero mal, para ver la frase correcta; después se pasa.
      await tester.enterText(find.byKey(const Key('escribirReaut')), 'hola');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('fraseCorrectaReaut')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('siguienteReaut')));
      await tester.tap(find.byKey(const Key('siguienteReaut')));
      await tester.pumpAndSettle();
    }
    expect(find.text('0 de 6 reautorizaciones completas al primer intento'), findsOneWidget);
  });
}
