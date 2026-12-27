-- Settings: a canvas category in the game's Settings panel (Options ->
-- AddOns -> ForeverLedger) holding the toggles and the filtered-items list.

local _, LL = ...

local W = LL.Widgets
local UI = LL.UI

local canvas, category
local rows = {}
local ROW_HEIGHT = 24

local function settings() return LL.DB.settings end

local function refreshFilters()
    if not canvas then return end
    local list = LL.Ledger.Filters()
    local y = 0
    for i, entry in ipairs(list) do
        local row = rows[i]
        if not row then
            row = CreateFrame("Frame", nil, canvas.filterChild)
            row:SetHeight(ROW_HEIGHT)
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(20, 20)
            row.icon:SetPoint("LEFT", 2, 0)
            row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            row.name = W.CreateLabel(row, "GameFontHighlight", nil, "LEFT")
            row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
            row.remove = W.CreateButton(row, "Remove", 70, 20)
            row.remove:SetPoint("RIGHT", -4, 0)
            row.name:SetPoint("RIGHT", row.remove, "LEFT", -6, 0)
            rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", 0, -y)
        row.icon:SetTexture(LL.Items.Icon(entry.link or entry.itemKey) or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.name:SetText(entry.name or entry.itemKey)
        row.remove:SetScript("OnClick", function() LL.Ledger.Unfilter(entry.itemKey) end)
        row:Show()
        y = y + ROW_HEIGHT
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    canvas.filterChild:SetHeight(math.max(y, 1))
    canvas.filterEmpty:SetShown(#list == 0)
    canvas.clearButton:SetEnabled(#list > 0)
end

local function refreshToggles()
    if not canvas then return end
    for key, edit in pairs(canvas.historyLimits or {}) do
        edit:SetText(tostring(settings()[key] or 100))
    end
    canvas.minimapCheck:SetChecked(settings().minimapButton == true)
    canvas.unclaimedCheck:SetChecked(settings().showUnclaimed ~= false)
    canvas.portraitCheck:SetChecked(settings().showPortraits ~= false)
    canvas.fadeCheck:SetChecked(settings().fadeWhenInactive == true)
    canvas.opacitySlider:SetValue(math.floor((tonumber(settings().inactiveOpacity) or 0.5)*100+0.5))
    for skin, button in pairs(canvas.skinButtons) do
        button:SetEnabled(settings().skin ~= skin)
    end
    for mode, check in pairs(canvas.priceChecks) do
        check:SetChecked(LL.Pricing.EquipmentMode() == mode)
    end
    canvas.characterCheck:SetChecked(settings().characterLifetime == true)
    canvas.mobTooltipCheck:SetChecked(settings().mobLootTooltip ~= false)
    canvas.mobTooltipCharacterCheck:SetChecked(settings().mobTooltipCharacterOnly == true)
    canvas.bundledSamplesCheck:SetChecked(settings().useBundledSamples ~= false)
    canvas.allVendorSalesCheck:SetChecked(settings().countAllVendorSales == true)
    canvas.hideZeroQuests:SetChecked(settings().hideZeroQuests == true)
    canvas.hideQuestItems:SetChecked(settings().hideQuestItems == true)
    canvas.loginSessionCheck:SetChecked(settings().newSessionOnLogin ~= false)
    canvas.autoMergeZoneCheck:SetChecked(settings().autoMergeZoneSessions ~= false)
    canvas.dungeonRunsCheck:SetChecked(settings().separateDungeonRuns ~= false)
    for key, check in pairs(canvas.visibilityChecks) do check:SetChecked(settings()["show_" .. key] ~= false) end
    for key, check in pairs(canvas.groupChecks) do check:SetChecked(settings()["group_" .. key] == true) end
end

local function buildCanvas()
    canvas = CreateFrame("Frame")
    canvas:SetSize(620, 500)

    local title = W.CreateLabel(canvas, "GameFontNormalLarge", "LootTracker", "LEFT")
    title:SetPoint("TOPLEFT", 16, -16)
    local version = W.CreateLabel(canvas, "GameFontHighlightSmall", "v" .. tostring(LL.VERSION), "LEFT")
    version:SetPoint("LEFT", title, "RIGHT", 8, 0)
    local desc = W.CreateLabel(canvas, "GameFontHighlight",
        "Tracks every corpse you loot, values the drops, and reports your gold per hour.", "LEFT")
    desc:Hide()

    local open = W.CreateButton(canvas, "Open LootTracker", 140, 22, function() UI.Show() end)
    open:SetPoint("TOPRIGHT", -16, -14)
    local resetAll = W.CreateButton(canvas, "Reset All Data", 140, 22, function()
        W.Confirm("RESET_ALL", "Wipe account-wide loot and this character’s lifetime, recent loot, session and history?", function() LL.Ledger.ResetAll() end)
    end)
    resetAll:SetPoint("BOTTOMRIGHT", -16, 16)
    local resetNote = W.CreateLabel(canvas, "GameFontHighlightSmall", "|cffff6666Permanently deletes loot history|r", "RIGHT")
    resetNote:SetPoint("RIGHT", resetAll, "LEFT", -8, 0)

    canvas.minimapCheck = W.CreateCheckbox(canvas, "Show minimap button",
        "The addon is always available from the minimap's addon menu; this adds a classic button around the minimap too.",
        function(checked)
            settings().minimapButton = checked
            UI.SetMinimapButtonShown(checked)
            LL.Fire("SETTINGS_CHANGED")
        end)
    canvas.minimapCheck:SetPoint("TOPLEFT", title, "BOTTOMLEFT", -4, -66)

    canvas.unclaimedCheck = W.CreateCheckbox(canvas, "Show loot other players picked up",
        "Items that dropped from a mob but went to someone else are shown dimmed and never counted toward your totals.",
        function(checked)
            settings().showUnclaimed = checked
            LL.Fire("SETTINGS_CHANGED")
        end)
    canvas.unclaimedCheck:SetPoint("TOPLEFT", canvas.minimapCheck, "TOPLEFT", 315, 0)

    canvas.portraitCheck = W.CreateCheckbox(canvas, "Show portraits",
        "Show portraits and source icons next to loot entry headings.",
        function(checked)
            settings().showPortraits = checked
            LL.Fire("SETTINGS_CHANGED")
        end)
    canvas.portraitCheck:SetPoint("TOPLEFT", canvas.minimapCheck, "BOTTOMLEFT", 0, -4)

    canvas.skinRow = CreateFrame("Frame", nil, canvas)
    canvas.skinRow:SetSize(300, 26)
    canvas.skinRow:SetPoint("TOPLEFT", canvas.portraitCheck, "BOTTOMLEFT", 4, -4)
    local skinLabel = W.CreateLabel(canvas.skinRow, "GameFontHighlight", "Window style:", "LEFT")
    skinLabel:SetPoint("LEFT")
    canvas.skinButtons = {}
    local previous = skinLabel
    for _, style in ipairs({{"modern", "Modern"}, {"blizzard", "Blizzard"}, {"runelite", "RuneLite"}}) do
        local skin = style[1]
        local button = W.CreateButton(canvas.skinRow, style[2], 62, 22, function()
            if settings().skin == skin then return end
            settings().skin = skin
            if UI.Rebuild then UI.Rebuild() end
            refreshToggles()
            LL.Fire("SETTINGS_CHANGED")
        end)
        button:SetPoint("LEFT", previous, "RIGHT", 3, 0)
        canvas.skinButtons[skin] = button
        previous = button
    end

    canvas.fadeCheck = W.CreateCheckbox(canvas, "Fade when not hovered",
        "Fade the loot window and compact strip when the cursor is outside.", function(checked)
            settings().fadeWhenInactive = checked
            LL.Fire("SETTINGS_CHANGED")
        end)
    canvas.fadeCheck:SetPoint("TOPLEFT", canvas.skinRow, "BOTTOMLEFT", -4, -4)
    canvas.opacityLabel = W.CreateLabel(canvas, "GameFontHighlightSmall", "Inactive opacity: 50%", "LEFT")
    canvas.opacityLabel:SetPoint("TOPLEFT", canvas.fadeCheck, "BOTTOMLEFT", 4, -4)
    canvas.opacitySlider = CreateFrame("Slider", nil, canvas, "OptionsSliderTemplate")
    canvas.opacitySlider:SetPoint("TOPLEFT", canvas.opacityLabel, "BOTTOMLEFT", 0, -4)
    canvas.opacitySlider:SetSize(220, 18)
    canvas.opacitySlider:SetMinMaxValues(10, 100)
    canvas.opacitySlider:SetValueStep(5)
    if canvas.opacitySlider.SetObeyStepOnDrag then canvas.opacitySlider:SetObeyStepOnDrag(true) end
    canvas.opacitySlider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        settings().inactiveOpacity = value / 100
        canvas.opacityLabel:SetText("Inactive opacity: " .. value .. "%")
    end)
    local appearanceTitle = W.CreateLabel(canvas, "GameFontNormal", "Appearance", "LEFT")
    appearanceTitle:SetPoint("BOTTOMLEFT", canvas.minimapCheck, "TOPLEFT", 4, 4)
    local trackingTitle = W.CreateLabel(canvas, "GameFontNormal", "Tracking", "LEFT")
    trackingTitle:SetPoint("BOTTOMLEFT", canvas.unclaimedCheck, "TOPLEFT", 4, 4)
    local filterTitle = W.CreateLabel(canvas, "GameFontNormal", "Filtered items", "LEFT")
    canvas.characterCheck = W.CreateCheckbox(canvas, "All Time: current character only",
        "Off: account-wide history. On: this character’s loot recorded since the feature was installed.",
        function(checked)
            settings().characterLifetime = checked
            LL.Fire("SETTINGS_CHANGED")
        end)
    canvas.characterCheck:SetPoint("TOPLEFT", canvas.unclaimedCheck, "BOTTOMLEFT", 0, -4)
    canvas.dungeonRunsCheck = W.CreateCheckbox(canvas, "Separate dungeon runs on entry",
        "Start a new record on dungeon entry instead of resuming an unfinished run.",
        function(checked)
            settings().separateDungeonRuns = checked
        end)
    canvas.dungeonRunsCheck:SetPoint("TOPLEFT", canvas.characterCheck, "BOTTOMLEFT", 0, -4)
    canvas.loginSessionCheck = W.CreateCheckbox(canvas, "Start new session on login",
        "Archive the previous session on login and offer to continue it. Reloading the UI does not start a new session.",
        function(checked) settings().newSessionOnLogin = checked end)
    canvas.loginSessionCheck:SetPoint("TOPLEFT", canvas.dungeonRunsCheck, "BOTTOMLEFT", 0, -4)
    canvas.autoMergeZoneCheck = W.CreateCheckbox(canvas, "Auto-merge previous zone sessions",
        "Automatically resume eligible unfinished zone or dungeon sessions instead of asking Merge session or New session. Confirmed resets and declined sessions stay separate.",
        function(checked) settings().autoMergeZoneSessions = checked end)
    canvas.autoMergeZoneCheck:SetPoint("TOPLEFT", canvas.loginSessionCheck, "BOTTOMLEFT", 0, -4)
    canvas.allVendorSalesCheck = W.CreateCheckbox(canvas, "Count all vendor sales",
        "Include all confirmed visible vendor proceeds in totals and gold/hour, even from items obtained before the selected scope. Off: count only sales linked to acquisitions in that scope. Unlinked acquisitions or sales across sessions may be double-counted.",
        function(checked)
            settings().countAllVendorSales = checked
            LL.Fire("SETTINGS_CHANGED")
        end)
    canvas.allVendorSalesCheck:SetPoint("TOPLEFT", canvas.autoMergeZoneCheck, "BOTTOMLEFT", 0, -4)
    canvas.mobTooltipCheck = W.CreateCheckbox(canvas, "Show mob and node loot averages",
        "Show lifetime loot value per recorded kill, skin or gathering node.", function(checked)
            settings().mobLootTooltip = checked
            LL.Fire("SETTINGS_CHANGED")
        end)
    canvas.mobTooltipCheck:SetPoint("TOPLEFT", canvas.opacitySlider, "BOTTOMLEFT", -4, -30)
    local tooltipTitle = W.CreateLabel(canvas, "GameFontNormal", "World tooltips", "LEFT")
    tooltipTitle:SetPoint("BOTTOMLEFT", canvas.mobTooltipCheck, "TOPLEFT", 4, 4)
    canvas.mobTooltipCharacterCheck = W.CreateCheckbox(canvas, "World tooltips: current character only",
        "Off: account-wide averages. On: current character lifetime averages.", function(checked)
            settings().mobTooltipCharacterOnly = checked
            LL.Fire("SETTINGS_CHANGED")
        end)
    canvas.mobTooltipCharacterCheck:SetPoint("TOPLEFT", canvas.mobTooltipCheck, "BOTTOMLEFT", 0, -4)
    canvas.bundledSamplesCheck = W.CreateCheckbox(canvas, "Use bundled farming estimates",
        "Combine reviewed shared loot estimates with your solo samples, unless your account appears to contain the bundled observations. Does not add to your loot history or earnings.", function(checked)
            settings().useBundledSamples = checked
            LL.Fire("SETTINGS_CHANGED")
        end)
    canvas.bundledSamplesCheck:SetPoint("TOPLEFT", canvas.mobTooltipCharacterCheck, "BOTTOMLEFT", 0, -4)
    canvas.historyLimits = {}
    canvas.historyWidgets = {}
    local function historyLimit(key, label, history, anchor)
        local caption = W.CreateLabel(canvas, "GameFontHighlightSmall", label .. " (0 = unlimited)", "LEFT")
        caption:SetPoint("TOP", anchor, "BOTTOM", 0, -20)
        caption:SetPoint("LEFT", canvas, "LEFT", 335, 0)
        caption:SetPoint("RIGHT", canvas, "RIGHT", -16, 0)
        caption:SetWordWrap(true)
        local edit = CreateFrame("EditBox", nil, canvas, "InputBoxTemplate")
        edit:SetSize(60, 22)
        edit:SetPoint("TOPLEFT", caption, "BOTTOMLEFT", 5, -4)
        edit:SetAutoFocus(false)
        edit:SetFontObject(GameFontHighlight)
        edit:SetTextInsets(5, 5, 0, 0)
        edit:SetJustifyH("CENTER")
        edit:SetTextColor(1, 1, 1)
        edit:SetMaxLetters(6)
        local function refresh()
            edit:SetText(tostring(settings()[key] or 100))
            edit:SetCursorPosition(0)
        end
        local apply = W.CreateButton(canvas, "Apply", 60, 22, function()
            local n = tonumber(edit:GetText())
            if not n or n < 0 or n % 1 ~= 0 then refresh(); return end
            local records = history()
            local function save()
                settings()[key] = n
                if n > 0 then while #records > n do table.remove(records) end end
                refresh()
                LL.Fire("HISTORY_CHANGED")
            end
            if n > 0 and #records > n then
                W.Confirm("LIMIT_" .. key, "Delete the oldest " .. (#records-n) .. " archived records for this character?", save)
            else save() end
        end)
        apply:SetPoint("LEFT", edit, "RIGHT", 8, 0)
        edit:SetScript("OnEscapePressed", function(self) refresh(); self:ClearFocus() end)
        edit:SetScript("OnEnterPressed", function(self) self:ClearFocus(); apply:Click() end)
        canvas.historyLimits[key] = edit
        for _, widget in ipairs({caption, edit, apply}) do canvas.historyWidgets[#canvas.historyWidgets+1] = widget end
        edit:HookScript("OnShow", refresh)
        refresh()
        return apply, caption
    end
    local sessionLimit = historyLimit("sessionHistoryLimit", "Session limit", LL.Session.History, canvas.allVendorSalesCheck)
    historyLimit("zoneHistoryLimit", "Zone history limit", LL.Ledger.ZoneHistory, sessionLimit)
    local groupTitle = W.CreateLabel(canvas, "GameFontNormal", "Categories (display only)", "LEFT")
    groupTitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -66)
    canvas.groupChecks, canvas.visibilityChecks = {}, {}
    local groupable = {}
    for _, opt in ipairs(LL.Report.GroupOptions) do groupable[opt[1]] = true end
    local showTitle = W.CreateLabel(canvas, "GameFontHighlightSmall", "Show", "LEFT")
    showTitle:SetPoint("TOPLEFT", groupTitle, "BOTTOMLEFT", 0, -4)
    local combineTitle = W.CreateLabel(canvas, "GameFontHighlightSmall", "Combine", "LEFT")
    combineTitle:SetPoint("LEFT", showTitle, "LEFT", 210, 0)
    for i, opt in ipairs(LL.Report.CategoryOptions) do
        local key = opt[1]
        local check = W.CreateCheckbox(canvas, opt[2], "Hide from reports and totals without deleting recorded loot.", function(checked)
            settings()["show_" .. key] = checked
            LL.Fire("SETTINGS_CHANGED")
        end)
        check:SetPoint("TOPLEFT", showTitle, "BOTTOMLEFT", -4, -2-(i-1)*22)
        canvas.visibilityChecks[key] = check
        if groupable[key] then
            local combine = W.CreateCheckbox(canvas, "", "Combine sources in this category.", function(checked)
                settings()["group_" .. key] = checked
                LL.Fire("SETTINGS_CHANGED")
            end)
            combine:SetPoint("LEFT", check, "LEFT", 210, 0)
            canvas.groupChecks[key] = combine
        end
    end
    canvas.hideZeroQuests = W.CreateCheckbox(canvas, "Hide zero-value quests", "Hide quests with no gold or priced rewards; keep unknown prices visible.", function(checked)
        settings().hideZeroQuests = checked; LL.Fire("SETTINGS_CHANGED")
    end)
    canvas.hideQuestItems = W.CreateCheckbox(canvas, "Hide quest items", "Hide items in the Quest item class without deleting history.", function(checked)
        settings().hideQuestItems = checked; LL.Fire("SETTINGS_CHANGED")
    end)
    canvas.hideZeroQuests:SetPoint("TOPLEFT", showTitle, "BOTTOMLEFT", 265, -24)
    canvas.hideQuestItems:SetPoint("TOPLEFT", canvas.hideZeroQuests, "BOTTOMLEFT", 0, -4)
    -- Separate the category and item-filter panels to preserve vertical space.
    local questTitle = W.CreateLabel(canvas, "GameFontNormal", "Quest filters", "LEFT")
    questTitle:SetPoint("BOTTOMLEFT", canvas.hideZeroQuests, "TOPLEFT", 4, 4)
    local categoryPanel = {canvas.hideZeroQuests, canvas.hideQuestItems, questTitle}
    for _, check in pairs(canvas.visibilityChecks) do categoryPanel[#categoryPanel+1] = check end
    for _, check in pairs(canvas.groupChecks) do categoryPanel[#categoryPanel+1] = check end
    categoryPanel[#categoryPanel+1] = groupTitle
    categoryPanel[#categoryPanel+1] = showTitle
    categoryPanel[#categoryPanel+1] = combineTitle
    filterTitle:SetPoint("TOPLEFT", groupTitle, "TOPLEFT", 0, 0)
    local filterDesc = W.CreateLabel(canvas, "GameFontHighlightSmall",
        "Right-click an item in the ledger to filter it. Filtered loot is never tracked and is hidden from history. Actual purchase expenditure is unaffected.", "LEFT")
    filterDesc:SetPoint("TOPLEFT", filterTitle, "BOTTOMLEFT", 0, -4)
    filterDesc:SetPoint("RIGHT", canvas, "RIGHT", -16, 0)
    filterDesc:SetWordWrap(true)

    canvas.clearButton = W.CreateButton(canvas, "Clear all", 90, 22, function()
        W.Confirm("CLEAR_FILTERS", "Remove every item filter?", function()
            for _, entry in ipairs(LL.Ledger.Filters()) do LL.Ledger.Unfilter(entry.itemKey) end
        end)
    end)
    canvas.clearButton:SetPoint("BOTTOMRIGHT", -16, 16)

    local inset = CreateFrame("Frame", nil, canvas, "InsetFrameTemplate")
    inset:SetPoint("TOPLEFT", filterDesc, "BOTTOMLEFT", 0, -8)
    inset:SetPoint("BOTTOMRIGHT", canvas.clearButton, "TOPRIGHT", 0, 8)
    inset:SetPoint("LEFT", canvas, "LEFT", 16, 0)

    local scroll = CreateFrame("ScrollFrame", nil, inset, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", -26, 4)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    scroll:SetScript("OnSizeChanged", function(self) child:SetWidth(self:GetWidth()) end)
    canvas.filterChild = child

    canvas.filterEmpty = W.CreateLabel(inset, "GameFontDisable", "Nothing filtered.", "CENTER")
    canvas.filterEmpty:SetPoint("TOP", 0, -12)

    -- Separate panel: no extra controls in the already-full General columns.
    local priceTitle = W.CreateLabel(canvas, "GameFontNormal", "Equipment valuation", "LEFT")
    priceTitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -66)
    local pricePanel = {priceTitle}
    canvas.priceChecks = {}
    local previous = priceTitle
    for _, option in ipairs({
        {"auction", "Vendor or auction", "Use the highest vendor or auction price for transferable loot."},
        {"disenchant", "Vendor or disenchant", "Ignore the equipment's auction price. Use the higher of vendor proceeds and normal expected disenchant proceeds."},
        {"salvager", "Vendor or Arcane Salvager", "Use the higher of vendor proceeds and expected disenchant proceeds with the estimated Arcane Salvager bonus, even when the buff is inactive."},
    }) do
        local mode = option[1]
        local check = W.CreateCheckbox(canvas, option[2], option[3], function()
            settings().equipmentPricing = mode
            refreshToggles()
            LL.Pricing.Flush()
        end)
        check:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", previous == priceTitle and -4 or 0, -8)
        canvas.priceChecks[mode] = check
        pricePanel[#pricePanel+1] = check
        previous = check
    end
    local priceNote = W.CreateLabel(canvas, "GameFontHighlightSmall",
        "Disenchant modes cover uncommon, rare and epic weapons and armor. Bind-on-pickup gear can only use DE value if this character knows Disenchant. Nontransferable items never use direct auction prices. Estimates use Disenchant Buddy and material auction prices after a 5% cut; missing estimates fall back to vendor.", "LEFT")
    priceNote:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 4, -12)
    priceNote:SetPoint("RIGHT", canvas, "RIGHT", -16, 0)
    priceNote:SetWordWrap(true)
    pricePanel[#pricePanel+1] = priceNote

    local generalButton = W.CreateButton(canvas, "General", 100, 22)
    generalButton:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
    local categoriesButton = W.CreateButton(canvas, "Categories", 100, 22)
    categoriesButton:SetPoint("LEFT", generalButton, "RIGHT", 4, 0)
    local filtersButton = W.CreateButton(canvas, "Filtered items", 100, 22)
    filtersButton:SetPoint("LEFT", categoriesButton, "RIGHT", 4, 0)
    local pricingButton = W.CreateButton(canvas, "Pricing", 100, 22)
    pricingButton:SetPoint("LEFT", filtersButton, "RIGHT", 4, 0)
    local generalPanel = {canvas.minimapCheck, canvas.unclaimedCheck, canvas.portraitCheck, canvas.skinRow, canvas.fadeCheck, canvas.opacityLabel, canvas.opacitySlider,
        canvas.characterCheck, canvas.dungeonRunsCheck, canvas.loginSessionCheck, canvas.autoMergeZoneCheck, canvas.allVendorSalesCheck, canvas.mobTooltipCheck, canvas.mobTooltipCharacterCheck, canvas.bundledSamplesCheck, appearanceTitle, trackingTitle, tooltipTitle,
        resetAll, resetNote}
    for _, widget in ipairs(canvas.historyWidgets or {}) do generalPanel[#generalPanel+1] = widget end
    local function selectPanel(panel)
        for _, widget in ipairs(generalPanel) do widget:SetShown(panel == "general") end
        for _, widget in ipairs(categoryPanel) do widget:SetShown(panel == "categories") end
        for _, widget in ipairs({filterTitle, filterDesc, inset, canvas.clearButton}) do widget:SetShown(panel == "filters") end
        generalButton:SetEnabled(panel ~= "general")
        for _, widget in ipairs(pricePanel) do widget:SetShown(panel == "pricing") end
        categoriesButton:SetEnabled(panel ~= "categories")
        pricingButton:SetEnabled(panel ~= "pricing")
        filtersButton:SetEnabled(panel ~= "filters")
    end
    generalButton:SetScript("OnClick", function() selectPanel("general") end)
    categoriesButton:SetScript("OnClick", function() selectPanel("categories") end)
    filtersButton:SetScript("OnClick", function() selectPanel("filters") end)
    pricingButton:SetScript("OnClick", function() refreshToggles(); selectPanel("pricing") end)
    selectPanel("general")
    canvas:SetScript("OnShow", function()
        refreshToggles()
        refreshFilters()
    end)
end

local registerError
local fallbackWindow

local function register()
    if category then return true end
    if not canvas then
        local ok, err = pcall(buildCanvas)
        if not ok then
            registerError = "canvas: " .. tostring(err)
            canvas = nil
            return false
        end
    end
    if not (Settings and Settings.RegisterCanvasLayoutCategory) then
        registerError = "Settings.RegisterCanvasLayoutCategory is missing"
        return false
    end
    local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, canvas, "LootTracker")
    if not ok or not cat then
        registerError = "register: " .. tostring(cat)
        return false
    end
    category = cat
    if Settings.RegisterAddOnCategory then
        local okAdd, errAdd = pcall(Settings.RegisterAddOnCategory, category)
        if not okAdd then registerError = "addon category: " .. tostring(errAdd) end
    end
    return true
end

-- Same canvas in a plain window, for when the game's panel can't host it.
local function openFallback(reason)
    if not canvas then
        local ok, err = pcall(buildCanvas)
        if not ok then
            LL.Print("Settings could not be built: " .. tostring(err))
            return
        end
    end
    if not fallbackWindow then
        fallbackWindow = W.CreateWindow("ForeverLedgerSettingsFrame", "LootTracker Settings", 640, 520)
        W.SetPortrait(fallbackWindow, "Interface\\Icons\\INV_Misc_Gear_01")
        tinsert(UISpecialFrames, "ForeverLedgerSettingsFrame")
        canvas:SetParent(fallbackWindow)
        canvas:ClearAllPoints()
        canvas:SetPoint("TOPLEFT", 4, -28)
        canvas:SetPoint("BOTTOMRIGHT", -4, 4)
        canvas:Show()
        if reason then LL.Print("|cffaaaaaaUsing a standalone settings window (" .. tostring(reason) .. ").|r") end
    end
    fallbackWindow:Show()
end

function UI.OpenSettings()
    if fallbackWindow then
        openFallback()
        return
    end
    if register() and Settings.OpenToCategory then
        local id = category.GetID and category:GetID() or category.ID or category
        local ok, err = pcall(Settings.OpenToCategory, id)
        if ok then return end
        registerError = "open: " .. tostring(err)
    end
    openFallback(registerError)
end

function UI.SettingsStatus()
    return category and "registered in the Settings panel" or ("not registered: " .. tostring(registerError))
end

LL.On("DB_READY", function() register() end)
LL.On("FILTERS_CHANGED", function()
    if canvas and canvas:IsShown() then refreshFilters() end
end)
