local A = Admin
local H = A.handlers
for _, id in ipairs({ "god", "noclip", "invisible", "infinite_ammo", "golden_cores", "coords" }) do
    H[id] = function(src)
        A.toggles[src] = A.toggles[src] or {}
        local enabled = not A.toggles[src][id]
        A.toggleCharacters = A.toggleCharacters or {}
        A.toggleCharacters[src] = A.character(src).charIdentifier
        A.toggles[src][id] = enabled
        A.effect(src, id, { enabled = enabled })
    end
end
for _, id in ipairs({
    "kill",
    "ragdoll",
    "lightning",
    "fire",
    "launch",
    "drain_stamina",
    "cuff",
    "temperature",
    "target_invisible",
}) do
    H[id] = function(_, target, v)
        A.effect(target, id, v)
    end
end
H.cuff = function(src, target)
    A.targetToggle(src, target, "cuff", "admin.effects")
end
H.target_invisible = function(src, target)
    A.targetToggle(src, target, "target_invisible", "admin.effects")
end
H.teleport = function(src, _, v)
    A.effect(src, "teleport", v)
end
H.waypoint = function(src)
    A.effect(src, "waypoint")
end
H.guarma = function(src, _, v)
    A.effect(src, "guarma", {
        enabled = v.destination == "guarma",
        position = v.destination == "guarma" and AdminConfig.Guarma or AdminConfig.Mainland,
    })
end

for _, id in ipairs({
    "spawn_horse",
    "spawn_wagon",
    "spawn_ped",
    "spawn_prop",
    "delete_entity",
    "delete_wagons",
    "scenario",
    "stop_scenario",
    "imap",
}) do
    H[id] = function(src, _, v)
        A.effect(src, id, v)
    end
end
H.announce = function(_, _, v)
    TriggerClientEvent("jrs_core:sendRightTipNotification", -1, "JRS | " .. v.message, 10000)
end
H.offline_ban = function(src, _, v)
    A.ban(src, A.identity(v.identifier), v.reason, v.hours)
end
H.unban = function(src, _, v)
    local identifier = A.identity(v.identifier)
    if not A.canManageIdentifier(src, identifier) then
        A.fail("protected_target")
    end
    MySQL.update.await("DELETE FROM jrs_admin_bans WHERE identifier=?", { identifier })
    MySQL.update.await("DELETE FROM jrs_bans WHERE identifier=?", { identifier })
    MySQL.update.await("UPDATE jrs_users SET banned=0 WHERE identifier=?", { identifier })
end
for _, operation in ipairs({ "add", "remove" }) do
    H["whitelist_" .. operation] = function(src, _, v)
        local identifier = A.identity(v.identifier)
        if not A.canManageIdentifier(src, identifier) then
            A.fail("protected_target")
        end
        if operation == "add" then
            MySQL.insert.await(
                "INSERT IGNORE INTO jrs_discord_whitelist (identifier,added_by) VALUES (?,?)",
                { identifier, A.character(src).identifier }
            )
            MySQL.insert.await("INSERT IGNORE INTO jrs_whitelist (identifier) VALUES (?)", { identifier })
        else
            MySQL.update.await("DELETE FROM jrs_discord_whitelist WHERE identifier=?", { identifier })
            MySQL.update.await("DELETE FROM jrs_whitelist WHERE identifier=?", { identifier })
        end
    end
end
function A.execute(src, p)
    local entry = A.actions[p.id]
    if not entry or not A.allowed(src, entry.permission) then
        A.fail("permission_denied")
    end
    local handler = H[entry.id]
    if not handler then
        A.fail("action_unavailable")
    end
    local protected = entry.destructive
        or entry.section == "effects"
        or entry.id == "freeze"
        or entry.id == "set_group"
        or entry.id == "set_job"
        or entry.id == "inventory"
        or entry.section == "inventory"
    local target, char
    if entry.target == "player" then
        target, char = A.target(src, p.target, protected)
    elseif entry.target == "self" then
        target = src
    end
    local values = A.validate(entry, type(p.values) == "table" and p.values or {})
    local lock = target or src
    if A.locks[lock] or A.locks[src] then
        A.fail("busy")
    end
    A.locks[lock] = true
    A.locks[src] = true
    local auditId
    local ok, result = pcall(function()
        -- Recheck identity after acquiring the lock; no client-provided identifier is trusted.
        if char and A.character(target).charIdentifier ~= char.charIdentifier then
            A.fail("character_changed")
        end
        local actorCharacter = A.character(src).charIdentifier
        auditId = A.audit(src, entry.id, target, values)
        if
            not A.staff(src)
            or not A.allowed(src, entry.permission)
            or A.character(src).charIdentifier ~= actorCharacter
        then
            A.fail("permission_denied")
        end
        if char and A.character(target).charIdentifier ~= char.charIdentifier then
            A.fail("character_changed")
        end
        if char then
            A.target(src, target, protected)
        end
        return handler(src, target, values)
    end)
    if auditId then
        local logged, err = pcall(A.auditResult, auditId, values, ok, result)
        if not logged then
            print("[jrs_admin] Audit completion failed: " .. tostring(err))
        end
    end
    A.locks[lock] = nil
    A.locks[src] = nil
    if not ok then
        error(result, 0)
    end
    return { accepted = true }
end
A.methods.action = A.execute
