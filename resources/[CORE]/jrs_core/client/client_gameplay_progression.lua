-- JRS client runtime; sections execute in manifest order.

-- Source section: client/job_xp.lua
do
-- =====================================================================
-- jrs_core - PER-JOB XP (client)
-- =====================================================================
-- server/job_xp.lua fires 'jrs_core:jobXpUpdated' after every per-job XP
-- write, but nothing was listening: players earned job levels with no
-- feedback at all, which made the whole 1..100 per-job system invisible.
--
-- This is the receiving end. It only speaks up on an actual level change,
-- so ordinary XP gains stay silent and the chat/toast is not spammed.
-- =====================================================================

local lastLevel = {}   -- job -> last level we told the player about

-- Localized job labels
local JOB_NAMES = {
    lumberjack     = { en = 'Lumberjack',     ar = (JRS_AR.text_fc61c97e6ef6cb3c) },
    woodcutter     = { en = 'Woodcutter',     ar = (JRS_AR.text_fc61c97e6ef6cb3c) },
    mining         = { en = 'Mining',         ar = (JRS_AR.text_9eb630cc3a0b4c9c) },
    miner          = { en = 'Miner',          ar = (JRS_AR.text_7c5914938b7f61d3) },
    fishing        = { en = 'Fishing',        ar = (JRS_AR.text_ee3909784a043dfc) },
    fisherman      = { en = 'Fisherman',      ar = (JRS_AR.text_be79004789601978) },
    hunting        = { en = 'Hunting',        ar = (JRS_AR.text_ff8b5bf503b3e068) },
    hunter         = { en = 'Hunter',         ar = (JRS_AR.text_88edb73beffc9786) },
    herbs          = { en = 'Herbalism',      ar = (JRS_AR.text_6c13847dfb9bfda0) },
    herbalism      = { en = 'Herbalism',      ar = (JRS_AR.text_6c13847dfb9bfda0) },
    farming        = { en = 'Farming',        ar = (JRS_AR.text_1534e9491f3733f4) },
    farmer         = { en = 'Farmer',         ar = (JRS_AR.text_261070b371b5fa54) },
    chicken        = { en = 'Poultry Butcher',ar = (JRS_AR.text_e1037be53751baeb) },
    delivery       = { en = 'Delivery',       ar = (JRS_AR.text_38fd90a4ce4ede38) },
    courier        = { en = 'Courier',        ar = (JRS_AR.text_38fd90a4ce4ede38) },
    surfacecleaner = { en = 'Surface Cleaner',ar = (JRS_AR.text_10a0d7da9dc27590) },
    chimneysweep   = { en = 'Chimney Sweep',  ar = (JRS_AR.text_84511fdd2f1c9cab) },
    metal_detector = { en = 'Metal Detector', ar = (JRS_AR.text_efdee14b3f5e4494) },
    business       = { en = 'Business',       ar = (JRS_AR.text_4821760bec9ec118) },
    crafting       = { en = 'Crafting',       ar = (JRS_AR.text_694141484fd0c50b) },
    fight          = { en = 'Fight Club',     ar = (JRS_AR.text_8f56b43cc0963774) },
    moonshiner     = { en = 'Moonshiner',     ar = (JRS_AR.text_62f7636faa35471b) },
    organizations  = { en = 'Organizations',  ar = (JRS_AR.text_88798f41f684490d) },
    stable         = { en = 'Stable Hand',    ar = (JRS_AR.text_6fa7642360c8803d) },
    trash          = { en = 'Trash Collector',ar = (JRS_AR.text_0cd49168d9fb07bc) },
    beekeeping     = { en = 'Beekeeping',     ar = (JRS_AR.text_2989050d78bc6b60) },
    beekeeper      = { en = 'Beekeeper',      ar = (JRS_AR.text_a5cd25b9bb51b94b) },
    bounty         = { en = 'Bounty Hunter',  ar = (JRS_AR.text_27b0f459b4cdb8c2) },
    bountyhunter   = { en = 'Bounty Hunter',  ar = (JRS_AR.text_27b0f459b4cdb8c2) },
    police         = { en = 'Police',         ar = (JRS_AR.text_a58f6b438f1ae773) },
    sheriff        = { en = 'Sheriff',        ar = (JRS_AR.text_a58f6b438f1ae773) },
    doctor         = { en = 'Doctor',         ar = (JRS_AR.text_03115e6afb936cb0) },
    medic          = { en = 'Medic',          ar = (JRS_AR.text_03115e6afb936cb0) },
    train          = { en = 'Train',          ar = (JRS_AR.text_afa757026fb0e3f6) },
    truck          = { en = 'Truck',          ar = (JRS_AR.text_438ee99f5ccddab5) },
    boat           = { en = 'Boats',          ar = (JRS_AR.text_aa38bc8f55aba268) },
    boats          = { en = 'Boats',          ar = (JRS_AR.text_aa38bc8f55aba268) },
    newspaper      = { en = 'Newspaper',      ar = (JRS_AR.text_ed83ecf270d84973) },
    battlepass     = { en = 'Battle Pass',    ar = (JRS_AR.text_73111c247ea319a7) },
    blacksmith     = { en = 'Blacksmith',     ar = (JRS_AR.text_eb60df0fbf181495) },
}

local function prettyJob(job)
    job = tostring(job or '')
    if job == '' then return 'Job' end
    local key = job:lower():gsub('^jrs_', ''):gsub('^jrs%-', '')
    local isAr = (type(JrsLang) == 'table' and type(JrsLang.Current) == 'function' and JrsLang.Current() == 'ar')
        or (LocalPlayer and LocalPlayer.state and LocalPlayer.state.jrsLanguage == 'ar')

    if isAr then
        if JOB_NAMES[key] and JOB_NAMES[key].ar then return JOB_NAMES[key].ar end
        if Config.JobPerks and Config.JobPerks.Jobs and Config.JobPerks.Jobs[key] and Config.JobPerks.Jobs[key].label_ar then
            return Config.JobPerks.Jobs[key].label_ar
        end
    else
        if JOB_NAMES[key] and JOB_NAMES[key].en then return JOB_NAMES[key].en end
        if Config.JobPerks and Config.JobPerks.Jobs and Config.JobPerks.Jobs[key] and Config.JobPerks.Jobs[key].label then
            return Config.JobPerks.Jobs[key].label
        end
    end

    local name = job:gsub('[_%-]+', ' ')
    return (name:gsub('(%a)([%w]*)', function(a, b) return a:upper() .. b end))
end

local function notify(text, title)
    if type(CoreNotifications) ~= 'table' then return end
    if type(CoreNotifications.NotifyLeft) == 'function' then
        -- Title travels through CoreNotifications.Label, so this picks up the
        -- server branding automatically.
        CoreNotifications.NotifyLeft(title, text, 'menu_textures', 'menu_icon_level_up', 5000, 'COLOR_WHITE')
        return
    end
    if type(CoreNotifications.NotifyRightTip) == 'function' then
        CoreNotifications.NotifyRightTip(text, 5000)
    end
end

-- XP gain toast: same top-right Toast and format as the core XP gain. `gained`
-- and `base` come from the server (never derived from totals on the client).
local function notifyXpGain(job, gained, base)
    if not Config.XpGainNotification then return end
    local amt = math.floor(gained)
    if amt <= 0 then return end
    base = math.floor(tonumber(base) or 0)
    local jobName = prettyJob(job)
    local bonus = amt - base
    local text
    if base > 0 and bonus > 0 then
        local mult = string.format('%.2f', amt / base):gsub('0+$', ''):gsub('%.$', '')
        text = type(_U) == 'function' and _U('core_job_xp_gain_boosted', amt, jobName, base, bonus, mult)
        if not text or text == 'core_job_xp_gain_boosted' then
            text = ('+%d %s XP\nBase %d + Bonus %d (x%s)'):format(amt, jobName, base, bonus, mult)
        end
    else
        text = type(_U) == 'function' and _U('core_job_xp_gain', amt, jobName)
        if not text or text == 'core_job_xp_gain' then
            text = ('+%d %s XP'):format(amt, jobName)
        end
    end
    local title = type(_U) == 'function' and _U('core_xp_gained') or 'XP GAINED'
    pcall(function()
        exports.jrs_core:Toast(text, 'reward', Config.XpNotificationDuration, title, true)
    end)
end

RegisterNetEvent('jrs_core:jobXpUpdated', function(payload)
    if type(payload) ~= 'table' then return end

    local job = tostring(payload.job or '')
    if job == '' then return end

    local data = type(payload.levelData) == 'table' and payload.levelData or {}
    local level = tonumber(data.level)
    if level == nil then return end

    local previous = tonumber(payload.previousLevel) or level

    -- XP gain feedback: only when the server reports a real award (Set/admin
    -- corrections carry no `gained`, so they never toast).
    local gained = tonumber(payload.gained) or 0
    if gained > 0 then notifyXpGain(job, gained, payload.base) end

    -- First message for this job in the session just records where we are; only
    -- a genuine change after that is worth interrupting the player for.
    if lastLevel[job] == nil then
        lastLevel[job] = level
        if level <= previous then return end
    end

    if level > previous and level > (lastLevel[job] or 0) then
        lastLevel[job] = level
        if data.isMaxLevel == true then
            notify((_U('core_job_level_max_reached')):format(prettyJob(job)), _U('core_level_up'))
        else
            notify((_U('core_reached_level')):format(prettyJob(job), level, ''), _U('core_level_up'))
        end
    elseif level < previous then
        -- XP was removed (admin correction), so keep our record honest without
        -- telling the player they levelled.
        lastLevel[job] = level
    end
end)

-- Exposed so a HUD or menu can read the last level it saw without another
-- round trip to the server.
exports('GetLastKnownJobLevel', function(job)
    return lastLevel[tostring(job or '')]
end)
end

-- Source section: client/double_xp.lua
do
local doubleXpReady = false
local doubleXpActive = false
local nextSyncAt = 0
local lastTabSyncAt = 0
local globalState = { active = false, multiplier = 1.0, remainingSeconds = 0 }
local personalState = { active = false, multiplier = 1.0, remainingSeconds = 0 }

local function isCharacterReady()
    if doubleXpReady then return true end
    if LocalPlayer and LocalPlayer.state then
        if LocalPlayer.state.jrsCharacterReady == true or LocalPlayer.state.CharacterReady == true then
            return true
        end
    end
    local ped = PlayerPedId()
    if DoesEntityExist(ped) and not IsEntityDead(ped) and not IsScreenFadedOut() then
        return true
    end
    return false
end

local function hideDoubleXp()
    doubleXpActive = false
    SendNUIMessage({
        action = 'jrsDoubleXP:hide'
    })
end

local function updateCombinedNUI()
    local pActive = personalState.active == true and (tonumber(personalState.remainingSeconds) or 0) > 0
    local gActive = globalState.active == true and (tonumber(globalState.remainingSeconds) or 0) > 0

    if not pActive and not gActive then
        hideDoubleXp()
        return
    end

    doubleXpActive = true

    local chosen = globalState
    local isPersonal = false
    local isCombined = false
    local mult = 1.0

    if pActive and gActive then
        local pMult = tonumber(personalState.multiplier) or 1.0
        local gMult = tonumber(globalState.multiplier) or 1.0
        mult = math.max(pMult, gMult)
        isCombined = false
        if pMult > gMult then
            chosen = personalState
            isPersonal = true
        else
            chosen = globalState
            isPersonal = false
        end
    elseif pActive then
        isPersonal = true
        mult = tonumber(personalState.multiplier) or 1.0
        chosen = personalState
    else
        mult = tonumber(globalState.multiplier) or 1.0
        chosen = globalState
    end

    SendNUIMessage({
        action = 'jrsDoubleXP:set',
        active = true,
        multiplier = mult,
        remainingSeconds = math.max(0, math.floor(tonumber(chosen.remainingSeconds) or 0)),
        durationSeconds = math.max(0, math.floor(tonumber(chosen.durationSeconds or chosen.remainingSeconds) or 0)),
        endsAt = tonumber(chosen.endsAt) or 0,
        isPersonal = isPersonal,
        isCombined = isCombined,
    })
end

local function requestDoubleXpState(force)
    if not isCharacterReady() then return end
    local now = GetGameTimer()
    if force then
        if now < lastTabSyncAt + 3000 then return end
        lastTabSyncAt = now
    else
        if now < nextSyncAt then return end
    end
    TriggerServerEvent('jrs_core:requestDoubleXpState')
    TriggerServerEvent('jrs_core:requestPersonalXpState')
    nextSyncAt = now + 20000
end

RegisterNetEvent('jrs_core:client:requestDoubleXp', function()
    requestDoubleXpState(true)
end)

RegisterNetEvent('jrs_core:doubleXpState', function(state)
    state = type(state) == 'table' and state or {}
    globalState = {
        active = state.active == true and (tonumber(state.remainingSeconds) or 0) > 0,
        multiplier = tonumber(state.multiplier) or 1.0,
        remainingSeconds = math.max(0, math.floor(tonumber(state.remainingSeconds) or 0)),
        durationSeconds = math.max(0, math.floor(tonumber(state.durationSeconds) or 0)),
        endsAt = tonumber(state.endsAt) or 0,
    }
    updateCombinedNUI()
end)

RegisterNetEvent('jrs_core:personalXpState', function(state)
    state = type(state) == 'table' and state or {}
    personalState = {
        active = state.active == true and (tonumber(state.remainingSeconds) or 0) > 0,
        multiplier = tonumber(state.multiplier) or 1.0,
        remainingSeconds = math.max(0, math.floor(tonumber(state.remainingSeconds) or 0)),
        durationSeconds = math.max(0, math.floor(tonumber(state.durationSeconds or state.remainingSeconds) or 0)),
        endsAt = tonumber(state.endsAt) or 0,
    }
    updateCombinedNUI()
end)

local function markReady()
    doubleXpReady = true
    requestDoubleXpState(true)
end

RegisterNetEvent('jrs_core:client:characterReady', markReady)
RegisterNetEvent('jrs:isPlayerready', markReady)
RegisterNetEvent('jrs:isPlayerReady', markReady)
RegisterNetEvent('jrscore:sett', markReady)

RegisterNetEvent('jrs_core:client:characterUnloaded', function()
    doubleXpReady = false
    hideDoubleXp()
end)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    Wait(500)
    doubleXpReady = isCharacterReady()
    requestDoubleXpState(true)
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    hideDoubleXp()
end)

CreateThread(function()
    while true do
        local readyNow = isCharacterReady()

        if readyNow and not doubleXpReady then
            doubleXpReady = true
            requestDoubleXpState(true)
        elseif not readyNow and doubleXpReady then
            doubleXpReady = false
            hideDoubleXp()
        elseif readyNow and doubleXpActive and GetGameTimer() >= nextSyncAt then
            requestDoubleXpState(false)
        end

        Wait(doubleXpActive and 1000 or 2500)
    end
end)
end

-- Source section: client/character_ready.lua
do
local ready = false

local function refreshFromState()
    if not LocalPlayer or not LocalPlayer.state then
        ready = false
        return false
    end

    local state = LocalPlayer.state
    -- If the character gate (creator / selector) is active, identity is not loaded
    if state.jrsCharacterGate == true or state.jrsCharacterReady == false then
        ready = false
        return false
    end

    ready = (state.CharacterReady == true)
    return ready
end

RegisterNetEvent("jrs_core:client:characterLoaded", function(charId)
    ready = true
    TriggerEvent("jrs_core:characterLoaded", charId)
end)

RegisterNetEvent("jrs_core:client:characterReady", function(charId)
    ready = true
    TriggerEvent("jrs_core:characterReady", charId)
end)

RegisterNetEvent("jrs_core:client:characterUnloaded", function(reason)
    ready = false
    TriggerEvent("jrs_core:characterUnloaded", reason)
end)

AddStateBagChangeHandler("CharacterReady", nil, function(bagName, _, value)
    if bagName == ("player:%s"):format(GetPlayerServerId(PlayerId())) then
        ready = refreshFromState()
    end
end)

AddStateBagChangeHandler("jrsCharacterGate", nil, function(bagName, _, value)
    if bagName == ("player:%s"):format(GetPlayerServerId(PlayerId())) then
        ready = refreshFromState()
    end
end)

AddStateBagChangeHandler("jrsCharacterReady", nil, function(bagName, _, value)
    if bagName == ("player:%s"):format(GetPlayerServerId(PlayerId())) then
        ready = refreshFromState()
    end
end)

exports("IsCharacterReady", function()
    return refreshFromState()
end)

exports("WaitForCharacterReady", function(timeoutMs)
    local deadline = GetGameTimer() + math.max(0, tonumber(timeoutMs) or 10000)
    while not refreshFromState() and GetGameTimer() < deadline do
        Wait(50)
    end
    return ready
end)

CreateThread(refreshFromState)


RegisterNetEvent('jrs_core:client:jobChanged', function(job, grade)
    TriggerEvent('jrs_core:jobChanged', job, grade)
end)

RegisterNetEvent('jrs_core:client:dutyChanged', function(state, job)
    TriggerEvent('jrs_core:dutyChanged', state == true, job)
end)

RegisterNetEvent('jrs_core:client:skillLevelChanged', function(skill, newLevel, oldLevel)
    TriggerEvent('jrs_core:skillLevelChanged', skill, newLevel, oldLevel)
end)

exports('GetCharacterStateLocal', function()
    local state = LocalPlayer and LocalPlayer.state or {}
    return {
        ready = state.CharacterReady == true,
        charIdentifier = state.CharacterId,
        identifier = state.CharacterIdentifier,
        firstname = state.FirstName,
        lastname = state.LastName,
        job = state.Job,
        jobGrade = state.JobGrade,
        jobLabel = state.JobLabel,
        onDuty = state.OnDuty == true,
        gender = state.Gender,
    }
end)
end

-- Source section: client/gameplay.lua
do
local gameplay = Config.Gameplay or {}
local PLAYER_GROUP = GetHashKey('PLAYER')
local characterReady = false
local lastPvpPed = 0
local currentPvp = gameplay.PVP ~= false
local lastPvpToggleAt = 0
local lastCombatAt = 0
-- True while someone shares the local player's mount/vehicle (set by the shared
-- rides thread below). applyPvp must not turn PLAYER<->PLAYER hostile then, or
-- leaving a safe zone (PVP restored) throws the co-rider off for up to 300 ms.
local sharingRide = false

-- Track entity damage to detect active combat for anti-abuse
AddEventHandler('gameEventTriggered', function(name, args)
    if name == 'CEventNetworkEntityDamage' then
        local victim = args[1]
        local attacker = args[2]
        local ped = PlayerPedId()
        if victim == ped or attacker == ped then
            lastCombatAt = GetGameTimer()
        end
    end
end)

local function isInCombat()
    local durationMs = (tonumber(gameplay.PVPCombatDuration) or 10) * 1000
    return (GetGameTimer() - lastCombatAt) < durationMs
end

-- PVP HUD idle fade: shared with the movement-polling thread further down so
-- an explicit state change (toggle, respawn, admin override) always wakes
-- the icon back up immediately instead of waiting on the next poll.
local pvpHudHidden = false
local pvpHudIdleSince = nil

local function wakePvpHud()
    pvpHudIdleSince = nil
    if pvpHudHidden then
        pvpHudHidden = false
        SendNUIMessage({ action = 'setPvpIdle', idle = false })
    end
end

local function applyPvp(state, silent)
    if state ~= nil then
        currentPvp = state == true
    end
    local ped = PlayerPedId()
    if ped and ped ~= 0 then
        SetPedRelationshipGroupHash(ped, PLAYER_GROUP)
    end
    NetworkSetFriendlyFireOption(currentPvp)
    SetRelationshipBetweenGroups((currentPvp and not sharingRide) and 5 or 1, PLAYER_GROUP, PLAYER_GROUP)
    lastPvpPed = ped

    -- Replicate state bag for instant access across scripts and server
    if LocalPlayer and LocalPlayer.state then
        LocalPlayer.state:set('jrsPvp', currentPvp, true)
    end

    -- Update JRS Core HUD (if enabled)
    local pvpHudCfg = gameplay.PVPHud or {}
    if pvpHudCfg.Enabled ~= false then
        SendNUIMessage({ action = 'setPvpState', enabled = currentPvp })
        wakePvpHud()
    end

    -- Native JRS Core event notification
    TriggerEvent('jrs_core:client:pvpChanged', currentPvp)
    TriggerEvent('jrs_metabolism:client:updatePvp', currentPvp)

    -- PVP ON/OFF toast removed on request; state is still shown on the HUD
    -- and broadcast via jrs_core:client:pvpChanged + the jrsPvp state bag.
end

local function togglePvp()
    if gameplay.PVPToggle == false then
        if CoreNotifications and CoreNotifications.NotifyRightTip then
            CoreNotifications.NotifyRightTip(_U('pvp_toggle_disabled'), 4000)
        end
        return currentPvp
    end

    -- Prevent toggling PVP ON while inside a safe zone
    if not currentPvp then
        local inSafeZone = false
        if GetResourceState('jrs_safezone') == 'started' then
            pcall(function()
                inSafeZone = exports['jrs_safezone']:IsSafeZoneActive()
            end)
        end
        if inSafeZone or (LocalPlayer and LocalPlayer.state and (LocalPlayer.state.safezoneBlockWeapons == true or LocalPlayer.state.inSafeZone == true)) then
            if CoreNotifications and CoreNotifications.NotifyRightTip then
                CoreNotifications.NotifyRightTip((JRS_AR.text_e8aa852d96a6a89a), 4000)
            end
            return currentPvp
        end
    end

    local now = GetGameTimer()
    local cooldownMs = (tonumber(gameplay.PVPCooldown) or 5) * 1000
    if (now - lastPvpToggleAt) < cooldownMs then
        local remaining = math.ceil((cooldownMs - (now - lastPvpToggleAt)) / 1000)
        local msg = string.format(_U('pvp_cooldown'), remaining)
        if CoreNotifications and CoreNotifications.NotifyRightTip then
            CoreNotifications.NotifyRightTip(msg, 3000)
        end
        return currentPvp
    end

    -- Prevent disabling PVP while in combat
    if currentPvp and gameplay.PVPBlockInCombat ~= false and isInCombat() then
        if CoreNotifications and CoreNotifications.NotifyRightTip then
            CoreNotifications.NotifyRightTip(_U('pvp_combat_blocked'), 4000)
        end
        return currentPvp
    end

    lastPvpToggleAt = now
    applyPvp(not currentPvp, false)
    return currentPvp
end

-- ===================================================================
-- JRS PVP Network Events & Command (Pure JRS)
-- ===================================================================
RegisterNetEvent('jrs_core:client:setPvp', function(state, silent)
    applyPvp(state == true, silent == true)
end)

RegisterNetEvent('jrs_core:client:togglePvp', function()
    togglePvp()
end)

local pvpCommand = gameplay.CommandOnOffPVP or 'pvp'
RegisterCommand(pvpCommand, function()
    togglePvp()
end, false)

CreateThread(function()
    TriggerEvent('chat:addSuggestion', '/' .. pvpCommand, _U('pvp_command_desc'))
end)

local function applyAbilities()
    Citizen.InvokeNative(0xA63FCAD3A6FEC6D2, PlayerId(), gameplay.EagleEye ~= false)
    Citizen.InvokeNative(0x95EE1DEE1DCD9070, PlayerId(), gameplay.DeadEye == true)
end

local function applyRechargeOverrides()
    local health = gameplay.HealthRecharge
    if health and health.Override then
        local multiplier = tonumber(health.Multiplier) or 0.0
        Citizen.InvokeNative(0x8899C244EBCF70DE, PlayerId(), multiplier)
    end

    local stamina = gameplay.StaminaRecharge
    if stamina and stamina.Override then
        local multiplier = tonumber(stamina.Multiplier) or 0.0
        Citizen.InvokeNative(0xFECA17CF3343694B, PlayerId(), multiplier)
    end
end

local function applyCoreVisibility()
    if gameplay.HidePlayerCores then
        for index = 0, 5 do
            Citizen.InvokeNative(0xC116E6DF68DCE667, index, 2)
        end
    end

    if gameplay.HideHorseCores then
        for index = 6, 11 do
            Citizen.InvokeNative(0xC116E6DF68DCE667, index, 2)
        end
    end

    if gameplay.HideDeadEyeCoreOnly then
        Citizen.InvokeNative(0xC116E6DF68DCE667, 2, 2)
        Citizen.InvokeNative(0xC116E6DF68DCE667, 3, 2)
    end
end

local function applyStaticSettings()
    applyPvp()
    applyAbilities()
    applyRechargeOverrides()
    applyCoreVisibility()
end

AddEventHandler('onClientResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    CreateThread(function()
        Wait(250)
        applyStaticSettings()
    end)
end)

local function onCharacterLoaded()
    characterReady = true
    applyStaticSettings()
end

RegisterNetEvent('jrs_core:client:characterReady', onCharacterLoaded)
RegisterNetEvent('jrs_core:client:characterLoaded', onCharacterLoaded)
RegisterNetEvent('jrs:SelectedCharacter', onCharacterLoaded)

RegisterNetEvent('jrs_core:client:characterUnloaded', function()
    characterReady = false
end)

-- Combat flags and aim behavior. The loop sleeps when no per-frame setting is enabled.
CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local disableF4ItemWheel = gameplay.DisableF4ItemWheel == true
        local needsFrameLoop = gameplay.DisableAutoAim == true or disableF4ItemWheel

        local isReady = characterReady or (LocalPlayer and LocalPlayer.state and (LocalPlayer.state.CharacterReady == true or LocalPlayer.state.jrsCharacterReady == true))
        -- A respawn replaces the player ped. Reapply PVP so the configured
        -- relationship is never lost after death or character switching.
        if isReady and ped ~= 0 and ped ~= lastPvpPed then
            applyPvp()
        end

        if gameplay.DisableHeadshots then
            SetPedConfigFlag(ped, 263, true)
        end

        if gameplay.DisableGrapples then
            SetPedConfigFlag(ped, 169, true)
        end

        if gameplay.DisableMeleeTakeDowns then
            SetPedConfigFlag(ped, 340, true)
        end

        if gameplay.DisableAutoAim then
            Citizen.InvokeNative(0xD66A941F401E7302, 3)
            Citizen.InvokeNative(0x19B4F71703902238, 3)
        end

        -- F4 is the native keyboard shortcut for the item/quick-select wheel.
        -- Disable the F4 control itself instead of the wheel action so TAB remains untouched.
        if disableF4ItemWheel then
            local f4Control = tonumber(gameplay.F4ControlHash) or 0x1F6D95E5
            Citizen.InvokeNative(0xFE99B66D079CF6BC, 0, f4Control, true) -- DISABLE_CONTROL_ACTION
        end

        if characterReady then
            applyRechargeOverrides()
        end

        Wait(needsFrameLoop and 0 or 1000)
    end
end)

-- Fades the PVP HUD icon out once the player has stood still for a few
-- seconds (same idea as the compass) and brings it back the instant they
-- move again. Polls at 500ms since sub-second precision isn't needed here.
local pvpHud = gameplay.PVPHud or {}
if pvpHud.Enabled ~= false and pvpHud.IdleFade ~= false then
    CreateThread(function()
        local idleMs = math.max(1, tonumber(pvpHud.IdleFadeSeconds) or 5) * 1000
        local moveThreshold = 0.15 -- metres between polls counted as "moved"
        local lastCoords = nil

        while true do
            Wait(500)
            if characterReady then
                local ped = PlayerPedId()
                if ped ~= 0 then
                    local coords = GetEntityCoords(ped)
                    local moved = lastCoords == nil or #(coords - lastCoords) > moveThreshold
                    lastCoords = coords

                    if moved then
                        wakePvpHud()
                    else
                        pvpHudIdleSince = pvpHudIdleSince or GetGameTimer()
                        if not pvpHudHidden and (GetGameTimer() - pvpHudIdleSince) >= idleMs then
                            pvpHudHidden = true
                            SendNUIMessage({ action = 'setPvpIdle', idle = true })
                        end
                    end
                end
            end
        end
    end)
end

local mercyKill = gameplay.MercyKill or {}
if mercyKill.Enabled then
    CreateThread(function()
        local interval = math.max(1000, tonumber(mercyKill.RefreshIntervalMs) or 30000)
        while true do
            if type(SetPlayerCanMercyKill) == 'function' then
                SetPlayerCanMercyKill(PlayerId(), true)
            end
            Wait(interval)
        end
    end)
end

local disabledPrompts = gameplay.DisabledPromptTypes or {}
if disabledPrompts.Enabled and type(disabledPrompts.Types) == 'table' then
    CreateThread(function()
        while true do
            Wait(0)
            for _, promptType in ipairs(disabledPrompts.Types) do
                Citizen.InvokeNative(0xFC094EF26DD153FA, tonumber(promptType))
            end
        end
    end)
end

local focus = gameplay.PlayerFocus or {}
if focus.Enabled then
    CreateThread(function()
        local interval = math.max(100, tonumber(focus.UpdateIntervalMs) or 500)
        local text = tostring(focus.Text or 'STRANGER')
        local mode = string.upper(tostring(focus.Mode or 'TEXT'))

        while true do
            for _, playerId in ipairs(GetActivePlayers()) do
                if playerId ~= PlayerId() then
                    local ped = GetPlayerPed(playerId)
                    if ped ~= 0 and DoesEntityExist(ped) and type(SetPedPromptName) == 'function' then
                        if mode == 'ID' then
                            SetPedPromptName(ped, ('%s %s'):format(text, GetPlayerServerId(playerId)))
                        else
                            SetPedPromptName(ped, text)
                        end
                    end
                end
            end
            Wait(interval)
        end
    end)
end

-- ============================================================================
-- Vehicle & Wagon Camera Zoom Fix
-- ============================================================================
-- In RedM, switching to first-person inside wagons or vehicles clips through the
-- player body, spins or jitters wildly, and completely corrupts the camera/aiming.
-- This thread keeps the follow camera out of first person inside vehicles/wagons.
-- Weapon/scope zoom is never blocked: the scope view is its own camera, and the
-- follow-cam mode is only corrected while the player is NOT aiming, so resetting
-- it can never yank the player out of a scope mid-zoom.
local function callSafe(fn, ...)
    if fn == nil then return nil end
    local ok, result = pcall(fn, ...)
    if ok then return result end
    return nil
end

local function isAimingNow(pid)
    local aiming = callSafe(IsPlayerFreeAiming, pid)
    return aiming == true or aiming == 1
        or IsControlPressed(0, 0x25066914) -- INPUT_VEH_AIM
        or IsControlPressed(0, 0xF84FA74F) -- INPUT_AIM
end

CreateThread(function()
    while true do
        local ped = PlayerPedId()
        if DoesEntityExist(ped) and IsPedInAnyVehicle(ped, false) then
            if not isAimingNow(PlayerId()) then
                callSafe(DisableFirstPersonCamThisFrame)

                -- If the camera is currently in first-person mode (4), reset to third-person
                if callSafe(GetFollowVehicleCamViewMode) == 4 then
                    callSafe(SetFollowVehicleCamViewMode, 1)
                end
                if callSafe(GetFollowPedCamViewMode) == 4 then
                    callSafe(SetFollowPedCamViewMode, 1)
                end
            end

            Wait(0)
        else
            Wait(350)
        end
    end
end)

exports('ApplyGameplaySettings', applyStaticSettings)
exports('TogglePVP', togglePvp)
exports('TogglePvp', togglePvp)
exports('SetPVP', function(state, silent)
    applyPvp(state == true, silent == true)
end)
exports('SetPvp', function(state, silent)
    applyPvp(state == true, silent == true)
end)
exports('IsPvpEnabled', function()
    return currentPvp
end)
exports('GetPvpState', function()
    return currentPvp
end)
exports('IsInCombat', function()
    return isInCombat()
end)

-- Police ties: with PVP off the PLAYER group "respects" itself, so a lasso
-- cannot catch anyone. While an on-duty officer is within reach (or the local
-- player is the officer) the relationship is made hostile; it is restored to
-- the PVP setting as soon as no officer is close.
CreateThread(function()
    local officerOverride = false
    while true do
        Wait(500)
        if not currentPvp then
            local need = false
            local me = PlayerPedId()
            local selfState = LocalPlayer and LocalPlayer.state
            local selfOfficer = selfState and (selfState.policeDuty == true or selfState.isPolice == true)
            local myCoords = GetEntityCoords(me)
            for _, pid in ipairs(GetActivePlayers()) do
                if pid ~= PlayerId() then
                    local other = GetPlayerPed(pid)
                    if other ~= 0 and #(GetEntityCoords(other) - myCoords) <= 8.0 then
                        local st = Player(GetPlayerServerId(pid)).state
                        if selfOfficer or (st and (st.policeDuty == true or st.isPolice == true)) then
                            need = true
                            break
                        end
                    end
                end
            end
            if need ~= officerOverride then
                officerOverride = need
                SetRelationshipBetweenGroups(need and 5 or 1, PLAYER_GROUP, PLAYER_GROUP)
            end
        elseif officerOverride then
            officerOverride = false
        end
    end
end)

-- Shared rides: a hostile PLAYER<->PLAYER relationship (PVP on, or reset by
-- another script) makes the game throw a second player off your horse, wagon,
-- boat or ship. While anyone shares or is boarding the local player's mount or
-- vehicle the relationship is held at "respect" (the vanilla behaviour), and
-- afterwards it goes back to the PVP setting. Damage is unaffected: friendly
-- fire follows NetworkSetFriendlyFireOption.
CreateThread(function()
    while true do
        Wait(150)
        local me = PlayerPedId()
        local mount = IsPedOnMount(me) and GetMount(me) or 0
        local veh = GetVehiclePedIsIn(me, false)
        local shared = false
        if mount ~= 0 or (veh and veh ~= 0) then
            local myCoords = GetEntityCoords(me)
            for _, pid in ipairs(GetActivePlayers()) do
                if pid ~= PlayerId() then
                    local other = GetPlayerPed(pid)
                    if other ~= 0 and #(GetEntityCoords(other) - myCoords) <= 6.0 then
                        local om = IsPedOnMount(other) and GetMount(other) or 0
                        local ov = GetVehiclePedIsIn(other, false)
                        if (mount ~= 0 and om == mount) or (veh and veh ~= 0 and ov == veh)
                            or #(GetEntityCoords(other) - myCoords) <= 3.5 then
                            shared = true
                            break
                        end
                    end
                end
            end
        end
        if shared then
            sharingRide = true
            SetRelationshipBetweenGroups(1, PLAYER_GROUP, PLAYER_GROUP)
        elseif sharingRide then
            sharingRide = false
            SetRelationshipBetweenGroups(currentPvp and 5 or 1, PLAYER_GROUP, PLAYER_GROUP)
        end
    end
end)
end

-- Source section: client/gamepad.lua
do
-- jrs_core controller support: input-device tracking, no lock-on aim assist,
-- and the policy/diagnostics side of shared/pad_guard.lua (see config/gamepad.lua).

local padCfg = Config.Gamepad or {}
local aimCfg = padCfg.AimAssist or {}
local guardCfg = padCfg.PadGuard or {}

local usingPad = false
local padDiag = false

local function isTrue(v)
    return v == true or (type(v) == 'number' and v ~= 0)
end

local function readUsingPad()
    return not isTrue(IsUsingKeyboardAndMouse(0))
end

local function guardPolicy()
    local resources = {}
    for resource, controls in pairs(guardCfg.Resources or {}) do
        local normalized = {}
        for hash, mode in pairs(controls) do
            if mode == 'hold' or mode == 'block' or mode == 'double' then
                normalized[hash & 0xFFFFFFFF] = mode
            end
        end
        resources[resource] = normalized
    end
    local uiCfg = padCfg.UI or {}
    return {
        enabled = guardCfg.Enabled ~= false,
        holdMs = tonumber(guardCfg.HoldMs) or 600,
        doubleTapMs = tonumber(guardCfg.DoubleTapMs) or 350,
        resources = resources,
        diag = padDiag,
        ui = {
            enabled = uiCfg.Enabled ~= false,
            cursorSpeed = tonumber(uiCfg.CursorSpeed) or 1.0,
            scrollSpeed = tonumber(uiCfg.ScrollSpeed) or 1.0,
        },
    }
end

local function broadcastPolicy()
    TriggerEvent('jrs_core:padGuard:policy', guardPolicy())
end

exports('IsUsingGamepad', function() return usingPad end)
exports('GetInputDevice', function() return usingPad and 'pad' or 'kbm' end)
exports('GetPadGuardPolicy', guardPolicy)

-- Resources that start after core ask for the policy once pad_guard.lua loads.
AddEventHandler('jrs_core:padGuard:request', broadcastPolicy)

RegisterCommand('paddiag', function()
    padDiag = not padDiag
    print(('[pad-guard] diagnostics %s - press controller buttons and watch F8 for "[pad-guard] fired" lines.'):format(padDiag and 'ON' or 'OFF'))
    broadcastPolicy()
end, false)

-- Input device watcher. Everything else reads the export / state bag / event.
CreateThread(function()
    while true do
        local nowPad = readUsingPad()
        if nowPad ~= usingPad then
            usingPad = nowPad
            if LocalPlayer and LocalPlayer.state and type(LocalPlayer.state.set) == 'function' then
                LocalPlayer.state:set('jrsInputDevice', usingPad and 'pad' or 'kbm', false)
            end
            TriggerEvent('jrs_core:inputDeviceChanged', usingPad and 'pad' or 'kbm')
        end
        Wait(250)
    end
end)

-- Lock-on & Free Aim handling:
-- Targeting mode 3 (Free Aim) is enforced per frame in client/gameplay.lua
-- when Config.Gameplay.DisableAutoAim is on. Free Aim natively removes all aim-assist / auto-aim snap
-- on both controller and mouse & keyboard.
-- SetPlayerLockon must remain enabled (true) so the engine can smoothly transition into
-- over-the-shoulder aim zoom, crosshair reticle, and bow/gun zoom.
-- Lock-on is only touched on a state change of our own. Forcing it back to true
-- every second undid jrs_metabolism (water) and jrs_theftsystem (grenades), which
-- switch lock-on off for the length of their action.
CreateThread(function()
    local friendlyApplied = false
    local weDisabled = false
    SetPlayerLockon(PlayerId(), true)

    while true do
        local wait = 1000
        local player = PlayerId()
        local ped = PlayerPedId()

        if aimCfg.DisableFriendlyLockon ~= false and not friendlyApplied then
            pcall(SetLockonToFriendlyPlayers, player, false)
            friendlyApplied = true
        end

        if aimCfg.DisableLockonWhenArmed == true and ped ~= 0 and isTrue(IsPedArmed(ped, 4)) then
            SetPlayerLockon(player, false)
            weDisabled = true
            wait = 0
        elseif weDisabled then
            SetPlayerLockon(player, true)
            weDisabled = false
        end

        Wait(wait)
    end
end)

AddEventHandler('playerSpawned', function()
    -- Ensure player lock-on is restored so aim zoom works after respawn
    SetPlayerLockon(PlayerId(), true)
    if aimCfg.DisableFriendlyLockon ~= false then
        pcall(SetLockonToFriendlyPlayers, PlayerId(), false)
    end
end)

AddEventHandler('onClientResourceStart', function(resource)
    if resource == GetCurrentResourceName() then
        SetPlayerLockon(PlayerId(), true)
        broadcastPolicy()
    end
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    SetPlayerLockon(PlayerId(), true)
    -- Guards keep their last policy otherwise; switch them off until core is back.
    TriggerEvent('jrs_core:padGuard:policy', { enabled = false, holdMs = 600, resources = {}, diag = false, ui = { enabled = false } })
end)

-- Universal NUI Gamepad Isolation:
-- While ANY NUI page has focus and the player is on a controller, the pad must not
-- also drive the character (in RedM NUI focus does not swallow pad input, so A/B/X
-- in a menu jumped, punched, whistled...). All gameplay actions are disabled, but:
--   * FRONTEND_* stays enabled (except Start/pause) so scripts that close their UI
--     from Lua on FRONTEND_CANCEL etc. still work on the pad.
--   * UIs opened with SetNuiFocusKeepInput(true) are meant to be walked with, so
--     they are left alone (same as on keyboard).
--   * SetPlayerControl is NOT touched: toggling it back on when a menu closed
--     unfroze players that another script had frozen (creator, cuffs, cutscenes).
--   * After the page closes, the button that closed it is usually still down, and
--     the game would read it as a fresh B = melee / A = jump. Action buttons stay
--     blocked until every face/trigger button is released (max 1 s); moving and
--     looking come back instantly.
local FRONTEND_KEEP = {
    0xC7B5340A, 0x156F7119, 0x6DB8C62F, 0x7C0162C0, -- accept, cancel, X, Y
    0x6319DB71, 0x05CA7C52, 0xA65EBAB4, 0xDEB34313, -- d-pad
    0xE885EF16, 0x17BEC168, 0x51104035, 0x6FED71BC, -- LB, RB, LT, RT
    0x4A60E6E2, 0x2A111956, 0xB6494F37,             -- select, LS, RS
}
local MOVE_LOOK = { 0x4D8FB4C1, 0xFDA83190, 0xA987235F, 0xD2047988 }
local HELD_CHECK = {
    0xC7B5340A, 0x156F7119, 0x6DB8C62F, 0x7C0162C0,
    0xE885EF16, 0x17BEC168, 0x51104035, 0x6FED71BC,
}

local function nuiKeepsInput()
    if type(IsNuiFocusKeepingInput) ~= 'function' then return false end
    local ok, keep = pcall(IsNuiFocusKeepingInput)
    return ok and isTrue(keep)
end

local function anyPadButtonHeld()
    for i = 1, #HELD_CHECK do
        if isTrue(IsDisabledControlPressed(0, HELD_CHECK[i])) or isTrue(IsControlPressed(0, HELD_CHECK[i])) then
            return true
        end
    end
    return false
end

CreateThread(function()
    local locked = false
    local releaseUntil = 0
    while true do
        if isTrue(IsNuiFocused()) and usingPad and not nuiKeepsInput() then
            locked = true
            DisableAllControlActions(0)
            DisableAllControlActions(1)
            DisableAllControlActions(2)
            for i = 1, #FRONTEND_KEEP do
                EnableControlAction(0, FRONTEND_KEEP[i], true)
                EnableControlAction(2, FRONTEND_KEEP[i], true)
            end
            Wait(0)
        elseif locked then
            -- Page just closed: swallow the still-held button, keep walking/looking.
            if releaseUntil == 0 then releaseUntil = GetGameTimer() + 1000 end
            if anyPadButtonHeld() and GetGameTimer() < releaseUntil then
                DisableAllControlActions(0)
                for i = 1, #MOVE_LOOK do
                    EnableControlAction(0, MOVE_LOOK[i], true)
                end
                Wait(0)
            else
                locked = false
                releaseUntil = 0
            end
        else
            Wait(100)
        end
    end
end)
end

-- Source section: client/network_guard.lua
do
CreateThread(function()
    while true do
        local c = Config.NetworkGuard or {}
        if c.Enabled == true then
            TriggerServerEvent('jrs_core:networkGuard:heartbeat')
            Wait(math.max(1000, tonumber(c.HeartbeatIntervalMs) or 5000))
        else
            Wait(5000)
        end
    end
end)
end

