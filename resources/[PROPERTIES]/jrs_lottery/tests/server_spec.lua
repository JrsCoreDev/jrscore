-- Run from the resource directory using Lua 5.4: lua tests/server_spec.lua
-- Behavioral tests with an in-memory SQL/Core harness, not a live RedM/MySQL test.
local function copy(value)
    if type(value) ~= 'table' then return value end
    local result = {}
    for k, v in pairs(value) do result[k] = copy(v) end
    return result
end

local schemaSQL = LOTTERY_TEST_SCHEMA
if not schemaSQL then
    local file = assert(io.open('installation/jrs_lottery.sql', 'rb'))
    schemaSQL = file:read('*a'); file:close()
end

local function newWorld(existing, configOverride, startup)
    startup = startup or {}
    local w = { db = existing or { tickets = {}, rewards = {}, draws = {} },
        time = 100000, ms = 0, events = {}, commands = {}, threads = {}, logs = {},
        notices = {}, clients = {}, calls = { add = 0, remove = 0, http = 0, ddl = 0 } }
    w.db.schema = w.db.schema or {}
    w.players = {
        [1] = { identifier = 'license:test', charIdentifier = 11, firstname = 'Alice', lastname = 'One', money = 100 },
        [2] = { identifier = 'license:other', charIdentifier = 22, firstname = 'Bob', lastname = 'Two', money = 100 }
    }
    w.position, w.bucket = {}, {}
    local e = setmetatable({}, { __index = _G })
    w.env = e
    e.GetCurrentResourceName = function() return 'jrs_lottery' end
    e.LoadResourceFile = function(resource, filename)
        assert(resource == 'jrs_lottery' and filename == 'installation/jrs_lottery.sql')
        if startup.schema == false then return nil end
        if startup.schema ~= nil then return startup.schema end
        return schemaSQL
    end
    e.os = setmetatable({ time = function() return w.time end }, { __index = os })
    e.print = function(v) w.logs[#w.logs + 1] = v end
    e.vector3 = function(x, y, z) return { x = x, y = y, z = z } end
    e.GetGameTimer = function() return w.ms end
    e.GetPlayerName = function(src) return w.players[src] and 'Player' or nil end
    e.GetPlayerRoutingBucket = function(src) return w.bucket[src] or 0 end
    e.GetPlayerPed = function(src) return w.players[src] and src or 0 end
    e.DoesEntityExist = function(ped) return w.players[ped] ~= nil and not w.missingPed end
    e.GetEntityHealth = function() if w.serverHealth ~= nil then return w.serverHealth end return w.dead and 0 or 100 end
    e.GetEntityMaxHealth = function() return w.serverMaxHealth or 100 end
    e.GetResourceState = function(name) return name == 'jrs_core' and (w.coreState or 'started') or 'started' end
    e.IsDuplicityVersion = function() return true end
    e.Player = function(src)
        local state = { jrsLanguage = w.languages and w.languages[src] or 'en', isDead = w.dead == true }
        for key, value in pairs(w.status or {}) do state[key] = value end
        return { state = state }
    end
    e.AddStateBagChangeHandler = function() end
    e.GetEntityCoords = function(ped) return w.position[ped] or e.Config.LotteryStations[1].coords end
    e.GetPlayers = function() local p = {} for src in pairs(w.players) do p[#p + 1] = tostring(src) end return p end
    e.CreateThread = function(fn) w.threads[#w.threads + 1] = fn end
    e.Wait = function() coroutine.yield() end
    e.RegisterNetEvent = function(name, fn) assert(not w.events[name]); w.events[name] = fn end
    e.AddEventHandler = function(name, fn)
        local previous = w.events[name]
        w.events[name] = function(...) if previous then previous(...) end; return fn(...) end
    end
    e.RegisterCommand = function(name, fn) w.commands[name] = fn end
    e.TriggerClientEvent = function(name, src, data) w.clients[#w.clients + 1] = { name, src, copy(data) } end
    e.PerformHttpRequest = function() w.calls.http = w.calls.http + 1 end
    e.json = { encode = function() return '<json>' end }
    local core = {}
    core.IsCharacterReady = function(src) return w.players[src] ~= nil and not w.unready end
    core.GetCharacter = function(src) return w.players[src] end
    core.NotifyTip = function(src, message) w.notices[#w.notices + 1] = { src, message } end
    core.removeMoney = function(src, currency, amount)
        assert(currency == 0)
        w.calls.remove = w.calls.remove + 1
        if w.throwRemove then error('ambiguous money result') end
        if w.rejectRemove or not w.players[src] or w.players[src].money < amount then return false end
        w.players[src].money = w.players[src].money - amount
        return true
    end
    core.addMoney = function(src, currency, amount)
        assert(currency == 0)
        w.calls.add = w.calls.add + 1
        if w.throwAdd then error('ambiguous money result') end
        if w.rejectAdd or not w.players[src] then return false end
        w.players[src].money = w.players[src].money + amount
        return true
    end
    e.exports = { jrs_core = { getCoreApi = function()
        w.apiReads = (w.apiReads or 0) + 1
        local generation, api = w.coreGeneration, {}
        for name, fn in pairs(core) do
            api[name] = function(...) assert(generation == w.coreGeneration, 'stale Core API'); return fn(...) end
        end
        return api
    end, IsAdmin = function(_, src) return src == 1 end } }

    local function matches(row, identifier, charId, roundId, status)
        return (not identifier or row.identifier == identifier) and (not charId or row.char_id == charId)
            and (not roundId or row.round_id == roundId) and (not status or row.status == status)
    end
    local function selectRows(rows, predicate)
        local result = {} for _, row in ipairs(rows) do if predicate(row) then result[#result + 1] = copy(row) end end
        return result
    end
    local function hook(query)
        local tableName = query:match('FROM%s+`?(jrs_lottery_[%w_]+)')
            or query:match('INTO%s+`?(jrs_lottery_[%w_]+)') or query:match('UPDATE%s+`?(jrs_lottery_[%w_]+)')
        if tableName then assert(w.db.schema[tableName], 'Table does not exist: ' .. tableName) end
        if w.hook and query:find(w.hook.pattern, 1, true) then
            local action = w.hook.fn; w.hook = nil; action()
        end
        if w.pausePattern and query:find(w.pausePattern, 1, true) then
            w.pausePattern = nil; coroutine.yield('sql-paused')
        end
    end
    local function scalar(q, p)
        p = p or {}; hook(q)
        if q:find('FROM information_schema.TABLES', 1, true) then return w.db.schema[p[1]] and 1 or 0 end
        local rows
        if q:find('FROM jrs_lottery_tickets', 1, true) then
            rows = selectRows(w.db.tickets, function(t)
                if q:find("IN ('preparing', 'review')", 1, true) then
                    return matches(t, p[1], p[2]) and (t.status == 'preparing' or t.status == 'review')
                end
                if #p > 0 then return matches(t, p[2], p[3], p[1], p[4]) end
                return true
            end)
        elseif q:find('FROM jrs_lottery_rewards', 1, true) then
            rows = selectRows(w.db.rewards, function(r)
                if #p > 0 then return matches(r, p[1], p[2], nil, p[3]) end
                return not q:find("status = 'processing'", 1, true) or r.status == 'processing'
            end)
        elseif q:find('FROM jrs_lottery_draws', 1, true) then return #w.db.draws
        else error('Unknown scalar: ' .. q) end
        if q:find('SUM(amount)', 1, true) then local sum = 0 for _, r in ipairs(rows) do sum = sum + r.amount end return sum end
        return #rows
    end
    local function query(q, p)
        p = p or {}; hook(q)
        local created = q:match('^%s*CREATE TABLE IF NOT EXISTS%s+`(jrs_lottery_[%w_]+)`')
        if created then
            w.calls.ddl = w.calls.ddl + 1
            if startup.failCreate == true or startup.failCreate == created then error('CREATE permission denied') end
            w.db.schema[created] = true
            return {}
        end
        if q:find('FROM jrs_lottery_tickets', 1, true) then
            return selectRows(w.db.tickets, function(t)
                if #p > 0 then return matches(t, nil, nil, p[1], p[2]) end
                return t.status == 'preparing' or t.status == 'review'
            end)
        elseif q:find('FROM jrs_lottery_rewards', 1, true) then
            return selectRows(w.db.rewards, function(r)
                if #p > 0 then return matches(r, p[1], p[2], nil, p[3]) end
                return r.status == 'processing'
            end)
        end
        error('Unknown query: ' .. q)
    end
    local function insert(q, p)
        p = p or {}; hook(q)
        if q:find('INTO jrs_lottery_state', 1, true) then
            w.db.state = w.db.state or { id = 1, round_id = 1, next_draw = p[1], jackpot = 0 }; return 1
        elseif q:find('INTO jrs_lottery_tickets', 1, true) then
            local id = #w.db.tickets + 1
            w.db.tickets[id] = { id = id, round_id = p[1], identifier = p[2], char_id = p[3], firstname = p[4], lastname = p[5], price = p[6], status = 'preparing' }
            if w.afterTicketInsert then w.afterTicketInsert(); w.afterTicketInsert = nil end
            return id
        elseif q:find('INTO jrs_lottery_draws', 1, true) then
            for _, row in ipairs(w.db.draws) do assert(row.round_id ~= p[1], 'duplicate draw') end
            w.db.draws[#w.db.draws + 1] = { round_id = p[1], ticket_id = p[2], winner_name = p[3], amount = p[4] or 0 }; return #w.db.draws
        elseif q:find('INTO jrs_lottery_rewards', 1, true) then
            for _, row in ipairs(w.db.rewards) do assert(row.round_id ~= p[1], 'duplicate reward') end
            local id = #w.db.rewards + 1
            w.db.rewards[id] = { id = id, round_id = p[1], identifier = p[2], char_id = p[3], amount = p[4], status = 'pending' }; return id
        end
        error('Unknown insert: ' .. q)
    end
    local function update(q, p)
        hook(q)
        if w.failPaid and q:find('paid_at', 1, true) then error('DB failed after payout') end
        if q:find('UPDATE jrs_lottery_state', 1, true) then
            if q:find('round_id = round_id + 1', 1, true) then
                w.db.state.round_id = w.db.state.round_id + 1; w.db.state.next_draw = p[1]; w.db.state.jackpot = 0
            else w.db.state.jackpot = w.db.state.jackpot + p[1] end
            return 1
        elseif q:find('UPDATE jrs_lottery_tickets', 1, true) then
            for _, t in ipairs(w.db.tickets) do if t.id == p[2] then t.status = p[1]; return 1 end end
            return 0
        elseif q:find('UPDATE jrs_lottery_rewards', 1, true) then
            local n = 0
            for _, r in ipairs(w.db.rewards) do
                if q:find('WHERE identifier', 1, true) then
                    if matches(r, p[3], p[4], nil, p[5]) then r.status = p[1]; r.claim_token = p[2]; n = n + 1 end
                elseif r.claim_token == p[2] then
                    r.status = p[1]; if q:find('claim_token = NULL', 1, true) then r.claim_token = nil end; n = n + 1
                end
            end
            return n
        end
        error('Unknown update: ' .. q)
    end
    e.MySQL = {
        ready = function(fn) fn() end,
        scalar = { await = scalar }, query = { await = query }, insert = { await = insert }, update = { await = update },
        single = { await = function(q) hook(q); return copy(w.db.state) end },
        transaction = { await = function(statements)
            if w.failTransaction then w.failTransaction = false return false end
            local before = copy(w.db)
            local ok = pcall(function()
                for _, statement in ipairs(statements) do
                    if statement.query:find('INSERT', 1, true) then insert(statement.query, statement.values)
                    else update(statement.query, statement.values) end
                end
            end)
            if not ok then w.db = before end
            return ok
        end }
    }
    assert(loadfile((arg and arg[1]) or '../../[CORE]/jrs_core/shared/jrs_lang.lua', 't', e))()
    assert(loadfile('config.lua', 't', e))()
    for key, value in pairs(configOverride or {}) do e.Config[key] = value end
    assert(loadfile('locales/en.lua', 't', e))()
    assert(loadfile('locales/ar.lua', 't', e))()
    assert(loadfile('server/config.lua', 't', e))()
    assert(loadfile('server/bridge.lua', 't', e))()
    assert(loadfile('server/server.lua', 't', e))()
    function w:fire(action, src, index)
        self.ms = self.ms + 2000; e.source = src
        assert(self.events['jrs_lottery:server:' .. action])(index or 1)
    end
    function w:forceDraw(src) self.commands.jrs_lottery_draw(src or 0) end
    return w
end

local passed = 0
local function test(name, fn) fn(); passed = passed + 1; print('PASS ' .. name) end
local function eq(a, b) assert(a == b, ('Expected %s, got %s'):format(tostring(b), tostring(a))) end

test('purchase checks cash, seeds once, enforces cap', function()
    local w = newWorld()
    for _ = 1, 4 do w:fire('buy', 1) end
    eq(w.players[1].money, 85); eq(#w.db.tickets, 3); eq(w.db.state.jackpot, 25)
    w.players[2].money = 0; w:fire('buy', 2); eq(#w.db.tickets, 3)
end)
test('distance, routing bucket and readiness gates', function()
    local w = newWorld(); w.position[1] = { x = 0, y = 0, z = 0 }; w:fire('buy', 1)
    w.position[1] = nil; w.bucket[1] = 7; w:fire('buy', 1)
    w.bucket[1] = 0; w.unready = true; w:fire('buy', 1)
    eq(w.calls.remove, 0); eq(#w.db.tickets, 0)
end)
test('malformed station requests cannot charge', function()
    local w = newWorld()
    for _, index in ipairs({ '1', 1.5, 0, -1, 999, {} }) do w:fire('buy', 1, index) end
    eq(w.calls.remove, 0)
end)
test('character switch after reservation cancels purchase', function()
    local w = newWorld()
    w.afterTicketInsert = function() w.players[1].charIdentifier = 12 end
    w:fire('buy', 1); eq(w.calls.remove, 0); eq(w.db.tickets[1].status, 'cancelled')
end)
test('disconnect after ticket reservation cannot charge reused source', function()
    local w = newWorld(); w.afterTicketInsert = function() w.players[1] = nil end
    w:fire('buy', 1); eq(w.calls.remove, 0); eq(w.db.tickets[1].status, 'cancelled')
end)
test('draw stores exactly one reward; next round resets jackpot', function()
    local w = newWorld(); w:fire('buy', 1); w:forceDraw()
    eq(#w.db.rewards, 1); eq(w.db.rewards[1].amount, 15); eq(w.db.state.jackpot, 0); eq(w.db.state.round_id, 2)
    w:forceDraw(); eq(#w.db.rewards, 1); eq(#w.db.draws, 2)
    w:fire('buy', 1); eq(w.db.state.jackpot, 15)
end)
test('draw rollback preserves tickets, jackpot and deadline', function()
    local w = newWorld(); w:fire('buy', 1); w.failTransaction = true; w:forceDraw()
    eq(w.db.state.round_id, 1); eq(w.db.state.jackpot, 15); eq(#w.db.rewards, 0)
    w:forceDraw(); eq(w.db.state.round_id, 2); eq(#w.db.rewards, 1)
end)
test('claim sums multiple draws and cannot be replayed', function()
    local w = newWorld()
    for _ = 1, 2 do w:fire('buy', 1); w:forceDraw() end
    w:fire('claim', 1); eq(w.players[1].money, 120); eq(w.calls.add, 1)
    w:fire('claim', 1); eq(w.players[1].money, 120); eq(w.calls.add, 1)
end)
test('different character on same account cannot claim', function()
    local w = newWorld(); w:fire('buy', 1); w:forceDraw(); w.players[1].charIdentifier = 12
    w:fire('claim', 1); eq(w.calls.add, 0); eq(w.db.rewards[1].status, 'pending')
end)
test('failed cash API preserves reward for retry', function()
    local w = newWorld(); w:fire('buy', 1); w:forceDraw(); w.rejectAdd = true; w:fire('claim', 1)
    eq(w.db.rewards[1].status, 'pending'); eq(w.players[1].money, 95)
    w.rejectAdd = false; w:fire('claim', 1); eq(w.players[1].money, 110)
end)
test('ambiguous payout and final-record failure are never replayed', function()
    for _, mode in ipairs({ 'throwAdd', 'failPaid' }) do
        local w = newWorld(); w:fire('buy', 1); w:forceDraw(); w[mode] = true; w:fire('claim', 1)
        eq(w.db.rewards[1].status, 'processing'); w[mode] = false; w:fire('claim', 1); eq(w.calls.add, 1)
    end
end)
test('failed purchase commit is held rather than sold twice', function()
    local w = newWorld(); w.failTransaction = true; w:fire('buy', 1)
    eq(w.players[1].money, 95); eq(w.db.tickets[1].status, 'preparing'); eq(w.db.state.jackpot, 0)
    w:fire('buy', 1); eq(w.calls.remove, 1); eq(#w.db.tickets, 1)
end)
test('claim character switch during reservation restores pending', function()
    local w = newWorld(); w:fire('buy', 1); w:forceDraw()
    w.hook = { pattern = 'UPDATE jrs_lottery_rewards SET status = ?, claim_token = ?', fn = function() w.players[1].charIdentifier = 12 end }
    w:fire('claim', 1); eq(w.calls.add, 0); eq(w.db.rewards[1].status, 'pending')
end)
test('concurrent request is blocked while SQL awaits', function()
    local w = newWorld(); w.pausePattern = 'INSERT INTO jrs_lottery_tickets'
    local co = coroutine.create(function() w:fire('buy', 1) end)
    local ok, reason = coroutine.resume(co); assert(ok); eq(reason, 'sql-paused')
    w:fire('buy', 2); eq(w.calls.remove, 0)
    assert(coroutine.resume(co)); eq(w.calls.remove, 1); eq(#w.db.tickets, 1)
    w:fire('buy', 2); eq(w.calls.remove, 2); eq(w.db.state.jackpot, 20)
end)
test('request cooldown blocks same-frame double purchase', function()
    local w = newWorld(); w:fire('buy', 1)
    w.env.source = 1; w.events['jrs_lottery:server:buy'](1)
    eq(w.calls.remove, 1); eq(#w.db.tickets, 1)
end)
test('restart preserves deadline, pending reward and held claims', function()
    local w = newWorld(); w:fire('buy', 1); local deadline = w.db.state.next_draw
    local restarted = newWorld(copy(w.db)); eq(restarted.db.state.next_draw, deadline); eq(restarted.db.state.jackpot, 15)
    restarted:forceDraw(); restarted.failPaid = true; restarted:fire('claim', 1)
    local again = newWorld(copy(restarted.db)); again:fire('claim', 1); eq(again.calls.add, 0)
end)
test('admin permission is read from JRS Core and draw is private', function()
    local w = newWorld(); w:fire('buy', 1); w:forceDraw(2); eq(w.db.state.round_id, 1)
    w:forceDraw(1); eq(w.db.state.round_id, 2)
    eq(w.events['jrs_lottery:server:draw'], nil); eq(w.events['jrs_lottery:server:winner'], nil)
    eq(w.events['jrs_lottery:server:insertwinner'], nil); eq(w.events['jrs_lottery:server:clear'], nil)
end)
test('timer draws overdue round once; idle timer does not query SQL', function()
    local w = newWorld(); w:fire('buy', 1)
    local co = coroutine.create(w.threads[1]); assert(coroutine.resume(co))
    eq(w.db.state.round_id, 1)
    w.time = w.db.state.next_draw + 1; assert(coroutine.resume(co)); eq(w.db.state.round_id, 2)
    assert(coroutine.resume(co)); eq(w.db.state.round_id, 2)
end)

test('dead or missing player ped cannot purchase or collect', function()
    local w = newWorld(); w:fire('buy', 1); w:forceDraw()
    for _, mode in ipairs({ 'dead', 'missingPed' }) do
        w[mode] = true; w:fire('buy', 1); w:fire('claim', 1); w[mode] = false
    end
    eq(w.calls.remove, 1); eq(w.calls.add, 0); eq(w.db.rewards[1].status, 'pending')
    w:fire('claim', 1); eq(w.calls.add, 1)
end)

test('death during ticket or claim reservation cannot move cash', function()
    local w = newWorld(); w.afterTicketInsert = function() w.dead = true end
    w:fire('buy', 1); eq(w.calls.remove, 0); eq(w.db.tickets[1].status, 'cancelled')
    w.dead = false; w:fire('buy', 1); w:forceDraw()
    w.hook = { pattern = 'UPDATE jrs_lottery_rewards SET status = ?, claim_token = ?', fn = function() w.dead = true end }
    w:fire('claim', 1); eq(w.calls.add, 0); eq(w.db.rewards[1].status, 'pending')
end)

test('Core restart invalidates exports and safely blocks payments while stopped', function()
    local w = newWorld(); w:fire('buy', 1); w:forceDraw(); local reads = w.apiReads
    w.coreState = 'stopped'; w.coreGeneration = 1; w.events.onResourceStop('jrs_core')
    w:fire('buy', 1); w:fire('claim', 1); eq(w.calls.remove, 1); eq(w.calls.add, 0)
    w.coreState = 'started'; w.events.onResourceStart('jrs_core'); w:fire('claim', 1)
    eq(w.calls.add, 1); assert(w.apiReads > reads); eq(w.db.rewards[1].status, 'paid')
end)

test('malformed character identities and balances cannot charge', function()
    local w = newWorld()
    for _, id in ipairs({ 0, -1, 11.5, math.huge, 0/0 }) do
        w.players[1].charIdentifier = id; w:fire('buy', 1)
    end
    w.players[1].charIdentifier = 11; w.players[1].identifier = ''; w:fire('buy', 1)
    w.players[1].identifier = 'license:test'
    for _, cash in ipairs({ math.huge, -math.huge, 0/0 }) do w.players[1].money = cash; w:fire('buy', 1) end
    eq(w.calls.remove, 0); eq(#w.db.tickets, 0)
end)

test('purchase, winnings and announcements follow each player language', function()
    local w = newWorld(); w.languages = { [1] = 'ar', [2] = 'en' }; w:fire('buy', 1)
    eq(w.notices[1][2], w.env._UL('ar', 'bought', 5)); w:forceDraw()
    local received = {}
    for _, notice in ipairs(w.notices) do received[notice[1]] = notice[2] end
    eq(received[1], w.env._UL('ar', 'winner', 'Alice One', 15))
    eq(received[2], w.env._UL('en', 'winner', 'Alice One', 15))
    w:fire('claim', 1); eq(w.notices[#w.notices][2], w.env._UL('ar', 'claimed', 15))
end)

test('private winner announcement is translated without exposing the name', function()
    local w = newWorld(nil, { AnnounceWinner = false }); w.languages = { [1] = 'ar' }
    w:fire('buy', 1); w:forceDraw()
    for _, notice in ipairs(w.notices) do
        if notice[1] == 1 then assert(not notice[2]:find('Alice', 1, true)) end
    end
    local found = false
    for _, notice in ipairs(w.notices) do
        if notice[1] == 1 and notice[2] == w.env._UL('ar', 'completed') then found = true end
    end
    assert(found)
end)

test('invalid saved state keeps the resource unavailable', function()
    for _, invalid in ipairs({ false, 'bad', -1, math.huge }) do
        local w = newWorld({ tickets = {}, rewards = {}, draws = {}, state = { id = 1, round_id = 1, next_draw = invalid, jackpot = 0 } })
        eq(#w.threads, 0); w:fire('buy', 1); eq(w.calls.remove, 0)
        eq(w.notices[#w.notices][2], w.env._UL('en', 'unavailable'))
    end
end)

test('invalid timing configuration stops before accepting requests', function()
    for _, config in ipairs({ { WinnerPickTime = math.huge }, { WinnerPickTime = 0/0 },
        { ServerDistance = math.huge }, { StatusRefresh = math.huge }, { ActionCooldown = '1500' } }) do
        local w = newWorld(nil, config); eq(#w.threads, 0); w:fire('buy', 1); eq(w.calls.remove, 0)
    end
end)

test('fresh database creates all four tables before reading or accepting payments', function()
    local w = newWorld(); eq(w.calls.ddl, 4); eq(#w.threads, 1)
    for _, name in ipairs({ 'state', 'tickets', 'draws', 'rewards' }) do eq(w.db.schema['jrs_lottery_' .. name], true) end
    w:fire('buy', 1); eq(w.players[1].money, 95); eq(w.db.tickets[1].status, 'active')
    w:forceDraw(); w:fire('claim', 1); eq(w.db.rewards[1].status, 'paid'); eq(w.calls.add, 1)
end)

test('installed database needs no CREATE permission and retains financial records', function()
    local w = newWorld(); w:fire('buy', 1); w:forceDraw(); w:fire('buy', 1)
    w.db.rewards[1].status = 'processing'; w.db.rewards[1].claim_token = 'held-claim'
    local old = copy(w.db)
    local again = newWorld(copy(w.db), nil, { failCreate = true })
    eq(again.calls.ddl, 0); eq(#again.threads, 1)
    eq(again.db.state.round_id, old.state.round_id); eq(again.db.state.next_draw, old.state.next_draw)
    eq(again.db.state.jackpot, old.state.jackpot); eq(#again.db.tickets, #old.tickets)
    eq(again.db.tickets[1].status, old.tickets[1].status)
    eq(again.db.rewards[1].amount, old.rewards[1].amount); eq(again.db.rewards[1].claim_token, 'held-claim')
    again:fire('claim', 1); eq(again.calls.add, 0); eq(again.db.rewards[1].status, 'processing')
end)

test('partial schema creation fails closed and resumes only missing tables on restart', function()
    local w = newWorld(nil, nil, { failCreate = 'jrs_lottery_rewards' })
    eq(#w.threads, 0); eq(w.db.schema.jrs_lottery_state, true)
    eq(w.db.schema.jrs_lottery_tickets, true); eq(w.db.schema.jrs_lottery_draws, true)
    eq(w.db.schema.jrs_lottery_rewards, nil)
    w:fire('buy', 1); eq(w.calls.remove, 0)
    local diagnostic = false
    for _, message in ipairs(w.logs) do if message:find('Grant CREATE permission or import', 1, true) then diagnostic = true end end
    assert(diagnostic)
    local again = newWorld(copy(w.db)); eq(again.calls.ddl, 1); eq(#again.threads, 1)
    again:fire('buy', 1); eq(again.calls.remove, 1); eq(again.db.tickets[1].status, 'active')
end)

test('missing or empty schema file leaves the resource unavailable without payment', function()
    for _, value in ipairs({ false, '', '  \n\t' }) do
        local w = newWorld(nil, nil, { schema = value })
        eq(w.calls.ddl, 0); eq(#w.threads, 0); w:fire('buy', 1); eq(w.calls.remove, 0)
        eq(w.notices[#w.notices][2], w.env._UL('en', 'unavailable'))
    end
end)

test('incomplete schema is rejected before any table or payment changes', function()
    local firstTable = assert(schemaSQL:match('([^;]+);')) .. ';'
    local w = newWorld(nil, nil, { schema = firstTable })
    eq(w.calls.ddl, 0); eq(#w.threads, 0); w:fire('buy', 1); eq(w.calls.remove, 0)
end)
test('RedM zero server health without a health sync node permits living buyers and claims', function()
    local w = newWorld(); w.serverHealth = 0; w.serverMaxHealth = 0
    w:fire('buy', 1); eq(w.calls.remove, 1); w:forceDraw(); w:fire('claim', 1); eq(w.calls.add, 1)
end)
test('JRS dead and incapacitated states block payment without native health data', function()
    for _, flag in ipairs({ 'jrsIncapacitated', 'isDead', 'dead', 'downed' }) do
        for _, value in ipairs({ true, 1 }) do
            local w = newWorld(); w.serverHealth = 0; w.serverMaxHealth = 0; w.status = { [flag] = value }
            w:fire('buy', 1); eq(w.calls.remove, 0)
        end
    end
end)
test('available native health rejects dead buyers without framework death flags', function()
    local w = newWorld(); w.serverHealth = 0; w.serverMaxHealth = 100
    w:fire('buy', 1); eq(w.calls.remove, 0)
end)
print(('All %d server behavioral tests passed.'):format(passed))
