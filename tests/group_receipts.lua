-- End-to-end reproduction of the 14:43:24 group loot incident.
local now, events, slots, targets = 10000, {}, {}, {}
local zone = "Test Dungeon"
local unpack = table.unpack or unpack
function date() return "14:43:24" end
function strsplit(sep, str)
    local out={}
    for part in str:gmatch("[^"..sep.."]+") do out[#out+1]=part end
    return unpack(out)
end
function GetInstanceInfo() return zone,"party",nil,nil,nil,nil,nil,2998 end
function GetRealZoneText() return zone end
function GetNumLootItems() return #slots end
function GetLootSlotType() return 1 end
function GetLootSlotInfo(i) return nil,slots[i].name,slots[i].qty,nil,1 end
function GetLootSlotLink(i) return slots[i].link end
function GetLootSourceInfo(i) return slots[i].guid,slots[i].qty end
function IsInGroup() return true end
function IsInRaid() return false end
function UnitName(unit) if unit=="party1" then return "Party Member" end end
function UnitGUID(unit) return targets[unit] end
function UnitIsDead(unit) return targets[unit]~=nil end
C_Spell={GetSpellName=function(id) if id==8618 then return "Skinning" end end}
LOOT_ITEM_SELF="You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE="You receive loot: %sx%d."
LOOT_ITEM="%s receives loot: %s."
LOOT_ITEM_MULTIPLE="%s receives loot: %sx%d."
LOOT_ROLL_YOU_WON="You won: %s."
LOOT_ROLL_WON="%s won by %s."
local alerts=0
local LL={
    DB={mobs={},unattributed={coin=0,items={},unclaimed={}},npcNames={},filters={},settings={collapsed={},otherLootAlerts=true}},
    CharDB={history={}},
    Now=function() return now end,Clock=function() return now end,
    Plain=function(x) return x end,PlainTable=function(x) return x end,
    RegisterEvent=function(e,fn) events[e]=events[e] or {}; table.insert(events[e],fn) end,
    Fire=function() end,On=function() end,Print=function() alerts=alerts+1 end,
    Items={
        ParseLink=function(text)
            if type(text)~="string" then return end
            local link,id,name=text:match("(|Hitem:(%d+)|h%[(.-)%]|h)")
            if id then return tonumber(id),0,name,link end
        end,
        Key=function(id,suffix) return id..":"..suffix end,
        Info=function() return {quality=1} end,Icon=function() return 1 end,
    },
    Pricing={GetBestPrice=function() return 100,"vendor" end},
}
local function load(name) assert(loadfile(name..".lua"))("LootTracker",LL) end
load("Guid");load("Session");load("Ledger");load("Report");load("Tracker")
local L,S,T,R=LL.Ledger,LL.Session,LL.Tracker,LL.Report
S.Start()
local state=T._state
local function fire(event,...)
    for _,fn in ipairs(events[event] or {}) do fn(event,...) end
end
local function creature(id,suffix) return "Creature-0-47070-2998-3176509-"..id.."-"..suffix end
local function item(id,name,qty,guid)
    return {link="|Hitem:"..id.."|h["..name.."]|h",name=name,qty=qty,guid=guid}
end
local function tooth(guid,qty) return item(1697,"Keen Raptor Tooth",qty or 1,guid) end
local function window(items, tentative)
    slots=items
    fire("LOOT_READY");fire("LOOT_OPENED")
    if not tentative then
        for i=#items,1,-1 do fire("LOOT_SLOT_CLEARED",i);fire("LOOT_SLOT_CLEARED",i) end
    end
    fire("LOOT_CLOSED");fire("LOOT_CLOSED")
end
local function own(s) fire("CHAT_MSG_LOOT","You receive loot: "..s.link..(s.qty>1 and "x"..s.qty or "")..".") end
local function other(s) fire("CHAT_MSG_LOOT","Party Member receives loot: "..s.link..(s.qty>1 and "x"..s.qty or "")..".") end
local function record(id) return L.Snapshot("session").mobs[id] end
local key="1697:0"

-- The actual two-slot/duplicate-clear ordering: other player's tooth
-- receipt arrives before our own. No independent group target evidence.
local g=creature(260801,"97B70A4FBE")
local t=tooth(g)
local sword=item(3192,"Long Bastard Sword",1,g)
window({sword,t})
assert(#state.pendingItems==2)
other(t)
assert(#state.pendingItems==2 and state.pendingItems[1].competingAt==now)
fire("ITEM_PUSH",32,133725)
own(t);own(sword)
assert(record(260801).items[key].count==1 and record(260801).items["3192:0"].count==1)
assert(L.Snapshot("session").unattributed.unclaimed[key].count==1)
assert(not L.Snapshot("session").unattributed.items[key])
assert(#state.pendingItems==0 and alerts==0 and not LL.DB.settings.otherLootIncident)
assert(record(260801).kills==1 and R.Build("session").totals.total==200)
assert(not next(L.FarmingMobs("accountLifetime"))) -- never pollute verified solo samples
for _,scope in ipairs({"hour","zone","accountLifetime","characterLifetime"}) do
    assert(L.Snapshot(scope).mobs[260801].items[key].count==1)
end

-- A distinct readable party-member target is independent evidence, not a
-- reason to spend the player's pending item or shorten its normal TTL.
now=now+10
local a=tooth(creature(260800,"LOCAL"))
targets.party1target=creature(260802,"OTHER")
window({a})
other(a)
assert(record(260802).unclaimed[key].count==1 and not state.pendingItems[1].competingAt)
now=now+3;own(a)
assert(record(260800).items[key].count==1)
targets.party1target=nil

-- If the member targets the same exact corpse, preserve their unclaimed
-- source but reserve the local slot briefly for delayed own loot.
now=now+10
local shared=tooth(creature(260800,"SHARED"),3)
targets.party1target=shared.guid
window({shared});other(tooth(shared.guid))
assert(record(260800).unclaimed[key].count==1 and #state.pendingItems==1)
now=now+0.5;own(shared)
assert(record(260800).items[key].count==4 and #state.pendingItems==0)
targets.party1target=nil

-- No self receipt for a potentially shared slot: do not leave it
-- eligible indefinitely, or extend the grace with repeated other loot.
now=now+10
local old=tooth(creature(260801,"OLD"))
window({old});other(old)
now=now+1;other(old)
now=now+1.1
assert(not T._popItem(key,now,1))

-- A new positively cleared slot is stronger than the contested old one,
-- even when both receipts are still inside the short grace interval.
now=now+10
window({tooth(creature(260801,"OLDER"))})
other(old)
now=now+0.1
local fresh=tooth(creature(260802,"FRESH"))
window({fresh})
own(fresh)
assert(record(260802).items[key].count==1)
now=now+3
assert(not T._popItem(key,now,1))

-- Tentative local slots (client closed without clear) are reserved too.
now=now+10
local tentative=tooth(creature(260800,"TENTATIVE"))
window({tentative},true);other(tentative);own(tentative)
assert(record(260800).items[key].count==5)

-- 16:52:19: Heavy Leather arrives before the skinning slot clears.
now=now+10
local heavy=item(4234,"Heavy Leather",1,creature(686,"944C24DCBA"))
slots={heavy}
fire("UNIT_SPELLCAST_SUCCEEDED","player","skin",8618)
fire("LOOT_READY")
fire("UNIT_SPELLCAST_START","player","heal",959)
fire("ITEM_PUSH",35,134256)
own(heavy)
assert(record(-686.25).items["4234:0"].count==1)
fire("LOOT_SLOT_CLEARED",1)
fire("LOOT_CLOSED")
assert(#state.pendingItems==0)

-- Other players' identical receipts cannot steal personal skinning.
now=now+10
local leather=item(2319,"Medium Leather",1,creature(260800,"SKIN"))
fire("UNIT_SPELLCAST_SUCCEEDED","player","cast",8618)
window({leather})
other(leather)
assert(#state.pendingItems==1 and not state.pendingItems[1].competingAt)
now=now+3;own(leather)
assert(record(-260800.25).items["2319:0"].count==1 and record(-260800.25).actions==1)

-- Explicit roll awards are still attributed to the group zone and
-- duplicate physical award receipts never spend the local queue.
now=now+10
local roll=tooth(creature(260800,"ROLL"))
window({roll})
fire("CHAT_MSG_LOOT",roll.link.." won by Party Member.")
other(roll)
assert(#state.pendingItems==1 and not state.pendingItems[1].competingAt)
local rz=LL.DB.rollZones[zone]
assert(record(rz).unclaimed[key].count==1)
own(roll)
assert(record(260800).items[key].count==6)
assert(not L.Snapshot("session").unattributed.items[key] and alerts==0)
print("group receipt reservation, exact incident, source isolation, contested expiry, skinning and roll regressions passed")
