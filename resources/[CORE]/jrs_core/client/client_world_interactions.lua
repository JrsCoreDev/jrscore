-- JRS client runtime; sections execute in manifest order.

-- Source section: client/client_functions.lua
do
local Functions = {}

-----------------------------------------------------------
--[[ Base Events  ]]--
-----------------------------------------------------------

AddEventHandler('onResourceStop', function(resourceName)
    if (GetCurrentResourceName() ~= resourceName) then
        return
    end

    Functions = nil

end)

-------------------------------------------------------------
--[[ Functions  ]]--
-----------------------------------------------------------

function GetFunctions()
    return Functions
end




Functions.GetPlayerData = function()

    local wait = true
    local data_result

    TriggerEvent("jrs_core:ExecuteServerCallBack", "jrs:getPlayerData", function(cb)
        data_result = cb
        wait = false
    end)

    while wait do
        Wait(25)
    end

    return data_result

end




Functions.GetTableLength = function(T)
    local count = 0
    for _ in pairs(T) do count = count + 1 end
    return count
end
end

-- Source section: client/inputwheel.lua
do
local WHEEL_DEBUG = '^3[jrs_core WHEEL]^7 '
local NATIVE_DISABLE_CONTROL_ACTION = 0xFE99B66D079CF6BC
local INPUT_OPEN_WHEEL_MENU = 0xAC4BD4F1
local INPUT_QUICK_SHORTCUT_ABILITIES_MENU = 0x9CC7A1A4

local function dbg(...)
    if Config.InputWheel.Debug then
        print(WHEEL_DEBUG, ...)
    end
end

local function toHex(v)
    if type(v) ~= 'number' then
        return tostring(v)
    end
    if v < 0 then
        v = 0x100000000 + v
    end
    return string.format('0x%08X', v)
end

local function safeHash(nameOrHash)
    if type(nameOrHash) == 'number' then
        return nameOrHash
    end
    return GetHashKey(tostring(nameOrHash))
end

local function itemNameOrDefault(idx, args, fallback)
    return tostring(args[idx] or fallback)
end

local function qtyOrDefault(idx, args, fallback)
    local n = tonumber(args[idx] or fallback)
    if not n or n < 1 then
        return fallback
    end
    return math.floor(n)
end

local WheelHook = {
    enabled = true,
    isOpen = false,
    currentWheel = 0,
    selectedItem = 0,
    lastSelectedItem = 0,
    currentUsableItem = 0,
    currentUsableJrsItem = nil,
    sawHeld = false,
    lastUseAt = 0,
    useCooldownMs = (Config.InputWheel.Sync and Config.InputWheel.Sync.UseCooldownMs) or 350,
    onMountOpened = false,
    forceWeaponsOnOpen = false,
    switchedToWeapons = false,
    weaponTransitionRequested = false,
    weaponTransitionAttempts = 0,
    tabTaps = 0,
    nextTransitionAt = 0,
    openedAt = 0,
}

local WheelState = {
    desiredCounts = {},
    appliedCounts = {},
    extraEntries = {},    -- server-provided entries for auto-mirrored items (not in Config)
    signatures = {},      -- jrs key -> effect signature (H/S/D cores it restores)
    resolvedNative = {},  -- jrs key -> native item hash that is actually mirrored
    nativeHashToJrs = {},
    retries = {},         -- jrs key -> failed repair attempts since the last snapshot
}

local function getWheelEntry(jrsKey)
    local items = Config.InputWheel.WheelItems
    return (items and items[jrsKey]) or WheelState.extraEntries[jrsKey]
end

local function nativeKeyIsValid(hash)
    if not ItemdatabaseIsKeyValid then
        return true
    end
    local ok, valid = pcall(ItemdatabaseIsKeyValid, hash, 0)
    return (not ok) or valid == true or valid == 1
end

local MULTI_SLOT_TONIC_HASHES = {
    [safeHash('consumable_tonic')] = true,
    [safeHash('consumable_tonic_used')] = true,
    [safeHash('consumable_potent_tonic')] = true,
    [safeHash('consumable_special_tonic')] = true,
}

-- Chooses the native item mirrored for a jrs item. Natives the game lists on the wheel
-- (Config.InputWheel.ShownNatives) are used as-is; anything else takes the place of an unused
-- native from Config.InputWheel.Substitutes so it still gets its own wheel entry. Names the item
-- database rejects fall through to the entry's fallback list. `used` holds the hashes already
-- taken by other owned items.
local function pickNativeHash(jrsKey, used, shown)
    local entry = getWheelEntry(jrsKey)
    if not entry then
        return nil
    end
    local wanted = safeHash(entry.nativeName)
    local substitute = Config.InputWheel.SubstituteUnlisted ~= false
    -- If wanted is valid and shown (and not already taken by another item in this bag), use it directly
    if nativeKeyIsValid(wanted) and (shown[wanted] or not substitute) and not used[wanted] then
        return wanted
    end
    if substitute then
        local kind = entry.kind or ((entry.nativeName == 'consumable_coffee') and 'drink' or 'food')
        -- prefer natives whose wheel description/icons match what the item really restores
        local sig = WheelState.signatures[jrsKey]
        local pool = sig and (Config.InputWheel.SubstitutesBySignature or {})[sig]
            or (Config.InputWheel.Substitutes or {})[kind] or {}
        local firstValid = nil
        for i = 1, #pool do
            local hash = safeHash(pool[i])
            -- Never allow multi-slot miracle tonics as a substitute (prevents 3-slot duplication)
            if nativeKeyIsValid(hash) and not MULTI_SLOT_TONIC_HASHES[hash] then
                firstValid = firstValid or hash
                if not used[hash] then
                    return hash
                end
            end
        end
        if firstValid then
            return firstValid -- pool exhausted: share an entry rather than lose the item
        end
    end
    if nativeKeyIsValid(wanted) and not used[wanted] then
        return wanted
    end
    local fallbacks = Config.InputWheel.FallbackNatives or {}
    local extra = entry.fallback
    if not extra then
        extra = (entry.nativeName == 'consumable_coffee') and fallbacks.drink or fallbacks.generic
    end
    for i = 1, #(extra or {}) do
        local hash = safeHash(extra[i])
        if nativeKeyIsValid(hash) and not MULTI_SLOT_TONIC_HASHES[hash] and not used[hash] then
            return hash
        end
    end
    if nativeKeyIsValid(wanted) then
        return wanted
    end
    return nil
end

local function resolveNativeHash(jrsKey)
    return WheelState.resolvedNative[jrsKey]
end

-- Deterministic assignment (sorted keys, natives the game lists first) so the same bag always
-- produces the same wheel. Returns the previous assignment so callers can move items whose
-- native changed.
local function assignNatives()
    local previous = WheelState.resolvedNative
    local shown = {}
    for _, name in ipairs(Config.InputWheel.ShownNatives or {}) do
        shown[safeHash(name)] = true
    end

    local keys = {}
    for jrsKey, count in pairs(WheelState.desiredCounts) do
        if (tonumber(count) or 0) > 0 then keys[#keys + 1] = jrsKey end
    end
    table.sort(keys)

    local assigned, used = {}, {}
    for pass = 1, 2 do
        for i = 1, #keys do
            local jrsKey = keys[i]
            local entry = getWheelEntry(jrsKey)
            local isShown = (entry and shown[safeHash(entry.nativeName)]) and true or false
            if (pass == 1) == isShown and not assigned[jrsKey] then
                local hash = pickNativeHash(jrsKey, used, shown)
                if hash then
                    assigned[jrsKey] = hash
                    used[hash] = true
                    if entry and hash ~= safeHash(entry.nativeName) then
                        dbg(('%s (%s) takes the place of %s'):format(tostring(jrsKey), tostring(entry.nativeName), tostring(hash)))
                    end
                end
            end
        end
    end
    -- items that left the bag but still have native units to remove keep their old native
    for jrsKey, hash in pairs(previous) do
        if not assigned[jrsKey] and (WheelState.appliedCounts[jrsKey] or 0) > 0 then
            assigned[jrsKey] = hash
        end
    end
    WheelState.resolvedNative = assigned
    return previous
end

-- Reverse index (native hash -> owned jrs keys), rebuilt from what the player owns.
-- Several jrs items can share one native ("moonshine" and "consumable_moonshine"), so the
-- lookup below resolves to whichever synonym is actually in the bag.
local function buildNativeIndex()
    WheelState.nativeHashToJrs = {}
    for jrsKey, count in pairs(WheelState.desiredCounts) do
        if (tonumber(count) or 0) > 0 then
            local hash = resolveNativeHash(jrsKey)
            if hash then
                WheelState.nativeHashToJrs[hash] = WheelState.nativeHashToJrs[hash] or {}
                table.insert(WheelState.nativeHashToJrs[hash], jrsKey)
            end
        end
    end
end

local function ResolveJrsItemForNativeHash(itemHash)
    local candidates = WheelState.nativeHashToJrs[itemHash]
    if not candidates then
        return nil
    end
    for i = 1, #candidates do
        local jrsItem = candidates[i]
        if (WheelState.appliedCounts[jrsItem] or 0) > 0 then
            return jrsItem
        end
    end
    return candidates[1]
end

-- UI-side state only: safe to reset any time without touching the native items that are mirrored.
local function resetWheelUiState()
    WheelHook.isOpen = false
    WheelHook.currentWheel = 0
    WheelHook.selectedItem = 0
    WheelHook.lastSelectedItem = 0
    WheelHook.currentUsableItem = 0
    WheelHook.currentUsableJrsItem = nil
    WheelHook.sawHeld = false
    WheelHook.onMountOpened = false
    WheelHook.forceWeaponsOnOpen = false
    WheelHook.switchedToWeapons = false
    WheelHook.weaponTransitionRequested = false
end

-- Full reset: only valid right after the native items were removed (start/stop).
local function resetWheelMirrorState()
    WheelState.desiredCounts = {}
    WheelState.appliedCounts = {}
    WheelState.extraEntries = {}
    WheelState.signatures = {}
    WheelState.resolvedNative = {}
    WheelState.nativeHashToJrs = {}
    WheelState.retries = {}
    resetWheelUiState()
end

function NewGuid()
    local struct = DataView.ArrayBuffer(8 * 4)
    struct:SetInt32(0, 0)
    struct:SetInt32(8, 0)
    struct:SetInt32(16, 0)
    struct:SetInt32(24, 0)
    return struct
end

local function GuidToString(guid)
    if not guid then
        return 'nil-guid'
    end
    return string.format(
        '[%s %s %s %s]',
        toHex(guid:GetInt32(0) or 0),
        toHex(guid:GetInt32(8) or 0),
        toHex(guid:GetInt32(16) or 0),
        toHex(guid:GetInt32(24) or 0)
    )
end

function NewSlotInfo()
    local struct = DataView.ArrayBuffer(8 * 8)
    local guid = NewGuid()
    local function syncGuid()
        struct:SetInt32(0, guid:GetInt32(0))
        struct:SetInt32(8, guid:GetInt32(8))
        struct:SetInt32(16, guid:GetInt32(16))
        struct:SetInt32(24, guid:GetInt32(24))
    end
    syncGuid()
    struct:SetInt32(32, 0)
    struct:SetInt32(40, 0)
    struct:SetInt32(48, 0)
    struct:SetInt32(56, 0)
    function struct:GetGuidStruct()
        return guid
    end
    function struct:GetGuidBuffer()
        return guid:Buffer()
    end
    function struct:SetGuid(newGuid)
        guid:SetInt32(0, newGuid:GetInt32(0) or 0)
        guid:SetInt32(8, newGuid:GetInt32(8) or 0)
        guid:SetInt32(16, newGuid:GetInt32(16) or 0)
        guid:SetInt32(24, newGuid:GetInt32(24) or 0)
        syncGuid()
    end
    function struct:GetSlotId()
        return struct:GetInt32(56)
    end
    function struct:SetSlotId(slotId)
        struct:SetInt32(56, tonumber(slotId) or 0)
    end
    return struct
end

function NewItemInfo()
    local struct = DataView.ArrayBuffer(8 * 13)
    for i = 0, 96, 8 do
        struct:SetInt32(i, 0)
    end
    return struct
end

function GetPlayerInventoryItemGUID(item, guidBuffer, slotId)
    local outGuid = NewGuid()
    local result = Citizen.InvokeNative(
        0x886DFD3E185C8A89,
        1,
        guidBuffer,
        item,
        slotId,
        outGuid:Buffer(),
        Citizen.ResultAsInteger()
    )
    return outGuid, result
end

function GetPlayerInventoryGUID()
    local emptyGuid = NewGuid()
    local invGuid, result = GetPlayerInventoryItemGUID(`CHARACTER`, emptyGuid:Buffer(), `SLOTID_NONE`)
    return invGuid, result
end

function GetItemGroup(item)
    local info = NewItemInfo()
    if ItemdatabaseIsKeyValid and not ItemdatabaseIsKeyValid(item, 0) then
        return 0, info
    end
    local ok = Citizen.InvokeNative(0xFE90ABBCBFDC13B2, item, info:Buffer())
    if not ok then
        return 0, info
    end
    local group = info:GetInt32(16) or 0
    return group, info
end

function GetDefaultItemSlotInfo(item, context)
    return Citizen.InvokeNative(0x6452B1D357D81742, item, context)
end

function FitsSlot(item, slotId)
    return Citizen.InvokeNative(0x780C5B9AE2819807, item, slotId)
end

function ResolveItemSlotInfo(item)
    local slotInfo = NewSlotInfo()
    local playerInvGuid = select(1, GetPlayerInventoryGUID())
    slotInfo:SetGuid(playerInvGuid)
    slotInfo:SetSlotId(`SLOTID_SATCHEL`)
    local group = GetItemGroup(item)
    if group == `CLOTHING` then
        if FitsSlot(item, `SLOTID_WARDROBE`) then
            local wardrobeGuid = select(1, GetPlayerInventoryItemGUID(`WARDROBE`, slotInfo:GetGuidBuffer(), `SLOTID_WARDROBE`))
            slotInfo:SetGuid(wardrobeGuid)
            slotInfo:SetSlotId(GetDefaultItemSlotInfo(item, `WARDROBE`))
        else
            slotInfo:SetSlotId(GetDefaultItemSlotInfo(item, `SLOTID_WARDROBE`))
        end
    elseif group == `WEAPON` then
        if FitsSlot(item, `SLOTID_WEAPON_0`) then
            slotInfo:SetSlotId(`SLOTID_WEAPON_0`)
        elseif FitsSlot(item, `SLOTID_WEAPON_1`) then
            slotInfo:SetSlotId(`SLOTID_WEAPON_1`)
        else
            slotInfo:SetSlotId(GetDefaultItemSlotInfo(item, `CHARACTER`))
        end
    elseif group == `HORSE` then
        slotInfo:SetSlotId(`SLOTID_ACTIVE_HORSE`)
    elseif group == `UPGRADE` then
        if FitsSlot(item, `SLOTID_UPGRADE`) then
            slotInfo:SetSlotId(`SLOTID_UPGRADE`)
        else
            slotInfo:SetSlotId(GetDefaultItemSlotInfo(item, `CHARACTER`))
        end
    else
        if FitsSlot(item, `SLOTID_SATCHEL`) then
            slotInfo:SetSlotId(`SLOTID_SATCHEL`)
        elseif FitsSlot(item, `SLOTID_WARDROBE`) then
            slotInfo:SetSlotId(`SLOTID_WARDROBE`)
        else
            slotInfo:SetSlotId(GetDefaultItemSlotInfo(item, `CHARACTER`))
        end
    end
    return slotInfo, group
end

function GetExistingItemGuid(item)
    local slotInfo, group = ResolveItemSlotInfo(item)
    local existingGuid, guidResult = GetPlayerInventoryItemGUID(item, slotInfo:GetGuidBuffer(), slotInfo:GetSlotId())
    return slotInfo, existingGuid, guidResult, group
end

function AddItemWithGUID(item, newItemGuid, slotInfo, quantity, addReason)
    local inventoryGuidValid = Citizen.InvokeNative(0xB881CA836CC4B6D4, slotInfo:GetGuidBuffer())
    if not inventoryGuidValid then
        return false
    end
    return Citizen.InvokeNative(
        0xCB5D11F9508A928D,
        1,
        newItemGuid:Buffer(),
        slotInfo:GetGuidBuffer(),
        item,
        slotInfo:GetSlotId(),
        quantity,
        addReason
    )
end

function AddItemToInventory(item, quantity)
    local slotInfo = ResolveItemSlotInfo(item)
    local newItemGuid = NewGuid()
    return AddItemWithGUID(item, newItemGuid, slotInfo, quantity, `ADD_REASON_DEFAULT`)
end

function RemoveItemWithGuid(existingGuid, quantity, removeReason)
    return Citizen.InvokeNative(
        0x3E4E811480B3AE79,
        1,
        existingGuid:Buffer(),
        quantity or 1,
        removeReason or `REMOVE_REASON_DEFAULT`
    )
end

function RemoveItemByName(item, quantity)
    local _, existingGuid, guidResult = GetExistingItemGuid(item)
    if guidResult ~= 1 then
        return false
    end
    local guidValid = Citizen.InvokeNative(0xB881CA836CC4B6D4, existingGuid:Buffer())
    if not guidValid then
        return false
    end
    return RemoveItemWithGuid(existingGuid, quantity, `REMOVE_REASON_DEFAULT`)
end

-- Every native this script could have mirrored (wanted names, fallbacks, auto natives).
local function allManagedNativeHashes()
    local seen, list = {}, {}
    local function add(name)
        if name and name ~= '' then
            local hash = safeHash(name)
            if not seen[hash] then
                seen[hash] = true
                list[#list + 1] = hash
            end
        end
    end
    for _, data in pairs(Config.InputWheel.WheelItems or {}) do
        add(data.nativeName)
        for i = 1, #(data.fallback or {}) do add(data.fallback[i]) end
    end
    local fallbacks = Config.InputWheel.FallbackNatives or {}
    for _, group in pairs(fallbacks) do
        for i = 1, #group do add(group[i]) end
    end
    for _, native in pairs((Config.InputWheel.AutoNative or {}).Categories or {}) do add(native) end
    return list
end

local function clearManagedWheelItems()
    local hashes = allManagedNativeHashes()
    for i = 1, #hashes do
        local removed = 0
        while removed < 250 do
            if not RemoveItemByName(hashes[i], 1) then
                break
            end
            removed = removed + 1
        end
    end
end

-- Adds/removes `qty` units of a native item ONE AT A TIME. A single call with the full quantity
-- creates an item the game's wheel does not list, while unit-by-unit adds (the original
-- behaviour) show up correctly. Returns units done.
local function addNativeUnits(hash, qty)
    local done = 0
    for _ = 1, qty do
        local ok, res = pcall(AddItemToInventory, hash, 1)
        if not (ok and res) then
            break
        end
        done = done + 1
    end
    return done
end

local function removeNativeUnits(hash, qty)
    local done = 0
    for _ = 1, qty do
        local ok, res = pcall(RemoveItemByName, hash, 1)
        if not (ok and res) then
            break
        end
        done = done + 1
    end
    return done
end

local MAX_REPAIR_ATTEMPTS = 3

-- Brings the native inventory in line with desiredCounts. appliedCounts only ever records
-- units the game actually accepted, so a failed add is retried by the repair loop instead
-- of being remembered as done (which used to leave items missing from the wheel for good).
local function reconcileWheel()
    local keys = {}
    for jrsKey in pairs(WheelState.desiredCounts) do keys[jrsKey] = true end
    for jrsKey in pairs(WheelState.appliedCounts) do keys[jrsKey] = true end

    local pending = false
    for jrsKey in pairs(keys) do
        local desired = tonumber(WheelState.desiredCounts[jrsKey] or 0) or 0
        local applied = tonumber(WheelState.appliedCounts[jrsKey] or 0) or 0
        local diff = desired - applied
        if diff ~= 0 then
            local hash = resolveNativeHash(jrsKey)
            if hash then
                if diff > 0 then
                    applied = applied + addNativeUnits(hash, diff)
                else
                    applied = applied - removeNativeUnits(hash, -diff)
                end
            else
                -- no usable native at all: nothing to mirror, do not retry forever
                applied = desired
            end
            if applied < 0 then applied = 0 end
            WheelState.appliedCounts[jrsKey] = applied
            if applied ~= desired then
                WheelState.retries[jrsKey] = (WheelState.retries[jrsKey] or 0) + 1
                if WheelState.retries[jrsKey] < MAX_REPAIR_ATTEMPTS then
                    pending = true
                else
                    -- give up until the next snapshot (e.g. native stack cap reached)
                    WheelState.appliedCounts[jrsKey] = desired
                end
            else
                WheelState.retries[jrsKey] = nil
            end
        end
        if (WheelState.appliedCounts[jrsKey] or 0) <= 0 and desired <= 0 then
            WheelState.appliedCounts[jrsKey] = nil
        end
    end
    return pending
end

local function ApplyWheelSnapshot(counts, extra, sigs)
    WheelState.desiredCounts = type(counts) == 'table' and counts or {}
    WheelState.extraEntries = type(extra) == 'table' and extra or {}
    WheelState.signatures = type(sigs) == 'table' and sigs or {}
    WheelState.retries = {}
    local previous = assignNatives()
    -- an item whose native changed (another item took its entry) moves: drop the old native's units
    for jrsKey, oldHash in pairs(previous) do
        local newHash = WheelState.resolvedNative[jrsKey]
        local applied = tonumber(WheelState.appliedCounts[jrsKey] or 0) or 0
        if newHash and newHash ~= oldHash and applied > 0 then
            removeNativeUnits(oldHash, applied)
            WheelState.appliedCounts[jrsKey] = 0
        end
    end
    buildNativeIndex()
    reconcileWheel()
end

-- Re-adds native items the game lost (death/respawn/ped change wipe the native satchel while
-- appliedCounts still says they are there).
local function verifyWheelItems()
    local repaired = false
    for jrsKey, applied in pairs(WheelState.appliedCounts) do
        if (tonumber(applied) or 0) > 0 then
            local hash = resolveNativeHash(jrsKey)
            if hash then
                local ok, _, _, guidResult = pcall(GetExistingItemGuid, hash)
                if ok and guidResult ~= 1 then
                    WheelState.appliedCounts[jrsKey] = 0
                    WheelState.retries[jrsKey] = nil
                    repaired = true
                end
            end
        end
    end
    if repaired or next(WheelState.retries) ~= nil then
        buildNativeIndex()
        reconcileWheel()
    end
end

local function UpdateCurrentUsableWheelItem(itemHash)
    WheelHook.currentUsableItem = 0
    WheelHook.currentUsableJrsItem = nil
    if not itemHash or itemHash == 0 then
        return
    end
    local jrsItem = ResolveJrsItemForNativeHash(itemHash)
    if not jrsItem then
        return
    end
    if ItemdatabaseIsKeyValid and not ItemdatabaseIsKeyValid(itemHash, 0) then
        return
    end
    local _, _, guidResult = GetExistingItemGuid(itemHash)
    if guidResult == 1 then
        WheelHook.currentUsableItem = itemHash
        WheelHook.currentUsableJrsItem = jrsItem
    end
end

local function HandleQuickSelectMessages()
    while EventsUiIsPending(`HUD_QUICK_SELECT`) do
        local msg = DataView.ArrayBuffer(8 * 4)
        msg:SetInt32(0, 0)
        msg:SetInt32(8, 0)
        msg:SetInt32(16, 0)
        msg:SetInt32(24, 0)
        local ok = Citizen.InvokeNative(0xE24E957294241444, `hud_quick_select`, msg:Buffer())
        if ok ~= 0 then
            local f0 = msg:GetInt32(0) or 0
            local f1 = msg:GetInt32(8) or 0
            local f2 = msg:GetInt32(16) or 0
            if f0 == `ITEM_FOCUSED` then
                if f1 == 1 and f2 == 813560150 then
                    WheelHook.currentWheel = 0
                elseif f1 == 2 and f2 == -414255251 then
                    WheelHook.currentWheel = 1
                elseif f1 == 3 and f2 == -1472057397 then
                    WheelHook.currentWheel = 2
                elseif f1 >= 1 and f1 <= 3 then
                    -- Tab ids that differ from the known signatures (e.g. when the wheel opens mounted).
                    WheelHook.currentWheel = f1 - 1
                end
            end
        end
    end
end

local function prettifyItemName(jrsItemName)
    local cfg = Config.InputWheel.WheelItems and Config.InputWheel.WheelItems[jrsItemName]
    if cfg and cfg.notifyText and cfg.notifyText ~= '' then
        return tostring(cfg.notifyText)
    end
    local text = tostring(jrsItemName or _U('item_used'))
    text = text:gsub('^%s+', ''):gsub('%s+$', '')
    text = text:gsub('_', ' ')
    text = text:upper()
    return text
end

local function showUsedItemNotification(jrsItemName, amount)
    local notifyCfg = Config.InputWheel.Notify or {}
    if notifyCfg.Enabled == false then
        return
    end
    local cfg = Config.InputWheel.WheelItems and Config.InputWheel.WheelItems[jrsItemName]
    local title = notifyCfg.Title or _U('used')
    local icon = notifyCfg.Icon or 'inventory_items'
    local color = notifyCfg.Color or 'COLOR_WHITE'
    local duration = tonumber(notifyCfg.Duration or 5000) or 5000
    local nativeNameForNotify = 'lock'
    if cfg and cfg.nativeName and cfg.nativeName ~= '' then
        nativeNameForNotify = tostring(cfg.nativeName)
    end
    local prettyName = prettifyItemName(jrsItemName)
    TriggerEvent(
        notifyCfg.Event or 'jrs_core:sendAdvancedRightNotification',
        title .. ' ' .. '~o~' .. prettyName,
        icon,
        nativeNameForNotify,
        color,
        duration
    )
end

local wheelReleaseStartedAt = 0

local function RestoreCameraAndControls()
    pcall(SetPlayerControl, PlayerId(), true, 0)
    local controls = {
        0xA987235F, -- INPUT_LOOK_LR (Mouse X)
        0xD2047988, -- INPUT_LOOK_UD (Mouse Y)
        0x8AAA0AD4, -- INPUT_SPRINT
        0xD9D0E1C0, -- INPUT_JUMP
    }
    for i = 1, #controls do
        local c = controls[i]
        pcall(EnableControlAction, 0, c, true)
        pcall(EnableControlAction, 1, c, true)
        pcall(EnableControlAction, 2, c, true)
    end
end

local function ForceUnstickWheelAndMouse()
    pcall(function()
        Citizen.InvokeNative(0x2FF10C9C3F92277E, GetHashKey("hud_quick_select"))
        Citizen.InvokeNative(0x2FF10C9C3F92277E, GetHashKey("ability_cards"))
        Citizen.InvokeNative(0x2FF10C9C3F92277E, GetHashKey("hud_quick_select_abilities"))
        Citizen.InvokeNative(0x2FF10C9C3F92277E, GetHashKey("ability_card_indicator"))
    end)
    resetWheelUiState()
    wheelReleaseStartedAt = 0
    RestoreCameraAndControls()
end

local function HandleWheelHook()
    if not WheelHook.enabled then
        return
    end

    local wheelHeld = IsControlPressed(0, INPUT_OPEN_WHEEL_MENU)
        or IsDisabledControlPressed(0, INPUT_OPEN_WHEEL_MENU)
        or IsControlPressed(2, INPUT_OPEN_WHEEL_MENU)
        or IsDisabledControlPressed(2, INPUT_OPEN_WHEEL_MENU)

    local running = IsUiappRunning("hud_quick_select")

    -- Disable ALL spacebar and ability card shortcut controls on groups 0, 1, and 2
    -- whenever TAB is held or the wheel UI is active so pressing Space can NEVER
    -- trigger ability cards, desync the wheel, or lock the mouse camera.
    if running or wheelHeld or WheelHook.isOpen then
        local blockedControls = {
            0xD9D0E1C0, -- INPUT_JUMP (Physical Spacebar key)
            0x9CC7A1A4, -- INPUT_QUICK_SHORTCUT_ABILITIES_MENU (Wheel spacebar shortcut)
            0xCEE12B50, -- INPUT_QUICK_SHORTCUT_SECONDARY
            0x6319DB71, -- INPUT_CURSOR_ACCEPT_PROMPT
        }
        for i = 1, #blockedControls do
            local ctrl = blockedControls[i]
            Citizen.InvokeNative(NATIVE_DISABLE_CONTROL_ACTION, 0, ctrl, true)
            Citizen.InvokeNative(NATIVE_DISABLE_CONTROL_ACTION, 1, ctrl, true)
            Citizen.InvokeNative(NATIVE_DISABLE_CONTROL_ACTION, 2, ctrl, true)
        end
    end

    -- Make sure the native satchel still holds the mirrored items the moment the wheel key goes down
    -- (before the game builds the wheel), not only on the periodic check.
    if wheelHeld and not WheelHook.wheelKeyWasDown and not running then
        pcall(verifyWheelItems)
    end
    WheelHook.wheelKeyWasDown = wheelHeld

    if running and wheelHeld then
        WheelHook.sawHeld = true
    end

    -- Watchdog: Detect stuck wheel if TAB was released but UI app did not close cleanly.
    -- It only arms once the key was actually seen held for this wheel: if the key state cannot be
    -- read while the wheel is open, "not held" would be a false alarm and the watchdog would kill a
    -- healthy wheel a few frames after it opened.
    if running and not wheelHeld and WheelHook.isOpen and WheelHook.sawHeld then
        if wheelReleaseStartedAt == 0 then
            wheelReleaseStartedAt = GetGameTimer()
        elseif (GetGameTimer() - wheelReleaseStartedAt) > 400 then
            pcall(function()
                Citizen.InvokeNative(0x2FF10C9C3F92277E, GetHashKey("hud_quick_select"))
                Citizen.InvokeNative(0x2FF10C9C3F92277E, GetHashKey("ability_cards"))
                Citizen.InvokeNative(0x2FF10C9C3F92277E, GetHashKey("hud_quick_select_abilities"))
            end)
            running = false
            wheelReleaseStartedAt = 0
        end
    else
        wheelReleaseStartedAt = 0
    end

    if running then
        if not WheelHook.isOpen then
            WheelHook.isOpen = true
            local ped = PlayerPedId()
            local onMount = (ped ~= 0 and (IsPedOnMount(ped) or IsPedInAnyVehicle(ped, false)))
            WheelHook.onMountOpened = onMount
            -- The native wheel remembers its last tab.  After opening it on a
            -- horse, that can be the horse tab even after the player dismounts.
            -- Arm the short initial correction for every open, not just opens
            -- that start while mounted, so TAB always begins on Weapons.
            WheelHook.forceWeaponsOnOpen = Config.InputWheel.MountForceWeaponsTab ~= false
            WheelHook.switchedToWeapons = false
            WheelHook.currentWheel = -1 -- unknown until the engine reports the focused tab
            WheelHook.weaponTransitionRequested = false
            WheelHook.weaponTransitionAttempts = 0
            WheelHook.tabTaps = 0
            WheelHook.nextTransitionAt = 0
            WheelHook.openedAt = GetGameTimer()
        end
        HandleQuickSelectMessages()

        -- The native wheel remembers the horse/items tab (also when opened mounted
        -- or next to a horse).  Prefer the wheel's own WEAPON_WHEEL transition, a UI
        -- state change; the R tap below is only a bounded last resort.
        -- The focus event is not always reported for the tab the wheel opens on
        -- (notably the horse tab), so do not wait for it: request the transition
        -- shortly after opening and retry a few times until Weapons is focused.
        if WheelHook.forceWeaponsOnOpen and not WheelHook.switchedToWeapons then
            local now = GetGameTimer()
            WheelHook.openedAt = WheelHook.openedAt or now
            if WheelHook.currentWheel == 0 and WheelHook.weaponTransitionAttempts > 0 then
                WheelHook.switchedToWeapons = true
            elseif WheelHook.weaponTransitionAttempts >= 6 then
                -- The native transition did not land.  Last resort, only when the
                -- wheel positively reports Items/Horse: tap the wheel's own tab key
                -- (R) so the wheel cycles to the next tab, at most 3 taps.
                local cw = WheelHook.currentWheel
                if (cw == 1 or cw == 2) and WheelHook.tabTaps < 3 and now >= WheelHook.nextTransitionAt then
                    WheelHook.tabTaps = WheelHook.tabTaps + 1
                    WheelHook.nextTransitionAt = now + 300
                    pcall(function()
                        Citizen.InvokeNative(0xE8A25867FBA3B05E, 0, 0xE30CD707, 1.0) -- _SET_CONTROL_VALUE_NEXT_FRAME(INPUT_RELOAD)
                    end)
                elseif cw == 0 or WheelHook.tabTaps >= 3 then
                    WheelHook.switchedToWeapons = true
                elseif cw == -1 and (now - WheelHook.openedAt) > 2500 then
                    WheelHook.switchedToWeapons = true
                end
            elseif (now - WheelHook.openedAt) > 120 and now >= WheelHook.nextTransitionAt then
                WheelHook.weaponTransitionAttempts = WheelHook.weaponTransitionAttempts + 1
                WheelHook.nextTransitionAt = now + 250
                -- Never fall back to fake input; if the native is unavailable the
                -- wheel keeps its normal behaviour.
                pcall(function()
                    Citizen.InvokeNative(0x7689CD255655BFD7, `hud_quick_select`, `WEAPON_WHEEL`)
                end)
            end
        end

        local selected = Citizen.InvokeNative(0x9C409BBC492CB5B1, Citizen.ResultAsInteger())
        if selected ~= WheelHook.lastSelectedItem then
            WheelHook.lastSelectedItem = selected or 0
            WheelHook.selectedItem = selected or 0
            if WheelHook.currentWheel == 1 or WheelHook.currentWheel == 2 then
                UpdateCurrentUsableWheelItem(selected or 0)
            end
        end
        return
    end

    if WheelHook.isOpen then
        local wheelBeforeClose = WheelHook.currentWheel
        local usableNative = WheelHook.currentUsableItem
        local usableJrs = WheelHook.currentUsableJrsItem
        local now = GetGameTimer()
        resetWheelUiState()

        -- Immediately restore player and mouse camera controls
        RestoreCameraAndControls()

        if (wheelBeforeClose == 1 or wheelBeforeClose == 2) and usableNative and usableNative ~= 0 and usableJrs then
            if now >= (WheelHook.lastUseAt + WheelHook.useCooldownMs) then
                WheelHook.lastUseAt = now
                TriggerServerEvent('jrs_core:wheel:useFromWheel', usableJrs)
            end
        end
    end
end

if Config.InputWheel.Enabled then
    CreateThread(function()
        clearManagedWheelItems()
        resetWheelMirrorState()
        Wait((Config.InputWheel.Sync and Config.InputWheel.Sync.RequestOnClientStartDelayMs) or 3000)
        TriggerServerEvent('jrs_core:wheel:requestSync')
    end)

    CreateThread(function()
        while true do
            Wait(0)
            HandleWheelHook()
            -- Emergency ESC unstick if wheel somehow flagged open without running app
            if WheelHook.isOpen and IsControlJustPressed(0, 0x4A903C11) then
                ForceUnstickWheelAndMouse()
            end
        end
    end)

    RegisterCommand('fixwheel', function()
        ForceUnstickWheelAndMouse()
        TriggerEvent('jrsCore:notify', 'WHEEL', 'Input wheel & camera controls reset.', 'placeholder', 3000)
    end, false)

    RegisterCommand('fixmouse', function()
        ForceUnstickWheelAndMouse()
        TriggerEvent('jrsCore:notify', 'MOUSE', 'Camera & mouse controls unfrozen.', 'placeholder', 3000)
    end, false)

    AddEventHandler('onResourceStop', function(resourceName)
        if resourceName ~= GetCurrentResourceName() then
            return
        end
        -- A restart while the native wheel is open must never leave the
        -- player's camera or movement controls captured by that UI.
        ForceUnstickWheelAndMouse()
        clearManagedWheelItems()
        resetWheelMirrorState()
    end)

    RegisterNetEvent('jrs_core:wheel:applySnapshot', function(counts, extra, sigs)
        ApplyWheelSnapshot(counts, extra, sigs)
    end)

    -- Periodic repair: retries adds the game rejected and restores items the game dropped.
    CreateThread(function()
        Wait(8000)
        while true do
            Wait(6000)
            if not WheelHook.isOpen and next(WheelState.appliedCounts) ~= nil then
                local ped = PlayerPedId()
                if ped and ped ~= 0 and DoesEntityExist(ped) and not IsEntityDead(ped) then
                    pcall(verifyWheelItems)
                end
            end
        end
    end)

    -- /wheeldiag: lists every owned wheel item with the native it maps to and whether the game
    -- accepted it, so a missing entry can be traced to a rejected native name.
    RegisterCommand('wheeldiag', function()
        local rows, bad = 0, 0
        print('^3[jrs_core WHEEL]^7 ---- diag ----')
        for jrsKey, desired in pairs(WheelState.desiredCounts) do
            local entry = getWheelEntry(jrsKey)
            local wanted = entry and entry.nativeName or '?'
            local hash = resolveNativeHash(jrsKey)
            local present = false
            if hash then
                local ok, _, _, guidResult = pcall(GetExistingItemGuid, hash)
                present = ok and guidResult == 1
            end
            rows = rows + 1
            if not present then bad = bad + 1 end
            print(('  %-34s x%-4s [%-3s] wanted=%-42s mirrored=%s applied=%s present=%s'):format(
                tostring(jrsKey), tostring(desired), tostring(WheelState.signatures[jrsKey] or '?'), tostring(wanted),
                hash and (safeHash(wanted) == hash and 'yes' or 'SUBSTITUTED') or 'NONE',
                tostring(WheelState.appliedCounts[jrsKey] or 0), tostring(present)))
        end
        print(('^3[jrs_core WHEEL]^7 %d wheel item(s), %d not present in the native satchel'):format(rows, bad))
        TriggerEvent('jrsCore:notify', 'WHEEL', ('%d items, %d missing - see F8 console'):format(rows, bad), 'placeholder', 4000)
    end, false)

    RegisterNetEvent('jrs_core:wheel:forceResync', function()
        TriggerServerEvent('jrs_core:wheel:requestSync')
    end)

    RegisterNetEvent('jrs_core:wheel:showUsedNotification', function(jrsItemName, amount)
        showUsedItemNotification(jrsItemName, amount)
    end)

    RegisterCommand('jrs_wheel_additem', function(_, args)
        local itemName = itemNameOrDefault(1, args, 'CONSUMABLE_PEACHES_CAN')
        local qty = qtyOrDefault(2, args, 1)
        local itemHash = safeHash(itemName)
        local added = AddItemToInventory(itemHash, qty)
        TriggerEvent(
            'jrsCore:notify',
            added and 'COMMAND SUCCESS' or 'COMMAND FAILED',
            added and ('Added %s x %s to the native item wheel.'):format(qty, itemName)
                or ('Unable to add %s to the native item wheel.'):format(itemName),
            'placeholder',
            4000
        )
    end, true)

    RegisterCommand('jrs_wheel_removeitem', function(_, args)
        local itemName = itemNameOrDefault(1, args, 'CONSUMABLE_PEACHES_CAN')
        local qty = qtyOrDefault(2, args, 1)
        local itemHash = safeHash(itemName)
        local removed = RemoveItemByName(itemHash, qty)
        TriggerEvent(
            'jrsCore:notify',
            removed and 'COMMAND SUCCESS' or 'COMMAND FAILED',
            removed and ('Removed %s x %s from the native item wheel.'):format(qty, itemName)
                or ('Unable to remove %s from the native item wheel.'):format(itemName),
            'placeholder',
            4000
        )
    end, true)
end
end

-- Source section: client/waypoint3d.lua
do
if not Config.Waypoint3D.Enabled then return end

local waypoint = nil
local lastWaypointStatus = false
local isEnabled = true
local customDestination = nil
local GetWaypointCoords = GetWaypointCoords
local IsWaypointActive = IsWaypointActive
local GetEntityCoords = GetEntityCoords
local PlayerPedId = PlayerPedId
local GetScreenCoordFromWorldCoord = GetScreenCoordFromWorldCoord
local GetGroundZFor_3dCoord = GetGroundZFor_3dCoord
local floor = math.floor
local vector3 = vector3
local vector2 = vector2
local DrawSprite = DrawSprite
local SetTextScale = SetTextScale
local SetTextFontForCurrentCommand = SetTextFontForCurrentCommand
local SetTextColor = SetTextColor
local SetTextCentre = SetTextCentre
local SetTextDropshadow = SetTextDropshadow
local DisplayText = DisplayText
local CreateVarString = CreateVarString
local HasStreamedTextureDictLoaded = HasStreamedTextureDictLoaded
local RequestStreamedTextureDict = RequestStreamedTextureDict
local IsPauseMenuActive = IsPauseMenuActive

local cachedGroundZ = {}
local inactiveSince = nil
local WAYPOINT_CLEAR_DELAY = 4000

local function EnsureTextures()
    if not HasStreamedTextureDictLoaded("generic_textures") then
        RequestStreamedTextureDict("generic_textures", true)
    end
    if not HasStreamedTextureDictLoaded("BLIPS") then
        RequestStreamedTextureDict("BLIPS", true)
    end
end

local function GetCachedGroundZ(x, y)
    local key = string.format("%.1f_%.1f", x, y)
    if cachedGroundZ[key] and cachedGroundZ[key].found then
        return cachedGroundZ[key].z
    end

    local ground, z = GetGroundZFor_3dCoord(x, y, 1000.0, true)
    local heightOffset = (Config.Waypoint3D.display and Config.Waypoint3D.display.heightOffset) or 1.0

    if ground and z and z > -100.0 then
        local finalZ = z + heightOffset
        cachedGroundZ[key] = { found = true, z = finalZ }
        return finalZ
    else
        local playerPed = PlayerPedId()
        local pZ = playerPed and playerPed ~= 0 and GetEntityCoords(playerPed).z or 0.0
        return pZ + heightOffset
    end
end

local function DrawWaypointIndicator(x, y, distance, blipName, blipColor)
    EnsureTextures()
    local r, g, b = table.unpack(blipColor or Config.Waypoint3D.defaultBlip.color)
    DrawSprite("generic_textures", "default_pedshot", x, y, 0.02, 0.035, 0.0, 255, 255, 255, 200, 0)
    local w, h = table.unpack(Config.Waypoint3D.display.spriteSize)
    DrawSprite(
        "BLIPS", 
        blipName or Config.Waypoint3D.defaultBlip.sprite, 
        x, y, 
        w, h,
        0.0, r, g, b, 200, 0
    )
    local text = tostring(floor(distance)) .. "m"
    SetTextScale(Config.Waypoint3D.display.textScale, Config.Waypoint3D.display.textScale)
    SetTextFontForCurrentCommand(Config.Waypoint3D.display.textFont)
    SetTextColor(table.unpack(Config.Waypoint3D.display.textColor))
    SetTextCentre(true)
    SetTextDropshadow(1, 0, 0, 0, 255)
    DisplayText(CreateVarString(10, "LITERAL_STRING", text), x, y + Config.Waypoint3D.display.textOffset)
end

function SetCustomDestination(coords, blipName, blipColor)
    if not coords then return end
    customDestination = {
        coords = vector3(coords.x, coords.y, coords.z or GetCachedGroundZ(coords.x, coords.y)),
        blip = blipName,
        color = blipColor
    }
    return true
end

function RemoveCustomDestination()
    customDestination = nil
    return true
end

RegisterCommand(Config.Waypoint3D.commands.toggle, function()
    isEnabled = not isEnabled
    TriggerEvent(
        'jrsCore:notify',
        _U('system'),
        isEnabled and _U('waypoint_enabled') or _U('waypoint_disabled'),
        'placeholder',
        4000
    )
end, false)

Citizen.CreateThread(function()
    while true do
        if not customDestination then
            local isWaypointActive = IsWaypointActive()
            if isWaypointActive then
                local coords = GetWaypointCoords()
                if coords and coords.x and coords.y and (coords.x ~= 0.0 or coords.y ~= 0.0) then
                    if not waypoint or #(vector2(waypoint.x, waypoint.y) - vector2(coords.x, coords.y)) > 2.0 then
                        waypoint = vector3(coords.x, coords.y, GetCachedGroundZ(coords.x, coords.y))
                    end
                end
                inactiveSince = nil
            else
                -- IsWaypointActive can flicker false (map opening/closing, streaming, respawn);
                -- only drop the waypoint once it has stayed inactive for a while.
                if waypoint ~= nil then
                    local now = GetGameTimer()
                    inactiveSince = inactiveSince or now
                    if now - inactiveSince >= WAYPOINT_CLEAR_DELAY and not IsPauseMenuActive() then
                        waypoint = nil
                        cachedGroundZ = {}
                        inactiveSince = nil
                    end
                else
                    inactiveSince = nil
                end
            end
            lastWaypointStatus = isWaypointActive
        end
        Citizen.Wait(250)
    end
end)

Citizen.CreateThread(function()
    EnsureTextures()
    while true do
        local destination = customDestination and customDestination.coords or waypoint
        if isEnabled and destination then
            local ped = PlayerPedId()
            local playerCoords = GetEntityCoords(ped)
            local distance = #(playerCoords - destination)
            local minDistance = (Config.Waypoint3D.display and Config.Waypoint3D.display.minDistance) or 6.0

            if distance <= minDistance then
                -- Reached the destination: hide 3D indicator only, DO NOT turn off the player's map waypoint
                if customDestination then
                    customDestination = nil
                end
                Citizen.Wait(250)
            else
                if not IsPauseMenuActive() then
                    EnsureTextures()
                    local currentZ = GetCachedGroundZ(destination.x, destination.y)
                    local isVisible, screenX, screenY = GetScreenCoordFromWorldCoord(
                        destination.x, 
                        destination.y, 
                        currentZ
                    )
                    if isVisible then
                        if customDestination then
                            DrawWaypointIndicator(
                                screenX, screenY, distance, 
                                customDestination.blip, 
                                customDestination.color
                            )
                        else
                            DrawWaypointIndicator(screenX, screenY, distance)
                        end
                    end
                end
                Citizen.Wait(0)
            end
        else
            Citizen.Wait(250)
        end
    end
end)

exports('SetCustomDestination', SetCustomDestination)
exports('RemoveCustomDestination', RemoveCustomDestination)

RegisterNetEvent('jrs_core:waypoint3d:setDestination', function(coords, blipName, blipColor)
    SetCustomDestination(coords, blipName, blipColor)
end)

RegisterNetEvent('jrs_core:waypoint3d:removeDestination', function()
    RemoveCustomDestination()
end)

RegisterNetEvent('3d_waypoint:setWaypoint', function(coords, blipName, blipColor)
    SetCustomDestination(coords, blipName, blipColor)
end)
end

-- Source section: client/traffic.lua
do
-- Legacy static HUMAN / VEHICLE density controller.
-- Config.Performance owns human/wagon density while enabled. Animals are always
-- separate and are controlled only by client/animals.lua + config/animals.lua.
Citizen.CreateThread(function()
    while true do
        local adaptiveEnabled = Config.Performance and Config.Performance.Enabled == true

        if not adaptiveEnabled and Config.Traffic and Config.Traffic.enabled then
            local ped = tonumber(Config.Traffic.pedFrequency) or 0.05
            local traffic = tonumber(Config.Traffic.trafficFrequency) or 0.0

            -- Human-specific multipliers only. Do not apply generic PED density
            -- here because that can also suppress wildlife used by hunting.
            Citizen.InvokeNative(0xBA0980B5C0A11924, ped)
            Citizen.InvokeNative(0x28CB6391ACEDD9DB, ped)

            Citizen.InvokeNative(0xFEDFA97638D61D4A, traffic)
            Citizen.InvokeNative(0x1F91D44490E1EA0C, traffic)
            Citizen.InvokeNative(0x606374EBFC27B133, traffic)
            Citizen.Wait(0)
        else
            Citizen.Wait(1000)
        end
    end
end)
end

-- Source section: client/animals.lua
do
-- jrs_core independent wildlife population & ambient spawner controller.
-- Ensures wild animals spawn reliably and consistently across all biomes in RedM OneSync.

local AMBIENT_ANIMAL_DENSITY = 0xC0258742B034DFAF
local SCENARIO_ANIMAL_DENSITY = 0xDB48E99F8E064E56
local AMBIENT_PED_RANGE = 0x0B919E1FB47CC4E0

local function clampDensity(value, fallback)
    value = tonumber(value) or fallback or 1.0
    if value < 0.0 then return 0.0 end
    if value > 5.0 then return 5.0 end
    return value
end

-- Safezone Wildlife Suppression:
-- Any jrs_safezone safezone (cities, towns, camps, RP zones, house zones)
-- completely suppresses wildlife and predators.
local inCityZone = false
local inAnySafeZone = false

Citizen.CreateThread(function()
    while true do
        local inCity = false
        local inSafe = false
        if LocalPlayer and LocalPlayer.state then
            if LocalPlayer.state.safezoneIsCity ~= nil then
                inCity = LocalPlayer.state.safezoneIsCity == true
            end
            if LocalPlayer.state.inSafeZone ~= nil then
                inSafe = LocalPlayer.state.inSafeZone == true
            end
        end
        if GetResourceState('jrs_safezone') == 'started' then
            if not inSafe then
                local ok, active = pcall(function() return exports['jrs_safezone']:IsSafeZoneActive() end)
                if ok and active then inSafe = true end
            end
            if not inCity then
                local ok, zone = pcall(function() return exports['jrs_safezone']:GetCurrentSafeZone() end)
                if ok and type(zone) == 'table' and zone.isCity == true then inCity = true end
            end
            if not inSafe then
                local ped = PlayerPedId()
                if ped ~= 0 and DoesEntityExist(ped) then
                    local pCoords = GetEntityCoords(ped)
                    local ok, near = pcall(function() return exports['jrs_safezone']:IsNearAnySafeZone(pCoords, 15.0) end)
                    if ok and near then inSafe = true end
                end
            end
        end
        inCityZone = inCity
        inAnySafeZone = inSafe
        Citizen.Wait(800)
    end
end)

-- Native per-frame density & range multiplier thread
Citizen.CreateThread(function()
    while true do
        local cfg = Config.Animals
        if cfg and cfg.enabled == true then
            if inCityZone or inAnySafeZone then
                local density = clampDensity(cfg.cityFrequency, 0.0)
                Citizen.InvokeNative(AMBIENT_ANIMAL_DENSITY, density)
                Citizen.InvokeNative(SCENARIO_ANIMAL_DENSITY, density)
            else
                local ambDensity = clampDensity(cfg.ambientFrequency, 1.0)
                local scenDensity = clampDensity(cfg.scenarioFrequency, 1.0)
                local rangeMult = clampDensity(cfg.pedRangeMultiplier, 1.0)
                Citizen.InvokeNative(AMBIENT_ANIMAL_DENSITY, ambDensity)
                Citizen.InvokeNative(SCENARIO_ANIMAL_DENSITY, scenDensity)
                Citizen.InvokeNative(AMBIENT_PED_RANGE, rangeMult)
            end
            Citizen.Wait(0)
        else
            Citizen.Wait(1000)
        end
    end
end)

--------------------------------------------------------------------------------
-- AMBIENT WILDLIFE SPAWNER
--------------------------------------------------------------------------------

local trackedSpawnedAnimals = {}

-- GET_MAP_ZONE_AT_COORDS zone types: 10 = district, 0 = state. The old code
-- asked for type 0 (state) but looked the answer up in a district table, so
-- almost nothing matched and every spot fell through to a coordinate guess
-- that put the Heartlands / Cumberland in 'plains' (a pool with no predators).
-- joaat() is case-insensitive, so spelling variants cost nothing.
local ZONE_BIOMES = {}
local function mapZones(biome, names)
    for _, name in ipairs(names) do ZONE_BIOMES[GetHashKey(name)] = biome end
end
mapZones('swamp', { 'BayouNwa', 'BluewaterMarsh' })
mapZones('lemoyne', { 'ScarlettMeadows', 'Lemoyne' })
mapZones('heartlands', { 'Heartlands', 'NewHanover' })
mapZones('cumberland', { 'Cumberland', 'CumberlandForest' })
mapZones('roanoke', { 'Roanoke', 'RoanokeRidge' })
mapZones('mountains', { 'GrizzliesEast', 'GrizzliesWest', 'Ambarino' })
mapZones('valley', { 'BigValley', 'TallTrees', 'WestElizabeth', 'UpperWestElizabeth' })
mapZones('greatplains', { 'GreatPlains', 'LowerWestElizabeth' })
mapZones('desert', { 'GaptoothRidge', 'ChollaSprings', 'RioBravo', 'HennigansStead', 'NewAustin' })

local function zoneAt(coords, zoneType)
    local ok, hash = pcall(Citizen.InvokeNative, 0x43AD8FC02B429D33, coords.x, coords.y, coords.z, zoneType, Citizen.ResultAsInteger())
    if ok and hash and hash ~= 0 then return ZONE_BIOMES[hash] end
    return nil
end

local function getBiomeCategory(coords)
    local biome = zoneAt(coords, 10) or zoneAt(coords, 0)
    if biome then return biome end

    -- Coordinate fallback laid out on the RDR2 map (x west->east, y south->north).
    local x, y = coords.x, coords.y
    if y < -2000.0 or (x < -2300.0 and y < -1400.0) then
        return 'desert'      -- New Austin
    elseif x >= 1800.0 and y > 500.0 then
        return 'forest'      -- Roanoke Ridge
    elseif y > 1100.0 then
        return 'mountains'   -- Grizzlies / Ambarino
    elseif x > 1800.0 and y < -500.0 then
        return 'swamp'       -- Bayou Nwa
    elseif x < -600.0 then
        return 'valley'      -- West Elizabeth
    elseif y < -700.0 then
        return 'lemoyne'     -- Scarlett Meadows
    end
    return 'heartlands'      -- Heartlands
end

-- Only land wildlife from the spawn pools counts toward the quota. Counting
-- every non-human ped let birds, fish, rats and parked horses fill the
-- "5 nearby" target, so the spawner almost never ran.
local wildlifeModels, predatorModels = nil, nil
local domesticModels = {
    [GetHashKey('a_c_pig_01')] = true,
    [GetHashKey('a_c_cow')] = true,
    [GetHashKey('a_c_bull_01')] = true,
    [GetHashKey('a_c_goat_01')] = true,
    [GetHashKey('a_c_sheep_01')] = true,
    [GetHashKey('a_c_chicken_01')] = true,
    [GetHashKey('a_c_rooster_01')] = true,
}
local function buildModelSets()
    wildlifeModels, predatorModels = {}, {}
    local cfg = Config.Animals or {}
    for _, pool in pairs(cfg.Pools or {}) do
        for _, name in ipairs(pool) do wildlifeModels[GetHashKey(name)] = true end
    end
    for _, pool in pairs(((cfg.Predators or {}).Pools) or {}) do
        for _, name in ipairs(pool) do
            local hash = GetHashKey(name)
            wildlifeModels[hash] = true
            predatorModels[hash] = true
        end
    end
end

local function isWildAnimal(ped)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return false end
    if IsPedAPlayer(ped) or IsPedHuman(ped) then return false end
    if IsEntityDead(ped) then return false end
    if not wildlifeModels then buildModelSets() end
    return wildlifeModels[GetEntityModel(ped)] == true
end

-- Game-population animals can bypass our spawner pools. Protect farm animals
-- (jrs_ranch replicated livestock, pets, guard dogs) and prevent deleting
-- domestic animals near ranches and settlements.
local function isProtectedFarmAnimal(ped)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return false end
    local ok, state = pcall(function() return Entity(ped).state end)
    if ok and state then
        if state.jrsFarmAnimalId ~= nil
            or state.jrsFarmId ~= nil
            or state.jrsRanchAnimal == true
            or state.jrsRanchGuardDog == true
            or state.jrsRanchGuardFarmId ~= nil
            or state.jrsRanchPredator == true
            or state.jrsTestRustling == true
        then
            return true
        end
    end
    if GetResourceState('jrs_ranch') == 'started' then
        local okP, isP = pcall(function() return exports['jrs_ranch']:IsRanchPredator(ped) end)
        if okP and isP then return true end
    end
    return false
end

-- Peds another resource owns (stable horses, pets, mission animals, mounts).
-- Their metaped outfit is set by that resource and must never be randomised.
local function isScriptOwnedAnimal(ped)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return false end
    local model = GetEntityModel(ped)
    if type(IsThisModelAHorse) == 'function' and IsThisModelAHorse(model) then return true end
    if IsEntityAMissionEntity(ped) then return true end
    if type(IsPedInGroup) == 'function' and IsPedInGroup(ped) then return true end
    if isProtectedFarmAnimal(ped) then return true end
    local ok, state = pcall(function() return Entity(ped).state end)
    if ok and state then
        if state.jrs_stable_horseID or state.petId or state.jrs_pet
            or state.jrsHuntingLegendaryMission == true
            or state.jrsHuntingLegendaryKey ~= nil
            or state.jrsMissionEntity == true
            or state.jrsProtected == true
        then
            return true
        end
    end
    return false
end

local function isModelNativeToBiome(modelHash, biome)
    local cfg = Config.Animals or {}
    for _, pools in ipairs({ cfg.Pools or {}, (cfg.Predators or {}).Pools or {} }) do
        for _, name in ipairs(pools[biome] or {}) do
            if GetHashKey(name) == modelHash then return true end
        end
    end
    return false
end

local function removeOutOfHabitatAnimal(ped)
    if not ped or ped == 0 or not DoesEntityExist(ped) or IsPedAPlayer(ped) or IsPedHuman(ped) then return end
    if not wildlifeModels then buildModelSets() end
    local model = GetEntityModel(ped)
    if type(IsThisModelAHorse) == 'function' and IsThisModelAHorse(model) then return end
    if isProtectedFarmAnimal(ped) or isScriptOwnedAnimal(ped) then return end
    -- Never delete a hunter's kill (a carcass being skinned/carried vanished mid-action) or a
    -- script/mission-owned animal such as a jrs_hunting legendary.
    if IsEntityDead(ped) then return end
    local okState, hState = pcall(function() return Entity(ped).state end)
    if okState and hState and (hState.jrsHuntingLegendaryMission == true or hState.jrsHuntingLegendaryKey ~= nil) then return end

    local coords = GetEntityCoords(ped)
    local isDomestic = domesticModels[model] == true

    -- Keep domestic animals (cows, sheep, pigs, chickens) on ranch land and near settlements;
    -- strays deep in the wilderness are still removed (wild pigs at Valentine).
    if isDomestic then
        if GetResourceState('jrs_ranch') == 'started' then
            local okRanch, nearRanch = pcall(function() return exports['jrs_ranch']:IsNearRanch(coords, 50.0) end)
            if not okRanch or nearRanch then return end
        end
        if GetResourceState('jrs_safezone') == 'started' then
            local okNear, near = pcall(function() return exports['jrs_safezone']:IsNearAnySafeZone(coords, 50.0) end)
            if okNear and near then return end
        end
    end

    local isKnownWildlife = wildlifeModels and wildlifeModels[model] == true
    if not isDomestic and (not isKnownWildlife or isModelNativeToBiome(model, getBiomeCategory(coords))) then return end

    SetEntityAsMissionEntity(ped, true, true)
    DeletePed(ped)
    if DoesEntityExist(ped) then DeleteEntity(ped) end
end

-- Returns (land wildlife count, predator count) within radius.
local function countNearbyAnimals(center, radius)
    local ok, pool = pcall(GetGamePool, 'CPed')
    if not ok or type(pool) ~= 'table' then return 0, 0 end

    local count, predators = 0, 0
    for i = 1, #pool do
        local ped = pool[i]
        if isWildAnimal(ped) and #(center - GetEntityCoords(ped)) <= radius then
            count = count + 1
            if predatorModels[GetEntityModel(ped)] then predators = predators + 1 end
        end
    end
    return count, predators
end

local function findGroundCoord(x, y, approxZ)
    pcall(RequestCollisionAtCoord, x, y, approxZ)

    if type(GetGroundZAndNormalFor_3dCoord) == 'function' then
        for _, offset in ipairs({ 15.0, 30.0, 5.0, 0.0, 50.0, -10.0, 80.0 }) do
            local ok, found, gz = pcall(GetGroundZAndNormalFor_3dCoord, x, y, approxZ + offset)
            if ok and found and tonumber(gz) and tonumber(gz) > -100.0 and tonumber(gz) < 2200.0 then
                return vector3(x, y, tonumber(gz)), true
            end
        end
    end

    if type(GetGroundZFor_3dCoord) == 'function' then
        for _, offset in ipairs({ 15.0, 30.0, 5.0, 0.0, 50.0, -10.0, 80.0 }) do
            local ok, found, gz = pcall(GetGroundZFor_3dCoord, x, y, approxZ + offset, false)
            if ok and found and tonumber(gz) and tonumber(gz) > -100.0 and tonumber(gz) < 2200.0 then
                return vector3(x, y, tonumber(gz)), true
            end
        end
    end

    return vector3(x, y, approxZ), false
end

local function isSubmergedInWater(x, y, z)
    local waterNative = type(GetWaterHeightNoWaves) == 'function' and GetWaterHeightNoWaves or GetWaterHeight
    if type(waterNative) == 'function' then
        local ok, wet, waterZ = pcall(waterNative, x, y, z + 2.0)
        if ok and wet and tonumber(waterZ) then
            if tonumber(waterZ) >= (z - 0.25) then
                return true
            end
        end
    end
    return false
end

local function loadModel(modelHash)
    if not IsModelValid(modelHash) then return false end
    RequestModel(modelHash)
    local deadline = GetGameTimer() + 3000
    while not HasModelLoaded(modelHash) and GetGameTimer() < deadline do
        Citizen.Wait(50)
        RequestModel(modelHash)
    end
    return HasModelLoaded(modelHash)
end

local function chooseAnimalModel(biome, predator)
    local pools
    if predator then
        pools = ((Config.Animals and Config.Animals.Predators) or {}).Pools or {}
    else
        pools = (Config.Animals and Config.Animals.Pools) or {}
    end
    local pool = pools[biome] or pools.default or { 'a_c_deer_01', 'a_c_coyote_01', 'a_c_rabbit_01' }
    if #pool == 0 then return GetHashKey('a_c_deer_01') end

    local modelName = pool[math.random(1, #pool)]
    return type(modelName) == 'string' and GetHashKey(modelName) or tonumber(modelName) or GetHashKey('a_c_deer_01')
end

-- Script-created animals carry no kill quality, so the game labels them
-- "Ruined" and offers no skinning. _SET_PED_QUALITY gives them a real pelt.
local SET_PED_QUALITY = 0xCE6B874286D640BB
function JRSAnimalsSetCarcassQuality(ped, quality)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return end
    quality = math.max(0, math.min(2, math.floor(tonumber(quality) or 1)))
    pcall(Citizen.InvokeNative, SET_PED_QUALITY, ped, quality)
end

local function spawnSingleAnimal(playerCoords, biome, minDist, maxDist, predator)

    local angle = math.random() * math.pi * 2.0
    local dist = minDist + (math.random() * (maxDist - minDist))
    local testX = playerCoords.x + math.cos(angle) * dist
    local testY = playerCoords.y + math.sin(angle) * dist

    local spawnCoords, foundGround = findGroundCoord(testX, testY, playerCoords.z)
    if not foundGround then return nil end

    -- Habitat is read where the animal appears (spawns are 45-115 m out and
    -- can cross a district border), so a Heartlands spot never gets a boar.
    biome = getBiomeCategory(spawnCoords) or biome
    local modelHash = chooseAnimalModel(biome, predator)
    if not modelHash then return nil end

    -- Safe zone check: do not spawn wild animals or predators inside or near ANY safe zone
    if GetResourceState('jrs_safezone') == 'started' then
        local inZone = false
        pcall(function()
            inZone = exports['jrs_safezone']:IsNearAnySafeZone(spawnCoords, 20.0)
        end)
        if not inZone then
            pcall(function()
                inZone = exports['jrs_safezone']:GetZoneAtCoords(spawnCoords) ~= nil
            end)
        end
        if inZone then return nil end
    end

    -- Water check: allow alligators in water, but keep land animals on dry ground
    local isAlligator = modelHash == GetHashKey('a_c_alligator_01') or modelHash == GetHashKey('a_c_alligator_03')
    if not isAlligator and isSubmergedInWater(spawnCoords.x, spawnCoords.y, spawnCoords.z) then
        return nil
    end

    if not loadModel(modelHash) then
        return nil
    end

    local heading = math.random() * 360.0
    local ped = CreatePed(modelHash, spawnCoords.x, spawnCoords.y, spawnCoords.z + 0.2, heading, true, true, true, true)
    SetModelAsNoLongerNeeded(modelHash)

    if ped and ped ~= 0 and DoesEntityExist(ped) then
        pcall(Citizen.InvokeNative, 0x283978A15512B2FE, ped, true) -- SetRandomOutfitVariation (prevents invisible mesh)
        pcall(Citizen.InvokeNative, 0xCC8CA3E88256E58F, ped, false, true, true, true, false) -- UpdatePedVariation
        pcall(PlaceEntityOnGroundProperly, ped, true)
        pcall(SetEntityVisible, ped, true)
        pcall(SetEntityAlpha, ped, 255, false)

        JRSAnimalsSetCarcassQuality(ped, (Config.Animals or {}).carcassQuality)
        SetEntityAsMissionEntity(ped, false, false)
        SetPedAsNoLongerNeeded(ped)
        SetBlockingOfNonTemporaryEvents(ped, false)
        TaskWanderStandard(ped, 10.0, 10)

        trackedSpawnedAnimals[#trackedSpawnedAnimals + 1] = {
            entity = ped,
            spawnTime = GetGameTimer(),
        }
        return ped
    end

    return nil
end

--------------------------------------------------------------------------------
-- AMBIENT ANIMAL VISIBILITY & METAPED FIXER (Game Wildlife & OneSync Population Guard)
--------------------------------------------------------------------------------
Citizen.CreateThread(function()
    local checkedPeds = {}
    local lastCleanup = GetGameTimer()

    while true do
        Citizen.Wait(1200)

        local playerPed = PlayerPedId()
        if playerPed and playerPed ~= 0 and DoesEntityExist(playerPed) then
            local pCoords = GetEntityCoords(playerPed)
            local ok, pool = pcall(GetGamePool, 'CPed')

            if ok and type(pool) == 'table' then
                for i = 1, #pool do
                    local ped = pool[i]
                    if ped and ped ~= 0 and DoesEntityExist(ped) then
                        -- Check if ped is an animal (not human, not player)
                        if not IsPedHuman(ped) and not IsPedAPlayer(ped) then
                            local pedCoords = GetEntityCoords(ped)
                            -- Only process animals within reasonable render/interaction distance
                            if #(pCoords - pedCoords) <= 150.0 then
                                -- Enforce biome pools for both our spawns and the game's
                                -- ambient population (which otherwise can place livestock
                                -- and predators in the wrong part of the map).
                                removeOutOfHabitatAnimal(ped)
                                if not DoesEntityExist(ped) then goto continue end
                                local pedInSafe = false
                                if GetResourceState('jrs_safezone') == 'started' then
                                    pcall(function()
                                        pedInSafe = exports['jrs_safezone']:IsNearAnySafeZone(pedCoords, 0.0)
                                    end)
                                    if not pedInSafe then
                                        pcall(function()
                                            pedInSafe = exports['jrs_safezone']:GetZoneAtCoords(pedCoords) ~= nil
                                        end)
                                    end
                                end

                                if pedInSafe then
                                    local model = GetEntityModel(ped)
                                    local isHorse = type(IsThisModelAHorse) == 'function' and IsThisModelAHorse(model)
                                    local inGroup = type(IsPedInGroup) == 'function' and IsPedInGroup(ped)
                                    local isDead = IsEntityDead(ped)
                                    local isProtected = isProtectedFarmAnimal(ped) or isScriptOwnedAnimal(ped)
                                    local isDomestic = domesticModels[model] == true
                                    local okState, hState = pcall(function() return Entity(ped).state end)
                                    local isLegendary = okState and hState and (hState.jrsHuntingLegendaryMission == true or hState.jrsHuntingLegendaryKey ~= nil)

                                    if not isHorse and not inGroup and not isDead and not isProtected and not isDomestic and not isLegendary then
                                        ClearPedTasksImmediately(ped)
                                        SetEntityVisible(ped, false)
                                        SetEntityAlpha(ped, 0, false)
                                        SetEntityCollision(ped, false, false)
                                        pcall(SetEntityCoordsNoOffset, ped, 0.0, 0.0, -500.0, false, false, false)
                                        SetEntityAsMissionEntity(ped, true, true)
                                        DeletePed(ped)
                                        if DoesEntityExist(ped) then DeleteEntity(ped) end
                                    end
                                elseif IsEntityDead(ped) then
                                    -- A carcass must keep its outfit: re-dressing it resets the pelt and
                                    -- loot state, and the native Skin / Pick up prompt disappears. A
                                    -- corpse can also arrive under a new local handle after an
                                    -- ownership change, so 'already checked' does not protect it.
                                    checkedPeds[ped] = true
                                elseif isScriptOwnedAnimal(ped) then
                                    -- 2026-10-09: stable horses / pets / any script ped keep the
                                    -- look their resource applied. Re-randomising them here wiped
                                    -- the saddle and tack right after the horse was called.
                                    checkedPeds[ped] = true
                                else
                                    local isVisible = IsEntityVisible(ped)
                                    local alpha = GetEntityAlpha(ped)

                                    if not checkedPeds[ped] or not isVisible or alpha < 255 then
                                        checkedPeds[ped] = true

                                        -- Apply random outfit variation so animal metaped/skin renders properly
                                        pcall(Citizen.InvokeNative, 0x283978A15512B2FE, ped, true) -- _SET_RANDOM_OUTFIT_VARIATION
                                        pcall(Citizen.InvokeNative, 0xCC8CA3E88256E58F, ped, false, true, true, true, false) -- _UPDATE_PED_VARIATION

                                        -- Force visibility and restore alpha
                                        if not isVisible then
                                            pcall(SetEntityVisible, ped, true)
                                        end
                                        if alpha < 255 then
                                            pcall(ResetEntityAlpha, ped)
                                            pcall(SetEntityAlpha, ped, 255, false)
                                        end

                                        -- Set LOD and targeting capability
                                        pcall(Citizen.InvokeNative, 0xAAB0CD2C67A5C1E8, ped, 1.0) -- _SET_PED_LOD_MULTIPLIER
                                        pcall(SetPedCanBeTargetted, ped, true)
                                    end
                                end
                            end
                        end
                        ::continue::
                    end
                end
            end

            -- Periodically clean dead or removed peds from cache every 30 seconds
            local now = GetGameTimer()
            if now - lastCleanup > 30000 then
                lastCleanup = now
                for pedHandle, _ in pairs(checkedPeds) do
                    if not DoesEntityExist(pedHandle) then
                        checkedPeds[pedHandle] = nil
                    end
                end
            end
        end
    end
end)

local function cleanupDistantAnimals(playerCoords, maxDistance)
    local aliveTracked = {}
    for i = 1, #trackedSpawnedAnimals do
        local entry = trackedSpawnedAnimals[i]
        local entity = entry.entity
        if entity and DoesEntityExist(entity) then
            if IsEntityDead(entity) then
                -- Dead animals are handled by player skinning / jrs_hunting
            else
                local entityCoords = GetEntityCoords(entity)
                if #(playerCoords - entityCoords) > maxDistance then
                    -- Far away: delete cleanly to preserve entity budget
                    SetEntityAsMissionEntity(entity, true, true)
                    DeleteEntity(entity)
                else
                    aliveTracked[#aliveTracked + 1] = entry
                end
            end
        end
    end
    trackedSpawnedAnimals = aliveTracked
end

-- Wildlife Spawner Thread
Citizen.CreateThread(function()
    Citizen.Wait(5000) -- Initial warmup after connection

    while true do
        local cfg = Config.Animals
        local spawnerCfg = cfg and cfg.Spawner

        if cfg and cfg.enabled == true and spawnerCfg and spawnerCfg.enabled == true then
            local waitTime = tonumber(spawnerCfg.checkIntervalMs) or 10000
            local playerPed = PlayerPedId()

            if playerPed and playerPed ~= 0 and DoesEntityExist(playerPed) and not IsEntityDead(playerPed) then
                local pCoords = GetEntityCoords(playerPed)

                -- Always clean up distant animals to maintain budget
                cleanupDistantAnimals(pCoords, tonumber(spawnerCfg.despawnDistance) or 140.0)

                local interior = GetInteriorFromEntity(playerPed)
                local inInterior = interior and interior ~= 0

                local safeActive = inCityZone or inAnySafeZone
                if not safeActive and GetResourceState('jrs_safezone') == 'started' then
                    local ok, near = pcall(function() return exports['jrs_safezone']:IsNearAnySafeZone(pCoords, 20.0) end)
                    if ok and near then safeActive = true end
                end

                if not safeActive and not inInterior and not IsPedSwimming(playerPed) then
                    -- Count current living animals within detection radius
                    local detectRadius = tonumber(spawnerCfg.detectionRadius) or 90.0
                    local targetCount = tonumber(spawnerCfg.targetNearbyAnimals) or 5
                    local maxCount = tonumber(spawnerCfg.maxNearbyAnimals) or 8
                    local currentCount = countNearbyAnimals(pCoords, detectRadius)

                    -- Predator quota: RedM's own population almost never puts
                    -- wolves/bears/cougars near players, so keep a few around
                    -- on their own budget (spawned farther out, they come to you).
                    local pcfg = cfg.Predators
                    if pcfg and pcfg.enabled == true and not safeActive then
                        local pRadius = tonumber(pcfg.detectionRadius) or 160.0
                        local _, predatorCount = countNearbyAnimals(pCoords, pRadius)
                        local hour = GetClockHours()
                        local night = hour >= 20 or hour < 5
                        local target = tonumber(night and pcfg.targetNearbyNight or pcfg.targetNearby) or 1
                        local chance = tonumber(night and pcfg.spawnChanceNight or pcfg.spawnChance) or 0.5
                        if predatorCount < target and math.random() < chance then
                            local biome = getBiomeCategory(pCoords)
                            spawnSingleAnimal(pCoords, biome,
                                tonumber(pcfg.spawnMinDistance) or 70.0,
                                tonumber(pcfg.spawnMaxDistance) or 110.0, true)
                            Citizen.Wait(400)
                        end
                    end

                    if currentCount < targetCount then
                        local needed = math.min(targetCount - currentCount, 3)
                        local biome = getBiomeCategory(pCoords)
                        local minDist = tonumber(spawnerCfg.spawnMinDistance) or 35.0
                        local maxDist = tonumber(spawnerCfg.spawnMaxDistance) or 80.0

                        for _ = 1, needed do
                            spawnSingleAnimal(pCoords, biome, minDist, maxDist)
                            Citizen.Wait(250)
                        end

                        -- Chance to spawn a partner animal (pair/herd)
                        local groupChance = tonumber(spawnerCfg.groupSpawnChance) or 0.55
                        if math.random() < groupChance and (currentCount + needed) < maxCount then
                            spawnSingleAnimal(pCoords, biome, minDist, maxDist)
                        end
                    end
                end
            end

            Citizen.Wait(waitTime)
        else
            Citizen.Wait(2000)
        end
    end
end)

--------------------------------------------------------------------------------
-- DEBUG & COMMANDS
--------------------------------------------------------------------------------

-- Habitat API for other resources (hunting bait etc.).
exports('GetAnimalBiome', function(coords)
    coords = coords or GetEntityCoords(PlayerPedId())
    return getBiomeCategory(coords)
end)

-- true when the model is native to the habitat at coords (prey or predator pool).
exports('IsAnimalNativeAt', function(model, coords)
    local hash = type(model) == 'string' and GetHashKey(model) or tonumber(model)
    if not hash then return false end
    local biome = getBiomeCategory(coords or GetEntityCoords(PlayerPedId()))
    local cfg = Config.Animals or {}
    for _, pools in ipairs({ cfg.Pools or {}, (cfg.Predators or {}).Pools or {} }) do
        for _, name in ipairs(pools[biome] or pools.default or {}) do
            if GetHashKey(name) == hash then return true end
        end
    end
    return false
end)

RegisterNetEvent('jrs_core:animals:debug', function()
    local playerPed = PlayerPedId()
    if not playerPed or playerPed == 0 then return end

    local coords = GetEntityCoords(playerPed)
    local biome = getBiomeCategory(coords)
    local count = countNearbyAnimals(coords, 90.0)
    local _, predators = countNearbyAnimals(coords, 160.0)

    local msg = ('[WildLife Debug] Biome: %s | InCity: %s | Nearby Animals (90m): %d | Predators (160m): %d | Tracked: %d')
        :format(biome, tostring(inCityZone), count, predators, #trackedSpawnedAnimals)
    print(msg)
    TriggerEvent('jrsCore:notify', 'WILDLIFE', msg, 'placeholder', 5000)
end)

RegisterCommand('jrswildlife', function()
    TriggerEvent('jrs_core:animals:debug')
end, false)
end

-- Source section: client/performance.lua
do
local RESOURCE = GetCurrentResourceName()
local PERF = Config.Performance or {}

local currentMode = 'normal'
local nearbyPlayers = 1
local candidateMode = nil
local candidateSince = 0
local debugEnabled = false

local LEVEL_BY_NAME = {}
for i = 1, #(PERF.Levels or {}) do
    local level = PERF.Levels[i]
    if type(level) == 'table' and type(level.name) == 'string' then
        LEVEL_BY_NAME[level.name] = level
    end
end

-- RDR2 density natives. Raw hashes keep this independent from runtime aliases.
local NATIVE = {
    AMBIENT_HUMAN_DENSITY = 0xBA0980B5C0A11924,
    SCENARIO_HUMAN_DENSITY = 0x28CB6391ACEDD9DB,
    VEHICLE_DENSITY = 0x606374EBFC27B133,
    RANDOM_VEHICLE_DENSITY = 0x1F91D44490E1EA0C,
    PARKED_VEHICLE_DENSITY = 0xFEDFA97638D61D4A,
}

local function clamp01(value)
    value = tonumber(value) or 1.0
    if value < 0.0 then return 0.0 end
    if value > 1.0 then return 1.0 end
    return value
end

local function notify(message)
    message = tostring(message or '')
    print(('[%s][performance] %s'):format(RESOURCE, message))
    TriggerEvent('jrsCore:notify', 'PERFORMANCE', message, 'placeholder', 5000)
end

local function isInsideExcludedArea(coords)
    local areas = PERF.ExcludedAreas or {}
    for i = 1, #areas do
        local area = areas[i]
        if area.coords and area.radius then
            local radius = tonumber(area.radius)
            if radius then
                local distance = #(coords - area.coords)
                if distance <= radius then
                    return true
                end
            end
        end
    end
    return false
end

local function countNearbyPlayers()
    local ped = PlayerPedId()
    if not ped or ped == 0 or not DoesEntityExist(ped) then
        return 1, nil
    end

    local coords = GetEntityCoords(ped)
    local radius = tonumber(PERF.DensityRadius) or 125.0
    local count = 0
    local players = GetActivePlayers()

    for i = 1, #players do
        local player = players[i]
        local otherPed = GetPlayerPed(player)
        if otherPed and otherPed ~= 0 and DoesEntityExist(otherPed) then
            local otherCoords = GetEntityCoords(otherPed)
            if #(coords - otherCoords) <= radius then
                count = count + 1
            end
        end
    end

    return math.max(count, 1), coords
end

local function getAutomaticMode(playerCount)
    local levels = PERF.Levels or {}
    local selected = levels[1]
    if not selected then return 'normal' end

    for i = 1, #levels do
        local level = levels[i]
        if playerCount >= (tonumber(level.minimumPlayers) or 1) then
            selected = level
        else
            break
        end
    end

    return selected.name or 'normal'
end

local function getRequestedMode(coords)
    if coords and isInsideExcludedArea(coords) then
        return 'normal'
    end

    local override = GlobalState.jrsPerformanceMode
    if type(override) == 'string' and override ~= '' and override ~= 'auto' and LEVEL_BY_NAME[override] then
        return override
    end

    return getAutomaticMode(nearbyPlayers)
end

local function updateMode(targetMode)
    if targetMode == currentMode then
        candidateMode = nil
        candidateSince = 0
        return
    end

    local now = GetGameTimer()
    if candidateMode ~= targetMode then
        candidateMode = targetMode
        candidateSince = now
        return
    end

    if now - candidateSince >= (tonumber(PERF.ModeChangeHoldMs) or 4000) then
        currentMode = targetMode
        candidateMode = nil
        candidateSince = 0
    end
end

-- Only jrs_safezone zones flagged isCity = true suppress ambient human
-- ("bot") spawning. Scripted job NPCs are created by their own resources and
-- are not part of this ambient population system, so they are unaffected.
local inCityZone = false

CreateThread(function()
    while true do
        if LocalPlayer and LocalPlayer.state and LocalPlayer.state.safezoneIsCity ~= nil then
            inCityZone = LocalPlayer.state.safezoneIsCity == true
        elseif GetResourceState('jrs_safezone') == 'started' then
            local ok, zone = pcall(function() return exports['jrs_safezone']:GetCurrentSafeZone() end)
            inCityZone = ok and type(zone) == 'table' and zone.isCity == true
        else
            inCityZone = false
        end
        Wait(1000)
    end
end)

local function applyProfile(profile)
    -- Only humans and vehicles are adaptive. Generic ped/range and animal
    -- multipliers are deliberately untouched so hunting remains independent.
    local ambientHumans = inCityZone and clamp01(PERF.CityAmbientHumans or 0.0) or clamp01(profile.ambientHumans)
    local scenarioHumans = inCityZone and clamp01(PERF.CityScenarioHumans or 0.0) or clamp01(profile.scenarioHumans)
    Citizen.InvokeNative(NATIVE.AMBIENT_HUMAN_DENSITY, ambientHumans)
    Citizen.InvokeNative(NATIVE.SCENARIO_HUMAN_DENSITY, scenarioHumans)
    Citizen.InvokeNative(NATIVE.VEHICLE_DENSITY, clamp01(profile.vehicleDensity))
    Citizen.InvokeNative(NATIVE.RANDOM_VEHICLE_DENSITY, clamp01(profile.randomVehicleDensity))
    Citizen.InvokeNative(NATIVE.PARKED_VEHICLE_DENSITY, clamp01(profile.parkedVehicleDensity))
end

local function isProtected(entity)
    local stateKey = PERF.ProtectionStateKey or 'jrsProtected'
    local ok, value = pcall(function()
        return Entity(entity).state[stateKey] == true
    end)
    return ok and value == true
end

local function countPoolNear(poolName, coords, radius)
    local ok, pool = pcall(GetGamePool, poolName)
    if not ok or type(pool) ~= 'table' then
        return 0, 0
    end

    local count = 0
    local protected = 0
    for i = 1, #pool do
        local entity = pool[i]
        if DoesEntityExist(entity) then
            local entityCoords = GetEntityCoords(entity)
            if #(coords - entityCoords) <= radius then
                count = count + 1
                if isProtected(entity) then
                    protected = protected + 1
                end
            end
        end
    end

    return count, protected
end

local function collectDebugStats()
    local ped = PlayerPedId()
    if not ped or ped == 0 or not DoesEntityExist(ped) then
        return nil
    end

    local coords = GetEntityCoords(ped)
    local radius = tonumber(PERF.DebugEntityRadius) or 125.0
    local peds, protectedPeds = countPoolNear('CPed', coords, radius)
    local vehicles, protectedVehicles = countPoolNear('CVehicle', coords, radius)
    local objects, protectedObjects = countPoolNear('CObject', coords, radius)

    return {
        players = nearbyPlayers,
        peds = peds,
        vehicles = vehicles,
        objects = objects,
        protected = protectedPeds + protectedVehicles + protectedObjects,
        mode = currentMode,
        override = GlobalState.jrsPerformanceMode or 'auto',
        radius = radius,
    }
end

local function printStats(stats)
    if not stats then
        notify(_U('core_character_entity_is_not_ready_yet'))
        return
    end

    notify((_U('core_mode_override_nearby_players_peds_vehicles'))
        :format(stats.mode, stats.override, stats.players, stats.peds, stats.vehicles, stats.objects, stats.protected, stats.radius))
end

CreateThread(function()
    while true do
        if PERF.Enabled ~= true then
            currentMode = 'normal'
            candidateMode = nil
            candidateSince = 0
            Wait(2000)
        else
            local count, coords = countNearbyPlayers()
            nearbyPlayers = count
            updateMode(getRequestedMode(coords))
            Wait(tonumber(PERF.SampleIntervalMs) or 2000)
        end
    end
end)

CreateThread(function()
    while true do
        if PERF.Enabled == true then
            -- Human/vehicle density multipliers are per-frame natives, including
            -- the normal profile. Animals are handled independently.
            local profile = LEVEL_BY_NAME[currentMode] or LEVEL_BY_NAME.normal
            if profile then
                applyProfile(profile)
                Wait(0)
            else
                Wait(500)
            end
        else
            Wait(500)
        end
    end
end)

CreateThread(function()
    while true do
        if debugEnabled then
            printStats(collectDebugStats())
            Wait(tonumber(PERF.DebugRefreshMs) or 3000)
        else
            Wait(1000)
        end
    end
end)

RegisterNetEvent('jrs_core:performance:showStats', function()
    printStats(collectDebugStats())
end)

RegisterNetEvent('jrs_core:performance:setDebug', function(enabled)
    debugEnabled = enabled == true
    notify(debugEnabled and _U('core_performance_debug_enabled') or _U('core_performance_debug_disabled'))
    if debugEnabled then
        printStats(collectDebugStats())
    end
end)

RegisterNetEvent('jrs_core:performance:message', function(message)
    notify(message)
end)

local function setEntityProtected(entity, protected)
    if not entity or entity == 0 or not DoesEntityExist(entity) then
        return false
    end

    local stateKey = PERF.ProtectionStateKey or 'jrsProtected'
    local ok = pcall(function()
        Entity(entity).state:set(stateKey, protected == true, true)
    end)
    return ok
end

exports('GetPerformanceMode', function()
    return currentMode
end)

exports('GetNearbyPlayerCount', function()
    return nearbyPlayers
end)

exports('IsEntityProtected', function(entity)
    if not entity or entity == 0 or not DoesEntityExist(entity) then
        return false
    end
    return isProtected(entity)
end)

exports('SetEntityProtected', setEntityProtected)

-- Compatibility aliases for migrated performance integrations.
exports('GetMode', function()
    return currentMode
end)
end

