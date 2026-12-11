// Conexión de la clase con instructor (datos + voz entre dos navegadores).
// Solo existe en la web; en el resto (y en los tests) no conecta.

export 'sala_tipos.dart';
export 'sala_stub.dart' if (dart.library.js_interop) 'sala_web.dart';
