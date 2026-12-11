import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/aproximacion_rnav.dart';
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
      expect(r.distanciaDe(RamaRnav.haged, 'SD150') / nm, closeTo(10.1, 0.05));
      expect(r.largo(RamaRnav.haged) / nm, closeTo(16.1, 0.05));
      expect(r.largo(RamaRnav.xoxon) / nm, closeTo(16.1, 0.05));
      // El umbral de la carta es el nodo T18 del simulador.
      expect(r.puntos['THR18']!.dist(mdsdNodos['T18']!.let((v) => P(v[0], v[1]))), lessThan(1));
      // HAGED al oeste, XOXON al este, ITMIN al norte.
      expect(r.puntos['HAGED']!.x, lessThan(r.puntos['SD150']!.x));
      expect(r.puntos['XOXON']!.x, greaterThan(r.puntos['SD150']!.x));
      expect(r.puntos['ITMIN']!.y, greaterThan(r.puntos['SD150']!.y));
    });

    test('las llegadas siguen la rama y pasan por SD150', () {
      final m = motor();
      final vistas = <RamaRnav>{};
      for (var i = 0; i < 12 && vistas.length < 3; i++) {
        final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', distancia: 30 * nm)!;
        expect(a.rama, isNotNull);
        vistas.add(a.rama!);
        a.fuera = true;
        m.tick(0.1);
      }
      expect(vistas, RamaRnav.values.toSet());

      final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', distancia: 20 * nm)!;
      final rama = a.rama!;
      final sd150 = m.rnav.puntos['SD150']!;
      var minimo = double.infinity;
      for (var t = 0.0; t < 900 && a.fase == Fase.enFinal; t += 0.5) {
        m.tick(0.5);
        if (a.fase == Fase.enFinal) minimo = minimo < a.pos.dist(sd150) ? minimo : a.pos.dist(sd150);
        if (a.distFinal < 12 * nm && a.distFinal > 10.5 * nm) {
          // En la rama, todavía no en la final.
          final entrada = m.rnav.puntos[rama == RamaRnav.itmin ? 'ITMIN' : rama.nombre]!;
          final d = _distSegmento(a.pos, entrada, sd150);
          expect(d, lessThan(5));
        }
        if (!a.autAterrizar && a.distFinal < 4 * nm) m.ejecutar('jetblue ${a.id.substring(3)} autorizado a aterrizar pista 18');
      }
      expect(minimo, lessThan(150));
      expect(a.fase, isNot(Fase.enFinal));
    });

    test('solo entradas encendidas; todas apagadas = directo a la final', () {
      final m = motor();
      m.rnav.cambiar(ParteRnav.haged, false);
      m.rnav.cambiar(ParteRnav.itmin, false);
      for (var i = 0; i < 5; i++) {
        final a = m.crearLlegada(aerolinea: jbu, puesto: 'P13', distancia: 30 * nm)!;
        expect(a.rama, RamaRnav.xoxon);
        a.fuera = true;
        m.tick(0.1);
      }
      m.rnav.cambiar(ParteRnav.xoxon, false);
      final b = m.crearLlegada(aerolinea: jbu, puesto: 'P13', distancia: 10 * nm)!;
      expect(b.rama, isNull);
      expect(_distSegmento(b.pos, m.enUso.punto(-20 * nm), m.enUso.umbral), lessThan(1));
    });

    test('por defecto todo encendido; en la 36 no se usa', () {
      final m = motor();
      expect(m.rnav.todas, isTrue);
      final m36 = motor(pista: '36');
      final a = m36.crearLlegada(aerolinea: jbu, puesto: 'P13', distancia: 30 * nm)!;
      expect(a.rama, isNull);
    });

    test('la clase lleva al instructor las partes encendidas', () {
      final m = motor();
      m.rnav.cambiar(ParteRnav.circulo, false);
      m.rnav.cambiar(ParteRnav.xoxon, false);
      final foto = FotoClase.deJson(FotoClase.de(m).aJson());
      final espejo = motor();
      foto.aplicar(espejo);
      expect(espejo.rnav.activa(ParteRnav.circulo), isFalse);
      expect(espejo.rnav.activa(ParteRnav.xoxon), isFalse);
      expect(espejo.rnav.activa(ParteRnav.haged), isTrue);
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
