fx_version 'cerulean'
game 'rdr3'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
lua54 'yes'
name 'jrs_weapons'
author 'JRS'
description 'JRS Free Weapon Store - weapons and ammunition only'
version '2.0.3'
shared_scripts {
    '@jrs_core/shared/jrs_lang.lua',
    'locales/en.lua', 'locales/ar.lua',
    'config/config.lua', 'config/products.lua'
}
client_scripts { '@jrs_core/shared/restraint_guard.lua', '@jrs_core/shared/pad_guard.lua', 'client/store.lua' }
server_scripts { 'server/bridge.lua', 'server/store.lua', 'server/ammo.lua' }
ui_page 'html/index.html'
files { 'html/index.html', 'html/store.css', 'html/theme.css', 'html/store.js', 'html/theme/*.png', 'html/images/*.png' }
dependencies { 'jrs_core', 'jrs_inventory', 'oxmysql', '/onesync' }
