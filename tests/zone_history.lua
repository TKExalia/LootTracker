-- Run from repository root: lua tests/zone_history.lua
local now, name, kind, map = 10000, "Elwynn Forest", "none", 0
local listeners = {}
local LL = {
    DB = {mobs={},unattributed={coin=0,items={},unclaimed={}},settings={},filters={}},
    CharDB = {history={}},
    Now = function() return now end,
    Plain = function(x) return x end,
    RegisterEvent = function() end,
    On = function(event, fn) listeners[event] = fn end,
    Fire = function(event, ...) if listeners[event] then listeners[event](...) end end,
    Print = function() end,
}
function GetInstanceInfo() return name,kind,nil,nil,nil,nil,nil,map end
function GetRealZoneText() return name end
assert(loadfile("Session.lua"))("LootTracker", LL)
assert(loadfile("Ledger.lua"))("LootTracker", LL)
local S, L = LL.Session, LL.Ledger
S.Start()
local function travel(n,k,m) name,kind,map=n,k,m; now=now+10; return L.Zone() end
local function loot(id) L.RecordItem(id,"item","Item",nil,1) end
local function count(z,id)
    return z and z.mobs[id] and z.mobs[id].items.item.count or 0
end
-- Overworld records archive on departure, and empty zones never archive.
travel("Empty Zone","none",0)
assert(#L.ZoneHistory()==0)
travel("Dungeon A","party",100)
loot(11)
local dungeon=L.Zone()
travel("Empty Zone","none",0)
assert(#L.ZoneHistory()==1 and L.ZoneHistory()[1].snapshot.mobs==dungeon.mobs)
assert(L.Zone().label=="Dungeon A", "empty live zone displays last populated archive")
-- Disabled separation resumes the unfinished same-map dungeon.
LL.DB.settings.separateDungeonRuns=false
travel("Dungeon A","party",100)
assert(LL.CharDB.zoneLoot.mobs==dungeon.mobs and count(L.Zone(),11)==1)
local resumed=LL.CharDB.zoneLoot
assert(#L.ZoneHistory()==0)
loot(11)
-- Reset with toggle disabled must not split an active run.
LL.DB.settings.separateDungeonRuns=false
L.OnDungeonReset("Dungeon A")
assert(LL.CharDB.zoneLoot==resumed and count(resumed,11)==2)
LL.DB.settings.separateDungeonRuns=true
-- A reset for another dungeon must leave the current run intact.
L.OnDungeonReset("Dungeon B")
assert(LL.CharDB.zoneLoot==resumed)
-- Confirmed reset separates the same-map run and archives the previous one.
L.OnDungeonReset("Dungeon A")
assert(LL.CharDB.zoneLoot==nil)
assert(#L.ZoneHistory()==1 and L.ZoneHistory()[1].finished)
assert(count(L.ZoneHistory()[1].snapshot,11)==2)
L.Zone() -- initializes an empty tracking zone, but UI displays the last populated archive
local fresh=LL.CharDB.zoneLoot
assert(fresh~=dungeon and count(fresh,11)==0)
loot(22)
-- A subsequent reset cannot resurrect the finished record.
travel("Empty Zone","none",0)
travel("Dungeon A","party",100)
assert(count(L.Zone(),22)==0 and count(L.Zone(),11)==0)
assert(L.Zone().label=="Dungeon A" and L.Zone().mobs==LL.CharDB.zoneLoot.mobs)
local before=#L.ZoneHistory()
travel("Empty Zone","none",0)
travel("Dungeon A","party",100)
assert(#L.ZoneHistory()==before, "empty visits must not archive")
loot(23)
local current=LL.CharDB.zoneLoot
assert(L.Zone()==current, "same-map refresh preserves live run")
-- Reset while outside marks only matching unfinished records.
travel("Dungeon B","party",200)
loot(33)
travel("Empty Zone","none",0)
local b
for _,entry in ipairs(L.ZoneHistory()) do
    if entry.label=="Dungeon B" then b=entry end
end
assert(b and not b.finished)
L.OnDungeonReset("Dungeon B")
assert(b.finished)
travel("Dungeon B","party",200)
assert(count(LL.CharDB.zoneLoot,33)==0)
-- Scoped reset archives the old data, leaves an empty current record.
loot(44)
L.ResetScope("zone")
assert(count(LL.CharDB.zoneLoot,44)==0)
local archived
for _,entry in ipairs(L.ZoneHistory()) do
    if entry.label=="Dungeon B" and entry.snapshot.mobs[44] then archived=entry end
end
assert(archived and archived.finished)
-- Fallback rename must target the displayed archive, not the empty live zone.
travel("Empty Zone","none",0)
local live=LL.CharDB.zoneLoot
local target=L.ZoneRenameTarget()
assert(target~=live and target.snapshot and target.label=="Dungeon B")
target.customName="Renamed dungeon"
assert(L.Zone().customName=="Renamed dungeon" and not live.customName)
-- Combined records are not eligible as the automatic fallback.
table.insert(L.ZoneHistory(),1,{combined=true,label="Combined",snapshot=target.snapshot})
assert(L.ZoneRenameTarget()==target)
-- A populated live zone takes precedence over the fallback.
loot(55)
assert(L.ZoneRenameTarget()==live and L.Zone().label=="Empty Zone")
print("zone history regression tests passed")

-- Re-entry after a wipe: merge unfinished fragment into live dungeon once.
travel("Dungeon C","party",300)
loot(66)
travel("Empty Zone","none",0)
travel("Dungeon C","party",300)
loot(66)
local fragment
for _, entry in ipairs(L.ZoneHistory()) do
    if entry.label=="Dungeon C" then fragment=entry end
end
assert(fragment and not fragment.finished and L.CanMergeZone(fragment))
local totalBefore=count(LL.DB,66)
assert(L.MergeActiveZone({[fragment]=true}))
assert(count(LL.CharDB.zoneLoot,66)==2 and count(LL.DB,66)==totalBefore)
assert(not L.MergeActiveZone({[fragment]=true}))
assert(count(LL.CharDB.zoneLoot,66)==2)
for _, entry in ipairs(L.ZoneHistory()) do assert(entry~=fragment) end

LL.DB.settings.zoneHistoryLimit=1
L.ResetScope("zone")
assert(#L.ZoneHistory()==1 and count(LL.DB,66)==totalBefore)
LL.DB.settings.zoneHistoryLimit=0
loot(77)
L.ResetScope("zone")
assert(#L.ZoneHistory()==2 and count(LL.DB,66)==totalBefore)

-- Re-entry offer, decline, and stale acceptance.
local offeredLive, offeredRecord
LL.On("ZONE_RESUME_AVAILABLE", function(live, record) offeredLive, offeredRecord = live, record end)
travel("Resume A","none",0)
loot(88)
travel("Transit","none",0)
travel("Resume A","none",0)
assert(offeredLive==LL.CharDB.zoneLoot and offeredRecord.label=="Resume A")
local oldLive, oldRecord=offeredLive,offeredRecord
L.DeclineZoneResume(oldLive,oldRecord)
assert(L.Zone()==oldLive and count(oldLive,88)==0)
offeredLive=nil
travel("Transit","none",0)
travel("Resume A","none",0)
assert(not offeredLive and not L.ResumeZone(oldLive,oldRecord))
loot(89)
travel("Transit","none",0)
travel("Resume A","none",0)
assert(offeredLive==LL.CharDB.zoneLoot)
assert(L.ResumeZone(offeredLive,offeredRecord))
assert(count(LL.CharDB.zoneLoot,89)==1)
print("zone resume regression tests passed")
