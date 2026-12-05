-- World unit tooltips: use the same valuation as the report header.
local _, LL = ...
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
    local section = {npcID=id}
    local current, _, n, partial = LL.Report.SourceAverage(section, LL.Ledger.Snapshot("session"))
    local lifetime, _, m, lifePartial = LL.Report.SourceAverage(section, LL.Ledger.Snapshot("alltime"))
    local skinCurrent, skinLifetime, sn, sm, sp, slp
    if knowsSkinning() then
        local skin = {npcID=-id-0.25}
        skinCurrent, _, sn, sp = LL.Report.SourceAverage(skin, LL.Ledger.Snapshot("session"))
        skinLifetime, _, sm, slp = LL.Report.SourceAverage(skin, LL.Ledger.Snapshot("alltime"))
    end
    if not current and not lifetime and not skinCurrent and not skinLifetime then return end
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
    if skinCurrent or skinLifetime then
        local r,g,b = 1,1,1
        if skinCurrent and skinLifetime and not sp and not slp then
            if skinCurrent > skinLifetime then r,g,b=0.4,1,0.4
            elseif skinCurrent < skinLifetime then r,g,b=1,0.4,0.4 end
        end
        tooltip:AddDoubleLine("Session / skin", value(skinCurrent,sn,sp), 0.8,0.8,0.8,r,g,b)
        tooltip:AddDoubleLine("All Time / skin", value(skinLifetime,sm,slp), 0.8,0.8,0.8,1,1,1)
        if current and skinCurrent then
            tooltip:AddDoubleLine("Session / kill + skin", (partial or sp) and "~" .. LL.FormatMoney(math.floor(current+skinCurrent+0.5)) or LL.FormatMoney(math.floor(current+skinCurrent+0.5)))
        end
        if lifetime and skinLifetime then
            tooltip:AddDoubleLine("All Time / kill + skin", (lifePartial or slp) and "~" .. LL.FormatMoney(math.floor(lifetime+skinLifetime+0.5)) or LL.FormatMoney(math.floor(lifetime+skinLifetime+0.5)))
        end
    end
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, append)
elseif GameTooltip and GameTooltip.HookScript then
    pcall(function() GameTooltip:HookScript("OnTooltipSetUnit", append) end)
end
