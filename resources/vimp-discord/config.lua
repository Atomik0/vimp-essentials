Config = {}

-- Your bot (discord.com/developers > your application > Bot): its token, and the bot invited to your Discord.
-- It needs no permission and no privileged intent: it only reads one member at a time. This file stays on the
-- server (server_scripts), but do not commit it anywhere with the token in it.
Config.BotToken = ''

-- Your Discord's id (Discord settings > Advanced > Developer mode; then right-click the server > Copy Server ID).
Config.GuildId = ''

-- Discord roles -> ACE groups. A player who has the role is in the group while on this server.
-- Right-click a role (Server settings > Roles) > Copy Role ID.
Config.Roles = {
	-- ['123456789012345678'] = 'group.admin',
	-- ['234567890123456789'] = { 'group.mod', 'group.vip' },
}

-- Who may join:
--   'anyone'  everybody; Discord only gives roles
--   'linked'  only players who linked their Discord in the VI:MP launcher (Settings > Discord account)
--   'member'  only members of your Discord
--   'role'    only members with one of Config.JoinRoles
Config.Join = 'anyone'
Config.JoinRoles = {
	-- '345678901234567890',
}

-- What a turned-away player reads.
Config.Messages = {
	notLinked = 'Link your Discord account first: VI:MP launcher > Settings > Discord account > Link Discord.',
	notMember = 'Join our Discord first, then connect again.',
	noRole = 'You need a role in our Discord to play here.',
	unavailable = 'Discord could not be reached. Try again in a minute.',
}

-- A player already on the server who no longer may join (left your Discord, or lost every role of
-- Config.JoinRoles) is put out at the next check (Config.CacheSeconds, or /discord refresh), with the same message
-- as at the door. Only on Discord's answer: never because Discord could not be reached.
Config.KickWhenAccessLost = true

-- Players with this ACE always get in, whatever Config.Join says: give it to your staff, so a Discord outage or an
-- unlinked account never locks them out (e.g. `add_ace group.admin vimp.discord.bypass allow`). Empty: nobody.
Config.BypassAce = 'vimp.discord.bypass'

-- Also let in the players on vimp-whitelist's list (/wl add), when vimp-whitelist runs: for those who cannot link
-- Discord, or whose connection to this server cannot be checked (docs/DISCORD.md in VI:MP). The rest still need
-- Config.Join. To use the list only this way, turn vimp-whitelist's own check off (/wl off).
Config.WhitelistLetsIn = false

-- When Discord cannot be reached while a player joins: true lets them in (with no roles), false turns them away
-- when Config.Join needs Discord ('member' or 'role').
Config.LetInWhenDiscordDown = false

-- A log in a Discord channel (channel settings > Integrations > Webhooks > New Webhook > Copy Webhook URL).
-- Empty: no log.
Config.Webhook = ''
Config.Log = { join = true, leave = true, refused = true }

-- How long a player's roles are kept before Discord is asked again, in seconds. /discord refresh asks at once.
Config.CacheSeconds = 300
