-- jrs_barber server: schema migration and current-look persistence.
-- Shared globals (read by other files of this resource): JRSBarberAudit, JRSBarberDatabaseWait,
--   JRSBarberPersist, JRSBarberReadLook

local JRSBarberDatabaseReady

JRSBarberDatabaseReady = false

local schemaStatements = {
    [[
        CREATE TABLE IF NOT EXISTS `jrs_appearance_legacy_backup` (
            `charid` INT NOT NULL,
            `compPlayer` LONGTEXT NOT NULL,
            `skinPlayer` LONGTEXT NOT NULL,
            `migrated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`charid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]],
    [[
        CREATE TABLE IF NOT EXISTS `jrs_appearance_onboarding` (
            `charid` INT NOT NULL,
            `stage` VARCHAR(32) NOT NULL DEFAULT 'clothing',
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`charid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]],
    [[
        CREATE TABLE IF NOT EXISTS `jrs_barber` (
            `charid` INT NOT NULL,
            `hairstyle` LONGTEXT NOT NULL,
            `overlays` LONGTEXT NOT NULL,
            `permanentoverlay` LONGTEXT NOT NULL,
            `outfit_id` VARCHAR(50) DEFAULT NULL,
            PRIMARY KEY (`charid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]],
    [[
        CREATE TABLE IF NOT EXISTS `jrs_barber_audit` (
            `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
            `charid` INT NOT NULL,
            `identifier` VARCHAR(120) NOT NULL DEFAULT '',
            `action` VARCHAR(24) NOT NULL,
            `total` DECIMAL(10,2) NOT NULL DEFAULT 0,
            `items` TEXT NOT NULL,
            `shop` VARCHAR(64) NOT NULL DEFAULT '',
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `jrs_barber_audit_charid_idx` (`charid`),
            KEY `jrs_barber_audit_created_idx` (`created_at`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]]
}

local function columnInfo(tableName, columnName)
    return MySQL.single.await([[
        SELECT DATA_TYPE AS data_type, IS_NULLABLE AS is_nullable,
            CHARACTER_MAXIMUM_LENGTH AS max_length
        FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ?
    ]], { tableName, columnName })
end

local function ensureColumn(tableName, columnName, definition)
    local column = columnInfo(tableName, columnName)
    if not column then
        MySQL.query.await(('ALTER TABLE `%s` ADD COLUMN `%s` %s'):format(tableName, columnName, definition))
        column = columnInfo(tableName, columnName)
    end
    if not column then error(('Missing column %s.%s'):format(tableName, columnName)) end
    return column
end

local function ensureIndex(tableName, indexName, ddl)
    local exists = tonumber(MySQL.scalar.await([[
        SELECT COUNT(*) FROM information_schema.STATISTICS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND INDEX_NAME = ?
    ]], { tableName, indexName })) or 0
    if exists == 0 then
        MySQL.query.await(('ALTER TABLE `%s` ADD %s'):format(tableName, ddl))
    end
end

exports('IsSchemaReady', function() return JRSBarberDatabaseReady == true end)

CreateThread(function()
    -- Wait for oxmysql, then run every step in its own pcall (auto-migration:
    -- no manual SQL import). One failing step never aborts the rest.
    for _ = 1, 240 do
        local okReady, ready = pcall(function() return exports.oxmysql:isReady() end)
        if okReady and ready ~= false then break end
        Wait(500)
    end

    local function step(name, fn)
        local ok, err = pcall(fn)
        if ok then
            -- print(('[jrs_barber] migration step %s ok'):format(name))
        else
            print(('^1[jrs_barber] migration step %s failed: %s^7'):format(name, tostring(err)))
        end
    end

    for index, statement in ipairs(schemaStatements) do
        step('table #' .. index, function() MySQL.query.await(statement) end)
    end
    -- Safe upgrades for databases created by older releases.
    step('column jrs_barber.permanentoverlay', function()
        local column = ensureColumn('jrs_barber', 'permanentoverlay', 'LONGTEXT NULL')
        MySQL.update.await("UPDATE jrs_barber SET permanentoverlay = '[]' WHERE permanentoverlay IS NULL OR permanentoverlay = ''")
        if tostring(column.data_type):lower() ~= 'longtext' or column.is_nullable ~= 'NO' then
            MySQL.query.await('ALTER TABLE jrs_barber MODIFY permanentoverlay LONGTEXT NOT NULL')
        end
    end)
    step('column jrs_barber.outfit_id', function()
        local column = ensureColumn('jrs_barber', 'outfit_id', 'VARCHAR(50) NULL')
        if tostring(column.data_type):lower() ~= 'varchar' or tonumber(column.max_length) ~= 50 or column.is_nullable ~= 'YES' then
            MySQL.query.await('ALTER TABLE jrs_barber MODIFY outfit_id VARCHAR(50) NULL')
        end
    end)
    step('audit retention', function()
        if BarberConfig.AuditLog ~= false then
            local keep = tonumber(BarberConfig.AuditKeepDays) or 90
            if keep > 0 then
                MySQL.update.await(
                    'DELETE FROM jrs_barber_audit WHERE created_at < (NOW() - INTERVAL ? DAY)', { math.floor(keep) })
            end
        end
    end)

    -- The barber tables themselves are what purchases need.
    local okCount, tableCount = pcall(MySQL.scalar.await, [[
        SELECT COUNT(*) FROM information_schema.TABLES
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'jrs_barber'
    ]])
    local ok = okCount and tonumber(tableCount) == 1
    local err = 'barber tables missing'
    JRSBarberDatabaseReady = ok
    print(('[jrs_barber] schema %s'):format(ok and 'ready' or 'NOT ready'))
    if not ok then
        print(('[jrs_barber] Database initialization failed: %s'):format(tostring(err)))
        return
    end


end)

-- ---------------------------------------------------------------------------
-- Persistence helpers (used by callbacks.lua, server.lua and the exports)
-- ---------------------------------------------------------------------------

local UPSERT_BARBER_SQL = [[
    INSERT INTO jrs_barber (charid, hairstyle, overlays, permanentoverlay, outfit_id)
    VALUES (?, ?, ?, '[]', ?)
    ON DUPLICATE KEY UPDATE
        hairstyle = VALUES(hairstyle),
        overlays = VALUES(overlays),
        outfit_id = VALUES(outfit_id)
]]

function JRSBarberDatabaseWait(timeoutMs)
    local deadline = GetGameTimer() + (tonumber(timeoutMs) or 10000)
    while JRSBarberDatabaseReady ~= true and GetGameTimer() < deadline do Wait(50) end
    return JRSBarberDatabaseReady == true
end

--- Reads the stored look of a character. Returns hair, overlays, exists.
function JRSBarberReadLook(charid)
    local ok, row = pcall(MySQL.single.await,
        'SELECT hairstyle, overlays, outfit_id FROM jrs_barber WHERE charid = ? LIMIT 1', { charid })
    if not ok or not row then return {}, {}, false, nil end
    return JRSBarberDecode(row.hairstyle), JRSBarberDecode(row.overlays), true, row.outfit_id
end

--- Writes a (already cleaned) look in ONE transaction: the barber row, the
--- one-time legacy backup and the skinPlayer mirror (eye hash + removal of the
--- legacy hair/overlay keys jrs_character would otherwise re-apply).
--- Returns true on success.
function JRSBarberPersist(charid, hair, overlays, outfitId)
    charid = tonumber(charid)
    if not charid or type(hair) ~= 'table' or type(overlays) ~= 'table' then return false end

    local hairJson, overlayJson = json.encode(hair), json.encode(overlays)
    if #hairJson > 65535 or #overlayJson > 65535 then return false end

    local queries = {
        { query = UPSERT_BARBER_SQL, values = { charid, hairJson, overlayJson, tostring(tonumber(outfitId) or 0) } },
        { query = [[
            INSERT IGNORE INTO jrs_appearance_legacy_backup (charid, compPlayer, skinPlayer)
            SELECT charidentifier, compPlayer, skinPlayer FROM jrs_characters WHERE charidentifier = ?
        ]], values = { charid } },
    }

    local okRow, row = pcall(MySQL.single.await,
        'SELECT skinPlayer FROM jrs_characters WHERE charidentifier = ? LIMIT 1', { charid })
    if okRow and row then
        local skin = JRSBarberDecode(row.skinPlayer)
        skin.Hair = nil
        skin.Beard = nil

        -- Eye colour is a 1-based index here but a raw hash in skinPlayer.Eyes.
        local entry = hair.eyes
        local index = type(entry) == 'table' and tonumber(entry.model) or nil
        if index and index > 0 then
            local gender = BarberCore.GenderFromSex(skin.sex) or 'male'
            local hash = tonumber(BarberCore.EyeList(gender)[index])
            if hash then skin.Eyes = hash end
        end

        for _, layer in ipairs(BarberOverlayLayers or {}) do
            local prefix = tostring(layer.name or '') .. '_'
            for key in pairs(skin) do
                if string.sub(tostring(key), 1, #prefix) == prefix then skin[key] = nil end
            end
        end
        queries[#queries + 1] = {
            query = 'UPDATE jrs_characters SET skinPlayer = ? WHERE charidentifier = ?',
            values = { json.encode(skin), charid },
        }
    end

    local ok, result = pcall(MySQL.transaction.await, queries)
    if not ok or result ~= true then
        print(('[jrs_barber] persist failed for char %s: %s'):format(tostring(charid), tostring(result)))
        return false
    end
    pcall(function() exports.jrs_core:RefreshAppearanceCache(charid) end)
    return true
end

-- ---------------------------------------------------------------------------
-- Purchase audit log (+ optional webhook read only from a server convar)
-- ---------------------------------------------------------------------------

local function cleanForWebhook(value)
    value = tostring(value or ''):gsub('[%c@`]', ' ')
    return value:sub(1, 120)
end

function JRSBarberAudit(src, charid, action, total, items, shop)
    local itemIds = {}
    for _, item in ipairs(items or {}) do itemIds[#itemIds + 1] = tostring(item.id) end
    local itemText = table.concat(itemIds, ',')
    if #itemText > 1000 then itemText = itemText:sub(1, 1000) end

    local identifier = ''
    pcall(function() identifier = tostring(GetPlayerIdentifierByType(src, 'license') or '') end)

    if BarberConfig.AuditLog ~= false then
        CreateThread(function()
            pcall(MySQL.insert.await, [[
                INSERT INTO jrs_barber_audit (charid, identifier, action, total, items, shop)
                VALUES (?, ?, ?, ?, ?, ?)
            ]], { charid, identifier:sub(1, 120), tostring(action):sub(1, 24), total or 0, itemText, tostring(shop or ''):sub(1, 64) })
        end)
    end

    local url = GetConvar('jrs_barber_webhook', '')
    if url ~= '' and url:match('^https://') then
        local body = json.encode({
            username = 'jrs_barber',
            allowed_mentions = { parse = {} },
            content = cleanForWebhook(('Barber %s - char %s paid $%.2f [%s] (%s)'):format(
                tostring(action), tostring(charid), tonumber(total) or 0, itemText, tostring(shop or '-'))),
        })
        PerformHttpRequest(url, function() end, 'POST', body, { ['Content-Type'] = 'application/json' })
    end
end
