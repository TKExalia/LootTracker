local now=100
local attached={}
local notices=0
local bag={}
function date() return "12:00:00" end
C_Container={GetContainerNumSlots=function(b) return b==0 and #bag or 0 end,GetContainerItemInfo=function(b,s) return {itemID=21228,hyperlink="trunk",stackCount=1} end}
ItemLocation={CreateFromBagAndSlot=function(_,b,s) return s end}
C_Item={GetItemGUID=function(s) return bag[s] end}
local LL={DB={settings={otherLootAlerts=true}},Clock=function() return now end,Plain=function(x) return x end,PlainTable=function(x) return x end,RegisterEvent=function() end,Print=function() notices=notices+1 end,Items={ParseLink=function() return 21228,0 end,Key=function() return "21228:0" end},Guid={},Ledger={AttachGuid=function(id,key,guid,receipt) attached[guid]=receipt end}}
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
