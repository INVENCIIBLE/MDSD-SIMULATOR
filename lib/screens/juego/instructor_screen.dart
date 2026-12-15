// Panel del instructor de la clase: abre la sala, ve el turno del estudiante
// en su mapa y lo maneja (llegadas, salidas, puestos, posiciones ocupadas).
// La misma pantalla sirve al invitado: ve el mapa y la frecuencia, habla con
// todos y no maneja nada.

part of 'torre_screen.dart';

class InstructorScreen extends StatefulWidget {
  final String? micId;
  final String nombre;

  /// Si no es null, se entra como invitado a esa sala (solo mirar y hablar).
  final String? invitadoCodigo;

  /// Entró desde «En línea ahora» a mirar: el micrófono arranca apagado.
  final bool espectador;

  /// Para pruebas: sala ya abierta con este código, sin red.
  final String? codigoPrueba;
  final void Function(String texto)? enviarPrueba;
  final Stream<String>? entradaPrueba;
  const InstructorScreen({super.key, this.micId, this.nombre = '', this.invitadoCodigo, this.espectador = false, this.codigoPrueba, this.enviarPrueba, this.entradaPrueba});

  @override
  State<InstructorScreen> createState() => _InstructorScreenState();
}

class _InstructorScreenState extends State<InstructorScreen> {
  // Sala
  String pista = '18';
  String? codigo;
  bool abriendo = false;
  String estado = 'cerrado';
  String detalle = '';
  bool silenciado = false;
  bool oirPilotos = true;
  late final VozTorre voz;
  bool get invitado => widget.invitadoCodigo != null;
  final _Cursores cursores = _Cursores();
  List<Map<String, dynamic>> gente = []; // quiénes están en la sala
  final _Lapiz lapiz = _Lapiz();
  bool dejarMirar = false; // sala pública: aparece en el menú de todos

  // Turno del estudiante
  FotoClase? foto;
  MotorTorre? espejo;
  final List<_Linea> registro = [];
  final ScrollController _scrollRadio = ScrollController();
  String aviso = '';

  // Formulario de llegada
  String? llegadaAerolinea; // null = al azar
  double llegadaMillas = 10;
  String? llegadaPuesto = ''; // '' = sin puesto, null = uno libre al azar

  // Mapa
  double zoom = 1, giro = 0;
  Offset centro = const Offset(-170, -110);
  double _zoomIni = 1, _giroIni = 0;
  Offset _centroIni = Offset.zero, _focoIni = Offset.zero;
  final _Etiquetas etiquetas = _Etiquetas();
  String? seleccionado;
  String? _arrastra;

  @override
  void initState() {
    super.initState();
    voz = VozTorre(activa: TorreScreen.sonidosActivos)
      ..alCambiar = () {
        if (mounted) setState(() {});
      };
    voz.iniciar();
    if (widget.espectador) silenciado = true;
    if (invitado) _unirInvitado();
    _publicarEstado();
    if (widget.codigoPrueba != null) {
      codigo = widget.codigoPrueba;
      estado = 'conectado';
      _entrada = widget.entradaPrueba?.listen(_alMensaje);
    }
  }

  StreamSubscription<String>? _entrada;

  bool _enviar(String texto) {
    final f = widget.enviarPrueba;
    if (f != null) {
      f(texto);
      return true;
    }
    return salaEnviar(texto);
  }

  /// Le cuento al vestíbulo qué hago (y, si dejo mirar, el código de la sala).
  void _publicarEstado() {
    if (invitado) {
      vestibuloEstado('mirando', nombre: widget.nombre);
    } else {
      vestibuloEstado('instructor',
          nombre: widget.nombre, sala: codigo, espectadores: dejarMirar && codigo != null, libre: estado == 'esperando', pista: foto?.pista ?? pista);
    }
  }

  @override
  void dispose() {
    vestibuloEstado('menu', nombre: widget.nombre);
    _entrada?.cancel();
    salaEscuchar();
    salaCerrar();
    voz.cerrar();
    _scrollRadio.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- conexión

  Future<void> _abrir() async {
    setState(() => abriendo = true);
    salaEscuchar(alEstado: _alEstado, alMensaje: _alMensaje);
    String? error;
    String c = '';
    for (var i = 0; i < 4; i++) {
      c = codigoSalaNuevo();
      error = await salaCrear(c, micId: widget.micId, nombre: widget.nombre.isEmpty ? 'Instructor' : widget.nombre);
      if (error != 'ocupado') break;
    }
    if (!mounted) return;
    setState(() {
      abriendo = false;
      if (error == null) codigo = c;
      aviso = error ?? '';
    });
    _publicarEstado();
  }

  Future<void> _unirInvitado() async {
    codigo = widget.invitadoCodigo;
    estado = 'conectando';
    salaEscuchar(alEstado: _alEstado, alMensaje: _alMensaje);
    final error = await salaUnir(widget.invitadoCodigo!, micId: widget.micId, nombre: widget.nombre, rol: 'invitado');
    if (!mounted) return;
    if (error != null) setState(() => aviso = error);
    if (error == null && widget.espectador) salaSilenciar(true);
  }

  void _alEstado(String e, String d) {
    if (!mounted) return;
    final antes = estado;
    setState(() {
      estado = e;
      detalle = d;
    });
    if (!invitado && e == 'conectado' && antes != 'conectado') _mandarConfig();
    if (!invitado && e != antes) _publicarEstado(); // si espera estudiante o ya lo tiene
  }

  void _mandarConfig() => _enviar(jsonEncode({'t': 'config', 'pista': pista}));

  void _orden(String c, [Map<String, dynamic> datos = const {}]) {
    if (!_enviar(jsonEncode(ordenInstructor(c, datos)))) {
      setState(() => aviso = 'El estudiante no está conectado.');
    }
  }

  void _alMensaje(String texto) {
    if (!mounted) return;
    Map<String, dynamic> j;
    try {
      j = jsonDecode(texto) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    if (lapiz.recibir(j, soyDueno: !invitado, duenoId: _duenoDe(gente))) {
      setState(() {});
      return;
    }
    switch (j['t']) {
      case 'hola':
        if (!invitado) _mandarConfig();
      case 'cursor':
        setState(() => cursores.recibir(j));
      case 'cursores':
        setState(() => cursores.visibles = j['v'] != false);
      case 'gente':
        final nueva = [for (final p in (j['lista'] as List? ?? const [])) Map<String, dynamic>.from(p as Map)];
        // A quien entra le llega si los cursores están prendidos.
        if (!invitado && nueva.length != gente.length) _enviar(jsonEncode({'t': 'cursores', 'v': cursores.visibles}));
        // Y el dibujo que ya hay (con el permiso).
        if (!invitado && nueva.length > gente.length) _enviar(jsonEncode(lapiz.pizarra.todo()));
        setState(() => gente = nueva);
      case 'foto':
        final f = FotoClase.deJson(j);
        if (espejo == null || espejo!.enUso.nombre != f.pista) {
          espejo = MotorTorre(ConfigTorre(pistaEnUso: f.pista, traficoAutomatico: false, posicionesOcultas: false));
          espejo!.tomarTransmisiones();
        }
        f.aplicar(espejo!);
        setState(() => foto = f);
      case 'radio':
        final l = _Linea('${j['quien']}', '${j['texto']}', sistema: j['sistema'] == true, controlador: j['controlador'] == true);
        setState(() {
          registro.add(l);
          while (registro.length > 200) {
            registro.removeAt(0);
          }
        });
        final hablado = '${j['hablado'] ?? ''}';
        if (oirPilotos && !l.sistema && !l.controlador && hablado.isNotEmpty) {
          final al = l.quien.length >= 3 ? aerolineaPorCodigo(l.quien.substring(0, 3)) : null;
          voz.recibir(Transmision(quien: l.quien, texto: l.texto, hablado: hablado, t: 0, ingles: j['ingles'] is bool ? j['ingles'] as bool : (al?.ingles ?? false)));
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scrollRadio.hasClients) _scrollRadio.jumpTo(_scrollRadio.position.maxScrollExtent);
        });
      case 'resultado':
        setState(() => aviso = '${j['texto']}');
    }
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E1A1F),
      body: SafeArea(child: codigo == null ? _inicio() : _panelCompleto()),
    );
  }

  Widget _inicio() {
    Widget chip(String t, String v) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(label: Text(t), selected: pista == v, onSelected: (_) => setState(() => pista = v)),
        );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ListView(padding: const EdgeInsets.all(20), shrinkWrap: true, children: [
          Row(children: [
            IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.arrow_back, color: Colors.white)),
            const Text('Instructor', style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 14),
          const _Titulo('Pista en uso'),
          Wrap(children: [chip('Pista 18', '18'), chip('Pista 36', '36')]),
          const SizedBox(height: 18),
          const _Titulo('Sala'),
          SegmentedButton<bool>(
            key: const Key('salaPublica'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, icon: Icon(Icons.lock_outline, size: 18), label: Text('Privada')),
              ButtonSegment(value: true, icon: Icon(Icons.public, size: 18), label: Text('Pública')),
            ],
            selected: {dejarMirar},
            onSelectionChanged: (s) => setState(() => dejarMirar = s.first),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              dejarMirar ? 'Aparece en el menú de todos: pueden entrar como estudiante o a mirar.' : 'Solo entra quien tenga el código.',
              style: const TextStyle(color: Colors.white54, fontSize: 12.5),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Al abrir la sala sale un código. El estudiante lo escribe en su menú, en «Clase con instructor», '
            'y su turno empieza vacío: usted pone el tráfico desde aquí. El navegador le va a pedir permiso '
            'para el micrófono: acéptelo para el chat de voz. Usen audífonos los dos.',
            style: TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.4),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            key: const Key('abrirSala'),
            onPressed: abriendo || !salaDisponible ? null : _abrir,
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            icon: abriendo ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.meeting_room),
            label: Text(abriendo ? 'Abriendo…' : 'Abrir sala', style: const TextStyle(fontSize: 18)),
          ),
          if (!salaDisponible)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('La clase solo funciona en la página web (Chrome o Edge).', style: TextStyle(color: Colors.orangeAccent)),
            ),
          if (aviso.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(aviso, style: const TextStyle(color: Colors.orangeAccent))),
        ]),
      ),
    );
  }

  Widget _panelCompleto() {
    return LayoutBuilder(builder: (context, c) {
      final ancho = c.maxWidth >= 1000;
      final mapa = Column(children: [
        _cabecera(),
        Expanded(child: espejo == null ? _sinEstudiante() : _mapa(espejo!)),
      ]);
      if (ancho) {
        return Row(children: [
          Expanded(child: mapa),
          SizedBox(width: 430, child: _panel()),
        ]);
      }
      return Column(children: [
        SizedBox(height: c.maxHeight * 0.45, child: mapa),
        Expanded(child: _panel()),
      ]);
    });
  }

  Widget _sinEstudiante() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Código de la sala', style: TextStyle(color: Colors.white54, fontSize: 14)),
            SelectableText(codigo ?? '', style: const TextStyle(color: Colors.white, fontSize: 54, fontWeight: FontWeight.w800, letterSpacing: 10)),
            const SizedBox(height: 8),
            Text(
              invitado
                  ? (estado == 'conectado' ? 'Conectado. Esperando el turno del estudiante…' : 'Entrando a la sala…')
                  : (estado == 'conectado' ? 'Estudiante conectado. Empezando su turno…' : 'Esperando al estudiante. Debe escribir este código en «Clase con instructor».'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ]),
        ),
      );

  Widget _cabecera() {
    final f = foto;
    final ok = estado == 'conectado';
    Widget dato(String t, String v, [Color? color]) => Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '$t ', style: const TextStyle(color: Colors.white54, fontSize: 12)),
            TextSpan(text: v, style: TextStyle(color: color ?? Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
          ])),
        );
    return Container(
      color: const Color(0xFF14242B),
      padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
      child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 2, children: [
        Container(
          margin: const EdgeInsets.only(right: 12),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: ok ? const Color(0xFF1B5E20) : const Color(0xFF8D6E00), borderRadius: BorderRadius.circular(10)),
          child: Text(
            invitado
                ? '${widget.espectador ? 'Espectador' : 'Invitado'} en sala $codigo · ${ok ? 'conectado' : estado}${gente.length > 1 ? ' · ${gente.length} personas' : ''}'
                : 'Sala $codigo${gente.length > 2 ? ' (${gente.length} personas)' : ''} · ${ok ? (detalle == 'voz' ? 'estudiante conectado, voz activa' : 'estudiante conectado${detalle.isNotEmpty ? ' ($detalle)' : ''}') : (estado == 'esperando' ? 'esperando estudiante' : estado)}',
            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
        if (f != null) ...[
          dato('Puntos', '${f.puntos}', f.puntos < 0 ? Colors.redAccent : Colors.lightGreenAccent),
          dato('Faltas', '${f.faltas}', f.faltas > 0 ? Colors.orangeAccent : null),
          dato('Pista', f.pista),
          dato('Viento', '${f.vientoDir.toString().padLeft(3, '0')}°/${f.vientoVel} kt'),
          dato('QNH', (f.qnh / 100).toStringAsFixed(2)),
          dato('Hora', '${f.hora.substring(0, 2)}:${f.hora.substring(2)}'),
          if (!invitado)
            IconButton(
              key: const Key('pausaInstructor'),
              visualDensity: VisualDensity.compact,
              tooltip: f.pausa ? 'Reanudar el turno' : 'Pausar el turno',
              onPressed: () => _orden('pausa', {'v': !f.pausa}),
              icon: Icon(f.pausa ? Icons.play_arrow : Icons.pause, color: Colors.white),
            ),
        ],
        _botonDiagnostico(context),
        if (!invitado)
          IconButton(
            key: const Key('cursoresInstructor'),
            visualDensity: VisualDensity.compact,
            tooltip: cursores.visibles ? 'Apagar los cursores de todos' : 'Mostrar los cursores de todos',
            onPressed: () {
              setState(() => cursores.visibles = !cursores.visibles);
              _enviar(jsonEncode({'t': 'cursores', 'v': cursores.visibles}));
            },
            icon: Icon(cursores.visibles ? Icons.near_me : Icons.near_me_disabled, color: cursores.visibles ? Colors.white : Colors.white54),
          ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: silenciado ? 'Activar mi micrófono' : 'Silenciar mi micrófono',
          onPressed: () => setState(() {
            silenciado = !silenciado;
            salaSilenciar(silenciado);
          }),
          icon: Icon(silenciado ? Icons.mic_off : Icons.mic, color: silenciado ? Colors.orangeAccent : Colors.lightGreenAccent),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: oirPilotos ? 'No oír la voz de los pilotos' : 'Oír la voz de los pilotos',
          onPressed: () => setState(() => oirPilotos = !oirPilotos),
          icon: Icon(oirPilotos ? Icons.record_voice_over : Icons.voice_over_off, color: oirPilotos ? Colors.white : Colors.white54),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: invitado ? 'Salir de la sala' : 'Cerrar la sala',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.logout, color: Colors.white),
        ),
      ]),
    );
  }

  // ---------------------------------------------------------------- panel

  Widget _seccionGente() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Titulo('En la sala (${gente.length})'),
      if (gente.isEmpty) const Text('Solo usted por ahora.', style: TextStyle(color: Colors.white38, fontSize: 13)),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final p in gente)
          Chip(
            visualDensity: VisualDensity.compact,
            avatar: Icon(
              p['rol'] == 'instructor' ? Icons.school : (p['rol'] == 'estudiante' || p['rol'] == 'anfitrion' ? Icons.headset_mic : Icons.visibility),
              size: 16,
              color: _colorRol('${p['rol']}'),
            ),
            label: Text('${p['nombre']}', style: const TextStyle(fontSize: 12.5)),
          ),
      ]),
      if (!invitado)
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Text('Para invitar a alguien más: que escriba el código y pulse «Entrar como invitado». Ve el mapa y habla con todos.',
              style: TextStyle(color: Colors.white38, fontSize: 12)),
        ),
      if (!invitado)
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            key: const Key('dejarMirar'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Sala pública', style: TextStyle(color: Colors.white, fontSize: 13.5)),
            subtitle: const Text('Aparece en el menú de todos.', style: TextStyle(color: Colors.white38, fontSize: 12)),
            value: dejarMirar,
            onChanged: (v) {
              setState(() => dejarMirar = v);
              _publicarEstado();
            },
          ),
        ),
    ]);
  }

  Widget _panel() {
    final f = foto;
    return Container(
      color: const Color(0xFF101E24),
      child: ListView(padding: const EdgeInsets.fromLTRB(12, 10, 12, 16), children: [
        if (aviso.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: const Color(0xFF263238), borderRadius: BorderRadius.circular(6)),
            child: Row(children: [
              Expanded(child: Text(aviso, style: const TextStyle(color: Colors.white, fontSize: 13))),
              InkWell(onTap: () => setState(() => aviso = ''), child: const Icon(Icons.close, size: 16, color: Colors.white54)),
            ]),
          ),
        _seccionGente(),
        const SizedBox(height: 14),
        if (invitado)
          _seccionRadio()
        else if (f == null)
          const Text('Cuando el estudiante entre, aquí maneja el ejercicio.', style: TextStyle(color: Colors.white54))
        else ...[
          _seccionLlegada(f),
          const SizedBox(height: 14),
          _seccionLlegadas(f),
          const SizedBox(height: 14),
          _seccionVfr(f),
          const SizedBox(height: 14),
          _seccionEstacionados(f),
          const SizedBox(height: 14),
          _seccionPosiciones(f),
          const SizedBox(height: 14),
          _seccionRadio(),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _orden('reiniciar', {'pista': pista}),
              icon: const Icon(Icons.restart_alt, size: 18),
              label: const Text('Reiniciar el turno del estudiante'),
            ),
          ),
        ],
      ]),
    );
  }

  /// Puestos libres (sin avión y sin llegada que vaya a él). [enAire]: para
  /// una llegada en el aire también valen los ocupados (no los de otra llegada).
  List<String> _libres(FotoClase f, {bool? carga, String? ademas, bool enAire = false}) {
    final usados = {if (!enAire) ...f.puestosOcupados, ...f.puestosDeLlegadas};
    return [
      for (final p in [if (carga != true) ...mdsdPuestosTerminal, if (carga != false) ...mdsdPuestosCarga])
        if (!usados.contains(p) || p == ademas) p,
    ];
  }

  Widget _desplegable<T>(T valor, List<(T, String)> opciones, void Function(T?) alCambiar, {Key? key}) => DropdownButton<T>(
        key: key,
        value: valor,
        isDense: true,
        isExpanded: true,
        dropdownColor: const Color(0xFF1B2A30),
        style: const TextStyle(color: Colors.white, fontSize: 13),
        items: [for (final o in opciones) DropdownMenuItem<T>(value: o.$1, child: Text(o.$2, overflow: TextOverflow.ellipsis))],
        onChanged: alCambiar,
      );

  Widget _seccionLlegada(FotoClase f) {
    final al = llegadaAerolinea == null ? null : aerolineaPorCodigo(llegadaAerolinea!);
    final libres = _libres(f, carga: al?.carga, enAire: true);
    if (llegadaPuesto != null && llegadaPuesto!.isNotEmpty && !libres.contains(llegadaPuesto)) llegadaPuesto = '';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const _Titulo('Poner llegada en final'),
      Row(children: [
        const SizedBox(width: 82, child: Text('Aerolínea', style: TextStyle(color: Colors.white60, fontSize: 13))),
        Expanded(
          child: _desplegable<String?>(
            llegadaAerolinea,
            [(null, 'Al azar'), for (final a in aerolineas) (a.codigo, '${a.nombre} (${a.codigo})${a.carga ? ' · carga' : ''}')],
            (v) => setState(() => llegadaAerolinea = v),
            key: const Key('llegadaAerolinea'),
          ),
        ),
      ]),
      const SizedBox(height: 6),
      Row(children: [
        const SizedBox(width: 82, child: Text('Distancia', style: TextStyle(color: Colors.white60, fontSize: 13))),
        Expanded(
          child: Wrap(spacing: 6, children: [
            for (final d in const [4.0, 6.0, 8.0, 10.0, 15.0, 25.0])
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                label: Text('${d.round()} NM'),
                selected: llegadaMillas == d,
                onSelected: (_) => setState(() => llegadaMillas = d),
              ),
          ]),
        ),
      ]),
      const SizedBox(height: 6),
      Row(children: [
        const SizedBox(width: 82, child: Text('Puesto', style: TextStyle(color: Colors.white60, fontSize: 13))),
        Expanded(
          child: _desplegable<String?>(
            llegadaPuesto,
            [('', 'Sin puesto (lo asigno después)'), (null, 'Uno libre al azar'), for (final p in libres) (p, _nombrePuesto(f, p))],
            (v) => setState(() => llegadaPuesto = v),
            key: const Key('llegadaPuesto'),
          ),
        ),
      ]),
      const SizedBox(height: 8),
      FilledButton.icon(
        key: const Key('ponerLlegada'),
        onPressed: () {
          // Al azar con puesto elegido: una aerolínea que use ese tipo de puesto.
          var codigoAl = llegadaAerolinea;
          final p = llegadaPuesto;
          if (codigoAl == null && p != null && p.isNotEmpty) {
            final carga = mdsdPuestosCarga.contains(p);
            final candidatas = aerolineas.where((a) => a.carga == carga).toList();
            codigoAl = candidatas[Random().nextInt(candidatas.length)].codigo;
          }
          _orden('llegada', {'aerolinea': codigoAl, 'millas': llegadaMillas, 'puesto': p});
          setState(() => llegadaPuesto = '');
        },
        icon: const Icon(Icons.flight_land),
        label: const Text('Poner en final'),
      ),
    ]);
  }

  /// Tránsitos VFR que cruzan de este a oeste o de oeste a este.
  Widget _seccionVfr(FotoClase f) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Titulo('Tránsitos VFR este / oeste (${f.vfr.length})'),
      Wrap(spacing: 6, runSpacing: 6, children: [
        FilledButton.tonalIcon(
          key: const Key('vfrOeste'),
          onPressed: () => _orden('vfr', {'lado': 'oeste'}),
          icon: const Icon(Icons.east, size: 18),
          label: const Text('Desde el oeste'),
        ),
        FilledButton.tonalIcon(
          key: const Key('vfrEste'),
          onPressed: () => _orden('vfr', {'lado': 'este'}),
          icon: const Icon(Icons.west, size: 18),
          label: const Text('Desde el este'),
        ),
        TextButton(key: const Key('vfrAzar'), onPressed: () => _orden('vfr'), child: const Text('Al azar')),
      ]),
      const SizedBox(height: 4),
      Row(children: [
        Switch(key: const Key('vfrAuto'), value: f.vfrAutomatico, onChanged: (v) => _orden('vfrAuto', {'v': v})),
        const SizedBox(width: 6),
        const Expanded(
          child: Text('Que aparezcan solos (uno cada 4 a 8 minutos, a veces dos a la vez)', style: TextStyle(color: Colors.white70, fontSize: 13)),
        ),
      ]),
      for (final v in f.vfr)
        Text('${v.id} ${v.tipo} · ${(v.altitud / 100).round().toString().padLeft(3, '0')} · desde el ${v.desdeOeste ? 'oeste' : 'este'}',
            style: const TextStyle(color: Color(0xFFF8BBD0), fontSize: 13)),
    ]);
  }

  Widget _seccionLlegadas(FotoClase f) {
    final llegadas = f.aviones.where((a) => a.esLlegada && a.fase != Fase.estacionado).toList()..sort((a, b) => a.distFinal.compareTo(b.distFinal));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Titulo('Llegadas (${llegadas.length})'),
      if (llegadas.isEmpty) const Text('Ninguna.', style: TextStyle(color: Colors.white38, fontSize: 13)),
      for (final a in llegadas) _filaLlegada(f, a),
      if (llegadas.any((a) => a.puesto.isEmpty))
        const Text('Si el estudiante pide a Operaciones la posición de una llegada sin puesto, le contestan que aún no tiene posición asignada.',
            style: TextStyle(color: Colors.white38, fontSize: 12)),
    ]);
  }

  /// Una llegada con su desplegable de puesto. En el aire también se le puede
  /// dar una posición ocupada.
  Widget _filaLlegada(FotoClase f, FilaAvion a) {
    final enAire = a.fase == Fase.enFinal || a.fase == Fase.frustrada;
    final carga = aerolineaPorCodigo(a.codigo)?.carga;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(children: [
        Expanded(
          flex: 5,
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: '${a.id}  ', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              TextSpan(text: a.estado, style: const TextStyle(color: Colors.white60)),
            ]),
            style: const TextStyle(fontSize: 12.5),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 120,
          child: _desplegable<String>(
            a.puesto,
            [
              if (a.puesto.isEmpty) ('', 'Sin puesto'),
              if (a.puesto.isNotEmpty && !_libres(f, carga: carga, ademas: a.puesto, enAire: enAire).contains(a.puesto)) (a.puesto, posicionEscrita(a.puesto)),
              for (final p in _libres(f, carga: carga, ademas: a.puesto.isEmpty ? null : a.puesto, enAire: enAire)) (p, p == a.puesto ? posicionEscrita(p) : _nombrePuesto(f, p)),
            ],
            (v) {
              if (v != null && v.isNotEmpty && v != a.puesto) _orden('puesto', {'id': a.id, 'puesto': v});
            },
          ),
        ),
      ]),
    );
  }

  /// «P-14» o «P-14 (ocupada)» si hay un avión en ella.
  String _nombrePuesto(FotoClase f, String p) => f.puestosOcupados.contains(p) ? '${posicionEscrita(p)} (ocupada)' : posicionEscrita(p);

  Widget _seccionEstacionados(FotoClase f) {
    final quietos = f.aviones.where((a) => a.estacionado).toList()..sort((a, b) => _ordenPuesto(a.puesto).compareTo(_ordenPuesto(b.puesto)));
    final pidiendo = f.aviones.where((a) => !a.esLlegada && a.fase != Fase.estacionado && !a.enElAire).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Titulo('En tierra: quién llama para salir (${quietos.length})'),
      if (quietos.isEmpty) const Text('No hay aviones estacionados. Ocupe posiciones abajo.', style: TextStyle(color: Colors.white38, fontSize: 13)),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final a in quietos)
          ActionChip(
            avatar: const Icon(Icons.flight_takeoff, size: 16),
            label: Text('${a.id} · ${posicionEscrita(a.puesto)}', style: const TextStyle(fontSize: 12.5)),
            tooltip: 'Que ${a.id} llame para retroceso',
            onPressed: () => _orden('salida', {'id': a.id}),
          ),
      ]),
      if (pidiendo.isNotEmpty) ...[
        const SizedBox(height: 6),
        for (final a in pidiendo)
          Text('${a.id}  ${a.estado}', style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
      ],
    ]);
  }

  int _ordenPuesto(String p) {
    final i = [...mdsdPuestosTerminal, ...mdsdPuestosCarga].indexOf(p);
    return i < 0 ? 999 : i;
  }

  Widget _seccionPosiciones(FotoClase f) {
    final porPuesto = <String, FilaAvion>{};
    for (final a in f.aviones) {
      if (a.puesto.isEmpty) continue;
      final ocupa = a.fase == Fase.estacionado || a.fase == Fase.enPuesto || a.fase == Fase.retrocediendo;
      if (ocupa || (a.esLlegada && !porPuesto.containsKey(a.puesto))) porPuesto[a.puesto] = a;
    }
    Widget grupo(String nombre, String clave, List<String> puestos) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(nombre, style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(width: 8),
          TextButton(onPressed: () => _orden('llenarTodo', {'grupo': clave}), child: const Text('Llenar todas')),
          TextButton(onPressed: () => _orden('vaciarTodo', {'grupo': clave}), child: const Text('Vaciar todas')),
        ]),
        Wrap(spacing: 5, runSpacing: 5, children: [
          for (final p in puestos) _botonPuesto(p, porPuesto[p]),
        ]),
      ]);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const _Titulo('Posiciones'),
      const Text('Toque una libre para poner un avión estacionado; toque una ocupada para quitarlo.', style: TextStyle(color: Colors.white38, fontSize: 12)),
      const SizedBox(height: 4),
      grupo('Terminal y satélite', 'terminal', mdsdPuestosTerminal),
      const SizedBox(height: 6),
      grupo('Carga', 'carga', mdsdPuestosCarga),
      const SizedBox(height: 6),
      const Wrap(spacing: 12, children: [
        _Leyenda(Color(0xFF2E7D32), 'libre'),
        _Leyenda(Color(0xFFC62828), 'estacionado'),
        _Leyenda(Color(0xFF1565C0), 'pidiendo salida'),
        _Leyenda(Color(0xFFEF6C00), 'llegada asignada'),
      ]),
    ]);
  }

  Widget _botonPuesto(String p, FilaAvion? a) {
    Color color;
    String ayuda;
    VoidCallback? accion;
    if (a == null) {
      color = const Color(0xFF2E7D32);
      ayuda = 'Libre: poner un avión estacionado';
      accion = () => _orden('ocupar', {'puesto': p});
    } else if (a.fase == Fase.estacionado) {
      color = const Color(0xFFC62828);
      ayuda = '${a.id} estacionado: tocar para quitarlo';
      accion = () => _orden('vaciar', {'puesto': p});
    } else if (a.esLlegada) {
      color = const Color(0xFFEF6C00);
      ayuda = 'Asignada a ${a.id}';
    } else {
      color = const Color(0xFF1565C0);
      ayuda = '${a.id} pidiendo salida';
    }
    return Tooltip(
      message: ayuda,
      child: InkWell(
        onTap: accion,
        borderRadius: BorderRadius.circular(5),
        child: Container(
          width: 46,
          padding: const EdgeInsets.symmetric(vertical: 5),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(5)),
          child: Text(posicionEscrita(p), style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }

  Widget _seccionRadio() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const _Titulo('Frecuencia'),
      Container(
        height: 220,
        color: const Color(0xFF0A1418),
        child: ListView.builder(
          controller: _scrollRadio,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          itemCount: registro.length,
          itemBuilder: (_, i) {
            final l = registro[i];
            final color = l.sistema ? const Color(0xFFFFB74D) : (l.controlador ? Colors.white : const Color(0xFF9CCC65));
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 1.5),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${l.sistema ? '•' : l.quien}  ', style: TextStyle(color: color.withValues(alpha: 0.7), fontWeight: FontWeight.w700)),
                  TextSpan(text: l.texto, style: TextStyle(color: color)),
                ]),
                style: const TextStyle(fontSize: 12.5, height: 1.25),
              ),
            );
          },
        ),
      ),
    ]);
  }

  // ----------------------------------------------------------------- mapa

  Widget _mapa(MotorTorre m) {
    return LayoutBuilder(builder: (context, c) {
      final tam = Size(c.maxWidth, c.maxHeight);
      final apaisado = tam.width > tam.height * 1.15;
      final giroBase = apaisado ? -pi / 2 + 0.337 : 0.0;
      final base = apaisado ? min(tam.width / 3350, tam.height / 1650) : min(tam.width / 2100, tam.height / 3500);
      return Stack(children: [
        Positioned.fill(
          child: Listener(
            onPointerSignal: (e) {
              if (e is PointerScrollEvent) {
                setState(() => zoom = (zoom * (e.scrollDelta.dy > 0 ? 0.88 : 1.14)).clamp(_TorreScreenState.zoomMin, _TorreScreenState.zoomMax));
              }
            },
            child: GestureDetector(
              onScaleStart: (d) {
                _zoomIni = zoom;
                _giroIni = giro;
                _centroIni = centro;
                _focoIni = d.localFocalPoint;
                if (lapiz.activo && d.pointerCount == 1 && lapiz.puede(!invitado)) {
                  setState(() => lapiz.empezar(_aMundo(d.localFocalPoint, tam, base * zoom, giro + giroBase, centro), _enviar));
                  return;
                }
                _arrastra = d.pointerCount == 1 ? etiquetas.enPunto(d.localFocalPoint) : null;
                if (_arrastra != null) setState(() => seleccionado = _arrastra);
              },
              onScaleEnd: (_) {
                _arrastra = null;
                if (lapiz.pizarra.dibujando) setState(() => lapiz.terminar(_enviar));
              },
              onScaleUpdate: (d) {
                if (lapiz.pizarra.dibujando) {
                  setState(() => lapiz.seguir(_aMundo(d.localFocalPoint, tam, base * zoom, giro + giroBase, centro), base * zoom, _enviar));
                  return;
                }
                if (_arrastra != null) {
                  setState(() => etiquetas.mover(_arrastra!, d.localFocalPoint));
                  return;
                }
                setState(() {
                  zoom = (_zoomIni * d.scale).clamp(_TorreScreenState.zoomMin, _TorreScreenState.zoomMax);
                  if (d.pointerCount >= 2) giro = _giroIni + d.rotation;
                  final dp = d.localFocalPoint - _focoIni;
                  final k = base * zoom;
                  final gt = giro + giroBase;
                  final cx = (dp.dx * cos(-gt) - dp.dy * sin(-gt)) / k;
                  final cy = (dp.dx * sin(-gt) + dp.dy * cos(-gt)) / k;
                  centro = Offset(_centroIni.dx - cx, _centroIni.dy + cy);
                });
              },
              child: MouseRegion(
                cursor: lapiz.activo ? SystemMouseCursors.precise : MouseCursor.defer,
                child: CustomPaint(
                  key: const Key('mapaInstructor'),
                  painter: _MapaPainter(m, base * zoom, giro + giroBase, centro, seleccionado, etiquetas),
                  size: tam,
                ),
              ),
            ),
          ),
        ),
        _capaDibujo(lapiz, tam, base * zoom, giro + giroBase, centro),
        Positioned(
          left: 6,
          bottom: 4,
          child: _barraDibujo(lapiz: lapiz, soyDueno: !invitado, enSala: true, enviar: _enviar, cambiar: setState),
        ),
        _capaCursores(cursores: cursores, tam: tam, k: base * zoom, giro: giro + giroBase, centro: centro, enviar: _enviar),
        Positioned(
          right: 6,
          bottom: 4,
          child: Column(children: [
            for (final (i, ayuda, f) in <(IconData, String, VoidCallback)>[
              (Icons.add, 'Acercar', () => zoom = (zoom * 1.3).clamp(_TorreScreenState.zoomMin, _TorreScreenState.zoomMax)),
              (Icons.remove, 'Alejar', () => zoom = (zoom / 1.3).clamp(_TorreScreenState.zoomMin, _TorreScreenState.zoomMax)),
              (Icons.center_focus_strong, 'Centrar', () {
                zoom = 1;
                giro = 0;
                centro = const Offset(-170, -110);
              }),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Material(
                  color: const Color(0xCC14242B),
                  shape: const CircleBorder(),
                  child: IconButton(tooltip: ayuda, visualDensity: VisualDensity.compact, onPressed: () => setState(f), icon: Icon(i, color: Colors.white, size: 20)),
                ),
              ),
          ]),
        ),
        if (foto?.pausa ?? false)
          const Positioned(
            left: 8,
            top: 8,
            child: DecoratedBox(
              decoration: BoxDecoration(color: Color(0xFF455A64)),
              child: Padding(padding: EdgeInsets.all(6), child: Text('Turno en pausa', style: TextStyle(color: Colors.white))),
            ),
          ),
        if (foto?.terminado ?? false)
          Positioned(
            left: 8,
            top: 8,
            right: 8,
            child: Container(
              color: const Color(0xFFB71C1C),
              padding: const EdgeInsets.all(6),
              child: Text('${foto!.motivoFin} Fin del turno: ${foto!.puntos} puntos.', style: const TextStyle(color: Colors.white)),
            ),
          ),
      ]);
    });
  }
}

class _Leyenda extends StatelessWidget {
  final Color color;
  final String texto;
  const _Leyenda(this.color, this.texto);
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, color: color),
        const SizedBox(width: 4),
        Text(texto, style: const TextStyle(color: Colors.white54, fontSize: 11.5)),
      ]);
}
