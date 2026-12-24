-- Slash commands: /lt and /loottracker.

local _, LL = ...

local W = LL.Widgets
local UI = LL.UI
local GREY = "|cffaaaaaa"

local function printReport(scope)
    local report = LL.Report.Build(scope)
    local t = report.totals
    if #report.sections == 0 then
        LL.Print(scope == "session" and "Nothing looted this session yet." or "Nothing recorded yet.")
        return
    end
    LL.Print(scope == "session" and "This session:" or "All time:")
    for _, sec in ipairs(report.sections) do
        LL.Print(string.format("|cffffffff%s|r - %s - %s", sec.name, LL.Ledger.CounterText(sec), (LL.Report.IsPurchaseCategory(sec.category) and "-" or "") .. LL.FormatMoney(sec.value)))
        for _, e in ipairs(sec.entries) do
            if e.kind == "coin" then
                LL.Print("    Coin " .. LL.FormatMoney(e.value))
            elseif e.unclaimed then
                LL.Print(string.format("    %s%dx %s (others)|r", GREY, e.count, e.name))
            elseif LL.Report.IsPurchaseCategory(e.commerce) then
                LL.Print(string.format("    %dx %s - spent %s", e.count, e.link or e.name, LL.FormatMoney(e.purchaseCopper or 0)))
            elseif e.commerce == "vendor" then
                LL.Print(string.format("    %dx %s - received %s; counted %s (%d/%d)", e.count, e.link or e.name, LL.FormatMoney(e.saleCopper or 0), LL.FormatMoney(e.value), e.creditedQty or 0, e.count))
            elseif e.unitPrice then
                LL.Print(string.format("    %dx %s - %s each (%s) = %s", e.count, e.link or e.name, LL.FormatMoney(e.unitPrice), e.priceLabel, LL.FormatMoney(e.value)))
            else
                LL.Print(string.format("    %dx %s - no price yet", e.count, e.link or e.name))
            end
        end
    end
    if scope == "session" then
        local seconds = LL.Session.GetActiveSeconds()
        local rate = seconds >= 60 and LL.FormatMoney(t.total / (seconds / 3600)) or "--"
        LL.Print(string.format("Total %s in %s (%s/hr, %d kills)", LL.FormatMoney(t.total), LL.FormatDuration(seconds), rate, t.kills))
    else
        LL.Print(string.format("Total %s (%d kills, %d items)", LL.FormatMoney(t.total), t.kills, t.itemCount))
    end
    if (t.auctionSpent or 0) > 0 then LL.Print("Auction House spent: " .. LL.FormatMoney(t.auctionSpent) .. " (deducted from total)") end
    if (t.vendorSpent or 0) > 0 then LL.Print("Vendor spent: " .. LL.FormatMoney(t.vendorSpent) .. " (deducted from total)") end
    if report.anyUnpriced then LL.Print(GREY .. "Some items have no price yet.|r") end
end

local function printStatus()
    local report = LL.Report.Build("session")
    local t = report.totals
    local seconds = LL.Session.GetActiveSeconds()
    local rate = seconds >= 60 and LL.FormatMoney(t.total / (seconds / 3600)) or "--"
    LL.Print(string.format("%s - %s/hr - %d kills - %s total", LL.FormatDuration(seconds), rate, t.kills, LL.FormatMoney(t.total)))
    if (t.auctionSpent or 0) > 0 then LL.Print("Auction House spent: " .. LL.FormatMoney(t.auctionSpent)) end
    if (t.vendorSpent or 0) > 0 then LL.Print("Vendor spent: " .. LL.FormatMoney(t.vendorSpent)) end
end

local function printDebug()
    LL.Print("Build " .. tostring((select(1, GetBuildInfo()))) .. ", addon v" .. tostring(LL.VERSION))
    LL.Print("  settings: " .. UI.SettingsStatus())
    local mobs = 0
    for _ in pairs(LL.DB.mobs) do mobs = mobs + 1 end
    local loaded = LL.loadedFromDisk or {}
    LL.Print(string.format("  database: %d mobs all-time, account data %s, character data %s",
        mobs, loaded.account and "loaded from disk" or "started fresh this login", loaded.character and "loaded from disk" or "started fresh this login"))
    for _, row in ipairs(LL.Pricing.Explain("6948:0")) do
        LL.Print(string.format("  provider %s (%s): %s", row.id, row.label, row.available and "available" or "not available"))
    end
    local on = not LL.Tracker.IsTracing()
    LL.Tracker.SetTracing(on)
    LL.Print("Event tracing " .. (on and "ON - /lt debuglog to view. /lt debug again to stop." or "off."))
end

local function printPrice(arg)
    local itemID, suffixID = LL.Items.ParseLink(arg)
    local link
    if itemID then
        link = select(4, LL.Items.ParseLink(arg))
    else
        itemID = tonumber(arg)
        suffixID = 0
    end
    if not itemID then
        LL.Print("Usage: /lt debugprice <itemID or item link>")
        return
    end
    local itemKey = LL.Items.Key(itemID, suffixID)
    local info = LL.Items.Info(link or itemKey)
    LL.Print(string.format("%s (%s)%s", info and info.name or ("item " .. itemKey), itemKey, info and "" or " - not cached yet, try again in a moment"))
    for _, row in ipairs(LL.Pricing.Explain(itemKey, link)) do
        LL.Print(string.format("  %s: %s", row.label, row.price and LL.FormatMoney(row.price) or row.reason or (row.available and "no data" or "not available")))
    end
    local best, label = LL.Pricing.GetBestPrice(itemKey, link)
    LL.Print("  best: " .. (best and (LL.FormatMoney(best) .. " (" .. label .. ")") or "none"))
end

local function printFilters()
    local list = LL.Ledger.Filters()
    if #list == 0 then
        LL.Print("No filtered items. Right-click an item in the ledger to filter it.")
        return
    end
    LL.Print("Filtered items:")
    for _, entry in ipairs(list) do
        LL.Print("  " .. (entry.link or entry.name or entry.itemKey))
    end
end

local function printHelp()
    LL.Print("Commands:")
    LL.Print("  /lt - toggle the ledger window")
    LL.Print("  /lt loot - print this session's loot")
    LL.Print("  /lt alltime - print the all-time ledger")
    LL.Print("  /lt status - one-line session status")
    LL.Print("  /lt restart - archive this session and start a new one")
    LL.Print("  /lt reset - wipe everything (asks first)")
    LL.Print("  /lt resetwindow - restore default window size and position")
    LL.Print("  /lt bestiary - browse observed monster drops")
    LL.Print("  /lt export - copy curated farming sample candidates (100+ samples)")
    LL.Print("  /lt history - open the session history")
    LL.Print("  /lt settings - open the settings panel")
    LL.Print("  /lt filter - list filtered items")
    LL.Print("  /lt debug - provider status and event tracing")
    LL.Print("  /lt debuglog (or /lt dl) - open recording window")
    LL.Print("  /lt incident - view saved Other Loot incident (Clear to discard)")
    LL.Print("  /lt otheralerts - toggle Other Loot diagnostic alerts")
    LL.Print("  /lt debugprice <itemID|link> - how an item is priced")
end

SLASH_FOREVERLEDGER1 = "/lt"
SLASH_FOREVERLEDGER2 = "/loottracker"
SlashCmdList["FOREVERLEDGER"] = function(msg)
    msg = msg or ""
    local cmd, rest = string.match(msg, "^%s*(%S*)%s*(.-)%s*$")
    cmd = string.lower(cmd or "")
    if cmd == "" then
        UI.Toggle()
    elseif cmd == "loot" then
        printReport("session")
    elseif cmd == "alltime" or cmd == "all" then
        printReport("alltime")
    elseif cmd == "status" then
        printStatus()
    elseif cmd == "restart" then
        W.Confirm("RESTART", "Archive this session to the history and start a new one?", function() LL.Session.Restart() end)
    elseif cmd == "resetwindow" then
        UI.ResetWindow()
        LL.Print("Window size and position restored.")
    elseif cmd == "reset" then
        W.Confirm("RESET_ALL", "Wipe every mob, the session and the history for this character?", function() LL.Ledger.ResetAll() end)
    elseif cmd == "bestiary" then
        UI.OpenBestiary()
    elseif cmd == "export" then
        LL.SampleExport.Show()
    elseif cmd == "history" then
        UI.OpenHistory()
    elseif cmd == "settings" or cmd == "options" or cmd == "config" then
        UI.OpenSettings()
    elseif cmd == "filter" or cmd == "filters" then
        printFilters()
    elseif cmd == "debug" and rest == "log" then
        LL.Tracker.ShowDebug()
    elseif cmd == "debug" and rest == "" then
        printDebug()
    elseif cmd == "debuglog" or cmd == "dl" then
        LL.Tracker.ShowDebug()
    elseif cmd == "incident" then
        LL.Tracker.ShowDebug(true)
    elseif cmd == "otheralerts" then
        local settings = LL.DB.settings
        settings.otherLootAlerts = not settings.otherLootAlerts
        LL.Print("Other Loot alerts " .. (settings.otherLootAlerts and "ON" or "OFF"))
    elseif cmd == "debugprice" then
        printPrice(rest)
    elseif cmd == "compact" then
        UI.SetCompact(not LL.DB.settings.compact)
    else
        printHelp()
    end
end
