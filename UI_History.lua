-- History window: every past session archived by Restart Session.

local _, LL = ...

local W = LL.Widgets
local UI = LL.UI

local window
local rows = {}
local ROW_HEIGHT = 40
local GREY = "|cffaaaaaa"

local function dateText(t)
    if not t then return "" end
    return date("%b %d, %H:%M", t)
end

local function gph(entry)
    if not entry.activeSeconds or entry.activeSeconds < 60 then return "--" end
    return LL.FormatMoneyShort(LL.Session.HistoryTotal(entry) / (entry.activeSeconds / 3600))
end

function UI.PrintHistoryEntry(entry)
    LL.Print(string.format("Session |cffffffff%s|r - %s, %d %s, %s (%s/hr)",
        tostring(entry.customName or entry.label), LL.FormatDuration(entry.activeSeconds or 0), entry.kills or 0,
        (entry.kills or 0) == 1 and "kill" or "kills", LL.FormatMoney(LL.Session.HistoryTotal(entry)), gph(entry)))
    LL.Print(string.format("  Coin %s  |cff777777·|r  Items %s  |cff777777·|r  %s to %s",
        LL.FormatMoney((entry.coin or 0) + LL.Session.HistoryVendorAdjustment(entry)), LL.FormatMoney(entry.itemValue or 0), dateText(entry.startTime), dateText(entry.endTime)))
    local spent = LL.Session.HistoryAuctionSpent(entry)
    if spent > 0 then LL.Print("  Auction House spent: " .. LL.FormatMoney(spent)) end
    if (entry.vendorSpent or 0) > 0 then LL.Print("  Vendor spent: " .. LL.FormatMoney(entry.vendorSpent)) end
    if entry.topMobs and #entry.topMobs > 0 then
        local parts = {}
        for _, m in ipairs(entry.topMobs) do
            parts[#parts + 1] = string.format("%s (%d, %s)", tostring(m.name or ("#" .. tostring(m.npcID))), m.kills or 0, LL.FormatMoneyShort(m.value or 0))
        end
        LL.Print("  Top mobs: " .. table.concat(parts, ", "))
    end
    if entry.topItems and #entry.topItems > 0 then
        local parts = {}
        for _, it in ipairs(entry.topItems) do
            parts[#parts + 1] = string.format("%dx %s (%s)", it.count or 0, tostring(it.name), LL.FormatMoneyShort(it.value or 0))
        end
        LL.Print("  Top items: " .. table.concat(parts, ", "))
    end
end

local function refresh()
    if not window or not window:IsShown() then return end
    local history = LL.Session.History()
    local y = 0
    for i, entry in ipairs(history) do
        local row = rows[i]
        if not row then
            row = CreateFrame("Button", nil, window.child)
            row:SetHeight(ROW_HEIGHT)
            local highlight = row:CreateTexture(nil, "HIGHLIGHT")
            highlight:SetAllPoints()
            highlight:SetColorTexture(1, 1, 1, 0.06)
            local line = row:CreateTexture(nil, "BACKGROUND")
            line:SetPoint("BOTTOMLEFT", 2, 0)
            line:SetPoint("BOTTOMRIGHT", -2, 0)
            line:SetHeight(1)
            line:SetColorTexture(1, 1, 1, 0.08)
            row.label = W.CreateLabel(row, "GameFontNormal", nil, "LEFT")
            row.label:SetPoint("TOPLEFT", 8, -6)
            row.sub = W.CreateLabel(row, "GameFontHighlightSmall", nil, "LEFT")
            row.sub:SetPoint("BOTTOMLEFT", 8, 6)
            row.delete = W.CreateIconButton(row, "Interface\\Buttons\\UI-StopButton", "Delete this entry", nil, 16)
            row.delete:SetPoint("RIGHT", -6, 0)
            row.label:SetPoint("RIGHT", row.delete, "LEFT", -6, 0)
            row.sub:SetPoint("RIGHT", row.delete, "LEFT", -6, 0)
            rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", 0, -y)
        row.label:SetText(tostring(entry.customName or entry.label))
        row.sub:SetText(string.format("%s%s  ·  %s  ·  %s/hr  ·  %s|r",
            GREY, LL.FormatDuration(entry.activeSeconds or 0), LL.FormatMoney(LL.Session.HistoryTotal(entry)), gph(entry), dateText(entry.endTime)))
        row:SetScript("OnClick", function() UI.PrintHistoryEntry(entry) end)
        row.delete:SetScript("OnClick", function() LL.Session.DeleteHistory(i) end)
        row:Show()
        y = y + ROW_HEIGHT
    end
    for i = #history + 1, #rows do rows[i]:Hide() end
    window.child:SetHeight(math.max(y, 1))
    window.empty:SetShown(#history == 0)
    window.clearButton:SetEnabled(#history > 0)
end

local function createWindow()
    window = W.CreateWindow("ForeverLedgerHistoryFrame", "Session History", 400, 380)
    W.SetPortrait(window, "Interface\\Icons\\INV_Misc_Note_01")
    tinsert(UISpecialFrames, "ForeverLedgerHistoryFrame")
    local top = W.ContentTop()

    local hint = W.CreateLabel(window, "GameFontHighlightSmall", GREY .. "Click a session for its full breakdown in chat.|r", "LEFT")
    hint:SetPoint("TOPLEFT", 14, -(top + 4))

    window.clearButton = W.CreateButton(window, "Clear All", 90, 22, function()
        W.Confirm("CLEAR_HISTORY", "Delete every archived session for this character?", function() LL.Session.ClearHistory() end)
    end)
    window.clearButton:SetPoint("BOTTOMRIGHT", -10, 10)

    local inset = W.CreateInset(window)
    inset:SetPoint("TOPLEFT", 8, -(top + 24))
    inset:SetPoint("BOTTOMRIGHT", -8, 38)

    local scroll = CreateFrame("ScrollFrame", nil, inset, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", -26, 4)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    scroll:SetScript("OnSizeChanged", function(self) child:SetWidth(self:GetWidth()) end)
    window.child = child

    window.empty = W.CreateLabel(inset, "GameFontDisable", "No archived sessions yet. Restart Session adds one.", "CENTER")
    window.empty:SetPoint("TOP", 0, -16)

    window:SetScript("OnShow", refresh)
end

function UI.OpenHistory()
    if not window then createWindow() end
    if window:IsShown() then window:Hide() else window:Show() end
end

function UI.RebuildHistory()
    if window then window:Hide() end
    window = nil
    rows = {}
end

LL.On("HISTORY_CHANGED", refresh)
LL.On("SETTINGS_CHANGED", refresh)

-- Dedicated multi-selection window; clicking rows never dismisses it.
local combination, combinationRows = nil, {}
local combinationScope, combinationSelected, combinationDone
local combinationValues = {}
local function refreshCombination()
    if not combination or not combination:IsShown() then return end
    local history = combinationScope == "zone" and LL.Ledger.ZoneHistory() or LL.Session.History()
    local count, seconds, value, n = 0, 0, 0, 0
    local valid = {}
    for _, record in ipairs(history) do
        if record.snapshot and not record.combined and not record.zoneMerged then
            n = n + 1
            valid[record] = true
            local row = combinationRows[n]
            if not row then
                row = CreateFrame("Button", nil, combination.child)
                row:SetHeight(44)
                row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
                row.check:SetPoint("LEFT", 2, 0)
                row.label = W.CreateLabel(row, "GameFontNormal", "", "LEFT")
                row.label:SetPoint("TOPLEFT", 36, -5)
                row.label:SetPoint("RIGHT", -4, 0)
                row.sub = W.CreateLabel(row, "GameFontHighlightSmall", "", "LEFT")
                row.sub:SetPoint("BOTTOMLEFT", 36, 5)
                combinationRows[n] = row
            end
            local total = combinationValues[record]
            if total == nil then
                total = LL.Report.Build(combinationScope, record).totals.total or 0
                combinationValues[record] = total
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -(n-1)*44)
            row:SetPoint("TOPRIGHT", 0, -(n-1)*44)
            row.label:SetText(record.customName or record.label or "Session")
            row.sub:SetText(dateText(record.startTime) .. "  ·  " .. LL.FormatDuration(record.activeSeconds or 0) .. "  ·  " .. LL.FormatMoneyShort(total))
            row.check:SetChecked(combinationSelected[record] == true)
            local function toggle()
                combinationSelected[record] = not combinationSelected[record]
                refreshCombination()
            end
            row:SetScript("OnClick", toggle)
            row.check:SetScript("OnClick", toggle)
            row:Show()
            if combinationSelected[record] then
                count = count + 1
                seconds = seconds + (record.activeSeconds or 0)
                value = value + total
            end
        end
    end
    for record in pairs(combinationSelected) do
        if not valid[record] then combinationSelected[record] = nil end
    end
    for i = n+1, #combinationRows do combinationRows[i]:Hide() end
    combination.child:SetHeight(math.max(1, n*44))
    combination.summary:SetText(count .. " selected  ·  " .. LL.FormatDuration(seconds) .. "  ·  " .. LL.FormatMoneyShort(value))
    combination.empty:SetShown(n == 0)
    local eligible, archiveEligible = count > 0, count >= 2
    for record, checked in pairs(combinationSelected) do
        if checked then
            if combinationScope == "zone" then
                if not LL.Ledger.CanMergeZone(record) then eligible = false end
            elseif not LL.Session.CanMergeActive(record) then eligible = false end
        end
    end
    combination.combine:SetEnabled(archiveEligible)
    combination.merge:SetShown(true)
    combination.merge:SetText(combinationScope == "zone" and "Merge into current zone" or "Merge into current session")
    combination.merge:SetEnabled(eligible)
end

function UI.OpenCombination(scope, done)
    if not combination then
        combination = W.CreateWindow("ForeverLedgerCombinationFrame", "Combine Records", 480, 420)
        tinsert(UISpecialFrames, "ForeverLedgerCombinationFrame")
        local top = W.ContentTop()
        combination.hint = W.CreateLabel(combination, "GameFontHighlightSmall", "", "LEFT")
        combination.hint:SetPoint("TOPLEFT", 14, -(top+4))
        local inset = W.CreateInset(combination)
        inset:SetPoint("TOPLEFT", 8, -(top+26))
        inset:SetPoint("BOTTOMRIGHT", -8, 68)
        local scroll = CreateFrame("ScrollFrame", nil, inset, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 4, -4)
        scroll:SetPoint("BOTTOMRIGHT", -26, 4)
        combination.child = CreateFrame("Frame", nil, scroll)
        combination.child:SetSize(1, 1)
        scroll:SetScrollChild(combination.child)
        scroll:SetScript("OnSizeChanged", function(self) combination.child:SetWidth(self:GetWidth()) end)
        combination.empty = W.CreateLabel(inset, "GameFontDisable", "No eligible archived records.", "CENTER")
        combination.empty:SetPoint("TOP", 0, -16)
        combination.summary = W.CreateLabel(combination, "GameFontHighlightSmall", "", "LEFT")
        combination.summary:SetPoint("BOTTOMLEFT", 14, 44)
        combination.combine = W.CreateButton(combination, "Combine", 100, 24, function()
            local entry = LL.Session.CombineHistory(combinationScope, combinationSelected)
            if entry then
                combination:Hide()
                if combinationDone then combinationDone(entry) end
            end
        end)
        combination.combine:SetPoint("BOTTOMRIGHT", -12, 12)
        combination.merge = W.CreateButton(combination, "Merge into current session", 190, 24, function()
            local ok, err
            if combinationScope == "zone" then
                ok, err = LL.Ledger.MergeActiveZone(combinationSelected)
            else
                ok, err = LL.Session.MergeActive(combinationSelected)
            end
            if ok then
                combination:Hide()
                LL.Print(combinationScope == "zone" and "Merged into current zone. Selected records consolidated." or "Merged into current session. Original records retained.")
            else
                LL.Print(err)
            end
        end)
        combination.merge:SetPoint("BOTTOMLEFT", 12, 12)
        local cancel = W.CreateButton(combination, "Cancel", 80, 24, function() combination:Hide() end)
        cancel:SetPoint("RIGHT", combination.combine, "LEFT", -8, 0)
    end
    combinationScope, combinationSelected, combinationDone = scope, {}, done
    combinationValues = {}
    combination.hint:SetText(scope == "zone" and "Combine archived records or merge matching records into current zone." or "Select archived sessions to combine.")
    combination:Show()
    refreshCombination()
end
local function invalidateCombination()
    combinationValues = {}
    refreshCombination()
end
LL.On("HISTORY_CHANGED", invalidateCombination)
LL.On("PRICES_CHANGED", invalidateCombination)
LL.On("SETTINGS_CHANGED", invalidateCombination)
LL.On("FILTERS_CHANGED", invalidateCombination)

-- Re-entry offer is bound to the actual live zone, not the display fallback.
if StaticPopupDialogs and StaticPopup_Show then
    StaticPopupDialogs["LOOTTRACKER_RESUME_ZONE"] = {
        text = "Resume your previous LootTracker session in %s?",
        button1 = "Merge session",
        button2 = "New session",
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        OnAccept = function(self, data)
            if data then LL.Ledger.ResumeZone(data.live, data.record) end
        end,
        OnCancel = function(self, data)
            if data then LL.Ledger.DeclineZoneResume(data.live, data.record) end
        end,
    }
    LL.On("ZONE_RESUME_AVAILABLE", function(live, record)
        StaticPopup_Show("LOOTTRACKER_RESUME_ZONE", live.label, nil, {live=live, record=record})
    end)
end
