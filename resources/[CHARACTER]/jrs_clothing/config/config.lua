-- jrs_clothing configuration (shared; the global ClothingConfig is read by every script).
-- Shared globals (read by other files of this resource): ClothingConfig, JRSClothingDebug

ClothingConfig = {}

ClothingConfig.Debug = false      -- extra diagnostic output through JRSClothingDebug (F8 / server console)
ClothingConfig.DevMode = false    -- activate the dev category
ClothingConfig.GoreBodies = false -- activate the gore bodies category, false is recommended
ClothingConfig.SmartBodyFit = true -- NPC clothes automatically put on the body they were made for (see client/clothing/smart_body.lua)
ClothingConfig.Instance = true   -- if true, players will be put in a separate routing bucket when in a shop (invisible to others)

-- Dynamic player lighting (studio setup with upper/lower body illumination)
ClothingConfig.Lighting = {
    enabled = true,
    color = { r = 255, g = 248, b = 240 }, -- Crisp neutral-warm studio tone (RGB)
    intensity = 7.5,                         -- Central omnidirectional studio fill light
    frontIntensity = 6.5,                    -- Front key light for face, chest, and clothing
    lowerIntensity = 5.5,                    -- Lower body fill light for pants, chaps, and boots
    range = 6.5,                             -- Light sphere radius in meters around the player
    heightOffset = 0.85,                     -- Main light height offset
    frontOffset = 0.9,                       -- Distance in front of player for direct clothing illumination
}

-- Filter NPC assets (assets with drawable) from the menu
-- ⚠️ WARNING: Changing this value requires a database wipe of jrs_clothing SQL, otherwise there will be problems
-- true = NPC assets will be filtered out
-- false = NPC assets will be available in the menu
ClothingConfig.FilterNPCAssets = false
-- Smart body fit: the NPC upper body is only used when the player's skin
-- texture is one NPC bodies also use (otherwise forearms/hands look patchy).
-- true = always use the NPC upper body anyway.
ClothingConfig.SmartBodyUpperAnySkin = false

-- Law-enforcement clothing access.
-- false = sheriff/deputy/marshal/Pinkerton/army/badge clothing is hidden and blocked.
-- true  = law-enforcement and army clothing is available normally.
ClothingConfig.LawClothing = {
    Enabled = false,

    -- Entire component categories that are considered law-only.
    BlockedCategories = {
        "badges",
    },

    -- NPC source names used by Red Dead law-enforcement assets.
    PedKeywords = {
        "police",
        "sheriff",
        "sherriff",
        "deput",
        "marshal",
        "marshall",
        "ambientlaw",
        "dispatchlaw",
        "lawman",
        "lawtarget",
        "lawcamp_",
        "_law_",
        "pinlaw",
        "leadofficer",
        "revenueagent",
        "pinkerton",
        "edgarross",
        "miltonandrews",
        "archerfordham",
        "agent_hixon",
        -- Army uniforms: US Army officer and the ex-Confederate greys/kepis.
        -- The generic words match no stock ped yet; they cover add-on packs.
        "captainmonroe",
        "exconfed",
        "army",
        "soldier",
        "military",
        "cavalry",
    },

    -- A few law-camp peds are not officers and must stay usable.
    PedExceptions = {
        "prisoner",
    },

    -- MP/shop-item names that identify law-only pieces.
    HashNameKeywords = {
        "STDPOLICE",
        "_BADGE_",
        "SHERIFF",
        "DEPUTY",
        "MARSHAL",
        "MARSHALL",
        "ARMY",
        "SOLDIER",
        "MILITARY",
        "CAVALRY",
        "KEPI",
    },
}

ClothingConfig.framework = "jrs_core"

ClothingConfig.MenuCommand = nil --- /openmenu removed 11-04; nil if you don't want a command to open the menu
ClothingConfig.NativePrompt = true     -- if you want to use the native prompt instead of the interaction menu
ClothingConfig.OutfitItem = "jrs_outfit"  ---- Outfit item, set to nil to disable outfit items entirely
ClothingConfig.OutfitItemPrice = 0.50       ---- Fixed price for the dollar button that buys an outfit item

-- Outfit modification pricing behavior
-- true = Pay full outfit price + modification cost
-- false = Pay only the modification cost
ClothingConfig.ModifyOutfitFullPrice = true

ClothingConfig.LoadClothesCommand = "loadclothes"
ClothingConfig.ClothesManagement = {
    Command = "ClothesManagement", --- nil or Command to open the clothes management menu
    Keybind = 0x70,                 --(default F1) nil or keybind must be from https://learn.microsoft.com/en-us/windows/win32/inputdev/virtual-key-codes
    GetNakedKeybind = nil,         -- off 11-04: F2 belongs to jrs_pets. Use /getnaked (or set a key, e.g. 0x71 = F2)
    -- The old F3 character-switch key was removed: jrs_character only opens the selector in-game for admins.
}

ClothingConfig.SingleItemCategory = { ---- Category that will not be in the outfit but in single items `[itemname] = {category1, category2}`
    ["jewelry_rings_right"] = { "jewelry_rings_right" },
    ["coats_heavy"] = { "coats_heavy" },

}

ClothingConfig.JobLocked = { --- categories that will shows up only to specified jobs in shops `[category] = {{"job1", grade}, {"job2", grade}}`
    ["jewelry_rings_right"] = { { "jeweler", 2 }, { "jeweler2", 2 } },
    ["jewelry_rings_left"] = { { "jeweler", 2 }, { "jeweler2", 2 } },
    ["jewelry_bracelets"] = { { "jeweler", 2 }, { "jeweler2", 2 } },
}

-- jrs_core integrations (true/false toggle, same pattern as jrs_archives /
-- jrs_housing). Requires a valid jrs_idcard record before any paid
-- outfit purchase/modification goes through (see server/callbacks.lua).
ClothingConfig.JRSIdentityCard = false -- enable only after importing jrs_idcard.sql

-- ---------------------------------------------------------------------------
-- Outfits, cart and pricing
-- ---------------------------------------------------------------------------

-- Maximum number of saved outfits one character may own (0 = unlimited).
-- Enforced on the server when a new outfit is saved; the NUI only displays it.
ClothingConfig.MaxSavedOutfits = 12

-- Outfit name rules (counted in characters, not bytes, so Arabic names work).
ClothingConfig.OutfitNameMinLength = 2
ClothingConfig.OutfitNameMaxLength = 32

-- Discounts applied by the SERVER when it prices a purchase. The NUI shows the
-- same numbers (shared/clothing/pricing.lua) but never decides them.
-- Percentages add up, then are capped by MaxPercent.
ClothingConfig.Discounts = {
    Enabled = true,
    SalePercent = 0,                -- store-wide sale, e.g. 10 = 10% off every piece
    Bulk = {                        -- {minimum changed pieces, percent}; the best matching tier wins
        { 3, 5 },
        { 5, 10 },
    },
    Jobs = {                        -- percent by job name (tailors, staff discount, ...)
        -- tailor = 20,
    },
    MaxPercent = 50,
}

-- Per-player limits applied on the server (token bucket: burst, then steady rate).
-- interval = minimum milliseconds between calls once the burst is used up.
ClothingConfig.RateLimits = {
    Read    = { burst = 12, interval = 150 },   -- list / read callbacks
    Write   = { burst = 4,  interval = 600 },   -- save / buy / rename / delete / equip
    Event   = { burst = 6,  interval = 300 },   -- small fire-and-forget net events
    Bridge  = { burst = 30, interval = 60 },    -- every call through the generic callback bridge
    Sync    = { burst = 6,  interval = 150 },   -- jrs_clothes:updateclothes
}

-- Purchase audit log (table jrs_clothing_audit). Webhook URL is read from
-- server/clothing/server_config.lua only and is never sent to clients.
ClothingConfig.Audit = {
    Enabled = true,
    KeepDays = 120,      -- rows older than this are pruned at resource start (0 = keep forever)
}

-- Client-side NUI behaviour
ClothingConfig.UI = {
    TileColumnsPerPage = 40,   -- numbered style tiles shown per page in the item grid
    ToastMs = 3200,
}

--**********************************************************************************************
-- *                         TEMPERATURE/METABOLISM SYSTEM                                      *
-- *********************************************************************************************

-- Clothing temperature protection values
-- Configure which clothing categories provide warmth/cold protection
-- Values: "warm" (provides heat), "cold" (provides cooling), "neutral" (no effect)
ClothingConfig.ClothingTemperature = {
    -- Warm clothing (protection against cold)
    ["coats"] = "warm",
    ["coats_closed"] = "warm",
    ["ponchos"] = "warm",
    ["cloaks"] = "warm",
    ["vests"] = "warm",
    ["shirts_full"] = "neutral",
    ["gloves"] = "warm",
    ["boots"] = "warm",
    ["chaps"] = "warm",

    -- Cold/Light clothing (protection against heat)
    ["skirts"] = "cold",

    -- Neutral (no temperature effect)
    ["pants"] = "neutral",
    ["hats"] = "neutral",
    ["masks"] = "neutral",
    ["eyewear"] = "neutral",
}

-- Temperature protection levels by item count
-- warm_count: number of warm items equipped
-- Returns: protection level (0 = none, 1 = light, 2 = medium, 3 = heavy)
ClothingConfig.TemperatureProtection = {
    cold = { -- Protection against cold
        [0] = 0,  -- No protection
        [1] = 1,  -- Light protection (1 warm item)
        [2] = 1,  -- Light protection (2 warm items)
        [3] = 2,  -- Medium protection (3 warm items)
        [4] = 2,  -- Medium protection (4 warm items)
        [5] = 3,  -- Heavy protection (5+ warm items)
    },
    heat = { -- Protection against heat
        [0] = 0,  -- No protection
        [1] = 1,  -- Light protection (1 cold item)
        [2] = 2,  -- Medium protection (2 cold items)
        [3] = 3,  -- Heavy protection (3+ cold items)
    }
}

--[[
    ClothingConfig.Shops Structure:

    Simple (Free Camera):
    ["Shop Name"] = vector3(x, y, z)

    Advanced (Fixed Camera):
    ["Shop Name"] = {
        shopCoords = vector3(x, y, z),
        camera = {
            coords = vector3(x, y, z),    -- Position de la caméra
            rotation = vector3(x, y, z),   -- Rotation de la caméra (optionnel)
            fov = 40.0,                     -- Field of view (optionnel, défaut: 40.0)
            pointAt = vector3(x, y, z)      -- Point où la caméra regarde (optionnel)
        }
    }
]]


-- Legacy catalogue settings are kept only for compatibility.
-- The clothing shop no longer opens a book: pressing G fades and moves the player directly to the fitting room.
ClothingConfig.BookAnimation = {
    Enabled = false,
    Model = `mp001_s_mp_catalogue01x_store`,
    Scene = "script@ambient@shop@CATALOG_PLAYER",
    EnterPlaylist = "PBL_ENTER",
    ForwardOffset = 0.82, -- temporary catalogue distance in front of the player
    HeightOffset = 1.02, -- catalogue height above the animation-scene origin
    HeadingOffset = 180.0,
    FadeAtProgress = 0.78, -- begin the fade while the catalogue is visibly open
    MaxVisibleDuration = 6500, -- never keep the player stuck in the book scene
    FinishDelay = 120, -- tiny hold while screen is already fading
    Timeout = 7500, -- hard safety timeout
    FadeDuration = 420,
    RoomSettleDelay = 180, -- collision/camera settle before fading back in
}

-- Only Valentine (and any shop with teleport = true, e.g. Strawberry) teleports to a dedicated fitting room.
-- In all other shops, the player customizes in-place right where they stand without any teleportation.
ClothingConfig.TeleportOnlyValentine = true

-- Fitting room for Valentine Tailor
ClothingConfig.ValentineFittingRoom = vector4(-329.31, 775.11, 120.63, 294.79)
ClothingConfig.DefaultFittingRoom = nil

ClothingConfig.Shops = {
    ["Saint Denis Tailor"] = {
        shopCoords = vector3(2554.636, -1170.411, 53.68349),
        teleport = false,
    },
    ["Blackwater Tailor"] = {
        shopCoords = vector3(-761.98, -1292.61, 43.885),
        teleport = false,
    },
    ["Tumbleweed Tailor"] = {
        shopCoords = vector3(-5514.65, -2965.27, -0.61),
        teleport = false,
    },
    ["Rhodes Tailor"] = {
        shopCoords = vector4(1322.520, -1291.683, 77.024, 326.610),
        fittingRoom = vector4(1323.954, -1287.900, 77.019, 154.591),
        exitCoords = vector4(1322.520, -1291.683, 77.024, 326.610),
        teleport = true,
    },
    ["Valentine Tailor"] = {
        shopCoords = vector3(-328.16, 774.82, 117.64),
        fittingRoom = vector4(-329.31, 775.11, 120.63, 294.79),
        exitCoords = vector4(-328.16, 774.82, 117.64, 10.0),
        teleport = true,
    },
    -- Strawberry has no tailor building: G inside the general store moves the
    -- player into its dressing room (door 94437577 at -1792.04, -392.70).
    ["Strawberry Tailor"] = {
        shopCoords = vector3(-1791.30, -390.90, 160.33),
        fittingRoom = vector4(-1792.24, -394.19, 160.33, 352.5),
        exitCoords = vector4(-1791.30, -390.90, 160.33, 172.5),
        teleport = true,
    },
    ["Guarma Tailor"] = {
        shopCoords = vector3(1318.79, -6865.12, 49.73),
        teleport = false,
    },
    ["Annesburg Tailor"] = {
        shopCoords = vector3(2944.82, 1329.72, 44.25),
        teleport = false,
    },
    ["Armadillo Tailor"] = {
        shopCoords = vector3(-3658.21, -2625.20, -13.55),
        teleport = false,
    },
}

-- Fitting room door locks configuration
-- Allows locking tailor dressing room doors cleanly with an on/off toggle.
ClothingConfig.DoorLocks = {
    Enabled = true, -- Master toggle: true to enable door locking, false to turn off
    Doors = {
        ["Rhodes Tailor"] = {
            enabled = true, -- Toggle for this specific door (true = active, false = disabled)
            hash = 2432590327, -- Door Hash (0x90FB2427)
            model = -1005172683,
            coords = vector3(1322.375, -1290.780, 76.011),
            heading = 334.820,
            locked = true, -- true = locked, false = unlocked
        },
    }
}

ClothingConfig.Removecategories = { ---- Modify the F1 menu to remove categories
    head = {
        "hats", "masks", "eyewear", "headwear", "face_props",
        "hat_accessories", "masks_large"
    },
    neck = {
        "neckties", "neckwear", "neckerchiefs"
    },
    torso = {
        "coats", "coats_heavy", "coats_closed", "cloaks", "ponchos",
        "vests", "suspenders", "overalls_full", "shirts_full_overpants",
        "unionsuits_full", "overalls_modular_uppers"
    },
    shirts = {
        "shirts_full", "lduvmjua_0x2b388a05"
    },
    legs = {
        "pants", "pants_accessories", "spats", "belts", "skirts"
    },
    feet = {
        "boot_accessories", "chaps", "boots", "aprons"
    },
    hands = {
        "gloves"
    },
    weapons = {
        "gunbelts", "holsters_right", "holsters_knife", "loadouts",
        "holsters_left", "holsters_crossdraw", "holsters_center",
        "gunbelt_accs", "holsters_quivers", "ammo_pistols"
    },
    accessories = {
        "jewelry_necklaces", "gloves", "belts", "neckwear",
        "neckerchiefs", "neckties", "accessories", "jewelry_earrings",
        "jewelry_bracelets", "aprons", "gauntlets", "chaps",
        "satchels", "jewelry_rings_left", "wrist_bindings",
        "belt_buckles", "badges", "jewelry_rings_right",
        "ankle_bindings", "mbbwboia_0x42e8f927", "pants_accessories",
        "coat_accessories", "armor"
    }
}

ClothingConfig.Price = {
    -- Male Head Categories
    ["hats"] = 1.25,
    ["masks"] = 2.50,
    ["eyewear"] = 0.75,
    ["headwear"] = 1.00,
    ["face_props"] = 0.50,
    ["hat_accessories"] = 0.35,
    ["masks_large"] = 3.00,

    -- Male Upper Categories
    ["coats"] = 3.50,
    ["shirts_full"] = 1.20,
    ["lduvmjua_0x2b388a05"] = 1.20,
    ["vests"] = 1.00,
    ["suspenders"] = 0.40,
    ["unionsuits_full"] = 1.10,
    ["overalls_full"] = 1.50,
    ["shirts_full_overpants"] = 1.30,
    ["cloaks"] = 2.50,
    ["overalls_modular_uppers"] = 1.30,
    ["coats_closed"] = 3.50,
    ["outfits"] = 4.50,
    ["coats_heavy"] = 4.50,
    ["ponchos"] = 2.00,

    -- Male Lower Categories
    ["pants"] = 1.50,
    ["overalls_modular_lowers"] = 1.20,
    ["dresses"] = 2.50,
    ["skirts"] = 1.80,
    ["unionsuit_legs"] = 1.10,

    -- Male Feet Categories
    ["boots"] = 2.25,
    ["boot_accessories"] = 0.50,
    ["spats"] = 0.75,

    -- Male Accessories Categories
    ["neckerchiefs"] = 0.40,
    ["neckties"] = 0.50,
    ["gloves"] = 0.75,
    ["belts"] = 1.20,
    ["accessories"] = 0.60,
    ["badges"] = 0.50,
    ["satchels"] = 2.00,
    ["neckwear"] = 0.50,
    ["jewelry_necklaces"] = 3.50,
    ["jewelry_rings"] = 2.50,
    ["vest_accessories"] = 0.50,
    ["hair_accessories"] = 0.40,
    ["aprons"] = 0.75,
    ["coat_accessories"] = 0.50,
    ["chaps"] = 1.75,
    ["pants_accessories"] = 0.50,
    ["armor"] = 5.00,
    ["jewelry_bracelets"] = 2.00,
    ["wrist_bindings"] = 0.50,
    ["gauntlets"] = 1.25,
    ["ankle_bindings"] = 0.50,
    ["belt_buckles"] = 0.85,
    ["jewelry_rings_right"] = 2.50,
    ["jewelry_rings_left"] = 2.50,
    ["satchel_straps"] = 0.75,
    ["jewelry_earrings"] = 1.80,

    -- Male Weapons Categories
    ["gunbelts"] = 2.75,
    ["holsters_right"] = 1.50,
    ["holsters_knife"] = 1.00,
    ["loadouts"] = 4.00,
    ["holsters_left"] = 1.50,
    ["holsters_crossdraw"] = 1.50,
    ["holsters_center"] = 1.50,
    ["gunbelt_accs"] = 0.75,
    ["holsters_quivers"] = 1.75,
    ["ammo_pistols"] = 1.25,

    -- Female Specific Categories (adding only those not already included above)
    ["capes"] = 2.50,
    ["shawls"] = 1.20,
    ["corsets"] = 1.80,
    ["chemises"] = 1.10,
    ["knickers"] = 0.65,
    ["stockings"] = 0.40,
    ["nbtudvja_0x53b67599"] = 1.20,
    ["cnvfyaba_0xd7ae0d03"] = 1.50,
    ["gjrbmoma_0xcb39a6f4"] = 1.50,
    ["pnyvpusa_0x44f4c713"] = 1.50,
    ["ogoolgaa_0xecd61654"] = 1.50,
    ["gnuusvra_0x7024af8b"] = 1.50,
    ["oacpqvda_0x41292b6f"] = 1.50,
    ["ywkywwvb_0xe93b9f1b"] = 1.50,
    ["mbbwboia_0x42e8f927"] = 0.65,

    -- Other categories from wearablecategories
    ["hairs"] = 1.00,

    -- Bodies categories
    ["bodies_upper"] = 0, -- These are typically free as they're part of character creation
    ["bodies_lower"] = 0

    -- dev categories are not priced since they're dev-only
}

--- !!!! Changing the table below could result in stability issues, proceed at your own risk !!!! -----
ClothingConfig.EssentialsCategories = { -- Categories that will not be removed when changing clothes, and not be saved when creating an outfit
    "bodies_upper",
    "bodies_lower",
    "heads",
    "hair",
    "hair_bonnet",
    "beard",
    "teeth",
    "eyes",
    "beards_chin",
    "beards_chops",
    "beards_mustache",
    "beards_complete",
}
