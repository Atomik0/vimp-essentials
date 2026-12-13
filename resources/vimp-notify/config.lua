Config = {}

-- Where they stack: 'top-right', 'top-left', 'top-center', 'bottom-right', 'bottom-left' or 'bottom-center'.
Config.Position = 'top-right'
Config.OffsetX = 32          -- px from the side (1080p; scaled with the window)
Config.OffsetY = 96          -- px from the top or bottom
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
