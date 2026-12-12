-- Resource-local RPC service. Wire names and Callback facade remain compatible with existing integrations.
local RESOURCE, SERVER = GetCurrentResourceName(), IsDuplicityVersion()
local ASK, REPLY, RESET = RESOURCE .. ':callback:trigger', RESOURCE .. ':callback:response', RESOURCE .. ':callback:clear'
local NONE, CEILING, LIFETIME = -1, 2147483000, 30000
local MAX_PENDING, MAX_ARGS = math.huge, math.huge
local Rpc = { handlers = {}, pending = {}, count = 0, sequence = ((GetGameTimer() or 0) % 1000000) + 1000 }
-- Purchases and look writes wait for the server however long it takes, so
-- their pending entries are never dropped by the lifetime sweep.
local NO_EXPIRE = { ['jrs_barber:Purchase'] = true }
Callback = Callback or {}

local function report(message) print(('^1%s:^7 %s'):format(RESOURCE, tostring(message))) end
local function invoke(name, ...)
    local handler = Rpc.handlers[name]
    if not handler then report('No callback registered for: ' .. tostring(name)); return nil end
    local result = table.pack(pcall(handler.run, ...))
    if result[1] then return table.unpack(result, 2, result.n) end
    report(('Callback failed [%s]: %s'):format(name, tostring(result[2])))
    return nil
end
local function forget(ticket)
    if Rpc.pending[ticket] then Rpc.pending[ticket], Rpc.count = nil, Rpc.count - 1 end
end
local function reserve(name, receiver, peer)
    if type(receiver) ~= 'function' then return NONE end
    if Rpc.count >= MAX_PENDING then report('Too many pending callbacks; request dropped.'); return NONE end
    for _ = 1, 4096 do
        Rpc.sequence = Rpc.sequence >= CEILING and 1000 or Rpc.sequence + 1
        if not Rpc.pending[Rpc.sequence] then
            Rpc.pending[Rpc.sequence] = { name = name, receive = receiver, peer = peer, created = GetGameTimer() }
            Rpc.count = Rpc.count + 1
            return Rpc.sequence
        end
    end
    report('Callback request id pool exhausted.')
    return NONE
end
local function receive(ticket, origin, peer, ...)
    ticket = tonumber(ticket)
    if not ticket or ticket ~= ticket or ticket == NONE then return end
    local request = Rpc.pending[ticket]
    if not request or (request.peer ~= nil and peer ~= nil and tonumber(request.peer) ~= tonumber(peer)) then return end
    forget(ticket)
    local ok, err = pcall(request.receive, ...)
    if not ok then report(('Response callback failed [%s] from %s: %s'):format(tostring(request.name), tostring(origin), tostring(err))) end
end
local function localCall(name, receiver, ...)
    if not Rpc.handlers[name] then report('No local callback for: ' .. tostring(name)); return nil end
    if type(receiver) ~= 'function' then return invoke(name, ...) end
    receiver(invoke(name, ...))
    return true
end
function Callback.register(name, run)
    if type(name) ~= 'string' or name == '' or type(run) ~= 'function' then return false end
    Rpc.handlers[name] = { run = run, owner = GetInvokingResource() or RESOURCE }
    return true
end
function Callback.clearPending() Rpc.pending, Rpc.count = {}, 0 end

if SERVER then
    Callback.triggerServer = localCall

    local recent = {}
    AddEventHandler('playerDropped', function() recent[source] = nil end)
    local function admit(player)
        local now, window = GetGameTimer(), recent[player]
        if not window or now - window.since > 5000 then window = { since = now, count = 0 }; recent[player] = window end
        window.count = window.count + 1
        return window.count <= 40
    end
    RegisterNetEvent(ASK, function(name, ticket, origin, ...)
        local player = tonumber(source)
        if not player or player <= 0 or type(name) ~= 'string' or #name > 64 or not Rpc.handlers[name] then return end
        if type(ticket) ~= 'number' or select('#', ...) > MAX_ARGS then return end
        if not admit(player) then
            -- Answer instead of dropping, so a waiting client never hangs.
            if ticket ~= NONE then TriggerClientEvent(REPLY, player, ticket, origin or RESOURCE, nil) end
            return
        end
        if ticket == NONE then invoke(name, player, ...); return end
        TriggerClientEvent(REPLY, player, ticket, origin or RESOURCE, invoke(name, player, ...))
    end)

else
    Callback.triggerClient = localCall
    function Callback.triggerServer(name, receiver, ...)
        local ticket = reserve(name, receiver)
        TriggerServerEvent(ASK, name, ticket, GetInvokingResource() or RESOURCE, ...)
        return ticket ~= NONE
    end
    RegisterNetEvent(RESET, Callback.clearPending)
    RegisterNetEvent(REPLY, function(ticket, origin, ...) receive(ticket, origin, nil, ...) end)
    RegisterNetEvent(ASK, function(name, ticket, origin, ...)
        if tonumber(ticket) == NONE then invoke(name, ...); return end
        TriggerServerEvent(REPLY, ticket, origin or RESOURCE, invoke(name, ...))
    end)
end
Citizen.CreateThread(function()
    while true do
        Citizen.Wait(15000)
        local now = GetGameTimer()
        for ticket, request in pairs(Rpc.pending) do
            if not NO_EXPIRE[request.name] and now - request.created > LIFETIME then forget(ticket) end
        end
    end
end)
AddEventHandler('onResourceStop', function(resource)
    if resource == RESOURCE then Callback.clearPending() end
    for name, handler in pairs(Rpc.handlers) do if handler.owner == resource then Rpc.handlers[name] = nil end end
end)
