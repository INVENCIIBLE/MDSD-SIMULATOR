// Hoja de apuntes: un papel en blanco con columnas donde se escribe en
// cualquier lado y se ponen marcas. X = ocupa la pista; X en un círculo = la
// abandonó.

import 'package:flutter/material.dart';

enum UtilApuntes { texto, equis, circulo, borrar }

class _Apunte {
  Offset pos;
  bool? circulo; // null: es un texto
  final TextEditingController texto = TextEditingController();
  final FocusNode foco = FocusNode();
  _Apunte(this.pos, [this.circulo]);
  bool get esTexto => circulo == null;
  void cerrar() {
    texto.dispose();
    foco.dispose();
  }
}

/// Lo escrito en la hoja. Vive en la pantalla, para que no se pierda al
/// plegarla.
class Apuntes extends ChangeNotifier {
  final List<_Apunte> _lista = [];
  UtilApuntes util = UtilApuntes.texto;

  bool get escribiendo => _lista.any((a) => a.foco.hasFocus);
  int get equis => _lista.where((a) => a.circulo == false).length;
  int get circulos => _lista.where((a) => a.circulo == true).length;
  List<String> get textos => [for (final a in _lista) if (a.esTexto) a.texto.text];

  void elegir(UtilApuntes u) {
    util = u;
    notifyListeners();
  }

  void _agregar(_Apunte a) {
    _lista.add(a);
    if (a.esTexto) {
      a.foco.addListener(() {
        // Un texto que se quedó vacío no deja nada en la hoja.
        if (!a.foco.hasFocus && a.texto.text.trim().isEmpty) _quitar(a);
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_lista.contains(a)) a.foco.requestFocus();
      });
    }
    notifyListeners();
  }

  void _quitar(_Apunte a) {
    if (!_lista.remove(a)) return;
    notifyListeners();
    WidgetsBinding.instance.addPostFrameCallback((_) => a.cerrar());
  }

  void _cambiar(VoidCallback f) {
    f();
    notifyListeners();
  }

  void limpiar() {
    for (final a in List.of(_lista)) {
      _quitar(a);
    }
  }

  @override
  void dispose() {
    for (final a in _lista) {
      a.cerrar();
    }
    _lista.clear();
    super.dispose();
  }
}

const _tinta = Color(0xFF1A237E);
const _renglon = 26.0;

class HojaApuntes extends StatelessWidget {
  final Apuntes apuntes;
  final VoidCallback? alPlegar;
  final int columnas;
  const HojaApuntes(this.apuntes, {super.key, this.alPlegar, this.columnas = 4});

  Widget _util(UtilApuntes u, Widget dibujo, String ayuda) => Tooltip(
        message: ayuda,
        child: InkWell(
          key: ValueKey('util_${u.name}'),
          canRequestFocus: false,
          onTap: () => apuntes.elegir(u),
          child: Container(
            width: 38,
            height: 32,
            alignment: Alignment.center,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(
              color: apuntes.util == u ? const Color(0xFFFFE082) : Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: apuntes.util == u ? const Color(0xFFFF8F00) : const Color(0xFFB0BEC5), width: apuntes.util == u ? 2 : 1),
            ),
            child: dibujo,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: apuntes,
        builder: (context, _) => Container(
          key: const Key('hojaApuntes'),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: const Color(0xFFFFFDF3), borderRadius: BorderRadius.circular(8)),
          child: Material(
            color: Colors.transparent,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                color: const Color(0xFFECEFF1),
                padding: const EdgeInsets.fromLTRB(8, 5, 2, 5),
                child: Row(children: [
                  _util(UtilApuntes.texto, const Text('Abc', style: TextStyle(color: _tinta, fontWeight: FontWeight.w700, fontSize: 13)), 'Escribir: toque en cualquier lado'),
                  _util(UtilApuntes.equis, const _Equis(false, 18), 'X: ocupa la pista'),
                  _util(UtilApuntes.circulo, const _Equis(true, 22), 'X en un círculo: abandonó la pista'),
                  _util(UtilApuntes.borrar, const Icon(Icons.backspace_outlined, size: 17, color: Color(0xFF455A64)), 'Borrar lo que toque'),
                  const Spacer(),
                  IconButton(
                    key: const Key('limpiarHoja'),
                    tooltip: 'Hoja nueva',
                    visualDensity: VisualDensity.compact,
                    onPressed: apuntes.limpiar,
                    icon: const Icon(Icons.note_add_outlined, size: 19, color: Color(0xFF455A64)),
                  ),
                  if (alPlegar != null)
                    IconButton(
                      key: const Key('plegarHoja'),
                      tooltip: 'Plegar la hoja',
                      visualDensity: VisualDensity.compact,
                      onPressed: alPlegar,
                      icon: const Icon(Icons.close, size: 19, color: Color(0xFF455A64)),
                    ),
                ]),
              ),
              Expanded(child: LayoutBuilder(builder: (_, c) => _papel(c.biggest))),
            ]),
          ),
        ),
      );

  Widget _papel(Size tam) => Stack(clipBehavior: Clip.hardEdge, children: [
        Positioned.fill(
          child: GestureDetector(
            key: const Key('papel'),
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              final p = d.localPosition;
              switch (apuntes.util) {
                case UtilApuntes.texto:
                  apuntes._agregar(_Apunte(p - const Offset(2, _renglon / 2)));
                case UtilApuntes.equis:
                case UtilApuntes.circulo:
                  FocusManager.instance.primaryFocus?.unfocus();
                  apuntes._agregar(_Apunte(p - const Offset(15, 15), apuntes.util == UtilApuntes.circulo));
                case UtilApuntes.borrar:
                  FocusManager.instance.primaryFocus?.unfocus();
              }
            },
            child: CustomPaint(painter: _PapelPainter(columnas)),
          ),
        ),
        for (final a in apuntes._lista)
          Positioned(
            key: ObjectKey(a),
            // Si la hoja cambia de tamaño, nada queda fuera de ella.
            left: a.pos.dx.clamp(0, tam.width > 34 ? tam.width - 34 : 0),
            top: a.pos.dy.clamp(0, tam.height > 30 ? tam.height - 30 : 0),
            child: GestureDetector(
              onTap: a.esTexto && apuntes.util != UtilApuntes.borrar
                  ? null
                  : () {
                      if (apuntes.util == UtilApuntes.borrar) return apuntes._quitar(a);
                      apuntes._cambiar(() => a.circulo = !a.circulo!);
                    },
              onPanUpdate: (d) => apuntes._cambiar(() => a.pos += d.delta),
              child: a.esTexto ? _texto(a, tam) : Padding(padding: const EdgeInsets.all(2), child: _Equis(a.circulo!, 26)),
            ),
          ),
      ]);

  Widget _texto(_Apunte a, Size tam) => IgnorePointer(
        ignoring: apuntes.util == UtilApuntes.borrar,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: 24, maxWidth: (tam.width - a.pos.dx).clamp(34, 400), minHeight: _renglon),
          child: IntrinsicWidth(
            child: TextField(
              controller: a.texto,
              focusNode: a.foco,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(color: _tinta, fontSize: 15, fontWeight: FontWeight.w600, height: 1.2),
              cursorColor: _tinta,
              decoration: const InputDecoration(isDense: true, border: InputBorder.none, contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 4)),
              onTapOutside: (_) => a.foco.unfocus(),
              onEditingComplete: () {},
              // Enter baja un renglón en la misma columna; en uno vacío, termina.
              onSubmitted: (t) {
                if (t.trim().isEmpty) return a.foco.unfocus();
                apuntes._agregar(_Apunte(a.pos + const Offset(0, _renglon)));
              },
            ),
          ),
        ),
      );
}

class _PapelPainter extends CustomPainter {
  final int columnas;
  const _PapelPainter(this.columnas);
  @override
  void paint(Canvas c, Size s) {
    final r = Paint()..color = const Color(0xFFDDE7EE);
    for (var y = _renglon; y < s.height; y += _renglon) {
      c.drawLine(Offset(0, y), Offset(s.width, y), r);
    }
    final v = Paint()
      ..color = const Color(0xFF90A4AE)
      ..strokeWidth = 1.4;
    for (var i = 1; i < columnas; i++) {
      c.drawLine(Offset(s.width * i / columnas, 0), Offset(s.width * i / columnas, s.height), v);
    }
  }

  @override
  bool shouldRepaint(_PapelPainter v) => v.columnas != columnas;
}

class _Equis extends StatelessWidget {
  final bool circulo;
  final double tam;
  const _Equis(this.circulo, this.tam);
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(tam), painter: _EquisPainter(circulo));
}

class _EquisPainter extends CustomPainter {
  final bool circulo;
  const _EquisPainter(this.circulo);
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = circulo ? const Color(0xFF2E7D32) : const Color(0xFFC62828)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final m = s.width * (circulo ? 0.3 : 0.16), w = s.width;
    c.drawLine(Offset(m, m), Offset(w - m, w - m), p);
    c.drawLine(Offset(w - m, m), Offset(m, w - m), p);
    if (circulo) c.drawCircle(s.center(Offset.zero), w / 2 - 1.3, p..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_EquisPainter v) => v.circulo != circulo;
}
