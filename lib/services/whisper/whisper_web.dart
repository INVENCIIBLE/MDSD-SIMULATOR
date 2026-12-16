// Puente con web/whisper.js (window.whisperMdsd).

import 'dart:js_interop';

@JS('whisperMdsd')
external _WhisperJs? get _w;

extension type _WhisperJs(JSObject _) implements JSObject {
  external JSPromise<JSBoolean> cargar();
  external JSPromise<JSBoolean> grabar(JSString id);
  external JSPromise<JSString> transcribir(JSString idioma);
  external JSPromise<JSString> parcial(JSString idioma);
  external void cancelar();
  external JSString get estado;
  external JSNumber get progreso;
  external JSString get error;
  external JSString get dispositivo;
  external JSBoolean get disponible;
}

class Whisper {
  static bool get disponible {
    try {
      return _w?.disponible.toDart ?? false;
    } catch (_) {
      return false;
    }
  }

  /// sin_cargar, cargando, listo o error.
  static String get estado => _w?.estado.toDart ?? 'sin_cargar';
  static double get progreso => _w?.progreso.toDartDouble ?? 0;
  static String get error => _w?.error.toDart ?? '';
  static String get dispositivo => _w?.dispositivo.toDart ?? '';

  /// Descarga el modelo la primera vez (luego queda guardado en el navegador).
  static Future<bool> cargar() async {
    final w = _w;
    if (w == null) return false;
    try {
      return (await w.cargar().toDart).toDart;
    } catch (_) {
      return false;
    }
  }

  /// Empieza a grabar (mientras se mantiene la barra).
  static Future<bool> grabar(String? idMicrofono) async {
    final w = _w;
    if (w == null) return false;
    try {
      return (await w.grabar((idMicrofono ?? '').toJS).toDart).toDart;
    } catch (_) {
      return false;
    }
  }

  /// Deja de grabar y devuelve lo que se dijo. [idioma]: 'es', 'en' o ''
  /// (que Whisper lo detecte). Lanza un error si el modelo no cargó.
  static Future<String> transcribir(String idioma) async {
    final w = _w;
    if (w == null) return '';
    return (await w.transcribir(idioma.toJS).toDart).toDart;
  }

  /// Lo que se lleva dicho mientras se sigue grabando ('' si nada aún).
  static Future<String> parcial(String idioma) async {
    final w = _w;
    if (w == null) return '';
    try {
      return (await w.parcial(idioma.toJS).toDart).toDart;
    } catch (_) {
      return '';
    }
  }

  static void cancelar() {
    try {
      _w?.cancelar();
    } catch (_) {}
  }
}
