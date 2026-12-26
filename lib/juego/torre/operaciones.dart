// Radio de Operaciones: da la posición (gate) de los vuelos.
//
// Con un servidor configurado contesta Claude Haiku (el servidor guarda la
// clave; ver servidor/operaciones). Sin servidor, o si falla, contesta un modo
// de respaldo con respuestas fijas.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'fraseologia.dart';
import 'mdsd_datos.dart';
import 'motor_torre.dart';

/// Dirección del servidor de Operaciones para todos los que abran la página.
/// Vacía = solo modo de respaldo (cada quien puede poner la suya en el menú).
const String servidorOperacionesPorDefecto = 'https://operaciones-mdsd.nicejake2025.workers.dev';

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
  final String? vuelo; // vuelo del que se dio la posición
  final bool confirma; // Operaciones pide confirmar cuál de varios vuelos
  const RespuestaOps(this.texto, this.hablado, {this.deHaiku = false, this.vuelo, this.confirma = false});
}

class Operaciones {
  String servidor;
  final List<Map<String, String>> historial = [];
  String ultimoFallo = '';
  final http.Client? cliente; // para pruebas
  Operaciones({this.servidor = servidorOperacionesPorDefecto, this.cliente});

  Future<http.Response> _post(String ruta, Map<String, dynamic> cuerpo, Duration limite) {
    final base = servidor.trim().replaceAll(RegExp(r'/+$'), '');
    final enviar = cliente?.post ?? http.post;
    return enviar(Uri.parse('$base$ruta'), headers: const {'content-type': 'application/json'}, body: jsonEncode(cuerpo)).timeout(limite);
  }

  // ------------------------------------------------ intérprete de voz

  /// Aviones a los que se les puede hablar ahora, con su estado.
  static List<Map<String, String>> avionesPara(MotorTorre m) => [
        for (final id in m.activos)
          {'id': id, 'nombre': indicativoEscrito(id), 'estado': m.descripcionFase(m.avion(id)!)},
        // Tránsitos VFR: el indicativo se escribe como en la lista
        // («November 130 Charlie Romeo», «Hotel India 1099»).
        for (final v in m.vfr)
          if (!v.fuera && v.fase != FaseVfr.entrando) {'id': v.id, 'nombre': v.nombre, 'estado': m.descripcionVfrDe(v)},
      ];

  /// Le pide a Haiku la frase que el controlador quiso decir cuando el
  /// reconocedor de voz la escribió mal. Devuelve null si no hay servidor,
  /// si falla o si Haiku no está seguro.
  Future<String?> interpretarVoz(String oido, {required List<Map<String, String>> aviones, String pista = '18'}) async {
    if (!conHaiku || oido.trim().isEmpty) return null;
    try {
      final resp = await _post(
        '/interpretar',
        {
          'oido': oido.trim(),
          'aviones': aviones,
          'pista': pista,
          'calles': const ['alfa', 'charlie', 'delta', 'foxtrot', 'rampa'],
          'posiciones': [for (final p in [...mdsdPuestosTerminal, ...mdsdPuestosCarga]) posicionHablada(p)],
        },
        const Duration(seconds: 6),
      );
      if (resp.statusCode != 200) {
        ultimoFallo = 'intérprete ${resp.statusCode}';
        return null;
      }
      final t = '${(jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>)['texto'] ?? ''}'.trim();
      ultimoFallo = '';
      return t.isEmpty || normalizar(t) == normalizar(oido) ? null : t;
    } catch (e) {
      ultimoFallo = '$e';
      return null;
    }
  }

  /// Le pide a Haiku que lea la autorización ATC que dijo el estudiante
  /// (ejercicio de autorizaciones). Devuelve qué partes dijo bien, o null si
  /// no hay servidor o falla.
  Future<Map<String, bool>?> revisarAutorizacion(String oido, {required Map<String, String> esperado, required bool ingles}) async {
    if (!conHaiku || oido.trim().isEmpty) return null;
    try {
      final resp = await _post('/autorizacion', {'oido': oido.trim(), 'idioma': ingles ? 'en' : 'es', 'esperado': esperado}, const Duration(seconds: 8));
      if (resp.statusCode != 200) {
        ultimoFallo = 'autorización ${resp.statusCode}';
        return null;
      }
      final partes = (jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>)['partes'];
      if (partes is! Map) return null;
      ultimoFallo = '';
      return {for (final e in partes.entries) '${e.key}': e.value == true};
    } catch (e) {
      ultimoFallo = '$e';
      return null;
    }
  }

  /// Le pide a Haiku que revise por partes lo que dijo el estudiante en un
  /// ejercicio (reautorizaciones, cambio de pista). [partes]: clave → lo
  /// esperado. Con [escrito], lo escribió en una casilla (no pasó por el
  /// micrófono). Devuelve qué partes dijo, o null si no hay servidor o falla.
  Future<Map<String, bool>?> revisarPartes(String oido, {required String ejercicio, required Map<String, String> partes, bool ingles = false, String correcta = '', bool escrito = false}) async {
    if (!conHaiku || oido.trim().isEmpty || partes.isEmpty) return null;
    try {
      final resp = await _post('/revisar', {'oido': oido.trim(), 'idioma': ingles ? 'en' : 'es', 'ejercicio': ejercicio, if (escrito) 'escrito': true, if (correcta.isNotEmpty) 'correcta': correcta, 'partes': partes}, const Duration(seconds: 8));
      if (resp.statusCode != 200) {
        ultimoFallo = 'revisar ${resp.statusCode}';
        return null;
      }
      final r = (jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>)['partes'];
      if (r is! Map) return null;
      ultimoFallo = '';
      return {for (final e in r.entries) '${e.key}': e.value == true};
    } catch (e) {
      ultimoFallo = '$e';
      return null;
    }
  }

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
    // Si se entiende qué vuelo es, la respuesta es fija y corta («Torre,
    // Dominican 754, posición L-5»); Haiku queda para lo demás.
    var r = respaldo(texto, m);
    if (r.vuelo == null && !r.confirma && conHaiku) {
      try {
        r = await _haiku(texto, m);
        ultimoFallo = '';
      } catch (e) {
        ultimoFallo = '$e';
      }
    }
    // Desde que Operaciones la da, la posición se ve en la tirilla.
    final v = r.vuelo ?? _vueloEn(r.texto, m);
    if (v != null) m.revelarPuesto(v);
    historial
      ..add({'de': 'torre', 'texto': texto})
      ..add({'de': 'operaciones', 'texto': r.texto});
    while (historial.length > 8) {
      historial.removeAt(0);
    }
    return r;
  }

  Future<RespuestaOps> _haiku(String texto, MotorTorre m) async {
    final resp = await _post(
      '',
      {
        'mensaje': texto,
        'historial': historial,
        'vuelos': [for (final v in vuelos(m)) v.aJson()],
        'hora': m.horaTexto,
        'pista': m.enUso.nombre,
      },
      const Duration(seconds: 10),
    );
    final j = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    final t = '${j['texto'] ?? ''}'.trim();
    if (resp.statusCode != 200 || t.isEmpty) throw 'servidor ${resp.statusCode} ${j['error'] ?? ''}';
    return RespuestaOps(t, t, deHaiku: true);
  }

  /// Vuelo nombrado (con su número) en un texto, si lo hay.
  static String? _vueloEn(String texto, MotorTorre m) {
    final o = interpretar(texto, vuelos(m).map((v) => v.id));
    return o.indicativo != null && RegExp(r'\d').hasMatch(o.normalizado) ? o.indicativo : null;
  }

  /// Respuestas fijas: saludo, posición de un vuelo, cierre.
  static RespuestaOps respaldo(String texto, MotorTorre m) {
    final todos = vuelos(m);
    final o = interpretar(texto, todos.map((v) => v.id));
    final t = ' ${o.normalizado} ';
    bool hay(String p) => t.contains(' $p ');
    // Sin número no hay vuelo: «Torre Américas» no es American.
    var id = o.indicativo != null && RegExp(r'\d').hasMatch(o.normalizado) ? o.indicativo : null;
    List<String> dudas = const [];
    if (id == null) {
      // El micrófono escribió mal el número («dos nuevases dos»): si la
      // aerolínea tiene varios vuelos, se desempata por las cifras oídas y,
      // si aun así no se sabe cuál, Operaciones pide confirmarlo.
      dudas = _candidatos(o.normalizado, todos.map((v) => v.id).toList());
      if (dudas.length == 1) id = dudas.first;
    }
    if (dudas.length > 1) {
      final nombres = [for (final d in dudas) indicativoEscrito(d)];
      final hablados = [for (final d in dudas) indicativoHablado(d)];
      String lista(List<String> l) => '${l.sublist(0, l.length - 1).join(', ')} o ${l.last}';
      return RespuestaOps(
        'Torre, Operaciones, confirme el vuelo: ¿${lista(nombres)}?',
        'Torre, Operaciones, confirme el vuelo: ${lista(hablados)}.',
        confirma: true,
      );
    }
    if (id != null) {
      final v = todos.firstWhere((x) => x.id == id);
      if (v.posicion.isEmpty) {
        // Clase con instructor: todavía no le ha dado puesto a esa llegada.
        return RespuestaOps(
          'Torre, ${indicativoEscrito(v.id)}, aún no tiene posición asignada.',
          'Torre, ${indicativoHablado(v.id)}, aún no tiene posición asignada.',
          vuelo: v.id,
        );
      }
      return RespuestaOps(
        'Torre, ${indicativoEscrito(v.id)}, posición ${posicionEscrita(v.posicion)}.',
        'Torre, ${indicativoHablado(v.id)}, posición ${posicionHablada(v.posicion)}.',
        vuelo: v.id,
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

  /// Vuelos de la aerolínea nombrada en [t] (ya normalizado) que cuadran con
  /// las cifras oídas tras su nombre: el número empieza por el primer grupo
  /// de cifras y, si se oyó más de uno, termina por el último. Solo cuando
  /// esa aerolínea tiene más de un vuelo; si no cuadra ninguno, todos. Sin
  /// cifras tras el nombre, nada.
  static List<String> _candidatos(String t, List<String> ids) {
    final p = t.split(' ');
    for (final al in aerolineas) {
      final suyos = ids.where((x) => x.startsWith(al.codigo)).toList();
      if (suyos.length < 2) continue;
      for (final alias in al.alias) {
        final partes = alias.split(' ');
        for (var i = 0; i + partes.length <= p.length; i++) {
          var ok = true;
          for (var k = 0; k < partes.length; k++) {
            if (p[i + k] != partes[k]) ok = false;
          }
          if (!ok) continue;
          final grupos = [
            for (var j = i + partes.length; j < min(p.length, i + partes.length + 5); j++)
              if (RegExp(r'^\d+$').hasMatch(p[j])) p[j],
          ];
          if (grupos.isEmpty) continue; // «Torre Américas», «calle delta»: sin número no es un vuelo
          final n = [for (final x in suyos) x.substring(al.codigo.length)];
          var c = [for (var k = 0; k < suyos.length; k++) if (n[k].startsWith(grupos.first)) suyos[k]];
          if (grupos.length > 1) {
            final fin = [for (final x in c) if (x.endsWith(grupos.last)) x];
            if (fin.isNotEmpty) c = fin;
          }
          return c.isEmpty ? suyos : c;
        }
      }
    }
    return const [];
  }
}
