BankServer = { sessions = {}, locks = {}, rates = {}, vaults = {}, ready = false }
local B = BankServer
function B.core()
	return exports.jrs_core:getCoreApi()
end
function B.character(src)
	if not GetPlayerName(src) then
		return nil
	end
	local c = exports.jrs_core:GetCharacter(src)
	local s = Player(src).state
	if not c or not c.identifier or (tonumber(c.charIdentifier) or 0) <= 0 then
		return nil
	end
	if
		s.jrsCharacterGate == true
		or s.jrsCharacterReady == false
		or not (s.CharacterReady == true or s.jrsCharacterReady == true)
		or tonumber(s.CharacterId) ~= tonumber(c.charIdentifier)
	then
		return nil
	end
	return c
end
function B.same(src, c)
	local now = B.character(src)
	return now and now.identifier == c.identifier and tonumber(now.charIdentifier) == tonumber(c.charIdentifier)
end
function B.hour()
	if GetResourceState(BankConfig.WeatherResource) ~= "started" then
		return nil
	end
	local ok, time = pcall(function()
		return exports[BankConfig.WeatherResource]:getTime()
	end)
	return ok and type(time) == "table" and tonumber(time.hour) or nil
end
function B.available(src, branch, c)
	local cfg = type(branch) == "string" and BankConfig.banks[branch]
	if not cfg or not B.same(src, c) then
		return false, "character_unavailable"
	end
	local ped = GetPlayerPed(src)
	if not ped or ped == 0 then
		return false, "ped_not_ready"
	end
	local state = Player(src).state
	if state.isDead == true then
		return false, "player_dead"
	end
	-- jrs_character publishes isDead for the active ped. RedM's server health
	-- can be zero while that living ped is synchronizing; zero alone is not death.
	local read, health = pcall(GetEntityHealth, ped)
	if (not read or not tonumber(health) or health <= 0) and state.isDead ~= false then
		return false, "ped_not_ready"
	end
	if BankRules.distance(GetEntityCoords(ped), cfg.BankLocation) > cfg.distOpen + BankConfig.ServerDistanceMargin then
		return false, "too_far"
	end
	if not BankRules.hours(cfg, B.hour()) then
		return false, "closed"
	end
	return true
end
function B.session(src, token)
	local s, c = B.sessions[src], B.character(src)
	if
		not s
		or not c
		or s.token ~= token
		or s.expires < os.time()
		or s.character ~= tonumber(c.charIdentifier)
		or s.identifier ~= c.identifier
	then
		return nil, "session_expired"
	end
	local ok, why = B.available(src, s.branch, c)
	if not ok then
		B.sessions[src] = nil
		return nil, why
	end
	return s, c
end
function B.snapshot(src, branch, c)
	if not B.same(src, c) then
		return nil, "character_unavailable"
	end
	local accounts = B.repo.accounts(c.charIdentifier)
	if not B.same(src, c) then
		return nil, "character_unavailable"
	end
	local account
	for _, row in ipairs(accounts) do
		if row.name == branch then
			account = row
		end
	end
	if not account then
		return nil, "account_missing"
	end
	local fee = math.max(0, math.min(1, 1 - BankConfig.feeamount))
	local ok, reduced = pcall(function()
		return exports.jrs_core:ApplyBankFeeRate(src, fee)
	end)
	if ok and tonumber(reduced) then
		fee = math.max(0, math.min(fee, reduced))
	end
	-- History and cross-resource calls may yield. Bind the whole view to the
	-- original identity and read the live wallet only after those calls finish.
	local history = B.repo.history(c.charIdentifier)
	local language = exports.jrs_core:GetPlayerLanguage(src)
	if not B.same(src, c) then
		return nil, "character_unavailable"
	end
	c = B.character(src)
	if not c then
		return nil, "character_unavailable"
	end
	local cfg = BankConfig.banks[branch]
	local branches = {}
	for name, config in pairs(BankConfig.banks) do
		branches[name] = config.name
	end
	return {
		maxAmount = BankConfig.MaxAmount,
		branches = branches,
		branch = branch,
		title = cfg.name,
		character = (c.firstname or "") .. " " .. (c.lastname or ""),
		account = account,
		accounts = accounts,
		cash = tonumber(c.money) or 0,
		walletGold = tonumber(c.gold) or 0,
		goldEnabled = cfg.gold == true,
		vaultEnabled = cfg.items == true,
		upgradeEnabled = cfg.items == true and cfg.upgrade == true,
		transferEnabled = BankConfig.banktransfer == true,
		maxSlots = cfg.maxslots,
		slotPrice = cfg.costslot,
		feeRate = fee,
		history = history,
		language = language,
	}
end
