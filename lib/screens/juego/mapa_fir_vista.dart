// Mapa de la FIR Santo Domingo del modo «Destinos» (datos en
// lib/juego/torre/mapa_fir.dart): las SID de la pista en el centro y, alrededor,
// los puntos limítrofes a los que siguen los aviones.

part of 'ejercicios_salidas_screen.dart';

/// Encaje de la FIR en la pantalla, con el norte arriba.
class _VistaFir {
  final String pista;
  final Size size;
  late final double esc; // px por grado de latitud
  late final double _cos = cos(coordenadasSid['RW$pista']![0] * pi / 180);
  late final Offset _centro;

  /// Pantalla chica: letra menor y solo los nombres de los puntos que se estudian.
  bool get chica => size.width < 520;

  static const _oeste = 71.98, _este = 68.0, _norte = 20.417, _sur = 16.0;

  _VistaFir(this.pista, this.size) {
    final lado = chica ? 40.0 : 52.0, alto = chica ? 22.0 : 30.0;
    esc = max(1, min((size.width - 2 * lado) / ((_oeste - _este) * _cos), (size.height - 2 * alto) / (_norte - _sur)));
    _centro = size.center(Offset.zero);
  }

  Offset geo(List<double> c) => _centro + Offset(((_oeste + _este) / 2 - c[1]) * _cos * esc, ((_norte + _sur) / 2 - c[0]) * esc);

  /// De los metros del mapa de la pista a la pantalla.
  Offset aPantalla(P p) {
    final ref = coordenadasSid['RW$pista']!;
    return geo([ref[0] + p.y / 60 / 1852, ref[1] - p.x / 60 / 1852 / _cos]);
  }

  Offset fir(String n) => geo(puntosFir[n]!);
  Offset finDe(Sid s) => geo(coordenadasSid[s.fin]!);

  /// El más cercano al toque entre [lugares] (null si queda lejos).
  T? cercano<T>(Offset o, Map<T, Offset> lugares) {
    final n = lugares.entries.reduce((a, b) => (a.value - o).distance <= (b.value - o).distance ? a : b);
    return (n.value - o).distance <= 28 ? n.key : null;
  }
}

/// Un tramo que se dibuja sobre el mapa.
typedef _TramoFir = ({List<P> camino, Color color, bool punteado});

class _PintorFir extends CustomPainter {
  final _VistaFir vista;
  final bool nombres;

  /// Puntos y SID que se resaltan, con su color. Estos siempre llevan nombre.
  final Map<String, Color> puntos, salidas;

  /// Punto por el que se pregunta: lleva un círculo.
  final String? foco;
  final List<_TramoFir> tramos;

  /// Lo que vuela el avión, hasta [t].
  final List<P> vuelo;
  final Color colorVuelo;
  final double t;
  _PintorFir({
    required this.vista,
    required this.nombres,
    this.puntos = const {},
    this.salidas = const {},
    this.foco,
    this.tramos = const [],
    this.vuelo = const [],
    this.colorVuelo = _bien,
    this.t = 0,
  });

  static const _tenue = Color(0xFF7F9A9C), _punto = Color(0xFF90CAF9);

  Path _camino(Iterable<Offset> l, {bool cerrar = false}) => Path()..addPolygon(l.toList(), cerrar);

  void _raya(Canvas c, Path p, Color col, double ancho) => c.drawPath(p, Paint()
    ..color = col
    ..style = PaintingStyle.stroke
    ..strokeWidth = ancho
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round);

  void _rayitas(Canvas c, Path p, Color col, double ancho) {
    for (final m in p.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 10) {
        _raya(c, m.extractPath(d, min(d + 5, m.length)), col, ancho);
      }
    }
  }

  @override
  void paint(Canvas c, Size size) {
    final todo = Offset.zero & size;
    c.clipRect(todo);
    c.drawRect(todo, Paint()..color = const Color(0xFF17394A));
    for (final isla in costaFir) {
      final p = _camino(isla.map(vista.geo), cerrar: true);
      c.drawPath(p, Paint()..color = _pasto);
      _raya(c, p, const Color(0xFF3F6B55), 1);
    }

    // Fuera de la FIR, más oscuro. Con evenOdd: en la web, Path.combine oscurecía todo.
    final fir = _camino(limiteFir.map(vista.geo), cerrar: true);
    final fuera = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(todo.inflate(2))
      ..addPolygon([for (final p in limiteFir) vista.geo(p)], true);
    c.drawPath(fuera, Paint()..color = const Color(0x99091216));
    _raya(c, fir, const Color(0xFFCFD8DC), 1.6);

    final tam = vista.chica ? 10.0 : 12.0;
    _texto(c, 'FIR SANTO DOMINGO', vista.geo(const [16.25, 69.68]), color: Colors.white38, tam: tam - 1);
    // Escala de 50 NM.
    final e = vista.geo(const [16.2, 71.52]), largo = Offset(vista.esc * 50 / 60, 0);
    _raya(c, _camino([e + const Offset(0, -4), e, e + largo, e + largo + const Offset(0, -4)]), Colors.white54, 1.2);
    _texto(c, '50 NM', e + largo / 2 + const Offset(0, -9), color: Colors.white54, tam: tam - 1);

    // Las SID de la pista, en un solo trazo.
    final g = mapaSid(vista.pista);
    final todas = Path();
    for (final s in g.lista) {
      todas.addPolygon([for (final p in g.vuelo(s)) vista.aPantalla(p)], false);
    }
    _raya(c, todas, _tenue, 1.5);

    for (final x in tramos) {
      final p = _camino(x.camino.map(vista.aPantalla));
      x.punteado ? _rayitas(c, p, x.color, 2) : _raya(c, p, x.color, 2.5);
    }

    final l = [for (final p in vuelo) vista.aPantalla(p)];
    for (final m in _camino(l).computeMetrics()) {
      _raya(c, m.extractPath(0, m.length * t), colorVuelo, 3);
    }

    // Los puntos y sus nombres van encima de las rutas.
    final estudio = {...puntosDestino, 'PALAS'};
    for (final n in puntosFir.keys) {
      final o = vista.fir(n), col = puntos[n];
      if (!estudio.contains(n)) {
        // Los demás del límite: solo para ubicarse.
        c.drawCircle(o, 2, Paint()..color = Colors.white38);
        if (nombres && !vista.chica) _letrero(c, n, o, Colors.white38, 10, _ladoFir(n), 6);
        continue;
      }
      final r = col == null ? 5.5 : 7.5;
      c.drawPath(
        _camino([o + Offset(0, -r), o + Offset(r * 0.9, r * 0.7), o + Offset(-r * 0.9, r * 0.7)], cerrar: true),
        Paint()..color = col ?? _punto,
      );
      if (n == foco) {
        c.drawCircle(o, 13, Paint()
          ..color = col ?? _acento
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5);
      }
      if (nombres || col != null) _letrero(c, n, o, col ?? _punto, tam, _ladoFir(n), n == foco ? 16 : 10);
    }

    for (final s in g.lista) {
      final o = vista.finDe(s), col = salidas[s.nombre];
      c.drawCircle(o, col == null ? 3.5 : 5, Paint()..color = col ?? Colors.white);
      if (nombres || col != null) _letrero(c, s.fin, o, col ?? Colors.white, tam - 1, _ladoSid(s.fin), 7);
    }

    if (l.length < 2) {
      final umbral = vista.aPantalla(g.umbral), fin = vista.aPantalla(g.finPista);
      _avion(c, umbral, atan2(fin.dy - umbral.dy, fin.dx - umbral.dx), Colors.white, tam: 11);
    } else {
      final (pos, ang) = _sobre(l, t);
      _avion(c, pos, ang, Colors.white, tam: 13);
    }
  }

  /// Hacia fuera de la FIR, para no tapar las rutas.
  Offset _ladoFir(String n) => switch (n) {
        'JUELE' => const Offset(0.35, -1), // MALVN queda al lado
        'MALVN' || 'SEKAR' => const Offset(0, -1),
        'LERED' || 'POKEG' || 'ASIVO' || 'BETIR' || 'CHUMA' => const Offset(1, -0.6),
        'KATOK' || 'ANTEX' || 'MELLA' || 'SATOE' || 'NEGON' => const Offset(1, 0),
        'POKAK' || 'TEKOL' || 'KARUM' || 'BEROX' || 'VESKA' || 'KISAS' => const Offset(0, 1),
        'DCR' => const Offset(1, 0),
        _ => const Offset(-1, 0),
      };

  /// Donde no pasan las rutas que salen de cada uno.
  Offset _ladoSid(String n) => switch (n) {
        'IPSIX' || 'NUBIX' => const Offset(0, -1),
        'OVUNA' || 'TIBEK' => const Offset(-1, 0.9),
        'BRURY' => const Offset(-0.2, 1),
        'SERTI' => const Offset(-1, -0.5),
        _ => const Offset(-1, 0),
      };

  void _letrero(Canvas c, String t, Offset o, Color col, double tam, Offset lado, double lejos) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(color: col, fontSize: tam, fontWeight: FontWeight.w700, shadows: const [Shadow(color: Colors.black87, blurRadius: 3)])),
      textDirection: TextDirection.ltr,
    )..layout();
    final p = o + lado * lejos + Offset((lado.dx - 1) * tp.width / 2, (lado.dy - 1) * tp.height / 2);
    // Sin salirse del mapa.
    tp.paint(c, Offset(p.dx.clamp(2, max(2, vista.size.width - tp.width - 2)), p.dy.clamp(2, max(2, vista.size.height - tp.height - 2))));
  }

  @override
  bool shouldRepaint(_PintorFir o) => true;
}
