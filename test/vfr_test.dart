import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/fraseologia.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';

MotorTorre motor({IdiomaPractica idioma = IdiomaPractica.espanol, bool porAerolinea = true}) => MotorTorre(ConfigTorre(
      semilla: 7,
      traficoAutomatico: false,
      posicionesOcultas: false,
      idiomaPorAerolinea: porAerolinea,
      idioma: idioma,
    ));

/// Avanza hasta que alguien diga algo que contenga [texto] (o se acabe el tiempo).
String esperar(MotorTorre m, String texto, {double max = 900}) {
  final fin = m.tiempo + max;
  while (m.tiempo < fin) {
    m.tick(1);
    for (final t in m.tomarTransmisiones()) {
      if (t.texto.contains(texto)) return t.texto;
    }
  }
  fail('Nadie dijo «$texto»');
}

String ultimaDe(MotorTorre m, String quien) {
  final ts = m.tomarTransmisiones().where((t) => t.quien == quien).toList();
  return ts.isEmpty ? '' : ts.last.texto;
}

void main() {
  group('Tránsitos VFR', () {
    test('cruce completo de oeste a este en español', () {
      final m = motor();
      final v = m.crearVfr(id: 'N130CR', tipo: 'R44', desdeOeste: true, altitud: 1000)!;
      expect(v.pos.x, lessThan(-12 * nm));
      final llamada = esperar(m, 'en transición');
      expect(llamada, contains('Torre Américas, November 130 Charlie Romeo'));
      expect(llamada, contains('desde El Higüero hacia La Romana'));
      expect(llamada, contains('1000 pies'));
      expect(v.pos.largo, lessThanOrEqualTo(10 * nm + 100));

      expect(m.ejecutar('November 130 Charlie Romeo, recibido, QNH en la estación ${m.qnhTexto}, prevea cruzar vertical cabecera 18, notifique a unas 3 o 4 millas al oeste de la estación'), isTrue);
      final col = ultimaDe(m, 'N130CR');
      expect(col, contains('QNH ${m.qnhTexto}'));
      expect(col, contains('vertical cabecera 18'));
      expect(col, contains('3 millas al oeste'));
      expect(v.fase, FaseVfr.autorizado);
      expect(v.cruce, 'cabecera');

      esperar(m, 'nos encontramos a tres millas al oeste de la estación');
      // Ya no se queda orbitando: sigue por donde se le dijo que previera.
      expect(v.fase, FaseVfr.cruzando);

      expect(m.ejecutar('November 130 Charlie Romeo, recibido, cruce vertical cabecera 18 y notifique 10 millas al este de la estación'), isTrue);
      expect(ultimaDe(m, 'N130CR'), contains('Cruzamos vertical cabecera 18'));
      expect(m.faltas, 0);
      esperar(m, '10 millas al este de la estación');
      expect(v.pos.x, greaterThan(9 * nm));
      m.ejecutar('November 130 Charlie Romeo, recibido');
      for (var i = 0; i < 300 && m.vfr.isNotEmpty; i++) {
        m.tick(1);
      }
      expect(m.vfr, isEmpty);
    });

    test('desde el este en inglés, cruzando vertical torre', () {
      final m = motor(idioma: IdiomaPractica.ingles);
      final v = m.crearVfr(id: 'N407PV', tipo: 'C172', desdeOeste: false, altitud: 1200)!;
      final llamada = esperar(m, 'transitioning');
      expect(llamada, contains('November 407 Papa Victor'));
      expect(llamada, contains('from La Romana to El Higuero'));
      m.ejecutar('November 407 Papa Victor, roger, QNH ${m.qnhTexto}, expect to cross overhead control tower, report three or four miles east of the station');
      expect(v.cruce, 'torre');
      expect(v.fase, FaseVfr.autorizado);
      esperar(m, 'we are three miles east of the station');
      m.ejecutar('November 407 Papa Victor, roger, cross overhead control tower and report 10 miles to the west of the station');
      expect(v.fase, FaseVfr.cruzando);
      esperar(m, '10 miles west of the station');
      expect(m.faltas, 0);
    });

    test('hablarle en el otro idioma es falta', () {
      final m = motor(idioma: IdiomaPractica.ingles);
      final v = m.crearVfr(id: 'HI565', desdeOeste: true)!;
      esperar(m, 'transitioning');
      m.ejecutar('Hotel India 565, recibido, QNH ${m.qnhTexto}, notifique 3 millas al oeste de la estación');
      expect(m.faltas, 1);
      expect(v.fase, FaseVfr.llamando);
    });

    test('ascender y descender entre 800 y 1500 pies', () {
      final m = motor();
      final v = m.crearVfr(id: 'HI1099', desdeOeste: true, altitud: 1000)!;
      esperar(m, 'en transición');
      expect(m.ejecutar('Hotel India uno cero nueve nueve, ascienda a 1500 pies'), isTrue);
      expect(ultimaDe(m, 'HI1099'), contains('Ascendemos a 1500 pies'));
      expect(v.altObjetivo, 1500);
      for (var i = 0; i < 70; i++) {
        m.tick(1);
      }
      expect(v.altitud, closeTo(1500, 1));
      m.ejecutar('Hotel India 1099, descienda a 1000 pies');
      expect(v.altObjetivo, 1000);
      m.ejecutar('Hotel India 1099, descienda a 500 pies');
      expect(v.altObjetivo, 1000);
      expect(m.tomarTransmisiones().any((t) => t.texto.contains('Negativo')), isTrue);
    });

    test('con un avión a 5 millas en final: tránsito, a la vista y cruza detrás', () {
      final m = motor();
      final v = m.crearVfr(id: 'N512VB', tipo: 'R66', desdeOeste: true, distancia: 4 * nm)!;
      m.tick(1);
      m.ejecutar('November 512 Victor Bravo, recibido, QNH ${m.qnhTexto}, prevea cruzar vertical cabecera 18, notifique 3 millas al oeste de la estación');
      esperar(m, 'tres millas al oeste');
      final a = m.ponerEnFinal(millas: 5)!;
      m.tomarTransmisiones();
      m.ejecutar('November 512 Victor Bravo, tránsito Boeing 738, 5 millas final, notifique tránsito a la vista, prevea cruzar detrás');
      expect(m.faltas, 0);
      expect(v.fase, FaseVfr.esperaTransito);
      expect(v.transitoId, a.id);
      esperar(m, 'tránsito a la vista', max: 15);
      // Espera en el sitio mientras el avión no pase la cabecera.
      m.ejecutar('${indicativoEscrito(a.id)}, pista 18 autorizado a aterrizar');
      while (a.fase == Fase.enFinal && a.distFinal > 0) {
        expect(v.fase, FaseVfr.esperaTransito);
        expect(v.pos.largo, lessThan(4 * nm));
        m.tick(1);
      }
      for (var i = 0; i < 3; i++) {
        m.tick(1);
      }
      expect(v.fase, FaseVfr.cruzando);
      expect(v.cruce, 'cabecera');
    });

    test('autorizar el cruce con un avión a 6 millas o menos sin darle el tránsito es falta', () {
      final m = motor();
      final v = m.crearVfr(id: 'HI303', desdeOeste: true, distancia: 4 * nm)!;
      m.tick(1);
      m.ejecutar('Hotel India 303, recibido, QNH ${m.qnhTexto}, notifique 3 millas al oeste de la estación');
      esperar(m, 'tres millas al oeste');
      m.ponerEnFinal(millas: 5);
      m.ejecutar('Hotel India 303, recibido, cruce vertical torre de control y notifique 10 millas al este de la estación');
      expect(m.faltas, 1);
      expect(v.cruce, 'torre');
    });

    test('a más de 7 millas se autoriza el cruce sin problema', () {
      final m = motor();
      m.crearVfr(id: 'HI303', desdeOeste: true, distancia: 4 * nm);
      m.tick(1);
      m.ejecutar('Hotel India 303, recibido, QNH ${m.qnhTexto}, notifique 3 millas al oeste de la estación');
      esperar(m, 'tres millas al oeste');
      m.ponerEnFinal(millas: 9);
      m.ejecutar('Hotel India 303, recibido, cruce vertical cabecera 18 y notifique 10 millas al este de la estación');
      expect(m.faltas, 0);
    });

    test('información de tránsito al avión que aterriza', () {
      final m = motor(porAerolinea: false);
      m.crearVfr(id: 'N130CR', desdeOeste: true, distancia: 4 * nm);
      final a = m.ponerEnFinal(millas: 6)!;
      m.tomarTransmisiones();
      expect(m.ejecutar('${indicativoEscrito(a.id)}, como información, tránsito 3 millas al oeste de la estación, buscándolo para cruzar detrás'), isTrue);
      expect(ultimaDe(m, a.id), contains('buscando el tránsito'));
    });

    test('sin respuesta, cruza callado por la cabecera o la torre', () {
      final m = motor();
      final v = m.crearVfr(id: 'N130CR', desdeOeste: false)!;
      esperar(m, 'en transición');
      final dichas = <String>[];
      var minimo = double.infinity;
      for (var i = 0; i < 1500 && !v.fuera; i++) {
        m.tick(1);
        minimo = min(minimo, v.pos.largo);
        dichas.addAll(m.tomarTransmisiones().where((t) => t.quien == 'N130CR').map((t) => t.texto));
      }
      expect(dichas, isEmpty, reason: 'sin respuesta no vuelve a hablar');
      expect(v.cruce, anyOf('cabecera', 'torre'));
      expect(minimo, lessThan(0.5 * nm), reason: 'pasa por la vertical');
      expect(v.pos.x, lessThan(-10 * nm), reason: 'llegó al otro lado');
      expect(v.fuera, isTrue);
    });

    test('sin respuesta cruza al azar: a veces cabecera, a veces torre', () {
      final cruces = <String>{};
      for (var s = 1; s <= 12; s++) {
        final m = MotorTorre(ConfigTorre(semilla: s, traficoAutomatico: false, posicionesOcultas: false));
        final v = m.crearVfr(id: 'N130CR', desdeOeste: s.isEven)!;
        for (var i = 0; i < 900 && v.fase != FaseVfr.cruzando; i++) {
          m.tick(1);
        }
        expect(v.fase, FaseVfr.cruzando);
        cruces.add(v.cruce!);
      }
      expect(cruces, {'cabecera', 'torre'});
    });

    test('respondido pero sin instrucción de cruce: a 3 millas sigue y notifica 10 millas', () {
      final m = motor();
      final v = m.crearVfr(id: 'N130CR', desdeOeste: true)!;
      esperar(m, 'en transición');
      m.ejecutar('November 130 Charlie Romeo, QNH ${m.qnhTexto}, notifique 3 millas al oeste de la estación');
      esperar(m, 'tres millas al oeste');
      expect(v.fase, FaseVfr.cruzando);
      expect(v.cruce, isNotNull);
      esperar(m, '10 millas al este de la estación');
      expect(m.faltas, 0);
    });

    test('la torre contesta tarde mientras cruza callado: no se devuelve', () {
      final m = motor();
      final v = m.crearVfr(id: 'N130CR', desdeOeste: true)!;
      esperar(m, 'en transición');
      for (var i = 0; i < 900 && v.fase != FaseVfr.cruzando; i++) {
        m.tick(1);
      }
      expect(v.sinContacto, isTrue);
      m.tomarTransmisiones();
      expect(m.ejecutar('November 130 Charlie Romeo, QNH ${m.qnhTexto}, notifique 3 millas al oeste de la estación'), isTrue);
      expect(ultimaDe(m, 'N130CR'), contains('notificaremos 10 millas al este'));
      expect(v.fase, FaseVfr.cruzando);
      esperar(m, '10 millas al este de la estación');
    });

    test('con el tráfico automático aparecen solos y llaman', () {
      final m = MotorTorre(const ConfigTorre(semilla: 3, idiomaPorAerolinea: false));
      var llamadas = 0;
      for (var i = 0; i < 900; i++) {
        m.tick(1);
        llamadas += m.tomarTransmisiones().where((t) => t.texto.contains('en transición desde')).length;
      }
      expect(llamadas, greaterThan(0));
    });

    test('reconoce el indicativo dicho cifra por cifra, en inglés o solo las letras', () {
      final m = motor(idioma: IdiomaPractica.ingles);
      final v = m.crearVfr(id: 'N407PV', desdeOeste: true, altitud: 1200)!;
      m.crearVfr(id: 'HI303', desdeOeste: false);
      esperar(m, 'transitioning');
      expect(m.ejecutar('November four zero seven Papa Victor, descend to one thousand feet'), isTrue);
      expect(v.altObjetivo, 1000);
      expect(m.ejecutar('Papa Victor, climb to 1500 feet'), isTrue);
      expect(v.altObjetivo, 1500);
      expect(m.inglesPara('November 407'), isTrue);
    });

    test('Hotel India 303 aunque el micrófono deforme el nombre o el número', () {
      const resto = 'QNH de estación 29.98, notifique 3 millas al oeste';
      TransitoVfr? va(String indicativo, List<String> hay, [String cola = resto]) {
        final m = motor();
        for (final id in hay) {
          m.crearVfr(id: id, desdeOeste: true);
        }
        return vfrNombrado('$indicativo $cola', m.vfr)?.$1;
      }

      for (final f in [
        'Hotel India 303', 'telindia 303', 'Hotel India 33', 'Hotel India 3003', 'Hotel India 313', 'Hotel India 300 3', 'Hotel India 303 303',
        'Hotel India tres cerotes', 'Hotel India trece ro tres', 'Hotel Indio 33', 'Hotel en día 33', 'telindia', 'Hotel India',
      ]) {
        expect(va(f, ['HI303'])?.id, 'HI303', reason: f);
      }
      // Sin decir «QNH», las cifras quedan pegadas al número.
      expect(va('Hotel India 303', ['HI303', 'HI565'], '29.98 notifique 3 millas al oeste')?.id, 'HI303');
      // Con dos Hotel India: el que más se parece; sin número no se adivina.
      expect(va('Hotel India 33', ['HI565', 'HI303'])?.id, 'HI303');
      expect(va('Hotel India 1909', ['HI303', 'HI1099'])?.id, 'HI1099');
      expect(va('Hotel India', ['HI303', 'HI565']), isNull);
      // El número de otro tránsito que no está, o muy distinto, no vale.
      expect(va('Hotel India 565', ['HI303']), isNull);
      expect(va('Hotel India 7821', ['HI303']), isNull);
      expect(va('Copa 242', ['HI303']), isNull);
    });

    test('«Hotel India» basta para que el micrófono pase al idioma del tránsito', () {
      final m = motor(idioma: IdiomaPractica.mixto);
      m.crearVfr(id: 'HI303', desdeOeste: true, ingles: false);
      expect(m.inglesPara('hotel india'), isFalse);
      m.crearVfr(id: 'HI565', desdeOeste: false, ingles: false);
      expect(m.inglesPara('hotel india'), isFalse);
      m.crearVfr(id: 'HI1099', desdeOeste: false, ingles: true);
      expect(m.inglesPara('hotel india'), isNull, reason: 'uno habla inglés: hace falta el número');
    });

    test('tira rosa vacía', () {
      final m = motor();
      final t = m.nuevaTiraVfr();
      expect(m.tirasVfr, [t]);
      expect(t.indicativo, isEmpty);
      expect(t.horaContacto, isEmpty);
      t.indicativo = 'N130CR';
      m.quitarTiraVfr(t);
      expect(m.tirasVfr, isEmpty);
    });
  });
}
