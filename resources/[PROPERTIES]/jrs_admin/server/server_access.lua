Admin = { actions = {}, sessions = {}, locks = {}, toggles = {}, methods = {} }
for _, entry in ipairs(AdminActions) do
    Admin.actions[entry.id] = entry
end
local A = Admin
function A.fail(code)
    error({ adminError = code }, 0)
end
function A.number(value, min, max, integer)
    local n = tonumber(value)
    if
        not n
        or n ~= n
        or n == math.huge
        or n == -math.huge
        or n < min
        or n > max
        or (integer and n ~= math.floor(n))
    then
        A.fail("invalid_input")
    end
    return n
end
function A.text(value, max)
    if type(value) ~= "string" or #value > (max or 100) * 4 then
        A.fail("invalid_input")
    end
    local clean = value:gsub("%c", " "):match("^%s*(.-)%s*$")
    if clean == "" or not utf8.len(clean) or utf8.len(clean) > (max or 100) then
        A.fail("invalid_input")
    end
    return clean
end
function A.core()
    return exports.jrs_core:getCoreApi()
end
function A.character(src)
    local state = Player(tonumber(src)).state
    if
        state.jrsCharacterGate == true
        or state.jrsCharacterReady == false
        or not (state.CharacterReady == true or state.jrsCharacterReady == true)
    then
        A.fail("character_unavailable")
    end
    local char = exports.jrs_core:GetCharacter(tonumber(src))
    if
        type(char) ~= "table"
        or not char.charIdentifier
        or not char.identifier
        or tonumber(state.CharacterId) ~= tonumber(char.charIdentifier)
    then
        A.fail("character_unavailable")
    end
    return char
end
function A.group(src)
    return exports.jrs_core:GetGroup(tonumber(src))
end
function A.allowed(src, key)
    local ok, grant = pcall(function()
        return exports.jrs_core:CanUseCommand(tonumber(src), key)
    end)
    return ok and grant == true
end
function A.staff(src)
    return A.allowed(src, "adminmenu")
end
function A.target(src, value, protect)
    local target = A.number(value, 1, 65535, true)
    if not GetPlayerName(target) then
        A.fail("player_offline")
    end
    local char = A.character(target)
    if protect and target ~= src and not A.canManageTarget(src, target) then
        A.fail("protected_target")
    end
    return target, char
end
function A.identity(value)
    local text = A.text(tostring(value or ""), 100)
    if text:match("^%d+$") then
        local char = exports.jrs_core:GetCharacterById(tonumber(text))
        if type(char) ~= "table" then
            A.fail("character_unavailable")
        end
        return char.identifier
    end
    if not text:match("^[%w_]+:[%w]+$") then
        A.fail("invalid_input")
    end
    return text
end
function A.validate(entry, payload)
    local clean = {}
    for _, field in ipairs(entry.fields) do
        local value = payload[field.id]
        if field.kind == "number" then
            value = A.number(value, field.min or -20000, field.max or 20000, field.integer)
        else
            value = A.text(value, field.max or 100)
            if field.pattern == "model" and not value:match("^[%w_%.%-]+$") then
                A.fail("invalid_input")
            end
            if field.kind == "select" then
                local found = false
                for _, option in ipairs(field.options or {}) do
                    if value == option.value then
                        found = true
                    end
                end
                if not found then
                    A.fail("invalid_input")
                end
            end
        end
        clean[field.id] = value
    end
    return clean
end
function A.notify(src, message)
    TriggerClientEvent("jrs_core:sendRightTipNotification", src, tostring(message), 4000)
end
function A.effect(target, name, data)
    TriggerClientEvent("jrs_admin:client:effect", target, name, data or {})
end
function A.capabilities(src)
    local out = {}
    for _, entry in ipairs(AdminActions) do
        local integrated = (
            entry.id ~= "give_horse" or GetResourceState(AdminConfig.HorseResource) == "started"
        )
            and (entry.id ~= "give_wagon" or GetResourceState(AdminConfig.WagonResource) == "started")
        out[entry.id] = integrated and A.allowed(src, entry.permission)
    end
    return out
end
function A.snapshot(src)
    local char = A.character(src)
    return {
        source = src,
        name = GetPlayerName(src),
        character = ((char.firstname or "") .. " " .. (char.lastname or "")),
        group = A.group(src),
        characterId = char.charIdentifier,
    }
end
function A.players()
    local out = {}
    for _, raw in ipairs(GetPlayers()) do
        local src = tonumber(raw)
        local ok, char = pcall(A.character, src)
        if ok then
            out[#out + 1] = {
                id = src,
                name = GetPlayerName(src),
                character = (char.firstname or "") .. " " .. (char.lastname or ""),
                characterId = char.charIdentifier,
                job = char.job,
                grade = char.jobGrade,
                group = A.group(src),
                cash = tonumber(char.money) or 0,
                gold = tonumber(char.gold) or 0,
                ping = GetPlayerPing(src),
            }
        end
    end
    table.sort(out, function(a, b)
        return a.id < b.id
    end)
    return out
end


-- Compatibility belongs to administration; the core is consumed read-only.
-- Only literal policy tables are read. All authorization uses live core exports.
local policySource, policyReadAt = "", -10000
local function coreTable(name)
    local now = GetGameTimer()
    if now - policyReadAt >= 1000 then
        policySource = LoadResourceFile("jrs_core", "config/config.lua") or ""
        policyReadAt = now
    end
    local source = policySource
    local literal = source:match("Config%." .. name .. "%s*=%s*(%b{})")
    if not literal then return {} end
    local chunk = load("return " .. literal, "@jrs_admin/core_policy", "t", {})
    if not chunk then return {} end
    local ok, value = pcall(chunk)
    return ok and type(value) == "table" and value or {}
end
local function roles()
    local groups = { user = 0 }
    local configured = coreTable("AdminGroupRanks")
    local standard = { owner = 300, admin = 200, support = 100 }
    for group, enabled in pairs(coreTable("AdminGroups")) do
        if enabled == true then
            groups[tostring(group):lower()] = tonumber(configured[group]) or standard[group] or 100
        end
    end
    return groups
end
function A.policy()
    return { groups = roles() }
end
local function rank(group)
    -- An unknown role is protected until its hierarchy can be established.
    return roles()[tostring(group or ""):lower()]
end
function A.canManageTarget(actor, target)
    if actor == 0 then return true end
    if not A.staff(actor) then return false end
    local actorRank, targetRank = rank(A.group(actor)), rank(A.group(target))
    return actorRank ~= nil and targetRank ~= nil and actorRank > targetRank
end
function A.canAssignGroup(actor, target, group)
    local desired = rank(group)
    if desired == nil or not A.allowed(actor, "setgroup") then return false end
    if actor == 0 then return true end
    local actorRank = rank(A.group(actor))
    return A.canManageTarget(actor, target) and actorRank > desired
end
function A.canManageIdentifier(actor, identifier)
    if actor == 0 then return true end
    if not A.staff(actor) then return false end
    if exports.jrs_core:IsCoreOwnerIdentifier(identifier) then return false end
    local row = MySQL.single.await("SELECT `group` FROM jrs_users WHERE identifier=? LIMIT 1", { identifier })
    local highest = row and rank(row.group) or 0
    if row and rank(row.group) == nil then return false end
    for _, raw in ipairs(GetPlayers()) do
        local target = tonumber(raw)
        local char = exports.jrs_core:GetCharacter(target)
        if char and char.identifier == identifier then
            local targetRank = rank(A.group(target))
            if targetRank == nil then return false end
            highest = math.max(highest, targetRank)
        end
    end
    -- Database reads can yield; recheck current authority afterwards.
    local actorRank = rank(A.group(actor))
    return A.staff(actor) and actorRank ~= nil and actorRank > highest
end
