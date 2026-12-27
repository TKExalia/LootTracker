-- World unit tooltips: use the same gross kill valuation as the Bestiary.
local _, LL = ...

-- Forever often supplies only a type-4 title. Search learned node types,
-- never the entire ledger, and skip labels shared by multiple object IDs.
function LL.AppendNodeTooltip(tooltip, name, guid)
    local scope = LL.DB.settings.mobTooltipCharacterOnly and "characterLifetime" or "accountLifetime"
    local mobs = LL.Ledger.Snapshot(scope).mobs
    local kind, objectID = LL.Guid.Parse(guid)
    if guid and (kind ~= "GameObject" or not objectID) then return end
    local match
    local function find(ids, fraction)
        for id in pairs(ids or {}) do
            local key = -id - fraction
            local rec = mobs[key]
            local label = LL.DB.npcNames[key] or (rec and rec.name)
            if objectID == id or (not objectID and label == name) then
                if match then return false end
                match = key
            end
        end
        return true
    end
    if not find(LL.DB.miningObjectIDs, 0.375) or not find(LL.DB.herbalismObjectIDs, 0.625) then return end
    if not match then return end
    local value, _, count, partial = LL.Report.NodeAverage(mobs[match])
    if not value or not tooltip.AddDoubleLine then return end
    local amount = (partial and "~" or "") .. LL.FormatMoney(math.floor(value+0.5))
    tooltip:AddDoubleLine("Avg. per node (" .. count .. ")", amount, 0.8,0.8,0.8,1,1,1)
    if tooltip.Show then tooltip:Show() end
end

local function knowsSkinning()
    if not GetProfessions or not GetProfessionInfo then return false end
    local ok, known = pcall(function()
        local first, second = GetProfessions()
        for _, profession in pairs({first, second}) do
            local _, _, _, _, _, _, skillLine = GetProfessionInfo(profession)
            if LL.Plain(skillLine) == 393 then return true end
        end
        return false
    end)
    return ok and known
end
local function append(tooltip, data)
    if tooltip ~= GameTooltip or not LL.DB or LL.DB.settings.mobLootTooltip == false then return end
    local ok, guid = pcall(function()
        local unit
        if tooltip.GetUnit then local _, u = tooltip:GetUnit(); unit = LL.Plain(u) end
        return unit and LL.Plain(UnitGUID(unit)) or (data and LL.Plain(data.guid))
    end)
    if not guid and data then
        local success, fallback = pcall(function() return LL.Plain(data.guid) end)
        if success then guid = fallback end
    end
    local id = LL.Guid.NpcID(guid)
    if not id then return end
    local scope = LL.DB.settings.mobTooltipCharacterOnly and "characterLifetime" or "accountLifetime"
    local snapshot = LL.Ledger.Snapshot(scope)
    local record, origin = LL.Report.MonsterRecord(id, snapshot.mobs, LL.Ledger.FarmingMobs(scope))
    local kill, _, n, partial = LL.Report.MonsterAverage(record)
    local skin, sn, sp
    if knowsSkinning() then
        skin, _, sn, sp = LL.Report.SourceAverage({npcID=-id-0.25}, snapshot)
    end
    local shift = IsShiftKeyDown and LL.Plain(IsShiftKeyDown())
    local function row(label, v, count, missing)
        if not v then return end
        local amount = (missing and "~" or "") .. LL.FormatMoney(math.floor(v+0.5))
        if shift and count then amount = amount .. " (" .. count .. ")" end
        tooltip:AddDoubleLine(label, amount, 0.8,0.8,0.8,1,1,1)
    end
    row(origin == "combined" and "Kill (combined)" or origin == "bundled" and "Kill (bundled)" or origin == "solo" and "Kill" or "Kill (mixed)", kill, n, partial)
    row("Skin", skin, sn, sp)
    if kill and skin then row("Total", kill+skin, nil, partial or sp) end
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, append)
elseif GameTooltip and GameTooltip.HookScript then
    pcall(function() GameTooltip:HookScript("OnTooltipSetUnit", append) end)
end
