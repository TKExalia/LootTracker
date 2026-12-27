-- Report: the view model.
--
-- Turns a ledger scope plus pricing, filters and settings into what the
-- window shows: sorted mob sections with priced entries, totals and rates.
-- It is a pure function of that state, and both the window and the chat
-- output read from it, so the two can never disagree.

local _, LL = ...

local Report = {}
LL.Report = Report

local Items, Ledger, Pricing = LL.Items, LL.Ledger, LL.Pricing

local EMPTY = {}
local MIN_RATE_SECONDS = 60
function Report.CoinIcon(copper)
    if copper >= 10000 then return "Interface\\Icons\\INV_Misc_Coin_02" end
    if copper >= 100 then return "Interface\\Icons\\INV_Misc_Coin_04" end
    return "Interface\\Icons\\INV_Misc_Coin_06"
end

local function itemEntry(itemKey, rec, unclaimed, state)
    local link = rec.link
    local unitPrice, label
    if not unclaimed then
        if rec.purchaseCopper ~= nil and (rec.count or 0) > 0 then
            unitPrice, label = math.floor(rec.purchaseCopper / rec.count + 0.5), "average paid"
        elseif rec.saleCopper ~= nil and (rec.count or 0) > 0 then
            unitPrice, label = math.floor(rec.saleCopper / rec.count + 0.5), "vendor sale"
        else
            unitPrice, label = Pricing.GetBestPrice(itemKey, link)
        end
        if not unitPrice then state.anyUnpriced = true end
    end
    local query = link or itemKey
    local metadata = state.metadata[query]
    if not metadata then
        local info = Items.Info(query)
        metadata = { info = info, icon = Items.Icon(query) or (info and info.icon) }
        state.metadata[query] = metadata
    end
    local info = metadata.info
    local saleCopper = rec.saleCopper
    local creditedCopper = rec.creditedCopper or 0
    local countAllSales = not unclaimed and saleCopper ~= nil and state.countAllVendorSales == true
    local saleValue = countAllSales and saleCopper or creditedCopper
    return {
        kind = "item",
        itemKey = itemKey,
        link = link,
        name = rec.name or (info and info.name) or itemKey,
        count = rec.count or 0,
        unitPrice = unitPrice,
        priceLabel = label,
        consumed = unclaimed and 0 or (rec.consumed or 0),
        value = unclaimed and 0 or (rec.purchaseCopper ~= nil and rec.purchaseCopper or (saleCopper ~= nil and saleValue or ((unitPrice or 0) * math.max(0, (rec.count or 0) - (rec.consumed or 0))))),
        purchaseCopper = rec.purchaseCopper,
        saleCopper = rec.saleCopper,
        creditedQty = rec.creditedQty or 0,
        creditedCopper = creditedCopper,
        countedQty = countAllSales and (rec.count or 0) or (rec.creditedQty or 0),
        countAllVendorSales = countAllSales,
        unclaimed = unclaimed,
        icon = metadata.icon,
        quality = info and info.quality or 1,
    }
end

local function sortEntries(entries)
    table.sort(entries, function(a, b)
        local au, bu = a.unclaimed or false, b.unclaimed or false
        if au ~= bu then return not au end
        if au then
            if a.count ~= b.count then return a.count > b.count end
            return (a.name or "") < (b.name or "")
        end
        if a.value ~= b.value then return a.value > b.value end
        if a.kind ~= b.kind then return a.kind == "coin" end
        return (a.name or "") < (b.name or "")
    end)
end

local function visibleItem(key, rec)
    -- Actual expenditure is not a loot valuation, and filtering a drop
    -- must not erase money already spent on that item.
    if rec.purchaseCopper ~= nil then return true end
    if Ledger.IsFiltered(key) then return false end
    if LL.DB.settings.hideQuestItems then
        local info = Items.Info(rec.link or key)
        if info and info.classID == 12 then return false end
    end
    return true
end

local function buildEntries(items, unclaimedItems, coin, state, showUnclaimed)
    local entries = {}
    local itemValue = 0
    for itemKey, rec in pairs(items or {}) do
        if visibleItem(itemKey, rec) then
            local e = itemEntry(itemKey, rec, false, state)
            itemValue = itemValue + e.value
            entries[#entries + 1] = e
        end
    end
    if showUnclaimed then
        for itemKey, rec in pairs(unclaimedItems or {}) do
            if visibleItem(itemKey, rec) then
                entries[#entries + 1] = itemEntry(itemKey, rec, true, state)
            end
        end
    end
    if (coin or 0) > 0 then
        entries[#entries + 1] = {
            kind = "coin", name = "Coin", count = coin, value = coin, icon = Report.CoinIcon(coin), quality = 1, unclaimed = false,
        }
    end
    sortEntries(entries)
    return entries, itemValue
end

Report.GroupOptions = {
    {"corpse", "Corpses"}, {"skin", "Skinning"},
    {"quest", "Quests"}, {"object", "Objects"}, {"mining", "Mining"}, {"herbalism", "Herbalism"},
    {"container", "Containers"}, {"scroll", "Comprehend Scroll"}, {"roll", "Group Loot"}, {"disenchant", "Disenchanting"},
}
Report.CategoryOptions = {
    {"corpse", "Corpses"}, {"playercorpse", "Player Corpses"}, {"roll", "Group Loot"}, {"skin", "Skinning"},
    {"fishing", "Fishing"}, {"container", "Containers"}, {"scroll", "Comprehend Scroll"}, {"disenchant", "Disenchanting"},
    {"quest", "Quests"}, {"object", "Objects"}, {"mining", "Mining"}, {"herbalism", "Herbalism"}, {"craft", "Crafting"}, {"vendor", "Vendor Sales"}, {"auction", "Auction Purchases"}, {"vendorpurchase", "Vendor Purchases"}, {"other", "Other Loot"},
}
local function category(id, rec)
    if not id then return "other" end
    if id == -1 then return "fishing" end
    if id == -6 then return "craft" end
    if id == -7 then return "vendor" end
    if id == -8 then return "auction" end
    if id == -9 then return "vendorpurchase" end
    if id == -2 or (id < 0 and (-id) % 1 == 0.125) then return "disenchant" end
    if id == -5 then return "playercorpse" end
    if id > 0 then return "corpse" end
    if id <= -1000000000 then return "roll" end
    local fraction = (-id) % 1
    if id == -4 or fraction == 0.25 then return "skin" end
    if fraction == 0.75 then return "quest" end
    if fraction == 0.5 then return "object" end
    if fraction == 0.375 then return "mining" end
    if fraction == 0.625 then return "herbalism" end
    if id == -3 or (id < -1000 and id > -1000000000) then
        local name = (rec and rec.name) or (LL.DB.npcNames and LL.DB.npcNames[id])
        if name and name:match("^Scroll:") then return "scroll" end
        return "container"
    end
end
local function groupSections(sections, settings)
    local out, groups = {}, {}
    for _, sec in ipairs(sections) do
        local cat = category(sec.npcID, sec)
        if cat and settings["group_" .. cat] then
            local g = groups[cat]
            if not g then
                local name
                for _, opt in ipairs(Report.GroupOptions) do if opt[1] == cat then name = opt[2] end end
                g = {group = cat, name = name, kills = 0, nodeCount = (cat == "mining" or cat == "herbalism") and 0 or nil, actions = cat ~= "corpse" and cat ~= "roll" and 0 or nil,
                    coin = 0, itemValue = 0, value = 0, lastUpdate = 0, entries = {}, index = {},
                    collapsed = settings.collapsed["group_" .. cat] == true}
                groups[cat] = g
                out[#out+1] = g
            end
            g.kills = g.kills + sec.kills
            if g.actions then g.actions = g.actions + (sec.actions or 0) end
            if g.nodeCount then g.nodeCount = g.nodeCount + (sec.nodeCount or 0) end
            g.coin = g.coin + sec.coin
            g.itemValue = g.itemValue + sec.itemValue
            g.value = g.value + sec.value
            g.lastUpdate = math.max(g.lastUpdate, sec.lastUpdate)
            for _, e in ipairs(sec.entries) do
                local key = e.kind == "coin" and "coin" or (e.itemKey .. (e.unclaimed and ":other" or ":own"))
                local target = g.index[key]
                if not target then
                    target = {}
                    for k,v in pairs(e) do target[k] = v end
                    target.npcID = nil
                    g.index[key] = target
                    g.entries[#g.entries+1] = target
                else
                    target.count = target.count + e.count
                    target.value = target.value + e.value
                    target.consumed = (target.consumed or 0) + (e.consumed or 0)
                    if target.kind == "coin" then target.icon = Report.CoinIcon(target.value) end
                end
            end
        else
            out[#out+1] = sec
        end
    end
    for _, g in pairs(groups) do g.index = nil; sortEntries(g.entries) end
    return out
end

-- Value per observed source action, using the same net valuation as the ledger.
function Report.SourceAverage(section, snapshot)
    local id, group = section.npcID, section.group
    if section.isOther or group == "roll" or (id and id <= -1000000000) then return nil end
    local cat = group or (id and category(id, snapshot.mobs[id]))
    local label = ({corpse="kill", playercorpse="corpse", skin="skin", quest="quest", object="object", mining="node", herbalism="node", container="opening", scroll="comprehension"})[cat]
    if id == -1 then label = "catch" elseif cat == "disenchant" then label = "disenchant" end
    if not label then return nil end
    local count, value, incomplete = 0, 0, false
    local records = group and snapshot.mobs or (id and {[id]=snapshot.mobs[id]} or {})
    for npcID, rec in pairs(records) do
        if (group and category(npcID, rec) == group) or (not group and npcID == id) then
            count = count + (cat == "corpse" and (rec.kills or 0) or (cat == "mining" or cat == "herbalism") and (rec.nodeCount or 0) or (rec.actions or 0))
            value = value + (rec.coin or 0)
            for key, item in pairs(rec.items or {}) do
                if visibleItem(key, item) then
                    local qty = math.max(0, (item.count or 0) - (item.consumed or 0))
                    if qty > 0 then
                        local price = Pricing.GetBestPrice(key, item.link)
                        if not price then incomplete = true end
                        value = value + qty * (price or 0)
                    end
                end
            end
        end
    end
    return count > 0 and value / count or nil, label, count, incomplete
end

local function knownName(id, rec)
    local cached = LL.DB.npcNames and LL.DB.npcNames[id]
    local name = rec.name
    local unknown = not name or name:match("^Object #%d+$") or name:match("^Unknown %(#%d+%)$")
    if not unknown then return name end
    if cached and not cached:match("^Object #%d+$") and not cached:match("^Unknown %(#%d+%)$") then return cached end
    if LL.ResolveSourceName then return LL.ResolveSourceName(id) or name end
    return name
end
local function sourceName(id, rec)
    local name = knownName(id, rec)
    if not name then return "Unknown (#" .. tostring(id) .. ")" end
    if id <= -1000000000 then return "GL - " .. name:gsub(" %(Group Loot%)$", "") end
    return name
end

function Report.IsPurchaseCategory(cat)
    return cat == "auction" or cat == "vendorpurchase"
end

function Report.Build(scope, archived, grouped, search)
    scope = scope or "session"
    local settings = LL.DB.settings
    local showUnclaimed = settings.showUnclaimed ~= false
    local state = { anyUnpriced = false, metadata = {} }
    local sections = {}
    local snapshot = archived and archived.snapshot or Ledger.Snapshot(scope)

    local query = (search or ""):match("^%s*(.-)%s*$"):lower()
    local hidden = false
    for _, opt in ipairs(Report.CategoryOptions) do
        if settings["show_" .. opt[1]] == false then hidden = true; break end
    end
    if query ~= "" or hidden then
        local filtered = {mobs={}, unattributed={items={}, unclaimed={}, coin=0}}
        for id, rec in pairs(snapshot.mobs) do
            local name = sourceName(id, rec)
            if settings["show_" .. (category(id, rec) or "other")] ~= false and name:lower():find(query, 1, true) then filtered.mobs[id] = rec end
        end
        if settings.show_other ~= false and ("other loot"):find(query, 1, true) then filtered.unattributed = snapshot.unattributed end
        snapshot = filtered
        if query ~= "" then grouped = false end -- preserve individual sources during search
    end

    for npcID, rec in pairs(snapshot.mobs) do
        local cat = category(npcID, rec)
        local purchase = Report.IsPurchaseCategory(cat)
        local commerce = cat == "craft" or cat == "vendor" or purchase
        local entryState = (cat == "vendor" or purchase) and {anyUnpriced=false, metadata=state.metadata, countAllVendorSales=cat == "vendor" and settings.countAllVendorSales == true} or state
        local entries, itemValue = buildEntries(rec.items, rec.unclaimed, rec.coin, entryState, showUnclaimed)
        local creditedQty, countedQty, creditedSaleCopper, grossSaleCopper = 0, 0, 0, 0
        if commerce then
            for _, entry in ipairs(entries) do
                entry.commerce = cat
                creditedQty = creditedQty + (entry.creditedQty or 0)
                countedQty = countedQty + (entry.countedQty or 0)
                creditedSaleCopper = creditedSaleCopper + (entry.creditedCopper or 0)
                grossSaleCopper = grossSaleCopper + (entry.saleCopper or 0)
            end
        end
        -- Corpses and identifiable named containers have observed drop samples.
        -- Fractional source IDs (objects, quests and skinning), fishing and
        -- disenchanting intentionally do not expose drop-rate tooltips.
        local sampledSource = npcID > 0 or (npcID < -1000 and npcID > -1000000000 and npcID % 1 == 0)
        if sampledSource then
            for _, entry in ipairs(entries) do
                if entry.kind == "coin" and npcID > 0 then
                    entry.npcID = npcID
                    entry.coinSamples, entry.coinHits, entry.coinObserved = rec.coinSamples, rec.coinHits, rec.coinObserved
                    entry.coinMin, entry.coinMax = rec.coinMin, rec.coinMax
                elseif entry.kind == "item" then
                    entry.npcID = npcID
                    entry.dropSamples = rec.dropSamples
                    entry.dropHits = (rec.dropHits or EMPTY)[entry.itemKey] or 0
                    entry.quantitySamples = rec.quantitySamples
                    entry.quantityHits = (rec.quantityHits or EMPTY)[entry.itemKey] or 0
                    entry.dropQuantity = (rec.dropQuantity or EMPTY)[entry.itemKey] or 0
                    entry.quantityMin = (rec.quantityMin or EMPTY)[entry.itemKey]
                    entry.quantityMax = (rec.quantityMax or EMPTY)[entry.itemKey]
                end
            end
        end
        local hideQuest = category(npcID, rec) == "quest" and (settings.hideZeroQuests or settings.hideQuestItems) and (rec.coin or 0) == 0
        if hideQuest then
            for _, e in ipairs(entries) do
                if e.kind == "item" and (e.value > 0 or (e.unitPrice == nil and not e.unclaimed)) then hideQuest = false; break end
            end
        end
        if not hideQuest then
        sections[#sections + 1] = {
            npcID = npcID,
            category = cat,
            creditedQty = creditedQty,
            countedQty = countedQty,
            creditedSaleCopper = creditedSaleCopper,
            countAllVendorSales = entryState.countAllVendorSales,
            grossSaleCopper = grossSaleCopper,
            name = sourceName(npcID, rec),
            unnamed = knownName(npcID, rec) == nil,
            kills = rec.kills or 0,
            actions = rec.actions,
            nodeCount = (cat == "mining" or cat == "herbalism") and (rec.nodeCount or 0) or nil,
            coin = rec.coin or 0,
            itemValue = itemValue,
            value = itemValue + (rec.coin or 0),
            entries = entries,
            lastUpdate = rec.lastUpdate or 0,
            collapsed = settings.collapsed[npcID] == true,
        }
        end
    end

    if grouped then sections = groupSections(sections, settings) end

    if settings.sortMode == "value" then
        table.sort(sections, function(a, b)
            if a.value ~= b.value then return a.value > b.value end
            if a.kills ~= b.kills then return a.kills > b.kills end
            return a.name < b.name
        end)
    else
        table.sort(sections, function(a, b)
            if a.lastUpdate ~= b.lastUpdate then return a.lastUpdate > b.lastUpdate end
            return a.name < b.name
        end)
    end

    local totals = Ledger.Totals(scope, snapshot)
    local itemValue = 0
    local craftedValue, vendorProceeds, creditedVendorProceeds, grossVendorProceeds, auctionSpent, vendorSpent = 0, 0, 0, 0, 0, 0
    for _, sec in ipairs(sections) do
        if sec.category == "auction" then
            auctionSpent = auctionSpent + sec.itemValue
        elseif sec.category == "vendorpurchase" then
            vendorSpent = vendorSpent + sec.itemValue
        elseif sec.category == "vendor" then
            vendorProceeds = vendorProceeds + sec.itemValue
            creditedVendorProceeds = creditedVendorProceeds + (sec.creditedSaleCopper or 0)
            grossVendorProceeds = grossVendorProceeds + (sec.grossSaleCopper or 0)
        else
            itemValue = itemValue + sec.itemValue
            if sec.category == "craft" then craftedValue = craftedValue + sec.itemValue end
        end
    end

    local other = snapshot.unattributed
    local otherEntries, otherValue = buildEntries(other.items, other.unclaimed, other.coin, state, showUnclaimed)
    if #otherEntries > 0 then
        itemValue = itemValue + otherValue
        sections[#sections + 1] = {
            npcID = nil,
            isOther = true,
            name = "Other loot",
            kills = 0,
            coin = other.coin or 0,
            itemValue = otherValue,
            value = otherValue + (other.coin or 0),
            entries = otherEntries,
            lastUpdate = 0,
            collapsed = settings.collapsed.other == true,
        }
    end

    local result = {
        sections = sections,
        anyUnpriced = state.anyUnpriced,
        totals = {
            kills = totals.kills,
            coin = totals.coin + vendorProceeds,
            itemCount = totals.itemCount,
            itemValue = itemValue,
            grossTotal = itemValue + totals.coin + vendorProceeds,
            total = itemValue + totals.coin + vendorProceeds - auctionSpent - vendorSpent,
            craftedValue = craftedValue,
            vendorProceeds = vendorProceeds,
            creditedVendorProceeds = creditedVendorProceeds,
            grossVendorProceeds = grossVendorProceeds,
            auctionSpent = auctionSpent,
            vendorSpent = vendorSpent,
        },
    }

    if scope ~= "alltime" then
        local seconds = archived and archived.activeSeconds or Ledger.ScopeSeconds(scope)
        result.totals.activeSeconds = seconds
        if seconds >= MIN_RATE_SECONDS then
            local hours = seconds / 3600
            result.totals.goldPerHour = result.totals.total / hours
            result.totals.killsPerHour = totals.kills / hours
            for _, sec in ipairs(sections) do
                if sec.nodeCount then sec.goldPerHour = sec.value / hours end
            end
        end
    end

    return result
end

-- Independent bestiary view: never applies category grouping or session filters.
-- Gross claimed loot per kill, independent of inventory consumption and display filters.
local function grossAverage(rec, prices, count, label)
    if not count or count <= 0 then return nil end
    local value, incomplete = rec.coin or 0, false
    for key, item in pairs(rec.items or {}) do
        local price
        if prices then price = prices[key] else price = Pricing.GetBestPrice(key,item.link) end
        if not price then incomplete = true end
        value = value + (price or 0) * (item.count or 0)
    end
    return value / count, label, count, incomplete
end

function Report.MonsterAverage(rec, prices)
    return grossAverage(rec, prices, rec and rec.kills, "kill")
end

function Report.NodeAverage(rec)
    if not rec or not next(rec.items or {}) then return nil end
    return grossAverage(rec, nil, rec.nodeCount, "node")
end

local function bundledMobs()
    if LL.DB.settings.useBundledSamples == false then return EMPTY end
    return LL.BundledSamples and LL.BundledSamples.mobs or EMPTY
end

-- Only verified solo observations have compatible denominators. A mixed
-- claimed-loot record must never enter a shared farming estimate.
local function completeSolo(rec)
    local n = rec and rec.kills
    if type(n) ~= "number" or n <= 0 or rec.dropSamples ~= n or rec.quantitySamples ~= n
        or rec.coinSamples ~= n or rec.coin ~= (rec.coinObserved or 0) then return false end
    for _, field in ipairs({"items","dropHits","quantityHits","dropQuantity","quantityMin","quantityMax"}) do
        if type(rec[field]) ~= "table" then return false end
    end
    for key, item in pairs(rec.items) do
        local hits, qty = rec.quantityHits[key], rec.dropQuantity[key]
        local low, high = rec.quantityMin[key], rec.quantityMax[key]
        if type(hits) ~= "number" or hits <= 0 or hits > n or rec.dropHits[key] ~= hits
            or type(qty) ~= "number" or qty ~= item.count or type(low) ~= "number" or type(high) ~= "number" or low <= 0 or high < low
            or qty < low*hits or qty > high*hits then return false end
    end
    for _, field in ipairs({"dropHits","quantityHits","dropQuantity","quantityMin","quantityMax"}) do
        for key in pairs(rec[field]) do if not rec.items[key] then return false end end
    end
    local hits = rec.coinHits or 0
    return hits >= 0 and hits <= n and (hits == 0 and rec.coin == 0
        or hits > 0 and rec.coinMin and rec.coinMax and rec.coinMin > 0
        and rec.coinMax >= rec.coinMin and rec.coin >= hits*rec.coinMin and rec.coin <= hits*rec.coinMax)
end

-- Legacy exports carry no contributor ID. Check whether the account's
-- complete distribution could contain the entire reviewed snapshot. This
-- includes every item, coin range and feasible residual count, not just
-- the number of kills. It also recognises subsequent cumulative samples.
-- This is conservative evidence of possible overlap, not proof of identity.
local function containsDistribution(hits, total, low, high, oldHits, oldTotal, oldLow, oldHigh, extra)
    local h, q = hits-oldHits, total-oldTotal
    if h < 0 or h > extra or q < 0 then return false end
    if oldHits > 0 and (not low or not high or low > oldLow or high < oldHigh) then return false end
    if h == 0 then
        return q == 0 and low == oldLow and high == oldHigh
    end
    return low and high and q >= h*low and q <= h*high
end

local function possiblyContains(rec, bundled)
    if not completeSolo(rec) or rec.kills < bundled.kills then return false end
    local extra = rec.kills-bundled.kills
    if not containsDistribution(rec.coinHits or 0,rec.coin,rec.coinMin,rec.coinMax,
        bundled.coinHits or 0,bundled.coin,bundled.coinMin,bundled.coinMax,extra) then return false end
    for key in pairs(bundled.items) do
        if not rec.items[key] then return false end
    end
    for key in pairs(rec.items) do
        if not containsDistribution(rec.quantityHits[key],rec.dropQuantity[key],rec.quantityMin[key],rec.quantityMax[key],
            bundled.quantityHits[key] or 0,bundled.dropQuantity[key] or 0,bundled.quantityMin[key],bundled.quantityMax[key],extra) then return false end
    end
    return true
end

-- Merge into a detached view only, so accumulated quantities, hit counts,
-- ranges and denominators are weighted by the actual number of samples.
-- Never write shared observations to the personal ledger or export.
function Report.MonsterRecord(id, mobs, solo)
    local personal = solo[id]
    local bundled = bundledMobs()[id]
    if bundled then
        if completeSolo(personal) then
            local account = Ledger.FarmingMobs("accountLifetime")[id]
            if possiblyContains(account, bundled) or (personal ~= account and possiblyContains(personal, bundled)) then
                return personal, "solo", personal.kills, 0, true
            end
            local blank = {items={},unclaimed={},coin=0}
            local merged = Ledger.MergeSnapshots({
                {mobs={[id]=bundled},unattributed=blank},
                {mobs={[id]=personal},unattributed=blank},
            }).mobs[id]
            merged.classification = bundled.classification
            return merged, "combined", personal.kills, bundled.kills
        end
        return bundled, "bundled", 0, bundled.kills
    end
    if personal then return personal, "solo", personal.kills, 0 end
    return mobs[id], "mixed"
end

function Report.Bestiary(scope, search, sort, minimum, classification, zoneKey)
    local out, state = {}, {metadata={}, anyUnpriced=false}
    local query = (search or ""):lower()
    local mobs = Ledger.Mobs(scope)
    local solo = Ledger.FarmingMobs(scope)
    local shared = bundledMobs()
    local locations
    if zoneKey then
        local record = Ledger.BestiaryLocations()[zoneKey]
        locations = record and record.mobs or EMPTY
    end
    local ids = {}
    for id in pairs(mobs) do ids[id] = true end
    for id in pairs(solo) do ids[id] = true end
    for id in pairs(shared) do ids[id] = true end
    for id in pairs(ids) do
        local rec, origin, personalSamples, bundledSamples, possibleOverlap = Report.MonsterRecord(id, mobs, solo)
        local mixed, bundled, combined = origin == "mixed", origin == "bundled", origin == "combined"
        local kills = rec.kills or 0
        local class = (LL.DB.npcClassifications or EMPTY)[id] or (shared[id] and shared[id].classification) or "unknown"
        if id > 0 and (not locations or locations[id]) and kills >= math.max(1, minimum or 1) and (not classification or classification == "all" or classification == class) then
            local name = sourceName(id, rec)
            local match = name:lower():find(query, 1, true)
            local entries, prices = {}, {}
            for key, item in pairs(rec.items or {}) do
                local e = itemEntry(key, item, false, state)
                if e.name:lower():find(query, 1, true) then match = true end
                -- Gross observed drops, not remaining inventory after consumption.
                e.value = (e.unitPrice or 0) * e.count
                prices[key] = e.unitPrice
                e.rate = (rec.dropSamples or 0) > 0 and ((rec.dropHits or EMPTY)[key] or 0) / rec.dropSamples or nil
                local hits = (rec.quantityHits or EMPTY)[key] or 0
                e.average = hits > 0 and ((rec.dropQuantity or EMPTY)[key] or 0) / hits or nil
                e.minimum, e.maximum = (rec.quantityMin or EMPTY)[key], (rec.quantityMax or EMPTY)[key]
                e.perKill = e.value / kills
                entries[#entries+1] = e
            end
            if (rec.coin or 0) > 0 or (rec.coinHits or 0) > 0 then
                entries[#entries+1] = {kind="coin", name="Coins", value=rec.coin or 0, count=rec.coin or 0,
                    rate=(rec.coinSamples or 0)>0 and (rec.coinHits or 0)/rec.coinSamples or nil,
                    average=(rec.coinHits or 0)>0 and (rec.coinObserved or 0)/rec.coinHits or nil,
                    minimum=rec.coinMin, maximum=rec.coinMax, perKill=(rec.coin or 0)/kills,
                    icon=Report.CoinIcon(rec.coin or 0)}
            end
            if match then
                sortEntries(entries)
                local value, _, _, incomplete = Report.MonsterAverage(rec, prices)
                out[#out+1]={id=id,name=name,mixed=mixed,bundled=bundled,combined=combined,personalSamples=personalSamples,bundledSamples=bundledSamples,possibleOverlap=possibleOverlap,classification=class,kills=kills,coin=(rec.coin or 0)/kills,value=value,entries=entries,incomplete=incomplete}
            end
        end
    end
    table.sort(out,function(a,b)
        if sort ~= "name" then
            local key = sort == "kills" and "kills" or sort == "coin" and "coin" or "value"
            if a[key] ~= b[key] then return a[key] > b[key] end
        end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    return out
end
