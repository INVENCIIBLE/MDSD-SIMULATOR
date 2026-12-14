// Ventanas de plan de vuelo como las del sistema de MDPC: Non Active FPL
// (salidas sin ETD), Planning Window (doble clic en un vuelo) y Departure FPL
// (salidas con ETD, con el estado GND-DEP que el controlador va cambiando).

part of 'torre_screen.dart';

const _fplFondo = Color(0xFF7D888C);
const _fplTarjeta = Color(0xFF86919A);
const _fplTitulo = Color(0xFFB9C0C3);
const _fplEtiqueta = Color(0xFF1E272B);
const _fplLetra = TextStyle(color: Colors.white, fontFamily: 'monospace', fontWeight: FontWeight.w700, fontSize: 13, letterSpacing: 1);

extension _VentanasFpl on _TorreScreenState {
  /// Marco gris con la barra de título, como las ventanas del sistema.
  Widget _ventanaFpl(String titulo, Widget hijo, {Key? key}) => Container(
        key: key,
        decoration: BoxDecoration(color: _fplFondo, border: Border.all(color: const Color(0xFFD5DADC), width: 2)),
        child: Column(children: [
          Container(
            width: double.infinity,
            color: _fplTitulo,
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(titulo, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFEEF1F2), fontSize: 15, fontFamily: 'serif', shadows: [Shadow(color: Colors.black45, offset: Offset(1, 1))])),
          ),
          Expanded(child: Padding(padding: const EdgeInsets.all(4), child: hijo)),
        ]),
      );

  // ---------------------------------------------------------- Non Active FPL

  Widget _nonActiveFpl(MotorTorre m) {
    final lista = fplNoActivos(m);
    return _ventanaFpl(
      'Non Active FPL',
      key: const Key('nonActiveFpl'),
      lista.isEmpty
          ? const Center(child: Text('Sin planes de vuelo', style: TextStyle(color: Colors.white70, fontFamily: 'monospace')))
          : ListView(padding: EdgeInsets.zero, children: [for (final t in lista) _tarjetaFpl(m, t)]),
    );
  }

  Widget _tarjetaFpl(MotorTorre m, Tira t) {
    final p = planDe(m, t);
    String h(String v) => v.isEmpty ? '----' : v;
    return GestureDetector(
      key: ValueKey('fpl_${t.id}'),
      onTap: () => _elegir(t.id),
      onDoubleTap: () => _abrirPlanning(t.id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 3),
        padding: const EdgeInsets.fromLTRB(10, 5, 8, 5),
        decoration: BoxDecoration(
          color: _fplTarjeta,
          border: Border.all(color: t.id == seleccionado ? Colors.white : const Color(0xFFCDD3D6), width: t.id == seleccionado ? 2 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Text(p.callsign, style: _fplLetra), const Spacer(), Text(h(p.eet), style: _fplLetra)]),
          Padding(
            padding: const EdgeInsets.only(left: 26, top: 2),
            child: Text('${p.tas.padRight(5)}  ${p.fr}  ${p.adep}  ${p.ades}  W', maxLines: 1, overflow: TextOverflow.clip, style: _fplLetra),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 2),
            child: Text('${p.tipo.padRight(4)}  ${p.wtc} R ${p.ft}  ${h(p.etd)}  ${h(p.eta)}', maxLines: 1, overflow: TextOverflow.clip, style: _fplLetra),
          ),
        ]),
      ),
    );
  }

  // ---------------------------------------------------------- Departure FPL

  static const _columnasSalida = [('DS', 28.0), ('ETD', 46.0), ('ADEP', 50.0), ('CALLSIGN', 92.0), ('SID', 70.0), ('DRW', 38.0), ('BPX', 56.0), ('CFL', 38.0), ('GND-DEP', 104.0), ('OP TEXT', 70.0)];

  Widget _departureFpl(MotorTorre m) {
    final lista = fplSalidas(m);
    final ancho = _columnasSalida.fold<double>(0, (s, c) => s + c.$2) + 8;
    Widget celda(String t, double w, {Color color = Colors.white}) => SizedBox(
          width: w,
          child: Text(t, maxLines: 1, overflow: TextOverflow.clip, style: _fplLetra.copyWith(color: color)),
        );
    final cabecera = Row(children: [for (final c in _columnasSalida) celda(c.$1, c.$2, color: _fplEtiqueta)]);
    Widget fila(Tira t) {
      final p = planDe(m, t);
      final w = _columnasSalida.map((c) => c.$2).toList();
      return GestureDetector(
        key: ValueKey('dep_${t.id}'),
        onTap: () => _elegir(t.id),
        onDoubleTap: () => _abrirPlanning(t.id),
        child: Container(
          color: t.id == seleccionado ? const Color(0x33FFFFFF) : Colors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            celda('', w[0]),
            celda(p.etd, w[1]),
            celda(p.adep, w[2]),
            celda(p.callsign, w[3]),
            celda('', w[4]), // SID: el simulador aún no las tiene
            celda(p.drw, w[5]),
            celda('', w[6]),
            celda('', w[7]),
            SizedBox(width: w[8], child: _selectorGndDep(m, t, clave: 'gnd_${t.id}')),
            celda('', w[9]),
          ]),
        ),
      );
    }

    return _ventanaFpl(
      'Departure FPL',
      key: const Key('departureFpl'),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: ancho,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            cabecera,
            const SizedBox(height: 2),
            Expanded(
              child: lista.isEmpty
                  ? const Align(alignment: Alignment.topLeft, child: Text('Ponga la ETD en la Planning Window', style: TextStyle(color: Colors.white70, fontFamily: 'monospace')))
                  : ListView(padding: EdgeInsets.zero, children: [for (final t in lista) fila(t)]),
            ),
          ]),
        ),
      ),
    );
  }

  /// Menú para cambiar el estado GND-DEP (RQ-ATC, PUSH-BACK, TAXYING,
  /// RELEASED, TAKE OFF).
  Widget _selectorGndDep(MotorTorre m, Tira t, {required String clave, VoidCallback? alCambiar, Color color = Colors.white}) => InkWell(
        key: ValueKey(clave),
        onTap: () async {
          final e = await showDialog<String>(
            context: context,
            builder: (ctx) => SimpleDialog(
              backgroundColor: _fplFondo,
              title: Text('GND-DEP  ${t.id}', style: _fplLetra.copyWith(fontSize: 15)),
              children: [
                for (final e in estadosGndDep)
                  SimpleDialogOption(
                    key: ValueKey('gndOpcion_$e'),
                    onPressed: () => Navigator.pop(ctx, e),
                    child: Text(e, style: _fplLetra.copyWith(color: e == t.gndDep ? Colors.amberAccent : Colors.white)),
                  ),
              ],
            ),
          );
          if (e == null) return;
          cambiarGndDep(m, t.id, e);
          _refrescar();
          alCambiar?.call();
        },
        child: Text(t.gndDep, maxLines: 1, overflow: TextOverflow.clip, style: _fplLetra.copyWith(color: color, decoration: TextDecoration.underline, decorationColor: Colors.white54)),
      );

  // ---------------------------------------------------------- Planning Window

  Future<void> _abrirPlanning(String id) async {
    final m = motor;
    if (m == null || m.tira(id) == null) return;
    _elegir(id);
    String aviso = '';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setDialogo) {
        final t = m.tira(id);
        if (t == null) {
          return AlertDialog(content: const Text('Ese vuelo ya no está.'), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))]);
        }
        final p = planDe(m, t);
        void ponerEtd() {
          final e = activarFpl(m, id);
          aviso = e ?? 'ETD ${m.tira(id)?.hora ?? ''}: pasado a Departure FPL.';
          _refrescar();
          setDialogo(() {});
        }

        return Dialog(
          key: const Key('planningWindow'),
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: _planningWindow(m, t, p, ponerEtd, aviso, () => Navigator.pop(ctx), () => setDialogo(() {})),
          ),
        );
      }),
    );
  }

  Widget _planningWindow(MotorTorre m, Tira t, PlanVuelo p, VoidCallback ponerEtd, String aviso, VoidCallback cerrar, VoidCallback refrescar) {
    Widget caja(String etiqueta, String valor, double ancho, {Key? key, VoidCallback? onTap, Widget? hijo, bool resaltar = false}) => Padding(
          padding: const EdgeInsets.fromLTRB(0, 2, 8, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (etiqueta.isNotEmpty) Text(etiqueta, style: const TextStyle(color: _fplEtiqueta, fontFamily: 'monospace', fontSize: 12, fontWeight: FontWeight.w700)),
            GestureDetector(
              key: key,
              onTap: onTap,
              onDoubleTap: onTap,
              child: Container(
                width: ancho,
                height: 26,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: resaltar ? const Color(0xFF5E6A70) : Colors.transparent,
                  border: Border.all(color: resaltar ? Colors.amberAccent : const Color(0xFFE3E7E9), width: resaltar ? 2 : 1.4),
                ),
                child: hijo ?? Text(valor, maxLines: 1, overflow: TextOverflow.clip, style: _fplLetra),
              ),
            ),
          ]),
        );
    Widget area(String etiqueta, String valor, {double alto = 52}) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(etiqueta, style: const TextStyle(color: _fplEtiqueta, fontFamily: 'monospace', fontSize: 12, fontWeight: FontWeight.w700)),
            Container(
              width: double.infinity,
              height: alto,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(border: Border.all(color: const Color(0xFFE3E7E9), width: 1.4)),
              child: Text(valor, style: _fplLetra),
            ),
          ]),
        );
    Widget boton(String b) => Container(
          margin: const EdgeInsets.fromLTRB(0, 0, 6, 6),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: const Color(0xFF8C979B), border: Border.all(color: const Color(0xFFDDE2E4))),
          child: Text(b, style: const TextStyle(color: Color(0xFF3A4448), fontFamily: 'monospace', fontWeight: FontWeight.w700, fontSize: 12)),
        );
    final sinEtd = p.etd.isEmpty;
    return Container(
      decoration: BoxDecoration(color: _fplFondo, border: Border.all(color: const Color(0xFFD5DADC), width: 2)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          color: const Color(0xFF1E63C8),
          padding: const EdgeInsets.fromLTRB(8, 3, 2, 3),
          child: Row(children: [
            const Expanded(child: Text('Planning Window', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 17, fontFamily: 'serif'))),
            IconButton(key: const Key('cerrarPlanning'), visualDensity: VisualDensity.compact, onPressed: cerrar, icon: const Icon(Icons.close, color: Colors.white, size: 18)),
          ]),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(children: [for (final b in ['CREATE', 'MODIFY', 'TERM', 'ESTIM', 'RESET', 'VALID', 'COPY', 'SPLIT', 'FIND', 'F RPL', 'STEREO', 'PREV', 'NEXT']) boton(b)]),
              Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
                caja('ORIG', 'FPL', 44),
                caja('CALLSIGN', p.callsign, 100),
                caja('SSR', '', 50),
                caja('FR', p.fr, 24),
                caja('FT', p.ft, 24),
                caja('NR', p.nr, 32),
                caja('TYPE', p.tipo, 56),
                caja('WTC', p.wtc, 26),
              ]),
              caja('COMMS/APP/NAV EQUIP', '', 380),
              caja('SURV EQUIP', '', 180),
              Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
                caja('ADEP', p.adep, 52),
                caja('EOBT', p.eobt, 48),
                caja('ETD', sinEtd ? '----' : p.etd, 52, key: const Key('etdPlanning'), onTap: sinEtd ? ponerEtd : null, resaltar: sinEtd),
                caja('ATD', '', 48),
                caja('ADES', p.ades, 52),
                caja('EET', p.eet, 48),
                caja('ALTN', '', 52),
                caja('TAS', p.tas, 60),
                caja('RFL', p.rfl, 40),
              ]),
              Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
                caja('SID', '', 80),
                caja('DRW', p.drw, 34),
                caja('GND-DEP', p.gndDep, 110, hijo: _selectorGndDep(m, t, clave: 'gndPlanning', alCambiar: refrescar)),
                caja('DSEQ', '', 30),
                caja('EOBT', p.eobt, 48),
              ]),
              Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
                caja('STAR', '', 80),
                caja('ARW', '', 34),
                caja('GND-ARR', '', 110),
                caja('ASEQ', '', 30),
                caja('ETA', p.eta, 48),
                caja('STAND', posicionEscrita(p.stand), 70),
              ]),
              area('ROUTE', ''),
              area('OTHER INFORMATION', ''),
              area('SUPPLEMENTARY INFORMATION', '', alto: 36),
              Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
                caja('BPN', '', 50),
                caja('ETB', '', 44),
                caja('EFL', '', 38),
                caja('CFL', '', 38),
                caja('BPX', '', 60),
                caja('ETX', '', 48),
                caja('XFL', '', 38),
                caja('COORD/LAM', '', 90),
              ]),
              Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
                caja('SECTORS', '', 80),
                caja('STATUS', p.status, 90),
                caja('U-FIR', '', 44),
                caja('D-FIR', '', 44),
                caja('COORD', '', 90),
                caja('OP TEXT', '', 90),
                caja('FMT', 'NEW', 40),
              ]),
              const SizedBox(height: 4),
              Text(
                aviso.isNotEmpty ? aviso : (sinEtd ? 'Toque ETD: se pone la hora actual + $minutosEtd min (${etdPropuesta(m)}) y el vuelo pasa a Departure FPL.' : 'En Departure FPL. Cambie GND-DEP con un toque.'),
                key: const Key('avisoPlanning'),
                style: const TextStyle(color: Colors.white, fontSize: 12.5, fontStyle: FontStyle.italic),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
