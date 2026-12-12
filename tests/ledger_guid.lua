-- Run with: lua tests/ledger_guid.lua
-- Minimal standalone WoW mock; exercises real Ledger.lua.
local now, zoneName = 10000, "Zone A"
local LL = {
    DB = {mobs={}, unattributed={coin=0,items={},unclaimed={}}, filters={}, settings={}},
    CharDB = {session={mobs={},unattributed={coin=0,items={},unclaimed={}}}},
    Now = function() return now end,
    Plain = function(x) return x end,
    RegisterEvent = function() end,
    Fire = function() end,
    Session = {GetActiveSeconds = function() return 0 end, ClearHistory = function() end, ResetSession = function() end},
}
function GetInstanceInfo() return nil, "none", nil, nil, nil, nil, nil, 0 end
function GetRealZoneText() return zoneName end
local chunk = assert(loadfile("Ledger.lua") or loadfile("../Ledger.lua"))
chunk("LootTracker", LL)
local ledger = LL.Ledger
local function eq(actual, expected, label)
    assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function fresh(key)
    local receipt = ledger.RecordItem(123, key, key, nil, 1)
    assert(type(receipt) == "table" and #receipt == 7, "receipt references five live scopes and two permanent zone scopes")
    return receipt
end
local first = fresh("item:1")
ledger.AttachGuid(123, "item:1", "GUID-A", first)
for _, ref in ipairs(first) do
    if ref.container.permanentZone then eq(ref.entry.guids,nil,"permanent records have no GUIDs")
    else eq(ref.entry.guids["GUID-A"],true,"live receipt scopes") end
end

local old = fresh("item:2")
local oldZone = old[3].entry
zoneName = "Zone B"
local new = fresh("item:2")
ledger.AttachGuid(123, "item:2", "GUID-B", old)
eq(oldZone.guids, nil, "old zone not mutated")
eq(new[3].entry.guids, nil, "new zone not misattributed")
eq(old[1].entry.guids["GUID-B"], true, "account scope retained")

local reset = fresh("item:3")
ledger.ResetScope("hour")
ledger.ResetScope("zone")
ledger.ResetScope("alltime", true)
ledger.ResetScope("alltime", false)
LL.CharDB.session = {mobs={},unattributed={coin=0,items={},unclaimed={}}}
ledger.AttachGuid(123, "item:3", "GUID-C", reset)
for _, ref in ipairs(reset) do eq(ref.entry.guids, nil, "reset scope untouched") end

local expired = fresh("item:4")
now = now + 3601
ledger.RecordItem(123, "item:4", "item:4", nil, 1)
ledger.AttachGuid(123, "item:4", "GUID-D", expired)
eq(expired[4].entry.guids, nil, "expired bucket untouched")
eq(expired[1].entry.guids["GUID-D"], true, "account lifetime still attaches")
-- The hour view must preserve only the unexpired bucket after compaction.
local hour = ledger.Mobs("hour")
eq(hour[123].items["item:4"].count, 1, "hour keeps new bucket only")
local snapshot = ledger.Snapshot("hour")
eq(ledger.Snapshot("hour"), snapshot, "reuse unchanged aggregate")
ledger.RecordCoin(123, 25)
local nextSnapshot = ledger.Snapshot("hour")
assert(nextSnapshot ~= snapshot, "coin invalidates aggregate")
eq(nextSnapshot.mobs[123].coin, 25, "coin reflected")
local tracked = ledger.RecordItem(123, "item:5", "item:5", nil, 1, "GUID-E")
eq(ledger.Snapshot("hour").mobs[123].items["item:5"].consumed, 0, "not consumed")
ledger.Consume("GUID-E")
eq(ledger.Snapshot("hour").mobs[123].items["item:5"].consumed, 1, "consumption invalidates")
now = now + 3599
eq(ledger.Snapshot("hour").mobs[123].coin, 25, "before exact expiry")
now = now + 1
eq(ledger.Snapshot("hour").mobs[123], nil, "exact expiry")
ledger.RecordKill(123, "Test", {["item:5"]=2})
eq(ledger.Snapshot("hour").mobs[123].dropQuantity["item:5"], 2, "quantity sample")
ledger.ResetMob(123)
eq(ledger.Snapshot("hour").mobs[123], nil, "mob reset invalidates")
ledger.RecordCoin(nil, 10)
ledger.ResetScope("hour")
eq(ledger.Snapshot("hour").unattributed.coin, 0, "hour reset invalidates")
print("ledger GUID and hour cache regression tests passed")

ledger.RecordKill(123, "Test")
local stable = ledger.Snapshot("hour")
assert(not ledger.Consume("unknown-guid"))
eq(ledger.Snapshot("hour"), stable, "unmatched consume preserves cache")
ledger.SetName(123, "Test")
eq(ledger.Snapshot("hour"), stable, "known name preserves cache")

ledger.RecordItem(123, "filter-test", "Test", nil, 2)
ledger.RecordItem(nil, "filter-test", "Test", nil, 3)
local before = ledger.Totals("hour").itemCount
ledger.Filter("filter-test", "Test")
eq(ledger.Totals("hour").itemCount, before-5, "filtered item count")
ledger.Unfilter("filter-test")
eq(ledger.Totals("hour").itemCount, before, "unfiltered item count restored")

-- Consuming a GUID must affect only the matching source across all live scopes.
for i,source in ipairs({123,-1001,-1000000000,-12345.125}) do
 local key="consume-test:"..i
 local a=ledger.RecordItem(source,key,key,nil,1,"consume-"..i)
 local b=ledger.RecordItem(456,key,key,nil,1,"keep-"..i)
 assert(ledger.Consume("consume-"..i))
 assert(not ledger.Consume("consume-"..i))
 for _,ref in ipairs(a) do eq(ref.entry.consumed or 0,ref.container.permanentZone and 0 or 1,"source consumed only in live scopes") end
 for _,ref in ipairs(b) do eq(ref.entry.consumed or 0,0,"other source retained") end
end
