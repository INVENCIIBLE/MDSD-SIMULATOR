// Tirilla de salida en papel, dibujada como las reales de la torre de MDSD
// (foto de wellington, 2026-12-28): DEP, indicativo y W | hora, tipo y
// velocidad | punto de salida | nivel | origen, destino y ruta | matrícula,
// transpondedor y fecha.

import 'package:flutter/material.dart';

import '../../juego/torre/autorizaciones.dart';

const _tinta = Color(0xFF1B1B1D);
const _anchoPapel = 1060.0, _altoPapel = 150.0, _corte = 562.0;

/// Letras de la ruta que caben en un renglón; la impresora corta donde caiga,
/// aunque parta una palabra, y solo imprime dos renglones.
const _letrasRenglon = 30;

class TirillaPapel extends StatelessWidget {
  final Autorizacion a;

  /// Por debajo de este ancho se parte en dos renglones, por la raya del nivel,
  /// para leerla entera sin deslizar mientras se habla.
  final double anchoMinimo;
  const TirillaPapel(this.a, {super.key, this.anchoMinimo = 560});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (c.maxWidth >= anchoMinimo) return SizedBox(width: c.maxWidth, child: _trozo(0, _anchoPapel, 'tirillaPapel'));
        return Column(mainAxisSize: MainAxisSize.min, children: [
          _trozo(0, _corte, 'tirillaPapel'),
          const SizedBox(height: 6),
          _trozo(_corte, _anchoPapel, 'tirillaPapel2'),
        ]);
      });

  /// El papel desde [x0] hasta [x1], a todo el ancho disponible.
  Widget _trozo(double x0, double x1, String clave) => AspectRatio(
        aspectRatio: (x1 - x0) / _altoPapel,
        child: FittedBox(
          child: Container(
            key: Key(clave),
            width: x1 - x0,
            height: _altoPapel,
            decoration: const BoxDecoration(
              color: Color(0xFFF4F2EE),
              boxShadow: [BoxShadow(color: Colors.black54, blurRadius: 8, offset: Offset(0, 4))],
            ),
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: _anchoPapel,
                maxWidth: _anchoPapel,
                child: Transform.translate(offset: Offset(-x0, 0), child: _papel(principal: x0 == 0)),
              ),
            ),
          ),
        ),
      );

  Widget _txt(String v, {double tam = 22, Color color = _tinta, Key? clave}) => Text(v,
      key: clave,
      maxLines: 1,
      softWrap: false,
      textScaler: TextScaler.noScaling,
      style: TextStyle(color: color, fontSize: tam, fontWeight: FontWeight.w700, fontFamily: 'monospace', height: 1.1));

  Widget _negativo(String v, double tam) =>
      Container(color: _tinta, padding: const EdgeInsets.symmetric(horizontal: 3), child: _txt(v, tam: tam, color: Colors.white));

  Widget _papel({required bool principal}) {
    final t = a.tirilla!;
    final ruta = t.ruta;
    final renglones = [
      for (var i = 0; i < ruta.length && i < 2 * _letrasRenglon; i += _letrasRenglon)
        ruta.substring(i, i + _letrasRenglon > ruta.length ? ruta.length : i + _letrasRenglon),
    ];
    Widget linea(double x, double y, double alto) => Positioned(left: x, top: y, width: 1.6, height: alto, child: const ColoredBox(color: _tinta));
    Widget raya(double x, double y, double ancho) => Positioned(left: x, top: y, width: ancho, height: 1.2, child: const ColoredBox(color: Color(0xAA1B1B1D)));
    Widget en(double x, double y, Widget w) => Positioned(left: x, top: y, child: w);
    return SizedBox(
      width: _anchoPapel,
      height: _altoPapel,
      child: Stack(children: [
        en(18, 18, _negativo('DEP', 19)),
        en(16, 58, _txt(a.id, tam: 32, clave: principal ? const Key('indicativoTransito') : null)),
        en(48, 108, _negativo('W', 17)),
        // Hora, tipo y velocidad.
        linea(196, 14, 122),
        en(202, 42, _txt(t.hora)),
        raya(196, 69, 116),
        en(202, 75, _txt('${a.tipo} ${a.datosAerolinea.pesada ? 'H' : 'M'}')),
        linea(312, 69, 67),
        en(202, 106, _txt(t.velocidad)),
        // Punto de salida.
        linea(376, 14, 122),
        en(398, 20, _txt(t.fijo)),
        raya(376, 50, 108),
        raya(376, 112, 108),
        // Nivel.
        linea(484, 14, 122),
        en(496, 20, _txt(t.nivel)),
        // Origen, destino y ruta.
        linea(566, 14, 122),
        en(582, 16, _txt('MDSD')),
        Positioned(right: 1060 - 928, top: 16, child: _txt(a.destino)),
        raya(566, 44, 372),
        for (var i = 0; i < renglones.length; i++) en(572, 52.0 + 28 * i, _txt(renglones[i].trimLeft(), tam: 20)),
        raya(566, 118, 372),
        // Matrícula, transpondedor y fecha.
        linea(938, 14, 122),
        en(948, 18, _txt(t.matricula, tam: 20)),
        en(948, 62, _txt(a.codigo)),
        en(948, 94, _txt('${t.fecha} ${t.reglas}', tam: 19)),
      ]),
    );
  }
}
