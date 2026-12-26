// Ejercicio «Errores en planes de vuelo»: a la izquierda la ventana Non Active
// FPL con los planes que no imprimen, en el centro la Planning Window y, al
// corregirlos, las tirillas que van saliendo de la impresora.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../juego/torre/errores_fpl.dart';
import '../../juego/torre/motor_torre.dart' show Sonido;
import '../../services/voz_torre.dart';
import 'voz_ejercicio.dart' show colorAcentoEj, colorBienEj, colorFondoEj, colorMalEj, colorTarjetaEj;

const _fondo = Color(0xFF7D888C);
const _tarjeta = Color(0xFF86919A);
const _barra = Color(0xFFB9C0C3);
const _borde = Color(0xFFE3E7E9);
const _etiqueta = TextStyle(color: Color(0xFF1E272B), fontFamily: 'monospace', fontSize: 12, fontWeight: FontWeight.w700);
const _letra = TextStyle(color: Colors.white, fontFamily: 'monospace', fontWeight: FontWeight.w700, fontSize: 13, letterSpacing: 1);

enum _Modo { ver, editar, copiar }

/// Cómo va cada plan.
class _Avance {
  String etd = ''; // con hora = ya se imprimió
  int faltas = 0;
  bool ayuda = false;
  bool get impresa => etd.isNotEmpty;
  bool get limpio => impresa && faltas == 0 && !ayuda;
}

class ErroresFplScreen extends StatefulWidget {
  final VozTorre? voz;
  final int? semilla; // pruebas
  final DateTime Function() reloj;
  const ErroresFplScreen({super.key, this.voz, this.semilla, this.reloj = DateTime.now});

  @override
  State<ErroresFplScreen> createState() => _ErroresFplScreenState();
}

class _ErroresFplScreenState extends State<ErroresFplScreen> {
  List<PlanConError> ronda = [];
  final Map<String, _Avance> avances = {};
  final List<String> impresas = []; // la última que salió, primero
  String? elegido;
  _Modo modo = _Modo.ver;
  bool verResumen = false;
  String aviso = '';
  bool avisoMalo = false;
  late DateTime desde; // cuando se pulsó EDIT o COPY
  Timer? _tic;
  final Map<String, GlobalKey> _clavesTirilla = {};

  final callsign = TextEditingController(), etd = TextEditingController(), ruta = TextEditingController(), otra = TextEditingController();
  final focoCallsign = FocusNode(), focoEtd = FocusNode();

  PlanConError? get plan => ronda.where((p) => p.id == elegido).firstOrNull;
  List<PlanConError> get pendientes => [for (final p in ronda) if (!avances[p.id]!.impresa) p];

  @override
  void initState() {
    super.initState();
    desde = widget.reloj();
    _tic = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tic?.cancel();
    for (final c in [callsign, etd, ruta, otra]) {
      c.dispose();
    }
    focoCallsign.dispose();
    focoEtd.dispose();
    super.dispose();
  }

  void _empezar() => setState(() {
        ronda = nuevaRondaErroresFpl(hoy: widget.reloj(), azar: widget.semilla == null ? null : Random(widget.semilla));
        avances
          ..clear()
          ..addAll({for (final p in ronda) p.id: _Avance()});
        impresas.clear();
        _clavesTirilla.clear();
        elegido = null;
        verResumen = false;
        modo = _Modo.ver;
        aviso = '';
      });

  void _decir(String t, {bool malo = false}) {
    aviso = t;
    avisoMalo = malo;
  }

  /// Vuelve a poner en las casillas lo que trae el plan.
  void _cargar(PlanConError p) {
    modo = _Modo.ver;
    callsign.text = p.id;
    etd.text = '';
    ruta.text = p.rutaInicial;
    otra.text = p.otraInicial;
  }

  void _elegir(String id) => setState(() {
        elegido = id;
        _cargar(plan!);
        _decir('Revise ROUTE y el DOF. EDIT para corregir, COPY si la tirilla se trabó.');
      });

  void _editar() => setState(() {
        if (modo == _Modo.copiar) callsign.text = plan!.id;
        modo = _Modo.editar;
        desde = widget.reloj();
        _decir('Ponga la ETD (hora actual + 30 minutos o más), corrija lo que esté mal y pulse Enter.');
        WidgetsBinding.instance.addPostFrameCallback((_) => focoEtd.requestFocus());
      });

  void _copiar() => setState(() {
        modo = _Modo.copiar;
        desde = widget.reloj();
        callsign.clear();
        _decir('Escriba de nuevo el CALLSIGN y pulse Enter.');
        WidgetsBinding.instance.addPostFrameCallback((_) => focoCallsign.requestFocus());
      });

  void _enter() {
    final p = plan;
    if (p == null || modo == _Modo.ver) return;
    final r = revisarFpl(p, callsign: callsign.text, etd: etd.text, ruta: ruta.text, otra: otra.text, copia: modo == _Modo.copiar, ahora: desde);
    final a = avances[p.id]!;
    setState(() {
      if (r.impresa) {
        a.etd = r.etd;
        impresas.insert(0, p.id);
        modo = _Modo.ver;
        _decir('Tirilla impresa, SSR ${p.ssr}. ${p.explicacion}');
      } else {
        if (r.falta) a.faltas++;
        _decir(r.aviso, malo: true);
        final foco = modo == _Modo.copiar ? focoCallsign : focoEtd;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) foco.requestFocus();
        });
      }
    });
    if (r.impresa) {
      FocusManager.instance.primaryFocus?.unfocus();
      widget.voz?.sonar(Sonido.impresora);
      // Que se vea salir la tirilla aunque la ventana no quepa entera.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _clavesTirilla[p.id]?.currentContext;
        if (c != null) Scrollable.ensureVisible(c, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd, duration: const Duration(milliseconds: 300));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget cuerpo;
    if (ronda.isEmpty || verResumen) {
      cuerpo = SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: ronda.isEmpty ? _inicio() : _resumen())),
      );
    } else {
      cuerpo = LayoutBuilder(builder: (_, c) => c.maxWidth >= 900 ? _ancho() : _angosto());
    }
    return Scaffold(
      backgroundColor: colorFondoEj,
      appBar: AppBar(backgroundColor: colorFondoEj, foregroundColor: Colors.white, title: const Text('Errores en planes de vuelo')),
      body: cuerpo,
    );
  }

  Widget _ancho() => Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 290,
            child: Column(children: [
              _reloj(),
              Expanded(child: _nonActive()),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_planning(), const SizedBox(height: 10), _impresora()]),
                ),
              ),
            ),
          ),
        ]),
      );

  Widget _angosto() => SingleChildScrollView(padding: const EdgeInsets.fromLTRB(8, 0, 8, 24), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _reloj(),
        SizedBox(height: 210, child: _nonActive()),
        const SizedBox(height: 8),
        _planning(),
        const SizedBox(height: 8),
        _impresora(),
      ]));

  // ------------------------------------------------------------------ Partes

  static const _meses = ['ENE', 'FEB', 'MAR', 'ABR', 'MAY', 'JUN', 'JUL', 'AGO', 'SEP', 'OCT', 'NOV', 'DIC'];

  Widget _reloj() {
    final n = widget.reloj();
    String dos(int v) => v.toString().padLeft(2, '0');
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: colorTarjetaEj, borderRadius: BorderRadius.circular(8)),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Hora actual', style: TextStyle(color: Colors.white54, fontSize: 11)),
          Text('${dos(n.hour)}${dos(n.minute)}:${dos(n.second)}', key: const Key('relojFpl'), maxLines: 1, softWrap: false, style: _letra.copyWith(fontSize: 19, color: Colors.amberAccent)),
        ])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          const Text('Hoy', style: TextStyle(color: Colors.white54, fontSize: 11)),
          Text('${n.day} ${_meses[n.month - 1]} ${n.year}', key: const Key('hoyFpl'), style: _letra.copyWith(fontSize: 15)),
        ]),
      ]),
    );
  }

  Widget _ventana(String titulo, Widget hijo, {Key? key, bool llenar = false}) {
    final dentro = Padding(padding: const EdgeInsets.all(4), child: hijo);
    return Container(
      key: key,
      decoration: BoxDecoration(color: _fondo, border: Border.all(color: const Color(0xFFD5DADC), width: 2)),
      child: Column(mainAxisSize: llenar ? MainAxisSize.max : MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: _barra,
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text(titulo, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFEEF1F2), fontSize: 15, fontFamily: 'serif', shadows: [Shadow(color: Colors.black45, offset: Offset(1, 1))])),
        ),
        llenar ? Expanded(child: dentro) : dentro,
      ]),
    );
  }

  Widget _nonActive() {
    final l = pendientes;
    return _ventana(
      'Non Active FPL (${l.length})',
      key: const Key('nonActiveErrores'),
      llenar: true,
      l.isEmpty
          ? Center(child: Text('Sin planes pendientes', style: _letra.copyWith(color: Colors.white70)))
          : ListView(padding: EdgeInsets.zero, children: [for (final p in l) _tarjetaFpl(p)]),
    );
  }

  Widget _tarjetaFpl(PlanConError p) {
    final sel = p.id == elegido;
    Widget linea(String t) => Text(t, maxLines: 1, overflow: TextOverflow.clip, style: _letra);
    return GestureDetector(
      key: ValueKey('plan_${p.id}'),
      onTap: () => _elegir(p.id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 3),
        padding: const EdgeInsets.fromLTRB(10, 5, 8, 5),
        decoration: BoxDecoration(color: sel ? const Color(0xFF5E6A70) : _tarjeta, border: Border.all(color: sel ? Colors.white : const Color(0xFFCDD3D6), width: sel ? 2 : 1)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [linea(p.id), const Spacer(), linea(p.eet)]),
          Padding(padding: const EdgeInsets.only(left: 26, top: 2), child: linea('${p.tas.padRight(5)}  I  MDSD  ${p.destino}  W')),
          Padding(padding: const EdgeInsets.only(left: 12, top: 2), child: linea('${p.tipo.padRight(4)}  ${p.wtc} R S  ----  ----')),
        ]),
      ),
    );
  }

  static final _mayusculas = TextInputFormatter.withFunction((_, v) => v.copyWith(text: v.text.toUpperCase()));

  Widget _marco(String etiqueta, double? ancho, Widget hijo, {bool viva = false, double alto = 26}) => Padding(
        padding: EdgeInsets.fromLTRB(0, 2, ancho == null ? 0 : 8, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (etiqueta.isNotEmpty) Text(etiqueta, style: _etiqueta),
          Container(
            width: ancho ?? double.infinity,
            constraints: BoxConstraints(minHeight: alto),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            alignment: ancho == null ? Alignment.topLeft : Alignment.centerLeft,
            decoration: BoxDecoration(
              color: viva ? const Color(0xFF5E6A70) : Colors.transparent,
              border: Border.all(color: viva ? Colors.amberAccent : _borde, width: viva ? 2 : 1.4),
            ),
            child: hijo,
          ),
        ]),
      );

  Widget _caja(String etiqueta, String valor, double ancho, {Key? key}) =>
      _marco(etiqueta, ancho, Text(valor, key: key, maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: _letra));

  /// Casilla que se escribe con EDIT o COPY. Enter siempre envía el plan,
  /// también en las de varias líneas.
  Widget _campo(String etiqueta, TextEditingController c, {required Key key, double? ancho, FocusNode? foco, bool hora = false, double alto = 26}) => _marco(
        etiqueta,
        ancho,
        TextField(
          key: key,
          controller: c,
          focusNode: foco,
          maxLines: ancho == null ? null : 1,
          keyboardType: hora ? TextInputType.number : TextInputType.text,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          enableSuggestions: false,
          inputFormatters: hora ? [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)] : [_mayusculas],
          onSubmitted: (_) => _enter(),
          style: _letra.copyWith(color: Colors.amberAccent),
          cursorColor: Colors.amberAccent,
          decoration: InputDecoration(isCollapsed: true, border: InputBorder.none, hintText: hora ? 'HHMM' : null, hintStyle: const TextStyle(color: Colors.white38, fontSize: 12)),
        ),
        viva: true,
        alto: alto,
      );

  Widget _boton(String b, {Key? key, VoidCallback? alPulsar, bool activo = false}) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 0, 6, 6),
        child: Material(
          key: key,
          color: activo ? Colors.amberAccent : (alPulsar != null ? const Color(0xFFDDE2E4) : const Color(0xFF8C979B)),
          shape: Border.all(color: const Color(0xFFDDE2E4)),
          child: InkWell(
            onTap: alPulsar,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text(b, style: TextStyle(color: alPulsar != null || activo ? const Color(0xFF10181B) : const Color(0xFF5A6569), fontFamily: 'monospace', fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          ),
        ),
      );

  Widget _planning() {
    final p = plan;
    final a = p == null ? null : avances[p.id]!;
    final lista = a?.impresa ?? false;
    final abierta = p != null && !lista;
    final editando = modo != _Modo.ver;
    String v(String s) => p == null ? '' : s;
    final salida = lista ? a!.etd : '';
    final eobt = lista ? sumarHora(salida, -10) : '';
    return Container(
      key: const Key('planningErrores'),
      decoration: BoxDecoration(color: _fondo, border: Border.all(color: const Color(0xFFD5DADC), width: 2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: const Color(0xFF1E63C8),
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: const Text('Planning Window', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 17, fontFamily: 'serif')),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(children: [
              for (final b in ['CREATE', 'EDIT', 'TERM', 'ESTIM', 'RESET', 'VALID', 'COPY', 'SPLIT', 'FIND', 'F RPL', 'STEREO', 'PREV', 'NEXT'])
                switch (b) {
                  'EDIT' => _boton(b, key: const Key('fplEdit'), alPulsar: abierta ? _editar : null, activo: modo == _Modo.editar),
                  'COPY' => _boton(b, key: const Key('fplCopy'), alPulsar: abierta ? _copiar : null, activo: modo == _Modo.copiar),
                  'RESET' => _boton(b, key: const Key('fplReset'), alPulsar: abierta ? () => _elegir(p.id) : null),
                  _ => _boton(b),
                },
            ]),
            Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
              _caja('ORIG', v('FPL'), 44),
              if (modo == _Modo.copiar) _campo('CALLSIGN', callsign, key: const Key('fplCallsign'), ancho: 100, foco: focoCallsign) else _caja('CALLSIGN', v(p?.id ?? ''), 100),
              _caja('SSR', lista ? p!.ssr : '', 54, key: const Key('fplSsr')),
              _caja('FR', v('I'), 24),
              _caja('FT', v('S'), 24),
              _caja('NR', v('01'), 32),
              _caja('TYPE', p?.tipo ?? '', 56),
              _caja('WTC', p?.wtc ?? '', 26),
            ]),
            _caja('COMMS/APP/NAV EQUIP', v(equipoComFpl), 300),
            _caja('SURV EQUIP', v(equipoVigilanciaFpl), 180),
            Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
              _caja('ADEP', v('MDSD'), 52),
              _caja('EOBT', eobt, 52),
              if (editando) _campo('ETD', etd, key: const Key('fplEtd'), ancho: 60, foco: focoEtd, hora: true) else _caja('ETD', salida, 60),
              _caja('ATD', '', 48),
              _caja('ADES', p?.destino ?? '', 52),
              _caja('EET', p?.eet ?? '', 52),
              _caja('ALTN', '', 52),
              _caja('TAS', p?.tas ?? '', 62),
              _caja('RFL', p?.rfl ?? '', 42),
            ]),
            Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
              _caja('SID', lista ? p!.sid : '', 84),
              _caja('DRW', v('36'), 34),
              _caja('GND-DEP', v('PENDING'), 110),
              _caja('DSEQ', '', 30),
              _caja('ETA', lista ? sumarHora(salida, int.parse(p!.eet.substring(0, 2)) * 60 + int.parse(p.eet.substring(2))) : '', 52),
            ]),
            if (editando)
              _campo('ROUTE', ruta, key: const Key('fplRuta'), alto: 48)
            else
              _marco('ROUTE', null, Text(lista ? p!.rutaTirilla : (p?.rutaInicial ?? ''), key: const Key('fplRutaTexto'), style: _letra), alto: 48),
            if (editando)
              _campo('OTHER INFORMATION', otra, key: const Key('fplOtra'), alto: 64)
            else
              _marco('OTHER INFORMATION', null, Text(p == null ? '' : (lista ? p.otraInfo(p.dia) : p.otraInicial), key: const Key('fplOtraTexto'), style: _letra), alto: 64),
            _marco('SUPPLEMENTARY INFORMATION', null, const Text('', style: _letra)),
            Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
              _caja('BPX', p?.fijo ?? '', 64),
              _caja('ETX', '', 48),
              _caja('SECTORS', '', 80),
              _caja('STATUS', p == null ? '' : (lista ? 'ACTIVE' : 'INACTIVE'), 92, key: const Key('fplStatus')),
              _caja('FMT', v('NEW'), 40),
            ]),
            const SizedBox(height: 6),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Text(
                  p == null ? 'Elija un plan de la lista Non Active FPL.' : aviso,
                  key: const Key('fplAviso'),
                  style: TextStyle(color: avisoMalo && p != null ? const Color(0xFFFFE082) : Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.3),
                ),
              ),
              const SizedBox(width: 8),
              if (abierta)
                _boton('¿QUÉ TIENE?', key: const Key('fplAyuda'), alPulsar: () => setState(() {
                      avances[p.id]!.ayuda = true;
                      _decir(p.explicacion);
                    })),
              if (abierta) _boton('ENTER', key: const Key('fplEnter'), alPulsar: editando ? _enter : null),
              if (pendientes.isEmpty) _boton('VER RESULTADO', key: const Key('fplVerResultado'), alPulsar: () => setState(() => verResumen = true)),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _impresora() => Column(key: const Key('impresoraFpl'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(impresas.isEmpty ? 'Aquí salen las tirillas impresas.' : 'Tirillas impresas: ${impresas.length} de ${ronda.length}', style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
        const SizedBox(height: 6),
        for (final id in impresas)
          SizedBox(
            key: _clavesTirilla.putIfAbsent(id, GlobalKey.new),
            height: 71,
            child: KeyedSubtree(key: ValueKey('impresa_$id'), child: _saliendo(id)),
          ),
      ]);

  /// La tirilla saliendo de la impresora, de izquierda a derecha.
  Widget _saliendo(String id) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 1100),
        builder: (_, x, hijo) => ClipRect(clipper: _Corte(x), child: hijo),
        child: _tirilla(ronda.firstWhere((p) => p.id == id)),
      );

  /// Tirilla de salida con el formato de las reales.
  Widget _tirilla(PlanConError p) {
    const tinta = Color(0xFF111111);
    Widget t(String s, {double tam = 11.5, int lineas = 1}) =>
        Text(s, maxLines: lineas, overflow: TextOverflow.clip, softWrap: lineas > 1, style: TextStyle(color: tinta, fontFamily: 'monospace', fontWeight: FontWeight.w600, fontSize: tam, height: 1.25));
    Widget col(int flex, List<Widget> hijos, {bool linea = true}) => Expanded(
          flex: flex,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            decoration: linea ? const BoxDecoration(border: Border(left: BorderSide(color: Colors.black54))) : null,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: hijos),
          ),
        );
    return Container(
      height: 66,
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      decoration: BoxDecoration(color: const Color(0xFFF7F7F4), borderRadius: BorderRadius.circular(2)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        col(17, linea: false, [
          Container(color: tinta, padding: const EdgeInsets.symmetric(horizontal: 3), child: const Text('DEP', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700))),
          const SizedBox(height: 5),
          FittedBox(fit: BoxFit.scaleDown, child: t(p.id, tam: 16)),
        ]),
        col(12, [t(avances[p.id]!.etd), t('${p.tipo} ${p.wtc}'), t(p.velocidad)]),
        col(11, [t(p.fijo)]),
        col(7, [t(p.rfl)]),
        col(40, [
          Row(children: [Expanded(child: t('MDSD')), t(p.destino)]),
          t(p.rutaTirilla, tam: 10.5, lineas: 2),
        ]),
        col(13, [t(p.matricula), t(p.ssr), t(p.dia)]),
      ]),
    );
  }

  // --------------------------------------------------------- Inicio y resumen

  Widget _cuadro(List<Widget> hijos) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(color: colorTarjetaEj, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: hijos),
      );

  Widget _paso(IconData icono, String titulo, String texto) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icono, color: colorAcentoEj, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: '$titulo ', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              TextSpan(text: texto),
            ]), style: const TextStyle(color: Colors.white70, height: 1.4)),
          ),
        ]),
      );

  Widget _inicio() => _cuadro([
        const Text('Errores en planes de vuelo', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        const Text('Hay diez planes de vuelo en Non Active FPL y ninguno imprime su tirilla. Elíjalos uno por uno, busque el error en la Planning Window y corríjalo. Cuando quede bien, oirá la impresora y saldrá la tirilla con su SSR.',
            style: TextStyle(color: Colors.white70, height: 1.4)),
        _paso(Icons.route, 'Ruta.', 'Hay algo escrito antes de la salida normalizada, por ejemplo «CDO DCT IPSIX». EDIT, ponga la ETD, borre todo lo que está antes de la salida y Enter.'),
        _paso(Icons.event, 'Fecha (DOF).', 'Va en año, mes y día, y debe ser la de hoy. EDIT, ponga la ETD, cambie los dos últimos números y Enter.'),
        _paso(Icons.print_disabled, 'Tirilla trabada.', 'El plan está bien, pero no imprime. COPY, escriba de nuevo el mismo CALLSIGN y Enter.'),
        _paso(Icons.schedule, 'ETD.', 'Siempre al menos 30 minutos después de la hora actual.'),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const Key('empezarErroresFpl'),
            onPressed: _empezar,
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Empezar', style: TextStyle(fontSize: 17)),
          ),
        ),
      ]);

  Widget _resumen() => _cuadro([
        Text('${avances.values.where((a) => a.limpio).length} de ${ronda.length} planes corregidos al primer intento',
            key: const Key('resumenErroresFpl'), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        for (final p in ronda)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Icon(avances[p.id]!.limpio ? Icons.check_circle : Icons.cancel, color: avances[p.id]!.limpio ? colorBienEj : colorMalEj, size: 20),
              const SizedBox(width: 8),
              SizedBox(width: 90, child: Text(p.id, style: const TextStyle(color: Colors.white, fontFamily: 'monospace', fontWeight: FontWeight.w700))),
              Expanded(child: Text(nombreErrorFpl[p.error]!, style: const TextStyle(color: Colors.white70))),
              Text(
                [if (avances[p.id]!.ayuda) 'con ayuda', if (avances[p.id]!.faltas > 0) '${avances[p.id]!.faltas} ${avances[p.id]!.faltas == 1 ? 'fallo' : 'fallos'}'].join(', '),
                style: const TextStyle(color: Colors.white54, fontSize: 13),
              ),
            ]),
          ),
        const SizedBox(height: 16),
        Wrap(spacing: 10, children: [
          FilledButton.icon(onPressed: _empezar, icon: const Icon(Icons.replay), label: const Text('Otra ronda (planes nuevos)')),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Volver al menú')),
        ]),
      ]);
}

/// Deja ver solo la parte de la tirilla que ya salió.
class _Corte extends CustomClipper<Rect> {
  final double parte;
  const _Corte(this.parte);
  @override
  Rect getClip(Size s) => Rect.fromLTWH(0, 0, s.width * parte, s.height);
  @override
  bool shouldReclip(_Corte viejo) => viejo.parte != parte;
}
