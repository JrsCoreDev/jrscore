local OpenStores=0
local PromptGroup=GetRandomIntInRange(0,0xffffff)
local Core=JRSFramework
local T=setmetatable({},{__index=function(_,key)return StoresShared.Text(nil,key)end})
local function CheckJobs(store)
    local data = Config.Stores[store]

    if not next(data.AllowedJobs) then
        return true
    end

    local char = LocalPlayer.state.Character or {}
    local job = LocalPlayer.state.Job or char.Job or char.job
    local grade = tonumber(LocalPlayer.state.JobGrade or char.Grade or char.jobgrade or char.jobGrade or char.grade) or 0

    for _, v in ipairs(data.AllowedJobs) do
        if v == job and grade >= data.JobGrade then
            return true
        end
    end

    return false
end

local function AddBlip(Store)
    if not CheckJobs(Store) then return end
    local value = Config.Stores[Store]
    local blip  = BlipAddForCoords(1664425300, value.Blip.Pos.x, value.Blip.Pos.y, value.Blip.Pos.z)
    SetBlipSprite(blip, value.Blip.sprite, false)
    BlipAddModifier(blip, joaat("BLIP_MODIFIER_MP_COLOR_32"))
    SetBlipName(blip, value.Blip.Name)
    value.Blip.BlipHandle = blip
end

local function GetPlayerDistanceFromCoords(vector)
    local playerPos = GetEntityCoords(PlayerPedId())
    return #(playerPos - vector)
end

local function SpawnNPC(Store)
    local value <const> = Config.Stores[Store]
    local npcModel <const> = value.Npc.Model

    if not IsModelValid(npcModel) then
        return print(("Invalid npc model for %s (%s)."):format(Store, value.Npc.Model))
    end

    if not HasModelLoaded(npcModel) then
        RequestModel(npcModel, false)
        repeat Wait(100) until HasModelLoaded(npcModel)
    end

    local ped <const> = CreatePed(npcModel, value.Npc.Pos.x, value.Npc.Pos.y, value.Npc.Pos.z, value.Npc.Pos.w, false, false, false, false)
    repeat Wait(100) until DoesEntityExist(ped)
    SetRandomOutfitVariation(ped, true)
    PlaceEntityOnGroundProperly(ped)
    SetEntityCanBeDamaged(ped, false)
    SetBlockingOfNonTemporaryEvents(ped, true)
    FreezeEntityPosition(ped, true)
    value.Npc.NpcHandle = ped
end

local function setUpPrompt()
    OpenStores = UiPromptRegisterBegin()
    UiPromptSetControlAction(OpenStores, Config.Key)
    local label = VarString(10, 'LITERAL_STRING', T.SubPrompt)
    UiPromptSetText(OpenStores, label)
    UiPromptSetEnabled(OpenStores, true)
    UiPromptSetVisible(OpenStores, true)
    UiPromptSetStandardMode(OpenStores, true)
    UiPromptSetGroup(OpenStores, PromptGroup, 0)
    UiPromptRegisterEnd(OpenStores)
end

local function showPrompt(label, action)
    local labelToDisplay <const> = VarString(10, 'LITERAL_STRING', label)
    UiPromptSetActiveGroupThisFrame(PromptGroup, labelToDisplay, 0, 0, 0, 0)

    if UiPromptHasStandardModeCompleted(OpenStores, 0) then
        Wait(100)
        return action
    end
end

local function CheckStoreInUse(storeId)
    StoresUI.Open(storeId)
end

-- use this event from server side to actvate a store or deactivate based on what you want , like only open for this client via a command etc
RegisterNetEvent("jrs_stores:Server:ChangeStoreStatus", function(storeId, status)
    if not Config.Stores[storeId] then
        return print("Store not found in jrs stores configs")
    end
    Config.Stores[storeId].isDeactivated = status
end)

-- use this event client side to open a store from your scripts make sure locations match for security checks
AddEventHandler('jrs_stores:Client:OpenShop',function(id)StoresUI.Open(id)end)

local function storeOpen(storeConfig, storeId)
    local distance = GetPlayerDistanceFromCoords(storeConfig.Blip.Pos)

    if storeConfig.Blip.Allowed then
        if not Config.Stores[storeId].Blip.BlipHandle then
            AddBlip(storeId)
        else
            BlipAddModifier(Config.Stores[storeId].Blip.BlipHandle, joaat("BLIP_MODIFIER_MP_COLOR_32"))
        end
    end

    if storeConfig.Npc.Allowed then
        if distance < storeConfig.Npc.distanceRemoveNpc then
            if not Config.Stores[storeId].Npc.NpcHandle then
                SpawnNPC(storeId)
            end
        else
            if Config.Stores[storeId].Npc.NpcHandle then
                DeleteEntity(Config.Stores[storeId].Npc.NpcHandle)
                Config.Stores[storeId].Npc.NpcHandle = nil
            end
        end
    end

    local inDistance = (distance <= storeConfig.distanceOpenStore)
    if not next(storeConfig.AllowedJobs) then
        if inDistance then
            if (showPrompt(storeConfig.PromptName, "open") == "open") then
                CheckStoreInUse(storeId)
            end
        end
    else
        if inDistance then
            if not CheckJobs(storeId) then
                return
            end

            if (showPrompt(storeConfig.PromptName, "openJob") == "openJob") then
                CheckStoreInUse(storeId)
            end
        end
    end

    return inDistance
end


local function IsStoreClosed(value)
    local hour = GetClockHours()

    if value.StoreClose < value.StoreOpen then
        -- night shift
        if hour >= value.StoreOpen or hour < value.StoreClose then
            return false
        end
        return true
    else
        -- day shift
        if hour >= value.StoreOpen and hour < value.StoreClose then
            return false
        end
        return true
    end
end


-- * MAIN THREAD * --
CreateThread(function()
    repeat Wait(2000) until Core.IsCharacterReady()
    setUpPrompt()

    while true do
        local sleep = 1000
        local player = PlayerPedId()
        local dead = IsEntityDead(player)

        if dead or not Core.IsCharacterReady() or StoresUI.IsOpen() then
            goto skip
        end

        for storeId, storeConfig in pairs(Config.Stores) do
            if not storeConfig.isDeactivated then
                if storeConfig.StoreHoursAllowed then
                    if IsStoreClosed(storeConfig) then
                        if storeConfig.Blip.BlipHandle then
                            BlipAddModifier(storeConfig.Blip.BlipHandle, joaat("BLIP_MODIFIER_MP_COLOR_2"))
                        end

                        if storeConfig.Npc.NpcHandle then
                            TaskWanderStandard(storeConfig.Npc.NpcHandle, 10.0, 10)
                            SetEntityAsNoLongerNeeded(storeConfig.Npc.NpcHandle)
                            DeleteEntity(storeConfig.Npc.NpcHandle)
                            storeConfig.Npc.NpcHandle = nil
                        end

                        local distance = GetPlayerDistanceFromCoords(storeConfig.Blip.Pos)

                        if (distance <= storeConfig.distanceOpenStore) then
                            sleep = 0
                            UiPromptSetEnabled(OpenStores, false)
                        end
                    else
                        UiPromptSetEnabled(OpenStores, true)
                        if storeOpen(storeConfig, storeId) then
                            sleep = 0
                        end
                    end
                else
                    if storeOpen(storeConfig, storeId) then
                        sleep = 0
                    end
                end
            end
        end

        :: skip ::
        Wait(sleep)
    end
end)

RegisterNetEvent("jrs_stores:RefreshStorePrices", function(packed)
    if type(packed)~='table' then return end
    local SellItems, BuyItems, Stores = packed.sell,packed.buy,packed.stores
    if type(SellItems)=='table' then Config.SellItems = SellItems end
    if type(BuyItems)=='table' then Config.BuyItems = BuyItems end
    -- Retain existing local NPC/blip handles when synchronizing server locations.
    for id,cfg in pairs(Stores or {}) do
        local current=Config.Stores[id]
        if current then
            cfg.Blip.BlipHandle=current.Blip.BlipHandle
            cfg.Npc.NpcHandle=current.Npc.NpcHandle
            Config.Stores[id]=cfg
        end
    end
end)

AddEventHandler('onClientResourceStart', function(resourceName)
    if (GetCurrentResourceName() ~= resourceName) then
        return
    end
    Wait(1000)
    TriggerServerEvent("jrs_stores:GetRefreshedPrices")
end)

AddEventHandler('onResourceStop', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end


    UiPromptDelete(OpenStores)


    for key, value in pairs(Config.Stores) do
        if value.Npc.Allowed and value.Npc.NpcHandle then
            DeleteEntity(value.Npc.NpcHandle)
        end
        if value.Blip.Allowed and value.Blip.BlipHandle then
            RemoveBlip(value.Blip.BlipHandle)
        end
    end
end)






AddEventHandler('jrs_core:language:changed',function()
    if OpenStores~=0 then UiPromptSetText(OpenStores,VarString(10,'LITERAL_STRING',T.SubPrompt))end
end)
