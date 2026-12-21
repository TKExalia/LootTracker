-- Confirmed commodity buyouts only. The Forever 2026-12-21 trace shows
-- Start -> price quote -> matching Confirm -> success -> exact wallet
-- decrease. Support the two last events in either order, but reject
-- ambiguous transactions instead of using a market estimate or wallet alone.
local _, LL = ...
local Purchases = {}
LL.AuctionPurchases = Purchases
local quote, pending
local QUOTE_TTL, PURCHASE_TTL = 30, 5

local function integer(v, min)
    return type(v) == "number" and v >= min and v < math.huge and v % 1 == 0
end
local function trace(fmt, ...)
    LL.Tracker.Trace("AH purchase: " .. fmt, ...)
end
local function discard(reason)
    if pending then trace("unconfirmed item=%d qty=%d expected=%d: %s", pending.id, pending.qty, pending.copper, reason) end
    quote, pending = nil, nil
end
local function record(p)
    -- Clear the pending transaction before publishing LEDGER_CHANGED so
    -- duplicate success notifications cannot repeat the expenditure.
    pending = nil
    local ok, info = pcall(LL.Items.Info, p.id)
    info = ok and LL.PlainTable(info) or nil
    local name, link
    if info then
        name, link = LL.Plain(info.name), LL.Plain(info.link)
        if type(name) ~= "string" then name = nil end
        if type(link) ~= "string" then link = nil end
    end
    if LL.Ledger.RecordAuctionPurchase(LL.Items.Key(p.id, 0), name, link, p.qty, p.copper) then
        trace("counted item=%d qty=%d spent=%d copper", p.id, p.qty, p.copper)
    end
end

-- Invoked from existing guarded AH diagnostic hooks and events, with one
-- wallet snapshot per observation. No protected calls are issued here.
function Purchases.Observe(event, t, money, ...)
    if not integer(money, 0) or type(t) ~= "number" then
        discard("wallet or clock unavailable")
        return
    end
    if pending and t-pending.at > PURCHASE_TTL then discard("confirmation expired") end
    if quote and t-quote.at > QUOTE_TTL then quote = nil end
    if event == "AUCTION_HOUSE_SHOW" then
        discard("new auction house visit")
        return
    elseif event == "post-hook StartCommoditiesPurchase" then
        discard("new commodity request")
        local id, qty = LL.Plain(select(1, ...)), LL.Plain(select(2, ...))
        if integer(id, 1) and integer(qty, 1) then quote = {id=id, qty=qty, at=t} end
        return
    elseif event == "COMMODITY_PRICE_UPDATED" then
        local cost = LL.Plain(select(2, ...))
        if pending and cost ~= pending.copper then discard("price changed after confirmation") end
        if quote and integer(cost, 1) then quote.copper, quote.at = cost, t
        elseif quote then quote = nil end
    elseif event == "post-hook ConfirmCommoditiesPurchase" then
        local id, qty = LL.Plain(select(1, ...)), LL.Plain(select(2, ...))
        -- A repeated confirm for the still-pending selection supplies no
        -- additional evidence. A different overlapping confirm is ambiguous.
        if pending then
            if id ~= pending.id or qty ~= pending.qty then discard("overlapping confirmation") end
        elseif quote and id == quote.id and qty == quote.qty and integer(quote.copper,1) then
            pending = {id=id, qty=qty, copper=quote.copper, at=t, money=money}
            quote = nil
        else
            quote = nil
            return
        end
    elseif event == "COMMODITY_PURCHASE_FAILED" or event == "COMMODITY_PRICE_UNAVAILABLE"
        or event == "post-hook CancelCommoditiesPurchase" or event == "AUCTION_HOUSE_SHOW_ERROR" then
        discard("purchase failed/cancelled")
        return
    elseif event == "post-hook PlaceBid" or event == "post-hook PostItem" or event == "post-hook PostCommodity"
        or event == "post-hook ConfirmPostItem" or event == "post-hook ConfirmPostCommodity"
        or event == "post-hook CancelAuction" or event == "AUCTION_HOUSE_AUCTION_CREATED"
        or event == "AUCTION_HOUSE_POST_ERROR" then
        discard("different auction action")
        return
    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
        -- Commodity success also emits auctionID 0. Nonzero IDs are
        -- other transactions, not a second commodity success.
        if LL.Plain(select(1,...)) ~= 0 then
            discard("different completed auction")
            return
        end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        quote = nil
    end
    local p = pending
    if not p then return end
    if event == "COMMODITY_PURCHASE_SUCCEEDED" then p.succeeded = true end
    -- A single exact debit is required. Reject partial/combined changes,
    -- refunds, other purchases and unrelated incoming gold in this window.
    if money ~= p.money then
        if not p.debited and p.money-money == p.copper then
            p.debited = true
            p.money = money
        else
            discard("wallet change did not match quote")
            return
        end
    end
    if p.succeeded and p.debited then record(p) end
end

-- The AH diagnostic observer has a short post-close grace period. Opening
-- a mailbox or merchant is a hard boundary: their money is not AH spend.
for _, event in ipairs({"MAIL_SHOW", "MERCHANT_SHOW", "PLAYER_LOGOUT"}) do
    pcall(LL.RegisterEvent,event,function() discard("left auction transaction context") end)
end
