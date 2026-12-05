local _, core = ...
local module = core.modules.raidframes
local Art, Native = core.modules.targets.BarArt, core.modules.targets
local Material, Motion, Power = module.Material, module.Motion, module.Power
local Prediction = module.Prediction
local Renderer = {}
local WHITE = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga"
local ROLE_SHEET = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\RoleIconsPaper6500.blp"
-- Battleground Targets Forever: Small/Large like the Targets role icons
-- (a medallion of 40%/60% of the frame height, inset a tenth of it).
-- "spec" shows the spec icon at the large size (the role icon stands in
-- while a spec is unknown).
local ROLE_SCALE = {small=.40, large=.60, spec=.60}
local CONTENT_INSET = 5/70
local OBJECTIVE_NAME_FADE_WIDTH = 50
-- The hover glow and its rim spill over neighbouring rows. Their two hosts
-- sit this far above the rest of the row, permanently, so that they draw
-- over every row's content; they are transparent unless hovered. Nothing is
-- raised or lowered on hover.
local HOVER_LIFT = 40
local roleCells
assert(type(issecretvalue)=="function" and type(CreateFrame)=="function"
    and type(CreateVector2D)=="function" and type(Enum)=="table"
    and type(Enum.StatusBarInterpolation)=="table" and type(Enum.UITextureSliceMode)=="table"
    and type(Enum.LuaCurveType)=="table" and type(C_CurveUtil)=="table"
    and type(C_CurveUtil.CreateCurve)=="function"
    and type(C_CurveUtil.EvaluateColorValueFromBoolean)=="function",
    "BlitzFramesTwo Beta: native raid presentation APIs are required")
local function NativeCode(value)
    return not issecretvalue(value) and type(value)=="number" and value==value
        and value>=0 and value<math.huge and value%1==0
end
local modes=Enum.StatusBarInterpolation
local SNAP,EASE,STRETCHED,STEP=modes.Immediate,modes.ExponentialEaseOut,
    Enum.UITextureSliceMode.Stretched,Enum.LuaCurveType.Step
assert(NativeCode(SNAP) and NativeCode(EASE) and SNAP~=EASE
    and NativeCode(STRETCHED) and NativeCode(STEP),
    "BlitzFramesTwo Beta: native raid interpolation/slice/curve members are required")
local Texture, Mask = Material.Texture, Material.Mask
local FontRequests=assert(core.FontRequests,
    "BlitzFramesTwo Beta: raid font request owner is required")
assert(type(core.DescribeRuntimeFont)=="function"
    and not issecretvalue(PLAYER_OFFLINE) and type(PLAYER_OFFLINE)=="string"
    and not issecretvalue(DEAD) and type(DEAD)=="string",
    "BlitzFramesTwo Beta: raid font policy and native status labels are required")

local function TextCurrent(row,life)
    return life~=nil and row._raidText==life and life.active==true
end

local function FontCurrent(row,life,record)
    return TextCurrent(row,life) and life.regions[record.region]==record
end

local function TextAlpha(row,life,record,ready)
    if not FontCurrent(row,life,record) then return false end
    local alpha=ready and record.delivered and 1 or 0
    if record.alpha==alpha then return true end
    record.alpha=nil
    local setter=record.region.SetAlpha
    if not FontCurrent(row,life,record) then return false end
    assert(type(setter)=="function","BlitzFramesTwo Beta: native raid label alpha is required")
    setter(record.region,alpha)
    if not FontCurrent(row,life,record) then return false end
    record.alpha=alpha
    return true
end

local function RetireText(row)
    local life=row._raidText
    row._raidText=nil
    row._detailLayoutOperation=nil
    row._objectiveNameConstruction=nil
    if not life then return end
    life.active=false
    life.regions={}
    FontRequests:Retire(life.owner)
end

local function TextOperation(row,life,operation)
    local result = operation()

    return result
end

local function DeliverText(row,life,region,value,key,operation)
    return TextOperation(row,life,function()
        local setter=region.SetText
        if not TextCurrent(row,life) or life[key]~=operation then return false end
        assert(type(setter)=="function","BlitzFramesTwo Beta: native raid text sink is required")
        setter(region,value)
        return TextCurrent(row,life) and life[key]==operation
    end)
end

function Renderer:BeginText(row)
    RetireText(row)
    local life={active=true,beginning=true,regions={},nameDelivered=false,statusDelivered=false,statusSerial=0,identitySerial=0,objectiveSerial=0}
    row._raidText=life
    -- Only public readable names enter font policy. Old native passthrough
    -- content is not authoritative for a newly assigned row.
    row.readableName,row.identityName=nil,nil
    life.owner=FontRequests:NewOwner(function() return TextCurrent(row,life) end,
        function(region,ready)
            local record=life.regions[region]
            if not record or not FontCurrent(row,life,record) then return end
            TextOperation(row,life,function()
                record.ready=ready
                return TextAlpha(row,life,record,ready)
            end)
        end)
    return TextOperation(row,life,function()
        local regions={row.name,row.status}
        if row.objectiveName then regions[#regions+1]=row.objectiveName end
        local records={}
        for _,region in ipairs(regions) do
            local record={region=region,delivered=false,ready=false}
            life.regions[region]=record
            records[#records+1]=record
        end
        for _,record in ipairs(records) do
            if not TextAlpha(row,life,record,false) then return false end
        end
        life.beginning=false
        return TextCurrent(row,life)
    end)
end

function Renderer:RetireText(row)
    RetireText(row)
end

function Renderer:NameFontReady(row,region)
    local life=row._raidText
    local record=life and life.regions[region]
    return record~=nil and FontCurrent(row,life,record)
        and record.ready==true and record.delivered==true and record.alpha==1
end

local function CancelFont(row,region)
    local life=row._raidText
    if not region or not TextCurrent(row,life) then return end
    local previous=life.regions[region]
    if not previous then return end
    if previous.face==nil and not previous.delivered and not previous.ready
        and previous.alpha==0 then return true end
    local record={region=region,ready=false,delivered=false,alpha=previous.alpha}
    life.regions[region]=record
    FontRequests:Cancel(life.owner,region)
    return TextOperation(row,life,function() return TextAlpha(row,life,record,false) end)
end

local function BindFont(row,region,face,size,delivered)
    local life=row._raidText
    if not TextCurrent(row,life) or not delivered then return false end
    return TextOperation(row,life,function()
        local record=life.regions[region]
        if not record or record.face~=face or record.size~=size then
            local previous=record
            record={region=region,face=face,size=size,ready=false,delivered=true,
                alpha=previous and previous.alpha}
            life.regions[region]=record
            if not TextAlpha(row,life,record,false) then return false end
        else record.delivered=true end
        local ready=FontRequests:Bind(life.owner,region,face,size,"",true)
        if not FontCurrent(row,life,record) then return false end
        record.ready=ready
        return TextAlpha(row,life,record,ready) and ready
    end)
end

local function DefaultFace(name)
    local face,required,external=core.DescribeRuntimeFont("default",name)
    assert(type(face)=="string" and required==true and external==nil,
        "BlitzFramesTwo Beta: raid text requires its explicit native default face")
    return face
end

local function Frame(parent,level,owner)
    local frame=CreateFrame("Frame",nil,parent)
    if owner then owner.position=frame end
    frame:EnableMouse(false)
    if level then frame:SetFrameLevel(level) end
    return frame
end

local function Bar(parent, level)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:EnableMouse(false)
    bar:SetAllPoints(parent)
    if level then bar:SetFrameLevel(level) end
    bar:SetMinMaxValues(0, 1) bar:SetValue(0, SNAP)
    bar:SetStatusBarTexture(Art.FILL)
    bar:GetStatusBarTexture():SetDrawLayer("ARTWORK", 0)
    return bar
end

local function Halo(parent, path, red, green, blue, alpha, level)
    local texture = Texture(parent, "OVERLAY", level)
    texture:SetTexture(path, "CLAMP", "CLAMP", "LINEAR")
    texture:SetBlendMode("ADD") texture:SetVertexColor(red, green, blue, alpha)
    assert(type(texture.SetTextureSliceMode)=="function",
        "BlitzFramesTwo Beta: native raid texture slicing is required")
    texture:SetTextureSliceMode(STRETCHED)
    return texture
end

-- Battleground Targets Forever: the raid font picker. Names in another
-- alphabet still get their own face; a shared-media font resolves by name.
local FONT_PATH="core.shared.media.raidFont"
local function FontKey()
    local ok,key=pcall(core.facade.Settings.Get,core.facade.Settings,FONT_PATH)
    if not ok or issecretvalue(key) or type(key)~="string" or key=="" then return "default" end
    return key
end
local function SelectedFace(name,key)
    if key~="default" then
        local ok,face,_,external=pcall(core.DescribeRuntimeFont,key,name)
        if ok and type(face)=="string" then return face end
        if ok and type(external)=="string" then
            local media=LibStub and LibStub("LibSharedMedia-3.0",true)
            local path=media and media:Fetch("font",external,true)
            if type(path)=="string" then return path end
        end
    end
    return DefaultFace(name)
end

local function Font(row,region)
    local life=row._raidText
    if not TextCurrent(row,life) or not life.nameDelivered then return false end
    local name=row.readableName
    local key=FontKey()
    if life.face==nil or life.readableName~=name or life.fontKey~=key then
        local face=TextOperation(row,life,function() return SelectedFace(name,key) end)
        if not TextCurrent(row,life) or row.readableName~=name then return false end
        life.face=face
        life.readableName=name
        life.fontKey=key
    end
    return BindFont(row,region or row.name,life.face,row.nameSize,true)
end

local function StatusFont(row)
    local life=row._raidText
    if not TextCurrent(row,life) or not life.statusDelivered then return false end
    if row.statusText=="" then CancelFont(row,row.status) return false end
    local key=FontKey()
    if not life.statusFace or life.statusKey~=key then
        local face=TextOperation(row,life,function() return SelectedFace(nil,key) end)
        if not TextCurrent(row,life) then return false end
        life.statusFace=face
        life.statusKey=key
    end
    return BindFont(row,row.status,life.statusFace,row.statusSize,true)
end

local fontRows=setmetatable({},{__mode="k"})
do
    local previous=core.OnSettingsChanged
    core.OnSettingsChanged=function(generation,sections)
        if previous then previous(generation,sections) end
        if sections and not sections["core.shared"] then return end
        local paths=core.GetChangedSettingPaths and core.GetChangedSettingPaths(sections)
        if paths and not paths[FONT_PATH] then return end
        for row in pairs(fontRows) do
            pcall(Font,row)
            pcall(StatusFont,row)
        end
    end
end

local function ScaleNumber(value,optional)
    assert(not issecretvalue(value) and (optional and value==nil
        or type(value)=="number" and value==value and value>0 and value<math.huge),
        "BlitzFramesTwo Beta: raid icon geometry requires public positive dimensions and scale")
    return value
end

-- Battleground Targets Forever: while a status (Dead/Offline) is shown in the
-- centre, the name is hidden so the two texts never overlap.
local function StatusShown(row)
    local text=row.statusText
    return type(text)=="string" and text~=""
end
local function ApplyStatusName(row)
    local hidden=StatusShown(row)
    if row.objectiveNameClip then row.objectiveNameClip:SetAlpha(hidden and 0 or 1) end
    if hidden then row.name:Hide()
    elseif not row.objectiveNameFaded then row.name:Show() end
end

local function LayoutRole(row)
    local factor=ScaleNumber(row.iconScale)
    local height,width=row.appliedHeight,row.appliedWidth
    if not row.sample and row._roleLayoutWidth==width and row._roleLayoutHeight==height
        and row._roleLayoutScale==factor and row._roleLayoutBaseHeight==row.iconBaseHeight
        and row._roleLayoutMode==row.roleMode and row._roleLayoutName==row.name
        and row._roleLayoutHost==row.textHost and row._roleLayoutIcon==row.roleIcon then return end
    row._roleLayoutWidth=nil
    local scale=ROLE_SCALE[row.roleMode]
    local inset=height*CONTENT_INSET
    local left=inset
    if scale then
        local baseHeight=row.iconBaseHeight or height
        local size,gap=baseHeight*scale,math.max(1,baseHeight*.02)
        local roleInset=baseHeight/10
        -- The paper art fills half the tile: left side, centred vertically.
        row.roleIcon:SetSize(size*2,size*2)
        row.roleIcon:ClearAllPoints()
        row.roleIcon:SetPoint("CENTER",row.textHost,"LEFT",(roleInset+size/2)*factor,0)
        if row.specIcon then
            row.specIcon:SetSize(size*factor,size*factor)
            row.specIcon:ClearAllPoints()
            row.specIcon:SetPoint("CENTER",row.roleIcon,"CENTER",0,0)
        end
        left=math.max(inset,(roleInset+size+gap)*factor)
    end
    -- Battleground Targets Forever: the name sits exactly in the frame's
    -- centre; the box is symmetric so the role icon keeps its left place.
    row.name:ClearAllPoints()
    row.name:SetPoint("CENTER",row.textHost,"CENTER",0,0)
    row.name:SetWidth(math.max(1,width-2*left))
    row.name:SetHeight(0)
    row.name:SetJustifyH("CENTER")
    row.name:SetJustifyV("MIDDLE")
    row.nameInsetLeft=left
    if not row.sample then
        row._roleLayoutWidth,row._roleLayoutHeight=width,height
        row._roleLayoutScale,row._roleLayoutBaseHeight=factor,row.iconBaseHeight
        row._roleLayoutMode,row._roleLayoutName=row.roleMode,row.name
        row._roleLayoutHost,row._roleLayoutIcon=row.textHost,row.roleIcon
    end
end

-- Carrier evidence is public cached state, unlike native aura-container
-- occupancy. Only an actual Top-left objective replaces the role and masks
-- the beginning of the name; Top-right cooldowns never affect this label.
local function NewObjectiveName(row)
    local receipt={}
    row._objectiveNameConstruction=receipt
    local host,frame,unit,icon=row.textHost,row.frame,row.unit,row.objectiveIcon
    local width,height,placement=row.appliedWidth,row.appliedHeight,row.objectivePlacement
    local profile,generation,session=core.activeProfile,core.settingsSnapshotGeneration,core.environmentSession
    local textLife=row._raidText
    local domain,epoch=session and session.domainID,session and session.sessionEpoch
    local function Current()
        local current=core.environmentSession
        return row._objectiveNameConstruction==receipt and row.objectiveNameClip==nil
            and row._raidText==textLife
            and row.textHost==host and row.frame==frame and row.unit==unit and row.objectiveIcon==icon
            and row.appliedWidth==width and row.appliedHeight==height and row.objectiveShown==true
            and row.objectivePlacement==placement
            and core.activeProfile==profile and core.settingsSnapshotGeneration==generation
            and current==session and (current==nil or current.domainID==domain and current.sessionEpoch==epoch)
    end
    local clip,label
    local complete = (function()
        clip=CreateFrame("Frame",nil,host,"DisableUntrustedLayoutScriptsTemplate")
        assert(type(clip.SetAlphaGradient)=="function",
            "BlitzFramesTwo Beta: native objective-name gradient is required")
        clip:EnableMouse(false)
        clip:SetFrameLevel(host:GetFrameLevel())
        clip:SetClipsChildren(true)
        -- Only the unpublished owned child is configured here. No identity
        -- text or native unit/aura data is acquired by this constructor.
        label=clip:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        label:SetAlpha(0)
        label:SetJustifyH("LEFT") label:SetJustifyV("TOP") label:SetWordWrap(false)
        label:SetTextColor(1,1,1,1)
        label:SetShadowColor(0,0,0,.9) label:SetShadowOffset(1,-1)
        return Current()
    end)()
    if not complete then

        if clip and row.objectiveNameClip~=clip then clip.Hide(clip) end
        if row._objectiveNameConstruction==receipt then row._objectiveNameConstruction=nil end

        return nil,nil,"superseded"
    end
    row._objectiveNameConstruction=nil
    return clip,label
end

function Renderer:ObjectiveName(row)
    local life,operation=row._raidText
    if life then
        life.objectiveSerial=life.objectiveSerial+1
        operation=life.objectiveSerial;life.objectiveOperation=operation
    end
    local function Current()
        return row._raidText==life and (life==nil or life.objectiveOperation==operation)
    end
    if not row.appliedWidth or not row.appliedHeight then row._objectiveNameConstruction=nil return end
    local carrying=row.objectiveShown==true and row.objectivePlacement=="topleft"
        and row.objectiveIcon~=nil
    -- Battleground Targets Forever: the name stays centred while carrying an
    -- objective (no top-left faded label). The role icon only steps aside
    -- when the objective icon actually sits inside the frame.
    local inside=carrying and ((row.objectiveInsetX or 2)+(row.objectiveSize or 0)>0)
    local active=false
    local clip=row.objectiveNameClip
    if active and not clip then
        local label,reason
        clip,label,reason=NewObjectiveName(row)
        if not clip then
            assert(reason=="superseded","BlitzFramesTwo Beta: objective-name construction must report its owner")
            return
        end
        row.objectiveNameClip,row.objectiveName=clip,label
    else row._objectiveNameConstruction=nil end
    if active then
        assert(type(clip.SetAlphaGradient)=="function",
            "BlitzFramesTwo Beta: native objective-name gradient is required")
    end
    row.objectiveNameFaded=active==true
    if not active then
        CancelFont(row,row.objectiveName)
        if not Current() then return end
        if row.sample or row._objectiveNameActive~=false then
            if clip then clip:Hide() end
            if not StatusShown(row) then row.name:Show() end
        end
        row.roleIcon:SetAlpha(inside and 0 or 1)
        if row.specIcon then row.specIcon:SetAlpha(inside and 0 or 1) end
        if row.sample then
            row._objectiveNameActive,row._objectiveNameLayout=nil,nil
        else row._objectiveNameActive=false end
        return
    end
    local height,width=row.appliedHeight,row.appliedWidth
    local inset,nameSize=height*CONTENT_INSET,row.nameSize
    local left=row.nameInsetLeft or inset
    local label=row.objectiveName
    -- Names may be secret: always forward the latest value, while the clip
    -- and label geometry depend only on authored, public frame settings.
    if TextCurrent(row,life) then
        if not DeliverText(row,life,label,row.identityName,"objectiveOperation",operation) then return end
    else label:SetText(row.identityName) end
    Font(row,label)
    if not Current() then return end
    local level=row.textHost:GetFrameLevel()
    local objectiveX,objectiveY=row.objectiveInsetX or 2,row.objectiveInsetY or 2
    local objectiveSize=row.objectiveSize or 0
    local layout=row._objectiveNameLayout
    if not row.sample and row._objectiveNameActive and layout
        and layout.width==width and layout.height==height and layout.nameSize==nameSize
        and layout.roleMode==row.roleMode and layout.icon==row.objectiveIcon
        and layout.left==left
        and layout.x==objectiveX and layout.y==objectiveY and layout.size==objectiveSize
        and layout.level==level and layout.host==row.textHost and layout.clip==clip then return end
    row._objectiveNameActive=nil
    clip:SetFrameLevel(level)
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT",row.textHost,"TOPLEFT",left,-inset)
    label:SetSize(math.max(1,width-left-inset),nameSize+6)
    label:Show()
    row.name:Hide() row.roleIcon:SetAlpha(0) if row.specIcon then row.specIcon:SetAlpha(0) end
    if StatusShown(row) then clip:SetAlpha(0) else clip:SetAlpha(1) end
    clip:ClearAllPoints()
    clip:SetHeight(nameSize+6)
    clip:SetAlphaGradient(0,CreateVector2D(0,0))
    clip:SetAlphaGradient(1,CreateVector2D(0,0))
    if objectiveX+objectiveSize+2<width-inset then
        clip:SetPoint("TOPLEFT",row.objectiveIcon,"TOPRIGHT",2,objectiveY-inset+2)
        clip:SetPoint("TOPRIGHT",row.textHost,"TOPRIGHT",-inset,-inset+2)
        clip:SetAlphaGradient(0,CreateVector2D(OBJECTIVE_NAME_FADE_WIDTH*nameSize/12,0))
        clip:Show()
    else
        clip:SetPoint("TOPLEFT",row.textHost,"TOPLEFT",left,-inset+2)
        clip:SetWidth(1) clip:Hide()
    end
    if not row.sample then
        layout=layout or {}
        layout.width,layout.height,layout.nameSize=width,height,nameSize
        layout.roleMode,layout.icon=row.roleMode,row.objectiveIcon
        layout.left=left
        layout.x,layout.y,layout.size=objectiveX,objectiveY,objectiveSize
        layout.level,layout.host,layout.clip=level,row.textHost,clip
        row._objectiveNameLayout,row._objectiveNameActive=layout,true
    else row._objectiveNameLayout=nil end
end

local function RoleCell(role)
    if not roleCells then
        -- Assigned raid roles are LFGRole (0/1/2), while the shared paper
        -- sheet uses BG flags (2/4/8). Keep this display conversion native:
        -- restricted role values never enter a Lua lookup or comparison.
        local prepared=C_CurveUtil.CreateCurve()
        prepared:SetType(STEP)
        prepared:AddPoint(-1,1)
        prepared:AddPoint(0,2)
        prepared:AddPoint(1,4)
        prepared:AddPoint(2,8)
        prepared:AddPoint(3,1)
        assert(type(prepared.Evaluate)=="function",
            "BlitzFramesTwo Beta: native raid role curve reader is required")
        roleCells=prepared
    end
    return roleCells:Evaluate(role)
end

local function CreateRow(self,frame,visualParent,owner)
    local position=Frame(visualParent or frame,nil,owner)
    if not visualParent then position:SetAllPoints(frame) end
    position:Hide()
    local visual = Frame(position)
    visual:SetPoint("CENTER", position, "CENTER", 0, 0)
    local content = Frame(visual)
    content:SetAllPoints(visual)
    local shadow = Texture(visual, "BACKGROUND", -8)
    shadow:SetTexture(Material.SHADOW, "CLAMP", "CLAMP", "LINEAR")
    shadow:SetVertexColor(0, 0, 0, .38)
    Material.TrackShadow(shadow)
    assert(type(shadow.SetTextureSliceMode)=="function",
        "BlitzFramesTwo Beta: native raid texture slicing is required")
    shadow:SetTextureSliceMode(STRETCHED)
    local bar = Bar(content)
    local ghost = Bar(content, bar:GetFrameLevel()+1)
    ghost:ClearAllPoints()
    ghost:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    ghost:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 0, 0)
    ghost:SetStatusBarColor(1, 1, 1, 1) ghost:Hide()
    local ghostFill = ghost:GetStatusBarTexture()
    ghostFill:SetGradient("HORIZONTAL", Art.DEATH_TAIL, Art.DEATH_EDGE)
    local ghostShape = Mask(ghost, content)
    local ghostRight, ghostLeft = Material.Feathers(ghost)
    ghostFill:AddMaskTexture(ghostShape)
    ghostFill:AddMaskTexture(ghostRight) ghostFill:AddMaskTexture(ghostLeft)
    ghostFill:SetSnapToPixelGrid(false) ghostFill:SetTexelSnappingBias(0)

    local absorb = Bar(content, bar:GetFrameLevel()+2)
    absorb:SetStatusBarTexture(WHITE)
    local source = absorb:GetStatusBarTexture()
    source:SetAlpha(0) source:SetSnapToPixelGrid(false) source:SetTexelSnappingBias(0)
    local glass = Frame(content, bar:GetFrameLevel()+2)
    glass:SetAllPoints(content)
    local absorbShape = Mask(glass, content)
    local absorbReveal = Mask(glass, source, WHITE)
    local fill = Texture(glass, "ARTWORK", -1)
    fill:SetTexture(Art.ABSORB_FILL, "CLAMP", "CLAMP", "LINEAR")
    fill:SetAllPoints(content) fill:SetAlpha(0)
    fill:AddMaskTexture(absorbShape) fill:AddMaskTexture(absorbReveal)
    local absorbEdge = Texture(glass, "ARTWORK", 0)
    absorbEdge:SetTexture(Art.ABSORB_EDGE, "CLAMP", "CLAMP", "LINEAR")
    absorbEdge:SetBlendMode("ADD") absorbEdge:SetAlpha(0)
    absorbEdge:SetPoint("CENTER", source, "RIGHT", 0, 0)
    absorbEdge:AddMaskTexture(absorbShape)

    local highlight = Frame(visual, bar:GetFrameLevel()+4)
    highlight:SetAllPoints(visual) highlight:SetIgnoreParentAlpha(true)
    local lightShape = Mask(highlight, content)
    -- One continuous sideways falloff: a full-height strip with no flat core
    -- or gradient joins. Baked alpha spreads the light softly from the centre.
    local light = Texture(highlight, "ARTWORK", 0)
    light:SetTexture(Material.CENTRE_LIGHT, "CLAMP", "CLAMP", "LINEAR")
    light:SetAllPoints(highlight) light:SetBlendMode("ADD")
    light:AddMaskTexture(lightShape)
    highlight.light=light
    -- Text shares the range-faded content parent. Its own alpha remains
    -- available to the native entrance label reveal.
    local text = Frame(content, bar:GetFrameLevel()+5)
    text:SetAllPoints(visual)
    local name = text:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    name:SetAlpha(0)
    name:SetJustifyH("LEFT") name:SetWordWrap(false)
    name:SetTextColor(1, 1, 1, 1) name:SetShadowColor(0, 0, 0, .9) name:SetShadowOffset(1, -1)
    local status = text:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetAlpha(0)
    status:SetPoint("CENTER", text, "CENTER", 0, 0)
    status:SetJustifyH("CENTER")
    status:SetTextColor(.85, .85, .85, 1) status:SetShadowColor(0, 0, 0, .9) status:SetShadowOffset(1, -1)
    -- Normal size profiles scale icons from the eight-player design space;
    -- Epic uses its own icon sizes directly. Resizing never reconfigures feeds.
    -- Battleground Targets Forever: icons (auras, objective, role) hang from
    -- the card itself, not the range-faded content: only the bar fades.
    local icons=Frame(visual, bar:GetFrameLevel()+6)
    icons:SetAllPoints(text)
    local roleIcon = Texture(icons, "OVERLAY", 7)
    roleIcon:SetTexture(ROLE_SHEET, "CLAMP", "CLAMP", "TRILINEAR")
    roleIcon:Hide()
    -- BTF: our side's spec icon takes the role icon's place when known.
    local specIcon = Texture(icons, "OVERLAY", 7)
    specIcon:SetTexCoord(.08, .92, .08, .92)
    specIcon:Hide()
    local feedbackShade=core.FeedbackMotion:CreateShade(content,visual,Art.MASK,bar:GetFrameLevel()+6)
    local haloHost = Frame(visual, bar:GetFrameLevel()+6+HOVER_LIFT)
    haloHost:SetAllPoints(visual) haloHost:SetIgnoreParentAlpha(true)
    local glow = Frame(visual, bar:GetFrameLevel()+7+HOVER_LIFT)
    glow:SetAllPoints(visual) glow:SetIgnoreParentAlpha(true)
    local halo = Halo(haloHost, Material.GLOW, .90, .88, .72, .60, 0)
    local rim = Halo(glow, Material.RIM, .96, .90, .74, .28, 1)
    rim:SetAllPoints(halo)
    local selection, selectionHalo, selectionRim = Art.CreateSelection(
        visual, bar:GetFrameLevel()+8, halo)
    local row = {frame=frame, positionHost=position, overlayHost=visual, content=content,
        shadow=shadow, bar=bar, healthHost=bar, healthGhost=ghost,
        ghostRight=ghostRight, ghostLeft=ghostLeft, absorbHost=absorb, absorbArtHost=glass,
        absorbFill=fill, absorbEdge=absorbEdge, absorbReveal=absorbReveal, absorbShape=absorbShape,
        name=name, status=status, roleIcon=roleIcon, specIcon=specIcon, textHost=text, iconHost=icons, highlight=highlight, hover=highlight,
        glowFrame=glow, approachHaloHost=haloHost, cardGlow=halo, cardRim=rim,
        selectionFrame=selection, selectionGlow=selectionHalo, selectionRim=selectionRim, feedbackShade=feedbackShade,
        selected=false, paintedCompositeAlpha=1}
    fontRows[row]=true
    row.material = Material:Apply(row)
    Motion:Prepare(row)
    frame:HookScript("OnEnter", function() if owner.active and position:IsVisible() then Motion:Hover(row, true) end end)
    frame:HookScript("OnLeave", function() if owner.active then Motion:Hover(row, false) end end)
    frame:HookScript("OnMouseDown", function()
        if owner.active and position:IsVisible() then
            Motion:Hover(row, true)
            Motion:Press(row, true)
        end
    end)
    frame:HookScript("OnMouseUp", function() if owner.active then Motion:Press(row, false) end end)
    frame:HookScript("OnHide", function() if owner.active then self:Stop(row) end end)
    owner.active=true
    return row
end

function Renderer:Create(frame,visualParent)
    local owner={active=false}
    local row = CreateRow(self, frame, visualParent, owner)

    return row
end

function Renderer:SizeButton(row,width,height)
    if row._buttonWidth==width and row._buttonHeight==height then return end
    row.frame:SetSize(width,height)
    row._buttonWidth,row._buttonHeight=width,height
end

local scaleWrites=setmetatable({}, {__mode="k"})
local function ScaleHost(value)
    assert(not issecretvalue(value) and (type(value)=="table" or type(value)=="userdata"),
        "BlitzFramesTwo Beta: raid icon geometry requires its owned native host")
    return value
end
local function ScaleRecipe(row,width,height)
    local factor,baseHeight=1,height
    local profile=row.sizeProfile
    assert(not issecretvalue(profile) and (profile==nil or type(profile)=="string"),
        "BlitzFramesTwo Beta: raid icon geometry requires its public size profile")
    if profile and profile~="eight" and profile~="epic" then
        local baselineWidth,baselineHeight=module.Layout:Size(false,"eight")
        ScaleNumber(baselineWidth) ScaleNumber(baselineHeight)
        factor=math.min(width/baselineWidth,height/baselineHeight)
        baseHeight=baselineHeight
    end
    return ScaleNumber(factor),baseHeight
end
local function ApplyIconScale(row,width,height,factor,baseHeight)
    local host=ScaleHost(row.iconHost)
    local model=ScaleNumber(row.iconScale,true)
    local success=row.iconScaleSuccess
    if success and success.host==host and success.factor==factor and model==factor
        and scaleWrites[row]==success.write then return true end
    local request,write={},{}
    row.iconScaleRequest=request
    row.iconScaleSuccess=nil
    -- This is active model data read by the helper, not a success marker.
    row.iconScale=factor
    local function Current()
        if row.iconScaleRequest~=request then return false end
        if ScaleHost(row.iconHost)~=host or ScaleNumber(row.iconScale,true)~=factor then return false end
        local current,currentBase=ScaleRecipe(row,width,height)
        return current==factor and currentBase==baseHeight
    end
    local complete = (function()
        host:SetScale(factor)
        if not Current() then return false end
        module.Objectives:ScaleLayout(row)
        return Current()
    end)()
    -- The opaque helper can also touch shared row geometry. A resumed older
    -- attempt makes completion uncertain even if its host was replaced.
    scaleWrites[row]=write
    if row.iconScaleRequest==request then
        row.iconScaleRequest=nil
        if complete then
            row.iconScaleSuccess={host=host,factor=factor,write=write}
        end
    end

    return complete
end

function Renderer:ResizeBody(row,width,height)
    ScaleNumber(width) ScaleNumber(height)
    -- A cancelled transient resize may have sized an unused secure button
    -- without touching its retained visual tree. Restore both independently.
    self:SizeButton(row,width,height)
    local factor,baseHeight=ScaleRecipe(row,width,height)
    if not ApplyIconScale(row,width,height,factor,baseHeight) then return end
    row.iconBaseHeight=baseHeight
    if row._bodyWidth==width and row._bodyHeight==height then return end
    row._bodyWidth,row._bodyHeight=nil,nil
    row.positionHost:SetSize(width, height) row.overlayHost:SetSize(width, height)
    row.appliedWidth, row.appliedHeight = width, height
    row._bodyWidth,row._bodyHeight=width,height
end

function Renderer:Layout(row, width, height)
    self:ResizeBody(row,width,height)
    -- During a held resize only the dedicated detail pass updates decoration.
    -- Live health/aura events continue to feed their existing native sinks.
    if row.resizeDetailsSuspended then return end
    if row._layoutWidth == width and row._layoutHeight == height
        and row._layoutIconScale==row.iconScale and row._layoutIconBaseHeight==row.iconBaseHeight then return end
    local operation,life={},row._raidText
    row._detailLayoutOperation=operation
    local function Current()
        return row._detailLayoutOperation==operation and row._raidText==life
    end
    row._layoutWidth, row._layoutHeight = nil, nil
    Material:Layout(row, width)
    Power:Layout(row)
    Prediction:Layout(row)
    Art.AnchorFeathers(row.ghostRight, row.ghostLeft, row.healthGhost:GetStatusBarTexture(), width)
    row.healthGhost:SetWidth(width)
    row.absorbHost:SetWidth(width)
    row.absorbHost:ClearAllPoints()
    row.absorbHost:SetPoint("TOPLEFT", row.bar:GetStatusBarTexture(), "TOPRIGHT", 0, 0)
    row.absorbHost:SetPoint("BOTTOMLEFT", row.bar:GetStatusBarTexture(), "BOTTOMRIGHT", 0, 0)
    row.absorbEdge:SetSize(height*.25, height)
    local pad = Material.PERIMETER_PADDING
    row.cardGlow:ClearAllPoints()
    row.cardGlow:SetPoint("TOPLEFT", row.overlayHost, "TOPLEFT", -pad, pad)
    row.cardGlow:SetPoint("BOTTOMRIGHT", row.overlayHost, "BOTTOMRIGHT", pad, -pad)
    row.shadow:SetAllPoints(row.cardGlow)
    local margin = Material.PERIMETER_SLICE
    row.cardGlow:SetTextureSliceMargins(margin, margin, margin, margin)
    row.cardRim:SetTextureSliceMargins(margin, margin, margin, margin)
    row.shadow:SetTextureSliceMargins(margin, margin, margin, margin)
    -- Battleground Targets Forever: names use the enemy targets' name size
    -- of the same venue, so both lists read alike (bounded by the bar).
    local venue=row.settingsVenue or module.Venues:Current()
    local ok,size=pcall(core.facade.Settings.Get,core.facade.Settings,"targets."..tostring(venue)..".enemy.nameTextSize")
    if ok and type(size)=="number" then
        row.nameSize = math.max(6, math.min(size, math.floor(height*.6)))
    else
        row.nameSize = math.max(8, math.min(12, math.floor(height*.25)))
    end
    LayoutRole(row)
    row.statusSize=math.max(10,math.min(14,math.floor(height*.275)))
    Font(row)
    if not Current() then return end
    StatusFont(row)
    if not Current() then return end
    self:ObjectiveName(row)
    if not Current() then return end
    -- Font completion owns only label readiness, never geometry or a full
    -- layout retry. Inactive preallocated rows acquire no font requests.
    row._layoutWidth,row._layoutHeight=width,height
    row._layoutIconScale,row._layoutIconBaseHeight=row.iconScale,row.iconBaseHeight
end

local function Status(row,text)
    local life=row._raidText
    assert(TextCurrent(row,life),"BlitzFramesTwo Beta: active raid text lifetime is required")
    if life.beginning then return false end
    life.statusSerial=life.statusSerial+1
    local operation=life.statusSerial
    life.statusOperation=operation
    if row.statusText~=text then
        if not DeliverText(row,life,row.status,text,"statusOperation",operation) then return false end
        row.statusText=text
    end
    ApplyStatusName(row)
    life.statusDelivered=true
    StatusFont(row)
    return TextCurrent(row,life) and life.statusOperation==operation
end

function Renderer:Identity(row, name, red, green, blue, connected)
    -- Restricted names remain direct native text passthrough values. Only
    -- the existing readable-name gate may choose a locale-specific face.
    local life=row._raidText
    assert(TextCurrent(row,life),"BlitzFramesTwo Beta: active raid text lifetime is required")
    if life.beginning then return false end
    life.identitySerial=life.identitySerial+1
    local operation=life.identitySerial
    life.identityOperation=operation
    row.identityName = name
    row.readableName = nil
    if not issecretvalue(name) and type(name)=="string" then row.readableName=name end
    if not DeliverText(row,life,row.name,name,"identityOperation",operation) then return false end
    life.nameDelivered=true
    Font(row)
    if not TextCurrent(row,life) or life.identityOperation~=operation then return false end
    self:ObjectiveName(row)
    if not TextCurrent(row,life) or life.identityOperation~=operation then return false end
    if not connected then red, green, blue = .45, .45, .45 end
    row.red, row.green, row.blue = red, green, blue
    row.bar:SetStatusBarColor(red, green, blue, 1)
    row.absorbFill:SetVertexColor(red, green, blue)
    local absorbAlpha = row.absorbEdge:GetAlpha()
    row.absorbEdge:SetVertexColor(red, green, blue)
    row.absorbEdge:SetAlpha(absorbAlpha)
    row.connected = connected
    Material:Colour(row)
    return Status(row,not connected and PLAYER_OFFLINE or row.dead and DEAD or "")
end

function Renderer:Role(row, assigned, mode)
    row.roleMode=mode
    row.roleAssigned=assigned
    LayoutRole(row)
    self:ObjectiveName(row)
    -- Spec icons only in the "spec" mode, on battleground raid frames (not
    -- the duel frame); the preview shows its sample's emulated spec.
    local spec
    if mode=="spec" then
        if row.sample then spec=row.sample.specIcon
        elseif module.Venues and module.Venues:Current()~="dueling" and module.Specs then
            spec=module.Specs:Icon(row.unit)
        end
    end
    if row.specIcon then
        if spec then
            row.specIcon:SetTexture(spec)
            row.specIcon:Show()
            row.roleIcon:Hide()
            return
        end
        row.specIcon:Hide()
    end
    if not ROLE_SCALE[mode] or (not (issecretvalue and issecretvalue(assigned)) and type(assigned)~="number") then
        row.roleIcon:Hide()
        return
    end
    row.roleIcon:SetSpriteSheetCell(1,1,16)
    row.roleIcon:SetSpriteSheetCell(RoleCell(assigned),1,16)
    row.roleIcon:Show()
end

function Renderer:Health(row, maximum, current, dead, snap)
    -- Text can have been explicitly retired after a surfaced sink failure.
    -- Its cancellation never starts a new font request from health events.
    local life=row._raidText
    local statusOperation=life and life.statusOperation
    local revived = row.dead and not dead
    if snap or (not dead and row.dead~=dead) then
        Native.NativeDeathDrainStop(row) row.healthGhost:Hide()
    elseif dead and not row.dead then Native.NativeDeathDrain(row) end
    row.dead = dead
    row.bar:SetMinMaxValues(0, maximum)
    row.bar:SetValue(current, (snap or dead or revived) and SNAP or EASE)
    if not dead then
        row.healthGhost:SetMinMaxValues(0, maximum) row.healthGhost:SetValue(current, SNAP)
    end
    -- The approved paper base is desaturated before class tinting, just as
    -- on enemy paper bars; its baked hue must not dilute the class colour.
    if not row.paperDesaturated then
        row.bar:SetStatusBarDesaturation(1)
        row.paperDesaturated=true
    end
    Material:Colour(row)
    if dead then
        self:Absorb(row, 1, 0, true)
        Prediction:Reset(row)
    end
    if TextCurrent(row,life) and not life.beginning
        and life.statusOperation==statusOperation then
        Status(row,row.connected==false and PLAYER_OFFLINE or dead and DEAD or "")
    end
end

function Renderer:Absorb(row, maximum, amount, snap)
    row.absorbHost:SetMinMaxValues(0, maximum)
    row.absorbHost:SetValue(amount, snap and SNAP or EASE)
    local alpha = amount
    if not (issecretvalue and issecretvalue(amount)) then alpha = amount>0 and 1 or 0 end
    row.absorbFill:SetAlpha(alpha) row.absorbEdge:SetAlpha(alpha)
end

function Renderer:Range(row, inRange, checked, opacity)
    if opacity==1 then
        row.content:SetAlpha(1)
        row.material.backdropHost:SetAlpha(1)
        return
    end
    local alpha = C_CurveUtil.EvaluateColorValueFromBoolean(inRange, 1, opacity)
    local backdropAlpha = C_CurveUtil.EvaluateColorValueFromBoolean(
        inRange, 1, Art.RangeBackdropOpacity(opacity))
    row.content:SetAlphaFromBoolean(checked, alpha, 1)
    row.material.backdropHost:SetAlphaFromBoolean(checked, backdropAlpha, 1)
end

function Renderer:Selection(row, selected)
    Motion:Selection(row, selected)
end

function Renderer:Show(row, animate, ordinal)
    row.positionHost:Show()
    -- Live, Test Mode and authored previews share the immediate reveal.
    -- Roster changes use their assigned positions directly.
    Motion:FinishEntrance(row)
end

function Renderer:Stop(row)
    RetireText(row)
    module.Auras:Detach(row)
    module.Objectives:Stop(row)
    Power:Reset(row)
    Prediction:Reset(row)
    Native.NativeDeathDrainStop(row) row.healthGhost:Hide()
    Motion:Stop(row) row.positionHost:Hide()
end

module.Renderer=Renderer