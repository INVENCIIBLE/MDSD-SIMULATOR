import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';

void main() {
  late MotorTorre m;
  late TransitoVfr hi, otro;
  setUp(() {
    m = MotorTorre(const ConfigTorre(semilla: 7, traficoAutomatico: false, idiomaPorAerolinea: false, idioma: IdiomaPractica.espanol));
    hi = m.crearVfr(id: 'HI1097', tipo: 'R44', desdeOeste: true, altitud: 1000, distancia: 9.9 * nm)!;
    otro = m.crearVfr(id: 'N7PZ', tipo: 'B407', desdeOeste: false, altitud: 1500, distancia: 9.9 * nm)!;
    m.tick(1);
    m.tomarTransmisiones();
  });
  String colacion(String id) => m.tomarTransmisiones().lastWhere((t) => t.quien == id).texto;

  test('información de tránsito a un VFR sobre otro: no le cambia la altitud', () {
    const frase = 'HI1097 tránsito bravo 407 10 millas al este de la estación manteniendo 1500 pies sentido opuesto';
    expect(m.entiende(frase), isTrue);
    expect(m.ejecutar(frase), isTrue);
    expect(m.ultimaInfoVfr!.$1, hi);
    expect(m.ultimaInfoVfr!.$2, otro);
    expect(hi.infoDada[otro]!.completa, isTrue);
    expect(hi.altObjetivo, 1000);
    expect(colacion('HI1097'), contains('uscando el tránsito'));
  });

  test('como lo escribe el micrófono', () {
    for (final f in const [
      'Hotel India uno cero nueve siete, tránsito B407, diez millas al este de la estación, manteniendo mil quinientos pies, en sentido opuesto',
      'hotel india 1097 como información transito helicóptero bravo 407 a 9 millas al este manteniendo 1500 pies sentido contrario',
      'hotel india 1097, traffic bravo 407, 10 miles east of the station, maintaining 1500 feet, opposite direction',
    ]) {
      hi.infoDada.clear();
      expect(m.ejecutar(f), isTrue, reason: f);
      expect(hi.infoDada[otro]?.completa, isTrue, reason: f);
      expect(hi.altObjetivo, 1000);
    }
  });

  test('partes mal o que faltan', () {
    InfoTransito de(String f) {
      hi.infoDada.clear();
      m.ejecutar('Hotel India 1097, $f');
      return hi.infoDada[otro]!;
    }

    final lado = de('tránsito bravo 407, 10 millas al oeste de la estación, 1500 pies, sentido opuesto');
    expect((lado.tipo, lado.posicion, lado.altitud, lado.sentido), (true, false, true, true));
    expect(de('tránsito bravo 407, 5 millas al este de la estación').buenas, 1);
    expect(de('tránsito sierra romeo 22, 10 millas al este de la estación, 1000 pies, sentido opuesto').buenas, 2);
  });

  test('con el QNH y las instrucciones en la misma llamada', () {
    m.ejecutar('Hotel India 1097 recibido, QNH en la estación 29 decimal ${m.qnh % 100}, notifique 3 millas al oeste de la estación, prevea cruzar vertical torre de control, '
        'tránsito bravo 407, 10 millas al este de la estación, manteniendo 1500 pies, sentido opuesto');
    expect(hi.fase, FaseVfr.autorizado);
    expect(hi.cruce, 'torre');
    expect(hi.infoDada[otro]!.completa, isTrue);
    final c = colacion('HI1097');
    expect(c, contains('torre de control'));
    expect(c, contains('buscando el tránsito'));
  });

  test('el tránsito en final sigue siendo otra cosa', () {
    m.ejecutar('Hotel India 1097, tránsito Boeing 738, 5 millas final, notifique tránsito a la vista, prevea cruzar detrás');
    expect(m.ultimaInfoVfr, isNull);
    expect(hi.detras, isTrue);
  });

  test('matrículas nuevas: solo si se piden, y se entienden', () {
    for (final (f, id) in const [('November 7 Papa Zulu', 'N7PZ'), ('November siete papa zulu', 'N7PZ'), ('N7PZ', 'N7PZ')]) {
      expect(vfrNombrado('$f recibido QNH 2997', m.vfr)?.$1.id, id, reason: f);
    }
    for (var i = 0; i < 4; i++) {
      expect(indicativosVfr.map((x) => x.$1), contains(m.crearVfr()!.id));
    }
  });
}
