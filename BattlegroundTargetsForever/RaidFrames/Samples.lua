local _, core = ...
local module = core.modules.raidframes
local Venues=module.Venues
local Renderer = module.Renderer
local ROLE_ORDER = {[1]=1, [0]=2, [2]=3}
local Samples = {}
module.Samples = Samples

local DATA = {
    {name="Aldric", role=0, colour={.96,.55,.73}, powerToken="MANA", health=100},
    {name="Brynn", isPlayer=true, role=1, colour={1,1,1}, powerToken="MANA", health=77, absorb=15, selected=true},
    {name="Cael", role=2, colour={1,.96,.41}, health=63, inRange=false, powerToken="ENERGY"},
    {name="Bob", role=2, colour={1,.49,.04}, health=95, powerToken="MANA"},
    {name="Elowen", role=2, colour={.25,.78,.92}, powerToken="MANA", health=41},
    {name="Faelan", role=0, colour={.78,.61,.43}, health=88, powerToken="RAGE"},
    {name="Gwyn", role=2, colour={1,.49,.04}, powerToken="MANA", health=0, dead=true},
    {name="Hale", role=1, colour={0,.44,.87}, powerToken="MANA", health=70, absorb=20},
}
for _,sample in ipairs(DATA)do sample.name=core.NativeNames:PublicFull(sample.name,"Example")end
-- Battleground Targets Forever: emulated spec icons for the "Spec" role-icon
-- mode (Paladin Protection, Priest Holy, Rogue Combat, Druid Balance, Mage
-- Frost, Warrior Protection, Druid Feral, Shaman Restoration).
local SAMPLE_SPECS={
    "Interface\\Icons\\Spell_Holy_DevotionAura","Interface\\Icons\\Spell_Holy_HolyBolt",
    "Interface\\Icons\\Ability_BackStab","Interface\\Icons\\Spell_Nature_StarFall",
    "Interface\\Icons\\Spell_Frost_FrostBolt02","Interface\\Icons\\Ability_Warrior_DefensiveStance",
    "Interface\\Icons\\Ability_Druid_CatForm","Interface\\Icons\\Spell_Nature_MagicImmunity",
}
for index,sample in ipairs(DATA)do sample.specIcon=SAMPLE_SPECS[index]end
local COLOUR_PATHS={}
for _,key in ipairs({"offensive","defensive","healing","objectives"}) do
    local prefix=key=="objectives" and "raidframes.objectives" or "raidframes.auras."..key
    for _,channel in ipairs({"Red","Green","Blue"}) do
        COLOUR_PATHS[prefix..".colour"..channel]=key
    end
end

-- Unknown or mixed changes retain the normal complete refresh. Profile
-- switches carry no leaf map and therefore take that same existing path.
function Samples:ColourChanges(paths)
    if not paths then return end
    local changes
    for path in pairs(paths) do
        local key=COLOUR_PATHS[path]
        if not key then return end
        changes=changes or {}
        changes[key]=true
    end
    return changes
end

local GEOMETRY_PATHS={
    ["raidframes.common.width"]="size",["raidframes.common.height"]="size",
    ["raidframes.common.spacing"]="spacing",
    ["raidframes.common.layout"]="layout",
    ["raidframes.common.offsetX"]="position",["raidframes.common.offsetY"]="position",
}

-- Only complete leaf maps can select a partial update. Mixed edits and
-- profile switches retain the full configuration path.
function Samples:GeometryChanges(paths)
    if not paths then return end
    local changes
    for path in pairs(paths) do
        local sizeLeaf=path:match("^raidframes%.common%.sizes%.%a+%.(%a+)$")
        local key=GEOMETRY_PATHS[path] or (sizeLeaf and (sizeLeaf=="layout" and "layout" or "size"))
            or (path:match("^raidframes%.common%.positions%.%a+%.%a+%.%a+$") and "position")
        if not key then return end
        changes=changes or {}
        changes[key]=true
    end
    return changes
end

function Samples:RefreshColours(set,changes)
    local life,operation=set._sampleLife,set._sampleOperation
    if not life then return false end
    for _,row in ipairs(set.rows) do
        module.Auras:RefreshColours(row,changes)
        if set._sampleLife~=life or set._sampleOperation~=operation then return false end
        module.Objectives:RefreshColours(row,changes)
        if set._sampleLife~=life or set._sampleOperation~=operation then return false end
    end
    return true
end

function Samples:Select(set,index)
    local life,operation=set._sampleLife,set._sampleOperation
    if not life then return false end
    set.selectedIndex=index
    for ordinal,row in ipairs(set.rows) do
        Renderer:Selection(row,ordinal==index)
        if set._sampleLife~=life or set._sampleOperation~=operation then return false end
    end
    return true
end

local function CreateSampleRow(set,sample,index)
    local frame=CreateFrame("Frame",nil,set.canvas)
    frame:EnableMouse(false) frame:SetMouseMotionEnabled(true)
    local row=Renderer:Create(frame)
    row.sample,row.sampleIndex=sample,index
    frame:HookScript("OnMouseDown",function(_,button)
        if InCombatLockdown() or not row.positionHost:IsVisible() or IsControlKeyDown() then return end
        if button=="LeftButton" then Samples:Select(set,index)
        elseif button=="RightButton" then Samples:Select(set,nil) end
    end)
    return row
end

function Samples:Create(parent, perColumn)
    local canvas=CreateFrame("Frame",nil,parent)
    canvas:EnableMouse(false)
    local set={canvas=canvas,rows={},displayRows={},pooledRows={},perColumn=perColumn or 4}
    for index,sample in ipairs(DATA) do
        local row=CreateSampleRow(set,sample,index)
        set.rows[index],set.displayRows[index],set.pooledRows[index]=row,row,row
        if sample.selected then set.selectedIndex=index end
    end
    return set
end

-- The world test retains its largest authored group. Changing brackets reuses
-- these rows; hidden samples have no unit feeds or active animations.
function Samples:SetCount(set,count)
    if #set.rows==count then return end
    assert(count>=1 and count<=40 and count==math.floor(count),"Invalid raid test capacity")
    local operation={}
    set._sampleOperation=operation
    for index=#set.pooledRows+1,count do
        local sample=DATA[(index-1)%#DATA+1]
        if index>#DATA then
            local copy={} for key,value in pairs(sample) do copy[key]=value end
            copy.name=sample.name.." "..math.ceil(index/#DATA)
            copy.isPlayer=nil
            sample=copy
        end
        local row=CreateSampleRow(set,sample,index)
        if set._sampleOperation~=operation then Renderer:Stop(row) return false end
        set.pooledRows[index]=row
    end
    for index=count+1,#set.pooledRows do Renderer:RetireText(set.pooledRows[index]) end
    for index=count+1,#set.pooledRows do
        set.pooledRows[index].aurasArrived=nil
        Renderer:Stop(set.pooledRows[index])
        if set._sampleOperation~=operation then return false end
    end
    set.rows,set.displayRows={},{}
    for index=1,count do
        local row=set.pooledRows[index]
        set.rows[index],set.displayRows[index]=row,row
    end
    if set.selectedIndex and set.selectedIndex>count then set.selectedIndex=nil end
    return true
end

-- Aura specimens arrive in turn behind the rows themselves, one row a frame
-- and never faster than Auras.ArrivalSpan, each fading in. Showing every row's
-- icons in the frame that shows the rows is almost the whole cost of a
-- bracket switch. A row arrives when it comes into view and again whenever
-- its size bracket changes. A row refreshed within its bracket is redrawn at
-- once, so an edit never blinks. This is one finite, event-born queue: the
-- refresh that starts it owns it; the next refresh, a stop or its last fade
-- ends it and leaves every specimen opaque.
local function EndArrivals(set)
    local arrivals=set.arrivals
    if not arrivals then return end
    set.arrivals=nil
    for row in pairs(arrivals.fading) do module.Auras:PreviewAlpha(row,1) end
    -- Rows still waiting were made transparent when they were queued.
    for index=arrivals.next,#arrivals.rows do module.Auras:PreviewAlpha(arrivals.rows[index],1) end
end

local function BeginArrivals(set,rows)
    if #rows==0 then return end
    table.sort(rows,function(a,b) return a.displayIndex<b.displayIndex end)
    -- The same pace as the live rows' load-in.
    local ARRIVAL_SPAN,ARRIVAL_FADE=module.Auras.ArrivalSpan,module.Auras.ArrivalFade
    local arrivals={rows=rows,next=1,fading={}}
    set.arrivals=arrivals
    function arrivals.step()
        if set.arrivals~=arrivals then return end
        local now=GetTime()
        -- The frame that began this refresh is not counted against the sweep.
        arrivals.began=arrivals.began or now
        local row=rows[arrivals.next]
        if row and (arrivals.next-1)*ARRIVAL_SPAN<=now-arrivals.began then
            arrivals.next=arrivals.next+1
            module.Auras:Preview(row,row.sampleIndex)
            if set.arrivals~=arrivals then return end
            row.aurasArrived=row.sizeProfile
            -- The fade below starts it at zero in this same frame.
            arrivals.fading[row]=now
        end
        for fading,started in pairs(arrivals.fading) do
            local progress=(now-started)/ARRIVAL_FADE
            if progress>=1 then
                arrivals.fading[fading]=nil
                module.Auras:PreviewAlpha(fading,1)
            else module.Auras:PreviewAlpha(fading,progress) end
        end
        if arrivals.next>#rows and next(arrivals.fading)==nil then set.arrivals=nil return end
        C_Timer.After(0,arrivals.step)
    end
    C_Timer.After(0,arrivals.step)
end

local function RefreshRows(self,set,life,operation)
    local function Current() return set._sampleLife==life and set._sampleOperation==operation end
    local arriving={}
    local values=Venues:Values(set.settingsVenue or Venues:ForProfile(set.sizeProfile or module.Layout:SizeProfile()))
    local function Get(key)
        if key=="width" then local width=module.Layout:Size(false,set.sizeProfile) return width end
        if key=="height" then local _,height=module.Layout:Size(false,set.sizeProfile) return height end
        if key=="layout" then return module.Layout:Mode(false,set.sizeProfile) end
        if key=="offsetX" then local x=module.Layout:Position(false,set.sizeProfile) return x end
        if key=="offsetY" then local _,y=module.Layout:Position(false,set.sizeProfile) return y end
        return values["raidframes.common." .. key]
    end
    local width, height, spacing = Get("width"), Get("height"), Get("spacing")
    if set.followLayout then
        set.layout=Get("layout")
        set.perColumn=module.Layout:Rows(#set.rows,set.layout)
        set.stride=module.Layout:Stride(#set.rows,set.layout)
    end
    local extentWidth,extentHeight=module.Layout:Extent(#set.rows,set.stride or set.perColumn,set.layout,
        width,height,spacing,set.sizeProfile or module.Layout:SizeProfile())
    set.width, set.height, set.spacing = width, height, spacing
    set.offsetX, set.offsetY = Get("offsetX"), Get("offsetY")
    set.enabled = Get("enabled")
    set.canvas:SetSize(extentWidth,extentHeight)
    if not Current() then return false end
    -- Authored roles are public. Keep sample identities and click selection
    -- stable while matching the live role/self ordering and orientation.
    table.sort(set.displayRows, function(a,b)
        local first,second=ROLE_ORDER[a.sample.role] or 4,ROLE_ORDER[b.sample.role] or 4
        if first~=second then return first<second end
        if (a.sample.isPlayer==true)~=(b.sample.isPlayer==true) then return a.sample.isPlayer==true end
        return a.sampleIndex<b.sampleIndex
    end)
    for index,row in ipairs(set.displayRows) do row.displayIndex=index end
    for index, row in ipairs(set.rows) do
        local profile=set.sizeProfile or module.Layout:SizeProfile()
        row.sizeProfile,row.settingsVenue=profile,set.settingsVenue
        if not Renderer:BeginText(row) or not Current() then return false end
        Renderer:Layout(row, width, height)
        if not Current() then return false end
        row.frame:ClearAllPoints()
        if not Current() then return false end
        local px,py=module.Layout:Point(row.displayIndex,set.stride or set.perColumn,set.layout,
            width,height,spacing,set.sizeProfile or module.Layout:SizeProfile())
        row.frame:SetPoint("TOPLEFT",set.canvas,"TOPLEFT",px,-py)
        if not Current() then return false end
        local sample = row.sample
        if not Renderer:Identity(row, sample.name, sample.colour[1], sample.colour[2], sample.colour[3], true)
            or not Current() then return false end
        Renderer:Role(row, sample.role, sample.role~=nil and Get("showRoleIcons") or "none")
        if not Current() then return false end
        Renderer:Health(row, 100, sample.health, sample.dead==true, true)
        if not Current() then return false end
        local powerMode=Get("powerMode")
        local showPower=powerMode=="all" or powerMode=="healer" and sample.role==1
        module.Power:Configure(row,showPower)
        if not Current() then return false end
        if showPower then
            -- Authored resource levels only; previews never query units.
            module.Power:Update(row,100,sample.dead and 0 or sample.power or 35+index*7,
                sample.powerToken,true)
        if not Current() then return false end
        end
        Renderer:Absorb(row, 100, sample.dead and 0 or sample.absorb or 0, true)
        if not Current() then return false end
        Renderer:Range(row, sample.inRange ~= false, true, Get("rangeOpacity"))
        if not Current() then return false end
        Renderer:Selection(row, set.selectedIndex==index)
        if not Current() then return false end
        module.Objectives:Preview(row,index)
        if not Current() then return false end
        if row.aurasArrived==profile then
            module.Auras:Preview(row,index)
        else
            -- Its specimens stay unseen until their turn, including those of
            -- its previous bracket and any a healing-spell refresh draws
            -- meanwhile.
            module.Auras:PreviewAlpha(row,0)
            arriving[#arriving+1]=row
        end
        if not Current() then return false end
        Renderer:Show(row, false)
        if not Current() then return false end
    end
    if not Current() then return false end
    BeginArrivals(set,arriving)
    return true
end

function Samples:Refresh(set)
    self:SuspendText(set)
    local life,operation={},{}
    set._sampleLife,set._sampleOperation=life,operation
    local result = RefreshRows(self, set, life, operation)

    return result==true and set._sampleLife==life and set._sampleOperation==operation
end

function Samples:RefreshGeometry(set,changes)
    local life=set._sampleLife
    if not life then return false end
    local operation={}
    set._sampleOperation=operation
    local function Current() return set._sampleLife==life and set._sampleOperation==operation end
    local values=Venues:Values(set.settingsVenue or Venues:ForProfile(set.sizeProfile or module.Layout:SizeProfile()))
    for _,row in ipairs(set.rows) do row.resizeDetailsSuspended=nil end
    assert(set.width,"BlitzFramesTwo Beta: active raid sample geometry is required")
    local function Get(key)
        if key=="width" then local width=module.Layout:Size(false,set.sizeProfile) return width end
        if key=="height" then local _,height=module.Layout:Size(false,set.sizeProfile) return height end
        if key=="layout" then return module.Layout:Mode(false,set.sizeProfile) end
        if key=="offsetX" then local x=module.Layout:Position(false,set.sizeProfile) return x end
        if key=="offsetY" then local _,y=module.Layout:Position(false,set.sizeProfile) return y end
        return values["raidframes.common."..key]
    end
    local width,height,spacing=Get("width"),Get("height"),Get("spacing")
    set.width,set.height,set.spacing=width,height,spacing
    set.offsetX,set.offsetY=Get("offsetX"),Get("offsetY")
    if set.followLayout then
        set.layout=Get("layout")
        set.perColumn=module.Layout:Rows(#set.rows,set.layout)
        set.stride=module.Layout:Stride(#set.rows,set.layout)
    end
    if not (changes.size or changes.spacing or changes.layout) then return Current() end
    local extentWidth,extentHeight=module.Layout:Extent(#set.rows,set.stride or set.perColumn,set.layout,
        width,height,spacing,set.sizeProfile or module.Layout:SizeProfile())
    set.canvas:SetSize(extentWidth,extentHeight)
        if not Current() then return false end
    for _,row in ipairs(set.rows) do
        row.sizeProfile,row.settingsVenue=set.sizeProfile or module.Layout:SizeProfile(),set.settingsVenue
        if changes.size then Renderer:Layout(row,width,height) end
        if not Current() then return false end
        row.frame:ClearAllPoints()
        if not Current() then return false end
        local px,py=module.Layout:Point(row.displayIndex,set.stride or set.perColumn,set.layout,
            width,height,spacing,set.sizeProfile or module.Layout:SizeProfile())
        row.frame:SetPoint("TOPLEFT",set.canvas,"TOPLEFT",px,-py)
        if not Current() then return false end
    end
    -- Aura/objective art, sample counts and timers are unchanged. Their
    -- existing parent anchors follow the new frame and power-strip bounds.
    return Current()
end

function Samples:PreviewResize(set,width,height,details)
    local life=set._sampleLife
    if not life then return false end
    local operation={}
    set._sampleOperation=operation
    local function Current() return set._sampleLife==life and set._sampleOperation==operation end
    local values=Venues:Values(set.settingsVenue or Venues:ForProfile(set.sizeProfile or module.Layout:SizeProfile()))
    set.width,set.height=width,height
    local spacing=values["raidframes.common.spacing"]
    set.spacing=spacing
    local extentWidth,extentHeight=module.Layout:Extent(#set.rows,set.stride or set.perColumn,set.layout,
        width,height,spacing,set.sizeProfile or module.Layout:SizeProfile())
    set.canvas:SetSize(extentWidth,extentHeight)
        if not Current() then return false end
    for _,row in ipairs(set.rows) do
        row.resizeDetailsSuspended=not details or nil
        if details then Renderer:Layout(row,width,height) else Renderer:ResizeBody(row,width,height) end
        if not Current() then return false end
        row.resizeDetailsSuspended=true
        row.frame:ClearAllPoints()
        if not Current() then return false end
        local px,py=module.Layout:Point(row.displayIndex,set.stride or set.perColumn,set.layout,
            width,height,spacing,set.sizeProfile or module.Layout:SizeProfile())
        row.frame:SetPoint("TOPLEFT",set.canvas,"TOPLEFT",px,-py)
        if not Current() then return false end
    end
    return Current()
end

function Samples:Enter(set)
    local life,operation=set._sampleLife,set._sampleOperation
    if not life then return false end
    for _,row in ipairs(set.rows) do
        local _,y=module.Layout:Cell(row.displayIndex,set.stride or set.perColumn,set.layout)
        Renderer:Show(row,true,y+1)
        if set._sampleLife~=life or set._sampleOperation~=operation then return false end
    end
    return true
end

function Samples:SuspendText(set)
    set._sampleLife,set._sampleOperation=nil,nil
    EndArrivals(set)
    for _,row in ipairs(set.pooledRows) do
        row.resizeDetailsSuspended=nil
        Renderer:RetireText(row)
    end
end

function Samples:Stop(set)
    self:SuspendText(set)
    local operation={}
    set._sampleOperation=operation
    set.canvas:Hide()
    if set._sampleOperation~=operation then return false end
    for _,row in ipairs(set.rows) do
        row.aurasArrived=nil
        Renderer:Stop(row)
        if set._sampleOperation~=operation then return false end
    end
    set._sampleOperation=nil
    return true
end