-- Real reviewed data plus the real ledger/report and world tooltip handler.
local price, missing=10,nil
local LL={
    DB={mobs={},unattributed={coin=0,items={},unclaimed={}},settings={collapsed={}},filters={},npcNames={}},
    CharDB={session={mobs={},unattributed={coin=0,items={},unclaimed={}}}},
    Now=function() return 10000 end,Plain=function(x) return x end,
    RegisterEvent=function() end,On=function() end,Fire=function() end,
    Session={GetActiveSeconds=function() return 3600 end},
    Items={Info=function(key) return {name=key=="11151:0" and "Test Rune" or key,quality=1} end,Icon=function() return 1 end},
    Pricing={GetBestPrice=function(key) if key~=missing then return price,"AH" end end},
    Guid={NpcID=function(guid) return tonumber(guid) end},
    FormatMoney=function(value) return tostring(value) end,
}
local function load(name) assert(loadfile(name..".lua"))("LootTracker",LL) end
load("Ledger");load("BundledSamples");load("Report");load("SampleExport")
local L,R,E=LL.Ledger,LL.Report,LL.SampleExport
local function rows(scope,search,min,class,zone)
    return R.Bestiary(scope or "accountLifetime",search or "","name",min or 1,class or "all",zone)
end
local function close(a,b) return math.abs(a-b)<0.000001 end
local function find(list,id) for _,v in ipairs(list) do if v.id==id then return v end end end
local function item(row,key) for _,v in ipairs(row.entries) do if v.itemKey==key then return v end end end
local db=LL.BundledSamples.mobs
assert(db[3834].kills==164 and db[3919].kills==172)
local r=rows()
assert(#r==2 and r[1].bundled and not r[1].mixed and r[1].name=="Crazed Ancient" and r[2].name=="Withered Ancient")
assert(r[1].classification=="normal" and close(r[1].value,(13837+69*price)/164))
assert(close(r[2].value,(12477+70*price)/172))
local e=item(r[1],"11151:0")
assert(e.count==2 and close(e.rate,2/164) and e.average==1 and e.minimum==1 and e.maximum==1 and close(e.perKill,2*price/164))
assert(#rows("characterLifetime","Test Rune")==2) -- names from item cache are searchable
assert(#rows(nil,nil,165)==1 and rows(nil,nil,165)[1].id==3919)
assert(#rows(nil,nil,nil,"elite")==0)
-- No invented location membership for the seed dataset.
L.BestiaryLocations=function() return {zone={mobs={[3834]=true}}} end
assert(#rows(nil,nil,nil,nil,"zone")==1 and rows(nil,nil,nil,nil,"zone")[1].id==3834)
assert(#rows(nil,nil,nil,nil,"notObserved")==0)
-- Reprice dynamically, and flag missing prices without dropping the coin value.
price=20
assert(close(rows()[1].value,(13837+69*20)/164))
missing="11151:0"
assert(rows()[1].incomplete and close(rows()[1].value,(13837+67*20)/164))
missing=nil
-- The user's history, session earnings, all-time earnings and subsequent
-- export must not contain a single bundled kill or manufactured item.
assert(not next(LL.DB.mobs) and not next(LL.CharDB.session.mobs))
assert(R.Build("session").totals.total==0 and R.Build("alltime").totals.kills==0)
assert(#E.Build(LL.DB).monsters==0)
-- A local mixed record is weaker than a bundled complete estimate.
LL.DB.mobs[3834]={name="Crazed Ancient",kills=200,coin=200,items={},unclaimed={}}
assert(find(rows(),3834).bundled)
local function personal()
    L.RecordSoloSample(3834,"Crazed Ancient",{["765:0"]=1},1000,
        {{itemKey="765:0",name="Personal Item",qty=1}})
end
for i=1,99 do personal() end
assert(find(rows(),3834).kills==164 and find(rows(),3834).bundled)
LL.DB.settings.useBundledSamples=false
local off=rows()
assert(#off==1 and off[1].kills==99 and not off[1].bundled and not off[1].mixed)
LL.DB.settings.useBundledSamples=true
personal()
local own=find(rows(),3834)
assert(own.kills==100 and not own.bundled and not own.mixed and own.value==1020)
assert(db[3834].kills==164 and db[3834].coin==13837)
assert(#E.Build(LL.DB).monsters==1 and E.Build(LL.DB).monsters[1].samples==100 and E.Build(LL.DB).monsters[1].coin.total==100000)
-- The tooltip picks exactly the same record as the Bestiary.
local handler, lines
Enum={TooltipDataType={Unit=1}}
TooltipDataProcessor={AddTooltipPostCall=function(_,fn) handler=fn end}
GameTooltip={AddDoubleLine=function(_,label,value) lines[#lines+1]={label,value} end}
IsShiftKeyDown=function() return true end
load("UI_UnitTooltip")
lines={};handler(GameTooltip,{guid="3919"})
assert(#lines==1 and lines[1][1]=="Kill (bundled)" and lines[1][2]:find("(172)",1,true))
lines={};handler(GameTooltip,{guid="3834"})
assert(#lines==1 and lines[1][1]=="Kill" and lines[1][2]=="1020 (100)")
LL.DB.settings.useBundledSamples=false
lines={};handler(GameTooltip,{guid="3919"})
assert(#lines==0)
print("bundled sample fallback, dynamic pricing, exact counts, filters, tooltip agreement and ledger/export isolation passed")
