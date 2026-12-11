// Cursores de la clase: cada uno ve dónde apuntan los demás en el mapa. Las
// posiciones van en metros del aeródromo, así coinciden aunque cada pantalla
// tenga otro zoom o giro. El instructor los puede apagar para todos.

part of 'torre_screen.dart';

class _Cursor {
  final String nombre, rol;
  final P pos;
  final DateTime t;
  const _Cursor(this.nombre, this.rol, this.pos, this.t);
}

class _Cursores {
  bool visibles = true;
  final Map<String, _Cursor> porId = {};
  DateTime _ultimoEnvio = DateTime.fromMillisecondsSinceEpoch(0);
  bool _fuera = true;

  /// Mensaje {'t': 'cursor', 'de', 'nombre', 'rol', 'x', 'y'} de otro.
  void recibir(Map<String, dynamic> j) {
    final de = '${j['de'] ?? ''}';
    if (de.isEmpty) return;
    final x = j['x'], y = j['y'];
    if (x is! num || y is! num) {
      porId.remove(de);
      return;
    }
    porId[de] = _Cursor('${j['nombre'] ?? ''}', '${j['rol'] ?? ''}', P(x.toDouble(), y.toDouble()), DateTime.now());
  }

  /// Los que se movieron en los últimos 20 s.
  List<_Cursor> get vivos {
    final ahora = DateTime.now();
    porId.removeWhere((_, c) => ahora.difference(c.t).inSeconds > 20);
    return visibles ? porId.values.toList() : const [];
  }

  /// Manda mi cursor (en metros), como mucho unas 12 veces por segundo.
  /// [p] null = salí del mapa.
  void mover(P? p, bool Function(String) enviar) {
    if (!visibles) return;
    final ahora = DateTime.now();
    if (p == null) {
      if (!_fuera) enviar(jsonEncode({'t': 'cursor', 'x': null, 'y': null}));
      _fuera = true;
      return;
    }
    if (ahora.difference(_ultimoEnvio).inMilliseconds < 80) return;
    _ultimoEnvio = ahora;
    _fuera = false;
    enviar(jsonEncode({'t': 'cursor', 'x': p.x.round(), 'y': p.y.round()}));
  }
}

/// Punto de la pantalla del mapa -> metros (lo inverso de _MapaPainter.pt).
P _aMundo(Offset o, Size tam, double k, double giro, Offset centro) {
  final vx = o.dx - tam.width / 2, vy = o.dy - tam.height / 2;
  final dx = vx * cos(-giro) - vy * sin(-giro);
  final dy = vx * sin(-giro) + vy * cos(-giro);
  return P(centro.dx + dx / k, centro.dy - dy / k);
}

Color _colorRol(String rol) => switch (rol) {
      'instructor' => const Color(0xFFFFC107),
      'estudiante' => const Color(0xFF4FC3F7),
      _ => const Color(0xFFF48FB1),
    };

class _CursoresPainter extends CustomPainter {
  final List<_Cursor> cursores;
  final double k, giro;
  final Offset centro;
  _CursoresPainter(this.cursores, this.k, this.giro, this.centro);

  @override
  void paint(Canvas c, Size tam) {
    for (final cur in cursores) {
      final dx = (cur.pos.x - centro.dx) * k, dy = -(cur.pos.y - centro.dy) * k;
      final o = Offset(tam.width / 2 + dx * cos(giro) - dy * sin(giro), tam.height / 2 + dx * sin(giro) + dy * cos(giro));
      if (o.dx < -20 || o.dy < -20 || o.dx > tam.width + 20 || o.dy > tam.height + 20) continue;
      final color = _colorRol(cur.rol);
      final flecha = Path()
        ..moveTo(o.dx, o.dy)
        ..lineTo(o.dx, o.dy + 17)
        ..lineTo(o.dx + 4.5, o.dy + 13)
        ..lineTo(o.dx + 8, o.dy + 20)
        ..lineTo(o.dx + 10.5, o.dy + 19)
        ..lineTo(o.dx + 7, o.dy + 12)
        ..lineTo(o.dx + 12.5, o.dy + 12)
        ..close();
      c.drawPath(flecha, Paint()..color = color);
      c.drawPath(flecha, Paint()
        ..color = Colors.black
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2);
      final tp = TextPainter(
        text: TextSpan(text: cur.nombre, style: const TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.w700)),
        textDirection: TextDirection.ltr,
      )..layout();
      final caja = Rect.fromLTWH(o.dx + 12, o.dy + 18, tp.width + 8, tp.height + 3);
      c.drawRRect(RRect.fromRectAndRadius(caja, const Radius.circular(4)), Paint()..color = color);
      tp.paint(c, Offset(caja.left + 4, caja.top + 1.5));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

/// Capa sobre el mapa: pinta los cursores de los demás y manda el mío. No
/// tapa el mapa: los clics y arrastres pasan a lo de abajo.
Widget _capaCursores({
  required _Cursores cursores,
  required Size tam,
  required double k,
  required double giro,
  required Offset centro,
  required bool Function(String) enviar,
}) {
  return Positioned.fill(
    child: MouseRegion(
      opaque: false,
      onHover: (e) => cursores.mover(_aMundo(e.localPosition, tam, k, giro, centro), enviar),
      onExit: (_) => cursores.mover(null, enviar),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerMove: (e) => cursores.mover(_aMundo(e.localPosition, tam, k, giro, centro), enviar),
        child: CustomPaint(size: tam, painter: _CursoresPainter(cursores.vivos, k, giro, centro)),
      ),
    ),
  );
}
