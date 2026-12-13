-- vimp-death, server side: /revive for staff, and what other resources may follow.
--   exports['vimp-death']:Revive(playerId)
--   AddEventHandler('vimp-death:playerDied', function(playerId, x, y, z) end)
--   AddEventHandler('vimp-death:playerRespawned', function(playerId, how, place) end)   how: hospital, revived, game

local function revive(id)
	id = tonumber(id)
	if not id or not GetPlayerName(id) then return false end
	TriggerClientEvent('vimp-death:revive', id)
	return true
end
exports('Revive', revive)

RegisterNetEvent('vimp-death:died', function(x, y, z)
	local src = source
	x, y, z = tonumber(x) or 0.0, tonumber(y) or 0.0, tonumber(z) or 0.0
	print(('death: %s (%d) died at %.0f %.0f %.0f'):format(GetPlayerName(src) or '?', src, x, y, z))
	TriggerEvent('vimp-death:playerDied', src, x, y, z)
end)

RegisterNetEvent('vimp-death:respawned', function(how, place)
	local src = source
	how = (how == 'hospital' or how == 'revived' or how == 'game') and how or 'game'
	place = type(place) == 'string' and place:sub(1, 64) or nil
	TriggerEvent('vimp-death:playerRespawned', src, how, place)
end)

local function say(src, text, kind)
	if src == 0 then return print('death: ' .. text) end
	if GetResourceState('vimp-notify') == 'started' then
		exports['vimp-notify']:Notify(src, text, kind or 'info')
	else
		TriggerClientEvent('chat:addMessage', src, { args = { 'Revive', text } })
	end
end

if Config.ReviveCommand then
	-- /revive [id]: restricted, so staff need ACE command.revive (the console always may, with an id).
	RegisterCommand('revive', function(src, args)
		local id = tonumber(args[1]) or src
		if id == 0 then return say(src, 'usage: revive <id>', 'warning') end
		if not revive(id) then return say(src, 'No player ' .. tostring(args[1]), 'error') end
		say(src, ('Revived %s (%d)'):format(GetPlayerName(id) or '?', id), 'success')
		print(('death: %s revived %s (%d)'):format(src == 0 and 'the console' or (GetPlayerName(src) or src), GetPlayerName(id) or '?', id))
	end, true)
end
