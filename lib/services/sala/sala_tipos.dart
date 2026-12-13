// Tipos comunes de la conexión de la clase.

/// cerrado, conectando, esperando (instructor sin estudiante), conectado,
/// reconectando.
typedef AlEstadoSala = void Function(String estado, String detalle);
typedef AlMensajeSala = void Function(String texto);

/// Una persona con el simulador abierto (del vestíbulo).
class EnLinea {
  final String id, nombre, estado, pista;

  /// Código de su sala, solo si deja entrar espectadores.
  final String? sala;

  /// Clase pública que aún espera estudiante: se puede entrar como estudiante.
  final bool libre;
  const EnLinea({required this.id, required this.nombre, required this.estado, required this.pista, this.sala, this.libre = false});

  static EnLinea deJson(Map<String, dynamic> j) => EnLinea(
        id: '${j['id'] ?? ''}',
        nombre: '${j['nombre'] ?? ''}',
        estado: '${j['estado'] ?? 'menu'}',
        pista: '${j['pista'] ?? ''}',
        sala: j['espectadores'] == true && j['sala'] is String ? j['sala'] as String : null,
        libre: j['libre'] == true,
      );

  /// Sala de un instructor (clase pública).
  bool get esClase => estado == 'instructor' && sala != null;

  /// Está en un turno (solo o en clase).
  bool get practicando => estado == 'practicando';
}

/// Lo que dice el vestíbulo: quiénes tienen el simulador abierto.
class Vestibulo {
  final List<EnLinea> gente;
  const Vestibulo(this.gente);
  int get practicando => gente.where((p) => p.practicando).length;
  /// Turnos de quien practica solo y deja mirar.
  List<EnLinea> get salasAbiertas => [for (final p in gente) if (p.sala != null && !p.esClase) p];

  /// Clases públicas de instructores.
  List<EnLinea> get clasesPublicas => [for (final p in gente) if (p.esClase) p];
}
