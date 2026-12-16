import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdsd_simulator/screens/juego/torre_screen.dart';
import 'package:mdsd_simulator/services/voz_torre.dart';
import 'package:mdsd_simulator/services/whisper/whisper.dart';

void main() {
  test('fuera del navegador no hay Whisper y no se puede grabar con él', () async {
    expect(Whisper.disponible, isFalse);
    expect(await Whisper.grabar(null), isFalse);
    expect(await Whisper.transcribir('es'), '');
    final v = VozTorre(activa: false)..usarWhisper = true;
    expect(await v.pttInicio(), isFalse);
  });

  testWidgets('el menú abre sin errores y sin selector fuera del navegador', (t) async {
    TorreScreen.servidorOps = '';
    TorreScreen.sonidosActivos = false;
    t.view.physicalSize = const Size(1280, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: TorreScreen()));
    await t.pump(const Duration(milliseconds: 100));
    // El selector solo aparece en la página web.
    expect(find.text('Reconocimiento de voz'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
