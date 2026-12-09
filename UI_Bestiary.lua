local _, LL = ...
local W, UI = LL.Widgets, LL.UI
local window, selected, data
local scope, sort, minimum = "characterLifetime", "value", 1
local function money(n) return n and LL.FormatMoneyShort(n) or "-" end
local function label(parent, text, x, y, width)
    local l = W.CreateLabel(parent, "GameFontHighlightSmall", text, "LEFT")
    l:SetPoint("TOPLEFT", x, y)
    l:SetWidth(width)
    l:SetWordWrap(false)
    return l
end
local function panel(parent, x, width, top)
    local inset = W.CreateInset(parent)
    inset:SetPoint("TOPLEFT", x, -top)
    inset:SetPoint("BOTTOMLEFT", x, 24)
    inset:SetWidth(width)
    local scroll = CreateFrame("ScrollFrame", nil, inset, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", -26, 4)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(width-32, 1)
    scroll:SetScrollChild(child)
    return child, scroll
end
local function row(parent, rows, i, height)
    local b = rows[i]
    if not b then
        b = CreateFrame("Button", nil, parent)
        b:SetHeight(height)
        b:SetPoint("TOPLEFT", 0, -(i-1)*height)
        b:SetPoint("TOPRIGHT", 0, -(i-1)*height)
        local h = b:CreateTexture(nil, "HIGHLIGHT")
        h:SetAllPoints()
        h:SetColorTexture(1,1,1,0.09)
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        b.bg:SetColorTexture(1,1,1,0.08)
        rows[i] = b
    end
    b:Show()
    return b
end
local function trim(child, rows, count, height)
    for i=count+1,#rows do rows[i]:Hide() end
    child:SetHeight(math.max(1,count*height))
end
local function details(m)
    selected = m and m.id
    window.heading:SetText(m and (m.name.."  |  "..m.kills.." kills") or "No matching monsters")
    window.summary:SetText(m and ("Coins/kill: "..money(m.coin).."   Value/kill: "..money(m.value)..(m.incomplete and " *" or "")) or "")
    local entries = m and m.entries or {}
    for i,e in ipairs(entries) do
        local b = row(window.right, window.items, i, 42)
        if not b.name then
            b.icon = b:CreateTexture(nil,"ARTWORK")
            b.icon:SetSize(28,28)
            b.icon:SetPoint("LEFT",4,0)
            b.name = label(b,"",38,-3,240)
            b.stats = label(b,"",38,-22,430)
            b.value = label(b,"",280,-3,150)
        end
        b.bg:SetShown(i%2==0)
        b.icon:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        b.name:SetText(e.name .. (e.kind=="item" and (" x"..e.count) or ""))
        b.value:SetText(money(e.perKill).."/kill")
        local rate = e.rate and string.format("%.2f%%",e.rate*100) or "-"
        local avg = e.average and (e.kind=="coin" and money(e.average) or string.format("%.2f",e.average)) or "-"
        local range = e.minimum and e.maximum and (e.kind=="coin" and (money(e.minimum).." - "..money(e.maximum)) or (e.minimum.." - "..e.maximum)) or "-"
        b.stats:SetText("Rate: "..rate.."   Avg: "..avg.."   Range: "..range)
        b:SetScript("OnEnter",function(self)
            if e.link then GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:SetHyperlink(e.link); GameTooltip:Show() end
        end)
        b:SetScript("OnLeave",function() GameTooltip:Hide() end)
    end
    trim(window.right,window.items,#entries,42)
    window.rightScroll:SetVerticalScroll(0)
end
local function refresh()
    if not window or not window:IsShown() then return end
    data = LL.Report.Bestiary(scope,window.search:GetText(),sort,minimum)
    local chosen
    for i,m in ipairs(data) do
        local b = row(window.left,window.mobs,i,36)
        if not b.name then
            b.name = label(b,"",6,-3,224)
            b.stats = label(b,"",6,-19,224)
        end
        b.name:SetText(m.name)
        b.stats:SetText(m.kills.." kills   "..money(m.value).."/kill"..(m.incomplete and " *" or ""))
        if m.id==selected then chosen=m end
        b:SetScript("OnClick",function()
            details(m)
            for _,other in ipairs(window.mobs) do other.bg:SetShown(other==b) end
        end)
        b.bg:SetShown(false)
    end
    chosen=chosen or data[1]
    trim(window.left,window.mobs,#data,36)
    for i,m in ipairs(data) do window.mobs[i].bg:SetShown(chosen==m) end
    details(chosen)
end
local function create()
    window=W.CreateWindow("ForeverLedgerBestiaryFrame","Bestiary",790,500)
    W.SetPortrait(window,"Interface\\Icons\\INV_Misc_Book_09")
    tinsert(UISpecialFrames,"ForeverLedgerBestiaryFrame")
    local top=W.ContentTop()+6
    window.mobs,window.items={},{}
    window.search=CreateFrame("EditBox",nil,window,"InputBoxTemplate")
    window.search:SetSize(230,22)
    window.search:SetPoint("TOPLEFT",16,-top)
    window.search:SetAutoFocus(false)
    window.search:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    window.search:SetScript("OnTextChanged",refresh)
    local sortButton
    sortButton=W.CreateButton(window,"Value/kill",110,22,function()
        sort=({value="coin",coin="kills",kills="name",name="value"})[sort]
        sortButton:SetText(({value="Value/kill",coin="Coins/kill",kills="Kills",name="Name"})[sort])
        refresh()
    end)
    sortButton:SetPoint("TOPLEFT",258,-top)
    local scopeButton
    scopeButton=W.CreateButton(window,"Character",110,22,function()
        scope=scope=="characterLifetime" and "accountLifetime" or "characterLifetime"
        scopeButton:SetText(scope=="characterLifetime" and "Character" or "All Characters")
        refresh()
    end)
    scopeButton:SetPoint("LEFT",sortButton,"RIGHT",6,0)
    local minButton
    minButton=W.CreateButton(window,"Min kills: 1",110,22,function()
        minimum=({[1]=10,[10]=50,[50]=100,[100]=1})[minimum]
        minButton:SetText("Min kills: "..minimum)
        refresh()
    end)
    minButton:SetPoint("LEFT",scopeButton,"RIGHT",6,0)
    local reload=W.CreateButton(window,"Refresh",76,22,refresh)
    reload:SetPoint("LEFT",minButton,"RIGHT",6,0)
    label(window,"Search NPC or item",16,-(top+25),230)
    window.heading=label(window,"",280,-(top+30),490)
    window.summary=label(window,"",280,-(top+48),490)
    window.left,window.leftScroll=panel(window,8,264,top+45)
    window.right,window.rightScroll=panel(window,276,506,top+70)
    label(window,"* Missing prices; rankings use observed loot and current prices.",12,-480,760)
    window:SetScript("OnShow",refresh)
end
function UI.OpenBestiary()
    if not window then create(); window:Show(); refresh()
    elseif window:IsShown() then window:Hide()
    else window:Show() end
end
