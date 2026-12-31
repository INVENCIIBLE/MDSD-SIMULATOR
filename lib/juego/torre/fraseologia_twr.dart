// Ejercicio «Fraseología de torre»: sale una situación y se dice la frase del
// Doc 4444 de la OACI, o se contesta la colación del piloto.
//
// Fuente única: PANS-ATM (Doc 4444) en español con la enmienda 2 (19/11/09),
// capítulo 12 y los párrafos citados del 4 y el 7. wellington prefirió esa
// edición a la adaptación boliviana (2026-12-30).

import 'dart:math';

import 'fraseologia.dart';

/// Grupo de preguntas: las fases de este ejercicio o los temas de
/// «Radiotelefonía», que usa la misma pantalla.
abstract interface class TemaFrases implements Enum {
  String get nombre;
}

enum FaseTwr implements TemaFrases {
  tierra('Encendido y rodaje'),
  salida('Despegue'),
  llegada('Circuito y aterrizaje'),
  avisos('Avisos'),
  colacion('Colaciones');

  @override
  final String nombre;
  const FaseTwr(this.nombre);
}

/// Algo que tiene que oírse. Vale cualquiera de las [formas].
class ParteTwr {
  final String nombre;
  final List<String> formas;
  const ParteTwr(this.nombre, this.formas);
}

class PreguntaTwr {
  final String id;
  final TemaFrases fase;

  /// Párrafo del documento.
  final String seccion;
  final String situacion;

  /// A quién se le habla, como se escribe («Copa 242»). Vacío si la
  /// respuesta no lleva distintivo de aeronave.
  final String indicativo;

  /// Lo que dijo el piloto (vacío = no ha dicho nada).
  final String piloto;

  /// En las colaciones, lo que la torre le había dicho.
  final String instruccion;
  /// Vacío = es de reglamento: solo se contesta eligiendo.
  final List<ParteTwr> partes;

  /// Palabras que aquí son falta, además de las órdenes que no tocan.
  final List<String> noDecir;

  /// El documento fija el orden (autorización condicional).
  final bool enOrden;
  final String modelo;
  final String nota;

  /// Tres frases equivocadas, para elegir entre cuatro.
  final List<String> malas;

  const PreguntaTwr({
    required this.id,
    required this.fase,
    required this.seccion,
    required this.situacion,
    required this.indicativo,
    required this.partes,
    required this.modelo,
    this.piloto = '',
    this.instruccion = '',
    this.noDecir = const [],
    this.enOrden = false,
    this.nota = '',
    this.malas = const [],
  });

  bool get hablada => partes.isNotEmpty;

  /// Las cuatro para elegir, mezcladas; la correcta es [modelo].
  List<String> opciones(Random azar) => [modelo, ...malas]..shuffle(azar);
}

/// Lo que cambia de un ejercicio a otro en la pantalla de frases.
class EjercicioFrases {
  final String titulo, intro, documento, fuente;
  final List<TemaFrases> temas;

  /// Tablas para estudiar, por tema.
  final Map<TemaFrases, String> apuntes;
  final bool elegirPrimero;
  final List<PreguntaTwr> Function(Random azar) banco;

  /// Una ronda: el tema entero, o doce mezcladas si es null.
  final List<PreguntaTwr> Function(TemaFrases? tema, Random azar, bool soloHabladas) armar;

  const EjercicioFrases({
    required this.titulo,
    required this.intro,
    required this.documento,
    required this.fuente,
    required this.temas,
    required this.banco,
    required this.armar,
    this.apuntes = const {},
    this.elegirPrimero = false,
  });
}

const ejercicioFraseologia = EjercicioFrases(
  titulo: 'Fraseología de torre',
  intro: 'Lea la situación y diga la frase, siempre con el distintivo, o elíjala entre cuatro. La que falle vuelve al final.',
  documento: 'Doc 4444',
  fuente: 'Frases del Doc 4444 (PANS-ATM) de la OACI, enmienda 2 del 19/11/09. Hay ediciones más nuevas: confirme con la norma vigente.',
  temas: FaseTwr.values,
  banco: bancoTwr,
  armar: _armar,
);

List<PreguntaTwr> _armar(TemaFrases? tema, Random azar, bool soloHabladas) => armarTwr(fase: tema, azar: azar);

class RevisionTwr {
  /// Nombre, si está bien y el motivo si no.
  final List<(String, bool, String?)> partes;
  const RevisionTwr(this.partes);
  bool get completa => partes.every((p) => p.$2);
}

// ---------------------------------------------------------------------------
// Revisión
// ---------------------------------------------------------------------------

/// No cambian la instrucción: se quitan de lo oído y de lo esperado. Las
/// marcas también, porque «A320», «Airbus 320» y «el 320» son el mismo avión.
const _relleno = {
  'a', 'al', 'de', 'del', 'el', 'en', 'la', 'las', 'los', 'para', 'por', 'su', 'un', 'una', 'y', 'favor', //
  'airbus', 'boeing', 'embraer', 'b', 'e',
};

const _iguales = {'alpha': 'alfa', 'sigue': 'siga', 'bia': 'via'};

bool _cifras(String p) => RegExp(r'^~?\d+$').hasMatch(p);

/// Palabras que cuentan, con los números cifra por cifra: «18», «dieciocho» y
/// «uno ocho» son lo mismo. «~» marca la cifra que sigue dentro del mismo
/// número, para no encontrar «18» dentro de «180» ni «4» dentro de «14».
List<String> _palabras(String texto) {
  final t = palabrasConCifras(texto);
  final r = <String>[];
  for (var i = 0; i < t.length; i++) {
    final p = _iguales[t[i]] ?? t[i];
    if (_cifras(p)) {
      for (var k = 0; k < p.length; k++) {
        r.add(k == 0 ? p[k] : '~${p[k]}');
      }
      continue;
    }
    final entreCifras = i > 0 && _cifras(t[i - 1]) && i + 1 < t.length && _cifras(t[i + 1]);
    if (entreCifras && const {'decimal', 'punto', 'coma'}.contains(p)) continue;
    if (!_relleno.contains(p)) r.add(p);
  }
  return r;
}

/// Se parecen, pero no significan lo mismo.
const _distintas = {'repita', 'repito'};

/// Una letra de diferencia en palabras largas es cosa del micrófono; las
/// cifras tienen que ser iguales.
bool _igual(String oida, String esperada) {
  if (_cifras(oida) || _cifras(esperada)) return oida.replaceAll('~', '') == esperada.replaceAll('~', '');
  if (_distintas.contains(oida) && _distintas.contains(esperada)) return oida == esperada;
  return oida == esperada || (esperada.length >= 5 && distanciaPalabras(oida, esperada, 1) <= 1);
}

/// Dónde termina [frase] dentro de [oido] a partir de [desde]; -1 si no está
/// o si va negada («no cruce»).
int _buscar(List<String> oido, String frase, [int desde = 0]) {
  final f = _palabras(frase);
  for (var i = desde; i + f.length <= oido.length; i++) {
    if (oido[i].startsWith('~') || (i > 0 && oido[i - 1] == 'no')) continue;
    var k = 0;
    while (k < f.length && _igual(oido[i + k], f[k])) {
      k++;
    }
    if (k < f.length) continue;
    final fin = i + k;
    if (fin < oido.length && oido[fin].startsWith('~')) continue;
    return fin;
  }
  return -1;
}

/// Órdenes que cambian lo que hace el avión: decirlas cuando no tocan es
/// falta aunque lo demás esté bien.
const _criticas = [
  'autorizado a despegar', 'autorizado para aterrizar', 'autorizado para toque', 'cruce pista', 'ruede a posición', 'ida al aire', //
  'aborte despegue', 'cancele despegue', 'despegue inmediato', 'retroceso aprobado', 'encendido de motores aprobado',
  'correcto', 'negativo',
];

/// El número basta (el micrófono falla con los nombres), pero otra aerolínea
/// delante del número es otro avión.
bool _indicativoBien(List<String> oido, String indicativo) {
  final numero = indicativo.split(' ').last;
  final cifras = _palabras(numero).length;
  for (var fin = _buscar(oido, numero); fin >= 0; fin = _buscar(oido, numero, fin - cifras + 1)) {
    final antes = ' ${oido.take(fin - cifras).join(' ')}';
    bool dice(Aerolinea a) => a.alias.any((x) => antes.endsWith(' ${_palabras(x).join(' ')}'));
    final otra = aerolineas.any((a) => !indicativo.startsWith(a.nombre) && dice(a));
    final propia = aerolineas.any((a) => indicativo.startsWith(a.nombre) && dice(a));
    if (propia || !otra) return true;
  }
  return false;
}

RevisionTwr revisarTwr(PreguntaTwr q, String texto) {
  final oido = _palabras(texto);
  final modelo = _palabras(q.modelo);
  final r = <(String, bool, String?)>[
    if (q.indicativo.isNotEmpty) ('Distintivo: ${q.indicativo}', _indicativoBien(oido, q.indicativo), 'falta o es otro'),
  ];
  var desde = 0;
  for (final p in q.partes) {
    var fin = -1;
    for (final f in p.formas) {
      fin = _buscar(oido, f, desde);
      if (fin >= 0) break;
    }
    if (q.enOrden && fin >= 0) desde = fin;
    final enOtroLado = q.enOrden && p.formas.any((f) => _buscar(oido, f) >= 0);
    r.add((p.nombre, fin >= 0, enOtroLado ? 'va en otro orden' : 'no se oyó'));
  }
  for (final c in [..._criticas, ...q.noDecir]) {
    if (_buscar(oido, c) >= 0 && _buscar(modelo, c) < 0) r.add(('Dijo «$c»', false, 'no toca aquí'));
  }
  return RevisionTwr(r);
}

/// Como lo lee la voz: los números cifra por cifra.
String habladoTwr(String texto) => texto
    .replaceAll('3000', 'tres mil')
    .replaceAll('4000', 'cuatro mil')
    .replaceAllMapped(RegExp(r'(\d)\.(\d)'), (m) => '${m[1]} decimal ${m[2]}')
    .replaceAllMapped(RegExp(r'\d+'), (m) => numeroHablado(m[0]!));

// ---------------------------------------------------------------------------
// Banco
// ---------------------------------------------------------------------------

class _Datos {
  final String avion, otro, avioneta, tipo, pista, viento, nudos, qnh;
  const _Datos(this.avion, this.otro, this.avioneta, this.tipo, this.pista, this.viento, this.nudos, this.qnh);

  factory _Datos.alAzar(Random r) {
    T uno<T>(List<T> l) => l[r.nextInt(l.length)];
    // Todos hablan español en el simulador.
    final aviones = ['Copa 242', 'Avianca 121', 'Iberia 6501', 'Sky High 717', 'República 651']..shuffle(r);
    final pista = uno(['18', '36']);
    return _Datos(aviones[0], aviones[1], uno(['Hotel India 1099', 'Hotel India 565', 'Hotel India 303']), uno(['Airbus 320', 'Boeing 737', 'Embraer 190']), pista,
        pista == '18' ? uno(['150', '170', '190']) : uno(['340', '350', '010']), uno(['8', '12', '15']), uno(['29.92', '29.95', '30.01']));
  }

  /// Punto de espera de las salidas (README, «Supuestos por confirmar»).
  String get espera => pista == '18' ? 'alfa' : 'delta';
  String get otraPista => pista == '18' ? '36' : '18';
}

ParteTwr _p(String frase, [List<String> otras = const []]) => ParteTwr(frase, [frase, ...otras]);

PreguntaTwr _frase(String id, FaseTwr fase, String seccion, String a, String situacion, List<ParteTwr> partes, String modelo,
        {String piloto = '', bool enOrden = false, String nota = '', required List<String> malas}) =>
    PreguntaTwr(
        malas: [for (final m in malas) '$a, $m${m.endsWith('?') ? '' : '.'}'],
        id: id, fase: fase, seccion: seccion, indicativo: a, situacion: situacion, partes: partes, modelo: '$a, $modelo.', piloto: piloto, enOrden: enOrden, nota: nota);

const _consignaColacion = 'Escuche la colación. Si está bien, diga «correcto»; si no, «negativo» y repita lo que falló.';

/// Colación: [bien] dice si el piloto repitió lo correcto; [confundida] es la
/// instrucción equivocada que sale entre las opciones.
PreguntaTwr _colacion(String id, String seccion, String a, String instruccion, bool bien, String buena, String mala, ParteTwr arreglo, String correccion,
        {String nota = '', required String confundida}) =>
    PreguntaTwr(
      id: id,
      fase: FaseTwr.colacion,
      seccion: seccion,
      indicativo: a,
      situacion: _consignaColacion,
      instruccion: '$a, $instruccion.',
      piloto: '${bien ? buena : mala}, $a.',
      partes: bien ? [_p('correcto')] : [_p('negativo'), arreglo],
      modelo: bien ? '$a, correcto.' : '$a, negativo, repito, $correccion.',
      malas: [
        bien ? '$a, negativo, repito, $correccion.' : '$a, correcto.',
        '$a, correcto, $confundida.',
        '$a, negativo, repito, $confundida.',
      ],
      nota: bien ? 'Colacionó todo lo que tenía que colacionar.' : nota,
    );

List<PreguntaTwr> bancoTwr(Random r) {
  final d = _Datos.alAzar(r);
  final a = d.avion, o = d.otro, v = d.avioneta, p = d.pista;
  bool bien() => r.nextInt(3) == 0;
  const t = FaseTwr.tierra, s = FaseTwr.salida, l = FaseTwr.llegada, i = FaseTwr.avisos;
  final despegar = _p('autorizado a despegar');
  final aterrizar = _p('autorizado para aterrizar');
  final pista = _p('pista $p');

  return [
    // Encendido y rodaje
    _frase('encendido', t, '12.3.4.3 c)', a, 'Pide encender motores y no hay demora.', [_p('encendido de motores aprobado')], 'encendido de motores aprobado', piloto: 'Torre, $a, solicito encendido de motores.',
        malas: ['autorizado a encender', 'puede prender motores', 'retroceso aprobado']),
    _frase('encendido_hora', t, '12.3.4.3 e)', a, 'Pide encender, pero hay demora: calcula que podrá a las 14:35.', [_p('prevea encendido de motores'), _p('a las 14:35')],
        'prevea encendido de motores a las 14:35',
        piloto: 'Torre, $a, solicito encendido de motores.', nota: '«Prevea» avisa de la hora; todavía no autoriza.',
        malas: ['encendido de motores aprobado a las 14:35', 'encienda motores a las 14:35', 'espere, le llamo a las 14:35']),
    _frase('retroceso', t, '12.3.4.4 b)', a, 'Pide retroceso y detrás está libre.', [_p('retroceso aprobado')], 'retroceso aprobado', piloto: 'Torre, $a, solicito retroceso.',
        malas: ['autorizado para atrás', 'encendido de motores aprobado', 'ruede atrás con precaución']),
    _frase('retroceso_demora', t, '12.3.4.4 e)', a, 'Pide retroceso, pero habrá 10 minutos de demora por tránsito.', [_p('prevea 10 minutos de demora'), _p('debido a tránsito')],
        'prevea 10 minutos de demora debido a tránsito',
        piloto: 'Torre, $a, solicito retroceso.',
        malas: ['retroceso aprobado en 10 minutos', 'mantenga fuera de pista 10 minutos', 'espere un rato, hay tránsito']),
    _frase('remolque', t, '12.3.4.5 b)', a, 'El remolcador pide llevar el avión a otra posición. Apruébelo por la calle delta.', [_p('remolque aprobado'), _p('vía delta')], 'remolque aprobado vía delta',
        malas: ['ruede vía delta', 'retroceso aprobado vía delta', 'autorizado a remolcar por delta']),
    _frase('info_salida', t, '12.3.4.6 d)', a, 'No hay ATIS. Pista $p, viento de ${d.viento} grados con ${d.nudos} nudos, QNH ${d.qnh} y 29 grados de temperatura.',
        [pista, _p('viento ${d.viento} grados ${d.nudos} nudos', ['viento ${d.viento} grados con ${d.nudos} nudos']), _p('QNH ${d.qnh}'), _p('temperatura 29')],
        'pista $p, viento ${d.viento} grados ${d.nudos} nudos, QNH ${d.qnh}, temperatura 29',
        piloto: 'Torre, $a, solicito información de salida.', enOrden: true, nota: 'Antes del rodaje los datos se dan en este orden (7.4.1.2.1).',
        malas: ['QNH ${d.qnh}, temperatura 29, pista $p, viento ${d.viento} grados ${d.nudos} nudos', 'viento ${d.viento} grados ${d.nudos} nudos, pista $p, temperatura 29, QNH ${d.qnh}', 'pista ${d.otraPista}, viento ${d.viento} grados ${d.nudos} nudos, QNH ${d.qnh}, temperatura 29']),
    _frase('rodaje', t, '12.3.4.7 c)', a, 'Pide rodaje. Mándelo al punto de espera ${d.espera} de la pista $p.', [_p('ruede a punto de espera ${d.espera}'), pista], 'ruede a punto de espera ${d.espera}, pista $p',
        piloto: 'Torre, $a, solicito rodaje.',
        malas: ['ruede a posición, pista $p', 'ruede a punto de espera ${d.espera}, pista ${d.otraPista}', 'siga hasta la pista $p']),
    _frase('ceda_paso', t, '12.3.4.7 t)', a, 'Va a coincidir en delta con $o, que viene por su derecha. Que $a lo deje pasar.', [_p('ceda paso a $o', ['ceda el paso a $o'])], 'ceda paso a $o a su derecha',
        malas: ['siga $o', 'mantenga fuera de pista por $o', 'pase antes que $o']),
    _frase('siga', t, '12.3.4.7 x)', a, '$o rueda delante hacia el mismo punto de espera. Que $a vaya detrás de él.', [_p('siga $o')], 'siga $o',
        malas: ['ceda paso a $o', 'ruede a posición detrás de $o', 'ruede con precaución, tránsito $o']),
    _frase('mas_lento', t, '12.3.4.7 cc)', a, 'Rueda demasiado rápido y la calle está mojada.', [_p('ruede más lento')], 'precaución, ruede más lento, calle de rodaje mojada',
        malas: ['expedite rodaje, calle de rodaje mojada', 'mantenga posición, calle de rodaje mojada', 'baje la velocidad, está resbaloso']),
    _frase('expedite', t, '12.3.4.7 aa)', a, 'Rueda despacio y tiene tránsito detrás. Que se apure.', [_p('expedite rodaje', ['expedite el rodaje'])], 'expedite rodaje, tránsito detrás',
        malas: ['ruede más lento, tránsito detrás', 'despegue inmediato, tránsito detrás', 'corra un poco, tránsito detrás']),
    _frase('mantenga_posicion', t, '12.3.4.8 b)', a, 'Está rodando y un vehículo se le cruza delante. Que se detenga donde está.', [_p('mantenga posición')], 'mantenga posición',
        nota: 'El piloto debe contestar «mantengo»; «recibido» no basta.',
        malas: ['mantenga escucha', 'mantenga fuera de pista $p', 'pare ahí un momento']),
    _frase('fuera_pista', t, '12.3.4.8 d)', a, 'Llega al punto de espera y hay tránsito en final. Que no entre a la pista $p.', [_p('mantenga fuera de pista $p')], 'mantenga fuera de pista $p',
        malas: ['ruede a posición y mantenga', 'mantenga pista $p', 'mantenga escucha, tránsito en pista $p']),
    _frase('regreso_pista', t, '12.3.4.7 o)', a, 'Acaba de aterrizar y pide volver rodando por la misma pista. Puede.', [_p('regreso por pista aprobado')], 'regreso por pista aprobado',
        piloto: 'Torre, $a, solicito regresar por pista.', nota: 'Es el «backtrack» del inglés.',
        malas: ['ruede a posición, pista $p', 'cruce pista $p', 'autorizado a dar la vuelta en la pista']),
    _frase('cruce_noche', t, '12.3.4.9 b)', 'Mike 22', 'Es de noche y desde la torre no se ve el tractor. La pista está libre: puede cruzar.', [_p('cruce pista $p'), _p('notifique pista libre')],
        'cruce pista $p, notifique pista libre',
        piloto: 'Torre, Mike 22, solicito cruzar pista $p.', nota: 'Si la torre no puede verlo, siempre se pide que notifique pista libre.',
        malas: ['cruce pista $p', 'mantenga fuera de pista $p, notifique pista libre', 'ruede a posición, notifique pista libre']),
    _frase('cruce_expedito', t, '12.3.4.9 c)', 'Mike 23', 'Puede cruzar, pero rápido: hay un ${d.tipo} a 4 millas en final.', [_p('expedite cruce pista $p'), _p('tránsito ${d.tipo}'), _p('4 millas final')],
        'expedite cruce pista $p, tránsito ${d.tipo}, 4 millas final',
        piloto: 'Torre, Mike 23, solicito cruzar pista $p.',
        malas: ['mantenga fuera de pista $p, tránsito ${d.tipo}, 4 millas final', 'cruce pista $p con precaución', 'despegue inmediato, tránsito ${d.tipo}, 4 millas final']),
    _frase('vehiculo', t, '12.2.6', 'Mike 22', 'El tractor pide moverse. Mándelo por la calle delta.', [_p('siga vía delta')], 'siga vía delta', nota: 'A los vehículos no se les dice «ruede», sino «siga».',
        malas: ['ruede vía delta', 'cruce vía delta', 'remolque aprobado vía delta']),

    // Despegue
    _frase('notifique_listo', s, '12.3.4.10 b)', a, 'Está en el punto de espera. Pídale que avise cuando esté preparado.', [_p('notifique listo')], 'notifique listo para salida',
        malas: ['¿listo para salida inmediata?', 'notifique en el aire', 'avíseme cuando pueda irse']),
    _frase('listo_inmediata', s, '12.3.4.10 d)', a, 'Hay un hueco corto antes del próximo tránsito. Pregúntele si puede salir ya.', [_p('listo para salida inmediata')], '¿listo para salida inmediata?',
        malas: ['despegue inmediato o abandone pista', 'notifique listo para salida', '¿puede irse rápido?']),
    _frase('posicion', s, '12.3.4.10 f)', a, 'Ya dijo que está listo, pero la pista la ocupa el que acaba de aterrizar. Que entre a la pista y espere.', [_p('ruede a posición y mantenga')], 'ruede a posición y mantenga',
        nota: 'Entrar a la pista no es autorización de despegue.',
        malas: ['mantenga fuera de pista $p', 'pista $p, autorizado a despegar', 'entre y espéreme ahí']),
    _frase('condicional', s, '12.2.7 y 12.3.4.10 i)', a, 'Usted y el piloto ven un ${d.tipo} en final corta. Que entre a la pista después de él.',
        [_p('detrás del ${d.tipo} en final corta'), _p('ruede a posición'), _p('detrás')], 'detrás del ${d.tipo} en final corta, ruede a posición detrás',
        enOrden: true, nota: 'Orden: identificación, condición, autorización y repetición breve de la condición.',
        malas: ['ruede a posición detrás del ${d.tipo} en final corta', 'detrás del ${d.tipo} en final corta, ruede a posición', 'ruede a posición y mantenga, tránsito ${d.tipo} en final corta']),
    _frase('despegue', s, '12.3.4.11 a)', a, 'Está en posición en la pista $p y no hay tránsito.', [pista, despegar], 'pista $p, autorizado a despegar', nota: 'Siempre con el número de la pista (7.9.3.3).',
        malas: ['autorizado a despegar', 'pista $p, autorizado para salir', 'pista ${d.otraPista}, autorizado a despegar']),
    _frase('inmediato_abandone', s, '12.3.4.11 c)', a, 'Lo autorizó a despegar y sigue parado en la pista, con tránsito acercándose. Que despegue ya o que salga de la pista.',
        [_p('despegue inmediato o abandone pista')], 'despegue inmediato o abandone pista',
        malas: ['despegue inmediato o mantenga fuera de pista', 'cancele despegue, abandone pista', 'aborte despegue, abandone pista']),
    _frase('inmediato_fuera', s, '12.3.4.11 d)', a, 'Está en el punto de espera, autorizado, y no entra. Que despegue ya o que se quede fuera.', [_p('despegue inmediato o mantenga fuera de pista')],
        'despegue inmediato o mantenga fuera de pista',
        malas: ['despegue inmediato o abandone pista', 'mantenga posición, cancele despegue', 'ruede a posición, prepare salida inmediata']),
    _frase('cancele', s, '12.3.4.11 e)', a, 'Lo autorizó a despegar, no ha empezado a correr, y entra un vehículo a la pista.',
        [_p('mantenga posición'), _p('cancele despegue'), _p('repito, cancele despegue'), _p('vehículo en la pista')], 'mantenga posición, cancele despegue, repito, cancele despegue, vehículo en la pista',
        enOrden: true, nota: 'Todavía no corría. Si ya corre, la frase es «aborte despegue».',
        malas: ['aborte despegue, $a, aborte despegue', 'mantenga fuera de pista, vehículo en la pista', 'cancele despegue, vehículo en la pista']),
    _frase('aborte', s, '12.3.4.11 g)', a, 'Ya va corriendo por la pista y entra un vehículo. Deténgalo.', [_p('aborte despegue')], 'aborte despegue, $a, aborte despegue',
        nota: 'Es para cuando ya empezó el recorrido. El piloto contesta «abortando».',
        malas: ['mantenga posición, cancele despegue, repito, cancele despegue', 'ida al aire, vehículo en la pista', 'abandone pista, vehículo en la pista']),
    _frase('rumbo_pista', s, '12.3.4.12 g)', a, 'Antes de despegar, indíquele que al salir no vire: que siga con el rumbo de la pista.', [_p('mantenga rumbo de pista', ['mantenga el rumbo de la pista'])],
        'mantenga rumbo de pista',
        malas: ['mantenga posición en pista', 'después del despegue, vire derecha', 'siga derecho al salir']),
    _frase('contacte_app', s, '12.3.1.3 a)', a, 'Ya está en el aire. Páselo con Aproximación en 119.3.', [_p('contacte aproximación', ['contacte Américas aproximación', 'contacte Las Américas aproximación']), _p('119.3')],
        'contacte Aproximación Las Américas 119.3',
        malas: ['mantenga escucha Aproximación Las Américas 119.3', 'contacte Aproximación Las Américas 121.9', 'cambio de frecuencia aprobado']),

    // Circuito y aterrizaje
    _frase('ingrese', l, '12.3.4.13 b)', v, 'Llega visual. Que entre a favor del viento para la pista $p. Viento ${d.viento} grados, ${d.nudos} nudos, QNH ${d.qnh}.',
        [_p('ingrese en tramo a favor del viento', ['ingrese a favor del viento']), pista, _p('viento ${d.viento} grados ${d.nudos} nudos', ['viento ${d.viento} grados con ${d.nudos} nudos']), _p('QNH ${d.qnh}')],
        'ingrese en tramo a favor del viento, pista $p, viento ${d.viento} grados ${d.nudos} nudos, QNH ${d.qnh}',
        piloto: 'Torre, $v, 5 millas al oeste, instrucciones para aterrizar.',
        malas: ['efectúe aproximación directa, pista $p, viento ${d.viento} grados ${d.nudos} nudos, QNH ${d.qnh}', 'ingrese en tramo a favor del viento, pista ${d.otraPista}, viento ${d.viento} grados ${d.nudos} nudos, QNH ${d.qnh}', 'ingrese en tramo básico, pista $p, viento ${d.viento} grados ${d.nudos} nudos, QNH ${d.qnh}']),
    _frase('numero_dos', l, '12.3.4.14 b)', v, 'Va segundo: delante hay un ${d.tipo} en final.', [_p('número 2'), _p('siga ${d.tipo}')], 'número 2, siga ${d.tipo} en final', piloto: 'Torre, $v, tramo a favor del viento.',
        malas: ['número 1, tránsito ${d.tipo} en final', 'ceda paso a ${d.tipo} en final', 'número 2, autorizado para aterrizar']),
    _frase('corta', l, '12.3.4.15 a)', v, 'Viene un avión rápido a 10 millas. Que $v acorte la aproximación.', [_p('efectúe aproximación corta')], 'efectúe aproximación corta',
        malas: ['efectúe aproximación larga', 'efectúe otro circuito', 'apúrese con el aterrizaje']),
    _frase('larga', l, '12.3.4.15 b)', v, 'Necesita más espacio con el que va delante. Que alargue.', [_p('efectúe aproximación larga', ['prolongue a favor del viento', 'prolongue tramo a favor del viento'])],
        'efectúe aproximación larga', nota: 'También vale «prolongue a favor del viento».',
        malas: ['efectúe aproximación corta', 'efectúe aproximación directa', 'váyase un poco más lejos']),
    _frase('notifique_final', l, '12.3.4.15 c)', v, 'Está a favor del viento. Pídale que avise cuando esté en final.', [_p('notifique en final')], 'notifique en final',
        malas: ['notifique en básico', 'continúe aproximación', 'notifique pista libre']),
    _frase('continue', l, '12.3.4.15 d)', a, 'Está en final y la pista sigue ocupada. Que continúe, avisado de que quizá tenga que irse al aire.', [_p('continúe aproximación'), _p('prepare posible ida al aire')],
        'continúe aproximación, prepare posible ida al aire',
        malas: ['autorizado para aterrizar, prepare posible ida al aire', 'ida al aire, pista ocupada', 'continúe aproximación, autorizado para aterrizar']),
    _frase('aterrizaje', l, '12.3.4.16 b) y 7.10.2', a, 'Está en final de la pista $p y la pista está libre.', [pista, aterrizar], 'pista $p, autorizado para aterrizar',
        nota: 'El documento dice «para aterrizar»; «a aterrizar» también se acepta aquí. Siempre con el número de la pista.',
        malas: ['autorizado para aterrizar', 'pista ${d.otraPista}, autorizado para aterrizar', 'pista $p libre, puede bajar']),
    _frase('toque', l, '12.3.4.16 c)', v, 'Hace prácticas y pide tocar y volver a salir. Puede.', [_p('autorizado para toque y despegue')], 'autorizado para toque y despegue', piloto: 'Torre, $v, solicito toque y despegue.',
        malas: ['autorizado para aproximación baja', 'efectúe aterrizaje completo', 'autorizado para aterrizar y salir']),
    _frase('completo', l, '12.3.4.16 d)', v, 'Pide toque y despegue, pero usted necesita que se quede en tierra.', [_p('efectúe aterrizaje completo')], 'efectúe aterrizaje completo',
        piloto: 'Torre, $v, solicito toque y despegue.',
        malas: ['autorizado para toque y despegue', 'efectúe otro circuito', 'negativo el toque, quédese abajo']),
    _frase('ida_al_aire', l, '12.3.4.18 a) y 7.4.1.4', a, 'Ya está autorizado y entra un vehículo a la pista.', [_p('ida al aire'), _p('vehículo en la pista')], 'ida al aire, vehículo en la pista',
        nota: 'Siempre se informa del obstáculo y de su posición.',
        malas: ['aborte despegue, vehículo en la pista', 'continúe aproximación, vehículo en la pista', 'ida al aire']),
    _frase('circulos', l, '12.3.4.17 b)', v, 'Tiene que demorarlo. Que dé vueltas por la derecha donde está.', [_p('vuele en círculos'), _p('derecha')], 'vuele en círculos derecha desde su posición actual',
        malas: ['circule el campo', 'efectúe otro circuito por la derecha', 'vuele en círculos izquierda desde su posición actual']),
    _frase('otro_circuito', l, '12.3.4.17 c)', v, 'Va muy pegado al de delante. Que dé otra vuelta completa al circuito.', [_p('efectúe otro circuito')], 'efectúe otro circuito',
        malas: ['vuele en círculos derecha desde su posición actual', 'efectúe aproximación larga', 'ida al aire']),
    _frase('expedite_pista', l, '12.3.4.20 c)', a, 'Aterrizó y sale despacio de la pista; $o viene a 3 millas.', [_p('expedite abandono de pista', ['expedite el abandono de la pista'])], 'expedite abandono de pista',
        malas: ['expedite cruce pista $p', 'despegue inmediato o abandone pista', 'regreso por pista aprobado']),
    _frase('contacte_tierra', l, '12.3.4.20 b)', a, 'Va a salir de la pista. Que al dejarla llame a control terrestre en 121.9.', [_p('abandonando pista', ['abandonando la pista']), _p('contacte control terrestre'), _p('121.9')],
        'abandonando pista contacte control terrestre 121.9',
        malas: ['abandonando pista contacte control terrestre 119.3', 'contacte Aproximación Las Américas 121.9', 'mantenga escucha control terrestre 121.9']),

    // Avisos
    _frase('estela', i, '12.3.4.19 e)', a, 'Aterriza detrás de un Airbus 330, pesado. Avísele del peligro.', [_p('precaución estela turbulenta')], 'precaución estela turbulenta de aeronave Airbus 330 que llega',
        malas: ['precaución chorro de reactor', 'precaución estela de Airbus 330', 'cuidado con el pesado de delante']),
    _frase('chorro', i, '12.3.4.19 f)', a, 'Va a pasar por detrás de un reactor con los motores acelerados.', [_p('precaución chorro de reactor', ['precaución chorro del reactor'])], 'precaución chorro de reactor',
        malas: ['precaución estela turbulenta', 'precaución obras de construcción', 'ojo con los motores de ese avión']),
    _frase('tren', i, '12.3.4.19 a)', a, 'Pidió una pasada para que le mire el tren, y desde la torre se ve abajo.', [_p('tren de aterrizaje aparentemente abajo')], 'tren de aterrizaje aparentemente abajo',
        nota: '«Aparentemente»: la torre no puede asegurar que esté blocado.',
        malas: ['tren de aterrizaje abajo y blocado', 'las ruedas aparentemente arriba', 'su tren está bien']),
    _frase('viento', i, '12.3.1.7 a)', a, 'Pide el viento: ${d.viento} grados, ${d.nudos} nudos.', [_p('viento ${d.viento} grados ${d.nudos} nudos', ['viento en superficie ${d.viento} grados ${d.nudos} nudos', 'viento ${d.viento} grados con ${d.nudos} nudos'])],
        'viento ${d.viento} grados ${d.nudos} nudos',
        piloto: 'Torre, $a, solicito viento.',
        malas: ['viento ${d.nudos} nudos', 'viento ${d.nudos} grados ${d.viento} nudos', 'viento en calma']),
    _frase('sin_transito', i, '12.3.1.6 b)', a, 'Pregunta si hay tránsito y nadie ha notificado.', [_p('ningún tránsito notificado')], 'ningún tránsito notificado', piloto: 'Torre, $a, ¿algún tránsito?',
        malas: ['no hay nadie por ahí', 'tránsito a la vista', 'contacto negativo']),
    _frase('frenado', i, '12.3.1.10 h)', a, 'Un ${d.tipo} que aterrizó a las 15:20 dijo que frenó regular. Páseselo.',
        [_p('eficacia de frenado notificada por ${d.tipo}'), _p('a las 15:20'), _p('mediana')], 'eficacia de frenado notificada por ${d.tipo} a las 15:20 mediana',
        nota: 'Se dice buena, mediana o escasa.',
        malas: ['eficacia de frenado notificada por ${d.tipo} a las 15:20 regular', 'eficacia de frenado notificada por ${d.tipo} a las 15:20 escasa', 'pista resbalosa según ${d.tipo} a las 15:20']),
    _frase('obras', i, '12.3.1.10 d)', a, 'Hay trabajos de construcción en la calle delta. Avísele.', [_p('precaución obras de construcción'), _p('delta')], 'precaución obras de construcción en calle delta',
        malas: ['calle delta cerrada', 'precaución chorro de reactor en calle delta', 'están trabajando en delta, vaya con cuidado']),

    // Colaciones
    _colacion('col_despegue', '4.5.7.5.1 b)', a, 'pista $p, autorizado a despegar', bien(), 'Pista $p, autorizado a despegar', 'Pista ${d.otraPista}, autorizado a despegar', pista, 'pista $p, autorizado a despegar',
        nota: 'Repitió la pista equivocada.',
        confundida: 'pista ${d.otraPista}, autorizado a despegar'),
    _colacion('col_aterrizaje', '4.5.7.5.1 b)', a, 'pista $p, autorizado para aterrizar', bien(), 'Pista $p, autorizado para aterrizar', 'Pista ${d.otraPista}, autorizado para aterrizar', pista,
        'pista $p, autorizado para aterrizar', nota: 'Repitió la pista equivocada.',
        confundida: 'pista ${d.otraPista}, autorizado para aterrizar'),
    _colacion('col_qnh', '4.5.7.5.1 c)', a, 'QNH ${d.qnh}', bien(), 'QNH ${d.qnh}', 'QNH 29.82', _p('QNH ${d.qnh}'), 'QNH ${d.qnh}', nota: 'El reglaje de altímetro se colaciona siempre.',
        confundida: 'QNH 29.82'),
    _colacion('col_nivel', '4.5.7.5.1 c)', a, 'ascienda para 3000 pies', bien(), 'Asciendo para 3000 pies', 'Asciendo para 4000 pies', _p('3000 pies', ['3000']), 'ascienda para 3000 pies', nota: 'Las instrucciones de nivel se colacionan siempre.',
        confundida: 'ascienda para 4000 pies'),
    _colacion('col_fuera', '4.5.7.5.1 b)', a, 'mantenga fuera de pista $p', bien(), 'Mantengo fuera de pista $p', 'Entrando a pista $p', _p('mantenga fuera de pista $p'), 'mantenga fuera de pista $p',
        nota: 'Entendió lo contrario: corríjalo de inmediato (4.5.7.5.2).',
        confundida: 'cruce pista $p'),
    _colacion('col_rodaje', '4.5.7.5.1 b)', a, 'ruede a punto de espera ${d.espera}, pista $p', bien(), 'Ruedo a punto de espera ${d.espera}, pista $p', 'Ruedo a punto de espera bravo, pista $p',
        _p('punto de espera ${d.espera}'), 'ruede a punto de espera ${d.espera}, pista $p', nota: 'Repitió otro punto de espera.',
        confundida: 'ruede a punto de espera bravo, pista $p'),
    _colacion('col_condicional', '12.3.4.10 k)', a, 'detrás del ${d.tipo} en final corta, ruede a posición detrás', bien(), 'Detrás del ${d.tipo} en final corta, rodando a posición detrás',
        'Rodando a posición', _p('detrás del ${d.tipo}'), 'detrás del ${d.tipo} en final corta, ruede a posición detrás', nota: 'Se comió la condición: iba a entrar delante del que aterriza.',
        confundida: 'ruede a posición'),
    PreguntaTwr(
      id: 'col_recibido',
      fase: FaseTwr.colacion,
      seccion: '12.3.4.8',
      indicativo: a,
      situacion: _consignaColacion,
      instruccion: '$a, mantenga posición.',
      piloto: 'Recibido, $a.',
      partes: [_p('mantenga posición')],
      modelo: '$a, negativo, repito, mantenga posición.',
      malas: ['$a, correcto.', '$a, correcto, continúe rodaje.', '$a, negativo, repito, continúe rodaje.'],
      nota: '«Recibido» no basta para «mantenga posición»: tiene que decir «mantengo».',
    ),
  ];
}

/// Todas las de una fase, o doce mezcladas (tres colaciones) si es null.
List<PreguntaTwr> armarTwr({TemaFrases? fase, Random? azar}) {
  final r = azar ?? Random();
  // Cada pregunta con su propio avión, pista y viento.
  final base = bancoTwr(r);
  final todas = [for (var k = 0; k < base.length; k++) bancoTwr(r)[k]]..shuffle(r);
  if (fase != null) return [for (final q in todas) if (q.fase == fase) q];
  return [...todas.where((q) => q.fase != FaseTwr.colacion).take(9), ...todas.where((q) => q.fase == FaseTwr.colacion).take(3)]..shuffle(r);
}
