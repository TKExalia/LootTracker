-- Run from repository root: lua tests/zone_history.lua
local now, name, kind, map = 10000, "Elwynn Forest", "none", 0
local listeners = {}
local LL = {
    DB = {mobs={},unattributed={coin=0,items={},unclaimed={}},settings={autoMergeZoneSessions=false},filters={}},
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

-- The default is exactly the same eligible merge as manually accepting
-- the re-entry popup, including existing saved settings without the key.
LL.CharDB.zoneLoot=nil
LL.CharDB.zoneHistory={}
S.Start()
LL.DB.settings.autoMergeZoneSessions=nil
offeredLive,offeredRecord=nil,nil
travel("Auto Resume","none",0)
loot(90)
L.RecordAuctionPurchase("hide","Hide",nil,60,13200)
L.RecordVendorPurchase("thread","Thread",nil,1,81)
local start=LL.CharDB.zoneLoot.startTime
travel("Empty Transit","none",0)
local oldFragment=L.ZoneHistory()[1]
local previousSeconds=oldFragment.activeSeconds
local historyEvents=0
LL.On("HISTORY_CHANGED", function() historyEvents=historyEvents+1 end)
travel("Auto Resume","none",0)
local autoLive=LL.CharDB.zoneLoot
assert(not offeredLive and #L.ZoneHistory()==0 and historyEvents==1)
assert(count(autoLive,90)==1 and autoLive.startTime==start and autoLive.activeSeconds==previousSeconds)
assert(autoLive.mobs[-8].items.hide.purchaseCopper==13200)
assert(autoLive.mobs[-9].items.thread.purchaseCopper==81)
assert(S.Get().mobs[-8].items.hide.purchaseCopper==13200)
assert(LL.DB.mobs[-8].items.hide.purchaseCopper==13200)
assert(not L.ResumeZone(autoLive,oldFragment))
assert(L.Zone()==autoLive and count(autoLive,90)==1 and historyEvents==1)
loot(90)
travel("Empty Transit","none",0)
travel("Auto Resume","none",0)
assert(count(LL.CharDB.zoneLoot,90)==2 and count(S.Get(),90)==2 and count(LL.DB,90)==2)
assert(#L.ZoneHistory()==0 and historyEvents==2 and not offeredLive)

-- Explicitly enabled auto-merge applies to dungeon fragments too, but
-- confirmed resets remain independent.
LL.DB.settings.autoMergeZoneSessions=true
travel("Auto Dungeon","party",600)
loot(91)
travel("Empty Transit","none",0)
travel("Auto Dungeon","party",600)
assert(count(LL.CharDB.zoneLoot,91)==1 and not offeredLive)
L.OnDungeonReset("Auto Dungeon")
travel("Auto Dungeon","party",600)
assert(count(LL.CharDB.zoneLoot,91)==0 and L.ZoneHistory()[1].finished)

-- A manually declined fragment must not become eligible after enabling.
LL.DB.settings.autoMergeZoneSessions=false
travel("Declined Zone","none",0)
loot(92)
travel("Empty Transit","none",0)
travel("Declined Zone","none",0)
assert(offeredLive==LL.CharDB.zoneLoot)
local declined=offeredRecord
L.DeclineZoneResume(offeredLive,declined)
offeredLive,offeredRecord=nil,nil
LL.DB.settings.autoMergeZoneSessions=true
travel("Empty Transit","none",0)
travel("Declined Zone","none",0)
assert(count(LL.CharDB.zoneLoot,92)==0 and declined.resumeDeclined and not offeredLive)
-- Only the existing latest matching fragment is eligible, not a more
-- distant, combined, or finished record.
travel("Combined Zone","none",0)
loot(93)
travel("Empty Transit","none",0)
L.ZoneHistory()[1].combined=true
travel("Combined Zone","none",0)
assert(count(LL.CharDB.zoneLoot,93)==0 and L.ZoneHistory()[1].combined)
travel("Older Zone","none",0)
loot(94)
travel("Different Zone","none",0)
loot(95)
travel("Older Zone","none",0)
assert(count(LL.CharDB.zoneLoot,94)==0 and L.ZoneHistory()[1].label=="Different Zone")
assert(not offeredLive)
print("automatic zone resume regressions passed")

-- Merge a saved combination from the archive navigation controls.
LL.Report = {Build=function() return {totals={},sections={}} end}
local function visit(n, m)
    travel(n,"party",m)
    loot(101)
    travel("Transit","none",0)
    return L.ZoneHistory()[1]
end
local function combine(a,b)
    return S.CombineHistory("zone",{[a]=true,[b]=true})
end
LL.DB.settings.autoMergeZoneSessions=false
local a=visit("Keep",401)
local b1=visit("Keep",401)
local c=visit("Keep",401)
local other=visit("Keep",402)
local pair=combine(a,b1)
local overlap=combine(b1,c)
local route=combine(a,other)
travel("Keep","party",402)
assert(not L.CanMergeZone(pair) and not L.CanMergeZone(route))
travel("Keep","party",401)
assert(L.CanMergeZone(pair) and not L.CanMergeZone(route))
assert(not L.CanMergeZone({combined=true,key=a.key,snapshot=a.snapshot}))
assert(not L.MergeActiveZone({[pair]=true,[a]=true}))
assert(not L.MergeActiveZone({[pair]=true,[overlap]=true}))
loot(101)
local lifetime=count(LL.DB,101)
assert(L.MergeActiveZone({[pair]=true}))
assert(count(LL.CharDB.zoneLoot,101)==3 and count(LL.DB,101)==lifetime)
assert(LL.CharDB.zoneLoot.activeSeconds==a.activeSeconds+b1.activeSeconds)
assert(not L.CanMergeZone(a) and not L.CanMergeZone(b1) and not L.CanMergeZone(overlap))
assert(not combine(a,c) and L.CanMergeZone(c))
assert(not L.MergeActiveZone({[pair]=true}))
local d=visit("Fort",403)
local e=visit("Fort",403)
local fort=combine(d,e)
LL.DB.settings.separateDungeonRuns=false
travel("Fort","party",403)
assert(count(LL.CharDB.zoneLoot,101)==1 and not L.CanMergeZone(fort))
assert(L.CanMergeZone(d))
print("combined zone location, overlap and dungeon resume checks passed")

LL.DB.settings.separateDungeonRuns=true
local g=visit("Tower",404)
local h=visit("Tower",404)
local tower=combine(g,h)
travel("Tower","party",404)
assert(L.MergeActiveZone({[g]=true}))
assert(not L.CanMergeZone(tower) and L.CanMergeZone(h))

-- Exercise the open selection window with a single archive and a changing filter.
local panel, row
local function noop() end
local function widget()
    return setmetatable({IsShown=function() return true end,
        SetText=function(self,text) self.text=text end,
        SetScript=function(self,key,fn) self[key]=fn end}, {__index=function() return noop end})
end
function CreateFrame(kind)
    local frame=widget()
    if kind=="Button" then row=frame end
    return frame
end
UISpecialFrames,tinsert,date={},table.insert,function() return "" end
LL.UI={}
LL.Widgets={CreateWindow=function() panel=widget(); return panel end,
    ContentTop=function() return 0 end, CreateLabel=widget,CreateInset=widget,CreateButton=widget}
LL.FormatMoneyShort,LL.FormatDuration=tostring,tostring
LL.CharDB.zoneHistory={d}
LL.Report.Build=function() return {totals={total=L.IsFiltered("item") and 0 or 150}} end
assert(loadfile("UI_History.lua"))("LootTracker",LL)
LL.UI.OpenCombination("zone")
row.OnClick()
assert(panel.summary.text:match("^1 selected.*150$"))
L.Filter("item","Item")
assert(panel.summary.text:match("^1 selected.* 0$"))
L.Unfilter("item")
assert(panel.summary.text:match("^1 selected.*150$"))
