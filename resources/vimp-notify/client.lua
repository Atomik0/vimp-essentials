-- vimp-notify, client side: what other resources (and the server) ask to show goes to the page.
--   exports['vimp-notify']:Notify(text, kind, ms, title)   kind: 'info' (default), 'success', 'warning', 'error'
--   TriggerEvent('vimp-notify:show', text, kind, ms, title)
-- The page draws the text as text (never as HTML), so nothing a player typed can change it.

local function clampMs(ms)
	ms = tonumber(ms) or Config.DefaultMs
	return math.max(1000, math.min(30000, math.floor(ms)))
end

local function notify(text, kind, ms, title)
	if text == nil then return end
	text = tostring(text):sub(1, Config.MaxLength)
	if text == '' then return end
	if not Config.Colours[kind] then kind = 'info' end
	SendNUIMessage({
		type = 'notify',
		text = text,
		kind = kind,
		title = title ~= nil and tostring(title):sub(1, 64) or nil,
		ms = clampMs(ms),
	})
end

exports('Notify', notify)
RegisterNetEvent('vimp-notify:show', notify)

-- The game's pause menu (Escape) is up. VI:MP clients after 0.2.9-beta.4 tell it (IsPauseMenuActive); an older
-- client has no answer, and then it never counts.
local function pauseMenu()
	local ok, up = pcall(function() return IsPauseMenuActive() end)
	return ok and up == true
end

CreateThread(function()
	SendNUIMessage({
		type = 'setup',
		position = Config.Position,
		offsetX = tonumber(Config.OffsetX) or 32,
		offsetY = tonumber(Config.OffsetY) or 56,
		scale = tonumber(Config.Scale) or 1.0,
		max = math.max(1, math.floor(tonumber(Config.MaxVisible) or 5)),
		colours = Config.Colours,
	})
	-- Under the pause menu, as VI:MP's own interface: hidden while it is up, the timers held.
	local was = false
	while true do
		local up = pauseMenu()
		if up ~= was then
			was = up
			SendNUIMessage({ type = 'pause', paused = up })
		end
		Wait(250)
	end
end)
