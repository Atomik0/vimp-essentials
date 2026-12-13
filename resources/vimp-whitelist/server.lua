-- vimp-whitelist: only players on the list may join. The list is kept in the resource's KVP (saved with the server).
-- A player is on it by their license (license:..., from their install), or by name when Config.AllowNames.
--
-- Commands (restricted: ACE command.wl, e.g. `add_ace group.admin command.wl allow`; the console always may):
--   /wl add <id|license:...|vimp:name> [note]   a player online by id, or an identifier
--   /wl remove <id|license:...|vimp:name>
--   /wl list                                     who is on it
--   /wl last                                     who was turned away lately, numbered
--   /wl accept <n>                               puts the n-th of /wl last on the list
--   /wl on | off | status
-- Exports: IsWhitelisted(identifier), Add(identifier, note), Remove(identifier)

local KVP_LIST, KVP_ON = 'list', 'enabled'
local list = {}      -- identifier -> { name, note, by, at }
local refused = {}   -- newest first: { license, name, at }
local enabled = Config.Enabled and true or false

do
	local ok, saved = pcall(json.decode, GetResourceKvpString(KVP_LIST) or '')
	if ok and type(saved) == 'table' then list = saved end
	local on = GetResourceKvpInt(KVP_ON)
	if on == 1 then enabled = true elseif on == 2 then enabled = false end
end

local function save()
	SetResourceKvp(KVP_LIST, json.encode(list))
	SetResourceKvpInt(KVP_ON, enabled and 1 or 2)
end

local function count()
	local n = 0
	for _ in pairs(list) do n = n + 1 end
	return n
end

local function idsOf(src)
	local license, name
	for _, id in ipairs(GetPlayerIdentifiers(src) or {}) do
		if id:sub(1, 8) == 'license:' then license = license or id
		elseif id:sub(1, 5) == 'vimp:' then name = name or id end
	end
	return license, name
end

local function allowed(src)
	local license, name = idsOf(src)
	if license and list[license] then return true, license end
	if Config.AllowNames and name and list[name] then return true, name end
	return false, license
end

local function validIdentifier(s)
	return type(s) == 'string' and #s <= 128 and (s:match('^license:[%w]+$') or s:match('^vimp:.+$')) ~= nil
end

local function add(identifier, name, note, by)
	if not validIdentifier(identifier) then return false end
	list[identifier] = { name = name, note = note, by = by, at = os.time() }
	save()
	return true
end
local function remove(identifier)
	if not list[identifier] then return false end
	list[identifier] = nil
	save()
	return true
end

exports('IsWhitelisted', function(identifier) return list[identifier] ~= nil end)
exports('Add', function(identifier, note) return add(identifier, nil, note, GetInvokingResource() or 'resource') end)
exports('Remove', remove)

AddEventHandler('playerConnecting', function(name, setKickReason, deferrals)
	local src = source
	if not enabled then return end
	deferrals.defer()
	Wait(0)
	if Config.BypassAce and IsPlayerAceAllowed(src, Config.BypassAce) then
		print(('whitelist: %s let in (%s)'):format(name, Config.BypassAce))
		return deferrals.done()
	end
	local ok, id = allowed(src)
	if ok then
		print(('whitelist: %s let in (%s)'):format(name, id))
		return deferrals.done()
	end
	local license = select(1, idsOf(src))
	-- The same player trying again is one line, moved to the top.
	for i = #refused, 1, -1 do
		if (license and refused[i].license == license) or (not license and refused[i].name == name) then table.remove(refused, i) end
	end
	table.insert(refused, 1, { license = license, name = name, at = os.time() })
	while #refused > math.max(1, tonumber(Config.RememberRefused) or 20) do table.remove(refused) end
	print(('whitelist: %s turned away (%s): /wl accept 1 lets them in'):format(name, license or 'no license'))
	deferrals.done(Config.Message:format(license or '(no license: update VI:MP)'))
end)

local function reply(src, text)
	if src == 0 then return print('whitelist: ' .. text) end
	if GetResourceState('vimp-notify') == 'started' then
		exports['vimp-notify']:Notify(src, text, 'info', 8000, 'Whitelist')
	else
		TriggerClientEvent('chat:addMessage', src, { args = { 'Whitelist', text } })
	end
end

local function by(src) return src == 0 and 'console' or (GetPlayerName(src) or tostring(src)) end

-- An online player's id, or an identifier as typed.
local function target(arg)
	local id = tonumber(arg)
	if id then
		local name = GetPlayerName(id)
		if not name then return nil, nil, 'no player ' .. arg end
		local license = select(1, idsOf(id))
		if not license then return nil, nil, name .. ' has no license (an old VI:MP?)' end
		return license, name
	end
	if validIdentifier(arg) then return arg, nil end
	return nil, nil, 'not a player id, license:... or vimp:name'
end

RegisterCommand('wl', function(src, args)
	local cmd = (args[1] or 'status'):lower()
	if cmd == 'on' or cmd == 'off' then
		enabled = cmd == 'on'
		save()
		return reply(src, enabled and ('On: only the %d listed get in'):format(count()) or 'Off: anyone gets in')
	elseif cmd == 'status' then
		return reply(src, ('%s, %d listed, %d turned away lately'):format(enabled and 'On' or 'Off', count(), #refused))
	elseif cmd == 'add' then
		local id, name, err = target(args[2] or '')
		if not id then return reply(src, err or 'usage: /wl add <id|license:...> [note]') end
		local note = table.concat(args, ' ', 3)
		add(id, name, note ~= '' and note or nil, by(src))
		return reply(src, ('Added %s%s'):format(name and (name .. ' ') or '', id))
	elseif cmd == 'remove' then
		local id, _, err = target(args[2] or '')
		if not id then return reply(src, err or 'usage: /wl remove <id|license:...>') end
		return reply(src, remove(id) and ('Removed ' .. id) or (id .. ' was not on the list'))
	elseif cmd == 'list' then
		local lines = {}
		for id, e in pairs(list) do lines[#lines + 1] = ('%s%s%s'):format(e.name and (e.name .. ' ') or '', id, e.note and (' (' .. e.note .. ')') or '') end
		table.sort(lines)
		if #lines == 0 then return reply(src, 'Nobody is listed') end
		if src == 0 then for _, l in ipairs(lines) do print('  ' .. l) end return end
		return reply(src, table.concat(lines, '\n'))
	elseif cmd == 'last' then
		if #refused == 0 then return reply(src, 'Nobody was turned away') end
		local lines = {}
		for i, r in ipairs(refused) do lines[#lines + 1] = ('%d. %s %s'):format(i, r.name or '?', r.license or '(no license)') end
		if src == 0 then for _, l in ipairs(lines) do print('  ' .. l) end return end
		return reply(src, table.concat(lines, '\n'))
	elseif cmd == 'accept' then
		local r = refused[tonumber(args[2] or '') or 0]
		if not r or not r.license then return reply(src, 'usage: /wl accept <n> (a number of /wl last)') end
		add(r.license, r.name, nil, by(src))
		return reply(src, ('Added %s %s: they can join now'):format(r.name or '', r.license))
	end
	reply(src, 'usage: /wl add|remove|list|last|accept|on|off|status')
end, true)

CreateThread(function()
	print(('whitelist: %s, %d listed%s'):format(enabled and 'on' or 'off', count(), Config.AllowNames and ', names count too' or ''))
end)
