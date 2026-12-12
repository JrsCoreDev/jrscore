local C = AdminClient
local E = C.effects
local function model(name)
    local hash = joaat(name)
    if not IsModelValid(hash) then
        error("unknown_model")
    end
    RequestModel(hash)
    local deadline = GetGameTimer() + 8000
    while not HasModelLoaded(hash) and GetGameTimer() < deadline do
        Wait(10)
    end
    if not HasModelLoaded(hash) then
        SetModelAsNoLongerNeeded(hash)
        error("model_timeout")
    end
    return hash
end
function C.cleanupEntities()
    for _, entity in ipairs(C.entities) do
        if DoesEntityExist(entity) then
            SetEntityAsMissionEntity(entity, true, true)
            DeleteEntity(entity)
        end
    end
    C.entities = {}
end
local function spawn(kind, v)
    local active = {}
    for _, entity in ipairs(C.entities) do
        if DoesEntityExist(entity) then
            active[#active + 1] = entity
        end
    end
    C.entities = active
    if #active >= AdminConfig.MaxSpawnedEntities then
        return C.tip((JRS_AR.text_e3403fc386a6d479))
    end
    local hash = model(v.model)
    if (kind == "wagon" and not IsModelAVehicle(hash)) or (kind == "ped" and not IsModelAPed(hash)) then
        SetModelAsNoLongerNeeded(hash)
        error("invalid_model_type")
    end
    local p = GetOffsetFromEntityInWorldCoords(PlayerPedId(), 0.0, 3.0, 0.0)
    local entity
    if kind == "prop" then
        entity = CreateObject(hash, p.x, p.y, p.z, true, true, false)
    elseif kind == "wagon" then
        entity = CreateVehicle(hash, p.x, p.y, p.z, GetEntityHeading(PlayerPedId()), true, true, false)
    else
        entity = CreatePed(hash, p.x, p.y, p.z, GetEntityHeading(PlayerPedId()), true, true, false, false)
    end
    SetModelAsNoLongerNeeded(hash)
    if entity and entity ~= 0 then
        SetEntityAsMissionEntity(entity, true, true)
        if kind == "ped" then
            Citizen.InvokeNative(0x77FF8D35EEC6BBC4, entity, 1, 0)
        end
        C.entities[#C.entities + 1] = entity
    else
        error("spawn_failed")
    end
end
E.spawn_horse = function(v)
    if not v.model:lower():match("^a_c_horse_") then
        error("invalid_horse")
    end
    spawn("ped", v)
end
E.spawn_ped = function(v)
    spawn("ped", v)
end
E.spawn_wagon = function(v)
    spawn("wagon", v)
end
E.spawn_prop = function(v)
    spawn("prop", v)
end
local function remove(entity)
    if not entity or entity == 0 or IsPedAPlayer(entity) then
        return
    end
    if IsEntityAVehicle(entity) then
        for seat = -1, GetVehicleMaxNumberOfPassengers(entity) - 1 do
            if GetPedInVehicleSeat(entity, seat) ~= 0 then
                return
            end
        end
    end
    NetworkRequestControlOfEntity(entity)
    local deadline = GetGameTimer() + 750
    while not NetworkHasControlOfEntity(entity) and GetGameTimer() < deadline do
        Wait(0)
        NetworkRequestControlOfEntity(entity)
    end
    if NetworkHasControlOfEntity(entity) then
        SetEntityAsMissionEntity(entity, true, true)
        DeleteEntity(entity)
    end
end
E.delete_entity = function()
    local hit, entity = GetEntityPlayerIsFreeAimingAt(PlayerId())
    if hit then
        remove(entity)
    else
        C.tip((JRS_AR.text_d32d164f241d9266))
    end
end
E.delete_wagons = function(v)
    local p = GetEntityCoords(PlayerPedId())
    for _, vehicle in ipairs(GetGamePool("CVehicle")) do
        if #(GetEntityCoords(vehicle) - p) <= v.radius then
            remove(vehicle)
        end
    end
end
E.scenario = function(v)
    TaskStartScenarioInPlaceHash(PlayerPedId(), joaat(v.scenario), -1, true, 0, 0, false)
end
E.stop_scenario = function()
    ClearPedTasks(PlayerPedId())
end
E.imap = function(v)
    if v.enabled == "on" then
        RequestImap(v.hash)
    else
        RemoveImap(v.hash)
    end
end
CreateThread(function()
    while true do
        if C.state.coords then
            Wait(0)
            local p = GetEntityCoords(PlayerPedId())
            local h = GetEntityHeading(PlayerPedId())
            SendNUIMessage({
                type = "coords",
                text = ("X %.3f   Y %.3f   Z %.3f   H %.2f"):format(p.x, p.y, p.z, h),
            })
            Wait(100)
        else
            Wait(500)
        end
    end
end)
