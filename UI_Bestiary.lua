local _, LL = ...
local W, UI = LL.Widgets, LL.UI
local window, selected, data
local scope, sort, minimum, classification = "characterLifetime", "value", 1, "all"
local zoneFilter = "all"
local classes = {all="All types",normal="Normal",elite="Elite",rare="Rare",rareelite="Rare Elite",worldboss="Boss",trivial="Trivial",minus="Minor",unknown="Unknown"}
local function saveFilters()
    LL.DB.bestiaryFilters = {scope=scope, sort=sort, minimum=minimum,
        classification=classification, zone=zoneFilter}
end
local function loadFilters()
    local f = LL.DB.bestiaryFilters
    if type(f) ~= "table" then return end
    if f.scope == "characterLifetime" or f.scope == "accountLifetime" then scope=f.scope end
    if f.sort == "value" or f.sort == "kills" or f.sort == "name" then sort=f.sort end
    minimum=math.max(1,math.floor(tonumber(f.minimum) or 1))
    if classes[f.classification] then classification=f.classification end
    if type(f.zone) == "string" and f.zone ~= "" then zoneFilter=f.zone end
end
local function money(n) return n and LL.FormatMoney(math.floor(n + 0.5)) or "-" end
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
    local p = window.preview
    if p.requestedNPC ~= selected or (selected and p.npcID ~= selected) then
        p.requestedNPC = selected
        p.requestSerial = (p.requestSerial or 0) + 1
        local serial, id = p.requestSerial, selected
        p.zoom, p.angle = 0, 0
        p:ShowFallback()
        if id then
            C_Timer.After(0.15,function()
                if p.requestSerial ~= serial or not p:IsVisible() then return end
                if p.model and p.model.ClearModel then pcall(p.model.ClearModel,p.model) end
                p:SetCreatureID(id)
                if p.model then
                    if p.model.SetFacing then pcall(p.model.SetFacing,p.model,p.angle or 0) end
                    if p.model.SetPortraitZoom then pcall(p.model.SetPortraitZoom,p.model,p.zoom or 0) end
                end
            end)
        end
    end
    window.heading:SetText(m and (m.name.."  |  "..(classes[m.classification] or "Unknown").."  |  "..m.kills..(m.combined and " combined samples" or m.bundled and " bundled samples" or m.mixed and " mixed kills" or " solo samples")) or "No matching monsters")
    window.summary:SetText(m and ("Value/kill: "..money(m.value)..(m.incomplete and " *" or "")) or "")
    local entries = m and m.entries or {}
    for i,e in ipairs(entries) do
        local b = row(window.right, window.items, i, 26)
        if not b.name then
            b.icon = b:CreateTexture(nil,"ARTWORK")
            b.icon:SetSize(20,20)
            b.icon:SetPoint("LEFT",4,0)
            b.name = label(b,"",29,-6,190)
            b.rate = label(b,"",222,-6,58)
            b.avg = label(b,"",284,-6,43)
            b.range = label(b,"",331,-6,55)
            b.value = label(b,"",390,-6,106)
            for _, field in ipairs({b.rate,b.avg,b.range,b.value}) do field:SetJustifyH("RIGHT") end
        end
        b.bg:SetShown(i%2==0)
        b.icon:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        b.name:SetText(e.name .. (e.kind=="item" and (" x"..e.count) or ""))
        b.value:SetText(money(e.perKill))
        local rate = e.rate and string.format("%.2f%%",e.rate*100) or "-"
        local avg = e.average and (e.kind=="coin" and money(e.average) or string.format("%.2f",e.average)) or "-"
        local range = e.minimum and e.maximum and (e.kind=="coin" and (money(e.minimum).." - "..money(e.maximum)) or (e.minimum.." - "..e.maximum)) or "-"
        b.rate:SetText(rate)
        b.avg:SetText(e.kind=="coin" and "-" or avg)
        b.range:SetText(e.kind=="coin" and "-" or range)
        b:SetScript("OnEnter",nil)
        b:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            if e.link then GameTooltip:SetHyperlink(e.link) else GameTooltip:SetText(e.name) end
            GameTooltip:AddLine(e.name .. (e.kind=="item" and (" x"..e.count) or ""),1,1,1)
            GameTooltip:AddLine("Rate: "..rate.."   Avg: "..avg.."   Range: "..range,1,1,1)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave",function() GameTooltip:Hide() end)
    end
    trim(window.right,window.items,#entries,26)
    window.rightScroll:SetVerticalScroll(0)
end
local function refresh()
    if not window or not window.left or not window:IsShown() then return end
    local key
    if zoneFilter == "current" then key = LL.Ledger.CurrentZoneKey() or ""
    elseif zoneFilter ~= "all" then key = zoneFilter end
    local locations = LL.Ledger.BestiaryLocations()
    local record = key and locations[key]
    local byNPC = {}
    for zoneKey, zone in pairs(locations) do
        for id in pairs(zone.mobs) do
            local list = byNPC[id] or {}
            byNPC[id] = list
            list[#list+1] = zone.label or zoneKey
        end
    end
    for _, list in pairs(byNPC) do table.sort(list) end
    window.zoneStatus:SetText(key and ((record and record.label or "Selected zone").." - lifetime monster statistics") or "All zones - lifetime statistics")
    data = LL.Report.Bestiary(scope,window.search:GetText(),sort,minimum,classification,key)
    local chosen
    for i,m in ipairs(data) do
        local b = row(window.left,window.mobs,i,38)
        if not b.name then
            b.name = label(b,"",4,-4,150)
            b.zone = label(b,"",4,-21,330)
            b.zone:SetTextColor(0.65,0.65,0.65)
            b.kills = label(b,"",156,-6,50)
            b.stats = label(b,"",210,-6,130)
            b.kills:SetJustifyH("RIGHT")
            b.stats:SetJustifyH("RIGHT")
        end
        b.name:SetText(m.name)
        local zones = byNPC[m.id] or {}
        local zoneName = record and record.label or zones[1] or "Unknown zone"
        b.zone:SetText((m.combined and "Combined - " or m.bundled and "Bundled - " or "") .. zoneName .. (#zones > 1 and (" +"..(#zones-1)) or ""))
        b:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            GameTooltip:SetText(m.name)
            if m.combined then
                GameTooltip:AddLine(m.personalSamples.." personal + "..m.bundledSamples.." bundled solo samples",0.8,0.8,0.8)
            elseif m.bundled then
                GameTooltip:AddLine("Bundled estimate ("..m.kills.." solo samples)",0.8,0.8,0.8)
            elseif m.possibleOverlap then
                GameTooltip:AddLine("Possible overlap with bundled data; using personal samples.",0.8,0.8,0.8)
            end
            if #zones == 0 then GameTooltip:AddLine("No recorded location",0.7,0.7,0.7) end
            for _, name in ipairs(zones) do GameTooltip:AddLine(name,1,1,1) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave",function() GameTooltip:Hide() end)
        b.kills:SetText(tostring(m.kills)..(m.mixed and "*" or ""))
        b.stats:SetText(money(m.value)..(m.incomplete and " *" or ""))
        if m.id==selected then chosen=m end
        b:SetScript("OnClick",function()
            details(m)
            for _,other in ipairs(window.mobs) do other.bg:SetShown(other==b) end
        end)
        b.bg:SetShown(false)
    end
    chosen=chosen or data[1]
    trim(window.left,window.mobs,#data,38)
    for i,m in ipairs(data) do window.mobs[i].bg:SetShown(chosen==m) end
    details(chosen)
end
local function create()
    loadFilters()
    window=W.CreateWindow("ForeverLedgerBestiaryFrame","Bestiary",920,620)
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
    local function dropdown(x,width,options,get,set,offset)
        local button
        button=CreateFrame("Button",nil,window,"BackdropTemplate")
        button:SetSize(width,22)
        button:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
        button:SetBackdropColor(0.08,0.08,0.08,0.9)
        button:SetBackdropBorderColor(0.45,0.45,0.45,1)
        local selectedText=label(button,get(),6,-5,width-30)
        function button:SetText(value) selectedText:SetText(value) end
        local arrow=button:CreateTexture(nil,"ARTWORK")
        arrow:SetSize(20,20)
        arrow:SetPoint("RIGHT",-1,0)
        arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
        button:SetScript("OnClick",function()
            if window.menu and window.menu:IsShown() then
                window.menu:Hide()
                if window.menu.owner==button then return end
            end
            local choices=type(options)=="function" and options() or options
            local menu=window.menu
            if not menu then
                menu=CreateFrame("Frame",nil,window,"BackdropTemplate")
                menu:SetFrameStrata("DIALOG")
                menu:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8"})
                menu:SetBackdropColor(0.08,0.08,0.08,1)
                menu.rows={}
                menu.scroll=CreateFrame("ScrollFrame",nil,menu,"UIPanelScrollFrameTemplate")
                menu.scroll:SetPoint("TOPLEFT",2,-2)
                menu.scroll:SetPoint("BOTTOMRIGHT",-24,2)
                menu.child=CreateFrame("Frame",nil,menu.scroll)
                menu.scroll:SetScrollChild(menu.child)
                window.menu=menu
            end
            menu.owner=button
            menu:ClearAllPoints()
            menu:SetPoint("TOPLEFT",button,"BOTTOMLEFT")
            menu:SetSize(width+24,math.min(#choices,12)*24+4)
            menu.child:SetSize(width-4,#choices*24)
            menu.scroll:SetVerticalScroll(0)
            for i,opt in ipairs(choices) do
                local choice=menu.rows[i]
                if not choice then
                    choice=W.CreateButton(menu.child,"",width-4,22)
                    menu.rows[i]=choice
                end
                choice:ClearAllPoints()
                choice:SetPoint("TOPLEFT",2,-2-(i-1)*24)
                choice:SetWidth(width-4)
                choice:SetText(opt[2])
                choice:SetScript("OnClick",function()
                    set(opt[1]); saveFilters(); button:SetText(get()); menu:Hide(); refresh()
                end)
                choice:Show()
            end
            for i=#choices+1,#menu.rows do menu.rows[i]:Hide() end
            menu:Show()
        end)
        button:SetPoint("TOPLEFT",x,-(top+(offset or 0)))
        return button
    end
    local sorts={value="Value/kill",kills="Kills",name="Name"}
    window.sortButton=dropdown(258,110,{{"value","Value/kill"},{"kills","Kills"},{"name","Name"}},function() return sorts[sort] end,function(v) sort=v end)
    dropdown(374,125,{{"characterLifetime","Character"},{"accountLifetime","All Characters"}},function() return scope=="characterLifetime" and "Character" or "All Characters" end,function(v) scope=v end)
    local options={}
    for _,key in ipairs({"all","normal","elite","rare","rareelite","worldboss","trivial","minus","unknown"}) do options[#options+1]={key,classes[key]} end
    dropdown(505,115,options,function() return classes[classification] end,function(v) classification=v end)
    label(window,"Min kills",632,-(top+5),60)
    local minBox=CreateFrame("EditBox",nil,window,"InputBoxTemplate")
    minBox:SetSize(65,22)
    minBox:SetPoint("TOPLEFT",696,-top)
    minBox:SetAutoFocus(false)
    minBox:SetNumeric(true)
    minBox:SetText(tostring(minimum))
    minBox:SetScript("OnTextChanged",function(self) minimum=math.max(1,tonumber(self:GetText()) or 1); saveFilters(); refresh() end)
    minBox:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    minBox:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    local reload=W.CreateButton(window,"Refresh",76,22,refresh)
    reload:SetPoint("TOPLEFT",780,-top)
    label(window,"Search NPC or item",16,-(top+25),230)
    local function zoneOptions()
        local list={}
        for key,record in pairs(LL.Ledger.BestiaryLocations()) do
            list[#list+1]={key,record.label or key}
        end
        table.sort(list,function(a,b) if a[2]==b[2] then return a[1]<b[1] end return a[2]<b[2] end)
        table.insert(list,1,{"current","Current Zone"})
        table.insert(list,1,{"all","All Zones"})
        return list
    end
    dropdown(16,230,zoneOptions,function()
        if zoneFilter=="all" then return "All Zones" end
        if zoneFilter=="current" then return "Current Zone" end
        local record=LL.Ledger.BestiaryLocations()[zoneFilter]
        return record and record.label or zoneFilter
    end,function(v) zoneFilter=v end,45)
    window.zoneStatus=label(window,"",258,-(top+49),650)
    local function header(x,width,key,title)
        local h=W.CreateButton(window,title,width,20,function()
            sort=key; saveFilters(); window.sortButton:SetText(sorts[sort]); refresh()
        end)
        h:SetPoint("TOPLEFT",x,-(top+75))
    end
    header(12,150,"name","Monster")
    header(164,50,"kills","Kills")
    header(216,130,"value","Value/kill")
    window.heading=label(window,"",382,-(top+77),520)
    window.summary=label(window,"",382,-(top+95),520)
    window.preview=W.CreatePortrait(window,150)
    window.preview:SetPoint("TOPLEFT",382,-(top+115))
    window.preview:EnableMouseWheel(true)
    window.preview:SetScript("OnMouseWheel",function(self,delta)
        self.zoom=math.max(0,math.min(1,(self.zoom or 0)+delta*0.1))
        if self.model and self.model.SetPortraitZoom then pcall(self.model.SetPortraitZoom,self.model,self.zoom) end
    end)
    local preview=window.preview
    preview:EnableMouse(true)
    local function stopDrag(self)
        self.dragButton=nil
        self.dragX=nil
        self:SetScript("OnUpdate",nil)
    end
    preview:SetScript("OnMouseDown",function(self,button)
        if button~="LeftButton" and button~="RightButton" then return end
        if not self.model or not self.model.SetFacing then return end
        self.dragButton=button
        self.dragX=GetCursorPosition()
        self:SetScript("OnUpdate",function(p)
            if not IsMouseButtonDown(p.dragButton) then stopDrag(p); return end
            local x=GetCursorPosition()
            local dx=(x-p.dragX)/p:GetEffectiveScale()
            p.dragX=x
            if dx~=0 then
                p.angle=((p.angle or 0)+dx*0.012)%(2*math.pi)
                pcall(p.model.SetFacing,p.model,p.angle)
            end
        end)
    end)
    preview:SetScript("OnMouseUp",function(self,button)
        if button==self.dragButton then stopDrag(self) end
    end)
    preview:HookScript("OnHide",stopDrag)
    label(window,"Drag to rotate  |  Scroll to zoom",544,-(top+120),340)
    window.left,window.leftScroll=panel(window,8,376,top+98)
    for _, h in ipairs({{"Item",413,190},{"Rate",606,58},{"Avg",668,43},{"Range",715,55},{"Value/kill",774,106}}) do
        local field=label(window,h[1],h[2],-(top+274),h[3])
        if h[1]~="Item" then field:SetJustifyH("RIGHT") end
    end
    window.right,window.rightScroll=panel(window,380,532,top+292)
    label(window,"* Missing prices; rankings use observed loot and current prices.",12,-600,880)
    window:SetScript("OnShow",refresh)
    window:HookScript("OnHide",function() if window.menu then window.menu:Hide() end end)
end
for _,event in ipairs({"ZONE_CHANGED_NEW_AREA","PLAYER_ENTERING_WORLD"}) do
    LL.RegisterEvent(event,function()
        if zoneFilter=="current" then refresh() end
    end)
end
-- Revalue the displayed ranking and detail pane when the pricing policy
-- changes or auction/item data is refreshed. Coalesce bursts of item loads.
LL.On("SETTINGS_CHANGED", refresh)
local priceRefreshQueued = false
LL.On("PRICES_CHANGED", function()
    if not window or not window:IsShown() or priceRefreshQueued then return end
    priceRefreshQueued = true
    C_Timer.After(0, function()
        priceRefreshQueued = false
        refresh()
    end)
end)
function UI.OpenBestiary()
    if not window then create(); window:Show(); refresh()
    elseif window:IsShown() then window:Hide()
    else window:Show() end
end

-- Save the independent window states before SavedVariables are written.
-- Restore only on UI reload, not on a fresh character login.
LL.RegisterEvent("PLAYER_LOGOUT",function()
    if not LL.CharDB then return end
    LL.CharDB.reloadWindows = {
        tracker = UI.IsShown() and true or false,
        bestiary = window and window:IsShown() and true or false,
    }
end)
local restored = false
LL.RegisterEvent("PLAYER_ENTERING_WORLD",function(_, initialLogin, reloadingUI)
    if restored or not LL.CharDB then return end
    restored = true
    local saved = LL.CharDB.reloadWindows
    if LL.Plain(reloadingUI) ~= true or type(saved) ~= "table" then return end
    if saved.tracker then UI.Show() end
    if saved.bestiary and not (window and window:IsShown()) then UI.OpenBestiary() end
end)
