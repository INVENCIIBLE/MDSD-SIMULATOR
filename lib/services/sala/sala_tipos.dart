// Tipos comunes de la conexión de la clase.

/// cerrado, conectando, esperando (instructor sin estudiante), conectado,
/// reconectando.
typedef AlEstadoSala = void Function(String estado, String detalle);
typedef AlMensajeSala = void Function(String texto);
