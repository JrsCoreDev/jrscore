-- jrs_clothing server: server-only configuration.
-- Shared globals (read by other files of this resource): ClothingServerConfig

-- SERVER-ONLY configuration. This file is listed under server_scripts only, so
-- it is never streamed to clients. Keep secrets here, not in shared/config.lua.

ClothingServerConfig = {
    -- Optional purchase audit webhook (Discord format). Leave empty to disable.
    -- The URL is never sent to a client and never printed.
    AuditWebhook = '',

    -- Minimum milliseconds between two webhook posts (Discord rate limits).
    WebhookIntervalMs = 2500,

    -- Fitting-room routing buckets: each shopper gets a random FREE bucket in
    -- [min, max]. Keep this range clear of every other resource. Ranges in use
    -- on this server (checked 2026-10-27): jrs_core instances 1..63,
    -- jrs_stable = server id (1..~1100), jrs_gamerooms 5000+id,
    -- jrs_moonshine 7100+shell id, jrs_government 7301..7800,
    -- jrs_fasttravel 55000+server id, jrs_character creator 60000+server id,
    -- jrs_hideouts 74000+id. 90000-99999 overlaps none of them.
    ShopBucketRange = { min = 90000, max = 99999 },
}
