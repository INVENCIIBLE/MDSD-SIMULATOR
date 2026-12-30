// Ejercicio «Frecuencias» (ver lib/juego/torre/frecuencias.dart). Primero la
// tabla para estudiar; después, una pregunta por frecuencia, eligiendo entre
// cuatro o escribiéndola. La que se falla vuelve al final hasta que salga; la
// nota cuenta solo el primer intento.

import 'dart:math';

import 'package:flutter/material.dart';

import '../../juego/torre/frecuencias.dart';

const _fondo = Color(0xFF0E1A1F);
const _tarjeta = Color(0xFF15242A);
const _acento = Color(0xFFFFB74D);
const _bien = Color(0xFFA5D6A7);
const _mal = Color(0xFFFF8A80);

class FrecuenciasScreen extends StatefulWidget {
  /// Semilla para las pruebas (null = al azar).
  final int? semilla;
  const FrecuenciasScreen({super.key, this.semilla});

  @override
  State<FrecuenciasScreen> createState() => _FrecuenciasScreenState();
}

class _FrecuenciasScreenState extends State<FrecuenciasScreen> {
  late final Random azar = Random(widget.semilla);
  final escrito = TextEditingController();
  final foco = FocusNode();

  GrupoFrec? grupo; // null = todas
  bool escribir = false;
  bool ocultas = false; // la tabla sin los números, para repasar

  /// Preguntas de la ronda; vacía = pantalla de estudio.
  List<PreguntaFrec> cola = [];
  int total = 0;
  int actual = 0;
  String? dicho; // respuesta ya dada
  final Set<Frecuencia> falladas = {};

  @override
  void dispose() {
    escrito.dispose();
    foco.dispose();
    super.dispose();
  }

  PreguntaFrec get q => cola[actual];
  bool get terminada => cola.isNotEmpty && actual == cola.length;

  void _empezar([List<PreguntaFrec>? preguntas]) => setState(() {
        cola = preguntas ?? armarFrecuencias(grupo: grupo, escribir: escribir, azar: azar);
        total = cola.length;
        actual = 0;
        dicho = null;
        falladas.clear();
        _limpiar();
      });

  void _limpiar() {
    escrito.clear();
    if (escribir) foco.requestFocus();
  }

  void _contestar(String r) {
    if (dicho != null) return;
    setState(() {
      dicho = r;
      if (!q.correcta(r)) {
        falladas.add(q.frec);
        cola.add(escribir ? q : preguntaElegir(q.frec, alReves: q.alReves, azar: azar));
      }
    });
  }

  void _escrita(String r) {
    // Enter con la corrección en pantalla pasa a la siguiente.
    if (dicho != null) return _siguiente();
    if (kHzEscritos(r) != null) _contestar(r);
    foco.requestFocus();
  }

  void _siguiente() => setState(() {
        actual++;
        dicho = null;
        if (!terminada) _limpiar();
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: _fondo,
        appBar: AppBar(
          backgroundColor: _tarjeta,
          foregroundColor: Colors.white,
          title: const Text('Frecuencias'),
          actions: [
            if (cola.isNotEmpty && !terminada)
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Text(actual < total ? '${actual + 1} / $total' : 'Repaso: quedan ${cola.length - actual}',
                      key: const Key('frecAvance'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                ),
              ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            key: ValueKey(cola.isEmpty ? 'tabla' : '$actual'),
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: cola.isEmpty ? _estudio() : (terminada ? _nota() : _pregunta()),
              ),
            ),
          ),
        ),
      );

  Widget _estudio() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Estudie la tabla y luego practique. La que falle vuelve al final.', style: TextStyle(color: Colors.white70, height: 1.4)),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final g in [null, ...GrupoFrec.values])
            ChoiceChip(
              key: Key('frecGrupo_${g?.name ?? 'todas'}'),
              label: Text(g?.nombre ?? 'Todas'),
              selected: grupo == g,
              showCheckmark: false,
              onSelected: (_) => setState(() => grupo = g),
            ),
        ]),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<bool>(
            key: const Key('frecModo'),
            segments: const [ButtonSegment(value: false, label: Text('Elegir')), ButtonSegment(value: true, label: Text('Escribir'))],
            selected: {escribir},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => escribir = s.first),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          key: const Key('frecEmpezar'),
          onPressed: _empezar,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          icon: const Icon(Icons.play_arrow),
          label: Text('Practicar ${frecuenciasDe(grupo).length} frecuencias', style: const TextStyle(fontSize: 16)),
        ),
        SwitchListTile(
          key: const Key('frecOcultar'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Ocultar los números', style: TextStyle(color: Colors.white70, fontSize: 14)),
          value: ocultas,
          onChanged: (v) => setState(() => ocultas = v),
        ),
        for (final g in GrupoFrec.values)
          if (grupo == null || grupo == g) _tabla(g.nombre, frecuenciasDe(g), ocultar: ocultas),
        const Text('Frecuencias principales en MHz, sin secundarias ni auxiliares. Fuente: lista COM n.º 3 de la OACI, febrero de 2025.',
            style: TextStyle(color: Colors.white54, fontSize: 12)),
      ]);

  Widget _tabla(String titulo, List<Frecuencia> l, {bool ocultar = false}) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: _tarjeta, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(titulo, style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          for (final f in l)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Expanded(child: Text([f.dependencia, if (f.oaci.isNotEmpty) f.oaci].join(' · '), style: const TextStyle(color: Colors.white, fontSize: 15))),
                const SizedBox(width: 12),
                Text(ocultar ? '•••' : f.mhz,
                    style: const TextStyle(color: _acento, fontSize: 18, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
              ]),
            ),
        ]),
      );

  Widget _pregunta() {
    final d = dicho;
    final buena = d != null && q.correcta(d);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(q.frec.grupo.nombre, style: const TextStyle(color: Colors.white54, fontSize: 13)),
      const SizedBox(height: 6),
      Text(q.enunciado, key: const Key('frecEnunciado'), style: const TextStyle(color: _acento, fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 18),
      if (escribir)
        TextField(
          key: const Key('frecEscribir'),
          controller: escrito,
          focusNode: foco,
          autofocus: true,
          readOnly: d != null,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700),
          decoration: const InputDecoration(border: OutlineInputBorder(), hintText: '118.1', hintStyle: TextStyle(color: Colors.white24), suffixText: 'MHz'),
          onSubmitted: _escrita,
        )
      else
        for (final (i, o) in q.opciones.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: OutlinedButton(
              key: Key('frecOpcion_$i'),
              onPressed: d == null ? () => _contestar(o) : null,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                foregroundColor: Colors.white,
                disabledForegroundColor: d == null ? null : (o == q.respuesta ? _bien : (o == d ? _mal : Colors.white38)),
                side: BorderSide(color: d == null ? Colors.white30 : (o == q.respuesta ? _bien : (o == d ? _mal : Colors.white12))),
              ),
              child: Text(o, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
          ),
      const SizedBox(height: 12),
      if (d == null) ...[
        if (escribir) FilledButton(key: const Key('frecComprobar'), onPressed: () => _escrita(escrito.text), child: const Text('Comprobar')),
      ] else ...[
        Container(
          key: const Key('frecCorreccion'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: (buena ? _bien : _mal).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10), border: Border.all(color: buena ? _bien : _mal)),
          child: Text('${buena ? '✓ Correcto' : '✗ Incorrecto'}. ${q.frec.dependencia}: ${q.frec.mhz}.',
              style: TextStyle(color: buena ? _bien : _mal, fontSize: 15, height: 1.35)),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('frecSiguiente'),
          onPressed: _siguiente,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          icon: Icon(actual + 1 == cola.length ? Icons.flag : Icons.arrow_forward),
          label: Text(actual + 1 == cola.length ? 'Ver el resultado' : 'Siguiente'),
        ),
      ],
    ]);
  }

  Widget _nota() {
    final bien = total - falladas.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('A la primera', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
      Text('$bien de $total · ${(bien * 100 / total).round()} %',
          key: const Key('frecNota'), style: const TextStyle(color: _acento, fontSize: 30, fontWeight: FontWeight.w900)),
      const SizedBox(height: 14),
      if (falladas.isNotEmpty) _tabla('Para repasar', falladas.toList()),
      Wrap(spacing: 10, runSpacing: 10, children: [
        FilledButton.icon(key: const Key('frecOtra'), onPressed: _empezar, icon: const Icon(Icons.shuffle), label: const Text('Otra vez')),
        if (falladas.isNotEmpty)
          OutlinedButton(
            key: const Key('frecSoloFalladas'),
            onPressed: () => _empezar([for (final f in falladas) escribir ? PreguntaFrec(f) : preguntaElegir(f, alReves: azar.nextBool(), azar: azar)]),
            child: const Text('Solo las que fallé'),
          ),
        OutlinedButton(key: const Key('frecVolver'), onPressed: () => setState(() => cola = []), child: const Text('Volver a la tabla')),
      ]),
    ]);
  }
}
