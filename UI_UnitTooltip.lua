-- World unit tooltips: use the same valuation as the report header.
local _, LL = ...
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
    if LL.Tracker and LL.Tracker.Trace then LL.Tracker.Trace("unit tooltip: guid=%s npc=%s", tostring(guid), tostring(id)) end
    if not id then return end
    local section = {npcID=id}
    local current, _, n, partial = LL.Report.SourceAverage(section, LL.Ledger.Snapshot("session"))
    local lifetime, _, m, lifePartial = LL.Report.SourceAverage(section, LL.Ledger.Snapshot("alltime"))
    if LL.Tracker and LL.Tracker.Trace then LL.Tracker.Trace("unit tooltip averages: session=%s lifetime=%s", tostring(current), tostring(lifetime)) end
    if not current and not lifetime then return end
    local function value(v, count, missing)
        return v and ((missing and "~" or "") .. LL.FormatMoney(math.floor(v+0.5)) .. " (" .. count .. ")") or "--"
    end
    local red, green, blue = 1,1,1
    if current and lifetime and not partial and not lifePartial then
        if current > lifetime then red,green,blue=0.4,1,0.4
        elseif current < lifetime then red,green,blue=1,0.4,0.4 end
    end
    tooltip:AddDoubleLine("LootTracker: Session / kill", value(current,n,partial), 0.8,0.8,0.8,red,green,blue)
    tooltip:AddDoubleLine("All Time / kill", value(lifetime,m,lifePartial), 0.8,0.8,0.8,1,1,1)
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, append)
elseif GameTooltip and GameTooltip.HookScript then
    pcall(function() GameTooltip:HookScript("OnTooltipSetUnit", append) end)
end
