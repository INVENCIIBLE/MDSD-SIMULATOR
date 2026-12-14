// Banco de preguntas de la Guía de estudio del IDAC (Controlador de Tránsito
// Aéreo – Aeródromo). Las preguntas y sus respuestas correctas vienen tal cual
// de la guía; están en assets/estudio/guia_idac.json.

import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

const rutaGuiaIdac = 'assets/estudio/guia_idac.json';

/// Texto del reglamento que respalda la respuesta, copiado tal cual: la
/// definición del RAD 1 (Enmienda 6) o el párrafo del RAD 11 (Enmienda 10).
class CitaReglamento {
  final String fuente; // p. ej. «RAD 1 (Enm. 6), 1.1 Definiciones, pág. 13»
  final String termino; // el término definido, o el título de la sección del RAD 11
  final String texto;

  const CitaReglamento({required this.fuente, required this.termino, required this.texto});

  factory CitaReglamento.deJson(Map<String, dynamic> j) => CitaReglamento(
        fuente: j['fuente'] as String,
        termino: j['termino'] as String,
        texto: j['texto'] as String,
      );
}

class PreguntaGuia {
  final int n; // número en la guía
  final String materia;
  final String pregunta;
  final List<String> opciones;
  final int correcta; // índice en opciones
  final String? nota; // anotación a mano de la guía, si la tiene
  final List<CitaReglamento> citas; // RAD 1 y/o RAD 11; vacía si no aplica

  const PreguntaGuia({
    required this.n,
    required this.materia,
    required this.pregunta,
    required this.opciones,
    required this.correcta,
    this.nota,
    this.citas = const [],
  });

  factory PreguntaGuia.deJson(Map<String, dynamic> j) => PreguntaGuia(
        n: j['n'] as int,
        materia: j['materia'] as String,
        pregunta: j['pregunta'] as String,
        opciones: [for (final o in j['opciones'] as List) o as String],
        correcta: j['correcta'] as int,
        nota: j['nota'] as String?,
        citas: [for (final c in (j['citas'] as List?) ?? const []) CitaReglamento.deJson(c as Map<String, dynamic>)],
      );
}

List<PreguntaGuia> leerGuia(String json) =>
    [for (final j in jsonDecode(json) as List) PreguntaGuia.deJson(j as Map<String, dynamic>)];

List<PreguntaGuia>? _cache;

/// Carga (una vez) el banco completo de la guía.
Future<List<PreguntaGuia>> cargarGuia({AssetBundle? bundle}) async {
  if (_cache != null) return _cache!;
  final texto = await (bundle ?? rootBundle).loadString(rutaGuiaIdac);
  return _cache = leerGuia(texto);
}

/// Materias del banco, en el orden en que aparecen.
List<String> materiasDe(List<PreguntaGuia> banco) => [
      for (final p in banco) p.materia,
    ].fold<List<String>>([], (l, m) => l.contains(m) ? l : (l..add(m)));

/// Elige [cantidad] preguntas al azar, sin repetir. Con [materia] solo de esa.
List<PreguntaGuia> elegirPreguntas(List<PreguntaGuia> banco, int cantidad, {String? materia, Random? azar}) {
  final pool = [for (final p in banco) if (materia == null || p.materia == materia) p]..shuffle(azar ?? Random());
  return pool.take(cantidad.clamp(0, pool.length)).toList();
}
