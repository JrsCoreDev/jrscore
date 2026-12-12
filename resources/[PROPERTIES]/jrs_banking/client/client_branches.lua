local C = BankClient
local entities, blips = {}, {}
local group = GetRandomIntInRange(0, 0xffffff)
local prompt
local function despawn(name)
	local ped = entities[name]
	if ped and DoesEntityExist(ped) then
		DeleteEntity(ped)
	end
	entities[name] = nil
end
local function spawn(name, cfg)
	local hash = joaat(cfg.NpcModel)
	if not IsModelValid(hash) then
		return
	end
	RequestModel(hash, false)
	local deadline = GetGameTimer() + 5000
	while not HasModelLoaded(hash) and GetGameTimer() < deadline do
		Wait(50)
	end
	if not HasModelLoaded(hash) then
		return
	end
	if not C.ready() or not BankRules.hours(cfg, GetClockHours()) then
		SetModelAsNoLongerNeeded(hash)
		return
	end
	local p = cfg.NpcPosition
	local ped = CreatePed(hash, p.x, p.y, p.z, p.h, false, false, false, false)
	if ped and ped ~= 0 then
		entities[name] = ped
		Citizen.InvokeNative(0x283978A15512B2FE, ped, true)
		PlaceEntityOnGroundProperly(ped, true)
		SetEntityInvincible(ped, true)
		SetBlockingOfNonTemporaryEvents(ped, true)
		FreezeEntityPosition(ped, true)
	end
	SetModelAsNoLongerNeeded(hash)
end
CreateThread(function()
	for name, cfg in pairs(BankConfig.banks) do
		if cfg.blipAllowed then
			local p = cfg.BankLocation
			local blip = BlipAddForCoords(1664425300, p.x, p.y, p.z)
			SetBlipSprite(blip, cfg.blipsprite, true)
			SetBlipScale(blip, 0.2)
			SetBlipName(blip, cfg.name)
			blips[name] = blip
		end
	end
	prompt = UiPromptRegisterBegin()
	UiPromptSetControlAction(prompt, BankConfig.Key)
	UiPromptSetText(prompt, VarString(10, "LITERAL_STRING", "Open bank"))
	UiPromptSetEnabled(prompt, true)
	UiPromptSetVisible(prompt, true)
	UiPromptSetStandardMode(prompt, true)
	UiPromptSetGroup(prompt, group, 0)
	UiPromptRegisterEnd(prompt)
	local nextOpen = 0
	while true do
		local delay = 700
		if C.ready() and not C.opened and not C.opening and not IsEntityDead(PlayerPedId()) then
			local position = GetEntityCoords(PlayerPedId())
			for name, cfg in pairs(BankConfig.banks) do
				if BankRules.distance(position, cfg.BankLocation) <= cfg.distOpen then
					delay = 0
					local opened = BankRules.hours(cfg, GetClockHours())
					UiPromptSetEnabled(prompt, opened)
					local title = opened and cfg.name
						or (
							"Closed - Hours "
							.. cfg.StoreOpen
							.. ":00 — "
							.. cfg.StoreClose
							.. ":00"
						)
					UiPromptSetActiveGroupThisFrame(group, VarString(10, "LITERAL_STRING", title), 0, 0, 0, 0)
					if opened and GetGameTimer() > nextOpen and UiPromptHasStandardModeCompleted(prompt, 0) then
						nextOpen = GetGameTimer() + 1000
						CreateThread(function()
							C.open(name)
						end)
					end
				end
			end
		end
		Wait(delay)
	end
end)
CreateThread(function()
	while true do
		Wait(1000)
		local position = GetEntityCoords(PlayerPedId())
		for name, cfg in pairs(BankConfig.banks) do
			local opened = BankRules.hours(cfg, GetClockHours())
			if blips[name] then
				BlipAddModifier(
					blips[name],
					joaat(opened and "BLIP_MODIFIER_MP_COLOR_32" or "BLIP_MODIFIER_MP_COLOR_10")
				)
			end
			if cfg.NpcAllowed and C.ready() and opened and BankRules.distance(position, cfg.BankLocation) < 40 then
				if not entities[name] then
					spawn(name, cfg)
				end
			else
				despawn(name)
			end
		end
	end
end)
AddEventHandler("jrs_core:language:changed", function()
	if prompt then
		UiPromptSetText(prompt, VarString(10, "LITERAL_STRING", "Open bank"))
	end
end)
AddEventHandler("onResourceStop", function(resource)
	if resource ~= GetCurrentResourceName() then
		return
	end
	for name in pairs(entities) do
		despawn(name)
	end
	for _, blip in pairs(blips) do
		RemoveBlip(blip)
	end
	if prompt then
		UiPromptDelete(prompt)
	end
end)










CreateThread(function()
    if Doors and Doors.DoorSystemSetDoorStates then
        for door, state in pairs(Doors.Doors or {}) do
            if not IsDoorRegisteredWithSystem(door) then
                Citizen.InvokeNative(0xD99229FE93B46286, door, 1, 1, 0, 0, 0, 0)
            end
            DoorSystemSetDoorState(door, state)
        end
    end
end)