// Ejercicio «Planes de vuelo visuales» (pedido de wellington, 2026-12-26): un
// piloto VFR llama y da su plan por la radio; el estudiante lo escribe en una
// Planning Window vacía. Dos modos: solo crear las tiras, o además controlar
// en el mapa dos aviones que vienen de frente y darles información de tránsito.
// Y un modo libre (2026-12-28): nadie llama, se crean planes al gusto.
//
// Todos los que llaman con un plan salen de Las Américas hacia El Higüero,
// Santiago, La Romana o Punta Cana (wellington, 2026-12-28).
//
// Reglas de wellington para las casillas: ORIG FPL (ya viene), FR V, FT G, WTC
// L, TAS N0150 siempre, RFL la altitud en tres cifras (1500 pies = 015), ADEP
// y ADES las cuatro letras, ROUTE desde CDO, y en OTHER INFORMATION el capitán,
// P/personas (si no dice «más…», va solo: P/1) y F/horas. El SSR (12xx) lo pone el sistema cuando el plan está
// completo.

import 'dart:math';

import 'fraseologia.dart' show distanciaPalabras, palabrasConCifras;
import 'motor_torre.dart';
import 'reautorizaciones.dart' show RevisionPartes;

/// Un aeropuerto de donde salen o adonde van los VFR.
class LugarVfr {
  final String nombre; // como se dice
  final String icao;
  final double lado; // -1 oeste de la estación, +1 este, 0 Las Américas
  final String ruta; // ROUTE para ir allí
  const LugarVfr(this.nombre, this.icao, this.lado, this.ruta);
}

const LugarVfr lasAmericas = LugarVfr('Las Américas', 'MDSD', 0, 'CDO');

const List<LugarVfr> destinosVfr = [
  LugarVfr('El Higüero', 'MDJB', -1, 'CDO DHG'),
  LugarVfr('Santiago', 'MDST', -1, 'CDO SGO'),
  LugarVfr('La Romana', 'MDLR', 1, 'CDO LRN'),
  LugarVfr('Punta Cana', 'MDPC', 1, 'CDO LRN PNA'),
];

/// Pasajeros que caben además del capitán (también puede ir él solo).
const Map<String, int> _pasajeros = {'B407': 5, 'R66': 4, 'R44': 3, 'C172': 3, 'CH2T': 1, 'PA32': 5, 'SR22': 3, 'C182': 3, 'C208': 5};

const List<String> _nombres = ['Juan', 'José', 'Rafael', 'Luis', 'Carlos', 'Miguel', 'Ramón', 'Francisco', 'Pedro', 'Manuel', 'Julio', 'Víctor', 'Ángel', 'Héctor', 'Domingo'];
const List<String> _apellidos = [
  'Rodríguez', 'Peña', 'Martínez', 'Santana', 'De la Cruz', 'Almonte', 'Polanco', 'Castillo', 'Jiménez', 'Rosario', 'Encarnación', 'Guzmán', 'Mejía', 'Paulino', 'Tavárez', 'Báez', //
];

class PlanVfr {
  final String id, nombre, habladoId; // HI1097, Hotel India 1097, Hotel India uno cero…
  final TipoVfr tipo;
  final LugarVfr desde, hacia;
  final int altitud, pasajeros, horas;
  final String capitan;
  final int forma; // cómo lo dice el piloto
  final String ssr; // se asigna al completar el plan

  const PlanVfr({
    required this.id,
    required this.nombre,
    required this.habladoId,
    required this.tipo,
    required this.desde,
    required this.hacia,
    required this.altitud,
    required this.pasajeros,
    required this.horas,
    required this.capitan,
    required this.forma,
    required this.ssr,
  });

  /// Personas a bordo: los pasajeros y el capitán.
  int get personas => pasajeros + 1;
  String get adep => desde.icao;
  String get ades => hacia.icao;
  String get rfl => (altitud ~/ 100).toString().padLeft(3, '0');
  String get ruta => hacia.ruta;
  String get otra => 'CAP ${_sinTildes(capitan)} P/$personas F/$horas';

  bool get desdeOeste => desde.lado < 0;

  /// «más 3 personas»; vacío si el capitán va solo. Al hablar, el número va en
  /// letras y «personas» detrás, para que no se pierda al final de la frase.
  String mas({bool hablado = false}) {
    if (pasajeros == 0) return '';
    const letras = ['', 'una', 'dos', 'tres', 'cuatro', 'cinco'];
    return 'más ${hablado ? letras[pasajeros] : pasajeros} ${pasajeros == 1 ? 'persona' : 'personas'}';
  }

  String _frase(String quien, {bool hablado = false}) {
    final con = pasajeros == 0 ? '' : ', ${mas(hablado: hablado)}';
    final hs = horas == 1 ? 'una hora' : '$horas horas';
    final v = 'somos un ${tipo.hablado}';
    final ruta = 'de ${desde.nombre} a ${hacia.nombre}';
    return switch (forma) {
      0 => 'Torre, $quien, $v $ruta, $altitud pies, capitán $capitan$con, con $hs de combustible.',
      1 => 'Torre Américas, $quien, $v $ruta, $altitud pies, capitán $capitan$con, $hs en el combustible.',
      _ => 'Torre, buenas, $quien, $v $ruta, manteniendo $altitud pies, al mando el capitán $capitan$con, autonomía $hs.',
    };
  }

  /// La llamada del piloto (texto, hablado).
  (String, String) get llamada => (_frase(nombre), _frase(habladoId, hablado: true));

  /// Lo que va bien en cada casilla.
  String valor(CasillaVfr c) => switch (c) {
        CasillaVfr.callsign => id,
        CasillaVfr.fr => 'V',
        CasillaVfr.ft => 'G',
        CasillaVfr.type => tipo.codigo,
        CasillaVfr.wtc => 'L',
        CasillaVfr.adep => adep,
        CasillaVfr.ades => ades,
        CasillaVfr.tas => 'N0150',
        CasillaVfr.rfl => rfl,
        CasillaVfr.ruta => ruta,
        CasillaVfr.otra => otra,
      };
}

/// Casillas que se llenan, en el orden de la ventana.
enum CasillaVfr { callsign, fr, ft, type, wtc, adep, ades, tas, rfl, ruta, otra }

/// Lo que se revisa: cada casilla, y OTHER INFORMATION por partes.
enum ParteVfr {
  callsign('CALLSIGN', CasillaVfr.callsign),
  fr('FR', CasillaVfr.fr),
  ft('FT', CasillaVfr.ft),
  type('TYPE', CasillaVfr.type),
  wtc('WTC', CasillaVfr.wtc),
  adep('ADEP', CasillaVfr.adep),
  ades('ADES', CasillaVfr.ades),
  tas('TAS', CasillaVfr.tas),
  rfl('RFL', CasillaVfr.rfl),
  ruta('ROUTE', CasillaVfr.ruta),
  capitan('OTHER: capitán', CasillaVfr.otra),
  personas('OTHER: personas', CasillaVfr.otra),
  combustible('OTHER: combustible', CasillaVfr.otra);

  final String nombre;
  final CasillaVfr casilla;
  const ParteVfr(this.nombre, this.casilla);
}

/// Las que Haiku puede dar por buenas: lo demás tiene una sola forma.
const Set<ParteVfr> partesHaikuVfr = {ParteVfr.capitan};

String _sinTildes(String s) {
  const de = 'ÁÉÍÓÚÜÑ', a = 'AEIOUUN';
  var r = s.toUpperCase();
  for (var i = 0; i < de.length; i++) {
    r = r.replaceAll(de[i], a[i]);
  }
  return r;
}

/// Como suena, para no contar «Jimenes» o «Baes» como error: el nombre se oye,
/// no se ve escrito.
String _comoSuena(String palabra) {
  var s = _sinTildes(palabra).replaceAll(RegExp(r'[^A-Z]'), '');
  s = s
      .replaceAll('QU', 'K')
      .replaceAll('LL', 'Y')
      .replaceAll(RegExp(r'C(?=[EI])'), 'S')
      .replaceAll(RegExp(r'G(?=[EI])'), 'J')
      .replaceAll(RegExp(r'[ZX]'), 'S')
      .replaceAll('V', 'B')
      .replaceAll('C', 'K')
      .replaceAll('H', '');
  return s.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);
}

/// ¿Están todas las palabras de [nombre] en [texto]? Con una letra de
/// diferencia en las de cinco letras o más, y juntas o separadas.
bool contieneNombre(String texto, String nombre) {
  final t = [for (final x in texto.split(RegExp(r'[\s/.,;:()-]+'))) _comoSuena(x)].where((x) => x.isNotEmpty).toList();
  final n = [for (final x in nombre.split(' ')) _comoSuena(x)].where((x) => x.isNotEmpty).toList();
  if (t.join().contains(n.join())) return true;
  return n.every((x) => t.any((y) => x == y || (x.length >= 5 && distanciaPalabras(x, y, 1) <= 1)));
}

String _limpio(String s) => _sinTildes(s).split(RegExp(r'\s+')).where((x) => x.isNotEmpty).join(' ');

/// «P/5», «P / 05»… El único número que hay con esa letra, o null.
int? _dato(String otra, String letra) {
  final l = RegExp('(?<![A-Z0-9])$letra\\s*/\\s*(\\d+)').allMatches(_sinTildes(otra)).toList();
  return l.length == 1 ? int.parse(l.single[1]!) : null;
}

/// Revisa lo escrito contra el plan que dio el piloto. Los motivos dicen la
/// regla, no la respuesta.
RevisionPartes<ParteVfr> revisarPlanVfr(PlanVfr p, Map<CasillaVfr, String> escrito) {
  String e(CasillaVfr c) => _limpio(escrito[c] ?? '');
  final otra = e(CasillaVfr.otra);
  final personas = _dato(otra, 'P'), horas = _dato(otra, 'F');

  final partes = <ParteVfr, bool>{
    ParteVfr.callsign: e(CasillaVfr.callsign).replaceAll(RegExp(r'[\s-]'), '') == p.id,
    ParteVfr.fr: e(CasillaVfr.fr) == 'V',
    ParteVfr.ft: e(CasillaVfr.ft) == 'G',
    ParteVfr.type: e(CasillaVfr.type) == p.tipo.codigo,
    ParteVfr.wtc: e(CasillaVfr.wtc) == 'L',
    ParteVfr.adep: e(CasillaVfr.adep) == p.adep,
    ParteVfr.ades: e(CasillaVfr.ades) == p.ades,
    ParteVfr.tas: e(CasillaVfr.tas) == 'N0150',
    ParteVfr.rfl: e(CasillaVfr.rfl) == p.rfl,
    ParteVfr.ruta: e(CasillaVfr.ruta) == p.ruta,
    ParteVfr.capitan: contieneNombre(otra, p.capitan),
    ParteVfr.personas: personas == p.personas,
    ParteVfr.combustible: horas == p.horas,
  };
  String motivo(ParteVfr k) {
    if (k.casilla != CasillaVfr.otra && e(k.casilla).isEmpty) return 'está vacía';
    return switch (k) {
      ParteVfr.callsign => 'no es la matrícula que dijo el piloto',
      ParteVfr.fr => 'el vuelo es visual: V',
      ParteVfr.ft => 'es aviación general: G',
      ParteVfr.type => 'no es el designador del tipo que dijo el piloto',
      ParteVfr.wtc => 'estas aeronaves son ligeras: L',
      ParteVfr.adep => 'van las cuatro letras del aeropuerto de salida',
      ParteVfr.ades => 'van las cuatro letras del aeropuerto de destino',
      ParteVfr.tas => 'el TopSky solo reconoce N0150',
      ParteVfr.rfl => 'es la altitud que dijo el piloto en tres cifras (1000 pies = 010)',
      ParteVfr.ruta => 'empieza en CDO y sigue con los designadores por donde pasa hasta el destino',
      ParteVfr.capitan => 'falta el nombre y el apellido del capitán, o no son los que dijo',
      ParteVfr.personas when personas == null => 'van con P/ y el total de personas, con el capitán',
      ParteVfr.personas when p.pasajeros == 0 => 'el piloto solo dio el nombre del capitán: va él solo',
      ParteVfr.personas when personas == p.pasajeros => '«${p.mas()}» no cuenta al capitán',
      ParteVfr.personas => 'el piloto dijo «${p.mas()}», además del capitán',
      ParteVfr.combustible => 'va con F/ y las horas de combustible',
    };
  }

  return RevisionPartes(partes, {for (final x in partes.entries) if (!x.value) x.key: motivo(x.key)});
}

/// Revisa un plan del modo libre: no hay una llamada con que compararlo, solo
/// que estén todos los elementos y con su forma. [usados]: los CALLSIGN que ya
/// tienen plan.
RevisionPartes<ParteVfr> revisarPlanLibre(Map<CasillaVfr, String> escrito, {Set<String> usados = const {}}) {
  String e(CasillaVfr c) => _limpio(escrito[c] ?? '');
  bool forma(CasillaVfr c, String patron) => RegExp('^(?:$patron)\$').hasMatch(e(c));
  final id = e(CasillaVfr.callsign), otra = e(CasillaVfr.otra);
  // El capitán: dos palabras que no sean las abreviaturas ni P/ y F/.
  final nombres = otra
      .replaceAll(RegExp(r'(?<![A-Z0-9])[PF]\s*/\s*\d+\s*[A-Z]*'), ' ')
      .split(RegExp(r'[^A-Z]+'))
      .where((x) => x.length > 1 && !const {'CAP', 'CAPT', 'CAPITAN', 'PIC', 'PILOTO', 'HELIPUERTO'}.contains(x));
  final partes = <ParteVfr, bool>{
    ParteVfr.callsign: forma(CasillaVfr.callsign, r'[A-Z0-9-]{2,8}') && !usados.contains(id),
    ParteVfr.fr: forma(CasillaVfr.fr, '[VIYZ]'),
    ParteVfr.ft: forma(CasillaVfr.ft, '[GSNMX]'),
    ParteVfr.type: forma(CasillaVfr.type, r'[A-Z][A-Z0-9]{1,3}'),
    ParteVfr.wtc: forma(CasillaVfr.wtc, '[LMHJ]'),
    ParteVfr.adep: forma(CasillaVfr.adep, '[A-Z]{4}'),
    ParteVfr.ades: forma(CasillaVfr.ades, '[A-Z]{4}'),
    ParteVfr.tas: forma(CasillaVfr.tas, r'N\d{4}'),
    ParteVfr.rfl: forma(CasillaVfr.rfl, r'\d{3}'),
    ParteVfr.ruta: e(CasillaVfr.ruta).isNotEmpty,
    ParteVfr.capitan: nombres.length >= 2,
    ParteVfr.personas: (_dato(otra, 'P') ?? 0) > 0,
    ParteVfr.combustible: (_dato(otra, 'F') ?? 0) > 0,
  };
  String motivo(ParteVfr k) {
    if (k.casilla != CasillaVfr.otra && e(k.casilla).isEmpty) return 'está vacía';
    return switch (k) {
      ParteVfr.callsign => usados.contains(id) ? 'ya hay un plan creado con ese distintivo' : 'son letras y números, sin espacios',
      ParteVfr.fr => 'V para visual (o I, Y, Z)',
      ParteVfr.ft => 'G para aviación general (o S, N, M, X)',
      ParteVfr.type => 'es el designador del tipo, de dos a cuatro letras y números: C172',
      ParteVfr.wtc => 'es L, M, H o J',
      ParteVfr.adep || ParteVfr.ades => 'son las cuatro letras del aeropuerto',
      ParteVfr.tas => 'es N y cuatro cifras: N0150',
      ParteVfr.rfl => 'es la altitud en tres cifras (1500 pies = 015)',
      ParteVfr.ruta => 'está vacía',
      ParteVfr.capitan => 'falta el nombre y el apellido del capitán',
      ParteVfr.personas => 'falta P/ y el total de personas',
      ParteVfr.combustible => 'falta F/ y las horas de combustible',
    };
  }

  return RevisionPartes(partes, {for (final x in partes.entries) if (!x.value) x.key: motivo(x.key)});
}

/// Lo que se le manda a Haiku de OTHER INFORMATION (solo lo que falta).
Map<String, String> partesParaHaiku(PlanVfr p, RevisionPartes<ParteVfr> r) => {
      for (final k in r.faltan)
        if (k == ParteVfr.capitan) k.name: 'nombre y apellido del capitán: ${p.capitan}',
    };

// ---------------------------------------------------------------- Repita

/// Lo que se le puede pedir al piloto que repita de su plan («repita destino»,
/// wellington, 2026-12-28).
enum DatoVfr {
  distintivo('distintivo de llamada'),
  tipo('tipo de aeronave'),
  salida('aeropuerto de salida'),
  destino('destino'),
  altitud('altitud'),
  capitan('nombre del capitán'),
  personas('personas a bordo'),
  combustible('combustible'),
  todo('plan completo');

  final String nombre;
  const DatoVfr(this.nombre);
}

const Map<DatoVfr, Set<String>> _palabrasDato = {
  DatoVfr.distintivo: {'distintivo', 'distintivos', 'indicativo', 'matricula', 'callsign'},
  DatoVfr.tipo: {'tipo', 'modelo'},
  DatoVfr.salida: {'salida', 'origen', 'procedencia'},
  DatoVfr.destino: {'destino', 'destinos', 'adonde', 'hacia'},
  DatoVfr.altitud: {'altitud', 'altitudes', 'actitud', 'altura', 'nivel', 'pies'},
  DatoVfr.capitan: {'capitan', 'piloto', 'nombre', 'apellido'},
  DatoVfr.personas: {'personas', 'persona', 'pasajeros', 'pasajero', 'abordo', 'bordo', 'almas'},
  DatoVfr.combustible: {'combustible', 'combustibles', 'autonomia', 'gasolina', 'horas'},
};

/// ¿Le dijo «repita»? Con [otras], también «confirme», «diga», «cuál es»…
bool pideRepetir(String frase, {bool otras = false}) {
  final p = palabrasConCifras(frase);
  return p.any((x) => x.startsWith('repit') || x.startsWith('repet')) || (otras && p.any(const {'confirme', 'confirmar', 'confirma', 'diga', 'digame', 'indique', 'verifique', 'cual', 'cuantas'}.contains));
}

/// Qué partes del plan pide [frase], en el orden en que las da el piloto.
/// Vacío si pide algo que no se reconoce.
Set<DatoVfr> datosPedidos(String frase) {
  final p = palabrasConCifras(frase);
  final r = {for (final x in _palabrasDato.entries) if (p.any(x.value.contains)) x.key};
  if (r.isNotEmpty) return r;
  // «Repita», «repita el plan», «repita todo»; y «repita la aeronave» a secas.
  if (p.contains('aeronave') || p.contains('avion')) return {DatoVfr.tipo};
  if (p.contains('llamada')) return {DatoVfr.distintivo};
  final solo = p.isNotEmpty && RegExp('^rep[ie]t').hasMatch(p.last);
  return solo || p.any(const {'plan', 'todo', 'completo'}.contains) ? {DatoVfr.todo} : {};
}

/// Lo que contesta el piloto (texto, hablado): solo esa parte.
(String, String) respuestaRepita(PlanVfr p, Set<DatoVfr> datos) {
  if (datos.contains(DatoVfr.todo)) return p.llamada;
  String una(DatoVfr d, String quien, bool hablado) => switch (d) {
        DatoVfr.distintivo => quien,
        DatoVfr.tipo => p.tipo.hablado,
        DatoVfr.salida => 'salimos de ${p.desde.nombre}',
        DatoVfr.destino => 'destino ${p.hacia.nombre}',
        DatoVfr.altitud => '${p.altitud} pies',
        DatoVfr.capitan => 'capitán ${p.capitan}',
        DatoVfr.personas => p.pasajeros == 0 ? 'solo el capitán' : 'el capitán ${p.mas(hablado: hablado)}',
        DatoVfr.combustible => '${p.horas == 1 ? 'una hora' : '${p.horas} horas'} de combustible',
        DatoVfr.todo => '',
      };
  String frase(String quien, {bool hablado = false}) {
    final t = [for (final d in DatoVfr.values) if (datos.contains(d)) una(d, quien, hablado)].join(', ');
    return '${t[0].toUpperCase()}${t.substring(1)}.';
  }

  return (frase(p.nombre), frase(p.habladoId, hablado: true));
}

// ---------------------------------------------------------------- Ronda

const int planesPorRonda = 6;

List<String> _codigos(int n, Random r) {
  final c = <String>{};
  while (c.length < n) {
    final x = '12${r.nextInt(8)}${r.nextInt(8)}';
    if (x != '1200') c.add(x);
  }
  return c.toList();
}

/// Un SSR 12xx para el modo libre que no esté en [usados].
String otroSsrVfr(Iterable<String> usados, Random r) => _codigos(usados.length + 1, r).firstWhere((x) => !usados.contains(x));

PlanVfr _plan((String, String, String) id, LugarVfr desde, LugarVfr hacia, String ssr, Random r) {
  T de<T>(List<T> l) => l[r.nextInt(l.length)];
  final tipos = [for (final t in [...tiposVfr, ...tiposVfrPlanes]) if (t.codigo != 'C182') t];
  final tipo = de(tipos);
  return PlanVfr(
    id: id.$1,
    nombre: id.$2,
    habladoId: id.$3,
    tipo: tipo,
    desde: desde,
    hacia: hacia,
    altitud: r.nextInt(3) == 0 ? 1500 : 800 + r.nextInt(8) * 100,
    pasajeros: r.nextInt(4) == 0 ? 0 : 1 + r.nextInt(_pasajeros[tipo.codigo]!),
    horas: 1 + r.nextInt(4),
    capitan: '${de(_nombres)} ${de(_apellidos)}',
    forma: r.nextInt(3),
    ssr: ssr,
  );
}

/// Seis planes, uno por matrícula, de Las Américas a los cuatro destinos (dos
/// se repiten).
List<PlanVfr> nuevaRondaPlanesVfr({Random? azar}) {
  final r = azar ?? Random();
  final ids = [...indicativosPlanesVfr]..shuffle(r);
  final ssr = _codigos(planesPorRonda, r);
  final destinos = [...destinosVfr, ...([...destinosVfr]..shuffle(r)).take(planesPorRonda - destinosVfr.length)]..shuffle(r);
  return [for (var i = 0; i < planesPorRonda; i++) _plan(ids[i], lasAmericas, destinos[i], ssr[i], r)];
}

/// Los que cruzan el mapa en el modo con tránsito, dos desde cada lado y de
/// frente. Solo se les da información: no traen un plan que crear.
List<PlanVfr> transitosDelMapa({Random? azar}) {
  final r = azar ?? Random();
  final ids = [for (final x in indicativosVfr) if (!indicativosPlanesVfr.any((y) => y.$1 == x.$1)) x]..shuffle(r);
  final oeste = [for (final l in destinosVfr) if (l.lado < 0) l]..shuffle(r);
  final este = [for (final l in destinosVfr) if (l.lado > 0) l]..shuffle(r);
  final ssr = _codigos(4, r);
  return [
    _plan(ids[0], oeste[0], este[0], ssr[0], r),
    _plan(ids[1], este[1], oeste[1], ssr[1], r),
    _plan(ids[2], oeste[1], este[1], ssr[2], r),
    _plan(ids[3], este[0], oeste[0], ssr[3], r),
  ];
}

/// Cómo va cada plan de la ronda.
class AvancePlanVfr {
  bool llamo = false, creado = false, ayuda = false;
  int faltas = 0;
  bool get limpio => creado && faltas == 0 && !ayuda;
}

/// Un plan ya creado, tal como se escribió.
class PlanCreado {
  final Map<CasillaVfr, String> casillas;
  final String ssr;
  final Duration tiempo; // con la ventana abierta hasta completarlo
  const PlanCreado(this.casillas, this.ssr, this.tiempo);
  String get id => valor(CasillaVfr.callsign);
  String valor(CasillaVfr c) => casillas[c] ?? '';
}

/// «45 segundos», «1 min 5 s».
String tiempoDicho(Duration d) {
  final s = d.inSeconds;
  return s < 60 ? '$s ${s == 1 ? 'segundo' : 'segundos'}' : '${s ~/ 60} min ${s % 60} s';
}

/// Cómo se practica.
enum ModoPlanes { tiras, transito, libre }

/// Dos aviones se cruzaron: qué se le dijo a [avion] sobre [otro].
class EncuentroVfr {
  final String avion, otro;
  final InfoTransito? info; // null = no se le dijo nada
  const EncuentroVfr(this.avion, this.otro, this.info);
  bool get bien => info?.completa ?? false;
}

/// Una ronda del ejercicio, sin pantalla.
class EjercicioPlanesVfr {
  final ModoPlanes modo;
  bool get conTransito => modo == ModoPlanes.transito;
  bool get libre => modo == ModoPlanes.libre;
  final List<PlanVfr> planes, transitos;
  final Map<String, AvancePlanVfr> avances;

  /// Solo con tránsito: el mismo motor del simulador, sin tráfico propio.
  final MotorTorre? motor;
  final List<EncuentroVfr> encuentros = [];
  final Set<(TransitoVfr, TransitoVfr)> _cruzados = {};
  double _tOtra = 60; // cuándo llama el próximo con un plan

  /// Un piloto en tierra llama a la torre con su plan.
  void Function(PlanVfr p)? alLlamar;

  EjercicioPlanesVfr._(this.modo, this.planes, this.transitos, this.motor) : avances = {for (final p in planes) p.id: AvancePlanVfr()};

  factory EjercicioPlanesVfr({ModoPlanes modo = ModoPlanes.tiras, Random? azar}) {
    final r = azar ?? Random();
    final conTransito = modo == ModoPlanes.transito;
    final e = EjercicioPlanesVfr._(
      modo,
      modo == ModoPlanes.libre ? const [] : nuevaRondaPlanesVfr(azar: r),
      conTransito ? transitosDelMapa(azar: r) : const [],
      !conTransito
          ? null
          : MotorTorre(ConfigTorre(
              semilla: 1 + r.nextInt(1 << 20),
              traficoAutomatico: false,
              transitosVfr: false,
              idiomaPorAerolinea: false,
              idioma: IdiomaPractica.espanol,
            )),
    );
    final m = e.motor;
    if (m != null) {
      m.rnav.cambiarTodas(false);
      m.sids18.visibles.clear();
      e._poner(e.transitos[0], 10.3 * nm);
      e._poner(e.transitos[1], 11.2 * nm); // llama cuando el primero ya terminó
    }
    return e;
  }

  PlanVfr? plan(String id) => planes.where((p) => p.id == id).firstOrNull;
  List<PlanVfr> get pendientes => [for (final p in planes) if (avances[p.id]!.llamo && !avances[p.id]!.creado) p];
  bool get terminado => !libre && avances.values.every((a) => a.creado);

  /// Llama el siguiente piloto con su plan, si queda alguno.
  void llamarSiguiente() {
    for (final p in planes) {
      final a = avances[p.id]!;
      if (a.llamo) continue;
      a.llamo = true;
      alLlamar?.call(p);
      return;
    }
  }

  /// El plan que se quiso llenar: el del indicativo escrito o, si no cuadra
  /// con ninguno de los que llamaron, el más parecido.
  PlanVfr? planPara(String callsign) {
    final c = _limpio(callsign).replaceAll(RegExp(r'[\s-]'), '');
    final l = pendientes;
    if (l.isEmpty) return null;
    return l.reduce((a, b) => distanciaPalabras(c, b.id, 8) < distanciaPalabras(c, a.id, 8) ? b : a);
  }

  /// El piloto que espera su plan al que va «repita…», o null si la frase es
  /// para un avión del mapa o no pide repetir nada.
  PlanVfr? aQuienRepetir(String frase) {
    if (pendientes.isEmpty || !pideRepetir(frase, otras: true)) return null;
    final p = pendientes.last;
    final m = motor;
    if (m == null) return p;
    final dichas = palabrasConCifras(frase).join(' ').replaceAll(RegExp(r'(?<=\d) (?=\d)'), '').split(' ');
    if (dichas.contains(p.id.replaceAll(RegExp(r'\D'), ''))) return p;
    return pideRepetir(frase) && vfrNombrado(frase, m.vfr.where((v) => !v.fuera)) == null ? p : null;
  }

  void crear(PlanVfr p) {
    avances[p.id]!.creado = true;
    _tOtra = (motor?.tiempo ?? 0) + 8;
  }

  void _poner(PlanVfr p, double distancia) {
    final v = motor!.crearVfr(id: p.id, tipo: p.tipo.codigo, desdeOeste: p.desdeOeste, altitud: p.altitud, distancia: distancia);
    v
      ?..desdeLugar = p.desde.nombre
      ..haciaLugar = p.hacia.nombre;
  }

  /// Avanza el mapa. Con la ventana de un plan abierta no llama nadie más con
  /// el suyo.
  void tick(double dt, {bool ocupado = false}) {
    final m = motor;
    if (m == null) return;
    m.tick(dt);
    // ¿Se cruzaron?
    for (final a in m.vfr) {
      if (!a.desdeOeste) continue;
      for (final b in m.vfr) {
        if (b.desdeOeste || a.pos.x < b.pos.x || !_cruzados.add((a, b))) continue;
        encuentros
          ..add(EncuentroVfr(a.id, b.id, a.infoDada[b]))
          ..add(EncuentroVfr(b.id, a.id, b.infoDada[a]));
      }
    }
    // Siempre dos aviones: el que ya se despidió deja su sitio a otro que
    // viene de frente al que queda.
    final vivos = [for (final v in m.vfr) if (!v.fuera && v.fase != FaseVfr.despedida) v];
    if (vivos.length < 2) {
      final oeste = vivos.isEmpty || !vivos.single.desdeOeste;
      final libres = [for (final p in transitos) if (p.desdeOeste == oeste && m.transitoVfr(p.id) == null) p];
      if (libres.isNotEmpty) _poner(libres[encuentros.length ~/ 2 % libres.length], 12 * nm);
    }
    if (ocupado) {
      _tOtra = max(_tOtra, m.tiempo + 8);
    } else if (m.tiempo >= _tOtra && pendientes.isEmpty) {
      _tOtra = double.infinity; // hasta que se cree este
      llamarSiguiente();
    }
  }
}
