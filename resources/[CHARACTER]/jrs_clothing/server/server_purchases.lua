-- jrs_clothing: purchases domain.
local Runtime = JRSClothing.Server

local function RollbackNewOutfit(source, charid, outfitid, itemData, previousCurrent)
    if type(itemData) == 'table' and itemData.itemId and type(RemoveItemById) == 'function' then
        pcall(function() RemoveItemById(source, itemData.itemId, 1) end)
    end
    if outfitid then
        pcall(function()
            MySQL.update.await('DELETE FROM jrs_clothing_outfits WHERE outfit_id = ? AND charid = ?',
                { tostring(outfitid), tonumber(charid) })
        end)
    end
    pcall(function()
        if previousCurrent and previousCurrent.clothes then
            Runtime.S.SetCurrent(charid, tostring(previousCurrent.clothes), tostring(previousCurrent.outfit_id or 0))
            if previousCurrent.hidden_categories ~= nil then
                MySQL.update.await('UPDATE jrs_clothing_current SET hidden_categories = ? WHERE charid = ?',
                    { previousCurrent.hidden_categories, tonumber(charid) })
            end
        else
            MySQL.update.await('DELETE FROM jrs_clothing_current WHERE charid = ?', { tonumber(charid) })
        end
    end)
end

-- ---------------------------------------------------------------------------
-- Save a new outfit (the only path that creates outfit rows)
-- ---------------------------------------------------------------------------
-- returns ok, outfitId, reason, serverTotal
local function SaveOutfitAtomic(source, rawClothes, rawName, clientGender, creatorMode, hintedCharId, expected)
    if not Runtime.DatabaseReady() then return false, nil, 'database_not_ready' end

    local charid = tonumber(GetCharIdentifier(source, hintedCharId))
    if not charid then return false, nil, 'character_not_loaded' end

    local gender = Runtime.ResolveGender(source, clientGender)
    local baseline = Runtime.GetCurrentClothesSnapshot(charid)
    local clothes, dropped = Runtime.S.FreeSelection(rawClothes, gender, baseline)
    if type(clothes) ~= 'table' or not next(clothes) then return false, nil, 'invalid_clothes' end
    if dropped > 0 then
        Runtime.S.Audit(source, charid, 'invalid_pieces', 0, nil, { dropped = dropped, where = 'save' })
    end

    local onboardingStage = MySQL.scalar.await(
        'SELECT stage FROM jrs_appearance_onboarding WHERE charid = ? LIMIT 1', { charid })
    creatorMode = creatorMode == true and onboardingStage == 'clothing'

    local name = 'Default'
    if not creatorMode then
        name = Runtime.S.CleanName(rawName)
        if not name then return false, nil, 'invalid_name' end
        if Runtime.CountModels(clothes) == 0 then return false, nil, 'empty_outfit' end
    end

    local quote = ClothingPricing.Quote(baseline, clothes, {
        job = Runtime.PlayerJob(source),
        free = creatorMode,
    })
    local total = quote.total

    if not creatorMode then
        if not Runtime.HasIdentityCard(charid) then return false, nil, 'identity_required' end
        if Runtime.IsClothingFacilityClosedForSource(source) then return false, nil, 'facility_closed' end
        local limit = Runtime.MaxOutfits()
        if limit > 0 and Runtime.OutfitCount(charid) >= limit then return false, nil, 'outfit_limit' end
        if not Runtime.PriceMatches(expected, total) then return false, nil, 'price_changed', total end
    end
    if total > 0 and (tonumber(GetCharMoney(source)) or 0) < total then
        return false, nil, 'not_enough_money', total
    end

    -- Saved outfits are backed by a normal jrs_outfit item. The authoritative
    -- addItemSync call below decides whether the inventory is loaded/full.
    if not creatorMode and ClothingConfig.OutfitItem and type(JRSClothingEnsureOutfitItem) == 'function' then
        pcall(JRSClothingEnsureOutfitItem)
    end

    local outfitid = Runtime.GenerateOutfitId()
    if not outfitid then return false, nil, 'outfit_id_failed' end

    local okEncode, clothesJson = pcall(json.encode, clothes)
    if not okEncode or type(clothesJson) ~= 'string' then return false, nil, 'encode_failed' end

    local previousCurrent = MySQL.single.await(
        'SELECT clothes, outfit_id, hidden_categories FROM jrs_clothing_current WHERE charid = ? LIMIT 1',
        { charid })

    -- Outfit row and the "currently worn" row land together or not at all.
    local statements = {
        { query = [[
            INSERT INTO jrs_clothing_outfits (charid, outfit_id, price, name, clothes, singleitems, gender)
            VALUES (?, ?, ?, ?, ?, ?, ?)
          ]], values = { charid, outfitid, total, name, clothesJson, '[]', gender or '' } },
    }
    for _, statement in ipairs(Runtime.S.CurrentStatements(charid, clothesJson, outfitid)) do
        statements[#statements + 1] = statement
    end
    local okTx, txResult = pcall(MySQL.transaction.await, statements)
    if not okTx or txResult ~= true then return false, nil, 'outfit_insert_failed' end

    local createdItemData = nil
    if not creatorMode and ClothingConfig.OutfitItem then
        local itemMetadata = {
            outfit_id = outfitid,
            outfitName = name,
            owner_charid = charid,
            unique = true,
            stackable = false,
        }

        local itemOk, itemReason, itemData = false, 'inventory_not_ready', nil
        for _ = 1, 5 do
            itemOk, itemReason, itemData = GiveItem(source, ClothingConfig.OutfitItem, 1, itemMetadata)
            if itemOk == true then break end
            if itemReason == 'invalid_item' then
                if type(JRSClothingEnsureOutfitItem) == 'function' then pcall(JRSClothingEnsureOutfitItem) end
                if GetResourceState('jrs_inventory') == 'started' then
                    pcall(function() exports.jrs_inventory:reloadItemTable() end)
                end
            elseif itemReason ~= 'inventory_not_loaded' and itemReason ~= 'inventory_not_ready'
                and itemReason ~= 'player_not_found' then
                break
            end
            Wait(250)
        end

        if itemOk ~= true then
            RollbackNewOutfit(source, charid, outfitid, itemData, previousCurrent)
            if itemReason == 'invalid_item' then itemReason = 'outfit_item_missing' end
            return false, nil, itemReason or 'item_add_failed'
        end
        createdItemData = itemData
    end

    -- Charge only after SQL + inventory item both succeeded; undo both if the
    -- debit fails so this path can neither dupe nor leave a half-saved outfit.
    if total > 0 and RemoveCurrency(source, total) ~= true then
        RollbackNewOutfit(source, charid, outfitid, createdItemData, previousCurrent)
        return false, nil, 'currency_remove_failed'
    end

    Runtime.S.Audit(source, charid, creatorMode and 'creator_outfit' or 'buy_outfit', total, outfitid, {
        pieces = quote.count, subtotal = quote.subtotal, percent = quote.percent, name = name,
    })
    return true, tonumber(outfitid) or outfitid, nil, total
end

-- Legacy bridge callback: same path, price argument is ignored.
Runtime.register('jrs_clothing:SaveOutfit', 'Write', function(source, clothes, name, _ignoredPrice, gender, creatorMode)
    local ok, id, reason, total = Runtime.WithWriteLock(source, function()
        return SaveOutfitAtomic(source, clothes, name, gender, creatorMode, nil, nil)
    end)
    return ok, id, reason, total
end, false, nil, 'rate_limited')

local function SendOutfitSaveResult(source, requestId, ok, outfitId, reason, total)
    TriggerClientEvent('jrs_clothing:saveOutfitResult', source, tostring(requestId or ''), ok == true,
        outfitId, tostring(reason or ''), tonumber(total))
end

-- Dedicated request/response event used by the NUI save button. Arguments:
--   requestId, clothesJson, name, price (ignored), gender (hint), creatorMode,
--   hintedCharId, expectedTotal (what the player agreed to; compared, never charged)
RegisterNetEvent('jrs_clothing:saveOutfitRequest', function(requestId, clothesJson, name, _ignoredPrice, gender, creatorMode, hintedCharId, expected)
    local src = tonumber(source)
    if not src or src <= 0 then return end
    if type(requestId) ~= 'string' or requestId == '' or #requestId > 80 or not requestId:match('^[%w:_%-]+$') then
        return
    end

    if not Runtime.S.Allow(src, 'saveOutfitRequest', 'Write') then
        SendOutfitSaveResult(src, requestId, false, nil, 'save_busy')
        return
    end

    local clothes = Runtime.S.DecodeJson(clothesJson, 65536)
    if not clothes then
        SendOutfitSaveResult(src, requestId, false, nil, 'invalid_clothes')
        return
    end
    if type(name) ~= 'string' and creatorMode ~= true then
        SendOutfitSaveResult(src, requestId, false, nil, 'invalid_name')
        return
    end

    local ok, id, reason, total = Runtime.WithWriteLock(src, function()
        return SaveOutfitAtomic(src, clothes, name, gender, creatorMode == true, hintedCharId, expected)
    end)
    SendOutfitSaveResult(src, requestId, ok == true, id, reason, total)
end)

-- ---------------------------------------------------------------------------
-- Wearable (body) state
-- ---------------------------------------------------------------------------
Runtime.register('jrs_clothing:SaveWearable', 'Write', function(source, outfitid, wearable)
    if not Runtime.DatabaseReady() then return false end
    local charid = GetCharIdentifier(source)
    if not charid or type(wearable) ~= 'table' then return false end

    -- Only the two body slots are ever stored here.
    local picked = {}
    if type(wearable.bodies_upper) == 'table' then picked.bodies_upper = wearable.bodies_upper end
    if type(wearable.bodies_lower) == 'table' then picked.bodies_lower = wearable.bodies_lower end
    local clean = Runtime.S.ValidateClothes(picked, Runtime.ResolveGender(source, nil))
    if not clean or not next(clean) then return false end

    -- The F1 menu may not know the outfit id yet: use the one currently worn.
    local resolved = Runtime.S.CleanOutfitId(outfitid)
    if not resolved or resolved == '0' then
        resolved = Runtime.S.CleanOutfitId(MySQL.scalar.await(
            'SELECT outfit_id FROM jrs_clothing_current WHERE charid = ? LIMIT 1', { charid }))
    end
    if not resolved or resolved == '0' then return false end

    -- Only this character's own outfits (or the one currently worn).
    local owned = MySQL.scalar.await(
        'SELECT 1 FROM jrs_clothing_outfits WHERE outfit_id = ? AND charid = ? LIMIT 1', { resolved, charid })
    if not owned then
        local current = MySQL.scalar.await(
            'SELECT outfit_id FROM jrs_clothing_current WHERE charid = ? LIMIT 1', { charid })
        if tostring(current or '') ~= resolved then return false end
    end

    local ok, encoded = pcall(json.encode, clean)
    if not ok then return false end
    local affected = MySQL.update.await([[
        INSERT INTO jrs_clothing_wearables (charid, outfit_id, skin)
        VALUES (?, ?, ?)
        ON DUPLICATE KEY UPDATE skin = VALUES(skin)
    ]], { charid, resolved, encoded })
    return affected ~= nil
end, false)

-- ---------------------------------------------------------------------------
-- Modify an existing outfit
-- ---------------------------------------------------------------------------
Runtime.register('jrs_clothing:ModifyOutfit', 'Write', function(source, rawClothes, outfitid, expected)
    return Runtime.WithWriteLock(source, function()
        if not Runtime.DatabaseReady() then return false, 'database_not_ready' end
        local charid = GetCharIdentifier(source)
        local outfit = Runtime.S.CleanOutfitId(outfitid)
        if not charid or not outfit then return false, 'invalid_outfit' end
        if not Runtime.HasIdentityCard(charid) then return false, 'identity_required' end
        if Runtime.IsClothingFacilityClosedForSource(source) then return false, 'facility_closed' end

        local oldOutfit = MySQL.single.await([[
            SELECT clothes, price, gender FROM jrs_clothing_outfits
            WHERE outfit_id = ? AND charid = ? LIMIT 1
        ]], { outfit, charid })
        if not oldOutfit then return false, 'outfit_not_found' end

        local gender = Runtime.ResolveGender(source, oldOutfit.gender)
        local oldClothes = Runtime.DecodeClothingPayload(oldOutfit.clothes)
        local clothes, dropped = Runtime.S.FreeSelection(rawClothes, gender, oldClothes)
        if type(clothes) ~= 'table' or Runtime.CountModels(clothes) == 0 then return false, 'invalid_clothes' end
        if dropped > 0 then Runtime.S.Audit(source, charid, 'invalid_pieces', 0, outfit, { dropped = dropped, where = 'modify' }) end

        local base = ClothingConfig.ModifyOutfitFullPrice and (tonumber(oldOutfit.price) or 0) or 0
        local quote = ClothingPricing.Quote(oldClothes, clothes, { job = Runtime.PlayerJob(source), base = base })
        local total = quote.total
        if not Runtime.PriceMatches(expected, total) then return false, 'price_changed', total end
        if total > 0 and (tonumber(GetCharMoney(source)) or 0) < total then return false, 'not_enough_money', total end

        local clothesJson = json.encode(clothes)
        if total > 0 and RemoveCurrency(source, total) ~= true then return false, 'currency_remove_failed' end

        local statements = {
            { query = 'UPDATE jrs_clothing_outfits SET clothes = ?, price = ? WHERE outfit_id = ? AND charid = ?',
              values = { clothesJson, total, outfit, charid } },
        }
        for _, statement in ipairs(Runtime.S.CurrentStatements(charid, clothesJson, outfit)) do
            statements[#statements + 1] = statement
        end
        local okTx, txResult = pcall(MySQL.transaction.await, statements)
        if not okTx or txResult ~= true then
            if total > 0 then AddCurrency(source, total) end
            return false, 'outfit_insert_failed'
        end

        Runtime.S.Audit(source, charid, 'modify_outfit', total, outfit, {
            pieces = quote.count, subtotal = quote.subtotal, percent = quote.percent,
        })
        return true, clothes, nil, total
    end)
end, false, 'rate_limited')

-- ---------------------------------------------------------------------------
-- Single items (rings, heavy coats, ...)
-- ---------------------------------------------------------------------------
Runtime.register('jrs_clothing:BuySingleItem', 'Write', function(source, rawClothes, expected, clientGender)
    return Runtime.WithWriteLock(source, function()
        local charid = GetCharIdentifier(source)
        if not charid then return false, 'character_not_loaded' end
        if not Runtime.HasIdentityCard(charid) then return false, 'identity_required' end
        if Runtime.IsClothingFacilityClosedForSource(source) then return false, 'facility_closed' end

        local gender = Runtime.ResolveGender(source, clientGender)
        local clothes, dropped = Runtime.S.FreeSelection(rawClothes, gender, {})
        if type(clothes) ~= 'table' then return false, 'invalid_clothes' end
        if dropped > 0 then Runtime.S.Audit(source, charid, 'invalid_pieces', 0, nil, { dropped = dropped, where = 'single' }) end

        local purchases, only = {}, {}
        for itemName, categories in pairs(ClothingConfig.SingleItemCategory or {}) do
            local pieces = {}
            if type(categories) == 'table' then
                for _, category in ipairs(categories) do
                    local component = type(category) == 'string' and clothes[category] or nil
                    if type(component) == 'table' and (tonumber(component.model) or 0) > 0 then
                        pieces[#pieces + 1] = { cat = category, model = component.model, texture = component.texture }
                        only[category] = true
                    end
                end
            end
            if #pieces > 0 then purchases[#purchases + 1] = { item = tostring(itemName), clothes = pieces } end
        end
        if #purchases == 0 then return false, 'no_selected_item' end

        -- Single items are bought as new pieces: nothing counts as already owned.
        local quote = ClothingPricing.Quote({}, clothes, { job = Runtime.PlayerJob(source), only = only })
        local total = quote.total
        if not Runtime.PriceMatches(expected, total) then return false, 'price_changed', total end
        if total > 0 and (tonumber(GetCharMoney(source)) or 0) < total then return false, 'not_enough_money', total end

        if type(JRSClothingEnsureOutfitItem) == 'function' then pcall(JRSClothingEnsureOutfitItem) end

        local created = {}
        local function undo()
            for _, added in ipairs(created) do
                if added.itemId then RemoveItemById(source, added.itemId, 1) else RemoveItem(source, added.item, 1) end
            end
        end
        for _, purchase in ipairs(purchases) do
            local ok, reason, itemData = GiveItem(source, purchase.item, 1, {
                clothes = purchase.clothes, gender = gender or '', unique = true, stackable = false,
            })
            if ok ~= true then undo(); return false, reason or 'item_add_failed' end
            created[#created + 1] = { item = purchase.item, itemId = type(itemData) == 'table' and itemData.itemId or nil }
        end

        if total > 0 and RemoveCurrency(source, total) ~= true then
            undo()
            return false, 'currency_remove_failed'
        end
        Runtime.S.Audit(source, charid, 'buy_single', total, nil, { items = #purchases, percent = quote.percent })
        return true, nil, nil, total
    end)
end, false, 'rate_limited')

-- ---------------------------------------------------------------------------
-- Equip / item / delete / rename
-- ---------------------------------------------------------------------------
