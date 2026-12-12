-- JRS server runtime; sections execute in manifest order.

-- Source section: server/double_xp.lua
do
JRSDoubleXP = JRSDoubleXP or {}

local boostState = {
    active = false,
    multiplier = 1.0,
    startedAt = 0,
    endsAt = 0,
    startedBy = '',
}

local storageReady = false
local storageLoading = false
local pendingStorageCallbacks = {}

local function getConfig()
    return Config.DoubleXP or {}
end

local function getTableName()
    local tableName = tostring(getConfig().tableName or 'jrs_double_xp_state')
    if not tableName:match('^[%w_]+$') then
        error('[jrs_core] Config.DoubleXP.tableName contains invalid characters')
    end
    return tableName
end

local function now()
    return os.time()
end

local function normalizeMultiplier(value)
    local multiplier = tonumber(value) or 1.0
    if multiplier ~= multiplier then multiplier = 1.0 end -- NaN would slip past every comparison below
    local maximum = tonumber(getConfig().maxMultiplier) or 10.0
    if maximum < 1.0 then maximum = 10.0 end
    if multiplier < 1.0 then multiplier = 1.0 end
    if multiplier > maximum then multiplier = maximum end
    return math.floor((multiplier * 100.0) + 0.5) / 100.0
end

local function normalizeMinutes(value)
    local minutes = math.floor(tonumber(value) or 0)
    local maximum = math.floor(tonumber(getConfig().maxDurationMinutes) or 10080)
    if maximum < 1 then maximum = 10080 end
    if minutes < 0 then minutes = 0 end
    if minutes > maximum then minutes = maximum end
    return minutes
end

local function resetLocalState()
    boostState.active = false
    boostState.multiplier = 1.0
    boostState.startedAt = 0
    boostState.endsAt = 0
    boostState.startedBy = ''
end

local function remainingSeconds()
    if boostState.active ~= true then return 0 end
    return math.max(0, math.floor((tonumber(boostState.endsAt) or 0) - now()))
end

local function publicState()
    local remaining = remainingSeconds()
    if remaining <= 0 then
        return {
            active = false,
            multiplier = 1.0,
            startedAt = 0,
            endsAt = 0,
            remainingSeconds = 0,
            durationSeconds = 0,
        }
    end

    return {
        active = true,
        multiplier = normalizeMultiplier(boostState.multiplier),
        startedAt = tonumber(boostState.startedAt) or 0,
        endsAt = tonumber(boostState.endsAt) or 0,
        remainingSeconds = remaining,
        durationSeconds = math.max(0, math.floor((tonumber(boostState.endsAt) or 0) - (tonumber(boostState.startedAt) or 0))),
    }
end

local function runStorageCallbacks()
    local callbacks = pendingStorageCallbacks
    pendingStorageCallbacks = {}
    for _, callback in ipairs(callbacks) do
        local ok, err = pcall(callback, storageReady)
        if not ok then
            print(('^1[jrs_core][doublexp]^7 storage callback failed: %s'):format(tostring(err)))
        end
    end
end

local function ensureStorage(callback)
    if type(callback) == 'function' then
        pendingStorageCallbacks[#pendingStorageCallbacks + 1] = callback
    end

    if storageReady then
        runStorageCallbacks()
        return
    end
    if storageLoading then return end
    storageLoading = true

    local tableName = getTableName()
    local query = ([=[
        CREATE TABLE IF NOT EXISTS `%s` (
            `id` TINYINT UNSIGNED NOT NULL DEFAULT 1,
            `active` TINYINT(1) NOT NULL DEFAULT 0,
            `multiplier` DECIMAL(8,2) NOT NULL DEFAULT 1.00,
            `started_at` BIGINT NOT NULL DEFAULT 0,
            `ends_at` BIGINT NOT NULL DEFAULT 0,
            `started_by` VARCHAR(128) NOT NULL DEFAULT '',
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    ]=]):format(tableName)

    exports.oxmysql:execute(query, {}, function()
        storageLoading = false
        storageReady = true
        runStorageCallbacks()
    end)
end

local function persistState(callback)
    ensureStorage(function(ready)
        if not ready then
            if callback then callback(false) end
            return
        end

        local tableName = getTableName()
        exports.oxmysql:execute(([[
            INSERT INTO `%s` (`id`, `active`, `multiplier`, `started_at`, `ends_at`, `started_by`)
            VALUES (1, ?, ?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE
                `active` = VALUES(`active`),
                `multiplier` = VALUES(`multiplier`),
                `started_at` = VALUES(`started_at`),
                `ends_at` = VALUES(`ends_at`),
                `started_by` = VALUES(`started_by`)
        ]]):format(tableName), {
            boostState.active and 1 or 0,
            normalizeMultiplier(boostState.multiplier),
            tonumber(boostState.startedAt) or 0,
            tonumber(boostState.endsAt) or 0,
            tostring(boostState.startedBy or ''),
        }, function()
            if callback then callback(true) end
        end)
    end)
end

local function broadcastState(target)
    TriggerClientEvent('jrs_core:doubleXpState', tonumber(target) or -1, publicState())
end

local function notifyAll(title, message, duration)
    TriggerClientEvent(
        'jrsCore:notify',
        -1,
        tostring(title or 'XP EVENT'),
        tostring(message or ''),
        'placeholder',
        tonumber(duration) or 6000
    )
end

local function formatMultiplier(multiplier)
    multiplier = normalizeMultiplier(multiplier)
    if math.floor(multiplier) == multiplier then
        return tostring(math.floor(multiplier))
    end
    return string.format('%.2f', multiplier):gsub('0+$', ''):gsub('%.$', '')
end

local function stopInternal(reason, announce)
    local wasActive = boostState.active == true
    resetLocalState()
    persistState()
    broadcastState(-1)

    if wasActive and announce == true and getConfig().announceEnd ~= false then
        notifyAll('XP EVENT', _U('core_the_xp_boost_has_ended'), 6000)
    end

    if Config.Info_print and wasActive then
        jrsCore.Debug(('Double XP stopped. Reason: %s'):format(tostring(reason or 'unknown')))
    end

    return wasActive
end

local function ensureActiveState()
    if boostState.active == true and remainingSeconds() <= 0 then
        stopInternal('expired', true)
        return false
    end
    return boostState.active == true
end

function JRSDoubleXP.GetState()
    ensureActiveState()
    return publicState()
end

function JRSDoubleXP.GetMultiplier()
    if not ensureActiveState() then return 1.0 end
    return normalizeMultiplier(boostState.multiplier)
end

-- Admin grants, bot/gift bundles, origin bonuses and pass pushes are never boosted.
local function isExemptReason(reason)
    if reason == nil then return false end
    reason = tostring(reason):lower()
    for _, prefix in ipairs(getConfig().exemptReasonPrefixes or {}) do
        if reason:sub(1, #prefix) == tostring(prefix):lower() then return true end
    end
    return false
end

function JRSDoubleXP.Apply(amount, reason, playerSource)
    local baseAmount = math.floor(tonumber(amount) or 0)
    if baseAmount <= 0 then return baseAmount, 1.0 end
    if isExemptReason(reason) then return baseAmount, 1.0 end

    local multiplier = JRSDoubleXP.GetMultiplier()
    -- Optional per-character boost (store purchase): the higher of the two wins (never stacked).
    -- (never on refunds/tag bonuses, so a boost cannot inflate returned XP)
    local personalExempt = tostring(reason or ''):lower():match('^refund') or tostring(reason or ''):lower():match('^tag_')
    if playerSource and not personalExempt and JRSPersonalXP and JRSPersonalXP.GetMultiplier then
        local p = tonumber(JRSPersonalXP.GetMultiplier(playerSource)) or 1.0
        if p > 1.0 then multiplier = math.max(multiplier, p) end
    end
    if multiplier <= 1.0 then return baseAmount, 1.0 end

    local boosted = math.floor((baseAmount * multiplier) + 0.000001)
    if boosted < baseAmount then boosted = baseAmount end
    return boosted, multiplier
end

function JRSDoubleXP.Start(multiplier, minutes, startedBy, callback)
    if getConfig().enabled == false then
        if callback then callback(false, 'disabled') end
        return false, 'disabled'
    end

    multiplier = normalizeMultiplier(multiplier)
    minutes = normalizeMinutes(minutes)

    if multiplier <= 1.0 then
        if callback then callback(false, 'invalid_multiplier') end
        return false, 'invalid_multiplier'
    end
    if minutes <= 0 then
        if callback then callback(false, 'invalid_duration') end
        return false, 'invalid_duration'
    end

    -- Kept so a failed save puts back the boost that was running, not "no boost".
    local previous = {
        active = boostState.active, multiplier = boostState.multiplier, startedAt = boostState.startedAt,
        endsAt = boostState.endsAt, startedBy = boostState.startedBy,
    }

    boostState.active = true
    boostState.multiplier = multiplier
    boostState.startedAt = now()
    boostState.endsAt = boostState.startedAt + (minutes * 60)
    boostState.startedBy = tostring(startedBy or ''):sub(1, 128)

    persistState(function(success)
        if not success then
            boostState.active, boostState.multiplier, boostState.startedAt = previous.active, previous.multiplier, previous.startedAt
            boostState.endsAt, boostState.startedBy = previous.endsAt, previous.startedBy
            broadcastState(-1)
            if callback then callback(false, 'database_error') end
            return
        end

        broadcastState(-1)
        if getConfig().announceStart ~= false then
            notifyAll(
                'XP EVENT',
                (_U('core_x_xp_is_active_for_minute')):format(
                    formatMultiplier(multiplier),
                    minutes,
                    minutes == 1 and '' or 's'
                ),
                7000
            )
        end

        if Config.Info_print then
            jrsCore.Debug(('Double XP started: x%s for %s minutes by %s'):format(
                formatMultiplier(multiplier),
                minutes,
                boostState.startedBy ~= '' and boostState.startedBy or 'unknown'
            ))
        end

        if callback then callback(true, nil, JRSDoubleXP.GetState()) end
    end)

    return true
end

function JRSDoubleXP.Stop(reason)
    return stopInternal(reason or 'manual', true)
end

function JRSDoubleXP.SyncPlayer(playerSource)
    local src = tonumber(playerSource)
    if not src or src <= 0 then return false end
    ensureActiveState()
    broadcastState(src)
    return true
end

exports('GetDoubleXPState', function()
    return JRSDoubleXP.GetState()
end)

exports('GetXPMultiplier', function()
    return JRSDoubleXP.GetMultiplier()
end)

-- Single entry point for resources that keep their own XP counters: returns the
-- boosted amount (base amount while no boost is active).
exports('ApplyXPBoost', function(amount, reason, playerSource)
    return (JRSDoubleXP.Apply(amount, reason, playerSource))
end)

exports('StartDoubleXP', function(multiplier, minutes, startedBy)
    return JRSDoubleXP.Start(multiplier, minutes, startedBy)
end)

exports('StopDoubleXP', function(reason)
    return JRSDoubleXP.Stop(reason)
end)

-- Throttled: it is a client-callable event, so it must not be a spam vector.
local lastStateRequest = {}
RegisterNetEvent('jrs_core:requestDoubleXpState', function()
    local src = source
    local t = GetGameTimer()
    if lastStateRequest[src] and (t - lastStateRequest[src]) < 2000 then return end
    lastStateRequest[src] = t
    JRSDoubleXP.SyncPlayer(src)
end)
AddEventHandler('playerDropped', function() lastStateRequest[source] = nil end)

AddEventHandler('jrs_core:server:characterReady', function(playerSource)
    JRSDoubleXP.SyncPlayer(playerSource)
end)

AddEventHandler('jrs_core:server:characterUnloaded', function(playerSource)
    local src = tonumber(playerSource)
    if src and src > 0 then
        TriggerClientEvent('jrs_core:doubleXpState', src, {
            active = false,
            multiplier = 1.0,
            remainingSeconds = 0,
        })
    end
end)

local function loadPersistedState()
    ensureStorage(function(ready)
        if not ready then return end

        local tableName = getTableName()
        exports.oxmysql:fetch(("SELECT `active`, `multiplier`, `started_at`, `ends_at`, `started_by` FROM `%s` WHERE `id` = 1 LIMIT 1"):format(tableName), {}, function(rows)
            local row = rows and rows[1] or nil
            if not row then
                resetLocalState()
                persistState()
                broadcastState(-1)
                return
            end

            -- oxmysql can hand back a TINYINT(1) column as a real boolean or as 0/1
            -- depending on driver path; tonumber(true) is nil so a plain == 1 check
            -- silently drops a persisted active boost on load.
            boostState.active = row.active == true or tonumber(row.active) == 1
            boostState.multiplier = normalizeMultiplier(row.multiplier)
            boostState.startedAt = tonumber(row.started_at) or 0
            boostState.endsAt = tonumber(row.ends_at) or 0
            boostState.startedBy = tostring(row.started_by or '')

            if boostState.active and remainingSeconds() <= 0 then
                resetLocalState()
                persistState()
            end

            -- Re-sync connected players after a resource/server restart once the
            -- persisted event state has actually been loaded from the database.
            broadcastState(-1)
        end)
    end)
end

-- Weekly schedule: a fixed double-XP window on a few set days per week (see
-- Config.DoubleXP.autoEvent). Restart-safe: a day's window is never started twice,
-- and a restart inside the window resumes it for the time that is left.
CreateThread(function()
    local cfg = getConfig().autoEvent
    if type(cfg) ~= 'table' or cfg.enabled ~= true then return end

    local everyDays = math.min(3, math.max(1, math.floor(tonumber(cfg.everyDays) or 2)))
    local ay, am, ad = tostring(cfg.anchorDate or '2026-01-01'):match('^(%d+)-(%d+)-(%d+)$')
    local anchorDay = math.floor(os.time({ year = tonumber(ay) or 2026, month = tonumber(am) or 1, day = tonumber(ad) or 1, hour = 12 }) / 86400)
    local lastRunDate = nil
    local multiplier = tonumber(cfg.multiplier) or 2.0
    local startMin = (math.floor(tonumber(cfg.hour) or 20) * 60) + math.floor(tonumber(cfg.minute) or 0)
    local duration = math.max(1, math.floor(tonumber(cfg.durationMinutes) or 60))

    Wait(45 * 1000) -- let the persisted state load first

    while true do
        local t = os.date('*t')
        local dayIndex = math.floor(os.time({ year = t.year, month = t.month, day = t.day, hour = 12 }) / 86400)
        if (dayIndex - anchorDay) % everyDays == 0 and not ensureActiveState() then
            local nowMin = (t.hour * 60) + t.min
            local left = (startMin + duration) - nowMin
            if nowMin >= startMin and left > 0 then
                local today = os.date('%Y-%m-%d')
                local alreadyRan = lastRunDate == today
                    or (boostState.startedBy == 'auto_schedule'
                        and (tonumber(boostState.startedAt) or 0) > 0
                        and os.date('%Y-%m-%d', tonumber(boostState.startedAt)) == today)
                if not alreadyRan then
                    lastRunDate = today
                    print(('^3[jrs_core][doublexp]^7 scheduled event: x%s for %d min'):format(tostring(multiplier), left))
                    JRSDoubleXP.Start(multiplier, left, 'auto_schedule')
                end
            end
        end
        Wait(30 * 1000)
    end
end)

CreateThread(function()
    loadPersistedState()
    while true do
        Wait(1000)
        if boostState.active == true and remainingSeconds() <= 0 then
            stopInternal('expired', true)
        end
    end
end)
end

-- Source section: server/personal_xp.lua
do
JRSPersonalXP = JRSPersonalXP or {}

-- Per-character XP boost (x2 / x3 ...), bought from the store for ONE character.
-- It never touches the global event in double_xp.lua: JRSDoubleXP.Apply asks this
-- module for the player's own multiplier and uses whichever is higher (no
-- stacking). State lives in `Config.PersonalXP.tableName`, keyed by character.

local boosts = {} -- [charIdentifier] = { multiplier = n, endsAt = unix seconds }
local storageReady = false
local srcChar = {} -- [player source] = charIdentifier, so a dropped player's boost can be released

local function getConfig()
    return Config.PersonalXP or {}
end

local function getTableName()
    local tableName = tostring(getConfig().tableName or 'jrs_personal_xp')
    if not tableName:match('^[%w_]+$') then
        error('[jrs_core] Config.PersonalXP.tableName contains invalid characters')
    end
    return tableName
end

local function charIdOf(playerSource)
    playerSource = tonumber(playerSource)
    if not playerSource or playerSource <= 0 then return nil end
    local user = jrsCore.getUser and jrsCore.getUser(playerSource)
    local char = (jrsCore.GetCharacter and jrsCore.GetCharacter(playerSource)) or (user and user.getUsedCharacter)
    local id = char and (tonumber(char.charIdentifier) or tonumber(char.charid))
    if id then srcChar[playerSource] = id end
    return id
end

local function normalizeMultiplier(value)
    local maximum = tonumber(getConfig().maxMultiplier) or 50.0
    local multiplier = tonumber(value) or 1.0
    if multiplier ~= multiplier then multiplier = 1.0 end
    if multiplier < 1.0 then multiplier = 1.0 end
    if multiplier > maximum then multiplier = maximum end
    return math.floor((multiplier * 100.0) + 0.5) / 100.0
end

local function formatMultiplier(multiplier)
    if math.floor(multiplier) == multiplier then return tostring(math.floor(multiplier)) end
    return string.format('%.2f', multiplier):gsub('0+$', ''):gsub('%.$', '')
end

local function activeBoost(charId)
    local boost = charId and boosts[charId]
    if not boost then return nil end
    if (tonumber(boost.endsAt) or 0) <= os.time() then
        boosts[charId] = nil
        return nil
    end
    return boost
end

local function publicState(charId)
    local boost = activeBoost(charId)
    if not boost then
        return { active = false, multiplier = 1.0, remainingSeconds = 0 }
    end
    return {
        active = true,
        multiplier = boost.multiplier,
        endsAt = boost.endsAt,
        remainingSeconds = math.max(0, boost.endsAt - os.time()),
    }
end

local function ensureStorage(callback)
    if storageReady then return callback() end
    exports.oxmysql:execute(([=[
        CREATE TABLE IF NOT EXISTS `%s` (
            `charidentifier` INT NOT NULL,
            `multiplier` DECIMAL(8,2) NOT NULL DEFAULT 1.00,
            `ends_at` BIGINT NOT NULL DEFAULT 0,
            PRIMARY KEY (`charidentifier`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    ]=]):format(getTableName()), {}, function()
        storageReady = true
        callback()
    end)
end

local function sendState(playerSource, charId)
    TriggerClientEvent('jrs_core:personalXpState', playerSource, publicState(charId))
end

RegisterNetEvent('jrs_core:requestPersonalXpState', function()
    local src = source
    local charId = charIdOf(src)
    if charId then
        sendState(src, charId)
    end
end)

-- Multiplier this player gets from their own boost (1.0 when none).
function JRSPersonalXP.GetMultiplier(playerSource)
    if getConfig().enabled == false then return 1.0 end
    local boost = activeBoost(charIdOf(playerSource))
    return boost and boost.multiplier or 1.0
end

function JRSPersonalXP.GetState(playerSource)
    return publicState(charIdOf(playerSource))
end

-- Returns ok, message (message is shown to the buyer on failure, store refunds).
function JRSPersonalXP.Grant(playerSource, multiplier, minutes, callback)
    local function done(ok, message)
        if callback then callback(ok, message) end
        return ok, message
    end

    if getConfig().enabled == false then return done(false, (JRS_AR.text_44ab381c62446b69)) end

    -- Prevent activation while the server-wide Double XP boost is active.
    if JRSDoubleXP and JRSDoubleXP.GetState then
        local dState = JRSDoubleXP.GetState()
        if dState and dState.active and (tonumber(dState.remainingSeconds) or 0) > 0 then
            return done(false, (JRS_AR.text_c2889cb05db577ba))
        end
    end

    local charId = charIdOf(playerSource)
    if not charId then return done(false, (JRS_AR.text_9f49f40dcff518c4)) end

    multiplier = normalizeMultiplier(multiplier)
    minutes = math.floor(tonumber(minutes) or 0)
    local maxMinutes = math.floor(tonumber(getConfig().maxTotalMinutes) or 1440)
    if multiplier <= 1.0 or minutes <= 0 then return done(false, (JRS_AR.text_01658693c3925948)) end

    local current = activeBoost(charId)
    if current and current.multiplier > multiplier then
        return done(false, ((JRS_AR.text_96dad7b3c209497c)):format(formatMultiplier(current.multiplier)))
    end

    local base = current and current.endsAt or os.time()
    local endsAt = base + (minutes * 60)
    -- Refuse (and refund) rather than silently grant less time than was paid for.
    if endsAt > os.time() + (maxMinutes * 60) then
        local left = math.max(0, math.floor((os.time() + (maxMinutes * 60) - base) / 60))
        return done(false, ((JRS_AR.text_99308683f3e3f0f6)):format(left))
    end

    ensureStorage(function()
        exports.oxmysql:execute(([[
            INSERT INTO `%s` (`charidentifier`, `multiplier`, `ends_at`) VALUES (?, ?, ?)
            ON DUPLICATE KEY UPDATE `multiplier` = VALUES(`multiplier`), `ends_at` = VALUES(`ends_at`)
        ]]):format(getTableName()), { charId, multiplier, endsAt }, function()
            boosts[charId] = { multiplier = multiplier, endsAt = endsAt }
            sendState(playerSource, charId)
            TriggerClientEvent('jrsCore:notify', playerSource, 'XP BOOST',
                ((JRS_AR.text_82a9f45c0d8a3804)):format(formatMultiplier(multiplier), math.floor((endsAt - os.time()) / 60)),
                'placeholder', 7000)
            done(true)
        end)
    end)
    return true
end

local function loadForPlayer(playerSource)
    local charId = charIdOf(playerSource)
    if not charId then return end
    srcChar[tonumber(playerSource)] = charId
    ensureStorage(function()
        exports.oxmysql:fetch(('SELECT `multiplier`, `ends_at` FROM `%s` WHERE `charidentifier` = ? LIMIT 1'):format(getTableName()),
            { charId }, function(rows)
                local row = rows and rows[1]
                if row and (tonumber(row.ends_at) or 0) > os.time() then
                    boosts[charId] = { multiplier = normalizeMultiplier(row.multiplier), endsAt = tonumber(row.ends_at) }
                else
                    boosts[charId] = nil
                end
                sendState(playerSource, charId)
            end)
    end)
end

AddEventHandler('jrs_core:server:characterReady', loadForPlayer)

AddEventHandler('jrs_core:server:characterUnloaded', function(playerSource)
    local charId = charIdOf(playerSource)
    if charId then boosts[charId] = nil end
    TriggerClientEvent('jrs_core:personalXpState', tonumber(playerSource) or playerSource, { active = false, multiplier = 1.0, remainingSeconds = 0 })
end)

AddEventHandler('playerDropped', function()
    local src = tonumber(source)
    local charId = srcChar[src] or charIdOf(src)
    srcChar[src] = nil
    if charId then boosts[charId] = nil end
end)

-- Store delivery. Server-only AddEventHandler (never RegisterNetEvent), so a
-- client cannot trigger it. The pause menu waits for the answer and refunds on
-- failure. Args arrive as (src, multiplier, minutes, requestId).
AddEventHandler('jrs_pausemenu:grant:GivePersonalXP', function(src, multiplier, minutes, requestId)
    -- Grant always answers through the callback, success or failure.
    JRSPersonalXP.Grant(src, multiplier, minutes, function(success, msg)
        TriggerEvent('jrs_pausemenu:grant:result', src, success == true, msg, requestId)
    end)
end)

exports('GetPersonalXPMultiplier', function(playerSource)
    return JRSPersonalXP.GetMultiplier(playerSource)
end)
exports('GetPersonalXPState', function(playerSource)
    return JRSPersonalXP.GetState(playerSource)
end)
exports('GrantPersonalXP', function(playerSource, multiplier, minutes)
    return JRSPersonalXP.Grant(playerSource, multiplier, minutes)
end)

-- Warn the player when it runs out.
CreateThread(function()
    Wait(1000)
    for _, id in ipairs(GetPlayers()) do
        loadForPlayer(tonumber(id))
    end
    while true do
        Wait(5000)
        for charId, boost in pairs(boosts) do
            if boost.endsAt <= os.time() then
                boosts[charId] = nil
                for _, id in ipairs(GetPlayers()) do
                    if charIdOf(id) == charId then
                        sendState(tonumber(id), charId)
                        TriggerClientEvent('jrsCore:notify', tonumber(id), 'XP BOOST', (JRS_AR.text_d10fad54bc8e2097), 'placeholder', 6000)
                    end
                end
            end
        end
    end
end)
end

-- Source section: server/xp.lua
do
JRSXP = JRSXP or {}

local xpQueues = {}
local xpQueueBusy = {}

local function getXpTableName()
    local tableName = tostring(Config.XpTable or "jrs_characters_level")
    if not tableName:match("^[%w_]+$") then
        error("[jrs_core] Config.XpTable contains invalid characters")
    end
    return tableName
end

local function getCharacter(playerSource)
    playerSource = tonumber(playerSource)
    if not playerSource or playerSource <= 0 then
        return nil, "invalid_player"
    end

    local user = jrsCore.getUser(playerSource)
    if not user or not user.getUsedCharacter then
        return nil, "player_not_loaded"
    end

    return user.getUsedCharacter
end

local function updateCharacterCache(character, totalXp, levelData)
    if not character then return end
    character.xp = totalXp
    character.level = levelData.level
end

local function sendXpUpdate(playerSource, levelData, changedAmount, previousLevel, reason, baseAmount)
    TriggerClientEvent(
        'jrs_core:xpUpdated',
        playerSource,
        levelData,
        tonumber(changedAmount) or 0,
        tonumber(previousLevel) or levelData.level,
        tostring(reason or ""),
        tonumber(baseAmount) or 0
    )
end

local function finishQueueTask(charIdentifier)
    xpQueueBusy[charIdentifier] = nil

    local queue = xpQueues[charIdentifier]
    if queue and #queue > 0 then
        SetTimeout(0, function()
            JRSXP.ProcessQueue(charIdentifier)
        end)
    else
        xpQueues[charIdentifier] = nil
    end
end

local function persistXp(task, rowExists, newXp, callback)
    local tableName = getXpTableName()
    local query
    local params

    if rowExists then
        query = ("UPDATE `%s` SET XP = ? WHERE CharIdentifier = ?"):format(tableName)
        params = { newXp, task.charIdentifier }
    else
        query = ("INSERT INTO `%s` (CharIdentifier, XP) VALUES (?, ?)"):format(tableName)
        params = { task.charIdentifier, newXp }
    end

    exports.oxmysql:execute(query, params, function()
        callback(true)
    end)
end

function JRSXP.ProcessQueue(charIdentifier)
    charIdentifier = tonumber(charIdentifier)
    if not charIdentifier or xpQueueBusy[charIdentifier] then return end

    local queue = xpQueues[charIdentifier]
    if not queue or #queue == 0 then
        xpQueues[charIdentifier] = nil
        return
    end

    xpQueueBusy[charIdentifier] = true
    local task = table.remove(queue, 1)
    local tableName = getXpTableName()

    exports.oxmysql:fetch(
        ("SELECT XP FROM `%s` WHERE CharIdentifier = ? LIMIT 1"):format(tableName),
        { charIdentifier },
        function(result)
            local rowExists = result and result[1] ~= nil
            local oldXp = rowExists and math.max(0, math.floor(tonumber(result[1].XP) or 0)) or 0
            local oldData = Config.GetLevelData(oldXp)
            local maximumXp = Config.GetMaximumXp()
            local newXp

            if task.mode == "set" then
                newXp = math.floor(tonumber(task.amount) or 0)
            else
                newXp = oldXp + math.floor(tonumber(task.amount) or 0)
            end

            if newXp < 0 then newXp = 0 end
            if newXp > maximumXp then newXp = maximumXp end

            local newData = Config.GetLevelData(newXp)
            local changedAmount = newXp - oldXp

            persistXp(task, rowExists, newXp, function(success)
                if success then
                    updateCharacterCache(task.character, newXp, newData)
                    sendXpUpdate(task.playerSource, newData, changedAmount, oldData.level, task.reason, task.baseAmount)
                    if JRSPerks and JRSPerks.Refresh and task.playerSource then
                        JRSPerks.Refresh(task.playerSource, newData.level, oldData.level)
                    end
                end

                if task.callback then
                    task.callback(success, newData, oldData, changedAmount)
                end

                finishQueueTask(charIdentifier)
            end)
        end
    )
end

local function enqueueTask(playerSource, mode, amount, reason, callback, baseAmount)
    local character, errorCode = getCharacter(playerSource)
    if not character then
        if callback then callback(false, nil, nil, 0, errorCode) end
        return false
    end

    amount = math.floor(tonumber(amount) or 0)
    if mode == "add" and amount == 0 then
        if callback then callback(false, nil, nil, 0, "invalid_amount") end
        return false
    end

    local charIdentifier = tonumber(character.charIdentifier)
    if not charIdentifier then
        if callback then callback(false, nil, nil, 0, "invalid_character") end
        return false
    end

    xpQueues[charIdentifier] = xpQueues[charIdentifier] or {}
    table.insert(xpQueues[charIdentifier], {
        playerSource = tonumber(playerSource),
        charIdentifier = charIdentifier,
        character = character,
        mode = mode,
        amount = amount,
        baseAmount = baseAmount,
        reason = reason,
        callback = callback,
    })

    JRSXP.ProcessQueue(charIdentifier)
    return true
end

function JRSXP.Add(playerSource, amount, reason, callback)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then
        if callback then callback(false, nil, nil, 0, "invalid_amount") end
        return false
    end

    local baseAmount = amount
    local xpCfg = Config.DoubleXP or {}
    local reasonLower = tostring(reason or ""):lower()
    local isAdminGrant = reasonLower:sub(1, 5) == "admin" or reasonLower:sub(1, 6) == "refund"

    -- Runaway/duplicated-reward guard: one non-admin award can never exceed the cap.
    local maxSingle = math.floor(tonumber(xpCfg.maxSingleAward) or 0)
    if maxSingle > 0 and not isAdminGrant and amount > maxSingle then
        print(('^3[jrs_core:XP] clamped award %d -> %d (src=%s reason=%s)^7'):format(amount, maxSingle, tostring(playerSource), tostring(reason)))
        amount = maxSingle
        baseAmount = maxSingle
    end

    -- Apply the global timed XP multiplier at the exact moment XP is awarded.
    -- Only positive XP gains are boosted; RemoveXP/SetXP keep their original behavior.
    if JRSDoubleXP and type(JRSDoubleXP.Apply) == "function" then
        amount = select(1, JRSDoubleXP.Apply(amount, reason, playerSource))
    end

    -- jrs_servertag: Discord Server Tag XP bonus, skipped for admin/refund-style reasons.
    -- Security (2026-10-02): read from jrs_servertag on the server. The `jrsTag`
    -- state bag can be set by a cheater on himself (free XP multiplier).
    local okTag, tag = pcall(function()
        if GetResourceState('jrs_servertag') ~= 'started' then return nil end
        return exports.jrs_servertag:GetTagPerks(playerSource)
    end)
    if okTag and type(tag) == "table" and tag.active == true and (tonumber(tag.xp) or 0) > 0 then
        local skip = false
        local reasonText = tostring(reason or "")
        for _, prefix in ipairs({ "admin", "starter_origin", "refund", "tag_" }) do
            if reasonText:sub(1, #prefix) == prefix then skip = true break end
        end
        if not skip then
            amount = math.max(amount, math.floor(amount * (1 + tag.xp) + 0.5))
        end
    end

    -- Boost x server-tag bonus must never stack past the total ceiling.
    local maxTotal = tonumber(xpCfg.maxTotalMultiplier) or 0
    if maxTotal >= 1.0 and JRSPersonalXP and JRSPersonalXP.GetMultiplier then
        -- A bought personal boost raises the ceiling for that player only.
        maxTotal = math.max(maxTotal, JRSPersonalXP.GetMultiplier(playerSource))
    end
    if maxTotal >= 1.0 and not isAdminGrant then
        local ceiling = math.floor(baseAmount * maxTotal + 0.000001)
        if amount > ceiling then amount = math.max(baseAmount, ceiling) end
    end

    return enqueueTask(playerSource, "add", amount, reason, callback, baseAmount)
end

function JRSXP.Remove(playerSource, amount, reason, callback)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then
        if callback then callback(false, nil, nil, 0, "invalid_amount") end
        return false
    end
    return enqueueTask(playerSource, "add", -amount, reason, callback)
end

function JRSXP.Set(playerSource, amount, reason, callback)
    amount = math.floor(tonumber(amount) or 0)
    return enqueueTask(playerSource, "set", amount, reason, callback)
end

function JRSXP.SetLevel(playerSource, level, reason, callback)
    level = math.max(1, math.min(Config.MaxLevel, math.floor(tonumber(level) or 1)))
    local targetXp = Config.GetTotalXpForLevel(level)
    return enqueueTask(playerSource, "set", targetXp, reason or "admin_setlevel", callback)
end

function JRSXP.AddLevel(playerSource, levelDelta, reason, callback)
    levelDelta = math.floor(tonumber(levelDelta) or 0)
    if levelDelta == 0 then
        if callback then callback(false, nil, nil, 0, "invalid_amount") end
        return false
    end

    local curData, err = JRSXP.GetSync(playerSource)
    local curLevel = (curData and curData.level) or 1
    local newLevel = math.max(1, math.min(Config.MaxLevel, curLevel + levelDelta))
    local targetXp = Config.GetTotalXpForLevel(newLevel)
    return enqueueTask(playerSource, "set", targetXp, reason or "admin_addlevel", callback)
end

function JRSXP.RemoveLevel(playerSource, levelDelta, reason, callback)
    levelDelta = math.floor(tonumber(levelDelta) or 0)
    if levelDelta <= 0 then
        if callback then callback(false, nil, nil, 0, "invalid_amount") end
        return false
    end
    return JRSXP.AddLevel(playerSource, -levelDelta, reason or "admin_removelevel", callback)
end

function JRSXP.Get(playerSource, callback)
    local character, errorCode = getCharacter(playerSource)
    if not character then
        if callback then callback(nil, errorCode) end
        return false
    end

    local tableName = getXpTableName()
    exports.oxmysql:fetch(
        ("SELECT XP FROM `%s` WHERE CharIdentifier = ? LIMIT 1"):format(tableName),
        { character.charIdentifier },
        function(result)
            local rowExists = result and result[1] ~= nil
            local totalXp = rowExists and tonumber(result[1].XP) or 0
            local data = Config.GetLevelData(totalXp)

            local function finish()
                updateCharacterCache(character, data.totalXp, data)
                if JRSPerks and JRSPerks.Sync and playerSource then
                    JRSPerks.Sync(playerSource, data.level)
                end
                if callback then callback(data) end
            end

            if rowExists then
                finish()
                return
            end

            exports.oxmysql:execute(
                ("INSERT IGNORE INTO `%s` (CharIdentifier, XP) VALUES (?, 0)"):format(tableName),
                { character.charIdentifier },
                finish
            )
        end
    )
    return true
end

function JRSXP.GetSync(playerSource)
    local pending = promise.new()
    JRSXP.Get(playerSource, function(data, errorCode)
        pending:resolve({ data = data, error = errorCode })
    end)
    local result = Citizen.Await(pending)
    return result.data, result.error
end

-- The character object has no `xp`/`level` field of its own: `characters` has no
-- such column, so applyCharacterRow() cannot populate one and the fields only
-- ever exist because updateCharacterCache() writes them. Until now the ONLY
-- thing that ran on login was the HUD's `jrscore:getFrom` poll, and that loop is
-- gated on `Config.Hud.enabled and characterReady and not dead and not menuOpen`
-- - so a player who opened a menu first, died first, or plays with the HUD off
-- had `character.xp == nil`. Every reader that trusts the cache (the base menu's
-- LEVELS tab among them) then read 0 and reported level 1 no matter how much XP
-- the character actually had in `characters_level`.
--
-- Hydrating once at character-ready makes the cache authoritative from the
-- moment the character loads, and JRSXP.Get also inserts the missing row for a
-- brand new character.
AddEventHandler('jrs_core:server:characterReady', function(playerSource)
    local src = tonumber(playerSource)
    if not src or src <= 0 then return end
    JRSXP.Get(src, function(levelData)
        if not levelData then return end
        if Config.HudDebug then
            print(('^2[jrs_core:XP] hydrated cache for src=%s level=%s totalXP=%s^7')
                :format(src, levelData.level, levelData.totalXp))
        end
    end)
end)

-- Net event listeners for server-side cross-resource event triggers
AddEventHandler('jrs_core:setLevel', function(playerSource, level, reason, callback)
    JRSXP.SetLevel(playerSource, level, reason, callback)
end)
AddEventHandler('jrs_core:addLevel', function(playerSource, delta, reason, callback)
    JRSXP.AddLevel(playerSource, delta, reason, callback)
end)
AddEventHandler('jrs_core:removeLevel', function(playerSource, delta, reason, callback)
    JRSXP.RemoveLevel(playerSource, delta, reason, callback)
end)

exports('AddXP', function(playerSource, amount, reason, callback)
    return JRSXP.Add(playerSource, amount, reason, callback)
end)
exports('addXP', function(playerSource, amount, reason, callback)
    return JRSXP.Add(playerSource, amount, reason, callback)
end)
exports('addXp', function(playerSource, amount, reason, callback)
    return JRSXP.Add(playerSource, amount, reason, callback)
end)

exports('RemoveXP', function(playerSource, amount, reason, callback)
    return JRSXP.Remove(playerSource, amount, reason, callback)
end)
exports('removeXP', function(playerSource, amount, reason, callback)
    return JRSXP.Remove(playerSource, amount, reason, callback)
end)
exports('removeXp', function(playerSource, amount, reason, callback)
    return JRSXP.Remove(playerSource, amount, reason, callback)
end)

exports('SetXP', function(playerSource, amount, reason, callback)
    return JRSXP.Set(playerSource, amount, reason, callback)
end)
exports('setXP', function(playerSource, amount, reason, callback)
    return JRSXP.Set(playerSource, amount, reason, callback)
end)
exports('setXp', function(playerSource, amount, reason, callback)
    return JRSXP.Set(playerSource, amount, reason, callback)
end)

exports('GetXP', function(playerSource)
    return JRSXP.GetSync(playerSource)
end)
exports('getXP', function(playerSource)
    return JRSXP.GetSync(playerSource)
end)
exports('getXp', function(playerSource)
    return JRSXP.GetSync(playerSource)
end)

-- Stable direct level export for other server resources.
-- Prefer this over transporting a function reference inside getCoreApi().
exports('GetLevel', function(playerSource)
    local data, errorCode = JRSXP.GetSync(playerSource)
    if not data then
        return 1, nil, errorCode
    end

    return math.max(1, math.floor(tonumber(data.level) or 1)), data, nil
end)
exports('getLevel', function(playerSource)
    local data, errorCode = JRSXP.GetSync(playerSource)
    if not data then
        return 1, nil, errorCode
    end

    return math.max(1, math.floor(tonumber(data.level) or 1)), data, nil
end)

exports('SetLevel', function(playerSource, level, reason, callback)
    return JRSXP.SetLevel(playerSource, level, reason, callback)
end)
exports('setLevel', function(playerSource, level, reason, callback)
    return JRSXP.SetLevel(playerSource, level, reason, callback)
end)

exports('AddLevel', function(playerSource, levelDelta, reason, callback)
    return JRSXP.AddLevel(playerSource, levelDelta, reason, callback)
end)
exports('addLevel', function(playerSource, levelDelta, reason, callback)
    return JRSXP.AddLevel(playerSource, levelDelta, reason, callback)
end)

exports('RemoveLevel', function(playerSource, levelDelta, reason, callback)
    return JRSXP.RemoveLevel(playerSource, levelDelta, reason, callback)
end)
exports('removeLevel', function(playerSource, levelDelta, reason, callback)
    return JRSXP.RemoveLevel(playerSource, levelDelta, reason, callback)
end)

exports('GetLevelData', function(totalXp)
    return Config.GetLevelData(totalXp)
end)
exports('getLevelData', function(totalXp)
    return Config.GetLevelData(totalXp)
end)

exports('GetTotalXpForLevel', function(level)
    return Config.GetTotalXpForLevel(level)
end)
exports('getTotalXpForLevel', function(level)
    return Config.GetTotalXpForLevel(level)
end)
end

-- Source section: server/level_perks.lua
do
-- jrs_core level perks - server authority.
-- ---------------------------------------------------------------------------
-- Numbers live in config/level_perks.lua. This file:
--   * keeps one perks table per player, computed from the cached core level
--   * publishes it on the replicated player state bag `jrsPerks` so other
--     resources (and their clients) read it without an export round-trip
--   * exposes Apply* helpers so every consumer rounds and clamps the same way
--   * tells the player which perks improved on level up, and /perks lists them
--
-- Refresh points (see server/xp.lua):
--   JRSXP.Get finish       -> JRSPerks.Sync   (login hydration, HUD polls)
--   JRSXP.ProcessQueue ok  -> JRSPerks.Refresh (any XP/level change, admin too)
-- ---------------------------------------------------------------------------

JRSPerks = JRSPerks or {}

local STATE_KEY = 'jrsPerks'
local perksBySrc = {}

local function perksEnabled()
    return type(Config.LevelPerks) == 'table'
        and Config.LevelPerks.Enabled ~= false
        and type(Config.ComputeLevelPerks) == 'function'
end

local function round2(n)
    return math.floor((tonumber(n) or 0) * 100 + 0.5) / 100
end

local function percentText(value)
    return ('%d%%'):format(math.floor((tonumber(value) or 0) * 100 + 0.5))
end

local function usedCharacter(src)
    if not jrsCore or type(jrsCore.getUser) ~= 'function' then return nil end
    local ok, user = pcall(jrsCore.getUser, src)
    if not ok or not user then return nil end
    return user.getUsedCharacter
end

local function setStateBag(src, perks)
    pcall(function()
        Player(src).state:set(STATE_KEY, perks, true)
    end)
end

local function improvedLines(src, old, new)
    local lines = {}
    local function add(key, ...) lines[#lines + 1] = _Up(src, key, ...) end
    if new.carryKg > old.carryKg then add('perks_line_carry', new.carryKg) end
    if new.weaponSlots > old.weaponSlots then add('perks_line_weapons', new.weaponSlots) end
    if new.freeRun and not old.freeRun then add('perks_line_freerun') end
    if new.shopDiscount > old.shopDiscount then add('perks_line_shop', percentText(new.shopDiscount)) end
    if new.sellBonus > old.sellBonus then add('perks_line_sell', percentText(new.sellBonus)) end
    if new.taxReduction > old.taxReduction then add('perks_line_tax', percentText(new.taxReduction)) end
    if new.bankFeeReduction > old.bankFeeReduction then add('perks_line_bank', percentText(new.bankFeeReduction)) end
    if new.rewardBonus > old.rewardBonus then add('perks_line_reward', percentText(new.rewardBonus)) end
    if (new.doctorFeeReduction or 0) > (old.doctorFeeReduction or 0) then add('perks_line_doctor', percentText(new.doctorFeeReduction)) end
    if (new.stableFeeReduction or 0) > (old.stableFeeReduction or 0) then add('perks_line_stable', percentText(new.stableFeeReduction)) end
    if (new.travelDiscount or 0) > (old.travelDiscount or 0) then add('perks_line_travel', percentText(new.travelDiscount)) end
    if (new.staminaDrainReduction or 0) > (old.staminaDrainReduction or 0) then add('perks_line_stamina', percentText(new.staminaDrainReduction)) end
    return lines
end

--- jrs_servertag: add the Discord Server Tag perks (state bag `jrsTag`) on top of the
--- level perks, so every Apply* helper and the replicated `jrsPerks` bag include them.
local TAG_FIELDS = {
    { 'shopDiscount', 'shop' }, { 'sellBonus', 'sell' }, { 'taxReduction', 'tax' }, { 'rewardBonus', 'reward' },
    { 'doctorFeeReduction', 'doctor' }, { 'stableFeeReduction', 'stable' }, { 'travelDiscount', 'travel' },
}
local function mergeTagPerks(src, perks)
    -- Security (2026-10-02): server-side perks from jrs_servertag. The `jrsTag`
    -- state bag is client-writable (fake shop discount / sell bonus / carry kg).
    local okState, tag = pcall(function()
        if GetResourceState('jrs_servertag') ~= 'started' then return nil end
        return exports.jrs_servertag:GetTagPerks(src)
    end)
    if not okState or type(tag) ~= 'table' or tag.active ~= true then return perks end
    for _, pair in ipairs(TAG_FIELDS) do
        perks[pair[1]] = (tonumber(perks[pair[1]]) or 0) + (tonumber(tag[pair[2]]) or 0)
    end
    perks.carryKg = (tonumber(perks.carryKg) or 0) + (tonumber(tag.carryKg) or 0)
    perks.tagTier = tag.tier
    return perks
end

--- Recompute and publish. previousLevel (optional) enables the level-up notice.
function JRSPerks.Refresh(src, level, previousLevel)
    src = tonumber(src)
    if not src or src <= 0 then return nil end
    if not perksEnabled() then
        if perksBySrc[src] then
            perksBySrc[src] = nil
            setStateBag(src, nil)
        end
        return nil
    end

    local perks = mergeTagPerks(src, Config.ComputeLevelPerks(level))
    perksBySrc[src] = perks
    setStateBag(src, perks)
    TriggerEvent('jrs_core:server:levelPerksUpdated', src, perks)

    previousLevel = tonumber(previousLevel)
    if Config.LevelPerks.NotifyOnLevelUp ~= false and previousLevel and perks.level > previousLevel then
        local lines = improvedLines(src, Config.ComputeLevelPerks(previousLevel), Config.ComputeLevelPerks(perks.level))
        if #lines > 0 then
            TriggerClientEvent('jrs_core:sendRightTipNotification', src,
                _Up(src, 'perks_levelup_title', perks.level) .. ' ' .. table.concat(lines, ' - '), 9000)
        end

        if perks.level >= 10 and (perks.level % 5 == 0) then
            TriggerEvent('jrs_core:server:treasureMilestoneAwarded', src, perks.level)
            TriggerClientEvent('jrs_core:sendRightTipNotification', src,
                string.format("🗺️ Treasure Map Awarded (Rank %d Milestone)!", perks.level), 9000)
        end
    end
    return perks
end

--- Refresh only when the level actually differs from what is published.
function JRSPerks.Sync(src, level)
    src = tonumber(src)
    if not src then return nil end
    local current = perksBySrc[src]
    local lvl = math.max(1, math.floor(tonumber(level) or 1))
    if current and current.level == lvl then return current end
    return JRSPerks.Refresh(src, lvl, nil)
end

function JRSPerks.Get(src)
    src = tonumber(src)
    if not src or not perksEnabled() then return nil end
    local perks = perksBySrc[src]
    if perks then return perks end
    local character = usedCharacter(src)
    local level = character and tonumber(character.level)
    if not level then return nil end
    return JRSPerks.Refresh(src, level, nil)
end

local function perkValue(src, field)
    local perks = JRSPerks.Get(src)
    return math.max(0, math.min(0.95, tonumber(perks and perks[field]) or 0))
end

function JRSPerks.GetTaxReduction(src) return perkValue(src, 'taxReduction') end

--- Buy price after the store discount: finalAmount, savedAmount, rate
function JRSPerks.ApplyShopDiscount(src, amount)
    amount = tonumber(amount) or 0
    local rate = perkValue(src, 'shopDiscount')
    if amount <= 0 or rate <= 0 then return amount, 0, 0 end
    local final = math.max(0.01, math.min(amount, round2(amount * (1 - rate))))
    return final, round2(amount - final), rate
end

--- Sell payout after the sell bonus: finalAmount, bonusAmount, rate
function JRSPerks.ApplySellBonus(src, amount)
    amount = tonumber(amount) or 0
    local rate = perkValue(src, 'sellBonus')
    if amount <= 0 or rate <= 0 then return amount, 0, 0 end
    local final = math.max(amount, round2(amount * (1 + rate)))
    return final, round2(final - amount), rate
end

--- Tax after the reduction: taxAmount, removedAmount, rate
function JRSPerks.ApplyTaxReduction(src, tax)
    tax = tonumber(tax) or 0
    local rate = perkValue(src, 'taxReduction')
    if tax <= 0 or rate <= 0 then return tax, 0, 0 end
    local final = math.max(0, round2(tax * (1 - rate)))
    return final, round2(tax - final), rate
end

--- A bank fee rate after the player's reduction.
function JRSPerks.ApplyBankFeeRate(src, feeRate)
    feeRate = tonumber(feeRate) or 0
    local rate = perkValue(src, 'bankFeeReduction')
    if feeRate <= 0 or rate <= 0 then return feeRate end
    return math.max(0, feeRate * (1 - rate))
end

--- Whole-number reward after the job pay bonus.
function JRSPerks.ApplyRewardBonus(src, amount)
    amount = tonumber(amount) or 0
    local rate = perkValue(src, 'rewardBonus')
    if amount <= 0 or rate <= 0 then return amount end
    return math.max(amount, math.floor(amount * (1 + rate)))
end

--- Doctor fee after the player's reduction.
function JRSPerks.ApplyDoctorFeeRate(src, feeRate)
    feeRate = tonumber(feeRate) or 0
    local rate = perkValue(src, 'doctorFeeReduction')
    if feeRate <= 0 or rate <= 0 then return feeRate end
    local final = math.max(0, round2(feeRate * (1 - rate)))
    return final, round2(feeRate - final), rate
end

--- Stable care and stall fee after the player's reduction.
function JRSPerks.ApplyStableFeeRate(src, feeRate)
    feeRate = tonumber(feeRate) or 0
    local rate = perkValue(src, 'stableFeeReduction')
    if feeRate <= 0 or rate <= 0 then return feeRate end
    local final = math.max(0, round2(feeRate * (1 - rate)))
    return final, round2(feeRate - final), rate
end

--- Train ticket and fast travel fare after discount.
function JRSPerks.ApplyTravelDiscount(src, amount)
    amount = tonumber(amount) or 0
    local rate = perkValue(src, 'travelDiscount')
    if amount <= 0 or rate <= 0 then return amount, 0, 0 end
    local final = math.max(0.01, math.min(amount, round2(amount * (1 - rate))))
    return final, round2(amount - final), rate
end

--- Returns the stamina depletion reduction fraction (0.0 to 0.50).
function JRSPerks.GetStaminaDrainReduction(src)
    return perkValue(src, 'staminaDrainReduction')
end

function JRSPerks.NotifySaving(src, kind, amount, currency)
    src = tonumber(src)
    amount = round2(amount)
    if not src or amount <= 0 or not perksEnabled() or Config.LevelPerks.NotifySavings == false then return end
    local formatted = ('%.2f'):format(amount)
    local isGold = tostring(currency) == 'gold' or tonumber(currency) == 1
    local money = isGold and _Up(src, 'perks_amount_gold', formatted) or _Up(src, 'perks_amount_money', formatted)
    local key = kind == 'sell' and 'perks_saved_sell' or 'perks_saved_shop'
    TriggerClientEvent('jrs_core:sendRightTipNotification', src, _Up(src, key, money), 4000)
end

-- ---------------------------------------------------------------------------
-- /perks
-- ---------------------------------------------------------------------------
local function nextText(src, tbl, level, formatter)
    local nextLevel, nextValue = Config.LevelPerksNextMilestone(tbl, level)
    if not nextLevel then return '' end
    return ' ' .. _Up(src, 'perks_next', nextLevel, formatter(nextValue))
end

RegisterCommand(tostring((Config.LevelPerks and Config.LevelPerks.Command) or 'perks'), function(source)
    local src = tonumber(source)
    if not src or src <= 0 then return end
    local perks = JRSPerks.Get(src)
    if not perks then
        TriggerClientEvent('jrs_core:sendRightTipNotification', src, _Up(src, 'perks_unavailable'), 4000)
        return
    end

    local cfg = Config.LevelPerks
    local lvl = perks.level
    local carry = cfg.Carry or {}
    local freeAt = tonumber((cfg.Movement or {}).FreeRunLevel) or 40

    local carryLine = _Up(src, 'perks_line_carry', perks.carryKg)
    if perks.carryKg < (tonumber(carry.MaxKg) or perks.carryKg) then
        carryLine = carryLine .. ' ' .. _Up(src, 'perks_max_at', carry.MaxKg, carry.MaxAtLevel or 100)
    end

    local lines = {
        carryLine,
        _Up(src, 'perks_line_weapons', perks.weaponSlots) .. nextText(src, cfg.WeaponSlots, lvl, tostring),
        perks.freeRun and _Up(src, 'perks_line_freerun') or _Up(src, 'perks_line_run_heavy', freeAt),
        _Up(src, 'perks_line_shop', percentText(perks.shopDiscount)) .. nextText(src, cfg.ShopDiscount, lvl, percentText),
        _Up(src, 'perks_line_sell', percentText(perks.sellBonus)) .. nextText(src, cfg.SellBonus, lvl, percentText),
        _Up(src, 'perks_line_tax', percentText(perks.taxReduction)) .. nextText(src, cfg.TaxReduction, lvl, percentText),
        _Up(src, 'perks_line_bank', percentText(perks.bankFeeReduction)) .. nextText(src, cfg.BankFeeReduction, lvl, percentText),
        _Up(src, 'perks_line_reward', percentText(perks.rewardBonus)) .. nextText(src, cfg.RewardBonus, lvl, percentText),
    }

    local title = _Up(src, 'perks_cmd_title', lvl)
    for _, line in ipairs(lines) do
        TriggerClientEvent('chat:addMessage', src, { args = { title, line } })
    end
end, false)

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------
AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    SetTimeout(3000, function()
        for _, id in ipairs(GetPlayers()) do
            local src = tonumber(id)
            local character = src and usedCharacter(src)
            if character then
                if tonumber(character.level) then
                    JRSPerks.Refresh(src, character.level, nil)
                elseif JRSXP and JRSXP.Get then
                    JRSXP.Get(src)
                end
            end
        end
    end)
end)

AddEventHandler('playerDropped', function()
    perksBySrc[tonumber(source)] = nil
end)

--- Everything the base menu's LEVELS tree needs to draw the perks card
--- (jrs_pausemenu server/basemenu.lua levelsSection). Pure table, no yield.
--- Row: key, kind ('kg'|'count'|'percent'|'flag'), value, fromLevel,
---      nextLevel/nextValue (nil when maxed), barTo (optional bar target level).
function JRSPerks.Overview(src)
    local perks = JRSPerks.Get(src)
    if not perks then return nil end
    local cfg = Config.LevelPerks or {}
    local lvl = perks.level
    local rows = {}

    local function milestoneRow(key, kind, tbl, value)
        local fromLevel = 1
        for l in pairs(tbl or {}) do
            local lNum = tonumber(l)
            if lNum and lNum <= lvl and lNum > fromLevel then fromLevel = lNum end
        end
        local nextLevel, nextValue = Config.LevelPerksNextMilestone(tbl, lvl)
        rows[#rows + 1] = { key = key, kind = kind, value = value, fromLevel = fromLevel, nextLevel = nextLevel, nextValue = nextValue }
    end

    -- Carry grows every couple of levels: "next" is the next level where the kg
    -- actually changes, while the bar tracks the whole climb to MaxAtLevel.
    local carry = cfg.Carry or {}
    local maxAt = math.floor(tonumber(carry.MaxAtLevel) or 100)
    local carryNextLevel, carryNextValue
    for l = lvl + 1, maxAt do
        local kg = Config.LevelPerksCarryKg(l)
        if kg > perks.carryKg then
            carryNextLevel, carryNextValue = l, kg
            break
        end
    end
    rows[#rows + 1] = { key = 'carry', kind = 'kg', value = perks.carryKg, fromLevel = 1, nextLevel = carryNextLevel, nextValue = carryNextValue, barTo = maxAt }

    milestoneRow('weapons', 'count', cfg.WeaponSlots, perks.weaponSlots)

    local freeAt = math.floor(tonumber((cfg.Movement or {}).FreeRunLevel) or 40)
    rows[#rows + 1] = { key = 'run', kind = 'flag', value = perks.freeRun == true, fromLevel = 1, nextLevel = (not perks.freeRun) and freeAt or nil }

    milestoneRow('shop', 'percent', cfg.ShopDiscount, perks.shopDiscount)
    milestoneRow('sell', 'percent', cfg.SellBonus, perks.sellBonus)
    milestoneRow('tax', 'percent', cfg.TaxReduction, perks.taxReduction)
    milestoneRow('bank', 'percent', cfg.BankFeeReduction, perks.bankFeeReduction)
    milestoneRow('reward', 'percent', cfg.RewardBonus, perks.rewardBonus)
    milestoneRow('doctor', 'percent', cfg.DoctorFeeReduction, perks.doctorFeeReduction)
    milestoneRow('stable', 'percent', cfg.StableFeeReduction, perks.stableFeeReduction)
    milestoneRow('travel', 'percent', cfg.TravelDiscount, perks.travelDiscount)
    milestoneRow('stamina', 'percent', cfg.StaminaDrainReduction, perks.staminaDrainReduction)

    return { level = lvl, rows = rows }
end

exports('GetLevelPerks', function(src) return JRSPerks.Get(src) end)
exports('GetLevelPerksOverview', function(src) return JRSPerks.Overview(src) end)
exports('RefreshLevelPerks', function(src)
    local character = usedCharacter(tonumber(src))
    return character and JRSPerks.Refresh(src, character.level, nil) or nil
end)
exports('GetCarryCapacity', function(src)
    local perks = JRSPerks.Get(src)
    return perks and perks.carryKg or nil
end)
exports('GetWeaponSlots', function(src)
    local perks = JRSPerks.Get(src)
    return perks and perks.weaponSlots or nil
end)
exports('ApplyShopDiscount', function(src, amount) return JRSPerks.ApplyShopDiscount(src, amount) end)
exports('ApplySellBonus', function(src, amount) return JRSPerks.ApplySellBonus(src, amount) end)
exports('ApplyTaxReduction', function(src, tax) return JRSPerks.ApplyTaxReduction(src, tax) end)
exports('ApplyBankFeeRate', function(src, rate) return JRSPerks.ApplyBankFeeRate(src, rate) end)
exports('ApplyRewardBonus', function(src, amount) return JRSPerks.ApplyRewardBonus(src, amount) end)
exports('ApplyDoctorFeeRate', function(src, rate) return JRSPerks.ApplyDoctorFeeRate(src, rate) end)
exports('ApplyStableFeeRate', function(src, rate) return JRSPerks.ApplyStableFeeRate(src, rate) end)
exports('ApplyTravelDiscount', function(src, amount) return JRSPerks.ApplyTravelDiscount(src, amount) end)
exports('GetStaminaDrainReduction', function(src) return JRSPerks.GetStaminaDrainReduction(src) end)
exports('NotifyPerkSaving', function(src, kind, amount, currency) return JRSPerks.NotifySaving(src, kind, amount, currency) end)

-- jrs_servertag changed the player's tag perks: rebuild the published perks now.
AddEventHandler('jrs_servertag:changed', function(src)
    src = tonumber(src)
    if not src then return end
    local current = perksBySrc[src]
    local character = usedCharacter(src)
    local level = (current and current.level) or (character and tonumber(character.level))
    if level then JRSPerks.Refresh(src, level, nil) end
end)
end

-- Source section: server/job_perks.lua
do
-- jrs_core Job Perks - Server Authority
-- ---------------------------------------------------------------------------
-- Computes and serves perks for each job based on its 1..100 level.
-- ---------------------------------------------------------------------------

JRSJobPerks = JRSJobPerks or {}

local function clampLevel(level)
    local maxLevel = tonumber(Config.MaxLevel) or 100
    return math.max(1, math.min(maxLevel, math.floor(tonumber(level) or 1)))
end

local function normalizeJob(job)
    job = tostring(job or ''):lower():gsub('[^%w_]', '')
    if job == '' then return nil end
    return job:sub(1, 40)
end

local function milestoneValue(tbl, level, default)
    local bestLevel, bestValue = -1, default
    for lvl, value in pairs(tbl or {}) do
        local levelNum = tonumber(lvl)
        if levelNum and levelNum <= level and levelNum > bestLevel then
            bestLevel, bestValue = levelNum, value
        end
    end
    return bestValue
end

local function nextMilestone(tbl, level)
    level = clampLevel(level)
    local nextLevel, nextValue
    for lvl, value in pairs(tbl or {}) do
        local levelNum = tonumber(lvl)
        if levelNum and levelNum > level and (not nextLevel or levelNum < nextLevel) then
            nextLevel, nextValue = levelNum, value
        end
    end
    return nextLevel, nextValue
end

-- Key for the payout perk of each job
local PAY_PERK_KEYS = {
    beekeeping = 'royal_jelly_payout',
    boats = 'voyage_pay',
    bounty = 'bounty_pay',
    business = 'order_revenue',
    chimneysweep = 'sweep_pay',
    surfacecleaner = 'sweep_pay',
    delivery = 'tip_bonus',
    doctor = 'healing_pay',
    farming = 'market_produce',
    fight = 'purse_bonus',
    fishing = 'fish_sell',
    herbs = 'apothecary_bonus',
    hunting = 'butcher_bonus',
    lumberjack = 'sawmill_bonus',
    metal_detector = 'artifact_value',
    mining = 'gold_nugget_payout',
    moonshiner = 'batch_payout',
    organizations = 'turf_income',
    police = 'patrol_salary',
    randomquests = 'quest_payout',
    stable = 'horse_sale',
    train = 'rail_pay',
    trash = 'trash_pay',
}

--- Smooth pay bonus fraction for a job level (Config.JobPerks.GradualPay).
function JRSJobPerks.GradualPayRate(level)
    local gradual = Config.JobPerks and Config.JobPerks.GradualPay
    if type(gradual) ~= 'table' or gradual.Enabled == false then return 0 end
    return math.min(tonumber(gradual.Max) or 0,
        math.max(0, clampLevel(level) - 1) * (tonumber(gradual.PerLevel) or 0))
end
exports('GetGradualPayRate', function(level) return JRSJobPerks.GradualPayRate(level) end)

--- Returns a table with active calculated perk values for (jobKey, level).
function JRSJobPerks.Get(jobKey, level)
    jobKey = normalizeJob(jobKey)
    if not jobKey then return {} end
    level = clampLevel(level)

    local cfg = (Config.JobPerks and Config.JobPerks.Jobs and Config.JobPerks.Jobs[jobKey]) or nil
    if not cfg or type(cfg.perks) ~= 'table' then return {} end

    local out = { job = jobKey, level = level }
    for _, perk in ipairs(cfg.perks) do
        local value = milestoneValue(perk.milestones, level, 0)
        -- The job's payout perk rises smoothly with level instead of in 4 steps.
        if PAY_PERK_KEYS[jobKey] == perk.key then value = math.max(tonumber(value) or 0, JRSJobPerks.GradualPayRate(level)) end
        out[perk.key] = value
    end
    return out
end

--- Builds structured rows for NUI (pause menu LEVELS tab).
--- Row: key, name, name_ar, kind, value, fromLevel, nextLevel, nextValue
function JRSJobPerks.Overview(jobKey, level)
    jobKey = normalizeJob(jobKey)
    if not jobKey then return nil end
    level = clampLevel(level)

    local cfg = (Config.JobPerks and Config.JobPerks.Jobs and Config.JobPerks.Jobs[jobKey]) or nil
    if not cfg or type(cfg.perks) ~= 'table' then return nil end

    local rows = {}
    for _, perk in ipairs(cfg.perks) do
        local fromLevel = 1
        for l in pairs(perk.milestones or {}) do
            local lNum = tonumber(l)
            if lNum and lNum <= level and lNum > fromLevel then fromLevel = lNum end
        end
        local nextLevel, nextValue = nextMilestone(perk.milestones, level)
        local val = milestoneValue(perk.milestones, level, 0)
        if PAY_PERK_KEYS[jobKey] == perk.key then val = math.max(tonumber(val) or 0, JRSJobPerks.GradualPayRate(level)) end
        rows[#rows + 1] = {
            key = perk.key,
            name = perk.name,
            name_ar = perk.name_ar,
            kind = perk.kind or 'percent',
            value = val,
            fromLevel = fromLevel,
            nextLevel = nextLevel,
            nextValue = nextValue,
        }
    end

    return { job = jobKey, level = level, rows = rows }
end


--- Applies job payout perk to reward amounts.
function JRSJobPerks.ApplyJobPayBonus(playerSource, jobKey, amount)
    amount = tonumber(amount) or 0
    if amount <= 0 then return amount end
    jobKey = normalizeJob(jobKey)
    if not jobKey then return amount end

    local perkKey = PAY_PERK_KEYS[jobKey]

    -- Read the live, server-authoritative job level via the synchronous export.
    local jobLevel = 1
    local ok, level = pcall(function() return exports.jrs_core:GetJobLevel(playerSource, jobKey) end)
    if ok and tonumber(level) then jobLevel = tonumber(level) end

    local rate = JRSJobPerks.GradualPayRate(jobLevel)
    local cfg = Config.JobPerks and Config.JobPerks.Jobs and Config.JobPerks.Jobs[jobKey]
    if perkKey and cfg and type(cfg.perks) == 'table' then
        for _, perk in ipairs(cfg.perks) do
            if perk.key == perkKey then
                rate = math.max(rate, tonumber(milestoneValue(perk.milestones, jobLevel, 0)) or 0)
                break
            end
        end
    end

    if rate <= 0 then return amount end
    -- Cents, not whole dollars: payouts here are a few dollars at most, and flooring to an
    -- integer made the bonus vanish (3.50 x 1.10 floored to 3, below the base amount).
    return math.max(amount, math.floor(amount * (1 + rate) * 100 + 0.5) / 100)
end

-- Exports
exports('GetJobPerksOverview', function(jobKey, level) return JRSJobPerks.Overview(jobKey, level) end)
exports('GetJobPerks', function(jobKey, level) return JRSJobPerks.Get(jobKey, level) end)
exports('ApplyJobPayBonus', function(playerSource, jobKey, amount) return JRSJobPayBonus and JRSJobPayBonus(playerSource, jobKey, amount) or JRSJobPerks.ApplyJobPayBonus(playerSource, jobKey, amount) end)
end

