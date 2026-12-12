-- JRS server runtime; sections execute in manifest order.

-- Source section: server/permissions.lua
do
-- ============================================================================
-- jrs_core / server/permissions.lua
-- Admin-group / per-command permission checks.
--
-- Moved out of config/config.lua (2026-09-18 config cleanup) so that file
-- stays values-only for buyers. The data these functions read
-- (Config.AdminGroups, Config.CommandPermissions) still lives in
-- config/config.lua; only the logic lives here. Exported by server/api.lua as
-- 'CanUseCommand' / 'IsAdmin' for other resources - do not rename these
-- Config.* function names without also updating server/api.lua,
-- server/commands.lua, server/hud_export.lua and server/performance.lua.
-- ============================================================================

function Config.IsAdminGroup(group)
    if group == nil then return false end
    if string.lower(tostring(group)) == 'owner' then return true end
    return Config.AdminGroups[string.lower(tostring(group))] == true
end

function Config.CanUseCommand(group, commandKey)
    if group == nil then return false end
    if string.lower(tostring(group)) == 'owner' then return true end
    local allowedGroups = Config.CommandPermissions[commandKey]
    if allowedGroups == nil then return Config.IsAdminGroup(group) end

    local normalizedGroup = string.lower(tostring(group))
    for _, allowedGroup in ipairs(allowedGroups) do
        if normalizedGroup == string.lower(tostring(allowedGroup)) then
            return true
        end
    end
    return false
end
end

-- Source section: server/job_identity.lua
do
-- Shared server-side employment policy. No client event or inventory item can
-- grant identity eligibility. Offline hires use the same character registry.
JRSJobIdentity = {}
function JRSJobIdentity.CanAssign(charId, job)
    local cfg = Config.JobIdentity or {}
    if cfg.Required == false then return true end
    job = tostring(job or ''):lower():match('^%s*(.-)%s*$')
    if job == 'unemployed' then return true end
    if job == '' then return false, 'invalid_job' end
    charId = tostring(charId or '')
    if charId == '' then return false, 'identity_required' end
    local ok, rows = pcall(function()
        return exports.oxmysql:executeSync(
            'SELECT `charid` FROM `jrs_idcard` WHERE `charid` = ? LIMIT 1', { charId })
    end)
    if not ok or type(rows) ~= 'table' then return false, 'identity_unavailable' end
    if not rows[1] or tostring(rows[1].charid) ~= charId then return false, 'identity_required' end
    return true
end
exports('CanAssignCharacterJob', JRSJobIdentity.CanAssign)
end

-- Source section: server/daily_challenges.lua
do
-- jrs_core / Red Dead Online Daily Challenges Server Module
JRSDaily = JRSDaily or {}

local playerStreaks = {}       -- [charidentifier] = { streakDays = n, lastDate = "YYYY-MM-DD" }
local playerDailyProgress = {}  -- [charidentifier] = { [challengeId] = progress, completed = { [challengeId] = true }, allBonusClaimed = bool }

local function getTodayDate()
    return os.date('%Y-%m-%d')
end

local function getYesterdayDate()
    local yesterdayTime = os.time() - 86400
    return os.date('%Y-%m-%d', yesterdayTime)
end

-- Deterministically select today's challenges based on the day of the year
function JRSDaily.GetTodayChallenges()
    local cfg = Config.DailyChallenges
    if not cfg or not cfg.Enabled then return {} end

    local pool = cfg.ChallengePool or {}
    local count = math.min(#pool, cfg.SlotsCount or 7)
    if count <= 0 then return {} end

    local dayOfYear = tonumber(os.date('%j')) or 1
    local year = tonumber(os.date('%Y')) or 1899
    local seed = (year * 1000) + dayOfYear

    -- Pseudo-random shuffle based on date
    local selected = {}
    local available = {}
    for i, v in ipairs(pool) do available[i] = v end

    local pseudoRandom = function(max)
        seed = (seed * 1103515245 + 12345) % 2147483648
        return (seed % max) + 1
    end

    while #selected < count and #available > 0 do
        local idx = pseudoRandom(#available)
        selected[#selected + 1] = available[idx]
        table.remove(available, idx)
    end

    return selected
end

local function getCharId(playerSource)
    local user = jrsCore and jrsCore.getUser and jrsCore.getUser(playerSource)
    local character = user and user.getUsedCharacter
    return character and character.charIdentifier or nil
end

local function getStreakMultiplier(streakDays)
    local tiers = (Config.DailyChallenges and Config.DailyChallenges.Streak and Config.DailyChallenges.Streak.Tiers) or {}
    for _, tier in ipairs(tiers) do
        if streakDays >= tier.minDays then
            return tier.multiplier
        end
    end
    return 1.0
end

local function ensurePlayerLoaded(playerSource, callback)
    local charId = getCharId(playerSource)
    if not charId then
        if callback then callback(nil) end
        return
    end

    local today = getTodayDate()
    if playerDailyProgress[charId] and playerDailyProgress[charId].date == today then
        if callback then callback(playerDailyProgress[charId]) end
        return
    end

    -- Reset or initialize for today
    playerDailyProgress[charId] = {
        date = today,
        progress = {},
        completed = {},
        allBonusClaimed = false
    }

    if not playerStreaks[charId] then
        playerStreaks[charId] = { streakDays = 0, lastDate = "" }
    end

    local streak = playerStreaks[charId]
    local yesterday = getYesterdayDate()
    if streak.lastDate ~= today and streak.lastDate ~= yesterday and streak.lastDate ~= "" then
        -- Streak broken
        streak.streakDays = 0
    end

    if callback then callback(playerDailyProgress[charId]) end
end

-- Add progress to a challenge type
function JRSDaily.Progress(playerSource, jobKey, count)
    playerSource = tonumber(playerSource)
    count = math.max(1, tonumber(count) or 1)
    if not playerSource or playerSource <= 0 then return end

    local charId = getCharId(playerSource)
    if not charId then return end

    ensurePlayerLoaded(playerSource, function(data)
        if not data then return end
        local todayChallenges = JRSDaily.GetTodayChallenges()

        for _, challenge in ipairs(todayChallenges) do
            if challenge.job == jobKey and not data.completed[challenge.id] then
                local current = (data.progress[challenge.id] or 0) + count
                data.progress[challenge.id] = current

                if current >= challenge.target then
                    -- Mark completed
                    data.completed[challenge.id] = true

                    -- Update streak if first challenge of today
                    local streak = playerStreaks[charId]
                    local today = getTodayDate()
                    if streak.lastDate ~= today then
                        streak.streakDays = streak.streakDays + 1
                        streak.lastDate = today
                        local maxDays = Config.DailyChallenges.Streak.ResetDays or 28
                        if streak.streakDays > maxDays then streak.streakDays = 1 end
                    end

                    -- Calculate rewards with streak multiplier
                    local mult = getStreakMultiplier(streak.streakDays)
                    local baseGold = Config.DailyChallenges.BaseGold or 0.20
                    local baseCash = Config.DailyChallenges.BaseCash or 15.00
                    local baseXp = Config.DailyChallenges.BaseXp or 200

                    local finalGold = math.floor((baseGold * mult) * 100 + 0.5) / 100
                    local finalCash = math.floor((baseCash * mult) * 100 + 0.5) / 100

                    -- Award Gold & Cash & XP
                    pcall(function()
                        if exports.jrs_core and exports.jrs_core.AddGold then
                            exports.jrs_core:AddGold(playerSource, finalGold)
                        end
                        if exports.jrs_core and exports.jrs_core.AddMoney then
                            exports.jrs_core:AddMoney(playerSource, finalCash)
                        end
                        if JRSXP and type(JRSXP.Add) == 'function' then
                            JRSXP.Add(playerSource, baseXp, 'daily-challenge')
                        end
                    end)

                    TriggerClientEvent('jrs_core:sendRightTipNotification', playerSource,
                        string.format("⭐ Challenge Complete: %s! (+%.2f 𝕲 | +$%.2f) [Streak: %d Days (%.1fx)]",
                            challenge.title, finalGold, finalCash, streak.streakDays, mult), 8000)

                    -- Check if all completed for bonus
                    local allDone = true
                    for _, c in ipairs(todayChallenges) do
                        if not data.completed[c.id] then
                            allDone = false
                            break
                        end
                    end

                    if allDone and not data.allBonusClaimed then
                        data.allBonusClaimed = true
                        local bonusGold = Config.DailyChallenges.AllCompletedBonusGold or 0.60
                        local bonusCash = Config.DailyChallenges.AllCompletedBonusCash or 50.00
                        pcall(function()
                            if exports.jrs_core and exports.jrs_core.AddGold then
                                exports.jrs_core:AddGold(playerSource, bonusGold)
                            end
                            if exports.jrs_core and exports.jrs_core.AddMoney then
                                exports.jrs_core:AddMoney(playerSource, bonusCash)
                            end
                        end)

                        TriggerClientEvent('jrs_core:sendRightTipNotification', playerSource,
                            string.format("🏆 ALL 7 DAILY CHALLENGES COMPLETED! (+%.2f 𝕲 | +$%.2f Bonus)",
                                bonusGold, bonusCash), 10000)
                    end
                end
            end
        end
    end)
end

-- Hook into job XP additions (event bus)
AddEventHandler('jrs_core:server:jobXpAdded', function(playerSource, jobKey, amount, reason)
    JRSDaily.Progress(playerSource, jobKey, 1)
end)

-- Generic activity action event
-- Server-only on purpose: this used to be RegisterNetEvent, so any client could
-- fire it with any key and a huge count and complete every daily challenge.
-- Every real caller (herbs, hunting, delivery, bounty, auction) is a server script.
AddEventHandler('jrs_core:server:dailyActivity', function(actionKey, count)
    local src = tonumber(source)
    if not src or src <= 0 then return end
    JRSDaily.Progress(src, tostring(actionKey or ''), math.min(100, math.floor(tonumber(count) or 1)))
end)

-- Command to view daily challenges
RegisterCommand('challenges', function(source)
    local src = tonumber(source)
    if not src or src <= 0 then return end

    local charId = getCharId(src)
    if not charId then return end

    ensurePlayerLoaded(src, function(data)
        local todayChallenges = JRSDaily.GetTodayChallenges()
        local streak = playerStreaks[charId] or { streakDays = 0 }
        local mult = getStreakMultiplier(streak.streakDays)

        TriggerClientEvent('jrs_core:sendRightTipNotification', src,
            string.format("📅 Daily Challenges (Streak: %d days | %.1fx Gold Multiplier):", streak.streakDays, mult), 7000)

        for i, c in ipairs(todayChallenges) do
            local current = (data and data.progress and data.progress[c.id]) or 0
            local done = data and data.completed and data.completed[c.id]
            local status = done and "✅ COMPLETE" or string.format("(%d/%d)", math.min(c.target, current), c.target)
            TriggerClientEvent('chat:addMessage', src, {
                args = { "Daily Challenge", string.format("%d. %s: %s", i, c.title, status) }
            })
        end
    end)
end, false)

RegisterCommand('daily', function(source)
    ExecuteCommand('challenges')
end, false)

exports('ProgressDailyChallenge', function(playerSource, jobKey, count)
    return JRSDaily.Progress(playerSource, jobKey, count)
end)

exports('GetDailyChallenges', function()
    return JRSDaily.GetTodayChallenges()
end)
end

-- Source section: server/core.lua
do
LoadedUsers = {}
UserBySource = {}
AllCharacters = {}
CanSaveCoords = {}
PlayerTable = {}
PlayerData = {}

jrsCore = {}
Character = {}
User = {}

-- Account permission-group cache. The users table remains authoritative, while
-- these helpers keep LoadedUsers/UserBySource/PlayerData synchronized so every
-- resource sees the same group immediately.
local groupSyncBusy = {}
local groupLastMutation = {}

local function normalizeGroupName(value)
    local group = tostring(value or '')
    group = group:match('^%s*(.-)%s*$') or ''
    return string.lower(group)
end

-- Explicit and one-time bootstrap owners retain the full owner group.
local function isCoreOwnerIdentifier(identifier)
    local owners = Config.CoreOwners
    local wanted = string.lower(tostring(identifier or ''))
    if wanted == '' then return false end
    if type(owners) == 'table' and owners[wanted] == true then return true end
    return type(JRSAccountBootstrap) == 'table'
        and JRSAccountBootstrap.IsOwnerIdentifier(wanted) or false
end

local function isCoreOwnerSource(source)
    local src = tonumber(source)
    if not src or src <= 0 then return false end
    if IsPlayerAceAllowed(src, 'jrscore.owner') then return true end
    for _, identifier in ipairs(GetPlayerIdentifiers(src)) do
        if isCoreOwnerIdentifier(identifier) then return true end
    end
    return false
end

-- Keep the persisted users.group in step with Config.CoreOwners. Fire-and-forget:
-- the in-memory value is already authoritative for the current connection.
local function persistCoreOwnerGroup(identifier)
    if not isCoreOwnerIdentifier(identifier) then return end
    exports.oxmysql:execute(
        "UPDATE jrs_users SET `group` = 'owner' WHERE identifier = @identifier AND (`group` IS NULL OR `group` <> 'owner')",
        { identifier = identifier }
    )
end

jrsCore.IsCoreOwnerIdentifier = isCoreOwnerIdentifier
jrsCore.IsCoreOwnerSource = isCoreOwnerSource
exports('IsCoreOwnerSource', isCoreOwnerSource)
exports('IsCoreOwner', isCoreOwnerSource)
exports('IsCoreOwnerIdentifier', isCoreOwnerIdentifier)

local function getCoreIdentifier(source)
    return GetPlayerIdentifierByType(source, "steam") or GetPlayerIdentifier(source)
end

local function getCoreIdentifierSet(source)
    local identifiers = {}
    for _, identifier in ipairs(GetPlayerIdentifiers(source)) do
        identifiers[identifier] = true
    end
    return identifiers
end

local function findLoadedUserByIdentifier(identifier)
    if identifier == nil then return nil end

    local direct = LoadedUsers[identifier]
    if direct then return direct end

    local wanted = tostring(identifier)
    for loadedIdentifier, user in pairs(LoadedUsers) do
        if tostring(loadedIdentifier) == wanted then
            return user
        end
    end
    return nil
end

local function sourceOwnsIdentifier(source, identifier)
    if identifier == nil then return false end
    local identifiers = getCoreIdentifierSet(source)
    return identifiers[tostring(identifier)] == true
end

local function loadUserForSelection(identifier)
    local existing = findLoadedUserByIdentifier(identifier)
    if existing then return existing end

    local deferred = promise.new()
    exports.oxmysql:execute(
        'SELECT * FROM jrs_users WHERE identifier = @identifier LIMIT 1',
        { identifier = identifier },
        function(result)
            deferred:resolve(result and result[1] or false)
        end
    )

    local row = Citizen.Await(deferred)
    if not row then return nil end

    local user = {
        identifier = row.identifier,
        group = row.group or 'user',
        chars = tonumber(row.chars_override) or tonumber(row.chars) or tonumber(Config.Char_Count) or 1,
        warnings = tonumber(row.warnings) or 0,
        banned = tonumber(row.banned) or 0,
        setUsedCharacter = User.setUsedCharacter,
        addCharacter = jrsCore.addCharacter,
        setGroup = User.setGroup,
    }

    -- Core owners always load with the owner group, whatever the row says.
    if isCoreOwnerIdentifier(row.identifier) then
        user.group = 'owner'
        persistCoreOwnerGroup(row.identifier)
    end

    LoadedUsers[row.identifier] = user
    return user
end

local function getActiveCharacter(source)
    local src = tonumber(source)
    if not src then return nil end

    if type(jrsCore.GetCharacter) == "function" then
        return jrsCore.GetCharacter(src)
    end

    local user = jrsCore.getUser and jrsCore.getUser(src) or nil
    local character = user and user.getUsedCharacter or nil
    return type(character) == "table" and character or nil
end

local function getSourceFromTarget(target)
    if not target then return nil end
    if target.source and tonumber(target.source) and tonumber(target.source) > 0 then
        return tonumber(target.source)
    end
    if target.playerSource and tonumber(target.playerSource) and tonumber(target.playerSource) > 0 then
        return tonumber(target.playerSource)
    end
    local charId = tonumber(target.charIdentifier)
    if charId and PlayerData then
        for src, pData in pairs(PlayerData) do
            if tonumber(pData.charIdentifier) == charId then
                return tonumber(src)
            end
        end
    end
    return nil
end

local function applyCharacterRow(target, row)
    if type(target) ~= "table" or type(row) ~= "table" then return false end

    target.setJob = Character.setJob
    target.setMeta = Character.setMeta
    target.addCurrency = Character.addCurrency
    target.removeCurrency = Character.removeCurrency
    target.buySkin = Character.buySkin
    target.changeSkin = Character.changeSkin
    target.buySkinPlayer = Character.buySkinPlayer

    target.addXP = function(arg1, arg2, arg3, arg4)
        local src, amt, rsn, cb
        if tonumber(arg1) and tonumber(arg2) then
            src, amt, rsn, cb = tonumber(arg1), tonumber(arg2), arg3, arg4
        else
            src = getSourceFromTarget(target)
            amt, rsn, cb = tonumber(arg1), arg2, arg3
        end
        if not src then return false, 'player_not_found' end
        return JRSXP.Add(src, amt, rsn, cb)
    end
    target.addXp = target.addXP
    target.AddXP = target.addXP

    target.removeXP = function(arg1, arg2, arg3, arg4)
        local src, amt, rsn, cb
        if tonumber(arg1) and tonumber(arg2) then
            src, amt, rsn, cb = tonumber(arg1), tonumber(arg2), arg3, arg4
        else
            src = getSourceFromTarget(target)
            amt, rsn, cb = tonumber(arg1), arg2, arg3
        end
        if not src then return false, 'player_not_found' end
        return JRSXP.Remove(src, amt, rsn, cb)
    end
    target.removeXp = target.removeXP
    target.RemoveXP = target.removeXP

    target.setXP = function(arg1, arg2, arg3, arg4)
        local src, amt, rsn, cb
        if tonumber(arg1) and tonumber(arg2) then
            src, amt, rsn, cb = tonumber(arg1), tonumber(arg2), arg3, arg4
        else
            src = getSourceFromTarget(target)
            amt, rsn, cb = tonumber(arg1), arg2, arg3
        end
        if not src then return false, 'player_not_found' end
        return JRSXP.Set(src, amt, rsn, cb)
    end
    target.setXp = target.setXP
    target.SetXP = target.setXP

    target.getXP = function()
        return target.xp or 0
    end
    target.getXp = target.getXP
    target.GetXP = target.getXP

    target.getLevel = function()
        return target.level or 1
    end
    target.getLvl = target.getLevel
    target.GetLevel = target.getLevel

    target.setLevel = function(arg1, arg2, arg3, arg4)
        local src, lvl, rsn, cb
        if tonumber(arg1) and tonumber(arg2) then
            src, lvl, rsn, cb = tonumber(arg1), tonumber(arg2), arg3, arg4
        else
            src = getSourceFromTarget(target)
            lvl, rsn, cb = tonumber(arg1), arg2, arg3
        end
        if not src then return false, 'player_not_found' end
        return JRSXP.SetLevel(src, lvl, rsn, cb)
    end
    target.setLvl = target.setLevel
    target.SetLevel = target.setLevel

    target.addLevel = function(arg1, arg2, arg3, arg4)
        local src, delta, rsn, cb
        if tonumber(arg1) and tonumber(arg2) then
            src, delta, rsn, cb = tonumber(arg1), tonumber(arg2), arg3, arg4
        else
            src = getSourceFromTarget(target)
            delta, rsn, cb = tonumber(arg1), arg2, arg3
        end
        if not src then return false, 'player_not_found' end
        return JRSXP.AddLevel(src, delta, rsn, cb)
    end
    target.addLvl = target.addLevel
    target.AddLevel = target.addLevel

    target.removeLevel = function(arg1, arg2, arg3, arg4)
        local src, delta, rsn, cb
        if tonumber(arg1) and tonumber(arg2) then
            src, delta, rsn, cb = tonumber(arg1), tonumber(arg2), arg3, arg4
        else
            src = getSourceFromTarget(target)
            delta, rsn, cb = tonumber(arg1), arg2, arg3
        end
        if not src then return false, 'player_not_found' end
        return JRSXP.RemoveLevel(src, delta, rsn, cb)
    end
    target.removeLvl = target.removeLevel
    target.RemoveLevel = target.removeLevel

    target.identifier = row.identifier
    target.charIdentifier = tonumber(row.charidentifier or row.charIdentifier)
    target.firstname = row.firstname
    target.lastname = row.lastname
    target.skin = row.skinPlayer or row.skin or '{}'
    target.comp = row.compPlayer or row.comp or '{}'
    target.inventory = row.inventory or '[]'
    target.meta = row.meta or '{}'
    target.money = tonumber(row.money) or 0
    target.gold = tonumber(row.gold) or 0
    target.rol = tonumber(row.rol) or 0
    target.dirtymoney = tonumber(row.dirtymoney) or tonumber(target.dirtymoney) or 0
    target.job = row.job or 'unemployed'
    target.jobgrade = tonumber(row.jobgrade) or 0
    target.joblabel = row.joblabel or row.job or 'unemployed'
    target.onduty = (row.onduty == true or tonumber(row.onduty) == 1)
    target.multijobs = type(row.multijobs) == 'table' and row.multijobs or (function()
        local ok, value = pcall(json.decode, row.multijobs or '{}')
        return ok and type(value) == 'table' and value or {}
    end)()
    target.skills = type(row.skills) == 'table' and row.skills or (function()
        local ok, value = pcall(json.decode, row.skills or '{}')
        return ok and type(value) == 'table' and value or {}
    end)()
    target.nickname = row.nickname or ''
    target.occupation = row.occupation or ''
    target.dateofbirth = row.dateofbirth
    target.character_desc = row.character_desc or ''
    target.gender = row.gender
    target.last_played = row.last_played
    target.appearance_version = tonumber(row.appearance_version) or 1
    target.healthState = type(row.health_state) == 'table' and row.health_state or (function()
        local ok, value = pcall(json.decode, row.health_state or '{}')
        return ok and type(value) == 'table' and value or {}
    end)()
    target.coords = row.coords or '{}'
    return target.identifier ~= nil and target.charIdentifier ~= nil
end

-- Synchronize a character row supplied by jrs_character into the authoritative
-- core cache before selection. This avoids stale AllCharacters data after a
-- new character is created or when the asynchronous startup query is late.
function jrsCore.CacheCharacterRow(row)
    if type(row) ~= "table" then return false end

    local identifier = row.identifier
    local charIdentifier = tonumber(row.charidentifier or row.charIdentifier)
    if identifier == nil or charIdentifier == nil then return false end

    local cachedCharacter = nil
    for _, character in ipairs(AllCharacters) do
        if tostring(character.identifier) == tostring(identifier)
            and tonumber(character.charIdentifier) == charIdentifier then
            cachedCharacter = character
            break
        end
    end

    if not cachedCharacter then
        cachedCharacter = {}
        table.insert(AllCharacters, cachedCharacter)
    end

    if not applyCharacterRow(cachedCharacter, row) then
        return nil
    end
    return cachedCharacter
end

function Character.setJob(source, job, grade)
    grade = tonumber(grade) or 0
    if not source or not job then
        jrsCore.Error("Character.setJob(source, job, grade) - missing arguments")
        return false
    end

    local character = getActiveCharacter(source)
    if not character then return false end
    local identifier = character.identifier
    local charIdentifier = character.charIdentifier

    local allowed, reason = JRSJobIdentity.CanAssign(charIdentifier, job)
    if not allowed then
        TriggerClientEvent('jrsCore:notify', tonumber(source), 'IDENTITY REQUIRED',
            reason == 'identity_unavailable' and _U('core_identity_verification_is_unavailable_try_again')
                or _U('core_you_must_obtain_your_own_identity'), 'placeholder', 5000)
        return false, reason
    end
    -- The registry query yields; never mutate a different/reconnected character.
    if getActiveCharacter(source) ~= character or character.identifier ~= identifier
        or character.charIdentifier ~= charIdentifier then return false, 'character_changed' end
    character.job = tostring(job)
    character.jobgrade = grade

    if type(character.multijobs) ~= 'table' then character.multijobs = {} end
    character.multijobs[tostring(job)] = character.multijobs[tostring(job)] or {
        grade = tonumber(grade) or 0,
        label = tostring(character.joblabel or job)
    }
    character.multijobs[tostring(job)].grade = tonumber(grade) or 0

    if type(PlayerData[tonumber(source)]) == 'table' then
        PlayerData[tonumber(source)].job = tostring(job)
        PlayerData[tonumber(source)].jobGrade = tonumber(grade) or 0
        PlayerData[tonumber(source)].jobgrade = tonumber(grade) or 0
    end
    local player = Player(tonumber(source))
    if player and player.state then
        player.state:set('Job', tostring(job), true)
        player.state:set('JobGrade', tonumber(grade) or 0, true)
        player.state:set('JobLabel', tostring(character.joblabel or job), true)
    end

    if Config.Info_print then
        jrsCore.Debug("CharIdentifier: " .. charIdentifier .. " Job set to " .. job .. " grade " .. grade)
    end

    exports.oxmysql:execute(
        "UPDATE jrs_characters SET job = @job, jobgrade = @jobgrade, multijobs = @multijobs WHERE identifier = @identifier AND charidentifier = @charidentifier",
        {
            identifier = identifier,
            charidentifier = charIdentifier,
            job = job,
            jobgrade = grade,
            multijobs = json.encode(character.multijobs or {})
        }
    )
    TriggerEvent('jrs_core:server:jobChanged', tonumber(source), tostring(job), tonumber(grade) or 0)
    TriggerClientEvent('jrs_core:client:jobChanged', tonumber(source), tostring(job), tonumber(grade) or 0)
    TriggerEvent('jrs_core:setJob', tonumber(source), tostring(job), tonumber(grade) or 0)
    TriggerClientEvent('jrs_core:client:setJob', tonumber(source), { job = tostring(job), grade = tonumber(grade) or 0 })
    return true
end

function Character.setMeta(source, metaTable)
    if not source or not metaTable then
        jrsCore.Error("Character.setMeta(source, metaTable) - missing arguments")
        return
    end

    local character = getActiveCharacter(source)
    if not character then return false end
    local identifier = character.identifier
    local charIdentifier = character.charIdentifier

    character.meta = json.encode(metaTable)

    exports.oxmysql:execute(
        "UPDATE jrs_characters SET meta = @meta WHERE identifier = @identifier AND charidentifier = @charidentifier",
        { identifier = identifier, charidentifier = charIdentifier, meta = character.meta }
    )
    return true
end

function Character.addCurrency(source, currencyType, amount)
    if not source or not currencyType or not amount then
        jrsCore.Error("Character.addCurrency(source, type, amount) - missing arguments")
        return
    end

    local character = getActiveCharacter(source)
    if not character then return false end
    local identifier = character.identifier
    local charIdentifier = character.charIdentifier
    local currencyType = tonumber(currencyType)
    amount = tonumber(amount)
    -- Security (2026-10-02): NaN passes `amount <= 0` (every comparison with NaN
    -- is false) and would turn the balance into NaN; infinity would too.
    if currencyType == nil or not amount or amount ~= amount or amount <= 0 or amount > 1e9 then return false end

    if currencyType == 0 then
        -- 11-05: weekly income tax tracker (skips bank/admin/refund resources)
        if JRSIncomeTax and JRSIncomeTax.Track then pcall(JRSIncomeTax.Track, charIdentifier, amount, GetInvokingResource()) end
        character.money = character.money + amount
        exports.oxmysql:execute(
            "UPDATE jrs_characters SET money = @money WHERE identifier = @identifier AND charidentifier = @charidentifier",
            { identifier = identifier, charidentifier = charIdentifier, money = character.money },
            function() TriggerEvent("jrs_inventory:get_money_sec", tonumber(source)) end
        )
    elseif currencyType == 1 then
        character.gold = character.gold + amount
        exports.oxmysql:execute(
            "UPDATE jrs_characters SET gold = @gold WHERE identifier = @identifier AND charidentifier = @charidentifier",
            { identifier = identifier, charidentifier = charIdentifier, gold = character.gold },
            function() TriggerEvent("jrs_inventory:get_money_sec", tonumber(source)) end
        )
    elseif currencyType == 2 then
        character.rol = character.rol + amount
        exports.oxmysql:execute(
            "UPDATE jrs_characters SET rol = @rol WHERE identifier = @identifier AND charidentifier = @charidentifier",
            { identifier = identifier, charidentifier = charIdentifier, rol = character.rol },
            function() TriggerEvent("jrs_inventory:get_money_sec", tonumber(source)) end
        )
    elseif currencyType == 3 then
        character.dirtymoney = (tonumber(character.dirtymoney) or 0) + amount
        exports.oxmysql:execute(
            "UPDATE jrs_characters SET dirtymoney = @dirtymoney WHERE identifier = @identifier AND charidentifier = @charidentifier",
            { identifier = identifier, charidentifier = charIdentifier, dirtymoney = character.dirtymoney },
            function() TriggerEvent("jrs_inventory:get_money_sec", tonumber(source)) end
        )
    else
        jrsCore.Error("Invalid currency type: " .. currencyType)
        return false
    end

    if PlayerData[tonumber(source)] and PlayerData[tonumber(source)].account then
        PlayerData[tonumber(source)].account[currencyType] = currencyType == 0 and character.money
            or currencyType == 1 and character.gold
            or currencyType == 2 and character.rol
            or character.dirtymoney
    end
    TriggerClientEvent('jrs_core:hud:updateCurrencies', tonumber(source), character.money or 0, character.gold or 0, character.dirtymoney or 0)
    return true
end

function Character.removeCurrency(source, currencyType, amount)
    if not source or not currencyType or not amount then
        jrsCore.Error("Character.removeCurrency(source, type, amount) - missing arguments")
        return
    end

    local character = getActiveCharacter(source)
    if not character then return false end
    local identifier = character.identifier
    local charIdentifier = character.charIdentifier
    local currencyType = tonumber(currencyType)
    amount = tonumber(amount)
    -- Security (2026-10-02): NaN passes `amount <= 0` (every comparison with NaN
    -- is false) and would turn the balance into NaN; infinity would too.
    if currencyType == nil or not amount or amount ~= amount or amount <= 0 or amount > 1e9 then return false end

    if currencyType == 0 then
        character.money = character.money - amount
        exports.oxmysql:execute(
            "UPDATE jrs_characters SET money = @money WHERE identifier = @identifier AND charidentifier = @charidentifier",
            { identifier = identifier, charidentifier = charIdentifier, money = character.money },
            function() TriggerEvent("jrs_inventory:get_money_sec", tonumber(source)) end
        )
    elseif currencyType == 1 then
        character.gold = character.gold - amount
        exports.oxmysql:execute(
            "UPDATE jrs_characters SET gold = @gold WHERE identifier = @identifier AND charidentifier = @charidentifier",
            { identifier = identifier, charidentifier = charIdentifier, gold = character.gold },
            function() TriggerEvent("jrs_inventory:get_money_sec", tonumber(source)) end
        )
    elseif currencyType == 2 then
        character.rol = character.rol - amount
        exports.oxmysql:execute(
            "UPDATE jrs_characters SET rol = @rol WHERE identifier = @identifier AND charidentifier = @charidentifier",
            { identifier = identifier, charidentifier = charIdentifier, rol = character.rol },
            function() TriggerEvent("jrs_inventory:get_money_sec", tonumber(source)) end
        )
    elseif currencyType == 3 then
        character.dirtymoney = (tonumber(character.dirtymoney) or 0) - amount
        exports.oxmysql:execute(
            "UPDATE jrs_characters SET dirtymoney = @dirtymoney WHERE identifier = @identifier AND charidentifier = @charidentifier",
            { identifier = identifier, charidentifier = charIdentifier, dirtymoney = character.dirtymoney },
            function() TriggerEvent("jrs_inventory:get_money_sec", tonumber(source)) end
        )
    else
        jrsCore.Error("Invalid currency type: " .. currencyType)
        return false
    end

    if PlayerData[tonumber(source)] and PlayerData[tonumber(source)].account then
        PlayerData[tonumber(source)].account[currencyType] = currencyType == 0 and character.money
            or currencyType == 1 and character.gold
            or currencyType == 2 and character.rol
            or character.dirtymoney
    end
    TriggerClientEvent('jrs_core:hud:updateCurrencies', tonumber(source), character.money or 0, character.gold or 0, character.dirtymoney or 0)
    return true
end

function Character.buySkin(source, name, clothingTable)
    if not source or not name or not clothingTable then
        jrsCore.Error("Character.buySkin(source, name, clothingTable) - missing arguments")
        return
    end

    local character = getActiveCharacter(source)
    if not character then return false end
    local charIdentifier = character.charIdentifier

    if GetResourceState('jrs_clothing') == 'started' then
        local ok, saved = pcall(function()
            return exports.jrs_clothing:SetCharacterClothes(charIdentifier, clothingTable, 0)
        end)
        if ok and saved then
            TriggerClientEvent('jrs_clothes:reloadCurrentClothes', source)
            return true
        end
    end

    jrsCore.Error('jrs_clothing rejected Character.buySkin for charid ' .. tostring(charIdentifier))
    return false
end

function Character.buySkinPlayer(source, skinData)
    if not source or not skinData then
        jrsCore.Error("Character.buySkinPlayer(source, skinData) - missing arguments")
        return
    end

    local character = getActiveCharacter(source)
    if not character then return false end
    local identifier = character.identifier
    local charIdentifier = character.charIdentifier

    character.skin = json.encode(skinData)

    exports.oxmysql:execute(
        "UPDATE jrs_characters SET skinPlayer = @skinPlayer WHERE identifier = @identifier AND charidentifier = @charidentifier",
        { identifier = identifier, charidentifier = charIdentifier, skinPlayer = json.encode(skinData) }
    )
    return true
end

function Character.changeSkin(source, clothingTable)
    if not source or not clothingTable then
        jrsCore.Error("Character.changeSkin(source, clothingTable) - missing arguments")
        return
    end

    local character = getActiveCharacter(source)
    if not character then return false end
    local charIdentifier = character.charIdentifier

    if GetResourceState('jrs_clothing') == 'started' then
        local ok, saved = pcall(function()
            return exports.jrs_clothing:SetCharacterClothes(charIdentifier, clothingTable, 0)
        end)
        if ok and saved then
            TriggerClientEvent('jrs_clothes:reloadCurrentClothes', source)
            return true
        end
    end

    jrsCore.Error('jrs_clothing rejected Character.changeSkin for charid ' .. tostring(charIdentifier))
    return false
end

function User.setGroup(source, targetId, groupName)
    if source == nil or not targetId or not groupName then
        jrsCore.Error("User.setGroup(source, targetId, groupName) - missing arguments")
        return false
    end

    return jrsCore.SetGroup(tonumber(targetId), groupName)
end

local function clearSelectedCharacterState(source, user)
    if user then user.getUsedCharacter = nil end
    PlayerTable[source] = nil
    PlayerData[source] = nil
    CanSaveCoords[source] = nil
end

-- Select a character from an authoritative database row. This path does not
-- depend on the asynchronous AllCharacters / LoadedUsers startup queries.
function jrsCore.SelectCharacterFromRow(source, characterRow)
    source = tonumber(source)
    if not source or type(characterRow) ~= 'table' then
        return false, 'invalid_arguments'
    end

    local identifier = characterRow.identifier
    local charIdentifier = tonumber(characterRow.charidentifier or characterRow.charIdentifier)
    if identifier == nil or charIdentifier == nil then
        return false, 'invalid_character_row'
    end

    if not sourceOwnsIdentifier(source, identifier) then
        return false, 'identifier_mismatch'
    end

    local user = UserBySource[source] or findLoadedUserByIdentifier(identifier)
    if not user then
        user = loadUserForSelection(identifier)
    end
    if not user then
        return false, 'user_not_loaded'
    end

    UserBySource[source] = user

    local selectedCharacter = jrsCore.CacheCharacterRow(characterRow)
    if type(selectedCharacter) ~= 'table' then
        return false, 'character_cache_failed'
    end

    if jrsCore.SetCharacterReady then
        local unloadOk, unloadResult = pcall(jrsCore.SetCharacterReady, source, false, 'selecting')
        if not unloadOk then
            return false, 'ready_reset_error:' .. tostring(unloadResult)
        end
    end

    selectedCharacter.source = source
    selectedCharacter.playerSource = source
    user.getUsedCharacter = selectedCharacter
    PlayerTable[source] = {
        sourceData = source,
        firstname = selectedCharacter.firstname,
        lastname = selectedCharacter.lastname,
        charid = selectedCharacter.charIdentifier,
        steamid = selectedCharacter.identifier,
        playerName = GetPlayerName(source)
    }
    PlayerData[source] = {
        identifier = selectedCharacter.identifier,
        charIdentifier = selectedCharacter.charIdentifier,
        firstname = selectedCharacter.firstname,
        lastname = selectedCharacter.lastname,
        job = selectedCharacter.job,
        jobGrade = selectedCharacter.jobgrade,
        account = {
            [0] = selectedCharacter.money or 0,
            [1] = selectedCharacter.gold or 0,
            [2] = selectedCharacter.rol or 0,
            [3] = selectedCharacter.dirtymoney or 0
        },
        coords = selectedCharacter.coords,
        group = (jrsCore.GetGroup and jrsCore.GetGroup(source)) or user.group or 'user',
        gender = nil,
        dob = nil,
        clan = nil,
        identity_id = nil,
        default_weapon = nil,
        inventory_capacity = nil
    }
    CanSaveCoords[source] = true

    if jrsCore.SetCharacterReady then
        local readyOk, readyResult = pcall(jrsCore.SetCharacterReady, source, true, 'selected')
        if not readyOk then
            clearSelectedCharacterState(source, user)
            return false, 'ready_error:' .. tostring(readyResult)
        end
        if readyResult ~= true then
            clearSelectedCharacterState(source, user)
            return false, 'ready_rejected'
        end
    end

    TriggerClientEvent('jrs:SelectedCharacter', source, selectedCharacter.charIdentifier)
    TriggerClientEvent('jrs:isPlayerready', source)
    TriggerClientEvent('jrs_core:refreshPlayerVisibility', -1, source)
    return true, 'selected'
end

-- Cross-resource character selection API. Use a direct server export instead
-- of passing the jrsCore table through an event, because function members are
-- not guaranteed to survive cross-resource serialization.
exports('SelectCharacterFromRow', function(source, characterRow)
    return jrsCore.SelectCharacterFromRow(source, characterRow)
end)

function User.setUsedCharacter(source, charIdentifier, characterRow)
    source = tonumber(source)
    charIdentifier = tonumber(charIdentifier)
    if not source or not charIdentifier then return false end

    if type(characterRow) == 'table' then
        local rowCharId = tonumber(characterRow.charidentifier or characterRow.charIdentifier)
        if rowCharId ~= charIdentifier then return false end
        local selected = jrsCore.SelectCharacterFromRow(source, characterRow)
        return selected == true
    end

    local identifiers = getCoreIdentifierSet(source)
    for _, character in ipairs(AllCharacters) do
        local ownsCharacter = character.identifier ~= nil and identifiers[tostring(character.identifier)] == true
        if ownsCharacter and tonumber(character.charIdentifier) == charIdentifier then
            local selected = jrsCore.SelectCharacterFromRow(source, character)
            return selected == true
        end
    end
    return false
end

function jrsCore.getCharacter(source)
    return jrsCore.GetCharacter and jrsCore.GetCharacter(source) or nil
end

function jrsCore.isCharacterReady(source)
    return jrsCore.IsCharacterReady and jrsCore.IsCharacterReady(source) or false
end

function jrsCore.getUser(source)
    source = tonumber(source)
    if not source or source <= 0 then return nil end

    -- The source-to-user association is established when character selection
    -- succeeds. Keep it stable for the whole connection, including the period
    -- where the selected character is cleared during a character switch.
    local cachedUser = UserBySource[source]
    if cachedUser then
        return cachedUser
    end

    local identifiers = getCoreIdentifierSet(source)
    local user = nil
    for identifier in pairs(identifiers) do
        if LoadedUsers[identifier] then
            user = LoadedUsers[identifier]
            break
        end
    end

    if not user then
        for identifier in pairs(identifiers) do
            local row = MySQL.single.await('SELECT * FROM jrs_users WHERE identifier = ? LIMIT 1', { identifier })
            if row then
                user = {
                    identifier = row.identifier,
                    group = row.group or 'user',
                    chars = tonumber(row.chars_override) or tonumber(row.chars) or Config.Char_Count,
                    warnings = row.warnings or 0,
                    banned = row.banned or 0,
                    setUsedCharacter = User.setUsedCharacter,
                    addCharacter = jrsCore.addCharacter,
                    setGroup = User.setGroup,
                }
                LoadedUsers[identifier] = user
                break
            end
        end
    end

    if not user then return nil end

    UserBySource[source] = user
    return user
end

-- Stable direct user exports for integrated resources.
-- Returning the user through a dedicated export avoids depending on a table of
-- cross-resource function references returned by getCoreApi(), which can be
-- incomplete/stale across resource restarts on some RedM artifacts.
exports('GetUser', function(playerSource)
    return jrsCore.getUser(tonumber(playerSource))
end)

exports('getUser', function(playerSource)
    return jrsCore.getUser(tonumber(playerSource))
end)

local function applyGroupToCaches(source, user, groupName)
    local src = tonumber(source)
    local group = normalizeGroupName(groupName)
    if not src or src <= 0 or group == '' or type(user) ~= 'table' then return false end

    user.group = group

    local identifier = user.identifier and tostring(user.identifier) or nil
    if identifier then
        local loaded = LoadedUsers[identifier]
        if loaded then loaded.group = group end
    end

    local sourceUser = UserBySource[src]
    if sourceUser and (not identifier or tostring(sourceUser.identifier) == identifier) then
        sourceUser.group = group
    end

    local data = PlayerData[src]
    if type(data) == 'table' and (not identifier or tostring(data.identifier) == identifier) then
        data.group = group
    end

    return true
end

-- Fast authoritative in-memory group read. It also repairs PlayerData if an
-- older code path changed the user object without updating the selected-player cache.
function jrsCore.GetGroup(source)
    local src = tonumber(source)
    if not src or src <= 0 then return nil end

    local user = jrsCore.getUser(src)
    if type(user) == 'table' then
        local group = normalizeGroupName(user.group)
        if group == '' then group = 'user' end

        -- Config.CoreOwners can never lose the owner group: neither a stale
        -- database row nor a runtime mutation may downgrade them.
        if isCoreOwnerSource(src) or isCoreOwnerIdentifier(user.identifier) then
            group = 'owner'
        end

        applyGroupToCaches(src, user, group)
        return group
    end

    if isCoreOwnerSource(src) then return 'owner' end

    local data = PlayerData[src]
    if type(data) == 'table' then
        local group = normalizeGroupName(data.group)
        return group ~= '' and group or 'user'
    end
    return nil
end

jrsCore.getGroup = jrsCore.GetGroup

-- Refresh one connected player's account group directly from users.group.
-- Useful after a manual database edit; normal server-side SetGroup updates all
-- caches immediately and does not need this round-trip.
function jrsCore.RefreshGroup(source, callback)
    local src = tonumber(source)
    if not src or src <= 0 then
        if callback then callback(false, nil, 'invalid_source') end
        return false
    end

    local user = jrsCore.getUser(src)
    if type(user) ~= 'table' or not user.identifier then
        if callback then callback(false, nil, 'user_not_loaded') end
        return false
    end

    if groupSyncBusy[src] then
        if callback then callback(false, jrsCore.GetGroup(src), 'sync_busy') end
        return false
    end

    local identifier = tostring(user.identifier)
    local requestedAt = GetGameTimer()
    groupSyncBusy[src] = true

    exports.oxmysql:execute(
        'SELECT `group` FROM jrs_users WHERE identifier = @identifier LIMIT 1',
        { identifier = identifier },
        function(result)
            groupSyncBusy[src] = nil
            local row = result and result[1] or nil
            local group = row and normalizeGroupName(row.group) or ''

            -- Ignore a database result that started before a local SetGroup write.
            if (groupLastMutation[identifier] or -1) > requestedAt then
                if callback then callback(true, jrsCore.GetGroup(src), 'superseded') end
                return
            end

            -- Core owners stay owner even if the database row was edited manually.
            if isCoreOwnerIdentifier(identifier) then
                group = 'owner'
                persistCoreOwnerGroup(identifier)
            end

            if group == '' then
                if callback then callback(false, jrsCore.GetGroup(src), 'group_not_found') end
                return
            end

            local currentUser = jrsCore.getUser(src)
            if currentUser and tostring(currentUser.identifier) == identifier then
                local previous = normalizeGroupName(currentUser.group)
                applyGroupToCaches(src, currentUser, group)
                if Config.Info_print and previous ~= group then
                    jrsCore.Debug(('User %s group refreshed from database: %s -> %s'):format(identifier, previous ~= '' and previous or 'user', group))
                end
            end

            if callback then callback(true, group) end
        end
    )
    return true
end

jrsCore.refreshGroup = jrsCore.RefreshGroup

-- Server-side group mutation. Memory is updated immediately, then persisted.
-- This is the only group setter other core code should use.
function jrsCore.SetGroup(source, groupName, callback)
    local src = tonumber(source)
    local group = normalizeGroupName(groupName)
    if not src or src <= 0 or group == '' then
        if callback then callback(false, nil, 'invalid_arguments') end
        return false
    end

    local user = jrsCore.getUser(src)
    if type(user) ~= 'table' or not user.identifier then
        if callback then callback(false, nil, 'user_not_loaded') end
        return false
    end

    local identifier = tostring(user.identifier)
    -- A Config.CoreOwners account can never be downgraded from owner.
    if isCoreOwnerIdentifier(identifier) and group ~= 'owner' then
        if callback then callback(false, 'owner', 'core_owner_protected') end
        if Config.Info_print then
            jrsCore.Debug(('Refused group change for core owner %s: %s'):format(identifier, group))
        end
        return false
    end
    groupLastMutation[identifier] = GetGameTimer()
    applyGroupToCaches(src, user, group)

    exports.oxmysql:execute(
        'UPDATE jrs_users SET `group` = @group WHERE identifier = @identifier',
        { identifier = identifier, group = group },
        function(result)
            if Config.Info_print then
                jrsCore.Debug(('User %s group set to %s and synchronized in core cache'):format(identifier, group))
            end
            if callback then callback(true, group, result) end
        end
    )
    return true
end

jrsCore.setGroup = jrsCore.SetGroup

-- One lightweight database query keeps account groups synchronized even when an
-- administrator edits users.group manually while players are online.
function jrsCore.RefreshAllGroups()
    local sourcesByIdentifier = {}
    local params = {}
    local placeholders = {}

    for _, rawSource in ipairs(GetPlayers()) do
        local src = tonumber(rawSource)
        local user = src and jrsCore.getUser(src) or nil
        if type(user) == 'table' and user.identifier then
            local identifier = tostring(user.identifier)
            sourcesByIdentifier[identifier] = sourcesByIdentifier[identifier] or {}
            table.insert(sourcesByIdentifier[identifier], src)
            local key = 'identifier' .. tostring(#placeholders + 1)
            placeholders[#placeholders + 1] = '@' .. key
            params[key] = identifier
        end
    end

    if #placeholders == 0 then return false end
    local requestedAt = GetGameTimer()
    local query = 'SELECT identifier, `group` FROM jrs_users WHERE identifier IN (' .. table.concat(placeholders, ',') .. ')'

    exports.oxmysql:execute(query, params, function(rows)
        for _, row in ipairs(rows or {}) do
            local identifier = tostring(row.identifier or '')
            local group = normalizeGroupName(row.group)

            -- Never let the periodic database sync downgrade a core owner.
            if isCoreOwnerIdentifier(identifier) then
                group = 'owner'
                persistCoreOwnerGroup(identifier)
            end

            if identifier ~= '' and group ~= '' and (groupLastMutation[identifier] or -1) <= requestedAt then
                local sources = sourcesByIdentifier[identifier] or {}
                local loaded = LoadedUsers[identifier]
                if loaded then loaded.group = group end
                for _, src in ipairs(sources) do
                    local currentUser = jrsCore.getUser(src)
                    if currentUser and tostring(currentUser.identifier) == identifier then
                        applyGroupToCaches(src, currentUser, group)
                    end
                end
            end
        end
    end)
    return true
end
-- Account helpers are thin wrappers over the authoritative currency path.
-- They used to mutate only the PlayerData cache, which meant every balance
-- written through them was lost on restart and diverged from `characters`.
local ACCOUNT_CURRENCY_FIELD = { [0] = 'money', [1] = 'gold', [2] = 'rol', [3] = 'dirtymoney' }

local function accountCurrencyType(currencyType)
    local numeric = tonumber(currencyType)
    if numeric == nil or ACCOUNT_CURRENCY_FIELD[numeric] == nil then return nil end
    return numeric
end

function jrsCore.getAccount(source, currencyType)
    local src = tonumber(source)
    local numeric = accountCurrencyType(currencyType)
    if not src or numeric == nil then
        jrsCore.Error("Currency type " .. tostring(currencyType) .. " does not exist")
        return 0
    end

    -- The live character row is authoritative; the cache is only a fallback for
    -- the short window before/after the character object exists.
    local character = getActiveCharacter(src)
    if type(character) == 'table' then
        local balance = tonumber(character[ACCOUNT_CURRENCY_FIELD[numeric]])
        if balance then
            if PlayerData[src] and PlayerData[src].account then
                PlayerData[src].account[numeric] = balance
            end
            return balance
        end
    end

    if PlayerData[src] and PlayerData[src].account and PlayerData[src].account[numeric] then
        return tonumber(PlayerData[src].account[numeric]) or 0
    end

    return 0
end

function jrsCore.addAccount(source, currencyType, quantity)
    local src = tonumber(source)
    local numeric = accountCurrencyType(currencyType)
    local amount = tonumber(quantity)
    if not src or numeric == nil then
        jrsCore.Error("Currency type " .. tostring(currencyType) .. " does not exist")
        return false
    end
    if not amount or amount <= 0 then return false end

    return Character.addCurrency(src, numeric, amount) == true
end

function jrsCore.removeAccount(source, currencyType, quantity)
    local src = tonumber(source)
    local numeric = accountCurrencyType(currencyType)
    local amount = tonumber(quantity)
    if not src or numeric == nil then
        jrsCore.Error("Currency type " .. tostring(currencyType) .. " does not exist")
        return false
    end
    if not amount or amount <= 0 then return false end

    -- Preserve the historical "never go below zero" behaviour unless the server
    -- explicitly allows negative balances.
    if not Config.NegativeValueOnAccounts then
        local balance = jrsCore.getAccount(src, numeric)
        if balance <= 0 then return false end
        if amount > balance then amount = balance end
    end

    return Character.removeCurrency(src, numeric, amount) == true
end

function jrsCore.getPlayers()
    return PlayerTable
end

function jrsCore.addCharacter(source, firstname, lastname, skinData, clothingTable, onComplete)
    local identifier = getCoreIdentifier(tonumber(source))
    local coordsStart = Config.DefaultSpawnCoords
    local itemsStart = {}

    for itemName, count in pairs(Config.StartItems) do
        table.insert(itemsStart, { itemId = math.random(1, 76062001718755), item = itemName, count = count, metadata = {} })
    end

    local status = Config.DefaultCharacterStatus

    exports.oxmysql:execute(
        "INSERT INTO jrs_characters (`identifier`, `firstname`, `lastname`, `skinPlayer`, `compPlayer`, `inventory`, `coords`, `meta`, `money`, `gold`, `dirtymoney`) VALUES (@identifier, @firstname, @lastname, @skinPlayer, @compPlayer, @inventory, @coords, @meta, @money, @gold, @dirtymoney)",
        {
            identifier = identifier,
            firstname = firstname,
            lastname = lastname,
            skinPlayer = skinData,
            money = Config.StartMoney,
            gold = Config.StartGold or 0.15,
            dirtymoney = Config.StartDirtyMoney or 0,
            compPlayer = clothingTable,
            inventory = json.encode(itemsStart),
            coords = json.encode(coordsStart),
            meta = status,
        },
        function()
            exports.oxmysql:execute('SELECT * FROM jrs_characters WHERE identifier = @identifier', { identifier = identifier }, function(result)
                local createdCharIdentifier = nil
                if result then
                    for _, row in ipairs(result) do
                        if identifier == row.identifier then
                            local alreadyLoaded = false
                            for _, character in ipairs(AllCharacters) do
                                if character.charIdentifier == row.charidentifier then
                                    alreadyLoaded = true
                                    break
                                end
                            end

                            if not alreadyLoaded then
                                createdCharIdentifier = tonumber(row.charidentifier)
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
                                money = row.money,
                                meta = row.meta,
                                gold = row.gold,
                                rol = row.rol,
                                dirtymoney = row.dirtymoney,
                                inventory = row.inventory,
                                job = row.job,
                                jobgrade = row.jobgrade,
                                joblabel = row.joblabel or row.job,
                                onduty = (row.onduty == true or tonumber(row.onduty) == 1),
                                multijobs = {},
                                skills = {},
                                nickname = row.nickname or '',
                                occupation = row.occupation or '',
                                dateofbirth = row.dateofbirth,
                                character_desc = row.character_desc or '',
                                gender = row.gender,
                                coords = coordsStart,
                                })
                            end
                        end
                    end
                end

                if createdCharIdentifier then
                    TriggerEvent('jrs_core:server:characterCreated', tonumber(source), createdCharIdentifier, identifier)
                    if JRSCharacterService and type(JRSCharacterService.RunStarterHooks) == 'function' then
                        pcall(JRSCharacterService.RunStarterHooks, tonumber(source), createdCharIdentifier)
                    end
                end
                if onComplete then onComplete(result ~= nil, createdCharIdentifier) end
            end)
        end
    )
end

CreateThread(function()
    local interval = math.max(0, tonumber(Config.GroupSyncIntervalMs) or 0)
    if interval <= 0 then return end

    while true do
        Wait(interval)
        jrsCore.RefreshAllGroups()
    end
end)

function jrsCore.Error(text)
    print("^2JRS Core - ^8Error Message^0 - ^8" .. text .. "^0")
end

function jrsCore.Debug(text)
    print("^2JRS Core - ^5" .. text .. "^0")
end

function jrsCore.Report(id, title, text)
    print('^8!!REPORT ID : ' .. id .. ' !!^0')
    print("^2Title - ^5" .. title .. "^0")
    print("^2Text - ^5" .. text .. "^0")
end
end

-- Source section: server/rpc.lua
do

-- ============================================================================
-- JRS bounded RPC service
-- ============================================================================
JRSRPC = JRSRPC or {}
local RPC = JRSRPC
local handlers = {}
local pendingClient = {}
local rate = {}
local sequence = 0

local LIMITS = {
    windowMs = 1000,
    maxCalls = 30,
    timeoutMs = 10000,
    maxPayloadBytes = 65536,
    maxDepth = 12,
    maxNodes = 2048,
}

local function validateValue(value, depth, stats)
    depth = depth or 0
    stats = stats or { nodes = 0 }
    if depth > LIMITS.maxDepth then return false end
    stats.nodes = stats.nodes + 1
    if stats.nodes > LIMITS.maxNodes then return false end

    local kind = type(value)
    if kind == 'nil' or kind == 'boolean' or kind == 'number' or kind == 'string' then return true end
    if kind ~= 'table' then return false end
    for k, v in pairs(value) do
        if not validateValue(k, depth + 1, stats) or not validateValue(v, depth + 1, stats) then return false end
    end
    return true
end

local function validPayload(payload)
    if not validateValue(payload, 0, { nodes = 0 }) then return false, 'invalid_payload' end
    local ok, encoded = pcall(json.encode, payload)
    if not ok then return false, 'encode_failed' end
    if #encoded > LIMITS.maxPayloadBytes then return false, 'payload_too_large' end
    return true
end

local function allow(source)
    source = tonumber(source)
    if not source or source <= 0 then return false end
    local now = GetGameTimer()
    local bucket = rate[source]
    if not bucket or now - bucket.started >= LIMITS.windowMs then
        rate[source] = { started = now, count = 1 }
        return true
    end
    bucket.count = bucket.count + 1
    return bucket.count <= LIMITS.maxCalls
end

local function nextTicket()
    sequence = sequence + 1
    if sequence >= 2147483000 then sequence = 1 end
    return ('%d:%d'):format(GetGameTimer(), sequence)
end

function RPC.Register(name, callback)
    name = tostring(name or '')
    if name == '' or #name > 128 or type(callback) ~= 'function' then return false end
    handlers[name] = {
        callback = callback,
        resource = (type(GetInvokingResource) == 'function' and GetInvokingResource()) or GetCurrentResourceName()
    }
    return true
end

function RPC.Unregister(name)
    handlers[tostring(name or '')] = nil
    return true
end

RegisterNetEvent('jrs_core:rpc:serverRequest', function(ticket, name, args)
    local src = tonumber(source)
    ticket, name = tostring(ticket or ''), tostring(name or '')
    if not src or ticket == '' or name == '' or #ticket > 96 or #name > 128 then return end
    if not allow(src) then
        TriggerClientEvent('jrs_core:rpc:serverResponse', src, ticket, false, 'rate_limited')
        return
    end
    if args ~= nil and type(args) ~= 'table' then
        TriggerClientEvent('jrs_core:rpc:serverResponse', src, ticket, false, 'invalid_arguments')
        return
    end
    local valid, reason = validPayload(args or {})
    if not valid then
        TriggerClientEvent('jrs_core:rpc:serverResponse', src, ticket, false, reason)
        return
    end
    local entry = handlers[name]
    if not entry then
        TriggerClientEvent('jrs_core:rpc:serverResponse', src, ticket, false, 'not_registered')
        return
    end

    CreateThread(function()
        local ok, a, b, c, d = pcall(entry.callback, src, table.unpack(args or {}))
        TriggerClientEvent('jrs_core:rpc:serverResponse', src, ticket, ok, ok and { a, b, c, d } or tostring(a))
    end)
end)

RegisterNetEvent('jrs_core:rpc:clientResponse', function(ticket, ok, payload)
    local src = tonumber(source)
    local entry = pendingClient[tostring(ticket or '')]
    if not entry or tonumber(entry.source) ~= src then return end
    local valid, reason = validPayload(payload)
    pendingClient[tostring(ticket)] = nil
    entry.promise:resolve({ ok = valid and ok == true, payload = valid and payload or reason })
end)

function RPC.CallClient(source, name, ...)
    source = tonumber(source)
    name = tostring(name or '')
    if not source or source <= 0 or name == '' then return false, 'invalid_arguments' end
    local args = { ... }
    local valid, reason = validPayload(args)
    if not valid then return false, reason end
    local ticket = nextTicket()
    local p = promise.new()
    pendingClient[ticket] = { source = source, promise = p }
    TriggerClientEvent('jrs_core:rpc:clientRequest', source, ticket, name, args)

    SetTimeout(LIMITS.timeoutMs, function()
        local entry = pendingClient[ticket]
        if entry then
            pendingClient[ticket] = nil
            entry.promise:resolve({ ok = false, payload = 'timeout' })
        end
    end)

    local result = Citizen.Await(p)
    if not result or result.ok ~= true then return false, result and result.payload or 'timeout' end
    local values = type(result.payload) == 'table' and result.payload or { result.payload }
    return true, table.unpack(values)
end

exports('RegisterServerCallback', RPC.Register)
exports('UnregisterServerCallback', RPC.Unregister)
exports('TriggerClientCallback', RPC.CallClient)

AddEventHandler('playerDropped', function()
    local src = tonumber(source)
    rate[src] = nil
    for ticket, entry in pairs(pendingClient) do
        if tonumber(entry.source) == src then
            pendingClient[ticket] = nil
            entry.promise:resolve({ ok = false, payload = 'player_dropped' })
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    for name, entry in pairs(handlers) do
        if entry.resource == resource then handlers[name] = nil end
    end
end)
end

