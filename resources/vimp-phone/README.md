# VI:MP Phone (`vimp-phone`)

[English](#english) · [Español](#español) · [Português](#português) · [Français](#français) · [Deutsch](#deutsch)

## English

A phone for your VI:MP server. Every player gets a number of their own, kept in the database (`oxmysql`), and a
phone they open and close with **M**. While it is open the character holds the game's phone, and the other players
see it in their hand.

**Apps**

- **Phone**: keypad, call history (in, out, missed), favourites. Calls go over VI:MP's own voice: no extra install.
- **Contacts**: a saved address book with search, favourites and notes.
- **Messages**: texts that arrive even when the other player is offline; share your GPS position.
- **Videos**: paste a video link or id to watch it, and keep a saved list.
- **FM Radio**: online stations or your own stream URL; it keeps playing with the phone closed.
- **Ads**: a public board by category, with a button to call or text whoever posted.
- **Services**: send an alert with your position to police, EMS, mechanic, taxi or staff; a dispatch board to answer them.
- **Maps**: save places and set a route to them.
- **Wallet (VI:MP Pay)**: a balance, transfers by phone number and a history. Off with `Config.EnableWallet = false`.
- **Camera**: the game's phone camera. Enter takes the picture, the arrows change the filter and the lens, Backspace
  goes back to the phone. The pictures are saved on the server and shown in **Gallery** (`Config.PhotoWidth`,
  `Config.PhotoQuality`, `Config.MaxPhotos`). Saving needs a VI:MP that has `TakeVimpScreenshot`; on an older one
  the camera works but does not save.
- **Notes** and **Settings**: finishes, wallpapers, ringtones, silent mode, dark or light.

**Install**

```cfg
ensure oxmysql
ensure vimp-phone
```

**Options** (`server.cfg`)

```cfg
# key that opens and closes the phone
setr vimp_phone_key M
# number prefix (555-XXXX)
set vimp_phone_prefix 555
# seconds before a call counts as missed
set vimp_phone_ring_timeout 30
# wallet balance for new accounts
set vimp_phone_starting_balance 5000
# metres at which players nearby hear you during a call
setr vimp_phone_voice_range 15
# push-to-talk key while the phone is open, until VI:MP's voice says the player's own
setr vimp_phone_ptt_key N
```

**Call voice.** During a call your voice goes to the other player, wherever they are, and to players near you as
usual. Talk with your usual key, also with the phone open. **Mute** cuts your microphone for the call. With
`pma-voice` running, the phone uses its call channel instead.

**Exports** (server)

```lua
local number = exports['vimp-phone']:GetPlayerPhoneNumber(source)
local target = exports['vimp-phone']:GetSourceByPhoneNumber('555-1234')
local balance = exports['vimp-phone']:GetBalance(source)
exports['vimp-phone']:AddMoney(source, 500, 'Job payment')
exports['vimp-phone']:RemoveMoney(source, 100, 'Shop')
```

Formerly `vimp-iphone18pro`: its database tables are the same, so numbers, contacts and balances carry over. Rename
`ensure vimp-iphone18pro` to `ensure vimp-phone`, and `exports['vimp-iphone18pro']` in your other resources.

## Español

Un teléfono para tu servidor de VI:MP. Cada jugador recibe un número propio, guardado en la base de datos
(`oxmysql`), y un teléfono que abre y cierra con **M**. Mientras está abierto el personaje tiene el teléfono del juego en la
mano, y los demás jugadores lo ven.

**Apps**

- **Teléfono**: teclado, historial de llamadas (entrantes, salientes, perdidas), favoritos. Las llamadas usan la voz propia de VI:MP: no hay que instalar nada más.
- **Contactos**: agenda guardada con buscador, favoritos y notas.
- **Mensajes**: llegan aunque el otro jugador esté desconectado; comparte tu posición GPS.
- **Videos**: pega un enlace o id de video para verlo y guarda tu lista.
- **Radio FM**: emisoras online o tu propia URL de stream; sigue sonando con el teléfono cerrado.
- **Anuncios**: tablón público por categorías, con botón para llamar o escribir a quien publicó.
- **Servicios**: envía una alerta con tu posición a policía, EMS, mecánico, taxi o staff; un panel para atenderlas.
- **Mapas**: guarda lugares y marca la ruta.
- **Cartera (VI:MP Pay)**: saldo, transferencias por número e historial. Se apaga con `Config.EnableWallet = false`.
- **Cámara**: la cámara del teléfono del juego. Enter saca la foto, las flechas cambian el filtro y el lente,
  Retroceso vuelve al teléfono. Las fotos se guardan en el servidor y se ven en **Galería** (`Config.PhotoWidth`,
  `Config.PhotoQuality`, `Config.MaxPhotos`). Guardar necesita un VI:MP que tenga `TakeVimpScreenshot`; con uno más
  viejo la cámara funciona pero no guarda.
- **Notas** y **Ajustes**: acabados, fondos, tonos, modo silencio, oscuro o claro.

**Instalación**

```cfg
ensure oxmysql
ensure vimp-phone
```

**Opciones** (`server.cfg`): las de arriba, en la sección en inglés: tecla (`vimp_phone_key`), prefijo, segundos de
timbre, saldo inicial, alcance de la voz (`vimp_phone_voice_range`) y tecla para hablar (`vimp_phone_ptt_key`).

**Voz de las llamadas.** Durante una llamada tu voz llega al otro jugador, esté donde esté, y a los jugadores
cercanos como siempre. Se habla con la tecla de siempre, también con el teléfono abierto. **Silenciar** corta tu
micrófono en la llamada. Con `pma-voice` en marcha, el teléfono usa su canal de llamadas.

Antes se llamaba `vimp-iphone18pro`: las tablas de la base de datos son las mismas, así que números, contactos y
saldos se conservan. Cambia `ensure vimp-iphone18pro` por `ensure vimp-phone`, y `exports['vimp-iphone18pro']` en tus
otros resources.

## Português

Um telefone para o seu servidor VI:MP. Cada jogador recebe um número próprio, salvo no banco de dados (`oxmysql`), e
um telefone que abre com **M**.

**Apps**: Telefone (teclado, histórico, favoritos; chamadas com a voz do próprio VI:MP, sem instalar mais nada),
Contatos, Mensagens (chegam mesmo com o outro jogador offline; envie sua posição GPS), Vídeos, Rádio FM (continua
tocando com o telefone fechado), Anúncios, Serviços (alertas com sua posição para polícia, EMS, mecânico, táxi ou
staff), Mapas, Carteira (VI:MP Pay: saldo, transferências por número, histórico), Notas e Ajustes.

**Instalação**: `ensure oxmysql` e depois `ensure vimp-phone` no `server.cfg`. As opções estão na seção em inglês.

**Voz nas chamadas.** Sua voz vai para o outro jogador, onde ele estiver, e para os jogadores perto de você, como
sempre. Fale com a tecla de sempre, também com o telefone aberto. **Silenciar** corta o microfone na chamada.

Antes se chamava `vimp-iphone18pro`: as tabelas são as mesmas, então números, contatos e saldos continuam.

## Français

Un téléphone pour votre serveur VI:MP. Chaque joueur reçoit son propre numéro, enregistré dans la base de données
(`oxmysql`), et un téléphone qu'il ouvre avec **M**.

**Applis** : Téléphone (clavier, historique, favoris ; appels par la voix de VI:MP, rien d'autre à installer),
Contacts, Messages (reçus même si l'autre joueur est hors ligne ; partagez votre position GPS), Vidéos, Radio FM
(continue avec le téléphone fermé), Annonces, Services (alertes avec votre position à la police, EMS, mécanicien,
taxi ou staff), Cartes, Portefeuille (VI:MP Pay : solde, virements par numéro, historique), Notes et Réglages.

**Installation** : `ensure oxmysql` puis `ensure vimp-phone` dans `server.cfg`. Les options sont dans la section
en anglais.

**Voix des appels.** Votre voix va à l'autre joueur, où qu'il soit, et aux joueurs proches, comme d'habitude. Parlez
avec votre touche habituelle, même téléphone ouvert. **Muet** coupe votre micro pendant l'appel.

Anciennement `vimp-iphone18pro` : les tables sont les mêmes, numéros, contacts et soldes sont conservés.

## Deutsch

Ein Telefon für deinen VI:MP-Server. Jeder Spieler bekommt eine eigene Nummer, gespeichert in der Datenbank
(`oxmysql`), und ein Telefon, das er mit **M** öffnet.

**Apps**: Telefon (Tastatur, Verlauf, Favoriten; Anrufe über VI:MPs eigene Sprache, nichts weiter zu installieren),
Kontakte, Nachrichten (kommen auch an, wenn der andere offline ist; GPS-Position teilen), Videos, FM-Radio (spielt
bei geschlossenem Telefon weiter), Anzeigen, Dienste (Alarm mit deiner Position an Polizei, EMS, Mechaniker, Taxi
oder Staff), Karten, Geldbörse (VI:MP Pay: Guthaben, Überweisungen per Nummer, Verlauf), Notizen und Einstellungen.

**Installation**: `ensure oxmysql`, dann `ensure vimp-phone` in der `server.cfg`. Die Optionen stehen im englischen
Abschnitt.

**Sprache bei Anrufen.** Deine Stimme geht an den anderen Spieler, wo immer er ist, und wie gewohnt an Spieler in
deiner Nähe. Sprich mit deiner üblichen Taste, auch bei offenem Telefon. **Stumm** schaltet dein Mikrofon im Anruf ab.

Früher `vimp-iphone18pro`: die Tabellen sind dieselben, Nummern, Kontakte und Guthaben bleiben erhalten.

## License

MIT
