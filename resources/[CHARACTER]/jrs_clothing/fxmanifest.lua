-- Load the shared Arabic catalog before localized implementation files.
shared_script '@jrs_core/shared/arabic_catalog.lua'

-- JRS appearance service. Load order is explicit; public events, exports and SQL tables are stable.
fx_version 'cerulean'
game 'rdr3'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
lua54 'yes'
author 'jrs_core'
description 'jrs_core Clothing - Free Edition'
version '4.1.0'
provide 'jrs_clothing'

client_script '@jrs_core/shared/restraint_guard.lua' -- tied players: no keys/menus (11-04)
shared_scripts {
    '@jrs_core/shared/jrs_lang.lua',
    '@jrs_core/shared/jrs_lang_nui.lua',
    'locales/*.lua',
    'shared/rpc.lua',
    'config/config.lua',
    'shared/diagnostics.lua',
    'shared/pricing.lua',
    'shared/labels.lua',
    'shared/clothing/componentsbody.lua',
    'shared/clothing/albedo_data.lua',
    'shared/clothing/wearablestates.lua',
    'shared/clothing/assets.lua',
    'shared/clothing/builtin_footwear.lua',
    'shared/clothing/law_filter.lua',
    'shared/free_edition.lua',
}

client_scripts {
    '@jrs_core/shared/pad_guard.lua',
    '@jrs_core/shared/mount_guard.lua',
    'client/client_assets.lua',
    'client/client_ui.lua',
    'shared/edit_queue.lua',
    'client/client_state.lua',
    'client/client_garments.lua',
    'client/client_edit_queue.lua',
    'client/client_natives.lua',
    'client/client_fitting_room.lua',
    'client/client_camera.lua',
    'client/client_body.lua',
    'client/client_snapshot.lua',
    'client/client_wardrobe.lua',
    'client/client_uniforms.lua',
    'client/client_cart.lua',
    'client/client_menus.lua',
    'client/client_body_fit.lua',
    'client/client_callbacks.lua',
    'client/client_integration.lua',
    'client/client_doors.lua',
    'client/client_shops.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'config/server.lua',
    'server/server_framework.lua',
    'server/server_access.lua',
    'server/server_repository.lua',
    'server/server_catalog.lua',
    'server/server_purchases.lua',
    'server/server_outfits.lua',
    'server/server_lifecycle.lua',
}

files {
    'ui/clothing/**/*',
}

ui_page 'ui/clothing/index.html'

escrow_ignore {
    'config/*.lua',
    'shared/labels.lua',
    'locales/*.lua',
    'ui/clothing/locales/*.js',
    'sql/*.sql',
    'shared/pricing.lua',
}

dependencies {
    'oxmysql',
    '/assetpacks',
    '/assetpacks-redm',
    'jrs_core',
    'jrs_inventory',
}
