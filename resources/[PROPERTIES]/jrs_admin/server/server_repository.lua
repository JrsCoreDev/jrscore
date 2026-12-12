local A = Admin
A.databaseReady = false
CreateThread(function()
    MySQL.query.await(
        [[CREATE TABLE IF NOT EXISTS jrs_admin_bans (identifier VARCHAR(100) PRIMARY KEY, reason VARCHAR(600) NOT NULL, expires_at BIGINT NOT NULL DEFAULT 0, actor VARCHAR(100), created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)]]
    )
    MySQL.query.await(
        [[CREATE TABLE IF NOT EXISTS jrs_admin_audit (id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, actor VARCHAR(100), action VARCHAR(60), target VARCHAR(100), details LONGTEXT, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)]]
    )
    MySQL.query.await(
        [[CREATE TABLE IF NOT EXISTS jrs_admin_reports (id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY, identifier VARCHAR(100), character_id INT, player_name VARCHAR(150), message VARCHAR(1600), status VARCHAR(20) DEFAULT 'open', staff VARCHAR(100), created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)]]
    )
    A.databaseReady = true
end)
function A.db()
    if not A.databaseReady then
        A.fail("database_starting")
    end
end
function A.audit(src, action, target, details)
    local actor = A.character(src).identifier
    return MySQL.insert.await(
        "INSERT INTO jrs_admin_audit (actor,action,target,details) VALUES (?,?,?,?)",
        { actor, action, tostring(target or ""), json.encode(details or {}) }
    )
end
function A.auditResult(id, values, ok, result)
    MySQL.update.await("UPDATE jrs_admin_audit SET details=? WHERE id=?", {
        json.encode({
            values = values,
            outcome = ok and "submitted" or "failed",
            error = not ok and (type(result) == "table" and result.adminError or "operation_failed") or nil,
        }),
        id,
    })
end
function A.activeBan(identifier)
    A.db()
    return MySQL.single.await(
        "SELECT identifier,reason,expires_at FROM jrs_admin_bans WHERE identifier=? AND (expires_at=0 OR expires_at>?) LIMIT 1",
        { identifier, os.time() }
    )
end
exports("GetActiveBan", A.activeBan)
exports("IsBanStoreReady", function()
    return A.databaseReady
end)
function A.ban(src, identifier, reason, hours)
    A.db()
    if not A.canManageIdentifier(src, identifier) then
        A.fail("protected_target")
    end
    if not A.allowed(src, "admin.ban") then
        A.fail("permission_denied")
    end
    local expiry = hours == 0 and 0 or os.time() + math.floor(hours * 3600)
    MySQL.prepare.await(
        "INSERT INTO jrs_admin_bans (identifier,reason,expires_at,actor) VALUES (?,?,?,?) ON DUPLICATE KEY UPDATE reason=VALUES(reason),expires_at=VALUES(expires_at),actor=VALUES(actor)",
        { identifier, reason, expiry, A.character(src).identifier }
    )
    for _, raw in ipairs(GetPlayers()) do
        local target = tonumber(raw)
        local ok, char = pcall(A.character, target)
        if ok and char.identifier == identifier then
            DropPlayer(target, "JRS | " .. reason)
        end
    end
end
exports("GetPlayerDiscordRoles", function()
    return {}
end)
exports("GetDiscordServerTag", function()
    return nil, "not_configured"
end)
A.methods.characters = function(src, p)
    if not A.allowed(src, "admin.database") then
        A.fail("permission_denied")
    end
    A.db()
    local term = A.text(p.search or "", 80)
    return MySQL.query.await(
        [[SELECT charidentifier AS characterId,firstname,lastname,job,jobgrade,money,gold FROM jrs_characters WHERE CAST(charidentifier AS CHAR)=? OR firstname LIKE ? OR lastname LIKE ? ORDER BY charidentifier DESC LIMIT 50]],
        { term, "%" .. term .. "%", "%" .. term .. "%" }
    )
end
A.methods.reports = function(src)
    if not A.allowed(src, "admin.reports") then
        A.fail("permission_denied")
    end
    A.db()
    return MySQL.query.await(
        "SELECT id,character_id,player_name,message,status,created_at FROM jrs_admin_reports ORDER BY id DESC LIMIT 100"
    )
end
A.methods.close_report = function(src, p)
    if not A.allowed(src, "admin.reports") then
        A.fail("permission_denied")
    end
    local id = A.number(p.id, 1, 2147483647, true)
    MySQL.update.await(
        "UPDATE jrs_admin_reports SET status='closed',staff=? WHERE id=? AND status='open'",
        { A.character(src).identifier, id }
    )
    return true
end
A.methods.bans = function(src)
    if not A.allowed(src, "admin.ban") then
        A.fail("permission_denied")
    end
    A.db()
    return MySQL.query.await(
        "SELECT identifier,reason,expires_at,created_at FROM jrs_admin_bans WHERE expires_at=0 OR expires_at>? ORDER BY created_at DESC LIMIT 100",
        { os.time() }
    )
end

-- Independent deferral: core connection checks remain in their own resource.
AddEventHandler("playerConnecting", function(_, _, deferrals)
    local src = source
    deferrals.defer()
    Wait(0)
    local ok, reason = pcall(function()
        local deadline = GetGameTimer() + 10000
        while not A.databaseReady and GetGameTimer() < deadline do Wait(50) end
        A.db()
        for _, identifier in ipairs(GetPlayerIdentifiers(src)) do
            local ban = A.activeBan(identifier)
            if ban then return "JRS | " .. tostring(ban.reason) end
        end
    end)
    if not ok then
        print("[jrs_admin] Connection ban check failed: " .. tostring(reason))
        deferrals.done("JRS | Administration checks unavailable. Please reconnect.")
        return
    end
    Wait(0)
    -- Successful deferrals require no argument; an explicit nil is serialized
    -- across the runtime boundary and can become an unknown rejection.
    if type(reason) == "string" and reason ~= "" then
        deferrals.done(reason)
    else
        deferrals.done()
    end
end)
