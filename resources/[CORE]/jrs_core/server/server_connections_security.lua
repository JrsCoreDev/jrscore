-- JRS server runtime; sections execute in manifest order.

-- Source section: server/restart_manager.lua
do
JRSRestartManager = JRSRestartManager or {}

local config = Config.RestartManagement or {}
local lastAnnouncementKey = nil
local lastKickKey = nil

local function parseClock(value)
    if type(value) ~= 'string' then return nil end
    local h, m = value:match('^(%d%d?):(%d%d?)$')
    h, m = tonumber(h), tonumber(m)
    if not h or not m or h < 0 or h > 23 or m < 0 or m > 59 then return nil end
    return h * 60 + m
end

local function currentClock()
    local t = os.date('*t')
    local clock = ('%02d:%02d'):format(t.hour, t.min)
    local dateKey = ('%04d-%02d-%02d %s'):format(t.year, t.month, t.day, clock)
    return t.hour * 60 + t.min, clock, dateKey
end

local function inWindow(nowMinutes, window)
    if type(window) ~= 'table' then return false end
    local from = parseClock(window.From or window.from)
    local to = parseClock(window.To or window.to)
    if not from or not to then return false end

    if from <= to then
        return nowMinutes >= from and nowMinutes <= to
    end

    -- Window crosses midnight, e.g. 23:55 -> 00:05.
    return nowMinutes >= from or nowMinutes <= to
end

function JRSRestartManager.IsJoinBlocked()
    if config.Enabled ~= true then return false end
    local nowMinutes = currentClock()

    for _, window in ipairs(config.BlockJoinWindows or {}) do
        if inWindow(nowMinutes, window) then
            return true
        end
    end

    return false
end

function JRSRestartManager.CanJoin()
    return not JRSRestartManager.IsJoinBlocked()
end

function JRSRestartManager.GetStatus()
    local _, clock = currentClock()
    return {
        enabled = config.Enabled == true,
        blocked = JRSRestartManager.IsJoinBlocked(),
        clock = clock,
    }
end

local function announce(message, durationMs)
    if not message or message == '' then return end
    TriggerClientEvent('jrs_core:sendTipNotification', -1, tostring(message), tonumber(durationMs) or 10000)
end

local function kickPlayers()
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        if src then
            DropPlayer(src, tostring(config.KickMessage or 'The server is restarting. Please reconnect in a few minutes.'))
        end
    end
end

CreateThread(function()
    while true do
        if config.Enabled ~= true then
            Wait(5000)
        else
            local _, clock, dateKey = currentClock()

            if config.Debug then
                print(('[jrs_core][restart] time=%s blocked=%s'):format(clock, tostring(JRSRestartManager.IsJoinBlocked())))
            end

            local announcement = config.Announcements and config.Announcements[clock]
            if announcement and lastAnnouncementKey ~= dateKey then
                announce(announcement.Text or announcement.text, announcement.DurationMs or announcement.duration)
                lastAnnouncementKey = dateKey
            end

            local shouldKick = false
            for _, kickTime in ipairs(config.KickTimes or {}) do
                local minutes = parseClock(kickTime)
                local currentMinutes = parseClock(clock)
                if minutes and minutes == currentMinutes then
                    shouldKick = true
                    break
                end
            end

            if shouldKick and lastKickKey ~= dateKey then
                lastKickKey = dateKey
                kickPlayers()
            end

            Wait(5000)
        end
    end
end)

exports('GetRestartStatus', function()
    return JRSRestartManager.GetStatus()
end)
end

-- Source section: server/network_guard.lua
do
local heartbeats = {}
local stalePlayers = {}

local function cfg()
    return Config.NetworkGuard or {}
end

RegisterNetEvent('jrs_core:networkGuard:heartbeat', function()
    local c = cfg()
    if c.Enabled ~= true then return end

    local src = tonumber(source)
    if not src then return end

    heartbeats[src] = GetGameTimer()
    if stalePlayers[src] then
        stalePlayers[src] = nil
        TriggerEvent('jrs_core:networkGuard:stateChanged', src, false)
    end
end)

AddEventHandler('playerDropped', function()
    local src = tonumber(source)
    if not src then return end
    heartbeats[src] = nil
    stalePlayers[src] = nil
end)

CreateThread(function()
    while true do
        local c = cfg()
        if c.Enabled ~= true then
            Wait(5000)
        else
            local now = GetGameTimer()
            local timeout = math.max(5000, tonumber(c.TimeoutMs) or 20000)

            for src, lastSeen in pairs(heartbeats) do
                if GetPlayerName(src) == nil then
                    heartbeats[src] = nil
                    stalePlayers[src] = nil
                elseif (now - lastSeen) > timeout then
                    if not stalePlayers[src] then
                        stalePlayers[src] = true
                        TriggerEvent('jrs_core:networkGuard:stateChanged', src, true)

                        if c.Debug then
                            print(('[jrs_core][network] heartbeat timeout for source %s'):format(src))
                        end

                        if c.KickOnTimeout == true then
                            DropPlayer(src, tostring(c.KickMessage or 'Your network connection stopped responding.'))
                        end
                    end
                end
            end

            Wait(1000)
        end
    end
end)

exports('IsConnectionStale', function(source)
    return stalePlayers[tonumber(source)] == true
end)

exports('GetLastHeartbeatAge', function(source)
    source = tonumber(source)
    local lastSeen = source and heartbeats[source]
    if not lastSeen then return nil end
    return math.max(0, GetGameTimer() - lastSeen)
end)
end

-- Source section: server/connection.lua
do
local CORE_STARTED_AT = os.time()

local function connectionGuardCheckPlayerName(name)
    local guard = Config.ConnectionGuard and Config.ConnectionGuard.PlayerName
    if not guard or guard.Enabled ~= true then return true end

    local value = tostring(name or '')
    local maxLength = math.max(1, tonumber(guard.MaxLength) or 64)
    if #value > maxLength then
        return false, tostring(guard.Message or 'Your player name is not allowed.')
    end

    local lowerValue = string.lower(value)
    for _, pattern in ipairs(guard.RejectPatterns or {}) do
        local needle = string.lower(tostring(pattern or ''))
        if needle ~= '' and string.find(lowerValue, needle, 1, true) then
            return false, tostring(guard.Message or 'Your player name is not allowed.')
        end
    end

    return true
end

local function connectionGuardCheckServerState()
    local restart = Config.RestartManagement
    if restart and restart.Enabled == true and JRSRestartManager and not JRSRestartManager.CanJoin() then
        return false, tostring(restart.ConnectBlockedMessage or 'The server is preparing to restart.')
    end

    local startup = Config.ConnectionGuard and Config.ConnectionGuard.StartupDelay
    if startup and startup.Enabled == true then
        local required = math.max(0, tonumber(startup.Seconds) or 0)
        local elapsed = os.time() - CORE_STARTED_AT
        if elapsed < required then
            local remaining = required - elapsed
            local template = tostring(startup.Message or 'The server is still starting. Please reconnect in %s seconds.')
            local ok, message = pcall(string.format, template, remaining)
            return false, ok and message or template
        end
    end

    return true
end

local function collectPlayerIdentifiers(src)
    local identifiers = {
        steam = nil,
        license = nil,
        discord = nil,
    }

    for _, identifier in ipairs(GetPlayerIdentifiers(src)) do
        if identifier:sub(1, 6) == "steam:" then
            identifiers.steam = identifier
        elseif identifier:sub(1, 8) == "license:" then
            identifiers.license = identifier
        elseif identifier:sub(1, 8) == "discord:" then
            identifiers.discord = identifier
        end
    end

    return identifiers
end

local function hasDuplicateConnection(src, identifiers)
    local currentSource = tonumber(src)

    for _, playerId in ipairs(GetPlayers()) do
        local otherSource = tonumber(playerId)

        if otherSource and otherSource ~= currentSource then
            local otherIdentifiers = collectPlayerIdentifiers(otherSource)
            local sameSteam = identifiers.steam and otherIdentifiers.steam == identifiers.steam
            local sameLicense = identifiers.license and otherIdentifiers.license == identifiers.license

            if sameSteam or sameLicense then
                return true
            end
        end
    end

    return false
end

local function OnPlayerConnecting(name, setKickReason, deferrals)
    local src = source
    local playerIdentifiers = collectPlayerIdentifiers(src)
    local identifiers = playerIdentifiers.steam or playerIdentifiers.license
    deferrals.defer()

    Wait(0)

    local nameAllowed, nameReason = connectionGuardCheckPlayerName(name)
    if not nameAllowed then
        deferrals.done(nameReason)
        return
    end

    local serverReady, serverReason = connectionGuardCheckServerState()
    if not serverReady then
        deferrals.done(serverReason)
        return
    end

    deferrals.update(_UConn('checking_identifiers'))
    Wait(500)

    if not identifiers then
        deferrals.done(_UConn('no_steam_license'))
        return
    end

    if hasDuplicateConnection(src, playerIdentifiers) then
        deferrals.done(_UConn('already_connected'))
        return
    end

    if Config.RequireSteam then
        deferrals.update(_UConn('checking_steam', name))
        Wait(1500)
        if not playerIdentifiers.steam then
            deferrals.done(_UConn('need_steam'))
            return
        end
    end

    if Config.RequireDiscord then
        deferrals.update(_UConn('checking_discord', name))
        Wait(1500)
        if not playerIdentifiers.discord then
            deferrals.done(_UConn('need_discord'))
            return
        end
    end

    deferrals.update(_UConn('checking_bans', name))
    Wait(500)

    local banOk, banRow = pcall(MySQL.single.await,
        'SELECT reason, DATE_FORMAT(date, "%d.%m.%Y") AS date_convert FROM jrs_bans WHERE identifier = ? LIMIT 1',
        { identifiers }
    )
    if banOk and banRow then
        deferrals.done(_UConn('banned', banRow.reason or '', banRow.date_convert or ''))
        return
    end

    local userCheckOk, bannedUserRow = pcall(MySQL.single.await,
        'SELECT banned FROM jrs_users WHERE identifier = ? LIMIT 1',
        { identifiers }
    )
    if userCheckOk and bannedUserRow then
        -- oxmysql can hand back this TINYINT(1) column as a real boolean or as
        -- 0/1 depending on driver path; tonumber(true) is nil so a plain == 1
        -- check would silently let a banned account's connection through.
        local bannedValue = bannedUserRow.banned
        if bannedValue == true or tonumber(bannedValue) == 1 then
            deferrals.done(_UConn('banned_account'))
            return
        end
    end

    local coreOwner = type(jrsCore.IsCoreOwnerIdentifier) == 'function'
        and jrsCore.IsCoreOwnerIdentifier(identifiers) or false

    if Config.Whitelist or Config.WhitelistDiscord then
        deferrals.update(_UConn('checking_whitelist', name))
        local discordId = playerIdentifiers.discord
        local steamId = playerIdentifiers.steam

        if not coreOwner then
            local inWhitelist = false

            -- 1. Check database tables (discord_whitelist and whitelist)
            local queryOk, row = pcall(MySQL.single.await,
                'SELECT identifier FROM jrs_discord_whitelist WHERE identifier = ? OR identifier = ? UNION SELECT identifier FROM jrs_whitelist WHERE identifier = ? OR identifier = ? LIMIT 1',
                { discordId, steamId, discordId, steamId }
            )
            if queryOk and row and row.identifier then
                inWhitelist = true
            end

            -- 2. Check Discord role via jrs_admin export if available
            if not inWhitelist and GetResourceState('jrs_admin') == 'started' then
                local discordTarget = discordId or src
                local ok, roles = pcall(function() return exports.jrs_admin:GetPlayerDiscordRoles(discordTarget) end)
                if ok and type(roles) == 'table' then
                    local allowedWhitelistRoles = {
                        ['1448366257379479674'] = true, -- Whitelist
                        ['1448366261149896735'] = true, -- Activate
                        ['1448365388017701117'] = true, -- Owner
                        ['1448365391343779880'] = true, -- Co Owner
                        ['1448365422771568824'] = true, -- Founder
                        ['1448365433785811006'] = true, -- Developer
                        ['1448365474978205846'] = true, -- Higher Management
                        ['1448365455889662077'] = true, -- High Access
                    }
                    if Config.DiscordWhitelistRole then
                        allowedWhitelistRoles[tostring(Config.DiscordWhitelistRole)] = true
                    end
                    if type(Config.DiscordWhitelistRoles) == 'table' then
                        for _, r in ipairs(Config.DiscordWhitelistRoles) do
                            allowedWhitelistRoles[tostring(r)] = true
                        end
                    end
                    for _, r in ipairs(roles) do
                        if allowedWhitelistRoles[tostring(r)] then
                            inWhitelist = true
                            break
                        end
                    end
                end
            end

            if not inWhitelist then
                deferrals.done(_UConn('not_whitelisted'))
                return
            end

            -- Auto-cache verified player in database for instant future connects
            if inWhitelist and discordId then
                pcall(MySQL.insert, 'INSERT IGNORE INTO jrs_discord_whitelist (identifier, added_by) VALUES (?, ?)', { discordId, 'DiscordRole' })
            end
        end
    end

    local queryUserOk, userResult = pcall(MySQL.single.await,
        'SELECT * FROM jrs_users WHERE identifier = ? LIMIT 1',
        { identifiers }
    )

    if not queryUserOk or not userResult then
        if coreOwner then
            -- Core owners start with the owner group persisted from the very first connect.
            pcall(MySQL.insert.await,
                "INSERT INTO jrs_users (`identifier`, `chars`, `group`) VALUES (?, ?, 'owner')",
                { identifiers, Config.Char_Count }
            )
        else
            pcall(MySQL.insert.await,
                "INSERT INTO jrs_users (`identifier`, `chars`) VALUES (?, ?)",
                { identifiers, Config.Char_Count }
            )
        end
        LoadedUsers[identifiers] = {
            identifier = identifiers,
            group = coreOwner and "owner" or "user",
            chars = Config.Char_Count,
            warnings = 0,
            banned = 0,
            setUsedCharacter = User.setUsedCharacter,
            addCharacter = jrsCore.addCharacter,
            setGroup = User.setGroup,
        }
    elseif not LoadedUsers[identifiers] then
        local dbGroup = userResult.group or "user"
        if coreOwner and dbGroup ~= "owner" then
            -- Repair an outdated database row for a core owner.
            pcall(MySQL.update.await,
                "UPDATE jrs_users SET `group` = 'owner' WHERE identifier = ? AND (`group` IS NULL OR `group` <> 'owner')",
                { identifiers }
            )
            dbGroup = "owner"
        end

        LoadedUsers[identifiers] = {
            identifier = userResult.identifier,
            group = dbGroup,
            chars = tonumber(userResult.chars_override) or tonumber(userResult.chars) or Config.Char_Count,
            warnings = userResult.warnings or 0,
            banned = userResult.banned or 0,
            setUsedCharacter = User.setUsedCharacter,
            addCharacter = jrsCore.addCharacter,
            setGroup = User.setGroup,
        }
    elseif coreOwner then
        LoadedUsers[identifiers].group = "owner"
    end

    -- Do not let the client start character loading until its user object exists.
    deferrals.done()
end

AddEventHandler("playerConnecting", OnPlayerConnecting)
end

-- Source section: server/main.lua
do
RegisterServerEvent('jrscore:getFrom', function()
    local playerSource = source
    local character = jrsCore.GetCharacter(tonumber(playerSource))
    if not character then
        if Config.HudDebug then
            print("^1[jrs_core:HUD] ERROR: Character is not ready for source " .. tostring(playerSource))
        end
        return
    end

    local requestedIdentifier = tostring(character.identifier)
    local requestedCharId = tostring(character.charIdentifier)

    if Config.HudDebug then
        print(("^2[jrs_core:HUD] Request from %s - Gold=%s Money=%s job=%s"):format(
            playerSource,
            tostring(character.gold),
            tostring(character.money),
            tostring(character.job)
        ))
    end

    JRSXP.Get(playerSource, function(levelData)
        if not levelData then return end
        if GetPlayerPing(playerSource) <= 0 then return end

        local activeCharacter = jrsCore.GetCharacter(tonumber(playerSource))
        if not activeCharacter
            or tostring(activeCharacter.identifier) ~= requestedIdentifier
            or tostring(activeCharacter.charIdentifier) ~= requestedCharId then
            return
        end

        if Config.HudDebug then
            print(("^2[jrs_core:HUD] Sending level=%s totalXP=%s progress=%s/%s"):format(
                levelData.level,
                levelData.totalXp,
                levelData.currentXp,
                levelData.requiredXp
            ))
        end

        TriggerClientEvent(
            'jrscore:sett',
            playerSource,
            activeCharacter.money,
            activeCharacter.gold,
            activeCharacter.dirtymoney or 0,
            activeCharacter.job,
            activeCharacter.jobgrade,
            levelData
        )
    end)
end)
end

-- Source section: server/doubleConnection.lua
do
connectedPlayers = connectedPlayers or {}
local Dev = Config.DevMode

local function collectConnectionIdentifiers(src)
    local steamIdentifier = nil
    local licenseIdentifier = nil

    for _, identifier in ipairs(GetPlayerIdentifiers(src)) do
        if identifier:sub(1, 6) == "steam:" then
            steamIdentifier = identifier
        elseif identifier:sub(1, 8) == "license:" then
            licenseIdentifier = identifier
        end
    end

    return steamIdentifier, licenseIdentifier
end

-- Connection rejection is handled only by connection.lua. Tracking the player
-- here after joining prevents a second deferral handler from finishing early.
AddEventHandler("playerJoining", function()
    local src = source
    local steamIdentifier, licenseIdentifier = collectConnectionIdentifiers(src)

    connectedPlayers[src] = {
        steam = steamIdentifier,
        license = licenseIdentifier,
        lastActive = os.time()
    }
end)

AddEventHandler("playerDropped", function(reason)
    local src = source

    if connectedPlayers[src] then
        if Dev then
            print(_U('player_dropped', connectedPlayers[src].steam or connectedPlayers[src].license))
        end
        connectedPlayers[src] = nil
    end
end)

CreateThread(function()
    while true do
        Citizen.Wait(30000)
        for playerId, identifiers in pairs(connectedPlayers) do
            if not GetPlayerName(playerId) then
				if Dev then
					print(_U('removing_inactive', identifiers.steam or identifiers.license))
				end
                connectedPlayers[playerId] = nil
            end
        end
    end
end)

RegisterServerEvent("playerActivity")
AddEventHandler("playerActivity", function()
    local src = source
    if connectedPlayers[src] then
        connectedPlayers[src].lastActive = os.time()
    end
end)
end

