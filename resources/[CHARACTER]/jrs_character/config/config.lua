-- jrs_core Character configuration
-- All editable settings are kept in this file.

Config = {}
Config.Debug = false

-- Character aging system.
-- In playtime mode, the character keeps the age calculated from the date of
-- birth when it is created. Every HoursPerYear hours played with that specific
-- character adds one year. Time is saved per character in the database.
Config.AgingMode = 'playtime'

-- 24 hours played = 1 year aged. A character created at the minimum age
-- reaches the first "Early Grey" stage (30) after 288 hours played and
-- "Elder" (60) after 1008 hours - a slow background effect that stays
-- reachable over a real character's active lifetime instead of never
-- showing up. The previous value (100) needed 1200+ hours just to see the
-- first grey hair.
Config.HoursPerYear = 24
Config.AgingSaveIntervalMinutes = 5

-- No character may be created younger than this. Enforced both client-side
-- (immediate feedback in the creator) and server-side (authoritative).
Config.MinimumAge = 18

-- The world's own date. Red Dead Redemption 2's story runs through 1899, so a
-- character's age is measured from this date and NOT from the real-world clock.
--
-- Before this existed, ages were computed against os.date(), which is why the
-- live database holds birth years like 2008 and 1990 - a player had to type a
-- modern date to pass the minimum-age check, and the ID card then printed a
-- year that could not exist in this setting.
--
-- Changing the year re-dates the whole server: every age is (WorldDate.year -
-- birth year), so raising it ages everyone by the difference. Birth years are
-- stored as entered and are never rewritten.
Config.WorldDate = {
    year  = 1899,
    month = 6,
    day   = 1,
}

-- Nobody may claim to have been born before this. Purely a sanity bound for the
-- creator's date picker and the server's validation; it also stops a birth year
-- of 0001 producing an 1898-year-old character.
Config.EarliestBirthYear = 1790

-- Character vitals applied after selecting or respawning a character.
-- The creator changes the player model while loading appearance, and RedM can
-- leave the new ped with the temporary selector ped's low health/stamina.
Config.SpawnVitals = {
    Enabled = true,

    -- Fill both the outer bars and the inner cores.
    FillHealth = true,
    FillHealthCore = true,
    FillStamina = true,
    FillStaminaCore = true,

    Health = 600,
    HealthCore = 100,
    Stamina = 100.0,
    StaminaCore = 100,

    -- Repeat briefly because appearance/metabolism resources may finish loading
    -- during the first second after the ready event.
    ReapplyDelaysMs = { 0, 200, 700, 1200 },

    ApplyOnCharacterSelect = true,
    ApplyAfterDeathRespawn = true,

    -- Some death scripts fire their respawn event just before the replacement
    -- ped becomes alive. Wait only for a real living ped; never revive a corpse.
    DeathRespawnAliveWaitMs = 15000,
    DeathRespawnPollMs = 100,
}


-- Wake-up animation played when a living character enters the game world.
-- It is skipped for characters that are still dead.
Config.SpawnAnimation = {
    Enabled = true,

    Dictionary = 'script_rc@bch2@leadout@rsc_6',
    Name = 'wakeup_slow_charles',
    Duration = -1,
    Flag = 0,

    BlendInSpeed = 1.0,
    BlendOutSpeed = 1.0,
    LoadTimeoutMs = 10000,

    -- Existing and newly-created characters both use the same final spawn path.
    ApplyOnCharacterSelect = true,

    -- The built-in jrs_core revive routes already use this wake-up animation too.
    ApplyAfterDeathRespawn = true,

    -- Time the character spends in the sleeping/wake-up animation before controls are returned.
    -- Gives ample time for low-end PCs (slow HDDs/CPUs) to stream all textures, face and clothes.
    WakeUpTimeMs = 7000,
    FadeInDelayMs = 2000,
    EnsureComponentsTimeoutMs = 12000,
}


-- New-character city selection book.
-- Each city can be enabled or disabled independently with Enabled = true/false.
-- Keep at least one city enabled so a new character always has a valid spawn.
-- Starter outfit: what a NEW character wears when the creator did not send
-- real clothes (and what an old character with an empty clothes row gets once).
-- Each style is { category = { model = <1-based index in jrs_clothing's
-- ClothingAssets[sex][category]>, texture = <1-based variant index> } }.
-- The server validates every entry against jrs_clothing's asset tables and drops
-- entries that do not exist or have no variants (those would render nothing).
-- The basic starter outfit has NO hat (no hats/headwear in any style).
-- One style is picked per character (by character id). Per-city overrides:
--   Cities = { rhodes = { Male = { {...} }, Female = { {...} } } }
Config.StarterOutfit = {
    Enabled = false, -- New characters receive only explicitly selected clothing.
    Male = {
        { shirts_full = { model = 2, texture = 1 }, pants = { model = 1, texture = 1 }, boots = { model = 2, texture = 1 } },
        { shirts_full = { model = 3, texture = 2 }, pants = { model = 3, texture = 1 }, boots = { model = 3, texture = 1 } },
        { shirts_full = { model = 4, texture = 1 }, pants = { model = 4, texture = 2 }, boots = { model = 4, texture = 1 }, vests = { model = 2, texture = 1 } },
        { shirts_full = { model = 5, texture = 1 }, pants = { model = 1, texture = 2 }, boots = { model = 5, texture = 1 } },
        { shirts_full = { model = 2, texture = 2 }, pants = { model = 3, texture = 2 }, boots = { model = 2, texture = 2 }, suspenders = { model = 1, texture = 1 } },
    },
    Female = {
        { shirts_full = { model = 1, texture = 1 }, skirts = { model = 1, texture = 1 }, boots = { model = 1, texture = 1 } },
        { shirts_full = { model = 2, texture = 1 }, pants = { model = 1, texture = 1 }, boots = { model = 2, texture = 1 } },
        { shirts_full = { model = 3, texture = 1 }, skirts = { model = 2, texture = 1 }, boots = { model = 3, texture = 1 }, vests = { model = 1, texture = 1 } },
        { shirts_full = { model = 4, texture = 2 }, pants = { model = 2, texture = 1 }, boots = { model = 4, texture = 1 } },
    },
    Cities = {},
}

Config.SpawnBook = {
    Title = 'Choose Your Beginning',
    Subtitle = 'Every trail begins somewhere.',
    SelectLabel = 'Begin in %s',
    PageLabel = 'Page %s of %s',

    -- Arabic copy for the book. Any field left out falls back to the English.
    -- Each city below carries its own Ar block the same way.
    Ar = {
        Title = (JRS_AR.text_54fc27eef1513d31),
        Subtitle = (JRS_AR.text_97f9a062c98bd1a4),
        SelectLabel = (JRS_AR.text_4fe582b1d37ac95a),
        PageLabel = (JRS_AR.text_173acdc218baefc8),
    },

    -- The book already contains a city image for every page. Enable this only
    -- when you also want the game camera to move to the city while browsing.
    PreviewWorld = false,

    Cities = {
        {
            Enabled = true,
            Key = 'rhodes',
            Name = 'Rhodes',
            Tagline = 'A warm southern town surrounded by red soil and fields.',
            Region = 'Lemoyne',
            Climate = 'Warm and humid',
            Economy = 'Farming and commerce',
            Danger = 'Moderate',
            Description = 'Rhodes sits between farms, plantations and long country roads. It suits characters who prefer a quieter town with easy routes toward Saint Denis, the bayou and the eastern frontier.',
            Image = 'img/spawn_cities/rhodes.png',
            Ar = {
                Name = (JRS_AR.text_ed60870aa50dc62b),
                Tagline = (JRS_AR.text_4e3273ade7d6c78f),
                Region = (JRS_AR.text_ca37fb5d4acfc611),
                Climate = (JRS_AR.text_06af64271e755f4c),
                Economy = (JRS_AR.text_caa4d0e59169373d),
                Danger = (JRS_AR.text_722d16529f10447a),
                Description = (JRS_AR.text_4d3d34809fe8421e),
            },
            CameraCoords = vector3(1302.20, -1298.40, 91.50),
            CameraTarget = vector3(1231.80, -1276.50, 76.00),
            CameraFov = 45.0,
            SpawnCoords = vector3(1231.84, -1276.56, 76.02),
            SpawnHeading = 145.0,
        },
        {
            Enabled = true,
            Key = 'saint_denis',
            Name = 'Saint Denis',
            Tagline = 'A crowded industrial port where fortunes rise and fall.',
            Region = 'Lemoyne',
            Climate = 'Humid city coast',
            Economy = 'Industry and shipping',
            Danger = 'High',
            Description = 'Saint Denis is the largest and most developed city in the region. Its docks, factories, markets and crowded streets offer opportunity, but crime and social inequality are never far away.',
            Image = 'img/spawn_cities/saint_denis.png',
            Ar = {
                Name = (JRS_AR.text_c838a503cd2f6c32),
                Tagline = (JRS_AR.text_fc39b73c962ae9a6),
                Region = (JRS_AR.text_ca37fb5d4acfc611),
                Climate = (JRS_AR.text_823bbaa520243e09),
                Economy = (JRS_AR.text_38cc7d1503d1acdf),
                Danger = (JRS_AR.text_9b1851a47d04b3a1),
                Description = (JRS_AR.text_b71a95338bc4d0e8),
            },
            CameraCoords = vector3(2561.39, -1196.94, 55.27),
            CameraTarget = vector3(2575.39, -1199.94, 57.27),
            CameraFov = 50.0,
            SpawnCoords = vector3(2562.541, -1202.153, 52.91567),
            SpawnHeading = 88.36,
        },
        {
            Enabled = true,
            Key = 'blackwater',
            Name = 'Blackwater',
            Tagline = 'A prosperous lakeside city standing between two eras.',
            Region = 'West Elizabeth',
            Climate = 'Mild lakeside',
            Economy = 'Banking and commerce',
            Danger = 'Low',
            Description = 'Blackwater is orderly, wealthy and rapidly modernizing. It is a strong starting point for merchants, professionals and travelers who want access to the Great Plains and western trade routes.',
            Image = 'img/spawn_cities/blackwater.png',
            Ar = {
                Name = (JRS_AR.text_f03ad637a657f469),
                Tagline = (JRS_AR.text_1f26ff6ad246d37c),
                Region = (JRS_AR.text_339f130c4d19c1ff),
                Climate = (JRS_AR.text_85bd4466d7cf3934),
                Economy = (JRS_AR.text_e51a55f8e1a8b757),
                Danger = (JRS_AR.text_23f05e2b7f3392d3),
                Description = (JRS_AR.text_8b452fe4d2c3df41),
            },
            CameraCoords = vector3(-796.39, -1329.94, 44.27),
            CameraTarget = vector3(-804.02, -1260.20, 45.79),
            CameraFov = 44.0,
            SpawnCoords = vector3(-793.4255, -1330.698, 42.64374),
            SpawnHeading = 91.10,
        },
        {
            Enabled = true,
            Key = 'armadillo',
            Name = 'Armadillo',
            Tagline = 'A harsh desert settlement built for stubborn survivors.',
            Region = 'New Austin',
            Climate = 'Hot and dry',
            Economy = 'Frontier trade',
            Danger = 'High',
            Description = 'Armadillo is isolated, dusty and unforgiving. Its streets carry the feeling of the old frontier, making it suitable for outlaws, drifters and characters seeking a difficult beginning far from civilization.',
            Image = 'img/spawn_cities/armadillo.png',
            Ar = {
                Name = (JRS_AR.text_f4351fca26d2221f),
                Tagline = (JRS_AR.text_564f59b66fff171a),
                Region = (JRS_AR.text_3f4db6fe8b02a8f2),
                Climate = (JRS_AR.text_cf3a074cec0f63a9),
                Economy = (JRS_AR.text_a8384bdd609de826),
                Danger = (JRS_AR.text_9b1851a47d04b3a1),
                Description = (JRS_AR.text_c9a544cec33bda27),
            },
            CameraCoords = vector3(-3646.41, -2619.23, -12.62),
            CameraTarget = vector3(-3666.02, -2602.20, -12.79),
            CameraFov = 70.0,
            SpawnCoords = vector3(-3647.277, -2618.289, -14.57223),
            SpawnHeading = 8.36,
        },
        {
            Enabled = true,
            Key = 'strawberry',
            Name = 'Strawberry',
            Tagline = 'A secluded mountain town of timber, rivers and cold air.',
            Region = 'West Elizabeth',
            Climate = 'Cool mountain valley',
            Economy = 'Logging and tourism',
            Danger = 'Low',
            Description = 'Strawberry is a small settlement hidden among forests and steep mountains. It offers a peaceful beginning for hunters, lumber workers and travelers who prefer wilderness over crowded streets.',
            Image = 'img/spawn_cities/strawberry.png',
            Ar = {
                Name = (JRS_AR.text_b35743e205132019),
                Tagline = (JRS_AR.text_1f84fd7617f085fd),
                Region = (JRS_AR.text_339f130c4d19c1ff),
                Climate = (JRS_AR.text_be47db21a289f048),
                Economy = (JRS_AR.text_f9de25bfe825e081),
                Danger = (JRS_AR.text_23f05e2b7f3392d3),
                Description = (JRS_AR.text_9517f23b57cdcd49),
            },
            CameraCoords = vector3(-1786.40, -385.20, 180.20),
            CameraTarget = vector3(-1815.80, -418.20, 159.50),
            CameraFov = 45.0,
            SpawnCoords = vector3(-1815.78, -418.17, 159.53),
            SpawnHeading = 61.0,
        },
    }
}


-- Optional automatic visual and movement effects based on the character's
-- playtime age. These effects are runtime-only: the player's original hair,
-- beard and face selections are never overwritten in the database.
Config.AgingEffects = {
    Enabled = true,

    -- Show the automatic grey hair / wrinkles on selector preview peds too.
    PreviewInCharacterSelector = true,

    -- Some dependent resources reload the saved barber appearance immediately
    -- after the character-ready event. During this short window, verify the
    -- equipped hair tint and repair it without waiting for the playtime save.
    RuntimeEnforcement = {
        Enabled = true,
        SpawnDurationMs = 5000,
        CheckIntervalMs = 500,
    },

    -- Each effect can be disabled independently.
    Hair = {
        Enabled = true,
        Categories = {
            hair = true,
            hairstabble = true,
            hair_bonnet = true,
        }
    },

    Beard = {
        Enabled = true,
        Categories = {
            beard = true,
            beardstabble = true,
            beards_complete = true,
            beards_chin = true,
            beards_chops = true,
            beards_mustache = true,
        }
    },

    Wrinkles = {
        Enabled = true,
    },

    Movement = {
        Enabled = true,
        -- When false, the movement penalty is suspended while mounted or in a vehicle.
        ApplyWhileMounted = false,
    },

    -- Gradual ageing, Red Dead Online style. While Enabled, this replaces the
    -- Stages list below. Wrinkle texture/opacity and movement blend smoothly
    -- year by year between keyframes; hair and beard step one grey shade darker
    -- -> lighter at each keyframe age (palette shades cannot be blended).
    -- No HairTint/BeardTint on a keyframe = the player's own colour stays.
    -- Hair palette greys: 145 salt & pepper, 148 charcoal, 152 steel,
    -- 156 silver, 160 aged grey, 161 white. Wrinkle textures: 1..24 (game's
    -- mp_u_faov_ageing_000..023, light -> deep).
    Gradual = {
        Enabled = true,
        Keyframes = {
            { Age = 30, WrinkleTexture = 1,  WrinkleOpacity = 0.05, MovementRate = 1.00 },
            { Age = 35, WrinkleTexture = 3,  WrinkleOpacity = 0.15, MovementRate = 1.00 },
            { Age = 40, WrinkleTexture = 5,  WrinkleOpacity = 0.25, MovementRate = 1.00, HairTint = 145, BeardTint = 145 },
            { Age = 45, WrinkleTexture = 7,  WrinkleOpacity = 0.35, MovementRate = 0.99, HairTint = 148, BeardTint = 148 },
            { Age = 50, WrinkleTexture = 10, WrinkleOpacity = 0.45, MovementRate = 0.97, HairTint = 152, BeardTint = 152 },
            { Age = 55, WrinkleTexture = 13, WrinkleOpacity = 0.55, MovementRate = 0.95, HairTint = 156, BeardTint = 156 },
            { Age = 60, WrinkleTexture = 16, WrinkleOpacity = 0.65, MovementRate = 0.92, HairTint = 160, BeardTint = 160 },
            { Age = 70, WrinkleTexture = 20, WrinkleOpacity = 0.80, MovementRate = 0.88, HairTint = 161, BeardTint = 161 },
            { Age = 80, WrinkleTexture = 24, WrinkleOpacity = 0.90, MovementRate = 0.85, HairTint = 161, BeardTint = 161 },
        },
    },

    -- Used only when Gradual.Enabled = false.
    -- Ranges must not overlap. Hair/beard tint values use the RedM hair palette.
    -- Pure white and silver/grey shades only:
    -- 160 = Aged Gray / Silver-White.
    -- 161 = Pure White.
    -- Characters below age 50 keep their 100% natural chosen hair and beard color.
    Stages = {
        {
            Label = 'Grey Hair',
            MinAge = 50,
            MaxAge = 59,
            HairTint = 160,
            BeardTint = 160,
            WrinkleTexture = 5,
            WrinkleOpacity = 0.35,
            MovementRate = 0.95,
        },
        {
            Label = 'Elder White',
            MinAge = 60,
            MaxAge = nil,
            HairTint = 161,
            BeardTint = 161,
            WrinkleTexture = 12,
            WrinkleOpacity = 0.65,
            MovementRate = 0.88,
        },
    }
}

Config.startScale = true

-- Character re-selection is intentionally admin-only.
-- Normal players have no command or keybind that can unload the active character.
Config.CharacterSwitch = {
	enabled = false,
	command = nil
}

Config.SteamIds = {
    -- Optional account-specific height overrides belong in your private configuration.
}

Config.spawnGroups = {
	{
		playerPos = {x = 1086.067, y = 1720.671, z = 381.985},
		char1 = {x = 1072.090, y = 1719.825, z = 380.288, h = 267.333},
		char2 = {x = 1072.830, y = 1722.740, z = 380.327, h = 260.172},
		char3 = {x = 1073.194, y = 1725.436, z = 380.288, h = 247.672},
		char4 = {x = 1074.259, y = 1727.795, z = 380.287, h = 239.175},
		camStart = {x = 1080.800, y = 1722.200, z = 382.100, h = 85.0, f = 44.0},
		camSwitch = {
			[1] = {x = 1076.980, y = 1720.360, z = 381.920, h = 90.195},
			[2] = {x = 1077.814, y = 1721.645, z = 382.006, h = 78.192},
			[3] = {x = 1077.187, y = 1723.270, z = 381.948, h = 60.121},
			[4] = {x = 1077.931, y = 1725.059, z = 381.910, h = 50.252}
		}
	}
}

Config.TimeToRespawn = 50 -- Second
Config.RespawnCoords = {
	[1] = {x = -284.560, y = 805.924, z = 119.286}, -- Valentine
	[2] = {x = 2722.40, y = -1233.59, z = 51.14}, -- Saint Denis
	[3] = {x = 2943.74, y = 1334.19, z = 43.19}, -- Annesburg
	[4] = {x = -1803.78, y = -430.77, z = 159.72}, -- Strawberry
	[5] = {x = -870.71, y = -1283.67, z = 45.24}, -- Blackwater
	[6] = {x = -3664.89, y = -2618.44, z = -14.00}, -- Armandillo
	[7] = {x = 1370.02, y = -1310.32, z = 78.31}, -- Rhodes
	[8] = {x = -1318.50, y = 2463.07, z = 310.48}, -- SnowLoc
	[9] = {x = 1335.76, y = -7025.03, z = 53.60}, -- Guarma
	[10] = {x = 366.85, y = 1464.64, z = 179.61}, -- Fort Wallace
}


Config.ModelNames = {
	male = "mp_male",
	female = "mp_female"
}

Config.CreatorCam = {
	heading = -83.32,
	z = 121.305,
	zoom = 50.0,
	start = {x = 1620.171, y = 835.350, z = 122.302, heading = 61.874},
	pitch = -10.0,
	rotateStep = 6.0,
	zoomStep = 5.0,
	zMin = 119.100,
	zMax = 123.300,
	zStep = 0.05,
}


-- Integrated creator and selector settings.
Config.Creator = {}

Config.Creator.framework = 'jrs_core'
Config.Creator.jrs_clothing = true
Config.Creator.LoadSkinCommand = "mc" -- Reload the saved jrs_core creator appearance
-- Mandatory identity fields (validated on the SERVER, not only in the UI):
--   RequireNickname: nickname 2-25 characters (name charset + digits allowed).
--   RequireLore:     character story 10-400 characters.
-- Typed errors: nickname_required / lore_required / lore_too_short (en + ar toasts).
Config.Creator.RequireNickname = true
Config.Creator.RequireLore = true
-- false (default) = a new character starts from the standard BASE default look
-- (default skin, black hair/beard/mustache colour). true = roll a random starting
-- face once per creator start (code path kept, off by owner decision).
Config.Creator.RandomStartLook = false
-- Poses the creator page can pick through the creatorGetPoses / creatorSetPose callbacks
-- (controls are UI-only: no key can change the pose). 'default' = back to the idle stance.
-- An entry is either { scenario = 'NAME' } or { dict = 'animdict', anim = 'clip' } (looped).
-- Scenario / clip names are NOT verified in game: edit this list freely, the page reads it.
Config.Creator.Poses = {
    { key = 'default',   label = 'Default',   ar = (JRS_AR.text_b2981dfb94c9f4de) },
    { key = 'waiting',   label = 'Waiting',   ar = (JRS_AR.text_4d1a2a150d29d2ca),     scenario = 'WORLD_HUMAN_STAND_WAITING' },
    { key = 'impatient', label = 'Impatient', ar = (JRS_AR.text_ad35edaf07fc343d), scenario = 'WORLD_HUMAN_STAND_IMPATIENT' },
    { key = 'relaxed',   label = 'Relaxed',   ar = (JRS_AR.text_6d75df12dd3bc096),     dict = 'script_common@tailor_shop@camp', anim = 'idle_v1' },
}
Config.Creator.DevMode = false -- Disabled: developer selector shortcuts are not exposed to players
-- After Play, cover the spawn with the same look as jrs_loadingscreen
-- (its video, frame and progress bar) instead of a black screen.
Config.Creator.SelectorLoadingScreen = true
-- false = keep the loading look but skip the video (lighter for weak PCs).
Config.Creator.SelectorLoadingVideo = true
-- How long Play waits for the server before going back to the selector.
-- Slow PCs / connections need more than the old 15 seconds.
Config.Creator.SelectTimeoutMs = 45000
Config.UseCharSelectRoom = false -- The old Moonshine room is no longer used.

-- Dynamic player lighting for Character Creator & Clothing/Barber menus (same concept as jrs_pets)
Config.Creator.Lighting = {
    enabled = true,
    color = { r = 255, g = 230, b = 195 }, -- Natural warm studio tone (RGB)
    intensity = 2.0,        -- Central omnidirectional light on player (same as pets script: 1.0 - 2.5)
    frontIntensity = 1.4,   -- Front key light for face (under hat brim), chest, and clothing
    range = 4.5,            -- Light sphere radius in meters around the player
    heightOffset = 1.0,     -- Height above player feet (torso/chest level)
    frontOffset = 0.6,      -- Distance in front of player for direct clothing illumination
    selectorIntensity = 15.0, -- Character selection scene light (for selectorLampObj)
}

function CreatorDebug(...)
    if Config.Debug == true then
        print(...)
    end
end

-- Character Selector & Creator Room Settings
-- Character previews and creation both use the creation building.
Config.Creator.CharSelect = {
    interior = 0,
    playerSpawn = { coords = vector3(-558.5060302734375, -3781.050048828125, 238.60), heading = 93.2 },
    imaps = { 183712523, -1699673416, 1679934574 },
    interior_sets = {},
    camera = {
        coords = vector3(-561.8157, -3780.966, 239.0805),
        target = vector3(-558.5269, -3780.8443, 238.8380),
        fov = 30.0,
    },
    pedslots = {},
}
for slot = 1, 6 do
    Config.Creator.CharSelect.pedslots[slot] = {
        coords = vector3(-558.5060302734375, -3781.050048828125 + (slot - 1) * 1.0, 238.60),
        heading = 93.2,
    }
end
-- JRS creation scene.
Config.Creator.CreationScene = {
    playerSpawn = {
        coords = { x = -558.5060302734375, y = -3781.050048828125, z = 238.60 },
        heading = 93.2,
    },
    imaps = { 183712523, -1699673416, 1679934574 },
    interior_sets = {},
    interior = 0,
    camera = {
        coords = vector3(-561.8157, -3780.966, 239.0805),
        target = vector3(-558.5269, -3780.8443, 238.8380),
        fov = 30.0,
    },
}
-- How many characters a player may create.
--
-- Resolved in this order, each step overriding the one before it:
--   1. default                      - the number every player starts with
--   2. users.chars from jrs_core    - only while useCoreLimit is true
--   3. role[<group>]                - per rank
--   4. identifier[<steam:...>]      - per player, wins over everything
-- The result is never below 1.
--
-- default and jrs_core's Config.Char_Count are deliberately kept at the same
-- number. With useCoreLimit = true jrs_core supplies the live value, so that is
-- the one players actually get; default is what applies if the jrs_core user
-- object is not available yet. Change BOTH together, or they will disagree the
-- first time a player connects before jrs_core has loaded them.
--
-- Lowering the number never deletes anything: a player who already has more
-- characters than the limit keeps them and simply cannot create another.
--
-- Granting one player an extra slot: run  addchar <playerId> 2  in the console.
-- That is stored in users.chars_override and survives changes to the default,
-- and it only works while useCoreLimit is true. Set useCoreLimit = false to
-- ignore jrs_core entirely and drive everything from this file instead - then
-- extra slots go in role/identifier below and addchar stops applying.
Config.Creator.Slots = {
    useCoreLimit = true, -- Use users.chars/chars_override managed by jrs_core
    default = 1,         -- Characters a player starts with (match jrs_core Config.Char_Count)

    -- Per-rank slot counts. Empty = every rank uses the value above.
    -- Every account, including staff, is capped at one character.
    --   role = { owner = 3, admin = 2 },
    role = {
    },

    -- Per-player slot counts. Wins over role and default.
    --   identifier = { ['license:YOUR_LICENSE_IDENTIFIER'] = 2 },
    identifier = {
    },

    -- Hard ceiling for any resolved value (core, role or identifier override).
    -- Cannot exceed the number of selector ped slots (Config.Creator.CharSelect.pedslots).
    -- Identifier overrides accept ANY of the player's identifiers (steam:, license:,
    -- discord:, fivem: ...), compared case-insensitively. Other resources read the result with
    -- exports.jrs_character:GetCharacterSlots(source) or
    -- exports.jrs_character:GetCharacterSlotsForIdentifier(identifier).
    max = 6,
}

Config.Creator.PedPermission = {
    default = false,  -- true = access to ped models, false = no access
    
    role = {
        superadmin = false,
        admin = false,
    },
    
    identifier = {
    }
}

Config.Creator.CharacterDeletion = {
    enabled = true,           -- true = deletion enabled, false = no one can delete
    restrictToRoles = true,   -- players buy deletion from the pausemenu store (character_delete); staff below keep the free button
    
    -- If restrictToRoles = true, only these roles can delete characters
    role = {
        owner = true,
        superadmin = true,
        admin = true,
        mod = true,
        server_owner = true,
        full_access = true,
    },
    
    -- Specific players who can always delete (overrides role)
    identifier = {
    }
}

Config.Creator.Commands = {
    deleteCharacter = {
        enabled = true,              -- Enable/disable the command
        command = "deletechar",       -- Command name: /deletechar [charidentifier]
        allowedRoles = {
            "owner",
            "superadmin",
            "admin",
            "mod",
            "server_owner",
            "full_access",
        },
        allowedIdentifiers = {
        }
    },
    
    -- "Second Chance" command - Reopen character customization menu for a player
    secondChance = {
        enabled = true,
        command = "secondchance",     -- Command name: /secondchance [playerid]
        allowedRoles = {
            "owner",
            "superadmin",
            "admin",
            "mod",
            "server_owner",
            "full_access",
        },
        allowedIdentifiers = {
        }
    }
}

-- ============================================================================
-- Server-side features. Everything below is read by server/server.lua
-- only; this file is a shared script, so NEVER put secrets (webhook URLs,
-- tokens) in it - the client can read it.
-- ============================================================================

-- Name / identity rules enforced on the server when a character is created.
Config.Creator.Identity = {
    minLength = 2,              -- per name part (first / last), in characters
    maxLength = 25,
    maxWords = 3,               -- words allowed inside ONE name part (e.g. "Mary Ann")
    allowLatin = true,          -- A-Z plus accented Latin letters
    allowArabic = true,
    allowDigits = false,
    allowMixedScripts = false,  -- Latin and Arabic letters inside the same word
    allowedPunctuation = "-'",  -- besides letters and single spaces
    maxRepeatedChars = 3,       -- "Aaaaa" is rejected when more than 3 identical chars repeat
    autoCapitalize = true,      -- "john" -> "John" (Latin words only)

    nicknameMaxLength = 50,
    occupationMaxLength = 80,
    requireOccupation = false,

    -- Words that may not appear in names, nickname, occupation or lore.
    -- Matching ignores case, accents/diacritics, spaces/punctuation between letters
    -- and common leetspeak digits (0->o 1->i 3->e 4->a 5->s 7->t).
    bannedWords = {},           -- e.g. { 'admin', 'moderator', 'hitler' }
    bannedMode = 'word',        -- 'word' (whole words, safe for common names) or 'substring' (strict)
    checkBannedIn = { 'firstname', 'lastname', 'nickname', 'occupation', 'lore' },

    -- 'none'    no uniqueness check
    -- 'account' same first+last name may not exist twice on one account
    -- 'global'  first+last name must be unique among all active characters
    uniqueness = 'global',
}

-- Deleting a character hides it immediately (selector, slot count, selection,
-- appearance reads) but keeps every row for graceDays so an admin can restore it
-- with /charrestore. Delete hooks (jrs_inventory cleanup, ...) and the
-- characterDeleted events run only when the grace period ends (or on /charpurge).
-- graceDays = 0 or enabled = false -> old behaviour: delete immediately.
Config.Creator.SoftDelete = {
    enabled = true,
    graceDays = 7,
    purgeIntervalMinutes = 30,
}

-- Every appearance save snapshots the PREVIOUS appearance first; the newest
-- `keep` snapshots per character are retained. Admin: /charhistory, /charrollback.
Config.Creator.AppearanceHistory = {
    enabled = true,
    keep = 5,                   -- 1..50
    coalesceSeconds = 30,       -- legacy single-table saves within this window share one snapshot
}

-- Structured audit log of create / delete / restore / switch / appearance-save /
-- rollback. Console lines are JSON; no IP addresses, tokens or webhook URLs.
Config.Creator.Audit = {
    console = true,
    database = true,            -- table jrs_character_audit
    retentionDays = 90,         -- 0 = keep forever

    -- Optional Discord webhook. OFF by default. The URL is NEVER stored here:
    -- put it in server.cfg with  set jrs_character_webhook "https://discord.com/api/webhooks/..."
    -- (use `set`, never `setr`, otherwise it is replicated to clients).
    webhook = {
        enabled = false,
        convar = 'jrs_character_webhook',
        username = 'JRS Character',
        events = { 'character_create', 'character_delete', 'character_restore', 'character_purge',
                   'appearance_rollback', 'character_switch' },
    },
}

-- Payload limits applied to every client supplied table.
Config.Creator.Limits = {
    maxJsonBytes = 262144,
    maxDepth = 12,
    maxNodes = 20000,
    maxStringLength = 8192,
}

-- New admin commands. All are restricted commands (need  command.<name>  ACE)
-- AND check the ACE below. Console (source 0) is always allowed.
--   add_ace group.admin command.charrestore allow
--   add_ace group.admin jrs_character.restore allow
Config.Creator.AdminCommands = {
    listDeleted = { enabled = true, command = 'chardeleted',  ace = 'jrs_character.restore'  },
    restore     = { enabled = true, command = 'charrestore',  ace = 'jrs_character.restore'  },
    purge       = { enabled = true, command = 'charpurge',    ace = 'jrs_character.purge'    },
    history     = { enabled = true, command = 'charhistory',  ace = 'jrs_character.rollback' },
    rollback    = { enabled = true, command = 'charrollback', ace = 'jrs_character.rollback' },
    slots       = { enabled = true, command = 'charslots',    ace = 'jrs_character.slots'    },
}
-- Extra ACE that allows /deletechar and /secondchance in addition to the existing role lists.
Config.Creator.LegacyCommandAce = {
    deleteCharacter = 'jrs_character.deletechar',
    secondChance = 'jrs_character.secondchance',
}

-- Character selector options.
Config.Selector = {
    -- Send the jrs_idcard photo (URL or small data image) of each character to the selector.
    ShowIdPhoto = true,
}

-- Studio Lighting Setup for Character Creator / Customization
Config.Creator.Lighting = {
    enabled = true,
    color = { r = 255, g = 248, b = 240 }, -- Crisp neutral-warm studio tone (RGB)
    intensity = 7.5,                         -- Overall body ambient illumination
    frontIntensity = 6.5,                    -- Upper body & face key light
    lowerIntensity = 5.5,                    -- Lower body & legs/boots fill light
    range = 6.5,                             -- Light reach in meters
    heightOffset = 0.85,                     -- Main light height offset
    frontOffset = 0.9,                       -- Front light distance in meters
}

-- Compatibility alias used by the existing runtime code.
CreatorConfig = Config.Creator
