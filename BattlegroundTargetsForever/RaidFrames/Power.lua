local _, core = ...
local module = core.modules.raidframes
local Art, Material = core.modules.targets.BarArt, module.Material
local Power = {}
local HEIGHT_RATIO = .09
assert(type(issecretvalue)=="function" and type(CreateFrame)=="function"
    and type(Enum)=="table" and type(Enum.StatusBarInterpolation)=="table",
    "BlitzFramesTwo Beta: native raid power APIs are required")
local function NativeCode(value)
    return not issecretvalue(value) and type(value)=="number" and value==value
        and value>=0 and value<math.huge and value%1==0
end
local SNAP=Enum.StatusBarInterpolation.Immediate
assert(NativeCode(SNAP),"BlitzFramesTwo Beta: native raid immediate interpolation is required")
-- Match the battleground bars' resource colours (Effects/Power.lua).
local COLOURS = {
    MANA = {.31,.45,.85}, RAGE = {.78,.25,.25},
    ENERGY = {.90,.86,.36}, FOCUS = {.85,.55,.28},
    RUNIC_POWER = {.35,.65,.85}, LUNAR_POWER = {.30,.52,.90},
    MAELSTROM = {.20,.60,1}, INSANITY = {.55,.30,.80},
    FURY = {.79,.26,.99}, PAIN = {1,.61,0}, ESSENCE = {.20,.80,.80},
}

-- A paint that resumes after a newer paint can make that exact sink uncertain.
-- Keep newer state intact; only the next genuine update may repair it.
local paints=setmetatable({}, {__mode="k"})
local function Colour(row,colour)
    local host,background,unit,frame=row.powerHost,row.powerBackground,row.unit,row.frame
    local success=row.powerColourSuccess
    if success and success.colour==colour and success.host==host and success.background==background
        and success.paint==paints[host] and success.paint==paints[background] then return true end
    local request,paint={},{}
    row.powerColourRequest=request
    row.powerColourSuccess=nil
    local function Current()
        return row.powerShown and row.powerHost==host and row.powerBackground==background
            and row.unit==unit and row.frame==frame and row.powerColourRequest==request
    end
    local foregroundAttempted,backgroundAttempted,accepted=false,false,false
    do (function()
        local foreground=host.SetStatusBarColor
        foregroundAttempted=true
        foreground(host,colour[1],colour[2],colour[3],1)
        if not Current() then return end
        local backdrop=background.SetVertexColor
        backgroundAttempted=true
        backdrop(background,.06+colour[1]*.16,.06+colour[2]*.16,.06+colour[3]*.16,1)
        accepted=Current()
    end)() end
    if foregroundAttempted then paints[host]=paint end
    if backgroundAttempted then paints[background]=paint end
    if row.powerColourRequest==request then
        row.powerColourRequest=nil
        if accepted then
            row.powerColourSuccess={colour=colour,host=host,background=background,paint=paint}
        end
    end

    return accepted
end

local geometryWrites=setmetatable({}, {__mode="k"})
local function Dimension(value)
    assert(not issecretvalue(value) and (value==nil or type(value)=="number"
        and value==value and value>0 and value<math.huge),
        "BlitzFramesTwo Beta: power geometry requires public positive dimensions")
    return value
end
local function GeometryObject(value,optional)
    assert(not issecretvalue(value) and (optional and value==nil
        or type(value)=="table" or type(value)=="userdata"),
        "BlitzFramesTwo Beta: power geometry requires its owned native objects")
    return value
end
local function Geometry(row)
    local width,height=Dimension(row.appliedWidth),Dimension(row.appliedHeight)
    -- A newly constructed row has not received its first body dimensions yet.
    if width==nil or height==nil then return end
    local shown=row.powerShown
    assert(not issecretvalue(shown) and (shown==nil or type(shown)=="boolean"),
        "BlitzFramesTwo Beta: power geometry visibility must be public")
    local host=GeometryObject(row.powerHost,true)
    assert(not shown or host~=nil,"BlitzFramesTwo Beta: shown power requires its native host")
    local text,overlay=GeometryObject(row.textHost),GeometryObject(row.overlayHost)
    local content,right,left,texture
    if host then
        content,right,left,texture=GeometryObject(row.content),GeometryObject(row.powerRight),
            GeometryObject(row.powerLeft),GeometryObject(row.powerTexture)
    end
    return width,height,shown and height*HEIGHT_RATIO or 0,host,text,overlay,content,right,left,texture
end

function Power:Layout(row, checkReady)
    local width,height,inset,host,text,overlay,content,right,left,texture=Geometry(row)
    if width==nil then return end
    local success=row.powerLayoutSuccess
    if success and success.width==width and success.height==height and success.inset==inset
        and success.host==host and success.text==text and success.overlay==overlay
        and success.content==content and success.right==right and success.left==left and success.texture==texture
        and geometryWrites[text]==success.write and (not host or geometryWrites[host]==success.write
            and geometryWrites[right]==success.write and geometryWrites[left]==success.write) then
        if checkReady then return true end
        return
    end
    local request,write,touched={},{},{}
    row.powerLayoutRequest=request
    row.powerLayoutSuccess=nil
    local function Current()
        if row.powerLayoutRequest~=request then return false end
        local w,h,i,p,t,o,c,r,l,f=Geometry(row)
        return w==width and h==height and i==inset and p==host and t==text and o==overlay
            and c==content and r==right and l==left and f==texture
    end
    local function Apply(object,method,...)
        local setter=object[method]
        touched[object]=true
        setter(object,...)
        return Current()
    end
    local accepted=false
    do (function()
        -- Text ends above the nine-percent strip; native anchors move children.
        if not Apply(text,"ClearAllPoints") then return end
        if not Apply(text,"SetPoint","TOPLEFT",overlay,"TOPLEFT",0,0) then return end
        if not Apply(text,"SetPoint","BOTTOMRIGHT",overlay,"BOTTOMRIGHT",0,inset) then return end
        if host then
            if not Apply(host,"ClearAllPoints") then return end
            if not Apply(host,"SetPoint","BOTTOMLEFT",content,"BOTTOMLEFT",0,-1) then return end
            if not Apply(host,"SetSize",width,height*HEIGHT_RATIO+1) then return end
            -- The unchanged helper is one operation: partial helper writes are
            -- uncertain, never an atomic rollback or an automatic repair job.
            touched[right],touched[left]=true,true
            Art.AnchorFeathers(right,left,texture,width)
        end
        accepted=Current()
    end)() end
    for object in pairs(touched) do geometryWrites[object]=write end
    if row.powerLayoutRequest==request then
        row.powerLayoutRequest=nil
        if accepted then
            row.powerLayoutSuccess={width=width,height=height,inset=inset,host=host,text=text,overlay=overlay,
                content=content,right=right,left=left,texture=texture,write=write}
        end
    end

    if checkReady then return accepted end
end

local function Create(row)
    local receipt={}
    row._powerConstruction=receipt
    local parent,frame,unit,bar=row.content,row.frame,row.unit,row.bar
    local host,fill,shape,right,left,background
    local function Current()
        return row._powerConstruction==receipt and row.powerHost==nil
            and row.content==parent and row.frame==frame and row.unit==unit and row.bar==bar
    end
    local complete = (function()
    host = CreateFrame("StatusBar", nil, parent)
    host:EnableMouse(false)
    host:SetFrameLevel(row.bar:GetFrameLevel()+3)
    host:SetMinMaxValues(0, 1) host:SetValue(0, SNAP)
    host:SetStatusBarTexture(Material.PAPER_FILL)
    host:SetStatusBarDesaturation(1)
    fill = host:GetStatusBarTexture()
    fill:SetDrawLayer("ARTWORK", 0)
    Material.TrackFill(fill)
    fill:SetHorizTile(false) fill:SetVertTile(false)
    fill:SetDesaturated(true)
    fill:SetSnapToPixelGrid(false) fill:SetTexelSnappingBias(0)
    -- Anchor the silhouette to the full card, preserving its lower corners
    -- instead of rounding the top of the power strip as a separate bar.
    shape = Material.Mask(host, row.content)
    right, left = Material.Feathers(host)
    fill:AddMaskTexture(shape)
    fill:AddMaskTexture(right) fill:AddMaskTexture(left)
    background = Material.Texture(host, "BACKGROUND", -8)
    Material.TrackBackground(background)
    background:SetAllPoints(host)
    background:SetDesaturated(true)
    background:AddMaskTexture(shape)
    host:Hide()
        return Current()
    end)()
    if not complete then

        if host and row.powerHost~=host then host.Hide(host) end
        if row._powerConstruction==receipt then row._powerConstruction=nil end

        return false
    end
    row.powerHost,row.powerTexture,row.powerBackground=host,fill,background
    row.powerShape,row.powerRight,row.powerLeft=shape,right,left
    row._powerConstruction=nil
    return true
end

-- Cache only a completed native visibility write. A superseded call that
-- finishes on the same host invalidates the newer receipt, so a genuine next
-- observation repairs it once rather than showing the host on every update.
local visibilityWrites=setmetatable({}, {__mode="k"})
local function Visibility(row,shown)
    local host,owner,unit,frame=row.powerHost,row.powerUpdate,row.unit,row.frame
    local success=row.powerVisibilitySuccess
    if success and success.host==host and success.shown==shown
        and visibilityWrites[host]==success.write then return true end
    local request,write={},{}
    row.powerVisibilityRequest=request
    row.powerVisibilitySuccess=nil
    host.SetShown(host, shown)
    visibilityWrites[host]=write
    local accepted=row.powerUpdate==owner and row.powerHost==host
        and row.unit==unit and row.frame==frame and row.powerVisibilityRequest==request
    if row.powerVisibilityRequest==request then
        row.powerVisibilityRequest=nil
        if accepted then row.powerVisibilitySuccess={host=host,shown=shown,write=write} end
    end

    return accepted
end

-- Demand survives a genuine unavailable observation. Presentation and all old
-- writes are retired immediately; only another real caller may restore them.
local function Withdraw(self,row)
    local request,host,unit,frame={},row.powerHost,row.unit,row.frame
    row._powerConstruction=nil
    row.powerUpdate=request
    row.powerColourRequest=nil
    row.powerShown,row.powerColourSuccess=false,nil
    local function Current()
        return row.powerUpdate==request and row.powerHost==host
            and row.unit==unit and row.frame==frame
    end
    self:Layout(row)
    if not Current()then return end
    if host then
        if not Visibility(row,false)or not Current()then return end
        host:SetMinMaxValues(0, 1)
        if not Current()then return end
        host:SetValue(0, SNAP)
    end
    if Current()then row.powerUpdate=nil end
end

function Power:Reset(row)
    row.powerWanted=false
    Withdraw(self,row)
end

function Power:Configure(row, wanted)
    if not wanted then self:Reset(row) return end
    row.powerWanted=true
    if not row.powerHost then Create(row) end
    -- A newly created strip remains hidden until its first real type/value
    -- observation. Existing readable presentation stays during role refreshes.
end

function Power:Update(row, maximum, current, token, snap)
    if not row.powerWanted then return end
    if issecretvalue(token)or token==nil then Withdraw(self,row) return end
    local colour=type(token)=="string"and COLOURS[token]
    if not colour then
        Withdraw(self,row)
        error("BlitzFramesTwoForeverBeta: unsupported public raid power token",0)
    end
    assert(row.powerHost,"BlitzFramesTwoForeverBeta: configured raid power host is required")
    local request,host,unit,frame={},row.powerHost,row.unit,row.frame
    row.powerUpdate=request
    local function Current()
        return row.powerWanted and row.powerUpdate==request and row.powerHost==host
            and row.unit==unit and row.frame==frame
    end
    row.powerShown=true
    -- The cached geometry owner checks its exact completed write receipts.
    -- A shown intent is not proof of successful or still-current anchoring.
    if not self:Layout(row,true)or not Current()or not Colour(row,colour)or not Current()then return end
    host:SetMinMaxValues(0, maximum)
    if not Current()then return end
    -- No arithmetic or percentage reads: restricted values stay native.
    host:SetValue(current, SNAP)
    if not Current()then return end
    if not Visibility(row,true)then return end
    if Current()then row.powerUpdate=nil end
end

module.Power=Power