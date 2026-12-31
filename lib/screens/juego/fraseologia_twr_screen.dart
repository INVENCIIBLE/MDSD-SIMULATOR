// Ejercicios «Fraseología de torre» (lib/juego/torre/fraseologia_twr.dart) y
// «Radiotelefonía» (lib/juego/torre/radiotelefonia.dart).
// Sale una situación y se dice (o se escribe) la frase, o se elige entre
// cuatro. La que se falla vuelve al final; la nota cuenta solo el primer intento.

import 'dart:math';

import 'package:flutter/material.dart';

import '../../juego/torre/fraseologia_twr.dart';
import '../../juego/torre/operaciones.dart';
import '../../services/voz_torre.dart';
import 'voz_ejercicio.dart';

class FraseologiaTwrScreen extends StatefulWidget {
  final VozTorre voz;
  final Operaciones ops;
  final EjercicioFrases ejercicio;

  /// Semilla para las pruebas (null = al azar).
  final int? semilla;
  const FraseologiaTwrScreen({super.key, required this.voz, required this.ops, this.ejercicio = ejercicioFraseologia, this.semilla});

  @override
  State<FraseologiaTwrScreen> createState() => _FraseologiaTwrScreenState();
}

class _FraseologiaTwrScreenState extends State<FraseologiaTwrScreen> with VozEjercicio<FraseologiaTwrScreen> {
  @override
  VozTorre get voz => widget.voz;
  @override
  Operaciones get ops => widget.ops;
  @override
  bool get puedeHablar => !elegir && cola.isNotEmpty && !terminada && revision == null;
  @override
  bool get escucharEnIngles => false;
  @override
  bool? get idiomaFijo => false;
  // Como en las reautorizaciones: Whisper le iba peor a wellington.
  @override
  bool get permiteWhisper => false;

  late final Random azar = Random(widget.semilla);
  late final List<PreguntaTwr> estudio = ej.banco(Random(1));

  EjercicioFrases get ej => widget.ejercicio;

  TemaFrases? fase; // null = mezcla
  List<PreguntaTwr> cola = []; // vacía = pantalla de estudio
  int total = 0;
  int actual = 0;
  String oido = '';
  RevisionTwr? revision;

  late bool elegir = ej.elegirPrimero;
  List<String> opciones = []; // las de la pregunta actual
  String? elegida;
  final List<PreguntaTwr> falladas = [];

  PreguntaTwr get q => cola[actual];
  bool get contestada => revision != null || elegida != null;
  bool get terminada => cola.isNotEmpty && actual >= cola.length;

  @override
  void initState() {
    super.initState();
    iniciarVoz();
  }

  @override
  void dispose() {
    terminarVoz();
    super.dispose();
  }

  void _empezar([List<PreguntaTwr>? preguntas]) {
    setState(() {
      cola = preguntas ?? ej.armar(fase, azar, !elegir);
      total = cola.length;
      actual = 0;
      falladas.clear();
    });
    _presentar();
  }

  void _presentar() {
    setState(() {
      revision = null;
      elegida = null;
      opciones = terminada ? [] : q.opciones(azar);
      oido = '';
      aviso = '';
      escrito.clear();
    });
    if (!terminada && q.piloto.isNotEmpty) oirDe(q.indicativo.isEmpty ? 'Piloto' : q.indicativo, q.piloto, habladoTwr(q.piloto));
  }

  void _siguiente() {
    actual++;
    _presentar();
  }

  @override
  Future<void> alOir(String texto) async {
    if (!puedeHablar) return;
    setState(() {
      oido = texto;
      revision = revisarTwr(q, texto);
      if (!revision!.completa) _fallar();
    });
  }

  void _elegir(String o) => setState(() {
        elegida = o;
        if (o != q.modelo) _fallar();
      });

  void _fallar() {
    if (actual < total) falladas.add(q);
    cola.add(q);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: colorFondoEj,
        appBar: AppBar(
          backgroundColor: colorFondoEj,
          foregroundColor: Colors.white,
          title: Text(ej.titulo),
          actions: [
            if (cola.isNotEmpty && !terminada)
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Text(actual < total ? '${actual + 1} / $total' : 'Repaso: quedan ${cola.length - actual}',
                      key: const Key('twrAvance'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                ),
              ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            key: ValueKey(cola.isEmpty ? 'estudio' : '$actual'),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: cola.isEmpty ? _estudio() : (terminada ? _nota() : _pregunta()),
              ),
            ),
          ),
        ),
      );

  Widget _estudio() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(ej.intro, style: const TextStyle(color: Colors.white70, height: 1.4)),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final f in [null, ...ej.temas])
            ChoiceChip(
              key: Key('twrFase_${f?.name ?? 'mezcla'}'),
              label: Text(f?.nombre ?? 'Mezcla'),
              selected: fase == f,
              showCheckmark: false,
              onSelected: (_) => setState(() => fase = f),
            ),
        ]),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<bool>(
            key: const Key('twrModo'),
            segments: const [ButtonSegment(value: false, label: Text('Hablar o escribir')), ButtonSegment(value: true, label: Text('Elegir'))],
            selected: {elegir},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => elegir = s.first),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          key: const Key('twrEmpezar'),
          onPressed: _empezar,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          icon: const Icon(Icons.play_arrow),
          label: Text('Practicar ${fase == null ? 12 : estudio.where((x) => x.fase == fase && (elegir || x.hablada)).length} situaciones', style: const TextStyle(fontSize: 16)),
        ),
        const SizedBox(height: 18),
        for (final f in ej.temas)
          if (fase == null || fase == f)
            cajaEj(hijos: [
              Text(f.nombre, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
              if (ej.apuntes[f] case final apunte?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(apunte, style: const TextStyle(color: Colors.white, height: 1.5)),
                ),
              for (final x in estudio.where((x) => x.fase == f)) _frase(x),
            ]),
        Text(ej.fuente, key: const Key('twrFuente'), style: const TextStyle(color: Colors.white54, fontSize: 12, height: 1.35)),
      ]);

  Widget _frase(PreguntaTwr x) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(x.instruccion.isEmpty || x.piloto.isEmpty ? x.situacion : 'Torre: «${x.instruccion}» Piloto: «${x.piloto}»', style: const TextStyle(color: Colors.white60, fontSize: 13, height: 1.35)),
          const SizedBox(height: 2),
          Text(x.modelo, style: const TextStyle(color: colorAcentoEj, fontSize: 15, fontWeight: FontWeight.w600, height: 1.35)),
          Text(x.seccion, style: const TextStyle(color: Colors.white38, fontSize: 12)),
        ]),
      );

  Widget _dicho(String quien, String texto, Key clave) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(quien, style: const TextStyle(color: Colors.white54, fontSize: 12)),
          Text('«$texto»', key: clave, style: const TextStyle(color: colorAcentoEj, fontSize: 17, height: 1.35)),
        ]),
      );

  Widget _pregunta() {
    final r = revision;
    final bien = r?.completa ?? elegida == q.modelo;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      cajaEj(hijos: [
        Text(q.indicativo.isEmpty ? q.fase.nombre : '${q.fase.nombre} · hable con ${q.indicativo}', style: const TextStyle(color: Colors.white54, fontSize: 13)),
        const SizedBox(height: 6),
        Text(q.situacion, key: const Key('twrSituacion'), style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w600, height: 1.35)),
        if (q.instruccion.isNotEmpty) _dicho('Usted dijo', q.instruccion, const Key('twrInstruccion')),
        if (q.piloto.isNotEmpty) _dicho(q.instruccion.isEmpty ? 'Por la radio' : 'El piloto contestó', q.piloto, const Key('twrPiloto')),
      ]),
      if (elegir)
        for (final (i, o) in opciones.indexed) _opcion(i, o),
      if (!contestada && !elegir)
        microfonoEj('Mantenga la barra espaciadora (o el botón) mientras habla.', claveEscrito: const Key('twrEscribir')),
      if (contestada) ...[
        cajaEj(key: const Key('twrRevision'), hijos: [
          Text(bien ? 'Correcto' : 'Incorrecto', style: TextStyle(color: bien ? colorBienEj : colorMalEj, fontSize: 18, fontWeight: FontWeight.w800)),
          if (r != null) ...[
            const SizedBox(height: 6),
            Text('Se oyó: «$oido»', style: const TextStyle(color: Colors.white70, height: 1.35)),
            const SizedBox(height: 8),
            listaPartes(r.partes),
          ],
          const SizedBox(height: 12),
          Text(q.hablada ? 'Frase correcta' : 'Respuesta correcta', style: const TextStyle(color: Colors.white54, fontSize: 12)),
          Text(q.modelo, key: const Key('twrModelo'), style: const TextStyle(color: colorAcentoEj, fontSize: 17, fontWeight: FontWeight.w600, height: 1.35)),
          const SizedBox(height: 4),
          Text([if (q.nota.isNotEmpty) q.nota, '${ej.documento}, ${q.seccion}.'].join(' '), style: const TextStyle(color: Colors.white60, fontSize: 13, height: 1.35)),
        ]),
        FilledButton.icon(
          key: const Key('twrSiguiente'),
          onPressed: _siguiente,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          icon: Icon(actual + 1 == cola.length ? Icons.flag : Icons.arrow_forward),
          label: Text(actual + 1 == cola.length ? 'Ver el resultado' : 'Siguiente'),
        ),
      ],
      if (actual >= total && actual + 1 < cola.length + (contestada ? 0 : 1))
        TextButton(key: const Key('twrSaltar'), onPressed: () => setState(() => actual = cola.length), child: const Text('Dejar el repaso y ver el resultado')),
    ]);
  }

  Widget _opcion(int i, String o) {
    final color = !contestada ? null : (o == q.modelo ? colorBienEj : (o == elegida ? colorMalEj : null));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: OutlinedButton(
        key: Key('twrOpcion_$i'),
        onPressed: contestada ? null : () => _elegir(o),
        style: OutlinedButton.styleFrom(
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          foregroundColor: Colors.white,
          disabledForegroundColor: color ?? Colors.white38,
          side: BorderSide(color: color ?? (contestada ? Colors.white12 : Colors.white30)),
        ),
        child: Text(o, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.35)),
      ),
    );
  }

  Widget _nota() {
    final bien = total - falladas.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('A la primera', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
      Text('$bien de $total · ${(bien * 100 / total).round()} %', key: const Key('twrNota'), style: const TextStyle(color: colorAcentoEj, fontSize: 30, fontWeight: FontWeight.w900)),
      const SizedBox(height: 14),
      if (falladas.isNotEmpty)
        cajaEj(hijos: [
          const Text('Para repasar', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
          for (final x in falladas) _frase(x),
        ]),
      Wrap(spacing: 10, runSpacing: 10, children: [
        FilledButton.icon(key: const Key('twrOtra'), onPressed: _empezar, icon: const Icon(Icons.shuffle), label: const Text('Otra ronda')),
        if (falladas.isNotEmpty) OutlinedButton(key: const Key('twrSoloFalladas'), onPressed: () => _empezar([...falladas]), child: const Text('Solo las que fallé')),
        OutlinedButton(key: const Key('twrVolver'), onPressed: () => setState(() => cola = []), child: const Text('Volver a las frases')),
      ]),
    ]);
  }
}
