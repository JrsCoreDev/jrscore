-- Load the shared Arabic catalog before localized implementation files.
shared_script '@jrs_core/shared/arabic_catalog.lua'

-- JRS appearance service. Load order is explicit; public events, exports and SQL tables are stable.
fx_version 'cerulean'
game 'rdr3'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
lua54 'yes'
author 'jrs_core'
description 'jrs_core Barber - Free Edition'
version '4.1.0'
provide 'jrs_barber'

client_script '@jrs_core/shared/restraint_guard.lua' -- tied players: no keys/menus (11-04)
shared_scripts {
    '@jrs_core/shared/jrs_lang.lua',
    '@jrs_core/shared/jrs_lang_nui.lua',
    'locales/*.lua',
    'shared/rpc.lua',
    'config/config.lua',
    'shared/labels.lua',
    'shared/barber/overlays.lua',
    'shared/barber/assets.lua',
    'shared/appearance.lua',
}

client_scripts {
    '@jrs_core/shared/pad_guard.lua',
    '@jrs_core/shared/mount_guard.lua',
    'client/client_ui.lua',
    'client/client_state.lua',
    'client/client_camera.lua',
    'client/client_grooming.lua',
    'client/client_overlays.lua',
    'client/client_natives.lua',
    'client/client_integration.lua',
    'client/client_editor.lua',
    'client/client_sessions.lua',
    'client/client_callbacks.lua',
    'client/client_framework.lua',
    'client/client_shops.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/server_framework.lua',
    'server/server_guard.lua',
    'server/server_repository.lua',
    'server/server_sessions.lua',
    'server/server_purchases.lua',
    'server/server_looks.lua',
    'server/server_lifecycle.lua',
}

files {
    'ui/barber/**/*',
}

ui_page 'ui/barber/index.html'

escrow_ignore {
    'config/*.lua',
    'shared/labels.lua',
    'locales/*.lua',
    'ui/barber/locales/*.js',
    'sql/*.sql',
}

dependencies {
    'oxmysql',
    '/assetpacks',
    '/assetpacks-redm',
    'jrs_core',
    'jrs_inventory',
}
