-- JRS server runtime; sections execute in manifest order.

-- Source section: server/job_xp.lua
do
-- jrs_core - per-script (per-job) leveling.
-- Every job/script keeps its own XP + level (1..100) in `jrs_job_levels`, using
-- the same medium Config.Levels curve the global level uses (so all jobs are
-- balanced against each other). Each positive award also feeds Config.JobXP.CoreShare
-- of the XP into the global core level, so every script contributes to the core
-- in a balanced way. Awards are race-safe via an atomic upsert.

JRSJobXP = JRSJobXP or {}

local function jobConfig() return Config.JobXP or {} end

local function isEnabled() return jobConfig().Enabled ~= false end

local function jobTable()
    local t = tostring(jobConfig().Table or 'jrs_job_levels')
    if not t:match('^[%w_]+$') then t = 'jrs_job_levels' end
    return t
end

local function normalizeJob(job)
    job = tostring(job or ''):lower():gsub('[^%w_]', '')
    if job == '' then return nil end
    return job:sub(1, 40)
end

local function defaultCoreShare()
    local s = tonumber(jobConfig().CoreShare)
    if not s or s < 0 then s = 0.25 end
    return s
end

-- Per-job override of the core share, DB-backed so jrs_admin can change it live
-- without a restart. Live overrides win over Config.JobXP.CoreShareByJob, which
-- wins over the flat default above.
local SHARES_TABLE = 'jrs_job_xp_shares'
local shareOverrides = {}

local function coreShare(job)
    local key = normalizeJob(job)
    if key and shareOverrides[key] ~= nil then return shareOverrides[key] end
    local cfgByJob = jobConfig().CoreShareByJob
    if key and type(cfgByJob) == 'table' then
        local s = tonumber(cfgByJob[key])
        if s and s >= 0 then return s end
    end
    return defaultCoreShare()
end

local function clampShare(share)
    share = tonumber(share)
    if not share or share < 0 then return nil end
    if share > 1 then share = 1 end
    return math.floor((share * 10000) + 0.5) / 10000
end

-- Sets (or, with share=nil, clears) a per-job core-share override, persisted so
-- it survives a restart. Callback receives (success, overrides).
function JRSJobXP.SetCoreShare(job, share, callback)
    callback = type(callback) == 'function' and callback or function() end
    local key = normalizeJob(job)
    if not key then callback(false, shareOverrides) return end

    if share == nil then
        shareOverrides[key] = nil
        exports.oxmysql:execute(('DELETE FROM `%s` WHERE `job` = ?'):format(SHARES_TABLE), { key }, function()
            callback(true, shareOverrides)
        end)
        return
    end

    local normalized = clampShare(share)
    if not normalized then callback(false, shareOverrides) return end
    shareOverrides[key] = normalized
    exports.oxmysql:execute(
        ('INSERT INTO `%s` (`job`, `core_share`) VALUES (?, ?) ON DUPLICATE KEY UPDATE `core_share` = VALUES(`core_share`)'):format(SHARES_TABLE),
        { key, normalized },
        function() callback(true, shareOverrides) end
    )
end

-- Returns { [job] = share, ... } for every job with a live override. Synchronous:
-- the cache is loaded once at boot (CreateThread below) and kept in sync by SetCoreShare.
function JRSJobXP.GetCoreShareOverrides()
    local out = {}
    for job, share in pairs(shareOverrides) do out[job] = share end
    return out
end

function JRSJobXP.GetEffectiveCoreShare(job)
    return coreShare(job)
end

function JRSJobXP.GetDefaultCoreShare()
    return defaultCoreShare()
end

local function charIdOf(playerSource)
    playerSource = tonumber(playerSource)
    if not playerSource or playerSource <= 0 then return nil end
    local user = jrsCore and jrsCore.getUser and jrsCore.getUser(playerSource)
    if user and user.getUsedCharacter and user.getUsedCharacter.charIdentifier then
        return tonumber(user.getUsedCharacter.charIdentifier)
    end
    if jrsCore and type(jrsCore.GetCharacter) == 'function' then
        local char = jrsCore.GetCharacter(playerSource)
        if char and char.charIdentifier then
            return tonumber(char.charIdentifier)
        end
    end
    return nil
end

local function levelDataFor(xp)
    if type(Config.GetLevelData) == 'function' then return Config.GetLevelData(xp) end
    return { level = 1, totalXp = xp or 0, currentXp = xp or 0, requiredXp = 1, progress = 0, isMaxLevel = false }
end

-- Per-job XP shares Config.Levels with the global core level (see header
-- comment), so the same curve gives the XP total for the job's own max level.
local function maxJobXp()
    local level = tonumber(jobConfig().MaxLevel) or Config.MaxLevel
    if type(Config.GetTotalXpForLevel) == 'function' then
        return math.floor(Config.GetTotalXpForLevel(level))
    end
    return math.huge
end

-- Read the stored xp for a (source, job) and hand back (xp, levelData) async.
function JRSJobXP.Get(playerSource, job, callback)
    callback = type(callback) == 'function' and callback or function() end
    local charId = charIdOf(playerSource)
    local key = normalizeJob(job)
    if not charId or not key then callback(0, levelDataFor(0)) return end
    exports.oxmysql:fetch(
        ('SELECT `xp` FROM `%s` WHERE `charidentifier` = ? AND `job` = ? LIMIT 1'):format(jobTable()),
        { charId, key },
        function(rows)
            local xp = (rows and rows[1] and math.max(0, math.floor(tonumber(rows[1].xp) or 0))) or 0
            callback(xp, levelDataFor(xp))
        end
    )
end

-- Return all job levels for a character: { {job, xp, level}, ... } async.
function JRSJobXP.GetAll(playerSource, callback)
    callback = type(callback) == 'function' and callback or function() end
    local charId = charIdOf(playerSource)
    if not charId then callback({}) return end
    exports.oxmysql:fetch(
        ('SELECT `job`, `xp` FROM `%s` WHERE `charidentifier` = ? ORDER BY `job` ASC'):format(jobTable()),
        { charId },
        function(rows)
            local out = {}
            for _, r in ipairs(rows or {}) do
                local xp = math.max(0, math.floor(tonumber(r.xp) or 0))
                out[#out + 1] = { job = tostring(r.job or ''), xp = xp, level = levelDataFor(xp).level }
            end
            callback(out)
        end
    )
end

-- gained/base are the real award for this write (gained = what was actually
-- stored after boost/scaling/cap, base = the amount before the timed boost).
-- Set/admin corrections pass neither, so the client never toasts them as gains.
local function afterWrite(playerSource, job, reason, previousLevel, gained, base)
    JRSJobXP.Get(playerSource, job, function(xp, data)
        TriggerClientEvent('jrs_core:jobXpUpdated', playerSource, {
            job = job, xp = xp, levelData = data,
            previousLevel = tonumber(previousLevel) or data.level,
            reason = reason,
            gained = gained,
            base = base,
        })
    end)
end

-- Add (or subtract) job XP with an atomic upsert, then optionally feed the
-- balanced core share into the global level.
function JRSJobXP.Add(playerSource, job, amount, reason, callback)
    callback = type(callback) == 'function' and callback or function() end
    if not isEnabled() then callback(false) return false end
    local charId = charIdOf(playerSource)
    local key = normalizeJob(job)
    amount = math.floor(tonumber(amount) or 0)
    if not charId or not key or amount == 0 then callback(false) return false end

    -- Keep the unboosted award for the core-share calculation. JRSXP.Add applies
    -- the timed multiplier itself, so feeding it the already boosted job amount
    -- would apply x2/x3 twice to the global level.
    local baseAmount = amount
    if amount > 0 and JRSDoubleXP and type(JRSDoubleXP.Apply) == 'function' then
        amount = select(1, JRSDoubleXP.Apply(amount, reason, playerSource))
    end

    JRSJobXP.Get(playerSource, key, function(oldXp, oldData)
        local prevLevel = oldData.level
        if amount > 0 then
            local scaling = jobConfig().LevelScaling
            if type(scaling) == 'table' and scaling.Enabled ~= false then
                local bonus = math.min(tonumber(scaling.Max) or 0,
                    math.max(0, (tonumber(prevLevel) or 1) - 1) * (tonumber(scaling.PerLevel) or 0))
                amount = math.floor(amount * (1 + bonus) + 0.5)
            end
        end
        local capXp = maxJobXp()
        local initial = math.min(capXp, math.max(0, amount))
        local gained = amount > 0 and math.max(0, math.min(capXp, oldXp + amount) - oldXp) or 0
        exports.oxmysql:execute(
            ('INSERT INTO `%s` (`charidentifier`, `job`, `xp`) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE `xp` = LEAST(%d, GREATEST(0, `xp` + ?))'):format(jobTable(), capXp),
            { charId, key, initial, amount },
            function()
                -- Balanced core contribution: a fixed share of positive job XP.
                if amount > 0 and coreShare(key) > 0 and JRSXP and type(JRSXP.Add) == 'function' then
                    local share = math.floor(baseAmount * coreShare(key))
                    if share > 0 then pcall(JRSXP.Add, playerSource, share, (reason or 'job') .. ':core-share') end
                end
                -- Server-side broadcast so systems that ride on top of job
                -- progress (battle pass, seasonal events) can react without
                -- every one of them having to wrap the export.
                if amount > 0 then
                    TriggerEvent('jrs_core:server:jobXpAdded', playerSource, key, amount, reason)
                end
                afterWrite(playerSource, key, reason, prevLevel, gained, baseAmount)
                callback(true)
            end
        )
    end)
    return true
end

function JRSJobXP.Remove(playerSource, job, amount, reason, callback)
    amount = math.floor(tonumber(amount) or 0)
    return JRSJobXP.Add(playerSource, job, -math.abs(amount), reason, callback)
end

function JRSJobXP.Set(playerSource, job, amount, reason, callback)
    callback = type(callback) == 'function' and callback or function() end
    if not isEnabled() then callback(false) return false end
    local charId = charIdOf(playerSource)
    local key = normalizeJob(job)
    amount = math.min(maxJobXp(), math.max(0, math.floor(tonumber(amount) or 0)))
    if not charId or not key then callback(false) return false end
    exports.oxmysql:execute(
        ('INSERT INTO `%s` (`charidentifier`, `job`, `xp`) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE `xp` = VALUES(`xp`)'):format(jobTable()),
        { charId, key, amount },
        function()
            afterWrite(playerSource, key, reason, nil)
            callback(true)
        end
    )
    return true
end

-- Exports. Add/Set/Remove are fire-and-forget; the Get* variants block briefly
-- via a promise so admin tools / HUDs can read a value inline.
exports('AddJobXP', function(source, job, amount, reason) return JRSJobXP.Add(source, job, amount, reason) end)
exports('RemoveJobXP', function(source, job, amount, reason) return JRSJobXP.Remove(source, job, amount, reason) end)
exports('SetJobXP', function(source, job, amount, reason) return JRSJobXP.Set(source, job, amount, reason) end)

exports('GetJobXP', function(source, job)
    local p = promise.new()
    JRSJobXP.Get(source, job, function(xp) p:resolve(xp) end)
    return Citizen.Await(p)
end)

exports('GetJobLevel', function(source, job)
    local p = promise.new()
    JRSJobXP.Get(source, job, function(_, data) p:resolve(data and data.level or 1) end)
    return Citizen.Await(p)
end)

exports('GetJobLevelData', function(source, job)
    local p = promise.new()
    JRSJobXP.Get(source, job, function(_, data) p:resolve(data or { level = 1 }) end)
    return Citizen.Await(p)
end)

exports('GetAllJobLevels', function(source)
    local p = promise.new()
    JRSJobXP.GetAll(source, function(rows) p:resolve(rows or {}) end)
    return Citizen.Await(p)
end)

-- Per-job core-share overrides, editable live from jrs_admin (SERVER > LEVEL).
exports('SetJobCoreShare', function(job, share, callback) return JRSJobXP.SetCoreShare(job, share, callback) end)
exports('GetJobCoreShareOverrides', function() return JRSJobXP.GetCoreShareOverrides() end)
exports('GetEffectiveJobCoreShare', function(job) return JRSJobXP.GetEffectiveCoreShare(job) end)
exports('GetDefaultJobCoreShare', function() return JRSJobXP.GetDefaultCoreShare() end)

-- Ensure the per-job level table exists, and the per-job core-share override
-- table too, then load any saved overrides into memory. oxmysql buffers until
-- the DB connects.
CreateThread(function()
    Wait(500)
    exports.oxmysql:execute(([[
        CREATE TABLE IF NOT EXISTS `%s` (
            `charidentifier` INT NOT NULL,
            `job` VARCHAR(40) NOT NULL,
            `xp` INT NOT NULL DEFAULT 0,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`charidentifier`, `job`),
            KEY `idx_jrs_job_levels_char` (`charidentifier`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]]):format(jobTable()), {})

    exports.oxmysql:execute(([[
        CREATE TABLE IF NOT EXISTS `%s` (
            `job` VARCHAR(40) NOT NULL,
            `core_share` DECIMAL(6,4) NOT NULL DEFAULT 0.25,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`job`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]]):format(SHARES_TABLE), {}, function()
        exports.oxmysql:fetch(('SELECT `job`, `core_share` FROM `%s`'):format(SHARES_TABLE), {}, function(rows)
            for _, row in ipairs(rows or {}) do
                local key = normalizeJob(row.job)
                local share = clampShare(row.core_share)
                if key and share then shareOverrides[key] = share end
            end
        end)
    end)
end)
end

-- Source section: server/migrate_levels_95_100.lua
do
-- One-time migration: levels 95..100 were made much harder (config/levels.lua).
-- Nobody may lose a level: every character / job row that was at level >= 95 under the
-- OLD curve gets its XP raised so it keeps the same level and the same in-level progress.
-- XP is only ever increased. Guarded by a marker row so it runs exactly once.

local MARKER_TABLE = 'jrs_core_migrations'
local MARKER = 'levels_95_100_hard_2026_10_14'
local OLD_95_99 = { 6000, 6025, 6050, 6075, 6100 } -- old per-level cost for 95..99

local function safeTable(name, fallback)
    name = tostring(name or fallback)
    if not name:match('^[%w_]+$') then return fallback end
    return name
end

-- Returns the migrated XP, or nil when the row needs no change.
local function migrateXp(xp)
    xp = math.floor(tonumber(xp) or 0)
    local start95 = 0
    for l = 1, 94 do start95 = start95 + (tonumber(Config.Levels[l]) or 0) end
    if xp < start95 then return nil end

    local remaining = xp - start95
    local newStart = start95
    for i, oldCost in ipairs(OLD_95_99) do
        local level = 94 + i
        local newCost = tonumber(Config.Levels[level]) or oldCost
        if remaining < oldCost then
            local migrated = newStart + math.min(remaining, newCost - 1)
            if migrated > xp then return migrated end
            return nil
        end
        remaining = remaining - oldCost
        newStart = newStart + newCost
    end

    -- Was max level (100) under the old curve: keep it at max.
    if newStart > xp then return newStart end
    return nil
end

local function migrateTable(tableName, keyCols, cb)
    exports.oxmysql:fetch(('SELECT %s, `%s` AS xp FROM `%s`'):format(keyCols.select, keyCols.xp, tableName), {}, function(rows)
        local changed = 0
        for _, row in ipairs(rows or {}) do
            local newXp = migrateXp(row.xp)
            if newXp then
                changed = changed + 1
                exports.oxmysql:execute(
                    ('UPDATE `%s` SET `%s` = ? WHERE %s AND `%s` < ?'):format(tableName, keyCols.xp, keyCols.where, keyCols.xp),
                    keyCols.params(row, newXp)
                )
            end
        end
        cb(changed)
    end)
end

-- Optional resources may not have installed their tables in this database.
local function migrateOptionalTable(tableName, keyCols, cb)
    exports.oxmysql:fetch([[
        SELECT 1 FROM information_schema.TABLES
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? LIMIT 1
    ]], { tableName }, function(tables)
        if not tables or not tables[1] then cb(0) return end
        migrateTable(tableName, keyCols, cb)
    end)
end

CreateThread(function()
    Wait(3000)
    exports.oxmysql:execute(([[CREATE TABLE IF NOT EXISTS `%s` (
        `name` VARCHAR(100) NOT NULL, `ran_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, PRIMARY KEY (`name`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]]):format(MARKER_TABLE), {}, function()
        exports.oxmysql:fetch(('SELECT `name` FROM `%s` WHERE `name` = ?'):format(MARKER_TABLE), { MARKER }, function(done)
            if done and done[1] then return end

            local charTable = safeTable(Config.XpTable, 'jrs_characters_level')
            local jobTable = safeTable((Config.JobXP or {}).Table, 'jrs_job_levels')

            migrateTable(charTable, {
                select = '`CharIdentifier` AS cid', xp = 'XP', where = '`CharIdentifier` = ?',
                params = function(row, newXp) return { newXp, row.cid, newXp } end,
            }, function(chars)
                migrateTable(jobTable, {
                    select = '`charidentifier` AS cid, `job` AS job', xp = 'xp', where = '`charidentifier` = ? AND `job` = ?',
                    params = function(row, newXp) return { newXp, row.cid, row.job, newXp } end,
                }, function(jobs)
                    -- jrs_stable horses use the same curve (jrs_horses_stats.horse_xp).
                    migrateOptionalTable('jrs_horses_stats', {
                        select = '`horseid` AS cid', xp = 'horse_xp', where = '`horseid` = ?',
                        params = function(row, newXp) return { newXp, row.cid, newXp } end,
                    }, function(horses)
                        exports.oxmysql:execute(('INSERT IGNORE INTO `%s` (`name`) VALUES (?)'):format(MARKER_TABLE), { MARKER })
                        print(('^2[jrs_core] levels 95-100 migration done: %d characters, %d job rows, %d horses raised (nobody lost a level)^7'):format(chars, jobs, horses))
                    end)
                end)
            end)
        end)
    end)
end)
end

-- Source section: server/economy_logging.lua
do
-- ============================================================================
-- jrs_core — ECONOMY LOGGING & TRANSACTION AUDIT SYSTEM
-- ============================================================================
-- Lightweight, non-blocking asynchronous database audit logger.
-- Logs high-value transfers, job payouts, shop sales, and anti-exploit flags.
-- Target performance overhead: < 0.02 ms per transaction.
-- ============================================================================

local EconomyLogger = {}
local LogQueue = {}
local BATCH_INTERVAL_MS = 5000 -- Flush log queue every 5 seconds

--- Log an economic event
---@param charIdentifier string|number Player character identifier
---@param actionType string Event type (e.g. 'JOB_PAYOUT', 'SHOP_BUY', 'SHOP_SELL', 'BANK_TRANSFER', 'EXPLOIT_FLAG')
---@param amount number Cash/Gold amount involved
---@param currencyType number|string Currency (0=cash, 1=gold, 2=rol, 3=dirty)
---@param metadata table|string Optional JSON metadata detailing the transaction
function EconomyLogger.LogEvent(charIdentifier, actionType, amount, currencyType, metadata)
    if not Config.Economy or not Config.Economy.Enabled then return end

    amount = tonumber(amount) or 0
    if amount == 0 and actionType ~= 'EXPLOIT_FLAG' then return end

    local metaJson = type(metadata) == "table" and json.encode(metadata) or tostring(metadata or "")

    table.insert(LogQueue, {
        charidentifier = tostring(charIdentifier or "0"),
        action_type    = tostring(actionType or "UNKNOWN"),
        amount         = amount,
        currency       = tostring(currencyType or "0"),
        metadata       = metaJson,
        timestamp      = os.time()
    })

    -- High-value alert logging
    local flagVal = Config.Economy.AntiExploit and Config.Economy.AntiExploit.MaxTransactionSingleVal or 2000.0
    if amount >= flagVal and Config.Economy.AntiExploit and Config.Economy.AntiExploit.AuditLogConsoleAlert then
        print(string.format("[jrs_core Economy Audit] High-value event: Char %s | Action %s | Amount $%.2f | Meta: %s",
            tostring(charIdentifier), tostring(actionType), amount, metaJson))
    end
end

-- Asynchronous Batch Inserter Loop
CreateThread(function()
    while true do
        Wait(BATCH_INTERVAL_MS)
        if #LogQueue > 0 then
            local currentBatch = LogQueue
            LogQueue = {}

            local queryParams = {}
            local sqlValues = {}

            for i = 1, #currentBatch do
                local entry = currentBatch[i]
                table.insert(queryParams, entry.charidentifier)
                table.insert(queryParams, entry.action_type)
                table.insert(queryParams, entry.amount)
                table.insert(queryParams, entry.currency)
                table.insert(queryParams, entry.metadata)
                table.insert(queryParams, entry.timestamp)

                table.insert(sqlValues, "(?, ?, ?, ?, ?, FROM_UNIXTIME(?))")
            end

            local sqlQuery = "INSERT INTO jrs_economy_logs (charidentifier, action_type, amount, currency, metadata, created_at) VALUES " .. table.concat(sqlValues, ", ")
            
            MySQL.Async.execute(sqlQuery, queryParams, function(rowsChanged)
                -- Silent background write complete
            end)
        end
    end
end)

-- Register Server Export
exports('LogEconomyEvent', EconomyLogger.LogEvent)

-- Attach to Core API
AddEventHandler('jrs_core:getCoreApi', function(cb)
    if type(cb) == 'function' then
        cb({
            LogEconomyEvent = EconomyLogger.LogEvent
        })
    end
end)

-- Economy price lookup moved from config
Config = Config or {}
Config.Economy = Config.Economy or {}
function Config.Economy.GetItemPrice(itemName)
    if not itemName or not Config.Economy.ItemPrices then return nil, nil end
    local item = Config.Economy.ItemPrices[tostring(itemName):lower()]
    if item then
        return item.buy, item.sell
    end
    return nil, nil
end
end

-- Source section: server/tax_engine.lua
do
-- ============================================================================
-- jrs_core — CENTRALIZED SERVER TAXATION ENGINE
-- ============================================================================
-- Server-authoritative tax calculation, execution, debt handling, and receipt logger.
-- All tax revenue is 100% removed/sunk from the player economy to curb inflation.
-- Target performance impact: < 0.03 ms.
-- ============================================================================

local TaxEngine = {}
local ReceiptCounter = 100000

local function normalizeCategory(name)
    name = tostring(name or ''):lower()
    if name == 'sales' or name == 'store' then return 'Sales' end
    if name == 'property' or name == 'housing' then return 'Property' end
    if name == 'business' or name == 'company' then return 'Business' end
    if name == 'horse' or name == 'stable' then return 'Horse' end
    if name == 'service' or name == 'doctor' or name == 'barber' then return 'Service' end
    if name == 'transfer' or name == 'wire' or name == 'bank' then return 'Transfer' end
    if name == 'luxury' then return 'Luxury' end
    return 'Sales'
end

local function generateReceiptId()
    ReceiptCounter = ReceiptCounter + 1
    local prefix = Config.Taxes and Config.Taxes.Ledger and Config.Taxes.Ledger.ReceiptPrefix or "TX-"
    return string.format("%s%06d%02d", prefix, ReceiptCounter % 1000000, math.random(10, 99))
end

--- Calculate tax breakdown for a transaction
---@param categoryName string Tax category ('Sales', 'Property', 'Horse', 'Transfer', 'Business', 'Service', 'Luxury')
---@param baseAmount number Base transaction amount
---@param context table|nil Optional context (e.g. { isLuxury = true, threshold = 500 })
---@return number taxAmount, number totalAmount, table breakdown
function TaxEngine.CalculateTax(categoryName, baseAmount, context)
    baseAmount = math.max(0, tonumber(baseAmount) or 0)
    if not Config.Taxes or not Config.Taxes.Enabled or baseAmount == 0 then
        return 0, baseAmount, { base = baseAmount, tax = 0, total = baseAmount, category = categoryName, rate = 0 }
    end

    local category = normalizeCategory(categoryName)
    local cfg = Config.Taxes.Categories[category]
    if not cfg or not cfg.enabled then
        return 0, baseAmount, { base = baseAmount, tax = 0, total = baseAmount, category = category, rate = 0 }
    end

    local taxAmount = 0
    local rate = cfg.rate or 0

    if category == 'Sales' then
        taxAmount = baseAmount * rate
        if cfg.minTax and taxAmount < cfg.minTax then taxAmount = cfg.minTax end

    elseif category == 'Property' then
        local isPurchase = context and context.isPurchase == true
        rate = isPurchase and (cfg.purchaseRate or 0.02) or (cfg.weeklyRate or 0.015)
        taxAmount = baseAmount * rate

    elseif category == 'Horse' then
        local threshold = cfg.luxuryThreshold or 500.00
        local baseTax = baseAmount * (cfg.purchaseRate or 0.03)
        local luxuryTax = 0
        if baseAmount > threshold then
            luxuryTax = (baseAmount - threshold) * (cfg.luxuryRate or 0.05)
        end
        taxAmount = baseTax + luxuryTax
        rate = baseAmount > 0 and (taxAmount / baseAmount) or 0

    elseif category == 'Transfer' then
        local threshold = cfg.threshold or 500.00
        if baseAmount >= threshold then
            taxAmount = baseAmount * rate
            if cfg.maxTax and taxAmount > cfg.maxTax then taxAmount = cfg.maxTax end
        else
            taxAmount = 0
            rate = 0
        end

    elseif category == 'Luxury' then
        local threshold = cfg.threshold or 1000.00
        if baseAmount > threshold then
            taxAmount = (baseAmount - threshold) * rate
        end

    else
        taxAmount = baseAmount * rate
        if cfg.minTax and taxAmount < cfg.minTax then taxAmount = cfg.minTax end
    end

    local src = context and (context.playerSource or context.source)
    local taxSavings = 0
    if src and taxAmount > 0 and JRSPerks and JRSPerks.ApplyTaxReduction then
        local reducedTax, saved = JRSPerks.ApplyTaxReduction(src, taxAmount)
        taxAmount = reducedTax
        taxSavings = saved or 0
    end

    taxAmount = math.floor(taxAmount * 100 + 0.5) / 100
    local totalAmount = math.floor((baseAmount + taxAmount) * 100 + 0.5) / 100

    return taxAmount, totalAmount, {
        base = baseAmount,
        tax = taxAmount,
        total = totalAmount,
        category = category,
        rate = rate,
        saved = taxSavings
    }
end

--- Apply tax to a transaction and log receipt
---@param playerSource number Player source ID
---@param categoryName string Tax category
---@param baseAmount number Base transaction amount
---@param context table|nil Additional transaction context
---@return boolean success, string receiptId, number totalPaid, table breakdown
function TaxEngine.ApplyTax(playerSource, categoryName, baseAmount, context)
    playerSource = tonumber(playerSource)
    baseAmount = math.max(0, tonumber(baseAmount) or 0)
    if not playerSource or baseAmount <= 0 then return false, nil, 0, nil end

    context = type(context) == 'table' and context or {}
    context.playerSource = playerSource

    local taxAmount, totalAmount, breakdown = TaxEngine.CalculateTax(categoryName, baseAmount, context)
    local receiptId = generateReceiptId()

    -- Deduct total amount (Base + Tax) from player
    local char = jrsCore.getUser(playerSource) and jrsCore.getUser(playerSource).getUsedCharacter
    if not char or (char.money or 0) < totalAmount then
        return false, nil, totalAmount, breakdown
    end

    -- Server-authoritative Money Removal
    char.removeCurrency(playerSource, 0, totalAmount)

    -- Log Tax Receipt to Database Ledger
    local charId = tostring(char.charIdentifier or "0")
    local resourceName = context and context.resource or GetInvokingResource() or "jrs_core"

    if Config.Taxes.Ledger.LogToDatabase then
        exports.oxmysql:execute([[
            INSERT INTO jrs_tax_ledger (receipt_id, charidentifier, category, base_amount, tax_amount, total_amount, resource_name, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, NOW())
        ]], { receiptId, charId, breakdown.category, baseAmount, taxAmount, totalAmount, resourceName })
    end

    -- Log to Central Economy Audit Logger
    if exports.jrs_core and type(exports.jrs_core.LogEconomyEvent) == 'function' then
        exports.jrs_core:LogEconomyEvent(charId, "TAX_" .. breakdown.category:upper(), taxAmount, "0", {
            receipt_id = receiptId,
            base_amount = baseAmount,
            total_amount = totalAmount,
            resource = resourceName
        })
    end

    return true, receiptId, totalAmount, breakdown
end

--- Check and retrieve player tax debt
---@param charIdentifier string|number Character identifier
function TaxEngine.GetTaxDebt(charIdentifier)
    local pending = promise.new()
    exports.oxmysql:fetch("SELECT unpaid_tax FROM jrs_tax_debts WHERE charidentifier = ? LIMIT 1", { tostring(charIdentifier) }, function(result)
        local debt = result and result[1] and tonumber(result[1].unpaid_tax) or 0
        pending:resolve(debt)
    end)
    return Citizen.Await(pending)
end

-- Export API functions
exports('CalculateTax', TaxEngine.CalculateTax)
exports('ApplyTax', TaxEngine.ApplyTax)
exports('GetTaxDebt', TaxEngine.GetTaxDebt)

-- Attach to Core API
AddEventHandler('jrs_core:getCoreApi', function(cb)
    if type(cb) == 'function' then
        cb({
            CalculateTax = TaxEngine.CalculateTax,
            ApplyTax = TaxEngine.ApplyTax,
            GetTaxDebt = TaxEngine.GetTaxDebt
        })
    end
end)

-- Tax category checker moved from config
Config = Config or {}
Config.Taxes = Config.Taxes or {}
function Config.Taxes.IsCategoryEnabled(categoryName)
    if not Config.Taxes.Categories then return false end
    local cat = Config.Taxes.Categories[tostring(categoryName or ''):gsub("^%l", string.upper)] or Config.Taxes.Categories[tostring(categoryName)]
    return cat and cat.enabled == true
end
end

-- Source section: server/starter_origin.lua
do
-- ============================================================================
-- jrs_core — STARTER ORIGIN & BACKGROUND SELECTION SERVER HANDLER
-- ============================================================================
-- Validates, applies, and persists character origin selections (Hunter, Farmer,
-- Miner, Outlaw, Trader, Laborer). Applies starting money, starter equipment,
-- and profession bonus XP.
-- ============================================================================

local StarterOriginServer = {}

RegisterNetEvent('jrs_core:server:requestStarterOriginMenu', function()
    local sourceId = source
    local user = jrsCore.getUser(sourceId)
    local character = user and user.getUsedCharacter
    if not character or not character.charIdentifier then return end

    local charId = tonumber(character.charIdentifier)
    MySQL.query("SELECT meta FROM jrs_characters WHERE charidentifier = ? LIMIT 1", { charId }, function(result)
        local metaStr = result and result[1] and result[1].meta or "{}"
        local meta = json.decode(metaStr) or {}

        if meta.origin_selected == true then
            TriggerClientEvent('jrs_core:client:starterOriginAlreadySet', sourceId)
            return
        end

        TriggerClientEvent('jrs_core:client:openStarterOriginMenu', sourceId, Config.Economy.StarterOrigins.Origins)
    end)
end)

local selectingOrigin = {}

RegisterNetEvent('jrs_core:server:selectStarterOrigin', function(originId)
    local sourceId = source
    local originIdStr = tostring(originId or ''):lower()
    local originConfig = Config.Economy.StarterOrigins and Config.Economy.StarterOrigins.Origins[originIdStr]
    if not originConfig then return end

    local user = jrsCore.getUser(sourceId)
    local character = user and user.getUsedCharacter
    if not character or not character.charIdentifier then return end

    local charId = tonumber(character.charIdentifier)
    if not charId or selectingOrigin[charId] then return end
    selectingOrigin[charId] = true

    MySQL.query("SELECT meta FROM jrs_characters WHERE charidentifier = ? LIMIT 1", { charId }, function(result)
        local metaStr = result and result[1] and result[1].meta or "{}"
        local meta = json.decode(metaStr) or {}

        if meta.origin_selected == true then
            selectingOrigin[charId] = nil
            TriggerClientEvent('jrs_core:client:starterOriginAlreadySet', sourceId)
            return
        end

        -- Mark Origin Selected
        meta.origin_selected = true
        meta.origin = originIdStr
        local updatedMetaStr = json.encode(meta)

        -- Synchronize memory representation so logout / dropped does not overwrite it
        character.meta = updatedMetaStr
        if user and user.getUsedCharacter then
            user.getUsedCharacter.meta = updatedMetaStr
        end

        -- Update character meta in database
        MySQL.update("UPDATE jrs_characters SET meta = ? WHERE charidentifier = ?", { updatedMetaStr, charId })

        -- 1. Apply Origin Cash Balance
        if originConfig.money and originConfig.money > 0 then
            jrsCore.setMoney(sourceId, originConfig.money)
        end

        -- 2. Grant Starter Equipment Items into Inventory
        if type(originConfig.items) == 'table' then
            for _, itemData in ipairs(originConfig.items) do
                if itemData.item and itemData.count then
                    exports.jrs_inventory:addItem(sourceId, itemData.item, itemData.count, {})
                end
            end
        end

        -- 3. Award Profession Bonus XP
        if type(originConfig.jobXP) == 'table' and originConfig.jobXP.job then
            exports.jrs_core:AddJobXP(sourceId, originConfig.jobXP.job, originConfig.jobXP.xp or 100, "starter_origin_bonus")
        elseif originConfig.coreXP and originConfig.coreXP > 0 then
            exports.jrs_core:AddXP(sourceId, originConfig.coreXP, "starter_origin_bonus")
        end

        -- Log Origin Selection
        if exports.jrs_core and type(exports.jrs_core.LogEconomyEvent) == 'function' then
            exports.jrs_core:LogEconomyEvent(charId, "STARTER_ORIGIN_SET", originConfig.money or 0, "0", { origin = originIdStr })
        end

        TriggerClientEvent('jrs_core:client:starterOriginCompleted', sourceId, originConfig)
        selectingOrigin[charId] = nil
    end)
end)

local startersInProgress = {}
local startersGranted = {}
local newlyCreatedCharacters = {}

-- Track characters newly created in this session
AddEventHandler('jrs_core:server:characterCreated', function(sourceId, charId, identifier)
    if charId then
        newlyCreatedCharacters[tonumber(charId)] = true
    end
end)

-- Explicitly mark existing character when selected from selector
AddEventHandler('jrs_core:server:characterSelected', function(sourceId, charId)
    if charId then
        local id = tonumber(charId)
        startersGranted[id] = true
        newlyCreatedCharacters[id] = nil
    end
end)

exports('MarkCharacterAsNew', function(charId)
    if charId then
        newlyCreatedCharacters[tonumber(charId)] = true
    end
end)

exports('MarkCharacterAsExisting', function(charId)
    if charId then
        local id = tonumber(charId)
        startersGranted[id] = true
        newlyCreatedCharacters[id] = nil
    end
end)

-- Auto-prompt origin selection & grant Red Dead Online starter weapons ONCE on newly created characters ONLY
AddEventHandler('jrs_core:server:characterReady', function(sourceId, character)
    sourceId = tonumber(sourceId)
    if not sourceId or type(character) ~= 'table' then return end

    local charId = tonumber(character.charIdentifier)
    if not charId then return end

    -- Synchronously prevent multiple event triggers from queuing concurrent grants
    if startersGranted[charId] or startersInProgress[charId] then
        return
    end

    -- If this character was not newly created in this session, it is an existing (old) character.
    -- Old characters must NEVER receive starter weapons, provisions, or the welcome notification.
    if not newlyCreatedCharacters[charId] then
        startersGranted[charId] = true
        return
    end

    startersInProgress[charId] = true
    newlyCreatedCharacters[charId] = nil

    SetTimeout(1500, function()
        -- Ensure player is still active and valid with the same character
        local user = jrsCore.getUser(sourceId)
        local curChar = user and user.getUsedCharacter
        if not curChar or tonumber(curChar.charIdentifier) ~= charId then
            startersInProgress[charId] = nil
            return
        end

        MySQL.query("SELECT meta FROM jrs_characters WHERE charidentifier = ? LIMIT 1", { charId }, function(result)
            local metaStr = result and result[1] and result[1].meta or "{}"
            local meta = json.decode(metaStr) or {}

            -- If starter has already been received, exit immediately
            if meta.starter_received or meta.rdo_starter_weapons_given or startersGranted[charId] then
                startersGranted[charId] = true
                startersInProgress[charId] = nil
                return
            end

            -- Immediately flag in memory and in DB before creating items
            startersGranted[charId] = true
            startersInProgress[charId] = nil
            meta.starter_received = true
            meta.rdo_starter_weapons_given = true
            meta.is_new_character = nil

            local updatedMetaStr = json.encode(meta)
            character.meta = updatedMetaStr
            curChar.meta = updatedMetaStr

            MySQL.update("UPDATE jrs_characters SET meta = ? WHERE charidentifier = ?", { updatedMetaStr, charId }, function()
                -- Check existing weapons in database to guarantee no duplicate weapon is created
                MySQL.query("SELECT name FROM jrs_weaponloadout WHERE charidentifier = ?", { charId }, function(weaponRows)
                    local ownedWeapons = {}
                    if type(weaponRows) == 'table' then
                        for _, row in ipairs(weaponRows) do
                            if row.name then
                                ownedWeapons[string.upper(row.name)] = true
                            end
                        end
                    end

                    if Config.StartWeapons and type(Config.StartWeapons) == 'table' then
                        for _, w in ipairs(Config.StartWeapons) do
                            local weaponUpper = string.upper(tostring(w.name or ''))
                            if not ownedWeapons[weaponUpper] then
                                ownedWeapons[weaponUpper] = true
                                pcall(function()
                                    exports.jrs_inventory:createWeapon(sourceId, w.name, w.ammo or 0)
                                end)
                            end
                        end
                    end

                    -- Welcome notification sent ONLY ONCE upon character creation
                    TriggerClientEvent('jrs_core:sendRightTipNotification', sourceId,
                        _Up(sourceId, 'welcome_starter_pack'), 8000)

                    if not meta.origin_selected and Config.Economy and Config.Economy.StarterOrigins then
                        TriggerClientEvent('jrs_core:client:openStarterOriginMenu', sourceId, Config.Economy.StarterOrigins.Origins)
                    end
                end)
            end)
        end)
    end)
end)
end

