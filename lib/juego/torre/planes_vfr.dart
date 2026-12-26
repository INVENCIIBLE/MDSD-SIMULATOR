// Ejercicio «Planes de vuelo visuales» (pedido de wellington, 2026-12-26): un
// piloto VFR llama y da su plan por la radio; el estudiante lo escribe en una
// Planning Window vacía. Dos modos: solo crear las tiras, o además controlar
// en el mapa dos aviones que vienen de frente y darles información de tránsito.
//
// Reglas de wellington para las casillas: ORIG FPL (ya viene), FR V, FT G, WTC
// L, TAS N0150 siempre, RFL la altitud en tres cifras (1500 pies = 015), ADEP
// las cuatro letras o el nombre del helipuerto, ADES las cuatro letras o ZZZZ
// (y el nombre del helipuerto en OTHER INFORMATION), ROUTE desde CDO, y en
// OTHER INFORMATION el capitán, P/personas, F/horas y el helipuerto. El SSR
// (12xx) lo pone el sistema cuando el plan está completo.

import 'dart:math';

import 'fraseologia.dart' show distanciaPalabras;
import 'motor_torre.dart';
import 'reautorizaciones.dart' show RevisionPartes;

/// Un aeropuerto o helipuerto de donde salen o adonde van los VFR.
class LugarVfr {
  final String nombre; // como se dice y como va en el plan
  final String icao; // vacío = helipuerto
  final double lado; // -1 oeste de la estación, +1 este, 0 Las Américas
  final String ruta; // ROUTE para ir allí
  const LugarVfr(this.nombre, this.icao, this.lado, this.ruta);
  bool get helipuerto => icao.isEmpty;

  /// «el helipuerto Casa de Campo», «La Romana».
  String get dicho => !helipuerto ? nombre : (nombre.startsWith('Helipuerto') ? 'el $nombre' : 'el Helipuerto $nombre');
}

const LugarVfr lasAmericas = LugarVfr('Las Américas', 'MDSD', 0, 'CDO');

const List<LugarVfr> lugaresVfr = [
  LugarVfr('El Higüero', 'MDJB', -1, 'CDO DHG'),
  LugarVfr('Helipuerto Santo Domingo', '', -1, 'CDO DHG'),
  LugarVfr('La Romana', 'MDLR', 1, 'CDO LRN'),
  LugarVfr('Casa de Campo', '', 1, 'CDO LRN'),
  LugarVfr('Punta Cana', 'MDPC', 1, 'CDO LRN PNA'),
  LugarVfr('Cap Cana', '', 1, 'CDO LRN PNA'),
];

/// Pasajeros que caben además del capitán.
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
  String get adep => desde.helipuerto ? _sinTildes(desde.nombre) : desde.icao;
  String get ades => hacia.helipuerto ? 'ZZZZ' : hacia.icao;
  String get rfl => (altitud ~/ 100).toString().padLeft(3, '0');
  String get ruta => hacia.ruta;
  String get otra => [
        'CAP ${_sinTildes(capitan)}',
        'P/$personas',
        'F/$horas',
        if (hacia.helipuerto) hacia.nombre.startsWith('Helipuerto') ? _sinTildes(hacia.nombre) : 'HELIPUERTO ${_sinTildes(hacia.nombre)}',
      ].join(' ');

  bool get desdeOeste => desde.lado < 0 || (desde.lado == 0 && hacia.lado > 0);

  String _frase(String quien) {
    final hs = horas == 1 ? 'una hora' : '$horas horas';
    final v = 'somos un ${tipo.hablado}';
    final ruta = 'de ${desde.dicho} a ${hacia.dicho}'.replaceAll('de el ', 'del ').replaceAll(' a el ', ' al ');
    return switch (forma) {
      0 => 'Torre, $quien, $v $ruta, $altitud pies, capitán $capitan, más $pasajeros, con $hs de combustible.',
      1 => 'Torre Américas, $quien, $v $ruta, $altitud pies, capitán $capitan más $pasajeros, $hs en el combustible.',
      _ => 'Torre, buenas, $quien, $v $ruta, manteniendo $altitud pies, al mando el capitán $capitan, más $pasajeros, autonomía $hs.',
    };
  }

  /// La llamada del piloto (texto, hablado).
  (String, String) get llamada => (_frase(nombre), _frase(habladoId));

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
  combustible('OTHER: combustible', CasillaVfr.otra),
  helipuerto('OTHER: helipuerto', CasillaVfr.otra);

  final String nombre;
  final CasillaVfr casilla;
  const ParteVfr(this.nombre, this.casilla);
}

/// Las que Haiku puede dar por buenas: lo demás tiene una sola forma.
const Set<ParteVfr> partesHaikuVfr = {ParteVfr.capitan, ParteVfr.helipuerto};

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
  final adep = e(CasillaVfr.adep), ades = e(CasillaVfr.ades), otra = e(CasillaVfr.otra);
  final personas = _dato(otra, 'P'), horas = _dato(otra, 'F');
  final sinHelipuerto = adep.replaceFirst(RegExp(r'^HELIPUERTO( DE)?\s*'), '');
  final nombreAdep = _sinTildes(p.desde.nombre).replaceFirst('HELIPUERTO ', '');
  final adepBien = p.desde.helipuerto ? sinHelipuerto.isNotEmpty && contieneNombre(sinHelipuerto, nombreAdep) : adep == p.desde.icao;

  final partes = <ParteVfr, bool>{
    ParteVfr.callsign: e(CasillaVfr.callsign).replaceAll(RegExp(r'[\s-]'), '') == p.id,
    ParteVfr.fr: e(CasillaVfr.fr) == 'V',
    ParteVfr.ft: e(CasillaVfr.ft) == 'G',
    ParteVfr.type: e(CasillaVfr.type) == p.tipo.codigo,
    ParteVfr.wtc: e(CasillaVfr.wtc) == 'L',
    ParteVfr.adep: adepBien,
    ParteVfr.ades: ades == p.ades,
    ParteVfr.tas: e(CasillaVfr.tas) == 'N0150',
    ParteVfr.rfl: e(CasillaVfr.rfl) == p.rfl,
    ParteVfr.ruta: e(CasillaVfr.ruta) == p.ruta,
    ParteVfr.capitan: contieneNombre(otra, p.capitan),
    ParteVfr.personas: personas == p.personas,
    ParteVfr.combustible: horas == p.horas,
    if (p.hacia.helipuerto) ParteVfr.helipuerto: contieneNombre(otra, _sinTildes(p.hacia.nombre).replaceFirst('HELIPUERTO ', '')),
  };
  String motivo(ParteVfr k) {
    if (k.casilla != CasillaVfr.otra && e(k.casilla).isEmpty) return 'está vacía';
    return switch (k) {
      ParteVfr.callsign => 'no es la matrícula que dijo el piloto',
      ParteVfr.fr => 'el vuelo es visual: V',
      ParteVfr.ft => 'es aviación general: G',
      ParteVfr.type => 'no es el designador del tipo que dijo el piloto',
      ParteVfr.wtc => 'estas aeronaves son ligeras: L',
      ParteVfr.adep => p.desde.helipuerto ? 'sale de un helipuerto: se pone su nombre' : 'van las cuatro letras del aeropuerto de salida',
      ParteVfr.ades => p.hacia.helipuerto ? 'va a un helipuerto: se pone ZZZZ y el nombre va en OTHER INFORMATION' : 'van las cuatro letras del aeropuerto de destino',
      ParteVfr.tas => 'el TopSky solo reconoce N0150',
      ParteVfr.rfl => 'es la altitud que dijo el piloto en tres cifras (1000 pies = 010)',
      ParteVfr.ruta => 'empieza en CDO y sigue con los designadores por donde pasa hasta el destino',
      ParteVfr.capitan => 'falta el nombre y el apellido del capitán, o no son los que dijo',
      ParteVfr.personas => personas == p.pasajeros ? '«más ${p.pasajeros}» no cuenta al capitán' : 'van con P/ y el total de personas, con el capitán',
      ParteVfr.combustible => 'va con F/ y las horas de combustible',
      ParteVfr.helipuerto => 'falta el nombre del helipuerto de destino',
    };
  }

  return RevisionPartes(partes, {for (final x in partes.entries) if (!x.value) x.key: motivo(x.key)});
}

/// Lo que se le manda a Haiku de OTHER INFORMATION (solo lo que falta).
Map<String, String> partesParaHaiku(PlanVfr p, RevisionPartes<ParteVfr> r) => {
      for (final k in r.faltan)
        if (k == ParteVfr.capitan)
          k.name: 'nombre y apellido del capitán: ${p.capitan}'
        else if (k == ParteVfr.helipuerto)
          k.name: 'nombre del helipuerto de destino: ${p.hacia.nombre}',
    };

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

PlanVfr _plan((String, String, String) id, LugarVfr desde, LugarVfr hacia, String ssr, Random r) {
  T de<T>(List<T> l) => l[r.nextInt(l.length)];
  // A los helipuertos solo van helicópteros.
  final heli = desde.helipuerto || hacia.helipuerto;
  final tipos = [for (final t in [...tiposVfr, ...tiposVfrPlanes]) if (t.codigo != 'C182' && (!heli || t.helicoptero)) t];
  final tipo = de(tipos);
  return PlanVfr(
    id: id.$1,
    nombre: id.$2,
    habladoId: id.$3,
    tipo: tipo,
    desde: desde,
    hacia: hacia,
    altitud: r.nextInt(3) == 0 ? 1500 : 800 + r.nextInt(8) * 100,
    pasajeros: 1 + r.nextInt(_pasajeros[tipo.codigo]!),
    horas: 1 + r.nextInt(4),
    capitan: '${de(_nombres)} ${de(_apellidos)}',
    forma: r.nextInt(3),
    ssr: ssr,
  );
}

List<LugarVfr> _lado(double lado) => [for (final l in lugaresVfr) if (l.lado == lado) l];

/// Seis planes, uno por matrícula, con todos los destinos. Con [conTransito],
/// los dos primeros cruzan el aeropuerto de frente (uno de cada lado) y los
/// demás salen de Las Américas.
List<PlanVfr> nuevaRondaPlanesVfr({bool conTransito = false, Random? azar}) {
  final r = azar ?? Random();
  final ids = [...indicativosPlanesVfr]..shuffle(r);
  final ssr = _codigos(planesPorRonda, r);
  final destinos = [...lugaresVfr]..shuffle(r);
  if (conTransito) {
    // El primero va hacia un lado y el segundo hacia el otro.
    final i = destinos.indexWhere((d) => d.lado != destinos.first.lado);
    destinos.insert(1, destinos.removeAt(i));
  }
  return [
    for (var i = 0; i < planesPorRonda; i++)
      () {
        final hacia = destinos[i];
        final salidas = _lado(-hacia.lado);
        final desde = conTransito ? (i < 2 ? salidas[r.nextInt(salidas.length)] : lasAmericas) : (r.nextInt(4) == 0 ? lasAmericas : salidas[r.nextInt(salidas.length)]);
        return _plan(ids[i], desde, hacia, ssr[i], r);
      }(),
  ];
}

/// Cuatro planes ya creados para Non Active FPL (dos desde cada lado). En el
/// modo con tránsito son también los que van reemplazando a los que se van.
List<PlanVfr> planesDeEjemplo({Random? azar}) {
  final r = azar ?? Random();
  final ids = [for (final x in indicativosVfr) if (!indicativosPlanesVfr.any((y) => y.$1 == x.$1)) x]..shuffle(r);
  final oeste = _lado(-1)..shuffle(r), este = _lado(1)..shuffle(r);
  final ssr = _codigos(4, r);
  return [
    _plan(ids[0], oeste[0], este[0], ssr[0], r),
    _plan(ids[1], este[1], oeste[1], ssr[1], r),
    _plan(ids[2], oeste[1], este[2], ssr[2], r),
    _plan(ids[3], este[0], oeste[0], ssr[3], r),
  ];
}

/// Cómo va cada plan de la ronda.
class AvancePlanVfr {
  bool llamo = false, creado = false, ayuda = false;
  int faltas = 0;
  bool get limpio => creado && faltas == 0 && !ayuda;
}

/// Dos aviones se cruzaron: qué se le dijo a [avion] sobre [otro].
class EncuentroVfr {
  final String avion, otro;
  final InfoTransito? info; // null = no se le dijo nada
  const EncuentroVfr(this.avion, this.otro, this.info);
  bool get bien => info?.completa ?? false;
}

/// Una ronda del ejercicio, sin pantalla.
class EjercicioPlanesVfr {
  final bool conTransito;
  final List<PlanVfr> planes, ejemplos;
  final Map<String, AvancePlanVfr> avances;

  /// Solo con tránsito: el mismo motor del simulador, sin tráfico propio.
  final MotorTorre? motor;
  final List<EncuentroVfr> encuentros = [];
  final Set<(TransitoVfr, TransitoVfr)> _cruzados = {};
  double _tOtra = 75; // cuándo llama el próximo que no está en el mapa

  /// Alguien que no está en el mapa llama a la torre.
  void Function(PlanVfr p)? alLlamar;

  EjercicioPlanesVfr._(this.conTransito, this.planes, this.ejemplos, this.motor) : avances = {for (final p in planes) p.id: AvancePlanVfr()};

  factory EjercicioPlanesVfr({required bool conTransito, Random? azar}) {
    final r = azar ?? Random();
    final e = EjercicioPlanesVfr._(
      conTransito,
      nuevaRondaPlanesVfr(conTransito: conTransito, azar: r),
      planesDeEjemplo(azar: r),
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
      e._poner(e.planes[0], 10.3 * nm);
      e._poner(e.planes[1], 11.2 * nm); // llama cuando el primero ya terminó
    }
    return e;
  }

  PlanVfr? plan(String id) => planes.where((p) => p.id == id).firstOrNull;
  List<PlanVfr> get pendientes => [for (final p in planes) if (avances[p.id]!.llamo && !avances[p.id]!.creado) p];
  bool get terminado => avances.values.every((a) => a.creado);

  /// Llama el siguiente piloto que no está en el mapa, si queda alguno.
  void llamarSiguiente() {
    for (final p in planes.skip(conTransito ? 2 : 0)) {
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

  void crear(PlanVfr p) {
    avances[p.id]!.creado = true;
    _tOtra = (motor?.tiempo ?? 0) + 8;
  }

  TransitoVfr? _poner(PlanVfr p, double distancia) {
    final v = motor!.crearVfr(id: p.id, tipo: p.tipo.codigo, desdeOeste: p.desdeOeste, altitud: p.altitud, distancia: distancia);
    if (v == null) return null;
    v
      ..desdeLugar = p.desde.dicho
      ..haciaLugar = p.hacia.dicho;
    if (planes.contains(p)) v.llamada = p.llamada;
    return v;
  }

  /// Avanza el mapa. Con la ventana de un plan abierta no llama nadie más de
  /// los que no están en el mapa.
  void tick(double dt, {bool ocupado = false}) {
    final m = motor;
    if (m == null) return;
    m.tick(dt);
    for (final v in m.vfr) {
      if (v.fase != FaseVfr.entrando) avances[v.id]?.llamo = true;
    }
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
      final libres = [for (final p in ejemplos) if (p.desdeOeste == oeste && m.transitoVfr(p.id) == null) p];
      if (libres.isNotEmpty) _poner(libres[encuentros.length ~/ 2 % libres.length], 12 * nm);
    }
    if (ocupado) {
      _tOtra = max(_tOtra, m.tiempo + 8);
    } else if (m.tiempo >= _tOtra && !planes.skip(2).any((p) => avances[p.id]!.llamo && !avances[p.id]!.creado)) {
      _tOtra = double.infinity; // hasta que se cree este
      llamarSiguiente();
    }
  }
}
