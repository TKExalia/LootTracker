-- Replay the actual Forever AH trace (2026-12-21) through the live
-- diagnostic hooks, accounting state machine, ledger and report.
local t, money, events, hooks, traces = 100, 83167, {}, {}, {}
local secret = {}
local LL = {
    DB={mobs={},unattributed={coin=0,items={},unclaimed={}},filters={},settings={collapsed={},showUnclaimed=true}},
    CharDB={history={}},
    Now=function() return 10000+math.floor(t) end,
    Clock=function() return t end,
    Plain=function(x) if x ~= secret then return x end end,
    PlainTable=function(x) if type(x)=="table" and x~=secret then return x end end,
    RegisterEvent=function(e,fn) events[e]=events[e] or {}; table.insert(events[e],fn) end,
    On=function() end, Fire=function() end, Print=function() end,
    Tracker={Trace=function(fmt,...) traces[#traces+1]=string.format(fmt,...) end},
    Items={
        Key=function(id,suffix) return id..":"..(suffix or 0) end,
        Info=function(id)
            local name=({[4461]="Raptor Hide",[4234]="Heavy Leather"})[id]
            return {name=name, quality=1}
        end,
        Icon=function() return 123 end,
    },
    Pricing={GetBestPrice=function(key)
        assert(key~="4461:0" and key~="4234:0", "purchase must not use market prices")
        return 500,"AH"
    end},
}
function GetMoney() return money end
function GetInstanceInfo() return "Test","none",nil,nil,nil,nil,nil,0 end
function GetRealZoneText() return "Test" end
C_AuctionHouse={}
for _, method in ipairs({"StartCommoditiesPurchase","ConfirmCommoditiesPurchase","CancelCommoditiesPurchase",
    "PlaceBid","PostCommodity","PostItem","ConfirmPostItem","ConfirmPostCommodity","CancelAuction"}) do
    C_AuctionHouse[method]=function() error("must not perform AH action") end
end
function hooksecurefunc(namespace,method,fn)
    assert(namespace==C_AuctionHouse)
    hooks[method]=fn
end
local function fire(event,...)
    for _,fn in ipairs(events[event] or {}) do fn(event,...) end
end
local function advance(dt) t=t+(dt or 0.1) end
local function start(id,qty,unit,total)
    advance(); hooks.StartCommoditiesPurchase(id,qty)
    advance(); fire("COMMODITY_PRICE_UPDATED",unit,total)
    advance(); hooks.ConfirmCommoditiesPurchase(id,qty)
end
local function debit(amount)
    advance(); money=money-amount; fire("PLAYER_MONEY")
end
local function spent(scope) return LL.Report.Build(scope or "session").totals.auctionSpent end

assert(loadfile("Session.lua"))("LootTracker",LL)
assert(loadfile("Ledger.lua"))("LootTracker",LL)
assert(loadfile("Report.lua"))("LootTracker",LL)
assert(loadfile("AuctionPurchases.lua"))("LootTracker",LL)
assert(loadfile("AuctionDiagnostics.lua"))("LootTracker",LL)
local L,S=LL.Ledger,LL.Session
S.Start()
L.RecordItem(123,"100:0","Farmed item",nil,1,"farm-guid")
L.RecordCoin(123,100)
-- The actual two purchases: success first; duplicate completion ID zero
-- and won notification in different relative orders.
fire("AUCTION_HOUSE_SHOW")
start(4461,60,220,13200)
advance(); fire("COMMODITY_PURCHASE_SUCCEEDED")
fire("AUCTION_HOUSE_PURCHASE_COMPLETED",0)
fire("AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION","Raptor Hide",60)
assert(spent()==0)
debit(13200)
assert(spent()==13200)
fire("COMMODITY_PURCHASE_SUCCEEDED")
fire("PLAYER_MONEY")
start(4234,40,275,11000)
advance(); fire("AUCTION_HOUSE_PURCHASE_COMPLETED",0)
fire("AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION","Heavy Leather",40)
fire("COMMODITY_PURCHASE_SUCCEEDED")
debit(11000)
assert(money==58967 and spent()==24200)
fire("AUCTION_HOUSE_CLOSED")
advance(); fire("MAIL_SHOW")
-- Later mail delivery and vendor spending is not an auction purchase.
fire("CHAT_MSG_LOOT","You receive item: [Raptor Hide]x10")
fire("MERCHANT_SHOW")
debit(400)
assert(spent()==24200)

local report=LL.Report.Build("session")
assert(report.totals.grossTotal==600 and report.totals.total==-23600 and report.totals.itemCount==1 and report.totals.coin==100)
assert(report.totals.auctionSpent==24200 and not report.anyUnpriced)
local purchase
for _,sec in ipairs(report.sections) do if sec.category=="auction" then purchase=sec end end
assert(purchase and purchase.value==24200 and purchase.actions==100 and #purchase.entries==2)
assert(purchase.entries[1].name=="Raptor Hide" and purchase.entries[1].unitPrice==220 and purchase.entries[1].value==13200)
assert(purchase.entries[2].name=="Heavy Leather" and purchase.entries[2].unitPrice==275 and purchase.entries[2].value==11000)
for _,scope in ipairs({"session","hour","zone","alltime"}) do assert(spent(scope)==24200) end
LL.DB.settings.characterLifetime=true
assert(spent("alltime")==24200)
LL.DB.settings.characterLifetime=false
local snapshot=L.Snapshot("session")
local merged=L.MergeSnapshots({snapshot,snapshot})
assert(merged.mobs[-8].items["4461:0"].purchaseCopper==26400)
local mergedReport=LL.Report.Build("session",{snapshot=merged,activeSeconds=3600}).totals
assert(mergedReport.auctionSpent==48400 and mergedReport.total==-47200 and mergedReport.goldPerHour==-47200)
for _,scope in ipairs({"session","hour","zone","alltime"}) do
    local totals=LL.Report.Build(scope).totals
    assert(totals.grossTotal==600 and totals.total==-23600)
end
L.Filter("4461:0","Raptor Hide")
assert(spent()==24200)
LL.DB.settings.show_auction=false
assert(spent()==0 and LL.Report.Build("session").totals.total==600)
LL.DB.settings.show_auction=true
assert(spent()==24200)
local history=S.BuildHistoryEntry()
assert(history.auctionSpent==24200 and history.grossTotal==600 and history.total==-23600)
assert(S.HistoryTotal(history)==-23600)
-- Old cached summaries were gross; do not rewrite them or double-deduct.
local oldHistory={total=600,auctionSpent=24200,snapshot=snapshot}
assert(S.HistoryTotal(oldHistory)==-23600 and oldHistory.total==600)
assert(S.HistoryTotal({total=600})==600)
assert(S.HistoryTotal({total=1200,snapshot=merged,combined=true})==-47200)
local a={snapshot=snapshot,startTime=1,endTime=2,activeSeconds=1800}
local b={snapshot=snapshot,startTime=3,endTime=4,activeSeconds=1800}
LL.CharDB.history={a,b}
local combined=S.CombineHistory("session",{[a]=true,[b]=true})
assert(combined.total==-47200 and combined.grossTotal==1200 and combined.auctionSpent==48400)
assert(S.HistoryTotal(combined)==-47200 and #combined.topItems==1)
LL.CharDB.history={}
local searched=LL.Report.Build("session",nil,false,"auction purchases")
assert(searched.totals.total==-24200 and searched.totals.grossTotal==0)
local noPurchases=LL.Report.Build("session",nil,false,"farm")
assert(noPurchases.totals.auctionSpent==0)
assert(#history.topMobs==1 and #history.topItems==1 and history.topItems[1].itemKey=="100:0")

-- Wallet before success: prove exact debit but wait for success.
fire("AUCTION_HOUSE_SHOW")
start(4461,2,300,600)
debit(600)
assert(spent()==24200)
fire("COMMODITY_PURCHASE_SUCCEEDED")
assert(spent()==24800)
local aggregate=L.Snapshot("session").mobs[-8].items["4461:0"]
assert(aggregate.count==62 and aggregate.purchaseCopper==13800)
fire("COMMODITY_PURCHASE_SUCCEEDED")
fire("AUCTION_HOUSE_PURCHASE_COMPLETED",0)
assert(spent()==24800)
-- Requote before confirm, and completion after AH closes. Do not use
-- the unit quote times quantity (tiered commodities may vary).
hooks.StartCommoditiesPurchase(4234,3)
fire("COMMODITY_PRICE_UPDATED",200,600)
fire("COMMODITY_PRICE_UPDATED",200,620)
hooks.ConfirmCommoditiesPurchase(4234,3)
fire("COMMODITY_PURCHASE_SUCCEEDED")
fire("AUCTION_HOUSE_CLOSED")
debit(620)
assert(spent()==25420)

-- Noncommodity buyout, auction posting, bids, deposits, refunds and
-- wallet-only activity deliberately do not qualify for this release.
fire("AUCTION_HOUSE_SHOW")
hooks.PlaceBid(90,1000)
fire("AUCTION_HOUSE_PURCHASE_COMPLETED",90)
debit(1000)
hooks.PostCommodity({},1,1,50)
fire("AUCTION_HOUSE_AUCTION_CREATED",91)
debit(50)
fire("BID_ADDED",92)
debit(100)
debit(-100)
assert(spent()==25420)

-- Failed or cancelled purchases and ambiguous wallet deltas.
start(4461,1,220,220); fire("COMMODITY_PURCHASE_FAILED"); debit(220)
start(4461,1,220,220); hooks.CancelCommoditiesPurchase(); debit(220)
start(4461,1,220,220); fire("COMMODITY_PURCHASE_SUCCEEDED"); debit(221)
start(4461,1,220,220); debit(100); debit(120); fire("COMMODITY_PURCHASE_SUCCEEDED")
start(4461,1,220,220); fire("COMMODITY_PURCHASE_SUCCEEDED"); advance(6); debit(220)
start(4461,1,220,220); fire("COMMODITY_PRICE_UPDATED",230,230); fire("COMMODITY_PURCHASE_SUCCEEDED"); debit(230)
start(4461,1,220,220); fire("AUCTION_HOUSE_SHOW_ERROR",4); debit(220)
start(4461,1,220,220); fire("COMMODITY_PURCHASE_SUCCEEDED"); fire("AUCTION_HOUSE_CLOSED"); fire("MERCHANT_SHOW"); debit(220)
assert(spent()==25420)
fire("AUCTION_HOUSE_SHOW")
-- No matching quote, wrong requested quantity, unreadable wallet.
hooks.ConfirmCommoditiesPurchase(4461,1); fire("COMMODITY_PURCHASE_SUCCEEDED"); debit(220)
hooks.StartCommoditiesPurchase(4461,1); fire("COMMODITY_PRICE_UPDATED",220,220)
hooks.ConfirmCommoditiesPurchase(4461,2); fire("COMMODITY_PURCHASE_SUCCEEDED"); debit(220)
start(4461,1,220,220); local old=money; money=secret; fire("PLAYER_MONEY"); money=old; debit(220); fire("COMMODITY_PURCHASE_SUCCEEDED")
-- New overlapping commodity request abandons an unconfirmed one.
start(4461,1,220,220); hooks.StartCommoditiesPurchase(4234,1); fire("COMMODITY_PURCHASE_SUCCEEDED"); debit(220)
assert(spent()==25420)
-- Remove only the selected record's purchase; lifetime remains intact.
L.RemoveScoped(L.RemovalTargets("session"),-8,{kind="item",itemKey="4461:0"})
assert(spent()==11620 and spent("alltime")==25420)
assert(L.Snapshot("session").mobs[-8].actions==43)
S.Restart("AH test")
assert(spent()==0 and spent("alltime")==25420)
assert(LL.Report.Build("session",S.History()[1]).totals.auctionSpent==11620)
-- Screenshot regression: two crafted items at 3096c each; 23989c spent.
-- Exact rate uses elapsed scope time, not wallet balance.
local screenshot={mobs={
    [-6]={name="Crafting",actions=2,items={["4455:0"]={name="Raptor Hide Harness",count=2}},unclaimed={}},
    [-8]={name="Auction Purchases",actions=100,items={["4461:0"]={name="Raptor Hide",count=60,purchaseCopper=13029},["4234:0"]={name="Heavy Leather",count=40,purchaseCopper=10960}},unclaimed={}},
},unattributed={items={},unclaimed={},coin=0}}
local price=LL.Pricing.GetBestPrice
LL.Pricing.GetBestPrice=function(key) if key=="4455:0" then return 3096,"vendor" end; return price(key) end
local result=LL.Report.Build("session",{snapshot=screenshot,activeSeconds=263}).totals
assert(result.grossTotal==6192 and result.auctionSpent==23989 and result.total==-17797)
assert(result.goldPerHour==-17797/(263/3600))
assert(LL.Report.Build("session",{snapshot=screenshot,activeSeconds=59}).totals.goldPerHour==nil)
screenshot.unattributed.coin=17797
assert(LL.Report.Build("session",{snapshot=screenshot,activeSeconds=263}).totals.total==0)
screenshot.unattributed.coin=20000
assert(LL.Report.Build("session",{snapshot=screenshot,activeSeconds=263}).totals.total==2203)
-- Currency APIs only accept nonnegative amounts; preserve the sign outside
-- the magnitude formatting, including short history summaries.
local core={}
function CreateFrame() return {SetScript=function() end,RegisterEvent=function() end} end
assert(loadfile("Core.lua"))("LootTracker",core)
assert(core.FormatMoney(-17797)=="-1g 77s 97c")
assert(core.FormatMoney(6192)=="61s 92c")
assert(core.FormatMoney(0)=="0c" and core.FormatMoney(-0.5)=="0c")
assert(core.FormatMoneyShort(-17797)=="-1.8g")
assert(core.FormatMoneyShort(-990)=="-9s" and core.FormatMoneyShort(-12)=="-12c")
C_CurrencyInfo={GetCoinTextureString=function(c) assert(c>=0); return tostring(c).."[coin]" end}
assert(core.FormatMoney(-12.9)=="-12[coin]" and core.FormatMoney(12.9)=="12[coin]")
print("AH expenditure live trace, exact confirmation, signed net summary, scope isolation and archive regressions passed")
