// «Prueba definitiva» de las cartas de salida (ver lib/juego/torre/prueba_sid.dart).
// Una pregunta a la vez, sin nombres en el mapa y sin decir si está bien. Al
// final sale la nota y se repasa cada pregunta sobre el mapa.

part of 'ejercicios_salidas_screen.dart';

class PruebaSidScreen extends StatefulWidget {
  /// Semilla para las pruebas (null = al azar).
  final int? semilla;
  const PruebaSidScreen({super.key, this.semilla});

  @override
  State<PruebaSidScreen> createState() => _PruebaSidScreenState();
}

class _PruebaSidScreenState extends State<PruebaSidScreen> {
  late final Random azar = Random(widget.semilla);
  late List<PreguntaSid> preguntas = armarPrueba(azar);

  /// Pregunta en curso; al terminar, la que se repasa.
  int actual = 0;
  bool terminada = false;

  PreguntaSid get q => preguntas[actual];

  void _siguiente() => setState(() {
        if (actual + 1 < preguntas.length) {
          actual++;
          return;
        }
        terminada = true;
        actual = max(0, preguntas.indexWhere((p) => !p.correcta));
      });

  void _otra() => setState(() {
        preguntas = armarPrueba(azar);
        actual = 0;
        terminada = false;
      });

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
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: Text('${actual + 1} / ${preguntas.length}', key: const Key('pruebaAvance'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(4),
              child: LinearProgressIndicator(value: terminada ? 1 : actual / preguntas.length, color: _acento, backgroundColor: _fondo),
            ),
          ),
          body: SafeArea(
            child: LayoutBuilder(builder: (context, c) {
              // La llave devuelve el panel arriba con cada pregunta, pero no al repasar.
              final panel = SingleChildScrollView(key: ValueKey(terminada ? 'nota' : actual), child: terminada ? _nota() : _pregunta());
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
        child: LayoutBuilder(builder: (context, c) => CustomPaint(size: Size.infinite, painter: _pintor(_VistaSid(q.pista, c.biggest)))),
      );

  _PintorArmar _pintor(_VistaSid vista) {
    final s = q.plan?.salida ?? sidsDe(q.pista).first;
    if (q.tipo == TipoPregunta.puntos) {
      return _PintorArmar(
        vista: vista,
        sid: s,
        nombres: terminada,
        foco: q.punto,
        resuelto: terminada,
        fallado: terminada && !q.correcta ? q.nombre : null,
        trazas: true,
      );
    }
    if (!terminada || !q.contestada) return _PintorArmar(vista: vista, sid: s, nombres: terminada, verCarta: terminada);
    if (q.tipo == TipoPregunta.rutas) {
      final r = revisarRuta(s, q.marcada);
      return _pintorRuta(vista, s, q.marcada, r, vuelo: vueloMarcado(s, q.marcada, r), t: 1, verCarta: !r.correcta);
    }
    final r = revisarVirajes(s, q.dichos);
    return _pintorVirajes(vista, s, r, vuelo: r.vuelo, t: 1, verCarta: !r.correcta);
  }

  Widget _enunciado(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(t, style: const TextStyle(color: _acento, fontSize: 20, fontWeight: FontWeight.w800)),
      );

  Widget _pregunta() {
    final ultima = actual + 1 == preguntas.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('${q.tipo.nombre} · pista ${q.pista}'),
      ...switch (q.tipo) {
        TipoPregunta.puntos => [
            _enunciado('¿Cómo se llama el punto señalado?'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final n in puntosSid(q.pista))
                ChoiceChip(key: Key('punto_$n'), label: Text(n), selected: q.nombre == n, showCheckmark: false, onSelected: (_) => setState(() => q.nombre = n)),
            ]),
          ],
        TipoPregunta.rutas => [
            _fichaPlan(q.plan!, q.pista),
            const SizedBox(height: 16),
            _enunciado('Arme la salida, punto por punto'),
            _rutaMarcada(q.pista, q.marcada),
            const SizedBox(height: 12),
            _chipsRuta(q.pista, q.marcada, (n) => setState(() => _alternar(q.marcada, n))),
          ],
        TipoPregunta.virajes => [
            _fichaAvion(q.plan!),
            const SizedBox(height: 16),
            _enunciado('¿Qué hace después de despegar?'),
            _virajesDichos(q.plan!.salida, q.dichos),
            const SizedBox(height: 14),
            _botonesGiro(q.dichos, (g) => setState(() => q.dichos.add(g))),
          ],
      },
      const SizedBox(height: 16),
      FilledButton.icon(
        key: const Key('pruebaSiguiente'),
        onPressed: q.contestada ? _siguiente : null,
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
        icon: Icon(ultima ? Icons.flag : Icons.arrow_forward),
        label: Text(ultima ? 'Terminar y ver la nota' : 'Siguiente', style: const TextStyle(fontSize: 16)),
      ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: OutlinedButton(key: const Key('pruebaBorrar'), onPressed: q.contestada ? () => setState(q.borrar) : null, child: const Text('Borrar'))),
        const SizedBox(width: 8),
        Expanded(child: OutlinedButton(key: const Key('pruebaBlanco'), onPressed: q.contestada ? null : _siguiente, child: const Text('Dejar en blanco'))),
      ]),
      const SizedBox(height: 8),
      const Text('No se puede volver atrás. Las correcciones salen al final.', style: TextStyle(color: Colors.white54, fontSize: 12)),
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
          onTap: () => setState(() => actual = i),
        ),
        if (i == actual)
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 10),
            child: _aviso(const Key('pruebaExplicacion'), '${p.correcta ? '✓ Correcto' : '✗ Incorrecto'}. ${p.explicacion}', p.correcta ? _bien : _mal),
          ),
      ],
    ]);
  }
}
