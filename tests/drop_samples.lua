-- Run from repository root: lua tests/drop_samples.lua
-- Exercises real Ledger.lua drop sampling, reset isolation, hourly expiry,
-- container exclusions and detached historical aggregation.
local now, zoneName = 10000, "Forest"
local LL = {
    DB = {mobs={},unattributed={coin=0,items={},unclaimed={}},settings={},filters={}},
    CharDB = {session={mobs={},unattributed={coin=0,items={},unclaimed={}}}},
    Now = function() return now end, Plain = function(x) return x end,
    RegisterEvent = function() end, Fire = function() end,
    Session = {GetActiveSeconds=function() return 0 end},
}
function GetInstanceInfo() return nil, "none",nil,nil,nil,nil,nil,0 end
function GetRealZoneText() return zoneName end
assert(loadfile("Ledger.lua"))("LootTracker", LL)
local L=LL.Ledger
local function check(rec, samples, hits, qtySamples, qtyHits, total, low, high)
    assert(rec.dropSamples==samples)
    assert((rec.dropHits or {}).fur==hits)
    assert(rec.quantitySamples==qtySamples)
    assert((rec.quantityHits or {}).fur==qtyHits)
    assert((rec.dropQuantity or {}).fur==total)
    assert((rec.quantityMin or {}).fur==low)
    assert((rec.quantityMax or {}).fur==high)
end
-- Unsampled legacy corpses and complete empty windows remain distinct.
L.RecordKill(123,"Wolf",nil)
L.RecordKill(123,"Wolf",{})
L.RecordKill(123,"Wolf",{fur=2,claw=1})
L.RecordKill(123,"Wolf",{fur=4})
local original=L.Mobs("session")[123]
assert(original.kills==4)
check(original,3,2,3,2,6,2,4)
for _, scope in ipairs({"alltime","hour","zone"}) do
    check(L.Mobs(scope)[123],3,2,3,2,6,2,4)
end
check(LL.CharDB.lifetime.mobs[123],3,2,3,2,6,2,4)
-- Eligible container sources sample full identifiable windows but not kills.
L.RecordContainerSample(-1234,"Chest",{fur=3})
local box=L.Mobs("session")[-1234]
check(box,1,1,1,1,3,3,3)
assert((box.kills or 0)==0)
L.RecordContainerSample(123,"Wolf",{fur=1})
L.RecordContainerSample(-1,"Fishing",{fur=1})
L.RecordContainerSample(-2,"Disenchant",{fur=1})
L.RecordContainerSample(-1234.5,"World object",{fur=1})
L.RecordContainerSample(-1000000001,"Group",{fur=1})
assert(L.Mobs("session")[123]==original and original.dropSamples==3)
assert(L.Mobs("session")[-1]==nil and L.Mobs("session")[-2]==nil)
assert(L.Mobs("session")[-1234.5]==nil)
-- An archived snapshot remains unchanged when the live session is replaced.
local historical={mobs=LL.CharDB.session.mobs,unattributed=LL.CharDB.session.unattributed}
LL.CharDB.session={mobs={},unattributed={coin=0,items={},unclaimed={}}}
L.RecordKill(123,"Wolf",{fur=5})
check(L.Mobs("session")[123],1,1,1,1,5,5,5)
check(historical.mobs[123],3,2,3,2,6,2,4)
local combined=L.MergeSnapshots({historical,LL.CharDB.session})
check(combined.mobs[123],4,3,4,3,11,2,5)
assert(combined.mobs[123]~=original and combined.mobs[123]~=L.Mobs("session")[123])
assert(original.dropSamples==3 and L.Mobs("session")[123].dropSamples==1)
-- A selected lifetime reset does not alter account, live session or archive.
L.ResetScope("alltime",true)
assert(LL.CharDB.lifetime.mobs[123]==nil)
check(LL.DB.mobs[123],4,3,4,3,11,2,5)
assert(L.Mobs("session")[123].dropSamples==1)
-- Hour expiry discards sampled windows, retaining lifetime samples.
now=now+3601
assert(L.Mobs("hour")[123]==nil)
check(LL.DB.mobs[123],4,3,4,3,11,2,5)
-- Repeated same-window keys are aggregated before calling RecordKill.
-- Verify legacy historical rows missing new sampling keys merge safely.
local legacy={mobs={[123]={name="Wolf",kills=2,coin=0,items={},unclaimed={}}},unattributed={coin=0,items={},unclaimed={}}}
local migrated=L.MergeSnapshots({legacy,historical})
assert(migrated.mobs[123].kills==6)
check(migrated.mobs[123],3,2,3,2,6,2,4)
print("drop samples regression tests passed")
