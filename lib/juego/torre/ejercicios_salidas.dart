// Ejercicios de salidas (pedido de wellington, 2026-12-19):
//
// 1. «¿Izquierda o derecha?»: sale una pista y una SID y el estudiante dice
//    hacia dónde vira la salida. Se recorren todas las SID de MDSD (5J de la
//    18 y 5L de la 36) y al final se da el porcentaje.
//
// 2. «Secuencia de despegues pista 18»: una fila de aviones listos para
//    despegar (pesados, medianos y ligeros; rápidos y lentos; IFR con SID y
//    ligeros VFR a MDJB o MDLR). En el punto de espera el estudiante elige el
//    giro (izquierda, derecha o rumbo de pista) y la demora por estela
//    turbulenta (ninguna, 2, 3 o 4 minutos). La demora no se hace: es para que
//    el estudiante la tenga presente.
//
// Reglas de wellington (2026-12-19, segunda vuelta):
// - Con SID se vira hacia donde vira la SID; la BACES 5J sale con rumbo de
//   pista.
// - Un jet (rápido) que viraría hacia el mismo lado que el avión más lento
//   que acaba de salir recibe rumbo de pista, para no entrar en conflicto
//   con él.
// - VFR a MDJB vira a la derecha; a MDLR, a la izquierda.
// - Estela: mediano detrás de pesado 2 min; ligero detrás de mediano 2 min;
//   ligero detrás de pesado saliendo por charlie (intersección) 3 min.
// Supuestos nuestros (sin confirmar): ligero detrás de pesado desde la
// cabecera, 2 min; pesado detrás de cualquiera o igual detrás de igual, sin
// demora. La opción de 4 min queda en pantalla pero ya no es la respuesta.

import 'dart:math';

import 'motor_torre.dart' show P;
import 'salidas_sid.dart';

// ---------------------------------------------------------------------------
// Ejercicio 1: ¿la SID vira a la izquierda o a la derecha?
// ---------------------------------------------------------------------------

/// Todas las SID en orden al azar, sin repetir.
List<Sid> rondaGiros([Random? r]) => [...todasLasSid]..shuffle(r ?? Random());

/// Recorrido de una SID en metros (x al este, y al norte) desde el umbral de
/// su pista (0,0): umbral, final de la pista y los puntos de la carta.
List<P> trazaSid(Sid s) {
  final ref = coordenadasSid['RW${s.pista}']!;
  final otro = coordenadasSid[s.pista == '18' ? 'RW36' : 'RW18']!;
  final cosLat = cos(ref[0] * pi / 180);
  P a(List<double> c) => P(-(c[1] - ref[1]) * 60 * 1852 * cosLat, (c[0] - ref[0]) * 60 * 1852);
  return [const P(0, 0), a(otro), for (final p in s.puntos) a(coordenadasSid[p.nombre]!)];
}

/// Rumbo magnético de la pista (para los rótulos).
String rumboPista(String pista) => pista == '18' ? '171°' : '351°';

// ---------------------------------------------------------------------------
// Ejercicio 2: secuencia de despegues pista 18
// ---------------------------------------------------------------------------

enum Estela { pesada, mediana, ligera }

extension EstelaTexto on Estela {
  String get letra => switch (this) { Estela.pesada => 'H', Estela.mediana => 'M', Estela.ligera => 'L' };
  String get nombre => switch (this) { Estela.pesada => 'Pesado', Estela.mediana => 'Mediano', Estela.ligera => 'Ligero' };
}


/// Tipo de avión del ejercicio: categoría de estela y si es rápido.
class TipoAvion {
  final String codigo;
  final Estela estela;
  final bool rapido;
  const TipoAvion(this.codigo, this.estela, this.rapido);
}

// Rápidos (jets; JS31 y JS32 van aquí a pedido de wellington).
const tiposRapidos = [
  TipoAvion('B738', Estela.mediana, true),
  TipoAvion('A320', Estela.mediana, true),
  TipoAvion('A21N', Estela.mediana, true),
  TipoAvion('E190', Estela.mediana, true),
  TipoAvion('JS32', Estela.mediana, true),
  TipoAvion('JS31', Estela.ligera, true),
  TipoAvion('C56X', Estela.mediana, true),
  TipoAvion('B789', Estela.pesada, true),
  TipoAvion('A332', Estela.pesada, true),
  TipoAvion('B763', Estela.pesada, true),
];

// Lentos con plan IFR (turbohélices).
const tiposLentos = [
  TipoAvion('AT72', Estela.mediana, false),
  TipoAvion('DH8D', Estela.mediana, false),
  TipoAvion('C208', Estela.ligera, false),
  TipoAvion('BE20', Estela.ligera, false),
];

// Ligeros VFR.
const tiposVfr = [
  TipoAvion('C172', Estela.ligera, false),
  TipoAvion('PA28', Estela.ligera, false),
  TipoAvion('C152', Estela.ligera, false),
  TipoAvion('PA34', Estela.ligera, false),
];

const _aerolineasJet = ['JBU', 'DAL', 'AAL', 'CMP', 'AVA', 'DWI', 'UAL', 'NKS'];
const _aerolineasPesado = ['IBE', 'AEA', 'AAL', 'UPS', 'FDX', 'DAL'];

/// Un avión en la fila de despegue.
class SalidaFila {
  final String indicativo;
  final TipoAvion tipo;
  final String? sid; // SID 5J (IFR) o null (VFR)
  final String? vfrDestino; // 'MDJB' o 'MDLR' (VFR)
  final String punto; // 'A' (punto de espera 18) o 'C' (charlie)
  const SalidaFila({required this.indicativo, required this.tipo, this.sid, this.vfrDestino, this.punto = 'A'});

  bool get vfr => vfrDestino != null;
  Estela get estela => tipo.estela;
  bool get rapido => tipo.rapido;
  String get salida => vfr ? 'VFR a $vfrDestino' : sidPorNombre(sid!)!.escrito;
}

/// Giro propio de la salida de [s] (su SID o su destino VFR), sin mirar a
/// los demás.
GiroSalida giroPropio(SalidaFila s) {
  if (s.vfr) return s.vfrDestino == 'MDJB' ? GiroSalida.derecha : GiroSalida.izquierda;
  return sidPorNombre(s.sid!)!.giro;
}

/// ¿[s] es un jet que viraría hacia el mismo lado que el lento de adelante?
bool alcanzaria(SalidaFila s, SalidaFila? antes) =>
    antes != null && !s.vfr && s.rapido && !antes.rapido && giroPropio(s) != GiroSalida.rumboPista && giroPropio(s) == giroPropio(antes);

/// Giro correcto para [s] sabiendo quién despegó antes ([antes], o null).
GiroSalida giroCorrecto(SalidaFila s, SalidaFila? antes) => alcanzaria(s, antes) ? GiroSalida.rumboPista : giroPropio(s);

/// Demora por estela turbulenta (minutos; 0 = ninguna) para [s] detrás de [antes].
int demoraCorrecta(SalidaFila s, SalidaFila? antes) {
  if (antes == null) return 0;
  if (antes.estela == Estela.pesada && s.estela != Estela.pesada) {
    return s.estela == Estela.ligera && s.punto == 'C' ? 3 : 2;
  }
  if (antes.estela == Estela.mediana && s.estela == Estela.ligera) return 2;
  return 0;
}

/// Explicación corta de la respuesta correcta.
String porqueGiro(SalidaFila s, SalidaFila? antes) {
  final g = giroCorrecto(s, antes);
  if (s.vfr) return 'VFR a ${s.vfrDestino}: ${s.vfrDestino == 'MDJB' ? 'MDJB vira a la derecha' : 'MDLR vira a la izquierda'}.';
  if (alcanzaria(s, antes)) {
    final lado = giroPropio(s) == GiroSalida.izquierda ? 'izquierda' : 'derecha';
    return '${s.tipo.codigo} es un jet y su ${s.salida} vira a la $lado, igual que el ${antes!.tipo.codigo} (lento) que acaba de salir: rumbo de pista para que no lo alcance.';
  }
  if (g == GiroSalida.rumboPista) return 'Para la torre, la ${s.salida} sale con rumbo de pista.';
  return 'La ${s.salida} vira a la ${g == GiroSalida.izquierda ? 'izquierda' : 'derecha'} después de REXOL.';
}

String porqueDemora(SalidaFila s, SalidaFila? antes) {
  final d = demoraCorrecta(s, antes);
  if (antes == null) return 'Es el primero: no hay estela delante.';
  if (d == 0) return '${s.estela.nombre} detrás de ${antes.estela.nombre.toLowerCase()}: sin demora por estela.';
  final desde = s.punto == 'C' ? 'desde charlie (intersección)' : 'desde la cabecera 18';
  return '${s.estela.nombre} detrás de ${antes.estela.nombre.toLowerCase()} $desde: $d minutos.';
}

/// Fila de despegue al azar: [n] aviones, casi la mitad o más jets por su
/// SID, con al menos un caso de cada regla (jet con rumbo de pista detrás de
/// un lento, BACES 5J, VFR a MDJB y a MDLR, ligero en charlie detrás de
/// pesado, demora de 2 minutos).
List<SalidaFila> filaDespegues({int n = 10, Random? r}) {
  r ??= Random();
  for (var intento = 0; intento < 500; intento++) {
    final f = _filaAlAzar(n, r);
    if (_cubre(f)) return f;
  }
  return _filaAlAzar(n, r);
}

bool _cubre(List<SalidaFila> f) {
  var rumbo = 0, jb = false, lr = false, tres = false, dos = false, baces = false, jets = 0;
  for (var i = 0; i < f.length; i++) {
    final antes = i == 0 ? null : f[i - 1];
    if (alcanzaria(f[i], antes)) rumbo++;
    if (f[i].sid == 'BACES5J') baces = true;
    if (f[i].vfrDestino == 'MDJB') jb = true;
    if (f[i].vfrDestino == 'MDLR') lr = true;
    if (f[i].rapido && !f[i].vfr) jets++;
    final d = demoraCorrecta(f[i], antes);
    if (d == 3) tres = true;
    if (d == 2) dos = true;
  }
  return rumbo >= 2 && jb && lr && tres && dos && baces && jets * 2 >= f.length;
}

List<SalidaFila> _filaAlAzar(int n, Random r) {
  final usados = <String>{};
  String indicativo(String pre) {
    while (true) {
      final x = '$pre${100 + r.nextInt(900)}';
      if (usados.add(x)) return x;
    }
  }

  String matricula() {
    while (true) {
      final x = 'HI${1000 + r.nextInt(9000)}';
      if (usados.add(x)) return x;
    }
  }

  T uno<T>(List<T> l) => l[r.nextInt(l.length)];
  final f = <SalidaFila>[];
  while (f.length < n) {
    final antes = f.isEmpty ? null : f.last;
    final dado = r.nextDouble();
    SalidaFila s;
    if (dado < 0.2) {
      // Ligero VFR, en la cabecera o en charlie.
      s = SalidaFila(
        indicativo: matricula(),
        tipo: uno(tiposVfr),
        vfrDestino: r.nextBool() ? 'MDJB' : 'MDLR',
        punto: r.nextDouble() < 0.5 ? 'C' : 'A',
      );
    } else if (dado < 0.38) {
      // Turbohélice lento IFR; los ligeros pueden estar en charlie.
      final t = uno(tiposLentos);
      s = SalidaFila(
        indicativo: t.estela == Estela.ligera ? matricula() : indicativo(uno(const ['SHH', 'RPB', 'DWI'])),
        tipo: t,
        sid: uno(sids18).nombre,
        punto: t.estela == Estela.ligera && r.nextBool() ? 'C' : 'A',
      );
    } else {
      // Jet por su SID; a veces con una que vira igual que el lento de adelante.
      final t = uno(tiposRapidos);
      final ladoAntes = antes == null || antes.rapido ? null : giroPropio(antes);
      final mismoLado = sids18.where((x) => x.giro == ladoAntes).toList();
      final sid = mismoLado.isNotEmpty && r.nextDouble() < 0.6 ? uno(mismoLado) : uno(sids18);
      s = SalidaFila(
        indicativo: indicativo(t.estela == Estela.pesada ? uno(_aerolineasPesado) : uno(_aerolineasJet)),
        tipo: t,
        sid: sid.nombre,
      );
    }
    f.add(s);
  }
  return f;
}

/// Respuesta del estudiante para un avión de la fila.
class RespuestaFila {
  final GiroSalida giro;
  final int demora;
  final bool giroBien;
  final bool demoraBien;
  const RespuestaFila(this.giro, this.demora, {required this.giroBien, required this.demoraBien});
}

RespuestaFila revisarFila(List<SalidaFila> f, int i, GiroSalida giro, int demora) {
  final antes = i == 0 ? null : f[i - 1];
  return RespuestaFila(giro, demora,
      giroBien: giro == giroCorrecto(f[i], antes), demoraBien: demora == demoraCorrecta(f[i], antes));
}

/// Porcentaje entero de [bien] sobre [total].
int porcentaje(int bien, int total) => total == 0 ? 0 : (100 * bien / total).round();
