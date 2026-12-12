-- Copyright (c) JRS. Canonical JRS Inventory records, no external framework API.
JRSInventory = {}
function JRSInventory.Normalize(raw)
    if type(raw) ~= 'table' then return nil end
    local item = {}
    for k,v in pairs(raw) do item[k] = v end
    item.name = raw.item or raw.name
    item.id = tonumber(raw.itemId or raw.id or raw.mainid)
    item.count = tonumber(raw.count or raw.amount) or 0
    item.metadata = type(raw.metaData) == 'table' and raw.metaData or type(raw.metadata) == 'table' and raw.metadata or {}
    item.isDegradable = raw.isDegradable == true or item.metadata.isDegradable == true
    item.percentage = tonumber(raw.percentage or item.metadata.percentage)
    return item
end
function JRSInventory.Items(src)
    local result = {}
    for _,raw in pairs(exports.jrs_inventory:getUserInventoryItems(src) or {}) do
        local item = JRSInventory.Normalize(raw)
        if item and item.name and item.id and item.count > 0 then result[#result+1] = item end
    end
    return result
end
function JRSInventory.Item(src, name)
    for _,item in ipairs(JRSInventory.Items(src)) do if item.name == name then return item end end
end
function JRSInventory.ById(src, id)
    return JRSInventory.Normalize(exports.jrs_inventory:getItemById(src, id))
end

local definitions,definitionsAt={},-10000
function JRSInventory.IsDefined(name)
    if GetGameTimer()-definitionsAt>5000 then
        local ok,rows=pcall(function() return exports.jrs_inventory:getItemNames() end)
        if not ok or type(rows)~='table' then return false end
        definitions={}
        for _,row in pairs(rows) do if type(row)=='table' and type(row.item)=='string' then definitions[row.item:lower()]=true end end
        definitionsAt=GetGameTimer()
    end
    return type(name)=='string' and definitions[name:lower()]==true
end
