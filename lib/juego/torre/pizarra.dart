// Pizarra compartida de la sala: trazos a mano sobre el mapa, y el suavizado
// de los cursores de los demás.
//
// Todo va en metros del aeródromo (como los aviones), así el dibujo queda en
// su sitio aunque cada pantalla tenga otro zoom o giro.
//
// Mensajes (por la sala):
//   {'t': 'trazo', 'id', 'c': color, 'p': [x, y, x, y, ...]}  puntos nuevos de un trazo
//   {'t': 'borrarDibujo'}                                    borra todo
//   {'t': 'dibujo', 'v': bool}                               el dueño deja o no dibujar a los demás
//   {'t': 'dibujoTodo', 'v': bool, 'tr': [[id, c, [x, y, ...]], ...]}  todo (para el que entra)
//
// Dart puro (sin Flutter) para poder probarlo con tests.

import 'dart:math';

import 'motor_torre.dart' show P;

/// Colores del lápiz (ARGB).
const List<int> coloresPizarra = [
  0xFFFF5252, // rojo
  0xFFFFEB3B, // amarillo
  0xFF69F0AE, // verde
  0xFF40C4FF, // celeste
  0xFFE040FB, // morado
  0xFFFFFFFF, // blanco
];

class Trazo {
  final String id;
  final int color;
  final List<P> puntos;
  Trazo(this.id, this.color, [List<P>? puntos]) : puntos = puntos ?? [];
}

class Pizarra {
  /// El dueño de la sala deja dibujar a los demás.
  bool permitido = true;
  final List<Trazo> trazos = [];
  int color = coloresPizarra.first;

  /// Cambia cada vez que cambia el dibujo (para repintar).
  int version = 0;

  static const int maxPuntos = 30000;
  static const double pasoMin = 2; // metros entre puntos

  final String _prefijo = (Random().nextInt(1 << 30)).toRadixString(36);
  int _n = 0;
  Trazo? _mio;
  int _enviados = 0;

  int get totalPuntos => trazos.fold(0, (s, t) => s + t.puntos.length);
  bool get dibujando => _mio != null;

  /// Empieza un trazo mío en [p] (metros).
  void empezar(P p) {
    _mio = Trazo('$_prefijo-${_n++}', color, [p]);
    _enviados = 0;
    trazos.add(_mio!);
    version++;
  }

  /// Sigue mi trazo. [pasoMin] en metros (más chico con zoom grande).
  void seguir(P p, {double pasoMin = pasoMin}) {
    final t = _mio;
    if (t == null || totalPuntos >= maxPuntos) return;
    final u = t.puntos.last;
    if ((p.x - u.x).abs() + (p.y - u.y).abs() < pasoMin) return;
    t.puntos.add(p);
    version++;
  }

  /// Puntos de mi trazo que faltan por mandar, como mensaje (o null).
  Map<String, dynamic>? pendiente() {
    final t = _mio;
    if (t == null || _enviados >= t.puntos.length) return null;
    final nuevos = t.puntos.sublist(_enviados);
    _enviados = t.puntos.length;
    return {
      't': 'trazo',
      'id': t.id,
      'c': t.color,
      'p': [
        for (final q in nuevos) ...[q.x.round(), q.y.round()],
      ],
    };
  }

  /// Termina mi trazo; devuelve lo que falte mandar.
  Map<String, dynamic>? terminar() {
    final m = pendiente();
    _mio = null;
    return m;
  }

  void borrarTodo() {
    trazos.clear();
    _mio = null;
    version++;
  }

  /// Mensaje de otro. [delDueno]: lo mandó el dueño de la sala (siempre vale).
  /// Devuelve true si cambió algo.
  bool recibir(Map<String, dynamic> j, {bool delDueno = false}) {
    switch (j['t']) {
      case 'trazo':
        if (!permitido && !delDueno) return false;
        final id = '${j['id'] ?? ''}';
        final p = j['p'];
        if (id.isEmpty || p is! List) return false;
        var t = trazos.where((x) => x.id == id).firstOrNull;
        if (t == null) {
          t = Trazo(id, (j['c'] as num?)?.toInt() ?? coloresPizarra.first);
          trazos.add(t);
        }
        for (var i = 0; i + 1 < p.length && totalPuntos < maxPuntos; i += 2) {
          final x = p[i], y = p[i + 1];
          if (x is num && y is num) t.puntos.add(P(x.toDouble(), y.toDouble()));
        }
        version++;
        return true;
      case 'borrarDibujo':
        if (!permitido && !delDueno) return false;
        borrarTodo();
        return true;
      case 'dibujo':
        if (!delDueno) return false;
        permitido = j['v'] != false;
        version++;
        return true;
      case 'dibujoTodo':
        if (!delDueno) return false;
        permitido = j['v'] != false;
        trazos.removeWhere((t) => t != _mio);
        for (final e in (j['tr'] as List? ?? const [])) {
          if (e is! List || e.length < 3 || e[0] == _mio?.id) continue;
          recibir({'t': 'trazo', 'id': e[0], 'c': e[1], 'p': e[2]}, delDueno: true);
        }
        version++;
        return true;
    }
    return false;
  }

  /// Todo el dibujo y el permiso (lo manda el dueño al que entra).
  Map<String, dynamic> todo() => {
    't': 'dibujoTodo',
    'v': permitido,
    'tr': [
      for (final t in trazos)
        [
          t.id,
          t.color,
          [
            for (final q in t.puntos) ...[q.x.round(), q.y.round()],
          ],
        ],
    ],
  };
}

/// Movimiento suave de un cursor remoto: guarda las posiciones con la hora en
/// que el otro las mandó y las reproduce con un pequeño retraso fijo,
/// interpolando entre ellas. Así no salta aunque los mensajes lleguen a
/// golpes.
class CursorSuave {
  /// Retraso de reproducción (ms). Tiene que cubrir el tiempo entre envíos
  /// y las variaciones de la red.
  static const double retraso = 110;

  final List<(double, P)> _muestras = []; // (hora del que manda, posición)
  double? _desfase; // mi hora - su hora (lo menor visto: lo más rápido que llegó)
  double _tUltimo = 0;

  bool get vacio => _muestras.isEmpty;

  /// Nueva posición [p] que el otro mandó a su hora [enviado] (ms); [ahora]
  /// es mi hora (ms). Sin [enviado] se usa la de llegada.
  void agregar(P p, double ahora, [double? enviado]) {
    final t = enviado ?? ahora;
    final d = ahora - t;
    // El desfase puede crecer de a poco (relojes que se corren o red más lenta).
    _desfase = _desfase == null ? d : min(d, _desfase! + (ahora - _tUltimo) * 0.02);
    _tUltimo = ahora;
    if (_muestras.isNotEmpty && t <= _muestras.last.$1) {
      if (_muestras.last.$1 - t < 2000) return; // repetido o desordenado
      _muestras.clear(); // el otro reinició su reloj: empiezo de nuevo
    }
    _muestras.add((t, p));
    while (_muestras.length > 30) {
      _muestras.removeAt(0);
    }
  }

  /// Dónde dibujarlo a mi hora [ahora] (ms).
  P? en(double ahora) {
    if (_muestras.isEmpty) return null;
    final t = ahora - (_desfase ?? 0) - retraso;
    if (t <= _muestras.first.$1) return _muestras.first.$2;
    for (var i = 1; i < _muestras.length; i++) {
      final (t1, p1) = _muestras[i];
      if (t <= t1) {
        final (t0, p0) = _muestras[i - 1];
        final f = t1 == t0 ? 1.0 : (t - t0) / (t1 - t0);
        return P(p0.x + (p1.x - p0.x) * f, p0.y + (p1.y - p0.y) * f);
      }
    }
    return _muestras.last.$2;
  }

  /// Todavía se está moviendo hacia la última posición recibida.
  bool enMovimiento(double ahora) => _muestras.isNotEmpty && ahora - (_desfase ?? 0) - retraso < _muestras.last.$1 + 50;
}
