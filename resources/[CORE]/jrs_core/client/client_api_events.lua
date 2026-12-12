-- JRS client runtime; sections execute in manifest order.

-- Source section: client/api.lua
do
ClientRPC = {
    Callback = {
        TriggerAsync = function(name, callback, ...)
            local ticket = generateTicket()
            addCallbackResolution(name, ticket, function(...)
                callback(...)
                removeCallbackResolution(name, ticket)
            end)
            TriggerServerEvent("jrs:triggercallback", name, ticket, ...)
        end
    }
}

local CoreProgressState = {
    active = false,
    progress = 0,
    description = '',
    brand = nil,
    serial = 0
}

function CancelProgressBar()
    if not CoreProgressState.active then return end
    CoreProgressState.active = false
    CoreProgressState.serial = CoreProgressState.serial + 1
    SendNUIMessage({ action = 'coreProgressHide' })
end

function DisplayProgressBar(time, description, cb, shouldCancel, options)
    time = math.max(100, tonumber(time) or 1000)
    options = type(options) == 'table' and options or {}
    local brand = options.brand or (type(_U) == 'function' and _U('core_jrs_core')) or 'jrs_core'

    CoreProgressState.serial = CoreProgressState.serial + 1
    local currentSerial = CoreProgressState.serial
    CoreProgressState.active = true
    CoreProgressState.progress = 0
    CoreProgressState.description = tostring(description or '')
    CoreProgressState.brand = brand

    SendNUIMessage({
        action = 'coreProgressShow',
        brand = brand,
        label = CoreProgressState.description,
        progress = 0,
        duration = time
    })

    if cb and type(cb) == 'function' then
        Citizen.CreateThread(function()
            cb()
        end)
    end

    local steps = 100
    local delay = math.max(1, math.floor(time / steps))
    local completed = true

    for i = 1, steps do
        if not CoreProgressState.active or CoreProgressState.serial ~= currentSerial then
            completed = false
            break
        end

        local ped = PlayerPedId()
        if IsEntityDead(ped) and not options.useWhileDead then
            completed = false
            break
        end

        if shouldCancel and shouldCancel() then
            completed = false
            break
        end

        if options.canCancel ~= false and (IsControlJustPressed(0, 0x156F7119) or IsControlJustPressed(0, 0x308588E6)) then -- ESC / Backspace
            completed = false
            break
        end

        CoreProgressState.progress = i
        SendNUIMessage({
            action = 'coreProgressUpdate',
            brand = brand,
            label = CoreProgressState.description,
            progress = i
        })

        Wait(delay)
    end

    if CoreProgressState.serial == currentSerial then
        CoreProgressState.active = false
        SendNUIMessage({ action = 'coreProgressHide' })
    end

    return completed
end

function Progress(action, finish)
    if type(action) ~= 'table' then
        action = { duration = action, label = finish }
        finish = nil
    end
    local duration = tonumber(action.duration or action.time) or 1000
    local label = action.label or action.description or 'Working...'
    local brand = action.brand
    local canCancel = action.canCancel ~= false
    local useWhileDead = action.useWhileDead == true

    Citizen.CreateThread(function()
        local completed = DisplayProgressBar(duration, label, nil, nil, {
            brand = brand,
            canCancel = canCancel,
            useWhileDead = useWhileDead
        })
        if finish and type(finish) == 'function' then
            finish(not completed)
        end
    end)
end

RegisterNetEvent('jrs_core:client:progress', function(action, finish)
    Progress(action, finish)
end)

RegisterNetEvent('jrs_core:client:cancelProgress', function()
    CancelProgressBar()
end)

--[[
RegisterCommand('testcorebar', function(source, args)
    local seconds = tonumber(args and args[1]) or 5
    local text = (args and args[2]) or 'Testing Core Progress...'
    DisplayProgressBar(seconds * 1000, text)
end, false)
]]

local function buildClientAPI()
    local clientApi = {}

    clientApi.getLocale = function(key)
        local str = Locales[key]
        if str == nil then
            str = "Locale `" .. key .. "` does not seem to exist."
        end
        return str
    end

    clientApi.GetPlayerClientData = function()
        return GetFunctions().GetPlayerData()
    end

    clientApi.instancePlayers = function(set)
        TriggerServerEvent("jrs_core:instanceplayers", set)
    end

    clientApi.DisplayProgressBar = function(time, description, cb, shouldCancel, options)
        return DisplayProgressBar(time, description, cb, shouldCancel, options)
    end

    clientApi.CancelProgressBar = function()
        return CancelProgressBar()
    end

    clientApi.Progress = function(action, finish)
        return Progress(action, finish)
    end

    -- Notifications
    clientApi.NotifyLeft = function(firsttext, secondtext, dict, icon, duration, color)
        CoreNotifications.NotifyLeft(tostring(firsttext), tostring(secondtext), tostring(dict), tostring(icon), tonumber(duration), (color and tostring(color)) or "COLOR_WHITE")
    end

    clientApi.NotifyTip = function(text, duration)
        CoreNotifications.NotifyTip(tostring(text), tonumber(duration))
    end

    clientApi.NotifyTop = function(text, location, duration)
        CoreNotifications.NotifyTop(tostring(text), tostring(location), tonumber(duration))
    end

    clientApi.NotifyRightTip = function(text, duration)
        CoreNotifications.NotifyRightTip(tostring(text), tonumber(duration))
    end

    clientApi.NotifyObjective = function(text, duration)
        CoreNotifications.NotifyObjective(tostring(text), tonumber(duration))
    end

    clientApi.NotifySimpleTop = function(title, subtitle, duration)
        CoreNotifications.NotifySimpleTop(tostring(title), tostring(subtitle), tonumber(duration))
    end

    clientApi.NotifyBasicTop = function(text, duration)
        CoreNotifications.NotifyBasicTop(tostring(text), tonumber(duration))
    end

    clientApi.NotifyCenter = function(text, duration)
        CoreNotifications.NotifyCenter(tostring(text), tonumber(duration))
    end

    clientApi.NotifyBottomRight = function(text, duration)
        CoreNotifications.NotifyBottomRight(tostring(text), tonumber(duration))
    end

    clientApi.NotifyAdvanced = function(text, dict, icon, text_color, duration, quality)
        CoreNotifications.NotifyAdvanced(tostring(text), tostring(dict), tostring(icon), tostring(text_color), tonumber(duration), quality)
    end

    clientApi.NotifyAvanced = function(text, dict, icon, text_color, duration, quality)
        clientApi.NotifyAdvanced(text, dict, icon, text_color, duration, quality)
    end

    clientApi.NotifyFail = function(title, subtitle, duration)
        CoreNotifications.NotifyFail(tostring(title), tostring(subtitle), tonumber(duration))
    end

    clientApi.NotifyDead = function(title, audioRef, audioName, duration)
        CoreNotifications.NotifyDead(tostring(title), tostring(audioRef), tostring(audioName), tonumber(duration))
    end

    clientApi.NotifyUpdate = function(utitle, umsg, duration)
        CoreNotifications.NotifyUpdate(tostring(utitle), tostring(umsg), tonumber(duration))
    end

    clientApi.NotifyWarning = function(title, msg, audioRef, audioName, duration)
        CoreNotifications.NotifyWarning(tostring(title), tostring(msg), tostring(audioRef), tostring(audioName), tonumber(duration))
    end

    clientApi.NotifyLeftRank = function(title, subtitle, dict, icon, duration, color)
        CoreNotifications.NotifyLeftRank(tostring(title), tostring(subtitle), tostring(dict), tostring(icon), tonumber(duration), (color and tostring(color)) or "COLOR_WHITE")
    end

    -- Utilities
    clientApi.loadModel = function(model)
        CoreFunctions.LoadModel(model)
    end

    clientApi.loadTexture = function(hash)
        return CoreFunctions.LoadTexture(hash)
    end

    clientApi.teleportToCoords = function(x, y, z, heading)
        CoreFunctions.TeleportToCoords(x, y, z, heading)
    end

    clientApi.teleportPedToCoords = function(ped, x, y, z, heading)
        CoreFunctions.TeleportPedToCoords(ped, x, y, z, heading)
    end

    clientApi.PlayAnimation = function(ped, anim)
        if not DoesAnimDictExist(anim.dict) then
            return false
        end

        local timeout = 10000
        RequestAnimDict(anim.dict)

        while not HasAnimDictLoaded(anim.dict) do
            timeout = timeout - 10
            if timeout <= 0 then
                return false
            end
            Citizen.Wait(10)
        end

        TaskPlayAnim(ped, anim.dict, anim.name, anim.blendInSpeed, anim.blendOutSpeed, anim.duration, anim.flag, anim.playbackRate, false, false, false, '', false)
        RemoveAnimDict(anim.dict)
        return true
    end

    return clientApi
end

-- Unified public client API.
-- Usage: local jrs_core = exports.jrs_core:getCoreApi()
local function buildUnifiedClientAPI()
    -- GetInvokingResource() is only meaningful inside the export call itself, so
    -- the caller is captured here and stamped on each notification below. That is
    -- what lets every message name the script that raised it.
    local caller = nil
    if type(GetInvokingResource) == 'function' then
        local ok, res = pcall(GetInvokingResource)
        if ok then caller = res end
    end

    local api = buildClientAPI()

    -- Wrap the notification entry points so the source travels with the call.
    for _, name in ipairs({ 'NotifyLeft', 'NotifyTip', 'NotifyTop', 'NotifyRightTip',
                            'NotifyObjective', 'NotifySimpleTop', 'NotifyAdvanced',
                            'NotifyAvanced', 'NotifyBasicTop', 'NotifyCenter',
                            'NotifyBottomRight', 'NotifyFail' }) do
        local original = api[name]
        if type(original) == 'function' then
            api[name] = function(...)
                CoreNotifications.SetSource(caller)
                local res = original(...)
                CoreNotifications.SetSource(nil)
                return res
            end
        end
    end

    api.Rpc = function(name, callback, ...)
        return ClientRPC.Callback.TriggerAsync(name, callback, ...)
    end
    api.RpcCall = api.Rpc
    api.RPC = JRSRPCClient
    api.CallServer = function(name, ...)
        return JRSRPCClient and JRSRPCClient.CallServer and JRSRPCClient.CallServer(name, ...)
    end
    api.RegisterClientCallback = function(name, cb)
        return JRSRPCClient and JRSRPCClient.Register and JRSRPCClient.Register(name, cb)
    end
    api.GetLocale = api.getLocale
    api.GetPlayerData = api.GetPlayerClientData

    api.IsCharacterReady = function()
        return exports[GetCurrentResourceName()]:IsCharacterReady()
    end
    api.IsIdentityReady = function()
        return exports[GetCurrentResourceName()]:IsCharacterReady()
    end
    api.WaitForCharacterReady = function(timeoutMs)
        return exports[GetCurrentResourceName()]:WaitForCharacterReady(timeoutMs)
    end

    api.LoadModel = function(model)
        return CoreFunctions.LoadModel(model)
    end
    api.LoadTexture = function(texture)
        return CoreFunctions.LoadTexture(texture)
    end
    api.BigInt = function(value)
        return CoreFunctions.BigInt(value)
    end
    api.DrawText = function(...)
        return CoreFunctions.DrawText(...)
    end
    api.TeleportToCoords = function(x, y, z, heading)
        return CoreFunctions.TeleportToCoords(x, y, z, heading)
    end
    api.TeleportPedToCoords = function(ped, x, y, z, heading)
        return CoreFunctions.TeleportPedToCoords(ped, x, y, z, heading)
    end
    api.TeleportToWaypoint = function()
        return CoreFunctions.TeleportToWaypoint()
    end
    api.HealPlayer = function()
        return CoreFunctions.HealPlayer()
    end
    api.RemoveEntityProperly = function(entity, objectHash)
        return CoreFunctions.RemoveEntityProperly(entity, objectHash)
    end

    api.SetCustomDestination = function(coords, name, color)
        return exports[GetCurrentResourceName()]:SetCustomDestination(coords, name, color)
    end
    api.RemoveCustomDestination = function()
        return exports[GetCurrentResourceName()]:RemoveCustomDestination()
    end

    api.GetPerformanceMode = function()
        return exports[GetCurrentResourceName()]:GetPerformanceMode()
    end
    api.GetNearbyPlayerCount = function()
        return exports[GetCurrentResourceName()]:GetNearbyPlayerCount()
    end
    api.IsEntityProtected = function(entity)
        return exports[GetCurrentResourceName()]:IsEntityProtected(entity)
    end
    api.SetEntityProtected = function(entity, protected)
        return exports[GetCurrentResourceName()]:SetEntityProtected(entity, protected)
    end

    api.SetPlayerInstance = function(instance)
        TriggerServerEvent('jrs_core:instanceplayers', instance)
    end
    api.RequestHudLayout = function()
        TriggerServerEvent('jrs_core:hud:requestLayout')
    end
    api.SaveHudLayout = function(layout)
        TriggerServerEvent('jrs_core:hud:saveLayout', layout)
    end
    api.RequestWheelSync = function()
        TriggerServerEvent('jrs_core:wheel:requestSync')
    end
    api.UseWheelItem = function(itemName)
        TriggerServerEvent('jrs_core:wheel:useFromWheel', itemName)
    end
    -- Shared utility helpers inspired by common framework needs, implemented natively for jrs_core.
    api.Utils = JRSUtils
    api.WaitUntil = function(...) return JRSUtils.WaitUntil(...) end
    api.LoadModelSafe = function(...) return JRSUtils.LoadModel(...) end
    api.LoadAnimDict = function(...) return JRSUtils.LoadAnimDict(...) end
    api.LoadTextureDict = function(...) return JRSUtils.LoadTextureDict(...) end
    api.GetNearbyPlayers = function(...) return JRSUtils.GetNearbyPlayers(...) end
    api.GetClosestPlayer = function(...) return JRSUtils.GetClosestPlayer(...) end
    api.NoSpam = function(...) return JRSUtils.NoSpam(...) end
    api.SetTimeout = function(...) return JRSUtils.SetTimeout(...) end
    api.Round = function(...) return JRSUtils.Round(...) end
    api.Lerp = function(...) return JRSUtils.Lerp(...) end
    api.ApplyGameplaySettings = function()
        return exports[GetCurrentResourceName()]:ApplyGameplaySettings()
    end

    -- Unified UI modules are compiled directly into jrs_core.
    -- Core.Notify and Core.Toast now land on the same unified renderer:
    -- Notify goes through CoreNotifications.NotifyRightTip, which routes to the
    -- toast (Config.Notifications.RouteLegacyNativeFeed). One surface, so which
    -- helper a script calls no longer changes how its message looks.
    api.Notify = function(text, notifyType, duration, title)
        if text == nil or tostring(text) == '' then return false end
        CoreNotifications.SetSource(caller)
        local res = CoreNotifications.NotifyRightTip(tostring(text), tonumber(duration) or 3500, title, notifyType)
        CoreNotifications.SetSource(nil)
        return true
    end

    api.Toast = function(text, notifyType, duration, title, noDedupe)
        if text == nil or tostring(text) == '' then return false end
        if JRSToast and type(JRSToast.Show) == 'function' then
            return JRSToast.Show({
                text = tostring(text),
                type = notifyType,
                duration = duration,
                title = title,
                noDedupe = noDedupe == true,
                source = caller,
            }) == true
        end
        return api.Notify(text, notifyType, duration, title)
    end

    api.ShowNotification = function(payload)
        if type(payload) ~= 'table' then return false end
        if JRSToast and type(JRSToast.Show) == 'function' then
            local copy = {}
            for k, v in pairs(payload) do copy[k] = v end
            if copy.source == nil then copy.source = caller end
            return JRSToast.Show(copy) == true
        end
        return api.Notify(payload.text or payload.message, payload.type or payload.notifyType, payload.duration, payload.title)
    end

    api.Info = function(text, duration, title) return api.Toast(text, 'info', duration, title) end
    api.Success = function(text, duration, title) return api.Toast(text, 'success', duration, title) end
    api.ErrorNotify = function(text, duration, title) return api.Toast(text, 'error', duration, title) end
    api.WarningNotify = function(text, duration, title) return api.Toast(text, 'warning', duration, title) end
    api.RewardNotify = function(text, duration, title) return api.Toast(text, 'reward', duration, title) end

    api.GetInput = function(title, subtext, cb, options)
        if not JRSInputAPI or type(JRSInputAPI.Open) ~= 'function' then return false, 'input_unavailable' end
        return JRSInputAPI.Open(title, subtext, cb, options)
    end
    api.Input = api.GetInput
    api.NumberInput = function(title, subtext, cb, options)
        if not JRSInputAPI or type(JRSInputAPI.Number) ~= 'function' then return false, 'input_unavailable' end
        return JRSInputAPI.Number(title, subtext, cb, options)
    end
    api.InputAwait = function(title, subtext, options)
        if not JRSInputAPI or type(JRSInputAPI.Await) ~= 'function' then return nil, 'input_unavailable' end
        return JRSInputAPI.Await(title, subtext, options)
    end
    api.GetAnswer = function(title, first, second, cb)
        if not JRSInputAPI or type(JRSInputAPI.Confirm) ~= 'function' then return false, 'input_unavailable' end
        return JRSInputAPI.Confirm(title, first, second, cb)
    end
    api.Confirm = api.GetAnswer
    api.ConfirmAwait = function(title, first, second)
        if not JRSInputAPI or type(JRSInputAPI.ConfirmAwait) ~= 'function' then return false, 'input_unavailable' end
        return JRSInputAPI.ConfirmAwait(title, first, second)
    end
    api.IsInputOpen = function()
        return JRSInputAPI and JRSInputAPI.IsOpen and JRSInputAPI.IsOpen() == true or false
    end
    api.CloseInput = function()
        return JRSInputAPI and JRSInputAPI.Close and JRSInputAPI.Close() ~= false or false
    end

    api.GetMenu = function()
        return JRSMenuAPI
    end
    api.OpenMenu = function(typeName, namespace, name, data, submit, cancel, change, close)
        if not JRSMenuAPI or type(JRSMenuAPI.Open) ~= 'function' then return nil, 'menu_unavailable' end
        return JRSMenuAPI.Open(typeName or 'default', namespace or caller or 'jrs_core', name, data, submit, cancel, change, close)
    end
    api.CloseMenu = function(typeName, namespace, name)
        if not JRSMenuAPI or type(JRSMenuAPI.Close) ~= 'function' then return false end
        return JRSMenuAPI.Close(typeName or 'default', namespace or caller or 'jrs_core', name)
    end
    api.CloseAllMenus = function()
        if not JRSMenuAPI or type(JRSMenuAPI.CloseAll) ~= 'function' then return false end
        JRSMenuAPI.CloseAll()
        return true
    end
    api.IsAnyMenuOpen = function()
        return JRSMenuAPI and JRSMenuAPI.IsAnyOpen and JRSMenuAPI.IsAnyOpen() == true or false
    end

    api.Trade = {
        Start = function(target)
            if GetResourceState('jrs_inventory') ~= 'started' then return false, 'inventory_not_started' end
            return exports.jrs_inventory:StartTrade(target)
        end,
        Cancel = function()
            if GetResourceState('jrs_inventory') ~= 'started' then return false end
            return exports.jrs_inventory:CancelTrade()
        end,
        IsTrading = function()
            if GetResourceState('jrs_inventory') ~= 'started' then return false end
            return exports.jrs_inventory:IsTrading()
        end,
        GetSession = function()
            if GetResourceState('jrs_inventory') ~= 'started' then return nil end
            return exports.jrs_inventory:GetTradeSession()
        end,
        CanTradeWith = function(target)
            if GetResourceState('jrs_inventory') ~= 'started' then return false, 'inventory_not_started' end
            return exports.jrs_inventory:CanTradeWith(target)
        end,
        Reopen = function()
            if GetResourceState('jrs_inventory') ~= 'started' then return false end
            return exports.jrs_inventory:ReopenTrade()
        end,
    }

    api.UI = JRSUI
    api.AcquireUI = function(owner, options)
        return JRSUI and JRSUI.Acquire and JRSUI.Acquire(owner or caller, options)
    end
    api.ReleaseUI = function(owner, options)
        return JRSUI and JRSUI.Release and JRSUI.Release(owner or caller, options)
    end
    api.IsUIBusy = function(owner)
        return JRSUI and JRSUI.IsBusy and JRSUI.IsBusy(owner or caller)
    end
    api.GetOpenUI = function()
        return JRSUI and JRSUI.GetState and JRSUI.GetState() or { busy = false }
    end

    api.SetMapDiscoveriesEnabled = function(enabled)
        if type(JRSMapDiscoveryData) ~= 'table' then return false end
        for _, discovery in ipairs(JRSMapDiscoveryData) do
            if enabled == true then
                MapDiscoverRegion(discovery.hash)
            else
                MapDiscoverySetEnabled(discovery.hash, false)
            end
        end
        return true
    end

    return api
end

exports('getCoreApi', buildUnifiedClientAPI)
exports('GetCoreObject', buildUnifiedClientAPI)
exports('GetLevel', function()
    local perks = LocalPlayer and LocalPlayer.state and LocalPlayer.state.jrsPerks
    if type(perks) == 'table' and tonumber(perks.level) then
        return math.floor(tonumber(perks.level))
    end
    local state = LocalPlayer and LocalPlayer.state
    if state and tonumber(state.level) then
        return math.floor(tonumber(state.level))
    end
    return 1
end)
exports('getLevel', function()
    return exports['jrs_core']:GetLevel()
end)

-- Direct native notification aliases. These use the original RedM feed.
exports('NotifyRightTip', function(...) return buildUnifiedClientAPI().NotifyRightTip(...) end)
exports('NotifyLeft', function(...) return buildUnifiedClientAPI().NotifyLeft(...) end)
exports('NotifyTip', function(...) return buildUnifiedClientAPI().NotifyTip(...) end)
exports('NotifyTop', function(...) return buildUnifiedClientAPI().NotifyTop(...) end)
exports('NotifyObjective', function(...) return buildUnifiedClientAPI().NotifyObjective(...) end)
exports('NotifySimpleTop', function(...) return buildUnifiedClientAPI().NotifySimpleTop(...) end)
exports('NotifyAdvanced', function(...) return buildUnifiedClientAPI().NotifyAdvanced(...) end)
exports('NotifyBasicTop', function(...) return buildUnifiedClientAPI().NotifyBasicTop(...) end)
exports('NotifyCenter', function(...) return buildUnifiedClientAPI().NotifyCenter(...) end)
exports('NotifyBottomRight', function(...) return buildUnifiedClientAPI().NotifyBottomRight(...) end)
exports('NotifyFail', function(...) return buildUnifiedClientAPI().NotifyFail(...) end)
exports('NotifyDead', function(...) return buildUnifiedClientAPI().NotifyDead(...) end)
exports('NotifyUpdate', function(...) return buildUnifiedClientAPI().NotifyUpdate(...) end)
exports('NotifyWarning', function(...) return buildUnifiedClientAPI().NotifyWarning(...) end)
exports('NotifyLeftRank', function(...) return buildUnifiedClientAPI().NotifyLeftRank(...) end)

-- Direct UI ownership aliases.
exports('AcquireUI', function(...) return buildUnifiedClientAPI().AcquireUI(...) end)
exports('ReleaseUI', function(...) return buildUnifiedClientAPI().ReleaseUI(...) end)
exports('IsUIBusy', function(...) return buildUnifiedClientAPI().IsUIBusy(...) end)
exports('GetOpenUI', function(...) return buildUnifiedClientAPI().GetOpenUI(...) end)

-- Stable direct aliases for resources that prefer exports over carrying an API table.
exports('Notify', function(...) return buildUnifiedClientAPI().Notify(...) end)
exports('Toast', function(...) return buildUnifiedClientAPI().Toast(...) end)
exports('ShowNotification', function(...) return buildUnifiedClientAPI().ShowNotification(...) end)
exports('GetInput', function(...) return buildUnifiedClientAPI().GetInput(...) end)
exports('GetAnswer', function(...) return buildUnifiedClientAPI().GetAnswer(...) end)
exports('NumberInput', function(...) return buildUnifiedClientAPI().NumberInput(...) end)
exports('InputAwait', function(...) return buildUnifiedClientAPI().InputAwait(...) end)
exports('ConfirmAwait', function(...) return buildUnifiedClientAPI().ConfirmAwait(...) end)
exports('IsInputOpen', function(...) return buildUnifiedClientAPI().IsInputOpen(...) end)
exports('GetMenu', function(...) return buildUnifiedClientAPI().GetMenu(...) end)
exports('OpenMenu', function(...) return buildUnifiedClientAPI().OpenMenu(...) end)
exports('CloseMenu', function(...) return buildUnifiedClientAPI().CloseMenu(...) end)
exports('CloseAllMenus', function(...) return buildUnifiedClientAPI().CloseAllMenus(...) end)
exports('IsAnyMenuOpen', function(...) return buildUnifiedClientAPI().IsAnyMenuOpen(...) end)
exports('CloseInput', function(...) return buildUnifiedClientAPI().CloseInput(...) end)


-- Legacy jrs_notify-style exports now live on jrs_core. These intentionally use
-- the optional custom toast renderer; native Core.Notify*/NotifyRightTip/etc
-- remain unchanged.
exports('DisplayLeftNotification', function(title, subtext, icon, duration)
    if JRSToast and type(JRSToast.DisplayLeftNotification) == 'function' then
        return JRSToast.DisplayLeftNotification(title, subtext, icon, duration)
    end
    return buildUnifiedClientAPI().Toast(subtext or title, 'info', duration, title)
end)
exports('DisplayNotification', function(text, duration)
    if JRSToast and type(JRSToast.DisplayNotification) == 'function' then
        return JRSToast.DisplayNotification(text, duration)
    end
    return buildUnifiedClientAPI().Toast(text, 'info', duration)
end)
exports('DisplayLocationNotification', function(text, location, duration)
    if JRSToast and type(JRSToast.DisplayLocationNotification) == 'function' then
        return JRSToast.DisplayLocationNotification(text, location, duration)
    end
    return buildUnifiedClientAPI().Toast(text, 'info', duration, location)
end)
exports('ShowAdvancedRightNotification', function(text, dict, icon, textColor, duration)
    if JRSToast and type(JRSToast.ShowAdvancedRightNotification) == 'function' then
        return JRSToast.ShowAdvancedRightNotification(text, dict, icon, textColor, duration)
    end
    return buildUnifiedClientAPI().Toast(text, 'reward', duration)
end)
exports('SetMenuOpen', function(state, sourceName)
    if JRSToast and type(JRSToast.SetMenuOpen) == 'function' then
        return JRSToast.SetMenuOpen(state, sourceName)
    end
    return false
end)
-- SetToastCapture(true) from a resource whose fullscreen NUI covers the toasts:
-- jrs_core then raises the local event 'jrs_core:notify:captured' with each
-- toast for that resource to draw in its own layer, and only plays the sound.
exports('SetToastCapture', function(state)
    if type(JRSNotifySetCapture) ~= 'function' then return false end
    local caller = type(GetInvokingResource) == 'function' and GetInvokingResource() or nil
    return JRSNotifySetCapture(state == true, caller)
end)
exports('ClearNotifications', function()
    if JRSToast and type(JRSToast.Clear) == 'function' then return JRSToast.Clear() end
    return false
end)

exports('GetPlayerInteractionsConfig', function()
    return Config.PlayerInteractions or { Enabled = false }
end)

exports('DisplayProgressBar', function(time, description, cb, shouldCancel, options)
    return DisplayProgressBar(time, description, cb, shouldCancel, options)
end)

exports('CancelProgressBar', function()
    return CancelProgressBar()
end)

exports('Progress', function(action, finish)
    return Progress(action, finish)
end)
end

-- Source section: client/dataview.lua
do

local _strblob = string.blob or function(length)
    return string.rep("\0", math.max(40 + 1, length))
end

DataView = {
    EndBig = ">",
    EndLittle = "<",
    Types = {
        Int8 = { code = "i1", size = 1 },
        Uint8 = { code = "I1", size = 1 },
        Int16 = { code = "i2", size = 2 },
        Uint16 = { code = "I2", size = 2 },
        Int32 = { code = "i4", size = 4 },
        Uint32 = { code = "I4", size = 4 },
        Int64 = { code = "i8", size = 8 },
        Uint64 = { code = "I8", size = 8 },

        LuaInt = { code = "j", size = 8 },
        UluaInt = { code = "J", size = 8 },
        LuaNum = { code = "n", size = 8 },
        Float32 = { code = "f", size = 4 },
        Float64 = { code = "d", size = 8 },
        String = { code = "z", size = -1, },
    },

    FixedTypes = {
        String = { code = "c", size = -1, },
        Int = { code = "i", size = -1, },
        Uint = { code = "I", size = -1, },
    },
}
DataView.__index = DataView
local function _ib(o, l, t) return ((t.size < 0 and true) or (o + (t.size - 1) <= l)) end

local function _ef(big) return (big and DataView.EndBig) or DataView.EndLittle end

local SetFixed = nil
function DataView.ArrayBuffer(length)
    return setmetatable({
        offset = 1, length = length, blob = _strblob(length)
    }, DataView)
end

function DataView.Wrap(blob)
    return setmetatable({
        offset = 1, blob = blob, length = blob:len(),
    }, DataView)
end

function DataView:Buffer() return self.blob end

function DataView:ByteLength() return self.length end

function DataView:ByteOffset() return self.offset end

function DataView:SubView(offset)
    return setmetatable({
        offset = offset, blob = self.blob, length = self.length,
    }, DataView)
end

for label, datatype in pairs(DataView.Types) do
    DataView["Get" .. label] = function(self, offset, endian)
        local o = self.offset + offset
        if _ib(o, self.length, datatype) then
            local v, _ = string.unpack(_ef(endian) .. datatype.code, self.blob, o)
            return v
        end
        return nil
    end

    DataView["Set" .. label] = function(self, offset, value, endian)
        local o = self.offset + offset
        if _ib(o, self.length, datatype) then
            return SetFixed(self, o, value, _ef(endian) .. datatype.code)
        end
        return self
    end
    if datatype.size >= 0 and string.packsize(datatype.code) ~= datatype.size then
        local msg = "Pack size of %s (%d) does not match cached length: (%d)"
        error(msg:format(label, string.packsize(fmt[#fmt]), datatype.size))
        return nil
    end
end
for label, datatype in pairs(DataView.FixedTypes) do
    DataView["GetFixed" .. label] = function(self, offset, typelen, endian)
        local o = self.offset + offset
        if o + (typelen - 1) <= self.length then
            local code = _ef(endian) .. "c" .. tostring(typelen)
            local v, _ = string.unpack(code, self.blob, o)
            return v
        end
        return nil
    end
    DataView["SetFixed" .. label] = function(self, offset, typelen, value, endian)
        local o = self.offset + offset
        if o + (typelen - 1) <= self.length then
            local code = _ef(endian) .. "c" .. tostring(typelen)
            return SetFixed(self, o, value, code)
        end
        return self
    end
end

SetFixed = function(self, offset, value, code)
    local fmt = {}
    local values = {}
    if self.offset < offset then
        local size = offset - self.offset
        fmt[#fmt + 1] = "c" .. tostring(size)
        values[#values + 1] = self.blob:sub(self.offset, size)
    end
    fmt[#fmt + 1] = code
    values[#values + 1] = value
    local ps = string.packsize(fmt[#fmt])
    if (offset + ps) <= self.length then
        local newoff = offset + ps
        local size = self.length - newoff + 1

        fmt[#fmt + 1] = "c" .. tostring(size)
        values[#values + 1] = self.blob:sub(newoff, self.length)
    end
    self.blob = string.pack(table.concat(fmt, ""), table.unpack(values))
    self.length = self.blob:len()
    return self
end

DataStream = {}
DataStream.__index = DataStream

function DataStream.New(view)
    return setmetatable({ view = view, offset = 0, }, DataStream)
end

for label, datatype in pairs(DataView.Types) do
    DataStream[label] = function(self, endian, align)
        local o = self.offset + self.view.offset
        if not _ib(o, self.view.length, datatype) then
            return nil
        end
        local v, no = string.unpack(_ef(endian) .. datatype.code, self.view:Buffer(), o)
        if align then
            self.offset = self.offset + math.max(no - o, align)
        else
            self.offset = no - self.view.offset
        end
        return v
    end
end


local a2 = DataView.ArrayBuffer(12 * 8)
local a3 = DataView.ArrayBuffer(12 * 8)
Citizen.InvokeNative("0xCB5D11F9508A928D", 1, a2:Buffer(), a3:Buffer(), GetHashKey("UPGRADE_HEALTH_TANK_1"), 1084182731, Config.MaxHealth, 752097756)
local a2 = DataView.ArrayBuffer(12 * 8)
local a3 = DataView.ArrayBuffer(12 * 8)
Citizen.InvokeNative("0xCB5D11F9508A928D", 1, a2:Buffer(), a3:Buffer(), GetHashKey("UPGRADE_STAMINA_TANK_1"), 1084182731, Config.MaxStamina, 752097756)
end

-- Source section: client/events.lua
do


-----------------------------------------------------------
--[[ Notifications  ]]--
-----------------------------------------------------------

RegisterNetEvent('jrs_core:sendLeftNotification')
AddEventHandler('jrs_core:sendLeftNotification', function(firsttext, secondtext, dict, icon, duration, color)
    CoreNotifications.NotifyLeft(tostring(firsttext), tostring(secondtext), tostring(dict), tostring(icon), tonumber(duration), (color and tostring(color)) or "COLOR_WHITE")
end)

RegisterNetEvent('jrs_core:sendTipNotification')
AddEventHandler('jrs_core:sendTipNotification', function(text, duration, title)
    local invoker = GetInvokingResource()
    if invoker and invoker ~= '' then
        CoreNotifications.SetSource(invoker)
    end
    CoreNotifications.NotifyTip(tostring(text), tonumber(duration), title)
    CoreNotifications.SetSource(nil)
end)

RegisterNetEvent('jrs_core:sendTopNotification')
AddEventHandler('jrs_core:sendTopNotification', function(text, location, duration)
    local invoker = GetInvokingResource()
    if invoker and invoker ~= '' then
        CoreNotifications.SetSource(invoker)
    end
    CoreNotifications.NotifyTop(tostring(text), tostring(location), tonumber(duration))
    CoreNotifications.SetSource(nil)
end)

RegisterNetEvent('jrs_core:sendRightTipNotification')
AddEventHandler('jrs_core:sendRightTipNotification', function(text, duration, title)
    local invoker = GetInvokingResource()
    if invoker and invoker ~= '' then
        CoreNotifications.SetSource(invoker)
    end
    CoreNotifications.NotifyRightTip(tostring(text), tonumber(duration), title)
    CoreNotifications.SetSource(nil)
end)

RegisterNetEvent('jrs_core:sendBottomTipNotification')
AddEventHandler('jrs_core:sendBottomTipNotification', function(text, duration)
    CoreNotifications.NotifyObjective(tostring(text), tonumber(duration))
end)

RegisterNetEvent('jrs_core:sendSimpleTopNotification')
AddEventHandler('jrs_core:sendSimpleTopNotification', function(title, subtitle, duration)
    CoreNotifications.NotifySimpleTop(tostring(title), tostring(subtitle), tonumber(duration))
end)

RegisterNetEvent('jrs_core:sendAdvancedRightNotification')
AddEventHandler('jrs_core:sendAdvancedRightNotification', function(text, dict, icon, text_color, duration, quality)
    CoreNotifications.NotifyAdvanced(tostring(text), tostring(dict), tostring(icon), tostring(text_color), tonumber(duration), quality)
end)

RegisterNetEvent('jrs_core:sendBasicTopNotification')
AddEventHandler('jrs_core:sendBasicTopNotification', function(text, duration)
    CoreNotifications.NotifyBasicTop(tostring(text), tonumber(duration))
end)       

RegisterNetEvent('jrs_core:sendSimpleCenterNotification')
AddEventHandler('jrs_core:sendSimpleCenterNotification', function(text, duration)
    CoreNotifications.NotifyCenter(tostring(text), tonumber(duration))
end)

RegisterNetEvent('jrs_core:sendBottomRightNotification')
AddEventHandler('jrs_core:sendBottomRightNotification', function(text, duration)
    CoreNotifications.NotifyBottomRight(tostring(text), tonumber(duration))
end)

RegisterNetEvent('jrs_core:sendFailMissionNotification')
AddEventHandler('jrs_core:sendFailMissionNotification', function(title, subtitle, duration)
    CoreNotifications.NotifyFail(tostring(title), tostring(subtitle), tonumber(duration))
end)

RegisterNetEvent('jrs_core:sendDeadPlayerNotification')
AddEventHandler('jrs_core:sendDeadPlayerNotification', function(title, audioRef, audioName, duration)
    CoreNotifications.NotifyDead(tostring(title), tostring(audioRef), tostring(audioName), tonumber(duration))
end)

RegisterNetEvent('jrs_core:sendMissionUpdateNotification')
AddEventHandler('jrs_core:sendMissionUpdateNotification', function(utitle, umsg, duration)
    CoreNotifications.NotifyUpdate(tostring(utitle), tostring(umsg), tonumber(duration))
end)

RegisterNetEvent('jrs_core:sendWarningNotification')
AddEventHandler('jrs_core:sendWarningNotification', function(title, msg, audioRef, audioName, duration)
    CoreNotifications.NotifyWarning(tostring(title), tostring(msg), tostring(audioRef), tostring(audioName), tonumber(duration))
end)

RegisterNetEvent('jrs_core:sendLeftRankNotification')
AddEventHandler('jrs_core:sendLeftRankNotification', function(title, subtitle, dict, icon, duration, color)
    CoreNotifications.NotifyLeftRank(tostring(title), tostring(subtitle), tostring(dict), tostring(icon) , tonumber(duration), (color and tostring(color)) or "COLOR_WHITE")
end)

-----------------------------------------------------------
--[[ Health  ]]--
-----------------------------------------------------------

RegisterNetEvent('jrs_core:healPlayer')
AddEventHandler('jrs_core:healPlayer', function()
    CoreFunctions.HealPlayer()
end)
end

-- Source section: client/functions.lua
do
CoreFunctions = {}

CoreFunctions.LoadModel = function(model)
    local model = GetHashKey(model)

    if IsModelValid(model) then
        RequestModel(model)
        while not HasModelLoaded(model) do
            RequestModel(model)
            Citizen.Wait(100)
        end
    else
        print(model .. " is not valid") -- Concatenations
    end
end

CoreFunctions.LoadTexture = function(hash)
    if not HasStreamedTextureDictLoaded(hash) then
        RequestStreamedTextureDict(hash, true)
        while not HasStreamedTextureDictLoaded(hash) do
            Wait(1)
        end
        return true
    end
    return false
end


CoreFunctions.BigInt  = function(text)
    local string1 = DataView.ArrayBuffer(16)
    string1:SetInt64(0, text)
    return string1:GetInt64(0)
end

CoreFunctions.DrawText  = function(text, font, x, y, fontscale, fontsize, r, g, b, alpha, textcentred, shadow)
    local str = CreateVarString(10, "LITERAL_STRING", text)
    SetTextScale(fontscale, fontsize)
    SetTextColor(r, g, b, alpha)
    SetTextCentre(textcentred)
    if shadow then SetTextDropshadow(1, 0, 0, 0, 255) end
    SetTextFontForCurrentCommand(font)
    DisplayText(str, x, y)
end

CoreFunctions.TeleportToCoords = function(x, y, z, heading)
    local playerPedId = PlayerPedId()
    SetEntityCoords(playerPedId, x, y, z, true, true, true, false)

    if heading then
        SetEntityHeading(playerPedId, heading)
    end

    while not HasCollisionLoadedAroundEntity(PlayerPedId()) do
        Wait(500)
    end

end

CoreFunctions.TeleportPedToCoords = function(ped, x, y, z, heading)
    local playerPedId = ped
    SetEntityCoords(playerPedId, x, y, z, true, true, true, false)

    if heading then
        SetEntityHeading(playerPedId, heading)
    end

    while not HasCollisionLoadedAroundEntity(PlayerPedId()) do
        Wait(500)
    end

end

CoreFunctions.TeleportToWaypoint = function()
    local ped = PlayerPedId()
    if not IsWaypointActive() then return false end

    local originalCoords = GetEntityCoords(ped)
    local coords = GetWaypointCoords()
    local x, y = coords.x, coords.y
    local groundZ = Config.TeleportStartHeight
    local found = false

    DoScreenFadeOut(Config.TeleportFadeOut)
    Wait(Config.TeleportWait)
    FreezeEntityPosition(ped, true)

    for z = Config.TeleportStartPoint, 0, -25.0 do
        SetEntityCoords(ped, x, y, z, false, false, false, true)
        Wait(Config.TeleportWait)
        found, groundZ = GetGroundZAndNormalFor_3dCoord(x, y, z)
        if found then
            SetEntityCoords(ped, x, y, groundZ, false, false, false, true)
            break
        end
    end

    if not found then
        SetEntityCoords(ped, originalCoords.x, originalCoords.y, originalCoords.z, false, false, false, true)
    end

    FreezeEntityPosition(ped, false)
    Wait(Config.TeleportWait)
    DoScreenFadeIn(Config.TeleportFadeIn)
    return found
end

CoreFunctions.GetPlayerData = function()
    local result = nil
    local done = false

    TriggerEvent("jrs_core:ExecuteServerCallBack", "jrs:getPlayerData", function(data)
        result = data
        done = true
    end)

    while not done do
        Wait(25)
    end

    return result
end

CoreFunctions.HealPlayer = function()
    local ped = PlayerPedId()

    Citizen.InvokeNative(0xC6258F41D86676E0, ped, 0, Config.HealInnerCore)
    SetEntityHealth(ped, Config.HealOuterHealth, 1)
    Citizen.InvokeNative(0xC6258F41D86676E0, ped, 1, Config.HealInnerCore)
    Citizen.InvokeNative(0x675680D089BFA21F, ped, Config.HealStaminaFlag)

    SetAttributeCoreValue(ped, 0, Config.HealInnerCore)
    SetEntityHealth(ped, Config.HealOuterHealth, 1)
    SetAttributeCoreValue(ped, 1, Config.HealInnerCore)
    RestorePedStamina(ped, Config.HealStaminaFlag)
end


CoreFunctions.RemoveEntityProperly = function(entity, objectHash)
	DeleteEntity(entity)
	DeletePed(entity)
	SetEntityAsNoLongerNeeded( entity )

	if objectHash then
		SetModelAsNoLongerNeeded(objectHash)
	end
end
end

-- Source section: client/notifications.lua
do
CoreNotifications = {}

-- jrs_core unified notifications ---------------------------------------------------
-- Every jrs_core script funnels its notifications through CoreNotifications.* (via
-- exports.jrs_core:getCoreApi() and the jrs_core:send* net events). Routing the
-- plain toast/tip styles through the jrs_notify NUI here makes the whole server
-- share one notification look (the farm/ranch toast) from a single place. If
-- jrs_notify is not started (or declines because notifications are disabled) we
-- fall through to the native RDR2 notification, so nothing is ever lost.
-- Branding ---------------------------------------------------------------
-- Every notification carries the server name plus the script that raised it, so
-- a player always knows where a message came from. The source is stamped by the
-- API wrapper (client/api.lua) right before it delegates here; Lua on the client
-- is cooperatively scheduled and never yields between those two statements, so a
-- second script cannot overwrite it mid-call.
CoreNotifications.Brand = 'jrs_core'
CoreNotifications.ActiveSource = nil

-- jrs_metal_detector -> "Metal Detector".  jrs-Radio -> "Radio".
local PRETTY_OVERRIDES = {
    jrs_core = 'Core',
    jrs_metabolism = 'Metabolism',
    jrs_npc_outfits = 'NPC Outfits',
    jrs_idcard = 'ID Card',
    jrs_mdt = 'MDT',
    ['jrs-Radio'] = 'Radio',
}

local function prettyName(resource)
    resource = tostring(resource or '')
    if resource == '' then return '' end
    local lang = (type(JrsLang) == 'table' and type(JrsLang.Current) == 'function' and JrsLang.Current()) or 'en'
    local clean = resource:gsub('^[Jj][Rr][Ss][_%-]', ''):gsub('[_%-]+', ' '):lower()
    if lang == 'ar' then
        if clean == 'metabolism' then return (JRS_AR.text_d401b2fec9b72674) end
        if clean == 'core' then return (JRS_AR.text_df8d4a3bd114e41e) end
        if clean == 'inventory' then return (JRS_AR.text_03b995a6a7b8e546) end
        if clean == 'clothing' then return (JRS_AR.text_2750e358e0fe8737) end
        if clean == 'barber' then return (JRS_AR.text_b6f16689f8524594) end
        if clean == 'stable' then return (JRS_AR.text_cc464520799f7480) end
        if clean == 'bathing' then return (JRS_AR.text_07c9fb87e20eb8d8) end
        if clean == 'idcard' then return (JRS_AR.text_3b8dd90f476b7192) end
        if clean == 'weapons' or clean == 'weapon' then return (JRS_AR.text_e868cce16b4b2643) end
        if clean == 'hunting' then return (JRS_AR.text_e8219e97b916f07a) end
        if clean == 'farming' then return (JRS_AR.text_03f55c3574e84c03) end
        if clean == 'mining' then return (JRS_AR.text_9eb630cc3a0b4c9c) end
        if clean == 'lumberjack' then return (JRS_AR.text_fc61c97e6ef6cb3c) end
        if clean == 'police' then return (JRS_AR.text_a58f6b438f1ae773) end
        if clean == 'medical' or clean == 'doctors' then return (JRS_AR.text_15959c14e912b7b0) end
        if clean == 'bounty' or clean == 'bountyhunter' then return (JRS_AR.text_4feaaff0946e5e6c) end
    end
    local override = PRETTY_OVERRIDES[resource]
    if override then return override end
    local name = resource:gsub('^[Jj][Rr][Ss][_%-]', ''):gsub('[_%-]+', ' ')
    return (name:gsub('(%a)([%w]*)', function(a, b) return a:upper() .. b end))
end

-- The title used when a caller did not supply one of its own.
function CoreNotifications.Label(explicitTitle)
    local brand = tostring(CoreNotifications.Brand or '')
    local name = prettyName(CoreNotifications.ActiveSource)

    if explicitTitle ~= nil and tostring(explicitTitle) ~= '' then
        local t = tostring(explicitTitle)
        -- Do not brand something twice if a caller already did it.
        if t:find(brand, 1, true) then return t end
        return brand .. ' | ' .. t
    end

    if name == '' then return brand end
    return brand .. ' | ' .. name
end

-- Called by the API wrapper; harmless if a script calls it directly.
function CoreNotifications.SetSource(resource)
    CoreNotifications.ActiveSource = resource
end

-- The single seam every CoreNotifications.Notify* wrapper below passes through.
--
-- It used to return false unconditionally, which left jrs_core owning TWO
-- notification surfaces at once: the unified JRSToast NUI reached through
-- Core.Toast / Core.ShowNotification, and the raw RDR2 native feed reached
-- through NotifyRightTip / NotifyLeft / NotifyTop / NotifyObjective and the
-- jrs_core:send*Notification net events. Roughly two hundred call sites across
-- the server use the second group, so the same server showed two different
-- notification styles in two different screen positions depending only on which
-- helper a script happened to call - and no central setting could change that.
--
-- Routing here makes the unified toast the one renderer for both groups. Set
-- Config.Notifications.RouteLegacyNativeFeed = false to hand the legacy helpers
-- back to the RDR2 native feed.
local function notifyRoute(text, notifyType, duration, title)
    local settings = Config and Config.Notifications or nil
    if type(settings) ~= 'table' then return false end
    if settings.RouteLegacyNativeFeed == false then return false end
    if settings.Enabled == false then return false end
    if text == nil or tostring(text) == '' then return false end
    if type(JRSNotifyRender) ~= 'function' then return false end

    local ok, rendered = pcall(JRSNotifyRender, {
        text = text,
        notifyType = notifyType,
        duration = duration,
        title = title,
        source = CoreNotifications.ActiveSource,
    })
    return ok and rendered == true
end

CoreNotifications.NotifyLeft = function(title, subtitle, dict, icon, duration, color)
    title = CoreNotifications.Label(title)
    local hasSub = subtitle ~= nil and tostring(subtitle) ~= ''
    if notifyRoute(hasSub and subtitle or title, nil, duration, hasSub and title or nil) then return end
    CoreFunctions.LoadTexture(dict)
  
    local structConfig = DataView.ArrayBuffer(20 * 8)
    structConfig:SetInt32(0 * 8, tonumber(duration or 5000))
  
    local structDisplay = DataView.ArrayBuffer(10 * 8)
    structDisplay:SetInt32(0 * 8, 1)
    structDisplay:SetInt64(1 * 8, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", title or "")))
    structDisplay:SetInt64(2 * 8, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", subtitle or "")))
    structDisplay:SetInt64(3 * 8, 0)
    structDisplay:SetInt32(4 * 8, GetHashKey(dict or "hud_toasts"))
    structDisplay:SetInt32(5 * 8, GetHashKey(icon or "toast_catalogue"))
    structDisplay:SetInt32(6 * 8, GetHashKey(color or "COLOR_WHITE"))
    structDisplay:SetInt32(7 * 8, 1)
  
    Citizen.InvokeNative(0x26E87218390E6729, structConfig:Buffer(), structDisplay:Buffer(), 1, 1)
    Citizen.InvokeNative(0x4ACA10A91F66F1E2, dict)
end
  
CoreNotifications.NotifyTip = function(tipMessage, duration, title, notifyType)
    if notifyRoute(tipMessage, notifyType, duration, title) then return end
    local structConfig = DataView.ArrayBuffer(8 * 7)
    structConfig:SetInt32(8 * 0, tonumber(duration or 3000))
    structConfig:SetInt32(8 * 1, 0)
    structConfig:SetInt32(8 * 2, 0)
    structConfig:SetInt32(8 * 3, 0)
  
    local structData = DataView.ArrayBuffer(8 * 3)
    structData:SetUint64(8 * 1, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", tipMessage)))
  
    Citizen.InvokeNative(0x049D5C615BD38BAD, structConfig:Buffer(), structData:Buffer(), 1)
end
  
CoreNotifications.NotifyTop = function(message, location, duration)
    if notifyRoute(message, nil, duration, location) then return end
    -- The "location" line doubles as the header here, so it carries the branding.
    location = CoreNotifications.Label(location)
    local structConfig = DataView.ArrayBuffer(8 * 7)
    structConfig:SetInt32(8 * 0, tonumber(duration or 3000))
  
    local structData = DataView.ArrayBuffer(8 * 5)
    structData:SetInt64(8 * 1, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", location)))
    structData:SetInt64(8 * 2, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", message)))
  
    Citizen.InvokeNative(0xD05590C1AB38F068, structConfig:Buffer(), structData:Buffer(), 0, 1)
end
  
CoreNotifications.NotifyRightTip = function(tipMessage, duration, title, notifyType)
    if notifyRoute(tipMessage, notifyType, duration, title) then return end
    local structConfig = DataView.ArrayBuffer(8 * 7)
    structConfig:SetInt32(8 * 0, tonumber(duration or 3000))
  
    local structData = DataView.ArrayBuffer(8 * 3)
    structData:SetInt64(8 * 1, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", tipMessage)))
  
    Citizen.InvokeNative(0xB2920B9760F0F36B, structConfig:Buffer(), structData:Buffer(), 1)
end
  
CoreNotifications.NotifyObjective = function(message, duration)
    if notifyRoute(message, nil, duration, nil) then return end
    Citizen.InvokeNative("0xDD1232B332CBB9E7", 3, 1, 0)
  
    local structConfig = DataView.ArrayBuffer(8 * 7)
    structConfig:SetInt32(8 * 0, tonumber(duration or 3000))
  
    local structData = DataView.ArrayBuffer(8 * 3)
    local strMessage = CreateVarString(10, "LITERAL_STRING", message)
    structData:SetInt64(8 * 1, CoreFunctions.BigInt(strMessage))
  
    Citizen.InvokeNative(0xCEDBF17EFCC0E4A4, structConfig:Buffer(), structData:Buffer(), 1)
end
  

CoreNotifications.NotifySimpleTop = function(title, subtitle, duration)
    title = CoreNotifications.Label(title)
    local hasSub = subtitle ~= nil and tostring(subtitle) ~= ''
    if notifyRoute(hasSub and subtitle or title, nil, duration, hasSub and title or nil) then return end
    local structConfig = DataView.ArrayBuffer(8 * 7)
    structConfig:SetInt32(8 * 0, tonumber(duration or 3000))
  
    local structData = DataView.ArrayBuffer(8 * 7)
    structData:SetInt64(8 * 1, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", title)))
    structData:SetInt64(8 * 2, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", subtitle)))
  
    Citizen.InvokeNative(0xA6F4216AB10EB08E, structConfig:Buffer(), structData:Buffer(), 1, 1)
end
  
CoreNotifications.NotifyAdvanced = function(text, dict, icon, text_color, duration, quality, showquality)
    -- The texture dictionary, colour and quality star are game-native concepts
    -- with no equivalent in the shared toast. The message is what matters, and
    -- this native is only ever used for transactions, hence the reward style.
    if notifyRoute(text, 'reward', duration, CoreNotifications.Label()) then return end
    CoreFunctions.LoadTexture(dict)

    local structConfig = DataView.ArrayBuffer(8 * 7)
    structConfig:SetInt32(8 * 0, tonumber(duration or 3000))
    structConfig:SetInt64(8 * 1, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", "Transaction_Feed_Sounds")))
    structConfig:SetInt64(8 * 2, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", "Transaction_Positive")))

    local structData = DataView.ArrayBuffer(8 * 10)
    structData:SetInt64(8 * 1, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", text)))
    structData:SetInt64(8 * 2, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", dict)))
    structData:SetInt64(8 * 3, CoreFunctions.BigInt(GetHashKey(icon)))
    structData:SetInt64(8 * 5, CoreFunctions.BigInt(GetHashKey(text_color or "COLOR_WHITE")))
    if showquality then
      structData:SetInt32(8 * 6, quality or 1)
    end

    Citizen.InvokeNative(0xB249EBCB30DD88E0, structConfig:Buffer(), structData:Buffer(), 1)

    Citizen.InvokeNative(0x4ACA10A91F66F1E2, dict)
end

CoreNotifications.NotifyAvanced = function(text, dict, icon, text_color, duration, quality, showquality)
    CoreNotifications.NotifyAdvanced(text, dict, icon, text_color, duration, quality, showquality)
end

CoreNotifications.NotifyBasicTop = function(text, duration)
    if notifyRoute(text, nil, duration, nil) then return end
    local structConfig = DataView.ArrayBuffer(8 * 7)
    structConfig:SetInt32(8 * 0, tonumber(duration or 3000))
  
    local structData = DataView.ArrayBuffer(8 * 7)
    structData:SetInt64(8 * 1, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", text)))
  
    Citizen.InvokeNative(0x7AE0589093A2E088, structConfig:Buffer(), structData:Buffer(), 1)
end
  
CoreNotifications.NotifyCenter = function(text, duration, text_color)
    if notifyRoute(text, nil, duration, nil) then return end
    local structConfig = DataView.ArrayBuffer(8 * 7)
    structConfig:SetInt32(8 * 0, tonumber(duration or 3000))
  
    local structData = DataView.ArrayBuffer(8 * 4)
    structData:SetInt64(8 * 1, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", text)))
    structData:SetInt64(8 * 2, CoreFunctions.BigInt(GetHashKey(text_color or "COLOR_PURE_WHITE")))
  
    Citizen.InvokeNative(0x893128CDB4B81FBB, structConfig:Buffer(), structData:Buffer(), 1)
end
  
CoreNotifications.NotifyBottomRight = function(text, duration)
    if notifyRoute(text, nil, duration, nil) then return end
    local structConfig = DataView.ArrayBuffer(8 * 7)
    structConfig:SetInt32(8 * 0, tonumber(duration or 3000))
  
    local structData = DataView.ArrayBuffer(8 * 5)
    structData:SetInt64(8 * 1, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", text)))
  
    Citizen.InvokeNative(0x2024F4F333095FB1, structConfig:Buffer(), structData:Buffer(), 1)
end
  
CoreNotifications.NotifyFail = function(title, subtitle, duration)
    title = CoreNotifications.Label(title)
    local hasSub = subtitle ~= nil and tostring(subtitle) ~= ''
    -- Routing also removes the Wait() below from the caller's thread.
    if notifyRoute(hasSub and subtitle or title, 'error', duration, hasSub and title or nil) then return end
    local structConfig = DataView.ArrayBuffer(8 * 5)
  
    local structData = DataView.ArrayBuffer(8 * 9)
    structData:SetInt64(8 * 1, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", title)))
    structData:SetInt64(8 * 2, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", subtitle)))
  
    local result = Citizen.InvokeNative(0x9F2CC2439A04E7BA, structConfig:Buffer(), structData:Buffer(), 1)
    Wait(duration or 3000)
    Citizen.InvokeNative(0x00A15B94CBA4F76F, result)
end
  
-- Deliberately NOT routed to jrs_notify. This is the fullscreen death card with
-- its own audio cue, a game-state screen rather than a message, and shrinking it
-- to a corner toast would lose the death presentation entirely.
CoreNotifications.NotifyDead = function(title, audioRef, audioName, duration)
    local structConfig = DataView.ArrayBuffer(8 * 5)
  
    local structData = DataView.ArrayBuffer(8 * 9)
    structData:SetInt64(8 * 1, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", title)))
    structData:SetInt64(8 * 2, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", audioRef)))
    structData:SetInt64(8 * 3, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", audioName)))
  
    local result = Citizen.InvokeNative(0x815C4065AE6E6071, structConfig:Buffer(), structData:Buffer(), 1)
    Wait(duration or 3000)
    Citizen.InvokeNative(0x00A15B94CBA4F76F, result)
end
  
CoreNotifications.NotifyUpdate = function(title, message, duration)
    CoreNotifications.NotifyWarning(title, message, nil, nil, duration)
end
  

CoreNotifications.NotifyWarning = function(title, message, audioRef, audioName, duration)
    local hasMessage = message ~= nil and tostring(message) ~= ''
    if notifyRoute(hasMessage and message or title, 'warning', duration,
        CoreNotifications.Label(hasMessage and title or nil)) then return end
    local structConfig = DataView.ArrayBuffer(8 * 5)
  
    local structData = DataView.ArrayBuffer(8 * 9)
    structData:SetInt64(8 * 1, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", title)))
    structData:SetInt64(8 * 2, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", message)))
    structData:SetInt64(8 * 3, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", audioRef)))
    structData:SetInt64(8 * 4, CoreFunctions.BigInt(CreateVarString(10, "LITERAL_STRING", audioName)))
  
    local result = Citizen.InvokeNative(0x339E16B41780FC35, structConfig:Buffer(), structData:Buffer(), 1)
    Wait(duration or 3000)
    Citizen.InvokeNative(0x00A15B94CBA4F76F, result)
end
  
CoreNotifications.NotifyLeftRank = function(title, subtitle, dict1, texture, duration, color)
    title = CoreNotifications.Label(title)
    local hasSub = subtitle ~= nil and tostring(subtitle) ~= ''
    if notifyRoute(hasSub and subtitle or title, 'reward', duration, hasSub and title or nil) then return end
    CoreFunctions.LoadTexture(dict1)
    duration = duration or 5000
    local dict = GetHashKey(dict1 or "TOASTS_MP_GENERIC")
    local texture = GetHashKey(texture or "toast_mp_standalone_sp")
    local string1 = CreateVarString(10, "LITERAL_STRING", title)
    local string2 = CreateVarString(10, "LITERAL_STRING", subtitle)
  
    local struct1 = DataView.ArrayBuffer(8 * 8)
    local struct2 = DataView.ArrayBuffer(8 * 10)
  
    struct1:SetInt32(8 * 0, duration)
  
    struct2:SetInt64(8 * 1, CoreFunctions.BigInt(string1))
    struct2:SetInt64(8 * 2, CoreFunctions.BigInt(string2))
    struct2:SetInt64(8 * 4, CoreFunctions.BigInt(dict))
    struct2:SetInt64(8 * 5, CoreFunctions.BigInt(texture))
    struct2:SetInt64(8 * 6, CoreFunctions.BigInt(GetHashKey(color or "COLOR_WHITE")))
    struct2:SetInt32(8 * 7, 1)
    Citizen.InvokeNative(0x3F9FDDBA79117C69, struct1:Buffer(), struct2:Buffer(), 1, 1)
    Citizen.InvokeNative(0x4ACA10A91F66F1E2, dict1)
end
end

-- Source section: client/tasks.lua
do


if Config.MapObject then

    local isMapMenuOpen = false
    local prop          = nil

    local function StartMapObjectAnimation(v1,v2)
        local animationDict = v1
        local antar = v2
        if not DoesAnimDictExist(animationDict) then
            print("Invalid animation dictionary: " .. animationDict)
            return
        end
        RequestAnimDict(animationDict)
        while not HasAnimDictLoaded(animationDict) do
            Citizen.Wait(0)
        end
        TaskPlayAnim(PlayerPedId(), animationDict, antar, -1.0, -0.5, -1   ,14, 0, true, 0, false, 0, false)
    end

    local function SortirMap()
        StartMapObjectAnimation("mech_inspection@two_fold_map@satchel", "enter")
    end
    
    -- Hogtied / being tied / attached (carried) players must never be reset or
    -- have their tasks overwritten by the map animation.
    local function IsRestrained(ped)
        if IsEntityAttached(ped) then return true end
        if Citizen.InvokeNative(0x3AA24CCC0D451379, ped, Citizen.ResultAsInteger()) == 1 then return true end -- IsPedHogtied
        if Citizen.InvokeNative(0xD453BB601D4A606E, ped, Citizen.ResultAsInteger()) == 1 then return true end -- IsPedBeingHogtied
        return false
    end

    local function RangerMap(animationDict)
        local ped = PlayerPedId()
        if IsRestrained(ped) then
            RemoveAnimDict(animationDict)
            return
        end
        if not IsPedOnMount(ped) and not IsPedInAnyVehicle(ped, true) then
            ClearPedTasks(ped)
        end

        RemoveAnimDict(animationDict)
        StartMapObjectAnimation("mech_inspection@two_fold_map@satchel", "exit_satchel")
    end

    Citizen.CreateThread(function()
        while true do
            Wait(1000)
            local playerPed = PlayerPedId()

            if IsAppActive(`MAP`) ~= 0 and not isMapMenuOpen and not IsRestrained(playerPed) then

                SetCurrentPedWeapon(playerPed, GetHashKey('WEAPON_UNARMED'), true) -- unarm player
                isMapMenuOpen = true

                SortirMap()
                Wait(2000)

                local coords = GetEntityCoords(playerPed) 
                local entity  = CreateObject(GetHashKey("s_twofoldmap01x_us"), coords.x, coords.y, coords.z, 1, 0, 1)
                prop          = entity

                SetEntityAsMissionEntity(prop,true,true)

                RequestAnimDict("mech_carry_box")

                while not HasAnimDictLoaded("mech_carry_box") do
                    Citizen.Wait(100)
                end
                
                Citizen.InvokeNative(0xEA47FE3719165B94, playerPed,"mech_carry_box", "idle", 1.0, 8.0, -1, 31, 0, 0, 0, 0)
                Citizen.InvokeNative(0x6B9BBD38AB0796DF, prop, playerPed, GetEntityBoneIndexByName(playerPed,"SKEL_L_Finger12"), 0.20, 0.00, -0.15, 180.0, 190.0, 0.0, true, true, false, true, 1, true)
            end

            if IsAppActive(`MAP`) ~= 1 and isMapMenuOpen then
                isMapMenuOpen = false

                RangerMap("mech_carry_box")

                if IsRestrained(playerPed) then
                    if prop and DoesEntityExist(prop) then DeleteEntity(prop) end
                    goto continue
                end

                ClearPedSecondaryTask(playerPed)

              --  CoreFunctions.RemoveEntityProperly(prop, GetHashKey("s_twofoldmap01x_us"))
               -- DetachEntity(prop, GetHashKey("s_twofoldmap01x_us"))
                DeleteEntity(prop, GetHashKey("s_twofoldmap01x_us"))

                -- 2026-10-16: ClearPedTasks / TaskStandStill dismount a rider or
                -- a wagon passenger who opens and closes the map. Only reset
                -- the ped when it is on foot.
                if not IsPedOnMount(playerPed) and not IsPedInAnyVehicle(playerPed, true) then
                    ClearPedTasks(playerPed)
                    FreezeEntityPosition(playerPed, false)
                    TaskStandStill(playerPed, 1)
                end

                RemoveAnimDict("mech_inspection@two_fold_map@satchel")
            end
            ::continue::
        end
    end)

end
end

