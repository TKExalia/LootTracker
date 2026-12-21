-- Mock only observed events and secure post-hook callbacks. This verifies
-- logging/guards, not actual server purchase semantics or gold accounting.
local money, now, handlers, log, hookCount = 10000, 10, {}, {}, {}
local secret = {}
local LL = {
    Clock=function() return now end,
    Plain=function(v) if v ~= secret then return v end end,
    PlainTable=function(t) if type(t)=="table" and t~=secret then return t end end,
    Tracker={Trace=function(fmt, ...) log[#log+1]=string.format(fmt, ...) end},
    RegisterEvent=function(event, fn)
        if event=="AUCTION_HOUSE_POST_ERROR" then error("unsupported event") end
        handlers[event]=fn
    end,
}
function GetMoney() return money end
local postHooks = {}
C_AuctionHouse = {
    PlaceBid=function() error("must never call auction action") end,
    StartCommoditiesPurchase=function() error("must never call auction action") end,
    ConfirmCommoditiesPurchase=function() error("must never call auction action") end,
    GetAuctionInfoByID=function(id)
        if id==42 then return {itemKey={itemID=123,itemSuffix=0},itemLink="item:123",buyoutAmount=400} end
        if id==43 then return secret end
        error("unavailable")
    end,
    PostCommodity=function() error("must never call auction action") end,
}
function hooksecurefunc(namespace, method, fn)
    assert(namespace==C_AuctionHouse)
    hookCount[method]=(hookCount[method] or 0)+1
    if method=="PostCommodity" then error("hook restricted") end
    postHooks[method]=fn
end
local function fire(event, ...)
    if handlers[event] then handlers[event](event, ...) end
end
local function last(pattern) assert(log[#log]:find(pattern,1,true), log[#log]) end

assert(loadfile("AuctionDiagnostics.lua"))("LootTracker", LL)
fire("PLAYER_MONEY")
fire("COMMODITY_PURCHASE_SUCCEEDED")
assert(#log==0)
fire("AUCTION_HOUSE_SHOW")
assert(log[1]:find("wallet=10000 delta=nil",1,true))
last("AUCTION_HOUSE_POST_ERROR")
last("PostCommodity")
postHooks.StartCommoditiesPurchase(12,3)
last("StartCommoditiesPurchase [12 | 3]")
fire("COMMODITY_PRICE_UPDATED",50,150)
last("COMMODITY_PRICE_UPDATED [50 | 150]")
postHooks.ConfirmCommoditiesPurchase(12,3)
last("ConfirmCommoditiesPurchase [12 | 3]")
fire("COMMODITY_PURCHASE_SUCCEEDED")
last("wallet=10000 delta=0")
money=9850
fire("PLAYER_MONEY")
last("wallet=9850 delta=-150")
fire("COMMODITY_PURCHASED",12,3)
last("COMMODITY_PURCHASED [12 | 3] wallet=9850 delta=0")
-- Wallet first, then purchase event and synchronous post-hook.
money=9450
fire("PLAYER_MONEY")
last("wallet=9450 delta=-400")
fire("AUCTION_HOUSE_PURCHASE_COMPLETED",42)
postHooks.PlaceBid(42,400)
last("GetAuctionInfoByID [42 | 123 | 0 | item:123 | nil | nil | 400]")
-- Missing and restricted data never fabricate information or cause errors.
postHooks.PlaceBid(43,400)
last("GetAuctionInfoByID unavailable [43]")
postHooks.PlaceBid(secret,400)
last("PlaceBid [nil | 400]")
money=secret
fire("PLAYER_MONEY")
last("wallet=nil delta=nil")
money=9000
fire("PLAYER_MONEY")
last("wallet=9000 delta=nil")
-- Errors, failed purchases, bid notifications and unrelated negative
-- changes are raw logged evidence only; there is no Ledger in this test.
fire("COMMODITY_PURCHASE_FAILED")
last("COMMODITY_PURCHASE_FAILED")
fire("BID_ADDED",999)
last("BID_ADDED [999]")
fire("AUCTION_HOUSE_SHOW_ERROR",4)
last("AUCTION_HOUSE_SHOW_ERROR [4]")
fire("AUCTION_HOUSE_CLOSED")
now=12
money=8900
fire("PLAYER_MONEY")
last("wallet=8900 delta=-100")
now=16
local n=#log
fire("PLAYER_MONEY")
fire("COMMODITY_PURCHASE_SUCCEEDED")
postHooks.PlaceBid(42,400)
assert(#log==n)
-- Reopen resets the baseline and hooks are not duplicated. Restricted
-- hooks may be retried safely on another visit.
fire("AUCTION_HOUSE_SHOW")
assert(log[n+1]:find("wallet=8900 delta=nil",1,true))
assert(hookCount.PlaceBid==1 and hookCount.ConfirmCommoditiesPurchase==1 and hookCount.PostCommodity==2)
print("auction diagnostics event, wallet, restricted-value and hook regressions passed")
