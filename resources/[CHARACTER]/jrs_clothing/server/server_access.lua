-- jrs_clothing server security helpers.
-- One namespace table (JRSClothingSrv) instead of loose globals. Loaded before
-- database.lua / callbacks.lua / server.lua.
-- Shared globals (read by other files of this resource): JRSClothingSrv

JRSClothingSrv = JRSClothingSrv or {}
local S = JRSClothingSrv

-- ---------------------------------------------------------------------------
-- Per-player token buckets
-- ---------------------------------------------------------------------------
local buckets = {}          -- [src][key] = { tokens, last }
local lastAbuseLog = {}     -- [src] = gametimer of the last printed abuse line

local function limitsFor(kind)
    local cfg = ClothingConfig and ClothingConfig.RateLimits or {}
    local entry = cfg[kind] or {}
    return math.max(1, tonumber(entry.burst) or 4), math.max(10, tonumber(entry.interval) or 300)
end

--- true when `src` may perform `key` now. `kind` is a ClothingConfig.RateLimits name.
function S.Allow(src, key, kind)
    src = tonumber(src)
    if not src or src <= 0 then return false end
    local burst, interval = limitsFor(kind or 'Event')
    local now = GetGameTimer()
    local perPlayer = buckets[src]
    if not perPlayer then perPlayer = {}; buckets[src] = perPlayer end
    local bucket = perPlayer[key]
    if not bucket then
        bucket = { tokens = burst, last = now }
        perPlayer[key] = bucket
    end
    local gained = (now - bucket.last) / interval
    if gained > 0 then
        bucket.tokens = math.min(burst, bucket.tokens + gained)
        bucket.last = now
    end
    if bucket.tokens >= 1 then
        bucket.tokens = bucket.tokens - 1
        return true
    end
    -- Throttled: at most one console line per player every 10 s.
    if (lastAbuseLog[src] or 0) + 10000 < now then
        lastAbuseLog[src] = now
        print(('[jrs_clothing] rate limit hit: player %s action %s'):format(tostring(src), tostring(key)))
    end
    return false
end

function S.ClearPlayer(src)
    src = tonumber(src)
    if not src then return end
    buckets[src] = nil
    lastAbuseLog[src] = nil
    if S.OnPlayerGone then
        for _, fn in ipairs(S.OnPlayerGone) do pcall(fn, src) end
    end
end

S.OnPlayerGone = S.OnPlayerGone or {}

AddEventHandler('playerDropped', function()
    S.ClearPlayer(source)
end)

-- A reused server id must never inherit a previous player's bucket.
AddEventHandler('playerJoining', function()
    local src = tonumber(source)
    if src then buckets[src] = nil; lastAbuseLog[src] = nil end
end)

-- ---------------------------------------------------------------------------
-- Scalar validators
-- ---------------------------------------------------------------------------
function S.ToInt(value, minimum, maximum)
    local number = tonumber(value)
    if not number or number ~= number or number == math.huge or number == -math.huge then return nil end
    if number ~= math.floor(number) then return nil end
    if minimum and number < minimum then return nil end
    if maximum and number > maximum then return nil end
    return math.floor(number)
end

--- Outfit ids are SQL strings. Generated ids are numeric; creator ids look like
--- "creator_default_12". Only [%w_-] up to 32 chars is ever accepted.
function S.CleanOutfitId(value)
    if type(value) == 'number' then
        if value ~= value or value < 0 or value > 2147483647 or value ~= math.floor(value) then return nil end
        return tostring(math.floor(value))
    end
    if type(value) ~= 'string' or value == '' or #value > 32 then return nil end
    if not value:match('^[%w_%-]+$') then return nil end
    return value
end

--- Outfit name: UTF-8 valid, trimmed, no control / bidi override characters,
--- no angle brackets, length within ClothingConfig bounds (in characters).
function S.CleanName(value)
    if type(value) ~= 'string' or #value > 256 then return nil end
    local text = value
    text = text:gsub('%c', ' ')
    text = text:gsub('\226\128[\170-\174]', '')       -- U+202A..202E bidi embeddings/overrides
    text = text:gsub('\226\129[\166-\169]', '')       -- U+2066..2069 bidi isolates
    text = text:gsub('\226\128[\139-\143]', '')       -- U+200B..200F zero width / marks
    text = text:gsub('[<>`]', '')
    text = text:gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    local length = utf8.len(text)
    if not length then return nil end
    local minimum = tonumber(ClothingConfig.OutfitNameMinLength) or 2
    local maximum = tonumber(ClothingConfig.OutfitNameMaxLength) or 32
    if length < minimum or length > maximum then return nil end
    return text
end

--- Payload size guard for JSON strings that arrive from a client.
function S.DecodeJson(text, maxBytes)
    if type(text) ~= 'string' or text == '' or #text > (maxBytes or 65536) then return nil end
    local ok, decoded = pcall(json.decode, text)
    if not ok or type(decoded) ~= 'table' then return nil end
    return decoded
end

-- ---------------------------------------------------------------------------
-- Player facts the client cannot choose
-- ---------------------------------------------------------------------------
local MALE_MODEL = GetHashKey('mp_male')
local FEMALE_MODEL = GetHashKey('mp_female')

--- 'male' / 'female' from the player's real ped model, or nil when unknown.
function S.PlayerGender(src)
    src = tonumber(src)
    if not src then return nil end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return nil end
    local model = GetEntityModel(ped)
    if model == MALE_MODEL then return 'male' end
    if model == FEMALE_MODEL then return 'female' end
    return nil
end

-- ---------------------------------------------------------------------------
-- Clothing payload sanitising + catalogue validation
-- ---------------------------------------------------------------------------
local function cleanScalar(value)
    local t = type(value)
    if t == 'number' then
        if value ~= value or value == math.huge or value == -math.huge then return nil end
        if value > 4294967295 or value < -4294967296 then return nil end
        return value
    elseif t == 'boolean' then
        return value
    elseif t == 'string' then
        if #value > 64 then return nil end
        return value
    end
    return nil
end

--- Structural clean: { category = { model = n, texture = n | {..} } } only.
--- No catalogue knowledge here. Returns nil for non-tables.
function S.SanitizeShape(payload)
    if type(payload) ~= 'table' then return nil end
    local clean, count = {}, 0
    for category, entry in pairs(payload) do
        local key = tostring(category or '')
        if count >= 256 then break end
        if #key > 0 and #key <= 64 and key:match('^[%w_%-]+$') and type(entry) == 'table' then
            local out = {}
            for field, value in pairs(entry) do
                local fname = tostring(field or '')
                if #fname <= 32 and fname:match('^[%w_]+$') then
                    if fname == 'texture' and type(value) == 'table' then
                        local tex = {}
                        for tk, tv in pairs(value) do
                            local tname = tostring(tk or '')
                            if #tname <= 32 and tname:match('^[%w_]+$') then
                                tex[tname] = cleanScalar(tv)
                            end
                        end
                        out.texture = tex
                    else
                        out[fname] = cleanScalar(value)
                    end
                end
            end
            if out.model ~= nil and type(out.model) ~= 'number' then out.model = tonumber(out.model) or 0 end
            clean[key] = out
            count = count + 1
        end
    end
    return clean
end

local function variantCount(asset)
    if type(asset) ~= 'table' then return 0 end
    if asset.drawable then
        return type(asset.variants) == 'table' and #asset.variants or 0
    end
    return #asset
end

local function clampTint(value)
    local number = tonumber(value)
    if not number or number ~= number then return 0 end
    number = math.floor(number)
    if number < 0 then return 0 end
    if number > 255 then return 255 end
    return number
end

--- Validate one entry against a gender's catalogue. Returns the cleaned entry,
--- or nil when the model is not a real item for that gender.
local function validateEntry(gender, category, entry, lawCheck)
    local assets = ClothingAssets and ClothingAssets[gender] and ClothingAssets[gender][category]
    if type(assets) ~= 'table' then return nil end
    local model = S.ToInt(entry.model, 1, #assets)
    if not model then return nil end
    local asset = assets[model]
    if type(asset) ~= 'table' then return nil end
    if lawCheck and IsClothingAssetAllowed and not IsClothingAssetAllowed(gender, category, model) then
        return nil
    end

    local out = {}
    for field, value in pairs(entry) do
        if field ~= 'model' and field ~= 'texture' then out[field] = value end
    end
    out.model = model

    local variants = variantCount(asset)
    local texture = entry.texture
    if asset.drawable then
        local palette = type(texture) == 'table' and tonumber(texture.palette or texture.model) or tonumber(texture)
        palette = palette and math.floor(palette) or 1
        if palette < 1 or palette > variants then palette = 1 end
        if lawCheck and IsClothingVariantAllowed and not IsClothingVariantAllowed(gender, category, model, palette) then
            palette = (GetFirstAllowedClothingVariantIndex and GetFirstAllowedClothingVariantIndex(gender, category, model)) or 1
        end
        local tex = { palette = palette }
        if type(texture) == 'table' then
            tex.tint0, tex.tint1, tex.tint2 = clampTint(texture.tint0), clampTint(texture.tint1), clampTint(texture.tint2)
        end
        out.texture = tex
    else
        local index = type(texture) == 'table' and tonumber(texture.palette or texture.model) or tonumber(texture)
        index = index and math.floor(index) or 1
        if index < 1 or index > variants then index = 1 end
        if lawCheck and IsClothingVariantAllowed and not IsClothingVariantAllowed(gender, category, model, index) then
            index = (GetFirstAllowedClothingVariantIndex and GetFirstAllowedClothingVariantIndex(gender, category, model)) or 1
        end
        if type(texture) == 'table' then
            out.texture = { palette = index, tint0 = clampTint(texture.tint0), tint1 = clampTint(texture.tint1), tint2 = clampTint(texture.tint2) }
        else
            out.texture = index
        end
    end
    return out
end

--- Shape-sanitise `payload`, then make every non-zero model a real catalogue
--- item. Invalid pieces become { model = 0, texture = 0 }.
--- gender: 'male' / 'female' / nil (nil accepts a piece valid for either).
--- opts.law: also apply the law-clothing filter (shop purchases).
--- returns cleaned, droppedCount, keptCount   (nil when the payload is not a table)
function S.ValidateClothes(payload, gender, opts)
    local shaped = S.SanitizeShape(payload)
    if not shaped then return nil, 0, 0 end
    local lawCheck = type(opts) == 'table' and opts.law == true
    local dropped, kept = 0, 0
    for category, entry in pairs(shaped) do
        if category == 'bodies_upper' or category == 'bodies_lower' then
            local limit = 0
            for _, g in ipairs(gender and { gender } or { 'male', 'female' }) do
                local assets = ClothingAssets and ClothingAssets[g] and ClothingAssets[g][category]
                local states = WearableStates and WearableStates[g] and WearableStates[g][category]
                limit = math.max(limit, (type(assets) == 'table' and #assets or 0) + (type(states) == 'table' and #states or 0))
            end
            local model = S.ToInt(entry.model, 0, limit)
            if not model then
                shaped[category] = { model = 0, texture = 0 }
                dropped = dropped + 1
            else
                entry.model = model
            end
        else
            local model = tonumber(entry.model) or 0
            if model > 0 then
                local cleaned
                for _, g in ipairs(gender and { gender } or { 'male', 'female' }) do
                    cleaned = validateEntry(g, category, entry, lawCheck)
                    if cleaned then break end
                end
                if cleaned then
                    shaped[category] = cleaned
                    kept = kept + 1
                else
                    shaped[category] = { model = 0, texture = 0 }
                    dropped = dropped + 1
                end
            else
                entry.model = 0
            end
        end
    end
    return shaped, dropped, kept
end

-- Restrict new purchases while retaining colours already stored for this owner.
function S.FreeSelection(payload, gender, baseline)
    local clothes, dropped, kept = S.ValidateClothes(payload, gender, { law = true })
    if not clothes then return nil, dropped, kept end
    local old = S.ValidateClothes(baseline or {}, gender)
    return JRSClothingFree.Selection(gender, clothes, old), dropped, kept
end

-- ---------------------------------------------------------------------------
-- Audit log (+ optional webhook)
-- ---------------------------------------------------------------------------
local webhookQueue, webhookBusy = {}, false

local function webhookUrl()
    local url = type(ClothingServerConfig) == 'table' and ClothingServerConfig.AuditWebhook or nil
    if type(url) ~= 'string' or url == '' then return nil end
    if not url:match('^https://[%w%.%-]+/api/webhooks/') then return nil end
    return url
end

local function flushWebhook()
    if webhookBusy then return end
    webhookBusy = true
    CreateThread(function()
        local interval = tonumber(ClothingServerConfig and ClothingServerConfig.WebhookIntervalMs) or 2500
        local sent = 0
        while #webhookQueue > 0 and sent < 20 do
            local body = table.remove(webhookQueue, 1)
            local url = webhookUrl()
            if not url then break end
            PerformHttpRequest(url, function() end, 'POST', body, { ['Content-Type'] = 'application/json' })
            sent = sent + 1
            Wait(interval)
        end
        webhookQueue = {}
        webhookBusy = false
    end)
end

local function safeText(value, limit)
    local text = tostring(value or '')
    text = text:gsub('[%c]', ' '):gsub('@', '@\226\128\139')
    if #text > limit then text = text:sub(1, limit) end
    return text
end

--- Record a purchase / destructive action. Never raises.
--- detail: short table, JSON-encoded and truncated to 1000 bytes.
function S.Audit(src, charid, action, amount, outfitId, detail)
    local cfg = ClothingConfig and ClothingConfig.Audit
    if type(cfg) == 'table' and cfg.Enabled == false then return end
    action = safeText(action, 32)
    local identifier
    pcall(function() identifier = GetPlayerIdentifierByType(tonumber(src), 'license') or GetPlayerIdentifier(tonumber(src), 0) end)
    local encoded = ''
    if type(detail) == 'table' then
        local ok, text = pcall(json.encode, detail)
        if ok and type(text) == 'string' then encoded = text:sub(1, 1000) end
    end
    amount = tonumber(amount) or 0

    CreateThread(function()
        pcall(function()
            if JRSClothingDatabaseReady ~= true then return end
            MySQL.insert.await(
                'INSERT INTO jrs_clothing_audit (charid, identifier, action, amount, outfit_id, detail) VALUES (?, ?, ?, ?, ?, ?)',
                { tonumber(charid), identifier and safeText(identifier, 64) or nil, action, amount,
                  outfitId and safeText(outfitId, 50) or nil, encoded ~= '' and encoded or nil })
        end)
    end)

    if webhookUrl() then
        local ok, body = pcall(json.encode, {
            username = 'jrs_clothing',
            allowed_mentions = { parse = {} },
            embeds = { {
                title = 'Clothing: ' .. action,
                color = 8421504,
                fields = {
                    { name = 'Character', value = safeText(charid, 20), inline = true },
                    { name = 'Amount', value = ('$%.2f'):format(amount), inline = true },
                    { name = 'Outfit', value = safeText(outfitId or '-', 50), inline = true },
                    { name = 'Detail', value = safeText(encoded ~= '' and encoded or '-', 900), inline = false },
                },
            } },
        })
        if ok and body and #webhookQueue < 40 then
            webhookQueue[#webhookQueue + 1] = body
            flushWebhook()
        end
    end
end
