-- Run from repository root: lua tests/session_merge.lua
local LL = {
    DB = {mobs={}, unattributed={coin=0,items={},unclaimed={}}, settings={}, filters={}},
    CharDB = {history={}},
    Now = function() return 10000 end,
    Plain = function(x) return x end,
    RegisterEvent = function() end,
    On = function() end,
    Fire = function() end,
    Print = function() end,
}
function GetInstanceInfo() return nil, "none", nil,nil,nil,nil,nil,0 end
function GetRealZoneText() return "Test Zone" end
assert(loadfile("Session.lua"))("LootTracker", LL)
assert(loadfile("Ledger.lua"))("LootTracker", LL)
local S,L = LL.Session, LL.Ledger
S.Start()
local function archive(id, qty, seconds)
    return {label="Archive", startTime=1,endTime=2,activeSeconds=seconds,
        snapshot={mobs={[123]={name="Test",kills=qty,coin=qty,items={x={name="Item",count=qty}},unclaimed={}}},unattributed={coin=0,items={},unclaimed={}}}}
end
local a,b = archive(1,2,30),archive(2,3,40)
LL.CharDB.history={a,b}
L.RecordItem(123,"x","Item",nil,1,"live")
local live = S.Get()
local entry = live.mobs[123].items.x
local all = LL.DB.mobs[123].items.x.count
assert(S.MergeActive({[a]=true,[b]=true}))
assert(live.mobs[123].items.x == entry, "live receipt identity preserved")
assert(entry.count==6 and entry.guids.live)
assert(live.activeSeconds==70)
assert(LL.DB.mobs[123].items.x.count==all)
assert(a.snapshot.mobs[123].items.x.count==2)
assert(not S.MergeActive({[a]=true}))
assert(entry.count==6)
S.Restart("Merged")
local merged=LL.CharDB.history[1]
assert(not S.MergeActive({[merged]=true,[a]=true}))
assert(next(S.Get().mobs)==nil)
assert(S.MergeActive({[merged]=true}))
assert(not S.MergeActive({[b]=true}))
assert(S.Get().mobs[123].items.x.count==6)
print("session merge regression tests passed")

-- History caps must not alter lifetime totals.
LL.DB.settings.sessionHistoryLimit=1
S.Restart("Capped")
assert(#S.History()==1 and LL.DB.mobs[123].items.x.count==all)
LL.DB.settings.sessionHistoryLimit=0
S.Restart("Unlimited")
assert(#S.History()==2 and LL.DB.mobs[123].items.x.count==all)

-- Simulate a fresh addon load for each login/reload scenario.
local function loadSession()
 assert(loadfile("Session.lua"))("LootTracker", LL)
 return LL.Session
end
local yes,no
LL.Widgets={Confirm=function(id, text, accept, cancel) yes,no=accept,cancel end}
S=loadSession(); S.Start(); LL.CharDB.history={}
L.RecordItem(123,"login","Item",nil,2)
local prior=S.Get(); prior.customName="Farm"; prior.activeSeconds=30
S.OnEnteringWorld(false,true)
assert(S.Get()==prior and not yes)
S=loadSession(); S.OnEnteringWorld(true,false)
assert(S.Get()~=prior and #S.History()==1 and yes)
L.RecordItem(123,"login","Item",nil,1)
yes()
assert(#S.History()==0 and S.Get().mobs[123].items.login.count==3)
assert(S.Get().customName=="Farm" and S.Get().activeSeconds==30)
S=loadSession(); S.OnEnteringWorld(true,false); no()
assert(#S.History()==1 and not next(S.Get().mobs))
S=loadSession(); S.OnEnteringWorld(true,false)
assert(#S.History()==1)
LL.DB.settings.newSessionOnLogin=false
L.RecordItem(123,"login","Item",nil,1)
prior=S.Get(); S=loadSession(); S.OnEnteringWorld(true,false)
assert(S.Get()==prior)
print("login session rotation regressions passed")

-- Continuing a login session retains inventory identity, including consumption before accepting.
LL.DB.settings.newSessionOnLogin=true
S=loadSession(); S.Start(); LL.CharDB.history={}
L.RecordItem(123,"gear","Gear",nil,1,"login-gear-a")
L.RecordItem(123,"gear","Gear",nil,1,"login-gear-b")
S=loadSession(); S.OnEnteringWorld(true,false)
assert(L.Consume("login-gear-a"))
yes()
local gear=S.Get().mobs[123].items.gear
assert(gear.count==2 and gear.consumed==1 and gear.guids["login-gear-b"])
assert(not gear.guids["login-gear-a"])
assert(L.Consume("login-gear-b") and gear.consumed==2)
assert(not L.Consume("login-gear-b"))
assert(not S.pendingLoginArchive)
print("login consumption regression passed")

S=loadSession(); S.Start(); LL.CharDB.history={}
L.RecordItem(123,"decline","Gear",nil,1,"decline-gear")
S=loadSession(); S.OnEnteringWorld(true,false)
assert(L.Consume("decline-gear")); no()
local archived=S.History()[1].snapshot.mobs[123].items.decline
assert((archived.consumed or 0)==0 and archived.guids["decline-gear"])
assert(not S.pendingLoginConsumed)

-- Coin samples exclude legacy kills and preserve zero-drop observations on merge.
S.Start()
L.RecordKill(456,"Coin mob",{})
L.RecordKill(456,"Coin mob",{},0)
L.RecordKill(456,"Coin mob",{},100)
L.RecordCoin(456,50)
local coinArchive=S.Restart("Coin samples")
L.RecordKill(456,"Coin mob",{},300)
assert(S.MergeActive({[coinArchive]=true}))
local coins=S.Get().mobs[456]
assert(coins.coinSamples==3 and coins.coinHits==2 and coins.coinObserved==400)
assert(coins.coinMin==100 and coins.coinMax==300 and coins.coin==50)
assert(LL.DB.mobs[456].coinSamples==3)
print("coin distribution regression passed")

-- Permanent zone aggregates survive run resets and history deletion.
local zoneName="Zone A"
GetRealZoneText=function() return zoneName end
L.RecordKill(987,"Zone mob",{x=2},100)
L.RecordItem(987,"x","Item",nil,2,"zone-guid")
L.RecordCoin(987,100)
local keyA=L.CurrentZoneKey()
local a=L.BestiaryZones("characterLifetime")[keyA].mobs[987]
assert(a.kills==1 and a.coin==100 and a.items.x.count==2)
assert(a.dropHits.x==1 and a.dropQuantity.x==2 and not a.items.x.guids)
L.ResetScope("zone")
zoneName="Zone B"
L.RecordKill(987,"Zone mob",{},0)
L.RecordCoin(987,20)
local keyB=L.CurrentZoneKey()
assert(keyA~=keyB)
assert(L.BestiaryZones("characterLifetime")[keyB].mobs[987].coin==20)
assert(L.BestiaryZones("accountLifetime")[keyA].mobs[987].kills==1)
LL.CharDB.zoneHistory={}
assert(a.kills==1 and a.coin==100)
assert(LL.DB.mobs[987].kills==2 and LL.DB.mobs[987].coin==120)
L.ResetScope("alltime",true)
assert(not next(L.BestiaryZones("characterLifetime")))
assert(L.BestiaryZones("accountLifetime")[keyA].mobs[987].kills==1)
print("permanent zone aggregate regression passed")

-- Zone membership is a set, not a migration of loot totals.
local locations=L.BestiaryLocations()
assert(locations[keyA].mobs[987] and locations[keyB].mobs[987])
assert(L.BestiaryLocations()[keyA].mobs[987]==true)
assert(LL.DB.mobs[987].kills==2 and LL.DB.mobs[987].coin==120)
LL.CharDB.zoneHistory={{key="historical",label="Historical zone",snapshot={mobs={[987]={kills=9},[988]={kills=0},[-1]={kills=2}}}}}
assert(L.BestiaryLocations().historical.mobs[987])
assert(not L.BestiaryLocations().historical.mobs[988])
assert(not L.BestiaryLocations().historical.mobs[-1])
LL.CharDB.zoneHistory={}
assert(L.BestiaryLocations().historical.mobs[987])
assert(LL.DB.mobs[987].kills==2)
print("bestiary location union regression passed")

-- Shared world tooltip and Bestiary valuation must ignore consumption and display filters.
LL.Items={Info=function() return {quality=1} end,Icon=function() return nil end}
LL.Pricing={GetBestPrice=function(key) if key=="x" then return 40 end end}
assert(loadfile("Report.lua"))("LootTracker",LL)
local mob=LL.DB.mobs[987]
mob.items.x.consumed=1
LL.DB.filters.x=true
local value,unit,kills,partial=LL.Report.MonsterAverage(mob)
assert(value==100 and unit=="kill" and kills==2 and not partial)
for _,key in ipairs({keyA,keyB,"historical"}) do
    local rows=LL.Report.Bestiary("accountLifetime","Zone mob","value",1,"all",key)
    assert(#rows==1 and rows[1].id==987 and rows[1].value==value and rows[1].kills==2)
end
assert(#LL.Report.Bestiary("accountLifetime","Zone mob","value",1,"all","missing")==0)
mob.items.unknown={name="Unknown item",count=1}
local v,_,_,missing=LL.Report.MonsterAverage(mob)
assert(v==value and missing)
LL.DB.filters.x=nil
print("shared monster valuation regression passed")
