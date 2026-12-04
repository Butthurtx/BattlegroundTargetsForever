local _, private = ...
local Map = BlitzBetaCore.Map
local Auras = private.PlateAuras
local Plates = {}
BlitzBetaCore.Plates = Plates

local values = setmetatable({}, { __index = function(_, path) return private.GetNameplateSetting(path) end })
local views={}
local function RootVenue(root)return root.nameplateSettingsVenue or private.NameplateSettingsVenue()end
local function RootView(root)
    local venue=RootVenue(root)
    if not views[venue] then views[venue]={values=private.NameplateSettingsValues(venue)} end
    return views[venue]
end
local TEAM_FIELDS = { "class1", "class2", "class3", "class4", "class5", "class6", "class7", "class8" }
local POOL_SIZE = 40
local PREPARATION_KEY = "nameplates.aura-pool"
local overlays = {}
local free = {}          -- overlays not on a plate
local byUnit = {}        -- unit -> overlay (live players and showcase plates)
local byRecord = {}      -- record -> overlay (a player has at most one plate)
local samples = {}       -- sample plate frame -> overlay (preview)
local built = 0
local restylePending = false
local preparationRevision = 1
local preparationPending = false
local preparationAdmission, preparationOwner
local worldAdmission
local worldEntrySeed
local showcase           -- the showcase record while test mode runs
local shortcutBound
local WORLD_RECORD = {} -- resolved to a distinct, retained record on each overlay
local WORLD_NPC_RECORD = {}
local worldWatching, worldLeaving = false, false
local worldEventsDirty=false
local worldFrame = CreateFrame("Frame", "BlitzFramesTwoBetaOpenWorldPlateAuras")
local WORLD_EVENTS = { "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "UNIT_FACTION" }
local SyncWorld, Associate
local nativeIntents = {}

local function IsPlate(unit)
    return not issecretvalue(unit) and type(unit) == "string"
        and string.find(unit, "^nameplate%d+$") ~= nil
end

assert(type(issecretvalue) == "function" and C_NamePlate
    and type(C_NamePlate.GetNamePlateForUnit) == "function"
    and type(UnitExists) == "function" and type(UnitCanAttack) == "function"
    and type(UnitIsPlayer) == "function" and C_Timer and type(C_Timer.After) == "function",
    "BlitzFramesTwo Beta: native nameplate and eligibility APIs are required")
local function Readable(object)
    if object == nil then return false end
    assert(type(object.IsForbidden) == "function",
        "BlitzFramesTwo Beta: native plate regions require IsForbidden")
    return object:IsForbidden() == false
end

local function NativeHealth(unit, current)
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not current() or not Readable(plate) or not current() then return nil end
    local uf = plate.UnitFrame
    if not Readable(uf) or not current() then return nil end
    local container = uf.HealthBarsContainer
    if not Readable(container) or not current() then return nil end
    local health = container.healthBar
    if Readable(health) and current() then return plate, health end
    return nil
end

local function ConfigureWidgets(root)
    local venue=RootVenue(root)
    if root.plateWidgetRevision==preparationRevision and root.plateWidgetVenue==venue then return end
    local lease = root.mountLease
    private.LayoutPlateWidgets(root,RootView(root))
    if root.mountLease ~= lease then return end
    root.plateWidgetRevision,root.plateWidgetVenue=preparationRevision,venue
end

local function NewOverlay(allocationOnly)
    built = built + 1
    local root = CreateFrame("Frame", "BlitzFramesTwoBetaPlate" .. built, UIParent)
    root:SetSize(1, 1)
    root:Hide()
    root:EnableMouse(false)
    private.PreparePlateWidgets(root)
    if not allocationOnly then ConfigureWidgets(root) end
    overlays[built] = root
    return root
end

local function PreparationCurrent(token)
    return token~=nil and preparationAdmission==token
        and token==worldAdmission and token.session==private.environmentSession
        and token.generation==private.settingsSnapshotGeneration
        and token.venue==private.NameplateSettingsVenue()
end

local function Prepare(root)
    local authored=root.nameplateSettingsVenue~=nil
    local admission=preparationAdmission
    if not authored and not PreparationCurrent(admission) then
        preparationPending=true
        return false,"pending_context"
    end
    local needsDispellable = (values["nameplates.common.dispellable.enabled"] == true
        or private.DispellableShortcutBound()) and not Auras:Built(root, "dispellable")
    if root.plateAuraRevision == preparationRevision and not needsDispellable then
        -- A sample can use another venue without changing native aura styles.
        ConfigureWidgets(root)
        return true
    end
    local prepared,reason=Auras:Prepare(root)
    if not authored and not PreparationCurrent(admission) then return false,"superseded" end
    if not prepared then
        assert(reason=="superseded","BlitzFramesTwo Beta: plate preparation must report its owner")
        return false,reason
    end
    ConfigureWidgets(root)
    if Auras:Restyle(root) then root.plateAuraRevision = preparationRevision
    else restylePending=true end
    return true
end

-- Own ADDON_LOADED supplies only validated saved aura preferences. No live
-- nameplate, committed settings, unit binding or CVar mutation is involved.
function private.PrepareNameplatePool()
    if built > 0 then return built, "retained" end
    local initial, recipes = Auras:InitialPreparation()
    if not initial then
        preparationPending=recipes=="pending_context"
        return 0, recipes
    end
    while built < POOL_SIZE do
        local root = NewOverlay(true)
        free[#free + 1] = root
        local prepared,reason=Auras:Prepare(root,initial,recipes)
        if not prepared then
            assert(reason=="superseded","BlitzFramesTwo Beta: initial plate preparation must report its owner")
            return built,reason
        end
    end
    return built,"ADDON_LOADED"
end

-- Unused overlays are prepared here; occupied ones can reserve the shortcut's
-- disabled category. Attach completes needed work without waiting for a job.
local function QueuePreparation()
    if not (Auras:Wanted() or private.DispellableShortcutBound()) then
        preparationOwner=nil
        preparationPending=false
        private.CancelPreparation(PREPARATION_KEY)
        return
    end
    local admission=preparationAdmission
    if not PreparationCurrent(admission) then
        preparationOwner=nil
        preparationPending=true
        private.CancelPreparation(PREPARATION_KEY)
        return
    end
    local owner={}
    preparationOwner=owner
    preparationPending=false
    local function Current()return preparationOwner==owner and PreparationCurrent(admission)end
    local index = 1
    private.QueuePreparation(PREPARATION_KEY, function()
        if not Current() then
            if preparationOwner==owner then preparationOwner=nil preparationPending=true end
            return true
        end
        local root = overlays[index]
        if not root then
            root = NewOverlay(true)
            free[#free + 1] = root
        end
        if not Current() then return true end
        if not root.record then Prepare(root)
        elseif root.unit and root.record ~= showcase and private.DispellableShortcutBound()
            and not Auras:Built(root, "dispellable") then
            Prepare(root)
        end
        if not Current() then return true end
        index = index + 1
        local finished=index>POOL_SIZE
        if finished then
            preparationOwner=nil
            private.SyncNativeAuraCVars()
        end
        return finished
    end)
end

local function DrawTeam(record, root)
    local team
    local mode=RootView(root).values["nameplates.common.teamTargeting.mode"]
    if mode=="team"then
        team=BlitzBetaCore.TeamTargets:Team(record)
    end
    local classes = {}
    for index = 1, 8 do classes[index] = team and team[TEAM_FIELDS[index]] or nil end
    private.DrawPlateTeamTargeting(root, team and classes or nil)
    if mode=="enemy"or root.targetIndicatorEvents and root.targetIndicatorEvents.state then
        private.PlateTargetIndicator:Refresh(root)
    end
end

-- Every overlay drawing a record: one for a player, many for the showcase.
function Plates:EachOverlay(record, fn)
    local root = byRecord[record]
    if root then fn(root) return end
    if record ~= showcase and not record.showcase then return end
    for _, held in pairs(byUnit) do
        if held.record == record then fn(held) end
    end
    for _, held in pairs(samples) do
        if held.record == record then fn(held) end
    end
end

-- The objective a carrier holds (Effects/Objectives.lua), in a battleground;
-- the showcase and the preview's sample show the Horde flag at 4 stacks.
local SHOWCASE_OBJECTIVE, SHOWCASE_STACKS = 0, 4
local function DrawObjective(record, root)
    local venue=RootVenue(root)
    if venue~="battleground" then private.DrawPlateObjective(root,nil,nil) return end
    local classification, stacks
    if record.showcase or record == showcase then
        classification, stacks = SHOWCASE_OBJECTIVE, SHOWCASE_STACKS
    elseif private.NameplateObjectivesLive() then
        classification, stacks = BlitzBetaCore.Objectives:Carrier(record)
    end
    private.DrawPlateObjective(root, classification, stacks)
end
function Plates:DrawObjective(record)
    self:EachOverlay(record, function(root) DrawObjective(record, root) end)
end

function Plates:DrawTeam(record)
    self:EachOverlay(record, function(root) DrawTeam(record, root) end)
end

-- A free overlay, or a new one while the pool is under its cap.
local function Take()
    local root = table.remove(free)
    if root then
    elseif built < POOL_SIZE then
        root = NewOverlay()
    else
        return nil
    end
    local nativeLease = {active=true}; root.nativeLease = nativeLease
    local lease = {active=true, kind="live", nativeLease=nativeLease}; root.mountLease = lease
    local fontLease = private.BeginPlateWidgetText(root)

    if root.mountLease ~= lease then return nil end
    lease.fontLease = fontLease
    return root
end
local function Mounted(root, lease)
    if not lease or root.mountLease ~= lease or lease.active ~= true
        or root.nativeLease ~= lease.nativeLease or lease.nativeLease.active ~= true then return false end
    if lease.kind == "live" then return true end
    assert(lease.kind == "sample" and type(lease.isCurrent) == "function",
        "BlitzFramesTwo Beta: sample attachment requires its intent owner")
    local current = lease.isCurrent()
    assert(not issecretvalue(current) and type(current) == "boolean",
        "BlitzFramesTwo Beta: sample owner must return a public boolean")
    return current
end

function Plates:Attachment(root)
    local lease = root.mountLease
    if Mounted(root, lease) then return lease end
end
function Plates:IsCurrent(root, lease) return Mounted(root, lease) end

function Plates:OverlayFor(record) return byRecord[record] end
function Plates:OverlayForUnit(unit) return byUnit[unit] end
function Plates:OverlayForSample(plate) return samples[plate] end

Plates.listeners = { attach = {}, detach = {} }
function Plates:OnAttach(fn)
    local index = #self.listeners.attach + 1
    self.listeners.attach[index] = fn
end
function Plates:OnDetach(fn)
    local index = #self.listeners.detach + 1
    self.listeners.detach[index] = fn
end

local function Mount(root, plate, health, record, lease, current)
    if not current() then return false end
    root.record = record
    lease.mounted = true
    root:SetParent(plate)
    if not current() then return false end
    root:ClearAllPoints()
    if not current() then return false end
    root:SetAllPoints(health)
    if not current() then return false end
    local level=health:GetFrameLevel()
    if not current() then return false end
    root:SetFrameLevel(level+10)
    if not current() then return false end
    private.LayoutPlateHeader(root,true)
    if not current() then return false end
    if not private.ActivatePlateWidgetText(root,lease.fontLease) then return false end
    if not current() then return false end
    root:Show()
    return current()
end

local function Unmount(root)
    local nativeLease = root.nativeLease
    if not nativeLease or nativeLease.retiring then return end
    nativeLease.active = false
    if root.associationBusy then
        root.pendingPhysicalRelease = true
        return
    end
    nativeLease.retiring = true
    local old = root.mountLease
    old.active = false
    root.nativeLease=nil
    local retirement = {}; root.mountLease = retirement
    local record = root.record

    local function Run(fn, ...)
        if root.mountLease ~= retirement then return end
        fn(...)

    end
    if old.kind=="sample"then
        Run(old.samplePlate.RevokeMaterials,old.samplePlate,old)
    end
    -- Every font loses authority before a detach listener or native cleanup.
    Run(private.SuspendPlateWidgetText, root)
    if old.kind=="sample"then Run(private.StatusBarMaterials.FlushRetirements,private.StatusBarMaterials)end
    Run(root.Hide, root)
    if old.mounted then
        for index = 1, #Plates.listeners.detach do
            Run(Plates.listeners.detach[index], record, root)
        end
    end
    Run(Auras.Detach, Auras, root)
    Run(private.PlateAuraSamples.Detach, private.PlateAuraSamples, root)
    Run(private.HidePlateWidgets, root)
    if root.mountLease == retirement then
        Run(root.ClearAllPoints, root)
        Run(root.SetParent, root, UIParent)
        if root.mountLease == retirement then
            root.unit, root.record, root.nameplateSettingsVenue = nil, nil, nil
            root.associationPending,root.pendingPhysicalRelease=nil,nil
            root.mountLease = nil
            free[#free + 1] = root
        end
    end

end

-- A real plate gets an overlay only while some nameplate feature is on
-- (auras, objectives and targeting under their headers): with
-- none, building and mounting one per plate was pure cost. The showcase
-- draws every element on eligible plates.
local function Wanted(record)
    return record == showcase or private.NameplateModuleEnabled(private.NameplateSettingsVenue())
end

local function Attach(record, unit, plate, health, current)
    if byUnit[unit] then
        return
    end
    if not current() then return end
    if not plate then
        return
    end
    if not Wanted(record) then return end
    local root = Take()
    if not root then
        return
    end
    local lease=root.mountLease
    local nativeLease=root.nativeLease
    nativeLease.preparing=true
    local complete = (function()
        if record == WORLD_RECORD or record == WORLD_NPC_RECORD then
            -- Aura containers need only the native unit token. Do not build an
            -- identity/scoreboard record or read a player's secret name.
            root.worldAuraRecord = root.worldAuraRecord or { worldAura=true, side="enemy" }
            root.worldAuraRecord.npc = record == WORLD_NPC_RECORD
            local associated = Map.entityByUnit[unit]
            record = not root.worldAuraRecord.npc and associated and associated.side=="enemy"
                and associated or root.worldAuraRecord
        end
        root.nativeLease.unit, root.nativeLease.plate = unit, plate
        root.nativeLease.health, root.nativeLease.npc = health, root.worldAuraRecord and root.worldAuraRecord.npc
        if not current() then return end
        root.nameplateSettingsVenue=record==showcase and private.PlateShowcase.venue or nil
        root.unit=unit
        byUnit[unit]=root
        local function Attached()
            return root.nativeLease==nativeLease and nativeLease.active
                and byUnit[unit]==root and Mounted(root,lease)
        end
        if not Mount(root,plate,health,record,lease,Attached) then return end
        if record ~= showcase then
            if not record.worldAura then byRecord[record] = root end
            local prepared,reason=Prepare(root)
            if not prepared then return reason end
            if not Mounted(root, lease) then return end
            Auras:Attach(root,unit)
            if not Mounted(root, lease) then return end
        else
            ConfigureWidgets(root)
            if not Mounted(root, lease) then return end
            private.PlateAuraSamples:Attach(root)
            if not Mounted(root, lease) then return end
        end
        DrawTeam(record, root)
        if not Mounted(root, lease) then return end
        DrawObjective(record, root)
        if not Mounted(root, lease) then return end
        for index = 1, #Plates.listeners.attach do
            Plates.listeners.attach[index](record, root)
            if not Mounted(root, lease) then return end
        end
        return true
    end)()
    nativeLease.preparing=false
    if complete==true or complete=="superseded" then
        if root.nativeLease==nativeLease and nativeLease.active and byUnit[unit]==root
            and record~=showcase then Associate(root,Map.entityByUnit[unit]) end
        return
    end

    if root.mountLease == lease and lease.active then
        if byUnit[unit] == root then byUnit[unit] = nil end
        if byRecord[record] == root then byRecord[record] = nil end
        Unmount(root)
    end

end

local function Detach(unit)
    local revocation={};nativeIntents[unit]=revocation
    local root=byUnit[unit]
    if not root then return revocation end
    byUnit[unit] = nil
    if root.record and byRecord[root.record] == root then byRecord[root.record] = nil end
    Unmount(root)
    return revocation
end

-- Association changes are a finite synchronous transaction. While old extras
-- retire, reentrant requests replace one pending desired association; they may
-- revoke the old presentation but cannot publish a successor into its cleanup.
Associate = function(root, record)
    local nativeLease = root.nativeLease
    if not nativeLease or not nativeLease.active or (showcase and root.record==showcase) then return end
    if nativeLease.npc or not record or record.side~="enemy" then record=root.worldAuraRecord end
    if root.record==record and Mounted(root,root.mountLease) and not root.associationBusy then
        root.associationPending=nil
        return
    end
    root.associationPending={record=record}
    if nativeLease.preparing then return end
    if root.associationBusy then
        root.mountLease.active=false
        return
    end
    root.associationBusy=true
    do (function()
        while root.associationPending and root.nativeLease==nativeLease and nativeLease.active do
            local desired=root.associationPending.record
            root.associationPending=nil
            if root.record~=desired or not Mounted(root,root.mountLease) then
                local old,previous=root.mountLease,root.record
                old.active=false
                local retirement={};root.mountLease=retirement
                if byRecord[previous]==root then byRecord[previous]=nil end
                private.SuspendPlateWidgetText(root)
                if old.mounted then
                    for index=1,#Plates.listeners.detach do Plates.listeners.detach[index](previous,root) end
                end
                private.ClearPlateWidgets(root)
                if root.nativeLease~=nativeLease or not nativeLease.active then break end
                -- A request delivered during retirement is newer than desired.
                if root.associationPending then
                    desired=root.associationPending.record;root.associationPending=nil
                end
                local lease={active=true,kind="live",nativeLease=nativeLease}
                root.mountLease=lease
                lease.fontLease=private.BeginPlateWidgetText(root)
                if not Mounted(root,lease) then break end
                root.record=desired
                if not desired.worldAura then byRecord[desired]=root end
                ConfigureWidgets(root)
                local function Attached()return Mounted(root,lease)end
                if Attached() and Mount(root,nativeLease.plate,nativeLease.health,desired,lease,Attached) then
                    Auras:Attach(root,root.unit)
                    if not Attached() then break end
                    DrawTeam(desired,root)
                    if Mounted(root,lease) then DrawObjective(desired,root) end
                    for index=1,#Plates.listeners.attach do
                        if not Mounted(root,lease) then break end
                        Plates.listeners.attach[index](desired,root)
                    end
                end
            end
        end
    end)() end
    root.associationBusy=false
    local pendingRelease=root.pendingPhysicalRelease
    root.pendingPhysicalRelease=nil

    if pendingRelease then Unmount(root) end
end

local function PublicTrue(value)
    return not issecretvalue(value) and value == true
end

local function UpdateWorld(unit, added)
    if not IsPlate(unit) then return end
    local intent,session,generation,admission={},private.environmentSession,private.settingsSnapshotGeneration,worldAdmission
    nativeIntents[unit]=intent
    local function Current()
        return nativeIntents[unit]==intent and private.environmentSession==session
            and private.settingsSnapshotGeneration==generation
            and worldAdmission==admission
    end
    local root=byUnit[unit]
    local ownedNative=root and root.nativeLease
    do (function()
    local exists=UnitExists(unit)
    if not Current() then return end
    local marker,plate,health
    if worldWatching and not worldEventsDirty and PublicTrue(exists) then
        local attackable=UnitCanAttack("player",unit)
        if not Current() then return end
        if PublicTrue(attackable) then
            local player=UnitIsPlayer(unit)
            if not Current() then return end
            if not issecretvalue(player) then
                if player==true then marker=WORLD_RECORD
                elseif player==false and private.NameplateAuraDemand() then marker=WORLD_NPC_RECORD end
            end
        end
        if marker then plate,health=NativeHealth(unit,Current) end
        if not Current() then return end
        if not plate then marker=nil end
    end
    if root and root.record~=showcase and (not marker or added
        or root.nativeLease.plate~=plate or root.nativeLease.npc~=(marker==WORLD_NPC_RECORD)) then
        local revocation=Detach(unit)
        if nativeIntents[unit]~=revocation then return end
        nativeIntents[unit]=intent
        root=nil;
    end
    if not Current() then return end
    if marker and not root then
        Attach(marker,unit,plate,health,Current)
        root=byUnit[unit];ownedNative=root and root.nativeLease
    end
    if not Current() then return end
    if root and root.record~=showcase then
        Associate(root,Map.entityByUnit[unit])
        if Current() and root.nativeLease and root.nativeLease.active and not root.nativeLease.preparing then
            -- Session refresh replaces only binding context, not SetUnit when
            -- the native token lifetime is unchanged.
            Auras:Attach(root,unit)
        end
    end
    end)() end

end

SyncWorld = function(seed)
    if not private.ready then return end
    local admission={session=private.environmentSession,generation=private.settingsSnapshotGeneration}
    worldAdmission=admission
    if preparationOwner~=nil then preparationOwner=nil preparationPending=true end
    -- Same public instance reader as raid frames, only at context/settings
    -- boundaries. Common-feature gates below read this cached boolean.
    local allowed, kind = private.IsRaidFrameInstanceAllowed()
    if worldAdmission~=admission then return end
    local venue=private.ReadNameplatePreparationVenue()
    if worldAdmission~=admission then return end
    if venue~=nil and venue==private.NameplateSettingsVenue() then
        admission.venue=venue
        preparationAdmission=admission
    else
        preparationAdmission=nil
        preparationOwner=nil
        preparationPending=true
        private.CancelPreparation(PREPARATION_KEY)
        if worldAdmission~=admission then return end
    end
    private.nameplateAuraOpenWorld = not worldLeaving and not showcase and kind == "none"
    local wanted = not worldLeaving and allowed==true and PreparationCurrent(admission) and not showcase
        and (private.NameplateAuraDemand() or private.NameplateLiveDemand() or private.NameplateEnemyTargetLive())
    if wanted ~= worldWatching or worldEventsDirty then
        worldWatching = wanted
        worldEventsDirty=true
        for _, event in ipairs(WORLD_EVENTS) do
            if wanted then worldFrame:RegisterEvent(event) else worldFrame:UnregisterEvent(event) end
            if worldAdmission~=admission then return end
        end
        worldEventsDirty=false
        seed = wanted
    end
    if not wanted then
        for unit, root in pairs(byUnit) do
            if worldAdmission~=admission then return end
            if root.record~=showcase then Detach(unit) end
        end
    elseif seed then
        -- Once when starting or returning to this context; subsequent work
        -- follows plate/reaction events, with no roster or update timer.
        for index = 1, POOL_SIZE do
            if worldAdmission~=admission then return end
            UpdateWorld("nameplate" .. index)
        end
    end
    if worldAdmission~=admission then return end
    private.SyncNativeAuraCVars()
    if worldAdmission==admission and preparationPending and PreparationCurrent(admission) then QueuePreparation() end
end

-- World-entry events can precede Blizzard's nameplate unit-frame setup on
-- reload. One owned pass on the next update sees that completed hierarchy.
-- It reads current settings/session and retains no old unit or aura payload.
local function QueueWorldEntrySeed()
    if worldLeaving or worldEntrySeed then return end
    local owner={}
    worldEntrySeed=owner
    C_Timer.After(0, function()
        if worldEntrySeed~=owner then return end
        worldEntrySeed=nil
        if not worldLeaving then SyncWorld(true) end
    end)

end

worldFrame:SetScript("OnEvent", function(_, event, unit)
    if not IsPlate(unit) then return end
    if event == "NAME_PLATE_UNIT_REMOVED" then
        local root = byUnit[unit]
        if root and root.record~=showcase then Detach(unit) end
    else UpdateWorld(unit, event == "NAME_PLATE_UNIT_ADDED") end
end)

-- The preview's sample plate: same overlay, no aura containers (they read
-- the client and there is no unit).
function Plates:AttachSample(plate, record, venue, isCurrent)
    assert(type(isCurrent)=="function", "BlitzFramesTwo Beta: sample intent owner is required")
    local wanted = isCurrent()
    assert(not issecretvalue(wanted) and type(wanted)=="boolean",
        "BlitzFramesTwo Beta: sample intent must return a public boolean")
    if not wanted then return nil end
    if samples[plate] then return samples[plate] end
    local root = Take()
    if not root then return nil end
    local lease = root.mountLease
    lease.kind, lease.isCurrent,lease.samplePlate = "sample", isCurrent,plate
    local result = (function()
        root.nameplateSettingsVenue=private.NameplateSettingsVenue(venue)
        ConfigureWidgets(root)
        if not Mounted(root, lease) then return nil end
        if not Mount(root,plate,plate.UnitFrame.healthBar,record,lease,
            function()return Mounted(root,lease)end) then return nil end
        samples[plate] = root
        private.PlateAuraSamples:Attach(root)
        if not Mounted(root, lease) then return nil end
        DrawTeam(record, root)
        if not Mounted(root, lease) then return nil end
        DrawObjective(record, root)
        if not Mounted(root, lease) then return nil end
        for index = 1, #Plates.listeners.attach do
            Plates.listeners.attach[index](record, root)
            if not Mounted(root, lease) then return nil end
        end
        plate:RefreshArt(private.facade.Settings:Get("core.shared.media.texture"))
        if not Mounted(root,lease)then return nil end
        if not plate:BeginMaterials(lease,function()return Mounted(root,lease)end)then return nil end
        if not Mounted(root,lease)then return nil end
        return root
    end)()
    if result then return result end

    if root.mountLease == lease and lease.active then
        if samples[plate] == root then samples[plate] = nil end
        Unmount(root)
    end

    return nil
end

function Plates:SuspendSamplePresentation(plate)
    local root=samples[plate]
    if not root then return end
    local lease=root.mountLease
    plate:RevokeMaterials(lease)
    private.SuspendPlateWidgetText(root)
    private.StatusBarMaterials.FlushRetirements(private.StatusBarMaterials)

end

function Plates:DetachSample(plate)
    local root = samples[plate]
    if not root then return end
    samples[plate] = nil
    Unmount(root)
end

-- Public identity affects extras only. Native presence owns the physical
-- root/aura binding, regardless of which event order supplies the association.
-- A later map bind can also retry a plate whose native hierarchy was not
-- ready on its added event; the same native eligibility checks still apply.
Map:OnBind(function(record,unit)
    if record.side=="enemy" and IsPlate(unit) then
        local root=byUnit[unit]
        if root then Associate(root,record)
        elseif worldWatching then UpdateWorld(unit) end
    end
end)
Map:OnUnbind(function(record,unit)
    local root=IsPlate(unit) and byUnit[unit]
    if root and root.record==record then Associate(root,nil) end
end)
Map:OnReset(function()
    for _,root in pairs(byUnit) do
        if root.record~=showcase then Associate(root,nil) end
    end
    SyncWorld(true)
end)

-- Aura buttons that could not be styled (aura information secret, see
-- Auras.lua SetStyle) keep the restyle pending for the next combat drop or
-- zone change.
local function Restyle()
    if InCombatLockdown() then restylePending = true return end
    local styled = true
    local function One(root, sample)
        local lease = root.mountLease
        if not Mounted(root, lease) then return end
        ConfigureWidgets(root)
        if not Mounted(root, lease) then return end
        if sample or root.record == showcase then private.PlateAuraSamples:Refresh(root)
        else
            local prepared=Prepare(root)
            if not prepared then styled=false return end
            if not Mounted(root, lease) then return end
            Auras:Attach(root,root.unit)
            if not Mounted(root,lease) then return end
            if root.auras and root.auras.stale then styled = false end
        end
        if not Mounted(root, lease) then return end
        local record = root.record
        DrawTeam(record, root)
        if not Mounted(root, lease) then return end
        DrawObjective(record, root)
    end
    for _, root in pairs(byUnit) do One(root, false) end
    for _, root in pairs(samples) do One(root, true) end
    restylePending = not styled
    QueuePreparation()
    private.SyncNativeAuraCVars()
end

-- A nameplate setting changed: the plates already up follow at once. Some
-- feature on: every enemy plate without an overlay gets one; none on: every
-- overlay but the showcase's comes off.
local function Reconcile()
    SyncWorld(true)
end

local previousSettings = private.OnSettingsChanged
private.OnSettingsChanged = function(generation, sections)
    local changed = not sections or sections["nameplates.common"] or sections["nameplates.epicBattleground"]
        or sections["core.shared"]
    local dispellableOnly = Auras:OnlyDispellableEnableChanged(sections)
    if changed and not dispellableOnly then preparationRevision = preparationRevision + 1 end
    if previousSettings then previousSettings(generation, sections) end
    if not sections or sections["nameplates.common"] or sections["nameplates.epicBattleground"]
       then
        Reconcile()
    else
        -- Every committed generation invalidates in-flight native work, even
        -- when this section needs no restyle or plate reseed.
        SyncWorld(false)
    end
    if dispellableOnly then
        for _, root in pairs(byUnit) do
            if root.record == showcase then private.PlateAuraSamples:Refresh(root)
            else Auras:SyncDispellable(root) end
        end
        for _, root in pairs(samples) do private.PlateAuraSamples:Refresh(root) end
        QueuePreparation()
    elseif changed then
        -- A shortcut and another option can share one commit. Apply the
        -- master immediately while the ordinary restyle still waits safely.
        local paths = private.GetChangedSettingPaths(sections)
        if paths and paths[private.NameplateSettingPath("nameplates.common.dispellable.enabled")] then
            for _, root in pairs(byUnit) do
                if root.record ~= showcase then Auras:SyncDispellable(root) end
            end
        end
        Restyle()
    end
end

-- UPDATE_BINDINGS already feeds core.bindings. Reserve only for people who
-- bind this shortcut; existing overlays get priority over the finite pool job.
local previousBindings = private.OnNativeBindingsChanged
private.OnNativeBindingsChanged = function()
    if previousBindings then previousBindings() end
    local bound = private.DispellableShortcutBound()
    if bound == shortcutBound then return end
    shortcutBound = bound
    if bound and not InCombatLockdown() then
        for _, root in pairs(byUnit) do
            if root.record ~= showcase and not Auras:Built(root, "dispellable") then Prepare(root) end
        end
    end
    QueuePreparation()
end

local previousReady = private.OnCoreReady
private.OnCoreReady = function()
    if previousReady then previousReady() end
    SyncWorld(true)
    QueuePreparation()
end

local lastSettingsVenue=private.NameplateSettingsVenue()
local previousSession = private.OnEnvironmentSessionCommitted
private.OnEnvironmentSessionCommitted = function(value)
    local venue=private.NameplateSettingsVenue(value)
    local changed=venue~=lastSettingsVenue
    if changed then
        lastSettingsVenue=venue preparationRevision=preparationRevision+1
        Auras:InvalidateSettingsVenue()
    end
    if previousSession then previousSession(value) end
    SyncWorld(true)
    if changed then Reconcile() Restyle() end
    if preparationPending then QueuePreparation() end
end

local frame = CreateFrame("Frame", "BlitzFramesTwoBetaPlates")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_LEAVING_WORLD")
frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")

-- Test Mode uses native reaction checks: its synthetic map cannot tell us
-- whether a real plate is friendly. Recheck a reused token or changed reaction
-- before keeping an overlay; the options preview has no native unit to check.
local function UpdateShowcase(unit)
    local intent,record={},showcase
    nativeIntents[unit]=intent
    local function Current()return nativeIntents[unit]==intent and showcase==record end
    local attackable=UnitCanAttack("player",unit)
    if not Current() then return end
    if PublicTrue(attackable) then
        local plate,health=NativeHealth(unit,Current)
        if Current() and plate then Attach(record,unit,plate,health,Current) end
    elseif byUnit[unit] and byUnit[unit].record==record then Detach(unit) end
end

-- Showcase on attackable real plates. Registered for plate and faction events
-- only while on; one pass over the nameplate units at start (the plate frames
-- carry no readable unit token on this client), then updates on those events.
function Plates:Showcase(record)
    if record == showcase then return end
    if showcase then
        frame:UnregisterEvent("NAME_PLATE_UNIT_ADDED")
        frame:UnregisterEvent("NAME_PLATE_UNIT_REMOVED")
        frame:UnregisterEvent("UNIT_FACTION")
        for unit, root in pairs(byUnit) do
            if root.record == showcase then Detach(unit) end
        end
    end
    showcase = record
    SyncWorld()
    if not record then return end
    frame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    frame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
    frame:RegisterEvent("UNIT_FACTION")
    for index = 1, POOL_SIZE do
        local unit = "nameplate" .. index
        if PublicTrue(UnitExists(unit)) then UpdateShowcase(unit) end
    end
end

frame:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_LEAVING_WORLD" then
        worldLeaving = true
        worldEntrySeed = nil
        SyncWorld()
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        worldLeaving = false
        SyncWorld(true)
        QueueWorldEntrySeed()
    elseif event == "ZONE_CHANGED_NEW_AREA" then SyncWorld(true) end
    if event == "NAME_PLATE_UNIT_ADDED" or event == "UNIT_FACTION" then
        if showcase and IsPlate(unit) then UpdateShowcase(unit) end
        return
    end
    if event == "NAME_PLATE_UNIT_REMOVED" then
        if byUnit[unit] and byUnit[unit].record == showcase then Detach(unit) end
        return
    end
    if restylePending then Restyle() end
    SyncWorld(true)
end)