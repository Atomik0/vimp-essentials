fx_version 'cerulean'
game 'common'
lua54 'yes'

name 'vimp-death'
author 'VI:MP Team'
description 'A death screen with a countdown, then back at the nearest hospital; /revive for staff'
version '1.0.2'

shared_scripts { 'config.lua', 'hospitals.lua' }
client_script 'client.lua'
server_script 'server.lua'

ui_page 'html/index.html'
files {
	'html/index.html',
	'html/style.css',
	'html/app.js',
	'html/fonts/*.ttf',
}
