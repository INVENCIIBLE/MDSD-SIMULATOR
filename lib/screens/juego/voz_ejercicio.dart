// Micrófono de los ejercicios hablados (reautorizaciones y cambio de pista):
// barra espaciadora o botón para hablar, Whisper o el reconocedor del
// navegador, y un campo para escribir si no hay micrófono. Es la misma
// manera de hablar del ejercicio de autorizaciones ATC.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../juego/torre/motor_torre.dart' show Transmision;
import '../../juego/torre/operaciones.dart';
import '../../services/voz_torre.dart';
import '../../services/whisper/whisper.dart';

const colorFondoEj = Color(0xFF0E1A1F);
const colorTarjetaEj = Color(0xFF15242A);
const colorAcentoEj = Color(0xFF64B5F6);
const colorBienEj = Color(0xFFA5D6A7);
const colorMalEj = Color(0xFFFF8A80);

mixin VozEjercicio<T extends StatefulWidget> on State<T> {
  VozTorre get voz;
  Operaciones get ops;

  /// ¿Se puede hablar ahora? (hay algo que decir y no se está revisando).
  bool get puedeHablar;

  /// Idioma en que escucha el reconocedor del navegador.
  bool get escucharEnIngles;

  /// Idioma fijo para Whisper y el navegador (true inglés, false español);
  /// null = que Whisper lo detecte (para notar si se habló en el otro).
  bool? get idiomaFijo => null;

  /// Si se puede elegir Whisper. Sin él, el ejercicio usa solo el
  /// reconocedor tradicional del navegador.
  bool get permiteWhisper => true;

  /// ¿Se está escribiendo en una casilla? Entonces la barra es un espacio.
  bool get escribiendo => focoEscrito.hasFocus;

  /// Lo que se oyó (o se escribió).
  Future<void> alOir(String texto);

  bool hablando = false;
  String aviso = '';
  final TextEditingController escrito = TextEditingController();
  final FocusNode focoEscrito = FocusNode();
  Timer? _avanceWhisper;

  VoidCallback? _alCambiarAntes;
  void Function(String)? _alAvisoAntes;
  bool Function()? _inglesInicialAntes;
  bool? Function(String)? _inglesParaAntes;
  bool _parcialesAntes = false;
  bool _whisperAntes = false;

  void iniciarVoz() {
    _alCambiarAntes = voz.alCambiar;
    _alAvisoAntes = voz.alAviso;
    _inglesInicialAntes = voz.inglesInicial;
    _inglesParaAntes = voz.inglesPara;
    _parcialesAntes = voz.parcialesSiempre;
    _whisperAntes = voz.usarWhisper;
    if (!permiteWhisper) voz.usarWhisper = false;
    voz
      ..parcialesSiempre = true
      ..alCambiar = () {
        if (mounted) setState(() {});
      }
      ..alAviso = ((m) {
        if (mounted) setState(() => aviso = m);
      })
      ..inglesInicial = (() => escucharEnIngles)
      ..inglesPara = ((_) => null);
    HardwareKeyboard.instance.addHandler(_tecla);
    if (permiteWhisper && voz.usarWhisper && Whisper.estado != 'listo') _cargarWhisper();
  }

  void terminarVoz() {
    HardwareKeyboard.instance.removeHandler(_tecla);
    _avanceWhisper?.cancel();
    if (hablando) voz.pttFin();
    voz
      ..alCambiar = _alCambiarAntes
      ..alAviso = _alAvisoAntes
      ..inglesInicial = _inglesInicialAntes
      ..inglesPara = _inglesParaAntes
      ..parcialesSiempre = _parcialesAntes
      ..usarWhisper = _whisperAntes;
    escrito.dispose();
    focoEscrito.dispose();
  }

  /// Que hable alguien (piloto, Aproximación, supervisor).
  void oirDe(String quien, String texto, String hablado, {bool ingles = false, bool respuesta = false}) =>
      voz.recibir(Transmision(quien: quien, texto: texto, hablado: hablado, ingles: ingles), respuesta: respuesta);

  bool _tecla(KeyEvent e) {
    if (e.logicalKey != LogicalKeyboardKey.space || !mounted) return false;
    // Con Ctrl la barra habla aunque se esté escribiendo.
    if (escribiendo && !hablando && !HardwareKeyboard.instance.isControlPressed) return false;
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    if (!puedeHablar && !hablando) return false;
    if (e is KeyDownEvent) {
      pttAbajo();
    } else if (e is KeyUpEvent) {
      pttArriba();
    }
    return true;
  }

  Future<void> pttAbajo() async {
    if (hablando || !puedeHablar) return;
    setState(() {
      hablando = true;
      aviso = '';
    });
    final ok = await voz.pttInicio(ingles: idiomaFijo);
    if (!ok && mounted) setState(() => hablando = false);
  }

  Future<void> pttArriba() async {
    if (!hablando) return;
    final texto = await voz.pttFin();
    if (!mounted) return;
    setState(() => hablando = false);
    if (texto.trim().isEmpty) {
      setState(() => aviso = 'No se oyó nada. Mantenga la barra mientras habla y suéltela al terminar.');
      return;
    }
    await alOir(texto.trim());
  }

  void _cargarWhisper() {
    _avanceWhisper?.cancel();
    _avanceWhisper = Timer.periodic(const Duration(milliseconds: 400), (t) {
      if (mounted) setState(() {});
      if (Whisper.estado == 'listo' || Whisper.estado == 'error') t.cancel();
    });
    Whisper.cargar().then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _elegirMotor(bool whisper) async {
    setState(() => voz.usarWhisper = whisper);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('reconocedor', whisper ? 'whisper' : 'navegador');
    } catch (_) {}
    if (whisper) _cargarWhisper();
  }

  Widget cajaEj({required List<Widget> hijos, Key? key}) => Container(
        key: key,
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(color: colorTarjetaEj, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: hijos),
      );

  /// Elegir Whisper o el reconocedor del navegador, y si hay Haiku.
  Widget selectorMotor() {
    if (!permiteWhisper) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Micrófono', style: TextStyle(color: Colors.white54, fontSize: 12)),
        const SizedBox(height: 4),
        const Text('Tradicional (el del navegador, Chrome o Edge): escucha en el idioma de cada avión y escribe mientras habla.',
            key: Key('soloTradicional'), style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.3)),
        const SizedBox(height: 4),
        Text(
          ops.conHaiku
              ? 'Haiku lee lo que oyó el micrófono cuando falta algo, por si fue el reconocedor el que se equivocó.'
              : 'Sin servidor de Haiku: la revisión es solo la del simulador.',
          style: const TextStyle(color: Colors.white38, fontSize: 12, height: 1.3),
        ),
      ]);
    }
    final estado = Whisper.estado;
    final detalle = !voz.usarWhisper
        ? 'El del navegador (Chrome o Edge) escucha en el idioma de cada avión.'
        : switch (estado) {
            'listo' => 'Whisper listo${Whisper.dispositivo == 'webgpu' ? ' (con la tarjeta gráfica)' : ''}. Escucha en el idioma de cada avión.',
            'error' => 'Whisper no pudo cargar: ${Whisper.error}. Use el del navegador.',
            'cargando' => 'Descargando Whisper la primera vez (unos 80 MB): ${(Whisper.progreso * 100).round()} %.',
            _ => 'Whisper se descarga la primera vez (unos 80 MB) y queda guardado en el navegador.',
          };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Motor de audio', style: TextStyle(color: Colors.white54, fontSize: 12)),
      const SizedBox(height: 6),
      SegmentedButton<bool>(
        key: const Key('motorAudio'),
        segments: [
          const ButtonSegment(value: false, label: Text('Tradicional (navegador)')),
          ButtonSegment(value: true, label: const Text('Whisper'), enabled: kIsWeb),
        ],
        selected: {voz.usarWhisper},
        onSelectionChanged: hablando ? null : (s) => _elegirMotor(s.first),
        showSelectedIcon: false,
      ),
      const SizedBox(height: 6),
      Text(detalle, style: TextStyle(color: estado == 'error' && voz.usarWhisper ? colorMalEj : Colors.white54, fontSize: 12, height: 1.3)),
      const SizedBox(height: 4),
      Text(
        ops.conHaiku
            ? 'Haiku lee lo que oyó el micrófono cuando falta algo, por si fue el reconocedor el que se equivocó.'
            : 'Sin servidor de Haiku: la revisión es solo la del simulador.',
        style: const TextStyle(color: Colors.white38, fontSize: 12, height: 1.3),
      ),
    ]);
  }

  /// Botón de hablar, lo que se está oyendo y el campo para escribir.
  Widget microfonoEj(String indicacion, {Key? claveEscrito}) {
    final enCurso = hablando || voz.transcribiendo;
    final texto = voz.transcribiendo
        ? 'Whisper está escribiendo lo que dijo…'
        : hablando
            ? (voz.parcial.isEmpty ? 'Escuchando…' : '«${voz.parcial}»')
            : indicacion;
    return cajaEj(hijos: [
      Center(
        child: GestureDetector(
          onTapDown: (_) => pttAbajo(),
          onTapUp: (_) => pttArriba(),
          onTapCancel: pttArriba,
          child: Container(
            key: const Key('botonHablar'),
            width: 88,
            height: 88,
            decoration: BoxDecoration(
                shape: BoxShape.circle, color: enCurso ? const Color(0xFFE53935) : colorAcentoEj.withValues(alpha: 0.25), border: Border.all(color: Colors.white24, width: 2)),
            child: Icon(enCurso ? Icons.mic : Icons.mic_none, color: Colors.white, size: 40),
          ),
        ),
      ),
      const SizedBox(height: 12),
      Center(child: Text(texto, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, height: 1.3))),
      if (aviso.isNotEmpty) ...[
        const SizedBox(height: 8),
        Center(child: Text(aviso, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFD54F), fontSize: 13))),
      ],
      const SizedBox(height: 14),
      TextField(
        key: claveEscrito ?? const Key('escribirEjercicio'),
        controller: escrito,
        focusNode: focoEscrito,
        style: const TextStyle(color: Colors.white),
        decoration: const InputDecoration(
          isDense: true,
          hintText: 'O escríbalo aquí y pulse Enter',
          hintStyle: TextStyle(color: Colors.white30),
          border: OutlineInputBorder(),
        ),
        onSubmitted: (t) {
          if (t.trim().isNotEmpty && puedeHablar) alOir(t.trim());
        },
      ),
    ]);
  }

  /// Lista de partes con ✓ / ✗ y el motivo.
  Widget listaPartes(List<(String, bool, String?)> partes) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (nombre, ok, motivo) in partes)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(ok ? Icons.check : Icons.close, size: 18, color: ok ? colorBienEj : colorMalEj),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: nombre, style: const TextStyle(color: Colors.white)),
                  if (!ok && motivo != null) TextSpan(text: ' · $motivo', style: const TextStyle(color: colorMalEj)),
                ])),
              ),
            ]),
          ),
      ]);
}
