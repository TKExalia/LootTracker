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
L.RecordItem(123,"10:0","Loot","item:10",2)
L.RecordCoin(123,100)
fire("TRADE_SKILL_ITEM_CRAFTED_RESULT",{itemID=10,quantity=3,hyperlink="item:10"})
fire("TRADE_SKILL_ITEM_CRAFTED_RESULT",{itemID=10,quantity=2,hyperlink="item:10"})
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
fire("PLAYER_MONEY"); tick()
assert(LL.DB.mobs[-7].items["10:0"].count==2)
assert(LL.DB.mobs[-7].items["10:0"].saleCopper==200)
-- Wallet first, then list. Full list and one evicted entry.
money=10300
fire("PLAYER_MONEY")
rows[3]={id=10,qty=1,price=100}
fire("MERCHANT_UPDATE"); tick()
assert(LL.DB.mobs[-7].items["10:0"].count==3)
rows={{id=10,qty=2,price=200},{id=10,qty=1,price=100},{id=11,qty=1,price=50}}
money=10350
bagCounts[11]=9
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
money=10400; bagCounts[11]=8
fire("MERCHANT_UPDATE"); fire("PLAYER_MONEY"); tick()
assert(LL.DB.mobs[-7].items["11:0"].count==2)
money=10450 -- no bag disappearance
fire("MERCHANT_UPDATE"); tick()
assert(LL.DB.mobs[-7].items["11:0"].count==2)
fire("MERCHANT_CLOSED")
-- All three activity types remain independently visible. Craft gross
-- and actual merchant payments can't double-count farmed materials.
local report=LL.Report.Build("session")
assert(report.totals.total==1100 and report.totals.itemCount==2)
assert(report.totals.craftedValue==2500 and report.totals.vendorProceeds==400)
local sales
for _, sec in ipairs(report.sections) do if sec.category=="vendor" then sales=sec end end
assert(sales and sales.value==400 and sales.actions==5)
assert(L.Snapshot("hour").mobs[-7].items["10:0"].saleCopper==300)
local merged=L.MergeSnapshots({L.Snapshot("session"),L.Snapshot("session")})
assert(merged.mobs[-7].items["10:0"].saleCopper==600)
assert(merged.mobs[-6].items["10:0"].count==10)
assert(L.Totals("session",merged).itemCount==4)
LL.DB.settings.show_vendor=false
local hidden=LL.Report.Build("session")
assert(hidden.totals.vendorProceeds==0 and hidden.totals.total==1100)
print("crafting, merchant sales, archive and farming total regressions passed")
