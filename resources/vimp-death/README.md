# vimp-death

When a player dies: a death screen with a countdown, then they are back, healed, at the nearest hospital
(`hospitals.lua`). If the game brings them back by itself during the countdown they are taken there at once
(`Config.MoveToHospital`). Words in English by default, or Spanish (`Config.Lang = 'es'`; add other languages to `Config.Text`).

- `Config.RespawnSeconds`: the countdown (15 s).
- `Config.WaitForKey`: the player presses a key to go (`Config.RespawnKey`, they can change it in the key
  settings as `vimp_death_respawn`).
- `hospitals.lua`: the six hospitals and clinics of Leonida, community-placed (gtadb.org); add your own.

## Staff

`/revive [id]` brings a player back where they lie (ACE `command.revive`). No id: yourself.

## For other resources

```lua
-- client
exports['vimp-death']:IsDead()
AddEventHandler('vimp-death:died', function(x, y, z) end)
AddEventHandler('vimp-death:respawned', function(how, place) end)   -- 'hospital', 'revived' or 'game'
-- server
exports['vimp-death']:Revive(playerId)
AddEventHandler('vimp-death:playerDied', function(playerId, x, y, z) end)
AddEventHandler('vimp-death:playerRespawned', function(playerId, how, place) end)
```

The client's report of a death comes from the player's game: do not pay out or punish on it alone.

## In the game

Bringing a player back uses `NetworkResurrectLocalPlayer`, then `ResurrectPed` if that one is missing; each
failure is said in the client log (`death: ... failed`). The hospital positions are approximate.
