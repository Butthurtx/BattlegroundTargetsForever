local _, core = ...
local module = core.modules.raidframes
local Settings = core.facade.Settings
local Positioning = { bindings={}, restores={} }
module.Positioning = Positioning
local PREFIX = "raidframes.common."
local function Desired(key) return module.Venues:Desired(PREFIX .. key) end
local function Position(desired) return module.Layout:Position(desired) end
local function Number(value)
    assert(not issecretvalue(value) and type(value)=="number" and value==value
        and value~=math.huge and value~=-math.huge,
        "BlitzFramesTwo Beta: raid placement requires public finite geometry")
    return value
end
local function Visible(frame)
    local value=frame:IsVisible()
    assert(not issecretvalue(value) and type(value)=="boolean",
        "BlitzFramesTwo Beta: raid placement visibility must be public")
    return value
end
local function Screen()
    local scale,width,height=Number(UIParent:GetEffectiveScale()),Number(UIParent:GetWidth()),Number(UIParent:GetHeight())
    assert(scale>0 and width>0 and height>0,"BlitzFramesTwo Beta: raid placement screen is not ready")
    return scale,width,height
end
local function Rounded(value) return math.floor(value+.5) end
local function Publish(binding,x,y)
    if binding.x==x and binding.y==y then return end
    binding.x,binding.y=x,y
    if binding.onPositionChanged then binding.onPositionChanged(x,y) end
end
local function Anchor(binding,x,y)
    binding.root:ClearAllPoints()
    binding.root:SetPoint("TOPLEFT",UIParent,"CENTER",x,y)
    Publish(binding,x,y)
end
local function Current(drag)
    local binding,row=drag.binding,drag.row
    local scale,width,height=Screen()
    local x,y=Position(true)
    local session=core.environmentSession
    return Settings:IsInputGuardCurrent(drag.inputGuard)
        and Desired("enabled") and binding.active and binding.rows==drag.rows
        and drag.profile==Settings:GetActiveProfile() and drag.venue==module.Venues:Current()
        and drag.sizeProfile==module.Layout:SizeProfile() and drag.mode==module.Layout:Mode(true)
        and drag.scale==scale and drag.width==width and drag.height==height
        and session==drag.session and session.domainID==drag.domainID and session.sessionEpoch==drag.epoch
        and not issecretvalue(row.unit) and not issecretvalue(row.auraOwner)
        and row.unit==drag.unit and row.auraOwner==drag.owner and row.displayIndex==drag.displayIndex
        and drag.savedX==x and drag.savedY==y
        and Visible(binding.root) and Visible(drag.host)
end
local function NativePosition(binding)
    local scale=Number(binding.root:GetEffectiveScale())/Number(UIParent:GetEffectiveScale())
    local left,top=Number(binding.root:GetLeft()),Number(binding.root:GetTop())
    local centerX,centerY=UIParent:GetCenter()
    return left*scale-Number(centerX),top*scale-Number(centerY)
end

function Positioning:UpdateInput()
    if not self.events then return end
    local watchSamples=false
    for _,binding in ipairs(self.bindings) do
        if binding.plain then
            watchSamples=watchSamples or binding.active
            local enabled=binding.active and Visible(binding.root) and not InCombatLockdown()
            for _,row in ipairs(binding.rows) do
                row.frame:EnableMouse(enabled)
                row.frame:SetMouseMotionEnabled(enabled)
                row.frame:SetMouseClickEnabled(enabled)
            end
        end
    end
    self.events:UnregisterAllEvents()
    if watchSamples or self.drag then self.events:RegisterEvent("PLAYER_REGEN_DISABLED") end
    if next(self.restores) then self.events:RegisterEvent("PLAYER_REGEN_ENABLED") end
    if self.drag then
        for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_LEAVING_WORLD","ZONE_CHANGED_NEW_AREA",
            "UI_SCALE_CHANGED","DISPLAY_SIZE_CHANGED","GROUP_ROSTER_UPDATE"}) do self.events:RegisterEvent(event) end
    end
end

function Positioning:Restore(binding)
    if InCombatLockdown() then
        -- Native movement must already be stopped. Protected anchor restoration
        -- waits for its real unlock event; settings are never written here.
        self.restores[binding]=true
    else
        self.restores[binding]=nil
        Anchor(binding,Position())
    end
end

function Positioning:Stop(save)
    local drag=self.drag
    if not drag then return end
    -- Retire before native cleanup/callbacks. A callback cannot start a second
    -- gesture while this final read/restore/transaction is in flight.
    self.drag=nil
    self.finishing=drag

    do (function() drag.binding.projection:SetScript("OnSizeChanged",nil) end)() end
    do (function() drag.binding.projection:Hide() end)() end
    -- Retire the screen-family connection before native Stop/reanchoring.
    do (function() drag.binding.projection:ClearAllPoints() end)() end
    do (function() drag.binding.root:StopMovingOrSizing() end)() end
    do
local finished,failure=pcall(function()
            if save and not InCombatLockdown() and Current(drag) then
                -- Endpoint truth comes from the actual native mover, never
                -- from the legend/projection callback's cached coordinates.
                local x,y=NativePosition(drag.binding)
                x=math.max(-2000,math.min(2000,Rounded(x)))
                y=math.max(-1200,math.min(1200,Rounded(y)))
                Anchor(drag.binding,x,y)
                if Current(drag) and (x~=drag.savedX or y~=drag.savedY) then
                    self.pending=true
                    local accepted,reason=module.Layout:WritePosition(x,y,drag.sizeProfile,drag.mode,drag.inputGuard)
                    if not accepted then
                        assert(reason=="input_changed","BlitzFramesTwo Beta: raid placement commit must report its outcome")
                        self.pending=nil
                        self:Restore(drag.binding)
                    end
                elseif not Current(drag) then self:Restore(drag.binding) end
            else self:Restore(drag.binding) end
        end)
    self.finishing=nil
    do (function() self:UpdateInput() end)() end
    if not finished then geterrorhandler()(failure) end
end

end

local function Invoke(self,fn,ownedDrag)
    fn()

end

function Positioning:Start(binding,host,row)
    if not binding.plain and not module.Layout.liveReady then return end
    if module.Layout:SizeProfile()==nil then return end
    local x,y=Position()
    local desiredX,desiredY=Position(true)
    if self.drag or self.finishing or self.pending or next(self.restores) or not binding.active or not Desired("enabled")
        or x~=desiredX or y~=desiredY or InCombatLockdown() or not IsControlKeyDown()
        or not Visible(host) or not Visible(binding.root) then return end
    local profile=Settings:GetActiveProfile()
    local inputGuard=Settings:CaptureInputGuard("raidframes",profile)
    if not inputGuard then return end -- A queued input/profile is not a new target.
    local scale,width,height=Screen()
    local session=assert(core.environmentSession,"BlitzFramesTwo Beta: raid placement session is required")
    assert(not issecretvalue(row.unit) and not issecretvalue(row.auraOwner),
        "BlitzFramesTwo Beta: raid drag owner metadata must be public")
    local drag={binding=binding,host=host,row=row,rows=binding.rows,profile=profile,
        venue=module.Venues:Current(),sizeProfile=module.Layout:SizeProfile(),mode=module.Layout:Mode(),
        savedX=x,savedY=y,scale=scale,width=width,height=height,inputGuard=inputGuard,
        session=session,domainID=session.domainID,epoch=session.sessionEpoch,
        unit=row.unit,owner=row.auraOwner,displayIndex=row.displayIndex}
    drag.rootWidth,drag.rootHeight=Number(binding.root:GetWidth()),Number(binding.root:GetHeight())
    for _,held in ipairs(binding.rows) do module.Motion:FinishEntrance(held) end
    if not Current(drag) then return end
    self.drag=drag
    -- Native setup can synchronously cancel or replace its owner. Every
    -- following mutation belongs to this exact gesture and current context.
    local function OwnsSetup()
        if self.drag~=drag then return false end
        if not Current(drag) then
            if self.drag==drag then self:Stop(false) end
            return false
        end
        return self.drag==drag
    end
    Invoke(self,function()
        if not OwnsSetup() then return end
        self:UpdateInput()
        if not OwnsSetup() then return end
        binding.root:StartMoving()
        if not OwnsSetup() then return end
        local projection=binding.projection
        projection:SetScale(scale)
        if not OwnsSetup() then return end
        drag.projectionScale=Number(projection:GetEffectiveScale())
        assert(drag.projectionScale>0,"BlitzFramesTwo Beta: screen projection scale is required")
        -- This unparented helper shares the native mover screen anchor family.
        -- Actual size events only notify; coordinates come from the real mover.
        drag.extentX=width+Number(binding.root:GetWidth())*Number(binding.root:GetEffectiveScale())/scale+4096
        drag.extentY=height+Number(binding.root:GetHeight())*Number(binding.root:GetEffectiveScale())/scale+4096
        if not OwnsSetup() then return end
        projection:ClearAllPoints()
        if not OwnsSetup() then return end
        projection:SetPoint("BOTTOMLEFT",nil,"BOTTOMLEFT",-drag.extentX,-drag.extentY)
        if not OwnsSetup() then return end
        projection:SetPoint("TOPRIGHT",binding.root,"TOPLEFT",0,0)
        if not OwnsSetup() then return end
        projection:Show()
        if not OwnsSetup() then return end
        projection:SetScript("OnSizeChanged",function()
            if self.drag~=drag then return end
            Invoke(self,function()
                if not OwnsSetup() then return end
                local projectionScale=Number(projection:GetEffectiveScale())
                if not OwnsSetup() then return end
                if projectionScale~=drag.projectionScale then self:Stop(false) return end
                local px,py=NativePosition(binding)
                if not OwnsSetup() then return end
                Publish(binding,Rounded(px),Rounded(py))
                if self.drag==drag and not Current(drag) then self:Stop(false) end
            end,drag)
        end)
        OwnsSetup()
    end,drag)
end

function Positioning:Bind(root,rows,plain,mirror)
    if not self.events then
        self.events=CreateFrame("Frame")
        self.events:SetScript("OnEvent",function(_,event)
            do (function()
                if event=="PLAYER_REGEN_ENABLED" then
                    -- One real unlock settles only the anchors owed by prior
                    -- cancellations. Retire each debt before its native call.
                    for binding in pairs(self.restores) do
                        self.restores[binding]=nil
                        Anchor(binding,Position())
                    end
                else self:Stop(false) end
            end)() end
            -- Completed anchor work updates the input presentation directly.
            self.UpdateInput(self)

        end)
    end
    assert(type(root.StartMoving)=="function" and type(root.StopMovingOrSizing)=="function"
        and type(root.SetMovable)=="function" and type(root.SetDontSavePosition)=="function",
        "BlitzFramesTwo Beta: native raid movement APIs are required")
    root:SetMovable(true)
    root:SetDontSavePosition(true)
    if mirror then
        -- Art remains in its independent UIParent-owned tree. Native anchoring
        -- follows the secure root; no protected point is touched during motion.
        mirror:ClearAllPoints()
        mirror:SetPoint("TOPLEFT",root,"TOPLEFT",0,0)
    end
    local projection=CreateFrame("Frame",nil,nil)
    projection:EnableMouse(false) projection:Hide()
    local binding={root=root,rows={},registered={},plain=plain,mirror=mirror,projection=projection,active=false}
    self.bindings[#self.bindings+1]=binding
    root:HookScript("OnHide",function()
        Invoke(self,function()
            if self.drag and self.drag.binding==binding then self:Stop(false) end
            self:UpdateInput()
        end)
    end)
    root:HookScript("OnShow",function() Invoke(self,function() self:UpdateInput() end) end)
    root:HookScript("OnSizeChanged",function(_,width,height)
        if self.drag and self.drag.binding==binding then
            Invoke(self,function()
                local drag=self.drag
                if Number(width)~=drag.rootWidth or Number(height)~=drag.rootHeight then self:Stop(false) end
            end)
        end
    end)
    self:SetRows(binding,rows)
    return binding
end

function Positioning:SetRows(binding,rows)
    if binding.rows==rows then return end
    if self.drag and self.drag.binding==binding then self:Stop(false) end
    if binding.plain then
        for _,row in ipairs(binding.rows) do
            row.frame:EnableMouse(false) row.frame:SetMouseMotionEnabled(false) row.frame:SetMouseClickEnabled(false)
        end
    end
    binding.rows=rows
    for _,row in ipairs(rows) do
        if not binding.registered[row] then
            binding.registered[row]=true
            local frame=row.frame
            frame:RegisterForDrag("LeftButton")
            frame:HookScript("OnDragStart",function() self:Start(binding,frame,row) end)
            if binding.plain then
                frame:HookScript("OnMouseDown",function(_,button)
                    if button=="LeftButton" and Visible(row.positionHost) then self:Start(binding,frame,row) end
                end)
            end
            local function Stop(save)
                if self.drag and self.drag.host==frame then self:Stop(save) end
            end
            frame:HookScript("OnDragStop",function() Stop(true) end)
            frame:HookScript("OnMouseUp",function(_,button) if button=="LeftButton" then Stop(true) end end)
            frame:HookScript("OnHide",function() Stop(false) end)
            frame:HookScript("OnAttributeChanged",function(_,name)
                if self.drag and self.drag.host==frame and (name=="unit" or name=="blitz-display-index") then
                    Invoke(self,function() if not Current(self.drag) then self:Stop(false) end end)
                end
            end)
        end
    end
    self:UpdateInput()
end

function Positioning:Place(binding,x,y)
    if self.drag and self.drag.binding==binding then self:Stop(false) end
    self.restores[binding]=nil
    Anchor(binding,x,y)
end

function Positioning:SetActive(binding,active)
    if not active and self.drag and self.drag.binding==binding then self:Stop(false) end
    binding.active=active
    self:UpdateInput()
end

-- Runtime owns these public occupant fields. Its exact publication sites
-- invalidate a held host immediately, including same-token replacements.
function Positioning:CheckOwner(row)
    if self.drag and self.drag.row==row then
        Invoke(self,function() if not Current(self.drag) then self:Stop(false) end end)
    end
end

local previousSettings=core.OnSettingsChanged
function core.OnSettingsChanged(generation,sections)
    if not sections or sections["raidframes.common"] or sections["raidframes.epic.common"] then
        Positioning:Stop(false)
        Positioning.pending=nil
    end
    if previousSettings then previousSettings(generation,sections) end
end
local previousSession=core.OnEnvironmentSessionCommitted
function core.OnEnvironmentSessionCommitted(value)
    Invoke(Positioning,function()
        if Positioning.drag and not Current(Positioning.drag) then Positioning:Stop(false) end
    end)
    if previousSession then previousSession(value) end
end