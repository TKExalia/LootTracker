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
local enchanting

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

-- Item binding is the acquisition rule, not the current soulbound status
-- of an inventory instance. Freshly looted BoE and BoU gear is transferable.
-- Quest/account-bound and unknown binding types cannot safely be auctioned.
local function transferable(info)
    return info and (info.bindType == 0 or info.bindType == 2 or info.bindType == 3)
end

local function knowsDisenchant()
    local function known(fn, ...)
        if type(fn) ~= "function" then return nil end
        local ok, value = pcall(fn, ...)
        if ok then return LL.Plain(value) end
    end
    -- Prefer the spell-book API used by SkillUpForever on this client.
    if C_SpellBook and Enum and Enum.SpellBookSpellBank then
        local value = known(C_SpellBook.IsSpellKnown, 13262, Enum.SpellBookSpellBank.Player)
        if type(value) == "boolean" then return value end
    end
    local legacy = known(IsSpellKnown, 13262)
    if type(legacy) == "boolean" then return legacy end
    local player = known(IsPlayerSpell, 13262)
    if type(player) == "boolean" then return player end
    -- Fallback for clients lacking a readable spell-known API.
    if GetProfessions and GetProfessionInfo then
        local ok, result = pcall(function()
            local first, second = GetProfessions()
            for _, profession in pairs({LL.Plain(first), LL.Plain(second)}) do
                local _, _, _, _, _, _, skillLine = GetProfessionInfo(profession)
                if LL.Plain(skillLine) == 333 then return true end
            end
            return false
        end)
        if ok and result == true then return true end
    end
    -- Missing/restricted profession information must not inflate BoP values.
    return false
end

local function canDisenchant(info)
    if transferable(info) then return true end
    if enchanting == nil then enchanting = knowsDisenchant() end
    return enchanting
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
    -- Until binding and other metadata are loaded, don't quote an AH
    -- value that could be impossible for a bind-on-pickup item.
    if not info then return nil, nil end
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
        local normal, boosted
        if canDisenchant(info) then normal, boosted = disenchantPrices(itemID) end
        -- Vendor wins ties; ordinary DE wins ties with Salvager (including
        -- shard-only and crystal-only results).
        if normal and (not bestPrice or normal > bestPrice) then
            bestPrice, bestLabel = normal, "DE"
        end
        if mode == "salvager" and boosted and (not bestPrice or boosted > bestPrice) then
            bestPrice, bestLabel = boosted, "Salvager"
        end
    elseif info.quality ~= 0 and transferable(info) then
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
    local info = Items.Info(link or itemKey)
    local rows = {}
    local function row(provider)
        local available = isAvailable(provider)
        local eligible = provider == VENDOR or (info and info.quality ~= 0 and transferable(info))
        local reason
        if available and not eligible then
            reason = not info and "item data pending"
                or info.quality == 0 and "vendor only"
                or "not transferable"
        end
        rows[#rows + 1] = {
            id = provider.id,
            label = provider.label,
            available = available,
            price = available and eligible and ask(provider, itemKey, link, itemID) or nil,
            reason = reason,
        }
    end
    row(VENDOR)
    for _, provider in ipairs(providers) do row(provider) end
    local normal, boosted
    local available = buddyAPI() ~= nil
    local reason
    if available and isEquipment(info) then
        if canDisenchant(info) then
            normal, boosted = disenchantPrices(itemID)
        else
            reason = "requires Enchanting on this character"
        end
    end
    rows[#rows+1] = { id = "disenchant", label = "DE", available = available, price = normal, reason = reason }
    rows[#rows+1] = { id = "salvager", label = "Salvager", available = available, price = boosted, reason = reason }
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
    enchanting = knowsDisenchant()
    Pricing.Refresh()
end)

-- Learning/unlearning Enchanting can change the value of nontransferable
-- gear without any auction data changing. Reprice only when eligibility changes.
local function professionChanged()
    local now = knowsDisenchant()
    if enchanting == now then return end
    enchanting = now
    Pricing.Flush()
end
LL.RegisterEvent("SKILL_LINES_CHANGED", professionChanged)
LL.RegisterEvent("SPELLS_CHANGED", professionChanged)

-- Optional pricing addons may load after PLAYER_LOGIN.
LL.RegisterEvent("ADDON_LOADED", function(_, name)
    name = LL.Plain(name)
    if name == "Auctionator" or name == "Auctioneer" or name == "DisenchantBuddy" then Pricing.Refresh() end
end)

-- Auction scans can change provider values without changing item metadata.
LL.RegisterEvent("AUCTION_HOUSE_CLOSED", function()
    Pricing.Flush()
end)
