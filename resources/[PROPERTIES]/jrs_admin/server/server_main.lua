local A = Admin
local rates, reportAt = {}, {}
local function snapshot(src)
    local extra = {
        database = A.allowed(src, "admin.database"),
        reports = A.allowed(src, "admin.reports"),
        bans = A.allowed(src, "admin.ban"),
    }
    return {
        staff = A.snapshot(src),
        players = A.players(),
        capabilities = A.capabilities(src),
        actions = AdminActions,
        policy = A.policy(),
        extra = extra,
    }
end
function A.request(src, token, method, p)
    if not A.staff(src) then
        A.fail("permission_denied")
    end
    local char = A.character(src)
    if method == "session" then
        A.db()
        local session = {
            token = ("%s:%s:%s"):format(src, GetGameTimer(), math.random(100000000, 999999999)),
            character = char.charIdentifier,
            expires = os.time() + AdminConfig.SessionSeconds,
        }
        A.sessions[src] = session
        local result = snapshot(src)
        result.token = session.token
        return result
    end
    local session = A.sessions[src]
    if
        not session
        or token ~= session.token
        or session.character ~= char.charIdentifier
        or session.expires < os.time()
    then
        A.fail("session_expired")
    end
    session.expires = os.time() + AdminConfig.SessionSeconds
    if method == "close" then
        A.sessions[src] = nil
        return true
    end
    if method == "refresh" then
        return snapshot(src)
    end
    if not A.methods[method] then
        A.fail("invalid_method")
    end
    return A.methods[method](src, p)
end
RegisterNetEvent("jrs_admin:request", function(id, token, method, payload)
    local src = tonumber(source)
    if type(id) ~= "number" or id < 1 or id > 2147483647 or type(method) ~= "string" or #method > 30 then
        return
    end
    local now = GetGameTimer()
    local rate = rates[src]
    if not rate or now - rate.at > 1000 then
        rate = { at = now, count = 0 }
        rates[src] = rate
    end
    rate.count = rate.count + 1
    if rate.count > 12 then
        TriggerClientEvent("jrs_admin:response", src, id, { ok = false, error = "rate_limited" })
        return
    end
    local ok, result = pcall(A.request, src, token, method, type(payload) == "table" and payload or {})
    if not ok then
        local code = type(result) == "table" and result.adminError or "operation_failed"
        if code == "operation_failed" then
            print(("[jrs_admin] Request %s failed: %s"):format(method, tostring(result)))
        end
        result = { ok = false, error = code }
    else
        result = { ok = true, data = result }
    end
    TriggerClientEvent("jrs_admin:response", src, id, result)
end)
local function report(src, args)
    local ok, err = pcall(function()
        A.db()
        local char = A.character(src)
        if (reportAt[src] or 0) > os.time() then
            A.fail("report_cooldown")
        end
        local message = A.text(table.concat(args, " "), 400)
        reportAt[src] = os.time() + AdminConfig.ReportCooldown
        MySQL.insert.await(
            "INSERT INTO jrs_admin_reports (identifier,character_id,player_name,message) VALUES (?,?,?,?)",
            { char.identifier, char.charIdentifier, GetPlayerName(src), message }
        )
        A.notify(src, (JRS_AR.text_dbc0bad7070097fc))
        for _, raw in ipairs(GetPlayers()) do
            local staff = tonumber(raw)
            if A.staff(staff) and A.allowed(staff, "admin.reports") then
                A.notify(staff, (JRS_AR.text_925118cfb316665b) .. src)
            end
        end
    end)
    if not ok then
        A.notify(src, "JRS | " .. (type(err) == "table" and err.adminError or "operation_failed"))
    end
end
RegisterCommand(AdminConfig.ReportCommand, function(src, args)
    if src > 0 then
        report(src, args)
    end
end, false)
RegisterCommand(AdminConfig.StaffCommand, function(src, args)
    if src > 0 then
        report(src, args)
    end
end, false)
AddEventHandler("playerDropped", function()
    local src = tonumber(source)
    A.sessions[src] = nil
    A.toggles[src] = nil
    if A.toggleCharacters then
        A.toggleCharacters[src] = nil
    end
    rates[src] = nil
    reportAt[src] = nil
end)
function A.maintain()
    for src, state in pairs(A.toggles) do
        if not GetPlayerName(src) then
            A.toggles[src] = nil
        else
            local ok, char = pcall(A.character, src)
            for id, enabled in pairs(state) do
                local descriptor = A.actions[id]
                if
                    enabled
                    and descriptor
                    and (
                        not ok
                        or (A.toggleCharacters and A.toggleCharacters[src] ~= char.charIdentifier)
                        or not A.staff(src)
                        or not A.allowed(src, descriptor.permission)
                    )
                then
                    A.effect(src, id, { enabled = false })
                    state[id] = false
                end
            end
        end
    end
    for src, session in pairs(A.sessions) do
        local ok, char = pcall(A.character, src)
        if
            not ok
            or char.charIdentifier ~= session.character
            or not A.staff(src)
            or session.expires < os.time()
        then
            A.sessions[src] = nil
            TriggerClientEvent("jrs_admin:client:close", src)
        end
    end
    for target, states in pairs(A.managedTargets) do
        local targetOk, char = pcall(A.character, target)
        for id, entry in pairs(states) do
            local actorOk, actor = pcall(A.character, entry.actor)
            if
                entry.enabled
                and (
                    not targetOk
                    or char.charIdentifier ~= entry.character
                    or not actorOk
                    or actor.charIdentifier ~= entry.actorCharacter
                    or not A.staff(entry.actor)
                    or not A.allowed(entry.actor, entry.permission)
                    or (
                        entry.actor ~= target
                        and not A.canManageTarget(entry.actor, target)
                    )
                )
            then
                if GetPlayerName(target) then
                    A.effect(target, id, { enabled = false })
                end
                states[id] = nil
            end
        end
        if not GetPlayerName(target) then
            A.managedTargets[target] = nil
        end
    end
end
CreateThread(function()
    while true do
        Wait(5000)
        A.maintain()
    end
end)
