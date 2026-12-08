# Torre MDSD

Simulador de torre de control por voz, en español, para el Aeropuerto Internacional de Las Américas (MDSD, Santo Domingo). Hecho en Flutter para iPhone, Android y web.

Estos simuladores son con fines de ocio y no sustituyen los oficiales de ninguna institución.

Para jugar en el navegador (Chrome o Edge): https://invenciible.github.io/MDSD-SIMULATOR/

## Qué hace este primer modelo

- Pista 18/36 (se elige cuál está en uso al empezar el turno).
- Llegadas: entran a 10 NM, llaman en final, aterrizan si se les autoriza, libran y ruedan a su posición.
- Salidas: llaman desde su posición, retroceso, rodaje al punto de espera, alineación (con backtrack si hace falta), despegue y transferencia a salida.
- Voz: micrófono continuo en español y pilotos con voces distintas. También se puede escribir la orden.
- Puntos, faltas, ida al aire, choques y tres dificultades.

## Cómo correrlo

```
flutter pub get
flutter run -d chrome        # web (use Chrome o Edge)
flutter run                  # teléfono conectado
flutter test                 # pruebas del motor, del intérprete y de la pantalla
```

En la web, `?semilla=7` al final de la dirección repite siempre el mismo tráfico.

## Frases de ejemplo

- «JetBlue 1164, pista 18, autorizado a aterrizar»
- «JetBlue 1164, ruede a posición papa 13 vía delta»
- «Arajet 537, retroceso y encendido aprobado»
- «Arajet 537, ruede a punto de espera pista 18»
- «Arajet 537, ruede a posición y mantenga pista 18»
- «Arajet 537, detrás del tránsito en final, ruede a posición y mantenga detrás»
- «Arajet 537, pista 18, autorizado a despegar»
- «Arajet 537, contacte salida 119 decimal 3»
- «mantenga posición», «continúe rodaje», «ida al aire», «prevea abandonar pista en charlie», «backtrack pista 36»

## Estructura

| Archivo | Qué hace |
|---|---|
| `lib/juego/torre/mdsd_datos.dart` | Nodos y aristas del aeródromo. Generado: no se edita a mano. |
| `lib/juego/torre/fraseologia.dart` | Intérprete de frases: texto oído → `Orden`. |
| `lib/juego/torre/motor_torre.dart` | Motor del juego en Dart puro. Avanza con `tick(dt)` y emite `Transmision`. |
| `lib/screens/juego/torre_screen.dart` | Pantalla: mapa, HUD, lista, registro, menú. |
| `lib/services/voz_torre.dart` | Micrófono, voces de pilotos y sonidos. |
| `herramientas/torre_grafo/generar_mdsd.py` | Genera el grafo desde las cartas y lo dibuja sobre la carta. |
| `docs/grafo_mdsd.png` | El grafo dibujado sobre el plano de aeródromo, para validarlo. |

## El aeródromo

Cartas: AD 2-15 Plano de aeródromo (efectiva 04 SEP 25, AIRAC 6-25) y AD 2-17 Plano de estacionamiento (efectiva 22 ENE 26, AIRAC 1-26). Coordenadas en metros, x al este, y al norte, origen en el ARP.

- Pista 18/36: 2991 × 45 m. La 17/35 aparece cerrada en la carta y solo se dibuja.
- Calles hacia la pista desde la plataforma: A (cabecera 18), C (a 752 m del umbral 18) y D (a 1401 m).
- No hay calle paralela: para despegar por la 36 se entra por D (o C) y se hace backtrack.
- Puestos: C-1 a C-16 (carga), P-11 a P-18 (terminal norte) y L-1 a L-7 (satélite).

### Supuestos por confirmar

- Pista 18: las llegadas libran por D; las pesadas toman la pista completa, giran 180° y vuelven a D. Las salidas esperan en A.
- Pista 36: las llegadas libran por C (pueden pedir D o A); las salidas esperan en D y hacen backtrack.
- Todos los puestos salen con retroceso.
- Las aerolíneas y sus posiciones son un supuesto inicial: pasajeros a P y L, carga (UPS, Amerijet, FedEx) a C.
- Frecuencia de salida: 119 decimal 3 (APP de la carta).

## Pendiente

Modo especial con mareos, calle cerrada, aeropuerto lleno, ranking y registro de frases en Supabase, multijugador instructor/instruido (falta `instantanea()`), generador de miles de frases y posiciones fijas por aerolínea.
