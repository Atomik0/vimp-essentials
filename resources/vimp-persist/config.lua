Config = {}

-- What comes back when a player joins again. Each part can be left out.
Config.Keep = {
	position = true,  -- where they stood, and their heading
	health = true,
	model = true,     -- their body (SetPlayerModel), when it is not the one they join with
	outfit = true,    -- their clothes (SetPlayerOutfit)
}

-- A player's game looks at its state every 5 s and sends it when it changed. The server writes it to disk at most
-- this often (in seconds), and always when the player leaves, so only a server crash loses up to this much.
Config.SaveEverySeconds = 30

-- Seconds after the world is up before the player is put back: VI:MP places freeroam players 3 s after that
-- (vimp_spawn) and basic-gamemode 5 s after, so this comes last.
Config.RestoreAfterSeconds = 6

-- Health never comes back lower than this (a player who left nearly dead is not killed on arrival).
Config.MinHealth = 100

-- A player not seen for this many days is forgotten. 0: never.
Config.ForgetAfterDays = 60

-- The language of the message a player sees when they are put back: 'en', 'es', 'pt-BR', 'fr' or 'de'.
Config.Lang = 'en'
Config.Text = {
	en = { back = 'Welcome back: you are where you left.' },
	es = { back = 'Bienvenido de nuevo: estás donde lo dejaste.' },
	['pt-BR'] = { back = 'Bem-vindo de volta: você está onde parou.' },
	fr = { back = 'Bon retour : vous êtes là où vous étiez.' },
	de = { back = 'Willkommen zurück: Du bist dort, wo du aufgehört hast.' },
}
