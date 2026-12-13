Config = {}

-- Players with this ACE are never checked, refused or punished (e.g. `add_ace group.admin vimp.guard.bypass allow`).
Config.BypassAce = 'vimp.guard.bypass'
-- Players with this ACE get the alerts on screen (vimp-notify, else the chat). The console always gets them.
Config.AlertAce = 'vimp.guard.alerts'

-- ---- connections (playerConnecting) ----------------------------------------------------------------------------
Config.Connections = {
	-- Tries to join from one address in a minute; past it the address waits BlockMinutes.
	PerIpPerMinute = 6,
	BlockMinutes = 5,
	-- Players online from one address (a house shares one): past it the next is refused. 0: no limit.
	MaxPerIp = 4,
	-- Addresses never limited (your own tests, a LAN party), as GetPlayerEndpoint gives them without the port.
	TrustedIps = { },
	-- Refuse a client that sends no license (every VI:MP client since 0.2.x sends one).
	RequireLicense = true,
	Message = {
		flood = 'Too many connection attempts. Wait %d minutes.',
		perIp = 'Too many players from your network are already in.',
		license = 'Your VI:MP sent no license: update VI:MP.',
		lockdown = 'The server only lets in players it knows right now (too many joins at once). Try again in a few minutes.',
	},
}

-- Lockdown: when many try to join at once (a flood of bots), for a while only players seen here before get in
-- (by license; once they played FirstSeenMinutes). Staff: /guard lockdown on|off|auto.
Config.Lockdown = {
	Auto = true,
	Joins = 20,            -- tries to join ... (a restart brings everyone back at once: keep it above your usual crowd)
	Seconds = 10,          -- ... within this many seconds start it
	Minutes = 5,           -- for this long (it starts again while the flood goes on)
	KnownAfterMinutes = 5, -- a player is "known" once they played this long in total
}

-- ---- names -----------------------------------------------------------------------------------------------------
Config.Names = {
	Min = 3,
	Max = 24,
	-- Refused when the name has any of these (any case): impersonation. Staff with the bypass may use them.
	Reserved = { 'admin', 'staff', 'moderator', 'server', 'console', 'owner', 'vimp' },
	-- Refused anywhere in the name (any case). Add your own.
	Blocked = { },
	-- Refuse a name an online player already has (another install, another license).
	NoDuplicates = true,
	Message = 'Your name "%s" is not allowed here (%s). Change it in VI:MP and join again.',
}

-- ---- chat (chatMessage) ----------------------------------------------------------------------------------------
Config.Chat = {
	-- More than Lines lines in Seconds: muted MuteSeconds (doubled each time again in the same session).
	Lines = 5,
	Seconds = 8,
	MuteSeconds = 30,
	-- The same line this many times within 30 s: the copies are not sent.
	Repeats = 3,
	-- Links, invites and addresses (ads for other servers): not sent, 1 strike.
	BlockLinks = true,
	AllowedLinks = { },    -- parts of a link that are fine, e.g. 'yourserver.com', 'discord.gg/yourinvite'
	-- Words that stop a line (any case). Add your own.
	BlockedWords = { },
}

-- ---- movement (server-side positions, once a second) -----------------------------------------------------------
-- The server does not know whether a player drives or flies, so one limit for all: farther than this in one
-- second is a teleport. Admin teleports, the trainer's and respawns are teleports too: they are forgiven when
-- vimp-death or another resource says so (exports Exempt), and staff with the bypass are never checked.
Config.Movement = {
	Enabled = true,
	TeleportMeters = 400,
	-- Outside the map: farther than this from the centre (0, 0) or below MinZ.
	MaxDistance = 12000,
	MinZ = -200,
	Points = 0,            -- strikes per teleport (0: only logged and told to staff)
}

-- ---- hits (weaponDamageEvent) ----------------------------------------------------------------------------------
-- VI:MP already caps a hit at 250 damage, 20 hits a second and 1000 m.
Config.Combat = {
	Enabled = true,
	MaxDamage = 200,       -- more in one hit is logged (and stopped when Cancel)
	Cancel = false,
	Points = 0,
}

-- ---- strikes ---------------------------------------------------------------------------------------------------
-- Each finding gives strikes (Points above; links in chat 1). One strike goes every DecayMinutes.
Config.Strikes = {
	DecayMinutes = 10,
	KickAt = 6,
	BanAt = 12,            -- 0: never
	BanMinutes = 1440,     -- 0: for good
	-- Bans use VI:MP's own (bans.json): the resource needs `add_ace resource.vimp-guard command.ban allow`.
	-- Without it the player is kicked instead (and the log says so).
}
