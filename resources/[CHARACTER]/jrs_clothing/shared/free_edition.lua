-- jrs_core Free Edition: new garment selections use their default appearance.
-- Existing saved textures remain readable for appearance restoration.
JRSClothingFree = {}

function JRSClothingFree.DefaultTexture(gender, category, model)
    if gender ~= 'male' and gender ~= 'female' then
        for _, candidate in ipairs({ 'male', 'female' }) do
            local list = ClothingAssets[candidate] and ClothingAssets[candidate][category]
            if list and list[model] then return JRSClothingFree.DefaultTexture(candidate, category, model) end
        end
        return 0
    end
    local assets = ClothingAssets[gender] and ClothingAssets[gender][category]
    local asset = assets and assets[model]
    if not asset then return 0 end
    local index = GetFirstAllowedClothingVariantIndex(gender, category, model) or 1
    if asset.drawable then
        local variant = asset.variants and asset.variants[index] or {}
        local tint = variant.tint or {}
        return { palette = index, tint0 = tonumber(variant.tint0 or tint[1]) or 0,
            tint1 = tonumber(variant.tint1 or tint[2]) or 0, tint2 = tonumber(variant.tint2 or tint[3]) or 0 }
    end
    return index
end

local function sameTexture(left, right)
    if type(left) ~= type(right) then return false end
    if type(left) ~= 'table' then return left == right end
    return left.palette == right.palette and (left.tint0 or 0) == right.tint0
        and (left.tint1 or 0) == right.tint1 and (left.tint2 or 0) == right.tint2
end

local function copyTexture(texture)
    if type(texture) ~= 'table' then return texture end
    local copy = {}
    for key, value in pairs(texture) do copy[key] = value end
    return copy
end

-- Both arguments must already have passed catalogue validation. The baseline
-- comes from server-owned storage, never from a second client payload.
function JRSClothingFree.Selection(gender, clothes, baseline)
    for category, entry in pairs(clothes or {}) do
        if category ~= 'bodies_upper' and category ~= 'bodies_lower' and (tonumber(entry.model) or 0) > 0 then
            local old = baseline and baseline[category]
            local default = JRSClothingFree.DefaultTexture(gender, category, entry.model)
            if type(old) == 'table' and old.model == entry.model and not sameTexture(entry.texture, default) then
                entry.texture = copyTexture(old.texture)
            else
                entry.texture = default
            end
        end
    end
    return clothes
end
