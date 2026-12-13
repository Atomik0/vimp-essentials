Config = {}

-- Where they stack: 'top-center' (default), 'top-right', 'top-left', 'center-right', 'center-left', 'bottom-right',
-- 'bottom-left' or 'bottom-center'. VI:MP draws its own interface over every page, so keep clear of it: the player
-- list is top right (up to 12 rows), its notices top left, the chat and the badge bottom left, the voice chip
-- bottom right (and vimp-speedometer, when someone drives).
Config.Position = 'top-center'
Config.OffsetX = 32          -- px from the side (as on a 1080p screen: it follows the window's height)
Config.OffsetY = 56          -- px from the top or bottom
Config.Scale = 1.0

Config.DefaultMs = 5000      -- how long one stays when the caller says nothing (1000 to 30000)
Config.MaxVisible = 5        -- the oldest goes when one more comes
Config.MaxLength = 300       -- longer texts are cut

-- The colour of each kind (the bar on the left and the title). Any other kind is shown as 'info'.
Config.Colours = {
	info = '#27d3c3',
	success = '#3ee0a1',
	warning = '#ffc247',
	error = '#ff5a3c',
}

-- /notify <id|all> <text>: staff send one (ACE command.notify, as `add_ace group.admin command.notify allow`).
Config.Command = true
