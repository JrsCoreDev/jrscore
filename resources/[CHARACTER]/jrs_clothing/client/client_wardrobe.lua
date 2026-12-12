-- jrs_clothing: wardrobe domain.
local Runtime = JRSClothing.Client

RegisterNetEvent("jrs_clothing:RemoveAllClothes", function(ped)
    ped = ped or PlayerPedId()
    -- Prevent stripping during death/loading transitions
    if not DoesEntityExist(ped) or IsPedDeadOrDying(ped, true) then return end
    RemoveAllClothesExceptEssentials(ped)
end)

RegisterCommand("undress", function()
    local ped = PlayerPedId()
    -- Prevent accidental undressing during loading/death states
    if not DoesEntityExist(ped) or IsPedDeadOrDying(ped, true) then return end
    TriggerEvent("jrs_clothing:RemoveAllClothes", ped)
end)

--- Reapply base MP body (baseskin) to the ped
--- This function properly applies the stored bodies_upper and bodies_lower with their original albedo
---@param ped number Optional ped entity (defaults to PlayerPedId())
-- Put the player's own MP body back on for `category` (used when no trusted
-- skin tone is known, instead of painting an NPC body with a wrong texture).
function Runtime.RestorePlayerBaseBody(ped, category)
    if type(WearableCache) ~= "table" then WearableCache = {} end
    WearableCache[category] = { model = 1 }
    if baseskin and baseskin[category] and baseskin[category] ~= 0 then
        NativeSetPedComponentEnabled(ped, baseskin[category], false, true)
    end
    NativeUpdatePedVariation(ped)
end

-- Public repair hook for resources that used to apply NPC body meshes.  Both
-- body slots are restored from this character's saved base skin before any
-- clothing overlay is applied.
function Runtime.RestorePlayerBodyMeshes(ped)
    ped = ped or PlayerPedId()
    Runtime.RestorePlayerBaseBody(ped, "bodies_upper")
    Runtime.RestorePlayerBaseBody(ped, "bodies_lower")
    ReapplyBaseSkin(ped)
    return true
end
exports('RestorePlayerBodyMeshes', Runtime.RestorePlayerBodyMeshes)

-- Player: the trusted skin albedo (smart_body.lua), falling back to the stored
-- one. Other peds: nil, so their own body albedo is kept.
function Runtime.TrustedSkinAlbedo(ped, bodyCat)
    if ped ~= PlayerPedId() then return nil end
    local albedo = SmartBodySkinAlbedo and SmartBodySkinAlbedo(ped, bodyCat)
    if albedo then return albedo end
    return baseskin and baseskin[bodyCat .. "_albedo"] ~= 0 and baseskin[bodyCat .. "_albedo"] or nil
end

function ReapplyBaseSkin(ped)
    ped = ped or PlayerPedId()

    if not baseskin or type(baseskin) ~= "table" then
        baseskin = {}
    end

    local isMale = IsPedMale(ped)
    local defaultUpper = isMale and (Runtime.ComponentsMale and Runtime.ComponentsMale["BODIES_UPPER"] and tonumber(Runtime.ComponentsMale["BODIES_UPPER"][1])) or (Runtime.ComponentsFemale and Runtime.ComponentsFemale["BODIES_UPPER"] and tonumber(Runtime.ComponentsFemale["BODIES_UPPER"][1])) or 0x206061DB
    local defaultLower = isMale and (Runtime.ComponentsMale and Runtime.ComponentsMale["BODIES_LOWER"] and tonumber(Runtime.ComponentsMale["BODIES_LOWER"][1])) or (Runtime.ComponentsFemale and Runtime.ComponentsFemale["BODIES_LOWER"] and tonumber(Runtime.ComponentsFemale["BODIES_LOWER"][1])) or 0x84BB6309

    if not baseskin["bodies_upper"] or baseskin["bodies_upper"] == 0 or baseskin["bodies_upper"] == false then
        local currentUpper = GetComponentEquiped(ped, "bodies_upper")
        baseskin["bodies_upper"] = (currentUpper and currentUpper ~= 0) and currentUpper or defaultUpper
    end

    if not baseskin["bodies_lower"] or baseskin["bodies_lower"] == 0 or baseskin["bodies_lower"] == false then
        local currentLower = GetComponentEquiped(ped, "bodies_lower")
        baseskin["bodies_lower"] = (currentLower and currentLower ~= 0) and currentLower or defaultLower
    end

    local equipped = GetCategoriesEquiped(ped)
    local palette, tint0, tint1, tint2

    -- Get head palette for consistency
    if equipped[`heads`] then
        local index = equipped[`heads`].index
        palette, tint0, tint1, tint2 = GetMetaPedAssetTint(ped, index)
    end

    -- Ensure bodies_upper is equipped
    if not equipped[`bodies_upper`] and baseskin["bodies_upper"] then
        NativeSetPedComponentEnabled(ped, baseskin["bodies_upper"], false, true)
        equipped = GetCategoriesEquiped(ped)
    end

    -- Reapply bodies_upper textures
    -- skin tone read off the player's own MP body (see
    -- SmartBodySkinAlbedo), never a stale value from another body/character.
    local skinAlbedo = Runtime.TrustedSkinAlbedo(ped, "bodies_upper")
    equipped = GetCategoriesEquiped(ped)
    if baseskin["bodies_upper"] and equipped[`bodies_upper`] then
        local index = equipped[`bodies_upper`].index
        local drawable, albedo, normal, material = GetMetaPedAssetGuids(ped, index)
        albedo = skinAlbedo or albedo

        UpdateCustomClothes(ped, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
    end

    -- Ensure bodies_lower is equipped
    if not equipped[`bodies_lower`] and baseskin["bodies_lower"] then
        NativeSetPedComponentEnabled(ped, baseskin["bodies_lower"], false, true)
        equipped = GetCategoriesEquiped(ped)
    end

    -- Reapply bodies_lower textures
    -- skin tone read off the player's own MP body (see
    -- SmartBodySkinAlbedo), never a stale value from another body/character.
    local skinAlbedo = Runtime.TrustedSkinAlbedo(ped, "bodies_lower")
    equipped = GetCategoriesEquiped(ped)
    if baseskin["bodies_lower"] and equipped[`bodies_lower`] then
        local index = equipped[`bodies_lower`].index
        local drawable, albedo, normal, material = GetMetaPedAssetGuids(ped, index)
        albedo = skinAlbedo or albedo

        UpdateCustomClothes(ped, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
    end
    NativeUpdatePedVariation(ped)
end

function RemoveAllClothesExceptEssentials(ped)
    ped = ped or PlayerPedId()
    Runtime.IsPedReadyToRender(ped)
    local equipped = GetCategoriesEquiped(ped)
    local essentialHashes = {}

    for _, essential in ipairs(ClothingConfig.EssentialsCategories or {}) do
        essentialHashes[Runtime.GetHashFromString(essential)] = true
    end

    -- Remove the categories that are actually equipped.  The previous code
    -- walked a static category list and never committed the MetaPed change,
    -- so F2 displayed a success notification while the clothes stayed on.
    for category in pairs(equipped) do
        if category and category ~= 0 and not essentialHashes[category] then
            Citizen.InvokeNative(0xD710A5007C2AC539, ped, category, 0)
        end
    end

    NativeUpdatePedVariation(ped)
    Wait(0)

    -- Keep the canonical MP body and its original skin colour visible after
    -- shirts, pants and the other wearable categories have been removed.
    ReapplyBaseSkin(ped)
    NativeUpdatePedVariation(ped)
    return true
end

-- Vérifie si une table contient une valeur spécifique
function Runtime.contains(table, value)
    for _, v in pairs(table) do
        if v == value then
            return true
        end
    end
    return false
end

function Runtime.areTablesEqual(t1, t2)
    -- Vérifie si les deux références pointent vers la même table
    if t1 == t2 then return true end

    -- Vérifie si les deux objets sont des tables
    if type(t1) ~= "table" or type(t2) ~= "table" then return false end

    -- Vérifie que toutes les clés et valeurs de t1 sont dans t2
    for key, value in pairs(t1) do
        if type(value) == "table" then
            -- Appel récursif pour les sous-tables
            if not Runtime.areTablesEqual(value, t2[key]) then
                return false
            end
        else
            -- Comparaison des valeurs simples
            if value ~= t2[key] then
                return false
            end
        end
    end

    -- Vérifie que t2 n'a pas de clés supplémentaires
    for key in pairs(t2) do
        if t1[key] == nil then
            return false
        end
    end

    return true
end

-- Weapon clothing has explicit parent/child relationships. Applying these categories
-- through an unordered pairs() loop can leave a holster bound to the previous gun belt
-- or force Red Dead to resolve the torso mesh while only half of the weapon outfit exists.
local WeaponClothingCategories = {
    gunbelts = true,
    gunbelt_accs = true,
    holsters_right = true,
    holsters_left = true,
    holsters_crossdraw = true,
    holsters_center = true,
    holsters_knife = true,
    ammo_pistols = true,
    loadouts = true,
    holsters_quivers = true,
}

local WeaponBeltDependentCategories = {
    gunbelt_accs = true,
    holsters_right = true,
    holsters_left = true,
    holsters_crossdraw = true,
    holsters_center = true,
    holsters_knife = true,
    ammo_pistols = true,
}

local WeaponClothingApplyOrder = {
    'gunbelts',
    'gunbelt_accs',
    'holsters_right',
    'holsters_left',
    'holsters_crossdraw',
    'holsters_center',
    'holsters_knife',
    'ammo_pistols',
    'loadouts',
    'holsters_quivers',
}

-- Full MetaPed layering order. Weapon clothing is deliberately last so shirts, coats,
-- pants and normal accessories are already present before holsters/loadouts are resolved.
local ClothingApplyOrder = {
    -- Head
    'hats', 'headwear', 'eyewear', 'face_props', 'masks', 'masks_large',
    'hat_accessories', 'hair_accessories',

    -- Base upper/lower garments
    'chemises', 'corsets', 'unionsuits_full', 'unionsuit_legs',
    'shirts_full', 'lduvmjua_0x2b388a05', 'nbtudvja_0x53b67599',
    'pants', 'skirts', 'dresses', 'knickers', 'stockings',
    'overalls_modular_uppers', 'overalls_modular_lowers', 'overalls_full',
    'shirts_full_overpants',

    -- Normal layered clothing
    'vests', 'suspenders', 'coats', 'coats_closed', 'coats_heavy',
    'cloaks', 'capes', 'shawls', 'ponchos', 'outfits',

    -- Feet / leg overlays
    'boots', 'boot_accessories', 'spats', 'chaps',

    -- Neck / hands / general accessories
    'neckerchiefs', 'neckwear', 'neckties', 'gloves', 'gauntlets',
    'wrist_bindings', 'ankle_bindings',
    'belts', 'belt_buckles', 'pants_accessories', 'coat_accessories',
    'vest_accessories', 'aprons', 'satchels', 'satchel_straps',
    'accessories', 'badges', 'armor',
    'jewelry_necklaces', 'jewelry_bracelets', 'jewelry_rings',
    'jewelry_rings_left', 'jewelry_rings_right', 'jewelry_earrings',
}

Runtime.IsWeaponClothingCategory = function(category)
    return WeaponClothingCategories[tostring(category or '')] == true
end

local function RemoveMetaPedCategoryDeferred(ped, category)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return end
    local hash = type(category) == 'number' and category or joaat(tostring(category))
    if hash and hash ~= 0 then
        Citizen.InvokeNative(0xD710A5007C2AC539, ped, hash, 0)
    end
end

local function ResolveCachedClothingVariant(gender, category, data)
    if type(data) ~= 'table' then return nil end
    local model = tonumber(data.model) or 0
    if model <= 0 then return nil end
    if not ClothingAssets[gender] or not ClothingAssets[gender][category] then return nil end
    local asset = ClothingAssets[gender][category][model]
    if type(asset) ~= 'table' then return nil end
    if not IsClothingAssetAllowed(gender, category, model) then return nil end

    local texture = data.texture
    local variantIndex
    if type(texture) == 'table' then
        variantIndex = tonumber(texture.palette or texture.model)
    else
        variantIndex = tonumber(texture)
    end
    if not variantIndex or variantIndex <= 0 or not IsClothingVariantAllowed(gender, category, model, variantIndex) then
        variantIndex = GetFirstAllowedClothingVariantIndex(gender, category, model) or 1
    end

    if asset.drawable then
        local variant = asset.variants and (asset.variants[variantIndex] or asset.variants[1])
        if not variant then return nil end
        local tint = variant.tint or {}
        return {
            custom = true,
            drawable = asset.drawable,
            albedo = variant.albedo,
            normal = variant.normal,
            material = variant.material,
            palette = variant.palette,
            tint0 = type(texture) == 'table' and tonumber(texture.tint0) or tonumber(variant.tint0 or tint[1]) or 0,
            tint1 = type(texture) == 'table' and tonumber(texture.tint1) or tonumber(variant.tint1 or tint[2]) or 0,
            tint2 = type(texture) == 'table' and tonumber(texture.tint2) or tonumber(variant.tint2 or tint[3]) or 0,
        }
    end

    local variant = asset[variantIndex] or asset[1]
    if not variant or not variant.hash then return nil end
    return { custom = false, hash = tonumber(variant.hash) or variant.hash }
end

local function ApplyCachedClothingDeferred(ped, gender, category, data)
    local resolved = ResolveCachedClothingVariant(gender, category, data)
    if not resolved then return false end

    if resolved.custom then
        Runtime.SetMetaPedTag(ped, resolved.drawable, resolved.albedo, resolved.normal, resolved.material,
            resolved.palette, resolved.tint0, resolved.tint1, resolved.tint2)
    else
        Runtime.NativeSetPedComponentEnabledDeferred(ped, resolved.hash, true)
    end
    return true
end

local function CommitClothingBatch(ped)
    Runtime.RefreshMetaPedShopItems(ped)
    return NativeUpdatePedVariation(ped)
end

local weaponRepairGeneration = 0
local function RebuildWeaponClothing(ped)
    ped = ped or PlayerPedId()
    if not DoesEntityExist(ped) then return false end
    local gender = IsPedMale(ped) and 'male' or 'female'

    -- Clear only weapon-clothing tags; never touch actual weapon entities/inventory.
    for _, category in ipairs(WeaponClothingApplyOrder) do
        RemoveMetaPedCategoryDeferred(ped, category)
    end

    local gunbeltData = ClothesCache and ClothesCache.gunbelts
    local hasGunbelt = type(gunbeltData) == 'table'
        and (tonumber(gunbeltData.model) or 0) > 0
        and Equipped.gunbelts ~= false
        and IsClothingAssetAllowed(gender, 'gunbelts', gunbeltData.model)

    for _, category in ipairs(WeaponClothingApplyOrder) do
        local data = ClothesCache and ClothesCache[category]
        local canApply = type(data) == 'table' and (tonumber(data.model) or 0) > 0 and Equipped[category] ~= false
        if canApply and WeaponBeltDependentCategories[category] and not hasGunbelt then
            canApply = false
        end
        if canApply then
            ApplyCachedClothingDeferred(ped, gender, category, data)
        end
    end

    CommitClothingBatch(ped)
    return true
end

Runtime.QueueWeaponClothingRepair = function(ped)
    weaponRepairGeneration = weaponRepairGeneration + 1
    local generation = weaponRepairGeneration
    Citizen.CreateThread(function()
        Wait(35)
        if generation ~= weaponRepairGeneration then return end
        if ped and DoesEntityExist(ped) then
            RebuildWeaponClothing(ped)
        end
    end)
end

-- Integration point for inventory/admin/uniform scripts that alter weapon-clothing tags.
function Runtime.RepairWeaponClothing(ped)
    return RebuildWeaponClothing(ped or PlayerPedId())
end
exports('RepairWeaponClothing', Runtime.RepairWeaponClothing)
RegisterNetEvent('jrs_clothes:RepairWeaponClothing', function(ped)
    Runtime.RepairWeaponClothing(ped or PlayerPedId())
end)

function Runtime.ReequipAllClothes(ped)
    ped = ped or PlayerPedId()
    if not DoesEntityExist(ped) then return false end
    local gender = IsPedMale(ped) and 'male' or 'female'
    Runtime.IsPedReadyToRender(ped)

    -- Bodies are owned by the wearable/base-skin system and should never be re-added
    -- as normal shop clothing. They are already applied before this function runs.
    ClothesCache['bodies_upper'], ClothesCache['bodies_lower'] = nil, nil

    local applied = {}
    local gunbeltData = ClothesCache and ClothesCache.gunbelts
    local hasGunbelt = type(gunbeltData) == 'table'
        and (tonumber(gunbeltData.model) or 0) > 0
        and Equipped.gunbelts ~= false
        and IsClothingAssetAllowed(gender, 'gunbelts', gunbeltData.model)

    -- Deterministic base -> outerwear -> accessories -> weapon clothing order.
    for _, category in ipairs(ClothingApplyOrder) do
        local data = ClothesCache[category]
        if type(data) == 'table' and (tonumber(data.model) or 0) > 0 and Equipped[category] ~= false then
            local canApply = true
            if WeaponBeltDependentCategories[category] and not hasGunbelt then
                canApply = false
            end
            if canApply and ApplyCachedClothingDeferred(ped, gender, category, data) then
                applied[category] = true
                Equipped[category] = true
            end
        end
    end

    -- Preserve custom/dev categories that are not in the known list, but make their order
    -- stable and keep them before the final MetaPed commit.
    local extras = {}
    local essentials = {}
    for _, category in ipairs(ClothingConfig.EssentialsCategories or {}) do
        essentials[tostring(category)] = true
    end
    for category, data in pairs(ClothesCache) do
        if not applied[category]
            and not essentials[tostring(category)]
            and not Runtime.IsWeaponClothingCategory(category)
            and type(data) == 'table'
            and (tonumber(data.model) or 0) > 0 then
            extras[#extras + 1] = tostring(category)
        end
    end
    table.sort(extras)
    for _, category in ipairs(extras) do
        if ApplyCachedClothingDeferred(ped, gender, category, ClothesCache[category]) then
            Equipped[category] = true
        end
    end

    -- Weapon clothing is always the final layer, including when custom/dev categories exist.
    for _, category in ipairs(WeaponClothingApplyOrder) do
        local data = ClothesCache[category]
        local canApply = type(data) == 'table' and (tonumber(data.model) or 0) > 0 and Equipped[category] ~= false
        if canApply and WeaponBeltDependentCategories[category] and not hasGunbelt then
            canApply = false
        end
        if canApply and ApplyCachedClothingDeferred(ped, gender, category, data) then
            applied[category] = true
            Equipped[category] = true
        end
    end

    -- One refresh/update after the complete outfit prevents half-resolved gunbelt/holster
    -- states and keeps the surrounding shirt/vest/coat mesh intact.
    CommitClothingBatch(ped)
    return true
end

Equipped = Equipped or {}
Runtime.HiddenClothingCategories = Runtime.HiddenClothingCategories or {}

-- Guards jrs_clothes:clotheitem against itself. The handler below spawns a new
-- thread on every call and that thread yields several times (an async
-- server round-trip for wearable data, a couple of fixed Waits) between its
-- own RemoveAllClothesExceptEssentials reset and its ReequipAllClothes
-- reapply, all while mutating the shared ClothesCache/Equipped globals. Two
-- overlapping calls (a quick second equip, a reload firing mid-purchase, a
-- preview racing a real equip) used to both run through that reset/reapply
-- sequence concurrently - whichever thread's server round-trip resolved last
-- could reset the ped's clothing again right after the other thread had
-- already finished reapplying it, leaving the ped visibly undressed with no
-- later reapply ever coming ("clothes sometimes disappear"). Each call now
-- takes a generation ticket and checks it after every yield point; a call
-- that has been superseded by a newer one abandons itself instead of
-- finishing a stale reset/reapply.
Runtime.clotheitemGeneration = 0

-- A deadline (not a plain done/not-done flag) so a second resource that also
-- writes to this ped's clothing components (police duty uniforms, bathing,
-- mount/dismount outfits, etc.) has something to poll via IsClothingBusy()
-- before running its own reset - self-expires instead of ever getting stuck
-- reporting "busy" if some exit path failed to clear it. Generous on purpose:
-- covers the worst case (the ~1200ms wearable round-trip plus the preview's
-- extra Waits) with margin, since under-reporting busy is what causes the
-- actual collision, not over-reporting it for an extra few hundred ms.
clotheitemBusyUntil = 0
exports('IsClothingBusy', function()
    return GetGameTimer() < clotheitemBusyUntil
end)

local function normalizeHiddenCategories(hiddenCategories)
    local normalized = {}
    if type(hiddenCategories) ~= "table" then return normalized end

    for category, hidden in pairs(hiddenCategories) do
        local catName = tostring(category or "")
        if hidden == true and catName ~= "" then
            normalized[catName] = true
        end
    end
    return normalized
end

function SetHiddenClothingCategories(hiddenCategories)
    Runtime.HiddenClothingCategories = normalizeHiddenCategories(hiddenCategories)
end

local function clothingCategoryData(category)
    local data = type(ClothesCache) == "table" and ClothesCache[category] or nil
    if type(data) == "table" and (tonumber(data.model) or 0) > 0 then return data end

    -- Fallback: If not in cache, check if ped is actively wearing this category
    local ped = PlayerPedId()
    if DoesEntityExist(ped) then
        local catHash = joaat(tostring(category))
        local componentIndex = Runtime.GetComponentIndexByCategory(ped, catHash)
        if componentIndex and componentIndex >= 0 then
            local captured = type(CaptureCurrentJRSClothes) == "function" and CaptureCurrentJRSClothes(ped) or nil
            if type(captured) == "table" and captured[category] then
                ClothesCache = ClothesCache or {}
                ClothesCache[category] = captured[category]
                Equipped[category] = true
                return captured[category]
            end
        end
    end
    return nil
end

local function isClothingCategoryVisible(category)
    local data = clothingCategoryData(category)
    if not data then return false end
    if Runtime.HiddenClothingCategories and Runtime.HiddenClothingCategories[category] == true then return false end
    return Equipped[category] ~= false
end

RegisterNetEvent('jrs_clothes:clotheitem')
AddEventHandler('jrs_clothes:clotheitem', function(ClothesComponents, outfitid, target, charid, previewOnly, restoreOnly)
    Runtime.clotheitemGeneration = Runtime.clotheitemGeneration + 1
    local myGeneration = Runtime.clotheitemGeneration
    clotheitemBusyUntil = GetGameTimer() + 2500
    Citizen.CreateThread(function()
        -- Skip player appearance changes while the character appearance state is paused.
        local isPreview = previewOnly == true

        -- ── SAFETY: Never strip the player ped if no valid clothing data arrived ──
        -- If ClothesComponents is nil/empty/not-a-table, applying it would leave the
        -- ped naked with no clothes to put back.  Bail out entirely instead.
        local hasValidClothes = false
        if type(ClothesComponents) == 'table' then
            for _, v in pairs(ClothesComponents) do
                if type(v) == 'table' and (tonumber(v.model) or 0) > 0 then
                    hasValidClothes = true
                    break
                end
            end
        end
        if not hasValidClothes and not target then
            -- Nothing useful to apply – do NOT strip the player.
            if myGeneration == Runtime.clotheitemGeneration then clotheitemBusyUntil = 0 end
            return
        end

        if not target then OutfitPreviewActive = isPreview end
        if not target and not isPreview and LocalPlayer and LocalPlayer.state and LocalPlayer.state.jrs_appearance_paused then
            if myGeneration == Runtime.clotheitemGeneration then clotheitemBusyUntil = 0 end
            return
        end
        local _Target = target or PlayerPedId()
        if not target then
            -- A whole-outfit apply (save, close, equip, preview) supersedes any
            -- editor change still queued, and must not start while one is
            -- mid-commit - that job would then write into the NEW ClothesCache
            -- and re-dress the ped after this reset.
            CancelClothingEdits()
            Runtime.WaitClothingEditsIdle(3000)
            if myGeneration ~= Runtime.clotheitemGeneration then return end
            -- restoreOnly (shop close) re-applies what is already saved: the
            -- end of this handler reloads the barber overlay and expressions,
            -- outfitchanged would do both a second time.
            if restoreOnly ~= true then TriggerEvent("jrs_clothes:outfitchanged") end
        end
        local buggedCategories = isPreview and {} or Runtime.GetBuggedCategories(_Target)
        local gender
        if IsPedMale(_Target) then gender = "male" else gender = "female" end
        local tracksPlayerClothes = not target
        ClothesCache = type(ClothesComponents) == "table" and ClothesComponents or {}
        if tracksPlayerClothes then Equipped = {} end

        -- Keep saved outfit data intact so the config switch is reversible. Blocked law
        -- pieces stay in storage but are never applied, exposed, or marked equipped.
        for k, v in pairs(ClothesCache) do
            if v.texture then
                if type(v.texture) == "table" then
                    if v.texture.model ~= nil then
                        v.texture.palette = v.texture.model
                        v.texture.model = nil
                    end
                end
            end
            if tracksPlayerClothes and type(v) == "table" and (tonumber(v.model) or 0) > 0 then
                Equipped[k] = IsClothingAssetAllowed(gender, k, v.model) == true
            end
        end
        for k, v in pairs(ClothingAssets[gender]) do
            if ClothesCache[k] == nil then
                ClothesCache[k] = {}
                ClothesCache[k].model = 0
                ClothesCache[k].texture = 0
            end
        end
        if not target and not isPreview then
            -- restoreOnly data was just read from the DB - writing it back is a no-op.
            if restoreOnly ~= true then
                TriggerServerEvent("jrs_clothes:updateclothes", ClothesCache, outfitid)
            end
            OldClothesCache = deepcopy(ClothesCache)
        end
        RemoveAllClothesExceptEssentials(_Target)

        -- Body/wearable state must be restored before outer clothing. Applying a new body
        -- after gun belts/holsters forces Red Dead to rebuild the torso and can visibly
        -- deform weapon clothing and the shirt/vest around it.
        local wearableReplyReceived = false
        local wearableData = nil
        Callback.triggerServer('jrs_clothing:GetWearable', function(datatable)
            if wearableReplyReceived then return end
            wearableReplyReceived = true
            wearableData = datatable
        end, outfitid, charid)

        local wearableDeadline = GetGameTimer() + 1200
        while not wearableReplyReceived and GetGameTimer() < wearableDeadline do
            Wait(0)
        end
        -- A newer clotheitem call arrived while this one was waiting on the
        -- server. That newer call already reset the ped and is about to (or
        -- already did) reapply its own outfit against the current
        -- ClothesCache/Equipped - reapplying THIS call's now-stale data on
        -- top would either fight it or leave the ped mid-reset with nothing
        -- reapplied after. Stop here instead.
        if myGeneration ~= Runtime.clotheitemGeneration then return end

        if type(wearableData) == 'table' and next(wearableData) ~= nil then
            TriggerEvent("jrs_clothes:applyWearable", wearableData, _Target)
            WearableCache = wearableData
        else
            if tracksPlayerClothes then WearableCache = {} end
            ReapplyBaseSkin(_Target)
        end

        -- Smart body fit (smart_body.lua): pick the body this outfit's garments
        -- were made for, before the outer clothing goes on (see note above).
        if tracksPlayerClothes and SmartBodyOnOutfitLoad then
            SmartBodyOnOutfitLoad(_Target)
            if myGeneration ~= Runtime.clotheitemGeneration then return end
        end

        Runtime.ReequipAllClothes(_Target)
        if isPreview then
            -- The fitting-room camera/idle task can make RedM discard the first
            -- MetaPed commit. A second deferred commit makes the preview visible.
            Wait(120)
            if myGeneration ~= Runtime.clotheitemGeneration then return end
            Runtime.ReequipAllClothes(_Target)
        end
        Wait(80)
        if myGeneration ~= Runtime.clotheitemGeneration then return end
        for k, v in pairs(buggedCategories) do
            local drawable = tonumber(v.drawable)
            if drawable and drawable ~= 0 then
                local albedo = tonumber(v.albedo) or 0
                local normal = tonumber(v.normal) or 0
                local material = tonumber(v.material) or 0
                local palette = tonumber(v.palette) or 0
                if k == `hair` or k == `hair_bonnet` or k == `beard`
                    or k == `beards_chin` or k == `beards_chops`
                    or k == `beards_mustache` or k == `beards_complete` then
                    if palette == 0 or palette == 1 then
                        palette = `metaped_tint_hair`
                    end
                end
                local tint0 = tonumber(v.tint0) or 0
                local tint1 = tonumber(v.tint1) or 0
                local tint2 = tonumber(v.tint2) or 0
                UpdateCustomClothes(_Target, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
            end
        end
        Runtime.ReapplyExpressions(_Target)
        if tracksPlayerClothes and Runtime.ApplyHiddenClothingCategories then
            Runtime.ApplyHiddenClothingCategories()
        end
        if tracksPlayerClothes then
            TriggerEvent('jrs_clothes:OnInventoryStateChanged')
            CreateThread(function()
                Wait(200)
                TriggerEvent('jrs_barber:loadbarberoverlay')
            end)
        end
        if myGeneration == Runtime.clotheitemGeneration then
            clotheitemBusyUntil = GetGameTimer() + 100
            -- The ped now shows the saved outfit again.
            if restoreOnly == true and not target then ClothingSessionDirty = false end
        end
    end)
end)

-- Wearable data exists in two database formats: newer rows store a texture
-- table, while older rows can store the palette as a number. Read both before
-- ChangeSkin mutates the cache entry.
local function GetWearableTexturePalette(wearable)
    if type(wearable) ~= "table" then
        return nil
    end

    local texture = wearable.texture
    local palette

    if type(texture) == "table" then
        palette = tonumber(texture.palette or texture.model)
    else
        palette = tonumber(texture)
    end

    if palette and palette > 0 then
        return palette
    end

    return nil
end

RegisterNetEvent("jrs_clothes:itemclothes", function(cat, model, texture)
    local ped = PlayerPedId()
    local gender
    if IsPedMale(ped) then gender = "male" else gender = "female" end
    model = tonumber(model) or 0
    if model > 0 and not IsClothingAssetAllowed(gender, cat, model) then
        Equipped[cat] = false
        return
    end
    if Equipped[cat] == nil then Equipped[cat] = true end
    if Equipped[cat] then
        if cat == "cloaks" or cat == "ponchos" or cat == "capes" then
            local categories = { "cloaks", "ponchos", "capes" }
            for k, v in pairs(categories) do
                Citizen.InvokeNative(0xD710A5007C2AC539, ped, GetHashKey(v), 0)
            end
            NativeUpdatePedVariation(ped)
        elseif cat == "beard" then
            Citizen.InvokeNative(0xD710A5007C2AC539, ped, 0xF8016BCA, 0)
            NativeUpdatePedVariation(ped)
        elseif cat == "hair" then
            Citizen.InvokeNative(0xD710A5007C2AC539, ped, 0x864B03AE, 0)
            NativeUpdatePedVariation(ped)
        else
            local categoryHash = type(cat) == "number" and cat or GetHashKey(tostring(cat))
            Citizen.InvokeNative(0xD710A5007C2AC539, ped, categoryHash, 0)
            NativeUpdatePedVariation(ped)
        end
        Equipped[cat] = false
        if baseskin then
            local equipped = GetCategoriesEquiped(ped)
            local palette, tint0, tint1, tint2
            if equipped[`heads`] then
                local index = equipped[`heads`].index
                palette, tint0, tint1, tint2 = GetMetaPedAssetTint(ped, index)
            end

            if cat == "shirts_full" then
                local upperModel = WearableCache["bodies_upper"] and tonumber(WearableCache["bodies_upper"].model)
                if upperModel == 0 then
                    Citizen.InvokeNative(0xD710A5007C2AC539, ped, 0x0B3966C9, 0)
                else
                    if not equipped[`bodies_upper`] and baseskin["bodies_upper"] then
                        NativeSetPedComponentEnabled(ped, baseskin["bodies_upper"], false, true)
                        equipped = GetCategoriesEquiped(ped)
                    end
                    -- skin tone read off the player's own MP body (see
                    -- SmartBodySkinAlbedo), never a stale value from another body/character.
                    local skinAlbedo = Runtime.TrustedSkinAlbedo(ped, "bodies_upper")
                    equipped = GetCategoriesEquiped(ped)
                    if equipped[`bodies_upper`] then
                        local index = equipped[`bodies_upper`].index
                        local drawable, albedo, normal, material = GetMetaPedAssetGuids(ped, index)
                        albedo = skinAlbedo or albedo
                        UpdateCustomClothes(ped, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
                    end
                end
            end
            if cat == "pants" then
                local lowerModel = WearableCache["bodies_lower"] and tonumber(WearableCache["bodies_lower"].model)
                if lowerModel == 0 then
                    Citizen.InvokeNative(0xD710A5007C2AC539, ped, 0x823687F5, 0)
                else
                    if not equipped[`bodies_lower`] and baseskin["bodies_lower"] then
                        NativeSetPedComponentEnabled(ped, baseskin["bodies_lower"], false, true)
                        equipped = GetCategoriesEquiped(ped)
                    end
                    -- skin tone read off the player's own MP body (see
                    -- SmartBodySkinAlbedo), never a stale value from another body/character.
                    local skinAlbedo = Runtime.TrustedSkinAlbedo(ped, "bodies_lower")
                    equipped = GetCategoriesEquiped(ped)
                    if equipped[`bodies_lower`] then
                        local index = equipped[`bodies_lower`].index
                        local drawable, albedo, normal, material = GetMetaPedAssetGuids(ped, index)
                        albedo = skinAlbedo or albedo
                        UpdateCustomClothes(ped, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
                    end
                end
            end
        end
    else
        if model > 0 then
            -- Vérifier que l'item existe
            if not ClothingAssets[gender] or not ClothingAssets[gender][cat] or not ClothingAssets[gender][cat][model] then
                Equipped[cat] = true
                return
            end
            if ClothingAssets[gender][cat][model].drawable then
                local drawable = ClothingAssets[gender][cat][model].drawable
                local varIdx = 1
                if type(texture) == "table" then
                    varIdx = tonumber(texture.palette or texture.model) or 1
                else
                    varIdx = tonumber(texture) or 1
                end
                if varIdx < 1 then varIdx = 1 end

                -- Vérifier que les variants existent
                if not ClothingAssets[gender][cat][model].variants or not ClothingAssets[gender][cat][model].variants[varIdx] then
                    Equipped[cat] = true
                    return
                end
                if not IsClothingVariantAllowed(gender, cat, model, varIdx) then
                    Equipped[cat] = false
                    return
                end
                local albedo = ClothingAssets[gender][cat][model].variants[varIdx].albedo
                local normal = ClothingAssets[gender][cat][model].variants[varIdx].normal
                local material = ClothingAssets[gender][cat][model].variants[varIdx].material
                local palette = ClothingAssets[gender][cat][model].variants[varIdx].palette
                local variantTint = ClothingAssets[gender][cat][model].variants[varIdx].tint or {}
                local tint0 = type(texture) == "table" and (texture.tint0 or variantTint[1]) or variantTint[1] or 0
                local tint1 = type(texture) == "table" and (texture.tint1 or variantTint[2]) or variantTint[2] or 0
                local tint2 = type(texture) == "table" and (texture.tint2 or variantTint[3]) or variantTint[3] or 0
                UpdateCustomClothes(ped, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
                NativeUpdatePedVariation(PlayerPedId())
            else
                if type(texture) == "table" then
                    if not IsClothingVariantAllowed(gender, cat, model, texture.palette) then
                        Equipped[cat] = false
                        return
                    end
                    NativeSetPedComponentEnabled(ped, ClothingAssets[gender][cat][model][texture.palette].hash, false,
                        true,
                        true)
                    NativeUpdatePedVariation(PlayerPedId())
                    local catHash = ClothingAssets[gender][cat][model][1]['category_hash_dec_signed']
                    local componentDeadline = GetGameTimer() + 1500
                    local componentIndex = Runtime.GetComponentIndexByCategory(ped, catHash)
                    while componentIndex == -1 and GetGameTimer() < componentDeadline do
                        Wait(0)
                        componentIndex = Runtime.GetComponentIndexByCategory(ped, catHash)
                    end
                    if componentIndex ~= -1 then
                        local drawable, albedo, normal, material = GetMetaPedAssetGuids(ped, componentIndex)
                        local palette = GetMetaPedAssetTint(ped, componentIndex)
                        local tint0 = texture.tint0
                        local tint1 = texture.tint1
                        local tint2 = texture.tint2
                        UpdateCustomClothes(ped, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
                    end
                else
                    if texture ~= nil then
                        if not IsClothingVariantAllowed(gender, cat, model, texture) then
                            Equipped[cat] = false
                            return
                        end
                        NativeSetPedComponentEnabled(ped, ClothingAssets[gender][cat][model][texture].hash, false, true,
                            true)
                    end
                end
            end
        else
        end
        if cat == "pants" then
            local gender = "female"
            if IsPedMale(PlayerPedId()) then gender = "male" end
            local category = "bodies_lower"
            local wearable = WearableCache[category]
            local wearableModel = type(wearable) == "table" and tonumber(wearable.model) or nil
            -- WearableCache already stores the combined value (states + asset
            -- index, see ChangeSkin/applyWearable); adding the state count again
            -- put on a body 6 slots off, or an NPC body over the base one.
            if wearableModel and wearableModel > #WearableStates[gender][category] then
                local bodyModel = wearableModel
                local texturePalette = GetWearableTexturePalette(wearable)
                ChangeSkin(category, bodyModel)
                if texturePalette then
                    ChangeSkin(category, bodyModel, "variants", texturePalette)
                end
            elseif wearableModel and wearableModel == 0 then
                Citizen.InvokeNative(0xD710A5007C2AC539, PlayerPedId(), 0x823687F5, 0)
                NativeUpdatePedVariation(PlayerPedId())
            end
        end

        if cat == "shirts_full" then
            local gender = "female"
            if IsPedMale(PlayerPedId()) then gender = "male" end
            local category = "bodies_upper"
            local wearable = WearableCache[category]
            local wearableModel = type(wearable) == "table" and tonumber(wearable.model) or nil
            -- WearableCache already stores the combined value (states + asset
            -- index, see ChangeSkin/applyWearable); adding the state count again
            -- put on a body 6 slots off, or an NPC body over the base one.
            if wearableModel and wearableModel > #WearableStates[gender][category] then
                local bodyModel = wearableModel
                local texturePalette = GetWearableTexturePalette(wearable)
                ChangeSkin(category, bodyModel)
                if texturePalette then
                    ChangeSkin(category, bodyModel, "variants", texturePalette)
                end
            elseif wearableModel and wearableModel == 0 then
                Citizen.InvokeNative(0xD710A5007C2AC539, PlayerPedId(), 0x0B3966C9, 0)
                NativeUpdatePedVariation(PlayerPedId())
            end
        end
        Runtime.NativeFixMeshIssues(PlayerPedId(), GetHashKey(cat))
        Equipped[cat] = true
    end

    -- Putting on / taking off a shirt, coat or pants from the inventory refits
    -- the body too (taken-off garments are skipped via Equipped).
    if SmartBodyAfterGarmentChange then
        SmartBodyAfterGarmentChange(cat)
    end

    if Runtime.IsWeaponClothingCategory(cat) then
        Runtime.QueueWeaponClothingRepair(ped)
    end

    -- Trigger bandana status event if mask category was toggled
    if cat == "masks" or cat == "masks_large" then
        local hasBandana = Runtime.IsBandanaEquipped()
        TriggerEvent('jrs_clothes:ToggleBandana', hasBandana)
    end

    -- Trigger clothing changed event for temperature/metabolism scripts
    TriggerEvent('jrs_clothes:OnClothingChanged', cat, Equipped[cat])
    TriggerEvent('jrs_clothes:OnInventoryStateChanged')
end)

function Runtime.ApplyHiddenClothingCategories()
    for category, hidden in pairs(Runtime.HiddenClothingCategories or {}) do
        local data = clothingCategoryData(category)
        if hidden == true and data and Equipped[category] ~= false then
            TriggerEvent("jrs_clothes:itemclothes", category, data.model, data.texture)
        end
    end
end

local function normalizeInventoryCategories(categories)
    if type(categories) == "string" then categories = { categories } end
    local normalized, seen = {}, {}
    if type(categories) ~= "table" then return normalized end

    for _, value in ipairs(categories) do
        local category = tostring(value or "")
        if category ~= "" and not seen[category] then
            seen[category] = true
            normalized[#normalized + 1] = category
        end
    end
    return normalized
end

local function getInventoryCategoryGroupState(categories)
    local available, visible = 0, 0
    for _, category in ipairs(normalizeInventoryCategories(categories)) do
        if clothingCategoryData(category) then
            available = available + 1
            if isClothingCategoryVisible(category) then visible = visible + 1 end
        end
    end
    return {
        available = available > 0,
        equipped = visible > 0,
        availableCount = available,
        equippedCount = visible,
    }
end

function Runtime.GetInventoryClothingState(slotDefinitions)
    local result = {}
    if type(slotDefinitions) ~= "table" then return result end

    for _, slot in ipairs(slotDefinitions) do
        if type(slot) == "table" and slot.key then
            if slot.action == "wardrobe" then
                result[tostring(slot.key)] = { available = true, equipped = false, action = "wardrobe" }
            else
                result[tostring(slot.key)] = getInventoryCategoryGroupState(slot.categories)
            end
        end
    end
    return result
end

function Runtime.ToggleInventoryClothing(categories)
    local ped = PlayerPedId()
    local gender = IsPedMale(ped) and 'male' or 'female'
    local normalized = normalizeInventoryCategories(categories)
    local state = getInventoryCategoryGroupState(normalized)
    if not state.available then return false, "not_owned", state end

    local shouldEquip = not state.equipped
    local changedAny = false
    local needsWeaponClothingRepair = false

    for _, category in ipairs(normalized) do
        local data = clothingCategoryData(category)
        if data then
            if shouldEquip then
                Runtime.HiddenClothingCategories[category] = nil
                Equipped[category] = true
                if ApplyCachedClothingDeferred(ped, gender, category, data) then
                    changedAny = true
                end
            else
                Runtime.HiddenClothingCategories[category] = true
                Equipped[category] = false
                RemoveMetaPedCategoryDeferred(ped, category)
                changedAny = true
            end
            if Runtime.IsWeaponClothingCategory and Runtime.IsWeaponClothingCategory(category) then
                needsWeaponClothingRepair = true
            end
            if category == "masks" or category == "masks_large" then
                local hasBandana = type(Runtime.IsBandanaEquipped) == "function" and Runtime.IsBandanaEquipped() or false
                TriggerEvent('jrs_clothes:ToggleBandana', hasBandana)
            end
            TriggerEvent('jrs_clothes:OnClothingChanged', category, Equipped[category])
        end
    end

    if changedAny then
        CommitClothingBatch(ped)
        if type(Runtime.NativeFixMeshIssues) == "function" then
            Runtime.NativeFixMeshIssues(ped, 0)
        end
    end
    if needsWeaponClothingRepair and type(Runtime.QueueWeaponClothingRepair) == "function" then
        Runtime.QueueWeaponClothingRepair(ped)
    end

    TriggerServerEvent('jrs_clothing:saveHiddenCategories', Runtime.HiddenClothingCategories)
    local updatedState = getInventoryCategoryGroupState(normalized)
    TriggerEvent('jrs_clothes:OnInventoryStateChanged')
    return true, shouldEquip and "equipped" or "unequipped", updatedState
end

exports('GetInventoryClothingState', Runtime.GetInventoryClothingState)
exports('ToggleInventoryClothing', Runtime.ToggleInventoryClothing)


WearableCache = {}
OldWearableCache = nil
RegisterNetEvent("jrs_clothes:applyWearable", function(data, target)
    local ped = target or PlayerPedId()
    WearableCache = {}
    for category, value in pairs(data) do
        WearableCache[category] = value
        ClothesCache[category] = WearableCache[category]
        if category == "bodies_upper" or category == "bodies_lower" then
            local wearable = WearableCache[category]
            local model = type(wearable) == "table" and tonumber(wearable.model) or nil
            if model and model > 0 then
                local texturePalette = GetWearableTexturePalette(wearable)
                if texturePalette then
                    ChangeSkin(category, model, "variants", texturePalette, ped)
                else
                    ChangeSkin(category, model, nil, nil, ped)
                end
            elseif model and model == 0 then
                local catHash = (category == "bodies_upper" and 0x0B3966C9 or 0x823687F5)
                Citizen.InvokeNative(0xD710A5007C2AC539, ped, catHash, 0)
                NativeUpdatePedVariation(ped)
            end
        else
            if type(value) == "table" then
                if (tonumber(value.model) or 0) > 0 then
                    ChangeWearable(category, value, ped)
                end
            else
                if (tonumber(value) or 0) > 0 then
                    ChangeWearable(category, value, ped)
                end
            end
        end
    end
end)

----- DEV EVENTS ----

RegisterNetEvent("jrs_clothes:ApplyClothesToCharid", function(charid, ped)
    Callback.triggerServer('jrs_clothing:GetCurrentClothesCharid', function(datatable, id)
        if IsPedMale(ped) then SelectedGender = "male" else SelectedGender = "female" end
        if datatable then
            local loadclothes = false
            for k, v in pairs(datatable) do
                if type(v) == "table" and (tonumber(v.model) or 0) > 0 then
                    loadclothes = true
                    break
                end
            end
            if loadclothes then
                TriggerEvent("jrs_clothes:clotheitem", datatable, id, ped, charid)
            end
        end
    end, charid)
end)


RegisterNetEvent("jrs_clothes:Equip-UnequipCategory", function(category)
    TriggerEvent("jrs_clothes:itemclothes", category, ClothesCache[category].model, ClothesCache[category].texture)
end)

---Returns a table of currently equipped clothing categories
---@return table categories Table containing equipped clothing categories and their data
function Runtime.GetEquippedCategories()
    local equippedCategories = {}

    local ped = PlayerPedId()
    local gender = IsPedMale(ped) and "male" or "female"
    for category, data in pairs(ClothesCache) do
        local modelNum = tonumber(type(data) == "table" and data.model or nil) or 0
        if modelNum > 0 and IsClothingAssetAllowed(gender, category, modelNum) then
            equippedCategories[category] = {
                model = data.model,
                texture = data.texture
            }
        end
    end

    return equippedCategories
end

exports('GetEquippedCategories', Runtime.GetEquippedCategories)

-- Always enter the wardrobe as a normal shop. SingleItemMode is only meant to
-- last for one visit to the single-item shop; a purchase that fails leaves it
-- set, and without this reset the next ordinary visit would silently show only
-- the single-item categories.
RegisterNetEvent("jrs_clothes:OpenClothingMenu", function()
    SingleItemMode = false
    OpenOutfitListMenu(true)
end)

RegisterNetEvent("jrs_clothing:OpenClothingMenu", function()
    TriggerEvent("jrs_clothes:OpenClothingMenu")
end)

RegisterNetEvent("jrs_clothing:open", function()
    SingleItemMode = false
    OpenOutfitListMenu(true)
end)

WardrobeMode = false
RegisterNetEvent("jrs_clothes:OpenWardrobe", function()
    WardrobeMode = true
    SingleItemMode = false
    OpenOutfitListMenu(true)
end)

RegisterNetEvent("jrs_clothes:openWardrobe", function()
    TriggerEvent("jrs_clothes:OpenWardrobe")
end)

RegisterNetEvent("jrs_clothing:OpenWardrobe", function()
    TriggerEvent("jrs_clothes:OpenWardrobe")
end)

RegisterNetEvent("jrs_clothing:openWardrobe", function()
    TriggerEvent("jrs_clothes:OpenWardrobe")
end)


-- jrs_character fires Loadupperbody/Loadlowerbody (the MP body for the
-- chosen skin tone) and then LoadBasSkin while that MP body is on the ped.
-- before, Load*body set the hash first, so LoadBasSkin's
-- "only if not set" never refreshed the albedo - a character switch kept the
-- previous character's skin tone on every NPC body. Now a new body hash drops
-- the old albedo, and LoadBasSkin re-reads it whenever the MP body is on.
local function setBaseBody(bodyCat, comp)
    if type(baseskin) ~= "table" then baseskin = {} end
    if not SameComponentHash(baseskin[bodyCat], comp) then
        baseskin[bodyCat .. "_albedo"] = nil
        baseskin[bodyCat .. "_albedo_src"] = nil
    end
    baseskin[bodyCat] = comp
end

RegisterNetEvent("jrs_clothes:LoadBasSkin", function()
    if type(baseskin) ~= "table" then
        baseskin = {}
    end
    local ped = PlayerPedId()
    local equipped = GetCategoriesEquiped(ped)
    for _, bodyCat in ipairs({ "bodies_upper", "bodies_lower" }) do
        local cur = GetComponentEquiped(ped, bodyCat)
        if not baseskin[bodyCat] or baseskin[bodyCat] == 0 then
            setBaseBody(bodyCat, cur)
        end
        local slot = bodyCat == "bodies_upper" and equipped[`bodies_upper`] or equipped[`bodies_lower`]
        if slot and SameComponentHash(cur, baseskin[bodyCat]) then
            local _, albedo = GetMetaPedAssetGuids(ped, slot.index)
            if albedo and albedo ~= 0 then
                baseskin[bodyCat .. "_albedo"] = albedo
                baseskin[bodyCat .. "_albedo_src"] = cur
            end
        end
    end
end)

RegisterNetEvent("jrs_clothes:Loadlowerbody", function(comp)
    setBaseBody("bodies_lower", comp)
end)

RegisterNetEvent("jrs_clothes:Loadupperbody", function(comp)
    setBaseBody("bodies_upper", comp)
end)

Citizen.CreateThread(function()
    while true do
        Wait(2000)
        if CreatorLight == false then
            if lamp or lamp2 then
                DeleteObject(lamp)
                DeleteObject(lamp2)
                lamp = nil
                lamp2 = nil
            end
        end
    end
end)

---Equips multiple clothing items at once with support for model, texture (palette), and tint values
---@param clothesData table Table containing clothing categories with model, texture, and optional tint values
---Example: { ["hats"] = {model = 1, texture = 0, tint0 = 0, tint1 = 0, tint2 = 0}, ["shirts_full"] = {model = 5, texture = 2} }
---@param ped number Optional ped entity to apply clothes to (defaults to PlayerPedId())
function Runtime.EquipMultipleClothes(clothesData, ped)
    if type(clothesData) ~= 'table' then return false end
    ped = ped or PlayerPedId()
    if not DoesEntityExist(ped) then return false end
    local gender = IsPedMale(ped) and 'male' or 'female'
    local changedCategories = {}

    -- Normalize and cache first. Do not partially apply items while iterating a Lua pairs()
    -- table: that produces nondeterministic MetaPed layering and is especially visible with
    -- gun belts/holsters/loadouts.
    for category, data in pairs(clothesData) do
        if type(data) == 'table' then
            local model = tonumber(data.model) or 0
            if model <= 0 then
                ClothesCache[category] = { model = 0, texture = 0 }
                Equipped[category] = false
                changedCategories[#changedCategories + 1] = category
                goto continue_multi
            end

            local assets = ClothingAssets and ClothingAssets[gender] and ClothingAssets[gender][category]
            local asset = assets and assets[model]
            if not asset or not IsClothingAssetAllowed(gender, category, model) then
                goto continue_multi
            end

            local texture = data.texture
            local textureIndex
            if type(texture) == 'table' then
                textureIndex = tonumber(texture.palette or texture.model)
            else
                textureIndex = tonumber(texture)
            end
            textureIndex = textureIndex or GetFirstAllowedClothingVariantIndex(gender, category, model)
            if not textureIndex or not IsClothingVariantAllowed(gender, category, model, textureIndex) then
                goto continue_multi
            end

            local cacheTexture
            if asset.drawable then
                local variant = asset.variants and asset.variants[textureIndex]
                if not variant then goto continue_multi end
                local variantTint = variant.tint or {}
                cacheTexture = {
                    palette = textureIndex,
                    tint0 = tonumber(data.tint0) or (type(texture) == 'table' and tonumber(texture.tint0)) or tonumber(variant.tint0 or variantTint[1]) or 0,
                    tint1 = tonumber(data.tint1) or (type(texture) == 'table' and tonumber(texture.tint1)) or tonumber(variant.tint1 or variantTint[2]) or 0,
                    tint2 = tonumber(data.tint2) or (type(texture) == 'table' and tonumber(texture.tint2)) or tonumber(variant.tint2 or variantTint[3]) or 0,
                }
            else
                cacheTexture = textureIndex
            end

            ClothesCache[category] = { model = model, texture = cacheTexture }
            Equipped[category] = true
            changedCategories[#changedCategories + 1] = category
        end
        ::continue_multi::
    end

    -- Remove only the changed tags, then rebuild the whole cached outfit once using the
    -- deterministic layer order. Actual weapon entities are untouched.
    for _, category in ipairs(changedCategories) do
        RemoveMetaPedCategoryDeferred(ped, category)
    end
    Runtime.ReequipAllClothes(ped)
    return true
end

-- Export the function
exports('EquipMultipleClothes', Runtime.EquipMultipleClothes)
exports('RemoveAllClothesExceptEssentials', RemoveAllClothesExceptEssentials)
exports('UpdateCustomClothes', UpdateCustomClothes)
exports('NativeUpdatePedVariation', NativeUpdatePedVariation)
exports('NativeHasPedComponentLoaded', NativeHasPedComponentLoaded)
exports('SetMetaPedTag', Runtime.SetMetaPedTag)

-- Register event for equipping multiple clothes
RegisterNetEvent("jrs_clothes:EquipMultipleClothes", function(clothesData, ped)
    Runtime.EquipMultipleClothes(clothesData, ped)
end)

--**********************************************************************************************
-- *                              BANDANA/MASK DETECTION SYSTEM                                 *
-- *********************************************************************************************

-- Function to check if player has a bandana/mask equipped
function Runtime.IsBandanaEquipped()
    local maskCategories = { "masks", "masks_large" }

    for _, category in ipairs(maskCategories) do
        local model = ClothesCache[category] and tonumber(ClothesCache[category].model) or 0
        if model > 0 then
            return true
        end
    end

    return false
end

-- Export for other scripts
exports('IsBandanaEquipped', Runtime.IsBandanaEquipped)

-- Event to check bandana status - returns boolean
RegisterNetEvent('jrs_clothes:CheckBandana', function()
    local hasBandana = Runtime.IsBandanaEquipped()
    TriggerEvent('jrs_clothes:BandanaStatus', hasBandana)
end)

-- Broadcast event for other resources that track the bandana state
RegisterNetEvent('jrs_clothes:ToggleBandana', function(state)
    -- This event is triggered when bandana state changes
    -- state: true = bandana up/equipped, false = bandana down/removed
    TriggerEvent('jrs_clothes:BandanaState', state)
end)

-- Other resources check bandana status through exports['jrs_clothing']:IsBandanaEquipped().


--**********************************************************************************************
-- *                         TEMPERATURE/METABOLISM SYSTEM                                      *
-- *********************************************************************************************

-- Get all equipped clothing categories
function Runtime.GetEquippedClothing()
    local equipped = {}
    local ped = PlayerPedId()
    local gender = IsPedMale(ped) and "male" or "female"

    for category, data in pairs(ClothesCache) do
        local model = tonumber(type(data) == "table" and data.model or nil) or 0
        if model > 0 and IsClothingAssetAllowed(gender, category, model) then
            equipped[category] = {
                model = data.model,
                texture = data.texture,
                category = category
            }
        end
    end

    return equipped
end

-- Get temperature protection data
local function GetTemperatureProtection()
    local warmCount = 0
    local coldCount = 0
    local equippedCategories = {}

    local ped = PlayerPedId()
    local gender = IsPedMale(ped) and "male" or "female"
    for category, data in pairs(ClothesCache) do
        local model = tonumber(type(data) == "table" and data.model or nil) or 0
        if model > 0 and IsClothingAssetAllowed(gender, category, model) then
            table.insert(equippedCategories, category)

            -- Check temperature value from config
            if ClothingConfig.ClothingTemperature[category] then
                if ClothingConfig.ClothingTemperature[category] == "warm" then
                    warmCount = warmCount + 1
                elseif ClothingConfig.ClothingTemperature[category] == "cold" then
                    coldCount = coldCount + 1
                end
            end
        end
    end

    -- Calculate protection levels
    local coldProtection = (ClothingConfig.TemperatureProtection and ClothingConfig.TemperatureProtection.cold and ClothingConfig.TemperatureProtection.cold[warmCount]) or math.min(3, warmCount)
    local heatProtection = (ClothingConfig.TemperatureProtection and ClothingConfig.TemperatureProtection.heat and ClothingConfig.TemperatureProtection.heat[coldCount]) or math.min(3, coldCount)

    return {
        warmItems = warmCount,
        coldItems = coldCount,
        coldProtection = coldProtection,
        heatProtection = heatProtection,
        categories = equippedCategories,
        equippedCategories = equippedCategories,
        warmCount = warmCount,
        coldCount = coldCount
    }
end

-- Check if a specific clothing category is equipped
local function IsClothingCategoryEquipped(category)
    local data = ClothesCache[category]
    local model = tonumber(type(data) == "table" and data.model or nil) or 0
    return model > 0 and Equipped[category] ~= false
end

-- Get detailed clothing info for a specific category
local function GetClothingInfo(category)
    local data = ClothesCache[category]
    local model = tonumber(type(data) == "table" and data.model or nil) or 0
    if model > 0 then
        local ped = PlayerPedId()
        local gender = IsPedMale(ped) and "male" or "female"
        if not IsClothingAssetAllowed(gender, category, model) or Equipped[category] == false then return nil end
        return {
            category = category,
            model = data.model,
            texture = data.texture,
            temperature = ClothingConfig.ClothingTemperature[category] or "neutral"
        }
    end
    return nil
end

-- Exports for metabolism scripts
exports('GetEquippedClothing', Runtime.GetEquippedClothing)
exports('GetTemperatureProtection', GetTemperatureProtection)
exports('IsClothingCategoryEquipped', IsClothingCategoryEquipped)
exports('GetClothingInfo', GetClothingInfo)

-- Events for metabolism scripts
RegisterNetEvent('jrs_clothes:GetTemperatureProtection', function()
    local protection = GetTemperatureProtection()
    TriggerEvent('jrs_clothes:TemperatureProtectionData', protection)
end)

-- Trigger event when clothing changes (for real-time updates)
RegisterNetEvent('jrs_clothes:OnClothingChanged')
AddEventHandler('jrs_clothes:OnClothingChanged', function(category, equipped)
    Citizen.CreateThread(function()
        Wait(500)
        local protection = GetTemperatureProtection()
        TriggerEvent('jrs_clothes:TemperatureUpdate', protection)
    end)
end)

-- Debug command (ClothingConfig.Debug only): current temperature protection in the F8 console.
RegisterCommand("temptest", function()
    if not ClothingConfig.Debug then return end
    local coords = GetEntityCoords(PlayerPedId())
    local data = GetTemperatureProtection()
    JRSClothingDebug("temperature %.2f C | warm items %s | cold items %s | active: %s | cold protection %s | heat protection %s",
        GetTemperatureAtCoords(coords.x, coords.y, coords.z), tostring(data.warmItems), tostring(data.coldItems),
        (data.categories and #data.categories > 0) and table.concat(data.categories, ", ") or "none",
        tostring(data.coldProtection), tostring(data.heatProtection))
end)
