// Micrófono en el navegador: lista de dispositivos, medidor de nivel y
// reconocimiento de voz desde el micrófono elegido (Chrome/Edge 133+ de
// computadora, con SpeechRecognition.start(pista)).

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'mic_tipos.dart';

bool get _esMovil {
  final ua = web.window.navigator.userAgent.toLowerCase();
  return ua.contains('android') || ua.contains('iphone') || ua.contains('ipad') || ua.contains('mobile');
}

/// En el teléfono el navegador usa siempre el micrófono del sistema.
bool get puedeElegirMicrofono => !_esMovil;

JSFunction? get _constructor {
  final c = globalContext['SpeechRecognition'] ?? globalContext['webkitSpeechRecognition'];
  return c.isA<JSFunction>() ? c as JSFunction : null;
}

/// SpeechRecognition.start(pista) existe desde Chrome 133 de computadora.
bool get reconocePorMicrofonoElegido {
  if (_esMovil || _constructor == null) return false;
  final m = RegExp(r'(?:Chrome|Chromium)/(\d+)').firstMatch(web.window.navigator.userAgent);
  return m != null && int.parse(m.group(1)!) >= 133;
}

JSAny _audio(String? id) => id == null || id.isEmpty
    ? true.toJS
    : ({
        'deviceId': {'exact': id},
      }.jsify()!);

void _soltar(web.MediaStream? s) {
  if (s == null) return;
  for (final t in s.getTracks().toDart) {
    t.stop();
  }
}

/// Micrófonos disponibles. Pide el permiso primero: sin él no hay nombres.
Future<List<Microfono>> listarMicrofonos() async {
  final md = web.window.navigator.mediaDevices;
  try {
    _soltar(await md.getUserMedia(web.MediaStreamConstraints(audio: true.toJS)).toDart);
  } catch (_) {}
  final r = <Microfono>[];
  try {
    final lista = (await md.enumerateDevices().toDart).toDart;
    var n = 1;
    for (final d in lista) {
      if (d.kind != 'audioinput' || d.deviceId.isEmpty || d.deviceId == 'default' || d.deviceId == 'communications') continue;
      r.add(Microfono(d.deviceId, d.label.isEmpty ? 'Micrófono ${n++}' : d.label));
    }
  } catch (_) {}
  return r;
}

/// Nivel del micrófono (0 a 1) unas doce veces por segundo.
class MedidorNivel {
  web.MediaStream? _flujo;
  web.AudioContext? _ctx;
  Timer? _reloj;

  Future<bool> iniciar(String? id, void Function(double nivel) alNivel) async {
    await parar();
    try {
      final flujo = await web.window.navigator.mediaDevices.getUserMedia(web.MediaStreamConstraints(audio: _audio(id))).toDart;
      final ctx = web.AudioContext();
      final an = ctx.createAnalyser()..fftSize = 512;
      ctx.createMediaStreamSource(flujo).connect(an);
      _flujo = flujo;
      _ctx = ctx;
      final datos = Uint8List(512).toJS;
      _reloj = Timer.periodic(const Duration(milliseconds: 80), (_) {
        an.getByteTimeDomainData(datos);
        final v = datos.toDart;
        var suma = 0.0;
        for (final x in v) {
          final d = (x - 128) / 128;
          suma += d * d;
        }
        alNivel(min(1.0, sqrt(suma / v.length) * 5));
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> parar() async {
    _reloj?.cancel();
    _reloj = null;
    _soltar(_flujo);
    _flujo = null;
    try {
      _ctx?.close();
    } catch (_) {}
    _ctx = null;
  }
}

/// Reconocimiento de voz desde el micrófono elegido.
class ReconocedorElegido {
  JSObject? _rec;
  web.MediaStream? _flujo;
  String? _idFlujo;
  bool oyendo = false;

  Future<bool> escuchar({
    required String id,
    required String idioma,
    required void Function(String texto, bool fin) alResultado,
    required void Function() alTerminar,
    required void Function(String error) alError,
  }) async {
    final ctor = _constructor;
    if (ctor == null) return false;
    try {
      if (_flujo == null || _idFlujo != id || _flujo!.getAudioTracks().toDart.every((t) => t.readyState != 'live')) {
        _soltar(_flujo);
        _flujo = await web.window.navigator.mediaDevices.getUserMedia(web.MediaStreamConstraints(audio: _audio(id))).toDart;
        _idFlujo = id;
      }
      final pista = _flujo!.getAudioTracks().toDart.first;
      final rec = ctor.callAsConstructor<JSObject>();
      rec['lang'] = idioma.toJS;
      rec['continuous'] = false.toJS;
      rec['interimResults'] = true.toJS;
      rec['maxAlternatives'] = 1.toJS;
      rec['onresult'] = ((JSObject e) {
        if (_rec != rec) return;
        final res = e['results'] as JSObject;
        final n = (res['length'] as JSNumber).toDartInt;
        final sb = StringBuffer();
        var fin = n > 0;
        for (var i = 0; i < n; i++) {
          final r = res[i.toString()] as JSObject;
          sb.write(((r['0'] as JSObject)['transcript'] as JSString).toDart);
          if (!(r['isFinal'] as JSBoolean).toDart) fin = false;
        }
        alResultado(sb.toString().trim(), fin);
      }).toJS;
      rec['onerror'] = ((JSObject e) {
        if (_rec != rec) return;
        final err = e['error'];
        alError(err.isA<JSString>() ? (err as JSString).toDart : 'error');
      }).toJS;
      rec['onend'] = ((JSObject e) {
        if (_rec != rec) return;
        _rec = null;
        oyendo = false;
        alTerminar();
      }).toJS;
      _rec = rec;
      rec.callMethod<JSAny?>('start'.toJS, pista);
      oyendo = true;
      return true;
    } catch (_) {
      _rec = null;
      oyendo = false;
      return false;
    }
  }

  void cancelar() {
    final rec = _rec;
    _rec = null;
    oyendo = false;
    try {
      rec?.callMethod<JSAny?>('abort'.toJS);
    } catch (_) {}
  }

  void cerrar() {
    cancelar();
    _soltar(_flujo);
    _flujo = null;
  }
}
