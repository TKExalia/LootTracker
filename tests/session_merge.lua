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
