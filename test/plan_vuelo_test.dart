import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/clase.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';
import 'package:mdsd_simulator/juego/torre/plan_vuelo.dart';

void main() {
  MotorTorre arrancar() {
    final m = MotorTorre(const ConfigTorre(idiomaPorAerolinea: false, semilla: 5, horaInicio: 23 * 3600 + 50 * 60));
    for (var i = 0; i < 100; i++) {
      m.tick(0.1);
    }
    return m;
  }

  test('Non Active FPL: salidas sin ETD; la ETD (hora + 30) las pasa a Departure FPL', () {
    final m = arrancar();
    final no = fplNoActivos(m);
    expect(no, isNotEmpty);
    expect(fplSalidas(m), isEmpty);
    final t = no.first;
    final p = planDe(m, t);
    expect(p.adep, 'MDSD');
    expect(p.etd, isEmpty);
    expect(p.status, 'INACTIVE');
    expect(p.gndDep, 'PENDING');
    expect(p.drw, '18');
    expect(m.horaTexto, '2350');
    expect(etdPropuesta(m), '0020', reason: 'cruza la medianoche');
    expect(activarFpl(m, t.id), isNull);
    expect(fplNoActivos(m).contains(t), isFalse);
    expect(fplSalidas(m), [t]);
    final q = planDe(m, t);
    expect(q.etd, '0020');
    expect(q.eobt, '0010');
    expect(q.status, 'ACTIVE');
    if (q.eet.isNotEmpty) expect(q.eta, isNotEmpty);
    expect(t.impresa, isTrue, reason: 'también se imprime su tira');
  });

  test('GND-DEP: se cambia y viaja en la foto de la clase', () {
    final m = arrancar();
    final t = fplNoActivos(m).first;
    activarFpl(m, t.id);
    for (final e in ['RQ-ATC', 'PUSH-BACK', 'TAXYING', 'RELEASED', 'TAKE OFF']) {
      cambiarGndDep(m, t.id, e);
      expect(t.gndDep, e);
    }
    cambiarGndDep(m, t.id, 'OTRA COSA');
    expect(t.gndDep, 'TAKE OFF');
    final foto = FotoClase.deJson(FotoClase.de(m).aJson());
    expect(foto.tiras.firstWhere((x) => x.id == t.id).gndDep, 'TAKE OFF');
  });
}
