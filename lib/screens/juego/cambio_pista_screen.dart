// Ejercicio de cambio de pista (de los «Apuntes de torre Las Américas»):
// el viento decide la pista, se prepara la condición propia, se llama a
// Aproximación para negociar el último avión y decir las salidas propias, y
// se hacen los cinco pasos, uno por dedo (PAPI, ATIS, METAR, llamada y
// supervisor). Lo hablado se revisa en el simulador y, si falta algo, con
// Haiku.

import 'package:flutter/material.dart';

import '../../juego/torre/cambio_pista.dart';
import '../../juego/torre/operaciones.dart';
import '../../juego/torre/reautorizaciones.dart' show RevisionPartes;
import '../../services/voz_torre.dart';
import 'voz_ejercicio.dart';

enum EtapaCambio { inicio, viento, condicion, llamadaApp, salidas, dedos, papi, anular, supervisor, resumen }

/// Pasos que se puntúan, en orden.
const List<(EtapaCambio, String)> pasosPuntuados = [
  (EtapaCambio.viento, 'El viento decide la pista'),
  (EtapaCambio.condicion, 'Tu condición (aviones en tierra)'),
  (EtapaCambio.llamadaApp, 'Llamada a Aproximación'),
  (EtapaCambio.salidas, 'Tus salidas antes del cambio'),
  (EtapaCambio.dedos, 'Los cinco dedos en orden'),
  (EtapaCambio.papi, 'Pulgar: PAPI a la pista nueva'),
  (EtapaCambio.anular, 'Anular: «Cambio de pista en Las Américas…»'),
  (EtapaCambio.supervisor, 'Meñique: aviso al supervisor'),
];

class CambioPistaScreen extends StatefulWidget {
  final VozTorre voz;
  final Operaciones ops;
  /// Para las pruebas: el ejercicio ya armado.
  final CambioPista? fijo;
  const CambioPistaScreen({super.key, required this.voz, required this.ops, this.fijo});

  @override
  State<CambioPistaScreen> createState() => _CambioPistaScreenState();
}

class _CambioPistaScreenState extends State<CambioPistaScreen> with VozEjercicio<CambioPistaScreen> {
  @override
  VozTorre get voz => widget.voz;
  @override
  Operaciones get ops => widget.ops;

  late CambioPista c;
  EtapaCambio etapa = EtapaCambio.inicio;
  final Map<EtapaCambio, bool> primeras = {};
  String? pistaElegida; // pista actual elegida al empezar (null = al azar)

  // Respuestas de la etapa en curso.
  String? respuestaPista;
  final Set<String> marcados = {};
  bool comprobado = false;
  List<String?> ordenDedos = List.filled(5, null);
  late List<String> opcionesDedos;
  String oido = '';
  bool revisando = false;
  List<(String, bool, String?)>? partesOidas; // resultado de lo hablado
  bool? habladoBien;
  bool appContesto = false;

  @override
  bool get puedeHablar => _etapaHablada && partesOidas == null && !revisando;
  bool get _etapaHablada => const {EtapaCambio.llamadaApp, EtapaCambio.salidas, EtapaCambio.anular, EtapaCambio.supervisor}.contains(etapa);
  @override
  bool get escucharEnIngles => false;
  // Todo el cambio de pista se habla en español: Whisper y el navegador
  // escuchan en español (wellington, 2026-12-20).
  @override
  bool? get idiomaFijo => false;

  @override
  void initState() {
    super.initState();
    c = widget.fijo ?? nuevoCambioPista();
    iniciarVoz();
  }

  @override
  void dispose() {
    terminarVoz();
    super.dispose();
  }

  void _empezar() {
    setState(() {
      c = widget.fijo ?? nuevoCambioPista(pistaActual: pistaElegida);
      primeras.clear();
      _irA(EtapaCambio.viento);
    });
  }

  void _irA(EtapaCambio e) {
    etapa = e;
    respuestaPista = null;
    marcados.clear();
    comprobado = false;
    ordenDedos = List.filled(5, null);
    opcionesDedos = [for (final p in PasoCambio.values) nombrePaso(p), ...pasosFalsos]..shuffle();
    oido = '';
    revisando = false;
    partesOidas = null;
    habladoBien = null;
    appContesto = false;
    aviso = '';
    escrito.clear();
  }

  void _siguiente() {
    final i = EtapaCambio.values.indexOf(etapa);
    setState(() => _irA(EtapaCambio.values[i + 1]));
  }

  void _anotar(bool ok) => primeras.putIfAbsent(etapa, () => ok);

  // --------------------------------------------------------- lo hablado

  @override
  Future<void> alOir(String texto) async {
    final etapaOida = etapa;
    setState(() {
      oido = texto;
      revisando = true;
    });
    switch (etapaOida) {
      case EtapaCambio.llamadaApp:
        var r = revisarLlamadaApp(c, texto);
        if (!r.completa && ops.conHaiku) {
          final h = await ops.revisarPartes(texto,
              ejercicio: 'La torre llama a Aproximación para negociar el cambio de la pista ${c.pistaActual} a la ${c.pistaNueva}.',
              correcta: c.ejemploLlamada,
              partes: {
                'cambio': 'dice que quiere o va a hacer el cambio de pista (por ejemplo «queremos hacer el cambio de pista»)',
                'pista': 'nombra la pista nueva, la ${c.pistaNueva} (por ejemplo «a la pista ${c.pistaNueva}»)',
                'viento': 'dice la dirección del viento: ${c.vientoDir.toString().padLeft(3, '0')} grados. Vale escrita como ${c.vientoDir.toString().padLeft(3, '0')}, ${c.vientoDir}, en palabras o cifra por cifra; no vale otra cifra',
                'intensidad': 'dice la intensidad del viento: ${c.vientoNudos} nudos. Vale «${c.vientoNudos}», en palabras, con o sin «nudos»; suele ir justo después de la dirección; no vale otra cifra',
                'ultimo': 'pregunta cuál es el último avión que puede seguir o aproximar a la pista ${c.pistaActual} (por ejemplo «¿cuál es el último que puede aproximar a la pista ${c.pistaActual}?»)',
              });
          if (h != null) r = r.conHaiku(h);
        }
        _mostrar(r.completa, [for (final p in ParteLlamadaApp.values) (nombreParteLlamada(p), r.partes[p]!, r.motivos[p])], porHaiku: r.porHaiku);
      case EtapaCambio.salidas:
        var nombrados = avionesNombrados(c.propios, texto);
        var porHaiku = false;
        if (ops.conHaiku && revisarSalidas(c, texto, nombrados: nombrados).faltan.isNotEmpty) {
          final h = await ops.revisarPartes(texto,
              ejercicio: 'La torre le dice a Aproximación cuáles de sus aviones salen por la pista ${c.pistaActual} antes del cambio. '
                  'Cada parte es true solo si nombró ese avión.',
              partes: {for (final a in c.propios) a.id: 'nombra a ${a.indicativo}'});
          if (h != null) {
            final antes = nombrados.length;
            nombrados = {...nombrados, for (final e in h.entries) if (e.value && c.propios.any((a) => a.id == e.key && a.saleAntes)) e.key};
            porHaiku = nombrados.length > antes;
          }
        }
        final r = revisarSalidas(c, texto, nombrados: nombrados, porHaiku: porHaiku);
        _mostrar(r.completa, [
          for (final a in c.propios)
            if (a.saleAntes)
              (a.indicativo, r.bien.contains(a), 'Ya ${a.estado == EstadoTierra.retrocedido ? 'retrocedió' : 'rueda'}: sale por la ${c.pistaActual}.')
            else
              ('${a.indicativo} (no va)', !r.sobran.contains(a), 'Todavía no retrocede: queda para la ${c.pistaNueva}.'),
        ], porHaiku: r.porHaiku);
      case EtapaCambio.anular:
        var r = revisarAnular(c, texto);
        if (!r.completa && ops.conHaiku) {
          final h = await ops.revisarPartes(texto, ejercicio: 'Llamada exacta a Aproximación o al Centro tras el cambio de pista.', correcta: c.fraseLlamada, partes: {
            'cambio': 'frase exacta: cambio de pista',
            'lasAmericas': 'frase exacta: en Las Américas',
            'enUso': 'frase exacta: ahora pista en uso',
            'pista': 'la pista que queda en uso es la ${c.pistaNueva}',
          });
          if (h != null) r = r.conHaiku(h);
        }
        _mostrar(r.completa, [for (final p in ParteAnular.values) (nombreParteAnular(p), r.partes[p]!, r.motivos[p])], porHaiku: r.porHaiku);
      case EtapaCambio.supervisor:
        RevisionPartes<ParteSupervisor> r = revisarSupervisor(c, texto);
        if (!r.completa && ops.conHaiku) {
          final h = await ops.revisarPartes(texto, ejercicio: 'Aviso de la torre al supervisor tras el cambio de pista.', partes: {
            'cambio': 'dice que se hizo el cambio de pista',
            'efectivo': 'dice que ya se hizo efectivo (ya está hecho)',
            'pista': 'dice que ahora la pista en uso es la ${c.pistaNueva}',
          });
          if (h != null) r = r.conHaiku(h);
        }
        _mostrar(r.completa, [for (final p in ParteSupervisor.values) (nombreParteSupervisor(p), r.partes[p]!, r.motivos[p])], porHaiku: r.porHaiku);
      default:
        break;
    }
  }

  bool _porHaiku = false;

  void _mostrar(bool ok, List<(String, bool, String?)> partes, {bool porHaiku = false}) {
    if (!mounted) return;
    setState(() {
      revisando = false;
      partesOidas = partes;
      habladoBien = ok;
      _porHaiku = porHaiku;
    });
    _anotar(ok);
    if (!ok) return;
    _contestar();
  }

  /// Quien está del otro lado contesta.
  void _contestar() {
    if (appContesto) return;
    setState(() => appContesto = true);
    switch (etapa) {
      case EtapaCambio.llamadaApp:
        final (t, h) = c.respuestaUltimo();
        oirDe('APROXIMACIÓN', t, h, respuesta: true);
      case EtapaCambio.salidas:
        final (t, h) = c.confirmaSalidas();
        oirDe('APROXIMACIÓN', t, h, respuesta: true);
      case EtapaCambio.anular:
        oirDe('APROXIMACIÓN', 'Copiado, Las Américas ahora pista en uso ${c.pistaNueva}.', 'Copiado, Las Américas ahora pista en uso ${c.pistaNueva == '18' ? 'uno ocho' : 'tres seis'}.',
            respuesta: true);
      case EtapaCambio.supervisor:
        oirDe('SUPERVISOR', 'Recibido, pista ${c.pistaNueva} en uso. Gracias.', 'Recibido, pista ${c.pistaNueva == '18' ? 'uno ocho' : 'tres seis'} en uso. Gracias.', respuesta: true);
      default:
        break;
    }
  }

  // ----------------------------------------------------------- pantalla

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: colorFondoEj,
      appBar: AppBar(backgroundColor: colorFondoEj, foregroundColor: Colors.white, title: const Text('Cambio de pista')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (etapa != EtapaCambio.inicio && etapa != EtapaCambio.resumen) ...[_progreso(), const SizedBox(height: 12), _tablero()],
              switch (etapa) {
                EtapaCambio.inicio => _inicio(),
                EtapaCambio.viento => _viento(),
                EtapaCambio.condicion => _condicion(),
                EtapaCambio.llamadaApp => _hablada(
                    'Llamada a Aproximación',
                    'Tiene su condición lista. Llame a Aproximación: dígale que va a hacer el cambio de pista, el viento y su intensidad, '
                        'y pregúntele cuál es el último avión con el que pueden seguir a la ${c.pistaActual}.',
                    c.ejemploLlamada),
                EtapaCambio.salidas => _hablada(
                    'Sus salidas por la ${c.pistaActual}',
                    'En la misma llamada, dígale a Aproximación cuáles de sus aviones van a salir por la ${c.pistaActual} antes del cambio.',
                    c.ejemploSalidas),
                EtapaCambio.dedos => _dedos(),
                EtapaCambio.papi => _papi(),
                EtapaCambio.anular => _hablada(
                    '4 · Anular: llamada a Aproximación o al Centro',
                    'Ya cambió los PAPI, el ATIS y el METAR. Haga la llamada con las palabras exactas, con la pista que queda en uso.',
                    c.fraseLlamada),
                EtapaCambio.supervisor => _hablada('5 · Meñique: aviso al supervisor',
                    'Avísele a su supervisor que el cambio de pista ya se hizo efectivo y cuál es ahora la pista en uso.', c.ejemploSupervisor),
                EtapaCambio.resumen => _resumen(),
              },
            ]),
          ),
        ),
      ),
    );
  }

  Widget _progreso() {
    final i = pasosPuntuados.indexWhere((p) => p.$1 == etapa);
    return Row(children: [
      Text('Paso ${i + 1} de ${pasosPuntuados.length}', style: const TextStyle(color: Colors.white70, fontSize: 15)),
      const Spacer(),
      for (final (e, _) in pasosPuntuados)
        Container(
          width: 12,
          height: 12,
          margin: const EdgeInsets.only(left: 5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: primeras[e] == null ? (e == etapa ? colorAcentoEj : Colors.white12) : (primeras[e]! ? colorBienEj : colorMalEj),
          ),
        ),
    ]);
  }

  /// Lo que se ve en la torre: pista, viento, aviones propios y la secuencia de Aproximación.
  Widget _tablero() {
    final cambiada = const {EtapaCambio.anular, EtapaCambio.supervisor}.contains(etapa);
    final enUso = cambiada ? c.pistaNueva : c.pistaActual;
    return cajaEj(key: const Key('tableroCambio'), hijos: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        _dato('Pista en uso', enUso, color: cambiada ? colorBienEj : null),
        _dato('Viento', c.vientoTxt, color: const Color(0xFFFFD54F)),
        _dato('Torre', 'Las Américas'),
      ]),
      if (etapa.index >= EtapaCambio.condicion.index && etapa.index <= EtapaCambio.salidas.index) ...[
        const SizedBox(height: 12),
        // Las llegadas de Aproximación y, al lado, los aviones propios en
        // tierra (wellington: arriba, justo al lado de los del aire).
        Wrap(spacing: 28, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.start, children: [
          Column(key: const Key('listaLlegadas'), crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('En el aire · secuencia de Aproximación', style: TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 4),
            for (var i = 0; i < c.llegadas.length; i++)
              Text(
                '${i + 1}. ${c.llegadas[i].indicativo} · ${c.llegadas[i].millas} NM'
                '${(etapa == EtapaCambio.salidas || appContesto) && etapa != EtapaCambio.condicion ? (i <= c.ultimoIndice ? '  → ${c.pistaActual}' : '  → ${c.pistaNueva}') : ''}',
                style: TextStyle(color: i == c.ultimoIndice && (etapa == EtapaCambio.salidas || appContesto) ? const Color(0xFFFFD54F) : Colors.white70, fontFamily: 'monospace'),
              ),
          ]),
          if (etapa != EtapaCambio.condicion)
            Column(key: const Key('listaTierra'), crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('En tierra · sus aviones', style: TextStyle(color: Colors.white54, fontSize: 12)),
              const SizedBox(height: 4),
              for (final a in c.propios)
                Text(
                  '${a.indicativo.padRight(16)} ${_estadoCorto(a.estado)}',
                  style: TextStyle(color: primeras.containsKey(EtapaCambio.condicion) && a.saleAntes ? colorBienEj : Colors.white70, fontFamily: 'monospace'),
                ),
            ]),
        ]),
      ],
    ]);
  }

  String _estadoCorto(EstadoTierra e) => switch (e) {
        EstadoTierra.puntoEspera => 'punto de espera',
        EstadoTierra.rodando => 'rodando',
        EstadoTierra.retrocedido => 'retrocedido',
        EstadoTierra.pidioRetroceso => 'pide retroceso',
        EstadoTierra.estacionado => 'estacionado',
      };

  Widget _dato(String titulo, String valor, {Color? color}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(titulo, style: const TextStyle(color: Colors.white38, fontSize: 11)),
          Text(valor, style: TextStyle(color: color ?? Colors.white, fontSize: 18, fontWeight: FontWeight.w700, fontFamily: 'monospace')),
        ]),
      );

  Widget _titulo(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
      );

  Widget _texto(String t) => Text(t, style: const TextStyle(color: Colors.white70, height: 1.4));

  Widget _veredicto(bool ok, String bien, String mal) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(ok ? Icons.check_circle : Icons.cancel, color: ok ? colorBienEj : colorMalEj),
          const SizedBox(width: 8),
          Expanded(child: Text(ok ? bien : mal, key: const Key('veredictoCambio'), style: const TextStyle(color: Colors.white, height: 1.35))),
        ]),
      );

  Widget _botonSeguir({String texto = 'Siguiente paso'}) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: FilledButton.icon(
          key: const Key('siguienteCambio'),
          onPressed: _siguiente,
          icon: const Icon(Icons.arrow_forward, size: 18),
          label: Text(texto),
        ),
      );

  Widget _inicio() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      cajaEj(hijos: [
        const Text('Cambio de pista', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        _texto('Cambió el viento. Primero decida qué pista va en uso. Prepare su condición con los aviones que tiene en tierra, '
            'llame a Aproximación y negocie con ellos el cambio (el último avión que sigue a la pista de ahora y sus salidas antes del cambio). '
            'Después haga los cinco pasos, uno por dedo: pulgar PAPI, índice ATIS, medio METAR, anular la llamada y meñique el supervisor.'),
        const SizedBox(height: 8),
        const Text('Lo que se habla se dice con la barra espaciadora (o el botón del micrófono), en español.',
            style: TextStyle(color: Colors.white54, fontSize: 13, height: 1.3)),
        const SizedBox(height: 16),
        const Text('Pista en uso al empezar', style: TextStyle(color: Colors.white54, fontSize: 12)),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          key: const Key('pistaCambio'),
          segments: const [
            ButtonSegment(value: 'azar', label: Text('Al azar')),
            ButtonSegment(value: '18', label: Text('18')),
            ButtonSegment(value: '36', label: Text('36')),
          ],
          selected: {pistaElegida ?? 'azar'},
          onSelectionChanged: (s) => setState(() => pistaElegida = s.first == 'azar' ? null : s.first),
          showSelectedIcon: false,
        ),
        const SizedBox(height: 16),
        selectorMotor(),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const Key('empezarCambio'),
            onPressed: _empezar,
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Empezar', style: TextStyle(fontSize: 17)),
          ),
        ),
      ]),
      cajaEj(hijos: [
        _titulo('El viento decide la pista (apuntes)'),
        _texto('Viento de 090° a 270° → pista 18.\nViento de 280° a 080° → pista 36.'),
        const SizedBox(height: 4),
        const Text('Los apuntes dicen que estos rangos hay que confirmarlos en la torre.', style: TextStyle(color: Colors.white38, fontSize: 12)),
      ]),
    ]);
  }

  Widget _viento() {
    final r = respuestaPista;
    final ok = r == c.pistaNueva;
    return cajaEj(hijos: [
      _titulo('¿Qué pista va en uso con este viento?'),
      _texto('Está operando con la ${c.pistaActual} y el viento ahora es ${c.vientoTxt}.'),
      const SizedBox(height: 12),
      Wrap(spacing: 10, children: [
        for (final p in const ['18', '36'])
          ChoiceChip(
            key: Key('pistaViento_$p'),
            label: Text('Pista $p', style: const TextStyle(fontSize: 16)),
            selected: r == p,
            onSelected: r != null
                ? null
                : (_) => setState(() {
                      respuestaPista = p;
                      _anotar(p == c.pistaNueva);
                    }),
          ),
      ]),
      if (r != null) ...[
        _veredicto(ok, 'Bien: con viento de ${c.vientoDir.toString().padLeft(3, '0')}° va la ${c.pistaNueva}. Hay que hacer el cambio.',
            'No: con viento de ${c.vientoDir.toString().padLeft(3, '0')}° va la ${c.pistaNueva} (de 090° a 270° → 18; de 280° a 080° → 36).'),
        _botonSeguir(),
      ],
    ]);
  }

  Widget _condicion() {
    final correcto = {for (final a in c.salenAntes) a.id};
    final ok = comprobado && marcados.length == correcto.length && marcados.containsAll(correcto);
    return cajaEj(hijos: [
      _titulo('Su condición: aviones en tierra'),
      _texto('Antes de llamar a Aproximación, marque los aviones suyos que salen por la ${c.pistaActual} antes del cambio. '
          'Los que retrocedan después de esos quedan para la ${c.pistaNueva}.'),
      const SizedBox(height: 10),
      for (final a in c.propios)
        Material(
          type: MaterialType.transparency,
          child: CheckboxListTile(
            key: Key('propio_${a.id}'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: marcados.contains(a.id),
            onChanged: comprobado ? null : (v) => setState(() => v == true ? marcados.add(a.id) : marcados.remove(a.id)),
            title: Text('${a.indicativo}${a.puesto.isEmpty ? '' : ' · ${a.puesto}'}', style: const TextStyle(color: Colors.white, fontFamily: 'monospace')),
            subtitle: Text(nombreEstado(a.estado, c.pistaActual), style: const TextStyle(color: Colors.white54)),
            secondary: comprobado
                ? Icon(a.saleAntes == marcados.contains(a.id) ? Icons.check : Icons.close, color: a.saleAntes == marcados.contains(a.id) ? colorBienEj : colorMalEj)
                : null,
          ),
        ),
      if (!comprobado)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: FilledButton(
            key: const Key('comprobarCondicion'),
            onPressed: () => setState(() {
              comprobado = true;
              _anotar(marcados.length == correcto.length && marcados.containsAll(correcto));
            }),
            child: const Text('Comprobar'),
          ),
        )
      else ...[
        _veredicto(ok, 'Bien. Su condición está lista: ya sabe qué aviones suyos salen por la ${c.pistaActual}.',
            'Salen por la ${c.pistaActual} los que ya ruedan o ya retrocedieron: ${c.salenAntes.isEmpty ? 'ninguno' : c.salenAntes.map((a) => a.indicativo).join(', ')}.'),
        _botonSeguir(texto: 'Llamar a Aproximación'),
      ],
    ]);
  }

  Widget _hablada(String titulo, String instruccion, String ejemplo) {
    final p = partesOidas;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      cajaEj(hijos: [
        _titulo(titulo),
        _texto(instruccion),
        if (etapa == EtapaCambio.llamadaApp) ...[
          const SizedBox(height: 8),
          Text('Puede decir: «$ejemplo»', key: const Key('pistaDecir'), style: const TextStyle(color: Colors.white54, fontSize: 13, height: 1.35)),
        ],
      ]),
      if (p == null)
        microfonoEj(revisando ? 'Revisando…' : 'Mantenga ESPACIO o el botón y hable.', claveEscrito: const Key('escribirCambio'))
      else
        cajaEj(hijos: [
          Row(children: [
            Icon(habladoBien! ? Icons.check_circle : Icons.cancel, color: habladoBien! ? colorBienEj : colorMalEj),
            const SizedBox(width: 8),
            Expanded(
              child: Text(habladoBien! ? 'Bien dicho' : 'Le faltó algo',
                  key: const Key('resultadoHablado'), style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 8),
          Text('Se oyó: «$oido»', style: const TextStyle(color: Colors.white54, fontSize: 13)),
          if (_porHaiku) const Text('Haiku confirmó partes que el micrófono escribió mal.', style: TextStyle(color: Colors.white38, fontSize: 12)),
          const SizedBox(height: 8),
          listaPartes(p),
          if (!habladoBien!) ...[
            const SizedBox(height: 10),
            const Text('Así se puede decir:', style: TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 4),
            SelectableText('«$ejemplo»', key: const Key('ejemploCambio'), style: const TextStyle(color: Colors.white, height: 1.4)),
          ],
          if (appContesto) ...[
            const SizedBox(height: 10),
            _respuestaOtroLado(),
          ],
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: () => setState(() {
                partesOidas = null;
                habladoBien = null;
                oido = '';
                escrito.clear();
              }),
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Decirlo otra vez'),
            ),
            FilledButton.icon(
              key: const Key('siguienteCambio'),
              onPressed: () {
                // Si lo dicho no salió completo, Aproximación contesta igual
                // (para seguir el ejercicio) y se lee antes de pasar.
                if (!appContesto) {
                  _contestar();
                  if (etapa == EtapaCambio.llamadaApp) return;
                }
                _siguiente();
              },
              icon: const Icon(Icons.arrow_forward, size: 18),
              label: Text(!appContesto && etapa == EtapaCambio.llamadaApp ? 'Oír a Aproximación' : (etapa == EtapaCambio.supervisor ? 'Ver resultado' : 'Siguiente paso')),
            ),
          ]),
        ]),
    ]);
  }

  Widget _respuestaOtroLado() {
    final (texto, quien) = switch (etapa) {
      EtapaCambio.llamadaApp => (c.respuestaUltimo().$1, 'Aproximación'),
      EtapaCambio.salidas => (c.confirmaSalidas().$1, 'Aproximación'),
      EtapaCambio.anular => ('Copiado, Las Américas ahora pista en uso ${c.pistaNueva}.', 'Aproximación'),
      _ => ('Recibido, pista ${c.pistaNueva} en uso. Gracias.', 'Supervisor'),
    };
    return Container(
      key: const Key('respuestaOtroLado'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFFFB74D).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
      child: Text.rich(TextSpan(children: [
        TextSpan(text: '$quien: ', style: const TextStyle(color: Color(0xFFFFB74D), fontWeight: FontWeight.w700)),
        TextSpan(text: texto, style: const TextStyle(color: Colors.white, height: 1.35)),
      ])),
    );
  }

  Widget _dedos() {
    final correcto = [for (final p in PasoCambio.values) nombrePaso(p)];
    var bien = 0;
    for (var i = 0; i < 5; i++) {
      if (ordenDedos[i] == correcto[i]) bien++;
    }
    final lleno = !ordenDedos.contains(null);
    return cajaEj(hijos: [
      _titulo('Los cinco dedos'),
      _texto('Toque los pasos en el orden en que se hacen, del pulgar al meñique. Hay pasos que no son del cambio. Toque un dedo para vaciarlo.'),
      const SizedBox(height: 12),
      for (var i = 0; i < 5; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: InkWell(
            key: Key('dedo_$i'),
            onTap: comprobado || ordenDedos[i] == null ? null : () => setState(() => ordenDedos[i] = null),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: !comprobado ? Colors.white12 : (ordenDedos[i] == correcto[i] ? colorBienEj : colorMalEj)),
              ),
              child: Row(children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: Color(0xFF244049), shape: BoxShape.circle),
                  child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 10),
                SizedBox(width: 70, child: Text(dedos[i], style: const TextStyle(color: Colors.white54))),
                Expanded(
                  child: Text(ordenDedos[i] ?? '—',
                      style: TextStyle(color: ordenDedos[i] == null ? Colors.white24 : Colors.white, fontWeight: FontWeight.w600)),
                ),
                if (comprobado && ordenDedos[i] != correcto[i])
                  Flexible(child: Text(correcto[i], textAlign: TextAlign.right, style: const TextStyle(color: colorBienEj, fontSize: 12.5))),
              ]),
            ),
          ),
        ),
      const SizedBox(height: 10),
      if (!comprobado) ...[
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final o in opcionesDedos)
            ActionChip(
              key: Key('opcionDedo_$o'),
              label: Text(o),
              onPressed: ordenDedos.contains(o) || lleno
                  ? null
                  : () => setState(() {
                        ordenDedos[ordenDedos.indexOf(null)] = o;
                      }),
            ),
        ]),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('comprobarDedos'),
          onPressed: lleno
              ? () => setState(() {
                    comprobado = true;
                    _anotar(bien == 5);
                  })
              : null,
          child: const Text('Comprobar'),
        ),
      ] else ...[
        _veredicto(bien == 5, 'Bien: PAPI, ATIS, METAR, llamada y supervisor.', '$bien de 5 en su lugar. Repaso: 1 PAPI · 2 ATIS · 3 METAR · 4 Llamada · 5 Supervisor.'),
        const SizedBox(height: 8),
        for (final p in PasoCambio.values)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text('${p.index + 1}. ${nombrePaso(p)}: ${detallePaso(p, c.pistaNueva)}', style: const TextStyle(color: Colors.white60, fontSize: 13, height: 1.3)),
          ),
        _botonSeguir(texto: 'Hacer los pasos'),
      ],
    ]);
  }

  Widget _papi() {
    final r = respuestaPista;
    return cajaEj(hijos: [
      _titulo('1 · Pulgar: luces PAPI'),
      _texto('La pista en uso era la ${c.pistaActual}. ¿Para qué pista pone ahora los PAPI de aproximación?'),
      const SizedBox(height: 12),
      Wrap(spacing: 10, children: [
        for (final p in const ['18', '36'])
          ChoiceChip(
            key: Key('papi_$p'),
            label: Text('PAPI pista $p', style: const TextStyle(fontSize: 16)),
            selected: r == p,
            onSelected: r != null
                ? null
                : (_) => setState(() {
                      respuestaPista = p;
                      _anotar(p == c.pistaNueva);
                    }),
          ),
      ]),
      if (r != null) ...[
        _veredicto(r == c.pistaNueva, 'Bien: si la pista en uso era la ${c.pistaActual}, los PAPI pasan a la ${c.pistaNueva}.',
            'No: los PAPI se pasan a la otra pista, la ${c.pistaNueva}.'),
        const SizedBox(height: 10),
        Text('2 · Índice: ATIS actualizado, pista en uso ${c.pistaNueva}.\n3 · Medio: METAR actualizado para Aproximación.',
            style: const TextStyle(color: Colors.white60, height: 1.4)),
        _botonSeguir(texto: 'Anular: hacer la llamada'),
      ],
    ]);
  }

  Widget _resumen() {
    final buenos = primeras.values.where((v) => v).length;
    return cajaEj(hijos: [
      Text('$buenos de ${pasosPuntuados.length} pasos bien al primer intento',
          key: const Key('resumenCambio'), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      Text('Cambio de la ${c.pistaActual} a la ${c.pistaNueva} con viento ${c.vientoTxt}.', style: const TextStyle(color: Colors.white54)),
      const SizedBox(height: 12),
      for (final (e, nombre) in pasosPuntuados)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Icon(primeras[e] == true ? Icons.check_circle : Icons.cancel, color: primeras[e] == true ? colorBienEj : colorMalEj, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(nombre, style: const TextStyle(color: Colors.white))),
          ]),
        ),
      const SizedBox(height: 16),
      Wrap(spacing: 10, children: [
        FilledButton.icon(onPressed: _empezar, icon: const Icon(Icons.replay), label: const Text('Otro cambio de pista')),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Volver al menú')),
      ]),
    ]);
  }
}
