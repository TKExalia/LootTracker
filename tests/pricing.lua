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


-- Equipment policy: an inflated gear listing must never win in either
-- disenchant mode, while ordinary materials keep their normal prices.
LL.ADDON_NAME = "LootTracker"
LL.DB = {settings={}}
LL.PlainTable=function(x) if type(x)=="table" then return x end end
LL.Items.SplitKey=function(key) return tonumber(key:match("^%d+")) end
LL.Items.Key=function(id, suffix) return id..":"..(suffix or 0) end
LL.Items.ItemString=function(key) return "item:"..key end
local infos = {
    [101]={quality=2,classID=4,sellPrice=200},
    [102]={quality=2,classID=2,sellPrice=1200},
    [103]={quality=2,classID=7,sellPrice=5},
    [104]={quality=0,classID=4,sellPrice=20},
    [105]={quality=3,classID=2,sellPrice=15},
    [106]={quality=4,classID=4,sellPrice=50},
    [107]={quality=2,classID=2,sellPrice=1100},
}
LL.Items.Info=function(query) return infos[LL.Items.SplitKey(query)] end
local marketQuotes = {[10940]=400,[10938]=800,[10978]=1000}
local outcomes = {
    {itemId=10940, probability=50, minQuantity=1, maxQuantity=3},
    {itemId=10938, probability=25, minQuantity=1, maxQuantity=1},
    {itemId=10978, probability=25, minQuantity=1, maxQuantity=1},
}
local shard = {{itemId=10978, probability=100, minQuantity=1, maxQuantity=1}}
local function fakeBuddy(_,id)
    if id==105 then return shard end
    if id==106 then return {} end
    return outcomes
end
local function fakeAuction(_, query)
    local id = tonumber(query:match("^item:(%d+)"))
    if id == 103 then return 800 end
    return 99999
end
local updateCallback, timers = nil, {}
_G.Auctionator={API={v1={
    GetAuctionPriceByItemLink=fakeAuction,
    GetAuctionPriceByItemID=function(_,id) return marketQuotes[id] end,
    RegisterForDBUpdate=function(_,cb) updateCallback=cb end,
}}}
C_AddOns={IsAddOnLoaded=function(name) return name=="Auctionator" end}
C_Timer={After=function(_,fn) timers[#timers+1]=fn end}
-- Register both Pricing and Auctionator handler functions for each event, as
-- the real Core bus does (the earlier single-listener fixture is sufficient
-- for the standalone pricing tests above).
events={}
LL.RegisterEvent=function(name,fn)
    events[name]=events[name] or {}
    table.insert(events[name],fn)
end
local function fire(name,...)
    for _,fn in ipairs(events[name] or {}) do fn(nil,...) end
end
assert(loadfile("Pricing.lua"))("LootTracker",LL)
assert(loadfile("Pricing_Auctionator.lua"))("LootTracker",LL)
local P=LL.Pricing
fire("PLAYER_LOGIN")
assert(type(updateCallback)=="function")
local function mode(m) LL.DB.settings.equipmentPricing=m; P.Flush() end
local function expect(key,price,label)
    local actual, source=P.GetBestPrice(key)
    assert(actual==price and source==label, key..": expected "..tostring(price).."/"..tostring(label)..", got "..tostring(actual).."/"..tostring(source))
end
expect("101:0",99999,"AH")
mode("disenchant")
expect("101:0",200,"vendor") -- no Buddy
_G.DisenchantBuddy={API={v1={GetDisenchantResults=fakeBuddy}}}
fire("ADDON_LOADED","DisenchantBuddy")
-- Base: 0.95 * (0.5*2*400 + 0.25*800 + 0.25*1000) = 807.5 => 808.
-- Boost: add 0.95 * (0.5*0.5*400 + 0.25*0.5*800) = 190 => 998.
expect("101:0",808,"DE")
expect("102:0",1200,"vendor")
expect("103:0",800,"AH")
expect("104:0",20,"vendor")
expect("105:0",950,"DE")
expect("106:0",50,"vendor") -- no known results: don't use AH
mode("salvager")
expect("101:0",998,"Salvager")
expect("102:0",1200,"vendor")
expect("105:0",950,"DE") -- shard-only tie remains normal DE
expect("107:0",1100,"vendor")
local rows=P.Explain("101:0")
assert(rows[#rows-1].price==808 and rows[#rows].price==998)
assert(P.GetBestPrice("108:0")==nil) -- metadata pending, no inflated listing
infos[108]={quality=2,classID=4,sellPrice=10}
fire("ITEM_DATA_LOAD_RESULT",108)
expect("108:0",998,"Salvager")
marketQuotes[10938]=nil
updateCallback()
updateCallback()
assert(#timers==1,"database update bursts are coalesced")
timers[1](); timers={}
expect("101:0",200,"vendor") -- incomplete DE price: safe fallback
marketQuotes[10938]=800
fire("AUCTION_HOUSE_CLOSED")
expect("101:0",998,"Salvager")
marketQuotes[10940]=600
fire("AUCTION_HOUSE_CLOSED")
-- Boosted dust contribution increases by 0.95*0.5*2.5*200 = 237.5.
expect("101:0",1235,"Salvager")
mode("auction")
expect("101:0",99999,"AH")
print("equipment disenchant valuation regression passed")
