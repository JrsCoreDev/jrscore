-- jrs_core Character server runtime
-- Consolidated character lifecycle, database, callback, creator, barber, and aging logic.
-- Each former module is isolated in a do/end block so local variables keep their original scope.
--
-- Server features: payload validation, per-player locks, audit log, soft delete,
-- appearance history, identity rules, slot overrides, config validation.
-- Nothing in this file may trust client supplied identifiers, coordinates, prices
-- or item data: the client only ever names a character id, and ownership is
-- re-checked against the database every time.

-- Names shared between the module blocks below. They are declared here, at
-- chunk scope, so the environment stays clean (no global leaks) while every
-- block can still see them.
local Callback = {}
local printconsole
local jrsCore, Inventory
local GetCharIdentifier, GetCharGroup
local PutPlayerinInstance, RemovePlayerFromInstance
local GenerateJRSBarberOutfitId, ResolveJRSBarberOutfitId
local BuildJRSBaseSkin, BuildCreatorPedDataFromLegacy, ResolveCreatorPedData
local CreateNewCharacter
local CFG                      -- validated server configuration (see JRSBuildConfig)
local JRSAudit                 -- structured audit log
local JRSSnapshotAppearance    -- appearance history (assigned in the integration block)
local JRSIsSoftDeleted         -- assigned in the integration block
local JRSSelectorPictures      -- assigned in the integration block

-- Which optional tables exist (set by the schema bootstrap).
local JRSSchema = { softDelete = false, history = false, audit = false, ready = false, core = false }
local JRSSchemaWait, JRSRunIdempotentAlter   -- assigned by the auto-migration block

-- Creation trace: one console line per hop of the character creation pipeline
-- (player source + result). Off by default; turn on with Config.Debug = true
-- (or Config.CreationTrace = true) in config/config.lua.
local function JRSCreateTrace(step, src, ...)
    local cfg = type(Config) == 'table' and Config or {}
    if cfg.Debug ~= true and cfg.CreationTrace ~= true then return end
    local parts = {}
    for i = 1, select('#', ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    print(('^5[jrs_character][create-trace]^7 src=%s step=%s %s'):format(tostring(src), tostring(step), table.concat(parts, ' ')))
end

-- Verbose diagnostics (non-error). Silent unless Config.Debug = true.
local function JRSDebug(message, ...)
    if type(Config) ~= 'table' or Config.Debug ~= true then return end
    print(('^5[jrs_character][debug]^7 ' .. tostring(message)):format(...))
end

-- Lightweight server-side abuse protection. NUI/client state is never trusted as
-- an authorization boundary; sensitive character operations are revalidated here.
local jrsSecurityBuckets = {}
local jrsCreatorEditSessions = {}
local jrsAdminSelectorSessions = {}
local jrsAdminSelectorCounter = 0
local jrsPlayerState = {}       -- per-player locks / small flags, removed on playerDropped

-- Functions inside exports.jrs_core:getCoreApi() arrive as callable funcref
-- tables, so type(fn) == 'function' is false for them. Checking that way made
-- the admin reselect unload return silently and the selector never opened.
local function JRSIsCallable(fn)
    if type(fn) == 'function' then return true end
    if type(fn) ~= 'table' then return false end
    local mt = getmetatable(fn)
    return type(mt) == 'table' and mt.__call ~= nil
end

local function JRSPlayerConnected(src)
    src = tonumber(src)
    return src ~= nil and src > 0 and GetPlayerName(src) ~= nil
end

-- ============================================================================
-- Text helpers (UTF-8 safe)
-- ============================================================================

local function JRSStripInvalidUtf8(textValue)
    local parts, pos = {}, 1
    while pos <= #textValue do
        local _, badPos = utf8.len(textValue, pos)
        if not badPos then
            parts[#parts + 1] = textValue:sub(pos)
            break
        end
        parts[#parts + 1] = textValue:sub(pos, badPos - 1)
        pos = badPos + 1
    end
    return table.concat(parts)
end

-- Invisible / direction-override code points used to spoof names.
local function isInvisibleCodepoint(cp)
    return (cp >= 0x200B and cp <= 0x200F) or (cp >= 0x202A and cp <= 0x202E)
        or (cp >= 0x2060 and cp <= 0x206F) or cp == 0xFEFF or cp == 0x00AD
        or cp == 0x180E or (cp >= 0xFFF0 and cp <= 0xFFFF)
end

-- Normalises free text: valid UTF-8 only, control and invisible characters
-- removed (tab/newline become a space), spaces collapsed, trimmed, then cut to
-- `maxLength` CHARACTERS (a byte cut splits Arabic letters into invalid UTF-8,
-- which a strict utf8mb4 column rejects and aborts the save).
local function JRSCleanText(value, maxLength)
    local textValue = value
    if type(textValue) == 'number' then textValue = tostring(textValue) end
    if type(textValue) ~= 'string' then return '' end
    if #textValue > 65536 then textValue = textValue:sub(1, 65536) end
    textValue = JRSStripInvalidUtf8(textValue)

    local out, count = {}, 0
    local limit = math.max(1, math.floor(tonumber(maxLength) or 128))
    local lastWasSpace = true
    for _, cp in utf8.codes(textValue) do
        if cp == 9 or cp == 10 or cp == 13 or cp == 32 or cp == 0x00A0 or cp == 0x3000 then
            if not lastWasSpace then
                out[#out + 1] = ' '
                count = count + 1
                lastWasSpace = true
            end
        elseif cp < 32 or cp == 127 or (cp >= 128 and cp < 160) or isInvisibleCodepoint(cp) then
            -- dropped
        else
            out[#out + 1] = utf8.char(cp)
            count = count + 1
            lastWasSpace = false
        end
        if count >= limit then break end
    end
    local result = table.concat(out)
    result = result:gsub('%s+$', '')
    return result
end

-- ============================================================================
-- Starter outfit validation. The outfit is built on the SERVER from
-- Config.StarterOutfit (never from client data) and every entry is checked
-- against jrs_clothing's own asset tables: category known, model index exists
-- and has variants, texture index inside the variant list. Invalid entries are
-- dropped (with a console line); if nothing survives the built-in default set is
-- used, so a character is never saved nude because of a typo in the config.
-- ============================================================================
local jrsClothingAssets, jrsClothingAssetsTried

local function JRSLoadClothingAssets()
    if jrsClothingAssetsTried then return jrsClothingAssets end
    jrsClothingAssetsTried = true
    local okRead, source = pcall(LoadResourceFile, 'jrs_clothing', 'shared/clothing/assets.lua')
    if not okRead or type(source) ~= 'string' or source == '' then return nil end
    local env = {}
    local chunk = load(source, '@jrs_clothing/assets.lua', 't', env)
    if not chunk then return nil end
    local okRun = pcall(chunk)
    local tbl = okRun and env.ClothingAssets or nil
    if type(tbl) == 'table' and type(tbl.male) == 'table' and type(tbl.female) == 'table' then
        jrsClothingAssets = tbl
    end
    return jrsClothingAssets
end

-- Returns a cleaned copy of `outfit` (only valid entries) and how many were dropped.
local function JRSValidateStarterOutfit(outfit, gender)
    local assets = JRSLoadClothingAssets()
    local sex = (gender == 'Female' or gender == 'female') and 'female' or 'male'
    local clean, dropped = {}, 0
    for category, item in pairs(type(outfit) == 'table' and outfit or {}) do
        local ok = false
        if type(category) == 'string' and #category <= 48 and category:match('^[%w_]+$') and type(item) == 'table' then
            local model, texture = math.floor(tonumber(item.model) or 0), math.floor(tonumber(item.texture) or 1)
            if assets then
                local list = type(assets[sex]) == 'table' and assets[sex][category] or nil
                local entry = type(list) == 'table' and list[model] or nil
                local variants = type(entry) == 'table' and entry.variants or nil
                if type(variants) == 'table' and #variants >= 1 and texture >= 1 and texture <= #variants then
                    ok = true
                end
            else
                -- assets unreadable (resource missing): accept sane numbers only
                ok = model >= 1 and model <= 5000 and texture >= 1 and texture <= 200
            end
            if ok then clean[category] = { model = model, texture = texture } end
        end
        if not ok then
            dropped = dropped + 1
            print(('^3[jrs_character] starter outfit entry dropped: %s^7'):format(tostring(category)))
        end
    end
    return clean, dropped
end

-- Server-built starter outfit for a sex / seed / city, validated.
local function JRSBuildStarterOutfit(gender, seed, cityKey)
    local picked = GetDiverseStarterClothing(gender, seed, cityKey)
    local clean, dropped = JRSValidateStarterOutfit(picked, gender)
    if next(clean) == nil or dropped > 0 then
        -- config produced nothing usable: fall back to the built-in set
        local savedEnabled = Config.StarterOutfit and Config.StarterOutfit.Enabled
        if type(Config.StarterOutfit) == 'table' then Config.StarterOutfit.Enabled = false end
        clean = JRSValidateStarterOutfit(GetDiverseStarterClothing(gender, seed, nil), gender)
        if type(Config.StarterOutfit) == 'table' then Config.StarterOutfit.Enabled = savedEnabled end
    end
    return clean
end

-- ============================================================================
-- Client payload limits
-- ============================================================================

-- Walks a client supplied value iteratively (no recursion, no cycles from
-- msgpack) and rejects anything outside depth / node / string bounds, non
-- finite numbers and non data types. Returns ok, reason.
local function JRSTableWithinLimits(value, maxDepth, maxNodes, maxString)
    if type(value) ~= 'table' then return false, 'not_table' end
    local limits = CFG and CFG.limits or {}
    maxDepth = maxDepth or limits.maxDepth or 12
    maxNodes = maxNodes or limits.maxNodes or 20000
    maxString = maxString or limits.maxStringLength or 8192

    local nodes = 0
    local stack, depths, top = { value }, { 1 }, 1
    while top > 0 do
        local current, depth = stack[top], depths[top]
        stack[top], depths[top] = nil, nil
        top = top - 1
        if depth > maxDepth then return false, 'too_deep' end
        for k, v in pairs(current) do
            nodes = nodes + 1
            if nodes > maxNodes then return false, 'too_many_nodes' end
            local kt = type(k)
            if kt == 'string' then
                if #k > 128 then return false, 'key_too_long' end
            elseif kt ~= 'number' then
                return false, 'bad_key'
            end
            local vt = type(v)
            if vt == 'string' then
                if #v > maxString then return false, 'string_too_long' end
            elseif vt == 'number' then
                if v ~= v or v == math.huge or v == -math.huge then return false, 'bad_number' end
            elseif vt == 'table' then
                top = top + 1
                stack[top], depths[top] = v, depth + 1
            elseif vt == 'vector2' or vt == 'vector3' or vt == 'vector4' or vt == 'quaternion' then
                -- Native vectors (the spawn book sends coords as vector3). They are
                -- plain numbers, never persisted: the key whitelists drop them.
            elseif vt ~= 'boolean' then
                return false, 'bad_value'
            end
        end
    end
    return true
end

local function JRSJsonWithinLimit(value, maxBytes)
    if type(value) ~= 'table' then return false end
    if not JRSTableWithinLimits(value) then return false end
    local ok, encoded = pcall(json.encode, value)
    if not ok or type(encoded) ~= 'string' then return false end
    local cap = tonumber(maxBytes) or (CFG and CFG.limits and CFG.limits.maxJsonBytes) or 262144
    return #encoded <= math.max(1024, math.floor(cap))
end

-- Keeps only the listed keys of a client table (unexpected keys are dropped,
-- never copied into server state or the database).
local function JRSPickKeys(source, allowed)
    local picked = {}
    if type(source) ~= 'table' then return picked end
    for key in pairs(allowed) do
        if source[key] ~= nil then picked[key] = source[key] end
    end
    return picked
end

-- Finite number inside [lo, hi] or nil.
local function JRSNumberInRange(value, lo, hi)
    local n = tonumber(value)
    if n == nil or n ~= n or n == math.huge or n == -math.huge then return nil end
    if n < lo or n > hi then return nil end
    return n
end

-- Positive integer database id or nil.
local function JRSCharId(value)
    local n = JRSNumberInRange(value, 1, 2147483647)
    if not n or n ~= math.floor(n) then return nil end
    return math.floor(n)
end

-- ============================================================================
-- Identity validation (names, nickname, occupation, banned words)
-- ============================================================================

local function isLatinLetter(cp)
    return (cp >= 65 and cp <= 90) or (cp >= 97 and cp <= 122)
        or (cp >= 0xC0 and cp <= 0x24F and cp ~= 0xD7 and cp ~= 0xF7)
        or (cp >= 0x1E00 and cp <= 0x1EFF)
end

local function isArabicLetter(cp)
    return (cp >= 0x0620 and cp <= 0x064A) or (cp >= 0x0671 and cp <= 0x06D3)
        or (cp >= 0x06FA and cp <= 0x06FF) or (cp >= 0x0750 and cp <= 0x076D)
end

local function isDigitCp(cp)
    return (cp >= 48 and cp <= 57) or (cp >= 0x0660 and cp <= 0x0669)
end

-- Folds a code point to a comparable ASCII/Arabic base letter (or nil to drop it).
local latin1Fold = {}
do
    local function range(a, b, ch) for cp = a, b do latin1Fold[cp] = ch end end
    range(0xC0, 0xC5, 'a'); range(0xE0, 0xE5, 'a'); latin1Fold[0xC6] = 'ae'; latin1Fold[0xE6] = 'ae'
    latin1Fold[0xC7] = 'c'; latin1Fold[0xE7] = 'c'
    range(0xC8, 0xCB, 'e'); range(0xE8, 0xEB, 'e')
    range(0xCC, 0xCF, 'i'); range(0xEC, 0xEF, 'i')
    latin1Fold[0xD0] = 'd'; latin1Fold[0xF0] = 'd'; latin1Fold[0xD1] = 'n'; latin1Fold[0xF1] = 'n'
    range(0xD2, 0xD6, 'o'); range(0xF2, 0xF6, 'o'); latin1Fold[0xD8] = 'o'; latin1Fold[0xF8] = 'o'
    range(0xD9, 0xDC, 'u'); range(0xF9, 0xFC, 'u')
    latin1Fold[0xDD] = 'y'; latin1Fold[0xFD] = 'y'; latin1Fold[0xFF] = 'y'; latin1Fold[0xDF] = 'ss'
end

local arabicFold = {
    [0x0623] = (JRS_AR.text_be0fa08bb8f12a37), [0x0625] = (JRS_AR.text_be0fa08bb8f12a37), [0x0622] = (JRS_AR.text_be0fa08bb8f12a37), [0x0671] = (JRS_AR.text_be0fa08bb8f12a37),
    [0x0649] = (JRS_AR.text_68a74b81692467b8), [0x0629] = (JRS_AR.text_517d335897807109), [0x0624] = (JRS_AR.text_6245b4d08f3f2a99), [0x0626] = (JRS_AR.text_68a74b81692467b8),
}
local leetFold = { ['0'] = 'o', ['1'] = 'i', ['3'] = 'e', ['4'] = 'a', ['5'] = 's', ['7'] = 't', ['@'] = 'a', ['$'] = 's' }

-- Letters only, lower-cased, accents removed, leetspeak undone.
local function JRSFoldForMatching(text)
    text = JRSStripInvalidUtf8(tostring(text or ''))
    local out = {}
    for _, cp in utf8.codes(text) do
        if cp < 128 then
            local ch = string.char(cp):lower()
            if leetFold[ch] then
                out[#out + 1] = leetFold[ch]
            elseif ch:match('%a') then
                out[#out + 1] = ch
            end
        elseif latin1Fold[cp] then
            out[#out + 1] = latin1Fold[cp]
        elseif arabicFold[cp] then
            out[#out + 1] = arabicFold[cp]
        elseif isLatinLetter(cp) or isArabicLetter(cp) then
            out[#out + 1] = utf8.char(cp)
        end
    end
    return table.concat(out)
end

local function JRSContainsBannedWord(text, bannedFolded, mode)
    if type(bannedFolded) ~= 'table' or #bannedFolded == 0 then return false end
    local raw = tostring(text or '')
    if raw == '' then return false end
    if mode == 'word' then
        local tokens = {}
        for token in raw:gmatch('[^%s%p]+') do tokens[#tokens + 1] = JRSFoldForMatching(token) end
        for _, banned in ipairs(bannedFolded) do
            for _, token in ipairs(tokens) do
                if token == banned then return true, banned end
            end
        end
        return false
    end
    local folded = JRSFoldForMatching(raw)
    if folded == '' then return false end
    for _, banned in ipairs(bannedFolded) do
        if folded:find(banned, 1, true) then return true, banned end
    end
    return false
end

-- Validates one name part. Returns cleanName, nil on success or nil, reasonCode.
local function JRSValidateNamePart(value, rules)
    local name = JRSCleanText(value, rules.maxLength * 2)
    if name == '' then return nil, 'name_required' end
    local length = utf8.len(name) or 0
    if length < rules.minLength then return nil, 'name_too_short' end
    if length > rules.maxLength then return nil, 'name_too_long' end

    local punct = rules.allowedPunctuation
    local previousKind, previousCp, run = 'start', nil, 0
    local words, wordCount = {}, 0
    local currentWord, currentScripts = {}, {}
    local function closeWord()
        if #currentWord > 0 then
            wordCount = wordCount + 1
            words[wordCount] = table.concat(currentWord)
            if not rules.allowMixedScripts and currentScripts.latin and currentScripts.arabic then
                return false
            end
        end
        currentWord, currentScripts = {}, {}
        return true
    end

    for _, cp in utf8.codes(name) do
        local ch = utf8.char(cp)
        local kind
        if isLatinLetter(cp) then
            if not rules.allowLatin then return nil, 'name_charset' end
            kind = 'letter'; currentScripts.latin = true
        elseif isArabicLetter(cp) then
            if not rules.allowArabic then return nil, 'name_charset' end
            kind = 'letter'; currentScripts.arabic = true
        elseif isDigitCp(cp) then
            if not rules.allowDigits then return nil, 'name_charset' end
            kind = 'letter'
        elseif cp == 32 then
            kind = 'space'
        elseif cp < 128 and punct:find(ch, 1, true) then
            kind = 'punct'
        else
            return nil, 'name_charset'
        end

        if kind == 'space' then
            if previousKind == 'start' or previousKind == 'space' or previousKind == 'punct' then
                return nil, 'name_format'
            end
            if not closeWord() then return nil, 'name_mixed_script' end
        elseif kind == 'punct' then
            if previousKind == 'start' or previousKind == 'space' or previousKind == 'punct' then
                return nil, 'name_format'
            end
            currentWord[#currentWord + 1] = ch
        else
            currentWord[#currentWord + 1] = ch
        end

        if cp == previousCp then run = run + 1 else run = 1 end
        if rules.maxRepeatedChars > 0 and run > rules.maxRepeatedChars then return nil, 'name_repeated' end
        previousKind, previousCp = kind, cp
    end
    if previousKind == 'punct' or previousKind == 'space' then return nil, 'name_format' end
    if not closeWord() then return nil, 'name_mixed_script' end
    if wordCount > rules.maxWords then return nil, 'name_too_many_words' end

    if rules.autoCapitalize then
        for i, word in ipairs(words) do
            if word:match('^[a-z%-\']+$') then
                words[i] = word:sub(1, 1):upper() .. word:sub(2)
            elseif #word > 1 and word:match('^[A-Z%-\']+$') then
                words[i] = word:sub(1, 1) .. word:sub(2):lower()
            end
        end
    end
    return table.concat(words, ' '), nil
end

-- ============================================================================
-- Server configuration: defaults, clamping, startup validation
-- ============================================================================

local cfgIssues = { errors = {}, warnings = {} }
local function cfgError(message) cfgIssues.errors[#cfgIssues.errors + 1] = message end
local function cfgWarn(message) cfgIssues.warnings[#cfgIssues.warnings + 1] = message end

local function cfgNumber(path, value, default, minV, maxV, integer)
    if value == nil then return default end
    local n = tonumber(value)
    if n == nil or n ~= n or n == math.huge or n == -math.huge then
        cfgError(('%s must be a number (got %s); using %s'):format(path, type(value), tostring(default)))
        return default
    end
    if integer then n = math.floor(n) end
    if minV and n < minV then
        cfgWarn(('%s = %s is below the minimum %s; using %s'):format(path, tostring(n), tostring(minV), tostring(minV)))
        n = minV
    end
    if maxV and n > maxV then
        cfgWarn(('%s = %s is above the maximum %s; using %s'):format(path, tostring(n), tostring(maxV), tostring(maxV)))
        n = maxV
    end
    return n
end

local function cfgBool(path, value, default)
    if value == nil then return default end
    if type(value) ~= 'boolean' then
        cfgError(('%s must be true or false; using %s'):format(path, tostring(default)))
        return default
    end
    return value
end

local function cfgString(path, value, default, pattern, maxLen)
    if value == nil then return default end
    if type(value) ~= 'string' or value == '' or (maxLen and #value > maxLen) or (pattern and not value:match(pattern)) then
        cfgError(('%s is not a valid value; using %s'):format(path, tostring(default)))
        return default
    end
    return value
end

local function cfgSection(path, value)
    if value == nil then return {} end
    if type(value) ~= 'table' then
        cfgError(('%s must be a table; using defaults'):format(path))
        return {}
    end
    return value
end

local function cfgStringList(path, value)
    local list = {}
    if value == nil then return list end
    if type(value) ~= 'table' then
        cfgError(('%s must be a list of strings'):format(path))
        return list
    end
    for _, item in ipairs(value) do
        if type(item) == 'string' and item ~= '' then
            list[#list + 1] = item
        else
            cfgWarn(('%s contains an entry that is not a non-empty string; ignored'):format(path))
        end
    end
    return list
end

local function JRSBuildConfig()
    local root = type(Config) == 'table' and Config or nil
    if not root then
        cfgError('Config table is missing (config/config.lua did not load)')
        root = {}
    end
    local cr = cfgSection('Config.Creator', root.Creator)
    if cr.framework ~= 'jrs_core' then
        cfgError("Config.Creator.framework must be 'jrs_core'; the character lifecycle is disabled otherwise")
    end

    local out = {}

    -- Slots ------------------------------------------------------------------
    local sl = cfgSection('Config.Creator.Slots', cr.Slots)
    local pedSlots = 0
    if type(cr.CharSelect) == 'table' and type(cr.CharSelect.pedslots) == 'table' then
        pedSlots = #cr.CharSelect.pedslots
    end
    if pedSlots <= 0 then
        cfgWarn('Config.Creator.CharSelect.pedslots is empty; the slot cap falls back to 6')
        pedSlots = 6
    end
    local hardMax = cfgNumber('Config.Creator.Slots.max', sl.max, pedSlots, 1, pedSlots, true)
    out.slots = {
        useCoreLimit = cfgBool('Config.Creator.Slots.useCoreLimit', sl.useCoreLimit, true),
        default = cfgNumber('Config.Creator.Slots.default', sl.default, 1, 1, hardMax, true),
        hardMax = hardMax,
        role = {},
        identifier = {},
    }
    if sl.role ~= nil and type(sl.role) ~= 'table' then cfgError('Config.Creator.Slots.role must be a table') end
    for group, value in pairs(type(sl.role) == 'table' and sl.role or {}) do
        out.slots.role[tostring(group)] = cfgNumber('Config.Creator.Slots.role.' .. tostring(group), value, nil, 1, hardMax, true)
    end
    if sl.identifier ~= nil and type(sl.identifier) ~= 'table' then cfgError('Config.Creator.Slots.identifier must be a table') end
    for id, value in pairs(type(sl.identifier) == 'table' and sl.identifier or {}) do
        id = tostring(id)
        if id:find(':', 1, true) then
            local n = cfgNumber('Config.Creator.Slots.identifier.' .. id, value, nil, 1, hardMax, true)
            if n then out.slots.identifier[id:lower()] = n end
        else
            cfgError(('Config.Creator.Slots.identifier key "%s" is not an identifier like steam:... or license:...'):format(id))
        end
    end

    -- Identity ---------------------------------------------------------------
    local idc = cfgSection('Config.Creator.Identity', cr.Identity)
    local P = 'Config.Creator.Identity.'
    local minLen = cfgNumber(P .. 'minLength', idc.minLength, 2, 1, 64, true)
    local maxLen = cfgNumber(P .. 'maxLength', idc.maxLength, 25, minLen, 64, true)
    out.identity = {
        minLength = minLen,
        maxLength = maxLen,
        maxWords = cfgNumber(P .. 'maxWords', idc.maxWords, 2, 1, 6, true),
        allowLatin = cfgBool(P .. 'allowLatin', idc.allowLatin, true),
        allowArabic = cfgBool(P .. 'allowArabic', idc.allowArabic, true),
        allowDigits = cfgBool(P .. 'allowDigits', idc.allowDigits, false),
        allowMixedScripts = cfgBool(P .. 'allowMixedScripts', idc.allowMixedScripts, false),
        allowedPunctuation = cfgString(P .. 'allowedPunctuation', idc.allowedPunctuation, "-'", nil, 16),
        maxRepeatedChars = cfgNumber(P .. 'maxRepeatedChars', idc.maxRepeatedChars, 3, 0, 20, true),
        autoCapitalize = cfgBool(P .. 'autoCapitalize', idc.autoCapitalize, true),
        nicknameMaxLength = cfgNumber(P .. 'nicknameMaxLength', idc.nicknameMaxLength, 50, 1, 50, true),
        occupationMaxLength = cfgNumber(P .. 'occupationMaxLength', idc.occupationMaxLength, 80, 1, 80, true),
        requireOccupation = cfgBool(P .. 'requireOccupation', idc.requireOccupation, false),
        -- Mandatory nickname / story (Config.Creator.RequireNickname / RequireLore).
        requireNickname = cfgBool('Config.Creator.RequireNickname', cr.RequireNickname, true),
        requireLore = cfgBool('Config.Creator.RequireLore', cr.RequireLore, true),
        nicknameMinLength = 2,
        nicknameRuleMaxLength = 25,
        loreMinLength = 10,
        loreMaxLength = 400,
        bannedMode = cfgString(P .. 'bannedMode', idc.bannedMode, 'substring', '^%l+$', 16),
        uniqueness = cfgString(P .. 'uniqueness', idc.uniqueness, 'global', '^%l+$', 16),
        bannedFolded = {},
        checkBannedIn = {},
    }
    if out.identity.bannedMode ~= 'substring' and out.identity.bannedMode ~= 'word' then
        cfgError(P .. "bannedMode must be 'substring' or 'word'; using 'substring'")
        out.identity.bannedMode = 'substring'
    end
    local uq = out.identity.uniqueness
    if uq ~= 'none' and uq ~= 'account' and uq ~= 'global' then
        cfgError(P .. "uniqueness must be 'none', 'account' or 'global'; using 'global'")
        out.identity.uniqueness = 'global'
    end
    if not out.identity.allowLatin and not out.identity.allowArabic then
        cfgError(P .. 'allowLatin and allowArabic are both false: no name could ever be valid; enabling both')
        out.identity.allowLatin, out.identity.allowArabic = true, true
    end
    for _, word in ipairs(cfgStringList(P .. 'bannedWords', idc.bannedWords)) do
        local folded = JRSFoldForMatching(word)
        if folded ~= '' then out.identity.bannedFolded[#out.identity.bannedFolded + 1] = folded end
    end
    local fieldNames = { firstname = true, lastname = true, nickname = true, occupation = true, lore = true }
    for _, field in ipairs(cfgStringList(P .. 'checkBannedIn', idc.checkBannedIn or { 'firstname', 'lastname', 'nickname', 'occupation', 'lore' })) do
        if fieldNames[field] then
            out.identity.checkBannedIn[field] = true
        else
            cfgWarn(P .. 'checkBannedIn has unknown field "' .. field .. '"')
        end
    end

    -- Soft delete ------------------------------------------------------------
    local sd = cfgSection('Config.Creator.SoftDelete', cr.SoftDelete)
    out.softDelete = {
        enabled = cfgBool('Config.Creator.SoftDelete.enabled', sd.enabled, true),
        graceDays = cfgNumber('Config.Creator.SoftDelete.graceDays', sd.graceDays, 7, 0, 365, false),
        purgeIntervalMinutes = cfgNumber('Config.Creator.SoftDelete.purgeIntervalMinutes', sd.purgeIntervalMinutes, 30, 1, 1440, true),
    }
    out.softDelete.active = out.softDelete.enabled and out.softDelete.graceDays > 0

    -- Appearance history -----------------------------------------------------
    local ah = cfgSection('Config.Creator.AppearanceHistory', cr.AppearanceHistory)
    out.history = {
        enabled = cfgBool('Config.Creator.AppearanceHistory.enabled', ah.enabled, true),
        keep = cfgNumber('Config.Creator.AppearanceHistory.keep', ah.keep, 5, 1, 50, true),
        coalesceSeconds = cfgNumber('Config.Creator.AppearanceHistory.coalesceSeconds', ah.coalesceSeconds, 30, 0, 3600, true),
    }

    -- Audit ------------------------------------------------------------------
    local au = cfgSection('Config.Creator.Audit', cr.Audit)
    local wh = cfgSection('Config.Creator.Audit.webhook', au.webhook)
    out.audit = {
        console = cfgBool('Config.Creator.Audit.console', au.console, true),
        database = cfgBool('Config.Creator.Audit.database', au.database, true),
        retentionDays = cfgNumber('Config.Creator.Audit.retentionDays', au.retentionDays, 90, 0, 3650, true),
        webhook = {
            enabled = cfgBool('Config.Creator.Audit.webhook.enabled', wh.enabled, false),
            convar = cfgString('Config.Creator.Audit.webhook.convar', wh.convar, 'jrs_character_webhook', '^[%w_%.%-]+$', 64),
            username = cfgString('Config.Creator.Audit.webhook.username', wh.username, 'JRS Character', nil, 80),
            events = {},
        },
    }
    for _, ev in ipairs(cfgStringList('Config.Creator.Audit.webhook.events', wh.events)) do
        out.audit.webhook.events[ev] = true
    end
    if type(wh.url) == 'string' and wh.url ~= '' then
        cfgError('Config.Creator.Audit.webhook.url is ignored: config.lua is sent to clients. Use the server convar instead')
    end

    -- Payload limits ---------------------------------------------------------
    local lim = cfgSection('Config.Creator.Limits', cr.Limits)
    out.limits = {
        maxJsonBytes = cfgNumber('Config.Creator.Limits.maxJsonBytes', lim.maxJsonBytes, 262144, 4096, 4194304, true),
        maxDepth = cfgNumber('Config.Creator.Limits.maxDepth', lim.maxDepth, 12, 3, 32, true),
        maxNodes = cfgNumber('Config.Creator.Limits.maxNodes', lim.maxNodes, 20000, 100, 200000, true),
        maxStringLength = cfgNumber('Config.Creator.Limits.maxStringLength', lim.maxStringLength, 8192, 64, 1048576, true),
    }

    -- Admin commands ---------------------------------------------------------
    local ac = cfgSection('Config.Creator.AdminCommands', cr.AdminCommands)
    local defaults = {
        listDeleted = { 'chardeleted', 'jrs_character.restore' },
        restore = { 'charrestore', 'jrs_character.restore' },
        purge = { 'charpurge', 'jrs_character.purge' },
        history = { 'charhistory', 'jrs_character.rollback' },
        rollback = { 'charrollback', 'jrs_character.rollback' },
        slots = { 'charslots', 'jrs_character.slots' },
    }
    out.commands = {}
    for key, def in pairs(defaults) do
        local entry = cfgSection('Config.Creator.AdminCommands.' .. key, ac[key])
        out.commands[key] = {
            enabled = cfgBool('Config.Creator.AdminCommands.' .. key .. '.enabled', entry.enabled, true),
            command = cfgString('Config.Creator.AdminCommands.' .. key .. '.command', entry.command, def[1], '^[%w_]+$', 32),
            ace = cfgString('Config.Creator.AdminCommands.' .. key .. '.ace', entry.ace, def[2], '^[%w_%.:%-]+$', 96),
        }
    end
    local legacy = cfgSection('Config.Creator.LegacyCommandAce', cr.LegacyCommandAce)
    out.legacyAce = {
        deleteCharacter = cfgString('Config.Creator.LegacyCommandAce.deleteCharacter', legacy.deleteCharacter, 'jrs_character.deletechar', '^[%w_%.:%-]+$', 96),
        secondChance = cfgString('Config.Creator.LegacyCommandAce.secondChance', legacy.secondChance, 'jrs_character.secondchance', '^[%w_%.:%-]+$', 96),
    }

    -- Existing settings that other parts of this file rely on ------------------
    local minAge = cfgNumber('Config.MinimumAge', root.MinimumAge, 18, 1, 120, true)
    local earliest = cfgNumber('Config.EarliestBirthYear', root.EarliestBirthYear, 1790, 1, 9999, true)
    local world = cfgSection('Config.WorldDate', root.WorldDate)
    local worldYear = cfgNumber('Config.WorldDate.year', world.year, 1899, 1, 9999, true)
    cfgNumber('Config.WorldDate.month', world.month, 1, 1, 12, true)
    cfgNumber('Config.WorldDate.day', world.day, 1, 1, 31, true)
    if earliest > worldYear - minAge then
        cfgError(('Config.EarliestBirthYear (%d) must be earlier than WorldDate.year - MinimumAge (%d); nobody could create a character'):format(earliest, worldYear - minAge))
    end
    cfgNumber('Config.HoursPerYear', root.HoursPerYear, 100, 0.01, 100000, false)
    cfgNumber('Config.AgingSaveIntervalMinutes', root.AgingSaveIntervalMinutes, 5, 1, 1440, false)
    if root.AgingMode ~= nil and tostring(root.AgingMode):lower() ~= 'playtime' and tostring(root.AgingMode):lower() ~= 'off' then
        cfgWarn(('Config.AgingMode = "%s" is not "playtime"; playtime aging is disabled'):format(tostring(root.AgingMode)))
    end
    out.minimumAge, out.earliestBirthYear = minAge, earliest

    -- Spawn book --------------------------------------------------------------
    local book = cfgSection('Config.SpawnBook', root.SpawnBook)
    local enabledCities, seenKeys = 0, {}
    for index, city in ipairs(type(book.Cities) == 'table' and book.Cities or {}) do
        if type(city) ~= 'table' then
            cfgError(('Config.SpawnBook.Cities[%d] must be a table'):format(index))
        else
            local key = tostring(city.Key or city.key or '')
            if key == '' then cfgWarn(('Config.SpawnBook.Cities[%d] has no Key'):format(index)) end
            if key ~= '' and seenKeys[key] then cfgError(('Config.SpawnBook.Cities duplicates Key "%s"'):format(key)) end
            seenKeys[key] = true
            if city.Enabled ~= false then
                if city.SpawnCoords == nil then
                    cfgError(('Config.SpawnBook.Cities[%d] (%s) is enabled but has no SpawnCoords'):format(index, key))
                else
                    enabledCities = enabledCities + 1
                end
            end
        end
    end
    if enabledCities == 0 then
        cfgError('Config.SpawnBook has no enabled city with SpawnCoords: new characters cannot be created')
    end

    -- Legacy command blocks ----------------------------------------------------
    local commands = cfgSection('Config.Creator.Commands', cr.Commands)
    for _, name in ipairs({ 'deleteCharacter', 'secondChance' }) do
        local entry = commands[name]
        if type(entry) ~= 'table' then
            cfgError(('Config.Creator.Commands.%s is missing'):format(name))
        elseif entry.enabled then
            cfgString('Config.Creator.Commands.' .. name .. '.command', entry.command, nil, '^[%w_]+$', 32)
        end
    end
    for _, name in ipairs({ 'PedPermission', 'CharacterDeletion' }) do
        if type(cr[name]) ~= 'table' then cfgError(('Config.Creator.%s is missing'):format(name)) end
    end
    return out
end

CFG = JRSBuildConfig()
do
    local tag = '[' .. GetCurrentResourceName() .. ']'
    for _, message in ipairs(cfgIssues.errors) do
        print(('^1%s CONFIG ERROR: %s^7'):format(tag, message))
    end
    for _, message in ipairs(cfgIssues.warnings) do
        print(('^3%s CONFIG WARNING: %s^7'):format(tag, message))
    end
    if #cfgIssues.errors > 0 then
        print(('^1%s %d configuration error(s) found. Defaults were used for the affected values; fix config/config.lua.^7')
            :format(tag, #cfgIssues.errors))
    end
end

-- ============================================================================
-- Sessions, rate limits, locks
-- ============================================================================

local function JRSCreateAdminSelectorSession(playerSource, durationMs)
    local src = tonumber(playerSource)
    if not src or not GetPlayerName(src) then return nil end

    jrsAdminSelectorCounter = (jrsAdminSelectorCounter + 1) % 2147483647
    local token = ('jrs:%s:%s:%s:%08x:%08x:%08x'):format(
        tostring(src),
        tostring(GetGameTimer()),
        tostring(jrsAdminSelectorCounter),
        math.random(0, 0x7fffffff),
        math.random(0, 0x7fffffff),
        math.random(0, 0x7fffffff)
    )
    local lifetime = math.max(5000, math.min(60000, math.floor(tonumber(durationMs) or 30000)))
    jrsAdminSelectorSessions[src] = { token = token, expires = GetGameTimer() + lifetime }
    return token
end

local function JRSConsumeAdminSelectorSession(playerSource, token)
    local src = tonumber(playerSource)
    local session = src and jrsAdminSelectorSessions[src] or nil
    if not session then return false end
    if GetGameTimer() > tonumber(session.expires or 0) then
        jrsAdminSelectorSessions[src] = nil
        return false
    end
    if type(token) ~= 'string' or token ~= session.token then return false end
    jrsAdminSelectorSessions[src] = nil
    return true
end

-- Character edit sessions never time out: a session stays open until the
-- player saves, cancels or disconnects. The value is a session number, so a
-- save only closes the session it started in. durationMs is accepted for the
-- existing callers and ignored.
local jrsCreatorEditSessionSeq = 0
local function JRSOpenCreatorEditSession(playerSource, durationMs)
    local src = tonumber(playerSource)
    if not src or not GetPlayerName(src) then return false end
    jrsCreatorEditSessionSeq = jrsCreatorEditSessionSeq + 1
    jrsCreatorEditSessions[src] = jrsCreatorEditSessionSeq
    return true
end

local function JRSHasCreatorEditSession(playerSource)
    local src = tonumber(playerSource)
    return src ~= nil and jrsCreatorEditSessions[src] ~= nil
end

local function JRSCloseCreatorEditSession(playerSource)
    local src = tonumber(playerSource)
    if src then jrsCreatorEditSessions[src] = nil end
end

local function JRSAllowRequest(playerSource, key, limit, windowMs)
    local src = tonumber(playerSource)
    if not src or not GetPlayerName(src) then return false end

    key = tostring(key or 'default')
    limit = math.max(1, math.floor(tonumber(limit) or 10))
    windowMs = math.max(250, math.floor(tonumber(windowMs) or 5000))

    local now = GetGameTimer()
    local playerBuckets = jrsSecurityBuckets[src]
    if not playerBuckets then
        playerBuckets = {}
        jrsSecurityBuckets[src] = playerBuckets
    end

    local bucket = playerBuckets[key]
    if not bucket or now - bucket.started >= windowMs then
        playerBuckets[key] = { started = now, count = 1 }
        return true
    end

    if bucket.count >= limit then
        return false
    end

    bucket.count = bucket.count + 1
    return true
end

-- Per-player mutual exclusion for operations that yield (database, Wait).
-- A lock older than maxMs is considered abandoned so a crashed handler can
-- never wedge a player forever. Returns true when the lock was acquired.
local function JRSLock(playerSource, name, maxMs)
    local src = tonumber(playerSource)
    if not src then return false end
    local state = jrsPlayerState[src]
    if not state then
        state = {}
        jrsPlayerState[src] = state
    end
    local now = GetGameTimer()
    local held = state[name]
    if held and now - held < (tonumber(maxMs) or 60000) then return false end
    state[name] = now
    return true
end

local function JRSUnlock(playerSource, name)
    local src = tonumber(playerSource)
    local state = src and jrsPlayerState[src] or nil
    if state then state[name] = nil end
end

local function JRSIsLocked(playerSource, name, maxMs)
    local src = tonumber(playerSource)
    local state = src and jrsPlayerState[src] or nil
    local held = state and state[name] or nil
    return held ~= nil and GetGameTimer() - held < (tonumber(maxMs) or 60000)
end

-- Runs fn under a lock; always releases it, even if fn throws.
local function JRSWithLock(playerSource, name, maxMs, fn, ...)
    if not JRSLock(playerSource, name, maxMs) then return false, 'busy' end
    local ok, a, b = pcall(fn, ...)
    JRSUnlock(playerSource, name)
    if not ok then
        print(('^1[%s] %s failed: %s^7'):format(GetCurrentResourceName(), tostring(name), tostring(a)))
        return false, 'server_error'
    end
    return a, b
end

-- ============================================================================
-- Identifiers + structured audit log (+ optional Discord webhook)
-- ============================================================================

local function JRSGetIdentifier(playerSource)
    local src = tonumber(playerSource)
    if not src then return nil end
    -- Same rule as jrs_core: steam first, otherwise the first identifier.
    return GetPlayerIdentifierByType(src, 'steam') or GetPlayerIdentifier(src, 0)
end


local webhookQueue, webhookHead, webhookBusy = {}, 1, false
local WEBHOOK_MAX_QUEUE = 50

local function resolveWebhookUrl()
    local wh = CFG.audit.webhook
    if not wh.enabled then return nil end
    local url = GetConvar(wh.convar, '')
    if type(url) ~= 'string' or url == '' then return nil end
    local host = url:match('^https://([%w%.%-]+)/api/webhooks/%d+/[%w_%-]+$')
    if not host then return nil end
    if host ~= 'discord.com' and host ~= 'discordapp.com' and host ~= 'ptb.discord.com' and host ~= 'canary.discord.com' then
        return nil
    end
    return url
end

local function pumpWebhook()
    if webhookBusy then return end
    local entry = webhookQueue[webhookHead]
    if not entry then return end
    webhookQueue[webhookHead] = nil
    webhookHead = webhookHead + 1
    local url = resolveWebhookUrl()
    if not url then return end
    webhookBusy = true
    PerformHttpRequest(url, function(status)
        -- The URL is never printed; only the HTTP status is.
        if status == 429 then
            print(('^3[%s] audit webhook rate limited by Discord; entry dropped^7'):format(GetCurrentResourceName()))
        elseif status < 200 or status >= 300 then
            print(('^3[%s] audit webhook returned HTTP %s^7'):format(GetCurrentResourceName(), tostring(status)))
        end
        SetTimeout(1200, function()
            webhookBusy = false
            pumpWebhook()
        end)
    end, 'POST', json.encode(entry), { ['Content-Type'] = 'application/json' })
end

local function queueWebhook(record)
    local wh = CFG.audit.webhook
    if not wh.enabled or not wh.events[record.event] then return end
    if not resolveWebhookUrl() then return end
    if (#webhookQueue + 1) - (webhookHead - 1) > WEBHOOK_MAX_QUEUE then
        webhookQueue[webhookHead] = nil
        webhookHead = webhookHead + 1
    end
    local lines = {}
    lines[#lines + 1] = ('**Event:** `%s`'):format(record.event)
    if record.identifier then lines[#lines + 1] = ('**Account:** `%s`'):format(record.identifier) end
    if record.player then lines[#lines + 1] = ('**Player:** %s'):format(record.player) end
    if record.charid then lines[#lines + 1] = ('**Character ID:** `%s`'):format(tostring(record.charid)) end
    if record.details then
        local encoded = json.encode(record.details)
        if #encoded > 1200 then encoded = encoded:sub(1, 1200) .. '...' end
        lines[#lines + 1] = ('```json\n%s\n```'):format((encoded:gsub('`', "'")))
    end
    webhookQueue[#webhookQueue + 1] = {
        username = wh.username,
        allowed_mentions = { parse = {} },
        embeds = { {
            title = 'Character audit',
            description = table.concat(lines, '\n'):sub(1, 3500),
            color = 3447003,
            timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
        } },
    }
    pumpWebhook()
end

-- info = { src = number|0|nil, identifier = string?, charid = number?, details = table? }
JRSAudit = function(event, info)
    info = type(info) == 'table' and info or {}
    local src = tonumber(info.src)
    local identifier = info.identifier
    local playerName
    if src and src > 0 and GetPlayerName(src) then
        identifier = identifier or JRSGetIdentifier(src)
        playerName = JRSCleanText(GetPlayerName(src), 40)
    elseif src == 0 then
        identifier = identifier or 'console'
    end
    local record = {
        ts = os.date('!%Y-%m-%dT%H:%M:%SZ'),
        event = tostring(event),
        src = src,
        player = playerName,
        identifier = identifier and JRSCleanText(identifier, 128) or nil,
        charid = tonumber(info.charid),
        details = type(info.details) == 'table' and info.details or nil,
    }
    local auditCfg = CFG.audit
    if auditCfg.console then
        local ok, line = pcall(json.encode, record)
        if ok then print(('^5[%s][audit]^7 %s'):format(GetCurrentResourceName(), line)) end
    end
    if auditCfg.database and JRSSchema.audit then
        local details = '{}'
        if record.details then
            local ok, encoded = pcall(json.encode, record.details)
            if ok and type(encoded) == 'string' then
                details = #encoded <= 4000 and encoded or '{"truncated":true}'
            end
        end
        pcall(function()
            MySQL.insert('INSERT INTO jrs_character_audit (event, identifier, charid, details) VALUES (?, ?, ?, ?)',
                { record.event:sub(1, 48), record.identifier, record.charid, details })
        end)
    end
    pcall(queueWebhook, record)
end

AddEventHandler('playerDropped', function()
    local src = tonumber(source)
    if not src then return end
    jrsSecurityBuckets[src] = nil
    jrsCreatorEditSessions[src] = nil
    jrsAdminSelectorSessions[src] = nil
    jrsPlayerState[src] = nil
end)

-- Periodic sweep: expired edit / admin sessions of players that stay online
-- must not accumulate (bounded by player count, but kept tidy anyway).
CreateThread(function()
    while true do
        Wait(60000)
        local now = GetGameTimer()
        -- Edit sessions have no expiry; they only end on save, cancel or disconnect.
        for src, session in pairs(jrsAdminSelectorSessions) do
            if now > tonumber(session.expires or 0) then jrsAdminSelectorSessions[src] = nil end
        end
    end
end)

-- ============================================================================
-- Module: callbacks
-- ============================================================================
-- Client -> server callbacks go through ONE net event with an explicit
-- allowlist, per-callback rate limits, request id bounds and an argument
-- count cap. Every request gets an answer (success, or a reject reason), so a
-- client callback can never stay pending forever.
do
local ticketCounter = 0
local waiting = {}        -- ticket -> continuation function
local waitingPlayer = {}  -- ticket -> player the request was sent to
local handlers = {}       -- callback name -> { fn = function, owner = resource }

printconsole = function(...)
  -- Convert every value first: a vararg in the middle of an argument list is
  -- cut to its first value, which would swallow real error text.
  local parts = table.pack(...)
  for i = 1, parts.n do parts[i] = tostring(parts[i]) end
  parts.n = parts.n + 1
  parts[parts.n] = "^0"
  return print("^1" .. GetCurrentResourceName() .. ":", table.unpack(parts, 1, parts.n))
end

local function runHandler(name, ...)
  local entry = handlers[name]
  if not entry then return printconsole(('No callback for: %s'):format(name)) end
  return entry.fn(...)
end

local function deliverReply(ticket, _origin, ...)
  if type(ticket) ~= 'number' then return end
  local continuation = waiting[ticket]
  if not continuation then return end
  -- Only the player the request was sent to may answer it.
  if tonumber(source) ~= waitingPlayer[ticket] then return end
  waiting[ticket] = nil
  waitingPlayer[ticket] = nil
  local ok, err = pcall(continuation, ...)
  if not ok then printconsole('Callback response handler failed:', tostring(err)) end
end

---@param name string callback name
---@param cb function handler, receives the player source first
function Callback.register(name, cb)
  if type(name) ~= 'string' or type(cb) ~= 'function' then return end
  if handlers[name] then return printconsole('Callback already registered:', name) end
  handlers[name] = { fn = cb, owner = GetInvokingResource() }
end

-- Ask one client; `cb` receives the values its handler returned.
function Callback.triggerClient(name, target, cb, ...)
  target = tonumber(target)
  if not target or not GetPlayerName(target) then
    return printconsole('Callback Module: Player is not connected - source: ' .. tostring(target))
  end
  if type(cb) ~= 'function' then return end

  -- Pick an unused ticket; the number space wraps, so never reuse a pending one.
  local ticket
  for _ = 0, 65535 do
    ticketCounter = (ticketCounter >= 65535) and 0 or (ticketCounter + 1)
    if waiting[ticketCounter] == nil then ticket = ticketCounter break end
  end
  if not ticket then return printconsole('Callback Module: too many pending callbacks') end

  waiting[ticket] = cb
  waitingPlayer[ticket] = target
  SetTimeout(30000, function()
    if waiting[ticket] == cb then
      waiting[ticket] = nil
      waitingPlayer[ticket] = nil
    end
  end)

  TriggerClientEvent('jrs_character_creator:triggerCallback', target, name, ticket, GetInvokingResource() or "unknown", ...)
end

-- Run a handler registered on the server.
function Callback.triggerServer(name, cb, ...)
  if not handlers[name] then return printconsole('No server callback for:', name) end

  if cb then
    cb(runHandler(name, ...))
  else
    return runHandler(name, ...)
  end
end

RegisterServerEvent('jrs_character_creator:responseCallback', function(ticket, origin, ...)
  local src = tonumber(source)
  if not src or not JRSAllowRequest(src, 'callback_response', 60, 10000) then return end
  deliverReply(ticket, origin, ...)
end)

AddEventHandler('playerDropped', function()
  local src = tonumber(source)
  for ticket, target in pairs(waitingPlayer) do
    if target == src then
      waiting[ticket] = nil
      waitingPlayer[ticket] = nil
    end
  end
end)

-- name -> { limit, windowMs }. Reads are cheap; every callback that WRITES gets a
-- tight budget. Unknown names are never executed.
local clientCallableCallbacks = {
  ['jrs_character_creator:GetCurrentClothes']          = { 40, 10000 },
  ['jrs_character_creator:SaveCreatorClothes']         = { 8, 30000 },
  ['jrs_character_creator:GetPedData']                 = { 40, 10000 },
  ['jrs_character_creator:GetCurrentHairs']            = { 40, 10000 },
  ['jrs_character_creator:GetCurrentHairsOnCharacter'] = { 40, 10000 },
  ['jrs_character_creator:CreateNewCharacter']         = { 3, 30000 },
  ['jrs_character_creator:ValidateIdentity']           = { 20, 30000 },
  ['jrs_character_creator:SavePreset']                 = { 8, 30000 },
  ['jrs_character_creator:UpdatePedData']              = { 8, 30000 },
  ['jrs_character_creator:SaveAppearance']             = { 6, 30000 },
  ['jrs_character_creator:GetCurrentOverlays']         = { 40, 10000 },
  ['jrs_barber:GetCurrentOverlays']                    = { 40, 10000 },
  ['jrs_character_creator:GetCharSkinTone']            = { 40, 10000 },
}
local MAX_CALLBACK_ARGS = 8

RegisterServerEvent('jrs_character_creator:triggerCallback', function(name, requestId, origin, ...)
  local src = tonumber(source)
  if not src or src <= 0 then return end
  if type(requestId) ~= 'number' or requestId ~= requestId then return end
  requestId = math.floor(requestId)
  if requestId < 0 or requestId > 65535 then return end
  if type(origin) ~= 'string' then origin = 'unknown' end
  origin = origin:sub(1, 64)

  -- Always answer a well-formed request: a silent drop left the client's
  -- callback pending forever (creator/selector waiting on nothing).
  local function reject(reason)
    TriggerClientEvent('jrs_character_creator:responseCallback', src, requestId, origin, false, reason)
  end

  if type(name) ~= 'string' or #name > 96 then return reject('unknown_callback') end
  local rule = clientCallableCallbacks[name]
  if not rule or not handlers[name] then return reject('unknown_callback') end
  if select('#', ...) > MAX_CALLBACK_ARGS then return reject('too_many_arguments') end
  if not JRSAllowRequest(src, 'callback:' .. name, rule[1], rule[2]) then return reject('rate_limited') end

  local result = table.pack(pcall(runHandler, name, src, ...))
  if not result[1] then
    printconsole('Character callback failed:', name, tostring(result[2]))
    return reject('server_error')
  end
  TriggerClientEvent('jrs_character_creator:responseCallback', src, requestId, origin,
    table.unpack(result, 2, result.n))
end)

AddEventHandler('onResourceStop', function(resource)
  for name, entry in pairs(handlers) do
    if entry.owner == resource then
      handlers[name] = nil
    end
  end
end)
end

-- ============================================================================
-- Module: runtime.lua
-- ============================================================================
do
-- jrs_core character gameplay runtime.
-- Character listing, creation, selection and deletion are handled by the consolidated jrs_core integration module below.

do
    local ok, api = pcall(function() return exports.jrs_core:getCoreApi() end)
    jrsCore = ok and api or nil
    if not jrsCore then
        print(('^1[%s] jrs_core API is not available yet; retrying in the background^7'):format(GetCurrentResourceName()))
        CreateThread(function()
            for _ = 1, 240 do
                Wait(500)
                local ok2, api2 = pcall(function() return exports.jrs_core:getCoreApi() end)
                if ok2 and api2 then jrsCore = api2 return end
            end
            print(('^1[%s] jrs_core API never became available; character features will not work^7'):format(GetCurrentResourceName()))
        end)
    end
end

-- Resolved lazily: calling the export at load time threw "No such export
-- jrs_inventoryApi" whenever jrs_inventory was still starting/restarting,
-- and that error aborted the rest of this module (dead_state and every
-- handler below it never registered).
local function resolveInventoryApi()
    if GetResourceState('jrs_inventory') ~= 'started' then return nil end
    local ok, api = pcall(function() return exports.jrs_inventory:jrs_inventoryApi() end)
    if ok and type(api) == 'table' then return api end
    return nil
end
Inventory = resolveInventoryApi()

local function coreApi()
    return jrsCore or {}
end

local function getReadyCharacter(playerSource)
    playerSource = tonumber(playerSource)
    if not playerSource then return nil end
    local api = coreApi()

    if JRSIsCallable(api.isCharacterReady) and not api.isCharacterReady(playerSource) then
        return nil
    end

    if JRSIsCallable(api.getCharacter) then
        return api.getCharacter(playerSource)
    end

    local user = JRSIsCallable(api.getUser) and api.getUser(playerSource) or nil
    return user and user.getUsedCharacter or nil
end

RegisterNetEvent('jrs_character:closeLoadingScreen', function()
    local src = tonumber(source)
    if not JRSAllowRequest(src, 'close_loading', 4, 5000) then return end
    local api = coreApi()
    if JRSIsCallable(api.isCharacterReady) and not api.isCharacterReady(src) then return end
    TriggerClientEvent('jrs_character:closeLoadingScreen', src)
end)

-- Compatibility aliases now route to the new selector only.
local function openSelectorIfNotReady(src)
    if not JRSAllowRequest(src, 'check_character', 5, 5000) then return end
    local api = coreApi()
    if JRSIsCallable(api.isCharacterReady) and api.isCharacterReady(src) then return end
    TriggerClientEvent('jrs_character_creator:OpenCharSelect', src)
end

RegisterNetEvent('jrs_character:check_character', function()
    openSelectorIfNotReady(tonumber(source))
end)

RegisterNetEvent('jrs_character:check_character2', function()
    openSelectorIfNotReady(tonumber(source))
end)

RegisterNetEvent('jrs_character:unload_character', function(reason, coords, adminToken)
    local src = tonumber(source)
    local api = coreApi()
    if not src or not JRSIsCallable(api.ClearCharacter) then return end
    if not JRSAllowRequest(src, 'unload_character', 3, 10000) then return end
    if type(reason) ~= 'string' or #reason > 64 or type(adminToken) ~= 'string' or #adminToken > 128 then return end

    -- Active-character unloads are admin authorized only.
    if reason ~= 'admin_character_switch' or not JRSConsumeAdminSelectorSession(src, adminToken) then
        return
    end

    -- One switch at a time; also blocks an appearance save from racing the unload.
    if not JRSLock(src, 'switch', 30000) then return end
    local ok, err = pcall(function()
        local current = getReadyCharacter(src)
        local previousCharId = current and tonumber(current.charIdentifier) or nil

        pcall(function() exports.jrs_core:SaveCharacter(src) end)
        TriggerEvent('jrs_inventory:server:prepareCharacterSwitch', src)
        TriggerEvent('jrs_character:agingStopSession', src)

        if type(coords) == 'table' and JRSIsCallable(api.SaveCharacterCoords) then
            local x = JRSNumberInRange(coords.x or coords[1], -20000, 20000)
            local y = JRSNumberInRange(coords.y or coords[2], -20000, 20000)
            local z = JRSNumberInRange(coords.z or coords[3], -5000, 5000)
            local h = JRSNumberInRange(coords.heading or coords.h or coords.w or coords[4], -720, 720) or 0.0
            if x and y and z then
                api.SaveCharacterCoords(src, { x = x, y = y, z = z, heading = h })
            end
        end

        if api.ClearCharacter(src, 'admin_character_switch') == true then
            JRSCloseCreatorEditSession(src)
            JRSAudit('character_switch', { src = src, charid = previousCharId, details = { reason = 'admin_character_switch' } })
            TriggerClientEvent('jrs_character:adminSelectorAuthorized', src)
        end
    end)
    JRSUnlock(src, 'switch')
    if not ok then print(('^1[%s] unload_character failed: %s^7'):format(GetCurrentResourceName(), tostring(err))) end
end)

local function registerHairPomade()
    Inventory = resolveInventoryApi() or Inventory
    if not Inventory or type(Inventory.RegisterUsableItem) ~= 'function' then return false end
    local ok = pcall(Inventory.RegisterUsableItem, 'Hair_Pomade', function(data)
        local target = type(data) == 'table' and tonumber(data.source) or nil
        if not target or not JRSPlayerConnected(target) then return end
        Inventory.subItem(target, 'Hair_Pomade', 1)
        Inventory.CloseInv(target)
        TriggerClientEvent('jrs_character:hairPomade', target)
    end)
    return ok
end

CreateThread(function()
    local deadline = GetGameTimer() + 120000
    while not registerHairPomade() and GetGameTimer() < deadline do
        Wait(1000)
    end
end)

-- A jrs_inventory restart drops every usable-item registration.
AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= 'jrs_inventory' then return end
    CreateThread(function()
        for _ = 1, 30 do
            Wait(1000)
            if registerHairPomade() then return end
        end
    end)
end)


RegisterNetEvent('jrs_character:dead_state', function(state)
    local src = tonumber(source)
    if not JRSAllowRequest(src, 'dead_state', 10, 5000) then return end
    if type(state) ~= 'boolean' and type(state) ~= 'number' then return end
    local character = getReadyCharacter(src)
    if not character then return end

    local wantsDead = state == true or tonumber(state) == 1
    if not wantsDead then
        local ped = GetPlayerPed(src)
        if ped and ped ~= 0 and DoesEntityExist(ped) and GetEntityHealth(ped) <= 0 then
            return
        end
    end

    -- The row is chosen from the server's own record of the active character,
    -- never from anything the client sent.
    MySQL.update('UPDATE jrs_characters SET isdead = ? WHERE identifier = ? AND charidentifier = ?',
        { wantsDead and 1 or 0, character.identifier, character.charIdentifier })
end)

local function JRSApplySavedCharacterScale(src)
    src = tonumber(src)
    if not src then return false end

    local character = getReadyCharacter(src)
    if not character then return false end

    if GetResourceState('jrs_admin') == 'started' then
        local ok, managed = pcall(function()
            return exports.jrs_admin:ApplySavedPlayerScale(src)
        end)
        if ok and managed == true then return true end
    end

    for _, entry in ipairs(Config.SteamIds or {}) do
        if entry.OwnerID == character.identifier and entry.OwnerCharId == character.charIdentifier then
            TriggerClientEvent('jrs_character:open_manage', src, entry.height)
            return true
        end
    end

    -- No managed height: keep the tall/short value picked in the creator.
    local okRow, row = pcall(MySQL.single.await, 'SELECT peddata FROM jrs_character_creator WHERE charid = ? LIMIT 1',
        { character.charIdentifier })
    local ok, peddata = pcall(json.decode, okRow and row and row.peddata or '')
    local creatorHeight = ok and type(peddata) == 'table' and tonumber(peddata.height) or nil
    if creatorHeight and creatorHeight > 2.0 then
        creatorHeight = 0.95 + (math.max(0.0, math.min(100.0, creatorHeight)) / 100.0) * 0.10
    end
    if creatorHeight and creatorHeight > 0.0 then
        TriggerClientEvent('jrs_character:open_manage', src, creatorHeight)
        return true
    end

    TriggerClientEvent('jrs_character:open_managestop', src)
    return true
end

-- At most one scale refresh per player in flight (the query yields).
local function scaleRefresh(src)
    if not JRSPlayerConnected(src) then return end
    JRSWithLock(src, 'scale', 15000, JRSApplySavedCharacterScale, src)
end

RegisterNetEvent('jrs_character:AdminCheck', function()
    local src = tonumber(source)
    if not JRSAllowRequest(src, 'admin_check', 10, 5000) then return end
    scaleRefresh(src)
end)

-- Dedicated refresh used after ped recreation/revive. It has its own limiter so the
-- older periodic AdminCheck loop cannot prevent an authoritative height refresh.
RegisterNetEvent('jrs_character:RequestSavedScale', function()
    local src = tonumber(source)
    if not JRSAllowRequest(src, 'saved_scale_refresh', 10, 5000) then return end
    scaleRefresh(src)
end)
end


-- ============================================================================
-- Module: database/runtime.lua
-- ============================================================================
do
-- jrs_core character creator routing bucket and database bootstrap.

local function normalizeBarberOutfitId(value)
    local numeric = tonumber(value)
    if not numeric or numeric <= 0 then return nil end
    numeric = math.floor(numeric)
    if numeric <= 0 then return nil end
    return numeric
end

function GenerateJRSBarberOutfitId()
    for _ = 1, 100 do
        local candidate = math.random(10000, 99999999)
        local exists = tonumber(MySQL.scalar.await(
            'SELECT COUNT(*) FROM jrs_barber_preset WHERE outfit_id = ?',
            { tostring(candidate) }
        )) or 0
        if exists == 0 then
            return candidate
        end
    end

    -- Extremely unlikely fallback. Keep it numeric because jrs_barber converts
    -- outfit IDs with tonumber() before using them in later queries.
    local fallback = tonumber(os.time()) or 1
    while (tonumber(MySQL.scalar.await(
        'SELECT COUNT(*) FROM jrs_barber_preset WHERE outfit_id = ?',
        { tostring(fallback) }
    )) or 0) > 0 do
        fallback = fallback + 1
    end
    return fallback
end

function ResolveJRSBarberOutfitId(charid, requestedOutfitId, presetName)
    local requested = normalizeBarberOutfitId(requestedOutfitId)
    if requested and tonumber(charid) then
        local owner = MySQL.scalar.await('SELECT charid FROM jrs_barber_preset WHERE outfit_id = ? LIMIT 1', { tostring(requested) })
        if tonumber(owner) == tonumber(charid) then return requested end
    end

    charid = tonumber(charid)
    if charid then
        local existing = MySQL.single.await([[
            SELECT outfit_id
            FROM jrs_barber_preset
            WHERE charid = ? AND name = ?
            ORDER BY id ASC
            LIMIT 1
        ]], { charid, tostring(presetName or 'Base') })
        local existingId = existing and normalizeBarberOutfitId(existing.outfit_id) or nil
        if existingId then return existingId end
    end

    return GenerateJRSBarberOutfitId()
end

local function repairLegacyBarberOutfitIds()
    local ok, rows = pcall(function()
        return {
            presets = MySQL.query.await('SELECT id, charid, outfit_id FROM jrs_barber_preset') or {},
            current = MySQL.query.await('SELECT charid, outfit_id FROM jrs_barber') or {}
        }
    end)
    if not ok or type(rows) ~= 'table' then
        return
    end

    local presets = rows.presets or {}
    local currentRows = rows.current or {}
    local currentByChar = {}
    for _, row in ipairs(currentRows) do
        currentByChar[tonumber(row.charid)] = row.outfit_id
    end

    local repaired = 0
    local repairedCurrent = {}
    for _, row in ipairs(presets) do
        local oldOutfitId = row.outfit_id
        if not normalizeBarberOutfitId(oldOutfitId) then
            local newOutfitId = GenerateJRSBarberOutfitId()
            MySQL.update.await(
                'UPDATE jrs_barber_preset SET outfit_id = ? WHERE id = ?',
                { tostring(newOutfitId), tonumber(row.id) }
            )

            local charid = tonumber(row.charid)
            local currentOutfitId = charid and currentByChar[charid] or nil
            if charid and not repairedCurrent[charid]
                and tostring(currentOutfitId or '') == tostring(oldOutfitId or '') then
                MySQL.update.await(
                    'UPDATE jrs_barber SET outfit_id = ? WHERE charid = ?',
                    { tostring(newOutfitId), charid }
                )
                currentByChar[charid] = tostring(newOutfitId)
                repairedCurrent[charid] = true
            end

            repaired = repaired + 1
        end
    end

    if repaired > 0 then
        JRSDebug('Repaired %s legacy barber outfit ID(s).', repaired)
    end
end


local function JRSWaitForDatabase()
    for _ = 1, 240 do
        local ok, ready = pcall(function() return exports.oxmysql:isReady() end)
        if ok and ready ~= false then return true end
        Wait(500)
    end
    return false
end

-- Mirrors sql/install.sql. Every statement is idempotent.
local JRS_SCHEMA = {
    softDelete = [[
        CREATE TABLE IF NOT EXISTS `jrs_character_softdelete` (
          `charid` INT NOT NULL,
          `identifier` VARCHAR(128) NOT NULL,
          `firstname` VARCHAR(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL DEFAULT '',
          `lastname` VARCHAR(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL DEFAULT '',
          `deleted_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          `purge_at` DATETIME NULL DEFAULT NULL,
          `deleted_by` VARCHAR(128) NOT NULL DEFAULT '',
          `reason` VARCHAR(64) NOT NULL DEFAULT '',
          PRIMARY KEY (`charid`),
          KEY `jrs_character_softdelete_identifier_idx` (`identifier`),
          KEY `jrs_character_softdelete_purge_idx` (`purge_at`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]],
    history = [[
        CREATE TABLE IF NOT EXISTS `jrs_character_appearance_history` (
          `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          `charid` INT NOT NULL,
          `reason` VARCHAR(32) NOT NULL DEFAULT 'save',
          `actor` VARCHAR(128) NOT NULL DEFAULT '',
          `peddata` LONGTEXT NULL,
          `skin` LONGTEXT NULL,
          `comp` LONGTEXT NULL,
          `hairstyle` LONGTEXT NULL,
          `overlays` LONGTEXT NULL,
          `permanentoverlay` LONGTEXT NULL,
          `barber_outfit_id` VARCHAR(64) NULL,
          `clothes` LONGTEXT NULL,
          `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (`id`),
          KEY `jrs_character_appearance_history_char_idx` (`charid`, `id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]],
    audit = [[
        CREATE TABLE IF NOT EXISTS `jrs_character_audit` (
          `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          `event` VARCHAR(48) NOT NULL,
          `identifier` VARCHAR(128) NULL,
          `charid` INT NULL,
          `details` TEXT NULL,
          PRIMARY KEY (`id`),
          KEY `jrs_character_audit_created_idx` (`created_at`),
          KEY `jrs_character_audit_char_idx` (`charid`),
          KEY `jrs_character_audit_identifier_idx` (`identifier`, `created_at`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]],
}

-- ---------------------------------------------------------------------------
-- Auto-migration. Nothing here relies on "ADD ... IF NOT EXISTS" (MariaDB
-- only): existence is checked through information_schema first, every step is
-- isolated in pcall and logged, and one failure never aborts the rest.
-- ---------------------------------------------------------------------------
local function JRSColumnExists(tableName, columnName)
    return (tonumber(MySQL.scalar.await([[
        SELECT COUNT(*) FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ?
    ]], { tableName, columnName })) or 0) > 0
end

local function JRSIndexExists(tableName, indexName)
    return (tonumber(MySQL.scalar.await([[
        SELECT COUNT(*) FROM information_schema.STATISTICS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND INDEX_NAME = ?
    ]], { tableName, indexName })) or 0) > 0
end

local function JRSTableExists(tableName)
    return (tonumber(MySQL.scalar.await([[
        SELECT COUNT(*) FROM information_schema.TABLES
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?
    ]], { tableName })) or 0) > 0
end

-- "ALTER TABLE `t` ADD COLUMN IF NOT EXISTS `c` ..." made portable: skipped when
-- the column exists, otherwise the IF NOT EXISTS clause is removed.
JRSRunIdempotentAlter = function(statement)
    local tableName, columnName = statement:match('ALTER%s+TABLE%s+`([%w_]+)`%s+ADD%s+COLUMN%s+IF%s+NOT%s+EXISTS%s+`([%w_]+)`')
    if tableName and columnName then
        if JRSColumnExists(tableName, columnName) then return true end
        statement = statement:gsub('IF%s+NOT%s+EXISTS%s+', '', 1)
    end
    return MySQL.query.await(statement)
end

local function JRSMigrationStep(name, fn)
    local ok, err = pcall(fn)
    if ok then
        -- print(('[jrs_character] migration step %s ok'):format(name))
    else
        print(('^1[jrs_character] migration step %s failed: %s^7'):format(name, tostring(err)))
    end
    return ok
end

-- Tables the creation transaction writes but jrs_clothing / jrs_barber own.
-- Same definitions as those resources (CREATE ... IF NOT EXISTS) so creation
-- never depends on which resource started first.
local JRS_SHARED_TABLES = {
    { 'jrs_clothing_current', [[
        CREATE TABLE IF NOT EXISTS `jrs_clothing_current` (
            `charid` INT NOT NULL,
            `clothes` LONGTEXT NOT NULL,
            `outfit_id` VARCHAR(50) DEFAULT NULL,
            `hidden_categories` LONGTEXT NULL,
            PRIMARY KEY (`charid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]] },
    { 'jrs_clothing_outfits', [[
        CREATE TABLE IF NOT EXISTS `jrs_clothing_outfits` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `charid` INT NOT NULL,
            `outfit_id` VARCHAR(50) NOT NULL,
            `price` DECIMAL(10,2) NOT NULL DEFAULT 0,
            `name` VARCHAR(255) NOT NULL DEFAULT '',
            `clothes` LONGTEXT NOT NULL,
            `singleitems` LONGTEXT NOT NULL,
            `gender` VARCHAR(32) NOT NULL DEFAULT '',
            PRIMARY KEY (`id`),
            UNIQUE KEY `jrs_clothing_outfit_unique` (`outfit_id`),
            KEY `jrs_clothing_outfit_charid_idx` (`charid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]] },
    { 'jrs_barber', [[
        CREATE TABLE IF NOT EXISTS `jrs_barber` (
            `charid` INT NOT NULL,
            `hairstyle` LONGTEXT NOT NULL,
            `overlays` LONGTEXT NOT NULL,
            `permanentoverlay` LONGTEXT NOT NULL,
            `outfit_id` VARCHAR(50) DEFAULT NULL,
            PRIMARY KEY (`charid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]] },
    { 'jrs_barber_preset', [[
        CREATE TABLE IF NOT EXISTS `jrs_barber_preset` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `charid` INT NOT NULL,
            `outfit_id` VARCHAR(50) NOT NULL,
            `price` DECIMAL(10,2) NOT NULL DEFAULT 0,
            `name` VARCHAR(255) NOT NULL DEFAULT '',
            `hairstyle` LONGTEXT NOT NULL,
            `overlays` LONGTEXT NOT NULL,
            `gender` VARCHAR(32) NOT NULL DEFAULT '',
            PRIMARY KEY (`id`),
            UNIQUE KEY `jrs_barber_preset_outfit_unique` (`outfit_id`),
            KEY `jrs_barber_preset_charid_idx` (`charid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]] },
}

-- Columns the creation transaction writes: { table, column, definition }
local JRS_REQUIRED_COLUMNS = {
    { 'jrs_characters', 'dateofbirth', 'DATE NULL' },
    { 'jrs_characters', 'nickname', "VARCHAR(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL DEFAULT ''" },
    { 'jrs_characters', 'occupation', "VARCHAR(80) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL DEFAULT ''" },
    { 'jrs_characters', 'playtime_seconds', 'BIGINT UNSIGNED NOT NULL DEFAULT 0' },
    { 'jrs_characters', 'base_age', 'SMALLINT UNSIGNED NULL DEFAULT NULL' },
    { 'jrs_characters', 'age_years', 'SMALLINT UNSIGNED NULL DEFAULT NULL' },
    { 'jrs_clothing_current', 'hidden_categories', 'LONGTEXT NULL' },
    { 'jrs_barber', 'permanentoverlay', 'LONGTEXT NULL' },
    { 'jrs_barber', 'outfit_id', 'VARCHAR(50) NULL' },
    { 'jrs_barber_preset', 'gender', "VARCHAR(32) NOT NULL DEFAULT ''" },
}

local function JRSRunCreationSchema()
    local allOk = true
    for _, spec in ipairs(JRS_SHARED_TABLES) do
        if not JRSMigrationStep('table ' .. spec[1], function() MySQL.query.await(spec[2]) end) then allOk = false end
    end
    for _, spec in ipairs(JRS_REQUIRED_COLUMNS) do
        local ok = JRSMigrationStep(('column %s.%s'):format(spec[1], spec[2]), function()
            if JRSTableExists(spec[1]) and not JRSColumnExists(spec[1], spec[2]) then
                MySQL.query.await(('ALTER TABLE `%s` ADD COLUMN `%s` %s'):format(spec[1], spec[2], spec[3]))
            end
        end)
        if not ok then allOk = false end
    end
    JRSSchema.core = allOk
    return allOk
end

-- Bounded wait for the creation schema. Re-runs the migration once if the
-- first pass failed. Returns true only when every creation table/column exists.
JRSSchemaWait = function(timeoutMs)
    local deadline = GetGameTimer() + (tonumber(timeoutMs) or 8000)
    while not JRSSchema.ready and GetGameTimer() < deadline do Wait(100) end
    if JRSSchema.ready and not JRSSchema.core then
        pcall(JRSRunCreationSchema)
    end
    return JRSSchema.ready == true and JRSSchema.core == true
end

exports('IsSchemaReady', function()
    return JRSSchema.ready == true and JRSSchema.core == true
end)

CreateThread(function()
    if not JRSWaitForDatabase() then
        print(('^1[%s] oxmysql never became ready; database bootstrap skipped. Restart once the database is up.^7')
            :format(GetCurrentResourceName()))
        return
    end

    JRSMigrationStep('table jrs_character_creator', function()
        MySQL.query.await([[
            CREATE TABLE IF NOT EXISTS `jrs_character_creator` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `charid` INT NOT NULL,
                `peddata` LONGTEXT NOT NULL,
                `informations` LONGTEXT NOT NULL,
                `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
                `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                UNIQUE KEY `jrs_character_creator_charid_unique` (`charid`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        ]])
    end)

    -- Older builds created the table without the unique key: keep the newest
    -- row per character, then add the key so every save can UPSERT.
    JRSMigrationStep('index jrs_character_creator_charid_unique', function()
        if JRSIndexExists('jrs_character_creator', 'jrs_character_creator_charid_unique') then return end
        MySQL.query.await([[
            DELETE old_row
            FROM jrs_character_creator old_row
            INNER JOIN jrs_character_creator newest_row
                ON newest_row.charid = old_row.charid
               AND newest_row.id > old_row.id
        ]])
        MySQL.query.await('ALTER TABLE `jrs_character_creator` ADD UNIQUE KEY `jrs_character_creator_charid_unique` (`charid`)')
    end)

    -- Optional tables. A failure only disables the matching feature.
    for key, statement in pairs(JRS_SCHEMA) do
        JRSSchema[key] = JRSMigrationStep('table ' .. key, function() MySQL.query.await(statement) end)
    end

    JRSRunCreationSchema()

    JRSMigrationStep('index jrs_characters_identifier_idx', function()
        local indexed = tonumber(MySQL.scalar.await([[
            SELECT COUNT(*) FROM information_schema.statistics
            WHERE table_schema = DATABASE() AND table_name = 'jrs_characters'
              AND column_name = 'identifier' AND seq_in_index = 1
        ]])) or 0
        if indexed == 0 then
            MySQL.query.await('ALTER TABLE `jrs_characters` ADD INDEX `jrs_characters_identifier_idx` (`identifier`)')
        end
    end)

    JRSMigrationStep('housekeeping', function()
        local days = CFG.audit.retentionDays
        if JRSSchema.audit and days > 0 then
            MySQL.update.await('DELETE FROM jrs_character_audit WHERE created_at < (NOW() - INTERVAL ? DAY)', { days })
        end
        if JRSSchema.history then
            MySQL.update.await([[
                DELETE h FROM jrs_character_appearance_history h
                LEFT JOIN jrs_characters c ON c.charidentifier = h.charid
                WHERE c.charidentifier IS NULL
            ]])
        end
        if JRSSchema.softDelete then
            MySQL.update.await([[
                DELETE s FROM jrs_character_softdelete s
                LEFT JOIN jrs_characters c ON c.charidentifier = s.charid
                WHERE c.charidentifier IS NULL
            ]])
        end
    end)

    JRSMigrationStep('legacy barber outfit ids', repairLegacyBarberOutfitIds)
    JRSSchema.ready = true
    if not JRSSchema.core then
        print(('^1[%s] schema INCOMPLETE - see migration lines above^7'):format(GetCurrentResourceName()))
    end
end)

function PutPlayerinInstance(playerSource)
    playerSource = tonumber(playerSource)
    if playerSource then
        SetPlayerRoutingBucket(playerSource, 60000 + playerSource)
    end
end

function RemovePlayerFromInstance(playerSource)
    playerSource = tonumber(playerSource)
    if playerSource then
        SetPlayerRoutingBucket(playerSource, 0)
    end
end

RegisterNetEvent('jrs_character_creator:RemovePlayerFromInstance', function()
    local src = tonumber(source)
    if not JRSAllowRequest(src, 'remove_instance', 4, 5000) then return end
    -- Only leave the creator's own bucket. This client event has no caller in
    -- the current creator and forced bucket 0 unconditionally, so a client
    -- could use it to break out of any instance another resource set.
    if tonumber(GetPlayerRoutingBucket(src)) ~= 60000 + src then return end
    RemovePlayerFromInstance(src)
end)
end

-- ============================================================================
-- Module: runtime/callbacks.lua
-- ============================================================================
-- Used by the selector callback in the later integration module.  Keep this
-- binding outside the runtime/callbacks.lua block so it remains available
-- after that block closes.
local selectorCharacterStats
do
-- jrs_core character creator server callbacks.
-- Character selector "details" card: level, bank, horses, houses, businesses
-- and gang for every character of one account, in one batch of queries per
-- selector open (not per character). Tables owned by other resources are
-- checked once; a missing table is skipped quietly instead of erroring.
local selectorTableCache = {}

local function selectorTableExists(name)
    if selectorTableCache[name] ~= nil then return selectorTableCache[name] end
    local ok, found = pcall(MySQL.scalar.await, [[
        SELECT COUNT(*) FROM information_schema.tables
        WHERE table_schema = DATABASE() AND table_name = ?
    ]], { name })
    selectorTableCache[name] = ok and tonumber(found) ~= nil and tonumber(found) > 0
    return selectorTableCache[name]
end

local function selectorQuery(tableName, sql, params)
    if not selectorTableExists(tableName) then return {} end
    local ok, rows = pcall(MySQL.query.await, sql, params)
    if not ok or type(rows) ~= 'table' then return {} end
    return rows
end

selectorCharacterStats = function(charIds)
    local stats = {}
    if type(charIds) ~= 'table' or #charIds == 0 then return stats end
    for _, cid in ipairs(charIds) do
        stats[cid] = { horses = 0, houses = 0, businesses = 0, bank = 0, bankGold = 0, bankAccounts = 0 }
    end
    local marks = string.rep('?,', #charIds):sub(1, -2)
    local idStrings = {}
    for i, cid in ipairs(charIds) do idStrings[i] = tostring(cid) end

    for _, row in ipairs(selectorQuery('jrs_characters_level',
        ('SELECT CharIdentifier AS cid, XP AS xp FROM jrs_characters_level WHERE CharIdentifier IN (%s)'):format(marks), charIds)) do
        local entry = stats[tonumber(row.cid)]
        if entry then
            entry.xp = math.max(0, math.floor(tonumber(row.xp) or 0))
            if GetResourceState('jrs_core') == 'started' then
                local ok, data = pcall(function() return exports.jrs_core:GetLevelData(entry.xp) end)
                if ok and type(data) == 'table' then entry.level = tonumber(data.level) end
            end
        end
    end

    for _, row in ipairs(selectorQuery('jrs_bank_users',
        ('SELECT charidentifier AS cid, SUM(money) AS money, SUM(gold) AS gold, COUNT(*) AS n FROM jrs_bank_users WHERE charidentifier IN (%s) GROUP BY charidentifier'):format(marks), charIds)) do
        local entry = stats[tonumber(row.cid)]
        if entry then
            entry.bank = tonumber(row.money) or 0
            entry.bankGold = tonumber(row.gold) or 0
            entry.bankAccounts = tonumber(row.n) or 0
        end
    end

    for _, row in ipairs(selectorQuery('jrs_horses',
        ('SELECT charid AS cid, COUNT(*) AS n FROM jrs_horses WHERE charid IN (%s) AND (isDead IS NULL OR isDead = 0) GROUP BY charid'):format(marks), charIds)) do
        local entry = stats[tonumber(row.cid)]
        if entry then entry.horses = tonumber(row.n) or 0 end
    end

    for _, row in ipairs(selectorQuery('jrs_properties',
        ('SELECT charidentifier AS cid, COUNT(*) AS n FROM jrs_properties WHERE charidentifier IN (%s) AND owned = 1 GROUP BY charidentifier'):format(marks), charIds)) do
        local entry = stats[tonumber(row.cid)]
        if entry then entry.houses = tonumber(row.n) or 0 end
    end

    for _, row in ipairs(selectorQuery('jrs_player_stores',
        ('SELECT buyer_charidentifier AS cid, COUNT(*) AS n FROM jrs_player_stores WHERE buyer_charidentifier IN (%s) GROUP BY buyer_charidentifier'):format(marks), charIds)) do
        local entry = stats[tonumber(row.cid)]
        if entry then entry.businesses = tonumber(row.n) or 0 end
    end

    if selectorTableExists('jrs_organizations') then
        for _, row in ipairs(selectorQuery('jrs_gang_members',
            ('SELECT m.charid AS cid, g.name AS gang, m.`rank` AS gangRank FROM jrs_gang_members m JOIN jrs_organizations g ON g.id = m.gang_id WHERE m.charid IN (%s)'):format(marks), idStrings)) do
            local entry = stats[tonumber(row.cid)]
            if entry then
                entry.gang = tostring(row.gang or '')
                entry.gangRank = tostring(row.gangRank or '')
            end
        end
    end
    return stats
end

local function decodeJson(value, fallback)
    if type(value) == 'table' then return value end
    if type(value) ~= 'string' or value == '' then return fallback or {} end
    local ok, decoded = pcall(json.decode, value)
    if ok and type(decoded) == 'table' then return decoded end
    return fallback or {}
end

local function getHairData(charid)
    local row = MySQL.single.await([[
        SELECT hairstyle, outfit_id, overlays, permanentoverlay
        FROM jrs_barber
        WHERE charid = ?
        LIMIT 1
    ]], { tonumber(charid) })

    if not row then return {}, '0', {}, {} end
    return decodeJson(row.hairstyle, {}), tostring(row.outfit_id or '0'),
        decodeJson(row.overlays, {}), decodeJson(row.permanentoverlay, {})
end


local function getClothingData(charid)
    local row = MySQL.single.await([[
        SELECT clothes, outfit_id
        FROM jrs_clothing_current
        WHERE charid = ?
        LIMIT 1
    ]], { tonumber(charid) })
    if not row then return {}, nil end
    return decodeJson(row.clothes, {}), row.outfit_id
end

-- True only for a character this account owns and that is not in the soft-delete
-- grace period. The currently loaded character is trusted from the server's own
-- record, anything else is checked against the database.
local function ownsCharacter(source, charid)
    source = tonumber(source)
    charid = JRSCharId(charid)
    if not source or not charid then return false end
    local activeCharId = tonumber(GetCharIdentifier(source))
    if activeCharId and activeCharId == charid then return true end
    local identifier = JRSGetIdentifier(source)
    if not identifier then return false end
    local sql = 'SELECT 1 FROM jrs_characters c WHERE c.identifier = ? AND c.charidentifier = ?'
    if JRSSchema.softDelete then
        sql = sql .. ' AND NOT EXISTS (SELECT 1 FROM jrs_character_softdelete s WHERE s.charid = c.charidentifier)'
    end
    return MySQL.scalar.await(sql .. ' LIMIT 1', { identifier, charid }) ~= nil
end

-- Appearance history -------------------------------------------------------
-- Snapshots the CURRENT stored appearance (creator data, skin, clothes, barber)
-- of a character in a single INSERT ... SELECT, then trims to the newest
-- CFG.history.keep rows. Failure never blocks the save that follows.
JRSSnapshotAppearance = function(charid, reason, actor)
    if not CFG.history.enabled or not JRSSchema.history then return false end
    charid = JRSCharId(charid)
    if not charid then return false end
    local keep = math.floor(CFG.history.keep)   -- validated integer 1..50, not player data
    local ok, err = pcall(function()
        MySQL.insert.await([[
            INSERT INTO jrs_character_appearance_history
                (charid, reason, actor, peddata, skin, comp, hairstyle, overlays, permanentoverlay, barber_outfit_id, clothes)
            SELECT c.charidentifier, ?, ?, cc.peddata, c.skinPlayer, c.compPlayer,
                   jb.hairstyle, jb.overlays, jb.permanentoverlay, jb.outfit_id, jc.clothes
            FROM jrs_characters c
            LEFT JOIN jrs_character_creator cc ON cc.charid = c.charidentifier
            LEFT JOIN jrs_barber jb ON jb.charid = c.charidentifier
            LEFT JOIN jrs_clothing_current jc ON jc.charid = c.charidentifier
            WHERE c.charidentifier = ?
            LIMIT 1
        ]], { tostring(reason or 'save'):sub(1, 32), tostring(actor or ''):sub(1, 128), charid })
        MySQL.update.await(([[
            DELETE FROM jrs_character_appearance_history
            WHERE charid = ? AND id NOT IN (
                SELECT id FROM (
                    SELECT id FROM jrs_character_appearance_history WHERE charid = ? ORDER BY id DESC LIMIT %d
                ) keep_rows
            )
        ]]):format(keep), { charid, charid })
    end)
    if not ok then
        print(('^3[%s] appearance snapshot for %s failed: %s^7'):format(GetCurrentResourceName(), tostring(charid), tostring(err)))
    end
    return ok
end

-- Legacy single-table saves arrive as several calls in a row; they share one snapshot.
local function snapshotCoalesced(src, charid, reason)
    src = tonumber(src)
    local state = src and jrsPlayerState[src]
    if src and not state then
        state = {}
        jrsPlayerState[src] = state
    end
    local now = os.time()
    if state and state.lastSnapChar == charid and now - (state.lastSnapAt or 0) < CFG.history.coalesceSeconds then
        return true
    end
    local ok = JRSSnapshotAppearance(charid, reason, JRSGetIdentifier(src))
    if ok and state then
        state.lastSnapChar, state.lastSnapAt = charid, now
    end
    return ok
end

Callback.register('jrs_character_creator:GetCurrentClothes', function(source)
    local charid = GetCharIdentifier(source)
    if not charid then return {}, nil end
    return getClothingData(charid)
end)

Callback.register('jrs_character_creator:SaveCreatorClothes', function(source, clothes)
    local charid = GetCharIdentifier(source)
    if not JRSHasCreatorEditSession(source) then return false end
    if not charid or JRSIsLocked(source, 'switch', 30000) then return false end
    if type(clothes) ~= 'table' or not JRSJsonWithinLimit(clothes) then return false end

    local clothingJson = json.encode(clothes)
    local outfitId = 'creator_default_' .. tostring(charid)
    local character = jrsCore and JRSIsCallable(jrsCore.getCharacter) and jrsCore.getCharacter(tonumber(source)) or nil
    local skin = character and decodeJson(character.skin, {}) or {}
    local gender = skin.sex == 'mp_female' and 'female' or 'male'

    snapshotCoalesced(source, charid, 'clothes')
    local committed = MySQL.transaction.await({
        { query = [[
            INSERT INTO jrs_clothing_current (charid, clothes, outfit_id)
            VALUES (?, ?, ?)
            ON DUPLICATE KEY UPDATE
                clothes = VALUES(clothes),
                outfit_id = VALUES(outfit_id)
        ]], values = { charid, clothingJson, outfitId } },
        { query = [[
            INSERT INTO jrs_clothing_outfits
                (charid, outfit_id, price, name, clothes, singleitems, gender)
            VALUES (?, ?, 0, 'Default', ?, '{}', ?)
            ON DUPLICATE KEY UPDATE
                charid = VALUES(charid),
                price = 0,
                name = 'Default',
                clothes = VALUES(clothes),
                singleitems = '{}',
                gender = VALUES(gender)
        ]], values = { charid, outfitId, clothingJson, gender } },
        { query = 'UPDATE jrs_characters SET compPlayer = ? WHERE charidentifier = ?', values = { clothingJson, charid } },
    })
    if committed ~= true then return false end
    if GetCharIdentifier(source) ~= charid then return false end
    if character then
        character.comp = clothingJson
        character.components = clothingJson
    end
    pcall(function() exports.jrs_core:RefreshAppearanceCache(charid) end)
    JRSCloseCreatorEditSession(source)
    JRSAudit('appearance_save', { src = source, charid = charid, details = { via = 'SaveCreatorClothes' } })
    return true
end)

Callback.register('jrs_character_creator:GetPedData', function(source)
    local charid = GetCharIdentifier(source)
    if not charid then return {} end

    local row = MySQL.single.await([[
        SELECT cc.peddata, c.skinPlayer
        FROM jrs_characters c
        LEFT JOIN jrs_character_creator cc ON cc.charid = c.charidentifier
        WHERE c.charidentifier = ?
        LIMIT 1
    ]], { charid })
    if not row then return {} end

    local creatorData = decodeJson(row.peddata, {})
    if next(creatorData) ~= nil then return creatorData end

    local legacySkin = decodeJson(row.skinPlayer, {})
    if next(legacySkin) ~= nil and type(BuildCreatorPedDataFromLegacy) == 'function' then
        return BuildCreatorPedDataFromLegacy(legacySkin)
    end

    return {}
end)

Callback.register('jrs_character_creator:GetCurrentHairs', function(source)
    local charid = GetCharIdentifier(source)
    if not charid then return {}, '0', {}, {} end
    return getHairData(charid)
end)

Callback.register('jrs_character_creator:GetCurrentHairsOnCharacter', function(source, charid)
    charid = JRSCharId(charid)
    if not charid or not ownsCharacter(source, charid) then return {}, '0', {}, {} end
    return getHairData(charid)
end)

-- Only these keys of the creator's payload are ever read. Anything else the
-- client adds (coords, pedspawn, ...) is dropped before it reaches server state.
local CREATE_PAYLOAD_KEYS = {
    firstname = true, lastname = true, nickname = true, occupation = true, lore = true,
    birthdate = true, gender = true, spawnLocationKey = true, SpawnLocationKey = true,
    SpawnLocationId = true, skintone = true, head = true, headType = true, body = true,
    legs = true, overlays = true, _clothes = true, _barber = true, age = true,
}

Callback.register('jrs_character_creator:CreateNewCharacter', function(source, data, cachePedData)
    JRSCreateTrace('callback.received', source, type(data), type(cachePedData))
    -- These early rejections used to return silently: the client assumes the
    -- server already showed a toast for 'invalid_data', so the player was sent
    -- back to the creator with no message at all. Always say why.
    local function rejectPayload(why)
        printconsole(('Character creation payload rejected for %s: %s'):format(tostring(source), tostring(why)))
        local text = identityMessage(source, why) or identityMessage(source, 'invalid_data')
        if text then TriggerClientEvent('jrs_core:sendRightTipNotification', source, text, 8000) end
        return false, 'invalid_data'
    end
    if type(data) ~= 'table' then
        JRSCreateTrace('callback.rejected', source, 'payload_not_table')
        return rejectPayload('payload_not_table')
    end
    -- Appearance is optional: a missing/partial set is merged with defaults later.
    if type(cachePedData) ~= 'table' then cachePedData = {} end
    local limits = CFG.limits
    -- Whitelist FIRST, then bound what is kept. The client also sends coords /
    -- pedspawn as native vector3 values (dropped here); bounding the raw table
    -- would reject every real request ('bad_value') and send the player back
    -- to the selector.
    local clean = JRSPickKeys(data, CREATE_PAYLOAD_KEYS)
    local okData, whyData = JRSTableWithinLimits(clean)
    local okPed, whyPed = JRSTableWithinLimits(cachePedData)
    if not okData or not okPed then
        JRSCreateTrace('callback.rejected', source, 'limits', tostring(whyData or whyPed))
        return rejectPayload((okData and 'peddata_' or 'data_') .. tostring(whyData or whyPed))
    end
    -- the whole request, not just each part, must stay bounded
    local okEncode, encoded = pcall(json.encode, clean)
    if not okEncode then return rejectPayload('json_encode_failed') end
    if #encoded > limits.maxJsonBytes * 3 then return rejectPayload('too_large_' .. tostring(#encoded)) end

    for _, key in ipairs({ 'firstname', 'lastname', 'nickname', 'occupation', 'lore', 'birthdate', 'gender',
                           'spawnLocationKey', 'SpawnLocationKey' }) do
        if clean[key] ~= nil and type(clean[key]) ~= 'string' then clean[key] = nil end
    end
    for _, key in ipairs({ 'skintone', 'head', 'headType', 'body', 'legs', 'SpawnLocationId', 'age' }) do
        if clean[key] ~= nil then clean[key] = JRSNumberInRange(clean[key], -2147483648, 4294967295) end
    end
    if clean.overlays ~= nil and type(clean.overlays) ~= 'table' then clean.overlays = nil end
    clean._pedData = cachePedData
    local result, reason = CreateNewCharacter(source, clean)
    JRSCreateTrace('callback.done', source, result and 'ok' or 'failed', tostring(reason or ''))
    return result, reason
end)

Callback.register('jrs_character_creator:SavePreset', function(source, hairstyleCache, overlayLayers, presetName, outfitId, isMale)
    local charid = GetCharIdentifier(source)
    if not JRSHasCreatorEditSession(source) then return false, '0' end
    if not charid or JRSIsLocked(source, 'switch', 30000) then return false, '0' end
    if not JRSJsonWithinLimit(hairstyleCache) or not JRSJsonWithinLimit(overlayLayers) then return false, '0' end

    local name = JRSCleanText(presetName or 'Base', 80)
    if name == '' then name = 'Base' end
    local presetOutfitId = ResolveJRSBarberOutfitId(charid, outfitId, name)
    local activeOutfitId = presetOutfitId
    local gender = (isMale == true or isMale == 1) and 'male' or 'female'
    local hairstyleJson = json.encode(hairstyleCache)
    local overlaysJson = json.encode(overlayLayers)

    snapshotCoalesced(source, charid, 'barber_preset')
    local committed = MySQL.transaction.await({
        { query = 'DELETE FROM jrs_barber_preset WHERE charid = ? AND name = ?', values = { charid, name } },
        { query = [[
            INSERT INTO jrs_barber_preset
                (charid, outfit_id, price, name, hairstyle, overlays, gender)
            VALUES (?, ?, 0, ?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE
                charid = VALUES(charid),
                price = VALUES(price),
                name = VALUES(name),
                hairstyle = VALUES(hairstyle),
                overlays = VALUES(overlays),
                gender = VALUES(gender)
        ]], values = { charid, presetOutfitId, name, hairstyleJson, overlaysJson, gender } },
        { query = [[
            INSERT INTO jrs_barber
                (charid, hairstyle, overlays, permanentoverlay, outfit_id)
            VALUES (?, ?, ?, '[]', ?)
            ON DUPLICATE KEY UPDATE
                hairstyle = VALUES(hairstyle),
                overlays = VALUES(overlays),
                outfit_id = VALUES(outfit_id)
        ]], values = { charid, hairstyleJson, overlaysJson, activeOutfitId } },
    })
    if committed ~= true then return false, '0' end
    JRSAudit('appearance_save', { src = source, charid = charid, details = { via = 'SavePreset' } })
    return true, activeOutfitId
end)

Callback.register('jrs_character_creator:UpdatePedData', function(source, cachePedData, overlayLayers)
    local charid = GetCharIdentifier(source)
    if not JRSHasCreatorEditSession(source) then return false end
    if not charid or JRSIsLocked(source, 'switch', 30000) then return false end
    if not JRSJsonWithinLimit(cachePedData) then return false end
    if overlayLayers ~= nil and not JRSJsonWithinLimit(overlayLayers) then return false end

    local pedDataJson = json.encode(cachePedData)
    snapshotCoalesced(source, charid, 'peddata')
    MySQL.query.await([[
        INSERT INTO jrs_character_creator (charid, peddata, informations)
        VALUES (?, ?, '{}')
        ON DUPLICATE KEY UPDATE
            peddata = VALUES(peddata)
    ]], { charid, pedDataJson })
    -- Creator height changed: jrs_admin must re-read it (no admin row = creator height).
    TriggerEvent('jrs_admin:playerScale:forgetCreatorScale', charid)

    -- Keep the legacy base skin used by jrs_character in sync after Second Chance edits.
    if type(BuildJRSBaseSkin) == 'function' then
        local baseSkin = BuildJRSBaseSkin(cachePedData, overlayLayers)
        local skinJson = json.encode(baseSkin)
        MySQL.update.await('UPDATE jrs_characters SET skinPlayer = ? WHERE charidentifier = ?', { skinJson, charid })

        local character = jrsCore and JRSIsCallable(jrsCore.getCharacter) and jrsCore.getCharacter(tonumber(source)) or nil
        if character and tonumber(character.charIdentifier) == tonumber(charid) then
            character.skin = skinJson
        end
    end

    pcall(function() exports.jrs_core:RefreshAppearanceCache(charid) end)
    TriggerEvent('jrs_pedmenu:server:creatorRefresh', tonumber(source), false)
    JRSAudit('appearance_save', { src = source, charid = charid, details = { via = 'UpdatePedData' } })
    return true
end)

-- Commit the editor's complete appearance together. A failed clothing/barber
-- write must not leave a saved face paired with the old outfit.
Callback.register('jrs_character_creator:SaveAppearance', function(source, pedData, overlays, hairstyle, clothes)
    source = tonumber(source)
    local charid = GetCharIdentifier(source)
    if not charid or not JRSHasCreatorEditSession(source) then return false, 'session_expired' end
    if JRSIsLocked(source, 'switch', 30000) then return false, 'busy' end
    if not JRSLock(source, 'appearance', 30000) then return false, 'busy' end
    if not JRSJsonWithinLimit(pedData)
        or not JRSJsonWithinLimit(overlays)
        or not JRSJsonWithinLimit(hairstyle)
        or not JRSJsonWithinLimit(clothes) then
        JRSUnlock(source, 'appearance')
        return false, 'invalid_data'
    end

    local sessionExpiry = jrsCreatorEditSessions[source]
    local ok, saved = pcall(function()
        local skinJson = json.encode(BuildJRSBaseSkin(pedData, overlays))
        local pedJson, clothesJson = json.encode(pedData), json.encode(clothes)
        local hairJson, overlaysJson = json.encode(hairstyle), json.encode(overlays)
        local gender = pedData.gender == 'Female' and 'female' or 'male'
        local outfitId = 'creator_default_' .. tostring(charid)
        local barberId = ResolveJRSBarberOutfitId(charid, nil, 'Base')
        if GetCharIdentifier(source) ~= charid or not JRSHasCreatorEditSession(source)
            or jrsCreatorEditSessions[source] ~= sessionExpiry then return false end

        JRSSnapshotAppearance(charid, 'save', JRSGetIdentifier(source))

        local committed = MySQL.transaction.await({
            { query = [[INSERT INTO jrs_character_creator (charid, peddata, informations)
                VALUES (?, ?, '{}') ON DUPLICATE KEY UPDATE peddata = VALUES(peddata)]],
                values = { charid, pedJson } },
            { query = 'UPDATE jrs_characters SET skinPlayer = ?, compPlayer = ? WHERE charidentifier = ?',
                values = { skinJson, clothesJson, charid } },
            { query = 'DELETE FROM jrs_barber_preset WHERE charid = ? AND name = ?', values = { charid, 'Base' } },
            { query = [[INSERT INTO jrs_barber_preset (charid, outfit_id, price, name, hairstyle, overlays, gender)
                VALUES (?, ?, 0, 'Base', ?, ?, ?)]], values = { charid, barberId, hairJson, overlaysJson, gender } },
            { query = [[INSERT INTO jrs_barber (charid, hairstyle, overlays, permanentoverlay, outfit_id)
                VALUES (?, ?, ?, '[]', ?) ON DUPLICATE KEY UPDATE hairstyle = VALUES(hairstyle),
                overlays = VALUES(overlays), outfit_id = VALUES(outfit_id)]],
                values = { charid, hairJson, overlaysJson, barberId } },
            { query = [[INSERT INTO jrs_clothing_current (charid, clothes, outfit_id) VALUES (?, ?, ?)
                ON DUPLICATE KEY UPDATE clothes = VALUES(clothes), outfit_id = VALUES(outfit_id)]],
                values = { charid, clothesJson, outfitId } },
            { query = [[INSERT INTO jrs_clothing_outfits (charid, outfit_id, price, name, clothes, singleitems, gender)
                VALUES (?, ?, 0, 'Default', ?, '{}', ?) ON DUPLICATE KEY UPDATE
                price = 0, name = 'Default', clothes = VALUES(clothes), singleitems = '{}', gender = VALUES(gender)]],
                values = { charid, outfitId, clothesJson, gender } },
        })
        TriggerEvent('jrs_admin:playerScale:forgetCreatorScale', charid)
        if committed ~= true then return false end
        local character = jrsCore and JRSIsCallable(jrsCore.getCharacter) and jrsCore.getCharacter(tonumber(source)) or nil
        if character and tonumber(character.charIdentifier) == tonumber(charid) then
            character.skin, character.comp, character.components = skinJson, clothesJson, clothesJson
        end
        if jrsCreatorEditSessions[source] == sessionExpiry then JRSCloseCreatorEditSession(source) end
        pcall(function() exports.jrs_core:RefreshAppearanceCache(charid) end)
        if GetCharIdentifier(source) == charid then
            TriggerEvent('jrs_pedmenu:server:creatorRefresh', tonumber(source), false)
        end
        JRSAudit('appearance_save', { src = source, charid = charid, details = { via = 'SaveAppearance' } })
        return true
    end)
    JRSUnlock(source, 'appearance')
    if not ok then printconsole('SaveAppearance failed:', tostring(saved)) end
    if ok and saved == true then return true end
    return false, ok and 'save_failed' or 'server_error'
end)


Callback.register('jrs_character_creator:GetCurrentOverlays', function(source)
    local charid = GetCharIdentifier(source)
    if not charid then return {}, {} end
    local _, _, makeup, permanent = getHairData(charid)
    return makeup, permanent
end)

Callback.register('jrs_barber:GetCurrentOverlays', function(source, charid)
    local targetCharId = tonumber(charid) or GetCharIdentifier(source)
    if not targetCharId or not ownsCharacter(source, targetCharId) then return {}, {} end
    local _, _, makeup, permanent = getHairData(targetCharId)
    return makeup, permanent
end)
end

-- ============================================================================
-- Module: integration/jrs_server.lua
-- ============================================================================
do
if CreatorConfig.framework == 'jrs_core' then
    local creatingCharacters = {}
    local creatingIdentifiers = {}     -- identifier -> true while a creation runs (double-create guard)
    local claimedNames = {}            -- normalised full name -> source (name uniqueness race guard)
    local deletingChars = {}           -- charid -> true while a delete / purge runs (double-delete guard)
    local activeAgingSessions = {}
    local agingColumnsReady = false
    local agingColumnsChecked = false
    local core = jrsCore

    CreateThread(function()
        for _ = 1, 480 do
            if type(core) == 'table' and JRSIsCallable(core.getUser) then return end
            local ok, api = pcall(function() return exports.jrs_core:getCoreApi() end)
            if ok and api then core = api end
            Wait(250)
        end
        print(('^1[%s] jrs_core API did not become usable within 2 minutes^7'):format(GetCurrentResourceName()))
    end)

    local function notify(source, message, duration)
        local player = tonumber(source)
        local state = player and Player(player) and Player(player).state or nil
        if state and state.jrsCharacterGate == true then
            return
        end
        TriggerClientEvent('jrs_core:sendRightTipNotification', player, tostring(message), tonumber(duration) or 4000)
    end

    local getIdentifier = JRSGetIdentifier

    local function getUser(source)
        return core and core.getUser and core.getUser(tonumber(source)) or nil
    end

    local function selectCoreCharacter(source, charid, characterRow)
        source = tonumber(source)
        charid = tonumber(charid)
        if not source or not charid or type(characterRow) ~= 'table' then
            return false
        end

        characterRow.charidentifier = tonumber(characterRow.charidentifier or charid)
        characterRow.charIdentifier = characterRow.charidentifier
        if not characterRow.identifier then
            characterRow.identifier = getIdentifier(source)
        end

        local lastReason = 'unknown'
        for attempt = 1, 12 do
            if GetResourceState('jrs_core') ~= 'started' then
                lastReason = 'jrs_core_not_started'
            else
                -- Primary path: a real cross-resource server export. Do not
                -- depend on function fields inside the getCoreApi event table.
                local ok, selected, reason = pcall(function()
                    return exports['jrs_core']:SelectCharacterFromRow(source, characterRow)
                end)

                if ok and selected == true then
                    return true
                end

                if ok then
                    lastReason = tostring(reason or 'selection_rejected')
                else
                    lastReason = 'core_export_error:' .. tostring(selected)
                end

                -- Compatibility fallback for installations where the core
                -- table is available in the same runtime/API implementation.
                core = exports.jrs_core:getCoreApi()

                if core and JRSIsCallable(core.SelectCharacterFromRow) then
                    local fallbackOk, fallbackSelected, fallbackReason = pcall(
                        core.SelectCharacterFromRow,
                        source,
                        characterRow
                    )
                    if fallbackOk and fallbackSelected == true then
                        return true
                    end
                    lastReason = fallbackOk
                        and tostring(fallbackReason or lastReason)
                        or ('core_table_error:' .. tostring(fallbackSelected))
                end
            end

            Wait(attempt < 4 and 250 or 500)
        end

        print(('^1[jrs_character] Failed to select character %s for source %s. Reason: %s^7')
            :format(tostring(charid), tostring(source), tostring(lastReason)))
        return false
    end

    local function getActiveCharacter(source)
        if core and JRSIsCallable(core.getCharacter) then
            return core.getCharacter(tonumber(source))
        end
        local user = getUser(source)
        return user and user.getUsedCharacter or nil
    end

    function GetCharIdentifier(targetID)
        local character = getActiveCharacter(targetID)
        return character and tonumber(character.charIdentifier) or nil
    end

    function GetCharGroup(targetID)
        local user = getUser(targetID)
        return user and user.group or 'user'
    end

    -- ------------------------------------------------------------------------
    -- Slots (config table + per-identifier overrides + export)
    -- ------------------------------------------------------------------------
    -- Resolution order, each step overriding the one before it:
    --   default -> jrs_core users.chars / chars_override (useCoreLimit) -> role -> identifier
    -- The result is clamped to 1..Config.Creator.Slots.max.
    local function resolveSlots(identifierList, primaryIdentifier, group, liveUserChars)
        local S = CFG.slots
        local slots, origin = S.default, 'default'

        if S.useCoreLimit then
            local live = tonumber(liveUserChars)
            if live then slots, origin = live, 'core_user' end
            if primaryIdentifier then
                local ok, row = pcall(MySQL.single.await,
                    'SELECT chars_override, chars FROM jrs_users WHERE identifier = ? LIMIT 1', { primaryIdentifier })
                if ok and row then
                    local dbSlots = tonumber(row.chars_override) or tonumber(row.chars)
                    if dbSlots and dbSlots > 0 then slots, origin = dbSlots, 'core_db' end
                end
            end
        end

        if group and S.role[group] then slots, origin = S.role[group], 'role' end

        for _, id in ipairs(identifierList or {}) do
            local override = S.identifier[tostring(id):lower()]
            if override then slots, origin = override, 'identifier' break end
        end

        slots = math.max(1, math.min(S.hardMax, math.floor(tonumber(slots) or 1)))
        return slots, origin
    end

    local function getSlotLimit(source)
        source = tonumber(source)
        local user = getUser(source)
        local limit, origin = resolveSlots(GetPlayerIdentifiers(source), getIdentifier(source),
            GetCharGroup(source), user and user.chars or nil)
        return limit, origin
    end

    -- Number of characters of one account that count against its slots
    -- (characters inside the soft-delete grace period do not).
    local function countActiveCharacters(identifier)
        local sql = 'SELECT COUNT(*) FROM jrs_characters c WHERE c.identifier = ?'
        if JRSSchema.softDelete then
            sql = sql .. ' AND NOT EXISTS (SELECT 1 FROM jrs_character_softdelete s WHERE s.charid = c.charidentifier)'
        end
        return tonumber(MySQL.scalar.await(sql, { identifier })) or 0
    end

    JRSIsSoftDeleted = function(charid)
        charid = JRSCharId(charid)
        if not charid or not JRSSchema.softDelete then return false end
        local ok, found = pcall(MySQL.scalar.await, 'SELECT 1 FROM jrs_character_softdelete WHERE charid = ? LIMIT 1', { charid })
        return ok and found ~= nil
    end

    -- ------------------------------------------------------------------------
    -- Player facing messages that are not in locales/*.lua (English + Arabic)
    -- ------------------------------------------------------------------------
    local function playerLang(source)
        local ok, lang = pcall(function() return JrsLang and JrsLang.Of(source) end)
        return (ok and lang == 'ar') and 'ar' or 'en'
    end

    local IDENTITY_MESSAGES = {
        name_required     = { 'A first name and a last name are required.', (JRS_AR.text_aa322926dae7262b) },
        name_too_short    = { 'That name is too short.', (JRS_AR.text_751584634b2926bd) },
        name_too_long     = { 'That name is too long.', (JRS_AR.text_08e01a6c013a8dd7) },
        name_charset      = { 'The name contains characters that are not allowed.', (JRS_AR.text_2099c83420881c5b) },
        name_format       = { 'The name format is invalid (misplaced spaces or symbols).', (JRS_AR.text_02d71ff1a19176d7) },
        name_repeated     = { 'The name repeats the same character too many times.', (JRS_AR.text_bf0d066b313a2df5) },
        name_mixed_script = { 'Arabic and Latin letters cannot be mixed in one word.', (JRS_AR.text_f69b1fdfc91e1de1) },
        name_too_many_words = { 'The name has too many words.', (JRS_AR.text_38388acd3d212913) },
        name_banned       = { 'The text contains a word that is not allowed.', (JRS_AR.text_a07b059060d86c52) },
        name_taken        = { 'Name is taken - try another one.', (JRS_AR.text_67b268eaadb6d74d) },
        occupation_required = { 'An occupation is required.', (JRS_AR.text_8f437c749d895244) },
        nickname_required = { 'A nickname is required (2-25 characters).', (JRS_AR.text_ad081bdc7ace74bb) },
        lore_required     = { 'A character story is required (at least 10 characters).', (JRS_AR.text_5e81456c5bce20fc) },
        lore_too_short    = { 'The character story is too short (at least 10 characters).', (JRS_AR.text_9e68e5d1e40d29f6) },
        birth_too_early   = { 'That birth year is earlier than allowed.', (JRS_AR.text_05e85ed88b56b367) },
        busy              = { 'Another character action is still running. Try again in a moment.', (JRS_AR.text_5ea6682b318e6739) },
        already_playing   = { 'You cannot create a character while another one is loaded.', (JRS_AR.text_97a6e42b2e312325) },
        slots_full        = { 'You have reached your character limit.', (JRS_AR.text_5c8c4df7ec6c0fa1) },
        birth_invalid     = { 'Birth date was not valid. Try again.', (JRS_AR.text_84c9353a41286bb2) },
        birth_too_young   = { 'Character is too young. Pick an older age.', (JRS_AR.text_78507a0f662ddf35) },
        no_spawn          = { 'No starting city is available. Contact staff.', (JRS_AR.text_7cba3e443da5beb5) },
        invalid_data      = { 'The character data was rejected. Review the creator and try again.', (JRS_AR.text_64afb3acfd1433c4) },
        invalid_ped       = { 'The selected character model is not valid.', (JRS_AR.text_b69ee4d1ee1f746d) },
        ped_not_allowed   = { 'You are not allowed to use that character model.', (JRS_AR.text_ea7715558a156857) },
        not_ready         = { 'Your account is not ready yet. Try again in a moment.', (JRS_AR.text_19d926d0ad33a0cf) },
        schema_not_ready  = { 'The character database is still starting up. Try again in a moment.', (JRS_AR.text_85c9f24bd0ecf8a9) },
        core_timeout      = { 'Creating the character took too long. Try again.', (JRS_AR.text_6a8d2c22a1752be4) },
        core_failed       = { 'The character could not be created. Try again.', (JRS_AR.text_3c2900c162804f70) },
        save_failed       = { 'The character could not be saved. Nothing was created; try again.', (JRS_AR.text_833f3868a800c448) },
        select_failed     = { 'The character was created but could not be loaded. Pick it from the selector.', (JRS_AR.text_492862567af8a6b2) },
        server_error      = { 'A server error stopped the creation. Nothing was created; try again.', (JRS_AR.text_c0c38ab71aea08e2) },
    }

    local function identityMessage(source, reason)
        local entry = IDENTITY_MESSAGES[reason]
        if not entry then return nil end
        return playerLang(source) == 'ar' and entry[2] or entry[1]
    end

    -- Notification that is NOT swallowed by the character gate (creator rejections
    -- must be visible while the gate is still up).
    local creationNotified = {}        -- source -> true once a creation failure toast was sent
    local function notifyForce(source, message, duration)
        local player = tonumber(source)
        if not player or not message then return end
        creationNotified[player] = true
        TriggerClientEvent('jrs_core:sendRightTipNotification', player, tostring(message), tonumber(duration) or 5000)
    end

    -- Validates and normalises the identity part of a creation request.
    -- Returns fields, nil on success or nil, reasonCode.
    local function validateIdentity(data)
        local rules = CFG.identity
        local firstname, reason = JRSValidateNamePart(data.firstname, rules)
        if not firstname then return nil, reason end
        local lastname
        lastname, reason = JRSValidateNamePart(data.lastname, rules)
        if not lastname then return nil, reason end

        local fields = {
            firstname = firstname,
            lastname = lastname,
            nickname = JRSCleanText(data.nickname, rules.nicknameMaxLength),
            occupation = JRSCleanText(data.occupation, rules.occupationMaxLength),
            lore = JRSCleanText(data.lore, 4000),
        }
        if rules.requireOccupation and fields.occupation == '' then return nil, 'occupation_required' end

        -- Nickname: same charset rules as names, digits allowed, 2-25 characters.
        if rules.requireNickname then
            if fields.nickname == '' then return nil, 'nickname_required' end
            local nickRules = {}
            for k, v in pairs(rules) do nickRules[k] = v end
            nickRules.allowDigits = true
            nickRules.minLength = rules.nicknameMinLength
            nickRules.maxLength = rules.nicknameRuleMaxLength
            nickRules.maxWords = math.max(rules.maxWords, 3)
            nickRules.autoCapitalize = false
            local nick, nickReason = JRSValidateNamePart(fields.nickname, nickRules)
            if not nick then return nil, nickReason end
            fields.nickname = nick
        end
        -- Story: required, 10-400 characters after sanitising (longer text is cut at 400).
        if rules.requireLore then
            fields.lore = JRSCleanText(data.lore, rules.loreMaxLength)
            if fields.lore == '' then return nil, 'lore_required' end
            if (utf8.len(fields.lore) or 0) < rules.loreMinLength then return nil, 'lore_too_short' end
        end

        for field, enabled in pairs(rules.checkBannedIn) do
            if enabled and JRSContainsBannedWord(fields[field], rules.bannedFolded, rules.bannedMode) then
                return nil, 'name_banned'
            end
        end
        return fields
    end

    local function nameClaimKey(identifier, firstname, lastname)
        local mode = CFG.identity.uniqueness
        local base = (firstname .. '|' .. lastname):lower()
        if mode == 'account' then return tostring(identifier) .. '|' .. base end
        return base
    end

    -- Does an ACTIVE character (soft-deleted ones do not count) already use this name?
    local function nameExists(identifier, firstname, lastname, excludeCharId)
        local mode = CFG.identity.uniqueness
        if mode == 'none' then return false end
        local sql = 'SELECT 1 FROM jrs_characters c WHERE LOWER(c.firstname) = LOWER(?) AND LOWER(c.lastname) = LOWER(?)'
        local params = { firstname, lastname }
        if mode == 'account' then
            sql = sql .. ' AND c.identifier = ?'
            params[#params + 1] = identifier
        end
        if excludeCharId then
            sql = sql .. ' AND c.charidentifier <> ?'
            params[#params + 1] = excludeCharId
        end
        if JRSSchema.softDelete then
            sql = sql .. ' AND NOT EXISTS (SELECT 1 FROM jrs_character_softdelete s WHERE s.charid = c.charidentifier)'
        end
        local ok, found = pcall(MySQL.scalar.await, sql .. ' LIMIT 1', params)
        if not ok then
            print(('^3[%s] name uniqueness query failed (%s); check skipped^7'):format(GetCurrentResourceName(), tostring(found)))
            return false
        end
        return found ~= nil
    end

    -- Identity pre-check, asked by the creator when the player leaves the
    -- identity page. Same rules as CreateNewCharacter (charset, mixed script,
    -- repeated letters, nickname 2-25, story 10-400, banned words, unique
    -- name, free slot), so a bad identity is refused HERE instead of only after
    -- appearance + ID card + spawn city, which sent the player back to the
    -- appearance editor. Read-only: nothing is claimed or written.
    -- Returns true | false, reasonCode, field, message.
    Callback.register('jrs_character_creator:ValidateIdentity', function(source, data)
        source = tonumber(source)
        if not source or type(data) ~= 'table' then return false, 'invalid_data', nil, identityMessage(source, 'invalid_data') end
        local clean = {}
        for _, key in ipairs({ 'firstname', 'lastname', 'nickname', 'occupation', 'lore' }) do
            if type(data[key]) == 'string' then clean[key] = data[key]:sub(1, 8192) end
        end
        local function fail(reason, field)
            return false, reason, field, identityMessage(source, reason)
        end
        local rules = CFG.identity
        local _, firstReason = JRSValidateNamePart(clean.firstname, rules)
        if firstReason then return fail(firstReason, 'characterName') end
        local _, lastReason = JRSValidateNamePart(clean.lastname, rules)
        if lastReason then return fail(lastReason, 'characterSurname') end
        local fields, reason = validateIdentity(clean)
        if not fields then
            local field = nil
            if reason == 'lore_required' or reason == 'lore_too_short' then field = 'characterLore'
            elseif reason == 'occupation_required' then field = 'characterOccupation'
            elseif reason ~= 'name_banned' then field = 'characterTitle' end -- names passed above: the nickname failed
            return fail(reason, field)
        end
        local identifier = getIdentifier(source)
        if identifier then
            if countActiveCharacters(identifier) >= getSlotLimit(source) then return fail('slots_full') end
            if CFG.identity.uniqueness ~= 'none' and nameExists(identifier, fields.firstname, fields.lastname) then
                return fail('name_taken', 'characterName')
            end
        end
        return true
    end)

    local function getPedPermission(source)
        local identifier = getIdentifier(source)
        local group = GetCharGroup(source)
        local allowed = CreatorConfig.PedPermission.default == true
        if CreatorConfig.PedPermission.role[group] ~= nil then
            allowed = CreatorConfig.PedPermission.role[group] == true
        end
        if identifier and CreatorConfig.PedPermission.identifier[identifier] ~= nil then
            allowed = CreatorConfig.PedPermission.identifier[identifier] == true
        end
        return allowed
    end

    local function decode(value, fallback)
        if type(value) == 'table' then return value end
        if type(value) ~= 'string' or value == '' then return fallback or {} end
        local ok, result = pcall(json.decode, value)
        return ok and type(result) == 'table' and result or (fallback or {})
    end

    local profileColumnsReady = false

    local function ensureCharacterProfileColumns()
        local statements = {
            [[ALTER TABLE `jrs_characters`
                ADD COLUMN IF NOT EXISTS `dateofbirth` DATE NULL]],
            [[ALTER TABLE `jrs_characters`
                ADD COLUMN IF NOT EXISTS `nickname` VARCHAR(50)
                CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL DEFAULT '']],
            [[ALTER TABLE `jrs_characters`
                ADD COLUMN IF NOT EXISTS `occupation` VARCHAR(80)
                CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL DEFAULT '']]
        }

        local allSucceeded = true
        for _, statement in ipairs(statements) do
            local ok, err = pcall(JRSRunIdempotentAlter, statement)
            if not ok then
                allSucceeded = false
                print(('^3[jrs_character] Character profile migration warning: %s^7'):format(tostring(err)))
            end
        end

        -- Older databases create `characters` as latin1 and jrs_core adds
        -- character_desc without a charset, so it inherited latin1. Any Arabic
        -- lore then made the creator's profile UPDATE throw halfway through
        -- creation, leaving a character with no clothes, hair or birth date.
        local descOk, descColumn = pcall(function()
            return MySQL.single.await([[
                SELECT CHARACTER_SET_NAME AS charset
                FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = DATABASE()
                  AND TABLE_NAME = 'jrs_characters'
                  AND COLUMN_NAME = 'character_desc'
                LIMIT 1
            ]])
        end)
        if descOk and descColumn and tostring(descColumn.charset or ''):lower() ~= 'utf8mb4' then
            local ok, err = pcall(function()
                MySQL.query.await([[ALTER TABLE `jrs_characters`
                    MODIFY COLUMN `character_desc` VARCHAR(512)
                    CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL DEFAULT '']])
            end)
            if not ok then
                allSucceeded = false
                print(('^3[jrs_character] character_desc utf8mb4 migration warning: %s^7'):format(tostring(err)))
            end
        end

        if allSucceeded then
            local dateColumn = MySQL.single.await("SHOW COLUMNS FROM `jrs_characters` LIKE 'dateofbirth'")
            local nicknameColumn = MySQL.single.await("SHOW COLUMNS FROM `jrs_characters` LIKE 'nickname'")
            local occupationColumn = MySQL.single.await("SHOW COLUMNS FROM `jrs_characters` LIKE 'occupation'")
            profileColumnsReady = dateColumn ~= nil and nicknameColumn ~= nil and occupationColumn ~= nil
        end

        return profileColumnsReady
    end

    local function normalizeBirthDate(value)
        value = tostring(value or '')
        -- oxmysql returns a DATE column as a JS Date unless the connection
        -- string sets dateStrings, which serializes across the export bridge
        -- as an ISO datetime ("1881-01-17T00:00:00.000Z"). Match the leading
        -- date only so that trailing time/zone text never breaks this.
        local year, month, day = value:match('^(%d%d%d%d)%-(%d%d)%-(%d%d)')
        year, month, day = tonumber(year), tonumber(month), tonumber(day)
        if not year or not month or not day or year < 1 or month < 1 or month > 12 then
            return nil, '', '', ''
        end

        local daysInMonth = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
        local leap = (year % 4 == 0 and year % 100 ~= 0) or (year % 400 == 0)
        if leap then daysInMonth[2] = 29 end
        if day < 1 or day > daysInMonth[month] then
            return nil, '', '', ''
        end

        return ('%04d-%02d-%02d'):format(year, month, day),
            tostring(day), tostring(month), tostring(year)
    end

    local function isPlaytimeAgingEnabled()
        return tostring(Config and Config.AgingMode or ''):lower() == 'playtime'
    end

    local function secondsPerAgeYear()
        local hours = tonumber(Config and Config.HoursPerYear) or 100
        return math.max(1, math.floor(hours * 3600))
    end

    -- The world's "today". Red Dead is set in 1899, so ages are measured from
    -- Config.WorldDate rather than from the real-world clock - measuring against
    -- os.date() is what forced players to enter modern birth years (the live
    -- data still holds 2008 and 1990) just to clear the minimum-age check.
    local function worldToday()
        local world = type(Config) == 'table' and type(Config.WorldDate) == 'table' and Config.WorldDate or nil
        return {
            year  = math.floor(tonumber(world and world.year) or 1899),
            month = math.max(1, math.min(12, math.floor(tonumber(world and world.month) or 1))),
            day   = math.max(1, math.min(31, math.floor(tonumber(world and world.day) or 1))),
        }
    end

    local function calculateBaseAge(birthdate)
        local normalized = normalizeBirthDate(birthdate)
        if not normalized then return 0 end

        local year, month, day = normalized:match('^(%d%d%d%d)%-(%d%d)%-(%d%d)$')
        year, month, day = tonumber(year), tonumber(month), tonumber(day)
        local now = worldToday()
        local age = now.year - year
        if now.month < month or (now.month == month and now.day < day) then
            age = age - 1
        end
        return math.max(0, math.min(250, age))
    end

    local function calculatePlaytimeAge(baseAge, playtimeSeconds)
        local minAge = math.max(1, math.floor(tonumber(Config and Config.MinimumAge) or 18))
        baseAge = math.max(minAge, tonumber(baseAge) or minAge)
        playtimeSeconds = math.max(0, tonumber(playtimeSeconds) or 0)
        return math.floor(baseAge + (playtimeSeconds / secondsPerAgeYear()))
    end

    local function ensureCharacterAgingColumns()
        if not isPlaytimeAgingEnabled() then return false end
        if agingColumnsChecked then return agingColumnsReady end
        agingColumnsChecked = true

        local statements = {
            [[ALTER TABLE `jrs_characters`
                ADD COLUMN IF NOT EXISTS `playtime_seconds` BIGINT UNSIGNED NOT NULL DEFAULT 0]],
            [[ALTER TABLE `jrs_characters`
                ADD COLUMN IF NOT EXISTS `base_age` SMALLINT UNSIGNED NULL DEFAULT NULL]],
            [[ALTER TABLE `jrs_characters`
                ADD COLUMN IF NOT EXISTS `age_years` SMALLINT UNSIGNED NULL DEFAULT NULL]]
        }

        local allSucceeded = true
        for _, statement in ipairs(statements) do
            local ok, err = pcall(JRSRunIdempotentAlter, statement)
            if not ok then
                allSucceeded = false
                print(('^3[jrs_character] Character aging migration warning: %s^7'):format(tostring(err)))
            end
        end

        if allSucceeded then
            local playtimeColumn = MySQL.single.await("SHOW COLUMNS FROM `jrs_characters` LIKE 'playtime_seconds'")
            local baseAgeColumn = MySQL.single.await("SHOW COLUMNS FROM `jrs_characters` LIKE 'base_age'")
            local ageColumn = MySQL.single.await("SHOW COLUMNS FROM `jrs_characters` LIKE 'age_years'")
            agingColumnsReady = playtimeColumn ~= nil and baseAgeColumn ~= nil and ageColumn ~= nil
        end

        if not agingColumnsReady then
            JRSDebug('Playtime aging columns are unavailable. Import sql/install.sql.')
        end
        return agingColumnsReady
    end

    local function ensureCharacterAgingState(identifier, charid, birthdate, row)
        -- Characters created before the world date moved to 1899 hold modern
        -- birth years, which now compute to 0. Never let an existing character
        -- read back as younger than the minimum; their stored base_age still
        -- wins in the playtime branch below.
        local fallbackMinAge = math.max(1, math.floor(tonumber(Config and Config.MinimumAge) or 18))
        local fallbackBaseAge = math.max(fallbackMinAge, calculateBaseAge(birthdate))
        if not isPlaytimeAgingEnabled() then
            return {
                baseAge = fallbackBaseAge,
                playtimeSeconds = 0,
                ageYears = fallbackBaseAge,
                yearsFromPlaytime = 0,
                secondsToNextYear = 0,
            }
        end

        if not ensureCharacterAgingColumns() then
            return {
                baseAge = fallbackBaseAge,
                playtimeSeconds = 0,
                ageYears = fallbackBaseAge,
                yearsFromPlaytime = 0,
                secondsToNextYear = secondsPerAgeYear(),
            }
        end

        local data = row
        if type(data) ~= 'table' or data.playtime_seconds == nil then
            data = MySQL.single.await([[
                SELECT DATE_FORMAT(dateofbirth, '%Y-%m-%d') AS dateofbirth, playtime_seconds, base_age, age_years
                FROM jrs_characters
                WHERE identifier = ? AND charidentifier = ?
                LIMIT 1
            ]], { identifier, charid }) or {}
        end

        local minAge = math.max(1, math.floor(tonumber(Config and Config.MinimumAge) or 18))
        local storedBirthDate = data.dateofbirth or birthdate
        local baseAge = tonumber(data.base_age)
        if baseAge == nil or baseAge < minAge then
            baseAge = calculateBaseAge(storedBirthDate)
        end
        baseAge = math.max(minAge, math.floor(baseAge))

        local playtimeSeconds = math.max(0, math.floor(tonumber(data.playtime_seconds) or 0))
        local ageYears = calculatePlaytimeAge(baseAge, playtimeSeconds)
        local secondsInCurrentYear = playtimeSeconds % secondsPerAgeYear()
        local secondsToNextYear = secondsPerAgeYear() - secondsInCurrentYear

        if tonumber(data.base_age) ~= baseAge or tonumber(data.age_years) ~= ageYears then
            MySQL.update.await([[
                UPDATE jrs_characters
                SET base_age = ?, age_years = ?, playtime_seconds = COALESCE(playtime_seconds, 0)
                WHERE identifier = ? AND charidentifier = ?
            ]], { baseAge, ageYears, identifier, charid })
        end

        return {
            baseAge = baseAge,
            playtimeSeconds = playtimeSeconds,
            ageYears = ageYears,
            yearsFromPlaytime = math.floor(playtimeSeconds / secondsPerAgeYear()),
            secondsToNextYear = secondsToNextYear,
        }
    end

    local function persistAgingSession(source, keepActive)
        source = tonumber(source)
        local session = source and activeAgingSessions[source] or nil
        if not session then return nil end

        local now = os.time()
        local elapsed = math.max(0, now - (tonumber(session.startedAt) or now))
        -- Move the timestamp before yielding to oxmysql so a second event cannot
        -- save the same elapsed seconds twice.
        session.startedAt = now

        local snapshot
        if elapsed > 0 and isPlaytimeAgingEnabled() and ensureCharacterAgingColumns() then
            MySQL.update.await([[
                UPDATE jrs_characters
                SET playtime_seconds = COALESCE(playtime_seconds, 0) + ?
                WHERE identifier = ? AND charidentifier = ?
            ]], { elapsed, session.identifier, session.charid })
        end

        snapshot = ensureCharacterAgingState(
            session.identifier,
            session.charid,
            session.birthdate,
            nil
        )
        local previousAge = session.ageYears
        session.ageYears = snapshot.ageYears
        session.playtimeSeconds = snapshot.playtimeSeconds

        if GetPlayerName(source) then
            local ageChanged = (previousAge ~= nil and tonumber(previousAge) ~= tonumber(snapshot.ageYears))
            TriggerClientEvent('jrs_character:ageUpdated', source, {
                age = snapshot.ageYears,
                playtimeSeconds = snapshot.playtimeSeconds,
                hoursPerYear = tonumber(Config and Config.HoursPerYear) or 100,
                secondsToNextYear = snapshot.secondsToNextYear,
                ageChanged = ageChanged,
            })
        end

        if keepActive ~= true then
            activeAgingSessions[source] = nil
        end
        return snapshot
    end

    local function startAgingSession(source, charid, identifier, birthdate, row)
        source = tonumber(source)
        charid = tonumber(charid)
        identifier = tostring(identifier or '')
        if not source or not charid or identifier == '' or not isPlaytimeAgingEnabled() then return nil end

        local current = activeAgingSessions[source]
        if current and tonumber(current.charid) == charid then
            return ensureCharacterAgingState(identifier, charid, birthdate, row)
        end
        if current then persistAgingSession(source, false) end

        local snapshot = ensureCharacterAgingState(identifier, charid, birthdate, row)
        activeAgingSessions[source] = {
            charid = charid,
            identifier = identifier,
            birthdate = birthdate,
            startedAt = os.time(),
            ageYears = snapshot.ageYears,
            playtimeSeconds = snapshot.playtimeSeconds,
        }
        return snapshot
    end

    local function getLiveAgingSnapshot(source, charid, identifier, birthdate, row)
        source = tonumber(source)
        charid = tonumber(charid)
        local session = source and activeAgingSessions[source] or nil
        if session and tonumber(session.charid) == charid then
            local liveSeconds = math.max(0, tonumber(session.playtimeSeconds) or 0)
                + math.max(0, os.time() - (tonumber(session.startedAt) or os.time()))
            local minAge = math.max(1, math.floor(tonumber(Config and Config.MinimumAge) or 18))
            local baseAge = tonumber(row and row.base_age)
            if not baseAge or baseAge < minAge then
                baseAge = calculateBaseAge(birthdate)
            end
            baseAge = math.max(minAge, math.floor(baseAge))
            return {
                baseAge = baseAge,
                playtimeSeconds = liveSeconds,
                ageYears = calculatePlaytimeAge(baseAge, liveSeconds),
                yearsFromPlaytime = math.floor(liveSeconds / secondsPerAgeYear()),
                secondsToNextYear = secondsPerAgeYear() - (liveSeconds % secondsPerAgeYear()),
            }
        end
        return ensureCharacterAgingState(identifier, charid, birthdate, row)
    end

    CreateThread(function()
        Wait(750)
        ensureCharacterProfileColumns()
        ensureCharacterAgingColumns()
    end)

    local function toCoords(value)
        local valueType = type(value)

        -- Cfx vector userdata supports named fields, but numeric indexing such as
        -- value[4] raises "attempt to index a vector value". Handle each type
        -- separately before normalising it into a plain JSON-safe Lua table.
        if valueType == 'vector3' then
            return {
                x = tonumber(value.x) or 0.0,
                y = tonumber(value.y) or 0.0,
                z = tonumber(value.z) or 0.0,
                heading = 0.0,
            }
        end

        if valueType == 'vector4' then
            return {
                x = tonumber(value.x) or 0.0,
                y = tonumber(value.y) or 0.0,
                z = tonumber(value.z) or 0.0,
                heading = tonumber(value.w) or 0.0,
            }
        end

        if valueType ~= 'table' then return {} end

        return {
            x = tonumber(value.x or value[1]) or 0.0,
            y = tonumber(value.y or value[2]) or 0.0,
            z = tonumber(value.z or value[3]) or 0.0,
            heading = tonumber(value.heading or value.h or value.w or value[4]) or 0.0,
        }
    end

    local function roundNumber(value, decimals)
        value = tonumber(value) or 0.0
        local factor = 10 ^ (tonumber(decimals) or 0)
        if value >= 0 then
            return math.floor((value * factor) + 0.5) / factor
        end
        return math.ceil((value * factor) - 0.5) / factor
    end

    -- characters.coords was VARCHAR(75) in older jrs_core databases. Full Cfx
    -- floating-point values plus heading can exceed that limit. Keep the JSON
    -- compact even when the database migration cannot be applied immediately.
    local function encodeCoordsForDatabase(value)
        local coords = toCoords(value)
        return json.encode({
            x = roundNumber(coords.x, 3),
            y = roundNumber(coords.y, 3),
            z = roundNumber(coords.z, 3),
            heading = roundNumber(coords.heading, 1),
        })
    end

    local coordsColumnChecked = false

    local function ensureCoordsColumnCapacity()
        if coordsColumnChecked then return true end
        coordsColumnChecked = true

        local ok, column = pcall(function()
            return MySQL.single.await([[
                SELECT DATA_TYPE AS dataType, CHARACTER_MAXIMUM_LENGTH AS maxLength
                FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = DATABASE()
                  AND TABLE_NAME = 'jrs_characters'
                  AND COLUMN_NAME = 'coords'
                LIMIT 1
            ]])
        end)

        if not ok or not column then
            JRSDebug('Could not inspect characters.coords; compact coordinate storage will be used.')
            return false
        end

        local dataType = tostring(column.dataType or ''):lower()
        local maxLength = tonumber(column.maxLength) or 0
        if dataType == 'longtext' or dataType == 'text' or dataType == 'mediumtext' or maxLength >= 255 then
            return true
        end

        local altered = pcall(function()
            MySQL.query.await([[
                ALTER TABLE `jrs_characters`
                MODIFY COLUMN `coords` LONGTEXT
                CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci
                DEFAULT '{}'
            ]])
        end)

        if altered then
            JRSDebug('Updated characters.coords to LONGTEXT.')
            return true
        end

        return false
    end

    CreateThread(function()
        while not MySQL or not MySQL.single or not MySQL.query do Wait(250) end
        ensureCoordsColumnCapacity()
    end)

    local function deepCopy(value)
        if type(value) ~= 'table' then return value end
        local result = {}
        for key, item in pairs(value) do result[key] = deepCopy(item) end
        return result
    end

    -- Default saved skin for a new character. Keys are the stored character
    -- format (shape sliders, body parts and face overlay layers); every value
    -- starts at zero.
    local PlayerSkin = { sex = "mp_male", }
    do
        local function zero(keys, value)
            for _, key in ipairs(keys) do PlayerSkin[key] = value end
        end
        local function zeroLayers(layers, value)
            for layer, fields in pairs(layers) do
                for _, field in ipairs(fields) do PlayerSkin[layer .. "_" .. field] = value end
            end
        end
        zero({
            "ShouldersS", "ShouldersT", "ShouldersM", "ArmsS", "LegsS", "CalvesS", "ChestS", "WaistW",
            "HipsS", "FaceW", "FaceD", "FaceS", "NeckW", "NeckD", "MouthCLW", "MouthCRW",
            "MouthCLD", "MouthCRD", "MouthCLH", "MouthCRH", "MouthCLLD", "MouthCRLD", "EyeLidL", "EyeLidR",
            "HeadSize", "EyeBrowH", "EyeBrowW", "EyeBrowD", "EarsH", "EarsW", "EarsD", "EarsA",
            "EyeLidH", "EyeLidW", "EyeD", "EyeAng", "EyeDis", "EyeH", "NoseW", "NoseS",
            "NoseH", "NoseAng", "NoseC", "NoseDis", "CheekBonesH", "CheekBonesW", "CheekBonesD", "MouthW",
            "MouthD", "MouthX", "MouthY", "ULiphH", "ULiphW", "ULiphD", "LLiphH", "LLiphW",
            "LLiphD", "JawH", "JawW", "JawD", "ChinH", "ChinW", "ChinD", "Scale",
        }, 0.0)
        zero({
            "albedo", "HeadType", "BodyType", "LegsType", "Torso", "Beard", "Hair", "Body",
            "Waist", "Eyes",
        }, 0)
        zeroLayers({
            eyebrows = { "opacity" },
        }, 0.0)
        zeroLayers({
            eyebrows = { "visibility", "tx_id", "color" },
            scars = { "visibility", "tx_id", "opacity" },
            spots = { "visibility", "tx_id", "opacity" },
            disc = { "visibility", "tx_id", "opacity" },
            complex = { "visibility", "tx_id", "opacity" },
            acne = { "visibility", "tx_id", "opacity" },
            ageing = { "visibility", "tx_id", "opacity" },
            freckles = { "visibility", "tx_id", "opacity" },
            moles = { "visibility", "tx_id", "opacity" },
            grime = { "visibility", "tx_id", "opacity" },
            lipsticks = { "visibility", "tx_id", "palette_id", "palette_color_primary", "palette_color_secondary", "palette_color_tertiary", "opacity" },
            shadows = { "visibility", "tx_id", "palette_id", "palette_color_primary", "palette_color_secondary", "palette_color_tertiary", "opacity" },
            beardstabble = { "tx_id", "visibility", "color_primary", "opacity" },
            eyeliner = { "tx_id", "visibility", "color_primary", "opacity", "palette_id" },
            blush = { "visibility", "tx_id", "palette_id", "palette_color_primary", "opacity" },
            hair = { "tx_id", "visibility", "color_primary", "opacity" },
            foundation = { "tx_id", "visibility", "palette_id", "palette_color_primary", "palette_color_secondary", "palette_color_tertiary", "opacity" },
            paintedmasks = { "tx_id", "visibility", "palette_id", "palette_color_primary", "palette_color_secondary", "palette_color_tertiary", "opacity" },
        }, 0)
    end



    local function resolveCreatorScale(value)
        local height = tonumber(value) or 1.0
        if height <= 0.0 then height = 1.0 end

        -- Current creator data stores the final ped scale (normally 0.95-1.05).
        -- Keep compatibility with early builds that stored a 0-100 slider value.
        if height > 2.0 then
            height = 0.95 + (math.max(0.0, math.min(100.0, height)) / 100.0) * 0.10
        end

        return math.max(0.7, math.min(1.3, height))
    end

    local legacyExpressionMap

    function BuildJRSBaseSkin(data, overlayLayers)
        data = type(data) == 'table' and data or {}
        local pedData = type(data._pedData) == 'table' and data._pedData or data
        local genderValue = data.gender or pedData.gender
        local gender = genderValue == 'Female' and 'Female' or 'Male'
        local skinTone = math.max(1, tonumber(data.skintone or pedData.skintone) or 1)
        local defaults = DefaultChar[gender] and DefaultChar[gender][skinTone] or nil
        if not defaults then
            skinTone = 1
            defaults = DefaultChar[gender][1]
        end

        local upperIndex = math.max(1, tonumber(pedData.upperbody) or 1)
        local lowerIndex = math.max(1, tonumber(pedData.lowerbody) or 1)
        local defaultBody = defaults.Body[upperIndex] or defaults.Body[1]
        local defaultLegs = defaults.Legs[lowerIndex] or defaults.Legs[1]

        local skin = deepCopy(PlayerSkin)
        skin.sex = gender == 'Male' and 'mp_male' or 'mp_female'
        skin.albedo = GetHashKey(defaults.HeadTexture[1])
        skin.HeadType = tonumber(data.headType) or tonumber('0x' .. tostring(defaults.Heads[tonumber(pedData.head) or 1] or defaults.Heads[1])) or 0
        skin.BodyType = tonumber(data.body) or tonumber('0x' .. tostring(defaultBody)) or 0
        skin.LegsType = tonumber(data.legs) or tonumber('0x' .. tostring(defaultLegs)) or 0
        skin.Torso = skin.BodyType
        skin.Eyes = tonumber((Eyes[gender] or {})[math.max(1, tonumber(pedData.eyes) or 1)]) or (gender == 'Male' and 612262189 or 928002221)
        skin.Body = tonumber(Body[math.max(1, tonumber(pedData.body) or 1)]) or tonumber(Body[1]) or 0
        skin.Waist = tonumber(Waist[math.max(1, tonumber(pedData.waist) or 1)]) or tonumber(Waist[1]) or 0
        local teethEntry = (Teeth[gender] or {})[math.max(1, tonumber(pedData.teeth) or 1)]
        skin.Teeth = teethEntry and tonumber(teethEntry.hash or teethEntry.hash_dec_signed) or -1
        skin.Scale = resolveCreatorScale(pedData.height)
        skin.Hair = -1
        skin.Beard = -1

        for expressionName, legacyField in pairs(legacyExpressionMap or {}) do
            local value = type(pedData.expressions) == 'table' and tonumber(pedData.expressions[expressionName]) or nil
            if value ~= nil then skin[legacyField] = value end
        end

        local overlays = overlayLayers or (data._barber and data._barber.overlays) or data.overlays or pedData.overlays
        if type(overlays) == 'table' then
            for _, layer in pairs(overlays) do
                if type(layer) == 'table' and type(layer.name) == 'string' and #layer.name <= 40
                    and layer.name:match('^[%w_]+$') then
                    local name = layer.name
                    local vis = tonumber(layer.visibility) or 0
                    skin[name .. '_visibility'] = vis
                    if vis > 0 then
                        skin[name .. '_tx_id'] = tonumber(layer.tx_id_index) or tonumber(layer.tx_id) or 1
                        skin[name .. '_opacity'] = tonumber(layer.opacity) or tonumber(layer.tx_opacity) or 1.0
                        if layer.palette_id ~= nil then
                            skin[name .. '_palette_id'] = tonumber(layer.palette_id) or 0
                        end
                        if layer.palette_color_primary ~= nil then
                            skin[name .. '_palette_color_primary'] = tonumber(layer.palette_color_primary) or 0
                        end
                        if layer.palette_color_secondary ~= nil then
                            skin[name .. '_palette_color_secondary'] = tonumber(layer.palette_color_secondary) or 0
                        end
                        if layer.palette_color_tertiary ~= nil then
                            skin[name .. '_palette_color_tertiary'] = tonumber(layer.palette_color_tertiary) or 0
                        end
                    end
                end
            end
        end

        return skin
    end

    legacyExpressionMap = {
        Head_Width = 'HeadSize',
        Forehead_Size = 'FaceS',
        Face_Width = 'FaceW',
        Neck_Width = 'NeckW',
        Neck_Depth = 'NeckD',
        Brows_Height = 'EyeBrowH',
        Brows_Width = 'EyeBrowW',
        Brows_Depth = 'EyeBrowD',
        Eyes_Depth = 'EyeD',
        Eyes_Angle = 'EyeAng',
        Eyes_Distance = 'EyeDis',
        Eyes_Height = 'EyeH',
        Eyelid_Height = 'EyeLidH',
        Eyelid_Width = 'EyeLidW',
        Eyelid_Left_Opening = 'EyeLidL',
        Eyelid_Right_Opening = 'EyeLidR',
        Ears_Width = 'EarsW',
        Ears_Angle = 'EarsA',
        Ears_Height = 'EarsH',
        Ears_Depth = 'EarsD',
        CheekBone_Height = 'CheekBonesH',
        CheekBone_Width = 'CheekBonesW',
        CheekBone_Depth = 'CheekBonesD',
        Jaw_Height = 'JawH',
        Jaw_Width = 'JawW',
        Jaw_Depth = 'JawD',
        Chin_Height = 'ChinH',
        Chin_Width = 'ChinW',
        Chin_Depth = 'ChinD',
        Nose_Width = 'NoseW',
        Nose_Size = 'NoseS',
        Nose_Height = 'NoseH',
        Nose_Angle = 'NoseAng',
        Nose_Curvature = 'NoseC',
        Nose_Distance = 'NoseDis',
        Mouth_Width = 'MouthW',
        Mouth_Depth = 'MouthD',
        Mouth_DistanceX = 'MouthX',
        Mouth_DistanceY = 'MouthY',
        Lip_Upper_Height = 'ULiphH',
        Lip_Upper_Width = 'ULiphW',
        Lip_Upper_Depth = 'ULiphD',
        Lip_Lower_Height = 'LLiphH',
        Lip_Lower_Width = 'LLiphW',
        Lip_Lower_Depth = 'LLiphD',
        Mouth_Corner_Left_Withd = 'MouthCLW',
        Mouth_Corner_Right_Withd = 'MouthCRW',
        Mouth_Corner_Left_Depth = 'MouthCLD',
        Mouth_Corner_Right_Depth = 'MouthCRD',
        Mouth_Corner_Left_Height = 'MouthCLH',
        Mouth_Corner_Right_Height = 'MouthCRH',
        Mouth_Corner_Left_Lips_Distance = 'MouthCLLD',
        Mouth_Corner_Right_Lips_Distance = 'MouthCRLD',
        Arms_Size = 'ArmsS',
        Upper_Shoulders_Size = 'ShouldersS',
        Back_Shoulders_Thickness = 'ShouldersT',
        Back_Muscles = 'ShouldersM',
        Chest_Size = 'ChestS',
        Tights_Size = 'LegsS',
        Calves_Size = 'CalvesS',
        Waist_Width = 'WaistW',
        Hips_Size = 'HipsS',
    }

    local function hashesMatch(left, right)
        left = tonumber(left)
        right = tonumber(right)
        if not left or not right then return false end
        if left == right then return true end
        if left < 0 then left = left + 4294967296 end
        if right < 0 then right = right + 4294967296 end
        return left == right
    end

    local function hexHash(value)
        if value == nil then return nil end
        return tonumber('0x' .. tostring(value))
    end

    local function findHashIndex(values, target, valuesAreHex)
        if type(values) ~= 'table' then return 1 end
        for index, value in ipairs(values) do
            local candidate = value
            if type(value) == 'table' then
                candidate = value.hash or value.hash_dec_signed
            elseif valuesAreHex then
                candidate = hexHash(value)
            end
            if hashesMatch(candidate, target) then return index end
        end
        return 1
    end

    function BuildCreatorPedDataFromLegacy(skin)
        skin = type(skin) == 'table' and skin or {}
        local sex = tostring(skin.sex or 'mp_male')
        local gender = sex == 'mp_female' and 'Female' or 'Male'
        local pedData = {
            expressions = {},
            gender = gender,
            pedmodel = { model = sex ~= '' and sex or (gender == 'Male' and 'mp_male' or 'mp_female'), outfit = 0 },
            skintone = 1,
            head = 1,
            teeth = 1,
            eyes = 1,
            body = 1,
            waist = 1,
            upperbody = 1,
            lowerbody = 1,
            height = resolveCreatorScale(skin.Scale),
        }

        for index, colorSet in ipairs(DefaultChar[gender] or {}) do
            if colorSet.HeadTexture and hashesMatch(GetHashKey(colorSet.HeadTexture[1]), skin.albedo) then
                pedData.skintone = index
                break
            end
        end

        local defaults = DefaultChar[gender] and (DefaultChar[gender][pedData.skintone] or DefaultChar[gender][1]) or nil
        if defaults then
            pedData.head = findHashIndex(defaults.Heads, skin.HeadType, true)
            pedData.upperbody = findHashIndex(defaults.Body, skin.BodyType or skin.Torso, true)
            pedData.lowerbody = findHashIndex(defaults.Legs, skin.LegsType, true)
        end

        pedData.body = findHashIndex(Body, skin.Body, false)
        pedData.waist = findHashIndex(Waist, skin.Waist, false)
        pedData.eyes = findHashIndex(Eyes[gender], skin.Eyes, false)

        for expressionName, legacyField in pairs(legacyExpressionMap) do
            local value = tonumber(skin[legacyField])
            if value ~= nil then pedData.expressions[expressionName] = value end
        end

        return pedData
    end

    -- A character with no jrs_character_creator row (left behind by a creation
    -- that threw mid-save) would reach the client with empty peddata. The
    -- client would then fall back to the legacy ReloadCloth path, which drops
    -- bodies_lower and spawns the player with no legs. Rebuild it from
    -- skinPlayer instead, the same way GetPedData does.
    function ResolveCreatorPedData(rawPedData, legacySkin)
        local pedData = decode(rawPedData, {})
        if next(pedData) ~= nil then return pedData end

        legacySkin = decode(legacySkin, {})
        if next(legacySkin) ~= nil then
            return BuildCreatorPedDataFromLegacy(legacySkin)
        end
        return {}
    end

    local LAST_LOCATION_POINTS = {
        { name = 'Valentine',          x = -281.2,  y = 806.0 },
        { name = 'Saint Denis',        x = 2512.0,  y = -1305.0 },
        { name = 'Blackwater',         x = -875.0,  y = -1325.0 },
        { name = 'Rhodes',             x = 1232.0,  y = -1291.0 },
        { name = 'Strawberry',         x = -1777.0, y = -428.0 },
        { name = 'Armadillo',          x = -3664.0, y = -2612.0 },
        { name = 'Tumbleweed',         x = -5514.0, y = -2940.0 },
        { name = 'Annesburg',          x = 2935.0,  y = 1280.0 },
        { name = 'Van Horn',           x = 2983.0,  y = 565.0 },
        { name = 'Emerald Ranch',      x = 1421.0,  y = 322.0 },
        { name = 'Lagras',             x = 2123.0,  y = -637.0 },
        { name = 'Wapiti Reservation', x = 453.0,   y = 2210.0 },
        { name = 'Colter',             x = -1346.0, y = 2407.0 },
        { name = 'Manzanita Post',     x = -1981.0, y = -1648.0 },
        { name = "MacFarlane's Ranch", x = -2339.0, y = -2374.0 },
        { name = "Thieves' Landing",   x = -1410.0, y = -2294.0 },
        { name = 'Benedict Point',     x = -5225.0, y = -3471.0 },
        { name = 'Wallace Station',    x = -1294.0, y = 395.0 },
        { name = 'Riggs Station',      x = -1098.0, y = -575.0 },
    }

    local function resolveLastLocation(rawCoords)
        local coords = type(rawCoords) == 'table' and rawCoords or {}
        local x = tonumber(coords.x or coords[1])
        local y = tonumber(coords.y or coords[2])
        if not x or not y then return 'Unknown' end

        local closestName, closestDistance
        for _, point in ipairs(LAST_LOCATION_POINTS) do
            local dx, dy = x - point.x, y - point.y
            local distance = (dx * dx) + (dy * dy)
            if not closestDistance or distance < closestDistance then
                closestDistance = distance
                closestName = point.name
            end
        end

        return closestName or 'Unknown'
    end

    local jrsLastCharacterListSent = {}

    -- Returns { [charid:number] = picture } with only safe values. jrs_idcard
    -- stores charid as VARCHAR and keeps one row per character (newest id wins).
    -- Allowed: http(s) URL <= 500 chars, or data:image/png|jpeg|webp;base64 <= 150 KB
    -- per picture and 400 KB per list. Everything else is dropped.
    local PICTURE_MAX_URL, PICTURE_MAX_DATA, PICTURE_MAX_LIST = 500, 153600, 409600
    local function sanitizePicture(value)
        if type(value) ~= 'string' or value == '' then return nil end
        if #value > PICTURE_MAX_DATA then return nil end
        if value:find('[%c%s]') then return nil end   -- control chars / whitespace never valid here
        if value:find('[\'"()<>\\`{}|^]') then return nil end -- quote/paren/bracket breakouts, never valid in a photo URL or base64
        local host = value:match('^https?://([^/?#]+)')
        if host then
            if #value > PICTURE_MAX_URL then return nil end
            host = host:gsub('^[^@]*@', ''):gsub(':%d+$', '')
            -- valid host: dotted DNS labels (or IPv4); no userinfo tricks, no empty labels
            if #host > 253 or not host:find('%.') or host:find('^[%.%-]') or host:find('[%.%-]$')
                or host:find('%.%.') or host:find('[^%w%.%-]') then
                return nil
            end
            return value
        end
        local mime, payload = value:match('^data:image/(%l+);base64,([%w%+/=]+)$')
        if (mime == 'png' or mime == 'jpeg' or mime == 'webp') and payload and #payload > 0
            and not payload:find('=[^=]') and #(payload:match('=*$')) <= 2 then
            return value
        end
        return nil
    end

    JRSSelectorPictures = function(charIdStrings)
        local result = {}
        local selector = type(Config) == 'table' and Config.Selector or nil
        if type(selector) == 'table' and selector.ShowIdPhoto == false then return result end
        if type(charIdStrings) ~= 'table' or #charIdStrings == 0 then return result end
        if GetResourceState('jrs_idcard') == 'missing' then return result end
        local ok, rows = pcall(function()
            local marks = string.rep('?,', #charIdStrings):sub(1, -2)
            return MySQL.query.await(([[
                SELECT i.charid AS charid, i.picture AS picture
                FROM jrs_idcard i
                WHERE i.id IN (SELECT MAX(m.id) FROM jrs_idcard m WHERE m.charid IN (%s) GROUP BY m.charid)
                  AND LENGTH(i.picture) BETWEEN 8 AND %d
            ]]):format(marks, PICTURE_MAX_DATA), charIdStrings)
        end)
        if not ok or type(rows) ~= 'table' then return result end
        local total = 0
        for _, row in ipairs(rows) do
            local cid = tonumber(row.charid)
            local picture = cid and sanitizePicture(row.picture) or nil
            if picture and total + #picture <= PICTURE_MAX_LIST then
                total = total + #picture
                result[cid] = picture
            end
        end
        return result
    end

    local loadCharacters
    local function loadCharactersInner(source, attempt, listReason, token)
        source = tonumber(source)
        attempt = tonumber(attempt) or 0
        if not source or not GetPlayerName(source) then return end

        -- Ignore stray selector requests after a character has already been
        -- accepted. Character switching clears readiness before requesting the list.
        if core and JRSIsCallable(core.isCharacterReady) and core.isCharacterReady(source) then
            return
        end

        -- Opening the selector means the previously active character is no
        -- longer being played. Save its session before listing characters.
        persistAgingSession(source, false)

        -- The character list only needs the account identifier.
        -- The old gate waited for jrs_core's in-memory user and gave up after
        -- 10 s ("reconnect") - slow joins then sat on "awaiting character
        -- selection" until the loadscreen watchdog. Give jrs_core up to 3 s,
        -- then continue with the identifier alone (slot limit already falls
        -- back to the DB, and SelectCharacterFromRow loads the user itself).
        local identifier = getIdentifier(source)
        local user = getUser(source)
        if not identifier or (not user and attempt < 12) then
            if attempt < 240 then
                SetTimeout(250, function()
                    loadCharacters(source, attempt + 1, listReason, token)
                end)
            else
                notify(source, _Up(source, 'ch_character_data_is_not_ready_reconnect'), 6000)
            end
            return
        end

        PutPlayerinInstance(source)

        local softJoin, softWhere = '', ''
        if JRSSchema.softDelete then
            softJoin = ' LEFT JOIN jrs_character_softdelete sd ON sd.charid = c.charidentifier '
            softWhere = ' AND sd.charid IS NULL '
        end
        local rows = MySQL.query.await([[
            SELECT c.*,
                   DATE_FORMAT(c.dateofbirth, '%Y-%m-%d') AS dateofbirth,
                   cc.peddata AS creatorPedData,
                   cc.informations AS creatorInformations,
                   jc.clothes AS currentClothes,
                   jc.outfit_id AS currentOutfitId,
                   jb.hairstyle AS currentHairstyle,
                   jb.overlays AS currentBarberOverlays,
                   jb.permanentoverlay AS currentBarberPermanent,
                   jb.outfit_id AS currentBarberOutfitId,
                   jas.scale AS adminCharacterScale
            FROM jrs_characters c
            LEFT JOIN jrs_character_creator cc ON cc.charid = c.charidentifier
            LEFT JOIN jrs_clothing_current jc ON jc.charid = c.charidentifier
            LEFT JOIN jrs_barber jb ON jb.charid = c.charidentifier
            LEFT JOIN jrs_admin_character_scale jas ON jas.character_id = c.charidentifier
        ]] .. softJoin .. [[
            WHERE c.identifier = ? ]] .. softWhere .. [[
            ORDER BY c.charidentifier ASC
        ]], { identifier }) or {}

        local characters = {}
        local characterCount = 0
        for _, row in ipairs(rows) do
            local charid = tonumber(row.charidentifier)
            local skin = decode(row.skinPlayer, {})
            local savedCoords = decode(row.coords, {})
            local components = decode(row.currentClothes, nil)
            local profileInfo = decode(row.creatorInformations, {
                lore = '', birthday = '', birthmonth = '', birthyear = '', birthdate = '',
                nickname = '', occupation = ''
            })

            local storedBirthDate = tostring(row.dateofbirth or profileInfo.birthdate or '')
            local normalizedBirthDate, birthDay, birthMonth, birthYear = normalizeBirthDate(storedBirthDate)
            if normalizedBirthDate then
                local minAge = math.max(1, math.floor(tonumber(Config and Config.MinimumAge) or 18))
                local bYear = tonumber(birthYear)
                local currentYear = (type(worldToday) == 'function' and worldToday().year) or (Config and Config.WorldDate and tonumber(Config.WorldDate.year)) or 1899
                if bYear and (currentYear - bYear) < minAge then
                    bYear = currentYear - minAge
                    birthYear = tostring(bYear)
                    normalizedBirthDate = ('%04d-%02d-%02d'):format(bYear, tonumber(birthMonth) or 1, tonumber(birthDay) or 1)
                end
                profileInfo.birthdate = normalizedBirthDate
                profileInfo.birthday = birthDay
                profileInfo.birthmonth = birthMonth
                profileInfo.birthyear = birthYear
            end
            profileInfo.nickname = tostring(row.nickname or profileInfo.nickname or '')
            profileInfo.occupation = tostring(row.occupation or profileInfo.occupation or '')
            local aging = getLiveAgingSnapshot(source, charid, identifier, profileInfo.birthdate, row)
            if not components or next(components) == nil then
                components = decode(row.compPlayer, {})
            end
            if charid then characterCount = characterCount + 1 end
            local peddata = ResolveCreatorPedData(row.creatorPedData, skin)
            -- Resolve authoritative height: admin-set scale takes priority over
            -- creator peddata.height, which itself takes priority over legacy skin.Scale.
            local adminScale    = tonumber(row.adminCharacterScale)
            local creatorHeight = type(peddata) == 'table' and tonumber(peddata.height) or nil
            local skinScale     = tonumber(skin.Scale)
            local finalHeight   = adminScale or creatorHeight or skinScale or 1.0
            if finalHeight <= 0 then finalHeight = 1.0 end
            -- Patch peddata.height so FinalizeCharacter also uses the correct value.
            if type(peddata) == 'table' then peddata.height = finalHeight end
            characters[charid] = {
                charIdentifier = charid,
                money = tonumber(row.money) or 0,
                gold = tonumber(row.gold) or 0,
                dirtymoney = tonumber(row.dirtymoney) or 0,
                firstname = row.firstname or '',
                lastname = row.lastname or '',
                skin = skin,
                components = components,
                coords = savedCoords,
                lastLocation = resolveLastLocation(savedCoords),
                isDead = tonumber(row.isdead) or 0,
                job = row.job or 'unemployed',
                grade = tonumber(row.jobgrade) or 0,
                group = GetCharGroup(source),
                age = aging.ageYears,
                baseAge = aging.baseAge,
                playtimeSeconds = aging.playtimeSeconds,
                playtimeHours = math.floor((aging.playtimeSeconds / 3600) * 10) / 10,
                hoursPerYear = tonumber(Config and Config.HoursPerYear) or 100,
                nickname = profileInfo.nickname,
                occupation = profileInfo.occupation,
                dateofbirth = profileInfo.birthdate,
                gender = skin.sex == 'mp_female' and 'Female' or 'Male',
                charDesc = '',
                peddata = peddata,
                height = finalHeight,
                barber = {
                    hairstyle = decode(row.currentHairstyle, {}),
                    overlays = decode(row.currentBarberOverlays, {}),
                    permanentoverlay = decode(row.currentBarberPermanent, {}),
                    outfit_id = row.currentBarberOutfitId
                },
                informations = profileInfo,
                lastPlayed = row.last_played,
                onDuty = tonumber(row.onduty) == 1 or row.onduty == true,
                extraJobs = (function()
                    local list = decode(row.multijobs, {})
                    local n = 0
                    for _ in pairs(list) do n = n + 1 end
                    return n
                end)(),
            }
        end

        do
            local ids = {}
            for cid in pairs(characters) do
                if tonumber(cid) then ids[#ids + 1] = tonumber(cid) end
            end
            local stats = selectorCharacterStats(ids)
            for cid, entry in pairs(stats) do
                if characters[cid] then characters[cid].stats = entry end
            end
        end

        -- Optional ID-card photo (jrs_idcard.picture) for the selector. One
        -- batched query over THIS account's characters only (the list above is
        -- already filtered by the requesting player's identifier). Any failure,
        -- including a missing table or resource, silently yields no pictures.
        if JRSSelectorPictures then
            local ids = {}
            for cid in pairs(characters) do
                if tonumber(cid) then ids[#ids + 1] = tostring(math.floor(tonumber(cid))) end
            end
            local pictures = JRSSelectorPictures(ids)
            for cid, picture in pairs(pictures) do
                if characters[cid] then characters[cid].picture = picture end
            end
        end

        -- A selector request may have started before the player pressed Play
        -- and finish after jrs_core has already accepted the character. Never
        -- let that stale response reopen the selector or put the player back in
        -- the character routing bucket. This also covers a restart of THIS
        -- resource alone (jrs_core untouched) while an already-playing
        -- character stays connected: the client script reloads from scratch
        -- and its own bootstrap re-requests the list, but jrs_core still says
        -- the character is ready, so the selector/creator must never reopen.
        -- Tell the client explicitly instead of silently doing nothing - its
        -- fresh script state defaults to the character gate being ACTIVE
        -- (frozen controls, hidden HUD/radar) until told otherwise, and no
        -- other event ever reaches an already-ready character to release it.
        if core and JRSIsCallable(core.isCharacterReady) and core.isCharacterReady(source) then
            RemovePlayerFromInstance(source)
            TriggerClientEvent('jrs_character_creator:AlreadyReady', source)
            return
        end

        local slotLimit = getSlotLimit(source)
        -- Latent: the list (skin, clothes, barber per character) is tens of KB.
        -- A latent event streams it beside the join traffic instead of queueing
        -- one big reliable packet behind resource downloads on slow links.
        jrsLastCharacterListSent[source] = GetGameTimer()
        TriggerLatentClientEvent('jrs_character_creator:LaunchCharSelect', source, 256000,
            characters, getPedPermission(source), slotLimit, characterCount, listReason)
    end
    -- Entry point for every character-list request. Only the newest request of a
    -- player keeps its retry chain alive, and only one list is built at a time.
    loadCharacters = function(source, attempt, listReason, token)
        source = tonumber(source)
        if not JRSPlayerConnected(source) then return end
        attempt = tonumber(attempt) or 0

        local state = jrsPlayerState[source]
        if not state then
            state = {}
            jrsPlayerState[source] = state
        end
        if token == nil then
            state.listChain = ((state.listChain or 0) + 1) % 1000000000
            token = state.listChain
        elseif token ~= state.listChain then
            return -- superseded by a newer request
        end

        if not JRSLock(source, 'list', 20000) then
            if attempt < 40 then
                SetTimeout(500, function() loadCharacters(source, attempt + 1, listReason, token) end)
            end
            return
        end
        local ok, err = pcall(loadCharactersInner, source, attempt, listReason, token)
        JRSUnlock(source, 'list')
        if not ok then
            print(('^1[%s] character list failed for %s: %s^7'):format(GetCurrentResourceName(), tostring(source), tostring(err)))
        end
    end

    RegisterNetEvent('jrs_character_creator:getCharacters', function(reason)
        local src = tonumber(source)
        if not JRSAllowRequest(src, 'get_characters', 6, 5000) then return end
        if reason ~= nil and reason ~= 'retry' then reason = nil end
        -- Client retry while the first list is still on its way: do not build
        -- and send a second copy (the selector would rebuild every ped).
        if reason == 'retry' and jrsLastCharacterListSent[src]
            and GetGameTimer() - jrsLastCharacterListSent[src] < 12000 then
            return
        end
        loadCharacters(src, 0, reason == 'retry' and 'retry' or nil)
    end)

    AddEventHandler('playerDropped', function()
        jrsLastCharacterListSent[tonumber(source)] = nil
    end)

    -- The creator now includes clothing and barber editors. Final spawn only
    -- leaves the private selector routing bucket and clears stale onboarding
    -- rows created by older releases; it never opens external customization UIs.
    RegisterNetEvent('jrs_character_creator:spawnFinalized', function(expectedCharId)
        local src = tonumber(source)
        if not JRSAllowRequest(src, 'spawn_finalized', 6, 10000) then return end
        if not src then return end

        local activeCharId = tonumber(GetCharIdentifier(src))
        expectedCharId = tonumber(expectedCharId)
        if not activeCharId or (expectedCharId and expectedCharId ~= activeCharId) then return end

        RemovePlayerFromInstance(src)
    end)

    local function selectCharacterFor(src, charIdentifier)
        local identifier = getIdentifier(src)
        local charid = JRSCharId(charIdentifier)
        if not identifier or not charid then
            TriggerClientEvent('jrs_character_creator:SelectionFailed', src,
                _U('character_invalid_character_selection'))
            return
        end

        local softJoin, softWhere = '', ''
        if JRSSchema.softDelete then
            softJoin = ' LEFT JOIN jrs_character_softdelete sd ON sd.charid = c.charidentifier '
            softWhere = ' AND sd.charid IS NULL '
        end
        local row = MySQL.single.await([[
            SELECT c.*,
                   DATE_FORMAT(c.dateofbirth, '%Y-%m-%d') AS dateofbirth,
                   cc.peddata AS creatorPedData,
                   jc.clothes AS currentClothes,
                   jb.hairstyle AS currentHairstyle,
                   jb.overlays AS currentBarberOverlays,
                   jb.permanentoverlay AS currentBarberPermanent,
                   jb.outfit_id AS currentBarberOutfitId,
                   jas.scale AS adminCharacterScale
            FROM jrs_characters c
            LEFT JOIN jrs_character_creator cc ON cc.charid = c.charidentifier
            LEFT JOIN jrs_clothing_current jc ON jc.charid = c.charidentifier
            LEFT JOIN jrs_barber jb ON jb.charid = c.charidentifier
            LEFT JOIN jrs_admin_character_scale jas ON jas.character_id = c.charidentifier
        ]] .. softJoin .. [[
            WHERE c.identifier = ? AND c.charidentifier = ? ]] .. softWhere .. [[
            LIMIT 1
        ]], { identifier, charid })

        if not row then
            notify(src, _Up(src, 'ch_character_not_found'), 4000)
            TriggerClientEvent('jrs_character_creator:SelectionFailed', src,
                _U('character_character_not_found'))
            return
        end

        if not selectCoreCharacter(src, charid, row) then
            notify(src, _Up(src, 'ch_character_selection_failed_try_again'), 5000)
            TriggerClientEvent('jrs_character_creator:SelectionFailed', src,
                _U('character_character_selection_failed_please_try_again'))
            return
        end

        TriggerEvent('jrs_core:server:characterSelected', src, charid)
        if exports.jrs_core and exports.jrs_core.MarkCharacterAsExisting then
            pcall(exports.jrs_core.MarkCharacterAsExisting, charid)
        end

        local agingSnapshot = startAgingSession(src, charid, identifier, row.dateofbirth, row)
        RemovePlayerFromInstance(src)
        JRSAudit('character_select', { src = src, charid = charid })

        local components = decode(row.currentClothes, nil)
        if not components or next(components) == nil then
            components = decode(row.compPlayer, {})
        end

        local skin = decode(row.skinPlayer, {})
        local peddata = ResolveCreatorPedData(row.creatorPedData, skin)

        -- Empty clothing is a saved choice; never replace it on login.

        local adminScale = tonumber(row.adminCharacterScale)
        local creatorHeight = type(peddata) == 'table' and tonumber(peddata.height) or nil
        local skinScale = tonumber(skin.Scale)
        local finalHeight = adminScale or creatorHeight or skinScale or 1.0
        if finalHeight <= 0 then finalHeight = 1.0 end
        if type(peddata) == 'table' then peddata.height = finalHeight end

        TriggerClientEvent('jrs_character_creator:FinalizeCharacter', src, {
            charIdentifier = charid,
            skin = skin,
            components = components,
            coords = decode(row.coords, {}),
            isDead = tonumber(row.isdead) or 0,
            peddata = peddata,
            height = finalHeight,
            barber = {
                hairstyle = decode(row.currentHairstyle, {}),
                overlays = decode(row.currentBarberOverlays, {}),
                permanentoverlay = decode(row.currentBarberPermanent, {}),
                outfit_id = row.currentBarberOutfitId,
            },
            age = agingSnapshot and agingSnapshot.ageYears or nil,
        })
    end

    RegisterNetEvent('jrs_character_creator:selectCharacter', function(charIdentifier)
        local src = tonumber(source)
        if not src then return end
        local function refuse()
            if JRSPlayerConnected(src) then
                TriggerClientEvent('jrs_character_creator:SelectionFailed', src,
                    _U('character_character_selection_failed_please_try_again'))
            end
        end
        if not JRSAllowRequest(src, 'select_character', 5, 8000) then return refuse() end
        if type(charIdentifier) ~= 'number' and type(charIdentifier) ~= 'string' then return refuse() end
        -- Selection is only valid from the selector. With a character already
        -- loaded, a client firing this hot-swapped characters and skipped the
        -- save + inventory hand-off that the admin switch path performs.
        local readyApi = jrsCore or core
        if readyApi and JRSIsCallable(readyApi.isCharacterReady) and readyApi.isCharacterReady(src) then
            TriggerClientEvent('jrs_character_creator:AlreadyReady', src)
            return
        end
        -- Not while an admin switch, a creation or another selection is running
        -- (double-spawn / switch-mid-save races).
        if JRSIsLocked(src, 'switch', 30000) or creatingCharacters[src] then return refuse() end
        if not JRSLock(src, 'select', 60000) then return refuse() end

        local ok, err = pcall(selectCharacterFor, src, charIdentifier)
        JRSUnlock(src, 'select')
        if not ok then
            print(('^1[%s] selectCharacter failed for %s: %s^7'):format(GetCurrentResourceName(), tostring(src), tostring(err)))
            if JRSPlayerConnected(src) then
                TriggerClientEvent('jrs_character_creator:SelectionFailed', src,
                    _U('character_character_selection_failed_please_try_again'))
            end
        end
    end)

    local function GetEnabledSpawnBookCities()
        local book = type(Config.SpawnBook) == 'table' and Config.SpawnBook or {}
        local configuredCities = type(book.Cities) == 'table' and book.Cities or {}
        local enabled = {}

        for _, city in ipairs(configuredCities) do
            if type(city) == 'table' and city.Enabled ~= false and city.SpawnCoords then
                enabled[#enabled + 1] = city
            end
        end

        if #enabled == 0 and type(configuredCities[1]) == 'table' and configuredCities[1].SpawnCoords then
            enabled[1] = configuredCities[1]
        end

        return enabled
    end

    local function ResolveConfiguredNewCharacterSpawn(data)
        data = type(data) == 'table' and data or {}
        local cities = GetEnabledSpawnBookCities()
        local selected = nil
        local requestedKey = tostring(data.spawnLocationKey or data.SpawnLocationKey or '')

        if requestedKey ~= '' then
            for _, city in ipairs(cities) do
                if tostring(city.Key or city.key or '') == requestedKey then
                    selected = city
                    break
                end
            end
        end

        if not selected then
            local requestedId = math.floor(tonumber(data.SpawnLocationId) or 1)
            selected = cities[requestedId]
        end

        selected = selected or cities[1]
        if not selected then return nil end

        local coords = toCoords(selected.SpawnCoords)
        coords.heading = tonumber(selected.SpawnHeading) or coords.heading or 0.0
        return coords, tostring(selected.Key or selected.key or '')
    end

    -- Character row inserted by jrs_core but not yet fully saved (profile,
    -- creator, clothing, barber). If creation throws in that window the row is
    -- rolled back, otherwise the player is sent back to the selector holding a
    -- bare default character at jrs_core's DefaultSpawnCoords.
    local unfinishedNewCharacters = {}

    local function rollbackUnfinishedCharacter(pending)
        local charid = tonumber(pending and pending.charid)
        local ownerIdentifier = pending and tostring(pending.identifier or '') or ''
        if not charid or ownerIdentifier == '' then return end

        pcall(function() exports.jrs_core:RunCharacterDeleteHooks(charid, ownerIdentifier, 'before') end)
        local ok, err = pcall(function()
            return MySQL.transaction.await({
                { query = 'DELETE FROM jrs_character_creator WHERE charid = ?', values = { charid } },
                { query = 'DELETE FROM jrs_barber_preset WHERE charid = ?', values = { charid } },
                { query = 'DELETE FROM jrs_barber WHERE charid = ?', values = { charid } },
                { query = 'DELETE FROM jrs_clothing_outfits WHERE charid = ?', values = { charid } },
                { query = 'DELETE FROM jrs_clothing_current WHERE charid = ?', values = { charid } },
                { query = 'DELETE FROM jrs_characters WHERE charidentifier = ? AND identifier = ?', values = { charid, ownerIdentifier } },
            })
        end)
        if not ok or err == false then
            printconsole('Could not roll back unfinished character', charid, tostring(err))
            return
        end
        if core and JRSIsCallable(core.RemoveCharacterFromCache) then
            pcall(core.RemoveCharacterFromCache, charid)
        end
        pcall(function() exports.jrs_core:RunCharacterDeleteHooks(charid, ownerIdentifier, 'after') end)
        printconsole('Rolled back unfinished character', charid)
    end

    -- Returns payload on success, or false, reasonCode. Guards (creation flag,
    -- identifier lock, name claim) are released by CreateNewCharacter below on
    -- every path, including errors.
    local function CreateNewCharacterImpl(source, data, ctx)
        JRSCreateTrace('impl.start', source)
        local identifier = getIdentifier(source)
        local user = getUser(source)
        if not identifier or not user then return false, 'not_ready' end
        if not JRSSchemaWait(8000) then
            printconsole('Character creation refused: database schema is not ready (see the migration lines at start-up)')
            return false, 'schema_not_ready'
        end

        local function reject(reason, notifyKey, ...)
            local text
            if notifyKey then
                text = _Up(source, notifyKey, ...)
            else
                text = identityMessage(source, reason)
            end
            if text then notifyForce(source, text, 5500) end
            return false, reason
        end

        -- A loaded character must never be swapped out by a creation request.
        local readyApi = jrsCore or core
        if readyApi and JRSIsCallable(readyApi.isCharacterReady) and readyApi.isCharacterReady(source) then
            return reject('already_playing')
        end
        if JRSIsLocked(source, 'select', 60000) or JRSIsLocked(source, 'switch', 30000) then
            return reject('busy')
        end

        local count = countActiveCharacters(identifier)
        local slots = getSlotLimit(source)
        if count >= slots then
            return reject('slots_full', 'ch_you_have_reached_the_character_limit', count, slots)
        end

        local fields, identityReason = validateIdentity(data)
        if not fields then return reject(identityReason) end
        local firstname, lastname, nickname, occupation = fields.firstname, fields.lastname, fields.nickname, fields.occupation
        data.lore = fields.lore

        -- Birth date is forgiving: a missing/invalid/impossible date is derived
        -- from the requested age (default 25) in the world's own calendar; a
        -- future or too-young date is corrected instead of rejected.
        local birthdate, birthDay, birthMonth, birthYear = normalizeBirthDate(data.birthdate)
        local world = worldToday()
        local function fromAge(age)
            age = math.max(CFG.minimumAge, math.min(90, math.floor(tonumber(age) or 25)))
            return normalizeBirthDate(('%04d-%02d-%02d'):format(world.year - age, math.min(world.month, 12), math.min(world.day, 28)))
        end
        if not birthdate or (tonumber(birthYear) or 0) < CFG.earliestBirthYear
            or calculateBaseAge(birthdate) < CFG.minimumAge then
            JRSCreateTrace('impl.birth_corrected', source, tostring(data.birthdate))
            birthdate, birthDay, birthMonth, birthYear = fromAge(data.age or 25)
        end
        if not birthdate then return reject('birth_invalid', 'ch_a_valid_date_of_birth_is') end

        JRSCreateTrace('impl.identity_ok', source, firstname, lastname)
        data.gender = (data.gender == 'Female' or (data.gender == nil and type(data._pedData) == 'table' and data._pedData.gender == 'Female')) and 'Female' or 'Male'
        if type(data._pedData) ~= 'table' then data._pedData = {} end
        data._pedData.gender = data.gender
        if type(data._pedData.pedmodel) ~= 'table' or type(data._pedData.pedmodel.model) ~= 'string' then
            data._pedData.pedmodel = { model = data.gender == 'Female' and 'mp_female' or 'mp_male', outfit = 0 }
        end
        if not JRSJsonWithinLimit(data._pedData) then
            printconsole('Character creation rejected: _pedData over limits')
            return false, 'invalid_data'
        end
        if data._clothes ~= nil and (type(data._clothes) ~= 'table' or not JRSJsonWithinLimit(data._clothes)) then
            printconsole('Character creation rejected: _clothes over limits')
            return false, 'invalid_data'
        end
        if data._barber ~= nil and (type(data._barber) ~= 'table' or not JRSJsonWithinLimit(data._barber)) then
            printconsole('Character creation rejected: _barber over limits')
            return false, 'invalid_data'
        end

        data.gender = data.gender == 'Female' and 'Female' or 'Male'
        local pedModel = type(data._pedData.pedmodel) == 'table' and data._pedData.pedmodel.model or ''
        if type(pedModel) ~= 'string' or pedModel == '' or #pedModel > 80 or not pedModel:match('^[%w_]+$') then
            return false, 'invalid_ped'
        end
        if getPedPermission(source) ~= true and pedModel ~= 'mp_male' and pedModel ~= 'mp_female' then
            return false, 'ped_not_allowed'
        end

        -- Never trust arbitrary client coordinates for a new character. Resolve
        -- the selected page against the enabled cities in the shared config.
        local coords, selectedSpawnKey = ResolveConfiguredNewCharacterSpawn(data)
        if not coords then
            return reject('no_spawn', 'ch_no_enabled_character_spawn_city_is')
        end
        data.spawnLocationKey = selectedSpawnKey

        -- Name uniqueness: the in-memory claim closes the race between two
        -- players submitting the same name in the same instant; the query covers
        -- names that already exist.
        if CFG.identity.uniqueness ~= 'none' then
            local claimKey = nameClaimKey(identifier, firstname, lastname)
            if claimedNames[claimKey] and claimedNames[claimKey] ~= source then return reject('name_taken') end
            claimedNames[claimKey] = source
            ctx.claim = claimKey
            if nameExists(identifier, firstname, lastname) then return reject('name_taken') end
        end

        local skin = BuildJRSBaseSkin(data)
        -- Zero/missing entries mean no selected garment. Do not fill unused slots.
        local components = type(data._clothes) == 'table' and data._clothes or {}

        local coreState = { done = false, abandoned = false }
        core.addCharacter(source, firstname, lastname, json.encode(skin), json.encode(components), function(ok, charid)
            coreState.success = ok == true and tonumber(charid) ~= nil
            coreState.charid = tonumber(charid)
            coreState.done = true
            if coreState.abandoned and coreState.success then
                -- jrs_core finished AFTER we gave up: remove the orphan row.
                rollbackUnfinishedCharacter({ charid = coreState.charid, identifier = identifier })
            end
        end)

        local deadline = GetGameTimer() + 15000
        while not coreState.done and GetGameTimer() < deadline do Wait(25) end
        if not coreState.done then
            coreState.abandoned = true
            printconsole('jrs_core.addCharacter did not answer within 15s for source', source)
            return false, 'core_timeout'
        end
        if not coreState.success or not coreState.charid then
            printconsole('jrs_core.addCharacter failed for source', source)
            return false, 'core_failed'
        end
        local newCharId = coreState.charid
        unfinishedNewCharacters[source] = { charid = newCharId, identifier = identifier }
        JRSCreateTrace('impl.core_row_created', source, newCharId)

        TriggerEvent('jrs_core:server:characterCreated', source, newCharId, identifier)
        if exports.jrs_core and exports.jrs_core.MarkCharacterAsNew then
            pcall(exports.jrs_core.MarkCharacterAsNew, newCharId)
        end

        ensureCoordsColumnCapacity()
        if not profileColumnsReady then ensureCharacterProfileColumns() end
        ensureCharacterAgingColumns()

        local clothingJson = json.encode(components or {})
        local clothingOutfitId = 'creator_default_' .. tostring(newCharId)
        local clothingGender = data.gender == 'Female' and 'female' or 'male'
        local barberData = type(data._barber) == 'table' and data._barber or {}
        local hairstyleData = type(barberData.hairstyle) == 'table' and barberData.hairstyle or {}
        local hairstyleJson = json.encode(hairstyleData)
        local overlaysJson = json.encode(type(barberData.overlays) == 'table' and barberData.overlays or {})
        local permanentJson = json.encode(type(barberData.permanentoverlay) == 'table' and barberData.permanentoverlay or {})
        local barberOutfitId = GenerateJRSBarberOutfitId()

        -- Everything the character needs is written in ONE transaction: either the
        -- character is complete (profile, creator data, clothing, barber) or the
        -- unfinished-character rollback removes it.
        local statements = {}
        local function add(query, values) statements[#statements + 1] = { query = query, values = values } end

        if profileColumnsReady then
            add([[
                UPDATE jrs_characters
                SET coords = ?, dateofbirth = ?, nickname = ?, occupation = ?, gender = ?, character_desc = ?
                WHERE identifier = ? AND charidentifier = ?
            ]], {
                encodeCoordsForDatabase(coords), birthdate, nickname, occupation,
                clothingGender, JRSCleanText(data.lore or '', 512),
                identifier, newCharId
            })
        else
            -- Creation still succeeds if the database account cannot ALTER the
            -- schema; the profile is retained in jrs_character_creator and the
            -- included migration SQL can be imported later.
            add('UPDATE jrs_characters SET coords = ? WHERE identifier = ? AND charidentifier = ?',
                { encodeCoordsForDatabase(coords), identifier, newCharId })
        end

        if agingColumnsReady then
            local baseAge = calculateBaseAge(birthdate)
            add([[
                UPDATE jrs_characters
                SET base_age = ?, age_years = ?, playtime_seconds = 0
                WHERE identifier = ? AND charidentifier = ?
            ]], { baseAge, baseAge, identifier, newCharId })
        end

        add([[
            INSERT INTO jrs_character_creator (charid, peddata, informations)
            VALUES (?, ?, ?)
            ON DUPLICATE KEY UPDATE
                peddata = VALUES(peddata),
                informations = VALUES(informations)
        ]], {
            newCharId,
            json.encode(data._pedData),
            json.encode({
                lore = data.lore or '',
                birthdate = birthdate,
                birthday = birthDay,
                birthmonth = birthMonth,
                birthyear = birthYear,
                nickname = nickname,
                occupation = occupation
            })
        })

        -- Same tables jrs_clothing / jrs_barber read on every later login.
        add([[
            INSERT INTO jrs_clothing_current (charid, clothes, outfit_id)
            VALUES (?, ?, ?)
            ON DUPLICATE KEY UPDATE
                clothes = VALUES(clothes),
                outfit_id = VALUES(outfit_id)
        ]], { newCharId, clothingJson, clothingOutfitId })
        add([[
            INSERT INTO jrs_clothing_outfits
                (charid, outfit_id, price, name, clothes, singleitems, gender)
            VALUES (?, ?, 0, 'Default', ?, '{}', ?)
            ON DUPLICATE KEY UPDATE
                charid = VALUES(charid),
                price = 0,
                name = 'Default',
                clothes = VALUES(clothes),
                singleitems = '{}',
                gender = VALUES(gender)
        ]], { newCharId, clothingOutfitId, clothingJson, clothingGender })
        add([[
            INSERT INTO jrs_barber (charid, hairstyle, overlays, permanentoverlay, outfit_id)
            VALUES (?, ?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE
                hairstyle = VALUES(hairstyle),
                overlays = VALUES(overlays),
                permanentoverlay = VALUES(permanentoverlay),
                outfit_id = VALUES(outfit_id)
        ]], { newCharId, hairstyleJson, overlaysJson, permanentJson, barberOutfitId })
        add([[
            INSERT INTO jrs_barber_preset
                (charid, outfit_id, price, name, hairstyle, overlays, gender)
            VALUES (?, ?, 0, 'Base', ?, ?, ?)
            ON DUPLICATE KEY UPDATE
                charid = VALUES(charid),
                price = 0,
                name = 'Base',
                hairstyle = VALUES(hairstyle),
                overlays = VALUES(overlays),
                gender = VALUES(gender)
        ]], { newCharId, barberOutfitId, hairstyleJson, overlaysJson, clothingGender })

        local txOk, txResult = pcall(MySQL.transaction.await, statements)
        if not txOk or txResult ~= true then
            printconsole('Character save transaction failed:', tostring(txResult))
            error('character_save_transaction_failed', 0)   -- wrapper rolls the new row back
        end
        JRSCreateTrace('impl.transaction_ok', source, newCharId)

        pcall(function() exports.jrs_core:RefreshAppearanceCache(newCharId) end)

        local coreCharacterRow = MySQL.single.await(
            'SELECT * FROM jrs_characters WHERE charidentifier = ? LIMIT 1',
            { newCharId }
        )
        if not coreCharacterRow then
            Wait(200)
            coreCharacterRow = MySQL.single.await(
                'SELECT * FROM jrs_characters WHERE charidentifier = ? LIMIT 1',
                { newCharId }
            )
        end
        if not coreCharacterRow then
            coreCharacterRow = {
                identifier = identifier,
                charidentifier = newCharId,
                firstname = firstname,
                lastname = lastname,
                nickname = nickname or '',
                occupation = occupation or '',
                dateofbirth = birthdate,
                gender = clothingGender,
                coords = encodeCoordsForDatabase(coords),
                character_desc = JRSCleanText(data.lore or '', 512),
                skinPlayer = json.encode(skin),
                compPlayer = json.encode(components),
            }
        end

        JRSAudit('character_create', { src = source, charid = newCharId, details = {
            firstname = firstname, lastname = lastname, gender = clothingGender,
            spawn = selectedSpawnKey, slots = slots, used = count + 1,
        } })

        -- One bounded retry of the select hop before giving up.
        local selected = selectCoreCharacter(source, newCharId, coreCharacterRow)
        if not selected then
            JRSCreateTrace('impl.select_retry', source, newCharId)
            Wait(500)
            selected = selectCoreCharacter(source, newCharId, coreCharacterRow)
        end
        if not selected then
            printconsole('Character', newCharId, 'was created but jrs_core could not select it for', source)
            rollbackUnfinishedCharacter({ charid = newCharId, identifier = identifier })
            unfinishedNewCharacters[source] = nil
            return false, 'select_failed'
        end
        -- Every row is saved and selected; from here the character is complete and must stay.
        unfinishedNewCharacters[source] = nil
        JRSCreateTrace('impl.selected', source, newCharId)

        local agingSnapshot = startAgingSession(source, newCharId, identifier, birthdate, coreCharacterRow)
        RemovePlayerFromInstance(source)

        local payload = {
            charIdentifier = newCharId,
            skin = skin,
            components = components,
            coords = coords,
            isDead = 0,
            peddata = data._pedData,
            -- Same shape as the selectCharacter payload, so the first spawn
            -- applies hair/beard before reveal instead of the async fallback.
            barber = {
                hairstyle = type(barberData.hairstyle) == 'table' and barberData.hairstyle or {},
                overlays = type(barberData.overlays) == 'table' and barberData.overlays or {},
                permanentoverlay = type(barberData.permanentoverlay) == 'table' and barberData.permanentoverlay or {},
                outfit_id = barberOutfitId,
            },
            age = agingSnapshot and agingSnapshot.ageYears or nil,
        }

        -- Finalization must not depend only on the custom callback response.
        -- A focus change or another resource can interrupt that callback while
        -- the character has already been created and selected in jrs_core.
        TriggerClientEvent('jrs_character_creator:FinalizeCharacter', source, payload)
        JRSCreateTrace('impl.finalize_sent', source, newCharId)
        return payload
    end

    function CreateNewCharacter(src, data)
        local source = tonumber(src)
        if not source or type(data) ~= 'table' then return false, 'invalid_data' end
        local function early(reason)
            JRSCreateTrace('create.refused', source, reason)
            printconsole(('Character creation for %s refused: %s'):format(tostring(source), reason))
            if JRSPlayerConnected(source) then notifyForce(source, identityMessage(source, reason), 5500) end
            return false, reason
        end
        if creatingCharacters[source] then return early('busy') end

        local identifier = getIdentifier(source)
        if not identifier then return early('not_ready') end
        -- One creation per ACCOUNT at a time (two sessions of one identifier,
        -- or a reconnect while the old session is still creating).
        if creatingIdentifiers[identifier] then return early('busy') end

        local ctx = {}
        creationNotified[source] = nil
        creatingCharacters[source] = ctx
        creatingIdentifiers[identifier] = source
        unfinishedNewCharacters[source] = nil

        -- Run the actual creation under xpcall so an unexpected error (a bad
        -- ped/skin field, a DB hiccup, jrs_core/jrs_clothing/jrs_barber
        -- returning a stale or missing export after one of them restarts,
        -- etc) cannot skip the cleanup below. Before this guard, any uncaught
        -- error left the flag stuck for the rest of the connection and the
        -- player could never create a character again without reconnecting.
        local ok, result, reason = xpcall(CreateNewCharacterImpl, function(err)
            return debug and debug.traceback(tostring(err), 2) or tostring(err)
        end, source, data, ctx)

        creatingCharacters[source] = nil
        if creatingIdentifiers[identifier] == source then creatingIdentifiers[identifier] = nil end
        if ctx.claim and claimedNames[ctx.claim] == source then claimedNames[ctx.claim] = nil end
        local unfinished = unfinishedNewCharacters[source]
        unfinishedNewCharacters[source] = nil

        if not ok then
            printconsole('CreateNewCharacter error:', tostring(result))
            if unfinished then rollbackUnfinishedCharacter(unfinished) end
            reason = (tostring(result):find('character_save_transaction_failed', 1, true)) and 'save_failed' or 'server_error'
            result = false
        end

        if result == false then
            JRSCreateTrace('create.failed', source, tostring(reason))
            printconsole(('Character creation for %s failed: %s'):format(tostring(source), tostring(reason)))
            JRSAudit('character_create_rejected', { src = source, details = { reason = reason } })
            -- Every failure is visible to the player, whatever hop produced it.
            if not creationNotified[source] and JRSPlayerConnected(source) then
                local text = identityMessage(source, reason) or _Up(source, 'ch_character_creation_failed')
                notifyForce(source, text, 5500)
            end
        else
            JRSCreateTrace('create.ok', source)
        end
        creationNotified[source] = nil
        return result, reason
    end

    local function canDelete(source)
        if CreatorConfig.CharacterDeletion.enabled ~= true then return false end
        if CreatorConfig.CharacterDeletion.restrictToRoles ~= true then return true end
        local identifier = getIdentifier(source)
        local byId = CreatorConfig.CharacterDeletion.identifier
        if identifier and type(byId) == 'table' and byId[identifier] == true then return true end
        local byRole = CreatorConfig.CharacterDeletion.role
        return type(byRole) == 'table' and byRole[GetCharGroup(source)] == true
    end

    -- ------------------------------------------------------------------------
    -- Deletion: soft delete (grace period) and the real, final delete
    -- ------------------------------------------------------------------------
    local function actorLabel(actor)
        if type(actor) == 'number' then
            if actor == 0 then return 'console' end
            return JRSGetIdentifier(actor) or ('source:' .. tostring(actor))
        end
        return tostring(actor or 'system'):sub(1, 128)
    end

    -- The irreversible delete: runs the jrs_core delete hooks (inventory, ...),
    -- removes every character row in one transaction, then fires the events.
    local function hardDeleteCharacter(charid, actor, reason)
        charid = JRSCharId(charid)
        if not charid then return false end
        if deletingChars[charid] then return false end
        deletingChars[charid] = true

        local ok, result = pcall(function()
            local charRow = MySQL.single.await(
                'SELECT identifier, charidentifier, firstname, lastname FROM jrs_characters WHERE charidentifier = ? LIMIT 1',
                { charid }
            )
            if not charRow then return false end
            local ownerIdentifier = tostring(charRow.identifier or '')

            local hooksOk = true
            local okHooks, resultHooks = pcall(function()
                return exports.jrs_core:RunCharacterDeleteHooks(charid, ownerIdentifier, 'before')
            end)
            if not okHooks or resultHooks == false then hooksOk = false end
            if not hooksOk then
                print(('^1[jrs_character] delete hook rejected character %s^0'):format(charid))
                return false
            end

            local deleted = MySQL.transaction.await({
                { query = 'DELETE FROM jrs_character_creator WHERE charid = ?', values = { charid } },
                { query = 'DELETE FROM jrs_barber_preset WHERE charid = ?', values = { charid } },
                { query = 'DELETE FROM jrs_barber WHERE charid = ?', values = { charid } },
                { query = 'DELETE FROM jrs_clothing_outfits WHERE charid = ?', values = { charid } },
                { query = 'DELETE FROM jrs_clothing_current WHERE charid = ?', values = { charid } },
                { query = 'DELETE FROM jrs_characters WHERE charidentifier = ? AND identifier = ?', values = { charid, ownerIdentifier } },
            }) == true
            if not deleted then return false end

            -- Optional integration tables: best effort, a missing table must not
            -- undo or block the delete that already committed.
            for _, statement in ipairs({
                'DELETE FROM jrs_clothing_wearables WHERE charid = ?',
                'DELETE FROM jrs_appearance_legacy_backup WHERE charid = ?',
            }) do
                pcall(MySQL.query.await, statement, { charid })
            end
            pcall(MySQL.query.await, 'DELETE FROM jrs_idcard WHERE charid = ?', { tostring(charid) })
            pcall(MySQL.query.await, 'DELETE FROM jrs_id_numbers WHERE charid = ?', { tostring(charid) })
            if JRSSchema.history then
                pcall(MySQL.query.await, 'DELETE FROM jrs_character_appearance_history WHERE charid = ?', { charid })
            end
            if JRSSchema.softDelete then
                pcall(MySQL.query.await, 'DELETE FROM jrs_character_softdelete WHERE charid = ?', { charid })
            end

            if core and JRSIsCallable(core.RemoveCharacterFromCache) then
                pcall(core.RemoveCharacterFromCache, charid)
            end
            pcall(function() exports.jrs_core:RunCharacterDeleteHooks(charid, ownerIdentifier, 'after') end)
            TriggerEvent('jrs_pedmenu:server:characterDeleted', charid)
            TriggerEvent('jrs_core:server:characterDeleted', charid, ownerIdentifier)
            JRSAudit('character_purge', { src = type(actor) == 'number' and actor or nil, charid = charid,
                identifier = ownerIdentifier, details = {
                    actor = actorLabel(actor), reason = reason or 'delete',
                    firstname = charRow.firstname, lastname = charRow.lastname } })
            return true
        end)
        deletingChars[charid] = nil
        if not ok then
            print(('^1[jrs_character] delete of character %s failed: %s^0'):format(tostring(charid), tostring(result)))
            return false
        end
        return result == true
    end

    -- Hides the character for graceDays; nothing is removed. Returns true when the
    -- character is (now) soft deleted.
    local function softDeleteCharacter(charid, actor, reason)
        charid = JRSCharId(charid)
        if not charid then return false end
        if deletingChars[charid] then return false end
        deletingChars[charid] = true
        local ok, result = pcall(function()
            local graceSeconds = math.floor(CFG.softDelete.graceDays * 86400)
            local affected = MySQL.update.await([[
                INSERT IGNORE INTO jrs_character_softdelete
                    (charid, identifier, firstname, lastname, purge_at, deleted_by, reason)
                SELECT c.charidentifier, c.identifier, c.firstname, c.lastname,
                       NOW() + INTERVAL ? SECOND, ?, ?
                FROM jrs_characters c WHERE c.charidentifier = ? LIMIT 1
            ]], { graceSeconds, actorLabel(actor), tostring(reason or 'delete'):sub(1, 64), charid })
            if tonumber(affected) and tonumber(affected) > 0 then
                local row = MySQL.single.await('SELECT identifier, firstname, lastname FROM jrs_characters WHERE charidentifier = ? LIMIT 1', { charid })
                TriggerEvent('jrs_character:server:characterSoftDeleted', charid, row and row.identifier or nil)
                JRSAudit('character_delete', { src = type(actor) == 'number' and actor or nil, charid = charid,
                    identifier = row and row.identifier or nil, details = {
                        mode = 'soft', graceDays = CFG.softDelete.graceDays, actor = actorLabel(actor),
                        reason = reason or 'delete', firstname = row and row.firstname, lastname = row and row.lastname } })
                return true
            end
            return JRSIsSoftDeleted(charid)   -- already in the grace period
        end)
        deletingChars[charid] = nil
        if not ok then
            print(('^1[jrs_character] soft delete of character %s failed: %s^0'):format(tostring(charid), tostring(result)))
            return false
        end
        return result == true
    end

    -- opts = { actor = source|string, reason = string, hard = bool }
    local function deleteCharacter(charid, opts)
        opts = type(opts) == 'table' and opts or {}
        charid = JRSCharId(charid)
        if not charid then return false end
        local exists = MySQL.scalar.await('SELECT 1 FROM jrs_characters WHERE charidentifier = ? LIMIT 1', { charid })
        if not exists then return false end
        if CFG.softDelete.active and JRSSchema.softDelete and opts.hard ~= true then
            return softDeleteCharacter(charid, opts.actor, opts.reason)
        end
        return hardDeleteCharacter(charid, opts.actor, opts.reason)
    end

    -- Puts a soft-deleted character back. Returns true or false, reasonCode.
    local function restoreCharacter(charid, actor)
        charid = JRSCharId(charid)
        if not charid or not JRSSchema.softDelete then return false, 'unavailable' end
        if deletingChars[charid] then return false, 'busy' end
        deletingChars[charid] = true
        local ok, result, reason = pcall(function()
            local row = MySQL.single.await([[
                SELECT s.charid, s.identifier, c.firstname, c.lastname
                FROM jrs_character_softdelete s
                JOIN jrs_characters c ON c.charidentifier = s.charid
                WHERE s.charid = ? LIMIT 1
            ]], { charid })
            if not row then return false, 'not_deleted' end
            -- Another active character may have taken the name meanwhile.
            if nameExists(row.identifier, row.firstname, row.lastname, charid) then return false, 'name_taken' end
            local affected = MySQL.update.await('DELETE FROM jrs_character_softdelete WHERE charid = ?', { charid })
            if not tonumber(affected) or tonumber(affected) < 1 then return false, 'not_deleted' end
            TriggerEvent('jrs_character:server:characterRestored', charid, row.identifier)
            JRSAudit('character_restore', { src = type(actor) == 'number' and actor or nil, charid = charid,
                identifier = row.identifier, details = { actor = actorLabel(actor),
                    firstname = row.firstname, lastname = row.lastname } })
            return true, row
        end)
        deletingChars[charid] = nil
        if not ok then
            print(('^1[jrs_character] restore of character %s failed: %s^0'):format(tostring(charid), tostring(result)))
            return false, 'server_error'
        end
        return result, reason
    end

    -- Final delete of every character whose grace period has ended.
    local function purgeExpiredCharacters()
        if not JRSSchema.softDelete then return 0 end
        local ok, rows = pcall(MySQL.query.await,
            'SELECT charid FROM jrs_character_softdelete WHERE purge_at IS NOT NULL AND purge_at <= NOW() ORDER BY purge_at ASC LIMIT 25')
        if not ok or type(rows) ~= 'table' then return 0 end
        local purged = 0
        for _, row in ipairs(rows) do
            if hardDeleteCharacter(row.charid, 'system', 'grace_expired') then purged = purged + 1 end
        end
        return purged
    end

    -- Server-only APIs used by jrs_admin. Permission checks stay in jrs_admin;
    -- jrs_character performs ownership/readiness checks and owns lifecycle changes.
    exports('AdminOpenCharacterEditor', function(playerSource, durationMs)
        local target = tonumber(playerSource)
        if not target or not GetPlayerName(target) then return false, 'player_not_found' end
        if not getActiveCharacter(target) then return false, 'character_not_ready' end
        if not JRSOpenCreatorEditSession(target, durationMs) then return false, 'session_failed' end
        JRSAudit('editor_session_opened', { src = target, charid = GetCharIdentifier(target), details = { via = 'AdminOpenCharacterEditor' } })
        TriggerClientEvent('jrs_character:adminPrepareCharacterEditor', target)
        return true
    end)

    -- Current name/nickname/occupation/story of the character the player is using
    -- (read from the database), to pre-fill the store's "change identity" form.
    exports('AdminGetCharacterIdentity', function(playerSource)
        local target = tonumber(playerSource)
        if not target or not GetPlayerName(target) then return nil, 'player_not_found' end
        local charid = GetCharIdentifier(target)
        if not charid then return nil, 'character_not_ready' end
        local row = MySQL.single.await(
            'SELECT firstname, lastname, nickname, occupation, character_desc FROM jrs_characters WHERE charidentifier = ? LIMIT 1',
            { charid })
        if not row then return nil, 'character_not_found' end
        return {
            firstname = tostring(row.firstname or ''), lastname = tostring(row.lastname or ''),
            nickname = tostring(row.nickname or ''), occupation = tostring(row.occupation or ''),
            lore = tostring(row.character_desc or ''),
        }
    end)

    -- Changes the identity of the active character with the SAME rules as
    -- character creation (charset, length, banned words, unique name).
    -- dryRun = true only validates, so the store can refuse before charging.
    -- Returns true, fields | false, reasonCode. Permission/payment checks stay
    -- with the caller (jrs_pausemenu store).
    exports('AdminSetCharacterIdentity', function(playerSource, data, dryRun)
        local target = tonumber(playerSource)
        if not target or not GetPlayerName(target) then return false, 'player_not_found' end
        local character = getActiveCharacter(target)
        local charid = character and tonumber(character.charIdentifier)
        if not charid then return false, 'character_not_ready' end

        local fields, reason = validateIdentity(type(data) == 'table' and data or {})
        if not fields then return false, reason end
        if nameExists(character.identifier, fields.firstname, fields.lastname, charid) then
            return false, 'name_taken'
        end
        if dryRun == true then return true, fields end

        local ok, err = exports.jrs_core:SetCharacterIdentity(target, fields)
        if not ok then return false, err or 'save_failed' end
        JRSAudit('identity_changed', { src = target, charid = charid,
            details = { via = 'AdminSetCharacterIdentity', firstname = fields.firstname, lastname = fields.lastname } })
        return true, fields
    end)

    exports('AdminOpenCharacterSelector', function(playerSource, durationMs)
        local target = tonumber(playerSource)
        if not target or not GetPlayerName(target) then return false, 'player_not_found' end
        if not getActiveCharacter(target) then return false, 'character_not_ready' end
        local token = JRSCreateAdminSelectorSession(target, durationMs)
        if not token then return false, 'session_failed' end
        TriggerClientEvent('jrs_character:adminOpenSelector', target, token)
        return true
    end)

    exports('AdminDeleteActiveCharacter', function(playerSource)
        local target = tonumber(playerSource)
        if not target or not GetPlayerName(target) then return false, 'player_not_found' end

        local character = getActiveCharacter(target)
        local charid = character and tonumber(character.charIdentifier) or nil
        local identifier = getIdentifier(target)
        if not charid or not identifier then return false, 'character_not_ready' end
        if not JRSLock(target, 'switch', 30000) then return false, 'busy' end

        local ok, success, failure = pcall(function()
            local owned = MySQL.scalar.await(
                'SELECT 1 FROM jrs_characters WHERE identifier = ? AND charidentifier = ? LIMIT 1',
                { identifier, charid }
            )
            if not owned then return false, 'character_not_owned' end

            persistAgingSession(target, false)
            TriggerEvent('jrs_inventory:server:prepareCharacterSwitch', target)
            if not deleteCharacter(charid, { actor = GetInvokingResource() and ('resource:' .. GetInvokingResource()) or 'resource',
                                             reason = 'admin_delete_active' }) then
                return false, 'delete_failed'
            end

            if core and JRSIsCallable(core.ClearCharacter) then
                core.ClearCharacter(target, 'admin_delete_character')
            end
            return true
        end)
        JRSUnlock(target, 'switch')
        if not ok then
            print(('^1[jrs_character] AdminDeleteActiveCharacter failed: %s^0'):format(tostring(success)))
            return false, 'server_error'
        end
        if success ~= true then return false, failure end

        SetTimeout(300, function()
            if GetPlayerName(target) then loadCharacters(target, 0) end
        end)
        return true
    end)

    RegisterNetEvent('jrs_character_creator:deleteCharacter', function(charIdentifier)
        local src = tonumber(source)
        if not src or not JRSAllowRequest(src, 'delete_character', 2, 8000) then return end
        if type(charIdentifier) ~= 'number' and type(charIdentifier) ~= 'string' then return end
        local charid = JRSCharId(charIdentifier)
        local identifier = getIdentifier(src)
        if not charid or not identifier then return end
        if not canDelete(src) then
            notify(src, _Up(src, 'ch_character_deletion_is_disabled'), 5000)
            return
        end
        -- One delete per player at a time; not while a switch / creation runs.
        if JRSIsLocked(src, 'switch', 30000) or creatingCharacters[src] then return end
        if not JRSLock(src, 'delete', 30000) then return end

        local ok, err = pcall(function()
            local owned = MySQL.scalar.await('SELECT 1 FROM jrs_characters WHERE identifier = ? AND charidentifier = ? LIMIT 1', {
                identifier, charid
            })
            if not owned or JRSIsSoftDeleted(charid) then
                notify(src, _Up(src, 'ch_character_not_found'), 4000)
                return
            end
            -- Never delete the character that is loaded in the world right now.
            if tonumber(GetCharIdentifier(src)) == charid then
                local readyApi = jrsCore or core
                if readyApi and JRSIsCallable(readyApi.isCharacterReady) and readyApi.isCharacterReady(src) then
                    notify(src, _Up(src, 'ch_character_deletion_failed'), 5000)
                    return
                end
            end
            if not deleteCharacter(charid, { actor = src, reason = 'player_request' }) then
                notify(src, _Up(src, 'ch_character_deletion_failed'), 5000)
                return
            end
            notify(src, _Up(src, 'ch_character_deleted_successfully'), 4000)
            SetTimeout(300, function() if GetPlayerName(src) then loadCharacters(src, 0) end end)
        end)
        JRSUnlock(src, 'delete')
        if not ok then print(('^1[jrs_character] deleteCharacter event failed: %s^0'):format(tostring(err))) end
    end)

    Callback.register('jrs_character_creator:GetCharSkinTone', function(source, male, characterid)
        local charid = characterid ~= nil and JRSCharId(characterid) or GetCharIdentifier(source)
        local identifier = getIdentifier(source)
        if not charid or not identifier then return 0 end
        local row = MySQL.single.await([[
            SELECT cc.peddata, c.skinPlayer
            FROM jrs_characters c
            LEFT JOIN jrs_character_creator cc ON cc.charid = c.charidentifier
            WHERE c.identifier = ? AND c.charidentifier = ? LIMIT 1
        ]], { identifier, charid })
        if not row or JRSIsSoftDeleted(charid) then return 0 end
        local peddata = decode(row.peddata, {})
        if next(peddata) and peddata.skintone then
            local gender = male and 'Male' or 'Female'
            local set = DefaultChar[gender] and DefaultChar[gender][tonumber(peddata.skintone) or 1]
            if set then return GetHashKey(set.HeadTexture[1]) end
        end
        local skin = decode(row.skinPlayer, {})
        return tonumber(skin.albedo) or 0
    end)

    -- ------------------------------------------------------------------------
    -- Commands
    -- ------------------------------------------------------------------------
    local function aceAllowed(source, ace)
        if source == 0 then return true end
        return ace and IsPlayerAceAllowed(tostring(source), ace) == true
    end

    -- Existing role / identifier lists (jrs_core groups) PLUS an optional ACE.
    local function hasAdminPermission(source, commandConfig, ace)
        if source == 0 then return true end
        if aceAllowed(source, ace) then return true end
        local group = GetCharGroup(source)
        for _, role in ipairs(commandConfig.allowedRoles or {}) do
            if role == group then return true end
        end
        local ids = GetPlayerIdentifiers(source)
        for _, playerId in ipairs(ids) do
            for _, allowed in ipairs(commandConfig.allowedIdentifiers or {}) do
                if playerId == allowed then return true end
            end
        end
        return false
    end

    -- Command output: console for source 0, tip + chat line for a player.
    local function reply(source, text)
        text = tostring(text)
        if source == 0 or not source then
            print('[jrs_character] ' .. text)
            return
        end
        TriggerClientEvent('jrs_core:sendRightTipNotification', source, text:sub(1, 200), 6000)
        TriggerClientEvent('chat:addMessage', source, { args = { 'jrs_character', text } })
    end

    if CreatorConfig.Commands.deleteCharacter.enabled then
        RegisterCommand(CreatorConfig.Commands.deleteCharacter.command, function(source, args)
            source = tonumber(source) or 0
            if not hasAdminPermission(source, CreatorConfig.Commands.deleteCharacter, CFG.legacyAce.deleteCharacter) then
                notify(source, _Up(source, 'ch_you_do_not_have_permission'), 4000)
                return
            end
            if source ~= 0 and not JRSAllowRequest(source, 'cmd_deletechar', 4, 10000) then return end
            local charid = JRSCharId(args[1])
            if not charid then
                reply(source, ('Usage: /%s <charidentifier> [hard]'):format(CreatorConfig.Commands.deleteCharacter.command))
                return
            end
            local row = MySQL.single.await('SELECT firstname, lastname FROM jrs_characters WHERE charidentifier = ? LIMIT 1', { charid })
            if not row then
                reply(source, _Up(source, 'ch_character_not_found'))
                return
            end
            -- "hard" skips the grace period; it needs the dedicated purge ACE.
            local wantHard = tostring(args[2] or ''):lower() == 'hard'
            if wantHard and not aceAllowed(source, CFG.commands.purge.ace) then
                reply(source, 'The hard option needs the ' .. CFG.commands.purge.ace .. ' permission.')
                return
            end
            if not deleteCharacter(charid, { actor = source, reason = 'admin_command', hard = wantHard }) then
                reply(source, _Up(source, 'ch_character_deletion_failed'))
                return
            end
            reply(source, _Up(source, 'ch_deleted_id', row.firstname or '', row.lastname or '', charid))
        end, false)
    end

    if CreatorConfig.Commands.secondChance.enabled then
        RegisterCommand(CreatorConfig.Commands.secondChance.command, function(source, args)
            source = tonumber(source) or 0
            if not hasAdminPermission(source, CreatorConfig.Commands.secondChance, CFG.legacyAce.secondChance) then
                notify(source, _Up(source, 'ch_you_do_not_have_permission'), 4000)
                return
            end
            if source ~= 0 and not JRSAllowRequest(source, 'cmd_secondchance', 4, 10000) then return end
            local target = JRSNumberInRange(args[1], 1, 65535)
            if not target or not GetPlayerName(target) then
                reply(source, _Up(source, 'ch_player_not_found'))
                return
            end
            if not getActiveCharacter(target) then
                reply(source, 'That player has no loaded character.')
                return
            end
            JRSOpenCreatorEditSession(target, 600000)
            JRSAudit('editor_session_opened', { src = source, charid = GetCharIdentifier(target), details = {
                via = 'secondchance', target = JRSGetIdentifier(target) } })
            TriggerClientEvent('jrs_character_creator:SecondChance', target)
            reply(source, _Up(source, 'ch_character_editor_opened_for_the_player'))
            notify(target, _Up(target, 'ch_an_administrator_opened_character_customization'), 5000)
        end, false)
    end


    RegisterNetEvent('jrs_character:requestAgeSnapshot', function()
        local src = tonumber(source)
        if not JRSAllowRequest(src, 'age_snapshot', 8, 10000) then return end
        if not src then return end

        local session = activeAgingSessions[src]
        local snapshot = nil
        if session then
            snapshot = getLiveAgingSnapshot(
                src,
                session.charid,
                session.identifier,
                session.birthdate,
                nil
            )
        else
            local character = getActiveCharacter(src)
            local charid = character and tonumber(character.charIdentifier)
            local identifier = character and tostring(character.identifier or getIdentifier(src) or '') or ''
            if charid and identifier ~= '' then
                local row = MySQL.single.await([[
                    SELECT DATE_FORMAT(dateofbirth, '%Y-%m-%d') AS dateofbirth, playtime_seconds, base_age, age_years
                    FROM jrs_characters
                    WHERE identifier = ? AND charidentifier = ?
                    LIMIT 1
                ]], { identifier, charid })
                if row then
                    snapshot = ensureCharacterAgingState(identifier, charid, row.dateofbirth, row)
                end
            end
        end

        if snapshot then
            TriggerClientEvent('jrs_character:ageUpdated', src, {
                age = snapshot.ageYears,
                playtimeSeconds = snapshot.playtimeSeconds,
                hoursPerYear = tonumber(Config and Config.HoursPerYear) or 100,
                secondsToNextYear = snapshot.secondsToNextYear,
            })
        end
    end)

    AddEventHandler('jrs_character:agingStopSession', function(playerSource)
        persistAgingSession(tonumber(playerSource), false)
    end)

    CreateThread(function()
        Wait(5000)
        while true do
            local minutes = math.max(1, tonumber(Config and Config.AgingSaveIntervalMinutes) or 5)
            Wait(math.floor(minutes * 60000))
            if isPlaytimeAgingEnabled() then
                local sources = {}
                for src in pairs(activeAgingSessions) do sources[#sources + 1] = src end
                for _, src in ipairs(sources) do
                    persistAgingSession(src, true)
                end
            end
        end
    end)

    -- Restore sessions when this resource is restarted while players are online.
    CreateThread(function()
        Wait(3500)
        if not isPlaytimeAgingEnabled() then return end
        ensureCharacterAgingColumns()
        for _, playerId in ipairs(GetPlayers()) do
            local src = tonumber(playerId)
            local character = getActiveCharacter(src)
            local charid = character and tonumber(character.charIdentifier)
            local identifier = character and tostring(character.identifier or getIdentifier(src) or '') or ''
            if src and charid and identifier ~= '' then
                local row = MySQL.single.await([[
                    SELECT DATE_FORMAT(dateofbirth, '%Y-%m-%d') AS dateofbirth, playtime_seconds, base_age, age_years
                    FROM jrs_characters
                    WHERE identifier = ? AND charidentifier = ?
                    LIMIT 1
                ]], { identifier, charid })
                if row then startAgingSession(src, charid, identifier, row.dateofbirth, row) end
            end
        end
    end)

    AddEventHandler('playerDropped', function()
        local src = tonumber(source)
        if not src then return end
        -- The creation guards are released by CreateNewCharacter itself when its
        -- (possibly still running) attempt finishes; only the aging session is
        -- closed here, and a failing save must not leak the table entry.
        local ok, err = pcall(persistAgingSession, src, false)
        activeAgingSessions[src] = nil
        if not ok then
            print(('^1[%s] could not save the aging session of %s: %s^7'):format(GetCurrentResourceName(), tostring(src), tostring(err)))
        end
    end)

    AddEventHandler('onResourceStop', function(resourceName)
        if resourceName ~= GetCurrentResourceName() then return end
        local sources = {}
        for src in pairs(activeAgingSessions) do sources[#sources + 1] = src end
        for _, src in ipairs(sources) do
            persistAgingSession(src, false)
        end
    end)

    exports('GetCharacterAge', function(playerSource)
        local src = tonumber(playerSource)
        if not src then return nil end

        local session = activeAgingSessions[src]
        if session then
            local snapshot = getLiveAgingSnapshot(
                src,
                session.charid,
                session.identifier,
                session.birthdate,
                nil
            )
            return snapshot.ageYears, snapshot
        end

        local character = getActiveCharacter(src)
        local charid = character and tonumber(character.charIdentifier)
        local identifier = character and tostring(character.identifier or getIdentifier(src) or '') or ''
        if not charid or identifier == '' then return nil end
        local row = MySQL.single.await([[
            SELECT identifier, charidentifier, DATE_FORMAT(dateofbirth, '%Y-%m-%d') AS dateofbirth, playtime_seconds, base_age, age_years
            FROM jrs_characters
            WHERE identifier = ? AND charidentifier = ?
            LIMIT 1
        ]], { identifier, charid })
        if not row then return nil end
        local snapshot = ensureCharacterAgingState(identifier, charid, row.dateofbirth, row)
        return snapshot.ageYears, snapshot
    end)

    exports('GetCharacterAgeById', function(characterId)
        local charid = tonumber(characterId)
        if not charid then return nil end
        local row = MySQL.single.await([[
            SELECT identifier, charidentifier, DATE_FORMAT(dateofbirth, '%Y-%m-%d') AS dateofbirth, playtime_seconds, base_age, age_years
            FROM jrs_characters
            WHERE charidentifier = ?
            LIMIT 1
        ]], { charid })
        if not row then return nil end
        local snapshot = ensureCharacterAgingState(
            row.identifier,
            row.charidentifier,
            row.dateofbirth,
            row
        )
        return snapshot.ageYears, snapshot
    end)

    -- ------------------------------------------------------------------------
    -- Exports: slots + summaries + soft delete
    -- ------------------------------------------------------------------------
    local function slotsPayload(limit, origin, used)
        return { limit = limit, used = used, free = math.max(0, limit - used), source = origin, max = CFG.slots.hardMax }
    end

    -- Slot information for an online player. Soft-deleted characters do not count.
    exports('GetCharacterSlots', function(playerSource)
        local src = tonumber(playerSource)
        if not src or not JRSPlayerConnected(src) then return nil end
        local identifier = getIdentifier(src)
        if not identifier then return nil end
        local limit, origin = getSlotLimit(src)
        return slotsPayload(limit, origin, countActiveCharacters(identifier))
    end)

    -- Slot information for any identifier (online or not). Role based slots need
    -- a live player and are therefore not applied here.
    exports('GetCharacterSlotsForIdentifier', function(identifier)
        if type(identifier) ~= 'string' or identifier == '' or #identifier > 128 then return nil end
        local limit, origin = resolveSlots({ identifier }, identifier, nil, nil)
        return slotsPayload(limit, origin, countActiveCharacters(identifier))
    end)

    -- Safe, read-only summaries of the player's own characters: no money,
    -- inventory, coordinates or identifiers.
    exports('GetCharacterSummaries', function(playerSource)
        local src = tonumber(playerSource)
        if not src or not JRSPlayerConnected(src) then return {} end
        local identifier = getIdentifier(src)
        if not identifier then return {} end

        local soft = ''
        if JRSSchema.softDelete then
            soft = ' AND NOT EXISTS (SELECT 1 FROM jrs_character_softdelete s WHERE s.charid = c.charidentifier)'
        end
        local ok, rows = pcall(MySQL.query.await,
            "SELECT c.charidentifier, c.firstname, c.lastname, c.nickname, c.occupation, c.gender, c.job, c.jobgrade, "
            .. "c.isdead, c.last_played, DATE_FORMAT(c.dateofbirth, '%Y-%m-%d') AS dateofbirth "
            .. "FROM jrs_characters c WHERE c.identifier = ?" .. soft .. " ORDER BY c.charidentifier ASC LIMIT 12",
            { identifier })
        if not ok or type(rows) ~= 'table' then
            -- Older schema without the profile columns: minimal safe subset.
            ok, rows = pcall(MySQL.query.await,
                "SELECT c.charidentifier, c.firstname, c.lastname, c.job, c.jobgrade, c.isdead "
                .. "FROM jrs_characters c WHERE c.identifier = ?" .. soft .. " ORDER BY c.charidentifier ASC LIMIT 12",
                { identifier })
            if not ok or type(rows) ~= 'table' then return {} end
        end

        local activeCharId = tonumber(GetCharIdentifier(src))
        local summaries = {}
        for _, row in ipairs(rows) do
            local charId = tonumber(row.charidentifier)
            if charId then
                local lastPlayed = row.last_played
                if type(lastPlayed) ~= 'string' and type(lastPlayed) ~= 'number' then lastPlayed = nil end
                summaries[#summaries + 1] = {
                    charId = charId,
                    firstname = tostring(row.firstname or ''),
                    lastname = tostring(row.lastname or ''),
                    nickname = tostring(row.nickname or ''),
                    occupation = tostring(row.occupation or ''),
                    gender = tostring(row.gender or ''),
                    job = tostring(row.job or 'unemployed'),
                    jobGrade = tonumber(row.jobgrade) or 0,
                    dateOfBirth = tostring(row.dateofbirth or ''),
                    isDead = (tonumber(row.isdead) or 0) == 1,
                    lastPlayed = lastPlayed,
                    active = activeCharId ~= nil and activeCharId == charId,
                }
            end
        end
        return summaries
    end)

    -- Server-side restore for other resources (permission checks are the caller's).
    exports('RestoreDeletedCharacter', function(charid)
        local ok, reason = restoreCharacter(charid, 'resource:' .. tostring(GetInvokingResource() or 'unknown'))
        return ok == true, ok == true and nil or reason
    end)

    exports('IsCharacterSoftDeleted', function(charid)
        return JRSIsSoftDeleted(charid)
    end)

    -- ------------------------------------------------------------------------
    -- Appearance rollback
    -- ------------------------------------------------------------------------
    local function findOnlinePlayerWithCharacter(charid)
        for _, playerId in ipairs(GetPlayers()) do
            local src = tonumber(playerId)
            if src and tonumber(GetCharIdentifier(src)) == charid then return src end
        end
        return nil
    end

    -- Restores snapshot `versionId` (default: the newest) of a character. The
    -- current state is snapshotted first, so a rollback can itself be undone.
    local function rollbackAppearance(charid, versionId, actor)
        charid = JRSCharId(charid)
        if not charid or not JRSSchema.history then return false, 'unavailable' end
        if findOnlinePlayerWithCharacter(charid) then return false, 'character_online' end
        if JRSIsSoftDeleted(charid) then return false, 'character_deleted' end

        local row
        if versionId then
            row = MySQL.single.await('SELECT * FROM jrs_character_appearance_history WHERE charid = ? AND id = ? LIMIT 1',
                { charid, versionId })
        else
            row = MySQL.single.await('SELECT * FROM jrs_character_appearance_history WHERE charid = ? ORDER BY id DESC LIMIT 1',
                { charid })
        end
        if not row then return false, 'no_snapshot' end

        JRSSnapshotAppearance(charid, 'pre_rollback', actorLabel(actor))

        local statements = {}
        local function add(query, values) statements[#statements + 1] = { query = query, values = values } end
        local outfitId = 'creator_default_' .. tostring(charid)
        if row.peddata ~= nil then
            add("INSERT INTO jrs_character_creator (charid, peddata, informations) VALUES (?, ?, '{}') ON DUPLICATE KEY UPDATE peddata = VALUES(peddata)",
                { charid, row.peddata })
        end
        if row.skin ~= nil then
            add('UPDATE jrs_characters SET skinPlayer = ? WHERE charidentifier = ?', { row.skin, charid })
        end
        if row.comp ~= nil then
            add('UPDATE jrs_characters SET compPlayer = ? WHERE charidentifier = ?', { row.comp, charid })
        end
        if row.hairstyle ~= nil then
            add([[INSERT INTO jrs_barber (charid, hairstyle, overlays, permanentoverlay, outfit_id)
                  VALUES (?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE hairstyle = VALUES(hairstyle),
                  overlays = VALUES(overlays), permanentoverlay = VALUES(permanentoverlay), outfit_id = VALUES(outfit_id)]],
                { charid, row.hairstyle, row.overlays or '[]', row.permanentoverlay or '[]', tostring(row.barber_outfit_id or '0') })
            add("UPDATE jrs_barber_preset SET hairstyle = ?, overlays = ? WHERE charid = ? AND name = 'Base'",
                { row.hairstyle, row.overlays or '[]', charid })
        end
        if row.clothes ~= nil then
            add([[INSERT INTO jrs_clothing_current (charid, clothes, outfit_id) VALUES (?, ?, ?)
                  ON DUPLICATE KEY UPDATE clothes = VALUES(clothes), outfit_id = VALUES(outfit_id)]],
                { charid, row.clothes, outfitId })
            add('UPDATE jrs_clothing_outfits SET clothes = ? WHERE charid = ? AND outfit_id = ?',
                { row.clothes, charid, outfitId })
        end
        if #statements == 0 then return false, 'empty_snapshot' end
        if MySQL.transaction.await(statements) ~= true then return false, 'write_failed' end

        pcall(function() exports.jrs_core:RefreshAppearanceCache(charid) end)
        TriggerEvent('jrs_admin:playerScale:forgetCreatorScale', charid)
        JRSAudit('appearance_rollback', { src = type(actor) == 'number' and actor or nil, charid = charid, details = {
            version = tonumber(row.id), snapshotTakenAt = tostring(row.created_at), actor = actorLabel(actor) } })
        return true, row
    end

    -- ------------------------------------------------------------------------
    -- Admin commands (restricted + ACE)
    -- ------------------------------------------------------------------------
    local function registerAdminCommand(key, usage, handler)
        local def = CFG.commands[key]
        if not def or not def.enabled then return end
        RegisterCommand(def.command, function(source, args)
            source = tonumber(source) or 0
            if not aceAllowed(source, def.ace) then
                reply(source, 'You do not have permission (' .. def.ace .. ').')
                return
            end
            if source ~= 0 and not JRSAllowRequest(source, 'admincmd:' .. key, 5, 10000) then
                reply(source, 'Slow down.')
                return
            end
            local ok, err = pcall(handler, source, args, usage:format(def.command))
            if not ok then
                print(('^1[jrs_character] /%s failed: %s^7'):format(def.command, tostring(err)))
                reply(source, 'The command failed; see the server console.')
            end
        end, true)   -- restricted: also needs  command.<name>  ACE
    end

    local function likeEscape(text)
        return (text:gsub('[\\%%_]', '\\%0'))
    end

    registerAdminCommand('listDeleted', '/%s [account identifier fragment]', function(source, args)
        if not JRSSchema.softDelete then return reply(source, 'Soft delete is not available (table missing).') end
        local sql = [[SELECT s.charid, s.identifier, s.firstname, s.lastname, s.deleted_at, s.purge_at
                      FROM jrs_character_softdelete s]]
        local params = {}
        if args[1] and args[1] ~= '' then
            sql = sql .. ' WHERE s.identifier LIKE ?'
            params[1] = '%' .. likeEscape(JRSCleanText(args[1], 64)) .. '%'
        end
        local rows = MySQL.query.await(sql .. ' ORDER BY s.deleted_at DESC LIMIT 15', params) or {}
        if #rows == 0 then return reply(source, 'No characters are waiting in the grace period.') end
        reply(source, ('%d character(s) in the grace period:'):format(#rows))
        for _, row in ipairs(rows) do
            reply(source, ('#%s %s %s [%s] deleted %s, final delete %s'):format(
                tostring(row.charid), tostring(row.firstname), tostring(row.lastname), tostring(row.identifier),
                tostring(row.deleted_at), tostring(row.purge_at or 'never')))
        end
    end)

    registerAdminCommand('restore', '/%s <charidentifier>', function(source, args, usage)
        local charid = JRSCharId(args[1])
        if not charid then return reply(source, 'Usage: ' .. usage) end
        local ok, info = restoreCharacter(charid, source)
        if not ok then
            local why = {
                not_deleted = 'That character is not waiting in the grace period.',
                name_taken = 'Another active character now uses that name; rename or purge one of them first.',
                busy = 'That character is being processed; try again.',
                unavailable = 'Soft delete is not available.',
            }
            return reply(source, why[info] or ('Restore failed (' .. tostring(info) .. ').'))
        end
        local used = countActiveCharacters(info.identifier)
        reply(source, ('Restored #%d %s %s. The account now has %d active character(s).'):format(
            charid, tostring(info.firstname), tostring(info.lastname), used))
    end)

    registerAdminCommand('purge', '/%s <charidentifier> confirm', function(source, args, usage)
        local charid = JRSCharId(args[1])
        if not charid or tostring(args[2] or ''):lower() ~= 'confirm' then
            return reply(source, 'Usage: ' .. usage .. ' (permanently deletes a character in the grace period)')
        end
        if not JRSIsSoftDeleted(charid) then
            return reply(source, 'Only characters waiting in the grace period can be purged. Delete the character first.')
        end
        if hardDeleteCharacter(charid, source, 'admin_purge') then
            reply(source, ('Character #%d was permanently deleted.'):format(charid))
        else
            reply(source, 'The purge failed (a delete hook may have refused it); see the server console.')
        end
    end)

    registerAdminCommand('history', '/%s <charidentifier>', function(source, args, usage)
        local charid = JRSCharId(args[1])
        if not charid then return reply(source, 'Usage: ' .. usage) end
        if not JRSSchema.history then return reply(source, 'Appearance history is not available (table missing).') end
        local rows = MySQL.query.await(
            'SELECT id, reason, actor, created_at FROM jrs_character_appearance_history WHERE charid = ? ORDER BY id DESC LIMIT 50',
            { charid }) or {}
        if #rows == 0 then return reply(source, 'No appearance snapshots for that character.') end
        reply(source, ('%d snapshot(s) for #%d (newest first; the id is the version):'):format(#rows, charid))
        for _, row in ipairs(rows) do
            reply(source, ('version %s | %s | %s | by %s'):format(
                tostring(row.id), tostring(row.created_at), tostring(row.reason), tostring(row.actor)))
        end
    end)

    registerAdminCommand('rollback', '/%s <charidentifier> [version]', function(source, args, usage)
        local charid = JRSCharId(args[1])
        if not charid then return reply(source, 'Usage: ' .. usage) end
        local version
        if args[2] ~= nil then
            version = JRSNumberInRange(args[2], 1, 9007199254740991)
            if not version then return reply(source, 'Usage: ' .. usage) end
            version = math.floor(version)
        end
        local ok, info = rollbackAppearance(charid, version, source)
        if not ok then
            local why = {
                character_online = 'That character is loaded right now. Ask the player to go back to the character selector first.',
                character_deleted = 'That character is in the delete grace period; restore it first.',
                no_snapshot = 'No such appearance snapshot.',
                unavailable = 'Appearance history is not available.',
                empty_snapshot = 'That snapshot holds no data.',
                write_failed = 'The database refused the rollback; nothing was changed.',
            }
            return reply(source, why[info] or ('Rollback failed (' .. tostring(info) .. ').'))
        end
        reply(source, ('Character #%d restored to appearance version %s (the previous state was saved as a new snapshot).')
            :format(charid, tostring(info.id)))
    end)

    registerAdminCommand('slots', '/%s <serverId | identifier>', function(source, args, usage)
        local target = args[1]
        if not target or target == '' then return reply(source, 'Usage: ' .. usage) end
        local playerId = JRSNumberInRange(target, 1, 65535)
        local info
        if playerId and JRSPlayerConnected(playerId) then
            local identifier = getIdentifier(playerId)
            local limit, origin = getSlotLimit(playerId)
            info = slotsPayload(limit, origin, identifier and countActiveCharacters(identifier) or 0)
            target = identifier or target
        else
            local identifier = JRSCleanText(target, 128)
            if not identifier:find(':', 1, true) then return reply(source, 'Usage: ' .. usage) end
            local limit, origin = resolveSlots({ identifier }, identifier, nil, nil)
            info = slotsPayload(limit, origin, countActiveCharacters(identifier))
        end
        reply(source, ('%s: %d of %d slots used (%d free), limit comes from "%s", hard cap %d.'):format(
            tostring(target), info.used, info.limit, info.free, info.source, info.max))
    end)

    -- ------------------------------------------------------------------------
    -- Grace-period purge loop (bounded: one sweep per interval)
    -- ------------------------------------------------------------------------
    CreateThread(function()
        Wait(20000)
        while true do
            if CFG.softDelete.enabled and JRSSchema.softDelete then
                local ok, purged = pcall(purgeExpiredCharacters)
                if not ok then
                    print(('^1[jrs_character] purge sweep failed: %s^7'):format(tostring(purged)))
                end
            end
            Wait(CFG.softDelete.purgeIntervalMinutes * 60000)
        end
    end)
end
end
