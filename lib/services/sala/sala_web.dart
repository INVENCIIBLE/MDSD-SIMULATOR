// Puente con web/sala.js (PeerJS: WebRTC con datos y voz).

import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';

import 'sala_tipos.dart';

JSObject? get _sala {
  final s = globalContext['salaMdsd'];
  return s.isA<JSObject>() ? s as JSObject : null;
}

bool get salaDisponible => _sala != null && globalContext['Peer'] != null;

Future<String?> _promesa(String metodo, String codigo, String? micId, String nombre, [String? rol]) async {
  final s = _sala;
  if (s == null) return 'No cargó la conexión (sala.js).';
  try {
    final p = s.callMethodVarArgs<JSPromise<JSAny?>>(metodo.toJS, [codigo.toJS, micId?.toJS, nombre.toJS, rol?.toJS]);
    await p.toDart;
    return null;
  } catch (e) {
    final t = '$e';
    if (t.contains('ocupado')) return 'ocupado';
    if (t.contains('sin-sala')) return 'No hay ninguna sala con ese código. Revise el código o pídale al instructor que la abra.';
    if (t.contains('browser-incompatible')) return 'Este navegador no permite la conexión. Use Chrome o Edge.';
    if (t.contains('network') || t.contains('server-error') || t.contains('socket')) return 'No se pudo llegar al servidor de conexión. Revise el internet.';
    return 'No se pudo conectar ($t).';
  }
}

/// [anfitrion]: la sala es de quien practica solo; los que entran solo miran.
Future<String?> salaCrear(String codigo, {String? micId, String nombre = '', bool anfitrion = false}) =>
    _promesa('crear', codigo, micId, nombre, anfitrion ? 'anfitrion' : null);
Future<String?> salaUnir(String codigo, {String? micId, String nombre = '', String rol = 'estudiante'}) => _promesa('unir', codigo, micId, nombre, rol);

bool salaEnviar(String texto) {
  final s = _sala;
  if (s == null) return false;
  final r = s.callMethod<JSAny?>('enviar'.toJS, texto.toJS);
  return r.isA<JSBoolean>() && (r as JSBoolean).toDart;
}

void salaSilenciar(bool si) => _sala?.callMethod<JSAny?>('silenciar'.toJS, si.toJS);
void salaVolumen(double v) => _sala?.callMethod<JSAny?>('volumen'.toJS, v.toJS);
void salaCerrar() => _sala?.callMethod<JSAny?>('cerrar'.toJS);

void salaEscuchar({AlEstadoSala? alEstado, AlMensajeSala? alMensaje}) {
  final s = _sala;
  if (s == null) return;
  s['alEstado'] = alEstado == null ? null : ((JSString e, JSString d) => alEstado(e.toDart, d.toDart)).toJS;
  s['alMensaje'] = alMensaje == null ? null : ((JSString t) => alMensaje(t.toDart)).toJS;
}

/// Estado de la voz para el panel de diagnóstico.
Map<String, dynamic>? salaDiagnostico() {
  final s = _sala;
  if (s == null) return null;
  try {
    final r = s.callMethod<JSAny?>('diagnostico'.toJS);
    if (!r.isA<JSString>()) return null;
    return jsonDecode((r as JSString).toDart) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}

void salaReintentarVoz() => _sala?.callMethod<JSAny?>('reintentarVoz'.toJS);
void salaActivarSonido() => _sala?.callMethod<JSAny?>('activarSonido'.toJS);

// ------------------------------------------------------------- vestíbulo

JSObject? get _vestibulo {
  final v = globalContext['vestibuloMdsd'];
  return v.isA<JSObject>() ? v as JSObject : null;
}

/// Quiénes tienen el simulador abierto ahora (se actualiza sola).
final ValueNotifier<Vestibulo> vestibulo = ValueNotifier(const Vestibulo([]));

/// Se conecta al vestíbulo (una vez, al abrir la página).
void vestibuloIniciar() {
  final v = _vestibulo;
  if (v == null || globalContext['Peer'] == null) return;
  v['alLista'] = ((JSString t) {
    try {
      final l = jsonDecode(t.toDart) as List;
      vestibulo.value = Vestibulo([for (final p in l) EnLinea.deJson(Map<String, dynamic>.from(p as Map))]);
    } catch (_) {}
  }).toJS;
  v.callMethod<JSAny?>('iniciar'.toJS);
}

/// Mi estado en el vestíbulo: 'menu', 'practicando', 'instructor' o 'mirando'.
/// [sala] solo se publica si [espectadores] es true.
void vestibuloEstado(String estado, {String nombre = '', String? sala, bool espectadores = false, bool libre = false, String pista = ''}) {
  _vestibulo?.callMethod<JSAny?>(
    'estado'.toJS,
    jsonEncode({'estado': estado, 'nombre': nombre, 'sala': sala, 'espectadores': espectadores && sala != null, 'libre': libre, 'pista': pista}).toJS,
  );
}

/// Recarga la página para tomar la versión publicada.
void recargarPagina() {
  final l = globalContext['location'];
  if (l.isA<JSObject>()) (l as JSObject).callMethod<JSAny?>('reload'.toJS);
}
