// Fuera del navegador no hay Whisper: se usa el reconocedor del sistema.

class Whisper {
  static bool get disponible => false;
  static String get estado => 'sin_cargar';
  static double get progreso => 0;
  static String get error => '';
  static String get dispositivo => '';
  static Future<bool> cargar() async => false;
  static Future<bool> grabar(String? idMicrofono) async => false;
  static Future<String> transcribir(String idioma) async => '';
  static Future<String> parcial(String idioma) async => '';
  static void cancelar() {}
}
