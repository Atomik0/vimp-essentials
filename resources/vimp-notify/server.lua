-- vimp-notify, server side: a notification to one player or to everyone.
--   exports['vimp-notify']:Notify(playerId, text, kind, ms, title)   playerId -1: everyone
--   TriggerClientEvent('vimp-notify:show', playerId, text, kind, ms, title)

local function notify(target, text, kind, ms, title)
	if text == nil then return end
	TriggerClientEvent('vimp-notify:show', tonumber(target) or -1, tostring(text), kind, ms, title)
end
exports('Notify', notify)

if Config.Command then
	-- /notify <id|all> <text>: restricted, so a player needs ACE command.notify (the console always may).
	RegisterCommand('notify', function(src, args)
		local who = args[1]
		local text = table.concat(args, ' ', 2)
		if not who or text == '' then
			if src == 0 then print('usage: notify <id|all> <text>') else
				notify(src, 'Usage: /notify <id|all> <text>', 'warning') end
			return
		end
		local target = who == 'all' and -1 or tonumber(who)
		if not target or (target ~= -1 and not GetPlayerName(target)) then
			if src == 0 then print('notify: no player ' .. who) else notify(src, 'No player ' .. who, 'error') end
			return
		end
		local from = src == 0 and 'Server' or (GetPlayerName(src) or 'Staff')
		notify(target, text, 'info', nil, from)
		print(('notify: %s -> %s: %s'):format(from, who, text))
	end, true)
end
