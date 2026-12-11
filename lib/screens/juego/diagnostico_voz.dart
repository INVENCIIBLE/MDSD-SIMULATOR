// Diagnóstico de la voz de la clase: mi micrófono y, por cada persona de la
// sala, si mi voz le llega y si la suya me llega. Sirve igual al instructor,
// al estudiante y a los invitados.

part of 'torre_screen.dart';

/// Abre el panel de diagnóstico de voz.
Future<void> mostrarDiagnosticoVoz(BuildContext context, {Map<String, dynamic>? Function()? fuente}) {
  return showDialog<void>(context: context, builder: (_) => _DiagnosticoVoz(fuente: fuente ?? salaDiagnostico));
}

List<Map<String, dynamic>> _genteDiag(Map<String, dynamic>? d) => [for (final p in (d?['gente'] as List? ?? const [])) Map<String, dynamic>.from(p as Map)];

/// Resumen corto para la barra: null si la voz está bien.
String? problemaVoz(Map<String, dynamic>? d) {
  if (d == null || d['datos'] != true) return null;
  if (d['micEstado'] == 'error') return 'Su micrófono no funciona';
  for (final p in _genteDiag(d)) {
    if (p['suMic'] == 'error') return 'El micrófono de ${p['nombre']} no funciona';
  }
  if (d['silenciado'] == true) return null;
  for (final p in _genteDiag(d)) {
    final meOye = p['meOye'] as Map?;
    if (meOye != null && meOye['recibiendo'] != true) return 'Su voz no le llega a ${p['nombre']}';
  }
  return null;
}

class _DiagnosticoVoz extends StatefulWidget {
  final Map<String, dynamic>? Function() fuente;
  const _DiagnosticoVoz({required this.fuente});
  @override
  State<_DiagnosticoVoz> createState() => _DiagnosticoVozState();
}

class _DiagnosticoVozState extends State<_DiagnosticoVoz> {
  Timer? _reloj;
  Map<String, dynamic>? d;

  @override
  void initState() {
    super.initState();
    salaActivarSonido(); // el clic que abrió el panel sirve para desbloquear el sonido
    d = widget.fuente();
    _reloj = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (mounted) setState(() => d = widget.fuente());
    });
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  Widget _fila(bool? ok, String titulo, String detalle, {double sangria = 0}) {
    final icono = ok == null ? Icons.help_outline : (ok ? Icons.check_circle : Icons.cancel);
    final color = ok == null ? Colors.white38 : (ok ? Colors.lightGreenAccent : Colors.redAccent);
    return Padding(
      padding: EdgeInsets.only(left: sangria, top: 4, bottom: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icono, color: color, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5)),
            if (detalle.isNotEmpty) Text(detalle, style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
          ]),
        ),
      ]),
    );
  }

  Widget _barra(String rotulo, double nivel, {double sangria = 0}) => Padding(
        padding: EdgeInsets.only(left: 28 + sangria, top: 2, bottom: 4),
        child: Row(children: [
          SizedBox(width: 110, child: Text(rotulo, style: const TextStyle(color: Colors.white54, fontSize: 12))),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: nivel.clamp(0, 1),
                minHeight: 8,
                backgroundColor: Colors.white12,
                color: nivel > 0.08 ? Colors.lightGreenAccent : Colors.white38,
              ),
            ),
          ),
        ]),
      );

  String _ruta(Map? x) {
    final r = x?['ruta'];
    if (r == 'relay') return ' · por servidor de respaldo';
    if (r == 'directa') return ' · directa';
    return '';
  }

  String _rol(String? r) => switch (r) {
        'instructor' => 'instructor',
        'estudiante' => 'estudiante',
        _ => 'invitado',
      };

  /// Lo más probable que esté fallando, en una frase.
  String _consejo(Map<String, dynamic>? d, List<Map<String, dynamic>> gente) {
    if (d == null) return 'La clase solo funciona en la página web.';
    if (d['datos'] != true) return 'No hay conexión con la sala. Revisen el código y el internet.';
    if (d['micEstado'] == 'error') return '${d['micError']} Luego pulse «Reintentar micrófono y voz».';
    if (d['micEstado'] == 'pidiendo') return 'El navegador está pidiendo permiso para el micrófono: acéptelo arriba, junto a la dirección.';
    if (d['silenciado'] == true) return 'Su micrófono está silenciado en el chat. Actívelo con el botón del micrófono.';
    for (final p in gente) {
      if (p['suMic'] == 'error') return '${p['nombre']} no tiene micrófono: debe abrir este mismo panel y seguir lo que dice.';
    }
    for (final p in gente) {
      final meOye = p['meOye'] as Map?;
      if (meOye != null && meOye['recibiendo'] != true) return 'Su voz no le está llegando a ${p['nombre']}. Pulse «Reintentar micrófono y voz».';
      if (meOye != null && meOye['sonando'] != true) return 'A ${p['nombre']} le llega su voz pero su navegador no la reproduce: debe tocar su pantalla o abrir este panel.';
    }
    for (final p in gente) {
      final ent = p['entrada'] as Map?;
      if (ent == null || ent['fluye'] != true) return 'No le llega la voz de ${p['nombre']}. Pídale que abra este panel.';
      if (p['sonando'] != true) return 'Le llega la voz de ${p['nombre']} pero el navegador no la reproduce. Pulse «Activar sonido».';
    }
    if (gente.isEmpty) return 'Todavía no hay nadie más en la sala.';
    return 'Todo en orden. Si aun así no se oye, revisen el volumen y los audífonos.';
  }

  @override
  Widget build(BuildContext context) {
    final d = this.d;
    final gente = _genteDiag(d);
    final datos = d?['datos'] == true;
    final micOk = d?['micEstado'] == 'listo' && d?['micViva'] == true;
    final silenciado = d?['silenciado'] == true;

    return AlertDialog(
      backgroundColor: const Color(0xFF14242B),
      title: const Text('Diagnóstico de voz', style: TextStyle(color: Colors.white)),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(color: const Color(0xFF263238), borderRadius: BorderRadius.circular(6)),
              child: Text(_consejo(d, gente), key: const Key('consejoVoz'), style: const TextStyle(color: Colors.white, fontSize: 13.5)),
            ),
            _fila(d == null ? null : datos, 'Conexión con la sala', datos ? 'Conectado' : 'Sin conexión'),
            _fila(
              d == null ? null : micOk && !silenciado,
              'Mi micrófono',
              d == null
                  ? ''
                  : (d['micEstado'] == 'error'
                      ? '${d['micError']}'
                      : '${d['micNombre'] ?? ''}${silenciado ? ' · silenciado' : ''}${d['micEstado'] == 'pidiendo' ? ' · pidiendo permiso' : ''}'),
            ),
            _barra('Hable y mire:', (d?['nivelMic'] as num?)?.toDouble() ?? 0),
            for (final p in gente) ...[
              const Divider(color: Colors.white12, height: 14),
              Text('${p['nombre']} (${_rol(p['rol'] as String?)})', style: TextStyle(color: _colorRol('${p['rol']}'), fontWeight: FontWeight.w800, fontSize: 14)),
              ..._persona(p),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(
          onPressed: d == null ? null : () => Clipboard.setData(ClipboardData(text: jsonEncode(d))),
          child: const Text('Copiar diagnóstico'),
        ),
        TextButton(onPressed: d == null ? null : salaActivarSonido, child: const Text('Activar sonido')),
        FilledButton(
          key: const Key('reintentarVoz'),
          onPressed: d == null ? null : salaReintentarVoz,
          child: const Text('Reintentar micrófono y voz'),
        ),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar')),
      ],
    );
  }

  List<Widget> _persona(Map<String, dynamic> p) {
    final sal = p['salida'] as Map?;
    final ent = p['entrada'] as Map?;
    final meOye = p['meOye'] as Map?;
    final nombre = '${p['nombre']}';
    final errorSonido = '${d?['errorSonido'] ?? ''}';
    String meOyeTxt;
    bool? meOyeOk;
    if (meOye == null) {
      meOyeOk = sal == null ? false : null;
      meOyeTxt = sal == null ? 'Mi voz no sale hacia $nombre' : 'Mi voz sale${_ruta(sal)}; esperando su reporte';
    } else {
      meOyeOk = meOye['recibiendo'] == true && meOye['sonando'] == true;
      meOyeTxt = meOye['recibiendo'] == true ? (meOye['sonando'] == true ? 'Le llega y suena${_ruta(sal)}' : 'Le llega pero su navegador no la reproduce') : 'No le llega';
    }
    String loOigoTxt;
    if (ent == null) {
      loOigoTxt = 'No llega su voz${p['suMic'] == 'error' ? ': su micrófono no funciona' : ''}${p['suSilencio'] == true ? ': está silenciado' : ''}';
    } else if (p['sonando'] == true) {
      loOigoTxt = 'Llega y suena${_ruta(ent)}';
    } else {
      loOigoTxt = errorSonido.isNotEmpty ? errorSonido : 'Llega pero no suena';
    }
    return [
      _fila(meOyeOk, 'Me oye', meOyeTxt, sangria: 8),
      if (meOye != null) _barra('Cómo le llega:', (meOye['nivel'] as num?)?.toDouble() ?? 0, sangria: 8),
      _fila(ent == null ? false : ent['fluye'] == true && p['sonando'] == true, 'Lo oigo', loOigoTxt, sangria: 8),
      _barra('Su voz:', (p['nivel'] as num?)?.toDouble() ?? 0, sangria: 8),
    ];
  }
}

/// Botón del diagnóstico de voz: rojo y con el problema al lado si algo falla.
Widget _botonDiagnostico(BuildContext context) {
  final problema = problemaVoz(salaDiagnostico());
  return Row(mainAxisSize: MainAxisSize.min, children: [
    if (problema != null)
      InkWell(
        onTap: () => mostrarDiagnosticoVoz(context),
        child: Container(
          margin: const EdgeInsets.only(left: 6),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: const Color(0xFFB71C1C), borderRadius: BorderRadius.circular(10)),
          child: Text(problema, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        ),
      ),
    IconButton(
      key: const Key('diagnosticoVoz'),
      visualDensity: VisualDensity.compact,
      tooltip: 'Diagnóstico de voz',
      onPressed: () => mostrarDiagnosticoVoz(context),
      icon: Icon(Icons.graphic_eq, color: problema != null ? Colors.redAccent : Colors.white70, size: 22),
    ),
  ]);
}
