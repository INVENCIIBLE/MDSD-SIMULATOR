import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/fraseologia.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';
import 'package:mdsd_simulator/juego/torre/operaciones.dart';
import 'package:mdsd_simulator/juego/torre/situaciones.dart';

/// Dos vuelos de República en tierra, sin más tráfico.
MotorTorre dosRepublica() {
  final m = MotorTorre(situaciones.first.config('18'));
  m.crearSalida(aerolinea: aerolineaPorCodigo('RPB')!, puesto: 'P14', id: 'RPB2962');
  m.crearSalida(aerolinea: aerolineaPorCodigo('RPB')!, puesto: 'P16', id: 'RPB2824');
  return m;
}

void main() {
  test('número mal oído: se desempata por la primera y la última cifra', () {
    final r = Operaciones.respaldo('operaciones puesto estacionamiento para el republican dos nuevases dos', dosRepublica());
    expect(r.vuelo, 'RPB2962');
    expect(r.texto, contains('P-14'));
  });

  test('número que no cuadra con ninguno: Operaciones pide confirmar, sin adivinar', () {
    final r = Operaciones.respaldo('puesto estacionamiento para republican dos minutos 17', dosRepublica());
    expect(r.vuelo, isNull);
    expect(r.confirma, isTrue);
    expect(r.texto, contains('2962'));
    expect(r.texto, contains('2824'));
  });

  test('número bien oído y sin número siguen como antes', () {
    final m = dosRepublica();
    expect(Operaciones.respaldo('posición república 2824', m).vuelo, 'RPB2824');
    expect(Operaciones.respaldo('posición república dos nueve seis dos', m).vuelo, 'RPB2962');
    expect(Operaciones.respaldo('torre américas', m).texto, contains('adelante'));
  });

  test('con Haiku configurado, la pregunta de confirmación no se le pasa', () async {
    final ops = Operaciones(servidor: 'http://localhost:1');
    final r = await ops.responder('puesto para republican dos minutos 17', dosRepublica());
    expect(r.confirma, isTrue);
    expect(r.deHaiku, isFalse);
  });
}
