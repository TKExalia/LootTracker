-- Run from repository root: lua tests/report_grouping.lua
local settings={collapsed={},sortMode="value"}
local snapshot={mobs={},unattributed={coin=0,items={},unclaimed={}}}
local LL={DB={settings=settings},Items={Info=function() return {quality=1} end,Icon=function() return 1 end},
 Pricing={GetBestPrice=function() return 10,"vendor" end},
 Ledger={Snapshot=function() return snapshot end,IsFiltered=function() return false end,
 ScopeSeconds=function() return 120 end,Totals=function(_, snap)
 local t={kills=0,coin=snap.unattributed.coin,itemCount=0}
 for _,rec in pairs(snap.mobs) do
  t.kills=t.kills+rec.kills; t.coin=t.coin+rec.coin
  for _,item in pairs(rec.items) do t.itemCount=t.itemCount+item.count end
 end
 return t
 end}}
local function record(id)
 snapshot.mobs[id]={name=tostring(id),kills=2,actions=3,coin=6,
 items={x={count=4,consumed=1}},unclaimed={x={count=2}}}
end
for _,id in ipairs({1,2,-10.25,-11.25,-10.75,-11.75,-10.5,-11.5,-1001,-1002,-1,-2}) do record(id) end
assert(loadfile("Report.lua"))("LootTracker",LL)
local R=LL.Report
local original=R.Build("alltime",nil,true)
assert(#original.sections==12)
for _,opt in ipairs(R.GroupOptions) do settings["group_"..opt[1]]=true end
local grouped=R.Build("alltime",nil,true)
assert(#grouped.sections==7)
assert(grouped.totals.total==original.totals.total)
assert(grouped.totals.itemValue==original.totals.itemValue)
for _,sec in ipairs(grouped.sections) do
 if sec.group and sec.group~="disenchant" then
  assert(sec.coin==12 and sec.itemValue==60 and sec.value==72)
  local own,other,coin
  for _,e in ipairs(sec.entries) do
   if e.kind=="coin" then coin=e elseif e.unclaimed then other=e else own=e end
  end
  assert(own.count==8 and own.consumed==2 and own.value==60 and own.npcID==nil)
  assert(other.count==4 and other.value==0)
  assert(coin.value==12)
 end
end
assert(snapshot.mobs[1].items.x.count==4)
assert(#R.Build("alltime",nil,false).sections==12)
settings.group_corpse=false
assert(#R.Build("alltime",nil,true).sections==8)
-- Archived reports must use their own duration, not the live scope clock.
local archived={snapshot=snapshot,activeSeconds=3600}
local historical=R.Build("zone",archived,true)
assert(historical.totals.activeSeconds==3600)
assert(historical.totals.goldPerHour==historical.totals.total)
assert(historical.totals.killsPerHour==historical.totals.kills)
assert(R.Build("zone",nil,true).totals.activeSeconds==120)
assert(R.Build("alltime",nil,true).totals.goldPerHour==nil)
record(-1000000000)
record(-1000000001)
snapshot.mobs[-1000000000].name="Dungeon A (Group Loot)"
snapshot.mobs[-1000000001].name="Dungeon B"
settings.group_roll=false
local separate=R.Build("alltime",nil,true)
settings.group_roll=true
local combined=R.Build("alltime",nil,true)
assert(#combined.sections==#separate.sections-1)
assert(combined.totals.total==separate.totals.total)
local found
for _,sec in ipairs(combined.sections) do
 if sec.group=="roll" then
  found=true
  assert(sec.name=="Group Loot" and sec.value==72 and sec.actions==nil)
 end
end
assert(found)
print("report grouping and archived duration regression tests passed")

-- Metadata lookups are shared across sources and own/unclaimed entries, but not across reports.
local infoCalls, iconCalls = 0, 0
LL.Items.Info=function() infoCalls=infoCalls+1; return {quality=2} end
LL.Items.Icon=function() iconCalls=iconCalls+1; return 42 end
R.Build("alltime",nil,false)
assert(infoCalls==1 and iconCalls==1)
R.Build("alltime",nil,false)
assert(infoCalls==2 and iconCalls==2)

-- Search uses literal, case-insensitive source names and bypasses grouping.
snapshot.mobs[1].name="Putrid Gargoyle"
snapshot.mobs[2].name="Stone Gargoyle"
settings.group_corpse=true
local filtered=R.Build("alltime",nil,true,"  GARGOYLE  ")
assert(#filtered.sections==2 and filtered.sections[1].npcID and filtered.sections[2].npcID)
assert(filtered.totals.itemValue==60 and filtered.totals.coin==12 and filtered.totals.kills==4 and filtered.totals.itemCount==8)
assert(#R.Build("alltime",nil,true,"[missing]").sections==0)
assert(#R.Build("alltime",nil,true," ").sections==#R.Build("alltime",nil,true).sections)
assert(snapshot.mobs[1].items.x.count==4)

local avg, unit, count = R.SourceAverage({npcID=1},snapshot)
assert(avg==18 and unit=="kill" and count==2)
avg,unit,count=R.SourceAverage({group="corpse"},snapshot)
assert(avg==18 and unit=="kill" and count==4)
avg,unit,count=R.SourceAverage({npcID=-1},snapshot)
assert(avg==12 and unit=="catch" and count==3)
assert(R.SourceAverage({isOther=true},snapshot)==nil)
assert(R.SourceAverage({group="roll"},snapshot)==nil)
local old=LL.Pricing.GetBestPrice
LL.Pricing.GetBestPrice=function() return nil end
local _,_,_,partial=R.SourceAverage({npcID=1},snapshot)
assert(partial)
LL.Pricing.GetBestPrice=old

assert(R.CoinIcon(99):find("INV_Misc_Coin_06",1,true))
assert(R.CoinIcon(100):find("INV_Misc_Coin_04",1,true))
assert(R.CoinIcon(9999):find("INV_Misc_Coin_04",1,true))
assert(R.CoinIcon(10000):find("INV_Misc_Coin_02",1,true))

-- Search matches the actual displayed group-loot source name.
local gl = R.Build("alltime",nil,true,"GL - Dungeon A")
assert(#gl.sections==1 and gl.sections[1].npcID==-1000000000)

-- Cached names resolve unnamed live and historical records without mutating snapshots.
snapshot.mobs[1].name=nil
LL.DB.npcNames={[1]="Recovered Gargoyle"}
local recovered=R.Build("zone",archived,true,"Recovered Gargoyle")
assert(#recovered.sections==1 and recovered.sections[1].name=="Recovered Gargoyle" and not recovered.sections[1].unnamed)
assert(snapshot.mobs[1].name==nil)

-- Visibility filters report totals without changing the stored snapshot.
local before = R.Build("zone",archived,true)
settings.show_corpse=false
local hidden=R.Build("zone",archived,true)
assert(hidden.totals.total==before.totals.total-72)
assert(hidden.totals.kills==before.totals.kills-4)
assert(hidden.totals.itemCount==before.totals.itemCount-8)
assert(hidden.totals.activeSeconds==3600)
assert(hidden.totals.goldPerHour==hidden.totals.total)
assert(#R.Build("zone",archived,true,"Gargoyle").sections==0)
assert(snapshot.mobs[1].items.x.count==4)
settings.show_corpse=true
assert(R.Build("zone",archived,true).totals.total==before.totals.total)
snapshot.unattributed.coin=123
settings.show_other=false
assert(R.Build("zone",archived,true).totals.total==before.totals.total)
assert(snapshot.unattributed.coin==123)
settings.show_other=true
assert(R.Build("zone",archived,true).totals.total==before.totals.total+123)
for _,opt in ipairs(R.CategoryOptions) do settings["show_"..opt[1]]=false end
local empty=R.Build("zone",archived,true)
assert(#empty.sections==0 and empty.totals.total==0 and empty.totals.itemCount==0)
assert(empty.totals.activeSeconds==3600)
print("category visibility regression tests passed")

-- Scrolls retain original source IDs and separate from ordinary containers.
for _,opt in ipairs(R.CategoryOptions) do settings["show_"..opt[1]]=true end
record(-212780); record(-212785)
snapshot.mobs[-212780].name="Scroll: KWYJIBO"
snapshot.mobs[-212785].name="Scroll: CWAL"
settings.group_scroll=true
local scrollReport=R.Build("zone",archived,true)
local scroll, container
for _,sec in ipairs(scrollReport.sections) do
 if sec.group=="scroll" then scroll=sec elseif sec.group=="container" then container=sec end
end
assert(scroll and scroll.actions==6 and scroll.value==72)
assert(container and container.actions==6 and container.value==72)
local avg,label,n=R.SourceAverage({group="scroll"},snapshot)
assert(avg==12 and label=="comprehension" and n==6)
settings.show_scroll=false
assert(R.Build("zone",archived,true).totals.total==scrollReport.totals.total-72)
assert(snapshot.mobs[-212780].items.x.count==4)

-- Legacy and item-specific disenchant records combine without changing totals.
settings.show_scroll=true
record(-12345.125)
snapshot.mobs[-12345.125].name="Test Gloves"
settings.group_disenchant=false
local separateDE=R.Build("alltime",nil,true)
settings.group_disenchant=true
local combinedDE=R.Build("alltime",nil,true)
assert(#combinedDE.sections==#separateDE.sections-1)
assert(combinedDE.totals.total==separateDE.totals.total)
local avg,label,n=R.SourceAverage({group="disenchant"},snapshot)
assert(avg==12 and label=="disenchant" and n==6)
