fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vimp-iphone18pro'
description 'iPhone 18 Pro con Isla Dinámica, contactos, llamadas con voz, mensajes, YouTube, notas, calculadora, clima y ajustes'
version '1.1.0'

dependency 'oxmysql'

shared_script 'config.lua'

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server.lua',
}

client_script 'client.lua'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}
