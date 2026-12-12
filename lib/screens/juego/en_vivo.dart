// «En línea ahora» del menú: cuántos tienen el simulador abierto y cuántos
// están practicando, y las salas que dejan mirar. Los datos vienen del
// vestíbulo (web/vestibulo.js).

part of 'torre_screen.dart';

class _SeccionEnVivo extends StatelessWidget {
  final bool permitir;
  final ValueChanged<bool> alCambiar;
  final void Function(EnLinea) alMirar;
  const _SeccionEnVivo({required this.permitir, required this.alCambiar, required this.alMirar});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Vestibulo>(
      valueListenable: vestibulo,
      builder: (context, v, _) {
        final salas = v.salasAbiertas;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Titulo('En línea ahora'),
            if (!salaDisponible)
              const Text('Solo en la página web (Chrome o Edge).', style: TextStyle(color: Colors.white54, fontSize: 13))
            else if (v.gente.isEmpty)
              const Text(
                'Buscando quién está conectado…',
                key: Key('enLinea'),
                style: TextStyle(color: Colors.white54, fontSize: 13),
              )
            else
              Text.rich(
                key: const Key('enLinea'),
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${v.practicando} ',
                      style: const TextStyle(color: Colors.lightGreenAccent, fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    TextSpan(
                      text: v.practicando == 1 ? 'persona practicando' : 'personas practicando',
                      style: const TextStyle(color: Colors.white),
                    ),
                    TextSpan(
                      text: '  ·  ${v.gente.length} con el simulador abierto (contándolo a usted)',
                      style: const TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                  ],
                ),
              ),
            SwitchListTile(
              key: const Key('permitirEspectadores'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Dejar que otros miren mi turno', style: TextStyle(color: Colors.white)),
              subtitle: const Text(
                'Al empezar el turno aparece aquí con su nombre y otros pueden entrar como espectadores: ven el mapa, la frecuencia y su cursor. '
                'Su micrófono del chat arranca apagado.',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              value: permitir,
              onChanged: salaDisponible ? alCambiar : null,
            ),
            if (salas.isNotEmpty) ...[
              const SizedBox(height: 4),
              const Text(
                'Salas que se pueden mirar',
                style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w700),
              ),
              for (final p in salas)
                ListTile(
                  key: Key('sala_${p.sala}'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(p.estado == 'instructor' ? Icons.school : Icons.flight_takeoff, color: Colors.white70),
                  title: Text(p.nombre.isEmpty ? 'Sin nombre' : p.nombre, style: const TextStyle(color: Colors.white)),
                  subtitle: Text(
                    p.estado == 'instructor' ? 'Clase con instructor${p.pista.isNotEmpty ? ' · pista ${p.pista}' : ''}' : 'Practicando${p.pista.isNotEmpty ? ' · pista ${p.pista}' : ''}',
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  trailing: FilledButton.tonalIcon(onPressed: () => alMirar(p), icon: const Icon(Icons.visibility, size: 18), label: const Text('Mirar')),
                ),
            ],
          ],
        );
      },
    );
  }
}
