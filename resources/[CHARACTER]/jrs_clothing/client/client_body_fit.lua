-- jrs_clothing smart body fit (client). Skin-safe: never paints the NPC's own skin over the player.
--
-- NPC garments were modelled on one NPC's own body mesh. Worn over the MP
-- player body they clip or leave gaps, and until now the player had to hunt
-- through ~400 "Upper Body" / ~80 "Lower Body" sliders to find one that fits.
--
-- Every harvested asset variant in shared/clothing/assets.lua already records
-- the NPC it came from (`ped=` + `outfit=`), and bodies_upper/bodies_lower
-- carry the same tags. So the body a garment was built for can be looked up:
--   1. same ped + same outfit      (the exact body that NPC wore with it)
--   2. same ped, any outfit        (most common body for that ped model)
--   3. same ped family             (a_m_m_rhdtownfolk_01 -> a_m_m_rhdtownfolk)
-- All variants of the garment's drawable are searched, the selected one first.
--
-- The garment closest to the skin decides (shirt before coat before vest).
-- An MP (shop-item) garment was made for the MP body, so it restores the base
-- body. An NPC garment with no body data defers to the next garment, and if
-- nothing matches the base body is restored.
--
-- Only runs when a driving garment changes, so a manual slider pick sticks
-- until the player changes that garment again. The result lands in
-- WearableCache, which the existing save paths already persist with the outfit.
-- Shared globals (read by other files of this resource): ClothesCache, Equipped,
--   SameComponentHash, SmartBodyAfterGarmentChange, SmartBodyFit, SmartBodyOnOutfitLoad,
--   SmartBodySkinAlbedo, WearableCache, baseskin

local IsSmartBodyDriver

local UPPER_DRIVERS = {
    "shirts_full", "dresses", "unionsuits_full", "overalls_full",
    "overalls_modular_uppers", "coats_closed", "coats", "vests",
}
local LOWER_DRIVERS = {
    "pants", "skirts", "dresses", "unionsuits_full", "unionsuit_legs",
    "overalls_full", "overalls_modular_lowers",
}
local DRIVERS = { bodies_upper = UPPER_DRIVERS, bodies_lower = LOWER_DRIVERS }

local DRIVER_SET = {}
for _, list in pairs(DRIVERS) do
    for _, cat in ipairs(list) do DRIVER_SET[cat] = true end
end

local SmartBodyIndex = {}

local function familyOf(ped)
    return (ped:gsub("_%d+$", ""))
end

-- Looser keys. Lower bodies are sparse (77 male bodies vs 530 NPC
-- pants), so over half the pants had no match and fell back to the MP body -
-- whose hips/crotch poke straight through NPC trousers. Extra tiers:
--   base name  mp_a_m_m_rhdtownfolk_01_laborer -> a_m_m_rhdtownfolk
--   ped class  a_m_m / g_m_y / s_f_m ...        (same build family)
--   gender     the most common NPC body of that gender
local function baseNameOf(ped)
    return (ped:gsub("^mp_", ""):gsub("_dlc%d+", ""):gsub("_%d+_.*$", ""):gsub("_%d+$", ""))
end

local function classOf(ped)
    return ped:gsub("^mp_", ""):match("^(%a+_[mf]_%a)")
end

local function vote(votes, key, assetIndex)
    local bucket = votes[key]
    if not bucket then
        bucket = {}
        votes[key] = bucket
    end
    bucket[assetIndex] = (bucket[assetIndex] or 0) + 1
end

-- Most-voted body per key; ties go to the lower (more common) asset index.
local function pickTop(votes)
    local out = {}
    for key, bucket in pairs(votes) do
        local best, bestCount
        for assetIndex, count in pairs(bucket) do
            if not best or count > bestCount or (count == bestCount and assetIndex < best) then
                best, bestCount = assetIndex, count
            end
        end
        out[key] = best
    end
    return out
end

local function buildIndex(gender)
    local assets = ClothingAssets and ClothingAssets[gender]
    if not assets or type(GetBodyAssetIndices) ~= "function" then return nil end

    local index = {}
    for bodyCat in pairs(DRIVERS) do
        local allowed = GetBodyAssetIndices(gender, bodyCat)
        -- menubuilder.lua fills BodyAssetIndices from a startup thread; try again later.
        if #allowed == 0 then return nil end

        -- With GoreBodies on, gore meshes are appended to the end of the body
        -- list. They are wound overlays, never a fit for clean clothing.
        local limit = #(assets[bodyCat] or {})
        if ClothingConfig and ClothingConfig.GoreBodies then
            local gore = assets[bodyCat == "bodies_upper" and "gore_upper" or "gore_lower"]
            limit = limit - #(gore or {})
        end

        local exact, pedVotes, familyVotes, baseVotes, classVotes, allVotes = {}, {}, {}, {}, {}, {}
        local skins = {}
        for _, assetIndex in ipairs(allowed) do
            local asset = assetIndex <= limit and assets[bodyCat][assetIndex]
            if asset then
                for _, variant in ipairs(asset.variants or {}) do
                    local ped = variant.ped
                    if variant.albedo then skins[variant.albedo % 4294967296] = true end
                    if type(ped) == "string" and ped ~= "" then
                        local key = ped .. "|" .. tostring(variant.outfit or 0)
                        exact[key] = exact[key] or assetIndex
                        vote(pedVotes, ped, assetIndex)
                        vote(familyVotes, familyOf(ped), assetIndex)
                        vote(baseVotes, baseNameOf(ped), assetIndex)
                        local class = classOf(ped)
                        if class then vote(classVotes, class, assetIndex) end
                        vote(allVotes, "*", assetIndex)
                    end
                end
            end
        end
        index[bodyCat] = {
            lower = bodyCat == "bodies_lower",
            skins = skins,
            exact = exact, ped = pickTop(pedVotes), family = pickTop(familyVotes),
            base = pickTop(baseVotes), class = pickTop(classVotes), any = pickTop(allVotes)["*"],
        }
    end
    return index
end

local function getIndex(gender)
    if not SmartBodyIndex[gender] then
        SmartBodyIndex[gender] = buildIndex(gender)
    end
    return SmartBodyIndex[gender]
end

local function selectedVariantIndex(entry)
    local texture = entry.texture
    if type(texture) == "table" then
        return tonumber(texture.palette or texture.model) or 1
    end
    local val = tonumber(texture)
    if not val or val < 1 then return 1 end
    return val
end

-- "mp" for a shop-item garment, a body asset index for a matched NPC garment,
-- nil for an NPC garment with no usable body data.
-- `loose` adds the class / gender-wide tiers (second pass of targetBody).
local function resolveGarment(bodyIndex, gender, cat, entry, loose)
    local asset = ClothingAssets[gender][cat] and ClothingAssets[gender][cat][tonumber(entry.model)]
    if not asset then return nil end
    if not asset.drawable then return "mp" end
    -- trousers that ARE the NPC's legs + shoes (builtin_footwear.lua):
    -- that NPC wore no lower body at all, so neither do we.
    if bodyIndex.lower and HasBuiltInFootwear and HasBuiltInFootwear(gender, cat, entry.model) then
        return "none"
    end

    local variants = asset.variants or {}
    local selected = selectedVariantIndex(entry)
    local ordered = {}
    if variants[selected] then ordered[1] = variants[selected] end
    for i, variant in ipairs(variants) do
        if i ~= selected then ordered[#ordered + 1] = variant end
    end

    for _, variant in ipairs(ordered) do
        if type(variant.ped) == "string" then
            local hit = bodyIndex.exact[variant.ped .. "|" .. tostring(variant.outfit or 0)]
            if hit then return hit end
        end
    end
    for _, variant in ipairs(ordered) do
        local hit = type(variant.ped) == "string" and bodyIndex.ped[variant.ped]
        if hit then return hit end
    end
    for _, variant in ipairs(ordered) do
        local hit = type(variant.ped) == "string" and bodyIndex.family[familyOf(variant.ped)]
        if hit then return hit end
    end
    for _, variant in ipairs(ordered) do
        local hit = type(variant.ped) == "string" and bodyIndex.base[baseNameOf(variant.ped)]
        if hit then return hit end
    end
    if not loose then return nil end
    for _, variant in ipairs(ordered) do
        local class = type(variant.ped) == "string" and classOf(variant.ped)
        local hit = class and bodyIndex.class[class]
        if hit then return hit end
    end
    -- An NPC garment always fits an NPC body better than the MP one.
    return bodyIndex.any
end

-- Body asset index to wear for `bodyCat`, "none" for no body mesh at all, or
-- nil for the player's own base body.
-- `equipped` (optional) skips garments that are owned but taken off.
-- Any worn NPC garment with a matched body takes precedence over MP items so outer
-- NPC garments (e.g. coats/vests worn over MP shirts) get the body they were made for.
-- Two passes: a precise match on ANY worn driver beats a loose guess on the
-- innermost one (e.g. coat with known body over a shirt with none).
local function targetBody(index, gender, clothes, bodyCat, equipped)
    for pass = 1, 2 do
        for _, cat in ipairs(DRIVERS[bodyCat]) do
            local entry = clothes[cat]
            if type(entry) == "table" and (tonumber(entry.model) or 0) > 0
                and not (equipped and equipped[cat] == false) then
                local result = resolveGarment(index[bodyCat], gender, cat, entry, pass == 2)
                if result and result ~= "mp" then
                    return result
                end
            end
        end
    end
    return nil
end

-- the player's real skin albedo for a body slot.
--
-- An NPC body mesh is drawn with the albedo we hand SetMetaPedTag. The only
-- correct one is the albedo of the player's own MP body (the skin tone chosen
-- in the creator). The old code grabbed "whatever body is on now", which after
-- a relog or a character switch was either the previous character's tone
-- (LoadBasSkin never refreshed it) or the NPC's own skin - the random skin
-- changes. Now the albedo is only ever read off the MP base body itself and is
-- tagged with that body's hash (`<cat>_albedo_src`), so a stale value from
-- another body/character is never reused. Returns nil when it can't be known;
-- callers then keep the MP body instead of guessing a skin.
-- Natives hand hashes back as signed int32, jrs_character sends them as
-- unsigned ("0x..."). Compare both as unsigned or half the skin tones never match.
function SameComponentHash(a, b)
    a, b = tonumber(a), tonumber(b)
    if not a or not b or a == 0 or b == 0 then return false end
    return a % 4294967296 == b % 4294967296
end

local function currentBodySlot(ped, bodyCat)
    local equipped = GetCategoriesEquiped(ped)
    if bodyCat == "bodies_upper" then return equipped[`bodies_upper`] end
    return equipped[`bodies_lower`]
end

function SmartBodySkinAlbedo(ped, bodyCat)
    ped = ped or PlayerPedId()
    if type(baseskin) ~= "table" then baseskin = {} end
    local base = tonumber(baseskin[bodyCat])
    if not base or base == 0 then
        -- Nothing recorded yet: the body on now is the base only while no NPC body is worn.
        local states = WearableStates and WearableStates[IsPedMale(ped) and "male" or "female"]
        local cache = WearableCache and WearableCache[bodyCat]
        local model = type(cache) == "table" and tonumber(cache.model) or 0
        if states and states[bodyCat] and model > #states[bodyCat] then return nil end
        local cur = GetComponentEquiped(ped, bodyCat)
        if not cur or cur == 0 then return nil end
        baseskin[bodyCat] = cur
        base = cur
    end

    local srcKey, albKey = bodyCat .. "_albedo_src", bodyCat .. "_albedo"
    if SameComponentHash(baseskin[srcKey], base) and baseskin[albKey] and baseskin[albKey] ~= 0 then
        return baseskin[albKey]
    end

    -- Read it off the MP base body; put that body on first if an NPC one is worn
    -- (the caller is about to replace the body anyway).
    if not SameComponentHash(GetComponentEquiped(ped, bodyCat), base) then
        NativeSetPedComponentEnabled(ped, base, false, true)
        local deadline = GetGameTimer() + 1500
        while not NativeHasPedComponentLoaded(ped) and GetGameTimer() < deadline do Wait(0) end
        if not SameComponentHash(GetComponentEquiped(ped, bodyCat), base) then return nil end
    end
    local slot = currentBodySlot(ped, bodyCat)
    if not slot then return nil end
    local _, albedo = GetMetaPedAssetGuids(ped, slot.index)
    if not albedo or albedo == 0 then return nil end
    baseskin[albKey] = albedo
    baseskin[srcKey] = base
    return albedo
end

-- a skin texture is laid out for one body shape. Painted on an NPC
-- body mesh, the player's MP skin only looks right if that same texture is
-- also used by NPC bodies (then it shares their layout); otherwise the arms
-- come out pale and patchy. The upper body shows forearms and hands, so it
-- keeps the MP body in that case. The lower body is covered by trousers and
-- boots, so it still gets the fitted NPC body.
local function skinFitsNpcBody(gender, bodyCat, albedo)
    if bodyCat ~= "bodies_upper" then return true end
    if ClothingConfig and ClothingConfig.SmartBodyUpperAnySkin == true then return true end
    local index = getIndex(gender)
    local skins = index and index[bodyCat] and index[bodyCat].skins
    return albedo ~= nil and skins ~= nil and skins[albedo % 4294967296] == true
end

local function applyBody(ped, gender, bodyCat, assetIndex, force)
    local states = #WearableStates[gender][bodyCat]
    local current = WearableCache and WearableCache[bodyCat]
    local currentModel = type(current) == "table" and tonumber(current.model) or 0

    if assetIndex == "none" then
        if not force and currentModel == 0 and type(current) == "table" then return false end
        -- Keep the skin tone known before the MP body goes away.
        SmartBodySkinAlbedo(ped, bodyCat)
        WearableCache[bodyCat] = { model = 0 }
        Citizen.InvokeNative(0xD710A5007C2AC539, ped, bodyCat == "bodies_upper" and 0x0B3966C9 or 0x823687F5, 0)
        return true
    end

    if assetIndex then
        local model = assetIndex + states
        if not force and currentModel == model then return false end
        -- No trusted skin tone -> keep the player's own body rather than risk
        -- painting the NPC body with the wrong skin.
        local skin = SmartBodySkinAlbedo(ped, bodyCat)
        if skin and skinFitsNpcBody(gender, bodyCat, skin) then
            WearableCache[bodyCat] = { model = model }
            ChangeSkin(bodyCat, model, nil, nil, ped)
            return true
        end
    end

    -- model 0 = hidden by a "none" fit above: the legs must come back.
    if not force and currentModel >= 1 and currentModel <= states then return false end
    WearableCache[bodyCat] = { model = 1 }
    -- ReapplyBaseSkin only re-textures whatever body mesh is on; put the
    -- player's own mesh back first or the NPC body would stay.
    if baseskin and baseskin[bodyCat] then
        NativeSetPedComponentEnabled(ped, baseskin[bodyCat], false, true)
    end
    ReapplyBaseSkin(ped)
    return true
end

-- Tell both menus (shop body selectors and the "My outfits" sliders) where
-- the bodies now are, so the sliders don't show a stale value.
local function syncBodySliders(gender)
    local bodies = {}
    for bodyCat in pairs(DRIVERS) do
        local states = #WearableStates[gender][bodyCat]
        local cache = WearableCache and WearableCache[bodyCat]
        local model = type(cache) == "table" and tonumber(cache.model) or 0
        if model > states then
            bodies[bodyCat] = { mode = "npc", value = GetBodyAssetUiIndex(gender, bodyCat, model - states) }
        else
            bodies[bodyCat] = { mode = "mp", value = math.max(model, 1) }
        end
    end
    SendClothingNUIMessage({ type = "smartBodySync", bodies = bodies })
end

function IsSmartBodyDriver(category)
    return DRIVER_SET[category] == true
end

-- Fit both bodies to `clothes` (defaults to ClothesCache). Returns how many
-- body parts changed, or nil when the asset data isn't ready yet.
function SmartBodyFit(clothes, ped, force)
    ped = ped or PlayerPedId()
    clothes = clothes or ClothesCache
    if type(clothes) ~= "table" or not WearableStates then return nil end
    local gender = IsPedMale(ped) and "male" or "female"
    local index = getIndex(gender)
    if not index then return nil end
    if type(WearableCache) ~= "table" then WearableCache = {} end

    if ped == PlayerPedId() and clothes and clothes ~= ClothesCache then
        ClothesCache = deepcopy and deepcopy(clothes) or clothes
        Equipped = Equipped or {}
        for k, v in pairs(ClothesCache) do
            if type(v) == "table" and (tonumber(v.model) or 0) > 0 then
                Equipped[k] = true
            end
        end
    end

    local equipped = clothes == ClothesCache and type(Equipped) == "table" and Equipped or nil
    local changed = 0
    for _, bodyCat in ipairs({ "bodies_upper", "bodies_lower" }) do
        if applyBody(ped, gender, bodyCat, targetBody(index, gender, clothes, bodyCat, equipped), force) then
            changed = changed + 1
        end
    end
    if changed > 0 then
        NativeUpdatePedVariation(ped)
    end
    syncBodySliders(gender)
    return changed
end

-- Automatic hook for garment edits; honours ClothingConfig.SmartBodyFit.
function SmartBodyAfterGarmentChange(category)
    if ClothingConfig and ClothingConfig.SmartBodyFit == false then return end
    if not IsSmartBodyDriver(category) then return end
    SmartBodyFit(ClothesCache)
end

-- every whole-outfit apply (spawn, character select, revive, outfit
-- equip/preview) fits the bodies too, so old outfits saved with a wrong body
-- come out right without pressing the button. Honours ClothingConfig.SmartBodyFit.
function SmartBodyOnOutfitLoad(ped)
    if ClothingConfig and ClothingConfig.SmartBodyFit == false then return end
    -- The asset index is built by a startup thread; wait briefly on first spawn.
    local deadline = GetGameTimer() + 3000
    while SmartBodyFit(ClothesCache, ped, true) == nil and GetGameTimer() < deadline do
        Wait(100)
    end
end

-- Fit the body on a ped that is not the local player (character-select
-- previews in jrs_character). Only touches that ped: no WearableCache, no NUI.
-- The skin albedo is taken from the base body the ped already wears.
local function fitOtherPed(ped, clothes)
    if not ped or ped == 0 or not DoesEntityExist(ped) or type(clothes) ~= "table" then return 0 end
    if ClothingConfig and ClothingConfig.SmartBodyFit == false then return 0 end
    local gender = IsPedMale(ped) and "male" or "female"
    local index = getIndex(gender)
    if not index then return 0 end

    local equippedNow = GetCategoriesEquiped(ped)
    local headPalette, t0, t1, t2
    if equippedNow[`heads`] then
        headPalette, t0, t1, t2 = GetMetaPedAssetTint(ped, equippedNow[`heads`].index)
    end

    local changed = 0
    for _, bodyCat in ipairs({ "bodies_upper", "bodies_lower" }) do
        local assetIndex = targetBody(index, gender, clothes, bodyCat)
        if assetIndex == "none" then
            Citizen.InvokeNative(0xD710A5007C2AC539, ped, bodyCat == "bodies_upper" and 0x0B3966C9 or 0x823687F5, 0)
            changed = changed + 1
            assetIndex = nil
        end
        local asset = assetIndex and ClothingAssets[gender][bodyCat][assetIndex]
        local variant = asset and asset.variants and asset.variants[1]
        if variant and asset.drawable then
            local slot = bodyCat == "bodies_upper" and equippedNow[`bodies_upper`] or equippedNow[`bodies_lower`]
            local albedo
            if slot then
                local _, skinAlbedo = GetMetaPedAssetGuids(ped, slot.index)
                if skinAlbedo and skinAlbedo ~= 0 then albedo = skinAlbedo end
            end
            -- no head/NPC albedo fallback - a head texture or the NPC's
            -- own skin on the body is exactly the "skin changed" bug. The caller
            -- (jrs_character) has just put the ped's MP body on, so its albedo is
            -- the real skin; without it this body part is left as it is.
            if albedo and albedo ~= 0 and skinFitsNpcBody(gender, bodyCat, albedo) then
                UpdateCustomClothes(ped, asset.drawable, albedo, variant.normal, variant.material,
                    headPalette, t0, t1, t2)
                changed = changed + 1
            end
        end
    end
    if changed > 0 then NativeUpdatePedVariation(ped) end
    return changed
end

exports("SmartBodyFitPed", function(ped, clothes)
    if not ped or ped == 0 or not DoesEntityExist(ped) then
        ped = PlayerPedId()
    end
    -- Legacy rows store raw component hashes, not {model=,texture=} entries;
    -- those can't be matched to a body and must never replace ClothesCache.
    if type(clothes) == "table" then
        local creatorFormat = false
        for _, v in pairs(clothes) do
            if type(v) == "table" and v.model ~= nil then creatorFormat = true break end
        end
        if not creatorFormat then clothes = nil end
    end
    if ped == PlayerPedId() then
        if type(clothes) == "table" and next(clothes) ~= nil then
            ClothesCache = deepcopy and deepcopy(clothes) or clothes
            Equipped = Equipped or {}
            for k, v in pairs(ClothesCache) do
                if type(v) == "table" and (tonumber(v.model) or 0) > 0 then
                    Equipped[k] = true
                end
            end
        end
        return SmartBodyFit(clothes or ClothesCache, ped, true) or 0
    end
    if not clothes then return 0 end
    return fitOtherPed(ped, clothes)
end)

RegisterNUICallback("smartBodyFit", function(_, resultCallback)
    -- Only meaningful while an editor / F1 screen is open. Always answer once,
    -- immediately: the queued job below may be dropped by CancelClothingEdits().
    if not (ClothingUi and (ClothingUi.editor or ClothingUi.wearable)) then
        if resultCallback then resultCallback({ ok = false, error = "not_open" }) end
        return
    end
    if resultCallback then resultCallback({ ok = true }) end
    PlaySound("SELECT", "HUD_SHOP_SOUNDSET")
    -- Same serial queue as every other editor change (see function.lua):
    -- a body swap racing a garment commit is what made the ped glitch.
    QueueClothingEdit("smartbody", function()
        SmartBodyFit(ClothesCache, nil, true) -- no success toast: the ped visibly changes
    end)
end)

-- /bodyfitdebug (ClothingConfig.Debug only) - prints what each body slot is wearing and
-- where its skin texture came from (F8 console), to diagnose a wrong-looking skin.
RegisterCommand("bodyfitdebug", function()
    if not ClothingConfig.Debug then return end
    local ped = PlayerPedId()
    local gender = IsPedMale(ped) and "male" or "female"
    local equipped = GetCategoriesEquiped(ped)
    for _, bodyCat in ipairs({ "bodies_upper", "bodies_lower" }) do
        local slot = currentBodySlot(ped, bodyCat)
        local drawable, albedo
        if slot then drawable, albedo = GetMetaPedAssetGuids(ped, slot.index) end
        local cache = WearableCache and WearableCache[bodyCat]
        local states = #WearableStates[gender][bodyCat]
        local model = type(cache) == "table" and tonumber(cache.model) or 0
        local npcIndex = model > states and (model - states) or nil
        local npcAsset = npcIndex and ClothingAssets[gender][bodyCat][npcIndex]
        local npcOwn = npcAsset and npcAsset.variants and npcAsset.variants[1] and npcAsset.variants[1].albedo
        JRSClothingDebug("%s: shopItem=%s drawable=%s albedo=%s | wearable=%s npcBody=%s npcOwnAlbedo=%s | base=%s baseAlbedo=%s src=%s trusted=%s",
            bodyCat, tostring(GetComponentEquiped(ped, bodyCat)), tostring(drawable), tostring(albedo),
            tostring(model), tostring(npcIndex), tostring(npcOwn),
            tostring(baseskin and baseskin[bodyCat]), tostring(baseskin and baseskin[bodyCat .. "_albedo"]),
            tostring(baseskin and baseskin[bodyCat .. "_albedo_src"]),
            tostring(baseskin and baseskin[bodyCat .. "_albedo_src"] and baseskin[bodyCat .. "_albedo"]))
    end
    local upSkin = baseskin and baseskin["bodies_upper_albedo_src"] and baseskin["bodies_upper_albedo"]
    JRSClothingDebug("upper skin fits NPC bodies=%s", tostring(upSkin and skinFitsNpcBody(gender, "bodies_upper", upSkin)))
    JRSClothingDebug("head slot=%s", tostring(equipped[`heads`] and equipped[`heads`].index))
end, false)
