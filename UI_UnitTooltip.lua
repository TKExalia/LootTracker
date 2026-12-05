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
    -- Native tooltips support two columns. Keep both values in the right
    -- column, with an explicit separator that also works with money textures.
    local function comparison(a, b, ap, bp)
        if a and b and not ap and not bp then
            if a > b then return "|cff66ff66" end
            if a < b then return "|cffff6666" end
        end
        return "|cffffffff"
    end
    local function row(label, a, b, ac, bc, ap, bp)
        local function format(v, count, missing)
            if count ~= nil then return value(v, count, missing) end
            return v and ((missing and "~" or "") .. LL.FormatMoney(math.floor(v+0.5))) or "--"
        end
        local left = comparison(a,b,ap,bp) .. format(a,ac,ap) .. "|r"
        local right = format(b,bc,bp)
        tooltip:AddDoubleLine(label, left .. "  |  " .. right, 0.8,0.8,0.8,1,1,1)
    end
    tooltip:AddDoubleLine("Average", "Session  |  All Time", 0.8,0.8,0.8,0.8,0.8,0.8)
    row("Kill", current,lifetime,n,m,partial,lifePartial)
    if skinCurrent or skinLifetime then
        row("Skin", skinCurrent,skinLifetime,sn,sm,sp,slp)
        local total = current and skinCurrent and current+skinCurrent
        local lifeTotal = lifetime and skinLifetime and lifetime+skinLifetime
        if total or lifeTotal then
            row("Total", total,lifeTotal,nil,nil,partial or sp,lifePartial or slp)
        end
    end
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, append)
elseif GameTooltip and GameTooltip.HookScript then
    pcall(function() GameTooltip:HookScript("OnTooltipSetUnit", append) end)
end
