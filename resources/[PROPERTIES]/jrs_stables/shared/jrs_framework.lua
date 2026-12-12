-- Copyright (c) JRS. Resource-local integration with the public JRS Core API.
-- Load this once as a shared script before implementation files.
JRSFramework = { Callback = {} }
local registrations = {}
local function api() return exports.jrs_core:getCoreApi() end

if IsDuplicityVersion() then
    function JRSFramework.getUser(src)
        src = tonumber(src)
        if not src or JRSStablesReady == false then return nil end
        local core = api()
        if not core.IsCharacterReady(src) then return nil end
        local character = core.GetCharacter(src)
        if type(character) ~= 'table' or not character.identifier or not character.charIdentifier then return nil end
        -- Public character methods require source as their first argument.
        character.jobGrade = tonumber(character.jobgrade or character.jobGrade) or 0
        local owner=tostring(character.identifier)..':'..tostring(character.charIdentifier)
        for _,method in ipairs({'addCurrency','removeCurrency'}) do
            local original=character[method]
            character[method]=function(player,currency,amount)
                local current=api().GetCharacter(src)
                if tonumber(player)~=src or not current or tostring(current.identifier)..':'..tostring(current.charIdentifier)~=owner then return false end
                return original(src,currency,amount)
            end
        end
        return { getUsedCharacter = character }
    end
    local function register(name, handler)
        return api().Rpc(name, function(src, ...)
            local response = promise.new()
            local answered = false
            local function reply(...)
                if answered then return end
                answered = true
                response:resolve(table.pack(...))
            end
            local ok, err = pcall(handler, src, reply, ...)
            if not ok then
                print(('[%s] Callback %s failed: %s'):format(GetCurrentResourceName(), name, tostring(err)))
                reply(false)
            elseif not answered then
                SetTimeout(20000, function() reply(false) end)
            end
            local values = Citizen.Await(response)
            return table.unpack(values, 1, values.n)
        end)
    end
    function JRSFramework.Callback.Register(name, handler)
        registrations[name] = handler
        return register(name, handler)
    end
    AddEventHandler('onResourceStart', function(resource)
        if resource ~= 'jrs_core' then return end
        for name, handler in pairs(registrations) do register(name, handler) end
    end)
else
    function JRSFramework.Callback.TriggerAsync(name, callback, ...)
        local answered = false
        local function reply(...)
            if answered then return end
            answered = true
            callback(...)
        end
        SetTimeout(20000, function() reply(false) end)
        return api().Rpc(name, reply, ...)
    end
    function JRSFramework.Callback.TriggerAwait(name, ...)
        local response = promise.new()
        JRSFramework.Callback.TriggerAsync(name, function(...) response:resolve(table.pack(...)) end, ...)
        local values = Citizen.Await(response)
        return table.unpack(values, 1, values.n)
    end
end
setmetatable(JRSFramework, { __index = function(_, key)
    return function(...) return api()[key](...) end
end })

function JRSFramework.Hour()
    if not IsDuplicityVersion() then return GetClockHours() end
    if GetResourceState('weathersync')~='started' then return nil end
    local ok,time=pcall(function() return exports.weathersync:getTime() end)
    return ok and type(time)=='table' and tonumber(time.hour) or nil
end
