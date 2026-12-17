# vimp-persist

A player who leaves and joins again comes back as they were: in the same place, facing the same way, with the same
health, body and clothes. It is kept by the player's `license:`, in the resource's own storage (KVP), so it needs no
database and survives server restarts.

## How it works

- Once a player's world is up, `Config.RestoreAfterSeconds` (6 s) later, their game asks the server for what was
  saved and puts it back: the body first (`SetPlayerModel`), then the clothes (`SetPlayerOutfit`), the place (the
  player is held still for a second while the ground there loads), and the health. With `vimp-notify` running they
  see a "welcome back".
  - That is after VI:MP's own placement (`vimp_spawn`, 3 s) and basic-gamemode's (5 s), so this one wins.
  - A new player is left where they started.
- From then on their game looks at their state every 5 s and sends it when it changed. The server writes it at
  most every `Config.SaveEverySeconds` and always when the player leaves.
- The place is only kept while the player stands on their own feet: not in a vehicle, not falling, not in the air,
  not ragdolled. So nobody comes back in mid-air or in a car that is gone.
- Nothing is kept while the player is dead. Health never comes back below `Config.MinHealth`.
- The server checks everything a game sends: a place out of the map, a health below 1, a model that is not a
  `0x...` key or clothes that are not item hashes are dropped.
- Restarting the resource does not move the players who are in the game.
- Players not seen for `Config.ForgetAfterDays` (60) are forgotten at start.

## Settings (`config.lua`)

| Setting | Default | |
| --- | --- | --- |
| `Config.Keep` | all `true` | What comes back: `position`, `health`, `model`, `outfit` |
| `Config.SaveEverySeconds` | `30` | How often the server writes a player's state to disk |
| `Config.RestoreAfterSeconds` | `6` | Seconds after the world is up before the player is put back |
| `Config.MinHealth` | `100` | The least health a player comes back with |
| `Config.ForgetAfterDays` | `60` | Days unseen before a player is forgotten; `0` never |
| `Config.Lang` | `'en'` | The message's language: `'en'`, `'es'`, `'pt-BR'`, `'fr'` or `'de'` |

## For other resources (server)

```lua
exports['vimp-persist']:GetSaved(playerId)  -- { x, y, z, h, health, model, outfit, seen } or nil
exports['vimp-persist']:Forget(playerId)    -- wipes what was saved (a new character); true if the player is known
```

After `Forget`, the next state the player's game sends starts a new save.

## Not kept

- **Weapons.** Resources cannot read what a player carries yet.
- **Armour.** GTA VI keeps armour per body part, and there is no script call for it yet.
- **A vehicle.** A player who leaves in a car comes back on foot where they last stood.

## Tested

On a VI:MP server with bots (`vimp-bot --event`):
- a new player is sent nothing;
- the same player back is sent their saved state, and again after a server restart;
- wrong values from a game are dropped (a place 99 km up, health -5, a model `"evil"`, clothes that are not
  hashes) and the saved state is unchanged;
- restarting the resource with a player in gives no error and does not send them back.

The client script was compiled with the client's own Lua. **Not yet tried in the game.**
