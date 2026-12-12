-- jrs_clothing: outfits domain.
local Runtime = JRSClothing.Server

Runtime.register('jrs_clothing:EquipOutfit', 'Write', function(source, id)
    if not Runtime.DatabaseReady() then return false, nil, id, 'database_not_ready' end
    local charid = GetCharIdentifier(source)
    local outfit = Runtime.S.CleanOutfitId(id)
    if not charid then return false, nil, id, 'character_not_loaded' end
    if not outfit then return false, nil, id, 'outfit_not_found' end

    local row = MySQL.single.await(
        'SELECT clothes, gender FROM jrs_clothing_outfits WHERE outfit_id = ? AND charid = ? LIMIT 1', { outfit, charid })
    if not row then return false, nil, id, 'outfit_not_found' end

    local clothes = Runtime.DecodeClothingPayload(row.clothes)
    if Runtime.CountModels(clothes) == 0 then return false, nil, id, 'empty_outfit' end
    if not Runtime.S.SetCurrent(charid, tostring(row.clothes or '{}'), outfit) then
        return false, nil, id, 'current_outfit_failed'
    end
    return true, clothes, tonumber(outfit) or outfit, 'success'
end, false, nil, nil, 'rate_limited')

Runtime.register('jrs_clothing:GiveOutfit', 'Write', function(source, id)
    return Runtime.WithWriteLock(source, function()
        if not Runtime.DatabaseReady() then return false, nil, 'database_not_ready' end
        local charid = GetCharIdentifier(source)
        local outfit = Runtime.S.CleanOutfitId(id)
        if not charid or not Runtime.HasIdentityCard(charid) then return false, nil, 'identity_required' end
        if not outfit then return false, nil, 'outfit_not_found' end

        -- Fixed server price; nothing from the NUI is used.
        local price = ClothingPricing.Round(math.max(0, tonumber(ClothingConfig.OutfitItemPrice) or 0))
        if price > 0 and (tonumber(GetCharMoney(source)) or 0) < price then
            return false, nil, 'not_enough_money'
        end

        local row = MySQL.single.await(
            'SELECT clothes, name FROM jrs_clothing_outfits WHERE outfit_id = ? AND charid = ? LIMIT 1', { outfit, charid })
        if not row then return false, nil, 'outfit_not_found' end

        if type(JRSClothingEnsureOutfitItem) == 'function' then pcall(JRSClothingEnsureOutfitItem) end

        local itemName = ClothingConfig.OutfitItem or 'jrs_outfit'
        local itemOk, itemReason, itemData = GiveItem(source, itemName, 1, {
            outfit_id = outfit,
            outfitName = tostring(row.name or 'Outfit'),
            owner_charid = tonumber(charid),
            unique = true,
            stackable = false,
        })
        if itemOk ~= true then return false, nil, itemReason or 'item_add_failed' end

        if price > 0 and RemoveCurrency(source, price) ~= true then
            if type(itemData) == 'table' and itemData.itemId then
                RemoveItemById(source, itemData.itemId, 1)
            else
                RemoveItem(source, itemName, 1)
            end
            return false, nil, 'currency_remove_failed'
        end
        Runtime.S.Audit(source, charid, 'outfit_item', price, outfit, nil)
        -- The item must not equip or change the current outfit; using it does.
        return true, nil, tonumber(outfit) or outfit
    end)
end, false, nil, 'rate_limited')

Runtime.register('jrs_clothing:DeleteOutfit', 'Write', function(source, id)
    return Runtime.WithWriteLock(source, function()
        if not Runtime.DatabaseReady() then return false end
        local charid = GetCharIdentifier(source)
        local outfit = Runtime.S.CleanOutfitId(id)
        if not charid or not outfit then return false end

        local row = MySQL.single.await(
            'SELECT name FROM jrs_clothing_outfits WHERE outfit_id = ? AND charid = ? LIMIT 1', { outfit, charid })
        if not row then return false end

        local ok, result = pcall(MySQL.transaction.await, {
            { query = 'DELETE FROM jrs_clothing_outfits WHERE outfit_id = ? AND charid = ?', values = { outfit, charid } },
            { query = 'DELETE FROM jrs_clothing_wearables WHERE outfit_id = ? AND charid = ?', values = { outfit, charid } },
        })
        if not ok or result ~= true then return false end
        Runtime.S.Audit(source, charid, 'delete_outfit', 0, outfit, { name = tostring(row.name or '') })
        return true
    end)
end, false)

Runtime.register('jrs_clothing:RenameOutfit', 'Write', function(source, id, rawName)
    return Runtime.WithWriteLock(source, function()
        if not Runtime.DatabaseReady() then return false, 'database_not_ready' end
        local charid = GetCharIdentifier(source)
        local outfit = Runtime.S.CleanOutfitId(id)
        if not charid or not outfit then return false, 'outfit_not_found' end
        local name = Runtime.S.CleanName(rawName)
        if not name then return false, 'invalid_name' end

        local affected = MySQL.update.await(
            'UPDATE jrs_clothing_outfits SET name = ? WHERE outfit_id = ? AND charid = ?', { name, outfit, charid }) or 0
        if affected < 1 then
            -- Same name submitted again also reports 0 rows; confirm ownership.
            local exists = MySQL.scalar.await(
                'SELECT 1 FROM jrs_clothing_outfits WHERE outfit_id = ? AND charid = ? LIMIT 1', { outfit, charid })
            if not exists then return false, 'outfit_not_found' end
        end
        Runtime.S.Audit(source, charid, 'rename_outfit', 0, outfit, { name = name })
        return true, name
    end)
end, false, 'rate_limited')

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    Runtime.writeBusy = {}
end)
