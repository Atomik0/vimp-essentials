Config = {}

-- Tecla por defecto para abrir/cerrar el iPhone (se puede sobreescribir con `setr vimp_phone_key M` en server.cfg)
Config.DefaultKey = 'M'

-- Comando de chat/consola para abrir el teléfono
Config.Command = 'phone'

-- Prefijo de 3 dígitos para generar números de teléfono (formato: 555-XXXX)
Config.PhonePrefix = '555'

-- Segundos que suena una llamada entrante antes de cancelarse automáticamente
Config.RingTimeoutSeconds = 30

-- Canal base de voz Mumble para llamadas telefónicas (cuando no se usa pma-voice)
Config.VoiceChannelBase = 10000

-- Máximo de registros cargados por sección
Config.MaxContacts = 200
Config.MaxCallHistory = 60
Config.MaxMessages = 200
Config.MaxNotes = 50
