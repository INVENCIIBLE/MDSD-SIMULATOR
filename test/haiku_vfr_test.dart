import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';
import 'package:mdsd_simulator/juego/torre/operaciones.dart';

MotorTorre motor() => MotorTorre(const ConfigTorre(semilla: 7, traficoAutomatico: false, posicionesOcultas: false, idiomaPorAerolinea: false));

/// Avanza hasta que el VFR llame.
void hastaQueLlame(MotorTorre m) {
  for (var i = 0; i < 900; i++) {
    m.tick(1);
    if (m.tomarTransmisiones().any((t) => t.texto.contains('transición'))) return;
  }
  fail('No llamó');
}

void main() {
  group('Haiku corrige lo que el micrófono oye mal de los VFR', () {
    test('el VFR que ya llamó va en la lista que recibe Haiku, con su estado', () {
      final m = motor();
      m.crearVfr(id: 'N130CR', tipo: 'R44', desdeOeste: true, ingles: false, altitud: 1000);
      expect(Operaciones.avionesPara(m), isEmpty); // todavía no ha llamado
      hastaQueLlame(m);
      final a = Operaciones.avionesPara(m).single;
      expect(a['nombre'], 'November 130 Charlie Romeo');
      expect(a['estado'], contains('tránsito VFR'));
      expect(a['estado'], contains('llamó'));
    });

    test('con el indicativo bien oído pero la instrucción mal oída, se le pregunta a Haiku', () {
      final m = motor();
      m.crearVfr(id: 'N130CR', tipo: 'R44', desdeOeste: true, ingles: false, altitud: 1000);
      hastaQueLlame(m);
      // Antes bastaba con oír el indicativo para no consultar a Haiku.
      expect(m.entiende('November 130 Charlie Romeo, verde cal cabe sera oro ocho'), isFalse);
      expect(m.entiende('November 130 Charlie Romeo, recibido, QNH 2992, prevea cruzar vertical cabecera 18, notifique 3 millas al oeste de la estación'), isTrue);
      expect(m.entiende('November 130 Charlie Romeo, ascienda a 1500 pies'), isTrue);
    });

    test('la frase corregida por Haiku se ejecuta', () async {
      final m = motor();
      final v = m.crearVfr(id: 'N130CR', tipo: 'R44', desdeOeste: true, ingles: false, altitud: 1000)!;
      hastaQueLlame(m);
      const oido = 'noviembre uno tres cero charly romeo recibido que en hache 2992 prevea cruzar verde cal cabe sera oro ocho notifique tres millas al oeste';
      final corregida = 'November 130 Charlie Romeo, recibido, QNH ${m.qnh}, prevea cruzar vertical cabecera 18, notifique 3 millas al oeste de la estación';
      Map<String, dynamic>? enviado;
      final ops = Operaciones(
        servidor: 'https://ops.example.workers.dev',
        cliente: MockClient((req) async {
          enviado = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response.bytes(utf8.encode(jsonEncode({'texto': corregida})), 200);
        }),
      );
      final r = await ops.interpretarVoz(oido, aviones: Operaciones.avionesPara(m), pista: m.enUso.nombre);
      expect((enviado!['aviones'] as List).single['nombre'], 'November 130 Charlie Romeo');
      expect(r, corregida);
      expect(m.entiende(r!), isTrue);
      expect(m.ejecutar(r), isTrue);
      expect(v.fase, FaseVfr.autorizado);
      expect(v.cruce, 'cabecera');
    });
  });
}
