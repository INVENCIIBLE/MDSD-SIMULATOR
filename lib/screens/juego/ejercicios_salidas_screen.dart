// Pantallas de los ejercicios de salidas (ver lib/juego/torre/ejercicios_salidas.dart):
// «¿Izquierda o derecha?» y «Secuencia de despegues pista 18».
//
// Los dibujos van en vista de despegue: la pista apunta hacia arriba de la
// pantalla, así un giro a la izquierda se ve a la izquierda.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../juego/torre/ejercicios_salidas.dart';
import '../../juego/torre/motor_torre.dart' show P;
import '../../juego/torre/salidas_sid.dart';

const _fondo = Color(0xFF0E1A1F);
const _tarjeta = Color(0xFF15242A);
const _acento = Color(0xFFFFB74D);
const _bien = Color(0xFFA5D6A7);
const _mal = Color(0xFFFF8A80);
const _pasto = Color(0xFF1E3B2C);

// ---------------------------------------------------------------------------
// Ejercicio 1: ¿izquierda o derecha?
// ---------------------------------------------------------------------------

class GirosSidScreen extends StatefulWidget {
  /// Semilla para las pruebas (null = al azar).
  final int? semilla;
  const GirosSidScreen({super.key, this.semilla});

  @override
  State<GirosSidScreen> createState() => _GirosSidScreenState();
}

class _GirosSidScreenState extends State<GirosSidScreen> with SingleTickerProviderStateMixin {
  late List<Sid> ronda;
  int actual = 0;
  final Map<int, GiroSid> respuestas = {};
  late final AnimationController anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  final FocusNode _foco = FocusNode();

  @override
  void initState() {
    super.initState();
    _nueva();
  }

  void _nueva() {
    ronda = rondaGiros(widget.semilla == null ? null : Random(widget.semilla));
    actual = 0;
    respuestas.clear();
    anim.value = 0;
  }

  @override
  void dispose() {
    anim.dispose();
    _foco.dispose();
    super.dispose();
  }

  bool get terminado => actual >= ronda.length;
  Sid get sid => ronda[actual];
  GiroSid? get respuesta => respuestas[actual];

  void _responder(GiroSid g) {
    if (terminado || respuesta != null) return;
    setState(() => respuestas[actual] = g);
    anim.forward(from: 0);
  }

  void _siguiente() {
    if (respuesta == null) return;
    setState(() {
      actual++;
      anim.value = 0;
    });
  }

  int get aciertos => [for (final e in respuestas.entries) if (ronda[e.key].giro == e.value) 1].length;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _fondo,
      appBar: AppBar(
        backgroundColor: _tarjeta,
        foregroundColor: Colors.white,
        title: const Text('¿Izquierda o derecha?'),
        actions: [
          if (!terminado)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text('${actual + 1} / ${ronda.length}', key: const Key('girosProgreso'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
              ),
            ),
        ],
      ),
      body: KeyboardListener(
        focusNode: _foco,
        autofocus: true,
        onKeyEvent: (e) {
          if (e is! KeyDownEvent) return;
          if (e.logicalKey == LogicalKeyboardKey.arrowLeft) _responder(GiroSid.izquierda);
          if (e.logicalKey == LogicalKeyboardKey.arrowRight) _responder(GiroSid.derecha);
          if (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.space) _siguiente();
        },
        child: SafeArea(child: terminado ? _resumen() : _pregunta()),
      ),
    );
  }

  Widget _pregunta() {
    final r = respuesta;
    final bien = r != null && r == sid.giro;
    final dibujo = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AnimatedBuilder(
        animation: anim,
        builder: (_, _) => CustomPaint(
          key: const Key('dibujoGiro'),
          painter: _PintorSid(sid, r == null ? null : anim.value, bien: bien),
          size: Size.infinite,
        ),
      ),
    );
    final panel = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text('Pista ${sid.pista}', style: const TextStyle(color: Colors.white60, fontSize: 16)),
      const SizedBox(height: 4),
      Text(sid.escrito, key: const Key('girosSid'), style: const TextStyle(color: _acento, fontSize: 34, fontWeight: FontWeight.w900)),
      const SizedBox(height: 6),
      const Text('Al dejar el tramo recto, ¿esta salida vira a la izquierda o a la derecha?', style: TextStyle(color: Colors.white70, fontSize: 15, height: 1.3)),
      const SizedBox(height: 18),
      Row(children: [
        Expanded(child: _boton('Izquierda', Icons.turn_left, GiroSid.izquierda, const Key('girosIzquierda'))),
        const SizedBox(width: 12),
        Expanded(child: _boton('Derecha', Icons.turn_right, GiroSid.derecha, const Key('girosDerecha'))),
      ]),
      const SizedBox(height: 18),
      if (r != null) ...[
        Container(
          key: const Key('girosResultado'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: (bien ? _bien : _mal).withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: bien ? _bien : _mal),
          ),
          child: Text(
            '${bien ? '✓ Correcto' : '✗ Incorrecto'}. La ${sid.escrito} sigue recto hasta ${sid.puntos.first.nombre} y vira a la '
            '${sid.giro == GiroSid.izquierda ? 'izquierda' : 'derecha'}. Recorrido: ${sid.recorrido}.',
            style: TextStyle(color: bien ? _bien : _mal, fontSize: 14, height: 1.3),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('girosSiguiente'),
          onPressed: _siguiente,
          icon: const Icon(Icons.arrow_forward),
          label: Text(actual + 1 == ronda.length ? 'Ver resultado' : 'Siguiente'),
        ),
      ] else
        const Text('Teclado: flecha izquierda o derecha.', style: TextStyle(color: Colors.white38, fontSize: 12)),
    ]);
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth > 760) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(flex: 3, child: dibujo),
            const SizedBox(width: 20),
            SizedBox(width: 340, child: SingleChildScrollView(child: panel)),
          ]),
        );
      }
      return ListView(padding: const EdgeInsets.all(14), children: [
        SizedBox(height: 300, child: dibujo),
        const SizedBox(height: 14),
        panel,
      ]);
    });
  }

  Widget _boton(String texto, IconData icono, GiroSid g, Key key) {
    final r = respuesta;
    Color? fondo;
    if (r != null) {
      if (g == sid.giro) {
        fondo = const Color(0xFF2E7D32);
      } else if (g == r) {
        fondo = const Color(0xFFC62828);
      }
    }
    return FilledButton.icon(
      key: key,
      onPressed: r == null ? () => _responder(g) : null,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 18),
        backgroundColor: fondo ?? const Color(0xFF37474F),
        disabledBackgroundColor: fondo ?? const Color(0xFF263238),
        disabledForegroundColor: Colors.white70,
      ),
      icon: Icon(icono),
      label: Text(texto, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
    );
  }

  Widget _resumen() {
    final pct = porcentaje(aciertos, ronda.length);
    final fallos = [for (final e in respuestas.entries) if (ronda[e.key].giro != e.value) ronda[e.key]];
    return ListView(padding: const EdgeInsets.all(20), children: [
      Center(
        child: Text('$pct %', key: const Key('girosPorcentaje'), style: TextStyle(color: pct >= 80 ? _bien : _mal, fontSize: 64, fontWeight: FontWeight.w900)),
      ),
      Center(child: Text('$aciertos de ${ronda.length} salidas bien', style: const TextStyle(color: Colors.white70, fontSize: 16))),
      const SizedBox(height: 20),
      if (fallos.isNotEmpty) ...[
        const Text('Para repasar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 8),
        for (final s in fallos)
          ListTile(
            dense: true,
            leading: Icon(s.giro == GiroSid.izquierda ? Icons.turn_left : Icons.turn_right, color: _acento),
            title: Text('Pista ${s.pista} · ${s.escrito}', style: const TextStyle(color: Colors.white)),
            subtitle: Text('Vira a la ${s.giro == GiroSid.izquierda ? 'izquierda' : 'derecha'} en ${s.puntos.first.nombre}', style: const TextStyle(color: Colors.white60)),
          ),
        const SizedBox(height: 12),
      ],
      Center(
        child: FilledButton.icon(
          key: const Key('girosOtraVez'),
          onPressed: () => setState(_nueva),
          icon: const Icon(Icons.replay),
          label: const Text('Otra vez'),
        ),
      ),
    ]);
  }
}

/// Recorta una polilínea a [largo] metros.
List<P> _recortar(List<P> l, double largo) {
  final out = [l.first];
  var resto = largo;
  for (var i = 1; i < l.length; i++) {
    final d = l[i].dist(l[i - 1]);
    if (d >= resto) {
      out.add(l[i - 1] + (l[i] - l[i - 1]) * (resto / d));
      return out;
    }
    out.add(l[i]);
    resto -= d;
  }
  return out;
}

/// Punto a la fracción [t] del largo de la polilínea, y su dirección.
(Offset, double) _sobre(List<Offset> l, double t) {
  var total = 0.0;
  for (var i = 1; i < l.length; i++) {
    total += (l[i] - l[i - 1]).distance;
  }
  var falta = total * t.clamp(0.0, 1.0);
  for (var i = 1; i < l.length; i++) {
    final d = (l[i] - l[i - 1]).distance;
    if (falta <= d || i == l.length - 1) {
      final v = l[i] - l[i - 1];
      final k = d == 0 ? 0.0 : (falta / d).clamp(0.0, 1.0);
      return (l[i - 1] + v * k, atan2(v.dy, v.dx));
    }
    falta -= d;
  }
  return (l.last, -pi / 2);
}

void _avion(Canvas c, Offset o, double ang, Color col, {double tam = 14}) {
  c.save();
  c.translate(o.dx, o.dy);
  c.rotate(ang + pi / 2);
  final s = tam / 14;
  final cuerpo = Path()
    ..moveTo(0, -12 * s)
    ..lineTo(2 * s, -4 * s)
    ..lineTo(12 * s, 2 * s)
    ..lineTo(12 * s, 4 * s)
    ..lineTo(2 * s, 1 * s)
    ..lineTo(1.5 * s, 8 * s)
    ..lineTo(5 * s, 11 * s)
    ..lineTo(5 * s, 12.5 * s)
    ..lineTo(0, 11 * s)
    ..lineTo(-5 * s, 12.5 * s)
    ..lineTo(-5 * s, 11 * s)
    ..lineTo(-1.5 * s, 8 * s)
    ..lineTo(-2 * s, 1 * s)
    ..lineTo(-12 * s, 4 * s)
    ..lineTo(-12 * s, 2 * s)
    ..lineTo(-2 * s, -4 * s)
    ..close();
  c.drawPath(cuerpo, Paint()..color = col);
  c.drawPath(cuerpo, Paint()
    ..color = Colors.black54
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.8);
  c.restore();
}

void _texto(Canvas c, String t, Offset centro, {Color color = Colors.white, double tam = 12, FontWeight peso = FontWeight.w700}) {
  final tp = TextPainter(
    text: TextSpan(text: t, style: TextStyle(color: color, fontSize: tam, fontWeight: peso)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(c, centro - Offset(tp.width / 2, tp.height / 2));
}

/// Dibuja una SID en vista de despegue. [t] null = todavía no se respondió:
/// solo la pista y el avión en el umbral.
class _PintorSid extends CustomPainter {
  final Sid sid;
  final double? t;
  final bool bien;
  _PintorSid(this.sid, this.t, {required this.bien});

  @override
  void paint(Canvas c, Size size) {
    c.drawRect(Offset.zero & size, Paint()..color = _pasto);
    final traza = trazaSid(sid);
    final pista = traza[1];
    // Gira todo para que la pista apunte hacia arriba.
    final rot = pi / 2 - atan2(pista.y, pista.x);
    P girar(P p) => P(p.x * cos(rot) - p.y * sin(rot), p.x * sin(rot) + p.y * cos(rot));
    final vista = _recortar(traza, 18 * 1852).map(girar).toList();
    // Encaje: el cuadro de la parte visible, con margen.
    var x0 = 0.0, x1 = 0.0, y0 = 0.0, y1 = 0.0;
    for (final p in vista) {
      x0 = min(x0, p.x);
      x1 = max(x1, p.x);
      y0 = min(y0, p.y);
      y1 = max(y1, p.y);
    }
    // Siempre centrado en la pista para no adelantar hacia dónde vira.
    final ancho = max(x1.abs(), x0.abs()) * 2 + 4000;
    final alto = (y1 - y0) + 6000;
    final esc = min(size.width / ancho, size.height / alto);
    Offset aPantalla(P p) => Offset(size.width / 2 + p.x * esc, size.height - 30 - (p.y - y0 + 1500) * esc);

    final umbral = aPantalla(vista[0]), fin = aPantalla(vista[1]);
    // Pista (ancho exagerado para que se vea).
    final anchoPista = max(10.0, 60 * esc);
    c.drawLine(umbral, fin, Paint()
      ..color = const Color(0xFF424242)
      ..strokeWidth = anchoPista);
    for (var k = 0.05; k < 0.95; k += 0.1) {
      c.drawLine(Offset.lerp(umbral, fin, k)!, Offset.lerp(umbral, fin, k + 0.04)!, Paint()
        ..color = Colors.white70
        ..strokeWidth = 1.5);
    }
    _texto(c, sid.pista, umbral + const Offset(0, 14), tam: 14);
    _texto(c, 'Pista ${sid.pista} · ${rumboPista(sid.pista)}', Offset(size.width / 2, 16), color: Colors.white54, tam: 12);

    if (t == null) {
      _avion(c, umbral + const Offset(0, -8), -pi / 2, Colors.white, tam: 16);
      _texto(c, '?', Offset(size.width / 2, size.height * 0.35), color: _acento, tam: 64, peso: FontWeight.w900);
      return;
    }
    final pantalla = vista.map(aPantalla).toList();
    final col = bien ? _bien : _mal;
    // Trazo hasta donde va el avión.
    final (pos, ang) = _sobre(pantalla, t!);
    final hecho = Path()..moveTo(pantalla[0].dx, pantalla[0].dy);
    var total = 0.0;
    for (var i = 1; i < pantalla.length; i++) {
      total += (pantalla[i] - pantalla[i - 1]).distance;
    }
    var falta = total * t!;
    for (var i = 1; i < pantalla.length && falta > 0; i++) {
      final d = (pantalla[i] - pantalla[i - 1]).distance;
      final k = min(1.0, falta / d);
      final p = Offset.lerp(pantalla[i - 1], pantalla[i], k)!;
      hecho.lineTo(p.dx, p.dy);
      falta -= d;
    }
    c.drawPath(hecho, Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round);
    // Puntos de la carta ya pasados.
    for (var i = 2; i < pantalla.length && i - 2 < sid.puntos.length; i++) {
      if ((pantalla[i] - pantalla[0]).distance > (pos - pantalla[0]).distance + 1 && t! < 1) continue;
      c.drawCircle(pantalla[i], 4, Paint()..color = _acento);
      _texto(c, sid.puntos[i - 2].nombre, pantalla[i] + const Offset(0, -14), color: _acento, tam: 11);
    }
    _avion(c, pos, ang, Colors.white, tam: 16);
    if (t! >= 1) {
      final izq = sid.giro == GiroSid.izquierda;
      // Abajo, al lado de la pista, para no tapar el recorrido.
      _texto(c, izq ? '⟲ IZQUIERDA' : 'DERECHA ⟳', Offset(size.width / 2 + (izq ? -1 : 1) * size.width * 0.25, size.height - 40),
          color: col, tam: 22, peso: FontWeight.w900);
    }
  }

  @override
  bool shouldRepaint(covariant _PintorSid o) => o.t != t || o.sid != sid || o.bien != bien;
}

// ---------------------------------------------------------------------------
// Ejercicio 2: secuencia de despegues pista 18
// ---------------------------------------------------------------------------

class SecuenciaDespeguesScreen extends StatefulWidget {
  final int? semilla;
  final int aviones;
  const SecuenciaDespeguesScreen({super.key, this.semilla, this.aviones = 10});

  @override
  State<SecuenciaDespeguesScreen> createState() => _SecuenciaDespeguesScreenState();
}

class _SecuenciaDespeguesScreenState extends State<SecuenciaDespeguesScreen> with SingleTickerProviderStateMixin {
  late List<SalidaFila> fila;
  int actual = 0;
  final Map<int, RespuestaFila> respuestas = {};
  GiroSalida? giro;
  int? demora;
  late final AnimationController anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))
    ..addStatusListener((_) {
      if (mounted) setState(() {});
    });

  @override
  void initState() {
    super.initState();
    _nueva();
  }

  void _nueva() {
    fila = filaDespegues(n: widget.aviones, r: widget.semilla == null ? null : Random(widget.semilla));
    actual = 0;
    respuestas.clear();
    giro = null;
    demora = null;
    anim.value = 0;
  }

  @override
  void dispose() {
    anim.dispose();
    super.dispose();
  }

  bool get terminado => actual >= fila.length;
  SalidaFila get avion => fila[actual];
  SalidaFila? get antes => actual == 0 ? null : fila[actual - 1];
  RespuestaFila? get respuesta => respuestas[actual];

  /// El siguiente puede despegar cuando el anterior terminó su giro.
  bool get puedeSeguir => respuesta != null && anim.isCompleted;

  void _despegar() {
    if (giro == null || demora == null || respuesta != null) return;
    setState(() => respuestas[actual] = revisarFila(fila, actual, giro!, demora!));
    anim.forward(from: 0);
  }

  void _siguiente() {
    if (!puedeSeguir) return;
    setState(() {
      actual++;
      giro = null;
      demora = null;
      anim.value = 0;
    });
  }

  int get bien => respuestas.values.fold(0, (s, r) => s + (r.giroBien ? 1 : 0) + (r.demoraBien ? 1 : 0));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _fondo,
      appBar: AppBar(
        backgroundColor: _tarjeta,
        foregroundColor: Colors.white,
        title: const Text('Secuencia de despegues · pista 18'),
        actions: [
          if (!terminado)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text('${actual + 1} / ${fila.length}', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
              ),
            ),
        ],
      ),
      body: SafeArea(child: terminado ? _resumen() : _turno()),
    );
  }

  Widget _turno() {
    final r = respuesta;
    final dibujo = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AnimatedBuilder(
        animation: anim,
        builder: (_, _) => CustomPaint(
          key: const Key('dibujoFila'),
          painter: _PintorFila(fila, actual, r == null ? null : anim.value, r),
          size: Size.infinite,
        ),
      ),
    );
    final a = avion;
    final ant = antes;
    final panel = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      _fichaAvion(a, titulo: a.punto == 'C' ? 'En el punto de espera charlie' : 'En el punto de espera pista 18', clave: 'filaActual'),
      const SizedBox(height: 8),
      if (ant != null)
        _fichaAvion(ant, titulo: 'Acaba de despegar', chica: true, clave: 'filaAntes')
      else
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 6),
          child: Text('Es el primero de la fila: nadie despegó antes.', style: TextStyle(color: Colors.white54)),
        ),
      const SizedBox(height: 14),
      const Text('Giro después del despegue', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final g in GiroSalida.values)
          ChoiceChip(
            key: Key('giro_${g.name}'),
            label: Text(g.nombre),
            selected: giro == g,
            onSelected: r == null ? (_) => setState(() => giro = g) : null,
          ),
      ]),
      const SizedBox(height: 12),
      const Text('Demora por estela turbulenta', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final d in const [0, 2, 3, 4])
          ChoiceChip(
            key: Key('demora_$d'),
            label: Text(d == 0 ? 'Sin demora' : '$d min'),
            selected: demora == d,
            onSelected: r == null ? (_) => setState(() => demora = d) : null,
          ),
      ]),
      const SizedBox(height: 14),
      if (r == null)
        FilledButton.icon(
          key: const Key('filaDespegar'),
          onPressed: giro != null && demora != null ? _despegar : null,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          icon: const Icon(Icons.flight_takeoff),
          label: const Text('Autorizar despegue', style: TextStyle(fontSize: 16)),
        )
      else ...[
        _linea(r.giroBien, 'Giro: ${r.giro.nombre}', r.giroBien ? porqueGiro(a, ant) : 'Era ${giroCorrecto(a, ant).nombre}. ${porqueGiro(a, ant)}', 'filaGiroResultado'),
        const SizedBox(height: 6),
        _linea(
            r.demoraBien,
            'Demora: ${r.demora == 0 ? 'sin demora' : '${r.demora} min'}',
            r.demoraBien ? porqueDemora(a, ant) : 'Era ${demoraCorrecta(a, ant) == 0 ? 'sin demora' : '${demoraCorrecta(a, ant)} min'}. ${porqueDemora(a, ant)}',
            'filaDemoraResultado'),
        const SizedBox(height: 10),
        FilledButton.icon(
          key: const Key('filaSiguiente'),
          onPressed: puedeSeguir ? _siguiente : null,
          icon: const Icon(Icons.arrow_forward),
          label: Text(!puedeSeguir
              ? (a.vfr ? 'Esperando que haga el giro…' : 'Despegando…')
              : (actual + 1 == fila.length ? 'Ver resultado' : 'Siguiente avión')),
        ),
      ],
      const SizedBox(height: 14),
      _filaRestante(),
    ]);
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth > 820) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: dibujo),
            const SizedBox(width: 20),
            SizedBox(width: 380, child: SingleChildScrollView(child: panel)),
          ]),
        );
      }
      return ListView(padding: const EdgeInsets.all(14), children: [
        SizedBox(height: 320, child: dibujo),
        const SizedBox(height: 14),
        panel,
      ]);
    });
  }

  Widget _fichaAvion(SalidaFila a, {required String titulo, bool chica = false, required String clave}) {
    final estela = switch (a.estela) {
      Estela.pesada => const Color(0xFFE57373),
      Estela.mediana => const Color(0xFFFFD54F),
      Estela.ligera => const Color(0xFF81C784),
    };
    return Container(
      key: Key(clave),
      padding: EdgeInsets.all(chica ? 10 : 14),
      decoration: BoxDecoration(color: _tarjeta, borderRadius: BorderRadius.circular(10), border: Border.all(color: chica ? Colors.white12 : _acento.withValues(alpha: 0.6))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titulo, style: TextStyle(color: Colors.white54, fontSize: chica ? 11 : 12)),
        const SizedBox(height: 4),
        Row(children: [
          Text(a.indicativo, style: TextStyle(color: Colors.white, fontSize: chica ? 16 : 22, fontWeight: FontWeight.w900)),
          const SizedBox(width: 10),
          Text('${a.tipo.codigo}/${a.estela.letra}', style: TextStyle(color: estela, fontSize: chica ? 14 : 17, fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 4),
        Wrap(spacing: 6, runSpacing: 4, children: [
          _etiqueta(a.estela.nombre, estela),
          _etiqueta(a.rapido ? 'Rápido' : 'Lento', a.rapido ? const Color(0xFF64B5F6) : Colors.white60),
          _etiqueta(a.salida, _acento),
          if (a.punto == 'C') _etiqueta('Charlie', const Color(0xFFCE93D8)),
        ]),
      ]),
    );
  }

  Widget _etiqueta(String t, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: c.withValues(alpha: 0.7))),
        child: Text(t, style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w700)),
      );

  Widget _linea(bool ok, String titulo, String detalle, String clave) => Container(
        key: Key(clave),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: (ok ? _bien : _mal).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8), border: Border.all(color: ok ? _bien : _mal)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${ok ? '✓' : '✗'} $titulo', style: TextStyle(color: ok ? _bien : _mal, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(detalle, style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.3)),
        ]),
      );

  Widget _filaRestante() {
    final resto = fila.skip(actual + 1).toList();
    if (resto.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Detrás (${resto.length})', style: const TextStyle(color: Colors.white54, fontSize: 12)),
      const SizedBox(height: 4),
      for (final s in resto)
        Text('${s.indicativo}  ${s.tipo.codigo}/${s.estela.letra}  ${s.punto == 'C' ? '(charlie)' : ''}',
            style: const TextStyle(color: Colors.white38, fontSize: 12, fontFamily: 'monospace')),
    ]);
  }

  Widget _resumen() {
    final total = fila.length * 2;
    final pct = porcentaje(bien, total);
    return ListView(padding: const EdgeInsets.all(20), children: [
      Center(child: Text('$pct %', key: const Key('filaPorcentaje'), style: TextStyle(color: pct >= 80 ? _bien : _mal, fontSize: 64, fontWeight: FontWeight.w900))),
      Center(child: Text('$bien de $total decisiones bien (giro y demora de cada avión)', style: const TextStyle(color: Colors.white70, fontSize: 16))),
      const SizedBox(height: 18),
      for (var i = 0; i < fila.length; i++)
        if (respuestas[i] != null)
          ListTile(
            dense: true,
            leading: Icon(respuestas[i]!.giroBien && respuestas[i]!.demoraBien ? Icons.check_circle : Icons.cancel,
                color: respuestas[i]!.giroBien && respuestas[i]!.demoraBien ? _bien : _mal),
            title: Text('${fila[i].indicativo} · ${fila[i].tipo.codigo}/${fila[i].estela.letra} · ${fila[i].salida}', style: const TextStyle(color: Colors.white)),
            subtitle: Text(
              'Giro ${respuestas[i]!.giro.nombre.toLowerCase()}${respuestas[i]!.giroBien ? '' : ' (era ${giroCorrecto(fila[i], i == 0 ? null : fila[i - 1]).nombre.toLowerCase()})'} · '
              'demora ${respuestas[i]!.demora}${respuestas[i]!.demoraBien ? '' : ' (era ${demoraCorrecta(fila[i], i == 0 ? null : fila[i - 1])})'} min',
              style: const TextStyle(color: Colors.white60),
            ),
          ),
      const SizedBox(height: 12),
      Center(
        child: FilledButton.icon(
          key: const Key('filaOtraVez'),
          onPressed: () => setState(_nueva),
          icon: const Icon(Icons.replay),
          label: const Text('Otra fila'),
        ),
      ),
    ]);
  }
}

/// Pista 18 en vista de despegue (el umbral 18 abajo, el avión sube) con el
/// punto de espera de la cabecera y charlie a la derecha (el lado de la
/// plataforma, al oeste).
class _PintorFila extends CustomPainter {
  final List<SalidaFila> fila;
  final int actual;
  final double? t;
  final RespuestaFila? r;
  _PintorFila(this.fila, this.actual, this.t, this.r);

  @override
  void paint(Canvas c, Size size) {
    c.drawRect(Offset.zero & size, Paint()..color = _pasto);
    final cx = size.width / 2;
    final abajo = size.height * 0.88, arriba = size.height * 0.36;
    final anchoPista = max(18.0, size.width * 0.06);
    c.drawLine(Offset(cx, abajo), Offset(cx, arriba), Paint()
      ..color = const Color(0xFF424242)
      ..strokeWidth = anchoPista);
    for (var y = abajo - 20; y > arriba + 20; y -= 26) {
      c.drawLine(Offset(cx, y), Offset(cx, y - 12), Paint()
        ..color = Colors.white70
        ..strokeWidth = 1.5);
    }
    _texto(c, '18', Offset(cx, abajo - 14), tam: 14);
    _texto(c, '36', Offset(cx, arriba + 14), tam: 12, color: Colors.white54);
    _texto(c, 'Pista 18 · 171° · vista de despegue', Offset(cx, 14), color: Colors.white54, tam: 12);
    // Calles: alfa en la cabecera y charlie a media pista, del lado derecho.
    final calle = Paint()
      ..color = const Color(0xFF37474F)
      ..strokeWidth = 10;
    final yC = abajo - (abajo - arriba) * 0.42;
    final holdA = Offset(cx + anchoPista / 2 + 34, abajo), holdC = Offset(cx + anchoPista / 2 + 34, yC);
    c.drawLine(Offset(cx, abajo), holdA + const Offset(60, 0), calle);
    c.drawLine(Offset(cx, yC), holdC + const Offset(60, 0), calle);
    final barra = Paint()
      ..color = const Color(0xFFFFEB3B)
      ..strokeWidth = 2;
    for (final h in [holdA, holdC]) {
      c.drawLine(h + const Offset(-6, -8), h + const Offset(-6, 8), barra);
    }
    _texto(c, 'A', holdA + const Offset(0, 18), color: const Color(0xFFFFEB3B), tam: 12);
    _texto(c, 'C', holdC + const Offset(0, 18), color: const Color(0xFFFFEB3B), tam: 12);

    // Los que esperan detrás (sin el actual): en fila sobre cada calle.
    var enA = 0, enC = 0;
    for (var i = actual + 1; i < fila.length; i++) {
      final s = fila[i];
      final base = s.punto == 'C' ? holdC : holdA;
      final n = s.punto == 'C' ? enC++ : enA++;
      if (n > 3) continue;
      final o = base + Offset(36.0 + 30 * n, 0);
      _avion(c, o, pi, Colors.white38, tam: 10);
    }

    final a = fila[actual];
    final hold = a.punto == 'C' ? holdC : holdA;
    if (t == null) {
      _avion(c, hold + const Offset(16, 0), pi, Colors.white, tam: 14);
      _texto(c, a.indicativo, hold + const Offset(18, -20), tam: 12);
      return;
    }
    // Recorrido: entra a la pista, rueda, despega y vira.
    final entrada = Offset(cx, hold.dy);
    final finPista = Offset(cx, arriba);
    final giroY = arriba - (a.vfr ? 18 : size.height * 0.12);
    final pts = <Offset>[hold, entrada, finPista, Offset(cx, giroY)];
    final lado = switch (r!.giro) { GiroSalida.izquierda => -1.0, GiroSalida.derecha => 1.0, GiroSalida.rumboPista => 0.0 };
    if (lado == 0) {
      pts.add(Offset(cx, giroY - size.height * 0.2));
    } else {
      final radio = size.width * 0.12;
      final centro = Offset(cx + lado * radio, giroY);
      for (var k = 1; k <= 12; k++) {
        final ang = pi * 0.5 * k / 12; // 90° de viraje
        pts.add(centro + Offset(-lado * radio * cos(ang), -radio * sin(ang)));
      }
      pts.add(pts.last + Offset(lado * size.width * 0.22, 0));
    }
    final bienTodo = r!.giroBien;
    final col = bienTodo ? _bien : _mal;
    final (pos, ang) = _sobre(pts, t!);
    final camino = Path()..moveTo(pts[0].dx, pts[0].dy);
    var total = 0.0;
    for (var i = 1; i < pts.length; i++) {
      total += (pts[i] - pts[i - 1]).distance;
    }
    var falta = total * t!;
    for (var i = 1; i < pts.length && falta > 0; i++) {
      final d = (pts[i] - pts[i - 1]).distance;
      final p = Offset.lerp(pts[i - 1], pts[i], min(1.0, falta / d))!;
      camino.lineTo(p.dx, p.dy);
      falta -= d;
    }
    c.drawPath(camino, Paint()
      ..color = col.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5);
    _avion(c, pos, ang, Colors.white, tam: 14);
    _texto(c, a.indicativo, pos + const Offset(0, 22), tam: 11);
    if (t! >= 1) {
      _texto(c, r!.giro.nombre.toUpperCase(), Offset(cx, size.height - 24), color: col, tam: 20, peso: FontWeight.w900);
    }
  }

  @override
  bool shouldRepaint(covariant _PintorFila o) => true;
}
