// Diagnóstico de la voz de la clase: micrófono, voz que sale, voz que llega
// y lo que el otro lado reporta. Sirve igual al instructor y al estudiante.

part of 'torre_screen.dart';

/// Abre el panel de diagnóstico de voz.
Future<void> mostrarDiagnosticoVoz(BuildContext context, {Map<String, dynamic>? Function()? fuente}) {
  return showDialog<void>(context: context, builder: (_) => _DiagnosticoVoz(fuente: fuente ?? salaDiagnostico));
}

/// Resumen corto para la barra: null si la voz está bien.
String? problemaVoz(Map<String, dynamic>? d) {
  if (d == null || d['datos'] != true) return null;
  if (d['micEstado'] == 'error') return 'Su micrófono no funciona';
  final otro = d['otro'] as Map<String, dynamic>?;
  if (otro != null && otro['micEstado'] == 'error') return 'El micrófono del otro no funciona';
  if (otro != null && d['silenciado'] != true && otro['recibiendo'] != true) return 'Su voz no le llega al otro';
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

  Widget _fila(bool? ok, String titulo, String detalle) {
    final icono = ok == null ? Icons.help_outline : (ok ? Icons.check_circle : Icons.cancel);
    final color = ok == null ? Colors.white38 : (ok ? Colors.lightGreenAccent : Colors.redAccent);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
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

  Widget _barra(String rotulo, double nivel) => Padding(
        padding: const EdgeInsets.only(left: 28, top: 2, bottom: 4),
        child: Row(children: [
          SizedBox(width: 120, child: Text(rotulo, style: const TextStyle(color: Colors.white54, fontSize: 12))),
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

  String _ruta(Map<String, dynamic>? x) {
    final r = x?['ruta'];
    if (r == 'relay') return ' · por servidor de respaldo';
    if (r == 'directa') return ' · directa';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final d = this.d;
    final otro = d?['otro'] as Map<String, dynamic>?;
    final sal = d?['salida'] as Map<String, dynamic>?;
    final ent = d?['entrada'] as Map<String, dynamic>?;
    final datos = d?['datos'] == true;
    final micOk = d?['micEstado'] == 'listo' && d?['micViva'] == true;
    final silenciado = d?['silenciado'] == true;
    final otroNombre = d?['rol'] == 'instructor' ? 'el estudiante' : 'el instructor';
    final elOtro = otroNombre[0].toUpperCase() + otroNombre.substring(1);
    final alOtro = 'a${otroNombre.substring(1)}'; // «al estudiante»
    final delOtro = 'de${otroNombre.substring(1)}'; // «del estudiante»

    // Lo más probable que esté fallando, en una frase.
    String consejo;
    if (d == null) {
      consejo = 'La clase solo funciona en la página web.';
    } else if (!datos) {
      consejo = 'No hay conexión con $otroNombre. Revisen el código de la sala y el internet.';
    } else if (d['micEstado'] == 'error') {
      consejo = '${d['micError']} Luego pulse «Reintentar micrófono y voz».';
    } else if (d['micEstado'] == 'pidiendo') {
      consejo = 'El navegador está pidiendo permiso para el micrófono: acéptelo arriba, junto a la dirección.';
    } else if (silenciado) {
      consejo = 'Su micrófono está silenciado en el chat. Actívelo con el botón del micrófono.';
    } else if (otro != null && otro['micEstado'] == 'error') {
      consejo = '$elOtro no tiene micrófono: debe abrir este mismo panel y seguir lo que dice.';
    } else if (otro != null && otro['recibiendo'] != true) {
      consejo = 'Su voz no le está llegando $alOtro. Pulse «Reintentar micrófono y voz».';
    } else if (otro != null && otro['sonando'] != true) {
      consejo = 'A${otroNombre.substring(1)} le llega su voz pero su navegador no la reproduce: debe tocar su pantalla o abrir este panel.';
    } else if (ent == null || ent['fluye'] != true) {
      consejo = 'No le llega la voz $delOtro. Pídale que abra este panel.';
    } else if (d['sonando'] != true) {
      consejo = 'Le llega la voz pero el navegador no la reproduce. Pulse «Activar sonido».';
    } else {
      consejo = 'Todo en orden. Si aun así no se oye, revisen el volumen y los audífonos.';
    }

    return AlertDialog(
      backgroundColor: const Color(0xFF14242B),
      title: const Text('Diagnóstico de voz', style: TextStyle(color: Colors.white)),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(color: const Color(0xFF263238), borderRadius: BorderRadius.circular(6)),
              child: Text(consejo, key: const Key('consejoVoz'), style: const TextStyle(color: Colors.white, fontSize: 13.5)),
            ),
            _fila(datos, 'Conexión con $otroNombre', datos ? 'Conectados' : 'Sin conexión'),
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
            _fila(sal == null ? (datos ? false : null) : sal['fluye'] == true, 'Mi voz sale hacia $otroNombre',
                sal == null ? 'No hay llamada de salida' : 'Conexión ${sal['ice']}${_ruta(sal)}'),
            _fila(otro == null ? null : otro['recibiendo'] == true && otro['sonando'] == true, '$elOtro oye mi voz',
                otro == null ? 'Sin datos del otro lado todavía' : (otro['recibiendo'] == true ? (otro['sonando'] == true ? 'Le llega y suena' : 'Le llega pero su navegador no la reproduce') : 'No le llega')),
            if (otro != null) _barra('Cómo le llega:', (otro['nivelQueMeLlega'] as num?)?.toDouble() ?? 0),
            _fila(ent == null ? (datos ? false : null) : ent['fluye'] == true && d?['sonando'] == true, 'Oigo $alOtro',
                ent == null
                    ? 'No llega su voz${otro != null && otro['micEstado'] == 'error' ? ': su micrófono no funciona' : ''}'
                    : (d?['sonando'] == true ? 'Llega y suena${_ruta(ent)}' : '${d?['errorSonido'] ?? 'Llega pero no suena'}')),
            _barra('Su voz:', (d?['nivelOtro'] as num?)?.toDouble() ?? 0),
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
