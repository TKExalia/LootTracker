local events, available, changes = {}, false, 0
local LL = {
 Items={Info=function() return {quality=1,sellPrice=10} end,SplitKey=function() return 1 end},
 RegisterEvent=function(event,fn) events[event]=fn end,
 Plain=function(x) return x end,
 Fire=function() changes=changes+1 end,
}
assert(loadfile("Pricing.lua"))("LootTracker",LL)
LL.Pricing.Register({id="auctionator",label="AH",priority=20,IsAvailable=function() return available end,GetPrice=function() return 100 end})
assert(LL.Pricing.GetBestPrice("1:0")==10)
available=true
events.ADDON_LOADED(nil,"Unrelated")
assert(LL.Pricing.GetBestPrice("1:0")==10 and changes==0)
events.ADDON_LOADED(nil,"Auctionator")
assert(LL.Pricing.GetBestPrice("1:0")==100 and changes==1)
print("pricing provider late load regression passed")

local market=200
LL.Pricing.Register({id="auctionator",label="AH",priority=20,IsAvailable=function() return true end,GetPrice=function() return market end})
events.AUCTION_HOUSE_CLOSED()
assert(LL.Pricing.GetBestPrice("1:0")==200)
market=300
assert(LL.Pricing.GetBestPrice("1:0")==200)
events.AUCTION_HOUSE_CLOSED()
assert(LL.Pricing.GetBestPrice("1:0")==300)

local loaded=false
LL.Items.Info=function() if loaded then return {quality=0,sellPrice=15} end end
LL.Pricing.Flush()
assert(LL.Pricing.GetBestPrice("1:0")==300)
assert(LL.Pricing.GetBestPrice("1:5")==300)
loaded=true
events.ITEM_DATA_LOAD_RESULT(nil,1)
assert(LL.Pricing.GetBestPrice("1:0")==15)
assert(LL.Pricing.GetBestPrice("1:5")==15)
