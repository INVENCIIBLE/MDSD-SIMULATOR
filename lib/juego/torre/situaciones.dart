// Situaciones: ejercicios cortos y prehechos para entrenar el orden de
// prioridad. Cada uno arma una escena fija (aviones, tirillas, pista), deja un
// tiempo para analizarla y luego compara las órdenes del controlador con las
// esperadas, en el orden esperado. Si se sale del orden, falla.
//
// Dart puro (sin Flutter) para poder probarlo con tests.

import 'dart:math';

import 'fraseologia.dart';
import 'motor_torre.dart';

/// Una orden que el ejercicio espera, en su turno.
class PasoEsperado {
  final String indicativo; // p. ej. JBU254
  final Clave tipo; // qué orden: retroceso, rodar, despegar, aproximacion…
  /// Cómo debe ser la orden; null = cualquiera.
  /// Retroceso: 'L' (largo), 'C' (corto) o 'N' (normal, ni largo ni corto).
  /// Rodar: letra del punto de espera, y debe ir solo por esa calle
  /// ('A' = «punto de espera alfa vía alfa»; vía charlie está mal).
  final String? variante;
  /// Pasos seguidos con el mismo grupo (no null) pueden darse en cualquier
  /// orden entre sí; el siguiente paso fuera del grupo espera a que estén todos.
  final int? grupo;

  /// Retroceso largo ('L') o corto ('C').
  const PasoEsperado(this.indicativo, String retroceso)
      : tipo = Clave.retroceso,
        variante = retroceso,
        grupo = null;

  /// Cualquier otra orden (y retroceso sin exigir largo ni corto).
  const PasoEsperado.orden(this.indicativo, this.tipo, {this.variante, this.grupo});

  String describir() => '${indicativoEscrito(indicativo)}: ${nombreOrden(tipo, variante)}';
}

/// Cómo se le dice a cada tipo de orden en el resultado.
String nombreOrden(Clave tipo, [String? variante]) {
  switch (tipo) {
    case Clave.retroceso:
      return switch (variante) {
        'L' => 'retroceso largo',
        'C' => 'retroceso corto',
        'N' => 'retroceso normal (ni largo ni corto)',
        _ => 'retroceso',
      };
    case Clave.rodar:
      if (variante != null) {
        final c = calleHablada(variante);
        return 'rodaje al punto de espera $c vía $c';
      }
      return 'rodaje';
    case Clave.despegar:
      return 'despegue';
    case Clave.aterrizar:
      return 'autorización de aterrizaje';
    case Clave.aproximacion:
      return 'continuar aproximación';
    case Clave.alinear:
      return 'rodar a posición y mantener';
    case Clave.listoDespegue:
      return '¿listo para despegue?';
    default:
      return tipo.name;
  }
}

/// El tipo de orden (una [Clave]) según lo que el motor hizo con ella.
Clave? claveDeAccion(Accion? a) {
  switch (a) {
    case Accion.retroceso:
      return Clave.retroceso;
    case Accion.rodar:
      return Clave.rodar;
    case Accion.despegar:
      return Clave.despegar;
    case Accion.aterrizar:
      return Clave.aterrizar;
    case Accion.continuarAprox:
      return Clave.aproximacion;
    case Accion.alinear:
      return Clave.alinear;
    case Accion.continuarRodaje:
      return Clave.continuar;
    case Accion.mantener:
      return Clave.mantener;
    case Accion.abandonar:
      return Clave.abandonar;
    case Accion.idaAlAire:
      return Clave.idaAlAire;
    case Accion.contacte:
      return Clave.contacte;
    case Accion.giro180:
      return Clave.giro180;
    case Accion.expedite:
      return Clave.expedite;
    case Accion.transitoVista:
      return Clave.vista;
    case Accion.listoDespegue:
      return Clave.listoDespegue;
    case Accion.ninguna:
    case null:
      return null;
  }
}

/// Órdenes que mueven al avión: si un avión al que todavía le falta su paso
/// recibe una de estas que no es la esperada, el ejercicio falla. Las demás
/// (QNH, ¿tiene el tránsito a la vista?, ¿listo para despegue?…) no cuentan.
const Set<Clave> _ordenesPrincipales = {
  Clave.retroceso,
  Clave.rodar,
  Clave.despegar,
  Clave.aterrizar,
  Clave.aproximacion,
  Clave.alinear,
};

class Situacion {
  final String id, titulo, descripcion, imagen;
  final int segundosAnalisis, segundosLimite;
  final List<String> pistas; // pistas posibles; se elige una al azar

  /// Pone los aviones y las tirillas en el motor (vacío, sin tráfico).
  final void Function(MotorTorre m) preparar;

  /// Órdenes esperadas, en orden, según la pista en uso.
  final List<PasoEsperado> Function(String pista) esperado;

  const Situacion({
    required this.id,
    required this.titulo,
    required this.descripcion,
    required this.imagen,
    required this.preparar,
    required this.esperado,
    this.pistas = const ['18', '36'],
    this.segundosAnalisis = 20,
    this.segundosLimite = 90,
  });

  /// Config del motor para este ejercicio: sin tráfico automático. Cada
  /// aerolínea habla y entiende solo su idioma, como en el turno (pedido de
  /// wellington, 2026-12-14): hablarle en el otro es falta y no cumple.
  ConfigTorre config(String pista, {int horaInicio = 12 * 3600}) => ConfigTorre(
        pistaEnUso: pista,
        traficoAutomatico: false,
        idiomaPorAerolinea: true,
        horaInicio: horaInicio,
      );

  String pistaAlAzar([Random? rnd]) => pistas[(rnd ?? _azar).nextInt(pistas.length)];

  static final _azar = Random();
}

/// Resultado de un intento.
class ResultadoSituacion {
  final bool aprobado;
  final int puntaje; // 0 a 100
  final String motivo;
  final List<String> esperado, dicho;
  final List<String> desglose; // de dónde salen los puntos que faltan
  const ResultadoSituacion({
    required this.aprobado,
    required this.puntaje,
    required this.motivo,
    required this.esperado,
    required this.dicho,
    this.desglose = const [],
  });
}

/// Sigue un intento: recibe las órdenes ejecutadas y decide cuándo termina.
class EvaluadorSituacion {
  final Situacion situacion;
  final String pista;
  final List<PasoEsperado> pasos;
  final List<String> dicho = [];
  int hechos = 0;
  int noEntendidas = 0;
  double tiempo = 0; // segundos desde que terminó el análisis
  double? tCumplido; // cuándo se dio la última orden esperada
  ResultadoSituacion? resultado;

  EvaluadorSituacion(this.situacion, this.pista) : pasos = situacion.esperado(pista);

  bool get terminado => resultado != null;
  double get restante => max(0, situacion.segundosLimite - tiempo);

  /// Pasos ya cumplidos (mismo largo que [pasos]).
  late final List<bool> _cumplido = List.filled(pasos.length, false);

  /// Índices de los pasos que se pueden dar ahora: el primero sin cumplir y,
  /// si es de un grupo, los demás sin cumplir de ese mismo grupo seguido.
  List<int> get _turno {
    final i = _cumplido.indexOf(false);
    if (i < 0) return const [];
    final g = pasos[i].grupo;
    if (g == null) return [i];
    final r = <int>[];
    for (var k = i; k < pasos.length && pasos[k].grupo == g; k++) {
      if (!_cumplido[k]) r.add(k);
    }
    return r;
  }

  String _lista(List<int> idx) {
    final t = [for (final k in idx) '${indicativoEscrito(pasos[k].indicativo)} (${nombreOrden(pasos[k].tipo, pasos[k].variante)})'];
    return t.length == 1 ? t.first : '${t.sublist(0, t.length - 1).join(', ')} o ${t.last}';
  }

  static bool _varianteOk(PasoEsperado p, Orden o) {
    switch (p.tipo) {
      case Clave.retroceso:
        return (o.retroceso ?? 'N') == p.variante;
      case Clave.rodar:
        return o.esperaEn == p.variante && o.posicion == null && o.calles.every((c) => c == p.variante);
      default:
        return true;
    }
  }

  /// Tras cada [MotorTorre.ejecutar]: [ok] es lo que devolvió.
  void registrar(MotorTorre m, String texto, bool ok) {
    if (terminado) return;
    final o = m.ultimaOrden;
    if (!ok || o == null || o.indicativo == null) {
      noEntendidas++;
      return;
    }
    final tipo = claveDeAccion(m.ultimaAccion);
    if (tipo == null) return;
    final ind = o.indicativo!;
    final pendientes = [for (var k = 0; k < pasos.length; k++) if (!_cumplido[k] && pasos[k].indicativo == ind) k];
    final tipos = {for (final p in pasos) p.tipo};
    // Cuenta si es un tipo de orden que el ejercicio evalúa, o si es una orden
    // principal a un avión que todavía espera la suya.
    final cuenta = tipos.contains(tipo) || (pendientes.isNotEmpty && _ordenesPrincipales.contains(tipo));
    if (!cuenta || pendientes.isEmpty) return;
    final variante = switch (tipo) {
      Clave.retroceso => o.retroceso == 'L' ? 'largo' : (o.retroceso == 'C' ? 'corto' : 'sin largo ni corto'),
      Clave.rodar => [
          if (o.esperaEn != null) 'al punto de espera ${calleHablada(o.esperaEn!)}',
          if (o.posicion != null) 'a posición ${o.posicion}',
          if (o.calles.isNotEmpty) 'vía ${o.calles.map(calleHablada).join(', ')}',
        ].join(' '),
      _ => null,
    };
    dicho.add('${indicativoEscrito(ind)}: ${tipo == Clave.retroceso ? 'retroceso $variante' : '${nombreOrden(tipo)}${variante == null || variante.isEmpty ? '' : ' $variante'}'}');
    final turno = _turno;
    final suyo = turno.where((k) => pasos[k].indicativo == ind).toList();
    if (suyo.isEmpty) {
      if (tipos.length == 1 && tipos.first == Clave.retroceso) {
        _fallar(m, 'El primer retroceso era para ${turno.map((k) => indicativoEscrito(pasos[k].indicativo)).join(' o ')}, no para ${indicativoEscrito(ind)}.');
      } else {
        _fallar(m, 'Ahora tocaba ${_lista(turno)}, no ${indicativoEscrito(ind)} (${nombreOrden(tipo)}).');
      }
      return;
    }
    final p = pasos[suyo.first];
    if (p.tipo != tipo) {
      _fallar(m, '${indicativoEscrito(ind)} debía recibir ${nombreOrden(p.tipo, p.variante)}, no ${nombreOrden(tipo)}.');
      return;
    }
    if (p.variante != null && !_varianteOk(p, o)) {
      _fallar(m, '${indicativoEscrito(ind)} debía hacer ${nombreOrden(p.tipo, p.variante)}, no ${tipo == Clave.retroceso ? variante : (variante!.isEmpty ? 'otro rodaje' : 'rodaje $variante')}.');
      return;
    }
    _cumplido[suyo.first] = true;
    hechos++;
    if (hechos == pasos.length) tCumplido = tiempo;
  }

  /// Avanza el reloj del ejercicio (solo después del análisis).
  void tick(MotorTorre m, double dt) {
    if (terminado) return;
    tiempo += dt;
    if (m.terminado) {
      _fallar(m, m.motivoFin);
    } else if (tCumplido != null && tiempo - tCumplido! > 4) {
      // Unos segundos para ver arrancar los aviones y se cierra.
      final segundos = tCumplido!.round();
      final porTiempo = segundos > 30 ? ((segundos - 30) / 3).round() : 0;
      final porFaltas = 25 * m.faltas, porFrases = 5 * noEntendidas;
      final puntaje = (100 - porFaltas - porFrases - porTiempo).clamp(10, 100);
      String menos(int n) => n > 0 ? ' (−$n)' : '';
      resultado = ResultadoSituacion(
        aprobado: true,
        puntaje: puntaje,
        motivo: m.faltas > 0 ? 'Orden correcto, pero con ${m.faltas} falta(s).' : 'Orden de prioridad correcto.',
        esperado: [for (final p in pasos) p.describir()],
        dicho: List.of(dicho),
        desglose: [
          'Tiempo: $segundos s${menos(porTiempo)}${porTiempo > 0 ? ' · −1 cada 3 s pasados los 30 s' : ''}',
          'Frases no entendidas o rechazadas: $noEntendidas${menos(porFrases)}',
          'Faltas: ${m.faltas}${menos(porFaltas)}',
        ],
      );
    } else if (tiempo >= situacion.segundosLimite && tCumplido == null) {
      _fallar(m, 'Se acabó el tiempo.');
    }
  }

  void _fallar(MotorTorre m, String motivo) {
    resultado = ResultadoSituacion(
      aprobado: false,
      puntaje: 0,
      motivo: motivo,
      esperado: [for (final p in pasos) p.describir()],
      dicho: List.of(dicho),
    );
  }
}

/// Pone una salida en su puesto con la tirilla ya impresa y en el tablero.
Avion? _salidaLista(MotorTorre m, String codigo, String numero, String puesto, int minutos) {
  final al = aerolineaPorCodigo(codigo)!;
  final a = m.crearSalida(aerolinea: al, puesto: puesto, id: '$codigo$numero');
  final t = m.tira(a?.id ?? '');
  if (t != null) {
    t.impresa = true;
    final x = (m.minutosReloj + minutos) % 1440;
    t.hora = '${(x ~/ 60).toString().padLeft(2, '0')}${(x % 60).toString().padLeft(2, '0')}';
  }
  return a;
}

/// Deja correr el motor hasta que se cumpla [listo] (o pasen [maxSeg] s).
void _hasta(MotorTorre m, bool Function() listo, {double maxSeg = 900}) {
  for (var t = 0.0; t < maxSeg && !listo(); t += 0.5) {
    m.tick(0.5);
  }
}

/// Lo que se usó para armar la escena no cuenta: ni radio, ni puntos, ni faltas.
void _borrarPreparacion(MotorTorre m) {
  m.tomarTransmisiones();
  m.puntos = 0;
  m.faltas = 0;
  m.instruccionesBuenas = 0;
}

/// Pone una llegada en final a [millas] NM con la tirilla ya impresa.
Avion? _llegadaLista(MotorTorre m, String codigo, String numero, String puesto, double millas) {
  final a = m.crearLlegada(aerolinea: aerolineaPorCodigo(codigo)!, puesto: puesto, distancia: millas * nm, id: '$codigo$numero');
  m.tira(a?.id ?? '')?.impresa = true;
  return a;
}

/// Los ejercicios disponibles, en el orden en que salen en el menú.
final List<Situacion> situaciones = [
  Situacion(
    id: 'retroceso_p14_p15',
    titulo: 'Retrocesos en P-14 y P-15',
    descripcion: 'Dos salidas vecinas piden retroceso casi a la vez. Según la pista en uso, decida quién va primero y '
        'quién hace retroceso largo o corto.',
    imagen: 'assets/situaciones/retroceso_p14_p15.png',
    preparar: (m) {
      _salidaLista(m, 'JBU', '254', 'P14', 32);
      _salidaLista(m, 'CMP', '242', 'P15', 35);
    },
    esperado: (pista) => pista == '18'
        ? const [PasoEsperado('JBU254', 'L'), PasoEsperado('CMP242', 'C')]
        : const [PasoEsperado('CMP242', 'L'), PasoEsperado('JBU254', 'C')],
  ),
  Situacion(
    id: 'final_espera_alfa',
    titulo: 'Final, punto de espera, rodaje y retroceso',
    descripcion: 'Un avión en final a 10 millas, uno en el punto de espera alfa, uno ya retrocedido en P-16 y otro '
        'pidiendo retroceso en L-1. Dé las instrucciones en el orden de prioridad correcto.',
    imagen: 'assets/situaciones/final_espera_alfa.png',
    pistas: const ['18'],
    preparar: (m) {
      // La escena se arma con el propio motor: el de alfa sale de P-18 y rueda
      // al punto de espera; el de P-16 retrocede. Luego se borra lo hablado.
      final alfa = _salidaLista(m, 'DWI', '537', 'P18', 20)!;
      m.ejecutar('dominican 537 push back and start up approved runway 18');
      _hasta(m, () => alfa.fase == Fase.listoRodar);
      m.ejecutar('dominican 537 taxi to holding point alfa runway 18 via alfa');
      _hasta(m, () => alfa.fase == Fase.puntoEspera);
      final p16 = _salidaLista(m, 'AVA', '119', 'P16', 25)!;
      m.ejecutar('avianca 119 retroceso y encendido aprobado pista 18');
      _hasta(m, () => p16.fase == Fase.listoRodar);
      _borrarPreparacion(m);
      _salidaLista(m, 'CMP', '242', 'L1', 30); // llama pidiendo retroceso
      _llegadaLista(m, 'JBU', '254', 'P13', 10); // llama en final
    },
    esperado: (pista) => const [
      // Continuar la aproximación y despegar al de alfa: cualquiera primero.
      PasoEsperado.orden('JBU254', Clave.aproximacion, grupo: 1),
      PasoEsperado.orden('DWI537', Clave.despegar, grupo: 1),
      PasoEsperado.orden('AVA119', Clave.rodar, variante: 'A'), // vía alfa; por charlie está mal
      PasoEsperado.orden('CMP242', Clave.retroceso, variante: 'N'), // normal: ni largo ni corto
    ],
  ),
];
