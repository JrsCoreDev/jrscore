-- jrs_clothing client: price quote, preview revert and item sync for the tailor UI.
-- Shared globals (read by other files of this resource): CalculatePrice, ContextualDataOn,
--   OutfitPrice, RevertPreviewChanges, SendItemsSync, UpdateContextualDatas

local BuildClothingQuote, ClothingLastQuote

ContextualDataOn = false

-- Compatibility hook for older integrations. This edition has no colour editor.
function UpdateContextualDatas()
    ContextualDataOn = false
end

-- ---------------------------------------------------------------------------
-- Cart / price display
-- ---------------------------------------------------------------------------
-- The NUI cart is the list of pieces whose model differs from what the player
-- owns (OldClothesCache). The numbers come from the same shared function the
-- server uses to charge (ClothingPricing.Quote); the server recomputes them on
-- purchase and refuses if they disagree with what the player agreed to.
OutfitPrice = 0          -- stored price of the outfit being modified (set from the server's own list)
ClothingLastQuote = nil  -- last quote shown, sent back as "expected" on purchase

local function singleItemSet()
    local set = {}
    for _, categories in pairs(ClothingConfig.SingleItemCategory or {}) do
        if type(categories) == 'table' then
            for _, category in ipairs(categories) do set[category] = true end
        end
    end
    return set
end

function BuildClothingQuote()
    -- Only the first-time creator outfit is free. (The home wardrobe used to show 0
    -- here while the server still charged; both now show the real price.)
    local free = CreatorMode == true
    local oldCache = (not SingleItemMode and type(OldClothesCache) == 'table') and OldClothesCache or {}
    local newCache = type(ClothesCache) == 'table' and ClothesCache or {}

    -- Only categories this gender can wear are priced, like the server does.
    local visible = {}
    for category in pairs(ClothingAssets[SelectedGender] or {}) do visible[category] = newCache[category] end

    return ClothingPricing.Quote(oldCache, visible, {
        job = Playerjob,
        base = ClothingConfig.ModifyOutfitFullPrice and (tonumber(OutfitPrice) or 0) or 0,
        free = free,
        only = SingleItemMode and singleItemSet() or nil,
    })
end

function CalculatePrice()
    local quote = BuildClothingQuote()
    ClothingLastQuote = quote

    local lines = {}
    for _, line in ipairs(quote.lines) do
        lines[#lines + 1] = {
            category = line.category,
            label = ClothingLang.Label(line.category),
            model = line.model,
            price = line.price,
        }
    end
    SendClothingNUIMessage({
        type = 'cartUpdate',
        lines = lines,
        count = quote.count,
        subtotal = quote.subtotal,
        percent = quote.percent,
        discount = quote.discount,
        base = quote.base,
        total = quote.total,
        free = CreatorMode == true,
    })
    return quote.total
end

--- Tell the NUI the current UI index / mode of some categories after Lua moved them.
function SendItemsSync(categories)
    local items = {}
    for _, category in ipairs(categories) do
        if category ~= 'bodies_upper' and category ~= 'bodies_lower' then
            local entry = BuildClothingItem(category, category)
            if entry then
                items[#items + 1] = {
                    id = entry.id, value = entry.value, clothingMode = entry.clothingMode,
                    mpCount = entry.mpCount, npcCount = entry.npcCount, totalAmount = entry.totalAmount,
                }
            end
        end
    end
    SendClothingNUIMessage({ type = 'itemsSync', items = items })
end

-- Put one category back to the piece the player owns (runs inside the edit queue).
local function restoreCategory(category)
    if type(ClothesCache[category]) ~= 'table' then return end
    local old = type(OldClothesCache) == 'table' and OldClothesCache[category] or nil
    local oldModel = math.floor(tonumber(type(old) == 'table' and old.model or 0) or 0)
    if oldModel <= 0 then
        Change(0, category, 'model')
        ClothesCache[category].model = 0
        ClothesCache[category].texture = 0
        return
    end
    if not Change(oldModel, category, 'model') then return end
    local texture = old.texture
    local palette = type(texture) == 'table' and tonumber(texture.palette or texture.model) or tonumber(texture)
    if palette and palette >= 1 then Change(oldModel, category, 'variants', palette) end
    if type(texture) == 'table' and type(ClothesCache[category].texture) == 'table' then
        for tintId = 1, 3 do
            local wanted = tonumber(texture['tint' .. (tintId - 1)])
            local have = tonumber(ClothesCache[category].texture['tint' .. (tintId - 1)])
            if wanted and wanted ~= have then Change(oldModel, category, tintId, wanted) end
        end
    end
end

--- Revert some categories (or every changed one when `categories` is nil) to
--- the pieces the player already owns. Nothing is charged; this is the
--- "cancel this piece" half of the live fitting-room preview.
function RevertPreviewChanges(categories)
    local list = {}
    if type(categories) == 'table' then
        for _, category in ipairs(categories) do list[#list + 1] = category end
    else
        local quote = ClothingLastQuote or BuildClothingQuote()
        for _, line in ipairs(quote.lines) do list[#list + 1] = line.category end
    end
    if #list == 0 then return false end

    local function applyAll()
        for _, category in ipairs(list) do
            local ok, err = pcall(restoreCategory, category)
            if not ok then print(('^3[jrs_clothing] revert %s failed: %s^7'):format(tostring(category), tostring(err))) end
            pcall(function() if SmartBodyAfterGarmentChange then SmartBodyAfterGarmentChange(category) end end)
        end
        SendItemsSync(list)
        SendClothingNUIMessage({ type = 'hidecontextualDatas' })
        ContextualDataOn = false
        CalculatePrice()
    end

    if #list == 1 then
        QueueClothingEdit('model:' .. list[1], applyAll)
    else
        CancelClothingEdits()
        QueueClothingEdit('revert', applyAll)
    end
    return true
end
