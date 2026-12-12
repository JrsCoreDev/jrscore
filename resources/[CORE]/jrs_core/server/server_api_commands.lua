-- JRS server runtime; sections execute in manifest order.

-- Source section: server/version.lua
do
-- jrs_core - startup banner + version reporting.
--
-- Two jobs:
--   1. Print the jrs_core banner AFTER every resource has finished starting, so it is
--      the last thing in the boot log instead of being buried mid-boot.
--   2. Report the version of every jrs_core resource (read from each fxmanifest's
--      `version`) and, when a remote manifest is configured, say whether each
--      one is up to date.
--
-- Version source of truth: each resource's own fxmanifest `version` field, plus
-- `versions.json` in this resource, which lists the expected/latest versions.

local BOOT_SETTLE_MS = 2500   -- print once no new resource has started for this long
local lastResourceStart = 0
local reported = false

local function isJrsResource(name)
    name = tostring(name or ''):lower()
    return name:find('jrs', 1, true) ~= nil
end

local function resourceVersion(name)
    local ok, ver = pcall(GetResourceMetadata, name, 'version', 0)
    if ok and ver and tostring(ver) ~= '' then return tostring(ver) end
    return '--'
end

-- Collect { name = version } for every started jrs_core resource.
local function collectVersions()
    local list = {}
    for i = 0, GetNumResources() - 1 do
        local name = GetResourceByFindIndex(i)
        if name and isJrsResource(name) and GetResourceState(name) == 'started' then
            list[#list + 1] = { name = name, version = resourceVersion(name) }
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

JRSVersions = JRSVersions or {}

-- Expected versions, loaded from versions.json in this resource. Any resource
-- listed there whose live version differs is reported as out of date.
local function loadExpected()
    local raw = LoadResourceFile(GetCurrentResourceName(), 'versions.json')
    if not raw or raw == '' then return {} end
    local ok, decoded = pcall(json.decode, raw)
    if not ok or type(decoded) ~= 'table' then return {} end
    return type(decoded.resources) == 'table' and decoded.resources or decoded
end

local function printBanner()
-- jrs_core startup banner (kept intentionally; fully green).
print("^2")
print("^2╔══════════════════════════════════════════════════════════════════════╗")
print("^2║                                                                      ║")
print("^2║     ██╗ ██████╗  ███████╗        ██████╗ ██████╗ ██████╗ ███████╗    ║")
print("^2║     ██║ ██╔══██╗ ██╔════╝       ██╔════╝██╔═══██╗██╔══██╗██╔════╝    ║")
print("^2║     ██║ ██████╔╝ ███████╗       ██║     ██║   ██║██████╔╝█████╗      ║")
print("^2║██   ██║ ██╔══██╗ ╚════██║       ██║     ██║   ██║██╔══██╗██╔══╝      ║")
print("^2║╚█████╔╝ ██║  ██║ ███████║       ╚██████╗╚██████╔╝██║  ██║███████╗    ║")
print("^2║ ╚════╝  ╚═╝  ╚═╝ ╚══════╝        ╚═════╝ ╚═════╝ ╚═╝  ╚═╝╚══════╝    ║")
print("^2║                                                                      ║")
print("^2╠═══════════════════════════[ SYSTEM READY ]═══════════════════════════╣")
print("^2║                         J-R-S FRAMEWORK                              ║")
print("^2╚══════════════════════════════════════════════════════════════════════╝")
print("^2")
end

-- Compare two version strings numerically, segment by segment. A plain string
-- compare cannot tell "1.10.0" from "1.9.0", and cannot tell whether a mismatch
-- means behind or ahead. Any trailing suffix (-beta, -jrs-radio-slot) is ignored
-- for ordering; only the numeric segments decide.
-- Returns -1 when a < b, 0 when equal, 1 when a > b.
local function compareVersions(a, b)
    local av, bv = {}, {}
    for n in tostring(a or ''):gmatch('%d+') do av[#av + 1] = tonumber(n) end
    for n in tostring(b or ''):gmatch('%d+') do bv[#bv + 1] = tonumber(n) end

    for i = 1, math.max(#av, #bv) do
        local x, y = av[i] or 0, bv[i] or 0
        if x ~= y then return x < y and -1 or 1 end
    end
    return 0
end

local function printVersionReport()
    local list = collectVersions()
    local expected = loadExpected()
    JRSVersions.list = list
    JRSVersions.expected = expected

    local outdated, ahead, unknown = 0, 0, 0

    -- One line per resource, in the familiar "IS UP TO DATE!" style.
    for _, entry in ipairs(list) do
        local want = expected[entry.name]
        if want == nil then
            unknown = unknown + 1
            print(('VERSION: ^3%s^7 ^2v%s^7 ^3IS NOT REGISTERED^7 (add it to versions.json)')
                :format(entry.name, entry.version))
        elseif tostring(want) == entry.version then
            print(('VERSION: ^3%s^7 ^2v%s^7 ^2IS UP TO DATE!^7'):format(entry.name, entry.version))
        elseif compareVersions(entry.version, want) > 0 then
            -- Installed is NEWER than the registry: an updated resource whose
            -- versions.json entry was not bumped, not an out-of-date one.
            ahead = ahead + 1
            print(('VERSION: ^3%s^7 ^2v%s^7 ^3IS NEWER THAN THE REGISTRY^7 (versions.json still says ^3v%s^7 - bump it)')
                :format(entry.name, entry.version, tostring(want)))
        else
            outdated = outdated + 1
            print(('VERSION: ^3%s^7 ^2v%s^7 ^1IS OUTDATED!^7 (latest ^2v%s^7)')
                :format(entry.name, entry.version, tostring(want)))
        end
    end

    print(('^2[jrs_core] %s resources checked | %s outdated | %s ahead of registry | %s unregistered^7')
        :format(#list, outdated, ahead, unknown))
end

-- Any resource starting pushes the report back, so it always lands last.
AddEventHandler('onResourceStart', function()
    lastResourceStart = GetGameTimer()
end)

CreateThread(function()
    lastResourceStart = GetGameTimer()
    while true do
        Wait(500)
        if not reported and (GetGameTimer() - lastResourceStart) >= BOOT_SETTLE_MS then
            reported = true
            printBanner()
            printVersionReport()
        end
    end
end)

exports('GetResourceVersions', function()
    return JRSVersions.list or collectVersions()
end)

exports('GetResourceVersion', function(resourceName)
    return resourceVersion(tostring(resourceName or ''))
end)
end

-- Source section: server/api.lua
do
-- Internal core API builder. The public server export is registered once at
-- the end of this file as getCoreApi.
local function buildCoreAPI()
    local api = {}

    api.getCharacter = function(source)
        source = tonumber(source)
        if not source or source <= 0 then return nil end
        if jrsCore and type(jrsCore.GetCharacter) == 'function' then
            return jrsCore.GetCharacter(source)
        end
        return nil
    end

    api.NotifyClientRightTip = function(source, text, duration)
        api.NotifyRightTip(source, text, duration)
    end
    api.NotifyRightTip = function(source, text, duration)
        TriggerClientEvent('jrs_core:sendRightTipNotification', source, text, duration)
    end
    api.NotifyLeft = function(source, firsttext, secondtext, dict, icon, duration, color)
        TriggerClientEvent('jrs_core:sendLeftNotification', source, firsttext, secondtext, dict, icon, duration, color)
    end
    api.NotifyTip = function(source, text, duration)
        TriggerClientEvent('jrs_core:sendTipNotification', source, text, duration)
    end
    api.NotifyTop = function(source, text, location, duration)
        TriggerClientEvent('jrs_core:sendTopNotification', source, text, location, duration)
    end
    api.NotifyObjective = function(source, text, duration)
        TriggerClientEvent('jrs_core:sendBottomTipNotification', source, text, duration)
    end
    api.NotifySimpleTop = function(source, title, subtitle, duration)
        TriggerClientEvent('jrs_core:sendSimpleTopNotification', source, title, subtitle, duration)
    end
    api.NotifyAdvanced = function(source, text, dict, icon, textColor, duration, quality)
        TriggerClientEvent('jrs_core:sendAdvancedRightNotification', source, text, dict, icon, textColor, duration, quality)
    end
    api.NotifyAvanced = function(source, ...)
        api.NotifyAdvanced(source, ...)
    end
    api.NotifyBasicTop = function(source, text, duration)
        TriggerClientEvent('jrs_core:sendBasicTopNotification', source, text, duration)
    end
    api.NotifyCenter = function(source, text, duration)
        TriggerClientEvent('jrs_core:sendSimpleCenterNotification', source, text, duration)
    end
    api.NotifyBottomRight = function(source, text, duration)
        TriggerClientEvent('jrs_core:sendBottomRightNotification', source, text, duration)
    end
    api.NotifyFail = function(source, title, subtitle, duration)
        TriggerClientEvent('jrs_core:sendFailMissionNotification', source, title, subtitle, duration)
    end
    api.NotifyDead = function(source, title, audioRef, audioName, duration)
        TriggerClientEvent('jrs_core:sendDeadPlayerNotification', source, title, audioRef, audioName, duration)
    end
    api.NotifyUpdate = function(source, title, message, duration)
        TriggerClientEvent('jrs_core:sendMissionUpdateNotification', source, title, message, duration)
    end
    api.NotifyWarning = function(source, title, message, audioRef, audioName, duration)
        TriggerClientEvent('jrs_core:sendWarningNotification', source, title, message, audioRef, audioName, duration)
    end
    api.NotifyLeftRank = function(source, title, subtitle, dict, icon, duration, color)
        TriggerClientEvent('jrs_core:sendLeftRankNotification', source, title, subtitle, dict, icon, duration, color)
    end

    local function getCurrencyBalance(character, currency)
        if type(character) ~= 'table' then return nil end
        if currency == 0 then return tonumber(character.money) end
        if currency == 1 then return tonumber(character.gold) end
        if currency == 2 then return tonumber(character.rol) end
        if currency == 3 then return tonumber(character.dirtymoney) end
        return nil
    end

    -- When jrs_core's in-memory character object is not available (the readiness
    -- gate reports false), fall back to reading/writing the balance straight on the
    -- canonical `characters` row. This keeps money transfers/purchases working even
    -- when the selected character has not been re-marked ready. It never guesses
    -- between several characters: it trusts the server-set state id, otherwise a
    -- single unambiguous row for this account.
    local CURRENCY_COLUMNS = { [0] = 'money', [1] = 'gold', [2] = 'rol', [3] = 'dirtymoney' }

    local function resolveDbCharId(source)
        source = tonumber(source)
        if not source or GetPlayerName(source) == nil then return nil end
        local identifiers, seen = {}, {}
        local function add(v)
            if type(v) ~= 'string' then return end
            v = v:gsub('^%s+', ''):gsub('%s+$', '')
            if v ~= '' and not seen[v] then seen[v] = true; identifiers[#identifiers + 1] = v end
        end
        if type(GetPlayerIdentifierByType) == 'function' then
            for _, idType in ipairs({ 'steam', 'license', 'license2', 'fivem' }) do
                local ok, value = pcall(GetPlayerIdentifierByType, source, idType)
                if ok then add(value) end
            end
        end
        for _, value in ipairs(GetPlayerIdentifiers(source) or {}) do add(value) end
        if #identifiers == 0 then return nil end

        local placeholders = string.rep('?,', #identifiers - 1) .. '?'

        local activeCharId
        local stateP, stateV = pcall(function()
            local p = Player(source)
            return p and p.state and (p.state.CharacterId or p.state.charId) or nil
        end)
        if stateP then
            local v = tonumber(stateV)
            if v and v > 0 then activeCharId = math.floor(v) end
        end

        if activeCharId then
            local params = { activeCharId }
            for i = 1, #identifiers do params[#params + 1] = identifiers[i] end
            local ok, rows = pcall(function()
                return Citizen.Await(exports.oxmysql:fetch(
                    'SELECT `charidentifier` FROM `jrs_characters` WHERE `charidentifier` = ? AND `identifier` IN ('..placeholders..') LIMIT 1',
                    params))
            end)
            if ok and rows and rows[1] and tonumber(rows[1].charidentifier) then
                return tonumber(rows[1].charidentifier)
            end
        end

        local ok, rows = pcall(function()
            return Citizen.Await(exports.oxmysql:fetch(
                'SELECT `charidentifier` FROM `jrs_characters` WHERE `identifier` IN ('..placeholders..') LIMIT 2',
                identifiers))
        end)
        if ok and rows and #rows == 1 and tonumber(rows[1].charidentifier) then
            return tonumber(rows[1].charidentifier)
        end
        return nil
    end

    local function dbSetCurrency(source, currency, quantity, add)
        local charid = resolveDbCharId(source)
        if not charid then
            print(('^1[jrs_core][MONEY-DB] source=%s currency=%s %s amount=%s -> FAILED (could not resolve charid)^0'):format(
                tostring(source), tostring(currency), (add and 'ADD' or 'REMOVE'), tostring(quantity or 0)))
            return false
        end
        local column = CURRENCY_COLUMNS[currency]
        if not column then
            print(('^1[jrs_core][MONEY-DB] source=%s currency=%s -> FAILED (unknown currency type)^0'):format(tostring(source), tostring(currency)))
            return false
        end
        local ok, rows = pcall(function()
            return Citizen.Await(exports.oxmysql:fetch(
                'SELECT `'..column..'` FROM `jrs_characters` WHERE `charidentifier` = ? LIMIT 1', { charid }))
        end)
        if not ok or not rows or not rows[1] then
            print(('^1[jrs_core][MONEY-DB] source=%s charid=%s currency=%s -> FAILED (no row)^0'):format(
                tostring(source), tostring(charid), tostring(currency)))
            return false
        end
        local balance = tonumber(rows[1][column]) or 0
        if add == false then
            if balance < quantity then
                print(('^1[jrs_core][MONEY-DB] source=%s charid=%s %s=%.2f amount=%s -> FAILED (not enough)^0'):format(
                    tostring(source), tostring(charid), tostring(column), balance, tostring(quantity)))
                return false
            end
            balance = balance - quantity
        else
            balance = balance + quantity
        end
        local updOk = pcall(function()
            return Citizen.Await(exports.oxmysql:execute(
                'UPDATE `jrs_characters` SET `'..column..'` = ? WHERE `charidentifier` = ?', { balance, charid }))
        end)
        if updOk == true then
            print(('^2[jrs_core][MONEY-DB] source=%s charid=%s %s %.2f -> %.2f (%s %.2f) OK^0'):format(
                tostring(source), tostring(charid), tostring(column),
                (tonumber(rows[1][column]) or 0), balance, (add and '+' or '-'), quantity))
            return true
        end
        print(('^1[jrs_core][MONEY-DB] source=%s charid=%s %s -> FAILED (update error)^0'):format(
            tostring(source), tostring(charid), tostring(column)))
        return false
    end

    api.addMoney = function(source, currency, quantity)
        source, currency, quantity = tonumber(source), tonumber(currency), tonumber(quantity)
        if not source or source <= 0 or currency == nil or not quantity or quantity <= 0 then return false end
        -- Identity gate: no script can add money for a source with no loaded
        -- character identity.
        if not jrsCore.IsCharacterReady(source) then
            print(('^1[jrs_core][MONEY] source=%s ADD %.2f c=%s BLOCKED (no loaded identity)^0'):format(
                tostring(source), quantity, tostring(currency)))
            return false
        end
        if Character and type(Character.addCurrency) == 'function' and type(api.getCharacter(source)) == 'table' then
            local r = Character.addCurrency(source, currency, quantity) == true
            if r == false then
                print(('^1[jrs_core][MONEY] source=%s ADD %.2f c=%s -> live addCurrency failed, using DB fallback^0'):format(
                    tostring(source), quantity, tostring(currency)))
            end
            return r == true and r or dbSetCurrency(source, currency, quantity, true)
        end
        print(('^3[jrs_core][MONEY] source=%s ADD %.2f c=%s -> character not ready, DB fallback^0'):format(
            tostring(source), quantity, tostring(currency)))
        return dbSetCurrency(source, currency, quantity, true)
    end
    api.removeMoney = function(source, currency, quantity)
        source, currency, quantity = tonumber(source), tonumber(currency), tonumber(quantity)
        if not source or source <= 0 or currency == nil or not quantity or quantity <= 0 then return false end
        -- Identity gate: no money can be spent for a source with no loaded
        -- character identity.
        if not jrsCore.IsCharacterReady(source) then
            print(('^1[jrs_core][MONEY] source=%s REMOVE %.2f c=%s BLOCKED (no loaded identity)^0'):format(
                tostring(source), quantity, tostring(currency)))
            return false
        end
        if Character and type(Character.removeCurrency) == 'function' and type(api.getCharacter(source)) == 'table' then
            local balance = getCurrencyBalance(api.getCharacter(source), currency)
            -- A loaded character's live balance is authoritative: the DB row is
            -- overwritten from it on the next save, so charging a stale (higher)
            -- DB value here would hand out the purchase for free. Short is short.
            if balance ~= nil and balance < quantity then
                return false
            end
            if balance == nil then
                print(('^1[jrs_core][MONEY] source=%s REMOVE %.2f c=%s -> live balance %s unreadable, using DB fallback^0'):format(
                    tostring(source), quantity, tostring(currency), tostring(balance)))
                return dbSetCurrency(source, currency, quantity, false)
            end
            return Character.removeCurrency(source, currency, quantity) == true
        end
        print(('^3[jrs_core][MONEY] source=%s REMOVE %.2f c=%s -> character not ready, DB fallback^0'):format(
            tostring(source), quantity, tostring(currency)))
        return dbSetCurrency(source, currency, quantity, false)
    end
    api.setJob = function(source, job, grade)
        local changed, reason = Character.setJob(source, job, grade)
        if changed ~= true then return false, reason end
        TriggerClientEvent('jrs_core:getPlayerJob', source, { job = job, jobGrade = grade })
        return true
    end
    api.setGroup = function(source, group)
        return jrsCore.SetGroup(source, group)
    end
    api.setInstancePlayer = function(source, active)
        TriggerClientEvent('jrs:setInstancePlayer', source, active)
    end
    api.addNewCallBack = function(name, fn)
        if type(name) ~= 'string' or fn == nil then return false end
        if type(setCallbackResource) == 'function' then
            setCallbackResource(name, GetInvokingResource())
        end
        if type(addCallbackHandler) == 'function' then
            addCallbackHandler(name, function(cb, source, ...)
                local args = table.pack(...)
                local packed = table.pack(xpcall(function()
                    return fn(source, table.unpack(args, 1, args.n))
                end, function(err)
                    return debug.traceback(tostring(err), 2)
                end))
                if not packed[1] then
                    print(('^1[jrs_core] Callback "%s" failed: %s^0'):format(name, tostring(packed[2])))
                    cb(nil)
                    return
                end

                cb(table.unpack(packed, 2, packed.n))
            end)
            return true
        end
        return false
    end
    api.HealPlayer = function(source)
        TriggerClientEvent('jrs_core:healPlayer', source)
    end
    api.addxp = function(source, xp, reason, callback)
        return JRSXP.Add(source, xp, reason, callback)
    end
    api.addXP = api.addxp
    api.AddXP = api.addxp
    api.addXp = api.addxp
    api.removexp = function(source, xp, reason, callback)
        return JRSXP.Remove(source, xp, reason, callback)
    end
    api.removeXP = api.removexp
    api.RemoveXP = api.removexp
    api.removeXp = api.removexp
    api.setxp = function(source, xp, reason, callback)
        return JRSXP.Set(source, xp, reason, callback)
    end
    api.setXP = api.setxp
    api.SetXP = api.setxp
    api.setXp = api.setxp
    api.getxp = function(source)
        return JRSXP.GetSync(source)
    end
    api.getXP = api.getxp
    api.GetXP = api.getxp
    api.getXp = api.getxp
    api.getlevel = function(source)
        local data = JRSXP.GetSync(source)
        return data and math.max(1, math.floor(tonumber(data.level) or 1)) or 1, data
    end
    api.getLevel = api.getlevel
    api.GetLevel = api.getlevel
    api.getLvl = api.getlevel
    api.setlevel = function(source, level, reason, callback)
        return JRSXP.SetLevel(source, level, reason, callback)
    end
    api.setLevel = api.setlevel
    api.SetLevel = api.setlevel
    api.setLvl = api.setlevel
    api.addlevel = function(source, delta, reason, callback)
        return JRSXP.AddLevel(source, delta, reason, callback)
    end
    api.addLevel = api.addlevel
    api.AddLevel = api.addlevel
    api.addLvl = api.addlevel
    api.removelevel = function(source, delta, reason, callback)
        return JRSXP.RemoveLevel(source, delta, reason, callback)
    end
    api.removeLevel = api.removelevel
    api.RemoveLevel = api.removelevel
    api.removeLvl = api.removelevel
    api.getLevelData = function(totalXp)
        return Config.GetLevelData(totalXp)
    end
    api.GetLevelData = api.getLevelData
    api.getTotalXpForLevel = function(level)
        return Config.GetTotalXpForLevel(level)
    end
    api.GetTotalXpForLevel = api.getTotalXpForLevel

    return api
end

local function buildLegacyServerAPI()
    local serverApi = {}

    serverApi.GetTableLength = function(T)
        local count = 0
        for _ in pairs(T) do count = count + 1 end
        return count
    end
    -- Notifications
    serverApi.NotifyLeft = function(source, firsttext, secondtext, dict, icon, duration, color)
        TriggerClientEvent('jrs_core:sendLeftNotification', source, firsttext, secondtext, dict, icon, duration, color)
    end

    serverApi.NotifyTip = function(source, text, duration)
        TriggerClientEvent('jrs_core:sendTipNotification', source, text, duration)
    end

    serverApi.NotifyTop = function(source, text, location, duration)
        TriggerClientEvent('jrs_core:sendTopNotification', source, text, location, duration)
    end

    serverApi.NotifyRightTip = function(source, text, duration)
        TriggerClientEvent('jrs_core:sendRightTipNotification', source, text, duration)
    end

    serverApi.NotifyObjective = function(source, text, duration)
        TriggerClientEvent('jrs_core:sendBottomTipNotification', source, text, duration)
    end

    serverApi.NotifySimpleTop = function(source, title, subtitle, duration)
        TriggerClientEvent('jrs_core:sendSimpleTopNotification', source, title, subtitle, duration)
    end

    serverApi.NotifyAdvanced = function(source, text, dict, icon, text_color, duration, quality)
        TriggerClientEvent('jrs_core:sendAdvancedRightNotification', source, text, dict, icon, text_color, duration, quality)
    end

    serverApi.NotifyAvanced = function(source, text, dict, icon, text_color, duration, quality)
        serverApi.NotifyAdvanced(source, text, dict, icon, text_color, duration, quality)
    end

    serverApi.NotifyBasicTop = function(source, text, duration)
        TriggerClientEvent('jrs_core:sendBasicTopNotification', source, text, duration)
    end

    serverApi.NotifyCenter = function(source, text, duration)
        TriggerClientEvent('jrs_core:sendSimpleCenterNotification', source, text, duration)
    end

    serverApi.NotifyBottomRight = function(source, text, duration)
        TriggerClientEvent('jrs_core:sendBottomRightNotification', source, text, duration)
    end

    serverApi.NotifyFail = function(source, title, subtitle, duration)
        TriggerClientEvent('jrs_core:sendFailMissionNotification', source, title, subtitle, duration)
    end

    serverApi.NotifyDead = function(source, title, audioRef, audioName, duration)
        TriggerClientEvent('jrs_core:sendDeadPlayerNotification', source, title, audioRef, audioName, duration)
    end

    serverApi.NotifyUpdate = function(source, utitle, umsg, duration)
        serverApi.NotifyWarning(source, utitle, umsg, nil, nil, duration)
    end

    serverApi.NotifyWarning = function(source, title, msg, audioRef, audioName, duration)
        TriggerClientEvent('jrs_core:sendWarningNotification', source, title, msg, audioRef, audioName, duration)
    end

    serverApi.NotifyLeftRank = function(source, title, subtitle, dict, icon, duration, color)
        TriggerClientEvent('jrs_core:sendLeftRankNotification', source, title, subtitle, dict, icon, duration, color)
    end -- End of notifications

    serverApi.loaded = function(source)
        return PlayerData[source] ~= nil
    end

    serverApi.getIdentifier = function(source)
        return PlayerData[tonumber(source)] and PlayerData[tonumber(source)].identifier or nil
    end

    serverApi.getCharacterIdentifier = function(source)
        return PlayerData[tonumber(source)] and PlayerData[tonumber(source)].charIdentifier or nil
    end

    serverApi.getGender = function(source)
        return PlayerData[tonumber(source)] and PlayerData[tonumber(source)].gender or nil
    end

    serverApi.getDob = function(source)
        return PlayerData[tonumber(source)] and PlayerData[tonumber(source)].dob or nil
    end

    serverApi.getGroup = function(source)
        return jrsCore.GetGroup(tonumber(source))
    end

    serverApi.setGroup = function(source, group)
        return jrsCore.SetGroup(tonumber(source), group)
    end

    serverApi.getClan = function(source)
        return PlayerData[tonumber(source)] and PlayerData[tonumber(source)].clan or nil
    end

    serverApi.setClan = function(source, clan)
        PlayerData[source].clan = clan
    end

    serverApi.getFirstName = function(source)
        return PlayerData[tonumber(source)] and PlayerData[tonumber(source)].firstname or nil
    end

    serverApi.getLastName = function(source)
        return PlayerData[tonumber(source)] and PlayerData[tonumber(source)].lastname or nil
    end

    serverApi.getJob = function(source)
        source = tonumber(source)
        if PlayerData[source] then
            return PlayerData[source].job
        end
        local user = jrsCore.getUser(source)
        return user and user.getUsedCharacter and user.getUsedCharacter.job or nil
    end

    serverApi.setJob = function(source, job, grade)
        source = tonumber(source)
        if not source or not job then return false end

        local user = jrsCore.getUser(source)
        if not user or not user.getUsedCharacter then return false end

        local character = user.getUsedCharacter
        grade = tonumber(grade) or tonumber(character.jobgrade) or 0
        local changed, reason = character.setJob(source, job, grade)
        if changed ~= true then return false, reason end

        if PlayerData[source] then
            PlayerData[source].job = job
            PlayerData[source].jobGrade = grade
        end
        return true
    end

    serverApi.getJobGrade = function(source)
        source = tonumber(source)
        if PlayerData[source] then
            return PlayerData[source].jobGrade
        end
        local user = jrsCore.getUser(source)
        return user and user.getUsedCharacter and user.getUsedCharacter.jobgrade or nil
    end

    serverApi.setJobGrade = function(source, grade)
        source = tonumber(source)
        grade = tonumber(grade)
        if not source or grade == nil then return false end

        local user = jrsCore.getUser(source)
        if not user or not user.getUsedCharacter then return false end

        local character = user.getUsedCharacter
        local changed, reason = character.setJob(source, character.job, grade)
        if changed ~= true then return false, reason end

        if PlayerData[source] then
            PlayerData[source].jobGrade = grade
        end
        return true
    end

    -- These delegate to the authoritative currency path so balances written
    -- through the legacy API actually reach the `characters` table.
    serverApi.getAccount = function(source, currency_type)
        return jrsCore.getAccount(tonumber(source), currency_type)
    end

    serverApi.addAccount = function(source, currency_type, quantity)
        return jrsCore.addAccount(tonumber(source), currency_type, quantity)
    end

    serverApi.removeAccount = function(source, currency_type, quantity)
        return jrsCore.removeAccount(tonumber(source), currency_type, quantity)
    end

    serverApi.getLastSavedLocation = function(source)
        local src = tonumber(source)
        local stored = src and PlayerData[src] and PlayerData[src].coords or nil

        if type(stored) == 'table' then return stored end
        if type(stored) ~= 'string' or stored == '' then return nil end

        local ok, decoded = pcall(json.decode, stored)
        if ok and type(decoded) == 'table' then return decoded end
        return nil
    end

    serverApi.saveLocation = function(source, coords, heading)
        local src = tonumber(source)
        if not src then return false end

        local newCoords
        if coords then
            newCoords = { x = coords.x, y = coords.y, z = coords.z, heading = tonumber(heading) }
        else
            local playerPed = GetPlayerPed(src)
            local pedCoords, pedHeading = GetEntityCoords(playerPed), GetEntityHeading(playerPed)
            newCoords = { x = pedCoords.x, y = pedCoords.y, z = pedCoords.z, heading = pedHeading }
        end

        if not tonumber(newCoords.x) or not tonumber(newCoords.y) or not tonumber(newCoords.z) then
            return false
        end

        -- PlayerData.coords mirrors the `characters.coords` column, which is a
        -- JSON string. Storing a raw table here used to break every later
        -- getLastSavedLocation call for that player.
        if PlayerData[src] then
            PlayerData[src].coords = json.encode(newCoords)
        end

        return jrsCore.SaveCharacterCoords(src, newCoords) == true
    end

    serverApi.saveCharacter = function(source)
        local src = tonumber(source)
        if not src then return false end

        local character = jrsCore.GetCharacter and jrsCore.GetCharacter(src) or nil
        if type(character) ~= 'table' then return false end

        -- Persist the parts of the character that are held in memory: meta and
        -- the current world position.
        if character.identifier ~= nil and character.charIdentifier ~= nil and character.meta ~= nil then
            exports.oxmysql:execute(
                "UPDATE jrs_characters SET meta = @meta WHERE identifier = @identifier AND charidentifier = @charidentifier",
                {
                    identifier = character.identifier,
                    charidentifier = character.charIdentifier,
                    meta = type(character.meta) == 'table' and json.encode(character.meta) or character.meta
                }
            )
        end

        return serverApi.saveLocation(src)
    end

    serverApi.GetJobPlayers = function(job)
        local data       = { players = {}, count = 0 }
        local playerList = GetPlayers()

		for index, player in pairs(playerList) do
            player = tonumber(player)
            if PlayerData[player] and PlayerData[player].job == job then
                data.count = data.count + 1
                table.insert(data.players, { source = player } )
            end

        end

        return data

    end



    serverApi.GetPlayers = function()
        local data       = { players = {}, count = 0 }
        local playerList = GetPlayers()

		for index, player in pairs(playerList) do

            player = tonumber(player)
            
            if PlayerData[player] then

                data.count = data.count + 1
                table.insert(data.players, { source = player } )
            end

        end

        return data

    end

    return serverApi
end

-- ============================================================
-- Callback system for external scripts
-- Usage: TriggerEvent("jrs_core:ExecuteServerCallBack", name, callback, data)
-- ============================================================

local CoreAPI = buildCoreAPI()

-- NOTIFICATIONS
CoreAPI.addNewCallBack("jrs:notifyRightTip", function(source, data)
    CoreAPI.NotifyRightTip(source, data.text, data.duration or 3000)
end)

CoreAPI.addNewCallBack("jrs:notifyLeft", function(source, data)
    CoreAPI.NotifyLeft(source, data.firstText, data.secondText, data.dict, data.icon, data.duration, data.color)
end)

CoreAPI.addNewCallBack("jrs:notifyTop", function(source, data)
    CoreAPI.NotifyTop(source, data.text, data.location, data.duration)
end)

CoreAPI.addNewCallBack("jrs:notifyWarning", function(source, data)
    CoreAPI.NotifyWarning(source, data.title, data.msg, data.audioRef, data.audioName, data.duration)
end)

CoreAPI.addNewCallBack("jrs:notifyCenter", function(source, data)
    CoreAPI.NotifyCenter(source, data.text, data.duration)
end)

CoreAPI.addNewCallBack("jrs:notifyFail", function(source, data)
    CoreAPI.NotifyFail(source, data.title, data.subtitle, data.duration)
end)

-- PLAYER DATA
CoreAPI.addNewCallBack("jrs:getPlayerData", function(source, data)
    local target = source
    if data and data.source then target = tonumber(data.source) end
    if not PlayerData[target] then return {} end
    local xPlayer = PlayerData[target]
    return {
        source = target,
        identifier = xPlayer.identifier,
        charIdentifier = tonumber(xPlayer.charIdentifier),
        firstname = xPlayer.firstname,
        lastname = xPlayer.lastname,
        gender = xPlayer.gender,
        dob = xPlayer.dob,
        job = xPlayer.job,
        jobGrade = xPlayer.jobGrade,
        group = xPlayer.group or "user",
        money = xPlayer.account and tonumber(xPlayer.account[0]) or 0,
        gold = xPlayer.account and tonumber(xPlayer.account[1]) or 0,
        rol = xPlayer.account and tonumber(xPlayer.account[2]) or 0,
        dirtymoney = xPlayer.account and tonumber(xPlayer.account[3]) or 0,
        blackmoney = xPlayer.account and tonumber(xPlayer.account[3]) or 0, -- compatibility alias for Dirty Money
        xp = tonumber(xPlayer.xp) or 0,
        identityId = xPlayer.identity_id,
        defaultWeapon = xPlayer.default_weapon,
        inventoryMaxWeight = xPlayer.inventory_capacity,
    }
end)

CoreAPI.addNewCallBack("jrs:getPlayerInfo", function(source, data)
    if not PlayerData[source] then return {} end
    return {
        firstname = PlayerData[source].firstname,
        lastname = PlayerData[source].lastname,
        job = PlayerData[source].job,
        jobGrade = PlayerData[source].jobGrade,
        group = PlayerData[source].group or "user",
    }
end)

-- MONEY / CURRENCY
CoreAPI.addNewCallBack("jrs:addMoney", function(source, data)
    if not data.amount or data.amount <= 0 then return { success = false, error = _U('err_invalid_amount') } end
    local User = jrsCore.getUser(source)
    if not User then return { success = false, error = _U('err_user_not_found') } end
    User.getUsedCharacter.addCurrency(source, 0, data.amount)
    return { success = true }
end)

CoreAPI.addNewCallBack("jrs:removeMoney", function(source, data)
    if not data.amount or data.amount <= 0 then return { success = false, error = _U('err_invalid_amount') } end
    local User = jrsCore.getUser(source)
    if not User then return { success = false, error = _U('err_user_not_found') } end
    User.getUsedCharacter.removeCurrency(source, 0, data.amount)
    return { success = true }
end)

CoreAPI.addNewCallBack("jrs:addGold", function(source, data)
    if not data.amount or data.amount <= 0 then return { success = false, error = _U('err_invalid_amount') } end
    local User = jrsCore.getUser(source)
    if not User then return { success = false, error = _U('err_user_not_found') } end
    User.getUsedCharacter.addCurrency(source, 1, data.amount)
    return { success = true }
end)

CoreAPI.addNewCallBack("jrs:removeGold", function(source, data)
    if not data.amount or data.amount <= 0 then return { success = false, error = _U('err_invalid_amount') } end
    local User = jrsCore.getUser(source)
    if not User then return { success = false, error = _U('err_user_not_found') } end
    User.getUsedCharacter.removeCurrency(source, 1, data.amount)
    return { success = true }
end)

CoreAPI.addNewCallBack("jrs:addDirtyMoney", function(source, data)
    if not data.amount or data.amount <= 0 then return { success = false, error = _U('err_invalid_amount') } end
    local User = jrsCore.getUser(source)
    if not User then return { success = false, error = _U('err_user_not_found') } end
    User.getUsedCharacter.addCurrency(source, 3, data.amount)
    return { success = true }
end)

CoreAPI.addNewCallBack("jrs:removeDirtyMoney", function(source, data)
    if not data.amount or data.amount <= 0 then return { success = false, error = _U('err_invalid_amount') } end
    local User = jrsCore.getUser(source)
    if not User then return { success = false, error = _U('err_user_not_found') } end
    local balance = tonumber(User.getUsedCharacter.dirtymoney) or 0
    if balance < data.amount then return { success = false, error = _U('err_invalid_amount') } end
    User.getUsedCharacter.removeCurrency(source, 3, data.amount)
    return { success = true }
end)

CoreAPI.addNewCallBack("jrs:getBalance", function(source, data)
    local character = jrsCore.GetCharacter(tonumber(source))
    if not character then return { money = 0, gold = 0, rol = 0, dirtymoney = 0, blackmoney = 0 } end
    local dirtymoney = tonumber(character.dirtymoney) or 0
    return {
        money = tonumber(character.money) or 0,
        gold = tonumber(character.gold) or 0,
        rol = tonumber(character.rol) or 0,
        dirtymoney = dirtymoney,
        blackmoney = dirtymoney,
    }
end)

-- JOB
CoreAPI.addNewCallBack("jrs:setPlayerJob", function(source, data)
    if not data.job then return { success = false, error = _U('err_job_required') } end
    CoreAPI.setJob(source, data.job, data.grade or 0)
    return { success = true }
end)

CoreAPI.addNewCallBack("jrs:getPlayerJob", function(source, data)
    if not PlayerData[source] then return {} end
    return { job = PlayerData[source].job, grade = PlayerData[source].jobGrade }
end)

-- GROUP
CoreAPI.addNewCallBack("jrs:setPlayerGroup", function(source, data)
    -- Group mutation is server-only. A client-accessible setter would allow
    -- privilege escalation to admin/owner. Use exports.jrs_core:getCoreApi()
    -- from a trusted server resource instead.
    return { success = false, error = 'server_only' }
end)

CoreAPI.addNewCallBack("jrs:getPlayerGroup", function(source, data)
    return jrsCore.GetGroup(source) or "user"
end)

-- INVENTORY ITEMS
CoreAPI.addNewCallBack("jrs:addItem", function(source, data)
    if not data.item then return { success = false, error = _U('err_item_required') } end
    local count = data.count or 1
    local User = jrsCore.getUser(source)
    if not User then return { success = false, error = _U('err_user_not_found') } end
    local Character = User.getUsedCharacter
    local inv = json.decode(Character.inventory) or {}
    table.insert(inv, { itemId = math.random(1, 76062001718755), item = data.item, count = count, metadata = data.metadata or {} })
    Character.inventory = json.encode(inv)
    exports.oxmysql:execute("UPDATE jrs_characters SET inventory = @inventory WHERE identifier = @identifier AND charidentifier = @charidentifier",
        { identifier = Character.identifier, charidentifier = Character.charIdentifier, inventory = Character.inventory })
    return { success = true }
end)

CoreAPI.addNewCallBack("jrs:removeItem", function(source, data)
    if not data.item then return { success = false, error = _U('err_item_required') } end
    local count = data.count or 1
    local User = jrsCore.getUser(source)
    if not User then return { success = false, error = _U('err_user_not_found') } end
    local Character = User.getUsedCharacter
    local inv = json.decode(Character.inventory) or {}
    local removed = 0
    for i = #inv, 1, -1 do
        if inv[i].item == data.item and removed < count then
            local toRemove = math.min(inv[i].count, count - removed)
            inv[i].count = inv[i].count - toRemove
            removed = removed + toRemove
            if inv[i].count <= 0 then table.remove(inv, i) end
        end
    end
    Character.inventory = json.encode(inv)
    exports.oxmysql:execute("UPDATE jrs_characters SET inventory = @inventory WHERE identifier = @identifier AND charidentifier = @charidentifier",
        { identifier = Character.identifier, charidentifier = Character.charIdentifier, inventory = Character.inventory })
    return { success = true, removed = removed }
end)

CoreAPI.addNewCallBack("jrs:getInventory", function(source, data)
    if GetResourceState('jrs_inventory') ~= 'started' then return {} end
    local ok, result = pcall(function() return exports.jrs_inventory:getUserInventory(tonumber(source)) end)
    return ok and type(result) == 'table' and result or {}
end)

CoreAPI.addNewCallBack("jrs:hasItem", function(source, data)
    if type(data) ~= 'table' or not data.item then return { has = false, total = 0 } end
    if GetResourceState('jrs_inventory') ~= 'started' then return { has = false, total = 0 } end
    local ok, total = pcall(function() return exports.jrs_inventory:getItemCount(tonumber(source), tostring(data.item)) end)
    total = ok and (tonumber(total) or 0) or 0
    return { has = total >= math.max(1, math.floor(tonumber(data.count) or 1)), total = total }
end)

-- WEAPONS
CoreAPI.addNewCallBack("jrs:giveWeapon", function(source, data)
    if not data.weapon then return { success = false, error = _U('err_weapon_required') } end
    if GetResourceState('jrs_inventory') ~= 'started' then
        return { success = false, error = 'jrs_inventory is not started' }
    end

    local accepted = exports['jrs_inventory']:createWeaponOwned(source, data.weapon, data.ammo or 100, data.comps or {})
    if accepted == false then
        return { success = false, error = 'Unable to add weapon to inventory' }
    end
    return { success = true }
end)

CoreAPI.addNewCallBack("jrs:removeWeapon", function(source, data)
    if not data.weapon then return { success = false, error = _U('err_weapon_required') } end
    TriggerClientEvent('jrs_core:removeWeapon', source, GetHashKey(data.weapon))
    return { success = true }
end)

-- XP / LEVEL
-- Award XP from server scripts through exports.jrs_core:AddXP(...) or CoreAPI.addxp(...).
CoreAPI.addNewCallBack("jrs:addXp", function(source, data)
    if not Config.AllowClientXpCallbacks then
        return { success = false, error = "XP can only be awarded by a server script" }
    end

    if not data.amount or tonumber(data.amount) <= 0 then
        return { success = false, error = _U('err_invalid_amount') }
    end

    local pending = promise.new()
    JRSXP.Add(source, tonumber(data.amount), data.reason or "client_callback", function(success, levelData, oldData, changedAmount, errorCode)
        pending:resolve({
            success = success == true,
            error = errorCode,
            xp = levelData and levelData.totalXp or 0,
            level = levelData and levelData.level or 1,
            currentXp = levelData and levelData.currentXp or 0,
            requiredXp = levelData and levelData.requiredXp or Config.Levels[1],
        })
    end)
    return Citizen.Await(pending)
end)

CoreAPI.addNewCallBack("jrs:getXp", function(source, data)
    local levelData = JRSXP.GetSync(source)
    if not levelData then
        return { xp = 0, level = 1, currentXp = 0, requiredXp = Config.Levels[1], progress = 0 }
    end

    return {
        xp = levelData.totalXp,
        level = levelData.level,
        currentXp = levelData.currentXp,
        requiredXp = levelData.requiredXp,
        progress = levelData.progress,
        isMaxLevel = levelData.isMaxLevel,
    }
end)

-- TELEPORT
CoreAPI.addNewCallBack("jrs:teleportToCoords", function(source, data)
    if not data.x or not data.y or not data.z then return { success = false, error = _U('err_coords_required') } end
    TriggerClientEvent('jrs_core:teleportToCoords', source, data.x, data.y, data.z, data.heading or 0.0)
    return { success = true }
end)

-- ADMIN / UTILITY
CoreAPI.addNewCallBack("jrs:isPlayerLoaded", function(source, data)
    return { loaded = PlayerData[source] ~= nil }
end)

CoreAPI.addNewCallBack("jrs:getOnlinePlayers", function(source, data)
    local players = {}
    for _, v in pairs(GetPlayers()) do
        if PlayerData[tonumber(v)] then
            table.insert(players, { source = tonumber(v), name = GetPlayerName(v) })
        end
    end
    return players
end)

-- Unified public server API.
-- Usage: local jrs_core = exports.jrs_core:getCoreApi()
local function buildUnifiedServerAPI()
    local api = buildLegacyServerAPI()
    local core = buildCoreAPI()
    local caller = nil
    if type(GetInvokingResource) == 'function' then
        local ok, value = pcall(GetInvokingResource)
        if ok then caller = value end
    end

    for name, value in pairs(core or {}) do
        if api[name] == nil then api[name] = value end
    end

    -- Include the authoritative core methods (getUser, addCharacter,
    -- getPlayers, account helpers, and any future additions) in the same API.
    for name, value in pairs(jrsCore or {}) do
        if api[name] == nil then api[name] = value end
    end

    api.Debug = function(text)
        if jrsCore and type(jrsCore.Debug) == "function" then
            jrsCore.Debug(text)
        else
            print("^2JRS Core - ^5" .. tostring(text) .. "^0")
        end
    end
    api.Error = function(text)
        if jrsCore and type(jrsCore.Error) == "function" then
            jrsCore.Error(text)
        else
            print("^2JRS Core - ^8Error Message^0 - ^8" .. tostring(text) .. "^0")
        end
    end
    api.Report = function(id, title, text)
        if jrsCore and type(jrsCore.Report) == "function" then
            jrsCore.Report(id, title, text)
        else
            print('^8!!REPORT ID : ' .. tostring(id) .. ' !!^0')
            print("^2Title - ^5" .. tostring(title) .. "^0")
            print("^2Text - ^5" .. tostring(text) .. "^0")
        end
    end

    api.Rpc = function(name, handler)
        return core.addNewCallBack(name, handler)
    end
    api.GetUser = function(playerSource)
        return jrsCore.getUser(tonumber(playerSource))
    end
    api.getUser = api.GetUser
    api.GetCharacter = function(playerSource)
        return jrsCore.GetCharacter(tonumber(playerSource))
    end
    api.getCharacter = api.GetCharacter
    api.IsCharacterReady = function(playerSource)
        return jrsCore.IsCharacterReady(tonumber(playerSource))
    end
    api.isCharacterReady = api.IsCharacterReady
    api.IsIdentityReady = function(playerSource)
        return jrsCore.IsCharacterReady(tonumber(playerSource))
    end
    api.isIdentityReady = api.IsIdentityReady
    api.GetCharacterState = function(playerSource)
        return jrsCore.getCharacterState(tonumber(playerSource))
    end
    api.getCharacterState = api.GetCharacterState
    api.ClearCharacter = function(playerSource, reason)
        return jrsCore.ClearCharacter(tonumber(playerSource), reason)
    end

    -- Account permission groups belong to jrs_core, not jrs_character. These
    -- aliases always use the synchronized core cache/database implementation.
    api.GetGroup = function(playerSource)
        return jrsCore.GetGroup(tonumber(playerSource))
    end
    api.getGroup = api.GetGroup
    api.SetGroup = function(playerSource, group, callback)
        return jrsCore.SetGroup(tonumber(playerSource), group, callback)
    end
    api.setGroup = api.SetGroup
    api.RefreshGroup = function(playerSource, callback)
        return jrsCore.RefreshGroup(tonumber(playerSource), callback)
    end
    api.refreshGroup = api.RefreshGroup

    api.SelectCharacterFromRow = function(playerSource, characterRow)
        return jrsCore.SelectCharacterFromRow(tonumber(playerSource), characterRow)
    end

    api.AddXP = function(playerSource, amount, reason, callback)
        return JRSXP.Add(playerSource, amount, reason, callback)
    end
    api.addXP = api.AddXP
    api.addXp = api.AddXP
    api.addxp = api.AddXP
    api.RemoveXP = function(playerSource, amount, reason, callback)
        return JRSXP.Remove(playerSource, amount, reason, callback)
    end
    api.removeXP = api.RemoveXP
    api.removeXp = api.RemoveXP
    api.removexp = api.RemoveXP
    api.SetXP = function(playerSource, amount, reason, callback)
        return JRSXP.Set(playerSource, amount, reason, callback)
    end
    api.setXP = api.SetXP
    api.setXp = api.SetXP
    api.setxp = api.SetXP
    api.GetXP = function(playerSource)
        return JRSXP.GetSync(playerSource)
    end
    api.getXP = api.GetXP
    api.getXp = api.GetXP
    api.getxp = api.GetXP
    api.GetLevel = function(playerSource)
        local data = JRSXP.GetSync(playerSource)
        return data and math.max(1, math.floor(tonumber(data.level) or 1)) or 1, data
    end
    api.getLevel = api.GetLevel
    api.getlevel = api.GetLevel
    api.getLvl = api.GetLevel
    api.SetLevel = function(playerSource, level, reason, callback)
        return JRSXP.SetLevel(playerSource, level, reason, callback)
    end
    api.setLevel = api.SetLevel
    api.setlevel = api.SetLevel
    api.setLvl = api.SetLevel
    api.AddLevel = function(playerSource, delta, reason, callback)
        return JRSXP.AddLevel(playerSource, delta, reason, callback)
    end
    api.addLevel = api.AddLevel
    api.addlevel = api.AddLevel
    api.addLvl = api.AddLevel
    api.RemoveLevel = function(playerSource, delta, reason, callback)
        return JRSXP.RemoveLevel(playerSource, delta, reason, callback)
    end
    api.removeLevel = api.RemoveLevel
    api.removelevel = api.RemoveLevel
    api.removeLvl = api.RemoveLevel
    api.GetLevelData = function(totalXp)
        return Config.GetLevelData(totalXp)
    end
    api.getLevelData = api.GetLevelData
    api.GetTotalXpForLevel = function(level)
        return Config.GetTotalXpForLevel(level)
    end
    api.getTotalXpForLevel = api.GetTotalXpForLevel

    -- Per-script (per-job) leveling. Each job/script keeps its own level 1..100
    -- and each award feeds a balanced share into the global core level.
    api.AddJobXP = function(playerSource, job, amount, reason, callback)
        return JRSJobXP and JRSJobXP.Add(playerSource, job, amount, reason, callback)
    end
    api.RemoveJobXP = function(playerSource, job, amount, reason, callback)
        return JRSJobXP and JRSJobXP.Remove(playerSource, job, amount, reason, callback)
    end
    api.SetJobXP = function(playerSource, job, amount, reason, callback)
        return JRSJobXP and JRSJobXP.Set(playerSource, job, amount, reason, callback)
    end
    api.GetJobXP = function(playerSource, job)
        return exports[GetCurrentResourceName()]:GetJobXP(playerSource, job)
    end
    api.GetJobLevel = function(playerSource, job)
        return exports[GetCurrentResourceName()]:GetJobLevel(playerSource, job)
    end
    api.GetJobLevelData = function(playerSource, job)
        return exports[GetCurrentResourceName()]:GetJobLevelData(playerSource, job)
    end
    api.GetAllJobLevels = function(playerSource)
        return exports[GetCurrentResourceName()]:GetAllJobLevels(playerSource)
    end

    api.GetPerformanceMode = function()
        return GlobalState.jrsPerformanceMode or 'auto'
    end
    api.SetPerformanceMode = function(mode)
        return exports[GetCurrentResourceName()]:SetPerformanceMode(mode)
    end
    api.SetEntityProtected = function(entity, protected)
        return exports[GetCurrentResourceName()]:SetEntityProtected(entity, protected)
    end

    api.SetPlayerInstance = function(playerSource, instance)
        local src = tonumber(playerSource)
        if not src then return false end

        if tonumber(instance) then
            local bucket = math.max(0, math.floor(tonumber(instance)))
            SetPlayerRoutingBucket(src, bucket)
            TriggerClientEvent('jrs_core:instanceChanged', src, bucket)
            return true, bucket
        end

        if type(instance) ~= 'string' or instance == '' then return false end
        Namedinstances = Namedinstances or {}
        local bucket
        for id, entry in pairs(Namedinstances) do
            if entry.name == instance then bucket = id break end
        end
        if not bucket then
            repeat bucket = math.random(1, 63) until not Namedinstances[bucket]
            Namedinstances[bucket] = { name = instance, people = {} }
        end
        table.insert(Namedinstances[bucket].people, src)
        SetPlayerRoutingBucket(src, bucket)
        TriggerClientEvent('jrs_core:instanceChanged', src, bucket)
        return true, bucket
    end
    api.ApplyHudLayout = function(playerSource, layout, charId)
        local src = tonumber(playerSource)
        -- isAdmin() is a global defined in server/hud_export.lua.
        TriggerClientEvent('jrs_core:hud:applyLayout', src, layout, charId, type(isAdmin) == 'function' and isAdmin(src))
    end
    api.SyncWheel = function(playerSource)
        TriggerClientEvent('jrs_core:wheel:forceResync', tonumber(playerSource))
    end
    api.SetWaypoint = function(playerSource, coords, name, color)
        TriggerClientEvent('jrs_core:waypoint3d:setDestination', tonumber(playerSource), coords, name, color)
    end
    api.RemoveWaypoint = function(playerSource)
        TriggerClientEvent('jrs_core:waypoint3d:removeDestination', tonumber(playerSource))
    end
    api.HealPlayer = function(playerSource)
        TriggerClientEvent('jrs_core:healPlayer', tonumber(playerSource))
    end
    api.TeleportPlayer = function(playerSource, x, y, z, heading)
        TriggerClientEvent('jrs_core:teleportToCoords', tonumber(playerSource), x, y, z, heading)
    end

    -- 1899 / RDO economy: scale a positive gameplay REWARD by the configured
    -- multiplier. Used only by AddReward, so transfers/refunds/admin stay untouched.
    api.ScaleReward = function(amount, currency)
        amount = tonumber(amount) or 0
        if amount <= 0 then return 0 end
        local eco = Config.Economy or {}
        if eco.Enabled == false then return math.floor(amount * 100 + 0.5) / 100 end
        local mult = (tonumber(currency) == 1) and (tonumber(eco.GoldMultiplier) or 1) or (tonumber(eco.RewardMultiplier) or 1)
        local scaled = math.floor((amount * mult) * 100 + 0.5) / 100
        return math.max(tonumber(eco.MinReward) or 0.05, scaled)
    end
    -- Pay a gameplay reward (money currency 0, gold 1) with the RDO scale applied.
    api.AddReward = function(playerSource, currency, amount, reason)
        currency = tonumber(currency) or 0
        local scaled = api.ScaleReward(amount, currency)
        if scaled <= 0 then return false end
        if currency == 0 then
            if JRSPerks and JRSPerks.ApplyRewardBonus then
                scaled = JRSPerks.ApplyRewardBonus(playerSource, scaled)
            end
            if JRSJobPerks and JRSJobPerks.ApplyJobPayBonus and reason then
                scaled = JRSJobPerks.ApplyJobPayBonus(playerSource, reason, scaled)
            end
            scaled = math.floor(scaled * 100 + 0.5) / 100
        end
        local paid = api.addMoney(playerSource, currency, scaled)
        if paid and currency == 0 and reason then
            api.RollJobItemDrops(playerSource, reason)
        end
        return paid
    end
    -- Crafting materials that ride along with a job payout (Config.JobItemDrops).
    local jobDropWindows = {}
    api.RollJobItemDrops = function(playerSource, jobKey)
        local cfg = Config.JobItemDrops
        local drops = cfg and cfg.Enabled ~= false and cfg.Jobs and cfg.Jobs[tostring(jobKey)]
        if not drops or GetResourceState('jrs_inventory') ~= 'started' then return end
        local limit = tonumber(cfg.MaxPayoutsPerHour) or 0
        if limit > 0 then
            local key = tostring(playerSource) .. ':' .. tostring(jobKey)
            local now = os.time()
            local window = jobDropWindows[key]
            if not window or now - window.start >= 3600 then
                window = { start = now, count = 0 }
                jobDropWindows[key] = window
            end
            window.count = window.count + 1
            if window.count > limit then return end
        end
        for _, drop in ipairs(drops) do
            if math.random() <= (tonumber(drop.chance) or 1.0) then
                local count = math.random(tonumber(drop.min) or 1, tonumber(drop.max) or tonumber(drop.min) or 1)
                if count > 0 then
                    pcall(function()
                        exports.jrs_inventory:addItem(tonumber(playerSource), tostring(drop.item), count, nil, { sourceResource = 'jrs_core' })
                    end)
                end
            end
        end
    end

    api.AddMoney = function(playerSource, amount)
        return api.addMoney(playerSource, 0, amount)
    end
    api.RemoveMoney = function(playerSource, amount)
        return api.removeMoney(playerSource, 0, amount)
    end
    api.AddGold = function(playerSource, amount)
        return api.addMoney(playerSource, 1, amount)
    end
    api.RemoveGold = function(playerSource, amount)
        return api.removeMoney(playerSource, 1, amount)
    end
    api.AddDirtyMoney = function(playerSource, amount)
        return api.addMoney(playerSource, 3, amount)
    end
    api.RemoveDirtyMoney = function(playerSource, amount)
        return api.removeMoney(playerSource, 3, amount)
    end
    api.GetDirtyMoney = function(playerSource)
        local character = jrsCore.GetCharacter(tonumber(playerSource))
        return character and (tonumber(character.dirtymoney) or 0) or 0
    end
    api.GetIdentifiers = function(playerSource)
        local src = tonumber(playerSource)
        if not src then return {} end
        local identifiers = {}
        for _, value in ipairs(GetPlayerIdentifiers(src)) do
            local key = tostring(value):match('^([^:]+):') or 'unknown'
            identifiers[key] = value
        end
        return identifiers
    end
    api.GetOnlinePlayerCount = function()
        return #GetPlayers()
    end
    api.GetRestartStatus = function()
        if JRSRestartManager and JRSRestartManager.GetStatus then
            return JRSRestartManager.GetStatus()
        end
        return { enabled = false, blocked = false }
    end
    api.IsConnectionStale = function(playerSource)
        return exports[GetCurrentResourceName()]:IsConnectionStale(tonumber(playerSource))
    end
    api.GetLastHeartbeatAge = function(playerSource)
        return exports[GetCurrentResourceName()]:GetLastHeartbeatAge(tonumber(playerSource))
    end

    api.GetBalance = function(playerSource)
        local character = jrsCore.GetCharacter(tonumber(playerSource))
        if not character then return { money = 0, gold = 0, rol = 0, dirtymoney = 0, blackmoney = 0 } end
        local dirtymoney = tonumber(character.dirtymoney) or 0
        return {
            money = tonumber(character.money) or 0,
            gold = tonumber(character.gold) or 0,
            rol = tonumber(character.rol) or 0,
            dirtymoney = dirtymoney,
            blackmoney = dirtymoney,
        }
    end

    -- Core.Notify and Core.Toast land on the same unified renderer. Notify
    -- reaches it through the client's CoreNotifications.NotifyRightTip, which
    -- routes to the toast (Config.Notifications.RouteLegacyNativeFeed), so both
    -- look identical on screen.
    api.Notify = function(playerSource, text, notifyType, duration, title)
        local src = tonumber(playerSource)
        if not src or src <= 0 or text == nil or tostring(text) == '' then return false end
        TriggerClientEvent('jrs_core:sendRightTipNotification', src, tostring(text), tonumber(duration) or 3500)
        return true
    end
    api.Toast = function(playerSource, text, notifyType, duration, title)
        local src = tonumber(playerSource)
        if not src or src <= 0 or text == nil or tostring(text) == '' then return false end
        TriggerClientEvent('jrs_notify:show', src, {
            text = tostring(text),
            type = notifyType,
            duration = duration,
            title = title,
            source = caller,
        })
        return true
    end
    api.ShowNotification = function(playerSource, payload)
        local src = tonumber(playerSource)
        if not src or src <= 0 or type(payload) ~= 'table' then return false end
        local copy = {}
        for k, v in pairs(payload) do copy[k] = v end
        if copy.source == nil then copy.source = caller end
        TriggerClientEvent('jrs_notify:show', src, copy)
        return true
    end

    -- Character convenience facade: common frameworks expose a normalized
    -- character snapshot. Keep the authoritative JRS character object untouched
    -- and offer a read-only normalized view for scripts that only need data.
    api.GetCharacterData = function(playerSource)
        local src = tonumber(playerSource)
        local character = src and jrsCore.GetCharacter(src) or nil
        if not character then return nil end
        return {
            source = src,
            identifier = character.identifier,
            charIdentifier = character.charIdentifier,
            charid = character.charIdentifier,
            firstname = character.firstname,
            lastname = character.lastname,
            job = character.job,
            jobGrade = tonumber(character.jobGrade or character.jobgrade) or 0,
            group = jrsCore.GetGroup(src),
            money = tonumber(character.money) or 0,
            gold = tonumber(character.gold) or 0,
            rol = tonumber(character.rol) or 0,
            dirtymoney = tonumber(character.dirtymoney) or 0,
            xp = tonumber(character.xp) or 0,
        }
    end
    api.GetCharacterName = function(playerSource)
        local data = api.GetCharacterData(playerSource)
        if not data then return nil end
        local name = ((tostring(data.firstname or '') .. ' ' .. tostring(data.lastname or '')):gsub('^%s+', ''):gsub('%s+$', ''))
        return name ~= '' and name or GetPlayerName(tonumber(playerSource))
    end

    -- Lazy inventory facade. jrs_inventory depends on jrs_core, so resolving it
    -- only when a script actually asks for inventory functionality avoids a boot
    -- cycle and automatically survives inventory restarts.
    local function inventoryAvailable()
        return GetResourceState('jrs_inventory') == 'started'
    end
    api.IsInventoryReady = inventoryAvailable
    api.GetInventoryApi = function()
        if not inventoryAvailable() then return nil end
        local ok, inv = pcall(function() return exports.jrs_inventory:jrs_inventoryApi() end)
        return ok and inv or nil
    end
    api.AddItem = function(playerSource, itemName, count, metadata)
        if not inventoryAvailable() then return false, 'inventory_unavailable' end
        local ok, success, reason, details = pcall(function()
            return exports.jrs_inventory:addItem(tonumber(playerSource), tostring(itemName), tonumber(count), metadata, { sourceResource = caller })
        end)
        if not ok then return false, 'inventory_error' end
        return success == true, reason, details
    end
    api.RemoveItem = function(playerSource, itemName, count)
        if not inventoryAvailable() then return false, 'inventory_unavailable' end
        local ok, success, reason, details = pcall(function()
            return exports.jrs_inventory:subItem(tonumber(playerSource), tostring(itemName), tonumber(count), { sourceResource = caller })
        end)
        if not ok then return false, 'inventory_error' end
        return success == true, reason, details
    end
    api.RemoveItemById = function(playerSource, itemId, count)
        if not inventoryAvailable() then return false, 'inventory_unavailable' end
        local ok, success, reason, details = pcall(function()
            return exports.jrs_inventory:subItemByID(tonumber(playerSource), tonumber(itemId), tonumber(count), { sourceResource = caller })
        end)
        if not ok then return false, 'inventory_error' end
        return success == true, reason, details
    end
    api.GetItemCount = function(playerSource, itemName)
        if not inventoryAvailable() then return 0 end
        local ok, count = pcall(function() return exports.jrs_inventory:getItemCount(tonumber(playerSource), tostring(itemName)) end)
        return ok and (tonumber(count) or 0) or 0
    end
    api.CanCarryItem = function(playerSource, itemName, count)
        if not inventoryAvailable() then return false end
        local ok, result = pcall(function() return exports.jrs_inventory:canCarryItem(tonumber(playerSource), tostring(itemName), tonumber(count)) end)
        return ok and result == true
    end
    api.GetInventory = function(playerSource)
        if not inventoryAvailable() then return {} end
        local ok, result = pcall(function() return exports.jrs_inventory:getUserInventory(tonumber(playerSource)) end)
        return ok and type(result) == 'table' and result or {}
    end
    api.GetInventoryItemById = function(playerSource, itemId)
        if not inventoryAvailable() then return nil end
        local ok, result = pcall(function() return exports.jrs_inventory:getItemById(tonumber(playerSource), tonumber(itemId)) end)
        return ok and result or nil
    end
    api.Inventory = {
        IsReady = api.IsInventoryReady,
        GetApi = api.GetInventoryApi,
        Get = api.GetInventory,
        GetItemById = api.GetInventoryItemById,
        GetItemCount = api.GetItemCount,
        AddItem = api.AddItem,
        RemoveItem = api.RemoveItem,
        RemoveItemById = api.RemoveItemById,
        CanCarry = api.CanCarryItem,
        Transaction = function(source, operations, context)
            if not inventoryAvailable() then return false, 'inventory_unavailable', {} end
            return exports.jrs_inventory:InventoryTransaction(source, operations, context)
        end,
        RegisterHook = function(eventName, name, callback)
            if not inventoryAvailable() then return false end
            return exports.jrs_inventory:RegisterInventoryHook(eventName, name, callback)
        end,
        GetFreeWeight = function(source)
            if not inventoryAvailable() then return 0, 0, 0 end
            return exports.jrs_inventory:GetFreeWeight(source)
        end,
    }

    -- Character / player service facade
    api.Character = JRSCharacterService
    api.RPC = JRSRPC
    api.RegisterServerCallback = function(name, cb) return JRSRPC and JRSRPC.Register(name, cb) end
    api.TriggerClientCallback = function(source, name, ...) return JRSRPC and JRSRPC.CallClient(source, name, ...) end
    api.Player = {
        Get = function(source) return JRSCharacterService and JRSCharacterService.GetPlayer(source) end,
        GetAll = function() return jrsCore.getPlayers() end,
    }
    api.Metadata = {
        Get = function(source, key, default) return JRSCharacterService and JRSCharacterService.GetMetadata(source, key, default) end,
        Set = function(source, key, value) return JRSCharacterService and JRSCharacterService.SetMetadata(source, key, value) end,
        Add = function(source, key, amount) return JRSCharacterService and JRSCharacterService.AddMetadata(source, key, amount) end,
        Remove = function(source, key, amount) return JRSCharacterService and JRSCharacterService.RemoveMetadata(source, key, amount) end,
    }
    api.Jobs = {
        Get = function(source) return JRSCharacterService and JRSCharacterService.GetJobs(source) or {} end,
        Add = function(source, job, grade, label) return JRSCharacterService and JRSCharacterService.AddJob(source, job, grade, label) end,
        Remove = function(source, job) return JRSCharacterService and JRSCharacterService.RemoveJob(source, job) end,
        Switch = function(source, job) return JRSCharacterService and JRSCharacterService.SwitchJob(source, job) end,
        SetDuty = function(source, state) return JRSCharacterService and JRSCharacterService.SetDuty(source, state) end,
        ToggleDuty = function(source) return JRSCharacterService and JRSCharacterService.ToggleDuty(source) end,
        GetDutyPlayers = function(job)
            if JRSCharacterService then return JRSCharacterService.GetDutyPlayers(job) end
            return {}, 0
        end,
    }
    api.Skills = {
        Get = function(source, skill) return JRSCharacterService and JRSCharacterService.GetSkill(source, skill) end,
        GetAll = function(source) return JRSCharacterService and JRSCharacterService.GetSkills(source) or {} end,
        SetXP = function(source, skill, xp) return JRSCharacterService and JRSCharacterService.SetSkillXP(source, skill, xp) end,
        AddXP = function(source, skill, xp) return JRSCharacterService and JRSCharacterService.AddSkillXP(source, skill, xp) end,
    }
    api.Appearance = {
        -- Numeric Get/Save references are character ids. Use GetForPlayer for a server source.
        Get = function(characterId) return JRSCharacterService and JRSCharacterService.GetAppearance(characterId) end,
        GetForPlayer = function(source) return JRSCharacterService and JRSCharacterService.GetAppearanceForSource(source) end,
        Save = function(characterId, data) return JRSCharacterService and JRSCharacterService.SaveAppearance(characterId, data) end,
    }
    api.Trade = {
        IsTrading = function(source)
            if GetResourceState('jrs_inventory') ~= 'started' then return false end
            local ok, value = pcall(function() return exports.jrs_inventory:IsTrading(tonumber(source)) end)
            return ok and value == true or false
        end,
        GetSession = function(source)
            if GetResourceState('jrs_inventory') ~= 'started' then return nil end
            local ok, value = pcall(function() return exports.jrs_inventory:GetTradeSession(tonumber(source)) end)
            return ok and value or nil
        end,
        RegisterValidator = function(name, callback)
            if GetResourceState('jrs_inventory') ~= 'started' then return false, 'inventory_not_started' end
            return exports.jrs_inventory:RegisterTradeValidator(name, callback)
        end,
    }
    api.GetOfflineCharacter = function(charId) return JRSCharacterService and JRSCharacterService.GetOfflineById(charId) end
    api.GetCharacterById = function(charId) return JRSCharacterService and JRSCharacterService.GetById(charId) end
    api.GetCharactersByIdentifier = function(identifier) return JRSCharacterService and JRSCharacterService.GetByIdentifier(identifier) or {} end
    api.FindCharactersByName = function(firstname, lastname) return JRSCharacterService and JRSCharacterService.FindByName(firstname, lastname) or {} end
    api.GetCharacterCount = function(source) return JRSCharacterService and JRSCharacterService.GetCount(source) or 0 end
    api.GetMaxCharacters = function(source) return JRSCharacterService and JRSCharacterService.GetMaxCharacters(source) or Config.Char_Count end
    api.CanCreateCharacter = function(source) return JRSCharacterService and JRSCharacterService.CanCreate(source) or false end
    api.SaveCharacter = function(source) return JRSCharacterService and JRSCharacterService.Save(source) or false end

    return api
end

-- Plain-data identity lookup (no function refs) for resources that poll often.
exports('GetPlayerIdentity', function(playerSource)
    local data = PlayerData[tonumber(playerSource)]
    if not data then return nil end
    return { identifier = data.identifier, charIdentifier = data.charIdentifier }
end)

exports('getCoreApi', buildUnifiedServerAPI)
exports('GetCoreObject', buildUnifiedServerAPI)

-- Direct economy aliases for resources that do not want to retain the API table.
exports('AddMoney', function(...) return buildUnifiedServerAPI().AddMoney(...) end)
exports('RemoveMoney', function(...) return buildUnifiedServerAPI().RemoveMoney(...) end)
exports('AddGold', function(...) return buildUnifiedServerAPI().AddGold(...) end)
exports('RemoveGold', function(...) return buildUnifiedServerAPI().RemoveGold(...) end)
exports('AddGoldNuggets', function(playerSource, count)
    playerSource = tonumber(playerSource)
    count = math.floor(tonumber(count) or 0)
    if not playerSource or count <= 0 then return false end
    local goldBars = math.floor((count / 100.0) * 100 + 0.5) / 100
    if goldBars <= 0 then return true end
    return buildUnifiedServerAPI().AddGold(playerSource, goldBars)
end)
exports('AddDirtyMoney', function(...) return buildUnifiedServerAPI().AddDirtyMoney(...) end)
exports('RemoveDirtyMoney', function(...) return buildUnifiedServerAPI().RemoveDirtyMoney(...) end)
exports('GetBalance', function(...) return buildUnifiedServerAPI().GetBalance(...) end)

-- Native RedM notification aliases. Their visual style is unchanged.
exports('NotifyRightTip', function(...) return buildUnifiedServerAPI().NotifyRightTip(...) end)
exports('NotifyLeft', function(...) return buildUnifiedServerAPI().NotifyLeft(...) end)
exports('NotifyTip', function(...) return buildUnifiedServerAPI().NotifyTip(...) end)
exports('NotifyTop', function(...) return buildUnifiedServerAPI().NotifyTop(...) end)
exports('NotifyObjective', function(...) return buildUnifiedServerAPI().NotifyObjective(...) end)
exports('NotifySimpleTop', function(...) return buildUnifiedServerAPI().NotifySimpleTop(...) end)
exports('NotifyAdvanced', function(...) return buildUnifiedServerAPI().NotifyAdvanced(...) end)
exports('NotifyBasicTop', function(...) return buildUnifiedServerAPI().NotifyBasicTop(...) end)
exports('NotifyCenter', function(...) return buildUnifiedServerAPI().NotifyCenter(...) end)
exports('NotifyBottomRight', function(...) return buildUnifiedServerAPI().NotifyBottomRight(...) end)
exports('NotifyFail', function(...) return buildUnifiedServerAPI().NotifyFail(...) end)
exports('NotifyDead', function(...) return buildUnifiedServerAPI().NotifyDead(...) end)
exports('NotifyUpdate', function(...) return buildUnifiedServerAPI().NotifyUpdate(...) end)
exports('NotifyWarning', function(...) return buildUnifiedServerAPI().NotifyWarning(...) end)
exports('NotifyLeftRank', function(...) return buildUnifiedServerAPI().NotifyLeftRank(...) end)

exports('Notify', function(...) return buildUnifiedServerAPI().Notify(...) end)
exports('Toast', function(...) return buildUnifiedServerAPI().Toast(...) end)
exports('ShowNotification', function(...) return buildUnifiedServerAPI().ShowNotification(...) end)
exports('GetCharacterData', function(...) return buildUnifiedServerAPI().GetCharacterData(...) end)
exports('GetCharacterName', function(...) return buildUnifiedServerAPI().GetCharacterName(...) end)
exports('InventoryAddItem', function(...) return buildUnifiedServerAPI().AddItem(...) end)
exports('InventoryRemoveItem', function(...) return buildUnifiedServerAPI().RemoveItem(...) end)
exports('InventoryRemoveItemById', function(...) return buildUnifiedServerAPI().RemoveItemById(...) end)
exports('InventoryGetItemCount', function(...) return buildUnifiedServerAPI().GetItemCount(...) end)
exports('InventoryCanCarryItem', function(...) return buildUnifiedServerAPI().CanCarryItem(...) end)
exports('InventoryGet', function(...) return buildUnifiedServerAPI().GetInventory(...) end)
exports('InventoryGetItemById', function(...) return buildUnifiedServerAPI().GetInventoryItemById(...) end)
exports('IsInventoryReady', function(...) return buildUnifiedServerAPI().IsInventoryReady(...) end)

-- Stable cross-resource job mutation export. Resources such as jrs_multijob
-- should prefer this over receiving a table that contains Lua function
-- references through getCoreApi().
exports('SetJob', function(playerSource, job, grade)
    local src = tonumber(playerSource)
    job = tostring(job or '')
    grade = math.max(0, math.floor(tonumber(grade) or 0))

    if not src or src <= 0 or job == '' then
        return false, 'invalid_arguments'
    end

    if type(jrsCore.IsCharacterReady) == 'function' and not jrsCore.IsCharacterReady(src) then
        return false, 'character_not_ready'
    end

    if type(Character) ~= 'table' or type(Character.setJob) ~= 'function' then
        return false, 'set_job_unavailable'
    end

    local changed, reason = Character.setJob(src, job, grade)
    if changed ~= true then
        return false, reason or 'set_job_failed'
    end

    if type(PlayerData[src]) == 'table' then
        PlayerData[src].job = job
        PlayerData[src].jobGrade = grade
        PlayerData[src].jobgrade = grade
    end

    TriggerClientEvent('jrs_core:getPlayerJob', src, { job = job, jobGrade = grade })
    return true
end)

exports('setJob', function(playerSource, job, grade)
    return exports['jrs_core']:SetJob(playerSource, job, grade)
end)

exports('GetGroup', function(playerSource)
    return jrsCore.GetGroup(tonumber(playerSource))
end)

-- Central permission check for trusted server resources.
-- Other jrs_core resources should use this instead of duplicating admin-group rules.
exports('CanUseCommand', function(playerSource, commandKey)
    local src = tonumber(playerSource)
    if src == 0 then return true end
    if not src or src < 1 then return false end

    local group = jrsCore.GetGroup(src)
    if not group then return false end

    return Config.CanUseCommand(group, tostring(commandKey or '')) == true
end)

exports('IsAdmin', function(playerSource)
    local src = tonumber(playerSource)
    if src == 0 then return true end
    if not src or src < 1 then return false end

    local group = jrsCore.GetGroup(src)
    return Config.IsAdminGroup(group) == true
end)
exports('SetGroup', function(playerSource, group)
    return jrsCore.SetGroup(tonumber(playerSource), group)
end)
exports('RefreshGroup', function(playerSource)
    return jrsCore.RefreshGroup(tonumber(playerSource))
end)
exports('GetPlayerInteractionsConfig', function()
    return Config.PlayerInteractions or { Enabled = false }
end)

-- ===================================================================
-- JRS PVP Server Exports (Native JRS Core)
-- ===================================================================
exports('IsPlayerPvpEnabled', function(playerSource)
    local src = tonumber(playerSource)
    if not src or src < 1 then return false end
    local pvp = Player(src).state.jrsPvp
    if pvp ~= nil then return pvp == true end
    return Config.Gameplay and Config.Gameplay.PVP ~= false
end)

exports('SetPlayerPvp', function(playerSource, state, silent)
    local src = tonumber(playerSource)
    if not src or src < 1 then return end
    Player(src).state:set('jrsPvp', state == true, true)
    TriggerClientEvent('jrs_core:client:setPvp', src, state == true, silent == true)
end)

exports('TogglePlayerPvp', function(playerSource)
    local src = tonumber(playerSource)
    if not src or src < 1 then return end
    TriggerClientEvent('jrs_core:client:togglePvp', src)
end)
end

-- Source section: server/init.lua
do
AddEventHandler('onResourceStart', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end

    -- Startup banner + version report are printed by server/version.lua,
    -- after every resource has finished starting, so they land at the very end
    -- of the boot log instead of in the middle of it.

    local function loadCharacters()
        exports.oxmysql:execute('SELECT * FROM jrs_characters', {}, function(result)
            if result then
                for _, row in ipairs(result) do
                    table.insert(AllCharacters, {
                        setJob = Character.setJob,
                        setMeta = Character.setMeta,
                        addCurrency = Character.addCurrency,
                        removeCurrency = Character.removeCurrency,
                        buySkin = Character.buySkin,
                        changeSkin = Character.changeSkin,
                        buySkinPlayer = Character.buySkinPlayer,
                        identifier = row.identifier,
                        charIdentifier = row.charidentifier,
                        firstname = row.firstname,
                        lastname = row.lastname,
                        skin = row.skinPlayer,
                        comp = row.compPlayer,
                        inventory = row.inventory,
                        meta = row.meta,
                        money = row.money,
                        gold = row.gold,
                        rol = row.rol,
                        dirtymoney = row.dirtymoney,
                        job = row.job,
                        jobgrade = row.jobgrade,
                        coords = row.coords,
                    })
                end
            else
                table.insert(AllCharacters, {
                    setJob = Character.setJob,
                    setMeta = Character.setMeta,
                    addCurrency = Character.addCurrency,
                    removeCurrency = Character.removeCurrency,
                    buySkin = Character.buySkin,
                    changeSkin = Character.changeSkin,
                    buySkinPlayer = Character.buySkinPlayer,
                    identifier = 'steam:00000000',
                    charIdentifier = '0',
                    firstname = 'clean',
                    lastname = 'clean',
                    skin = json.encode('{}'),
                    comp = json.encode('{}'),
                    inventory = json.encode('{}'),
                    meta = json.encode('{}'),
                    money = 0.0,
                    gold = 0.0,
                    rol = 0.0,
                    dirtymoney = 0.0,
                    job = 'Unemployed',
                    jobgrade = 0,
                    coords = json.encode('{}'),
                })
            end
        end)
    end

    -- Dirty Money uses its own database field. Create it automatically on older databases.
    exports.oxmysql:execute("SHOW COLUMNS FROM `jrs_characters` LIKE 'dirtymoney'", {}, function(columns)
        if columns and #columns > 0 then
            loadCharacters()
            return
        end

        exports.oxmysql:execute(
            "ALTER TABLE `jrs_characters` ADD COLUMN `dirtymoney` DECIMAL(20,2) NOT NULL DEFAULT 0.00 AFTER `money`",
            {},
            function()
                print("^2[jrs_core] Added characters.dirtymoney database column.^0")
                loadCharacters()
            end
        )
    end)

    -- Config.Char_Count is the default. Individual staff overrides are stored separately.
    exports.oxmysql:execute('UPDATE jrs_users SET `chars` = @chars WHERE `chars_override` IS NULL', { chars = Config.Char_Count })

    exports.oxmysql:execute('SELECT * FROM jrs_users', {}, function(result)
        if result then
            for _, row in ipairs(result) do
                LoadedUsers[row.identifier] = {
                    identifier = row.identifier,
                    group = row.group,
                    chars = tonumber(row.chars_override) or Config.Char_Count,
                    warnings = row.warnings,
                    banned = row.banned,
                    setUsedCharacter = User.setUsedCharacter,
                    addCharacter = jrsCore.addCharacter,
                    setGroup = User.setGroup,
                }
            end
        else
            LoadedUsers['steam:00000000'] = {
                identifier = 'steam:00000000',
                group = 'admin',
                chars = 0,
                warnings = 0,
                banned = 0,
                setUsedCharacter = User.setUsedCharacter,
                addCharacter = jrsCore.addCharacter,
                setGroup = User.setGroup,
            }
        end

        -- jrs_core just wiped PlayerData/UserBySource/characterReady by
        -- restarting. Anyone still connected who already had a character
        -- selected is now invisible to IsCharacterReady/GetCharacter until
        -- they relog, which silently fails every gated action elsewhere
        -- (stores, banking, etc.) with NO_CHARACTER. Reattach them here from
        -- their surviving state bag instead of waiting for a relog.
        if type(jrsCore.RestoreConnectedCharacter) == 'function' then
            for _, rawSource in ipairs(GetPlayers()) do
                local src = tonumber(rawSource)
                if src then
                    pcall(jrsCore.RestoreConnectedCharacter, src)
                end
            end
        end
    end)
end)
end

-- Source section: server/events.lua
do
-- Server-only compatibility event. Do not register this as a network event.
-- Existing server resources may continue to use:
-- TriggerEvent('jrs:addxp', playerSource, amount, reason, callback)
AddEventHandler('jrs:addxp', function(playerSource, amount, reason, callback)
    JRSXP.Add(playerSource, amount, reason, callback)
end)

AddEventHandler('jrs:removexp', function(playerSource, amount, reason, callback)
    JRSXP.Remove(playerSource, amount, reason, callback)
end)

-- Clear aliases for new server resources. These are intentionally not network events.
AddEventHandler('jrs_core:addXP', function(playerSource, amount, reason, callback)
    JRSXP.Add(playerSource, amount, reason, callback)
end)

AddEventHandler('jrs_core:removeXP', function(playerSource, amount, reason, callback)
    JRSXP.Remove(playerSource, amount, reason, callback)
end)

AddEventHandler('jrs:setxp', function(playerSource, amount, reason, callback)
    JRSXP.Set(playerSource, amount, reason, callback)
end)

-- Server-only compatibility event. Do NOT expose group mutation as a network
-- event: clients must never be able to promote themselves by triggering it.
AddEventHandler('jrs:setGroup', function(playerSource, group)
    jrsCore.SetGroup(playerSource, group)
end)

-- Trusted server compatibility only. All job changes use the guarded setter.
AddEventHandler('jrs:setJob', function(playerSource, job, grade)
    Character.setJob(tonumber(playerSource), job, grade)
end)

AddEventHandler('jrs:setJobGrade', function(playerSource, charId, grade)
    if not charId or not grade then return end
    for _, character in ipairs(AllCharacters) do
        if tonumber(character.charIdentifier) == tonumber(charId) then
            if not JRSJobIdentity.CanAssign(character.charIdentifier, character.job) then return end
            character.jobgrade = tonumber(grade)
            exports.oxmysql:execute(
                "UPDATE jrs_characters SET jobgrade = @jobgrade WHERE identifier = @identifier AND charidentifier = @charidentifier",
                { identifier = character.identifier, charidentifier = charId, jobgrade = tonumber(grade) }
            )
        end
    end
end)

-- Server-only compatibility event. Do NOT register this as a network event:
-- every caller in this codebase uses TriggerEvent (server-internal) and passes
-- the target playerSource explicitly as the first argument. RegisterServerEvent
-- would let any client call TriggerServerEvent('jrs:addMoney', anyId, type, amount)
-- directly, overriding that first argument and crediting arbitrary money to anyone.
AddEventHandler('jrs:addMoney', function(source, currencyType, amount)
    if not source or not currencyType or not amount then
        jrsCore.Error("jrs:addMoney - missing arguments")
        return
    end

    Character.addCurrency(source, tonumber(currencyType), tonumber(amount))
end)

-- Server-only compatibility event, same reasoning as jrs:addMoney above.
AddEventHandler('jrs:removeMoney', function(source, currencyType, amount)
    if not source or not currencyType or not amount then
        jrsCore.Error("jrs:removeMoney - missing arguments")
        return
    end

    Character.removeCurrency(source, tonumber(currencyType), tonumber(amount))
end)

-- Server-only compatibility event. Do NOT register this as a network event: a
-- client could otherwise register/override a core callback under any name.
AddEventHandler('jrs:addNewCallBack', function(callbackName, fn)
    -- Cross-resource Cfx function references are callable, but their Lua
    -- type is not guaranteed to be reported as "function".
    if type(callbackName) ~= 'string' or fn == nil then
        print('^1[JRS] Rejected invalid callback registration.^0')
        return
    end
    if type(setCallbackResource) == 'function' then
        setCallbackResource(callbackName, GetInvokingResource())
    end
    if type(addCallbackHandler) == 'function' then
        addCallbackHandler(callbackName, function(cb, source, ...)
            local args = table.pack(...)
            local packed = table.pack(xpcall(function()
                return fn(source, table.unpack(args, 1, args.n))
            end, function(err)
                return debug.traceback(tostring(err), 2)
            end))
            if not packed[1] then
                print(('^1[JRS] Callback "%s" failed: %s^0'):format(callbackName, tostring(packed[2])))
                cb(nil)
                return
            end
            cb(table.unpack(packed, 2, packed.n))
        end)
    end
end)

RegisterNetEvent('jrs_core:returnCoords')
AddEventHandler('jrs_core:returnCoords', function(coords)
    if Config.HudDebug then
        print("^2[jrs_core] Coords from " .. source .. ": " .. json.encode(coords))
    end
end)

RegisterNetEvent('jrs:selectcharacter')
AddEventHandler('jrs:selectcharacter', function()
    if Config.Info_print then
        print("^2[jrs_core] Player " .. source .. " requested character selection")
    end
end)

local function getServerMaxClients()
    -- Same max slots as the admin panel / txAdmin (jrs_loadingscreen), else convar.
    if GetResourceState('jrs_loadingscreen') == 'started' then
        local ok, m = pcall(function() return exports.jrs_loadingscreen:GetListedMaxClients() end)
        m = ok and tonumber(m) or nil
        if m and m > 0 then return math.floor(m) end
    end
    local maxClients = GetConvarInt('sv_maxclients', 0)
    if maxClients <= 0 then
        maxClients = Config.MaxPlayers or 48
    end
    return maxClients
end

-- Same number the admin panel / txAdmin show (jrs_loadingscreen display count),
-- never lower than the real player count.
local function getOnlinePlayerCount()
    local real = #GetPlayers()
    if GetResourceState('jrs_loadingscreen') == 'started' then
        local ok, listed = pcall(function() return exports.jrs_loadingscreen:GetDisplayPlayerCount() end)
        listed = ok and tonumber(listed) or nil
        if listed then return math.max(math.floor(listed), real) end
    end
    return real
end

RegisterNetEvent('jrs_core:checkPlayersOnline')
AddEventHandler('jrs_core:checkPlayersOnline', function()
    local _source = source
    TriggerClientEvent("jrs_core:sendBack", _source, getOnlinePlayerCount(), getServerMaxClients())
end)

-- Central authoritative coordinate save. Character switches call this before
-- clearing User.getUsedCharacter; delayed periodic saves simply return false.
function jrsCore.SaveCharacterCoords(playerSource, coordSend)
    local src = tonumber(playerSource)
    if not src or type(coordSend) ~= "table" then return false end

    local character
    if type(jrsCore.GetCharacter) == "function" then
        character = jrsCore.GetCharacter(src)
    else
        local user = jrsCore.getUser(src)
        character = user and (user.character or user.getUsedCharacter) or nil
    end

    if type(character) ~= "table"
        or character.identifier == nil
        or character.charIdentifier == nil then
        return false
    end

    local x = tonumber(coordSend.x)
    local y = tonumber(coordSend.y)
    local z = tonumber(coordSend.z)
    if not x or not y or not z or x == 0 then return false end

    local coords = { x = x, y = y, z = z }
    local heading = tonumber(coordSend.heading)
    if heading then coords.heading = heading end

    exports.oxmysql:execute(
        "UPDATE jrs_characters SET coords = @coords WHERE identifier = @identifier AND charidentifier = @charidentifier",
        {
            identifier = character.identifier,
            charidentifier = character.charIdentifier,
            coords = json.encode(coords)
        }
    )

    if Config.Info_print then
        jrsCore.Debug("CharIdentifier " .. character.charIdentifier .. " coords saved: " .. x .. ", " .. y .. ", " .. z)
    end

    return true
end

RegisterServerEvent('jrsCore:save_coords')
AddEventHandler('jrsCore:save_coords', function(coordSend)
    jrsCore.SaveCharacterCoords(source, coordSend)
end)

if Config.Onesync then
    AddEventHandler('playerDropped', function(reason)
        local user = jrsCore.getUser(tonumber(source))
        local identifier = GetPlayerIdentifier(tonumber(source))

        PlayerTable[source] = nil

        if user and (type(user.character) == 'table' or type(user.getUsedCharacter) == 'table') and CanSaveCoords[tonumber(source)] then
            local character = user.getUsedCharacter
            local playerCoords = GetEntityCoords(GetPlayerPed(source))

            if playerCoords.x ~= 0 then
                local coordsTable = { x = playerCoords.x, y = playerCoords.y, z = playerCoords.z }

                exports.oxmysql:execute(
                    "UPDATE jrs_characters SET meta = @meta WHERE identifier = @identifier AND charidentifier = @charidentifier",
                    {
                        identifier = character.identifier,
                        charidentifier = character.charIdentifier,
                        meta = type(character.meta) == 'table' and json.encode(character.meta) or tostring(character.meta or '{}')
                    }
                )

                exports.oxmysql:execute(
                    "UPDATE jrs_characters SET coords = @coords WHERE identifier = @identifier AND charidentifier = @charidentifier",
                    { identifier = character.identifier, charidentifier = character.charIdentifier, coords = json.encode(coordsTable) }
                )

                if Config.Info_print then
                    jrsCore.Debug("CharIdentifier " .. character.charIdentifier .. " dropped with coords " .. playerCoords.x .. ", " .. playerCoords.y .. ", " .. playerCoords.z)
                end
            else
                -- Ped was already destroyed or not loaded when player disconnected.
                -- Try to fall back to the last coords saved by the periodic client sender.
                local lastSaved = character.coords
                if type(lastSaved) == 'string' and lastSaved ~= '' and lastSaved ~= '{}' then
                    -- coords column already has valid data from the last periodic save; nothing to do.
                    if Config.Info_print then
                        jrsCore.Debug("CharIdentifier " .. character.charIdentifier .. " dropped with ped at (0,0,0); using last periodic save.")
                    end
                elseif type(lastSaved) == 'table' and (lastSaved.x or 0) ~= 0 then
                    exports.oxmysql:execute(
                        "UPDATE jrs_characters SET coords = @coords WHERE identifier = @identifier AND charidentifier = @charidentifier",
                        { identifier = character.identifier, charidentifier = character.charIdentifier, coords = json.encode(lastSaved) }
                    )
                    if Config.Info_print then
                        jrsCore.Debug("CharIdentifier " .. character.charIdentifier .. " dropped with ped at (0,0,0); fallback coords used.")
                    end
                else
                    if Config.Info_print then
                        jrsCore.Debug("CharIdentifier " .. character.charIdentifier .. " dropped with ped at (0,0,0); no fallback available.")
                    end
                end
            end
        end
    end)
else
    AddEventHandler('playerDropped', function(reason)
        PlayerTable[source] = nil
    end)
end

AddEventHandler('playerDropped', function(reason)
    local identifier = GetPlayerIdentifier(tonumber(source))
    if LoadedUsers[identifier] then
        LoadedUsers[identifier].setUsedCharacter = User.setUsedCharacter
    end
end)

AddEventHandler('playerDropped', function()
    local droppedPlayer = source
    TriggerClientEvent('jrs_core:removePlayerPed', -1, droppedPlayer)
end)

Citizen.CreateThread(function()
    while true do
        TriggerClientEvent("jrs_core:sendBack", -1, getOnlinePlayerCount(), getServerMaxClients())
        Citizen.Wait(math.max(tonumber(Config.PlayerCountInterval) or 30000, 15000)) -- Discord throttles presence updates (~15 s)
    end
end)

-- Server-only compatibility event, same reasoning as jrs:addMoney above: the
-- explicit `source` parameter must not be reachable via TriggerServerEvent.
AddEventHandler('jrsCore:GetPlayerIds', function(source, charId, firstname, lastname, cb)
    local playerId = 0

    if tonumber(charId) == 0 then
        for id, data in pairs(PlayerTable) do
            if firstname == data.firstname and lastname == data.lastname then
                playerId = id
            end
        end
    else
        for id, data in pairs(PlayerTable) do
            if tonumber(charId) == data.charid then
                playerId = id
            end
        end
    end

    cb(playerId ~= 0 and playerId or false)
end)

local legacyCallbackRate = {}
local blockedIdentityLogAt = {}
local LEGACY_CALLBACK_WINDOW_MS = 1000
local LEGACY_CALLBACK_MAX_CALLS = 30
local LEGACY_CALLBACK_MAX_PAYLOAD = 65536
local LEGACY_CLIENT_BLOCKED = {
    ["jrs:addMoney"] = true, ["jrs:removeMoney"] = true,
    ["jrs:addGold"] = true, ["jrs:removeGold"] = true,
    ["jrs:addDirtyMoney"] = true, ["jrs:removeDirtyMoney"] = true,
    ["jrs:setPlayerJob"] = true, ["jrs:setPlayerGroup"] = true,
    ["jrs:addItem"] = true, ["jrs:removeItem"] = true,
    ["jrs:giveWeapon"] = true, ["jrs:removeWeapon"] = true,
    ["jrs:addXp"] = true, ["jrs:teleportToCoords"] = true,
}

local function allowLegacyCallback(src)
    local now = GetGameTimer()
    local bucket = legacyCallbackRate[src]
    if not bucket or now - bucket.started >= LEGACY_CALLBACK_WINDOW_MS then
        legacyCallbackRate[src] = { started = now, count = 1 }
        return true
    end
    bucket.count = bucket.count + 1
    return bucket.count <= LEGACY_CALLBACK_MAX_CALLS
end

RegisterNetEvent("jrs:triggercallback")
AddEventHandler("jrs:triggercallback", function(callbackName, ticket, ...)
    local playerSource = tonumber(source)
    callbackName = tostring(callbackName or '')
    ticket = tostring(ticket or '')
    if not playerSource or playerSource <= 0 or callbackName == '' or #callbackName > 128 or ticket == '' or #ticket > 96 then return end
    if not allowLegacyCallback(playerSource) then
        TriggerClientEvent("jrs:endcallback", playerSource, callbackName, ticket, { success = false, error = 'rate_limited' })
        return
    end
    if LEGACY_CLIENT_BLOCKED[callbackName] then
        print(('^3[JRS] Blocked client mutation callback "%s" from %s. Use server exports instead.^0'):format(callbackName, playerSource))
        TriggerClientEvent("jrs:endcallback", playerSource, callbackName, ticket, { success = false, error = 'server_only' })
        return
    end
    local packedArgs = table.pack(...)
    local okPayload, encoded = pcall(json.encode, packedArgs)
    if not okPayload or #encoded > LEGACY_CALLBACK_MAX_PAYLOAD then
        TriggerClientEvent("jrs:endcallback", playerSource, callbackName, ticket, { success = false, error = 'invalid_payload' })
        return
    end
    local fn = getCallbackHandler(callbackName)
    if not fn then
        print(('^3[JRS] Callback "%s" was requested by %s but is not registered.^0'):format(tostring(callbackName), tostring(playerSource)))
        TriggerClientEvent("jrs:endcallback", playerSource, callbackName, ticket, nil)
        return
    end

    -- Identity gate: a player-side action cannot run through a core callback
    -- before the client has a loaded character identity. The creation/barber/
    -- clothing resources register their callbacks under a name owned by them and
    -- are exempt, so character creation still works before a character exists.
    local IDENTITY_EXEMPT = { ['jrs_character'] = true, ['jrs_barber'] = true, ['jrs_clothing'] = true }
    local reg = getCallbackResource(callbackName)
    if not (reg and IDENTITY_EXEMPT[tostring(reg):lower()]) and not jrsCore.IsCharacterReady(playerSource) then
        local now = GetGameTimer()
        local blockKey = ('%s:%s'):format(playerSource, callbackName)
        if not blockedIdentityLogAt[blockKey] or (now - blockedIdentityLogAt[blockKey] >= 60000) then
            blockedIdentityLogAt[blockKey] = now
            print(('^1[JRS] Callback "%s" BLOCKED for %s (no loaded identity)^0'):format(
                tostring(callbackName), tostring(playerSource)))
        end
        TriggerClientEvent("jrs:endcallback", playerSource, callbackName, ticket, nil)
        return
    end

    fn(function(...)
        TriggerClientEvent("jrs:endcallback", playerSource, callbackName, ticket, ...)
    end, playerSource, ...)
end)

AddEventHandler('playerDropped', function()
    local src = tonumber(source)
    legacyCallbackRate[src] = nil
    local prefix = tostring(src) .. ':'
    for k in pairs(blockedIdentityLogAt) do
        if k:sub(1, #prefix) == prefix then
            blockedIdentityLogAt[k] = nil
        end
    end
end)

-- ===================================================================
-- JRS PVP Server Network Events (Native JRS Core)
-- ===================================================================
RegisterNetEvent('jrs_core:server:setPvp', function(state, silent)
    local src = source
    if not src or src == 0 then return end
    Player(src).state:set('jrsPvp', state == true, true)
    TriggerClientEvent('jrs_core:client:setPvp', src, state == true, silent == true)
end)

RegisterNetEvent('jrs_core:server:togglePvp', function()
    local src = source
    if not src or src == 0 then return end
    TriggerClientEvent('jrs_core:client:togglePvp', src)
end)
end

-- Source section: server/commands.lua
do
local function notifyCommandSource(source, message, duration, isError, icon)
    message = tostring(message or "Unknown result")
    duration = tonumber(duration) or 5000

    if tonumber(source) == 0 then
        local prefix = isError and "[jrs_core][ERROR] " or "[jrs_core] "
        print(prefix .. message)
        return
    end

    TriggerClientEvent(
        'jrsCore:notify',
        tonumber(source),
        isError and 'COMMAND FAILED' or 'COMMAND SUCCESS',
        message,
        tostring(icon or 'placeholder'),
        duration
    )
end

local function notifyCommandTarget(target, message, duration, isError, icon)
    target = tonumber(target)
    if not target or not GetPlayerName(target) then return end
    TriggerClientEvent(
        'jrsCore:notify',
        target,
        isError and 'SERVER ACTION FAILED' or 'SERVER ACTION',
        tostring(message or ''),
        tostring(icon or 'placeholder'),
        tonumber(duration) or 5000
    )
end

function isAdminOrConsole(source, commandKey)
    if source == 0 then return true end

    local playerSource = tonumber(source)
    local user = jrsCore.getUser(playerSource)
    local allowed = user ~= nil and Config.CanUseCommand(user.group, commandKey)
    if not allowed then
        notifyCommandSource(playerSource, _Up(playerSource, 'command_permission_denied'), 4000, true)
        return false
    end
    return true
end

local adminCommandSuggestions = {
    {
        key = 'addwhitelist',
        help = 'suggest_addwh',
        params = {
            { name = 'suggest_param_discord_id', help = 'suggest_param_discord_id_help' },
        },
    },
    {
        key = 'removewhitelist',
        help = 'suggest_removewh',
        params = {
            { name = 'suggest_param_discord_id', help = 'suggest_param_discord_id_help' },
        },
    },
    {
        key = 'checkwhitelist',
        help = 'suggest_checkwh',
        params = {
            { name = 'suggest_param_discord_id', help = 'suggest_param_discord_id_help' },
        },
    },
    {
        key = 'setjob',
        help = 'suggest_setjob',
        params = {
            { name = 'suggest_param_player_id', help = 'suggest_param_player_id_help' },
            { name = 'suggest_param_job', help = 'suggest_param_job_help' },
            { name = 'suggest_param_grade', help = 'suggest_param_grade_help' },
        },
    },
    {
        key = 'setchar',
        help = 'suggest_setchar',
        params = {
            { name = 'suggest_param_player_id', help = 'suggest_param_player_id_help' },
            { name = 'suggest_param_char_count', help = 'suggest_param_char_count_help' },
        },
    },
    {
        key = 'delchar',
        help = 'suggest_delchar',
        params = {
            { name = 'suggest_param_player_id', help = 'suggest_param_player_id_help' },
        },
    },
    {
        key = 'setgroup',
        help = 'suggest_setgroup',
        params = {
            { name = 'suggest_param_player_id', help = 'suggest_param_player_id_help' },
            { name = 'suggest_param_group', help = 'suggest_param_group_help' },
        },
    },
    {
        key = 'giveitem',
        help = 'suggest_giveitem',
        params = {
            { name = 'suggest_param_player_id', help = 'suggest_param_player_id_help' },
            { name = 'suggest_param_item', help = 'suggest_param_item_help' },
            { name = 'suggest_param_count', help = 'suggest_param_count_help' },
        },
    },
    {
        key = 'giveweapon',
        help = 'suggest_giveweapon',
        params = {
            { name = 'suggest_param_player_id', help = 'suggest_param_player_id_help' },
            { name = 'suggest_param_weapon', help = 'suggest_param_weapon_help' },
            { name = 'suggest_param_ammo', help = 'suggest_param_ammo_help' },
        },
    },
    {
        key = 'givemoney',
        help = 'suggest_givemoney',
        params = {
            { name = 'suggest_param_player_id', help = 'suggest_param_player_id_help' },
            { name = 'suggest_param_currency', help = 'suggest_param_currency_help' },
            { name = 'suggest_param_amount', help = 'suggest_param_amount_help' },
        },
    },
    {
        key = 'revive',
        help = 'suggest_revive',
        params = {
            { name = 'suggest_param_player_id', help = 'suggest_param_player_id_help' },
        },
    },
    {
        key = 'addxp',
        help = 'suggest_addxp',
        params = {
            { name = 'suggest_param_player_id', help = 'suggest_param_player_id_help' },
            { name = 'suggest_param_amount', help = 'suggest_param_amount_help' },
            { name = 'suggest_param_reason', help = 'suggest_param_reason_help' },
        },
    },
    {
        key = 'removexp',
        help = 'suggest_removexp',
        params = {
            { name = 'suggest_param_player_id', help = 'suggest_param_player_id_help' },
            { name = 'suggest_param_amount', help = 'suggest_param_amount_help' },
            { name = 'suggest_param_reason', help = 'suggest_param_reason_help' },
        },
    },
    {
        key = 'setxp',
        help = 'suggest_setxp',
        params = {
            { name = 'suggest_param_player_id', help = 'suggest_param_player_id_help' },
            { name = 'suggest_param_amount', help = 'suggest_param_amount_help' },
        },
    },
    {
        key = 'doublexp',
        help = 'suggest_doublexp',
        params = {
            { name = 'suggest_param_multiplier', help = 'suggest_param_multiplier_help' },
            { name = 'suggest_param_minutes', help = 'suggest_param_minutes_help' },
        },
    },
    {
        key = 'tpm',
        help = 'suggest_tpm',
        params = {
            { name = 'suggest_param_player_id', help = 'suggest_param_optional_id_help' },
        },
    },
    {
        key = 'setlang',
        help = 'suggest_setlang',
        params = {
            { name = 'suggest_param_player_id', help = 'suggest_param_player_id_help' },
            { name = 'suggest_param_language', help = 'suggest_param_language_help' },
        },
    },
    {
        key = 'language',
        help = 'suggest_language',
        params = {
            { name = 'suggest_param_language', help = 'suggest_param_language_help' },
        },
    },
}

function RefreshAdminCommandSuggestions(playerSource)
    playerSource = tonumber(playerSource)
    if not playerSource then return end

    local user = jrsCore.getUser(playerSource)
    for _, suggestion in ipairs(adminCommandSuggestions) do
        local commandName = Config.Commands[suggestion.key]
        if commandName then
            TriggerClientEvent('chat:removeSuggestion', playerSource, '/' .. commandName)
        end
    end

    if not user then return end

    local suggestions = {}
    for _, suggestion in ipairs(adminCommandSuggestions) do
        local commandName = Config.Commands[suggestion.key]
        if commandName and Config.CanUseCommand(user.group, suggestion.key) then
            local params = {}
            for _, param in ipairs(suggestion.params or {}) do
                params[#params + 1] = {
                    name = _Up(playerSource, param.name),
                    help = _Up(playerSource, param.help),
                }
            end
            suggestions[#suggestions + 1] = {
                name = '/' .. commandName,
                help = _Up(playerSource, suggestion.help),
                params = params,
            }
        end
    end

    if #suggestions > 0 then
        TriggerClientEvent('chat:addSuggestions', playerSource, suggestions)
    end
end

RegisterNetEvent('jrs_core:requestCommandSuggestions')
AddEventHandler('jrs_core:requestCommandSuggestions', function()
    RefreshAdminCommandSuggestions(source)
end)

local function resolveTargetIdentifier(input)
    local raw = tostring(input or ''):gsub('%s+', '')
    if raw == '' then return nil end

    local targetServerId = tonumber(raw)
    if targetServerId and targetServerId > 0 and GetPlayerName(targetServerId) then
        for _, id in ipairs(GetPlayerIdentifiers(targetServerId)) do
            if id:sub(1, 8) == "discord:" then
                return id
            end
        end
        for _, id in ipairs(GetPlayerIdentifiers(targetServerId)) do
            if id:sub(1, 6) == "steam:" then
                return id
            end
        end
    end

    if raw:match('^%d+$') then
        return 'discord:' .. raw
    end
    return raw
end

RegisterCommand(Config.Commands.addwhitelist, function(source, args)
    if not isAdminOrConsole(source, 'addwhitelist') then return end
    if not args[1] then
        notifyCommandSource(source, _Up(source, 'usage_addwh', Config.Commands.addwhitelist), 5000, true)
        return
    end

    local identifier = resolveTargetIdentifier(args[1])
    if not identifier then
        notifyCommandSource(source, _Up(source, 'usage_addwh', Config.Commands.addwhitelist), 5000, true)
        return
    end

    local pName = (source == 0) and "Console" or GetPlayerName(source) or "Admin"
    MySQL.query.await("INSERT IGNORE INTO jrs_discord_whitelist (`identifier`, `added_by`) VALUES (?, ?)", { identifier, pName })
    MySQL.query.await("INSERT IGNORE INTO jrs_whitelist (`identifier`) VALUES (?)", { identifier })

    local message = ((JRS_AR.text_ca4901f97c74c6a9)):format(identifier)
    notifyCommandSource(source, message, 5000, false)
    if Config.Info_print then jrsCore.Debug(message) end
end)

RegisterCommand(Config.Commands.removewhitelist, function(source, args)
    if not isAdminOrConsole(source, 'removewhitelist') then return end
    if not args[1] then
        notifyCommandSource(source, _Up(source, 'usage_removewh', Config.Commands.removewhitelist), 5000, true)
        return
    end

    local identifier = resolveTargetIdentifier(args[1])
    if not identifier then
        notifyCommandSource(source, _Up(source, 'usage_removewh', Config.Commands.removewhitelist), 5000, true)
        return
    end

    MySQL.query.await("DELETE FROM jrs_discord_whitelist WHERE identifier = ?", { identifier })
    MySQL.query.await("DELETE FROM jrs_whitelist WHERE identifier = ?", { identifier })

    local message = ((JRS_AR.text_14c55bbfe34b24c8)):format(identifier)
    notifyCommandSource(source, message, 5000, false)
    if Config.Info_print then jrsCore.Debug(message) end
end)

RegisterCommand(Config.Commands.checkwhitelist, function(source, args)
    if not isAdminOrConsole(source, 'checkwhitelist') then return end
    if not args[1] then
        notifyCommandSource(source, (JRS_AR.text_e8aff52c03f28fda) .. Config.Commands.checkwhitelist .. " [discord:id / steam:id / ID]", 5000, true)
        return
    end

    local identifier = resolveTargetIdentifier(args[1])
    if not identifier then
        notifyCommandSource(source, (JRS_AR.text_ac3846e912fb8a22), 5000, true)
        return
    end

    local row = MySQL.single.await("SELECT identifier FROM jrs_discord_whitelist WHERE identifier = ? UNION SELECT identifier FROM jrs_whitelist WHERE identifier = ? LIMIT 1", { identifier, identifier })
    if row and row.identifier then
        notifyCommandSource(source, ((JRS_AR.text_0d8ef3c48180e4bb)):format(identifier), 5000, false)
    else
        notifyCommandSource(source, ((JRS_AR.text_fa98cdfde018508a)):format(identifier), 5000, true)
    end
end)

RegisterCommand(Config.Commands.setjob, function(source, args)
    if source == 0 then
        local targetId = args[1]
        local jobName = args[2]
        local jobGrade = args[3]

        if targetId and jobName and jobGrade then
            local targetUser = jrsCore.getUser(targetId)
            if targetUser then
                local changed = targetUser.getUsedCharacter.setJob(targetId, jobName, jobGrade)
                notifyCommandSource(source, changed and _Up(source, 'cmd_set_player_job_to_grade', targetId, jobName, jobGrade) or _Up(source, 'player_not_found'), 5000, changed ~= true)
                if changed then notifyCommandTarget(targetId, _Up(targetId, 'cmdt_your_job_was_set_to_grade', jobName, jobGrade), 5000, false) end
            else
                notifyCommandSource(source, _Up(source, 'player_not_found'), 5000, true)
            end
        else
            notifyCommandSource(source, _Up(source, 'usage_setjob'), 5000, true)
        end
        return
    end

    if not isAdminOrConsole(source, 'setjob') then return end

    local targetId = args[1]
    local jobName = args[2]
    local jobGrade = args[3]

    if targetId and jobName and jobGrade then
        local targetUser = jrsCore.getUser(targetId)
        if targetUser then
            local changed = targetUser.getUsedCharacter.setJob(targetId, jobName, jobGrade)
            if changed then
                notifyCommandSource(source, _Up(source, 'cmd_set_player_job_to_grade', targetId, jobName, jobGrade), 5000, false)
                notifyCommandTarget(targetId, _Up(targetId, 'cmdt_your_job_was_set_to_grade', jobName, jobGrade), 5000, false)
            else
                notifyCommandSource(source, _Up(source, 'cmd_the_job_change_failed'), 5000, true)
            end
        else
            notifyCommandSource(source, _Up(source, 'player_not_found'), 5000, true)
        end
    else
        notifyCommandSource(source, _Up(source, 'usage_setjob'), 5000, true)
    end
end)

RegisterCommand(Config.Commands.setchar, function(source, args)
    if not isAdminOrConsole(source, 'setchar') then return end

    local targetSource = tonumber(args[1])
    local charCount = tonumber(args[2])

    if not targetSource or not charCount or charCount < 1 or not GetPlayerName(targetSource) then
        notifyCommandSource(source, _Up(source, 'usage_setchar'), 5000, true)
        return
    end

    local steamHex = GetPlayerIdentifierByType(targetSource, 'steam') or GetPlayerIdentifier(targetSource)
    if not steamHex then
        notifyCommandSource(source, _Up(source, 'cmd_target_player_identifier_was_not_found'), 5000, true)
        return
    end

    if LoadedUsers[steamHex] then
        LoadedUsers[steamHex].chars = charCount
    end
    if UserBySource and UserBySource[targetSource] then
        UserBySource[targetSource].chars = charCount
    end

    if charCount == Config.Char_Count then
        -- Setting the default value removes the personal override
        exports.oxmysql:execute(
            "UPDATE jrs_users SET `chars` = @chars, `chars_override` = NULL WHERE identifier = @identifier",
            { identifier = steamHex, chars = charCount }
        )
    else
        exports.oxmysql:execute(
            "UPDATE jrs_users SET `chars` = @chars, `chars_override` = @chars WHERE identifier = @identifier",
            { identifier = steamHex, chars = charCount }
        )
    end

    if Config.Info_print then
        jrsCore.Debug("Player ID " .. targetSource .. " character count set to " .. charCount)
    end
    notifyCommandSource(source, _Up(source, 'cmd_player_character_slots_set_to', targetSource, charCount), 5000, false)
    notifyCommandTarget(targetSource, _Up(targetSource, 'cmdt_your_character_slots_were_set_to', charCount), 5000, false)
end)

RegisterCommand(Config.Commands.delchar, function(source, args)
    if not isAdminOrConsole(source, 'delchar') then return end

    local targetSource = tonumber(args[1])
    if not targetSource or not GetPlayerName(targetSource) then
        notifyCommandSource(source, _Up(source, 'usage_delchar'), 5000, true)
        return
    end

    local targetUser = jrsCore.getUser(targetSource)
    local character = targetUser and targetUser.getUsedCharacter
    if not character or not character.charIdentifier then
        notifyCommandSource(source, _Up(source, 'player_not_found'), 5000, true)
        return
    end

    local charId = tonumber(character.charIdentifier)
    exports.oxmysql:execute(
        "DELETE FROM jrs_characters WHERE charidentifier = @charidentifier",
        { charidentifier = charId },
        function(affectedRows)
            if not affectedRows or affectedRows < 1 then
                notifyCommandSource(source, _Up(source, 'cmd_character_deletion_failed_for_player', targetSource), 5000, true)
                return
            end

            local xpTable = tostring(Config.XpTable or "jrs_characters_level")
            if xpTable:match("^[%w_]+$") then
                exports.oxmysql:execute(
                    ("DELETE FROM `%s` WHERE CharIdentifier = @charidentifier"):format(xpTable),
                    { charidentifier = charId }
                )
            end

            for index, cachedCharacter in ipairs(AllCharacters) do
                if tonumber(cachedCharacter.charIdentifier) == charId then
                    table.remove(AllCharacters, index)
                    break
                end
            end

            PlayerData[targetSource] = nil
            PlayerTable[targetSource] = nil

            -- Same announcement jrs_character makes, so owned data is wiped (jrs_charwipe).
            TriggerEvent('jrs_core:server:characterDeleted', charId, character.identifier)

            if Config.Info_print then
                jrsCore.Debug("Active character for Player ID " .. targetSource .. " deleted")
            end

            notifyCommandSource(source, _Up(source, 'cmd_deleted_the_active_character_for_player', targetSource), 5000, false)
            DropPlayer(targetSource, "Your active character was deleted by an administrator.")
        end
    )
end)

RegisterCommand(Config.Commands.setgroup, function(source, args)
    if not isAdminOrConsole(source, 'setgroup') then return end

    local targetId = args[1]
    local groupName = args[2]

    if targetId and groupName then
        local targetUser = jrsCore.getUser(targetId)
        if targetUser then
            local changed = targetUser.setGroup(source, targetId, groupName)
            if changed then
                RefreshAdminCommandSuggestions(tonumber(targetId))
                notifyCommandSource(source, _Up(source, 'cmd_set_player_group_to', targetId, groupName), 5000, false)
                notifyCommandTarget(targetId, _Up(targetId, 'cmdt_your_permission_group_was_set_to', groupName), 5000, false)
            else
                notifyCommandSource(source, _Up(source, 'cmd_the_group_change_failed'), 5000, true)
            end
        else
            notifyCommandSource(source, _Up(source, 'player_not_found'), 5000, true)
        end
    else
        notifyCommandSource(source, _Up(source, 'usage_setgroup'), 5000, true)
    end
end)

RegisterCommand(Config.Commands.getplayers, function(source, args)
    if source ~= 0 then
        notifyCommandSource(source, _Up(source, 'cmd_this_command_is_available_from_the'), 5000, true)
        return
    end
    local players = GetPlayers()
    for _, id in pairs(players) do
        print("ID: " .. id .. " | Steam: " .. GetPlayerIdentifier(id) .. " | Name: " .. GetPlayerName(id))
    end
    notifyCommandSource(source, _Up(source, 'cmd_listed_connected_players', #players), 5000, false)
end)

RegisterCommand(Config.Commands.listPlayers, function(source, args)
    if not Config.DevMode then
        notifyCommandSource(source, _Up(source, 'cmd_developer_mode_is_disabled'), 5000, true)
        return
    end
    local count = 0
    print("Connected players:")
    for playerId, data in pairs(connectedPlayers) do
        count = count + 1
        print("ID: " .. playerId .. " | Steam: " .. (data.steam or "Unknown") .. " | License: " .. (data.license or "Unknown") .. " | Last Active: " .. os.date("%Y-%m-%d %H:%M:%S", data.lastActive))
    end
    notifyCommandSource(source, _Up(source, 'cmd_listed_connected_players_in_the_server', count), 5000, false)
end, true)

RegisterCommand(Config.Commands.giveitem, function(source, args)
    if not isAdminOrConsole(source, 'giveitem') then return end

    local targetId = tonumber(args[1])
    local itemName = args[2]
    local count = math.floor(tonumber(args[3]) or 1)

    if not targetId or not itemName or count <= 0 then
        notifyCommandSource(source, _Up(source, 'usage_giveitem'), 5000, true)
        return
    end

    local targetUser = jrsCore.getUser(targetId)
    if not targetUser then
        notifyCommandSource(source, _Up(source, 'player_not_found'), 5000, true)
        return
    end

    if GetResourceState('jrs_inventory') ~= 'started' then
        notifyCommandSource(source, _Up(source, 'cmd_jrs_inventory_must_be_started_before'), 6000, true)
        return
    end

    local success, reason, data = exports['jrs_inventory']:addItem(targetId, itemName, count, nil)
    data = type(data) == 'table' and data or {}
    if success ~= true then
        local reasons = {
            full = _Up(source, 'cmd_item_inventory_full'),
            invalid_item = _Up(source, 'cmd_item_unknown', tostring(itemName)),
            invalid_count = _Up(source, 'cmd_item_count_invalid'),
            player_not_found = _Up(source, 'player_not_found'),
            not_processed = _Up(source, 'cmd_item_not_processed'),
        }
        notifyCommandSource(source, reasons[tostring(reason)] or _Up(source, 'cmd_item_give_failed', tostring(reason or 'unknown')), 6000, true, itemName)
        return
    end

    local label = _UItem(source, itemName, data.label)
    notifyCommandSource(source, _Up(source, 'cmd_gave_x_to_player', count, label, targetId), 5000, false, itemName)

    if Config.Info_print then
        jrsCore.Debug("Admin gave " .. count .. "x " .. label .. " to player " .. targetId)
    end
end)

RegisterCommand(Config.Commands.giveweapon, function(source, args)
    if not isAdminOrConsole(source, 'giveweapon') then return end

    local targetId = tonumber(args[1])
    local weaponName = args[2]
    local ammo = tonumber(args[3]) or 100

    if not targetId or not weaponName then
        notifyCommandSource(source, _Up(source, 'usage_giveweapon'), 5000, true)
        return
    end

    local targetUser = jrsCore.getUser(targetId)
    if not targetUser or not targetUser.getUsedCharacter then
        notifyCommandSource(source, _Up(source, 'player_not_found'), 5000, true)
        return
    end

    if GetResourceState('jrs_inventory') ~= 'started' then
        notifyCommandSource(source, _Up(source, 'giveweapon_inventory_not_started'), 6000, true)
        return
    end

    -- The inventory export completes asynchronously and reports the real result
    -- only after the weapon limit check and database insert have finished.
    local callbackWasCalled = false
    local accepted = exports['jrs_inventory']:createWeaponOwned(
        targetId,
        weaponName,
        ammo,
        {},
        function(success, reason, data)
            callbackWasCalled = true
            data = type(data) == 'table' and data or {}

            if success then
                local serialText = data.serial_number and _Up(source, 'cmd_weapon_serial_suffix', tostring(data.serial_number)) or ''
                notifyCommandSource(source, _Up(source, 'giveweapon_success', tostring(data.weapon or weaponName), targetId) .. serialText,
                    5000,
                    false,
                    tostring(data.weapon or weaponName)
                )
                if Config.Info_print then
                    jrsCore.Debug(
                        "Admin added weapon " .. tostring(data.weapon or weaponName) ..
                        " to player " .. targetId .. " inventory slot " .. tostring(data.slot or '?')
                    )
                end
                return
            end

            if reason == 'full' then
                notifyCommandSource(source, _Up(source, 
                        'giveweapon_inventory_full',
                        targetId,
                        tonumber(data.count) or 0,
                        tonumber(data.maxWeapons) or 0
                    ),
                    6500,
                    true
                )
            elseif reason == 'invalid_weapon' then
                notifyCommandSource(source, _Up(source, 'giveweapon_invalid_weapon', tostring(weaponName)), 6000, true)
            elseif reason == 'player_not_found' then
                notifyCommandSource(source, _Up(source, 'player_not_found'), 5000, true)
            elseif reason == 'database_error' then
                notifyCommandSource(source, _Up(source, 'giveweapon_database_error'), 6000, true)
            else
                notifyCommandSource(source, _Up(source, 'giveweapon_failed', tostring(reason or 'unknown')), 6000, true)
            end
        end
    )

    -- Immediate validation errors can return false before asynchronous work starts.
    -- Most of them already invoke the callback; this fallback covers older inventory builds.
    if accepted == false and not callbackWasCalled then
        notifyCommandSource(source, _Up(source, 'giveweapon_failed', 'request rejected'), 6000, true)
    end
end)

RegisterCommand(Config.Commands.givemoney, function(source, args)
    if not isAdminOrConsole(source, 'givemoney') then return end

    local targetId = tonumber(args[1])
    local currencyType = tonumber(args[2])
    local amount = tonumber(args[3])

    if not targetId or currencyType == nil or not amount or amount <= 0 or currencyType < 0 or currencyType > 3 then
        notifyCommandSource(source, _Up(source, 'usage_givemoney', Config.Commands.givemoney), 5000, true)
        return
    end

    local targetUser = jrsCore.getUser(targetId)
    if not targetUser then
        notifyCommandSource(source, _Up(source, 'player_not_found'), 5000, true)
        return
    end

    local added = Character.addCurrency(targetId, currencyType, amount)
    if added ~= true then
        notifyCommandSource(source, _Up(source, 'cmd_the_currency_could_not_be_added'), 5000, true)
        return
    end

    -- Resolved once per audience: the admin and the target may be reading in
    -- different languages.
    local currencyKeys = { [0] = 'currency_money', [1] = 'currency_gold', [2] = 'currency_rol', [3] = 'currency_dirty' }
    local currencyKey = currencyKeys[currencyType]
    local function currencyFor(who)
        if currencyKey then return _Up(who, currencyKey) end
        return _Up(who, 'currency_unknown', tostring(currencyType))
    end
    notifyCommandSource(source, _Up(source, 'cmd_gave_to_player', amount, currencyFor(source), targetId), 5000, false, 'money')
    notifyCommandTarget(targetId, _Up(targetId, 'cmdt_you_received_from_an_administrator', amount, currencyFor(targetId)), 5000, false, 'money')

    if Config.Info_print then
        jrsCore.Debug("Admin gave " .. amount .. " type " .. currencyType .. " to player " .. targetId)
    end
end)

RegisterCommand(Config.Commands.revive, function(source, args)
    if not isAdminOrConsole(source, 'revive') then return end

    local targetId = tonumber(args[1])
    if not targetId then
        notifyCommandSource(source, _Up(source, 'usage_revive'), 5000, true)
        return
    end

    local targetUser = jrsCore.getUser(targetId)
    if not targetUser then
        notifyCommandSource(source, _Up(source, 'player_not_found'), 5000, true)
        return
    end

    TriggerClientEvent('jrs_character:revive_player', targetId, 1)
    TriggerClientEvent('jrs_metabolism:AdminRevive', targetId)
    notifyCommandSource(source, _Up(source, 'cmd_revived_player', targetId), 5000, false, 'heart')
    if tonumber(source) ~= targetId then
        notifyCommandTarget(targetId, _Up(targetId, 'cmdt_you_were_revived_by_an_administrator'), 5000, false, 'heart')
    end

    if Config.Info_print then
        jrsCore.Debug("Admin revived player " .. targetId)
    end
end)

local function getXpCommandReason(args, startIndex, fallback)
    if type(args) ~= "table" then return fallback end

    local parts = {}
    for index = startIndex, #args do
        local value = tostring(args[index] or "")
        if value ~= "" then
            parts[#parts + 1] = value
        end
    end

    if #parts == 0 then return fallback end
    return table.concat(parts, " ")
end

local function runXpChangeCommand(source, args, commandKey, operation)
    if not isAdminOrConsole(source, commandKey) then return end

    local targetId = tonumber(args[1])
    local amount = math.floor(tonumber(args[2]) or 0)

    if not targetId or amount <= 0 then
        notifyCommandSource(source, _Up(source, commandKey == 'addxp' and 'usage_addxp' or 'usage_removexp'), 5000, true)
        return
    end

    local targetUser = jrsCore.getUser(targetId)
    if not targetUser or not targetUser.getUsedCharacter then
        notifyCommandSource(source, _Up(source, 'player_not_found'), 5000, true)
        return
    end

    local reason = getXpCommandReason(args, 3, commandKey == 'addxp' and 'admin_addxp' or 'admin_removexp')
    local xpFunction = operation == 'add' and JRSXP.Add or JRSXP.Remove

    xpFunction(targetId, amount, reason, function(success, levelData, oldData, changedAmount, errorCode)
        if not success or not levelData then
            notifyCommandSource(
                source,
                _Up(source, 'cmd_unable_to_xp', operation, tostring(errorCode or "database_error")),
                5000,
                true
            )
            return
        end

        local actualAmount = math.abs(math.floor(tonumber(changedAmount) or 0))
        local pastTense = operation == 'add' and 'added to' or 'removed from'
        local targetText = operation == 'add' and 'added to your account' or 'removed from your account'

        if actualAmount == 0 then
            local limitMessage = operation == 'add'
                and ("Player %s is already at the maximum XP (Level %s)."):format(targetId, levelData.level)
                or ("Player %s already has 0 XP."):format(targetId)
            notifyCommandSource(source, limitMessage, 5000, true)
            return
        end

        notifyCommandSource(
            source,
            _Up(source, 'cmd_xp_player_total_xp_level', actualAmount,
                pastTense,
                targetId,
                levelData.totalXp,
                levelData.level),
            5000,
            false
        )

        notifyCommandTarget(
            targetId,
            _Up(targetId, 'cmdt_xp_was_total_xp_level', actualAmount,
                targetText,
                levelData.totalXp,
                levelData.level),
            5000,
            false,
            'placeholder'
        )

        if Config.Info_print then
            jrsCore.Debug(("Admin XP command: %s %s XP for player %s. Total XP: %s, Level: %s, Reason: %s"):format(
                operation,
                actualAmount,
                targetId,
                levelData.totalXp,
                levelData.level,
                reason
            ))
        end
    end)
end

RegisterCommand(Config.Commands.addxp, function(source, args)
    runXpChangeCommand(source, args, 'addxp', 'add')
end)

RegisterCommand(Config.Commands.removexp, function(source, args)
    runXpChangeCommand(source, args, 'removexp', 'remove')
end)

RegisterCommand(Config.Commands.setxp, function(source, args)
    if not isAdminOrConsole(source, 'setxp') then return end

    local targetId = tonumber(args[1])
    local amount = tonumber(args[2])

    if not targetId or not amount or amount < 0 then
        notifyCommandSource(source, _Up(source, 'usage_setxp'), 5000, true)
        return
    end

    local targetUser = jrsCore.getUser(targetId)
    if not targetUser or not targetUser.getUsedCharacter then
        notifyCommandSource(source, _Up(source, 'player_not_found'), 5000, true)
        return
    end

    JRSXP.Set(targetId, amount, "admin_setxp", function(success, levelData, oldData, changedAmount, errorCode)
        if not success or not levelData then
            notifyCommandSource(source, _Up(source, 'cmd_unable_to_set_xp', tostring(errorCode or "database_error")), 5000, true)
            return
        end

        notifyCommandSource(
            source,
            _Up(source, 'cmd_player_xp_set_to_level', targetId, levelData.totalXp, levelData.level),
            5000,
            false
        )

        notifyCommandTarget(
            targetId,
            _Up(targetId, 'cmdt_your_xp_was_set_to_current', levelData.totalXp, levelData.level),
            5000,
            false,
            'placeholder'
        )

        if Config.Info_print then
            jrsCore.Debug(("Admin set XP to %s for player %s (Level %s)"):format(
                levelData.totalXp,
                targetId,
                levelData.level
            ))
        end
    end)
end)

RegisterCommand(Config.Commands.setlevel or 'setlevel', function(source, args)
    if not isAdminOrConsole(source, 'setlevel') then return end

    local targetId = tonumber(args[1])
    local level = tonumber(args[2])

    if not targetId or not level or level < 1 then
        notifyCommandSource(source, _Up(source, 'usage_setlevel') or "Usage: /setlevel [id] [level 1-100]", 5000, true)
        return
    end

    local targetUser = jrsCore.getUser(targetId)
    if not targetUser or not targetUser.getUsedCharacter then
        notifyCommandSource(source, _Up(source, 'player_not_found'), 5000, true)
        return
    end

    JRSXP.SetLevel(targetId, level, "admin_setlevel", function(success, levelData, oldData, changedAmount, errorCode)
        if not success or not levelData then
            notifyCommandSource(source, _Up(source, 'cmd_unable_to_set_level', tostring(errorCode or "database_error")), 5000, true)
            return
        end

        notifyCommandSource(
            source,
            _Up(source, 'cmd_player_level_set_to_total_xp', targetId, levelData.level, levelData.totalXp),
            5000,
            false
        )

        notifyCommandTarget(
            targetId,
            _Up(targetId, 'cmdt_your_level_was_set_to_total', levelData.level, levelData.totalXp),
            5000,
            false,
            'placeholder'
        )

        if Config.Info_print then
            jrsCore.Debug(("Admin set Level to %s for player %s (Total XP: %s)"):format(
                levelData.level,
                targetId,
                levelData.totalXp
            ))
        end
    end)
end)

RegisterCommand(Config.Commands.addlevel or 'addlevel', function(source, args)
    if not isAdminOrConsole(source, 'addlevel') then return end

    local targetId = tonumber(args[1])
    local amount = tonumber(args[2])

    if not targetId or not amount or amount == 0 then
        notifyCommandSource(source, _Up(source, 'usage_addlevel') or "Usage: /addlevel [id] [amount]", 5000, true)
        return
    end

    local targetUser = jrsCore.getUser(targetId)
    if not targetUser or not targetUser.getUsedCharacter then
        notifyCommandSource(source, _Up(source, 'player_not_found'), 5000, true)
        return
    end

    JRSXP.AddLevel(targetId, amount, "admin_addlevel", function(success, levelData, oldData, changedAmount, errorCode)
        if not success or not levelData then
            notifyCommandSource(source, _Up(source, 'cmd_unable_to_add_level', tostring(errorCode or "database_error")), 5000, true)
            return
        end

        notifyCommandSource(
            source,
            _Up(source, 'cmd_level_s_added_to_player_current', amount, targetId, levelData.level, levelData.totalXp),
            5000,
            false
        )

        notifyCommandTarget(
            targetId,
            _Up(targetId, 'cmdt_level_s_added_to_your_character', amount, levelData.level, levelData.totalXp),
            5000,
            false,
            'placeholder'
        )

        if Config.Info_print then
            jrsCore.Debug(("Admin added %s Level(s) to player %s. Current Level: %s (Total XP: %s)"):format(
                amount,
                targetId,
                levelData.level,
                levelData.totalXp
            ))
        end
    end)
end)


local function formatDoubleXpMultiplier(value)
    local multiplier = tonumber(value) or 1.0
    if math.floor(multiplier) == multiplier then
        return tostring(math.floor(multiplier))
    end
    return string.format('%.2f', multiplier):gsub('0+$', ''):gsub('%.$', '')
end

local function formatDoubleXpRemaining(totalSeconds)
    totalSeconds = math.max(0, math.floor(tonumber(totalSeconds) or 0))
    local hours = math.floor(totalSeconds / 3600)
    local minutes = math.floor((totalSeconds % 3600) / 60)
    local seconds = totalSeconds % 60
    if hours > 0 then
        return ('%02d:%02d:%02d'):format(hours, minutes, seconds)
    end
    return ('%02d:%02d'):format(minutes, seconds)
end

RegisterCommand(Config.Commands.doublexp, function(source, args)
    if not isAdminOrConsole(source, 'doublexp') then return end

    local action = string.lower(tostring(args[1] or ''))

    if action == 'status' then
        local state = JRSDoubleXP and JRSDoubleXP.GetState and JRSDoubleXP.GetState() or { active = false }
        if state.active ~= true then
            notifyCommandSource(source, _Up(source, 'cmd_xp_boost_is_currently_inactive'), 5000, false)
            return
        end

        notifyCommandSource(
            source,
            _Up(source, 'cmd_x_xp_is_active_time_remaining', formatDoubleXpMultiplier(state.multiplier),
                formatDoubleXpRemaining(state.remainingSeconds)),
            6000,
            false
        )
        return
    end

    if action == 'stop' or action == 'off' or action == '0' then
        local stopped = JRSDoubleXP and JRSDoubleXP.Stop and JRSDoubleXP.Stop('admin_command') or false
        if stopped then
            notifyCommandSource(source, _Up(source, 'cmd_xp_boost_stopped'), 5000, false)
        else
            notifyCommandSource(source, _Up(source, 'cmd_xp_boost_is_already_inactive'), 5000, true)
        end
        return
    end

    local multiplier = tonumber(args[1])
    local minutes = math.floor(tonumber(args[2]) or 0)
    local maximumMultiplier = tonumber(Config.DoubleXP and Config.DoubleXP.maxMultiplier) or 10.0
    local maximumMinutes = math.floor(tonumber(Config.DoubleXP and Config.DoubleXP.maxDurationMinutes) or 10080)

    if not multiplier or multiplier <= 1.0 or multiplier > maximumMultiplier or minutes <= 0 or minutes > maximumMinutes then
        notifyCommandSource(
            source,
            _Up(source, 'cmd_usage_multiplier_1_up_to_minutes', tostring(Config.Commands.doublexp or 'doublexp'),
                formatDoubleXpMultiplier(maximumMultiplier),
                maximumMinutes),
            7000,
            true
        )
        return
    end

    local startedBy = source == 0 and 'console' or (GetPlayerName(source) or ('player:' .. tostring(source)))
    local accepted, errorCode = JRSDoubleXP.Start(multiplier, minutes, startedBy, function(success, asyncError, state)
        if not success then
            notifyCommandSource(source, _Up(source, 'cmd_unable_to_start_xp_boost', tostring(asyncError or 'database_error')), 6000, true)
            return
        end

        notifyCommandSource(
            source,
            _Up(source, 'cmd_started_x_xp_for_minute', formatDoubleXpMultiplier(state and state.multiplier or multiplier),
                minutes,
                minutes == 1 and '' or 's'),
            6000,
            false
        )
    end)

    if accepted == false then
        notifyCommandSource(source, _Up(source, 'cmd_unable_to_start_xp_boost', tostring(errorCode or 'invalid_settings')), 6000, true)
    end
end)

-- Admin teleport commands
local pendingAdminTeleports = {}


RegisterCommand(Config.Commands.tpm, function(source, args)
    if source == 0 or not isAdminOrConsole(source, 'tpm') then return end

    -- Without an ID, /tpm works as an alias for /tpw.
    if not args[1] then
        TriggerClientEvent('jrs_core:adminTeleportToWaypoint', source)
        return
    end

    local targetId = tonumber(args[1])
    if not targetId then
        notifyCommandSource(source, _Up(source, 'usage_tpm'), 4000, true)
        return
    end

    if not GetPlayerName(targetId) then
        notifyCommandSource(source, _Up(source, 'player_not_found'), 4000, true)
        return
    end

    local request = { requester = source }
    pendingAdminTeleports[targetId] = request
    TriggerClientEvent('jrs_core:getCoords', targetId)

    SetTimeout(5000, function()
        if pendingAdminTeleports[targetId] == request then
            pendingAdminTeleports[targetId] = nil
            if GetPlayerName(source) then
                notifyCommandSource(source, _Up(source, 'teleport_target_timeout'), 4000, true)
            end
        end
    end)
end, false)

AddEventHandler('jrs_core:returnCoords', function(coords)
    local targetId = source
    local request = pendingAdminTeleports[targetId]
    if not request then return end
    pendingAdminTeleports[targetId] = nil

    local requester = request.requester
    if not GetPlayerName(requester) or type(coords) ~= 'table' then return end

    local x, y, z = tonumber(coords.x), tonumber(coords.y), tonumber(coords.z)
    local heading = tonumber(coords.heading) or 0.0
    if not x or not y or not z or x ~= x or y ~= y or z ~= z then return end

    TriggerClientEvent('jrs_core:teleportToCoords', requester, x, y, z, heading)
    notifyCommandSource(requester, _Up(requester, 'teleport_success'), 3000, false)
end)

-- RDO Currency Commands (/gold, /cash)
RegisterCommand('gold', function(source)
    local src = tonumber(source)
    if not src or src <= 0 then return end
    local user = jrsCore and jrsCore.getUser and jrsCore.getUser(src)
    local character = user and user.getUsedCharacter
    if not character then return end
    local gold = tonumber(character.gold) or 0.0
    TriggerClientEvent('jrs_core:sendRightTipNotification', src,
        string.format('Gold Bars: %.2f 𝕲', gold), 5000)
end, false)

RegisterCommand('cash', function(source)
    local src = tonumber(source)
    if not src or src <= 0 then return end
    local user = jrsCore and jrsCore.getUser and jrsCore.getUser(src)
    local character = user and user.getUsedCharacter
    if not character then return end
    local money = tonumber(character.money) or 0.0
    local gold = tonumber(character.gold) or 0.0
    TriggerClientEvent('jrs_core:sendRightTipNotification', src,
        string.format('Cash: $%.2f | Gold: %.2f 𝕲', money, gold), 5000)
end, false)

local function formatRemainingFriendly(totalSeconds)
    totalSeconds = math.max(0, math.floor(tonumber(totalSeconds) or 0))
    local hours = math.floor(totalSeconds / 3600)
    local minutes = math.floor((totalSeconds % 3600) / 60)
    local seconds = totalSeconds % 60
    if hours > 0 then
        return ((JRS_AR.text_382470c8b01a1eaf)):format(hours, minutes)
    elseif minutes > 0 then
        return ((JRS_AR.text_6869dbc8195c0fd8)):format(minutes, seconds)
    end
    return ((JRS_AR.text_50e700ee4a567d2f)):format(seconds)
end

local function handleCheckBoost(source)
    local src = tonumber(source)
    if not src or src <= 0 then return end

    local personalState = JRSPersonalXP and JRSPersonalXP.GetState and JRSPersonalXP.GetState(src) or { active = false }
    local globalState = JRSDoubleXP and JRSDoubleXP.GetState and JRSDoubleXP.GetState() or { active = false }

    local lines = {}
    if personalState.active == true and (tonumber(personalState.remainingSeconds) or 0) > 0 then
        lines[#lines + 1] = ((JRS_AR.text_b2036cb9342de5a3)):format(
            formatDoubleXpMultiplier(personalState.multiplier),
            formatRemainingFriendly(personalState.remainingSeconds)
        )
    else
        lines[#lines + 1] = (JRS_AR.text_579674e2227c5b9f)
    end

    if globalState.active == true and (tonumber(globalState.remainingSeconds) or 0) > 0 then
        lines[#lines + 1] = ((JRS_AR.text_07c7b56db04c2def)):format(
            formatDoubleXpMultiplier(globalState.multiplier),
            formatRemainingFriendly(globalState.remainingSeconds)
        )
    end

    TriggerClientEvent('jrsCore:notify', src, 'XP BOOST', table.concat(lines, '\n'), 'placeholder', 8000)
end

RegisterCommand('myboost', handleCheckBoost, false)
RegisterCommand('boost', handleCheckBoost, false)
end

