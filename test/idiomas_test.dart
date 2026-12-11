import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/fraseologia.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';

// Cada aerolínea habla su idioma y la torre debe usar ese.

MotorTorre motor() => MotorTorre(const ConfigTorre(semilla: 7, traficoAutomatico: false, posicionesOcultas: false));

List<Transmision> pilotos(MotorTorre m) => m.tomarTransmisiones().where((t) => !t.controlador && !t.sistema).toList();

void main() {
  group('qué idioma habla cada aerolínea', () {
    test('las que pidió wellington', () {
      for (final c in ['JBU', 'AAL', 'DWI', 'DAL', 'UAL']) {
        expect(aerolineaPorCodigo(c)!.ingles, isTrue, reason: c);
      }
      for (final c in ['AVA', 'CMP', 'AEA', 'RPB', 'SHH']) {
        expect(aerolineaPorCodigo(c)!.ingles, isFalse, reason: c);
      }
    });
  });

  group('idiomaDe', () {
    test('inglés, español y dudoso', () {
      expect(idiomaDe('JetBlue 1164, runway 18, cleared to land'), 'en');
      expect(idiomaDe('JetBlue 1164 push back and start up approved'), 'en');
      expect(idiomaDe('Avianca 119, pista 18, autorizado a aterrizar'), 'es');
      expect(idiomaDe('Copa 242 ruede a punto de espera alfa vía delta'), 'es');
      expect(idiomaDe('Delta 455 recibido'), 'es');
      expect(idiomaDe('Delta 455'), isNull);
    });
  });

  group('voz en inglés', () {
    test('números cifra por cifra y posiciones', () {
      expect(habladoIngles('runway 18 cleared to land, JetBlue 1164.'), 'runway one eight cleared to land, JetBlue one one six four.');
      expect(habladoIngles('Taxi to position P-13'), 'Taxi to position papa one three');
      expect(habladoIngles('Going around, runway heading, 3000 feet'), 'Going around, runway heading, three thousand feet');
      expect(habladoIngles('119.3, Delta 9, good day.'), 'one one niner decimal three, Delta niner, good day.');
    });
  });

  group('en el turno', () {
    test('la llegada de JetBlue llama en inglés; la de Avianca en español', () {
      final m = motor();
      m.crearLlegada(aerolinea: aerolineaPorCodigo('JBU'), puesto: 'P13', distancia: 5 * nm, id: 'JBU1164');
      m.crearLlegada(aerolinea: aerolineaPorCodigo('AVA'), puesto: 'P15', distancia: 9 * nm, id: 'AVA119');
      final t = pilotos(m);
      final jbu = t.firstWhere((x) => x.quien == 'JBU1164');
      expect(jbu.texto, contains('on final runway 18'));
      expect(jbu.ingles, isTrue);
      expect(jbu.hablado, contains('one one six four'));
    });

    test('a JetBlue en inglés: colaciona en inglés y suma', () {
      final m = motor();
      final a = m.crearLlegada(aerolinea: aerolineaPorCodigo('JBU'), puesto: 'P13', distancia: 5 * nm, id: 'JBU1164')!;
      m.tomarTransmisiones();
      final antes = m.puntos;
      expect(m.ejecutar('JetBlue 1164 runway 18 cleared to land'), isTrue);
      expect(a.autAterrizar, isTrue);
      expect(m.faltas, 0);
      expect(m.puntos, antes + 1);
      final t = pilotos(m);
      expect(t.single.texto, 'Runway 18 cleared to land, JetBlue 1164.');
      expect(t.single.ingles, isTrue);
    });

    test('a JetBlue en español: falta y no cumple hasta que se le hable en inglés', () {
      final m = motor();
      final a = m.crearLlegada(aerolinea: aerolineaPorCodigo('JBU'), puesto: 'P13', distancia: 5 * nm, id: 'JBU1164')!;
      m.tomarTransmisiones();
      final antes = m.puntos;
      expect(m.ejecutar('JetBlue 1164 pista 18 autorizado a aterrizar'), isTrue);
      expect(a.autAterrizar, isFalse);
      expect(m.faltas, 1);
      expect(m.puntos, antes - 50);
      expect(pilotos(m).single.texto, 'Request instructions in English, JetBlue 1164.');
      expect(m.ejecutar('JetBlue 1164 runway 18 cleared to land'), isTrue);
      expect(a.autAterrizar, isTrue);
    });

    test('a Avianca en inglés: falta, pide las instrucciones en español', () {
      final m = motor();
      final a = m.crearSalida(aerolinea: aerolineaPorCodigo('AVA'), puesto: 'P15', id: 'AVA119')!;
      final llamada = pilotos(m).single;
      expect(llamada.texto, contains('listos para retroceso y encendido'));
      expect(llamada.ingles, isFalse);
      expect(m.ejecutar('Avianca 119 push back and start up approved'), isTrue);
      expect(m.faltas, 1);
      expect(a.fase, Fase.enPuesto);
      expect(pilotos(m).single.texto, 'Solicitamos las instrucciones en español, Avianca 119.');
      expect(m.ejecutar('Avianca 119 retroceso y encendido aprobado'), isTrue);
      expect(m.faltas, 1);
      expect(a.fase, Fase.retrocediendo);
    });

    test('un «recibido» o una frase sin idioma claro no se penaliza', () {
      final m = motor();
      m.crearLlegada(aerolinea: aerolineaPorCodigo('JBU'), puesto: 'P13', distancia: 5 * nm, id: 'JBU1164');
      m.ejecutar('JetBlue 1164 recibido');
      expect(m.faltas, 0);
    });

    test('despegue en inglés y variantes del micrófono', () {
      for (final f in [
        'Dominican 191 runway 18 clear for takeoff wind 150 degress 5 knots',
        'Dominican 191 runway 18 cleared for take off, wind 150° 5 knots',
        'dominican 191 ranway 18 clear for teikof wind 150 degrees 5 knots',
        'dominican 191 ronwey 18 klir for teik of',
        'dominican 191 runway 18 clear for take of',
        'delta whiskey india 191 runway one eight clear for take-off',
      ]) {
        final m = motor();
        final a = m.crearSalida(aerolinea: aerolineaPorCodigo('DWI'), puesto: 'P15', id: 'DWI191')!;
        final o = interpretar(f, m.activos);
        expect(o.indicativo, 'DWI191', reason: f);
        expect(o.pista, '18', reason: f);
        expect(m.deducir(a, o), Accion.despegar, reason: f);
        expect(idiomaDe(f), 'en', reason: f);
      }
    });

    test('el idioma lo pone el avión nombrado (para la barra espaciadora)', () {
      final m = motor();
      m.crearLlegada(aerolinea: aerolineaPorCodigo('JBU'), puesto: 'P13', distancia: 5 * nm, id: 'JBU1164');
      m.crearSalida(aerolinea: aerolineaPorCodigo('CMP'), puesto: 'P15', id: 'CMP242');
      expect(m.inglesPara('JetBlue 1164'), isTrue);
      expect(m.inglesPara('yet blue 1164'), isTrue);
      expect(m.inglesPara('Copa 242'), isFalse);
      expect(m.inglesPara('copper 242'), isFalse);
      expect(m.inglesPara('runway'), isNull);
    });

    test('ida al aire sin autorización: lo dice el piloto en su idioma', () {
      final m = motor();
      final a = m.crearLlegada(aerolinea: aerolineaPorCodigo('JBU'), puesto: 'P13', distancia: 4000, id: 'JBU1164')!;
      for (var i = 0; i < 240 && a.fase != Fase.frustrada; i++) {
        m.tick(0.5);
      }
      expect(pilotos(m).map((t) => t.texto), contains('JetBlue 1164, going around, we had no landing clearance.'));
    });

    test('con el interruptor apagado todos hablan español y no hay falta', () {
      final m = MotorTorre(const ConfigTorre(semilla: 7, traficoAutomatico: false, posicionesOcultas: false, idiomaPorAerolinea: false));
      final a = m.crearLlegada(aerolinea: aerolineaPorCodigo('JBU'), puesto: 'P13', distancia: 5 * nm, id: 'JBU1164')!;
      expect(pilotos(m).single.texto, contains('en final pista 18'));
      expect(m.ejecutar('JetBlue 1164 pista 18 autorizado a aterrizar'), isTrue);
      expect(a.autAterrizar, isTrue);
      expect(m.faltas, 0);
    });
  });
}
