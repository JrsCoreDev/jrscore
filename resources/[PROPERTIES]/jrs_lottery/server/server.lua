local ready, locked = false, false
local limits = {}
local interval, price, seed, nextDeadline

local function finite(value)
    return type(value) == 'number' and value == value and value ~= math.huge and value ~= -math.huge
end
local function money(value) return math.floor((tonumber(value) or 0) * 100 + 0.5) / 100 end
local function log(message) print(('^3[jrs_lottery]^7 %s'):format(message)) end
local function notify(src, key, ...)
    JRSBridge.notify(src, _Up(src, key, ...))
end

-- One operation at a time across purchases, draws and claims. No random sleeps.
local function exclusive(src, fn)
    if not ready then if src then notify(src, 'unavailable') end return end
    if locked then if src then notify(src, 'busy') end return end
    locked = true
    local ok, err = xpcall(fn, debug.traceback)
    locked = false
    if not ok then
        log('Operation failed: ' .. tostring(err))
        if src and GetPlayerName(src) then notify(src, 'review') end
    end
end

local function allowed(src, action)
    if not src or src <= 0 or not GetPlayerName(src) then return false end
    limits[src] = limits[src] or {}
    local now, last = GetGameTimer(), limits[src][action]
    local delay = action == 'status' and Config.StatusCooldown or Config.ActionCooldown
    if last and now >= last and now - last < delay then return false end
    limits[src][action] = now
    return true
end

local function atStation(src, index)
    if type(index) ~= 'number' or index % 1 ~= 0 then return false end
    local station = Config.LotteryStations[index]
    if not station or GetPlayerRoutingBucket(src) ~= 0 then return false end
    local ped = GetPlayerPed(src)
    if not JRSBridge.isAlive(src) then return false end
    local coords, target = GetEntityCoords(ped), station.coords
    local dx, dy, dz = coords.x - target.x, coords.y - target.y, coords.z - target.z
    return dx * dx + dy * dy + dz * dz <= Config.ServerDistance * Config.ServerDistance
end

local function context(src, index)
    local character = JRSBridge.character(src)
    if not character then notify(src, 'not_ready') return nil end
    if not atStation(src, index) then notify(src, 'too_far') return nil end
    return character
end

local function currentState()
    local state = MySQL.single.await('SELECT * FROM jrs_lottery_state WHERE id = 1')
    assert(state, 'Missing lottery state. Import installation/jrs_lottery.sql.')
    state.round_id, state.next_draw, state.jackpot = tonumber(state.round_id), tonumber(state.next_draw), tonumber(state.jackpot)
    assert(finite(state.round_id) and state.round_id >= 1 and state.round_id % 1 == 0
        and finite(state.next_draw) and state.next_draw > 0 and state.next_draw % 1 == 0
        and finite(state.jackpot) and state.jackpot >= 0, 'Invalid saved lottery state; check the database.')
    state.jackpot = money(state.jackpot)
    nextDeadline = state.next_draw
    return state
end

local function webhook(message)
    local hook = ServerConfig.Webhook
    if not hook.enabled or hook.url == '' then return end
    if not hook.url:match('^https://discord%.com/api/webhooks/') and not hook.url:match('^https://discordapp%.com/api/webhooks/') then
        log('Webhook URL must be a Discord HTTPS webhook.') return
    end
    PerformHttpRequest(hook.url, function(code)
        if code ~= 200 and code ~= 204 then log('Webhook failed: HTTP ' .. tostring(code)) end
    end, 'POST', json.encode({ username = hook.username, allowed_mentions = { parse = {} },
        embeds = {{ title = 'JRS Lottery', description = message, color = hook.color }}
    }), { ['Content-Type'] = 'application/json' })
end

local function announce(key, ...)
    for _, player in ipairs(GetPlayers()) do
        local src = tonumber(player)
        if JRSBridge.character(src) then notify(src, key, ...) end
    end
end

-- Private function: never registered as a network event.
local function draw(force)
    local state = currentState()
    if not force and os.time() < state.next_draw then return end
    local tickets = MySQL.query.await('SELECT * FROM jrs_lottery_tickets WHERE round_id = ? AND status = ?', { state.round_id, 'active' })
    local winner = #tickets > 0 and tickets[math.random(1, #tickets)] or nil
    local name = winner and (winner.firstname .. ' ' .. winner.lastname) or nil
    local statements = {}
    if winner then
        assert(state.jackpot > 0, 'Active tickets have no jackpot; investigate before drawing.')
        statements[#statements + 1] = {
            query = 'INSERT INTO jrs_lottery_draws (round_id, ticket_id, winner_name, amount) VALUES (?, ?, ?, ?)',
            values = { state.round_id, winner.id, name, state.jackpot }
        }
        statements[#statements + 1] = {
            query = 'INSERT INTO jrs_lottery_rewards (round_id, identifier, char_id, amount) VALUES (?, ?, ?, ?)',
            values = { state.round_id, winner.identifier, winner.char_id, state.jackpot }
        }
    else
        statements[#statements + 1] = {
            query = 'INSERT INTO jrs_lottery_draws (round_id, amount) VALUES (?, 0)', values = { state.round_id }
        }
    end
    statements[#statements + 1] = {
        query = 'UPDATE jrs_lottery_state SET round_id = round_id + 1, next_draw = ?, jackpot = 0 WHERE id = 1',
        values = { os.time() + interval }
    }
    assert(MySQL.transaction.await(statements), 'Draw transaction failed; current round was retained.')
    nextDeadline = os.time() + interval
    local message
    if winner then
        message = _UL('en', 'winner', name, state.jackpot)
        if Config.AnnounceWinner then announce('winner', name, state.jackpot) else announce('completed') end
    else
        message = _UL('en', 'no_tickets')
        if Config.AnnounceIfNoWinner then announce('no_tickets') end
    end
    log(('Round %d: %s'):format(state.round_id, message))
    webhook(message)
end

local function sendStatus(src, index, character)
    if not JRSBridge.sameCharacter(src, character) or not atStation(src, index) then return end
    local state = currentState()
    local count = tonumber(MySQL.scalar.await(
        'SELECT COUNT(*) FROM jrs_lottery_tickets WHERE round_id = ? AND identifier = ? AND char_id = ? AND status = ?',
        { state.round_id, character.identifier, character.charId, 'active' })) or 0
    local reward = money(MySQL.scalar.await(
        'SELECT COALESCE(SUM(amount), 0) FROM jrs_lottery_rewards WHERE identifier = ? AND char_id = ? AND status = ?',
        { character.identifier, character.charId, 'pending' }))
    if not JRSBridge.sameCharacter(src, character) or not atStation(src, index) then return end
    TriggerClientEvent('jrs_lottery:client:status', src, {
        station = index, round = state.round_id, seconds = math.max(0, state.next_draw - os.time()),
        jackpot = state.jackpot, tickets = count, winnings = reward, price = price,
        maxTickets = Config.LimitTickets and Config.MaxTickets or false
    })
end

RegisterNetEvent('jrs_lottery:server:status', function(index)
    local src = source
    if not allowed(src, 'status') then return end
    exclusive(src, function()
        local character = context(src, index)
        if not character then return end
        draw(false)
        sendStatus(src, index, character)
    end)
end)

RegisterNetEvent('jrs_lottery:server:buy', function(index)
    local src = source
    if not allowed(src, 'payment') then return end
    exclusive(src, function()
        local character = context(src, index)
        if not character then return end
        draw(false)
        local state = currentState()
        local unresolved = tonumber(MySQL.scalar.await(
            "SELECT COUNT(*) FROM jrs_lottery_tickets WHERE identifier = ? AND char_id = ? AND status IN ('preparing', 'review')",
            { character.identifier, character.charId })) or 0
        if unresolved > 0 then notify(src, 'review') return end
        local count = tonumber(MySQL.scalar.await(
            'SELECT COUNT(*) FROM jrs_lottery_tickets WHERE round_id = ? AND identifier = ? AND char_id = ? AND status = ?',
            { state.round_id, character.identifier, character.charId, 'active' })) or 0
        if Config.LimitTickets and count >= Config.MaxTickets then notify(src, 'limit', Config.MaxTickets) return end
        -- Balance is authoritative on the server; the client never supplies it or the price.
        local fresh = JRSBridge.character(src)
        if not fresh or not JRSBridge.sameCharacter(src, character) then return end
        if fresh.money < price then notify(src, 'no_money') return end
        local ticketId = MySQL.insert.await(
            'INSERT INTO jrs_lottery_tickets (round_id, identifier, char_id, firstname, lastname, price) VALUES (?, ?, ?, ?, ?, ?)',
            { state.round_id, character.identifier, character.charId, character.firstname, character.lastname, price })
        assert(ticketId, 'Unable to reserve ticket; no cash was removed.')
        if not JRSBridge.sameCharacter(src, character) or not atStation(src, index) then
            MySQL.update.await('UPDATE jrs_lottery_tickets SET status = ? WHERE id = ?', { 'cancelled', ticketId }) return
        end
        local callOK, removed = pcall(JRSBridge.removeCash, src, price)
        if not callOK then
            log(('Ticket %s payment outcome is uncertain: %s'):format(ticketId, tostring(removed)))
            notify(src, 'review') return
        end
        if not removed then
            MySQL.update.await('UPDATE jrs_lottery_tickets SET status = ? WHERE id = ?', { 'cancelled', ticketId })
            notify(src, 'no_money') return
        end
        -- Marking the ticket active and incrementing the jackpot commit together.
        -- A failure leaves the reserved row for review, never a free/duplicate ticket.
        local added = price + (state.jackpot == 0 and seed or 0)
        local success = MySQL.transaction.await({
            { query = 'UPDATE jrs_lottery_tickets SET status = ? WHERE id = ?', values = { 'active', ticketId } },
            { query = 'UPDATE jrs_lottery_state SET jackpot = jackpot + ? WHERE id = 1', values = { added } }
        })
        if not success then
            log(('Ticket %s was debited but not committed; requires review.'):format(ticketId))
            notify(src, 'review') return
        end
        notify(src, 'bought', price)
        sendStatus(src, index, character)
    end)
end)

RegisterNetEvent('jrs_lottery:server:claim', function(index)
    local src = source
    if not allowed(src, 'payment') then return end
    exclusive(src, function()
        local character = context(src, index)
        if not character then return end
        local held = tonumber(MySQL.scalar.await(
            'SELECT COUNT(*) FROM jrs_lottery_rewards WHERE identifier = ? AND char_id = ? AND status = ?',
            { character.identifier, character.charId, 'processing' })) or 0
        if held > 0 then notify(src, 'review') return end
        local rewards = MySQL.query.await(
            'SELECT id, amount FROM jrs_lottery_rewards WHERE identifier = ? AND char_id = ? AND status = ?',
            { character.identifier, character.charId, 'pending' })
        if #rewards == 0 then notify(src, 'no_winnings') return end
        local amount = 0
        for _, reward in ipairs(rewards) do amount = amount + money(reward.amount) end
        amount = money(amount)
        assert(amount > 0, 'Invalid reward amount.')
        local token = ('%d:%s:%d'):format(os.time(), rewards[1].id, src)
        local reserved = MySQL.update.await(
            'UPDATE jrs_lottery_rewards SET status = ?, claim_token = ? WHERE identifier = ? AND char_id = ? AND status = ?',
            { 'processing', token, character.identifier, character.charId, 'pending' })
        assert(reserved == #rewards, 'Claim reservation mismatch. No cash was added.')
        if not JRSBridge.sameCharacter(src, character) or not atStation(src, index) then
            MySQL.update.await('UPDATE jrs_lottery_rewards SET status = ?, claim_token = NULL WHERE claim_token = ?', { 'pending', token }) return
        end
        local callOK, added = pcall(JRSBridge.addCash, src, amount)
        if not callOK then
            log(('Claim %s outcome is uncertain: %s'):format(token, tostring(added)))
            notify(src, 'review') return
        end
        if not added then
            MySQL.update.await('UPDATE jrs_lottery_rewards SET status = ?, claim_token = NULL WHERE claim_token = ?', { 'pending', token })
            notify(src, 'not_ready') return
        end
        local paid = MySQL.update.await('UPDATE jrs_lottery_rewards SET status = ?, paid_at = CURRENT_TIMESTAMP WHERE claim_token = ?', { 'paid', token })
        assert(paid == #rewards, 'Payment succeeded but final recording failed; held for review.')
        notify(src, 'claimed', amount)
        sendStatus(src, index, character)
    end)
end)

AddEventHandler('playerDropped', function() limits[source] = nil end)

RegisterCommand('jrs_lottery_draw', function(src)
    if not JRSBridge.isAdmin(src) then return end
    exclusive(src ~= 0 and src or nil, function() draw(true) end)
end, false)

RegisterCommand('jrs_lottery_review', function(src)
    if not JRSBridge.isAdmin(src) then return end
    exclusive(src ~= 0 and src or nil, function()
        local tickets = MySQL.query.await("SELECT id, round_id, char_id, price, status FROM jrs_lottery_tickets WHERE status IN ('preparing', 'review')")
        local rewards = MySQL.query.await("SELECT id, char_id, amount, claim_token FROM jrs_lottery_rewards WHERE status = 'processing'")
        log('Unresolved tickets: ' .. json.encode(tickets))
        log('Unresolved claims: ' .. json.encode(rewards))
        if src ~= 0 then notify(src, 'review_printed') end
    end)
end, false)

local function initializeSchema()
    local sql = LoadResourceFile(GetCurrentResourceName(), 'installation/jrs_lottery.sql')
    assert(type(sql) == 'string' and sql:find('%S'), 'Missing or empty installation/jrs_lottery.sql.')
    local expected = {
        jrs_lottery_state = true, jrs_lottery_tickets = true,
        jrs_lottery_draws = true, jrs_lottery_rewards = true
    }
    local statements = {}
    for query in (sql .. ';'):gmatch('([^;]+);') do
        if query:find('%S') then
            local name = query:match('^%s*CREATE TABLE IF NOT EXISTS%s+`(jrs_lottery_[%w_]+)`%s*%(')
            assert(name and expected[name], 'Unexpected table statement in installation/jrs_lottery.sql.')
            expected[name] = nil
            statements[#statements + 1] = { name = name, query = query }
        end
    end
    assert(next(expected) == nil, 'Incomplete installation/jrs_lottery.sql; all four lottery tables are required.')
    for _, statement in ipairs(statements) do
        local count = tonumber(MySQL.scalar.await(
            'SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?',
            { statement.name }))
        assert(count, 'Unable to check lottery table installation.')
        if count == 0 then
            local ok, err = pcall(MySQL.query.await, statement.query)
            assert(ok, ('Unable to create %s. Grant CREATE permission or import installation/jrs_lottery.sql. %s')
                :format(statement.name, tostring(err)))
        end
    end
end

MySQL.ready(function()
    local ok, err = xpcall(function()
        assert(finite(Config.WinnerPickTime) and Config.WinnerPickTime > 0 and finite(Config.WinnerPickTime * 60), 'WinnerPickTime must be finite and positive.')
        assert(type(Config.TicketPrice) == 'number' and Config.TicketPrice >= 0.01 and Config.TicketPrice <= 1000000, 'Invalid TicketPrice.')
        assert(type(Config.StartAmount) == 'number' and Config.StartAmount >= 0 and Config.StartAmount <= 1000000, 'Invalid StartAmount.')
        assert(finite(Config.MaxTickets) and Config.MaxTickets >= 1 and Config.MaxTickets % 1 == 0, 'Invalid MaxTickets.')
        assert(finite(Config.ServerDistance) and finite(Config.InteractionDistance)
            and Config.ServerDistance >= Config.InteractionDistance and Config.InteractionDistance > 0, 'Invalid station distances.')
        assert(finite(Config.ActionCooldown) and finite(Config.StatusCooldown) and finite(Config.StatusRefresh)
            and Config.ActionCooldown >= 500 and Config.StatusCooldown >= 500 and Config.StatusRefresh >= 2, 'Invalid request timing.')
        interval, price = math.max(1, math.floor(Config.WinnerPickTime * 60)), money(Config.TicketPrice)
        seed = Config.UseStartAmount and money(Config.StartAmount) or 0
        -- Create missing lottery tables before querying them; existing rows stay intact.
        initializeSchema()
        MySQL.scalar.await('SELECT COUNT(*) FROM jrs_lottery_tickets')
        MySQL.scalar.await('SELECT COUNT(*) FROM jrs_lottery_rewards')
        MySQL.scalar.await('SELECT COUNT(*) FROM jrs_lottery_draws')
        MySQL.insert.await('INSERT IGNORE INTO jrs_lottery_state (id, round_id, next_draw, jackpot) VALUES (1, 1, ?, 0)', { os.time() + interval })
        local held = tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM jrs_lottery_tickets WHERE status IN ('preparing', 'review')")) or 0
        local claims = tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM jrs_lottery_rewards WHERE status = 'processing'")) or 0
        if held > 0 or claims > 0 then log(('Review needed: %d tickets, %d claims. Use jrs_lottery_review.'):format(held, claims)) end
        currentState()
        ready = true
        log('Ready. JRS Core, persistent rounds and server-side payment checks enabled.')
    end, debug.traceback)
    if not ok then ready = false log('Startup failed: ' .. tostring(err)) return end
    CreateThread(function()
        while true do
            Wait(1000)
            if os.time() >= nextDeadline then exclusive(nil, function() draw(false) end) end
        end
    end)
end)
