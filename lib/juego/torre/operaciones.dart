// Radio de Operaciones: da la posición (gate) de los vuelos.
//
// Con un servidor configurado contesta Claude Haiku (el servidor guarda la
// clave; ver servidor/operaciones). Sin servidor, o si falla, contesta un modo
// de respaldo con respuestas fijas.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'fraseologia.dart';
import 'motor_torre.dart';

/// Dirección del servidor de Operaciones para todos los que abran la página.
/// Vacía = solo modo de respaldo (cada quien puede poner la suya en el menú).
const String servidorOperacionesPorDefecto = '';

class VueloOps {
  final String id, tipo, posicion, aeronave, ruta, estado;
  const VueloOps(this.id, this.tipo, this.posicion, this.aeronave, this.ruta, this.estado);
  Map<String, String> aJson() => {
        'id': id,
        'nombre': indicativoEscrito(id),
        'tipo': tipo,
        'posicion': posicionEscrita(posicion),
        'aeronave': aeronave,
        'ruta': ruta,
        'estado': estado,
      };
}

class RespuestaOps {
  final String texto; // lo que se muestra
  final String hablado; // lo que se lee
  final bool deHaiku;
  const RespuestaOps(this.texto, this.hablado, {this.deHaiku = false});
}

class Operaciones {
  String servidor;
  final List<Map<String, String>> historial = [];
  String ultimoFallo = '';
  Operaciones({this.servidor = servidorOperacionesPorDefecto});

  bool get conHaiku => servidor.trim().startsWith('https://') || servidor.trim().startsWith('http://localhost');

  /// Vuelos que Operaciones conoce: las tiras del turno y los que hay en tierra.
  static List<VueloOps> vuelos(MotorTorre m) {
    final r = <String, VueloOps>{};
    for (final t in m.tiras) {
      final a = m.avion(t.id);
      r[t.id] = VueloOps(t.id, t.esLlegada ? 'llegada' : 'salida', t.puesto, t.tipo, '${t.origen}-${t.destino}', a == null ? 'programado' : m.descripcionFase(a));
    }
    for (final a in m.aviones) {
      if (a.fuera || r.containsKey(a.id)) continue;
      r[a.id] = VueloOps(a.id, a.residente ? 'estacionado' : (a.esLlegada ? 'llegada' : 'salida'), a.puesto, '', '', m.descripcionFase(a));
    }
    return r.values.toList();
  }

  Future<RespuestaOps> responder(String texto, MotorTorre m) async {
    RespuestaOps r;
    try {
      r = conHaiku ? await _haiku(texto, m) : respaldo(texto, m);
      if (conHaiku) ultimoFallo = '';
    } catch (e) {
      ultimoFallo = '$e';
      r = respaldo(texto, m);
    }
    historial
      ..add({'de': 'torre', 'texto': texto})
      ..add({'de': 'operaciones', 'texto': r.texto});
    while (historial.length > 8) {
      historial.removeAt(0);
    }
    return r;
  }

  Future<RespuestaOps> _haiku(String texto, MotorTorre m) async {
    final resp = await http
        .post(
          Uri.parse(servidor.trim()),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({
            'mensaje': texto,
            'historial': historial,
            'vuelos': [for (final v in vuelos(m)) v.aJson()],
            'hora': m.horaTexto,
            'pista': m.enUso.nombre,
          }),
        )
        .timeout(const Duration(seconds: 10));
    final j = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    final t = '${j['texto'] ?? ''}'.trim();
    if (resp.statusCode != 200 || t.isEmpty) throw 'servidor ${resp.statusCode} ${j['error'] ?? ''}';
    return RespuestaOps(t, t, deHaiku: true);
  }

  /// Respuestas fijas: saludo, posición de un vuelo, cierre.
  static RespuestaOps respaldo(String texto, MotorTorre m) {
    final todos = vuelos(m);
    final o = interpretar(texto, todos.map((v) => v.id));
    final t = ' ${o.normalizado} ';
    bool hay(String p) => t.contains(' $p ');
    // Sin número no hay vuelo: «Torre Américas» no es American.
    if (o.indicativo != null && RegExp(r'\d').hasMatch(o.normalizado)) {
      final v = todos.firstWhere((x) => x.id == o.indicativo);
      final que = v.tipo == 'llegada' ? ', llegada' : (v.tipo == 'salida' ? ', salida' : '');
      return RespuestaOps(
        'Torre, Operaciones: ${indicativoEscrito(v.id)}$que, posición ${posicionEscrita(v.posicion)}.',
        'Torre, Operaciones: ${indicativoHablado(v.id)}$que, posición ${posicionHablada(v.posicion)}.',
      );
    }
    if (hay('gracias') || hay('recibido') || hay('copiado') || hay('enterado')) {
      const s = 'Operaciones, recibido.';
      return const RespuestaOps(s, s);
    }
    if (hay('posicion') || hay('puerta') || hay('gate') || hay('estacionamiento') || RegExp(r'\d').hasMatch(t)) {
      const s = 'Operaciones no tiene ese vuelo, confirme el número.';
      return const RespuestaOps(s, s);
    }
    const s = 'Torre Américas, Operaciones, adelante.';
    return const RespuestaOps(s, s);
  }
}
