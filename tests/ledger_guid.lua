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
    assert(type(receipt) == "table" and #receipt == 5, "receipt references five scopes")
    return receipt
end
local first = fresh("item:1")
ledger.AttachGuid(123, "item:1", "GUID-A", first)
for _, ref in ipairs(first) do eq(ref.entry.guids["GUID-A"], true, "all receipt scopes") end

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
print("ledger GUID regression tests passed")
