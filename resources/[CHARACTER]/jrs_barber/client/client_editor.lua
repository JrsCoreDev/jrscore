-- jrs_barber editor state machine (client).
-- Free Edition editor: hair, beard and one dye tone per category. Session handling
-- remains responsible for the chair, camera and focus. The server validates
-- purchases and retains stored facial appearance data.
-- Shared globals (read by other files of this resource): BarberActualAlbedo, BarberCreatorMode,
--   BarberEditor, BarberHairCache, BarberOverlayLayers, BarberSelectedGender

BarberEditor = BarberEditor or {}
local E = BarberEditor

BarberSelectedGender = BarberSelectedGender or 'male'
BarberCreatorMode = BarberCreatorMode or false

local HAIR_DYE_TINT = GetHashKey('metaped_tint_hair')

-- Only categories offered by this edition appear in the menu.
local GROUPS = {
    { id = 'hair', cats = { 'hair' } },
    { id = 'beard', cats = { 'beard' } },
}

E.active = false
E.locked = false
E.gender = 'male'
E.showOverlays = true
E.oldHair = {}          -- canonical look as stored (server)
E.oldOverlays = {}      -- canonical overlays as stored (server)
E.exists = false
E.money = 0

local function ped()
    return PlayerPedId()
end

local function clampInt(v, lo, hi, default)
    return BarberCore.ClampInt(v, lo, hi, default)
end

--- Runs fn while no other editor mutation is in flight. The natives behind
--- style changes wait on streaming, so two NUI callbacks must not interleave.
local function exclusive(fn)
    local waited = 0
    while E.locked and waited < 4000 do
        Wait(10)
        waited = waited + 10
    end
    E.locked = true
    local ok, result = pcall(fn)
    E.locked = false
    if not ok then
        print(('[jrs_barber] editor error: %s'):format(tostring(result)))
        return nil
    end
    return result
end

--- Synchronous server callback. timeoutMs = 0 waits for the server however
--- long it takes (used by purchases, which the server always
--- answers); otherwise returns nil when no answer arrives in time.
local function serverCall(name, timeoutMs, ...)
    local p = promise.new()
    Callback.triggerServer(name, function(...)
        if p.state == 0 then p:resolve(table.pack(...)) end
    end, ...)
    if timeoutMs ~= 0 then
        SetTimeout(timeoutMs or 8000, function()
            if p.state == 0 then p:resolve(nil) end
        end)
    end
    return Citizen.Await(p)
end
E.ServerCall = serverCall

-- ---------------------------------------------------------------------------
-- category catalogue
-- ---------------------------------------------------------------------------

function E.KindOf(cat)
    if cat ~= 'hair' and cat ~= 'beard' then return nil end
    local assets = BarberCore.AssetList(E.gender, cat)
    return assets and next(assets) ~= nil and 'asset' or nil
end

function E.GroupOf(cat)
    for _, g in ipairs(GROUPS) do
        for _, c in ipairs(g.cats) do
            if c == cat then return g.id end
        end
    end
    return nil
end

function E.Groups()
    local out = {}
    for _, g in ipairs(GROUPS) do
        local cats = {}
        for _, c in ipairs(g.cats) do
            local kind = E.KindOf(c)
            if kind then cats[#cats + 1] = { id = c, kind = kind, label = BarberLang.Label(c) } end
        end
        if #cats > 0 then out[#out + 1] = { id = g.id, categories = cats } end
    end
    return out
end

-- ---------------------------------------------------------------------------
-- state helpers
-- ---------------------------------------------------------------------------

local function zeroFill(hair)
    local cache = BarberDeepcopy(type(hair) == 'table' and hair or {})
    for category, list in pairs(BarberAssets[E.gender] or {}) do
        if type(list) == 'table' and type(category) == 'string' and category:sub(1, 1) ~= '_' then
            if type(cache[category]) ~= 'table' then cache[category] = { model = 0, texture = 0 } end
            cache[category].model = tonumber(cache[category].model) or 0
            if cache[category].texture == nil then cache[category].texture = 0 end
        end
    end
    return cache
end

local function entryOf(cat)
    if type(BarberHairCache) ~= 'table' then BarberHairCache = {} end
    if type(BarberHairCache[cat]) ~= 'table' then BarberHairCache[cat] = { model = 0, texture = 0 } end
    return BarberHairCache[cat]
end


function E.Quote()
    if BarberCreatorMode == true or not E.exists then return 0, {} end
    local hair = BarberCore.FreeHair(E.gender, BarberHairCache, E.oldHair)
    local overlays = BarberCore.CleanOverlays(E.oldOverlays)
    return BarberCore.Price(E.gender, E.oldHair, hair, E.oldOverlays, overlays)
end

function E.IsDirty()
    local hair = BarberCore.FreeHair(E.gender, BarberHairCache, E.oldHair)
    local overlays = BarberCore.CleanOverlays(E.oldOverlays)
    return BarberCore.Fingerprint(hair, overlays) ~= BarberCore.Fingerprint(E.oldHair, E.oldOverlays)
end

function E.StatusPayload()
    local total, items = E.Quote()
    return { total = total, items = items, dirty = E.IsDirty(), money = E.money }
end

-- ---------------------------------------------------------------------------
-- per-category detail for the UI
-- ---------------------------------------------------------------------------

local function inList(list, value)
    for _, v in ipairs(list) do
        if v == value then return true end
    end
    return false
end


local function assetDetail(cat)
    local assets = BarberCore.AssetList(E.gender, cat)
    local lists = BarberCore.StyleLists(E.gender, cat)
    local entry = entryOf(cat)
    local model = tonumber(entry.model) or 0
    local detail = {
        id = cat, kind = 'asset', total = #assets,
        mp = lists.mp, npc = lists.npc, current = model,
        mode = 'mp', dye = nil,
    }
    if model > 0 and not inList(lists.mp, model) and inList(lists.npc, model) then detail.mode = 'npc' end
    if model == 0 and #lists.mp == 0 and #lists.npc > 0 then detail.mode = 'npc' end

    local asset = model > 0 and assets[model] or nil
    if asset then
        local tex = entry.texture
        local t = type(tex) == 'table' and tex or {}
        if asset.drawable then
            local variants = type(asset.variants) == 'table' and asset.variants or {}
            detail.variants = #variants
            detail.variant = clampInt(type(tex) == 'table' and (t.palette or t.model) or tex, 1, math.max(1, #variants), 1)
            -- Same fallback the ped uses (BarberChange / ReequipAllhairstyle):
            -- no saved colour = black, never the variant's own palette tint.
            local d0 = tonumber(BARBER_DEFAULT_HAIR_TINT) or 0
            local base = t.tint0 or d0
            detail.dye = {
                tint0 = clampInt(base, 0, 255, 0),
                tint1 = clampInt(t.tint1 or base, 0, 255, 0),
                tint2 = clampInt(t.tint2 or base, 0, 255, 0),
            }
        else
            detail.variants = #asset
            detail.variant = clampInt(type(tex) == 'table' and (t.model or t.palette) or tex, 1, math.max(1, #asset), 1)
            if t.tint0 ~= nil then
                detail.dye = { tint0 = clampInt(t.tint0, 0, 255, 0), tint1 = clampInt(t.tint1, 0, 255, 0), tint2 = clampInt(t.tint2, 0, 255, 0) }
            else
                detail.dye = { tint0 = 0, tint1 = 0, tint2 = 0 }
            end
        end
    end
    return detail
end

function E.Detail(cat)
    if E.KindOf(cat) then return assetDetail(cat) end
    return nil
end

local function result(cat)
    return { ok = true, detail = E.Detail(cat), status = E.StatusPayload() }
end

-- ---------------------------------------------------------------------------

-- applying a whole look to the ped (reset all, load look, cancel)
-- ---------------------------------------------------------------------------

function E.ApplyLook(hair, overlays)
    return exclusive(function()
        local p = ped()
        RemoveAllBarber(p)
        ReequipAllhairstyle(p, hair)
        local eye = BarberResolveEyeIndex(hair, p)
        if eye > 0 then BarberApplyEyeColour(p, eye) end
        if E.showOverlays then UpdateOverlay(p, overlays) end
        return true
    end)
end

-- ---------------------------------------------------------------------------
-- mutations
-- ---------------------------------------------------------------------------

local function guard(cat, kind)
    if not E.active then return false end
    return E.KindOf(cat) == kind
end

function E.SetStyle(cat, index)
    if not guard(cat, 'asset') then return { ok = false } end
    local assets = BarberCore.AssetList(E.gender, cat)
    index = clampInt(index, 0, #assets, 0)
    exclusive(function()
        BarberChange(index, cat, 'model')
        local clean = BarberCore.FreeHair(E.gender, BarberHairCache, E.oldHair)
        BarberHairCache[cat] = clean[cat]
        ReequipAllhairstyle(ped(), { [cat] = clean[cat] })
    end)
    BarberPlaySound('Amount_Increase', 'HUD_Donate_Sounds')
    return result(cat)
end


function E.SetDye(cat, t0, t1, t2)
    if (cat ~= 'hair' and cat ~= 'beard') or not guard(cat, 'asset') then return { ok = false } end
    local entry = entryOf(cat)
    local model = tonumber(entry.model) or 0
    if model <= 0 then return { ok = false } end
    t0 = clampInt(t0, 0, 255, 0)
    t1, t2 = t0, t0

    exclusive(function()
        local p = ped()
        local asset = BarberAssets[E.gender][cat][model]
        if type(entry.texture) ~= 'table' then
            if asset and asset.drawable then
                entry.texture = { palette = clampInt(entry.texture, 1, 64, 1) }
            else
                entry.texture = { model = clampInt(entry.texture, 1, 64, 1) }
            end
        end
        entry.texture.tint0, entry.texture.tint1, entry.texture.tint2 = t0, t1, t2

        if asset and asset.drawable then
            local variants = type(asset.variants) == 'table' and asset.variants or {}
            local variant = variants[tonumber(entry.texture.palette) or 1] or variants[1] or {}
            UpdateCustomhairstyle(p, asset.drawable, variant.albedo, variant.normal, variant.material,
                HAIR_DYE_TINT, t0, t1, t2)
        else
            -- Component-based beards may still be streaming. Reuse the restore
            -- path, which waits for the component before applying its tint.
            ReequipAllhairstyle(p, { [cat] = entry })
        end
    end)
    BarberPlaySound('SELECT', 'HUD_PLAYER_MENU')
    return result(cat)
end

-- ---------------------------------------------------------------------------
-- reset / clear
-- ---------------------------------------------------------------------------

local function oldEntry(cat)
    local e = E.oldHair[cat]
    if type(e) == 'table' and (tonumber(e.model) or 0) > 0 then return BarberDeepcopy(e) end
    return { model = 0, texture = 0 }
end


function E.ResetCategory(cat)
    local kind = E.KindOf(cat)
    if not E.active or not kind then return { ok = false } end

    if kind == 'asset' then
        local old = oldEntry(cat)
        exclusive(function()
            BarberChange(tonumber(old.model) or 0, cat, 'model')
            if old.model > 0 then
                BarberHairCache[cat] = old
                ReequipAllhairstyle(ped(), { [cat] = old })
            end
        end)
    end
    BarberPlaySound('BACK', 'HUD_PLAYER_MENU')
    return result(cat)
end

function E.ResetAll()
    if not E.active then return { ok = false } end
    BarberHairCache = zeroFill(E.oldHair)
    BarberOverlayLayers = BarberDeepcopy(E.oldOverlays)
    E.ApplyLook(BarberHairCache, nil)
    BarberPlaySound('BACK', 'HUD_PLAYER_MENU')
    return { ok = true, status = E.StatusPayload() }
end

--- Remove the selected hair or beard style.
function E.ClearGroup(groupId)
    if not E.active then return { ok = false } end
    local group
    for _, g in ipairs(GROUPS) do if g.id == groupId then group = g end end
    if not group then return { ok = false } end

    exclusive(function()
        for _, cat in ipairs(group.cats) do
            if E.KindOf(cat) and (tonumber(entryOf(cat).model) or 0) > 0 then
                BarberChange(0, cat, 'model')
            end
        end
    end)
    BarberPlaySound('BACK', 'HUD_PLAYER_MENU')
    return { ok = true, status = E.StatusPayload() }
end

-- ---------------------------------------------------------------------------
-- session payloads
-- ---------------------------------------------------------------------------

function E.OpenPayload(shopName)
    return {
        gender = E.gender,
        creator = BarberCreatorMode == true,
        shop = shopName,
        groups = E.Groups(),
        status = E.StatusPayload(),
    }
end

--- Loads server session data into the editor and prepares the ped.
function E.Begin(session)
    local p = ped()
    E.gender = IsPedMale(p) and 'male' or 'female'
    BarberSelectedGender = E.gender
    BarberCore.EnsureAssets()

    local hair = BarberCore.CleanHair(E.gender, session.hair)
    if next(hair) == nil and type(CaptureCurrentJRSBarber) == 'function' then
        local ok, captured = pcall(CaptureCurrentJRSBarber, p)
        if ok and type(captured) == 'table' then hair = BarberCore.CleanHair(E.gender, captured) end
    end
    local overlays = BarberCore.CleanOverlays(session.overlays)

    E.oldHair, E.oldOverlays = hair, overlays
    E.exists = session.exists == true
    E.money = tonumber(session.money) or 0
    
    BarberHairCache = zeroFill(hair)
    BarberOverlayLayers = BarberDeepcopy(overlays)

    E.showOverlays = GetHead(p) ~= 0
    if E.showOverlays then
        BarberActualAlbedo = nil
        Callback.triggerServer('jrs_barber:GetCharSkinTone', function(albedo)
            BarberActualAlbedo = albedo
        end, IsPedMale(p))
        WaitForBarberAlbedo(p, 1500)
    end
    E.active = true
end

function E.End()
    E.active = false
end

-- ---------------------------------------------------------------------------
-- purchase
-- ---------------------------------------------------------------------------

function E.CurrentCleanLook()
    return BarberCore.FreeHair(E.gender, BarberHairCache, E.oldHair), BarberCore.CleanOverlays(E.oldOverlays)
end

local function adopt(hair, overlays)
    E.oldHair = BarberCore.CleanHair(E.gender, hair)
    E.oldOverlays = BarberCore.CleanOverlays(overlays)
    E.exists = true
end

function E.Purchase()
    if not E.active then return { ok = false, reason = 'busy' } end
    local hair, overlays = E.CurrentCleanLook()
    local expected = E.Quote()
    local res = serverCall('jrs_barber:Purchase', 0, hair, overlays, expected, nil, BarberCreatorMode == true)
    local r = res and res[1]
    if type(r) ~= 'table' then return { ok = false, reason = 'timeout' } end
    if r.ok ~= true then
        return { ok = false, reason = tostring(r.reason or 'error'), total = tonumber(r.total) }
    end

    -- Show exactly what the server stored.
    adopt(r.hair, r.overlays)
    BarberHairCache = zeroFill(E.oldHair)
    BarberOverlayLayers = BarberDeepcopy(E.oldOverlays)
    E.ApplyLook(BarberHairCache, nil)
    BarberPlaySound('PURCHASE', 'Ledger_Sounds')
    return { ok = true, total = tonumber(r.total) or 0 }
end

--- Puts the stored look back on the ped (cancel / close without paying).
function E.RevertToStored()
        return E.ApplyLook(zeroFill(E.oldHair), E.oldOverlays)
end
