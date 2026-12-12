-- jrs_clothing client: tailor dressing-room doorlocks (native DoorSystem).
-- Toggled with ClothingConfig.DoorLocks or the ToggleDoorLock / SetDoorLocksEnabled exports.

local NATIVE_SET_RATIO_LOCKED     = 0x1F1FABFE9B2A1254
local NATIVE_ENTITY_FROM_DOORHASH = 0xF7424890E4A094C0
local NATIVE_REGISTER_DOOR        = 0xD99229FE93B46286
local NATIVE_SET_DOOR_STATE       = 0x6BAB9442830C7F53
local NATIVE_SET_OPEN_RATIO       = 0xB6E6FBA95C7324AC

local DOOR_STATE_UNLOCKED = 0
local DOOR_STATE_LOCKED   = 1

local RegisteredDoors = {}

local function hash32(value)
    value = tonumber(value)
    if value == nil then return nil end
    value = math.floor(value) % 4294967296
    if value < 0 then value = value + 4294967296 end
    return value
end

local function registerDoor(hash)
    hash = hash32(hash)
    if not hash or hash == 0 then return false end
    if RegisteredDoors[hash] == true then return true end

    local registered = false
    if _G.IsDoorRegisteredWithSystem then
        local ok, res = pcall(IsDoorRegisteredWithSystem, hash)
        if ok and res == true then registered = true end
    end

    if not registered then
        local ok = pcall(function()
            Citizen.InvokeNative(NATIVE_REGISTER_DOOR, hash, true, true, false, 0, 0, false)
        end)
        registered = ok == true
    end

    RegisteredDoors[hash] = registered
    return registered
end

local function applyDoorPhysics(hash, locked, heading)
    hash = hash32(hash)
    if not hash or hash == 0 then return end

    registerDoor(hash)

    if locked then
        -- Force closed and lock
        pcall(function()
            Citizen.InvokeNative(NATIVE_SET_RATIO_LOCKED, hash, true)
            Citizen.InvokeNative(NATIVE_SET_OPEN_RATIO, hash, 0.0, true)
            Citizen.InvokeNative(NATIVE_SET_DOOR_STATE, hash, DOOR_STATE_LOCKED)
            Citizen.InvokeNative(NATIVE_SET_RATIO_LOCKED, hash, false)
        end)
    else
        -- Unlock
        pcall(function()
            Citizen.InvokeNative(NATIVE_SET_RATIO_LOCKED, hash, true)
            Citizen.InvokeNative(NATIVE_SET_DOOR_STATE, hash, DOOR_STATE_UNLOCKED)
        end)
    end

    -- Entity level stabilization if streamed
    local entity = 0
    local ok, res = pcall(function()
        return Citizen.InvokeNative(NATIVE_ENTITY_FROM_DOORHASH, hash, 0)
    end)
    if ok and res and res ~= 0 and DoesEntityExist(res) then
        entity = res
    elseif _G.GetEntityByDoorhash then
        local ok2, res2 = pcall(GetEntityByDoorhash, hash, 0)
        if ok2 and res2 and res2 ~= 0 and DoesEntityExist(res2) then
            entity = res2
        end
    end

    if entity ~= 0 and DoesEntityExist(entity) then
        if locked then
            if heading and tonumber(heading) then
                SetEntityHeading(entity, tonumber(heading) + 0.0)
            end
            FreezeEntityPosition(entity, true)
        else
            FreezeEntityPosition(entity, false)
        end
    end
end

-- Periodic thread to enforce door states
CreateThread(function()
    while true do
        local sleep = 1500
        local cfg = ClothingConfig and ClothingConfig.DoorLocks
        if cfg and cfg.Doors then
            local masterEnabled = cfg.Enabled ~= false
            local ped = PlayerPedId()
            local pCoords = (ped and ped ~= 0 and DoesEntityExist(ped)) and GetEntityCoords(ped) or nil

            if pCoords then
                for doorKey, doorData in pairs(cfg.Doors) do
                    if type(doorData) == 'table' then
                        local coords = doorData.coords
                        local dist = coords and #(pCoords - vector3(coords.x, coords.y, coords.z)) or 999.0
                        if dist <= 40.0 then
                            sleep = 300
                            local shouldLock = masterEnabled and (doorData.enabled ~= false) and (doorData.locked ~= false)
                            applyDoorPhysics(doorData.hash, shouldLock, doorData.heading)
                        end
                    end
                end
            end
        end
        Wait(sleep)
    end
end)

-- Exports & Events for toggling door lock on/off dynamically
exports('ToggleDoorLock', function(doorName, state)
    local cfg = ClothingConfig and ClothingConfig.DoorLocks
    if not cfg or not cfg.Doors then return false end
    local door = cfg.Doors[doorName]
    if not door then return false end

    if state ~= nil then
        door.locked = state == true
    else
        door.locked = not door.locked
    end

    local masterEnabled = cfg.Enabled ~= false and door.enabled ~= false
    applyDoorPhysics(door.hash, masterEnabled and door.locked, door.heading)
    return door.locked
end)

exports('SetDoorLocksEnabled', function(enabled)
    local cfg = ClothingConfig and ClothingConfig.DoorLocks
    if not cfg then return end
    cfg.Enabled = enabled == true
    if cfg.Doors then
        for _, door in pairs(cfg.Doors) do
            if type(door) == 'table' then
                local shouldLock = cfg.Enabled and (door.enabled ~= false) and (door.locked ~= false)
                applyDoorPhysics(door.hash, shouldLock, door.heading)
            end
        end
    end
end)

RegisterNetEvent('jrs_clothing:setDoorLock', function(doorName, state)
    local cfg = ClothingConfig and ClothingConfig.DoorLocks
    if not cfg or not cfg.Doors then return end
    local door = cfg.Doors[doorName]
    if door then
        door.locked = state == true
        local masterEnabled = cfg.Enabled ~= false and door.enabled ~= false
        applyDoorPhysics(door.hash, masterEnabled and door.locked, door.heading)
    end
end)
