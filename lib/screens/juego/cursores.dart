// Cursores de la clase: cada uno ve dónde apuntan los demás en el mapa. Las
// posiciones van en metros del aeródromo, así coinciden aunque cada pantalla
// tenga otro zoom o giro. El instructor los puede apagar para todos.

part of 'torre_screen.dart';

class _Cursor {
  String nombre, rol;
  final CursorSuave suave = CursorSuave();
  DateTime t = DateTime.now();
  _Cursor(this.nombre, this.rol);
}

double _ahoraMs() => DateTime.now().microsecondsSinceEpoch / 1000;

class _Cursores {
  bool visibles = true;
  final Map<String, _Cursor> porId = {};
  DateTime _ultimoEnvio = DateTime.fromMillisecondsSinceEpoch(0);
  bool _fuera = true;

  /// Cada cuánto mando mi cursor (ms). El que lo recibe lo suaviza.
  static const int cadaMs = 33;

  /// Mensaje {'t': 'cursor', 'de', 'nombre', 'rol', 'x', 'y', 'ms'} de otro.
  void recibir(Map<String, dynamic> j) {
    final de = '${j['de'] ?? ''}';
    if (de.isEmpty) return;
    final x = j['x'], y = j['y'];
    if (x is! num || y is! num) {
      porId.remove(de);
      return;
    }
    final c = porId.putIfAbsent(de, () => _Cursor('', ''));
    c
      ..nombre = '${j['nombre'] ?? ''}'
      ..rol = '${j['rol'] ?? ''}'
      ..t = DateTime.now();
    final ms = j['ms'];
    c.suave.agregar(P(x.toDouble(), y.toDouble()), _ahoraMs(), ms is num ? ms.toDouble() : null);
  }

  /// Los que se movieron en los últimos 20 s.
  List<_Cursor> get vivos {
    final ahora = DateTime.now();
    porId.removeWhere((_, c) => ahora.difference(c.t).inSeconds > 20);
    return visibles ? porId.values.toList() : const [];
  }

  /// Alguno todavía se está deslizando (hay que repintar).
  bool get moviendose {
    final a = _ahoraMs();
    return visibles && porId.values.any((c) => c.suave.enMovimiento(a));
  }

  /// Manda mi cursor (en metros), unas 30 veces por segundo.
  /// [p] null = salí del mapa.
  void mover(P? p, bool Function(String) enviar) {
    if (!visibles) return;
    final ahora = DateTime.now();
    if (p == null) {
      if (!_fuera) enviar(jsonEncode({'t': 'cursor', 'x': null, 'y': null}));
      _fuera = true;
      return;
    }
    if (ahora.difference(_ultimoEnvio).inMilliseconds < cadaMs) return;
    _ultimoEnvio = ahora;
    _fuera = false;
    enviar(jsonEncode({'t': 'cursor', 'x': p.x.round(), 'y': p.y.round(), 'ms': ahora.millisecondsSinceEpoch}));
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
      'estudiante' || 'anfitrion' => const Color(0xFF4FC3F7),
      _ => const Color(0xFFF48FB1),
    };

class _CursoresPainter extends CustomPainter {
  final _Cursores cursores;
  final double k, giro;
  final Offset centro;
  _CursoresPainter(this.cursores, this.k, this.giro, this.centro, Listenable cuadro) : super(repaint: cuadro);

  @override
  void paint(Canvas c, Size tam) {
    final ahora = _ahoraMs();
    for (final cur in cursores.vivos) {
      final pos = cur.suave.en(ahora);
      if (pos == null) continue;
      final dx = (pos.x - centro.dx) * k, dy = -(pos.y - centro.dy) * k;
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
      c.drawPath(
        flecha,
        Paint()
          ..color = Colors.black
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: cur.nombre,
          style: const TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.w700),
        ),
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
/// tapa el mapa: los clics y arrastres pasan a lo de abajo. Se repinta en
/// cada cuadro de la pantalla mientras algún cursor se mueve (solo esta capa).
Widget _capaCursores({required _Cursores cursores, required Size tam, required double k, required double giro, required Offset centro, required bool Function(String) enviar}) => Positioned.fill(
  child: _CapaCursores(cursores: cursores, tam: tam, k: k, giro: giro, centro: centro, enviar: enviar),
);

class _CapaCursores extends StatefulWidget {
  final _Cursores cursores;
  final Size tam;
  final double k, giro;
  final Offset centro;
  final bool Function(String) enviar;
  const _CapaCursores({required this.cursores, required this.tam, required this.k, required this.giro, required this.centro, required this.enviar});

  @override
  State<_CapaCursores> createState() => _CapaCursoresState();
}

class _CapaCursoresState extends State<_CapaCursores> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<int> _cuadro = ValueNotifier(0);
  bool _quieto = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) {
      // Un cuadro más después de parar, para dejarlos en su sitio final.
      final mueve = widget.cursores.moviendose;
      if (mueve || !_quieto) _cuadro.value++;
      _quieto = !mueve;
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _cuadro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return MouseRegion(
      opaque: false,
      onHover: (e) => w.cursores.mover(_aMundo(e.localPosition, w.tam, w.k, w.giro, w.centro), w.enviar),
      onExit: (_) => w.cursores.mover(null, w.enviar),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerMove: (e) => w.cursores.mover(_aMundo(e.localPosition, w.tam, w.k, w.giro, w.centro), w.enviar),
        child: IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(size: w.tam, painter: _CursoresPainter(w.cursores, w.k, w.giro, w.centro, _cuadro)),
          ),
        ),
      ),
    );
  }
}
