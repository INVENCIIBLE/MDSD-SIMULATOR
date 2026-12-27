part of 'torre_screen.dart';

/// El mapa del simulador con el personal en pista: los vehículos, el área de
/// seguridad de la 18/36 y la pista en rojo cuando el alumno la marca ocupada.
class MapaPersonal extends StatefulWidget {
  final EjercicioPersonal e;
  final bool nombres; // el rótulo de cada vehículo
  const MapaPersonal(this.e, {super.key, this.nombres = true});
  @override
  State<MapaPersonal> createState() => _MapaPersonalState();
}

class _MapaPersonalState extends State<MapaPersonal> {
  final _Etiquetas etiquetas = _Etiquetas();
  double zoom = 1, _zoomIni = 1;
  late P centro = _inicio;
  P get _inicio => widget.e.terreno.punto(1470, 120);
  Offset get _c => Offset(centro.x, centro.y);
  P _centroIni = const P(0, 0);
  Offset _focoIni = Offset.zero;

  void _acercar(double f) => setState(() => zoom = (zoom * f).clamp(0.1, 12));

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) {
        final tam = Size(c.maxWidth, c.maxHeight);
        final apaisado = tam.width > tam.height;
        // Acostado, la pista queda horizontal, como en el turno.
        final giro = apaisado ? -pi / 2 + 0.337 : 0.0;
        final base = apaisado ? min(tam.width / 3500, tam.height / 900) : min(tam.width / 1750, tam.height / 3350);
        final k = base * zoom;
        Widget b(IconData i, String ayuda, VoidCallback f) => IconButton(
              tooltip: ayuda,
              visualDensity: VisualDensity.compact,
              style: IconButton.styleFrom(backgroundColor: const Color(0xCC14242B)),
              onPressed: f,
              icon: Icon(i, color: Colors.white, size: 18),
            );
        return Stack(children: [
          Positioned.fill(
            child: Listener(
              onPointerSignal: (e) {
                if (e is PointerScrollEvent) _acercar(e.scrollDelta.dy > 0 ? 0.88 : 1.14);
              },
              child: GestureDetector(
                onScaleStart: (d) {
                  _zoomIni = zoom;
                  _centroIni = centro;
                  _focoIni = d.localFocalPoint;
                },
                onScaleUpdate: (d) => setState(() {
                  zoom = (_zoomIni * d.scale).clamp(0.1, 12);
                  final dp = d.localFocalPoint - _focoIni;
                  final x = (dp.dx * cos(giro) + dp.dy * sin(giro)) / k, y = (-dp.dx * sin(giro) + dp.dy * cos(giro)) / k;
                  centro = P(_centroIni.x - x, _centroIni.y + y);
                }),
                child: CustomPaint(
                  key: const Key('mapaPersonal'),
                  painter: _MapaPainter(widget.e.m, k, giro, _c, null, etiquetas),
                  foregroundPainter: _PersonalPainter(widget.e, k, giro, _c, widget.nombres),
                  size: tam,
                ),
              ),
            ),
          ),
          Positioned(
            left: 6,
            bottom: 6,
            child: Row(children: [
              b(Icons.add, 'Acercar', () => _acercar(1.3)),
              b(Icons.remove, 'Alejar', () => _acercar(1 / 1.3)),
              b(Icons.center_focus_strong, 'Centrar', () => setState(() {
                    zoom = 1;
                    centro = _inicio;
                  })),
            ]),
          ),
        ]);
      });
}

class _PersonalPainter extends CustomPainter {
  final EjercicioPersonal e;
  final double k, giro;
  final Offset centro;
  final bool nombres;
  _PersonalPainter(this.e, this.k, this.giro, this.centro, this.nombres);

  @override
  void paint(Canvas c, Size s) {
    c.clipRect(Offset.zero & s);
    Offset pt(P p) {
      final dx = (p.x - centro.dx) * k, dy = -(p.y - centro.dy) * k;
      return Offset(s.width / 2 + dx * cos(giro) - dy * sin(giro), s.height / 2 + dx * sin(giro) + dy * cos(giro));
    }

    final t = e.terreno;
    void texto(String x, Offset o, {Color color = const Color(0xFFFFEB3B), double tam = 12}) {
      final tp = TextPainter(text: TextSpan(text: x, style: TextStyle(color: color, fontSize: tam, fontWeight: FontWeight.w700)), textDirection: TextDirection.ltr)..layout();
      final r = Rect.fromCenter(center: o, width: tp.width + 6, height: tp.height + 2);
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3)), Paint()..color = const Color(0xDD000000));
      tp.paint(c, r.topLeft + const Offset(3, 1));
    }

    // Bravo, eco y golf no salen en el mapa del turno y aquí sirven de salida.
    for (final n in const ['B', 'E', 'G']) {
      final x = salidaPersonal(n)!;
      final path = Path();
      for (final (i, q) in x.via.indexed) {
        final o = pt(t.punto(q.$1, q.$2));
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      c.drawPath(
          path,
          Paint()
            ..color = const Color(0xFF39453F)
            ..style = PaintingStyle.stroke
            ..strokeWidth = max(2, 20 * k));
      final f = x.via.last;
      texto(n, pt(t.punto(f.$1, f.$2)));
    }

    // Área de seguridad de la pista, discontinua.
    final linea = Paint()
      ..color = e.marcada ? const Color(0xFFFF5252) : const Color(0x99FFFFFF)
      ..strokeWidth = e.marcada ? 1.8 : 1.1;
    const s0 = -extremoFranja;
    final s1 = t.largo + extremoFranja;
    if (e.marcada) {
      final esquinas = [pt(t.punto(s0, anchoFranja)), pt(t.punto(s1, anchoFranja)), pt(t.punto(s1, -anchoFranja)), pt(t.punto(s0, -anchoFranja))];
      c.drawPath(Path()..addPolygon(esquinas, true), Paint()..color = const Color(0x40FF1744));
    }
    void trazos(P a, P b) {
      final l = a.dist(b), n = max(1, (l * k / 12).floor());
      for (var i = 0; i < n; i++) {
        c.drawLine(pt(a + (b - a) * (i / n)), pt(a + (b - a) * ((i + 0.55) / n)), linea);
      }
    }

    for (final l in const [anchoFranja, -anchoFranja]) {
      trazos(t.punto(s0, l), t.punto(s1, l));
    }
    trazos(t.punto(s0, anchoFranja), t.punto(s0, -anchoFranja));
    trazos(t.punto(s1, anchoFranja), t.punto(s1, -anchoFranja));
    if (e.marcada) texto('PISTA OCUPADA', pt(t.punto(1080, 0)), color: const Color(0xFFFF8A80), tam: 11);

    // Vehículos.
    final puestas = <Rect>[];
    for (final p in e.gente) {
      if (!p.visible) continue;
      final o = pt(p.pos);
      final (color, rotulo) = switch (p.id) {
        'JT' => (const Color(0xFFFFEB3B), 'JT'),
        'VIG' => (const Color(0xFF82B1FF), 'VIGILANCIA'),
        'MTO' => (const Color(0xFFFFAB40), 'MANTENIMIENTO'),
        _ => (const Color(0xFFB2FF59), 'MIKE ${p.id.substring(1)}'),
      };
      c.save();
      c.translate(o.dx, o.dy);
      c.rotate(-p.rumbo + giro);
      c.scale((k * 1.6).clamp(0.9, 2.2));
      // Sin nombres, todos del mismo color: el color también los delata.
      _vehiculo(c, nombres ? color : const Color(0xFFFFEB3B), p.tipo == TipoPersonal.tractor);
      c.restore();
      if (!nombres) continue;
      final tp = TextPainter(text: TextSpan(text: rotulo, style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w700)), textDirection: TextDirection.ltr)..layout();
      var r = Rect.zero;
      for (final d in const [Offset(0, 22), Offset(0, -22), Offset(0, 40), Offset(0, -40), Offset(0, 58)]) {
        r = Rect.fromCenter(center: o + d, width: tp.width + 8, height: tp.height + 3);
        if (!puestas.any((q) => q.overlaps(r))) break;
      }
      puestas.add(r);
      c.drawLine(
          o,
          r.center,
          Paint()
            ..color = color.withValues(alpha: 0.7)
            ..strokeWidth = 1);
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3)), Paint()..color = const Color(0xDD000000));
      tp.paint(c, r.topLeft + const Offset(4, 1.5));
    }
  }

  /// Carrito visto desde arriba, con el frente a la derecha.
  void _vehiculo(Canvas c, Color color, bool tractor) {
    final negro = Paint()..color = const Color(0xFF111111);
    RRect caja(double x, double y, double w, double h, double r) => RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, y), width: w, height: h), Radius.circular(r));
    if (tractor) {
      for (final y in const [-5.0, 5.0]) {
        c.drawRRect(caja(-4, y, 8, 3.4, 1), negro);
        c.drawRRect(caja(5, y * 0.8, 4, 2.4, 1), negro);
      }
      c.drawRRect(caja(1, 0, 14, 6, 1.5), Paint()..color = color);
      c.drawRRect(caja(-3.5, 0, 5, 5, 1), Paint()..color = const Color(0xFF37474F));
      return;
    }
    for (final x in const [-4.5, 4.5]) {
      c.drawRRect(caja(x, 0, 3.6, 10.4, 1), negro);
    }
    c.drawRRect(caja(0, 0, 16, 9, 2.4), Paint()..color = color);
    c.drawRRect(caja(3, 0, 3, 7, 1), Paint()..color = const Color(0xFF263238));
    c.drawRRect(caja(-4.8, 0, 2, 6.4, 0.8), Paint()..color = const Color(0xFF263238));
    c.drawCircle(const Offset(-1, 0), 1.7, Paint()..color = const Color(0xFFFF6D00)); // la baliza
  }

  @override
  bool shouldRepaint(_PersonalPainter v) => true;
}
