-- JRS shared configuration: progression, economy, character services and notifications.

-- Source section: config/economy.lua
do
-- ============================================================================
-- jrs_core — CENTRALIZED MASTER ECONOMY CONFIGURATION
-- ============================================================================
-- All scripts should reference this central matrix for item prices, job base
-- payouts, money sinks, economic tiers, and anti-exploit threshold multipliers.
-- ============================================================================

Config = Config or {}
Config.Economy = Config.Economy or {}

-- Core Economic System Enable Flag
Config.Economy.Enabled = true

-- Master Scarcity Multipliers (1899 Realism & Scarcity Philosophy)
-- Payouts routed through getCoreApi().AddReward(...) or AddJobXP(...) use these multipliers.
-- Everyday activities pay in modest cents; wealth accumulation is deliberate and hard-earned.
Config.Economy.RewardMultiplier = 0.70   -- Gameplay cash payouts scaled to 35%
Config.Economy.GoldMultiplier   = 0.50   -- Gold rewards scaled to 50%
Config.Economy.XpMultiplier     = 1.00   -- XP progression multiplier
Config.Economy.MinReward        = 0.05   -- Floor minimum for fractional earnings (5 cents)

-- Default Store Sell Margin (Prevents Shop Arbitrage)
-- Players selling items back to stores/butchers receive between 35% and 45% of buying value
Config.Economy.DefaultSellMargin = 0.40

-- ============================================================================
-- 1. ECONOMIC TIERS & HOURLY EARNING TARGETS (1899 Cents Scale)
-- ============================================================================
Config.Economy.Tiers = {
    [1] = { name = "Tier 1: Survival",     minHourly = 4.00,   maxHourly = 9.00,   targetPer10Min = 1.00 },
    [2] = { name = "Tier 2: Established",  minHourly = 12.00,  maxHourly = 25.00,  targetPer10Min = 3.00 },
    [3] = { name = "Tier 3: Professional", minHourly = 30.00,  maxHourly = 55.00,  targetPer10Min = 7.00 },
    [4] = { name = "Tier 4: End Game",     minHourly = 65.00,  maxHourly = 120.00, targetPer10Min = 15.00 },
}

-- ============================================================================
-- 2. MASTER ITEM PRICE CATALOG (Centralized Store & Crafting Reference)
-- ============================================================================
-- Everyday survival items cost mere cents, keeping basic needs accessible.
-- Durable weapons and luxury assets remain expensive goals.
Config.Economy.ItemPrices = {
    -- Food & Consumables (Pennies & Cents)
    ["bread"]               = { buy = 0.20,  sell = 0.08, category = "Food" },
    ["stew"]                = { buy = 0.45,  sell = 0.18, category = "Food" },
    ["canned_beans"]        = { buy = 0.25,  sell = 0.10, category = "Food" },
    ["salted_meat"]         = { buy = 0.50,  sell = 0.20, category = "Food" },
    ["cooked_meat"]         = { buy = 0.70,  sell = 0.28, category = "Food" },

    -- Drinks (Accessible Cents)
    ["water"]               = { buy = 0.10,  sell = 0.04, category = "Drinks" },
    ["consumable_coffee"]   = { buy = 0.20,  sell = 0.08, category = "Drinks" },
    ["beer"]                = { buy = 0.35,  sell = 0.12, category = "Drinks" },
    ["wine"]                = { buy = 1.25,  sell = 0.50, category = "Drinks" },
    ["whiskey"]             = { buy = 2.00,  sell = 0.80, category = "Drinks" },
    ["moonshine"]           = { buy = 4.50,  sell = 2.00, category = "Drinks" },

    -- Medical Supplies
    ["bandage"]             = { buy = 0.40,  sell = 0.15, category = "Medical" },
    ["health_tonic"]        = { buy = 1.50,  sell = 0.60, category = "Medical" },
    ["miracle_tonic"]       = { buy = 3.50,  sell = 1.40, category = "Medical" },
    ["snake_oil"]           = { buy = 1.80,  sell = 0.70, category = "Medical" },
    ["revive_medicine"]     = { buy = 5.00,  sell = 2.00, category = "Medical" },

    -- Tools & Equipment (Balanced Initial Investments)
    ["pickaxe"]             = { buy = 5.50,  sell = 2.00, category = "Tools" },
    ["axe"]                 = { buy = 4.50,  sell = 1.60, category = "Tools" },
    ["fishing_rod"]         = { buy = 7.50,  sell = 2.80, category = "Tools" },
    ["bucket"]              = { buy = 1.50,  sell = 0.50, category = "Tools" },
    ["wateringccan"]        = { buy = 2.25,  sell = 0.80, category = "Tools" },
    ["lockpick"]            = { buy = 12.00, sell = 4.00, category = "Tools" },

    -- Ammunition (Cents per Box)
    ["ammo_revolver"]       = { buy = 0.35,  sell = 0.12, category = "Ammunition" },
    ["ammo_pistol"]         = { buy = 0.35,  sell = 0.12, category = "Ammunition" },
    ["ammo_repeater"]       = { buy = 0.35,  sell = 0.12, category = "Ammunition" },
    ["ammo_rifle"]          = { buy = 0.40,  sell = 0.15, category = "Ammunition" },
    ["ammo_shotgun"]        = { buy = 0.40,  sell = 0.15, category = "Ammunition" },

    -- Weapons (Official RDO Catalogue Prices)
    ["weapon_revolver_cattleman"] = { buy = 50.00,  sell = 20.00, category = "Weapons" },
    ["weapon_revolver_schofield"] = { buy = 192.00, sell = 75.00, category = "Weapons" },
    ["weapon_repeater_carbine"]   = { buy = 90.00,  sell = 36.00, category = "Weapons" },
    ["weapon_repeater_winchester"]= { buy = 348.00, sell = 140.00,category = "Weapons" },
    ["weapon_rifle_boltaction"]   = { buy = 216.00, sell = 85.00, category = "Weapons" },
    ["weapon_shotgun_doublebarrel"]= { buy = 185.00,sell = 75.00, category = "Weapons" },

    -- Farming Seeds & Inputs (Cents)
    ["cornseed"]           = { buy = 0.08,  sell = 0.03, category = "Farming" },
    ["wheat_seed"]          = { buy = 0.10,  sell = 0.04, category = "Farming" },
    ["carrot_seed"]         = { buy = 0.12,  sell = 0.05, category = "Farming" },
    ["tobacco_seed"]        = { buy = 0.30,  sell = 0.10, category = "Farming" },
    ["fertilizer"]          = { buy = 0.25,  sell = 0.08, category = "Farming" },

    -- Harvested Crops (Pennies to Cents Earnings)
    ["corn"]                = { buy = 0.35,  sell = 0.18, category = "Farming" },
    ["wheat"]               = { buy = 0.45,  sell = 0.22, category = "Farming" },
    ["carrot"]              = { buy = 0.40,  sell = 0.20, category = "Farming" },
    ["tobacco"]             = { buy = 1.10,  sell = 0.60, category = "Farming" },

    -- Mining Ores & Processed Materials (Modest Cents)
    ["coal"]                = { buy = 0.35,  sell = 0.15, category = "Mining" },
    ["copper_ore"]          = { buy = 0.60,  sell = 0.25, category = "Mining" },
    ["iron_ore"]            = { buy = 0.85,  sell = 0.38, category = "Mining" },
    ["silver_ore"]          = { buy = 2.50,  sell = 1.25, category = "Mining" },
    ["gold_nugget"]         = { buy = 6.00,  sell = 3.00, category = "Mining" },
    ["iron_ingot"]          = { buy = 2.25,  sell = 1.10, category = "Mining" },
    ["gold_bar"]            = { buy = 50.00, sell = 25.00,category = "Mining" },

    -- Animal Pelts & Carcasses (Butcher Trade)
    ["pelt_poor"]           = { buy = 0.75,  sell = 0.35, category = "Hunting" },
    ["pelt_good"]           = { buy = 1.75,  sell = 0.90, category = "Hunting" },
    ["pelt_perfect"]        = { buy = 4.00,  sell = 2.10, category = "Hunting" },
    ["carcass_deer"]        = { buy = 4.50,  sell = 2.25, category = "Hunting" },
    ["carcass_bear"]        = { buy = 15.00, sell = 7.50, category = "Hunting" },
    ["alligator_skin"]      = { buy = 6.50,  sell = 3.50, category = "Hunting" },
}

-- ============================================================================
-- 3. JOB BASE PAYOUT & EXP FORMULAS (Cents Scale)
-- ============================================================================
Config.Economy.JobBaseRates = {
    ["farmer"]      = { basePay = 0.20, levelBonus = 0.02, tier = 1, baseXP = 15 },
    ["miner"]       = { basePay = 0.35, levelBonus = 0.04, tier = 2, baseXP = 25 },
    ["hunter"]      = { basePay = 0.45, levelBonus = 0.05, tier = 2, baseXP = 30 },
    ["lumberjack"]  = { basePay = 0.25, levelBonus = 0.03, tier = 1, baseXP = 20 },
    ["fisher"]      = { basePay = 0.20, levelBonus = 0.03, tier = 1, baseXP = 18 },
    ["bounty"]      = { basePay = 5.00, levelBonus = 0.50, tier = 3, baseXP = 100 },
    ["delivery"]    = { basePay = 3.50, levelBonus = 0.30, tier = 2, baseXP = 50 },
    ["police"]      = { salary  = 12.00,arrestBonus = 3.0, tier = 2, baseXP = 40 },
    ["doctor"]      = { feeShare= 0.70, reviveBonus = 2.0, tier = 2, baseXP = 35 },
    ["blacksmith"]  = { basePay = 1.25, levelBonus = 0.10, tier = 3, baseXP = 45 },
    ["trash"]       = { basePay = 0.25, levelBonus = 0.03, tier = 1, baseXP = 25 },
}

-- ============================================================================
-- 4. MONEY SINKS & ONGOING SYSTEM EXPENSES
-- ============================================================================
Config.Economy.MoneySinks = {
    -- Horse & Stable
    StableFeeDaily          = 1.50,   -- Daily maintenance per owned horse
    HorseReviveFee          = 15.00,  -- Cost to recover fallen horse at stable

    -- Housing & Real Estate
    PropertyTaxWeeklyRate   = 0.015,  -- 1.5% weekly property tax rate based on purchase value
    HousingUpkeepBase       = 5.00,   -- Weekly baseline maintenance fee

    -- Medical & Healthcare
    DoctorReviveBaseFee     = 10.00,  -- Base doctor revive/respawn fee
    DoctorRevivePercentCap  = 0.02,   -- Max 2% of player cash on hand for revive

    -- Banking & Financial
    BankWireTransferFee     = 1.00,   -- Flat fee per wire transaction
    BankWirePercentFee      = 0.01,   -- 1% fee on large transfers

    -- Repair & Maintenance
    ToolDurabilityRepairPer = 0.05,   -- $0.05 per 1% tool durability restored
    WeaponCleaningKitCost   = 3.50,   -- Cost for gun oil / cleaning supplies
}

-- ============================================================================
-- 5. CRIME & OUTLAW BALANCING
-- ============================================================================
Config.Economy.Crime = {
    HouseRobberyRewardMin   = 15.00,
    HouseRobberyRewardMax   = 45.00,
    StoreRobberyRewardMin   = 40.00,
    StoreRobberyRewardMax   = 110.00,
    BankRobberyRewardMin    = 250.00,
    BankRobberyRewardMax    = 600.00,
    TrainRobberyRewardMin   = 200.00,
    TrainRobberyRewardMax   = 500.00,

    -- Crime Cooldowns (Minutes)
    HouseRobberyCooldown    = 20,
    StoreRobberyCooldown    = 30,
    BankRobberyCooldown     = 60,
    TrainRobberyCooldown    = 45,

    -- Outlaw Equipment Costs
    DynamiteCost            = 40.00,
    LockpickCost            = 25.00,
}

-- ============================================================================
-- 6. ANTI-INFLATION & TRANSACTION AUDIT THRESHOLDS
-- ============================================================================
Config.Economy.AntiExploit = {
    MaxTransactionSingleVal = 2000.00, -- Single transaction flag threshold
    MaxCashTransferPerMin   = 500.00,  -- Cash drop/transfer rate limit
    MaxJobPayoutPerMin      = 150.00,  -- Maximum total job payouts permitted per minute
    AuditLogConsoleAlert    = true,    -- Log large transactions to server log
}

-- ============================================================================
-- 7. STARTER ORIGINS & CHARACTER BACKGROUND SELECTION
-- ============================================================================
Config.Economy.StarterOrigins = {
    Enabled = true,
    Origins = {
        ["hunter"] = {
            id = "hunter",
            label = (JRS_AR.text_37357aa3113d67bb),
            description = (JRS_AR.text_b274403807d753fc),
            money = 15.00,
            items = { { item = "Bread", count = 2 }, { item = "water", count = 2 }, { item = "p_crawdad01x", count = 3 } },
            jobXP = { job = "hunter", xp = 100 }
        },
        ["farmer"] = {
            id = "farmer",
            label = (JRS_AR.text_3d0abd1506cad25c),
            description = (JRS_AR.text_cbf68176cc9d579e),
            money = 15.00,
            items = { { item = "Bread", count = 2 }, { item = "water", count = 2 }, { item = "cornseed", count = 5 }, { item = "wateringccan", count = 1 } },
            jobXP = { job = "farmer", xp = 100 }
        },
        ["miner"] = {
            id = "miner",
            label = (JRS_AR.text_fc351fb2213802cf),
            description = (JRS_AR.text_fc969c749b285aa9),
            money = 15.00,
            items = { { item = "Bread", count = 2 }, { item = "water", count = 2 }, { item = "pickaxe", count = 1 } },
            jobXP = { job = "miner", xp = 100 }
        },
        ["outlaw"] = {
            id = "outlaw",
            label = (JRS_AR.text_d293b582e80db046),
            description = (JRS_AR.text_80a011c4eab9971f),
            money = 15.00,
            items = { { item = "Bread", count = 2 }, { item = "water", count = 2 }, { item = "whiskey", count = 1 }, { item = "lockpick", count = 1 } },
            jobXP = { job = "bounty", xp = 100 }
        },
        ["trader"] = {
            id = "trader",
            label = (JRS_AR.text_a8bd21117a485511),
            description = (JRS_AR.text_274c00f61c4df947),
            money = 15.00,
            items = { { item = "Bread", count = 3 }, { item = "water", count = 3 }, { item = "consumable_coffee", count = 1 } },
            jobXP = { job = "delivery", xp = 100 }
        },
        ["laborer"] = {
            id = "laborer",
            label = (JRS_AR.text_80bc4cb93345b904),
            description = (JRS_AR.text_9fe3c6f26433c5f8),
            money = 15.00,
            items = { { item = "Bread", count = 3 }, { item = "water", count = 3 } },
            coreXP = 50
        }
    }
}
end

-- Source section: config/taxes.lua
do
-- ============================================================================
-- jrs_core — CENTRALIZED MASTER TAXATION CONFIGURATION
-- ============================================================================
-- All scripts reference this central matrix for sales tax, property tax,
-- business tax, horse/luxury tax, service tax, transfer tax, and tax debt limits.
-- ============================================================================

Config = Config or {}
Config.Taxes = Config.Taxes or {}

-- Master Taxation System Enable Flag
Config.Taxes.Enabled = true

-- Destination of Tax Revenue:
-- 'sink' = 100% removed/destroyed from economy (Anti-Inflation Default)
-- 'treasury' = Deposited into central government account if enabled
Config.Taxes.Destination = "sink"

-- ============================================================================
-- 1. TAX CATEGORIES & RATES
-- ============================================================================
Config.Taxes.Categories = {
    -- Sales Tax: Consumer store & merchant purchases
    Sales = {
        enabled = true,
        rate = 0.03,            -- 3% Sales Tax on store purchases
        minTax = 0.01,          -- Minimum 1 cent tax
        includeInDisplay = true -- Communicate Base, Tax, and Total in UI
    },

    -- Property Tax: Real estate acquisition & weekly ownership tax
    Property = {
        enabled = true,
        purchaseRate = 0.02,    -- 2% tax on property purchase price
        weeklyRate = 0.015,     -- 1.5% weekly property ownership tax
        gracePeriodDays = 7,    -- 7 days grace period before debt accumulates
        maxDebtCap = 500.00,    -- Maximum unpaid tax debt cap before restriction
        lateFeeRate = 0.02,     -- 2% late fee on unpaid tax debt
    },

    -- Business Tax: Commercial business net profit tax
    Business = {
        enabled = true,
        rate = 0.04,            -- 4% tax on NET profit (operating expenses exempt)
        minProfitThreshold = 100.00, -- Minimum profit required before tax triggers
        deductExpenses = true   -- Deduct wages and supply costs before taxing
    },

    -- Horse & Stable Tax: Mount ownership & luxury animals
    Horse = {
        enabled = true,
        purchaseRate = 0.03,    -- 3% base horse sales tax
        luxuryThreshold = 500.00, -- Purchases above $500 trigger luxury rate
        luxuryRate = 0.05,      -- 5% tax on portion exceeding threshold
    },

    -- Service Tax: Paid services (Doctors, Barbers, Customizations, Repairs)
    Service = {
        enabled = true,
        rate = 0.03,            -- 3% Service Tax on paid services
        minTax = 0.05,
    },

    -- Transfer Tax: Large bank wire and player-to-player transfers
    Transfer = {
        enabled = true,
        threshold = 500.00,     -- Transfers above $500 trigger transfer tax
        rate = 0.01,            -- 1% transfer tax on large wire transactions
        maxTax = 50.00,         -- Maximum $50 transfer tax cap
        payor = "sender"        -- "sender" or "recipient" pays tax
    },

    -- Luxury Tax: General high-value luxury purchases
    Luxury = {
        enabled = true,
        threshold = 1000.00,    -- Purchases above $1,000 trigger general luxury tax
        rate = 0.05,            -- 5% tax on amount exceeding threshold
    }
}

-- ============================================================================
-- 2. TAX EXEMPTIONS (100% EXEMPT FROM TAXATION)
-- ============================================================================
Config.Taxes.Exemptions = {
    -- Job labor payouts are 100% tax exempt to protect beginner progression
    TaxJobSalaries = false,

    -- XP gains and level rewards are non-monetary and 100% tax exempt
    TaxXpRewards = false,

    -- Starter cash and starter equipment are 100% tax exempt
    TaxStarterAssets = false,

    -- System refunds and reversal transactions are 100% tax exempt
    TaxRefunds = false,

    -- Exempt jobs (e.g. Police on duty, Doctors on duty, Government officials)
    ExemptJobs = {
        ["police"] = true,
        ["doctor"] = true,
        ["government"] = true
    }
}

-- ============================================================================
-- 3. AUDIT LEDGER & RECEIPT SETTINGS
-- ============================================================================
Config.Taxes.Ledger = {
    LogToDatabase = true,       -- Record all tax receipts in jrs_tax_ledger
    ReceiptPrefix = "TX-",      -- Receipt ID prefix (e.g. TX-000123)
    ConsoleAuditAlert = false,  -- Console log high-value taxes
}
end

-- Source section: config/level_perks.lua
do
-- jrs_core level perks
-- ---------------------------------------------------------------------------
-- What the global core level (characters_level) unlocks for a character.
-- Loaded on BOTH client and server so the numbers can never disagree.
--
-- Server is the authority: server/level_perks.lua computes the perks from the
-- cached character level and publishes them on the replicated player state bag
-- `jrsPerks`. Other resources read that bag (or the exports) - they never
-- calculate perks themselves.
--
-- Consumers:
--   jrs_inventory : carry capacity (kg), weapon slots, weight -> run speed
--   jrs_stores    : shop discount (buy), sell bonus (sell)
--   jrs_banking   : bank fee reduction
--   jrs_core      : tax reduction (TaxEngine), job pay bonus (AddReward)
--
-- Milestone tables: { [level] = value } - the highest milestone at or below the
-- player's level wins. Values for discounts/bonuses are fractions (0.05 = 5%).
-- ---------------------------------------------------------------------------

Config = Config or {}

Config.LevelPerks = {
    Enabled = true,

    -- Backpack capacity grows linearly from MinKg at level 1 to MaxKg at
    -- MaxAtLevel, rounded down to RoundToKg so the number reads cleanly.
    Carry = {
        MinKg = 50,
        MaxKg = 300,
        MaxAtLevel = 100,
        RoundToKg = 5,
    },

    -- Weapon slots. Job overrides in jrs_inventory Config.WeaponLimitByJob
    -- (police/sheriff/admin) still apply when they are HIGHER than this.
    WeaponSlots = {
        [1]  = 4,
        [20] = 5,
        [45] = 6,
        [75] = 7,
    },

    -- Carried weight vs movement.
    -- Below FreeRunLevel the bag slows you down based on how FULL it is
    -- (percent of your own capacity, so a bigger bag is not a heavier penalty).
    -- Every level before FreeRunLevel softens the penalty a little
    -- (up to MaxRelief of the gap back to full speed at FreeRunLevel - 1).
    -- From FreeRunLevel on, the weight never slows you.
    -- speed = RedM max move blend ratio: 1.0 walk, 2.0 run, 3.0 sprint.
    Movement = {
        FreeRunLevel = 40,
        MaxRelief = 0.5,
        Tiers = {
            { percent = 60,  speed = 2.40 },  -- can't fully sprint
            { percent = 75,  speed = 2.10 },  -- run only
            { percent = 90,  speed = 1.85 },
            { percent = 100, speed = 1.60 },  -- full bag: slow jog
            { percent = 115, speed = 1.20 },  -- overloaded (old items above capacity)
        },
    },

    -- Discount on NPC store purchases (jrs_stores static/custom stores; player
    -- owned stores are NOT discounted so owners keep their revenue).
    ShopDiscount = {
        [10]  = 0.02,
        [25]  = 0.04,
        [50]  = 0.07,
        [75]  = 0.10,
        [100] = 0.15,
    },

    -- Extra payout when selling to NPC stores.
    SellBonus = {
        [15]  = 0.02,
        [35]  = 0.04,
        [60]  = 0.07,
        [100] = 0.10,
    },

    -- Fraction of every tax removed (jrs_core TaxEngine).
    TaxReduction = {
        [15] = 0.10,
        [30] = 0.20,
        [60] = 0.35,
        [90] = 0.50,
    },

    -- Fraction of bank fees removed (deposit/withdraw/transfer fees in jrs_banking).
    BankFeeReduction = {
        [20] = 0.10,
        [45] = 0.25,
        [80] = 0.50,
    },

    -- Extra job pay on gameplay rewards routed through getCoreApi().AddReward
    -- (money only, applied after the economy RewardMultiplier).
    RewardBonus = {
        [25]  = 0.03,
        [50]  = 0.06,
        [75]  = 0.10,
        [100] = 0.15,
    },

    -- Fraction of medical and doctor fees removed (treatment / revive bills).
    DoctorFeeReduction = {
        [20] = 0.15,
        [50] = 0.30,
        [85] = 0.50,
    },

    -- Fraction of stable care and stall fees removed.
    StableFeeReduction = {
        [25] = 0.10,
        [55] = 0.25,
        [85] = 0.40,
    },

    -- Discount on train tickets and fast travel carriage fares.
    TravelDiscount = {
        [15] = 0.15,
        [40] = 0.30,
        [75] = 0.50,
    },

    -- Sprint stamina drain reduction fraction (metabolism / endurance).
    StaminaDrainReduction = {
        [20] = 0.10,
        [45] = 0.20,
        [75] = 0.35,
        [95] = 0.50,
    },

    -- Notify the player which perks improved when they level up.
    NotifyOnLevelUp = true,
    -- Tell the player how much a perk saved them (store discount, sell bonus).
    NotifySavings = true,
    -- /perks prints the current perks and the next milestone.
    Command = 'perks',
}
end

-- Source section: config/job_perks.lua
do
-- jrs_core Per-Job Perks Configuration
-- ---------------------------------------------------------------------------
-- Dedicated progression perks for all 21 tracked job scripts.
-- Levels run 1..100 using the unified Config.Levels curve.
-- Split into:
--   1) Business & Commercial Enterprises.
--   2) Activities, Roles & Public Services.
-- ---------------------------------------------------------------------------

Config = Config or {}

Config.JobPerks = {
    Enabled = true,

    -- 10-26: smooth income growth with the job's own level, for every job that pays through
    -- AddReward / ApplyJobPayBonus. Each job level adds PerLevel, up to Max. The job's own
    -- payout perk below still applies; the larger of the two wins (they do not stack).
    GradualPay = { Enabled = true, PerLevel = 0.003, Max = 0.30 },

    Jobs = {
        -- ===================================================================
        -- BUSINESS & ENTERPRISE JOBS.
        -- ===================================================================

        business = {
            label = 'Business',
            label_ar = (JRS_AR.text_4821760bec9ec118),
            perks = {
                {
                    key = 'order_revenue',
                    name = 'ORDER REVENUE',
                    name_ar = (JRS_AR.text_3a674c7578445169),
                    kind = 'percent',
                    milestones = { [15] = 0.05, [35] = 0.10, [65] = 0.18, [90] = 0.25 },
                },
                {
                    key = 'supply_discount',
                    name = 'SUPPLY DISCOUNT',
                    name_ar = (JRS_AR.text_75429260e531c9b7),
                    kind = 'percent',
                    milestones = { [20] = 0.05, [50] = 0.12, [80] = 0.20 },
                },
                {
                    key = 'shipping_speed',
                    name = 'EXPRESS FULFILLMENT',
                    name_ar = (JRS_AR.text_15aa23fe53af6662),
                    kind = 'percent',
                    milestones = { [10] = 0.10, [30] = 0.20, [60] = 0.30, [85] = 0.45 },
                },
                {
                    key = 'customer_retention',
                    name = 'WHOLESALE MARGIN',
                    name_ar = (JRS_AR.text_d6b2362e73fe7c2c),
                    kind = 'percent',
                    milestones = { [15] = 0.05, [40] = 0.12, [70] = 0.20, [95] = 0.30 },
                },
            },
        },

        moonshiner = {
            label = 'Moonshiner',
            label_ar = (JRS_AR.text_b5742730355297ea),
            perks = {
                {
                    key = 'batch_payout',
                    name = 'MOONSHINE BATCH PAYOUT',
                    name_ar = (JRS_AR.text_f00290910466c1fa),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [25] = 0.10, [50] = 0.18, [80] = 0.25 },
                },
                {
                    key = 'brew_speed',
                    name = 'DISTILLATION SPEED',
                    name_ar = (JRS_AR.text_db51d941e807fd1e),
                    kind = 'percent',
                    milestones = { [20] = 0.10, [50] = 0.20, [80] = 0.35 },
                },
                {
                    key = 'mash_efficiency',
                    name = 'MASH INGREDIENT SAVING',
                    name_ar = (JRS_AR.text_0ec727e48b892a4e),
                    kind = 'percent',
                    milestones = { [15] = 0.08, [40] = 0.18, [70] = 0.28, [90] = 0.40 },
                },
                {
                    key = 'bottle_durability',
                    name = 'BOTTLE INTEGRITY',
                    name_ar = (JRS_AR.text_401f8556a1908f64),
                    kind = 'percent',
                    milestones = { [10] = 0.15, [35] = 0.30, [65] = 0.50, [85] = 0.70 },
                },
            },
        },

        farming = {
            label = 'Farming',
            label_ar = (JRS_AR.text_1534e9491f3733f4),
            perks = {
                {
                    key = 'crop_yield',
                    name = 'CROP HARVEST YIELD',
                    name_ar = (JRS_AR.text_b3bc29aa9497faeb),
                    kind = 'percent',
                    milestones = { [15] = 0.10, [40] = 0.20, [75] = 0.35 },
                },
                {
                    key = 'water_efficiency',
                    name = 'SOIL WATER RETENTION',
                    name_ar = (JRS_AR.text_741ba5509e216485),
                    kind = 'percent',
                    milestones = { [20] = 0.10, [50] = 0.25, [80] = 0.40 },
                },
                {
                    key = 'fertilizer_boost',
                    name = 'FERTILIZER POTENCY',
                    name_ar = (JRS_AR.text_3147529e276d682c),
                    kind = 'percent',
                    milestones = { [10] = 0.10, [30] = 0.20, [60] = 0.30, [85] = 0.40 },
                },
                {
                    key = 'market_produce',
                    name = 'PRODUCE MARKET VALUE',
                    name_ar = (JRS_AR.text_02e5e2adbf511e49),
                    kind = 'percent',
                    milestones = { [15] = 0.05, [35] = 0.10, [65] = 0.18, [90] = 0.25 },
                },
            },
        },

        stable = {
            label = 'Stable Hand',
            label_ar = (JRS_AR.text_7c8144f55e4eae70),
            perks = {
                {
                    key = 'horse_bonding',
                    name = 'HORSE BONDING SPEED',
                    name_ar = (JRS_AR.text_44d4aba5cf28cdc0),
                    kind = 'percent',
                    milestones = { [15] = 0.15, [45] = 0.30, [80] = 0.50 },
                },
                {
                    key = 'horse_sale',
                    name = 'HORSE TRADE VALUE',
                    name_ar = (JRS_AR.text_4ba1004b6d6f72d9),
                    kind = 'percent',
                    milestones = { [20] = 0.05, [50] = 0.12, [80] = 0.20 },
                },
                {
                    key = 'stable_maintenance',
                    name = 'GROOMING SUSTENANCE',
                    name_ar = (JRS_AR.text_3c08a7c85f51820e),
                    kind = 'percent',
                    milestones = { [10] = 0.10, [30] = 0.20, [60] = 0.30, [85] = 0.45 },
                },
                {
                    key = 'stamina_coaching',
                    name = 'MOUNT STAMINA TRAINING',
                    name_ar = (JRS_AR.text_d5e3a067cbe70a72),
                    kind = 'percent',
                    milestones = { [15] = 0.08, [45] = 0.18, [75] = 0.30 },
                },
            },
        },

        crafting = {
            label = 'Crafting',
            label_ar = (JRS_AR.text_d3d08db59f9b5bc3),
            perks = {
                {
                    key = 'mat_save',
                    name = 'MATERIAL SAVING',
                    name_ar = (JRS_AR.text_46d1d7d759b625a9),
                    kind = 'percent',
                    milestones = { [15] = 0.05, [40] = 0.10, [70] = 0.18, [95] = 0.25 },
                },
                {
                    key = 'craft_speed',
                    name = 'CRAFTING SPEED',
                    name_ar = (JRS_AR.text_6cd7c2919dd76f08),
                    kind = 'percent',
                    milestones = { [20] = 0.10, [50] = 0.20, [80] = 0.35 },
                },
                {
                    key = 'masterwork_chance',
                    name = 'MASTERWORK FINISH',
                    name_ar = (JRS_AR.text_36e3d98e8c13a25d),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [30] = 0.12, [60] = 0.20, [85] = 0.30 },
                },
                {
                    key = 'tool_durability',
                    name = 'ARTISAN PRESERVATION',
                    name_ar = (JRS_AR.text_0f071d04e12430a1),
                    kind = 'percent',
                    milestones = { [15] = 0.10, [45] = 0.25, [75] = 0.40 },
                },
            },
        },

        delivery = {
            label = 'Delivery Rider',
            label_ar = (JRS_AR.text_4fa299937f81d20b),
            perks = {
                {
                    key = 'tip_bonus',
                    name = 'COURIER TIP BONUS',
                    name_ar = (JRS_AR.text_47451e67df1e6268),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [30] = 0.12, [60] = 0.20, [85] = 0.30 },
                },
                {
                    key = 'cargo_safety',
                    name = 'CARGO PROTECTION',
                    name_ar = (JRS_AR.text_853b205a0cd8ddb3),
                    kind = 'percent',
                    milestones = { [20] = 0.15, [50] = 0.30, [80] = 0.50 },
                },
                {
                    key = 'wagon_wear',
                    name = 'CARRIAGE RESILIENCE',
                    name_ar = (JRS_AR.text_c897931358c8b3f4),
                    kind = 'percent',
                    milestones = { [15] = 0.10, [40] = 0.20, [70] = 0.35, [90] = 0.50 },
                },
                {
                    key = 'express_rush',
                    name = 'EXPRESS DELIVERY PAY',
                    name_ar = (JRS_AR.text_70d92270809617e0),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [30] = 0.12, [60] = 0.20, [80] = 0.30 },
                },
            },
        },

        mining = {
            label = 'Mining',
            label_ar = (JRS_AR.text_7292d5abc710338c),
            perks = {
                {
                    key = 'ore_yield',
                    name = 'ORE VEIN YIELD',
                    name_ar = (JRS_AR.text_71b8464892e99680),
                    kind = 'percent',
                    milestones = { [15] = 0.10, [40] = 0.20, [75] = 0.35 },
                },
                {
                    key = 'gem_chance',
                    name = 'GEMSTONE DISCOVERY',
                    name_ar = (JRS_AR.text_13ddc6d5eee33bab),
                    kind = 'percent',
                    milestones = { [20] = 0.05, [50] = 0.12, [80] = 0.25 },
                },
                {
                    key = 'pickaxe_longevity',
                    name = 'PICKAXE RESILIENCE',
                    name_ar = (JRS_AR.text_318144db552b6baa),
                    kind = 'percent',
                    milestones = { [15] = 0.15, [45] = 0.30, [75] = 0.45 },
                },
                {
                    key = 'gold_nugget_payout',
                    name = 'PRECIOUS VEIN PURITY',
                    name_ar = (JRS_AR.text_3db8b4f2b8ef4430),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [30] = 0.12, [60] = 0.20, [85] = 0.30 },
                },
            },
        },

        lumberjack = {
            label = 'Lumberjack',
            label_ar = (JRS_AR.text_a14d2d9912a243e0),
            perks = {
                {
                    key = 'wood_yield',
                    name = 'TIMBER YIELD',
                    name_ar = (JRS_AR.text_725e2df878705e78),
                    kind = 'percent',
                    milestones = { [15] = 0.10, [40] = 0.20, [75] = 0.35 },
                },
                {
                    key = 'sawmill_bonus',
                    name = 'SAWMILL CONTRACT BONUS',
                    name_ar = (JRS_AR.text_c838dc00d7892ef2),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [25] = 0.10, [50] = 0.18, [80] = 0.25 },
                },
                {
                    key = 'axe_durability',
                    name = 'AXE BLADE TEMPER',
                    name_ar = (JRS_AR.text_3e293031a527e626),
                    kind = 'percent',
                    milestones = { [15] = 0.12, [40] = 0.25, [70] = 0.40, [90] = 0.55 },
                },
                {
                    key = 'hardwood_chance',
                    name = 'HARDWOOD EXTRACTION',
                    name_ar = (JRS_AR.text_f2d4c4d36d6aa09e),
                    kind = 'percent',
                    milestones = { [10] = 0.08, [35] = 0.18, [65] = 0.28, [85] = 0.40 },
                },
            },
        },

        beekeeping = {
            label = 'Beekeeping',
            label_ar = (JRS_AR.text_59d0b4cc735e5760),
            perks = {
                {
                    key = 'honey_yield',
                    name = 'HONEY YIELD',
                    name_ar = (JRS_AR.text_04be5d0aa4180dcf),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [25] = 0.10, [50] = 0.18, [80] = 0.25 },
                },
                {
                    key = 'sting_resist',
                    name = 'STING RESISTANCE',
                    name_ar = (JRS_AR.text_e952cff2c6f54c81),
                    kind = 'percent',
                    milestones = { [15] = 0.15, [45] = 0.30, [75] = 0.50 },
                },
                {
                    key = 'queen_bee_chance',
                    name = 'QUEEN BEE BREEDING',
                    name_ar = (JRS_AR.text_cd25e746a2c9f01e),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [25] = 0.12, [50] = 0.20, [80] = 0.35 },
                },
                {
                    key = 'royal_jelly_payout',
                    name = 'ROYAL JELLY VALUE',
                    name_ar = (JRS_AR.text_85e100f9621fe800),
                    kind = 'percent',
                    milestones = { [15] = 0.05, [35] = 0.10, [65] = 0.18, [85] = 0.25 },
                },
            },
        },

        organizations = {
            label = 'Organizations',
            label_ar = (JRS_AR.text_fe6a35fc3f5e838d),
            perks = {
                {
                    key = 'turf_income',
                    name = 'TURF REVENUE BONUS',
                    name_ar = (JRS_AR.text_e07e278092a06898),
                    kind = 'percent',
                    milestones = { [15] = 0.05, [35] = 0.10, [65] = 0.18, [90] = 0.25 },
                },
                {
                    key = 'syndicate_discount',
                    name = 'SYNDICATE SUPPLY DISCOUNT',
                    name_ar = (JRS_AR.text_13e738ca1cae01e0),
                    kind = 'percent',
                    milestones = { [20] = 0.05, [50] = 0.12, [80] = 0.20 },
                },
                {
                    key = 'influence_gain',
                    name = 'RESPECT ACCUMULATION',
                    name_ar = (JRS_AR.text_cc240dd7d91de711),
                    kind = 'percent',
                    milestones = { [10] = 0.10, [30] = 0.20, [60] = 0.30, [85] = 0.40 },
                },
                {
                    key = 'safehouse_cut',
                    name = 'SAFEHOUSE RETURN',
                    name_ar = (JRS_AR.text_4b8fab70907bc420),
                    kind = 'percent',
                    milestones = { [15] = 0.05, [40] = 0.12, [70] = 0.20, [95] = 0.30 },
                },
            },
        },

        -- ===================================================================
        -- ACTIVITIES, ROLES & PUBLIC SERVICES.
        -- ===================================================================

        hunting = {
            label = 'Hunting',
            label_ar = (JRS_AR.text_ff8b5bf503b3e068),
            perks = {
                {
                    key = 'pelt_quality',
                    name = 'PRISTINE PELT CHANCE',
                    name_ar = (JRS_AR.text_7aefe25a01fb54be),
                    kind = 'percent',
                    milestones = { [15] = 0.10, [45] = 0.20, [80] = 0.35 },
                },
                {
                    key = 'butcher_bonus',
                    name = 'BUTCHER SELL BONUS',
                    name_ar = (JRS_AR.text_efbcad261a283951),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [25] = 0.10, [50] = 0.18, [80] = 0.25 },
                },
                {
                    key = 'tracking_eagle_eye',
                    name = 'TRACKING EAGLE EYE',
                    name_ar = (JRS_AR.text_34520b1cffa63c66),
                    kind = 'percent',
                    milestones = { [15] = 0.10, [40] = 0.20, [70] = 0.35, [90] = 0.50 },
                },
                {
                    key = 'carcass_yield',
                    name = 'CARCASS MEAT HARVEST',
                    name_ar = (JRS_AR.text_569036003015c6a0),
                    kind = 'percent',
                    milestones = { [10] = 0.10, [30] = 0.20, [60] = 0.30, [85] = 0.40 },
                },
            },
        },

        fishing = {
            label = 'Fishing',
            label_ar = (JRS_AR.text_ee3909784a043dfc),
            perks = {
                {
                    key = 'fish_sell',
                    name = 'FRESH FISH VALUE',
                    name_ar = (JRS_AR.text_2aace4bcbfbc0de5),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [25] = 0.10, [50] = 0.18, [80] = 0.25 },
                },
                {
                    key = 'rare_catch',
                    name = 'TROPHY CATCH CHANCE',
                    name_ar = (JRS_AR.text_5c87ce421fba8dfa),
                    kind = 'percent',
                    milestones = { [20] = 0.10, [50] = 0.20, [80] = 0.35 },
                },
                {
                    key = 'line_strength',
                    name = 'LINE INTEGRITY',
                    name_ar = (JRS_AR.text_51735e008b3cefea),
                    kind = 'percent',
                    milestones = { [15] = 0.15, [40] = 0.30, [70] = 0.45, [90] = 0.60 },
                },
                {
                    key = 'bait_efficiency',
                    name = 'SPECIAL BAIT LURE',
                    name_ar = (JRS_AR.text_0d4455fa8222af1b),
                    kind = 'percent',
                    milestones = { [10] = 0.10, [30] = 0.20, [55] = 0.30, [80] = 0.40 },
                },
            },
        },

        herbs = {
            label = 'Herbalism',
            label_ar = (JRS_AR.text_d7a9b976e570892b),
            perks = {
                {
                    key = 'herb_double',
                    name = 'DOUBLE FORAGE CHANCE',
                    name_ar = (JRS_AR.text_7e7fba49bf5e3c3f),
                    kind = 'percent',
                    milestones = { [15] = 0.10, [45] = 0.20, [80] = 0.35 },
                },
                {
                    key = 'apothecary_bonus',
                    name = 'HERBAL PAYOUT BONUS',
                    name_ar = (JRS_AR.text_8c9c70591fda21b5),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [30] = 0.12, [60] = 0.20, [85] = 0.25 },
                },
                {
                    key = 'remedy_potency',
                    name = 'TINCTURE STRENGTH',
                    name_ar = (JRS_AR.text_21736fa69fff2e0d),
                    kind = 'percent',
                    milestones = { [15] = 0.08, [40] = 0.16, [70] = 0.25, [90] = 0.35 },
                },
                {
                    key = 'rare_flora',
                    name = 'RARE FLORA DISCOVERY',
                    name_ar = (JRS_AR.text_cf63c7e3fbb98b19),
                    kind = 'percent',
                    milestones = { [10] = 0.10, [30] = 0.20, [60] = 0.30, [85] = 0.45 },
                },
            },
        },

        metal_detector = {
            label = 'Metal Detecting',
            label_ar = (JRS_AR.text_64685f23d257966b),
            perks = {
                {
                    key = 'artifact_value',
                    name = 'ARTIFACT SELL VALUE',
                    name_ar = (JRS_AR.text_af4d301530e893be),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [25] = 0.10, [50] = 0.18, [80] = 0.25 },
                },
                {
                    key = 'detector_range',
                    name = 'DETECTOR SENSITIVITY',
                    name_ar = (JRS_AR.text_0e02b7ef542999cc),
                    kind = 'percent',
                    milestones = { [20] = 0.10, [50] = 0.20, [80] = 0.35 },
                },
                {
                    key = 'coin_discovery',
                    name = 'RARE COIN FIND',
                    name_ar = (JRS_AR.text_56fafff4c079fe7b),
                    kind = 'percent',
                    milestones = { [10] = 0.08, [30] = 0.16, [60] = 0.25, [85] = 0.35 },
                },
                {
                    key = 'shovel_speed',
                    name = 'EXCAVATION RAPIDITY',
                    name_ar = (JRS_AR.text_ac67f9043ce303b2),
                    kind = 'percent',
                    milestones = { [15] = 0.10, [45] = 0.25, [75] = 0.40 },
                },
            },
        },

        fight = {
            label = 'Fight Club',
            label_ar = (JRS_AR.text_8f56b43cc0963774),
            perks = {
                {
                    key = 'purse_bonus',
                    name = 'ARENA PRIZE PURSE',
                    name_ar = (JRS_AR.text_ff327d7ee0774fca),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [25] = 0.10, [50] = 0.18, [80] = 0.25 },
                },
                {
                    key = 'brawl_defense',
                    name = 'BRAWL RESILIENCE',
                    name_ar = (JRS_AR.text_7eb142144e6bca9b),
                    kind = 'percent',
                    milestones = { [20] = 0.05, [50] = 0.12, [80] = 0.20 },
                },
                {
                    key = 'heavy_hook',
                    name = 'MELEE IMPACT',
                    name_ar = (JRS_AR.text_193b857f8d29f55e),
                    kind = 'percent',
                    milestones = { [15] = 0.08, [40] = 0.15, [70] = 0.25, [90] = 0.35 },
                },
                {
                    key = 'adrenaline_recovery',
                    name = 'STAMINA RECOVERY',
                    name_ar = (JRS_AR.text_fb5254be9a250f68),
                    kind = 'percent',
                    milestones = { [10] = 0.10, [35] = 0.20, [65] = 0.35, [85] = 0.50 },
                },
            },
        },

        surfacecleaner = {
            label = 'Surface Cleaner',
            label_ar = (JRS_AR.text_84511fdd2f1c9cab),
            perks = {
                {
                    key = 'sweep_pay',
                    name = 'SWEEP PAY BONUS',
                    name_ar = (JRS_AR.text_b10960eac6725c2e),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [25] = 0.10, [50] = 0.18, [80] = 0.25 },
                },
                {
                    key = 'soot_bonus',
                    name = 'TRINKET DISCOVERY',
                    name_ar = (JRS_AR.text_5569e285572e5dcd),
                    kind = 'percent',
                    milestones = { [15] = 0.05, [40] = 0.12, [75] = 0.25 },
                },
                {
                    key = 'ladder_agility',
                    name = 'ROOF AGILITY',
                    name_ar = (JRS_AR.text_8560291af473e8e7),
                    kind = 'percent',
                    milestones = { [15] = 0.10, [35] = 0.20, [65] = 0.30, [85] = 0.40 },
                },
                {
                    key = 'chimney_hazard',
                    name = 'SOOT RESISTANCE',
                    name_ar = (JRS_AR.text_a456ab8b96028b8a),
                    kind = 'percent',
                    milestones = { [20] = 0.15, [50] = 0.30, [80] = 0.50 },
                },
            },
        },

        chimneysweep = {
            label = 'Chimney Sweep',
            label_ar = (JRS_AR.text_84511fdd2f1c9cab),
            perks = {
                {
                    key = 'sweep_pay',
                    name = 'SWEEP PAY BONUS',
                    name_ar = (JRS_AR.text_8720f22a682906cb),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [25] = 0.10, [50] = 0.18, [80] = 0.25 },
                },
                {
                    key = 'soot_bonus',
                    name = 'TRINKET DISCOVERY',
                    name_ar = (JRS_AR.text_5569e285572e5dcd),
                    kind = 'percent',
                    milestones = { [15] = 0.05, [40] = 0.12, [75] = 0.25 },
                },
                {
                    key = 'ladder_agility',
                    name = 'ROOF AGILITY',
                    name_ar = (JRS_AR.text_8560291af473e8e7),
                    kind = 'percent',
                    milestones = { [15] = 0.10, [35] = 0.20, [65] = 0.30, [85] = 0.40 },
                },
                {
                    key = 'chimney_hazard',
                    name = 'SOOT RESISTANCE',
                    name_ar = (JRS_AR.text_b30a69b5afa20274),
                    kind = 'percent',
                    milestones = { [20] = 0.15, [50] = 0.30, [80] = 0.50 },
                },
            },
        },

        trash = {
            label = 'Trash Collector',
            label_ar = (JRS_AR.text_bb067aa1fa1a5608),
            perks = {
                {
                    key = 'trash_pay',
                    name = 'COLLECTION PAY BONUS',
                    name_ar = (JRS_AR.text_3967adc979e508b8),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [25] = 0.10, [50] = 0.18, [80] = 0.25 },
                },
                {
                    key = 'scrap_find',
                    name = 'VALUABLE SCRAP CHANCE',
                    name_ar = (JRS_AR.text_41836f4f2fe811db),
                    kind = 'percent',
                    milestones = { [15] = 0.10, [45] = 0.20, [80] = 0.35 },
                },
                {
                    key = 'salvage_efficiency',
                    name = 'RECYCLING RECOVERY',
                    name_ar = (JRS_AR.text_02c66c78fcd84277),
                    kind = 'percent',
                    milestones = { [15] = 0.10, [40] = 0.20, [70] = 0.35, [90] = 0.45 },
                },
                {
                    key = 'sanitation_hazard',
                    name = 'IMMUNITY RESISTANCE',
                    name_ar = (JRS_AR.text_46dd7825ce6ffb0f),
                    kind = 'percent',
                    milestones = { [10] = 0.15, [35] = 0.30, [65] = 0.50, [85] = 0.70 },
                },
            },
        },

        boats = {
            label = 'Boat Captain',
            label_ar = (JRS_AR.text_43e762cc9e70cbc7),
            perks = {
                {
                    key = 'voyage_pay',
                    name = 'CHARTER PAYOUT',
                    name_ar = (JRS_AR.text_60aab718ad8ce8ad),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [25] = 0.10, [50] = 0.18, [80] = 0.25 },
                },
                {
                    key = 'fuel_saving',
                    name = 'VESSEL EFFICIENCY',
                    name_ar = (JRS_AR.text_bc91db3bf1162152),
                    kind = 'percent',
                    milestones = { [20] = 0.10, [50] = 0.20, [80] = 0.35 },
                },
                {
                    key = 'cargo_capacity',
                    name = 'CARGO DECK HOLD',
                    name_ar = (JRS_AR.text_1171407cb5173ee0),
                    kind = 'percent',
                    milestones = { [15] = 0.10, [40] = 0.20, [70] = 0.30, [90] = 0.40 },
                },
                {
                    key = 'storm_navigation',
                    name = 'STORM STABILITY',
                    name_ar = (JRS_AR.text_cac74eb0fad223c0),
                    kind = 'percent',
                    milestones = { [10] = 0.08, [30] = 0.15, [55] = 0.25, [80] = 0.35 },
                },
            },
        },

        train = {
            label = 'Train Conductor',
            label_ar = (JRS_AR.text_5452412381ddb2d8),
            perks = {
                {
                    key = 'rail_pay',
                    name = 'EXPRESS RUN REWARD',
                    name_ar = (JRS_AR.text_ded8e75ffb7792cc),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [25] = 0.10, [50] = 0.18, [80] = 0.25 },
                },
                {
                    key = 'fuel_burn',
                    name = 'COAL BURN EFFICIENCY',
                    name_ar = (JRS_AR.text_033245b8d3a4fdfe),
                    kind = 'percent',
                    milestones = { [15] = 0.12, [40] = 0.25, [70] = 0.38, [90] = 0.50 },
                },
                {
                    key = 'freight_haul',
                    name = 'FREIGHT CAPACITY',
                    name_ar = (JRS_AR.text_3400243fe8a9c2df),
                    kind = 'percent',
                    milestones = { [10] = 0.10, [30] = 0.20, [60] = 0.30, [85] = 0.45 },
                },
                {
                    key = 'braking_control',
                    name = 'EMERGENCY BRAKING',
                    name_ar = (JRS_AR.text_a0495dbd6f84bc03),
                    kind = 'percent',
                    milestones = { [20] = 0.15, [50] = 0.30, [80] = 0.50 },
                },
            },
        },

        bounty = {
            label = 'Bounty Hunter',
            label_ar = (JRS_AR.text_023463d578606da9),
            perks = {
                {
                    key = 'bounty_pay',
                    name = 'ALIVE BOUNTY REWARD',
                    name_ar = (JRS_AR.text_107e822b304e3d5f),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [25] = 0.12, [50] = 0.20, [80] = 0.30 },
                },
                {
                    key = 'lasso_strength',
                    name = 'REINFORCED LASSO',
                    name_ar = (JRS_AR.text_87febaeccdc66290),
                    kind = 'percent',
                    milestones = { [15] = 0.15, [45] = 0.30, [75] = 0.50 },
                },
                {
                    key = 'eagle_eye_track',
                    name = 'EAGLE EYE TRACKING',
                    name_ar = (JRS_AR.text_260b7e24b1f22884),
                    kind = 'percent',
                    milestones = { [10] = 0.10, [30] = 0.20, [60] = 0.35, [85] = 0.50 },
                },
                {
                    key = 'body_armor_evasion',
                    name = 'DUCK AND WEAVE',
                    name_ar = (JRS_AR.text_5f8e818828d1d6cd),
                    kind = 'percent',
                    milestones = { [20] = 0.05, [50] = 0.12, [80] = 0.25 },
                },
            },
        },

        police = {
            label = 'Lawman & Sheriff',
            label_ar = (JRS_AR.text_d81a5ca4a7ec5af9),
            perks = {
                {
                    key = 'patrol_salary',
                    name = 'LAW SERVICE STIPEND',
                    name_ar = (JRS_AR.text_383c6cdd5813f4f3),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [25] = 0.10, [50] = 0.18, [80] = 0.25 },
                },
                {
                    key = 'cuff_speed',
                    name = 'TACTICAL APPREHENSION',
                    name_ar = (JRS_AR.text_b248f86ff5e8ba23),
                    kind = 'percent',
                    milestones = { [15] = 0.15, [40] = 0.30, [70] = 0.45, [90] = 0.60 },
                },
                {
                    key = 'investigation_sense',
                    name = 'CLUE PERCEPTION',
                    name_ar = (JRS_AR.text_b06276ef4e1db48a),
                    kind = 'percent',
                    milestones = { [10] = 0.10, [30] = 0.20, [60] = 0.30, [85] = 0.45 },
                },
                {
                    key = 'suppression_fire',
                    name = 'TACTICAL RECOIL',
                    name_ar = (JRS_AR.text_b1dac5c9bfa9052e),
                    kind = 'percent',
                    milestones = { [20] = 0.08, [50] = 0.15, [80] = 0.25 },
                },
            },
        },

        doctor = {
            label = 'Doctor & Medic',
            label_ar = (JRS_AR.text_2d9d100194a0c652),
            perks = {
                {
                    key = 'healing_pay',
                    name = 'TREATMENT HONORARIUM',
                    name_ar = (JRS_AR.text_6587eb161826dc7a),
                    kind = 'percent',
                    milestones = { [10] = 0.05, [25] = 0.12, [50] = 0.20, [80] = 0.30 },
                },
                {
                    key = 'bandage_speed',
                    name = 'FIRST AID RAPIDITY',
                    name_ar = (JRS_AR.text_04b7854edaebf4cd),
                    kind = 'percent',
                    milestones = { [15] = 0.15, [40] = 0.30, [70] = 0.45, [90] = 0.60 },
                },
                {
                    key = 'medicine_efficiency',
                    name = 'PHARMACY PRESERVATION',
                    name_ar = (JRS_AR.text_2fca68e5c876cb50),
                    kind = 'percent',
                    milestones = { [10] = 0.10, [35] = 0.20, [65] = 0.35, [85] = 0.50 },
                },
                {
                    key = 'revive_health_boost',
                    name = 'RESUSCITATION SURGE',
                    name_ar = (JRS_AR.text_16450893932dbc13),
                    kind = 'percent',
                    milestones = { [20] = 0.10, [50] = 0.25, [80] = 0.40 },
                },
            },
        },

        hunting = {
            label = 'Hunter',
            label_ar = (JRS_AR.text_88edb73beffc9786),
            perks = {
                {
                    key = 'butcher_bonus',
                    name = 'BUTCHER COMMERCE',
                    name_ar = (JRS_AR.text_bf88c61f2171b502),
                    kind = 'percent',
                    milestones = { [5] = 0.05, [20] = 0.12, [50] = 0.22, [80] = 0.35 },
                },
                {
                    key = 'pelt_quality',
                    name = 'PRISTINE HARVEST',
                    name_ar = (JRS_AR.text_750a94e95f7b8dcb),
                    kind = 'percent',
                    milestones = { [10] = 0.08, [30] = 0.18, [60] = 0.30, [85] = 0.45 },
                },
                {
                    key = 'tracking_instinct',
                    name = 'HUNTER INSTINCT',
                    name_ar = (JRS_AR.text_eb9e1d08ba322e49),
                    kind = 'percent',
                    milestones = { [10] = 0.10, [25] = 0.20, [55] = 0.35, [80] = 0.50 },
                },
                {
                    key = 'predator_defense',
                    name = 'WILD BEAST RESILIENCE',
                    name_ar = (JRS_AR.text_d204699bcf345d8c),
                    kind = 'percent',
                    milestones = { [15] = 0.10, [40] = 0.20, [70] = 0.35, [90] = 0.50 },
                },
            },
        },

        randomquests = {
            label = 'Stranger Missions & Quests',
            label_ar = (JRS_AR.text_a13078a246d3b2c9),
            perks = {
                {
                    key = 'quest_payout',
                    name = 'QUEST PAYOUT BONUS',
                    name_ar = (JRS_AR.text_2571d2042311040b),
                    kind = 'percent',
                    milestones = { [5] = 0.05, [20] = 0.12, [50] = 0.22, [80] = 0.35 },
                },
                {
                    key = 'gold_bonus',
                    name = 'GOLD EXPLORER',
                    name_ar = (JRS_AR.text_f223d982ca87e2e3),
                    kind = 'percent',
                    milestones = { [10] = 0.10, [30] = 0.20, [60] = 0.35, [85] = 0.50 },
                },
                {
                    key = 'honor_surge',
                    name = 'FRONTIER REPUTATION',
                    name_ar = (JRS_AR.text_76c9b091c3b1893f),
                    kind = 'percent',
                    milestones = { [15] = 0.10, [40] = 0.25, [70] = 0.40 },
                },
                {
                    key = 'escort_resilience',
                    name = 'ESCORT VANGUARD',
                    name_ar = (JRS_AR.text_1d296151c2fb21c6),
                    kind = 'percent',
                    milestones = { [10] = 0.15, [35] = 0.30, [65] = 0.50, [90] = 0.75 },
                },
            },
        },
    },
}
end

-- Source section: config/job_item_drops.lua
do
-- Crafting materials handed out alongside the cash reward of board jobs that
-- pay through AddReward. Keys are the job key passed to AddReward as `reason`.
-- Only items that already exist on the server and feed jrs_crafting recipes
-- (config/recipes_jobs.lua) may be listed here.
--   chance : 0..1 per payout      min/max : amount rolled when it drops
-- Keep drops cheap: cash stays the main income, materials are the side reward.
-- Tier 1 jobs hand out common scrap, Tier 2 jobs hand out workshop materials.
Config = Config or {}

Config.JobItemDrops = {
    Enabled = true,
    -- Anti-farming: payouts per player and job per hour that may still roll drops.
    MaxPayoutsPerHour = 20,
    Jobs = {
        -- Tier 2 (delivery 15)
        delivery = {
            { item = 'nails',  min = 1, max = 2, chance = 0.50 },
            { item = 'string', min = 1, max = 1, chance = 0.35 },
            { item = 'cloth',  min = 1, max = 1, chance = 0.20 },
        },
        -- Tier 2 (taxi 15)
        taxi = {
            { item = 'cloth',  min = 1, max = 1, chance = 0.40 },
            { item = 'string', min = 1, max = 1, chance = 0.25 },
        },
        -- Tier 2 (boats)
        boats = {
            { item = 'string', min = 1, max = 2, chance = 0.50 },
            { item = 'wood',   min = 1, max = 2, chance = 0.40 },
            { item = 'nails',  min = 1, max = 1, chance = 0.30 },
        },
    },
}
end

-- Source section: config/character_service.lua
do

Config = Config or {}

Config.CharacterService = Config.CharacterService or {
    MaxJobs = 0, -- 0 = no limit (jrs_multijob matches)
    JobSwitchCooldownSeconds = 10,
    DefaultDuty = false,
    PersistHealthStamina = true,
    OfflineLookupLimit = 50,
    Skills = {
        Mining = { maxLevel = 100, xpPerLevel = 100 },
        Lumberjack = { maxLevel = 100, xpPerLevel = 100 },
        Fishing = { maxLevel = 100, xpPerLevel = 100 },
        Hunting = { maxLevel = 100, xpPerLevel = 100 },
        Farming = { maxLevel = 100, xpPerLevel = 100 },
        HorseTraining = { maxLevel = 100, xpPerLevel = 100 },
    }
}
end

-- Source section: modules/notify/config.lua
do
-- ============================================================================
--  jrs_notify / config.lua
--  The single notification configuration for the whole jrs_core server.
--
--  jrs_notify is the ONLY resource that renders notifications. jrs_core,
--  jrs_ranch, jrs_farming, jrs_inventory, jrs_lib and every job script route
--  their messages here, so the values below decide the look, the branding, the
--  position and the sounds of every message a player ever sees.
-- ============================================================================

Config = Config or {}

Config.Notifications = {
    -- Master switch. When false, jrs_notify renders nothing and its exports
    -- return false, so callers fall back to their own native notification
    -- instead of silently losing the message.
    Enabled = true,

    -- Milliseconds a toast stays on screen when the caller gives no duration.
    DefaultDuration = 4500,

    -- Clamp, so a bad caller cannot pin a toast on screen forever or flash one
    -- for a single frame.
    MinimumDuration = 1200,
    MaximumDuration = 30000,

    -- Server brand. Every notification on the server is rendered by this NUI,
    -- so this one value decides the name shown on all of them. Set to '' to
    -- turn branding off entirely.
    Brand = 'jrs_core',

    -- Append the calling resource to the brand, e.g. "jrs_core | Mining".
    -- The source is taken from the export/event caller, not from the message.
    ShowSource = true,

    -- Where toasts dock. MenuOpenPosition is used while a script has told us a
    -- fullscreen menu is open (exports.jrs_core:SetMenuOpen(true)).
    ClosedPosition = 'top-right',
    MenuOpenPosition = 'top-right',

    -- Most toasts visible at once; the oldest is dropped past this.
    MaxVisible = 4,

    -- jrs_core also exposes a set of legacy helpers that used to draw the raw
    -- RDR2 notification feed: NotifyLeft, NotifyRightTip, NotifyTip, NotifyTop,
    -- NotifyObjective, NotifyCenter, NotifyBottomRight, NotifyAdvanced and the
    -- matching jrs_core:send*Notification net events. About two hundred call
    -- sites across the server still use them. With this true they render as the
    -- same unified toast as everything else, so the server has exactly one
    -- notification surface. Set it false to give those helpers their original
    -- Red Dead feed back - the toast API keeps working either way.
    RouteLegacyNativeFeed = true,

    Sound = {
        Enabled = true,
        Volume = 0.22,
        MinimumGapMs = 500,
        -- false = silent for that type.
        Files = {
            info    = false,
            success = 'sounds/collect_success.mp3',
            warning = 'sounds/collect_fail.mp3',
            error   = 'sounds/collect_fail.mp3',
            reward  = 'sounds/coins.mp3',
        }
    },

    -- Legacy DisplayLeftNotification(title, text, icon, duration) passes an
    -- item name as the icon. When this is set, jrs_notify tries that item's
    -- inventory artwork and quietly keeps the type glyph if it does not exist.
    ItemImagePath = 'nui://jrs_inventory/html/images/items/%s.png',
}

-- Words that decide the icon when a caller does not pass an explicit type.
-- Checked in order: error, then reward, then success; anything else is info.
Config.NotificationKeywords = {
    error = {
        'not enough', 'invalid', 'failed', 'denied', 'cannot', "can't", 'must ',
        'need ', 'cancel', 'not found', 'disabled', 'no space', 'no slots',
        'too far', 'wrong', 'error', 'missing', 'busy', 'already',
    },
    reward = {
        'sold', 'reward', 'withdrawn', 'deposited', 'earned', 'received',
        'payout', 'paid', 'bonus', 'you got',
    },
    success = {
        'success', 'placed', 'completed', 'complete', 'following', 'purchased',
        'bought', 'saved', 'added', 'done', 'unlocked', 'welcome',
    },
    warning = {
        'warning', 'careful', 'caution', 'about to', 'low ',
    },
}
end

