// Autorizaciones ATC en el turno libre (pedido de wellington, 2026-12-18).

import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/autorizaciones.dart';
import 'package:mdsd_simulator/juego/torre/fraseologia.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';

MotorTorre motor({String pista = '36', int minutos = 2, bool idiomaPorAerolinea = true}) => MotorTorre(ConfigTorre(
      pistaEnUso: pista,
      semilla: 7,
      traficoAutomatico: false,
      posicionesOcultas: false,
      idiomaPorAerolinea: idiomaPorAerolinea,
      autorizacionesAtc: true,
      minutosRetrocesoAtc: minutos,
    ));

void avanzar(MotorTorre m, double s) {
  for (var t = 0.0; t < s; t += 0.5) {
    m.tick(0.5);
  }
}

List<String> textos(MotorTorre m) => m.tomarTransmisiones().map((t) => t.texto).toList();

void main() {
  final cmp = aerolineaPorCodigo('CMP')!;
  final jbu = aerolineaPorCodigo('JBU')!;

  test('la salida pide primero la autorización ATC y, 2 minutos después de recibirla, el retroceso', () {
    final m = motor();
    final a = m.crearSalida(aerolinea: cmp, puesto: 'P15', id: 'CMP242', conAtc: true)!;
    final llamada = textos(m).last;
    expect(llamada, contains('solicito autorización IFR'));
    expect(a.pideAtc, isTrue);
    final atc = m.autorizacionAtc(a)!;
    expect(atc.sid, isNotEmpty, reason: 'con la 36 lleva SID');
    expect(m.entiende(atc.frase()), isTrue);
    expect(m.ejecutar(atc.frase()), isTrue);
    final t = m.tomarTransmisiones();
    expect(t.any((x) => x.texto.startsWith('Autorizado a ${atc.destino}')), isTrue, reason: t.map((x) => x.texto).join('\n'));
    expect(t.any((x) => x.texto.contains('correcta')), isTrue);
    expect(a.pideAtc, isFalse);
    avanzar(m, 110);
    expect(textos(m).where((x) => x.contains('retroceso')), isEmpty, reason: 'aún no pasan los 2 minutos');
    avanzar(m, 15);
    expect(textos(m).last, contains('listos para retroceso y encendido'));
  });

  test('con 3 elementos bien vale aunque uno esté mal; con 2 no', () {
    final m = motor(minutos: 1);
    final a = m.crearSalida(aerolinea: cmp, puesto: 'P15', id: 'CMP242', conAtc: true)!;
    m.tomarTransmisiones();
    final atc = m.autorizacionAtc(a)!;
    final destino = atc.frase().split(',')[1]; // « autorizado a Mike Papa… ruta plan de vuelo»
    // Solo destino+ruta bien y un código equivocado: 2 de 6, no vale.
    m.ejecutar('Copa 242,$destino, código 7 7 7 1');
    expect(textos(m).any((x) => x.contains('confirme la autorización')), isTrue);
    expect(a.pideAtc, isTrue);
    // Destino, ruta, frecuencia bien y código mal: 3 de 6, vale.
    m.ejecutar('Copa 242,$destino, código 7 7 7 1, frecuencia de salida uno uno nueve decimal tres');
    final t = textos(m);
    expect(a.pideAtc, isFalse, reason: t.join('\n'));
    expect(t.any((x) => x.contains('aceptada (3 de 6 bien)')), isTrue, reason: t.join('\n'));
    avanzar(m, 62);
    expect(textos(m).last, contains('listos para retroceso y encendido'));
  });

  test('«cleared to…» a medias es la autorización, no un retroceso, y lo dicho se suma', () {
    final m = motor(pista: '18');
    final a = m.crearSalida(aerolinea: jbu, puesto: 'P15', id: 'JBU119', conAtc: true)!;
    m.crearSalida(aerolinea: cmp, puesto: 'P16', id: 'CMP242', conAtc: true);
    m.tomarTransmisiones();
    final atc = m.autorizacionAtc(a)!;
    final inicio = 'jetblue 119 cleared to ${letrasOaci(atc.destino)}';
    // El micrófono abierto no la corta en la pausa.
    expect(m.pausaParaCortar('jetblue 119 cleared to'), isNull);
    expect(m.pausaParaCortar(inicio), isNull);
    m.ejecutar(inicio);
    var t = textos(m);
    expect(t.any((x) => x.contains('we have not received our ATC clearance')), isFalse, reason: t.join('\n'));
    expect(t.any((x) => x.contains('confirm the clearance')), isTrue, reason: t.join('\n'));
    // Sigue sin repetir el indicativo.
    final resto = 'squawk ${atc.codigo} departure frequency 119.3';
    expect(m.entiende(resto), isTrue);
    m.ejecutar(resto);
    t = textos(m);
    expect(a.pideAtc, isFalse, reason: t.join('\n'));
    expect(t.any((x) => x.contains('aceptada (3 de 6 bien)')), isTrue, reason: t.join('\n'));
    expect(m.avion('CMP242')!.pideAtc, isTrue);
    // El retroceso sin autorización se sigue negando.
    m.ejecutar('copa 242 retroceso y encendido aprobado pista 18');
    expect(textos(m).any((x) => x.contains('aún no tenemos la autorización ATC')), isTrue);
  });

  test('sin autorización no hace el retroceso; con la 18 lleva SID 5J', () {
    final m = motor(pista: '18');
    final a = m.crearSalida(aerolinea: jbu, puesto: 'P15', id: 'JBU119', conAtc: true)!;
    expect(textos(m).last, contains('request IFR clearance'));
    m.ejecutar('jetblue one one niner push back and start up approved');
    expect(textos(m).any((x) => x.contains('ATC clearance')), isTrue);
    expect(a.fase, Fase.enPuesto);
    final atc = m.autorizacionAtc(a)!;
    expect(atc.sid, endsWith('5J'));
    expect(atc.frase(), contains('via the SID'));
    m.ejecutar(atc.frase());
    expect(a.pideAtc, isFalse);
    expect(textos(m).any((x) => x.startsWith('Cleared to')), isTrue);
  });

  test('vale el nivel de la tirilla o 15000 pies', () {
    final m = motor();
    final a = m.crearSalida(aerolinea: cmp, puesto: 'P15', id: 'CMP242', conAtc: true)!;
    m.tomarTransmisiones();
    final atc = m.autorizacionAtc(a)!;
    final r = revisarAtcTurno(atc, atc.copiaCon(nivel: '150').frase());
    expect(r.mal, isEmpty);
    expect(r.enPies, isTrue);
  });

  test('sin la opción, la salida pide el retroceso de una vez', () {
    final m = MotorTorre(const ConfigTorre(semilla: 7, traficoAutomatico: false));
    m.crearSalida(aerolinea: cmp, puesto: 'P15', id: 'CMP242');
    expect(textos(m).last, contains('listos para retroceso'));
  });

  test('en el turno libre automático las salidas llaman pidiendo la autorización', () {
    final m = MotorTorre(const ConfigTorre(semilla: 3, autorizacionesAtc: true, transitosVfr: false));
    var pidio = false;
    for (var t = 0.0; t < 1800 && !pidio; t += 0.5) {
      m.tick(0.5);
      pidio = m.tomarTransmisiones().any((x) => x.texto.contains('autorización IFR') || x.texto.contains('IFR clearance'));
    }
    expect(pidio, isTrue);
  });
}
