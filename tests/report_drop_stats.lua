-- Run from repository root: lua tests/report_drop_stats.lua
-- Verify that collected corpse/container drop samples reach the visible
-- item model without showing misleading rates for unsampled source types.
local LL = {
    DB = {
        mobs={},unattributed={coin=0,items={},unclaimed={}},
        settings={collapsed={},sortMode="value"},filters={},
    },
    CharDB = {session={mobs={},unattributed={coin=0,items={},unclaimed={}}}},
    Now = function() return 10000 end,
    Plain = function(x) return x end,
    RegisterEvent = function() end,
    Fire = function() end,
    Session = {GetActiveSeconds=function() return 60 end},
    Items = {Info=function() return {quality=1} end, Icon=function() return 1 end},
    Pricing = {GetBestPrice=function() return 10,"vendor" end},
}
function GetInstanceInfo() return nil, "none",nil,nil,nil,nil,nil,0 end
function GetRealZoneText() return "Test" end
assert(loadfile("Ledger.lua"))("LootTracker",LL)
assert(loadfile("Report.lua"))("LootTracker",LL)
local L, R=LL.Ledger,LL.Report
local function item(section)
    assert(section and #section.entries>0)
    for _,entry in ipairs(section.entries) do
        if entry.itemKey=="fur" then return entry end
    end
    error("missing fur")
end
local function section(id, scope)
    for _,s in ipairs(R.Build(scope or "session").sections) do
        if s.npcID==id then return s end
    end
end
L.RecordKill(123,"Wolf",{})
L.RecordKill(123,"Wolf",{fur=2})
L.RecordItem(123,"fur","Fur",nil,2)
local corpse=item(section(123))
assert(corpse.npcID==123)
assert(corpse.dropSamples==2 and corpse.dropHits==1)
assert(corpse.quantityHits==1 and corpse.dropQuantity==2)
L.RecordContainerSample(-1200,"Trunk",{fur=3})
L.RecordItem(-1200,"fur","Fur",nil,3)
local container=item(section(-1200))
assert(container.npcID==-1200, "container tooltip must have a source ID")
assert(container.dropSamples==1 and container.dropHits==1)
assert(container.quantitySamples==1 and container.quantityHits==1)
assert(container.dropQuantity==3 and container.quantityMin==3 and container.quantityMax==3)
assert(item(section(-1200,"alltime")).dropSamples==1)
-- Fractional world-object IDs, skinning, fishing and disenchant are not
-- identifiable container/corpse samples even if they have loot entries.
for _,id in ipairs({-1234.5,-1234.25,-1234.75,-1,-2,-3}) do
    L.RecordItem(id,"fur","Fur",nil,1)
    local e=item(section(id))
    assert(e.npcID==nil, "unexpected drop stats for source "..id)
end
print("report drop stats regression tests passed")
