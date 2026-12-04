-- One objective widget per raid row. Identity and carrier/stack evidence come
-- from the shared battleground Map and objective cache, never from raid auras.
local _,core=...
assert(type(issecretvalue)=="function","P03-NF requires native issecretvalue API")
local module=core.modules.raidframes
local Settings=core.facade.Settings
local Venues=module.Venues
local Map,Cache=BlitzBetaCore.Map,BlitzBetaCore.Objectives
local Icon=core.ObjectiveIcon
local Objectives={}
module.Objectives=Objectives
local PREFIX="raidframes.objectives"
local liveRows={}
local rowsByRecord={}
local POSITIONS={
    topleft={"TOPLEFT",2,-2},top={"TOP",0,-2},topright={"TOPRIGHT",-2,-2},
    right={"RIGHT",-2,0},bottomright={"BOTTOMRIGHT",-2,2},bottom={"BOTTOM",0,2},
    bottomleft={"BOTTOMLEFT",2,2},left={"LEFT",2,0},center={"CENTER",0,0},
}
local EXAMPLES={
    [1]={classification=0,stacks=4},
    [5]={classification=2},
    [6]={classification=1,stacks=7},
}

local function RowValues(row)
    return Venues:Values(Venues:Row(row))
end

local function Plain(value)
    return not issecretvalue(value)
end

local function RequireRecipe(classification,stacks)
    assert(Plain(classification) and Plain(stacks),"P03-NF requires public objective recipe")
    assert(classification==nil or (type(classification)=="number" and
        (classification==0 or classification==1 or classification==2)),"P03-NF unsupported objective classification")
    assert(stacks==nil or (type(stacks)=="number" and stacks==stacks
        and math.abs(stacks)<math.huge),"P03-NF invalid objective stacks")
    assert(classification~=nil or stacks==nil,"P03-NF orphan objective stacks")
end

local function Invalidate(row)
    row.objectiveProjectionSerial=(row.objectiveProjectionSerial or 0)+1
    row.objectiveProjectionValid=nil
    row.objectiveProjectionUnit,row.objectiveProjectionRecord,row.objectiveProjectionWidget=nil,nil,nil
    row.objectiveProjectionClass,row.objectiveProjectionStacks,row.objectiveProjectionName=nil,nil,nil
    row.objectiveProjectionNameKnown=nil
end

local function Unlink(row)
    local node=row.objectiveSubscription
    if not node then row.objectiveRecord=nil return end
    if node.previous then node.previous.next=node.next else rowsByRecord[node.record]=node.next end
    if node.next then node.next.previous=node.previous end
    node.active=false
    -- Keep the retired node's next pointer: a synchronous notification may
    -- already hold it while another view stops or rebinds this one.
    row.objectiveSubscription=nil
    row.objectiveRecord=nil
end

local function Link(row,record)
    if row.objectiveRecord==record and (record==nil or row.objectiveSubscription) then return end
    Unlink(row)
    Invalidate(row)
    row.objectiveRecord=record
    if not record then return end
    local first=rowsByRecord[record]
    local node={row=row,record=record,next=first,active=true}
    if first then first.previous=node end
    rowsByRecord[record]=node
    row.objectiveSubscription=node
end

-- Settings/venue are authoritative here: demand is evaluated before Runtime
-- has committed an enable/disable transition. Do not depend on Runtime.active.
function core.RaidFrameObjectivesLive()
    local session=core.environmentSession
    return core.ready==true and session~=nil
        and session.venue=="battleground"
        and Venues:Get("raidframes.common.enabled",session.venue)==true
        and Venues:Get(PREFIX..".enabled",session.venue)==true
end

local function Presence(row,shown)
    local changed=row.objectiveShown~=shown
    row.objectiveShown=shown
    module.Renderer:ObjectiveName(row)
    if changed and module.Auras then module.Auras:RefreshLayout(row) end
end

local function Draw(row,classification,stacks)
    local serial, widget = row.objectiveProjectionSerial, row.objectiveIcon
    Icon.Draw(widget,classification,stacks)
    if row.objectiveProjectionSerial==serial and row.objectiveIcon==widget then
        Presence(row,classification~=nil)
    end
end

local function Project(row,record,classification,stacks)
    RequireRecipe(classification,stacks)
    if row.objectiveProjectionValid
        and row.objectiveProjectionUnit==row.unit and row.objectiveProjectionRecord==record
        and row.objectiveProjectionWidget==row.objectiveIcon
        and row.objectiveProjectionClass==classification and row.objectiveProjectionStacks==stacks then
        -- Native names may be opaque even though carrier evidence is public.
        -- Keep that passthrough without comparing or caching an opaque value.
        local name=row.identityName
        if not Plain(name) then
            row.objectiveProjectionName=nil
            row.objectiveProjectionNameKnown=nil
            module.Renderer:ObjectiveName(row)
        elseif not row.objectiveProjectionNameKnown or row.objectiveProjectionName~=name
            or (row.objectiveName and not module.Renderer:NameFontReady(row,row.objectiveName)) then
            row.objectiveProjectionName=name
            row.objectiveProjectionNameKnown=true
            module.Renderer:ObjectiveName(row)
        end
        return
    end
    Invalidate(row)
    local serial=row.objectiveProjectionSerial
    row.objectiveProjectionValid=true
    row.objectiveProjectionUnit,row.objectiveProjectionRecord,row.objectiveProjectionWidget=row.unit,record,row.objectiveIcon
    row.objectiveProjectionClass,row.objectiveProjectionStacks=classification,stacks
    if Plain(row.identityName) then
        row.objectiveProjectionName=row.identityName
        row.objectiveProjectionNameKnown=true
    end
    -- The supported public recipe was asserted before comparison or painting.
    -- Opaque display names retain their separate native-text passthrough.
    Icon.Draw(row.objectiveIcon,classification,stacks)
    -- Native Show hooks can synchronously stop/rebind or redraw the row.
    -- Never finish an obsolete paint after that newer state has won.
    if row.objectiveProjectionSerial==serial then Presence(row,classification~=nil) end
end

-- This is public carrier-cache evidence, independent of native aura state.
-- Its authored widget bounds can lead the same-placement aura chain.
function Objectives:Leading(row)
    local rowValues=RowValues(row)
    if not row.objectiveShown or not row.objectiveIcon or not rowValues[PREFIX..".enabled"] then return end
    return {frame=row.objectiveIcon,x=rowValues[PREFIX..".offsetX"],y=rowValues[PREFIX..".offsetY"],key="objectives"},
        rowValues[PREFIX..".placement"]
end

local function StopIcon(row)
    local serial, widget = row.objectiveProjectionSerial, row.objectiveIcon
    if widget then Icon.Stop(widget) end
    if row.objectiveProjectionSerial==serial and row.objectiveIcon==widget then Presence(row,false) end
end

function Objectives:Stop(row)
    liveRows[row]=nil
    Unlink(row)
    Invalidate(row)
    StopIcon(row)
end

local function FrameLayer(frame,level)
    frame:SetFlattensRenderLayers(false)
    frame:SetFrameLevel(level)
    frame:EnableMouse(false)
end

local function Layers(row,widget)
    -- A page reparent/raise can collapse constructor-time child offsets.
    -- Restore the whole ordinary-widget stack, including the frames owning
    -- native cooldown art and the stack badge, on every cold refresh.
    local level=math.max(row.textHost:GetFrameLevel(),row.healthHost:GetFrameLevel(),
        row.healthGhost:GetFrameLevel(),row.absorbHost:GetFrameLevel(),row.absorbArtHost:GetFrameLevel())+10
    FrameLayer(widget,level)
    widget.glow:SetDrawLayer("BACKGROUND",0)
    widget.show.texture:SetDrawLayer("BACKGROUND",1)
    widget.icon:SetDrawLayer("ARTWORK",1)
    FrameLayer(widget.cooldown,level+1)
    FrameLayer(widget.base.layer,level+2)
    widget.base.texture:SetDrawLayer("ARTWORK",-1)
    FrameLayer(widget.half,level+3)
    widget.half.border:SetDrawLayer("OVERLAY",0)
    local stack=widget.stackText:GetParent()
    FrameLayer(stack,level+4)
    widget.stackBack:SetDrawLayer("OVERLAY",0)
    widget.stackText:SetDrawLayer("OVERLAY",1)
    FrameLayer(widget.countdownArt.layer,level+5)
    widget.countdownArt.text:SetDrawLayer("OVERLAY",0)
end

-- Name clipping uses physical bounds. Native icon/aura layout continues to
-- use the unscaled design bounds, avoiding group relayout on a frame resize.
function Objectives:ScaleLayout(row)
    local factor=row.iconScale
    assert(not issecretvalue(factor) and type(factor)=="number" and factor==factor
        and factor>0 and factor<math.huge,
        "BlitzFramesTwo Beta: objective geometry requires the public raid icon scale model")
    if row.objectiveBaseSize then row.objectiveSize=row.objectiveBaseSize*factor end
    if row.objectiveBaseInsetX then row.objectiveInsetX=row.objectiveBaseInsetX*factor end
    if row.objectiveBaseInsetY then row.objectiveInsetY=row.objectiveBaseInsetY*factor end
end

function Objectives:Prepare(row)
    local rowValues=RowValues(row)
    local venue=Venues:Row(row)
    if venue~="battleground" or not rowValues[PREFIX..".enabled"] then self:Stop(row) return false end
    Invalidate(row)
    local serial=row.objectiveProjectionSerial
    if not row.objectiveIcon then
        row.objectiveIcon=Icon.Create(row.iconHost,true)
    end
    local widget=row.objectiveIcon
    Layers(row,widget)
    if row.objectiveProjectionSerial~=serial then return false end
    Icon.Style(widget,rowValues,PREFIX)
    if row.objectiveProjectionSerial~=serial then return false end
    row.objectiveBaseSize=core.PlateIconLayoutSize(rowValues,PREFIX)
    row.objectivePlacement=rowValues[PREFIX..".placement"]
    local point=POSITIONS[row.objectivePlacement]
    row.objectiveBaseInsetX=2+rowValues[PREFIX..".offsetX"]
    row.objectiveBaseInsetY=2-rowValues[PREFIX..".offsetY"]
    self:ScaleLayout(row)
    widget:ClearAllPoints()
    widget:SetPoint(point[1],row.iconHost,point[1],
        point[2]+rowValues[PREFIX..".offsetX"],point[3]+rowValues[PREFIX..".offsetY"])
    module.Renderer:ObjectiveName(row)
    if row.objectiveProjectionSerial~=serial then return false end
    if row.objectiveShown and module.Auras then module.Auras:RefreshLayout(row) end
    return row.objectiveProjectionSerial==serial
end

function Objectives:RefreshColours(row,changes)
    local values=RowValues(row)
    local widget=row.objectiveIcon
    local style=values[PREFIX..".borderStyle"]
    if changes.objectives and widget and (style=="solid" or style=="closeHalo") then
        -- Preserve the complete layer stack, badge and running BlitzBetaArt
        -- animations. This edit changes only the static border's custom tint.
        core.SetPlateBorderColour(widget.half.border,values[PREFIX..".colourRed"],
            values[PREFIX..".colourGreen"],values[PREFIX..".colourBlue"],1)
    end
end

function Objectives:Refresh(row)
    -- Incoming session demand can precede the row's own venue commit. A
    -- disabled row has no widget and must not join carrier updates or draw.
    if not core.RaidFrameObjectivesLive() or not row.unit or not row.listening
        or row.dead or not row.frame:IsVisible()
        or not RowValues(row)[PREFIX..".enabled"] then self:Stop(row) return end
    if not row.objectiveIcon and not self:Prepare(row) then return end
    liveRows[row]=true
    local record=Map:Resolve(row.unit)
    Link(row,record)
    local classification,stacks
    if record then classification,stacks=Cache:Carrier(record) end
    Project(row,record,classification,stacks)
end

function Objectives:Preview(row,index)
    if not RowValues(row)[PREFIX..".enabled"] or row.sample and row.sample.dead then self:Stop(row) return end
    if not self:Prepare(row) then return end
    local example=EXAMPLES[index]
    Draw(row,example and example.classification,example and example.stacks)
end

Cache:OnChange(function(record)
    local node=rowsByRecord[record]
    while node do
        local following=node.next
        local row=node.row
        if node.active and row.objectiveSubscription==node and liveRows[row] then
            -- Validate the current occupant/eligibility before trusting the
            -- retained association; a native token may have changed hands.
            Objectives:Refresh(row)
        end
        node=following
    end
end)
Map:OnRemove(function(record)
    local node=rowsByRecord[record]
    while node do
        local following=node.next
        local row=node.row
        if node.active and row.objectiveSubscription==node then
            Unlink(row)
            Invalidate(row)
            StopIcon(row)
        end
        node=following
    end
end)
Map:OnRoster(function()
    for row in pairs(liveRows) do Objectives:Refresh(row) end
end)
Map:OnReset(function()
    -- Keep currently assigned live rows eligible for the next roster. Their
    -- old identities and icons must never survive a world/match reset.
    for row in pairs(liveRows) do
        Unlink(row)
        Invalidate(row)
        StopIcon(row)
    end
end)

-- The world event can arrive before the deferred venue commit. Re-enrol
-- assigned rows after that commit, including rows stopped during the reset.
local previousSession=core.OnEnvironmentSessionCommitted
function core.OnEnvironmentSessionCommitted(session)
    if previousSession then previousSession(session) end
    local runtime=module.Runtime
    if runtime and runtime.active then
        for _,row in ipairs(runtime.rows) do
            if row.listening then Objectives:Refresh(row) end
        end
    end
end
