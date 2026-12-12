local A = Admin
A.handlers = {}
local H = A.handlers
local origins = {}
function A.position(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then
        A.fail("player_offline")
    end
    local p = GetEntityCoords(ped)
    return { x = p.x, y = p.y, z = p.z }
end
H["goto"] = function(src, target)
    origins[src] = { position = A.position(src), character = A.character(src).charIdentifier }
    A.effect(src, "teleport", A.position(target))
end
H.bring = function(src, target)
    origins[target] = { position = A.position(target), character = A.character(target).charIdentifier }
    A.effect(target, "teleport", A.position(src))
end
H.send_back = function(_, target)
    if not origins[target] or origins[target].character ~= A.character(target).charIdentifier then
        A.fail("no_return_position")
    end
    A.effect(target, "teleport", origins[target].position)
    origins[target] = nil
end
H.return_self = function(src)
    return H.send_back(src, src)
end
A.managedTargets = {}
function A.targetToggle(actor, target, id, permission)
    A.managedTargets[target] = A.managedTargets[target] or {}
    local previous = A.managedTargets[target][id]
    local enabled = not (previous and previous.enabled)
    A.managedTargets[target][id] = {
        enabled = enabled,
        actor = actor,
        actorCharacter = A.character(actor).charIdentifier,
        character = A.character(target).charIdentifier,
        permission = permission,
    }
    A.effect(target, id, { enabled = enabled })
end
H.freeze = function(src, target)
    A.targetToggle(src, target, "freeze", "admin.freeze")
end
H.heal = function(_, target)
    A.effect(target, "heal")
    TriggerEvent("jrs_metabolism:server:restore", target)
end
H.revive = function(_, target)
    TriggerClientEvent("jrs_character:revive_player", target, target, 1)
    TriggerEvent("jrs_metabolism:server:restore", target)
end
H.respawn = function(_, target)
    TriggerClientEvent("jrs_character:revive_player", target, target, 0)
    TriggerEvent("jrs_metabolism:server:restore", target)
end
H.self_heal = function(src)
    return H.heal(src, src)
end
H.self_revive = function(src)
    return H.revive(src, src)
end
H.spectate = function(src, target)
    if src == target then
        A.fail("invalid_input")
    end
    A.toggles[src] = A.toggles[src] or {}
    A.toggles[src].spectate = true
    A.toggleCharacters = A.toggleCharacters or {}
    A.toggleCharacters[src] = A.character(src).charIdentifier
    A.effect(src, "spectate", { target = target, position = A.position(target) })
end
H.kick = function(_, target, v)
    DropPlayer(target, "JRS | " .. v.reason)
end
H.ban = function(src, target, v)
    A.ban(src, A.character(target).identifier, v.reason, v.hours)
end
H.set_group = function(src, target, v)
    if not A.canAssignGroup(src, target, v.group) then
        A.fail("protected_target")
    end
    if exports.jrs_core:SetGroup(target, v.group) == false then
        A.fail("operation_failed")
    end
end
H.set_job = function(_, target, v)
    if exports.jrs_core:SetJob(target, v.job, v.grade) == false then
        A.fail("operation_failed")
    end
end
AddEventHandler("playerDropped", function()
    origins[tonumber(source)] = nil
end)
