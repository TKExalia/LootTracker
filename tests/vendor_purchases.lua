-- Merchant purchase observer, exact spend and inventory evidence, ledger/report.
local t, money, events, hooks, timers, bags, traces = 100, 100000, {}, {}, {}, {}, {}
local secret = {}
local LL = {
    DB={mobs={},unattributed={coin=0,items={},unclaimed={}},filters={},settings={collapsed={},showUnclaimed=true}},
    CharDB={history={}},
    Now=function() return 10000+math.floor(t) end, Clock=function() return t end,
    Plain=function(x) if x ~= secret then return x end end,
    PlainTable=function(x) if type(x)=="table" and x~=secret then return x end end,
    RegisterEvent=function(e,fn) events[e]=events[e] or {}; table.insert(events[e],fn) end,
    On=function() end, Fire=function() end, Print=function() end,
    Tracker={Trace=function(fmt,...) traces[#traces+1]=string.format(fmt,...) end,
        ClassifyLootMessage=function(text)
            if type(text) ~= "string" then return nil end
            local link,tail=text:match("^You receive item: (%d+)(.*)$")
            if link then
                local qty=tonumber(tail:match("^x(%d+)$"))
                if qty or tail=="" then return "pendingOwn",link,qty or 1 end
            end
        end,
        SnapshotBags=function()
            if not bags then return nil end
            local copy={}
            for guid,item in pairs(bags) do copy[guid]={key=item.key,count=item.count} end
            return copy
        end},
    Items={
        ParseLink=function(link) if type(link)=="string" then return tonumber(link:match("^%d+")),0,link end end,
        Key=function(id,suffix) return id..":"..(suffix or 0) end,
        Info=function() return {quality=1} end, Icon=function() return 123 end,
    },
    Pricing={GetBestPrice=function(key)
        assert(key~="2321:0" and key~="3371:0" and key~="2604:0","purchase must not be priced as loot")
        return 3096,"vendor"
    end},
}
function GetMoney() return money end
function GetInstanceInfo() return "Test","none",nil,nil,nil,nil,nil,0 end
function GetRealZoneText() return "Test" end
local offers={
    {name="Fine Thread",price=90,stackCount=1,hasExtendedCost=false,link="2321"},
    {name="Empty Vial",price=20,stackCount=5,hasExtendedCost=false,link="3371"},
    {name="Red Dye",price=40,stackCount=1,hasExtendedCost=false,link="2604"},
    {name="Token item",price=20,stackCount=1,hasExtendedCost=true,link="999"},
}
C_MerchantFrame={GetItemInfo=function(index) return offers[index] end}
function GetMerchantItemLink(index) return offers[index] and offers[index].link end
function BuyMerchantItem() error("must not perform purchase") end
function BuybackItem() error("must not perform buyback") end
function RepairAllItems() error("must not perform repair") end
function hooksecurefunc(name,fn) assert(type(_G[name])=="function"); hooks[name]=fn end
C_Timer={After=function(delay,fn) timers[#timers+1]={t=t+delay,fn=fn} end}
local function advance(dt)
    local endAt=t+dt
    while true do
        local index
        for i,timer in ipairs(timers) do
            if timer.t<=endAt and (not index or timer.t<timers[index].t) then index=i end
        end
        if not index then break end
        local timer=table.remove(timers,index)
        t=timer.t; timer.fn()
    end
    t=endAt
end
local function fire(event,...)
    for _,fn in ipairs(events[event] or {}) do fn(event,...) end
end
local function debit(copper)
    advance(0.1); money=money-copper; fire("PLAYER_MONEY")
end
local function add(guid,key,qty)
    advance(0.1)
    bags[guid]={key=key,count=(bags[guid] and bags[guid].count or 0)+qty}
    fire("BAG_UPDATE_DELAYED")
end
local function buy(index,qty) advance(0.1); hooks.BuyMerchantItem(index,qty) end
local function report(scope) return LL.Report.Build(scope or "session") end
local function spent(scope) return report(scope).totals.vendorSpent end
assert(loadfile("Session.lua"))("LootTracker",LL)
assert(loadfile("Ledger.lua"))("LootTracker",LL)
assert(loadfile("Report.lua"))("LootTracker",LL)
assert(loadfile("VendorPurchases.lua"))("LootTracker",LL)
local S,L=LL.Session,LL.Ledger
S.Start()
L.RecordCraft("4455:0","Harness",nil,2,"crafted")
L.RecordAuctionPurchase("4461:0","Raptor Hide",nil,60,13200)
bags.thread={key="2321:0",count=5}
fire("MERCHANT_SHOW")
-- Normal 20-unit purchase, wallet before inventory, stack grows.
buy(1,20)
debit(1800)
assert(spent()==0)
add("thread","2321:0",20)
assert(spent()==1800)
fire("ITEM_PURCHASED",2321); fire("PLAYER_MONEY"); fire("BAG_UPDATE_DELAYED")
assert(spent()==1800)
-- Default stack purchase, inventory first, wallet and events before hook.
add("vials","3371:0",5)
debit(20)
fire("ITEM_PURCHASED",3371)
assert(spent()==1800)
buy(2,nil)
assert(spent()==1820)
-- Rapid mixed purchases, asynchronous receipts and cumulative wallet debit.
buy(1,20); buy(2,10); buy(3,1)
add("thread","2321:0",20); debit(1800)
assert(spent()==1820)
add("vials","3371:0",10); add("dye","2604:0",1)
debit(80)
assert(spent()==3700)
advance(3); assert(spent()==3700)
local r=report()
assert(r.totals.grossTotal==6192 and r.totals.auctionSpent==13200 and r.totals.total==-10708 and r.totals.itemCount==2)
local purchase
for _,sec in ipairs(r.sections) do if sec.category=="vendorpurchase" then purchase=sec end end
assert(purchase and purchase.actions==56 and purchase.value==3700 and #purchase.entries==3)
assert(purchase.entries[1].unitPrice==90 and purchase.entries[1].count==40)
for _,scope in ipairs({"session","hour","zone","alltime","characterLifetime"}) do assert(spent(scope)==3700) end
LL.DB.settings.characterLifetime=true; assert(spent("alltime")==3700); LL.DB.settings.characterLifetime=false
local snap=L.Snapshot("session")
local merged=L.MergeSnapshots({snap,snap})
local combined=LL.Report.Build("session",{snapshot=merged,activeSeconds=3600}).totals
assert(combined.vendorSpent==7400 and combined.auctionSpent==26400 and combined.total==-21416 and combined.goldPerHour==-21416)
L.Filter("2321:0","Fine Thread"); assert(spent()==3700)
LL.DB.settings.show_vendorpurchase=false
assert(spent()==0 and report().totals.total==-7008)
LL.DB.settings.show_vendorpurchase=true
assert(LL.Report.Build("session",nil,false,"vendor purchases").totals.total==-3700)
local history=S.BuildHistoryEntry()
assert(history.vendorSpent==3700 and history.auctionSpent==13200 and history.total==-10708 and S.HistoryTotal(history)==-10708)
assert(#history.topItems==1 and history.topItems[1].itemKey=="4455:0")
assert(L.CounterText(purchase)=="56 bought")

-- Failed / mismatched gold-only purchases, other expenditures, mixed
-- inventory or partial prices. Do not classify wallet-only loss.
buy(1,1); advance(2)
debit(100); advance(2)
buy(1,1); debit(91); add("thread","2321:0",1); advance(2)
buy(1,1); debit(90); advance(2); add("thread","2321:0",1); advance(2)
buy(1,1); add("thread","2321:0",1); add("other","100:0",1); debit(90); advance(2)
buy(4,1); debit(20); add("token","999:0",1); advance(2)
assert(spent()==3700)
-- Repairs and buybacks: no new purchase, even when an unrelated
-- request is pending and the wallet and item happen to match.
buy(1,1); hooks.RepairAllItems(); debit(90); add("thread","2321:0",1); advance(2)
buy(1,1); hooks.BuybackItem(1); debit(90); add("thread","2321:0",1); advance(2)
assert(spent()==3700)
-- Restricted/missing inventory, merchant close, stale intents rejected.
buy(1,secret); debit(90); add("thread","2321:0",1); advance(2)
buy(1,1); local old=bags; bags=nil; fire("BAG_UPDATE_DELAYED"); bags=old; debit(90); add("thread","2321:0",1); advance(2)
buy(1,1); fire("MERCHANT_CLOSED"); debit(90); add("thread","2321:0",1); advance(2)
assert(spent()==3700)
fire("MERCHANT_SHOW")
-- A sale gain alone must not poison the next ordinary purchase.
debit(-3096)
buy(1,1); debit(90); add("thread","2321:0",1)
assert(spent()==3790)
-- Legacy quote fallback when the modern API is missing.
C_MerchantFrame=nil
function GetMerchantItemInfo(i)
    local o=offers[i]
    return o.name,nil,o.price,o.stackCount,-1,true,true,o.hasExtendedCost
end
buy(2,5); debit(20); add("vials","3371:0",5)
assert(spent()==3810)
fire("MERCHANT_CLOSED")
L.RemoveScoped(L.RemovalTargets("session"),-9,{kind="item",itemKey="3371:0"})
assert(spent()==3730 and spent("alltime")==3810)
assert(L.Snapshot("session").mobs[-9].actions==42)
local archive=S.Restart("Vendor purchase test")
assert(archive.vendorSpent==3730 and spent()==0 and spent("alltime")==3810)
assert(LL.Report.Build("session",archive).totals.vendorSpent==3730)
-- Live v0.4.187 trace: 81c discounted Fine Thread, receipt event
-- and exact wallet debit, followed by closing the merchant. The bag
-- enumeration shows no matching change (actual reason was not captured).
offers[1].price=81
money=128029
fire("MERCHANT_SHOW")
buy(1,1); debit(81)
fire("CHAT_MSG_LOOT","You receive item: 2321")
fire("MERCHANT_CLOSED")
assert(money==127948 and spent()==81,"live receipt must confirm the exact 81c purchase")
local confirmed=spent()
-- Chat before the post-hook (stacked purchase), debit after. Do not need
-- a usable bag snapshot, as long as the wallet is independently readable.
local old=bags; bags=nil
fire("MERCHANT_SHOW")
fire("CHAT_MSG_LOOT","You receive item: 2321x20")
buy(1,20); debit(1620)
assert(spent()==confirmed+1620)
bags=old; fire("MERCHANT_CLOSED")
confirmed=spent()
-- A receipt alongside unrelated inventory changes can independently
-- establish delivery. Exact wallet and full requested quantity still required.
fire("MERCHANT_SHOW")
buy(1,2); add("other","100:0",1); debit(162)
fire("CHAT_MSG_LOOT","You receive item: 2321")
assert(spent()==confirmed)
fire("CHAT_MSG_LOOT","You receive item: 2321")
assert(spent()==confirmed+162)
fire("MERCHANT_CLOSED")
confirmed=spent()
-- Receipt without request, wrong item or quantity, or mismatched debit.
fire("MERCHANT_SHOW")
debit(81); fire("CHAT_MSG_LOOT","You receive item: 2321"); advance(2)
buy(1,1); debit(81); fire("CHAT_MSG_LOOT","You receive item: 3371"); advance(2)
buy(1,2); debit(162); fire("CHAT_MSG_LOOT","You receive item: 2321"); advance(2)
buy(1,1); debit(82); fire("CHAT_MSG_LOOT","You receive item: 2321"); advance(2)
buy(1,1); debit(81); fire("CHAT_MSG_LOOT","You receive loot: 2321"); advance(2)
buy(1,1); hooks.BuybackItem(1); debit(81); fire("CHAT_MSG_LOOT","You receive item: 2321"); advance(2)
buy(1,1); hooks.RepairAllItems(); debit(81); fire("CHAT_MSG_LOOT","You receive item: 2321"); advance(2)
assert(spent()==confirmed)
-- A delayed receipt from a bag-confirmed purchase must not be reused.
buy(1,1); debit(81); add("thread","2321:0",1)
confirmed=confirmed+81
assert(spent()==confirmed)
buy(1,1); debit(81)
fire("CHAT_MSG_LOOT","You receive item: 2321") -- belongs to previous bag-confirmed transaction
assert(spent()==confirmed)
fire("CHAT_MSG_LOOT","You receive item: 2321")
assert(spent()==confirmed+81)
confirmed=spent()
-- Clear evidence at competing acquisition boundaries.
buy(1,1); fire("MAIL_SHOW"); debit(81); fire("CHAT_MSG_LOOT","You receive item: 2321")
assert(spent()==confirmed)
fire("MERCHANT_SHOW"); buy(1,1); fire("LOOT_OPENED"); debit(81); fire("CHAT_MSG_LOOT","You receive item: 2321")
assert(spent()==confirmed)
print("vendor purchase confirmation, live receipt, exclusions, exact net totals, scopes and archives passed")
