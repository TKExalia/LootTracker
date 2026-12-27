-- Session: the live per-character tracking span and its archive.
--
-- The session lives in ForeverLedgerCharDB.session and survives /reload and
-- relog. Only logged-in time counts toward its clock: activeSeconds holds
-- the completed spans, lastResumeTime marks the start of the current one.

local _, LL = ...

local Session = {}
LL.Session = Session

local MAX_HISTORY = 100

local function newSession()
    local now = LL.Now()
    return {
        startTime = now,
        activeSeconds = 0,
        lastResumeTime = now,
        mobs = {},
        unattributed = { coin = 0, items = {}, unclaimed = {} },
    }
end

function Session.Get()
    return LL.CharDB.session
end

function Session.Start()
    LL.CharDB.session = newSession()
    LL.Fire("SESSION_CHANGED")
    LL.Fire("LEDGER_CHANGED")
    return LL.CharDB.session
end

function Session.Resume()
    local s = Session.Get()
    if not s then return Session.Start() end
    s.lastResumeTime = LL.Now()
    return s
end

function Session.Suspend()
    local s = Session.Get()
    if not s or not s.lastResumeTime then return end
    s.activeSeconds = (s.activeSeconds or 0) + math.max(0, LL.Now() - s.lastResumeTime)
    s.lastResumeTime = nil
end

function Session.GetActiveSeconds()
    local s = Session.Get()
    if not s then return 0 end
    local total = s.activeSeconds or 0
    if s.lastResumeTime then
        total = total + math.max(0, LL.Now() - s.lastResumeTime)
    end
    return total
end

-- Instance name when inside one, else the mob with the most kills.
function Session.LabelFor()
    local name, kind = GetInstanceInfo()
    name = LL.Plain(name)
    kind = LL.Plain(kind)
    if kind and kind ~= "none" and type(name) == "string" and name ~= "" then
        return name
    end
    local s = Session.Get()
    local best, bestKills = nil, 0
    if s then
        for npcID, rec in pairs(s.mobs) do
            if (rec.kills or 0) > bestKills and rec.name then
                best, bestKills = rec.name, rec.kills
            end
        end
    end
    return best or "Session"
end

local function topMobs(sections, n)
    local out = {}
    for i = 1, math.min(n, #sections) do
        local sec = sections[i]
        out[i] = { npcID = sec.npcID, name = sec.name, value = sec.value, kills = sec.kills }
    end
    return out
end

local function topItems(sections, n)
    local all = {}
    for _, sec in ipairs(sections) do
        for _, e in ipairs(sec.entries) do
            if e.kind == "item" and not e.unclaimed then
                local cur = all[e.itemKey]
                if not cur then
                    cur = { itemKey = e.itemKey, name = e.name, count = 0, value = 0 }
                    all[e.itemKey] = cur
                end
                cur.count = cur.count + e.count
                cur.value = cur.value + (e.value or 0)
            end
        end
    end
    local list = {}
    for _, v in pairs(all) do list[#list + 1] = v end
    table.sort(list, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        return a.name < b.name
    end)
    local out = {}
    for i = 1, math.min(n, #list) do out[i] = list[i] end
    return out
end

local function saveVendorAccounting(entry, totals)
    entry.vendorProceeds = totals.vendorProceeds
    entry.creditedVendorProceeds = totals.creditedVendorProceeds
    entry.grossVendorProceeds = totals.grossVendorProceeds
end

function Session.BuildHistoryEntry(label)
    local s = Session.Get()
    local totals = LL.Ledger.Totals("session")
    local entry = {
        label = label or Session.LabelFor(),
        customName = s.customName,
        startTime = s.startTime,
        endTime = LL.Now(),
        activeSeconds = Session.GetActiveSeconds(),
        kills = totals.kills,
        coin = totals.coin,
        itemValue = 0,
        topMobs = {},
        topItems = {},
    }
    if LL.Report then
        local report = LL.Report.Build("session")
        entry.itemValue = report.totals.itemValue or 0
        entry.coin = report.totals.coin or 0
        entry.grossTotal = report.totals.grossTotal
        -- Value-sorted view regardless of the user's current sort setting.
        local sections = {}
        entry.auctionSpent = report.totals.auctionSpent or 0
        entry.vendorSpent = report.totals.vendorSpent or 0
        saveVendorAccounting(entry, report.totals)
        for _, sec in ipairs(report.sections) do
            if not LL.Report.IsPurchaseCategory(sec.category) then sections[#sections+1] = sec end
        end
        table.sort(sections, function(a, b)
            if a.value ~= b.value then return a.value > b.value end
            return (a.kills or 0) > (b.kills or 0)
        end)
        entry.topMobs = topMobs(sections, 5)
        entry.topItems = topItems(sections, 10)
    else
        local sections = {}
        for npcID, rec in pairs(s.mobs) do
            if not LL.Ledger.IsPurchaseSource(npcID) then
                sections[#sections + 1] = { npcID = npcID, name = rec.name, value = rec.coin or 0, kills = rec.kills or 0, entries = {} }
            end
        end
        table.sort(sections, function(a, b)
            if a.kills ~= b.kills then return a.kills > b.kills end
            return a.value > b.value
        end)
        entry.topMobs = topMobs(sections, 5)
    end
    entry.grossTotal = entry.grossTotal or entry.itemValue + entry.coin
    entry.total = entry.grossTotal - (entry.auctionSpent or 0) - (entry.vendorSpent or 0)
    return entry
end

-- Older archives saved gross totals. Interpret them at display time, without
-- rewriting history or subtracting costs twice from newly archived records.
function Session.HistoryAuctionSpent(entry)
    if entry.auctionSpent ~= nil then return entry.auctionSpent end
    -- Pre-net combined archives omitted the cached expenditure field but
    -- retained the exact purchase records in their merged snapshot.
    local purchases = entry.snapshot and entry.snapshot.mobs and entry.snapshot.mobs[-8]
    local spent = 0
    for _, item in pairs(purchases and purchases.items or {}) do
        spent = spent + (item.purchaseCopper or 0)
    end
    return spent
end

-- Older cached summaries don't preserve the exact visible gross/credited
-- split. Keep their original valuation rather than guessing historic filters.
-- Detailed archive views always re-evaluate the snapshot in Report.Build.
function Session.HistoryVendorAdjustment(entry)
    if entry.vendorProceeds == nil or entry.creditedVendorProceeds == nil or entry.grossVendorProceeds == nil then return 0 end
    local amount = LL.DB.settings.countAllVendorSales == true and entry.grossVendorProceeds or entry.creditedVendorProceeds
    return amount-entry.vendorProceeds
end

function Session.HistoryTotal(entry)
    local total = entry.total or 0
    if entry.grossTotal == nil then total = total - Session.HistoryAuctionSpent(entry) end
    return total + Session.HistoryVendorAdjustment(entry)
end

-- Persistent per-character provenance; imported records retain their original IDs.
local function sources(record)
    if not record.sourceIDs then
        LL.CharDB.nextSessionSource = (LL.CharDB.nextSessionSource or 0) + 1
        record.sourceIDs = { [LL.CharDB.nextSessionSource] = true }
    end
    return record.sourceIDs
end

local function addSources(target, record)
    local ids = sources(record)
    for id in pairs(ids) do
        if target[id] then return false end
    end
    for id in pairs(ids) do target[id] = true end
    return true
end

function Session.CanMergeActive(record)
    if not record.snapshot or record.combined then return false end
    local active = sources(Session.Get())
    for id in pairs(sources(record)) do
        if active[id] then return false end
    end
    return true
end

function Session.MergeActive(selected, preserveGuids)
    local live = Session.Get()
    local ids, snapshots, seconds = {}, {}, 0
    for id in pairs(sources(live)) do ids[id] = true end
    for _, record in ipairs(Session.History()) do
        if selected[record] then
            if not record.snapshot or record.combined or not addSources(ids, record) then
                return nil, "Selected sessions overlap or are not eligible."
            end
            snapshots[#snapshots+1] = record.snapshot
            seconds = seconds + (record.activeSeconds or 0)
        end
    end
    if #snapshots == 0 then return nil, "Select at least one session." end
    LL.Ledger.MergeSnapshots(snapshots, live, preserveGuids)
    live.sourceIDs = ids
    live.activeSeconds = (live.activeSeconds or 0) + seconds
    LL.Fire("SESSION_CHANGED")
    LL.Fire("LEDGER_CHANGED")
    LL.Fire("HISTORY_CHANGED")
    return true
end

function Session.Restart(label, deferLimit)
    Session.Suspend()
    local entry = Session.BuildHistoryEntry(label)
    local s = Session.Get()
    -- The old live session is detached by Start; keep its complete data.
    entry.snapshot = {mobs = s.mobs, unattributed = s.unattributed}
    entry.sourceIDs = sources(s)
    table.insert(LL.CharDB.history, 1, entry)
    local limit = (LL.DB.settings and LL.DB.settings.sessionHistoryLimit) or MAX_HISTORY
    while not deferLimit and limit > 0 and #LL.CharDB.history > limit do
        table.remove(LL.CharDB.history)
    end
    Session.Start()
    LL.Fire("HISTORY_CHANGED")
    return entry
end

function Session.ResetSession()
    Session.Start()
end

function Session.History()
    return LL.CharDB.history
end

-- Combine only original archived records from a single scope. Combined
-- records cannot be selected as inputs, preventing overlapping aggregates.
function Session.CombineHistory(scope, selected)
    if scope ~= "session" and scope ~= "zone" then return nil end
    local history = scope == "zone" and LL.Ledger.ZoneHistory() or Session.History()
    local snapshots, seconds, first, last = {}, 0, nil, nil
    local ids, zones = {}, {}
    for _, record in ipairs(history) do
        if selected[record] and record.snapshot and not record.combined and not record.zoneMerged then
            if scope == "zone" then zones[#zones+1] = record end
            if scope == "session" and not addSources(ids, record) then
                LL.Print("Cannot combine overlapping sessions.")
                return nil
            end
            snapshots[#snapshots+1] = record.snapshot
            seconds = seconds + (record.activeSeconds or 0)
            first = math.min(first or record.startTime, record.startTime)
            last = math.max(last or record.endTime, record.endTime)
        end
    end
    if #snapshots < 2 then return nil end
    local entry = {
        label = "Combined (" .. #snapshots .. " records)",
        combined = true, finished = true, startTime = first, endTime = last,
        activeSeconds = seconds, snapshot = LL.Ledger.MergeSnapshots(snapshots),
    }
    if scope == "zone" then LL.Ledger.TrackZoneCombination(entry, zones) end
    local report = LL.Report.Build(scope, entry)
    entry.kills, entry.coin, entry.itemValue, entry.total =
        report.totals.kills, report.totals.coin, report.totals.itemValue, report.totals.total
    entry.grossTotal, entry.auctionSpent, entry.vendorSpent = report.totals.grossTotal, report.totals.auctionSpent, report.totals.vendorSpent
    saveVendorAccounting(entry, report.totals)
    local sections = {}
    for _, sec in ipairs(report.sections) do
        if not LL.Report.IsPurchaseCategory(sec.category) then sections[#sections+1] = sec end
    end
    entry.topMobs, entry.topItems = topMobs(sections, 5), topItems(sections, 10)
    table.insert(history, 1, entry)
    -- Do not evict originals merely because a combination was created.
    LL.Fire("HISTORY_CHANGED")
    return entry
end

function Session.DeleteHistory(index)
    table.remove(LL.CharDB.history, index)
    LL.Fire("HISTORY_CHANGED")
end

function Session.ClearHistory()
    LL.CharDB.history = {}
    LL.Fire("HISTORY_CHANGED")
end

LL.On("DB_READY", function()
    if not LL.CharDB.session then
        LL.CharDB.session = newSession()
    else
        LL.ApplyDefaults(LL.CharDB.session, { mobs = {}, unattributed = { coin = 0, items = {}, unclaimed = {} } })
    end
end)

-- Folds the running span into activeSeconds without changing the total,
-- so a reload that skips PLAYER_LOGOUT loses at most one heartbeat.
function Session.Heartbeat()
    local s = Session.Get()
    if not s or not s.lastResumeTime then return end
    local now = LL.Now()
    s.activeSeconds = (s.activeSeconds or 0) + math.max(0, now - s.lastResumeTime)
    s.lastResumeTime = now
end

-- Only explicit initial-login events rotate sessions; reloads and zoning do not.
local enteredWorld = false
function Session.OnEnteringWorld(initialLogin, reloadingUI)
    if enteredWorld then return end
    enteredWorld = true
    if LL.Plain(initialLogin) ~= true or LL.Plain(reloadingUI) == true or LL.DB.settings.newSessionOnLogin == false then return end
    local old = Session.Get()
    if not old then return end
    local other = old.unattributed or {}
    if not next(old.mobs or {}) and not next(other.items or {}) and not next(other.unclaimed or {}) and (other.coin or 0) == 0 then
        Session.Start()
        return
    end
    local entry = Session.Restart(nil, true)
    Session.pendingLoginArchive = entry
    Session.pendingLoginConsumed = {}
    local live = Session.Get()
    local function trim()
        Session.pendingLoginArchive = nil
        Session.pendingLoginConsumed = nil
        local limit = LL.DB.settings.sessionHistoryLimit or MAX_HISTORY
        local history = Session.History()
        while limit > 0 and #history > limit do table.remove(history) end
        LL.Fire("HISTORY_CHANGED")
    end
    local function accept()
        if Session.Get() == live and Session.MergeActive({[entry]=true}, true) then
            local consumed = Session.pendingLoginConsumed
            Session.pendingLoginArchive = nil
            for guid in pairs(consumed) do LL.Ledger.Consume(guid) end
            live.startTime = entry.startTime
            live.customName = entry.customName
            for i, record in ipairs(Session.History()) do
                if record == entry then Session.DeleteHistory(i); break end
            end
        end
        trim()
    end
    if LL.Widgets and LL.Widgets.Confirm then
        LL.Widgets.Confirm("LOGIN_SESSION", "Continue your previous loot session?", accept, trim)
    else trim() end
end
LL.RegisterEvent("PLAYER_ENTERING_WORLD", Session.OnEnteringWorld)

LL.RegisterEvent("PLAYER_LOGIN", function()
    Session.Resume()
    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(30, Session.Heartbeat)
    end
end)

LL.RegisterEvent("PLAYER_LOGOUT", function()
    Session.Suspend()
end)
