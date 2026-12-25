// Modo «Destinos» de las cartas de salida: a qué puntos se dirige cada SID y,
// al revés, qué SID le toca a un avión según el punto al que va y la pista en
// uso.
//
// Fuente: «Recuadro de referencia — Salidas SID MDSD, serie 5 (AIRAC 9-26)»,
// según ENR 3.5.1.1, que mandó el usuario el 2026-12-25. Solo se usa la columna
// de puntos: la ruta de cada SID sale de la carta (salidas_sid.dart).

import 'dart:math';

import 'mapa_fir.dart';
import 'salidas_sid.dart';

/// Puntos a los que se dirige cada SID. PALAS va aparte: ver [notaPalas].
const Map<String, List<String>> destinosSid = {
  'BACES5J': ['LERED'],
  'NUBIX5J': ['CHUMA'],
  'TIBEK5J': ['CHUMA', 'MELLA', 'SATOE', 'POKAK'],
  'SERTI5J': ['BEROX', 'VESKA'],
  'BRURY5J': ['MALVN', 'RETAK', 'ONPAD', 'DCR', 'ETBOD'],
  'IPSIX5L': ['MALVN', 'RETAK'],
  'OVUNA5L': ['ONPAD', 'DCR', 'ETBOD'],
  'SERTI5L': ['BEROX', 'VESKA'],
  'BACES5L': ['LERED'],
  'NUBIX5L': ['CHUMA'],
  'TIBEK5L': ['CHUMA', 'MELLA', 'SATOE', 'POKAK'],
};

const notaPalas = 'PALAS: solo a última instancia, con coordinación de la dependencia superior y a solicitud del piloto.';
const notaChuma = 'CHUMA: solo vuelos oceánicos a Europa, Canadá y el noreste de EE. UU.';

/// Los puntos del recuadro (sin PALAS), en orden alfabético.
final List<String> puntosDestino = {for (final l in destinosSid.values) ...l}.toList()..sort();

/// SID de la pista que llevan a un punto. CHUMA tiene dos.
List<Sid> sidsHacia(String punto, String pista) => [
      for (final s in sidsDe(pista))
        if (destinosSid[s.nombre]!.contains(punto) || (punto == 'PALAS' && s.fin == 'SERTI')) s,
    ];

class PreguntaDestino {
  final String pista;

  /// Se pregunta la SID hacia este punto (null si se preguntan los puntos de [sid]).
  final String? punto;

  /// Se preguntan los puntos de esta SID.
  final Sid? sid;
  const PreguntaDestino.salida(this.pista, String this.punto) : sid = null;
  const PreguntaDestino.puntos(this.pista, Sid this.sid) : punto = null;

  String get enunciado => switch (punto) {
        null => '${sid!.escrito}: ¿a qué puntos se dirige?',
        'PALAS' => 'El piloto solicita salir por PALAS. ¿Qué salida le toca?',
        final p => 'El avión va a $p. ¿Qué salida le toca?',
      };

  /// La SID de la carta que se enseña en el mapa.
  Sid get salida => sid ?? sidsHacia(punto!, pista).first;

  /// [elegidas]: la SID elegida, o los puntos marcados.
  bool correcta(Set<String> elegidas) => punto != null
      ? elegidas.length == 1 && sidsHacia(punto!, pista).any((s) => s.nombre == elegidas.first)
      : elegidas.length == destinosSid[sid!.nombre]!.length && elegidas.containsAll(destinosSid[sid!.nombre]!);

  String explicacion(Set<String> elegidas) {
    final String antes, buena;
    if (punto case final p?) {
      final dijo = sidPorNombre(elegidas.first)!;
      antes = correcta(elegidas) ? '' : 'La ${_vaA(dijo)}. ';
      buena = 'Con la pista $pista, $p sale por la ${sidsHacia(p, pista).map((s) => s.escrito).join(' o la ')} y queda ${dondeQueda(p)}.';
    } else {
      final suyos = destinosSid[sid!.nombre]!;
      final falta = suyos.where((p) => !elegidas.contains(p)), sobra = elegidas.where((p) => !suyos.contains(p));
      antes = '${falta.isEmpty ? '' : 'Le faltó ${falta.join(', ')}. '}${sobra.isEmpty ? '' : 'Sobra ${sobra.join(', ')}. '}';
      buena = 'La ${_vaA(sid!)}.';
    }
    final chuma = punto == 'CHUMA' || (sid != null && destinosSid[sid!.nombre]!.contains('CHUMA'));
    final palas = punto == 'PALAS' || sid?.fin == 'SERTI';
    return '$antes$buena${chuma ? ' $notaChuma' : ''}${palas ? ' $notaPalas' : ''}';
  }

  static String _vaA(Sid s) => '${s.escrito} va a ${destinosSid[s.nombre]!.join(', ')}';
}

/// Ronda de una pista: cada punto (y PALAS) y cada SID, una vez. La que se
/// falla vuelve al final; termina cuando todas salieron bien.
class RondaDestinos {
  final List<PreguntaDestino> _fila;
  final int total;
  RondaDestinos._(this._fila) : total = _fila.length;
  RondaDestinos(String pista, [Random? azar])
      : this._([
          for (final p in [...puntosDestino, 'PALAS']) PreguntaDestino.salida(pista, p),
          for (final s in sidsDe(pista)) PreguntaDestino.puntos(pista, s),
        ]..shuffle(azar ?? Random()));

  bool get terminada => _fila.isEmpty;
  int get hechas => total - _fila.length;
  PreguntaDestino get actual => _fila.first;

  void siguiente({required bool bien}) {
    final q = _fila.removeAt(0);
    if (!bien) _fila.add(q);
  }
}
