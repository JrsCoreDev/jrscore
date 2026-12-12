-- Load the shared Arabic catalog before localized implementation files.
shared_script 'shared/arabic_catalog.lua'

fx_version 'cerulean'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
game 'rdr3'
lua54 'yes'

author 'jrs_core'
description 'JRS unified core: core + native notifications + optional toast + inputs + menu + character services + bounded RPC'
version '2.6.1'

-- Compatibility aliases for resources that only declare legacy dependencies.
provide 'jrs_inputs'
provide 'jrs_menu'
provide 'jrs_notify'

--[[
  CLIENT/SCRIPT POOL SIZE INCREASES (merged in from jrs_poolsizes 2026-09-12)
  ----------------------------------------------------------------------------
  Folded into core instead of a standalone resource: `pool_size_increase` is
  just a manifest directive with no logic of its own, jrs_core is always
  ensured (section 09, well before the map packs in section 15's maps.cfg),
  and keeping it here means the pool bumps can never be left out of
  server.cfg by accident.

  Raises client entity/archetype pool limits for this map-heavy server.
  Without these, clients crashed on join with:

      Recursive error: An exception occurred (c0000005) during execution of
      the INIT_SESSION function for CExtraContentWrapper. The game will be
      terminated. Original error: <<unknown pool>> Pool Full, Size == 66700

  That happens while the game mounts streamed map content (587 .ymap + 423
  .ytyp across [spooni], [mlo_gk_guarma_pack], [yourmaps], [mapholder],
  [MAP], [SD], [housing]). `pool_size_increase` is read by the CLIENT, so
  exact pool names accepted by this RedM build can't be verified server-side;
  unknown names are ignored by the client rather than breaking anything.

  IF THE CRASH PERSISTS: the guaranteed fix is to reduce streamed content.
  [spooni] is by far the largest contributor (284 .ymap / 305 .ytyp / 2.4 GB).
  Comment it out of maps.cfg, confirm players can join, then re-add packs one
  at a time to find the real ceiling.

  NOTE: written with explicit parentheses. The bare form
  `pool_size_increase 'Name' 20000` is NOT valid Lua (a number cannot be
  chained as a second call argument) and makes the whole manifest fail to load.
]]
pool_size_increase('EntityBatch', 20000)
pool_size_increase('Object', 20000)
pool_size_increase('Building', 20000)
pool_size_increase('AnimatedBuilding', 5000)
pool_size_increase('Dummy Object', 10000)
pool_size_increase('fwArchetypePooledMap', 30000)

--[[
  SCRIPT-SIDE POOLS (added 2026-09-05)
  -----------------------------------
  Clients were also spamming, in-game rather than on join:

      Error: fwScriptGuid Pool Full, Size == 40000
      Error: ItemSet Pool Full, Size == 400

  fwScriptGuid holds one entry per entity that any script has taken a handle
  to, and ItemSet holds every itemset a script has created. Both were being
  drained by script leaks (jrs_pets enumerated the entire client ped pool
  twice a second; jrs_stable cleared its itemset instead of destroying it) -
  those are fixed in the resources themselves. These increases are headroom,
  not the fix: if the errors come back, something is leaking handles again,
  so look for a new world-wide entity enumeration or a CreateItemset without
  a DestroyItemset.
]]
pool_size_increase('fwScriptGuid', 40000)
pool_size_increase('ItemSet', 400)

ui_page 'html/ui.html'

files {
    'shared/jrs_lang_nui.lua',
    'shared/pad_guard.lua',
    'shared/mount_guard.lua',
    'shared/restraint_guard.lua',
    'config/level_perks.lua',
    'html/locales/*.js',
    'html/jrs-i18n.css',
    'versions.json',
    'html/ui.html',
    'html/style.css',
    'html/editor.css',
    'html/grid.css',
    'html/jrs-i18n.js',
    'html/jrs-pad.js',
    'html/hud-icons.js',
    'html/hud-export-clipboard.js',
    'html/devtools_guard.js',
    'html/main.js',
    'html/level.js',
    'html/doublexp.js',
    'html/module-relay.js',
    'html/vendor/*.js',
    'html/*.ttf',
    'html/modules/**/*',
    'html/storeui/*.png',
    'html/img/*.png',
    'html/img/*.svg',
    'html/img/level/*.png',
    'html/img/jobs/*.png',
    'html/img/menu/*.png',
    'html/img/crosshair/*.png',
    'html/assets/fonts/*.ttf'
}

shared_scripts {
    'shared/callbacks.lua',
    'shared/jrs_lang.lua',
    'locales/*.lua',
    'config/level_perks.lua',
    'shared/level_math.lua',
}

client_scripts {
    'shared/restraint_guard.lua',
    'shared/pad_guard.lua',
    'shared/mount_guard.lua',
    'shared/jrs_lang_nui.lua',
    'config/config.lua',
    'client/client_interface_services.lua',
    'client/client_menu_map_progress.lua',
    'client/client_gameplay_progression.lua',
    'client/client_hud_blips.lua',
    'client/client_api_events.lua',
    'client/client_world_interactions.lua',
    'client/client_session_world.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'config/config.lua',
    'server/account_bootstrap.lua',
    'server/server_core_permissions.lua',
    'server/server_characters_hud.lua',
    'server/server_progression_rewards.lua',
    'server/server_jobs_economy.lua',
    'server/server_api_commands.lua',
    'server/server_connections_security.lua',
    'server/server_session_services.lua',
    'server/server_income_tax.lua',
}

-- MySQL must be available before core persistence initializes.
dependency 'oxmysql'

escrow_ignore {
    'config/*.lua',
    'locales/*.lua',
    'shared/jrs_lang.lua',
    'data/*.json',
    '[SQL]/*.sql',
    '*.sql',
}

-- One catalog serves both Lua and all NUI pages.
files { 'translations/ar.js' }
