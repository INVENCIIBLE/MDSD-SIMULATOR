// Lápiz sobre el mapa: se elige color, se dibuja arrastrando y se borra todo.
// En una sala el dibujo lo ven todos; el dueño de la sala (instructor o quien
// practica dejando mirar) decide en cualquier momento si los demás pueden
// dibujar. El modelo está en lib/juego/torre/pizarra.dart.

part of 'torre_screen.dart';

class _Lapiz {
  final Pizarra pizarra = Pizarra();

  /// Modo lápiz: arrastrar dibuja en vez de mover el mapa.
  bool activo = false;
  DateTime _ultimoEnvio = DateTime.fromMillisecondsSinceEpoch(0);

  bool puede(bool soyDueno) => soyDueno || pizarra.permitido;

  void empezar(P p, bool Function(String) enviar) {
    pizarra.empezar(p);
    _mandar(enviar, forzar: true);
  }

  /// [k]: píxeles por metro (para guardar un punto cada ~2 píxeles).
  void seguir(P p, double k, bool Function(String) enviar) {
    pizarra.seguir(p, pasoMin: 2 / k);
    _mandar(enviar);
  }

  void terminar(bool Function(String) enviar) {
    final m = pizarra.terminar();
    if (m != null) enviar(jsonEncode(m));
  }

  void _mandar(bool Function(String) enviar, {bool forzar = false}) {
    final ahora = DateTime.now();
    if (!forzar && ahora.difference(_ultimoEnvio).inMilliseconds < 40) return;
    _ultimoEnvio = ahora;
    final m = pizarra.pendiente();
    if (m != null) enviar(jsonEncode(m));
  }

  void borrarTodo(bool Function(String) enviar) {
    pizarra.borrarTodo();
    enviar(jsonEncode({'t': 'borrarDibujo'}));
  }

  /// El dueño deja (o no) dibujar a los demás.
  void permitir(bool v, bool Function(String) enviar) {
    pizarra.permitido = v;
    enviar(jsonEncode({'t': 'dibujo', 'v': v}));
  }

  /// Mensaje de la sala sobre el dibujo. [duenoId]: id del dueño de la sala
  /// (null si el dueño soy yo). Devuelve true si era del dibujo.
  bool recibir(Map<String, dynamic> j, {required bool soyDueno, String? duenoId}) {
    final t = j['t'];
    if (t != 'trazo' && t != 'borrarDibujo' && t != 'dibujo' && t != 'dibujoTodo') return false;
    // El permiso y el dibujo completo solo los manda el dueño (al que no es dueño
    // solo le llega lo que el dueño reparte).
    final delDueno = soyDueno ? false : (t == 'dibujo' || t == 'dibujoTodo' || (duenoId != null && j['de'] == duenoId));
    pizarra.recibir(j, delDueno: delDueno);
    if (!puede(soyDueno)) activo = false;
    return true;
  }
}

/// Id del dueño de la sala en la lista de gente.
String? _duenoDe(List<Map<String, dynamic>> gente) {
  for (final p in gente) {
    if (p['rol'] == 'instructor' || p['rol'] == 'anfitrion') return '${p['id']}';
  }
  return null;
}

class _DibujoPainter extends CustomPainter {
  final Pizarra pizarra;
  final int version;
  final double k, giro;
  final Offset centro;
  _DibujoPainter(this.pizarra, this.k, this.giro, this.centro) : version = pizarra.version;

  Offset _pt(P p, Size tam) {
    final dx = (p.x - centro.dx) * k, dy = -(p.y - centro.dy) * k;
    return Offset(tam.width / 2 + dx * cos(giro) - dy * sin(giro), tam.height / 2 + dx * sin(giro) + dy * cos(giro));
  }

  @override
  void paint(Canvas c, Size tam) {
    for (final t in pizarra.trazos) {
      if (t.puntos.isEmpty) continue;
      final pincel = Paint()
        ..color = Color(t.color)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (t.puntos.length == 1) {
        c.drawCircle(_pt(t.puntos.first, tam), 2, pincel..style = PaintingStyle.fill);
        continue;
      }
      final camino = Path();
      final p0 = _pt(t.puntos.first, tam);
      camino.moveTo(p0.dx, p0.dy);
      for (final q in t.puntos.skip(1)) {
        final o = _pt(q, tam);
        camino.lineTo(o.dx, o.dy);
      }
      c.drawPath(camino, pincel);
    }
  }

  @override
  bool shouldRepaint(_DibujoPainter o) => o.version != version || o.k != k || o.giro != giro || o.centro != centro || o.pizarra != pizarra;
}

/// Capa con el dibujo (no recibe toques).
Widget _capaDibujo(_Lapiz lapiz, Size tam, double k, double giro, Offset centro) => Positioned.fill(
  child: IgnorePointer(
    child: CustomPaint(size: tam, painter: _DibujoPainter(lapiz.pizarra, k, giro, centro)),
  ),
);

/// Botones del lápiz (abajo a la izquierda del mapa).
/// [enSala]: hay más gente (el permiso solo tiene sentido ahí).
Widget _barraDibujo({required _Lapiz lapiz, required bool soyDueno, required bool enSala, required bool Function(String) enviar, required void Function(VoidCallback) cambiar}) {
  final puede = lapiz.puede(soyDueno);
  Widget boton(Key key, IconData i, String ayuda, VoidCallback? f, {Color? color, Color? fondo}) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Material(
      color: fondo ?? const Color(0xCC14242B),
      shape: const CircleBorder(),
      child: IconButton(
        key: key,
        tooltip: ayuda,
        visualDensity: VisualDensity.compact,
        onPressed: f == null ? null : () => cambiar(f),
        icon: Icon(i, color: f == null ? Colors.white30 : (color ?? Colors.white), size: 20),
      ),
    ),
  );
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (lapiz.activo && puede) ...[
        for (final c in coloresPizarra)
          Padding(
            padding: const EdgeInsets.only(top: 5, left: 6),
            child: InkWell(
              key: Key('color_${c.toRadixString(16)}'),
              onTap: () => cambiar(() => lapiz.pizarra.color = c),
              customBorder: const CircleBorder(),
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: Color(c),
                  shape: BoxShape.circle,
                  border: Border.all(color: lapiz.pizarra.color == c ? Colors.white : Colors.black54, width: lapiz.pizarra.color == c ? 3 : 1),
                ),
              ),
            ),
          ),
        boton(const Key('borrarDibujo'), Icons.delete_sweep, 'Borrar todo el dibujo', lapiz.pizarra.trazos.isEmpty ? null : () => lapiz.borrarTodo(enviar)),
      ],
      if (soyDueno && enSala)
        boton(
          const Key('permisoDibujo'),
          lapiz.pizarra.permitido ? Icons.lock_open : Icons.lock,
          lapiz.pizarra.permitido ? 'Los demás pueden dibujar (tocar para no dejarlos)' : 'Solo usted dibuja (tocar para dejar dibujar a los demás)',
          () => lapiz.permitir(!lapiz.pizarra.permitido, enviar),
          color: lapiz.pizarra.permitido ? Colors.lightGreenAccent : Colors.orangeAccent,
        ),
      boton(
        const Key('lapiz'),
        lapiz.activo ? Icons.edit_off : Icons.edit,
        !puede ? 'El dueño de la sala apagó el dibujo' : (lapiz.activo ? 'Dejar de dibujar (volver a mover el mapa)' : 'Dibujar sobre el mapa'),
        puede ? () => lapiz.activo = !lapiz.activo : null,
        fondo: lapiz.activo ? const Color(0xFF1565C0) : null,
      ),
    ],
  );
}
