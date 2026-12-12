local Core
local resource = GetCurrentResourceName()
local uiOwner = resource .. ':lottery'
local menu, focused = false, false
local activeStation, snapshot, receivedAt
local busyUntil, lastRefresh = 0, 0
local peds, blips, failedModels = {}, {}, {}
local prompt, group = nil, GetRandomIntInRange(1, 0x7FFFFFFF)
local stopped = false
local worldGeneration, menuGeneration = 0, 0

local function coreApi()
    if GetResourceState('jrs_core') ~= 'started' then Core = nil return nil end
    if not Core then Core = exports.jrs_core:getCoreApi() end
    return Core
end
local function characterReady()
    local api = coreApi()
    return api ~= nil and api.IsCharacterReady() == true
end
local function distance(a, b)
    local x, y, z = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(x * x + y * y + z * z)
end
local function text(value) return CreateVarString(10, 'LITERAL_STRING', value) end

local function closeMenu()
    menuGeneration = menuGeneration + 1
    menu, activeStation, snapshot, receivedAt = false, nil, nil, nil
    SendNUIMessage({ action = 'lottery:close' })
    if focused then
        focused = false
        SetNuiFocus(false, false)
        SetNuiFocusKeepInput(false)
        if GetResourceState('jrs_core') == 'started' then
            exports.jrs_core:ReleaseUI(uiOwner, { manageFocus = false })
        end
    end
end

local function timerLabel()
    if not snapshot then return _U('loading') end
    local remaining = math.max(0, snapshot.seconds - math.floor((GetGameTimer() - receivedAt) / 1000))
    return _U('timer', math.floor(remaining / 60), remaining % 60)
end

local function refreshMenu(initial)
    if not menu or not activeStation then return end
    SendNUIMessage({
        action = initial == true and 'lottery:open' or 'lottery:update',
        session = menuGeneration,
        station = Config.LotteryStations[activeStation].name,
        language = JrsLang.Current(), rtl = JrsLang.IsRTL(JrsLang.Current()),
        title = _U('title'), ready = snapshot ~= nil, busy = GetGameTimer() < busyUntil,
        status = GetGameTimer() < busyUntil and _U('pending') or '',
        stats = {
            jackpot = snapshot and _U('jackpot', snapshot.jackpot) or _U('loading'),
            timer = timerLabel(),
            tickets = snapshot and _U('tickets', snapshot.tickets) or _U('loading'),
            winnings = snapshot and _U('winnings', snapshot.winnings) or _U('loading')
        },
        buttons = {
            buy = _U('buy', snapshot and snapshot.price or Config.TicketPrice),
            claim = _U('claim'), refresh = _U('refresh'), close = _U('close')
        }
    })
end

local function openMenu(index)
    if menu or not Config.LotteryStations[index] or not characterReady() then return end
    if JRSRestraint and JRSRestraint.IsTied() then return end
    if Core.IsUIBusy(uiOwner) then Core.NotifyTip(_U('ui_busy'), 3000) return end
    if not exports.jrs_core:AcquireUI(uiOwner, { focus = true, cursor = true, manageFocus = false, kind = 'lottery' }) then
        Core.NotifyTip(_U('ui_busy'), 3000) return
    end
    if GetResourceState('jrs_inventory') == 'started' then TriggerEvent('jrs_inventory:CloseInv') end
    menuGeneration = menuGeneration + 1
    menu, focused, activeStation = true, true, index
    snapshot, receivedAt, lastRefresh = nil, nil, GetGameTimer()
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(false)
    refreshMenu(true)
    TriggerServerEvent('jrs_lottery:server:status', index)
end

RegisterNUICallback('lotteryReady', function(_, cb)
    refreshMenu(true)
    cb({ ok = true })
end)
RegisterNUICallback('lotteryAction', function(data, cb)
    if type(data) ~= 'table' or not menu or data.session ~= menuGeneration then cb({ ok = false }) return end
    local action = data.action
    if action == 'close' then closeMenu() cb({ ok = true }) return end
    local station = activeStation and Config.LotteryStations[activeStation]
    if not station or not characterReady() or IsEntityDead(PlayerPedId())
        or distance(GetEntityCoords(PlayerPedId()), station.coords) > Config.ServerDistance then
        closeMenu() cb({ ok = false }) return
    end
    if action == 'refresh' then
        lastRefresh = GetGameTimer()
        TriggerServerEvent('jrs_lottery:server:status', activeStation)
        cb({ ok = true }) return
    end
    if action ~= 'buy' and action ~= 'claim' then cb({ ok = false }) return end
    if not snapshot or GetGameTimer() < busyUntil then
        Core.NotifyTip(_U('pending'), 2000) cb({ ok = false }) return
    end
    busyUntil = GetGameTimer() + Config.ActionCooldown
    refreshMenu()
    TriggerServerEvent('jrs_lottery:server:' .. action, activeStation)
    cb({ ok = true })
end)

RegisterNetEvent('jrs_lottery:client:status', function(data)
    if not menu or type(data) ~= 'table' or data.station ~= activeStation or not characterReady() then return end
    snapshot, receivedAt = data, GetGameTimer()
    refreshMenu()
end)


local function deletePed(index)
    local ped = peds[index]
    peds[index] = nil
    if ped and DoesEntityExist(ped) then DeleteEntity(ped) end
end

local function clearWorld()
    for index in pairs(peds) do deletePed(index) end
    for index, blip in pairs(blips) do
        if GetResourceState('jrs_core') == 'started' then
            pcall(function() exports.jrs_core:UnregisterBlip(blip) end)
        end
        if DoesBlipExist(blip) then RemoveBlip(blip) end
        blips[index] = nil
    end
end

local function spawnPed(index, station)
    local generation = worldGeneration
    local hash = GetHashKey(Config.NpcModel)
    if not IsModelValid(hash) then
        failedModels[index] = true
        print('[jrs_lottery] Invalid NPC model: ' .. Config.NpcModel) return
    end
    RequestModel(hash)
    local deadline = GetGameTimer() + Config.ModelLoadTimeout
    while not HasModelLoaded(hash) and GetGameTimer() < deadline and not stopped and generation == worldGeneration do Wait(50) end
    if stopped or generation ~= worldGeneration or not characterReady() then
        SetModelAsNoLongerNeeded(hash)
        return
    end
    if not HasModelLoaded(hash) then
        SetModelAsNoLongerNeeded(hash)
        failedModels[index] = true
        print('[jrs_lottery] NPC model load timed out: ' .. Config.NpcModel)
        return
    end
    local coords = GetEntityCoords(PlayerPedId())
    if distance(coords, station.coords) > Config.NpcSpawnDistance then SetModelAsNoLongerNeeded(hash) return end
    local c = station.coords
    -- RedM ped signature, local (not networked). Outfit variation prevents invisible peds.
    local ped = CreatePed(hash, c.x, c.y, c.z - 1.0, station.heading, false, true, true, true)
    SetModelAsNoLongerNeeded(hash)
    if not ped or ped == 0 or not DoesEntityExist(ped) then failedModels[index] = true return end
    Citizen.InvokeNative(0x283978A15512B2FE, ped, true)
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityVisible(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    FreezeEntityPosition(ped, true)
    peds[index] = ped
end

CreateThread(function()
    prompt = PromptRegisterBegin()
    PromptSetControlAction(prompt, Config.InteractionKey)
    PromptSetText(prompt, text(_UE('open')))
    PromptSetEnabled(prompt, true)
    PromptSetVisible(prompt, true)
    PromptSetStandardMode(prompt, true)
    PromptSetGroup(prompt, group)
    PromptRegisterEnd(prompt)
    while not stopped do
        local sleep, nearest = 750, nil
        if characterReady() then
            local coords = GetEntityCoords(PlayerPedId())
            local best = Config.InteractionDistance
            for index, station in ipairs(Config.LotteryStations) do
                local d = distance(coords, station.coords)
                if d < best then nearest, best = index, d end
            end
            if menu then
                sleep = 250
                if not activeStation or distance(coords, Config.LotteryStations[activeStation].coords) > Config.ServerDistance or IsEntityDead(PlayerPedId())
                    or (JRSRestraint and JRSRestraint.IsTied()) then closeMenu() end
            elseif nearest and not IsEntityDead(PlayerPedId()) and not IsPauseMenuActive() then
                sleep = 0
                PromptSetActiveGroupThisFrame(group, text(_UE('title')))
                if PromptHasStandardModeCompleted(prompt, 0) then openMenu(nearest) end
            end
        elseif menu then closeMenu() end
        Wait(sleep)
    end
end)

CreateThread(function()
    while not stopped do
        if characterReady() then
            local coords = GetEntityCoords(PlayerPedId())
            local generation = worldGeneration
            for index, station in ipairs(Config.LotteryStations) do
                -- Loading a model can yield across a logout/Core restart.
                if generation ~= worldGeneration or not characterReady() then break end
                if Config.LotteryBlips and not blips[index] then
                    local c = station.coords
                    blips[index] = exports.jrs_core:CreateSafeBlip(1664425300, c.x, c.y, c.z, Config.BlipSprite, Config.BlipScale, _UE('title') .. ' — ' .. station.name)
                end
                if peds[index] and not DoesEntityExist(peds[index]) then peds[index] = nil end
                if Config.CreateNPC and not failedModels[index] then
                    local d = distance(coords, station.coords)
                    if d < Config.NpcSpawnDistance and not peds[index] then spawnPed(index, station)
                    elseif d > Config.NpcDespawnDistance and peds[index] then deletePed(index) end
                end
            end
        else clearWorld() end
        Wait(1000)
    end
end)

CreateThread(function()
    while not stopped do
        Wait(1000)
        if menu and activeStation and characterReady() then
            refreshMenu()
            local now = GetGameTimer()
            if now - lastRefresh >= Config.StatusRefresh * 1000 then
                lastRefresh = now
                TriggerServerEvent('jrs_lottery:server:status', activeStation)
            end
        end
    end
end)

local function resetCharacter()
    worldGeneration = worldGeneration + 1
    closeMenu()
    clearWorld()
    failedModels, busyUntil = {}, 0
end
RegisterNetEvent('jrs_core:client:characterUnloaded', resetCharacter)
AddEventHandler('jrs_core:language:changed', refreshMenu)
AddEventHandler('onClientResourceStart', function(name)
    if name == 'jrs_core' then Core = nil end
end)
AddEventHandler('onClientResourceStop', function(name)
    if name == 'jrs_core' then Core = nil resetCharacter() return end
    if name ~= resource then return end
    stopped = true
    resetCharacter()
    if prompt then PromptDelete(prompt) prompt = nil end
end)
