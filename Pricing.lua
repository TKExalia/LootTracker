-- Pricing: what an item is worth.
--
-- A provider is a small table:
--   { id = "auctionator", label = "AH", priority = 20,
--     IsAvailable = function() ... end,
--     GetPrice = function(itemKey, link, itemID) return copper or nil end }
-- Normally the highest vendor or auction quote wins. Equipment can instead
-- use vendor versus expected disenchant proceeds. Grey items are vendor-only.
-- Answers are memoised per item until Flush.

local _, LL = ...

local Pricing = {}
LL.Pricing = Pricing

local Items = LL.Items

local providers = {}
local availability = {}
local memo = {}
local pending = {}
local materialMemo = {}

local VENDOR = {
    id = "vendor",
    label = "vendor",
    priority = 0,
    IsAvailable = function() return true end,
    GetPrice = function(itemKey, link)
        local info = Items.Info(link or itemKey)
        return info and info.sellPrice or nil
    end,
}

function Pricing.Register(provider)
    for i, p in ipairs(providers) do
        if p.id == provider.id then
            providers[i] = provider
            availability[provider.id] = nil
            return
        end
    end
    providers[#providers + 1] = provider
end

function Pricing.Providers()
    return providers
end

local function isAvailable(provider)
    local cached = availability[provider.id]
    if cached ~= nil then return cached end
    local ok, result = pcall(provider.IsAvailable)
    local available = ok and result == true
    availability[provider.id] = available
    return available
end

function Pricing.Refresh()
    availability = {}
    Pricing.Flush()
end

function Pricing.Flush()
    memo = {}
    materialMemo = {}
    LL.Fire("PRICES_CHANGED")
end

-- A provider answers with copper, or nil when it has no data. Zero is a
-- real answer (a vendor that pays nothing), not a missing one.
local function ask(provider, itemKey, link, itemID, material)
    local getter = material and provider.GetMaterialPrice or provider.GetPrice
    local ok, price = pcall(getter, itemKey, link, itemID)
    if ok then price = LL.Plain(price) end
    if ok and type(price) == "number" and price >= 0 and price < math.huge then
        return math.floor(price)
    end
    return nil
end

function Pricing.EquipmentMode()
    local mode = LL.DB and LL.DB.settings and LL.DB.settings.equipmentPricing
    if mode == "disenchant" or mode == "salvager" then return mode end
    return "auction"
end

-- Conservatively treat green/blue/purple weapons and armor as potential DE
-- gear. Even when Buddy has no results for an item, do not silently use its
-- potentially inflated direct auction price in a vendor/DE mode.
local function isEquipment(info)
    return info and (info.classID == 2 or info.classID == 4)
        and (info.quality == 2 or info.quality == 3 or info.quality == 4)
end

local function buddyAPI()
    local buddy = _G.DisenchantBuddy
    local api = buddy and buddy.API and buddy.API.v1
    return api and type(api.GetDisenchantResults) == "function" and api or nil
end

-- Material proceeds use raw auction quotes, never the equipment valuation
-- policy or the vendor value of a material. This avoids recursion.
local function materialPrice(itemID)
    local cached = materialMemo[itemID]
    if cached ~= nil then return cached or nil end
    local key = Items.Key(itemID, 0)
    local best
    for _, provider in ipairs(providers) do
        if isAvailable(provider) then
            local price = ask(provider, key, nil, itemID, true)
            if price and price > 0 and (not best or price > best) then best = price end
        end
    end
    materialMemo[itemID] = best or false
    return best
end

-- Same provisional model as SkillUpForever DE v29+: conditional bonus
-- of 0.5 units on dust/essence outcomes, not on shards/crystals.
-- No consumable cost is allocated to individual disenchants.
local DUST_OR_ESSENCE = {
    [10940]=true, [11083]=true, [11137]=true, [11176]=true, [16204]=true,
    [10938]=true, [10939]=true, [10998]=true, [11082]=true,
    [11134]=true, [11135]=true, [11174]=true, [11175]=true, [16202]=true, [16203]=true,
}
local function finite(value)
    return type(value) == "number" and value >= 0 and value < math.huge
end

local function disenchantPrices(itemID)
    local api = buddyAPI()
    if not api then return nil, nil end
    local ok, results = pcall(api.GetDisenchantResults, LL.ADDON_NAME, itemID)
    if not ok or not LL.PlainTable(results) or #results == 0 then return nil, nil end
    local ordinary, boosted = 0, 0
    local hasOutcome = false
    for _, outcome in ipairs(results) do
        if not LL.PlainTable(outcome) then return nil, nil end
        local material = LL.Plain(outcome.itemId)
        local chance = LL.Plain(outcome.probability)
        local low, high = LL.Plain(outcome.minQuantity), LL.Plain(outcome.maxQuantity)
        if not finite(material) or material == 0 or material % 1 ~= 0
            or not finite(chance) or chance > 100
            or not finite(low) or not finite(high) or high < low then return nil, nil end
        if chance > 0 then
            -- Incomplete material prices invalidate the estimate rather than
            -- silently counting an unknown outcome as worthless.
            local quote = materialPrice(material)
            if not quote then return nil, nil end
            hasOutcome = true
            local quantity = (low + high) / 2
            local proceeds = quote * chance / 100 * 0.95
            ordinary = ordinary + quantity * proceeds
            boosted = boosted + (quantity + (DUST_OR_ESSENCE[material] and 0.5 or 0)) * proceeds
        end
    end
    if not hasOutcome then return nil, nil end
    return math.floor(ordinary + 0.5), math.floor(boosted + 0.5)
end

-- Returns copper, providerLabel - or nil while nothing knows the item.
function Pricing.GetBestPrice(itemKey, link)
    local mode = Pricing.EquipmentMode()
    local cached = memo[itemKey]
    if cached and cached.mode == mode then return cached.price, cached.label end
    local itemID = Items.SplitKey(itemKey)
    local info = Items.Info(link or itemKey)
    if not info and itemID then pending[itemID] = true end
    -- Until class/quality are known, defer valuation rather than temporarily
    -- inflating potentially disenchantable equipment with a direct AH quote.
    if mode ~= "auction" and not info then return nil, nil end
    local bestPrice, bestLabel, bestPriority = nil, nil, -1

    local function consider(provider)
        if not isAvailable(provider) then return end
        local price = ask(provider, itemKey, link, itemID)
        if not price then return end
        local priority = provider.priority or 0
        if not bestPrice or price > bestPrice or (price == bestPrice and priority > bestPriority) then
            bestPrice, bestLabel, bestPriority = price, provider.label, priority
        end
    end

    consider(VENDOR)
    if mode ~= "auction" and isEquipment(info) then
        local normal, boosted = disenchantPrices(itemID)
        -- Vendor wins ties; ordinary DE wins ties with Salvager (including
        -- shard-only and crystal-only results).
        if normal and (not bestPrice or normal > bestPrice) then
            bestPrice, bestLabel = normal, "DE"
        end
        if mode == "salvager" and boosted and (not bestPrice or boosted > bestPrice) then
            bestPrice, bestLabel = boosted, "Salvager"
        end
    elseif not info or info.quality ~= 0 then
        for _, provider in ipairs(providers) do consider(provider) end
    end

    if bestPrice then
        memo[itemKey] = { price = bestPrice, label = bestLabel, mode = mode }
    end
    return bestPrice, bestLabel
end

-- Every provider's answer, for /lt debugprice.
function Pricing.Explain(itemKey, link)
    local itemID = Items.SplitKey(itemKey)
    local rows = {}
    local function row(provider)
        local available = isAvailable(provider)
        rows[#rows + 1] = {
            id = provider.id,
            label = provider.label,
            available = available,
            price = available and ask(provider, itemKey, link, itemID) or nil,
        }
    end
    row(VENDOR)
    for _, provider in ipairs(providers) do row(provider) end
    local normal, boosted
    local available = buddyAPI() ~= nil
    if available and isEquipment(Items.Info(link or itemKey)) then
        normal, boosted = disenchantPrices(itemID)
    end
    rows[#rows+1] = { id = "disenchant", label = "DE", available = available, price = normal }
    rows[#rows+1] = { id = "salvager", label = "Salvager", available = available, price = boosted }
    return rows
end

LL.RegisterEvent("ITEM_DATA_LOAD_RESULT", function(_, itemID)
    itemID = LL.Plain(itemID)
    if not itemID or not pending[itemID] then return end
    pending[itemID] = nil
    for key in pairs(memo) do
        if Items.SplitKey(key) == itemID then memo[key] = nil end
    end
    LL.Fire("PRICES_CHANGED")
end)

LL.RegisterEvent("PLAYER_LOGIN", function()
    Pricing.Refresh()
end)

-- Optional pricing addons may load after PLAYER_LOGIN.
LL.RegisterEvent("ADDON_LOADED", function(_, name)
    name = LL.Plain(name)
    if name == "Auctionator" or name == "Auctioneer" or name == "DisenchantBuddy" then Pricing.Refresh() end
end)

-- Auction scans can change provider values without changing item metadata.
LL.RegisterEvent("AUCTION_HOUSE_CLOSED", function()
    Pricing.Flush()
end)
