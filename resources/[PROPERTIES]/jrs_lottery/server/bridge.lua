JRSBridge = {}
local Core

local function coreApi()
    if GetResourceState('jrs_core') ~= 'started' then Core = nil return nil end
    if not Core then Core = exports.jrs_core:getCoreApi() end
    return Core
end

-- Exported function references belong to one Core resource instance.
AddEventHandler('onResourceStop', function(name) if name == 'jrs_core' then Core = nil end end)
AddEventHandler('onResourceStart', function(name) if name == 'jrs_core' then Core = nil end end)

function JRSBridge.character(src)
    local api = coreApi()
    if not api or not api.IsCharacterReady(src) then return nil end
    local character = api.GetCharacter(src)
    if type(character) ~= 'table' then return nil end
    local charId = tonumber(character.charIdentifier or character.charidentifier)
    if not charId or charId <= 0 or charId % 1 ~= 0
        or type(character.identifier) ~= 'string' or character.identifier == '' then return nil end
    local cash = tonumber(character.money) or 0
    if cash ~= cash or cash == math.huge or cash == -math.huge then return nil end
    return {
        identifier = character.identifier, charId = charId,
        firstname = tostring(character.firstname or ''), lastname = tostring(character.lastname or ''),
        money = cash
    }
end

function JRSBridge.sameCharacter(src, expected)
    if type(expected) ~= 'table' then return false end
    local current = JRSBridge.character(src)
    return current and current.identifier == expected.identifier and current.charId == expected.charId
end

function JRSBridge.isAlive(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return false end
    local player = Player(src)
    local state = player and player.state
    if not state then return false end
    for _, key in ipairs({ 'jrsIncapacitated', 'isDead', 'dead', 'downed' }) do
        if state[key] == true or state[key] == 1 then return false end
    end
    -- RedM may expose no server ped-health node. Zero maximum health means
    -- unavailable health data; JRS death/incapacity states still deny access.
    local hasMaximum, maximum = pcall(GetEntityMaxHealth, ped)
    if hasMaximum and type(maximum) == 'number' and maximum > 0 and maximum < math.huge then
        local hasHealth, health = pcall(GetEntityHealth, ped)
        return hasHealth and type(health) == 'number' and health == health and health > 0 and health < math.huge
    end
    return true
end

-- These exact signatures and boolean results are from the supplied JRS Core API.
function JRSBridge.removeCash(src, amount)
    local api = coreApi()
    return api ~= nil and api.removeMoney(src, 0, amount) == true
end
function JRSBridge.addCash(src, amount)
    local api = coreApi()
    return api ~= nil and api.addMoney(src, 0, amount) == true
end
function JRSBridge.notify(src, message)
    local api = coreApi()
    if api then api.NotifyTip(src, message, 5000) end
end
function JRSBridge.isAdmin(src)
    if src == 0 then return true end
    if not coreApi() then return false end
    return exports.jrs_core:IsAdmin(src) == true
end

