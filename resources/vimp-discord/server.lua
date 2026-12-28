-- vimp-discord: a player's Discord, checked by VI:MP, put to use on this server.
--
-- VI:MP (0.3.5-beta.5 and later) gives a player who linked their Discord in the launcher the identifier
-- discord:<id>, proven by resources.vimp.app before playerConnecting. This resource:
--   * gives Discord roles as ACE groups (Config.Roles), while the player is on the server;
--   * decides who may join by their Discord (Config.Join);
--   * logs joins, leaves and refusals in a Discord channel (Config.Webhook).
--
-- Roles need the bot (Config.BotToken, Config.GuildId) and two ACEs, so this resource may give groups:
--   add_ace resource.vimp-discord command.add_principal allow
--   add_ace resource.vimp-discord command.remove_principal allow
--
-- Commands (restricted: ACE command.discord; the console always may):
--   /discord status            what is set up, and who is linked
--   /discord who <id>          a player's Discord, membership, roles and groups
--   /discord refresh [id]      asks Discord again, for one player or everyone
-- Exports: GetDiscordId(src), IsDiscordMember(src), GetDiscordRoles(src), HasDiscordRole(src, roleId),
--          RefreshDiscord(src)

local RES = GetCurrentResourceName()
local API = 'https://discord.com/api/v10'
local AGENT = 'DiscordBot (https://github.com/Atomik0/vimp-essentials, 1.1.0)'

local function trim(s) return (tostring(s or ''):gsub('^%s+', ''):gsub('%s+$', '')) end

local token = trim(Config.BotToken)
local guild = trim(Config.GuildId)
local botReady = token ~= '' and guild:match('^%d+$') ~= nil
local join = ({ anyone = true, linked = true, member = true, role = true })[Config.Join] and Config.Join or 'anyone'
local needsDiscord = join == 'member' or join == 'role'
local cacheFor = math.max(30, tonumber(Config.CacheSeconds) or 300)

local cache = {}    -- discord id -> { member = bool, roles = { [roleId] = true }, at = os.time() }
local granted = {}  -- discord id -> { groups = { [group] = true }, at = os.time() }
local warned = {}

local function warn(text)
	if warned[text] then return end
	warned[text] = true
	print(('^3discord: %s^7'):format(text))
end

-- Only digits: a Discord id goes into a command line (add_principal).
local function discordOf(src)
	local ident = GetPlayerIdentifierByType(src, 'discord')
	local id = ident and ident:match('^discord:(%d+)$')
	return id
end

local function canGrant()
	return IsPrincipalAceAllowed('resource.' .. RES, 'command.add_principal')
		and IsPrincipalAceAllowed('resource.' .. RES, 'command.remove_principal')
end

-- Config.Roles values: a group or a list of groups. Only names a command line cannot be bent by.
local function groupsFor(roles)
	local out = {}
	for role, groups in pairs(Config.Roles or {}) do
		if roles[tostring(role)] then
			for _, g in ipairs(type(groups) == 'table' and groups or { groups }) do
				g = tostring(g)
				if g:match('^[%w%._%-]+$') then out[g] = true else warn(('Config.Roles: "%s" is not a group name'):format(g)) end
			end
		end
	end
	return out
end

local function hasAny(roles, list)
	for _, r in ipairs(list or {}) do
		if roles[tostring(r)] then return true end
	end
	return false
end

-- Discord's rate limits. After a restart everyone joins at once: rather than turn players away when Discord says
-- "slow down" (429), wait as long as it asks, and hold every other request until then too. Few go out at a time:
-- when the wait ends, everyone asking at once would only be told to slow down again.
local AT_ONCE = 4
local MOST_WAIT_MS = 20000
local limitedUntil = 0   -- GetGameTimer() before which no request is sent
local asking = 0         -- requests sent and not answered yet

local function header(headers, name)
	for k, v in pairs(headers or {}) do
		if tostring(k):lower() == name then return v end
	end
end

-- How long Discord asks to wait, in ms: retry_after in the body (seconds), else the Retry-After header.
local function retryAfter(answer, headers)
	local s = tonumber(answer.retry_after) or tonumber(header(headers, 'retry-after')) or 1
	return math.floor(math.max(0.05, s) * 1000) + 50
end

-- One request to Discord, waiting for its turn and out of its rate limits. Returns status, decoded answer.
local function askDiscord(url)
	local giveUp = GetGameTimer() + MOST_WAIT_MS
	while true do
		local now = GetGameTimer()
		while limitedUntil > now or asking >= AT_ONCE do
			if math.max(now, limitedUntil) >= giveUp then return 429, {} end
			Wait(math.max(50, math.min(limitedUntil - now, giveUp - now)))
			now = GetGameTimer()
		end
		asking = asking + 1
		-- As on FiveM, an error status brings its body as the fourth value.
		local status, body, headers, errorBody = PerformHttpRequestAwait(url, 'GET', '',
			{ ['Authorization'] = 'Bot ' .. token, ['User-Agent'] = AGENT })
		asking = asking - 1
		local ok, answer = pcall(json.decode, body or errorBody or '')
		if not ok or type(answer) ~= 'table' then answer = {} end
		if status ~= 429 then
			-- The last request of this window: the next ones wait for it to reset, instead of being refused.
			if header(headers, 'x-ratelimit-remaining') == '0' then
				local reset = tonumber(header(headers, 'x-ratelimit-reset-after'))
				if reset then limitedUntil = math.max(limitedUntil, GetGameTimer() + math.floor(reset * 1000)) end
			end
			return status, answer
		end
		limitedUntil = math.max(limitedUntil, GetGameTimer() + retryAfter(answer, headers))
	end
end

-- Asks Discord for one member of Config.GuildId. Returns the info, or nil and why.
local function fetchMember(id)
	local status, answer = askDiscord(('%s/guilds/%s/members/%s'):format(API, guild, id))
	if status == 200 then
		local roles = {}
		for _, r in ipairs(answer.roles or {}) do roles[tostring(r)] = true end
		return { member = true, roles = roles }
	-- 10007 Unknown Member; 10013 Unknown User (an account that no longer exists): either way, not in the server.
	elseif status == 404 and (tonumber(answer.code) == 10007 or tonumber(answer.code) == 10013) then
		return { member = false, roles = {} }
	elseif status == 401 then
		warn('Discord refused the bot token (Config.BotToken)')
		return nil, 'bad bot token'
	elseif status == 403 or status == 404 then
		warn(('the bot cannot read members of Discord server %s: invite it there, and check Config.GuildId'):format(guild))
		return nil, 'bot not in the server'
	elseif status == 429 then
		return nil, 'Discord rate limit'
	end
	return nil, 'Discord answered ' .. tostring(status)
end

local function lookup(id, fresh)
	local c = cache[id]
	if c and not fresh and os.time() - c.at < cacheFor then return c end
	local info, err = fetchMember(id)
	if not info then return nil, err end
	info.at = os.time()
	cache[id] = info
	return info
end

-- Gives exactly `groups` to identifier.discord:<id>, taking away what it no longer has.
local function apply(id, groups)
	local old = granted[id] and granted[id].groups or {}
	if next(groups) or next(old) then
		if not canGrant() then
			warn(('cannot give Discord roles: add to server.cfg\n  add_ace resource.%s command.add_principal allow\n  add_ace resource.%s command.remove_principal allow'):format(RES, RES))
			return
		end
	end
	for g in pairs(old) do
		if not groups[g] then ExecuteCommand(('remove_principal identifier.discord:%s %s'):format(id, g)) end
	end
	for g in pairs(groups) do
		if not old[g] then ExecuteCommand(('add_principal identifier.discord:%s %s'):format(id, g)) end
	end
	granted[id] = next(groups) and { groups = groups, at = os.time() } or nil
end

local function online(id)
	for _, p in ipairs(GetPlayers()) do
		if discordOf(tonumber(p)) == id then return true end
	end
	return false
end

-- The log ---------------------------------------------------------------------------------------------------------

local webhook = trim(Config.Webhook)
if webhook ~= '' and not webhook:match('^https://[%w%.]*discord%.com/api/webhooks/%d+/[%w_%-]+$')
	and not webhook:match('^https://[%w%.]*discordapp%.com/api/webhooks/%d+/[%w_%-]+$') then
	warn('Config.Webhook is not a Discord webhook URL: no log')
	webhook = ''
end
local queue = {}

local function md(s)
	return (tostring(s or ''):sub(1, 64):gsub('[%c]', ' '):gsub('([\\%*_~`|>#%[%]%(%)])', '\\%1'))
end

local function logEvent(kind, color, text, fields)
	if webhook == '' or not (Config.Log or {})[kind] then return end
	queue[#queue + 1] = {
		username = 'VI:MP',
		embeds = { { description = text, color = color, fields = fields, timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ') } },
	}
end

CreateThread(function()
	while true do
		local item = table.remove(queue, 1)
		if item then
			local status, body, _, errorBody = PerformHttpRequestAwait(webhook, 'POST', json.encode(item), { ['Content-Type'] = 'application/json' })
			if status == 429 then
				local ok, a = pcall(json.decode, body or errorBody or '')
				table.insert(queue, 1, item)
				Wait(math.floor(((ok and type(a) == 'table' and tonumber(a.retry_after)) or 2) * 1000) + 250)
			elseif status ~= 200 and status ~= 204 then
				warn(('the log webhook answered %s'):format(tostring(status)))
			end
			Wait(1100)
		else
			Wait(500)
		end
	end
end)

local function fieldsFor(src, id)
	local f = { { name = 'Server id', value = tostring(src), inline = true } }
	if id then f[#f + 1] = { name = 'Discord', value = ('<@%s>'):format(id), inline = true } end
	local license = GetPlayerIdentifierByType(src, 'license')
	if license then f[#f + 1] = { name = 'License', value = '`' .. license .. '`', inline = false } end
	return f
end

-- Joining ---------------------------------------------------------------------------------------------------------

-- Who gets in even when their Discord would not let them: Config.BypassAce (the staff, say), and with
-- Config.WhitelistLetsIn the players on vimp-whitelist's list (those who cannot link Discord, or whose server
-- cannot check it). Returns true and how, or false.
local function letIn(src)
	local ace = trim(Config.BypassAce)
	if ace ~= '' and IsPlayerAceAllowed(src, ace) then return true, 'ACE ' .. ace end
	if Config.WhitelistLetsIn and GetResourceState('vimp-whitelist') == 'started' then
		local license = GetPlayerIdentifierByType(src, 'license')
		local ok, listed = pcall(function() return exports['vimp-whitelist']:IsWhitelisted(license) end)
		if license and ok and listed then return true, 'on the whitelist' end
	end
	return false
end

-- Why Discord's answer keeps a player out, or nil when it lets them in.
local function shutOut(info)
	if needsDiscord and not info.member then return Config.Messages.notMember, 'not in the Discord' end
	if join == 'role' and not hasAny(info.roles, Config.JoinRoles) then return Config.Messages.noRole, 'no joining role' end
end

AddEventHandler('playerConnecting', function(name, setKickReason, deferrals)
	local src = source
	deferrals.defer()
	Wait(0)
	local id = discordOf(src)
	local function refuse(message, why, detail)
		local ok, how = letIn(src)
		if ok then
			print(('discord: %s let in (%s) although %s'):format(name, how, why))
			if id and botReady and why ~= 'Discord unreachable' then
				local info = cache[id]
				if info then apply(id, groupsFor(info.roles)) end
			end
			return deferrals.done()
		end
		why = detail and (why .. ': ' .. detail) or why
		print(('discord: %s turned away (%s)'):format(name, why))
		logEvent('refused', 15548997, ('**%s** was turned away: %s'):format(md(name), why), fieldsFor(src, id))
		deferrals.done(message)
	end

	if not id then
		if join ~= 'anyone' then return refuse(Config.Messages.notLinked, 'no linked Discord') end
		return deferrals.done()
	end
	if not botReady then
		if needsDiscord then
			warn('Config.Join needs the bot: set Config.BotToken and Config.GuildId')
			if not Config.LetInWhenDiscordDown then return refuse(Config.Messages.unavailable, 'no bot set up') end
		end
		return deferrals.done()
	end

	deferrals.update('Checking your Discord...')
	local info, err = lookup(id, true)
	if not info then
		print(('discord: could not check %s (%s)'):format(name, err))
		if needsDiscord and not Config.LetInWhenDiscordDown then
			return refuse(Config.Messages.unavailable, 'Discord unreachable', err)
		end
		return deferrals.done()
	end
	local message, why = shutOut(info)
	if message then return refuse(message, why) end
	apply(id, groupsFor(info.roles))
	deferrals.done()
end)

AddEventHandler('playerJoining', function()
	local src = source
	local id = discordOf(src)
	logEvent('join', 5763719, ('**%s** joined'):format(md(GetPlayerName(src))), fieldsFor(src, id))
end)

AddEventHandler('playerDropped', function(reason)
	local src = source
	local id = discordOf(src)
	logEvent('leave', 9807270, ('**%s** left: %s'):format(md(GetPlayerName(src)), md(reason)), fieldsFor(src, id))
	if id then
		-- After the handler: the player is gone from GetPlayers() by then.
		SetTimeout(1000, function()
			if not online(id) then apply(id, {}) end
		end)
	end
end)

-- Roles change while players play: ask again now and then. Groups given to someone who never made it in (another
-- resource turned them away after this one) are taken back here too. A player who no longer may join (left the
-- Discord, lost the joining role) is put out, with Config.KickWhenAccessLost; only on Discord's answer, never
-- because Discord could not be reached.
local function refresh(src)
	local id = discordOf(src)
	if not id or not botReady then return false end
	local info = lookup(id, true)
	if not info then return false end
	apply(id, groupsFor(info.roles))
	local message, why = shutOut(info)
	if message and Config.KickWhenAccessLost ~= false and not letIn(src) then
		print(('discord: %s (%s) put out: %s'):format(GetPlayerName(src) or '?', src, why))
		logEvent('refused', 15548997, ('**%s** was put out: %s'):format(md(GetPlayerName(src)), why), fieldsFor(src, id))
		DropPlayer(src, message)
	end
	return true
end

CreateThread(function()
	while true do
		Wait(cacheFor * 1000)
		local seen = {}
		for _, p in ipairs(GetPlayers()) do
			local id = discordOf(tonumber(p))
			if id and not seen[id] then
				seen[id] = true
				refresh(tonumber(p))
				Wait(250)
			end
		end
		for id, g in pairs(granted) do
			if not seen[id] and os.time() - g.at > 120 and not online(id) then apply(id, {}) end
		end
	end
end)

AddEventHandler('onResourceStart', function(name)
	if name ~= RES then return end
	if not botReady and next(Config.Roles or {}) then warn('Config.Roles needs the bot: set Config.BotToken and Config.GuildId') end
	print(('discord: join %s, %s, %s'):format(join, botReady and 'bot set' or 'no bot', webhook ~= '' and 'log on' or 'no log'))
	CreateThread(function()
		for _, p in ipairs(GetPlayers()) do
			refresh(tonumber(p))
			Wait(250)
		end
	end)
end)

AddEventHandler('onResourceStop', function(name)
	if name ~= RES then return end
	for id in pairs(granted) do apply(id, {}) end
end)

-- Staff -----------------------------------------------------------------------------------------------------------

local function reply(src, text)
	if src == 0 then return print('discord: ' .. text) end
	TriggerClientEvent('chat:addMessage', src, { args = { 'Discord', text } })
end

local function describe(p)
	local id = discordOf(p)
	if not id then return ('%s (%s): no linked Discord'):format(GetPlayerName(p) or '?', p) end
	local c, groups = cache[id], {}
	for g in pairs(granted[id] and granted[id].groups or {}) do groups[#groups + 1] = g end
	table.sort(groups)
	return ('%s (%s): discord %s, %s, groups: %s'):format(GetPlayerName(p) or '?', p, id,
		not c and 'not checked' or (c.member and 'member' or 'not a member'), #groups > 0 and table.concat(groups, ' ') or 'none')
end

RegisterCommand('discord', function(src, args)
	local sub = (args[1] or 'status'):lower()
	if sub == 'status' then
		local linked, total = 0, 0
		for _, p in ipairs(GetPlayers()) do
			total = total + 1
			if discordOf(tonumber(p)) then linked = linked + 1 end
		end
		reply(src, ('join: %s; bot: %s; roles: %s; log: %s; %d of %d players linked'):format(join,
			botReady and 'set' or 'not set', canGrant() and 'can give' or 'missing the two ACEs',
			webhook ~= '' and 'on' or 'off', linked, total))
	elseif sub == 'who' then
		local p = tonumber(args[2])
		if not p or not GetPlayerName(p) then return reply(src, 'usage: /discord who <id>') end
		reply(src, describe(p))
	elseif sub == 'refresh' then
		local list = args[2] and { args[2] } or GetPlayers()
		CreateThread(function()
			local n = 0
			for _, p in ipairs(list) do
				if GetPlayerName(tonumber(p)) and refresh(tonumber(p)) then n = n + 1 end
				Wait(250)
			end
			reply(src, ('asked Discord again for %d player(s)'):format(n))
		end)
	else
		reply(src, 'usage: /discord status | who <id> | refresh [id]')
	end
end, true)

-- Other resources -------------------------------------------------------------------------------------------------

exports('GetDiscordId', function(src) return discordOf(src) end)
exports('IsDiscordMember', function(src)
	local id = discordOf(src)
	return id ~= nil and cache[id] ~= nil and cache[id].member
end)
exports('GetDiscordRoles', function(src)
	local id = discordOf(src)
	if not id or not cache[id] then return nil end
	local out = {}
	for r in pairs(cache[id].roles) do out[#out + 1] = r end
	return out
end)
exports('HasDiscordRole', function(src, role)
	local id = discordOf(src)
	return id ~= nil and cache[id] ~= nil and cache[id].roles[tostring(role)] == true
end)
exports('RefreshDiscord', refresh)
