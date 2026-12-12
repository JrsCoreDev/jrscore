-- jrs_barber: looks domain.
local Runtime = JRSBarber.Server

--- Current look of the CALLER (restore on spawn / revive). Third value onward
--- keep the shape older callers expect.
Callback.register('jrs_barber:GetCurrentHairs', function(source)
    if not JRSBarberGuard.Throttle(source, 'gethairs', 200) then return {}, 0, {}, {}, false, {} end
    if not Runtime.DatabaseReady() then return {}, 0, {}, {}, false, {} end
    local charid = GetCharIdentifier(source)
    if not charid then return {}, 0, {}, {}, false, {} end

    local ok, row = pcall(MySQL.single.await, [[
        SELECT hairstyle, outfit_id, overlays, permanentoverlay FROM jrs_barber WHERE charid = ? LIMIT 1
    ]], { charid })
    if ok and row then
        return JRSBarberDecode(row.hairstyle), tonumber(row.outfit_id) or 0,
            JRSBarberDecode(row.overlays), JRSBarberDecode(row.permanentoverlay), true, {}
    end

    local okSkin, skinRow = pcall(MySQL.single.await,
        'SELECT skinPlayer FROM jrs_characters WHERE charidentifier = ? LIMIT 1', { charid })
    local skin = okSkin and skinRow and JRSBarberDecode(skinRow.skinPlayer) or {}
    return {}, 0, {}, {}, false, BarberCore.LegacyOverlaySkin(skin)
end)

--- Look of one of the caller's own characters (character-select previews).
Callback.register('jrs_barber:GetCurrentHairsOnCharacter', function(source, charid)
    if not JRSBarberGuard.Throttle(source, 'getchar', 100) then return {}, 0, {}, {} end
    if not Runtime.DatabaseReady() then return {}, 0, {}, {} end
    charid = tonumber(charid)
    if not charid or not OwnsCharacter(source, charid) then return {}, 0, {}, {} end

    local ok, row = pcall(MySQL.single.await, [[
        SELECT hairstyle, outfit_id, overlays, permanentoverlay FROM jrs_barber WHERE charid = ? LIMIT 1
    ]], { charid })
    if not ok or not row then return {}, 0, {}, {} end
    return JRSBarberDecode(row.hairstyle), tonumber(row.outfit_id) or 0,
        JRSBarberDecode(row.overlays), JRSBarberDecode(row.permanentoverlay)
end)

Callback.register('jrs_barber:GetCurrentOverlays', function(source, requestedCharid)
    if not JRSBarberGuard.Throttle(source, 'getoverlays', 100) then return {}, {} end
    if not Runtime.DatabaseReady() then return {}, {} end
    local charid = tonumber(requestedCharid)
    if charid and not OwnsCharacter(source, charid) then return {}, {} end
    charid = charid or tonumber(GetCharIdentifier(source))
    if not charid then return {}, {} end

    local ok, row = pcall(MySQL.single.await,
        'SELECT overlays, permanentoverlay FROM jrs_barber WHERE charid = ? LIMIT 1', { charid })
    if not ok or not row then return {}, {} end
    return JRSBarberDecode(row.overlays), JRSBarberDecode(row.permanentoverlay)
end)

