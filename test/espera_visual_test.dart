import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';

/// Avanza hasta que alguien diga algo que contenga [texto].
String esperar(MotorTorre m, String texto, {double max = 1500}) {
  final fin = m.tiempo + max;
  while (m.tiempo < fin) {
    m.tick(1);
    for (final t in m.tomarTransmisiones()) {
      if (t.texto.contains(texto)) return t.texto;
    }
  }
  fail('Nadie dijo «$texto»');
}

MotorTorre motor() => MotorTorre(const ConfigTorre(
      semilla: 7,
      traficoAutomatico: false,
      posicionesOcultas: false,
      idioma: IdiomaPractica.mixto,
    ));

void main() {
  group('Punto de la espera visual', () {
    test('distancia y lado, en español y en inglés', () {
      expect(puntoEsperaVfr('Hotel India 565, efectúe espera visual 3 millas al este de la estación'), (3.0, 'E'));
      expect(puntoEsperaVfr('Hotel India 565, efectúe espera visual tres millas al oeste'), (3.0, 'W'));
      expect(puntoEsperaVfr('hotel india 565 orbit three miles east of the station'), (3.0, 'E'));
      expect(puntoEsperaVfr('orbit 2.5 miles north west of the station'), (2.5, 'NW'));
      expect(puntoEsperaVfr('espera visual a 4 millas al sur de la estación'), (4.0, 'S'));
      expect(puntoEsperaVfr('espera visual 2 millas al norte'), (2.0, 'N'));
      expect(puntoEsperaVfr('espera visual 3 millas al noreste'), (3.0, 'NE'));
      expect(puntoEsperaVfr('mantenga espera visual'), isNull);
    });

    test('la razón no cuenta', () {
      expect(sinRazonVfr('Hotel India 565, orbit 3 miles east of the station due to traffic crossing'), 'Hotel India 565, orbit 3 miles east of the station');
      expect(sinRazonVfr('Hotel India 565, efectúe espera visual 3 millas al este de la estación debido a tránsito en final'),
          'Hotel India 565, efectúe espera visual 3 millas al este de la estación');
      expect(sinRazonVfr('Hotel India 565, efectúe espera visual 3 millas al este por tránsito cruzando'), 'Hotel India 565, efectúe espera visual 3 millas al este');
      expect(sinRazonVfr('Hotel India 565, cruce vertical cabecera 18'), 'Hotel India 565, cruce vertical cabecera 18');
    });
  });

  group('Espera visual de los tránsitos VFR', () {
    test('en español: colaciona, va al punto y orbita allí', () {
      final m = motor();
      final v = m.crearVfr(id: 'HI565', tipo: 'R44', desdeOeste: true, ingles: false, altitud: 1000)!;
      esperar(m, 'en transición');
      expect(m.ejecutar('Hotel India 565, efectúe espera visual 3 millas al este de la estación debido a tránsito cruzando'), isTrue);
      final dicho = esperar(m, 'Efectuaremos');
      expect(dicho, contains('Efectuaremos espera visual 3 millas al este de la estación'));
      expect(dicho, isNot(contains('Cruzamos')));
      expect(v.espera, isTrue);
      // Viene de 10 millas al oeste: va hasta 3 millas al este y se queda circulando allí.
      final punto = P(3 * nm, 0);
      for (var i = 0; i < 1500 && v.pos.dist(punto) > 0.5 * nm; i++) {
        m.tick(1);
      }
      expect(v.pos.dist(punto), lessThan(0.5 * nm));
      for (var i = 0; i < 600; i++) {
        m.tick(1);
        expect(v.pos.dist(punto), lessThan(0.6 * nm), reason: 'se queda orbitando en el punto');
      }
      expect(v.fuera, isFalse);
      // «Continúe»: deja la espera.
      expect(m.ejecutar('Hotel India 565, continúe'), isTrue);
      esperar(m, 'Continuamos');
      expect(v.espera, isFalse);
      expect(v.puntoEspera, isNull);
    });

    test('en inglés: «orbit … due to …»', () {
      final m = motor();
      final v = m.crearVfr(id: 'N512VB', tipo: 'C172', desdeOeste: false, ingles: true, altitud: 1200)!;
      esperar(m, 'transitioning');
      expect(m.ejecutar('November 512 Victor Bravo, orbit 3 miles east of the station due to traffic'), isTrue);
      final dicho = esperar(m, 'Orbiting');
      expect(dicho, contains('Orbiting 3 miles east of the station'));
      expect(v.puntoEspera!.dist(P(3 * nm, 0)), lessThan(1));
      final punto = v.puntoEspera!;
      for (var i = 0; i < 1500 && v.pos.dist(punto) > 0.6 * nm; i++) {
        m.tick(1);
      }
      for (var i = 0; i < 600; i++) {
        m.tick(1);
        expect(v.pos.dist(punto), lessThan(0.8 * nm));
      }
    });

    test('sin distancia sigue siendo espera visual en el sitio', () {
      final m = motor();
      final v = m.crearVfr(id: 'HI303', tipo: 'R66', desdeOeste: true, ingles: false, altitud: 1000)!;
      esperar(m, 'en transición');
      expect(m.ejecutar('Hotel India 303, mantenga espera visual'), isTrue);
      esperar(m, 'Espera visual');
      expect(v.espera, isTrue);
      expect(v.puntoEspera, isNull);
    });
  });
}
