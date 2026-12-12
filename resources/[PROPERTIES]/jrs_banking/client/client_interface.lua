BankClient = { pending = {}, sequence = 0, opened = false, opening = false, generation = 0 }
local C = BankClient
function C.language()
	local code = LocalPlayer.state.jrsLanguage
	if code == "ar" or code == "en" then
		return code
	end
	local ok, value = pcall(function()
		return exports.jrs_core:GetLanguage()
	end)
	return ok and value == "ar" and "ar" or "en"
end
function C.ready()
	local s = LocalPlayer.state
	return s.jrsCharacterGate ~= true
		and s.jrsCharacterReady ~= false
		and (s.CharacterReady == true or s.jrsCharacterReady == true)
		and (tonumber(s.CharacterId) or 0) > 0
end
function C.available(branch)
	local cfg = BankConfig.banks[branch]
	return cfg
		and C.ready()
		and not IsEntityDead(PlayerPedId())
		and not IsPauseMenuActive()
		and BankRules.distance(GetEntityCoords(PlayerPedId()), cfg.BankLocation) <= cfg.distOpen + 0.5
		and BankRules.hours(cfg, GetClockHours())
end
function C.tip(ar, en)
	TriggerEvent("jrs_core:sendRightTipNotification", C.language() == "ar" and ar or en, 4000)
end
function C.openError(code)
	local messages = {
		closed = {
			(JRS_AR.text_aeef33e1f9db947d),
			"The bank is closed according to its opening hours",
		},
		too_far = {
			(JRS_AR.text_48d3c65ba2716e17),
			"Move closer to the bank clerk and try again",
		},
		character_unavailable = {
			(JRS_AR.text_6e43736bff6dddd7),
			"Core character data is not ready. Try again",
		},
		ped_not_ready = {
			(JRS_AR.text_1648933243a281ca),
			"Your player is still syncing with the server. Try again",
		},
		player_dead = { (JRS_AR.text_500c37a495442aec), "You cannot open the bank while dead" },
		not_ready = {
			(JRS_AR.text_280adbcfda30bb41),
			"Bank database is not ready. Check the server console",
		},
		busy = {
			(JRS_AR.text_28e1125542c88014),
			"A banking request is in progress. Please wait",
		},
		request_timeout = {
			(JRS_AR.text_7339d68df5e36778),
			"The bank did not respond. Check the server console",
		},
		account_missing = {
			(JRS_AR.text_44fe8400c4b447b8),
			"The branch account could not be loaded. Check the server console",
		},
		operation_review = {
			(JRS_AR.text_e8ecc1b1a501f00b),
			"Bank opening failed. Check the server console",
		},
	}
	local message = messages[code]
		or {
			(JRS_AR.text_1edcdc7030fe7e4c),
			"Could not open the bank. Check the server console",
		}
	print(("[jrs_banking] Open rejected: %s"):format(tostring(code)))
	C.tip(message[1], message[2])
end
function C.request(method, data)
	C.sequence = C.sequence % 2147483646 + 1
	local id, waiter = C.sequence, promise.new()
	C.pending[id] = waiter
	TriggerServerEvent("jrs_banking:request", id, C.token, method, data or {})
	SetTimeout(BankConfig.RequestTimeout, function()
		if C.pending[id] then
			C.pending[id] = nil
			waiter:resolve({ ok = false, error = "request_timeout" })
		end
	end)
	return Citizen.Await(waiter)
end
RegisterNetEvent("jrs_banking:response", function(id, result)
	if source ~= 65535 or type(result) ~= "table" or not C.pending[id] then
		return
	end
	local waiter = C.pending[id]
	C.pending[id] = nil
	waiter:resolve(result)
end)
function C.close(preserveSession)
	local focused, token = C.opened, C.token
	C.opened, C.opening, C.branch, C.token = false, false, nil, nil
	C.generation = C.generation + 1
	SendNUIMessage({ type = "close" })
	if focused then
		SetNuiFocus(false, false)
		if type(SetNuiFocusKeepInput) == "function" then
			SetNuiFocusKeepInput(false)
		end
		pcall(function()
			exports.jrs_core:ReleaseUI("jrs_banking", { manageFocus = false })
		end)
	end
	if not preserveSession and token then
		C.sequence = C.sequence % 2147483646 + 1
		TriggerServerEvent("jrs_banking:request", C.sequence, token, "close", {})
	end
end
function C.open(branch)
	if C.opened or C.opening or C.submitting or not C.available(branch) then
		return
	end
	C.opening = true
	local generation, identity = C.generation, tonumber(LocalPlayer.state.CharacterId)
	local result = C.request("open", { branch = branch })
	if generation ~= C.generation then
		return
	end
	C.opening = false
	if not result.ok then
		return C.openError(result.error)
	end
	if identity ~= tonumber(LocalPlayer.state.CharacterId) or not C.ready() then
		return C.openError("character_unavailable")
	end
	if not C.available(branch) then
		return C.openError(BankRules.hours(BankConfig.banks[branch], GetClockHours()) and "too_far" or "closed")
	end
	if
		not exports.jrs_core:AcquireUI(
			"jrs_banking",
			{ focus = true, cursor = true, manageFocus = false, kind = "bank" }
		)
	then
		return C.tip((JRS_AR.text_3ff47df33d09533d), "Close the other menu first")
	end
	C.opened, C.branch, C.token, C.identity = true, branch, result.data.token, identity
	SetNuiFocus(true, true)
	if type(SetNuiFocusKeepInput) == "function" then
		SetNuiFocusKeepInput(false)
	end
	result.data.language = C.language()
	SendNUIMessage({ type = "open", data = result.data })
end
RegisterNUICallback("close", function(_, cb)
	C.close()
	cb({ ok = true })
end)
RegisterNUICallback("request", function(data, cb)
	if not C.opened or not C.available(C.branch) or C.identity ~= tonumber(LocalPlayer.state.CharacterId) then
		C.close()
		return cb({ ok = false, error = "session_expired" })
	end
	if
		type(data) ~= "table" or (data.method ~= "transaction" and data.method ~= "refresh" and data.method ~= "vault")
	then
		return cb({ ok = false, error = "invalid_request" })
	end
	if C.submitting then
		return cb({ ok = false, error = "busy" })
	end
	C.submitting = true
	local method, generation = data.method, C.generation
	if method == "vault" then
		-- Inventory gets the cursor only after this NUI relinquishes it.
		local token = C.token
		C.close(true)
		C.token = token
	end
	local ok, result = pcall(C.request, method, data.payload)
	C.submitting = false
	if method == "vault" then
		C.token = nil
	end
	if not ok then
		result = { ok = false, error = "operation_review" }
	end
	if result.ok and type(result.data) == "table" and result.data.account then
		result.data.language = C.language()
	end
	if method ~= "vault" and generation ~= C.generation then
		return cb({ ok = false, error = "session_expired" })
	end
	if method == "vault" and not result.ok then
		C.tip((JRS_AR.text_f54eb197b073497d), "Could not open the vault. Try again.")
	end
	cb(result)
end)
RegisterNetEvent("jrs_banking:close", function()
	if source == 65535 then
		C.close()
	end
end)
local function languageChanged(language)
	SendNUIMessage({ type = "language", language = (language == "ar" or language == "en") and language or C.language() })
end
AddEventHandler("jrs_core:language:changed", languageChanged)
AddEventHandler("jrs_core:language:synced", languageChanged)
AddEventHandler("onResourceStop", function(name)
	if name == GetCurrentResourceName() or name == "jrs_core" or name == "jrs_character" or name == "jrs_inventory" then
		C.close()
	end
end)
CreateThread(function()
	while true do
		Wait(200)
		if C.opened and (not C.available(C.branch) or C.identity ~= tonumber(LocalPlayer.state.CharacterId)) then
			C.close()
		end
		if C.opening and not C.ready() then
			C.close()
		end
	end
end)
CreateThread(function()
	while true do
		if C.opened then
			if type(SetMouseCursorVisible) == "function" then
				SetMouseCursorVisible(true)
			end
			if type(SetMouseCursorThisFrame) == "function" then
				SetMouseCursorThisFrame()
			elseif type(SetMouseCursorActiveThisFrame) == "function" then
				SetMouseCursorActiveThisFrame()
			end
			Wait(0)
		else
			Wait(250)
		end
	end
end)
