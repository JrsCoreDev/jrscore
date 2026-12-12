Config = {}

Config.WinnerPickTime = 100 -- Minutes. Deadline persists across resource/server restarts.
Config.TicketPrice = 5.00
Config.LimitTickets = true
Config.MaxTickets = 3 -- Per character, per draw.
Config.UseStartAmount = true
Config.StartAmount = 10.00 -- Added once, when the first ticket is purchased.
Config.AnnounceWinner = true
Config.AnnounceIfNoWinner = true

Config.InteractionDistance = 2.0
Config.ServerDistance = 3.0 -- Server validates purchases/claims at the station.
Config.InteractionKey = 0xCEFD9220 -- E
Config.ActionCooldown = 1500 -- Milliseconds; also protected by an operation lock.
Config.StatusCooldown = 1000
Config.StatusRefresh = 10 -- Seconds; only while this menu is open.
Config.LotteryBlips = true
Config.BlipSprite = 'blip_shop_train'
Config.BlipScale = 0.2
Config.CreateNPC = true
Config.NpcModel = 'u_f_m_tumgeneralstoreowner_01'
Config.NpcSpawnDistance = 80.0
Config.NpcDespawnDistance = 120.0
Config.ModelLoadTimeout = 5000
Config.LotteryStations = {
    { name = 'Blackwater', coords = vector3(-808.30, -1292.35, 43.66), heading = 269.78 },
    { name = 'Valentine', coords = vector3(-291.42, 784.18, 119.29), heading = 26.07 },
    { name = 'Rhodes', coords = vector3(1311.66, -1312.31, 76.79), heading = 327.44 },
    { name = 'Saint Denis', coords = vector3(2531.12, -1202.20, 53.68), heading = 272.05 }
}

