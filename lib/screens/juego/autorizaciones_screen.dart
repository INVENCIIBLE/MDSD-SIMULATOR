// Ejercicio de autorizaciones ATC: seis tránsitos (tres en español y tres en
// inglés) piden su autorización como si la pista en uso fuera la 36. El
// estudiante lee la tirilla de papel de cada uno y la dependencia con la que
// sale (Control o Aproximación), dice la autorización con la barra espaciadora (o el botón) y se revisa parte
// por parte; si algo no aparece, Haiku lee lo que oyó el micrófono por si fue
// el reconocedor. Un cuadro movible muestra un ejemplo en español o inglés.

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../juego/torre/autorizaciones.dart';
import '../../juego/torre/motor_torre.dart' show Transmision;
import '../../juego/torre/operaciones.dart';
import '../../services/voz_torre.dart';
import '../../services/whisper/whisper.dart';
import 'tirilla_papel.dart';

const _fondo = Color(0xFF0E1A1F);
const _tarjeta = Color(0xFF15242A);
const _acento = Color(0xFF64B5F6);
const _bien = Color(0xFFA5D6A7);
const _mal = Color(0xFFFF8A80);

class AutorizacionesScreen extends StatefulWidget {
  final VozTorre voz;
  final Operaciones ops;
  const AutorizacionesScreen({super.key, required this.voz, required this.ops});

  @override
  State<AutorizacionesScreen> createState() => _AutorizacionesScreenState();
}

class _AutorizacionesScreenState extends State<AutorizacionesScreen> {
  VozTorre get voz => widget.voz;

  List<Autorizacion> ronda = [];
  int actual = -1; // -1 = antes de empezar; ronda.length = resumen
  final Map<int, Revision> primeras = {}; // primer intento de cada tránsito
  String oido = '';
  Revision? revision;
  bool revisando = false;
  bool hablando = false; // se mantiene la barra o el botón
  String aviso = '';

  // Cuadro de ejemplo.
  bool ejemploEnIngles = false;
  bool ejemploConAproximacion = false;
  Offset? cuadro; // null = arriba a la derecha (o arriba en el celular)
  bool cuadroMinimo = false;

  Dependencia dependencia = Dependencia.aleatoria;
  bool noEstandar = false; // salidas sin SID, directo al punto

  final TextEditingController _escrito = TextEditingController();
  final FocusNode _focoEscrito = FocusNode();
  Timer? _avanceWhisper;

  // Lo que la pantalla del menú tenía puesto en la voz, para devolvérselo.
  VoidCallback? _alCambiarAntes;
  void Function(String)? _alAvisoAntes;
  bool Function()? _inglesInicialAntes;
  bool? Function(String)? _inglesParaAntes;

  Autorizacion? get transito => actual >= 0 && actual < ronda.length ? ronda[actual] : null;

  @override
  void initState() {
    super.initState();
    _alCambiarAntes = voz.alCambiar;
    _alAvisoAntes = voz.alAviso;
    _inglesInicialAntes = voz.inglesInicial;
    _inglesParaAntes = voz.inglesPara;
    voz
      ..alCambiar = () {
        if (mounted) setState(() {});
      }
      ..alAviso = ((m) {
        if (mounted) setState(() => aviso = m);
      })
      // El reconocedor del navegador escucha en el idioma de la aerolínea;
      // Whisper detecta el idioma solo (así se nota si se habló en el otro).
      ..inglesInicial = (() => transito?.ingles ?? false)
      ..inglesPara = ((_) => null);
    HardwareKeyboard.instance.addHandler(_tecla);
    if (voz.usarWhisper && Whisper.estado != 'listo') _cargarWhisper();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_tecla);
    _avanceWhisper?.cancel();
    if (hablando) voz.pttFin();
    voz
      ..alCambiar = _alCambiarAntes
      ..alAviso = _alAvisoAntes
      ..inglesInicial = _inglesInicialAntes
      ..inglesPara = _inglesParaAntes;
    _escrito.dispose();
    _focoEscrito.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ ronda

  Future<void> _empezar() async {
    var evitar = <String>{};
    var salidas = <String, String>{}; // última salida de cada indicativo
    SharedPreferences? p;
    try {
      p = await SharedPreferences.getInstance();
      evitar = (p.getStringList('autorizacionesUltimas') ?? const []).toSet();
      salidas = {
        for (final x in p.getStringList('autorizacionesSalidas') ?? const <String>[])
          if (x.contains('=')) x.split('=').first: x.split('=').last,
      };
    } catch (_) {}
    final r = nuevaRonda(evitar: evitar, salidasAntes: salidas, dependencia: dependencia, noEstandar: noEstandar);
    try {
      // Se recuerdan las dos últimas rondas para no repetir tránsitos.
      await p?.setStringList('autorizacionesUltimas', [...r.map((a) => a.id), ...evitar.take(6)]);
      // Y la salida de cada uno, para darle otra si vuelve.
      for (final a in r) {
        salidas.remove(a.id);
        salidas[a.id] = a.salida;
      }
      final lista = [for (final e in salidas.entries) '${e.key}=${e.value}'];
      await p?.setStringList('autorizacionesSalidas', lista.sublist(lista.length > 60 ? lista.length - 60 : 0));
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      ronda = r;
      actual = 0;
      primeras.clear();
      // Si no cabe al lado, el ejemplo taparía la tirilla.
      if (MediaQuery.sizeOf(context).width <= 1240) cuadroMinimo = true;
    });
    _llamar();
  }

  /// Cambia con quién se practica. A media ronda, los tránsitos que faltan
  /// por autorizar pasan a la dependencia elegida.
  void _elegirDependencia(Dependencia d) => setState(() {
        dependencia = d;
        final azar = Random();
        for (var i = max(0, revision == null ? actual : actual + 1); i < ronda.length; i++) {
          ronda[i] = ronda[i].conDependencia(
              aproximacion: switch (d) {
            Dependencia.aleatoria => azar.nextBool(),
            Dependencia.aproximacion => true,
            Dependencia.control => false,
          });
        }
      });

  void _llamar() {
    final a = transito;
    setState(() {
      oido = '';
      revision = null;
      aviso = '';
      _escrito.clear();
    });
    if (a == null) return;
    final (texto, hablado) = a.llamada();
    voz.recibir(Transmision(quien: a.id, texto: texto, hablado: hablado, ingles: a.ingles));
  }

  void _siguiente() {
    setState(() => actual++);
    if (actual < ronda.length) _llamar();
  }

  // ------------------------------------------------------- micrófono

  bool _tecla(KeyEvent e) {
    if (e.logicalKey != LogicalKeyboardKey.space || !mounted) return false;
    if (_focoEscrito.hasFocus) return false; // escribiendo
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    if (transito == null) return false;
    if (e is KeyDownEvent) {
      _pttAbajo();
    } else if (e is KeyUpEvent) {
      _pttArriba();
    }
    return true;
  }

  Future<void> _pttAbajo() async {
    if (hablando || revisando || transito == null) return;
    setState(() {
      hablando = true;
      aviso = '';
    });
    final ok = await voz.pttInicio();
    if (!ok && mounted) setState(() => hablando = false);
  }

  Future<void> _pttArriba() async {
    if (!hablando) return;
    final texto = await voz.pttFin();
    if (!mounted) return;
    setState(() => hablando = false);
    if (texto.trim().isEmpty) {
      setState(() => aviso = 'No se oyó nada. Mantenga la barra mientras habla y suéltela al terminar.');
      return;
    }
    await _revisar(texto);
  }

  Future<void> _revisar(String texto) async {
    final a = transito;
    if (a == null) return;
    var r = revisarAutorizacion(a, texto);
    setState(() {
      oido = texto;
      revision = r;
      revisando = !r.completa && widget.ops.conHaiku;
    });
    if (revisando) {
      final h = await widget.ops.revisarAutorizacion(texto, esperado: a.esperadoJson(), ingles: a.ingles);
      if (!mounted || transito != a) return;
      if (h != null) r = r.conHaiku(h);
      setState(() {
        revision = r;
        revisando = false;
      });
    }
    primeras.putIfAbsent(actual, () => r);
    if (r.completa) {
      final (t, h) = a.colacion();
      voz.recibir(Transmision(quien: a.id, texto: t, hablado: h, ingles: a.ingles), respuesta: true);
    }
  }

  // ------------------------------------------------------- Whisper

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

  // ------------------------------------------------------- pantalla

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _fondo,
      appBar: AppBar(
        backgroundColor: _fondo,
        foregroundColor: Colors.white,
        title: const Text('Autorizaciones ATC · pista 36'),
        actions: [
          if (cuadroMinimo)
            TextButton.icon(
              onPressed: () => setState(() => cuadroMinimo = false),
              icon: const Icon(Icons.lightbulb_outline, size: 18),
              label: const Text('Ver ejemplo'),
            ),
        ],
      ),
      body: LayoutBuilder(builder: (context, c) {
        final ancho = c.maxWidth < 520 ? c.maxWidth - 24 : 400.0;
        final pos = cuadro ?? Offset(c.maxWidth - ancho - 12, 12);
        final x = pos.dx.clamp(0.0, (c.maxWidth - ancho).clamp(0.0, double.infinity));
        final y = pos.dy.clamp(0.0, (c.maxHeight - 60).clamp(0.0, double.infinity));
        return Stack(children: [
          Positioned.fill(
            child: SingleChildScrollView(
              // En pantallas anchas se deja libre la columna del cuadro.
              padding: EdgeInsets.fromLTRB(16, 16, !cuadroMinimo && cuadro == null && c.maxWidth > 760 + ancho + 80 ? ancho + 40 : 16, 40),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: actual < 0 ? _inicio() : (actual >= ronda.length ? _resumen() : _ejercicio(transito!)),
                ),
              ),
            ),
          ),
          if (!cuadroMinimo)
            Positioned(
              left: x,
              top: y,
              width: ancho,
              child: _cuadroEjemplo(c.biggest, Offset(x, y)),
            ),
        ]);
      }),
    );
  }

  Widget _caja({required List<Widget> hijos}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(color: _tarjeta, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: hijos),
      );

  Widget _cuadroEjemplo(Size area, Offset pos) {
    final e = ejemplo(aproximacion: ejemploConAproximacion, ingles: ejemploEnIngles, noEstandar: transito?.noEstandar ?? noEstandar);
    return Material(
      key: const Key('cuadroEjemplo'),
      color: const Color(0xFF1C3138),
      elevation: 10,
      borderRadius: BorderRadius.circular(12),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        GestureDetector(
          onPanUpdate: (d) => setState(() => cuadro = Offset(
                ((cuadro ?? pos).dx + d.delta.dx).clamp(0.0, area.width - 80),
                ((cuadro ?? pos).dy + d.delta.dy).clamp(0.0, area.height - 60),
              )),
          child: MouseRegion(
            cursor: SystemMouseCursors.move,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
              decoration: const BoxDecoration(
                color: Color(0xFF244049),
                borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
              ),
              child: Row(children: [
                const Icon(Icons.drag_indicator, color: Colors.white38, size: 18),
                const SizedBox(width: 6),
                const Expanded(child: Text('Ejemplo de autorización', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
                IconButton(
                  tooltip: 'Esconder (se vuelve a abrir arriba)',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => cuadroMinimo = true),
                  icon: const Icon(Icons.close, color: Colors.white54, size: 18),
                ),
              ]),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SegmentedButton<bool>(
              key: const Key('idiomaEjemplo'),
              segments: const [
                ButtonSegment(value: false, label: Text('Español')),
                ButtonSegment(value: true, label: Text('English')),
              ],
              selected: {ejemploEnIngles},
              onSelectionChanged: (s) => setState(() => ejemploEnIngles = s.first),
              showSelectedIcon: false,
            ),
            const SizedBox(height: 8),
            SegmentedButton<bool>(
              key: const Key('dependenciaEjemplo'),
              segments: const [
                ButtonSegment(value: false, label: Text('Control 124.3')),
                ButtonSegment(value: true, label: Text('Aproximación 119.3')),
              ],
              selected: {ejemploConAproximacion},
              onSelectionChanged: (s) => setState(() => ejemploConAproximacion = s.first),
              showSelectedIcon: false,
            ),
            const SizedBox(height: 10),
            Text(
              '${e.id} · ${e.destino} · ${e.noEstandar ? 'directo ${e.salida}' : '${e.sid} · ${e.transicion}'} · ${e.tirilla!.nivel} · ${e.codigo}',
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 6),
            SelectableText(
              e.frase().toUpperCase(),
              key: const Key('textoEjemplo'),
              style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4, fontWeight: FontWeight.w500),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _selectorMotor() {
    final estado = Whisper.estado;
    final detalle = !voz.usarWhisper
        ? 'El del navegador (Chrome o Edge) escucha en el idioma de la aerolínea.'
        : switch (estado) {
            'listo' => 'Whisper listo${Whisper.dispositivo == 'webgpu' ? ' (con la tarjeta gráfica)' : ''}. Detecta solo el idioma en que habló.',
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
      Text(detalle, style: TextStyle(color: estado == 'error' && voz.usarWhisper ? _mal : Colors.white54, fontSize: 12, height: 1.3)),
      const SizedBox(height: 4),
      Text(
        widget.ops.conHaiku
            ? 'Haiku lee lo que oyó el micrófono cuando falta algo, por si fue el reconocedor el que se equivocó.'
            : 'Sin servidor de Haiku: la revisión es solo la del simulador.',
        style: const TextStyle(color: Colors.white38, fontSize: 12, height: 1.3),
      ),
    ]);
  }

  Widget _selectorSalida() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Tipo de salida', style: TextStyle(color: Colors.white54, fontSize: 12)),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: SegmentedButton<bool>(
            key: const Key('tipoSalida'),
            segments: const [
              ButtonSegment(value: false, label: Text('Estandarizadas (SID)')),
              ButtonSegment(value: true, label: Text('No estandarizadas')),
            ],
            selected: {noEstandar},
            onSelectionChanged: (s) => setState(() => noEstandar = s.first),
            showSelectedIcon: false,
          ),
        ),
      ]);

  Widget _selectorDependencia() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Practicar con', style: TextStyle(color: Colors.white54, fontSize: 12)),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: SegmentedButton<Dependencia>(
            key: const Key('dependenciaPractica'),
            segments: const [
              ButtonSegment(value: Dependencia.aleatoria, label: Text('Aleatoria')),
              ButtonSegment(value: Dependencia.aproximacion, label: Text('Aproximación')),
              ButtonSegment(value: Dependencia.control, label: Text('Control (ACC)')),
            ],
            selected: {dependencia},
            onSelectionChanged: hablando || revisando || voz.transcribiendo ? null : (s) => _elegirDependencia(s.first),
            showSelectedIcon: false,
          ),
        ),
      ]);

  Widget _inicio() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 4),
      _caja(hijos: [
        const Text('Autorizaciones ATC', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        _selectorSalida(),
        const SizedBox(height: 14),
        Text(
          'Seis tránsitos que salen por la pista 36 le piden su autorización: tres hablan español y tres hablan inglés, '
          'y cada vez son otros. Dígale a cada uno su autorización en SU idioma, con el formato del ejemplo: '
          'indicativo, autorizado a (destino en letras OACI o por su nombre: Miami, Tocumen), '
          '${noEstandar ? 'vía directo al punto de salida, ruta plan de vuelo, ascienda a su nivel, después de la salida '
              'mantenga rumbo de pista, ascienda 3000 pies hasta 10 millas DME, código y frecuencia de salida.' : 'vía la salida y su transición, ruta plan de vuelo, ascienda vía la salida a su nivel, código y frecuencia de salida.'}\n\n'
          'Los datos están en la tirilla. Arriba de ella verá con quién sale: con Control Santo Domingo (124.3) '
          'autorice al nivel de la tirilla; con Aproximación (119.3), a uno cinco mil pies.\n\n'
          'Dos casos especiales: si la tirilla pide menos de 15000 pies, dé ese nivel; y si sale por LERED con Control, '
          'nunca más de nivel de vuelo 260.',
          style: const TextStyle(color: Colors.white70, height: 1.4),
        ),
        const SizedBox(height: 8),
        const Text('Mantenga la barra espaciadora (o el botón del micrófono) mientras habla y suéltela al terminar.',
            style: TextStyle(color: Colors.white54, fontSize: 13, height: 1.3)),
        const SizedBox(height: 16),
        _selectorDependencia(),
        const SizedBox(height: 16),
        _selectorMotor(),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const Key('empezarAutorizaciones'),
            onPressed: _empezar,
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Empezar', style: TextStyle(fontSize: 17)),
          ),
        ),
      ]),
    ]);
  }

  Widget _etiqueta(String texto, Color color, {Key? clave}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(20)),
        child: Text(texto, key: clave, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
      );

  Widget _ejercicio(Autorizacion a) {
    final r = revision;
    final (llamada, _) = a.llamada();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('Autorización ${actual + 1} de ${ronda.length}', style: const TextStyle(color: Colors.white70, fontSize: 15))),
        for (var i = 0; i < ronda.length; i++)
          Container(
            width: 12,
            height: 12,
            margin: const EdgeInsets.only(left: 5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: primeras[i] == null ? (i == actual ? _acento : Colors.white12) : (primeras[i]!.completa ? _bien : _mal),
            ),
          ),
      ]),
      const SizedBox(height: 12),
      _selectorDependencia(),
      const SizedBox(height: 12),
      _caja(hijos: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          _etiqueta('Trabajando con ${a.dependencia} · ${a.frecuencia}', a.frecuencia == '119.3' ? const Color(0xFFFFB300) : _acento, clave: const Key('dependencia')),
          _etiqueta(a.ingles ? 'Speaks English' : 'Habla español', a.ingles ? const Color(0xFF7E57C2) : const Color(0xFF26A69A)),
        ]),
        const SizedBox(height: 14),
        TirillaPapel(a),
        const SizedBox(height: 12),
        Row(children: [
          const Icon(Icons.record_voice_over, color: Colors.white38, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(llamada, style: const TextStyle(color: Colors.white70, fontStyle: FontStyle.italic))),
          IconButton(
            tooltip: 'Volver a oír',
            onPressed: () {
              final (t, h) = a.llamada();
              voz.recibir(Transmision(quien: a.id, texto: t, hablado: h, ingles: a.ingles));
            },
            icon: const Icon(Icons.replay, color: Colors.white54),
          ),
        ]),
      ]),
      if (r == null) _microfono(a) else _resultado(a, r),
    ]);
  }

  Widget _microfono(Autorizacion a) {
    final enCurso = hablando || voz.transcribiendo;
    final texto = voz.transcribiendo
        ? 'Whisper está escribiendo lo que dijo…'
        : hablando
            ? (voz.parcial.isEmpty ? 'Escuchando…' : '«${voz.parcial}»')
            : 'Mantenga ESPACIO o el botón y diga la autorización ${a.ingles ? 'en inglés' : 'en español'}.';
    return _caja(hijos: [
      Center(
        child: GestureDetector(
          onTapDown: (_) => _pttAbajo(),
          onTapUp: (_) => _pttArriba(),
          onTapCancel: _pttArriba,
          child: Container(
            key: const Key('botonHablar'),
            width: 96,
            height: 96,
            decoration: BoxDecoration(shape: BoxShape.circle, color: enCurso ? const Color(0xFFE53935) : _acento.withValues(alpha: 0.25), border: Border.all(color: Colors.white24, width: 2)),
            child: Icon(enCurso ? Icons.mic : Icons.mic_none, color: Colors.white, size: 44),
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
        key: const Key('escribirAutorizacion'),
        controller: _escrito,
        focusNode: _focoEscrito,
        style: const TextStyle(color: Colors.white),
        decoration: const InputDecoration(
          isDense: true,
          hintText: 'O escríbala aquí y pulse Enter',
          hintStyle: TextStyle(color: Colors.white30),
          border: OutlineInputBorder(),
        ),
        onSubmitted: (t) {
          if (t.trim().isNotEmpty) _revisar(t.trim());
        },
      ),
    ]);
  }

  Widget _resultado(Autorizacion a, Revision r) {
    return _caja(hijos: [
      Row(children: [
        Icon(r.completa ? Icons.check_circle : Icons.cancel, color: r.completa ? _bien : _mal),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            revisando ? 'Haiku está leyendo lo que se oyó…' : (r.completa ? 'Autorización completa' : 'Le faltó algo (${r.buenas} de ${r.total})'),
            key: const Key('resultadoAutorizacion'),
            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
      ]),
      const SizedBox(height: 8),
      Text('Se oyó: «$oido»', style: const TextStyle(color: Colors.white54, fontSize: 13)),
      if (r.porHaiku) const Text('Haiku confirmó partes que el micrófono escribió mal.', style: TextStyle(color: Colors.white38, fontSize: 12)),
      const SizedBox(height: 10),
      for (final p in Parte.values.where(r.partes.containsKey))
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(r.partes[p]! ? Icons.check : Icons.close, size: 18, color: r.partes[p]! ? _bien : _mal),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: nombreParte(p), style: const TextStyle(color: Colors.white)),
                if (!r.partes[p]! && r.motivos[p] != null) TextSpan(text: ' · ${r.motivos[p]}', style: const TextStyle(color: _mal)),
              ])),
            ),
          ]),
        ),
      if (a.casoEspecial != null) ...[
        const SizedBox(height: 10),
        Text('Caso especial. ${a.casoEspecial}', key: const Key('casoEspecial'), style: const TextStyle(color: Color(0xFFFFD54F), height: 1.3)),
      ],
      if (!r.completa) ...[
        const SizedBox(height: 12),
        const Text('Correcta:', style: TextStyle(color: Colors.white54, fontSize: 12)),
        const SizedBox(height: 4),
        SelectableText(a.frase().toUpperCase(), style: const TextStyle(color: Colors.white, height: 1.4)),
      ],
      const SizedBox(height: 14),
      Wrap(spacing: 10, runSpacing: 8, children: [
        OutlinedButton.icon(
          onPressed: revisando
              ? null
              : () => setState(() {
                    revision = null;
                    oido = '';
                    _escrito.clear();
                  }),
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('Decirla otra vez'),
        ),
        FilledButton.icon(
          key: const Key('siguienteAutorizacion'),
          onPressed: revisando ? null : _siguiente,
          icon: const Icon(Icons.arrow_forward, size: 18),
          label: Text(actual + 1 < ronda.length ? 'Siguiente tránsito' : 'Ver resultado'),
        ),
      ]),
    ]);
  }

  Widget _resumen() {
    final completas = primeras.values.where((r) => r.completa).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _caja(hijos: [
        Text('$completas de ${ronda.length} autorizaciones completas al primer intento',
            key: const Key('resumenAutorizaciones'), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        for (var i = 0; i < ronda.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Icon(primeras[i]?.completa == true ? Icons.check_circle : Icons.cancel, color: primeras[i]?.completa == true ? _bien : _mal, size: 20),
              const SizedBox(width: 8),
              SizedBox(width: 110, child: Text(ronda[i].id, style: const TextStyle(color: Colors.white, fontFamily: 'monospace', fontWeight: FontWeight.w700))),
              Expanded(child: Text('${ronda[i].noEstandar ? 'directo ${ronda[i].salida}' : ronda[i].sid} · ${ronda[i].ingles ? 'inglés' : 'español'}', style: const TextStyle(color: Colors.white54))),
              Text(primeras[i] == null ? 'sin decir' : '${primeras[i]!.buenas}/${primeras[i]!.total}', style: const TextStyle(color: Colors.white70)),
            ]),
          ),
        const SizedBox(height: 16),
        _selectorSalida(),
        const SizedBox(height: 16),
        Wrap(spacing: 10, children: [
          FilledButton.icon(onPressed: _empezar, icon: const Icon(Icons.replay), label: const Text('Otra ronda (tránsitos nuevos)')),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Volver al menú')),
        ]),
      ]),
    ]);
  }
}
