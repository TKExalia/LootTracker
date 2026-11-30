-- Run from repository root: lua tests/quest_completion.lua
-- Exercise the real event handlers with a minimal client mock. Quest
-- completion counts must not depend on material rewards or event order.
local now, questID = 100, 101
local events = {}
local actions, coins, items = {}, {}, {}
function date() return "12:00:00" end
function GetQuestID() return questID end
function GetTitleText() return "Quest " .. questID end
local LL = {
    DB = {settings={}},
    Clock=function() return now end, Plain=function(x) return x end,
    RegisterEvent=function(event,fn)
        events[event]=events[event] or {}
        table.insert(events[event],fn)
    end,
    Items = {
        ParseLink=function() return 55,0,"Reward","[Reward]" end,
        Key=function() return "item:55" end,
    },
    Guid={},
    Ledger={
        IsFiltered=function() return false end,
        RecordAction=function(id,name) actions[id]=(actions[id] or 0)+1 end,
        RecordCoin=function(id,money) coins[id]=(coins[id] or 0)+money end,
        RecordItem=function(id,key,name,link,qty)
            items[id]=(items[id] or 0)+qty
            return true
        end,
    },
}
assert(loadfile("Tracker.lua"))("LootTracker", LL)
local tracker=LL.Tracker
tracker.ClassifyLootMessage=function() return "pendingOwn","[Reward]",1,nil,false end
local function fire(event,...)
    for _,fn in ipairs(events[event] or {}) do fn(event,...) end
end
local function itemReceipt() tracker.OnChatLoot("You receive item: [Reward]") end
local function id() return -questID - 0.75 end
-- A confirmed XP-only quest must produce a completion even with no loot/coin.
fire("QUEST_TURNED_IN",questID,200,0)
assert(actions[id()]==1 and not coins[id()] and not items[id()])
-- A money-only turn-in credits the event amount exactly once.
questID=102; now=now+5
fire("QUEST_TURNED_IN",questID,0,500)
assert(actions[id()]==1 and coins[id()]==500)
-- Post-turn-in item reward must not double-count the completion.
questID=103; now=now+5
fire("QUEST_TURNED_IN",questID,0,0)
itemReceipt()
assert(actions[id()]==1 and items[id()]==1)
-- Buffered receipt preceding the turn-in is attributed only on matching ID.
questID=104; now=now+5
fire("QUEST_COMPLETE")
itemReceipt()
assert(not items[id()] and not actions[id()])
now=now+0.5
fire("QUEST_TURNED_IN",questID,0,0)
assert(actions[id()]==1 and items[id()]==1)
-- A buffered receipt from another dialogue must not attach to this quest.
questID=105; now=now+5
fire("QUEST_COMPLETE")
itemReceipt()
questID=106; now=now+0.5
fire("QUEST_TURNED_IN",questID,0,0)
assert(actions[id()]==1 and not items[id()])
-- Merchant opening discards pending quest receipts.
questID=107; now=now+5
fire("QUEST_COMPLETE")
itemReceipt()
fire("MERCHANT_SHOW")
fire("QUEST_TURNED_IN",questID,0,0)
assert(actions[id()]==1 and not items[id()])
-- Combined solo receipts consume all matching confirmed slots.
local pending=tracker._state.pendingCoin
local function queue(amount, source, tentative)
    pending[#pending+1]={copper=amount,npcID=source,t=now,tentative=tentative}
end
local split=false
tracker.ParseMoneyMessage=function(text) return tonumber(text),split end
queue(103,-22228); queue(178,-22228)
tracker.OnChatMoney("281")
assert(coins[-22228]==281 and #pending==0)
queue(165,-22228); queue(200,42)
tracker.OnChatMoney("165")
tracker.OnChatMoney("200")
assert(coins[-22228]==446 and coins[42]==200 and #pending==0)
-- Group splits retain existing one-slot matching behavior.
split=true
queue(100,42); queue(200,42)
tracker.OnChatMoney("300")
assert(#pending==1 and pending[1].copper==200)
table.remove(pending,1)
-- Tentative and mixed-source slots must not be combined.
split=false
queue(100,42); queue(200,43)
tracker.OnChatMoney("300")
assert(#pending==1 and pending[1].npcID==43)
table.remove(pending,1)
queue(100,42); queue(200,42,true)
tracker.OnChatMoney("300")
assert(#pending==1 and pending[1].tentative)
print("quest completion and coin receipt regression tests passed")
