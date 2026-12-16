// Sección secreta: examen de inglés digital. Se abre con el código de 6
// dígitos. Dos modos: «Examen» (se corrige al terminar, como en Moodle) y
// «Práctica» (la respuesta y su explicación al momento).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../juego/ingles/examen_ingles.dart';

const _fondo = Color(0xFF0E1A1F);
const _tarjeta = Color(0xFF15242A);
const _acento = Color(0xFFFFB74D);
const _verdeTexto = Color(0xFFA5D6A7);
const _rojoTexto = Color(0xFFEF9A9A);

/// Pide el código de 6 dígitos. Si es correcto, abre el examen.
Future<void> abrirSeccionSecreta(BuildContext context) async {
  final ok = await showDialog<bool>(context: context, builder: (_) => const _DialogoCodigo());
  if (ok == true && context.mounted) {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ExamenInglesScreen()));
  }
}

class _DialogoCodigo extends StatefulWidget {
  const _DialogoCodigo();

  @override
  State<_DialogoCodigo> createState() => _DialogoCodigoState();
}

class _DialogoCodigoState extends State<_DialogoCodigo> {
  final _texto = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  void _probar() {
    if (codigoSecretoValido(_texto.text)) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _error = 'Código incorrecto';
        _texto.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(Icons.lock_outline, color: _acento),
      title: const Text('Sección secreta'),
      content: TextField(
        key: const Key('codigoSecreto'),
        controller: _texto,
        autofocus: true,
        obscureText: true,
        maxLength: 6,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 26, letterSpacing: 10),
        decoration: InputDecoration(hintText: '••••••', errorText: _error, counterText: ''),
        onChanged: (v) {
          if (_error != null) setState(() => _error = null);
          if (v.length == 6) _probar();
        },
        onSubmitted: (_) => _probar(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(key: const Key('entrarSecreto'), onPressed: _probar, child: const Text('Entrar')),
      ],
    );
  }
}

enum _Fase { inicio, preguntas, resultado, revision }

class ExamenInglesScreen extends StatefulWidget {
  /// Preguntas a usar; por defecto el examen completo.
  final List<PreguntaIngles>? preguntas;
  const ExamenInglesScreen({super.key, this.preguntas});

  @override
  State<ExamenInglesScreen> createState() => _ExamenInglesScreenState();
}

class _ExamenInglesScreenState extends State<ExamenInglesScreen> {
  late List<PreguntaIngles> base = widget.preguntas ?? examenIngles;
  _Fase fase = _Fase.inicio;
  bool practica = false;
  bool mezclarPreguntas = false;
  bool mezclarOpciones = false;

  List<PreguntaIngles> preguntas = const [];
  final Map<int, int> respuestas = {}; // índice → opción elegida
  int indice = 0;
  final Stopwatch _reloj = Stopwatch();
  Timer? _tic;

  int get aciertos => [for (var i = 0; i < preguntas.length; i++) if (preguntas[i].esCorrecta(respuestas[i])) i].length;
  List<PreguntaIngles> get falladas => [for (var i = 0; i < preguntas.length; i++) if (!preguntas[i].esCorrecta(respuestas[i])) preguntas[i]];

  @override
  void dispose() {
    _tic?.cancel();
    super.dispose();
  }

  void _empezar([List<PreguntaIngles>? solo]) {
    final fuente = solo ?? base;
    setState(() {
      if (!mezclarPreguntas && !mezclarOpciones) {
        preguntas = [...fuente];
      } else {
        final m = mezclarExamen(fuente, opciones: mezclarOpciones);
        preguntas = mezclarPreguntas ? m : _ordenOriginal(m, fuente);
      }
      respuestas.clear();
      indice = 0;
      fase = _Fase.preguntas;
    });
    _reloj
      ..reset()
      ..start();
    _tic?.cancel();
    _tic = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  /// Si solo se mezclan las opciones, deja las preguntas en su orden.
  List<PreguntaIngles> _ordenOriginal(List<PreguntaIngles> mezcladas, List<PreguntaIngles> orden) {
    final porN = {for (final p in mezcladas) p.n: p};
    return [for (final p in orden) porN[p.n]!];
  }

  void _terminar() {
    _reloj.stop();
    _tic?.cancel();
    setState(() => fase = _Fase.resultado);
  }

  Future<void> _confirmarTerminar() async {
    final sin = preguntas.length - respuestas.length;
    final si = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Terminar el intento?'),
        content: Text(sin == 0 ? 'Respondió todas las preguntas.' : 'Le quedan $sin sin responder. Contarán como incorrectas.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Seguir')),
          FilledButton(key: const Key('confirmarTerminar'), onPressed: () => Navigator.pop(c, true), child: const Text('Terminar y corregir')),
        ],
      ),
    );
    if (si == true) _terminar();
  }

  Future<void> _salir() async {
    if (fase != _Fase.preguntas || respuestas.isEmpty) {
      if (fase == _Fase.revision) {
        setState(() => fase = _Fase.resultado);
        return;
      }
      if (fase == _Fase.preguntas) {
        _tic?.cancel();
        setState(() => fase = _Fase.inicio);
        return;
      }
      Navigator.of(context).pop();
      return;
    }
    final si = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Salir del examen?'),
        content: Text('Lleva ${respuestas.length} de ${preguntas.length}. Puede corregir lo que lleva o seguir.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Seguir')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Corregir ahora')),
        ],
      ),
    );
    if (si == true) _terminar();
  }

  String get _tiempo {
    final s = _reloj.elapsed.inSeconds;
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final titulo = switch (fase) {
      _Fase.inicio => 'English Exam',
      _Fase.preguntas => 'Pregunta ${indice + 1} de ${preguntas.length}',
      _Fase.resultado => 'Resultado',
      _Fase.revision => 'Revisión',
    };
    return PopScope(
      canPop: fase == _Fase.inicio || fase == _Fase.resultado,
      onPopInvokedWithResult: (hecho, _) {
        if (!hecho) _salir();
      },
      child: Scaffold(
        backgroundColor: _fondo,
        appBar: AppBar(
          backgroundColor: _fondo,
          leading: IconButton(key: const Key('inglesSalir'), icon: Icon(fase == _Fase.inicio || fase == _Fase.resultado ? Icons.close : Icons.arrow_back), onPressed: _salir),
          title: Text(titulo),
          actions: [
            if (fase == _Fase.preguntas) ...[
              Center(child: Text(_tiempo, style: const TextStyle(color: Colors.white70, fontFeatures: [FontFeature.tabularFigures()]))),
              IconButton(key: const Key('inglesMapa'), tooltip: 'Ir a una pregunta', icon: const Icon(Icons.grid_view), onPressed: _mapa),
            ],
          ],
          bottom: fase == _Fase.preguntas
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(4),
                  child: LinearProgressIndicator(value: respuestas.length / preguntas.length, color: _acento),
                )
              : null,
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: switch (fase) {
                _Fase.inicio => _inicio(),
                _Fase.preguntas => _pregunta(),
                _Fase.resultado => _resultado(),
                _Fase.revision => _revision(),
              },
            ),
          ),
        ),
      ),
    );
  }

  // ── Inicio ──
  Widget _inicio() {
    return ListView(padding: const EdgeInsets.all(20), children: [
      const SizedBox(height: 8),
      const Icon(Icons.translate, size: 56, color: _acento),
      const SizedBox(height: 12),
      const Text('English Exam', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text('${base.length} preguntas de selección múltiple', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60)),
      const SizedBox(height: 24),
      _caja([
        const Text('Modo', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        SegmentedButton<bool>(
          key: const Key('inglesModo'),
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, icon: Icon(Icons.assignment_outlined), label: Text('Examen')),
            ButtonSegment(value: true, icon: Icon(Icons.school_outlined), label: Text('Práctica')),
          ],
          selected: {practica},
          onSelectionChanged: (s) => setState(() => practica = s.first),
        ),
        const SizedBox(height: 8),
        Text(
          practica
              ? 'Ve si acertó al momento, con la explicación de cada respuesta.'
              : 'Responda todo y al final se corrige. Puede ir y volver entre preguntas y cambiar su respuesta.',
          style: const TextStyle(color: Colors.white54, fontSize: 13),
        ),
        const Divider(height: 28, color: Colors.white12),
        SwitchListTile(
          key: const Key('inglesMezclarPreguntas'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Mezclar el orden de las preguntas', style: TextStyle(color: Colors.white)),
          value: mezclarPreguntas,
          onChanged: (v) => setState(() => mezclarPreguntas = v),
        ),
        SwitchListTile(
          key: const Key('inglesMezclarOpciones'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Mezclar las opciones (a, b, c, d)', style: TextStyle(color: Colors.white)),
          value: mezclarOpciones,
          onChanged: (v) => setState(() => mezclarOpciones = v),
        ),
      ]),
      const SizedBox(height: 18),
      FilledButton(
        key: const Key('inglesEmpezar'),
        onPressed: _empezar,
        style: FilledButton.styleFrom(backgroundColor: _acento, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 18)),
        child: Text(practica ? 'Empezar práctica' : 'Comenzar examen', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      ),
    ]);
  }

  Widget _caja(List<Widget> hijos) => Material(
        color: _tarjeta,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Colors.white10)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: hijos),
        ),
      );

  // ── Pregunta ──
  Widget _pregunta() {
    final p = preguntas[indice];
    final elegida = respuestas[indice];
    final bloqueada = practica && elegida != null;
    final ultima = indice + 1 == preguntas.length;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: _acento.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
          child: Text(p.tema, style: const TextStyle(color: _acento, fontSize: 12, fontWeight: FontWeight.w600)),
        ),
        const Spacer(),
        Text(
          practica ? '✓ $aciertos de ${respuestas.length}' : '${respuestas.length} de ${preguntas.length} respondidas',
          style: const TextStyle(color: Colors.white54, fontSize: 12),
        ),
      ]),
      const SizedBox(height: 14),
      _enunciado(p, elegida),
      const SizedBox(height: 6),
      const Text('Seleccione una:', style: TextStyle(color: Colors.white38, fontSize: 12.5)),
      const SizedBox(height: 12),
      for (var i = 0; i < p.opciones.length; i++) _opcion(p, i, elegida, bloqueada),
      if (!practica && elegida != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: const Key('inglesQuitar'),
            onPressed: () => setState(() => respuestas.remove(indice)),
            child: const Text('Quitar mi elección'),
          ),
        ),
      if (bloqueada) _veredicto(p, elegida),
      const SizedBox(height: 16),
      Row(children: [
        if (indice > 0)
          Expanded(
            child: OutlinedButton.icon(
              key: const Key('inglesAnterior'),
              onPressed: () => setState(() => indice--),
              icon: const Icon(Icons.chevron_left),
              label: const Text('Anterior'),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            ),
          ),
        if (indice > 0) const SizedBox(width: 10),
        Expanded(
          flex: 2,
          child: FilledButton(
            key: Key(ultima ? 'inglesTerminar' : 'inglesSiguiente'),
            onPressed: practica && elegida == null
                ? null
                : ultima
                    ? (practica ? _terminar : _confirmarTerminar)
                    : () => setState(() => indice++),
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            child: Text(ultima ? (practica ? 'Ver resultado' : 'Terminar intento') : 'Siguiente', style: const TextStyle(fontSize: 16)),
          ),
        ),
      ]),
      if (!practica && !ultima) ...[
        const SizedBox(height: 8),
        TextButton(onPressed: _confirmarTerminar, child: const Text('Terminar intento…')),
      ],
    ]);
  }

  /// El enunciado con los huecos resaltados; con una respuesta, el hueco se
  /// llena con ella.
  Widget _enunciado(PreguntaIngles p, int? elegida) {
    final partes = p.enunciado.split('___');
    final relleno = elegida == null ? null : p.opciones[elegida].split('…').map((s) => s.trim()).toList();
    final spans = <InlineSpan>[];
    for (var i = 0; i < partes.length; i++) {
      spans.add(TextSpan(text: partes[i]));
      if (i < partes.length - 1) {
        final palabra = relleno != null && relleno.length == partes.length - 1 ? relleno[i] : null;
        spans.add(TextSpan(
          text: palabra ?? '______',
          style: TextStyle(
            color: palabra == null ? Colors.white38 : _acento,
            decoration: TextDecoration.underline,
            decorationColor: _acento,
          ),
        ));
      }
    }
    return Text.rich(
      TextSpan(children: spans),
      key: const Key('inglesEnunciado'),
      style: const TextStyle(color: Colors.white, fontSize: 21, height: 1.4, fontWeight: FontWeight.w600),
    );
  }

  Widget _opcion(PreguntaIngles p, int i, int? elegida, bool bloqueada) {
    final marcada = elegida == i;
    Color fondo = marcada ? const Color(0xFF1E3A44) : _tarjeta;
    Color borde = marcada ? const Color(0xFF90CAF9) : Colors.white12;
    IconData? icono;
    if (bloqueada) {
      if (p.correctas.contains(i)) {
        fondo = const Color(0xFF2E7D32).withValues(alpha: 0.35);
        borde = const Color(0xFF66BB6A);
        icono = Icons.check_circle;
      } else if (marcada) {
        fondo = const Color(0xFFC62828).withValues(alpha: 0.35);
        borde = const Color(0xFFEF5350);
        icono = Icons.cancel;
      }
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: fondo,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: borde, width: marcada ? 1.5 : 1)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('inglesOpcion_$i'),
          onTap: bloqueada ? null : () => setState(() => respuestas[indice] = i),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(children: [
              Icon(marcada ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 20, color: marcada ? const Color(0xFF90CAF9) : Colors.white38),
              const SizedBox(width: 10),
              Text('${String.fromCharCode(97 + i)}.', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
              const SizedBox(width: 10),
              Expanded(child: Text(p.opciones[i], style: const TextStyle(color: Colors.white, fontSize: 16))),
              if (icono != null) Icon(icono, color: borde, size: 22),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _veredicto(PreguntaIngles p, int elegida) {
    final bien = p.esCorrecta(elegida);
    return Container(
      key: const Key('inglesVeredicto'),
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFF1A2F45), borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          bien ? '¡Correcto!' : 'Incorrecto. Correcta: ${_letrasCorrectas(p)}',
          style: TextStyle(color: bien ? _verdeTexto : _rojoTexto, fontWeight: FontWeight.w700, fontSize: 15),
        ),
        const SizedBox(height: 6),
        Text(p.explicacion, style: const TextStyle(color: Color(0xFF90CAF9), fontSize: 13.5, height: 1.4)),
      ]),
    );
  }

  String _letrasCorrectas(PreguntaIngles p) =>
      [for (final c in p.correctas.toList()..sort()) '${String.fromCharCode(97 + c)}) ${p.opciones[c]}'].join(' o ');

  void _mapa() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _tarjeta,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Navegación del examen', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < preguntas.length; i++)
                InkWell(
                  key: Key('inglesIr_$i'),
                  onTap: () {
                    Navigator.pop(c);
                    setState(() => indice = i);
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _colorMapa(i),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: i == indice ? Colors.white : Colors.white24, width: i == indice ? 2 : 1),
                    ),
                    child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                  ),
                ),
            ]),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () {
                Navigator.pop(c);
                practica ? _terminar() : _confirmarTerminar();
              },
              child: const Text('Terminar intento…'),
            ),
          ]),
        ),
      ),
    );
  }

  Color _colorMapa(int i) {
    final r = respuestas[i];
    if (r == null) return Colors.transparent;
    if (!practica) return const Color(0xFF1E3A44);
    return preguntas[i].esCorrecta(r) ? const Color(0xFF2E7D32) : const Color(0xFFC62828);
  }

  // ── Resultado ──
  Widget _resultado() {
    final total = preguntas.length;
    final pct = total == 0 ? 0 : (aciertos * 100 / total).round();
    final aprobado = pct >= 70;
    final malas = falladas;
    final calificacion = (aciertos * 100 / total).toStringAsFixed(1);
    return ListView(padding: const EdgeInsets.all(20), children: [
      const SizedBox(height: 8),
      Icon(aprobado ? Icons.emoji_events_outlined : Icons.refresh, size: 48, color: aprobado ? _acento : Colors.white54),
      const SizedBox(height: 8),
      Text('$pct%', key: const Key('inglesPorcentaje'), textAlign: TextAlign.center, style: TextStyle(color: aprobado ? _verdeTexto : _rojoTexto, fontSize: 60, fontWeight: FontWeight.w800)),
      Text(aprobado ? 'Aprobado' : 'Por debajo de 70%', textAlign: TextAlign.center, style: TextStyle(color: aprobado ? _verdeTexto : _rojoTexto, fontWeight: FontWeight.w700)),
      const SizedBox(height: 16),
      _caja([
        _fila('Correctas', '$aciertos de $total'),
        _fila('Sin responder', '${total - respuestas.length}'),
        _fila('Calificación', '$calificacion / 100'),
        _fila('Tiempo', _tiempo),
      ]),
      const SizedBox(height: 18),
      FilledButton.icon(
        key: const Key('inglesRevisar'),
        onPressed: () => setState(() => fase = _Fase.revision),
        icon: const Icon(Icons.fact_check_outlined),
        label: const Text('Revisar respuestas'),
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
      ),
      if (malas.isNotEmpty) ...[
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          key: const Key('inglesRepasar'),
          onPressed: () => _empezar(malas),
          icon: const Icon(Icons.replay),
          label: Text('Repetir las ${malas.length} falladas'),
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
        ),
      ],
      const SizedBox(height: 8),
      OutlinedButton(onPressed: () => setState(() => fase = _Fase.inicio), child: const Text('Nuevo intento')),
      TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Salir de la sección')),
    ]);
  }

  Widget _fila(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Text(a, style: const TextStyle(color: Colors.white60)),
          const Spacer(),
          Text(b, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        ]),
      );

  // ── Revisión ──
  Widget _revision() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: preguntas.length,
      itemBuilder: (_, i) {
        final p = preguntas[i];
        final r = respuestas[i];
        final bien = p.esCorrecta(r);
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _tarjeta,
            borderRadius: BorderRadius.circular(12),
            border: Border(left: BorderSide(color: bien ? const Color(0xFF66BB6A) : const Color(0xFFEF5350), width: 4)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('${i + 1}.', style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              Expanded(child: Text(p.enunciado.replaceAll('___', '_____'), style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600))),
              Icon(bien ? Icons.check_circle : Icons.cancel, color: bien ? const Color(0xFF66BB6A) : const Color(0xFFEF5350), size: 20),
            ]),
            const SizedBox(height: 8),
            Text(
              r == null ? 'Su respuesta: (sin responder)' : 'Su respuesta: ${String.fromCharCode(97 + r)}) ${p.opciones[r]}',
              style: TextStyle(color: bien ? _verdeTexto : _rojoTexto, fontSize: 13.5),
            ),
            if (!bien) Text('Correcta: ${_letrasCorrectas(p)}', style: const TextStyle(color: _verdeTexto, fontSize: 13.5)),
            const SizedBox(height: 6),
            Text(p.explicacion, style: const TextStyle(color: Color(0xFF90CAF9), fontSize: 13, height: 1.35)),
          ]),
        );
      },
    );
  }
}
