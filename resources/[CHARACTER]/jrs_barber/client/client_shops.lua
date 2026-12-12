-- jrs_barber client: shop props, prompt, command and exports.
-- Shared globals (read by other files of this resource): BarberBaseOverlay

-- Shared overlays are loaded before client scripts; initialize immediately so
-- creator/menu events cannot race a delayed base-overlay snapshot.
BarberBaseOverlay = BarberDeepcopy(BarberOverlayLayers)

local props = {}
local blips = {}
local interactions = {}
local promptKey = BarberConfig.PromptKey or 0x760A9C6F
-- A random int can land on one of the engine's reserved prompt groups (the
-- built-in ownership group renders "Mine" under the title). A hash of a
-- resource-unique string stays clear of that range, same as jrs_clothing.
local promptGroup = GetHashKey('jrs_barber:shopPromptGroup')
local promptHandle = nil
local promptBusyUntil = 0
local promptEnabled = false

local promptGroupLabelCache = {}

local function BuildPromptGroupText(shopName)
    local title = tostring(BarberConfig.PromptGroupText or _UE('barber_prompt_group'))
    if BarberConfig.PromptShowShopName ~= false and shopName and shopName ~= '' then
        title = tostring(shopName)
    end

    local description = tostring(BarberConfig.PromptDescription or _UE('barber_prompt_description'))
    if description ~= '' then
        return (('%s  •  %s'):format(title, description))
    end
    return title
end

local function GetPromptGroupLabel(shopName)
    local cacheKey = tostring(shopName or '__default')
    local text = promptGroupLabelCache[cacheKey]
    if not text then
        text = JrsLang.SanitizeNativeText(BuildPromptGroupText(shopName), 'Barber')
        promptGroupLabelCache[cacheKey] = text
    end
    -- Only the text is cached. A VarString points into the engine's short-lived
    -- string scratch buffer, so it has to be made in the frame it is drawn; a
    -- cached handle can show another script's text (or nothing) once reused.
    return CreateVarString(10, 'LITERAL_STRING', JrsLang.SanitizeNativeText(text, 'Barber'))
end

local function SessionBusy()
    return type(BarberSessionIsBusy) == "function" and BarberSessionIsBusy() or BarberNuiActive == true
end

local function SetNativePromptEnabled(enabled)
    enabled = enabled == true
    if not promptHandle or promptEnabled == enabled then return end
    promptEnabled = enabled
    PromptSetEnabled(promptHandle, enabled)
    PromptSetVisible(promptHandle, enabled)
end

local function GetNearestShop(maxDistance)
    local ped = PlayerPedId()
    if not ped or ped == 0 or not DoesEntityExist(ped) then return nil, nil, nil end
    local coords = GetEntityCoords(ped)
    local bestName, bestData, bestDistance
    for name, data in pairs(BarberConfig.Shops or {}) do
        if data and data.coords then
            local distance = #(coords - data.coords)
            if not bestDistance or distance < bestDistance then
                bestName, bestData, bestDistance = name, data, distance
            end
        end
    end
    if maxDistance and (not bestDistance or bestDistance > maxDistance) then return nil, nil, bestDistance end
    return bestName, bestData, bestDistance
end

-- If jrs_interactions is unavailable, automatically fall back to the native
-- Rockstar prompt rather than leaving the barber impossible to open.
if BarberConfig.NativePrompt == false and GetResourceState('jrs_interactions') ~= 'started' then
    BarberConfig.NativePrompt = true
end

CreateThread(function()
    Wait(0)

    if BarberConfig.NativePrompt == true then
        promptHandle = PromptRegisterBegin()
        PromptSetControlAction(promptHandle, promptKey)
        PromptSetText(promptHandle, CreateVarString(10, 'LITERAL_STRING', JrsLang.SanitizeNativeText(BarberConfig.PromptText or _UE('barber_prompt_text'), 'Open barber')))
        PromptSetHoldMode(promptHandle, true)
        PromptSetGroup(promptHandle, promptGroup)
        PromptRegisterEnd(promptHandle)
        SetNativePromptEnabled(false)
    end

    for name, shop in pairs(BarberConfig.Shops or {}) do
        local blip = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, shop.coords)
        if blip and blip ~= 0 then
            blips[#blips + 1] = blip
            SetBlipSprite(blip, -2090472724)
            SetBlipScale(blip, 0.2)
            Citizen.InvokeNative(0x9CB1A1623062F402, blip, tostring(name))
        end

        if BarberConfig.NativePrompt == false then
            exports.jrs_interactions:AddInteraction({
                coords = vector3(shop.coords.x, shop.coords.y, shop.coords.z + 1.0),
                distance = math.max(4.0, tonumber(BarberConfig.PromptDistance) or 2.2),
                interactDst = tonumber(BarberConfig.PromptDistance) or 2.2,
                id = 'jrs_barber:' .. tostring(name),
                options = {
                    {
                        label = BarberConfig.PromptText or _UE('barber_prompt_text'),
                        description = BarberConfig.PromptDescription or _UE('barber_prompt_description'),
                        action = function()
                            if not SessionBusy() and GetGameTimer() >= promptBusyUntil then
                                promptBusyUntil = GetGameTimer() + 1200
                                OpenBarberSession(name, false)
                            end
                        end,
                    },
                }
            })
            interactions[#interactions + 1] = 'jrs_barber:' .. tostring(name)
        end

    end
end)

local shopProps = {}

local function SpawnShopProp(name, shop)
    if shopProps[name] and DoesEntityExist(shopProps[name]) then return end
    if not shop.props or not shop.props.model then return end
    local propModel = GetHashKey(shop.props.model)
    if not IsModelValid(propModel) then return end

    RequestModel(propModel)
    local deadline = GetGameTimer() + 3000
    while not HasModelLoaded(propModel) and GetGameTimer() < deadline do Wait(25) end
    if HasModelLoaded(propModel) then
        local prop = CreateObject(propModel, shop.coords.x, shop.coords.y, shop.coords.z, false, true, false)
        if prop and prop ~= 0 and DoesEntityExist(prop) then
            PlaceEntityOnGroundProperly(prop)
            local rotation = shop.props.rotation
            local rx, ry, rz = 0.0, 0.0, 0.0
            if type(rotation) == 'vector3' then
                rx, ry, rz = rotation.x, rotation.y, rotation.z
            elseif type(rotation) == 'table' then
                if rotation.x ~= nil then
                    rx, ry, rz = rotation.x or 0.0, rotation.y or 0.0, rotation.z or 0.0
                elseif type(rotation[1]) == 'vector3' then
                    rx, ry, rz = rotation[1].x, rotation[1].y, rotation[1].z
                else
                    rx = tonumber(rotation[1]) or 0.0
                    ry = tonumber(rotation[2]) or 0.0
                    rz = tonumber(rotation[3]) or 0.0
                end
            end
            SetEntityRotation(prop, rx, ry, rz, 2, true)
            FreezeEntityPosition(prop, true)
            SetEntityInvincible(prop, true)
            shopProps[name] = prop
            props[#props + 1] = prop
        end
        SetModelAsNoLongerNeeded(propModel)
    end
end

local function DespawnShopProp(name)
    local prop = shopProps[name]
    if prop and DoesEntityExist(prop) then
        DeleteObject(prop)
    end
    shopProps[name] = nil
end

CreateThread(function()
    while true do
        Wait(1500)
        local ped = PlayerPedId()
        if ped and ped ~= 0 and DoesEntityExist(ped) then
            local pCoords = GetEntityCoords(ped)
            for name, shop in pairs(BarberConfig.Shops or {}) do
                if shop and shop.coords and shop.props then
                    local dist = #(pCoords - shop.coords)
                    if dist <= 60.0 then
                        SpawnShopProp(name, shop)
                    elseif dist > 90.0 and shopProps[name] then
                        DespawnShopProp(name)
                    end
                end
            end
        end
    end
end)

if BarberConfig.NativePrompt == true then
    CreateThread(function()
        while true do
            local sleep = 650
            local busy = SessionBusy()
            local shopName, _, distance = GetNearestShop(12.0)
            local promptDistance = tonumber(BarberConfig.PromptDistance) or 2.2
            local canPrompt = not busy
                and LocalPlayer.state.jrsCharacterGate ~= true
                and shopName ~= nil
                and distance ~= nil
                and distance <= promptDistance
                and GetGameTimer() >= promptBusyUntil

            SetNativePromptEnabled(canPrompt)

            if canPrompt then
                sleep = 0
                PromptSetActiveGroupThisFrame(promptGroup, GetPromptGroupLabel(shopName))
                local completed = false
                if promptHandle and type(PromptHasHoldModeCompleted) == "function" then
                    completed = PromptHasHoldModeCompleted(promptHandle)
                else
                    completed = IsControlJustPressed(0, promptKey)
                end

                local facilityClosed = false
                if completed then
                    if not BarberCreatorMode and GetResourceState('jrs_government') == 'started' then
                        local ped = PlayerPedId()
                        local coords = (ped and ped ~= 0 and DoesEntityExist(ped)) and GetEntityCoords(ped) or nil
                        local isClosed, reason, cityName = exports.jrs_government:IsFacilityClosed('barber', coords or shopName)
                        if isClosed then
                            promptBusyUntil = GetGameTimer() + 2500
                            SetNativePromptEnabled(false)
                            local msg = _U('barber_closed_notice', cityName or _U('barber_closed_city'),
                                (reason and reason ~= '') and (' (' .. reason .. ')') or '')
                            TriggerEvent('jrs_core:sendRightTipNotification', msg, 4500)
                            -- Was `return`, which ended this loop for good: after
                            -- one closed-shop notice no barber ever opened again.
                            facilityClosed = true
                        end
                    end
                end
                if completed and not facilityClosed then
                    -- Hide the world prompt immediately, before walking to the
                    -- chair.  It cannot reappear until the whole session ends.
                    promptBusyUntil = GetGameTimer() + 1500
                    SetNativePromptEnabled(false)
                    OpenBarberSession(shopName, false)
                end
            elseif distance and distance < 12.0 then
                sleep = 100
            end

            Wait(sleep)
        end
    end)
end

-- Polled by jrs_clothing so its F1/F2/F3 hotkeys stay out of a barber session.
exports('IsBarberBusy', function()
    return SessionBusy() == true
end)

AddEventHandler("onResourceStop", function(resource)
    if resource ~= GetCurrentResourceName() then return end
    SetNativePromptEnabled(false)
    for _, prop in ipairs(props) do
        if prop and DoesEntityExist(prop) then DeleteObject(prop) end
    end
    for _, blip in ipairs(blips) do
        if blip then RemoveBlip(blip) end
    end
    if promptHandle then
        pcall(function() PromptDelete(promptHandle) end)
        promptHandle = nil
    end
    if BarberConfig.NativePrompt == false and GetResourceState('jrs_interactions') == 'started' then
        for _, id in ipairs(interactions) do
            pcall(function() exports.jrs_interactions:RemoveInteraction(id) end)
        end
    end
end)
