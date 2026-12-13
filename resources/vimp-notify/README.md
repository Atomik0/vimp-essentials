# vimp-notify

Notifications on screen, stacked in a corner, in VI:MP's colours. Hidden (and their time held) while the pause
menu is up. Text is shown as text, never as HTML.

## For other resources

```lua
-- client
exports['vimp-notify']:Notify('Saved', 'success')                 -- text, kind, ms, title
TriggerEvent('vimp-notify:show', 'Low fuel', 'warning', 8000, 'Car')
-- server: one player, or -1 for everyone
exports['vimp-notify']:Notify(source, 'Welcome!', 'info')
TriggerClientEvent('vimp-notify:show', -1, 'Restart in 5 minutes', 'error', 10000, 'Server')
```

Kinds: `info` (default), `success`, `warning`, `error`. Time: 1000 to 30000 ms (default `Config.DefaultMs`).
Texts longer than `Config.MaxLength` are cut.

## Staff

`/notify <id|all> <text>` (ACE `command.notify`; the console too).

## Settings

`config.lua`: where (`Config.Position`, top centre by default), offsets, scale, how many at once, the colour of each
kind. Sizes and offsets are as on a 1080p screen and follow the window's height.

VI:MP draws its own interface over every page (NUI), so a notification under the player list (top right), the
notices (top left), the chat (bottom left) or the voice chip (bottom right) is hidden: keep them clear of those.
