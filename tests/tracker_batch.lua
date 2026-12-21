local now=100
local attached={}
local notices=0
local bag={}
local stackCounts, attachedQuantity={},{}
function date() return "12:00:00" end
C_Container={GetContainerNumSlots=function(b) return b==0 and #bag or 0 end,GetContainerItemInfo=function(b,s) return {itemID=21228,hyperlink="trunk",stackCount=stackCounts[bag[s]] or 1} end}
ItemLocation={CreateFromBagAndSlot=function(_,b,s) return s end}
C_Item={GetItemGUID=function(s) return bag[s] end}
local LL={DB={settings={otherLootAlerts=true}},Clock=function() return now end,Now=function() return now end,Plain=function(x) return x end,PlainTable=function(x) return x end,RegisterEvent=function() end,Print=function() notices=notices+1 end,Items={ParseLink=function() return 21228,0 end,Key=function() return "21228:0" end},Guid={},Ledger={AttachGuid=function(id,key,guid,receipt,qty) attached[guid]=receipt; attachedQuantity[guid]=qty or 1 end}}
assert(loadfile("Tracker.lua"))("LootTracker",LL)
local T=LL.Tracker
local state=T._state
local baseline={old={key="21228:0",count=1}}
state.bagBefore=baseline
local a,b={},{}
for i=1,5 do a[i]={container={},entry={}}; b[i]=a[i] end
b[4]={container={},entry={}}
local function pending(receipt,id) return {key="21228:0",npcID=id or -1,before=baseline,receipt=receipt,expires=102} end
state.guidPending={pending(a),pending(b)}
bag={"old","new1"}
T.ResolvePendingGuids("partial")
assert(not next(attached) and #state.guidPending==2)
bag={"old","new1","new2"}
T.ResolvePendingGuids("complete")
assert(attached.new1==a and attached.new2==b and not attached.old and #state.guidPending==0)
attached={}; baseline={old={key="21228:0",count=1}}; state.bagBefore=baseline
state.guidPending={pending(a),pending(b,42)}
T.ResolvePendingGuids("mixed source")
assert(not next(attached) and #state.guidPending==2)
-- A uniquely identifiable increase to an existing stack is an exact receipt.
local stackBaseline={old={key="21228:0",count=2}}
state.bagBefore=stackBaseline
state.guidPending={{key="21228:0",npcID=42,before=stackBaseline,receipt=a,qty=3,expires=102}}
bag={"old"}; stackCounts.old=5
T.ResolvePendingGuids("stack increase")
assert(attached.old==a and attachedQuantity.old==3 and #state.guidPending==0)
attached={}; stackCounts={}; bag={"old","new1","new2"}; state.bagBefore=baseline
T.Trace("first receipt")
T.CaptureOtherLoot("Eel",1)
local saved=LL.DB.settings.otherLootIncident
assert(saved and saved:find("first receipt",1,true))
T.Trace("later receipt")
T.CaptureOtherLoot("Other",1)
assert(LL.DB.settings.otherLootIncident~=saved and LL.DB.settings.otherLootIncident:find('later receipt',1,true))
assert(notices==1)
now=now+61
T.CaptureOtherLoot("Later",1)
assert(notices==2)
-- Direct container baselines differ from the last loot-window baseline.
attached={}
local directBefore={old={key="21228:0",count=1}}
local use={before=directBefore}
state.usedItem=use
state.guidPending={{key="21228:0",npcID=-1001,before=directBefore,receipt=a,expires=now+2,directUse=use,windowBaseline=state.bagBefore}}
bag={"old","direct"}
T.ResolvePendingGuids("direct container")
assert(attached.direct==a and #state.guidPending==0)
state.guidPending={{key="21228:0",npcID=-1001,before=directBefore,receipt=a,expires=now+2,directUse=use,windowBaseline=state.bagBefore}}
state.usedItem={}
bag={"old","later"}
T.ResolvePendingGuids("different use")
assert(not attached.later and #state.guidPending==0)
state.usedItem=nil
print("tracker batch and incident regressions passed")

state.pendingItems={{itemKey="cloth",qty=4,npcID=10416,t=now}}
assert(T._popItem("cloth",now,1).npcID==10416)
assert(#state.pendingItems==1 and state.pendingItems[1].qty==3)
assert(T._popItem("cloth",now,3).npcID==10416 and #state.pendingItems==0)
assert(not T._popItem("cloth",now,1))

state.pendingItems={{itemKey="trunk",qty=1,npcID=-22228,t=now-32,containerGuid="Item-test"},{itemKey="ordinary",qty=1,npcID=42,t=now-32}}
assert(T._popItem("trunk",now,1).npcID==-22228)
assert(not T._popItem("ordinary",now,1))
state.pendingItems={{itemKey="expired",qty=1,npcID=-22228,t=now-91,containerGuid="Item-test"}}
assert(not T._popItem("expired",now,1))

-- Explicit roll awards never consume matching corpse-window entries.
GetRealZoneText=function() return "Test Dungeon" end
LL.DB.npcNames={}
state.pendingItems={{itemKey="cloth",qty=1,npcID=42,t=now}}
local id,how=T._attribute("cloth",true,now,"own",nil,1)
assert(id==-1000000000 and how=="roll zone" and #state.pendingItems==1)
assert(T._attribute("cloth",false,now,"own",nil,1)==42)


-- Reverse-order roll reconciliation: a physical receipt can precede
-- its explicit award, and must not remain under a corpse.
local transfers={}
LL.Items.ParseLink=function() return 21228,0,"Test Item","|Hitem:21228|h[Test Item]|h" end
LL.Items.Key=function() return "21228:0" end
LL.Ledger.IsFiltered=function() return false end
LL.Ledger.RecordItem=function(source,key,name,link,qty)
    local refs={{container={},entry={count=qty}}}
    transfers[#transfers+1]={source=source,refs=refs}
    return refs
end
LL.Ledger.MoveReceipt=function(refs,from,to,key,qty,other,guid)
    transfers[#transfers+1]={from=from,to=to,qty=qty,other=other}
    return true
end
LOOT_ITEM_SELF="You receive loot: %s."
LOOT_ROLL_YOU_WON="You won: %s."
T.CompilePatterns()
-- The vendor observer uses this exact direct-receipt parser, not normal
-- loot or roll messages. Verify both observed single and stack forms.
local kind,link,qty=T.ClassifyLootMessage("You receive item: |Hitem:21228|h[Test Item]|h")
assert(kind=="pendingOwn" and link=="|Hitem:21228|h[Test Item]|h" and qty==1)
kind,link,qty=T.ClassifyLootMessage("You receive item: |Hitem:21228|h[Test Item]|hx20")
assert(kind=="pendingOwn" and qty==20)
state.rollReceipts={}
state.pendingItems={{itemKey="21228:0",qty=1,npcID=42,t=now}}
T.OnChatLoot("You receive loot: |Hitem:21228|h[Test Item]|h.")
assert(transfers[1].source==42)
T.OnChatLoot("You won: |Hitem:21228|h[Test Item]|h.")
assert(#transfers==2 and transfers[2].from==42 and transfers[2].to==-1000000000)
assert(#state.pendingItems==0)
-- Roll first: physical receipt should be suppressed without touching queues.
transfers={}
state.rollReceipts={}
state.pendingItems={{itemKey="21228:0",qty=1,npcID=77,t=now}}
T.OnChatLoot("You won: |Hitem:21228|h[Test Item]|h.")
T.OnChatLoot("You receive loot: |Hitem:21228|h[Test Item]|h.")
assert(#transfers==1 and transfers[1].source==-1000000000)
assert(#state.pendingItems==1)
print("group roll ordering regressions passed")

-- AV Remove Insignia incident: one corpse, three stacks and money.
local corpse="Corpse-0-7592-30-8583127-0-2A29AAD0EF"
local counts={199,40,14,8}
local actions=0
LL.Guid.Parse=function(g) return g:match("^([^-]+)") end
LL.Guid.NpcID=function() return nil end
LL.Ledger.RecordAction=function(id,name)
    assert(id==-5 and name=="Player Corpses")
    actions=actions+1
end
LL.Ledger.SetName=function(id,name) assert(id==-5 and name=="Player Corpses") end
LL.Ledger.RecordKill=function() error("player corpse counted as NPC kill") end
GetNumLootItems=function() return 4 end
GetLootSlotType=function(slot) return slot==1 and 2 or 1 end
GetLootSlotInfo=function(slot) return nil,"Test loot",counts[slot],nil,1 end
GetLootSlotLink=function(slot) return "test" end
GetLootSourceInfo=function(slot) return corpse,counts[slot] end
state.pendingItems={}
state.pendingCoin={}
state.guidPending={}
state.snapshot=nil
T.OnLootReady()
assert(actions==1)
for i=1,4 do
    assert(state.snapshot.slots[i].npcID==-5)
    T.OnSlotCleared(i)
end
assert(#state.pendingItems==3 and #state.pendingCoin==1)
assert(state.pendingCoin[1].npcID==-5 and state.pendingCoin[1].copper==199)
-- The slot fixture uses one item ID for all three stacks.
for i,p in ipairs(state.pendingItems) do assert(p.npcID==-5 and p.qty==counts[i+1]) end
T.OnLootClosed()
print("player corpse attribution regression passed")

-- Replay the physical receipts after the four slot-clear events.
-- This verifies the actual ledger writes, not just pending queue contents.
local recordedItems, recordedCoins={},{}
LL.Ledger.RecordItem=function(source,key,name,link,qty)
    recordedItems[#recordedItems+1]={source=source,key=key,qty=qty}
    return {{container={},entry={count=qty}}}
end
LL.Ledger.RecordCoin=function(source,copper)
    recordedCoins[#recordedCoins+1]={source=source,copper=copper}
end
LL.Items.ParseLink=function(link)
    local id=tonumber(type(link)=="string" and link:match("item:(%d+)"))
    if id then return id,0,"Test Item",link end
end
LL.Items.Key=function(id,suffix) return tostring(id)..":"..tostring(suffix) end
LOOT_ITEM_SELF_MULTIPLE="You receive loot: %s x%d."
YOU_LOOT_MONEY="You loot %s"
SILVER_AMOUNT="%d Silver"
COPPER_AMOUNT="%d Copper"
T.CompilePatterns()
for i,qty in ipairs({40,14,8}) do
    T.OnChatLoot("You receive loot: |Hitem:21228|h[Test Item]|h x"..qty..".")
end
T.OnChatMoney("You loot 1 Silver 99 Copper")
assert(#recordedItems==3)
for i,entry in ipairs(recordedItems) do
    assert(entry.source==-5 and entry.qty==counts[i+1])
    assert(entry.key=="21228:0")
end
assert(#recordedCoins==1 and recordedCoins[1].source==-5 and recordedCoins[1].copper==199)
assert(#state.pendingItems==0 and #state.pendingCoin==0)
assert(actions==1)
-- Reopening the same corpse must not count another action.
T.OnLootReady()
assert(actions==1)
T.OnLootClosed()
print("player corpse receipt attribution regression passed")

-- Disenchant source identity is derived from the exact loot-source item GUID.
local deGuid="Item-test-disenchant"
local deID=-12345-0.125
state.usedItem=nil
state.rollReceipts={}
state.usedItems={[deGuid]={id=12345,name="Test Gloves",guid=deGuid,t=now,disenchant=true}}
state.pendingItems={}
state.pendingCoin={}
state.snapshot=nil
LL.Guid.Parse=function(g) return g:match("^([^-]+)") end
LL.Ledger.RecordAction=function(id,name) assert(id==deID and name=="Test Gloves"); actions=actions+1 end
LL.Ledger.Consume=function(guid) assert(guid==deGuid); return true end
GetNumLootItems=function() return 1 end
GetLootSlotType=function() return 1 end
GetLootSlotInfo=function() return nil,"Dust",2,nil,1 end
GetLootSlotLink=function() return "|Hitem:21228|h[Test Item]|h" end
GetLootSourceInfo=function() return deGuid,2 end
local beforeActions=actions
T.OnLootReady()
assert(state.snapshot.slots[1].npcID==deID)
assert(LL.DB.npcNames[deID]=="Test Gloves")
T.OnSlotCleared(1)
T.OnLootClosed()
T.OnChatLoot("You receive loot: |Hitem:21228|h[Test Item]|h x2.")
assert(recordedItems[#recordedItems].source==deID and recordedItems[#recordedItems].qty==2)
assert(actions==beforeActions+1)
local samples=LL.DB.disenchantSamples
assert(#samples==1 and samples[1].itemID==12345 and samples[1].status=="unknown"
    and samples[1].materials["21228:0"]==2 and samples[1].time==now)
print("disenchant input attribution and sampling regression passed")
