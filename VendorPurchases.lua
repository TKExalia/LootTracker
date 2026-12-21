-- Observe existing merchant buys; never invoke protected shopping actions.
-- Require a gold-only offer, fresh secure purchase intent, exact wallet
-- debit and a matching direct item receipt or net bag addition. Confirmation can
-- arrive in either order, including before the secure post-hook.
local _, LL = ...
local Items, Ledger = LL.Items, LL.Ledger
local merchant
local QUIET, MAX_BURST = 1.5, 8
local installed = {}

local function trace(fmt, ...)
    if LL.Tracker and LL.Tracker.Trace then LL.Tracker.Trace(fmt, ...) end
end
local function integer(v, min)
    return type(v) == "number" and v >= min and v < math.huge and v % 1 == 0
end
local function clock()
    return LL.Clock and LL.Clock() or LL.Now()
end

local function snapshot()
    local ok, money = pcall(function() return LL.Plain(GetMoney()) end)
    if not ok or not integer(money, 0) then return nil end
    -- Inventory enumeration can lag or be incomplete on the Forever client.
    -- Keep the independently readable wallet; only use bag evidence if the
    -- entire observation was readable.
    local read, counts = pcall(function()
        local bags = LL.Tracker and LL.Tracker.SnapshotBags and LL.Tracker.SnapshotBags()
        if not bags then return nil end
        local out = {}
        for _, item in pairs(bags) do
            if type(item.key) ~= "string" or not integer(item.count, 1) then return nil end
            out[item.key] = (out[item.key] or 0) + item.count
        end
        return out
    end)
    return {money=money, counts=read and counts or nil}
end

local function quote(index, requested)
    local supplied = requested ~= nil
    index, requested = LL.Plain(index), LL.Plain(requested)
    if not integer(index, 1) or (supplied and requested == nil) then return nil end
    local ok, result = pcall(function()
        local name, price, batch, extended, currency, spell
        if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
            local info = LL.PlainTable(C_MerchantFrame.GetItemInfo(index))
            if not info then return nil end
            name, price, batch = LL.Plain(info.name), LL.Plain(info.price), LL.Plain(info.stackCount)
            extended, currency, spell = LL.Plain(info.hasExtendedCost), LL.Plain(info.currencyID), LL.Plain(info.spellID)
        elseif GetMerchantItemInfo then
            local n, _, p, b, _, _, _, e, c, s = GetMerchantItemInfo(index)
            name, price, batch = LL.Plain(n), LL.Plain(p), LL.Plain(b)
            extended, currency, spell = LL.Plain(e), LL.Plain(c), LL.Plain(s)
        end
        if not integer(price, 1) or not integer(batch, 1) or extended ~= false
            or (currency ~= nil and currency ~= 0) or (spell ~= nil and spell ~= 0) then return nil end
        local qty = requested == nil and batch or requested
        if not integer(qty, 1) then return nil end
        local copper = price * qty / batch
        if not integer(copper, 1) then return nil end
        local link = LL.Plain(GetMerchantItemLink(index))
        local id, suffix, linkName = Items.ParseLink(link)
        if not integer(id, 1) then return nil end
        return {key=Items.Key(id, suffix), name=name or linkName, link=link,
            qty=qty, copper=copper, batch=batch, price=price}
    end)
    return ok and result or nil
end

local function changed(a,b)
    if not a or not b then return a ~= b end
    if a.money ~= b.money then return true end
    if not a.counts or not b.counts then return a.counts ~= b.counts end
    for key, count in pairs(a.counts) do if b.counts[key] ~= count then return true end end
    for key, count in pairs(b.counts) do if a.counts[key] ~= count then return true end end
    return false
end

local function reset(m, current)
    m.baseline, m.latest = current, current
    m.requests, m.receipts, m.invalid, m.started = {}, {}, nil, nil
    m.bagsIncomplete = not current or not current.counts
    m.ticket = (m.ticket or 0) + 1
end

local function requestGroups(m)
    local groups, total = {}, 0
    for _, request in ipairs(m.requests) do
        local row = groups[request.key]
        if not row then
            row = {key=request.key, name=request.name, link=request.link, qty=0, copper=0}
            groups[request.key] = row
        end
        row.qty, row.copper = row.qty + request.qty, row.copper + request.copper
        total = total + request.copper
    end
    return groups,total
end

local function exactReceipts(groups, receipts)
    for key,row in pairs(groups) do if receipts[key] ~= row.qty then return false end end
    for key in pairs(receipts) do if not groups[key] then return false end end
    return true
end

local function exactBags(m,current,groups)
    if m.bagsIncomplete or not m.baseline.counts or not current.counts then return false end
    local before, after = m.baseline.counts, current.counts
    -- The inventory-only fallback still requires exact net additions with
    -- no unrelated changes. Direct client receipts can independently prove
    -- a delivered purchase even if another item moved or the bag data lagged.
    for key, count in pairs(before) do
        if (after[key] or 0)-count ~= (groups[key] and groups[key].qty or 0) then return false end
    end
    for key, count in pairs(after) do
        if count-(before[key] or 0) ~= (groups[key] and groups[key].qty or 0) then return false end
    end
    for key, row in pairs(groups) do
        if (after[key] or 0)-(before[key] or 0) ~= row.qty then return false end
    end
    return true
end

-- Remember the as-yet unobserved chat receipts of bag-confirmed buys.
-- A late receipt must not be reused as evidence for the next request.
local function pruneDebt(m)
    local now = clock()
    for i=#m.receiptDebt,1,-1 do
        if m.receiptDebt[i].expires < now then table.remove(m.receiptDebt,i) end
    end
end

local function confirm(m, current)
    if m.invalid or not m.baseline or not current or #m.requests == 0 then return false end
    local groups,total = requestGroups(m)
    if m.baseline.money-current.money ~= total then return false end
    local receipt = exactReceipts(groups,m.receipts)
    if not receipt and not exactBags(m,current,groups) then return false end
    pruneDebt(m)
    if not receipt then
        for key,row in pairs(groups) do
            local outstanding = row.qty-(m.receipts[key] or 0)
            if outstanding > 0 then
                m.receiptDebt[#m.receiptDebt+1] = {key=key,qty=outstanding,expires=clock()+2}
            end
        end
    end
    reset(m,current) -- consume evidence before emitting ledger events
    for _, row in pairs(groups) do
        if Ledger.RecordVendorPurchase(row.key,row.name,row.link,row.qty,row.copper) then
            trace("vendor purchase: %s x%d = %d copper (evidence=%s)", row.name or row.key,row.qty,row.copper,receipt and "receipt" or "bags")
        end
    end
    return true
end

local function expire(m)
    local current = snapshot()
    if not current or not m.latest or current.money > m.latest.money then m.invalid = true end
    if not current or not current.counts then m.bagsIncomplete = true end
    if confirm(m,current) then return end
    if #m.requests > 0 or m.invalid then
        local debit = current and m.baseline and m.baseline.money-current.money
        trace("vendor purchase: unmatched (requests=%d debit=%s invalid=%s bagsIncomplete=%s)", #m.requests,tostring(debit),tostring(m.invalid),tostring(m.bagsIncomplete))
        for key,row in pairs(requestGroups(m)) do
            local before = m.baseline and m.baseline.counts
            local after = current and current.counts
            trace("vendor purchase evidence: %s expected=%d receipt=%d bags=%s->%s",
                key,row.qty,m.receipts[key] or 0,tostring(before and (before[key] or 0)),tostring(after and (after[key] or 0)))
        end
    end
    reset(m,current)
end

local function observe(force)
    local m = merchant
    if not m then return end
    local current = snapshot()
    local activity = changed(m.latest,current) or force
    if not current or not m.baseline or not m.latest then m.invalid = true
    elseif current.money > m.latest.money then
        -- A vendor sale on its own is not a pending buy. Rebase without
        -- leaving a purchase rejection armed for the next normal action.
        if #m.requests == 0 then reset(m,current); return end
        m.invalid = true
    end
    if not current or not current.counts then m.bagsIncomplete = true end
    m.latest = current
    if confirm(m,current) then return end
    if not activity then return end
    -- Keep a short pre-hook window when bag/money events arrive first,
    -- including a bounded quiet wait for rapid multi-buy bursts.
    local now = clock()
    m.started = m.started or now
    local remaining = MAX_BURST - (now-m.started)
    if remaining <= 0 then expire(m); return end
    m.ticket = (m.ticket or 0) + 1
    local ticket = m.ticket
    if C_Timer and C_Timer.After then
        C_Timer.After(math.min(QUIET,remaining),function()
            if merchant == m and m.ticket == ticket then expire(m) end
        end)
    else
        expire(m)
    end
end

local function onBuy(index, qty)
    local m = merchant
    if not m then return end
    local request = quote(index,qty)
    if not request then
        m.invalid = true
        trace("vendor purchase: unreadable or non-gold offer")
    else
        m.requests[#m.requests+1] = request
        trace("vendor purchase request: %s x%d quote=%d (batch=%d price=%d)", request.key,request.qty,request.copper,request.batch,request.price)
    end
    observe(true)
end

local function onReceipt(_, text)
    local m = merchant
    if not m or not LL.Tracker or not LL.Tracker.ClassifyLootMessage then return end
    local kind,link,qty = LL.Tracker.ClassifyLootMessage(text)
    -- The live merchant emits the direct "You receive item:" pattern.
    -- Ordinary loot, roll announcements and crafted outputs are not buys.
    if kind ~= "pendingOwn" or not integer(qty,1) then return end
    local id,suffix = Items.ParseLink(link)
    if not integer(id,1) then return end
    local key = Items.Key(id,suffix)
    pruneDebt(m)
    for i=#m.receiptDebt,1,-1 do
        local debt = m.receiptDebt[i]
        if debt.key == key then
            local take = math.min(debt.qty,qty)
            debt.qty,qty = debt.qty-take,qty-take
            if debt.qty == 0 then table.remove(m.receiptDebt,i) end
            if qty == 0 then return end
        end
    end
    m.receipts[key] = (m.receipts[key] or 0)+qty
    trace("vendor purchase receipt: %s x%d",key,qty)
    observe(true)
end

local function incompatible()
    if merchant then merchant.invalid = true; observe(true) end
end

local function installHooks()
    for _, name in ipairs({"BuyMerchantItem","BuybackItem","RepairAllItems"}) do
        if not installed[name] and type(hooksecurefunc) == "function" and type(_G[name]) == "function" then
            local callback = name == "BuyMerchantItem" and onBuy or incompatible
            installed[name] = pcall(hooksecurefunc,name,function(...) pcall(callback,...) end)
        end
    end
end

local function optional(event, callback)
    if not pcall(LL.RegisterEvent,event,callback) then trace("vendor purchase event unavailable: %s",event) end
end
optional("MERCHANT_SHOW",function()
    installHooks()
    local current = snapshot()
    merchant = {receiptDebt={}}
    reset(merchant,current)
    trace("vendor purchase baseline: wallet=%s hook=%s bags=%s",tostring(current and current.money),tostring(installed.BuyMerchantItem),tostring(current and current.counts ~= nil))
end)
optional("CHAT_MSG_LOOT",onReceipt)
optional("PLAYER_MONEY",function() observe(false) end)
optional("BAG_UPDATE_DELAYED",function() observe(false) end)
optional("MERCHANT_UPDATE",function() observe(false) end)
optional("ITEM_PURCHASED",function(_,id)
    if merchant then
        trace("vendor ITEM_PURCHASED: %s",tostring(LL.Plain(id)))
        observe(false)
    end
end)
optional("MERCHANT_CLOSED",function()
    if merchant then expire(merchant); merchant = nil end
end)
for _, event in ipairs({"AUCTION_HOUSE_SHOW","MAIL_SHOW","TRADE_SHOW","LOOT_OPENED","QUEST_DETAIL","QUEST_COMPLETE","PLAYER_LOGOUT"}) do
    optional(event,function() merchant = nil end)
end
