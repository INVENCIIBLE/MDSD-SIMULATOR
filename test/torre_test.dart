import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mdsd_simulator/juego/torre/fraseologia.dart';
import 'package:mdsd_simulator/juego/torre/mdsd_datos.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';
import 'package:mdsd_simulator/juego/torre/operaciones.dart';

MotorTorre motor({String pista = '18', bool ocultas = false}) =>
    MotorTorre(ConfigTorre(idiomaPorAerolinea: false, pistaEnUso: pista, semilla: 7, traficoAutomatico: false, posicionesOcultas: ocultas));

void avanzar(MotorTorre m, double s) {
  for (var t = 0.0; t < s; t += 0.5) {
    m.tick(0.5);
  }
}

bool hasta(MotorTorre m, bool Function() cond, [double max = 900]) {
  for (var t = 0.0; t < max; t += 0.5) {
    if (cond()) return true;
    m.tick(0.5);
  }
  return cond();
}

/// En la 18 el que aterriza pasa de delta: se le ordena el giro en foxtrot.
void giroF(MotorTorre m, Avion a, String nombre, [String resto = 'abandone pista vía delta']) {
  hasta(m, () => a.fase == Fase.enPista && a.sPista >= a.pista.sOrdenGiro);
  expect(m.ejecutar('$nombre efectúe giro de 180 en foxtrot $resto'), isTrue);
}

List<String> textos(MotorTorre m) => m.tomarTransmisiones().map((t) => t.texto).toList();

void main() {
  final jbu = aerolineaPorCodigo('JBU')!;
  final dwi = aerolineaPorCodigo('DWI')!;
  final ibe = aerolineaPorCodigo('IBE')!;

  group('grafo', () {
    final g = Grafo.mdsd();
    test('todas las posiciones tienen camino a la pista y desde la pista', () {
      for (final p in [...mdsdPuestosCarga, ...mdsdPuestosTerminal]) {
        for (final h in ['A_H', 'C_H', 'D_H']) {
          expect(g.ruta('C_$p', h), isNotNull, reason: '$p -> $h');
          expect(g.ruta(h, 'P_$p'), isNotNull, reason: '$h -> $p');
        }
      }
    });
    test('nunca se rueda por pista sin dictarla', () {
      for (final p in [...mdsdPuestosCarga, ...mdsdPuestosTerminal]) {
        for (final h in ['A_H', 'C_H', 'D_H']) {
          final r = g.ruta('C_$p', h)!;
          for (var i = 0; i + 1 < r.length; i++) {
            expect(g.arista(r[i], r[i + 1])!.calle, isNot('RWY'));
          }
        }
      }
      final r = g.ruta('D_H', 'A_H', dictadas: ['RWY'])!;
      expect(r, containsAll(['R_D', 'R_C', 'T18', 'R_N']));
    });
    test('rutas por calles dictadas y sin pasar por otros puestos', () {
      final r = g.ruta('C_H', 'P_L4')!;
      expect(r.where((n) => n.startsWith('P_')), ['P_L4']);
      final d = g.ruta('C_P13', 'C_H', dictadas: ['C'])!;
      expect(d.last, 'C_H');
      expect(d, contains('J_C'));
    });
    test('no hay giros en U', () {
      // Desde C_1 viniendo de C_H no puede devolverse a C_H.
      final r = g.ruta('C_1', 'D_H', sinVolverA: 'J_C');
      expect(r, isNull); // la única otra salida es volver por la pista
      final r2 = g.ruta('C_1', 'D_H', sinVolverA: 'C_H')!;
      expect(r2[1], 'J_C');
    });
    test('largo de pista y calibración de la aproximación', () {
      final m = motor();
      expect(m.enUso.largo, closeTo(2991, 3));
      expect(m.pistas['18']!.velAproximacion, closeTo(15 * nm / 290, 0.01));
      expect(m.pistas['36']!.velAproximacion, closeTo(15 * nm / 290, 0.01));
    });
  });

  group('llegadas', () {
    test('de 15 NM a tocar el umbral pasan 4 min 50 s', () {
      for (final pista in ['18', '36']) {
        final m = motor(pista: pista);
        final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164', distancia: 15 * nm)!;
        expect(m.ejecutar('JetBlue once sesenta y cuatro, pista $pista autorizado a aterrizar'), isTrue);
        final t0 = m.tiempo;
        expect(hasta(m, () => a.distFinal <= 0), isTrue);
        expect(m.tiempo - t0, closeTo(290, 2), reason: 'pista $pista');
        if (pista == '18') giroF(m, a, 'jetblue 1164');
        expect(hasta(m, () => a.fase == Fase.pistaLibre), isTrue);
        expect(a.salida!.calle, pista == '18' ? 'D' : 'C');
      }
    });
    test('aterriza, rueda y estaciona sin hablar al final', () {
      final m = motor();
      final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164')!;
      expect(textos(m).last, contains('Las Américas Torre, JetBlue 1164, en final pista 18'));
      m.ejecutar('jetblue 1164 autorizado a aterrizar pista 18');
      expect(textos(m).last, 'Pista 18 autorizado para aterrizar, JetBlue 1164.');
      expect(a.distFinal, closeTo(15 * nm, 1));
      giroF(m, a, 'jetblue 1164');
      expect(textos(m).last, 'Giro de 180 en foxtrot, abandono pista vía delta, JetBlue 1164.');
      hasta(m, () => a.fase == Fase.pistaLibre);
      textos(m);
      avanzar(m, 20);
      expect(textos(m), isEmpty, reason: 'no habla al librar');
      m.ejecutar('jetblue 1164 ruede a posición papa 13');
      expect(textos(m).last, 'Ruedo a posición P-13, JetBlue 1164.');
      expect(hasta(m, () => a.fase == Fase.estacionado), isTrue);
      final t = m.tomarTransmisiones();
      expect(t.every((x) => x.sistema), isTrue, reason: 'al estacionar no habla');
      expect(t.last.sonido, Sonido.completado);
      expect(m.puntos, 100 + 3, reason: 'un punto por cada instrucción buena');
      expect(m.instruccionesBuenas, 3);
    });
    test('sin autorización: corta final y luego ida al aire con falta', () {
      final m = motor();
      final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164', distancia: 4000)!;
      hasta(m, () => a.fase == Fase.frustrada, 120);
      final t = textos(m);
      expect(t.any((x) => x.contains('final corto')), isTrue);
      expect(t, contains('JetBlue 1164, efectuando ida al aire, no teníamos instrucción de aterrizaje.'));
      expect(m.faltas, 1);
      expect(m.puntos, -50);
    });
    test('rodaje anticipado: no se detiene al librar', () {
      final m = motor();
      final a = m.crearLlegada(aerolinea: jbu, puesto: 'L4', id: 'JBU1164', distancia: 3000)!;
      m.ejecutar('jetblue 1164 autorizado a aterrizar');
      giroF(m, a, 'jetblue 1164', 'abandone pista vía delta a posición lima 4');
      expect(textos(m).last, 'Giro de 180 en foxtrot, abandono pista vía delta, a posición L-4, JetBlue 1164.');
      var paro = false;
      hasta(m, () {
        if (a.fase == Fase.pistaLibre) paro = true;
        return a.fase == Fase.estacionado;
      });
      expect(paro, isFalse);
      expect(a.fase, Fase.estacionado);
    });
    test('posición distinta a la asignada: negativo', () {
      final m = motor();
      final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164', distancia: 3000)!;
      m.ejecutar('jetblue 1164 autorizado a aterrizar');
      hasta(m, () => a.fase == Fase.enPista && a.sPista >= a.pista.sOrdenGiro);
      m.ejecutar('jetblue 1164 giro de 180 en foxtrot abandone pista vía delta a posición papa 15');
      expect(textos(m).last, startsWith('Negativo, tenemos asignada la posición P-13'));
      expect(a.giroVia, isNull);
      giroF(m, a, 'jetblue 1164');
      hasta(m, () => a.fase == Fase.pistaLibre);
      textos(m);
      final antes = m.puntos;
      m.ejecutar('jetblue 1164 ruede a posición papa 15');
      expect(m.puntos, antes, reason: 'un negativo no da punto');
      expect(textos(m).last, startsWith('Negativo, tenemos asignada la posición P-13'));
      expect(a.fase, Fase.pistaLibre);
    });
    test('pesada en la 18: pasa de delta, giro de 180° en foxtrot y sale por D', () {
      final m = motor();
      final a = m.crearLlegada(aerolinea: ibe, puesto: 'L3', id: 'IBE6501', distancia: 3000)!;
      expect(a.etiqueta, 'IBE6501 (H)');
      m.ejecutar('iberia 6501 autorizado a aterrizar');
      giroF(m, a, 'iberia 6501');
      var giro = false;
      hasta(m, () {
        if (a.giro > 0) {
          giro = true;
          expect(a.pos.dist(m.grafo.nodos['R_F']!), lessThan(2));
        }
        return a.fase == Fase.pistaLibre;
      });
      expect(giro, isTrue);
      expect(a.nodoActual, 'D_H');
    });
    test('prevea abandonar pista por otra calle', () {
      final m = motor(pista: '36');
      final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164', distancia: 3000)!;
      m.ejecutar('jetblue 1164 pista 36 autorizado a aterrizar, prevea abandonar pista en delta');
      expect(textos(m).last, contains('abandonaremos por delta'));
      hasta(m, () => a.fase == Fase.pistaLibre);
      expect(a.nodoActual, 'D_H');
    });
  });

  group('salidas', () {
    test('retroceso, rodaje, punto de espera en silencio, despegue y transferencia', () {
      final m = motor();
      final a = m.crearSalida(aerolinea: dwi, puesto: 'P15', id: 'DWI537')!;
      expect(textos(m).last, contains('listos para retroceso y encendido'));
      m.ejecutar('arajet cinco treinta y siete retroceso y encendido aprobado');
      expect(textos(m).last, 'Retroceso y encendido aprobado, Dominican 537.');
      hasta(m, () => a.fase == Fase.listoRodar);
      expect(textos(m).last, 'Dominican 537, retroceso completado, listos para rodar.');
      m.ejecutar('arajet 537 ruede a punto de espera pista 18');
      expect(textos(m).last, 'Ruedo a punto de espera alfa pista 18, Dominican 537.');
      expect(hasta(m, () => a.fase == Fase.puntoEspera), isTrue);
      expect(a.nodoActual, 'A_H');
      avanzar(m, 30);
      expect(textos(m), isEmpty, reason: 'no habla en el punto de espera');
      expect(a.fase, Fase.puntoEspera);
      m.ejecutar('arajet 537 ruede a posición y mantenga pista 18');
      expect(textos(m).last, 'Ruedo a posición y mantengo pista 18, Dominican 537.');
      expect(hasta(m, () => a.fase == Fase.alineado), isTrue);
      m.ejecutar('arajet 537 pista 18 autorizado a despegar');
      expect(textos(m).last, 'Pista 18 autorizado a despegar, Dominican 537.');
      expect(hasta(m, () => a.fase == Fase.enVuelo), isTrue);
      expect(m.tomarTransmisiones().every((t) => t.sistema), isTrue, reason: 'al despegar no habla');
      m.ejecutar('arajet 537 contacte salida 119 decimal 3');
      expect(textos(m).last, '119 decimal 3, Dominican 537, hasta luego.');
      avanzar(m, 12);
      expect(m.aviones, isEmpty);
      expect(m.puntos, 100 + 5);
    });
    test('despegue anticipado: no se detiene en el punto de espera', () {
      final m = motor();
      final a = m.crearSalida(aerolinea: dwi, puesto: 'C16', id: 'DWI537')!;
      m.ejecutar('arajet 537 retroceso aprobado');
      hasta(m, () => a.fase == Fase.listoRodar);
      m.ejecutar('arajet 537 ruede a punto de espera pista 18');
      m.ejecutar('arajet 537 pista 18 autorizado a despegar');
      var paro = false;
      hasta(m, () {
        if (a.fase == Fase.puntoEspera && a.tFase > 2) paro = true;
        return a.fase == Fase.enVuelo;
      });
      expect(paro, isFalse);
      expect(a.fase, Fase.enVuelo);
    });
    test('pista 36: punto de espera D y backtrack hasta la cabecera', () {
      final m = motor(pista: '36');
      final a = m.crearSalida(aerolinea: dwi, puesto: 'L5', id: 'DWI537')!;
      m.ejecutar('arajet 537 retroceso aprobado');
      hasta(m, () => a.fase == Fase.listoRodar);
      m.ejecutar('arajet 537 ruede a punto de espera pista 36 vía delta');
      hasta(m, () => a.fase == Fase.puntoEspera);
      expect(a.nodoActual, 'D_H');
      textos(m);
      expect(m.barraDelta, isTrue, reason: 'con la 36 en uso arranca encendida');
      m.cambiarBarraDelta(false);
      m.ejecutar('arajet 537 backtrack pista 36 y mantenga');
      expect(textos(m).last, startsWith('Ruedo a posición y mantengo pista 36 vía delta, backtrack aprobado'));
      expect(hasta(m, () => a.fase == Fase.alineado), isTrue);
      expect(a.pos.dist(m.grafo.nodos['T36']!), lessThan(1));
      m.ejecutar('arajet 537 autorizado a despegar');
      expect(hasta(m, () => a.fase == Fase.enVuelo), isTrue);
    });
    test('no pasa el punto de espera sin autorización', () {
      final m = motor();
      final a = m.crearSalida(aerolinea: dwi, puesto: 'C16', id: 'DWI537')!;
      m.ejecutar('arajet 537 retroceso aprobado');
      hasta(m, () => a.fase == Fase.listoRodar);
      m.ejecutar('arajet 537 ruede a punto de espera pista 18');
      avanzar(m, 400);
      expect(a.fase, Fase.puntoEspera);
      expect(m.pistaOcupada(), isFalse);
    });
    test('mantenga posición y continúe', () {
      final m = motor();
      final a = m.crearSalida(aerolinea: dwi, puesto: 'P15', id: 'DWI537')!;
      m.ejecutar('arajet 537 retroceso aprobado');
      hasta(m, () => a.fase == Fase.listoRodar);
      m.ejecutar('arajet 537 ruede a punto de espera pista 18');
      avanzar(m, 20);
      m.ejecutar('arajet 537 mantenga posición');
      expect(textos(m).last, 'Mantengo posición, Dominican 537.');
      avanzar(m, 2);
      final p = a.pos;
      avanzar(m, 20);
      expect(a.pos.dist(p), lessThan(0.1));
      m.ejecutar('arajet 537 continúe rodaje');
      avanzar(m, 10);
      expect(a.pos.dist(p), greaterThan(50));
    });
    test('detrás del tránsito en final', () {
      final m = motor();
      final s = m.crearSalida(aerolinea: dwi, puesto: 'C16', id: 'DWI537')!;
      m.ejecutar('arajet 537 retroceso aprobado');
      hasta(m, () => s.fase == Fase.listoRodar);
      m.ejecutar('arajet 537 ruede a punto de espera pista 18');
      hasta(m, () => s.fase == Fase.puntoEspera);
      final l = m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164', distancia: 5000)!;
      m.ejecutar('jetblue 1164 autorizado a aterrizar');
      textos(m);
      m.ejecutar('arajet 537 detrás del tránsito en final ruede a posición y mantenga detrás');
      expect(textos(m).last, 'Ruedo a posición y mantengo detrás, Dominican 537.');
      hasta(m, () => l.fase == Fase.enPista);
      expect(s.fase, Fase.puntoEspera);
      expect(hasta(m, () => s.fase == Fase.alineado, 120), isTrue);
      expect(m.terminado, isFalse);
    });
    test('retroceso con el carril ocupado: espera y sale solo', () {
      final m = motor();
      final a = m.crearSalida(aerolinea: dwi, puesto: 'P15', id: 'DWI537')!;
      final b = m.crearSalida(aerolinea: jbu, puesto: 'P16', id: 'JBU1164')!;
      m.ejecutar('arajet 537 retroceso aprobado');
      hasta(m, () => a.fase == Fase.listoRodar);
      textos(m);
      m.ejecutar('jetblue 1164 retroceso aprobado');
      expect(textos(m).last, startsWith('Hay un tránsito por detrás, mantenemos posición hasta que pase'));
      expect(b.fase, Fase.enPuesto);
      m.ejecutar('arajet 537 ruede a punto de espera pista 18');
      expect(hasta(m, () => b.fase == Fase.listoRodar, 300), isTrue);
    });
  });

  group('reglas', () {
    test('choque en pista termina el turno', () {
      final m = motor();
      final s = m.crearSalida(aerolinea: dwi, puesto: 'C16', id: 'DWI537')!;
      m.ejecutar('arajet 537 retroceso aprobado');
      hasta(m, () => s.fase == Fase.listoRodar);
      m.ejecutar('arajet 537 ruede a punto de espera pista 18');
      hasta(m, () => s.fase == Fase.puntoEspera);
      final l = m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164', distancia: 2600)!;
      l.autAterrizar = true;
      l.revisado900 = true;
      m.ejecutar('arajet 537 ruede a posición y mantenga');
      expect(hasta(m, () => m.terminado, 120), isTrue);
      expect(m.motivoFin, contains('Choque'));
      expect(m.posChoque, isNotNull);
    });
    test('pista ocupada en corta final: ida al aire y falta', () {
      final m = motor();
      final s = m.crearSalida(aerolinea: dwi, puesto: 'C16', id: 'DWI537')!;
      m.ejecutar('arajet 537 retroceso aprobado');
      hasta(m, () => s.fase == Fase.listoRodar);
      m.ejecutar('arajet 537 ruede a punto de espera pista 18');
      hasta(m, () => s.fase == Fase.puntoEspera);
      m.ejecutar('arajet 537 ruede a posición y mantenga');
      hasta(m, () => s.fase == Fase.alineado);
      final l = m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164', distancia: 2500)!;
      m.ejecutar('jetblue 1164 autorizado a aterrizar');
      hasta(m, () => l.fase == Fase.frustrada, 60);
      expect(l.fase, Fase.frustrada);
      expect(m.faltas, 1);
      expect(m.terminado, isFalse);
    });
    test('no transferir a tiempo resta 25', () {
      final m = motor();
      final a = m.crearSalida(aerolinea: dwi, puesto: 'C16', id: 'DWI537')!;
      m.ejecutar('arajet 537 retroceso aprobado');
      hasta(m, () => a.fase == Fase.listoRodar);
      m.ejecutar('arajet 537 ruede a punto de espera pista 18');
      m.ejecutar('arajet 537 autorizado a despegar');
      hasta(m, () => a.fase == Fase.enVuelo);
      avanzar(m, 60);
      expect(m.puntos, 100 - 25 + 3);
    });
    test('frase sin indicativo o sin instrucción: alerta, no voz', () {
      final m = motor();
      m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164');
      textos(m);
      expect(m.ejecutar('autorizado a aterrizar'), isFalse);
      var t = m.tomarTransmisiones();
      expect(t.last.sistema, isTrue);
      expect(t.last.sonido, Sonido.alerta);
      expect(m.ejecutar('jetblue 1164 buenas tardes'), isFalse);
      t = m.tomarTransmisiones();
      expect(t.last.sonido, Sonido.alerta);
      expect(m.ejecutar('jetblue 1164 autorizado a despegar'), isFalse, reason: 'fuera de fase');
    });
    test('pausa para cortar', () {
      final m = motor();
      m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164');
      expect(m.pausaParaCortar('jetblue 1164'), isNull);
      expect(m.pausaParaCortar('jetblue 1164 autorizado a aterrizar'), 0.75);
    });
    test('tráfico automático: una hora a 3× sin errores internos', () {
      final m = MotorTorre(const ConfigTorre(idiomaPorAerolinea: false, dificultad: Dificultad.dificil, semilla: 3));
      for (var i = 0; i < 7200 && !m.terminado; i++) {
        m.tick(0.5);
        for (final a in m.aviones) {
          expect(a.pos.x.isFinite && a.pos.y.isFinite, isTrue);
        }
      }
      expect(m.aviones.where((a) => !a.residente).length, lessThanOrEqualTo(16));
      expect(m.aviones.where((a) => a.residente).length, lessThanOrEqualTo(31));
    });
  });

  group('segunda tanda', () {
    Avion salida(MotorTorre m, String puesto, String orden) {
      final a = m.crearSalida(aerolinea: dwi, puesto: puesto, id: 'DWI537')!;
      m.ejecutar(orden);
      hasta(m, () => a.fase == Fase.listoRodar);
      textos(m);
      return a;
    }

    test('pista 18: se alinea en el umbral', () {
      final m = motor();
      final a = salida(m, 'C16', 'arajet 537 retroceso aprobado');
      m.ejecutar('arajet 537 ruede a punto de espera pista 18');
      hasta(m, () => a.fase == Fase.puntoEspera);
      m.ejecutar('arajet 537 ruede a posición y mantenga pista 18');
      hasta(m, () => a.fase == Fase.alineado);
      expect(a.pos.dist(m.grafo.nodos['T18']!), lessThan(1));
    });
    test('retroceso con cara norte o sur', () {
      var m = motor();
      var a = salida(m, 'P15', 'arajet 537 retroceso y encendido aprobado cara norte');
      expect(a.cara, 'N');
      expect(sin(a.rumbo), greaterThan(0.5));
      m = motor();
      a = m.crearSalida(aerolinea: dwi, puesto: 'P15', id: 'DWI537')!;
      textos(m);
      m.ejecutar('arajet 537 retroceso y encendido de motores aprobado cara sur');
      expect(textos(m).last, 'Retroceso y encendido aprobado, cara sur, Dominican 537.');
      hasta(m, () => a.fase == Fase.listoRodar);
      expect(a.cara, 'S');
      expect(sin(a.rumbo), lessThan(-0.5));
    });
    test('cara equivocada: no gira en U; rueda vía delta, pista 18, charlie al punto de espera alfa', () {
      final m = motor();
      final a = salida(m, 'P15', 'arajet 537 retroceso aprobado cara sur');
      m.ejecutar('arajet 537 ruede al punto de espera alfa pista 18 vía delta, pista 18, charlie');
      expect(textos(m).last, 'Ruedo a punto de espera alfa pista 18 vía delta, pista 18, charlie, Dominican 537.');
      final r = a.ruta;
      expect(r.indexOf('D_H'), lessThan(r.indexOf('R_D')));
      expect(r.indexOf('R_D'), lessThan(r.indexOf('R_C')));
      expect(r.indexOf('R_C'), lessThan(r.indexOf('C_H')));
      expect(r.last, 'A_H');
      var enPista = false;
      expect(hasta(m, () {
        if (m.pistaOcupada()) enPista = true;
        return a.fase == Fase.puntoEspera;
      }, 1500), isTrue);
      expect(enPista, isTrue);
      expect(a.nodoActual, 'A_H');
      expect(a.autPista, isFalse, reason: 'la autorización caduca al salir de la pista');
    });
    test('la misma ruta dicha con «abandone en charlie»', () {
      final m = motor();
      final a = salida(m, 'P15', 'arajet 537 retroceso aprobado cara sur');
      m.ejecutar('arajet 537 ruede vía delta, pista 18, abandone en charlie al punto de espera alfa de la pista 18');
      expect(a.fase, Fase.rodandoSalida);
      expect(a.ruta, containsAllInOrder(['D_H', 'R_D', 'R_C', 'C_H', 'A_H']));
    });
    test('cara sur sin ruta posible: negativo, y con giro de 180 sí puede', () {
      final m = motor();
      final a = salida(m, 'P15', 'arajet 537 retroceso aprobado cara sur');
      m.ejecutar('arajet 537 ruede a punto de espera pista 18');
      expect(textos(m).last, startsWith('Negativo, incapaz por esa ruta con cara sur'));
      expect(a.fase, Fase.listoRodar);
      m.ejecutar('arajet 537 realice un giro de 180 en su presente posición');
      expect(textos(m).last, 'Giro de 180 en presente posición, Dominican 537.');
      avanzar(m, 20);
      expect(a.cara, 'N');
      expect(sin(a.rumbo), greaterThan(0.5));
      m.ejecutar('arajet 537 ruede a punto de espera pista 18');
      expect(a.fase, Fase.rodandoSalida);
      expect(hasta(m, () => a.fase == Fase.puntoEspera), isTrue);
    });
    test('giro de 180 fuera de la rampa P-18 a L-6: negativo', () {
      final m = motor();
      salida(m, 'L2', 'arajet 537 retroceso aprobado');
      m.ejecutar('arajet 537 gire 180 grados');
      expect(textos(m).last, startsWith('Negativo, no hay espacio para girar'));
      final m2 = motor();
      salida(m2, 'C10', 'arajet 537 retroceso aprobado');
      m2.ejecutar('arajet 537 giro de ciento ochenta');
      expect(textos(m2).last, startsWith('Negativo, no hay espacio para girar'));
    });
    test('contacte salida 119.3', () {
      final m = motor();
      final a = salida(m, 'C16', 'arajet 537 retroceso aprobado');
      m.ejecutar('arajet 537 ruede a punto de espera pista 18');
      m.ejecutar('arajet 537 autorizado a despegar');
      hasta(m, () => a.fase == Fase.enVuelo);
      textos(m);
      expect(m.ejecutar('arajet 537 contacte salida 119.3'), isTrue);
      expect(textos(m).last, '119 decimal 3, Dominican 537, hasta luego.');
    });
    test('tiras: llegadas automáticas, salidas se imprimen con 30 minutos o más', () {
      final m = MotorTorre(const ConfigTorre(idiomaPorAerolinea: false, semilla: 5, horaInicio: 23 * 3600 + 50 * 60));
      avanzar(m, 10);
      final ll = m.tiras.where((t) => t.esLlegada).toList();
      final sa = m.tiras.where((t) => !t.esLlegada).toList();
      expect(ll, hasLength(2), reason: 'la primera a 15 NM y la segunda detrás, aproximando');
      expect(ll.first.impresa, isTrue);
      expect(ll.first.destino, 'MDSD');
      expect(ll.first.puesto, isNotEmpty);
      expect(sa.length, 3);
      expect(sa.every((t) => !t.impresa && t.origen == 'MDSD'), isTrue);
      expect(m.horaTexto, '2350');
      expect(m.imprimirTira(sa.first.id, '0010'), isNotNull, reason: 'solo 20 minutos');
      expect(m.imprimirTira(sa.first.id, '0020'), isNull, reason: 'cruza la medianoche');
      expect(sa.first.impresa, isTrue);
      expect(sa.first.hora, '0020');
      expect(m.imprimirTira(sa[1].id, '2355'), isNotNull);
    });
  });

  group('tercera tanda', () {
    final cmp = aerolineaPorCodigo('CMP')!;
    final aal = aerolineaPorCodigo('AAL')!;

    test('sin instrucción espera frente a foxtrot; antes de delta no vale', () {
      final m = motor();
      final a = m.crearLlegada(aerolinea: cmp, puesto: 'P15', id: 'CMP242', distancia: 3000)!;
      m.ejecutar('copa 242 autorizado a aterrizar');
      hasta(m, () => a.fase == Fase.enPista && a.sPista > 400);
      expect(m.ejecutar('copa 242 efectúe giro de 180 en foxtrot abandone pista vía delta'), isFalse);
      expect(m.ultimoError, contains('aún no ha cruzado delta'));
      expect(hasta(m, () => a.fase == Fase.enPista && a.vel == 0 && a.sPista > 1500, 200), isTrue);
      expect(a.pos.dist(m.grafo.nodos['R_F']!), lessThan(2));
      textos(m);
      avanzar(m, 30);
      expect(textos(m), isEmpty, reason: 'espera en silencio');
      expect(a.fase, Fase.enPista);
      m.ejecutar('charlie mike papa 242 bienvenido efectúe giro de 180 en foxtrot abandone pista vía charlie y mantenga fuera de rampa');
      expect(textos(m).last, 'Giro de 180 en foxtrot, abandono pista vía charlie, mantengo fuera de rampa, Copa 242.');
      expect(hasta(m, () => a.fase == Fase.pistaLibre), isTrue);
      expect(a.nodoActual, 'C_1', reason: 'mantiene en charlie justo antes de la rampa');
    });

    test('expedite: rueda más rápido por la pista', () {
      double tarda(String resto) {
        final m = motor();
        final a = m.crearLlegada(aerolinea: cmp, puesto: 'P15', id: 'CMP242', distancia: 3000)!;
        m.ejecutar('copa 242 autorizado a aterrizar');
        giroF(m, a, 'copa 242', resto);
        hasta(m, () => a.fase == Fase.pistaLibre);
        return m.tiempo;
      }

      final normal = tarda('abandone pista vía delta');
      final rapido = tarda('abandone pista vía delta expedite tránsito 5 millas final');
      expect(rapido, lessThan(normal - 15));
    });

    test('tránsito a la vista solo a 6 millas o menos, y luego detrás del tránsito', () {
      final m = motor();
      final s = m.crearSalida(aerolinea: aal, puesto: 'C16', id: 'AAL119')!;
      m.ejecutar('american 119 retroceso aprobado');
      hasta(m, () => s.fase == Fase.listoRodar);
      m.ejecutar('american 119 ruede a punto de espera pista 18');
      hasta(m, () => s.fase == Fase.puntoEspera);
      final l = m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164', distancia: 8 * nm)!;
      m.ejecutar('jetblue 1164 autorizado a aterrizar');
      textos(m);
      m.ejecutar('american 119 tiene tránsito final corto a la vista pista 18');
      expect(textos(m).last, 'Negativo, tránsito no a la vista, American 119.');
      hasta(m, () => l.distFinal < 5.5 * nm);
      m.ejecutar('alfa alfa lima 119 tiene tránsito final corto a la vista pista 18');
      expect(textos(m).last, 'Afirmativo, tránsito en final a la vista, American 119.');
      expect(s.fase, Fase.puntoEspera);
      m.ejecutar('american 119 detrás del tránsito ruede a posición y mantenga pista 18 detrás');
      hasta(m, () => l.fase == Fase.enPista);
      expect(s.fase, Fase.puntoEspera);
      expect(hasta(m, () => s.fase == Fase.alineado, 120), isTrue);
      expect(m.terminado, isFalse);
    });

    test('retroceso corto y largo terminan detrás de la posición', () {
      final m = motor();
      final a = m.crearSalida(aerolinea: dwi, puesto: 'P14', id: 'DWI121')!;
      m.ejecutar('arajet 121 retroceso y encendido de motores aprobado pista 18 efectúe retroceso corto');
      expect(textos(m).last, 'Retroceso y encendido aprobado, retroceso corto, Dominican 121.');
      hasta(m, () => a.fase == Fase.listoRodar);
      expect(a.nodoActual, 'C_P13');
      expect(a.cara, 'N');
      final m2 = motor();
      final b = m2.crearSalida(aerolinea: dwi, puesto: 'P14', id: 'DWI121')!;
      m2.ejecutar('arajet 121 retroceso y encendido aprobado pista 18 efectúe retroceso largo');
      hasta(m2, () => b.fase == Fase.listoRodar);
      expect(b.nodoActual, 'C_L6');
      expect(b.cara, 'N');
      m2.ejecutar('arajet 121 ruede a punto de espera alfa pista 18');
      expect(hasta(m2, () => b.fase == Fase.puntoEspera), isTrue);
      expect(b.nodoActual, 'A_H');
    });

    test('retroceso con otro cruzando por detrás: falta y espera', () {
      final m = motor();
      final l = m.crearLlegada(aerolinea: jbu, puesto: 'P18', id: 'JBU1164', distancia: 3000)!;
      m.ejecutar('jetblue 1164 autorizado a aterrizar');
      giroF(m, l, 'jetblue 1164', 'abandone pista vía delta a posición papa 18');
      final s = m.crearSalida(aerolinea: dwi, puesto: 'P14', id: 'DWI121')!;
      hasta(m, () => l.fase == Fase.rodandoLlegada && l.pos.dist(m.grafo.nodos['C_L7']!) < 60);
      expect(l.fase, Fase.rodandoLlegada);
      final faltas = m.faltas;
      m.ejecutar('arajet 121 retroceso aprobado');
      expect(m.faltas, faltas + 1);
      expect(s.fase, Fase.enPuesto);
      expect(hasta(m, () => s.fase == Fase.listoRodar, 400), isTrue);
      expect(m.terminado, isFalse);
    });

    test('solo el número basta y a la segunda aprende el nombre', () {
      aprendizaje.borrar();
      final m = motor();
      final a = m.crearLlegada(aerolinea: cmp, puesto: 'P15', id: 'CMP121')!;
      expect(m.ejecutar('tropa 121 continúe aproximación'), isTrue);
      expect(m.ejecutar('tropa 121 autorizado a aterrizar pista 18'), isTrue);
      expect(a.autAterrizar, isTrue);
      expect(aprendizaje.alias['tropa'], 'CMP');
      expect(m.puntos, 2);
      aprendizaje.borrar();
    });

    test('ya no hay Red Air y RPB es República', () {
      expect(aerolineaPorCodigo('REA'), isNull);
      expect(aerolineaPorCodigo('RPB')!.nombre, 'República');
      expect(indicativoEscrito('RPB225'), 'República 225');
    });
  });

  group('cuarta tanda', () {
    final cmp = aerolineaPorCodigo('CMP')!;

    test('llegadas: tren con 15 millas, visibles desde 50, de varios cuadrantes', () {
      final m = MotorTorre(const ConfigTorre(idiomaPorAerolinea: false, semilla: 9));
      avanzar(m, 6);
      final ll = m.aviones.where((a) => a.esLlegada).toList()..sort((a, b) => a.distFinal.compareTo(b.distFinal));
      expect(ll.length, greaterThanOrEqualTo(2));
      final a = ll[0], b = ll[1];
      expect(a.distFinal, lessThanOrEqualTo(15 * nm));
      expect(b.distFinal, greaterThan(15 * nm));
      expect(b.llamo, isFalse, reason: 'no llama hasta establecerse en final');
      a.autAterrizar = true;
      hasta(m, () => a.fase == Fase.enPista);
      expect(b.distFinal / nm, closeTo(15, 0.3), reason: 'cuando la primera toca el umbral, la segunda está a 15 millas');
      avanzar(m, 5);
      expect(b.llamo, isTrue);
      expect(m.aviones.where((x) => x.esLlegada).every((x) => x.distFinal <= 50.5 * nm), isTrue);
    });

    test('difícil: todos los puestos ocupados; fácil: parte', () {
      final d = MotorTorre(const ConfigTorre(idiomaPorAerolinea: false, dificultad: Dificultad.dificil, semilla: 4));
      expect(d.aviones.where((a) => a.residente).length, mdsdPuestosCarga.length + mdsdPuestosTerminal.length);
      final f = MotorTorre(const ConfigTorre(idiomaPorAerolinea: false, semilla: 4));
      expect(f.aviones.where((a) => a.residente).length, inInclusiveRange(8, 14));
      avanzar(d, 40);
      final sal = d.aviones.where((a) => a.fase == Fase.enPuesto).toList();
      expect(sal, isNotEmpty, reason: 'un estacionado pide retroceso');
      // la llegada recibe un puesto que hay que liberar
      final ll = d.aviones.firstWhere((a) => a.esLlegada);
      expect(mdsdPuestosCarga.contains(ll.puesto) || mdsdPuestosTerminal.contains(ll.puesto), isTrue);
    });

    test('carga también pide retroceso', () {
      final m = MotorTorre(const ConfigTorre(idiomaPorAerolinea: false, dificultad: Dificultad.dificil, semilla: 11));
      var carga = false;
      for (var i = 0; i < 4000 && !carga; i++) {
        m.tick(0.5);
        for (final a in m.aviones) {
          if (a.fase == Fase.enFinal && a.distFinal < 5000) a.autAterrizar = true;
        }
        carga = m.tiras.any((t) => !t.esLlegada && t.puesto.startsWith('C'));
      }
      expect(carga, isTrue);
    });

    test('expedite pista libre', () {
      final m = motor();
      final a = m.crearLlegada(aerolinea: cmp, puesto: 'P15', id: 'CMP242', distancia: 3000)!;
      m.ejecutar('copa 242 autorizado a aterrizar');
      hasta(m, () => a.fase == Fase.enPista && a.sPista > 500);
      expect(m.ejecutar('copa 242 expedite pista libre'), isFalse, reason: 'aún sin instrucción de abandonar');
      giroF(m, a, 'copa 242');
      textos(m);
      expect(m.ejecutar('copa 242 expedite pista libre'), isTrue);
      expect(textos(m).last, 'Expedite, pista libre, Copa 242.');
      expect(a.expedite, isTrue);
    });

    test('detrás del tránsito sin distintivo, solo tras notificarlo a la vista', () {
      final m = motor();
      final s = m.crearSalida(aerolinea: cmp, puesto: 'C16', id: 'CMP355')!;
      m.ejecutar('copa 355 retroceso aprobado');
      hasta(m, () => s.fase == Fase.listoRodar);
      m.ejecutar('copa 355 ruede a punto de espera alfa pista 18 vía rampa alfa');
      expect(textos(m).last, 'Ruedo a punto de espera alfa pista 18 vía rampa, alfa, Copa 355.');
      hasta(m, () => s.fase == Fase.puntoEspera);
      final l = m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164', distancia: 5 * nm)!;
      m.ejecutar('jetblue 1164 autorizado a aterrizar');
      expect(m.ejecutar('detrás del tránsito ruede a posición y mantenga pista 18 detrás'), isFalse);
      m.ejecutar('copa 355 tiene tránsito final corto a la vista pista 18');
      textos(m);
      expect(m.ejecutar('detrás del tránsito ruede a posición y mantenga pista 18 detrás'), isTrue);
      expect(textos(m).last, 'Ruedo a posición y mantengo detrás, Copa 355.');
      hasta(m, () => l.fase == Fase.enPista);
      expect(s.fase, Fase.puntoEspera);
      expect(hasta(m, () => s.fase == Fase.alineado, 120), isTrue, reason: 'entra cuando el tránsito cruza el umbral');
    });

    test('en el punto de espera, «ruede a posición y mantenga» mal oído no es rodar al punto de espera', () {
      final m = motor();
      final s = m.crearSalida(aerolinea: cmp, puesto: 'C16', id: 'CMP355')!;
      m.ejecutar('copa 355 retroceso aprobado');
      hasta(m, () => s.fase == Fase.listoRodar);
      m.ejecutar('copa 355 ruede a punto de espera pista 18');
      hasta(m, () => s.fase == Fase.puntoEspera);
      textos(m);
      m.ejecutar('copa 355 ruede a punto de espera alfa pista 18');
      expect(textos(m).last, 'Ya estamos en punto de espera alfa pista 18, Copa 355.');
      m.ejecutar('copa 355 ruede posición mantenga pista 18');
      expect(textos(m).last, 'Ruedo a posición y mantengo pista 18, Copa 355.');
      expect(hasta(m, () => s.fase == Fase.alineado, 120), isTrue);
    });

    test('retroceso con una llegada que rodará por detrás: falta', () {
      final m = motor();
      final l = m.crearLlegada(aerolinea: jbu, puesto: 'P16', id: 'JBU1164', distancia: 3000)!;
      m.ejecutar('jetblue 1164 autorizado a aterrizar');
      giroF(m, l, 'jetblue 1164', 'abandone pista vía delta a posición papa 16');
      final s = m.crearSalida(aerolinea: dwi, puesto: 'P14', id: 'DWI121')!;
      final faltas = m.faltas;
      m.ejecutar('dominican 121 retroceso aprobado');
      expect(m.faltas, faltas + 1);
      expect(m.ultimoError, contains('en camino a P-16'));
      expect(s.fase, Fase.enPuesto);
      expect(hasta(m, () => l.fase == Fase.estacionado), isTrue);
      expect(hasta(m, () => s.fase == Fase.listoRodar, 200), isTrue);
    });

    test('el que llega se queda en el puesto y luego pide salida', () {
      final m = MotorTorre(const ConfigTorre(idiomaPorAerolinea: false, semilla: 21));
      avanzar(m, 6);
      final a = m.aviones.firstWhere((x) => x.esLlegada);
      final puesto = a.puesto;
      a.autAterrizar = true;
      hasta(m, () => a.fase == Fase.enPista && a.sPista >= a.pista.sOrdenGiro, 600);
      m.ejecutar('${a.id.substring(3)} giro de 180 en foxtrot abandone pista vía delta a posición ${puesto[0] == 'P' ? 'papa' : (puesto[0] == 'L' ? 'lima' : 'charlie')} ${puesto.substring(1)}');
      for (var i = 0; i < 4000 && !a.residente && !m.terminado; i++) {
        m.tick(0.5);
        for (final b in m.aviones) {
          if (b.fase == Fase.enFinal && b.distFinal < 5000) b.autAterrizar = true;
        }
      }
      expect(m.terminado, isFalse, reason: m.motivoFin);
      expect(a.residente, isTrue);
      expect(m.tira(a.id), isNull);
    });
  });

  group('quinta tanda', () {
    final cmp = aerolineaPorCodigo('CMP')!;
    final ava = aerolineaPorCodigo('AVA')!;
    final ups = aerolineaPorCodigo('UPS')!;

    test('frases de retroceso condicionado', () {
      const act = ['CMP2424', 'JBU212', 'CMP242'];
      var o = interpretar('cmp 2424 transito b738 de copa proximo a rodar detras, luego de transito retroceso y encendido de motores aprobado pista 18', act);
      expect(o.indicativo, 'CMP2424');
      expect(o.trasTransitos, 1);
      expect(o.pista, '18');
      o = interpretar('cmp 2424 tendra dos transitos proximos a rodar detras luego del segundo de jet blue retroceso aprobado pista 18', act);
      expect(o.indicativo, 'CMP2424');
      expect(o.trasTransitos, 2);
      o = interpretar('copa 2424 cuando pase el tránsito Airbus 320 por detrás de su posición retroceso y encendido aprobado', act);
      expect(o.indicativo, 'CMP2424');
      expect(o.trasTransitos, 1);
      o = interpretar('copa 2424 retroceso y encendido aprobado pista 18', act);
      expect(o.trasTransitos, 0);
    });

    test('retroceso luego del tránsito: espera a que pase por detrás y sale solo, sin falta', () {
      final m = motor();
      final s = m.crearSalida(aerolinea: cmp, puesto: 'P16', id: 'CMP2424')!;
      final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU212', distancia: 3000)!;
      m.ejecutar('jetblue 212 autorizado a aterrizar');
      giroF(m, a, 'jetblue 212', 'abandone pista vía charlie');
      hasta(m, () => a.fase == Fase.pistaLibre);
      textos(m);
      expect(m.ejecutar('copa 2424 tránsito A320 de JetBlue próximo a rodar detrás, luego del tránsito retroceso y encendido aprobado pista 18'), isTrue);
      expect(textos(m).last, 'Luego del tránsito, retroceso y encendido aprobado, pista 18, Copa 2424.');
      avanzar(m, 20);
      expect(s.fase, Fase.enPuesto, reason: 'espera al tránsito');
      m.ejecutar('jetblue 212 continúe rodando vía charlie a posición papa 13');
      expect(a.fase, Fase.rodandoLlegada);
      expect(hasta(m, () => s.fase == Fase.retrocediendo, 400), isTrue);
      expect(a.pos.dist(s.pos), greaterThan(40));
      expect(m.faltas, 0);
    });

    test('retroceso luego del tránsito que entra a la posición vecina: espera a que estacione, sin choque', () {
      final m = motor();
      final s = m.crearSalida(aerolinea: cmp, puesto: 'P16', id: 'CMP2424')!;
      final a = m.crearLlegada(aerolinea: jbu, puesto: 'P17', id: 'JBU212', distancia: 3000)!;
      m.ejecutar('jetblue 212 autorizado a aterrizar');
      giroF(m, a, 'jetblue 212', 'abandone pista vía charlie');
      hasta(m, () => a.fase == Fase.pistaLibre);
      textos(m);
      expect(m.ejecutar('copa 2424 tránsito A320 de JetBlue próximo a rodar detrás, luego del tránsito retroceso y encendido aprobado pista 18'), isTrue);
      m.ejecutar('jetblue 212 continúe rodando vía charlie a posición papa 17');
      expect(a.fase, Fase.rodandoLlegada);
      // Mientras el tránsito rueda (también al meterse en P-17) no retrocede.
      hasta(m, () => s.fase != Fase.enPuesto || a.fase == Fase.estacionado || m.terminado, 600);
      expect(m.terminado, isFalse, reason: m.motivoFin);
      expect(a.fase, Fase.estacionado);
      expect(hasta(m, () => s.fase == Fase.listoRodar || m.terminado, 400), isTrue);
      expect(m.terminado, isFalse, reason: m.motivoFin);
      expect(m.faltas, 0);
    });

    test('un retroceso en marcha se detiene si un avión rodando le queda detrás', () {
      final m = motor();
      final s = m.crearSalida(aerolinea: cmp, puesto: 'P16', id: 'CMP2424')!;
      final a = m.crearLlegada(aerolinea: jbu, puesto: 'P17', id: 'JBU212', distancia: 3000)!;
      m.ejecutar('jetblue 212 autorizado a aterrizar');
      giroF(m, a, 'jetblue 212', 'abandone pista vía charlie');
      hasta(m, () => a.fase == Fase.pistaLibre);
      m.ejecutar('jetblue 212 continúe rodando vía charlie a posición papa 17');
      // Retroceso aprobado sin condición con el tránsito ya encima: falta,
      // pero el piloto no se echa encima del otro.
      hasta(m, () => a.pos.dist(m.grafo.nodos['C_P17']!) < 80 || a.fase == Fase.estacionado, 600);
      m.ejecutar('copa 2424 retroceso aprobado');
      expect(hasta(m, () => s.fase == Fase.listoRodar || m.terminado, 600), isTrue);
      expect(m.terminado, isFalse, reason: m.motivoFin);
    });

    test('luego del segundo tránsito: espera a la segunda llegada aunque tarde', () {
      final m = motor();
      final dal = aerolineaPorCodigo('DAL')!;
      final s = m.crearSalida(aerolinea: cmp, puesto: 'P15', id: 'CMP2424')!;
      final a = m.crearLlegada(aerolinea: jbu, puesto: 'L5', id: 'JBU212', distancia: 3000)!;
      final b = m.crearLlegada(aerolinea: dal, puesto: 'L3', id: 'DAL400', distancia: 8000)!;
      m.ejecutar('jetblue 212 autorizado a aterrizar');
      expect(m.ejecutar('copa 2424 tendrá dos tránsitos próximos a rodar detrás, luego del segundo retroceso aprobado'), isTrue);
      var giroA = false, giroB = false, vioA = false;
      for (var t = 0.0; t < 1500 && s.fase == Fase.enPuesto && !m.terminado; t += 0.5) {
        if (a.fase == Fase.enPista && a.sPista >= a.pista.sOrdenGiro && !giroA) {
          giroA = true;
          m.ejecutar('jetblue 212 efectúe giro de 180 en foxtrot abandone pista vía charlie');
        }
        if (b.fase == Fase.enPista && b.sPista >= b.pista.sOrdenGiro && !giroB) {
          giroB = true;
          m.ejecutar('delta 400 efectúe giro de 180 en foxtrot abandone pista vía charlie');
        }
        if (a.fase == Fase.pistaLibre) m.ejecutar('jetblue 212 continúe rodando vía charlie a posición lima 5');
        if (b.fase == Fase.pistaLibre) m.ejecutar('delta 400 continúe rodando vía charlie a posición lima 3');
        if (a.fase == Fase.rodandoLlegada && b.fase == Fase.enFinal && !b.autAterrizar) m.ejecutar('delta 400 autorizado a aterrizar');
        if (a.fase == Fase.estacionado) vioA = true;
        m.tick(0.5);
      }
      expect(m.terminado, isFalse, reason: m.motivoFin);
      expect(vioA, isTrue);
      expect(s.fase, Fase.retrocediendo);
      expect(b.fase, Fase.rodandoLlegada, reason: 'no retrocede antes de que pase la segunda');
      expect(b.pos.dist(s.pos), greaterThan(60));
    });

    test('luego del segundo tránsito: dos salidas que ruedan por detrás', () {
      final m = motor();
      final dal = aerolineaPorCodigo('DAL')!;
      final s = m.crearSalida(aerolinea: cmp, puesto: 'P15', id: 'CMP2424')!;
      final a = m.crearSalida(aerolinea: jbu, puesto: 'P13', id: 'JBU212')!;
      final b = m.crearSalida(aerolinea: dal, puesto: 'P11', id: 'DAL400')!;
      expect(m.ejecutar('copa 2424 tendrá dos tránsitos próximos a rodar detrás, luego del segundo retroceso aprobado pista 18'), isTrue);
      m.ejecutar('jetblue 212 retroceso aprobado cara norte');
      hasta(m, () => a.fase == Fase.listoRodar);
      m.ejecutar('jetblue 212 ruede al punto de espera pista 18');
      hasta(m, () => a.fase == Fase.puntoEspera, 600);
      avanzar(m, 30);
      expect(s.fase, Fase.enPuesto, reason: 'falta el segundo, que aún no ha retrocedido');
      m.ejecutar('delta 400 retroceso aprobado cara norte');
      hasta(m, () => b.fase == Fase.listoRodar);
      m.ejecutar('delta 400 ruede al punto de espera pista 18');
      expect(hasta(m, () => s.fase != Fase.enPuesto || m.terminado, 900), isTrue);
      expect(m.terminado, isFalse, reason: m.motivoFin);
      expect(s.fase, Fase.retrocediendo);
    });

    test('retroceso trabado: el piloto avisa quién lo tiene detrás', () {
      final m = motor();
      final a = m.crearSalida(aerolinea: dwi, puesto: 'P15', id: 'DWI537')!;
      final b = m.crearSalida(aerolinea: jbu, puesto: 'P16', id: 'JBU1164')!;
      m.ejecutar('arajet 537 retroceso aprobado');
      hasta(m, () => a.fase == Fase.listoRodar);
      m.ejecutar('jetblue 1164 retroceso aprobado');
      textos(m);
      avanzar(m, 60);
      expect(b.fase, Fase.enPuesto);
      expect(textos(m), contains(contains('seguimos en posición, tenemos al tránsito Dominican 537 detrás')));
    });

    test('retroceso luego del segundo tránsito', () {
      final m = motor();
      final s = m.crearSalida(aerolinea: cmp, puesto: 'P16', id: 'CMP2424')!;
      final d1 = m.crearSalida(aerolinea: dwi, puesto: 'P18', id: 'DWI537')!;
      final d2 = m.crearSalida(aerolinea: ava, puesto: 'P17', id: 'AVA119')!;
      expect(m.ejecutar('copa 2424 tendrá dos tránsitos próximos a rodar detrás, luego del segundo retroceso aprobado pista 18'), isTrue);
      expect(textos(m).last, contains('Luego del segundo tránsito'));
      // El primero retrocede hacia el sur (cara norte) y pasa por detrás de P-16.
      m.ejecutar('dominican 537 retroceso aprobado cara sur');
      hasta(m, () => d1.fase == Fase.listoRodar);
      m.ejecutar('dominican 537 ruede a punto de espera delta pista 36');
      hasta(m, () => d1.fase == Fase.puntoEspera, 600);
      expect(s.fase, Fase.enPuesto, reason: 'solo ha pasado uno');
      m.ejecutar('avianca 119 retroceso aprobado cara sur');
      hasta(m, () => d2.fase == Fase.listoRodar);
      m.ejecutar('avianca 119 ruede a punto de espera delta pista 36');
      expect(hasta(m, () => s.fase == Fase.retrocediendo, 700), isTrue);
    });

    test('«recibido» y el viento no estorban', () {
      final m = motor();
      final a = m.crearSalida(aerolinea: ava, puesto: 'P15', id: 'AVA119')!;
      textos(m);
      expect(m.ejecutar('avianca 119 recibido'), isTrue);
      expect(textos(m).where((t) => !t.startsWith('avianca')), isEmpty, reason: 'ni error ni respuesta');
      expect(m.faltas, 0);
      expect(m.ejecutar('avianca 119 recibido, retroceso y encendido aprobado'), isTrue);
      expect(a.fase, Fase.retrocediendo);
      final o = interpretar('ups486 pista 18 autorizado a despegar viento 180 grados 10 nudos', ['UPS486', 'AVA180']);
      expect(o.indicativo, 'UPS486');
      expect(o.tiene(Clave.despegar), isTrue);
      expect(o.tiene(Clave.giro180), isFalse);
      final u = m.crearSalida(aerolinea: ups, puesto: 'C5', id: 'UPS486')!;
      u.fase = Fase.alineado;
      expect(m.ejecutar('ups 486 viento 180 10 nudos pista 18 autorizado a despegar'), isTrue);
      expect(u.fase, Fase.despegando);
    });

    test('detenido tras abandonar: «continúe rodando vía delta a posición papa 16»', () {
      final m = motor();
      final a = m.crearLlegada(aerolinea: cmp, puesto: 'P16', id: 'CMP242', distancia: 3000)!;
      m.ejecutar('copa 242 autorizado a aterrizar');
      giroF(m, a, 'copa 242');
      hasta(m, () => a.fase == Fase.pistaLibre);
      textos(m);
      expect(m.ejecutar('cmp 242 continue rodando via delta a posicion papa 16'), isTrue);
      expect(textos(m).last, 'Ruedo a posición P-16 vía delta, Copa 242.');
      expect(a.fase, Fase.rodandoLlegada);
    });

    test('mantenga fuera de rampa: para en delta antes de la rampa y luego rueda', () {
      final m = motor();
      final a = m.crearLlegada(aerolinea: cmp, puesto: 'P16', id: 'CMP242', distancia: 3000)!;
      m.ejecutar('copa 242 autorizado a aterrizar');
      giroF(m, a, 'copa 242', 'abandone pista vía delta y mantenga fuera de rampa');
      expect(hasta(m, () => a.fase == Fase.pistaLibre), isTrue);
      expect(a.nodoActual, 'D_1');
      expect(m.descripcionFase(a), contains('Fuera de rampa'));
      expect(m.ejecutar('copa 242 ruede a posición papa 16'), isTrue);
      expect(hasta(m, () => a.fase == Fase.estacionado, 600), isTrue);
    });

    test('expedite tras la instrucción del giro: solo colaciona eso, aunque no se oiga «expedite»', () {
      final m = motor();
      final a = m.crearLlegada(aerolinea: cmp, puesto: 'P15', id: 'CMP242', distancia: 3000)!;
      m.ejecutar('copa 242 autorizado a aterrizar');
      giroF(m, a, 'copa 242');
      textos(m);
      expect(m.ejecutar('copa 242 pista libre'), isTrue);
      expect(textos(m).last, 'Expedite, pista libre, Copa 242.');
      expect(a.expedite, isTrue);
    });

    test('posición oculta: llamada sin posición, se pide a Operaciones y entonces se ve', () async {
      final m = motor(ocultas: true);
      final a = m.crearLlegada(aerolinea: dwi, puesto: 'L5', id: 'DWI754')!;
      expect(textos(m).last, 'Las Américas Torre, Dominican 754, en final pista 18.');
      expect(m.tira('DWI754')!.puestoVisible, isFalse);
      m.ejecutar('dominican 754 autorizado a aterrizar');
      giroF(m, a, 'dominican 754');
      hasta(m, () => a.fase == Fase.pistaLibre);
      textos(m);
      expect(m.ejecutar('dominican 754 ruede a posición'), isTrue);
      expect(textos(m).last, 'Confirme posición de estacionamiento, Dominican 754.');
      expect(a.fase, Fase.pistaLibre);
      expect(m.ejecutar('dominican 754 ruede a posición papa 13'), isTrue);
      expect(m.ultimoError, contains('Pídasela a Operaciones'));
      expect(a.fase, Fase.pistaLibre);
      final r = await Operaciones().responder('posición dominican 754', m);
      expect(r.texto, 'Torre, Dominican 754, posición L-5.');
      expect(m.tira('DWI754')!.puestoVisible, isTrue);
      expect(m.ejecutar('dominican 754 ruede a posición'), isTrue);
      expect(a.fase, Fase.rodandoLlegada);
    });

    test('al estacionar se va la tirilla azul y sale con el número siguiente', () {
      final m = motor();
      final a = m.crearLlegada(aerolinea: jbu, puesto: 'P15', id: 'JBU212', distancia: 3000)!;
      expect(m.tira('JBU212'), isNotNull);
      m.ejecutar('jetblue 212 autorizado a aterrizar');
      giroF(m, a, 'jetblue 212', 'abandone pista vía delta a posición papa 15');
      expect(hasta(m, () => a.fase == Fase.estacionado, 900), isTrue);
      expect(m.tira('JBU212'), isNull, reason: 'la tirilla azul desaparece al estacionar');
      expect(hasta(m, () => a.residente, 100), isTrue);
      expect(m.planearSalida(a).id, 'JBU213');
    });

    test('retroceso desde el satélite (L-1 a L-4): queda de cara para rodar a alfa', () {
      for (final p in ['L1', 'L2', 'L3', 'L4', 'L5']) {
        for (final frase in ['retroceso aprobado', 'retroceso aprobado pista 18', 'retroceso aprobado cara norte']) {
          final m = motor();
          final a = m.crearSalida(aerolinea: dwi, puesto: p, id: 'DWI537')!;
          m.ejecutar('dominican 537 $frase');
          expect(hasta(m, () => a.fase == Fase.listoRodar, 300), isTrue, reason: '$p $frase');
          textos(m);
          m.ejecutar('dominican 537 ruede a punto de espera alfa pista 18');
          expect(textos(m).last, startsWith('Ruedo a punto de espera alfa'), reason: '$p $frase');
          expect(hasta(m, () => a.fase == Fase.puntoEspera, 900), isTrue, reason: '$p $frase');
        }
      }
    });
  });

  group('intérprete de voz con Haiku', () {
    final cmp = aerolineaPorCodigo('CMP')!;
    test('sin servidor no hay intérprete', () async {
      final ops = Operaciones(servidor: '');
      expect(await ops.interpretarVoz('tropa dos cuatro dos', aviones: const []), isNull);
    });
    test('la frase mal oída se manda con el contexto y vuelve corregida', () async {
      final m = motor();
      m.crearLlegada(aerolinea: cmp, puesto: 'P15', id: 'CMP242');
      const oido = 'tropa 242 lista 18 autorizado a terrizar';
      Map<String, dynamic>? enviado;
      Uri? destino;
      final ops = Operaciones(
        servidor: 'https://ops.example.workers.dev/',
        cliente: MockClient((req) async {
          destino = req.url;
          enviado = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response.bytes(utf8.encode(jsonEncode({'texto': 'Copa 242, pista 18, autorizado a aterrizar'})), 200);
        }),
      );
      final r = await ops.interpretarVoz(oido, aviones: Operaciones.avionesPara(m), pista: m.enUso.nombre);
      expect(destino.toString(), 'https://ops.example.workers.dev/interpretar');
      expect(enviado!['oido'], oido);
      expect((enviado!['aviones'] as List).single['nombre'], 'Copa 242');
      expect(enviado!['posiciones'], contains('papa 15'));
      expect(r, 'Copa 242, pista 18, autorizado a aterrizar');
      expect(m.entiende(r!), isTrue);
      expect(m.ejecutar(r), isTrue);
    });
    test('si el servidor falla o no está seguro, queda la frase original', () async {
      var ops = Operaciones(servidor: 'https://x.workers.dev', cliente: MockClient((_) async => http.Response('{"error":"sin_clave"}', 503)));
      expect(await ops.interpretarVoz('algo raro', aviones: const []), isNull);
      ops = Operaciones(servidor: 'https://x.workers.dev', cliente: MockClient((_) async => http.Response('{"texto":""}', 200)));
      expect(await ops.interpretarVoz('algo raro', aviones: const []), isNull);
    });
    test('entiende() distingue la frase clara de la dudosa', () {
      final m = motor();
      m.crearLlegada(aerolinea: cmp, puesto: 'P15', id: 'CMP242');
      expect(m.entiende('Copa 242 pista 18 autorizado a aterrizar'), isTrue);
      expect(m.entiende('autorizado a aterrizar'), isFalse);
      expect(m.entiende('Copa 242 buenas tardes'), isFalse);
    });
  });

  group('radio de Operaciones (modo de respaldo)', () {
    final aal = aerolineaPorCodigo('AAL')!;
    test('saludo, posición de un vuelo, vuelo desconocido y cierre', () async {
      final m = motor();
      m.crearLlegada(aerolinea: aal, puesto: 'P15', id: 'AAL1114');
      final ops = Operaciones(servidor: '');
      expect(ops.conHaiku, isFalse);
      var r = await ops.responder('adelante operaciones torre américas', m);
      expect(r.texto, 'Torre Américas, Operaciones, adelante.');
      r = await ops.responder('posición American 1114', m);
      expect(r.texto, 'Torre, American 1114, posición P-15.');
      expect(r.hablado, contains('American uno uno uno cuatro'));
      expect(r.hablado, contains('papa 15'));
      r = await ops.responder('posición del uno uno uno cuatro', m);
      expect(r.texto, contains('P-15'), reason: 'solo con el número');
      r = await ops.responder('posición copa 999', m);
      expect(r.texto, contains('no tiene ese vuelo'));
      r = await ops.responder('recibido gracias', m);
      expect(r.texto, 'Operaciones, recibido.');
      expect(ops.historial.length, 8);
    });
    test('conoce también las salidas programadas y los estacionados', () {
      final m = MotorTorre(const ConfigTorre(idiomaPorAerolinea: false, semilla: 5));
      avanzar(m, 5);
      final v = Operaciones.vuelos(m);
      expect(v.any((x) => x.tipo == 'salida'), isTrue);
      expect(v.any((x) => x.tipo == 'estacionado'), isTrue);
      final s = v.firstWhere((x) => x.tipo == 'salida');
      expect(Operaciones.respaldo('posición ${indicativoEscrito(s.id)}', m).texto, contains(posicionEscrita(s.posicion)));
    });
  });

  group('pista 36 con barra de parada en delta', () {
    Avion salida36(MotorTorre m) {
      final a = m.crearSalida(aerolinea: dwi, puesto: 'L5', id: 'DWI537')!;
      m.ejecutar('arajet 537 retroceso aprobado');
      hasta(m, () => a.fase == Fase.listoRodar);
      textos(m);
      return a;
    }

    test('rodaje a delta, entrar con la barra encendida es falta; apagada entra y despega', () {
      final m = motor(pista: '36');
      final a = salida36(m);
      m.ejecutar('arajet 537 ruede al punto de espera delta pista 36 vía delta, mantenga fuera de pista');
      expect(textos(m).last, 'Ruedo a punto de espera delta pista 36 vía delta, mantengo fuera de pista, Dominican 537.');
      expect(hasta(m, () => a.fase == Fase.puntoEspera), isTrue);
      expect(a.nodoActual, 'D_H');
      final antes = m.puntos;
      m.ejecutar('arajet 537 ruede a posición y mantenga pista 36 vía delta, rodaje vía pista aprobado');
      expect(textos(m), contains('Negativo, barra de parada encendida en delta, Dominican 537.'));
      expect(m.faltas, 1);
      expect(m.puntos, antes - 50);
      avanzar(m, 30);
      expect(a.fase, Fase.puntoEspera, reason: 'no cruza la barra encendida');
      m.cambiarBarraDelta();
      expect(m.barraDelta, isFalse);
      textos(m);
      m.ejecutar('arajet 537 ruede a posición y mantenga pista 36 vía delta, rodaje vía pista aprobado');
      expect(textos(m).last, 'Ruedo a posición y mantengo pista 36 vía delta, rodaje vía pista, Dominican 537.');
      expect(hasta(m, () => a.fase == Fase.alineado), isTrue);
      expect(a.pos.dist(m.grafo.nodos['T36']!), lessThan(1));
      m.ejecutar('arajet 537 pista 36 autorizado a despegar');
      expect(textos(m).last, 'Pista 36 autorizado a despegar, Dominican 537.');
      expect(hasta(m, () => a.fase == Fase.enVuelo), isTrue);
      expect(m.faltas, 1);
    });

    test('en inglés: line up and wait runway 36 via delta, taxi via the runway approved', () {
      final m = motor(pista: '36');
      final a = salida36(m);
      m.cambiarBarraDelta(false);
      m.ejecutar('dominican 537 taxi to holding point delta runway three six via delta, hold short of runway');
      expect(textos(m).last, 'Taxi to holding point delta runway 36 via delta, holding short, Dominican 537.');
      expect(hasta(m, () => a.fase == Fase.puntoEspera), isTrue);
      m.ejecutar('dominican 537 line up and wait runway 36 via delta, taxi via the runway approved');
      expect(textos(m).last, 'Line up and wait runway 36 via delta, taxi via the runway, Dominican 537.');
      expect(hasta(m, () => a.fase == Fase.alineado), isTrue);
      m.ejecutar('dominican 537 runway 36 cleared for takeoff');
      expect(textos(m).last, 'Runway 36 cleared for takeoff, Dominican 537.');
      expect(hasta(m, () => a.fase == Fase.enVuelo), isTrue);
      expect(m.faltas, 0);
    });

    test('la barra encendida después de autorizar detiene al avión antes de la pista', () {
      final m = motor(pista: '36');
      final a = salida36(m);
      m.cambiarBarraDelta(false);
      m.ejecutar('arajet 537 ruede al punto de espera delta pista 36 vía delta');
      m.ejecutar('arajet 537 ruede a posición y mantenga pista 36 vía delta, rodaje vía pista aprobado');
      m.cambiarBarraDelta(true);
      avanzar(m, 400);
      expect(a.nodoActual, 'D_H');
      expect(m.pistaOcupada(), isFalse);
      m.cambiarBarraDelta(false);
      expect(hasta(m, () => a.fase == Fase.alineado), isTrue);
    });

    test('llegada en la 36: tras cruzar delta, «bienvenido, abandone pista vía charlie, continúe a posición»', () {
      final m = motor(pista: '36');
      final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164', distancia: 3000)!;
      m.ejecutar('jetblue 1164 pista 36 autorizado a aterrizar');
      hasta(m, () => a.fase == Fase.enPista);
      expect(a.sPista, lessThan(a.pista.sOrdenLibrar));
      textos(m);
      expect(m.ejecutar('jetblue 1164 bienvenido, abandone pista vía charlie, continúe a posición papa 13'), isFalse);
      expect(m.ultimoError, contains('aún no ha cruzado delta'));
      hasta(m, () => a.sPista >= a.pista.sOrdenLibrar);
      expect(a.fase, Fase.enPista);
      expect(m.ejecutar('jetblue 1164 bienvenido, abandone pista vía charlie, continúe a posición papa 13'), isTrue);
      expect(textos(m).last, 'Abandono pista vía charlie, continúo a posición P-13, JetBlue 1164.');
      var paro = false;
      hasta(m, () {
        if (a.fase == Fase.pistaLibre) paro = true;
        return a.fase == Fase.estacionado;
      });
      expect(paro, isFalse);
      expect(a.fase, Fase.estacionado);
    });

    test('llegada en la 36 en inglés, mantenga fuera de rampa', () {
      final m = motor(pista: '36');
      final a = m.crearLlegada(aerolinea: jbu, puesto: 'L2', id: 'JBU1164', distancia: 3000)!;
      m.ejecutar('jetblue 1164 runway 36 cleared to land');
      expect(textos(m).last, 'Runway 36 cleared to land, JetBlue 1164.');
      hasta(m, () => a.fase == Fase.enPista && a.sPista >= a.pista.sOrdenLibrar);
      m.ejecutar('jetblue 1164 welcome, vacate runway via charlie, hold short of ramp');
      expect(textos(m).last, 'Vacate runway via charlie, holding short of ramp, JetBlue 1164.');
      hasta(m, () => a.fase == Fase.pistaLibre);
      expect(a.nodoActual, 'C_1');
      m.ejecutar('jetblue 1164 welcome, continue to position lima 2');
      expect(textos(m).last, 'Taxi to position L-2, JetBlue 1164.');
      expect(hasta(m, () => a.fase == Fase.estacionado), isTrue);
    });
  });

  group('siga tránsito', () {
    test('siga tránsito retrocedido desde C-16 a punto de espera alfa como número 2: no arranca hasta que el otro ruede', () {
      final m = motor();
      final a = m.crearSalida(aerolinea: dwi, puesto: 'C16', id: 'DWI537')!;
      final b = m.crearSalida(aerolinea: jbu, puesto: 'P15', id: 'JBU1164')!;
      m.ejecutar('arajet 537 retroceso aprobado');
      m.ejecutar('jetblue 1164 retroceso aprobado');
      hasta(m, () => a.fase == Fase.listoRodar && b.fase == Fase.listoRodar);
      textos(m);
      m.ejecutar('jetblue 1164 siga tránsito retrocedido desde charlie 16 a punto de espera alfa pista 18 como número 2 para la salida');
      expect(textos(m).last, 'Sigo tránsito retrocedido desde C-16, ruedo a punto de espera alfa pista 18, número 2 para la salida, JetBlue 1164.');
      final quieto = b.pos;
      avanzar(m, 40);
      expect(b.pos.dist(quieto), lessThan(1), reason: 'espera a que el otro ruede');
      m.ejecutar('arajet 537 ruede a punto de espera alfa pista 18');
      expect(hasta(m, () => a.fase == Fase.puntoEspera), isTrue);
      expect(b.pos.dist(quieto), greaterThan(10), reason: 'ya lo sigue');
      avanzar(m, 200);
      expect(m.terminado, isFalse);
      expect(b.nodoEspera, 'A_H');
      expect(a.nodoActual, 'A_H');
    });

    test('siga tránsito sin nadie en frente: negativo', () {
      final m = motor();
      final a = m.crearSalida(aerolinea: dwi, puesto: 'P15', id: 'DWI537')!;
      m.ejecutar('arajet 537 retroceso aprobado');
      hasta(m, () => a.fase == Fase.listoRodar);
      textos(m);
      m.ejecutar('arajet 537 siga tránsito en frente');
      expect(textos(m).last, startsWith('Negativo, no identificamos el tránsito a seguir'));
    });

    test('siga tránsito en frente: toma al que tiene delante', () {
      final m = motor();
      final a = m.crearSalida(aerolinea: dwi, puesto: 'P15', id: 'DWI537')!;
      final b = m.crearSalida(aerolinea: jbu, puesto: 'C16', id: 'JBU1164')!;
      m.ejecutar('jetblue 1164 retroceso aprobado');
      hasta(m, () => b.fase == Fase.listoRodar);
      // Pone a Dominican justo delante de la nariz de JetBlue, rodando.
      a.fase = Fase.rodandoSalida;
      a.pos = b.pos + P(cos(b.rumbo), sin(b.rumbo)) * 120;
      textos(m);
      m.ejecutar('jetblue 1164 siga tránsito en frente al punto de espera alfa pista 18 como número 2 para la salida');
      expect(textos(m).last, 'Sigo tránsito en frente, ruedo a punto de espera alfa pista 18, número 2 para la salida, JetBlue 1164.');
      expect(b.sigueA, 'DWI537');
    });
  });

  group('giro de 180 en foxtrot (inglés y español)', () {
    final fft = aerolineaPorCodigo('FFT')!;
    final cmp = aerolineaPorCodigo('CMP')!;
    for (final frase in [
      'frontier 188 make 180 degrees turn in foxtrot, vacate runway via delta to position L2',
      'frontier 188 make 180 degress trun at foxtrop, vacate runway via delta to position lima 2',
      'frontier one eight eight make one eighty degrees turn at fox trot vacate runway via delta to position lima two',
    ]) {
      test(frase, () {
        final m = motor();
        final a = m.crearLlegada(aerolinea: fft, puesto: 'L2', id: 'FFT188', distancia: 3000)!;
        m.ejecutar('frontier 188 runway 18 cleared to land');
        hasta(m, () => a.fase == Fase.enPista && a.sPista >= a.pista.sOrdenGiro);
        expect(m.ejecutar(frase), isTrue);
        expect(textos(m).last, startsWith('Turning 180 at foxtrot, vacating via delta, to position L-2'));
        hasta(m, () => a.fase == Fase.estacionado, 1500);
        expect(a.fase, Fase.estacionado);
        expect(a.puesto, 'L2');
      });
    }
    test('cmp242 efectúe giro de 180 grados en foxtrop abandone pista vía delta a posición l2', () {
      final m = motor();
      final a = m.crearLlegada(aerolinea: cmp, puesto: 'L2', id: 'CMP242', distancia: 3000)!;
      m.ejecutar('copa 242 pista 18 autorizado a aterrizar');
      hasta(m, () => a.fase == Fase.enPista && a.sPista >= a.pista.sOrdenGiro);
      expect(m.ejecutar('cmp242 efectúe giro de 180 grados en foxtrop abandone pista vía delta a posición l2'), isTrue);
      expect(textos(m).last, startsWith('Giro de 180 en foxtrot, abandono pista vía delta, a posición L-2'));
      hasta(m, () => a.fase == Fase.estacionado, 1500);
      expect(a.fase, Fase.estacionado);
    });
  });

  group('QNH', () {
    test('entre 29.90 y 30.00 y fijo con la semilla', () {
      for (var i = 0; i < 40; i++) {
        final m = motor();
        expect(m.qnh, inInclusiveRange(2990, 3000));
        expect(m.qnhTexto, matches(RegExp(r'^(29\.9\d|30\.00)$')));
      }
    });
    test('el piloto colaciona el QNH dado', () {
      final m = motor();
      final a = m.crearLlegada(aerolinea: aerolineaPorCodigo('CMP')!, puesto: 'L2', id: 'CMP242', distancia: 3000)!;
      expect(m.ejecutar('copa 242 pista 18 autorizado a aterrizar viento 170 grados 8 nudos QNH ${m.qnh}'), isTrue);
      expect(textos(m).last, contains('QNH ${m.qnh}'));
      expect(a.fase, isNot(Fase.estacionado));
      final o = interpretar('frontier 188 runway 18 cleared to land QNH two niner niner five', ['FFT188']);
      expect(o.qnh, 2995);
      expect(o.indicativo, 'FFT188');
      expect(o.tiene(Clave.aterrizar), isTrue);
      expect(interpretar('copa 242 QNH 29.98 pista 18 autorizado a aterrizar', ['CMP242']).qnh, 2998);
    });
  });
}
