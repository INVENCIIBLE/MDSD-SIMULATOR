// Clase con instructor: mensajes entre el simulador del estudiante (que
// manda) y el panel del instructor.
//
// El simulador corre en la computadora del estudiante. Cada medio segundo le
// manda al instructor una «foto» con los aviones y las tiras; el instructor la
// pinta en su mapa (con un motor sin tráfico que solo sirve de espejo) y le
// manda órdenes: poner llegadas en final, dar puestos, hacer que un
// estacionado pida salida, ocupar o vaciar puestos, pausar.
//
// Dart puro (sin Flutter) para poder probarlo con tests.

import 'dart:math';

import 'fraseologia.dart';
import 'mdsd_datos.dart';
import 'motor_torre.dart';

/// Prefijo de las salas en el servidor de señalización de PeerJS.
const String prefijoSala = 'mdsd-sim-';

/// Código corto para la sala, sin letras que se confundan (0/O, 1/I/L).
String codigoSalaNuevo([Random? rnd]) {
  const letras = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  final r = rnd ?? Random();
  return List.generate(5, (_) => letras[r.nextInt(letras.length)]).join();
}

/// Lo que escribe el usuario («abc 12») tal como se usa («ABC12»).
String limpiarCodigo(String c) => c.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

/// Fila de un avión en la foto.
class FilaAvion {
  final String id, codigo, puesto, estado;
  final bool pesada, esLlegada, residente, puestoVisible;
  final Fase fase;
  final double x, y, rumbo, distFinal;
  /// Ejercicio guiado: puntos que le faltan de su guía (x, y, x, y…) y si
  /// está detenido por el instructor.
  final List<double> guia;
  final bool mantiene;
  const FilaAvion({
    required this.id,
    required this.codigo,
    required this.puesto,
    required this.estado,
    required this.pesada,
    required this.esLlegada,
    required this.residente,
    required this.puestoVisible,
    required this.fase,
    required this.x,
    required this.y,
    required this.rumbo,
    required this.distFinal,
    this.guia = const [],
    this.mantiene = false,
  });

  List<Object> aJson() => [
        id, codigo, puesto, estado, pesada ? 1 : 0, esLlegada ? 1 : 0, residente ? 1 : 0, puestoVisible ? 1 : 0, fase.index, //
        x.round(), y.round(), (rumbo * 100).round() / 100, distFinal.round(),
        [for (final g in guia) g.round()], mantiene ? 1 : 0,
      ];

  static FilaAvion deJson(List<dynamic> j) => FilaAvion(
        id: '${j[0]}',
        codigo: '${j[1]}',
        puesto: '${j[2]}',
        estado: '${j[3]}',
        pesada: j[4] == 1,
        esLlegada: j[5] == 1,
        residente: j[6] == 1,
        puestoVisible: j[7] == 1,
        fase: Fase.values[(j[8] as num).toInt().clamp(0, Fase.values.length - 1)],
        x: (j[9] as num).toDouble(),
        y: (j[10] as num).toDouble(),
        rumbo: (j[11] as num).toDouble(),
        distFinal: (j[12] as num).toDouble(),
        guia: j.length > 13 ? [for (final g in j[13] as List) (g as num).toDouble()] : const [],
        mantiene: j.length > 14 && j[14] == 1,
      );

  /// En tierra y quieto en su puesto: puede pedir salida.
  bool get estacionado => fase == Fase.estacionado;
  bool get enElAire => fase == Fase.enFinal || fase == Fase.frustrada || fase == Fase.enVuelo;
}

/// Tránsito VFR en la foto (solo lo que hace falta para pintarlo).
class FilaVfr {
  final String id, tipo;
  final bool desdeOeste;
  final double x, y, rumbo, altitud;
  final String fase;
  /// Ejercicio guiado: habla inglés, está en espera visual y hacia dónde va su vector.
  final bool ingles, espera;
  final List<double> vector; // [x, y] o vacío
  const FilaVfr({
    required this.id,
    required this.tipo,
    required this.desdeOeste,
    required this.x,
    required this.y,
    required this.rumbo,
    required this.altitud,
    this.fase = '',
    this.ingles = false,
    this.espera = false,
    this.vector = const [],
  });

  List<Object> aJson() => [
        id, tipo, desdeOeste ? 1 : 0, x.round(), y.round(), (rumbo * 100).round() / 100, altitud.round(), fase, //
        ingles ? 1 : 0, espera ? 1 : 0, [for (final g in vector) g.round()],
      ];

  static FilaVfr deJson(List<dynamic> j) => FilaVfr(
        id: '${j[0]}',
        tipo: '${j[1]}',
        desdeOeste: j[2] == 1,
        x: (j[3] as num).toDouble(),
        y: (j[4] as num).toDouble(),
        rumbo: (j[5] as num).toDouble(),
        altitud: (j[6] as num).toDouble(),
        fase: j.length > 7 ? '${j[7]}' : '',
        ingles: j.length > 8 && j[8] == 1,
        espera: j.length > 9 && j[9] == 1,
        vector: j.length > 10 ? [for (final g in j[10] as List) (g as num).toDouble()] : const [],
      );
}

/// Versión de los mensajes de la clase. Súbala cuando el instructor y el
/// estudiante tengan que ir a la par: el que va atrás recarga su página solo.
const versionClase = 2;

/// Estado del turno del estudiante, tal como lo ve el instructor.
class FotoClase {
  final String pista, hora;
  final int puntos, faltas, vientoDir, vientoVel;
  final int qnh; // centésimas de pulgada
  final bool pausa, terminado;
  final String motivoFin;
  final double tiempo;
  final List<FilaAvion> aviones;
  final List<Tira> tiras;
  final P? choque;
  final bool barraDelta;
  final int rnav; // partes de la RNAV 18 encendidas (máscara)
  final int rnav36; // partes de la RNAV 36 encendidas (máscara)
  final List<FilaVfr> vfr;
  final bool vfrAutomatico;
  final bool guiado; // ejercicio guiado: el instructor mueve los aviones
  /// Falso si la foto viene de una versión vieja del simulador, que no conoce
  /// el ejercicio guiado (el estudiante no ha recargado la página).
  final bool sabeGuiado;
  /// Versión de la clase que corre quien mandó la foto ([versionClase]).
  final int version;
  const FotoClase({
    required this.pista,
    required this.hora,
    required this.puntos,
    required this.faltas,
    required this.vientoDir,
    required this.vientoVel,
    this.qnh = 2992,
    required this.pausa,
    required this.terminado,
    required this.motivoFin,
    required this.tiempo,
    required this.aviones,
    required this.tiras,
    this.choque,
    this.barraDelta = true,
    this.rnav = 0x1f,
    this.rnav36 = 0x3f,
    this.vfr = const [],
    this.vfrAutomatico = false,
    this.guiado = false,
    this.sabeGuiado = true,
    this.version = versionClase,
  });

  static FotoClase de(MotorTorre m, {bool pausa = false}) => FotoClase(
        pista: m.enUso.nombre,
        hora: m.horaTexto,
        puntos: m.puntos,
        faltas: m.faltas,
        vientoDir: m.vientoDir,
        vientoVel: m.vientoVel,
        qnh: m.qnh,
        pausa: pausa,
        terminado: m.terminado,
        motivoFin: m.motivoFin,
        tiempo: m.tiempo,
        choque: m.posChoque,
        barraDelta: m.barraDelta,
        rnav: m.rnav.mascara,
        rnav36: m.rnav36.mascara,
        vfrAutomatico: m.vfrAutomatico,
        guiado: m.guiado,
        vfr: [
          for (final v in m.vfr)
            if (!v.fuera)
              FilaVfr(
                id: v.id,
                tipo: v.tipo.codigo,
                desdeOeste: v.desdeOeste,
                x: v.pos.x,
                y: v.pos.y,
                rumbo: v.rumbo,
                altitud: v.altitud,
                fase: v.fase.name,
                ingles: v.ingles,
                espera: v.espera || (!v.manual && (v.fase == FaseVfr.esperaFuera || v.fase == FaseVfr.enReporte || v.fase == FaseVfr.esperaTransito)),
                vector: v.manual && !v.espera && v.vector != null ? [v.vector!.x, v.vector!.y] : const [],
              ),
        ],
        aviones: [
          for (final a in m.aviones)
            if (!a.fuera)
              FilaAvion(
                id: a.id,
                codigo: a.aerolinea.codigo,
                puesto: a.puesto,
                estado: m.descripcionFase(a),
                pesada: a.pesada,
                esLlegada: a.esLlegada,
                residente: a.residente,
                puestoVisible: m.puestoConocido(a),
                fase: a.fase,
                x: a.pos.x,
                y: a.pos.y,
                rumbo: a.rumbo,
                distFinal: a.distFinal,
                guia: a.guiaFin == 'empalme' ? const [] : [for (final g in a.guia) ...[g.x, g.y]],
                mantiene: a.mantener,
              ),
        ],
        tiras: List.of(m.tiras),
      );

  Map<String, dynamic> aJson() => {
        't': 'foto',
        'pista': pista,
        'hora': hora,
        'puntos': puntos,
        'faltas': faltas,
        'viento': [vientoDir, vientoVel],
        'qnh': qnh,
        'pausa': pausa,
        'fin': terminado,
        'motivo': motivoFin,
        'tiempo': tiempo.round(),
        if (choque != null) 'choque': [choque!.x.round(), choque!.y.round()],
        'barra': barraDelta,
        'rnav': rnav,
        'rnav36': rnav36,
        'av': [for (final a in aviones) a.aJson()],
        'vfr': [for (final v in vfr) v.aJson()],
        'vfrAuto': vfrAutomatico,
        'guiado': guiado,
        'ver': version,
        'ti': [
          for (final t in tiras) [t.id, t.esLlegada ? 1 : 0, t.tipo, t.pesada ? 1 : 0, t.origen, t.destino, t.puesto, t.impresa ? 1 : 0, t.puestoVisible ? 1 : 0, t.hora, t.gndDep, t.cfl, t.opText],
        ],
      };

  static FotoClase deJson(Map<String, dynamic> j) {
    final v = (j['viento'] as List?) ?? const [180, 0];
    final c = j['choque'] as List?;
    return FotoClase(
      pista: '${j['pista'] ?? '18'}',
      hora: '${j['hora'] ?? '0000'}',
      puntos: (j['puntos'] as num?)?.toInt() ?? 0,
      faltas: (j['faltas'] as num?)?.toInt() ?? 0,
      vientoDir: (v[0] as num).toInt(),
      vientoVel: (v[1] as num).toInt(),
      qnh: (j['qnh'] as num?)?.toInt() ?? 2992,
      pausa: j['pausa'] == true,
      terminado: j['fin'] == true,
      motivoFin: '${j['motivo'] ?? ''}',
      tiempo: (j['tiempo'] as num?)?.toDouble() ?? 0,
      choque: c == null ? null : P((c[0] as num).toDouble(), (c[1] as num).toDouble()),
      barraDelta: j['barra'] != false,
      rnav: (j['rnav'] as num?)?.toInt() ?? 0x1f,
      rnav36: (j['rnav36'] as num?)?.toInt() ?? 0x3f,
      aviones: [for (final a in (j['av'] as List? ?? const [])) FilaAvion.deJson(a as List)],
      vfr: [for (final v in (j['vfr'] as List? ?? const [])) FilaVfr.deJson(v as List)],
      vfrAutomatico: j['vfrAuto'] == true,
      guiado: j['guiado'] == true,
      sabeGuiado: j.containsKey('guiado'),
      version: (j['ver'] as num?)?.toInt() ?? 1,
      tiras: [
        for (final t in (j['ti'] as List? ?? const []))
          Tira(
            id: '${t[0]}',
            esLlegada: t[1] == 1,
            tipo: '${t[2]}',
            pesada: t[3] == 1,
            origen: '${t[4]}',
            destino: '${t[5]}',
            puesto: '${t[6]}',
            impresa: t[7] == 1,
            puestoVisible: t[8] == 1,
            hora: '${t[9]}',
            gndDep: t.length > 10 ? '${t[10]}' : 'PENDING',
            cfl: t.length > 11 ? '${t[11]}' : '',
            opText: t.length > 12 ? '${t[12]}' : '',
          ),
      ],
    );
  }

  /// Copia la foto en el motor espejo del instructor (solo para pintar).
  void aplicar(MotorTorre m) {
    m.aviones
      ..clear()
      ..addAll([
        for (final (i, f) in aviones.indexed)
          Avion(
            id: f.id,
            aerolinea: aerolineaPorCodigo(f.codigo) ?? aerolineas.first,
            pesada: f.pesada,
            esLlegada: f.esLlegada,
            orden: i,
            fase: f.fase,
            pos: P(f.x, f.y),
            rumbo: f.rumbo,
            puesto: f.puesto,
            pista: m.enUso,
          )
            ..residente = f.residente
            ..distFinal = f.distFinal
            ..mantener = f.mantiene
            ..guia = [for (var k = 0; k + 1 < f.guia.length; k += 2) P(f.guia[k], f.guia[k + 1])],
      ]);
    m.tiras
      ..clear()
      ..addAll(tiras);
    m.vfr
      ..clear()
      ..addAll([
        for (final f in vfr)
          TransitoVfr(
            id: f.id,
            nombre: f.id,
            habladoEs: f.id,
            tipo: tipoVfrPorCodigo(f.tipo) ?? tiposVfr.first,
            ingles: f.ingles,
            desdeOeste: f.desdeOeste,
            yRuta: f.y,
            pos: P(f.x, f.y),
            rumbo: f.rumbo,
            altitud: f.altitud,
            velCrucero: caminoCruceVfr / m.config.duracionCruceVfr,
          )
            ..espera = f.espera
            ..vector = f.vector.length == 2 ? P(f.vector[0], f.vector[1]) : null,
      ]);
    m.guiado = guiado;
    m.tiempo = tiempo;
    m.puntos = puntos;
    m.faltas = faltas;
    m.vientoDir = vientoDir;
    m.vientoVel = vientoVel;
    m.qnh = qnh;
    m.posChoque = choque;
    m.barraDelta = barraDelta;
    m.rnav.mascara = rnav;
    m.rnav36.mascara = rnav36;
    m.terminado = terminado;
    m.motivoFin = motivoFin;
  }

  /// Puestos con avión, y los prometidos a una llegada.
  Set<String> get puestosOcupados => {
        for (final a in aviones)
          if (a.fase == Fase.estacionado || a.fase == Fase.enPuesto || a.fase == Fase.retrocediendo) a.puesto,
      };
  Set<String> get puestosDeLlegadas => {
        for (final a in aviones)
          if (a.esLlegada && a.fase != Fase.estacionado && a.puesto.isNotEmpty) a.puesto,
      };
}

// ---------------------------------------------------------------------------
// Órdenes del instructor
// ---------------------------------------------------------------------------

/// Una orden del instructor, como mapa JSON: {'t': 'orden', 'c': ..., ...}.
Map<String, dynamic> ordenInstructor(String c, [Map<String, dynamic> datos = const {}]) => {'t': 'orden', 'c': c, ...datos};

/// Aplica en el motor del estudiante una orden del instructor. Devuelve el
/// texto que el instructor ve como resultado (o null si no hace falta).
/// Las órdenes de pausa las maneja la pantalla.
String? aplicarOrden(MotorTorre m, Map<String, dynamic> o) {
  switch (o['c']) {
    case 'llegada':
      final al = aerolineaPorCodigo('${o['aerolinea'] ?? ''}');
      final millas = (o['millas'] as num?)?.toDouble() ?? 10;
      final p = o['puesto'] as String?; // null = al azar, '' = sin puesto
      final a = m.ponerEnFinal(aerolinea: al, millas: millas, puesto: p);
      if (a == null) return 'No se pudo poner la llegada (¿no hay puestos libres?).';
      return '${a.id} en final a ${millas.round()} NM${a.puesto.isEmpty ? ', sin puesto' : ', puesto ${posicionEscrita(a.puesto)}'}.';
    case 'vfr':
      // lado: 'oeste', 'este' o nada (al azar).
      final lado = o['lado'];
      final v = m.crearVfr(desdeOeste: lado == 'oeste' ? true : (lado == 'este' ? false : null));
      if (v == null) return 'No se pudo poner el tránsito VFR (ya hay demasiados).';
      return '${v.id} (${v.tipo.codigo}) entra desde el ${v.ladoEs}, va a ${v.destino}.';
    case 'vfrAuto':
      m.vfrAutomatico = o['v'] == true;
      return m.vfrAutomatico ? 'Tránsitos VFR automáticos encendidos.' : 'Tránsitos VFR automáticos apagados.';
    // ---- Ejercicio guiado: el instructor mueve los aviones (ver guiado.dart)
    case 'guiado':
      m.guiado = o['v'] == true;
      return m.guiado ? 'Ejercicio guiado: usted mueve los aviones y los pilotos no hablan solos.' : 'Ejercicio por voz: los aviones obedecen al estudiante.';
    case 'gRetroceso':
      if (o['modo'] == 'G') return m.retrocesoGuiado('${o['id']}', P((o['x'] as num).toDouble(), (o['y'] as num).toDouble()));
      return m.retrocesoTradicional('${o['id']}', cara: o['cara'] as String?);
    case 'gRodar':
      if (o['modo'] == 'G') {
        final l = [for (final n in (o['pts'] as List? ?? const [])) (n as num).toDouble()];
        return m.rodajeGuiado('${o['id']}', [for (var k = 0; k + 1 < l.length; k += 2) P(l[k], l[k + 1])]);
      }
      return m.rodajeTradicional('${o['id']}', espera: o['espera'] as String?);
    case 'gLlegada':
      return m.llegadaGuiada('${o['id']}', giro: '${o['giro'] ?? 'F'}', via: o['via'] as String?, directo: o['directo'] == true);
    case 'gAccion':
      return m.accionGuiada('${o['id']}', '${o['a']}');
    case 'decir':
      return m.decir('${o['id']}', clave: o['clave'] as String?, texto: o['texto'] as String?, ingles: o['en'] == true);
    case 'vfrVector':
      return m.vectorVfr('${o['id']}', P((o['x'] as num).toDouble(), (o['y'] as num).toDouble()));
    case 'vfrEspera':
      return m.esperaVfr('${o['id']}', espera: o['v'] != false);
    case 'vfrQuitar':
      m.quitarVfr('${o['id']}');
      return null;
    case 'puesto':
      final r = m.asignarPuesto('${o['id']}', '${o['puesto']}');
      return r ?? '${o['id']}: puesto ${posicionEscrita('${o['puesto']}')}.';
    case 'salida':
      final a = m.pedirSalida('${o['id']}');
      return a == null ? 'Ese avión ya no está estacionado.' : '${a.id} pide retroceso en ${posicionEscrita(a.puesto)}.';
    case 'ocupar':
      final p = '${o['puesto']}';
      return m.estacionarEn(p, aerolinea: aerolineaPorCodigo('${o['aerolinea'] ?? ''}')) == null ? '${posicionEscrita(p)} no está libre.' : null;
    case 'vaciar':
      m.vaciarPuesto('${o['puesto']}');
      return null;
    case 'llenarTodo':
      final soloCarga = o['grupo'] == 'carga', soloTerminal = o['grupo'] == 'terminal';
      for (final p in [if (!soloCarga) ...mdsdPuestosTerminal, if (!soloTerminal) ...mdsdPuestosCarga]) {
        m.estacionarEn(p);
      }
      return null;
    case 'vaciarTodo':
      final soloCarga = o['grupo'] == 'carga', soloTerminal = o['grupo'] == 'terminal';
      for (final p in [if (!soloCarga) ...mdsdPuestosTerminal, if (!soloTerminal) ...mdsdPuestosCarga]) {
        m.vaciarPuesto(p);
      }
      return null;
  }
  return null;
}

/// Nombre de usuario al azar («Halcón 427»), para quien no ha escrito uno.
String nombreAlAzar([Random? rnd]) {
  const aves = [
    'Halcón', 'Cóndor', 'Águila', 'Gavilán', 'Colibrí', 'Tucán', 'Pelícano', 'Albatros',
    'Flamenco', 'Cotorra', 'Guaraguao', 'Golondrina', 'Búho', 'Garza', 'Gaviota', 'Cigua',
  ];
  final r = rnd ?? Random();
  return '${aves[r.nextInt(aves.length)]} ${100 + r.nextInt(900)}';
}
