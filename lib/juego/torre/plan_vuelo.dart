// Plan de vuelo (FPL) de cada salida, para las ventanas Non Active FPL,
// Planning Window y Departure FPL, imitando las del sistema de MDPC.
//
// El simulador no guarda un plan de vuelo completo: la velocidad (TAS), el
// tiempo de vuelo (EET) y el nivel (RFL) son valores aproximados por tipo y
// destino. La ruta, la SID, el código SSR y el nivel salen de la tirilla
// (`datosTirilla`), así la ventana y la tira dicen lo mismo. Lo que el
// simulador no tiene (equipos) queda vacío.

import 'motor_torre.dart';
import 'salidas_sid.dart';

/// Estados de la columna GND-DEP, en el orden en que se usan.
const List<String> estadosGndDep = ['PENDING', 'RQ-ATC', 'PUSH-BACK', 'TAXYING', 'RELEASED', 'TAKE OFF'];

/// Minutos que se suman a la hora actual al poner la ETD.
const int minutosEtd = 30;

/// Velocidad de crucero aproximada (formato FPL: N = nudos, M = Mach).
const Map<String, String> _tasPorTipo = {
  'A320': 'N0450', 'A20N': 'N0450', 'A321': 'N0450', 'B738': 'N0453', 'B38M': 'N0453', 'B739': 'N0455',
  'E190': 'N0447', 'E75L': 'N0440', 'A332': 'M082', 'A339': 'M082', 'B789': 'M085', 'B763': 'N0470',
};

/// Tiempo de vuelo aproximado desde MDSD (HHMM).
const Map<String, String> _eetPorDestino = {
  'KJFK': '0350', 'KEWR': '0350', 'KBOS': '0400', 'KFLL': '0215', 'KMIA': '0210', 'KMCO': '0230',
  'KCLT': '0330', 'KPHL': '0345', 'KATL': '0320', 'KIAD': '0340', 'KSDF': '0400', 'KMEM': '0400',
  'MPTO': '0220', 'SKBO': '0300', 'SKRG': '0300', 'MMMX': '0430', 'SPJC': '0530', 'MGGT': '0300',
  'SEQM': '0400', 'TNCC': '0110', 'TNCA': '0115', 'TNCM': '0115', 'MKJP': '0130', 'TJSJ': '0055',
  'LEMD': '0815', 'CYUL': '0430',
};

/// Tiempo de vuelo aproximado (HHMM) desde MDSD, o vacío si no se conoce.
String eetPara(String destino) => _eetPorDestino[destino] ?? '';

/// Velocidad de crucero aproximada (formato FPL) de ese tipo de avión.
String tasPara(String tipo, {bool pesada = false}) => _tasPorTipo[tipo] ?? (pesada ? 'M082' : 'N0450');

String _hhmm(int minutos) {
  final m = ((minutos % 1440) + 1440) % 1440;
  return '${(m ~/ 60).toString().padLeft(2, '0')}${(m % 60).toString().padLeft(2, '0')}';
}

int _minutos(String hhmm) => int.parse(hhmm.substring(0, 2)) * 60 + int.parse(hhmm.substring(2, 4));

/// Datos de una salida tal como se ven en las ventanas de plan de vuelo.
class PlanVuelo {
  final String callsign, tipo, wtc, adep, ades, tas, eet, rfl, drw;
  final String ssr, sid, ruta; // de la tirilla
  final String cfl, opText; // Departure FPL, editables
  final String etd, eobt, eta; // vacíos hasta poner la ETD
  final String gndDep;
  final bool activo; // ya tiene ETD: está en Departure FPL
  const PlanVuelo({
    required this.callsign,
    required this.tipo,
    required this.wtc,
    required this.adep,
    required this.ades,
    required this.tas,
    required this.eet,
    required this.rfl,
    required this.drw,
    required this.ssr,
    required this.sid,
    required this.ruta,
    required this.cfl,
    required this.opText,
    required this.etd,
    required this.eobt,
    required this.eta,
    required this.gndDep,
    required this.activo,
  });
  String get fr => 'I'; // IFR
  String get ft => 'S'; // vuelo regular
  String get nr => '01';
  String get status => activo ? 'ACTIVE' : 'INACTIVE';
}

PlanVuelo planDe(MotorTorre m, Tira t) {
  final eet = eetPara(t.destino);
  final etd = t.impresa && t.hora.length == 4 ? t.hora : '';
  final eta = etd.isNotEmpty && eet.isNotEmpty ? _hhmm(_minutos(etd) + _minutos(eet)) : '';
  final eobt = etd.isNotEmpty ? _hhmm(_minutos(etd) - 10) : '';
  final d = datosTirilla(t, pista: m.enUso.nombre);
  return PlanVuelo(
    callsign: t.id,
    tipo: t.tipo,
    wtc: t.categoria,
    adep: t.origen,
    ades: t.destino,
    tas: tasPara(t.tipo, pesada: t.pesada),
    eet: eet,
    rfl: d.nivel,
    drw: m.enUso.nombre,
    ssr: d.transpondedor,
    sid: d.sid,
    ruta: d.ruta,
    cfl: t.cfl.isNotEmpty ? t.cfl : d.nivel,
    opText: t.opText,
    etd: etd,
    eobt: eobt,
    eta: eta,
    gndDep: t.gndDep,
    activo: etd.isNotEmpty,
  );
}

/// Salidas que aún no tienen ETD (ventana Non Active FPL).
List<Tira> fplNoActivos(MotorTorre m) => [for (final t in m.tiras) if (!t.esLlegada && !t.impresa) t];

/// Salidas con ETD (ventana Departure FPL), por hora.
List<Tira> fplSalidas(MotorTorre m) {
  final l = [for (final t in m.tiras) if (!t.esLlegada && t.impresa) t];
  int clave(Tira t) {
    final d = _minutos(t.hora) - m.minutosReloj;
    return d < -720 ? d + 1440 : d;
  }

  l.sort((a, b) => clave(a).compareTo(clave(b)));
  return l;
}

/// ETD que se pone al tocar el campo: hora actual del simulador + 30 minutos.
String etdPropuesta(MotorTorre m) => _hhmm(m.minutosReloj + minutosEtd);

/// Pone la ETD (la escrita, o la hora actual + 30 min) y pasa el vuelo a
/// Departure FPL; también imprime su tira. Devuelve null si pasó, o el motivo
/// si no.
String? activarFpl(MotorTorre m, String id, [String? etd, int? desde]) {
  final t = m.tira(id);
  if (t == null) return 'Ese vuelo ya no existe.';
  if (t.esLlegada) return 'Las llegadas no llevan ETD.';
  if (t.impresa) return null;
  return m.imprimirTira(id, etd ?? etdPropuesta(m), desde: desde);
}

/// Cambia el nivel autorizado (CFL): tres cifras, 010 a 600. Devuelve null si
/// quedó, o el motivo si no.
String? cambiarCfl(MotorTorre m, String id, String valor) {
  final t = m.tira(id);
  if (t == null) return 'Ese vuelo ya no existe.';
  final v = valor.toUpperCase().replaceAll(RegExp(r'^F|[^0-9]'), '');
  final n = int.tryParse(v);
  if (v.isEmpty || n == null || n < 10 || n > 600) return 'Escriba el nivel con tres cifras, por ejemplo 350.';
  t.cfl = n.toString().padLeft(3, '0');
  return null;
}

/// Pone el texto libre de OP TEXT.
void cambiarOpText(MotorTorre m, String id, String texto) {
  final t = m.tira(id);
  if (t != null) t.opText = texto.trim();
}

/// Cambia el estado GND-DEP de una salida.
void cambiarGndDep(MotorTorre m, String id, String estado) {
  final t = m.tira(id);
  if (t != null && estadosGndDep.contains(estado)) t.gndDep = estado;
}
