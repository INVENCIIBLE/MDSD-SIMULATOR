// Ejercicio «Planes de vuelo visuales»: el piloto da su plan por la radio y el
// estudiante lo escribe en la Planning Window, que se abre vacía con F3 (o
// borrando con CREATE un plan de Non Active FPL). En el modo con tránsito hay
// además un mapa con dos aviones de frente a los que se les habla con la barra.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../juego/torre/motor_torre.dart';
import '../../juego/torre/fraseologia.dart' show inventaVista;
import '../../juego/torre/operaciones.dart';
import '../../juego/torre/planes_vfr.dart';
import '../../juego/torre/reautorizaciones.dart' show RevisionPartes;
import '../../services/voz_torre.dart';
import 'torre_screen.dart' show MapaVfr;
import 'voz_ejercicio.dart';

const _fondo = Color(0xFF7D888C);
const _borde = Color(0xFFE3E7E9);
const _malo = Color(0xFFFF5252);
const _etiqueta = TextStyle(color: Color(0xFF1E272B), fontFamily: 'monospace', fontSize: 12, fontWeight: FontWeight.w700);
const _letra = TextStyle(color: Colors.white, fontFamily: 'monospace', fontWeight: FontWeight.w700, fontSize: 13, letterSpacing: 1);

/// Qué muestra la Planning Window.
enum _Ventana { cerrada, ejemplo, creando, creado }

class PlanesVfrScreen extends StatefulWidget {
  final VozTorre voz;
  final Operaciones ops;
  final int? semilla; // pruebas
  final DateTime Function() reloj;
  const PlanesVfrScreen({super.key, required this.voz, required this.ops, this.semilla, this.reloj = DateTime.now});

  @override
  State<PlanesVfrScreen> createState() => _PlanesVfrScreenState();
}

class _PlanesVfrScreenState extends State<PlanesVfrScreen> with VozEjercicio<PlanesVfrScreen> {
  @override
  VozTorre get voz => widget.voz;
  @override
  Operaciones get ops => widget.ops;

  bool conTransito = false; // elegido en el inicio
  EjercicioPlanesVfr? ej;
  bool verResumen = false;
  Timer? _tic;
  final barraPlanning = ScrollController();
  DateTime _ultimo = DateTime.now();

  _Ventana ventana = _Ventana.cerrada;
  PlanVfr? visto; // el ejemplo abierto o el que se acaba de crear
  final Map<CasillaVfr, TextEditingController> campos = {for (final c in CasillaVfr.values) c: TextEditingController()};
  final Map<CasillaVfr, FocusNode> focos = {for (final c in CasillaVfr.values) c: FocusNode()};
  RevisionPartes<ParteVfr>? revision;
  String mensaje = '';
  bool revisando = false;
  Offset? lugarVentana; // donde la dejaron, en la pantalla ancha

  final List<PlanVfr> impresas = [];
  final Set<String> aLaVista = {}; // llamadas que se están viendo escritas
  final List<Transmision> registro = [];
  bool interpretando = false;

  MotorTorre? get motor => ej?.motor;

  @override
  bool get puedeHablar => motor != null && !verResumen && !interpretando;
  @override
  bool get escucharEnIngles => false;
  @override
  bool? get idiomaFijo => false;
  @override
  bool get permiteWhisper => false;
  @override
  bool get escribiendo => focoEscrito.hasFocus || focos.values.any((f) => f.hasFocus);

  @override
  void initState() {
    super.initState();
    iniciarVoz();
    HardwareKeyboard.instance.addHandler(_teclas);
    _tic = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
  }

  @override
  void dispose() {
    _tic?.cancel();
    barraPlanning.dispose();
    HardwareKeyboard.instance.removeHandler(_teclas);
    for (final c in campos.values) {
      c.dispose();
    }
    for (final f in focos.values) {
      f.dispose();
    }
    terminarVoz();
    super.dispose();
  }

  bool _teclas(KeyEvent e) {
    if (!mounted || ej == null || verResumen || ModalRoute.of(context)?.isCurrent == false) return false;
    if (e.logicalKey == LogicalKeyboardKey.f3) {
      if (e is KeyDownEvent) _abrirVacia();
      return true; // que el navegador no abra su buscador
    }
    if (e.logicalKey == LogicalKeyboardKey.escape && ventana != _Ventana.cerrada) {
      if (e is KeyDownEvent) _cerrar();
      return true;
    }
    return false;
  }

  void _tick() {
    if (!mounted) return;
    final ahora = DateTime.now();
    final dt = min(0.5, ahora.difference(_ultimo).inMicroseconds / 1e6);
    _ultimo = ahora;
    final e = ej;
    if (e == null || verResumen) return;
    if (e.conTransito) {
      final antes = e.encuentros.length;
      e.tick(dt, ocupado: ventana == _Ventana.creando || ventana == _Ventana.creado);
      _vaciar();
      for (final x in e.encuentros.skip(antes)) {
        if (x.bien) continue;
        _anotar(Transmision(
          quien: 'SISTEMA',
          texto: x.info == null ? '${x.avion} y ${x.otro} se cruzaron sin que le diera a ${x.avion} la información de tránsito.' : 'A ${x.avion} le dio incompleta la información sobre ${x.otro}.',
          sistema: true,
          sonido: Sonido.alerta,
        ));
      }
    }
    setState(() {});
  }

  void _empezar() {
    final e = EjercicioPlanesVfr(conTransito: conTransito, azar: widget.semilla == null ? null : Random(widget.semilla));
    e.alLlamar = _llama;
    setState(() {
      ej = e;
      verResumen = false;
      ventana = _Ventana.cerrada;
      visto = null;
      impresas.clear();
      aLaVista.clear();
      registro.clear();
      _borrar();
    });
    if (!conTransito) e.llamarSiguiente();
  }

  void _llama(PlanVfr p) {
    final (t, h) = p.llamada;
    _anotar(Transmision(quien: p.id, texto: t, hablado: h));
  }

  /// Al registro y a las voces.
  void _anotar(Transmision t, {bool respuesta = false}) {
    registro.add(t);
    if (registro.length > 60) registro.removeAt(0);
    voz.recibir(t, respuesta: respuesta);
  }

  void _vaciar({bool respuesta = false}) {
    for (final t in motor?.tomarTransmisiones() ?? const <Transmision>[]) {
      _anotar(t, respuesta: respuesta);
    }
  }

  // ---------------------------------------------------------------- Ventana

  void _borrar() {
    for (final c in campos.values) {
      c.clear();
    }
    revision = null;
    mensaje = '';
  }

  void _enfocar(CasillaVfr c) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) focos[c]!.requestFocus();
      });

  /// F3: la ventana vacía. Si había un plan a medias, sigue donde iba.
  void _abrirVacia() {
    if (ventana == _Ventana.creando) {
      _enfocar(CasillaVfr.callsign);
      return;
    }
    if (ventana == _Ventana.creado) return _crear();
    setState(() => ventana = _Ventana.creando);
    _enfocar(CasillaVfr.callsign);
  }

  void _abrirEjemplo(PlanVfr p) => setState(() {
        if (ventana == _Ventana.creado) _pasarAlSiguiente();
        ventana = _Ventana.ejemplo;
        visto = p;
        FocusManager.instance.primaryFocus?.unfocus();
      });

  /// CREATE: borra lo que haya y deja las casillas listas para llenar.
  void _crear() {
    setState(() {
      if (ventana == _Ventana.creado) _pasarAlSiguiente();
      ventana = _Ventana.creando;
      visto = null;
      _borrar();
    });
    _enfocar(CasillaVfr.callsign);
  }

  void _cerrar() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      if (ventana == _Ventana.creado) _pasarAlSiguiente();
      ventana = _Ventana.cerrada;
      visto = null;
    });
  }

  /// Ya se vio el plan creado: llama el siguiente piloto.
  void _pasarAlSiguiente() {
    final e = ej!;
    _borrar();
    if (!e.conTransito && e.pendientes.isEmpty) e.llamarSiguiente();
  }

  Future<void> _enter() async {
    final e = ej;
    if (e == null || ventana != _Ventana.creando || revisando) return;
    final p = e.planPara(campos[CasillaVfr.callsign]!.text);
    if (p == null) {
      setState(() => mensaje = 'Todavía no ha llamado ningún piloto con un plan nuevo.');
      return;
    }
    final escrito = {for (final x in campos.entries) x.key: x.value.text};
    var r = revisarPlanVfr(p, escrito);
    final dudas = partesParaHaiku(p, r);
    final otra = escrito[CasillaVfr.otra]!.trim();
    if (dudas.isNotEmpty && otra.isNotEmpty && ops.conHaiku) {
      setState(() {
        revisando = true;
        mensaje = 'Haiku está leyendo OTHER INFORMATION…';
      });
      final h = await ops.revisarPartes(otra, ejercicio: 'Casilla OTHER INFORMATION de un plan de vuelo visual, escrita a mano', partes: dudas, escrito: true);
      if (!mounted || ej != e) return;
      revisando = false;
      if (h != null) r = r.conHaiku(h, noHaiku: {for (final k in ParteVfr.values) if (!partesHaikuVfr.contains(k)) k});
    }
    setState(() {
      revision = r;
      if (r.completa) {
        e.crear(p);
        impresas.insert(0, p);
        ventana = _Ventana.creado;
        visto = p;
        mensaje = e.terminado ? 'Plan creado, SSR ${p.ssr}. Era el último.' : 'Plan creado, SSR ${p.ssr}. Cierre la ventana para seguir con el siguiente.';
      } else {
        e.avances[p.id]!.faltas++;
        mensaje = '';
      }
    });
    if (r.completa) {
      FocusManager.instance.primaryFocus?.unfocus();
      voz.sonar(Sonido.impresora);
    } else if (ventana == _Ventana.creando) {
      _enfocar(r.faltan.first.casilla);
    }
  }

  // ------------------------------------------------------------------ Radio

  @override
  Future<void> alOir(String texto) async {
    final e = ej, m = motor;
    if (e == null || m == null) return;
    escrito.clear();
    var frase = texto;
    if (ops.conHaiku && !m.entiende(texto)) {
      setState(() => interpretando = true);
      final r = await ops.interpretarVoz(texto, aviones: Operaciones.avionesPara(m), pista: m.enUso.nombre);
      if (!mounted) return;
      setState(() => interpretando = false);
      if (ej != e) return;
      if (r != null && !inventaVista(texto, r) && m.entiende(r)) {
        frase = r;
        _anotar(Transmision(quien: 'SISTEMA', texto: 'Se oyó «$texto». Haiku entendió «$r».', sistema: true));
      }
    }
    _vaciar();
    m.ejecutar(frase, oido: texto);
    _vaciar(respuesta: true);
    if (mounted) setState(() {});
    final dada = m.ultimaInfoVfr;
    if (dada != null) await _revisarInfo(e, dada.$1, dada.$2, frase);
  }

  /// Dice qué le faltó a la información de tránsito; si el simulador no
  /// encontró algo, antes pregunta a Haiku.
  Future<void> _revisarInfo(EjercicioPlanesVfr e, TransitoVfr v, TransitoVfr otro, String frase) async {
    var info = v.infoDada[otro]!;
    final millas = (otro.pos.largo / nm).round();
    final lado = otro.pos.x < 0 ? 'oeste' : 'este';
    final alt = (otro.altitud / 100).round() * 100;
    if (!info.completa && ops.conHaiku) {
      final h = await ops.revisarPartes(
        frase,
        ejercicio: 'Información de tránsito a ${v.nombre} sobre otra aeronave VFR',
        correcta: '${v.nombre}, tránsito ${otro.tipo.hablado}, $millas millas al $lado de la estación, manteniendo $alt pies, sentido opuesto',
        partes: {
          if (!info.tipo) 'tipo': 'tipo de la otra aeronave: ${otro.tipo.hablado} (${otro.tipo.codigo})',
          if (!info.posicion) 'posicion': 'dónde está: $millas millas al $lado de la estación (valen dos millas de más o de menos, pero no el otro lado)',
          if (!info.altitud) 'altitud': 'altitud de la otra aeronave: $alt pies',
          if (!info.sentido) 'sentido': 'que viene en sentido opuesto, de frente',
        },
      );
      if (!mounted || ej != e) return;
      if (h != null) {
        info = info.mas(InfoTransito(tipo: h['tipo'] ?? false, posicion: h['posicion'] ?? false, altitud: h['altitud'] ?? false, sentido: h['sentido'] ?? false));
        v.infoDada[otro] = info;
      }
    }
    final falta = [
      if (!info.tipo) 'el tipo (${otro.tipo.hablado})',
      if (!info.posicion) 'la posición ($millas millas al $lado de la estación)',
      if (!info.altitud) 'la altitud ($alt pies)',
      if (!info.sentido) '«sentido opuesto»',
    ];
    setState(() => _anotar(Transmision(
          quien: 'SISTEMA',
          texto: falta.isEmpty ? 'Información de tránsito completa a ${v.id}.' : 'Información de tránsito a ${v.id}: faltó o no cuadra ${falta.join(', ')}.',
          sistema: true,
        )));
  }

  // --------------------------------------------------------------- Pantalla

  @override
  Widget build(BuildContext context) {
    final e = ej;
    final Widget cuerpo;
    if (e == null || verResumen) {
      cuerpo = SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: e == null ? _inicio() : _resumen(e))),
      );
    } else {
      cuerpo = LayoutBuilder(builder: (_, c) => c.maxWidth >= 980 ? _ancho(e, c.biggest) : _angosto(e));
    }
    return Scaffold(
      backgroundColor: colorFondoEj,
      appBar: AppBar(
        backgroundColor: colorFondoEj,
        foregroundColor: Colors.white,
        title: const Text('Planes de vuelo visuales'),
        actions: [
          if (e != null && !verResumen)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton(
                key: const Key('terminarPlanesVfr'),
                onPressed: () => setState(() {
                  FocusManager.instance.primaryFocus?.unfocus();
                  verResumen = true;
                }),
                child: Text(e.terminado ? 'VER RESULTADO' : 'TERMINAR'),
              ),
            ),
        ],
      ),
      body: cuerpo,
    );
  }

  Widget _ancho(EjercicioPlanesVfr e, Size tam) {
    const lateral = 300.0;
    final anchoCentro = tam.width - lateral - 30;
    final anchoVentana = min(780.0, anchoCentro - 16);
    final centro = LayoutBuilder(builder: (_, c) {
      final tope = Offset(max(0, c.maxWidth - 80), max(0, c.maxHeight - 40));
      final lugar = lugarVentana ?? Offset((c.maxWidth - anchoVentana) / 2, 6);
      return Stack(clipBehavior: Clip.hardEdge, children: [
        Positioned.fill(child: e.conTransito ? MapaVfr(e.motor!) : _esperando(e)),
        if (ventana != _Ventana.cerrada)
          Positioned(
            left: lugar.dx.clamp(80 - anchoVentana, tope.dx),
            top: lugar.dy.clamp(0, tope.dy),
            width: anchoVentana,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: c.maxHeight),
              child: _planning(e, alMover: (d) => setState(() => lugarVentana = Offset((lugar.dx + d.dx).clamp(80 - anchoVentana, tope.dx), (lugar.dy + d.dy).clamp(0, tope.dy)))),
            ),
          ),
      ]);
    });
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: lateral,
          child: ListView(children: [_reloj(e), _llamadas(e), _nonActive(e), const SizedBox(height: 8), _impresora()]),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: centro),
            if (e.conTransito) ...[const SizedBox(height: 8), SizedBox(height: 164, child: _radio(e))],
          ]),
        ),
      ]),
    );
  }

  Widget _angosto(EjercicioPlanesVfr e) => ListView(padding: const EdgeInsets.fromLTRB(8, 0, 8, 24), children: [
        _reloj(e),
        _llamadas(e),
        if (ventana != _Ventana.cerrada) _planning(e) else _boton('F3 · PLAN VACÍO', key: const Key('abrirVacia'), alPulsar: _abrirVacia),
        const SizedBox(height: 8),
        if (e.conTransito) ...[
          SizedBox(height: 240, child: MapaVfr(e.motor!)),
          const SizedBox(height: 8),
          SizedBox(height: 190, child: _radio(e)),
          const SizedBox(height: 8),
        ],
        _nonActive(e),
        const SizedBox(height: 8),
        _impresora(),
      ]);

  Widget _esperando(EjercicioPlanesVfr e) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.keyboard_alt_outlined, color: Colors.white24, size: 54),
          const SizedBox(height: 10),
          Text(e.terminado ? 'Creó los ${e.planes.length} planes.' : 'Oiga al piloto y pulse F3 para abrir un plan vacío.', style: const TextStyle(color: Colors.white54, fontSize: 15)),
          const SizedBox(height: 12),
          if (!e.terminado) _boton('F3 · PLAN VACÍO', key: const Key('abrirVacia'), alPulsar: _abrirVacia),
        ]),
      );

  Widget _reloj(EjercicioPlanesVfr e) {
    final n = widget.reloj();
    String dos(int v) => v.toString().padLeft(2, '0');
    Widget dato(String t, String v, {Key? key}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: const TextStyle(color: Colors.white54, fontSize: 11)),
          Text(v, key: key, style: _letra.copyWith(fontSize: 16, color: Colors.amberAccent)),
        ]);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: colorTarjetaEj, borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        dato('Hora', '${dos(n.hour)}${dos(n.minute)}'),
        if (e.motor != null) dato('QNH', e.motor!.qnhTexto, key: const Key('qnhPlanes')),
        dato('Planes', '${impresas.length}/${e.planes.length}', key: const Key('cuentaPlanes')),
      ]),
    );
  }

  /// Los pilotos que dieron su plan y todavía no lo tienen creado.
  Widget _llamadas(EjercicioPlanesVfr e) {
    final l = e.pendientes;
    return Container(
      key: const Key('llamadasVfr'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: colorTarjetaEj, borderRadius: BorderRadius.circular(8)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l.isEmpty ? (e.terminado ? 'No quedan planes por crear.' : 'Esperando la próxima llamada…') : 'Planes por crear', style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
        for (final p in l) ...[
          Row(children: [
            Expanded(child: Text('Llamada ${e.planes.indexOf(p) + 1}', style: const TextStyle(color: Colors.white, fontSize: 14))),
            IconButton(
              key: ValueKey('oir_${p.id}'),
              tooltip: 'Volver a oír',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.volume_up, color: colorAcentoEj),
              onPressed: () => oirDe(p.id, p.llamada.$1, p.llamada.$2),
            ),
            IconButton(
              key: ValueKey('leer_${p.id}'),
              tooltip: 'Ver lo que dijo (cuenta como ayuda)',
              visualDensity: VisualDensity.compact,
              icon: Icon(aLaVista.contains(p.id) ? Icons.visibility_off : Icons.visibility, color: Colors.white54),
              onPressed: () => setState(() {
                if (!aLaVista.remove(p.id)) {
                  aLaVista.add(p.id);
                  e.avances[p.id]!.ayuda = true;
                }
              }),
            ),
          ]),
          if (aLaVista.contains(p.id)) Text(p.llamada.$1, style: const TextStyle(color: Colors.white70, fontSize: 13, fontStyle: FontStyle.italic, height: 1.3)),
        ],
      ]),
    );
  }

  Widget _nonActive(EjercicioPlanesVfr e) {
    Widget linea(String t) => Text(t, maxLines: 1, overflow: TextOverflow.clip, softWrap: false, style: _letra);
    return Container(
      key: const Key('nonActiveVfr'),
      decoration: BoxDecoration(color: _fondo, border: Border.all(color: const Color(0xFFD5DADC), width: 2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: const Color(0xFFB9C0C3),
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text('Non Active FPL (${e.ejemplos.length})',
              textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFEEF1F2), fontSize: 15, fontFamily: 'serif', shadows: [Shadow(color: Colors.black45, offset: Offset(1, 1))])),
        ),
        for (final p in e.ejemplos)
          GestureDetector(
            key: ValueKey('ejemplo_${p.id}'),
            onTap: () => _abrirEjemplo(p),
            child: Container(
              margin: const EdgeInsets.fromLTRB(4, 3, 4, 1),
              padding: const EdgeInsets.fromLTRB(10, 4, 8, 4),
              decoration: BoxDecoration(
                color: visto == p ? const Color(0xFF5E6A70) : const Color(0xFF86919A),
                border: Border.all(color: visto == p ? Colors.white : const Color(0xFFCDD3D6), width: visto == p ? 2 : 1),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [linea(p.id), const Spacer(), linea(p.rfl)]),
                Padding(padding: const EdgeInsets.only(left: 12, top: 2), child: linea('N0150 V ${p.adep} ${p.ades}')),
              ]),
            ),
          ),
        const SizedBox(height: 4),
      ]),
    );
  }

  Widget _boton(String b, {Key? key, VoidCallback? alPulsar, bool activo = false}) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 0, 6, 6),
        child: Material(
          key: key,
          color: activo ? Colors.amberAccent : (alPulsar != null ? const Color(0xFFDDE2E4) : const Color(0xFF8C979B)),
          shape: Border.all(color: const Color(0xFFDDE2E4)),
          child: InkWell(
            canRequestFocus: false,
            onTap: alPulsar,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
              child: Text(b,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: alPulsar != null || activo ? const Color(0xFF10181B) : const Color(0xFF5A6569), fontFamily: 'monospace', fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          ),
        ),
      );

  static final _mayusculas = TextInputFormatter.withFunction((_, v) => v.copyWith(text: v.text.toUpperCase()));

  Widget _marco(String etiqueta, double? ancho, Widget hijo, {bool viva = false, bool mala = false, double alto = 26}) => Padding(
        padding: EdgeInsets.fromLTRB(0, 2, ancho == null ? 0 : 8, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(etiqueta, style: _etiqueta),
          Container(
            width: ancho ?? double.infinity,
            constraints: BoxConstraints(minHeight: alto),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            alignment: ancho == null ? Alignment.topLeft : Alignment.centerLeft,
            decoration: BoxDecoration(
              color: viva ? const Color(0xFF5E6A70) : Colors.transparent,
              border: Border.all(color: mala ? _malo : _borde, width: mala ? 2.4 : 1.4),
            ),
            child: hijo,
          ),
        ]),
      );

  /// Casilla fija: las que no se llenan en un plan visual.
  Widget _caja(String etiqueta, String valor, double ancho, {Key? key}) => _marco(etiqueta, ancho, Text(valor, key: key, maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: _letra));

  Widget _casilla(CasillaVfr c, String etiqueta, double? ancho, {double alto = 26, int? largo}) {
    if (ventana != _Ventana.creando) {
      final p = visto;
      final v = p == null ? '' : (ventana == _Ventana.creado ? campos[c]!.text : p.valor(c));
      return _marco(etiqueta, ancho, Text(v, key: ValueKey('texto_${c.name}'), maxLines: ancho == null ? null : 1, softWrap: ancho == null, overflow: TextOverflow.clip, style: _letra), alto: alto);
    }
    return _marco(
      etiqueta,
      ancho,
      TextField(
        key: ValueKey('casilla_${c.name}'),
        controller: campos[c],
        focusNode: focos[c],
        maxLines: ancho == null ? null : 1,
        textInputAction: TextInputAction.done,
        textCapitalization: TextCapitalization.characters,
        autocorrect: false,
        enableSuggestions: false,
        inputFormatters: [_mayusculas, if (largo != null) LengthLimitingTextInputFormatter(largo)],
        onEditingComplete: () {}, // Enter no quita el foco
        onSubmitted: (_) => _enter(),
        style: _letra.copyWith(color: Colors.amberAccent),
        cursorColor: Colors.amberAccent,
        decoration: const InputDecoration(isCollapsed: true, border: InputBorder.none),
      ),
      viva: true,
      mala: revision?.faltan.any((k) => k.casilla == c) ?? false,
      alto: alto,
    );
  }

  Widget _planning(EjercicioPlanesVfr e, {void Function(Offset)? alMover}) {
    final creando = ventana == _Ventana.creando;
    final faltan = revision?.faltan ?? const <ParteVfr>[];
    final titulo = Container(
      color: const Color(0xFF1E63C8),
      padding: const EdgeInsets.only(left: 40),
      child: Row(children: [
        const Expanded(child: Text('Planning Window', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 17, fontFamily: 'serif'))),
        IconButton(
          key: const Key('cerrarPlanning'),
          tooltip: 'Cerrar (Esc)',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.close, color: Colors.white, size: 20),
          onPressed: _cerrar,
        ),
      ]),
    );
    return Material(
      key: const Key('planningVfr'),
      color: _fondo,
      shape: Border.all(color: const Color(0xFFD5DADC), width: 2),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        alMover == null ? titulo : GestureDetector(onPanUpdate: (d) => alMover(d.delta), child: MouseRegion(cursor: SystemMouseCursors.move, child: titulo)),
        Flexible(
          child: Scrollbar(
            controller: barraPlanning,
            thumbVisibility: true, // que se note que hay más campos abajo
            child: SingleChildScrollView(
              controller: barraPlanning,
              padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(children: [
                  for (final b in ['CREATE', 'EDIT', 'TERM', 'ESTIM', 'RESET', 'VALID', 'COPY', 'SPLIT', 'FIND', 'F RPL', 'STEREO', 'PREV', 'NEXT'])
                    b == 'CREATE' ? _boton(b, key: const Key('fplCreate'), alPulsar: e.terminado ? null : _crear, activo: creando) : _boton(b),
                ]),
                Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
                  _caja('ORIG', 'FPL', 44),
                  _casilla(CasillaVfr.callsign, 'CALLSIGN', 100, largo: 8),
                  _caja('SSR', creando ? '' : (visto?.ssr ?? ''), 54, key: const Key('ssrVfr')),
                  _casilla(CasillaVfr.fr, 'FR', 26, largo: 1),
                  _casilla(CasillaVfr.ft, 'FT', 26, largo: 1),
                  _caja('NR', '', 32),
                  _casilla(CasillaVfr.type, 'TYPE', 62, largo: 4),
                  _casilla(CasillaVfr.wtc, 'WTC', 28, largo: 1),
                ]),
                _caja('COMMS/APP/NAV EQUIP', '', 380),
                _caja('SURV EQUIP', '', 180),
                Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
                  // Con el nombre de un helipuerto la casilla crece para verlo entero.
                  ListenableBuilder(
                    listenable: campos[CasillaVfr.adep]!,
                    builder: (_, _) {
                      final v = ventana == _Ventana.ejemplo ? (visto?.adep ?? '') : campos[CasillaVfr.adep]!.text;
                      return _casilla(CasillaVfr.adep, 'ADEP', (v.length * 9.0 + 20).clamp(56, 260));
                    },
                  ),
                  _caja('EOBT', '', 48),
                  _caja('ETD', '', 60),
                  _caja('ATD', '', 48),
                  _casilla(CasillaVfr.ades, 'ADES', 56),
                  _caja('EET', '', 48),
                  _caja('ALTN', '', 52),
                  _casilla(CasillaVfr.tas, 'TAS', 62, largo: 5),
                  _casilla(CasillaVfr.rfl, 'RFL', 42, largo: 4),
                ]),
                Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
                  _caja('SID', '', 80),
                  _caja('DRW', '', 34),
                  _caja('GND-DEP', '', 110),
                  _caja('DSEQ', '', 30),
                  _caja('EOBT', '', 48),
                ]),
                Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
                  _caja('STAR', '', 80),
                  _caja('ARW', '', 34),
                  _caja('GND-ARR', '', 110),
                  _caja('ASEQ', '', 30),
                  _caja('ETA', '', 48),
                ]),
                _casilla(CasillaVfr.ruta, 'ROUTE', null, alto: 52),
                _casilla(CasillaVfr.otra, 'OTHER INFORMATION', null, alto: 52),
                _marco('SUPPLEMENTARY INFORMATION', null, const Text('', style: _letra), alto: 36),
                Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
                  _caja('BPN', '', 50),
                  _caja('ETB', '', 44),
                  _caja('EFL', '', 38),
                  _caja('CFL', '', 38),
                  _caja('BPX', '', 60),
                  _caja('ETX', '', 48),
                  _caja('XFL', '', 38),
                  _caja('COORD/LAM', '', 90),
                ]),
                Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
                  _caja('SECTORS', '', 80),
                  _caja('STATUS', '', 90),
                  _caja('U-FIR', '', 44),
                  _caja('D-FIR', '', 44),
                  _caja('COORD', '', 90),
                  _caja('OP TEXT', '', 90),
                  _caja('FMT', 'NEW', 40),
                ]),
              ]),
            ),
          ),
        ),
        // Fuera de lo que se desliza: los avisos y ENTER siempre a la vista.
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 6),
            if (mensaje.isNotEmpty) Text(mensaje, key: const Key('mensajeVfr'), style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700)),
            if (faltan.isNotEmpty && creando)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 130),
                child: SingleChildScrollView(
                  child: Text.rich(
                    key: const Key('faltanVfr'),
                    TextSpan(children: [
                      for (final (i, k) in faltan.indexed) ...[
                        TextSpan(text: '${i == 0 ? '' : '\n'}${k.nombre}: ', style: const TextStyle(color: Color(0xFFFFE082), fontWeight: FontWeight.w700)),
                        TextSpan(text: revision!.motivos[k]),
                      ],
                    ]),
                    style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.35),
                  ),
                ),
              ),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (creando) _boton('ENTER', key: const Key('enterVfr'), alPulsar: revisando ? null : _enter),
              if (!creando) _boton('CERRAR', key: const Key('cerrarVfr'), alPulsar: _cerrar),
            ]),
          ]),
        ),
      ]),
    );
  }

  /// Hablar con los aviones del mapa y lo que se va oyendo.
  Widget _radio(EjercicioPlanesVfr e) {
    final enCurso = hablando || voz.transcribiendo;
    // La llamada con el plan se oye; leerla aquí sería la respuesta.
    String texto(Transmision t) => e.plan(t.quien)?.llamada.$1 == t.texto ? 'llamó con su plan de vuelo (vuelva a oírlo en «Planes por crear»).' : t.texto;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: colorTarjetaEj, borderRadius: BorderRadius.circular(8)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(
          child: Listener(
            onPointerDown: (_) => pttAbajo(),
            onPointerUp: (_) => pttArriba(),
            onPointerCancel: (_) => pttArriba(),
            child: Container(
              key: const Key('botonHablar'),
              width: 64,
              height: 64,
              decoration:
                  BoxDecoration(shape: BoxShape.circle, color: enCurso ? const Color(0xFFE53935) : colorAcentoEj.withValues(alpha: 0.25), border: Border.all(color: Colors.white24, width: 2)),
              child: Icon(enCurso ? Icons.mic : Icons.mic_none, color: Colors.white, size: 30),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: ListView(reverse: true, key: const Key('registroVfr'), padding: EdgeInsets.zero, children: [
                for (final t in registro.reversed)
                  Text.rich(
                    TextSpan(children: [
                      if (!t.sistema) TextSpan(text: '${t.quien}: ', style: TextStyle(color: t.controlador ? colorAcentoEj : const Color(0xFFF48FB1), fontWeight: FontWeight.w700)),
                      TextSpan(text: texto(t)),
                    ]),
                    style: TextStyle(color: t.sistema ? const Color(0xFFFFD54F) : Colors.white, fontSize: 13, height: 1.35),
                  ),
              ]),
            ),
            const SizedBox(height: 4),
            Text(
              hablando
                  ? (voz.parcial.isEmpty ? 'Escuchando…' : '«${voz.parcial}»')
                  : interpretando
                      ? 'Haiku está leyendo lo que se oyó…'
                      : aviso.isNotEmpty
                          ? aviso
                          : 'Mantenga la barra para hablar (Ctrl + barra si está escribiendo).',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 4),
            TextField(
              key: const Key('escribirVfr'),
              controller: escrito,
              focusNode: focoEscrito,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                hintText: 'O escríbalo aquí y pulse Enter',
                hintStyle: TextStyle(color: Colors.white30),
                border: OutlineInputBorder(),
              ),
              onSubmitted: (t) {
                if (t.trim().isNotEmpty && puedeHablar) alOir(t.trim());
              },
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _impresora() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (impresas.isNotEmpty) const Text('Tiras impresas', style: TextStyle(color: Colors.white54, fontSize: 12.5)),
        const SizedBox(height: 4),
        for (final p in impresas) _tira(p),
      ]);

  /// Tira rosa de VFR, como las del panel del simulador.
  Widget _tira(PlanVfr p) {
    Widget t(String s, {double tam = 12}) =>
        Text(s, maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: TextStyle(color: const Color(0xFF111111), fontFamily: 'monospace', fontWeight: FontWeight.w700, fontSize: tam, height: 1.3));
    return Container(
      key: ValueKey('tira_${p.id}'),
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(color: const Color(0xFFF8BBD0), borderRadius: BorderRadius.circular(2)),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [t(p.id, tam: 16), t('${p.tipo.codigo} L  V G')])),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [t(p.adep), t('${p.ades}  ${p.ruta}', tam: 11)])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [t(p.ssr), t(p.rfl)]),
      ]),
    );
  }

  // --------------------------------------------------------- Inicio y resumen

  Widget _parrafo(String titulo, String texto) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: '$titulo ', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            TextSpan(text: texto),
          ]),
          style: const TextStyle(color: Colors.white70, height: 1.4),
        ),
      );

  Widget _inicio() => cajaEj(hijos: [
        const Text('Planes de vuelo visuales', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        const Text(
          'Un piloto llama y da su plan por la radio. Pulse F3 para abrir la Planning Window vacía (o abra uno de Non Active FPL y pulse CREATE), llene las casillas y pulse Enter. '
          'Si todo está bien, el sistema le pone el SSR y sale la tira. Son $planesPorRonda planes.',
          style: TextStyle(color: Colors.white70, height: 1.4),
        ),
        const SizedBox(height: 16),
        const Text('Modo', style: TextStyle(color: Colors.white54, fontSize: 12)),
        const SizedBox(height: 6),
        SegmentedButton<bool>(
          key: const Key('modoPlanesVfr'),
          segments: const [
            ButtonSegment(value: false, label: Text('Solo crear las tiras')),
            ButtonSegment(value: true, label: Text('Con información de tránsito')),
          ],
          selected: {conTransito},
          onSelectionChanged: (s) => setState(() => conTransito = s.first),
          showSelectedIcon: false,
        ),
        const SizedBox(height: 8),
        Text(
          conTransito
              ? 'En el mapa hay siempre dos aviones que vienen de frente. Contésteles con el QNH, que notifiquen 3 millas y por dónde prevén cruzar, y deles la información de tránsito antes de que se crucen: '
                  '«HI1097, tránsito Bravo 407, 10 millas al este de la estación, manteniendo 1500 pies, sentido opuesto». Mientras tanto llaman otros con su plan.'
              : 'Sin mapa: los pilotos llaman uno por uno. Al cerrar la ventana de un plan creado, llama el siguiente.',
          style: const TextStyle(color: Colors.white70, height: 1.4),
        ),
        const SizedBox(height: 14),
        const Text('Cómo se llena', style: TextStyle(color: Colors.white54, fontSize: 12)),
        _parrafo('FR, FT, WTC y TAS.', 'Siempre V, G, L y N0150.'),
        _parrafo('RFL.', 'La altitud en tres cifras: 1500 pies es 015.'),
        _parrafo('ADEP.', 'Las cuatro letras del aeropuerto (MDSD, MDJB, MDLR, MDPC) o el nombre del helipuerto de donde sale.'),
        _parrafo('ADES.', 'Las cuatro letras del aeropuerto. Si va a un helipuerto, ZZZZ y su nombre en OTHER INFORMATION.'),
        _parrafo('ROUTE.', 'El Higüero: CDO DHG. La Romana: CDO LRN. Punta Cana: CDO LRN PNA. Los helipuertos, igual que el aeropuerto que tienen al lado.'),
        _parrafo('OTHER INFORMATION.', 'Nombre y apellido del capitán, P/ y las personas, F/ y las horas de combustible. «Más 4» son cinco personas: P/5.'),
        _parrafo('SSR.', 'No se llena: lo asigna el sistema.'),
        if (conTransito) ...[const SizedBox(height: 14), selectorMotor()],
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const Key('empezarPlanesVfr'),
            onPressed: _empezar,
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Empezar', style: TextStyle(fontSize: 17)),
          ),
        ),
      ]);

  Widget _fila(bool bien, String id, String texto, String nota) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Icon(bien ? Icons.check_circle : Icons.cancel, color: bien ? colorBienEj : colorMalEj, size: 20),
          const SizedBox(width: 8),
          SizedBox(width: 80, child: Text(id, style: const TextStyle(color: Colors.white, fontFamily: 'monospace', fontWeight: FontWeight.w700))),
          Expanded(child: Text(texto, style: const TextStyle(color: Colors.white70))),
          Text(nota, style: const TextStyle(color: Colors.white54, fontSize: 13)),
        ]),
      );

  Widget _resumen(EjercicioPlanesVfr e) {
    final bien = e.avances.values.where((a) => a.limpio).length;
    return cajaEj(hijos: [
      Text('$bien de ${e.planes.length} planes bien al primer intento', key: const Key('resumenPlanesVfr'), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      for (final p in e.planes)
        () {
          final a = e.avances[p.id]!;
          return _fila(
            a.limpio,
            p.id,
            '${p.adep} – ${p.hacia.helipuerto ? 'ZZZZ (${p.hacia.nombre})' : p.ades}',
            !a.creado ? 'sin crear' : [if (a.ayuda) 'leyó la llamada', if (a.faltas > 0) '${a.faltas} ${a.faltas == 1 ? 'fallo' : 'fallos'}'].join(', '),
          );
        }(),
      if (e.conTransito) ...[
        const SizedBox(height: 16),
        Text(
          e.encuentros.isEmpty ? 'Ningún avión llegó a cruzarse con otro.' : 'Información de tránsito: ${e.encuentros.where((x) => x.bien).length} de ${e.encuentros.length} completas antes de cruzarse',
          key: const Key('resumenTransito'),
          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        for (final x in e.encuentros) _fila(x.bien, x.avion, 'sobre ${x.otro}', x.info == null ? 'no se le dio' : (x.bien ? '' : '${x.info!.buenas} de 4 partes')),
      ],
      const SizedBox(height: 16),
      Wrap(spacing: 10, runSpacing: 8, children: [
        FilledButton.icon(onPressed: _empezar, icon: const Icon(Icons.replay), label: const Text('Otra ronda (planes nuevos)')),
        OutlinedButton(onPressed: () => setState(() => ej = null), child: const Text('Cambiar de modo')),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Volver al menú')),
      ]),
    ]);
  }
}
