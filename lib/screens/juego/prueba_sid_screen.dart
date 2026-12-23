// «Prueba definitiva» de las cartas de salida (ver lib/juego/torre/prueba_sid.dart).
// Una pregunta a la vez, sin nombres en el mapa. Al comprobar, el avión vuela lo
// contestado y queda marcada como buena o mala. Al final sale la nota y se
// repasa cada pregunta sobre el mapa.

part of 'ejercicios_salidas_screen.dart';

class PruebaSidScreen extends StatefulWidget {
  /// Semilla para las pruebas (null = al azar).
  final int? semilla;
  const PruebaSidScreen({super.key, this.semilla});

  @override
  State<PruebaSidScreen> createState() => _PruebaSidScreenState();
}

class _PruebaSidScreenState extends State<PruebaSidScreen> with SingleTickerProviderStateMixin {
  late final Random azar = Random(widget.semilla);
  late List<PreguntaSid> preguntas = armarPrueba(azar);

  /// Pregunta en curso; al terminar, la que se repasa.
  int actual = 0;
  bool terminada = false;

  /// La pregunta en curso ya se contestó: no se puede cambiar.
  bool revisada = false;
  List<P> vuelo = const [];
  late final AnimationController anim = AnimationController(vsync: this)
    ..addStatusListener((e) {
      if (e == AnimationStatus.completed) setState(() {});
    });

  @override
  void dispose() {
    anim.dispose();
    super.dispose();
  }

  PreguntaSid get q => preguntas[actual];

  /// Se puede enseñar la corrección: ya se contestó y el avión terminó.
  bool get listo => revisada && anim.isCompleted;

  /// Preguntas ya corregidas.
  Iterable<PreguntaSid> get _hechas => preguntas.take(terminada ? preguntas.length : actual + (listo ? 1 : 0));

  void _comprobar() {
    revisada = true;
    _volar();
  }

  /// Vuela lo contestado en la pregunta actual, si es de un avión.
  void _volar() {
    final s = q.plan?.salida;
    setState(() => vuelo = s == null || !q.contestada
        ? const []
        : q.tipo == TipoPregunta.rutas
            ? vueloMarcado(s, q.marcada, revisarRuta(s, q.marcada))
            : revisarVirajes(s, q.dichos).vuelo);
    if (vuelo.isEmpty || MediaQuery.of(context).disableAnimations) {
      anim.value = 1;
    } else {
      anim.duration = _duracionVuelo(vuelo);
      anim.forward(from: 0);
    }
  }

  void _siguiente() {
    if (actual + 1 == preguntas.length) {
      terminada = true;
      _repasar(max(0, preguntas.indexWhere((p) => !p.correcta)));
      return;
    }
    anim.reset();
    setState(() {
      actual++;
      revisada = false;
      vuelo = const [];
    });
  }

  void _repasar(int i) {
    actual = i;
    _volar();
  }

  void _otra() {
    anim.reset();
    setState(() {
      preguntas = armarPrueba(azar);
      actual = 0;
      terminada = revisada = false;
      vuelo = const [];
    });
  }

  Future<void> _salir() async {
    final si = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Salir de la prueba?'),
        content: const Text('Se pierde lo que lleva contestado.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Seguir')),
          TextButton(key: const Key('pruebaSalir'), onPressed: () => Navigator.pop(c, true), child: const Text('Salir')),
        ],
      ),
    );
    if ((si ?? false) && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: terminada,
        onPopInvokedWithResult: (salio, _) {
          if (!salio) _salir();
        },
        child: Scaffold(
          backgroundColor: _fondo,
          appBar: AppBar(
            backgroundColor: _tarjeta,
            foregroundColor: Colors.white,
            title: const Text('Prueba definitiva'),
            actions: [
              if (!terminada)
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Row(children: [
                    Text('✓ ${_hechas.where((p) => p.correcta).length}', key: const Key('pruebaBuenas'), style: const TextStyle(color: _bien, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 10),
                    Text('✗ ${_hechas.where((p) => !p.correcta).length}', key: const Key('pruebaMalas'), style: const TextStyle(color: _mal, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 14),
                    Text('${actual + 1} / ${preguntas.length}', key: const Key('pruebaAvance'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                  ]),
                ),
            ],
            // Una marca por pregunta: verde la buena, roja la mala.
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(10),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Row(children: [
                  for (final (i, p) in preguntas.indexed)
                    Expanded(
                      child: Container(
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 1.5),
                        decoration: BoxDecoration(
                          color: i < _hechas.length ? (p.correcta ? _bien : _mal) : (i == actual ? _acento : Colors.white24),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          ),
          body: SafeArea(
            child: LayoutBuilder(builder: (context, c) {
              // La llave devuelve el panel arriba con cada pregunta y con su corrección,
              // pero no al repasar.
              final panel = SingleChildScrollView(key: ValueKey(terminada ? 'nota' : '$actual $listo'), child: terminada ? _nota() : _pregunta());
              if (c.maxWidth > 760) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(child: _mapa()),
                    const SizedBox(width: 20),
                    SizedBox(width: 360, child: panel),
                  ]),
                );
              }
              // En el teléfono el mapa se queda fijo arriba.
              return Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(height: c.maxHeight * 0.42, child: _mapa()),
                  const SizedBox(height: 14),
                  Expanded(child: panel),
                ]),
              );
            }),
          ),
        ),
      );

  Widget _mapa() => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: LayoutBuilder(builder: (context, c) {
          final vista = _VistaSid(q.pista, c.biggest);
          return AnimatedBuilder(animation: anim, builder: (_, _) => CustomPaint(size: Size.infinite, painter: _pintor(vista)));
        }),
      );

  _PintorArmar _pintor(_VistaSid vista) {
    final s = q.plan?.salida ?? sidsDe(q.pista).first;
    if (q.tipo == TipoPregunta.puntos) {
      return _PintorArmar(
        vista: vista,
        sid: s,
        nombres: listo,
        foco: q.punto,
        resuelto: listo,
        fallado: listo && !q.correcta ? q.nombre : null,
        trazas: true,
      );
    }
    if (!revisada || !q.contestada) return _PintorArmar(vista: vista, sid: s, nombres: listo, pistas: false, verCarta: listo);
    final corregir = listo && !q.correcta;
    return q.tipo == TipoPregunta.rutas
        ? _pintorRuta(vista, s, q.marcada, revisarRuta(s, q.marcada), vuelo: vuelo, t: anim.value, nombres: listo, verCarta: corregir)
        : _pintorVirajes(vista, s, revisarVirajes(s, q.dichos), vuelo: vuelo, t: anim.value, nombres: listo, verCarta: corregir);
  }

  Widget _enunciado(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(t, style: const TextStyle(color: _acento, fontSize: 20, fontWeight: FontWeight.w800)),
      );

  Widget _correccion() => _aviso(const Key('pruebaExplicacion'), '${q.correcta ? '✓ Correcto' : '✗ Incorrecto'}. ${q.explicacion}', q.correcta ? _bien : _mal);

  /// Ya contestada: la corrección va arriba, para que se vea sin bajar.
  Widget _corregida() {
    final ultima = actual + 1 == preguntas.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('${q.tipo.nombre} · pista ${q.pista}'),
      _correccion(),
      const SizedBox(height: 12),
      FilledButton.icon(
        key: const Key('pruebaSiguiente'),
        onPressed: _siguiente,
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
        icon: Icon(ultima ? Icons.flag : Icons.arrow_forward),
        label: Text(ultima ? 'Ver la nota' : 'Siguiente', style: const TextStyle(fontSize: 16)),
      ),
      const SizedBox(height: 16),
      ...switch (q.tipo) {
        TipoPregunta.puntos => const <Widget>[],
        TipoPregunta.rutas => [
            _titulo('Su ruta'),
            _rutaMarcada(q.pista, q.marcada, revisarRuta(q.plan!.salida, q.marcada)),
            const SizedBox(height: 16),
            _fichaPlan(q.plan!, q.pista),
          ],
        TipoPregunta.virajes => [
            _titulo('Lo que usted dijo'),
            _virajesDichos(q.plan!.salida, q.dichos),
            const SizedBox(height: 16),
            _fichaAvion(q.plan!),
          ],
      },
    ]);
  }

  Widget _pregunta() {
    if (listo) return _corregida();
    final libre = !revisada;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('${q.tipo.nombre} · pista ${q.pista}'),
      ...switch (q.tipo) {
        TipoPregunta.puntos => [
            _enunciado('¿Cómo se llama el punto señalado?'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final n in puntosSid(q.pista))
                ChoiceChip(key: Key('punto_$n'), label: Text(n), selected: q.nombre == n, showCheckmark: false, onSelected: (_) => libre ? setState(() => q.nombre = n) : null),
            ]),
          ],
        TipoPregunta.rutas => [
            _fichaPlan(q.plan!, q.pista),
            const SizedBox(height: 16),
            _enunciado('Arme la salida, punto por punto'),
            _rutaMarcada(q.pista, q.marcada),
            const SizedBox(height: 12),
            _chipsRuta(q.pista, q.marcada, (n) => libre ? setState(() => _alternar(q.marcada, n)) : null),
          ],
        TipoPregunta.virajes => [
            _fichaAvion(q.plan!),
            const SizedBox(height: 16),
            _enunciado('¿Qué hace después de despegar?'),
            _virajesDichos(q.plan!.salida, q.dichos),
            const SizedBox(height: 14),
            _botonesGiro(q.dichos, (g) => libre ? setState(() => q.dichos.add(g)) : null),
          ],
      },
      const SizedBox(height: 16),
      FilledButton.icon(
        key: const Key('pruebaComprobar'),
        onPressed: libre && q.contestada ? _comprobar : null,
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
        icon: Icon(q.plan == null ? Icons.check : Icons.flight_takeoff),
        label: const Text('Comprobar', style: TextStyle(fontSize: 16)),
      ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: OutlinedButton(key: const Key('pruebaBorrar'), onPressed: libre && q.contestada ? () => setState(q.borrar) : null, child: const Text('Borrar'))),
        const SizedBox(width: 8),
        Expanded(child: OutlinedButton(key: const Key('pruebaBlanco'), onPressed: q.contestada || !libre ? null : _comprobar, child: const Text('Dejar en blanco'))),
      ]),
      const SizedBox(height: 8),
      const Text('Una sola respuesta: después de comprobar no se cambia. En blanco cuenta como mala.', style: TextStyle(color: Colors.white54, fontSize: 12)),
    ]);
  }

  Widget _nota() {
    String cuenta(bool Function(PreguntaSid) f) {
      final l = preguntas.where(f);
      return '${l.where((p) => p.correcta).length} de ${l.length}';
    }

    final bien = preguntas.where((p) => p.correcta).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: _tarjeta, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _titulo('Su nota'),
          Text('$bien de ${preguntas.length} · ${(bien * 100 / preguntas.length).round()} %', key: const Key('pruebaNota'), style: const TextStyle(color: _acento, fontSize: 30, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          for (final p in const ['36', '18']) _dato('Pista $p', cuenta((x) => x.pista == p)),
          for (final t in TipoPregunta.values) _dato(t.nombre, cuenta((x) => x.tipo == t)),
        ]),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(key: const Key('pruebaOtra'), onPressed: _otra, icon: const Icon(Icons.shuffle), label: const Text('Hacer otra prueba')),
      const SizedBox(height: 16),
      _titulo('Toque una pregunta para verla en el mapa'),
      for (final (i, p) in preguntas.indexed) ...[
        ListTile(
          key: Key('pruebaRevisar_$i'),
          dense: true,
          selected: i == actual,
          selectedTileColor: _tarjeta,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          leading: Icon(p.correcta ? Icons.check : Icons.close, color: p.correcta ? _bien : _mal, semanticLabel: p.correcta ? 'Correcta' : 'Incorrecta'),
          title: Text('${i + 1}. ${p.tipo.nombre} · pista ${p.pista} · ${p.plan?.salida.escrito ?? p.punto}', style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
          onTap: () => _repasar(i),
        ),
        if (i == actual)
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 10),
            child: _correccion(),
          ),
      ],
    ]);
  }
}
