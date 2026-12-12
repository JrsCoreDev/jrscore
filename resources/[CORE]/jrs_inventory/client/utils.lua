-- ===========================================================================
-- Utility Functions
-- ===========================================================================

function LoadModel(model)
	if not IsModelInCdimage(model) then
		return false
	end
	RequestModel(model)
	local deadline = GetGameTimer() + 3000
	while not HasModelLoaded(model) and GetGameTimer() < deadline do
		Wait(10)
	end
	return HasModelLoaded(model)
end

function GetClosestPlayer()
    local players = GetActivePlayers()
    local playerPed, playerId = PlayerPedId(), PlayerId()
    local coords = GetEntityCoords(playerPed)
    local closestPlayer, closestDistanceSq = -1, math.huge
    local closestServerId, closestPed = nil, nil

    -- Compare squared distances inside the loop and take one sqrt at the end.
    -- This function is used by several interaction systems, so avoiding a sqrt
    -- for every active player noticeably reduces native/math churn.
    for i = 1, #players do
        local player = players[i]
        if player ~= playerId then
            local tgt = GetPlayerPed(player)
            if tgt and tgt ~= 0 and DoesEntityExist(tgt) then
                local targetCoords = GetEntityCoords(tgt)
                local dx = coords.x - targetCoords.x
                local dy = coords.y - targetCoords.y
                local dz = coords.z - targetCoords.z
                local distanceSq = (dx * dx) + (dy * dy) + (dz * dz)

                if distanceSq < closestDistanceSq then
                    closestPlayer = player
                    closestDistanceSq = distanceSq
                    closestServerId = GetPlayerServerId(player)
                    closestPed = tgt
                end
            end
        end
    end

    if closestPlayer == -1 then
        return -1, -1, nil, nil
    end
    return closestPlayer, math.sqrt(closestDistanceSq), closestServerId, closestPed
end

function GetPlayers()
	local players = {}
	for _, player in ipairs(GetActivePlayers()) do
		table.insert(players, player)
	end
	return players
end

function GetPlayersClick()
	local players = {}
	for _, player in ipairs(GetActivePlayers()) do
		table.insert(players, GetPlayerServerId(player))
	end
	return players
end

function RequestControl(entity)
	local type = GetEntityType(entity)
	if type < 1 or type > 3 then
		return
	end
	NetworkRequestControlOfEntity(entity)
end

function playAnim(dict, name, time, flag)
    RequestAnimDict(dict)
    while not HasAnimDictLoaded(dict) do
        Citizen.Wait(100)
    end
    TaskPlayAnim(PlayerPedId(), dict, name, 8.0, 8.0, time, flag, 0, true, 0, false, 0, false)
end

function playAnim2(dict, name, time, flag)
    RequestAnimDict(dict)
    while not HasAnimDictLoaded(dict) do
        Citizen.Wait(100)
    end
    TaskPlayAnim(PlayerPedId(), dict, name, 1.0, 1.0, time, flag, 0, true, 0, false, 0, false)
end

function DrawText3D(x, y, z, text)
	local onScreen,_x,_y=GetScreenCoordFromWorldCoord(x, y, z)
	local px,py,pz=table.unpack(GetGameplayCamCoord())
	local dist = GetDistanceBetweenCoords(px,py,pz, x,y,z, 1)
	local str = CreateVarString(10, "LITERAL_STRING", text, Citizen.ResultAsLong())
	if onScreen then
		SetTextScale(0.30, 0.30)
		SetTextFontForCurrentCommand(0)
		SetTextColor(255, 255, 255, 255)
		SetTextCentre(1)
		SetTextDropshadow(1, 1, 0, 0, 200)
		DisplayText(str,_x,_y)
	end
end

function getGuidFromItemId(inventoryId, itemData, category, slotId)
    local outItem = DataView.ArrayBuffer(8 * 13)

    if not itemData then
        itemData = 0
    end

    local success = Citizen.InvokeNative("0x886DFD3E185C8A89", inventoryId, itemData, category, slotId, outItem:Buffer())
    if success then
        return outItem:Buffer()
    else
        return nil
    end
end

function addWardrobeInventoryItem(itemName, slotHash)
    local itemHash = GetHashKey(itemName)
    local addReason = GetHashKey("ADD_REASON_DEFAULT")
    local inventoryId = 1

    local isValid = Citizen.InvokeNative("0x6D5D51B188333FD1", itemHash, 0)
    if not isValid then
        return false
    end

    local characterItem = getGuidFromItemId(inventoryId, nil, GetHashKey("CHARACTER"), 0xA1212100)
    if not characterItem then
        return false
    end

    local wardrobeItem = getGuidFromItemId(inventoryId, characterItem, GetHashKey("WARDROBE"), 0x3DABBFA7)
    if not wardrobeItem then
        return false
    end

    local itemData = DataView.ArrayBuffer(8 * 13)

    local isAdded = Citizen.InvokeNative("0xCB5D11F9508A928D", inventoryId, itemData:Buffer(), wardrobeItem, itemHash, slotHash, 1, addReason);
    if not isAdded then
        return false
    end

    local equipped = Citizen.InvokeNative("0x734311E2852760D0", inventoryId, itemData:Buffer(), true);
    return equipped;
end

-- 2.4.8: story-mode weapon variants have no weapon asset in RedM, so giving
-- them never loads (equip timed out, nothing in hand). The bag keeps the real
-- item name; the ped gets the base weapon. Same list as jrs_weapons' preview
-- aliases (client/weapon.lua WEAPON_HASH_ALIASES).
local STORY_WEAPON_BASE = {
    WEAPON_SNIPERRIFLE_ROLLINGBLOCK_EXOTIC = 'WEAPON_SNIPERRIFLE_ROLLINGBLOCK',
    WEAPON_SHOTGUN_DOUBLEBARREL_EXOTIC = 'WEAPON_SHOTGUN_DOUBLEBARREL',
    WEAPON_PISTOL_MAUSER_DRUNK = 'WEAPON_PISTOL_MAUSER',
    WEAPON_REPEATER_LANCASTER = 'WEAPON_REPEATER_WINCHESTER',
    WEAPON_REVOLVER_SCHOFIELD_CALLOWAY = 'WEAPON_REVOLVER_SCHOFIELD',
    WEAPON_REVOLVER_SCHOFIELD_GOLDEN = 'WEAPON_REVOLVER_SCHOFIELD',
    WEAPON_REVOLVER_DOUBLEACTION_GAMBLER = 'WEAPON_REVOLVER_DOUBLEACTION',
    WEAPON_REVOLVER_DOUBLEACTION_EXOTIC = 'WEAPON_REVOLVER_DOUBLEACTION',
    WEAPON_REVOLVER_DOUBLEACTION_MICAH = 'WEAPON_REVOLVER_DOUBLEACTION',
    WEAPON_REVOLVER_CATTLEMAN_JOHN = 'WEAPON_REVOLVER_CATTLEMAN',
    WEAPON_REVOLVER_CATTLEMAN_PIG = 'WEAPON_REVOLVER_CATTLEMAN',
    WEAPON_THROWN_TOMAHAWK_ANCIENT = 'WEAPON_THROWN_TOMAHAWK',
    WEAPON_THROWN_BOLAS_INTERTWINED = 'WEAPON_THROWN_BOLAS',
    WEAPON_THROWN_BOLAS_HAWKMOTH = 'WEAPON_THROWN_BOLAS',
    WEAPON_THROWN_BOLAS_IRONSPIKED = 'WEAPON_THROWN_BOLAS',
    WEAPON_MELEE_KNIFE_RUSTIC = 'WEAPON_MELEE_KNIFE',
    WEAPON_MELEE_KNIFE_BEAR = 'WEAPON_MELEE_KNIFE',
    WEAPON_MELEE_KNIFE_JOHN = 'WEAPON_MELEE_KNIFE',
    WEAPON_MELEE_BROKEN_SWORD = 'WEAPON_MELEE_KNIFE',
    WEAPON_MELEE_HATCHET_HUNTER_RUSTED = 'WEAPON_MELEE_HATCHET_HUNTER',
    WEAPON_MELEE_HATCHET_DOUBLE_BIT_RUSTED = 'WEAPON_MELEE_HATCHET_DOUBLE_BIT',
    WEAPON_MELEE_ANCIENT_HATCHET = 'WEAPON_MELEE_HATCHET_VIKING',
}

-- Hash the ped actually holds for a bag weapon name.
function InventoryWeaponHash(weaponName)
    local name = string.upper(tostring(weaponName or ''))
    return GetHashKey(STORY_WEAPON_BASE[name] or name)
end

-- Equip-path diagnostics. Set to false once the equip problem is resolved.
INV_EQUIP_DEBUG = true
function EquipDebug(...)
    if not INV_EQUIP_DEBUG then return end
    local parts = {}
    for i = 1, select('#', ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    print('[jrs_inventory:equip] ' .. table.concat(parts, ' '))
end

-- True when the ped actually owns the weapon (works for ammo-less throwables
-- that can't be selected yet).
function PedHasInventoryWeapon(ped, weaponHash)
    local r = Citizen.InvokeNative(0x8DECB02F88F428BC, ped, weaponHash, 0, false, Citizen.ResultAsInteger())
    return r == true or (type(r) == 'number' and r ~= 0)
end

-- Off-hand holster + dual-wield flag. Re-applied before every off-hand give
-- because a model swap (skin reload, /rc, ped menu) resets both on the ped.
function EnsureDualWield(ped)
    ped = ped or PlayerPedId()
    if IsPedMale(ped) then
        addWardrobeInventoryItem("CLOTHING_ITEM_M_OFFHAND_000_TINT_004", 0xF20B6B4A)
    else
        addWardrobeInventoryItem("CLOTHING_ITEM_F_OFFHAND_000_TINT_004", 0xF20B6B4A)
    end
    addWardrobeInventoryItem("UPGRADE_OFFHAND_HOLSTER", 0x39E57B01)
    Citizen.InvokeNative(0x83B8D50EB9446BBA, ped, true) -- _SET_ALLOW_DUAL_WIELD
end

-- Second copy of a one-handed gun through the game's own inventory.
-- GiveWeaponToPed never produces two live copies of one model, so
-- the twin is added as a separate inventory item in SLOTID_WEAPON_0 and the copy
-- already on the ped is moved to SLOTID_WEAPON_1, then both go back to the ped.
local function moveWeaponItem(inventoryId, old, new, slotName)
    local out = DataView.ArrayBuffer(8 * 13)
    local ok = Citizen.InvokeNative(0xDCCAA7C3BFD88862, inventoryId, old, new, GetHashKey(slotName), 1, out:Buffer())
    return ok and out or nil
end

function AddSecondCopyThroughInventory(ped, weaponHash)
    local inv, reason = 1, GetHashKey('ADD_REASON_DEFAULT')
    local character = getGuidFromItemId(inv, nil, GetHashKey('CHARACTER'), 0xA1212100)
    if not character then return false end
    -- getGuidFromItemId already returns the raw buffer; pass it straight through.
    local weaponItem = getGuidFromItemId(inv, character, 923904168, -740156546)
    if not weaponItem then return false end
    local first
    for _, slot in ipairs({ 'SLOTID_WEAPON_0', 'SLOTID_WEAPON_1' }) do
        first = getGuidFromItemId(inv, weaponItem, weaponHash, GetHashKey(slot))
        if first then break end
    end
    EquipDebug('twin: first copy guid', first ~= nil)
    if not first then return false end
    local moved = moveWeaponItem(inv, first, weaponItem, 'SLOTID_WEAPON_1')
    EquipDebug('twin: moved first copy', moved ~= nil)
    if not moved then return false end
    local twin = DataView.ArrayBuffer(8 * 13)
    local added = Citizen.InvokeNative(0xCB5D11F9508A928D, inv, twin:Buffer(), weaponItem, weaponHash,
        GetHashKey('SLOTID_WEAPON_0'), 1, reason)
    EquipDebug('twin: added', added)
    if not added then return false end
    Citizen.InvokeNative(0x734311E2852760D0, inv, twin:Buffer(), true)
    Citizen.InvokeNative(0x12FB95FE3D579238, ped, twin:Buffer(), true, 0, false, false)
    Citizen.InvokeNative(0x12FB95FE3D579238, ped, moved:Buffer(), true, 1, false, false)
    return true
end

-- ammoCount is only needed for throwables: with 0 ammo the game keeps them out
-- of the weapon wheel, so they must be given already loaded.
function givePlayerWeapon(weaponName, attachPoint, ammoCount)
    local ped = PlayerPedId()
    ammoCount = math.max(0, math.floor(tonumber(ammoCount) or 0))
    local weaponHash = InventoryWeaponHash(weaponName)
    local started = GetGameTimer()
    Citizen.InvokeNative(0x72D4CB5DB927009C, weaponHash, 1, true)
    while not Citizen.InvokeNative(0xFF07CF465F48B830, weaponHash) do
        if GetGameTimer() - started >= 5000 or PlayerPedId() ~= ped then
            EquipDebug('give FAILED asset not loaded', weaponName, weaponHash, 'pedChanged=', PlayerPedId() ~= ped)
            return false
        end
        Wait(25)
    end
    EquipDebug('asset loaded', weaponName, weaponHash, 'ms=', GetGameTimer() - started, 'attach=', attachPoint)
    if PlayerPedId() ~= ped then return false end
    -- Same argument layout the lantern/holster calls use (p7 0.5, p10 false).
    local addReason = GetHashKey('ADD_REASON_DEFAULT')
    -- Attach point 3 is the left-hand holster. A second copy of a model the ped
    -- already owns is only added with allowMultipleCopies, and the ped must be
    -- allowed to dual wield (the unlock is lost whenever the ped model changes).
    local offHand = attachPoint == 3
    if offHand then
        EnsureDualWield(ped)
        if PedHasInventoryWeapon(ped, weaponHash) then
            local ok, done = pcall(AddSecondCopyThroughInventory, ped, weaponHash)
            EquipDebug('twin via inventory', ok, done) -- ok=false prints the Lua error in done
            if ok and done then return true end
        end
    end
    Citizen.InvokeNative(0x5E3BDDBCB83F3D84, ped, weaponHash, ammoCount, true, offHand,
        attachPoint or 0, offHand, 0.5, 1.0, addReason, offHand, 0.0, false)
    if not PedHasInventoryWeapon(ped, weaponHash) then
        EquipDebug('ped does not own weapon after give, retrying', weaponName)
        Wait(50)
        Citizen.InvokeNative(0x5E3BDDBCB83F3D84, ped, weaponHash, ammoCount, true, false,
            0, false, 0.5, 1.0, addReason, false, 0.0, false)
    end
    return true
end

function GetSpeedForCarriedWeight(carriedWeight)
	local weight = math.max(0.0, tonumber(carriedWeight) or 0.0)
	local defaultSpeed = math.max(0.0, math.min(3.0, tonumber(Config.DefaultMoveSpeed) or 0.0))

	if Config.WeightSpeedEnabled == false then
		return defaultSpeed
	end

	local perks = LocalPlayer.state.jrsPerks
	if type(perks) == 'table' then
		if perks.freeRun then
			return 0.0 -- Level 40+: Free run, no slowdown from bag weight
		end
		if type(Config.LevelPerksMoveSpeed) == 'function' then
			return Config.LevelPerksMoveSpeed(perks, weight)
		end
		local capacity = math.max(1, tonumber(perks.carryKg) or 50)
		local percent = (weight / capacity) * 100
		if percent >= 115 then return 1.20
		elseif percent >= 100 then return 1.60
		elseif percent >= 90 then return 1.85
		elseif percent >= 75 then return 2.10
		elseif percent >= 60 then return 2.40
		else return 0.0 end
	end

	local selectedSpeed = defaultSpeed
	local selectedThreshold = -1.0

	-- Select the highest matching threshold. A positive result is the maximum
	-- locomotion blend ratio applied to the RedM ped; 0.0 means unrestricted.
	for _, tier in ipairs(Config.WeightSpeedPenalty or {}) do
		local threshold = tonumber(tier.threshold)
		local tierSpeed = tonumber(tier.speed)
		if threshold and tierSpeed and threshold >= 0.0
			and weight >= threshold and threshold > selectedThreshold then
			selectedThreshold = threshold
			selectedSpeed = math.max(0.0, math.min(3.0, tierSpeed))
		end
	end

	return selectedSpeed
end

function GetClientInventoryWeight(items)
	local totalWeight = 0.0
	for _, item in pairs(type(items) == "table" and items or {}) do
		if type(item) == "table" then
			local count = math.max(0.0, tonumber(item.count) or 0.0)
			local unitWeight = math.max(0.0, tonumber(item.limit) or 0.0)
			totalWeight = totalWeight + (count * unitWeight)
		end
	end
	return totalWeight
end

function clearThisFunction()
	giveItemEnable = false
	idPlayerForItem = 0
	playerDragId = 0
	if type(SetNuiFocusKeepInput) == "function" then
		pcall(SetNuiFocusKeepInput, false)
	end
	SetNuiFocus(false, false)
	guiEnabled = false
	if type(SetInventoryHudBlocked) == "function" then
		SetInventoryHudBlocked(false)
	end
	SendNUIMessage({
		type = "give_flow_finished"
	})
end

function mulNumber(vector1, value)
    local result = {}
    result.x = vector1.x * value
    result.y = vector1.y * value
    result.z = vector1.z * value
    return result
end

function addVector3(vector1, vector2)
    return {x = vector1.x + vector2.x, y = vector1.y + vector2.y, z = vector1.z + vector2.z}
end

function subVector3(vector1, vector2)
    return {x = vector1.x - vector2.x, y = vector1.y - vector2.y, z = vector1.z - vector2.z}
end

function rotationToDirection(rotation)
    local z = degToRad(rotation.z)
    local x = degToRad(rotation.x)
    local num = math.abs(math.cos(x))
    local result = {}
    result.x = -math.sin(z) * num
    result.y = math.cos(z) * num
    result.z = math.sin(x)
    return result
end

function w2s(position)
    local onScreen, _x, _y = GetScreenCoordFromWorldCoord(position.x, position.y, position.z)
    if not onScreen then
        return nil
    end
    local newPos = {}
    newPos.x = (_x - 0.5) * 2
    newPos.y = (_y - 0.5) * 2
    newPos.z = 0
    return newPos
end

function processCoordinates(x, y)
    local screenX, screenY = xRes, yRes
    local relativeX = 1 - (x / screenX) * 1.0 * 2
    local relativeY = 1 - (y / screenY) * 1.0 * 2

    if relativeX > 0.0 then
        relativeX = -relativeX;
    else
        relativeX = math.abs(relativeX)
    end
    if relativeY > 0.0 then
        relativeY = -relativeY
    else
        relativeY = math.abs(relativeY)
    end
    return { x = relativeX, y = relativeY }
end

function s2w(camPos, relX, relY)
    local camRot = GetGameplayCamRot(0)
    local camForward = rotationToDirection(camRot)
    local rotUp = addVector3(camRot, { x = 10, y = 0, z = 0 })
    local rotDown = addVector3(camRot, { x = -10, y = 0, z = 0 })
    local rotLeft = addVector3(camRot, { x = 0, y = 0, z = -10 })
    local rotRight = addVector3(camRot, { x = 0, y = 0, z = 10 })

    local camRight = subVector3(rotationToDirection(rotRight), rotationToDirection(rotLeft))
    local camUp = subVector3(rotationToDirection(rotUp), rotationToDirection(rotDown))

    local rollRad = -degToRad(camRot.y)
    local camRightRoll = subVector3(mulNumber(camRight, math.cos(rollRad)), mulNumber(camUp, math.sin(rollRad)))
    local camUpRoll = addVector3(mulNumber(camRight, math.sin(rollRad)), mulNumber(camUp, math.cos(rollRad)))

    local point3D = addVector3(addVector3(addVector3(camPos, mulNumber(camForward, 10.0)), camRightRoll), camUpRoll)

    local point2D = w2s(point3D)

    if point2D == undefined then
        return addVector3(camPos, mulNumber(camForward, 10.0))
    end

    local point3DZero = addVector3(camPos, mulNumber(camForward, 10.0))
    local point2DZero = w2s(point3DZero)

    if point2DZero == nil then
        return addVector3(camPos, mulNumber(camForward, 10.0))
    end

    local eps = 0.001

    if math.abs(point2D.x - point2DZero.x) < eps or math.abs(point2D.y - point2DZero.y) < eps then
        return addVector3(camPos, mulNumber(camForward, 10.0))
    end

    local scaleX = (relX - point2DZero.x) / (point2D.x - point2DZero.x)
    local scaleY = (relY - point2DZero.y) / (point2D.y - point2DZero.y)
    local point3Dret = addVector3(addVector3(addVector3(camPos, mulNumber(camForward, 10.0)), mulNumber(camRightRoll, scaleX)), mulNumber(camUpRoll, scaleY))

    return point3Dret
end

function degToRad(deg)
    return (deg * math.pi) / 180.0
end

function screenToWorld(flags, ignore)
    local x, y = GetNuiCursorPosition()
    local absoluteX = x
    local absoluteY = y
    local camPos = GetGameplayCamCoord()
    local processedCoords = processCoordinates(absoluteX, absoluteY)
    local target = s2w(camPos, processedCoords.x, processedCoords.y)
    local dir = subVector3(target, camPos)
    local from = addVector3(camPos, mulNumber(dir, 0.05))
    local to = addVector3(camPos, mulNumber(dir, 300))
    local ray = StartShapeTestRay(from.x, from.y, from.z, to.x, to.y, to.z, flags, ignore, 0)
	local a, b, c, d, e = GetShapeTestResult(ray)
    return b, c, e, to
end
