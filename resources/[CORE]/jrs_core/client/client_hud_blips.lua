-- JRS client runtime; sections execute in manifest order.

-- Source section: client/blip_guard.lua
do
-- ============================================================================
-- jrs_core / JRS CORE - BLIP POOL PROTECTION GUARD (fwuiBlip Safeguard)
-- Protects RedM client from hitting the hard 920-slot fwuiBlip pool limit.
-- Features:
--   1. Central tracking of all created blips per resource.
--   2. Automatic orphaned blip cleanup when any resource stops/restarts.
--   3. Hard ceiling (850/920) preventing engine overflow crashes.
--   4. Periodic health watchdog & cleanup of stale handles.
--   5. Client inspection command: /blippool
-- ============================================================================

local BLIP_POOL_LIMIT   = 850 -- RedM engine hard limit is 920; 850 provides a safe buffer
local BLIP_POOL_WARNING = 780 -- Threshold to trigger console warnings

local activeBlips = {}         -- [blipHandle] = { res = resourceName, addedAt = gameTimer }
local resourceBlipCounts = {}  -- [resName] = count
local totalBlips = 0

-- Exported: Can a resource safely create a blip?
local function canCreateBlip(resName)
    resName = tostring(resName or 'unknown')
    if totalBlips >= BLIP_POOL_LIMIT then
        print(string.format('^1[JRS BLIP GUARD CRITICAL]^7 fwuiBlip pool nearly full (%d/920)! Blocked blip creation from resource: ^3%s^7', totalBlips, resName))
        return false
    end
    if totalBlips >= BLIP_POOL_WARNING and (totalBlips % 20 == 0) then
        print(string.format('^3[JRS BLIP GUARD WARNING]^7 High blip usage (%d/920). Blip created by: ^5%s^7', totalBlips, resName))
    end
    return true
end

-- Exported: Register a newly created blip handle
local function registerBlip(resName, handle)
    if not handle or handle == 0 then return end
    resName = tostring(resName or 'unknown')

    if not activeBlips[handle] then
        activeBlips[handle] = {
            res = resName,
            addedAt = GetGameTimer()
        }
        resourceBlipCounts[resName] = (resourceBlipCounts[resName] or 0) + 1
        totalBlips = totalBlips + 1
    end
end

-- Exported: Unregister a blip when deleted
local function unregisterBlip(handle)
    if not handle or handle == 0 then return end
    local info = activeBlips[handle]
    if info then
        local res = info.res
        if resourceBlipCounts[res] and resourceBlipCounts[res] > 0 then
            resourceBlipCounts[res] = resourceBlipCounts[res] - 1
            if resourceBlipCounts[res] <= 0 then
                resourceBlipCounts[res] = nil
            end
        end
        activeBlips[handle] = nil
        totalBlips = math.max(0, totalBlips - 1)
    end
end

-- Exported: Safe wrapper to create a coordinate blip with automatic protection
local function createSafeBlip(style, x, y, z, sprite, scale, name, color)
    local caller = GetInvokingResource() or GetCurrentResourceName()
    if not canCreateBlip(caller) then
        return nil
    end

    local blip = nil
    if type(BlipAddForCoords) == 'function' then
        blip = BlipAddForCoords(tonumber(style) or 1664425300, x + 0.0, y + 0.0, z + 0.0)
    else
        blip = Citizen.InvokeNative(0x554D9D53F696D002, tonumber(style) or 1664425300, x + 0.0, y + 0.0, z + 0.0)
    end

    if not blip or blip == 0 then
        return nil
    end

    registerBlip(caller, blip)

    if sprite then
        local spriteHash = type(sprite) == 'number' and sprite or joaat(tostring(sprite))
        if type(SetBlipSprite) == 'function' then
            pcall(SetBlipSprite, blip, spriteHash, true)
        end
    end

    if scale and type(SetBlipScale) == 'function' then
        pcall(SetBlipScale, blip, tonumber(scale) or 0.2)
    end

    if name and tostring(name) ~= '' then
        local safeName = type(JrsLang) == 'table' and type(JrsLang.SanitizeNativeText) == 'function' and JrsLang.SanitizeNativeText(tostring(name), 'Location') or tostring(name)
        pcall(Citizen.InvokeNative, 0x9CB1A1623062F402, blip, CreateVarString(10, 'LITERAL_STRING', safeName))
    end

    if color then
        local colorHash = type(color) == 'number' and color or joaat(tostring(color))
        pcall(Citizen.InvokeNative, 0x662D364ABF16DE2F, blip, colorHash)
    end

    return blip
end

-- Exports
exports('CanCreateBlip', canCreateBlip)
exports('RegisterBlip', registerBlip)
exports('UnregisterBlip', unregisterBlip)
exports('CreateSafeBlip', createSafeBlip)
exports('GetBlipPoolStats', function()
    return {
        total = totalBlips,
        maxSafe = BLIP_POOL_LIMIT,
        engineLimit = 920,
        resources = resourceBlipCounts
    }
end)

-- Automatic Sentinel: Clean up any blips created by stopped/restarted resources
AddEventHandler('onResourceStop', function(stoppedRes)
    if not stoppedRes or stoppedRes == '' then return end

    local cleaned = 0
    local toRemove = {}
    for handle, info in pairs(activeBlips) do
        if info.res == stoppedRes then
            toRemove[#toRemove + 1] = handle
        end
    end

    for _, handle in ipairs(toRemove) do
        if DoesBlipExist(handle) then
            pcall(RemoveBlip, handle)
            cleaned = cleaned + 1
        end
        activeBlips[handle] = nil
    end

    if resourceBlipCounts[stoppedRes] then
        totalBlips = math.max(0, totalBlips - resourceBlipCounts[stoppedRes])
        resourceBlipCounts[stoppedRes] = nil
    end

    if cleaned > 0 then
        print(string.format('^2[JRS BLIP GUARD]^7 Auto-cleaned %d orphaned blip(s) from stopped resource: ^3%s^7', cleaned, stoppedRes))
    end
end)

-- Background Watchdog: Runs every 10 seconds to purge stale handles and reconcile counts
CreateThread(function()
    while true do
        Wait(10000)
        local purged = 0
        for handle, info in pairs(activeBlips) do
            if not DoesBlipExist(handle) then
                local res = info.res
                if resourceBlipCounts[res] and resourceBlipCounts[res] > 0 then
                    resourceBlipCounts[res] = resourceBlipCounts[res] - 1
                    if resourceBlipCounts[res] <= 0 then
                        resourceBlipCounts[res] = nil
                    end
                end
                activeBlips[handle] = nil
                purged = purged + 1
            end
        end

        local actualCount = 0
        for _ in pairs(activeBlips) do
            actualCount = actualCount + 1
        end
        totalBlips = actualCount

        -- If pool is excessively high, log top consumers to help server admins
        if totalBlips >= BLIP_POOL_WARNING then
            print(string.format('^3[JRS BLIP GUARD WATCHDOG]^7 High blip count: ^1%d^7/920 slots active.', totalBlips))
            local sorted = {}
            for res, count in pairs(resourceBlipCounts) do
                sorted[#sorted + 1] = { res = res, count = count }
            end
            table.sort(sorted, function(a, b) return a.count > b.count end)
            for i = 1, math.min(5, #sorted) do
                print(string.format('   ^3- Top consumer:^7 %-25s (%d blips)', sorted[i].res, sorted[i].count))
            end
        end
    end
end)

-- Client Command: /blippool to view live usage
RegisterCommand('blippool', function()
    print('^2==================== JRS BLIP POOL STATUS ====================^7')
    print(string.format('Active Tracked Blips: ^3%d^7 / ^2920^7 (Safe Limit: ^5%d^7)', totalBlips, BLIP_POOL_LIMIT))
    print('Breakdown by Resource:')
    local sorted = {}
    for res, count in pairs(resourceBlipCounts) do
        sorted[#sorted + 1] = { res = res, count = count }
    end
    table.sort(sorted, function(a, b) return a.count > b.count end)
    for _, item in ipairs(sorted) do
        print(string.format('  - %-30s : %d blips', item.res, item.count))
    end
    print('^2=============================================================^7')
end, false)
end

-- Source section: client/hud_gate.lua
do
-- jrs_core - central HUD gate
--
-- One place decides whether the player HUDs are allowed on screen. When a
-- script opens its UI, BOTH the jrs_core compact HUD and the jrs_metabolism
-- status HUD are hidden, and they come back when that UI is closed.
--
-- Other resources never have to know about the individual HUDs:
--
--     TriggerEvent('jrs_hud:busy', 'jrs_mining', true)   -- UI opened
--     TriggerEvent('jrs_hud:busy', 'jrs_mining', false)  -- UI closed
--
-- or exports.jrs_core:setHudBusy(state, name, timeoutMs).
--
-- THE HUD CAN NEVER STAY HIDDEN FOREVER. Three independent safety nets:
--   1. every blocker expires by itself after Config.HudGate.maxBlockMs,
--   2. a blocker dies with the resource that registered it,
--   3. /hudgate prints what is hiding the HUD, /hudshow force clears it.

JrsHudGate = JrsHudGate or {}

local METABOLISM_BLOCKER = 'jrs_core:gate'
local WEAPON_WHEEL_BLOCKER = 'jrs_core:weaponwheel'

local manualBlockers = {}      -- name -> { owner = resourceName|nil, expires = ms|nil }
local editorOpen = false       -- a HUD editor needs NUI focus and must stay visible
local blocked = false          -- the published gate state
local clearPendingAt = nil     -- release delay bookkeeping
local lastPublished = nil
local lastReason = nil         -- why the HUD is hidden right now (/hudgate)

local function gateConfig()
    local cfg = Config and Config.HudGate
    if type(cfg) ~= 'table' then return {} end
    return cfg
end

local function autoHideConfig()
    local auto = gateConfig().autoHide
    if type(auto) ~= 'table' then return {} end
    return auto
end

local function isEnabled()
    return gateConfig().enabled ~= false
end

local function nativeCall(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, result = pcall(fn, ...)
    if not ok then return nil end
    return result
end

-----------------------------------------------------------
--[[ Automatic detection ]]--
-----------------------------------------------------------

local MENU_STATE_FLAGS = {
    'invOpen', 'inventoryOpen', 'isInventoryOpen',
    'menuOpen', 'isMenuOpen',
    'nuiOpen', 'isNuiOpen',
}

local function hasMenuStateFlag()
    local state = LocalPlayer and LocalPlayer.state
    if not state then return false end

    for _, flag in ipairs(MENU_STATE_FLAGS) do
        if state[flag] == true then return true, flag end
    end

    return false
end

local function isPlayerDead(ped)
    if LocalPlayer and LocalPlayer.state then
        local s = LocalPlayer.state
        if s.jrsIncapacitated == true or s.isDead == true or s.dead == true or s.downed == true then
            return true
        end
    end
    if GetResourceState('jrs_doctors') == 'started' then
        local ok, res = pcall(function()
            return exports['jrs_doctors']:IsDeathScreenActive() or exports['jrs_doctors']:IsDead() or exports['jrs_doctors']:IsDowned()
        end)
        if ok and res == true then return true end
    end
    if not ped or ped == 0 or not DoesEntityExist(ped) then return false end
    if IsEntityDead(ped) then return true end
    if nativeCall(IsPedDeadOrDying, ped, true) == true then return true end
    if GetEntityHealth(ped) <= 0 then return true end
    return false
end

local chatFocusActive = false

local function isChatOpen()
    if chatFocusActive == true then
        return true
    end
    if LocalPlayer and LocalPlayer.state and LocalPlayer.state.isChatOpen == true then
        return true
    end
    if GetResourceState('jrs_chat') == 'started' then
        local ok, active = pcall(function() return exports['jrs_chat']:isChatOpen() end)
        if ok and active == true then return true end
    end
    if GetResourceState('chat') == 'started' then
        local ok, active = pcall(function() return exports['chat']:isChatOpen() end)
        if ok and active == true then return true end
    end
    return false
end

local function isUiAppRunning(h, name)
    if type(IsUiappRunning) == "function" and type(name) == "string" and name ~= "" then
        local ok, r = pcall(IsUiappRunning, name)
        if ok and (r == 1 or r == true) then return true end
    end
    if not h or h == 0 then return false end
    if type(IsUiappRunningByHash) == "function" then
        local ok, r = pcall(IsUiappRunningByHash, h)
        if ok and (r == 1 or r == true) then return true end
    end
    if type(IsAppActive) == "function" then
        local ok, r = pcall(IsAppActive, h)
        if ok and (r == 1 or r == true) then return true end
    end
    local ok, r = pcall(Citizen.InvokeNative, 0x4E511D093A86AD49, h)
    if ok and (r == 1 or r == true) then return true end
    return false
end

-- A wheel whose native app reports "running" while TAB is NOT held is only
-- believed for a short grace period (the close animation). Past that it is a
-- stuck/false reading (a wheel app left running, or a native answering true for
-- an app that is not there) and must never hide the HUD for the whole session.
local WHEEL_STALE_AFTER_MS = 1500
local wheelRunningNotHeldSince = nil

local function isWeaponWheelActive()
    local ctrl = 0xAC4BD4F1
    local held = IsControlPressed(0, ctrl) or IsDisabledControlPressed(0, ctrl)
        or IsControlPressed(2, ctrl) or IsDisabledControlPressed(2, ctrl)
    if held then
        wheelRunningNotHeldSince = nil
        return true
    end

    if isUiAppRunning(GetHashKey("hud_quick_select"), "hud_quick_select") or isUiAppRunning(`hud_quick_select`, "hud_quick_select") then
        local now = GetGameTimer()
        wheelRunningNotHeldSince = wheelRunningNotHeldSince or now
        return (now - wheelRunningNotHeldSince) < WHEEL_STALE_AFTER_MS
    end

    wheelRunningNotHeldSince = nil
    return false
end

-- Returns true (plus the reason, for /hudgate) while a script UI is on screen.
--
-- Deliberately UI only. Animations, frozen peds and scripted cameras are NOT
-- detected here: those states have no reliable "finished" signal, so a script
-- that leaves one behind would hide the HUD forever. A script that really
-- needs the HUD gone for something else asks for it explicitly through
-- jrs_hud:busy, which is time limited and released when its resource stops.
local function evaluateAuto()
    local auto = autoHideConfig()
    local ped = PlayerPedId()

    if auto.OnDeath ~= false and isPlayerDead(ped) then return true, 'death' end

    if auto.OnWeaponWheel ~= false and isWeaponWheelActive() then
        return true, 'weapon wheel'
    end

    -- HUD editors legitimately hold NUI focus while the HUD must stay visible.
    -- Chat input also holds NUI focus for typing, but HUD should remain visible.
    if not editorOpen then
        if auto.OnNuiFocus ~= false and nativeCall(IsNuiFocused) == true then
            if not isChatOpen() then
                return true, 'script ui open'
            end
        end
        if auto.OnStateBagMenu ~= false and not isChatOpen() then
            local flagged, flag = hasMenuStateFlag()
            if flagged then return true, 'script ui flag: ' .. tostring(flag) end
        end
    end

    if auto.OnPauseMenu ~= false then
        if IsPauseMenuActive() or Citizen.InvokeNative(0xB0034A223497FFCB) then return true, 'pause menu' end
        if isUiAppRunning(GetHashKey("settings_menu")) or isUiAppRunning(`settings_menu`) then return true, 'settings menu' end
        if isUiAppRunning(GetHashKey("pause_menu")) or isUiAppRunning(`pause_menu`) then return true, 'pause menu' end
        if GetResourceState('jrs_pausemenu') == 'started' then
            local ok, open = pcall(function() return exports['jrs_pausemenu']:IsOpen() end)
            if ok and open == true then return true, 'jrs pause menu' end
        end
    end

    if auto.OnMap ~= false then
        if isUiAppRunning(GetHashKey("map")) or isUiAppRunning(`map`) or isUiAppRunning(`MAP`) or isUiAppRunning(GetHashKey("MAP_APP")) then
            return true, 'map'
        end
    end

    return false, nil
end

-----------------------------------------------------------
--[[ Manual blockers ]]--
-----------------------------------------------------------

local function pruneBlockers()
    local now = GetGameTimer()

    for name, entry in pairs(manualBlockers) do
        if entry.expires and now >= entry.expires then
            manualBlockers[name] = nil
            if Config and Config.HudDebug then
                print(('^3[jrs_core:hudgate]^7 blocker ^1%s^7 expired without being released - HUD restored.'):format(name))
            end
        elseif entry.owner and GetResourceState(entry.owner) ~= 'started' then
            -- The resource that hid the HUD is gone; never keep the HUD hidden for it.
            manualBlockers[name] = nil
        end
    end
end

local function hasManualBlocker()
    for _, entry in pairs(manualBlockers) do
        if entry then return true end
    end
    return false
end

-----------------------------------------------------------
--[[ Publishing ]]--
-----------------------------------------------------------

local function publish(force)
    if force ~= true and lastPublished == blocked then return end
    lastPublished = blocked

    if LocalPlayer and LocalPlayer.state then
        LocalPlayer.state:set('jrsHudBlocked', blocked, false)
        LocalPlayer.state:set('uiOpen', blocked, false)
    end

    -- Keep native HUD subsystem enabled so game notifications and feeds are never suppressed
    -- CONFLICT FIX CA-05: not while the character selector/creator owns (and hides) the native HUD.
    if not (LocalPlayer and LocalPlayer.state and LocalPlayer.state.jrsCharacterGate == true) then
        pcall(DisplayHud, true)
    end

    -- jrs_metabolism keeps its own blocker table; one named blocker from the
    -- gate cannot fight with its inventory/death/bath blockers.
    TriggerEvent('jrs_metabolism:setHudBlocked', blocked, METABOLISM_BLOCKER)

    -- Anything else that wants to follow the HUD state (custom HUDs, etc.).
    TriggerEvent('jrs_hud:gateChanged', blocked)

    -- Notify the unified notification toast system so toasts can reposition
    -- (e.g. bottom-center) when menus are open and not be covered!
    if type(JRSNotifySetMenuOpen) == 'function' then
        JRSNotifySetMenuOpen(blocked, 'hud_gate')
    else
        TriggerEvent('jrs_notify:setMenuOpen', blocked, 'hud_gate')
    end

    if Config and Config.HudDebug then
        print(('^3[jrs_core:hudgate]^7 HUD %s'):format(blocked and 'hidden' or 'shown'))
    end
end

local function evaluate(force)
    if not isEnabled() then
        blocked = false
        clearPendingAt = nil
        publish(force)
        return
    end

    pruneBlockers()

    local busy, reason = false, nil
    if editorOpen then
        -- A HUD editor is open: the HUD it edits must stay on screen no matter
        -- what a script blocker or the NUI-focus detection says (the editor
        -- itself holds NUI focus). Only death hides it.
        if isPlayerDead(PlayerPedId()) then busy, reason = true, 'death' end
    elseif isChatOpen() then
        -- Typing in chat must never take the HUD away, whatever else is
        -- registered (stale blockers, script-UI flags, NUI focus held by chat
        -- itself). Only death hides it, exactly like an open HUD editor.
        if isPlayerDead(PlayerPedId()) then busy, reason = true, 'death' end
    elseif hasManualBlocker() then
        busy, reason = true, 'script blocker'
    else
        busy, reason = evaluateAuto()
    end
    local prevReason = lastReason
    lastReason = busy and reason or nil

    if busy then
        clearPendingAt = nil
        if not blocked then
            blocked = true
            publish(true)
        end
        return
    end

    -- If weapon wheel just closed, or chat is open while the HUD was previously blocked, unblock immediately without delay
    if (prevReason == 'weapon wheel' or isChatOpen()) and blocked then
        blocked = false
        clearPendingAt = nil
        publish(true)
        return
    end

    if not blocked then
        publish(force)
        return
    end

    -- Nothing is blocking any more. Wait out the short release delay so the HUD
    -- returns once the UI is really gone, instead of flashing back during a
    -- menu's close animation or between two menus opening back to back.
    -- No delay while an editor is open: the release delay used to keep the gate
    -- "blocked" for a moment after the chat/menu that launched the editor
    -- closed, and jrs_core's poll read that as "HUD hidden" and shut the editor.
    local delay = editorOpen and 0 or (tonumber(gateConfig().releaseDelayMs) or 400)
    if delay <= 0 then
        blocked = false
        clearPendingAt = nil
        publish(true)
        return
    end

    local now = GetGameTimer()
    if not clearPendingAt then
        clearPendingAt = now + delay
        return
    end

    if now >= clearPendingAt then
        blocked = false
        clearPendingAt = nil
        publish(true)
    end
end

-----------------------------------------------------------
--[[ Public API ]]--
-----------------------------------------------------------

local function setBusy(name, state, options)
    name = tostring(name or 'external')

    if state == true then
        local owner, timeout

        if type(options) == 'table' then
            owner = options.resource
            timeout = tonumber(options.timeout)
        elseif type(options) == 'number' then
            timeout = options
        elseif type(options) == 'string' then
            owner = options
        end

        if owner == nil and GetResourceState(name) == 'started' then
            owner = name
        end

        -- Every blocker gets an expiry, even when the caller does not ask for
        -- one. A script that opens its UI and never reports closing it can slow
        -- the HUD down for a minute, never remove it permanently.
        if not timeout or timeout <= 0 then
            timeout = tonumber(gateConfig().maxBlockMs) or 60000
        end

        manualBlockers[name] = {
            owner = owner,
            expires = (timeout > 0) and (GetGameTimer() + timeout) or nil,
        }
    else
        manualBlockers[name] = nil
    end

    evaluate(false)
end

function JrsHudGate.SetBusy(name, state, options)
    setBusy(name, state, options)
end

function JrsHudGate.IsBlocked()
    return blocked == true
end

function JrsHudGate.GetReason()
    return lastReason
end

function JrsHudGate.IsWeaponWheel()
    return lastReason == 'weapon wheel' or isWeaponWheelActive()
end

-- Why the gate is blocked right now (for diagnostics): reason + blocker names.
function JrsHudGate.Describe()
    local names = {}
    for name, entry in pairs(manualBlockers) do
        names[#names + 1] = ('%s%s'):format(name, entry.owner and (' <- ' .. entry.owner) or '')
    end
    return ('blocked=%s reason=%s editorOpen=%s blockers=[%s]'):format(
        tostring(blocked), tostring(lastReason), tostring(editorOpen), table.concat(names, ', '))
end

-- Opening an editor is a deliberate player action, so any script blocker still
-- registered at that moment is stale (a UI that never reported closing). Drop
-- them, otherwise they would hide the HUD again the moment the editor closes.
local function setEditorState(state)
    editorOpen = state == true
    if editorOpen then
        manualBlockers = {}
        clearPendingAt = nil
    end
    evaluate(false)
end

function JrsHudGate.SetEditorOpen(state)
    setEditorState(state)
end

function JrsHudGate.Clear()
    manualBlockers = {}
    evaluate(false)
end

-- exports.jrs_core:setHudBusy(state, name, timeoutMs)
exports('setHudBusy', function(state, name, timeout)
    setBusy(name, state == true, timeout)
end)

-- exports.jrs_core:isHudBlocked()
exports('isHudBlocked', function()
    return blocked == true
end)

-- TriggerEvent('jrs_hud:busy', 'my_resource', true|false, timeoutMs)
RegisterNetEvent('jrs_hud:busy')
AddEventHandler('jrs_hud:busy', function(name, state, timeout)
    setBusy(name, state == true, timeout)
end)

-- A HUD editor (jrs_core /editcorehud, jrs_metabolism /edithud) needs NUI focus
-- while the HUD it edits must stay on screen.
RegisterNetEvent('jrs_hud:editor')
AddEventHandler('jrs_hud:editor', function(state)
    setEditorState(state)
end)

exports('setHudEditorOpen', function(state)
    setEditorState(state)
end)

-- Backwards compatible with the old per-HUD blocker events/exports.
RegisterNetEvent('jrs_core:setHudBlocked')
AddEventHandler('jrs_core:setHudBlocked', function(state, name)
    setBusy(name, state == true)
end)

exports('setHudBlocked', function(state, name)
    setBusy(name, state == true)
end)

-- Evaluate HUD gate immediately when chat opens or closes
local function setChatGateState(state)
    chatFocusActive = state == true
    evaluate(false)
end

AddEventHandler('jrs_chat:client:focusChanged', setChatGateState)
RegisterNetEvent('jrs_chat:client:focusChanged', setChatGateState)
AddEventHandler('jrs_hud:chat', setChatGateState)
RegisterNetEvent('jrs_hud:chat', setChatGateState)
AddEventHandler('chat:focusChanged', setChatGateState)
RegisterNetEvent('chat:focusChanged', setChatGateState)

AddStateBagChangeHandler('isChatOpen', nil, function(bagName, key, value)
    chatFocusActive = value == true
    evaluate(false)
end)

-- Prints the live gate state and the exact reason the HUD is hidden, so a
-- script that keeps the HUD down can be identified instead of guessed at.
RegisterCommand('hudgate', function()
    local busy, reason = evaluateAuto()

    print(('^3[jrs_core:hudgate]^7 HUD is currently %s (%s)'):format(
        blocked and '^1HIDDEN^7' or '^2VISIBLE^7',
        lastReason or 'nothing blocking'
    ))
    print(('^3[jrs_core:hudgate]^7 live detection: %s (%s)'):format(tostring(busy), reason or 'none'))

    local names = {}
    for name, entry in pairs(manualBlockers) do
        names[#names + 1] = ('%s%s'):format(name, entry.owner and (' <- ' .. entry.owner) or '')
    end

    if #names == 0 then
        print('^3[jrs_core:hudgate]^7 script blockers: none')
    else
        print(('^3[jrs_core:hudgate]^7 script blockers: %s'):format(table.concat(names, ', ')))
    end
end, false)

-- Escape hatch: drops every script blocker and brings the HUD straight back.
local function forceClearHudBlockers()
    manualBlockers = {}
    clearPendingAt = nil
    if LocalPlayer and LocalPlayer.state then
        LocalPlayer.state:set('jrsHudBlocked', false, false)
        LocalPlayer.state:set('uiOpen', false, false)
    end
    blocked = false
    publish(true)
    pcall(DisplayHud, true)
    print('^3[jrs_core:hudgate]^7 all script blockers cleared - HUD restored.')
end

RegisterCommand('hudshow', forceClearHudBlockers, false)
RegisterCommand('showhud', forceClearHudBlockers, false)

-- Central bath integration so both HUDs hide cleanly during bathing
RegisterNetEvent('jrs_metabolism:bathing:setActive')
AddEventHandler('jrs_metabolism:bathing:setActive', function(state)
    setBusy('jrs_bathing', state == true)
end)

AddEventHandler('onClientResourceStop', function(resourceName)
    if resourceName == GetCurrentResourceName() then
        -- Do not leave the metabolism HUD hidden behind us.
        TriggerEvent('jrs_metabolism:setHudBlocked', false, METABOLISM_BLOCKER)
        TriggerEvent('jrs_metabolism:setHudBlocked', false, WEAPON_WHEEL_BLOCKER)
        return
    end

    local changed = false
    for name, entry in pairs(manualBlockers) do
        if name == resourceName or (entry and entry.owner == resourceName) then
            manualBlockers[name] = nil
            changed = true
        end
    end

    if resourceName == 'jrs_chat' or resourceName == 'chat' then
        chatFocusActive = false
        changed = true
    end

    if changed then evaluate(false) end
end)

CreateThread(function()
    Wait(500)
    evaluate(true)

    while true do
        evaluate(false)
        Wait(math.max(50, tonumber(gateConfig().checkInterval) or 100))
    end
end)

-----------------------------------------------------------
--[[ Weapon wheel: instant reaction watcher ]]--
-----------------------------------------------------------
-- Reacts on the exact frame TAB is pressed or released so HUD hides and returns instantly
CreateThread(function()
    while true do
        if isEnabled() and autoHideConfig().OnWeaponWheel ~= false then
            local ctrl = 0xAC4BD4F1
            if IsControlJustPressed(0, ctrl) or IsControlJustPressed(2, ctrl)
                or IsControlJustReleased(0, ctrl) or IsControlJustReleased(2, ctrl) then
                evaluate(false)
            end
            Wait(0)
        else
            Wait(1000)
        end
    end
end)
end

-- Source section: client/hud_layout.lua
do
local editorOpen = false
local savedLayout = {}
local layoutLoaded = false
local lastSuppressed = nil
-- Whether the server says this player may see the editor's Developer/"Export
-- Defaults" section (2026-09-05) - set from jrs_core:hud:applyLayout, fail
-- closed (false) until the server actually confirms it.
local canExportDefaults = false

-- Suppression is owned by client/hud_gate.lua: it merges the blockers scripts
-- register when their UI opens with the automatic UI detection (NUI focus,
-- menu state-bag flags, pause menu, map, death) and drives the jrs_metabolism
-- HUD from the same decision. Use /corehud and /hudgate to inspect it live.
local function hasExternalHudBlocker()
    return type(JrsHudGate) == 'table'
        and type(JrsHudGate.IsBlocked) == 'function'
        and JrsHudGate.IsBlocked() == true
end

-- Chat holds NUI focus while typing; it must never hide the HUD.
local function isChatOpenForHud()
    if LocalPlayer and LocalPlayer.state and LocalPlayer.state.isChatOpen == true then
        return true
    end
    if GetResourceState('jrs_chat') == 'started' then
        local ok, open = pcall(function() return exports['jrs_chat']:isChatOpen() end)
        if ok and open == true then return true end
    end
    return false
end

local function setGateEditorOpen(state)
    if type(JrsHudGate) == 'table' and type(JrsHudGate.SetEditorOpen) == 'function' then
        JrsHudGate.SetEditorOpen(state == true)
    end
end

-- RDR2's base-game "info card" popups (Compendium/Survivalist/etc. award
-- toasts with a "Hold [key] for details" prompt) are not a JRS script; they
-- come from the story-mode stat/award system that still runs under RedM.
-- Disabling this HUD context suppresses those cards entirely.
local INFO_CARD_HUD_CTX = GetHashKey('HUD_CTX_INFO_CARD')
local function suppressBaseGameAwardCards()
    Citizen.InvokeNative(0x8BC7C1F929D07BF3, INFO_CARD_HUD_CTX)
end

local function isCharacterReady()
    if not LocalPlayer or not LocalPlayer.state then return false end
    return LocalPlayer.state.CharacterReady == true or LocalPlayer.state.jrsCharacterReady == true
end

local function isPlayerDead()
    if LocalPlayer and LocalPlayer.state then
        local s = LocalPlayer.state
        if s.jrsIncapacitated == true or s.isDead == true or s.dead == true or s.downed == true then
            return true
        end
    end
    if GetResourceState('jrs_doctors') == 'started' then
        local ok, res = pcall(function()
            return exports['jrs_doctors']:IsDeathScreenActive() or exports['jrs_doctors']:IsDead() or exports['jrs_doctors']:IsDowned()
        end)
        if ok and res == true then return true end
    end
    local ped = PlayerPedId()
    return ped == 0 or IsEntityDead(ped) or GetEntityHealth(ped) <= 0
end

local function notify(message)
    TriggerEvent('jrsCore:notify', 'HUD EDITOR', tostring(message or ''), 'placeholder', 3500)
end

local function setEditorOpen(value)
    editorOpen = value == true
    print(('^3[DEBUG:editcorehud]^7 setEditorOpen called => editorOpen=%s (v2.2.2)'):format(tostring(editorOpen)))
    -- Tell the gate first, otherwise the NUI focus the editor needs would be
    -- read as "a menu is open" and hide the HUD the player is editing.
    print('^3[DEBUG:editcorehud]^7 calling setGateEditorOpen...')
    setGateEditorOpen(editorOpen)
    print(('^3[DEBUG:editcorehud]^7 calling SetNuiFocus(%s, %s)'):format(tostring(editorOpen), tostring(editorOpen)))
    SetNuiFocus(editorOpen, editorOpen)
    print('^3[DEBUG:editcorehud]^7 SetNuiFocus done')
end

local function setHudSuppressed(suppressed, force)
    suppressed = suppressed == true
    if not force and lastSuppressed == suppressed then return end
    lastSuppressed = suppressed

    if editorOpen and (isPlayerDead() or not isCharacterReady()) then
        print(('^1[DEBUG:editcorehud]^7 editor CLOSED by death or character unload (v2.2.3) - char=%s dead=%s'):format(
            tostring(isCharacterReady()), tostring(isPlayerDead())))
        setEditorOpen(false)
        SendNUIMessage({ action = 'hudEditor:forceClose' })
    end

    SendNUIMessage({
        action = 'hud:setSuppressed',
        suppressed = suppressed,
    })
end

local function requestLayout()
    if not isCharacterReady() then return end
    TriggerServerEvent('jrs_core:hud:requestLayout')
end

RegisterNetEvent('jrs_core:hud:applyLayout', function(layout, charId, isExportAllowed)
    if not isCharacterReady() then return end

    local activeCharId = LocalPlayer.state.CharacterId
    if charId ~= nil and tostring(charId) ~= tostring(activeCharId) then return end

    savedLayout = type(layout) == 'table' and layout or {}
    layoutLoaded = true
    canExportDefaults = isExportAllowed == true
    SendNUIMessage({ action = 'hud:applyLayout', layout = savedLayout })
    TriggerEvent('jrs_core:crosshair:updateSettings', savedLayout.crosshair)
end)

RegisterNetEvent('jrs_core:client:characterReady', function()
    layoutLoaded = false
    setHudSuppressed(isPlayerDead(), true)
    requestLayout()
end)

RegisterNetEvent('jrs_core:client:characterUnloaded', function()
    savedLayout = {}
    layoutLoaded = false
    setHudSuppressed(true, true)
    SendNUIMessage({ action = 'hud:applyLayout', layout = {} })
    TriggerEvent('jrs_core:crosshair:updateSettings', nil)
end)

-- Cross-HUD hand-off (Config.HudEditor.link). The button is only offered when
-- the config allows it AND the target resource is actually running, so a server
-- that does not ship the other HUD never sees a button that leads nowhere.
local function hudEditorLink()
    local link = Config.HudEditor and Config.HudEditor.link
    if type(link) ~= 'table' or link.enabled ~= true then return nil end

    local resource = tostring(link.resource or '')
    if resource == '' or GetResourceState(resource) ~= 'started' then return nil end

    return {
        enabled = true,
        label = tostring(link.label or 'Other HUD'),
        hint = tostring(link.hint or ''),
    }
end

-- focusTab lets another part of this same resource (e.g. client/crosshair.lua's
-- /crosshair shortcut) open the editor straight to a specific rail tab instead
-- of always landing on General. nil/omitted keeps the old default.
local function openHudEditor(focusTab)
    print('^3[DEBUG:editcorehud]^7 openHudEditor called')
    if not Config.HudEditor or Config.HudEditor.enabled ~= true then
        print('^3[DEBUG:editcorehud]^7 STOPPED: HudEditor disabled in config')
        return false
    end
    if not isCharacterReady() then
        print('^3[DEBUG:editcorehud]^7 STOPPED: character not ready')
        notify(_U('core_character_data_is_still_loading'))
        return false
    end
    if isPlayerDead() then
        print('^3[DEBUG:editcorehud]^7 STOPPED: player is dead')
        notify(_U('core_you_cannot_edit_the_hud_while'))
        return false
    end
    if not layoutLoaded then
        print('^3[DEBUG:editcorehud]^7 layout not loaded yet, requesting and awaiting...')
        requestLayout()
        local waited = 0
        while not layoutLoaded and waited < 1000 do
            Wait(100)
            waited = waited + 100
        end
        if not layoutLoaded then
            print('^3[DEBUG:editcorehud]^7 layout request timed out, using default layout')
            savedLayout = Config.HudDefaultLayout or {}
            layoutLoaded = true
        end
    end
    if editorOpen then
        print('^3[DEBUG:editcorehud]^7 STOPPED: editor already open')
        return false
    end

    print('^3[DEBUG:editcorehud]^7 all checks passed => calling setEditorOpen(true)')
    setEditorOpen(true)
    -- Force the HUD unsuppressed NOW, before the editor message.  The periodic
    -- loop (every ~150 ms) would do this eventually, but the hudEditor:open
    -- message arrives in the SAME frame and the NUI guard blocks when
    -- hudSuppressed is still true — causing the editor to silently not open.
    setHudSuppressed(false, true)
    print('^3[DEBUG:editcorehud]^7 sending hudEditor:open to NUI...')
    SendNUIMessage({
        action = 'hudEditor:open',
        layout = savedLayout,
        link = hudEditorLink(),
        canExportDefaults = canExportDefaults,
        crosshairEnabled = (Config.JrsCrosshair or Config.Crosshair) and (Config.JrsCrosshair or Config.Crosshair).Enabled ~= false,
        focusTab = type(focusTab) == 'string' and focusTab or nil,
    })
    print('^3[DEBUG:editcorehud]^7 SendNUIMessage done => openHudEditor finished')
    return true
end

RegisterCommand((Config.HudEditor and Config.HudEditor.command) or 'editcorehud', function()
    openHudEditor()
end, false)

-- The entry point jrs_metabolism's editor calls to hand over to this one.
-- A plain client event rather than an export: an export on a stopped resource
-- raises, an event on a stopped resource is simply never handled.
AddEventHandler('jrs_core:hud:openEditor', function()
    if editorOpen then return end
    openHudEditor()
end)

-- Same entry point, but jumps straight to a given rail tab (used by
-- client/crosshair.lua's /crosshair shortcut to land on "Crosshair" directly).
AddEventHandler('jrs_core:hud:openEditorTab', function(tab)
    if editorOpen then return end
    openHudEditor(tab)
end)

RegisterNUICallback('hudEditorSave', function(data, cb)
    print('^3[DEBUG:editcorehud]^7 closed by NUI callback: hudEditorSave')
    local layout = type(data) == 'table' and data.layout or nil
    if editorOpen and isCharacterReady() and not isPlayerDead() and type(layout) == 'table' then
        savedLayout = layout
        layoutLoaded = true
        TriggerServerEvent('jrs_core:hud:saveLayout', layout)
        TriggerEvent('jrs_core:crosshair:updateSettings', savedLayout.crosshair)
        notify(_U('core_hud_settings_saved_for_this_character'))
    end
    setEditorOpen(false)
    cb({ ok = true })
end)

-- Export: the server decides whether this player may do it (server/hud_export.lua).
-- Does not touch savedLayout/close the editor - exporting is a side read of
-- whatever is currently laid out, not a save.
RegisterNUICallback('hudEditorExport', function(data, cb)
    local layout = type(data) == 'table' and data.layout or nil
    if editorOpen and type(layout) == 'table' then
        TriggerServerEvent('jrs_core:hud:exportDefaults', layout)
    end
    cb({ ok = true })
end)

-- The server has already applied the exported layout straight into the live
-- config.lua by the time this arrives (server/hud_export.lua) - this only
-- hands the same text to the NUI so html/hud-export-clipboard.js can put it
-- on the OS clipboard too. No console print (2026-09-06, explicit request).
RegisterNetEvent('jrs_core:client:hudExportReady', function(body)
    if type(body) ~= 'string' or body == '' then return end
    SendNUIMessage({ action = 'hudExport:copy', text = body })
end)

RegisterNUICallback('hudEditorCancel', function(_, cb)
    print('^3[DEBUG:editcorehud]^7 closed by NUI callback: hudEditorCancel')
    setEditorOpen(false)
    cb({ ok = true })
end)

-- Same save path as hudEditorSave, then hand the player straight to the other
-- HUD's editor. Saving first is deliberate: the button is a way to carry on
-- editing, not a way to discard what was just moved.
RegisterNUICallback('hudEditorSwitch', function(data, cb)
    print('^3[DEBUG:editcorehud]^7 closed by NUI callback: hudEditorSwitch')
    local layout = type(data) == 'table' and data.layout or nil
    if editorOpen and isCharacterReady() and not isPlayerDead() and type(layout) == 'table' then
        savedLayout = layout
        layoutLoaded = true
        TriggerServerEvent('jrs_core:hud:saveLayout', layout)
        TriggerEvent('jrs_core:crosshair:updateSettings', savedLayout.crosshair)
    end
    setEditorOpen(false)
    cb({ ok = true })

    local link = Config.HudEditor and Config.HudEditor.link
    if type(link) ~= 'table' or link.enabled ~= true then return end

    local resource = tostring(link.resource or '')
    local event = tostring(link.event or '')
    if event == '' then return end
    if resource ~= '' and GetResourceState(resource) ~= 'started' then
        notify((_U('core_is_not_running')):format(resource))
        return
    end

    -- One frame of daylight so this page has actually released NUI focus
    -- before the other editor asks for it; taking focus while it is still
    -- held leaves the player with a cursor and no keyboard.
    CreateThread(function()
        Wait(100)
        TriggerEvent(event)
    end)
end)

local function shouldSuppressHud()
    if editorOpen then
        return not isCharacterReady() or isPlayerDead()
    end
    return not Config.Hud.enabled
        or not isCharacterReady()
        or isPlayerDead()
        or IsPauseMenuActive()
        or (hasExternalHudBlocker() and not isChatOpenForHud())
end

-- React the moment the gate flips instead of waiting for the next poll, so the
-- HUD is already gone the instant a script UI opens.
AddEventHandler('jrs_hud:gateChanged', function()
    setHudSuppressed(shouldSuppressHud(), false)
end)

-- Diagnostic: one line a moment after chat opens, so "the HUD hides when I
-- open chat" can be traced to its exact cause instead of guessed at (F8).
AddEventHandler('jrs_hud:chat', function(state)
    if state ~= true or not (Config and Config.HudDebug) then return end
    CreateThread(function()
        Wait(400)
        print(('^3[jrs_core:hud]^7 chat open (v%s): suppress=%s gateBlocked=%s charReady=%s dead=%s pause=%s editor=%s'):format(
            tostring(GetResourceMetadata(GetCurrentResourceName(), 'version', 0)),
            tostring(shouldSuppressHud()), tostring(hasExternalHudBlocker()), tostring(isCharacterReady()),
            tostring(isPlayerDead()), tostring(IsPauseMenuActive()), tostring(editorOpen)))
    end)
end)

-- A restart mid-session can send the first hud:setSuppressed before this NUI
-- page has attached its message listener, silently losing it (see main.js).
-- Once the page confirms it is actually ready, force a fresh, guaranteed send.
RegisterNUICallback('jrsCoreHudNuiReady', function(_, cb)
    setHudSuppressed(shouldSuppressHud(), true)
    cb('ok')
end)

CreateThread(function()
    Wait(500)
    setHudSuppressed(shouldSuppressHud(), true)
    if isCharacterReady() then
        layoutLoaded = false
        requestLayout()
    end
    suppressBaseGameAwardCards()

    -- setHudSuppressed skips a send when the state has not changed, so if a
    -- single NUI message is ever dropped the page and Lua disagree forever and
    -- the HUD would stay hidden. Re-send the real state unconditionally every
    -- few seconds: whatever happens, the HUD is back within one interval.
    local interval = tonumber(Config.HudEditor and Config.HudEditor.visibilityCheckInterval) or 150
    local resyncEvery = math.max(1, math.floor(5000 / interval))
    local ticks = 0

    while true do
        ticks = ticks + 1
        local force = ticks >= resyncEvery
        if force then ticks = 0 end

        setHudSuppressed(shouldSuppressHud(), force)
        suppressBaseGameAwardCards()
        Wait(interval)
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    if editorOpen then SetNuiFocus(false, false) end
end)

-- /hudgate only reports the central gate's own blockers. The compact HUD's
-- suppression also depends on a few things the gate does not know about
-- (character-ready state, Config.Hud.enabled, pause menu), so this prints
-- every input to that decision in one shot.
RegisterCommand('corehud', function()
    print(('^3[jrs_core:hud]^7 currently suppressed: %s (last sent to NUI: %s)'):format(
        tostring(shouldSuppressHud()), tostring(lastSuppressed)
    ))
    print(('^3[jrs_core:hud]^7 Config.Hud.enabled=%s  isCharacterReady=%s  isPlayerDead=%s  IsPauseMenuActive=%s  hasExternalHudBlocker=%s'):format(
        tostring(Config.Hud.enabled), tostring(isCharacterReady()), tostring(isPlayerDead()),
        tostring(IsPauseMenuActive()), tostring(hasExternalHudBlocker())
    ))
    print(('^3[jrs_core:hud]^7 LocalPlayer.state.CharacterReady=%s'):format(
        tostring(LocalPlayer and LocalPlayer.state and LocalPlayer.state.CharacterReady)
    ))
    print(('^3[jrs_core:hud]^7 gate: %s'):format(
        (type(JrsHudGate) == 'table' and JrsHudGate.Describe and JrsHudGate.Describe()) or 'n/a (old hud_gate.lua still loaded - restart jrs_core)'
    ))
end, false)
end

-- Source section: client/crosshair.lua
do
-- ============================================================================
-- JRS Crosshair - Custom Aiming Reticle
-- Built directly into jrs_core as part of the core HUD.
-- ============================================================================
--
-- Shape 0      = the game's own reticle, untouched (default).
-- Shapes 1..12 = custom NUI reticles (html/img/crosshair/crosshairN.png).
--
-- 2026-09-14: shape 1 used to double as "game default", but the editor drew
-- it as a dotted-circle image and let you tint it, so picking it (or any
-- colour on it) silently did nothing in game. Game default is now its own
-- tile (0). Saves made before that carry no `v = 2` stamp; for those a stored
-- shape 1 still means game default, so nobody's current reticle changes.

local isAimingState = false
local lastShootTime = 0
local UNARMED_HASH = GetHashKey('WEAPON_UNARMED')
local CROSSHAIR_LAYOUT_VERSION = 2
local SHAPE_COUNT = 12

local currentCrosshairSettings = { shape = 0, color = 'white' }
local isCustomActive = false
local loopErrorReported = false

local function crosshairConfig()
    return Config.JrsCrosshair or Config.Crosshair
end

local function customCrosshairEnabled()
    local cfg = crosshairConfig()
    return cfg and cfg.Enabled ~= false
end

local function debugPrint(fmt, ...)
    local cfg = crosshairConfig()
    if cfg and cfg.Debug then
        print(('[jrs_core:crosshair] ' .. fmt):format(...))
    end
end

local function notify(text)
    TriggerEvent('jrsCore:notify', _U('core_crosshair_notify_title'), tostring(text or ''), 'placeholder', 4000)
end

-- Natives are looked up at call time and guarded: an unguarded call to a
-- native this build does not expose throws inside the thread and kills the
-- reticle for the rest of the session.
local function callNative(fn, ...)
    if fn == nil then return false end
    local ok, res = pcall(fn, ...)
    if not ok then return false end
    return res == true or res == 1
end

local function setAiming(state)
    state = state == true
    if isAimingState == state then return end
    isAimingState = state
    SendNUIMessage({ action = 'jrs_crosshair:visibility', visible = isAimingState })
    debugPrint('aiming: %s', tostring(isAimingState))
end

local function restoreGameReticle()
    Citizen.InvokeNative(0x1CFB749AD4317BDE)
end

local function normalizeShape(settings)
    if type(settings) ~= 'table' then return 0 end
    local shape = math.floor(tonumber(settings.shape) or 0)
    if shape ~= shape then shape = 0 end
    if tonumber(settings.v) ~= CROSSHAIR_LAYOUT_VERSION and shape == 1 then
        shape = 0
    end
    return math.max(0, math.min(SHAPE_COUNT, shape))
end

local function updateCrosshairSettings(settings)
    currentCrosshairSettings.shape = normalizeShape(settings)
    currentCrosshairSettings.color = type(settings) == 'table' and tostring(settings.color or 'white') or 'white'

    local wasCustom = isCustomActive
    isCustomActive = currentCrosshairSettings.shape >= 1
    debugPrint('settings: shape=%s color=%s custom=%s', tostring(currentCrosshairSettings.shape),
        currentCrosshairSettings.color, tostring(isCustomActive))

    if wasCustom and not isCustomActive then
        setAiming(false)
        restoreGameReticle()
    end
end

AddEventHandler('jrs_core:crosshair:updateSettings', function(settings)
    updateCrosshairSettings(settings)
end)

-- Shortcut straight into the HUD editor's Crosshair tab.
local function openCrosshairTab()
    local cfg = crosshairConfig()
    if not cfg or cfg.EnableCommand == false then
        notify(_U('core_edit_crosshair_via_corehud'))
        return
    end
    if not customCrosshairEnabled() then
        notify(_U('core_crosshair_disabled'))
        return
    end
    TriggerEvent('jrs_core:hud:openEditorTab', 'crosshair')
end

local primaryCmd = (Config.JrsCrosshair and Config.JrsCrosshair.Command)
    or (Config.Crosshair and Config.Crosshair.Command)
    or 'jrs_crosshair'

RegisterCommand(primaryCmd, openCrosshairTab, false)

if primaryCmd ~= 'jrs_crosshair' then
    RegisterCommand('jrs_crosshair', openCrosshairTab, false)
end
if primaryCmd ~= 'crosshair' then
    RegisterCommand('crosshair', openCrosshairTab, false)
end

local TOOL_WEAPONS = {
    [GetHashKey('WEAPON_KIT_BINOCULARS')] = true,
    [GetHashKey('WEAPON_KIT_CAMERA')] = true,
    [GetHashKey('WEAPON_FISHINGROD')] = true,
    [GetHashKey('WEAPON_MELEE_LANTERN')] = true,
    [GetHashKey('WEAPON_MELEE_DAVY_LANTERN')] = true,
}

local function isArmedWithCombatWeapon(ped)
    local hasWeapon, weaponHash = GetCurrentPedWeapon(ped, true)
    if not hasWeapon or weaponHash == UNARMED_HASH or weaponHash == 0 then
        hasWeapon, weaponHash = GetCurrentPedWeapon(ped, true, 0, true)
    end
    if not hasWeapon or weaponHash == UNARMED_HASH or weaponHash == 0 then
        return false
    end
    return not TOOL_WEAPONS[weaponHash]
end

local AIM_CONTROLS = { 0xF84FA74F, 0x25066914 }          -- INPUT_AIM, INPUT_VEH_AIM
local ATTACK_CONTROLS = { 0x07CE1E61, 0x07CE1E02 }      -- INPUT_ATTACK, INPUT_ATTACK2

local function anyControlPressed(list)
    for i = 1, #list do
        if IsControlPressed(0, list[i]) or IsDisabledControlPressed(0, list[i]) then
            return true
        end
    end
    return false
end

-- One frame of the custom-reticle logic. Returns nothing; runs inside pcall.
local function customCrosshairFrame()
    local ped = PlayerPedId()
    local pid = PlayerId()

    if not DoesEntityExist(ped) or IsEntityDead(ped) or not isArmedWithCombatWeapon(ped) then
        setAiming(false)
        restoreGameReticle()
        return 'idle'
    end

    local isPressingAim = anyControlPressed(AIM_CONTROLS)
        or callNative(IsPlayerFreeAiming, pid)
        or callNative(IsPlayerTargettingAnything, pid)
        or callNative(IsPedAimingFromCover, ped)

    local isPressingAttack = anyControlPressed(ATTACK_CONTROLS)
    local isShooting = callNative(IsPedShooting, ped)
    local isWeaponReady = callNative(IsPedWeaponReadyToShoot, ped)

    local now = GetGameTimer()
    if isShooting or (isPressingAttack and isWeaponReady) then
        lastShootTime = now
    end
    -- Keep the reticle up through the shot cycle (recoil, hammer, pump).
    local isRecentlyShooting = (now - lastShootTime) < 550

    -- Hide the overlay while looking through a scope.
    local inScope = callNative(IsPlayerInScope, pid) or callNative(IsPedLookingThroughScope, ped)

    setAiming(not inScope and (isPressingAim or isShooting or isRecentlyShooting))

    -- Suppress the base game reticle/dot only while the custom one is in use.
    Citizen.InvokeNative(0x4CC5F2FC1332577F, 1058184710)
    Citizen.InvokeNative(0x4CC5F2FC1332577F, -66088566)
    Citizen.InvokeNative(0x4CC5F2FC1332577F, 0xBB47198C)
end

CreateThread(function()
    while true do
        if not customCrosshairEnabled() or not isCustomActive then
            setAiming(false)
            Wait(350)
        else
            local ok, err = pcall(customCrosshairFrame)
            if not ok then
                setAiming(false)
                if not loopErrorReported then
                    loopErrorReported = true
                    print(('^1[jrs_core:crosshair] frame error (reticle keeps running): %s^7'):format(tostring(err)))
                end
                Wait(250)
            elseif err == 'idle' then
                -- Unarmed / tool in hand: nothing to draw. Drawing a weapon takes
                -- far longer than 100ms, so there is no need to poll every frame.
                Wait(100)
            else
                Wait(0)
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    restoreGameReticle()
    SendNUIMessage({ action = 'jrs_crosshair:visibility', visible = false })
end)
end

-- Source section: client/utilities.lua
do
JRSUtils = JRSUtils or {}

local noSpamTimers = {}

local function normalizeHash(value)
    if type(value) == 'number' then return value end
    return GetHashKey(tostring(value))
end

function JRSUtils.WaitUntil(predicate, timeoutMs, intervalMs)
    if type(predicate) ~= 'function' then return false end

    local timeout = tonumber(timeoutMs) or 10000
    local interval = math.max(0, tonumber(intervalMs) or 10)
    local started = GetGameTimer()

    while not predicate() do
        if timeout >= 0 and (GetGameTimer() - started) >= timeout then
            return false
        end
        Wait(interval)
    end

    return true
end

function JRSUtils.LoadModel(model, timeoutMs)
    local hash = normalizeHash(model)
    if not IsModelValid(hash) then
        return false, hash
    end

    if HasModelLoaded(hash) then
        return true, hash
    end

    RequestModel(hash)
    local loaded = JRSUtils.WaitUntil(function()
        if not HasModelLoaded(hash) then
            RequestModel(hash)
            return false
        end
        return true
    end, timeoutMs or 10000, 10)

    return loaded, hash
end

function JRSUtils.LoadAnimDict(dict, timeoutMs)
    dict = tostring(dict or '')
    if dict == '' or not DoesAnimDictExist(dict) then return false end
    if HasAnimDictLoaded(dict) then return true end

    RequestAnimDict(dict)
    return JRSUtils.WaitUntil(function()
        if not HasAnimDictLoaded(dict) then
            RequestAnimDict(dict)
            return false
        end
        return true
    end, timeoutMs or 10000, 10)
end

function JRSUtils.LoadTextureDict(dict, timeoutMs)
    dict = tostring(dict or '')
    if dict == '' then return false end
    if HasStreamedTextureDictLoaded(dict) then return true end

    RequestStreamedTextureDict(dict, true)
    return JRSUtils.WaitUntil(function()
        if not HasStreamedTextureDictLoaded(dict) then
            RequestStreamedTextureDict(dict, true)
            return false
        end
        return true
    end, timeoutMs or 10000, 10)
end

function JRSUtils.PlayAnimation(ped, anim, timeoutMs)
    ped = tonumber(ped) or PlayerPedId()
    if type(anim) ~= 'table' or not anim.dict or not anim.name then return false end
    if not JRSUtils.LoadAnimDict(anim.dict, timeoutMs) then return false end

    TaskPlayAnim(
        ped,
        anim.dict,
        anim.name,
        tonumber(anim.blendInSpeed) or 1.0,
        tonumber(anim.blendOutSpeed) or 1.0,
        tonumber(anim.duration) or -1,
        tonumber(anim.flag) or 0,
        tonumber(anim.playbackRate) or 1.0,
        false, false, false, '', false
    )

    if anim.keepDict ~= true then
        RemoveAnimDict(anim.dict)
    end

    return true
end

function JRSUtils.GetNearbyPlayers(maxDistance, includeSelf)
    local distanceLimit = tonumber(maxDistance) or 5.0
    local myPlayer = PlayerId()
    local myPed = PlayerPedId()
    local myCoords = GetEntityCoords(myPed)
    local result = {}

    for _, playerId in ipairs(GetActivePlayers()) do
        if includeSelf or playerId ~= myPlayer then
            local ped = GetPlayerPed(playerId)
            if ped ~= 0 and DoesEntityExist(ped) then
                local distance = #(GetEntityCoords(ped) - myCoords)
                if distance <= distanceLimit then
                    result[#result + 1] = {
                        playerId = playerId,
                        serverId = GetPlayerServerId(playerId),
                        ped = ped,
                        distance = distance,
                    }
                end
            end
        end
    end

    table.sort(result, function(a, b)
        return a.distance < b.distance
    end)

    return result
end

function JRSUtils.GetClosestPlayer(maxDistance)
    local players = JRSUtils.GetNearbyPlayers(maxDistance, false)
    return players[1]
end

function JRSUtils.RemoveEntity(entity, releaseModel)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return false end

    local model = GetEntityModel(entity)
    SetEntityAsMissionEntity(entity, true, true)
    DeleteEntity(entity)

    if DoesEntityExist(entity) then
        DeletePed(entity)
    end

    if DoesEntityExist(entity) then
        DeleteObject(entity)
    end

    if releaseModel and model and model ~= 0 then
        SetModelAsNoLongerNeeded(model)
    end

    return not DoesEntityExist(entity)
end

function JRSUtils.NoSpam(key, cooldownMs)
    key = tostring(key or 'default')
    local now = GetGameTimer()
    local cooldown = math.max(0, tonumber(cooldownMs) or 1000)
    local expires = noSpamTimers[key] or 0

    if now < expires then
        return false, expires - now
    end

    noSpamTimers[key] = now + cooldown
    return true, 0
end

function JRSUtils.SetTimeout(delayMs, callback, ...)
    if type(callback) ~= 'function' then return false end
    local args = { ... }
    SetTimeout(math.max(0, tonumber(delayMs) or 0), function()
        callback(table.unpack(args))
    end)
    return true
end

function JRSUtils.Round(number, decimals)
    local value = tonumber(number) or 0
    local mult = 10 ^ (tonumber(decimals) or 0)
    return math.floor(value * mult + 0.5) / mult
end

function JRSUtils.Lerp(a, b, t)
    return (tonumber(a) or 0) + ((tonumber(b) or 0) - (tonumber(a) or 0)) * (tonumber(t) or 0)
end

function JRSUtils.TableLength(value)
    if type(value) ~= 'table' then return 0 end
    local count = 0
    for _ in pairs(value) do count = count + 1 end
    return count
end

function JRSUtils.StartsWith(value, prefix)
    value, prefix = tostring(value or ''), tostring(prefix or '')
    return value:sub(1, #prefix) == prefix
end

function JRSUtils.Split(value, separator)
    value = tostring(value or '')
    separator = tostring(separator or ' ')
    if separator == '' then return { value } end

    local result = {}
    local startAt = 1
    while true do
        local from, to = string.find(value, separator, startAt, true)
        if not from then
            result[#result + 1] = string.sub(value, startAt)
            break
        end
        result[#result + 1] = string.sub(value, startAt, from - 1)
        startAt = to + 1
    end
    return result
end

exports('GetUtilities', function()
    return JRSUtils
end)
end

