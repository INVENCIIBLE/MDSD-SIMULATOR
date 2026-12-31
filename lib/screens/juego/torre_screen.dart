// Pantalla del simulador de torre MDSD: mapa, HUD, micrófono, voces y menú.

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../juego/estudio/banco_preguntas.dart';
import '../../juego/torre/aproximacion_rnav.dart';
import '../../juego/torre/clase.dart';
import '../../juego/torre/config_tiras.dart';
import '../../juego/torre/fraseologia.dart';
import '../../juego/torre/mdsd_datos.dart';
import '../../juego/torre/medidor.dart';
import '../../juego/torre/motor_torre.dart';
import '../../juego/torre/operaciones.dart';
import '../../juego/torre/radiotelefonia.dart';
import '../../juego/torre/personal_pista.dart';
import '../../juego/torre/pizarra.dart';
import '../../juego/torre/plan_vuelo.dart';
import '../../juego/torre/salidas_sid.dart';
import '../../juego/torre/situaciones.dart';
import '../../services/sala/sala.dart';
import '../../services/voz_torre.dart';
import '../../services/whisper/whisper.dart';
import 'estudio_screen.dart';
import 'autorizaciones_screen.dart';
import 'cambio_pista_screen.dart';
import 'reautorizaciones_screen.dart';
import 'ejercicios_salidas_screen.dart';
import 'errores_fpl_screen.dart';
import 'fraseologia_twr_screen.dart';
import 'frecuencias_screen.dart';
import 'personal_pista_screen.dart';
import 'planes_vfr_screen.dart';
import 'examen_ingles_screen.dart';

part 'cursores.dart';
part 'diagnostico_voz.dart';
part 'dibujo.dart';
part 'en_vivo.dart';
part 'instructor_screen.dart';
part 'mapa_personal.dart';
part 'mapa_vfr.dart';
part 'medidor_mapa.dart';
part 'ventanas_fpl.dart';

/// Casilla (índice, 0 = la 1 de abajo) donde entra una tira de salida recién
/// impresa: justo encima de la última tira. Con el tablero vacío, la 4. Si la
/// última está en la 10 (o más arriba), la vacía más cercana entre la 1 y la
/// 10, primero hacia abajo. Con las 10 llenas, la primera vacía por encima.
int casillaParaSalida(List<String?> casillas, {int inicial = 3, int tope = 10}) {
  final ultima = casillas.lastIndexWhere((c) => c != null);
  if (ultima < 0) return inicial < casillas.length ? inicial : casillas.length;
  final encima = ultima + 1;
  if (encima < tope && encima < casillas.length && casillas[encima] == null) return encima;
  // Primero dentro de las 10 casillas, la más cercana a la última.
  final dentro = min(tope, casillas.length);
  for (var d = 1; d <= dentro; d++) {
    final abajo = min(ultima, dentro) - d, arriba = ultima + d;
    if (abajo >= 0 && casillas[abajo] == null) return abajo;
    if (arriba < dentro && casillas[arriba] == null) return arriba;
  }
  // Las 10 llenas: la primera vacía por encima.
  final i = casillas.indexOf(null, dentro);
  return i < 0 ? casillas.length : i;
}

/// Saca del tablero las tiras que ya no están ([viva] falso) y baja una
/// casilla todas las que estaban por encima de cada una que salió. Devuelve,
/// de las que se movieron, la casilla donde estaban (para animarlas).
Map<String, int> quitarYBajarTiras(List<String?> casillas, bool Function(String id) viva) {
  final antes = {for (var i = 0; i < casillas.length; i++) if (casillas[i] != null) casillas[i]!: i};
  for (var i = casillas.length - 1; i >= 0; i--) {
    final id = casillas[i];
    if (id != null && !viva(id)) {
      casillas.removeAt(i);
      casillas.add(null);
    }
  }
  return _movidas(casillas, antes);
}

/// Baja todas las tiras hasta abajo, sin huecos y en el mismo orden.
Map<String, int> bajarTodasLasTiras(List<String?> casillas) {
  final antes = {for (var i = 0; i < casillas.length; i++) if (casillas[i] != null) casillas[i]!: i};
  final tiras = casillas.whereType<String>().toList();
  for (var i = 0; i < casillas.length; i++) {
    casillas[i] = i < tiras.length ? tiras[i] : null;
  }
  return _movidas(casillas, antes);
}

Map<String, int> _movidas(List<String?> casillas, Map<String, int> antes) => {
      for (var i = 0; i < casillas.length; i++)
        if (casillas[i] != null && antes[casillas[i]] != null && antes[casillas[i]] != i) casillas[i]!: antes[casillas[i]]!,
    };

class TorreScreen extends StatefulWidget {
  const TorreScreen({super.key});

  /// Se apaga en los tests (no hay plugins de voz ni de sonido).
  static bool sonidosActivos = true;

  /// Servidor de Operaciones con que arranca la pantalla (las pruebas lo dejan vacío).
  static String servidorOps = servidorOperacionesPorDefecto;

  @override
  State<TorreScreen> createState() => _TorreScreenState();
}

/// Distintivos del mapa: dónde los dejó el usuario y dónde quedaron pintados.
class _Etiquetas {
  static const double radioMin = 26, radioMax = 95;
  final Map<String, Offset> movidas = {}; // id -> desplazamiento (px) desde el avión
  final Map<String, Rect> cajas = {};
  final Map<String, Offset> avion = {};
  final Map<String, Offset> todos = {}; // todos los aviones pintados, también los estacionados
  final Map<String, Offset> vfr = {}; // dónde quedó pintado cada tránsito VFR

  /// Avión (o su distintivo) bajo el punto, el más cercano a menos de 24 px.
  String? avionEn(Offset o) {
    final r = enPunto(o);
    if (r != null) return r;
    String? mejor;
    var dMin = 24.0;
    todos.forEach((id, p) {
      final d = (p - o).distance;
      if (d < dMin) {
        dMin = d;
        mejor = id;
      }
    });
    return mejor;
  }

  String? enPunto(Offset o) {
    String? r;
    cajas.forEach((id, caja) {
      if (caja.inflate(7).contains(o)) r = id;
    });
    return r;
  }

  void mover(String id, Offset dedo) {
    final a = avion[id];
    if (a == null) return;
    var d = dedo - a;
    final l = d.distance;
    if (l < 1) return;
    d = d * (l.clamp(radioMin, radioMax) / l);
    movidas[id] = d;
  }
}

/// Frase de ejemplo de la prueba de micrófono y lo que debe reconocerse.
class _FrasePrueba {
  final String texto, indicativo;
  final Clave clave;
  const _FrasePrueba(this.texto, this.indicativo, this.clave);
}

const List<String> _avionesPrueba = ['JBU1164', 'DWI537', 'CMP242', 'AAL119'];
const List<_FrasePrueba> _frasesPrueba = [
  _FrasePrueba('JetBlue 1164, pista 18, autorizado a aterrizar', 'JBU1164', Clave.aterrizar),
  _FrasePrueba('Arajet 537, retroceso y encendido aprobado', 'DWI537', Clave.retroceso),
  _FrasePrueba('American 119, ruede a punto de espera alfa pista 18', 'AAL119', Clave.puntoEspera),
  _FrasePrueba('Copa 242, efectúe giro de 180 en foxtrot, abandone pista vía delta', 'CMP242', Clave.giro180),
  _FrasePrueba('Arajet 537, pista 18, autorizado a despegar', 'DWI537', Clave.despegar),
  _FrasePrueba('Charlie mike papa 242, contacte salida 119 decimal 3', 'CMP242', Clave.contacte),
];

const Map<Clave, String> _nombreClave = {
  Clave.retroceso: 'retroceso', Clave.encendido: 'encendido', Clave.aterrizar: 'aterrizar', Clave.despegar: 'despegar',
  Clave.aproximacion: 'continuar aproximación', Clave.autorizado: 'autorizado', Clave.continuar: 'continuar', Clave.rodar: 'rodar',
  Clave.transito: 'tránsito', Clave.vista: 'a la vista', Clave.detras: 'detrás', Clave.alinear: 'rodar a posición y mantener',
  Clave.puntoEspera: 'punto de espera', Clave.mantener: 'mantener', Clave.finalCorta: 'final', Clave.abandonar: 'abandonar pista',
  Clave.idaAlAire: 'ida al aire', Clave.contacte: 'contactar salida', Clave.cruce: 'cruzar', Clave.mantengaFuera: 'mantener fuera',
  Clave.backtrack: 'backtrack', Clave.porPista: 'por la pista', Clave.giro180: 'giro de 180', Clave.expedite: 'expedite',
  Clave.listoDespegue: 'listo para despegue',
};

class _Linea {
  final String quien, texto;
  final bool sistema, controlador;
  const _Linea(this.quien, this.texto, {this.sistema = false, this.controlador = false});

  /// Color de la línea: torre blanca, aviones azul, Operaciones gris y avisos
  /// del simulador amarillos.
  Color get color => sistema
      ? const Color(0xFFFFD54F)
      : controlador
          ? Colors.white
          : quien == 'OPERACIONES'
              ? const Color(0xFFB0BEC5)
              : const Color(0xFF64B5F6);
}

class _TorreScreenState extends State<TorreScreen> {
  MotorTorre? motor;
  late final VozTorre voz;
  Timer? _reloj;
  DateTime _ultimo = DateTime.now();

  // Menú
  Dificultad dificultad = Dificultad.facil;
  bool idiomaPorAerolinea = true; // la torre debe hablarle a cada avión en su idioma
  IdiomaPractica idioma = IdiomaPractica.mixto; // mixto, solo inglés o solo español
  String pista = '18';
  // Tránsitos VFR que cruzan de este a oeste (y al revés)
  bool vfrActivos = true;
  bool atcActivo = false; // turno libre con autorizaciones ATC
  int minutosAtc = 2; // minutos entre la autorización ATC y la llamada de retroceso
  int cruceVfr = 600; // segundos de 10 NM a 10 NM: 600 real, 420 rápido
  int descansoVfr = 300; // segundos antes de que vuelva a salir: 120, 300 o 600

  // Prueba de micrófono
  bool enMic = false;
  String oidoMic = '';
  String interpretadoMic = ''; // lo que arregló Haiku en la prueba
  bool interpretando = false;
  Orden? ordenMic;
  final Set<int> logradasMic = {};
  final TextEditingController _textoMic = TextEditingController();

  // Radio de Operaciones
  final Operaciones ops = Operaciones(servidor: TorreScreen.servidorOps);
  final TextEditingController _textoServidor = TextEditingController();
  bool canalOps = false; // lo escrito va a Operaciones en vez de a los aviones
  String? pttCanal; // 'twr' u 'ops' mientras se mantiene pulsado el radio
  // Lo último que oyó el micrófono: se ve unos segundos arriba, junto al estado del radio.
  String _oido = '';
  DateTime _oidoHasta = DateTime(0);
  Timer? _borrarOido;
  bool get pttPulsado => pttCanal != null;
  bool opsPensando = false;

  // Clase con instructor (este es el estudiante)
  String? claseCodigo; // sala en la que está
  String claseEstado = 'cerrado';
  String claseDetalle = '';
  bool claseUniendo = false;
  bool claseSilenciado = false;
  bool turnoClase = false; // el turno lo maneja el instructor
  final _Cursores cursores = _Cursores();
  List<Map<String, dynamic>> genteClase = []; // quiénes están en la sala
  final TextEditingController _textoNombre = TextEditingController();
  double _tFoto = 0;
  final TextEditingController _textoCodigo = TextEditingController();
  bool get enClase => claseCodigo != null;

  // Sala propia para que otros miren mi turno (practicando solo).
  bool permitirEspectadores = false;
  bool? vistaAncha; // menú: null = según el ancho; true = computadora; false = celular
  String modoMenu = 'turno'; // modo elegido en el menú: turno, situaciones, estudio, clase, vivo

  // Modo estudio: banco de la guía del IDAC.
  List<PreguntaGuia>? guia, carta; // Guía IDAC y Carta de Acuerdo APP Las Américas
  bool estudioCarta = false; // sección elegida en Estudio
  List<PreguntaGuia>? get bancoEstudio => estudioCarta ? carta : guia;
  int? estudioCantidad = 30; // null = cantidad personalizada
  String? estudioMateria; // null = todas
  final TextEditingController _textoCantidad = TextEditingController();

  // Situación (ejercicio prehecho) en curso: null en un turno normal.
  Situacion? situacion;
  EvaluadorSituacion? evalSit;
  double analisis = 0; // segundos de análisis que quedan (el reloj no corre)
  bool resultadoVisto = false;
  bool get enAnalisis => situacion != null && analisis > 0;
  bool salaPropia = false; // la sala en la que estoy es mía (claseCodigo)
  final _Lapiz lapiz = _Lapiz();

  /// Mando el turno a la sala (al instructor, o a los que miran).
  bool get transmitoTurno => (turnoClase || salaPropia) && claseEstado == 'conectado';

  /// El dibujo lo manda el dueño de la sala; practicando solo, el dueño soy yo.
  bool get soyDuenoDibujo => !enClase || salaPropia;

  // Juego
  bool pausa = false;
  int velocidad = 1;
  final List<_Linea> registro = [];
  final TextEditingController _texto = TextEditingController();
  final FocusNode _foco = FocusNode();
  final ScrollController _scroll = ScrollController();
  final ScrollController _scrollLlegadas = ScrollController(), _scrollSalidas = ScrollController();
  String? seleccionado;
  // Tablero de tirillas: casillas (null = vacía).
  static const int casillasMin = 10;
  final List<String?> ordenLlegadas = List.filled(casillasMin, null, growable: true);
  final List<String?> ordenSalidas = List.filled(casillasMin, null, growable: true);
  /// Tiras que acaban de bajar: casilla de donde vienen y un número para que
  /// la animación arranque de nuevo cada vez que bajan.
  final Map<String, (int, int)> _tirasBajando = {};
  int _vecesBajadas = 0;
  final Set<String> tirasMarcadas = {}; // check: ya lo autoricé a aterrizar
  // Marcas de las tiras (idioma, C+APP, propia): dónde van y lo marcado en cada tira.
  final ConfigTiras configTiras = ConfigTiras();
  final Map<String, Map<String, String>> marcasTira = {}; // tira → marca → opción elegida
  bool _tirasSinGuardar = false; // cambios del menú de tiras aún no guardados
  final Set<String> tirasSacadas = {}; // sacada del tablero: algo pendiente
  final Map<String, String> horaRodaje = {}, horaDespegue = {};
  // Doble clic en el mapa: último toque (hora y lugar).
  DateTime _ultimoToqueMapa = DateTime(0);
  Offset _lugarToqueMapa = Offset.zero;
  final Map<String, String> horaToque = {}, horaCalzos = {}; // llegadas: aterrizaje y llegada a la posición
  bool verTiras = false; // en el teléfono: tiras en lugar del registro
  // Registro de radio flotante sobre el radar (pantalla ancha).
  bool chatAbierto = true;
  double _chatAncho = 560, _chatAlto = 200;
  Offset _chatPos = const Offset(58, 8); // izquierda y abajo
  int _chatVistas = 0; // líneas que ya había al minimizarlo
  bool verFpl = false; // ventanas Non Active FPL y Departure FPL

  /// Redibuja la pantalla (para las partes en otros archivos).
  void _refrescar() {
    if (mounted) setState(() {});
  }
  bool listaAbierta = false; // en el teléfono arranca plegada para no tapar el mapa
  String aviso = '';
  DateTime _tAviso = DateTime.fromMillisecondsSinceEpoch(0);

  // Vista del mapa
  double zoom = 1;
  double giro = 0;
  Offset centro = const Offset(-170, -110); // metros
  double _zoomIni = 1, _giroIni = 0;
  Offset _centroIni = Offset.zero;
  Offset _focoIni = Offset.zero;
  final _Etiquetas etiquetas = _Etiquetas();
  String? _arrastra; // distintivo que se está moviendo
  final _MedidorMapa medidor = _MedidorMapa(); // clic central: distancias
  static const double zoomMin = 0.015, zoomMax = 12;

  @override
  void initState() {
    super.initState();
    voz = VozTorre(activa: TorreScreen.sonidosActivos)
      ..alCambiar = () {
        if (mounted) setState(() {});
      }
      ..alEnviar = _enviar
      ..alAviso = _avisar
      ..pausaParaCortar = ((t) => enMic ? _pausaPrueba(t) : motor?.pausaParaCortar(t))
      ..inglesInicial = _inglesUltimoQueLlamo
      ..inglesPara = ((t) => motor?.inglesPara(t, siempre: evalSit != null));
    voz.iniciar();
    _cargarAprendizaje();
    cargarGuia().then((g) {
      if (mounted) setState(() => guia = g);
    }).catchError((_) {});
    cargarGuia(ruta: rutaCartaApp).then((g) {
      if (mounted) setState(() => carta = g);
    }).catchError((_) {});
    vestibuloIniciar();
    _publicarEstado();
    HardwareKeyboard.instance.addHandler(_tecla);
  }

  /// Barra espaciadora = botón del radio de torre: se mantiene para hablar y
  /// la instrucción sale al soltarla. Si se está escribiendo, es un espacio.
  bool _tecla(KeyEvent e) {
    if (e.logicalKey != LogicalKeyboardKey.space) return false;
    if (motor == null || enMic || !mounted) return false;
    if (pttCanal == null) {
      final foco = FocusManager.instance.primaryFocus;
      final ctx = foco?.context;
      if (_foco.hasFocus || (ctx != null && (ctx.widget is EditableText || ctx.findAncestorWidgetOfExactType<EditableText>() != null))) return false; // escribiendo
      if (ModalRoute.of(context)?.isCurrent == false) return false; // hay un diálogo abierto
    }
    if (e is KeyDownEvent) {
      // Shift + barra: se habla en inglés. Ctrl + barra: en español. La barra
      // sola deja que el idioma lo ponga el avión (o que Whisper lo detecte).
      final k = HardwareKeyboard.instance;
      _pttAbajo(k.isShiftPressed ? 'twrEn' : (k.isControlPressed ? 'twrEs' : 'twr'));
    } else if (e is KeyUpEvent && (pttCanal == 'twr' || pttCanal == 'twrEn' || pttCanal == 'twrEs')) {
      _pttArriba();
    }
    return true;
  }

  // Lo aprendido de las frases se guarda en el dispositivo.
  Future<void> _cargarAprendizaje() async {
    try {
      final p = await SharedPreferences.getInstance();
      final j = p.getString('aprendizaje');
      if (j != null) aprendizaje.deJson(jsonDecode(j) as Map<String, dynamic>);
      voz.micId = p.getString('microfono');
      final s = p.getString('servidorOps');
      if (s != null && s.isNotEmpty) ops.servidor = s;
      _textoServidor.text = ops.servidor;
      permitirEspectadores = p.getBool('espectadores') ?? false;
      vfrActivos = p.getBool('vfrActivos') ?? true;
      atcActivo = p.getBool('atcActivo') ?? false;
      final minAtc = int.tryParse(p.getString('minutosAtc') ?? '');
      if (const [1, 2, 3].contains(minAtc)) minutosAtc = minAtc!;
      final cruce = int.tryParse(p.getString('cruceVfr') ?? '');
      if (const [600, 420].contains(cruce)) cruceVfr = cruce!;
      final descanso = int.tryParse(p.getString('descansoVfr') ?? '');
      if (const [120, 300, 600].contains(descanso)) descansoVfr = descanso!;
      voz.usarWhisper = kIsWeb && p.getString('reconocedor') == 'whisper';
      if (voz.usarWhisper) _cargarWhisper();
      final vista = p.getString('vistaMenu');
      vistaAncha = vista == null ? null : vista == 'pc';
      final modo = p.getString('modoMenu');
      if (const ['turno', 'situaciones', 'estudio', 'clase', 'vivo', 'tiras'].contains(modo)) modoMenu = modo!;
      final tiras = p.getString('configTiras');
      if (tiras != null) configTiras.deJson(jsonDecode(tiras) as Map<String, dynamic>);
      final guardado = p.getString('nombre') ?? '';
      _textoNombre.text = guardado.isNotEmpty ? guardado : nombreAlAzar();
      if (guardado.isEmpty) await p.setString('nombre', _textoNombre.text);
      if (mounted) setState(() {});
      _publicarEstado();
    } catch (_) {}
  }

  Future<void> _guardarAprendizaje() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('aprendizaje', jsonEncode(aprendizaje.aJson()));
    } catch (_) {}
  }

  @override
  void dispose() {
    _borrarOido?.cancel();
    _avanceWhisper?.cancel();
    HardwareKeyboard.instance.removeHandler(_tecla);
    _reloj?.cancel();
    voz.cerrar();
    _texto.dispose();
    _textoMic.dispose();
    _textoServidor.dispose();
    _textoCodigo.dispose();
    _textoCantidad.dispose();
    _textoNombre.dispose();
    if (enClase) salaCerrar();
    _foco.dispose();
    _scroll.dispose();
    _scrollLlegadas.dispose();
    _scrollSalidas.dispose();
    super.dispose();
  }

  // ---------------------------------------------------- prueba de micrófono

  Future<void> _abrirMic() async {
    setState(() {
      enMic = true;
      oidoMic = '';
      interpretadoMic = '';
      ordenMic = null;
      aviso = '';
    });
    await voz.buscarMicrofonos();
    await voz.medir(true);
  }

  Future<void> _cerrarMic() async {
    await voz.cambiarMic(false);
    await voz.medir(false);
    if (mounted) setState(() => enMic = false);
  }

  Future<void> _elegirMic(String? id) async {
    await voz.elegirMic(id);
    try {
      final p = await SharedPreferences.getInstance();
      id == null ? await p.remove('microfono') : await p.setString('microfono', id);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  /// En la prueba, la frase se da por terminada tras una pausa corta si ya
  /// trae avión e instrucción.
  double? _pausaPrueba(String t) {
    final o = interpretar(t, _avionesPrueba);
    return o.indicativo != null && o.claves.isNotEmpty ? 1.3 : null;
  }

  void _resultadoPrueba(String texto) {
    final t = texto.trim();
    if (t.isEmpty || !mounted) return;
    final o = interpretar(t, _avionesPrueba);
    void anotar(Orden o) {
      ordenMic = o;
      for (var i = 0; i < _frasesPrueba.length; i++) {
        if (o.indicativo == _frasesPrueba[i].indicativo && o.tiene(_frasesPrueba[i].clave)) logradasMic.add(i);
      }
    }

    final dudosa = o.indicativo == null || o.claves.isEmpty;
    setState(() {
      oidoMic = t;
      interpretadoMic = '';
      interpretando = dudosa && ops.conHaiku;
      anotar(o);
    });
    if (!interpretando) return;
    // El analizador local no la entendió: se le pide ayuda a Haiku.
    ops.interpretarVoz(t, aviones: [for (final id in _avionesPrueba) {'id': id, 'nombre': indicativoEscrito(id)}]).then((r) {
      if (!mounted || oidoMic != t) return;
      setState(() {
        interpretando = false;
        if (r != null) {
          interpretadoMic = r;
          anotar(interpretar(r, _avionesPrueba));
        }
      });
    });
  }

  // ------------------------------------------------- radio de Operaciones

  Future<void> _guardarServidor(String url) async {
    setState(() => ops.servidor = url.trim().isEmpty ? TorreScreen.servidorOps : url.trim());
    try {
      final p = await SharedPreferences.getInstance();
      url.trim().isEmpty ? await p.remove('servidorOps') : await p.setString('servidorOps', url.trim());
    } catch (_) {}
  }

  /// Con la barra sola se empieza a escuchar en el idioma del último avión
  /// que habló (lo normal es contestarle a él).
  bool _inglesUltimoQueLlamo() {
    final m = motor;
    // En las Situaciones no hay falta por idioma, pero el micrófono igual
    // escucha en el idioma del avión: si no, el inglés se oye en español.
    if (m == null || (!m.config.idiomaPorAerolinea && evalSit == null)) return false;
    for (final l in registro.reversed) {
      if (l.sistema || l.controlador) continue;
      final a = m.avion(l.quien);
      if (a != null) return m.hablaIngles(a);
      final v = m.transitoVfr(l.quien);
      if (v != null) return v.ingles;
    }
    return false;
  }

  Future<void> _pttAbajo(String canal) async {
    if (pttPulsado || motor == null || pausa) return;
    setState(() => pttCanal = canal);
    // Barra sola: el idioma lo pone el avión. Shift + barra o EN: inglés.
    // Ctrl + barra o ES: español.
    await voz.pttInicio(ingles: canal == 'twrEn' ? true : (canal == 'twrEs' ? false : null));
  }

  Future<void> _pttArriba() async {
    final canal = pttCanal;
    if (canal == null) return;
    setState(() => pttCanal = null);
    final t = await voz.pttFin();
    if (t.trim().isEmpty) return;
    _oido = t.trim();
    _oidoHasta = DateTime.now().add(const Duration(seconds: 6));
    _borrarOido?.cancel();
    _borrarOido = Timer(const Duration(seconds: 6, milliseconds: 100), () {
      if (mounted) setState(() {});
    });
    canal == 'ops' ? _enviarOps(t) : _enviar(t);
  }

  Future<void> _enviarOps(String texto) async {
    final m = motor;
    final t = texto.trim();
    if (m == null || t.isEmpty) return;
    setState(() {
      _anotar(_Linea('TORRE ▸ OPS', t, controlador: true));
      opsPensando = true;
    });
    final r = await ops.responder(t, m);
    if (!mounted || motor != m) return;
    setState(() {
      opsPensando = false;
      _anotar(_Linea('OPERACIONES', r.texto), hablado: r.hablado);
    });
    voz.recibir(Transmision(quien: 'OPERACIONES', texto: r.texto, hablado: r.hablado), respuesta: true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  // ------------------------------------------- clase con instructor

  /// Toda línea del registro pasa por aquí: en clase también le llega al instructor.
  void _anotar(_Linea l, {String hablado = '', bool ingles = false}) {
    registro.add(l);
    if (transmitoTurno) {
      salaEnviar(jsonEncode({'t': 'radio', 'quien': l.quien, 'texto': l.texto, 'hablado': hablado, 'sistema': l.sistema, 'controlador': l.controlador, 'ingles': ingles}));
    }
  }

  Future<void> _unirClase() async {
    final codigo = limpiarCodigo(_textoCodigo.text);
    if (codigo.length < 4) {
      _avisarMenu('Escriba el código que le dio el instructor.');
      return;
    }
    setState(() => claseUniendo = true);
    salaEscuchar(alEstado: _estadoClase, alMensaje: _mensajeClase);
    final error = await salaUnir(codigo, micId: voz.micId, nombre: _textoNombre.text.trim());
    if (!mounted) return;
    setState(() {
      claseUniendo = false;
      if (error == null) claseCodigo = codigo;
    });
    if (error != null) {
      salaCerrar();
      _avisarMenu(error);
      return;
    }
    salaEnviar(jsonEncode({'t': 'hola'}));
  }

  void _salirClase() {
    salaEscuchar();
    salaCerrar();
    claseCodigo = null;
    salaPropia = false;
    claseEstado = 'cerrado';
    genteClase = [];
    cursores.porId.clear();
    turnoClase = false;
  }

  void _avisarMenu(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  void _estadoClase(String estado, String detalle) {
    if (!mounted) return;
    setState(() {
      claseEstado = estado;
      claseDetalle = detalle;
    });
    if (estado == 'conectado') salaEnviar(jsonEncode({'t': 'hola'}));
  }

  void _mensajeClase(String texto) {
    if (!mounted) return;
    Map<String, dynamic> j;
    try {
      j = jsonDecode(texto) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    if (lapiz.recibir(j, soyDueno: soyDuenoDibujo, duenoId: _duenoDe(genteClase))) {
      setState(() {});
      return;
    }
    switch (j['t']) {
      case 'cursor':
        cursores.recibir(j);
      case 'cursores':
        setState(() => cursores.visibles = j['v'] != false);
      case 'gente':
        final nueva = [for (final p in (j['lista'] as List? ?? const [])) Map<String, dynamic>.from(p as Map)];
        // Al que entra a mirar le llega el dibujo que ya hay.
        if (salaPropia && nueva.length > genteClase.length) salaEnviar(jsonEncode(lapiz.pizarra.todo()));
        setState(() => genteClase = nueva);
      case 'recargar' when !salaPropia:
        // El instructor tiene una versión más nueva: tomo la publicada.
        if (((j['ver'] as num?)?.toInt() ?? 0) > versionClase) recargarPagina();
      case 'config' when !salaPropia:
        if (((j['ver'] as num?)?.toInt() ?? 0) > versionClase) {
          recargarPagina();
          return;
        }
        // El instructor abrió el turno: arranca (si ya estaba en uno de clase, sigue,
        // con el tipo de ejercicio que él tiene puesto).
        if (motor == null || !turnoClase) {
          _empezar(clase: true, pistaClase: '${j['pista'] ?? '18'}', guiadoClase: j['guiado'] == true);
        } else if (j['guiado'] is bool) {
          setState(() => motor!.guiado = j['guiado'] as bool);
        }
      case 'orden' when !salaPropia:
        final m = motor;
        if (m == null || !turnoClase) return;
        if (j['c'] == 'pausa') {
          if ((j['v'] == true) != pausa) _cambiarPausa();
          return;
        }
        if (j['c'] == 'reiniciar') {
          final vfrAuto = m.vfrAutomatico;
          _empezar(clase: true, pistaClase: '${j['pista'] ?? m.enUso.nombre}', guiadoClase: j['guiado'] is bool ? j['guiado'] as bool : m.guiado);
          motor?.vfrAutomatico = vfrAuto; // el instructor lo dejó encendido o apagado
          return;
        }
        final r = aplicarOrden(m, j);
        _vaciarCola();
        if (r != null) salaEnviar(jsonEncode({'t': 'resultado', 'texto': r}));
        setState(() {});
    }
  }

  void _avisar(String m) {
    if (!mounted) return;
    setState(() {
      aviso = m;
      _tAviso = DateTime.now();
      _anotar(_Linea('SISTEMA', m, sistema: true));
    });
  }

  void _empezar({bool clase = false, String? pistaClase, Situacion? sit, bool guiadoClase = false}) {
    turnoClase = clase;
    situacion = sit;
    evalSit = null;
    resultadoVisto = false;
    setState(() {
      // «?semilla=N» en la dirección web repite el mismo tráfico (para pruebas).
      final semilla = int.tryParse(Uri.base.queryParameters['semilla'] ?? '') ?? 0;
      final ahora = DateTime.now();
      final horaAhora = ahora.hour * 3600 + ahora.minute * 60 + ahora.second;
      if (sit != null) {
        final p = sit.pistaAlAzar();
        final m = MotorTorre(sit.config(p, horaInicio: horaAhora));
        sit.preparar(m);
        motor = m;
        evalSit = EvaluadorSituacion(sit, p);
        analisis = sit.segundosAnalisis.toDouble();
      } else {
        motor = MotorTorre(ConfigTorre(
          dificultad: dificultad,
          pistaEnUso: pistaClase ?? pista,
          semilla: semilla,
          traficoAutomatico: !clase, // en clase el tráfico lo pone el instructor
          horaInicio: horaAhora,
          idiomaPorAerolinea: idiomaPorAerolinea,
          idioma: idioma,
          transitosVfr: vfrActivos,
          duracionCruceVfr: cruceVfr.toDouble(),
          descansoVfr: descansoVfr.toDouble(),
          guiado: clase && guiadoClase, // el instructor mueve los aviones
          autorizacionesAtc: !clase && atcActivo,
          minutosRetrocesoAtc: minutosAtc,
        ));
      }
      ordenLlegadas
        ..clear()
        ..addAll(List.filled(casillasMin, null));
      ordenSalidas
        ..clear()
        ..addAll(List.filled(casillasMin, null));
      tirasMarcadas.clear();
      marcasTira.clear();
      medidor
        ..medidas.clear()
        ..cancelar();
      tirasSacadas.clear();
      horaRodaje.clear();
      horaDespegue.clear();
      horaToque.clear();
      horaCalzos.clear();
      registro.clear();
      pausa = false;
      velocidad = 1;
      seleccionado = null;
      aviso = '';
      zoom = 1;
      giro = 0;
      centro = const Offset(-170, -110);
      etiquetas.movidas.clear();
    });
    _ultimo = DateTime.now();
    _reloj?.cancel();
    _reloj = Timer.periodic(const Duration(milliseconds: 50), (_) => _tick());
    _vaciarCola();
    if (!clase && sit == null && permitirEspectadores && salaDisponible && !enClase) _abrirSalaPropia();
    _publicarEstado();
  }

  /// Abre una sala con mi turno para que otros lo miren desde la lista «En línea ahora».
  Future<void> _abrirSalaPropia() async {
    final m = motor;
    salaEscuchar(alEstado: _estadoClase, alMensaje: _mensajeClase);
    String? error;
    var c = '';
    for (var i = 0; i < 4; i++) {
      c = codigoSalaNuevo();
      error = await salaCrear(c, micId: voz.micId, nombre: _textoNombre.text.trim(), anfitrion: true);
      if (error != 'ocupado') break;
    }
    if (!mounted) return;
    if (error != null || motor == null || motor != m || enClase) {
      if (!enClase) {
        salaEscuchar();
        salaCerrar();
      }
      if (error != null) _avisar('No se pudo abrir la sala para espectadores: $error');
      return;
    }
    setState(() {
      claseCodigo = c;
      salaPropia = true;
      claseEstado = 'esperando';
      claseSilenciado = true; // mi micrófono del chat arranca apagado; se prende con el botón
    });
    salaSilenciar(true);
    _publicarEstado();
  }

  /// Le cuento al vestíbulo qué estoy haciendo.
  void _publicarEstado() {
    vestibuloEstado(
      motor != null ? 'practicando' : 'menu',
      nombre: _textoNombre.text.trim(),
      sala: salaPropia ? claseCodigo : null,
      espectadores: salaPropia,
      pista: motor?.enUso.nombre ?? '',
    );
  }

  // ------------------------------------------------- reconocedor de voz

  Timer? _avanceWhisper;

  /// Descarga Whisper (la primera vez) y muestra el avance en el menú.
  void _cargarWhisper() {
    _avanceWhisper?.cancel();
    _avanceWhisper = Timer.periodic(const Duration(milliseconds: 400), (t) {
      if (!mounted) return t.cancel();
      setState(() {});
      if (Whisper.estado == 'listo' || Whisper.estado == 'error') t.cancel();
    });
    Whisper.cargar().then((_) {
      if (mounted) setState(() {});
    });
  }

  Widget _selectorReconocedor() {
    if (!kIsWeb) return const SizedBox.shrink();
    final estado = Whisper.estado;
    final detalle = !voz.usarWhisper
        ? 'El del navegador arranca al instante. Funciona mejor en Chrome o Edge de computadora.'
        : switch (estado) {
            'listo' => 'Whisper listo${Whisper.dispositivo == 'webgpu' ? ' (con la tarjeta gráfica)' : ''}. Se habla con la barra espaciadora o el botón del radio; al soltar, Whisper escribe lo que dijo. Para que no confunda el idioma: Shift + barra = inglés, Ctrl + barra = español.',
            'error' => 'Whisper no pudo cargar: ${Whisper.error}. Use el del navegador.',
            'cargando' => 'Descargando Whisper la primera vez (unos 80 MB): ${(Whisper.progreso * 100).round()} %. Después queda guardado.',
            _ => 'Whisper se descarga la primera vez (unos 80 MB) y queda guardado en el navegador.',
          };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _segmentos('Reconocimiento de voz', [('Navegador', false), ('Whisper', true)], voz.usarWhisper, (v) {
        voz.usarWhisper = v;
        _guardarPreferencia('reconocedor', v ? 'whisper' : 'navegador');
        if (v) _cargarWhisper();
      }),
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(detalle,
            key: const Key('estadoReconocedor'),
            style: TextStyle(color: estado == 'error' && voz.usarWhisper ? const Color(0xFFFF8A80) : Colors.white54, fontSize: 12, height: 1.3)),
      ),
    ]);
  }

  void _guardarTiras() => _guardarPreferencia('configTiras', jsonEncode(configTiras.aJson()));

  Future<void> _guardarPreferencia(String clave, Object v) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (v is bool) await p.setBool(clave, v);
      if (v is String) await p.setString(clave, v);
    } catch (_) {}
  }

  void _salir() {
    if (enClase) _salirClase();
    _reloj?.cancel();
    voz.cambiarMic(false);
    voz.pausar(true).then((_) => voz.pausar(false));
    setState(() {
      motor = null;
      situacion = null;
      evalSit = null;
    });
    _publicarEstado();
  }

  void _tick() {
    final m = motor;
    final ahora = DateTime.now();
    final dt = ahora.difference(_ultimo).inMicroseconds / 1e6 < 0.05 ? 0.05 : min(0.2, ahora.difference(_ultimo).inMicroseconds / 1e6);
    _ultimo = ahora;
    if (m != null && transmitoTurno) {
      _tFoto += dt;
      if (_tFoto >= 0.5) {
        _tFoto = 0;
        salaEnviar(jsonEncode(FotoClase.de(m, pausa: pausa).aJson()));
      }
    }
    if (m == null || pausa) return;
    final ev = evalSit;
    if (ev != null) {
      if (analisis > 0) {
        // Tiempo de análisis: la escena queda quieta.
        analisis = max(0, analisis - dt);
        _vaciarCola();
        if (mounted) setState(() {});
        return;
      }
      if (!m.terminado && !ev.terminado) m.tick(dt * velocidad);
      ev.tick(m, dt * velocidad);
      _vaciarCola();
      if (ev.terminado && !resultadoVisto) {
        resultadoVisto = true;
        _mostrarResultado(ev);
      }
      if (mounted) setState(() {});
      return;
    }
    if (m.terminado) return;
    m.tick(dt * velocidad);
    _vaciarCola();
    if (mounted) setState(() {});
  }

  void _vaciarCola({bool respuesta = false}) {
    final m = motor;
    if (m == null) return;
    final nuevas = m.tomarTransmisiones();
    if (nuevas.isEmpty) return;
    for (final t in nuevas) {
      _anotar(_Linea(t.quien, t.texto, sistema: t.sistema, controlador: t.controlador), hablado: t.hablado, ingles: t.ingles);
      voz.recibir(t, respuesta: respuesta);
    }
    while (registro.length > 200) {
      registro.removeAt(0);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  void _enviar(String texto) {
    if (enMic) {
      _resultadoPrueba(texto);
      return;
    }
    final m = motor;
    final t = texto.trim();
    if (m == null || t.isEmpty || pausa || m.terminado || enAnalisis || (evalSit?.terminado ?? false)) return;
    if (normalizar(t).contains('operaciones')) {
      _enviarOps(t); // «adelante Operaciones…» también por el micrófono de torre
      return;
    }
    if (ops.conHaiku && !m.entiende(t)) {
      _interpretarYEjecutar(m, t);
      return;
    }
    _ejecutarTorre(m, t);
  }

  /// El analizador local no entendió la frase: Haiku intenta arreglar lo que
  /// el reconocedor oyó mal. Si no puede, la frase sigue como se oyó.
  Future<void> _interpretarYEjecutar(MotorTorre m, String oido) async {
    setState(() => interpretando = true);
    var r = await ops.interpretarVoz(oido, aviones: Operaciones.avionesPara(m), pista: m.enUso.nombre);
    // Haiku no puede convertir lo dicho en «¿tiene el tránsito a la vista?».
    if (r != null && inventaVista(oido, r)) r = null;
    if (!mounted) return;
    setState(() => interpretando = false);
    if (motor != m || m.terminado) return;
    if (r != null && m.entiende(r)) {
      _anotar(_Linea('SISTEMA', 'Se oyó «$oido». Interpretado: «$r».', sistema: true));
      aprendizaje.anotarCorreccion(normalizar(oido), normalizar(r));
      aprendizaje.anotarNoEntendida(oido);
      _ejecutarTorre(m, r, oido: oido);
      _guardarAprendizaje();
    } else {
      if (ops.ultimoFallo.isNotEmpty && ops.ultimoFallo != _falloAvisado) {
        // Una vez por tipo de fallo: si Haiku no contesta, que se sepa.
        _falloAvisado = ops.ultimoFallo;
        _anotar(_Linea('SISTEMA', 'Haiku no pudo revisar la frase (${ops.ultimoFallo}). Sigue con lo que oyó el micrófono.', sistema: true));
      }
      _ejecutarTorre(m, oido);
    }
  }

  String _falloAvisado = '';

  void _ejecutarTorre(MotorTorre m, String t, {String? oido}) {
    final antes = aprendizaje.total + aprendizaje.noEntendidas.length;
    _vaciarCola(); // lo que ya estaba pendiente va detrás de la respuesta
    final ok = m.ejecutar(t, oido: oido);
    evalSit?.registrar(m, t, ok);
    if (aprendizaje.total + aprendizaje.noEntendidas.length != antes) _guardarAprendizaje();
    _vaciarCola(respuesta: true);
    if (!ok && voz.ultimaPttCambio) {
      // Ayuda a saber qué pasó: el micrófono cambió de idioma a mitad de frase.
      voz.ultimaPttCambio = false;
      _anotar(_Linea('SISTEMA',
          'El micrófono pasó a ${voz.ultimaPttIngles ? 'inglés' : 'español'} al oír el indicativo y pudo perder palabras. '
          'Para fijar el idioma desde el principio, use Shift + barra (o EN) para inglés, o Ctrl + barra (o ES) para español.',
          sistema: true));
    }
    if (mounted) setState(() {});
  }

  void _cambiarPausa() {
    setState(() => pausa = !pausa);
    voz.pausar(pausa);
    _ultimo = DateTime.now();
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E1A1F),
      body: SafeArea(child: motor != null ? _juego() : (enMic ? _pantallaMic() : _menu())),
    );
  }

  // ------------------------------------------------------------------ menú

  // ------------------------------------------------------------------ menú

  static const _fondoTarjeta = Color(0xFF15242A);

  Widget _tarjeta({required IconData icono, required String titulo, Widget? accion, required List<Widget> hijos}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(
          color: _fondoTarjeta,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(icono, size: 18, color: Colors.white60),
            const SizedBox(width: 8),
            Expanded(child: Text(titulo, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600))),
            ?accion,
          ]),
          if (hijos.isNotEmpty) const SizedBox(height: 12),
          ...hijos,
        ]),
      );

  Widget _segmentos<T>(String etiqueta, List<(String, T)> opciones, T actual, void Function(T) alElegir) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(etiqueta, style: const TextStyle(color: Colors.white54, fontSize: 12)),
          const SizedBox(height: 6),
          SegmentedButton<T>(
            showSelectedIcon: false,
            segments: [for (final (t, v) in opciones) ButtonSegment<T>(value: v, label: Text(t))],
            selected: {actual},
            onSelectionChanged: (s) => setState(() => alElegir(s.first)),
          ),
        ]),
      );

  Widget _menu() {
    return LayoutBuilder(builder: (context, c) {
      final ancha = vistaAncha ?? c.maxWidth >= 900;
      // Mantener pulsado el título abre la sección secreta (pide el código).
      final titulo = GestureDetector(
        key: const Key('tituloMenu'),
        onLongPress: () => abrirSeccionSecreta(context),
        child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Torre MDSD', style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
          Text('Las Américas · MDSD', style: TextStyle(color: Colors.white60, fontSize: 14)),
        ]),
      );
      final nombre = ActionChip(
        key: const Key('nombreUsuario'),
        avatar: const Icon(Icons.person_outline, size: 18),
        label: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 200),
          child: Text(_textoNombre.text.isEmpty ? 'Su nombre' : _textoNombre.text, overflow: TextOverflow.ellipsis),
        ),
        tooltip: 'Cambiar su nombre',
        onPressed: _cambiarNombre,
      );
      final selectorVista = SegmentedButton<bool>(
        key: const Key('vistaMenu'),
        showSelectedIcon: false,
        segments: [
          ButtonSegment(value: true, icon: const Icon(Icons.desktop_windows_outlined, size: 18), label: ancha ? const Text('Computadora') : null, tooltip: 'Vista de computadora'),
          ButtonSegment(value: false, icon: const Icon(Icons.smartphone, size: 18), label: ancha ? const Text('Celular') : null, tooltip: 'Vista de celular'),
        ],
        selected: {ancha},
        onSelectionChanged: (s) {
          setState(() => vistaAncha = s.first);
          _guardarPreferencia('vistaMenu', s.first ? 'pc' : 'movil');
        },
      );
      final ajustes = IconButton(
        key: const Key('ajustes'),
        onPressed: _abrirAjustes,
        icon: const Icon(Icons.settings_outlined),
        tooltip: 'Ajustes: audio, micrófono y Operaciones',
      );
      final cabecera = ancha
          ? Row(children: [Expanded(child: titulo), nombre, const SizedBox(width: 6), ajustes, const SizedBox(width: 6), selectorVista])
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Expanded(child: titulo), ajustes, selectorVista]),
              const SizedBox(height: 10),
              nombre,
            ]);

      // ── Paneles de cada modo ──
      final turno = _tarjeta(icono: Icons.flight_takeoff, titulo: 'Turno libre', hijos: [
        _selectorReconocedor(),
        _segmentos('Pista en uso', [('18', '18'), ('36', '36')], pista, (v) => pista = v),
        _segmentos('Dificultad', [('Fácil', Dificultad.facil), ('Normal', Dificultad.normal), ('Difícil', Dificultad.dificil)], dificultad, (v) => dificultad = v),
        _segmentos('Idioma', [('Mixto', IdiomaPractica.mixto), ('Inglés', IdiomaPractica.ingles), ('Español', IdiomaPractica.espanol)], idioma, (v) => idioma = v),
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            key: const Key('vfrActivos'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Tránsitos VFR del este y del oeste', style: TextStyle(color: Colors.white)),
            subtitle: const Text('Helicópteros y avionetas que cruzan el aeropuerto', style: TextStyle(color: Colors.white54, fontSize: 12)),
            value: vfrActivos,
            onChanged: (v) {
              setState(() => vfrActivos = v);
              _guardarPreferencia('vfrActivos', v);
            },
          ),
        ),
        if (vfrActivos) ...[
          _segmentos('Cruce de 10 millas a 10 millas', [('10 min (real)', 600), ('7 min (rápido)', 420)], cruceVfr, (v) {
            cruceVfr = v;
            _guardarPreferencia('cruceVfr', '$v');
          }),
          _segmentos('Descanso antes del siguiente', [('2 min', 120), ('5 min', 300), ('10 min', 600)], descansoVfr, (v) {
            descansoVfr = v;
            _guardarPreferencia('descansoVfr', '$v');
          }),
        ],
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            key: const Key('atcActivo'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Con autorizaciones ATC', style: TextStyle(color: Colors.white)),
            subtitle: const Text('Las salidas piden primero la autorización ATC y después el retroceso', style: TextStyle(color: Colors.white54, fontSize: 12)),
            value: atcActivo,
            onChanged: (v) {
              setState(() => atcActivo = v);
              _guardarPreferencia('atcActivo', v);
            },
          ),
        ),
        if (atcActivo)
          _segmentos('Piden el retroceso después de la autorización', [('1 min', 1), ('2 min', 2), ('3 min', 3)], minutosAtc, (v) {
            minutosAtc = v;
            _guardarPreferencia('minutosAtc', '$v');
          }),
        SwitchListTile(
          key: const Key('permitirEspectadores'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Dejar que otros miren mi turno', style: TextStyle(color: Colors.white)),
          value: permitirEspectadores,
          onChanged: salaDisponible
              ? (v) {
                  setState(() => permitirEspectadores = v);
                  _guardarPreferencia('espectadores', v);
                }
              : null,
        ),
        const SizedBox(height: 4),
        FilledButton(
          key: const Key('empezar'),
          onPressed: _empezar,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 18)),
          child: const Text('Empezar turno', style: TextStyle(fontSize: 18)),
        ),
      ]);

      Widget tarjetaEjercicio({required String imagen, required IconData icono, required String titulo, required String texto, required Key clave, required VoidCallback alEntrenar}) =>
          Container(
            width: ancha ? 300 : double.infinity,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.04), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white10)),
            clipBehavior: Clip.antiAlias,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Image.asset(
                imagen,
                height: 150,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(height: 150, color: const Color(0xFF1C3138), child: Center(child: Icon(icono, color: const Color(0xFFFFB74D), size: 40))),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _tituloEjercicio(titulo),
                  const SizedBox(height: 4),
                  _textoEjercicio(texto),
                  const SizedBox(height: 10),
                  FilledButton.tonalIcon(key: clave, onPressed: alEntrenar, icon: const Icon(Icons.play_arrow, size: 18), label: const Text('Entrenar')),
                ]),
              ),
            ]),
          );

      // Ejercicios numerados por fecha: los más viejos arriba y los más nuevos
      // abajo (pedido de wellington, 2026-12-20). Uno nuevo va al final.
      final listaEjercicios = <({String imagen, IconData icono, String titulo, String texto, Key clave, VoidCallback alEntrenar})>[
        for (final sit in situaciones)
          (
            imagen: sit.imagen,
            icono: Icons.image_outlined,
            titulo: sit.titulo,
            texto: sit.descripcion,
            clave: Key('situacion_${sit.id}'),
            alEntrenar: () => _empezar(sit: sit),
          ),
        (
          imagen: 'assets/situaciones/autorizaciones.png',
          icono: Icons.assignment_turned_in_outlined,
          titulo: 'Autorizaciones ATC',
          texto: 'Seis tirillas de salida, con SID o no estandarizadas, tres en español y tres en inglés. Lea la tirilla y autorice, con Control o con Aproximación.',
          clave: const Key('situacion_autorizaciones'),
          alEntrenar: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AutorizacionesScreen(voz: voz, ops: ops))),
        ),
        (
          imagen: 'assets/situaciones/giros_sid.png',
          icono: Icons.alt_route,
          titulo: '¿Izquierda o derecha?',
          texto: 'Sale una pista y una salida normalizada (SID). Diga si vira a la izquierda o a la derecha y vea el avión hacerla. Todas las SID de la 18 y la 36; al final, su porcentaje.',
          clave: const Key('ejercicio_giros'),
          alEntrenar: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const GirosSidScreen())),
        ),
        (
          imagen: 'assets/situaciones/secuencia_18.png',
          icono: Icons.flight_takeoff,
          titulo: 'Secuencia de despegues 18',
          texto: 'Pesados, medianos y ligeros; IFR por su SID y VFR a MDJB o MDLR. Elija el giro (izquierda, derecha o rumbo de pista) y la demora por estela.',
          clave: const Key('ejercicio_secuencia'),
          alEntrenar: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SecuenciaDespeguesScreen())),
        ),
        (
          imagen: 'assets/situaciones/cambio_pista.png',
          icono: Icons.swap_vert,
          titulo: 'Cambio de pista',
          texto: 'Cambió el viento: decida la pista, prepare su condición, llame a Aproximación y negocie el último avión. Después, los cinco dedos: PAPI, ATIS, METAR, llamada y supervisor.',
          clave: const Key('ejercicio_cambio_pista'),
          alEntrenar: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CambioPistaScreen(voz: voz, ops: ops))),
        ),
        (
          imagen: 'assets/situaciones/reautorizaciones.png',
          icono: Icons.call_split,
          titulo: 'Reautorizaciones de salida',
          texto: 'Aproximación cambia la salida de un avión en el punto de espera: rumbo o directo a un punto, con altitud. Dígasela en inglés o en español. SID de la 18 y de la 36.',
          clave: const Key('ejercicio_reautorizaciones'),
          alEntrenar: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReautorizacionesScreen(voz: voz, ops: ops))),
        ),
        (
          imagen: 'assets/situaciones/armar_sid.png',
          icono: Icons.route,
          titulo: 'Cartas de salida normalizada (SID)',
          texto: 'Pista 36 o 18: apréndase los puntos, arme la ruta, diga hacia dónde vira cada avión y qué salida le toca según su destino. Al final, la prueba definitiva: 20 preguntas de memoria.',
          clave: const Key('ejercicio_armar_sid'),
          alEntrenar: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ArmarSidScreen())),
        ),
        (
          imagen: 'assets/situaciones/errores_fpl.png',
          icono: Icons.print_outlined,
          titulo: 'Errores en planes de vuelo',
          texto: 'Diez planes que no imprimen. Ábralos en la Planning Window, busque el error (ruta, DOF o tirilla trabada) y corríjalo con EDIT o COPY hasta que salga la tirilla.',
          clave: const Key('ejercicio_errores_fpl'),
          alEntrenar: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ErroresFplScreen(voz: voz))),
        ),
        (
          imagen: 'assets/situaciones/planes_vfr.png',
          icono: Icons.edit_note,
          titulo: 'Planes de vuelo visuales',
          texto: 'Un piloto VFR le da su plan por la radio: abra la Planning Window vacía con F3 y llénela. Solo las tiras, con información de tránsito, o libre: sus propios planes contra el reloj.',
          clave: const Key('ejercicio_planes_vfr'),
          alEntrenar: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PlanesVfrScreen(voz: voz, ops: ops))),
        ),
        (
          imagen: 'assets/situaciones/personal_pista.png',
          icono: Icons.agriculture,
          titulo: 'Personal en pista',
          texto: 'Juliet Tango, Vigilancia, tractores y Mantenimiento piden entrar. Marque la pista ocupada, lleve sus apuntes y sáquelos antes de que use la pista un avión.',
          clave: const Key('ejercicio_personal_pista'),
          alEntrenar: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PersonalPistaScreen(voz: voz, ops: ops))),
        ),
        (
          imagen: 'assets/situaciones/frecuencias.png',
          icono: Icons.settings_input_antenna,
          titulo: 'Frecuencias',
          texto: 'Torre, aproximación, superficie y autorizaciones de los aeropuertos del país, y el ACC norte y sur. Estudie la tabla y contéstelas de memoria: eligiendo o escribiéndolas.',
          clave: const Key('ejercicio_frecuencias'),
          alEntrenar: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const FrecuenciasScreen())),
        ),
        (
          imagen: 'assets/situaciones/fraseologia_twr.png',
          icono: Icons.record_voice_over,
          titulo: 'Fraseología de torre',
          texto: 'Lea la situación y diga la frase del Doc 4444, o elíjala entre cuatro: del encendido a la ida al aire. También oiga colaciones y corrija las que estén mal.',
          clave: const Key('ejercicio_fraseologia_twr'),
          alEntrenar: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FraseologiaTwrScreen(voz: voz, ops: ops))),
        ),
        (
          imagen: 'assets/situaciones/radiotelefonia.png',
          icono: Icons.podcasts,
          titulo: 'Radiotelefonía',
          texto: 'Cómo se habla por la radio según el RAD 10: quién llama a quién, distintivos, qué significa cada palabra, números, prueba de radio y socorro.',
          clave: const Key('ejercicio_radiotelefonia'),
          alEntrenar: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => FraseologiaTwrScreen(voz: voz, ops: ops, ejercicio: ejercicioRadiotelefonia))),
        ),
      ];

      final ejercicios = _tarjeta(icono: Icons.track_changes, titulo: 'Ejercicios', hijos: [
        Wrap(spacing: 12, runSpacing: 12, children: [
          for (final (i, e) in listaEjercicios.indexed)
            tarjetaEjercicio(imagen: e.imagen, icono: e.icono, titulo: '${i + 1}. ${e.titulo}', texto: e.texto, clave: e.clave, alEntrenar: e.alEntrenar),
        ]),
      ]);

      final banco = bancoEstudio;
      final enMateria = banco == null ? 0 : banco.where((p) => estudioMateria == null || p.materia == estudioMateria).length;
      final estudio = _tarjeta(icono: Icons.menu_book, titulo: 'Estudio', hijos: [
        const Text('Sección', style: TextStyle(color: Colors.white54, fontSize: 12)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (deCarta, clave, nombre) in const [
            (false, 'guia', 'Guía IDAC'),
            (true, 'carta', 'Carta de Acuerdo APP Las Américas'),
          ])
            ChoiceChip(
              key: Key('estudioSeccion_$clave'),
              label: Text(nombre),
              selected: estudioCarta == deCarta,
              onSelected: (_) => setState(() {
                estudioCarta = deCarta;
                estudioMateria = null;
                // Si la sección trae menos preguntas que las elegidas, van todas.
                if ((estudioCantidad ?? 0) > (bancoEstudio?.length ?? 0)) estudioCantidad = -1;
              }),
            ),
        ]),
        const SizedBox(height: 14),
        if (banco == null)
          const Text('Cargando preguntas…', style: TextStyle(color: Colors.white54))
        else ...[
          Text(
            '${estudioCarta ? 'Preguntas de la Carta de Acuerdo APP Las Américas / TWR Las Américas (vigente desde el 1 de octubre de 2018). ' : 'Preguntas de la Guía de estudio del IDAC (Controlador de Tránsito Aéreo – Aeródromo). '}'
            'Salen al azar y sin repetir; al responder verá la correcta.',
            style: const TextStyle(color: Colors.white60, fontSize: 12.5, height: 1.3),
          ),
          const SizedBox(height: 14),
          if (!estudioCarta) ...[
            const Text('Materia', style: TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in [null, ...materiasDe(banco)])
                ChoiceChip(
                  label: Text(m ?? 'Todas (${banco.length})'),
                  selected: estudioMateria == m,
                  onSelected: (_) => setState(() => estudioMateria = m),
                ),
            ]),
            const SizedBox(height: 14),
          ],
          const Text('Cantidad de preguntas', style: TextStyle(color: Colors.white54, fontSize: 12)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            for (final n in const [30, 50, 100, 200])
              ChoiceChip(
                key: Key('estudioCantidad_$n'),
                label: Text('$n'),
                selected: estudioCantidad == n,
                onSelected: n <= enMateria ? (_) => setState(() => estudioCantidad = n) : null,
              ),
            ChoiceChip(
              key: const Key('estudioCantidad_todas'),
              label: Text('Todas ($enMateria)'),
              selected: estudioCantidad == -1,
              onSelected: (_) => setState(() => estudioCantidad = -1),
            ),
            ChoiceChip(
              key: const Key('estudioCantidad_otra'),
              label: const Text('Otra'),
              selected: estudioCantidad == null,
              onSelected: (_) => setState(() => estudioCantidad = null),
            ),
            if (estudioCantidad == null)
              SizedBox(
                width: 90,
                child: TextField(
                  key: const Key('estudioCantidadTexto'),
                  controller: _textoCantidad,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(hintText: '1–$enMateria', isDense: true),
                  onChanged: (_) => setState(() {}),
                ),
              ),
          ]),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('empezarEstudio'),
            onPressed: _empezarEstudio,
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 18)),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Empezar', style: TextStyle(fontSize: 18)),
          ),
        ],
      ]);

      final publicas = ValueListenableBuilder<Vestibulo>(
        valueListenable: vestibulo,
        builder: (context, v, _) {
          final clases = v.clasesPublicas;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Clases públicas', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (!salaDisponible)
              const Text('Solo en la página web (Chrome o Edge).', style: TextStyle(color: Colors.white54, fontSize: 13))
            else if (clases.isEmpty)
              const Text('No hay clases públicas ahora.', key: Key('sinClasesPublicas'), style: TextStyle(color: Colors.white54, fontSize: 13))
            else
              for (final p in clases)
                Padding(
                  key: Key('clase_${p.sala}'),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    const Icon(Icons.co_present_outlined, size: 20, color: Colors.white60),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p.nombre.isEmpty ? 'Instructor' : p.nombre, style: const TextStyle(color: Colors.white), overflow: TextOverflow.ellipsis),
                        Text(
                          '${p.pista.isNotEmpty ? 'Pista ${p.pista} · ' : ''}${p.libre ? 'Busca estudiante' : 'Con estudiante'}',
                          style: TextStyle(color: p.libre ? const Color(0xFFA5D6A7) : Colors.white54, fontSize: 12),
                        ),
                      ]),
                    ),
                    if (p.libre)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilledButton.tonal(
                          onPressed: claseUniendo
                              ? null
                              : () {
                                  _textoCodigo.text = p.sala!;
                                  _unirClase();
                                },
                          child: const Text('Unirse'),
                        ),
                      ),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => InstructorScreen(micId: voz.micId, invitadoCodigo: p.sala, nombre: _textoNombre.text.trim(), espectador: true),
                      )),
                      child: const Text('Mirar'),
                    ),
                  ]),
                ),
          ]);
        },
      );

      final clase = _tarjeta(icono: Icons.school, titulo: 'Clase con instructor', hijos: [
        TextField(
          key: const Key('codigoClase'),
          controller: _textoCodigo,
          textCapitalization: TextCapitalization.characters,
          style: const TextStyle(color: Colors.white, fontSize: 16, letterSpacing: 3, fontWeight: FontWeight.w700),
          decoration: const InputDecoration(hintText: 'CÓDIGO', hintStyle: TextStyle(color: Colors.white38, letterSpacing: 2), isDense: true),
          onSubmitted: (_) => _unirClase(),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.tonalIcon(
            key: const Key('entrarClase'),
            onPressed: claseUniendo ? null : _unirClase,
            icon: claseUniendo ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.login, size: 18),
            label: Text(claseUniendo ? 'Conectando…' : 'Entrar'),
          ),
          OutlinedButton.icon(
            key: const Key('entrarInvitado'),
            onPressed: () {
              final codigo = limpiarCodigo(_textoCodigo.text);
              if (codigo.length < 4) {
                _avisarMenu('Escriba el código que le dio el instructor.');
                return;
              }
              Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => InstructorScreen(micId: voz.micId, invitadoCodigo: codigo, nombre: _textoNombre.text.trim()),
              ));
            },
            icon: const Icon(Icons.visibility, size: 18),
            label: const Text('Invitado'),
          ),
          OutlinedButton.icon(
            key: const Key('soyInstructor'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => InstructorScreen(micId: voz.micId, nombre: _textoNombre.text.trim()))),
            icon: const Icon(Icons.co_present_outlined, size: 18),
            label: const Text('Soy instructor'),
          ),
        ]),
        if (enClase && motor == null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('Conectado a $claseCodigo. Esperando al instructor…', style: const TextStyle(color: Colors.lightGreenAccent, fontSize: 13)),
          ),
        const Divider(color: Colors.white10, height: 28),
        publicas,
      ]);

      final enVivo = _tarjeta(icono: Icons.podcasts, titulo: 'En vivo', hijos: [
        _SeccionEnVivo(
          alMirar: (p) => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => InstructorScreen(micId: voz.micId, invitadoCodigo: p.sala, nombre: _textoNombre.text.trim(), espectador: true),
          )),
        ),
      ]);

      final tiras = _tarjeta(icono: Icons.view_agenda_outlined, titulo: 'Tiras', hijos: [
        const Text(
          'Encienda las marcas que quiere en sus tiras y elija dónde van en el cuadrito de la derecha de cada una. '
          'En el turno, al tocar una opción queda solo esa, en negrita; al tocarla otra vez vuelven todas.',
          style: TextStyle(color: Colors.white60, fontSize: 12.5, height: 1.35),
        ),
        const SizedBox(height: 14),
        _ajustesMarcas(deAire: true),
        const Divider(color: Colors.white10, height: 28),
        _ajustesMarcas(deAire: false),
        const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 6, alignment: WrapAlignment.spaceBetween, children: [
          FilledButton.icon(
            key: const Key('guardarTiras'),
            onPressed: _tirasSinGuardar
                ? () {
                    setState(() => _tirasSinGuardar = false);
                    _guardarTiras();
                  }
                : null,
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text('Guardar en este navegador'),
          ),
          TextButton.icon(
            key: const Key('restablecerTiras'),
            onPressed: () => _cambiarTiras(configTiras.restablecer),
            icon: const Icon(Icons.restart_alt, size: 18),
            label: const Text('Restablecer'),
          ),
        ]),
        const SizedBox(height: 6),
        Text(
          _tirasSinGuardar ? 'Hay cambios sin guardar' : 'Guardado en este navegador: se recupera al volver a abrir',
          style: TextStyle(color: _tirasSinGuardar ? const Color(0xFFFFD54F) : Colors.white38, fontSize: 12),
        ),
      ]);

      final panel = switch (modoMenu) {
        'tiras' => tiras,
        'situaciones' => ejercicios,
        'estudio' => estudio,
        'clase' => clase,
        'vivo' => enVivo,
        _ => turno,
      };

      // ── Tarjetas de modo ──
      final modos = ValueListenableBuilder<Vestibulo>(
        valueListenable: vestibulo,
        builder: (context, v, _) {
          final n = v.clasesPublicas.length;
          final tarjetas = [
            _modo('turno', Icons.flight_takeoff, 'Turno libre', 'Tráfico continuo'),
            _modo('situaciones', Icons.track_changes, 'Ejercicios', '${listaEjercicios.length} ejercicios'),
            _modo('estudio', Icons.menu_book, 'Estudio', guia == null ? 'Guía IDAC' : '${guia!.length + (carta?.length ?? 0)} preguntas'),
            _modo('clase', Icons.school, 'Clase', n == 0 ? 'Con instructor' : (n == 1 ? '1 clase pública' : '$n clases públicas')),
            _modo('vivo', Icons.podcasts, 'En vivo', !salaDisponible || v.gente.isEmpty ? 'Mirar a otros' : '${v.gente.length} en línea · ${v.practicando} practicando'),
            _modo('tiras', Icons.view_agenda_outlined, 'Tiras', 'Personalizar marcas'),
          ];
          if (ancha) {
            return Row(children: [
              for (var i = 0; i < tarjetas.length; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(child: tarjetas[i]),
              ],
            ]);
          }
          return Column(children: [
            for (var i = 0; i < tarjetas.length; i += 2) ...[
              if (i > 0) const SizedBox(height: 10),
              Row(children: [
                Expanded(child: tarjetas[i]),
                const SizedBox(width: 10),
                Expanded(child: i + 1 < tarjetas.length ? tarjetas[i + 1] : const SizedBox()),
              ]),
            ],
          ]);
        },
      );

      const pie = Text(
        'Simulador de ocio. No sustituye los oficiales de ninguna institución.',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white30, fontSize: 11),
      );

      final contenido = SingleChildScrollView(
        padding: ancha ? const EdgeInsets.symmetric(horizontal: 24, vertical: 28) : const EdgeInsets.fromLTRB(16, 20, 16, 20),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: ancha ? 1040 : 520),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              cabecera,
              SizedBox(height: ancha ? 22 : 18),
              modos,
              const SizedBox(height: 14),
              ancha && (modoMenu == 'turno' || modoMenu == 'tiras') ? Center(child: SizedBox(width: 560, child: panel)) : panel,
              const SizedBox(height: 20),
              pie,
            ]),
          ),
        ),
      );
      // Vista de computadora forzada en pantalla angosta: mantiene su ancho y
      // se desplaza de lado, como una página de escritorio en el celular.
      if (ancha && c.maxWidth < 900) {
        return SingleChildScrollView(scrollDirection: Axis.horizontal, child: SizedBox(width: 1000, child: contenido));
      }
      return contenido;
    });
  }

  void _empezarEstudio() {
    final banco = bancoEstudio;
    if (banco == null) return;
    final disponibles = banco.where((p) => estudioMateria == null || p.materia == estudioMateria).length;
    final n = switch (estudioCantidad) {
      null => int.tryParse(_textoCantidad.text.trim()) ?? 0,
      -1 => disponibles,
      final c => c,
    };
    if (n < 1) {
      _avisarMenu('Escriba cuántas preguntas quiere (1 a $disponibles).');
      return;
    }
    var preguntas = elegirPreguntas(banco, n, materia: estudioMateria);
    if (estudioCarta) preguntas = [for (final p in preguntas) p.mezclada()];
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EstudioScreen(preguntas: preguntas)));
  }

  /// Una tarjeta de modo de juego del menú.
  Widget _modo(String id, IconData icono, String titulo, String linea) {
    final activo = modoMenu == id;
    return Material(
      color: activo ? const Color(0xFF1E3A44) : _fondoTarjeta,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: activo ? const Color(0xFF90CAF9) : Colors.white10, width: activo ? 1.5 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('modo_$id'),
        onTap: () {
          setState(() => modoMenu = id);
          _guardarPreferencia('modoMenu', id);
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icono, color: activo ? const Color(0xFF90CAF9) : Colors.white70, size: 26),
            const SizedBox(height: 10),
            Text(titulo, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(linea, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
          ]),
        ),
      ),
    );
  }

  /// Ajustes que no cambian de un turno a otro: audio, micrófono, Operaciones,
  /// ayuda y frases aprendidas.
  void _abrirAjustes() {
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setDialogo) {
        void cambiar(VoidCallback f) {
          setState(f);
          setDialogo(() {});
        }

        final nombresVoz = voz.voces;
        final conHaiku = ops.conHaiku;
        const subtitulo = TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.5);
        return AlertDialog(
          key: const Key('panelAjustes'),
          title: const Text('Ajustes'),
          content: SizedBox(
            width: min(440, MediaQuery.sizeOf(ctx).width - 128), // en celular se achica
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('AUDIO', style: subtitulo),
                Row(children: [
                  const Expanded(child: Text('Voz de pilotos', style: TextStyle(color: Colors.white))),
                  Switch(value: voz.vocesActivas, onChanged: (v) => cambiar(() => voz.vocesActivas = v)),
                ]),
                Row(children: [
                  Expanded(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      underline: const SizedBox.shrink(),
                      dropdownColor: const Color(0xFF1B2A30),
                      style: const TextStyle(color: Colors.white70, fontSize: 14),
                      value: voz.vozElegida?['name'],
                      hint: Text(nombresVoz.isEmpty ? 'Buscando voces…' : 'Automática', style: const TextStyle(color: Colors.white70, fontSize: 14)),
                      items: [
                        const DropdownMenuItem<String>(value: null, child: Text('Automática')),
                        for (final v in nombresVoz)
                          DropdownMenuItem<String>(value: v['name'], child: Text('${v['name']} (${v['locale']})', overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (n) => cambiar(() {
                        voz.vozElegida = n == null ? null : nombresVoz.firstWhere((v) => v['name'] == n);
                      }),
                    ),
                  ),
                  IconButton(onPressed: voz.probarVoz, icon: const Icon(Icons.volume_up_outlined), tooltip: 'Probar voz'),
                ]),
                Row(children: [
                  const Expanded(child: Text('Micrófono', style: TextStyle(color: Colors.white))),
                  OutlinedButton.icon(
                    key: const Key('configMic'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _abrirMic();
                    },
                    icon: const Icon(Icons.mic, size: 18),
                    label: const Text('Probar'),
                  ),
                ]),
                const Divider(color: Colors.white10, height: 28),
                const Text('OPERACIONES', style: subtitulo),
                const SizedBox(height: 6),
                Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (conHaiku ? const Color(0xFF2E7D32) : const Color(0xFF8D6E63)).withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(conHaiku ? 'Haiku conectado' : 'Respaldo', style: TextStyle(color: conHaiku ? const Color(0xFFA5D6A7) : const Color(0xFFD7CCC8), fontSize: 12)),
                  ),
                  TextButton.icon(
                    key: const Key('configOps'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _configurarOps();
                    },
                    icon: const Icon(Icons.settings_outlined, size: 18),
                    label: const Text('Servidor'),
                  ),
                ]),
                const Divider(color: Colors.white10, height: 28),
                Wrap(spacing: 4, children: [
                  TextButton.icon(
                    key: const Key('comoSeJuega'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _ayuda();
                    },
                    icon: const Icon(Icons.help_outline, size: 18),
                    label: const Text('Cómo se juega'),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _frasesAprendidas();
                    },
                    icon: const Icon(Icons.school_outlined, size: 18),
                    label: Text('Frases aprendidas (${aprendizaje.total})'),
                  ),
                ]),
              ]),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
        );
      }),
    );
  }

  void _ayuda() {
    const estilo = TextStyle(color: Colors.white70, fontSize: 14, height: 1.45);
    Widget seccion(String t, String cuerpo) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(cuerpo, style: estilo),
          ]),
        );
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cómo se juega'),
        content: SizedBox(
          width: 620,
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              seccion('Hablar',
                  'Mantenga la barra espaciadora (o el botón TWR) para hablar como torre y suéltela al terminar. El micrófono escucha en el idioma del avión que nombra. Shift + barra (o el botón EN) fuerzan inglés, y Ctrl + barra (o el botón ES), español. También puede escribir la orden.'),
              seccion('Pista 18', 'Salidas por la calle A. Las llegadas pasan de D, giran 180 frente a F y abandonan por D o C.'),
              seccion('Pista 36',
                  'Salidas: punto de espera D, ruede a posición y mantenga vía delta (rodaje vía pista). La barra de parada roja de D arranca encendida: apáguela con BARRA D antes de que entren. Llegadas: tras cruzar delta, abandone vía C a la posición o fuera de rampa.'),
              seccion('Idioma',
                  'Mixto: cada aerolínea en su idioma. Inglés: JetBlue, American, Dominican, Delta, United, Spirit, Frontier y las de carga. Español: Avianca, Copa, Air Europa, República, Sky High e Iberia. Hablarle a un avión en el otro idioma es falta (−50) y no cumple.'),
              seccion('Operaciones',
                  'La posición de cada llegada se le pide a Operaciones con el botón OPS («posición Dominican 754»). Con servidor contesta Claude Haiku, que también arregla las frases que el micrófono oye mal; sin servidor responde en modo de respaldo.'),
              seccion('Frases de ejemplo',
                  '«JetBlue 1164, runway 18, cleared to land»\n«Copa 242, efectúe giro de 180 en foxtrot, abandone pista vía delta a posición papa 15»\n«Dominican 537, push back and start up approved»\n«Copa 2424, luego del tránsito por detrás, retroceso y encendido aprobado, pista 18»\n«Avianca 119, ruede a punto de espera pista 18»\n«detrás del tránsito ruede a posición y mantenga»\n«autorizado a despegar», «contacte salida $frecuenciaSalida»\nPuede llamar al avión por su signo OACI («charlie mike papa 242») o solo por el número.'),
              seccion('Puntos', 'Cada instrucción buena suma 1 punto. Un choque termina el turno. En el mapa puede mover los distintivos alrededor de cada avión.'),
              seccion('Clase con instructor',
                  'El instructor maneja el ejercicio desde su computadora: pone aviones en final, decide quién pide salida, asigna los puestos y llena o vacía las posiciones. Se oyen siempre por el chat de voz; solo con ESPACIO el estudiante le habla a las aeronaves. Los invitados ven el mapa y hablan con todos. Usen audífonos.'),
              if (kIsWeb) seccion('Navegador', 'Use Chrome o Edge en la computadora. Edge trae voces naturales en español, incluso dominicanas.'),
            ]),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
      ),
    );
  }

  void _frasesAprendidas() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Frases aprendidas'),
        content: Text(
          '${aprendizaje.total} palabras aprendidas.\n${aprendizaje.noEntendidas.length} frases no entendidas guardadas.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: aprendizaje.total + aprendizaje.noEntendidas.length == 0
                ? null
                : () {
                    setState(() {
                      aprendizaje.borrar();
                      _guardarAprendizaje();
                    });
                    Navigator.pop(ctx);
                  },
            child: const Text('Borrar lo aprendido'),
          ),
          TextButton(
            onPressed: aprendizaje.noEntendidas.isEmpty
                ? null
                : () {
                    Clipboard.setData(ClipboardData(text: aprendizaje.noEntendidas.join('\n')));
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Frases copiadas. Péguelas en el chat para mejorar el simulador.')));
                  },
            child: const Text('Copiar no entendidas'),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
        ],
      ),
    );
  }

  /// Cartel del ejercicio sobre el mapa: análisis con cuenta atrás, o el
  /// tiempo que queda.
  Widget _avisoSituacion() {
    final sit = situacion!, ev = evalSit;
    final pistaTxt = 'Pista en uso ${motor?.enUso.nombre ?? ''}';
    if (enAnalisis) {
      return Container(
        key: const Key('analisisSituacion'),
        constraints: const BoxConstraints(maxWidth: 440),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xEE15242A), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white24)),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(sit.titulo, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(sit.descripcion, style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.35)),
          const SizedBox(height: 10),
          Wrap(spacing: 14, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(pistaTxt, style: const TextStyle(color: Color(0xFFFFCA28), fontWeight: FontWeight.w700)),
            Text('Analice: ${analisis.ceil()} s', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            FilledButton(key: const Key('empezarSituacion'), onPressed: () => setState(() => analisis = 0), child: const Text('Listo')),
          ]),
        ]),
      );
    }
    if (ev == null || ev.terminado) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: const Color(0xDD15242A), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white24)),
      child: Text('${sit.titulo} · $pistaTxt · ${ev.restante.ceil()} s',
          style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
    );
  }

  void _mostrarResultado(EvaluadorSituacion ev) {
    final r = ev.resultado!;
    Widget lista(String titulo, List<String> l) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: const TextStyle(color: Colors.white54, fontSize: 12)),
            if (l.isEmpty) const Text('—', style: TextStyle(color: Colors.white70)),
            for (var i = 0; i < l.length; i++) Text('${i + 1}. ${l[i]}', style: const TextStyle(color: Colors.white)),
          ]),
        );
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        key: const Key('resultadoSituacion'),
        title: Row(children: [
          Icon(r.aprobado ? Icons.check_circle : Icons.cancel, color: r.aprobado ? const Color(0xFF81C784) : const Color(0xFFE57373)),
          const SizedBox(width: 8),
          Text(r.aprobado ? 'Aprobado · ${r.puntaje} puntos' : 'No aprobado'),
        ]),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.motivo, style: const TextStyle(color: Colors.white70)),
            Text('Pista en uso ${ev.pista}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
            lista('Lo esperado', r.esperado),
            lista('Lo que dio', r.dicho),
            if (r.desglose.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(key: const Key('desglosePuntaje'), crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Puntaje', style: TextStyle(color: Colors.white54, fontSize: 12)),
                  for (final d in r.desglose) Text(d, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ]),
              ),
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _salir();
            },
            child: const Text('Menú'),
          ),
          FilledButton(
            key: const Key('repetirSituacion'),
            onPressed: () {
              Navigator.pop(ctx);
              _empezar(sit: ev.situacion);
            },
            child: const Text('Repetir'),
          ),
        ],
      ),
    );
  }

  void _cambiarNombre() {
    final campo = TextEditingController(text: _textoNombre.text);
    void guardar(BuildContext ctx) {
      final n = campo.text.trim();
      setState(() => _textoNombre.text = n.isEmpty ? nombreAlAzar() : n);
      _guardarPreferencia('nombre', _textoNombre.text);
      _publicarEstado();
      Navigator.pop(ctx);
    }

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Su nombre'),
        content: SizedBox(
          width: 360,
          child: TextField(
            key: const Key('nombreClase'),
            controller: campo,
            autofocus: true,
            maxLength: 24,
            style: const TextStyle(color: Colors.white, fontSize: 16),
            decoration: InputDecoration(
              hintText: 'Su nombre',
              hintStyle: const TextStyle(color: Colors.white38),
              suffixIcon: IconButton(
                tooltip: 'Otro al azar',
                icon: const Icon(Icons.casino_outlined),
                onPressed: () => campo.text = nombreAlAzar(),
              ),
            ),
            onSubmitted: (_) => guardar(ctx),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(key: const Key('guardarNombre'), onPressed: () => guardar(ctx), child: const Text('Guardar')),
        ],
      ),
    );
  }

  void _configurarOps() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Servidor de Operaciones'),
        content: SizedBox(
          width: 460,
          child: TextField(
            key: const Key('servidorOps'),
            controller: _textoServidor,
            autofocus: true,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: const InputDecoration(hintText: 'https://…workers.dev', hintStyle: TextStyle(color: Colors.white38)),
            onChanged: (v) {
              _guardarServidor(v);
              setState(() {});
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Listo'))],
      ),
    );
  }

  // ------------------------------------------------------- pantalla micrófono

  Widget _pantallaMic() {
    const gris = TextStyle(color: Colors.white60, fontSize: 13, height: 1.35);
    final o = ordenMic;
    final avionOk = o?.indicativo != null;
    final instr = o == null ? <String>[] : [for (final c in o.claves) _nombreClave[c] ?? c.name];
    Widget fila(bool ok, String t) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(ok ? Icons.check_circle : Icons.cancel, size: 18, color: ok ? const Color(0xFF81C784) : const Color(0xFFE57373)),
            const SizedBox(width: 6),
            Expanded(child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 14))),
          ]),
        );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(children: [
              IconButton(
                key: const Key('volverMic'),
                tooltip: 'Volver al menú',
                onPressed: _cerrarMic,
                icon: const Icon(Icons.arrow_back, color: Colors.white),
              ),
              const Expanded(child: Text('Micrófono', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800))),
            ]),
            const SizedBox(height: 10),
            const _Titulo('Cuál micrófono usar'),
            if (voz.puedeElegirMic) ...[
              Row(children: [
                Expanded(
                  child: DropdownButton<String>(
                    key: const Key('listaMic'),
                    isExpanded: true,
                    dropdownColor: const Color(0xFF1B2A30),
                    style: const TextStyle(color: Colors.white),
                    value: voz.microfonos.any((m) => m.id == voz.micId) ? voz.micId : null,
                    hint: const Text('Predeterminado del sistema', style: TextStyle(color: Colors.white)),
                    items: [
                      const DropdownMenuItem<String>(value: null, child: Text('Predeterminado del sistema')),
                      for (final m in voz.microfonos) DropdownMenuItem<String>(value: m.id, child: Text(m.nombre, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: _elegirMic,
                  ),
                ),
                IconButton(
                  tooltip: 'Buscar micrófonos otra vez',
                  onPressed: () => voz.buscarMicrofonos(),
                  icon: const Icon(Icons.refresh, color: Colors.white70),
                ),
              ]),
              Text(
                voz.microfonos.isEmpty
                    ? 'No se ven micrófonos. Permita el micrófono en el navegador y toque el botón de buscar.'
                    : voz.reconoceElegido
                        ? 'El micrófono elegido se usa en esta prueba y en la partida, y queda guardado.'
                        : 'Este navegador solo reconoce la voz con el micrófono predeterminado. Aquí puede ver el nivel de cada uno; '
                            'para cambiar el que se usa, elíjalo en el candado de la barra de direcciones o use Chrome o Edge actualizados.',
                style: gris,
              ),
            ] else
              const Text(
                'En el teléfono se usa el micrófono del sistema: el del aparato o el del auricular que tenga conectado.',
                style: gris,
              ),
            if (voz.midiendo) ...[
              const SizedBox(height: 14),
              const _Titulo('Nivel'),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: voz.nivel,
                  minHeight: 14,
                  backgroundColor: const Color(0xFF1B2A30),
                  color: voz.nivel > 0.85 ? const Color(0xFFE57373) : const Color(0xFF81C784),
                ),
              ),
              const Padding(padding: EdgeInsets.only(top: 4), child: Text('Hable: la barra debe moverse.', style: gris)),
            ],
            const SizedBox(height: 18),
            const _Titulo('Prueba de comandos'),
            FilledButton.icon(
              key: const Key('probarMic'),
              onPressed: () => voz.cambiarMic(!voz.micActivo),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                backgroundColor: voz.micActivo ? const Color(0xFFC62828) : null,
                foregroundColor: voz.micActivo ? Colors.white : null,
              ),
              icon: Icon(voz.micActivo ? Icons.stop : Icons.mic),
              label: Text(voz.micActivo ? 'Detener la prueba' : 'Empezar la prueba', style: const TextStyle(fontSize: 16)),
            ),
            if (aviso.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(aviso, style: const TextStyle(color: Color(0xFFFFB74D), fontSize: 13))),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFF14242B), borderRadius: BorderRadius.circular(8)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  voz.micActivo ? (voz.parcial.isEmpty ? 'Escuchando… diga una de las frases de abajo.' : voz.parcial) : 'Micrófono apagado.',
                  style: TextStyle(color: voz.parcial.isEmpty ? Colors.white54 : Colors.white, fontSize: 15, fontStyle: FontStyle.italic),
                ),
                if (o != null) ...[
                  const Divider(color: Colors.white24, height: 18),
                  Text('Se oyó: «$oidoMic»', style: const TextStyle(color: Colors.white70, fontSize: 14)),
                  if (interpretando) const Text('Haiku está interpretando…', style: TextStyle(color: Color(0xFF4FC3F7), fontSize: 14)),
                  if (interpretadoMic.isNotEmpty)
                    Text('Haiku interpretó: «$interpretadoMic»', key: const Key('interpretadoMic'), style: const TextStyle(color: Color(0xFF4FC3F7), fontSize: 14, fontWeight: FontWeight.w600)),
                  if (!ops.conHaiku && (!avionOk || instr.isEmpty))
                    const Text('Con el servidor de Operaciones configurado, Haiku intenta arreglar las frases mal oídas.', style: TextStyle(color: Colors.white38, fontSize: 12)),
                  fila(avionOk, avionOk ? 'Avión: ${indicativoEscrito(o.indicativo!)}' : 'No se reconoció el avión'),
                  fila(instr.isNotEmpty, instr.isNotEmpty ? 'Instrucción: ${instr.join(', ')}' : 'No se reconoció la instrucción'),
                  if (o.pista != null) fila(true, 'Pista ${o.pista}'),
                  if (o.calles.isNotEmpty) fila(true, 'Calles: ${o.calles.map(calleHablada).join(', ')}'),
                ],
              ]),
            ),
            const SizedBox(height: 14),
            Text('Frases para probar (${logradasMic.length} de ${_frasesPrueba.length} reconocidas)', style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
            for (var i = 0; i < _frasesPrueba.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(logradasMic.contains(i) ? Icons.check_circle : Icons.radio_button_unchecked, size: 18, color: logradasMic.contains(i) ? const Color(0xFF81C784) : Colors.white38),
                  const SizedBox(width: 8),
                  Expanded(child: Text('«${_frasesPrueba[i].texto}»', style: const TextStyle(color: Colors.white70, fontSize: 14))),
                ]),
              ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('fraseMic'),
              controller: _textoMic,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'O escriba una frase para ver cómo se entiende',
                hintStyle: TextStyle(color: Colors.white38),
                isDense: true,
              ),
              onSubmitted: (t) {
                _resultadoPrueba(t);
                _textoMic.clear();
              },
            ),
            const SizedBox(height: 10),
            const Text(
              'Si casi nunca reconoce el avión, hable un poco más despacio y cerca del micrófono. '
              'El reconocimiento de voz necesita internet y funciona mejor en Chrome o Edge.',
              style: gris,
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ juego

  Widget _juego() {
    final m = motor!;
    _sincronizarTiras(m);
    return LayoutBuilder(builder: (context, c) {
      final ancho = c.maxWidth >= 1000;
      final mapa = Stack(children: [
        Positioned.fill(child: _mapa(m)),
        Positioned(left: 6, top: 6, width: min(250, c.maxWidth * 0.62), child: _lista(m)),
        if (ancho) Positioned.fill(child: _chatFlotante()),
        if (situacion != null) Positioned(top: 8, left: 0, right: 0, child: Center(child: _avisoSituacion())),
        // En pantalla ancha las ventanas de plan de vuelo van sobre el mapa.
        if (ancho && verFpl) ...[
          Positioned(right: 4, top: 4, bottom: 4, width: 262, child: _nonActiveFpl(m)),
          Positioned(left: 4, right: 270, bottom: 4, height: 200, child: _departureFpl(m)),
        ],
      ]);
      if (ancho) {
        return Column(children: [
          _hud(m),
          _banner(m),
          Expanded(
            child: Row(children: [
              Expanded(child: Column(children: [Expanded(child: mapa), _entrada()])),
              // Sin el registro al lado, el tablero de tiras toma todo ese ancho.
              SizedBox(width: (c.maxWidth * 0.38).clamp(440.0, 640.0), child: _tiras(m, enColumna: true)),
            ]),
          ),
        ]);
      }
      return Column(children: [
        _hud(m),
        _banner(m),
        Expanded(child: mapa),
        Container(
          color: const Color(0xFF14242B),
          child: Row(children: [
            _pestana('Registro', !verTiras && !verFpl, () => setState(() => verTiras = verFpl = false)),
            _pestana('Tiras (${m.tiras.length})', verTiras && !verFpl, () => setState(() {
                  verTiras = true;
                  verFpl = false;
                }), key: const Key('verTiras')),
            _pestana('FPL', verFpl, () => setState(() => verFpl = true), key: const Key('verFplPestana')),
          ]),
        ),
        SizedBox(
          height: verFpl ? 300 : (verTiras ? (m.tirasVfr.isEmpty ? 260 : 330) : 118),
          child: verFpl
              ? Column(children: [Expanded(child: _nonActiveFpl(m)), Expanded(child: _departureFpl(m))])
              : (verTiras ? _tiras(m, enColumna: false) : _registro()),
        ),
        _entrada(),
      ]);
    });
  }

  Widget _pestana(String t, bool activa, VoidCallback f, {Key? key}) => Expanded(
        child: InkWell(
          key: key,
          onTap: f,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: activa ? Colors.lightBlueAccent : Colors.transparent, width: 2))),
            alignment: Alignment.center,
            child: Text(t, style: TextStyle(color: activa ? Colors.white : Colors.white54, fontSize: 12.5, fontWeight: FontWeight.w700)),
          ),
        ),
      );

  // ------------------------------------------------------------------ tiras

  /// Las tiras nuevas entran en la primera casilla vacía desde la 4 (la 1
  /// está abajo), para que se vean sin mover el tablero; las que se van, salen.
  static const int casillaInicial = 3; // índice de la casilla 4
  void _sincronizarTiras(MotorTorre m) {
    final vivas = {for (final t in m.tiras) t.id: t};
    void poner(List<String?> casillas, String id) {
      if (casillas.contains(id)) return;
      var i = casillas.indexOf(null, casillaInicial);
      if (i < 0) i = casillas.indexOf(null);
      i < 0 ? casillas.add(id) : casillas[i] = id;
    }

    // La que despegó o aterrizó sale y las de encima bajan una casilla.
    for (final casillas in [ordenLlegadas, ordenSalidas]) {
      _animarBajada(quitarYBajarTiras(casillas, vivas.containsKey));
    }
    for (final t in m.tiras) {
      if (t.esLlegada) poner(ordenLlegadas, t.id);
      if (!t.esLlegada && t.impresa && !ordenSalidas.contains(t.id)) {
        final i = casillaParaSalida(ordenSalidas);
        i < ordenSalidas.length ? ordenSalidas[i] = t.id : ordenSalidas.add(t.id);
      }
    }
    for (final casillas in [ordenLlegadas, ordenSalidas]) {
      // Siempre queda al menos una casilla vacía al final para poder mover.
      while (casillas.length > casillasMin && casillas.last == null && casillas[casillas.length - 2] == null) {
        casillas.removeLast();
      }
      if (casillas.last != null) casillas.add(null);
    }
  }

  void _animarBajada(Map<String, int> movidas) {
    if (movidas.isEmpty) return;
    _vecesBajadas++;
    movidas.forEach((id, de) => _tirasBajando[id] = (de, _vecesBajadas));
  }

  void _bajarTiras(List<String?> casillas) => setState(() => _animarBajada(bajarTodasLasTiras(casillas)));

  void _moverTira(List<String?> casillas, String id, int a) {
    setState(() {
      final de = casillas.indexOf(id);
      if (de < 0 || de == a) return;
      casillas[de] = casillas[a]; // si estaba ocupada, se intercambian
      casillas[a] = id;
    });
  }

  void _elegir(String id) {
    setState(() {
      final sel = seleccionado == id;
      seleccionado = sel ? null : id;
      if (_texto.text.trim().isEmpty && !sel && motor?.avion(id) != null) {
        _texto.text = '${indicativoEscrito(id)} ';
        _texto.selection = TextSelection.collapsed(offset: _texto.text.length);
      }
    });
  }

  /// Título de una tarjeta de ejercicio: una sola línea (se achica si no cabe),
  /// así todas las tarjetas quedan del mismo tamaño.
  Widget _tituloEjercicio(String t) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(t, maxLines: 1, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15)),
      );

  /// Descripción de una tarjeta de ejercicio: siempre el alto de cuatro líneas.
  Widget _textoEjercicio(String t) => SizedBox(
        height: 12.5 * 1.3 * 4 + 2,
        child: Text(t, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 12.5, height: 1.3)),
      );

  Widget _tira(MotorTorre m, Tira t, {bool pendiente = false, bool grande = false}) {
    if (grande) return _tiraReal(m, t, pendiente: pendiente);
    final a = m.avion(t.id);
    // En pantalla ancha las tiras van más grandes: tienen todo el panel derecho.
    final g = grande ? 1.15 : 1.0;
    final sel = t.id == seleccionado;
    final papel = pendiente ? const Color(0xFF546E7A) : (t.esLlegada ? const Color(0xFFB3E5FC) : const Color(0xFFFFF59D));
    final tinta = pendiente ? Colors.white : const Color(0xFF102027);
    final tenue = pendiente ? Colors.white70 : const Color(0xFF455A64);
    Widget celda(String arriba, String abajo, {int flex = 2, bool fuerte = false}) => Expanded(
          flex: flex,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(arriba, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: tinta, fontSize: (fuerte ? 13.5 : 12) * g, fontWeight: fuerte ? FontWeight.w900 : FontWeight.w700, fontFamily: 'monospace')),
            Text(abajo, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: tenue, fontSize: 10.5 * g, fontFamily: 'monospace')),
          ]),
        );
    final sacada = tirasSacadas.contains(t.id);
    Widget hueco(String pista, Map<String, String> donde, String clave) => Expanded(
          flex: 3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              height: 17 * g,
              child: TextFormField(
                key: ValueKey('${clave}_${t.id}'),
                initialValue: donde[t.id] ?? '',
                onChanged: (v) => donde[t.id] = v,
                maxLength: 4,
                keyboardType: TextInputType.number,
                style: TextStyle(color: tinta, fontSize: 12 * g, fontWeight: FontWeight.w700, fontFamily: 'monospace'),
                decoration: InputDecoration(
                  isCollapsed: true,
                  counterText: '',
                  hintText: '____',
                  hintStyle: TextStyle(color: const Color(0xFF90A4AE), fontSize: 12 * g),
                  border: InputBorder.none,
                  filled: true,
                  fillColor: Color(0x22FFFFFF),
                ),
              ),
            ),
            Text(pista, maxLines: 1, style: TextStyle(color: tenue, fontSize: 10.5 * g, fontFamily: 'monospace')),
          ]),
        );
    return GestureDetector(
      key: ValueKey('tira_${t.id}'),
      onTap: () => _elegir(t.id),
      onDoubleTap: pendiente ? () => _abrirPlanning(t.id) : null, // doble clic: Planning Window
      // Clic derecho: saca un poco la tirilla del tablero (algo pendiente).
      onSecondaryTap: pendiente ? null : () => setState(() => sacada ? tirasSacadas.remove(t.id) : tirasSacadas.add(t.id)),
      child: Container(
        transform: sacada ? Matrix4.translationValues(-14, 0, 0) : null,
        margin: const EdgeInsets.fromLTRB(2, 2, 2, 2),
        padding: grande ? const EdgeInsets.fromLTRB(8, 4, 5, 4) : const EdgeInsets.fromLTRB(6, 3, 4, 3),
        decoration: BoxDecoration(
          color: papel,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: sacada ? const Color(0xFFFF7043) : (sel ? Colors.white : Colors.black26), width: sacada || sel ? 2 : 1),
        ),
        child: Row(children: [
          celda(indicativoSeparado(t.id), '${t.tipo}/${t.categoria}', flex: 5, fuerte: true),
          celda(t.origen, t.destino, flex: 3),
          celda(t.puestoVisible ? posicionEscrita(t.puesto) : '—', 'gate', flex: 3),
          celda(t.hora.isEmpty ? '----' : t.hora, pendiente ? 'sin imprimir' : (a == null ? 'en plan' : (t.esLlegada ? 'ETA' : 'hora')), flex: pendiente ? 4 : 3),
          if (!pendiente && !t.esLlegada) ...[
            hueco('rodaje', horaRodaje, 'rodaje'),
            hueco('salida', horaDespegue, 'despegue'),
            if (grande) _seccionMarcas(llegada: false, g: g, tinta: tinta, tenue: tenue, id: t.id, valores: marcasTira[t.id] ?? const {}, tocar: (mk, o) => _tocarMarca(t.id, mk, o)),
          ],
          if (!pendiente && t.esLlegada && grande)
            _seccionMarcas(
              llegada: true,
              g: g,
              tinta: tinta,
              tenue: tenue,
              id: t.id,
              valores: marcasTira[t.id] ?? const {},
              tocar: (mk, o) => _tocarMarca(t.id, mk, o),
              marcada: tirasMarcadas.contains(t.id),
              alCheck: () => setState(() => tirasMarcadas.contains(t.id) ? tirasMarcadas.remove(t.id) : tirasMarcadas.add(t.id)),
            ),
          if (!pendiente && t.esLlegada && !grande)
            InkWell(
              key: ValueKey('check_${t.id}'),
              onTap: () => setState(() => tirasMarcadas.contains(t.id) ? tirasMarcadas.remove(t.id) : tirasMarcadas.add(t.id)),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Icon(
                  tirasMarcadas.contains(t.id) ? Icons.check_box : Icons.check_box_outline_blank,
                  size: 20 * g,
                  color: tirasMarcadas.contains(t.id) ? const Color(0xFF2E7D32) : const Color(0xFF607D8B),
                ),
              ),
            ),
          if (pendiente)
            IconButton(
              key: ValueKey('imprimir_${t.id}'),
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              tooltip: 'Planning Window (ETD para imprimir)',
              onPressed: () => _abrirPlanning(t.id),
              icon: Icon(Icons.print, size: 17 * g, color: Colors.white),
            ),
        ]),
      ),
    );
  }

  /// Tira de un avión del mapa. Un estacionado que aún no pidió nada tiene la
  /// tira de su salida con otro indicativo: se busca por su posición.
  String? _tiraDelAvion(MotorTorre m, String id) {
    if (m.tira(id) != null) return id;
    final a = m.avion(id);
    if (a == null || !a.residente || a.puesto.isEmpty) return null;
    for (final t in m.tiras) {
      if (!t.esLlegada && t.puesto == a.puesto) return t.id;
    }
    return null;
  }

  /// Indicativo de la tirilla con la compañía un poco separada del número
  /// (FDX 1387): el espacio va más angosto que una letra.
  Widget _indicativo(String id, TextStyle estilo) {
    final p = RegExp(r'^([A-Z]{3})(\d.*)$').firstMatch(id);
    if (p == null) return Text(id, maxLines: 1, softWrap: false, style: estilo);
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: p.group(1)),
        TextSpan(text: ' ', style: estilo.copyWith(fontSize: (estilo.fontSize ?? 14) * 0.45)),
        TextSpan(text: p.group(2)),
      ]),
      maxLines: 1,
      softWrap: false,
      style: estilo,
    );
  }

  /// Tirilla con el formato de las reales de la torre de MDSD (fotos de
  /// wellington, 2026-12-17). De izquierda a derecha:
  /// ARR/DEP e indicativo (S = regular, W = RVSM) | hora (ETA/ETD), tipo y
  /// estela, velocidad | fijo de entrada o salida, hora sobre el fijo y las
  /// horas a mano | nivel (y autorizado en el recuadro negro) | origen, destino,
  /// ruta (con la SID si es la 36) y la posición | marcas | matrícula,
  /// transpondedor y fecha.
  Widget _tiraReal(MotorTorre? m, Tira t, {bool pendiente = false, String? claveMarcas, String? pista}) {
    const g = 1.0;
    final clave = claveMarcas ?? t.id;
    final esMuestra = claveMarcas != null;
    final d = datosTirilla(t, pista: pista ?? m?.enUso.nombre ?? '18');
    final sel = t.id == seleccionado && !esMuestra;
    final papel = pendiente ? const Color(0xFF546E7A) : (t.esLlegada ? const Color(0xFFE1F5FE) : const Color(0xFFFFFDE7));
    final tinta = pendiente ? Colors.white : const Color(0xFF111111);
    final tenue = pendiente ? Colors.white70 : const Color(0xFF37474F);
    final rayita = BorderSide(color: tinta.withValues(alpha: 0.55), width: 1);
    final sacada = tirasSacadas.contains(t.id);
    TextStyle st(double tam, {bool fuerte = false, Color? color}) =>
        TextStyle(color: color ?? tinta, fontSize: tam, fontWeight: fuerte ? FontWeight.w900 : FontWeight.w700, fontFamily: 'monospace', height: 1.15);
    Widget txt(String v, double tam, {bool fuerte = false, Color? color, int lineas = 1}) =>
        Text(v, maxLines: lineas, overflow: TextOverflow.clip, softWrap: lineas > 1, style: st(tam, fuerte: fuerte, color: color));
    Widget col(int flex, Widget hijo, {bool linea = true}) => Expanded(
          flex: flex,
          child: Container(
            height: double.infinity,
            padding: const EdgeInsets.fromLTRB(3, 2, 2, 2),
            decoration: BoxDecoration(border: linea ? Border(left: rayita) : null),
            // Lo que no cabe se corta (pantallas angostas) en vez de desbordar.
            child: ClipRect(child: OverflowBox(alignment: Alignment.topLeft, minHeight: 0, maxHeight: double.infinity, child: hijo)),
          ),
        );
    // Hora escrita a mano (cuatro cifras).
    Widget aMano(String nombre, Map<String, String> donde) => SizedBox(
          width: 36,
          height: 16,
          child: Tooltip(
            message: nombre,
            child: TextFormField(
              key: ValueKey('${nombre}_${t.id}'),
              initialValue: donde[t.id] ?? '',
              onChanged: (v) => donde[t.id] = v,
              maxLength: 4,
              enabled: !pendiente && !esMuestra,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Color(0xFF0D47A1), fontSize: 12.5, fontWeight: FontWeight.w700, fontStyle: FontStyle.italic),
              decoration: InputDecoration(
                isCollapsed: true,
                counterText: '',
                hintText: '____',
                hintStyle: TextStyle(color: tenue.withValues(alpha: 0.5), fontSize: 11),
                border: InputBorder.none,
              ),
            ),
          ),
        );
    final etiqueta = Container(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      color: pendiente ? Colors.white24 : const Color(0xFF263238),
      child: Text(t.esLlegada ? 'ARR' : 'DEP', style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w900, height: 1.2)),
    );
    final margen = SizedBox(
      width: 11,
      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
        txt(d.reglas, 9),
        if (!t.esLlegada)
          Container(
            margin: const EdgeInsets.only(top: 1),
            padding: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(border: Border.all(color: tinta, width: 0.8)),
            child: txt(d.equipo, 7.5),
          ),
      ]),
    );
    final hora = t.hora.isEmpty ? '----' : t.hora;
    final nivel = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      txt(d.nivel, 11.5),
      if (t.esLlegada)
        Container(
          margin: const EdgeInsets.only(top: 2),
          padding: const EdgeInsets.symmetric(horizontal: 2),
          color: pendiente ? Colors.white : const Color(0xFF111111),
          child: Text(d.nivelAutorizado, style: st(10.5, fuerte: true, color: pendiente ? Colors.black : Colors.white)),
        ),
    ]);
    final posicion = t.puestoVisible && t.puesto.isNotEmpty ? posicionEscrita(t.puesto) : '';
    final centro = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        txt(t.origen, 10.5),
        const Spacer(),
        txt(t.destino, 10.5),
      ]),
      if (!t.esLlegada) txt(d.ruta, 9.5, lineas: 2),
      if (t.esLlegada)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Align(
            alignment: Alignment.center,
            child: Text(posicion.isEmpty ? (t.puesto.isEmpty ? '' : '?') : posicion,
                style: TextStyle(color: pendiente ? Colors.white : const Color(0xFF0D47A1), fontSize: 17, fontWeight: FontWeight.w700, fontStyle: FontStyle.italic)),
          ),
        ),
    ]);
    final marcas = pendiente
        ? null
        : _seccionMarcas(
            llegada: t.esLlegada,
            g: g,
            tinta: tinta,
            tenue: tenue,
            id: esMuestra ? null : t.id,
            ancho: 74,
            alto: 52,
            valores: marcasTira[clave] ?? const {},
            tocar: (mk, o) => _tocarMarca(clave, mk, o),
            marcada: tirasMarcadas.contains(clave),
            alCheck: () => setState(() => tirasMarcadas.contains(clave) ? tirasMarcadas.remove(clave) : tirasMarcadas.add(clave)),
          );
    final cuerpo = Container(
      transform: sacada ? Matrix4.translationValues(-14, 0, 0) : null,
      margin: const EdgeInsets.fromLTRB(2, 2, 2, 2),
      height: 58,
      padding: const EdgeInsets.fromLTRB(2, 2, 3, 2),
      decoration: BoxDecoration(
        color: papel,
        borderRadius: BorderRadius.circular(2),
        border: Border.all(color: sacada ? const Color(0xFFFF7043) : (sel ? Colors.white : Colors.black26), width: sacada || sel ? 2 : 1),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        margen,
        col(
          15,
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              etiqueta,
              // Salidas: la posición, pequeña, encima del indicativo y un poco a la derecha.
              if (!t.esLlegada && posicion.isNotEmpty)
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Text(posicion,
                        key: ValueKey('posTira_${t.id}'),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.clip,
                        style: TextStyle(color: pendiente ? Colors.white : const Color(0xFF0D47A1), fontSize: 9.5, fontWeight: FontWeight.w700, fontStyle: FontStyle.italic, height: 1.2)),
                  ),
                ),
            ]),
            const SizedBox(height: 6),
            _indicativo(t.id, st(15, fuerte: true)),
          ]),
          linea: false,
        ),
        col(
          11,
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            txt(hora, 10.5, fuerte: true),
            txt('${t.tipo} ${t.categoria}', 10.5),
            txt(d.velocidad, 10.5),
          ]),
        ),
        col(
          16,
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            txt(d.fijo, 11, fuerte: true),
            txt(pendiente || t.hora.isEmpty ? '' : d.horaFijo, 10.5),
            const SizedBox(height: 4),
            if (!pendiente)
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  aMano(t.esLlegada ? 'aterrizaje' : 'rodaje', t.esLlegada ? horaToque : horaRodaje),
                  txt('/', 11),
                  aMano(t.esLlegada ? 'calzos' : 'despegue', t.esLlegada ? horaCalzos : horaDespegue),
                ]),
              ),
          ]),
        ),
        col(6, nivel),
        col(28, centro),
        ?marcas,
        col(
          12,
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            txt(d.matricula, 10),
            txt(d.transpondedor, 10.5, fuerte: true),
            txt(d.fecha, 10),
          ]),
        ),
        if (pendiente)
          IconButton(
            key: ValueKey('imprimir_${t.id}'),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            tooltip: 'Planning Window (ETD para imprimir)',
            onPressed: () => _abrirPlanning(t.id),
            icon: const Icon(Icons.print, size: 18, color: Colors.white),
          ),
      ]),
    );
    if (esMuestra) return cuerpo;
    return GestureDetector(
      key: ValueKey('tira_${t.id}'),
      onTap: () => _elegir(t.id),
      onDoubleTap: pendiente ? () => _abrirPlanning(t.id) : null, // doble clic: Planning Window
      onSecondaryTap: pendiente ? null : () => setState(() => sacada ? tirasSacadas.remove(t.id) : tirasSacadas.add(t.id)),
      child: cuerpo,
    );
  }

  /// Tocar una opción de una marca: queda solo esa; tocarla otra vez la quita.
  void _tocarMarca(String id, String marca, String op) => setState(() {
        final v = marcasTira.putIfAbsent(id, () => {});
        v[marca] == op ? v.remove(marca) : v[marca] = op;
      });

  /// Sección derecha de la tira grande. En las de aire, el check con «LAND» al
  /// centro y las marcas encendidas en las esquinas; en las de tierra, las
  /// marcas donde se eligió.
  Widget _seccionMarcas({
    required bool llegada,
    required double g,
    required Color tinta,
    required Color tenue,
    String? id,
    Map<String, String> valores = const {},
    void Function(String marca, String op)? tocar,
    bool marcada = false,
    VoidCallback? alCheck,
    double? ancho,
    double? alto,
  }) {
    Widget marca(MarcaTira mk) {
      final elegida = valores[mk.id];
      return Row(mainAxisSize: MainAxisSize.min, children: [
        for (final o in elegida == null ? mk.opciones : [elegida])
          InkWell(
            key: ValueKey('marca_${mk.id}_${o}_${id ?? (llegada ? 'muestraLlegada' : 'muestraSalida')}'),
            onTap: tocar == null ? null : () => tocar(mk.id, o),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 1.5 * g),
              child: Text(o,
                  style: TextStyle(
                    color: elegida == null ? tenue.withValues(alpha: 0.8) : tinta,
                    fontSize: (elegida == null ? 9.5 : 10.5) * g,
                    fontWeight: elegida == null ? FontWeight.w500 : FontWeight.w900,
                    fontFamily: 'monospace',
                    height: 1.15,
                  )),
            ),
          ),
      ]);
    }

    return Container(
      width: ancho ?? 100 * g,
      height: alto ?? 36 * g,
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.only(left: 3),
      decoration: BoxDecoration(border: Border(left: BorderSide(color: tenue.withValues(alpha: 0.3)))),
      child: Stack(children: [
        if (llegada)
          Center(
            child: InkWell(
              key: id == null ? null : ValueKey('check_$id'),
              onTap: alCheck,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(marcada ? Icons.check_box : Icons.check_box_outline_blank, size: 18 * g, color: marcada ? const Color(0xFF2E7D32) : const Color(0xFF607D8B)),
                Text('LAND', style: TextStyle(color: tenue, fontSize: 7.5 * g, fontWeight: FontWeight.w800, letterSpacing: 0.5, height: 1)),
              ]),
            ),
          ),
        for (final mk in configTiras.de(llegada))
          if (mk.activa) Align(alignment: _alineacion(mk.lugar), child: marca(mk)),
      ]),
    );
  }

  static Alignment _alineacion(Lugar l) => switch (l) {
        Lugar.arribaIzq => Alignment.topLeft,
        Lugar.arribaDer => Alignment.topRight,
        Lugar.medioIzq => Alignment.centerLeft,
        Lugar.medioDer => Alignment.centerRight,
        Lugar.abajoIzq => Alignment.bottomLeft,
        Lugar.abajoDer => Alignment.bottomRight,
      };

  /// Cambio en el menú de tiras: se ve al instante y queda pendiente de guardar.
  void _cambiarTiras(VoidCallback f) => setState(() {
        f();
        _tirasSinGuardar = true;
      });

  /// Ajustes de las marcas de un tipo de tira: muestra, un interruptor por
  /// marca, dónde va cada una y el botón para agregar marcas propias.
  Widget _ajustesMarcas({required bool deAire}) {
    final marcas = configTiras.de(deAire);
    Widget fila(MarcaTira m) {
      final nombre = switch (m.id) {
        ConfigTiras.idioma => const Text('Idioma del avión (EN / ES)', style: TextStyle(color: Colors.white, fontSize: 14)),
        ConfigTiras.condiciones => const Text('Condiciones + approach (${ConfigTiras.textoCondiciones})', style: TextStyle(color: Colors.white, fontSize: 14)),
        _ => TextFormField(
            key: ValueKey('texto_${deAire ? 'aire' : 'tierra'}_${m.id}'),
            initialValue: m.texto,
            maxLength: ConfigTiras.maxTexto,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [TextInputFormatter.withFunction((_, n) => n.copyWith(text: n.text.toUpperCase()))],
            style: const TextStyle(color: Colors.white, fontFamily: 'monospace', fontSize: 14),
            decoration: const InputDecoration(isDense: true, counterText: '', hintText: 'Texto (5)', hintStyle: TextStyle(color: Colors.white38, fontSize: 13)),
            onChanged: (v) => _cambiarTiras(() => m.texto = ConfigTiras.limpiar(v)),
          ),
      };
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Switch(
            key: ValueKey('activar_${deAire ? 'aire' : 'tierra'}_${m.id}'),
            value: m.activa,
            onChanged: (v) {
              var ok = true;
              _cambiarTiras(() => ok = configTiras.activar(deAire, m, v));
              if (!ok) _avisarMenu('No queda lugar libre en la tira: apague otra marca primero.');
            },
          ),
          const SizedBox(width: 8),
          Expanded(child: m.propia ? Align(alignment: Alignment.centerLeft, child: SizedBox(width: 120, child: nombre)) : nombre),
          _selectorLugar(deAire, m),
          SizedBox(
            width: 36,
            child: m.propia
                ? IconButton(
                    key: ValueKey('quitar_${deAire ? 'aire' : 'tierra'}_${m.id}'),
                    tooltip: 'Quitar esta marca',
                    onPressed: () => _cambiarTiras(() => configTiras.quitar(deAire, m)),
                    icon: const Icon(Icons.delete_outline, size: 19, color: Colors.white54),
                  )
                : null,
          ),
        ]),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(deAire ? 'Tiras de aire (llegadas)' : 'Tiras de tierra (salidas)', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
      _muestraTira(llegada: deAire),
      for (final m in marcas) fila(m),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: Key('agregarMarca_${deAire ? 'aire' : 'tierra'}'),
          onPressed: () {
            var hay = true;
            _cambiarTiras(() => hay = configTiras.agregarPropia(deAire).activa);
            if (!hay) _avisarMenu('La marca nueva quedó apagada: no queda lugar libre en la tira.');
          },
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Agregar marca propia'),
        ),
      ),
    ]);
  }

  /// Cuadrito con los lugares de la sección derecha: azul = aquí va esta
  /// marca, gris = otra marca (tocarlo las cambia de lugar), vacío = libre.
  /// En las de aire el centro es del check con LAND y no se puede usar.
  Widget _selectorLugar(bool deAire, MarcaTira m) {
    Widget celda(Lugar l) {
      final otra = configTiras.enLugar(deAire, l);
      final mia = m.activa && m.lugar == l;
      return Tooltip(
        message: mia ? 'Aquí va' : (otra != null ? 'Ahí va ${otra.opciones.join(' ')}: se cambian de lugar' : 'Libre'),
        child: InkWell(
          key: ValueKey('lugar_${deAire ? 'aire' : 'tierra'}_${m.id}_${l.name}'),
          onTap: m.activa ? () => _cambiarTiras(() => configTiras.mover(deAire, m, l)) : null,
          child: Container(
            width: 22,
            height: 13,
            margin: const EdgeInsets.all(1.5),
            decoration: BoxDecoration(
              color: mia ? const Color(0xFF42A5F5) : (otra != null ? Colors.white24 : null),
              border: Border.all(color: mia ? const Color(0xFF90CAF9) : Colors.white30),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      );
    }

    final cuadro = deAire
        ? Row(mainAxisSize: MainAxisSize.min, children: [
            Column(mainAxisSize: MainAxisSize.min, children: [celda(Lugar.arribaIzq), celda(Lugar.abajoIzq)]),
            const SizedBox(width: 20, child: Icon(Icons.check_box_outline_blank, size: 13, color: Colors.white24)),
            Column(mainAxisSize: MainAxisSize.min, children: [celda(Lugar.arribaDer), celda(Lugar.abajoDer)]),
          ])
        : Row(mainAxisSize: MainAxisSize.min, children: [
            Column(mainAxisSize: MainAxisSize.min, children: [celda(Lugar.arribaIzq), celda(Lugar.medioIzq), celda(Lugar.abajoIzq)]),
            const SizedBox(width: 20),
            Column(mainAxisSize: MainAxisSize.min, children: [celda(Lugar.arribaDer), celda(Lugar.medioDer), celda(Lugar.abajoDer)]),
          ]);
    return Opacity(
      opacity: m.activa ? 1 : 0.35,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.04), borderRadius: BorderRadius.circular(4)),
        child: cuadro,
      ),
    );
  }

  /// Tira de muestra del menú de tiras, a tamaño de turno: se puede tocar
  /// para ver cómo se marca.
  Widget _muestraTira({required bool llegada}) {
    final clave = llegada ? 'muestraLlegada' : 'muestraSalida';
    final t = Tira(
      id: llegada ? 'JBU724' : 'FFT479',
      esLlegada: llegada,
      tipo: llegada ? 'A320' : 'A20N',
      pesada: false,
      origen: llegada ? 'KFLL' : 'MDSD',
      destino: llegada ? 'MDSD' : 'KMCO',
      puesto: llegada ? 'L3' : 'L4',
      impresa: true,
      hora: llegada ? '1056' : '1130',
    );
    return Padding(
      key: Key(clave),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: _tiraReal(motor, t, claveMarcas: clave, pista: motor?.enUso.nombre ?? '36'),
    );
  }

  /// Cabecera de las tiras rosas, con el botón para crear una vacía.
  Widget _cabeceraVfr(MotorTorre m) => Container(
        width: double.infinity,
        color: const Color(0xFF3A1F2B),
        padding: const EdgeInsets.fromLTRB(8, 2, 4, 2),
        child: Row(children: [
          Expanded(child: Text('TRÁNSITOS VFR (${m.tirasVfr.length})', style: const TextStyle(color: Color(0xFFF8BBD0), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1))),
          TextButton.icon(
            key: const ValueKey('nuevaTiraVfr'),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFF8BBD0), visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 6)),
            onPressed: () => setState(m.nuevaTiraVfr),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Tira rosa', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
          ),
        ]),
      );

  /// Tira rosa de un tránsito VFR: sale vacía y se llena a mano. El tipo va
  /// abajo a la derecha del indicativo. Al llegar a 10 NM del otro lado se
  /// anota la hora de transferencia.
  Widget _tiraVfr(MotorTorre m, TiraVfr t, {bool grande = false}) {
    final g = grande ? 1.2 : 1.0;
    const tinta = Color(0xFF3E0A23), tenue = Color(0xFF8E3B5F);
    Widget campo(String clave, String pista, String valor, void Function(String) cambiar, {double tam = 12, bool fuerte = false, TextAlign alinear = TextAlign.start, int max = 12, VoidCallback? sello}) => Row(children: [
          Expanded(
            child: TextFormField(
              key: ValueKey('vfr_${clave}_${t.n}'),
              initialValue: valor,
              onChanged: cambiar,
              maxLength: max,
              textAlign: alinear,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [TextInputFormatter.withFunction((_, n) => n.copyWith(text: n.text.toUpperCase()))],
              style: TextStyle(color: tinta, fontSize: tam * g, fontWeight: fuerte ? FontWeight.w900 : FontWeight.w700, fontFamily: 'monospace'),
              decoration: InputDecoration(
                isCollapsed: true,
                counterText: '',
                hintText: pista,
                hintStyle: TextStyle(color: tenue, fontSize: 10.5 * g),
                border: InputBorder.none,
                filled: true,
                fillColor: const Color(0x22FFFFFF),
              ),
            ),
          ),
          if (sello != null)
            InkWell(
              key: ValueKey('vfr_sello_${clave}_${t.n}'),
              onTap: sello,
              child: const Padding(padding: EdgeInsets.only(left: 2), child: Icon(Icons.schedule, size: 13, color: tenue)),
            ),
        ]);
    Widget columna(int flex, List<Widget> hijos) => Expanded(flex: flex, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: hijos)));
    void ahora(void Function(String) poner) => setState(() => poner(m.horaTexto));
    return Container(
      key: ValueKey('tiraVfr_${t.n}'),
      margin: const EdgeInsets.fromLTRB(4, 2, 4, 2),
      padding: const EdgeInsets.fromLTRB(4, 3, 2, 3),
      decoration: BoxDecoration(color: const Color(0xFFF8BBD0), borderRadius: BorderRadius.circular(3), border: Border.all(color: Colors.black26)),
      child: Row(children: [
        columna(5, [
          campo('indicativo', 'indicativo', t.indicativo, (v) => t.indicativo = v, tam: 13, fuerte: true),
          const SizedBox(height: 2),
          campo('tipo', 'tipo', t.tipo, (v) => t.tipo = v, alinear: TextAlign.end, max: 6),
        ]),
        columna(2, [campo('altitud', 'alt', t.altitud, (v) => t.altitud = v, max: 5)]),
        columna(4, [
          campo('procedencia', 'desde', t.procedencia, (v) => t.procedencia = v),
          const SizedBox(height: 2),
          campo('destino', 'hacia', t.destino, (v) => t.destino = v),
        ]),
        columna(3, [
          campo('contacto', 'contacto', t.horaContacto, (v) => t.horaContacto = v, max: 4, sello: () => ahora((h) => t.horaContacto = h)),
          const SizedBox(height: 2),
          campo('transferencia', 'transf.', t.horaTransferencia, (v) => t.horaTransferencia = v, max: 4, sello: () => ahora((h) => t.horaTransferencia = h)),
        ]),
        IconButton(
          key: ValueKey('quitarTiraVfr_${t.n}'),
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
          tooltip: 'Quitar tira',
          onPressed: () => setState(() => m.quitarTiraVfr(t)),
          icon: const Icon(Icons.close, size: 15, color: tenue),
        ),
      ]),
    );
  }

  Widget _tiras(MotorTorre m, {required bool enColumna}) {
    Widget cab(String t, {List<String?>? bajar, String? clave}) => Container(
          width: double.infinity,
          color: const Color(0xFF1B2F38),
          padding: EdgeInsets.fromLTRB(8, bajar == null ? 4 : 0, bajar == null ? 8 : 2, bajar == null ? 4 : 0),
          child: Row(children: [
            Expanded(child: Text(t, style: TextStyle(color: Colors.white70, fontSize: enColumna ? 12.5 : 11, fontWeight: FontWeight.w700, letterSpacing: 1))),
            if (bajar != null)
              IconButton(
                key: Key(clave!),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 22),
                tooltip: 'Bajar todas las tiras',
                onPressed: () => _bajarTiras(bajar),
                icon: Icon(Icons.vertical_align_bottom, size: enColumna ? 19 : 16, color: Colors.white70),
              ),
          ]),
        );
    final tactil = defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
    Widget casilla(List<String?> casillas, int i) {
      final id = casillas[i];
      final t = id == null ? null : m.tira(id);
      Widget? tira;
      if (t != null) {
        var w = _tira(m, t, grande: enColumna);
        final bajando = _tirasBajando[id];
        if (bajando != null && bajando.$1 > i) {
          // Viene de más arriba: arranca allá y baja suave hasta su casilla.
          final (de, vez) = bajando;
          final tira0 = w;
          w = TweenAnimationBuilder<double>(
            key: ValueKey('bajando_${id}_$vez'),
            tween: Tween(begin: (de - i).toDouble(), end: 0),
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
            onEnd: () => _tirasBajando.remove(id),
            builder: (_, d, hijo) => FractionalTranslation(translation: Offset(0, -d), child: hijo),
            child: tira0,
          );
        }
        Widget sombra(BuildContext c) => Material(color: Colors.transparent, child: SizedBox(width: enColumna ? 440 : 270, child: Opacity(opacity: 0.85, child: _tira(m, t, grande: enColumna))));
        tira = tactil
            ? LongPressDraggable<String>(data: id, delay: const Duration(milliseconds: 250), feedback: sombra(context), childWhenDragging: Opacity(opacity: 0.3, child: w), child: w)
            : Draggable<String>(data: id, feedback: sombra(context), childWhenDragging: Opacity(opacity: 0.3, child: w), child: w);
      }
      return DragTarget<String>(
        key: ValueKey('casilla_${identityHashCode(casillas)}_$i'),
        onWillAcceptWithDetails: (d) => casillas.contains(d.data),
        onAcceptWithDetails: (d) => _moverTira(casillas, d.data, i),
        builder: (context, entrando, _) => Container(
          constraints: BoxConstraints(minHeight: enColumna ? 50 : 42),
          decoration: BoxDecoration(
            color: entrando.isNotEmpty ? const Color(0x3329B6F6) : null,
            border: const Border(top: BorderSide(color: Colors.white10)),
          ),
          child: Row(children: [
            SizedBox(width: enColumna ? 22 : 16, child: Text('${i + 1}', textAlign: TextAlign.center, style: TextStyle(color: Colors.white24, fontSize: enColumna ? 12 : 10, fontFamily: 'monospace'))),
            Expanded(child: tira ?? SizedBox(height: enColumna ? 50 : 42)),
          ]),
        ),
      );
    }

    Widget panel(List<String?> casillas, ScrollController ctrl) => Scrollbar(
          controller: ctrl,
          thumbVisibility: true,
          child: ListView.builder(
            controller: ctrl,
            reverse: true, // la casilla 1 abajo y el tablero empieza abajo
            padding: EdgeInsets.zero,
            itemCount: casillas.length,
            itemBuilder: (_, i) => casilla(casillas, i),
          ),
        );
    final pendientes = m.tiras.where((t) => !t.esLlegada && !t.impresa).toList();
    final llegadas = Column(children: [
      cab('LLEGADAS (${ordenLlegadas.whereType<String>().length})', bajar: ordenLlegadas, clave: 'bajarLlegadas'),
      Expanded(child: panel(ordenLlegadas, _scrollLlegadas)),
    ]);
    final salidas = Column(children: [
      cab('SALIDAS (${ordenSalidas.whereType<String>().length})', bajar: ordenSalidas, clave: 'bajarSalidas'),
      Expanded(flex: 3, child: panel(ordenSalidas, _scrollSalidas)),
      cab('LISTA DE SALIDAS · doble clic para imprimir'),
      Expanded(flex: 2, child: ListView(padding: EdgeInsets.zero, children: [for (final t in pendientes) _tira(m, t, pendiente: true, grande: enColumna)])),
    ]);
    // Tiras rosas de los tránsitos VFR: a todo el ancho, debajo de los tableros.
    final vfr = Column(mainAxisSize: MainAxisSize.min, children: [
      _cabeceraVfr(m),
      ConstrainedBox(
        constraints: BoxConstraints(maxHeight: enColumna ? 190 : 96),
        child: ListView(key: const ValueKey('listaVfr'), shrinkWrap: true, padding: EdgeInsets.zero, children: [for (final t in m.tirasVfr.reversed) _tiraVfr(m, t, grande: enColumna)]),
      ),
    ]);
    return Container(
      decoration: const BoxDecoration(color: Color(0xFF0F1D23), border: Border(left: BorderSide(color: Colors.white12))),
      child: Column(children: [
        Expanded(
          child: enColumna
              ? Column(children: [Expanded(flex: 4, child: llegadas), Expanded(flex: 6, child: salidas)])
              : Row(children: [Expanded(child: llegadas), const VerticalDivider(width: 1, color: Colors.white24), Expanded(child: salidas)]),
        ),
        vfr,
      ]),
    );
  }

  Widget _hud(MotorTorre m) {
    String hora() => '${m.horaTexto.substring(0, 2)}:${m.horaTexto.substring(2)}';

    Widget dato(String t, String v, [Color? color]) => Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '$t ', style: const TextStyle(color: Colors.white54, fontSize: 12)),
            TextSpan(text: v, style: TextStyle(color: color ?? Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
          ])),
        );
    Widget boton(IconData i, String ayuda, VoidCallback f, {Color? color, Key? key}) => IconButton(
          key: key,
          visualDensity: VisualDensity.compact,
          tooltip: ayuda,
          onPressed: f,
          icon: Icon(i, color: color ?? Colors.white, size: 22),
        );
    return Container(
      color: const Color(0xFF14242B),
      padding: const EdgeInsets.fromLTRB(10, 4, 4, 2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          dato('Puntos', '${m.puntos}', m.puntos < 0 ? Colors.redAccent : Colors.lightGreenAccent),
          dato('Faltas', '${m.faltas}', m.faltas > 0 ? Colors.orangeAccent : null),
          dato('Pista', m.enUso.nombre),
          dato('Viento', '${m.vientoDir.toString().padLeft(3, '0')}°/${m.vientoVel} kt'),
          dato('QNH', m.qnhTexto),
          dato('Hora', hora()),
          _botonRnav(m),
          _botonSid(m),
        ]),
        Row(children: [
          boton(pausa ? Icons.play_arrow : Icons.pause, pausa ? 'Reanudar' : 'Pausa', _cambiarPausa, key: const Key('pausa')),
          TextButton(
            onPressed: () => setState(() => velocidad = velocidad % 3 + 1),
            style: TextButton.styleFrom(minimumSize: const Size(44, 36), padding: EdgeInsets.zero),
            child: Text('$velocidad×', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          Tooltip(
            message: 'Mantenga la barra espaciadora (o el botón TWR) para hablar',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Icon(pttPulsado ? Icons.mic : Icons.mic_none, size: 22, color: pttPulsado ? Colors.redAccent : Colors.white54),
            ),
          ),
          boton(
            voz.vocesActivas ? Icons.record_voice_over : Icons.voice_over_off,
            voz.vocesActivas ? 'Apagar voz de pilotos' : 'Encender voz de pilotos',
            () => setState(() => voz.vocesActivas = !voz.vocesActivas),
            color: voz.vocesActivas ? Colors.white : Colors.white54,
          ),
          Expanded(
            child: Text(
              _textoRadio('Mantenga ESPACIO para hablar'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: pttPulsado ? Colors.white : Colors.white54, fontSize: 13, fontStyle: FontStyle.italic),
            ),
          ),
          if (MediaQuery.sizeOf(context).width >= 1000) _botonFpl(),
          _botonBarraDelta(m),
          if (enClase) _indicadorClase(),
          boton(Icons.logout, enClase && !salaPropia ? 'Salir de la clase' : 'Salir del turno', _salir),
        ]),
      ]),
    );
  }

  /// Lo que dice la línea del radio, arriba: el estado y, al lado, lo que el
  /// micrófono va detectando («Transmitiendo… «Copa 242 autorizado…»»).
  String _textoRadio(String enReposo) {
    String cola(String s) => s.length > 90 ? '…${s.substring(s.length - 90)}' : s;
    final oido = DateTime.now().isBefore(_oidoHasta) ? _oido : '';
    if (interpretando) return oido.isEmpty ? 'Interpretando lo que se oyó…' : 'Interpretando lo que se oyó… «${cola(oido)}»';
    if (pttPulsado) {
      final estado = pttCanal == 'ops'
          ? 'Transmitiendo a Operaciones…'
          : (pttCanal == 'twrEn' ? 'Transmitiendo en inglés…' : (pttCanal == 'twrEs' ? 'Transmitiendo en español…' : 'Transmitiendo…'));
      return voz.parcial.isEmpty ? estado : '$estado «${cola(voz.parcial)}»';
    }
    if (voz.transcribiendo) {
      return voz.parcial.isEmpty ? 'Whisper está escribiendo lo que dijo…' : 'Whisper está escribiendo lo que dijo… «${cola(voz.parcial)}»';
    }
    if (voz.hablando) return 'Piloto hablando…';
    if (oido.isNotEmpty) return 'Se oyó: «${cola(oido)}»';
    return enReposo;
  }

  /// Botón que muestra u oculta las ventanas Non Active FPL y Departure FPL.
  Widget _botonFpl() => Tooltip(
        message: verFpl ? 'Ocultar las ventanas de plan de vuelo' : 'Ver Non Active FPL y Departure FPL',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: OutlinedButton(
            key: const Key('verFpl'),
            onPressed: () => setState(() => verFpl = !verFpl),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              backgroundColor: verFpl ? const Color(0xFF546E7A) : Colors.transparent,
              side: BorderSide(color: verFpl ? Colors.white70 : Colors.white38),
            ),
            child: Text('FPL', style: TextStyle(color: verFpl ? Colors.white : Colors.white60, fontSize: 11, fontWeight: FontWeight.w800)),
          ),
        ),
      );

  /// Botón que enciende o apaga la barra de parada roja de delta.
  Widget _botonBarraDelta(MotorTorre m) {
    final on = m.barraDelta;
    return Tooltip(
      message: on ? 'Barra de parada de delta ENCENDIDA: nadie entra a la pista por delta. Toque para apagarla.' : 'Barra de parada de delta apagada. Toque para encenderla.',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: OutlinedButton(
          key: const Key('barraDelta'),
          onPressed: () => setState(() => m.cambiarBarraDelta()),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 32),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            backgroundColor: on ? const Color(0xFFB71C1C) : Colors.transparent,
            side: BorderSide(color: on ? const Color(0xFFFF1744) : Colors.white38),
          ),
          child: Text(on ? 'BARRA D ON' : 'BARRA D OFF', style: TextStyle(color: on ? Colors.white : Colors.white60, fontSize: 11, fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }

  /// Botón que abre el menú de la aproximación RNAV de la pista en uso.
  Widget _botonRnav(MotorTorre m) {
    final r = m.rnavEnUso;
    if (r == null) return const SizedBox.shrink();
    final estado = r.todas ? 'ON' : (r.ninguna ? 'OFF' : 'PARCIAL');
    return Tooltip(
      message: 'Aproximación RNAV (GNSS) pista ${r.pista}: encender o apagar todo o por partes',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: OutlinedButton(
          key: const Key('botonRnav'),
          onPressed: () => _menuRnav(m),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 32),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            backgroundColor: r.ninguna ? Colors.transparent : const Color(0xFF4A148C),
            side: BorderSide(color: r.ninguna ? Colors.white38 : const Color(0xFFE1BEE7)),
          ),
          child: Text('RNAV ${r.pista} $estado', style: TextStyle(color: r.ninguna ? Colors.white60 : Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }

  /// Botón de las salidas normalizadas: SID 5L con la 36, SID 5J con la 18.
  Widget _botonSid(MotorTorre m) {
    final sd = m.sidsEnUso;
    if (sd == null) return const SizedBox.shrink();
    final estado = sd.todas ? 'ON' : (sd.ninguna ? 'OFF' : 'PARCIAL');
    final serie = sd.pista == '18' ? '5J' : '5L';
    return Tooltip(
      message: 'Salidas normalizadas SID RNAV pista ${sd.pista} (serie $serie): encender o apagar el dibujo',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: OutlinedButton(
          key: const Key('botonSid'),
          onPressed: () => _menuSid(m),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 32),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            backgroundColor: sd.ninguna ? Colors.transparent : const Color(0xFF8D4A00),
            side: BorderSide(color: sd.ninguna ? Colors.white38 : const Color(0xFFFFCC80)),
          ),
          child: Text('SID ${sd.pista} $estado', style: TextStyle(color: sd.ninguna ? Colors.white60 : Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }

  Future<void> _menuSid(MotorTorre m) async {
    final sd = m.sidsEnUso;
    if (sd == null) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          void cambia(VoidCallback f) {
            f();
            set(() {});
            setState(() {});
          }

          return AlertDialog(
            title: Text('Salidas normalizadas pista ${sd.pista}'),
            content: SizedBox(
              width: 440,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                SwitchListTile(
                  key: const Key('sidTodo'),
                  title: const Text('Todas', style: TextStyle(fontWeight: FontWeight.w800)),
                  value: sd.todas,
                  onChanged: (v) => cambia(() => sd.cambiarTodas(v)),
                ),
                const Divider(height: 1),
                for (final x in sd.lista)
                  SwitchListTile(
                    key: Key('sid_${x.nombre}'),
                    dense: true,
                    title: Text(x.escrito),
                    subtitle: Text(x.recorrido, style: const TextStyle(fontSize: 11.5)),
                    value: sd.visibles.contains(x.nombre),
                    onChanged: (v) => cambia(() => sd.cambiar(x.nombre, v)),
                  ),
                const SizedBox(height: 8),
                Text(
                  'Esto solo cambia lo que se dibuja: el que despega por la ${sd.pista} sigue la SID de su tirilla aunque esté apagada.',
                  style: const TextStyle(fontSize: 12, color: Colors.white60),
                ),
              ]),
            ),
            actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cerrar'))],
          );
        },
      ),
    );
  }

  Future<void> _menuRnav(MotorTorre m) async {
    final r = m.rnavEnUso;
    if (r == null) return;
    final ramas = r.ramas.join(', ').replaceFirst(RegExp(r', (?=[^,]*$)'), ' o ');
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          void cambia(VoidCallback f) {
            f();
            set(() {});
            setState(() {});
          }

          return AlertDialog(
            title: Text('Aproximación RNAV pista ${r.pista}'),
            content: SizedBox(
              width: 420,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                SwitchListTile(
                  key: const Key('rnavTodo'),
                  title: const Text('Todo', style: TextStyle(fontWeight: FontWeight.w800)),
                  value: r.todas,
                  onChanged: (v) => cambia(() => r.cambiarTodas(v)),
                ),
                const Divider(height: 1),
                for (final p in r.partes)
                  SwitchListTile(
                    key: Key('rnav_${p.id}'),
                    dense: true,
                    title: Text(p.titulo),
                    value: r.activa(p.id),
                    onChanged: (v) => cambia(() => r.cambiar(p.id, v)),
                  ),
                const SizedBox(height: 8),
                Text(
                  'Esto solo cambia lo que se dibuja: el tráfico sigue la RNAV ($ramas) aunque esté apagada.',
                  style: const TextStyle(fontSize: 12, color: Colors.white60),
                ),
              ]),
            ),
            actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cerrar'))],
          );
        },
      ),
    );
  }

  Widget _indicadorClase() {
    final ok = claseEstado == 'conectado';
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Tooltip(
        message: salaPropia && genteClase.length < 2
            ? 'Su turno aparece en «En línea ahora». Nadie está mirando todavía.'
            : ok ? 'En la sala: ${genteClase.map((p) => p['nombre']).join(', ')}${claseDetalle.isNotEmpty && claseDetalle != 'voz' ? ' ($claseDetalle)' : ''}' : (claseDetalle.isEmpty ? claseEstado : claseDetalle),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: ok ? const Color(0xFF1B5E20) : const Color(0xFF8D6E00), borderRadius: BorderRadius.circular(10)),
          child: Text(
            salaPropia
                ? 'En vivo · ${max(0, genteClase.length - 1)} mirando'
                : 'Clase $claseCodigo${genteClase.length > 2 ? ' · ${genteClase.length}' : ''}${(motor?.guiado ?? false) ? ' · guiado' : ''}',
            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      _botonDiagnostico(context),
      IconButton(
        key: const Key('micClase'),
        visualDensity: VisualDensity.compact,
        tooltip: claseSilenciado ? 'Activar mi micrófono en el chat con el instructor' : 'Silenciar mi micrófono en el chat con el instructor',
        onPressed: () => setState(() {
          claseSilenciado = !claseSilenciado;
          salaSilenciar(claseSilenciado);
        }),
        icon: Icon(claseSilenciado ? Icons.headset_off : Icons.headset_mic, color: claseSilenciado ? Colors.orangeAccent : Colors.lightGreenAccent, size: 22),
      ),
    ]);
  }

  Widget _banner(MotorTorre m) {
    String? t;
    if (m.terminado) {
      t = '${m.motivoFin} Fin del turno: ${m.puntos} puntos.';
    } else if (m.ultimoError.isNotEmpty && m.tiempo - m.tUltimoError < 9) {
      t = m.ultimoError;
    } else if (aviso.isNotEmpty && DateTime.now().difference(_tAviso).inSeconds < 8) {
      t = aviso;
    } else if (pausa) {
      t = 'En pausa';
    }
    if (t == null) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      color: pausa && !m.terminado && t == 'En pausa' ? const Color(0xFF455A64) : const Color(0xFFB71C1C),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(children: [
        Expanded(child: Text(t, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13))),
        if (m.terminado) TextButton(onPressed: () => _empezar(clase: turnoClase, pistaClase: turnoClase ? m.enUso.nombre : null), child: const Text('Otro turno', style: TextStyle(color: Colors.white))),
      ]),
    );
  }

  Widget _lista(MotorTorre m, {bool siempreAbierta = false}) {
    final aire = m.aviones.where((a) => a.fase == Fase.enFinal || a.fase == Fase.frustrada || a.fase == Fase.enVuelo).toList()
      ..sort((a, b) => a.distFinal.compareTo(b.distFinal));
    final tierra = m.aviones.where((a) => !aire.contains(a) && a.fase != Fase.estacionado).toList();
    final abierta = siempreAbierta || listaAbierta;
    var n = 0;
    Widget fila(Avion a) {
      n++;
      final sel = a.id == seleccionado;
      return InkWell(
        onTap: () => _elegir(a.id),
        child: Container(
          color: sel ? const Color(0x5529B6F6) : null,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: '$n. ', style: const TextStyle(color: Colors.white38)),
              TextSpan(
                text: '${indicativoEscrito(a.id)}${a.pesada ? ' (H)' : ''}  ',
                style: TextStyle(color: a.esLlegada ? const Color(0xFF80DEEA) : const Color(0xFFFFD54F), fontWeight: FontWeight.w700),
              ),
              TextSpan(text: m.descripcionFase(a), style: const TextStyle(color: Colors.white70)),
            ]),
            style: const TextStyle(fontSize: 12.5),
          ),
        ),
      );
    }

    Widget cab(String t, int k) => Padding(
          padding: const EdgeInsets.fromLTRB(8, 5, 8, 1),
          child: Text('$t ($k)', style: const TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1)),
        );
    final cuerpo = <Widget>[
      cab('AIRE', aire.length),
      for (final a in aire) fila(a),
      cab('TIERRA', tierra.length),
      for (final a in tierra) fila(a),
      const SizedBox(height: 4),
    ];
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xE614242B),
        borderRadius: siempreAbierta ? null : BorderRadius.circular(8),
        border: siempreAbierta ? const Border(left: BorderSide(color: Colors.white12)) : null,
      ),
      child: siempreAbierta
          ? ListView(children: cuerpo)
          : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              InkWell(
                onTap: () => setState(() => listaAbierta = !listaAbierta),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  child: Row(children: [
                    Expanded(
                      child: Text('Aire ${aire.length} · Tierra ${tierra.length}', style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
                    ),
                    Icon(abierta ? Icons.expand_less : Icons.expand_more, color: Colors.white70, size: 18),
                  ]),
                ),
              ),
              if (abierta)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 190),
                  child: ListView(shrinkWrap: true, children: cuerpo),
                ),
            ]),
    );
  }

  Widget _registro({bool flotante = false}) {
    return Container(
      color: flotante ? null : const Color(0xFF0A1418),
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        itemCount: registro.length,
        itemBuilder: (_, i) {
          final l = registro[i];
          final color = l.color;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 1.5),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '${l.sistema ? '•' : l.quien}  ', style: TextStyle(color: color.withValues(alpha: 0.7), fontWeight: FontWeight.w700)),
                TextSpan(text: l.texto, style: TextStyle(color: color)),
              ]),
              style: TextStyle(fontSize: flotante ? 13.5 : 12.5, height: 1.25, shadows: flotante ? const [Shadow(color: Colors.black, blurRadius: 3)] : null),
            ),
          );
        },
      ),
    );
  }

  /// Registro de radio que flota sobre el radar, medio transparente. Se mueve
  /// arrastrando su barra, se ajusta por el borde de arriba, el derecho o la
  /// esquina, y se minimiza a un botón.
  Widget _chatFlotante() => LayoutBuilder(builder: (context, c) {
        final ancho = _chatAncho.clamp(240.0, max(240.0, c.maxWidth - 8)).toDouble();
        final alto = _chatAlto.clamp(90.0, max(90.0, c.maxHeight - 8)).toDouble();
        final izq = _chatPos.dx.clamp(0.0, max(0.0, c.maxWidth - (chatAbierto ? ancho : 110))).toDouble();
        final abajo = _chatPos.dy.clamp(0.0, max(0.0, c.maxHeight - (chatAbierto ? alto : 36))).toDouble();
        if (!chatAbierto) {
          final nuevas = registro.length - _chatVistas;
          return Stack(children: [
            Positioned(
              left: izq,
              bottom: abajo,
              child: Material(
                color: const Color(0xCC14242B),
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  key: const Key('abrirChat'),
                  borderRadius: BorderRadius.circular(18),
                  onTap: () {
                    setState(() => chatAbierto = true);
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.forum_outlined, size: 17, color: Colors.white),
                      const SizedBox(width: 6),
                      const Text('RADIO', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1)),
                      if (nuevas > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: const Color(0xFF1E88E5), borderRadius: BorderRadius.circular(10)),
                          child: Text('$nuevas', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ]),
                  ),
                ),
              ),
            ),
          ]);
        }
        void mover(DragUpdateDetails d) => setState(() => _chatPos = Offset(izq + d.delta.dx, abajo - d.delta.dy));
        void alzar(DragUpdateDetails d) => setState(() => _chatAlto = alto - d.delta.dy);
        void ensanchar(DragUpdateDetails d) => setState(() => _chatAncho = ancho + d.delta.dx);
        Widget borde({required MouseCursor cursor, required void Function(DragUpdateDetails) arrastre, required Key key}) => MouseRegion(
              cursor: cursor,
              child: GestureDetector(key: key, behavior: HitTestBehavior.opaque, dragStartBehavior: DragStartBehavior.down, onPanUpdate: arrastre),
            );
        return Stack(children: [
          Positioned(
            key: const Key('chatFlotante'),
            left: izq,
            bottom: abajo,
            width: ancho,
            height: alto,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0x8C0A1418),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Stack(children: [
                    Column(children: [
                      // Barra: se arrastra para mover el registro.
                      MouseRegion(
                        cursor: SystemMouseCursors.move,
                        child: GestureDetector(
                          key: const Key('moverChat'),
                          behavior: HitTestBehavior.opaque,
                          dragStartBehavior: DragStartBehavior.down,
                          onPanUpdate: mover,
                          child: Container(
                            color: const Color(0x5514242B),
                            padding: const EdgeInsets.fromLTRB(8, 2, 16, 2),
                            child: Row(children: [
                              const Icon(Icons.drag_indicator, size: 15, color: Colors.white38),
                              const SizedBox(width: 4),
                              const Text('RADIO', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1)),
                              const Spacer(),
                              IconButton(
                                key: const Key('minimizarChat'),
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 26, minHeight: 24),
                                tooltip: 'Minimizar',
                                onPressed: () => setState(() {
                                  chatAbierto = false;
                                  _chatVistas = registro.length;
                                }),
                                icon: const Icon(Icons.minimize, size: 16, color: Colors.white70),
                              ),
                            ]),
                          ),
                        ),
                      ),
                      Expanded(child: _registro(flotante: true)),
                    ]),
                    // Bordes para ajustar el tamaño con el ratón.
                    Positioned(left: 0, right: 14, top: 0, height: 5, child: borde(key: const Key('alzarChat'), cursor: SystemMouseCursors.resizeUpDown, arrastre: alzar)),
                    Positioned(right: 0, top: 14, bottom: 0, width: 6, child: borde(key: const Key('ensancharChat'), cursor: SystemMouseCursors.resizeLeftRight, arrastre: ensanchar)),
                    Positioned(
                      right: 0,
                      top: 0,
                      width: 14,
                      height: 14,
                      child: borde(
                        key: const Key('esquinaChat'),
                        cursor: SystemMouseCursors.resizeUpRightDownLeft,
                        arrastre: (d) {
                          alzar(d);
                          ensanchar(d);
                        },
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ]);
      });

  Widget _entrada() {
    void mandar() {
      final t = _texto.text;
      _texto.clear();
      canalOps ? _enviarOps(t) : _enviar(t);
      _foco.requestFocus();
    }

    Widget radio(String canal, String rotulo, String ayuda, Color color, {bool compacto = false}) {
      final tx = pttCanal == canal;
      return Tooltip(
        message: ayuda,
        child: Listener(
          key: Key(canal == 'ops' ? 'ptt' : (canal == 'twrEn' ? 'pttTwrEn' : (canal == 'twrEs' ? 'pttTwrEs' : 'pttTwr'))),
          onPointerDown: (_) => _pttAbajo(canal),
          onPointerUp: (_) => _pttArriba(),
          onPointerCancel: (_) => _pttArriba(),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: compacto ? 7 : 9, vertical: compacto ? 1 : 7),
            decoration: BoxDecoration(
              color: tx ? const Color(0xFFC62828) : color,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: tx ? Colors.white : Colors.white24),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (tx) ...[const Icon(Icons.graphic_eq, color: Colors.white, size: 15), const SizedBox(width: 3)],
              Text(tx ? 'TX' : rotulo, style: TextStyle(color: Colors.white, fontSize: compacto ? 10 : 12, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      );
    }

    return Container(
      color: const Color(0xFF14242B),
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
      child: Row(children: [
        // Radios: mantener pulsado para transmitir (torre también con la barra espaciadora).
        radio('twr', 'TWR', 'Radio de torre: mantenga pulsado (o la barra espaciadora) para hablar; escucha en el idioma del avión que nombra', const Color(0xFF1B5E20)),
        const SizedBox(width: 4),
        // Idioma fijo: EN arriba y ES abajo, uno sobre otro para no ocupar más ancho.
        Column(mainAxisSize: MainAxisSize.min, children: [
          radio('twrEn', 'EN', 'Radio de torre en inglés: mantenga pulsado (o Shift + barra espaciadora) para hablar en inglés', const Color(0xFF0D47A1), compacto: true),
          const SizedBox(height: 2),
          radio('twrEs', 'ES', 'Radio de torre en español: mantenga pulsado (o Ctrl + barra espaciadora) para hablar en español', const Color(0xFF6A1B9A), compacto: true),
        ]),
        const SizedBox(width: 4),
        radio('ops', opsPensando ? '…' : 'OPS', 'Radio de Operaciones: mantenga pulsado para hablar', const Color(0xFF37474F)),
        const SizedBox(width: 4),
        // A quién va lo escrito: a los aviones (TWR) o a Operaciones (OPS).
        InkWell(
          key: const Key('canalOps'),
          onTap: () => setState(() => canalOps = !canalOps),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 7),
            decoration: BoxDecoration(
              color: canalOps ? const Color(0xFF6A1B9A) : const Color(0xFF1B5E20),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(canalOps ? 'A OPS' : 'A TWR', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: TextField(
            key: const Key('orden'),
            controller: _texto,
            focusNode: _foco,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => mandar(),
            decoration: InputDecoration(
              isDense: true,
              hintText: pttPulsado
                  ? _textoRadio('')
                  : voz.transcribiendo
                  ? _textoRadio('')
                  : (canalOps ? 'A Operaciones: «posición American 1114»' : 'Escriba la orden: «JetBlue 1164 autorizado a aterrizar»'),
              hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
              border: InputBorder.none,
            ),
          ),
        ),
        IconButton(key: const Key('enviar'), onPressed: mandar, icon: const Icon(Icons.send, color: Colors.white70, size: 20)),
      ]),
    );
  }

  // ------------------------------------------------------------------ mapa

  Widget _mapa(MotorTorre m) {
    Widget b(IconData i, String ayuda, VoidCallback f) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Material(
            color: const Color(0xCC14242B),
            shape: const CircleBorder(),
            child: IconButton(
              tooltip: ayuda,
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(f),
              icon: Icon(i, color: Colors.white, size: 20),
            ),
          ),
        );
    return LayoutBuilder(builder: (context, c) {
      final tam = Size(c.maxWidth, c.maxHeight);
      // En pantallas apaisadas el mapa arranca girado, con la pista horizontal.
      final apaisado = tam.width > tam.height * 1.15;
      final giroBase = apaisado ? -pi / 2 + 0.337 : 0.0;
      final base = apaisado ? min(tam.width / 3350, tam.height / 1650) : min(tam.width / 2100, tam.height / 3500);
      final giroTotal = giro + giroBase;
      Offset aPantalla(P p) => _aPantalla(p, tam, base * zoom, giroTotal, centro);
      P aMundo(Offset o) => _aMundo(o, tam, base * zoom, giroTotal, centro);
      medidor.limpiar(m);
      return Stack(children: [
        Positioned.fill(
          child: Listener(
            onPointerDown: (e) {
              _foco.unfocus();
              if (e.kind == PointerDeviceKind.mouse && (e.buttons & kMiddleMouseButton) != 0) {
                setState(() => medidor.empezar(m, e.localPosition, aPantalla, aMundo));
                return;
              }
              // Doble clic sobre un avión: abre su Planning Window.
              if (e.kind == PointerDeviceKind.mouse && (e.buttons & kPrimaryMouseButton) == 0) return;
              final ahora = DateTime.now();
              final doble = ahora.difference(_ultimoToqueMapa) < const Duration(milliseconds: 350) && (e.localPosition - _lugarToqueMapa).distance < 18;
              _ultimoToqueMapa = doble ? DateTime(0) : ahora;
              _lugarToqueMapa = e.localPosition;
              if (doble && !lapiz.activo) {
                final id = etiquetas.avionEn(e.localPosition);
                final tira = id == null ? null : _tiraDelAvion(m, id);
                if (tira != null) _abrirPlanning(tira);
              }
            },
            onPointerMove: (e) {
              if (medidor.midiendo) setState(() => medidor.mover(m, e.localPosition, aPantalla, aMundo));
            },
            onPointerUp: (e) {
              if (medidor.midiendo) setState(medidor.soltar);
            },
            onPointerCancel: (_) {
              if (medidor.midiendo) setState(medidor.cancelar);
            },
            onPointerSignal: (e) {
              if (e is PointerScrollEvent) {
                setState(() => zoom = (zoom * (e.scrollDelta.dy > 0 ? 0.88 : 1.14)).clamp(zoomMin, zoomMax));
              }
            },
            child: GestureDetector(
              onScaleStart: (d) {
                _zoomIni = zoom;
                _giroIni = giro;
                _centroIni = centro;
                _focoIni = d.localFocalPoint;
                if (lapiz.activo && d.pointerCount == 1 && lapiz.puede(soyDuenoDibujo)) {
                  setState(() => lapiz.empezar(_aMundo(d.localFocalPoint, tam, base * zoom, giroTotal, centro), salaEnviar));
                  return;
                }
                _arrastra = d.pointerCount == 1 ? etiquetas.enPunto(d.localFocalPoint) : null;
                if (_arrastra != null) setState(() => seleccionado = _arrastra);
              },
              onScaleEnd: (_) {
                _arrastra = null;
                if (lapiz.pizarra.dibujando) setState(() => lapiz.terminar(salaEnviar));
              },
              onScaleUpdate: (d) {
                if (lapiz.pizarra.dibujando) {
                  setState(() => lapiz.seguir(_aMundo(d.localFocalPoint, tam, base * zoom, giroTotal, centro), base * zoom, salaEnviar));
                  return;
                }
                if (_arrastra != null) {
                  // Mueve el distintivo alrededor de su avión (radio limitado).
                  setState(() => etiquetas.mover(_arrastra!, d.localFocalPoint));
                  return;
                }
                setState(() {
                  zoom = (_zoomIni * d.scale).clamp(zoomMin, zoomMax);
                  if (d.pointerCount >= 2) giro = _giroIni + d.rotation;
                  final dp = d.localFocalPoint - _focoIni;
                  final k = base * zoom;
                  // deshace el giro para mover en metros
                  final gt = giro + giroBase;
                  final cx = (dp.dx * cos(-gt) - dp.dy * sin(-gt)) / k;
                  final cy = (dp.dx * sin(-gt) + dp.dy * cos(-gt)) / k;
                  centro = Offset(_centroIni.dx - cx, _centroIni.dy + cy);
                });
              },
              child: MouseRegion(
                cursor: lapiz.activo ? SystemMouseCursors.precise : MouseCursor.defer,
                child: CustomPaint(
                  key: const Key('mapa'),
                  painter: _MapaPainter(m, base * zoom, giroTotal, centro, seleccionado, etiquetas, medidor: medidor),
                  size: tam,
                ),
              ),
            ),
          ),
        ),
        _capaDibujo(lapiz, tam, base * zoom, giroTotal, centro),
        if (enClase) _capaCursores(cursores: cursores, tam: tam, k: base * zoom, giro: giroTotal, centro: centro, enviar: salaEnviar),
        Positioned(
          left: 6,
          bottom: 4,
          child: _barraDibujo(lapiz: lapiz, soyDueno: soyDuenoDibujo, enSala: enClase, enviar: salaEnviar, cambiar: setState),
        ),
        Positioned(
          right: 6,
          bottom: 4,
          child: Column(children: [
            b(Icons.rotate_left, 'Girar a la izquierda', () => giro -= pi / 12),
            b(Icons.rotate_right, 'Girar a la derecha', () => giro += pi / 12),
            b(Icons.add, 'Acercar', () => zoom = (zoom * 1.3).clamp(zoomMin, zoomMax)),
            b(Icons.remove, 'Alejar', () => zoom = (zoom / 1.3).clamp(zoomMin, zoomMax)),
            b(Icons.center_focus_strong, 'Centrar', () {
              zoom = 1;
              giro = 0;
              centro = const Offset(-170, -110);
            }),
          ]),
        ),
      ]);
    });
  }
}

class _Titulo extends StatelessWidget {
  final String t;
  const _Titulo(this.t);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t.toUpperCase(), style: const TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
      );
}

// ---------------------------------------------------------------------------
// Pintor del mapa
// ---------------------------------------------------------------------------

class _MapaPainter extends CustomPainter {
  final MotorTorre m;
  final double k; // px por metro
  final double giro;
  final Offset centro;
  final String? seleccionado;
  final _Etiquetas etiquetas;
  final _MedidorMapa? medidor;

  /// Ejercicio guiado (solo en el mapa del instructor): se pintan las guías
  /// de los aviones, los vectores de los VFR y los puntos que está marcando.
  final bool verGuias;
  final List<P> trazo;
  final String? trazoDe;
  _MapaPainter(this.m, this.k, this.giro, this.centro, this.seleccionado, this.etiquetas, {this.medidor, this.verGuias = false, this.trazo = const [], this.trazoDe});

  late Size _tam;

  Offset pt(P p) {
    final dx = (p.x - centro.dx) * k, dy = -(p.y - centro.dy) * k;
    return Offset(_tam.width / 2 + dx * cos(giro) - dy * sin(giro), _tam.height / 2 + dx * sin(giro) + dy * cos(giro));
  }

  void _texto(Canvas c, String t, Offset o, {Color color = Colors.white, double tam = 11, bool fondo = false, FontWeight peso = FontWeight.w700, Color? colorFondo}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(color: color, fontSize: tam, fontWeight: peso)),
      textDirection: TextDirection.ltr,
    )..layout();
    var p = o - Offset(tp.width / 2, tp.height / 2);
    if (fondo) {
      // Las etiquetas no se salen del mapa.
      p = Offset(p.dx.clamp(4.0, max(4.0, _tam.width - tp.width - 4)), p.dy.clamp(2.0, max(2.0, _tam.height - tp.height - 2)));
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(p.dx - 3, p.dy - 1, tp.width + 6, tp.height + 2), const Radius.circular(3)),
        Paint()..color = colorFondo ?? const Color(0xDD000000),
      );
    }
    tp.paint(c, p);
  }

  /// Aproximación RNAV (GNSS) de la pista en uso: tramos, esperas, puntos y
  /// círculo de 10 NM, solo las partes encendidas.
  void _dibujarRnav(Canvas c) {
    final r = m.rnavEnUso;
    if (r == null || r.ninguna) return;
    const colTramo = Color(0xFFE1BEE7), colPunto = Color(0xFF82B1FF);
    final tramo = Paint()
      ..color = colTramo
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final pts = r.puntos;

    if (r.partes.any((p) => p.circulo && r.activa(p.id))) {
      final cen = pts[r.carta.umbral]!;
      final rad = AproximacionRnav.radioCirculo;
      final circ = Paint()
        ..color = const Color(0xAAB0BEC5)
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke;
      const n = 144;
      for (var i = 0; i < n; i += 2) {
        final a0 = 2 * pi * i / n, a1 = 2 * pi * (i + 1) / n;
        c.drawLine(pt(cen + P(cos(a0), sin(a0)) * rad), pt(cen + P(cos(a1), sin(a1)) * rad), circ);
      }
      // Rótulo al este (en la carta de la 18 al sureste, en la de la 36 al noreste).
      final ang = r.pista == '36' ? pi / 8 : -pi / 4;
      _texto(c, '10 NM', pt(cen + P(cos(ang), sin(ang)) * (rad + 900)), color: const Color(0xFFB0BEC5), tam: 10);
    }

    void flecha(P a, P b) {
      // Punta de flecha a 2/3 del tramo, hacia b.
      final pa = pt(a), pb = pt(b);
      final v = pb - pa;
      if (v.distance < 40) return;
      final u = v / v.distance;
      final o = pa + v * 0.66;
      final nor = Offset(-u.dy, u.dx);
      final path = Path()
        ..moveTo(o.dx + u.dx * 7, o.dy + u.dy * 7)
        ..lineTo(o.dx - u.dx * 5 + nor.dx * 5, o.dy - u.dy * 5 + nor.dy * 5)
        ..lineTo(o.dx - u.dx * 5 - nor.dx * 5, o.dy - u.dy * 5 - nor.dy * 5)
        ..close();
      c.drawPath(path, Paint()..color = colTramo);
    }

    void rotulo(P a, P b, String t) {
      final pa = pt(a), pb = pt(b);
      if ((pb - pa).distance < 90) return;
      final o = Offset.lerp(pa, pb, 0.42)!;
      final u = (pb - pa) / (pb - pa).distance;
      _texto(c, t, o + Offset(-u.dy, u.dx) * 12, color: colTramo, tam: 10, peso: FontWeight.w600);
    }

    void linea(List<String> nombres, List<String> rotulos) {
      for (var i = 0; i < nombres.length - 1; i++) {
        final a = pts[nombres[i]]!, b = pts[nombres[i + 1]]!;
        c.drawLine(pt(a), pt(b), tramo);
        flecha(a, b);
        if (i < rotulos.length && rotulos[i].isNotEmpty) rotulo(a, b, rotulos[i]);
      }
    }

    final dibujados = <String>{};
    for (final p in r.partes) {
      if (!r.activa(p.id)) continue;
      for (final l in p.lineas) {
        linea(l.puntos, l.rotulos);
        dibujados.addAll(l.puntos.where((n) => n != r.carta.umbral));
      }
      for (final e in p.esperas) {
        // Circuito de espera: hipódromo con flecha en el acercamiento.
        final cont = r.contornoEspera(e);
        final path = Path()..moveTo(pt(cont.first).dx, pt(cont.first).dy);
        for (final q in cont.skip(1)) {
          path.lineTo(pt(q).dx, pt(q).dy);
        }
        path.close();
        c.drawPath(path, tramo);
        flecha(cont[0], cont[1]);
        rotulo(cont[0], cont[1], e.rotuloAcercamiento);
        final iAle = cont.length ~/ 2;
        rotulo(cont[iAle], cont[iAle + 1], e.rotuloAlejamiento);
        dibujados.add(e.fijo);
      }
    }

    // Puntos: estrella de cuatro puntas con círculo, como en la carta.
    for (final nombre in dibujados) {
      final o = pt(pts[nombre]!);
      const lado = 7.0, cint = 2.2;
      final estrella = Path()
        ..moveTo(o.dx, o.dy - lado)
        ..lineTo(o.dx + cint, o.dy - cint)
        ..lineTo(o.dx + lado, o.dy)
        ..lineTo(o.dx + cint, o.dy + cint)
        ..lineTo(o.dx, o.dy + lado)
        ..lineTo(o.dx - cint, o.dy + cint)
        ..lineTo(o.dx - lado, o.dy)
        ..lineTo(o.dx - cint, o.dy - cint)
        ..close();
      c.drawPath(estrella, Paint()..color = colPunto);
      c.drawCircle(o, 3.5, Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2);
      _texto(c, nombre, o + const Offset(0, -15), color: colPunto, tam: 11, fondo: false);
    }
  }

  /// Salidas normalizadas de la pista en uso (5L en la 36, 5J en la 18) que
  /// estén encendidas.
  void _dibujarSid(Canvas c) {
    final sd = m.sidsEnUso;
    if (sd == null || sd.ninguna) return;
    const col = Color(0xFFFFB74D), colPunto = Color(0xFFFFE0B2);
    final tramo = Paint()
      ..color = col
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final pts = sd.puntos;
    final hechos = <String>{};
    final nombres = <String>{};
    final largoPista = sd.umbral.dist(sd.finPista);
    for (final sid in sd.lista) {
      if (!sd.visibles.contains(sid.nombre)) continue;
      // El recorrido que vuela el avión, con los virajes en arco como en la
      // carta, discontinuo para no confundirlo con la aproximación RNAV.
      final vuelo = sd.vuelo(sid).where((q) => q.dist(sd.umbral) >= largoPista || q == sd.vuelo(sid).last).map(pt).toList();
      var lleno = true;
      var resto = 9.0;
      for (var i = 1; i < vuelo.length; i++) {
        var a = vuelo[i - 1];
        final b = vuelo[i];
        var largo = (b - a).distance;
        while (largo > 0) {
          final t = min(resto, largo);
          final u = a + (b - a) * (t / largo);
          if (lleno) c.drawLine(a, u, tramo);
          a = u;
          largo -= t;
          resto -= t;
          if (resto <= 0) {
            lleno = !lleno;
            resto = lleno ? 9 : 5;
          }
        }
      }
      var de = 'FIN'; // rótulos y flechas por tramo de la carta
      for (final p in sid.puntos) {
        final clave = '$de-${p.nombre}';
        if (hechos.add(clave)) {
          final a = pt(pts[de]!), b = pt(pts[p.nombre]!);
          final v = b - a;
          final largo = v.distance;
          if (largo > 1) {
            final u = v / largo;
            if (largo > 110) _texto(c, p.rotulo, Offset.lerp(a, b, 0.55)! + Offset(-u.dy, u.dx) * 12, color: col, tam: 10, peso: FontWeight.w600);
          }
        }
        nombres.add(p.nombre);
        de = p.nombre;
      }
      // Nombre de la SID junto a su último punto.
      // Va más allá del punto final, en el sentido del último tramo.
      final ult = sid.puntos.length > 1 ? pts[sid.puntos[sid.puntos.length - 2].nombre]! : pts['FIN']!;
      final pf = pt(pts[sid.fin]!), pa = pt(ult);
      final dir = (pf - pa).distance < 1 ? const Offset(0, 1) : (pf - pa) / (pf - pa).distance;
      _texto(c, sid.escrito, pf + dir * 34, color: col, tam: 10.5, peso: FontWeight.w800);
    }
    for (final n in nombres) {
      final o = pt(pts[n]!);
      final sobre = sd.lista.any((s) => s.puntos.any((p) => p.nombre == n && p.sobrevuelo));
      // Triángulo (fly-over con círculo) para no confundirse con la RNAV.
      final tri = Path()
        ..moveTo(o.dx, o.dy - 6)
        ..lineTo(o.dx + 5.5, o.dy + 4)
        ..lineTo(o.dx - 5.5, o.dy + 4)
        ..close();
      c.drawPath(tri, Paint()..color = colPunto);
      if (sobre) {
        c.drawCircle(o, 8, Paint()
          ..color = colPunto
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2);
      }
      _texto(c, n, o + const Offset(0, -15), color: colPunto, tam: 10.5, fondo: false);
    }
  }

  @override
  void paint(Canvas c, Size size) {
    _tam = size;
    c.clipRect(Offset.zero & size);
    c.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF1E3B2C));
    final g = m.grafo;
    _dibujarRnav(c);
    _dibujarSid(c);
    Paint linea(Color col, double metros, {double minimo = 1.5}) => Paint()
      ..color = col
      ..strokeWidth = max(minimo, metros * k)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    // Decoración: pista 17/35 cerrada y calles al este.
    for (final d in mdsdDecoracion) {
      final nombre = d[0] as String;
      final v = d[1] as List<double>;
      final pts = [for (var i = 0; i < v.length; i += 2) pt(P(v[i], v[i + 1]))];
      if (nombre == 'RWY1735') {
        c.drawLine(pts.first, pts.last, linea(const Color(0xFF39453F), 60, minimo: 4)..strokeCap = StrokeCap.butt);
        for (var i = 1; i < 12; i++) {
          final o = Offset.lerp(pts.first, pts.last, i / 12)!;
          final r = max(3.0, 18 * k);
          final px = Paint()
            ..color = const Color(0xFF8D6E63)
            ..strokeWidth = 1.5;
          c.drawLine(o + Offset(-r, -r), o + Offset(r, r), px);
          c.drawLine(o + Offset(-r, r), o + Offset(r, -r), px);
        }
        _texto(c, '17/35 CERRADA', Offset.lerp(pts.first, pts.last, 0.46)!, color: const Color(0xFFBCAAA4), tam: 9, fondo: true, colorFondo: const Color(0xFF39453F));
      } else {
        final path = Path()..moveTo(pts.first.dx, pts.first.dy);
        for (final o in pts.skip(1)) {
          path.lineTo(o.dx, o.dy);
        }
        c.drawPath(path, linea(const Color(0xFF39453F), 23, minimo: 2));
      }
    }

    // Plataforma, puestos y calles.
    // Primero las calles y encima la rampa, para que charlie y delta se unan
    // a la plataforma en vez de quedar montadas sobre ella.
    for (final e in g.aristas) {
      if (e.calle == 'PUESTO' || e.calle == 'PLAT' || e.calle == 'RWY') continue;
      c.drawLine(pt(g.nodos[e.a]!), pt(g.nodos[e.b]!), linea(const Color(0xFF6B7781), 23, minimo: 2.5));
    }
    for (final e in g.aristas) {
      if (e.calle == 'PUESTO') c.drawLine(pt(g.nodos[e.a]!), pt(g.nodos[e.b]!), linea(const Color(0xFF4A5560), 14, minimo: 1));
    }
    for (final e in g.aristas) {
      if (e.calle == 'PLAT') c.drawLine(pt(g.nodos[e.a]!), pt(g.nodos[e.b]!), linea(const Color(0xFF6B7781), 30, minimo: 2.5));
    }

    // Pista 18/36.
    final t18 = g.nodos['T18']!, t36 = g.nodos['T36']!, rn = g.nodos['R_N']!;
    final a18 = pt(rn), a36 = pt(t36);
    c.drawLine(a18, a36, linea(const Color(0xFF2B2F33), 45, minimo: 5)..strokeCap = StrokeCap.butt);
    final eje = Paint()
      ..color = Colors.white70
      ..strokeWidth = max(0.8, 1.2 * k);
    final u18 = pt(t18);
    for (var i = 2; i < 58; i += 2) {
      c.drawLine(Offset.lerp(u18, a36, i / 60)!, Offset.lerp(u18, a36, (i + 1) / 60)!, eje);
    }
    // Rayas de umbral.
    void umbral(P th, P hacia) {
      final dir = (hacia - th) * (1 / (hacia - th).largo);
      final nor = P(-dir.y, dir.x);
      final px = Paint()
        ..color = Colors.white
        ..strokeWidth = max(0.8, 1.8 * k);
      for (var i = -3; i <= 3; i++) {
        if (i == 0) continue;
        final b0 = th + nor * (i * 5.5) + dir * 6;
        c.drawLine(pt(b0), pt(b0 + dir * 30), px);
      }
    }

    umbral(t18, t36);
    umbral(t36, t18);
    final d18 = (t36 - t18) * (1 / (t36 - t18).largo);
    _texto(c, '18', pt(t18 + d18 * 75), tam: max(9.0, 22 * k));
    _texto(c, '36', pt(t36 - d18 * 75), tam: max(9.0, 22 * k));

    // Puntos de espera.
    for (final h in const ['A_H', 'C_H', 'D_H']) {
      final n = g.nodos[h]!;
      final sig = g.ady[h]!.firstWhere((e) => e.pista == 1);
      final dir = (g.nodos[sig.b]! - n) * (1 / sig.largo);
      final nor = P(-dir.y, dir.x);
      c.drawLine(pt(n + nor * 16), pt(n - nor * 16), Paint()
        ..color = const Color(0xFFFFEB3B)
        ..strokeWidth = max(2, 3 * k));
    }
    // Barra de parada de delta (roja si está encendida), entre el punto de
    // espera y la pista.
    {
      final n = g.nodos['D_H']!, r = g.nodos['R_D']!;
      final dir = (r - n) * (1 / (r - n).largo);
      final nor = P(-dir.y, dir.x);
      final o = n + dir * 9;
      if (m.barraDelta) {
        c.drawLine(pt(o + nor * 17), pt(o - nor * 17), Paint()
          ..color = const Color(0xFFFF1744)
          ..strokeWidth = max(3, 4 * k));
        for (var i = -2; i <= 2; i++) {
          c.drawCircle(pt(o + nor * (i * 7.0)), max(1.6, 1.8 * k), Paint()..color = const Color(0xFFFF8A80));
        }
      } else {
        c.drawLine(pt(o + nor * 17), pt(o - nor * 17), Paint()
          ..color = const Color(0x66FF1744)
          ..strokeWidth = max(1, 1.5 * k));
      }
    }
    // Letras de las calles.
    void letra(String t, String n1, String n2, [Offset d = Offset.zero]) {
      final o = Offset.lerp(pt(g.nodos[n1]!), pt(g.nodos[n2]!), 0.5)! + d;
      _texto(c, t, o, color: const Color(0xFFFFEB3B), tam: 12, fondo: true);
    }

    letra('A', 'A_PL', 'A_H', const Offset(0, -14));
    letra('C', 'C_1', 'C_H', const Offset(0, -14));
    letra('D', 'D_1', 'D_H', const Offset(0, -14));
    for (final d in mdsdDecoracion) {
      if (d[0] == 'F') {
        final v = d[1] as List<double>;
        _texto(c, 'F', pt(P(v[2], v[3])), color: const Color(0xFFFFEB3B), tam: 12, fondo: true);
      }
    }

    // Terminal, satélite y pasarelas (croquis).
    for (final ed in mdsdEdificios) {
      final v = ed[1] as List<double>;
      final path = Path();
      for (var i = 0; i < v.length; i += 2) {
        final o = pt(P(v[i], v[i + 1]));
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      path.close();
      c.drawPath(path, Paint()..color = const Color(0xFF263238));
      c.drawPath(
          path,
          Paint()
            ..color = const Color(0xFF90A4AE)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2);
    }
    mdsdPasarelas.forEach((_, v) {
      c.drawLine(pt(P(v[0], v[1])), pt(P(v[2], v[3])), linea(const Color(0xFF90A4AE), 4, minimo: 1.5)..strokeCap = StrokeCap.butt);
    });

    // Puestos.
    final ocupados = <String>{};
    for (final a in m.aviones) {
      if (a.fase == Fase.enPuesto || a.fase == Fase.estacionado) ocupados.add(a.puesto);
    }
    for (final p in [...mdsdPuestosCarga, ...mdsdPuestosTerminal]) {
      final o = pt(g.nodos['P_$p']!);
      c.drawCircle(o, max(2, 5 * k), Paint()..color = const Color(0xFF90A4AE));
      // Los ocupados se rotulan después, encima del avión.
      if (k > 0.33 && !ocupados.contains(p)) {
        _texto(c, p, o + Offset(0, -max(7.0, 12 * k)), color: const Color(0xFFB0BEC5), tam: 8.5, peso: FontWeight.w500);
      }
    }

    // Aviones.
    final marco = Rect.fromLTWH(14, 14, size.width - 28, size.height - 28);
    final pendientes = <(Avion, Offset, double, String)>[];
    etiquetas.cajas.clear();
    etiquetas.avion.clear();
    etiquetas.todos.clear();
    etiquetas.movidas.removeWhere((id, _) => m.avion(id) == null);
    for (final a in m.aviones) {
      var o = pt(a.pos);
      var fuera = false;
      if (!marco.contains(o)) {
        if (a.fase != Fase.enFinal && a.fase != Fase.frustrada && a.fase != Fase.enVuelo) continue;
        // En el aire y fuera del mapa: se dibuja en el borde.
        final cen = size.center(Offset.zero);
        final v = o - cen;
        final sx = v.dx == 0 ? double.infinity : (marco.width / 2) / v.dx.abs();
        final sy = v.dy == 0 ? double.infinity : (marco.height / 2) / v.dy.abs();
        o = cen + v * min(sx, sy);
        fuera = true;
      }
      etiquetas.todos[a.id] = o;
      final sel = a.id == seleccionado;
      // Los estacionados que aún no piden nada van en gris y sin distintivo.
      final color = a.residente ? const Color(0xFF90A4AE) : (a.esLlegada ? const Color(0xFF4DD0E1) : const Color(0xFFFFCA28));
      final escala = max(a.residente ? 5.0 : 11.0, (a.pesada ? 62 : 44) * k) / 20;
      if (sel) {
        c.drawCircle(o, 16 * escala / 1.4 + 6, Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
      }
      c.save();
      c.translate(o.dx, o.dy);
      c.rotate(-a.rumbo + pi / 2 + giro);
      c.scale(escala);
      c.drawPath(_silueta, Paint()..color = color);
      c.drawPath(
          _silueta,
          Paint()
            ..color = Colors.black87
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.6);
      c.restore();
      var et = a.etiqueta;
      if (a.fase == Fase.enFinal && fuera) et = '$et  ${(a.distFinal / nm).toStringAsFixed(1)} NM';
      if (!a.residente) pendientes.add((a, o, escala, et));
    }

    // Nombre de los puestos ocupados, encima del avión y con fondo para que se lea.
    if (k > 0.33) {
      for (final p in ocupados) {
        final n = g.nodos['P_$p'];
        if (n == null) continue;
        _texto(c, p, pt(n) + Offset(0, -max(7.0, 12 * k)), color: const Color(0xFFECEFF1), tam: 8.5, peso: FontWeight.w600, fondo: true, colorFondo: const Color(0xCC263238));
      }
    }

    // Distintivos: una línea sale del avión y al final va el distintivo. Los
    // que el usuario movió se respetan; los demás buscan un hueco libre.
    final puestas = <Rect>[];
    Rect caja(Offset centroCaja, TextPainter tp) {
      var r = Rect.fromCenter(center: centroCaja, width: tp.width + 8, height: tp.height + 4);
      final dx = r.left < 3 ? 3 - r.left : (r.right > size.width - 3 ? size.width - 3 - r.right : 0.0);
      final dy = r.top < 3 ? 3 - r.top : (r.bottom > size.height - 3 ? size.height - 3 - r.bottom : 0.0);
      return r.shift(Offset(dx, dy));
    }

    pendientes.sort((x, y) => (etiquetas.movidas.containsKey(y.$1.id) ? 1 : 0) - (etiquetas.movidas.containsKey(x.$1.id) ? 1 : 0));
    for (final (a, o, escala, et) in pendientes) {
      final sel = a.id == seleccionado;
      final color = a.esLlegada ? const Color(0xFF4DD0E1) : const Color(0xFFFFCA28);
      final tp = TextPainter(
        text: TextSpan(text: et, style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w700)),
        textDirection: TextDirection.ltr,
      )..layout();
      final movida = etiquetas.movidas[a.id];
      Rect r;
      if (movida != null) {
        r = caja(o + movida, tp);
      } else {
        final radio = max(_Etiquetas.radioMin, 13 * escala + 14);
        r = caja(o + Offset(0, -radio), tp);
        buscar:
        for (final rr in [radio, radio + 22, radio + 44]) {
          // Cerca del borde de arriba el distintivo va por debajo.
          for (final ang in o.dy < 90 ? const [90, 50, 130, 15, 165] : const [-90, -50, -130, -15, -165, 90, 50, 130]) {
            final cand = caja(o + Offset(cos(ang * pi / 180), sin(ang * pi / 180)) * rr.toDouble(), tp);
            if (!puestas.any((q) => q.inflate(2).overlaps(cand))) {
              r = cand;
              break buscar;
            }
          }
        }
      }
      puestas.add(r);
      etiquetas.cajas[a.id] = r;
      etiquetas.avion[a.id] = o;
      c.drawLine(o, r.center, Paint()
        ..color = color.withValues(alpha: 0.85)
        ..strokeWidth = 1.2);
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3)), Paint()..color = sel ? const Color(0xEE0D47A1) : const Color(0xDD000000));
      if (movida != null) {
        c.drawRRect(
            RRect.fromRectAndRadius(r, const Radius.circular(3)),
            Paint()
              ..color = color.withValues(alpha: 0.6)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1);
      }
      tp.paint(c, r.topLeft + const Offset(4, 2));
    }

    _dibujarVfr(c, size, marco);
    _dibujarGuias(c);
    _dibujarMedidas(c);

    // Choque.
    if (m.posChoque != null) {
      final o = pt(m.posChoque!);
      final rnd = Random(4);
      for (var i = 0; i < 14; i++) {
        final ang = i / 14 * 2 * pi;
        final r = 18.0 + rnd.nextInt(16);
        c.drawLine(o, o + Offset(cos(ang) * r, sin(ang) * r), Paint()
          ..color = i.isEven ? const Color(0xFFFF5722) : const Color(0xFFFFEB3B)
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round);
      }
      c.drawCircle(o, 10, Paint()..color = const Color(0xFFFFF176));
    }

    // Norte.
    final no = Offset(size.width - 26, 26);
    c.save();
    c.translate(no.dx, no.dy);
    c.rotate(giro);
    c.drawPath(
        Path()
          ..moveTo(0, -13)
          ..lineTo(6, 9)
          ..lineTo(0, 4)
          ..lineTo(-6, 9)
          ..close(),
        Paint()..color = Colors.white70);
    c.restore();
    _texto(c, 'N', no + Offset(sin(giro) * 22, -cos(giro) * 22), tam: 10, color: Colors.white70);
  }

  /// Ejercicio guiado: por dónde va cada avión que lleva el instructor, hacia
  /// dónde va el vector de cada VFR y los puntos que se están marcando.
  void _dibujarGuias(Canvas c) {
    if (!verGuias) return;
    const amarillo = Color(0xFFFFEB3B), rosa = Color(0xFFF48FB1), verde = Color(0xFF69F0AE);
    Paint linea(Color color) => Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    void camino(P desde, List<P> pts, Color color, {bool numeros = false}) {
      var o = pt(desde);
      for (final (i, p) in pts.indexed) {
        final q = pt(p);
        c.drawLine(o, q, linea(color));
        c.drawCircle(q, i == pts.length - 1 ? 5 : 3.5, Paint()..color = color);
        if (numeros) _texto(c, '${i + 1}', q + const Offset(0, -12), color: color, tam: 10, fondo: true);
        o = q;
      }
    }

    for (final a in m.aviones) {
      if (a.guia.isNotEmpty) camino(a.pos, a.guia, amarillo);
    }
    for (final v in m.vfr) {
      final vec = v.vector;
      if (vec != null) camino(v.pos, [vec], rosa);
    }
    if (trazoDe != null) {
      P? desde = m.avion(trazoDe!)?.pos;
      desde ??= m.transitoVfr(trazoDe!)?.pos;
      if (desde != null && trazo.isNotEmpty) camino(desde, trazo, verde, numeros: true);
    }
  }

  /// Tránsitos VFR (rosa): el helicóptero con su rotor, la avioneta con la
  /// silueta pequeña. Distintivo: matrícula, altitud en cientos y tipo.
  void _dibujarVfr(Canvas c, Size size, Rect marco) {
    const rosa = Color(0xFFF48FB1);
    // Torre de control.
    final ot = pt(posTorreControl);
    if (marco.contains(ot)) {
      c.drawRect(Rect.fromCenter(center: ot, width: 7, height: 7), Paint()..color = const Color(0xFFCFD8DC));
      if (k > 0.2) _texto(c, 'TWR', ot + const Offset(0, 11), color: const Color(0xFFCFD8DC), tam: 8.5, peso: FontWeight.w600);
    }
    etiquetas.vfr.clear();
    for (final v in m.vfr) {
      var o = pt(v.pos);
      if (!marco.contains(o)) {
        final cen = size.center(Offset.zero);
        final d = o - cen;
        final sx = d.dx == 0 ? double.infinity : (marco.width / 2) / d.dx.abs();
        final sy = d.dy == 0 ? double.infinity : (marco.height / 2) / d.dy.abs();
        o = cen + d * min(sx, sy);
      }
      etiquetas.vfr[v.id] = o;
      if (v.tipo.helicoptero) {
        c.drawCircle(o, 5, Paint()..color = rosa);
        final rotor = Paint()
          ..color = rosa
          ..strokeWidth = 1.6;
        final a = -v.rumbo + giro;
        for (final da in [pi / 4, -pi / 4]) {
          final u = Offset(cos(a + da), sin(a + da)) * 9;
          c.drawLine(o - u, o + u, rotor);
        }
      } else {
        c.save();
        c.translate(o.dx, o.dy);
        c.rotate(-v.rumbo + pi / 2 + giro);
        c.scale(0.6);
        c.drawPath(_silueta, Paint()..color = rosa);
        c.restore();
      }
      final tp = TextPainter(
        text: TextSpan(text: v.etiqueta, style: const TextStyle(color: rosa, fontSize: 10, fontWeight: FontWeight.w700)),
        textDirection: TextDirection.ltr,
      )..layout();
      var r = Rect.fromLTWH(o.dx + 10, o.dy - 22, tp.width + 8, tp.height + 4);
      if (r.right > size.width - 3) r = r.shift(Offset(-(r.width + 20), 0));
      if (r.top < 3) r = r.shift(const Offset(0, 30));
      c.drawLine(o, r.centerLeft, Paint()
        ..color = rosa.withValues(alpha: 0.8)
        ..strokeWidth = 1);
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3)), Paint()..color = const Color(0xDD000000));
      tp.paint(c, r.topLeft + const Offset(4, 2));
    }
  }

  /// Silueta de avión apuntando hacia arriba, de unos 20 de largo.
  static final Path _silueta = Path()
    ..moveTo(0, -10)
    ..quadraticBezierTo(1.6, -8, 1.6, -4)
    ..lineTo(1.6, -2)
    ..lineTo(10, 3)
    ..lineTo(10, 5)
    ..lineTo(1.6, 2.5)
    ..lineTo(1.3, 7)
    ..lineTo(4, 9)
    ..lineTo(4, 10)
    ..lineTo(0, 9)
    ..lineTo(-4, 10)
    ..lineTo(-4, 9)
    ..lineTo(-1.3, 7)
    ..lineTo(-1.6, 2.5)
    ..lineTo(-10, 5)
    ..lineTo(-10, 3)
    ..lineTo(-1.6, -2)
    ..lineTo(-1.6, -4)
    ..quadraticBezierTo(-1.6, -8, 0, -10)
    ..close();

  @override
  bool shouldRepaint(covariant _MapaPainter old) => true;
}
