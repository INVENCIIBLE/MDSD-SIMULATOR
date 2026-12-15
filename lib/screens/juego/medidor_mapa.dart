part of 'torre_screen.dart';

/// Medidor de distancias: se arrastra con el clic central (la rueda) del
/// ratón desde un avión hasta otro punto. Un clic central sin arrastrar
/// borra las medidas.
class _MedidorMapa {
  static const int maximo = 4;
  static const double pegarPx = 28;

  final List<(PuntoMedida, PuntoMedida)> medidas = [];
  PuntoMedida? _inicio; // arrastre en curso
  PuntoMedida? _fin;
  Offset? _abajo;
  bool _movio = false;

  bool get midiendo => _inicio != null;

  /// La medida que se está arrastrando (para dibujarla).
  (PuntoMedida, PuntoMedida)? get enCurso => _inicio != null && _fin != null ? (_inicio!, _fin!) : null;

  /// El avión, VFR o punto con nombre más cercano al cursor, o el punto libre.
  PuntoMedida _punto(MotorTorre m, Offset o, Offset Function(P) aPantalla, P Function(Offset) aMundo) {
    PuntoMedida? mejor;
    var dMejor = pegarPx;
    for (final (p, pos) in avionesMedibles(m)) {
      final d = (aPantalla(pos) - o).distance;
      if (d < dMejor) {
        dMejor = d;
        mejor = p;
      }
    }
    if (mejor != null) return mejor;
    for (final p in puntosFijosMedidor(m)) {
      final d = (aPantalla(p.fijo) - o).distance;
      if (d < dMejor) {
        dMejor = d;
        mejor = p;
      }
    }
    return mejor ?? PuntoMedida.fijo(aMundo(o), '');
  }

  void empezar(MotorTorre m, Offset o, Offset Function(P) aPantalla, P Function(Offset) aMundo) {
    _inicio = _punto(m, o, aPantalla, aMundo);
    _fin = _inicio;
    _abajo = o;
    _movio = false;
  }

  void mover(MotorTorre m, Offset o, Offset Function(P) aPantalla, P Function(Offset) aMundo) {
    if (_inicio == null) return;
    if ((o - _abajo!).distance > 6) _movio = true;
    _fin = _punto(m, o, aPantalla, aMundo);
  }

  void soltar() {
    final a = _inicio, b = _fin;
    _inicio = _fin = null;
    if (a == null) return;
    if (!_movio || b == null) {
      medidas.clear(); // clic central sin arrastrar: borra
      return;
    }
    medidas.add((a, b));
    while (medidas.length > maximo) {
      medidas.removeAt(0);
    }
  }

  void cancelar() => _inicio = _fin = null;

  /// Quita las medidas de aviones que ya no están.
  void limpiar(MotorTorre m) => medidas.removeWhere((e) => posicionMedida(m, e.$1) == null || posicionMedida(m, e.$2) == null);
}

/// Punto en metros -> pantalla del mapa (igual que _MapaPainter.pt).
Offset _aPantalla(P p, Size tam, double k, double giro, Offset centro) {
  final dx = (p.x - centro.dx) * k, dy = -(p.y - centro.dy) * k;
  return Offset(tam.width / 2 + dx * cos(giro) - dy * sin(giro), tam.height / 2 + dx * sin(giro) + dy * cos(giro));
}

extension _DibujoMedidor on _MapaPainter {
  void _dibujarMedidas(Canvas c) {
    final med = medidor;
    if (med == null) return;
    final todas = [...med.medidas, ?med.enCurso];
    for (final (a, b) in todas) {
      final r = medir(m, a, b);
      final pa = posicionMedida(m, a), pb = posicionMedida(m, b);
      if (r == null || pa == null || pb == null) continue;
      final oa = pt(pa), ob = pt(pb);
      const color = Color(0xFF76FF03);
      c.drawLine(oa, ob, Paint()
        ..color = color
        ..strokeWidth = 1.6);
      for (final o in [oa, ob]) {
        c.drawCircle(o, 3.5, Paint()..color = color);
      }
      _texto(c, r.texto, Offset.lerp(oa, ob, 0.5)! + const Offset(0, -10),
          color: const Color(0xFF0B1A0B), tam: 12, fondo: true, colorFondo: const Color(0xEE76FF03));
    }
  }
}
