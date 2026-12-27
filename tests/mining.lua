-- Real Tracker events, Ledger and Report; replay the player's Copper Vein trace.
local now, events, slots = 10000, {}, {}
local zone, tip, tooltipGuid = "Test Zone", "Copper Vein", nil
local unpack = table.unpack or unpack
function date() return "12:59:18" end
function strsplit(sep, str)
    local out = {}
    for part in str:gmatch("[^" .. sep .. "]+") do out[#out+1] = part end
    return unpack(out)
end
function GetInstanceInfo() return zone,"none",nil,nil,nil,nil,nil,2991 end
function GetRealZoneText() return zone end
function GetNumLootItems() return #slots end
function GetLootSlotType() return 1 end
function GetLootSlotInfo(i) return nil, slots[i].name, slots[i].qty, nil, 1 end
function GetLootSlotLink(i) return slots[i].link end
function GetLootSourceInfo(i) return unpack(slots[i].sources) end
GameTooltip = {GetTooltipData=function() return {type=4,guid=tooltipGuid} end}
GameTooltipTextLeft1 = {GetText=function() return tip end}
local hooks, lines = {}, {}
function GameTooltip:HookScript(event, callback) hooks[event]=callback end
function GameTooltip:AddDoubleLine(label, amount) lines[#lines+1]={label,amount} end
C_Spell = {GetSpellName=function(id) return ({[2575]="Mining",[2580]="Find Minerals",[100]="Charge",[2366]="Herbalism"})[id] end}
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
local LL = {
    DB={mobs={},unattributed={coin=0,items={},unclaimed={}},npcNames={},filters={},settings={collapsed={},otherLootAlerts=false}},
    CharDB={history={}},
    Now=function() return now end,Clock=function() return now end,
    Plain=function(x) return x end,PlainTable=function(x) return x end,
    RegisterEvent=function(e,fn) events[e]=events[e] or {}; table.insert(events[e],fn) end,
    Fire=function() end, On=function() end, Print=function() end,
    Items={
        ParseLink=function(text)
            if type(text)~="string" then return end
            local link,id,name=text:match("(|Hitem:(%d+)|h%[(.-)%]|h)")
            if id then return tonumber(id),0,name,link end
        end,
        Key=function(id,suffix) return id..":"..suffix end,
        Info=function() return {quality=1} end,Icon=function() return 1 end,
    },
    Pricing={GetBestPrice=function(key) return key=="2770:0" and 100 or 20,"AH" end},
}
local function load(name) assert(loadfile(name..".lua"))("LootTracker",LL) end
load("Guid"); load("Session"); load("Ledger"); load("Report"); load("Tracker")
local L,S,R=LL.Ledger,LL.Session,LL.Report
S.Start()
local function fire(event,...)
    for _,fn in ipairs(events[event] or {}) do fn(event,...) end
end
local function guid(id,suffix) return "GameObject-0-15743-2991-14528900-"..id.."-"..suffix end
local vein=guid(1731,"B882E50301")
local mine=-1731-0.375
local function item(id,name,qty,source,other)
    local s={source,qty}
    if other then s={source,1,other,qty-1} end
    return {link="|Hitem:"..id.."|h["..name.."]|h",name=name,qty=qty,sources=s}
end
local function ore(source,qty) return item(2770,"Copper Ore",qty or 1,source) end
local function cast(spell,unit,failed)
    unit=unit or "player"
    fire("UNIT_SPELLCAST_START",unit,"cast-"..now,spell)
    local c="cast-"..now
    now=now+3
    fire(failed and "UNIT_SPELLCAST_FAILED" or "UNIT_SPELLCAST_SUCCEEDED",unit,c,spell)
end
local function window(items,expected)
    slots=items
    fire("LOOT_READY")
    fire("LOOT_OPENED") -- duplicate ready delivery
    local snap=LL.Tracker._state.snapshot
    for i,slot in ipairs(snap.slots) do
        assert(slot.npcID==expected,"incorrect source "..tostring(slot.npcID).." vs "..tostring(expected))
        fire("LOOT_SLOT_CLEARED",i)
        fire("LOOT_SLOT_CLEARED",i) -- duplicate clears
    end
    fire("LOOT_CLOSED")
    fire("LOOT_CLOSED")
    for _,s in ipairs(items) do
        fire("CHAT_MSG_LOOT", "You receive loot: "..s.link..(s.qty>1 and "x"..s.qty or "")..".")
    end
end
local function rec(scope,id) return L.Snapshot(scope).mobs[id or mine] end
cast(2575)
local first=now
window({ore(vein),item(2835,"Rough Stone",2,vein)},mine)
assert(LL.DB.miningObjectIDs[1731] and rec("session").name=="Copper Vein")
cast(2575)
local second=now
window({ore(vein)},mine)
for _,scope in ipairs({"session","zone","hour","characterLifetime","accountLifetime"}) do
    local r=rec(scope)
    assert(r.nodeCount==1 and r.nodeGuids[vein])
    assert(r.items["2770:0"].count==2 and r.items["2835:0"].count==2)
    assert(not rec(scope,-1731.5))
end
local function section(report,id)
    for _,s in ipairs(report.sections) do if s.npcID==id or s.group==id then return s end end
end
local report=R.Build("session",nil,true)
local row=section(report,mine)
assert(row.category=="mining" and row.nodeCount==1 and row.value==240 and L.CounterText(row)=="1 node")
local avg,label,n=R.SourceAverage(row,L.Snapshot("session"))
assert(avg==240 and label=="node" and n==1 and report.totals.total==240 and report.totals.kills==0)
local timed=R.Build("session",{snapshot=L.Snapshot("session"),activeSeconds=3600},true)
assert(section(timed,mine).goldPerHour==240 and timed.totals.goldPerHour==240)
-- The first tap expires but the second tap keeps the unique node in Last Hour.
now=first+3601
assert(now-second<3600 and rec("hour").nodeCount==1 and rec("hour").items["2770:0"].count==1 and not rec("hour").items["2835:0"])
now=second+3601
assert(not rec("hour") and rec("session").nodeCount==1)
-- Known type, no new cast: reopen and loot the same GUID; then a different spawn.
window({ore(vein)},mine)
window({ore(guid(1731,"NEW"))},mine)
assert(rec("session").nodeCount==2 and rec("session").items["2770:0"].count==4)
-- Second node type, and pre-existing generic loot remains independent.
tip="Tin Vein"
local tin=guid(1732,"TIN")
window({ore(tin)},-1732.5) -- no verified Mining cast yet
cast(2575)
window({ore(tin)},-1732.375)
assert(rec("session",-1732.5).items["2770:0"].count==1)
assert(rec("session",-1732.375).nodeCount==1)
LL.DB.settings.group_mining=true
report=R.Build("session",nil,true)
row=section(report,"mining")
assert(row.nodeCount==3 and row.value==540 and report.totals.total==640)
avg,label,n=R.SourceAverage(row,L.Snapshot("session"))
assert(avg==180 and label=="node" and n==3)
LL.DB.settings.show_mining=false
assert(not section(R.Build("session",nil,true),"mining") and R.Build("session").totals.total==100)
LL.DB.settings.show_mining=true
assert(section(R.Build("session",nil,true,"Copper Vein"),mine))
-- Archive and re-merge the same physical node: union node identities,
-- retain all collected quantities, and do not duplicate lifetime totals.
local entry=S.Restart("Mining test")
window({ore(vein)},mine)
assert(rec("session").nodeCount==1)
assert(S.MergeActive({[entry]=true}))
assert(rec("session").nodeCount==2 and rec("session").items["2770:0"].count==5)
assert(rec("accountLifetime").nodeCount==2 and rec("accountLifetime").items["2770:0"].count==5)
local archived=R.Build("session",entry,true)
assert(section(archived,"mining").nodeCount==3 and entry.snapshot.mobs[mine].nodeCount==2)
assert(not S.MergeActive({[entry]=true}))
-- Zone re-entry also unions node identity across fragments.
zone="Transit"; fire("ZONE_CHANGED_NEW_AREA")
zone="Test Zone"; fire("ZONE_CHANGED_NEW_AREA")
window({ore(vein)},mine)
assert(rec("zone").nodeCount==2)
L.ResetScope("zone")
assert(not rec("zone"))
window({ore(vein)},mine)
assert(rec("zone").nodeCount==1 and rec("session").nodeCount==2)
L.ResetScope("hour")
assert(not rec("hour"))
window({ore(vein)},mine)
assert(rec("hour").nodeCount==1 and rec("session").nodeCount==2)
-- Failed, expired, wrong-player and non-mining casts must never learn types.
tip="Unknown object"
local function unlearned(id)
    assert(not LL.DB.miningObjectIDs[id])
end
cast(2575,"player",true); window({ore(guid(1800,"A"))},-1800.5); unlearned(1800)
cast(2575); now=now+3; window({ore(guid(1801,"B"))},-1801.5); unlearned(1801)
cast(2575,"party1"); window({ore(guid(1802,"C"))},-1802.5); unlearned(1802)
cast(2580); window({ore(guid(1803,"D"))},-1803.5); unlearned(1803)
cast(2366,"player",true); window({ore(guid(1804,"E"))},-1804.5); unlearned(1804)
cast(2575); cast(100); window({ore(guid(1805,"F"))},-1805.5); unlearned(1805)
-- Mixed same-type spawn IDs and multiple-source slots cannot prove a type.
cast(2575); window({ore(guid(1806,"G")),ore(guid(1806,"H"))},-1806.5); unlearned(1806)
cast(2575); window({item(2770,"Copper Ore",2,guid(1807,"I"),guid(1807,"J"))},-1807.5); unlearned(1807)
tooltipGuid=guid(1808,"K"); cast(2575); window({ore(guid(1808,"L"))},-1808.5); unlearned(1808)
print("mining trace, exact unique nodes, hour expiry, grouping, archives, resets and ambiguous-event regressions passed")

-- Three Peacebloom visits. The cast-start title survives an unrelated or
-- absent tooltip at LOOT_READY. Receipt quantities differ from source counts.
tooltipGuid=nil
tip="Silverleaf"
cast(2366)
tip=nil
local leaf=item(765,"Silverleaf",3,guid(1617,"LEAF"))
leaf.sources[2]=2
window({leaf},-1617.625)
assert(rec("session",-1617.625).items["765:0"].count==3)
local herb=-1618.625
for i,qty in ipairs({2,6,4}) do
    tip="Peacebloom"
    cast(2366)
    tip=i==1 and "Kul Tiras Sailor" or nil
    local plant=item(2447,"Peacebloom",qty,guid(1618,"PLANT"..i))
    plant.sources[2]=i==2 and 3 or 1
    window({plant},herb)
end
assert(LL.DB.herbalismObjectIDs[1618] and not LL.DB.miningObjectIDs[1618])
for _,scope in ipairs({"session","zone","hour","characterLifetime","accountLifetime"}) do
    local r=rec(scope,herb)
    assert(r.name=="Peacebloom" and r.nodeCount==3 and r.items["2447:0"].count==12)
end
row=section(R.Build("session",nil,true),herb)
assert(row.category=="herbalism" and row.nodeCount==3 and R.SourceAverage(row,L.Snapshot("session"))==80)
LL.DB.settings.group_herbalism=true
assert(section(R.Build("session",nil,true),"herbalism").nodeCount==4)
LL.DB.settings.show_herbalism=false
assert(not section(R.Build("session",nil,true),"herbalism"))
LL.DB.settings.show_herbalism=true
LL.FormatMoney=tostring
load("UI_UnitTooltip")
local function hover(title,source)
    hooks.OnTooltipCleared()
    tip,tooltipGuid=title,source
    hooks.OnUpdate(GameTooltip)
    hooks.OnUpdate(GameTooltip)
end
hover("Peacebloom")
assert(#lines==1 and lines[1][1]=="Avg. per node (3)" and lines[1][2]=="80")
hover("Copper Vein")
assert(#lines==2)
hover("Peacebloom",guid(9999,"OTHER"))
assert(#lines==2)
LL.DB.herbalismObjectIDs[9999]=true
LL.DB.npcNames[-9999.625]="Peacebloom"
hover("Peacebloom")
assert(#lines==2)
hover("Peacebloom",guid(1618,"NEXT"))
assert(#lines==3)
LL.DB.settings.mobLootTooltip=false
hover("Copper Vein")
assert(#lines==3)
print("Herbalism receipt replay, grouping and world node tooltip checks passed")
