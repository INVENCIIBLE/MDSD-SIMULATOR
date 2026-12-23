// Ejercicio «Arme la salida» (ver lib/juego/torre/armar_sid.dart): mapa con la
// pista 36 a la izquierda y el plan de vuelo a la derecha. Se marcan los puntos
// en orden y, al comprobar, el avión vuela lo marcado.
//
// El mapa va con el norte arriba, como la carta que se está aprendiendo.

part of 'ejercicios_salidas_screen.dart';

class ArmarSidScreen extends StatefulWidget {
  /// Semilla para las pruebas (null = al azar).
  final int? semilla;
  const ArmarSidScreen({super.key, this.semilla});

  @override
  State<ArmarSidScreen> createState() => _ArmarSidScreenState();
}

class _ArmarSidScreenState extends State<ArmarSidScreen> with SingleTickerProviderStateMixin {
  late final Random azar = Random(widget.semilla);
  late PlanSid plan;
  final List<PlanSid> porSalir = []; // las que faltan antes de repetir
  final Set<String> _viendo = {}, _deMemoria = {};
  final List<String> marcada = [];
  RevisionRuta? revision;
  List<P> vuelo = const [];

  /// De memoria: el mapa no da nombres ni pistas hasta comprobar, y los puntos
  /// se eligen por su nombre en la lista.
  bool memoria = false;
  bool verCarta = false;
  late final AnimationController anim = AnimationController(vsync: this)
    ..addStatusListener((e) {
      if (e == AnimationStatus.completed && revision != null) _terminar();
    });

  @override
  void initState() {
    super.initState();
    plan = _alAzar();
  }

  @override
  void dispose() {
    anim.dispose();
    super.dispose();
  }

  Sid get sid => plan.salida;

  /// Salidas logradas en el modo actual (se cuentan aparte).
  Set<String> get logradas => memoria ? _deMemoria : _viendo;
  bool get volando => revision != null && !anim.isCompleted;
  bool get listo => revision != null && anim.isCompleted;

  PlanSid _alAzar([PlanSid? menos]) {
    if (porSalir.isEmpty) porSalir.addAll([...planesSid]..shuffle(azar));
    if (porSalir.last == menos) porSalir.insert(0, porSalir.removeLast());
    return porSalir.removeLast();
  }

  void _limpiar() {
    anim.reset();
    marcada.clear();
    revision = null;
    vuelo = const [];
    verCarta = false;
  }

  void _poner(PlanSid p) => setState(() {
        _limpiar();
        porSalir.remove(p);
        plan = p;
      });

  /// Marca un punto; tocar otra vez el último lo quita.
  void _marcar(String n) {
    if (revision != null) return;
    setState(() {
      if (marcada.isNotEmpty && marcada.last == n) {
        marcada.removeLast();
      } else if (!marcada.contains(n)) {
        marcada.add(n);
      }
    });
  }

  void _comprobar() {
    final r = revisarRuta(sid, marcada);
    final v = vueloMarcado(sid, marcada, r);
    var largo = 0.0;
    for (var i = 1; i < v.length; i++) {
      largo += v[i].dist(v[i - 1]);
    }
    setState(() {
      revision = r;
      vuelo = v;
    });
    if (MediaQuery.of(context).disableAnimations) {
      anim.value = 1;
    } else {
      anim.duration = Duration(milliseconds: (largo / 1000 * 45).clamp(2000, 6000).round());
      anim.forward(from: 0);
    }
  }

  void _terminar() => setState(() {
        if (revision!.correcta) logradas.add(plan.sid);
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _fondo,
      appBar: AppBar(
        backgroundColor: _tarjeta,
        foregroundColor: Colors.white,
        title: const Text('Arme la salida · pista 36'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text('${logradas.length} / ${planesSid.length}', key: const Key('armarProgreso'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          if (c.maxWidth > 760) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: _mapa()),
                const SizedBox(width: 20),
                SizedBox(width: 360, child: SingleChildScrollView(child: _panel())),
              ]),
            );
          }
          return ListView(padding: const EdgeInsets.all(14), children: [
            SizedBox(height: 440, child: _mapa()),
            const SizedBox(height: 14),
            _panel(),
          ]);
        }),
      ),
    );
  }

  Widget _mapa() => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: LayoutBuilder(builder: (context, c) {
          final vista = _VistaSid36(c.biggest);
          return GestureDetector(
            key: const Key('armarMapa'),
            onTapUp: memoria
                ? null
                : (d) {
                    final n = vista.cercano(d.localPosition);
                    if (n != null) _marcar(n);
                  },
            child: AnimatedBuilder(
              animation: anim,
              builder: (_, _) => CustomPaint(
                size: Size.infinite,
                painter: _PintorArmar(
                  vista: vista,
                  sid: sid,
                  marcada: [...marcada],
                  revision: revision,
                  vuelo: vuelo,
                  t: anim.value,
                  nombres: !memoria || listo,
                  pistas: !memoria || revision != null,
                  verCarta: verCarta,
                ),
              ),
            ),
          );
        }),
      );

  Widget _titulo(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t, style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w700)),
      );

  Widget _dato(String nombre, String valor) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 92, child: Text(nombre, style: const TextStyle(color: Colors.white54, fontSize: 13))),
          Expanded(child: Text(valor, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600))),
        ]),
      );

  Widget _panel() {
    final r = revision;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: _tarjeta, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _titulo('Plan de vuelo'),
          Text(sid.escrito, key: const Key('armarSid'), style: const TextStyle(color: _acento, fontSize: 30, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          _dato('Indicativo', plan.indicativo),
          _dato('Tipo', plan.tipo),
          _dato('Salida', 'MDSD, pista 36'),
          _dato('Destino', plan.destino),
          _dato('Ruta', plan.ruta),
        ]),
      ),
      const SizedBox(height: 8),
      // Cambiar de modo empieza de nuevo: así no se arma viendo y se comprueba de memoria.
      SwitchListTile(
        key: const Key('armarMemoria'),
        contentPadding: EdgeInsets.zero,
        title: const Text('De memoria', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
        subtitle: const Text('Oculta los nombres del mapa. Al cambiarlo, la ruta empieza de nuevo.', style: TextStyle(color: Colors.white54, fontSize: 12)),
        value: memoria,
        onChanged: volando
            ? null
            : (v) => setState(() {
                  _limpiar();
                  memoria = v;
                }),
      ),
      const SizedBox(height: 8),
      _titulo('Su ruta'),
      _ruta(),
      const SizedBox(height: 16),
      if (r == null) ..._armado() else if (volando) const Text('Volando su ruta…', style: TextStyle(color: Colors.white70)) else ..._resultado(r),
      const SizedBox(height: 20),
      _titulo('Elegir otra salida'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final p in planesSid)
          ChoiceChip(
            key: Key('armarElegir_${p.sid}'),
            label: Text('${p.salida.escrito}${logradas.contains(p.sid) ? ' ✓' : ''}'),
            selected: p == plan,
            showCheckmark: false,
            onSelected: volando ? null : (_) => _poner(p),
          ),
      ]),
    ]);
  }

  Widget _ruta() {
    final r = listo ? revision : null;
    return Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
      const Text('Pista 36', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      for (final (i, n) in marcada.indexed) ...[
        const Icon(Icons.chevron_right, size: 18, color: Colors.white38),
        Text(
          n,
          key: Key('armarRuta_$i'),
          style: TextStyle(
            color: r == null ? _acento : (i < r.bien ? _bien : (i == r.bien ? _mal : Colors.white38)),
            fontWeight: FontWeight.w700,
            decoration: r != null && i == r.bien ? TextDecoration.lineThrough : null,
            decorationColor: _mal,
          ),
        ),
      ],
    ]);
  }

  List<Widget> _armado() => [
        Text(memoria ? 'Elija los nombres de los puntos en orden, hasta el final de la salida.' : 'Marque los puntos en orden, en el mapa o aquí, hasta el final de la salida.', style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.3)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final n in puntosSid36)
            FilterChip(
              key: Key('armarPunto_$n'),
              label: Text(n),
              selected: marcada.contains(n),
              showCheckmark: false,
              onSelected: marcada.contains(n) && marcada.last != n ? null : (_) => _marcar(n),
            ),
        ]),
        const SizedBox(height: 8),
        FilledButton.icon(
          key: const Key('armarComprobar'),
          onPressed: marcada.isEmpty ? null : _comprobar,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          icon: const Icon(Icons.flight_takeoff),
          label: const Text('Comprobar', style: TextStyle(fontSize: 16)),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: OutlinedButton(key: const Key('armarDeshacer'), onPressed: marcada.isEmpty ? null : () => setState(marcada.removeLast), child: const Text('Deshacer'))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton(key: const Key('armarBorrar'), onPressed: marcada.isEmpty ? null : () => setState(marcada.clear), child: const Text('Borrar todo'))),
        ]),
      ];

  List<Widget> _resultado(RevisionRuta r) {
    final col = r.correcta ? _bien : _mal;
    return [
      Container(
        key: const Key('armarResultado'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: col.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10), border: Border.all(color: col)),
        child: Text('${r.correcta ? '✓ Correcto' : '✗ Incorrecto'}. ${r.mensaje}', style: TextStyle(color: col, fontSize: 14, height: 1.35)),
      ),
      if (r.correcta || verCarta) ...[
        const SizedBox(height: 12),
        _titulo('${sid.escrito} en la carta'),
        for (final p in sid.puntos) _dato(p.nombre, datosTramo(p)),
      ],
      const SizedBox(height: 12),
      FilledButton.icon(
        key: const Key('armarOtra'),
        onPressed: () => _poner(_alAzar(plan)),
        icon: const Icon(Icons.shuffle),
        label: const Text('Otra al azar'),
      ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: OutlinedButton.icon(key: const Key('armarRepetir'), onPressed: () => setState(_limpiar), icon: const Icon(Icons.replay, size: 18), label: const Text('Repetir'))),
        if (!r.correcta && !verCarta) ...[
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton(key: const Key('armarVerCarta'), onPressed: () => setState(() => verCarta = true), child: const Text('Ver la correcta'))),
        ],
      ]),
    ];
  }
}

/// Encaje del mapa de la carta en la pantalla, con el norte arriba.
class _VistaSid36 {
  final Size size;
  late final double _esc, _x, _y;

  _VistaSid36(this.size) {
    final ps = [for (final n in puntosSid36) mapaSid36.puntos[n]!];
    final x0 = ps.map((p) => p.x).reduce(min), x1 = ps.map((p) => p.x).reduce(max);
    final y0 = ps.map((p) => p.y).reduce(min), y1 = ps.map((p) => p.y).reduce(max);
    // Márgenes para los nombres: a la derecha van más anchos.
    const izq = 34.0, der = 60.0, arr = 44.0, aba = 30.0;
    _esc = max(1e-6, min((size.width - izq - der) / (x1 - x0), (size.height - arr - aba) / (y1 - y0)));
    _x = izq + (size.width - izq - der - (x1 - x0) * _esc) / 2 - x0 * _esc;
    _y = arr + (size.height - arr - aba - (y1 - y0) * _esc) / 2 + y1 * _esc;
  }

  Offset aPantalla(P p) => Offset(_x + p.x * _esc, _y - p.y * _esc);
  Offset punto(String n) => aPantalla(mapaSid36.puntos[n]!);
  Offset geo(List<double> c) {
    final ref = coordenadasSid['RW36']!;
    return aPantalla(P(-(c[1] - ref[1]) * 60 * 1852 * cos(ref[0] * pi / 180), (c[0] - ref[0]) * 60 * 1852));
  }

  /// Punto de la carta más cercano al toque (null si queda lejos).
  String? cercano(Offset o) {
    final n = puntosSid36.reduce((a, b) => (punto(a) - o).distance <= (punto(b) - o).distance ? a : b);
    return (punto(n) - o).distance <= 30 ? n : null;
  }
}

class _PintorArmar extends CustomPainter {
  final _VistaSid36 vista;
  final Sid sid;
  final List<String> marcada;
  final RevisionRuta? revision;
  final List<P> vuelo;
  final double t;
  final bool nombres, verCarta;

  /// Enseñar en el mapa lo que se va marcando.
  final bool pistas;
  _PintorArmar({
    required this.vista,
    required this.sid,
    required this.marcada,
    required this.revision,
    required this.vuelo,
    required this.t,
    required this.nombres,
    required this.pistas,
    required this.verCarta,
  });

  void _linea(Canvas c, List<Offset> l, Color col, double ancho) {
    final p = Path()..addPolygon(l, false);
    c.drawPath(p, Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = ancho
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round);
  }

  void _punteada(Canvas c, List<Offset> l, Color col) {
    for (var i = 1; i < l.length; i++) {
      final v = l[i] - l[i - 1];
      for (var d = 0.0; d < v.distance; d += 11) {
        _linea(c, [l[i - 1] + v * (d / v.distance), l[i - 1] + v * (min(d + 6, v.distance) / v.distance)], col, 2);
      }
    }
  }

  @override
  void paint(Canvas c, Size size) {
    c.drawRect(Offset.zero & size, Paint()..color = _pasto);
    final costa = [for (final p in costaSid) vista.geo(p)];
    final mar = Path()..moveTo(-1, size.height + 1);
    mar.lineTo(-1, costa.first.dy + costa.first.dx * 0.9); // sigue al suroeste
    for (final p in costa) {
      mar.lineTo(p.dx, p.dy);
    }
    mar
      ..lineTo(size.width + 1, costa.last.dy)
      ..lineTo(size.width + 1, size.height + 1)
      ..close();
    c.drawPath(mar, Paint()..color = const Color(0xFF17394A));
    _texto(c, 'Norte arriba · costa aproximada', Offset(size.width / 2, 14), color: Colors.white54, tam: 12);

    // Pista: al menos 22 px para que se vea.
    final umbral = vista.aPantalla(mapaSid36.umbral);
    final finReal = vista.aPantalla(mapaSid36.finPista);
    final dir = (finReal - umbral) / (finReal - umbral).distance;
    final fin = umbral + dir * max(22, (finReal - umbral).distance);
    c.drawLine(umbral, fin, Paint()
      ..color = const Color(0xFF9E9E9E)
      ..strokeWidth = 7);
    _texto(c, '36', umbral + const Offset(8, 24), tam: 12);

    if (verCarta) _punteada(c, [umbral, for (final p in sid.puntos) vista.punto(p.nombre)], _acento);

    final r = revision;
    if (r == null && pistas) {
      _punteada(c, [umbral, for (final n in marcada) vista.punto(n)], Colors.white);
    }

    // Puntos: estrella de la carta, nombre y orden en que se marcó.
    for (final n in puntosSid36) {
      final o = vista.punto(n);
      final i = pistas ? marcada.indexOf(n) : -1;
      final mal = r != null && t >= 1 && !r.correcta && r.fallo != FalloRuta.corta && i == r.bien;
      final col = mal ? _mal : (i >= 0 ? _acento : const Color(0xFF90CAF9));
      final e = Path();
      for (var k = 0; k < 8; k++) {
        final rad = k.isEven ? 8.0 : 3.0;
        final q = o + Offset(cos(k * pi / 4), sin(k * pi / 4)) * rad;
        k == 0 ? e.moveTo(q.dx, q.dy) : e.lineTo(q.dx, q.dy);
      }
      c.drawPath(e..close(), Paint()..color = col);
      if (nombres || i >= 0) _nombre(c, n, o, col);
      if (mal) {
        c.drawCircle(o, 14, Paint()
          ..color = _mal
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5);
      }
    }

    if (r == null || vuelo.length < 2) {
      _avion(c, umbral, atan2(dir.dy, dir.dx), Colors.white, tam: 15);
      return;
    }

    // Lo volado: verde hasta el último punto bueno y rojo después.
    final l = vuelo.map(vista.aPantalla).toList();
    final bueno = r.bien == 0 ? mapaSid36.finPista : mapaSid36.puntos[marcada[r.bien - 1]]!;
    var corte = l.length - 1;
    if (r.fallo == FalloRuta.punto || r.fallo == FalloRuta.sobra) {
      corte = 0;
      for (var i = 1; i < vuelo.length; i++) {
        if (vuelo[i].dist(bueno) < vuelo[corte].dist(bueno)) corte = i;
      }
    }
    final (pos, ang) = _sobre(l, t);
    var falta = [for (var i = 1; i < l.length; i++) (l[i] - l[i - 1]).distance].fold(0.0, (a, b) => a + b) * t;
    final verde = [l.first], rojo = <Offset>[];
    for (var i = 1; i < l.length && falta > 0; i++) {
      final d = (l[i] - l[i - 1]).distance;
      final q = d <= falta ? l[i] : Offset.lerp(l[i - 1], l[i], falta / d)!;
      if (i <= corte) {
        verde.add(q);
      } else {
        if (rojo.isEmpty) rojo.add(l[i - 1]);
        rojo.add(q);
      }
      falta -= d;
    }
    if (verde.length > 1) _linea(c, verde, _bien, 3.5);
    if (rojo.length > 1) _linea(c, rojo, _mal, 3.5);
    _avion(c, pos, ang, Colors.white, tam: 15);
    if (t >= 1 && r.fallo == FalloRuta.corta) {
      _texto(c, '¿y después?', pos + const Offset(0, 26), color: _mal, tam: 13);
    }
  }

  /// El nombre va a la derecha, menos donde taparía a un vecino.
  void _nombre(Canvas c, String n, Offset o, Color col) {
    final tp = TextPainter(
      text: TextSpan(text: n, style: TextStyle(color: col, fontSize: 12, fontWeight: FontWeight.w700)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, switch (n) {
      'OVUNA' || 'NUBIX' => o + Offset(-tp.width / 2, -12 - tp.height),
      'SD216' => o + Offset(-tp.width / 2, 11),
      'SD214' => o + Offset(-tp.width * 0.75, 10),
      _ => o + Offset(13, -tp.height / 2),
    });
  }

  @override
  bool shouldRepaint(_PintorArmar o) => true;
}
