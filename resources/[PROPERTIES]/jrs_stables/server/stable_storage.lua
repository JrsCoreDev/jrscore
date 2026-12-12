-- Copyright (c) JRS. Storage identifiers are explicit and share the native inventory schema.
StableStorage = {}
function StableStorage.Id(id) return tostring(id):match('^jrs:') and tostring(id) or 'jrs:' .. tostring(id) end
function StableStorage.Read(id)
    local raw = MySQL.scalar.await('SELECT items FROM jrs_inventory_storage WHERE identifier = ? LIMIT 1', { StableStorage.Id(id) })
    if not raw then return {}, '[]' end
    local ok, items = pcall(json.decode, raw)
    if not ok or type(items) ~= 'table' then return nil end
    return items, raw
end
function StableStorage.Counts(id)
    local items = StableStorage.Read(id)
    if not items then return nil end
    local counts = {}
    for _,item in pairs(items) do
        if type(item) == 'table' then
            local weapon = item.weapon or (item.name and not item.item)
            local key = weapon and 'weapon:' .. tostring(item.name or item.weapon) or item.item
            if key then counts[key] = (counts[key] or 0) + (weapon and 1 or tonumber(item.count or item.amount) or 0) end
        end
    end
    return counts
end
function StableStorage.Ensure(src, id, size)
    if not JRSFramework.getUser(src) then return false end
    local result = MySQL.query.await('INSERT INTO jrs_inventory_storage (identifier, charid, size, items) VALUES (?, 0, ?, ?) ON DUPLICATE KEY UPDATE size = VALUES(size)',
        { StableStorage.Id(id), math.max(0, tonumber(size) or 0), '[]' })
    return result ~= nil and result ~= false
end
function StableStorage.Open(src, id, title)
    return exports.jrs_inventory:openstorage(src, StableStorage.Id(id), title)
end
function StableStorage.DeleteEmpty(id)
    local items, raw = StableStorage.Read(id)
    if not items then return false end
    for _,item in pairs(items) do
        if type(item) ~= 'table' or item.weapon or item.name or (tonumber(item.count or item.amount) or 0) > 0 then return false end
    end
    return MySQL.update.await('DELETE FROM jrs_inventory_storage WHERE identifier = ? AND items = ?', { StableStorage.Id(id), raw })
end
