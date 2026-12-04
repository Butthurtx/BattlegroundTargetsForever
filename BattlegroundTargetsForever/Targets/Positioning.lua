local _, core = ...
local targets = core.modules.targets
local Settings = core.facade.Settings
local Positioning = { restores={} }
targets.Positioning = Positioning
local POINT = {
    TOPLEFT={0,1},TOP={.5,1},TOPRIGHT={1,1},LEFT={0,.5},CENTER={.5,.5},RIGHT={1,.5},
    BOTTOMLEFT={0,0},BOTTOM={.5,0},BOTTOMRIGHT={1,0},
}
-- The rescue renderer and native inverse use this same owned nine-point map.
Positioning.anchors=POINT
local function Number(value)
    assert(not issecretvalue(value) and type(value)=="number" and value==value
        and value~=math.huge and value~=-math.huge,
        "BlitzFramesTwo Beta: Targets movement requires public finite geometry")
    return value
end
local function Visible(frame)
    local value=frame:IsVisible()
    assert(not issecretvalue(value) and type(value)=="boolean",
        "BlitzFramesTwo Beta: Targets movement visibility must be public")
    return value
end
local function Point(value)
    assert(not issecretvalue(value) and type(value)=="string" and POINT[value],
        "BlitzFramesTwo Beta: Targets movement requires one of the nine placement anchors")
    return POINT[value]
end
local function Placement(value)
    Point(value.point) Point(value.relativePoint)
    Number(value.x) Number(value.y)
    return {point=value.point,relativePoint=value.relativePoint,x=value.x,y=value.y}
end
local function Same(a,b)
    return a.point==b.point and a.relativePoint==b.relativePoint and a.x==b.x and a.y==b.y
end
local function Screen()
    local scale,width,height=Number(UIParent:GetEffectiveScale()),Number(UIParent:GetWidth()),Number(UIParent:GetHeight())
    assert(scale>0 and width>0 and height>0,"BlitzFramesTwo Beta: Targets movement screen is not ready")
    return scale,width,height
end
local function Owned(binding)
    return binding.pool.positionBindings and binding.pool.positionBindings[binding.role]==binding
end
local function Anchor(binding,base,current)
    if not Owned(binding) or current and not current() then return false end
    local geometry=binding.geometry
    local point=Point(base.point)
    binding.root:ClearAllPoints()
    if not Owned(binding) or binding.geometry~=geometry or current and not current() then return false end
    binding.root:SetPoint(base.point,UIParent,base.relativePoint,
        base.x-geometry.extraWidth*(1-point[1]),base.y)
    return Owned(binding) and binding.geometry==geometry and (current==nil or current())
end
local function NativePosition(binding,base)
    local root=binding.root
    local ratio=Number(root:GetEffectiveScale())/Number(UIParent:GetEffectiveScale())
    assert(ratio>0,"BlitzFramesTwo Beta: Targets movement scale is not ready")
    local left,top=Number(root:GetLeft())*ratio,Number(root:GetTop())*ratio
    local on,at=Point(base.point),Point(base.relativePoint)
    local width,height=Number(root:GetWidth())*ratio,Number(root:GetHeight())*ratio
    local uiLeft,uiBottom=Number(UIParent:GetLeft()),Number(UIParent:GetBottom())
    local uiWidth,uiHeight=Number(UIParent:GetWidth()),Number(UIParent:GetHeight())
    return left+on[1]*width-(uiLeft+at[1]*uiWidth)+binding.geometry.extraWidth*(1-on[1]),
        top-(1-on[2])*height-(uiBottom+at[2]*uiHeight)
end
local function HostCurrent(drag)
    if drag.hostKind=="secure" then return drag.entry.secureRoot==drag.host end
    if drag.hostKind=="card" then return drag.entry.cardHoverGate==drag.host end
    if drag.role=="enemy" then return drag.pool.enemyWaiting==drag.host end
    return drag.pool.friendlyWaiting==drag.host
end
local function Identity(drag)
    local binding,pool,entry=drag.binding,drag.pool,drag.entry
    if drag.cancelled or not drag.ready or binding.pool~=pool or not Owned(binding)
        or pool.retired or entry.pool~=pool or entry.role~=drag.role or binding.role~=drag.role
        or binding.revision~=drag.revision or binding.geometry~=drag.geometry
        or entry.positionOwnerRevision~=drag.entryRevision or not HostCurrent(drag)
        or pool.providerHandle~=drag.handle or pool.domainID~=drag.poolDomain or pool.venue~=drag.venue
        or pool.authored~=drag.authored then return false end
    if drag.authored then
        if entry.authoredScene~=drag.scene or entry.authoredRow~=drag.authoredRow then return false end
    elseif targets.Bars:EntityFor(entry)~=drag.entity then return false end
    local session=core.environmentSession
    return session==drag.session and (session==nil or session.domainID==drag.domainID and session.sessionEpoch==drag.epoch)
end
local function Context(drag)
    return Identity(drag) and Settings:IsInputGuardCurrent(drag.inputGuard)
        and Settings:GetActiveProfile()==drag.profile and not Settings:Get(drag.lockPath)
        and Same(Settings:Get(drag.path),drag.saved)
end
local function Current(drag)
    if not Context(drag) then return false end
    local scale,width,height=Screen()
    return scale==drag.scale and width==drag.screenWidth and height==drag.screenHeight
        and Visible(drag.binding.root) and Visible(drag.host)
end
function Positioning:UpdateEvents()
    local plan={}
    self.eventPlan=plan
    self.events:UnregisterAllEvents()
    if self.eventPlan~=plan then return end
    local active,finishing=self.drag,self.finishing
    local function CurrentPlan()
        return self.eventPlan==plan and self.drag==active and self.finishing==finishing
    end
    if active or finishing then
        for _,event in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_ENTERING_WORLD","PLAYER_LEAVING_WORLD",
            "ZONE_CHANGED_NEW_AREA","UI_SCALE_CHANGED","DISPLAY_SIZE_CHANGED"}) do
            self.events:RegisterEvent(event)
            if not CurrentPlan() then return end
        end
    end
    if next(self.restores) then
        self.events:RegisterEvent("PLAYER_REGEN_ENABLED")
        if not CurrentPlan() then return end
    end
end
function Positioning:Restore(binding,debt)
    if not Owned(binding) or not binding.geometry then self.restores[binding]=nil return end
    if debt==nil then debt=self.restores[binding] end
    local geometry=binding.geometry
    local invalid=binding.invalid
    if debt and debt.geometry==geometry then invalid=debt.invalid end
    binding.invalid=true
    if InCombatLockdown() and not binding.pool.authored then
        self.restores[binding]={geometry=geometry,invalid=invalid}
        return
    end
    self.restores[binding]=nil
    if Anchor(binding,geometry.base) and Owned(binding) and binding.geometry==geometry then binding.invalid=invalid end
end
function Positioning:Stop(save)
    local drag=self.drag
    if not drag then return end
    self.drag=nil
    self.finishing=drag
    local binding=drag.binding

    if drag.nativeRequested then do (function()binding.root:StopMovingOrSizing()end)() end end
    do
do (function()
            if save and not InCombatLockdown() and Current(drag) then
                local x,y=NativePosition(binding,drag.base)
                if not Current(drag) then self:Restore(binding) return end
                -- Rescue does not itself constitute movement. Compare with
                -- the observed native starting position, not the offscreen save.
                if x==drag.startX and y==drag.startY then self:Restore(binding) return end
                x,y=math.max(-8192,math.min(8192,x)),math.max(-8192,math.min(8192,y))
                local destination={point=drag.base.point,relativePoint=drag.base.relativePoint,x=x,y=y}
                local tx,reason=Settings:Begin("targets","Ctrl-drag placement",drag.inputGuard)
                if not tx then
                    assert(reason=="input_changed","BlitzFramesTwo Beta: Targets movement requires an owned transaction")
                    self:Restore(binding) return
                end
                tx:Set(drag.path,destination)
                if not Current(drag) then self:Restore(binding) return end
                Anchor(binding,destination,function()return Current(drag)end)
                if not Current(drag) then binding.pending=nil self:Restore(binding) return end
                local accepted,why=tx:Commit()
                if not accepted then
                    assert(why=="input_changed","BlitzFramesTwo Beta: Targets movement commit must report its outcome")
                    binding.pending=nil self:Restore(binding)
                elseif Identity(drag) and Settings:GetActiveProfile()==drag.profile then
                    -- Only an explicitly accepted command owns this passive
                    -- expectation. Token consumption is not acknowledgement.
                    binding.pending={path=drag.path,profile=drag.profile,destination=destination,
                        handle=drag.handle,poolDomain=drag.poolDomain,venue=drag.venue}
                end
            else self:Restore(binding) end
        end)() end
end
    self.finishing=nil
    do (function()self:UpdateEvents()end)() end

end
local function Invoke(self,drag,fn)
    fn()

end
local function Matches(drag,pool,role)
    return drag and (pool==nil or drag.pool==pool) and (role==nil or drag.role==role)
end
function Positioning:Cancel(pool,role)
    local capture=self.capture
    if Matches(capture,pool,role) then
        capture.cancelled=true
        if self.capture==capture then self.capture=nil end
    end
    local finishing=self.finishing
    if Matches(finishing,pool,role) then finishing.cancelled=true end
    local drag=self.drag
    if Matches(drag,pool,role) then drag.cancelled=true self:Stop(false) end
end
function Positioning:Changing(entry)
    self:Cancel(entry.pool,entry.role)
    assert(not issecretvalue(entry.positionOwnerRevision) and type(entry.positionOwnerRevision)=="number"
        and entry.positionOwnerRevision>=0 and entry.positionOwnerRevision==math.floor(entry.positionOwnerRevision),
        "BlitzFramesTwo Beta: Targets actor ownership receipt is required")
    entry.positionOwnerRevision=entry.positionOwnerRevision+1
end
function Positioning:HostHidden(pool,host)
    for _,key in ipairs({"capture","finishing","drag"}) do
        local owned=self[key]
        if owned and owned.pool==pool and owned.host==host then self:Cancel(pool,owned.role) return end
    end
end
function Positioning:RetirePool(pool)

    local function Attempt(fn)
        fn()

    end
    Attempt(function()self:Cancel(pool)end)
    if pool.positionBindings then
        for _,binding in pairs(pool.positionBindings) do
            if binding.pending then
                binding.pending=nil
                -- A held destination is not the cached canonical role base.
                -- Retirement must not let a later identical cell cache keep it.
                binding.invalid=true
                Attempt(function()self:Restore(binding)end)
            end
        end
    end
    if self.events then Attempt(function()self:UpdateEvents()end) end

end
function Positioning:Bind(pool,role)
    pool.positionBindings=pool.positionBindings or {}
    if pool.positionBindings[role] then return pool.positionBindings[role] end
    assert(not self.constructing,"BlitzFramesTwo Beta: reentrant Targets movement construction")
    self.constructing=true
    local root,events
    local result = (function()
        if not self.events then
            events=CreateFrame("Frame")
        events:SetScript("OnEvent",function(_,event)

            local function Attempt(fn)
                fn()

            end
            if event=="PLAYER_REGEN_ENABLED" then
                -- Retire a finite snapshot before native calls. Each sibling
                -- still gets cleanup after an individual native refusal.
                local debts={}
                for binding,debt in pairs(self.restores) do
                    debts[#debts+1]={binding=binding,receipt=debt}
                    self.restores[binding]=nil
                end
                for _,debt in ipairs(debts) do Attempt(function()self:Restore(debt.binding,debt.receipt)end) end
            else Attempt(function()self:Cancel()end) end
            Attempt(function()self:UpdateEvents()end)

        end)
        end
        root=CreateFrame("Frame",nil,UIParent)
        assert(type(root.StartMoving)=="function" and type(root.StopMovingOrSizing)=="function"
            and type(root.SetMovable)=="function" and type(root.SetDontSavePosition)=="function",
            "BlitzFramesTwo Beta: native Targets movement APIs are required")
        root:EnableMouse(false) root:SetMovable(true) root:SetDontSavePosition(true)
        return {pool=pool,role=role,root=root,revision=0}
    end)()
    self.constructing=nil

    if events then self.events=events end
    pool.positionBindings[role]=result
    return result
end
function Positioning:Configure(pool,role,base,width,height,extraWidth,path,view)
    assert(not pool.previewCanvas,"BlitzFramesTwo Beta: embedded Targets do not own native placement")
    assert((view.venue=="battleground" or view.venue=="epicBattleground" or view.venue=="dueling")
        and (role=="enemy" or role=="friendly") and path=="targets."..view.venue.."."..role..".placement",
        "BlitzFramesTwo Beta: Targets geometry requires its canonical role/venue placement")
    local session=core.environmentSession
    local scope={profile=Settings:GetActiveProfile(),generation=core.settingsSnapshotGeneration,
        session=session,domainID=session and session.domainID,epoch=session and session.sessionEpoch,
        handle=pool.providerHandle,poolDomain=pool.domainID,venue=pool.venue}
    local function ScopeCurrent()
        local current=core.environmentSession
        return not pool.retired and Settings:GetActiveProfile()==scope.profile
            and core.settingsSnapshotGeneration==scope.generation and current==scope.session
            and (current==nil or current.domainID==scope.domainID and current.sessionEpoch==scope.epoch)
            and pool.providerHandle==scope.handle and pool.domainID==scope.poolDomain and pool.venue==scope.venue
    end
    base=Placement(base)
    width,height,extraWidth=Number(width),Number(height),Number(extraWidth)
    assert(width>0 and height>0 and extraWidth>=0,"BlitzFramesTwo Beta: Targets body geometry is not ready")
    local binding=self:Bind(pool,role)
    if not ScopeCurrent() then return nil,"superseded" end
    local pending=binding.pending
    if pending then
        local values=view.values
        -- Desired is the existing owned Core-UI command view. It distinguishes
        -- an accepted queued endpoint from an old committed/view snapshot.
        local desired=core.CopyDesiredSetting(pending.path)
        if binding.pending~=pending or not ScopeCurrent() then return nil,"superseded" end
        local committed=Settings:Get(pending.path)
        if binding.pending~=pending or not ScopeCurrent() then return nil,"superseded" end
        local expected=pending
        if pending.profile~=Settings:GetActiveProfile() or pending.handle~=pool.providerHandle
            or pending.poolDomain~=pool.domainID or pending.venue~=pool.venue
            or not Same(desired,pending.destination) then
            binding.pending=nil expected=nil
        elseif Same(committed,pending.destination)
            and values[pending.path..".point"]==pending.destination.point
            and values[pending.path..".relativePoint"]==pending.destination.relativePoint
            and values[pending.path..".x"]==pending.destination.x
            and values[pending.path..".y"]==pending.destination.y then
            binding.pending=nil expected=nil
        else base=Placement(pending.destination) end
        if binding.pending~=expected then return nil,"superseded" end
    end
    if not ScopeCurrent() then return nil,"superseded" end
    local geometry=binding.geometry
    if geometry and Same(geometry.base,base) and geometry.width==width and geometry.height==height
        and geometry.extraWidth==extraWidth and geometry.path==path and not binding.invalid then return binding end
    local revision=binding.revision
    self:Cancel(pool,role)
    if not ScopeCurrent() or binding.geometry~=geometry or binding.revision~=revision then return nil,"superseded" end
    binding.revision=binding.revision+1
    binding.invalid=true
    local nextGeometry={base=base,width=width,height=height,extraWidth=extraWidth,path=path}
    binding.geometry=nextGeometry
    binding.root:SetSize(width,height)
    if not ScopeCurrent() or not Owned(binding) or binding.geometry~=nextGeometry then return nil,"superseded" end
    Anchor(binding,base,function()return ScopeCurrent() and binding.geometry==nextGeometry end)
    if not ScopeCurrent() or not Owned(binding) or binding.geometry~=nextGeometry then return nil,"superseded" end
    binding.invalid=nil
    return binding
end
function Positioning:Start(entry,host)
    local pool=entry and entry.pool
    assert(type(IsControlKeyDown)=="function","BlitzFramesTwo Beta: native Targets drag modifier is required")
    if not pool or host==nil or pool.retired or pool.previewCanvas or self.drag or self.finishing or self.constructing or next(self.restores) then return end
    local role=entry.role
    local binding=pool.positionBindings and pool.positionBindings[role]
    if not binding or not binding.geometry or binding.invalid or binding.pending then return end
    local hostKind
    if host==entry.secureRoot then hostKind="secure"
    elseif host==entry.cardHoverGate then hostKind="card"
    elseif role=="enemy" and host==pool.enemyWaiting or role=="friendly" and host==pool.friendlyWaiting then hostKind="waiting"
    else return end
    local path=binding.geometry.path
    assert(type(path)=="string" and path=="targets."..pool.venue.."."..role..".placement",
        "BlitzFramesTwo Beta: Targets movement requires its canonical placement path")
    -- Intent precedes every native capture/eligibility read. A newer attempt
    -- supersedes this receipt; an older error never cancels that newer owner.
    local session=core.environmentSession
    local drag={binding=binding,pool=pool,role=role,entry=entry,host=host,hostKind=hostKind,
        revision=binding.revision,geometry=binding.geometry,entryRevision=entry.positionOwnerRevision,
        handle=pool.providerHandle,poolDomain=pool.domainID,venue=pool.venue,authored=pool.authored,
        path=path,lockPath=path:gsub("%.placement$",".frameLocked"),
        session=session,domainID=session and session.domainID,epoch=session and session.sessionEpoch,
        scene=entry.authoredScene,authoredRow=entry.authoredRow}
    self.capture=drag
    local complete = (function()
        if not drag.authored then drag.entity=targets.Bars:EntityFor(entry) end
        drag.profile=Settings:GetActiveProfile()
        drag.inputGuard=Settings:CaptureInputGuard("targets",drag.profile)
        if not drag.inputGuard then return false end
        drag.saved=Placement(Settings:Get(path))
        drag.base=Placement(binding.geometry.base)
        drag.ready=true
        local function Capturing()
            return self.capture==drag and not self.drag and not self.finishing and Context(drag)
                and self.capture==drag and not self.drag and not self.finishing
        end
        if not Capturing() then return false end
        if InCombatLockdown() or not Capturing() then return false end
        if not IsControlKeyDown() or not Capturing() then return false end
        if not Visible(host) or not Capturing() then return false end
        drag.scale,drag.screenWidth,drag.screenHeight=Screen()
        if not Capturing() or not Current(drag) or not Capturing() then return false end
        self.capture=nil
        self.drag=drag
        return true
    end)()
    if self.capture==drag then self.capture=nil end

    if not complete then return end
    local function Owns()
        if self.drag~=drag then return false end
        if not Current(drag) then if self.drag==drag then self:Stop(false) end return false end
        return self.drag==drag
    end
    Invoke(self,drag,function()
        if not Owns() then return end
        drag.startX,drag.startY=NativePosition(binding,drag.base)
        if not Owns() then return end
        self:UpdateEvents()
        if not Owns() then return end
        -- Targets has no live coordinate/circular projection requirement.
        -- Native dependencies move the secure/art cells; only release and
        -- genuine lifecycle/publication events execute Lua during this hold.
        drag.nativeRequested=true
        binding.root:StartMoving()
        Owns()
    end)
end
function Positioning:Release(entry)
    if self.drag and self.drag.entry==entry then self:Stop(true) end
end
local previousSettings=core.OnSettingsChanged
function core.OnSettingsChanged(generation,sections)
    if not sections or sections["core.shared"] or sections["targets.common"]
        or sections["targets.battleground"] or sections["targets.epicBattleground"]
        or sections["targets.dueling"] then
        Positioning:Cancel()
    end
    if previousSettings then previousSettings(generation,sections) end
end
local previousSession=core.OnEnvironmentSessionCommitted
function core.OnEnvironmentSessionCommitted(session)
    local capture=Positioning.capture
    if capture and (not capture.ready or not Context(capture)) then Positioning:Cancel(capture.pool,capture.role) end
    local finishing=Positioning.finishing
    if finishing and not Context(finishing) then finishing.cancelled=true end
    local drag=Positioning.drag
    if drag then Invoke(Positioning,drag,function()if not Current(drag) then Positioning:Cancel(drag.pool,drag.role) end end) end
    if previousSession then previousSession(session) end
end