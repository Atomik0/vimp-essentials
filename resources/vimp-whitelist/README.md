# vimp-whitelist

Only players on the list may join. The list is kept by the server (the resource's KVP in `vimp.db`).
A player is listed by their `license:` (made by their own VI:MP install, the same one VI:MP's bans use);
by name too if `Config.AllowNames` (anyone can type any name, so it is off).

A turned-away player reads `Config.Message` with their license, so they can send it to the staff. The staff
can also take it from `/wl last`.

## Staff

| Command | |
| --- | --- |
| `/wl add <id\|license:...> [note]` | an online player by id, or a license |
| `/wl remove <id\|license:...>` | |
| `/wl list` | who is listed |
| `/wl last` | who was turned away lately, numbered |
| `/wl accept <n>` | lists the n-th of `/wl last` |
| `/wl on`, `/wl off`, `/wl status` | |

Restricted: ACE `command.wl`. Players with `vimp.whitelist.bypass` always get in (`Config.BypassAce`), so give
it to your staff before turning the list on.

## For other resources (server)

```lua
exports['vimp-whitelist']:IsWhitelisted('license:...')
exports['vimp-whitelist']:Add('license:...', 'note')
exports['vimp-whitelist']:Remove('license:...')
```
