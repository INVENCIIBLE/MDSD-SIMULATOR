// Ejercicio «Personal en pista»: el alumno atiende por la radio a Juliet
// Tango, Vigilancia, los tractores y Mantenimiento, marca la pista ocupada,
// los saca cuando viene o sale un avión y lleva sus apuntes en la hoja.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../juego/torre/fraseologia.dart' show inventaVista;
import '../../juego/torre/motor_torre.dart';
import '../../juego/torre/operaciones.dart';
import '../../juego/torre/personal_pista.dart';
import '../../services/voz_torre.dart';
import 'hoja_apuntes.dart';
import 'torre_screen.dart' show MapaPersonal;
import 'voz_ejercicio.dart';

class PersonalPistaScreen extends StatefulWidget {
  final VozTorre voz;
  final Operaciones ops;
  final int? semilla; // pruebas
  const PersonalPistaScreen({super.key, required this.voz, required this.ops, this.semilla});

  @override
  State<PersonalPistaScreen> createState() => _PersonalPistaScreenState();
}

class _PersonalPistaScreenState extends State<PersonalPistaScreen> with VozEjercicio<PersonalPistaScreen> {
  @override
  VozTorre get voz => widget.voz;
  @override
  Operaciones get ops => widget.ops;

  // Elegido en el inicio
  NivelPersonal nivel = NivelPersonal.facil;
  String? pista; // null = al azar
  String? grupo; // en fácil, quién llama; null = al azar
  bool mixto = false;
  int velocidad = 1;
  bool verNombres = true;

  EjercicioPersonal? ej;
  bool verResumen = false, verHoja = true, verFrases = false, interpretando = false;
  final Apuntes apuntes = Apuntes();
  final List<Transmision> registro = [];
  bool _inglesUltimo = false; // idioma del último avión que habló
  Timer? _tic;
  DateTime _ultimo = DateTime.now();

  @override
  bool get puedeHablar => ej != null && !verResumen && !interpretando;
  @override
  bool get escucharEnIngles => mixto && _inglesUltimo;
  @override
  bool? get idiomaFijo => mixto ? null : false;
  @override
  bool get permiteWhisper => false;
  @override
  bool get escribiendo => focoEscrito.hasFocus || apuntes.escribiendo;

  @override
  void initState() {
    super.initState();
    iniciarVoz();
    // Al personal, en español; al avión, en el idioma de su aerolínea.
    voz.inglesPara = (t) {
      final e = ej;
      if (!mixto || e == null) return null;
      return personalNombrado(t).$1.isNotEmpty ? false : e.m.inglesPara(t, siempre: true);
    };
    _tic = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
  }

  @override
  void dispose() {
    _tic?.cancel();
    terminarVoz();
    apuntes.dispose();
    super.dispose();
  }

  void _tick() {
    if (!mounted) return;
    final ahora = DateTime.now();
    final dt = min(0.5, ahora.difference(_ultimo).inMicroseconds / 1e6);
    _ultimo = ahora;
    final e = ej;
    if (e == null || verResumen) return;
    // Mientras se habla (o Haiku lee) corre normal: la frase dura lo que dura.
    e.velocidad = hablando || voz.transcribiendo || interpretando ? 1 : velocidad.toDouble();
    e.tick(dt);
    _vaciar();
    setState(() {
      if (e.terminado) _terminar();
    });
  }

  void _terminar() {
    FocusManager.instance.primaryFocus?.unfocus();
    verResumen = true;
  }

  void _empezar() {
    apuntes.limpiar();
    setState(() {
      ej = EjercicioPersonal(nivel: nivel, pista: pista, soloGrupo: grupo, mixto: mixto, azar: widget.semilla == null ? null : Random(widget.semilla));
      verResumen = false;
      registro.clear();
      _inglesUltimo = false;
    });
    _vaciar();
  }

  void _anotar(Transmision t, {bool respuesta = false}) {
    registro.add(t);
    if (registro.length > 80) registro.removeAt(0);
    if (!t.sistema && !t.controlador) _inglesUltimo = t.ingles;
    voz.recibir(t, respuesta: respuesta);
  }

  void _vaciar({bool respuesta = false}) {
    for (final t in ej?.tomarTransmisiones() ?? const <Transmision>[]) {
      _anotar(t, respuesta: respuesta);
    }
  }

  // ------------------------------------------------------------------ Radio

  static const _partesAccion = {
    'aprobar': 'le aprueba o autoriza lo que pidió (ingresar a la pista o salir como solicitó)',
    'abandonar': 'le ordena abandonar la pista, el borde de pista o el área',
    'reingreso': 'le aprueba el reingreso o le dice que continúe con su trabajo',
    'mantener': 'le ordena esperar, mantener posición o mantener fuera de la pista',
    'informarPista': 'le dice cuál es la pista en uso',
  };

  /// Lo que el simulador no entendió: Haiku dice a quién le hablaba y qué le
  /// ordenó, o corrige la frase si era para un avión.
  Future<(String, AccionPersonal?)> _conHaiku(EjercicioPersonal e, String texto) async {
    final nombrado = personalNombrado(texto).$1.isNotEmpty;
    final activos = {for (final p in e.gente) if (p.activa) p.id: p.nombre};
    final h = activos.isEmpty
        ? null
        : await ops.revisarPartes(
            texto,
            ejercicio: 'La torre le habla al personal que trabaja en la pista. Marque a quién le habla y la única orden que le da; si le habla a un avión, no marque nada',
            partes: {
              if (!nombrado)
                for (final p in activos.entries) p.key: 'le habla a ${p.value}',
              ..._partesAccion,
            },
          );
    if (h != null) {
      final acciones = [for (final a in AccionPersonal.values) if (h[a.name] == true) a];
      final quienes = [for (final p in activos.entries) if (h[p.key] == true) p.value];
      if (acciones.length == 1 && (nombrado || quienes.isNotEmpty)) return (nombrado ? texto : '${quienes.join(', ')}, $texto', acciones.single);
    }
    if (nombrado) return (texto, null);
    final r = await ops.interpretarVoz(texto, aviones: Operaciones.avionesPara(e.m), pista: e.pista);
    return (r != null && !inventaVista(texto, r) && e.m.entiende(r) ? r : texto, null);
  }

  @override
  Future<void> alOir(String texto) async {
    final e = ej;
    if (e == null) return;
    escrito.clear();
    var frase = texto;
    AccionPersonal? accion;
    if (ops.conHaiku && !e.entiende(texto)) {
      setState(() => interpretando = true);
      (frase, accion) = await _conHaiku(e, texto);
      if (!mounted) return;
      setState(() => interpretando = false);
      if (ej != e || verResumen) return;
      if (frase != texto) _anotar(Transmision(quien: 'SISTEMA', texto: 'Se oyó «$texto». Haiku entendió «$frase».', sistema: true));
    }
    _vaciar();
    e.ejecutar(frase, oido: texto, forzada: accion);
    _vaciar(respuesta: true);
    if (mounted) setState(() {});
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
      cuerpo = LayoutBuilder(builder: (_, c) => c.maxWidth >= 980 ? _ancho(e) : _angosto(e));
    }
    return Scaffold(
      backgroundColor: colorFondoEj,
      appBar: AppBar(
        backgroundColor: colorFondoEj,
        foregroundColor: Colors.white,
        title: const Text('Personal en pista'),
        actions: [
          if (e != null && !verResumen)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton(key: const Key('terminarPersonal'), onPressed: () => setState(_terminar), child: const Text('TERMINAR')),
            ),
        ],
      ),
      body: cuerpo,
    );
  }

  Widget _ancho(EjercicioPersonal e) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _barra(e),
              const SizedBox(height: 8),
              Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(8), child: _mapa(e))),
              const SizedBox(height: 8),
              SizedBox(height: 190, child: _radio()),
            ]),
          ),
          if (verHoja || verFrases) ...[
            const SizedBox(width: 10),
            SizedBox(
              width: 360,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (verFrases) Expanded(child: _frases(e)),
                if (verFrases && verHoja) const SizedBox(height: 8),
                if (verHoja) Expanded(flex: 2, child: HojaApuntes(apuntes, alPlegar: () => setState(() => verHoja = false))),
              ]),
            ),
          ],
        ]),
      );

  Widget _angosto(EjercicioPersonal e) => ListView(padding: const EdgeInsets.fromLTRB(8, 0, 8, 24), children: [
        _barra(e),
        const SizedBox(height: 8),
        SizedBox(height: 380, child: ClipRRect(borderRadius: BorderRadius.circular(8), child: _mapa(e))),
        const SizedBox(height: 8),
        SizedBox(height: 210, child: _radio()),
        if (verHoja) ...[const SizedBox(height: 8), SizedBox(height: 330, child: HojaApuntes(apuntes, alPlegar: () => setState(() => verHoja = false)))],
        if (verFrases) ...[const SizedBox(height: 8), SizedBox(height: 300, child: _frases(e))],
      ]);

  /// El mapa y, encima, por qué estuvo mal autorizar el aterrizaje.
  Widget _mapa(EjercicioPersonal e) => Stack(children: [
        Positioned.fill(child: MapaPersonal(e, nombres: verNombres)),
        if (e.explicacion != null)
          Positioned(
            left: 8,
            right: 8,
            top: 8,
            child: Center(
              child: Container(
                key: const Key('explicacionAterrizar'),
                constraints: const BoxConstraints(maxWidth: 620),
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                decoration: BoxDecoration(color: const Color(0xF23B1518), borderRadius: BorderRadius.circular(8), border: Border.all(color: colorMalEj)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.error_outline, color: colorMalEj, size: 20)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(e.explicacion!, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.35))),
                  IconButton(
                    key: const Key('cerrarExplicacion'),
                    tooltip: 'Cerrar',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => e.explicacion = null),
                    icon: const Icon(Icons.close, color: Colors.white70, size: 18),
                  ),
                ]),
              ),
            ),
          ),
      ]);

  /// Pista en uso, viento, el marcador de pista ocupada y lo que se despliega.
  Widget _barra(EjercicioPersonal e) {
    Widget dato(String t, String v, {Key? key}) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(t, style: const TextStyle(color: Colors.white54, fontSize: 11)),
          Text(v, key: key, style: const TextStyle(color: Colors.amberAccent, fontFamily: 'monospace', fontWeight: FontWeight.w700, fontSize: 16)),
        ]);
    Widget desplegar(String t, IconData i, bool abierto, Key k, VoidCallback f) => OutlinedButton.icon(
          key: k,
          onPressed: () => setState(f),
          style: OutlinedButton.styleFrom(foregroundColor: abierto ? Colors.amberAccent : Colors.white70, side: BorderSide(color: abierto ? Colors.amberAccent : Colors.white24)),
          icon: Icon(i, size: 18),
          label: Text(t),
        );
    final min = e.tiempo ~/ 60, seg = e.tiempo.toInt() % 60;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: colorTarjetaEj, borderRadius: BorderRadius.circular(8)),
      child: Wrap(spacing: 18, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        dato('Pista en uso', e.pista, key: const Key('pistaEnUso')),
        dato('Viento', '${e.m.vientoDir.toString().padLeft(3, '0')}/${e.m.vientoVel.toString().padLeft(2, '0')}'),
        dato('QNH', e.m.qnhTexto),
        dato('Tiempo', '$min:${seg.toString().padLeft(2, '0')}'),
        FilledButton.icon(
          key: const Key('marcarOcupada'),
          onPressed: () => setState(() => e.marcar(!e.marcada)),
          style: FilledButton.styleFrom(
            backgroundColor: e.marcada ? const Color(0xFFD32F2F) : const Color(0xFF37474F),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          ),
          icon: Icon(e.marcada ? Icons.block : Icons.check_box_outline_blank, size: 20),
          label: Text(e.marcada ? 'PISTA OCUPADA' : 'Marcar pista ocupada', style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        Row(mainAxisSize: MainAxisSize.min, children: [
          const Text('Velocidad ', style: TextStyle(color: Colors.white54, fontSize: 12)),
          for (var v = 1; v <= EjercicioPersonal.velocidadMaxima; v++)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: InkWell(
                key: Key('velocidad$v'),
                onTap: () => setState(() => velocidad = v),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: velocidad == v ? Colors.amberAccent : Colors.transparent,
                    border: Border.all(color: velocidad == v ? Colors.amberAccent : Colors.white24),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('x$v', style: TextStyle(color: velocidad == v ? Colors.black : Colors.white70, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
        ]),
        desplegar(verNombres ? 'Ocultar nombres' : 'Mostrar nombres', verNombres ? Icons.label : Icons.label_off, verNombres, const Key('verNombres'), () => verNombres = !verNombres),
        desplegar('Hoja de apuntes', Icons.edit_note, verHoja, const Key('verHoja'), () => verHoja = !verHoja),
        desplegar('Frases', Icons.menu_book, verFrases, const Key('verFrases'), () => verFrases = !verFrases),
      ]),
    );
  }

  Widget _radio() {
    final enCurso = hablando || voz.transcribiendo;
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
              child: ListView(reverse: true, key: const Key('registroPersonal'), padding: EdgeInsets.zero, children: [
                for (final t in registro.reversed)
                  Text.rich(
                    TextSpan(children: [
                      if (!t.sistema) TextSpan(text: '${t.quien}: ', style: TextStyle(color: t.controlador ? colorAcentoEj : const Color(0xFFF48FB1), fontWeight: FontWeight.w700)),
                      TextSpan(text: t.texto),
                    ]),
                    style: TextStyle(color: t.texto.startsWith('Falta: ') ? colorMalEj : (t.sistema ? const Color(0xFFFFD54F) : Colors.white), fontSize: 13, height: 1.35),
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
              key: const Key('escribirPersonal'),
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

  Widget _frases(EjercicioPersonal e) {
    final p18 = e.pista == '18';
    return Container(
      key: const Key('frasesPersonal'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: colorTarjetaEj, borderRadius: BorderRadius.circular(8)),
      child: ListView(padding: EdgeInsets.zero, children: [
        _parrafo('Pista en uso.', '«Juliet Tango recibido, pista en uso ${e.pista}».'),
        _parrafo('Entrar.', '«Juliet Tango, ingreso a pista aprobado».'),
        _parrafo('Sacarlo.', '«Juliet Tango, abandone pista vía delta, tránsito en final». «Mike 22, Mike 23, abandonen el borde de pista, tránsito para la salida».'),
        _parrafo('Que vuelva.', '«Juliet Tango, reingreso aprobado, mantenga la escucha».'),
        _parrafo('Al terminar.', '«Juliet Tango recibido, aprobado como solicitado», o «abandone pista vía ${p18 ? 'bravo' : 'charlie'}, tránsito rodando al punto de espera ${p18 ? 'alfa' : 'delta'}».'),
        _parrafo('Que espere.', '«Mantenimiento, mantenga fuera de pista, tránsito en final».'),
        _parrafo('Dónde está.', '«Vigilancia, notifique posición».'),
        _parrafo('Avión en final con personal en la pista.', '«${e.fraseContinue('Copa 242')}».'),
        _parrafo('Con la pista libre.', '«Copa 242, pista ${e.pista}, autorizado para aterrizar», «pista ${e.pista}, autorizado a despegar».'),
        _parrafo('Al que aterrizó.', '«Copa 242, ruede a posición Lima 5», o el gate que quiera.'),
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

  Widget _elegir<T>(String titulo, List<(T, String)> opciones, T actual, void Function(T) f, String clave) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 14),
        Text(titulo, style: const TextStyle(color: Colors.white54, fontSize: 12)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (v, n) in opciones) ChoiceChip(key: ValueKey('${clave}_$n'), label: Text(n), selected: actual == v, onSelected: (_) => setState(() => f(v))),
        ]),
      ]);

  Widget _inicio() => cajaEj(hijos: [
        const Text('Personal en pista', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        const Text(
          'Juliet Tango, Vigilancia, los tractores Mike 22 y Mike 23 y Mantenimiento le piden entrar al área de maniobras. '
          'Déjelos entrar, marque la pista ocupada mientras haya alguien dentro y sáquelos a tiempo cuando un avión ruede al punto de espera o aparezca en final. Nadie le avisa: hay que mirar el mapa.',
          style: TextStyle(color: Colors.white70, height: 1.4),
        ),
        _elegir<NivelPersonal>('Dificultad', [for (final n in NivelPersonal.values) (n, n.nombre)], nivel, (v) => nivel = v, 'nivel'),
        const SizedBox(height: 6),
        Text(nivel.detalle, key: const Key('detalleNivel'), style: const TextStyle(color: Colors.white70)),
        if (nivel == NivelPersonal.facil)
          _elegir<String?>('Quién llama', [(null, 'Al azar'), for (final g in gruposPersonal.entries) (g.key, g.key == 'MIKE' ? 'Mike 22' : g.value)], grupo, (v) => grupo = v, 'grupo'),
        _elegir<String?>('Pista en uso', const [(null, 'Al azar'), ('18', '18'), ('36', '36')], pista, (v) => pista = v, 'pista'),
        _elegir<bool>('Aviones', const [(false, 'Solo en español'), (true, 'Español e inglés')], mixto, (v) => mixto = v, 'idioma'),
        const SizedBox(height: 14),
        _parrafo('El área de seguridad', 'es la franja de líneas blancas a los lados de la pista. Quien esté dentro la ocupa, aunque sea un solo tractor.'),
        _parrafo('Los aviones.', 'Con personal en la pista, al que llega dígale que continúe la aproximación, con viento y QNH; autorice a aterrizar o a despegar solo con la pista libre. Al que aterrizó puede mandarlo a cualquier gate; si no le dice nada, al rato rueda solo.'),
        _parrafo('La hoja de apuntes.', 'Toque en cualquier lado y escriba; Enter baja un renglón. X = ocupa la pista; X en un círculo = la abandonó. Toque una X para cambiarla y arrástrela para moverla.'),
        _parrafo('Velocidad y nombres.', 'Arriba del mapa puede acelerar hasta x4 (mientras habla corre normal) y ocultar los nombres del personal, para llevarlo solo con sus apuntes.'),
        _parrafo('La nota', 'empieza en 100: −15 por cada falta de seguridad y −5 por el marcador mal puesto.'),
        const SizedBox(height: 14),
        selectorMotor(),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const Key('empezarPersonal'),
            onPressed: _empezar,
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Empezar', style: TextStyle(fontSize: 17)),
          ),
        ),
      ]);

  Widget _resumen(EjercicioPersonal e) {
    final fuera = e.gente.where((p) => p.estado == EstadoPersonal.fuera).length;
    Widget linea(IconData i, Color c, String t) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(i, color: c, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(t, style: const TextStyle(color: Colors.white70, height: 1.35))),
          ]),
        );
    String hora(double t) => '${t ~/ 60}:${(t.toInt() % 60).toString().padLeft(2, '0')}';
    return cajaEj(hijos: [
      Text('${e.nota} de 100 · ${e.nivel.nombre}, pista ${e.pista}', key: const Key('resumenPersonal'), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      if (e.m.terminado) linea(Icons.cancel, colorMalEj, e.m.motivoFin),
      linea(fuera == e.gente.length ? Icons.check_circle : Icons.info_outline, fuera == e.gente.length ? colorBienEj : const Color(0xFFFFD54F), 'Terminaron y salieron $fuera de ${e.gente.length} vehículos.'),
      linea(Icons.flight, colorAcentoEj, 'Aterrizaron ${e.m.aterrizados}, despegaron ${e.m.despegados}${e.idasAlAire > 0 ? ' y hubo ${e.idasAlAire} ${e.idasAlAire == 1 ? 'ida' : 'idas'} al aire' : ''}.'),
      if (e.retiros > 0)
        linea(Icons.campaign_outlined, colorAcentoEj, 'Mandó a abandonar ${e.retiros} ${e.retiros == 1 ? 'vez' : 'veces'} y dijo el motivo («tránsito en final», «tránsito para la salida») en ${e.retirosConMotivo}. No resta puntos.'),
      const SizedBox(height: 10),
      if (e.faltas.isEmpty)
        linea(Icons.check_circle, colorBienEj, 'Sin faltas.')
      else ...[
        const Text('Faltas', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
        for (final f in e.faltas) linea(Icons.close, colorMalEj, '${hora(f.t)} · ${f.texto} (−${f.puntos})'),
      ],
      const SizedBox(height: 16),
      Wrap(spacing: 10, runSpacing: 8, children: [
        FilledButton.icon(key: const Key('otraRonda'), onPressed: _empezar, icon: const Icon(Icons.replay), label: const Text('Otra ronda')),
        OutlinedButton(onPressed: () => setState(() => ej = null), child: const Text('Cambiar la dificultad')),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Volver al menú')),
      ]),
    ]);
  }
}
