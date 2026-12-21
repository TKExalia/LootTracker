-- Auction House event diagnostics. The separate commodity accounting
-- state machine receives the same observed wallet and event evidence.
-- Never perform an auction action from this module.
local _, LL = ...
local open, closedAt, previousMoney
local POST_CLOSE_SECONDS = 5
local unavailableEvents, installedHooks = {}, {}

local function clock()
    local ok, value = pcall(LL.Clock)
    if ok then
        value = LL.Plain(value)
        if type(value) == "number" then return value end
    end
end

local function active(t)
    return open or (closedAt and t and t - closedAt <= POST_CLOSE_SECONDS)
end

local function wallet()
    if type(GetMoney) ~= "function" then return nil end
    local ok, value = pcall(GetMoney)
    if ok then
        value = LL.Plain(value)
        if type(value) == "number" and value >= 0 and value < math.huge and value % 1 == 0 then
            return value
        end
    end
end

-- Do not inspect opaque tables, player GUIDs or other unrelated data.
-- Preserve nil argument positions and do not format restricted values.
local function scalar(value)
    value = LL.Plain(value)
    local kind = type(value)
    if kind == "string" or kind == "number" or kind == "boolean" then
        return tostring(value)
    end
    return kind == "nil" and "nil" or "<" .. kind .. ">"
end

local function observe(label, ...)
    local t = clock()
    if not active(t) then return end
    local money = wallet()
    local delta = money and previousMoney and money - previousMoney
    previousMoney = money
    local args = {}
    for i=1,select("#", ...) do
        args[i] = scalar((select(i, ...)))
    end
    LL.Tracker.Trace("AH %.3f %s [%s] wallet=%s delta=%s copper",
        t or 0, label, table.concat(args, " | "), scalar(money), scalar(delta))
    if LL.AuctionPurchases then LL.AuctionPurchases.Observe(label, t, money, ...) end
end

-- Secure post-hooks only observe calls already made by the client/user.
-- They can run after a synchronous success or money event, so explicitly
-- label them as post-hooks, not proof an action happened or was accepted.
local hooks = {
    "PlaceBid", "StartCommoditiesPurchase", "ConfirmCommoditiesPurchase",
    "CancelCommoditiesPurchase", "PostItem", "PostCommodity",
    "ConfirmPostItem", "ConfirmPostCommodity", "CancelAuction",
}

local function auctionInfo(id)
    id = LL.Plain(id)
    if type(id) ~= "number" or not C_AuctionHouse or not C_AuctionHouse.GetAuctionInfoByID then return end
    local ok, info = pcall(C_AuctionHouse.GetAuctionInfoByID, id)
    info = ok and LL.PlainTable(info) or nil
    if not info then
        observe("GetAuctionInfoByID unavailable", id)
        return
    end
    local key = LL.PlainTable(info.itemKey)
    observe("GetAuctionInfoByID", id, key and key.itemID, key and key.itemSuffix,
        info.itemLink, info.minBid, info.bidAmount, info.buyoutAmount)
end

local function installHooks()
    local missing = {}
    for _, name in ipairs(hooks) do
        if not installedHooks[name] then
            if type(hooksecurefunc) == "function" and C_AuctionHouse and type(C_AuctionHouse[name]) == "function" then
                local method = name
                installedHooks[method] = pcall(hooksecurefunc, C_AuctionHouse, method, function(...)
                    -- Diagnostics must not raise errors into the client's AH.
                    if not open then return end
                    pcall(observe, "post-hook " .. method, ...)
                    if method == "PlaceBid" then pcall(auctionInfo, ...) end
                end)
            end
            if not installedHooks[name] then missing[#missing+1] = name end
        end
    end
    return table.concat(missing, ", ")
end

local function optional(event, handler)
    local ok = pcall(LL.RegisterEvent, event, handler)
    if not ok then unavailableEvents[#unavailableEvents+1] = event end
end

optional("AUCTION_HOUSE_SHOW", function()
    open, closedAt, previousMoney = true, nil, nil
    pcall(observe, "AUCTION_HOUSE_SHOW")
    local missing = installHooks()
    pcall(observe, "diagnostic coverage", "unavailable hooks: " .. (missing == "" and "none" or missing),
        "unavailable events: " .. (#unavailableEvents == 0 and "none" or table.concat(unavailableEvents, ", ")))
end)

optional("AUCTION_HOUSE_CLOSED", function()
    if not open then return end
    pcall(observe, "AUCTION_HOUSE_CLOSED")
    open, closedAt = false, clock()
end)

-- Deliberately exclude search/scan results and generic bag updates, which
-- otherwise swamp the rolling diagnostic log during an AH scan.
for _, event in ipairs({
    "PLAYER_MONEY",
    "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE",
    "COMMODITY_PURCHASED", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED",
    "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION",
    "AUCTION_HOUSE_SHOW_NOTIFICATION", "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",
    "AUCTION_HOUSE_SHOW_ERROR", "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_HOUSE_POST_ERROR",
    "BID_ADDED", "BIDS_UPDATED",
}) do
    optional(event, function(ev, ...) pcall(observe, ev, ...) end)
end
