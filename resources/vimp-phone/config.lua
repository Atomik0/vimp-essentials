Config = {}

-- Tecla por defecto para abrir/cerrar el teléfono (se puede sobreescribir con `setr vimp_phone_key M` en server.cfg)
Config.DefaultKey = 'M'

-- Comando de chat/consola para abrir el teléfono
Config.Command = 'phone'

-- Prefijo de 3 dígitos para generar números de teléfono (formato: 555-XXXX)
Config.PhonePrefix = '555'

-- Segundos que suena una llamada entrante antes de cancelarse automáticamente
Config.RingTimeoutSeconds = 30

-- Canal base de voz Mumble para llamadas telefónicas (cuando no se usa pma-voice)
Config.VoiceChannelBase = 10000

-- Voz de las llamadas (voz propia de VI:MP, sin instalar nada más):
-- metros a los que te oyen los jugadores cercanos durante una llamada, como en el chat de proximidad
-- (sobreescribible con `setr vimp_phone_voice_range 15`; usa el mismo valor que `voice_range` de vimp.ini)
Config.VoiceRange = 15
-- tecla para hablar mientras el teléfono está abierto cuando la voz de VI:MP aún no dice la suya (sobreescribible
-- con `setr vimp_phone_ptt_key N`); en cuanto la voz funciona se usa la tecla de hablar del launcher
Config.PushToTalkKey = 'N'

-- El teléfono del juego en la mano mientras el teléfono está abierto (y en la copia que ven los demás).
-- Estado del teléfono del juego (_CREATE_MOBILE_PHONE_FOR_PED). Solo se usa hasta que el jugador saca el teléfono del
-- juego con la flecha arriba: desde ahí se usa el estado que puso el juego (se guarda en su PC). `/phonestate <n>`
-- prueba otro en el juego y el log del cliente dice qué hizo el juego con él.
Config.PhoneHoldState = 5
-- Estado con la cámara del juego abierta (la app Cámara)
Config.CameraState = 10

-- Fotos de la app Cámara (necesitan un VI:MP con TakeVimpScreenshot): ancho en píxeles, calidad JPEG (0..1) y
-- cuántas guarda cada teléfono (al pasar de ese número se borra la más vieja).
Config.PhotoWidth = 1280
Config.PhotoQuality = 0.85
Config.MaxPhotos = 30

-- Máximo de registros cargados por sección
Config.MaxContacts = 200
Config.MaxCallHistory = 60
Config.MaxMessages = 200
Config.MaxNotes = 50
Config.MaxAds = 60
Config.MaxPlaces = 80
Config.MaxTransactions = 60

-- Cartera (VI:MP Pay): activa o desactiva la app de Cartera (por si el servidor usa otro sistema de economía)
Config.EnableWallet = true
-- Saldo inicial para cuentas nuevas (sobreescribible con `set vimp_phone_starting_balance 5000`)
Config.StartingBalance = 5000

-- Servicios / Emergencias: si es true, todos pueden ver el tablón de alertas (útil sin roles configurados);
-- si es false, solo quienes tengan ACE `vimp.phone.dispatch` o `group.admin`.
Config.ServicesOpenDispatch = true
