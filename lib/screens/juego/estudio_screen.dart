// Modo estudio: preguntas de la Guía de estudio del IDAC, una por una, con la
// respuesta correcta al momento y un resultado al final.

import 'package:flutter/material.dart';

import '../../juego/estudio/banco_preguntas.dart';

class EstudioScreen extends StatefulWidget {
  final List<PreguntaGuia> preguntas;
  const EstudioScreen({super.key, required this.preguntas});

  @override
  State<EstudioScreen> createState() => _EstudioScreenState();
}

class _EstudioScreenState extends State<EstudioScreen> {
  static const _fondo = Color(0xFF0E1A1F);
  static const _tarjeta = Color(0xFF15242A);
  static const _verde = Color(0xFF2E7D32);
  static const _rojo = Color(0xFFC62828);

  int indice = 0;
  final Map<int, int> respuestas = {}; // índice de pregunta → opción elegida
  bool terminado = false;

  List<PreguntaGuia> get preguntas => widget.preguntas;
  int get aciertos => respuestas.entries.where((e) => preguntas[e.key].correcta == e.value).length;
  List<PreguntaGuia> get falladas => [
        for (final e in respuestas.entries)
          if (preguntas[e.key].correcta != e.value) preguntas[e.key],
      ];

  void _elegir(int opcion) {
    if (respuestas.containsKey(indice)) return;
    setState(() => respuestas[indice] = opcion);
  }

  void _siguiente() => setState(() {
        if (indice + 1 < preguntas.length) {
          indice++;
        } else {
          terminado = true;
        }
      });

  Future<void> _salir() async {
    if (terminado || respuestas.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    final si = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Terminar el estudio?'),
        content: Text('Lleva ${respuestas.length} de ${preguntas.length} preguntas. Puede ver el resultado de lo que respondió.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Seguir')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ver resultado')),
        ],
      ),
    );
    if (si == true) setState(() => terminado = true);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: terminado || respuestas.isEmpty,
      onPopInvokedWithResult: (hecho, _) {
        if (!hecho) _salir();
      },
      child: Scaffold(
        backgroundColor: _fondo,
        appBar: AppBar(
          backgroundColor: _fondo,
          leading: IconButton(key: const Key('estudioSalir'), icon: const Icon(Icons.close), onPressed: _salir),
          title: Text(terminado ? 'Resultado' : 'Pregunta ${indice + 1} de ${preguntas.length}'),
          bottom: terminado
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(4),
                  child: LinearProgressIndicator(value: (indice + (respuestas.containsKey(indice) ? 1 : 0)) / preguntas.length),
                ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: terminado ? _resultado() : _pregunta(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _pregunta() {
    final p = preguntas[indice];
    final elegida = respuestas[indice];
    final respondida = elegida != null;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        Text(p.materia, style: const TextStyle(color: Colors.white54, fontSize: 12)),
        const Spacer(),
        Text('Guía #${p.n} · ✓ $aciertos de ${respuestas.length}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
      ]),
      const SizedBox(height: 10),
      Text(p.pregunta, key: const Key('estudioPregunta'), style: const TextStyle(color: Colors.white, fontSize: 17, height: 1.35, fontWeight: FontWeight.w600)),
      const SizedBox(height: 18),
      for (var i = 0; i < p.opciones.length; i++) _opcion(p, i, elegida),
      if (respondida) ...[
        const SizedBox(height: 8),
        Text(
          elegida == p.correcta ? '¡Correcto!' : 'Incorrecto. La correcta es la ${String.fromCharCode(65 + p.correcta)}.',
          key: const Key('estudioVeredicto'),
          style: TextStyle(color: elegida == p.correcta ? const Color(0xFFA5D6A7) : const Color(0xFFEF9A9A), fontWeight: FontWeight.w700, fontSize: 15),
        ),
        if (p.nota != null)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFF1A2F45), borderRadius: BorderRadius.circular(10)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.edit_note, size: 18, color: Color(0xFF90CAF9)),
              const SizedBox(width: 8),
              Expanded(child: Text('Nota de la guía: ${p.nota}', style: const TextStyle(color: Color(0xFF90CAF9), fontSize: 13))),
            ]),
          ),
        if (p.cita != null) _cita(p.cita!),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('estudioSiguiente'),
          onPressed: _siguiente,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          child: Text(indice + 1 < preguntas.length ? 'Siguiente' : 'Ver resultado', style: const TextStyle(fontSize: 16)),
        ),
      ],
    ]);
  }

  /// La definición del reglamento, citada tal cual, con su fuente y página.
  Widget _cita(CitaReglamento c) => Container(
        key: const Key('estudioCita'),
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(
          color: const Color(0xFF2A2416),
          borderRadius: BorderRadius.circular(10),
          border: const Border(left: BorderSide(color: Color(0xFFFFCA28), width: 3)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.menu_book, size: 16, color: Color(0xFFFFCA28)),
            const SizedBox(width: 6),
            Expanded(child: Text(c.fuente, style: const TextStyle(color: Color(0xFFFFCA28), fontSize: 12, fontWeight: FontWeight.w600))),
          ]),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: '${c.termino}: ', style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white)),
              TextSpan(text: c.texto),
            ]),
            style: const TextStyle(color: Color(0xFFE8E2D0), fontSize: 13.5, height: 1.4),
          ),
        ]),
      );

  Widget _opcion(PreguntaGuia p, int i, int? elegida) {
    final respondida = elegida != null;
    final esCorrecta = i == p.correcta;
    Color fondo = _tarjeta;
    Color borde = Colors.white12;
    IconData? icono;
    if (respondida && esCorrecta) {
      fondo = _verde.withValues(alpha: 0.35);
      borde = const Color(0xFF66BB6A);
      icono = Icons.check_circle;
    } else if (respondida && i == elegida) {
      fondo = _rojo.withValues(alpha: 0.35);
      borde = const Color(0xFFEF5350);
      icono = Icons.cancel;
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: fondo,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: borde)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('estudioOpcion_$i'),
          onTap: respondida ? null : () => _elegir(i),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(children: [
              Text('${String.fromCharCode(65 + i)})', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
              const SizedBox(width: 12),
              Expanded(child: Text(p.opciones[i], style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.3))),
              if (icono != null) Icon(icono, color: borde, size: 22),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _resultado() {
    final total = respuestas.length;
    final pct = total == 0 ? 0 : (aciertos * 100 / total).round();
    final malas = falladas;
    return ListView(padding: const EdgeInsets.all(16), children: [
      const SizedBox(height: 12),
      Text('$pct%', key: const Key('estudioPorcentaje'), textAlign: TextAlign.center, style: TextStyle(color: pct >= 70 ? const Color(0xFFA5D6A7) : const Color(0xFFEF9A9A), fontSize: 56, fontWeight: FontWeight.w800)),
      Text(
        '$aciertos correctas de $total respondidas${total < preguntas.length ? ' (de ${preguntas.length})' : ''}',
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white70, fontSize: 15),
      ),
      const SizedBox(height: 20),
      if (malas.isNotEmpty)
        FilledButton.icon(
          key: const Key('estudioRepasar'),
          onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => EstudioScreen(preguntas: malas))),
          icon: const Icon(Icons.replay),
          label: Text('Repasar las ${malas.length} falladas'),
        ),
      const SizedBox(height: 8),
      OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Volver al menú')),
      if (malas.isNotEmpty) ...[
        const SizedBox(height: 24),
        const Text('Falladas', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        for (final p in malas)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: _tarjeta, borderRadius: BorderRadius.circular(10)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.pregunta, style: const TextStyle(color: Colors.white, fontSize: 13.5)),
              const SizedBox(height: 6),
              Text('✓ ${p.opciones[p.correcta]}', style: const TextStyle(color: Color(0xFFA5D6A7), fontSize: 13)),
            ]),
          ),
      ],
    ]);
  }
}
