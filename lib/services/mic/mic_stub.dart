// Fuera de la web no se puede elegir micrófono: manda el sistema.

import 'mic_tipos.dart';

bool get puedeElegirMicrofono => false;
bool get reconocePorMicrofonoElegido => false;

Future<List<Microfono>> listarMicrofonos() async => const [];

class MedidorNivel {
  Future<bool> iniciar(String? id, void Function(double nivel) alNivel) async => false;
  Future<void> parar() async {}
}

class ReconocedorElegido {
  bool get oyendo => false;
  Future<bool> escuchar({
    required String id,
    required String idioma,
    required void Function(String texto, bool fin) alResultado,
    required void Function() alTerminar,
    required void Function(String error) alError,
  }) async =>
      false;
  void cancelar() {}
  void cerrar() {}
}
