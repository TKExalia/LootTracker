-- Portable, read-only export of complete observed source samples.
-- Export raw sums rather than auction values, links, GUIDs or character data.
local _, LL = ...
local Export = {MIN_SAMPLES=100, SCHEMA=1}
LL.SampleExport = Export

local ARRAY = {}
local function array() return setmetatable({}, ARRAY) end
local function integer(n, minimum)
    return type(n)=="number" and n>=minimum and n<9007199254740992 and n%1==0
end
local function validKey(key)
    if type(key)~="string" then return false end
    local id = key:match("^(%d+):%-?%d+$")
    return id and integer(tonumber(id),1)
end
local function distribution(key, n, hits, total, low, high)
    if not validKey(key) or not integer(hits,1) or hits>n or not integer(total,1)
        or not integer(low,1) or not integer(high,low)
        or total<low*hits or total>high*hits then return nil end
    return {key=key,hits=hits,quantity=total,minimum=low,maximum=high}
end
local function sortItems(items)
    table.sort(items,function(a,b) return a.key<b.key end)
end

-- The solo dataset uses the same denominator for loot, quantity and coin.
-- Do not infer missing legacy denominators or use mixed/claimed loot.
local function monster(id, rec, classification)
    if not integer(id,1) or type(rec)~="table" then return nil end
    local n=rec.kills
    if not integer(n,Export.MIN_SAMPLES) or rec.dropSamples~=n or rec.quantitySamples~=n
        or rec.coinSamples~=n or not integer(rec.coin,0) then return nil end
    for _,field in ipairs({"items","dropQuantity","dropHits","quantityHits","quantityMin","quantityMax"}) do
        if type(rec[field])~="table" then return nil end
    end
    local hits=rec.coinHits or 0
    if not integer(hits,0) or hits>n or (rec.coinObserved or 0)~=rec.coin then return nil end
    local coin={total=rec.coin,hits=hits}
    if hits>0 then
        local low,high=rec.coinMin,rec.coinMax
        if not integer(low,1) or not integer(high,low) or rec.coin<low*hits or rec.coin>high*hits then return nil end
        coin.minimum,coin.maximum=low,high
    elseif rec.coin~=0 then return nil end
    local items=array()
    for key,quantity in pairs(rec.dropQuantity or {}) do
        local item=rec.items and rec.items[key]
        local count=(rec.quantityHits or {})[key]
        if not item or item.count~=quantity or (rec.dropHits or {})[key]~=count then return nil end
        local d=distribution(key,n,count,quantity,(rec.quantityMin or {})[key],(rec.quantityMax or {})[key])
        if not d then return nil end
        items[#items+1]=d
    end
    for key in pairs(rec.items or {}) do
        if not (rec.dropQuantity or {})[key] then return nil end
    end
    for _,field in ipairs({"quantityHits","dropHits"}) do
        for key in pairs(rec[field] or {}) do if not (rec.dropQuantity or {})[key] then return nil end end
    end
    sortItems(items)
    local result={id=id,samples=n,coin=coin,items=items}
    if type(rec.name)=="string" and rec.name~="" then result.name=rec.name end
    if ({normal=true,elite=true,rare=true,rareelite=true,worldboss=true,trivial=true,minus=true})[classification] then result.classification=classification end
    return result
end

-- Arcane Salvager changes the yield. Keep normal and boosted estimates
-- independent; missing aura evidence cannot be treated as normal.
local function disenchant(samples)
    local groups={}
    for _,sample in ipairs(samples or {}) do
        if type(sample)=="table" and integer(sample.itemID,1)
            and (sample.status=="normal" or sample.status=="boosted") then
            local key=sample.itemID..":"..sample.status
            local g=groups[key] or {itemID=sample.itemID,status=sample.status,samples=0,materials={}}
            groups[key]=g
            if type(sample.materials)~="table" or not next(sample.materials) then
                g.invalid=true
            else
                for item,qty in pairs(sample.materials) do
                    if not validKey(item) or not integer(qty,1) then g.invalid=true; break end
                end
                if not g.invalid then
                    g.samples=g.samples+1
                    for item,qty in pairs(sample.materials) do
                        local r=g.materials[item] or {key=item,hits=0,quantity=0,minimum=qty,maximum=qty}
                        r.hits=r.hits+1
                        r.quantity=r.quantity+qty
                        r.minimum=math.min(r.minimum,qty)
                        r.maximum=math.max(r.maximum,qty)
                        g.materials[item]=r
                    end
                end
            end
        end
    end
    local result=array()
    local candidates=0
    for _,g in pairs(groups) do
        candidates=candidates+1
        if not g.invalid and g.samples>=Export.MIN_SAMPLES then
            local items=array()
            for _,r in pairs(g.materials) do items[#items+1]=r end
            sortItems(items)
            result[#result+1]={itemID=g.itemID,status=g.status,samples=g.samples,items=items}
        end
    end
    table.sort(result,function(a,b) return a.itemID==b.itemID and a.status<b.status or a.itemID<b.itemID end)
    return result,candidates
end

function Export.Build(db)
    local monsters=array()
    local candidates=0
    -- Account-wide solo samples already contain the character's samples.
    -- Never merge them with the character copy or read claimed history.
    for id,rec in pairs(db.soloFarming and db.soloFarming.mobs or {}) do
        candidates=candidates+1
        local result=monster(id,rec,(db.npcClassifications or {})[id])
        if result then monsters[#monsters+1]=result end
    end
    table.sort(monsters,function(a,b) return a.id<b.id end)
    local de,deCandidates=disenchant(db.disenchantSamples)
    return {schema=Export.SCHEMA,minimumSamples=Export.MIN_SAMPLES,monsters=monsters,disenchant=de},
        {monsters=candidates,disenchant=deCandidates}
end

local function quote(s)
    return '"'..s:gsub('[%z\1-\31\\"]',function(c)
        if c=='"' then return '\\"' end
        if c=='\\' then return '\\\\' end
        return string.format("\\u%04x",string.byte(c))
    end)..'"'
end
local function encode(value)
    local kind=type(value)
    if kind=="string" then return quote(value) end
    if kind=="number" then return string.format("%.0f",value) end
    local out={}
    if getmetatable(value)==ARRAY then
        for _,v in ipairs(value) do out[#out+1]=encode(v) end
        return "["..table.concat(out,",").."]"
    end
    local keys={}
    for key in pairs(value) do keys[#keys+1]=key end
    table.sort(keys)
    for _,key in ipairs(keys) do out[#out+1]=quote(key)..":"..encode(value[key]) end
    return "{"..table.concat(out,",").."}"
end
function Export.Encode(data)
    -- One line per source makes the result easy to review as a repo diff.
    local function rows(list)
        local out={}
        for _,row in ipairs(list) do out[#out+1]="    "..encode(row) end
        return #out>0 and "[\n"..table.concat(out,",\n").."\n  ]" or "[]"
    end
    return '{\n  "schema":'..data.schema..',\n  "minimumSamples":'..data.minimumSamples
        ..',\n  "monsters":'..rows(data.monsters)..',\n  "disenchant":'..rows(data.disenchant)..'\n}'
end

local frame,edit,summary,exportText
function Export.Show()
    if not LL.DB then return end
    local data,counts=Export.Build(LL.DB)
    exportText=Export.Encode(data)
    if not frame then
        frame=CreateFrame("Frame","LootTrackerSampleExport",UIParent,"BasicFrameTemplateWithInset")
        frame:SetSize(720,460)
        frame:SetPoint("CENTER")
        frame:SetFrameStrata("DIALOG")
        frame:SetClampedToScreen(true)
        frame:EnableMouse(true)
        frame:SetMovable(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart",frame.StartMoving)
        frame:SetScript("OnDragStop",frame.StopMovingOrSizing)
        frame:SetScript("OnHide",function() edit:ClearFocus() end)
        if UISpecialFrames then table.insert(UISpecialFrames,"LootTrackerSampleExport") end
        local title=frame:CreateFontString(nil,"OVERLAY","GameFontNormal")
        title:SetPoint("TOP",0,-6)
        title:SetText("LootTracker farming sample export")
        summary=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        summary:SetPoint("TOPLEFT",12,-30)
        local scroll=CreateFrame("ScrollFrame",nil,frame,"UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT",12,-50)
        scroll:SetPoint("BOTTOMRIGHT",-30,44)
        edit=CreateFrame("EditBox",nil,scroll)
        edit:SetMultiLine(true)
        edit:SetFontObject(ChatFontNormal)
        edit:SetWidth(678)
        edit:SetAutoFocus(false)
        edit:SetScript("OnEscapePressed",function() edit:ClearFocus() end)
        scroll:SetScrollChild(edit)
        local selectAll=CreateFrame("Button",nil,frame,"UIPanelButtonTemplate")
        selectAll:SetSize(110,24)
        selectAll:SetPoint("BOTTOMLEFT",12,12)
        selectAll:SetText("Select All")
        selectAll:SetScript("OnClick",function() edit:SetText(exportText); edit:SetFocus(); edit:HighlightText() end)
        local note=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        note:SetPoint("LEFT",selectAll,"RIGHT",12,0)
        note:SetText("Ctrl+C to copy. No player names, GUIDs or prices.")
    end
    summary:SetText(string.format("At least %d samples: %d/%d monsters, %d/%d disenchant groups",
        Export.MIN_SAMPLES,#data.monsters,counts.monsters,#data.disenchant,counts.disenchant))
    edit:SetText(exportText)
    frame:Show()
end
