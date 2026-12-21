-- Commerce: positively identified crafting results and verified merchant
-- sales. Match sold inventory to tracked acquisition GUIDs, retaining
-- gross receipts while crediting only the part earned in each scope.
local _, LL = ...
local Commerce = {}
LL.Commerce = Commerce
local Items, Ledger = LL.Items, LL.Ledger

local function trace(fmt, ...)
    if LL.Tracker and LL.Tracker.Trace then LL.Tracker.Trace(fmt, ...) end
end
local function integer(value, minimum)
    return type(value) == "number" and value >= minimum and value < math.huge and value % 1 == 0
end

-- The client sends the actual output rather than the recipe's nominal yield.
-- No chat/cast inference: prevents conjured food, reagent purchases, failed
-- casts and a second chat notification from becoming crafting receipts.
function Commerce.OnCraftResult(data)
    data = LL.PlainTable(data)
    if not data or LL.Plain(data.isEnchant) == true or LL.Plain(data.firstCraftReward) == true then return end
    local id, qty = LL.Plain(data.itemID), LL.Plain(data.quantity)
    local link = LL.Plain(data.hyperlink)
    if not integer(qty, 1) then return end
    local linkID, suffix, name = Items.ParseLink(link)
    if linkID then
        if integer(id, 1) and id ~= linkID then return end
        id = linkID
    end
    if not integer(id, 1) then return end
    if not linkID then
        local info = Items.Info(id)
        link, name = info and info.link, info and info.name
    end
    local key = Items.Key(id, suffix or 0)
    local guid = LL.Plain(data.itemGUID)
    if type(guid) ~= "string" or guid == "" then guid = nil end
    if Ledger.RecordCraft(key, name, link, qty, guid) then
        trace("crafted %s x%d (%s) guid=%s", tostring(name or key), qty, key, tostring(guid))
    end
end

-- Buyback entries are ordered oldest to newest. Prices are for the whole
-- sold stack. Capture all rows atomically; incomplete data isn't evidence.
local function snapshot()
    if not (GetNumBuybackItems and GetBuybackItemInfo and GetBuybackItemLink and GetMoney) then return nil end
    local ok, result = pcall(function()
        local count, money = LL.Plain(GetNumBuybackItems()), LL.Plain(GetMoney())
        if not integer(count, 0) or not integer(money, 0) then return nil end
        local rows, bagCounts = {}, {}
        local countItem = C_Item and C_Item.GetItemCount or GetItemCount
        for i=1,count do
            local name, _, copper, qty = GetBuybackItemInfo(i)
            name, copper, qty = LL.Plain(name), LL.Plain(copper), LL.Plain(qty)
            local link = LL.Plain(GetBuybackItemLink(i))
            local id, suffix, linkName = Items.ParseLink(link)
            if not id or not integer(copper, 1) or not integer(qty, 1) then return nil end
            rows[i] = {id=id, key=Items.Key(id,suffix), name=name or linkName, link=link, qty=qty, copper=copper}
            if countItem and bagCounts[id] == nil then
                local success, amount = pcall(countItem, id, false, false)
                if success and integer(LL.Plain(amount), 0) then bagCounts[id] = LL.Plain(amount) end
            end
        end
        local bags = LL.Tracker and LL.Tracker.SnapshotBags and LL.Tracker.SnapshotBags()
        return {rows=rows, money=money, bagCounts=bagCounts, bags=bags}
    end)
    return ok and result or nil
end

local function same(a,b)
    return a and b and a.key == b.key and a.qty == b.qty and a.copper == b.copper
end

local function unchanged(a,b)
    if #a ~= #b then return false end
    for i=1,#a do if not same(a[i],b[i]) then return false end end
    return true
end

-- A sell click is supporting evidence only: require an exact matching
-- inventory loss, not just a call (which can fail or act on another item).
local function clock()
    return LL.Clock and LL.Clock() or LL.Now()
end

-- A rapid sell burst may span several seconds while the client delivers
-- individual bag/wallet changes independently.
local QUIET_SECONDS, MAX_BURST_SECONDS = 1.5, 8
local USE_SECONDS = MAX_BURST_SECONDS + 2

local function matchesUses(groups, uses)
    if not uses then return false end
    local now = clock()
    for _, group in ipairs(groups) do
        for _, lost in ipairs(group.identities or {}) do
            local use = uses[lost.guid]
            if not use or use.key ~= group.key or use.beforeQty ~= lost.beforeQty or now - use.at > USE_SECONDS then return false end
        end
        if not group.identities or #group.identities == 0 then return false end
    end
    return #groups > 0
end

-- Confirm queue append/eviction against the exact wallet increase. Once
-- identical items fill the buyback list, it can remain visually unchanged.
-- A merchant event or exact matching item-use GUIDs, plus matching bag
-- losses, provides independent evidence even if GetItemCount is stale.
function Commerce.ConfirmedSales(before, after, merchantUpdate, limit, uses)
    if not before or not after then return nil end
    local old, new = before.rows, after.rows
    local gain = after.money - before.money
    if gain <= 0 then return nil end
    limit = integer(limit, 1) and limit or 12
    local identical = unchanged(old,new)
    local sum = 0
    for k=1,#new do
        local retained = #new-k
        sum = sum + new[retained+1].copper
        if sum > gain then break end
        if sum == gain and retained <= #old and (retained == #old or #new == limit or (identical and uses)) then
            local match = true
            for i=1,retained do
                if not same(old[#old-retained+i], new[i]) then match=false; break end
            end
            if match then
                local sales, counts = {}, {}
                for i=retained+1,#new do
                    local row = new[i]
                    sales[#sales+1] = row
                    counts[row.id] = (counts[row.id] or 0) + row.qty
                end
                if identical then
                    if before.bags and after.bags then
                        local groups, complete = Commerce.MatchSold(before, after, sales)
                        -- An exact use + loss is stronger than aggregate item
                        -- counts (the latter may lag behind bag updates).
                        if not complete or not (matchesUses(groups, uses) or (merchantUpdate and #new == limit)) then
                            return nil
                        end
                    else
                        -- Preserve the older fallback ONLY when GUID snapshots
                        -- are unavailable, not when they contradict a sale.
                        if not merchantUpdate or #new ~= limit then return nil end
                        for id, qty in pairs(counts) do
                            local previous, current = before.bagCounts[id], after.bagCounts[id]
                            if previous == nil or current == nil or previous-current ~= qty then return nil end
                        end
                    end
                end
                return sales
            end
        end
    end
    return nil
end

-- Combine identical confirmed buyback rows. A complete bag delta lets us
-- distinguish a previously owned item from one recorded in this scope.
local function groupedSales(sales)
    local grouped, ordered = {}, {}
    for _, row in ipairs(sales or {}) do
        local group = grouped[row.key]
        if not group then
            group = {key=row.key, name=row.name, link=row.link, qty=0, copper=0}
            grouped[row.key] = group
            ordered[#ordered+1] = group
        end
        group.qty = group.qty + row.qty
        group.copper = group.copper + row.copper
    end
    return ordered, grouped
end

function Commerce.MatchSold(before, after, sales)
    local groups, byKey = groupedSales(sales)
    if not before or not after or not before.bags or not after.bags then return groups, false end
    local losses, increases, unrelated = {}, {}, false
    for guid, item in pairs(before.bags) do
        local current = after.bags[guid]
        local left = current and current.key == item.key and current.count or 0
        local lost = item.count-left
        if lost > 0 then
            if not byKey[item.key] then unrelated = true end
            local list = losses[item.key] or {}
            losses[item.key] = list
            list[#list+1] = {guid=guid, qty=lost, beforeQty=item.count}
        end
    end
    for guid, item in pairs(after.bags) do
        local original = before.bags[guid]
        local previous = original and original.key == item.key and original.count or 0
        if item.count > previous then increases[item.key] = true end
    end
    local complete = not unrelated
    for _, group in ipairs(groups) do
        local list, count = losses[group.key] or {}, 0
        for _, lost in ipairs(list) do count = count + lost.qty end
        if count == group.qty and not increases[group.key] then
            group.identities = list
        else
            complete = false
        end
    end
    return groups, complete
end

local merchant

local function bagsEqual(a, b)
    if not a or not b then return a == b end
    for guid, item in pairs(a) do
        local current = b[guid]
        if not current or current.key ~= item.key or current.count ~= item.count then return false end
    end
    for guid in pairs(b) do if not a[guid] then return false end end
    return true
end

local function changed(a, b)
    if not a or not b then return a ~= b end
    if a.money ~= b.money or not unchanged(a.rows, b.rows) or not bagsEqual(a.bags, b.bags) then return true end
    for id, count in pairs(a.bagCounts) do if b.bagCounts[id] ~= count then return true end end
    for id, count in pairs(b.bagCounts) do if a.bagCounts[id] ~= count then return true end end
    return false
end

local function lossSummary(before, after, uses)
    if not before.bags or not after.bags then return "unavailable" end
    local lost, clicked = 0, 0
    for guid, item in pairs(before.bags) do
        local current = after.bags[guid]
        local qty = item.count - (current and current.key == item.key and current.count or 0)
        if qty > 0 then
            lost = lost + qty
            local use = uses and uses[guid]
            if use and use.key == item.key and use.beforeQty == item.count then clicked = clicked + qty end
        end
    end
    return string.format("%d lost/%d with use", lost, clicked)
end

local function settle(m, readAgain)
    if merchant ~= m then return end
    if readAgain then m.latest = snapshot() end
    local current, previous = m.latest, m.baseline
    m.queued, m.started = nil, nil
    m.ticket = (m.ticket or 0) + 1
    local sales = Commerce.ConfirmedSales(previous,current,m.updated,MAX_BUYBACK_ITEMS,m.uses)
    local hadUpdate, useCount, uses = m.updated, 0, m.uses
    for _ in pairs(uses or {}) do useCount = useCount + 1 end
    m.updated, m.uses = nil, nil
    m.baseline = current
    -- Rapid separate transactions can have several click intents before
    -- the first confirmation. Preserve only fresh, still-unchanged items.
    if sales and current.bags and uses then
        for guid, use in pairs(uses) do
            local item = current.bags[guid]
            if item and item.key == use.key and item.count == use.beforeQty and clock()-use.at <= 2 then
                m.uses = m.uses or {}
                m.uses[guid] = use
            end
        end
    end
    if not sales then
        if previous and current and current.money > previous.money then
            trace("vendor gain %d: buyback evidence did not match (rows=%d->%d limit=%s update=%s uses=%d bags=%s)",
                current.money-previous.money, #previous.rows, #current.rows, tostring(MAX_BUYBACK_ITEMS),
                tostring(hadUpdate), useCount, lossSummary(previous,current,uses))
        end
        return
    end
    local groups = Commerce.MatchSold(previous,current,sales)
    for _, row in ipairs(groups) do
        local recorded, matched = Ledger.RecordSale(row.key,row.name,row.link,row.qty,row.copper,row.identities)
        if recorded then
            trace("vendor sale: %s x%d = %d; session matched=%s; GUID evidence=%s", row.name or row.key, row.qty, row.copper,
                tostring(matched), row.identities and tostring(#row.identities) or "unavailable")
        end
    end
end

function Commerce.OnMerchantShow()
    if LL.Tracker and LL.Tracker.ResolvePendingGuids then LL.Tracker.ResolvePendingGuids("merchant open") end
    merchant = {baseline=snapshot()}
    merchant.latest = merchant.baseline
    trace("vendor tracking baseline: %s", merchant.baseline and tostring(#merchant.baseline.rows) or "unavailable")
end

function Commerce.OnMerchantChange(isMerchantUpdate, itemUse)
    local m = merchant
    if not m then return end
    local prior = m.latest
    m.latest = snapshot()
    local activity = itemUse or isMerchantUpdate or changed(prior,m.latest)
    if isMerchantUpdate then m.updated = true end
    -- Commit already-complete transactions before the next auto-sell can
    -- evict their buyback rows. Wait only when the evidence is incomplete.
    local sales = Commerce.ConfirmedSales(m.baseline,m.latest,m.updated,MAX_BUYBACK_ITEMS,m.uses)
    if sales then
        local _, complete = Commerce.MatchSold(m.baseline,m.latest,sales)
        if complete then settle(m,false); return end
    end
    -- Do not reset the baseline while a rapid sequence is still arriving.
    -- Example: three items have disappeared but only two payments arrived.
    -- A fixed deadline from the first event would throw away both the
    -- remaining payment and click identities. Restart the quiet timer on
    -- meaningful progress, with a hard bound to avoid carrying evidence
    -- across unrelated merchant actions indefinitely.
    local now = clock()
    if not m.started then m.started = now end
    local remaining = MAX_BURST_SECONDS - (now-m.started)
    if remaining <= 0 then settle(m,true); return end
    if m.queued and not activity then return end
    if not m.queued and not activity and not changed(m.baseline,m.latest) then
        m.started = nil
        return
    end
    m.queued = true
    m.ticket = (m.ticket or 0) + 1
    local ticket = m.ticket
    if C_Timer and C_Timer.After then
        C_Timer.After(math.min(QUIET_SECONDS,remaining),function()
            if merchant == m and m.ticket == ticket then settle(m,true) end
        end)
    else
        settle(m,false)
    end
end

-- Called by the existing secure bag-use post-hook. It never records a
-- sale itself. Keep only uses of a known item in the current baseline,
-- and re-check if events happened synchronously before the post-hook.
function Commerce.OnMerchantItemUse(guid, key)
    local m = merchant
    local prior = m and m.baseline and m.baseline.bags and m.baseline.bags[guid]
    if not prior or prior.key ~= key then return end
    m.uses = m.uses or {}
    m.uses[guid] = {key=key, beforeQty=prior.count, at=clock()}
    Commerce.OnMerchantChange(false,true)
end

function Commerce.OnMerchantClosed()
    local m = merchant
    if not m then return end
    if m.queued then
        if m.latest and LL.Tracker and LL.Tracker.SnapshotBags then
            m.latest.bags = LL.Tracker.SnapshotBags()
        end
        settle(m,false)
    end
    merchant = nil
end

local function optional(event, fn)
    local ok = pcall(LL.RegisterEvent,event,fn)
    if not ok then trace("commerce event unavailable: %s",event) end
end
optional("TRADE_SKILL_ITEM_CRAFTED_RESULT",function(_,data) Commerce.OnCraftResult(data) end)
optional("MERCHANT_SHOW",Commerce.OnMerchantShow)
optional("MERCHANT_UPDATE",function() Commerce.OnMerchantChange(true) end)
optional("PLAYER_MONEY",function() Commerce.OnMerchantChange(false) end)
optional("BAG_UPDATE_DELAYED",function() Commerce.OnMerchantChange(false) end)
optional("MERCHANT_CLOSED",Commerce.OnMerchantClosed)
