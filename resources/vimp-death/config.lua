Config = {}

-- 'en' or 'es': the death screen's words (Config.Text below; add your own language there).
Config.Lang = 'en'

-- Seconds on the death screen before the player is back at a hospital (5 to 600).
Config.RespawnSeconds = 15
-- true: once the countdown ends the player presses the key (Config.RespawnKey) to go; false: they go by themselves.
Config.WaitForKey = false
Config.RespawnKey = 'E'
-- If the game brings the player back by itself during the countdown: true moves them to the nearest hospital at once;
-- false leaves them where the game put them.
Config.MoveToHospital = true
-- Health given back (1 to 100 % of the most).
Config.HealthPercent = 100

-- /revive [id]: staff bring a player back where they lie (restricted: ACE command.revive). No id: themselves.
Config.ReviveCommand = true

Config.Text = {
	es = { title = 'HAS MUERTO', counting = 'Vuelves en el hospital en %d s', key = 'Pulsa %s para ir al hospital',
	       going = 'Llevándote al hospital...', revived = 'Te reanimaron', hospital = 'Despertaste en %s' },
	en = { title = 'WASTED', counting = 'Back at the hospital in %d s', key = 'Press %s to go to the hospital',
	       going = 'Taking you to the hospital...', revived = 'You were revived', hospital = 'You woke up at %s' },
}
