-- Server-only account registration and one-time owner bootstrap.
-- The singleton database row serializes simultaneous first connections.
JRSAccountBootstrap = {}
local B = JRSAccountBootstrap
local ready, initializing, ownerIdentifier = false, nil, nil

local INITIALIZE_SQL = [[
    INSERT IGNORE INTO jrs_core_bootstrap (`id`, `state`)
    SELECT 1, CASE WHEN EXISTS (SELECT 1 FROM jrs_users LIMIT 1)
        OR EXISTS (SELECT 1 FROM jrs_characters LIMIT 1)
        THEN 'existing' ELSE 'available' END
]]

local LOCK_BOOTSTRAP_SQL = [[
    SELECT id FROM jrs_core_bootstrap WHERE id = 1 FOR UPDATE
]]

local CLAIM_SQL = [[
    UPDATE jrs_core_bootstrap
    SET owner_identifier = ?, state = 'claimed', claimed_at = CURRENT_TIMESTAMP
    WHERE id = 1 AND state = 'available' AND owner_identifier IS NULL
      AND ? = 1 AND NOT EXISTS (SELECT 1 FROM jrs_users LIMIT 1)
      AND NOT EXISTS (SELECT 1 FROM jrs_characters LIMIT 1)
]]

local INSERT_ACCOUNT_SQL = [[
    INSERT IGNORE INTO jrs_users (`identifier`, `chars`, `group`)
    SELECT ?, ?, CASE WHEN ? = 1 OR EXISTS (
        SELECT 1 FROM jrs_core_bootstrap WHERE id = 1 AND owner_identifier = ?
    ) THEN 'owner' ELSE 'user' END
]]

local PROMOTE_OWNER_SQL = [[
    UPDATE jrs_users SET `group` = 'owner'
    WHERE identifier = ? AND (? = 1 OR EXISTS (
        SELECT 1 FROM jrs_core_bootstrap WHERE id = 1 AND owner_identifier = ?
    )) AND (`group` IS NULL OR `group` <> 'owner')
]]

local CLOSE_BOOTSTRAP_SQL = [[
    UPDATE jrs_core_bootstrap SET state = 'closed'
    WHERE id = 1 AND state = 'available' AND owner_identifier IS NULL
]]

function B.IsOwnerIdentifier(identifier)
    return type(ownerIdentifier) == 'string' and ownerIdentifier ~= ''
        and ownerIdentifier:lower() == tostring(identifier or ''):lower()
end

function B.Initialize()
    if ready then return true end
    if initializing then return Citizen.Await(initializing) end

    local pending = promise.new()
    initializing = pending
    local ok = pcall(function()
        local schema = LoadResourceFile(GetCurrentResourceName(), 'sql/owner_bootstrap.sql')
        assert(type(schema) == 'string' and schema ~= '', 'Owner bootstrap schema is missing')
        MySQL.query.await(schema)
        MySQL.query.await(INITIALIZE_SQL)
        local row = MySQL.single.await('SELECT owner_identifier FROM jrs_core_bootstrap WHERE id = 1')
        assert(type(row) == 'table', 'Owner bootstrap state is missing')
        ownerIdentifier = row.owner_identifier
    end)
    ready = ok
    initializing = nil
    pending:resolve(ok)
    return ok
end

function B.EnsureAccount(identifier, chars, trustedOwner)
    if type(identifier) ~= 'string' or identifier == '' or #identifier > 50 then
        return nil, 'invalid_identifier'
    end
    if not B.Initialize() then return nil, 'bootstrap_unavailable' end

    local bootstrapEnabled = GetConvarInt('jrs_first_player_owner', 1) == 1 and 1 or 0
    local trusted = trustedOwner == true and 1 or 0
    local ok, row = pcall(function()
        local committed = MySQL.transaction.await({
            { query = LOCK_BOOTSTRAP_SQL, values = {} },
            { query = CLAIM_SQL, values = { identifier, bootstrapEnabled } },
            { query = INSERT_ACCOUNT_SQL, values = { identifier, tonumber(chars) or 1, trusted, identifier } },
            { query = PROMOTE_OWNER_SQL, values = { identifier, trusted, identifier } },
            { query = CLOSE_BOOTSTRAP_SQL, values = {} },
        })
        if committed ~= true then return nil end
        return MySQL.single.await([[
            SELECT u.*, b.owner_identifier AS bootstrap_owner_identifier
            FROM jrs_users u LEFT JOIN jrs_core_bootstrap b ON b.id = 1
            WHERE u.identifier = ? LIMIT 1
        ]], { identifier })
    end)
    if not ok or type(row) ~= 'table' then return nil, 'account_storage_failed' end
    ownerIdentifier = row.bootstrap_owner_identifier
    return row
end

MySQL.ready(function()
    if not B.Initialize() then
        print('^1[jrs_core] Account bootstrap could not initialize. Check database access and the installation schema.^0')
    end
end)
