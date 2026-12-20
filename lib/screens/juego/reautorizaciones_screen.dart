// Ejercicio de reautorizaciones de salida: seis aviones al azar (en inglés o
// en español) llegan al punto de espera con su SID de la 18 o de la 36, y
// Aproximación pide otra salida (rumbo o directo a un punto, con altitud).
// El estudiante se la dice al avión en su idioma. Revisión local y Haiku.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../juego/torre/operaciones.dart';
import '../../juego/torre/reautorizaciones.dart';
import '../../juego/torre/salidas_sid.dart' show sidPorNombre;
import '../../juego/torre/autorizaciones.dart' show sidEscrita;
import '../../services/voz_torre.dart';
import 'voz_ejercicio.dart';

class ReautorizacionesScreen extends StatefulWidget {
  final VozTorre voz;
  final Operaciones ops;
  const ReautorizacionesScreen({super.key, required this.voz, required this.ops});

  @override
  State<ReautorizacionesScreen> createState() => _ReautorizacionesScreenState();
}

class _ReautorizacionesScreenState extends State<ReautorizacionesScreen> with VozEjercicio<ReautorizacionesScreen> {
  @override
  VozTorre get voz => widget.voz;
  @override
  Operaciones get ops => widget.ops;

  String? pistaElegida; // null = las dos
  List<Reautorizacion> ronda = [];
  int actual = -1;
  final Map<int, RevisionPartes<ParteReaut>> primeras = {};
  RevisionPartes<ParteReaut>? revision;
  String oido = '';
  bool revisando = false;
  bool verEjemplo = false;

  Reautorizacion? get avion => actual >= 0 && actual < ronda.length ? ronda[actual] : null;

  @override
  bool get puedeHablar => avion != null && revision == null && !revisando;
  @override
  bool get escucharEnIngles => avion?.ingles ?? false;
  // Whisper escucha en el idioma del avión. Si lo detectaba solo, con la
  // fraseología (llena de palabras parecidas al inglés) a veces creía que era
  // inglés y traducía lo dicho en español (wellington, 2026-12-20).
  @override
  bool? get idiomaFijo => avion?.ingles;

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

  Future<void> _empezar() async {
    var evitar = <String>{};
    SharedPreferences? p;
    try {
      p = await SharedPreferences.getInstance();
      evitar = (p.getStringList('reautorizacionesUltimas') ?? const []).toSet();
    } catch (_) {}
    final r = nuevaRondaReautorizaciones(pista: pistaElegida, evitar: evitar);
    try {
      await p?.setStringList('reautorizacionesUltimas', [...r.map((a) => a.id), ...evitar.take(6)]);
    } catch (_) {}
    setState(() {
      ronda = r;
      actual = 0;
      primeras.clear();
    });
    _llamar();
  }

  void _llamar() {
    final a = avion;
    setState(() {
      oido = '';
      revision = null;
      aviso = '';
      escrito.clear();
    });
    if (a == null) return;
    final (t, h) = a.llamada();
    oirDe(a.id, t, h, ingles: a.ingles);
    final pedido = a.pedidoAproximacion();
    oirDe('APROXIMACIÓN', pedido, pedido.replaceAll(RegExp(r'^Torre, Aproximación: '), 'Torre, Aproximación. '));
  }

  void _siguiente() {
    setState(() => actual++);
    if (actual < ronda.length) _llamar();
  }

  @override
  Future<void> alOir(String texto) async {
    final a = avion;
    if (a == null) return;
    var r = revisarReautorizacion(a, texto);
    setState(() {
      oido = texto;
      revision = r;
      revisando = !r.completa && ops.conHaiku;
    });
    if (revisando) {
      final h = await ops.revisarPartes(texto,
          ejercicio: 'Reautorización de salida a ${a.indicativo} en el punto de espera de la pista ${a.pista} (${a.ingles ? 'en inglés' : 'en español'}).',
          partes: a.esperadoHaiku(),
          ingles: a.ingles);
      if (!mounted || avion != a) return;
      if (h != null) r = r.conHaiku(h, noHaiku: {ParteReaut.idioma});
      setState(() {
        revision = r;
        revisando = false;
      });
    }
    primeras.putIfAbsent(actual, () => r);
    if (r.completa) {
      final (t, h) = a.colacion();
      oirDe(a.id, t, h, ingles: a.ingles, respuesta: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: colorFondoEj,
      appBar: AppBar(backgroundColor: colorFondoEj, foregroundColor: Colors.white, title: const Text('Reautorizaciones de salida')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: actual < 0 ? _inicio() : (actual >= ronda.length ? _resumen() : _ejercicio(avion!)),
          ),
        ),
      ),
    );
  }

  Widget _ejemplo() => cajaEj(key: const Key('ejemploReaut'), hijos: [
        const Text('Como en los apuntes', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        const Text('Tenía la salida 5 Lima. Aproximación pide: virar a la derecha rumbo 210, inicial 5000 pies.',
            style: TextStyle(color: Colors.white60, fontSize: 13, height: 1.3)),
        const SizedBox(height: 8),
        _frase('Español', '«Avianca 121, reautorizado después de la salida, vire derecha rumbo 210 grados, mantenga 5000 pies inicial.»'),
        _frase('Inglés', '«American 119, recleared after departure, right turn, heading 210, maintain 5000 initially.»'),
        _frase('Inglés (otra forma)', '«American 119, recleared after departure, right turn, heading 210, maintain 5000 feet.»'),
        _frase('Directo a un punto', '«…reautorizado después de la salida, vire izquierda, directo a NUBIX, ascienda a 5000 pies.»'),
      ]);

  Widget _frase(String t, String f) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: '$t: ', style: const TextStyle(color: Colors.white54, fontSize: 13)),
          TextSpan(text: f, style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.35)),
        ])),
      );

  Widget _inicio() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      cajaEj(hijos: [
        const Text('Reautorizaciones de salida', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        const Text(
          'Un avión ya tiene puesta su salida normalizada (SID de la 18 o de la 36) y llega al punto de espera. '
          'Aproximación le pide a usted que le dé otra salida: un rumbo con altitud inicial, o directo a un punto. '
          'Eso es una restricción de salida: dígasela al avión con la fraseología, en el idioma de su aerolínea. '
          'Son seis aviones al azar, en inglés o en español.',
          style: TextStyle(color: Colors.white70, height: 1.4),
        ),
        const SizedBox(height: 8),
        const Text('Mantenga la barra espaciadora (o el botón del micrófono) mientras habla y suéltela al terminar.',
            style: TextStyle(color: Colors.white54, fontSize: 13, height: 1.3)),
        const SizedBox(height: 16),
        const Text('Pista', style: TextStyle(color: Colors.white54, fontSize: 12)),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          key: const Key('pistaReaut'),
          segments: const [
            ButtonSegment(value: 'ambas', label: Text('18 y 36')),
            ButtonSegment(value: '18', label: Text('Solo 18')),
            ButtonSegment(value: '36', label: Text('Solo 36')),
          ],
          selected: {pistaElegida ?? 'ambas'},
          onSelectionChanged: (s) => setState(() => pistaElegida = s.first == 'ambas' ? null : s.first),
          showSelectedIcon: false,
        ),
        const SizedBox(height: 16),
        selectorMotor(),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const Key('empezarReautorizaciones'),
            onPressed: _empezar,
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Empezar', style: TextStyle(fontSize: 17)),
          ),
        ),
      ]),
      _ejemplo(),
    ]);
  }

  Widget _dato(String titulo, String valor) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(titulo, style: const TextStyle(color: Colors.white38, fontSize: 11)),
          Text(valor, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700, fontFamily: 'monospace')),
        ]),
      );

  Widget _ejercicio(Reautorizacion a) {
    final r = revision;
    final (llamada, _) = a.llamada();
    final sid = sidPorNombre(a.sid);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text('Avión ${actual + 1} de ${ronda.length}', style: const TextStyle(color: Colors.white70, fontSize: 15)),
        const Spacer(),
        for (var i = 0; i < ronda.length; i++)
          Container(
            width: 12,
            height: 12,
            margin: const EdgeInsets.only(left: 5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: primeras[i] == null ? (i == actual ? colorAcentoEj : Colors.white12) : (primeras[i]!.completa ? colorBienEj : colorMalEj),
            ),
          ),
      ]),
      const SizedBox(height: 12),
      cajaEj(hijos: [
        Row(children: [
          Expanded(
              child: Text(a.id, key: const Key('indicativoReaut'), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800, fontFamily: 'monospace'))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: (a.ingles ? const Color(0xFF7E57C2) : const Color(0xFF26A69A)).withValues(alpha: 0.3), borderRadius: BorderRadius.circular(20)),
            child: Text(a.ingles ? 'Speaks English' : 'Habla español', style: const TextStyle(color: Colors.white, fontSize: 13)),
          ),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _dato('Pista', a.pista),
          _dato('Tipo', a.tipo),
          _dato('Destino', a.destino),
          _dato('SID que tenía', sidEscrita(a.sid)),
          if (sid != null) _dato('Recorrido', sid.puntos.map((p) => p.nombre).join(' – ')),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          const Icon(Icons.record_voice_over, color: Colors.white38, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(llamada, style: const TextStyle(color: Colors.white70, fontStyle: FontStyle.italic))),
          IconButton(
            tooltip: 'Volver a oír',
            onPressed: () {
              final (t, h) = a.llamada();
              oirDe(a.id, t, h, ingles: a.ingles);
              final p = a.pedidoAproximacion();
              oirDe('APROXIMACIÓN', p, p);
            },
            icon: const Icon(Icons.replay, color: Colors.white54),
          ),
        ]),
      ]),
      Container(
        key: const Key('pedidoAproximacion'),
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
            color: const Color(0xFFFFB74D).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFFB74D).withValues(alpha: 0.5))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.phone_in_talk, color: Color(0xFFFFB74D)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Aproximación pide', style: TextStyle(color: Color(0xFFFFB74D), fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(a.pedidoAproximacion().replaceFirst('Torre, Aproximación: ', ''), style: const TextStyle(color: Colors.white, fontSize: 15.5, height: 1.35)),
            ]),
          ),
        ]),
      ),
      if (r == null)
        microfonoEj('Mantenga ESPACIO o el botón y dígale la reautorización ${a.ingles ? 'en inglés' : 'en español'}.', claveEscrito: const Key('escribirReaut'))
      else
        _resultado(a, r),
      TextButton.icon(
        onPressed: () => setState(() => verEjemplo = !verEjemplo),
        icon: Icon(verEjemplo ? Icons.expand_less : Icons.lightbulb_outline, size: 18),
        label: Text(verEjemplo ? 'Esconder el ejemplo' : 'Ver el ejemplo de los apuntes'),
      ),
      if (verEjemplo) _ejemplo(),
    ]);
  }

  Widget _resultado(Reautorizacion a, RevisionPartes<ParteReaut> r) {
    return cajaEj(hijos: [
      Row(children: [
        Icon(r.completa ? Icons.check_circle : Icons.cancel, color: r.completa ? colorBienEj : colorMalEj),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            revisando ? 'Haiku está leyendo lo que se oyó…' : (r.completa ? 'Reautorización completa' : 'Le faltó algo (${r.buenas} de ${r.total})'),
            key: const Key('resultadoReaut'),
            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
      ]),
      const SizedBox(height: 8),
      Text('Se oyó: «$oido»', style: const TextStyle(color: Colors.white54, fontSize: 13)),
      if (r.porHaiku) const Text('Haiku confirmó partes que el micrófono escribió mal.', style: TextStyle(color: Colors.white38, fontSize: 12)),
      const SizedBox(height: 10),
      listaPartes([for (final p in ParteReaut.values) (nombreParteReaut(p, a), r.partes[p]!, r.motivos[p])]),
      if (!r.completa) ...[
        const SizedBox(height: 12),
        const Text('Correcta:', style: TextStyle(color: Colors.white54, fontSize: 12)),
        const SizedBox(height: 4),
        SelectableText(a.frase(), key: const Key('fraseCorrectaReaut'), style: const TextStyle(color: Colors.white, height: 1.4)),
      ],
      const SizedBox(height: 14),
      Wrap(spacing: 10, runSpacing: 8, children: [
        OutlinedButton.icon(
          onPressed: revisando
              ? null
              : () => setState(() {
                    revision = null;
                    oido = '';
                    escrito.clear();
                  }),
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('Decirla otra vez'),
        ),
        FilledButton.icon(
          key: const Key('siguienteReaut'),
          onPressed: revisando ? null : _siguiente,
          icon: const Icon(Icons.arrow_forward, size: 18),
          label: Text(actual + 1 < ronda.length ? 'Siguiente avión' : 'Ver resultado'),
        ),
      ]),
    ]);
  }

  Widget _resumen() {
    final completas = primeras.values.where((r) => r.completa).length;
    return cajaEj(hijos: [
      Text('$completas de ${ronda.length} reautorizaciones completas al primer intento',
          key: const Key('resumenReaut'), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      for (var i = 0; i < ronda.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Icon(primeras[i]?.completa == true ? Icons.check_circle : Icons.cancel, color: primeras[i]?.completa == true ? colorBienEj : colorMalEj, size: 20),
            const SizedBox(width: 8),
            SizedBox(width: 100, child: Text(ronda[i].id, style: const TextStyle(color: Colors.white, fontFamily: 'monospace', fontWeight: FontWeight.w700))),
            Expanded(
              child: Text(
                '${ronda[i].ingles ? 'inglés' : 'español'} · ${ronda[i].esRumbo ? 'rumbo ${ronda[i].rumboTxt}' : 'directo ${ronda[i].punto}'}',
                style: const TextStyle(color: Colors.white54),
              ),
            ),
            Text(primeras[i] == null ? 'sin decir' : '${primeras[i]!.buenas}/${primeras[i]!.total}', style: const TextStyle(color: Colors.white70)),
          ]),
        ),
      const SizedBox(height: 16),
      Wrap(spacing: 10, children: [
        FilledButton.icon(onPressed: _empezar, icon: const Icon(Icons.replay), label: const Text('Otra ronda (aviones nuevos)')),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Volver al menú')),
      ]),
    ]);
  }
}
