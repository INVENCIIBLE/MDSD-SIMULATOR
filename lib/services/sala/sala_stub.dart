// Sin navegador no hay conexión directa.

import 'package:flutter/foundation.dart';

import 'sala_tipos.dart';

bool get salaDisponible => false;

Future<String?> salaCrear(String codigo, {String? micId, String nombre = '', bool anfitrion = false}) async => 'Solo funciona en el navegador.';
Future<String?> salaUnir(String codigo, {String? micId, String nombre = '', String rol = 'estudiante'}) async => 'Solo funciona en el navegador.';
bool salaEnviar(String texto) => false;
void salaSilenciar(bool si) {}
void salaVolumen(double v) {}
void salaCerrar() {}
void salaEscuchar({AlEstadoSala? alEstado, AlMensajeSala? alMensaje}) {}

/// Estado de la voz para el panel de diagnóstico (null sin navegador).
Map<String, dynamic>? salaDiagnostico() => null;
void salaReintentarVoz() {}
void salaActivarSonido() {}

final ValueNotifier<Vestibulo> vestibulo = ValueNotifier(const Vestibulo([]));
void vestibuloIniciar() {}
void vestibuloEstado(String estado, {String nombre = '', String? sala, bool espectadores = false, bool libre = false, String pista = ''}) {}

/// Recarga la página para tomar la versión publicada (solo en el navegador).
void recargarPagina() {}
