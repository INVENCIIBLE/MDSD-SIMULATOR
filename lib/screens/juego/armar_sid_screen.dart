// Ejercicio «Cartas de salida normalizada» (ver lib/juego/torre/armar_sid.dart):
// mapa a la izquierda y panel a la derecha. Arriba se elige la pista, 36 o 18, y
// se entra a la prueba definitiva (prueba_sid_screen.dart). Empieza por los puntos: se
// señala uno y se elige su nombre. En las rutas sale un plan de vuelo, se marcan
// sus puntos en orden y, al comprobar, el avión vuela lo marcado. En los virajes
// sale un avión al azar y se dice hacia dónde vira. En los destinos se dice qué
// SID lleva a cada punto y al revés (lib/juego/torre/destinos_sid.dart).
//
// El mapa va con el norte arriba, como la carta que se está aprendiendo.

part of 'ejercicios_salidas_screen.dart';

enum _Modo { puntos, rutas, virajes, destinos }

class ArmarSidScreen extends StatefulWidget {
  /// Pista con la que abre: '36' (SID 5L) o '18' (SID 5J).
  final String pista;

  /// Semilla para las pruebas (null = al azar).
  final int? semilla;
  const ArmarSidScreen({super.key, this.pista = '36', this.semilla});

  @override
  State<ArmarSidScreen> createState() => _ArmarSidScreenState();
}

class _ArmarSidScreenState extends State<ArmarSidScreen> with SingleTickerProviderStateMixin {
  late final Random azar = Random(widget.semilla);
  late String pista = widget.pista;
  List<PlanSid> get planes => planesSid(pista);
  List<String> get puntos => puntosSid(pista);

  _Modo modo = _Modo.puntos;

  // Puntos: una ronda por pista, para no perderla al cambiar.
  final Map<String, RondaPuntos> _rondas = {};
  RondaPuntos get ronda => _rondas[pista] ??= RondaPuntos(pista, azar);

  // Rutas.
  late PlanSid plan;
  final List<PlanSid> porSalir = []; // las que faltan antes de repetir
  final Set<String> _viendo = {}, _deMemoria = {};
  final List<String> marcada = [];
  RevisionRuta? revision;

  // Virajes.
  final List<String> _porVirar = [];
  late PlanSid avion;
  final List<GiroSalida> dichos = [];
  RevisionVirajes? revisionVirajes;
  final Map<String, int> _aciertos = {}, _hechos = {}; // por pista
  bool _contado = false; // solo cuenta el primer intento con cada avión

  // Destinos: una ronda por pista. [elegidas] es la SID o los puntos que se marcan.
  final Map<String, RondaDestinos> _rondasDestinos = {};
  RondaDestinos get rondaDestinos => _rondasDestinos[pista] ??= RondaDestinos(pista, azar);
  final Set<String> elegidas = {};
  bool destinoRevisado = false;
  String? _explorada; // SID del recuadro que se enseña en el mapa

  List<P> vuelo = const [];

  /// De memoria: el mapa no da nombres ni pistas hasta comprobar, y los puntos
  /// se eligen por su nombre en la lista.
  bool memoria = false;
  bool verCarta = false;
  late final AnimationController anim = AnimationController(vsync: this)
    ..addStatusListener((e) {
      if (e == AnimationStatus.completed && vuelo.isNotEmpty) _terminar();
    });

  @override
  void initState() {
    super.initState();
    plan = _alAzar();
    avion = _otroAvion();
  }

  @override
  void dispose() {
    anim.dispose();
    super.dispose();
  }

  Sid get sid => plan.salida;

  /// Salidas logradas en el modo actual (se cuentan aparte).
  Set<String> get logradas => memoria ? _deMemoria : _viendo;
  int get _cuantas => planes.where((p) => logradas.contains(p.sid)).length;
  bool get volando => vuelo.isNotEmpty && !anim.isCompleted;
  bool get listo => vuelo.isNotEmpty && anim.isCompleted;

  PlanSid _alAzar([PlanSid? menos]) {
    if (porSalir.isEmpty) porSalir.addAll([...planes]..shuffle(azar));
    if (porSalir.last == menos) porSalir.insert(0, porSalir.removeLast());
    return porSalir.removeLast();
  }

  PlanSid _otroAvion([String? menos]) {
    if (_porVirar.isEmpty) _porVirar.addAll([for (final s in sidsDe(pista)) s.nombre]..shuffle(azar));
    if (_porVirar.last == menos) _porVirar.insert(0, _porVirar.removeLast());
    return avionAlAzar(_porVirar.removeLast(), azar);
  }

  void _siguienteAvion() {
    _limpiar();
    avion = _otroAvion(avion.sid);
    _contado = false;
  }

  void _limpiar() {
    // Una pregunta ya corregida no se vuelve a contestar: pasa a la siguiente.
    if (destinoRevisado) rondaDestinos.siguiente(bien: rondaDestinos.actual.correcta(elegidas));
    destinoRevisado = false;
    elegidas.clear();
    _explorada = null;
    anim.reset();
    marcada.clear();
    revision = null;
    dichos.clear();
    revisionVirajes = null;
    vuelo = const [];
    verCarta = false;
  }

  void _poner(PlanSid p) => setState(() {
        _limpiar();
        porSalir.remove(p);
        plan = p;
      });

  void _cambiarPista(String p) => setState(() {
        _limpiar(); // antes de cambiar: cierra la pregunta de la pista que deja
        pista = p;
        porSalir.clear();
        _porVirar.clear();
        _siguienteAvion();
        plan = _alAzar();
      });

  void _marcar(String n) {
    if (revision == null) setState(() => _alternar(marcada, n));
  }

  void _comprobar() {
    final r = revisarRuta(sid, marcada);
    revision = r;
    _volar(vueloMarcado(sid, marcada, r));
  }

  void _comprobarVirajes() {
    final r = revisarVirajes(avion.salida, dichos);
    revisionVirajes = r;
    _volar(r.vuelo);
  }

  /// Vuela la SID y, si es la buena, sigue hasta el punto. Si se preguntan los
  /// puntos, vuela la SID de la pregunta.
  void _comprobarDestino() {
    final q = rondaDestinos.actual;
    destinoRevisado = true;
    _explorada = null;
    final s = q.sid ?? sidPorNombre(elegidas.first)!;
    _volar(vueloHasta(s, q.punto != null && q.correcta(elegidas) ? q.punto : null));
  }

  /// Marca o quita un punto; si se pregunta la salida, la elige y comprueba.
  void _elegirDestino(String n) {
    if (destinoRevisado || rondaDestinos.terminada) return;
    if (rondaDestinos.actual.punto != null) {
      elegidas.add(n);
      _comprobarDestino();
    } else {
      setState(() => elegidas.contains(n) ? elegidas.remove(n) : elegidas.add(n));
    }
  }

  void _volar(List<P> v) {
    setState(() => vuelo = v);
    if (MediaQuery.of(context).disableAnimations) {
      anim.value = 1;
    } else {
      anim.duration = _duracionVuelo(v);
      anim.forward(from: 0);
    }
  }

  void _terminar() => setState(() {
        if (revision?.correcta ?? false) logradas.add(plan.sid);
        final v = revisionVirajes;
        if (v != null && !_contado) {
          _contado = true;
          _hechos[pista] = (_hechos[pista] ?? 0) + 1;
          if (v.correcta) _aciertos[pista] = (_aciertos[pista] ?? 0) + 1;
        }
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _fondo,
      appBar: AppBar(
        backgroundColor: _tarjeta,
        foregroundColor: Colors.white,
        title: Text(switch (modo) {
          _Modo.puntos => 'Puntos de la carta · pista $pista',
          _Modo.rutas => 'Arme la salida · pista $pista',
          _Modo.virajes => 'Virajes de salida · pista $pista',
          _Modo.destinos => 'Destinos · pista $pista',
        }),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(
                switch (modo) {
                  _Modo.puntos => '${ronda.sabidos.length} / ${puntos.length}',
                  _Modo.rutas => '$_cuantas / ${planes.length}',
                  _Modo.virajes => 'Aciertos: ${_aciertos[pista] ?? 0} de ${_hechos[pista] ?? 0}',
                  _Modo.destinos => '${rondaDestinos.hechas} / ${rondaDestinos.total}',
                },
                key: const Key('armarProgreso'),
                style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          if (c.maxWidth > 760) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: _mapa()),
                const SizedBox(width: 20),
                SizedBox(width: 360, child: SingleChildScrollView(child: _panel())),
              ]),
            );
          }
          if (modo == _Modo.destinos) {
            // Se contesta y se explora sobre el mapa: se queda fijo arriba.
            return Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(height: c.maxHeight * 0.45, child: _mapa()),
                const SizedBox(height: 14),
                Expanded(child: SingleChildScrollView(child: _panel())),
              ]),
            );
          }
          return ListView(padding: const EdgeInsets.all(14), children: [
            SizedBox(height: 440, child: _mapa()),
            const SizedBox(height: 14),
            _panel(),
          ]);
        }),
      ),
    );
  }

  Widget _mapa() => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: LayoutBuilder(builder: (context, c) {
          if (modo == _Modo.destinos) return _mapaFir(_VistaFir(pista, c.biggest));
          final vista = _VistaSid(pista, c.biggest);
          return GestureDetector(
            key: const Key('armarMapa'),
            onTapUp: memoria || modo != _Modo.rutas
                ? null
                : (d) {
                    final n = vista.cercano(d.localPosition);
                    if (n != null) _marcar(n);
                  },
            child: AnimatedBuilder(
              animation: anim,
              builder: (_, _) => CustomPaint(
                size: Size.infinite,
                painter: _pintor(vista),
              ),
            ),
          );
        }),
      );

  _PintorArmar _pintor(_VistaSid vista) => switch (modo) {
        _Modo.puntos => _PintorArmar(
            vista: vista,
            sid: sid,
            nombres: !memoria || ronda.terminada,
            foco: ronda.terminada ? null : ronda.actual,
            resuelto: ronda.resuelto,
            fallado: ronda.fallado,
            sabidos: {...ronda.sabidos},
            trazas: true,
          ),
        _Modo.rutas => _pintorRuta(vista, sid, marcada, revision,
            vuelo: vuelo, t: anim.value, nombres: !memoria || listo, pistas: !memoria || revision != null, verCarta: verCarta),
        _Modo.virajes => _pintorVirajes(vista, avion.salida, revisionVirajes, vuelo: vuelo, t: anim.value, nombres: !memoria || listo, verCarta: verCarta),
        _Modo.destinos => throw StateError('usa _mapaFir'),
      };

  /// Mapa de la FIR: se toca el final de una SID o los puntos, según la pregunta.
  Widget _mapaFir(_VistaFir vista) => GestureDetector(
        key: const Key('destinosMapa'),
        onTapUp: (d) {
          if (rondaDestinos.terminada) return;
          final n = rondaDestinos.actual.punto != null
              ? vista.cercano(d.localPosition, {for (final s in sidsDe(pista)) s.nombre: vista.finDe(s)})
              : vista.cercano(d.localPosition, {for (final p in puntosDestino) p: vista.fir(p)});
          if (n != null) _elegirDestino(n);
        },
        child: AnimatedBuilder(animation: anim, builder: (_, _) => CustomPaint(size: Size.infinite, painter: _pintorFir(vista))),
      );

  _PintorFir _pintorFir(_VistaFir vista) {
    final q = rondaDestinos.terminada ? null : rondaDestinos.actual;
    final nombres = !memoria || listo || q == null;
    List<_TramoFir> abanico(Sid s, Iterable<String> puntos, Color col, {bool punteado = true}) => [
          for (final p in puntos) (camino: [mapaSid(pista).puntos[s.fin]!, firEnMapa(p, pista)], color: col, punteado: punteado),
        ];

    if (!destinoRevisado) {
      final x = _explorada == null ? null : sidPorNombre(_explorada!);
      final verPunto = q?.punto != null && !memoria && x == null; // de memoria no se enseña dónde queda
      return _PintorFir(
        vista: vista,
        nombres: nombres,
        foco: verPunto ? q!.punto : null,
        puntos: {
          if (verPunto) q!.punto!: _acento,
          for (final p in x == null ? elegidas : destinosSid[x.nombre]!) p: _acento,
        },
        salidas: {if (x != null) x.nombre: _acento},
        tramos: x == null ? const [] : [(camino: mapaSid(pista).vuelo(x), color: _acento, punteado: false), ...abanico(x, destinosSid[x.nombre]!, _acento)],
      );
    }

    final bien = q!.correcta(elegidas);
    if (q.punto case final punto?) {
      final elegida = sidPorNombre(elegidas.first)!;
      final buenas = bien ? [elegida] : sidsHacia(punto, pista);
      return _PintorFir(
        vista: vista,
        nombres: nombres,
        foco: listo ? punto : null,
        puntos: {if (listo) punto: bien ? _bien : _acento},
        salidas: {
          if (listo && !bien) elegida.nombre: _mal,
          if (listo) for (final s in buenas) s.nombre: bien ? _bien : _acento,
        },
        tramos: [if (listo && !bien) for (final s in buenas) (camino: vueloHasta(s, punto), color: _acento, punteado: true)],
        vuelo: vuelo,
        colorVuelo: bien ? _bien : _mal,
        t: anim.value,
      );
    }
    // Se preguntaron los puntos: verde el que dijo bien, punteado el que faltó.
    final s = q.sid!, suyos = destinosSid[s.nombre]!;
    return _PintorFir(
      vista: vista,
      nombres: nombres,
      puntos: {
        if (listo) for (final p in {...suyos, ...elegidas}) p: !suyos.contains(p) ? _mal : (elegidas.contains(p) ? _bien : _acento),
      },
      salidas: {s.nombre: _bien},
      tramos: [
        if (listo) ...[
          ...abanico(s, suyos.where(elegidas.contains), _bien, punteado: false),
          ...abanico(s, suyos.where((p) => !elegidas.contains(p)), _acento),
        ],
      ],
      vuelo: vuelo,
      t: anim.value,
    );
  }

  Widget _panel() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OutlinedButton.icon(
          key: const Key('pruebaIniciar'),
          onPressed: volando ? null : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PruebaSidScreen(semilla: widget.semilla))),
          style: OutlinedButton.styleFrom(foregroundColor: _acento, side: const BorderSide(color: _acento), padding: const EdgeInsets.symmetric(vertical: 14)),
          icon: const Icon(Icons.school_outlined),
          label: const Text('Iniciar prueba definitiva'),
        ),
        const SizedBox(height: 14),
        SegmentedButton<String>(
          key: const Key('armarPista'),
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: '36', label: Text('Pista 36')),
            ButtonSegment(value: '18', label: Text('Pista 18')),
          ],
          selected: {pista},
          onSelectionChanged: volando ? null : (v) => _cambiarPista(v.first),
        ),
        const SizedBox(height: 10),
        SegmentedButton<_Modo>(
          key: const Key('armarModo'),
          showSelectedIcon: false,
          // Cuatro nombres sin icono: así caben en el teléfono.
          style: const ButtonStyle(padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6))),
          segments: const [
            ButtonSegment(value: _Modo.puntos, label: Text('Puntos')),
            ButtonSegment(value: _Modo.rutas, label: Text('Rutas')),
            ButtonSegment(value: _Modo.virajes, label: Text('Virajes')),
            ButtonSegment(value: _Modo.destinos, label: Text('Destinos')),
          ],
          selected: {modo},
          onSelectionChanged: volando
              ? null
              : (v) => setState(() {
                    _limpiar();
                    modo = v.first;
                  }),
        ),
        // Cambiar este modo empieza de nuevo: así no se responde viendo y se cuenta de memoria.
        SwitchListTile(
          key: const Key('armarMemoria'),
          contentPadding: EdgeInsets.zero,
          title: const Text('De memoria', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
          subtitle: Text('Oculta ${modo == _Modo.destinos ? 'nombres y recuadro' : 'los nombres del mapa'} y empieza de nuevo', style: const TextStyle(color: Colors.white54, fontSize: 12)),
          value: memoria,
          onChanged: volando
              ? null
              : (v) => setState(() {
                    _siguienteAvion();
                    _aciertos.clear();
                    _hechos.clear();
                    _rondas.clear();
                    _rondasDestinos.clear();
                    memoria = v;
                  }),
        ),
        const SizedBox(height: 8),
        switch (modo) {
          _Modo.puntos => _panelPuntos(),
          _Modo.rutas => _panelRutas(),
          _Modo.virajes => _panelVirajes(),
          _Modo.destinos => _panelDestinos(),
        },
      ]);

  Widget _panelPuntos() {
    final q = ronda;
    if (q.terminada) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _aviso(const Key('puntosFin'), memoria ? '✓ Se sabe los ${puntos.length} puntos de memoria.' : '✓ Completó los ${puntos.length} puntos viendo los nombres. Ahora encienda «De memoria».', _bien),
        const SizedBox(height: 12),
        if (memoria) ...[
          FilledButton.icon(key: const Key('puntosARutas'), onPressed: () => setState(() => modo = _Modo.rutas), icon: const Icon(Icons.route), label: const Text('Pasar a las rutas')),
          const SizedBox(height: 8),
        ],
        OutlinedButton.icon(key: const Key('puntosOtraRonda'), onPressed: () => setState(() => _rondas.remove(pista)), icon: const Icon(Icons.replay, size: 18), label: const Text('Otra ronda')),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('¿Cómo se llama el punto señalado?', style: TextStyle(color: _acento, fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final n in puntos)
          ActionChip(
            key: Key('punto_$n'),
            label: Text(n),
            onPressed: q.resuelto || n == q.fallado ? null : () => setState(() => q.responder(n)),
          ),
      ]),
      const SizedBox(height: 16),
      if (q.resuelto) ...[
        _aviso(
          const Key('puntosResultado'),
          '${q.visto ? 'Es' : '✓ Correcto: es'} ${q.actual}. En la tabla de la carta lo llevan: ${sidsPor(q.actual, pista).map((s) => s.escrito).join(', ')}.',
          q.visto ? _acento : _bien,
        ),
        const SizedBox(height: 12),
        FilledButton.icon(key: const Key('puntosSiguiente'), onPressed: () => setState(q.siguiente), icon: const Icon(Icons.arrow_forward), label: const Text('Siguiente')),
      ] else ...[
        if (q.fallado != null) ...[
          _aviso(const Key('puntosResultado'), '✗ No es ${q.fallado}: ese es el que está en rojo. Pruebe otra vez.', _mal),
          const SizedBox(height: 12),
        ],
        OutlinedButton(key: const Key('puntosVer'), onPressed: () => setState(q.ver), child: const Text('Ver cuál es')),
        const SizedBox(height: 8),
        const Text('El que no salga a la primera vuelve a salir al final.', style: TextStyle(color: Colors.white54, fontSize: 12)),
      ],
    ]);
  }

  Widget _panelRutas() {
    final r = revision;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _fichaPlan(plan, pista),
      const SizedBox(height: 16),
      _titulo('Su ruta'),
      _rutaMarcada(pista, marcada, listo ? revision : null),
      const SizedBox(height: 16),
      if (r == null) ..._armado() else if (volando) const Text('Volando su ruta…', style: TextStyle(color: Colors.white70)) else ..._resultado(r),
      const SizedBox(height: 20),
      _titulo('Elegir otra salida'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final p in planes)
          ChoiceChip(
            key: Key('armarElegir_${p.sid}'),
            label: Text('${p.salida.escrito}${logradas.contains(p.sid) ? ' ✓' : ''}'),
            selected: p == plan,
            showCheckmark: false,
            onSelected: volando ? null : (_) => _poner(p),
          ),
      ]),
    ]);
  }

  Widget _panelVirajes() {
    final r = revisionVirajes;
    final s = avion.salida;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _fichaAvion(avion),
      const SizedBox(height: 16),
      const Text('¿Qué hace después de despegar?', style: TextStyle(color: _acento, fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      _virajesDichos(s, dichos),
      const SizedBox(height: 14),
      if (r == null) ...[
        _botonesGiro(dichos, (g) => setState(() => dichos.add(g))),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('virajesComprobar'),
          onPressed: dichos.isEmpty ? null : _comprobarVirajes,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          icon: const Icon(Icons.flight_takeoff),
          label: const Text('Comprobar', style: TextStyle(fontSize: 16)),
        ),
        const SizedBox(height: 8),
        OutlinedButton(key: const Key('virajesDeshacer'), onPressed: dichos.isEmpty ? null : () => setState(dichos.removeLast), child: const Text('Deshacer')),
      ] else if (volando)
        const Text('Volando lo que usted dijo…', style: TextStyle(color: Colors.white70))
      else ...[
        _aviso(const Key('virajesResultado'), '${r.correcta ? '✓ Correcto' : '✗ Incorrecto'}. ${r.mensaje}', r.correcta ? _bien : _mal),
        if (verCarta) ...[
          const SizedBox(height: 12),
          _aviso(const Key('virajesCorrecta'), 'La ${s.escrito} ${describirVirajes(s)}.', _acento),
        ],
        const SizedBox(height: 12),
        FilledButton.icon(key: const Key('virajesOtro'), onPressed: () => setState(_siguienteAvion), icon: const Icon(Icons.shuffle), label: const Text('Otro avión')),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: OutlinedButton.icon(key: const Key('virajesRepetir'), onPressed: () => setState(_limpiar), icon: const Icon(Icons.replay, size: 18), label: const Text('Repetir'))),
          if (!r.correcta && !verCarta) ...[
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(key: const Key('virajesVer'), onPressed: () => setState(() => verCarta = true), child: const Text('Ver la correcta'))),
          ],
        ]),
      ],
    ]);
  }

  Widget _panelDestinos() {
    final ronda = rondaDestinos;
    if (ronda.terminada) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _aviso(const Key('destinosFin'), memoria ? '✓ Se sabe los destinos de la pista $pista de memoria.' : '✓ Completó la ronda viendo el recuadro. Ahora encienda «De memoria».', _bien),
        const SizedBox(height: 12),
        OutlinedButton.icon(key: const Key('destinosOtraRonda'), onPressed: () => setState(() => _rondasDestinos.remove(pista)), icon: const Icon(Icons.replay, size: 18), label: const Text('Otra ronda')),
      ]);
    }
    final q = ronda.actual;
    final bien = q.correcta(elegidas);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(q.enunciado, key: const Key('destinosPregunta'), style: const TextStyle(color: _acento, fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      if (listo) ...[
        _aviso(const Key('destinosResultado'), '${bien ? '✓ Correcto' : '✗ Incorrecto'}. ${q.explicacion(elegidas)}', bien ? _bien : _mal),
        const SizedBox(height: 12),
        FilledButton.icon(key: const Key('destinosSiguiente'), onPressed: () => setState(_limpiar), icon: const Icon(Icons.arrow_forward), label: const Text('Siguiente')),
      ] else if (q.punto != null)
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in sidsDe(pista))
            ActionChip(
              key: Key('destino_${s.nombre}'),
              label: Text(s.escrito),
              onPressed: destinoRevisado ? null : () => _elegirDestino(s.nombre),
            ),
        ])
      else ...[
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in puntosDestino)
            FilterChip(
              key: Key('destino_$p'),
              label: Text(p),
              selected: elegidas.contains(p),
              showCheckmark: false,
              onSelected: destinoRevisado ? null : (_) => _elegirDestino(p),
            ),
        ]),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('destinosComprobar'),
          onPressed: elegidas.isEmpty || destinoRevisado ? null : _comprobarDestino,
          icon: const Icon(Icons.check),
          label: const Text('Comprobar'),
        ),
        const SizedBox(height: 8),
        const Text('Marque todos los puntos de esa salida, aquí o en el mapa.', style: TextStyle(color: Colors.white54, fontSize: 12)),
      ],
      const SizedBox(height: 8),
      Text(q.punto != null && !listo ? 'También puede tocar en el mapa el final de la salida. La que falle vuelve al final.' : 'La que falle vuelve a salir al final.', style: const TextStyle(color: Colors.white54, fontSize: 12)),
      if (!memoria) ...[
        const SizedBox(height: 16),
        Container(
          key: const Key('destinosRecuadro'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: _tarjeta, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _titulo('Puntos a los que se dirige · pista $pista'),
            const Text('Toque una salida para verla en el mapa.', style: TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 4),
            for (final s in sidsDe(pista))
              InkWell(
                key: Key('destinosVer_${s.nombre}'),
                borderRadius: BorderRadius.circular(8),
                onTap: destinoRevisado ? null : () => setState(() => _explorada = _explorada == s.nombre ? null : s.nombre),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
                  decoration: BoxDecoration(color: _explorada == s.nombre ? _acento.withValues(alpha: 0.18) : null, borderRadius: BorderRadius.circular(8)),
                  child: _dato(s.escrito, destinosSid[s.nombre]!.join(' · ')),
                ),
              ),
            const SizedBox(height: 8),
            const Text('$notaChuma\n$notaPalas Sale por SERTI.', style: TextStyle(color: Colors.white54, fontSize: 12, height: 1.35)),
          ]),
        ),
      ],
    ]);
  }

  List<Widget> _armado() => [
        Text(memoria ? 'Elija los nombres de los puntos en orden, hasta el final de la salida.' : 'Marque los puntos en orden, en el mapa o aquí, hasta el final de la salida.', style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.3)),
        const SizedBox(height: 10),
        _chipsRuta(pista, marcada, _marcar),
        const SizedBox(height: 8),
        FilledButton.icon(
          key: const Key('armarComprobar'),
          onPressed: marcada.isEmpty ? null : _comprobar,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          icon: const Icon(Icons.flight_takeoff),
          label: const Text('Comprobar', style: TextStyle(fontSize: 16)),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: OutlinedButton(key: const Key('armarDeshacer'), onPressed: marcada.isEmpty ? null : () => setState(marcada.removeLast), child: const Text('Deshacer'))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton(key: const Key('armarBorrar'), onPressed: marcada.isEmpty ? null : () => setState(marcada.clear), child: const Text('Borrar todo'))),
        ]),
      ];

  List<Widget> _resultado(RevisionRuta r) {
    final col = r.correcta ? _bien : _mal;
    return [
      _aviso(const Key('armarResultado'), '${r.correcta ? '✓ Correcto' : '✗ Incorrecto'}. ${r.mensaje}', col),
      if (r.correcta || verCarta) ...[
        const SizedBox(height: 12),
        _titulo('${sid.escrito} en la carta'),
        for (final p in sid.puntos) _dato(p.nombre, datosTramo(p)),
      ],
      const SizedBox(height: 12),
      FilledButton.icon(
        key: const Key('armarOtra'),
        onPressed: () => _poner(_alAzar(plan)),
        icon: const Icon(Icons.shuffle),
        label: const Text('Otra al azar'),
      ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: OutlinedButton.icon(key: const Key('armarRepetir'), onPressed: () => setState(_limpiar), icon: const Icon(Icons.replay, size: 18), label: const Text('Repetir'))),
        if (!r.correcta && !verCarta) ...[
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton(key: const Key('armarVerCarta'), onPressed: () => setState(() => verCarta = true), child: const Text('Ver la correcta'))),
        ],
      ]),
    ];
  }
}

// ---------------------------------------------------------------------------
// Piezas que comparten la práctica y la prueba definitiva
// ---------------------------------------------------------------------------

/// Vuelo rápido: solo para ver por dónde va.
Duration _duracionVuelo(List<P> v) {
  var largo = 0.0;
  for (var i = 1; i < v.length; i++) {
    largo += v[i].dist(v[i - 1]);
  }
  return Duration(milliseconds: (largo / 1000 * 5).clamp(300, 700).round());
}

/// Marca un punto; tocar otra vez el último lo quita.
void _alternar(List<String> marcada, String n) {
  if (marcada.isNotEmpty && marcada.last == n) {
    marcada.removeLast();
  } else if (!marcada.contains(n)) {
    marcada.add(n);
  }
}

Widget _titulo(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(t, style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w700)),
    );

Widget _dato(String nombre, String valor) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 92, child: Text(nombre, style: const TextStyle(color: Colors.white54, fontSize: 13))),
        Expanded(child: Text(valor, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600))),
      ]),
    );

Widget _aviso(Key key, String texto, Color col) => Container(
      key: key,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: col.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10), border: Border.all(color: col)),
      child: Text(texto, style: TextStyle(color: col, fontSize: 14, height: 1.35)),
    );

Widget _fichaPlan(PlanSid p, String pista) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: _tarjeta, borderRadius: BorderRadius.circular(12)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _titulo('Plan de vuelo'),
      Text(p.salida.escrito, key: const Key('armarSid'), style: const TextStyle(color: _acento, fontSize: 30, fontWeight: FontWeight.w900)),
      const SizedBox(height: 6),
      _dato('Indicativo', p.indicativo),
      _dato('Tipo', p.tipo),
      _dato('Salida', 'MDSD, pista $pista'),
      _dato('Destino', p.destino),
      _dato('Ruta', p.ruta),
    ]),
  );

Widget _fichaAvion(PlanSid p) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: _tarjeta, borderRadius: BorderRadius.circular(12)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(p.indicativo, key: const Key('virajesAvion'), style: const TextStyle(color: _acento, fontSize: 30, fontWeight: FontWeight.w900)),
      const SizedBox(height: 6),
      _dato('Aerolínea', aerolineaDe(p)?.nombre ?? ''),
      _dato('Tipo', p.tipo),
      _dato('Destino', p.destino),
      _dato('Ruta', p.ruta),
    ]),
  );

Widget _rutaMarcada(String pista, List<String> marcada, [RevisionRuta? r]) {
  return Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
    Text('Pista $pista', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
    for (final (i, n) in marcada.indexed) ...[
      const Icon(Icons.chevron_right, size: 18, color: Colors.white38),
      Text(
        n,
        key: Key('armarRuta_$i'),
        style: TextStyle(
          color: r == null ? _acento : (i < r.bien ? _bien : (i == r.bien ? _mal : Colors.white38)),
          fontWeight: FontWeight.w700,
          decoration: r != null && i == r.bien ? TextDecoration.lineThrough : null,
          decorationColor: _mal,
        ),
      ),
    ],
  ]);
}

Widget _chipsRuta(String pista, List<String> marcada, void Function(String) alTocar) => Wrap(spacing: 8, runSpacing: 8, children: [
      for (final n in puntosSid(pista))
        FilterChip(
          key: Key('armarPunto_$n'),
          label: Text(n),
          selected: marcada.contains(n),
          showCheckmark: false,
          onSelected: marcada.contains(n) && marcada.last != n ? null : (_) => alTocar(n),
        ),
    ]);

/// «Despega > Izquierda > Derecha > hasta IPSIX».
Widget _virajesDichos(Sid s, List<GiroSalida> dichos) => Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
    const Text('Despega', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
    for (final (i, g) in dichos.indexed) ...[
      const Icon(Icons.chevron_right, size: 18, color: Colors.white38),
      Text(g == GiroSalida.rumboPista ? 'Recto' : g.nombre, key: Key('viraje_dicho_$i'), style: const TextStyle(color: _acento, fontWeight: FontWeight.w700)),
    ],
    const Icon(Icons.chevron_right, size: 18, color: Colors.white38),
    Text('hasta ${s.fin}', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
  ]);

Widget _botonesGiro(List<GiroSalida> dichos, void Function(GiroSalida) alDecir) {
  final otro = !dichos.contains(GiroSalida.rumboPista) && dichos.length < 4;
  Widget giro(GiroSalida g, IconData icono, bool puede) => FilledButton.tonalIcon(
        key: Key('viraje_${g.name}'),
        onPressed: puede ? () => alDecir(g) : null,
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
        icon: Icon(icono),
        label: Text(g == GiroSalida.rumboPista ? 'Recto, sin virajes' : g.nombre),
      );
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Row(children: [
      Expanded(child: giro(GiroSalida.izquierda, Icons.turn_left, otro)),
      const SizedBox(width: 8),
      Expanded(child: giro(GiroSalida.derecha, Icons.turn_right, otro)),
    ]),
    const SizedBox(height: 8),
    giro(GiroSalida.rumboPista, Icons.straight, dichos.isEmpty),
    const SizedBox(height: 8),
    const Text('Diga todos los virajes, en orden. Menos de 10° cuenta como recto.', style: TextStyle(color: Colors.white54, fontSize: 12)),
  ]);
}

/// Mapa con la ruta marcada y, si ya se comprobó, lo que voló el avión.
_PintorArmar _pintorRuta(_VistaSid vista, Sid sid, List<String> marcada, RevisionRuta? r,
    {required List<P> vuelo, required double t, bool nombres = true, bool pistas = true, bool verCarta = false}) {
  // Hay un punto equivocado o de más.
  final malo = r != null && (r.fallo == FalloRuta.punto || r.fallo == FalloRuta.sobra);
  return _PintorArmar(
    vista: vista,
    sid: sid,
    marcada: [...marcada],
    fallado: malo && t >= 1 ? marcada[r.bien] : null,
    quiebre: !malo ? null : (r.bien == 0 ? vista.mapa.finPista : vista.mapa.puntos[marcada[r.bien - 1]]!),
    corta: r?.fallo == FalloRuta.corta,
    vuelo: vuelo,
    t: t,
    nombres: nombres,
    pistas: pistas,
    verCarta: verCarta,
  );
}

/// Mapa de los virajes: la salida se enseña cuando el avión termina.
_PintorArmar _pintorVirajes(_VistaSid vista, Sid sid, RevisionVirajes? r,
    {required List<P> vuelo, required double t, bool nombres = true, bool verCarta = false}) {
  final listo = r != null && t >= 1;
  return _PintorArmar(
    vista: vista,
    sid: sid,
    marcada: listo ? [for (final p in sid.puntos) p.nombre] : const [],
    fallado: listo ? r.punto : null,
    quiebre: vista.mapa.puntos[r?.punto],
    vuelo: vuelo,
    t: t,
    nombres: nombres,
    verCarta: verCarta,
  );
}

/// Encaje del mapa de la carta en la pantalla, con el norte arriba.
class _VistaSid {
  final String pista;
  final Size size;
  late final List<String> puntos = puntosSid(pista);
  late final SalidasSid mapa = mapaSid(pista);
  late final double _esc, _x, _y;

  _VistaSid(this.pista, this.size) {
    final ps = [for (final n in puntos) mapa.puntos[n]!];
    final x0 = ps.map((p) => p.x).reduce(min), x1 = ps.map((p) => p.x).reduce(max);
    final y0 = ps.map((p) => p.y).reduce(min), y1 = ps.map((p) => p.y).reduce(max);
    // Márgenes para los nombres: a la derecha van más anchos.
    const izq = 34.0, der = 60.0, arr = 44.0, aba = 30.0;
    _esc = max(1e-6, min((size.width - izq - der) / (x1 - x0), (size.height - arr - aba) / (y1 - y0)));
    _x = izq + (size.width - izq - der - (x1 - x0) * _esc) / 2 - x0 * _esc;
    _y = arr + (size.height - arr - aba - (y1 - y0) * _esc) / 2 + y1 * _esc;
  }

  Offset aPantalla(P p) => Offset(_x + p.x * _esc, _y - p.y * _esc);
  Offset punto(String n) => aPantalla(mapa.puntos[n]!);
  Offset geo(List<double> c) {
    final ref = coordenadasSid['RW$pista']!;
    return aPantalla(P(-(c[1] - ref[1]) * 60 * 1852 * cos(ref[0] * pi / 180), (c[0] - ref[0]) * 60 * 1852));
  }

  /// Punto de la carta más cercano al toque (null si queda lejos).
  String? cercano(Offset o) {
    final n = puntos.reduce((a, b) => (punto(a) - o).distance <= (punto(b) - o).distance ? a : b);
    return (punto(n) - o).distance <= 30 ? n : null;
  }
}

class _PintorArmar extends CustomPainter {
  final _VistaSid vista;
  final Sid sid;
  final List<String> marcada;
  final List<P> vuelo;

  /// Donde lo volado deja de estar bien: de ahí en adelante va en rojo.
  final P? quiebre;

  /// La ruta marcada se queda corta.
  final bool corta;
  final double t;
  final bool nombres, verCarta;

  /// Enseñar en el mapa lo que se va marcando.
  final bool pistas;

  /// El punto que se pregunta (modo puntos), el equivocado y los que ya salieron.
  final String? foco, fallado;
  final bool resuelto;
  final Set<String> sabidos;

  /// Dibujar las rutas de todas las SID de la pista, como en la carta.
  final bool trazas;
  _PintorArmar({
    required this.vista,
    required this.sid,
    this.marcada = const [],
    this.quiebre,
    this.corta = false,
    this.foco,
    this.fallado,
    this.resuelto = false,
    this.sabidos = const {},
    this.trazas = false,
    this.vuelo = const [],
    this.t = 0,
    required this.nombres,
    this.pistas = true,
    this.verCarta = false,
  });

  void _linea(Canvas c, List<Offset> l, Color col, double ancho) {
    final p = Path()..addPolygon(l, false);
    c.drawPath(p, Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = ancho
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round);
  }

  void _punteada(Canvas c, List<Offset> l, Color col) {
    for (var i = 1; i < l.length; i++) {
      final v = l[i] - l[i - 1];
      for (var d = 0.0; d < v.distance; d += 11) {
        _linea(c, [l[i - 1] + v * (d / v.distance), l[i - 1] + v * (min(d + 6, v.distance) / v.distance)], col, 2);
      }
    }
  }

  @override
  void paint(Canvas c, Size size) {
    c.drawRect(Offset.zero & size, Paint()..color = _pasto);
    final costa = [for (final p in costaSid) vista.geo(p)];
    final mar = Path()..moveTo(-1, size.height + 1);
    mar.lineTo(-1, costa.first.dy + costa.first.dx * 0.9); // sigue al suroeste
    for (final p in costa) {
      mar.lineTo(p.dx, p.dy);
    }
    mar
      ..lineTo(size.width + 1, costa.last.dy)
      ..lineTo(size.width + 1, size.height + 1)
      ..close();
    c.drawPath(mar, Paint()..color = const Color(0xFF17394A));
    _texto(c, 'Norte arriba · costa aproximada', Offset(size.width / 2, 14), color: Colors.white54, tam: 12);

    if (trazas) {
      // En un solo trazo: así los tramos que comparten varias SID no se ven más fuertes.
      final todas = Path();
      for (final s in vista.mapa.lista) {
        todas.addPolygon([for (final p in vista.mapa.vuelo(s)) vista.aPantalla(p)], false);
      }
      c.drawPath(todas, Paint()
        ..color = const Color(0xFF7F9A9C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round);
    }

    // Pista: al menos 22 px para que se vea.
    final umbral = vista.aPantalla(vista.mapa.umbral);
    final finReal = vista.aPantalla(vista.mapa.finPista);
    final dir = (finReal - umbral) / (finReal - umbral).distance;
    final fin = umbral + dir * max(22, (finReal - umbral).distance);
    c.drawLine(umbral, fin, Paint()
      ..color = const Color(0xFF9E9E9E)
      ..strokeWidth = 7);
    _texto(c, vista.pista, umbral - dir * 25, tam: 12);

    if (verCarta) _punteada(c, [umbral, for (final p in sid.puntos) vista.punto(p.nombre)], _acento);

    if (vuelo.isEmpty && pistas) {
      _punteada(c, [umbral, for (final n in marcada) vista.punto(n)], Colors.white);
    }

    // Puntos: estrella de la carta, nombre y orden en que se marcó.
    for (final n in vista.puntos) {
      final o = vista.punto(n);
      final i = pistas ? marcada.indexOf(n) : -1;
      final mal = n == fallado;
      final enFoco = n == foco;
      final col = mal
          ? _mal
          : enFoco
              ? (resuelto ? _bien : _acento)
              : (i >= 0 ? _acento : (sabidos.contains(n) ? _bien : const Color(0xFF90CAF9)));
      final e = Path();
      for (var k = 0; k < 8; k++) {
        final rad = k.isEven ? 8.0 : 3.0;
        final q = o + Offset(cos(k * pi / 4), sin(k * pi / 4)) * rad;
        k == 0 ? e.moveTo(q.dx, q.dy) : e.lineTo(q.dx, q.dy);
      }
      c.drawPath(e..close(), Paint()..color = col);
      if (nombres || i >= 0 || mal || (enFoco && resuelto)) {
        _nombre(c, n, o, col);
      } else if (enFoco) {
        _texto(c, '?', o + const Offset(0, -26), color: col, tam: 20, peso: FontWeight.w900);
      }
      if (mal || enFoco) {
        c.drawCircle(o, 14, Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5);
      }
    }

    if (vuelo.length < 2) {
      _avion(c, umbral, atan2(dir.dy, dir.dx), Colors.white, tam: 15);
      return;
    }

    // Lo volado: verde hasta el último punto bueno y rojo después.
    final l = vuelo.map(vista.aPantalla).toList();
    var corte = l.length - 1;
    if (quiebre case final bueno?) {
      corte = 0;
      for (var i = 1; i < vuelo.length; i++) {
        if (vuelo[i].dist(bueno) < vuelo[corte].dist(bueno)) corte = i;
      }
    }
    final (pos, ang) = _sobre(l, t);
    var falta = [for (var i = 1; i < l.length; i++) (l[i] - l[i - 1]).distance].fold(0.0, (a, b) => a + b) * t;
    final verde = [l.first], rojo = <Offset>[];
    for (var i = 1; i < l.length && falta > 0; i++) {
      final d = (l[i] - l[i - 1]).distance;
      final q = d <= falta ? l[i] : Offset.lerp(l[i - 1], l[i], falta / d)!;
      if (i <= corte) {
        verde.add(q);
      } else {
        if (rojo.isEmpty) rojo.add(l[i - 1]);
        rojo.add(q);
      }
      falta -= d;
    }
    if (verde.length > 1) _linea(c, verde, _bien, 3.5);
    if (rojo.length > 1) _linea(c, rojo, _mal, 3.5);
    _avion(c, pos, ang, Colors.white, tam: 15);
    if (t >= 1 && corta) {
      _texto(c, '¿y después?', pos + const Offset(0, 26), color: _mal, tam: 13);
    }
  }

  /// El nombre va a la derecha, menos donde taparía a un vecino.
  void _nombre(Canvas c, String n, Offset o, Color col) {
    final tp = TextPainter(
      text: TextSpan(text: n, style: TextStyle(color: col, fontSize: 12, fontWeight: FontWeight.w700)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, switch (n) {
      'BACES' when vista.pista == '18' => o + Offset(-tp.width - 18, -tp.height / 2),
      'NUBIX' when vista.pista == '18' => o + Offset(18, -tp.height / 2),
      'REXOL' => o + Offset(-tp.width - 18, -tp.height / 2),
      'SD201' || 'SD204' => o + Offset(-tp.width / 2, 11),
      'OVUNA' || 'NUBIX' || 'BRURY' || 'SD205' => o + Offset(-tp.width / 2, -12 - tp.height),
      'SD216' => o + Offset(-tp.width / 2, 11),
      'SD214' => o + Offset(-tp.width * 0.75, 10),
      _ => o + Offset(18, -tp.height / 2),
    });
  }

  @override
  bool shouldRepaint(_PintorArmar o) => true;
}
