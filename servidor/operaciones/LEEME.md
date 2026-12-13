# Servidor de la radio de Operaciones

Un Cloudflare Worker que recibe lo que dijo el controlador y la lista de vuelos del turno, y le pide a Claude Haiku (`claude-haiku-5-5`) la respuesta de Operaciones. Existe para que la clave de Anthropic no esté nunca en la página pública.

- `src/worker.ts`: el código (usa el SDK oficial `@anthropic-ai/sdk`).
- `dist/worker.js`: el mismo código ya empaquetado en un solo archivo, listo para pegar en el editor de Cloudflare. Se regenera con `npm install && npm run build`.

## Rutas

- `POST /`: radio de Operaciones (contesta por voz la posición de un vuelo).
- `POST /interpretar`: intérprete de voz. Recibe lo que el reconocedor oyó mal, con los aviones activos, calles y posiciones, y devuelve la instrucción corregida (o vacío si no está seguro).

Si el Worker se desplegó antes de que existiera `/interpretar`, hay que volver a pegar `dist/worker.js` y desplegar.

## Ponerlo a andar

1. **Clave de Anthropic.** En https://platform.claude.com cree una cuenta, cargue saldo, póngale un límite de gasto mensual y cree una clave en «API keys». Cópiela; solo se muestra una vez. No la pegue en el chat ni en el repositorio.
2. **Worker.** En https://dash.cloudflare.com (cuenta gratis) entre a «Workers & Pages», cree un Worker nuevo (plantilla «Hello World») con el nombre `operaciones-mdsd` y despliéguelo. Luego «Edit code», borre todo, pegue el contenido de `dist/worker.js` y despliegue.
3. **Secreto.** En el Worker, «Settings» → «Variables and Secrets» → agregar una de tipo **Secret** con el nombre `ANTHROPIC_API_KEY` y la clave como valor. Despliegue.
4. **Probar.** Abra la dirección del Worker (`https://operaciones-mdsd.<su-cuenta>.workers.dev`). Debe decir `"clave": true`.
5. **Conectar.** Pegue esa dirección en el menú del simulador, en «Radio de Operaciones». Para que le sirva a todo el que abra la página, se pone en `servidorOperacionesPorDefecto` (`lib/juego/torre/operaciones.dart`).

## Protecciones

- Solo acepta llamadas desde `https://invenciible.github.io` (variable opcional `ORIGENES`, separadas por coma) y desde `localhost`.
- 40 mensajes por minuto por dirección; mensajes de hasta 300 caracteres; respuestas de hasta 200 tokens.
- Sin clave contesta `sin_clave` y el simulador usa el modo de respaldo.

## Costo

Cada consulta usa unos cientos de tokens de Claude Haiku: fracciones de centavo. El límite de gasto mensual de la consola de Anthropic es el tope real.

## Despliegue automático

Cada push a la rama publicada que cambie `servidor/operaciones/` despliega el Worker solo (`.github/workflows/worker.yml`, con `wrangler.toml`). Ya no hace falta pegar `dist/worker.js` a mano. Necesita el secreto del repo `CLOUDFLARE_API_TOKEN`: un token de Cloudflare creado en el Worker, en Settings > Builds > «API token for external CI/CD». La clave `ANTHROPIC_API_KEY` sigue guardada en Cloudflare y el despliegue no la borra.
