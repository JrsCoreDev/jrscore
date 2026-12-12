-- Shared price policy. The client previews this quote; only the server authorizes payment.
ClothingPricing = {}
local Pricing = ClothingPricing
local BODY = { bodies_upper = true, bodies_lower = true }

local function round(value) return math.floor((tonumber(value) or 0) * 100 + 0.5) / 100 end
local function model(entry)
    return type(entry) == 'table' and math.max(0, math.floor(tonumber(entry.model) or 0)) or 0
end
Pricing.Round = round

function Pricing.DiscountPercent(count, job)
    local policy = ClothingConfig and ClothingConfig.Discounts
    if type(policy) ~= 'table' or policy.Enabled == false then return 0 end
    local bulk = 0
    for _, tier in ipairs(type(policy.Bulk) == 'table' and policy.Bulk or {}) do
        local threshold, percent = tonumber(tier[1]), tonumber(tier[2])
        if threshold and percent and count >= threshold then bulk = math.max(bulk, percent) end
    end
    local jobDiscount = type(policy.Jobs) == 'table' and type(job) == 'string' and tonumber(policy.Jobs[job]) or 0
    local percent = (tonumber(policy.SalePercent) or 0) + bulk + (jobDiscount or 0)
    return math.min(100, tonumber(policy.MaxPercent) or 50, math.max(0, percent))
end

function Pricing.Quote(previous, selected, options)
    local opts = type(options) == 'table' and options or {}
    local owned = type(previous) == 'table' and previous or {}
    local desired = type(selected) == 'table' and selected or {}
    local prices = ClothingConfig and ClothingConfig.Price or {}
    local categories = {}
    for category in pairs(desired) do
        if type(category) == 'string' and not BODY[category] then categories[#categories + 1] = category end
    end
    table.sort(categories)

    local quote = { lines = {}, count = 0, subtotal = 0, percent = 0, discount = 0, base = 0, total = 0 }
    local paidPieces = 0
    for _, category in ipairs(categories) do
        local chosen = model(desired[category])
        if chosen > 0 and chosen ~= model(owned[category]) and (not opts.only or opts.only[category]) then
            local price = opts.free and 0 or math.max(0, tonumber(prices[category]) or 0)
            quote.lines[#quote.lines + 1] = { category = category, model = chosen, price = round(price) }
            quote.subtotal = quote.subtotal + price
            if price > 0 then paidPieces = paidPieces + 1 end
        end
    end
    quote.count = #quote.lines
    quote.subtotal = round(quote.subtotal)
    quote.percent = opts.free and 0 or Pricing.DiscountPercent(paidPieces, opts.job)
    quote.discount = round(quote.subtotal * quote.percent / 100)
    quote.base = opts.free and 0 or round(math.max(0, tonumber(opts.base) or 0))
    quote.total = math.max(0, round(quote.subtotal - quote.discount + quote.base))
    return quote
end
