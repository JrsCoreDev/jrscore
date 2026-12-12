-- jrs_loadingscreen / client
--
-- Boot flow (loadscreen_manual_shutdown 'yes'):
--   1. The loading page (web/index.html) stays up until THIS file shuts it down.
--   2. With jrs_character present, the page closes only when jrs_character says
--      its selector/creator has actually painted (characterSelectionReady /
--      close), or when a bounded watchdog fires. It never closes on a timer
--      that is shorter than the character UI watchdog.
--   3. Without jrs_character (standalone) the first spawn closes it.
--   4. Closing is idempotent: ShutdownLoadingScreenNui() + ShutdownLoadingScreen()
--      run exactly once, then jrs_character is told (loadingDismissed) so it can
--      take the cursor.

local closed = false
local closing = false
local selectorSkipReady = false
local selectorSkipDeadline = 0
local selectorSkipGeneration = 0
local bootStartedAt = GetGameTimer()

local JRS = Config.JRS or {}

-- Gated trace helper. Errors and watchdog fallbacks print directly.
local function debugPrint(message)
    if Config.Debug then
        print(('[jrs_loadingscreen] %s'):format(message))
    end
end

-- jrs_character reads this to know whether the loading page still owns the
-- cursor. The resource stays 'started' after ShutdownLoadingScreenNui(), so
-- GetResourceState() alone is not a valid test.
exports('IsLoadingScreenActive', function()
    return closed ~= true
end)

local function isResourceStarted(name)
    return type(name) == 'string' and name ~= '' and GetResourceState(name) == 'started'
end

-- The character resource is "in the flow" while it is running OR still about to
-- run (it starts after this resource). Only a missing/stopped resource means a
-- standalone boot.
local function isCharacterFlowExpected()
    local name = JRS.characterResource
    if type(name) ~= 'string' or name == '' then return false end
    local state = GetResourceState(name)
    return state == 'started' or state == 'starting' or state == 'uninitialized'
end

local function isCoreCharacterReady()
    local core = JRS.coreResource
    if not isResourceStarted(core) then return false end
    local ok, ready = pcall(function()
        return exports[core]:IsCharacterReady()
    end)
    return ok and ready == true
end

local function shutdownNow(reason)
    if closed then return end

    selectorSkipReady = false
    selectorSkipDeadline = 0
    selectorSkipGeneration = selectorSkipGeneration + 1
    closed = true
    closing = false

    local closeReason = tostring(reason or 'unknown')
    debugPrint(('closing loading screen (%s)'):format(closeReason))

    -- This resource never owns regular NUI focus; the character selector owns
    -- the cursor from the moment this page is gone.
    pcall(ShutdownLoadingScreenNui)
    pcall(ShutdownLoadingScreen)

    if JRS.characterDismissedEvent and isCharacterFlowExpected() then
        TriggerEvent(JRS.characterDismissedEvent, closeReason)
    end

    -- Never leave the world black behind the page. jrs_character fades in on
    -- the normal path; this covers watchdog / standalone closes where nothing
    -- else will. Bounded: one check, a few seconds after the page is gone.
    CreateThread(function()
        Wait(3000)
        if IsScreenFadedOut() or IsScreenFadingOut() then
            DoScreenFadeIn(500)
        end
    end)
end

local function scheduleShutdown(reason, delayMs)
    if closed or closing then return end
    closing = true

    CreateThread(function()
        local delay = math.max(0, tonumber(delayMs) or 0)
        if delay > 0 then Wait(delay) end
        shutdownNow(reason)
    end)
end

local function notifyCharacterSkipAvailable()
    if not selectorSkipReady or closed then return end
    if not isCharacterFlowExpected() then return end

    local skip = Config.CharacterSkip or {}
    TriggerEvent(JRS.characterSkipShowEvent, {
        label = tostring(skip.buttonText or 'SKIP'),
        seconds = math.max(1, tonumber(skip.autoCloseSeconds) or 60),
        deadline = selectorSkipDeadline,
    })
end

-- Character selection is painted. Handoff events are local (jrs_character uses
-- TriggerEvent), so they are AddEventHandler: nothing on the network can close
-- or skip the screen.
AddEventHandler(JRS.characterSelectionReadyEvent, function(reason)
    if closed then
        if JRS.characterDismissedEvent and isCharacterFlowExpected() then
            TriggerEvent(JRS.characterDismissedEvent, 'already_closed')
        end
        return
    end

    local skip = Config.CharacterSkip or {}

    -- Default flow: the moment the selector confirms it painted, drop the page
    -- and let jrs_character take the cursor (two cursor-owning surfaces at once
    -- is what used to break the pointer). The hold/SKIP flow is opt-in.
    if skip.holdAfterSelectorReady ~= true or skip.enabled ~= true then
        shutdownNow(reason or 'character_selector_ready')
        return
    end

    selectorSkipReady = true
    selectorSkipGeneration = selectorSkipGeneration + 1
    local generation = selectorSkipGeneration
    local seconds = math.max(1, tonumber(skip.autoCloseSeconds) or 60)
    selectorSkipDeadline = GetGameTimer() + math.floor(seconds * 1000)

    notifyCharacterSkipAvailable()

    CreateThread(function()
        while not closed and selectorSkipReady and generation == selectorSkipGeneration do
            local remaining = selectorSkipDeadline - GetGameTimer()
            if remaining <= 0 then
                shutdownNow('character_selector_auto_timeout')
                return
            end
            Wait(math.min(250, math.max(25, remaining)))
        end
    end)
end)

-- SKIP button path: jrs_character NUI -> jrs_character Lua -> this local event.
AddEventHandler(JRS.characterSkipEvent, function(reason)
    if not selectorSkipReady or closed then return end
    shutdownNow(reason or 'character_selector_skip')
end)

-- Primary close signal from jrs_character (creator path / forced recovery).
AddEventHandler(JRS.characterCloseEvent, function(reason)
    shutdownNow(reason or 'jrs_character_ui_ready')
end)

-- Standalone boot (no jrs_character): first spawn closes the page.
AddEventHandler('playerSpawned', function()
    if not isCharacterFlowExpected() then
        scheduleShutdown('standalone_initial_player_spawned', JRS.closeAfterInitialSpawnMs)
    end
end)

local function standaloneBackup(reason)
    return function()
        if not isCharacterFlowExpected() then
            scheduleShutdown(reason, JRS.readyBackupDelayMs)
        end
    end
end

RegisterNetEvent(JRS.coreReadyEvent, standaloneBackup('standalone_jrs_core_ready_backup'))
RegisterNetEvent(JRS.legacyReadyEvent, standaloneBackup('standalone_legacy_ready_backup'))
if JRS.legacyReadyEventLower and JRS.legacyReadyEventLower ~= JRS.legacyReadyEvent then
    RegisterNetEvent(JRS.legacyReadyEventLower, standaloneBackup('standalone_legacy_ready_lower_backup'))
end

-- The player already picked a character / jrs_character reports the player
-- ready: the world is up, there is nothing left to wait for.
RegisterNetEvent(JRS.selectedCharacterEvent, function()
    if selectorSkipReady then return end
    scheduleShutdown('selected_character_backup', 0)
end)

RegisterNetEvent(JRS.finalReadyEvent, function()
    if selectorSkipReady then return end
    scheduleShutdown('jrs_character_ready_backup', 0)
end)

-- This resource restarted while the character is already in the world.
AddEventHandler('onClientResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    if isCoreCharacterReady() then
        scheduleShutdown('resource_started_while_character_ready', 0)
    end
end)

-- Watchdog. Polled once a second so the limit follows the real state of
-- jrs_character instead of whatever it was at script start. Bounded: the page
-- always closes, with a console line when it had to.
CreateThread(function()
    while not closed do
        Wait(1000)
        if not closed and not closing and not selectorSkipReady then
            local elapsed = GetGameTimer() - bootStartedAt
            local characterFlow = isCharacterFlowExpected()
            local limit = characterFlow
                and math.max(15000, tonumber(JRS.characterUiFallbackMs) or 75000)
                or math.max(5000, tonumber(JRS.standaloneWatchdogMs) or 30000)

            if elapsed >= limit then
                if characterFlow then
                    print(('^1[jrs_loadingscreen] character_ui_watchdog_fallback after %dms: jrs_character never reported its selector/creator as painted.^7'):format(elapsed))
                    scheduleShutdown('character_ui_watchdog_fallback', 0)
                else
                    scheduleShutdown('standalone_watchdog_fallback', 0)
                end
            end
        end
    end
end)

if Config.Dev and Config.Dev.enabled then
    RegisterCommand(Config.Dev.forceCloseCommand, function()
        shutdownNow('dev_force_close')
    end, false)
end
