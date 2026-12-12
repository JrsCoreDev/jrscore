-- jrs_clothing server: schema migration, outfit item registration and current-clothes persistence.
-- Shared globals (read by other files of this resource): JRSClothingDatabaseReady,
--   JRSClothingEnsureOutfitItem, JRSClothingSrv

JRSClothingDatabaseReady = false

local schemaStatements = {
    [[
        CREATE TABLE IF NOT EXISTS `jrs_clothing_current` (
            `charid` INT NOT NULL,
            `clothes` LONGTEXT NOT NULL,
            `outfit_id` VARCHAR(50) DEFAULT NULL,
            `hidden_categories` LONGTEXT NULL,
            PRIMARY KEY (`charid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]],
    [[
        CREATE TABLE IF NOT EXISTS `jrs_clothing_outfits` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `charid` INT NOT NULL,
            `outfit_id` VARCHAR(50) NOT NULL,
            `price` DECIMAL(10,2) NOT NULL DEFAULT 0,
            `name` VARCHAR(255) NOT NULL DEFAULT '',
            `clothes` LONGTEXT NOT NULL,
            `singleitems` LONGTEXT NOT NULL,
            `gender` VARCHAR(32) NOT NULL DEFAULT '',
            PRIMARY KEY (`id`),
            UNIQUE KEY `jrs_clothing_outfit_unique` (`outfit_id`),
            KEY `jrs_clothing_outfit_charid_idx` (`charid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]],
    [[
        CREATE TABLE IF NOT EXISTS `jrs_clothing_wearables` (
            `charid` INT NOT NULL,
            `outfit_id` VARCHAR(50) NOT NULL,
            `skin` LONGTEXT NOT NULL,
            PRIMARY KEY (`charid`, `outfit_id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]],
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
        CREATE TABLE IF NOT EXISTS `jrs_clothing_audit` (
            `id` BIGINT NOT NULL AUTO_INCREMENT,
            `charid` INT NULL,
            `identifier` VARCHAR(64) NULL,
            `action` VARCHAR(32) NOT NULL,
            `amount` DECIMAL(10,2) NOT NULL DEFAULT 0,
            `outfit_id` VARCHAR(50) NULL,
            `detail` VARCHAR(1024) NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `jrs_clothing_audit_char_idx` (`charid`, `created_at`),
            KEY `jrs_clothing_audit_action_idx` (`action`, `created_at`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]],
    [[
        CREATE TABLE IF NOT EXISTS `jrs_appearance_onboarding` (
            `charid` INT NOT NULL,
            `stage` VARCHAR(32) NOT NULL DEFAULT 'clothing',
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`charid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]]
}

local function columnExists(tableName, columnName)
    return (tonumber(MySQL.scalar.await([[
        SELECT COUNT(*) FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ?
    ]], { tableName, columnName })) or 0) > 0
end

local function indexExists(tableName, indexName)
    return (tonumber(MySQL.scalar.await([[
        SELECT COUNT(*) FROM information_schema.STATISTICS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND INDEX_NAME = ?
    ]], { tableName, indexName })) or 0) > 0
end

local function ensureColumn(tableName, columnName, definition)
    if not columnExists(tableName, columnName) then
        MySQL.query.await(('ALTER TABLE `%s` ADD COLUMN `%s` %s'):format(tableName, columnName, definition))
    end
end

local function repairClothingSchema()
    ensureColumn('jrs_clothing_current', 'charid', 'INT NOT NULL')
    ensureColumn('jrs_clothing_current', 'clothes', "LONGTEXT NOT NULL")
    ensureColumn('jrs_clothing_current', 'outfit_id', 'VARCHAR(50) DEFAULT NULL')
    ensureColumn('jrs_clothing_current', 'hidden_categories', 'LONGTEXT NULL')

    ensureColumn('jrs_clothing_outfits', 'charid', 'INT NOT NULL')
    ensureColumn('jrs_clothing_outfits', 'outfit_id', 'VARCHAR(50) NOT NULL')
    ensureColumn('jrs_clothing_outfits', 'price', 'DECIMAL(10,2) NOT NULL DEFAULT 0')
    ensureColumn('jrs_clothing_outfits', 'name', "VARCHAR(255) NOT NULL DEFAULT ''")
    ensureColumn('jrs_clothing_outfits', 'clothes', 'LONGTEXT NOT NULL')
    ensureColumn('jrs_clothing_outfits', 'singleitems', 'LONGTEXT NULL')
    ensureColumn('jrs_clothing_outfits', 'gender', "VARCHAR(32) NOT NULL DEFAULT ''")

    ensureColumn('jrs_clothing_wearables', 'charid', 'INT NOT NULL')
    ensureColumn('jrs_clothing_wearables', 'outfit_id', 'VARCHAR(50) NOT NULL')
    ensureColumn('jrs_clothing_wearables', 'skin', 'LONGTEXT NOT NULL')

    -- Legacy versions used numeric outfit ids. Keep everything string-safe.
    MySQL.query.await('ALTER TABLE `jrs_clothing_current` MODIFY `outfit_id` VARCHAR(50) NULL')
    MySQL.query.await('ALTER TABLE `jrs_clothing_outfits` MODIFY `outfit_id` VARCHAR(50) NULL')
    MySQL.query.await('ALTER TABLE `jrs_clothing_wearables` MODIFY `outfit_id` VARCHAR(50) NULL')

    MySQL.update.await("UPDATE `jrs_clothing_outfits` SET `gender` = 'male' WHERE `gender` IN ('true', '1')")
    MySQL.update.await("UPDATE `jrs_clothing_outfits` SET `gender` = 'female' WHERE `gender` IN ('false', '0')")
    MySQL.update.await("UPDATE `jrs_clothing_outfits` SET `singleitems` = '[]' WHERE `singleitems` IS NULL OR `singleitems` = ''")
    MySQL.query.await('ALTER TABLE `jrs_clothing_outfits` MODIFY `singleitems` LONGTEXT NOT NULL')

    if not indexExists('jrs_clothing_outfits', 'jrs_clothing_outfit_unique') then
        pcall(function()
            MySQL.query.await('ALTER TABLE `jrs_clothing_outfits` ADD UNIQUE KEY `jrs_clothing_outfit_unique` (`outfit_id`)')
        end)
    end
    if not indexExists('jrs_clothing_outfits', 'jrs_clothing_outfit_charid_idx') then
        pcall(function()
            MySQL.query.await('ALTER TABLE `jrs_clothing_outfits` ADD KEY `jrs_clothing_outfit_charid_idx` (`charid`)')
        end)
    end
    -- Ownership checks are always (charid, outfit_id).
    if not indexExists('jrs_clothing_outfits', 'jrs_clothing_outfit_owner_idx') then
        pcall(function()
            MySQL.query.await('ALTER TABLE `jrs_clothing_outfits` ADD KEY `jrs_clothing_outfit_owner_idx` (`charid`, `outfit_id`)')
        end)
    end
    -- Very old installs created jrs_clothing_current without its key. Best effort;
    -- it fails harmlessly when duplicate rows exist (SetCurrent copes either way).
    if not indexExists('jrs_clothing_current', 'PRIMARY') then
        local ok, err = pcall(function()
            MySQL.query.await('ALTER TABLE `jrs_clothing_current` ADD PRIMARY KEY (`charid`)')
        end)
        if not ok then
            print(('[jrs_clothing] jrs_clothing_current has no primary key and it could not be added: %s'):format(tostring(err)))
        end
    end
end

local function ensureOrdinaryOutfitItem()
    if not ClothingConfig.OutfitItem or tostring(ClothingConfig.OutfitItem) == '' then return true end

    local tableExists = (tonumber(MySQL.scalar.await([[
        SELECT COUNT(*) FROM information_schema.TABLES
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'jrs_items'
    ]])) or 0) > 0
    if not tableExists then return false end

    local columns = MySQL.query.await([[
        SELECT COLUMN_NAME FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'jrs_items'
    ]]) or {}
    local available = {}
    for _, row in ipairs(columns) do
        available[tostring(row.COLUMN_NAME or row.column_name or '')] = true
    end
    if not available.item then return false end

    local fieldOrder = { 'item', 'label', 'limit', 'can_remove', 'type', 'usable', 'descriptions', 'metadata', 'category' }
    local function ensureItem(itemName, label, description)
        itemName = tostring(itemName or '')
        if itemName == '' then return end
        local exists = MySQL.scalar.await('SELECT 1 FROM `jrs_items` WHERE `item` = ? LIMIT 1', { itemName })
        if exists then
            if available.usable then
                MySQL.update.await('UPDATE `jrs_items` SET `usable` = 1 WHERE `item` = ?', { itemName })
            end
            return
        end

        local wanted = {
            item = itemName,
            label = tostring(label or itemName),
            limit = 0.2,
            can_remove = 1,
            type = 'item',
            usable = 1,
            descriptions = tostring(description or 'Wearable clothing item'),
            -- This items table uses a compact flag/default column; per-instance
            -- clothing metadata is stored in characters.inventory by jrs_inventory.
            metadata = 0,
            category = 'clothing',
        }
        local fields, placeholders, params = {}, {}, {}
        for _, field in ipairs(fieldOrder) do
            if available[field] then
                fields[#fields + 1] = ('`%s`'):format(field)
                placeholders[#placeholders + 1] = '?'
                params[#params + 1] = wanted[field]
            end
        end
        MySQL.insert.await(
            ('INSERT INTO `jrs_items` (%s) VALUES (%s)'):format(table.concat(fields, ', '), table.concat(placeholders, ', ')),
            params
        )
    end

    ensureItem(ClothingConfig.OutfitItem, 'Outfit', 'Saved clothing outfit')
    for itemName in pairs(ClothingConfig.SingleItemCategory or {}) do
        local label = tostring(itemName):gsub('_', ' '):gsub('(%a)([%w]*)', function(first, rest)
            return first:upper() .. rest
        end)
        ensureItem(itemName, label, 'Wearable clothing item')
    end
    -- Refresh the inventory definition cache after inserting the normal item.
    if GetResourceState('jrs_inventory') == 'started' then
        pcall(function() exports.jrs_inventory:reloadItemTable() end)
    end
    return true
end

JRSClothingEnsureOutfitItem = ensureOrdinaryOutfitItem

exports('IsSchemaReady', function() return JRSClothingDatabaseReady == true end)

CreateThread(function()
    -- Wait for oxmysql, then run every step in its own pcall (auto-migration:
    -- no manual SQL import). One failing step never aborts the rest.
    for _ = 1, 240 do
        local okReady, ready = pcall(function() return exports.oxmysql:isReady() end)
        if okReady and ready ~= false then break end
        Wait(500)
    end

    for index, statement in ipairs(schemaStatements) do
        local ok, err = pcall(function() MySQL.query.await(statement) end)
        if ok then
            -- print(('[jrs_clothing] migration step table #%d ok'):format(index))
        else
            print(('^1[jrs_clothing] migration step table #%d failed: %s^7'):format(index, tostring(err)))
        end
    end

    local repairOk, repairErr = pcall(repairClothingSchema)
    if repairOk then
        -- print('[jrs_clothing] migration step columns/indexes ok')
    else
        -- Existing servers can have legacy keys/column definitions. As long as
        -- the required tables/columns exist, saving must stay available.
        print(('^1[jrs_clothing] migration step columns/indexes failed: %s^7'):format(tostring(repairErr)))
    end

    local function requiredColumn(tableName, columnName)
        local ok, count = pcall(MySQL.scalar.await, [[
            SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ?
        ]], { tableName, columnName })
        return ok and (tonumber(count) or 0) > 0
    end

    local required = {
        {'jrs_clothing_current', 'charid'},
        {'jrs_clothing_current', 'clothes'},
        {'jrs_clothing_current', 'outfit_id'},
        {'jrs_clothing_outfits', 'charid'},
        {'jrs_clothing_outfits', 'outfit_id'},
        {'jrs_clothing_outfits', 'name'},
        {'jrs_clothing_outfits', 'clothes'},
        {'jrs_clothing_outfits', 'singleitems'},
        {'jrs_clothing_outfits', 'gender'},
    }
    for _, pair in ipairs(required) do
        if not requiredColumn(pair[1], pair[2]) then
            print(('[jrs_clothing] Missing required SQL column: %s.%s'):format(pair[1], pair[2]))
            JRSClothingDatabaseReady = false
            return
        end
    end

    JRSClothingDatabaseReady = true
    -- print('[jrs_clothing] schema ready')

    -- Keep the audit table bounded.
    local keepDays = tonumber(ClothingConfig.Audit and ClothingConfig.Audit.KeepDays) or 0
    if keepDays > 0 then
        pcall(function()
            MySQL.update.await('DELETE FROM `jrs_clothing_audit` WHERE `created_at` < (NOW() - INTERVAL ? DAY)',
                { math.floor(keepDays) })
        end)
    end

    -- The outfit is a normal inventory item. Keep item initialization separate
    -- from clothing SQL readiness and refresh jrs_inventory's item cache.
    local itemOk, itemResult = pcall(ensureOrdinaryOutfitItem)
    if not itemOk or itemResult ~= true then
        print(('[jrs_clothing] Outfit item initialization failed: %s'):format(tostring(itemResult)))
    end
end)

-- ---------------------------------------------------------------------------
-- Current-clothes writer shared by every server path.
-- UPDATE (works on legacy tables without a key) followed by an INSERT that only
-- fires when no row exists, both parameterised and inside one transaction.
-- hidden_categories is never touched by the UPDATE.
-- ---------------------------------------------------------------------------
JRSClothingSrv = JRSClothingSrv or {}

function JRSClothingSrv.CurrentStatements(charid, clothesJson, outfitId)
    charid = tonumber(charid)
    outfitId = tostring(outfitId or '')
    if outfitId == '' then outfitId = '0' end
    return {
        { query = 'UPDATE jrs_clothing_current SET clothes = ?, outfit_id = ? WHERE charid = ?',
          values = { clothesJson, outfitId, charid } },
        { query = [[
            INSERT INTO jrs_clothing_current (charid, clothes, outfit_id, hidden_categories)
            SELECT ?, ?, ?, '{}' FROM DUAL
            WHERE NOT EXISTS (SELECT 1 FROM jrs_clothing_current WHERE charid = ?)
          ]], values = { charid, clothesJson, outfitId, charid } },
    }
end

function JRSClothingSrv.SetCurrent(charid, clothesJson, outfitId)
    charid = tonumber(charid)
    if not charid or type(clothesJson) ~= 'string' or clothesJson == '' then return false end
    local ok, result = pcall(MySQL.transaction.await, JRSClothingSrv.CurrentStatements(charid, clothesJson, outfitId))
    return ok and result == true
end
