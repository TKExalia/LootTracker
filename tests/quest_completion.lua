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
print("quest completion regression tests passed")
