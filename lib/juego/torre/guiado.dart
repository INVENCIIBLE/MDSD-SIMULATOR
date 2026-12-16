// Ejercicio guiado por el instructor (pedido de wellington, 2026-12-16).
//
// En la clase con instructor, con [MotorTorre.guiado] encendido, es el
// instructor quien mueve los aviones a mano mientras el estudiante controla:
//
// - Retroceso tradicional (el de siempre) o guiado: marca un punto y el avión
//   retrocede de cola en línea recta hasta ahí.
// - Rodaje tradicional (al punto de espera o a la posición) o guiado: marca
//   varios puntos sobre la rampa, la pista o las calles y el avión los sigue.
// - Llegadas: giro de 180 en F o al final de la pista, y abandonar por delta
//   o seguir directo a la posición.
// - Line up y despegue: como siempre, pero los dispara el instructor.
// - Los pilotos no hablan solos: el instructor les indica qué decir, en
//   español o en inglés.
// - Tránsitos VFR: vector hacia un punto, espera visual y llamada a la torre.

part of 'motor_torre.dart';

/// Frase que el instructor puede hacerle decir a un avión o a un VFR.
class FraseGuiada {
  final String clave;
  final String titulo; // lo que se ve en el botón
  final String es, esHablado, en;
  const FraseGuiada(this.clave, this.titulo, this.es, this.esHablado, this.en);
}

/// Margen (m) alrededor de cada tramo del grafo que cuenta como pavimento.
const Map<String, double> _margenPavimento = {'RWY': 32, 'PLAT': 60, 'PUESTO': 50};
const double _margenCalle = 28;

extension MotorGuiado on MotorTorre {
  // ------------------------------------------------------------ geometría

  double _distSegmento(P p, P a, P b) {
    final ab = b - a;
    final l2 = ab.x * ab.x + ab.y * ab.y;
    if (l2 == 0) return p.dist(a);
    final t = (((p.x - a.x) * ab.x + (p.y - a.y) * ab.y) / l2).clamp(0.0, 1.0);
    return p.dist(a + ab * t);
  }

  /// ¿El punto cae en la rampa, la pista o una calle de rodaje? Solo ahí se
  /// pueden marcar los puntos de una guía.
  bool enPavimento(P p) {
    for (final e in grafo.aristas) {
      final margen = _margenPavimento[e.calle] ?? _margenCalle;
      if (_distSegmento(p, grafo.nodos[e.a]!, grafo.nodos[e.b]!) <= margen) return true;
    }
    return false;
  }

  /// Sobre la pista 18/36 (para un avión que no está en los nodos del grafo).
  bool _sobrePistaGeom(P p) {
    final pi18 = pistas['18']!;
    final s = pi18.sDe(p);
    if (s < -90 || s > pi18.largo + 40) return false;
    return p.dist(pi18.punto(s)) < 55;
  }

  /// Nodo del grafo más cercano (sin contar los puestos).
  String _nodoCercano(P p) {
    var mejor = '';
    var d = double.infinity;
    grafo.nodos.forEach((id, q) {
      if (id.startsWith('P_')) return;
      final x = q.dist(p);
      if (x < d) {
        d = x;
        mejor = id;
      }
    });
    return mejor;
  }

  /// Puesto cuyo punto de estacionamiento queda a menos de [radio] metros.
  String? _puestoCerca(P p, double radio) {
    String? mejor;
    var d = radio;
    for (final puesto in [...mdsdPuestosTerminal, ...mdsdPuestosCarga]) {
      final q = grafo.nodos['P_$puesto'];
      if (q == null) continue;
      final x = q.dist(p);
      if (x < d) {
        d = x;
        mejor = puesto;
      }
    }
    return mejor;
  }

  // ------------------------------------------------------------ movimiento

  /// Mueve al avión por su guía. Devuelve true si este paso lo gastó la guía.
  bool _moverGuia(Avion a, double dt) {
    if (a.guia.isEmpty) {
      // Quedó fuera de los nodos y ya tiene una ruta normal: primero se
      // incorpora a ella en línea recta.
      if (!a.libre || a.ruta.length < 2) return false;
      _empalmar(a);
      if (a.guia.isEmpty) return false;
    }
    final v = a.mantener ? 0.0 : (a.guiaReversa ? velRetroceso : (a.expedite ? velRodaje * 1.5 : velRodaje));
    a.vel = v;
    var resto = v * dt;
    while (resto > 0 && a.guia.isNotEmpty) {
      final d = a.guia.first - a.pos;
      final l = d.largo;
      if (l <= resto) {
        a.pos = a.guia.first;
        a.guia.removeAt(0);
        resto -= l;
        continue;
      }
      a.pos = a.pos + d * (resto / l);
      // De cola: la nariz mira hacia donde venía.
      final objetivo = a.guiaReversa ? atan2(-d.y, -d.x) : atan2(d.y, d.x);
      final dif = _difAng(a.rumbo, objetivo);
      final maxGiro = (a.guiaReversa ? 0.22 : 0.9) * dt;
      a.rumbo += dif.abs() <= maxGiro ? dif : maxGiro * dif.sign;
      resto = 0;
    }
    if (a.guia.isEmpty) _finGuia(a);
    return true;
  }

  /// El avión está suelto y le dieron una ruta por el grafo: va en línea recta
  /// al primer tramo (o a su primer nodo) y de ahí sigue normal.
  void _empalmar(Avion a) {
    final i = min(a.iRuta, a.ruta.length - 2);
    final n0 = grafo.nodos[a.ruta[i]]!, n1 = grafo.nodos[a.ruta[i + 1]]!;
    final ab = n1 - n0;
    final l = ab.largo;
    var destino = n0;
    a.iRuta = i;
    a.dTramo = 0;
    if (l > 0) {
      final t = ((a.pos.x - n0.x) * ab.x + (a.pos.y - n0.y) * ab.y) / (l * l);
      if (t > 0 && t < 1 && a.pos.dist(n0 + ab * t) < 45) {
        // Ya está junto al tramo: entra por el punto más cercano, sin devolverse.
        destino = n0 + ab * t;
        a.dTramo = l * t;
      }
    }
    if (a.pos.dist(destino) < 1) {
      a.pos = destino;
      a.libre = false;
      return;
    }
    a.guia = [destino];
    a.guiaReversa = false;
    a.guiaFin = 'empalme';
  }

  void _finGuia(Avion a) {
    final fin = a.guiaFin;
    a.guiaFin = '';
    a.guiaReversa = false;
    a.vel = 0;
    if (fin == 'empalme') {
      a.libre = false;
      return;
    }
    a.ruta = [_nodoCercano(a.pos)];
    a.iRuta = 0;
    a.dTramo = 0;
    a.nodoAtras = null;
    a.libre = true;
    if (fin == 'retroceso') {
      a.cara = sin(a.rumbo) >= 0 ? 'N' : 'S';
      _reservados.remove(a.puesto);
      _fase(a, Fase.listoRodar);
      _piloto(a, '${_ind(a)}, retroceso completado, listos para rodar.', '${_indH(a)}, retroceso completado, listos para rodar.', '${_ind(a)}, push back completed, ready to taxi.');
      return;
    }
    if (a.esLlegada) {
      // Terminó sobre un puesto libre: queda estacionado ahí.
      final puesto = _puestoCerca(a.pos, 45);
      if (puesto != null && !_puestoOcupado(puesto, a) && !_llegadaVaA(puesto, a)) {
        if (a.puesto != puesto) {
          if (a.puesto.isNotEmpty) _paraLlegada.remove(a.puesto);
          a.puesto = puesto;
          _paraLlegada.add(puesto);
        }
        final pp = grafo.nodos['P_$puesto']!, pc = grafo.nodos['C_$puesto'];
        a.pos = pp;
        if (pc != null) a.rumbo = atan2(pp.y - pc.y, pp.x - pc.x);
        a.ruta = ['P_$puesto'];
        a.libre = false;
        tiras.removeWhere((t) => t.id == a.id);
        _fase(a, Fase.estacionado);
        puntos += aj.premio;
        _sistema('${_ind(a)} estacionado en ${posicionEscrita(puesto)}. +${aj.premio} puntos.', sonido: Sonido.completado);
        return;
      }
      _fase(a, Fase.pistaLibre);
      return;
    }
    // Salida: en un punto de espera, en la cabecera o donde lo dejaron.
    final p = a.pista;
    for (final h in const ['A_H', 'C_H', 'D_H']) {
      if (grafo.nodos[h]!.dist(a.pos) < 50) {
        a.nodoEspera = h;
        a.ruta = [h];
        _fase(a, Fase.puntoEspera);
        return;
      }
    }
    final cab = grafo.nodos[p.nodoAlinear]!;
    if (cab.dist(a.pos) < 70 && _sobrePistaGeom(a.pos)) {
      a.pos = cab;
      a.rumbo = p.angulo;
      a.sPista = p.sAlinear;
      a.ruta = [p.nodoAlinear];
      a.libre = false;
      _fase(a, Fase.alineado);
      return;
    }
    _fase(a, Fase.listoRodar);
  }

  // ------------------------------------------------------------ órdenes

  Orden _ordenDirecta(Avion a, Set<Clave> claves, {String? posicion, String? esperaEn, String? cara}) => Orden(
        texto: '',
        normalizado: '',
        indicativo: a.id,
        claves: claves,
        calles: const [],
        pista: null,
        posicion: posicion,
        esperaEn: esperaEn,
        cara: cara,
      );

  /// Cumple una orden hecha a mano por el instructor. Devuelve null si se
  /// cumplió, o el motivo si no.
  String? _directa(Avion a, Orden o) {
    _negada = false;
    _qnhColacionado = false;
    _ingles = false;
    _callado = '';
    final faltasAntes = faltas;
    final ok = _cumplir(a, o, '', null);
    if (!ok || faltas > faltasAntes) return ultimoError;
    // El piloto se habría negado (o espera a un tránsito): el instructor lo ve.
    if (_negada && _callado.isNotEmpty) return _callado;
    return null;
  }

  Avion? _deGuia(String id) => avion(id);

  /// Retroceso tradicional: como el aprobado por voz (cara 'N', 'S' o null).
  String? retrocesoTradicional(String id, {String? cara}) {
    final a = _deGuia(id);
    if (a == null) return 'Ese avión ya no está.';
    if (a.fase != Fase.enPuesto) return '${_ind(a)} no está en su posición para retroceso.';
    return _directa(a, _ordenDirecta(a, {Clave.retroceso}, cara: cara));
  }

  /// Retroceso guiado: el avión sale de cola en línea recta hasta [hasta].
  String? retrocesoGuiado(String id, P hasta) {
    final a = _deGuia(id);
    if (a == null) return 'Ese avión ya no está.';
    if (a.fase != Fase.enPuesto) return '${_ind(a)} no está en su posición para retroceso.';
    if (!enPavimento(hasta)) return 'Ese punto está fuera de la rampa, la pista y las calles de rodaje.';
    if (hasta.dist(a.pos) < 25) return 'Ese punto está demasiado cerca del avión.';
    a.retrocesoPendiente = false;
    a.retrocesoTras = 0;
    a.esperaLargo = false;
    a.mantener = false;
    a.guia = [hasta];
    a.guiaReversa = true;
    a.guiaFin = 'retroceso';
    a.libre = true;
    a.ruta = ['P_${a.puesto}'];
    a.iRuta = 0;
    a.dTramo = 0;
    _fase(a, Fase.retrocediendo);
    return null;
  }

  /// Rodaje tradicional. Salidas: al punto de espera [espera] ('A', 'C' o
  /// 'D'; null = el de su pista). Llegadas: a su posición.
  String? rodajeTradicional(String id, {String? espera}) {
    final a = _deGuia(id);
    if (a == null) return 'Ese avión ya no está.';
    if (a.guia.isNotEmpty && a.guiaFin != 'empalme') _soltarGuia(a);
    if (a.esLlegada) {
      if (a.puesto.isEmpty) return '${_ind(a)} aún no tiene posición: désela en «Llegadas».';
      return _directa(a, _ordenDirecta(a, {Clave.rodar}, posicion: a.puesto));
    }
    final e = espera ?? a.pista.esperaDefecto[0];
    return _directa(a, _ordenDirecta(a, {Clave.rodar, Clave.puntoEspera}, esperaEn: e));
  }

  /// Fases desde las que el instructor puede llevarlo con puntos.
  bool puedeRodajeGuiado(Avion a) {
    const ok = {Fase.pistaLibre, Fase.rodandoLlegada, Fase.listoRodar, Fase.rodandoSalida, Fase.puntoEspera, Fase.librando, Fase.alineado};
    if (ok.contains(a.fase)) return true;
    return a.fase == Fase.enPista && a.vel < 16 && a.giro <= 0 && a.sPista > sToque;
  }

  /// Rodaje guiado: rueda en línea recta de punto en punto y termina en el
  /// último. Todos deben caer en la rampa, la pista o las calles de rodaje.
  String? rodajeGuiado(String id, List<P> puntos) {
    final a = _deGuia(id);
    if (a == null) return 'Ese avión ya no está.';
    if (puntos.isEmpty) return 'Marque al menos un punto.';
    if (!puedeRodajeGuiado(a)) return '${_ind(a)} no puede rodar ahora.';
    for (final (i, p) in puntos.indexed) {
      if (!enPavimento(p)) return 'El punto ${i + 1} está fuera de la rampa, la pista y las calles de rodaje.';
    }
    if (a.fase == Fase.enPista || a.fase == Fase.librando) aterrizados++;
    a.guia = List<P>.from(puntos);
    a.guiaReversa = false;
    a.guiaFin = 'rodaje';
    a.libre = true;
    a.ruta = [_nodoCercano(a.pos)];
    a.iRuta = 0;
    a.dTramo = 0;
    a.nodoAtras = null;
    a.mantener = false;
    a.autPista = false;
    a.autDespegar = false;
    a.detrasDe = null;
    a.sigueA = null;
    a.tieneRodaje = false;
    a.fueraRampa = false;
    a.giro = 0;
    a.giroFinal = false;
    a.nodoEspera = null;
    a.avisoBloqueo = false;
    _fase(a, a.esLlegada ? Fase.rodandoLlegada : Fase.rodandoSalida);
    return null;
  }

  /// Deja la guía a medias: el avión queda donde está.
  void _soltarGuia(Avion a) {
    a.guia = [];
    a.guiaFin = a.guiaReversa ? 'retroceso' : 'rodaje';
    _finGuia(a);
  }

  /// Llegada: qué hace al tocar pista. Pista 18: [giro] 'F' (180 frente a
  /// foxtrot) o 'FIN' (180 al final de la pista) y abandona por [via]. Pista
  /// 36: abandona por [via] sin giro. [directo]: tras librar sigue a su
  /// posición; si no, se detiene al abandonar la pista.
  String? llegadaGuiada(String id, {String giro = 'F', String? via, bool directo = false}) {
    final a = _deGuia(id);
    if (a == null) return 'Ese avión ya no está.';
    final p = a.pista;
    if (!a.esLlegada || (a.fase != Fase.enFinal && a.fase != Fase.enPista)) return '${_ind(a)} no está en final ni en la pista.';
    if (a.fase == Fase.enPista && (a.salida != null && p.giroEn != null || a.giro > 0)) return '${_ind(a)} ya está abandonando la pista.';
    if (directo && a.puesto.isEmpty) return '${_ind(a)} aún no tiene posición: désela en «Llegadas».';
    final calle = via ?? p.salidaDefecto;
    final sal = p.salida(calle);
    if (sal == null) return 'La pista ${p.nombre} no se abandona por ${calleHablada(calle)}.';
    if (p.giroEn != null) {
      a.giroVia = calle;
      a.giroFinal = giro == 'FIN';
    } else {
      if (sal.s < minimoCarrera(a)) return '${_ind(a)} no alcanza a abandonar por ${calleHablada(calle)}.';
      if (a.fase == Fase.enPista) {
        if (sal.s < a.sPista + 15) return '${_ind(a)} ya pasó ${calleHablada(calle)}.';
        a.salida = sal;
      }
      a.salidaPedida = calle;
    }
    a.fueraRampa = false;
    a.tieneRodaje = directo;
    a.callesRodaje = [];
    if (directo) revelarPuesto(a.id);
    return null;
  }

  /// Otras acciones a mano: 'alinear', 'despegar', 'idaAlAire', 'detener',
  /// 'continuar', 'transferir'.
  String? accionGuiada(String id, String accion) {
    final a = _deGuia(id);
    if (a == null) return 'Ese avión ya no está.';
    switch (accion) {
      case 'alinear':
        return _directa(a, _ordenDirecta(a, {Clave.alinear}));
      case 'despegar':
        return _directa(a, _ordenDirecta(a, {Clave.despegar}));
      case 'idaAlAire':
        if (a.fase != Fase.enFinal) return '${_ind(a)} no está en final.';
        _frustrar(a, null);
        return null;
      case 'detener':
        a.mantener = true;
        return null;
      case 'continuar':
        a.mantener = false;
        return null;
      case 'transferir':
        if (a.fase != Fase.enVuelo && a.fase != Fase.frustrada) return '${_ind(a)} aún no está en el aire.';
        a.transferido = true;
        if (a.fase == Fase.enVuelo) a.tFase = 0;
        return null;
    }
    return 'Acción desconocida.';
  }

  // ------------------------------------------------------------ VFR

  void _moverVfrManual(TransitoVfr v, double dt) {
    if (v.espera) {
      final pe = v.puntoEspera;
      pe == null ? _orbitar(v, dt) : _orbitarEn(v, pe, dt);
      return;
    }
    final vec = v.vector;
    if (vec != null && v.pos.dist(vec) > 250) {
      _volarHacia(v, vec, dt);
    } else {
      // Pasó el punto (o no tiene): sigue con el rumbo que lleva.
      v.vector = null;
      v.vel = v.velocidad;
      v.pos = v.pos + P(cos(v.rumbo), sin(v.rumbo)) * (v.velocidad * dt);
    }
    if (v.pos.largo > 16 * nm) v.fuera = true;
  }

  /// Vector: el VFR vuela hacia [hacia] y, al pasarlo, sigue con ese rumbo.
  String? vectorVfr(String id, P hacia) {
    final v = transitoVfr(id);
    if (v == null) return 'Ese tránsito ya no está.';
    v.manual = true;
    v.espera = false;
    v.puntoEspera = null;
    v.vector = hacia;
    return null;
  }

  /// Espera visual donde está ([espera] false: sigue su camino).
  String? esperaVfr(String id, {bool espera = true}) {
    final v = transitoVfr(id);
    if (v == null) return 'Ese tránsito ya no está.';
    v.manual = true;
    v.espera = espera;
    v.puntoEspera = null;
    return null;
  }

  bool quitarVfr(String id) {
    final v = transitoVfr(id);
    if (v == null) return false;
    v.fuera = true;
    return true;
  }

  /// «3 millas al oeste»: dónde está el VFR respecto de la estación.
  (String, String, String) _posicionVfr(TransitoVfr v) {
    final ang = atan2(v.pos.y, v.pos.x);
    const orden = ['E', 'NE', 'N', 'NW', 'W', 'SW', 'S', 'SE'];
    final i = ((ang / (pi / 4)).round() % 8 + 8) % 8;
    final (rEs, rEn, _, _) = _rumbosVfr[orden[i]]!;
    final n = max(1, (v.pos.largo / nm).round());
    return ('$n', rEs, rEn);
  }

  // ------------------------------------------------------------ frases

  /// Frases que el instructor puede hacerle decir a [a] según lo que hace.
  List<FraseGuiada> frasesAvion(Avion a) {
    final ind = _ind(a), indH = _indH(a), p = a.pista;
    final r = <FraseGuiada>[];
    void pon(String clave, String titulo, String es, String en, [String? esH]) => r.add(FraseGuiada(clave, titulo, es, esH ?? es.replaceAll(ind, indH), en));
    final pos = posicionEscrita(a.puesto), posH = posicionHablada(a.puesto);
    switch (a.fase) {
      case Fase.enPuesto:
      case Fase.estacionado:
        pon('retroceso', 'Pide retroceso y encendido', '$nombreTorre, $ind, en posición $pos, listos para retroceso y encendido.',
            '$torreEn, $ind, position $pos, ready for push back and start up.', '$nombreTorre, $indH, en posición $posH, listos para retroceso y encendido.');
      case Fase.retrocediendo:
      case Fase.listoRodar:
        pon('listoRodar', 'Retroceso completado, listos para rodar', '$ind, retroceso completado, listos para rodar.', '$ind, push back completed, ready to taxi.');
      case Fase.rodandoSalida:
      case Fase.puntoEspera:
      case Fase.alineando:
      case Fase.alineado:
        final e = calleHablada((a.nodoEspera ?? p.esperaDefecto)[0]);
        pon('listoSalida', 'Listos para la salida', '$ind, en punto de espera $e ${_pistaTxt(p)}, listos para la salida.', '$ind, holding point $e ${_pistaEn(p)}, ready for departure.',
            '$indH, en punto de espera $e ${_pistaH(p)}, listos para la salida.');
      case Fase.despegando:
      case Fase.enVuelo:
        pon('adios', 'Se despide (119.3)', '$frecuenciaSalida, $ind, hasta luego.', '$frecuenciaSalidaEn, $ind, good day.');
      case Fase.enFinal:
        pon('final', 'En final', '$nombreTorre, $ind, en final ${_pistaTxt(p)}.', '$torreEn, $ind, on final ${_pistaEn(p)}.', '$nombreTorre, $indH, en final ${_pistaH(p)}.');
        pon('finalCorto', 'Final corto', '$ind, final corto ${_pistaTxt(p)}.', '$ind, short final ${_pistaEn(p)}.', '$indH, final corto ${_pistaH(p)}.');
      case Fase.frustrada:
        pon('idaAlAire', 'Efectuando ida al aire', '$ind, efectuando ida al aire.', '$ind, going around.');
      case Fase.enPista:
      case Fase.librando:
      case Fase.pistaLibre:
      case Fase.rodandoLlegada:
        pon('pistaLibre', 'Pista libre', '$ind, pista libre.', '$ind, runway vacated.');
        pon('pidePosicion', 'Pide rodaje a la posición', '$ind, pista libre, solicitamos rodaje a la posición.', '$ind, runway vacated, request taxi to the position.');
    }
    pon('afirmativo', 'Afirmativo', 'Afirmativo, $ind.', 'Affirm, $ind.');
    pon('negativo', 'Negativo', 'Negativo, $ind.', 'Negative, $ind.');
    pon('recibido', 'Recibido', 'Recibido, $ind.', 'Roger, $ind.');
    pon('vista', 'Tránsito a la vista', 'Tránsito a la vista, $ind.', 'Traffic in sight, $ind.');
    pon('mantengo', 'Mantengo posición', 'Mantengo posición, $ind.', 'Holding position, $ind.');
    return r;
  }

  /// Frases que el instructor puede hacerle decir al VFR [v].
  List<FraseGuiada> frasesVfr(TransitoVfr v) {
    final n = v.nombre, alt = v.altObjetivo;
    final (millas, rEs, rEn) = _posicionVfr(v);
    final ml = millas == '1' ? 'milla' : 'millas', mi = millas == '1' ? 'mile' : 'miles';
    FraseGuiada f(String clave, String titulo, String es, String en) => FraseGuiada(clave, titulo, es, es.replaceAll(n, v.habladoEs), en);
    return [
      f('llamada', 'Llama a la torre', 'Torre Américas, $n, ${v.tipo.hablado}, en transición desde ${v.origen} hacia ${v.destino}, $alt pies.',
          '$torreEn, $n, ${v.tipo.hablado}, transitioning from ${v.origen.replaceAll('ü', 'u')} to ${v.destino.replaceAll('ü', 'u')}, $alt feet.'),
      f('posicion', 'Notifica dónde está ($millas NM al $rEs)', '$n, nos encontramos a $millas $ml al $rEs de la estación.', '$n, we are $millas $mi $rEn of the station.'),
      f('espera', 'En espera visual, pide instrucciones', '$n, en espera visual, solicitamos instrucciones.', '$n, holding visual, request instructions.'),
      f('vista', 'Tránsito a la vista', '$n, tránsito a la vista.', '$n, traffic in sight.'),
      f('recibido', 'Recibido', 'Recibido, $n.', 'Roger, $n.'),
      f('afirmativo', 'Afirmativo', 'Afirmativo, $n.', 'Affirm, $n.'),
      f('negativo', 'Negativo', 'Negativo, $n.', 'Negative, $n.'),
      f('adios', 'Se despide', 'Hasta luego, $n.', 'Good day, $n.'),
    ];
  }

  /// El instructor hace hablar a un avión o a un VFR: una frase de la lista
  /// ([clave]) o lo que él escriba ([texto]), en inglés o en español.
  String? decir(String id, {String? clave, String? texto, required bool ingles}) {
    final a = avion(id);
    final v = a == null ? transitoVfr(id) : null;
    if (a == null && v == null) return 'Ese avión ya no está.';
    String escrito, hablado;
    final libre = (texto ?? '').trim();
    if (libre.isNotEmpty) {
      escrito = libre;
      hablado = ingles ? habladoIngles(libre) : libre;
    } else {
      final lista = a != null ? frasesAvion(a) : frasesVfr(v!);
      final f = lista.where((x) => x.clave == clave).toList();
      if (f.isEmpty) return 'Esa frase no vale ahora para $id.';
      escrito = ingles ? f.first.en : f.first.es;
      if (ingles) {
        hablado = habladoIngles(escrito.replaceAllMapped(RegExp(r'(\d+) feet'), (m) => '${_altEn(int.parse(m[1]!))} feet'));
      } else {
        hablado = f.first.esHablado;
      }
    }
    _cola.add(Transmision(quien: id, texto: escrito, hablado: hablado, t: tiempo, ingles: ingles));
    if (a != null && clave == 'final') a.llamo = true;
    return null;
  }
}
