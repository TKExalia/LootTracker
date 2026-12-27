-- Main window: the loot ledger itself, plus the compact strip it
-- collapses into. Everything shown comes from Report.Build; this file
-- only lays it out.

local _, LL = ...

local W = LL.Widgets
local UI = LL.UI or {}
LL.UI = UI

local DEFAULT_WIDTH, DEFAULT_HEIGHT = 440, 520
local MIN_WIDTH, MIN_HEIGHT = 340, 260
local GREY = "|cffaaaaaa"
local SEP = "  |cff777777·|r  "

local window, strip, list
local lastReport, lastScope, lastHourSnapshot
local historyEntry, displayedHistoryEntry
local searchText = ""
local iconsPerRow = 8
local refreshScheduled = false
local ticker

local function settings() return LL.DB.settings end

-- ---------------------------------------------------------------------
-- Element data
-- ---------------------------------------------------------------------

local function iconGap() return W.IsRuneLite() and 0 or W.ICON_GAP end
local function rowHeight() return W.IsRuneLite() and W.ICON_SIZE or W.ROW_HEIGHT end
local function headerHeight() return W.IsRuneLite() and (settings().showPortraits ~= false and 44 or 32) or W.HEADER_HEIGHT end

local function buildElements(report)
    local elements = {}
    for _, sec in ipairs(report.sections) do
        elements[#elements + 1] = { kind = "header", section = sec, height = headerHeight() }
        if not sec.collapsed then
            local entries = sec.entries
            for i = 1, #entries, iconsPerRow do
                local row = { kind = "row", section = sec, entries = {}, height = rowHeight() }
                for j = i, math.min(i + iconsPerRow - 1, #entries) do
                    row.entries[#row.entries + 1] = entries[j]
                end
                elements[#elements + 1] = row
            end
        end
    end
    return elements
end

local function collapseKey(sec)
    return sec.group and ("group_" .. sec.group) or (sec.isOther and "other" or sec.npcID)
end

-- ---------------------------------------------------------------------
-- Header element
-- ---------------------------------------------------------------------

local function categoryMenu(owner, title, entries, cat)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        W.ContextMenu(owner, title, entries)
        return
    end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(title or "Categories")
        for _, opt in ipairs(LL.Report.GroupOptions) do
            if opt[1] == cat then
                local key = "group_" .. cat
                root:CreateButton((settings()[key] and "Ungroup " or "Group ") .. opt[2], function()
                    settings()[key] = not settings()[key]
                    LL.Fire("SETTINGS_CHANGED")
                end)
                break
            end
        end
        for _, opt in ipairs(LL.Report.CategoryOptions) do
            if opt[1] == cat then
                root:CreateButton("Hide " .. opt[2], function()
                    settings()["show_" .. cat] = false
                    LL.Fire("SETTINGS_CHANGED")
                end)
                break
            end
        end
        local restore
        for _, opt in ipairs(LL.Report.CategoryOptions) do
            local key = "show_" .. opt[1]
            if settings()[key] == false then
                restore = restore or root:CreateButton("Show hidden categories")
                restore:CreateButton(opt[2], function()
                    settings()[key] = true
                    LL.Fire("SETTINGS_CHANGED")
                end)
            end
        end
        for _, entry in ipairs(entries) do root:CreateButton(entry.text, entry.func) end
    end)
end

local function onHeaderClick(frame, button)
    local sec = frame.section
    if not sec then return end
    if button == "RightButton" then
        local entries = {}
        if not sec.group then
        local targets = LL.Ledger.RemovalTargets(lastScope, displayedHistoryEntry)
        entries = {{ text = "Remove source from this record", func = function()
            W.Confirm("REMOVE_SOURCE_SCOPED", "Remove " .. sec.name .. " from this record only?", function()
                LL.Ledger.RemoveScoped(targets, sec.npcID)
            end)
        end }}
        end
        categoryMenu(frame, sec.name, entries, sec.group or sec.category or (sec.isOther and "other"))
        return
    end
    local key = collapseKey(sec)
    if settings().collapsed[key] then settings().collapsed[key] = nil else settings().collapsed[key] = true end
    UI.Refresh()
end

local function showHeaderTooltip(frame)
    local sec = frame.section
    if not sec then return end
    if LL.Report.IsPurchaseCategory(sec.category) then
        GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
        GameTooltip:SetText(sec.name, 1, 1, 1)
        GameTooltip:AddDoubleLine("Confirmed gold spent", LL.FormatMoney(sec.value), 1, 1, 1, 1, 0.35, 0.35)
        GameTooltip:AddLine("Deducted from total value and gold/hour.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
        return
    end
    local scope = lastScope or "session"
    local snapshot = displayedHistoryEntry and displayedHistoryEntry.snapshot or LL.Ledger.Snapshot(scope)
    local current, unit, count, partial = LL.Report.SourceAverage(sec, snapshot)
    if not unit then return end
    local lifetime, _, lifeCount, lifePartial = LL.Report.SourceAverage(sec, LL.Ledger.Snapshot("alltime"))
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    GameTooltip:SetText(sec.name, 1, 1, 1)
    GameTooltip:AddLine("Average loot value per " .. unit, 0.8, 0.8, 0.8)
    if sec.nodeCount then
        GameTooltip:AddLine("Unique observed nodes (repeated taps count once).", 0.8, 0.8, 0.8, true)
        if sec.goldPerHour then
            GameTooltip:AddDoubleLine("Value / hour", LL.FormatMoney(math.floor(sec.goldPerHour + 0.5)), 1, 1, 1, 1, 1, 1)
        end
    end
    local function add(label, value, n, missing, compare)
        local red, green, blue = 1, 1, 1
        if compare and value and lifetime and not missing and not lifePartial then
            if value > lifetime then red, green, blue = 0.3, 1, 0.3
            elseif value < lifetime then red, green, blue = 1, 0.3, 0.3 end
        end
        local text = value and ((missing and "~" or "") .. LL.FormatMoney(math.floor(value + 0.5)) .. " (" .. n .. ")") or "--"
        GameTooltip:AddDoubleLine(label, text, 1, 1, 1, red, green, blue)
    end
    if scope ~= "alltime" then
        local label = displayedHistoryEntry and "Selected record" or ({session="This Session", hour="Last Hour", zone="This Zone / Dungeon"})[scope]
        add(label, current, count, partial, true)
    end
    add(settings().characterLifetime and "All Time (Character)" or "All Time (Account)", lifetime, lifeCount, lifePartial, false)
    if partial or lifePartial then GameTooltip:AddLine("~ Some loot has no known price", 0.7, 0.7, 0.7) end
    GameTooltip:Show()
end

local function buildHeader(frame)
    frame.built = true
    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    frame:SetScript("OnClick", onHeaderClick)
    frame:SetScript("OnEnter", showHeaderTooltip)
    local function hideTooltip(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end
    frame:SetScript("OnLeave", hideTooltip)
    frame:HookScript("OnHide", hideTooltip)

    if W.IsRuneLite() then
        local bg = frame:CreateTexture(nil, "BACKGROUND")
        bg:SetPoint("TOPLEFT", 0, -4)
        bg:SetPoint("BOTTOMRIGHT", 0, 0)
        bg:SetColorTexture(0.075, 0.075, 0.075, 1)
    end
    local highlight = frame:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, W.IsModern() and 0.035 or 0.06)

    local line = frame:CreateTexture(nil, "BACKGROUND")
    line:SetPoint("BOTTOMLEFT", 2, 0)
    line:SetPoint("BOTTOMRIGHT", -2, 0)
    line:SetHeight(1)
    line:SetColorTexture(1, 1, 1, W.IsModern() and 0.05 or 0.08)

    -- Two short strokes form a disclosure chevron without relying on font glyphs.
    frame.disclosure = {}
    for i = 1, 2 do
        local stroke = frame:CreateTexture(nil, "OVERLAY")
        stroke:SetColorTexture(0.8, 0.8, 0.8, 1)
        stroke:SetSize(7, 2)
        frame.disclosure[i] = stroke
    end
    frame.portrait = W.CreatePortrait(frame, W.ICON_SIZE)
    frame.portrait:SetPoint("LEFT", 18, 0)

    frame.name = W.CreateLabel(frame, "GameFontNormal", nil, "LEFT")
    frame.kills = W.CreateLabel(frame, "GameFontHighlightSmall", nil, "LEFT")
    frame.value = W.CreateLabel(frame, "GameFontHighlight", nil, "RIGHT")
    frame.value:SetPoint("RIGHT", -8, 0)
    if W.IsModern() then
        local T = W.THEME
        frame:HookScript("OnEnter", function(self)
            if self.section and not self.section.unnamed then self.name:SetTextColor(unpack(T.accent)) end
        end)
        frame:HookScript("OnLeave", function(self)
            self.name:SetTextColor(unpack(T.text))
        end)
    end
end

local function initHeader(frame, data)
    if not frame.built then buildHeader(frame) end
    local sec = data.section
    frame.section = sec
    frame:SetHeight(headerHeight())

    local showPortrait = settings().showPortraits ~= false
    if showPortrait then
        frame.portrait:Show()
        if sec.group or sec.isOther or (sec.npcID and sec.npcID < 0) then
            frame.portrait:ShowFallback()
            local id = sec.npcID
            local texture
            if sec.group then
                local icons = {roll = "Interface\\LFGFrame\\LFG-Eye", corpse = W.SKULL_ICON, skin = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01", quest = "Interface\\AddOns\\" .. LL.ADDON_NAME .. "\\Textures\\QuestMarker.tga", object = "Interface\\Icons\\INV_Misc_Bag_10", mining = "Interface\\Icons\\Trade_Mining", herbalism = "Interface\\Icons\\Trade_Herbalism", container = "Interface\\Icons\\INV_Misc_Bag_10", scroll = LL.Items.Icon(211780) or "Interface\\Icons\\INV_Scroll_03"}
                texture = icons[sec.group]
            elseif sec.isOther then
                texture = "Interface\\Icons\\INV_Misc_QuestionMark"
            elseif sec.category == "herbalism" then
                texture = "Interface\\Icons\\Trade_Herbalism"
            elseif sec.category == "mining" then
                texture = "Interface\\Icons\\Trade_Mining"
            elseif sec.category == "scroll" then
                texture = LL.Items.Icon(-id-1000) or "Interface\\Icons\\INV_Scroll_03"
            elseif id == -6 then
                texture = "Interface\\Icons\\Trade_BlackSmithing"
            elseif id == -7 then
                texture = "Interface\\Icons\\INV_Misc_Coin_02"
            elseif id == -9 then
                texture = "Interface\\Icons\\INV_Misc_Bag_07"
            elseif id == -8 then
                texture = "Interface\\Icons\\INV_Misc_Bag_10"
            elseif id == -1 then
                texture = "Interface\\Icons\\Trade_Fishing"
            elseif id == -2 or (id and id < 0 and (-id) % 1 == 0.125) then
                texture = "Interface\\Icons\\Spell_Holy_RemoveCurse"
                if C_Spell and C_Spell.GetSpellTexture then
                    texture = LL.Plain(C_Spell.GetSpellTexture(13262)) or texture
                end
            elseif id == -4 or (id and id < 0 and (-id) % 1 == 0.25) then
                texture = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01"
            elseif id == -3 then
                texture = LL.Items.Icon(279965)
            elseif id and id < 0 and (-id) % 1 == 0.75 then
                texture = "Interface\\AddOns\\" .. LL.ADDON_NAME .. "\\Textures\\QuestMarker.tga"
            elseif id and id < 0 and id % 1 ~= 0 then
                texture = "Interface\\Icons\\INV_Misc_Bag_10"
            elseif id and id <= -1000000000 then
                texture = "Interface\\LFGFrame\\LFG-Eye"
            elseif id and id < -1000 and id > -1000000000 then
                texture = LL.Items.Icon(-1000 - id)
            end
            frame.portrait.fallback:SetTexture(texture or W.COIN_ICON)
            if sec.group == "roll" or (id and id <= -1000000000) then
                frame.portrait.fallback:SetTexCoord(0, 0.125, 0, 0.25)
            else
                frame.portrait.fallback:SetTexCoord(0, 1, 0, 1)
            end
        elseif sec.npcID then
            frame.portrait.fallback:SetTexCoord(0, 1, 0, 1)
            frame.portrait.fallback:SetTexture(W.SKULL_ICON)
            frame.portrait:SetCreatureID(sec.npcID)
        else
            frame.portrait:ShowFallback()
        end
    else
        frame.portrait:Hide()
    end
    local first, second = frame.disclosure[1], frame.disclosure[2]
    first:ClearAllPoints()
    second:ClearAllPoints()
    if sec.collapsed then
        first:SetPoint("CENTER", frame, "LEFT", 8, 2)
        second:SetPoint("CENTER", frame, "LEFT", 8, -2)
        first:SetRotation(-math.pi / 4)
        second:SetRotation(math.pi / 4)
    else
        first:SetPoint("CENTER", frame, "LEFT", 6, 0)
        second:SetPoint("CENTER", frame, "LEFT", 10, 0)
        first:SetRotation(-math.pi / 4)
        second:SetRotation(math.pi / 4)
    end
    local left = showPortrait and (18 + W.ICON_SIZE + 6) or 20

    frame.name:ClearAllPoints()
    frame.name:SetPoint("LEFT", left, 0)
    local count = sec.nodeCount or sec.actions or ((sec.group == "corpse" or (sec.npcID and sec.npcID > 0)) and sec.kills)
    local suffix = count and (" x " .. count) or ""
    if sec.nodeCount then suffix = count .. (count == 1 and " node" or " nodes")
    elseif count and sec.category == "craft" then suffix = count .. " crafted"
    elseif count and sec.category == "vendor" then suffix = sec.countAllVendorSales and (count .. " sold") or string.format("%d/%d counted", sec.countedQty or 0, count)
    elseif count and LL.Report.IsPurchaseCategory(sec.category) then suffix = count .. " bought" end
    local seconds = lastReport and lastReport.totals.activeSeconds
    if count and seconds and seconds >= 60 and sec.category ~= "craft" and sec.category ~= "vendor" and not LL.Report.IsPurchaseCategory(sec.category) then
        suffix = suffix .. string.format(" (%.0f/hr)", count * 3600 / seconds)
    end
    local displayName = sec.name
    frame.name:SetText((sec.unnamed and GREY or "") .. displayName .. "|r")
    frame.name:SetWordWrap(false)
    if W.IsModern() then frame.name:SetTextColor(unpack(W.THEME.text)) end
    frame.value:SetText(LL.Report.IsPurchaseCategory(sec.category) and ("|cffff5555-" .. LL.FormatMoney(sec.value) .. "|r") or LL.FormatMoney(sec.value))
    frame.kills:ClearAllPoints()
    frame.kills:SetText(GREY .. suffix .. "|r")
    if count then
        frame.kills:SetPoint("RIGHT", frame.value, "LEFT", -8, 0)
        frame.kills:Show()
        frame.name:SetPoint("RIGHT", frame.kills, "LEFT", -2, 0)
    else
        frame.kills:Hide()
        frame.name:SetPoint("RIGHT", frame.value, "LEFT", -8, 0)
    end
end

-- ---------------------------------------------------------------------
-- Icon row element
-- ---------------------------------------------------------------------

local function dropScopeLabel(scope)
    if scope == "alltime" then
        return settings().characterLifetime and "All Time (Current Character)" or "All Time (Account-wide)"
    elseif scope == "zone" then
        local z = LL.Ledger.Zone()
        return z and z.inside and "This Dungeon" or "This Zone"
    end
    return scope == "hour" and "Last Hour" or "This Session"
end

local function showEntryTooltip(button)
    local entry = button.entry
    if not entry then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    if entry.kind == "coin" then
        GameTooltip:SetText("Coin", 1, 1, 1)
        GameTooltip:AddLine(LL.FormatMoney(entry.value), 1, 1, 1)
        if entry.npcID then
            local scope = lastScope or "session"
            local function addCoinStats(label, stats)
                local samples, hits = stats.coinSamples or 0, stats.coinHits or 0
                local rate = samples > 0 and string.format("%.2f%% (%d/%d)", hits * 100 / samples, hits, samples) or "No samples"
                local avg = hits > 0 and LL.FormatMoney(math.floor((stats.coinObserved or 0) / hits + 0.5)) or "-"
                local range = stats.coinMin and stats.coinMax and (LL.FormatMoney(stats.coinMin) .. " - " .. LL.FormatMoney(stats.coinMax)) or "-"
                GameTooltip:AddDoubleLine(label, rate .. "  ·  " .. avg .. " (" .. range .. ")", 1, 1, 1, 1, 1, 1)
            end
            GameTooltip:AddDoubleLine("Drop Stats", "Rate  ·  Avg Coin (Observed Range)", 1, 0.82, 0, 1, 0.82, 0)
            addCoinStats(dropScopeLabel(scope), entry)
            if scope ~= "alltime" then
                addCoinStats(dropScopeLabel("alltime"), LL.Ledger.Mobs("alltime")[entry.npcID] or {})
            end
        end
    else
        local shown = false
        if entry.link then shown = pcall(GameTooltip.SetHyperlink, GameTooltip, entry.link) end
        if not shown then
            local itemID = LL.Items.SplitKey(entry.itemKey)
            if itemID and GameTooltip.SetItemByID then shown = pcall(GameTooltip.SetItemByID, GameTooltip, itemID) end
        end
        if not shown then GameTooltip:SetText(entry.name or entry.itemKey, 1, 1, 1) end
        GameTooltip:AddLine(" ")
        if entry.unclaimed then
            GameTooltip:AddDoubleLine("Looted by others", "x" .. entry.count, 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
            GameTooltip:AddLine(GREY .. "Not counted toward your total|r")
        else
            local quantityLabel = entry.commerce == "craft" and "Crafted" or entry.commerce == "vendor" and "Sold" or LL.Report.IsPurchaseCategory(entry.commerce) and "Bought" or "Looted"
            GameTooltip:AddDoubleLine(quantityLabel, "x" .. entry.count, 1, 1, 1, 1, 1, 1)
            if (entry.consumed or 0) > 0 then GameTooltip:AddDoubleLine("Consumed (excluded from value)", "x" .. entry.consumed) end
            if LL.Report.IsPurchaseCategory(entry.commerce) then
                GameTooltip:AddDoubleLine("Average price paid", LL.FormatMoney(entry.unitPrice or 0), 1, 1, 1, 1, 1, 1)
                GameTooltip:AddDoubleLine("Gold spent", LL.FormatMoney(entry.purchaseCopper or 0), 1, 1, 1, 1, 0.35, 0.35)
                GameTooltip:AddLine(GREY .. "Deducted from total value and gold/hour.|r", nil, nil, nil, true)
            elseif entry.commerce == "vendor" then
                GameTooltip:AddDoubleLine("Gold received", LL.FormatMoney(entry.saleCopper or 0), 1, 1, 1, 1, 1, 1)
                GameTooltip:AddDoubleLine("Counted in this scope (" .. (entry.countedQty or 0) .. "/" .. entry.count .. ")", LL.FormatMoney(entry.value), 1, 1, 1, 1, 1, 1)
                GameTooltip:AddLine(GREY .. (entry.countAllVendorSales
                    and "All confirmed visible sales count, including earlier inventory. Unlinked acquisitions may be double-counted."
                    or "Only confirmed sales of items obtained in this scope count toward its total.") .. "|r", nil, nil, nil, true)
            elseif entry.unitPrice then
                GameTooltip:AddDoubleLine("Unit price", LL.FormatMoney(entry.unitPrice) .. " " .. GREY .. "(" .. tostring(entry.priceLabel) .. ")|r", 1, 1, 1, 1, 1, 1)
                GameTooltip:AddDoubleLine(entry.commerce == "craft" and "Remaining output value" or "Total", LL.FormatMoney(entry.value), 1, 1, 1, 1, 1, 1)
            else
                GameTooltip:AddLine(GREY .. "No price known yet|r")
            end
        end
        if entry.commerce == "craft" then
            GameTooltip:AddLine(GREY .. "Output value before material costs|r")
        end
        if entry.npcID then
            local scope = lastScope or "session"
            local function values(stats)
                local hits, samples = stats.dropHits or 0, stats.dropSamples or 0
                local rate = samples > 0 and hits / samples or nil
                local qty = (stats.quantityHits or 0) > 0 and (stats.quantitySamples or 0) > 0
                    and stats.dropQuantity / stats.quantityHits or nil
                return rate, qty, hits, samples
            end
            local function compare(label, value, baseline)
                if value == nil or baseline == nil then return label end
                -- Compare at displayed precision so identical-looking values stay neutral.
                if value > baseline then return "|cff55ff55" .. label .. "|r" end
                if value < baseline then return "|cffff5555" .. label .. "|r" end
                return label
            end
            local function addStats(label, stats, baseline)
                local rate, qty, hits, samples = values(stats)
                local rateText = rate and string.format("%.2f%% (%d/%d)", rate * 100, hits, samples) or "No samples"
                local qtyText = qty and string.format("%.2f", qty) or "-"
                if baseline then
                    local baseRate, baseQty = values(baseline)
                    local function rounded(v, scale)
                        return v and math.floor(v * scale + 0.5) or nil
                    end
                    rateText = compare(rateText, rounded(rate, 10000), rounded(baseRate, 10000))
                    qtyText = compare(qtyText, rounded(qty, 100), rounded(baseQty, 100))
                end
                local range = stats.quantityMin and stats.quantityMax
                    and string.format("%d-%d", stats.quantityMin, stats.quantityMax) or "-"
                GameTooltip:AddDoubleLine(label, rateText .. "  ·  " .. qtyText .. " (" .. range .. ")", 1, 1, 1, 1, 1, 1)
            end
            local lifetime
            if scope ~= "alltime" then
                local rec = LL.Ledger.Mobs("alltime")[entry.npcID] or {}
                lifetime = {
                    dropSamples = rec.dropSamples,
                    dropHits = (rec.dropHits or {})[entry.itemKey] or 0,
                    quantitySamples = rec.quantitySamples,
                    quantityHits = (rec.quantityHits or {})[entry.itemKey] or 0,
                    dropQuantity = (rec.dropQuantity or {})[entry.itemKey] or 0,
                    quantityMin = (rec.quantityMin or {})[entry.itemKey],
                    quantityMax = (rec.quantityMax or {})[entry.itemKey],
                }
            end
            GameTooltip:AddDoubleLine("Drop Stats", "Rate  ·  Avg Qty (Observed Range)", 1, 0.82, 0, 1, 0.82, 0)
            addStats(dropScopeLabel(scope), entry, lifetime)
            if lifetime then addStats(dropScopeLabel("alltime"), lifetime) end
        end
        GameTooltip:AddLine(GREY .. (LL.Report.IsPurchaseCategory(entry.commerce) and "Right-click for purchase options|r" or "Right-click for loot options|r"))
    end
    GameTooltip:Show()
end

local function onEntryClick(button, mouseButton)
    local entry = button.entry
    if not entry or mouseButton ~= "RightButton" then return end
    if button.grouped then
        categoryMenu(button, entry.name, {}, button.category)
        return
    end
    local targets = LL.Ledger.RemovalTargets(lastScope, displayedHistoryEntry)
    local npcID = button.sourceNPC
    local entries = {{ text = "Remove from this record", func = function()
        W.Confirm("REMOVE_ITEM_SCOPED", "Remove " .. (entry.name or "loot") .. " from this record only?", function()
            LL.Ledger.RemoveScoped(targets, npcID, entry)
        end)
    end }}
    if entry.kind == "item" and not LL.Report.IsPurchaseCategory(entry.commerce) then
        entries[#entries+1] = { text = "Filter this item", func = function()
            W.Confirm("FILTER_ITEM", string.format("Stop tracking %s and hide it everywhere?", entry.name or entry.itemKey), function()
                LL.Ledger.Filter(entry.itemKey, entry.name, entry.link)
            end)
        end }
    end
    categoryMenu(button, entry.name, entries, button.category)
end

local function acquireEntryButton(row, index)
    local button = row.buttons[index]
    if button then return button end
    button = W.CreateItemButton(row)
    button:SetScript("OnEnter", showEntryTooltip)
    button:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    button:HookScript("OnHide", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    button:SetScript("OnClick", onEntryClick)
    row.buttons[index] = button
    return button
end

local function initRow(frame, data)
    if not frame.built then
        frame.built = true
        frame.buttons = {}
        frame.cells = {}
    end
    frame:SetHeight(rowHeight())
    if W.IsRuneLite() then
        for i = 1, #data.entries do
            local cell = frame.cells[i]
            if not cell then
                cell = CreateFrame("Frame", nil, frame, "BackdropTemplate")
                cell:SetSize(W.ICON_SIZE, W.ICON_SIZE)
                cell:SetPoint("LEFT", (i - 1) * W.ICON_SIZE, 0)
                W.Backdrop(cell, {0.115, 0.115, 0.115, 1}, {0.16, 0.16, 0.16, 1})
                frame.cells[i] = cell
            end
            cell:Show()
        end
        for i = #data.entries + 1, #frame.cells do frame.cells[i]:Hide() end
    end
    local x = W.IsRuneLite() and 0 or 8
    for i, entry in ipairs(data.entries) do
        local button = acquireEntryButton(frame, i)
        button:ClearAllPoints()
        button:SetPoint("LEFT", x, 0)
        button.entry = entry
        button.sourceNPC = data.section.npcID
        button.grouped = data.section.group ~= nil
        button.category = data.section.group or data.section.category or (data.section.isOther and "other")
        local icon = entry.icon
        if type(icon) ~= "number" and type(icon) ~= "string" then icon = "Interface\\Icons\\INV_Misc_QuestionMark" end
        if entry.kind == "coin" then
            W.FillItemButton(button, LL.Report.CoinIcon(entry.value), 1, 1, nil, false)
            W.SetItemButtonCountText(button, LL.FormatMoneyShort(entry.value))
        else
            W.FillItemButton(button, icon, entry.count, entry.quality, entry.link, entry.unclaimed)
        end
        button:Show()
        x = x + W.ICON_SIZE + iconGap()
    end
    for i = #data.entries + 1, #frame.buttons do
        frame.buttons[i]:Hide()
        frame.buttons[i].entry = nil
    end
end

-- ---------------------------------------------------------------------
-- The list: ScrollBox when available, a plain ScrollFrame otherwise.
-- ---------------------------------------------------------------------

local function createScrollBoxList(parent)
    local scrollBox = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", 4, -4)
    scrollBox:SetPoint("BOTTOMRIGHT", -20, 4)
    local scrollBar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 2, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 2, 0)

    local view = CreateScrollBoxListLinearView()
    view:SetElementExtentCalculator(function(_, elementData) return elementData.height end)
    view:SetElementFactory(function(factory, elementData)
        if elementData.kind == "header" then
            factory("Button", initHeader)
        else
            factory("Frame", initRow)
        end
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

    local obj = { scrollBox = scrollBox, scrollBar = scrollBar }
    function obj:SetElements(elements)
        local provider = CreateDataProvider(elements)
        self.scrollBox:SetDataProvider(provider, ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition)
    end
    function obj:GetWidth() return self.scrollBox:GetWidth() end
    return obj
end

local function createScrollFrameList(parent)
    local rune = W.IsRuneLite()
    local scrollFrame
    if rune then scrollFrame = CreateFrame("ScrollFrame", nil, parent)
    else scrollFrame = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate") end
    scrollFrame:SetPoint("TOPLEFT", rune and 0 or 4, rune and 0 or -4)
    scrollFrame:SetPoint("BOTTOMRIGHT", rune and -9 or -26, rune and 0 or 4)
    if rune then
        local slider = CreateFrame("Slider", nil, parent)
        slider:SetOrientation("VERTICAL")
        slider:SetPoint("TOPRIGHT", -1, 0)
        slider:SetPoint("BOTTOMRIGHT", -1, 0)
        slider:SetWidth(7)
        slider:SetMinMaxValues(0, 1)
        slider:SetValueStep(1)
        local thumb = slider:CreateTexture(nil, "ARTWORK")
        thumb:SetColorTexture(0.42, 0.42, 0.42, 1)
        thumb:SetSize(6, 28)
        slider:SetThumbTexture(thumb)
        slider:SetScript("OnValueChanged", function(_, value) scrollFrame:SetVerticalScroll(value) end)
        local function sync()
            local range = math.max(0, scrollFrame:GetVerticalScrollRange())
            slider:SetMinMaxValues(0, math.max(1, range))
            slider:SetValue(math.min(range, scrollFrame:GetVerticalScroll()))
            slider:SetShown(range > 0)
        end
        scrollFrame:HookScript("OnScrollRangeChanged", sync)
        scrollFrame:HookScript("OnVerticalScroll", sync)
        scrollFrame:EnableMouseWheel(true)
        scrollFrame:SetScript("OnMouseWheel", function(self, delta)
            self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - delta * 36)))
        end)
        slider:Hide()
    end
    local child = CreateFrame("Frame", nil, scrollFrame)
    child:SetSize(1, 1)
    scrollFrame:SetScrollChild(child)
    local pools = { header = {}, row = {} }

    local obj = { scrollFrame = scrollFrame, child = child }
    local elements, offsets = {}, {}
    local function render()
        local top = scrollFrame:GetVerticalScroll()
        local bottom = top + scrollFrame:GetHeight()
        local used = { header = 0, row = 0 }
        local lo, hi = 1, #elements
        while lo <= hi do
            local mid = math.floor((lo + hi) / 2)
            if offsets[mid] + elements[mid].height <= top then lo = mid + 1 else hi = mid - 1 end
        end
        for i = lo, #elements do
            local data, y = elements[i], offsets[i]
            if y >= bottom then break end
            local pool = pools[data.kind]
            used[data.kind] = used[data.kind] + 1
            local frame = pool[used[data.kind]]
            if not frame then
                frame = CreateFrame(data.kind == "header" and "Button" or "Frame", nil, child)
                pool[used[data.kind]] = frame
            end
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", 0, -y)
            frame:SetPoint("TOPRIGHT", 0, -y)
            if data.kind == "header" then initHeader(frame, data) else initRow(frame, data) end
            frame:Show()
        end
        for kind, pool in pairs(pools) do
            for i = used[kind] + 1, #pool do pool[i]:Hide() end
        end
    end
    scrollFrame:HookScript("OnVerticalScroll", render)
    scrollFrame:HookScript("OnSizeChanged", render)
    function obj:SetElements(newElements)
        elements, offsets = newElements, {}
        local y = 0
        for i, data in ipairs(elements) do
            offsets[i] = y
            y = y + data.height
        end
        child:SetWidth(scrollFrame:GetWidth())
        child:SetHeight(math.max(y, 1))
        if scrollFrame:GetVerticalScroll() > math.max(0, y - scrollFrame:GetHeight()) then
            scrollFrame:SetVerticalScroll(math.max(0, y - scrollFrame:GetHeight()))
        end
        render()
    end
    function obj:GetWidth() return self.scrollFrame:GetWidth() end
    return obj
end

local function createList(parent)
    -- Reuse visible frames instead of replacing the ScrollBox provider on every refresh.
    -- Provider replacement releases all visible models, restarting their animations.
    return createScrollFrameList(parent), "scrollframe"
end

-- ---------------------------------------------------------------------
-- Summary and strip text
-- ---------------------------------------------------------------------

local function summaryMoney(copper)
    local text = LL.FormatMoney(copper)
    return copper <= -1 and ("|cffff5555" .. text .. "|r") or text
end

local function rateText(total, kills, seconds)
    if not seconds or seconds < 60 then return "--", "--" end
    local hours = seconds / 3600
    return summaryMoney(total / hours), string.format("%.0f", kills / hours)
end

local function sessionSummary(report)
    local t = report.totals
    local seconds = displayedHistoryEntry and t.activeSeconds or LL.Ledger.ScopeSeconds(lastScope)
    local gph = rateText(t.total, t.kills, seconds)
    if W.IsRuneLite() then
        return "Time: " .. LL.FormatDuration(seconds), "GPH: " .. gph, "Total: " .. summaryMoney(t.total)
    end
    return LL.FormatDuration(seconds), gph .. " /hr", summaryMoney(t.total)
end

local function allTimeSummary(report)
    local t = report.totals
    return string.format("%d %s", t.kills, t.kills == 1 and "kill" or "kills"), string.format("%d items", t.itemCount), summaryMoney(t.total)
end

local function setSummary(a, b, c)
    window.summary[1]:SetText(a)
    window.summary[2]:SetText(b)
    window.summary[3]:SetText(c)
    local allTime = lastScope == "alltime"
    if window.summaryAllTime ~= allTime and window.layoutSummary then
        window.layoutSummary()
    end
end

local function stripText(report)
    local t = report.totals
    local seconds = LL.Session.GetActiveSeconds()
    local gph = rateText(t.total, t.kills, seconds)
    return string.format("%s%s%s/hr%s%s", LL.FormatDuration(seconds), SEP, gph, SEP, summaryMoney(t.total))
end

local function layoutContent()
    local top = W.ContentTop() + (W.IsModern() and 26 or 0)
    local showHistory = lastScope == "session" or lastScope == "zone"
    local hasNote = window.note:GetText() and window.note:GetText() ~= ""
    local nextY = top + 43 + (hasNote and 14 or 0)
    window.historyOldest:SetPoint("TOPLEFT", 8, -nextY)
    window.historyLive:SetPoint("TOPRIGHT", -8, -nextY)
    window.inset:SetPoint("TOPLEFT", W.IsRuneLite() and 1 or 8, -(nextY + (showHistory and 24 or 0) + 24))
end

local function updateSummary()
    if not window or not window:IsShown() or not lastReport then return end
    if lastScope ~= "alltime" then
        setSummary(sessionSummary(lastReport))
        local archived = displayedHistoryEntry
        local canMerge = archived and ((lastScope == "session" and LL.Session.CanMergeActive(archived))
            or (lastScope == "zone" and LL.Ledger.CanMergeZone(archived)))
        window.restartButton:SetShown(not archived or not not canMerge)
        window.deleteHistoryButton:SetShown(not not archived)
        window.restartButton:ClearAllPoints()
        window.restartButton:SetPoint("CENTER", window, "BOTTOM", canMerge and -44 or 0, W.IsRuneLite() and 15 or (settings().skin == "blizzard" and 22 or 18))
        window.deleteHistoryButton:ClearAllPoints()
        window.deleteHistoryButton:SetPoint("CENTER", window, "BOTTOM", canMerge and 74 or 0, W.IsRuneLite() and 15 or (settings().skin == "blizzard" and 22 or 18))
        local z = lastScope == "zone" and LL.Ledger.Zone()
        window.restartButton:SetText(archived and "Merge into Current" or lastScope == "session" and "Archive Session" or lastScope == "hour" and "Reset Hour" or (z and z.inside and "Archive Dungeon" or "Archive Zone"))
        if lastReport.anyUnpriced then
            window.note:SetText(GREY .. "some items have no price yet|r")
        else
            window.note:SetText("")
        end
    else
        setSummary(allTimeSummary(lastReport))
        window.deleteHistoryButton:Hide()
        window.restartButton:ClearAllPoints()
        window.restartButton:SetPoint("CENTER", window, "BOTTOM", 0, W.IsRuneLite() and 15 or (settings().skin == "blizzard" and 22 or 18))
        window.restartButton:Show()
        window.restartButton:SetText("Reset All Time")
        window.note:SetText((settings().characterLifetime and "Current character" or "All characters") .. (lastReport.anyUnpriced and (GREY .. " - some items have no price yet|r") or ""))
    end
    layoutContent()
end

local stripReport
local function updateStrip()
    if not strip or not strip:IsShown() then return end
    stripReport = stripReport or LL.Report.Build("session", nil, true)
    strip.text:SetText(stripText(stripReport))
    strip:SetWidth(strip.text:GetStringWidth() + 44)
end

-- ---------------------------------------------------------------------
-- Refresh
-- ---------------------------------------------------------------------

local function computeIconsPerRow()
    if not list then return iconsPerRow end
    local width = list:GetWidth() or 0
    return math.max(1, math.floor((width - (W.IsRuneLite() and 0 or 12)) / (W.ICON_SIZE + iconGap())))
end

local function doRefresh()
    if LL.Tracker and LL.Tracker.Trace then LL.Tracker.Trace("UI refresh scope=%s", tostring(settings().viewMode)) end
    refreshScheduled = false
    if window and window:IsShown() then
        iconsPerRow = computeIconsPerRow()
        lastScope = settings().viewMode
        if lastScope ~= "alltime" and lastScope ~= "hour" and lastScope ~= "zone" then lastScope = "session" end
        local history = lastScope == "zone" and LL.Ledger.ZoneHistory() or LL.Session.History()
        local available = {}
        for _, entry in ipairs(history) do
            if entry.snapshot then available[#available+1] = entry end
        end
        if historyEntry then
            local found
            for _, entry in ipairs(available) do if entry == historyEntry then found = true end end
            if not found then historyEntry = nil end
        end
        local index = 0
        for i, entry in ipairs(available) do if entry == historyEntry then index = i end end
        local show = lastScope == "session" or lastScope == "zone"
        window.historyOldest:SetShown(show)
        window.historyOldest:SetEnabled(index < #available)
        window.historyPrev:SetShown(show)
        window.historyNext:SetShown(show)
        window.historyLive:SetShown(show)
        window.historyLive:SetEnabled(index > 0)
        window.historyLabel:SetShown(show)
        window.historyPrev:SetEnabled(index < #available)
        window.historyNext:SetEnabled(index > 0)
        local live = show and (lastScope == "zone" and LL.Ledger.Zone() or LL.Session.Get())
        local record = index == 0 and live or historyEntry
        local name = (record and (record.customName or record.label)) or (lastScope == "zone" and "Zone / Dungeon" or "Current session")
        if lastScope ~= "zone" and index > 0 then
            name = name .. " · " .. date("%b %d, %H:%M", historyEntry.startTime) .. " (" .. index .. "/" .. #available .. ")"
        end
        window.historyLabel:SetText(name)
        layoutContent()
        window.searchRow:ClearAllPoints()
        window.searchRow:SetPoint("BOTTOMLEFT", window.inset, "TOPLEFT", 4, 3)
        window.searchRow:SetPoint("BOTTOMRIGHT", window.inset, "TOPRIGHT", -4, 3)
        lastHourSnapshot = lastScope == "hour" and LL.Ledger.Snapshot("hour") or nil
        displayedHistoryEntry = show and historyEntry or nil
        lastReport = LL.Report.Build(lastScope, displayedHistoryEntry, true, searchText)
        list:SetElements(buildElements(lastReport))
        local expanded = false
        for _, sec in ipairs(lastReport.sections) do
            if not sec.collapsed then expanded = true; break end
        end
        window.sectionsButton:SetEnabled(#lastReport.sections > 0)
        window.sectionsButton.tooltipText = expanded and "Collapse all sections" or "Expand all sections"
        W.SetIcon(window.sectionsButton, expanded and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
        window.sectionsButton.icon:SetTexCoord(0, 1, 0, 1)
        updateSummary()
        window.tabs:Select(({session=1, zone=2, hour=3, alltime=4})[lastScope])
        local z = LL.Ledger.Zone()
        local tab = window.tabs.tabs[2]
        local label = z and z.inside and "This Dungeon" or "This Zone"
        if tab.text then
            tab.text:SetText(label)
            if W.IsRuneLite() then
                for i, t in ipairs(window.tabs.tabs) do
                    t:ClearAllPoints()
                    t:SetWidth((window:GetWidth() - 2) / 4)
                    if i == 1 then t:SetPoint("TOPLEFT", window, "TOPLEFT", 1, -W.ContentTop() + 2)
                    else t:SetPoint("LEFT", window.tabs.tabs[i-1], "RIGHT", 0, 0) end
                end
            else tab:SetWidth(tab.text:GetStringWidth()+18) end
        else tab:SetText(label); if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, tab, 0) end end
        window.sortButton.tooltipText = settings().sortMode == "value" and "Sorted by value" or "Sorted by recent activity"
        window.sortButton.tooltipBody = "Click to switch"
        W.SetIcon(window.sortButton, settings().sortMode == "value" and "Interface\\Icons\\INV_Misc_Coin_01" or "Interface\\Icons\\INV_Misc_PocketWatch_01")
    end
    updateStrip()
end

function UI.Refresh()
    stripReport = nil
    if refreshScheduled then return end
    refreshScheduled = true
    C_Timer.After(0.25, doRefresh)
end

local function startTicker()
    if ticker then return end
    ticker = C_Timer.NewTicker(1, function()
        local anyShown = (window and window:IsShown()) or (strip and strip:IsShown())
        if not anyShown then
            ticker:Cancel()
            ticker = nil
            return
        end
        if lastScope == "hour" and window and window:IsShown() then
            local snapshot = LL.Ledger.Snapshot("hour")
            local seconds = LL.Ledger.ScopeSeconds("hour")
            if not lastReport or snapshot ~= lastHourSnapshot or seconds ~= lastReport.totals.activeSeconds then
                UI.Refresh()
            else
                updateSummary()
            end
        else
            updateSummary()
        end
        updateStrip()
    end)
end

-- ---------------------------------------------------------------------
-- Window construction
-- ---------------------------------------------------------------------

local function savePosition(frame, key)
    local point, _, relPoint, x, y = frame:GetPoint(1)
    settings()[key] = { point = point, relPoint = relPoint, x = x, y = y, width = frame:GetWidth(), height = frame:GetHeight() }
end

local function restorePosition(frame, key, defaultWidth, defaultHeight)
    local saved = settings()[key]
    frame:ClearAllPoints()
    if saved and saved.point then
        frame:SetPoint(saved.point, UIParent, saved.relPoint or saved.point, saved.x or 0, saved.y or 0)
        if defaultWidth and saved.width then frame:SetSize(saved.width, saved.height or defaultHeight) end
    else
        frame:SetPoint("CENTER")
        if defaultWidth then frame:SetSize(defaultWidth, defaultHeight) end
    end
end

local function setViewMode(mode)
    settings().viewMode = mode
    UI.Refresh()
end

local function attachHoverFade(frame)
    frame:HookScript("OnUpdate", function(self, elapsed)
        local cfg = settings()
        if not cfg.fadeWhenInactive then
            if self:GetAlpha() ~= 1 then self:SetAlpha(1); W.UpdatePortraitOpacity(self, 1) end
            return
        end
        local opacity = math.max(0.1, math.min(1, tonumber(cfg.inactiveOpacity) or 0.5))
        local hovered = self:IsMouseOver() or self.ltMoving or self.ltSizing
        -- Blizzard-style tabs extend beyond the window's own mouse bounds.
        if not hovered and self.tabs then
            for _, tab in ipairs(self.tabs.tabs or {}) do
                if tab:IsShown() and tab:IsMouseOver() then hovered = true; break end
            end
        end
        local target = hovered and 1 or opacity
        local alpha = self:GetAlpha()
        local step = math.min(1, elapsed * 8)
        local nextAlpha = alpha + (target - alpha) * step
        if math.abs(target - nextAlpha) < 0.005 then nextAlpha = target end
        if nextAlpha ~= alpha then
            self:SetAlpha(nextAlpha)
            W.UpdatePortraitOpacity(self, nextAlpha)
        end
    end)
    frame:HookScript("OnHide", function(self)
        self.ltMoving, self.ltSizing = nil, nil
        self:SetAlpha(1)
        W.UpdatePortraitOpacity(self, 1)
    end)
end

local function createWindow()
    window = W.CreateWindow("ForeverLedgerFrame", "LootTracker v" .. tostring(LL.VERSION), DEFAULT_WIDTH, DEFAULT_HEIGHT)
    attachHoverFade(window)
    W.SetPortrait(window, W.LOGO)
    -- Escape closes the full window; the compact strip is not registered
    -- and stays put.
    -- Keep the tracker open when Escape is pressed.
    window.OnPositionChanged = function(self) savePosition(self, "window") end
    W.AddResizeGrip(window, MIN_WIDTH, MIN_HEIGHT, function()
        savePosition(window, "window")
        UI.Refresh()
    end)
    window.OnSizeChangedThrottled = function()
        if W.IsRuneLite() or computeIconsPerRow() ~= iconsPerRow then UI.Refresh() end
    end
    restorePosition(window, "window", DEFAULT_WIDTH, DEFAULT_HEIGHT)
    local top = W.ContentTop()
    local tabOffset = W.IsModern() and 26 or 0
    local listTop = top + (W.IsRuneLite() and 57 or 70) + tabOffset

    -- Toolbar (right-aligned icon buttons).
    local toolbar = CreateFrame("Frame", nil, window)
    toolbar:SetPoint("TOPRIGHT", -8, -(top + tabOffset))
    toolbar:SetSize(144, 22)
    local x = 0
    local function tool(texture, tooltip, onClick)
        local b = W.CreateIconButton(toolbar, texture, tooltip, onClick, 20)
        b:SetPoint("RIGHT", -x, 0)
        x = x + 24
        return b
    end
    window.collapseButton = tool("Interface\\Buttons\\UI-Panel-CollapseButton-Up", "Collapse to a compact strip", function() UI.SetCompact(true) end)
    window.bestiaryButton = tool("Interface\\Icons\\INV_Misc_Book_09", "Bestiary", function() UI.OpenBestiary() end)
    window.settingsButton = tool("Interface\\Icons\\INV_Misc_Gear_01", "Settings (right-click to show hidden categories)", function() UI.OpenSettings() end)
    window.settingsButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    window.settingsButton:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            categoryMenu(self, "Categories", {{text = "Open settings", func = function() UI.OpenSettings() end}})
        else
            UI.OpenSettings()
        end
    end)
    window.historyButton = tool("Interface\\Icons\\INV_Misc_Note_01", "Session history", function() UI.OpenHistory() end)
    window.debugButton = tool("Interface\\Icons\\INV_Misc_Book_09", "Debug Log", function() LL.Tracker.ShowDebug() end)
    window.sortButton = tool("Interface\\Icons\\INV_Misc_PocketWatch_01", "Sort", function()
        settings().sortMode = settings().sortMode == "value" and "recent" or "value"
        UI.Refresh()
    end)
    window.sectionsButton = tool("Interface\\Buttons\\UI-MinusButton-Up", "Collapse all sections", function()
        if not lastReport then return end
        local collapse = false
        for _, sec in ipairs(lastReport.sections) do
            if not sec.collapsed then collapse = true; break end
        end
        for _, sec in ipairs(lastReport.sections) do
            local key = collapseKey(sec)
            settings().collapsed[key] = collapse and true or nil
        end
        UI.Refresh()
    end)
    for _, b in ipairs({ window.sectionsButton, window.collapseButton, window.bestiaryButton, window.settingsButton, window.historyButton, window.debugButton, window.sortButton }) do
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    window.collapseButton.icon:SetTexCoord(0, 1, 0, 1)

    -- Summary line and Restart Session.
    window.restartButton = W.CreateButton(window, "Archive Session", 140, 20, function()
        local scope = lastScope
        local archived = displayedHistoryEntry
        if archived and (scope == "session" or scope == "zone") then
            local eligible = scope == "session" and LL.Session.CanMergeActive(archived) or scope == "zone" and LL.Ledger.CanMergeZone(archived)
            if not eligible then return end
            local note = scope == "zone" and " The archived fragment will be removed." or " The archived original will be retained."
            if scope == "zone" and archived.combined then
                note = " This removes the combination. You can still view the original visits and overlapping combinations, but cannot merge them again."
            end
            W.Confirm("MERGE_CURRENT", "Merge this archived record into the current " .. scope .. "?" .. note, function()
                local merge = scope == "session" and LL.Session.MergeActive or LL.Ledger.MergeActiveZone
                local ok, err = merge({[archived]=true})
                if ok then historyEntry = nil; UI.Refresh() else LL.Print(err or "Unable to merge record.") end
            end)
            return
        end
        if scope == "session" then
            W.Confirm("RESTART", "Archive this session to the history and start a new one?", function() LL.Session.Restart() end)
        elseif scope == "hour" or scope == "zone" then
            local z = scope == "zone" and LL.Ledger.Zone()
            local label = scope == "hour" and "Last Hour" or (z and z.inside and "This Dungeon" or "This Zone")
            W.Confirm("RESET_TIMED", (scope == "zone" and "Archive " or "Clear ") .. label .. " and restart its timer? Other tabs are unaffected.", function() LL.Ledger.ResetScope(scope) end)
        elseif scope == "alltime" then
            local characterOnly = settings().characterLifetime == true
            local label = characterOnly and "this character's" or "the account-wide"
            W.Confirm("RESET_LIFETIME", "Permanently clear " .. label .. " All Time history? Other tabs and the other lifetime view are unaffected.", function() LL.Ledger.ResetScope(scope, characterOnly) end)
        end
    end)
    -- Center within the footer between the list inset and window bottom.
    window.restartButton:SetPoint("CENTER", window, "BOTTOM", 0, W.IsRuneLite() and 15 or (settings().skin == "blizzard" and 22 or 18))
    window.deleteHistoryButton = W.CreateButton(window, "Delete", 88, 20, function()
        local record, scope = displayedHistoryEntry, lastScope
        if not record or (scope ~= "session" and scope ~= "zone") then return end
        local label = record.customName or record.label or "Session"
        W.Confirm("DELETE_ARCHIVE", "Permanently delete archived record " .. label .. "? All Time and current records are unaffected.", function()
            local history = scope == "session" and LL.Session.History() or LL.Ledger.ZoneHistory()
            for i, entry in ipairs(history) do
                if entry == record then
                    table.remove(history, i)
                    if historyEntry == record then historyEntry = nil end
                    LL.Fire("HISTORY_CHANGED")
                    UI.Refresh()
                    return
                end
            end
        end)
    end)
    window.deleteHistoryButton:Hide()
    local summaryRow = CreateFrame("Frame", nil, window)
    local margin = W.IsRuneLite() and 5 or 14
    summaryRow:SetPoint("TOPLEFT", margin, -(top + 25 + tabOffset))
    summaryRow:SetPoint("TOPRIGHT", -margin, -(top + 25 + tabOffset))
    summaryRow:SetHeight(16)
    window.summary = {}
    for i = 1, 3 do
        local label = W.CreateLabel(summaryRow, "GameFontHighlight", "", "CENTER")
        label:SetWordWrap(false)
        window.summary[i] = label
    end
    local function layoutSummary(self)
        window.summaryAllTime = lastScope == "alltime"
        local fractions = window.summaryAllTime and {1/3, 1/3, 1/3} or {0.23, 0.41, 0.36}
        local width, offset = self:GetWidth(), 0
        for i, label in ipairs(self.labels) do
            local column = width * fractions[i]
            label:ClearAllPoints()
            label:SetPoint("LEFT", self, "LEFT", offset, 0)
            label:SetWidth(column)
            offset = offset + column
        end
    end
    window.layoutSummary = function() layoutSummary(summaryRow) end
    summaryRow.labels = window.summary
    summaryRow:SetScript("OnSizeChanged", layoutSummary)
    layoutSummary(summaryRow)
    window.note = W.CreateLabel(window, "GameFontHighlightSmall", "", "LEFT")
    window.note:SetPoint("TOPLEFT", 14, -(top + 40 + tabOffset))

    local function navigate(delta)
        local entries = {}
        for _, entry in ipairs(lastScope == "zone" and LL.Ledger.ZoneHistory() or LL.Session.History()) do
            if entry.snapshot then entries[#entries+1] = entry end
        end
        local index = 0
        for i, entry in ipairs(entries) do if entry == historyEntry then index = i end end
        historyEntry = entries[math.max(0, math.min(#entries, index + delta))]
        UI.Refresh()
    end
    window.historyPrev = W.CreateButton(window, "<", 24, 20, function() navigate(1) end)
    window.historyNext = W.CreateButton(window, ">", 24, 20, function() navigate(-1) end)
    window.historyOldest = W.CreateButton(window, "<<", 30, 20, function() navigate(math.huge) end)
    window.historyOldest:SetPoint("TOPLEFT", 8, -(top + 58 + tabOffset))
    window.historyPrev:SetPoint("LEFT", window.historyOldest, "RIGHT", 2, 0)
    window.historyLive = W.CreateButton(window, ">>", 30, 20, function()
        historyEntry = nil
        UI.Refresh()
    end)
    window.historyLive:SetPoint("TOPRIGHT", -8, -(top + 58 + tabOffset))
    window.historyNext:SetPoint("RIGHT", window.historyLive, "LEFT", -2, 0)
    window.historyLabel = W.CreateButton(window, "", 100, 20, function()
        local scope = lastScope
        local current = scope == "zone" and "Current zone / dungeon" or "Current session"
        local entries
        entries = {{text = current, func = function()
            if lastScope == scope then historyEntry = nil; UI.Refresh() end
        end}}
        entries[#entries+1] = {text = "Rename displayed record", func = function()
            local target = historyEntry or (scope == "zone" and LL.Ledger.ZoneRenameTarget() or LL.Session.Get())
            if not target then return end
            StaticPopupDialogs["LOOTTRACKER_RENAME_RECORD"] = {
                text = "Rename record (blank restores default)", button1 = "Save", button2 = "Cancel",
                hasEditBox = true, timeout = 0, whileDead = true, hideOnEscape = true,
                OnShow = function(self) local edit = self.editBox or self.EditBox; edit:SetText(target.customName or ""); edit:HighlightText() end,
                OnAccept = function(self)
                    local edit = self.editBox or self.EditBox
                    local name = edit:GetText():match("^%s*(.-)%s*$")
                    target.customName = name ~= "" and name or nil
                    LL.Fire("HISTORY_CHANGED"); UI.Refresh()
                end,
            }
            StaticPopup_Show("LOOTTRACKER_RENAME_RECORD")
        end}
        entries[#entries+1] = {text = "Combine records...", func = function()
            UI.OpenCombination(scope, function(combined)
                if lastScope == scope then historyEntry = combined; UI.Refresh() end
            end)
        end}
        for _, record in ipairs(scope == "zone" and LL.Ledger.ZoneHistory() or LL.Session.History()) do
            if record.snapshot then
                local selected = record
                entries[#entries+1] = {
                    text = (record.customName or record.label or "Session") .. " - " .. date("%b %d, %H:%M", record.startTime),
                    func = function()
                        if lastScope == scope then historyEntry = selected; UI.Refresh() end
                    end,
                }
            end
        end
        if MenuUtil and MenuUtil.CreateContextMenu then
            local menu = MenuUtil.CreateContextMenu(window.historyLabel, function(_, root)
                root:CreateTitle("Select record")
                if root.SetScrollMode then root:SetScrollMode(300) end
                for _, entry in ipairs(entries) do root:CreateButton(entry.text, entry.func) end
            end)
            -- Prefer the right edge at the cursor, keeping the text to its left.
            if menu and menu.ClearAllPoints and menu.SetPoint then
                local x, y = GetCursorPosition()
                local scale = UIParent:GetEffectiveScale()
                menu:ClearAllPoints()
                menu:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", x / scale + 10, y / scale + 8)
                if menu.SetClampedToScreen then menu:SetClampedToScreen(true) end
            end
        else
            W.ContextMenu(window.historyLabel, "Select record", entries)
        end
    end)
    window.historyLabel:ClearAllPoints()
    window.historyLabel:SetPoint("LEFT", window.historyPrev, "RIGHT", 4, 0)
    window.historyLabel:SetPoint("RIGHT", window.historyNext, "LEFT", -4, 0)
    local historyText = window.historyLabel:GetFontString() or window.historyLabel.text
    if historyText then
        historyText:ClearAllPoints()
        historyText:SetPoint("LEFT", window.historyLabel, "LEFT", 6, 0)
        historyText:SetPoint("RIGHT", window.historyLabel, "RIGHT", -6, 0)
        historyText:SetJustifyH("CENTER")
        historyText:SetWordWrap(false)
        if historyText.SetMaxLines then historyText:SetMaxLines(1) end
    end
    window.historyLabel:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self:GetText() or "", 1, 1, 1)
        GameTooltip:Show()
    end)
    window.historyLabel:HookScript("OnLeave", function() GameTooltip:Hide() end)
    -- Search is transient and applies to the displayed scope only.
    local searchRow = CreateFrame("Frame", nil, window)
    searchRow:SetHeight(20)
    window.searchRow = searchRow
    local clear = W.CreateButton(searchRow, "Clear", 48, 20, function() window.searchBox:SetText(""); window.searchBox:ClearFocus() end)
    clear:SetPoint("RIGHT")
    local edit = CreateFrame("EditBox", nil, searchRow, "InputBoxTemplate")
    edit:SetAutoFocus(false)
    edit:SetFontObject(ChatFontNormal)
    edit:SetHeight(20)
    edit:SetPoint("LEFT", 6, 0)
    edit:SetPoint("RIGHT", clear, "LEFT", -6, 0)
    window.searchBox = edit
    local hint = edit:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", 2, 0)
    hint:SetText("Search sources...")
    edit:SetText(searchText)
    hint:SetShown(searchText == "")
    clear:SetEnabled(searchText ~= "")
    edit:SetScript("OnTextChanged", function(self)
        searchText = self:GetText()
        hint:SetShown(searchText == "")
        clear:SetEnabled(searchText ~= "")
        if list then list.scrollFrame:SetVerticalScroll(0) end
        UI.Refresh()
    end)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    -- List inset.
    local inset = W.CreateInset(window)
    inset:SetPoint("TOPLEFT", W.IsRuneLite() and 1 or 8, -(listTop + 26))
    searchRow:SetPoint("BOTTOMLEFT", inset, "TOPLEFT", 4, 3)
    searchRow:SetPoint("BOTTOMRIGHT", inset, "TOPRIGHT", -4, 3)
    inset:SetPoint("BOTTOMRIGHT", W.IsRuneLite() and -1 or -8, W.IsRuneLite() and 30 or 36)
    window.inset = inset
    list = createList(inset)

    window.tabs = W.CreateTabs(window, { "This Session", "This Zone", "Last Hour", "All Time" }, function(index)
        historyEntry = nil
        setViewMode(({ "session", "zone", "hour", "alltime" })[index])
    end, 8, -(top - 2))

    window:SetScript("OnShow", function()
        UI.Refresh()
        startTicker()
    end)
end

local function createStrip()
    strip = CreateFrame("Frame", "ForeverLedgerStrip", UIParent, "BackdropTemplate")
    strip:SetSize(300, 24)
    if W.IsModern() then
        W.Backdrop(strip, W.THEME.bg, W.THEME.border)
        local rule = strip:CreateTexture(nil, "ARTWORK")
        rule:SetPoint("BOTTOMLEFT", 1, 1)
        rule:SetPoint("BOTTOMRIGHT", -1, 1)
        rule:SetHeight(1)
        rule:SetColorTexture(1, 1, 1, 1)
        rule:SetGradient("HORIZONTAL", CreateColor(W.THEME.accent[1], W.THEME.accent[2], W.THEME.accent[3], 0.9), CreateColor(W.THEME.accent[1], W.THEME.accent[2], W.THEME.accent[3], 0.05))
    else
        W.Backdrop(strip, { 0.05, 0.05, 0.05, 0.85 }, { 0.35, 0.35, 0.35, 1 })
    end
    strip:SetMovable(true)
    strip:SetClampedToScreen(true)
    strip:EnableMouse(true)
    strip:RegisterForDrag("LeftButton")
    attachHoverFade(strip)
    strip:SetScript("OnDragStart", function(self) self.ltMoving = true; self:StartMoving() end)
    strip:SetScript("OnDragStop", function(self)
        self.ltMoving = nil
        self:StopMovingOrSizing()
        savePosition(self, "strip")
    end)
    strip:SetFrameStrata("DIALOG")
    strip.text = W.CreateLabel(strip, "GameFontHighlightSmall", "", "LEFT")
    strip.text:SetPoint("LEFT", 8, 0)
    strip.expand = W.CreateIconButton(strip, "Interface\\Buttons\\UI-Panel-ExpandButton-Up", "Expand", function() UI.SetCompact(false) end, 18)
    strip.expand:SetPoint("RIGHT", -4, 0)
    strip:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then UI.SetCompact(false) end
    end)
    strip:SetScript("OnShow", function()
        updateStrip()
        startTicker()
    end)
    strip:Hide()
end

-- ---------------------------------------------------------------------
-- Public
-- ---------------------------------------------------------------------

function UI.SetCompact(compact)
    settings().compact = compact and true or false
    if compact then
        if window then window:Hide() end
        if not strip then createStrip() end
        if not settings().strip and window then
            strip:ClearAllPoints()
            local left, top = window:GetLeft(), window:GetTop()
            if left and top then
                strip:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
            else
                strip:SetPoint("CENTER", UIParent, "CENTER")
            end
        else
            restorePosition(strip, "strip")
        end
        stripReport = nil
        strip:Show()
    else
        if strip then strip:Hide() end
        if not window then createWindow() end
        window:Show()
    end
end

function UI.ResetWindow()
    settings().window = nil
    settings().strip = nil
    UI.SetCompact(false)
    window:StopMovingOrSizing()
    restorePosition(window, "window", DEFAULT_WIDTH, DEFAULT_HEIGHT)
    savePosition(window, "window")
    UI.Refresh()
end

function UI.Show()
    if settings().compact then
        UI.SetCompact(true)
    else
        if not window then createWindow() end
        window:Show()
    end
end

function UI.Hide()
    if window then window:Hide() end
    if strip then strip:Hide() end
end

function UI.IsShown()
    return (window and window:IsShown()) or (strip and strip:IsShown()) or false
end

function UI.Toggle()
    if UI.IsShown() then UI.Hide() else UI.Show() end
end

-- Throws the built frames away so the next Show constructs them in the
-- current skin. Old frames stay hidden and unreferenced.
function UI.Rebuild()
    local wasShown = UI.IsShown()
    if window then window:Hide(); window = nil end
    if strip then strip:Hide(); strip = nil end
    list = nil
    lastReport = nil
    if UI.RebuildHistory then UI.RebuildHistory() end
    if wasShown then UI.Show() end
end

for _, event in ipairs({ "LEDGER_CHANGED", "SESSION_CHANGED", "PRICES_CHANGED", "FILTERS_CHANGED", "SETTINGS_CHANGED", "HISTORY_CHANGED" }) do
    LL.On(event, UI.Refresh)
end
