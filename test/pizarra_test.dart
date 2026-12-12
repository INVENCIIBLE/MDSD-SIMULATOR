import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart' show P;
import 'package:mdsd_simulator/juego/torre/pizarra.dart';

void main() {
  group('Pizarra', () {
    test('un trazo mío se manda por partes y el otro lo arma igual', () {
      final yo = Pizarra(), otro = Pizarra();
      yo.color = coloresPizarra[2];
      yo.empezar(const P(0, 0));
      final m1 = yo.pendiente()!;
      yo.seguir(const P(10, 0));
      yo.seguir(const P(10.5, 0)); // muy cerca: no cuenta
      yo.seguir(const P(20, 5));
      final m2 = yo.terminar()!;
      expect(yo.pendiente(), isNull);
      expect(otro.recibir(m1), isTrue);
      expect(otro.recibir(m2), isTrue);
      expect(otro.trazos, hasLength(1));
      expect(otro.trazos.single.color, coloresPizarra[2]);
      expect(otro.trazos.single.puntos.map((p) => '${p.x},${p.y}'), ['0.0,0.0', '10.0,0.0', '20.0,5.0']);
    });

    test('sin permiso solo vale lo del dueño, y el permiso solo lo cambia el dueño', () {
      final p = Pizarra();
      expect(p.recibir({'t': 'dibujo', 'v': false}), isFalse);
      expect(p.permitido, isTrue);
      expect(p.recibir({'t': 'dibujo', 'v': false}, delDueno: true), isTrue);
      expect(p.permitido, isFalse);
      expect(
        p.recibir({
          't': 'trazo',
          'id': 'a',
          'c': 1,
          'p': [1, 2],
        }),
        isFalse,
      );
      expect(p.trazos, isEmpty);
      expect(
        p.recibir({
          't': 'trazo',
          'id': 'b',
          'c': 1,
          'p': [1, 2],
        }, delDueno: true),
        isTrue,
      );
      expect(p.trazos, hasLength(1));
      expect(p.recibir({'t': 'borrarDibujo'}), isFalse);
      expect(p.recibir({'t': 'borrarDibujo'}, delDueno: true), isTrue);
      expect(p.trazos, isEmpty);
    });

    test('el que entra recibe todo el dibujo y el permiso', () {
      final dueno = Pizarra()..permitido = false;
      dueno.empezar(const P(5, 5));
      dueno.seguir(const P(50, 50));
      dueno.terminar();
      final nuevo = Pizarra();
      nuevo.recibir(dueno.todo(), delDueno: true);
      expect(nuevo.permitido, isFalse);
      expect(nuevo.trazos.single.puntos, hasLength(2));
    });
  });

  group('CursorSuave', () {
    test('interpola entre las posiciones con un pequeño retraso', () {
      final c = CursorSuave();
      // El otro manda cada 33 ms; su reloj va 5000 ms atrasado y la red tarda 40 ms.
      for (var i = 0; i <= 10; i++) {
        final enviado = 1000.0 + i * 33;
        c.agregar(P(i * 10.0, 0), enviado + 5000 + 40, enviado);
      }
      final ahora = 1000.0 + 10 * 33 + 5000 + 40;
      final p = c.en(ahora)!;
      // Va 110 ms detrás: entre la muestra 6 y 7 (x = 60..70).
      expect(p.x, closeTo(100 - 110 / 33 * 10, 0.5));
      expect(c.enMovimiento(ahora), isTrue);
      expect(c.en(ahora + 500)!.x, 100); // se queda en la última
      expect(c.enMovimiento(ahora + 500), isFalse);
    });

    test('mensajes repetidos o desordenados no lo hacen saltar', () {
      final c = CursorSuave();
      c.agregar(const P(0, 0), 100, 100);
      c.agregar(const P(10, 0), 133, 133);
      c.agregar(const P(-500, 0), 134, 120); // llegó tarde
      expect(c.en(133 + 110)!.x, closeTo(10, 0.1));
    });
  });
}
