part of 'torre_screen.dart';

/// El mapa del simulador para los ejercicios de tránsitos VFR: el norte
/// arriba, las 12 millas de cada lado a la vista y círculos a 3, 5 y 10 millas
/// de la estación. Se mueve con el dedo o el ratón y se acerca con la rueda.
class MapaVfr extends StatefulWidget {
  final MotorTorre m;
  const MapaVfr(this.m, {super.key});
  @override
  State<MapaVfr> createState() => _MapaVfrState();
}

class _MapaVfrState extends State<MapaVfr> {
  final _Etiquetas etiquetas = _Etiquetas();
  double zoom = 1, _zoomIni = 1;
  Offset centro = Offset.zero, _centroIni = Offset.zero, _focoIni = Offset.zero;

  void _acercar(double f) => setState(() => zoom = (zoom * f).clamp(0.6, 20));

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) {
        final tam = Size(c.maxWidth, c.maxHeight);
        final k = tam.width / (25.5 * nm) * zoom;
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
                  zoom = (_zoomIni * d.scale).clamp(0.6, 20);
                  final dp = d.localFocalPoint - _focoIni;
                  centro = Offset(_centroIni.dx - dp.dx / k, _centroIni.dy + dp.dy / k);
                }),
                child: CustomPaint(
                  key: const Key('mapaVfr'),
                  painter: _MapaPainter(widget.m, k, 0, centro, null, etiquetas),
                  foregroundPainter: _CirculosVfr(k, centro),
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
                    centro = Offset.zero;
                  })),
            ]),
          ),
        ]);
      });
}

/// Círculos de distancia desde la estación y qué queda a cada lado.
class _CirculosVfr extends CustomPainter {
  final double k;
  final Offset centro;
  const _CirculosVfr(this.k, this.centro);

  @override
  void paint(Canvas c, Size s) {
    c.clipRect(Offset.zero & s);
    final o = Offset(s.width / 2 - centro.dx * k, s.height / 2 + centro.dy * k);
    void texto(String t, Offset p, {double tam = 11, Color color = const Color(0xB3FFFFFF)}) {
      final tp = TextPainter(text: TextSpan(text: t, style: TextStyle(color: color, fontSize: tam, fontWeight: FontWeight.w600)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, p - Offset(tp.width / 2, tp.height / 2));
    }

    final linea = Paint()
      ..color = const Color(0x55FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final n in const [3, 5, 10]) {
      final r = n * nm * k;
      c.drawCircle(o, r, linea);
      // En la diagonal, para no tapar a los que entran por el este y el oeste.
      for (final a in const [pi / 5, pi - pi / 5]) {
        texto('$n', o + Offset(cos(a), sin(a)) * r);
      }
    }
    texto('OESTE · El Higüero, Santo Domingo', Offset(118, s.height - 58), tam: 12);
    texto('ESTE · La Romana, Punta Cana', Offset(s.width - 100, s.height - 58), tam: 12);
  }

  @override
  bool shouldRepaint(_CirculosVfr v) => v.k != k || v.centro != centro;
}
