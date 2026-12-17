// Marcas que el controlador pone en sus tiras (idioma del avión,
// condiciones + approach, marcas propias) y en qué lugar de la tira van.

/// Lugar de una marca dentro de la sección derecha de la tira.
enum Lugar { arribaIzq, arribaDer, medioIzq, medioDer, abajoIzq, abajoDer }

/// Una marca de las tiras. Si está activa sale en todas las tiras de su tipo.
class MarcaTira {
  final String id;
  String texto; // solo las propias: hasta 5 letras
  bool activa;
  Lugar lugar;
  MarcaTira(this.id, {this.texto = '', this.activa = false, this.lugar = Lugar.arribaDer});

  bool get propia => id.startsWith('p');

  /// Opciones que muestra: dos para el idioma, una para las demás.
  List<String> get opciones => switch (id) {
        ConfigTiras.idioma => const ['EN', 'ES'],
        ConfigTiras.condiciones => const [ConfigTiras.textoCondiciones],
        _ => [texto.isEmpty ? '?' : texto],
      };

  Map<String, dynamic> aJson() => {'id': id, 'texto': texto, 'activa': activa, 'lugar': lugar.name};
}

class ConfigTiras {
  /// En las de aire el centro es del check con «LAND»: solo las esquinas.
  static const lugaresAire = [Lugar.arribaIzq, Lugar.arribaDer, Lugar.abajoIzq, Lugar.abajoDer];

  /// En las de tierra la sección derecha está libre: cualquier lugar.
  static const lugaresTierra = Lugar.values;

  static const idioma = 'idioma', condiciones = 'condiciones';
  static const textoCondiciones = 'C+APP';
  static const maxTexto = 5;

  final List<MarcaTira> aire = [], tierra = [];
  int _siguiente = 1;

  ConfigTiras() {
    restablecer();
  }

  static List<Lugar> lugares(bool deAire) => deAire ? lugaresAire : lugaresTierra;

  List<MarcaTira> de(bool deAire) => deAire ? aire : tierra;

  /// Marca activa que ocupa ese lugar, si hay.
  MarcaTira? enLugar(bool deAire, Lugar l) {
    for (final m in de(deAire)) {
      if (m.activa && m.lugar == l) return m;
    }
    return null;
  }

  Lugar? _libre(bool deAire) {
    for (final l in lugares(deAire)) {
      if (enLugar(deAire, l) == null) return l;
    }
    return null;
  }

  /// Enciende o apaga una marca. Al encenderla, si su lugar está ocupado toma
  /// uno libre; si no queda ninguno no se enciende y devuelve false.
  bool activar(bool deAire, MarcaTira m, bool si) {
    if (!si) {
      m.activa = false;
      return true;
    }
    if (m.activa) return true;
    if (enLugar(deAire, m.lugar) != null || !lugares(deAire).contains(m.lugar)) {
      final l = _libre(deAire);
      if (l == null) return false;
      m.lugar = l;
    }
    m.activa = true;
    return true;
  }

  /// Mueve una marca a otro lugar; si otra activa está ahí, cambian de lugar.
  void mover(bool deAire, MarcaTira m, Lugar l) {
    if (!lugares(deAire).contains(l)) return;
    final otra = enLugar(deAire, l);
    if (otra != null && otra != m) otra.lugar = m.lugar;
    m.lugar = l;
  }

  /// Agrega una marca propia nueva, encendida si hay lugar.
  MarcaTira agregarPropia(bool deAire) {
    final m = MarcaTira('p${_siguiente++}');
    de(deAire).add(m);
    activar(deAire, m, true);
    return m;
  }

  void quitar(bool deAire, MarcaTira m) {
    if (m.propia) de(deAire).remove(m);
  }

  static String limpiar(String t) {
    final s = t.trim().toUpperCase();
    return s.length > maxTexto ? s.substring(0, maxTexto) : s;
  }

  void restablecer() {
    aire
      ..clear()
      ..add(MarcaTira(idioma, activa: true, lugar: Lugar.arribaDer))
      ..add(MarcaTira(condiciones, lugar: Lugar.arribaIzq));
    tierra
      ..clear()
      ..add(MarcaTira(idioma, activa: true, lugar: Lugar.arribaDer));
  }

  Map<String, dynamic> aJson() => {
        'aire': [for (final m in aire) m.aJson()],
        'tierra': [for (final m in tierra) m.aJson()],
      };

  void deJson(Map<String, dynamic> j) {
    restablecer();
    for (final deAire in [true, false]) {
      final lista = j[deAire ? 'aire' : 'tierra'];
      if (lista is! List) continue;
      final marcas = de(deAire);
      for (final e in lista.whereType<Map>()) {
        final id = '${e['id']}';
        final lugar = Lugar.values.where((l) => l.name == e['lugar']).firstOrNull;
        if (lugar == null || !lugares(deAire).contains(lugar)) continue;
        var m = marcas.where((x) => x.id == id).firstOrNull;
        if (m == null) {
          if (!id.startsWith('p')) continue;
          m = MarcaTira(id, texto: limpiar('${e['texto'] ?? ''}'));
          marcas.add(m);
          final n = int.tryParse(id.substring(1)) ?? 0;
          if (n >= _siguiente) _siguiente = n + 1;
        }
        m.lugar = lugar;
        m.activa = false;
        if (e['activa'] == true) activar(deAire, m, true);
      }
    }
  }
}
