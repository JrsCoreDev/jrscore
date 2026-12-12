local B = BankServer
B.repo = {}
local R = B.repo
function R.initialize()
	local schema = LoadResourceFile(GetCurrentResourceName(), "sql/db.sql")
	for query in schema:gmatch("([^;]+);") do
		MySQL.query.await(query)
	end
	local duplicate = MySQL.single.await(
		"SELECT charidentifier,name,COUNT(*) AS count FROM bank_users GROUP BY charidentifier,name HAVING COUNT(*)>1 LIMIT 1"
	)
	if duplicate then
		error(
			("Duplicate bank accounts require review: character %s / %s. No balances were changed."):format(
				duplicate.charidentifier,
				duplicate.name
			)
		)
	end
	local keys = MySQL.query.await("SHOW INDEX FROM bank_users WHERE Key_name='jrs_bank_account'")
	if #keys == 0 then
		MySQL.query.await("ALTER TABLE bank_users ADD UNIQUE KEY jrs_bank_account (charidentifier,name)")
	end
	-- An interrupted core wallet call cannot safely be replayed automatically.
	MySQL.update.await(
		"UPDATE jrs_bank_ledger SET status='needs_review' WHERE status IN ('prepared','reserved','wallet_changed')"
	)
	local count =
		MySQL.scalar.await("SELECT COUNT(*) FROM jrs_bank_ledger WHERE status IN ('needs_review','refund_due')")
	if tonumber(count) > 0 then
		print(
			("[jrs_banking] %s interrupted operation(s) need ledger review; no automatic wallet replay."):format(count)
		)
	end
end
function R.ensure(c, branch)
	MySQL.insert.await(
		"INSERT IGNORE INTO bank_users (name,identifier,charidentifier,money,gold,invspace) VALUES (?,?,?,0,0,?)",
		{ branch, c.identifier, c.charIdentifier, BankConfig.StartingSlots }
	)
end
function R.accounts(charId)
	local rows = MySQL.query.await(
		"SELECT name,money,gold,invspace FROM bank_users WHERE charidentifier=? ORDER BY name",
		{ charId }
	) or {}
	local result = {}
	for _, row in ipairs(rows) do
		if BankConfig.banks[row.name] then
			row.money, row.gold, row.invspace = tonumber(row.money), tonumber(row.gold), tonumber(row.invspace)
			result[#result + 1] = row
		end
	end
	return result
end
function R.history(charId)
	return MySQL.query.await(
		("SELECT id,branch,destination,action,currency,amount,received,status,UNIX_TIMESTAMP(created_at) AS time FROM jrs_bank_ledger WHERE charidentifier=? ORDER BY id DESC LIMIT %d"):format(
			BankConfig.HistoryLimit
		),
		{ charId }
	) or {}
end
function R.prepare(c, branch, action, currency, amount, destination, received)
	local id = MySQL.insert.await(
		"INSERT INTO jrs_bank_ledger (charidentifier,identifier,branch,action,currency,amount,destination,received) VALUES (?,?,?,?,?,?,?,?)",
		{ c.charIdentifier, c.identifier, branch, action, currency, amount, destination or branch, received or amount }
	)
	B.currentLedger = B.currentLedger or {}
	B.currentLedger[tostring(c.charIdentifier)] = id
	return id
end
function R.status(id, status)
	return MySQL.update.await("UPDATE jrs_bank_ledger SET status=? WHERE id=?", { status, id })
end
function R.credit(id, c, branch, column, amount)
	assert(column == "money" or column == "gold")
	return MySQL.update.await(
		([[UPDATE bank_users a JOIN jrs_bank_ledger l ON l.id=?
        SET a.%s=a.%s+?,l.status='committed'
        WHERE a.charidentifier=? AND a.identifier=? AND a.name=? AND l.status='prepared' AND a.%s<=?]]):format(
			column,
			column,
			column
		),
		{ id, amount, c.charIdentifier, c.identifier, branch, BankConfig.MaxBalance - amount }
	) > 0
end
function R.reserve(id, c, branch, column, amount)
	assert(column == "money" or column == "gold")
	return MySQL.update.await(
		([[UPDATE bank_users a JOIN jrs_bank_ledger l ON l.id=?
        SET a.%s=a.%s-?,l.status='reserved'
        WHERE a.charidentifier=? AND a.identifier=? AND a.name=? AND a.%s>=? AND l.status='prepared']]):format(
			column,
			column,
			column
		),
		{ id, amount, c.charIdentifier, c.identifier, branch, amount }
	) > 0
end
function R.restore(id, c, branch, column, amount)
	return MySQL.update.await(
		([[UPDATE bank_users a JOIN jrs_bank_ledger l ON l.id=?
        SET a.%s=a.%s+?,l.status='reversed'
        WHERE a.charidentifier=? AND a.identifier=? AND a.name=? AND l.status='reserved']]):format(
			column,
			column
		),
		{ id, amount, c.charIdentifier, c.identifier, branch }
	) > 0
end
function R.transfer(id, c, branch, destination, amount, received)
	return MySQL.update.await(
		[[UPDATE bank_users a JOIN bank_users d ON d.charidentifier=a.charidentifier
        JOIN jrs_bank_ledger l ON l.id=? SET a.money=a.money-?,d.money=d.money+?,l.status='committed'
        WHERE a.charidentifier=? AND a.identifier=? AND d.identifier=? AND a.name=? AND d.name=?
          AND a.money>=? AND d.money<=? AND l.status='prepared']],
		{
			id,
			amount,
			received,
			c.charIdentifier,
			c.identifier,
			c.identifier,
			branch,
			destination,
			amount,
			BankConfig.MaxBalance - received,
		}
	) > 0
end
function R.upgrade(id, c, branch, slots)
	local cfg = BankConfig.banks[branch]
	return MySQL.update.await(
		[[UPDATE bank_users a JOIN jrs_bank_ledger l ON l.id=?
        SET a.invspace=a.invspace+?,l.status='committed'
        WHERE a.charidentifier=? AND a.identifier=? AND a.name=? AND a.invspace+?<=? AND l.status='prepared']],
		{ id, slots, c.charIdentifier, c.identifier, branch, slots, cfg.maxslots }
	) > 0
end
