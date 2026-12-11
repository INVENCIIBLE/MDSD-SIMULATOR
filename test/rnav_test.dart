import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/clase.dart';
import 'package:mdsd_simulator/juego/torre/fraseologia.dart';
import 'package:mdsd_simulator/juego/torre/mdsd_datos.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';

MotorTorre motor({String pista = '18'}) =>
    MotorTorre(ConfigTorre(pistaEnUso: pista, semilla: 7, traficoAutomatico: false, posicionesOcultas: false));

void main() {
  final jbu = aerolineaPorCodigo('JBU')!;

  group('RNAV pista 18', () {
    test('distancias de la carta', () {
      final r = motor().rnav;
      double nmEntre(String a, String b) => r.puntos[a]!.dist(r.puntos[b]!) / nm;
      expect(nmEntre('HAGED', 'SD150'), closeTo(6.0, 0.05));
      expect(nmEntre('XOXON', 'SD150'), closeTo(6.0, 0.05));
      expect(nmEntre('ITMIN', 'SD150'), closeTo(6.0, 0.05));
      expect(nmEntre('KOHIL', 'ITMIN'), closeTo(6.0, 0.05));
      expect(nmEntre('SD150', 'SD182'), closeTo(5.1, 0.05));
      expect(nmEntre('SD182', 'THR18'), closeTo(5.0, 0.05));
      expect(r.distanciaDe('HAGED', 'SD150') / nm, closeTo(10.1, 0.05));
      expect(r.largo('HAGED') / nm, closeTo(16.1, 0.05));
      expect(r.largo('XOXON') / nm, closeTo(16.1, 0.05));
      // El umbral de la carta es el nodo T18 del simulador.
      expect(r.puntos['THR18']!.dist(mdsdNodos['T18']!.let((v) => P(v[0], v[1]))), lessThan(1));
      // HAGED al oeste, XOXON al este, ITMIN al norte.
      expect(r.puntos['HAGED']!.x, lessThan(r.puntos['SD150']!.x));
      expect(r.puntos['XOXON']!.x, greaterThan(r.puntos['SD150']!.x));
      expect(r.puntos['ITMIN']!.y, greaterThan(r.puntos['SD150']!.y));
    });

    test('las llegadas siguen la rama y pasan por SD150', () {
      final m = motor();
      final vistas = <String>{};
      for (var i = 0; i < 12 && vistas.length < 3; i++) {
        final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', distancia: 30 * nm)!;
        expect(a.rama, isNotNull);
        vistas.add(a.rama!);
        a.fuera = true;
        m.tick(0.1);
      }
      expect(vistas, m.rnav.ramas.toSet());

      final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', distancia: 20 * nm)!;
      final rama = a.rama!;
      final sd150 = m.rnav.puntos['SD150']!;
      var minimo = double.infinity;
      for (var t = 0.0; t < 900 && a.fase == Fase.enFinal; t += 0.5) {
        m.tick(0.5);
        if (a.fase == Fase.enFinal) minimo = minimo < a.pos.dist(sd150) ? minimo : a.pos.dist(sd150);
        if (a.distFinal < 12 * nm && a.distFinal > 10.5 * nm) {
          // En la rama, todavía no en la final.
          final entrada = m.rnav.puntos[rama]!;
          final d = _distSegmento(a.pos, entrada, sd150);
          expect(d, lessThan(5));
        }
        if (!a.autAterrizar && a.distFinal < 4 * nm) m.ejecutar('jetblue ${a.id.substring(3)} autorizado a aterrizar pista 18');
      }
      expect(minimo, lessThan(150));
      expect(a.fase, isNot(Fase.enFinal));
    });

    test('apagar el dibujo no cambia el tráfico', () {
      final m = motor();
      m.rnav.cambiarTodas(false);
      final vistas = <String>{};
      for (var i = 0; i < 15 && vistas.length < 3; i++) {
        final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', distancia: 30 * nm)!;
        expect(a.rama, isNotNull);
        vistas.add(a.rama!);
        a.fuera = true;
        m.tick(0.1);
      }
      expect(vistas, m.rnav.ramas.toSet());
    });

    test('por defecto todo encendido; en la 36 se usa la RNAV 36', () {
      final m = motor();
      expect(m.rnav.todas, isTrue);
      expect(m.rnavEnUso, same(m.rnav));
      final m36 = motor(pista: '36');
      expect(m36.rnavEnUso, same(m36.rnav36));
      final a = m36.crearLlegada(aerolinea: jbu, puesto: 'P13', distancia: 30 * nm)!;
      expect(m36.rnav36.ramas, contains(a.rama));
    });

    test('la clase lleva al instructor las partes encendidas', () {
      final m = motor();
      m.rnav.cambiar('circulo', false);
      m.rnav.cambiar('XOXON', false);
      final foto = FotoClase.deJson(FotoClase.de(m).aJson());
      final espejo = motor();
      foto.aplicar(espejo);
      expect(espejo.rnav.activa('circulo'), isFalse);
      expect(espejo.rnav.activa('XOXON'), isFalse);
      expect(espejo.rnav.activa('HAGED'), isTrue);
    });
  });

  group('RNAV pista 36', () {
    test('distancias de la carta', () {
      final r = motor(pista: '36').rnav36;
      double nmEntre(String a, String b) => r.puntos[a]!.dist(r.puntos[b]!) / nm;
      expect(nmEntre('SUSUS', 'SD160'), closeTo(6.0, 0.05));
      expect(nmEntre('ILELU', 'SD160'), closeTo(6.0, 0.05));
      expect(nmEntre('JBREE', 'SD160'), closeTo(6.0, 0.05));
      expect(nmEntre('MEDAD', 'JBREE'), closeTo(6.0, 0.05));
      expect(nmEntre('SD160', 'SD361'), closeTo(5.02, 0.05));
      expect(nmEntre('SD361', 'THR36'), closeTo(5.0, 0.05));
      expect(r.distanciaDe('SUSUS', 'SD160') / nm, closeTo(10.0, 0.05));
      expect(r.largo('SUSUS') / nm, closeTo(16.0, 0.05));
      expect(r.largo('ILELU') / nm, closeTo(16.0, 0.05));
      expect(r.largo('JBREE') / nm, closeTo(22.0, 0.1));
      // El umbral de la carta es el nodo T36 del simulador.
      expect(r.puntos['THR36']!.dist(mdsdNodos['T36']!.let((v) => P(v[0], v[1]))), lessThan(1));
      // Los umbrales de las dos cartas quedan a la distancia de la pista (2991 m).
      expect(motor().rnav.puntos['THR18']!.dist(r.puntos['THR36']!), closeTo(2991, 15));
      // SUSUS al oeste, ILELU al este, JBREE y MEDAD al sur.
      expect(r.puntos['SUSUS']!.x, lessThan(r.puntos['SD160']!.x));
      expect(r.puntos['ILELU']!.x, greaterThan(r.puntos['SD160']!.x));
      expect(r.puntos['JBREE']!.y, lessThan(r.puntos['SD160']!.y));
      expect(r.puntos['MEDAD']!.y, lessThan(r.puntos['JBREE']!.y));
    });

    test('las esperas quedan del lado de la carta', () {
      final r = motor(pista: '36').rnav36;
      final esperas = r.parte('esperas').esperas;
      for (final e in esperas) {
        final cont = r.contornoEspera(e);
        expect(cont[1].dist(r.puntos[e.fijo]!), lessThan(1));
        // ILELU: viraje a la izquierda, el hipódromo queda al sur y al este.
        // SUSUS: viraje a la derecha, queda al sur y al oeste.
        final medio = cont.reduce((a, b) => a + b) * (1 / cont.length);
        expect(medio.y, lessThan(r.puntos[e.fijo]!.y));
        if (e.fijo == 'ILELU') expect(medio.x, greaterThan(r.puntos['ILELU']!.x));
        if (e.fijo == 'SUSUS') expect(medio.x, lessThan(r.puntos['SUSUS']!.x));
      }
    });

    test('las llegadas siguen la rama y pasan por SD160 y SD361', () {
      final m = motor(pista: '36');
      final vistas = <String>{};
      for (var i = 0; i < 15 && vistas.length < 3; i++) {
        final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', distancia: 30 * nm)!;
        vistas.add(a.rama!);
        a.fuera = true;
        m.tick(0.1);
      }
      expect(vistas, m.rnav36.ramas.toSet());

      final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', distancia: 25 * nm)!;
      final rama = a.rama!;
      final sd160 = m.rnav36.puntos['SD160']!, sd361 = m.rnav36.puntos['SD361']!;
      var min160 = double.infinity, min361 = double.infinity;
      for (var t = 0.0; t < 1200 && a.fase == Fase.enFinal; t += 0.5) {
        m.tick(0.5);
        if (a.fase == Fase.enFinal) {
          min160 = min160 < a.pos.dist(sd160) ? min160 : a.pos.dist(sd160);
          min361 = min361 < a.pos.dist(sd361) ? min361 : a.pos.dist(sd361);
        }
        if (a.distFinal < 15 * nm && a.distFinal > 10.5 * nm) {
          final entrada = m.rnav36.puntos[rama]!;
          expect(_distSegmento(a.pos, entrada, sd160), lessThan(5));
        }
        if (!a.autAterrizar && a.distFinal < 4 * nm) m.ejecutar('jetblue ${a.id.substring(3)} autorizado a aterrizar pista 36');
      }
      expect(min160, lessThan(150));
      expect(min361, lessThan(150));
      expect(a.fase, isNot(Fase.enFinal));
    });

    test('apagar el dibujo no cambia el tráfico y la clase lo lleva', () {
      final m = motor(pista: '36');
      m.rnav36.cambiarTodas(false);
      final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', distancia: 30 * nm)!;
      expect(m.rnav36.ramas, contains(a.rama));

      m.rnav36.cambiarTodas(true);
      m.rnav36.cambiar('esperas', false);
      final foto = FotoClase.deJson(FotoClase.de(m).aJson());
      final espejo = motor(pista: '36');
      foto.aplicar(espejo);
      expect(espejo.rnav36.activa('esperas'), isFalse);
      expect(espejo.rnav36.activa('ILELU'), isTrue);
      // Sin el dato (instructor con versión vieja), todo encendido.
      final vieja = FotoClase.de(m).aJson()..remove('rnav36');
      FotoClase.deJson(vieja).aplicar(espejo);
      expect(espejo.rnav36.todas, isTrue);
    });
  });
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}

double _distSegmento(P p, P a, P b) {
  final ab = b - a, ap = p - a;
  final l2 = ab.x * ab.x + ab.y * ab.y;
  var t = (ap.x * ab.x + ap.y * ab.y) / l2;
  t = t.clamp(0.0, 1.0);
  return p.dist(a + ab * t);
}
