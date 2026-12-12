-- 11-05 (owner): weekly income tax (progressive brackets) + carried-cash tax.
--
-- Every cash gain that goes through Character.addCurrency(type 0) is added to the
-- character's weekly income, except gains made by the resources listed in
-- Cfg.ExcludedResources (bank withdrawals, transfers, refunds, admin tools) and
-- gains made from inside jrs_core itself (GetInvokingResource() == nil).
-- Every 7 days the tax is taken from the bank first, then carried cash. Money
-- that cannot be collected is forgiven. All the money leaves the economy.
JRSIncomeTax = JRSIncomeTax or {}

local Cfg = {
    Enabled = true,
    IntervalDays = 7,
    -- marginal weekly brackets: income above `from` is taxed at `rate`
    Brackets = {
        { from = 0,    rate = 0.00 },
        { from = 300,  rate = 0.05 },
        { from = 1000, rate = 0.10 },
        { from = 3000, rate = 0.15 },
        { from = 8000, rate = 0.20 },
    },
    -- weekly tax on cash carried in the pocket (not the bank)
    CarriedCashRate = 0.05,
    CarriedCashExempt = 50.0,
    -- resources whose payouts are NOT income
    ExcludedResources = {
        jrs_banking = true, jrs_mailbox = true, jrs_idcard = true, jrs_admin = true,
        jrs_anticheat = true, jrs_inventory = true, jrs_trade = true, jrs_government = false,
    },
    SettleCheckMinutes = 20,
    FlushSeconds = 120,
}
JRSIncomeTax.Config = Cfg

local tracked = {}   -- [charId] = { income = n, week_start = unix, dirty = bool }
local ready = false

local function round2(v)
    v = tonumber(v) or 0
    if v ~= v then return 0 end
    return math.floor(v * 100 + 0.5) / 100
end

local function q(sql, params)
    local ok, res = pcall(function() return MySQL.query.await(sql, params or {}) end)
    if ok then return res end
    return nil
end

local function onlineSource(charId)
    charId = tonumber(charId)
    for src, pData in pairs(PlayerData or {}) do
        if tonumber(pData.charIdentifier) == charId then return tonumber(src) end
    end
    return nil
end

function JRSIncomeTax.Track(charId, amount, invoking)
    if not (Cfg.Enabled and ready) then return end
    if not invoking or Cfg.ExcludedResources[invoking] then return end
    charId = tonumber(charId)
    amount = tonumber(amount)
    if not charId or not amount or amount <= 0 then return end
    local row = tracked[charId]
    if not row then
        row = { income = 0, week_start = os.time() }
        tracked[charId] = row
    end
    row.income = row.income + amount
    row.dirty = true
end

function JRSIncomeTax.Calc(income)
    income = tonumber(income) or 0
    local tax = 0
    local b = Cfg.Brackets
    for i = 1, #b do
        local lo = b[i].from
        local hi = b[i + 1] and b[i + 1].from or math.huge
        if income > lo then tax = tax + (math.min(income, hi) - lo) * b[i].rate end
    end
    return round2(tax)
end

local function flush()
    local batch = {}
    for cid, row in pairs(tracked) do
        if row.dirty then
            batch[#batch + 1] = { cid, round2(row.income), row.week_start }
            row.dirty = false
        end
    end
    for _, b in ipairs(batch) do
        q("INSERT INTO jrs_income_tax (charidentifier, income, week_start) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE income = VALUES(income), week_start = VALUES(week_start)", b)
    end
end

-- take `amount` from the bank (richest account first), returns how much was taken
local function takeFromBank(charId, amount)
    local taken = 0
    local accts = q("SELECT id, money FROM jrs_bank_users WHERE charidentifier = ? AND status = 'active' ORDER BY money DESC", { charId })
    for _, a in ipairs(accts or {}) do
        local need = round2(amount - taken)
        if need <= 0.004 then break end
        local take = round2(math.min(tonumber(a.money) or 0, need))
        if take > 0 then
            local res = q("UPDATE jrs_bank_users SET money = money - ? WHERE id = ? AND money >= ? AND status = 'active'", { take, a.id, take })
            if res and (tonumber(res.affectedRows) or 0) > 0 then taken = round2(taken + take) end
        end
    end
    return taken
end

local function cashOf(charId, src)
    if src then
        local ch = Character and PlayerData[src] and (jrsCore.GetCharacter and jrsCore.GetCharacter(src))
        if ch then return tonumber(ch.money) or 0 end
    end
    local r = q("SELECT money FROM jrs_characters WHERE charidentifier = ? LIMIT 1", { charId })
    return r and r[1] and tonumber(r[1].money) or 0
end

local function takeCash(charId, src, amount)
    amount = round2(math.min(amount, cashOf(charId, src)))
    if amount <= 0 then return 0 end
    if src then
        if Character.removeCurrency(src, 0, amount) then return amount end
        return 0
    end
    local res = q("UPDATE jrs_characters SET money = money - ? WHERE charidentifier = ? AND money >= ?", { amount, charId, amount })
    if res and (tonumber(res.affectedRows) or 0) > 0 then return amount end
    return 0
end

local function settle(charId, row)
    local src = onlineSource(charId)
    local incomeTax = JRSIncomeTax.Calc(row.income)
    local paidIncome = 0
    if incomeTax > 0 then
        paidIncome = takeFromBank(charId, incomeTax)
        if paidIncome < incomeTax then
            paidIncome = round2(paidIncome + takeCash(charId, src, incomeTax - paidIncome))
        end
    end
    local cashTax = 0
    local cash = cashOf(charId, src)
    if cash > Cfg.CarriedCashExempt and Cfg.CarriedCashRate > 0 then
        cashTax = takeCash(charId, src, round2(cash * Cfg.CarriedCashRate))
    end
    if src and (paidIncome > 0 or cashTax > 0) then
        TriggerClientEvent('jrs_notify:show', src, {
            text = ((JRS_AR.text_131cf7dc8e31065d)):format(paidIncome, row.income, cashTax),
            type = 'info', duration = 9000, title = (JRS_AR.text_9223fa843b21210e), source = 'jrs_core',
        })
    end
    row.income = 0
    row.week_start = os.time()
    row.dirty = true
end

local function settleDue()
    if not ready then return end
    -- make sure every character has a weekly cycle (so carried-cash tax applies to everyone)
    q("INSERT IGNORE INTO jrs_income_tax (charidentifier, income, week_start) SELECT charidentifier, 0, UNIX_TIMESTAMP() FROM jrs_characters")
    local rows = q("SELECT charidentifier, income, week_start FROM jrs_income_tax WHERE week_start <= ?", { os.time() - Cfg.IntervalDays * 86400 }) or {}
    for _, r in ipairs(rows) do
        local cid = tonumber(r.charidentifier)
        local row = tracked[cid]
        if not row then
            row = { income = tonumber(r.income) or 0, week_start = tonumber(r.week_start) or os.time() }
            tracked[cid] = row
        end
        if os.time() - row.week_start >= Cfg.IntervalDays * 86400 then
            local ok, err = pcall(settle, cid, row)
            if not ok then print(('^1[jrs_core][income-tax] settle failed for %s: %s^0'):format(tostring(cid), tostring(err))) end
        end
        Wait(50)
    end
    flush()
end

CreateThread(function()
    Wait(8000)
    q([[CREATE TABLE IF NOT EXISTS jrs_income_tax (
          charidentifier INT NOT NULL,
          income DECIMAL(14,2) NOT NULL DEFAULT 0,
          week_start INT NOT NULL,
          PRIMARY KEY (charidentifier)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]])
    local rows = q("SELECT charidentifier, income, week_start FROM jrs_income_tax") or {}
    for _, r in ipairs(rows) do
        tracked[tonumber(r.charidentifier)] = { income = tonumber(r.income) or 0, week_start = tonumber(r.week_start) or os.time() }
    end
    ready = true
    local lastSettle = 0
    while true do
        Wait(Cfg.FlushSeconds * 1000)
        flush()
        if os.time() - lastSettle >= Cfg.SettleCheckMinutes * 60 then
            lastSettle = os.time()
            local ok, err = pcall(settleDue)
            if not ok then print('^1[jrs_core][income-tax] settleDue failed: ' .. tostring(err) .. '^0') end
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then pcall(flush) end
end)
