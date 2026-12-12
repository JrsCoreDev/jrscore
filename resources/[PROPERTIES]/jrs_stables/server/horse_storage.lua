-- Copyright (c) JRS. Horse cargo registration and every transfer use server-verified ownership and distance.
StableHorseStorage = {}
local horses = {}
local function identity(c) return tostring(c.identifier) .. ':' .. tostring(c.charIdentifier) end
local function live(entry)
    if not entry then return nil end
    local user = JRSFramework.getUser(entry.src)
    if not user or identity(user.getUsedCharacter) ~= entry.owner then return nil end
    local entity = NetworkGetEntityFromNetworkId(entry.netId)
    if entity == 0 or not DoesEntityExist(entity) or GetEntityModel(entity) ~= joaat(entry.model) then return nil end
    return entity
end
function StableHorseStorage.Current(src, id)
    for _,entry in pairs(horses) do
        if entry.src == src and (not id or entry.id == tonumber(id)) then
            local entity = live(entry)
            local ped = GetPlayerPed(src)
            if entity and ped and ped ~= 0 and #(GetEntityCoords(ped)-GetEntityCoords(entity)) <= 6 then return entry, entity end
        end
    end
end
function StableHorseStorage.IsOwned(netId)
    for _,entry in pairs(horses) do if entry.netId==tonumber(netId) then return true end end
    return false
end
function StableHorseStorage.Forget(id) horses[tonumber(id)] = nil end
local function allowed(src, id, direction, data)
    local entry, user = horses[id], JRSFramework.getUser(src)
    local entity = live(entry)
    local ped = GetPlayerPed(src)
    if not user or not entity or not ped or ped == 0 or #(GetEntityCoords(ped)-GetEntityCoords(entity)) > 6 then return false end
    local c = user.getUsedCharacter
    if not Config.shareInventory and identity(c) ~= entry.owner then return false end
    if Config.usePermissions then
        local jobs = direction == 'deposit' and Config.permissions.allowedJobsMoveTo or Config.permissions.allowedJobsTakeFrom
        local match = false
        for _,job in ipairs(jobs or {}) do if c.job == job.name and c.jobGrade >= (tonumber(job.grade) or 0) then match = true end end
        if not match then return false end
    end
    if direction == 'open' then return true end
    if type(data) ~= 'table' then return false end
    local weapon = data.kind == 'weapon'
    if weapon and not Config.allowWeapons then return false end
    if not weapon and data.kind ~= 'item' then return false end
    local name = weapon and data.weapon or data.item
    if not weapon and Config.useBlackList then
        for _,blocked in ipairs(Config.itemsBlackList or {}) do if name == blocked then return false end end
    end
    if weapon and Config.whitelistWeapons or not weapon and Config.useWhiteList then
        local whitelist = weapon and Config.weaponsLimitWhiteList or Config.itemsLimitWhiteList
        local match = false
        for _,item in ipairs(whitelist or {}) do
            if item.name == name then
                match = true
                if direction == 'deposit' then
                    local count = entry.counts[(weapon and 'weapon:' or '') .. name] or 0
                    if count + (weapon and 1 or tonumber(data.amount) or 0) > (tonumber(item.limit) or 0) then return false end
                end
            end
        end
        if not match then return false end
    end
    return true
end
RegisterNetEvent('jrs_stables:RegisterInventory', function(id, _, netId)
    local src, user = tonumber(source), JRSFramework.getUser(source)
    id, netId = tonumber(id), tonumber(netId)
    if not user or not id or id % 1 ~= 0 or not netId or netId % 1 ~= 0 then return end
    local c = user.getUsedCharacter
    local row = MySQL.single.await('SELECT * FROM player_horses WHERE id = ? AND identifier = ? AND charid = ? AND dead = 0 AND selected = 1 LIMIT 1', { id,c.identifier,c.charIdentifier })
    if not row then return end
    local cfg
    for _,horse in pairs(Horses) do if horse.colors[row.model] then cfg = horse.colors[row.model]; break end end
    local entity, ped = NetworkGetEntityFromNetworkId(netId), GetPlayerPed(src)
    if not cfg or entity == 0 or not DoesEntityExist(entity) or NetworkGetEntityOwner(entity) ~= src
        or GetEntityModel(entity) ~= joaat(row.model) or not ped or ped == 0 or #(GetEntityCoords(entity)-GetEntityCoords(ped)) > 40 then return end
    if not StableStorage.Ensure(src,'horse_' .. id,cfg.invLimit) then return end
    local counts = StableStorage.Counts('horse_' .. id)
    if not counts then return end
    horses[id] = { id=id, src=src, owner=identity(c), netId=netId, model=row.model, name=row.name, counts=counts }
end)
RegisterNetEvent('jrs_stables:OpenInventory', function(id)
    local src = tonumber(source)
    id = tonumber(id)
    if id and allowed(src,id,'open') then StableStorage.Open(src,'horse_' .. id,_Up(src,'horseInv') .. ' · ' .. horses[id].name) end
end)
AddEventHandler('jrs_inventory:server:storagePermission', function(src,id,direction,data,respond)
    local horseId = tonumber(tostring(id):match('^jrs:horse_(%d+)$'))
    if not horseId then return end
    if not allowed(tonumber(src),horseId,direction,data) then respond(false,'horse_access_denied',_Up(src,'tooFar')) end
end)
AddEventHandler('jrs_inventory:server:storageTransaction', function(_,id,direction,data)
    local horseId = tonumber(tostring(id):match('^jrs:horse_(%d+)$'))
    local entry = horses[horseId]
    if not entry or type(data) ~= 'table' then return end
    local name = data.kind == 'weapon' and data.weapon and 'weapon:' .. data.weapon or data.item
    if name then entry.counts[name] = math.max(0,(entry.counts[name] or 0) + (direction == 'deposit' and 1 or -1) * (data.kind == 'weapon' and 1 or tonumber(data.amount) or 0)) end
end)
local function cleanup(src)
    for id,entry in pairs(horses) do if entry.src == tonumber(src) then horses[id] = nil end end
end
AddEventHandler('playerDropped',function() cleanup(source) end)
AddEventHandler('jrs_core:server:characterUnloaded',cleanup)
