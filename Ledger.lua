-- Ledger: the per-mob drop records.
--
-- Two scopes share one shape: "alltime" is ForeverLedgerDB (account-wide),
-- "session" is ForeverLedgerCharDB.session. Every record call writes both.
-- Each scope holds mobs[npcID] plus an `unattributed` bucket for loot
-- that had no corpse behind it (chests, nodes, fishing, roll wins long
-- after the window closed). Totals are derived from those, so resetting
-- one mob never leaves the totals out of step with the sections.

local _, LL = ...

local Ledger = {}
LL.Ledger = Ledger

local function newMob(name)
    return { name = name, kills = 0, coin = 0, items = {}, unclaimed = {}, lastUpdate = 0 }
end

local function empty()
    return { mobs = {}, unattributed = { coin = 0, items = {}, unclaimed = {} } }
end

local hourCache, hourList
local function invalidateHour()
    hourCache, hourList = nil, nil
end

local function recent()
    local db = LL.CharDB
    db.recentLoot = db.recentLoot or {}
    db.recentStart = db.recentStart or LL.Now()
    local cutoff = LL.Now() - 3600
    -- Remove expired buckets in a single compaction (table.remove(1)
    -- repeatedly shifts the entire history for every expired entry).
    local list = db.recentLoot
    local expired = 0
    while list[expired + 1] and list[expired + 1].time <= cutoff do
        expired = expired + 1
    end
    if expired > 0 then
        invalidateHour()
        local remaining = #list - expired
        for i = 1, remaining do list[i] = list[i + expired] end
        for i = remaining + 1, #list do list[i] = nil end
    end
    return db.recentLoot
end

local function pauseZone(z)
    if z and z.lastResumeTime then
        z.activeSeconds = (z.activeSeconds or 0) + math.max(0, LL.Now() - z.lastResumeTime)
        z.lastResumeTime = nil
    end
end

local function zoneSeconds(z)
    return (z.activeSeconds or 0) + (z.lastResumeTime and math.max(0, LL.Now() - z.lastResumeTime) or 0)
end

local function populated(z)
    return z and (next(z.mobs) ~= nil or (z.unattributed.coin or 0) > 0
        or next(z.unattributed.items or {}) ~= nil or next(z.unattributed.unclaimed or {}) ~= nil)
end

local function archiveZone(z)
    if not z then return end
    pauseZone(z)
    if not populated(z) then return end
    local history = LL.CharDB.zoneHistory or {}
    LL.CharDB.zoneHistory = history
    local entry = {label=z.label, customName=z.customName, key=z.key, inside=z.inside, startTime=z.startTime,
        endTime=LL.Now(), activeSeconds=z.activeSeconds or 0,
        snapshot={mobs=z.mobs, unattributed=z.unattributed}}
    table.insert(history, 1, entry)
    local limit = (LL.DB.settings and LL.DB.settings.zoneHistoryLimit) or 100
    while limit > 0 and #history > limit do table.remove(history) end
    return entry
end

-- Once a visit enters live tracking, other archives containing that visit
-- must remain view-only, even after leaving and re-entering the zone.
local function retireZoneSources(history, ids)
    for _, record in ipairs(history) do
        if record.zoneSourceID and ids[record.zoneSourceID] then
            record.zoneMerged, record.finished = true, true
        elseif record.zoneSourceIDs then
            for id in pairs(record.zoneSourceIDs) do
                if ids[id] then record.zoneMerged = true; break end
            end
        end
    end
end

local function zone()
    local name, kind, _, _, _, _, _, instanceID = GetInstanceInfo()
    name, kind, instanceID = LL.Plain(name), LL.Plain(kind), LL.Plain(instanceID)
    local inside = kind and kind ~= "none"
    local label = inside and name or LL.Plain(GetRealZoneText())
    local db = LL.CharDB
    if not label or label == "" then return db.zoneLoot end
    -- GetInstanceInfo's instanceID is a map ID, not a unique run ID.
    local key = tostring(kind) .. ":" .. tostring(instanceID) .. ":" .. label
    local z = db.zoneLoot
    if z and z.activeSeconds == nil then
        z.activeSeconds = math.max(0, LL.Now() - (z.startTime or LL.Now()))
    end
    if not z or z.key ~= key then
        archiveZone(z)
        local history = db.zoneHistory or {}
        db.zoneHistory = history
        local previous
        if inside and LL.DB.settings.separateDungeonRuns == false then
            for i, entry in ipairs(history) do
                if entry.key == key and not entry.finished then
                    previous = table.remove(history, i)
                    if previous.zoneSourceID then retireZoneSources(history, {[previous.zoneSourceID]=true}) end
                    break
                end
            end
        end
        z = previous and previous.snapshot or empty()
        z.key, z.label, z.inside = key, label, inside
        z.customName = previous and previous.customName or nil
        z.startTime = previous and previous.startTime or LL.Now()
        z.activeSeconds = previous and previous.activeSeconds or 0
        db.zoneLoot = z
        local candidate = history[1]
        if not previous and candidate and candidate.key == key and not candidate.finished
            and not candidate.combined and candidate.snapshot and populated(candidate.snapshot)
            and not candidate.resumeDeclined then
            if LL.DB.settings.autoMergeZoneSessions ~= false then
                -- Accept the same eligible fragment as the existing popup.
                -- zoneLoot already points to z, so the merge's zone() lookup
                -- cannot trigger another transition.
                Ledger.ResumeZone(z, candidate)
            else
                LL.Fire("ZONE_RESUME_AVAILABLE", z, candidate)
            end
        end
    end
    z.lastResumeTime = z.lastResumeTime or LL.Now()
    return z
end

local function displayZone()
    local z = zone()
    if populated(z) or (z and (z.showEmpty or (z.inside and LL.DB.settings.separateDungeonRuns ~= false))) then return z end
    for _, previous in ipairs(LL.CharDB.zoneHistory or {}) do
        if previous.snapshot and not previous.combined and not previous.zoneMerged and populated(previous.snapshot) then
            return previous.snapshot, previous
        end
    end
    return z
end

function Ledger.ZoneRenameTarget()
    local z, previous = displayZone()
    return previous or z
end

function Ledger.Zone()
    local z, previous = displayZone()
    if previous then
        -- Display metadata without mutating the archived snapshot.
        return setmetatable({label=previous.label, customName=previous.customName,
            activeSeconds=previous.activeSeconds}, {__index=z})
    end
    return z
end

function Ledger.OnDungeonReset(label)
    if not LL.CharDB or LL.DB.settings.separateDungeonRuns == false then return "disabled", 0 end
    local finished = 0
    -- Finish every resumable record for this dungeon, not unrelated maps.
    for _, entry in ipairs(LL.CharDB.zoneHistory or {}) do
        if entry.inside and entry.label == label and not entry.finished then
            entry.finished = true
            finished = finished + 1
        end
    end
    local z = LL.CharDB.zoneLoot
    if z and z.inside and z.label == label then
        local entry = archiveZone(z)
        if entry then entry.finished = true; finished = finished + 1 end
        LL.CharDB.zoneLoot = nil
    end
    LL.Fire("LEDGER_CHANGED")
    return "enabled", finished
end

-- Only same-location combinations need persistent visit IDs. Mixed routes
-- and legacy combinations have no verified merge target.
function Ledger.TrackZoneCombination(entry, records)
    local key = records[1].key
    if not key then return end
    for _, record in ipairs(records) do
        if record.key ~= key then return end
    end
    entry.zoneMergeKey, entry.zoneSourceIDs = key, {}
    for _, record in ipairs(records) do
        if not record.zoneSourceID then
            LL.CharDB.nextZoneSource = (LL.CharDB.nextZoneSource or 0) + 1
            record.zoneSourceID = LL.CharDB.nextZoneSource
        end
        entry.zoneSourceIDs[record.zoneSourceID] = true
    end
end

-- Move archived fragments into the actual live zone, never the display fallback.
function Ledger.CanMergeZone(record)
    local live = LL.CharDB.zoneLoot
    if not live or not live.key or not record.snapshot or record.zoneMerged then return false end
    if record.combined then
        return record.zoneMergeKey == live.key and record.zoneSourceIDs and next(record.zoneSourceIDs) ~= nil
    end
    return record.key == live.key
end

function Ledger.MergeActiveZone(selected)
    local live = zone()
    local history = Ledger.ZoneHistory()
    local snapshots, indices, seconds = {}, {}, 0
    local ids = {}
    local first = live and live.startTime
    for i, record in ipairs(history) do
        if selected[record] then
            if not Ledger.CanMergeZone(record) then return nil, "Select records from the current zone or dungeon." end
            if record.zoneSourceID then
                if ids[record.zoneSourceID] then return nil, "Selected zone records overlap." end
                ids[record.zoneSourceID] = true
            elseif record.combined then
                for id in pairs(record.zoneSourceIDs) do
                    if ids[id] then return nil, "Selected zone records overlap." end
                    ids[id] = true
                end
            end
            snapshots[#snapshots+1] = record.snapshot
            indices[#indices+1] = i
            seconds = seconds + (record.activeSeconds or 0)
            first = math.min(first or record.startTime, record.startTime)
        end
    end
    if #snapshots == 0 then return nil, "Select at least one record." end
    Ledger.MergeSnapshots(snapshots, live)
    live.activeSeconds = (live.activeSeconds or 0) + seconds
    live.startTime = first
    -- Consume originals so a later merge or automatic resume cannot count them twice.
    for i = #indices, 1, -1 do table.remove(history, indices[i]) end
    if next(ids) then retireZoneSources(history, ids) end
    LL.Fire("LEDGER_CHANGED")
    LL.Fire("HISTORY_CHANGED")
    return true
end

function Ledger.DeclineZoneResume(live, record)
    if LL.CharDB.zoneLoot == live and Ledger.CanMergeZone(record) then
        record.resumeDeclined = true
        live.showEmpty = true
        LL.Fire("LEDGER_CHANGED")
    end
end

function Ledger.ResumeZone(live, record)
    if LL.CharDB.zoneLoot ~= live or not Ledger.CanMergeZone(record) or record.finished then return end
    return Ledger.MergeActiveZone({[record]=true})
end

function Ledger.ZoneHistory()
    return LL.CharDB.zoneHistory or {}
end

LL.RegisterEvent("PLAYER_LOGOUT", function()
    if LL.CharDB then pauseZone(LL.CharDB.zoneLoot) end
end)

local function characterLifetime()
    LL.CharDB.lifetime = LL.CharDB.lifetime or empty()
    return LL.CharDB.lifetime
end

local function scopes()
    invalidateHour()
    local bucket = empty()
    bucket.time = LL.Now()
    local list = recent()
    list[#list + 1] = bucket
    return LL.DB, LL.CharDB.session, zone() or empty(), bucket, characterLifetime()
end

-- Permanent zone aggregates, independent of editable run history.
local function zoneLifetime(db, z)
    if not z or not z.key then return nil end
    db.zoneLifetime = db.zoneLifetime or {}
    local record = db.zoneLifetime[z.key]
    if not record then
        record = empty()
        record.label = z.label
        record.permanentZone = true
        db.zoneLifetime[z.key] = record
    end
    return record
end

local function creatureScopes(npcID)
    local out = { scopes() }
    if type(npcID) == "number" and npcID > 0 then
        local z = out[3]
        local account = zoneLifetime(LL.DB,z)
        local character = zoneLifetime(LL.CharDB,z)
        if account then out[#out+1] = account end
        if character then out[#out+1] = character end
    end
    return out
end

function Ledger.BestiaryZones(scope)
    local db = scope == "characterLifetime" and LL.CharDB or LL.DB
    return db.zoneLifetime or {}
end

-- Location knowledge is account-wide and contains IDs only, never loot totals.
local function learnLocations(z, snapshot)
    if not z or not z.key or not snapshot then return end
    LL.DB.npcZones = LL.DB.npcZones or {}
    local record = LL.DB.npcZones[z.key]
    for id, mob in pairs(snapshot.mobs or {}) do
        if type(id) == "number" and id > 0 and (mob.kills or 0) > 0 then
            if not record then
                record = {label=z.label, mobs={}}
                LL.DB.npcZones[z.key] = record
            end
            record.mobs[id] = true
        end
    end
end

function Ledger.BestiaryLocations()
    -- Idempotent union: overlapping archives and permanent records cannot
    -- duplicate statistics. Import on each character as it becomes available.
    for key, record in pairs(LL.DB.zoneLifetime or {}) do
        learnLocations({key=key,label=record.label},record)
    end
    for key, record in pairs(LL.CharDB.zoneLifetime or {}) do
        learnLocations({key=key,label=record.label},record)
    end
    for _, record in ipairs(LL.CharDB.zoneHistory or {}) do
        learnLocations(record,record.snapshot)
    end
    learnLocations(LL.CharDB.zoneLoot,LL.CharDB.zoneLoot)
    return LL.DB.npcZones or {}
end

LL.RegisterEvent("PLAYER_LOGIN",function()
    if LL.DB and LL.CharDB then Ledger.BestiaryLocations() end
end)

function Ledger.CurrentZoneKey()
    local z = zone()
    return z and z.key
end

local function allScopes(includeLifetime)
    local out = { LL.DB, LL.CharDB.session, zone() or empty() }
    for _, bucket in ipairs(recent()) do out[#out + 1] = bucket end
    if includeLifetime then out[#out + 1] = characterLifetime() end
    return out
end

local function guidQuantity(value)
    if value == true then return 1 end
    return type(value) == "number" and value > 0 and value or 0
end

local function addGuid(entry, guid, qty)
    entry.guids = entry.guids or {}
    local total = guidQuantity(entry.guids[guid]) + qty
    entry.guids[guid] = total == 1 and true or total
end

local function subtractGuid(entry, guid, qty)
    local remaining = guidQuantity(entry.guids[guid]) - qty
    entry.guids[guid] = remaining > 1 and remaining or remaining == 1 and true or nil
end

-- Node identities are observations, not inventory GUIDs. Union them even
-- for detached reports and historical merges so a multi-tap vein is one node.
local function addNode(rec, guid)
    rec.nodeGuids = rec.nodeGuids or {}
    if not rec.nodeGuids[guid] then
        rec.nodeGuids[guid] = true
        rec.nodeCount = (rec.nodeCount or 0) + 1
    end
end

local function merge(dst, src, preserveGuids)
    for guid in pairs(src.nodeGuids or {}) do addNode(dst, guid) end
    for _, field in ipairs({"kills", "coin", "actions", "dropSamples", "coinSamples", "coinHits", "coinObserved"}) do
        if src[field] then dst[field] = (dst[field] or 0) + src[field] end
    end
    if src.coinMin then dst.coinMin = math.min(dst.coinMin or src.coinMin, src.coinMin) end
    if src.coinMax then dst.coinMax = math.max(dst.coinMax or src.coinMax, src.coinMax) end
    if src.dropHits then
        dst.dropHits = dst.dropHits or {}
        for key, count in pairs(src.dropHits) do
            dst.dropHits[key] = (dst.dropHits[key] or 0) + count
        end
    end
    if src.quantitySamples then
        dst.quantitySamples = (dst.quantitySamples or 0) + src.quantitySamples
        dst.quantityHits = dst.quantityHits or {}
        dst.dropQuantity = dst.dropQuantity or {}
        for key, count in pairs(src.quantityHits or {}) do
            dst.quantityHits[key] = (dst.quantityHits[key] or 0) + count
        end
        for key, count in pairs(src.dropQuantity or {}) do
            dst.dropQuantity[key] = (dst.dropQuantity[key] or 0) + count
        end
    end
    for _, field in ipairs({"quantityMin", "quantityMax"}) do
        if src[field] then
            dst[field] = dst[field] or {}
            local combine = field == "quantityMin" and math.min or math.max
            for key, qty in pairs(src[field]) do
                dst[field][key] = combine(dst[field][key] or qty, qty)
            end
        end
    end
    dst.name = src.name or dst.name
    dst.lastUpdate = math.max(dst.lastUpdate or 0, src.lastUpdate or 0)
    for _, field in ipairs({"items", "unclaimed"}) do
        dst[field] = dst[field] or {}
        for key, item in pairs(src[field] or {}) do
            local e = dst[field][key] or {count=0, consumed=0}
            e.name, e.link = item.name or e.name, item.link or e.link
            e.count = e.count + item.count
            e.consumed = (e.consumed or 0) + (item.consumed or 0)
            if item.purchaseCopper ~= nil then
                e.purchaseCopper = (e.purchaseCopper or 0) + item.purchaseCopper
            end
            if item.saleCopper ~= nil then
                e.saleCopper = (e.saleCopper or 0) + item.saleCopper
                e.creditedCopper = (e.creditedCopper or 0) + (item.creditedCopper or 0)
                e.creditedQty = (e.creditedQty or 0) + (item.creditedQty or 0)
            end
            if preserveGuids and field == "items" and item.guids then
                e.guids = e.guids or {}
                for guid, quantity in pairs(item.guids) do
                    -- The same GUID can receive additional units of a stack.
                    local n = guidQuantity(quantity)
                    if n > 0 then addGuid(e, guid, n) end
                end
            end
            dst[field][key] = e
        end
    end
end

-- Build a detached aggregate without modifying any tracking scope.
function Ledger.MergeSnapshots(snapshots, destination, preserveGuids)
    local out = destination or empty()
    for _, snapshot in ipairs(snapshots) do
        merge(out.unattributed, snapshot.unattributed, preserveGuids)
        for id, rec in pairs(snapshot.mobs) do
            out.mobs[id] = out.mobs[id] or {}
            merge(out.mobs[id], rec, preserveGuids)
        end
    end
    return out
end

local function scopeTable(scope)
    if scope == "characterLifetime" then return characterLifetime() end
    if scope == "accountLifetime" then return LL.DB end
    if scope == "session" then return LL.CharDB.session end
    if scope == "alltime" and LL.DB.settings.characterLifetime then return characterLifetime() end
    if scope == "zone" then return displayZone() or empty() end
    if scope == "hour" then
        local list = recent()
        if hourCache and hourList == list then return hourCache end
        local out = Ledger.MergeSnapshots(list)
        hourCache, hourList = out, list
        return out
    end
    return LL.DB
end

function Ledger.ScopeSeconds(scope)
    if scope == "zone" then
        local z, previous = displayZone()
        return previous and (previous.activeSeconds or 0) or (z and zoneSeconds(z) or 0)
    elseif scope == "hour" then
        recent()
        return math.min(3600, math.max(0, LL.Now() - LL.CharDB.recentStart))
    end
    return LL.Session.GetActiveSeconds()
end

for _, event in ipairs({"PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA"}) do
    LL.RegisterEvent(event, function()
        if LL.CharDB then zone(); LL.Fire("LEDGER_CHANGED") end
    end)
end

local function mobIn(container, npcID, name)
    local rec = container.mobs[npcID]
    if not rec then
        rec = newMob(name or (LL.Guid and LL.Guid.CachedName(npcID)) or nil)
        container.mobs[npcID] = rec
    elseif not rec.name and name then
        rec.name = name
    end
    rec.lastUpdate = LL.Now()
    return rec
end

local function addItem(list, itemKey, name, link, qty)
    local entry = list[itemKey]
    if not entry then
        entry = { name = name, link = link, count = 0 }
        list[itemKey] = entry
    end
    if not entry.link and link then entry.link = link end
    entry.count = entry.count + (qty or 1)
end

-- Read-only snapshot for consumers that need several fields of one scope.
function Ledger.Snapshot(scope)
    return scopeTable(scope)
end

function Ledger.Mobs(scope)
    return scopeTable(scope).mobs
end

function Ledger.Unattributed(scope)
    return scopeTable(scope).unattributed
end

local function recordObservedItems(rec, observedItems)
    if observedItems then
        rec.dropSamples = (rec.dropSamples or 0) + 1
        rec.dropHits = rec.dropHits or {}
        rec.quantitySamples = (rec.quantitySamples or 0) + 1
        rec.quantityHits = rec.quantityHits or {}
        rec.dropQuantity = rec.dropQuantity or {}
        rec.quantityMin = rec.quantityMin or {}
        rec.quantityMax = rec.quantityMax or {}
        for key, qty in pairs(observedItems) do
            rec.quantityMin[key] = math.min(rec.quantityMin[key] or qty, qty)
            rec.quantityMax[key] = math.max(rec.quantityMax[key] or qty, qty)
            rec.quantityHits[key] = (rec.quantityHits[key] or 0) + 1
            rec.dropQuantity[key] = (rec.dropQuantity[key] or 0) + qty
            rec.dropHits[key] = (rec.dropHits[key] or 0) + 1
        end
    end
end

-- Farming samples are independent of personal earnings and inventory.
-- Only complete, positively attributed solo windows enter this dataset.
function Ledger.RecordSoloSample(npcID, name, observedItems, observedCoin, slots)
    if not observedItems or observedCoin == nil or not LL.DB or not LL.CharDB then return end
    for _, db in ipairs({LL.DB, LL.CharDB}) do
        db.soloFarming = db.soloFarming or {mobs={}}
        local rec = mobIn(db.soloFarming, npcID, name)
        rec.kills = rec.kills + 1
        rec.coin = rec.coin + observedCoin
        rec.coinSamples = (rec.coinSamples or 0) + 1
        if observedCoin > 0 then
            rec.coinHits = (rec.coinHits or 0) + 1
            rec.coinObserved = (rec.coinObserved or 0) + observedCoin
            rec.coinMin = math.min(rec.coinMin or observedCoin, observedCoin)
            rec.coinMax = math.max(rec.coinMax or observedCoin, observedCoin)
        end
        recordObservedItems(rec, observedItems)
        for _, slot in ipairs(slots) do
            if slot.itemKey then addItem(rec.items, slot.itemKey, slot.name, slot.link, slot.qty) end
        end
    end
end

function Ledger.FarmingMobs(scope)
    local db = scope == "characterLifetime" and LL.CharDB or LL.DB
    return db.soloFarming and db.soloFarming.mobs or {}
end

function Ledger.RecordKill(npcID, name, observedItems, observedCoin)
    for _, container in ipairs(creatureScopes(npcID)) do
        local rec = mobIn(container, npcID, name)
        rec.kills = rec.kills + 1
        if observedCoin ~= nil then
            rec.coinSamples = (rec.coinSamples or 0) + 1
            if observedCoin > 0 then
                rec.coinHits = (rec.coinHits or 0) + 1
                rec.coinObserved = (rec.coinObserved or 0) + observedCoin
                rec.coinMin = math.min(rec.coinMin or observedCoin, observedCoin)
                rec.coinMax = math.max(rec.coinMax or observedCoin, observedCoin)
            end
        end
        recordObservedItems(rec, observedItems)
    end
    LL.Fire("LEDGER_CHANGED")
end

function Ledger.RecordAction(npcID, name)
    for _, container in ipairs({ scopes() }) do
        local rec = mobIn(container, npcID, name)
        rec.actions = (rec.actions or 0) + 1
    end
    LL.Fire("LEDGER_CHANGED")
end

-- Record a positively identified gathering node in every active scope.
-- Record each observed window in its own recent bucket; hourly merging
-- deduplicates repeated taps and counts a node if any of its windows remain.
function Ledger.RecordGatheringNode(npcID, name, guid)
    if type(npcID) ~= "number" or npcID >= -1 or ((-npcID) % 1 ~= 0.375 and (-npcID) % 1 ~= 0.625)
        or type(guid) ~= "string" or not guid:match("^GameObject%-") then return end
    for _, container in ipairs({scopes()}) do
        addNode(mobIn(container, npcID, name), guid)
    end
    LL.Fire("LEDGER_CHANGED")
end

function Ledger.RecordContainerSample(npcID, name, observedItems)
    if type(npcID) ~= "number" or npcID >= -1000 or npcID <= -1000000000
        or npcID % 1 ~= 0 or not observedItems then return end
    for _, container in ipairs({ scopes() }) do
        recordObservedItems(mobIn(container, npcID, name), observedItems)
    end
    LL.Fire("LEDGER_CHANGED")
end

-- Conversion activities have their own source records. Crafted output is
-- estimated until sold; only verified sales of items originally acquired in
-- each scope contribute actual copper to that scope's value.
local CRAFT_SOURCE, SALE_SOURCE, PURCHASE_SOURCE, VENDOR_PURCHASE_SOURCE = -6, -7, -8, -9
function Ledger.IsPurchaseSource(id)
    return id == PURCHASE_SOURCE or id == VENDOR_PURCHASE_SOURCE
end
function Ledger.IsCommerceSource(id)
    return id == CRAFT_SOURCE or id == SALE_SOURCE or Ledger.IsPurchaseSource(id)
end

-- Purchased inventory is not a loot acquisition. Retain its exact paid
-- copper independently of loot filters, inventory GUIDs and valuation.
local function recordPurchase(source, label, itemKey, name, link, qty, copper)
    if type(itemKey) ~= "string" or type(qty) ~= "number" or qty <= 0 or qty >= math.huge or qty % 1 ~= 0
        or type(copper) ~= "number" or copper <= 0 or copper >= math.huge or copper % 1 ~= 0 then return false end
    for _, container in ipairs({scopes()}) do
        local rec = mobIn(container, source, label)
        rec.actions = (rec.actions or 0) + qty
        addItem(rec.items, itemKey, name, link, qty)
        local entry = rec.items[itemKey]
        entry.purchaseCopper = (entry.purchaseCopper or 0) + copper
    end
    LL.Fire("LEDGER_CHANGED")
    return true
end

function Ledger.RecordAuctionPurchase(itemKey, name, link, qty, copper)
    return recordPurchase(PURCHASE_SOURCE, "Auction Purchases", itemKey, name, link, qty, copper)
end
function Ledger.RecordVendorPurchase(itemKey, name, link, qty, copper)
    return recordPurchase(VENDOR_PURCHASE_SOURCE, "Vendor Purchases", itemKey, name, link, qty, copper)
end

local function recordCommerce(id, label, itemKey, name, link, qty, guid)
    if type(qty) ~= "number" or qty <= 0 or qty % 1 ~= 0 or Ledger.IsFiltered(itemKey) then return false end
    for _, container in ipairs({scopes()}) do
        local rec = mobIn(container, id, label)
        rec.actions = (rec.actions or 0) + qty
        addItem(rec.items, itemKey, name, link, qty)
        if guid then addGuid(rec.items[itemKey], guid, qty) end
    end
    LL.Fire("LEDGER_CHANGED")
    return true
end

function Ledger.RecordCraft(itemKey, name, link, qty, guid)
    return recordCommerce(CRAFT_SOURCE, "Crafting", itemKey, name, link, qty, guid)
end

-- Count only units proven to have been acquired in this scope. A mixed
-- stack may contain untracked units: consume at most the minimum tracked
-- quantity that must have left the bags, not an arbitrary item-key match.
local function consumeSoldIn(containers, key, identities)
    local consumed = 0
    for _, sold in ipairs(identities or {}) do
        local candidates, tracked = {}, 0
        local function candidate(rec, id)
            local entry = rec.items and rec.items[key]
            if entry and entry.guids and entry.guids[sold.guid] then
                local quantity = math.min(guidQuantity(entry.guids[sold.guid]),
                    math.max(0, entry.count-(entry.consumed or 0)))
                if quantity > 0 then
                    tracked = tracked + quantity
                    candidates[#candidates+1] = {entry=entry, qty=quantity, time=rec.lastUpdate or 0, id=id}
                end
            end
        end
        for _, container in ipairs(containers) do
            candidate(container.unattributed, 0)
            for id, rec in pairs(container.mobs) do
                if id ~= SALE_SOURCE then candidate(rec, id) end
            end
        end
        if tracked <= sold.beforeQty then
            local remaining = math.max(0, sold.qty - (sold.beforeQty - tracked))
            -- Whole-stack sales consume every tracked unit; partial sales
            -- allocate only the proven minimum across sources, oldest first.
            table.sort(candidates,function(a,b)
                if a.time == b.time then return a.id < b.id end
                return a.time < b.time
            end)
            for _, c in ipairs(candidates) do
                local take = math.min(c.qty, remaining)
                if take > 0 then
                    subtractGuid(c.entry, sold.guid, take)
                    c.entry.consumed = (c.entry.consumed or 0) + take
                    consumed = consumed + take
                    remaining = remaining - take
                end
                if remaining == 0 then break end
            end
        end
    end
    return consumed
end

function Ledger.RecordSale(itemKey, name, link, qty, copper, identities)
    if type(qty) ~= "number" or qty <= 0 or qty % 1 ~= 0 or Ledger.IsFiltered(itemKey) then return false end
    if type(copper) ~= "number" or copper <= 0 or copper >= math.huge or copper % 1 ~= 0 then return false end
    local valid, soldTotal, seen = {}, 0, {}
    for _, sold in ipairs(identities or {}) do
        if type(sold.guid) == "string" and not seen[sold.guid]
            and type(sold.qty) == "number" and sold.qty > 0 and sold.qty % 1 == 0
            and type(sold.beforeQty) == "number" and sold.beforeQty >= sold.qty and sold.beforeQty % 1 == 0 then
            seen[sold.guid] = true
            soldTotal = soldTotal + sold.qty
            valid[#valid+1] = sold
        end
    end
    if soldTotal > qty then valid = {} end
    local containers = {scopes()}
    local sessionQty
    for index, container in ipairs(containers) do
        -- The rolling hour's prior acquisitions live in separate buckets,
        -- but sale proceeds belong in the current transaction's bucket.
        local originals = index == 4 and recent() or {container}
        local matched = consumeSoldIn(originals, itemKey, valid)
        local rec = mobIn(container, SALE_SOURCE, "Vendor Sales")
        rec.actions = (rec.actions or 0) + qty
        addItem(rec.items, itemKey, name, link, qty)
        local entry = rec.items[itemKey]
        entry.saleCopper = (entry.saleCopper or 0) + copper
        entry.creditedQty = (entry.creditedQty or 0) + matched
        entry.creditedCopper = (entry.creditedCopper or 0) + math.floor(copper * matched / qty + 0.5)
        if index == 2 then sessionQty = matched end
    end
    invalidateHour()
    LL.Fire("LEDGER_CHANGED")
    return true, sessionQty
end

function Ledger.CounterText(sec)
    local id = sec.npcID
    local n = sec.actions
    if sec.nodeCount then return sec.nodeCount .. (sec.nodeCount == 1 and " node" or " nodes") end
    if id == CRAFT_SOURCE then return (n or 0) .. " crafted" end
    if id == SALE_SOURCE then return (n or 0) .. " sold" end
    if Ledger.IsPurchaseSource(id) then return (n or 0) .. " bought" end
    if id == -1 then return n and (n .. (n == 1 and " catch" or " catches")) or "Catches not yet counted" end
    if id and id < 0 and (-id) % 1 == 0.25 then return n and (n .. " skinned") or "Skinning actions not yet counted" end
    if id and id < 0 and (-id) % 1 == 0.75 then return n and (n .. " completed") or "Quest rewards" end
    if id == -4 then return n and (n .. " skinned") or "Skinning actions not yet counted" end
    if id == -3 then return n and (n .. " opened") or "Openings not yet counted" end
    if id == -2 or (id and id < 0 and (-id) % 1 == 0.125) or sec.group == "disenchant" then return n and (n .. " disenchanted") or "Disenchants not yet counted" end
    if id and id < 0 and id % 1 ~= 0 then return n and (n .. " gathered") or "Gatherings not yet counted" end
    if id and id <= -1000000000 then return "Group loot" end
    if id and id < -1000 then return n and (n .. " opened") or "Openings not yet counted" end
    if sec.isOther then return "Other loot" end
    return sec.kills .. (sec.kills == 1 and " kill" or " kills")
end

-- Keep the exact receipt entries across the five scopes. Matching a delayed
-- bag GUID by NPC and item key alone can corrupt a later hour/zone/session.
function Ledger.RecordItem(npcID, itemKey, name, link, qty, guid)
    if Ledger.IsFiltered(itemKey) then return false end
    local receipt = {}
    for _, container in ipairs(creatureScopes(npcID)) do
        local rec = npcID and mobIn(container, npcID, nil) or container.unattributed
        addItem(rec.items, itemKey, name, link, qty)
        local entry = rec.items[itemKey]
        receipt[#receipt + 1] = { container = container, entry = entry }
        if guid and not container.permanentZone then
            addGuid(entry, guid, qty)
            receipt[#receipt].attachedGuid = guid
        end
    end
    LL.Fire("LEDGER_CHANGED")
    return receipt
end

-- Reassign a confirmed physical receipt after a matching group-roll award.
-- Exact scope references prevent moving unrelated loot after resets or expiry.
function Ledger.MoveReceipt(receipt, fromID, toID, itemKey, qty, unclaimed, guid)
    if type(receipt) ~= "table" or not toID or fromID == toID then return false end
    qty = tonumber(qty) or 1
    local valid = { [LL.DB] = true, [LL.CharDB.session] = true, [characterLifetime()] = true }
    for _, db in ipairs({LL.DB, LL.CharDB}) do
        for _, record in pairs(db.zoneLifetime or {}) do valid[record] = true end
    end
    local currentZone = zone()
    if currentZone then valid[currentZone] = true end
    for _, bucket in ipairs(recent()) do valid[bucket] = true end
    local field = unclaimed and "unclaimed" or "items"
    local changed = false
    for _, ref in ipairs(receipt) do
        local container, entry = ref.container, ref.entry
        if valid[container] and entry and entry.count and entry.count >= qty then
            local source = fromID and container.mobs[fromID] or (not fromID and container.unattributed)
            if source and source[field] and source[field][itemKey] == entry then
                -- Keep existing bag GUID references on the source entry. The
                -- roll award may already have received its own inventory GUID.
                local dest = mobIn(container, toID, nil)
                local target = dest[field] or {}
                dest[field] = target
                addItem(target, itemKey, entry.name, entry.link, qty)
                local newEntry = target[itemKey]
                if guid and entry.guids and entry.guids[guid] then
                    local count = math.min(qty, guidQuantity(entry.guids[guid]))
                    if count > 0 then
                        subtractGuid(entry, guid, count)
                        addGuid(newEntry, guid, count)
                    end
                end
                entry.count = entry.count - qty
                if entry.count == 0 then source[field][itemKey] = nil end
                changed = true
            end
        end
    end
    if changed then invalidateHour(); LL.Fire("LEDGER_CHANGED") end
    return changed
end

-- A removed hour bucket, reset scope, or old zone is never written again.
function Ledger.AttachGuid(npcID, key, guid, receipt, qty)
    qty = qty or 1
    if not guid or type(receipt) ~= "table" then return false end
    local valid = { [LL.DB] = true, [LL.CharDB.session] = true, [characterLifetime()] = true }
    local currentZone = zone()
    if currentZone then valid[currentZone] = true end
    for _, bucket in ipairs(recent()) do valid[bucket] = true end
    local changed = false
    for _, ref in ipairs(receipt) do
        local container, entry = ref.container, ref.entry
        if valid[container] then
            local rec = npcID and container.mobs[npcID] or (not npcID and container.unattributed)
            if rec and rec.items[key] == entry then
                if not ref.attachedGuid then
                    addGuid(entry, guid, qty)
                    ref.attachedGuid = guid
                    changed = true
                end
            end
        end
    end
    return changed
end

function Ledger.Consume(guid)
    if not guid then return false end
    local changed = false
    local pending = LL.Session and LL.Session.pendingLoginArchive
    if pending then
        LL.Session.pendingLoginConsumed[guid] = true
    end
    for _, container in ipairs(allScopes(true)) do
        local function consume(rec)
            for _, entry in pairs(rec.items or {}) do
                if entry.guids and entry.guids[guid] then
                    subtractGuid(entry, guid, 1)
                    entry.consumed = math.min(entry.count, (entry.consumed or 0) + 1)
                    changed = true
                    return true
                end
            end
        end
        if not consume(container.unattributed) then
            for _, rec in pairs(container.mobs) do if consume(rec) then break end end
        end
    end
    if changed then invalidateHour(); LL.Fire("LEDGER_CHANGED") end
    return changed
end

function Ledger.RecordUnclaimed(npcID, itemKey, name, link, qty)
    if Ledger.IsFiltered(itemKey) then return false end
    local receipt = {}
    for _, container in ipairs({ scopes() }) do
        if npcID then
            local rec = mobIn(container, npcID, nil)
            addItem(rec.unclaimed, itemKey, name, link, qty)
            receipt[#receipt + 1] = {container=container, entry=rec.unclaimed[itemKey]}
        else
            container.unattributed.unclaimed = container.unattributed.unclaimed or {}
            addItem(container.unattributed.unclaimed, itemKey, name, link, qty)
            receipt[#receipt + 1] = {container=container, entry=container.unattributed.unclaimed[itemKey]}
        end
    end
    LL.Fire("LEDGER_CHANGED")
    return receipt
end

function Ledger.RecordCoin(npcID, copper)
    copper = math.floor(tonumber(copper) or 0)
    if copper <= 0 then return false end
    for _, container in ipairs(creatureScopes(npcID)) do
        if npcID then
            local rec = mobIn(container, npcID, nil)
            rec.coin = rec.coin + copper
        else
            container.unattributed.coin = (container.unattributed.coin or 0) + copper
        end
    end
    LL.Fire("LEDGER_CHANGED")
    return true
end

-- Fills in a name for records created before it was known. Never
-- overwrites a name that is already set.
function Ledger.SetName(npcID, name)
    if not name then return end
    local changed = false
    for _, container in ipairs(allScopes(true)) do
        local rec = container.mobs[npcID]
        if rec and (not rec.name or (npcID < 0 and ((-npcID) % 1 == 0.5 or (-npcID) % 1 == 0.375 or (-npcID) % 1 == 0.625) and rec.name:match("^Object #%d+$") and not name:match("^Object #%d+$"))) then
            rec.name = name
            changed = true
        end
    end
    if changed then invalidateHour(); LL.Fire("LEDGER_CHANGED") end
end

-- Capture the actual backing records when opening a menu, not the
-- currently selected tab when its confirmation is eventually accepted.
function Ledger.RemovalTargets(scope, archived)
    if archived then return {archived.snapshot} end
    if scope == "hour" then
        local targets = {}
        for _, bucket in ipairs(recent()) do targets[#targets+1] = bucket end
        return targets
    end
    return {scopeTable(scope)}
end

function Ledger.RemoveScoped(targets, npcID, entry)
    invalidateHour()
    for _, container in ipairs(targets) do
        if not entry then
            if npcID then container.mobs[npcID] = nil
            else container.unattributed = empty().unattributed end
        else
            local rec = npcID and container.mobs[npcID] or (not npcID and container.unattributed)
            if rec then
                if entry.kind == "coin" then
                    rec.coin = 0
                else
                    local items = entry.unclaimed and rec.unclaimed or rec.items
                    if items then
                        local removed = items[entry.itemKey]
                        if Ledger.IsCommerceSource(npcID) and removed then
                            rec.actions = math.max(0, (rec.actions or 0)-(removed.count or 0))
                        end
                        items[entry.itemKey] = nil
                    end
                    -- Observed drop statistics are independent of claimed loot.
                end
            end
        end
    end
    LL.Fire("LEDGER_CHANGED")
    LL.Fire("HISTORY_CHANGED")
end

function Ledger.ResetMob(npcID)
    invalidateHour()
    for _, db in ipairs({LL.DB, LL.CharDB}) do
        if db.soloFarming then db.soloFarming.mobs[npcID] = nil end
    end
    for _, db in ipairs({LL.DB, LL.CharDB}) do
        for _, record in pairs(db.zoneLifetime or {}) do record.mobs[npcID] = nil end
    end
    for _, container in ipairs(allScopes(true)) do
        container.mobs[npcID] = nil
    end
    LL.Fire("LEDGER_CHANGED")
end

function Ledger.ResetOther()
    invalidateHour()
    for _, container in ipairs(allScopes(true)) do
        container.unattributed = { coin = 0, items = {}, unclaimed = {} }
    end
    LL.Fire("LEDGER_CHANGED")
end

function Ledger.ResetScope(scope, characterOnly)
    invalidateHour()
    if scope == "hour" then
        LL.CharDB.recentLoot = {}
        LL.CharDB.recentStart = LL.Now()
    elseif scope == "zone" then
        local z = zone()
        if z then
            local entry = archiveZone(z)
            if entry then entry.finished = true end
            z.showEmpty = true
            z.mobs = {}
            z.unattributed = empty().unattributed
            z.customName = nil
            z.startTime = LL.Now()
            z.activeSeconds = 0
            z.lastResumeTime = LL.Now()
        end
    elseif scope == "alltime" then
        if characterOnly then
            LL.CharDB.soloFarming = nil
            LL.CharDB.lifetime = empty()
            LL.CharDB.zoneLifetime = {}
        else
            LL.DB.soloFarming = nil
            LL.DB.mobs = {}
            LL.DB.zoneLifetime = {}
            LL.DB.unattributed = empty().unattributed
        end
    else
        return
    end
    LL.Fire("LEDGER_CHANGED")
end

function Ledger.ResetAll()
    invalidateHour()
    LL.DB.soloFarming = nil
    LL.CharDB.soloFarming = nil
    LL.DB.zoneLifetime = {}
    LL.CharDB.zoneLifetime = {}
    LL.CharDB.lifetime = empty()
    LL.CharDB.recentLoot = {}
    LL.CharDB.recentStart = LL.Now()
    LL.CharDB.zoneLoot = nil
    LL.CharDB.zoneHistory = {}
    LL.DB.mobs = {}
    LL.DB.unattributed = { coin = 0, items = {}, unclaimed = {} }
    LL.Session.ClearHistory()
    LL.Session.ResetSession()
    LL.Fire("LEDGER_CHANGED")
end

-- Derived totals for a scope: kills, coin, and the number of claimed items.
function Ledger.Totals(scope, snapshot)
    local container = snapshot or scopeTable(scope)
    local totals = { kills = 0, coin = container.unattributed.coin or 0, itemCount = 0 }
    for id, rec in pairs(container.mobs) do
        if id ~= SALE_SOURCE and not Ledger.IsPurchaseSource(id) then
            totals.kills = totals.kills + (rec.kills or 0)
            totals.coin = totals.coin + (rec.coin or 0)
            for key, entry in pairs(rec.items) do
                if not Ledger.IsFiltered(key) then totals.itemCount = totals.itemCount + (entry.count or 0) end
            end
        end
    end
    for key, entry in pairs(container.unattributed.items) do
        if not Ledger.IsFiltered(key) then totals.itemCount = totals.itemCount + (entry.count or 0) end
    end
    return totals
end

-- ---------------------------------------------------------------------
-- Filters: items that are never tracked and never shown.
-- ---------------------------------------------------------------------

function Ledger.IsFiltered(itemKey)
    return LL.DB.filters[itemKey] ~= nil
end

function Ledger.Filter(itemKey, name, link)
    LL.DB.filters[itemKey] = { name = name, link = link }
    LL.Fire("FILTERS_CHANGED")
    LL.Fire("LEDGER_CHANGED")
end

function Ledger.Unfilter(itemKey)
    LL.DB.filters[itemKey] = nil
    LL.Fire("FILTERS_CHANGED")
    LL.Fire("LEDGER_CHANGED")
end

function Ledger.Filters()
    local list = {}
    for itemKey, info in pairs(LL.DB.filters) do
        list[#list + 1] = { itemKey = itemKey, name = info.name, link = info.link }
    end
    table.sort(list, function(a, b) return (a.name or a.itemKey) < (b.name or b.itemKey) end)
    return list
end
