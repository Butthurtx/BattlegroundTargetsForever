local _, core = ...
local module = core.modules.raidframes
local Settings = core.facade.Settings
local Venues=module.Venues
local Renderer, Positioning = module.Renderer, module.Positioning
local Tooltips=module.Tooltips
local Runtime = { rows={} }
module.Runtime = Runtime
local Selection=module.Selection
Selection:Initialize(Runtime)
local UNIT_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_ABSORB_AMOUNT_CHANGED",
    "UNIT_NAME_UPDATE", "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_HEAL_PREDICTION",
    "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" }
local POWER_EVENTS = { "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }
local POWER_EVENT_SET = {}
for _,event in ipairs(POWER_EVENTS) do POWER_EVENT_SET[event]=true end
local AURA_VISIBILITY_EVENTS = { "PARTY_MEMBER_ENABLE", "PARTY_MEMBER_DISABLE", "UNIT_FACTION",
    "UNIT_PHASE", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }
local AURA_VISIBILITY_EVENT_SET = {}
for _,event in ipairs(AURA_VISIBILITY_EVENTS) do
    AURA_VISIBILITY_EVENT_SET[event]=true
    UNIT_EVENTS[#UNIT_EVENTS+1]=event
end
-- Roster reconciliation follows the header's trusted event handler in Build.
local ACTIVE_EVENTS = { "ADDON_LOADED", "PLAYER_TARGET_CHANGED", "PLAYER_ROLES_ASSIGNED" }
-- Keep the context watcher alive while the live runtime is parked, so leaving
-- a PvE instance can reactivate the existing widgets without a settings edit.
local CONTEXT_EVENTS = { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE" }
local Names=assert(core.NativeNames,"BlitzFramesTwoForeverBeta: raid identity requires the full-name owner")
local config
local function Get(key)
    if key=="width" then local width=module.Layout:Size() return width end
    if key=="height" then local _,height=module.Layout:Size() return height end
    if key=="layout" then return module.Layout:Mode() end
    if key=="offsetX" then local x=module.Layout:Position() return x end
    if key=="offsetY" then local _,y=module.Layout:Position() return y end
    return Venues:Get("raidframes.common." .. key,Runtime.settingsVenue)
end

local function Owner(row)
    -- An unreadable interval cannot establish a different token owner.
    return Names:PublicUnit(row.unit)
end

local function RuntimeEvents(on)
    for _, event in ipairs(ACTIVE_EVENTS) do
        if on then module.events:RegisterEvent(event) else module.events:UnregisterEvent(event) end
    end
    -- Active columns already receive the trusted header's roster callback.
    -- Only a parked, potentially enabled set needs the size-boundary watcher.
    if not on and (module.Layout.contextPending or module.Layout.fixedCapacity==0) and (Venues:Get("raidframes.common.enabled","battleground")
        or Venues:Get("raidframes.common.enabled","epicBattleground")) then
        module.events:RegisterEvent("GROUP_ROSTER_UPDATE")
    else module.events:UnregisterEvent("GROUP_ROSTER_UPDATE") end
end

local function RegenListening()
    if not module.events then return end
    if Runtime.pending or Runtime.pendingAuras or Runtime.pendingRoleSort or Runtime.pendingLayout then
        module.events:RegisterEvent("PLAYER_REGEN_ENABLED")
    else module.events:UnregisterEvent("PLAYER_REGEN_ENABLED") end
end

function Runtime:AuraVisibilityPending(row)
    if not self.active or not row.listening then return end
    self.pendingAuras=true
    RegenListening()
end

function Runtime:RefreshAuras()
    if not core.ready or not module.events then return end
    if not self.active then
        self.pendingAuras=nil
        RegenListening()
        return
    end
    if InCombatLockdown() then
        self.pendingAuras=true
        RegenListening()
        return
    end
    local stale=false
    if self.active then
        for _,row in ipairs(self.rows) do
            if row.listening or row.raidAuras then
                if not module.Auras:Prepare(row) then stale=true end
            end
        end
    end
    self.pendingAuras=stale or nil
    RegenListening()
end

local function Identity(row)
    local _, class = UnitClass(row.unit)
    local colour
    if not (issecretvalue and issecretvalue(class)) and class then colour = RAID_CLASS_COLORS[class] end
    colour = colour or {r=.6, g=.6, b=.6}
    local connected=UnitIsConnected(row.unit)
    local current=Renderer:Identity(row, Names:DisplayUnit(row.unit), colour.r, colour.g, colour.b, connected)
    return class,connected,current
end

local function Power(row, snap)
    if not Runtime.active or not row.listening or not row.powerListening or not row.unit then return end
    local _,token=UnitPowerType(row.unit)
    -- Values stay native passthroughs, including secret mana. Death is
    -- already public frame state; revival always reads the actual resource.
    if issecretvalue(token)or token==nil then
        module.Power:Update(row,nil,nil,token,snap)
        return
    end
    module.Power:Update(row,UnitPowerMax(row.unit),row.dead and 0 or UnitPower(row.unit),token,snap)
end

local function PowerListening(row, on)
    on=on and row.listening==true
    if on~=row.powerListening then
        row.powerListening=on
        for _,event in ipairs(POWER_EVENTS) do
            if on then row.frame:RegisterUnitEvent(event,row.unit)
            else row.frame:UnregisterEvent(event) end
        end
    end
    module.Power:Configure(row,on)
end

local function Health(row, snap, dead)
    local wasDead=row.dead
    if dead==nil then dead=UnitIsDeadOrGhost(row.unit) end
    Renderer:Health(row, UnitHealthMax(row.unit), UnitHealth(row.unit), dead, snap)
    if not row.dead then module.Prediction:Update(row,row.unit) end
    if wasDead~=row.dead then Power(row,true) end
end

local function Role(row, assigned, hasAssigned)
    local mode=Get("showRoleIcons")
    local powerMode=config.powerMode
    if not hasAssigned then assigned=UnitGroupRolesAssignedEnum(row.unit) end
    row.showSpec=Get("showSpecIcons")~=false
    Renderer:Role(row,assigned,mode)
    -- Direct friendly raid tokens expose their assigned group role. Guard
    -- unexpected restricted results before equality; opponent data is unused.
    local healer=powerMode=="healer" and not (issecretvalue and issecretvalue(assigned)) and assigned==1
    PowerListening(row,powerMode=="all" or healer)
    Power(row,true)
    return assigned
end

local function Absorb(row, snap)
    if row.dead then return end
    Renderer:Absorb(row, UnitHealthMax(row.unit), UnitGetTotalAbsorbs(row.unit), snap)
end

local function Range(row)
    if config.rangeOpacity==1 then Renderer:Range(row,true,true,1) return end
    local inRange, checked = UnitInRange(row.unit)
    Renderer:Range(row, inRange, checked, config.rangeOpacity)
end

local function RefreshAuraOwner(row)
    local owner=Owner(row)
    local pool=row.raidAuras
    if row.listening and pool and pool.ready and (pool.unit==row.unit or row.awaitingAuras) then
        -- Presentation events can precede the roster callback. Keep this
        -- attached-feed identity separate from the presentation snapshots
        -- so those events cannot consume a same-token replacement. A row
        -- waiting for its turn in the aura load-in follows its occupant the
        -- same way, so that turn binds the current one.
        if row.auraOwnerUnit~=row.unit then
            row.auraOwnerUnit,row.auraOwner=row.unit,owner
            Positioning:CheckOwner(row)
        elseif owner then
            local previous=row.auraOwner
            row.auraOwner=owner
            if previous~=owner then
                if not Renderer:BeginText(row) then return owner end
                Positioning:CheckOwner(row)
                module.Auras:RefreshUnit(row)
            end
        end
        -- An unreadable interval on the same token does not erase the last
        -- confirmed owner. A different token above starts a fresh baseline.
    end
    return owner
end

local function RefreshRow(row, snap, controlsCurrent, selectionDeferred)
    if not Runtime.active or not row.unit or not row.frame:IsVisible() then return end
    local owner=RefreshAuraOwner(row)
    local class,connected,current=Identity(row)
    if not current then return end
    Health(row, snap)
    local assigned=Role(row)
    Absorb(row, snap) Range(row)
    if selectionDeferred then Selection:Forget(row)else Selection:RefreshRow(row)end
    if not controlsCurrent then module.Controls:Refresh(row) end
    module.Objectives:Refresh(row)
    -- Only complete public presentation snapshots can skip a roster repaint.
    -- Unknown values never prove that a later roster refresh is redundant.
    row.refreshedUnit,row.refreshedOwner=row.unit,owner
    row.refreshedClass=not (issecretvalue and issecretvalue(class)) and type(class)=="string" and class~="" and class or nil
    if not (issecretvalue and issecretvalue(connected)) and type(connected)=="boolean" then row.refreshedConnected=connected
    else row.refreshedConnected=nil end
    row.refreshedRole=not (issecretvalue and issecretvalue(assigned)) and type(assigned)=="number" and assigned or nil
    row.refreshedGeneration=Runtime.refreshGeneration
end

local function RosterSnapshotMatches(row)
    if not row.listening or row.refreshedUnit~=row.unit then return false end
    local owner=Owner(row)
    if not owner or owner~=row.refreshedOwner then return false end
    local _,class=UnitClass(row.unit)
    local connected=UnitIsConnected(row.unit)
    local assigned=UnitGroupRolesAssignedEnum(row.unit)
    if (issecretvalue and (issecretvalue(class) or issecretvalue(connected) or issecretvalue(assigned)))
        or type(class)~="string" or class=="" or type(connected)~="boolean" or type(assigned)~="number" then return false end
    return class==row.refreshedClass and connected==row.refreshedConnected and assigned==row.refreshedRole
end

local function RefreshFlags(row)
    -- Flags can precede a roster/name event when this token changes owners.
    -- Keep that fallback without repainting the same occupant on combat/CC
    -- flag changes. Dedicated events own health, role, LoC and selection.
    local owner=RefreshAuraOwner(row)
    if owner and owner~=row.refreshedOwner then RefreshRow(row,true) return end
    local dead=UnitIsDeadOrGhost(row.unit)
    if dead==row.dead then return end
    local wasDead=row.dead
    Health(row,false,dead)
    if wasDead and not row.dead then Absorb(row,true) end
    module.Objectives:Refresh(row)
end

local function RefreshConnection(row)
    local owner=RefreshAuraOwner(row)
    if (owner and owner~=row.refreshedOwner) or UnitIsConnected(row.unit)~=row.connected then
        -- A real reconnect needs a fresh presentation snapshot; a repeated
        -- connection notification does not need to rebind all native sinks.
        RefreshRow(row,true)
    end
end

function Runtime:SortRoles()
    if InCombatLockdown() then
        self.pendingRoleSort=true
        RegenListening()
        return
    end
    self.pendingRoleSort=nil
    -- Role-only changes do not invalidate frame geometry or aura styling.
    -- The trusted header still owns sorting and every resulting unit rebind.
    if self.active and self.header and self.header:IsVisible() then
        module.Sorting:RoleSort()
        self.header:SetAttribute("blitz-layout",not self.header:GetAttribute("blitz-layout"))
    end
    RegenListening()
end

local auraVisibilityPending={}
local auraVisibilityScheduled=false
local function QueueAuraVisibility(row)
    if not row.listening or not row.raidAuras or not row.raidAuras.ready then return end
    auraVisibilityPending[row]=true
    if auraVisibilityScheduled then return end
    auraVisibilityScheduled=true
    -- PARTY_MEMBER_DISABLE can arrive before UnitIsVisible has changed.
    -- Coalesce this event burst into one next-frame pass over affected rows;
    -- resolve their current tokens there, after any secure roster reordering.
    C_Timer.After(0,function()
        auraVisibilityScheduled=false
        for changed in pairs(auraVisibilityPending) do
            auraVisibilityPending[changed]=nil
            if Runtime.active and changed.listening and changed.unit then
                module.Auras:Attach(changed)
            end
        end
    end)
end

-- Aura load-in. A row that starts listening is shown at once; its native
-- aura and lockout sinks attach at its turn: one row a frame, in display
-- order, never faster than Auras.ArrivalSpan, fading in over
-- Auras.ArrivalFade. Until then Auras:Attach leaves the row alone, so a
-- roster retarget, a visibility change or a settings pass lands on that
-- turn. A listening row that only changes occupant is not queued. This is
-- one finite, event-born queue: Listen marks a row, its turn or
-- Listen(false) clears the mark, and the chain stops once nothing waits and
-- every fade has reached full opacity.
local auraArrivals={waiting={},fading={},due=0,armed=false}
local StepAuraArrivals
local function ArmAuraArrivals()
    if auraArrivals.armed then return end
    auraArrivals.armed=true
    C_Timer.After(0,StepAuraArrivals)
end
function StepAuraArrivals()
    local arrivals=auraArrivals
    arrivals.armed=false
    local now=GetTime()
    local row
    for waiting in pairs(arrivals.waiting) do
        local pool=waiting.raidAuras
        if not waiting.awaitingAuras or not pool or not pool.ready then
            -- It stopped listening, or has nothing to attach: sinks that
            -- become ready later attach from their own preparation.
            arrivals.waiting[waiting],waiting.awaitingAuras=nil,nil
        elseif not row or (waiting.displayIndex or waiting.index)<(row.displayIndex or row.index) then
            row=waiting
        end
    end
    if row and now<arrivals.due then row=nil end
    if row then
        arrivals.waiting[row],row.awaitingAuras=nil,nil
        arrivals.due=now+module.Auras.ArrivalSpan
        arrivals.fading[row]=now
    end
    -- Arm the next step before any native work: an error in one row must
    -- not strand the rows behind it or leave a fade unfinished.
    if next(arrivals.waiting) or next(arrivals.fading) then ArmAuraArrivals() end
    if row then module.Auras:Attach(row) end
    for fading,started in pairs(arrivals.fading) do
        local progress=(now-started)/module.Auras.ArrivalFade
        if progress>=1 then arrivals.fading[fading]=nil progress=1 end
        module.Auras:ArrivalAlpha(fading,progress)
    end
end

local function Bind(row)
    -- A secure slot may change occupants while the pointer remains still.
    Tooltips:Refresh(row)
    -- Native label hooks may synchronously supersede this bind. Only the
    -- newer caller then owns event registration, presentation and Show.
    if not Renderer:BeginText(row) then return end
    -- A held resize defers hidden visual trees, but their secure buttons are
    -- already sized. First occupancy finishes only this unprotected tree,
    -- including when the roster change arrives before combat-end cleanup.
    if row.appliedWidth~=config.width or row.appliedHeight~=config.height then
        Renderer:Layout(row,config.width,config.height)
        Runtime:PlaceRow(row)
    end
    for _,event in ipairs(UNIT_EVENTS) do row.frame:RegisterUnitEvent(event,row.unit) end
    row.frame:RegisterUnitEvent("UNIT_IN_RANGE_UPDATE",row.unit)
    -- Publish the current public occupant before any native aura/LoC bind.
    row.auraOwnerUnit,row.auraOwner=row.unit,Owner(row)
    Positioning:CheckOwner(row)
    -- New groups and all live sinks are ready in this callback. Retained
    -- containers move directly to the new token without an empty-unit reset.
    if not module.Auras:Prepare(row) then
        Runtime.pendingAuras=true
        RegenListening()
    end
    module.Auras:Attach(row)
    -- Prepare/Attach already retargeted and refreshed the independent LoC
    -- slot in this callback, or the row's turn in the aura load-in will.
    -- Keep ordinary presentation refreshes conservative, without fetching
    -- and drawing that same lockout a second time on bind.
    RefreshRow(row,true,true)
    Renderer:Show(row,false)
end

local function Listen(row, on)
    on = on and row.unit ~= nil
    if on == row.listening then return end
    row.listening = on
    if on then
        -- A row coming into view takes its turn in the aura load-in.
        row.awaitingAuras=true
        auraArrivals.waiting[row]=true
        ArmAuraArrivals()
        Bind(row)
    else
        Tooltips:Hide(row)
        row.frame:UnregisterAllEvents()
        row.powerListening=false
        Selection:Forget(row)
        Renderer:Stop(row)
        row.refreshedUnit=nil
        row.awaitingAuras=nil
        row.auraOwnerUnit,row.auraOwner=nil,nil
    end
end

local function StopTracking()
    Runtime.resizePreview=nil
    for _,row in ipairs(Runtime.rows) do row.resizeDetailsSuspended=nil end
    if not Runtime.active then return end
    -- Unprotected visuals and native aura/LoC subscriptions can stop now,
    -- including during combat. The secure header and Blizzard frame parent
    -- are handed back only through Refresh's ordinary lockdown guard.
    Runtime.active=false
    for _,row in ipairs(Runtime.rows) do Renderer:RetireText(row) end
    Selection:Reset()
    RuntimeEvents(false)
    Positioning:SetActive(Runtime.drag,false)
    Runtime.visualRoot:Hide()
    for _,row in ipairs(Runtime.rows) do Listen(row,false) end
end

local function NewRow(root, index)
    local button = CreateFrame("Button", "BlitzFramesTwoBetaRaid" .. index, root, "SecureUnitButtonTemplate,SecureHandlerAttributeTemplate,PingableUnitFrameTemplate")
    button:Hide()
    SecureUnitButton_OnLoad(button, nil, nil, {"AnyDown"})
    -- Keep protected unit-popup checks in Blizzard's secure action path,
    -- using the trusted unit attribute instead of an addon menu callback.
    button:SetAttribute("*type2", "togglemenu")
    button:SetAttribute("toggleForVehicle", false)
    local row = Renderer:Create(button, Runtime.visualRoot)
    Tooltips:Register(row)
    row.ordinal = (index-1)%5+1
    row.index = index
    button:HookScript("OnAttributeChanged", function(_, name, unit)
        if name=="blitz-display-index" then
            row.displayIndex=unit
            if config then Runtime:PlaceRow(row) end
            return
        end
        if name ~= "unit" or unit == row.unit then return end
        -- The header supplies a public group-token string, independent of
        -- restricted role/identity data. Rebind every sink before showing
        -- the new occupant; click-casting reads this same native attribute.
        if row.listening and unit and Runtime.active and button:IsVisible() then
            local previous=row.unit
            row.frame:UnregisterAllEvents()
            row.powerListening=false
            module.Power:Reset(row)
            if row.unit~=previous or button:GetAttribute("unit")~=unit then return end
            row.unit,button.unit=unit,unit
            -- Attach retargets LoC's independent unit events too, before
            -- any presentation refresh reads that slot's current state.
            Bind(row)
        else
            Listen(row,false)
            row.unit,button.unit=unit,unit
            Listen(row,Runtime.active and button:IsVisible())
        end
    end)
    button:HookScript("OnShow", function() if Runtime.active and button:IsVisible() then Listen(row, true) end end)
    button:HookScript("OnHide", function() Listen(row, false) end)
    button:SetScript("OnEvent", function(_, event)
        if not Runtime.active or not row.listening or not row.unit then return end
        -- RegisterUnitEvent routes this callback. Never compare/key its secret
        -- unit payload; the header owns the row's current public group token.
        if event == "UNIT_IN_RANGE_UPDATE" then
            Range(row)
        elseif AURA_VISIBILITY_EVENT_SET[event] then
            QueueAuraVisibility(row)
        elseif event == "UNIT_FLAGS" then
            RefreshFlags(row)
        elseif event == "UNIT_CONNECTION" then
            RefreshConnection(row)
        elseif event == "UNIT_HEALTH" then
            local wasDead = row.dead
            Health(row, false)
            if wasDead and not row.dead then Absorb(row, true) end
            if wasDead~=row.dead then module.Objectives:Refresh(row) end
        elseif event == "UNIT_MAXHEALTH" then
            Health(row, false) Absorb(row, false)
            module.Objectives:Refresh(row)
        elseif event == "UNIT_ABSORB_AMOUNT_CHANGED" then
            Absorb(row, false)
        elseif event == "UNIT_HEAL_PREDICTION" or event == "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" then
            module.Prediction:Update(row,row.unit)
        elseif POWER_EVENT_SET[event] then
            Power(row,false)
        else
            RefreshRow(row, event == "UNIT_NAME_UPDATE")
        end
    end)
    return row
end

local function RequestLayout()
    if not Runtime.active or not config then return end
    if not module.Layout.liveReady then return end
    local profile=module.Layout:SizeProfile()
    if Venues:ForProfile(profile)~=Runtime.settingsVenue then Runtime:Refresh() return end
    local profileChanged=profile~=config.sizeProfile
    if profileChanged then
        config.sizeProfile=profile
        core.RefreshUIRaidSizeProfile()
    end
    local width,height=module.Layout:Size()
    local preview=Runtime.resizePreview
    if preview and preview.profile==Settings:GetActiveProfile() and preview.sizeProfile==module.Layout:SizeProfile() then
        width,height=preview.width,preview.height
    end
    local size=width~=config.width or height~=config.height
    local mode=module.Layout:Mode()
    if not profileChanged and not size and mode==config.layout and module.Layout:LiveRows(mode)==config.perColumn and module.Layout:LiveStride(mode)==config.stride then
        if Runtime.pendingLayout then Runtime.pendingLayout=nil RegenListening() end
        return
    end
    Runtime:RefreshGeometry({layout=true,size=(size or profileChanged) or nil,position=profileChanged or nil})
end

local function RefreshRosterRows()
    for _,row in ipairs(Runtime.rows) do
        if not RosterSnapshotMatches(row) then RefreshRow(row,true,nil,true) end
    end
end

local function RosterChanged()
    local ready,reason=module.Layout:RefreshContext()
    if reason=="superseded" then return end
    if module.Layout.instanceAllowed~=true then Runtime:Refresh() return end
    local recovering=Runtime.contextPending
    Runtime.contextPending=not ready
    if ready and recovering then Runtime:Refresh() return end
    -- The header has already sorted for this native event. It also satisfies
    -- a role-only sort that was waiting for a permitted update boundary.
    if Runtime.pendingRoleSort then
        Runtime.pendingRoleSort=nil
        RegenListening()
    end
    RequestLayout()
    RefreshRosterRows()

    Selection:Reconcile()
    local preview=Runtime.resizePreview
    if preview then Runtime:PreviewResize(preview.width,preview.height,true) end
    if module.Showcase.active then module.Showcase:RefreshLiveControls() end
end

local function Build()
    assert(not Runtime.constructing,"Blitz raid frame construction was interrupted; reload before retrying")
    if Runtime.root then return end
    Runtime.constructing=true
    local root = CreateFrame("Frame", "BlitzFramesTwoBetaRaidFrames", UIParent, "SecureHandlerStateTemplate")
    root:Hide()
    Runtime.root = root
    -- A separate, unprotected visual tree mirrors our public placement.
    -- Hover scaling never sizes or anchors a secure raid button.
    Runtime.visualRoot = CreateFrame("Frame", "BlitzFramesTwoBetaRaidArtwork", UIParent)
    Runtime.visualRoot:EnableMouse(false) Runtime.visualRoot:Hide()
    root:HookScript("OnShow", function() if Runtime.active then Runtime.visualRoot:Show() end end)
    root:HookScript("OnHide", function() Runtime.visualRoot:Hide() end)
    module.Sorting:Build(root)
    local header = CreateFrame("Frame", "BlitzFramesTwoBetaRaidHeader", root, "SecureGroupHeaderTemplate")
    Runtime.header = header
    -- Hook after the trusted handler, without calling its update from addon
    -- code. Same-token owner checks see the final assignments in this event,
    -- avoiding a refresh of an old slot followed by its actual unit rebind.
    header:HookScript("OnEvent",function(_,event)
        if event=="GROUP_ROSTER_UPDATE" and Runtime.active then RosterChanged() end
    end)
    header:SetAttribute("_ignore", true)
    header:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
    header:SetAttribute("showRaid", true)
    header:SetAttribute("showParty", true)
    header:SetAttribute("showPlayer", true)
    header:SetAttribute("showSolo", false)
    header:SetAttribute("groupBy", "ASSIGNEDROLE")
    header:SetAttribute("groupingOrder", "HEALER,TANK,DAMAGER,NONE")
    header:SetAttribute("sortMethod", "INDEX")
    header:SetAttribute("sortDir", "ASC")
    header:SetAttribute("point", "TOP")
    header:SetAttribute("columnAnchorPoint", "LEFT")
    header:SetAttribute("unitsPerColumn", 5)
    header:SetAttribute("maxColumns", 8)
    header:SetAttribute("template", "SecureUnitButtonTemplate,PingableUnitFrameTemplate")
    for index=1,40 do
        local row = NewRow(header, index)
        Runtime.rows[index], header[index] = row, row.frame
        header:SetAttribute("child" .. index, row.frame)
    end
    module.Sorting:Attach(header,Runtime.rows)
    header:SetAttribute("_ignore", nil)
    Runtime.drag = Positioning:Bind(root, Runtime.rows, false, Runtime.visualRoot)
    Runtime.constructing=nil
end

-- Like the battleground pool, construct only inactive objects at own addon
-- load. Do not publish settings, show the header or register unit tracking.
function core.PrepareRaidFramePool()
    if Runtime.root then return #Runtime.rows, "retained" end
    if InCombatLockdown() then return 0, "deferred" end
    local paths = {}
    for _, section in ipairs({"raidframes.common", "raidframes.auras",
        "raidframes.epic.common", "raidframes.epic.auras"}) do
        for _, leaf in ipairs(module.descriptor.settings.sections[section]) do
            if leaf.path:match("%.common%.enabled$") or leaf.path:match("%.auras%.%a+%.enabled$")
                or leaf.path:match("%.auras%.debuffs%.normalEnabled$")
                or leaf.path:match("%.auras%.debuffs%.importantEnabled$")
                or leaf.path:match("%.auras%.debuffs%.ccEnabled$") then
                paths[#paths + 1] = leaf.path
            end
        end
    end
    local saved, reason = core.ReadInitialSettings(paths)
    if not saved then return 0, reason end
    local initial, wanted = {}, false
    for _, venue in ipairs({"battleground", "epicBattleground"}) do
        if saved[Venues:Path("raidframes.common.enabled", venue)] then
            wanted = true
            for _, key in ipairs({"offensive", "defensive", "debuffs", "healing"}) do
                local path = "raidframes.auras." .. key .. ".enabled"
                if saved[Venues:Path(path, venue)] then
                    initial[path] = true
                    if key == "debuffs" then
                        for _, tier in ipairs({"normalEnabled", "importantEnabled", "ccEnabled"}) do
                            local tierPath = "raidframes.auras.debuffs." .. tier
                            if saved[Venues:Path(tierPath, venue)] then initial[tierPath] = true end
                        end
                    end
                end
            end
        end
    end
    if not wanted then return 0, "inactive" end
    local admitted=module.Layout:RefreshContext()
    if not admitted then return 0,"pending_context" end
    local profile = module.Layout:AutomaticProfile()
    local styles, styleReason = module.Auras:InitialStyles(Venues:ForProfile(profile))
    if not styles then return 0, styleReason end
    Build()
    Runtime.header:UnregisterAllEvents()
    for _, row in ipairs(Runtime.rows) do
        row.sizeProfile = profile
        module.Auras:Preallocate(row, initial, styles)
    end
    return #Runtime.rows, "ADDON_LOADED"
end

function Runtime:PlaceRow(row)
    local index=row.displayIndex or row.index
    local profile=module.Layout:SizeProfile()
    if row._gridWidth==config.width and row._gridHeight==config.height and row._gridSpacing==config.spacing
        and row._gridStride==config.stride and row._gridMode==config.layout and row._gridIndex==index
        and row._gridProfile==profile then return end
    local px,py,x,y=module.Layout:Point(index,config.stride,config.layout,config.width,config.height,config.spacing,profile)
    row.positionHost:ClearAllPoints()
    row.positionHost:SetPoint("TOPLEFT",self.visualRoot,"TOPLEFT",px,-py)
    row._gridProfile=profile
    row._gridWidth,row._gridHeight,row._gridSpacing=config.width,config.height,config.spacing
    row._gridPerColumn,row._gridStride,row._gridMode,row._gridIndex=config.perColumn,config.stride,config.layout,index
    row.ordinal=y+1
end

local function LayoutRows(prepare,preview,details,layoutOnly)
    local profile=module.Layout:SizeProfile()
    local extentWidth,extentHeight=module.Layout:Extent(40,config.stride,config.layout,config.width,config.height,config.spacing,profile)
    Runtime.perColumn,Runtime.stride,Runtime.layout=config.perColumn,config.stride,config.layout
    Runtime.root:SetSize(extentWidth,extentHeight)
    Runtime.visualRoot:SetSize(extentWidth,extentHeight)
    if not preview then
        Positioning:Place(Runtime.drag,Get("offsetX"),Get("offsetY"))
        Runtime.header:SetAttribute("_ignore",true)
        local wide=config.layout=="wide"
        Runtime.header:SetAttribute("point",wide and "LEFT" or "TOP")
        Runtime.header:SetAttribute("columnAnchorPoint",wide and "TOP" or "LEFT")
        Runtime.header:SetAttribute("xOffset",wide and config.spacing or 0)
        Runtime.header:SetAttribute("yOffset",wide and 0 or -config.spacing)
        Runtime.header:SetAttribute("columnSpacing",config.spacing)
        if Runtime.header:GetAttribute("unitsPerColumn")~=config.stride then Runtime.header:SetAttribute("unitsPerColumn",config.stride) end
        local lines=math.ceil(40/config.stride)
        if Runtime.header:GetAttribute("maxColumns")~=lines then Runtime.header:SetAttribute("maxColumns",lines) end
    end
    module.Sorting:Geometry(config.width,config.height,config.spacing,
        config.layout=="blocks" and module.Layout.BLOCK_GROUPS or 0,
        module.Layout:Gaps(config.layout,module.Layout:SizeProfile(),config.height))
    for index,row in ipairs(Runtime.rows) do
      row.sizeProfile=config.sizeProfile
      -- Keep the forty already-built secure hit buttons ready for a combat
      -- join. Their visual trees and decoration remain deferred while hidden.
      if preview then Renderer:SizeButton(row,config.width,config.height) end
      if not preview or row.listening then
        row.resizeDetailsSuspended=preview and not details or nil
        if not layoutOnly then
            if preview and not details then Renderer:ResizeBody(row,config.width,config.height)
            else Renderer:Layout(row,config.width,config.height) end
        end
        row.resizeDetailsSuspended=preview or nil
        if prepare then
            if not module.Auras:Prepare(row) then Runtime.pendingAuras=true end
            if row.objectiveIcon then module.Objectives:Prepare(row) end
        end
        -- Column leaders use LEFT; stacked rows use TOP. Even a lightweight
        -- reflow must remove the old anchor type before the secure header
        -- places that slot again, or its hit rectangle can stay off to a side.
        row.frame:ClearAllPoints()
        Runtime:PlaceRow(row)
        if preview then
            local px,py=module.Layout:Point(row.displayIndex or index,config.stride,config.layout,
                config.width,config.height,config.spacing,module.Layout:SizeProfile())
            row.frame:SetPoint("TOPLEFT",Runtime.header,"TOPLEFT",px,-py)
        end
      end
    end
    if not preview then Runtime.header:SetAttribute("_ignore",nil) end
end

-- The rows are laid out, and their auras prepared, for one venue. Test Mode
-- can show another venue's samples while these frames stay hidden (no group):
-- its venue change then leaves them alone (RaidFrames/Showcase.lua), and so
-- does every geometry-only pass below, which would put that venue's sizes on
-- rows prepared for this one. A group forming (RequestLayout) and Test Mode's
-- end (Layout:ClearTestProfile) bring the rows over with a full refresh.
-- Inside one venue the rows always follow the size profile.
function Runtime:OnProfileVenue()
    return self.settingsVenue==Venues:ForProfile(module.Layout:SizeProfile())
end

function Runtime:PreviewResize(width,height,details)
    if not self.active or not config or InCombatLockdown() or not self:OnProfileVenue() then return end
    self.resizePreview=self.resizePreview or {}
    self.resizePreview.width,self.resizePreview.height=width,height
    self.resizePreview.profile=Settings:GetActiveProfile()
    self.resizePreview.sizeProfile=module.Layout:SizeProfile()
    config.width,config.height=width,height
    LayoutRows(false,true,details)
end

function Runtime:FinishResize(pending)
    for _,row in ipairs(self.rows) do row.resizeDetailsSuspended=nil end
    if pending then return end -- The one settings commit finalizes all slots.
    self.resizePreview=nil
    self:RefreshGeometry({size=true})
end

function Runtime:RefreshGeometry(changes)
    self.resizePreview=nil
    for _,row in ipairs(self.rows) do row.resizeDetailsSuspended=nil end
    if not core.ready or not module.events then return end
    local ready,reason=module.Layout:RefreshContext()
    if reason=="superseded" then return end
    if not ready then self:Refresh() return end
    if not self.active or not config or self.pending or self.pendingAuras or self.pendingRoleSort then
        self:Refresh()
        return
    end
    if not self:OnProfileVenue() then
        -- Shown (in a group), rows of another venue take the full refresh.
        if IsInRaid() or IsInGroup() then self:Refresh() end
        return
    end
    if InCombatLockdown() then
        if changes.layout and not changes.size and not changes.spacing and not changes.position then
            self.pendingLayout=true
        else self.pending=true end
        RegenListening()
        return
    end
    if changes.size or changes.spacing or changes.layout then
        self.pendingLayout=nil
        config.width,config.height,config.spacing=Get("width"),Get("height"),Get("spacing")
        config.sizeProfile=module.Layout:SizeProfile()
        config.layout=Get("layout")
        config.perColumn=module.Layout:LiveRows(config.layout)
        config.stride=module.Layout:LiveStride(config.layout)
        -- Keep every retained slot current now. Joining later must not
        -- inherit deferred geometry, styling or native-layout work.
        LayoutRows(false,nil,nil,changes.layout and not changes.size and not changes.spacing)
        if self.header:IsVisible() then
            self.header:SetAttribute("blitz-layout",not self.header:GetAttribute("blitz-layout"))
        end
        if module.Showcase.active then module.Showcase:RefreshLiveControls() end
        RegenListening()
    else Positioning:Place(self.drag,Get("offsetX"),Get("offsetY")) end
end

function Runtime:Refresh()
    if self.resizePreview and self.resizePreview.profile~=Settings:GetActiveProfile() then self.resizePreview=nil end
    if not core.ready or not module.events then return end
    local ready,reason=module.Layout:RefreshContext()
    if reason=="superseded" then return end
    local instanceKind=module.Layout.instanceKind
    self.instanceAllowed=module.Layout.instanceAllowed
    self.contextPending=module.Layout.contextPending
    if ready then
        self.settingsVenue=Venues:ForProfile(module.Layout:SizeProfile())
    end
    if self.settingsVenue then self.configured=Get("enabled") end
    local configured=self.configured
    self:UpdateReloadPrompt(instanceKind)
    if self.instanceAllowed==true and not ready and configured~=false then
        RuntimeEvents(self.active==true)
        return
    end
    local enabled = configured and self.instanceAllowed
    if core.DuelTrace and core.duelActive then
        core.DuelTrace("raid refresh: ready=%s reason=%s profile=%s venue=%s configured=%s allowed=%s combat=%s",
            tostring(ready), tostring(reason), tostring(module.Layout.profile), tostring(self.settingsVenue),
            tostring(configured), tostring(self.instanceAllowed), tostring(InCombatLockdown()))
    end
    -- Battleground Targets Forever: while the duel set is being sized, the
    -- group's frames give way to the duel sample (RaidFrames/Showcase.lua).
    if enabled and module.DuelTest and module.DuelTest() then enabled = false end
    if not enabled then
        self.pendingAuras,self.pendingRoleSort,self.pendingLayout=nil,nil,nil
        if not self.active then RuntimeEvents(false) end
        StopTracking()
        -- Active tracking and a mounted secure header are separate states:
        -- a combat-time block stops feeds immediately but still owes the
        -- protected visibility/parent cleanup when combat ends.
        if not self.mounted then
            self.pending=nil
            RegenListening()
            return
        end
    end
    if InCombatLockdown() then
        self.pending = true
        module.events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    self.pending,self.pendingAuras,self.pendingRoleSort,self.pendingLayout=nil,nil,nil,nil
    RegenListening()
    if enabled then
        self.refreshGeneration=(self.refreshGeneration or 0)+1
        local refreshGeneration=self.refreshGeneration
        local previousProfile=config and config.sizeProfile
        config = {width=Get("width"), height=Get("height"), spacing=Get("spacing"),
            rangeOpacity=Get("rangeOpacity"),powerMode=Get("powerMode"),layout=Get("layout"),
            sizeProfile=module.Layout:SizeProfile()}
        if previousProfile~=config.sizeProfile then core.RefreshUIRaidSizeProfile() end
        config.perColumn=module.Layout:LiveRows(config.layout)
        config.stride=module.Layout:LiveStride(config.layout)
        Build()
        -- Initial/style setup still finishes all slots before activation.
        LayoutRows(true)
        if not self.active then
            self.active = true
            RuntimeEvents(true)
            -- Register with external click-cast addons only while enabled.
            ClickCastFrames = ClickCastFrames or {}
            for _, row in ipairs(self.rows) do
                ClickCastFrames[row.frame] = true
            end
            self.header:RegisterEvent("GROUP_ROSTER_UPDATE")
            self.header:RegisterEvent("UNIT_NAME_UPDATE")
        end
        module.Sorting:Enable()
        local wasVisible = self.header:IsVisible()
        self.header:Show()
        if wasVisible then
            -- Enter through the template's trusted attribute handler. Calling
            -- its Lua update directly would taint the shared sorting tables
            -- and a later native combat relayout could then be blocked.
            self.header:SetAttribute("blitz-layout", not self.header:GetAttribute("blitz-layout"))
        end
        -- Battleground Targets Forever: in a duel the header shows the player
        -- alone, grouped or not (set out of combat, with the rest of mounting).
        local duel = config.sizeProfile == "duel"
        if self.duelHeader ~= duel then
            self.duelHeader = duel
            self.header:SetAttribute("showSolo", duel)
            -- The header matches names as GetUnitName(unit, true) spells them.
            -- Solo it reads UnitName alone, in a party name-surname and in a
            -- raid the roster name: list each spelling of the player.
            local list
            if duel then
                local given, surname = UnitName("player")
                local names, seen = {}, {}
                local function Add(value)
                    if type(value) == "string" and value ~= "" and not seen[value] then
                        seen[value] = true
                        names[#names + 1] = value
                    end
                end
                Add(GetUnitName("player", true))
                Add(given)
                if type(surname) == "string" and surname ~= "" then
                    Add(given .. "-" .. surname)
                    Add(given .. " " .. surname)
                end
                list = table.concat(names, ",")
            end
            self.header:SetAttribute("nameList", list)
        end
        -- The trusted header includes the player and
        -- follows party/raid membership even when the roster changes in combat.
        RegisterStateDriver(self.root, "visibility", duel and "show" or "[group] show; hide")
        self.mounted=true
        self.visualRoot:SetShown(self.root:IsVisible())
        Positioning:SetActive(self.drag, true)
        if not module.NativeFrames:Update(true) then return end
        for _, row in ipairs(self.rows) do
            Listen(row, row.frame:IsVisible())
            -- Header/Show callbacks may already have painted this occupant
            -- with this pass's new settings. Other occupied rows still need
            -- their normal configuration repaint, even when identity matches.
            if row.listening and row.refreshedGeneration~=refreshGeneration then RefreshRow(row,true) end
        end
        Selection:Reconcile()
        RegenListening()
    else
        module.Sorting:Disable()
        self.header:UnregisterAllEvents()
        self.header:Hide()
        UnregisterStateDriver(self.root, "visibility") self.root:Hide()
        self.visualRoot:Hide()
        for _, row in ipairs(self.rows) do
            ClickCastFrames[row.frame] = nil
        end
        if not module.NativeFrames:Update(false) then return end
        self.mounted=nil
        config = nil
    end
end

function Runtime:UpdateReloadPrompt(instanceKind)
    module.ReloadPrompt:Update(self.configured or not self.instanceAllowed and self.mounted,
        self.instanceAllowed,instanceKind or module.Layout.instanceKind,self.mounted)
end

local previousReady = core.OnCoreReady
function core.OnCoreReady()
    if previousReady then previousReady() end
    if module.events then Runtime:Refresh() return end
    local events = CreateFrame("Frame")
    module.events = events
    for _,event in ipairs(CONTEXT_EVENTS) do events:RegisterEvent(event) end
    events:SetScript("OnEvent", function(_, event, name)
        if event=="GROUP_ROSTER_UPDATE" then
            -- A parked normal set can become an enabled forty-player set
            -- outdoors. Active rows already follow the trusted header event.
            if not Runtime.active then Runtime:Refresh() end
            return
        end
        if event=="PLAYER_ENTERING_WORLD" or event=="ZONE_CHANGED_NEW_AREA" then
            -- An ordinary zone notification in the same context needs no
            -- full row/layout pass. World entry retains its existing refresh.
            if event=="ZONE_CHANGED_NEW_AREA"
                and not Runtime.contextPending
                and core.IsRaidFrameBattlegroundAllowed()==Runtime.instanceAllowed then return end
            Runtime:Refresh()
            for _,row in ipairs(Runtime.rows) do QueueAuraVisibility(row) end
            return
        end
        if event == "PLAYER_REGEN_ENABLED" then
            if Runtime.pending then Runtime:Refresh() end
            if Runtime.pendingLayout then Runtime:RefreshGeometry({layout=true}) end
            if Runtime.pendingAuras then Runtime:RefreshAuras() end
            if Runtime.pendingRoleSort then Runtime:SortRoles() end
            return
        end
        if not Runtime.active then return end
        if event == "PLAYER_ROLES_ASSIGNED" then
            local changed=false
            for _, row in ipairs(Runtime.rows) do
                if row.listening then
                    local assigned=UnitGroupRolesAssignedEnum(row.unit)
                    local known=not (issecretvalue and issecretvalue(assigned)) and type(assigned)=="number"
                    if not known or assigned~=row.refreshedRole then
                        Role(row,assigned,true)
                        row.refreshedRole=known and assigned or nil
                        changed=true
                    end
                end
            end
            if changed then Runtime:SortRoles() end
        elseif event == "PLAYER_TARGET_CHANGED" then
            Selection:TargetChanged()
        elseif event == "ADDON_LOADED" then
            if name == "Blizzard_CompactRaidFrames" or name == "Blizzard_UnitFrame" then Runtime:Refresh() end
        end
    end)
    Runtime:Refresh()
end

local function CapacityContextChanged()
    if not module.events then return end
    local ready,reason=module.Layout:RefreshContext()
    if reason=="superseded" then return end
    if not ready or Runtime.contextPending or not Runtime.active or not config then Runtime:Refresh() return end
    local venue=Venues:ForProfile(module.Layout:SizeProfile())
    if venue~=Runtime.settingsVenue then Runtime:Refresh() else RequestLayout() end
end
local previousCapacity=core.OnBattlegroundCapacityChanged
function core.OnBattlegroundCapacityChanged(value)
    if previousCapacity then previousCapacity(value) end
    if core.battlegroundCapacity~=value then return end
    CapacityContextChanged()
end

local previousSession=core.OnEnvironmentSessionCommitted
function core.OnEnvironmentSessionCommitted(value)
    if previousSession then previousSession(value) end
    if core.environmentSession~=value then return end
    CapacityContextChanged()
end

function Runtime:RefreshColours(changes)
    if not self.active then return end
    local stale=false
    for _,row in ipairs(self.rows) do
        if not module.Auras:RefreshColours(row,changes) then stale=true end
        module.Objectives:RefreshColours(row,changes)
    end
    if stale then
        -- Keep the existing one-shot combat-end retry for inaccessible
        -- native buttons; the picker never rebuilds their feed in combat.
        self.pending=true
        module.events:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
end

local previousSettings = core.OnSettingsChanged
function core.OnSettingsChanged(generation, sections)
    if previousSettings then previousSettings(generation, sections) end
    -- Battleground Targets Forever: raid names follow the enemy targets' name size.
    local changed=core.GetChangedSettingPaths and core.GetChangedSettingPaths(sections)
    if changed then
        for path in pairs(changed) do
            if type(path)=="string" and path:match("^targets%.%a+%.enemy%.nameTextSize$") then
                Runtime:RefreshGeometry({size=true})
                break
            end
        end
    end
    if Venues:Sections(sections) then
        local rawPaths=core.GetChangedSettingPaths and core.GetChangedSettingPaths(sections)
        local paths=Venues:Relevant(rawPaths,Runtime.settingsVenue)
        if not rawPaths then module.Auras:InvalidateConfiguration() else
            local invalidated={}
            for path in pairs(rawPaths) do
                local original=Venues.originals[path] or path
                if original:match("^raidframes%.auras%.") or original:match("%.layout$") then
                    local venue=Venues:Owner(path)
                    if not invalidated[venue] then module.Auras:InvalidateConfiguration(venue) invalidated[venue]=true end
                end
            end
        end
        if paths and not next(paths) then return end
        if paths and next(paths)=="raidframes.common.performanceMode" and next(paths,"raidframes.common.performanceMode")==nil then
            -- A saved mode change never rebuilds rows or swaps a touched host.
            Runtime:UpdateReloadPrompt()
            return
        end
        local geometry=module.Samples:GeometryChanges(paths)
        if geometry then Runtime:RefreshGeometry(geometry) return end
        local colours=module.Samples:ColourChanges(paths)
        if colours then Runtime:RefreshColours(colours)
        else
            Runtime:Refresh()
        end
    end
end
