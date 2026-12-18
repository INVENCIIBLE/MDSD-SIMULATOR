import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/medidor.dart';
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

/// Segundos desde que llama a 10 NM al oeste hasta que notifica 10 NM al este,
/// con la torre autorizando enseguida.
double cruce(double duracion) {
  final m = MotorTorre(ConfigTorre(
    semilla: 7,
    traficoAutomatico: false,
    posicionesOcultas: false,
    idioma: IdiomaPractica.espanol,
    duracionCruceVfr: duracion,
  ));
  m.crearVfr(id: 'N130CR', tipo: 'R44', desdeOeste: true, ingles: false, altitud: 1000);
  esperar(m, 'en transición');
  final t0 = m.tiempo;
  expect(m.ejecutar('November 130 Charlie Romeo, recibido, QNH ${m.qnhTexto}, prevea cruzar vertical cabecera 18, notifique a unas 3 millas al oeste de la estación'), isTrue);
  esperar(m, 'tres millas al oeste');
  expect(m.ejecutar('November 130 Charlie Romeo, recibido, cruce vertical cabecera 18 y notifique 10 millas al este de la estación'), isTrue);
  esperar(m, 'Romeo, 10 millas al este de la estación');
  return m.tiempo - t0;
}

void main() {
  group('Opciones de los tránsitos VFR', () {
    test('el cruce de 10 a 10 millas dura unos 10 minutos (real)', () {
      expect(cruce(600), inInclusiveRange(540, 660));
    });

    test('y unos 7 minutos en el modo rápido', () {
      expect(cruce(420), inInclusiveRange(378, 462));
    });

    test('desactivados no sale ninguno', () {
      final m = MotorTorre(const ConfigTorre(semilla: 3, transitosVfr: false));
      for (var i = 0; i < 1800; i++) {
        m.tick(1);
        expect(m.vfr, isEmpty);
      }
    });

    test('al completar su ciclo vuelve a salir por el lado opuesto tras el descanso', () {
      for (final descanso in [120.0, 300.0, 600.0]) {
        final m = MotorTorre(ConfigTorre(semilla: 5, descansoVfr: descanso));
        while (m.vfr.isEmpty) {
          m.tick(1);
        }
        final primeros = m.vfr.length;
        // Sin terminar el ciclo no sale ninguno más (sin respuesta ya no se
        // quedan esperando: cruzan solos, así que se mira solo un minuto).
        for (var i = 0; i < 60; i++) {
          m.tick(1);
        }
        expect(m.vfr.length, primeros);
        final v = m.vfr.first;
        final lado = v.desdeOeste;
        v.fuera = true; // completó su ciclo
        m.tick(1);
        expect(m.vfr.length, primeros - 1);
        final fin = m.tiempo;
        while (m.vfr.length < primeros && m.tiempo < fin + descanso + 30) {
          m.tick(1);
        }
        expect(m.tiempo - fin, closeTo(descanso, 3), reason: 'descanso de $descanso s');
        final nuevo = m.vfr.last;
        expect(nuevo.desdeOeste, !lado);
      }
    });

    test('el instructor los enciende y, si los apaga y los vuelve a encender, empiezan de nuevo', () {
      final m = MotorTorre(const ConfigTorre(semilla: 5, traficoAutomatico: false));
      expect(m.vfrAutomatico, isFalse);
      for (var i = 0; i < 300; i++) {
        m.tick(1);
      }
      expect(m.vfr, isEmpty);
      m.vfrAutomatico = true;
      for (var i = 0; i < 300 && m.vfr.isEmpty; i++) {
        m.tick(1);
      }
      expect(m.vfr, isNotEmpty);
      // Se apagan: los que estaban terminan y no sale ninguno más.
      m.vfrAutomatico = false;
      for (final v in m.vfr) {
        v.fuera = true;
      }
      for (var i = 0; i < 900; i++) {
        m.tick(1);
      }
      expect(m.vfr, isEmpty);
      // Se vuelven a encender: sale otro.
      m.vfrAutomatico = true;
      for (var i = 0; i < 300 && m.vfr.isEmpty; i++) {
        m.tick(1);
      }
      expect(m.vfr, isNotEmpty);
    });
  });

  group('Medidor de distancias', () {
    test('distancia en millas y tiempo hasta el aeródromo, en tiempo real', () {
      final m = MotorTorre(const ConfigTorre(semilla: 7, traficoAutomatico: false, posicionesOcultas: false));
      final v = m.crearVfr(id: 'N512VB', tipo: 'C172', desdeOeste: true, altitud: 1200)!;
      m.tick(1);
      final avion = PuntoMedida.avion(v.id, v.id);
      final aeropuerto = puntosFijosMedidor(m).first;
      final r = medir(m, avion, aeropuerto)!;
      expect(r.nm, closeTo(v.pos.largo / 1852, 0.01));
      expect(r.nm, greaterThan(12));
      // Va hacia el aeropuerto: llega en distancia / velocidad.
      expect(r.segundos, isNotNull);
      expect(r.segundos!, closeTo(v.pos.largo / v.vel, 60));
      expect(r.texto, matches(RegExp(r'^\d+\.\d NM · \d+:\d\d$')));
      for (var i = 0; i < 60; i++) {
        m.tick(1);
      }
      final r2 = medir(m, avion, aeropuerto)!;
      expect(r2.nm, lessThan(r.nm));
    });

    test('sin acercarse no da tiempo, y si el avión se va la medida desaparece', () {
      final m = MotorTorre(const ConfigTorre(semilla: 7, traficoAutomatico: false, posicionesOcultas: false));
      final f = puntosFijosMedidor(m);
      final r = medir(m, f[1], f[2])!; // cabecera 18 a cabecera 36
      expect(r.nm, closeTo(1.6, 0.2));
      expect(r.segundos, isNull);
      expect(medir(m, const PuntoMedida.avion('XX123', 'XX123'), f[0]), isNull);
    });
  });
}
