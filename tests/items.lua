local events, requests, loaded = {}, 0, false
local LL={Plain=function(x) return x end,RegisterEvent=function(e,f) events[e]=f end}
C_Item={GetItemInfo=function(q) if loaded then return "Test",q,1,nil,nil,nil,nil,nil,nil,123,42,4,1,1 end end,RequestLoadItemDataByID=function(id) assert(id==123); requests=requests+1 end}
assert(loadfile("Items.lua"))("LootTracker",LL)
assert(LL.Items.Info("123:0")==nil)
assert(LL.Items.Info("123:5")==nil)
assert(requests==1)
events.ITEM_DATA_LOAD_RESULT(nil,123,false)
assert(LL.Items.Info("123:0")==nil and requests==2)
loaded=true
events.ITEM_DATA_LOAD_RESULT(nil,123,true)
assert(LL.Items.Info("123:0").sellPrice==42)
assert(LL.Items.Info("123:0").bindType==1 and LL.Items.Info("123:0").classID==4)
assert(LL.Items.Info("123:5").link=="item:123:0:0:0:0:0:5")
print("item data request regression passed")
