-- vimp-death, client side. When the player dies: a death screen with a countdown (Config.RespawnSeconds); then the
-- player is back, healed, at the nearest hospital (hospitals.lua). If the game brings them back by itself during the
-- countdown they are taken there at once (Config.MoveToHospital). Staff may revive a player where they lie (/revive).
-- Every native that brings a player back is called guarded (pcall): one this game does not have is said in the log
-- and the next way is tried.
--   exports['vimp-death']:IsDead()          true while the death screen is up
--   AddEventHandler('vimp-death:died', function(x, y, z) end)        here, when this player dies
--   AddEventHandler('vimp-death:respawned', function(how, place) end) here: 'hospital', 'revived' or 'game'

local T = Config.Text[Config.Lang] or Config.Text.en
local dead = false
local deadAt = 0
local keyWanted = false
local busy = false

local function try(what, f, ...)
	local ok, err = pcall(f, ...)
	if not ok then print(('death: %s failed: %s'):format(what, tostring(err))) end
	return ok
end

local function notify(text, kind)
	if GetResourceState('vimp-notify') == 'started' then
		exports['vimp-notify']:Notify(text, kind or 'info', 5000)
	end
end

local function nearestHospital(x, y)
	local best, bestD = nil, math.huge
	for _, h in ipairs(Hospitals or {}) do
		local d = (h.x - x) ^ 2 + (h.y - y) ^ 2
		if d < bestD then best, bestD = h, d end
	end
	return best
end

-- The ground under x, y (z 0 in hospitals.lua): asked for a moment while the collision there loads.
local function groundAt(x, y, z)
	if z and z ~= 0.0 then return z end
	for _ = 1, 20 do
		RequestCollisionAtCoord(x, y, 500.0)
		local ok, found, gz = pcall(GetGroundZFor_3dCoord, x + 0.0, y + 0.0, 1000.0, false)
		if ok and found and gz then return gz + 1.0 end
		Wait(100)
	end
	return 50.0  -- not found: high enough to fall onto the ground rather than under it
end

local function heal(ped)
	local most = 200
	pcall(function() most = GetEntityMaxHealth(ped, false) end)
	local pct = math.max(1, math.min(100, tonumber(Config.HealthPercent) or 100))
	try('SetEntityHealth', SetEntityHealth, ped, math.max(1, math.floor(most * pct / 100)), 0, false, false)
	pcall(ClearPedBloodDamage, ped)
	pcall(StopEntityFire, ped, false, false)
end

-- Brings the player back at x, y, z (z nil or 0: the ground there), facing heading.
local function bringBack(x, y, z, heading)
	local ped = PlayerPedId()
	z = groundAt(x, y, z)
	if IsEntityDead(ped) then
		if not try('NetworkResurrectLocalPlayer', NetworkResurrectLocalPlayer, vector3(x + 0.0, y + 0.0, z + 0.0), (heading or 0.0) + 0.0, 0, false, 0, false) or IsEntityDead(PlayerPedId()) then
			try('ResurrectPed', ResurrectPed, ped)
		end
		ped = PlayerPedId()
	end
	RequestCollisionAtCoord(x + 0.0, y + 0.0, z + 0.0)
	SetEntityCoords(ped, x + 0.0, y + 0.0, z + 0.0)
	pcall(SetEntityHeading, ped, (heading or 0.0) + 0.0)
	FreezeEntityPosition(ped, true)
	local untilMs = GetGameTimer() + 1500
	while GetGameTimer() < untilMs do
		RequestCollisionAtCoord(x + 0.0, y + 0.0, z + 0.0)
		Wait(100)
	end
	FreezeEntityPosition(ped, false)
	pcall(ClearPedTasksImmediately, ped, false, false)
	heal(ped)
	return not IsEntityDead(PlayerPedId())
end

local function screen(on, extra)
	SendNUIMessage({ type = on and 'show' or 'hide', title = T.title, line = extra })
end

local function finish(how, place)
	dead = false
	keyWanted = false
	screen(false)
	TriggerEvent('vimp-death:respawned', how, place)
	TriggerServerEvent('vimp-death:respawned', how, place)
end

local function toHospital()
	if busy then return end
	busy = true
	SendNUIMessage({ type = 'line', line = T.going })
	local c = GetEntityCoords(PlayerPedId())
	local h = nearestHospital(c.x, c.y)
	if h then
		local ok = bringBack(h.x, h.y, h.z, h.heading)
		print(('death: back at %s (%s)'):format(h.name, ok and 'alive' or 'still dead'))
		notify(T.hospital:format(h.name), 'info')
		finish('hospital', h.name)
	else
		local ok = bringBack(c.x, c.y, c.z, GetEntityHeading(PlayerPedId()))
		print(('death: no hospital listed: back where they lay (%s)'):format(ok and 'alive' or 'still dead'))
		finish('hospital', nil)
	end
	busy = false
end

-- The key, when Config.WaitForKey: a command the player can bind (FiveM's key mappings).
RegisterCommand('vimp_death_respawn', function()
	if dead and keyWanted then toHospital() end
end, false)
pcall(RegisterKeyMapping, 'vimp_death_respawn', 'Respawn at the hospital', 'keyboard', Config.RespawnKey or 'E')

RegisterNetEvent('vimp-death:revive', function()
	local ped = PlayerPedId()
	local c = GetEntityCoords(ped)
	local wasDead = dead or IsEntityDead(ped)
	busy = true
	bringBack(c.x, c.y, c.z, GetEntityHeading(ped))
	busy = false
	print('death: revived by staff' .. (wasDead and '' or ' (was alive: healed)'))
	notify(T.revived, 'success')
	if dead then finish('revived', nil) end
end)

exports('IsDead', function() return dead end)

local function pauseMenu()
	local ok, up = pcall(function() return IsPauseMenuActive() end)
	return ok and up == true
end

CreateThread(function()
	local secs = math.max(5, math.min(600, math.floor(tonumber(Config.RespawnSeconds) or 15)))
	local wasPaused = false
	while true do
		Wait(250)
		local ped = PlayerPedId()
		local isDead = ped ~= 0 and IsEntityDead(ped)
		local paused = pauseMenu()
		if paused ~= wasPaused then
			wasPaused = paused
			SendNUIMessage({ type = 'pause', paused = paused })
		end
		if isDead and not dead and not busy then
			dead, deadAt, keyWanted = true, GetGameTimer(), false
			local c = GetEntityCoords(ped)
			print(('death: died at %.1f %.1f %.1f'):format(c.x, c.y, c.z))
			TriggerEvent('vimp-death:died', c.x, c.y, c.z)
			TriggerServerEvent('vimp-death:died', c.x, c.y, c.z)
			screen(true, T.counting:format(secs))
		elseif dead and not busy then
			local left = secs - math.floor((GetGameTimer() - deadAt) / 1000)
			if not isDead then
				-- The game brought the player back by itself.
				print('death: the game brought the player back')
				if Config.MoveToHospital then toHospital() else finish('game', nil) end
			elseif left > 0 then
				SendNUIMessage({ type = 'line', line = T.counting:format(left) })
			elseif Config.WaitForKey then
				if not keyWanted then
					keyWanted = true
					SendNUIMessage({ type = 'line', line = T.key:format(Config.RespawnKey or 'E') })
				end
			else
				toHospital()
			end
		end
	end
end)
