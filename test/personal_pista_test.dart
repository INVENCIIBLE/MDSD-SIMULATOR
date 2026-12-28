import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/fraseologia.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';
import 'package:mdsd_simulator/juego/torre/operaciones.dart';
import 'package:mdsd_simulator/juego/torre/personal_pista.dart';
import 'package:mdsd_simulator/screens/juego/hoja_apuntes.dart';
import 'package:mdsd_simulator/screens/juego/personal_pista_screen.dart';
import 'package:mdsd_simulator/services/voz_torre.dart';

EjercicioPersonal uno(String grupo, {String pista = '18', int semilla = 3}) =>
    EjercicioPersonal(nivel: NivelPersonal.facil, soloGrupo: grupo, pista: pista, azar: Random(semilla));

/// Deja correr hasta que se cumpla [listo], sin que aparezcan aviones solos.
bool hasta(EjercicioPersonal e, bool Function() listo, {double max = 1500, List<String>? dicho}) {
  for (var t = 0.0; t < max; t += 0.5) {
    if (listo()) return true;
    e.tick(0.5);
    for (final x in e.tomarTransmisiones()) {
      dicho?.add('${x.quien}: ${x.texto}');
    }
  }
  return listo();
}

void sinAviones(EjercicioPersonal e) => e.sinTrafico = true;

String nombreAv(EjercicioPersonal e) => indicativoEscrito(e.m.aviones.first.id);

/// Un alumno que hace todo bien: marca, saca a la gente a tiempo, reingresa.
void jugarBien(EjercicioPersonal e, List<String> dicho) {
  for (var t = 0.0; t < 3600 && !e.terminado; t += 0.5) {
    e.tick(0.5);
    for (final x in e.tomarTransmisiones()) {
      dicho.add('${x.quien}: ${x.texto}');
    }
    if (e.marcada != e.ocupada) e.marcar(e.ocupada);
    if (e.tiempo % 2 != 0) continue;
    final aviones = e.m.aviones.where((a) => !a.fuera).toList();
    final finales = aviones.where((a) => a.fase == Fase.enFinal).toList();
    final cerca = finales.any((a) => a.distFinal < 7 * nm);
    final espera = aviones.where((a) => a.fase == Fase.puntoEspera).toList();
    final usa = aviones.any((a) => const {Fase.enPista, Fase.librando, Fase.alineando, Fase.alineado, Fase.despegando}.contains(a.fase) || (a.fase == Fase.frustrada));
    final libre = !cerca && !usa && espera.isEmpty;
    for (final p in e.gente) {
      switch (p.estado) {
        case EstadoPersonal.pidePista:
          e.ejecutar('${p.nombre}, recibido, pista en uso ${e.pista}');
        case EstadoPersonal.pideIngreso:
          if (libre) e.ejecutar('${p.nombre}, ingreso a pista aprobado');
        case EstadoPersonal.trabajando:
        case EstadoPersonal.entrando:
        case EstadoPersonal.reingresando:
          if (!libre && e.dentro(p)) {
            final via = p.tipo == TipoPersonal.chequeo ? (p.pos.dist(e.terreno.punto(752)) < p.pos.dist(e.terreno.punto(1401)) || e.pista == '36' ? 'charlie' : 'delta') : null;
            e.ejecutar('${p.nombre}, abandone ${via == null ? 'el borde de pista' : 'pista vía $via'}, tránsito en final');
          }
        case EstadoPersonal.enVerde:
          if (libre) e.ejecutar('${p.nombre}, reingreso aprobado, mantenga la escucha');
        case EstadoPersonal.pideSalir:
          final a = aviones.any((a) => a.nodoEspera == '${p.salida}_H' && (a.fase == Fase.rodandoSalida || a.fase == Fase.puntoEspera));
          if (p.tipo == TipoPersonal.tractor && p.ladoTrabajo < 0 && !libre) {
            if (e.dentro(p)) e.ejecutar('${p.nombre}, abandone el borde de pista, tránsito en final');
            break;
          }
          e.ejecutar(a ? '${p.nombre}, abandone pista vía ${p.salida == 'A' ? 'bravo' : 'charlie'}, tránsito rodando al punto de espera ${p.salida == 'A' ? 'alfa' : 'delta'}' : '${p.nombre} recibido, aprobado como solicitado');
        case EstadoPersonal.saliendo:
          // Un tractor que aún tiene que cruzar espera fuera.
          if (!libre && !p.detenido && !e.dentro(p) && e.ocupada) e.ejecutar('${p.nombre}, mantenga posición');
          if (libre && p.detenido) e.ejecutar('${p.nombre}, continúe');
        default:
          break;
      }
    }
    if (!e.ocupada) {
      for (final a in finales) {
        if (!a.autAterrizar && a.distFinal < 6 * nm) e.ejecutar('${indicativoEscrito(a.id)}, pista ${e.pista}, autorizado para aterrizar');
      }
      if (!usa && !finales.any((a) => a.distFinal < (e.pista == '36' ? 10 : 6) * nm) && espera.isNotEmpty) e.ejecutar('${indicativoEscrito(espera.first.id)}, pista ${e.pista}, autorizado a despegar');
    }
  }
}

void main() {
  group('lo que entiende', () {
    void va(String frase, Set<String> ids, AccionPersonal a, {String? calle, String? pista, bool? motivo}) {
      final o = interpretarPersonal(frase);
      expect(o, isNotNull, reason: frase);
      expect(o!.ids, ids, reason: frase);
      expect(o.accion, a, reason: frase);
      expect(o.calle, calle, reason: frase);
      if (pista != null) expect(o.pista, pista, reason: frase);
      if (motivo != null) expect(o.motivo, motivo, reason: frase);
    }

    test('las frases de wellington', () {
      va('Juliet Tango recibido, pista en uso 18', {'JT'}, AccionPersonal.informarPista, pista: '18');
      va('Juliet Tango, pista en uso uno ocho', {'JT'}, AccionPersonal.informarPista, pista: '18');
      va('julieta tango recibido pista en uso 1.8', {'JT'}, AccionPersonal.informarPista, pista: '18');
      va('Juliet Tango, pista en uso tres seis', {'JT'}, AccionPersonal.informarPista, pista: '36');
      va('Juliet Tango, ingreso a pista aprobado', {'JT'}, AccionPersonal.aprobar);
      va('Juliet Tango recibido, aprobado como solicitado', {'JT'}, AccionPersonal.aprobar);
      va('Juliet Tango, abandone pista vía Bravo, tránsito rodando al punto de espera Alfa', {'JT'}, AccionPersonal.abandonar, calle: 'B', motivo: true);
      va('Juliet Tango abandone pista vía Delta', {'JT'}, AccionPersonal.abandonar, calle: 'D', motivo: false);
      va('Juliet Tango, reingreso aprobado, mantenga la escucha', {'JT'}, AccionPersonal.reingreso);
      va('Mike 22, Mike 23, abandonen el borde de pista, tránsito en final', {'M22', 'M23'}, AccionPersonal.abandonar, motivo: true);
      va('mike veintidós y veintitrés abandonen el borde de pista tránsito para la salida', {'M22', 'M23'}, AccionPersonal.abandonar, motivo: true);
      va('maik dos dos, abandone el borde', {'M22'}, AccionPersonal.abandonar);
      va('mike 22 23 reingreso aprobado', {'M22', 'M23'}, AccionPersonal.reingreso);
      va('Vigilancia, ingreso aprobado vía delta', {'VIG'}, AccionPersonal.aprobar, calle: 'D');
      va('Mantenimiento de pista, aprobado chequeo entre charlie y delta', {'MTO'}, AccionPersonal.aprobar, calle: 'C');
      va('Mantenimiento, mantenga fuera de pista', {'MTO'}, AccionPersonal.mantener);
      va('Juliet Tango, negativo, tránsito en final', {'JT'}, AccionPersonal.mantener);
    });

    test('lo que va para un avión no se confunde', () {
      expect(interpretarPersonal('Copa 242, continúe aproximación, vehículo de mantenimiento en la pista'), isNull);
      expect(interpretarPersonal('charlie mike papa 242 pista 18 autorizado a despegar'), isNull);
      expect(interpretarPersonal('Avianca 119, mantenga posición'), isNull);
    });
  });

  test('Juliet Tango, pista 18: delta, cabecera 36, toda la pista y sale por alfa', () {
    final e = uno('JT');
    sinAviones(e);
    final d = <String>[];
    hasta(e, () => e.gente.single.estado == EstadoPersonal.pidePista, dicho: d);
    expect(d.last, contains('¿me puede indicar cuál pista tiene en uso?'));
    expect(e.ejecutar('Juliet Tango recibido, pista en uso 18'), isTrue);
    e.ejecutar('Juliet Tango, ingreso a pista aprobado');
    final p = e.gente.single;
    expect(p.visible, isTrue);
    expect(e.ocupada, isTrue, reason: 'desde que se aprueba');
    e.marcar(true);
    expect(e.dentro(p), isFalse);
    expect(hasta(e, () => e.dentro(p)), isTrue);
    expect(e.terreno.s(p.pos), closeTo(1380, 60));
    var maxS = 0.0;
    d.clear();
    expect(hasta(e, () {
      maxS = max(maxS, e.terreno.s(p.pos));
      return p.estado == EstadoPersonal.pideSalir;
    }, dicho: d), isTrue);
    expect(maxS, closeTo(e.terreno.largo, 5));
    expect(e.terreno.s(p.pos), closeTo(0, 5));
    expect(d.last, contains('chequeo de pista finalizado sin novedad, autoríceme a abandonar el área vía alfa plataforma'));
    e.ejecutar('Juliet Tango recibido, aprobado como solicitado');
    hasta(e, () => !e.ocupada);
    e.marcar(false);
    expect(hasta(e, () => e.terminado), isTrue);
    expect(e.faltas.map((f) => f.texto), isEmpty);
    expect(e.nota, 100);
  });

  test('con la 36 empieza por la cabecera 18 y termina en delta', () {
    final e = uno('JT', pista: '36');
    sinAviones(e);
    final p = e.gente.single;
    hasta(e, () => p.estado == EstadoPersonal.pidePista);
    e.ejecutar('Juliet Tango, pista en uso 36, ingreso aprobado');
    e.marcar(true);
    final visto = <double>[];
    expect(hasta(e, () {
      if (e.dentro(p)) visto.add(e.terreno.s(p.pos));
      return p.estado == EstadoPersonal.pideSalir;
    }), isTrue);
    expect(visto.indexWhere((s) => s < 10), lessThan(visto.indexWhere((s) => s > 2980)));
    expect(e.terreno.s(p.pos), closeTo(1401, 5));
  });

  test('decirle otra pista es falta y vuelve a preguntar', () {
    final e = uno('VIG');
    hasta(e, () => e.gente.single.estado == EstadoPersonal.pidePista);
    e.ejecutar('Vigilancia, pista en uso 36');
    expect(e.gente.single.estado, EstadoPersonal.pidePista);
    expect(e.faltas.single.texto, contains('la pista en uso es la 18'));
  });

  test('lo sacan por delta al verde y reingresa a seguir donde iba', () {
    final e = uno('JT');
    sinAviones(e);
    final p = e.gente.single;
    hasta(e, () => p.estado == EstadoPersonal.pidePista);
    e.ejecutar('Juliet Tango pista en uso 18');
    e.ejecutar('Juliet Tango ingreso aprobado');
    hasta(e, () => e.dentro(p) && e.terreno.s(p.pos) > 2000);
    final s = e.terreno.s(p.pos);
    e.ejecutar('Juliet Tango, abandone pista vía Delta, tránsito en final');
    expect(p.estado, EstadoPersonal.retirando);
    expect(hasta(e, () => p.estado == EstadoPersonal.enVerde), isTrue);
    expect(e.ocupada, isFalse);
    expect(e.terreno.s(p.pos), closeTo(1450, 1));
    e.ejecutar('Juliet Tango, reingreso aprobado');
    expect(e.ocupada, isTrue);
    expect(hasta(e, () => p.estado == EstadoPersonal.trabajando), isTrue);
    expect(e.terreno.s(p.pos), closeTo(s, 2));
    expect(p.metas.length, 2);
    expect(e.retirosConMotivo, 1);
  });

  test('con un avión rodando a alfa no sale por alfa; por bravo sí', () {
    final e = uno('JT');
    sinAviones(e);
    final p = e.gente.single;
    hasta(e, () => p.estado == EstadoPersonal.pidePista);
    e.ejecutar('Juliet Tango pista en uso 18');
    e.ejecutar('Juliet Tango ingreso aprobado');
    e.marcar(true);
    hasta(e, () => p.estado == EstadoPersonal.pideSalir);
    expect(e.ponerAvion(llegada: false), isTrue);
    expect(e.m.aviones.single.fase, Fase.rodandoSalida);
    e.ejecutar('Juliet Tango aprobado como solicitado');
    expect(p.estado, EstadoPersonal.pideSalir);
    expect(e.faltas.single.texto, contains('salir por alfa'));
    e.ejecutar('Juliet Tango, abandone pista vía Bravo, tránsito rodando al punto de espera Alfa');
    expect(p.estado, EstadoPersonal.saliendo);
    expect(hasta(e, () => p.estado == EstadoPersonal.fuera), isTrue);
    expect(e.terreno.lado(p.pos), lessThan(-75));
    expect(e.faltas.length, 1);
  });

  test('los tractores: solo estorba el que está en el borde, y sale al verde', () {
    for (var s = 1; s < 40; s++) {
      final e = EjercicioPersonal(nivel: NivelPersonal.dificil, pista: '18', azar: Random(s));
      final m22 = e.gente.firstWhere((p) => p.id == 'M22'), m23 = e.gente.firstWhere((p) => p.id == 'M23');
      if (!m22.enBorde || m23.enBorde) continue;
      sinAviones(e);
      final d = <String>[];
      hasta(e, () => m22.estado == EstadoPersonal.pideIngreso, dicho: d);
      expect(d.join('\n'), contains('Mike 22 en el borde de pista y Mike 23 fuera del área de seguridad'));
      e.ejecutar('Mike 22, Mike 23, ingreso aprobado');
      expect(hasta(e, () => m22.estado == EstadoPersonal.trabajando && m23.estado == EstadoPersonal.trabajando), isTrue);
      expect(e.dentro(m22), isTrue);
      expect(e.dentro(m23), isFalse);
      e.tomarTransmisiones();
      e.ejecutar('Mike 22, Mike 23, abandonen el borde de pista, tránsito en final');
      expect(m22.estado, EstadoPersonal.retirando);
      expect(m23.estado, EstadoPersonal.trabajando);
      expect(hasta(e, () => m22.estado == EstadoPersonal.enVerde, max: 30), isTrue);
      expect(e.dentro(m22), isFalse);
      return;
    }
    fail('ninguna semilla dio ese caso');
  });

  test('mantenimiento se queda de 5 a 6 minutos y pide salir', () {
    final e = uno('MTO');
    sinAviones(e);
    final p = e.gente.single;
    hasta(e, () => p.estado == EstadoPersonal.pideIngreso);
    e.ejecutar('Mantenimiento de pista, ingreso aprobado');
    hasta(e, () => p.estado == EstadoPersonal.trabajando);
    final t0 = e.tiempo;
    expect(hasta(e, () => p.estado == EstadoPersonal.pideSalir), isTrue);
    expect(e.tiempo - t0, inInclusiveRange(299, 362));
  });

  group('faltas', () {
    late EjercicioPersonal e;
    late Persona p;
    setUp(() {
      e = uno('JT');
      sinAviones(e);
      p = e.gente.single;
      hasta(e, () => p.estado == EstadoPersonal.pidePista);
      e.ejecutar('Juliet Tango pista en uso 18');
    });

    test('aprobar el ingreso con uno en final cerca: no entra', () {
      e.ponerAvion(llegada: true);
      e.m.aviones.single.distFinal = 3 * nm;
      e.ejecutar('Juliet Tango ingreso aprobado');
      expect(p.estado, EstadoPersonal.pideIngreso);
      expect(e.faltas.single.texto, contains('en final'));
    });

    test('despegar o aterrizar con él en la pista', () {
      e.ejecutar('Juliet Tango ingreso aprobado');
      e.marcar(true);
      hasta(e, () => e.dentro(p));
      e.ponerAvion(llegada: false);
      hasta(e, () => e.m.aviones.single.fase == Fase.puntoEspera, max: 200);
      final a = e.m.aviones.single;
      e.ejecutar('${nombreAv(e)} pista 18 autorizado a despegar');
      e.tomarTransmisiones();
      expect(a.fase, Fase.puntoEspera);
      expect(e.faltas.length, 1);
      a.fuera = true;
      e.ponerAvion(llegada: true);
      final b = e.m.aviones.last;
      e.ejecutar('${indicativoEscrito(b.id)} pista 18 autorizado para aterrizar');
      expect(e.faltas.length, 2);
      hasta(e, () => b.fase == Fase.frustrada, max: 400);
      expect(b.fase, Fase.frustrada);
      expect(e.faltas.length, 3);
      expect(e.idasAlAire, 1);
    });

    test('no poner el marcador, y dejarlo puesto', () {
      e.ejecutar('Juliet Tango ingreso aprobado');
      hasta(e, () => false, max: margenMarcar + 5);
      expect(e.faltas.single.grave, isFalse);
      e.marcar(true);
      hasta(e, () => e.dentro(p));
      e.ejecutar('Juliet Tango abandone pista vía charlie');
      hasta(e, () => p.estado == EstadoPersonal.enVerde);
      hasta(e, () => false, max: margenDesmarcar + 5);
      expect(e.faltas.length, 2);
      expect(e.nota, 90);
    });
  });

  group('el avión que llega', () {
    late EjercicioPersonal e;
    late Persona p;
    late Avion a;
    late String av;
    List<String> di(String t) {
      e.ejecutar(t);
      return [for (final x in e.tomarTransmisiones()) '${x.quien}: ${x.texto}'];
    }

    void llegar(String pista) {
      e = uno('JT', pista: pista);
      sinAviones(e);
      p = e.gente.single;
      hasta(e, () => p.estado == EstadoPersonal.pidePista);
      e.ponerAvion(llegada: true);
      a = e.m.aviones.single;
      av = indicativoEscrito(a.id);
      e.tomarTransmisiones();
    }

    void entrar() {
      a.distFinal = 14 * nm;
      e.ejecutar('Juliet Tango pista en uso ${e.pista}, ingreso aprobado');
      e.marcar(true);
      expect(hasta(e, () => e.dentro(p), max: 200), isTrue);
    }

    test('continúe aproximación con viento y QNH: lo colaciona y no hay falta', () {
      llegar('18');
      entrar();
      e.m.qnh = 2998;
      for (final f in [
        '$av, continúe aproximación pista 18, viento 180 grados 5 nudos, QNH 29 decimal 98',
        '$av continúe aproximación pista uno ocho viento uno ocho cero grados cinco nudos QNH dos nueve decimal nueve ocho',
        e.fraseContinue(av),
      ]) {
        final d = di(f).join('\n');
        expect(e.m.ultimaAccion, Accion.continuarAprox, reason: f);
        expect(d, contains('Continúo aproximación pista 18, QNH 2998'), reason: d);
        expect(d, isNot(contains('Ojo')));
      }
      expect(e.faltas, isEmpty);
      expect(a.autAterrizar, isFalse);
      expect(di('$av continúe aproximación pista 36').join(), contains('Negativo, estamos en final pista 18'));
    });

    test('autorizar con personal: falta, lo explica y no vale hasta repetirla', () {
      llegar('18');
      entrar();
      final d = di('$av, pista 18, autorizado para aterrizar').join('\n');
      expect(e.faltas.single.grave, isTrue);
      expect(d, contains('continuar la aproximación'));
      expect(e.explicacion, contains('puede entender'));
      expect(a.autAterrizar, isFalse);
      di('$av, continúe aproximación pista 18');
      expect(e.explicacion, isNull);
      di('Juliet Tango abandone pista vía delta, tránsito en final');
      hasta(e, () => !e.ocupada, max: 300);
      e.marcar(false);
      di('$av, pista 18, autorizado para aterrizar');
      expect(a.autAterrizar, isTrue);
      expect(hasta(e, () => a.fase == Fase.enPista, max: 500), isTrue);
      expect(e.faltas.length, 1);
    });

    for (final pista in ['18', '36']) {
      test('pista $pista: al que aterrizó, al gate que diga la torre', () {
        for (final (cuando, frase, gate) in [
          (Fase.pistaLibre, 'ruede a posición Lima 5', 'L5'),
          (Fase.pistaLibre, 'proceda al gate 14', 'P14'),
          (Fase.enPista, 'ruede a posición papa 16', 'P16'),
          (Fase.enPista, 'abandone pista vía charlie, ruede a posición lima 2', 'L2'),
          (Fase.rodandoLlegada, 'vaya al gate 7', 'L7'),
        ]) {
          llegar(pista);
          a.distFinal = 3 * nm;
          di('$av, pista $pista, autorizado para aterrizar');
          expect(hasta(e, () => a.fase == cuando, max: 600), isTrue, reason: '$cuando');
          final d = di('$av, $frase').join('\n');
          expect(a.puesto, gate, reason: d);
          expect(d, isNot(contains('Negativo')));
          expect(hasta(e, () => a.fase == Fase.estacionado, max: 900), isTrue, reason: '$frase ${a.fase} $d');
          expect(a.pos.dist(e.m.grafo.nodos['P_$gate']!), lessThan(5));
          expect(e.faltas, isEmpty, reason: '${e.faltas.map((f) => f.texto)}');
        }
      });
    }

    test('gate que no existe u ocupado: el piloto lo dice; si no le dicen nada, rueda solo', () {
      llegar('18');
      a.distFinal = 3 * nm;
      di('$av, pista 18, autorizado para aterrizar');
      hasta(e, () => a.fase == Fase.pistaLibre, max: 600);
      e.m.estacionarEn('L6');
      e.tomarTransmisiones();
      expect(di('$av, ruede a posición lima 6').join(), contains('está ocupada'));
      expect(di('$av, ruede a posición papa 30').join(), contains('no existe'));
      expect(hasta(e, () => a.fase == Fase.rodandoLlegada, max: esperaGate + 5), isTrue);
    });

    test('a x4 corre cuatro veces y el plazo del marcador sigue en tiempo real', () {
      llegar('18');
      a.fuera = true;
      e.ejecutar('Juliet Tango pista en uso 18, ingreso aprobado');
      e.velocidad = 4;
      final t0 = e.tiempo;
      for (var i = 0; i < 40; i++) {
        e.tick(0.5);
      }
      expect(e.tiempo - t0, closeTo(80, 0.01));
      expect(e.faltas, isEmpty);
      for (var i = 0; i < 20; i++) {
        e.tick(0.5);
      }
      expect(e.faltas.single.grave, isFalse);
    });
  });

  test('un avión en la pista: el aprobado espera fuera hasta que quede libre', () {
    final e = uno('JT');
    sinAviones(e);
    final p = e.gente.single;
    hasta(e, () => p.estado == EstadoPersonal.pidePista);
    e.ejecutar('Juliet Tango pista en uso 18');
    e.ejecutar('Juliet Tango ingreso aprobado');
    hasta(e, () => false, max: 5);
    e.ponerAvion(llegada: true);
    final a = e.m.aviones.single..distFinal = 1.5 * nm;
    a.autAterrizar = true;
    final d = <String>[];
    hasta(e, () => a.fase == Fase.enPista && a.vel < 60, dicho: d);
    expect(e.dentro(p), isFalse);
    expect(d.join('\n'), contains('mantengo fuera de pista'));
  });

  for (final n in NivelPersonal.values) {
    for (final pista in ['18', '36']) {
      test('${n.nombre}, pista $pista: haciéndolo bien se termina sin faltas graves', () {
        for (var s = 1; s <= 6; s++) {
          final e = EjercicioPersonal(nivel: n, pista: pista, azar: Random(s));
          final d = <String>[];
          jugarBien(e, d);
          expect(e.m.terminado, isFalse, reason: '${e.m.motivoFin} semilla $s');
          expect(e.terminado, isTrue, reason: 'semilla $s: ${e.gente.map((p) => '${p.id} ${p.estado}')} ${e.m.aviones.map((a) => '${a.id} ${a.fase}')}\n${d.reversed.take(12).join('\n')}');
          expect(e.faltas.where((f) => f.grave).map((f) => f.texto), isEmpty, reason: 'semilla $s');
          expect(e.m.aterrizados + e.m.despegados, greaterThan(0), reason: 'semilla $s sin aviones');
          expect(d.any((x) => x.contains('No se entendió')), isFalse);
        }
      });
    }
  }

  test('cuántos llaman según la dificultad', () {
    int grupos(NivelPersonal n) => EjercicioPersonal(nivel: n, azar: Random(5)).gente.map((p) => p.id.startsWith('M2') ? 'MIKE' : p.id).toSet().length;
    expect(NivelPersonal.values.map(grupos), [1, 3, 4]);
  });

  group('pantalla', () {
    Future<void> abrir(WidgetTester t, Size tam) async {
      t.view.physicalSize = tam;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: PersonalPistaScreen(voz: VozTorre(activa: false), ops: Operaciones(servidor: ''), semilla: 4)));
      await t.ensureVisible(find.byKey(const Key('empezarPersonal')));
      await t.tap(find.byKey(const Key('empezarPersonal')));
      await t.pump();
    }

    for (final tam in [const Size(390, 844), const Size(1280, 800)]) {
      testWidgets('marcar, escribir a la radio y terminar (${tam.width.toInt()} px)', (t) async {
        await abrir(t, tam);
        expect(find.byKey(const Key('mapaPersonal')), findsOneWidget);
        await t.tap(find.byKey(const Key('marcarOcupada')));
        await t.pump();
        expect(find.text('PISTA OCUPADA'), findsOneWidget);
        for (final k in ['velocidad4', 'verNombres']) {
          await t.ensureVisible(find.byKey(Key(k)));
          await t.tap(find.byKey(Key(k)));
          await t.pump();
        }
        expect(find.text('Mostrar nombres'), findsOneWidget);
        await t.ensureVisible(find.byKey(const Key('escribirPersonal')));
        await t.enterText(find.byKey(const Key('escribirPersonal')), 'Copa 9 autorizado');
        await t.testTextInput.receiveAction(TextInputAction.done);
        await t.pump(const Duration(milliseconds: 200));
        expect(find.textContaining('TORRE: '), findsOneWidget);
        await t.tap(find.byKey(const Key('terminarPersonal')));
        await t.pump();
        expect(find.textContaining('de 100'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('la hoja: escribir donde sea, poner X, cambiarla, borrarla y plegar', (t) async {
      await abrir(t, const Size(1280, 800));
      final hoja = t.widget<HojaApuntes>(find.byType(HojaApuntes)).apuntes;
      final o = t.getTopLeft(find.byKey(const Key('papel')));
      await t.tapAt(o + const Offset(30, 40));
      await t.pump();
      await t.pump();
      expect(hoja.escribiendo, isTrue);
      t.testTextInput.enterText('Mike 22');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pump();
      await t.pump();
      t.testTextInput.enterText('alfa-delta');
      await t.pump();
      expect(hoja.textos, ['Mike 22', 'alfa-delta']);
      await t.tap(find.byKey(const ValueKey('util_equis')));
      await t.pump();
      await t.tapAt(o + const Offset(45, 130));
      await t.pump();
      expect((hoja.equis, hoja.circulos), (1, 0));
      await t.tapAt(o + const Offset(45, 130));
      await t.pump();
      expect((hoja.equis, hoja.circulos), (0, 1));
      await t.tap(find.byKey(const Key('plegarHoja')));
      await t.pump();
      expect(find.byType(HojaApuntes), findsNothing);
      await t.tap(find.byKey(const Key('verHoja')));
      await t.pump();
      expect(hoja.textos, ['Mike 22', 'alfa-delta']);
      await t.tap(find.byKey(const ValueKey('util_borrar')));
      await t.pump();
      await t.tapAt(o + const Offset(45, 130));
      await t.pump();
      expect(hoja.circulos, 0);
      expect(t.takeException(), isNull);
    });
  });
}
