-- jrs_core restraint guard (client). Include FIRST in a resource's client scripts:
--     client_script '@jrs_core/shared/restraint_guard.lua'
--
-- While THIS player is tied (hogtied / being hogtied / cuffed / lassoed) and
-- alive, nothing the player presses does anything until someone frees them:
--   * every control read (IsControl*/IsDisabledControl*, also through
--     Citizen.InvokeNative) returns false in this resource, except mouse look
--   * client commands (key mappings like F2/F6 and chat commands) are ignored;
--     "-command" release halves still run so no key gets stuck held
--   * SetNuiFocus(true) is refused; a menu that already had focus loses it
--     while tied and gets it back automatically once the player is free
-- In jrs_core only, one extra thread disables all game controls every frame
-- and hides prompts, so vanilla actions (weapon wheel, pause, prompts, horse
-- whistle, the vanilla struggle-free) do nothing either.
-- Dead players are never "tied" here: jrs_doctors owns the death lockdown.
-- pma-voice is a separate resource and is not affected (players can talk).

if IsDuplicityVersion() or _G.__jrsRestraintGuardLoaded then return end
_G.__jrsRestraintGuardLoaded = true

local RESOURCE = GetCurrentResourceName()
local rawInvoke = Citizen.InvokeNative
local getTimer = GetGameTimer

local function flag(v)
    return v == true or v == 1
end

-- Mouse look stays usable so the tied player can still look around.
local ALLOWED = {
    [0xA987235F] = true, -- INPUT_LOOK_LR
    [0xD2047988] = true, -- INPUT_LOOK_UD
}

local function norm(action)
    local t = type(action)
    if t == 'number' then
        local i = math.tointeger(action)
        return i and (i & 0xFFFFFFFF) or nil
    end
    if t == 'string' then return GetHashKey(action) & 0xFFFFFFFF end
    return nil
end

---------------------------------------------------------------------------
-- Is this player tied? (cached 100 ms; natives run through the raw invoker)
---------------------------------------------------------------------------
local cachedAt, cachedTied = -1000, false

-- Downed / dead players belong to the jrs_doctors lockdown and its death menu.
local downed = false
AddEventHandler('jrs_doctors:client:gameplayLocked', function(value)
    downed = value == true
    cachedAt = -1000
end)

local function checkTied()
    if downed then return false end
    local ped = PlayerPedId()
    if not ped or ped == 0 or not DoesEntityExist(ped) then return false end
    if IsEntityDead(ped) or GetEntityHealth(ped) <= 0 then return false end
    local ok, tied = pcall(function()
        if flag(rawInvoke(0x3AA24CCC0D451379, ped, Citizen.ResultAsInteger())) then return true end -- IsPedHogtied
        if flag(rawInvoke(0xD453BB601D4A606E, ped, Citizen.ResultAsInteger())) then return true end -- IsPedBeingHogtied
        if flag(rawInvoke(0x74E559B3BC910685, ped, Citizen.ResultAsInteger())) then return true end -- IsPedCuffed
        if flag(rawInvoke(0x9682F850056C9ADE, ped, Citizen.ResultAsInteger())) then return true end -- IsPedLassoed
        return false
    end)
    return ok and tied == true
end

local function isTied()
    local now = getTimer()
    if now - cachedAt >= 100 then
        cachedAt = now
        cachedTied = checkTied()
    end
    return cachedTied
end

JRSRestraint = JRSRestraint or {}
JRSRestraint.IsTied = isTied

---------------------------------------------------------------------------
-- Control reads
---------------------------------------------------------------------------
local function wrapRead(raw)
    if type(raw) ~= 'function' then return raw end
    return function(pad, action, ...)
        if isTied() then
            local h = norm(action)
            if not (h and ALLOWED[h]) then return false end
        end
        return raw(pad, action, ...)
    end
end

IsControlJustPressed = wrapRead(IsControlJustPressed)
IsControlJustReleased = wrapRead(IsControlJustReleased)
IsControlPressed = wrapRead(IsControlPressed)
IsDisabledControlJustPressed = wrapRead(IsDisabledControlJustPressed)
IsDisabledControlJustReleased = wrapRead(IsDisabledControlJustReleased)
IsDisabledControlPressed = wrapRead(IsDisabledControlPressed)
-- IsControlReleased / IsDisabledControlReleased stay raw: "released" is the
-- idle answer and wrapping them could leave "wait for release" loops spinning.

-- Scripts that read controls by native hash through Citizen.InvokeNative.
-- (IsControlReleased / IsDisabledControlReleased are left out on purpose:
-- "released" = true is the safe idle answer.)
local readHashes = {
    [0x580417101DDB492F] = true, -- IsControlJustPressed
    [0x50F940259D3841E6] = true, -- IsControlJustReleased
    [0xF3A21BCD95725A4A] = true, -- IsControlPressed
    [0x91AEF906BCA88877] = true, -- IsDisabledControlJustPressed
    [0x305C8DCD79DA8B0F] = true, -- IsDisabledControlJustReleased
    [0xE2587F8CBBD87B1D] = true, -- IsDisabledControlPressed
}
local prevInvoke = Citizen.InvokeNative
Citizen.InvokeNative = function(hash, ...)
    if readHashes[hash] and isTied() then
        local _, action = ...
        local h = norm(action)
        if not (h and ALLOWED[h]) then return false end
    end
    return prevInvoke(hash, ...)
end

---------------------------------------------------------------------------
-- Client commands (RegisterKeyMapping hotkeys + typed commands)
---------------------------------------------------------------------------
if type(RegisterCommand) == 'function' then
    local rawRegister = RegisterCommand
    RegisterCommand = function(name, handler, restricted, ...)
        local cmd = tostring(name or '')
        if type(handler) == 'function' and cmd:sub(1, 1) ~= '-' then
            local inner = handler
            handler = function(...)
                if isTied() then return end
                return inner(...)
            end
        end
        return rawRegister(name, handler, restricted, ...)
    end
end

---------------------------------------------------------------------------
-- NUI focus: no menu opens while tied; an open one is paused, not broken
---------------------------------------------------------------------------
if type(SetNuiFocus) == 'function' then
    local rawSetNuiFocus = SetNuiFocus
    local wantFocus, wantCursor = false, false
    local suspended = false

    SetNuiFocus = function(hasFocus, hasCursor, ...)
        wantFocus, wantCursor = hasFocus == true, hasCursor == true
        if wantFocus and isTied() then
            suspended = true
            return rawSetNuiFocus(false, false)
        end
        suspended = false
        return rawSetNuiFocus(hasFocus, hasCursor, ...)
    end

    CreateThread(function()
        while true do
            if wantFocus or suspended then
                local tied = isTied()
                if tied and not suspended and wantFocus then
                    suspended = true
                    rawSetNuiFocus(false, false)
                elseif not tied and suspended then
                    suspended = false
                    if wantFocus then rawSetNuiFocus(true, wantCursor) end
                end
                Wait(100)
            else
                Wait(500)
            end
        end
    end)
end

---------------------------------------------------------------------------
-- jrs_core only: the frame-by-frame game control lock + one notice
---------------------------------------------------------------------------
if RESOURCE ~= 'jrs_core' then return end

local function notifyTied()
    pcall(function()
        if CoreNotifications and CoreNotifications.NotifyTip then
            CoreNotifications.NotifyTip((JRS_AR.text_952fc3eb9e9f54b3), 4000)
        end
    end)
end

local locked = false

CreateThread(function()
    while true do
        local tied = isTied()
        if tied and not locked then
            locked = true
            TriggerEvent('jrs_core:client:restrainedChanged', true)
            notifyTied()
        elseif not tied and locked then
            locked = false
            TriggerEvent('jrs_core:client:restrainedChanged', false)
        end

        if locked then
            DisableAllControlActions(0)
            DisableAllControlActions(1)
            DisableAllControlActions(2)
            EnableControlAction(0, 0xA987235F, true) -- look left/right
            EnableControlAction(0, 0xD2047988, true) -- look up/down
            pcall(rawInvoke, 0xF1622CE88A1946FB) -- UiPromptDisablePromptsThisFrame
            Wait(0)
        else
            Wait(150)
        end
    end
end)

exports('IsPlayerTied', function() return isTied() end)
