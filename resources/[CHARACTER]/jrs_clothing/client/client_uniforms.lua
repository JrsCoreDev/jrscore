-- jrs_clothing client: uniform resolution against the live catalogue (ResolveUniformClothes export).

local ResolveUniformClothes

-- Resolve uniforms against the actual catalog, never against guessed model indices.
local categories = {
    'shirts_full', 'pants', 'skirts', 'boots', 'vests', 'coats', 'coats_closed',
    'neckties', 'neckwear', 'hats', 'aprons', 'gloves', 'masks', 'cloaks',
    'ponchos', 'chaps', 'dresses', 'unionsuits_full', 'overalls_full',
    'spats', 'suspenders', 'gauntlets', 'overalls_modular_uppers', 'overalls_modular_lowers',
}

-- Live NPC copy (11-04): spawn the source NPC hidden on this client, read every garment it
-- wears and map each one onto the catalog. A garment the catalog does not list yet is added
-- to this client's catalog only (never saved/listed in shops), so the exact NPC look is kept.
local Runtime = JRSClothing and JRSClothing.Client
local liveCache = {}

local function readNpcGarments(pedName, outfit)
    local model = joaat(pedName)
    if not IsModelValid(model) then return nil, 'Invalid NPC model: ' .. pedName end
    RequestModel(model)
    local deadline = GetGameTimer() + 10000
    while not HasModelLoaded(model) do
        if GetGameTimer() > deadline then return nil, 'NPC model did not load: ' .. pedName end
        Wait(10)
    end
    local pos = GetEntityCoords(PlayerPedId())
    local npc = CreatePed(model, pos.x, pos.y, pos.z - 40.0, 0.0, false, false, false, false)
    SetModelAsNoLongerNeeded(model)
    if not npc or npc == 0 or not DoesEntityExist(npc) then return nil, 'NPC spawn failed' end
    SetEntityVisible(npc, false)
    SetEntityCollision(npc, false, false)
    FreezeEntityPosition(npc, true)
    SetEntityInvincible(npc, true)
    SetBlockingOfNonTemporaryEvents(npc, true)
    if outfit then
        Citizen.InvokeNative(0x77FF8D35EEC6BBC4, npc, outfit, false) -- EquipMetaPedOutfitPreset
    else
        Citizen.InvokeNative(0x283978A15512B2FE, npc, true)
    end
    Citizen.InvokeNative(0xCC8CA3E88256E58F, npc, false, true, true, true, false)
    deadline = GetGameTimer() + 4000
    while not Citizen.InvokeNative(0xA0BC8FAED8CFEB3C, npc) and GetGameTimer() < deadline do Wait(10) end
    Wait(100)
    local garments = {}
    local count = Runtime.GetNumComponentsInPed(npc) or 0
    for i = 0, count - 1 do
        local category = Runtime.GetCategoryOfComponentAtIndex(npc, i)
        local drawable, albedo, normal, material = GetMetaPedAssetGuids(npc, i)
        local palette, t0, t1, t2 = GetMetaPedAssetTint(npc, i)
        garments[#garments + 1] = { categoryHash = category, drawable = drawable, albedo = albedo,
            normal = normal, material = material, palette = palette, tint = { t0 or 0, t1 or 0, t2 or 0 } }
    end
    DeleteEntity(npc)
    return garments
end

local function resolveLive(gender, source)
    local key = gender .. ':' .. source.ped .. ':' .. tostring(source.outfit)
    if liveCache[key] then return liveCache[key] end
    local catalog = ClothingAssets and ClothingAssets[gender]
    if not Runtime or not catalog then return nil, 'Clothing runtime not ready' end
    local garments, reason = readNpcGarments(source.ped, source.outfit)
    if not garments then return nil, reason end
    local byHash = {}
    for _, category in ipairs(categories) do byHash[joaat(category)] = category end
    local result, added, report = {}, false, {}
    for _, g in ipairs(garments) do
        local category = byHash[g.categoryHash]
        if category and g.drawable and g.drawable ~= 0 then
            catalog[category] = catalog[category] or {}
            local list = catalog[category]
            local modelIndex, textureIndex
            for m, asset in ipairs(list) do
                if asset.drawable == g.drawable then
                    modelIndex = m
                    for t, variant in ipairs(asset.variants or {}) do
                        if variant.albedo == g.albedo and (variant.palette == g.palette or not textureIndex) then
                            textureIndex = t
                            if variant.palette == g.palette then break end
                        end
                    end
                    break
                end
            end
            local entry = { albedo = g.albedo, normal = g.normal, material = g.material, palette = g.palette,
                tint = g.tint, ped = source.ped, outfit = source.outfit, uniformOnly = true }
            if not modelIndex then
                list[#list + 1] = { drawable = g.drawable, variants = { entry }, uniformOnly = true }
                modelIndex, textureIndex, added = #list, 1, true
            elseif not textureIndex then
                list[modelIndex].variants = list[modelIndex].variants or {}
                table.insert(list[modelIndex].variants, entry)
                textureIndex, added = #list[modelIndex].variants, true
            end
            result[category] = { model = modelIndex, texture = textureIndex,
                tint0 = g.tint[1], tint1 = g.tint[2], tint2 = g.tint[3], palette = g.palette }
            report[#report + 1] = ('%s=%d/%d%s'):format(category, modelIndex, textureIndex,
                g.palette == 0 and ' (fixed colour)' or '')
        end
    end
    if added and RefreshJrsClothingAccessIndex then RefreshJrsClothingAccessIndex() end
    print(('[jrs_clothing] Uniform copied from %s outfit %s: %s'):format(source.ped, tostring(source.outfit),
        table.concat(report, ', ')))
    if not next(result) then return nil, 'NPC wears no catalog clothing: ' .. source.ped end
    liveCache[key] = result
    return result
end

function ResolveUniformClothes(gender, definition, source)
    local catalog = ClothingAssets and ClothingAssets[gender]
    if not catalog or type(definition) ~= 'table' then return nil, 'Invalid uniform' end
    local result = {}
    if type(source) == 'table' and source.live and type(source.ped) == 'string' then
        local live, reason = resolveLive(gender, source)
        if not live then
            if not source.fallback then return nil, reason end
            print(('[jrs_clothing] Live uniform failed (%s), using fallback.'):format(tostring(reason)))
            return ResolveUniformClothes(gender, definition, source.fallback)
        end
        -- Fill missing essentials (shirt/trousers/boots) from the fallback NPC.
        local base = source.fallback and ResolveUniformClothes(gender, definition, source.fallback) or nil
        for _, category in ipairs(categories) do
            local item = live[category]
            if item then
                result[category] = { model = item.model, texture = item.texture,
                    tint0 = item.tint0, tint1 = item.tint1, tint2 = item.tint2, palette = item.palette }
            elseif base and base[category] and (category == 'boots' or category == 'pants'
                or category == 'shirts_full') and not (category == 'pants' and live.skirts) then
                result[category] = base[category]
            else
                result[category] = { model = 0, texture = 0 }
            end
        end
        return result
    end
    if source then
        if type(source) ~= 'table' or type(source.ped) ~= 'string' then
            return nil, 'Invalid NPC source'
        end
        local found = 0
        for _, category in ipairs(categories) do
            result[category] = { model = 0, texture = 0 }
            for model, asset in ipairs(catalog[category] or {}) do
                for texture, variant in ipairs(asset.variants or {}) do
                    if variant.ped == source.ped and (source.outfit == nil or variant.outfit == source.outfit)
                        and IsClothingAssetAllowed(gender, category, model)
                        and IsClothingVariantAllowed(gender, category, model, texture) then
                        result[category] = { model = model, texture = texture }
                        found = found + 1
                        break
                    end
                end
                if result[category].model > 0 then break end
            end
        end
        local hasUpper = result.shirts_full.model > 0
        local hasLower = result.pants.model > 0 or result.skirts.model > 0
        local hasFullBody = result.dresses.model > 0 or result.unionsuits_full.model > 0
            or result.overalls_full.model > 0
        if found == 0 or (not hasFullBody and not (hasUpper and hasLower)) or result.boots.model == 0 then
            return nil, 'NPC uniform is incomplete in the selected gender catalog: ' .. source.ped
        end
    else
        for _, category in ipairs(categories) do
            local data = definition[category]
            if data then
                local model = tonumber(data.model)
                if not model or model < 0 or model % 1 ~= 0 then return nil, 'Invalid model: ' .. category end
                if model == 0 then
                    result[category] = { model = 0, texture = 0 }
                else
                    local texture = tonumber(data.texture)
                    if not IsClothingAssetAllowed(gender, category, model) then
                        return nil, 'Unavailable clothing: ' .. category
                    end
                    if not texture or texture <= 0 or texture % 1 ~= 0 or not IsClothingVariantAllowed(gender, category, model, texture) then
                        texture = GetFirstAllowedClothingVariantIndex(gender, category, model)
                    end
                    if not texture then return nil, 'Unavailable texture: ' .. category end
                    result[category] = { model = model, texture = texture,
                        tint0 = data.tint0, tint1 = data.tint1, tint2 = data.tint2 }
                end
            end
        end
    end
    if not next(result) then return nil, 'Empty uniform' end
    return result
end

exports('ResolveUniformClothes', ResolveUniformClothes)
