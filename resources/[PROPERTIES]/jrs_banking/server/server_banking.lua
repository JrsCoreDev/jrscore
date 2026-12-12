local B = BankServer
local R = B.repo
-- Wallet calls use the core's live character cache, currency checks and HUD refresh.
local function wallet(src, c, currency, amount, add)
	if not B.same(src, c) then
		return false
	end
	local api = B.core()
	return (add and api.addMoney(src, currency, amount) or (not add and api.removeMoney(src, currency, amount))) == true
end
local function refund(src, c, currency, amount, id)
	if wallet(src, c, currency, amount, true) then
		R.status(id, "reversed")
		return true
	end
	-- Core owns wallet persistence. Never write a disconnected character's wallet behind its cache.
	R.status(id, "refund_due")
	print(("[jrs_banking] REFUND DUE ledger=%s character=%s amount=%s"):format(id, c.charIdentifier, amount))
	return false
end
function B.move(src, s, c, data)
	local cfg = BankConfig.banks[s.branch]
	local action = data.action
	if action ~= "deposit" and action ~= "withdraw" and action ~= "transfer" and action ~= "upgrade" then
		return nil, "invalid_action"
	end
	local amount = BankRules.amount(data.amount, action == "upgrade")
	if not amount then
		return nil, "invalid_amount"
	end
	local currency = data.currency == "gold" and 1 or 0
	if data.currency ~= "money" and data.currency ~= "gold" and action ~= "upgrade" then
		return nil, "invalid_currency"
	end
	if currency == 1 and (not cfg.gold or action == "transfer") then
		return nil, "unavailable"
	end
	local column = currency == 1 and "gold" or "money"
	local snapshot, why = B.snapshot(src, s.branch, c)
	if not snapshot then
		return nil, why
	end
	if action == "upgrade" then
		if not cfg.items or not cfg.upgrade then
			return nil, "unavailable"
		end
		if amount + snapshot.account.invspace > cfg.maxslots then
			return nil, "max_slots"
		end
		local slots = amount
		amount = BankRules.amount(cfg.costslot * slots)
		if not amount then
			return nil, "invalid_amount"
		end
		local id = R.prepare(c, s.branch, action, "money", amount, nil, slots)
		if not B.available(src, s.branch, c) then
			R.status(id, "cancelled")
			return nil, "character_unavailable"
		end
		if not wallet(src, c, 0, amount, false) then
			R.status(id, "cancelled")
			return nil, "insufficient_wallet"
		end
		local ok, changed = pcall(R.upgrade, id, c, s.branch, slots)
		if not ok then
			R.status(id, "needs_review")
			return nil, "operation_review"
		end
		if not changed then
			refund(src, c, 0, amount, id)
			return nil, "max_slots"
		end
	elseif action == "transfer" then
		local destination = type(data.destination) == "string" and data.destination
		if
			not BankConfig.banktransfer
			or not destination
			or not BankConfig.banks[destination]
			or destination == s.branch
		then
			return nil, "unavailable"
		end
		local received = math.floor(amount * (1 - snapshot.feeRate) * 100 + 0.00001) / 100
		if received <= 0 then
			return nil, "invalid_amount"
		end
		R.ensure(c, destination)
		local id = R.prepare(c, s.branch, action, "money", amount, destination, received)
		if not B.available(src, s.branch, c) then
			R.status(id, "cancelled")
			return nil, "character_unavailable"
		end
		if not R.transfer(id, c, s.branch, destination, amount, received) then
			R.status(id, "cancelled")
			return nil, "insufficient_bank"
		end
	elseif action == "deposit" then
		local id = R.prepare(c, s.branch, action, column, amount)
		if not B.available(src, s.branch, c) then
			R.status(id, "cancelled")
			return nil, "character_unavailable"
		end
		if not wallet(src, c, currency, amount, false) then
			R.status(id, "cancelled")
			return nil, "insufficient_wallet"
		end
		local ok, changed = pcall(R.credit, id, c, s.branch, column, amount)
		-- A SQL transport error has an unknown outcome: never duplicate a payment by guessing.
		if not ok then
			R.status(id, "needs_review")
			return nil, "operation_review"
		end
		if not changed then
			refund(src, c, currency, amount, id)
			return nil, "balance_limit"
		end
	else
		local id = R.prepare(c, s.branch, action, column, amount)
		if not B.available(src, s.branch, c) then
			R.status(id, "cancelled")
			return nil, "character_unavailable"
		end
		if not R.reserve(id, c, s.branch, column, amount) then
			R.status(id, "cancelled")
			return nil, "insufficient_bank"
		end
		if not B.available(src, s.branch, c) or not wallet(src, c, currency, amount, true) then
			if not R.restore(id, c, s.branch, column, amount) then
				R.status(id, "needs_review")
			end
			return nil, "character_unavailable"
		end
		R.status(id, "committed")
	end
	return true
end
function B.openVault(src, s, c)
	if GetResourceState("jrs_inventory") ~= "started" then
		return nil, "not_ready"
	end
	local cfg = BankConfig.banks[s.branch]
	if not cfg.items then
		return nil, "unavailable"
	end
	local snapshot, why = B.snapshot(src, s.branch, c)
	if not snapshot then
		return nil, why
	end
	local id = BankRules.storage(s.branch, c.charIdentifier)
	-- Native inventory storage contract; existing rows/items are never overwritten.
	MySQL.insert.await(
		"INSERT IGNORE INTO jrs_inventory_storage (identifier,charid,size,items) VALUES (?,?,?,?)",
		{ id, c.charIdentifier, snapshot.account.invspace, "{}" }
	)
	MySQL.update.await("UPDATE jrs_inventory_storage SET size=? WHERE identifier=?", { snapshot.account.invspace, id })
	if not B.available(src, s.branch, c) then
		return nil, "character_unavailable"
	end
	B.vaults[src] = { id = id, branch = s.branch, character = tonumber(c.charIdentifier), identifier = c.identifier }
	TriggerEvent(
		"jrsCore:openstorage",
		src,
		id,
		{ title = { ar = (JRS_AR.text_89e1c55cd4c9beef), en = "Bank vault" }, name = cfg.name }
	)
	return true
end
AddEventHandler("jrs_inventory:server:storagePermission", function(src, id, _, data, decide)
	if type(id) ~= "string" or id:sub(1, 12) ~= "jrs_banking_" then
		return
	end
	local v, c = B.vaults[src], B.character(src)
	if
		not B.ready
		or not v
		or not c
		or v.id ~= id
		or v.identifier ~= c.identifier
		or v.character ~= tonumber(c.charIdentifier)
		or not B.available(src, v.branch, c)
	then
		return decide(false, "bank_access_denied")
	end
	local cfg = BankConfig.banks[v.branch]
	if not cfg.items or data.kind == "currency" or (data.kind == "weapon" and not cfg.canStoreWeapons) then
		decide(false, "bank_storage_type_denied")
	end
end)
