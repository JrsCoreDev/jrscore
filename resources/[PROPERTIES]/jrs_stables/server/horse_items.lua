-- Copyright (c) JRS. Use exact JRS item stacks; authorize consumption once per successful item use.
local tokens = {}
local function identity(c) return tostring(c.identifier) .. ':' .. tostring(c.charIdentifier) end
local function consume(src,kind)
    local token = tokens[src] and tokens[src][kind]
    local user = JRSFramework.getUser(src)
    if not token or token.expires < GetGameTimer() or not user or identity(user.getUsedCharacter) ~= token.owner
        or not StableHorseStorage.Current(src) then return nil end
    tokens[src][kind] = nil
    local item = JRSInventory.ById(src,token.id)
    return item and item.name == token.name and item or nil
end
local function register(kind, name, action, config)
    exports.jrs_inventory:RegisterUsableItem(name,function(data)
        local src = tonumber(data and data.source)
        local user = src and JRSFramework.getUser(src)
        local item = user and (JRSInventory.ById(src,data.itemId) or JRSInventory.Item(src,name))
        if not item or item.name ~= name or not StableHorseStorage.Current(src) then return end
        tokens[src] = tokens[src] or {}
        if tokens[src][kind] and tokens[src][kind].expires >= GetGameTimer() then return end
        if config and config.durability and (tonumber(item.metadata.durability) or config.maxDurability or 100) < (config.durabilityPerUse or 1) then
            exports.jrs_inventory:subItemByID(src,item.id,1)
            JRSFramework.NotifyRightTip(src,_Up(src,'itemBroke'),4000)
            return
        end
        tokens[src][kind] = {id=item.id,name=name,owner=identity(user.getUsedCharacter),expires=GetGameTimer()+45000}
        exports.jrs_inventory:CloseInv(src)
        TriggerClientEvent(action,src,name)
    end)
end
local function durability(src,kind,config)
    local item = consume(src,kind)
    if not item or not config.durability then return end
    local value = (tonumber(item.metadata.durability) or config.maxDurability or 100) - (config.durabilityPerUse or 1)
    if value <= 0 then exports.jrs_inventory:subItemByID(src,item.id,1)
    else
        local metadata = item.metadata
        metadata.durability = value
        exports.jrs_inventory:setMetadata(src,item.id,metadata)
    end
end
for _,name in ipairs(Config.horseFood) do register('food',name,'jrs_stables:FeedHorse') end
register('brush',Config.horsebrush.item,'jrs_stables:BrushHorse',Config.horsebrush)
register('lantern',Config.lantern.item,'jrs_stables:UseLantern',Config.lantern)
if Config.flamingHooves.active then register('hooves',Config.flamingHooves.item,'jrs_stables:FlamingHooves',Config.flamingHooves) end
RegisterNetEvent('jrs_stables:RemoveItem',function(name)
    local src = tonumber(source)
    local token = tokens[src] and tokens[src].food
    if not token or token.name ~= name then return end
    local item = consume(src,'food')
    if item then exports.jrs_inventory:subItemByID(src,item.id,1) end
end)
RegisterNetEvent('jrs_stables:HorseBrushDurability',function() durability(tonumber(source),'brush',Config.horsebrush) end)
RegisterNetEvent('jrs_stables:LanternDurability',function() durability(tonumber(source),'lantern',Config.lantern) end)
RegisterNetEvent('jrs_stables:FlamingHoovesDurability',function()
    if Config.flamingHooves.active then durability(tonumber(source),'hooves',Config.flamingHooves) end
end)
AddEventHandler('playerDropped',function() tokens[tonumber(source)] = nil end)
AddEventHandler('jrs_core:server:characterUnloaded',function(src) tokens[tonumber(src)] = nil end)
