# iPhone 18 Pro (`vimp-iphone18pro`)

Recurso de servidor para **VI:MP** que añade un **iPhone 18 Pro** interactivo con **Isla Dinámica**, números de teléfono persistentes en base de datos (`oxmysql` / SQLite) y llamadas telefónicas con audio de voz integrado.

## Características

- **Números persistentes**: cada jugador recibe automáticamente un número único (`555-XXXX`) guardado en `vimp.db` mediante `oxmysql`.
- **Isla Dinámica interactiva**:
  - Se expande al recibir llamadas (con botones de contestar/rechazar), llamadas activas (con temporizador en vivo), notificaciones SMS y cronómetro.
  - Cuando el teléfono está cerrado, muestra una mini Isla Dinámica flotante en la parte superior para no perder llamadas ni mensajes.
- **Aplicaciones incluidas**:
  1. **Teléfono**: teclado numérico con tonos DTMF, historial de llamadas (entrantes, salientes, perdidas y duración), favoritos y pantalla de llamada con **Silenciar**, **Altavoz** y conexión de voz nativa de VI:MP (compatible también con `pma-voice`).
  2. **Contactos**: agenda persistente con buscador, tarjeta propia con copia rápida de número, favoritos, notas y accesos directos para llamar o enviar mensaje.
  3. **Mensajes (iMessage)**: chats SMS persistentes (funcionan aunque el destinatario esté desconectado), envío de **ubicación GPS** con marcado directo de ruta (`SetNewWaypoint`) y reproducción directa de enlaces de YouTube compartidos.
  4. **YouTube**: reproductor de videos integrado pegando cualquier URL o ID de YouTube, videos destacados, biblioteca de guardados persistente en base de datos e integración con la Isla Dinámica.
  5. **Radio FM**: emisoras online en vivo + soporte para URLs de stream personalizadas, control de volumen e integración con la Isla Dinámica (sigue sonando con el teléfono cerrado).
  6. **Anuncios / Mercado**: tablón público persistente por categorías (Vehículos, Servicios, Trabajo, Eventos, Otros) con acceso directo para llamar o enviar SMS al anunciante.
  7. **Servicios / Emergencias**: envía alertas con tu GPS actual a Policía 911, EMS, Mecánico, Taxi o Staff; panel de alertas con marcado de ruta GPS, llamada y resolución.
  8. **Mapas GPS**: guarda ubicaciones favoritas con tus coordenadas actuales, consulta la distancia en metros y marca la ruta al instante (`SetNewWaypoint`).
  9. **Cartera (VI:MP Pay)**: tarjeta Titanium con saldo persistente, transferencias instantáneas por número de teléfono e historial de movimientos (desactivable con `Config.EnableWallet = false`).
  10. **Notas**: bloc de notas persistente en base de datos.
  11. **Ajustes**: 4 acabados de Titanio (Desierto, Natural, Negro, Azul), 6 fondos de pantalla, 4 tonos de llamada sintetizados, modo silencio (también desde el botón físico de Acción) y modo oscuro/claro.

## Instalación

1. Asegúrate de tener instalado y activo `oxmysql` antes que este recurso.
2. Copia la carpeta `vimp-iphone18pro` en la carpeta `resources/` de tu servidor (o instala el `.zip` desde el launcher de VI:MP).
3. Añade a tu `server.cfg`:
   ```cfg
   ensure oxmysql
   ensure vimp-iphone18pro
   ```

## Convars opcionales (`server.cfg`)

```cfg
setr vimp_phone_key M                # Tecla para abrir/cerrar el teléfono (por defecto: M)
set vimp_phone_prefix 555            # Prefijo numérico (por defecto: 555)
set vimp_phone_ring_timeout 30       # Segundos antes de marcar una llamada como perdida
set vimp_phone_starting_balance 5000 # Saldo inicial en Cartera para cuentas nuevas
setr vimp_phone_voice_range 15       # Metros a los que te oyen los cercanos durante una llamada (por defecto: 15)
setr vimp_phone_ptt_key N            # Tecla para hablar con el teléfono abierto (por defecto: N)
```

## Voz de las llamadas

Las llamadas usan la voz propia de VI:MP: el mismo micrófono y la misma conexión que el chat de proximidad, sin
instalar nada más. Mientras dura una llamada, tu voz va a dos lugares a la vez:

- al otro jugador de la llamada, esté donde esté, que te oye plano, como por teléfono (más fuerte con **Altavoz**);
- a los jugadores que tienes cerca, igual que sin llamada.

Se habla con la tecla de siempre (`voice_key` de `vimp.ini`, N por defecto), también con el teléfono abierto. Si un
jugador cambió esa tecla o `voice_range`, el servidor puede igualarlas con `vimp_phone_ptt_key` y
`vimp_phone_voice_range`. **Silenciar** corta el micrófono durante la llamada. Con `pma-voice` en marcha, el teléfono
usa su canal de llamadas en su lugar.

## Exports de servidor

Otros recursos del servidor pueden consultar números o integrar la cartera:

```lua
local number = exports['vimp-iphone18pro']:GetPlayerPhoneNumber(source)
local targetSrc = exports['vimp-iphone18pro']:GetSourceByPhoneNumber('555-1234')
local balance = exports['vimp-iphone18pro']:GetBalance(source)
exports['vimp-iphone18pro']:AddMoney(source, 500, 'Pago de trabajo')
exports['vimp-iphone18pro']:RemoveMoney(source, 100, 'Compra en tienda')
```

## Licencia

MIT
