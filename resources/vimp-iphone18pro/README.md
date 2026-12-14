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
  3. **Mensajes (iMessage)**: chats SMS persistentes (funcionan aunque el destinatario esté desconectado) y envío de **ubicación GPS** con marcado directo de ruta (`SetNewWaypoint`).
  4. **Notas**: bloc de notas persistente en base de datos.
  5. **Calculadora**: calculadora estilo iOS totalmente funcional.
  6. **Mundo y Reloj**: hora del juego, coordenadas GPS, rumbo, velocidad, salud y cronómetro sincronizado con la Isla Dinámica.
  7. **YouTube**: reproductor de videos integrado pegando cualquier URL o ID de YouTube, videos destacados, biblioteca de guardados persistente en base de datos, integración con la Isla Dinámica y reproducción directa de enlaces compartidos por Mensajes.
  8. **Ajustes**: 4 acabados de Titanio (Desierto, Natural, Negro, Azul), 6 fondos de pantalla, 4 tonos de llamada sintetizados, modo silencio (también desde el botón físico de Acción) y modo oscuro/claro.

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
setr vimp_phone_key M            # Tecla para abrir/cerrar el teléfono (por defecto: M)
set vimp_phone_prefix 555        # Prefijo numérico (por defecto: 555)
set vimp_phone_ring_timeout 30   # Segundos antes de marcar una llamada como perdida
```

## Exports de servidor

Otros recursos del servidor pueden consultar los números:

```lua
local number = exports['vimp-iphone18pro']:GetPlayerPhoneNumber(source)
local targetSrc = exports['vimp-iphone18pro']:GetSourceByPhoneNumber('555-1234')
```

## Licencia

MIT
