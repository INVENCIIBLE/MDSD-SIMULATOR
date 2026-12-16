// Whisper en el navegador (web/whisper.js): reconocimiento de voz gratis
// que corre en el propio equipo. Fuera de la web no existe.

export 'whisper_stub.dart' if (dart.library.js_interop) 'whisper_web.dart';
