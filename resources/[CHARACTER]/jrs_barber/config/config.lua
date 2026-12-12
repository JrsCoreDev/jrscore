-- jrs_barber configuration (shared; the global BarberConfig is read by every script).
-- Shared globals (read by other files of this resource): BarberConfig

BarberConfig = {}

BarberConfig.framework = "jrs_core"
BarberConfig.MenuCommand = "barbermenu" --- nil if you don't want a command to open the menu

BarberConfig.NativePrompt = true --- if you want to use a prompt to open the menu

-- Prompt / opening behavior
BarberConfig.PromptKey = 0x760A9C6F -- G
-- Prompt texts follow the player's language (locales/en.lua, locales/ar.lua:
-- barber_prompt_text / barber_prompt_group / barber_prompt_description).
-- Set a string here only to force one text for every language.
BarberConfig.PromptText = nil
BarberConfig.PromptGroupText = nil
BarberConfig.PromptDescription = nil
BarberConfig.PromptShowShopName = true -- show the nearest configured barber name as the title
BarberConfig.PromptDistance = 2.2
BarberConfig.ChairAnimation = true -- normal shop flow: sit first, then open the menu
BarberConfig.ChairTimeout = 8000 -- maximum time allowed to reach the barber chair
BarberConfig.ChairSettleDelay = 700 -- wait until the sit transition is visibly complete

-- jrs_core integration (true/false toggle, same pattern as jrs_archives /
-- jrs_housing). Requires a valid jrs_idcard record before any paid
-- hairstyle purchase goes through (see server/server_purchases.lua).
BarberConfig.JRSIdentityCard = false -- enable only after importing jrs_idcard.sql

-- Server-side guards. Payments are only accepted while the player's ped is within
-- ShopProximity metres of a configured shop (skipped for the free creator flow).
BarberConfig.RequireShopProximity = true
BarberConfig.ShopProximity = 40.0

-- Purchase audit log (table jrs_barber_audit). Rows older than AuditKeepDays are
-- pruned at resource start. A Discord webhook is OPTIONAL and is read ONLY from
-- the server convar `jrs_barber_webhook` (never from shared files, so the URL is
-- never sent to clients). Example in server.cfg:
--   set jrs_barber_webhook "https://discord.com/api/webhooks/..."
BarberConfig.AuditLog = true
BarberConfig.AuditKeepDays = 90

-- Free Edition offers hair, beard and a single hair dye tone.
-- Existing facial appearance data is restored without editing controls.

---- props to nil for Saint-Denis, Blackwater and Valentine Saloon, else please insert props information in order to make the menu works
--- three model possible: p_barberchair01x, p_barberchair02x, p_barberchair03x
BarberConfig.Shops = {
    ["Saint Denis Barber"] = {
        coords = vector3(2656.3066, -1181.0294, 53.2785),
        props = nil
    },

    ["Blackwater Barber"] = {
        coords = vector3(-815.4733, -1367.094, 42.75088),
        props = nil
    },

    ["Rhodes Barber"] = {
        coords = vector3(1350.788, -1381.203, 83.28922),
        props = {
            model = "p_barberchair01x",
            rotation = {
                vector3(0.0, 0.0, 169.46511840820312)
            }
        }
    },
     ["Annesburg Barber"] = {
        coords = vector3(2954.8, 1356.93, 43.65),
        props = {
            model = "p_barberchair01x",
            -- The heading used to be 43.65, copy-pasted from the Z coordinate
            -- above, which left the chair facing an arbitrary direction.
            rotation = {
                vector3(0.0, 0.0, 130.0)
            }
        }
    },
    ["Valentine Barber"] = {
        coords = vector3(-306.51, 812.79, 119.18),
        props = nil
    },

    ["Armadillo Barber"] = {
        coords = vector3(-3668.18, -2598.0, -13.4),
        props = nil

    },


    ["Guarma Barber"] = {
        coords = vector3(1316.075439453125, -6862.5810546875, 48.71921157836914),
        props = nil
    },


}


BarberConfig.Price = {
    hair = 0.25,
    beard = 0.15,
}
