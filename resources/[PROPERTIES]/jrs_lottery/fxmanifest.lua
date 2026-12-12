fx_version 'cerulean'
game 'rdr3'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'

name 'jrs_lottery'
description 'Persistent lottery integrated with JRS Core'
author 'JRS (original lottery by Markus Mueller / RetryR1v2)'
version '2.2.0'

shared_scripts {
    '@jrs_core/shared/jrs_lang.lua',
    'config.lua',
    'locales/en.lua',
    'locales/ar.lua'
}
client_scripts {
    '@jrs_core/shared/restraint_guard.lua',
    '@jrs_core/shared/pad_guard.lua',
    'client/client.lua'
}
ui_page 'html/index.html'
files { 'html/index.html', 'html/lottery.css', 'html/lottery.js', 'html/theme/*.png' }
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/config.lua',
    'server/bridge.lua',
    'server/server.lua'
}
dependencies { 'jrs_core', 'oxmysql', '/onesync' }

