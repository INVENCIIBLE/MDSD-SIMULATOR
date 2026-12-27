import 'dart:async';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/juego/torre/motor_torre.dart';
import 'package:mdsd_simulator/juego/torre/planes_vfr.dart';
import 'package:mdsd_simulator/services/voz_torre.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('las llamadas con el plan se parten en trozos cortos sin perder una palabra', () {
    for (var s = 0; s < 40; s++) {
      for (final p in nuevaRondaPlanesVfr(azar: Random(s))) {
        final dicho = p.llamada.$2;
        final trozos = trozosDeVoz(dicho);
        expect(trozos.join(' '), dicho);
        expect(trozos.length, greaterThan(1));
        for (final t in trozos) {
          expect(t.length, lessThanOrEqualTo(90), reason: t);
        }
      }
    }
  });

  test('lo corto no se parte, ni los decimales; lo largo sin comas, por palabras', () {
    expect(trozosDeVoz('Autorizado a despegar, pista uno ocho.'), ['Autorizado a despegar, pista uno ocho.']);
    expect(trozosDeVoz('  '), isEmpty);
    final largo = List.filled(40, 'palabra').join(' ');
    expect(trozosDeVoz(largo).join(' '), largo);
    expect(trozosDeVoz('QNH 29,98 ${List.filled(20, 'viento').join(' ')}').first, contains('29,98'));
  });

  group('la cola de voz', () {
    const canal = MethodChannel('flutter_tts');
    final mensajero = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final dichos = <String>[];
    late Future<dynamic> Function(String trozo) alHablar;

    setUp(() {
      dichos.clear();
      mensajero.setMockMethodCallHandler(canal, (c) async {
        if (c.method == 'speak') {
          final a = c.arguments;
          final t = a is Map ? '${a['text']}' : '$a';
          dichos.add(t);
          return alHablar(t);
        }
        return 1;
      });
    });
    tearDown(() => mensajero.setMockMethodCallHandler(canal, null));

    final plan = nuevaRondaPlanesVfr(azar: Random(3)).first;
    final llamada = Transmision(quien: plan.id, texto: plan.llamada.$1, t: 0, hablado: plan.llamada.$2);

    test(
      'una llamada de más de 14 segundos se dice entera',
      () => fakeAsync((f) {
        alHablar = (t) => Future.delayed(Duration(milliseconds: 110 * t.length), () => 1); // voz lenta
        final voz = VozTorre()..recibir(llamada);
        f.elapse(const Duration(seconds: 60));
        expect(dichos.join(' '), plan.llamada.$2);
        expect(voz.hablando, isFalse);
      }),
    );

    test(
      'si un trozo se traba, se repite y sigue hasta el final',
      () => fakeAsync((f) {
        var n = 0;
        alHablar = (t) => ++n == 2 ? Completer<int>().future : Future.delayed(const Duration(seconds: 5), () => 1);
        final trozos = trozosDeVoz(plan.llamada.$2);
        final voz = VozTorre()..recibir(llamada);
        f.elapse(const Duration(seconds: 120));
        expect(dichos, [trozos[0], trozos[1], ...trozos.skip(1)]);
        expect(voz.hablando, isFalse);
      }),
    );

    test(
      'si la voz no responde no se queda trabada para siempre',
      () => fakeAsync((f) {
        alHablar = (t) => Completer<int>().future;
        final voz = VozTorre()..recibir(llamada);
        f.elapse(const Duration(minutes: 3));
        expect(dichos.length, 2);
        expect(voz.hablando, isFalse);
      }),
    );
  });
}
