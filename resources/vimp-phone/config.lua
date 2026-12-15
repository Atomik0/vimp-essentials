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
-- tecla para hablar mientras el teléfono está abierto (sobreescribible con `setr vimp_phone_ptt_key N`;
-- usa la misma que `voice_key` de vimp.ini)
Config.PushToTalkKey = 'N'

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
