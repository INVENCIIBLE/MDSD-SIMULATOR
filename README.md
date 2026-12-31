# Torre MDSD

Simulador de torre de control por voz, en español, para el Aeropuerto Internacional de Las Américas (MDSD, Santo Domingo). Hecho en Flutter para iPhone, Android y web.

Estos simuladores son con fines de ocio y no sustituyen los oficiales de ninguna institución.

Para jugar en el navegador (Chrome o Edge): https://invenciible.github.io/MDSD-SIMULATOR/

## Qué hace este primer modelo

- Pista 18/36 (se elige cuál está en uso al empezar el turno).
- Llegadas: entran a 15 NM, llaman en final y aterrizan si se les autoriza. En la 18 pasan de delta y siguen por la pista hasta quedar frente a la calle F; ahí esperan (en silencio) la orden del giro de 180°.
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
- «Avianca 121, retroceso y encendido aprobado, cara norte» (o «cara sur»)
- «Copa 242, ruede al punto de espera alfa pista 18 vía delta, pista 18, charlie»
- «Copa 242, ruede vía delta, pista 18, abandone en charlie al punto de espera alfa de la pista 18»
- «Copa 242, realice un giro de 180 en su presente posición» (solo en la rampa entre P-18 y L-6)
- «mantenga posición», «continúe rodaje», «ida al aire», «prevea abandonar pista en charlie», «backtrack pista 36»

## Tercera tanda

- **Giro de 180 en foxtrot** (pista 18), una vez que el avión cruzó delta: «Copa 242, bienvenido, efectúe giro de 180 en foxtrot, abandone pista vía delta a posición papa 15», «… vía charlie y mantenga fuera de rampa», «… vía delta, expedite, tránsito 5 millas final» (rueda más rápido).
- **Tránsito a la vista**: «American 119, ¿tiene tránsito final corto a la vista pista 18?». Contesta «afirmativo» si el tránsito está a 6 millas o menos. Luego: «detrás del tránsito ruede a posición y mantenga pista 18, detrás»; entra cuando el tránsito cruza el umbral.
- **Retroceso largo o corto**: «Arajet 121, retroceso y encendido aprobado, pista 18, efectúe retroceso largo». El retroceso termina detrás de la posición: corto, en la posición vecina (de P-14 a P-13); largo, hasta L-6. El avión retrocede siempre que se le aprueba y no se detiene por lo que tenga detrás: si choca, termina el turno. Aprobar un retroceso con otro avión cruzando por detrás es falta.
- **Indicativos**: por nombre («Copa 242»), por signo OACI («charlie mike papa 242») o solo por el número si el nombre no se entendió («tropa 121»).
- **Aprendizaje**: cuando se llama dos veces a un avión solo por el número con la misma palabra delante, esa palabra queda aprendida como nombre de la aerolínea. También aprende correcciones de una palabra y guarda las frases no entendidas (se copian desde el menú). Se guarda en el dispositivo.
- **Puntos**: cada instrucción buena suma 1 punto, sin sonido. Un choque termina el turno.
- **Distintivos**: cada avión lleva una línea hasta su distintivo; se puede arrastrar alrededor del avión (radio limitado). El zoom se aleja hasta ver los 15 NM de final.

## Micrófono

En el menú, «Configurar y probar el micrófono» abre una pantalla para escoger el micrófono (navegador de computadora), ver su nivel y decir frases del juego para comprobar si se reconocen el avión y la instrucción. El micrófono elegido se guarda y se usa en la partida. Escoger micrófono para el reconocimiento necesita Chrome o Edge 133 o más nuevo de computadora (`SpeechRecognition.start(pista)`); en el teléfono manda el micrófono del sistema. Código en `lib/services/mic/`.

## Cuarta tanda

- **Voz**: mientras se oye al controlador ningún piloto habla; hacen fila y la colación del avión instruido va primero.
- **Llegadas**: se ven desde 50 NM, vienen de distintos cuadrantes y se establecen en final a 15 NM (ahí llaman). Cuando una toca el umbral, la siguiente está a 15 NM.
- **Frases**: «expedite pista libre» (ya con instrucción de abandonar); «detrás del tránsito ruede a posición y mantenga [pista 18] detrás» sin distintivo, para el que notificó el tránsito a la vista (colación «ruedo a posición y mantengo detrás»); «ruede a punto de espera alfa pista 18 vía rampa alfa»; los números de vuelo se dicen cifra por cifra; DWI es «Dominican».
- **Dificultad**: los puestos arrancan ocupados (35 %, 65 % o todos); los estacionados, también los de carga, piden retroceso; el que llega se queda en su puesto y más tarde pide salir. Cuando una llegada va a su puesto, un vecino pide retroceso: aprobarlo con la llegada en camino por detrás es falta. Con el aeropuerto lleno la llegada recibe el puesto de uno que hay que sacar antes.
- **Tirillas**: tablero de casillas (10 o más, con scroll); se arrastran a cualquier casilla. Check en las llegadas (solo recordatorio), clic derecho saca la tirilla, y la amarilla tiene huecos para hora de rodaje y de salida.

## Radio de Operaciones

Botón **OPS** junto al campo de texto: se mantiene pulsado para transmitir a Operaciones («Adelante Operaciones, Torre Américas», «Posición American 1114») y Operaciones contesta con voz. El botón **A TWR / A OPS** decide a quién va lo que se escribe. Con un servidor configurado contesta Claude Haiku; sin servidor hay un modo de respaldo con respuestas fijas. El servidor y los pasos para la clave están en `servidor/operaciones/LEEME.md`. Código: `lib/juego/torre/operaciones.dart`.

## Intérprete de voz con Haiku

Cuando el analizador local no reconoce el avión o la instrucción de una frase (el micrófono oyó mal), y hay servidor de Operaciones configurado, la transcripción se manda a la ruta `/interpretar` del mismo Worker con los aviones activos, las calles, las posiciones y la pista. Claude Haiku devuelve la frase canónica, que se ejecuta si el analizador ya la entiende; en el registro queda «Se oyó … Interpretado: …». Si Haiku no está seguro, o no hay servidor, todo sigue como antes. La pantalla del micrófono muestra lo oído y lo interpretado. Código: `Operaciones.interpretarVoz` y `MotorTorre.entiende`. Los tránsitos VFR también van en la lista que recibe Haiku (con su indicativo, «November 130 Charlie Romeo», y su estado), y Haiku conoce su fraseología; con un VFR, oír solo el indicativo ya no basta: si la instrucción no se entiende, se le pregunta a Haiku. Si Haiku no contesta, el registro lo dice una vez con el motivo.

## Quinta tanda

- **Radio de torre**: se habla manteniendo la barra espaciadora (o el botón TWR) y la instrucción sale al soltar; ya no hay micrófono abierto ni corte automático. Si el cursor está en el campo de texto, el espacio escribe (tocar el mapa lo suelta).
- **Retroceso condicionado**: «Copa 2424, tránsito B738 próximo a rodar detrás, luego del tránsito retroceso y encendido aprobado pista 18» o «…luego del segundo tránsito…». El avión espera a que pasen por detrás uno o dos tránsitos y retrocede solo, sin falta (`Orden.trasTransitos`, `Avion.retrocesoTras`). Si en 90 s no pasa nadie, retrocede.
- **Posición oculta**: la llegada ya no dice su posición y la tirilla muestra «—» hasta que se le pide a Operaciones («Torre, Dominican 754, posición L-5»). Sin posición conocida el piloto contesta «Confirme posición de estacionamiento» (`ConfigTorre.posicionesOcultas`).
- **Mantenga fuera de rampa**: tras librar sigue hasta D_1 o C_1 (justo antes de la rampa) y espera ahí.
- «Expedite, pista libre» tras la instrucción del giro solo apura y se colaciona así. «Recibido» y el viento («viento 180 grados 10 nudos») no estorban. «Continúe rodando vía delta a posición papa 16» vale con el avión detenido.
- Al estacionar desaparece la tirilla azul; el mismo avión sale después con el número siguiente (212 → 213).
- Retroceso en el satélite (L-1 a L-4): la nariz queda siempre hacia delta, que es la única salida.

## Clase con instructor

- Menú → «Clase con instructor». El instructor pulsa «Soy el instructor», elige la pista y abre la sala: sale un código de 5 letras. El estudiante lo escribe y pulsa «Entrar como estudiante»; su turno empieza vacío (sin tráfico automático).
- El turno corre en el navegador del estudiante. Cada medio segundo le manda al instructor una foto (aviones, tiras, puntos) y todas las líneas de la frecuencia; el instructor las ve en su mapa y, si quiere, oye a los pilotos.
- Desde su panel el instructor: pone llegadas en final (aerolínea, distancia, puesto o «sin puesto»), asigna o cambia el puesto de cada llegada, decide qué avión estacionado llama para salir, llena o vacía posiciones (una a una o todas), pausa y reinicia el turno.
- Llegada sin puesto: Operaciones contesta «aún no tiene posición asignada» hasta que el instructor se lo dé.
- Chat de voz siempre abierto entre todos los de la sala (WebRTC). Solo con ESPACIO pulsado el estudiante le habla a las aeronaves; el instructor lo oye siempre. Usen audífonos.
- Invitados: con el mismo código y «Entrar como invitado» entra cualquier cantidad de personas más. Ven el mapa y la frecuencia como el instructor, hablan y oyen a todos, pero no dan órdenes. Cada uno pone su nombre en el menú.
- Cursores: cada uno ve el puntero de los demás sobre el mapa, con su nombre (ámbar el instructor, celeste el estudiante, rosado los invitados). El instructor los apaga o prende para todos con el botón de la flecha.
- La sala es una estrella: todos se conectan al instructor y él reparte los datos; la voz va directa entre cada par. Con muchas personas la voz pesa más (cada uno manda su micrófono a todos).
- Conexión: `web/sala.js` con PeerJS (`web/peerjs.min.js`, MIT). Señalización por el servidor público gratuito de PeerJS y, si las redes no se ven, sus servidores TURN públicos. No usa el Worker. Para probar en local: `?peerhost=127.0.0.1:9000` con un servidor `peer` propio.
- Código: `lib/juego/torre/clase.dart` (foto y órdenes), `lib/screens/juego/instructor_screen.dart` (panel), `lib/services/sala/` (puente con JS).

## Ejercicio guiado por el instructor

Un tipo de ejercicio dentro de la clase con instructor (instructor, estudiante y, si quieren, invitados): **el instructor mueve los aviones a mano** mientras el estudiante controla por la voz del chat. Se escoge al abrir la sala («Tipo de ejercicio»: *Por voz* o *Guiado por el instructor*) y se puede cambiar en cualquier momento con el interruptor de arriba del panel.

- **Cómo se usa:** clic (o clic derecho; en pantalla táctil, dejar el dedo) sobre un avión o un sobrevuelo en el mapa del instructor, o los tres puntos de su fila en el panel. Sale un menú con lo que ese avión puede hacer ahora.
- **Retroceso:** *tradicional* (el de siempre; también «cara norte» o «cara sur») o *guiado*: se marca un punto en el mapa y el avión retrocede de cola, en línea recta, hasta ese punto.
- **Rodaje de las salidas:** *normal al punto de espera* (alfa con la pista 18, delta con la 36; también se ofrecen los otros) o *guiado*: se marcan varios puntos con clic y el avión rueda de punto en punto. En el último, clic derecho y **«Terminar aquí»** (o el botón «Terminar» de la barra verde). Los puntos solo valen sobre la rampa, la pista y las calles de rodaje; fuera de ahí el clic se rechaza.
- **Line up and wait y despegue:** como siempre (mismo movimiento, misma barra de parada, misma falta si la pista está ocupada), pero los dispara el instructor desde el menú.
- **Llegadas:** aterrizan solas (la ida al aire la ordena el instructor). Pista 18: «giro de 180 en F» o «giro de 180 al final de pista», y «abandonar por delta» (se detiene con la pista libre) o «directo a la posición». Pista 36: abandonar por charlie, delta o alfa, y detenerse o seguir directo a la posición. Después, rodaje normal a la posición o guiado; si el rodaje guiado termina sobre una posición libre, el avión queda estacionado ahí.
- **Los aviones no hablan solos.** «Que diga…» abre una lista de frases según lo que hace el avión (pide retroceso, listos para rodar, en final, pista libre, afirmativo…) o un cuadro para escribir cualquier cosa, y se escoge **español o inglés**. Lo que el estudiante dice con la barra queda escrito en la frecuencia, pero no mueve los aviones ni da puntos o faltas.
- **Sobrevuelos (tránsitos VFR):** «Vector» (se marca un punto y vuela hacia allá; al pasarlo sigue con ese rumbo), «Espera visual aquí» / «Continuar», «Llama a la torre» en español o en inglés, «Que diga otra cosa…» y «Quitarlo». Mientras el instructor no los toque, entran callados y esperan a 4 millas.
- En el mapa del instructor se ven en amarillo la guía de cada avión, en rosa el vector de cada VFR y en verde los puntos que se están marcando. El estudiante y los invitados no los ven.
- El avión que queda fuera de las líneas del grafo (tras una guía) se incorpora solo, en línea recta, cuando luego se le da un rodaje normal.
- Los choques cuentan igual que por voz: si el instructor cruza dos aviones, se acaba el turno.
- Código: `lib/juego/torre/guiado.dart` (motor), órdenes `guiado`, `gRetroceso`, `gRodar`, `gLlegada`, `gAccion`, `decir`, `vfrVector`, `vfrEspera` y `vfrQuitar` en `clase.dart`, y la sección «ejercicio guiado» de `instructor_screen.dart`. Pruebas en `test/guiado_test.dart`.

## Sexta tanda: siga tránsito y pista 36 con barra de parada

- **Siga tránsito**: «JetBlue 1164, siga tránsito en frente», «…siga tránsito retrocedido desde P-16 a punto de espera alfa pista 18» o «…siga tránsito en frente al punto de espera alfa pista 18 como número 2 para la salida». El avión no arranca hasta que el otro ruede y luego va detrás (`Clave.siga`, `Orden.sigueDesde`, `Orden.numeroSalida`, `Avion.sigueA`). Si no hay a quién seguir, contesta «Negativo, no identificamos el tránsito a seguir, confirme».
- **Pista 36**: «ruede al punto de espera delta pista 36 vía delta, mantenga fuera de pista»; «ruede a posición y mantenga pista 36 vía delta, rodaje vía pista aprobado» (o «line up and wait runway 36 via delta, taxi via the runway approved»); «pista 36 autorizado a despegar».
- **Barra de parada de delta**: botón BARRA D arriba a la derecha. Roja = encendida: nadie entra a la pista por delta. Con la 36 arranca encendida (con la 18 apagada). Ordenar entrar o despegar por delta con la barra encendida es falta (−50) y el piloto contesta «Negativo, barra de parada encendida en delta».
- **Llegadas por la 36**: después de cruzar delta, «bienvenido, abandone pista vía charlie, continúe a posición P-14» o «… mantenga fuera de rampa» (también «welcome, vacate runway via charlie, continue to position P-14»). Antes de delta no vale.
- **Inglés**: runway, taxi, holding point, line up and wait, cleared for takeoff/to land, vacate, hold short, follow traffic, number two for departure. Si la orden es en inglés, la colación también.
- **Instructor**: a una llegada en el aire se le puede dar una posición ocupada (sale «(ocupada)» en la lista); el que está ahí tendrá que salir antes de que entre. La de otra llegada no.

## Cada aerolínea en su idioma

- Inglés: JetBlue, American, Dominican, Delta y United (pedido); también Spirit, Frontier y las de carga (UPS, FedEx, Amerijet). Español: Avianca, Copa, Air Europa, República, Sky High e Iberia. Está en `Aerolinea.ingles` (`fraseologia.dart`).
- Los pilotos llaman y colacionan en su idioma, con voz inglesa (`en-US`) si opera en inglés. Números cifra por cifra («runway one eight», «one one niner decimal three»).
- Si la torre le habla a un avión en el otro idioma: falta (−50), el piloto no cumple y pide «Request instructions in English» / «Solicitamos las instrucciones en español». Un «recibido» o una frase sin idioma claro no cuenta.
- Con la barra sola el reconocedor empieza en el idioma del último avión que llamó y, apenas oye el indicativo, sigue en el idioma de ese avión (se reinicia una vez y se queda con el indicativo ya oído). Shift + barra o el botón EN fuerzan inglés.
- Ida al aire porque no lo autorizaron: «efectuando ida al aire, no teníamos instrucción de aterrizaje» / «going around, we had no landing clearance».
- Se apaga en el menú («Cada aerolínea en su idioma»): todos en español, como antes.

## Tiras de vuelo

Hay dos paneles, llegadas y salidas, y las tiras se arrastran para ordenarlas. Las de llegada aparecen solas. Las de salida están en la lista de abajo: se «imprimen» con doble clic (o el botón de la impresora) poniendo una hora 30 minutos o más después de la actual. Cada tira trae indicativo, tipo y categoría (M o H), origen, destino, gate y hora.

En computadora, las tiras tienen una sección a la derecha con marcas. Se configuran en la tarjeta «Tiras» del menú principal, por separado para las de aire y las de tierra: cada marca tiene un interruptor y un cuadrito para elegir dónde va. Hay idioma del avión (EN/ES), «C+APP» (condiciones + approach, solo aire) y las marcas propias que se quieran, de hasta 5 letras. En las de aire el centro es del check con «LAND» y las marcas van en las 4 esquinas; en las de tierra hay 6 lugares. Dos marcas nunca comparten lugar. En el turno, al tocar una opción queda solo esa, en negrita; al tocarla otra vez vuelven todas. El botón «Guardar en este navegador» la deja guardada para la próxima vez.

## Ejercicios

En el menú principal (tarjeta «Ejercicios», antes «Situaciones»):

- **¿Izquierda o derecha?** (`lib/screens/juego/ejercicios_salidas_screen.dart`): sale una pista y una SID (5J de la 18 o 5L de la 36) y se dice hacia dónde vira; un avión la vuela en vista de despegue. Recorre las 11 SID y da el porcentaje.
- **Secuencia de despegues pista 18**: fila de aviones (pesado/mediano/ligero, rápidos y lentos, IFR con SID 5J y VFR a MDJB o MDLR). Para cada uno se elige giro (izquierda, derecha o rumbo de pista) y demora por estela (sin demora, 2, 3 o 4 min). Reglas en `lib/juego/torre/ejercicios_salidas.dart`.
- **Cartas de salida normalizada (SID)** (`lib/screens/juego/armar_sid_screen.dart`): arriba se elige la pista, 36 o 18, y cada una lleva su propia cuenta. Tiene cuatro modos. En «Puntos» (el inicial) se ven las trazas de todas las salidas, se señala un punto del mapa y se elige su nombre; el que no sale a la primera vuelve al final. En «Rutas» sale un plan de vuelo con una SID de la pista y se marcan sus puntos en orden sobre el mapa de la carta. Al comprobar, el avión vuela lo marcado: verde hasta donde iba bien y rojo en el tramo equivocado. En «Virajes» sale un avión al azar (aerolínea, número y destino de los del simulador) y se dice qué hace después de despegar: izquierda, derecha o recto, en orden; los virajes salen de la geometría de la carta y menos de 10° cuenta como recto. En «Destinos» se pregunta qué SID le toca a un avión según el punto al que va y a qué puntos se dirige cada SID, según el recuadro de referencia (ENR 3.5.1.1); CHUMA vale por NUBIX y por TIBEK, y PALAS sale por SERTI solo a última instancia. Lleva el mapa de la FIR Santo Domingo (ENR 6.1-2) con sus puntos limítrofes: se contesta también tocando el mapa, el avión vuela la SID y sigue directo hasta el punto, y al tocar una salida del recuadro se ve adónde lleva. La que se falla vuelve al final, y sin «De memoria» se ve el recuadro (`lib/juego/torre/destinos_sid.dart` y `mapa_fir.dart`). Con «De memoria», en los otros tres modos, el mapa no da nombres ni enseña lo marcado hasta comprobar, y los puntos se eligen por nombre en la lista; lo logrado se cuenta aparte. Se puede repetir, ver la correcta, pedir otra al azar o elegirla. COSCO antes de KNAPS vale con y sin marcar (el dibujo pasa por ahí, la tabla no lo lleva). Lógica en `lib/juego/torre/armar_sid.dart`. «Iniciar prueba definitiva» abre un examen de 20 preguntas al azar, 10 de cada pista, mezcladas: por pista, los virajes de todas sus salidas (11 de las 20) y el resto entre rutas y puntos. Es de memoria y con una respuesta por pregunta; al comprobar, el avión vuela lo contestado y la pregunta queda marcada como buena o mala. Al final da la nota y repasa cada pregunta sobre el mapa (`lib/juego/torre/prueba_sid.dart` y `lib/screens/juego/prueba_sid_screen.dart`).
- **Personal en pista** (`lib/screens/juego/personal_pista_screen.dart`, reglas en `lib/juego/torre/personal_pista.dart`): Juliet Tango, Vigilancia, los tractores Mike 22 y 23 y Mantenimiento piden entrar al área de maniobras mientras llegan y salen aviones. Se les aprueba el ingreso, se marca la pista ocupada, se les saca a tiempo y se les deja reingresar. Lleva una hoja de apuntes con columnas (`hoja_apuntes.dart`). Con personal en la pista, al que llega se le dice que continúe la aproximación con viento y QNH; autorizarlo a aterrizar es falta y se explica por qué. Al que aterrizó se le manda a cualquier gate libre (`MotorTorre.gateLibre`). La velocidad va de x1 a x4 y los nombres del personal se pueden ocultar. Fácil: llama uno; medio: tres; difícil: todos.
- **Frecuencias** (`lib/screens/juego/frecuencias_screen.dart`, datos en `lib/juego/torre/frecuencias.dart`): torre, aproximación, superficie, autorizaciones y ACC del país, solo las principales, según la lista COM n.º 3 de la OACI (febrero de 2025). Se estudia la tabla y se contesta eligiendo entre cuatro o escribiendo la frecuencia. La que se falla vuelve al final; la nota cuenta el primer intento.
- **Fraseología de torre** (`lib/screens/juego/fraseologia_twr_screen.dart`, banco y revisión en `lib/juego/torre/fraseologia_twr.dart`): sale una situación y se dice, se escribe o se elige entre cuatro la frase del Doc 4444 (capítulo 12, enmienda 2 del 19/11/09), siempre con el distintivo. Fases: encendido y rodaje, despegue, circuito y aterrizaje, avisos y colaciones, donde el piloto repite bien o mal y hay que confirmarlo o corregirlo. Decir una orden que no toca (autorizar a aterrizar, cruzar la pista) es falta. Hay ediciones más nuevas del documento.
- **Radiotelefonía** (banco en `lib/juego/torre/radiotelefonia.dart`, misma pantalla que «Fraseología de torre»): cómo se habla por la radio según el RAD 10, Volumen II (enmienda 7, aplicable desde el 10/12/2025), secciones 10.67 a 10.81. Temas: llamadas y distintivos, palabras con significado fijo, números y deletreo, colación y correcciones, prueba y falla de radio, socorro y urgencia. Se contesta eligiendo entre cuatro; hablando o escribiendo salen solo las que tienen una frase que decir.

Las situaciones son ejercicios cortos y prehechos, para entrenar el orden de prioridad. Cada uno arma una escena fija sin tráfico automático, deja un tiempo de análisis con el reloj quieto y compara las órdenes del controlador con las esperadas, en orden. Si se sale del orden, no aprueba. Al final muestra lo esperado y lo que dio, con un puntaje.

- **Retrocesos en P-14 y P-15:** pista 18, primero P-14 retroceso largo y luego P-15 retroceso corto; pista 36, al revés. La pista sale al azar.
- **Retroceso tras el segundo tránsito:** pista 18. UPS 2448 estacionado en C-13 pide retroceso mientras Copa 820 y Avianca 629 ya ruedan hacia alfa por detrás. Hay que aprobarle el retroceso con la condición «después del segundo tránsito» («after the second traffic»), con indicativos o con tipos de avión. Si Copa ya pasó cuando se da la orden, lo correcto es «después del tránsito». Hay tiempo hasta que pase el segundo; sin condición no aprueba.

Los ejercicios están en `lib/juego/torre/situaciones.dart` y sus imágenes en `assets/situaciones/`. Solo se cambian por código.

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
- Puestos: C-1 a C-16 (carga), P-11 a P-18 (terminal norte) y L-1 a L-7 (satélite). La terminal, el satélite hexagonal y sus puestos siguen el croquis de `herramientas/torre_grafo/croquis.py`.
- En la 18 el avión se alinea en el umbral. En la 36 entra, rueda hasta la cabecera y gira 180°.
- Tras el retroceso el avión no gira en U: si quedó con la cara equivocada hay que darle otra ruta (por ejemplo por la pista) o un giro de 180° en rampa.

### Supuestos por confirmar

- Pista 18: las llegadas pasan de D, giran 180° frente a F cuando se les ordena y abandonan por D (o C). Las salidas esperan en A.
- Pista 36: las llegadas libran por C (pueden pedir D o A); las salidas esperan en D y hacen backtrack.
- Todos los puestos salen con retroceso.
- Las aerolíneas y sus posiciones son un supuesto inicial: pasajeros a P y L, carga (UPS, Amerijet, FedEx) a C.
- Frecuencia de salida: 119 decimal 3 (APP de la carta).

## Pendiente

Modo especial con mareos, calle cerrada, aeropuerto lleno, ranking y registro de frases en Supabase, multijugador instructor/instruido (falta `instantanea()`), generador de miles de frases y posiciones fijas por aerolínea.

### Bloqueo con puesto ocupado (por revisar)

Con el aeropuerto lleno, la llegada recibe un puesto que aún ocupa un estacionado (`_puestoPorLiberar`). Si se la manda a ese puesto, se detiene en silencio pegada a la entrada (en `_avanzar`, «Posición ocupada»). Ahí queda detrás del puesto y de los vecinos, y se traban todos:

- El estacionado no puede retroceder porque tiene la llegada detrás (aprobarlo es falta).
- Un vecino con «luego del tránsito retroceso» espera para siempre, porque la llegada nunca termina de pasar.
- En difícil, con 4 salidas activas (`maxSalidas`), el estacionado ni siquiera llama.

Visto en juego: DWI1014 hacia P-16 (ocupado por JBU1423) con AAL2693 en P-15 esperando el tránsito.

Posible arreglo:

- Que la llegada espere antes de la zona de retroceso del puesto ocupado.
- Que el piloto avise: «posición P-16 ocupada, mantenemos».
- Que el ocupante pida salir aunque se haya llegado al límite de salidas.

Falta decidir si la regla es intencional.

## Ventanas de plan de vuelo (FPL)

Como en el sistema de MDPC. En computadora se abren con el botón **FPL** de la barra de arriba; en el teléfono, con la pestaña **FPL** de abajo.

- **Non Active FPL**: una tarjeta por cada salida que aún no tiene hora (indicativo, EET, TAS, FR, ADEP, ADES, tipo, WTC, ETD y ETA).
- **Planning Window**: doble clic en una tarjeta. Muestra el plan del vuelo. Un toque en **ETD** pone la hora actual del simulador + 30 minutos; el vuelo pasa a Departure FPL y su tira queda impresa.
- **Departure FPL**: las salidas con ETD, por hora. Un toque en **GND-DEP** deja escoger PENDING, RQ-ATC, PUSH-BACK, TAXYING, RELEASED o TAKE OFF.

TAS, EET y RFL son aproximados por tipo y destino (`lib/juego/torre/plan_vuelo.dart`). El simulador no tiene ruta, SID ni equipos, así que esos campos salen vacíos.

## Reconocimiento de voz: navegador o Whisper

En la página web, la tarjeta «Turno libre» deja elegir el reconocedor antes de empezar (se guarda para la próxima vez):

- **Navegador** (por defecto): la Web Speech API del navegador, con el paquete `speech_to_text`. Arranca al instante; funciona mejor en Chrome o Edge de computadora.
- **Whisper**: el modelo `onnx-community/whisper-base` corriendo en el propio navegador con Transformers.js (`web/whisper.js`, puente en `lib/services/whisper/`). Es gratis; se descarga la primera vez (unos 80 MB) y queda guardado. Usa la tarjeta gráfica (WebGPU) si el navegador la ofrece. Solo funciona con la barra espaciadora o el botón del radio: graba mientras se mantiene y, al soltar, escribe lo que se dijo. Con la barra sola detecta el idioma; con Shift + barra (o EN), inglés; con Ctrl + barra (o ES), español.

En los dos casos Haiku corrige después lo que no se entiende.

## Tránsitos VFR que cruzan el aeropuerto

Helicópteros y aeronaves ligeras que cruzan de oeste a este o de este a oeste (`lib/juego/torre/vfr.dart`). Solo con el tráfico automático.

- **Antes del turno** (tarjeta «Turno libre»): se activan o desactivan, se elige cuánto tardan de 10 NM de un lado a 10 NM del otro (10 min real o 7 min rápido) y el descanso antes del siguiente (2, 5 o 10 min).
- Al empezar aparecen a unas 12-13 NM: uno por el oeste, uno por el este o dos a la vez (uno por cada lado). Cuando uno completa su ciclo, tras el descanso sale otro (mismo indicativo u otro) por el lado al que llegó. Llaman a 10 NM: «Torre Américas, November 130 Charlie Romeo, Robinson 44, en transición desde El Higüero hacia La Romana, 1000 pies». Desde el este, al revés (desde La Romana hacia El Higüero).
- Cada uno habla al azar en inglés o en español (o el idioma del ejercicio). Hablarle en el otro es falta.
- Indicativos: N130CR, N512VB, HI1099, HI565, HI303 y N407PV. Tipos: C172, PA32, C182 (Charlie 182 Tango), C208 Caravan, R66, R44 y Bell 407. Altitud entre 800 y 1500 pies.
- Torre: «recibido, QNH 29.92, prevea cruzar vertical cabecera 18 (o vertical torre de control), notifique 3 millas al oeste de la estación». A 3 millas notifican y esperan en el sitio. Luego: «cruce vertical cabecera 18 y notifique 10 millas al este de la estación». A 10 millas notifican y se van.
- Con un avión a 6 NM o menos en final hay que darle el tránsito: «tránsito Boeing 738, 5 millas final, notifique tránsito a la vista, prevea cruzar detrás». Notifica a la vista, espera circulando (el helicóptero más lento) y cruza cuando el avión pasa la cabecera. Autorizar el cruce sin darle el tránsito es falta. A más de 7 NM se autoriza sin problema.
- «Ascienda a 1500 pies» / «descienda a 1000 pies» (de 800 a 1500). «Mantenga espera visual» y «continúe».
- Al avión que aterriza: «Copa 242, como información, tránsito 3 millas al oeste de la estación…»: acusa recibo.
- Sin respuesta, repiten la llamada y a 4 NM quedan en espera visual.
- **Tira rosa**: botón «Tira rosa» en el panel de tiras. Sale vacía; se llenan a mano indicativo, tipo (abajo a la derecha), altitud, procedencia, destino, hora de contacto y hora de transferencia (el reloj al lado de cada hora pone la hora actual).
- La torre de control (TWR) se marca en el mapa en una posición aproximada.

## Medidor de distancias

Con el **clic central** (la rueda) del ratón se arrastra desde un avión hasta otro punto del mapa: la línea dice en tiempo real la distancia en millas náuticas y en cuánto tiempo llega, al ritmo de ahora (`lib/juego/torre/medidor.dart`). Se pega a aviones, VFR, el aeródromo (MDSD), las cabeceras 18 y 36 y la torre; si no, mide a ese punto del mapa. Hasta 4 medidas a la vez; un clic central sin arrastrar las borra.
