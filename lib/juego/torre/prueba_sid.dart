// «Prueba definitiva» de las cartas de salida: 20 preguntas al azar, 10 de la
// pista 36 y 10 de la 18, mezcladas. Son las mismas de los tres modos de
// práctica (puntos, rutas y virajes), de memoria y con una sola respuesta. Se
// corrige al final. La lógica de cada modo está en armar_sid.dart.

import 'dart:math';

import 'armar_sid.dart';
import 'salidas_sid.dart';

enum TipoPregunta {
  puntos('Puntos'),
  rutas('Rutas'),
  virajes('Virajes');

  final String nombre;
  const TipoPregunta(this.nombre);
}

class PreguntaSid {
  final String pista;
  final TipoPregunta tipo;

  /// El punto que se pregunta (vacío si no es de puntos).
  final String punto;

  /// El avión de la pregunta (null si es de puntos).
  final PlanSid? plan;

  // Lo que contesta el estudiante, según el tipo.
  String? nombre;
  final List<String> marcada = [];
  final List<GiroSalida> dichos = [];

  PreguntaSid.punto(this.pista, this.punto)
      : tipo = TipoPregunta.puntos,
        plan = null;
  PreguntaSid.avion(this.pista, this.tipo, PlanSid this.plan) : punto = '';

  bool get contestada => nombre != null || marcada.isNotEmpty || dichos.isNotEmpty;

  void borrar() {
    nombre = null;
    marcada.clear();
    dichos.clear();
  }

  bool get correcta =>
      contestada &&
      switch (tipo) {
        TipoPregunta.puntos => nombre == punto,
        TipoPregunta.rutas => revisarRuta(plan!.salida, marcada).correcta,
        TipoPregunta.virajes => revisarVirajes(plan!.salida, dichos).correcta,
      };

  /// Corrección que se lee al final: el error y la respuesta de la carta.
  String get explicacion {
    final s = plan?.salida;
    final buena = switch (tipo) {
      TipoPregunta.puntos => 'El punto es $punto.',
      TipoPregunta.rutas => 'La ${s!.escrito} es ${s.puntos.map((p) => p.nombre).join(', ')}.',
      TipoPregunta.virajes => 'La ${s!.escrito} ${describirVirajes(s)}.',
    };
    if (correcta) return buena;
    if (!contestada) return 'La dejó en blanco. $buena';
    return switch (tipo) {
      TipoPregunta.puntos => 'Usted dijo $nombre. $buena',
      TipoPregunta.rutas => '${revisarRuta(s!, marcada).mensaje} $buena',
      TipoPregunta.virajes => '${revisarVirajes(s!, dichos).mensaje} $buena',
    };
  }
}

/// Arma la prueba: por pista, tres preguntas de cada tipo y una más de un tipo
/// al azar, sin repetir punto ni salida dentro del mismo tipo.
List<PreguntaSid> armarPrueba([Random? azar]) {
  final r = azar ?? Random();
  final l = <PreguntaSid>[];
  for (final pista in const ['36', '18']) {
    final extra = TipoPregunta.values[r.nextInt(TipoPregunta.values.length)];
    for (final tipo in TipoPregunta.values) {
      final n = tipo == extra ? 4 : 3;
      if (tipo == TipoPregunta.puntos) {
        l.addAll([for (final p in (puntosSid(pista)..shuffle(r)).take(n)) PreguntaSid.punto(pista, p)]);
      } else {
        l.addAll([for (final s in ([...sidsDe(pista)]..shuffle(r)).take(n)) PreguntaSid.avion(pista, tipo, avionAlAzar(s.nombre, r))]);
      }
    }
  }
  return l..shuffle(r);
}
