-- JRS client runtime; sections execute in manifest order.

-- Source section: client/ui_manager.lua
do

-- ============================================================================
-- JRS unified UI manager
-- Owns NUI focus/busy state for core modules and exposes a stable cross-resource
-- API for character/clothing/barber/inventory integrations.
-- ============================================================================
JRSUI = JRSUI or {}

local owners = {}
local focusOwner = nil

local function normalizedOwner(owner)
    owner = tostring(owner or '')
    if owner == '' then
        owner = (type(GetInvokingResource) == 'function' and GetInvokingResource()) or GetCurrentResourceName()
    end
    return owner
end

local function setLocalState(key, value)
    if LocalPlayer and LocalPlayer.state and type(LocalPlayer.state.set) == 'function' then
        LocalPlayer.state:set(key, value, false)
    end
end

local function refreshState()
    local any = next(owners) ~= nil
    setLocalState('uiOpen', any)
    setLocalState('jrsUiOwner', focusOwner or false)
    TriggerEvent('jrs_core:ui:stateChanged', any, focusOwner, owners)
end

function JRSUI.Acquire(owner, options)
    owner = normalizedOwner(owner)
    options = type(options) == 'table' and options or {}

    local wantsFocus = options.focus == true
    if wantsFocus and focusOwner and focusOwner ~= owner and options.force ~= true then
        return false, 'ui_busy:' .. tostring(focusOwner)
    end

    owners[owner] = {
        focus = wantsFocus,
        cursor = options.cursor == true,
        manageFocus = options.manageFocus ~= false,
        openedAt = GetGameTimer(),
        kind = tostring(options.kind or owner),
    }

    if wantsFocus then
        focusOwner = owner
        if options.manageFocus ~= false then
            SetNuiFocus(true, options.cursor == true)
        end
    end

    TriggerEvent('jrs_hud:busy', owner, true)
    if type(JRSNotifySetMenuOpen) == 'function' then
        JRSNotifySetMenuOpen(true, owner)
    end
    refreshState()
    return true
end

function JRSUI.Release(owner, options)
    owner = normalizedOwner(owner)
    options = type(options) == 'table' and options or {}
    local entry = owners[owner]
    owners[owner] = nil

    if focusOwner == owner then
        focusOwner = nil
        if (not entry or entry.manageFocus ~= false) and options.manageFocus ~= false then
            SetNuiFocus(false, false)
        end
    end

    TriggerEvent('jrs_hud:busy', owner, false)
    if type(JRSNotifySetMenuOpen) == 'function' then
        JRSNotifySetMenuOpen(false, owner)
    end
    refreshState()
    return true
end

function JRSUI.IsBusy(exceptOwner)
    exceptOwner = exceptOwner and tostring(exceptOwner) or nil
    if focusOwner and focusOwner ~= exceptOwner then
        return true, focusOwner
    end
    return false, focusOwner
end

function JRSUI.GetOwner()
    return focusOwner
end

function JRSUI.GetState()
    local copy = {}
    for k, v in pairs(owners) do
        copy[k] = {
            focus = v.focus == true,
            cursor = v.cursor == true,
            kind = v.kind,
            openedAt = v.openedAt,
        }
    end
    return {
        busy = next(owners) ~= nil,
        focusOwner = focusOwner,
        owners = copy,
    }
end

function JRSUI.ReleaseAll()
    owners = {}
    focusOwner = nil
    SetNuiFocus(false, false)
    setLocalState('uiOpen', false)
    setLocalState('jrsUiOwner', false)
    TriggerEvent('jrs_hud:busy', GetCurrentResourceName(), false)
    return true
end

exports('AcquireUI', function(owner, options)
    return JRSUI.Acquire(owner, options)
end)
exports('ReleaseUI', function(owner, options)
    return JRSUI.Release(owner, options)
end)
exports('IsUIBusy', function(owner)
    return JRSUI.IsBusy(owner)
end)
exports('GetOpenUI', function()
    return JRSUI.GetState()
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        JRSUI.ReleaseAll()
        return
    end
    if owners[resource] then
        JRSUI.Release(resource)
    end
end)
end

-- Source section: client/devtools_guard.lua
do
-- ====================================================================
-- JRS SECURITY: Client NUI DevTools Listener
-- ====================================================================

RegisterNUICallback('jrs_devtools_detected', function(data, cb)
    -- Disabled sending server event to avoid false positive kicks
    if cb then cb({ ok = true }) end
end)

-- Intercept cheat trap commands only
local trapCommands = {
    'nightfall', 'dopamine', 'redengine', 'eulen', 'cageservice'
}
for _, cmd in ipairs(trapCommands) do
    RegisterCommand(cmd, function()
        TriggerServerEvent('jrs_security:devtoolsOpened', { method = 'console_trap_' .. cmd })
    end, false)
end
end

-- Source section: client/rpc.lua
do

-- ============================================================================
-- JRS client RPC service
-- ============================================================================
JRSRPCClient = JRSRPCClient or {}
local RPC = JRSRPCClient
local handlers = {}
local pending = {}
local sequence = 0
local TIMEOUT_MS = 10000

local function nextTicket()
    sequence = sequence + 1
    if sequence >= 2147483000 then sequence = 1 end
    return ('%d:%d'):format(GetGameTimer(), sequence)
end

function RPC.Register(name, callback)
    name = tostring(name or '')
    if name == '' or #name > 128 or type(callback) ~= 'function' then return false end
    handlers[name] = callback
    return true
end

function RPC.Unregister(name)
    handlers[tostring(name or '')] = nil
    return true
end

function RPC.CallServer(name, ...)
    name = tostring(name or '')
    if name == '' then return false, 'invalid_name' end
    local ticket = nextTicket()
    local p = promise.new()
    pending[ticket] = p
    TriggerServerEvent('jrs_core:rpc:serverRequest', ticket, name, { ... })
    SetTimeout(TIMEOUT_MS, function()
        if pending[ticket] then
            pending[ticket] = nil
            p:resolve({ ok = false, payload = 'timeout' })
        end
    end)
    local result = Citizen.Await(p)
    if not result or result.ok ~= true then return false, result and result.payload or 'timeout' end
    local values = type(result.payload) == 'table' and result.payload or { result.payload }
    return true, table.unpack(values)
end

RegisterNetEvent('jrs_core:rpc:serverResponse', function(ticket, ok, payload)
    ticket = tostring(ticket or '')
    local p = pending[ticket]
    if not p then return end
    pending[ticket] = nil
    p:resolve({ ok = ok == true, payload = payload })
end)

RegisterNetEvent('jrs_core:rpc:clientRequest', function(ticket, name, args)
    ticket, name = tostring(ticket or ''), tostring(name or '')
    local callback = handlers[name]
    if not callback then
        TriggerServerEvent('jrs_core:rpc:clientResponse', ticket, false, 'not_registered')
        return
    end
    CreateThread(function()
        local ok, a, b, c, d = pcall(callback, table.unpack(type(args) == 'table' and args or {}))
        TriggerServerEvent('jrs_core:rpc:clientResponse', ticket, ok, ok and { a, b, c, d } or tostring(a))
    end)
end)

exports('RegisterClientCallback', RPC.Register)
exports('UnregisterClientCallback', RPC.Unregister)
exports('TriggerServerCallback', RPC.CallServer)

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for ticket, p in pairs(pending) do
        p:resolve({ ok = false, payload = 'resource_stopped' })
    end
    pending = {}
end)
end

-- Source section: modules/notify/client.lua
do
-- ============================================================================
--  jrs_notify / client/notify.lua
--  jrs_core unified notifications - the single renderer for the whole server.
--
--  Every other resource reaches this file. Nothing else on the server is
--  allowed to own a notification NUI: jrs_core's CoreNotifications, jrs_ranch,
--  jrs_farming, jrs_inventory, jrs_lib and the job scripts all delegate here,
--  which is what makes one style apply everywhere without editing hundreds of
--  call sites.
--
--  Hard rule for everything below: an export must NEVER yield. Exports run on
--  the caller's thread, so a Wait() here would freeze the script that raised
--  the notification (the old jrs_notify did exactly that).
-- ============================================================================

local settings = Config.Notifications
local keywords = Config.NotificationKeywords or {}

JRSToast = JRSToast or {}

local function moduleMessage(payload)
    SendNUIMessage({ __jrsModule = 'notify', payload = payload })
end

local function JRSRegisterToastApi(name, fn)
    JRSToast[name] = fn
end

-- A fullscreen menu owned by another resource is open; toasts dock elsewhere
-- so they are not hidden behind it.
local menuOpen = false
local menuSources = {}

local function refreshMenuOpen()
    menuOpen = next(menuSources) ~= nil
    moduleMessage({ type = 'notify_menu_state', menuOpen = menuOpen })
end

function JRSNotifySetMenuOpen(state, sourceName)
    sourceName = tostring(sourceName or '')
    if sourceName == '' then sourceName = 'legacy' end
    if state == true then menuSources[sourceName] = true else menuSources[sourceName] = nil end
    refreshMenuOpen()
    return menuOpen
end

-- Resources that render toasts inside their own NUI while their panel is open
-- (see render). Keyed by resource so a crashed owner is cleared on stop.
local captureSources = {}

function JRSNotifySetCapture(state, sourceName)
    sourceName = tostring(sourceName or '')
    if sourceName == '' then return false end
    captureSources[sourceName] = (state == true) or nil
    return next(captureSources) ~= nil
end

AddEventHandler('onClientResourceStop', function(stopped)
    captureSources[stopped] = nil
end)

local function setMenuOpenFor(sourceName, state)
    sourceName = tostring(sourceName or '')
    if sourceName == '' then sourceName = 'legacy' end
    if state == true then menuSources[sourceName] = true else menuSources[sourceName] = nil end
    refreshMenuOpen()
    return menuOpen
end

-- ---------------------------------------------------------------------------
-- Source naming: jrs_metal_detector -> "Metal Detector", jrs-Radio -> "Radio".
-- ---------------------------------------------------------------------------
local PRETTY_OVERRIDES = {
    jrs_core = 'Core',
    jrs_notify = '',
    jrs_lib = '',
    jrs_npc_outfits = 'NPC Outfits',
    jrs_idcard = 'ID Card',
    jrs_mdt = 'MDT',
    ['jrs-Radio'] = 'Radio',
}

local TITLE_TRANSLATIONS = {
    ['safezone'] = { en = 'Safe Zone', ar = (JRS_AR.text_32aeb7f9f1e80255) },
    ['safe zone'] = { en = 'Safe Zone', ar = (JRS_AR.text_32aeb7f9f1e80255) },
    [(JRS_AR.text_32aeb7f9f1e80255)] = { en = 'Safe Zone', ar = (JRS_AR.text_32aeb7f9f1e80255) },
    [(JRS_AR.text_2bb450cc6eaacf6d)] = { en = 'Safe Zone', ar = (JRS_AR.text_32aeb7f9f1e80255) },

    ['police'] = { en = 'Police', ar = (JRS_AR.text_a58f6b438f1ae773) },
    [(JRS_AR.text_a58f6b438f1ae773)] = { en = 'Police', ar = (JRS_AR.text_a58f6b438f1ae773) },

    ['store'] = { en = 'Store', ar = (JRS_AR.text_4c5cf17eeee02265) },
    ['stores'] = { en = 'Store', ar = (JRS_AR.text_4c5cf17eeee02265) },
    [(JRS_AR.text_4c5cf17eeee02265)] = { en = 'Store', ar = (JRS_AR.text_4c5cf17eeee02265) },

    ['bank'] = { en = 'Bank', ar = (JRS_AR.text_dc4f36384ac36061) },
    ['banking'] = { en = 'Bank', ar = (JRS_AR.text_dc4f36384ac36061) },
    [(JRS_AR.text_dc4f36384ac36061)] = { en = 'Bank', ar = (JRS_AR.text_dc4f36384ac36061) },

    ['medical'] = { en = 'Medical', ar = (JRS_AR.text_15959c14e912b7b0) },
    ['doctors'] = { en = 'Medical', ar = (JRS_AR.text_15959c14e912b7b0) },
    ['downed'] = { en = 'Downed', ar = (JRS_AR.text_beece3667b57e587) },
    [(JRS_AR.text_15959c14e912b7b0)] = { en = 'Medical', ar = (JRS_AR.text_15959c14e912b7b0) },

    ['hunting'] = { en = 'Hunting', ar = (JRS_AR.text_e8219e97b916f07a) },
    [(JRS_AR.text_e8219e97b916f07a)] = { en = 'Hunting', ar = (JRS_AR.text_e8219e97b916f07a) },

    ['mining'] = { en = 'Mining', ar = (JRS_AR.text_9eb630cc3a0b4c9c) },
    [(JRS_AR.text_9eb630cc3a0b4c9c)] = { en = 'Mining', ar = (JRS_AR.text_9eb630cc3a0b4c9c) },

    ['lumberjack'] = { en = 'Lumberjack', ar = (JRS_AR.text_fc61c97e6ef6cb3c) },
    [(JRS_AR.text_fc61c97e6ef6cb3c)] = { en = 'Lumberjack', ar = (JRS_AR.text_fc61c97e6ef6cb3c) },

    ['farming'] = { en = 'Farming', ar = (JRS_AR.text_03f55c3574e84c03) },
    ['farming admin'] = { en = 'Farming Admin', ar = (JRS_AR.text_d5d081895fbf2b5a) },
    [(JRS_AR.text_03f55c3574e84c03)] = { en = 'Farming', ar = (JRS_AR.text_03f55c3574e84c03) },

    ['doors'] = { en = 'Doors', ar = (JRS_AR.text_0cbd1fd95aeca591) },
    ['doorlocks'] = { en = 'Doors', ar = (JRS_AR.text_0cbd1fd95aeca591) },
    [(JRS_AR.text_0cbd1fd95aeca591)] = { en = 'Doors', ar = (JRS_AR.text_0cbd1fd95aeca591) },

    ['weapon'] = { en = 'Weapons', ar = (JRS_AR.text_e868cce16b4b2643) },
    ['weapons'] = { en = 'Weapons', ar = (JRS_AR.text_e868cce16b4b2643) },
    [(JRS_AR.text_e868cce16b4b2643)] = { en = 'Weapons', ar = (JRS_AR.text_e868cce16b4b2643) },

    ['robbery network'] = { en = 'Robbery Network', ar = (JRS_AR.text_97dbdc4f1e161e40) },
    ['theftsystem'] = { en = 'Robbery Network', ar = (JRS_AR.text_97dbdc4f1e161e40) },
    ['theft'] = { en = 'Robberies', ar = (JRS_AR.text_28635e7471ee9e38) },
    [(JRS_AR.text_97dbdc4f1e161e40)] = { en = 'Robbery Network', ar = (JRS_AR.text_97dbdc4f1e161e40) },

    ['character'] = { en = 'Character', ar = (JRS_AR.text_5adabcb70c6962c8) },
    [(JRS_AR.text_5adabcb70c6962c8)] = { en = 'Character', ar = (JRS_AR.text_5adabcb70c6962c8) },

    ['delivery'] = { en = 'Delivery', ar = (JRS_AR.text_78415ee38368cdcd) },
    [(JRS_AR.text_78415ee38368cdcd)] = { en = 'Delivery', ar = (JRS_AR.text_78415ee38368cdcd) },

    ['mailbox'] = { en = 'Mailbox', ar = (JRS_AR.text_9f3f4f4e314b5748) },
    [(JRS_AR.text_9f3f4f4e314b5748)] = { en = 'Mailbox', ar = (JRS_AR.text_9f3f4f4e314b5748) },

    ['business'] = { en = 'Business', ar = (JRS_AR.text_14e097aedf9f6c5e) },
    [(JRS_AR.text_14e097aedf9f6c5e)] = { en = 'Business', ar = (JRS_AR.text_14e097aedf9f6c5e) },

    ['government'] = { en = 'Government', ar = (JRS_AR.text_51dd9fec69c56e20) },
    [(JRS_AR.text_51dd9fec69c56e20)] = { en = 'Government', ar = (JRS_AR.text_51dd9fec69c56e20) },

    ['stable'] = { en = 'Stable', ar = (JRS_AR.text_cc464520799f7480) },
    [(JRS_AR.text_cc464520799f7480)] = { en = 'Stable', ar = (JRS_AR.text_cc464520799f7480) },

    ['pets'] = { en = 'Pets', ar = (JRS_AR.text_88d13c0f4430281f) },
    [(JRS_AR.text_88d13c0f4430281f)] = { en = 'Pets', ar = (JRS_AR.text_88d13c0f4430281f) },

    ['radio'] = { en = 'Radio', ar = (JRS_AR.text_fdf04185fca568b3) },
    [(JRS_AR.text_fdf04185fca568b3)] = { en = 'Radio', ar = (JRS_AR.text_fdf04185fca568b3) },

    ['newspaper'] = { en = 'Newspaper', ar = (JRS_AR.text_10c013b7b1d79e49) },
    [(JRS_AR.text_10c013b7b1d79e49)] = { en = 'Newspaper', ar = (JRS_AR.text_10c013b7b1d79e49) },

    ['fast travel'] = { en = 'Fast Travel', ar = (JRS_AR.text_759529e1e9ab9388) },
    ['fasttravel'] = { en = 'Fast Travel', ar = (JRS_AR.text_759529e1e9ab9388) },
    [(JRS_AR.text_759529e1e9ab9388)] = { en = 'Fast Travel', ar = (JRS_AR.text_759529e1e9ab9388) },

    ['casino'] = { en = 'Casino', ar = (JRS_AR.text_e8bcad9b629b6cb3) },
    [(JRS_AR.text_e8bcad9b629b6cb3)] = { en = 'Casino', ar = (JRS_AR.text_e8bcad9b629b6cb3) },

    ['trash'] = { en = 'Trash Search', ar = (JRS_AR.text_8367fc58f1cbe93d) },
    [(JRS_AR.text_8367fc58f1cbe93d)] = { en = 'Trash Search', ar = (JRS_AR.text_8367fc58f1cbe93d) },

    ['tattoos'] = { en = 'Tattoos', ar = (JRS_AR.text_b0a9906140bd3ab6) },
    ['tattoo'] = { en = 'Tattoos', ar = (JRS_AR.text_b0a9906140bd3ab6) },
    [(JRS_AR.text_b0a9906140bd3ab6)] = { en = 'Tattoos', ar = (JRS_AR.text_b0a9906140bd3ab6) },

    ['barber'] = { en = 'Barber', ar = (JRS_AR.text_b6f16689f8524594) },
    [(JRS_AR.text_b6f16689f8524594)] = { en = 'Barber', ar = (JRS_AR.text_b6f16689f8524594) },

    ['clothing'] = { en = 'Clothing', ar = (JRS_AR.text_2750e358e0fe8737) },
    [(JRS_AR.text_2750e358e0fe8737)] = { en = 'Clothing', ar = (JRS_AR.text_2750e358e0fe8737) },

    ['inventory'] = { en = 'Inventory', ar = (JRS_AR.text_03b995a6a7b8e546) },
    [(JRS_AR.text_03b995a6a7b8e546)] = { en = 'Inventory', ar = (JRS_AR.text_03b995a6a7b8e546) },

    ['id card'] = { en = 'ID Card', ar = (JRS_AR.text_3b8dd90f476b7192) },
    ['idcard'] = { en = 'ID Card', ar = (JRS_AR.text_3b8dd90f476b7192) },
    [(JRS_AR.text_3b8dd90f476b7192)] = { en = 'ID Card', ar = (JRS_AR.text_3b8dd90f476b7192) },
    [(JRS_AR.text_078e2ffeb247a36a)] = { en = 'ID Card', ar = (JRS_AR.text_3b8dd90f476b7192) },

    ['herbs'] = { en = 'Herbs', ar = (JRS_AR.text_495e00f3ba1c22f3) },
    [(JRS_AR.text_495e00f3ba1c22f3)] = { en = 'Herbs', ar = (JRS_AR.text_495e00f3ba1c22f3) },

    ['animation'] = { en = 'Animations', ar = (JRS_AR.text_4435388c45af219c) },
    ['animations'] = { en = 'Animations', ar = (JRS_AR.text_4435388c45af219c) },
    [(JRS_AR.text_4435388c45af219c)] = { en = 'Animations', ar = (JRS_AR.text_4435388c45af219c) },

    ['bee'] = { en = 'Beekeeping', ar = (JRS_AR.text_2989050d78bc6b60) },
    ['beekeeping'] = { en = 'Beekeeping', ar = (JRS_AR.text_2989050d78bc6b60) },
    [(JRS_AR.text_2989050d78bc6b60)] = { en = 'Beekeeping', ar = (JRS_AR.text_2989050d78bc6b60) },

    ['crafting'] = { en = 'Crafting', ar = (JRS_AR.text_074dd2244bbb4370) },
    [(JRS_AR.text_074dd2244bbb4370)] = { en = 'Crafting', ar = (JRS_AR.text_074dd2244bbb4370) },

    ['train'] = { en = 'Train', ar = (JRS_AR.text_afa757026fb0e3f6) },
    [(JRS_AR.text_afa757026fb0e3f6)] = { en = 'Train', ar = (JRS_AR.text_afa757026fb0e3f6) },

    ['auction house'] = { en = 'Auction House', ar = (JRS_AR.text_60f6f31b84c66d11) },
    [(JRS_AR.text_a464eccc1e00da50)] = { en = 'Auction House', ar = (JRS_AR.text_60f6f31b84c66d11) },
    [(JRS_AR.text_60f6f31b84c66d11)] = { en = 'Auction House', ar = (JRS_AR.text_60f6f31b84c66d11) },

    ['boats'] = { en = 'Boats', ar = (JRS_AR.text_aa38bc8f55aba268) },
    ['boat'] = { en = 'Boats', ar = (JRS_AR.text_aa38bc8f55aba268) },
    [(JRS_AR.text_aa38bc8f55aba268)] = { en = 'Boats', ar = (JRS_AR.text_aa38bc8f55aba268) },

    ['fight'] = { en = 'Fight', ar = (JRS_AR.text_f9468140ac553a99) },
    [(JRS_AR.text_f9468140ac553a99)] = { en = 'Fight', ar = (JRS_AR.text_f9468140ac553a99) },

    ['moonshine'] = { en = 'Moonshine', ar = (JRS_AR.text_21662f4fa30bb2e1) },
    [(JRS_AR.text_21662f4fa30bb2e1)] = { en = 'Moonshine', ar = (JRS_AR.text_21662f4fa30bb2e1) },

    ['lootnpcs'] = { en = 'Looting', ar = (JRS_AR.text_3f373fa8e984cadd) },
    [(JRS_AR.text_3f373fa8e984cadd)] = { en = 'Looting', ar = (JRS_AR.text_3f373fa8e984cadd) },

    ['freecam'] = { en = 'FreeCam', ar = (JRS_AR.text_fc60a0bb33a17981) },
    [(JRS_AR.text_fc60a0bb33a17981)] = { en = 'FreeCam', ar = (JRS_AR.text_fc60a0bb33a17981) },

    ['hookah'] = { en = 'Hookah', ar = (JRS_AR.text_616bbf5d79943401) },
    [(JRS_AR.text_616bbf5d79943401)] = { en = 'Hookah', ar = (JRS_AR.text_616bbf5d79943401) },

    ['housing'] = { en = 'Housing', ar = (JRS_AR.text_593e80d87829090a) },
    [(JRS_AR.text_593e80d87829090a)] = { en = 'Housing', ar = (JRS_AR.text_593e80d87829090a) },

    ['mdt'] = { en = 'MDT', ar = (JRS_AR.text_f512ffad58e178b3) },
    [(JRS_AR.text_f512ffad58e178b3)] = { en = 'MDT', ar = (JRS_AR.text_f512ffad58e178b3) },

    ['admin'] = { en = 'Admin', ar = (JRS_AR.text_d51aeb6fb93e91af) },
    ['scriptadmin'] = { en = 'Script Admin', ar = (JRS_AR.text_fbed06e602f3b5d9) },
    ['spooner'] = { en = 'Spooner', ar = (JRS_AR.text_1cf6ba4484552952) },
    [(JRS_AR.text_d51aeb6fb93e91af)] = { en = 'Admin', ar = (JRS_AR.text_d51aeb6fb93e91af) },

    ['core'] = { en = 'System', ar = (JRS_AR.text_df8d4a3bd114e41e) },
    [(JRS_AR.text_df8d4a3bd114e41e)] = { en = 'System', ar = (JRS_AR.text_df8d4a3bd114e41e) },

    ['metabolism'] = { en = 'Metabolism', ar = (JRS_AR.text_d401b2fec9b72674) },
    [(JRS_AR.text_d401b2fec9b72674)] = { en = 'Metabolism', ar = (JRS_AR.text_d401b2fec9b72674) },
    ['jrs_metabolism'] = { en = 'Metabolism', ar = (JRS_AR.text_d401b2fec9b72674) },

    ['poison'] = { en = 'Poison', ar = (JRS_AR.text_b29c9ef71e69ce07) },
    [(JRS_AR.text_b29c9ef71e69ce07)] = { en = 'Poison', ar = (JRS_AR.text_b29c9ef71e69ce07) },

    ['hunger'] = { en = 'Hunger', ar = (JRS_AR.text_6e6b22c8245f0e86) },
    [(JRS_AR.text_6e6b22c8245f0e86)] = { en = 'Hunger', ar = (JRS_AR.text_6e6b22c8245f0e86) },

    ['thirst'] = { en = 'Thirst', ar = (JRS_AR.text_c80d13d1f399a60f) },
    [(JRS_AR.text_c80d13d1f399a60f)] = { en = 'Thirst', ar = (JRS_AR.text_c80d13d1f399a60f) },

    ['stress'] = { en = 'Stress', ar = (JRS_AR.text_4168fc725a9306d7) },
    [(JRS_AR.text_4168fc725a9306d7)] = { en = 'Stress', ar = (JRS_AR.text_4168fc725a9306d7) },

    ['temperature'] = { en = 'Temperature', ar = (JRS_AR.text_e0c930135c9f74e0) },
    [(JRS_AR.text_e0c930135c9f74e0)] = { en = 'Temperature', ar = (JRS_AR.text_e0c930135c9f74e0) },

    ['drunk'] = { en = 'Drunk', ar = (JRS_AR.text_73cfee583ddcf18c) },
    [(JRS_AR.text_73cfee583ddcf18c)] = { en = 'Drunk', ar = (JRS_AR.text_73cfee583ddcf18c) },

    ['cleanliness'] = { en = 'Cleanliness', ar = (JRS_AR.text_db9bf6eb6002bf2c) },
    [(JRS_AR.text_db9bf6eb6002bf2c)] = { en = 'Cleanliness', ar = (JRS_AR.text_db9bf6eb6002bf2c) },

    ['bathing'] = { en = 'Bathing', ar = (JRS_AR.text_07c9fb87e20eb8d8) },
    [(JRS_AR.text_07c9fb87e20eb8d8)] = { en = 'Bathing', ar = (JRS_AR.text_07c9fb87e20eb8d8) },
    ['jrs_bathing'] = { en = 'Bathing', ar = (JRS_AR.text_07c9fb87e20eb8d8) },

    ['urine'] = { en = 'Restroom', ar = (JRS_AR.text_6f6c3c22b23217ee) },
    [(JRS_AR.text_6f6c3c22b23217ee)] = { en = 'Restroom', ar = (JRS_AR.text_6f6c3c22b23217ee) },

    ['chicha'] = { en = 'Hookah', ar = (JRS_AR.text_616bbf5d79943401) },
    ['jrs_chicha'] = { en = 'Hookah', ar = (JRS_AR.text_616bbf5d79943401) },

    ['ranch'] = { en = 'Ranch', ar = (JRS_AR.text_d9aa7ed89cfa52b8) },
    [(JRS_AR.text_d9aa7ed89cfa52b8)] = { en = 'Ranch', ar = (JRS_AR.text_d9aa7ed89cfa52b8) },
    ['jrs_ranch'] = { en = 'Ranch', ar = (JRS_AR.text_d9aa7ed89cfa52b8) },

    ['horses'] = { en = 'Horses', ar = (JRS_AR.text_c212fc5734c2d800) },
    [(JRS_AR.text_c212fc5734c2d800)] = { en = 'Horses', ar = (JRS_AR.text_c212fc5734c2d800) },

    ['canon'] = { en = 'Cannon', ar = (JRS_AR.text_14d03e701647122a) },
    [(JRS_AR.text_14d03e701647122a)] = { en = 'Cannon', ar = (JRS_AR.text_14d03e701647122a) },
    ['jrs_canon'] = { en = 'Cannon', ar = (JRS_AR.text_14d03e701647122a) },

    ['guarma'] = { en = 'Guarma', ar = (JRS_AR.text_796ab7835797e8cb) },
    [(JRS_AR.text_796ab7835797e8cb)] = { en = 'Guarma', ar = (JRS_AR.text_796ab7835797e8cb) },
    ['jrs_guarma'] = { en = 'Guarma', ar = (JRS_AR.text_796ab7835797e8cb) },

    ['cinema'] = { en = 'Cinema', ar = (JRS_AR.text_5c8aaabf59092056) },
    [(JRS_AR.text_5c8aaabf59092056)] = { en = 'Cinema', ar = (JRS_AR.text_5c8aaabf59092056) },
    ['jrs_cinema'] = { en = 'Cinema', ar = (JRS_AR.text_5c8aaabf59092056) },

    ['organizations'] = { en = 'Organizations', ar = (JRS_AR.text_88798f41f684490d) },
    [(JRS_AR.text_88798f41f684490d)] = { en = 'Organizations', ar = (JRS_AR.text_88798f41f684490d) },
    ['jrs_organizations'] = { en = 'Organizations', ar = (JRS_AR.text_88798f41f684490d) },

    ['family'] = { en = 'Family', ar = (JRS_AR.text_5154289e59e36b07) },
    [(JRS_AR.text_5154289e59e36b07)] = { en = 'Family', ar = (JRS_AR.text_5154289e59e36b07) },

    ['backpack'] = { en = 'Backpack', ar = (JRS_AR.text_1ef718614f3d5dcf) },
    [(JRS_AR.text_1ef718614f3d5dcf)] = { en = 'Backpack', ar = (JRS_AR.text_1ef718614f3d5dcf) },

    ['camera'] = { en = 'Camera', ar = (JRS_AR.text_70c13b103a911078) },
    [(JRS_AR.text_70c13b103a911078)] = { en = 'Camera', ar = (JRS_AR.text_70c13b103a911078) },

    ['city'] = { en = 'Town', ar = (JRS_AR.text_709b02e868184b78) },
    [(JRS_AR.text_709b02e868184b78)] = { en = 'Town', ar = (JRS_AR.text_709b02e868184b78) },

    ['microphone'] = { en = 'Microphone', ar = (JRS_AR.text_6378daca517c4278) },
    [(JRS_AR.text_6378daca517c4278)] = { en = 'Microphone', ar = (JRS_AR.text_6378daca517c4278) },

    ['minigames'] = { en = 'Minigames', ar = (JRS_AR.text_cbb21bf96feb843e) },
    [(JRS_AR.text_cbb21bf96feb843e)] = { en = 'Minigames', ar = (JRS_AR.text_cbb21bf96feb843e) },

    ['pausemenu'] = { en = 'Menu', ar = (JRS_AR.text_6c197eab03400df2) },
    [(JRS_AR.text_6c197eab03400df2)] = { en = 'Menu', ar = (JRS_AR.text_6c197eab03400df2) },

    ['rcboat'] = { en = 'RC Boat', ar = (JRS_AR.text_48965628637e6d34) },
    [(JRS_AR.text_48965628637e6d34)] = { en = 'RC Boat', ar = (JRS_AR.text_48965628637e6d34) },

    ['chat'] = { en = 'Chat', ar = (JRS_AR.text_682a60365e5bf1bd) },
    [(JRS_AR.text_682a60365e5bf1bd)] = { en = 'Chat', ar = (JRS_AR.text_682a60365e5bf1bd) },

    ['alert'] = { en = 'Alert', ar = (JRS_AR.text_52120e0fe560e3a1) },
    [(JRS_AR.text_52120e0fe560e3a1)] = { en = 'Alert', ar = (JRS_AR.text_52120e0fe560e3a1) },

    ['eagle eye'] = { en = 'Eagle Eye', ar = (JRS_AR.text_553a14f16afe5b28) },
    [(JRS_AR.text_553a14f16afe5b28)] = { en = 'Eagle Eye', ar = (JRS_AR.text_553a14f16afe5b28) },
    ['eagleeye'] = { en = 'Eagle Eye', ar = (JRS_AR.text_553a14f16afe5b28) },

    ['bounty'] = { en = 'Bounty Hunter', ar = (JRS_AR.text_4feaaff0946e5e6c) },
    ['bounty hunter'] = { en = 'Bounty Hunter', ar = (JRS_AR.text_4feaaff0946e5e6c) },
    ['bountyhunter'] = { en = 'Bounty Hunter', ar = (JRS_AR.text_4feaaff0946e5e6c) },
    ['bounty_hunter'] = { en = 'Bounty Hunter', ar = (JRS_AR.text_4feaaff0946e5e6c) },
    [(JRS_AR.text_27b0f459b4cdb8c2)] = { en = 'Bounty Hunter', ar = (JRS_AR.text_4feaaff0946e5e6c) },
    [(JRS_AR.text_e25deb33f7e8f8d3)] = { en = 'Bounty Hunter', ar = (JRS_AR.text_4feaaff0946e5e6c) },
    [(JRS_AR.text_4feaaff0946e5e6c)] = { en = 'Bounty Hunter', ar = (JRS_AR.text_4feaaff0946e5e6c) },
    ['jrs_bounty'] = { en = 'Bounty Hunter', ar = (JRS_AR.text_4feaaff0946e5e6c) },

    ['fishing'] = { en = 'Fishing', ar = (JRS_AR.text_ee3909784a043dfc) },
    [(JRS_AR.text_ee3909784a043dfc)] = { en = 'Fishing', ar = (JRS_AR.text_ee3909784a043dfc) },
    ['jrs_fishing'] = { en = 'Fishing', ar = (JRS_AR.text_ee3909784a043dfc) },

    ['freelance'] = { en = 'Freelance', ar = (JRS_AR.text_8f5f2666b500fe07) },
    [(JRS_AR.text_8f5f2666b500fe07)] = { en = 'Freelance', ar = (JRS_AR.text_8f5f2666b500fe07) },
    ['jrs_freelance'] = { en = 'Freelance', ar = (JRS_AR.text_8f5f2666b500fe07) },

    ['multijob'] = { en = 'Jobs', ar = (JRS_AR.text_1d875094a1919dc1) },
    [(JRS_AR.text_1d875094a1919dc1)] = { en = 'Jobs', ar = (JRS_AR.text_1d875094a1919dc1) },
    ['jrs_multijob'] = { en = 'Jobs', ar = (JRS_AR.text_1d875094a1919dc1) },

    ['stashes'] = { en = 'Stashes', ar = (JRS_AR.text_548ab48f91b14460) },
    [(JRS_AR.text_548ab48f91b14460)] = { en = 'Stashes', ar = (JRS_AR.text_548ab48f91b14460) },
    ['jrs_stashes'] = { en = 'Stashes', ar = (JRS_AR.text_548ab48f91b14460) },

    ['truck'] = { en = 'Wagon Delivery', ar = (JRS_AR.text_7f63e1469689419e) },
    [(JRS_AR.text_7f63e1469689419e)] = { en = 'Wagon Delivery', ar = (JRS_AR.text_7f63e1469689419e) },
    ['jrs_truck'] = { en = 'Wagon Delivery', ar = (JRS_AR.text_7f63e1469689419e) },

    ['key'] = { en = 'Keys', ar = (JRS_AR.text_47bb7d9249ccc1c6) },
    [(JRS_AR.text_47bb7d9249ccc1c6)] = { en = 'Keys', ar = (JRS_AR.text_47bb7d9249ccc1c6) },
    ['jrs_key'] = { en = 'Keys', ar = (JRS_AR.text_47bb7d9249ccc1c6) },

    ['armour'] = { en = 'Armour', ar = (JRS_AR.text_49ce54124ed09885) },
    [(JRS_AR.text_49ce54124ed09885)] = { en = 'Armour', ar = (JRS_AR.text_49ce54124ed09885) },
    ['jrs_armour'] = { en = 'Armour', ar = (JRS_AR.text_49ce54124ed09885) },

    ['npc outfits'] = { en = 'NPC Outfits', ar = (JRS_AR.text_e8df38fc8282f1e0) },
    [(JRS_AR.text_e8df38fc8282f1e0)] = { en = 'NPC Outfits', ar = (JRS_AR.text_e8df38fc8282f1e0) },
    ['jrs_npc_outfits'] = { en = 'NPC Outfits', ar = (JRS_AR.text_e8df38fc8282f1e0) },

    ['ability card'] = { en = 'Ability Cards', ar = (JRS_AR.text_2eabba1cb15597a3) },
    [(JRS_AR.text_2eabba1cb15597a3)] = { en = 'Ability Cards', ar = (JRS_AR.text_2eabba1cb15597a3) },
    ['jrs_ability_card'] = { en = 'Ability Cards', ar = (JRS_AR.text_2eabba1cb15597a3) },

    ['announce'] = { en = 'Announcement', ar = (JRS_AR.text_abde2c2f65798a3e) },
    [(JRS_AR.text_abde2c2f65798a3e)] = { en = 'Announcement', ar = (JRS_AR.text_abde2c2f65798a3e) },
    ['jrs_announce'] = { en = 'Announcement', ar = (JRS_AR.text_abde2c2f65798a3e) },

    ['loadingscreen'] = { en = 'Loading', ar = (JRS_AR.text_12c29258da43bc06) },
    [(JRS_AR.text_12c29258da43bc06)] = { en = 'Loading', ar = (JRS_AR.text_12c29258da43bc06) },
    ['jrs_loadingscreen'] = { en = 'Loading', ar = (JRS_AR.text_12c29258da43bc06) },

    ['church bells'] = { en = 'Church Bells', ar = (JRS_AR.text_bf066e37d4f5e58a) },
    [(JRS_AR.text_bf066e37d4f5e58a)] = { en = 'Church Bells', ar = (JRS_AR.text_bf066e37d4f5e58a) },
    ['jrs_church_bells'] = { en = 'Church Bells', ar = (JRS_AR.text_bf066e37d4f5e58a) },

    ['killcam'] = { en = 'Killcam', ar = (JRS_AR.text_80eb3f3ac047fd8f) },
    [(JRS_AR.text_80eb3f3ac047fd8f)] = { en = 'Killcam', ar = (JRS_AR.text_80eb3f3ac047fd8f) },
    ['jrs_killcam'] = { en = 'Killcam', ar = (JRS_AR.text_80eb3f3ac047fd8f) },

    ['prop items'] = { en = 'Props', ar = (JRS_AR.text_d0450cacaec21793) },
    [(JRS_AR.text_d0450cacaec21793)] = { en = 'Props', ar = (JRS_AR.text_d0450cacaec21793) },
    ['rl_prop_items'] = { en = 'Props', ar = (JRS_AR.text_d0450cacaec21793) },

    ['herbs'] = { en = 'Herbalism', ar = (JRS_AR.text_495e00f3ba1c22f3) },
    ['herbalism'] = { en = 'Herbalism', ar = (JRS_AR.text_495e00f3ba1c22f3) },
    [(JRS_AR.text_495e00f3ba1c22f3)] = { en = 'Herbalism', ar = (JRS_AR.text_495e00f3ba1c22f3) },
    ['chimneysweep'] = { en = 'Chimney Sweep', ar = (JRS_AR.text_abb47213d60be438) },
    [(JRS_AR.text_abb47213d60be438)] = { en = 'Chimney Sweep', ar = (JRS_AR.text_abb47213d60be438) },
    ['metal detector'] = { en = 'Metal Detector', ar = (JRS_AR.text_efdee14b3f5e4494) },
    ['metal_detector'] = { en = 'Metal Detector', ar = (JRS_AR.text_efdee14b3f5e4494) },
    [(JRS_AR.text_efdee14b3f5e4494)] = { en = 'Metal Detector', ar = (JRS_AR.text_efdee14b3f5e4494) },
    ['business'] = { en = 'Business', ar = (JRS_AR.text_4821760bec9ec118) },
    [(JRS_AR.text_4821760bec9ec118)] = { en = 'Business', ar = (JRS_AR.text_4821760bec9ec118) },
    ['crafting'] = { en = 'Crafting', ar = (JRS_AR.text_694141484fd0c50b) },
    [(JRS_AR.text_694141484fd0c50b)] = { en = 'Crafting', ar = (JRS_AR.text_694141484fd0c50b) },
    ['blacksmith'] = { en = 'Blacksmith', ar = (JRS_AR.text_eb60df0fbf181495) },
    [(JRS_AR.text_eb60df0fbf181495)] = { en = 'Blacksmith', ar = (JRS_AR.text_eb60df0fbf181495) },
    ['beekeeping'] = { en = 'Beekeeping', ar = (JRS_AR.text_2989050d78bc6b60) },
    [(JRS_AR.text_2989050d78bc6b60)] = { en = 'Beekeeping', ar = (JRS_AR.text_2989050d78bc6b60) },
}

local function localizeTitle(title, source)
    local lang = (type(JrsLang) == 'table' and type(JrsLang.Current) == 'function' and JrsLang.Current()) or 'en'
    local clean = tostring(title or ''):gsub('^%s+', ''):gsub('%s+$', '')

    -- Strip server brand prefix if present (e.g. "jrs_core | Metabolism" -> "Metabolism")
    local brand = tostring(settings.Brand or 'jrs_core')
    if brand ~= '' then
        clean = clean:gsub('^' .. brand:gsub('[%-%^%$%(%)%%%.%[%]%*%+%?]', '%%%1') .. '%s*|%s*', '')
    end
    clean = clean:gsub('^[Rr][Ee][Dd]%s*[Ee][Mm][Pp][Ii][Rr][Ee]%s*|%s*', '')

    if clean == '' and source then
        clean = tostring(source):gsub('^[Jj][Rr][Ss][_%-]', ''):gsub('[_%-]+', ' ')
    end
    if clean == '' then return '' end

    local key = string.lower(clean)
    if TITLE_TRANSLATIONS[key] and TITLE_TRANSLATIONS[key][lang] then
        return TITLE_TRANSLATIONS[key][lang]
    end
    if TITLE_TRANSLATIONS[clean] and TITLE_TRANSLATIONS[clean][lang] then
        return TITLE_TRANSLATIONS[clean][lang]
    end

    local stripped = key:gsub('^jrs_', ''):gsub('^jrs%-', '')
    if TITLE_TRANSLATIONS[stripped] and TITLE_TRANSLATIONS[stripped][lang] then
        return TITLE_TRANSLATIONS[stripped][lang]
    end

    return clean
end

local function prettyName(resource)
    resource = tostring(resource or '')
    if resource == '' then return '' end

    local override = PRETTY_OVERRIDES[resource]
    if override ~= nil then return override end

    return localizeTitle('', resource)
end

-- Build the title line. A caller that already branded its own title keeps it;
-- otherwise the brand (plus the calling resource) is stamped on.
local function buildTitle(explicitTitle, source)
    local brand = tostring(settings.Brand or '')
    local rawText = explicitTitle ~= nil and tostring(explicitTitle) or ''
    local text = ''

    if rawText ~= '' then
        text = localizeTitle(rawText, source)
    end

    if brand == '' then
        if text ~= '' then return text end
        return nil
    end

    if text ~= '' then
        -- Never brand twice: "jrs_core | jrs_core | Mining".
        if text:upper():find(brand:upper(), 1, true) then return text end
        return brand .. ' | ' .. text
    end

    if settings.ShowSource == false then return brand end

    local name = localizeTitle('', source)
    if name == '' then name = prettyName(source) end
    if name == '' then return brand end
    return brand .. ' | ' .. name
end

-- ---------------------------------------------------------------------------
-- Type inference. Callers that pass a type keep it; the rest are classified
-- from their wording so the right icon and sound are chosen automatically.
-- ---------------------------------------------------------------------------
local VALID_TYPES = { info = true, success = true, error = true, warning = true, reward = true }

local function matchesAny(haystack, list)
    if type(list) ~= 'table' then return false end
    for i = 1, #list do
        if haystack:find(tostring(list[i]), 1, true) then return true end
    end
    return false
end

local function inferType(text, requested)
    local wanted = string.lower(tostring(requested or ''))
    if VALID_TYPES[wanted] then return wanted end

    -- Common aliases used across the older scripts.
    if wanted == 'fail' or wanted == 'danger' or wanted == 'red' then return 'error' end
    if wanted == 'ok' or wanted == 'green' then return 'success' end
    if wanted == 'money' or wanted == 'gold' or wanted == 'cash' then return 'reward' end
    if wanted == 'warn' then return 'warning' end

    local value = string.lower(tostring(text or ''))
    if matchesAny(value, keywords.error) then return 'error' end
    if matchesAny(value, keywords.reward) then return 'reward' end
    if matchesAny(value, keywords.success) then return 'success' end
    if matchesAny(value, keywords.warning) then return 'warning' end
    return 'info'
end

local function clampDuration(duration)
    local ms = tonumber(duration) or tonumber(settings.DefaultDuration) or 4500
    -- A few old call sites pass seconds. Anything under 100 is not a duration
    -- in milliseconds, so read it as seconds instead of flashing the toast.
    if ms > 0 and ms < 100 then ms = ms * 1000 end
    local minimum = tonumber(settings.MinimumDuration) or 1200
    local maximum = tonumber(settings.MaximumDuration) or 30000
    if ms < minimum then ms = minimum end
    if ms > maximum then ms = maximum end
    return math.floor(ms)
end

local function soundFor(kind)
    local sound = settings.Sound
    if not sound or sound.Enabled == false then return nil end
    local files = sound.Files or {}
    local file = files[kind]
    if file == false then return false end
    return file
end

local function itemImage(icon)
    local pattern = settings.ItemImagePath
    if not pattern or pattern == '' then return nil end
    local name = tostring(icon or '')
    if name == '' then return nil end
    -- Only plain item names; never let a caller inject a path.
    if name:find('[^%w_%-]') then return nil end
    return string.format(pattern, string.lower(name))
end

local recentLuaNotifications = {}

local function isLuaDuplicate(text, title, kind)
    local now = GetGameTimer()
    for k, at in pairs(recentLuaNotifications) do
        if (now - at) > 3500 then recentLuaNotifications[k] = nil end
    end
    local clean = tostring(text or ''):gsub('^%s*(.-)%s*$', '%1'):gsub((JRS_AR.text_6231bdee476f7097), ''):gsub('%s+', ' ')
    local key = string.format('%s|%s|%s', clean, tostring(title or ''), tostring(kind or ''))
    if recentLuaNotifications[key] and (now - recentLuaNotifications[key] < 2000) then
        return true
    end
    recentLuaNotifications[key] = now
    return false
end

-- ---------------------------------------------------------------------------
-- The one place a notification is rendered.
-- ---------------------------------------------------------------------------
local function render(payload)
    if settings.Enabled == false then return false end

    local text = payload.text
    if text == nil or tostring(text) == '' then return false end
    if type(text) == 'string' and type(_U) == 'function' then
        text = _U(text)
    end

    local lang = (type(JrsLang) == 'table' and type(JrsLang.Current) == 'function' and JrsLang.Current()) or 'en'
    if lang == 'ar' and type(text) == 'string' then
        local amt, rawJob = text:match('^%+(%d+)%s+(.-)%s+[Xx][Pp]$')
        if amt then
            rawJob = rawJob:gsub('^%s+', ''):gsub('%s+$', '')
            if rawJob ~= '' then
                local arJob = localizeTitle(rawJob)
                if arJob and arJob ~= '' and arJob:lower() ~= rawJob:lower() then
                    text = ((JRS_AR.text_854b4d55f642fd77)):format(amt, arJob)
                else
                    text = ((JRS_AR.text_854b4d55f642fd77)):format(amt, rawJob)
                end
            else
                text = ((JRS_AR.text_70f0304551015307)):format(amt)
            end
        else
            local singleAmt = text:match('^%+(%d+)%s+[Xx][Pp]$')
            if singleAmt then
                text = ((JRS_AR.text_70f0304551015307)):format(singleAmt)
            end
        end
    end

    local titlePayload = payload.title
    if type(titlePayload) == 'string' and titlePayload ~= '' and type(_U) == 'function' then
        titlePayload = _U(titlePayload)
    end

    local kind = inferType(text, payload.notifyType)
    if payload.noDedupe ~= true and isLuaDuplicate(text, titlePayload, kind) then
        return true
    end
    local sound = payload.sound
    if sound == nil then sound = soundFor(kind) end

    local position = payload.position
    if position == nil or tostring(position) == '' then
        position = menuOpen and tostring(settings.MenuOpenPosition or 'top-right')
            or tostring(settings.ClosedPosition or 'top-right')
    end

    local message = {
        type = 'show_notification',
        text = tostring(text),
        title = buildTitle(titlePayload, payload.source),
        notifyType = kind,
        duration = clampDuration(payload.duration),
        position = position,
        image = payload.image,
        sound = sound,
        soundVolume = settings.Sound and tonumber(settings.Sound.Volume) or 0.22,
        soundGap = settings.Sound and tonumber(settings.Sound.MinimumGapMs) or 180,
        noDedupe = payload.noDedupe == true or nil,
    }

    -- Every resource's NUI is its own browser layer and CSS z-index cannot cross
    -- layers, so a panel from a resource started after jrs_core (jrs_admin) is
    -- drawn OVER these toasts. While such a panel has claimed capture, it draws
    -- the toast inside its own layer; this page still plays the sound.
    if next(captureSources) ~= nil then
        TriggerEvent('jrs_core:notify:captured', message)
        message.soundOnly = true
    end

    moduleMessage(message)

    return true
end

-- Exposed to the rest of this resource (server bridge, legacy shims).
function JRSNotifyRender(payload)
    return render(payload or {})
end

-- ---------------------------------------------------------------------------
-- Primary API
-- ---------------------------------------------------------------------------

--- Notify(text, notifyType, duration, title)
--- The call every jrs_core script should use. Returns true when the toast was
--- rendered, false when notifications are off - callers may then fall back.
JRSRegisterToastApi('Notify', function(text, notifyType, duration, title)
    return render({
        text = text,
        notifyType = notifyType,
        duration = duration,
        title = title,
        source = GetInvokingResource(),
    })
end)

--- Show(payload) - full control:
--- { text, title, type, duration, position, image, sound, noDedupe }
JRSRegisterToastApi('Show', function(payload)
    if type(payload) ~= 'table' then return false end
    return render({
        text = payload.text or payload.message,
        title = payload.title,
        notifyType = payload.type or payload.notifyType,
        duration = payload.duration,
        position = payload.position,
        image = payload.image,
        sound = payload.sound,
        noDedupe = payload.noDedupe,
        source = payload.source or GetInvokingResource(),
    })
end)

--- Convenience wrappers so call sites read clearly.
local function typed(kind)
    return function(text, duration, title)
        return render({
            text = text,
            notifyType = kind,
            duration = duration,
            title = title,
            source = GetInvokingResource(),
        })
    end
end

JRSRegisterToastApi('Info', typed('info'))
JRSRegisterToastApi('Success', typed('success'))
JRSRegisterToastApi('Error', typed('error'))
JRSRegisterToastApi('Warning', typed('warning'))
JRSRegisterToastApi('Reward', typed('reward'))

--- A resource with a fullscreen NUI calls this so toasts move out of its way.
JRSRegisterToastApi('SetMenuOpen', function(state, sourceName)
    local caller = sourceName
    if caller == nil and type(GetInvokingResource) == 'function' then
        local ok, value = pcall(GetInvokingResource)
        if ok then caller = value end
    end
    return setMenuOpenFor(caller, state)
end)

JRSRegisterToastApi('IsEnabled', function()
    return settings.Enabled ~= false
end)

JRSRegisterToastApi('Clear', function()
    moduleMessage({ type = 'clear_notifications' })
end)

-- ---------------------------------------------------------------------------
-- Legacy API. These signatures are still used by jrs_inventory, jrs_alert,
-- jrs_lib and a few jobs; they now render as the same unified toast instead of
-- the old bespoke NUI or a raw RDR2 native.
-- ---------------------------------------------------------------------------

--- DisplayLeftNotification(title, subtext, icon, duration)
JRSRegisterToastApi('DisplayLeftNotification', function(title, subtext, icon, duration)
    local source = GetInvokingResource()
    local hasSub = subtext ~= nil and tostring(subtext) ~= ''
    return render({
        text = hasSub and subtext or title,
        title = hasSub and title or nil,
        duration = duration,
        image = itemImage(icon),
        source = source,
    })
end)

--- DisplayNotification(text, duration) - was a bottom tip native.
JRSRegisterToastApi('DisplayNotification', function(text, duration)
    return render({ text = text, duration = duration, source = GetInvokingResource() })
end)

--- DisplayLocationNotification(text, location, duration) - location is a header.
JRSRegisterToastApi('DisplayLocationNotification', function(text, location, duration)
    return render({
        text = text,
        title = location,
        duration = duration,
        source = GetInvokingResource(),
    })
end)

--- ShowAdvancedRightNotification(text, dict, icon, text_color, duration)
--- The texture dictionary and colour are game-native concepts with no meaning
--- in the shared toast; the message and its duration are what carry over.
JRSRegisterToastApi('ShowAdvancedRightNotification', function(text, dict, icon, text_color, duration)
    return render({
        text = text,
        duration = duration,
        notifyType = 'reward',
        image = itemImage(icon),
        source = GetInvokingResource(),
    })
end)

-- ---------------------------------------------------------------------------
-- Net events. Server code and older scripts trigger these instead of calling
-- an export; they all land on the same renderer.
-- ---------------------------------------------------------------------------

local function legacyEvent(title, subtext, icon, duration)
    local hasSub = subtext ~= nil and tostring(subtext) ~= ''
    render({
        text = hasSub and subtext or title,
        title = hasSub and title or nil,
        duration = duration,
        image = itemImage(icon),
    })
end

RegisterNetEvent('jrs_notify:notify', legacyEvent)

-- 'jrs_core:notify' / 'jrs_core:Notify' were triggered by jrs_core (starter origin) and
-- jrs_stores (gunsmith job, store rename) but nothing listened, so those messages were
-- silently lost. Accepts (text, duration), (text, type, duration) and
-- (title, text, icon, duration).
local knownToastTypes = { info = true, success = true, error = true, warning = true }
local function coreNotifyEvent(a, b, c, d)
    if a == nil then return end
    if b == nil or type(b) == 'number' then
        return render({ text = tostring(a), duration = b })
    end
    if type(b) == 'string' and knownToastTypes[b:lower()] then
        return render({ text = tostring(a), notifyType = b:lower(), duration = tonumber(c) })
    end
    return legacyEvent(a, b, c, d)
end
RegisterNetEvent('jrs_core:notify', coreNotifyEvent)
RegisterNetEvent('jrs_core:Notify', coreNotifyEvent)

RegisterNetEvent('jrs_notify:show', function(payload)
    if type(payload) ~= 'table' then return end
    render({
        text = payload.text or payload.message,
        title = payload.title,
        notifyType = payload.type or payload.notifyType,
        duration = payload.duration,
        position = payload.position,
        image = payload.image,
        source = payload.source,
    })
end)

RegisterNetEvent('jrs_notify:setMenuOpen', function(state, sourceName)
    setMenuOpenFor(sourceName or 'net', state)
end)

AddEventHandler('onClientResourceStop', function(stopped)
    if menuSources[stopped] then
        menuSources[stopped] = nil
        refreshMenuOpen()
    end
end)

-- ---------------------------------------------------------------------------
-- Layout settings handshake. A SendNUIMessage sent before the page has run its
-- script is dropped, so the page asks for the settings itself once it is ready
-- rather than us guessing at a delay.
-- ---------------------------------------------------------------------------
local function pushSettings()
    local s = (Config and Config.Notifications) or settings or {}
    moduleMessage({
        type = 'notify_settings',
        maxVisible = tonumber(s.MaxVisible) or 4,
        defaultPosition = tostring(s.ClosedPosition or 'top-right'),
        menuOpenPosition = tostring(s.MenuOpenPosition or 'top-right'),
    })
    moduleMessage({ type = 'notify_menu_state', menuOpen = menuOpen })
end

RegisterNUICallback('ready', function(_, cb)
    pushSettings()
    cb('ok')
end)

-- Belt and braces: if the callback never lands (page reloaded by a NUI restart,
-- for instance) the settings are pushed anyway shortly after start.
CreateThread(function()
    Wait(2000)
    pushSettings()
end)
end

-- Source section: modules/input/client.lua
do

local activeRequest = nil
local UI_OWNER = 'jrs_core:input'

local function moduleMessage(payload)
    SendNUIMessage({ __jrsModule = 'input', payload = payload })
end

local function hideAll()
    moduleMessage({ type = 'open_inputs', status = false })
    moduleMessage({ type = 'open_answer', status = false })
    if JRSUI then JRSUI.Release(UI_OWNER) else SetNuiFocus(false, false) end
end

local function validateInput(value, options)
    options = type(options) == 'table' and options or {}
    local text = tostring(value or '')

    local maxLength = tonumber(options.maxLength)
    if maxLength and #text > maxLength then
        return false, ('Maximum length is %d characters.'):format(maxLength)
    end
    local minLength = tonumber(options.minLength)
    if minLength and #text < minLength then
        return false, ('Minimum length is %d characters.'):format(minLength)
    end

    if options.type == 'number' or options.number == true then
        local number = tonumber(text)
        if number == nil then return false, 'A valid number is required.' end
        local min = tonumber(options.min)
        local max = tonumber(options.max)
        if min and number < min then return false, ('Minimum value is %s.'):format(min) end
        if max and number > max then return false, ('Maximum value is %s.'):format(max) end
        if options.integer == true then number = math.floor(number) end
        return true, number
    end

    if type(options.validate) == 'function' then
        local ok, accepted, reason = pcall(options.validate, text)
        if not ok then return false, 'Input validation failed.' end
        if accepted ~= true then return false, tostring(reason or 'Invalid value.') end
    end

    return true, text
end

local function showValidationError(message)
    if CoreNotifications and CoreNotifications.NotifyRightTip then
        local text = message or 'input_invalid_value'
        if type(_U) == 'function' then
            text = _U(text)
        end
        CoreNotifications.NotifyRightTip(tostring(text or 'Invalid value.'), 2500)
    end
end

local function resolveActive(value, bypassValidation)
    local request = activeRequest
    if not request then
        hideAll()
        return
    end

    local resolved = value
    if request.kind == 'input' and bypassValidation ~= true then
        local ok, normalized = validateInput(value, request.options)
        if not ok then
            showValidationError(normalized)
            return
        end
        resolved = normalized
    end

    activeRequest = nil
    hideAll()
    if type(request.cb) == 'function' then
        local ok, err = pcall(request.cb, resolved)
        if not ok then
            print(('^1[jrs_core/input] callback failed: %s^0'):format(tostring(err)))
        end
    end
    if request.promise then request.promise:resolve(resolved) end
end

local function cancelActive()
    local request = activeRequest
    if not request then
        hideAll()
        return
    end
    resolveActive(request.kind == 'answer' and false or 'close', true)
end

local function beginRequest(kind, title, a, b, cb, options)
    if activeRequest then cancelActive() end

    options = type(options) == 'table' and options or {}
    local acquired, reason = true, nil
    if JRSUI then
        acquired, reason = JRSUI.Acquire(UI_OWNER, { focus = true, cursor = true, kind = 'input', force = options.force == true })
    else
        SetNuiFocus(true, true)
    end
    if acquired ~= true then return false, reason or 'ui_busy' end

    activeRequest = { kind = kind, cb = cb, options = options }

    if kind == 'answer' then
        moduleMessage({
            type = 'open_answer',
            status = true,
            title = tostring(title or ''),
            first = tostring(a or ''),
            second = tostring(b or ''),
        })
    else
        local subtext = tostring(a or '')
        if options.hint and tostring(options.hint) ~= '' then
            subtext = subtext ~= '' and (subtext .. '\n' .. tostring(options.hint)) or tostring(options.hint)
        end
        moduleMessage({
            type = 'open_inputs',
            status = true,
            title = tostring(title or ''),
            subtext = subtext,
        })
    end
    return true
end

JRSInputAPI = {
    Open = function(title, subtext, cb, options)
        return beginRequest('input', title, subtext, nil, cb, options)
    end,
    Number = function(title, subtext, cb, options)
        options = type(options) == 'table' and options or {}
        options.type = 'number'
        return beginRequest('input', title, subtext, nil, cb, options)
    end,
    Confirm = function(title, first, second, cb)
        return beginRequest('answer', title, first, second, cb)
    end,
    IsOpen = function()
        return activeRequest ~= nil
    end,
    Close = function()
        cancelActive()
        return true
    end,
    Await = function(title, subtext, options)
        local p = promise.new()
        local ok, reason = beginRequest('input', title, subtext, nil, nil, options)
        if ok ~= true then return nil, reason end
        activeRequest.promise = p
        return Citizen.Await(p)
    end,
    ConfirmAwait = function(title, first, second)
        local p = promise.new()
        local ok, reason = beginRequest('answer', title, first, second, nil)
        if ok ~= true then return false, reason end
        activeRequest.promise = p
        return Citizen.Await(p)
    end,
}

RegisterNetEvent('jrs_inputs:getInput', function(title, subtext, cb)
    JRSInputAPI.Open(title, subtext, cb)
end)
RegisterNetEvent('jrs_inputs:getAnswer', function(title, first, second, cb)
    JRSInputAPI.Confirm(title, first, second, cb)
end)

RegisterNUICallback('jrs:close', function(_, cb)
    cancelActive()
    if cb then cb('ok') end
end)
RegisterNUICallback('jrs:send', function(data, cb)
    if activeRequest and activeRequest.kind == 'input' then
        resolveActive(data and data.text or '')
    end
    if cb then cb('ok') end
end)
RegisterNUICallback('jrs:yes', function(_, cb)
    if activeRequest and activeRequest.kind == 'answer' then resolveActive(true, true) end
    if cb then cb('ok') end
end)
RegisterNUICallback('jrs:no', function(_, cb)
    if activeRequest and activeRequest.kind == 'answer' then resolveActive(false, true) end
    if cb then cb('ok') end
end)

AddEventHandler('onClientResourceStop', function(stopped)
    if stopped ~= GetCurrentResourceName() then return end
    activeRequest = nil
    hideAll()
end)
end

