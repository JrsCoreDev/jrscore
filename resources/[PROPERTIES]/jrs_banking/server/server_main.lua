local B = BankServer
local serial = 0
MySQL.ready(function()
	local ok, err = pcall(B.repo.initialize)
	B.ready = ok
	print(ok and "[jrs_banking] Accounts and ledger ready." or ("[jrs_banking] Startup blocked: " .. tostring(err)))
end)
RegisterNetEvent("jrs_banking:request", function(id, token, method, data)
	local src = source
	if type(id) ~= "number" or id % 1 ~= 0 or id < 1 or id > 2147483646 then
		return
	end
	local function reply(ok, payload, errorCode)
		if not ok and method == "open" then
			local state, branch = Player(src).state, type(data) == "table" and data.branch or "invalid"
			local cfg = BankConfig.banks[branch]
			local ped = GetPlayerPed(src)
			local healthOk, health = pcall(GetEntityHealth, ped)
			print(
				("[jrs_banking] Open rejected src=%s branch=%s reason=%s ready=%s id=%s dead=%s health=%s hours=%s"):format(
					src,
					tostring(branch),
					tostring(errorCode),
					tostring(state.CharacterReady),
					tostring(state.CharacterId),
					tostring(state.isDead),
					healthOk and tostring(health) or "unavailable",
					cfg and tostring(cfg.StoreHoursAllowed) or "invalid"
				)
			)
		end
		TriggerClientEvent("jrs_banking:response", src, id, { ok = ok, data = payload, error = errorCode })
	end
	if not B.ready then
		return reply(false, nil, "not_ready")
	end
	local now = GetGameTimer()
	if B.rates[src] and now - B.rates[src] >= 0 and now - B.rates[src] < BankConfig.RequestInterval then
		return reply(false, nil, "busy")
	end
	B.rates[src] = now
	local c = B.character(src)
	if not c then
		return reply(false, nil, "character_unavailable")
	end
	local key = tostring(c.charIdentifier)
	if B.locks[key] then
		return reply(false, nil, "busy")
	end
	B.locks[key] = true
	B.currentLedger = B.currentLedger or {}
	B.currentLedger[key] = nil
	local ok, payload, why = xpcall(function()
		if type(data) ~= "table" then
			return nil, "invalid_request"
		end
		if method == "open" then
			local available, reason = B.available(src, data.branch, c)
			if not available then
				return nil, reason
			end
			B.repo.ensure(c, data.branch)
			if not B.available(src, data.branch, c) then
				return nil, "character_unavailable"
			end
			serial = serial + 1
			local session = {
				token = ("%s:%s:%s:%s"):format(src, serial, os.time(), math.random(100000, 999999)),
				character = tonumber(c.charIdentifier),
				identifier = c.identifier,
				branch = data.branch,
				expires = os.time() + BankConfig.SessionSeconds,
			}
			B.sessions[src] = session
			local state, reason = B.snapshot(src, data.branch, c)
			if state then
				state.token = session.token
			end
			return state, reason
		end
		local s, character = B.session(src, token)
		if not s then
			return nil, character
		end
		if method == "close" then
			B.sessions[src] = nil
			return true
		end
		if method == "refresh" then
			return B.snapshot(src, s.branch, character)
		end
		if method == "vault" then
			return B.openVault(src, s, character)
		end
		if method ~= "transaction" then
			return nil, "invalid_request"
		end
		local moved, reason = B.move(src, s, character, data)
		if not moved then
			return nil, reason
		end
		-- A completed payment remains successful if the player leaves before the final view reload.
		local snapshot = B.snapshot(src, s.branch, character)
		return snapshot or { completed = true }
	end, debug.traceback)
	B.locks[key] = nil
	local ledgerId = B.currentLedger[key]
	B.currentLedger[key] = nil
	if not ok then
		if ledgerId then
			pcall(function()
				MySQL.update.await(
					"UPDATE jrs_bank_ledger SET status='needs_review' WHERE id=? AND status IN ('prepared','reserved')",
					{ ledgerId }
				)
			end)
		end
		print("[jrs_banking] Request failed: " .. tostring(payload))
		if B.same(src, c) then
			reply(false, nil, "operation_review")
		end
		return
	end
	if not B.same(src, c) then
		return
	end
	reply(payload ~= nil, payload, why)
end)
AddEventHandler("playerDropped", function()
	B.sessions[source], B.rates[source], B.vaults[source] = nil, nil, nil
end)
CreateThread(function()
	while true do
		Wait(1000)
		for src, v in pairs(B.vaults) do
			local c = B.character(src)
			if
				not c
				or tonumber(c.charIdentifier) ~= v.character
				or c.identifier ~= v.identifier
				or not B.available(src, v.branch, c)
			then
				B.vaults[src] = nil
				TriggerClientEvent("jrs_inventory:CloseInv", src)
			end
		end
		for src, s in pairs(B.sessions) do
			if not B.session(src, s.token) then
				B.sessions[src] = nil
				TriggerClientEvent("jrs_banking:close", src)
			end
		end
	end
end)
AddEventHandler("onResourceStop", function(resource)
	if resource ~= GetCurrentResourceName() then
		return
	end
	for src in pairs(B.vaults) do
		TriggerClientEvent("jrs_inventory:CloseInv", src)
	end
end)
