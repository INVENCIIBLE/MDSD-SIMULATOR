// Elegir micrófono, medir su nivel y reconocer voz desde un micrófono
// concreto. Solo el navegador de computadora deja elegir; en el resto se usa
// el micrófono del sistema.

export 'mic_tipos.dart';
export 'mic_stub.dart' if (dart.library.js_interop) 'mic_web.dart';
