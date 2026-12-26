// Ejercicio «Errores en planes de vuelo» (pedido de wellington, 2026-12-26):
// diez planes de salida que no imprimen su tirilla. Cada uno tiene un error:
//  - ruta: algo escrito antes de la salida normalizada («CDO DCT IPSIX…»);
//  - DOF: la fecha del vuelo adelantada uno o dos días;
//  - trabada: el plan está bien, pero el sistema no lo imprime. Se resuelve con
//    COPY y volviendo a escribir el mismo indicativo.
// Los planes son las cuatro tirillas reales que mandó y otros seis sacados de
// las aerolíneas y destinos del simulador, uno por cada SID de la 36.

import 'dart:math';

import 'fraseologia.dart' show aerolineas;
import 'motor_torre.dart' show Tira, destinosPorAerolinea, tipoPorAerolinea;
import 'plan_vuelo.dart' show eetPara, minutosEtd, tasPara;
import 'salidas_sid.dart' show datosTirilla, fechaTirilla, fijoSalida, sidPara;

enum ErrorFpl { ruta, dof, trabada }

const Map<ErrorFpl, String> nombreErrorFpl = {
  ErrorFpl.ruta: 'Ruta',
  ErrorFpl.dof: 'Fecha (DOF)',
  ErrorFpl.trabada: 'Tirilla trabada',
};

/// Lo que puede sobrar antes de la salida normalizada.
const List<String> sobrantesRuta = ['CDO DCT', 'CDO LRN', 'LRN DCT', 'CDO DCT LRN DCT'];

/// Equipos de la foto de la Planning Window.
const String equipoComFpl = 'SDE1E2E3FGHIJ1J7M3P2RWXY';
const String equipoVigilanciaFpl = 'LB1D1';

/// Órdenes de OTHER INFORMATION: la fecha cambia de sitio (final de la primera
/// línea o segunda línea) para que la vista no se acostumbre.
const List<List<String>> ordenesOtraInfo = [
  ['DOF', 'REG', 'EET', 'SEL', 'CODE'],
  ['REG', 'DOF', 'EET', 'SEL', 'CODE'],
  ['REG', 'SEL', 'DOF', 'CODE', 'EET'],
  ['REG', 'EET', 'SEL', 'DOF', 'CODE'],
  ['REG', 'EET', 'DOF', 'SEL', 'CODE'],
];

class PlanConError {
  final String id, tipo, destino, tas, eet, rfl, fijo, velocidad, matricula, aerolinea;
  final bool pesada;

  /// Salida normalizada (SERTI5L) y ruta buena desde el punto donde termina.
  final String sid, ruta;
  final ErrorFpl error;
  final String sobrante; // solo con error de ruta
  final String dia; // AAMMDD del día del ejercicio
  final String dof; // el que trae el plan
  final int orden; // índice en ordenesOtraInfo
  final String ssr; // se asigna al imprimir

  const PlanConError({
    required this.id,
    required this.tipo,
    required this.destino,
    required this.tas,
    required this.eet,
    required this.rfl,
    required this.fijo,
    required this.velocidad,
    required this.matricula,
    required this.aerolinea,
    required this.pesada,
    required this.sid,
    required this.ruta,
    required this.error,
    required this.sobrante,
    required this.dia,
    required this.dof,
    required this.orden,
    required this.ssr,
  });

  String get wtc => pesada ? 'H' : 'M';

  /// Ruta completa, como va en la tirilla.
  String get rutaTirilla => '$sid $ruta';

  /// ROUTE tal como llega el plan.
  String get rutaInicial => error == ErrorFpl.ruta ? '$sobrante $ruta' : rutaTirilla;

  /// OTHER INFORMATION tal como llega el plan.
  String get otraInicial => otraInfo(dof);

  /// OTHER INFORMATION de la foto, con la matrícula y la aerolínea de este
  /// vuelo y la fecha que se pida.
  String otraInfo(String fecha) {
    final partes = {
      'DOF': 'DOF/$fecha',
      'REG': 'REG/$matricula',
      'EET': 'EET/TJZS0008 KZWY0031 KZNY0147 KZWY0218 CZQM0330',
      'SEL': 'SEL/QRGM',
      'CODE': 'CODE/C051CC',
    };
    return ['PBN/A1B1C1D1L1O1S2 SUR/260B RSP180 CANMANDATE', for (final k in ordenesOtraInfo[orden]) partes[k]!, 'OPR/${id.substring(0, 3)} RMK/TCAS EQUIPPED CALL SIGN $aerolinea'].join(' ');
  }

  /// Qué tenía mal y cómo se arregla.
  String get explicacion => switch (error) {
        ErrorFpl.ruta => 'En ROUTE sobraba «$sobrante» antes de la salida normalizada. EDIT, ponga la ETD, borre todo lo que está antes de ${ruta.split(' ').first} y Enter.',
        ErrorFpl.dof => 'El DOF decía $dof y el vuelo sale hoy, $dia (año, mes, día). EDIT, ponga la ETD, cambie los dos últimos números y Enter.',
        ErrorFpl.trabada => 'El plan estaba bien, pero la tirilla se trabó. COPY, escriba otra vez $id en CALLSIGN y Enter.',
      };
}

String _hhmm(int minutos) {
  final m = minutos % 1440;
  return '${(m ~/ 60).toString().padLeft(2, '0')}${(m % 60).toString().padLeft(2, '0')}';
}

int _min(String hhmm) => int.parse(hhmm.substring(0, 2)) * 60 + int.parse(hhmm.substring(2));

/// Suma [minutos] a una hora HHMM.
String sumarHora(String hhmm, int minutos) => _hhmm(_min(hhmm) + minutos);

/// Día en formato AAMMDD, con la fecha de este equipo (la misma del reloj).
String diaFpl(DateTime d) => fechaTirilla(DateTime.utc(d.year, d.month, d.day));

/// Fecha mala: uno o dos días adelantada. A fin de mes se queda dentro del mes
/// (así siempre basta con cambiar los dos últimos números).
String dofErrado(DateTime hoy, Random r) {
  DateTime mas(int n) => DateTime.utc(hoy.year, hoy.month, hoy.day + n);
  final adelante = [for (final n in [1, 2]) if (mas(n).month == hoy.month) mas(n)];
  final opciones = adelante.isEmpty ? [mas(-1), mas(-2)] : adelante;
  return fechaTirilla(opciones[r.nextInt(opciones.length)]);
}

typedef _Base = ({String id, String tipo, bool pesada, String destino, String rfl, String fijo, String vel, String tas, String matricula, String aerolinea, String sid, String ruta});

/// Las cuatro tirillas de la foto (25-dic-2026). Lo que la tirilla corta al
/// final (niveles de «AMBAS/N0452F390», «LIDOL/N0447F38») va completo.
const List<_Base> _tirillasReales = [
  (id: 'AVA209', tipo: 'A20N', pesada: false, destino: 'SKBO', rfl: '380', fijo: 'BEROX', vel: '455', tas: 'N0455', matricula: 'HK5388', aerolinea: 'AVIANCA', sid: 'SERTI5L', ruta: 'SERTI DCT BEROX DCT AMBAS/N0452F390'),
  (id: 'CMP129', tipo: 'B738', pesada: false, destino: 'MPTO', rfl: '360', fijo: 'PALAS', vel: '442', tas: 'N0442', matricula: 'HP1534', aerolinea: 'COPA', sid: 'SERTI5L', ruta: 'SERTI DCT PALAS UM597 LIDOL/N0447F380'),
  (id: 'LNE515', tipo: 'B763', pesada: true, destino: 'SEQM', rfl: '380', fijo: 'PALAS', vel: '447', tas: 'N0447', matricula: 'CCCZZ', aerolinea: 'AEROLANE', sid: 'SERTI5L', ruta: 'SERTI DCT PALAS UM597 ERIKO UW5 BAQ'),
  (id: 'ACA1381', tipo: 'BCS3', pesada: false, destino: 'CYUL', rfl: '310', fijo: 'LERED', vel: '72', tas: 'M072', matricula: 'CGNGV', aerolinea: 'AIR CANADA', sid: 'BACES5L', ruta: 'BACES DCT LERED DCT LUCTI L454 RABAL'),
];

_Base _delSistema(String codigo, String destino, Random r) {
  final al = aerolineas.firstWhere((a) => a.codigo == codigo);
  final t = Tira(
    id: '$codigo${100 + r.nextInt(1800)}',
    esLlegada: false,
    tipo: tipoPorAerolinea[codigo] ?? 'A320',
    pesada: al.pesada,
    origen: 'MDSD',
    destino: destino,
    puesto: '',
    impresa: false,
    hora: '',
  );
  final d = datosTirilla(t, pista: '36');
  return (
    id: t.id,
    tipo: t.tipo,
    pesada: t.pesada,
    destino: destino,
    rfl: d.nivel,
    fijo: fijoSalida(destino),
    vel: d.velocidad,
    tas: tasPara(t.tipo, pesada: t.pesada),
    matricula: d.matricula,
    aerolinea: al.nombre.toUpperCase().replaceAll('Ú', 'U'),
    sid: d.sid,
    ruta: d.ruta.substring(d.sid.length + 1),
  );
}

/// Diez planes: las cuatro tirillas reales y uno del sistema por cada SID de la
/// 36. Hay al menos tres de cada error, en orden al azar.
List<PlanConError> nuevaRondaErroresFpl({required DateTime hoy, Random? azar}) {
  final r = azar ?? Random();
  final porSid = <String, List<(String, String)>>{};
  destinosPorAerolinea.forEach((al, destinos) {
    for (final d in destinos) {
      (porSid[sidPara(d)] ??= []).add((al, d));
    }
  });
  final bases = [
    ..._tirillasReales,
    for (final l in porSid.values)
      () {
        final (al, d) = l[r.nextInt(l.length)];
        _Base b;
        do {
          b = _delSistema(al, d, r);
        } while (_tirillasReales.any((x) => x.id == b.id));
        return b;
      }(),
  ]..shuffle(r);
  final errores = [for (var i = 0; i < bases.length; i++) i < 9 ? ErrorFpl.values[i % 3] : ErrorFpl.values[r.nextInt(3)]]..shuffle(r);
  // La fecha recorre los cinco sitios antes de repetir.
  final ordenes = [for (var i = 0; i < bases.length; i++) i % ordenesOtraInfo.length]..shuffle(r);
  final codigos = <String>{};
  while (codigos.length < bases.length) {
    codigos.add('${r.nextBool() ? '40' : '30'}${r.nextInt(8)}${r.nextInt(8)}');
  }
  final dia = diaFpl(hoy);
  return [
    for (final (i, b) in bases.indexed)
      PlanConError(
        id: b.id,
        tipo: b.tipo,
        destino: b.destino,
        tas: b.tas,
        eet: eetPara(b.destino),
        rfl: b.rfl,
        fijo: b.fijo,
        velocidad: b.vel,
        matricula: b.matricula,
        aerolinea: b.aerolinea,
        pesada: b.pesada,
        sid: b.sid,
        ruta: b.ruta,
        error: errores[i],
        sobrante: errores[i] == ErrorFpl.ruta ? sobrantesRuta[r.nextInt(sobrantesRuta.length)] : '',
        dia: dia,
        dof: errores[i] == ErrorFpl.dof ? dofErrado(hoy, r) : dia,
        orden: ordenes[i],
        ssr: codigos.elementAt(i),
      ),
  ];
}

/// Resultado de pulsar Enter.
class RevisionFpl {
  final bool impresa;
  final String etd; // la que queda, si se imprimió
  final String aviso; // por qué no, si no se imprimió
  final bool falta; // cuenta como error del estudiante
  const RevisionFpl.ok(this.etd)
      : impresa = true,
        aviso = '',
        falta = false;
  const RevisionFpl.no(this.aviso, {this.falta = true})
      : impresa = false,
        etd = '';
}

/// Lo que se ve cuando el plan no imprime. Es el mismo texto con los tres
/// errores, para no decir cuál es.
const String noImprimio = 'No salió la tirilla. Revise otra vez el plan.';

List<String> _palabras(String s) => s.toUpperCase().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();

/// Revisa el plan al pulsar Enter. [copia]: se está usando COPY. [ahora]: hora
/// en que se empezó a corregir (de ahí se cuentan los 30 minutos). Con COPY, si
/// la ETD quedó vacía, el sistema pone la hora actual + 30.
RevisionFpl revisarFpl(PlanConError p, {required String callsign, required String etd, required String ruta, required String otra, required bool copia, required DateTime ahora}) {
  final base = ahora.hour * 60 + ahora.minute;
  if (callsign.toUpperCase().replaceAll(RegExp(r'\s'), '') != p.id) {
    return callsign.trim().isEmpty
        ? const RevisionFpl.no('Falta el CALLSIGN: escriba el mismo que tenía el plan.', falta: false)
        : const RevisionFpl.no('Ese CALLSIGN no es el que tenía el plan.');
  }
  var hora = etd.replaceAll(RegExp(r'[^0-9]'), '');
  if (hora.isEmpty && copia) hora = _hhmm(base + minutosEtd);
  if (hora.isEmpty) return RevisionFpl.no('Falta la ETD: al menos $minutosEtd minutos después de la hora actual.');
  if (hora.length != 4 || int.parse(hora.substring(0, 2)) > 23 || int.parse(hora.substring(2)) > 59) {
    return const RevisionFpl.no('Escriba la ETD con cuatro cifras: hora y minutos.');
  }
  var dif = _min(hora) - base;
  if (dif < -720) dif += 1440; // pasa la medianoche
  if (dif < minutosEtd) return RevisionFpl.no('La ETD debe ser al menos $minutosEtd minutos después de la hora actual (${_hhmm(base + minutosEtd)} o más).');

  // ROUTE: vale con la salida normalizada delante o empezando en su punto.
  final escrita = _palabras(ruta), buena = _palabras(p.ruta);
  if (escrita.isNotEmpty && escrita.first == p.sid) escrita.removeAt(0);
  final rutaBien = escrita.join(' ') == buena.join(' ');
  if (!rutaBien && ruta.trim() != p.rutaInicial) {
    // Tocó la ruta: ¿solo le falta quitar algo del principio, o dañó el resto?
    if (!escrita.join(' ').endsWith(buena.join(' '))) {
      return const RevisionFpl.no('En ROUTE se borró o se cambió algo de más. Pulse RESET para volver al plan original.');
    }
  }

  // OTHER INFORMATION: la fecha de hoy, o la del día en que sale si la ETD
  // pasa la medianoche. Lo demás no se toca.
  final palabras = _palabras(otra);
  final dofs = palabras.where((x) => x.startsWith('DOF/')).toList();
  final fecha = dofs.length == 1 ? dofs.single.substring(4) : '';
  if (palabras.join(' ') != p.otraInfo(fecha)) {
    return const RevisionFpl.no('En OTHER INFORMATION se borró o se cambió algo de más. Pulse RESET para volver al plan original.');
  }
  final diaSalida = diaFpl(DateTime(ahora.year, ahora.month, ahora.day, 0, base + dif));
  final dofBien = fecha == p.dia || fecha == diaSalida;

  if (!rutaBien || !dofBien) return const RevisionFpl.no(noImprimio);
  // Trabada: con EDIT no imprime nunca. No cuenta como error, porque así es
  // como se descubre.
  if (p.error == ErrorFpl.trabada && !copia) return const RevisionFpl.no(noImprimio, falta: false);
  return RevisionFpl.ok(hora);
}
