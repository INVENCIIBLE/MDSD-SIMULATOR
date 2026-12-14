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
  final String retroceso; // 'L' (largo) o 'C' (corto)
  const PasoEsperado(this.indicativo, this.retroceso);

  String describir() => '${indicativoEscrito(indicativo)}: retroceso ${retroceso == 'L' ? 'largo' : 'corto'}';
}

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

  /// Config del motor para este ejercicio: sin tráfico automático y sin falta
  /// por idioma (lo que se evalúa es el orden).
  ConfigTorre config(String pista, {int horaInicio = 12 * 3600}) => ConfigTorre(
        pistaEnUso: pista,
        traficoAutomatico: false,
        idiomaPorAerolinea: false,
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

  /// Tras cada [MotorTorre.ejecutar]: [ok] es lo que devolvió.
  void registrar(MotorTorre m, String texto, bool ok) {
    if (terminado) return;
    final o = m.ultimaOrden;
    if (!ok || o == null || o.indicativo == null) {
      noEntendidas++;
      return;
    }
    if (!o.tiene(Clave.retroceso)) return; // otras órdenes no cuentan aquí
    final variante = o.retroceso == 'L' ? 'largo' : (o.retroceso == 'C' ? 'corto' : 'sin largo ni corto');
    dicho.add('${indicativoEscrito(o.indicativo!)}: retroceso $variante');
    if (hechos >= pasos.length) return;
    final p = pasos[hechos];
    if (o.indicativo != p.indicativo) {
      _fallar(m, 'El primer retroceso era para ${indicativoEscrito(p.indicativo)}, no para ${indicativoEscrito(o.indicativo!)}.');
      return;
    }
    if (o.retroceso != p.retroceso) {
      _fallar(m, '${indicativoEscrito(p.indicativo)} debía hacer retroceso ${p.retroceso == 'L' ? 'largo' : 'corto'}, no $variante.');
      return;
    }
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
      // Unos segundos para ver arrancar los retrocesos y se cierra.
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
];
