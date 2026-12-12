-- JRS barber request guard. Player state owns both throttles and the purchase lease.
JRSBarberGuard = {}
local Guard, players = JRSBarberGuard, {}
local LOCK_TTL_MS = 20000

local function playerState(sourceId)
    local src = tonumber(sourceId)
    if not src then return nil end
    if not players[src] then players[src] = { calls = {} } end
    return players[src]
end

function Guard.Throttle(src, action, interval)
    local state = playerState(src)
    if not state then return false end
    local now = GetGameTimer()
    if now - (state.calls[action] or -1000000) < (tonumber(interval) or 250) then return false end
    state.calls[action] = now
    return true
end

function Guard.Lock(src)
    local state = playerState(src)
    if not state then return false end
    local now = GetGameTimer()
    if state.lockAt and now - state.lockAt < LOCK_TTL_MS then return false end
    state.lockAt = now
    return true
end

function Guard.Unlock(src)
    local state = players[tonumber(src)]
    if state then state.lockAt = nil end
end

function Guard.Drop(src)
    src = tonumber(src)
    if src then players[src] = nil end
end

AddEventHandler('playerDropped', function() Guard.Drop(source) end)
