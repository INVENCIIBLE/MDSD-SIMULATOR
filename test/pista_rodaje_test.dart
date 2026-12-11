import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/fraseologia.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';

// Fraseología de pista y rodaje (2026-12-11): line up and wait vía delta con
// backtrack, expedite taxi, vacate via alfa e ida al aire ordenada.

MotorTorre motor({String pista = '36', IdiomaPractica idioma = IdiomaPractica.mixto, bool porAerolinea = false}) => MotorTorre(ConfigTorre(
    idiomaPorAerolinea: porAerolinea, idioma: idioma, pistaEnUso: pista, semilla: 7, traficoAutomatico: false, posicionesOcultas: false));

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

List<String> textos(MotorTorre m) => m.tomarTransmisiones().map((t) => t.texto).toList();

void main() {
  final dwi = aerolineaPorCodigo('DWI')!;
  final cmp = aerolineaPorCodigo('CMP')!;
  final jbu = aerolineaPorCodigo('JBU')!;

  /// Salida de la 36 detenida en el punto de espera delta, barra apagada.
  Avion enDelta(MotorTorre m) {
    final a = m.crearSalida(aerolinea: dwi, puesto: 'L5', id: 'DWI537')!;
    m.ejecutar('dominican 537 push back and start up approved');
    hasta(m, () => a.fase == Fase.listoRodar);
    m.ejecutar('dominican 537 taxi to holding point delta runway 36 via delta');
    expect(hasta(m, () => a.fase == Fase.puntoEspera), isTrue);
    expect(a.nodoActual, 'D_H');
    m.cambiarBarraDelta(false);
    textos(m);
    return a;
  }

  group('line up and wait vía delta con backtrack', () {
    const variantes = [
      'dominican 537 line up and wait runway 36 via delta back taxi approved',
      'dominican 537 line up and wait runway 36 via delta, back taxi approved',
      'dominican 537 line up and wait runway three six via delta, backtrack approved',
      'dominican 537 line up and wait runway 36 taxi via the runway approved',
      'dominican 537 line up and wait runway 36 via delta, taxi via the runway approved',
      'dominican 537 via delta line up and wait runway 36, back track approved',
      'dominican 537 back taxi and line up runway 36 via delta and wait',
      'dominican 537 backtrack runway 36 line up and wait',
      'dominican 537 runway 36 via delta, back taxi, line up and wait',
      'dominican 537 lineup and wait runway 36 via delta back taxi approved',
      'dominican 537 line up and wait runway 36 via delta, taxi on the runway approved',
      'dominican 537 line up and wait runway 36 via delta, taxi down the runway approved',
      'dominican 537 taxi into position and hold runway 36 via delta, back taxi approved',
      'dominican 537 back taxi runway 36 via delta approved, line up and wait',
      'dominican 537 back taxi approved runway 36',
      'dominican 537 taxi via the runway approved, line up and wait runway 36',
      'dominican 537 ruede a posición y mantenga pista 36 vía delta, backtrack aprobado',
      'dominican 537 ruede a posición y mantenga pista 36 vía delta, rodaje vía pista aprobado',
      'dominican 537 ruede a posición y mantenga pista 36 vía delta, rodaje por la pista aprobado',
      'dominican 537 alinee y mantenga pista 36 vía delta, backtrack aprobado',
      'dominican 537 entre a pista 36 vía delta y mantenga, rodaje en sentido contrario aprobado',
      'dominican 537 vía delta, retroceda por la pista, ruede a posición y mantenga pista 36',
      'dominican 537 backtrack aprobado pista 36',
    ];
    for (final v in variantes) {
      test(v, () {
        final m = motor();
        final a = enDelta(m);
        expect(m.ejecutar(v), isTrue, reason: m.ultimoError);
        final t = textos(m);
        expect(t.last, isNot(startsWith('Negativo')), reason: t.join(' | '));
        expect(t.last, isNot(startsWith('Ya estamos')), reason: t.join(' | '));
        expect(hasta(m, () => a.fase == Fase.alineado), isTrue, reason: '${a.fase}');
        expect(a.pos.dist(m.grafo.nodos['T36']!), lessThan(1));
        avanzar(m, 20);
        expect(a.fase, Fase.alineado, reason: 'mantiene: no despega sin autorización');
        expect(m.faltas, 0);
      });
    }

    test('colación en inglés con back taxi', () {
      final m = motor();
      enDelta(m);
      m.ejecutar('dominican 537 line up and wait runway 36 via delta back taxi approved');
      expect(textos(m).last, 'Line up and wait runway 36 via delta, backtrack approved, Dominican 537.');
    });

    test('colación en español con backtrack', () {
      final m = motor();
      enDelta(m);
      m.ejecutar('dominican 537 ruede a posición y mantenga pista 36 vía delta, backtrack aprobado');
      expect(textos(m).last, 'Ruedo a posición y mantengo pista 36 vía delta, backtrack aprobado, Dominican 537.');
    });

    const despegues = [
      'dominican 537 runway 36 via delta, back taxi approved, cleared for takeoff',
      'dominican 537 back taxi runway 36 via delta, runway 36 cleared for takeoff, wind 350 degrees 8 knots',
      'dominican 537 taxi via the runway approved, runway 36 cleared for takeoff',
      'dominican 537 vía delta, backtrack aprobado, pista 36 autorizado a despegar',
      'dominican 537 rodaje vía pista aprobado, pista 36 autorizado a despegar, viento 350 grados 8 nudos',
    ];
    for (final v in despegues) {
      test('rodar y despegar: $v', () {
        final m = motor();
        final a = enDelta(m);
        expect(m.ejecutar(v), isTrue, reason: m.ultimoError);
        final t = textos(m).last;
        expect(t, anyOf(contains('cleared for takeoff'), contains('autorizado a despegar')));
        expect(t, anyOf(contains('backtrack'), contains('taxi via the runway'), contains('rodaje vía pista')));
        expect(hasta(m, () => a.fase == Fase.enVuelo), isTrue);
        expect(m.faltas, 0);
      });
    }

    test('con la barra encendida sigue siendo falta', () {
      final m = motor();
      final a = enDelta(m);
      m.cambiarBarraDelta(true);
      m.ejecutar('dominican 537 line up and wait runway 36 via delta back taxi approved');
      expect(m.faltas, 1);
      avanzar(m, 30);
      expect(a.fase, Fase.puntoEspera);
    });
  });

  group('expedite taxi', () {
    const variantes = [
      'dominican 537 expedite taxi',
      'dominican 537 expedite taxi due to traffic 7 miles on final',
      'dominican 537 expedite taxi, traffic seven miles final',
      'dominican 537 expedite your taxi due to landing traffic',
      'dominican 537 expedite taxi due to traffic on short final',
      'dominican 537 expedite taxi due to departing traffic behind you',
      'dominican 537 expedite rodaje debido a tránsito a 7 millas en final',
      'dominican 537 agilice el rodaje, tránsito en final corto',
      'dominican 537 expedite el rodaje por tránsito a 5 millas',
    ];
    for (final v in variantes) {
      test(v, () {
        final m = motor(pista: '18');
        final a = m.crearSalida(aerolinea: dwi, puesto: 'L5', id: 'DWI537')!;
        m.ejecutar('dominican 537 retroceso aprobado');
        hasta(m, () => a.fase == Fase.listoRodar);
        m.ejecutar('dominican 537 ruede a punto de espera alfa pista 18');
        avanzar(m, 10);
        expect(a.fase, Fase.rodandoSalida);
        final ruta = List.of(a.ruta);
        textos(m);
        expect(m.ejecutar(v), isTrue, reason: m.ultimoError);
        expect(textos(m).last, anyOf('Expediting taxi, Dominican 537.', 'Expedito rodaje, Dominican 537.'));
        expect(a.expedite, isTrue);
        expect(a.ruta, ruta, reason: 'no cambia la ruta');
        avanzar(m, 4);
        expect(a.vel, greaterThan(velRodaje + 1), reason: 'va más rápido que de costumbre');
        expect(hasta(m, () => a.fase == Fase.puntoEspera), isTrue);
        expect(a.expedite, isFalse, reason: 'al llegar vuelve a lo normal');
      });
    }

    test('llega antes que sin expedite', () {
      double tiempo(bool rapido) {
        final m = motor(pista: '18');
        final a = m.crearSalida(aerolinea: dwi, puesto: 'L5', id: 'DWI537')!;
        m.ejecutar('dominican 537 retroceso aprobado');
        hasta(m, () => a.fase == Fase.listoRodar);
        m.ejecutar('dominican 537 ruede a punto de espera alfa pista 18${rapido ? ', expedite' : ''}');
        final t0 = m.tiempo;
        hasta(m, () => a.fase == Fase.puntoEspera);
        return m.tiempo - t0;
      }

      expect(tiempo(true), lessThan(tiempo(false) * 0.8));
    });

    test('llegada rodando a su posición', () {
      final m = motor(pista: '36');
      final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164', distancia: 3000)!;
      m.ejecutar('jetblue 1164 runway 36 cleared to land');
      hasta(m, () => a.fase == Fase.enPista && a.sPista >= a.pista.sOrdenLibrar);
      m.ejecutar('jetblue 1164 vacate runway via charlie, taxi to position papa 13');
      hasta(m, () => a.fase == Fase.rodandoLlegada);
      avanzar(m, 3);
      textos(m);
      expect(m.ejecutar('jetblue 1164 expedite taxi due to traffic behind you'), isTrue);
      expect(textos(m).last, 'Expediting taxi, JetBlue 1164.');
      expect(hasta(m, () => a.fase == Fase.estacionado), isTrue);
    });
  });

  group('vacate runway via alfa (36)', () {
    Avion llegada(MotorTorre m, [String puesto = 'L6']) =>
        m.crearLlegada(aerolinea: jbu, puesto: puesto, id: 'JBU1164', distancia: 3000)!;

    test('vacate runway via alfa and hold short of the ramp: rueda hasta el final y sale por A', () {
      final m = motor();
      final a = llegada(m);
      m.ejecutar('jetblue 1164 runway 36 cleared to land');
      hasta(m, () => a.fase == Fase.enPista && a.sPista >= a.pista.sOrdenLibrar);
      textos(m);
      expect(m.ejecutar('jetblue 1164 vacate runway via alfa and hold short of the ramp'), isTrue, reason: m.ultimoError);
      expect(textos(m).last, 'Vacate runway via alfa, holding short of ramp, JetBlue 1164.');
      expect(hasta(m, () => a.fase == Fase.pistaLibre), isTrue);
      expect(a.salida!.calle, 'A');
      expect(a.nodoActual, 'A_H');
      expect(m.pistaOcupada(), isFalse);
      m.ejecutar('jetblue 1164 taxi to position lima 6');
      expect(hasta(m, () => a.fase == Fase.estacionado), isTrue);
    });

    test('vacate runway via alfa and taxi to position L6: no se detiene', () {
      final m = motor();
      final a = llegada(m);
      m.ejecutar('jetblue 1164 runway 36 cleared to land');
      hasta(m, () => a.fase == Fase.enPista && a.sPista >= a.pista.sOrdenLibrar);
      textos(m);
      expect(m.ejecutar('jetblue 1164 vacate runway via alfa and taxi to position L6'), isTrue, reason: m.ultimoError);
      expect(textos(m).last, 'Vacate runway via alfa, continue to position L-6, JetBlue 1164.');
      var paro = false;
      hasta(m, () {
        if (a.fase == Fase.pistaLibre) paro = true;
        return a.fase == Fase.estacionado;
      });
      expect(paro, isFalse);
      expect(a.salida!.calle, 'A');
      expect(a.fase, Fase.estacionado);
    });

    const variantes = [
      'jetblue 1164 vacate runway via alfa and hold short of the ramp',
      'jetblue 1164 vacate via alpha, hold short of ramp',
      'jetblue 1164 welcome, vacate runway via alfa, hold short of the ramp',
      'jetblue 1164 vacate runway via alfa and taxi to position L6',
      'jetblue 1164 vacate via alfa, taxi to position lima 6',
      'jetblue 1164 vacate runway via alfa then taxi to position lima six',
      'jetblue 1164 abandone pista vía alfa y mantenga fuera de rampa',
      'jetblue 1164 bienvenido, abandone pista vía alfa, continúe a posición L-6',
      'jetblue 1164 abandone vía alfa, ruede a posición lima 6',
    ];
    for (final v in variantes) {
      test(v, () {
        final m = motor();
        final a = llegada(m);
        m.ejecutar('jetblue 1164 runway 36 cleared to land');
        hasta(m, () => a.fase == Fase.enPista && a.sPista >= a.pista.sOrdenLibrar);
        textos(m);
        expect(m.ejecutar(v), isTrue, reason: m.ultimoError);
        expect(textos(m).last, isNot(startsWith('Negativo')));
        expect(hasta(m, () => a.fase == Fase.pistaLibre || a.fase == Fase.estacionado), isTrue);
        expect(a.salida!.calle, 'A');
      });
    }

    test('dicho con la autorización de aterrizaje', () {
      final m = motor();
      final a = llegada(m);
      m.ejecutar('jetblue 1164 runway 36 cleared to land, vacate via alfa and taxi to position L6');
      expect(textos(m).last, 'Runway 36 cleared to land, will vacate via alfa, then to position L-6, JetBlue 1164.');
      expect(hasta(m, () => a.fase == Fase.estacionado), isTrue);
      expect(a.salida!.calle, 'A');
    });

    test('en final, antes de aterrizar: vacate via alfa and hold short of the ramp', () {
      final m = motor();
      final a = llegada(m);
      m.ejecutar('jetblue 1164 runway 36 cleared to land');
      m.ejecutar('jetblue 1164 vacate runway via alfa and hold short of the ramp');
      expect(textos(m).last, 'Will vacate via alfa, holding short of ramp, JetBlue 1164.');
      expect(hasta(m, () => a.fase == Fase.pistaLibre), isTrue);
      expect(a.nodoActual, 'A_H');
    });
  });

  group('ida al aire ordenada', () {
    Avion enFinal(MotorTorre m) => m.crearLlegada(aerolinea: cmp, puesto: 'P13', id: 'CMP240', distancia: 5 * nm)!;

    test('cmp 240 ida al aire, continúe rumbo de pista 3000 pies, y contacte 119.3', () {
      final m = motor(pista: '18');
      final a = enFinal(m);
      textos(m);
      expect(m.ejecutar('copa 240 ida al aire, continúe rumbo de pista 3000 pies, y contacte 119.3'), isTrue, reason: m.ultimoError);
      expect(textos(m).last, 'Ida al aire, rumbo de pista, 3000 pies, contacto 119 decimal 3, Copa 240.');
      expect(a.fase, Fase.frustrada);
      expect(a.transferido, isTrue);
      var maxAlt = 0.0;
      expect(hasta(m, () {
        if (a.fase == Fase.frustrada) maxAlt = a.altitud > maxAlt ? a.altitud : maxAlt;
        return a.fase == Fase.enFinal;
      }), isTrue);
      expect(maxAlt, closeTo(3000, 1));
      expect(a.distFinal, greaterThan(9 * nm), reason: 'la aproximación lo devuelve más largo');
      expect(m.faltas, 0);
    });

    test('2000 pies y luego, aparte, contacte 119.3', () {
      final m = motor(pista: '18');
      final a = enFinal(m);
      textos(m);
      m.ejecutar('copa 240 ida al aire, continúe rumbo de pista 2000 pies');
      expect(textos(m).last, 'Ida al aire, rumbo de pista, 2000 pies, Copa 240.');
      expect(a.transferido, isFalse);
      avanzar(m, 150);
      expect(a.altitud, closeTo(2000, 1));
      expect(m.ejecutar('copa 240 contacte 119.3'), isTrue, reason: m.ultimoError);
      expect(textos(m).last, '119 decimal 3, Copa 240.');
      expect(a.transferido, isTrue);
      expect(a.fuera, isFalse, reason: 'sigue en la ida al aire, no desaparece');
    });

    const variantes = [
      ('copa 240 go around, fly runway heading, climb 3000 feet, contact 119.3', 3000, true),
      ('copa 240 go around, runway heading, 2000 feet', 2000, false),
      ('copa 240 go around, maintain runway heading, two thousand feet, contact departure 119.3', 2000, true),
      ('copa 240 ida al aire, rumbo de pista, dos mil pies', 2000, false),
      ('copa 240 efectúe ida al aire, mantenga rumbo de pista, tres mil pies y contacte 119 decimal 3', 3000, true),
      ('copa 240 ida al aire, continúe rumbo de pista, 2000 pies', 2000, false),
      ('copa 240 ida al aire', 3000, false),
    ];
    for (final (v, alt, contacto) in variantes) {
      test(v, () {
        final m = motor(pista: '36');
        final a = enFinal(m);
        expect(m.ejecutar(v), isTrue, reason: m.ultimoError);
        expect(a.fase, Fase.frustrada);
        expect(a.altitudFrustrada, alt.toDouble());
        expect(a.transferido, contacto);
      });
    }

    test('colación en inglés', () {
      final m = motor(pista: '18');
      final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164', distancia: 5 * nm)!;
      textos(m);
      m.ejecutar('jetblue 1164 go around, fly runway heading, 2000 feet, contact 119.3');
      expect(textos(m).last, 'Going around, runway heading, 2000 feet, contact 119.3, JetBlue 1164.');
      expect(a.fase, Fase.frustrada);
    });
  });

  group('idioma del ejercicio', () {
    test('solo inglés: Copa habla inglés y hablarle en español es falta', () {
      final m = motor(pista: '18', idioma: IdiomaPractica.ingles, porAerolinea: true);
      final a = m.crearLlegada(aerolinea: cmp, puesto: 'P13', id: 'CMP240', distancia: 5 * nm)!;
      expect(m.hablaIngles(a), isTrue);
      textos(m);
      m.ejecutar('copa 240 runway 18 cleared to land');
      expect(textos(m).last, 'Runway 18 cleared to land, Copa 240.');
      m.ejecutar('copa 240 pista 18 autorizado a aterrizar');
      expect(m.faltas, 1);
    });

    test('solo español: JetBlue habla español y hablarle en inglés es falta', () {
      final m = motor(pista: '18', idioma: IdiomaPractica.espanol, porAerolinea: true);
      final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164', distancia: 5 * nm)!;
      expect(m.hablaIngles(a), isFalse);
      textos(m);
      m.ejecutar('jetblue 1164 pista 18 autorizado a aterrizar');
      expect(textos(m).last, 'Pista 18 autorizado para aterrizar, JetBlue 1164.');
      expect(m.faltas, 0);
      m.ejecutar('jetblue 1164 runway 18 cleared to land');
      expect(m.faltas, 1);
    });

    test('mixto: cada aerolínea en el suyo', () {
      final m = motor(pista: '18', porAerolinea: true);
      final j = m.crearLlegada(aerolinea: jbu, puesto: 'P13', id: 'JBU1164', distancia: 5 * nm)!;
      final c = m.crearLlegada(aerolinea: cmp, puesto: 'P14', id: 'CMP240', distancia: 12 * nm)!;
      expect(m.hablaIngles(j), isTrue);
      expect(m.hablaIngles(c), isFalse);
      expect(m.inglesPara('copa 240'), isFalse);
      expect(m.inglesPara('jetblue 1164'), isTrue);
    });
  });
}
