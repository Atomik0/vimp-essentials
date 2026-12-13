Config = {}

-- On when the resource first starts; /wl on and /wl off change it after that (and it is kept).
Config.Enabled = true

-- What a turned-away player reads. %s: their license, so they can send it to staff.
Config.Message = 'This server is whitelisted. Ask the staff for access and send them this: %s'

-- Players with this ACE always get in (e.g. `add_ace group.admin vimp.whitelist.bypass allow`).
Config.BypassAce = 'vimp.whitelist.bypass'

-- Also let a player in by their name (vimp:<name>). Off by default: anyone can type any name; the license comes
-- from the player's own install and is what VI:MP's bans use too.
Config.AllowNames = false

-- How many turned-away players /wl last remembers (since the server started).
Config.RememberRefused = 20
