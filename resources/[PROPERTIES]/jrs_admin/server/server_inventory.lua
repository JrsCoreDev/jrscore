local A = Admin
local H = A.handlers
local context = { sourceResource = "jrs_admin" }
local function success(ok, why)
    if ok ~= true then
        A.fail(tostring(why or "inventory_rejected"))
    end
end
local function callbackResult(invoke)
    local done, result, reason = false, false, nil
    invoke(function(ok, why)
        result = ok
        reason = why
        done = true
    end)
    local untilAt = GetGameTimer() + 15000
    while not done and GetGameTimer() < untilAt do
        Wait(10)
    end
    if not done then
        A.fail("operation_timeout")
    end
    success(result, reason)
end
H.inventory = function(src, target)
    TriggerClientEvent("jrs_admin:client:close", src)
    success(exports.jrs_inventory:OpenPlayerInventoryAdmin(src, target))
end
H.give_item = function(_, target, v)
    A.number(v.amount, 1, AdminConfig.MaxItemAmount, true)
    local ok, why = exports.jrs_inventory:addItem(target, v.item, v.amount, {}, context)
    success(ok, why)
end
H.give_weapon = function(_, target, v)
    callbackResult(function(cb)
        exports.jrs_inventory:createWeaponOwned(target, v.weapon, {}, {}, cb, context)
    end)
end
H.remove_item = function(_, target, v)
    local item = exports.jrs_inventory:getItemById(target, v.itemId)
    if not item then
        A.fail("item_not_found")
    end
    local ok, why = exports.jrs_inventory:subItemByID(target, v.itemId, v.amount, context)
    success(ok, why)
end
H.clear_items = function(_, target)
    local character = A.character(target).charIdentifier
    local snapshot = {}
    for _, item in pairs(exports.jrs_inventory:getUserInventoryItems(target) or {}) do
        snapshot[#snapshot + 1] =
            { id = item.itemId or item.id or item.mainid, count = tonumber(item.count) or 0 }
    end
    for _, item in ipairs(snapshot) do
        if A.character(target).charIdentifier ~= character then
            A.fail("character_changed")
        end
        if item.count > 0 then
            local ok, why = exports.jrs_inventory:subItemByID(target, item.id, item.count, context)
            success(ok, why)
        end
    end
end
H.clear_weapons = function(_, target)
    local character = A.character(target).charIdentifier
    local weapons = exports.jrs_inventory:getWeaponsMe(target) or {}
    for _, weapon in pairs(weapons) do
        if A.character(target).charIdentifier ~= character then
            A.fail("character_changed")
        end
        callbackResult(function(cb)
            exports.jrs_inventory:subWeapon(target, weapon.id, cb, context)
        end)
    end
end
H.give_money = function(_, target, v)
    A.number(v.amount, 0.01, AdminConfig.MaxMoneyAmount, false)
    success(A.core().addMoney(target, v.currency == "gold" and 1 or 0, v.amount))
end
for _, currency in ipairs({ "cash", "gold" }) do
    H["clear_" .. currency] = function(_, target)
        local char = A.character(target)
        local amount = tonumber(currency == "gold" and char.gold or char.money) or 0
        if amount > 0 then
            success(A.core().removeMoney(target, currency == "gold" and 1 or 0, amount))
        end
    end
end
H.give_horse = function(_, target, v)
    local resource = AdminConfig.HorseResource
    if GetResourceState(resource) ~= "started" then
        A.fail("integration_unavailable")
    end
    local catalog = (LoadResourceFile(resource, "config/horses.lua") or ""):lower()
    local models = {}
    for model in catalog:gmatch("[\"'](a_c_horse_[%w_]+)[\"']") do
        models[model] = true
    end
    if not models[v.model:lower()] then
        A.fail("unknown_model")
    end
    local char = A.character(target)
    local id = MySQL.insert.await(
        "INSERT INTO player_horses (identifier,charid,name,model,gender,captured) VALUES (?,?,?,?,?,0)",
        {
            char.identifier,
            char.charIdentifier,
            v.name,
            v.model:lower(),
            v.sex == "female" and "female" or "male",
        }
    )
    if not id then
        A.fail("operation_failed")
    end
end
H.give_wagon = function(_, target, v)
    if GetResourceState(AdminConfig.WagonResource) ~= "started" then
        A.fail("integration_unavailable")
    end
    local ok, result = pcall(function()
        return exports[AdminConfig.WagonResource]:GrantWagon(target, v.model, v.name)
    end)
    if not ok or result ~= true then
        A.fail("integration_unavailable")
    end
end
