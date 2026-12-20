// Ejercicio de cambio de pista (pedido de wellington, 2026-12-20, a partir de
// sus «Apuntes de torre Las Américas», partes 1 y 2).
//
// 1. El viento decide la pista en uso: viento de 090° a 270° → pista 18;
//    de 280° a 080° → pista 36 (rangos de los apuntes, por confirmar en la
//    torre).
// 2. Antes de llamar a Aproximación se prepara «tu condición»: los aviones
//    que ya ruedan o ya retrocedieron salen por la pista de ahora; los que
//    retrocedan después quedan para la pista nueva.
// 3. Llamada a Aproximación: intención de cambiar la pista, viento e
//    intensidad, y pregunta por el último avión. Aproximación contesta con el
//    último avión que sigue a la pista de ahora y, en la misma llamada, se le
//    dicen los aviones propios que salen por ella antes del cambio.
// 4. Los cinco pasos, uno por dedo: pulgar PAPI, índice ATIS, medio METAR,
//    anular llamada a Aproximación o al Centro («Cambio de pista en Las
//    Américas. Ahora pista en uso 18.») y meñique aviso al supervisor.

import 'dart:math';

import 'autorizaciones.dart';
import 'fraseologia.dart';
import 'reautorizaciones.dart' show RevisionPartes;

/// Pista que corresponde a un viento (dirección de donde viene, en grados).
/// De 090° a 270° → 18; de 280° a 080° → 36 (los apuntes).
String pistaPorViento(int direccion) {
  final d = direccion % 360;
  return d >= 90 && d <= 270 ? '18' : '36';
}

String otraPista(String p) => p == '18' ? '36' : '18';

/// Los cinco pasos del cambio, en el orden de los dedos.
enum PasoCambio { papi, atis, metar, llamada, supervisor }

const List<String> dedos = ['Pulgar', 'Índice', 'Medio', 'Anular', 'Meñique'];

String nombrePaso(PasoCambio p) => switch (p) {
      PasoCambio.papi => 'Luces PAPI',
      PasoCambio.atis => 'ATIS',
      PasoCambio.metar => 'METAR',
      PasoCambio.llamada => 'Llamada a Aproximación o al Centro de Control',
      PasoCambio.supervisor => 'Aviso al supervisor',
    };

String detallePaso(PasoCambio p, String nueva) => switch (p) {
      PasoCambio.papi => 'Pasar los PAPI de aproximación a la pista $nueva.',
      PasoCambio.atis => 'Actualizar el ATIS e indicar que la pista se cambió.',
      PasoCambio.metar => 'Actualizar el METAR (la pantalla que ven los de Aproximación).',
      PasoCambio.llamada => '«Cambio de pista en Las Américas. Ahora pista en uso $nueva.»',
      PasoCambio.supervisor => 'Avisarle que el cambio ya se hizo efectivo y que ahora la pista en uso es la $nueva.',
    };

/// Pasos que no son del cambio y se mezclan en la elección (distractores).
const List<String> pasosFalsos = [
  'Cerrar la pista vieja',
  'Avisar a Operaciones',
  'Llamar a los bomberos',
];

/// Qué hace uno de los aviones propios en tierra al empezar el ejercicio.
enum EstadoTierra { puntoEspera, rodando, retrocedido, pidioRetroceso, estacionado }

String nombreEstado(EstadoTierra e, String pista) => switch (e) {
      EstadoTierra.puntoEspera => 'En el punto de espera de la $pista',
      EstadoTierra.rodando => 'Rodando al punto de espera de la $pista',
      EstadoTierra.retrocedido => 'Ya retrocedió, listo para rodar',
      EstadoTierra.pidioRetroceso => 'En su posición, pidiendo retroceso',
      EstadoTierra.estacionado => 'En su posición, todavía sin llamar',
    };

/// Sale por la pista de ahora: ya rueda o ya retrocedió (los apuntes).
bool saleAntesDelCambio(EstadoTierra e) => e == EstadoTierra.puntoEspera || e == EstadoTierra.rodando || e == EstadoTierra.retrocedido;

class AvionPropio {
  final String aerolinea;
  final String numero;
  final String puesto;
  final EstadoTierra estado;
  const AvionPropio(this.aerolinea, this.numero, this.puesto, this.estado);
  String get id => '$aerolinea$numero';
  Aerolinea get datos => aerolineaPorCodigo(aerolinea)!;
  String get indicativo => '${datos.nombre} $numero';
  bool get saleAntes => saleAntesDelCambio(estado);
}

class LlegadaApp {
  final String aerolinea;
  final String numero;
  final int millas;
  const LlegadaApp(this.aerolinea, this.numero, this.millas);
  String get id => '$aerolinea$numero';
  String get indicativo => '${aerolineaPorCodigo(aerolinea)!.nombre} $numero';
}

/// Un ejercicio de cambio de pista.
class CambioPista {
  final String pistaActual;
  final int vientoDir;
  final int vientoNudos;
  final List<AvionPropio> propios;
  final List<LlegadaApp> llegadas; // en orden de secuencia
  final int ultimoIndice; // índice en [llegadas] del último que sigue a la pista actual
  const CambioPista({
    required this.pistaActual,
    required this.vientoDir,
    required this.vientoNudos,
    required this.propios,
    required this.llegadas,
    required this.ultimoIndice,
  });

  String get pistaNueva => otraPista(pistaActual);
  String get vientoTxt => '${vientoDir.toString().padLeft(3, '0')}° $vientoNudos KT';
  LlegadaApp get ultimo => llegadas[ultimoIndice];
  List<AvionPropio> get salenAntes => [for (final a in propios) if (a.saleAntes) a];

  /// Lo que contesta Aproximación cuando se le pide el cambio (texto, hablado).
  (String, String) respuestaUltimo() {
    final orden = ['primero', 'segundo', 'tercero', 'cuarto'][ultimoIndice];
    final t = 'Torre, Aproximación, copiado el cambio a la $pistaNueva. Podemos seguir a la $pistaActual hasta el ${ultimo.indicativo}, '
        'el $orden de la secuencia, a ${ultimo.millas} millas. Después de ese, los demás los mandamos a la $pistaNueva.';
    final h = 'Torre, Aproximación, copiado el cambio a la pista ${cifrasDichas(pistaNueva, false)}. Podemos seguir a la ${cifrasDichas(pistaActual, false)} '
        'hasta el ${aerolineaPorCodigo(ultimo.aerolinea)!.nombre} ${cifrasDichas(ultimo.numero, false)}, el $orden de la secuencia, a ${ultimo.millas} millas. '
        'Después de ese, los demás los mandamos a la ${cifrasDichas(pistaNueva, false)}.';
    return (t, h);
  }

  /// Aproximación confirma las salidas (texto, hablado).
  (String, String) confirmaSalidas() {
    final s = salenAntes;
    final lista = s.isEmpty ? 'ninguna salida' : s.map((a) => a.indicativo).join(', ');
    final t = 'Copiado: por la $pistaActual salen $lista. Después del ${ultimo.indicativo}, todo por la $pistaNueva.';
    return (t, t.replaceAll(pistaActual, cifrasDichas(pistaActual, false)).replaceAll(pistaNueva, cifrasDichas(pistaNueva, false)));
  }

  /// Frase exacta del dedo anular.
  String get fraseLlamada => 'Cambio de pista en Las Américas. Ahora pista en uso $pistaNueva.';

  /// Ejemplo de la primera llamada a Aproximación.
  String get ejemploLlamada =>
      'Aproximación, Torre: queremos hacer el cambio de pista a la pista $pistaNueva, viento ${vientoDir.toString().padLeft(3, '0')} grados $vientoNudos nudos. '
      '¿Cuál es el último que puede aproximar a la pista $pistaActual?';

  /// Ejemplo de la segunda parte (las salidas propias).
  String get ejemploSalidas {
    final s = salenAntes;
    return s.isEmpty
        ? 'Copiado, por la $pistaActual no sale ninguno mío; todas las salidas ya por la $pistaNueva.'
        : 'Copiado, por la $pistaActual me salen ${s.map((a) => a.indicativo).join(', ')}; los demás ya por la $pistaNueva.';
  }

  String get ejemploSupervisor => 'Supervisor, el cambio de pista ya se hizo efectivo. Ahora la pista en uso es la $pistaNueva.';
}

const List<String> _puestosSalida = ['P-11', 'P-12', 'P-14', 'P-15', 'P-16', 'P-17', 'L-1', 'L-2', 'L-3', 'L-5', 'C-3', 'C-7'];

/// Viento para la pista [pista], lejos de los bordes de los rangos (que los
/// apuntes no tienen seguros).
int vientoPara(String pista, Random r) {
  // 18: 110°–250°; 36: 300°–060°.
  final opciones = pista == '18'
      ? [for (var d = 110; d <= 250; d += 10) d]
      : [for (var d = 300; d <= 420; d += 10) d % 360 == 0 ? 360 : d % 360];
  return opciones[r.nextInt(opciones.length)];
}

/// Un ejercicio nuevo. [pistaActual]: la que está en uso (null = al azar).
CambioPista nuevoCambioPista({Random? azar, String? pistaActual}) {
  final r = azar ?? Random();
  final actual = pistaActual ?? (r.nextBool() ? '18' : '36');
  final usados = <String>{};
  String numero(String al) {
    while (true) {
      final carga = aerolineaPorCodigo(al)!.carga;
      final n = carga ? '${1000 + r.nextInt(9000)}' : '${100 + r.nextInt(900)}';
      if (usados.add('$al$n')) return n;
    }
  }

  final todas = [...aerolineasEspanol, ...aerolineasIngles];
  // Cinco aviones propios: siempre al menos uno que ya sale y uno que no.
  final estados = <EstadoTierra>[
    [EstadoTierra.rodando, EstadoTierra.retrocedido, EstadoTierra.puntoEspera][r.nextInt(3)],
    [EstadoTierra.pidioRetroceso, EstadoTierra.estacionado][r.nextInt(2)],
    for (var i = 0; i < 3; i++) EstadoTierra.values[r.nextInt(EstadoTierra.values.length)],
  ]..shuffle(r);
  final puestos = [..._puestosSalida]..shuffle(r);
  final propios = <AvionPropio>[
    for (var i = 0; i < estados.length; i++)
      () {
        final al = todas[r.nextInt(todas.length)];
        return AvionPropio(al, numero(al), estados[i] == EstadoTierra.puntoEspera || estados[i] == EstadoTierra.rodando ? '' : puestos[i], estados[i]);
      }(),
  ];
  // Llegadas en la secuencia de Aproximación.
  var millas = 6 + r.nextInt(5);
  final llegadas = <LlegadaApp>[];
  for (var i = 0; i < 4; i++) {
    final al = todas[r.nextInt(todas.length)];
    llegadas.add(LlegadaApp(al, numero(al), millas));
    millas += 8 + r.nextInt(6);
  }
  return CambioPista(
    pistaActual: actual,
    vientoDir: vientoPara(otraPista(actual), r),
    vientoNudos: 8 + r.nextInt(11),
    propios: propios,
    llegadas: llegadas,
    ultimoIndice: 1 + r.nextInt(2), // detrás del segundo o del tercero
  );
}

// ---------------------------------------------------------------------------
// Revisión de lo que se dice
// ---------------------------------------------------------------------------

/// Partes de la primera llamada a Aproximación.
enum ParteLlamadaApp { cambio, pista, viento, intensidad, ultimo }

String nombreParteLlamada(ParteLlamadaApp p) => switch (p) {
      ParteLlamadaApp.cambio => 'Intención de cambiar la pista',
      ParteLlamadaApp.pista => 'Pista nueva',
      ParteLlamadaApp.viento => 'Dirección del viento',
      ParteLlamadaApp.intensidad => 'Intensidad del viento (nudos)',
      ParteLlamadaApp.ultimo => 'Pregunta por el último avión',
    };

const List<String> _palabrasViento = ['viento', 'vientos', 'wind', 'biento', 'vienta'];
const Set<String> _palabrasGrados = {'grados', 'grado', 'degrees', 'degree'};
const Set<String> _palabrasNudos = {'nudos', 'nudo', 'nodos', 'knots', 'knot', 'kt', 'kts', 'nudes'};

/// Dónde se dijo la dirección del viento (inicio, fin), o (-1, -1). Vale
/// «viento 140», «viento de uno cuatro cero», «140 grados», «viento 060» o
/// «viento 60».
(int, int) buscarDireccionViento(List<TokVoz> t, int direccion) {
  final formas = {direccion.toString().padLeft(3, '0'), '$direccion'};
  for (final f in formas) {
    var i = 0;
    while (true) {
      final p = buscarCifras(t, f, desde: i);
      if (p < 0) break;
      final fin = p + f.length;
      final v = buscarPalabra(t, _palabrasViento, tope: 1, desde: max(0, p - 6));
      final vientoAntes = v >= 0 && v < p;
      final gradosDespues = fin < t.length && _palabrasGrados.contains(t[fin].w);
      // Que no sea parte de otro número más largo (180 dentro de 1800).
      // (cada palabra oída guarda su número entero en w: «1900» no es «190»).
      final suelta = (p == 0 || t[p - 1].w != t[p].w || t[p].w.length == 1) &&
          (fin >= t.length || t[fin].w != t[fin - 1].w || t[fin].w.length == 1);
      if ((vientoAntes || gradosDespues) && suelta) return (p, fin);
      i = p + 1;
    }
  }
  return (-1, -1);
}

/// Dónde se dijo la intensidad, o -1: las cifras justo después de la
/// dirección (hasta 8 palabras) o seguidas de «nudos» / «knots».
int buscarIntensidad(List<TokVoz> t, int nudos, {int desde = -1}) {
  final n = '$nudos';
  if (desde >= 0) {
    final p = buscarCifras(t, n, desde: desde, hasta: desde + 8);
    if (p >= 0) return p;
  }
  var i = 0;
  while (true) {
    final p = buscarCifras(t, n, desde: i);
    if (p < 0) return -1;
    final fin = p + n.length;
    for (var k = fin; k < min(t.length, fin + 2); k++) {
      if (_palabrasNudos.contains(t[k].w)) return p;
    }
    i = p + 1;
  }
}

bool _dijoCambio(List<TokVoz> t) =>
    buscarPalabra(t, const ['cambio', 'cambiar', 'cambiamos', 'cambiando', 'cambia'], tope: 1) >= 0 || buscarPalabra(t, const ['change'], tope: 1) >= 0;

RevisionPartes<ParteLlamadaApp> revisarLlamadaApp(CambioPista c, String oido) {
  final t = tokensVoz(oido);
  final partes = <ParteLlamadaApp, bool>{};
  final motivos = <ParteLlamadaApp, String>{};
  void marcar(ParteLlamadaApp p, bool ok, String m) {
    partes[p] = ok;
    if (!ok) motivos[p] = m;
  }

  marcar(ParteLlamadaApp.cambio, _dijoCambio(t) && buscarPalabra(t, const ['pista', 'runway'], tope: 1) >= 0, 'Diga que va a hacer el cambio de pista.');
  // La pista nueva: «a la 18», «pista 18». Vale si aparece la nueva y no se
  // pide la vieja como nueva.
  var pistaOk = false;
  for (var i = 0; i < t.length && !pistaOk; i++) {
    if (const {'pista', 'runway', 'la'}.contains(t[i].w)) pistaOk = buscarCifras(t, c.pistaNueva, desde: i + 1, hasta: i + 4) == i + 1 || buscarCifras(t, c.pistaNueva, desde: i + 1, hasta: i + 4) == i + 2;
  }
  marcar(ParteLlamadaApp.pista, pistaOk, 'Diga a qué pista cambia: la ${c.pistaNueva}.');
  final (posDir, finDir) = buscarDireccionViento(t, c.vientoDir);
  final pv = buscarPalabra(t, _palabrasViento, tope: 1);
  final dir = c.vientoDir.toString().padLeft(3, '0');
  marcar(ParteLlamadaApp.viento, posDir >= 0, pv < 0 && posDir < 0 ? 'Falta el viento: $dir grados.' : 'El viento es de $dir grados.');
  marcar(ParteLlamadaApp.intensidad, buscarIntensidad(t, c.vientoNudos, desde: finDir) >= 0, 'Diga la intensidad: ${c.vientoNudos} nudos.');
  marcar(ParteLlamadaApp.ultimo, buscarPalabra(t, const ['ultimo', 'ultima', 'ultimos'], tope: 1) >= 0,
      'Pregunte cuál es el último avión con el que pueden seguir.');
  return RevisionPartes(partes, motivos);
}

/// Resultado de decir las salidas propias: cuáles nombró de más y de menos.
class RevisionSalidas {
  final List<AvionPropio> bien; // dichos y salen antes
  final List<AvionPropio> faltan; // salen antes y no se dijeron
  final List<AvionPropio> sobran; // se dijeron y no salen antes
  final bool pistaDicha;
  final bool porHaiku;
  const RevisionSalidas(this.bien, this.faltan, this.sobran, {this.pistaDicha = true, this.porHaiku = false});
  bool get completa => faltan.isEmpty && sobran.isEmpty;
}

/// ¿Qué aviones propios se nombraron?
Set<String> avionesNombrados(List<AvionPropio> propios, String oido) {
  final t = tokensVoz(oido);
  return {
    for (final a in propios)
      if (buscarIndicativo(t, a.datos, a.numero) >= 0) a.id,
  };
}

RevisionSalidas revisarSalidas(CambioPista c, String oido, {Set<String>? nombrados, bool porHaiku = false}) {
  final n = nombrados ?? avionesNombrados(c.propios, oido);
  final t = tokensVoz(oido);
  return RevisionSalidas(
    [for (final a in c.propios) if (a.saleAntes && n.contains(a.id)) a],
    [for (final a in c.propios) if (a.saleAntes && !n.contains(a.id)) a],
    [for (final a in c.propios) if (!a.saleAntes && n.contains(a.id)) a],
    pistaDicha: buscarCifras(t, c.pistaActual) >= 0,
    porHaiku: porHaiku,
  );
}

/// Partes de la llamada del dedo anular: «Cambio de pista en Las Américas.
/// Ahora pista en uso 18.»
enum ParteAnular { cambio, lasAmericas, enUso, pista }

String nombreParteAnular(ParteAnular p) => switch (p) {
      ParteAnular.cambio => '«Cambio de pista»',
      ParteAnular.lasAmericas => '«en Las Américas»',
      ParteAnular.enUso => '«Ahora pista en uso»',
      ParteAnular.pista => 'La pista nueva',
    };

RevisionPartes<ParteAnular> revisarAnular(CambioPista c, String oido) {
  final t = tokensVoz(oido);
  final partes = <ParteAnular, bool>{};
  final motivos = <ParteAnular, String>{};
  void marcar(ParteAnular p, bool ok, String m) {
    partes[p] = ok;
    if (!ok) motivos[p] = m;
  }

  marcar(ParteAnular.cambio, buscarFrase(t, const ['cambio', 'de', 'pista']) >= 0, 'Empiece con «cambio de pista».');
  marcar(ParteAnular.lasAmericas, buscarFrase(t, const ['las', 'americas']) >= 0 || buscarPalabra(t, const ['americas', 'america'], tope: 1) >= 0,
      'Diga «en Las Américas».');
  final pu = buscarFrase(t, const ['pista', 'en', 'uso']);
  marcar(ParteAnular.enUso, pu >= 0 && buscarPalabra(t, const ['ahora'], tope: 1) >= 0, 'Diga «ahora pista en uso».');
  final pp = buscarCifras(t, c.pistaNueva, desde: max(0, pu));
  final vieja = buscarCifras(t, c.pistaActual, desde: max(0, pu));
  marcar(ParteAnular.pista, pp >= 0 && (vieja < 0 || vieja > pp), 'La pista que queda en uso es la ${c.pistaNueva}.');
  return RevisionPartes(partes, motivos);
}

/// Partes del aviso al supervisor.
enum ParteSupervisor { cambio, efectivo, pista }

String nombreParteSupervisor(ParteSupervisor p) => switch (p) {
      ParteSupervisor.cambio => 'Cambio de pista',
      ParteSupervisor.efectivo => 'Ya se hizo efectivo',
      ParteSupervisor.pista => 'Pista en uso ahora',
    };

RevisionPartes<ParteSupervisor> revisarSupervisor(CambioPista c, String oido) {
  final t = tokensVoz(oido);
  final partes = <ParteSupervisor, bool>{};
  final motivos = <ParteSupervisor, String>{};
  void marcar(ParteSupervisor p, bool ok, String m) {
    partes[p] = ok;
    if (!ok) motivos[p] = m;
  }

  marcar(ParteSupervisor.cambio, _dijoCambio(t), 'Diga que se hizo el cambio de pista.');
  marcar(
      ParteSupervisor.efectivo,
      buscarPalabra(t, const ['efectivo', 'efectiva', 'hecho', 'realizado', 'completado', 'listo', 'hizo', 'hicimos', 'terminado', 'efectuado'], tope: 1) >= 0,
      'Diga que ya se hizo efectivo.');
  marcar(ParteSupervisor.pista, buscarCifras(t, c.pistaNueva) >= 0, 'Diga la pista en uso: la ${c.pistaNueva}.');
  return RevisionPartes(partes, motivos);
}
