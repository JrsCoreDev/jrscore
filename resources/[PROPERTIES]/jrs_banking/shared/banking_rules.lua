BankRules = {}
function BankRules.amount(value, integer)
	if type(value) ~= "number" and type(value) ~= "string" then
		return nil
	end
	local n = tonumber(value)
	if not n or n ~= n or n <= 0 or n > BankConfig.MaxAmount then
		return nil
	end
	if integer and n ~= math.floor(n) then
		return nil
	end
	local cents = math.floor(n * 100 + 0.5)
	if math.abs(n * 100 - cents) > 0.000001 then
		return nil
	end
	return cents / 100
end
function BankRules.hours(cfg, hour)
	if not cfg.StoreHoursAllowed then
		return true
	end
	if not hour then
		return false
	end
	if cfg.StoreOpen == cfg.StoreClose then
		return true
	end
	if cfg.StoreOpen < cfg.StoreClose then
		return hour >= cfg.StoreOpen and hour < cfg.StoreClose
	end
	return hour >= cfg.StoreOpen or hour < cfg.StoreClose
end
function BankRules.distance(a, b)
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end
function BankRules.storage(branch, charId)
	-- Preserve existing personal vault identifiers and their contents.
	return "jrs_banking_" .. branch .. "_" .. charId
end
