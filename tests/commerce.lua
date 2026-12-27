-- Commerce regressions with real Ledger + Report and mocked game APIs.
local now, events, timers = 10000, {}, {}
local LL = {
    DB={mobs={},unattributed={coin=0,items={},unclaimed={}},filters={},settings={collapsed={},showUnclaimed=true}},
    CharDB={session={mobs={},unattributed={coin=0,items={},unclaimed={}}}},
    Now=function() return now end,
    Plain=function(x) return x end,
    PlainTable=function(x) if type(x)=="table" then return x end end,
    RegisterEvent=function(e,fn) events[e]=events[e] or {}; table.insert(events[e],fn) end,
    Fire=function() end,
    Session={GetActiveSeconds=function() return 3600 end},
    Items={
        Key=function(id,suffix) return id..":"..(suffix or 0) end,
        ParseLink=function(link)
            if type(link)=="string" then
                local id=tonumber(link:match("item:(%d+)"))
                if id then return id,0,"Item "..id,link end
            end
        end,
        Info=function() return {quality=2} end,
        Icon=function() return 123 end,
    },
    Pricing={GetBestPrice=function() return 500,"AH" end},
}
function GetInstanceInfo() return "Test","none",nil,nil,nil,nil,nil,0 end
function GetRealZoneText() return "Test" end
C_Timer={After=function(_,fn) timers[#timers+1]=fn end}
local money,rows,bagCounts=10000,{},{}
local bags = {
    ["loot-guid"]={key="10:0",count=2},
    ["craft-guid"]={key="10:0",count=5},
    ["old-10"]={key="10:0",count=1},
    ["old-11"]={key="11:0",count=10},
}
LL.Tracker={SnapshotBags=function()
    local result={}
    for guid,item in pairs(bags) do result[guid]={key=item.key,count=item.count} end
    return result
end}
function GetMoney() return money end
function GetNumBuybackItems() return #rows end
function GetBuybackItemLink(i) return "item:"..rows[i].id end
function GetBuybackItemInfo(i) local row=rows[i]; return "Item "..row.id,nil,row.price,row.qty end
C_Item={GetItemCount=function(id) return bagCounts[id] or 0 end}
MAX_BUYBACK_ITEMS=3
local function fire(event,...)
    for _,fn in ipairs(events[event] or {}) do fn(event,...) end
end
local function tick()
    local work=timers; timers={}
    for _,fn in ipairs(work) do fn() end
end
assert(loadfile("Ledger.lua"))("LootTracker",LL)
assert(loadfile("Report.lua"))("LootTracker",LL)
assert(loadfile("Commerce.lua"))("LootTracker",LL)
local L,C=LL.Ledger,LL.Commerce
L.RecordItem(123,"10:0","Loot","item:10",2,"loot-guid")
L.RecordCoin(123,100)
fire("TRADE_SKILL_ITEM_CRAFTED_RESULT",{itemID=10,quantity=3,hyperlink="item:10",itemGUID="craft-guid"})
fire("TRADE_SKILL_ITEM_CRAFTED_RESULT",{itemID=10,quantity=2,hyperlink="item:10",itemGUID="craft-guid"})
fire("TRADE_SKILL_ITEM_CRAFTED_RESULT",{itemID=10,quantity=3,hyperlink="item:10",isEnchant=true})
fire("TRADE_SKILL_ITEM_CRAFTED_RESULT",{itemID=10,quantity=0,hyperlink="item:10"})
assert(LL.DB.mobs[-6].items["10:0"].count==5 and LL.DB.mobs[-6].actions==5)
-- Existing buyback entries on opening must not be counted.
rows={{id=11,qty=1,price=50}}
bagCounts[11]=10
fire("MERCHANT_SHOW")
fire("MERCHANT_UPDATE"); tick()
assert(not LL.DB.mobs[-7])
-- List arrives first, wallet arrives after. Both together prove a sale.
rows[2]={id=10,qty=2,price=200}
fire("MERCHANT_UPDATE")
assert(not LL.DB.mobs[-7])
money=10200
-- Bag data may arrive after the money/buyback notifications.
fire("PLAYER_MONEY")
bags["loot-guid"]=nil
fire("BAG_UPDATE_DELAYED"); tick()
assert(LL.DB.mobs[-7].items["10:0"].count==2)
assert(LL.DB.mobs[-7].items["10:0"].saleCopper==200)
assert(LL.DB.mobs[-7].items["10:0"].creditedCopper==200)
assert(LL.DB.mobs[123].items["10:0"].consumed==2)
-- Wallet first, then list. Full list and one evicted entry.
money=10300
fire("PLAYER_MONEY")
rows[3]={id=10,qty=1,price=100}
bags["old-10"]=nil
fire("MERCHANT_UPDATE"); tick()
assert(LL.DB.mobs[-7].items["10:0"].count==3)
rows={{id=10,qty=2,price=200},{id=10,qty=1,price=100},{id=11,qty=1,price=50}}
money=10350
bagCounts[11]=9
bags["old-11"].count=9
fire("MERCHANT_UPDATE"); tick()
assert(LL.DB.mobs[-7].items["11:0"].saleCopper==50)
-- Purchases/repairs and buyback are not sales.
money=10300
table.remove(rows,3)
fire("MERCHANT_UPDATE"); fire("PLAYER_MONEY"); tick()
assert(LL.DB.mobs[-7].items["11:0"].count==1)
money=10290
fire("PLAYER_MONEY"); tick()
-- Unrelated money with unchanged buyback list.
money=10350
fire("PLAYER_MONEY"); tick()
assert(LL.DB.mobs[-7].actions==4)
fire("MERCHANT_CLOSED")
-- A full identical buyback queue: require item-count decrease as well
-- as exact wallet gain and merchant event. Repeated legitimate sales
-- should be counted even though the queue is visually unchanged.
rows={{id=11,qty=1,price=50},{id=11,qty=1,price=50},{id=11,qty=1,price=50}}
bagCounts[11]=9
fire("MERCHANT_SHOW")
money=10400; bagCounts[11]=8; bags["old-11"].count=8
fire("MERCHANT_UPDATE"); fire("PLAYER_MONEY"); tick()
assert(LL.DB.mobs[-7].items["11:0"].count==2)
money=10450 -- no bag disappearance
fire("MERCHANT_UPDATE"); tick()
assert(LL.DB.mobs[-7].items["11:0"].count==2)
fire("MERCHANT_CLOSED")
-- All three activity types remain independently visible. Craft gross
-- and actual merchant payments can't double-count farmed materials.
local report=LL.Report.Build("session")
assert(report.totals.total==2800 and report.totals.itemCount==7)
assert(report.totals.craftedValue==2500 and report.totals.vendorProceeds==200)
assert(report.totals.grossVendorProceeds==400)
local sales
for _, sec in ipairs(report.sections) do if sec.category=="vendor" then sales=sec end end
assert(sales and sales.value==200 and sales.actions==5 and sales.creditedQty==2 and sales.grossSaleCopper==400)
assert(L.Snapshot("hour").mobs[-7].items["10:0"].saleCopper==300)
local merged=L.MergeSnapshots({L.Snapshot("session"),L.Snapshot("session")})
assert(merged.mobs[-7].items["10:0"].saleCopper==600)
assert(merged.mobs[-6].items["10:0"].count==10)
assert(merged.mobs[-7].items["10:0"].creditedCopper==400)
assert(merged.mobs[-7].items["10:0"].creditedQty==4)
assert(L.Totals("session",merged).itemCount==14)
LL.DB.settings.show_vendor=false
local hidden=LL.Report.Build("session")
assert(hidden.totals.vendorProceeds==0 and hidden.totals.total==2600)
print("crafting, merchant sales, archive and scope total regressions passed")

-- Screenshot case: eight identical items obtained before the session,
-- one newly crafted; sell all nine. Only one receipt is session earnings.
LL.DB.settings.show_vendor=true
for i=1,8 do L.RecordItem(123,"20:0","Harness","item:20",1,"old-harness-"..i) end
LL.CharDB.session={mobs={},unattributed={coin=0,items={},unclaimed={}}}
fire("TRADE_SKILL_ITEM_CRAFTED_RESULT",{itemID=20,quantity=1,hyperlink="item:20",itemGUID="new-harness"})
assert(LL.Report.Build("session").totals.total==500)
local sold={{guid="new-harness",qty=1,beforeQty=1}}
for i=1,8 do sold[#sold+1]={guid="old-harness-"..i,qty=1,beforeQty=1} end
L.RecordSale("20:0","Harness","item:20",9,27864,sold)
local session=L.Snapshot("session")
assert(session.mobs[-6].items["20:0"].consumed==1)
assert(session.mobs[-7].items["20:0"].saleCopper==27864)
assert(session.mobs[-7].items["20:0"].creditedCopper==3096)
assert(session.mobs[-7].items["20:0"].creditedQty==1)
assert(LL.Report.Build("session").totals.total==3096)
assert(LL.DB.mobs[-7].items["20:0"].creditedCopper==27864) -- all nine belong to account scope
assert(LL.CharDB.lifetime.mobs[-7].items["20:0"].creditedCopper==27864)
assert(L.Snapshot("hour").mobs[-7].items["20:0"].creditedQty==9)
-- Unknown sale GUIDs are visible but do not consume or credit anything.
L.RecordSale("20:0","Harness","item:20",1,3096,{{guid="not-recorded",qty=1,beforeQty=1}})
assert(LL.Report.Build("session").totals.total==3096)

-- Stack attribution: three tracked pieces and seven older/untracked pieces.
-- Selling eight proves one tracked piece was sold; remaining two are
-- credited when the remainder is sold. Never subtract unproven units.
L.RecordItem(124,"30:0","Stack","item:30",2,"mixed-guid")
local receipt=L.RecordItem(125,"30:0","Stack","item:30",1)
L.AttachGuid(125,"30:0","mixed-guid",receipt,1)
L.RecordSale("30:0","Stack","item:30",8,800,{{guid="mixed-guid",qty=8,beforeQty=10}})
assert(session.mobs[-7].items["30:0"].creditedQty==1)
assert(session.mobs[-7].items["30:0"].creditedCopper==100)
L.RecordSale("30:0","Stack","item:30",2,200,{{guid="mixed-guid",qty=2,beforeQty=2}})
assert(session.mobs[-7].items["30:0"].creditedQty==3)
assert(session.mobs[124].items["30:0"].consumed==2)
assert(session.mobs[125].items["30:0"].consumed==1)
assert(LL.Report.Build("session").totals.total==3396)
print("session-only proceeds, historical inventory and mixed-stack regressions passed")

-- Live 2026-12-21 incident: a merchant already had ten buyback entries.
-- After two harnesses filled it, identical sales no longer produced a
-- distinct list or reliable aggregate item count / MERCHANT_UPDATE.
-- Freshly crafted items have exactly matching craft-result and bag GUIDs.
LL.CharDB.session={mobs={},unattributed={coin=0,items={},unclaimed={}}}
local harnessKey="4455:0"
MAX_BUYBACK_ITEMS=12
bags,rows,bagCounts={}, {}, {[4455]=17}
for i=1,10 do rows[i]={id=11,qty=1,price=50} end
for i=1,17 do
    local guid="harness-"..i
    bags[guid]={key=harnessKey,count=1}
    -- Only the last three items were crafted during this session.
    if i>14 then
        fire("TRADE_SKILL_ITEM_CRAFTED_RESULT",{itemID=4455,quantity=1,hyperlink="item:4455",itemGUID=guid})
    end
end
fire("MERCHANT_SHOW")
for i=1,17 do
    local guid="harness-"..i
    -- Simulate ordinary right-clicks via the existing post-hook. In
    -- some cases money/bag updates precede that post-hook instead.
    if i%2==1 then C.OnMerchantItemUse(guid,harnessKey) end
    bags[guid]=nil
    if #rows==12 then table.remove(rows,1) end
    rows[#rows+1]={id=4455,qty=1,price=3096}
    money=money+3096
    fire("PLAYER_MONEY")
    fire("BAG_UPDATE_DELAYED")
    if i%2==0 then C.OnMerchantItemUse(guid,harnessKey) end
    -- Deliberately never update the stale bagCounts or send MERCHANT_UPDATE.
    tick()
end
local replay=L.Snapshot("session")
local harnessSales=replay.mobs[-7].items[harnessKey]
assert(harnessSales.count==17 and harnessSales.saleCopper==17*3096)
assert(harnessSales.creditedQty==3 and harnessSales.creditedCopper==3*3096)
assert(replay.mobs[-6].items[harnessKey].consumed==3)
assert(LL.Report.Build("session").totals.total==3*3096)
-- An unrelated wallet increase, even a vendor-price amount, is not a
-- sale without a corresponding bag loss and merchant event or exact use.
bags["untracked-harness"]={key=harnessKey,count=1}
fire("BAG_UPDATE_DELAYED"); tick()
C.OnMerchantItemUse("untracked-harness",harnessKey)
money=money+3096
fire("PLAYER_MONEY"); tick()
assert(harnessSales.count==17)
-- Bag loss plus money with no matching use or merchant update is also
-- insufficient when the buyback list has not changed.
bags["untracked-harness"]=nil
money=money+3096
fire("PLAYER_MONEY"); tick()
assert(harnessSales.count==17)
-- Two clicks before the first sale result; preserve the second fresh
-- intent across the immediate confirmation of the first.
bags["rapid-a"]={key=harnessKey,count=1}
bags["rapid-b"]={key=harnessKey,count=1}
fire("BAG_UPDATE_DELAYED"); tick()
C.OnMerchantItemUse("rapid-a",harnessKey)
C.OnMerchantItemUse("rapid-b",harnessKey)
bags["rapid-a"]=nil; money=money+3096
fire("PLAYER_MONEY")
bags["rapid-b"]=nil; money=money+3096
fire("PLAYER_MONEY"); tick()
assert(harnessSales.count==19 and harnessSales.creditedQty==3)
fire("MERCHANT_CLOSED")
print("full buyback queue, stale count, missing merchant event and rapid click regressions passed")

-- v0.4.184 live log: six harnesses sold into a full identical buyback
-- queue; first two and last recorded, middle three rejected. Replay a
-- plausible interleaving consistent with that log: bag losses can lead
-- the wallet payments, and click intents for later sales arrive before
-- the previous ones settle. Use a real simulated timer clock, not tick()
-- after each transaction (that would conceal the original fixed deadline).
local wall, timed = 0, {}
LL.Clock=function() return wall end
C_Timer.After=function(delay,fn) timed[#timed+1]={at=wall+delay,fn=fn} end
local function advance(dt)
    local target=wall+dt
    while true do
        local i, nextAt
        for j, timer in ipairs(timed) do
            if timer.at<=target and (not nextAt or timer.at<nextAt) then i,nextAt=j,timer.at end
        end
        if not i then break end
        local timer=table.remove(timed,i)
        wall=timer.at; timer.fn()
    end
    wall=target
end
LL.CharDB.session={mobs={},unattributed={coin=0,items={},unclaimed={}}}
MAX_BUYBACK_ITEMS=nil
bags,rows,bagCounts={}, {}, {[4455]=6}
for i=1,12 do rows[i]={id=4455,qty=1,price=3096} end
for i=1,6 do
    local guid="burst-"..i
    bags[guid]={key=harnessKey,count=1}
    fire("TRADE_SKILL_ITEM_CRAFTED_RESULT",{itemID=4455,quantity=1,hyperlink="item:4455",itemGUID=guid})
end
fire("MERCHANT_SHOW")
local function click(i)
    local guid="burst-"..i
    C.OnMerchantItemUse(guid,harnessKey)
    bags[guid]=nil
    fire("BAG_UPDATE_DELAYED")
end
local function pay()
    money=money+3096
    fire("PLAYER_MONEY")
end
click(1); advance(0.1); pay()
advance(0.7); click(2); advance(0.1); pay()
advance(0.6); click(3)
advance(0.35); click(4); pay() -- 2 bag losses, 1 payment; cannot settle yet
advance(0.35); click(5); pay() -- 3 bag losses, 2 payments; still incomplete
advance(0.4); pay()           -- 3 matching losses and all 3 payments
advance(0.6); click(6); advance(0.2); pay()
advance(2)
local burst=L.Snapshot("session").mobs[-7].items[harnessKey]
assert(burst.count==6 and burst.creditedQty==6 and burst.saleCopper==6*3096)
assert(burst.creditedCopper==6*3096 and LL.Report.Build("session").totals.total==6*3096)
assert(L.Snapshot("session").mobs[-6].items[harnessKey].consumed==6)
-- Unrelated wallet gain + a failed click must expire rather than leaking
-- into a later sale. Keep both tests under the real timer scheduler.
bags["burst-failed"]={key=harnessKey,count=1}
fire("BAG_UPDATE_DELAYED"); advance(2)
C.OnMerchantItemUse("burst-failed",harnessKey); pay()
advance(2)
assert(burst.count==6)
-- A much later click on another item still reconciles independently.
bags["burst-final"]={key=harnessKey,count=1}
fire("BAG_UPDATE_DELAYED"); advance(2)
C.OnMerchantItemUse("burst-final",harnessKey)
bags["burst-final"]=nil; fire("BAG_UPDATE_DELAYED"); pay()
advance(2)
assert(burst.count==7 and burst.creditedQty==6)
fire("MERCHANT_CLOSED")
print("interleaved multi-sale burst and quiet-window regression tests passed")

-- Optional gross receipts mode: two items from the previous session, one
-- from the current session, then a confirmed but unlinked inventory sale.
-- Tracking/consumption must remain independent of the display setting.
LL.DB={mobs={},unattributed={coin=0,items={},unclaimed={}},filters={},settings={collapsed={}}}
LL.CharDB={history={}}
LL.On=function() end
assert(loadfile("Session.lua"))("LootTracker",LL)
local S=LL.Session
S.Start()
L.RecordItem(123,"50:0","Old gear","item:50",2,"earlier")
S.Start()
L.RecordItem(123,"50:0","New gear","item:50",1,"new")
L.RecordSale("50:0","Gear","item:50",3,300,{{guid="earlier",qty=2,beforeQty=2},{guid="new",qty=1,beforeQty=1}})
L.RecordCoin(123,10)
L.RecordAuctionPurchase("51:0","Auction mat","item:51",1,40)
L.RecordVendorPurchase("52:0","Vendor mat","item:52",1,30)
now=now+1800
local R=LL.Report
local function salesSection(report)
    for _,sec in ipairs(report.sections) do if sec.category=="vendor" then return sec end end
end
local off=R.Build("session")
assert(off.totals.total==40 and off.totals.goldPerHour==80)
assert(off.totals.creditedVendorProceeds==100 and off.totals.grossVendorProceeds==300)
assert(salesSection(off).countedQty==1)
LL.DB.settings.countAllVendorSales=true
local on=R.Build("session")
assert(on.totals.total==240 and on.totals.goldPerHour==480 and on.totals.vendorProceeds==300)
local sec=salesSection(on)
assert(sec.creditedQty==1 and sec.countedQty==3 and sec.countAllVendorSales and sec.itemValue==300)
assert(sec.entries[1].countedQty==3 and sec.entries[1].creditedQty==1 and sec.entries[1].value==300)
assert(on.totals.itemValue==0 and on.totals.itemCount==1)
L.RecordSale("53:0","Unlinked gear","item:53",1,50)
on=R.Build("session")
assert(on.totals.total==290 and on.totals.goldPerHour==580)
assert(on.totals.vendorProceeds==350 and on.totals.creditedVendorProceeds==100)
assert(R.Build("session",nil,false,"vendor sales").totals.total==350)
for _,scope in ipairs({"zone","hour","accountLifetime","characterLifetime"}) do
    assert(R.Build(scope).totals.total==290)
end
local live=L.Snapshot("session")
assert(live.mobs[123].items["50:0"].consumed==1)
assert(live.mobs[-7].items["50:0"].creditedCopper==100)
assert(live.mobs[-7].items["53:0"].creditedCopper==0)
-- Category filters still work and do not rewrite stored receipts.
LL.DB.settings.show_vendor=false
assert(R.Build("session").totals.total==-60)
LL.DB.settings.show_vendor=true
S.Restart("Gross sales test")
local archived=S.History()[1]
assert(archived.total==290 and S.HistoryTotal(archived)==290)
assert(R.Build("session",archived).totals.total==290)
assert(R.Build("session").totals.total==0)
LL.DB.settings.countAllVendorSales=false
assert(R.Build("session",archived).totals.total==40)
assert(S.HistoryVendorAdjustment(archived)==-250 and S.HistoryTotal(archived)==40 and archived.total==290)
assert(S.HistoryTotal({total=40,grossTotal=110,coin=110})==40)
LL.DB.settings.countAllVendorSales=true
assert(S.HistoryTotal(archived)==290)
-- Store an archive in the opposite mode too, then toggle it on.
L.RecordSale("54:0","Earlier item","item:54",1,77)
LL.DB.settings.countAllVendorSales=false
S.Restart("Credited sales test")
local older=S.History()[1]
assert(older.total==0 and S.HistoryTotal(older)==0)
LL.DB.settings.countAllVendorSales=true
assert(S.HistoryTotal(older)==77 and R.Build("session",older).totals.total==77)
print("optional all-vendor-proceeds, existing receipts, scope totals, gold/hour and reversible archive regressions passed")

-- Removing a stack changes the displayed quantity only in the edited scope.
L.RecordCraft("60:0","Potion","item:60",20)
L.RecordCraft("61:0","Elixir","item:61",10)
L.RecordSale("60:0","Potion","item:60",5,100)
L.RecordSale("61:0","Elixir","item:61",2,40)
for source, remaining in pairs({[-6]=10, [-7]=2}) do
    local lifetime = L.Snapshot("alltime").mobs[source].actions
    L.RemoveScoped(L.RemovalTargets("session"),source,{kind="item",itemKey="60:0"})
    local rec = L.Snapshot("session").mobs[source]
    assert(rec.actions==remaining and rec.items["61:0"].count==remaining)
    assert(L.Snapshot("alltime").mobs[source].actions==lifetime)
end
