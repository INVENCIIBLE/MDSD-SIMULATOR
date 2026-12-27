// Voz del simulador: micrófono continuo (speech_to_text), voces de pilotos
// (flutter_tts) y sonidos. La pantalla le pasa las transmisiones del motor.

import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../juego/torre/fraseologia.dart';
import '../juego/torre/motor_torre.dart';
import 'mic/mic.dart';
import 'whisper/whisper.dart';

const _nombresHombre = [
  'jorge', 'diego', 'pablo', 'raul', 'raúl', 'alvaro', 'álvaro', 'emilio', 'tomas', 'tomás', 'carlos', 'juan', 'enrique',
  'andres', 'andrés', 'miguel', 'pedro', 'luis', 'jose', 'josé', 'manuel', 'ramon', 'ramón', 'rodrigo', 'gerardo', 'alonso',
  'mateo', 'lorenzo', 'federico', 'elias', 'elías', 'arnau', 'dario', 'darío', 'saul', 'saúl', 'teo', 'nil', 'cecilio',
  'javier', 'liberto', 'pelayo', 'alex', 'eddy', 'reed', 'rocko', 'grandpa', 'male', 'hombre', 'masculin', '-esd-', '-eee-', '-eef-', 'es-us-x-esf', 'es-us-x-sfb#male', '#male',
  // voces en inglés (pilotos que operan en inglés)
  'david', 'mark', 'guy', 'george', 'daniel', 'james', 'ryan', 'thomas', 'christopher', 'roger', 'brian', 'andrew', 'aaron', 'arthur', 'oliver', 'fred', 'en-us-x-iol', 'en-us-x-iom', 'en-gb-x-rjs', 'en-gb-x-gbd',
];
const _nombresMujer = [
  'helena', 'sabina', 'paulina', 'monica', 'mónica', 'elvira', 'laura', 'dalia', 'elena', 'ramona', 'camila', 'salome',
  'salomé', 'paola', 'marina', 'lupe', 'sofia', 'sofía', 'valentina', 'catalina', 'andrea', 'karla', 'belkys', 'maria',
  'maría', 'abril', 'ximena', 'female', 'mujer', 'femenin', 'flo', 'sandy', 'shelley', 'grandma', 'isabela', 'angelica',
  'zira', 'aria', 'jenny', 'samantha', 'karen', 'susan', 'hazel', 'libby', 'sonia', 'emma', 'michelle', 'allison', 'victoria', 'moira', 'tessa', 'fiona',
];

/// Lo que tarda en decirse, en letras: una cifra se lee como una palabra.
int _largoDicho(String t) => t.length + 5 * RegExp(r'\d').allMatches(t).length;

/// Parte una transmisión larga en trozos cortos, por las comas y los puntos.
///
/// Chrome corta las locuciones de más de unos 15 segundos y el resto no se
/// oye nunca: dicho por trozos, el piloto llega siempre hasta el final.
List<String> trozosDeVoz(String texto, {int maximo = 90}) {
  final limpio = texto.trim();
  if (limpio.isEmpty) return const [];
  if (_largoDicho(limpio) <= maximo) return [limpio];
  final r = <String>[];
  var actual = '';
  void poner(String parte) {
    final junto = actual.isEmpty ? parte : '$actual $parte';
    if (actual.isEmpty || _largoDicho(junto) <= maximo) {
      actual = junto;
    } else {
      r.add(actual);
      actual = parte;
    }
  }

  for (final frase in limpio.split(RegExp(r'(?<=[,.;:?!])\s+'))) {
    if (_largoDicho(frase) <= maximo) {
      poner(frase);
    } else {
      frase.split(RegExp(r'\s+')).forEach(poner); // sin comas: por palabras
    }
  }
  if (actual.isNotEmpty) r.add(actual);
  return r;
}

/// Tiempo que se le da a un trozo antes de darlo por trabado.
Duration esperaDeVoz(String trozo) => Duration(milliseconds: 8000 + 200 * _largoDicho(trozo));

enum _Dicho { entero, error, trabado, callado }

class VozTorre {
  final SpeechToText _stt = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final Map<Sonido, AudioPlayer> _reproductores = {};

  /// Desactiva todo (para los tests, donde no hay plugins).
  final bool activa;
  VozTorre({this.activa = true});

  // Estado visible
  bool micActivo = false; // el usuario quiere el micrófono
  bool escuchando = false;
  bool hablando = false;
  bool vocesActivas = true;
  bool sonidosActivos = true;
  String parcial = '';
  String idioma = '';
  List<Map<String, String>> voces = [];
  List<Map<String, String>> vocesIngles = []; // para los pilotos que operan en inglés
  bool hayVocesHombre = false;
  Map<String, String>? vozElegida;

  // Micrófono elegido (solo navegador de computadora). null = el del sistema.
  String? micId;
  List<Microfono> microfonos = [];
  double nivel = 0; // 0 a 1, mientras se mide
  bool midiendo = false;
  final MedidorNivel _medidor = MedidorNivel();
  final ReconocedorElegido _elegido = ReconocedorElegido();
  bool get puedeElegirMic => kIsWeb && puedeElegirMicrofono;
  bool get reconoceElegido => kIsWeb && reconocePorMicrofonoElegido;
  bool get _usaElegido => micId != null && reconoceElegido;
  bool get _oyendo => _stt.isListening || _elegido.oyendo;

  /// Reconocedor elegido antes del turno: false = el del navegador (Web
  /// Speech API), true = Whisper en el propio navegador. Whisper solo
  /// funciona con la barra (pulsar para hablar).
  bool usarWhisper = false;

  /// Que Whisper vaya escribiendo lo que se lleva dicho también sin la
  /// tarjeta gráfica (más lento: la frase final puede tardar un poco más).
  /// Lo encienden los ejercicios hablados (cambio de pista, reautorizaciones).
  bool parcialesSiempre = false;
  bool get _conWhisper => kIsWeb && usarWhisper;
  bool _pttWhisper = false; // esta transmisión la graba Whisper
  bool transcribiendo = false;
  int _nWhisper = 0; // cada transmisión con Whisper // Whisper está escribiendo lo que se dijo

  // Enlaces con la pantalla
  void Function(String texto)? alEnviar;
  void Function(String mensaje)? alAviso;
  VoidCallback? alCambiar;
  double? Function(String texto)? pausaParaCortar;

  bool _sttListo = false;
  bool _pausado = false;
  bool _cerrado = false;
  bool _enviadoEnSesion = false;
  DateTime _ultimoParcial = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _corte;
  final List<Transmision> _cola = [];

  // ------------------------------------------------------------------ TTS

  Future<void> iniciar() async {
    if (!activa) return;
    try {
      _tts.setErrorHandler((_) => _soltar(_Dicho.error));
      await _tts.setLanguage('es-ES');
      await _tts.awaitSpeakCompletion(true);
      await _tts.setSpeechRate(kIsWeb ? 1.05 : 0.55);
      await _tts.setVolume(1.0);
    } catch (_) {}
    // En la web la lista de voces llega unos segundos después.
    for (var i = 0; i < 12 && !_cerrado; i++) {
      await _cargarVoces();
      if (voces.isNotEmpty) break;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    alCambiar?.call();
  }

  Future<void> _cargarVoces() async {
    try {
      final lista = await _tts.getVoices;
      if (lista is! List) return;
      final r = <Map<String, String>>[], en = <Map<String, String>>[];
      for (final v in lista) {
        if (v is! Map) continue;
        final nombre = '${v['name'] ?? ''}';
        final loc = '${v['locale'] ?? ''}';
        final l = loc.toLowerCase();
        if (l.startsWith('es')) r.add({'name': nombre, 'locale': loc});
        if (l.startsWith('en')) en.add({'name': nombre, 'locale': loc});
      }
      r.sort((a, b) => _prioridadLocale(a['locale']!).compareTo(_prioridadLocale(b['locale']!)));
      en.sort((a, b) => _prioridadIngles(a['locale']!).compareTo(_prioridadIngles(b['locale']!)));
      voces = r;
      vocesIngles = en;
      hayVocesHombre = voces.any(_esHombre);
    } catch (_) {}
  }

  int _prioridadLocale(String l) {
    final x = l.replaceAll('_', '-').toLowerCase();
    const orden = ['es-do', 'es-us', 'es-mx', 'es-419', 'es-es'];
    final i = orden.indexOf(x);
    return i < 0 ? orden.length : i;
  }

  int _prioridadIngles(String l) {
    final x = l.replaceAll('_', '-').toLowerCase();
    const orden = ['en-us', 'en-gb', 'en-ca', 'en-au'];
    final i = orden.indexOf(x);
    return i < 0 ? orden.length : i;
  }

  bool _esHombre(Map<String, String> v) {
    final n = v['name']!.toLowerCase();
    if (_nombresMujer.any(n.contains)) return false;
    return _nombresHombre.any(n.contains);
  }

  Future<void> _prepararVoz(String quien, {bool ingles = false}) async {
    var h = 0;
    for (final c in quien.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    final lista = ingles ? vocesIngles : voces;
    final hombres = lista.where(_esHombre).toList();
    // La voz elegida en el menú es en español: con los que hablan inglés no vale.
    Map<String, String>? voz = ingles ? null : vozElegida;
    double pitch;
    if (voz == null && hombres.isNotEmpty) {
      voz = hombres[h % hombres.length];
    }
    if (voz != null && _esHombre(voz)) {
      pitch = 0.88 + (h % 13) / 100; // 0,88 a 1,0
    } else {
      pitch = 0.62 + (h % 13) / 100; // sin voz de hombre: más grave
      voz ??= lista.isNotEmpty ? lista[h % lista.length] : null;
    }
    try {
      await _tts.setLanguage(ingles ? (voz?['locale'] ?? 'en-US') : (voz?['locale'] ?? 'es-ES'));
      if (voz != null) await _tts.setVoice(voz);
      await _tts.setPitch(pitch);
    } catch (_) {}
  }

  Future<void> probarVoz() async {
    if (!activa) return;
    await _prepararVoz('AVA537');
    try {
      await _tts.speak('$nombreTorre, Avianca 5 37, en final pista uno ocho.');
    } catch (_) {}
  }

  // ------------------------------------------------------------ sonidos

  Future<void> sonar(Sonido s) async {
    if (!activa || !sonidosActivos || s == Sonido.ninguno) return;
    try {
      final p = _reproductores.putIfAbsent(s, () => AudioPlayer());
      await p.stop();
      await p.play(AssetSource('sonidos/${s.name}.wav'), volume: 0.8);
    } catch (_) {}
  }

  // ------------------------------------------------------- transmisiones

  /// Recibe una transmisión del motor: suena y, si es de un piloto, la lee.
  ///
  /// Los pilotos hacen fila: nadie habla mientras se oye al controlador, y la
  /// [respuesta] del avión instruido pasa delante de los que estaban esperando.
  void recibir(Transmision t, {bool respuesta = false}) {
    if (!activa) return;
    if (t.sonido != Sonido.ninguno) sonar(t.sonido);
    if (t.sistema || t.controlador || t.hablado.isEmpty || !vocesActivas) return;
    if (respuesta) {
      _cola.insert(_respuestas.clamp(0, _cola.length), t);
      _respuestas++;
    } else {
      _cola.add(t);
    }
    while (_cola.length > 8) {
      _cola.removeAt(_respuestas.clamp(0, _cola.length - 1)); // se descarta la llamada más vieja, nunca una respuesta
    }
    _procesarCola();
  }

  int _respuestas = 0; // cuántas respuestas hay al frente de la fila

  // Pulsar para hablar (radio de Operaciones).
  bool ptt = false;
  String _pttAcum = '';
  bool _pttIngles = false; // esta transmisión se reconoce en inglés
  bool _pttAuto = false; // el idioma lo elige el avión al que se le habla
  bool _pttCambio = false; // ya se cambió de idioma en esta transmisión
  int _sesion = 0; // cada arranque del reconocedor; descarta lo que llegue de uno viejo

  /// Con la barra sola: en qué idioma empezar a escuchar (el del último avión
  /// que llamó) y, mientras se habla, qué idioma pide el avión nombrado
  /// (true = inglés, false = español, null = todavía no se sabe).
  bool Function()? inglesInicial;
  bool? Function(String oido)? inglesPara;

  Future<bool> _prepararStt() async {
    if (_sttListo) return true;
    try {
      _sttListo = await _stt.initialize(onStatus: _alEstado, onError: _alError);
    } catch (_) {
      _sttListo = false;
    }
    if (_sttListo) await _elegirIdioma();
    return _sttListo;
  }

  /// Se pulsó el botón del radio: calla a los pilotos y escucha.
  /// [ingles]: true fuerza inglés (Shift + barra o EN); null = automático:
  /// empieza en el idioma del último avión que llamó y, en cuanto se oye el
  /// indicativo, sigue en el idioma de ese avión.
  Future<bool> pttInicio({bool? ingles}) async {
    if (!activa) return false;
    ptt = true;
    _pttAuto = ingles == null;
    _pttCambio = false;
    _pttIngles = ingles ?? (inglesInicial?.call() ?? false);
    _pttAcum = '';
    _corte?.cancel();
    await _cancelarEscucha();
    await _callar();
    parcial = '';
    escuchando = false;
    _pttWhisper = _conWhisper;
    if (_pttWhisper) {
      if (!await Whisper.grabar(micId)) {
        ptt = false;
        _pttWhisper = false;
        alAviso?.call('Whisper no pudo usar el micrófono (falta el permiso o el navegador no lo deja). Puede escribir el mensaje.');
        alCambiar?.call();
        return false;
      }
      escuchando = true;
      alCambiar?.call();
      _parcialesWhisper(++_nWhisper);
      return true;
    }
    if (!await _prepararStt()) {
      ptt = false;
      alAviso?.call('No hay reconocimiento de voz o falta el permiso de micrófono. Puede escribir el mensaje.');
      alCambiar?.call();
      return false;
    }
    alCambiar?.call();
    _escuchar();
    return true;
  }

  /// Se soltó el botón: devuelve lo que se dijo.
  Future<String> pttFin() async {
    if (!ptt) return '';
    if (_pttWhisper) return _pttFinWhisper();
    await Future<void>.delayed(const Duration(milliseconds: 700)); // deja llegar las últimas palabras
    final texto = '$_pttAcum $parcial'.trim();
    ultimaPttIngles = _pttIngles;
    ultimaPttCambio = _pttCambio;
    ptt = false;
    _pttAcum = '';
    await _cancelarEscucha();
    parcial = '';
    escuchando = false;
    alCambiar?.call();
    Timer(const Duration(milliseconds: 300), _escuchar);
    _procesarCola();
    return texto;
  }

  /// Mientras se mantiene la barra, Whisper va escribiendo lo que se lleva
  /// dicho para verlo en pantalla. Solo con la tarjeta gráfica (WebGPU): sin
  /// ella tarda tanto que retrasaría la frase final.
  Future<void> _parcialesWhisper(int n) async {
    final gpu = Whisper.dispositivo == 'webgpu';
    if (!gpu && !parcialesSiempre) return;
    bool sigue() => n == _nWhisper && _pttWhisper && ptt;
    while (sigue()) {
      await Future<void>.delayed(Duration(milliseconds: gpu ? 1000 : 1500));
      if (!sigue()) return;
      final t = await Whisper.parcial(_pttAuto ? '' : (_pttIngles ? 'en' : 'es'));
      if (t.isNotEmpty && n == _nWhisper && (ptt || transcribiendo)) {
        parcial = t;
        alCambiar?.call();
      }
    }
  }

  Future<String> _pttFinWhisper() async {
    await Future<void>.delayed(const Duration(milliseconds: 300)); // la última sílaba
    ptt = false;
    _pttWhisper = false;
    ultimaPttIngles = _pttIngles;
    ultimaPttCambio = false;
    escuchando = false;
    transcribiendo = true;
    alCambiar?.call();
    var texto = '';
    try {
      // Con la barra sola, Whisper detecta el idioma; con Shift o EN, inglés.
      texto = await Whisper.transcribir(_pttAuto ? '' : (_pttIngles ? 'en' : 'es'));
    } catch (_) {
      alAviso?.call('Whisper no pudo escribir lo que dijo (${Whisper.error.isEmpty ? 'no cargó' : Whisper.error}). Puede volver al reconocedor del navegador en el menú.');
    }
    transcribiendo = false;
    _nWhisper++;
    parcial = '';
    alCambiar?.call();
    _procesarCola();
    return texto;
  }

  bool get _controladorHablando => transcribiendo || ptt || parcial.isNotEmpty && DateTime.now().difference(_ultimoParcial).inMilliseconds < 1500;

  Future<void> _procesarCola() async {
    if (hablando || _cola.isEmpty || _pausado || _cerrado) return;
    if (_controladorHablando) {
      Timer(const Duration(milliseconds: 400), _procesarCola);
      return;
    }
    hablando = true;
    alCambiar?.call();
    try {
      // Nada nuestro está sonando: si Chrome dice que sí, está trabado.
      await _tts.stop();
      if (_oyendo) {
        // Pausa el micrófono y espera: si no, el teléfono corta el inicio.
        await _cancelarEscucha();
        escuchando = false;
        parcial = '';
        await Future<void>.delayed(const Duration(milliseconds: 650));
      }
      while (_cola.isNotEmpty && !_pausado && !_cerrado && vocesActivas) {
        if (_controladorHablando) break; // el controlador volvió a hablar: esperan
        final t = _cola.removeAt(0);
        if (_respuestas > 0) _respuestas--;
        await _prepararVoz(t.quien, ingles: t.ingles);
        await _decir(t.hablado);
      }
    } catch (_) {}
    hablando = false;
    alCambiar?.call();
    _escuchar();
    if (_cola.isNotEmpty) Timer(const Duration(milliseconds: 500), _procesarCola);
  }

  Completer<_Dicho>? _enCurso; // el trozo que está sonando

  void _soltar(_Dicho d) {
    final c = _enCurso;
    if (c != null && !c.isCompleted) c.complete(d);
  }

  /// Corta lo que esté sonando (habla el controlador, pausa o salida).
  Future<void> _callar() async {
    try {
      await _tts.stop();
    } catch (_) {}
    _soltar(_Dicho.callado);
  }

  /// Dice una transmisión entera, trozo a trozo. Si uno falla o se traba, se
  /// intenta otra vez; solo se deja a medias si habla el controlador o la voz
  /// del navegador no responde.
  Future<void> _decir(String texto) async {
    for (final trozo in trozosDeVoz(texto)) {
      for (var intento = 0; ; intento++) {
        if (_controladorHablando || _pausado || _cerrado || !vocesActivas) return;
        final d = await _decirTrozo(trozo);
        if (d == _Dicho.entero) break;
        if (d == _Dicho.callado) return;
        // Chrome a veces deja la voz trabada («hablando» sin sonar) y todo lo
        // que sigue queda en cola detrás: hay que cancelarla.
        try {
          await _tts.stop();
        } catch (_) {}
        if (intento == 1) return;
        // El aviso de cancelado llega un momento después; antes de eso el
        // plugin descarta lo que se le mande decir.
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    }
  }

  Future<_Dicho> _decirTrozo(String trozo) {
    final c = _enCurso = Completer<_Dicho>();
    void acabar(_Dicho d) {
      if (!c.isCompleted) c.complete(d);
    }

    final limite = Timer(esperaDeVoz(trozo), () => acabar(_Dicho.trabado));
    _tts.speak(trozo).then((_) => acabar(_Dicho.entero), onError: (_) => acabar(_Dicho.error));
    return c.future.whenComplete(limite.cancel);
  }

  // ------------------------------------------------------------ micrófono

  Future<void> _cancelarEscucha() async {
    if (_pttWhisper) Whisper.cancelar();
    _elegido.cancelar();
    try {
      await _stt.cancel();
    } catch (_) {}
  }

  /// Busca los micrófonos del equipo (pide el permiso la primera vez).
  Future<void> buscarMicrofonos() async {
    if (!activa || !puedeElegirMic) return;
    microfonos = await listarMicrofonos();
    if (micId != null && !microfonos.any((m) => m.id == micId)) micId = null;
    alCambiar?.call();
  }

  /// Cambia de micrófono: reinicia la escucha y el medidor con el nuevo.
  Future<void> elegirMic(String? id) async {
    micId = id;
    if (!activa) return;
    await _cancelarEscucha();
    escuchando = false;
    parcial = '';
    if (midiendo) await medir(true);
    alCambiar?.call();
    Timer(const Duration(milliseconds: 300), _escuchar);
  }

  /// Enciende o apaga el medidor de nivel del micrófono.
  Future<void> medir(bool activo) async {
    if (!activa) return;
    midiendo = false;
    nivel = 0;
    await _medidor.parar();
    if (activo && puedeElegirMic) {
      midiendo = await _medidor.iniciar(micId, (n) {
        nivel = n;
        alCambiar?.call();
      });
    }
    alCambiar?.call();
  }

  Future<void> cambiarMic(bool activo) async {
    if (!activa) return;
    micActivo = activo;
    if (!activo) {
      _corte?.cancel();
      parcial = '';
      await _cancelarEscucha();
      escuchando = false;
      alCambiar?.call();
      return;
    }
    if (!await _prepararStt()) {
      micActivo = false;
      alAviso?.call('No hay reconocimiento de voz o falta el permiso de micrófono. Puede escribir las órdenes.');
      alCambiar?.call();
      return;
    }
    alCambiar?.call();
    _escuchar();
  }

  Future<void> _elegirIdioma() async {
    if (kIsWeb) {
      idioma = 'es-DO'; // en la web va con guion; con guion bajo Chrome escucha en inglés
      return;
    }
    try {
      final disponibles = (await _stt.locales()).map((l) => l.localeId).toList();
      String norm(String s) => s.replaceAll('-', '_').toLowerCase();
      for (final q in ['es_DO', 'es_US', 'es_MX', 'es_ES']) {
        for (final d in disponibles) {
          if (norm(d) == norm(q)) {
            idioma = d;
            return;
          }
        }
      }
      for (final d in disponibles) {
        if (norm(d).startsWith('es')) {
          idioma = d;
          return;
        }
      }
    } catch (_) {}
    idioma = 'es_ES';
  }

  Future<void> _reiniciarEscucha() async {
    _sesion++;
    await _cancelarEscucha();
    escuchando = false;
    // Arranca apenas el reconocedor viejo termina de cerrarse: si se intenta
    // antes, _escuchar no hace nada y se pierde lo que sigue de la frase.
    for (var i = 0; i < 40 && _oyendo; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    for (var intento = 0; intento < 3 && ptt && !_oyendo; intento++) {
      await _escuchar();
      if (_oyendo) break;
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
  }

  /// Cómo se escuchó la última transmisión de la barra (para avisar si no se
  /// entendió): en inglés o no, y si cambió de idioma a mitad de la frase.
  bool ultimaPttIngles = false;
  bool ultimaPttCambio = false;

  /// Idioma del reconocedor: el de siempre (español) o inglés si se pulsó el radio en inglés.
  String get _idiomaEscucha => ptt && _pttIngles ? (kIsWeb ? 'en-US' : 'en_US') : idioma;

  Future<void> _escuchar() async {
    if ((!micActivo && !ptt) || !_sttListo || _pausado || (hablando && !ptt) || _cerrado || _oyendo) return;
    if (_conWhisper) return; // con Whisper solo se escucha con la barra
    parcial = '';
    _enviadoEnSesion = false;
    final ses = _sesion;
    if (_usaElegido) {
      final ok = await _elegido.escuchar(
        id: micId!,
        idioma: _idiomaEscucha,
        alResultado: (t, fin) => _alTexto(t, fin, ses),
        alTerminar: () => _alEstado('done'),
        alError: (e) {
          if (e == 'not-allowed' || e == 'service-not-allowed') {
            micActivo = false;
            escuchando = false;
            alAviso?.call('Falta el permiso de micrófono. Se apagó el micrófono.');
            alCambiar?.call();
          }
        },
      );
      if (ok) {
        escuchando = true;
        alCambiar?.call();
        return;
      }
      // Este navegador no deja reconocer desde ese micrófono: usa el del sistema.
      micId = null;
      alAviso?.call('Este navegador no pudo usar el micrófono elegido para reconocer la voz. Se usa el predeterminado del sistema.');
    }
    try {
      await _stt.listen(
        onResult: (r) => _alTexto(r.recognizedWords, r.finalResult, ses),
        listenOptions: SpeechListenOptions(
          listenMode: ListenMode.dictation,
          partialResults: true,
          cancelOnError: true,
          listenFor: const Duration(minutes: 2),
          pauseFor: const Duration(seconds: 8),
          localeId: _idiomaEscucha,
        ),
      );
      escuchando = true;
    } catch (_) {
      escuchando = false;
      Timer(const Duration(milliseconds: 600), _escuchar);
    }
    alCambiar?.call();
  }


  void _alTexto(String texto, bool fin, [int? sesion]) {
    if (sesion != null && sesion != _sesion) return; // de un reconocedor ya cerrado
    if (ptt) {
      // Radio: nada se envía hasta soltar el botón.
      parcial = texto;
      _ultimoParcial = DateTime.now();
      if (fin) {
        _pttAcum = '$_pttAcum $texto'.trim();
        parcial = '';
      }
      if (_pttAuto && !_pttCambio) {
        final quiere = inglesPara?.call('$_pttAcum $parcial');
        if (quiere != null && quiere != _pttIngles) {
          // Se nombró un avión del otro idioma: se guarda lo oído (el
          // indicativo) y el reconocedor sigue en el idioma de ese avión.
          _pttCambio = true;
          _pttIngles = quiere;
          if (!fin) _pttAcum = '$_pttAcum $parcial'.trim();
          parcial = '';
          _reiniciarEscucha();
        }
      }
      alCambiar?.call();
      return;
    }
    if (_enviadoEnSesion) return;
    parcial = texto;
    _ultimoParcial = DateTime.now();
    alCambiar?.call();
    _corte?.cancel();
    if (fin) {
      // La sesión se cerró: solo se envía si no es ruido suelto.
      if (parcial.trim().split(RegExp(r'\s+')).length >= 3) _enviar(parcial);
      return;
    }
    // Corte automático: si ya es una orden completa, se ejecuta tras una pausa.
    final pausa = pausaParaCortar?.call(parcial);
    if (pausa != null) {
      final texto = parcial;
      _corte = Timer(Duration(milliseconds: (pausa * 1000).round()), () {
        if (parcial == texto && !_enviadoEnSesion) _enviar(texto);
      });
    }
  }

  Future<void> _enviar(String texto) async {
    _enviadoEnSesion = true;
    _corte?.cancel();
    parcial = '';
    await _cancelarEscucha();
    escuchando = false;
    alCambiar?.call();
    alEnviar?.call(texto);
    Timer(const Duration(milliseconds: 300), _escuchar);
  }

  void _alEstado(String estado) {
    if (estado == 'done' || estado == 'notListening') {
      escuchando = false;
      alCambiar?.call();
      if (estado == 'done') Timer(const Duration(milliseconds: 350), _escuchar);
    } else if (estado == 'listening') {
      escuchando = true;
      alCambiar?.call();
    }
  }

  void _alError(SpeechRecognitionError e) {
    escuchando = false;
    final m = e.errorMsg.toLowerCase();
    if (m.contains('permission') || m.contains('not-allowed') || m.contains('not_allowed') || m.contains('service-not-allowed')) {
      micActivo = false;
      alAviso?.call('Falta el permiso de micrófono. Se apagó el micrófono.');
      alCambiar?.call();
      return;
    }
    alCambiar?.call();
    Timer(const Duration(milliseconds: 600), _escuchar);
  }

  // ------------------------------------------------------------ control

  /// La pausa congela también el micrófono y las voces.
  Future<void> pausar(bool p) async {
    if (!activa) return;
    _pausado = p;
    if (p) {
      _corte?.cancel();
      _cola.clear();
      _respuestas = 0;
      parcial = '';
      await _cancelarEscucha();
      try {
        await _callar();
      } catch (_) {}
      escuchando = false;
      alCambiar?.call();
    } else {
      _escuchar();
    }
  }

  Future<void> cerrar() async {
    _cerrado = true;
    _corte?.cancel();
    _cola.clear();
    if (!activa) return;
    _elegido.cerrar();
    await _medidor.parar();
    try {
      await _stt.cancel();
      await _callar();
      for (final p in _reproductores.values) {
        await p.dispose();
      }
    } catch (_) {}
  }
}
