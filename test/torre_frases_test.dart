import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/fraseologia.dart';

const activos = ['JBU1164', 'DWI537', 'AAL954', 'DAL1920', 'IBE6501', 'UPS302', 'SHH271', 'NKS745'];

void main() {
  test('normaliza números hablados', () {
    expect(normalizar('once cincuenta y cuatro'), '11 54');
    expect(normalizar('mil ciento sesenta y cuatro'), '1164');
    expect(normalizar('uno uno'), '1 1');
    expect(normalizar('cero ocho'), '0 8');
    expect(normalizar('Pista dieciocho'), 'pista 18');
    expect(normalizar('pista tres seis'), 'pista 3 6');
    expect(normalizar('treinta y seis'), '36');
    expect(normalizar('novecientos cincuenta y cuatro'), '954');
    expect(normalizar('B25'), 'b 25');
    expect(normalizar('retro seso'), 'retroceso');
    expect(normalizar('pisa'), 'pista');
    expect(normalizar('Aterrisar'), 'aterrizar');
    expect(normalizar('autorisado'), 'autorizado');
  });

  // [frase, indicativo, claves esperadas, pista, posición, calles]
  final casos = <List<Object?>>[
    ['JetBlue once sesenta y cuatro, pista dieciocho autorizado a aterrizar', 'JBU1164', [Clave.aterrizar, Clave.autorizado], '18', null, <String>[]],
    ['yet blu mil ciento sesenta y cuatro autorizado aterrizar pista uno ocho', 'JBU1164', [Clave.aterrizar], '18', null, <String>[]],
    ['jet blue 1164 continúe aproximación pista 18', 'JBU1164', [Clave.aproximacion, Clave.continuar], '18', null, <String>[]],
    ['Jetblue uno uno seis cuatro ida al aire', 'JBU1164', [Clave.idaAlAire], null, null, <String>[]],
    ['american nueve cinco cuatro pista 36 autorizado a aterrizar prevea abandonar pista en charlie', 'AAL954', [Clave.aterrizar, Clave.abandonar], '36', null, ['C']],
    ['American 954 ruede a posición papa 13 vía delta', 'AAL954', [Clave.rodar], null, 'P13', ['D']],
    ['americano 954 rueda a la posición lima cuatro por charlie', 'AAL954', [Clave.rodar], null, 'L4', ['C']],
    ['ups 302 ruede vía charlie al puesto charlie doce', 'UPS302', [Clave.rodar], null, 'C12', ['C']],
    ['u p s tres cero dos ruede a estacionamiento número 12', 'UPS302', [Clave.rodar], null, '?12', <String>[]],
    ['arajet cinco treinta y siete retroceso y encendido aprobado', 'DWI537', [Clave.retroceso, Clave.encendido], null, null, <String>[]],
    ['ara jet 537 retro seso aprobado', 'DWI537', [Clave.retroceso], null, null, <String>[]],
    ['Dominican 537 push back approved', 'DWI537', [Clave.retroceso], null, null, <String>[]],
    ['arajet quinientos treinta y siete ruede a punto de espera pista 18 vía alfa', 'DWI537', [Clave.rodar, Clave.puntoEspera], '18', null, ['A']],
    ['arayet 537 puede al punto de espera de la pista 36 por delta', 'DWI537', [Clave.rodar, Clave.puntoEspera], '36', null, ['D']],
    ['arajet 537 mantenga posición', 'DWI537', [Clave.mantener], null, null, <String>[]],
    ['arajet 537 ruede a posición y mantenga pista 18', 'DWI537', [Clave.alinear, Clave.mantener], '18', null, <String>[]],
    ['arajet 537 detrás del tránsito en final ruede a posición y mantenga detrás', 'DWI537', [Clave.alinear, Clave.detras, Clave.transito], null, null, <String>[]],
    ['arajet 537 backtrack pista 36 y mantenga', 'DWI537', [Clave.backtrack], '36', null, <String>[]],
    ['arajet 537 line up and wait pista 18', 'DWI537', [Clave.alinear], '18', null, <String>[]],
    ['delta 1920 viento 170 grados 8 nudos pista 18 autorizado a despegar', 'DAL1920', [Clave.despegar, Clave.autorizado], '18', null, <String>[]],
    ['delta diecinueve veinte autorizado despegue pista tres seis', 'DAL1920', [Clave.despegar], '36', null, <String>[]],
    ['delta 1920 ruede a punto de espera pista 36 vía delta', 'DAL1920', [Clave.rodar], '36', null, ['D']],
    ['delta 1920 contacte salida 119 decimal 3', 'DAL1920', [Clave.contacte], null, null, <String>[]],
    ['iberia 6501 contacte salida uno uno nueve decimal tres hasta luego', 'IBE6501', [Clave.contacte], null, null, <String>[]],
    ['Iberia sesenta y cinco cero uno continúe aproximación', 'IBE6501', [Clave.aproximacion], null, null, <String>[]],
    ['sky high 271 pista 18 autorizado a aterrizar', 'SHH271', [Clave.aterrizar], '18', null, <String>[]],
    ['eskay jai dos setenta y uno autorizado a aterrizar', 'SHH271', [Clave.aterrizar], null, null, <String>[]],
    ['spirit 745 mantenga fuera de pista 18', 'NKS745', [Clave.mantengaFuera], '18', null, <String>[]],
    ['espirit siete cuarenta y cinco autorizado a despegar', 'NKS745', [Clave.despegar], null, null, <String>[]],
    // sin aerolínea: solo el número
    ['el 1164 autorizado a aterrizar', 'JBU1164', [Clave.aterrizar], null, null, <String>[]],
    // solo la aerolínea, única activa
    ['iberia autorizado a aterrizar pista 18', 'IBE6501', [Clave.aterrizar], '18', null, <String>[]],
    // errores del micrófono
    ['jetblue 1164 pisa 18 autorisado a aterrisar', 'JBU1164', [Clave.aterrizar, Clave.autorizado], '18', null, <String>[]],
    ['american 954 rueda posicion papa 13 bia delta', 'AAL954', [Clave.rodar], null, 'P13', ['D']],
  ];

  test('interpreta las frases de referencia', () {
    var bien = 0;
    final fallos = <String>[];
    for (final c in casos) {
      final o = interpretar(c[0] as String, activos);
      final ok = o.indicativo == c[1] &&
          (c[2] as List<Clave>).every(o.claves.contains) &&
          o.pista == c[3] &&
          o.posicion == c[4] &&
          o.calles.join() == (c[5] as List<String>).join();
      if (ok) {
        bien++;
      } else {
        fallos.add('${c[0]} -> ${o.normalizado} | ${o.indicativo} ${o.claves} pista=${o.pista} pos=${o.posicion} calles=${o.calles}');
      }
    }
    expect(fallos, isEmpty, reason: fallos.join('\n'));
    expect(bien / casos.length, greaterThanOrEqualTo(0.95));
  });

  test('«delta» con número es la aerolínea y sin número es la calle', () {
    final o = interpretar('delta 1920 ruede vía delta', activos);
    expect(o.indicativo, 'DAL1920');
    expect(o.calles, ['D']);
    final o2 = interpretar('american 954 ruede vía delta', activos);
    expect(o2.indicativo, 'AAL954');
    expect(o2.calles, ['D']);
  });

  test('ruta libre, punto de espera, cara y giro', () {
    var o = interpretar('arajet 537 ruede al punto de espera alfa pista 18 vía delta, pista 18, charlie', activos);
    expect(o.esperaEn, 'A');
    expect(o.ruta, ['D', 'RWY', 'C']);
    expect(o.pista, '18');
    o = interpretar('arajet 537 ruede vía delta, pista 18 abandone en charlie al punto de espera alfa de la pista 18', activos);
    expect(o.esperaEn, 'A');
    expect(o.ruta, ['D', 'RWY', 'C']);
    o = interpretar('arajet 537 ruede a punto de espera pista 36 vía delta', activos);
    expect(o.esperaEn, isNull);
    expect(o.ruta, ['D']);
    o = interpretar('arajet 537 ruede al punto de espera delta', activos);
    expect(o.esperaEn, 'D');
    expect(o.ruta, isEmpty);
    o = interpretar('avianca 121 retroceso y encendido de motores aprobado cara norte', [...activos, 'AVA121']);
    expect(o.indicativo, 'AVA121');
    expect(o.cara, 'N');
    expect(o.tiene(Clave.retroceso), isTrue);
    o = interpretar('arajet 537 retroceso aprobado nariz al sur', activos);
    expect(o.cara, 'S');
    o = interpretar('arajet 537 realice un giro de ciento ochenta en su presente posición', activos);
    expect(o.tiene(Clave.giro180), isTrue);
    expect(o.indicativo, 'DWI537');
    o = interpretar('copa 242 contacte salida 119.3', [...activos, 'CMP242']);
    expect(o.indicativo, 'CMP242');
    expect(o.tiene(Clave.contacte), isTrue);
  });

  test('cómo se dicen las cosas', () {
    expect(indicativoHablado('JBU1164'), 'JetBlue uno uno seis cuatro');
    expect(indicativoHablado('DWI537'), 'Dominican cinco tres siete');
    expect(indicativoEscrito('DWI537'), 'Dominican 537');
    expect(posicionHablada('P13'), 'papa 13');
    expect(pistaHablada('18'), 'uno ocho');
  });

  group('tercera tanda', () {
    const act = ['CMP242', 'AAL119', 'DAL1934', 'DWI121'];
    test('signo OACI deletreado', () {
      expect(interpretar('charlie mike papa 242 autorizado a aterrizar', act).indicativo, 'CMP242');
      expect(interpretar('alfa alfa lima uno diecinueve continúe aproximación', act).indicativo, 'AAL119');
    });
    test('solo el número', () {
      final o = interpretar('tropa 121 retroceso aprobado', act);
      expect(o.indicativo, 'DWI121');
      expect(o.soloNumero, isTrue);
      expect(o.antesDelNumero, 'tropa');
    });
    test('giro de 180 en foxtrot y abandone vía delta, con Delta de aerolínea', () {
      final o = interpretar('delta 1934 bienvenido efectúe giro de 180 en f abandone pista vía delta y mantenga fuera de rampa', act);
      expect(o.indicativo, 'DAL1934');
      expect(o.tiene(Clave.giro180), isTrue);
      expect(o.tiene(Clave.mantengaFuera), isTrue);
      expect(o.calles, contains('D'));
      expect(o.pista, isNull);
      final e = interpretar('copa 242 efectúe giro de 180 en foxtrot abandone pista vía charlie expedite tránsito 5 millas final', act);
      expect(e.tiene(Clave.expedite), isTrue);
      expect(e.calles.last, 'C');
    });
    test('retroceso largo y corto', () {
      expect(interpretar('arajet 121 retroceso y encendido de motores aprobado pista 18 efectúe retroceso largo', act).retroceso, 'L');
      expect(interpretar('arajet 121 retroceso aprobado efectúe retroceso corto', act).retroceso, 'C');
    });
    test('tránsito a la vista', () {
      final o = interpretar('american 119 tiene tránsito final corto a la vista pista 18', act);
      expect(o.indicativo, 'AAL119');
      expect(o.tiene(Clave.vista), isTrue);
      expect(o.tiene(Clave.transito), isTrue);
    });
  });

  group('cuarta tanda', () {
    const act = ['CMP1582', 'DWI537'];
    test('número dicho cifra por cifra y Dominican', () {
      expect(interpretar('copa uno cinco ocho dos autorizado a aterrizar', act).indicativo, 'CMP1582');
      expect(interpretar('dominican 537 retroceso aprobado', act).indicativo, 'DWI537');
      expect(interpretar('arajet 537 retroceso aprobado', act).indicativo, 'DWI537');
    });
    test('ruede a posición y mantenga, aunque se oiga a medias', () {
      for (final f in ['copa 1582 ruede a posición y mantenga pista 18', 'copa 1582 ruede a posición mantenga pista 18', 'copa 1582 ruede posición y mantenga']) {
        final o = interpretar(f, act);
        expect(o.tiene(Clave.alinear), isTrue, reason: f);
        expect(o.posicion, isNull, reason: f);
      }
    });
    test('detrás del tránsito sin distintivo y vía rampa alfa', () {
      final o = interpretar('detrás del tránsito ruede a posición y mantenga pista 18 detrás', act);
      expect(o.indicativo, isNull);
      expect(o.tiene(Clave.detras) && o.tiene(Clave.alinear), isTrue);
      final r = interpretar('dominican 537 ruede a punto de espera alfa pista 18 vía rampa alfa', act);
      expect(r.tiene(Clave.rampa), isTrue);
      expect(r.esperaEn, 'A');
    });
  });

  test('siga tránsito y número para la salida', () {
    var o = interpretar('dominican 537 siga tránsito en frente al punto de espera alfa pista 18 como número 2 para la salida', activos);
    expect(o.indicativo, 'DWI537');
    expect(o.tiene(Clave.siga), isTrue);
    expect(o.tiene(Clave.retroceso), isFalse);
    expect(o.esperaEn, 'A');
    expect(o.pista, '18');
    expect(o.numeroSalida, 2);
    expect(o.sigueDesde, isNull);
    expect(o.posicion, isNull);
    o = interpretar('dominican 537 siga tránsito retrocedido desde posición papa 16 a punto de espera alfa pista 18', activos);
    expect(o.sigueDesde, 'P16');
    expect(o.posicion, isNull);
    expect(o.tiene(Clave.retroceso), isFalse);
    o = interpretar('dominican 537 follow traffic pushed back from position papa 16, holding point alfa runway one eight, number two for departure', activos);
    expect(o.tiene(Clave.siga), isTrue);
    expect(o.sigueDesde, 'P16');
    expect(o.esperaEn, 'A');
    expect(o.pista, '18');
    expect(o.numeroSalida, 2);
    expect(o.ingles, isTrue);
  });

  test('pista 36 vía delta en español e inglés', () {
    var o = interpretar('dominican 537 ruede a posición y mantenga pista 36 vía delta, rodaje vía pista aprobado', activos);
    expect(o.tiene(Clave.alinear), isTrue);
    expect(o.tiene(Clave.porPista), isTrue);
    expect(o.pista, '36');
    expect(o.calles, ['D']);
    expect(o.ingles, isFalse);
    o = interpretar('dominican 537 line up and wait runway 36 via delta, taxi via the runway approved', activos);
    expect(o.tiene(Clave.alinear), isTrue);
    expect(o.tiene(Clave.porPista), isTrue);
    expect(o.pista, '36');
    expect(o.calles, ['D']);
    expect(o.ingles, isTrue);
    o = interpretar('jetblue 1164 welcome, vacate runway via charlie continue to position papa 14', activos);
    expect(o.tiene(Clave.abandonar), isTrue);
    expect(o.calles, ['C']);
    expect(o.posicion, 'P14');
    o = interpretar('jetblue 1164 bienvenido, abandone pista vía charlie, mantenga fuera de rampa', activos);
    expect(o.tiene(Clave.mantengaFuera), isTrue);
    expect(o.calles, ['C']);
  });
}
