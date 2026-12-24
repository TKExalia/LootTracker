-- Build the real observed ledger, then export raw account-wide samples.
local LL={
    DB={mobs={},unattributed={coin=0,items={},unclaimed={}},settings={},filters={},
        npcClassifications={[101]="elite"},disenchantSamples={}},
    CharDB={session={mobs={},unattributed={coin=0,items={},unclaimed={}}}},
    Now=function() return 10000 end,Plain=function(x) return x end,
    RegisterEvent=function() end,On=function() end,Fire=function() end,
    Pricing={GetBestPrice=function() error("export must not price an item") end},
}
assert(loadfile("Ledger.lua"))("LootTracker",LL)
assert(loadfile("SampleExport.lua"))("LootTracker",LL)
local L,E=LL.Ledger,LL.SampleExport
local function sample(id,name,qty,coin)
    local observed,slots={},{}
    if qty>0 then
        observed["2770:0"]=qty
        slots[1]={itemKey="2770:0",name="Copper Ore",qty=qty,link="PRIVATE LINK"}
    end
    L.RecordSoloSample(id,name,observed,coin,slots)
end
for i=1,100 do sample(101,'Mob "A"\\\n',i<=50 and 2 or 0,i==1 and 200 or 0) end
for i=1,99 do sample(102,"Below threshold",1,0) end
for i=1,100 do sample(103,"Invalid denominators",1,0) end
LL.DB.soloFarming.mobs[103].coinSamples=99
for i=1,100 do sample(104,"Empty",0,0) end
-- This source is not from the solo dataset and must not appear.
LL.DB.mobs[999]={kills=1000,name="Group only",items={["1:0"]={count=1000}},coin=1000}
-- Export gross observed quantities even if the personal inventory was consumed.
LL.DB.mobs[101]={kills=100,items={["2770:0"]={count=100,consumed=100}}}
local function de(id,status,materials)
    LL.DB.disenchantSamples[#LL.DB.disenchantSamples+1]={itemID=id,status=status,materials=materials,time=12345678,character="PRIVATE NAME",guid="PRIVATE GUID"}
end
for i=1,100 do
    de(4455,"normal",i<=60 and {["10940:0"]=2} or {["10938:0"]=1})
    de(4455,"boosted",{["10940:0"]=3})
    de(4455,"unknown",{["10940:0"]=9})
    de(4456,"normal",{["10940:0"]=1})
end
de(4456,"normal",{}) -- malformed sample invalidates group, no biased partial export
for i=1,99 do de(4457,"normal",{["10940:0"]=1}) end

local data,counts=E.Build(LL.DB)
assert(data.schema==1 and data.minimumSamples==100 and counts.monsters==4 and counts.disenchant==4)
assert(#data.monsters==2 and #data.disenchant==2)
local mob=data.monsters[1]
assert(mob.id==101 and mob.samples==100 and mob.classification=="elite")
assert(mob.coin.total==200 and mob.coin.hits==1 and mob.coin.minimum==200 and mob.coin.maximum==200)
local ore=mob.items[1]
assert(ore.key=="2770:0" and ore.quantity==100 and ore.hits==50 and ore.minimum==2 and ore.maximum==2)
assert(data.monsters[2].id==104 and #data.monsters[2].items==0 and data.monsters[2].coin.total==0)
-- Separate denominators, no unknown status or malformed records.
local bonus,normal=data.disenchant[1],data.disenchant[2]
assert(bonus.itemID==4455 and bonus.status=="boosted" and bonus.samples==100 and bonus.items[1].quantity==300)
assert(normal.status=="normal" and normal.samples==100 and #normal.items==2)
assert(normal.items[1].key=="10938:0" and normal.items[1].quantity==40 and normal.items[1].hits==40)
assert(normal.items[2].key=="10940:0" and normal.items[2].quantity==120 and normal.items[2].hits==60)
local output=E.Encode(data)
assert(output==E.Encode(E.Build(LL.DB)), "stable ordering")
assert(output:find('\\\"A\\\"',1,true) and output:find('\\u000a',1,true))
assert(not output:find("PRIVATE",1,true) and not output:find("12345678",1,true))
assert(not output:find("Group only",1,true) and not output:find("Below threshold",1,true))
assert(output:find('"items":[]',1,true))
assert(E.Encode(E.Build({}))=='{\n  "schema":1,\n  "minimumSamples":100,\n  "monsters":[],\n  "disenchant":[]\n}')
assert(LL.DB.soloFarming.mobs[101].kills==100 and LL.CharDB.soloFarming.mobs[101].kills==100)
print("curated source export thresholds, independence, exact raw yields, privacy and deterministic encoding passed")
