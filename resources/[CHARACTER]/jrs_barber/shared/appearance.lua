-- jrs_barber shared core: canonical validation + price calculation.
--
-- Loaded on BOTH sides. The server uses it as the single authority for what a
-- hairstyle / overlay payload may contain and what a change costs; the client
-- uses the very same functions only to show the live price and to avoid
-- sending payloads that would be rejected. A client-computed price is never
-- trusted: the server recomputes it from the stored look and the cleaned
-- payload.
--
-- Everything here is pure (no natives, no DB) so it can be unit-tested with a
-- plain Lua interpreter.
-- Shared globals (read by other files of this resource): BarberCore

BarberCore = BarberCore or {}

local floor = math.floor

-- Pristine copy of the base overlay layers taken at load time. The client edits
-- the BarberOverlayLayers global while the editor is open, so every validation
-- must start from this snapshot, never from the live global.
local PRISTINE = {}
for _, layer in ipairs(BarberOverlayLayers or {}) do
    local copy = {}
    for k, v in pairs(layer) do copy[k] = v end
    PRISTINE[#PRISTINE + 1] = copy
end

-- Overlays that carry a "variation" (sub-style) value and its maximum.
BarberCore.OverlayVarMax = { eyeliners = 15, shadows = 5, lipsticks = 7 }

-- ---------------------------------------------------------------------------
-- number helpers
-- ---------------------------------------------------------------------------

local function isFinite(v)
    return type(v) == 'number' and v == v and v ~= math.huge and v ~= -math.huge
end

local function clampInt(v, lo, hi, default)
    v = tonumber(v)
    if not isFinite(v) then return default end
    v = floor(v + 0.5)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function clampFloat(v, lo, hi, default)
    v = tonumber(v)
    if not isFinite(v) then return default end
    if v < lo then v = lo end
    if v > hi then v = hi end
    return floor(v * 100 + 0.5) / 100
end

BarberCore.ClampInt = clampInt
BarberCore.ClampFloat = clampFloat

local function roundMoney(v)
    return floor((tonumber(v) or 0) * 100 + 0.5) / 100
end
BarberCore.RoundMoney = roundMoney

-- ---------------------------------------------------------------------------
-- lookups
-- ---------------------------------------------------------------------------

function BarberCore.GenderFromSex(sex)
    sex = tostring(sex or ''):lower()
    if sex == 'mp_female' or sex == 'female' or sex == 'f' then return 'female' end
    if sex == 'mp_male' or sex == 'male' or sex == 'm' then return 'male' end
    return nil
end

function BarberCore.EyeList(gender)
    local list = type(Eyes) == 'table' and Eyes[gender == 'female' and 'Female' or 'Male'] or nil
    return type(list) == 'table' and list or {}
end

local layerByName
local function baseLayers()
    if not layerByName then
        layerByName = {}
        for _, layer in ipairs(PRISTINE) do
            if type(layer) == 'table' and layer.name then layerByName[layer.name] = layer end
        end
    end
    return layerByName
end

function BarberCore.OverlayNames()
    local names = {}
    for _, layer in ipairs(PRISTINE) do
        if layer.name then names[#names + 1] = layer.name end
    end
    return names
end

function BarberCore.BaseOverlay(name)
    return baseLayers()[name]
end

local function copyFlat(t)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

function BarberCore.AssetList(gender, category)
    local g = BarberAssets and BarberAssets[gender]
    local list = g and g[category]
    if type(list) ~= 'table' or type(category) ~= 'string' or category:sub(1, 1) == '_' then return nil end
    return list
end

-- ---------------------------------------------------------------------------
-- asset preparation (identical on client and server so indexes agree)
-- ---------------------------------------------------------------------------

local assetsPrepared = false

--- Male "beard" also offers the NPC-only full beards. The merge appends the same
--- entries in the same order everywhere, so a style index means the same asset
--- on the client and on the server that validates it. Idempotent.
function BarberCore.EnsureAssets()
    if assetsPrepared then return end
    assetsPrepared = true
    local male = BarberAssets and BarberAssets.male
    local beards = male and male.beard
    local complete = male and male.beards_complete
    if type(beards) ~= 'table' or type(complete) ~= 'table' then return end
    for _, item in ipairs(complete) do
        if type(item) == 'table' and item.drawable and type(item.variants) == 'table' then
            local isNpc = false
            for _, variant in ipairs(item.variants) do
                if variant.ped then
                    local ped = string.lower(tostring(variant.ped))
                    if not (ped:find('^mp_') or ped:find('^cs_mp_')) then isNpc = true break end
                end
            end
            if isNpc then beards[#beards + 1] = item end
        end
    end
end

local styleListCache = {}

--- { mp = {realIndex...}, npc = {realIndex...} } for one category. Hair-like
--- assets wrap their colours in `.variants` (each tagged with a ped model);
--- flat categories such as "beard" tag every entry with `.is_multiplayer`.
function BarberCore.StyleLists(gender, category)
    BarberCore.EnsureAssets()
    local key = gender .. ':' .. tostring(category)
    if styleListCache[key] then return styleListCache[key] end
    local lists = { mp = {}, npc = {} }
    local assets = BarberCore.AssetList(gender, category)
    if assets then
        for index, asset in ipairs(assets) do
            local hasMp, hasNpc = false, false
            local variantList = type(asset.variants) == 'table' and asset.variants
                or (type(asset) == 'table' and asset.drawable == nil and asset) or {}
            for _, v in ipairs(variantList) do
                if v.ped ~= nil then
                    local ped = string.lower(tostring(v.ped))
                    if ped:find('^mp_') or ped:find('^cs_mp_') then hasMp = true else hasNpc = true end
                elseif v.is_multiplayer ~= nil then
                    if v.is_multiplayer == true then hasMp = true else hasNpc = true end
                end
            end
            if hasMp then lists.mp[#lists.mp + 1] = index end
            if hasNpc or not hasMp then lists.npc[#lists.npc + 1] = index end
        end
    end
    styleListCache[key] = lists
    return lists
end

-- ---------------------------------------------------------------------------
-- hair / beard / eyes
-- ---------------------------------------------------------------------------

local TINT_KEYS = { 'tint0', 'tint1', 'tint2' }

--- Returns a canonical copy of a hairstyle table for `gender` and the number of
--- entries that had to be dropped. Unknown categories, out-of-range models,
--- out-of-range variants and non-numeric tints can never survive this.
function BarberCore.CleanHair(gender, payload)
    local clean, dropped = {}, 0
    if type(payload) ~= 'table' then return clean, 0 end

    for category, entry in pairs(payload) do
        if type(category) ~= 'string' or type(entry) ~= 'table' then
            dropped = dropped + 1
        elseif category == 'eyes' then
            local list = BarberCore.EyeList(gender)
            -- Keep legacy eye indices readable when the optional eye table is absent.
            local model = clampInt(entry.model, 0, #list > 0 and #list or 14, 0)
            if model > 0 then clean.eyes = { model = model, texture = 0 } end
        else
            local assets = BarberCore.AssetList(gender, category)
            if not assets then
                dropped = dropped + 1
            else
                local model = clampInt(entry.model, 0, #assets, 0)
                if model == 0 then
                    clean[category] = { model = 0, texture = 0 }
                else
                    local asset = assets[model]
                    local tex = entry.texture
                    local t = type(tex) == 'table' and tex or {}
                    if type(asset) == 'table' and asset.drawable then
                        local variants = type(asset.variants) == 'table' and #asset.variants or 0
                        local idx = clampInt(type(tex) == 'table' and (t.palette or t.model) or tex,
                            1, math.max(1, variants), 1)
                        local out = { palette = idx }
                        for _, key in ipairs(TINT_KEYS) do
                            if t[key] ~= nil then out[key] = clampInt(t[key], 0, 255, 0) end
                        end
                        if t.custom_tint1 == true then out.custom_tint1 = true end
                        if t.custom_tint2 == true then out.custom_tint2 = true end
                        clean[category] = { model = model, texture = out }
                    else
                        local count = type(asset) == 'table' and #asset or 1
                        local idx = clampInt(type(tex) == 'table' and (t.model or t.palette) or tex,
                            1, math.max(1, count), 1)
                        local hasTint = t.tint0 ~= nil or t.tint1 ~= nil or t.tint2 ~= nil
                        if hasTint then
                            local out = { model = idx }
                            for _, key in ipairs(TINT_KEYS) do out[key] = clampInt(t[key], 0, 255, 0) end
                            clean[category] = { model = model, texture = out }
                        else
                            clean[category] = { model = model, texture = idx }
                        end
                    end
                end
            end
        end
    end
    return clean, dropped
end

-- ---------------------------------------------------------------------------
-- overlays
-- ---------------------------------------------------------------------------

--- Derives the texture hashes of an overlay from its tx_id_index exactly the way
--- the editor does, so nothing the client sends can name an arbitrary texture.
local function deriveTexture(name, idx)
    local info = BarberOverlaysInfo and BarberOverlaysInfo[name]
    local entry = info and info[idx]
    if not entry then return nil end
    local first = info[1] or entry
    local txId
    if BarberCore.OverlayVarMax[name] then txId = first.id else txId = entry.id end
    return txId or 0, entry.normal or 0, entry.ma or entry.material or 0
end

--- Canonical list of every overlay layer (base order). `dropped` counts layers
--- with an unknown name or an unusable texture index.
function BarberCore.CleanOverlays(payload)
    local byName, dropped = {}, 0
    if type(payload) == 'table' then
        for _, layer in pairs(payload) do
            if type(layer) == 'table' and type(layer.name) == 'string' and baseLayers()[layer.name] then
                byName[layer.name] = layer
            else
                dropped = dropped + 1
            end
        end
    end

    local palettes = BarberColorPalettes or {}
    local out = {}
    for _, base in ipairs(PRISTINE) do
        local name = base.name
        local layer = copyFlat(base)
        local src = byName[name]
        if src and clampInt(src.visibility, 0, 1, 0) > 0 then
            local info = BarberOverlaysInfo and BarberOverlaysInfo[name]
            local idx = clampInt(src.tx_id_index, 1, info and #info or 0, nil)
            local txId, txNormal, txMaterial
            if idx then txId, txNormal, txMaterial = deriveTexture(name, idx) end
            if txId then
                local tc = tonumber(base.tx_color_type) or 0
                layer.visibility = 1
                layer.tx_id_index = idx
                layer.tx_id = txId
                layer.tx_normal = txNormal
                layer.tx_material = txMaterial
                layer.tx_color_type = tc
                layer.tx_opacity = 1.0
                layer.tx_unk = 0
                layer.opacity = clampFloat(src.opacity, 0.05, 1.0, 1.0)
                local varMax = BarberCore.OverlayVarMax[name]
                layer.var = varMax and clampInt(src.var, 0, varMax, 0) or 0
                if tc == 0 and #palettes > 0 then
                    local pid = clampInt(src.palette_id, 1, #palettes, 1)
                    layer.palette_id = pid
                    layer.palette = palettes[pid] and palettes[pid][1] or 0
                    layer.palette_color_primary = clampInt(src.palette_color_primary, 0, 255, 0)
                    layer.palette_color_secondary = clampInt(src.palette_color_secondary, 0, 255, 0)
                    layer.palette_color_tertiary = clampInt(src.palette_color_tertiary, 0, 255, 0)
                end
            else
                dropped = dropped + 1
            end
        end
        out[#out + 1] = layer
    end
    return out, dropped
end

-- Legacy characters stored their overlays flat inside skinPlayer
-- ("<name>_visibility", "<name>_tx_id", ...). Returns only those keys.
local LEGACY_SUFFIXES = {
    visibility = '_visibility', tx_id_index = '_tx_id', tx_color_type = '_color_type',
    palette_color_primary = '_color_1', palette_color_secondary = '_color_2',
    palette_color_tertiary = '_color_3', var = '_var', opacity = '_opacity',
}

function BarberCore.LegacyOverlaySkin(skin)
    local out = {}
    if type(skin) ~= 'table' then return out end
    for _, base in ipairs(PRISTINE) do
        for _, suffix in pairs(LEGACY_SUFFIXES) do
            local key = base.name .. suffix
            if skin[key] ~= nil then out[key] = skin[key] end
        end
    end
    return out
end

--- Overlay list (base layers with legacy values applied). Feed the result to
--- CleanOverlays before trusting it.
function BarberCore.ConvertLegacyOverlays(skin)
    local layers = {}
    skin = type(skin) == 'table' and skin or {}
    for _, base in ipairs(PRISTINE) do
        local layer = copyFlat(base)
        for field, suffix in pairs(LEGACY_SUFFIXES) do
            local value = skin[base.name .. suffix]
            if value ~= nil then layer[field] = value end
        end
        layers[#layers + 1] = layer
    end
    return layers
end

-- ---------------------------------------------------------------------------
-- price
-- ---------------------------------------------------------------------------

local function overlayMap(layers)
    local map = {}
    for _, layer in ipairs(layers or {}) do
        if type(layer) == 'table' and layer.name then map[layer.name] = layer end
    end
    return map
end

local OVERLAY_PRICE_FIELDS = {
    'visibility', 'tx_id_index', 'palette_id', 'palette_color_primary',
    'palette_color_secondary', 'palette_color_tertiary', 'var', 'opacity',
}

local function overlayChanged(old, new)
    old = old or {}
    for _, field in ipairs(OVERLAY_PRICE_FIELDS) do
        if math.abs((tonumber(old[field]) or 0) - (tonumber(new[field]) or 0)) > 0.0001 then
            return true
        end
    end
    return false
end

local function priceOf(id)
    local prices = BarberConfig and BarberConfig.Price
    local p = prices and tonumber(prices[id]) or 0
    if not isFinite(p) or p < 0 then return 0 end
    return p
end

--- All arguments must already be canonical (CleanHair / CleanOverlays).
--- Returns total, items where items = { { kind, id, price }, ... } listing only
--- what actually changes and costs money. Removing something is always free.
function BarberCore.Price(gender, oldHair, newHair, oldOverlays, newOverlays)
    oldHair = type(oldHair) == 'table' and oldHair or {}
    newHair = type(newHair) == 'table' and newHair or {}
    local items, total = {}, 0.0

    local categories = { 'hair', 'beard' }

    for _, category in ipairs(categories) do
        local oldModel = type(oldHair[category]) == 'table' and tonumber(oldHair[category].model) or 0
        local newModel = type(newHair[category]) == 'table' and tonumber(newHair[category].model) or 0
        if newModel > 0 and newModel ~= oldModel then
            local p = priceOf(category)
            total = total + p
            items[#items + 1] = { kind = category == 'eyes' and 'eyes' or 'hair', id = category, price = roundMoney(p) }
        end
    end

    return roundMoney(total), items
end

local function stable(v, out)
    local t = type(v)
    if t == 'table' then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        out[#out + 1] = '{'
        for _, k in ipairs(keys) do
            out[#out + 1] = tostring(k) .. '='
            stable(v[k], out)
            out[#out + 1] = ','
        end
        out[#out + 1] = '}'
    else
        out[#out + 1] = tostring(v)
    end
end

--- Deterministic string of a canonical look. Two looks are identical exactly
--- when their fingerprints are equal (used for the "unsaved changes" state).
function BarberCore.Fingerprint(hair, overlays)
    local out = {}
    local stripped = {}
    for category, entry in pairs(hair or {}) do
        if type(entry) == 'table' and (tonumber(entry.model) or 0) > 0 then stripped[category] = entry end
    end
    stable(stripped, out)
    out[#out + 1] = '|'
    stable(overlays or {}, out)
    return table.concat(out)
end

BarberCore.EnsureAssets()

-- Free Edition purchase policy. Only the main hair and beard models are editable;
-- each accepts a single dye tone. Other stored appearance data is preserved.
function BarberCore.FreeHair(gender, payload, baseline)
    local clean = BarberCore.CleanHair(gender, payload)
    local out = BarberCore.CleanHair(gender, baseline)
    for _, category in ipairs({ 'hair', 'beard' }) do
        local entry = clean[category]
        if entry then
            local old = out[category]
            if entry.model <= 0 then
                out[category] = { model = 0, texture = 0 }
            else
                local asset = BarberCore.AssetList(gender, category)[entry.model]
                local same = old and old.model == entry.model
                local texture
                if same then
                    texture = type(old.texture) == 'table' and copyFlat(old.texture) or old.texture
                elseif asset.drawable then
                    texture = { palette = 1, tint0 = 0, tint1 = 0, tint2 = 0 }
                else
                    texture = 1
                end
                local requested = type(entry.texture) == 'table' and entry.texture.tint0 or nil
                local previous = same and type(old.texture) == 'table' and old.texture.tint0 or 0
                if requested ~= nil and (not same or requested ~= previous) then
                    local index = type(texture) == 'table' and (texture.palette or texture.model) or texture
                    texture = asset.drawable and { palette = index or 1 } or { model = index or 1 }
                    texture.tint0, texture.tint1, texture.tint2 = requested, requested, requested
                end
                if category == 'beard' then
                    -- Numeric legacy textures carry no dye and otherwise use
                    -- the component's default (often white). Store an explicit
                    -- hair-palette tint so preview, save and restore agree.
                    if type(texture) ~= 'table' then
                        texture = asset.drawable and { palette = texture or 1 } or { model = texture or 1 }
                    end
                    local base = texture.tint0 or 0
                    texture.tint0 = base
                    texture.tint1 = texture.tint1 or base
                    texture.tint2 = texture.tint2 or base
                end
                out[category] = { model = entry.model, texture = texture }
            end
        end
    end
    return out
end
