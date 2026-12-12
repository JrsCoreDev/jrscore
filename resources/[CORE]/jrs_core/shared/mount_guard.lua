-- jrs_core mount guard (client). Include FIRST in a resource's client_scripts:
--     '@jrs_core/shared/mount_guard.lua',
-- It wraps ClearPedTasks / ClearPedTasksImmediately in THAT resource only so a
-- script resetting its own animation can no longer knock a rider, a co-rider or
-- a wagon passenger out of the saddle, and can no longer wipe the task stack of
-- a horse that is carrying someone (which throws every rider off).
--   * seated ped      -> only the secondary (upper-body/anim) tasks are cleared
--   * horse w/ rider  -> the call is ignored
--   * everything else -> unchanged
-- A script that really must dismount someone sets _G.JRS_ALLOW_FORCE_CLEAR = true
-- around its call.

if IsDuplicityVersion() or _G.__jrsMountGuardLoaded then return end
_G.__jrsMountGuardLoaded = true

local rawClear = ClearPedTasks
local rawClearNow = ClearPedTasksImmediately
local rawClearSecondary = ClearPedSecondaryTask

local function exists(ent)
    return ent and ent ~= 0 and DoesEntityExist(ent)
end

-- true when `ped` is sitting on a horse or inside a wagon/vehicle
local function isSeated(ped)
    if not exists(ped) or IsEntityDead(ped) then return false end
    if IsPedOnMount(ped) then return true end
    local veh = GetVehiclePedIsIn(ped, false)
    return veh ~= nil and veh ~= 0
end

-- true when `ped` is a mount that currently carries somebody
local function carriesRider(ped)
    if not exists(ped) or IsEntityDead(ped) then return false end
    if not IsThisModelAHorse(GetEntityModel(ped)) then return false end
    local rider = Citizen.InvokeNative(0xB676EFDA03DADA52, ped, false, Citizen.ResultAsInteger()) -- GetRiderOfMount
    if rider and rider ~= 0 then return true end
    -- IsMountSeatFree: -1 = rider seat, 0 = co-rider seat
    if not Citizen.InvokeNative(0xAAB0FE202E9FC9F0, ped, -1, Citizen.ResultAsInteger()) then return true end
    if not Citizen.InvokeNative(0xAAB0FE202E9FC9F0, ped, 0, Citizen.ResultAsInteger()) then return true end
    return false
end

-- true when `ped` is alive and hogtied (0x3AA24CCC0D451379) or cuffed (0x74E559B3BC910685);
-- a generic ClearPedTasks from an unrelated script would free it.
local function isRestrained(ped)
    if not exists(ped) or IsEntityDead(ped) then return false end
    local hog = Citizen.InvokeNative(0x3AA24CCC0D451379, ped)
    if hog == true or hog == 1 then return true end
    local cuff = Citizen.InvokeNative(0x74E559B3BC910685, ped)
    if cuff == true or cuff == 1 then return true end
    -- a carrier of another human ped must not be cleared either, otherwise the
    -- carried hogtied player is dropped (GetFirstEntityPedIsCarrying 0xD806CD2A4F2C2996).
    local carried = Citizen.InvokeNative(0xD806CD2A4F2C2996, ped, Citizen.ResultAsInteger())
    if carried and carried ~= 0 and DoesEntityExist(carried) and IsPedHuman(carried) then
        return true
    end
    return false
end

local function guarded(raw)
    return function(ped, ...)
        if not _G.JRS_ALLOW_FORCE_CLEAR then
            if isRestrained(ped) then return end
            if isSeated(ped) then
                rawClearSecondary(ped)
                return
            end
            if carriesRider(ped) then return end
        end
        return raw(ped, ...)
    end
end

ClearPedTasks = guarded(rawClear)
ClearPedTasksImmediately = guarded(rawClearNow)
