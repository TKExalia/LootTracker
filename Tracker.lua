-- Tracker: the event engine.
--
-- A loot window is snapshotted the moment it is ready: every slot with its
-- link/quantity and, from GetLootSourceInfo, the corpse it came from. A
-- kill is a corpse you opened. Slots that get cleared go into short-lived
-- pending queues; the chat receipts that arrive after the window closes
-- ("You receive loot: ...", "You loot 16 Copper") pop those queues, which
-- is what ties each pickup to its mob. Crediting the chat amount rather
-- than the slot amount makes party splits come out right by itself.

local _, LL = ...

local Tracker = {}
LL.Tracker = Tracker

local Items, Guid, Ledger = LL.Items, LL.Guid, LL.Ledger

local CORPSE_TTL = 600      -- seconds a corpse GUID stays deduped
local PENDING_TTL = 15      -- seconds a cleared slot waits for its receipt
local COMPETING_RECEIPT_TTL = 2 -- brief grace for a personal receipt after an equal group receipt
local ROLL_FALLBACK = 0   -- seconds a roll win may trail the corpse it came from
local MOUSEOVER_THROTTLE = 0.25

local state = {
    snapshot = nil,
    pendingItems = {},
    pendingCoin = {},
    recentCorpses = {},
    lastCorpse = nil,
}
Tracker._state = state

local tracing = true
local lastTargetDiagnostic
local LOG_CAPACITY = 500
local lines, logHead, logCount = {}, 1, 0
local function logText()
    local ordered = {}
    for i = 0, logCount - 1 do
        ordered[#ordered + 1] = lines[(logHead + i - 1) % LOG_CAPACITY + 1]
    end
    return table.concat(ordered, "\n")
end
local debugFrame, debugEdit, debugStatus, recordButton
local debugDirty = false
local incidentView = false
local function displayedLog()
    return incidentView and (LL.DB.settings.otherLootIncident or "") or logText()
end
local function updateStatus()
    if debugStatus then debugStatus:SetText(incidentView and "Incident" or (tracing and "Rolling log" or "Paused")) end
    if recordButton then recordButton:SetText(tracing and "Pause Recording" or "Resume Recording") end
end
function Tracker.ShowDebug(incident)
    incidentView = incident == true
    if not debugFrame then
        local f = CreateFrame("Frame", "ForeverLedgerDebugFrame", UIParent, "BasicFrameTemplateWithInset")
        local saved = LL.DB.settings.debugWindow or {}
        f:SetSize(math.max(620, saved.w or 700), math.max(220, saved.h or 440)); f:SetPoint(saved.point or "CENTER", UIParent, saved.rel or "CENTER", saved.x or 0, saved.y or 0); f:SetClampedToScreen(true); f:SetFrameStrata("DIALOG"); f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton"); f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local function saveGeometry()
            local point, _, rel, x, y = f:GetPoint()
            LL.DB.settings.debugWindow = {point=point, rel=rel, x=x, y=y, w=f:GetWidth(), h=f:GetHeight()}
        end
        f:SetScript("OnDragStop", function() f:StopMovingOrSizing(); saveGeometry() end)
        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); title:SetPoint("TOP", 0, -6); title:SetText("LootTracker debug")
        local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate"); scroll:SetPoint("TOPLEFT", 12, -32); scroll:SetPoint("BOTTOMRIGHT", -30, 48)
        local edit = CreateFrame("EditBox", nil, scroll); edit:SetMultiLine(true); edit:SetFontObject(ChatFontNormal); edit:SetWidth(f:GetWidth()-42); edit:SetAutoFocus(false); scroll:SetScrollChild(edit); debugEdit = edit
        local function button(label, x, fn) local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); b:SetSize(110, 24); b:SetPoint("BOTTOMLEFT", x, 12); b:SetText(label); b:SetScript("OnClick", fn); return b end
        button("Select All", 12, function() edit:SetText(displayedLog()); edit:SetFocus(); edit:HighlightText() end)
        button("Clear", 130, function()
            if incidentView then LL.DB.settings.otherLootIncident = nil
            else lines, logHead, logCount = {}, 1, 0; lastTargetDiagnostic = nil end
            edit:SetText("")
        end)
        button("Refresh", 248, function() edit:SetText(displayedLog()) end)
        recordButton = button("Start Recording", 366, function() Tracker.SetTracing(not tracing) end); recordButton:SetWidth(145)
        debugStatus = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); debugStatus:SetPoint("BOTTOMRIGHT", -15, 18)
        f:SetScript("OnUpdate", function()
            if debugDirty and not incidentView and not edit:HasFocus() then edit:SetText(displayedLog()); debugDirty = false end
        end)
        local grip = LL.Widgets.AddResizeGrip(f, 620, 220, saveGeometry)
        local startX, startY, startW, startH
        local function stopResize()
            grip:SetScript("OnUpdate", nil)
            saveGeometry()
        end
        grip:SetScript("OnMouseDown", function(_, button)
            if button ~= "LeftButton" then return end
            local scale = f:GetEffectiveScale()
            startX, startY = GetCursorPosition()
            startW, startH = f:GetWidth(), f:GetHeight()
            local left, top = f:GetLeft(), f:GetTop()
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
            grip:SetScript("OnUpdate", function()
                if not IsMouseButtonDown("LeftButton") then stopResize(); return end
                local x, y = GetCursorPosition()
                f:SetSize(math.max(620, startW + (x-startX)/scale), math.max(220, startH - (y-startY)/scale))
            end)
        end)
        grip:SetScript("OnMouseUp", stopResize)
        f:HookScript("OnHide", stopResize)
        f:HookScript("OnSizeChanged", function() edit:SetWidth(math.max(100, f:GetWidth()-42)) end)
        debugFrame = f
    end
    debugEdit:SetText(displayedLog()); debugFrame:Show(); updateStatus()
end
function Tracker.SetTracing(on) tracing = on and true or false; lastTargetDiagnostic = nil; updateStatus() end
function Tracker.IsTracing() return tracing end

local function trace(fmt, ...)
    if tracing then
        local line = date("%H:%M:%S") .. " " .. string.format(fmt, ...)
        if logCount < LOG_CAPACITY then
            lines[(logHead + logCount - 1) % LOG_CAPACITY + 1] = line
            logCount = logCount + 1
        else
            lines[logHead] = line
            logHead = logHead % LOG_CAPACITY + 1
        end
        debugDirty = true
    end
end

Tracker.Trace = trace

local lastIncidentNotice
function Tracker.CaptureOtherLoot(name, qty)
    if not tracing or not LL.DB.settings.otherLootAlerts then return end
    local settings = LL.DB.settings
    settings.otherLootIncident = logText()
    local now = LL.Clock()
    if not lastIncidentNotice or now - lastIncidentNotice >= 60 then
        lastIncidentNotice = now
        LL.Print(string.format("Other Loot: %s x%d. Latest incident saved; /lt incident to view.", name, qty))
    end
end

-- ---------------------------------------------------------------------
-- Chat patterns, compiled from the client's own format strings so the
-- engine works in any locale.
-- ---------------------------------------------------------------------

local function escape(s)
    return (string.gsub(s, "[%(%)%.%%%+%-%*%?%[%]%^%$]", "%%%0"))
end

-- "%s" captures lazily, "%d" captures digits. Anchored both ends.
local function patternFromFormat(fmt)
    local p = escape(fmt)
    p = string.gsub(p, "%%%%s", "(.-)")
    p = string.gsub(p, "%%%%d", "(%%d+)")
    return "^" .. p .. "$"
end

-- Each entry: which global string, what it means, and which capture
-- (counting only %s/%d in order) holds the quantity / player name.
local LOOT_FORMATS = {
    { global = "LOOT_ITEM_SELF_MULTIPLE",         kind = "own",   qty = 2 },
    { global = "LOOT_ITEM_SELF",                  kind = "own" },
    { global = "LOOT_ROLL_YOU_WON_NO_SPAM_NEED",  kind = "own",   roll = true },
    { global = "LOOT_ROLL_YOU_WON_NO_SPAM_GREED", kind = "own",   roll = true },
    { global = "LOOT_ROLL_YOU_WON",               kind = "own",   roll = true },
    { global = "LOOT_ITEM_MULTIPLE",              kind = "other", player = 1, qty = 3 },
    { global = "LOOT_ITEM",                       kind = "other", player = 1 },
    { global = "LOOT_ROLL_WON_NO_SPAM_NEED",      kind = "other", player = 2, roll = true },
    { global = "LOOT_ROLL_WON_NO_SPAM_GREED",     kind = "other", player = 2, roll = true },
    { global = "LOOT_ROLL_WON",                   kind = "other", player = 2, roll = true },
}

local MONEY_FORMATS = { "YOU_LOOT_MONEY_GUILD", "LOOT_MONEY_SPLIT_GUILD", "YOU_LOOT_MONEY", "LOOT_MONEY_SPLIT" }
local SPLIT_FORMATS = { LOOT_MONEY_SPLIT_GUILD = true, LOOT_MONEY_SPLIT = true }
local AMOUNT_FORMATS = { GOLD_AMOUNT = 10000, SILVER_AMOUNT = 100, COPPER_AMOUNT = 1 }

local lootPatterns = {}
local moneyPatterns = {}
local amountPatterns = {}

function Tracker.CompilePatterns()
    lootPatterns = {}
    for _, def in ipairs(LOOT_FORMATS) do
        local fmt = _G[def.global]
        if type(fmt) == "string" then
            lootPatterns[#lootPatterns + 1] = {
                pattern = patternFromFormat(fmt), kind = def.kind, qty = def.qty, player = def.player, roll = def.roll,
            }
        end
    end
    moneyPatterns = {}
    for _, name in ipairs(MONEY_FORMATS) do
        local fmt = _G[name]
        if type(fmt) == "string" then
            moneyPatterns[#moneyPatterns + 1] = { pattern = patternFromFormat(fmt), split = SPLIT_FORMATS[name] or false }
        end
    end
    amountPatterns = {}
    for name, mult in pairs(AMOUNT_FORMATS) do
        local fmt = _G[name]
        if type(fmt) == "string" then
            -- Unanchored: several amounts sit in one string.
            local p = escape(fmt)
            p = string.gsub(p, "%%%%d", "(%%d+)")
            amountPatterns[#amountPatterns + 1] = { pattern = p, mult = mult }
        end
    end
end

-- Returns kind ("own"/"other"), link, quantity, playerName, isRoll - or nil
-- for anything that is not a loot receipt.
function Tracker.ClassifyLootMessage(text)
    text = LL.Plain(text)
    if type(text) ~= "string" then return nil end
    for _, entry in ipairs(lootPatterns) do
        local captures = { string.match(text, entry.pattern) }
        if captures[1] then
            local _, _, _, link = Items.ParseLink(text)
            if not link then return nil end
            local qty = entry.qty and tonumber(captures[entry.qty]) or 1
            local player = entry.player and captures[entry.player] or nil
            return entry.kind, link, qty, player, entry.roll or false
        end
    end
    local receipt = string.match(text, "^You receive item: (.+)$")
    if receipt then
        local _, _, _, link = Items.ParseLink(receipt)
        if link then
            local tail = string.sub(receipt, #link + 1)
            local qty = tonumber(string.match(tail, "^x(%d+)%.?$"))
            if qty or tail == "" or tail == "." then return "pendingOwn", link, qty or 1 end
        end
    end
    return nil
end

-- Copper looted by the player, or nil when the message is not about the
-- player's own loot.
function Tracker.ParseMoneyMessage(text)
    text = LL.Plain(text)
    if type(text) ~= "string" then return nil end
    local moneyText, split
    for _, entry in ipairs(moneyPatterns) do
        moneyText = string.match(text, entry.pattern)
        if moneyText then
            split = entry.split
            break
        end
    end
    if not moneyText then return nil end
    local copper = Tracker.ParseAmount(moneyText)
    if not copper then return nil end
    return copper, split
end

-- Sums every gold/silver/copper amount found in a money string.
function Tracker.ParseAmount(moneyText)
    local total, found = 0, false
    for _, entry in ipairs(amountPatterns) do
        local n = string.match(moneyText, entry.pattern)
        if n then
            total = total + tonumber(n) * entry.mult
            found = true
        end
    end
    if not found then return nil end
    return total
end

-- ---------------------------------------------------------------------
-- Pending queues
-- ---------------------------------------------------------------------

local function purge(list, now)
    local i = 1
    while i <= #list do
        local entry = list[i]
        if now - entry.t > (entry.containerGuid and 90 or PENDING_TTL)
            or (entry.competingAt and now - entry.competingAt > COMPETING_RECEIPT_TTL) then
            table.remove(list, i)
        else
            i = i + 1
        end
    end
end

-- Oldest matching entry, confirmed (slot seen cleared) before tentative
-- (slot still full when the window closed).
local function popItem(itemKey, now, qty)
    purge(state.pendingItems, now)
    local fallback, competing, competingTentative
    qty = qty or 1
    local function take(i)
        local entry = state.pendingItems[i]
        if not entry.tentative and entry.qty and entry.qty > qty then
            entry.qty = entry.qty - qty
            return entry
        end
        return table.remove(state.pendingItems, i)
    end
    for i, entry in ipairs(state.pendingItems) do
        if entry.itemKey == itemKey then
            -- Prefer unchallenged cleared slots. A nearby group receipt
            -- does not prove that our local slot belonged to that player,
            -- but it weakens older evidence if a new slot also matches.
            if entry.competingAt then
                if entry.tentative then competingTentative = competingTentative or i
                else competing = competing or i end
            elseif not entry.tentative then return take(i)
            else fallback = fallback or i end
        end
    end
    if competing then return take(competing) end
    if fallback then return take(fallback) end
    if competingTentative then return take(competingTentative) end
    return nil
end
Tracker._popItem = popItem

-- Exact amount first (solo loot), then oldest confirmed, then oldest.
local function popCoin(copper, now, isSplit)
    purge(state.pendingCoin, now)
    local list = state.pendingCoin
    -- Combined solo receipts can cover several consecutive cleared slots.
    -- Only combine confirmed entries from the same identifiable source.
    local first = list[1]
    if not isSplit and first and first.npcID and not first.tentative then
        local sum = 0
        for i, entry in ipairs(list) do
            if entry.tentative or entry.npcID ~= first.npcID then break end
            sum = sum + entry.copper
            if sum == copper then
                for j = 1, i do table.remove(list, 1) end
                return first
            end
            if sum > copper then break end
        end
    end
    for i, entry in ipairs(list) do
        if entry.copper == copper then return table.remove(list, i) end
    end
    for i, entry in ipairs(list) do
        if not entry.tentative then return table.remove(list, i) end
    end
    return table.remove(list, 1)
end

local function purgeCorpses(now)
    for guid, t in pairs(state.recentCorpses) do
        if now - t > CORPSE_TTL then state.recentCorpses[guid] = nil end
    end
end

-- ---------------------------------------------------------------------
-- Loot window
-- ---------------------------------------------------------------------

local function readSlot(slot, now, newCorpses)
    local kind = LL.Plain(GetLootSlotType(slot))
    local icon, name, qty, currencyID, quality = GetLootSlotInfo(slot)
    name = LL.Plain(name)
    qty = LL.Plain(qty)
    quality = LL.Plain(quality)
    local s = { slot = slot, cleared = false, name = name, quality = quality }

    if kind == 2 then
        s.kind = "coin"
    elseif kind == 1 then
        s.kind = "item"
        local link = LL.Plain(GetLootSlotLink(slot))
        local itemID, suffixID, linkName = Items.ParseLink(link)
        if itemID then
            s.link = link
            s.itemKey = Items.Key(itemID, suffixID)
            s.name = linkName or name
        end
        s.qty = (type(qty) == "number" and qty > 0) and qty or 1
    else
        s.kind = "other"
    end

    local sources = { GetLootSourceInfo(slot) }
    if tracing then for i = 1, #sources do trace("source %d: %s", i, tostring(LL.Plain(sources[i]))) end end
    local primaryGuid = LL.Plain(sources[1])
    local primaryQty = LL.Plain(sources[2])
    local sourceKind, sourceID = Guid.Parse(primaryGuid)
    if sourceKind == "GameObject" then
        s.objectID = sourceID
        s.objectGuid = primaryGuid
        s.singleObjectSource = #sources == 2 and s.kind == "item" and s.itemKey ~= nil
            and type(primaryQty) == "number" and primaryQty > 0 and primaryQty % 1 == 0
        s.objectQty = primaryQty
    end
    -- Player corpses have a Corpse GUID, not a creature ID.
    if type(primaryGuid) == "string" and primaryGuid:match("^Corpse%-") and #sources == 2 then
        s.npcID = -5
        if not state.recentCorpses[primaryGuid] then
            state.recentCorpses[primaryGuid] = now
            Ledger.RecordAction(-5, "Player Corpses")
            Ledger.SetName(-5, "Player Corpses")
            trace("player corpse looted: %s", primaryGuid)
        end
    end
    local npcID = Guid.NpcID(primaryGuid)
    if npcID then
        s.guid = primaryGuid
        s.npcID = npcID
    end
    if type(primaryGuid) == "string" and primaryGuid:match("^Item%-") then
        local used = state.usedItems and state.usedItems[primaryGuid]
        if used and now - used.t < 90 then
            s.npcID = used.disenchant and (used.id and (-used.id - 0.125) or -2) or (used.id and -1000 - used.id)
            local sourceName = used.disenchant and (used.id and (used.name or ("Item #" .. used.id)) or "Disenchanting") or used.name or ("Container " .. used.id)
            if s.npcID then
                s.containerGuid = primaryGuid
                if not used.consumptionChecked then
                    used.consumptionChecked = true
                    Ledger.RecordAction(s.npcID, sourceName)
                    trace("consumed GUID %s matched=%s", primaryGuid, tostring(Ledger.Consume(primaryGuid)))
                end
                LL.DB.npcNames[s.npcID] = sourceName
            end
        end
    end
    if s.kind == "coin" then
        s.copper = tonumber(primaryQty) or (type(name) == "string" and Tracker.ParseAmount(name)) or 0
    end

    for i = 1, #sources, 2 do
        local guid = LL.Plain(sources[i])
        local id = Guid.NpcID(guid)
        if id and not state.recentCorpses[guid] then
            state.recentCorpses[guid] = now
            newCorpses[#newCorpses + 1] = { guid = guid, npcID = id }
        end
    end
    return s
end

local function bagSnapshot()
    if not (C_Container and C_Container.GetContainerNumSlots and C_Item and C_Item.GetItemGUID and ItemLocation) then return nil end
    local ok, result, reason = pcall(function()
        local out = {}
        for bag = 0, (NUM_BAG_SLOTS or 4) do
            for slot = 1, C_Container.GetContainerNumSlots(bag) do
                local info = LL.PlainTable(C_Container.GetContainerItemInfo(bag, slot))
                if info and LL.Plain(info.itemID) then
                    local guid = LL.Plain(C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot)))
                    local id, suffix = Items.ParseLink(LL.Plain(info.hyperlink))
                    local count = LL.Plain(info.stackCount)
                    if not guid or not id or type(count) ~= "number" or count <= 0 then return nil, "missing GUID, count or link at " .. bag .. ":" .. slot end
                    out[guid] = {key = Items.Key(id, suffix), count = count}
                end
            end
        end
        return out
    end)
    if not ok or not result then trace("bag snapshot failed: %s", tostring(ok and reason or result)) end
    return ok and result or nil
end

Tracker.SnapshotBags = bagSnapshot

local function matchNewGuid(key, qty, before, after)
    if not before or type(qty) ~= "number" or qty <= 0 then return nil end
    after = after or bagSnapshot()
    if not after then return nil end
    local found
    -- Only attribute a receipt when one stack increased by exactly the
    -- receipt quantity, with no other changes to this item's stacks.
    for guid, item in pairs(before) do
        if item.key == key then
            local current = after[guid]
            if not current or current.key ~= key or current.count < item.count then return nil end
        end
    end
    for guid, item in pairs(after) do
        if item.key == key then
            local prior = before[guid]
            if prior and prior.key ~= key then return nil end
            local delta = item.count - (prior and prior.count or 0)
            if delta > 0 then
                if found or delta ~= qty then trace("GUID ambiguous for %s", key); return nil end
                found = guid
            end
        end
    end
    if found then before[found] = after[found] end
    return found
end

local function pendingBaselineCurrent(p)
    if p.directUse then
        return p.directUse == state.usedItem and p.windowBaseline == state.bagBefore
    end
    return p.before == state.bagBefore
end

function Tracker.ResolvePendingGuids(reason)
    local pending = state.guidPending
    if not pending or #pending == 0 then return end
    local after = bagSnapshot()
    local now = LL.Clock()
    -- Resolve multiple new single-item GUIDs only when all matching
    -- pending receipts refer to the same ledger entries and baseline.
    if after then
        local groups = {}
        for _, p in ipairs(pending) do
            if pendingBaselineCurrent(p) and now <= p.expires then
                local g = groups[p.key] or {}
                groups[p.key] = g
                g[#g + 1] = p
            end
        end
        for key, group in pairs(groups) do
            local first = group[1]
            local safe = #group > 1
            for _, p in ipairs(group) do
                if (p.qty or 1) ~= 1 or p.npcID ~= first.npcID or p.before ~= first.before then safe = false end
                if #p.receipt ~= #first.receipt then safe = false
                else
                    for i, ref in ipairs(p.receipt) do
                        -- RecordItem creates a distinct rolling-hour bucket per receipt (scope 4).
                        -- All other backing entries must agree; attach each GUID to its own receipt.
                        if i ~= 4 and (ref.container ~= first.receipt[i].container or ref.entry ~= first.receipt[i].entry) then safe = false; break end
                    end
                end
            end
            local candidates = {}
            if safe then
                for guid, item in pairs(after) do
                    if not first.before[guid] and item.key == key and item.count == 1 then
                        candidates[#candidates + 1] = guid
                    end
                end
                if #candidates == #group then
                    table.sort(candidates)
                    for i, guid in ipairs(candidates) do
                        Ledger.AttachGuid(first.npcID, key, guid, group[i].receipt)
                        first.before[guid] = after[guid]
                        trace("GUID resolved batch %s: %s", key, guid)
                    end
                    for _, p in ipairs(group) do p.resolved = true end
                end
            end
        end
    end
    -- A single candidate is not evidence for a particular receipt when
    -- multiple pending receipts share its item key and bag baseline.
    local ambiguous = {}
    for _, p in ipairs(pending) do
        if not p.resolved and pendingBaselineCurrent(p) and now <= p.expires then
            ambiguous[p.key] = (ambiguous[p.key] or 0) + 1
        end
    end
    for i = #pending, 1, -1 do
        local p = pending[i]
        if p.resolved then
            table.remove(pending, i)
        elseif not pendingBaselineCurrent(p) or now > p.expires then
            trace("GUID expired %s", p.key); table.remove(pending, i)
        elseif after and (ambiguous[p.key] or 0) <= 1 then
            local guid = matchNewGuid(p.key, p.qty or 1, p.before, after)
            if guid then
                Ledger.AttachGuid(p.npcID, p.key, guid, p.receipt, p.qty or 1)
                trace("GUID resolved %s via %s: %s", p.key, reason, guid)
                table.remove(pending, i)
            else
                for candidate, item in pairs(after) do
                    if item.key == p.key and item.count == 1 then trace("GUID candidate %s %s count=%s baseline=%s", p.key, candidate, tostring(item.count), tostring(p.before[candidate] ~= nil)) end
                end
            end
        end
    end
end

-- Observe tooltip identity without guessing from item names or assigning stale names.
-- Optional public QuestieDB API: resolve the exact loot-source object ID.
local foreverDBAttempted
local function databaseName(id, object)
    local db = LibQuestieDB and LibQuestieDB[object and "Object" or "NPC"]
    if db and type(db.name) == "function" then
        local ok, name = pcall(db.name, id)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    if not ForeverDB and not foreverDBAttempted and C_AddOns and C_AddOns.LoadAddOn then
        foreverDBAttempted = true
        pcall(C_AddOns.LoadAddOn, "ForeverDB")
    end
    local entries = ForeverDB and ForeverDB[object and "obj" or "npc"]
    local row = entries and entries[id]
    local name = type(row) == "table" and row[1] or row
    if type(name) == "string" and name ~= "" then return name end
end

local function databaseObjectName(id)
    return databaseName(id, true)
end

function LL.ResolveSourceName(id)
    if type(id) ~= "number" then return end
    local name
    if id > 0 and id % 1 == 0 then
        name = databaseName(id, false)
    elseif id < -1 and id > -1000000000 and ((-id) % 1 == 0.5 or (-id) % 1 == 0.375 or (-id) % 1 == 0.625) then
        name = databaseObjectName(math.floor(-id))
    end
    if name and LL.DB and LL.DB.npcNames then LL.DB.npcNames[id] = name end
    return name
end

local function objectTooltip()
    if not GameTooltip then return end
    local ok, name, guid, dataType = pcall(function()
        local line = GameTooltipTextLeft1
        local data = GameTooltip.GetTooltipData and GameTooltip:GetTooltipData()
        return line and LL.Plain(line:GetText()), data and LL.Plain(data.guid), data and LL.Plain(data.type)
    end)
    if ok and type(name) == "string" and name ~= "" then
        return name, guid, dataType
    end
end

if GameTooltip and GameTooltip.HookScript then
    local last, lastAt, shownName, shownGuid
    local function resetObjectTip()
        last, shownName, shownGuid = nil, nil, nil
    end
    GameTooltip:HookScript("OnUpdate", function(self)
        local showNodes = LL.AppendNodeTooltip and LL.DB and LL.DB.settings.mobLootTooltip ~= false
        if not tracing and not showNodes then return end
        local name, guid, kind = objectTooltip()
        if not name or kind ~= 4 then return end
        if showNodes and (shownName ~= name or shownGuid ~= guid) then
            shownName, shownGuid = name, guid
            LL.AppendNodeTooltip(self, name, guid)
        end
        if not tracing then return end
        local key = name .. "|" .. tostring(guid) .. "|" .. tostring(kind)
        if key ~= last and (not lastAt or LL.Clock() - lastAt >= 0.25) then
            last, lastAt = key, LL.Clock()
            trace("tooltip: %s guid=%s type=%s", name, tostring(guid), tostring(kind))
        end
    end)
    GameTooltip:HookScript("OnHide", resetObjectTip)
    pcall(function() GameTooltip:HookScript("OnTooltipCleared", resetObjectTip) end)
end

function Tracker.OnLootReady(fromOpened)
    if state.snapshot then
        -- A second auto-loot batch may arrive before CLOSED. Never discard
        -- pending slots, or requeue a duplicate notification for old slots.
        for _, slot in ipairs(state.snapshot.slots) do
            if not slot.cleared then return end
        end
        local count = LL.Plain(GetNumLootItems())
        if type(count) ~= "number" or count <= 0 then return end
        local changed = false
        for i = 1, count do
            local link = LL.Plain(GetLootSlotLink(i))
            local guid = LL.Plain(GetLootSourceInfo(i))
            local previous = state.snapshot.slots[i]
            -- Restrict recovery to positively identified creature loot.
            if link and Guid.NpcID(guid) and
                (not previous or previous.link ~= link or previous.guid ~= guid) then
                changed = true
                break
            end
        end
        if not changed then return end
        trace("new creature loot batch after cleared snapshot")
        state.snapshot = nil
    end
    if not LL.DB then return end
    local num = LL.Plain(GetNumLootItems())
    if type(num) ~= "number" then return end
    -- LOOT_OPENED can precede population of the loot slots. Wait for READY.
    if fromOpened and num == 0 then
        trace("empty LOOT_OPENED: waiting for LOOT_READY")
        return
    end
    local now = LL.Clock()
    purgeCorpses(now)

    Tracker.ResolvePendingGuids("next window")
    state.bagBefore = bagSnapshot()
    state.bagBeforeAt = now
    trace("bag baseline: %s", state.bagBefore and "captured" or "unavailable")
    local snap = { openedAt = now, slots = {} }
    local newCorpses = {}
    for slot = 1, num do
        local s = readSlot(slot, now, newCorpses)
        snap.slots[slot] = s
        if s.npcID and s.npcID > 0 then
            state.lastCorpse = { npcID = s.npcID, guid = s.guid, t = now }
        end
    end
    state.snapshot = snap
    local skinning = state.skinningAt and now - state.skinningAt <= 3
    state.skinningAt = nil
    if skinning and num > 0 then
        local matched = true
        for _, slot in ipairs(snap.slots) do
            if not slot.npcID or slot.npcID <= 0 then matched = false; break end
        end
        if matched then
            -- Undo provisional corpse dedup entries; skinning is not a kill.
            for _, corpse in ipairs(newCorpses) do state.recentCorpses[corpse.guid] = nil end
            newCorpses = {}
            local skinned = {}
            for _, slot in ipairs(snap.slots) do
                local npcID = slot.npcID
                local name = Guid.ResolveName(slot.guid, npcID) or LL.DB.npcNames[npcID] or ("NPC #" .. npcID)
                local id = -npcID - 0.25
                slot.npcID = id
                slot.skinning = true
                if not skinned[slot.guid] then
                    skinned[slot.guid] = true
                    Ledger.RecordAction(id, name .. " (Skinning)")
                    Ledger.SetName(id, name .. " (Skinning)")
                end
            end
            trace("skinning loot window")
        end
    end
    -- Record observed disenchant yields separately from ordinary loot totals.
    local deGuid = snap.slots[1] and snap.slots[1].containerGuid
    local de = deGuid and state.usedItems and state.usedItems[deGuid]
    if de and de.disenchant and de.id and not de.deSampled then
        local materials = {}
        for _, slot in ipairs(snap.slots) do
            if slot.containerGuid ~= deGuid or slot.kind ~= "item" or not slot.itemKey or type(slot.qty) ~= "number" then
                materials = nil
                break
            end
            materials[slot.itemKey] = (materials[slot.itemKey] or 0) + slot.qty
        end
        if materials then
            de.deSampled = true
            LL.DB.disenchantSamples = LL.DB.disenchantSamples or {}
            local status = de.salvager or "unknown"
            table.insert(LL.DB.disenchantSamples, {itemID = de.id, status = status, materials = materials, time = LL.Now()})
            trace("disenchant sample: item=%s salvager=%s", tostring(de.id), status)
        end
    end
    -- Only sample complete windows positively attributed to one container.
    local firstGuid = snap.slots[1] and snap.slots[1].containerGuid
    local used = firstGuid and state.usedItems and state.usedItems[firstGuid]
    if used and not used.disenchant and used.id and not used.dropSampled and num > 0 then
        local id = -1000 - used.id
        local observed = {}
        for _, slot in ipairs(snap.slots) do
            if slot.npcID ~= id or slot.containerGuid ~= used.guid or not slot.containerGuid
                or (slot.kind == "item" and not slot.itemKey) then
                observed = nil
                break
            end
            if slot.itemKey then
                observed[slot.itemKey] = (observed[slot.itemKey] or 0) + (slot.qty or 1)
            end
        end
        if observed then
            used.dropSampled = true
            Ledger.RecordContainerSample(id, used.name, observed)
            trace("container drop sample: #%d", id)
        end
    end
    if num == 0 then
        -- Empty windows have no ordinary loot slot to identify the corpse.
        -- Prefer a source GUID if the client exposes one; otherwise require
        -- a currently hovered, dead, loot-eligible creature.
        local ok, source = pcall(function() return LL.Plain(GetLootSourceInfo(0)) end)
        local guid = ok and Guid.NpcID(source) and source or nil
        local mouseOK, mouseGuid, dead, denied = pcall(function()
            return LL.Plain(UnitGUID("mouseover")), LL.Plain(UnitIsDead("mouseover")), LL.Plain(UnitIsTapDenied("mouseover"))
        end)
        trace("empty loot: source=%s mouseover=%s dead=%s tapDenied=%s", tostring(source), tostring(mouseGuid), tostring(dead), tostring(denied))
        if not guid and mouseOK and dead == true and denied == false and Guid.NpcID(mouseGuid) then
            guid = mouseGuid
        end
        if guid and not state.recentCorpses[guid] then
            state.recentCorpses[guid] = now
            newCorpses[#newCorpses + 1] = {guid = guid, npcID = Guid.NpcID(guid)}
            trace("empty corpse credited: %s", guid)
        elseif guid then
            trace("empty corpse already counted: %s", guid)
        else
            trace("empty loot: no identifiable corpse")
        end
    end
    local actions = {}
    local opening = state.objectOpening
    state.objectOpening = nil
    local objectID, objectGuid, singleObject, exactNode = nil, nil, true, num > 0
    local exactQuantity = true
    for _, slot in ipairs(snap.slots) do
        if slot.objectQty ~= slot.qty then exactQuantity = false end
        if not slot.objectID or (objectID and objectID ~= slot.objectID) then singleObject = false end
        if not slot.singleObjectSource or slot.npcID or not slot.objectGuid
            or (objectGuid and objectGuid ~= slot.objectGuid) then exactNode = false end
        objectID = objectID or slot.objectID
        objectGuid = objectGuid or slot.objectGuid
    end
    local gather = state.gather
    state.gather = nil
    local nodeFraction
    -- Learn a type only from a successful cast and a single exact object.
    -- Reopening that type needs no cast. Never overwrite a conflicting match.
    if singleObject and exactNode and type(objectID) == "number" and objectID > 0
        and objectID ~= 35591 and objectID ~= 612090 then
        -- Forever reports a base quantity for herbs (e.g. 1 for a stack
        -- of 4 Peacebloom). The chat receipt supplies the actual yield.
        if LL.DB.miningObjectIDs and LL.DB.miningObjectIDs[objectID] then
            if exactQuantity then nodeFraction = 0.375 end
        elseif LL.DB.herbalismObjectIDs and LL.DB.herbalismObjectIDs[objectID] then
            nodeFraction = 0.625
        elseif gather and now - gather.at <= 2 and now >= gather.at
            and (exactQuantity or gather.fraction == 0.625)
            and (not opening or not opening.guid or opening.guid == objectGuid) then
            nodeFraction = gather.fraction
            local field = nodeFraction == 0.375 and "miningObjectIDs" or "herbalismObjectIDs"
            LL.DB[field] = LL.DB[field] or {}
            LL.DB[field][objectID] = true
        end
    end
    for _, slot in ipairs(snap.slots) do
        if not slot.npcID then
            local id = slot.objectID
            if id == 35591 then
                slot.npcID = -1
                actions[-1] = "Fishing"
            elseif id == 612090 then
                slot.npcID = -3
                actions[-3] = "Fishing Rack"
            elseif type(id) == "number" and id > 0 then
                -- Fractional keys are disjoint from all existing integer source IDs.
                slot.npcID = -id - (nodeFraction or 0.5)
                local resolved = databaseObjectName(id)
                local name = resolved or LL.DB.npcNames[slot.npcID] or (nodeFraction and LL.DB.npcNames[-id-0.5])
                if resolved then LL.DB.npcNames[slot.npcID] = resolved end
                if singleObject and opening and opening.completed and now - opening.completed <= 2
                    and (not opening.guid or opening.guid == slot.objectGuid) then
                    name = name and not name:match("^Object #%d+$") and name or opening.name
                    LL.DB.npcNames[slot.npcID] = name
                end
                actions[slot.npcID] = name or ("Object #" .. id)
            end
        end
    end
    for id, name in pairs(actions) do
        if nodeFraction and id == -objectID - nodeFraction then
            Ledger.RecordGatheringNode(id, name, objectGuid)
            trace("gathering node: %s (#%s) guid=%s", name, tostring(id), objectGuid)
        else
            Ledger.RecordAction(id, name)
        end
        Ledger.SetName(id, name)
        local tip, guid, kind = objectTooltip()
        trace("object loot: %s (#%s) tooltip=%s guid=%s type=%s", name, tostring(id), tostring(tip), tostring(guid), tostring(kind))
    end
    if actions[-1] then state.fishingAt = nil end

    for _, corpse in ipairs(newCorpses) do
        local name = Guid.ResolveName(corpse.guid, corpse.npcID)
        -- Only sample windows attributable to one corpse. Count each
        -- item key once, regardless of stack size or repeated slots.
        local observed, observedCoin
        if #newCorpses == 1 then
            observed, observedCoin = {}, 0
            for _, slot in ipairs(snap.slots) do
                if slot.guid ~= corpse.guid then
                    observed, observedCoin = nil, nil
                    break
                end
                if slot.kind == "coin" and observedCoin ~= nil then
                    if (slot.copper or 0) > 0 then observedCoin = observedCoin + slot.copper else observedCoin = nil end
                end
                if slot.itemKey then observed[slot.itemKey] = (observed[slot.itemKey] or 0) + (slot.qty or 1) end
            end
        end
        if IsInGroup and LL.Plain(IsInGroup()) == false and observed and observedCoin ~= nil then
            local complete = true
            for _, slot in ipairs(snap.slots) do
                if slot.kind ~= "coin" and (slot.kind ~= "item" or not slot.itemKey) then complete = false; break end
            end
            if complete then
                Ledger.RecordSoloSample(corpse.npcID, name, observed, observedCoin, snap.slots)
            end
        end
        Ledger.RecordKill(corpse.npcID, name, observed, observedCoin)
        trace("kill: %s (#%d) %s", tostring(name), corpse.npcID, corpse.guid)
    end
    trace("loot window: %d slot(s), %d new corpse(s)", num, #newCorpses)
    for _, s in ipairs(snap.slots) do
        trace("  slot %d %s %s x%s from #%s", s.slot, s.kind, tostring(s.name), tostring(s.qty or s.copper), tostring(s.npcID))
    end
end

local function queueSlot(s, now, tentative)
    if s.kind == "item" and s.itemKey then
        table.insert(state.pendingItems, { itemKey = s.itemKey, qty = s.qty, npcID = s.npcID, guid = s.guid, containerGuid = s.containerGuid, t = now, tentative = tentative })
        trace("pending item%s: %s x%d (#%s)", tentative and " (tentative)" or "", s.name or s.itemKey, s.qty or 1, tostring(s.npcID))
    elseif s.kind == "coin" and (s.copper or 0) > 0 then
        table.insert(state.pendingCoin, { copper = s.copper, npcID = s.npcID, containerGuid = s.containerGuid, t = now, tentative = tentative })
        trace("pending coin%s: %d (#%s)", tentative and " (tentative)" or "", s.copper, tostring(s.npcID))
    end
end

function Tracker.OnSlotCleared(slot)
    slot = LL.Plain(slot)
    local snap = state.snapshot
    local s = snap and type(slot) == "number" and snap.slots[slot]
    if not s or s.cleared then return end
    s.cleared = true
    queueSlot(s, LL.Clock(), false)
end

-- The client sometimes closes an auto-looted window without reporting any
-- slot as cleared. Whatever was still in it is queued tentatively so the
-- receipts that follow can still find their corpse; unused entries expire.
function Tracker.OnLootClosed()
    local snap = state.snapshot
    state.snapshot = nil
    local now = LL.Clock()
    if not snap then
        local used = state.usedItem
        -- Confirmed direct-receipt container on this client. Do not treat
        -- arbitrary bag uses (including vendor sales) as loot sources.
        if used and used.id == 4638 and used.guid and not used.consumptionChecked
            and now - used.t <= 1 then
            used.directClosedAt = now
            trace("direct container close: %s", tostring(used.name))
        end
        return
    end
    for _, s in ipairs(snap.slots) do
        if not s.cleared then
            s.cleared = true
            queueSlot(s, now, true)
        end
    end
end

-- ---------------------------------------------------------------------
-- Chat receipts
-- ---------------------------------------------------------------------

-- Group members: the client targets whatever you loot, so a member's
-- target at the moment their receipt arrives is the corpse it came from.
local function groupUnits()
    if IsInRaid and IsInRaid() then
        local n = GetNumGroupMembers and GetNumGroupMembers() or 40
        local units = {}
        for i = 1, n do units[#units + 1] = "raid" .. i end
        return units
    elseif IsInGroup and IsInGroup() then
        return { "party1", "party2", "party3", "party4" }
    end
    return {}
end

local function baseName(name)
    if type(name) ~= "string" then return nil end
    return string.match(name, "^([^%-]+)") or name
end

-- Returns npcID, guid of a dead creature a group member is targeting.
-- With playerName only that member is considered.
function Tracker.GuessCorpseFromGroup(playerName)
    local wanted = baseName(playerName)
    for _, unit in ipairs(groupUnits()) do
        local name = baseName(LL.Plain(UnitName(unit)))
        if name and (not wanted or name == wanted) then
            local target = unit .. "target"
            local guid = LL.Plain(UnitGUID(target))
            local npcID = Guid.NpcID(guid)
            if npcID and LL.Plain(UnitIsDead(target)) == true then
                return npcID, guid
            end
        end
    end
    return nil
end

local function recentCorpse(now, window)
    local last = state.lastCorpse
    if last and (now - last.t) <= window then return last.npcID end
    return nil
end

local function rollZone()
    local zone = GetRealZoneText and LL.Plain(GetRealZoneText())
    if type(zone) ~= "string" or zone == "" then return nil end
    LL.DB.rollZones = LL.DB.rollZones or {}
    local id = LL.DB.rollZones[zone]
    if not id then
        local nextID = -1000000000
        for _, existing in pairs(LL.DB.rollZones) do if existing <= nextID then nextID = existing - 1 end end
        id = nextID
        LL.DB.rollZones[zone] = id
    end
    LL.DB.npcNames[id] = zone
    return id
end

-- A party member can receive the same item from another corpse (or from
-- another personal loot allocation) before our own physical receipt. Do
-- not pop local pending slots for them. If a matching ordinary corpse
-- slot might actually have been cleared by shared loot, allow a brief
-- personal-receipt grace period, then let it expire rather than lending
-- stale evidence to a later window. Never challenge private sources.
local function noteCompetingReceipt(itemKey, now, otherGuid)
    purge(state.pendingItems, now)
    for _, entry in ipairs(state.pendingItems) do
        if entry.itemKey == itemKey and entry.npcID and entry.npcID > 0
            and (not otherGuid or not entry.guid or entry.guid == otherGuid) then
            if not entry.competingAt then
                entry.competingAt = now
                trace("group receipt overlaps local pending slot: %s source=%s (reserved for self)", itemKey, tostring(entry.npcID))
            end
        end
    end
end

local function attribute(itemKey, isRoll, now, kind, playerName, qty)
    if isRoll then return rollZone(), "roll zone" end
    if kind == "other" then
        local ok, npcID, guid = pcall(Tracker.GuessCorpseFromGroup, playerName)
        if not ok then npcID, guid = nil, nil end
        noteCompetingReceipt(itemKey, now, guid)
        if npcID then
            if guid then
                Guid.ResolveName(guid, npcID)
                state.lastCorpse = { npcID = npcID, guid = guid, t = now }
            end
            return npcID, "looter target"
        end
        return nil, "none"
    end
    local pending = popItem(itemKey, now, qty)
    if not pending and kind == "own" and not isRoll and state.snapshot then
        local match
        for _, slot in ipairs(state.snapshot.slots) do
            if (slot.containerGuid or slot.skinning or (slot.guid and slot.npcID and slot.npcID > 0))
                and not slot.cleared and slot.itemKey == itemKey and slot.qty == qty then
                if match then
                    match = nil
                    break -- ambiguous snapshot; do not guess
                end
                match = slot
            end
        end
        if match then
            match.cleared = true
            pending = match
            trace("receipt before slot clear: %s source=%s", itemKey, tostring(match.npcID))
        end
    end
    if pending and pending.npcID then return pending.npcID, "window" end
    if pending then return pending.npcID, "window" end
    return nil, "none"
end

Tracker._attribute = attribute

function Tracker.OnChatLoot(text, playerName)
    local kind, link, qty, player, isRoll = Tracker.ClassifyLootMessage(text)
    if not kind then trace("unmatched loot receipt: %s", tostring(LL.Plain(text))); return end
    local itemID, suffixID, name = Items.ParseLink(link)
    if not itemID then return end
    local itemKey = Items.Key(itemID, suffixID)
    if Ledger.IsFiltered(itemKey) then
        trace("ignored filtered item %s", name or itemKey)
        return
    end
    local now = LL.Clock()
    -- Roll announcements and subsequent physical receipts describe the
    -- same award. Match one receipt per winner/item, in either order.
    state.rollReceipts = state.rollReceipts or {}
    local winner = kind == "other" and (player or playerName or "") or "@self"
    local receipts = state.rollReceipts
    for i = #receipts, 1, -1 do
        if now - receipts[i].t > 3 then table.remove(receipts, i) end
    end
    if kind ~= "pendingOwn" then
        for i, prior in ipairs(receipts) do
            if prior.key == itemKey and prior.winner == winner and prior.roll ~= not not isRoll and prior.qty == qty then
                table.remove(receipts, i)
                if isRoll and prior.recorded then
                    local zoneID = rollZone()
                    if zoneID and prior.npcID ~= zoneID then
                        local moved = Ledger.MoveReceipt(prior.recorded, prior.npcID, zoneID, itemKey, qty, kind == "other", prior.guid)
                        trace("roll confirmed after physical receipt: %s source=%s reassigned=%s", name or itemKey, tostring(prior.npcID), tostring(moved))
                    end
                end
                trace("duplicate roll receipt ignored: %s (roll first=%s)", name or itemKey, tostring(prior.roll))
                return
            end
        end
        receipts[#receipts + 1] = {key=itemKey, winner=winner, roll=not not isRoll, qty=qty, t=now}
    end
    local npcID, how
    if kind == "pendingOwn" then
        local pending = popItem(itemKey, now, qty)
        if pending then
            npcID, how, kind = pending.npcID, "window", "own"
        else
            local quest = state.rewardQuest
            if quest and not state.merchantOpen and now - quest.t <= 1 then
                npcID, how, kind = quest.id, "quest reward", "own"
                if not quest.counted then
                    Ledger.RecordAction(quest.id, quest.name)
                    quest.counted = true
                end
            else
            local used = state.usedItem
            local scroll = used and used.comprehendAt and now - used.comprehendAt <= 2
                and not used.consumptionChecked and type(name) == "string" and name:match("^Scroll of ")
            if not scroll and (not used or not used.directClosedAt or now - used.directClosedAt > 1
                or now - used.t > 2 or used.id == itemID) then
                local q = state.questDialog
                if q and not state.merchantOpen then
                    q.receipts = q.receipts or {}
                    for i = #q.receipts, 1, -1 do
                        if now - q.receipts[i].t > 2 then table.remove(q.receipts, i) end
                    end
                    table.insert(q.receipts, {key=itemKey, name=name, link=link, qty=qty, t=now})
                    trace("buffered possible quest receipt: %s", name or itemKey)
                else
                    trace("unmatched item receipt: %s", tostring(LL.Plain(text)))
                end
                return
            end
            npcID, how, kind = -1000 - used.id, "direct container", "own"
            if not used.consumptionChecked then
                used.consumptionChecked = true
                local sourceName = used.name or ("Container " .. used.id)
                Ledger.RecordAction(npcID, sourceName)
                Ledger.SetName(npcID, sourceName)
                trace("direct container consumed GUID %s matched=%s", tostring(used.guid), tostring(Ledger.Consume(used.guid)))
                if scroll then
                    Ledger.RecordContainerSample(npcID, sourceName, {[itemKey]=qty})
                    trace("comprehend scroll sample: #%d", npcID)
                end
            end
            end
        end
    else
        npcID, how = attribute(itemKey, isRoll, now, kind, player or playerName, qty)
    end
    if kind == "own" then
        local before = how == "window" and now - (state.bagBeforeAt or 0) < 15 and state.bagBefore or nil
        if how == "direct container" then before = state.usedItem.before end
        local guid = matchNewGuid(itemKey, qty, before)
        local receipt = Ledger.RecordItem(npcID, itemKey, name, link, qty, guid)
        if receipt and not guid and before then
            state.guidPending = state.guidPending or {}
            local pending = {key=itemKey, npcID=npcID, before=before, receipt=receipt, qty=qty, expires=now+2}
            if how == "direct container" then
                pending.directUse = state.usedItem
                pending.windowBaseline = state.bagBefore
            end
            table.insert(state.guidPending, pending)
            if C_Timer and C_Timer.After then
                for _, delay in ipairs({0.2, 0.5, 1, 2}) do
                    C_Timer.After(delay, function() Tracker.ResolvePendingGuids("timer") end)
                end
            end
        end
        trace("tracked item GUID: %s", tostring(guid))
        if npcID == -1 then Ledger.SetName(-1, "Fishing") end
        if kind ~= "pendingOwn" and not isRoll then
            local prior = receipts[#receipts]
            if prior and prior.key == itemKey and prior.winner == winner and not prior.roll then
                prior.npcID, prior.recorded = npcID, receipt
                prior.guid = guid
            end
        end
        trace("you: %s x%d -> #%s (%s)", name or itemKey, qty, tostring(npcID), how)
        if receipt and not npcID then Tracker.CaptureOtherLoot(name or itemKey, qty) end
    else
        local receipt = Ledger.RecordUnclaimed(npcID, itemKey, name, link, qty)
        if not isRoll then
            local prior = receipts[#receipts]
            if prior and prior.key == itemKey and prior.winner == winner and not prior.roll then
                prior.npcID, prior.recorded = npcID, receipt
            end
        end
        trace("%s: %s x%d -> #%s (%s)", tostring(player), name or itemKey, qty, tostring(npcID), how)
    end
end

function Tracker.OnChatMoney(text)
    local copper, isSplit = Tracker.ParseMoneyMessage(text)
    if not copper or copper <= 0 then return end
    local now = LL.Clock()
    local pending = popCoin(copper, now, isSplit)
    local npcID, how = pending and pending.npcID or nil, "window"
    if not npcID and isSplit then
        npcID = Tracker.GuessCorpseFromGroup(nil)
        how = "group member target"
        if not npcID then
            npcID = rollZone()
            how = "group loot zone"
        end
    end
    Ledger.RecordCoin(npcID, copper)
    trace("coin: %d -> #%s (%s)", copper, tostring(npcID), npcID and how or "none")
    if not npcID then Tracker.CaptureOtherLoot("Copper", copper) end
end

-- ---------------------------------------------------------------------
-- Wiring
-- ---------------------------------------------------------------------

Tracker.CompilePatterns()

LL.RegisterEvent("LOOT_READY", function() trace("event LOOT_READY"); Tracker.OnLootReady() end)
LL.RegisterEvent("LOOT_OPENED", function() trace("event LOOT_OPENED"); Tracker.OnLootReady(true) end)
LL.RegisterEvent("LOOT_SLOT_CLEARED", function(_, slot) trace("event LOOT_SLOT_CLEARED %s", tostring(LL.Plain(slot))); Tracker.OnSlotCleared(slot) end)
LL.RegisterEvent("LOOT_CLOSED", function() trace("event LOOT_CLOSED"); Tracker.OnLootClosed() end)
LL.RegisterEvent("CHAT_MSG_LOOT", function(_, text, playerName) trace("event CHAT_MSG_LOOT: %s", tostring(LL.Plain(text))); Tracker.OnChatLoot(text, playerName) end)
LL.RegisterEvent("CHAT_MSG_MONEY", function(_, text) trace("event CHAT_MSG_MONEY: %s", tostring(LL.Plain(text))); Tracker.OnChatMoney(text) end)

LL.RegisterEvent("PLAYER_TARGET_CHANGED", function() lastTargetDiagnostic = nil; Guid.LearnUnit("target") end)

local lastMouseover = 0
LL.RegisterEvent("UPDATE_MOUSEOVER_UNIT", function()
    local now = LL.Clock()
    if now - lastMouseover < MOUSEOVER_THROTTLE then return end
    lastMouseover = now
    Guid.LearnUnit("mouseover")
end)

-- Global strings can be replaced by localisation addons that load after us.
LL.RegisterEvent("PLAYER_LOGIN", function() Tracker.CompilePatterns() end)

-- Optional events vary by client. Keep unsupported registrations isolated.
local function optional(event, fn) pcall(LL.RegisterEvent, event, fn) end

-- Quest identity is captured at turn-in, not from the subsequent dialogue.
optional("QUEST_COMPLETE", function()
    local id = GetQuestID and LL.Plain(GetQuestID())
    state.rewardQuest = nil
    state.questDialog = type(id) == "number" and id > 0 and {id=id, receipts={}} or nil
end)
optional("QUEST_FINISHED", function() state.questDialog = nil end)
optional("MERCHANT_SHOW", function() state.merchantOpen = true; state.rewardQuest = nil; state.questDialog = nil end)
optional("MERCHANT_CLOSED", function() state.merchantOpen = false end)
optional("QUEST_TURNED_IN", function(_, questID, xp, money)
    questID, money = tonumber(LL.Plain(questID)), tonumber(LL.Plain(money)) or 0
    if not questID or questID <= 0 then return end
    local id = -questID - 0.75
    local title = GetTitleText and LL.Plain(GetTitleText())
    local current = GetQuestID and LL.Plain(GetQuestID())
    local name = current == questID and type(title) == "string" and title ~= "" and title or ("Quest #" .. questID)
    local quest = {id=id, name=name, t=LL.Clock(), counted=true}
    state.rewardQuest = quest
    local dialog = state.questDialog
    state.questDialog = nil
    -- Count the quest completion itself, including XP-only and no-item
    -- rewards. Subsequent item receipts must not increment it again.
    Ledger.RecordAction(id, name)
    if money > 0 then
        Ledger.RecordCoin(id, money)
    end
    if dialog and dialog.id == questID and not state.merchantOpen then
        for _, receipt in ipairs(dialog.receipts) do
            if quest.t - receipt.t <= 2 then
                if not quest.counted then
                    Ledger.RecordAction(id, name)
                    quest.counted = true
                end
                Ledger.RecordItem(id, receipt.key, receipt.name, receipt.link, receipt.qty)
                trace("confirmed buffered quest receipt: %s x%d -> #%s", receipt.name or receipt.key, receipt.qty, tostring(id))
            end
        end
    end
    trace("quest reward context: %s id=%s money=%s", name, tostring(questID), tostring(money))
end)

-- Establish quest reward event ordering and available identity before attribution.
for _, event in ipairs({"QUEST_COMPLETE", "QUEST_FINISHED", "QUEST_TURNED_IN", "QUEST_DETAIL", "MERCHANT_SHOW", "MERCHANT_CLOSED"}) do
    optional(event, function(ev, ...)
        local parts = {}
        for i = 1, select("#", ...) do
            parts[i] = tostring(LL.Plain(select(i, ...)))
        end
        local function probe(fn)
            if not fn then return nil end
            local ok, value = pcall(function() return LL.Plain(fn()) end)
            if ok then return value end
        end
        trace("%s args=%s questID=%s title=%s rewardMoney=%s", ev, table.concat(parts, " | "),
            tostring(probe(GetQuestID)), tostring(probe(GetTitleText)), tostring(probe(GetRewardMoney)))
    end)
end

-- Diagnose reset notifications before using them to split dungeon records.
optional("CHAT_MSG_SYSTEM", function(_, message)
    local plain = LL.Plain(message)
    trace("CHAT_MSG_SYSTEM: %s", tostring(plain))
    if type(plain) ~= "string" then return end
    local label = plain:match("^(.+) has been reset%.$")
    if label then
        local status, finished = LL.Ledger.OnDungeonReset(label)
        trace("dungeon reset: label=%s status=%s finished=%s", label, tostring(status), tostring(finished))
    end
end)
optional("INSTANCE_RESET", function(_, ...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[i] = tostring(LL.Plain(select(i, ...)))
    end
    trace("INSTANCE_RESET: %s", table.concat(parts, " | "))
end)
optional("INSTANCE_RESET_FAILED", function(_, ...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[i] = tostring(LL.Plain(select(i, ...)))
    end
    trace("INSTANCE_RESET_FAILED: %s", table.concat(parts, " | "))
end)
optional("PLAYER_ENTERING_WORLD", function()
    local name, kind, _, _, _, _, _, mapID = GetInstanceInfo()
    state.objectOpening = nil
    state.gather = nil
    trace("instance transition: %s | %s | map=%s", tostring(LL.Plain(name)), tostring(LL.Plain(kind)), tostring(LL.Plain(mapID)))
end)

optional("BAG_UPDATE_DELAYED", function() Tracker.ResolvePendingGuids("BAG_UPDATE_DELAYED") end)
for _, event in ipairs({"UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP"}) do
    optional(event, function(ev, unit, cast, spell)
        if LL.Plain(unit) ~= "player" then return end
        spell = LL.Plain(spell)
        local name = C_Spell and C_Spell.GetSpellName and LL.Plain(C_Spell.GetSpellName(spell))
        local mining = spell == 2575 or name == "Mining"
        local herbalism = spell == 2366 or name == "Herbalism"
        trace("%s spell=%s name=%s", ev, tostring(spell), tostring(name))
        if ev == "UNIT_SPELLCAST_START" or ev == "UNIT_SPELLCAST_CHANNEL_START" then
            state.objectOpening = nil
            if mining or herbalism or spell == 3365 or spell == 22810 or name == "Opening" or name == "Opening - No Text" then
                local tip, guid, kind = objectTooltip()
                if kind == 4 and tip then
                    state.objectOpening = {name=tip, guid=guid, cast=LL.Plain(cast), spell=spell, started=LL.Clock()}
                end
            end
        elseif ev == "UNIT_SPELLCAST_SUCCEEDED" then
            local opening = state.objectOpening
            if opening and opening.spell == spell and opening.cast == LL.Plain(cast) and LL.Clock()-opening.started <= 15 then
                opening.completed = LL.Clock()
            else
                state.objectOpening = nil
            end
        end
        if ev == "UNIT_SPELLCAST_SUCCEEDED" and (mining or herbalism) then
            state.gather = {at=LL.Clock(), fraction=mining and 0.375 or 0.625}
        elseif ev == "UNIT_SPELLCAST_START" or ev == "UNIT_SPELLCAST_CHANNEL_START" or ev == "UNIT_SPELLCAST_SUCCEEDED" then
            state.gather = nil
        end
        local used = state.usedItem
        if (name == "Comprehend Scroll" or spell == 1310030 or spell == 1309973) and used and used.id and used.name and used.name:match("^Scroll:") then
            if ev == "UNIT_SPELLCAST_START" and LL.Clock() - used.t <= 2 then
                used.comprehendSpell = spell
                used.comprehendAt = nil
                used.comprehendCast = LL.Plain(cast)
                used.comprehendStarted = LL.Clock()
            elseif ev == "UNIT_SPELLCAST_SUCCEEDED" and used.comprehendStarted
                and LL.Clock() - used.comprehendStarted <= 15 and used.comprehendSpell == spell and used.comprehendCast == LL.Plain(cast) then
                used.comprehendAt = LL.Clock()
            end
        end
        if ev == "UNIT_SPELLCAST_SUCCEEDED" and (spell == 8613 or name == "Skinning") then
            state.skinningAt = LL.Clock()
        elseif ev == "UNIT_SPELLCAST_START" or ev == "UNIT_SPELLCAST_SUCCEEDED" then
            state.skinningAt = nil
        end
        if ev ~= "UNIT_SPELLCAST_CHANNEL_STOP" then
            if spell == 13262 and state.usedItem and LL.Clock() - state.usedItem.t < 15 then
                local item = state.usedItem
                item.disenchant = true
                if ev == "UNIT_SPELLCAST_START" or not item.salvager then
                    item.salvager = "unknown"
                    local ok, status = pcall(function()
                        if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return "unknown" end
                        local aura = C_UnitAuras.GetPlayerAuraBySpellID(1283701)
                        if aura == nil then return "normal" end
                        local plain = LL.PlainTable(aura)
                        if plain and LL.Plain(plain.spellId) == 1283701 then return "boosted" end
                        return "unknown"
                    end)
                    if ok then item.salvager = status end
                    trace("disenchant cast: salvager=%s", item.salvager)
                end
            end
            if spell == 7620 or spell == 131474 or name == "Fishing" then state.fishingAt = LL.Clock()
            elseif ev == "UNIT_SPELLCAST_START" or ev == "UNIT_SPELLCAST_CHANNEL_START" then state.fishingAt = nil end
        end
    end)
end
for _, event in ipairs({"UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED"}) do
    optional(event, function(_, unit)
        if LL.Plain(unit) == "player" then state.gather = nil end
    end)
end
-- Diagnostic only: establish which death/empty-loot signals are available.
for _, event in ipairs({"UNIT_HEALTH", "UNIT_FLAGS", "UNIT_DIED", "PLAYER_KILLING_BLOW", "CHAT_MSG_COMBAT_XP_GAIN"}) do
    optional(event, function(ev, unit, ...)
        if not tracing then return end
        unit = LL.Plain(unit)
        if ev == "UNIT_HEALTH" or ev == "UNIT_FLAGS" then
            if unit ~= "target" then return end
            local ok, guid, dead = pcall(function() return LL.Plain(UnitGUID(unit)), LL.Plain(UnitIsDead(unit)) end)
            if ok and guid then
                local function probe(fn)
                    if not fn then return "unavailable" end
                    local success, value = pcall(function() return LL.Plain(fn(unit)) end)
                    return success and tostring(value) or "blocked"
                end
                local diagnostic = string.format("target=%s dead=%s tapDenied=%s tapped=%s tappedByPlayer=%s tappedByAllThreat=%s", tostring(guid), tostring(dead), probe(UnitIsTapDenied), probe(UnitIsTapped), probe(UnitIsTappedByPlayer), probe(UnitIsTappedByAllThreatList))
                if diagnostic ~= lastTargetDiagnostic then
                    lastTargetDiagnostic = diagnostic
                    trace("%s %s", ev, diagnostic)
                end
            end
        else
            trace("%s %s", ev, tostring(unit))
        end
    end)
end
-- Combat log registration is blocked by this client; retain corpse-based counting.
for _, event in ipairs({"START_LOOT_ROLL", "CANCEL_LOOT_ROLL", "LOOT_ROLLS_COMPLETE", "LOOT_HISTORY_ROLL_COMPLETE", "ITEM_PUSH"}) do
    optional(event, function(ev, ...) local args = {...}; local out = {}; for i = 1, #args do out[i] = tostring(LL.Plain(args[i])) end; trace("%s %s", ev, table.concat(out, " | ")) end)
end
if hooksecurefunc and C_Container and C_Container.UseContainerItem then
    hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
        bag, slot = LL.Plain(bag), LL.Plain(slot)
        if type(bag) ~= "number" or type(slot) ~= "number" then return end
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        info = ok and LL.PlainTable(info) or nil
        local id = info and LL.Plain(info.itemID)
        local link = info and LL.Plain(info.hyperlink)
        local guid
        if ItemLocation and C_Item and C_Item.GetItemGUID then
            local success, value = pcall(function() return C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot)) end)
            if success then guid = LL.Plain(value) end
        end
        local name = type(link) == "string" and link:match("%[(.-)%]") or nil
        if state.merchantOpen and guid and LL.Commerce and LL.Commerce.OnMerchantItemUse then
            local itemID, suffix = Items.ParseLink(link)
            if itemID then LL.Commerce.OnMerchantItemUse(guid, Items.Key(itemID, suffix)) end
        end
        Tracker.ResolvePendingGuids("item use")
        local now = LL.Clock()
        state.usedItems = state.usedItems or {}
        for key, prior in pairs(state.usedItems) do
            if now - prior.t >= 90 then state.usedItems[key] = nil end
        end
        state.usedItem = (guid and state.usedItems[guid]) or {id = id, name = name, guid = guid}
        state.usedItem.t = now
        if guid then state.usedItems[guid] = state.usedItem end
        if guid and (id == 4638 or (name and name:match("^Scroll:"))) then state.usedItem.before = bagSnapshot() end
        trace("UseContainerItem bag=%s slot=%s id=%s name=%s guid=%s", tostring(bag), tostring(slot), tostring(id), tostring(name), tostring(guid))
    end)
end
