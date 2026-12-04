local _, private = ...

local Names=assert(private.NativeNames,"BlitzFramesTwoForeverBeta: Map requires the full-name owner")
local Map = {}
local modelEpoch, scanOperation = {}, nil
local unitOperations, unitReads = {}, {}
local SweepOwned, sweepOperation
local UpdateRosterPolicy, ClearRosterPolicy, DiscoverRoster, ApplyRosterSession
private.Map = Map
BlitzBetaCore.Map = Map

local NAMEPLATE_CAPACITY, GROUP_CAPACITY = 40, 40

-- Required native roster/unit reads, shared by this real-data owner.
Map.source = {
    UnitExists = function(unit) return UnitExists(unit) end,
    UnitIsPlayer = function(unit) return UnitIsPlayer(unit) end,
    Name = function(unit) return Names:PublicUnit(unit) end,
    ScoreCount = function() return GetNumBattlefieldScores() end,
    ScoreRow = function(index) return C_PvP.GetScoreInfo(index) end,
    RequestScores = function() RequestBattlefieldScoreData() end,
}

-- Entities: one record per player in the match, id stable for the match.
Map.entities = {}          -- id -> record
Map.entityByName = {}      -- exact full name -> record
Map.entityCount = 0
Map.rosterDiscoveryRevision=0
-- Units: the client's names for those players right now.
Map.entityByUnit = {}      -- unit -> record
Map.unitsByEntity = {}     -- record -> { unit = true, ... }
Map.unitCountByEntity = {} -- record -> integer

local listeners = { bind = {}, unbind = {}, entity = {}, reset = {}, role = {}, remove = {}, roster = {} }
function Map:OnBind(fn) listeners.bind[#listeners.bind+1] = fn end
function Map:OnRoster(fn) listeners.roster[#listeners.roster + 1] = fn end
function Map:OnRole(fn) listeners.role[#listeners.role + 1] = fn end

function Map:OnUnbind(fn) listeners.unbind[#listeners.unbind+1] = fn end
function Map:OnEntity(fn) listeners.entity[#listeners.entity + 1] = fn end
function Map:OnReset(fn) listeners.reset[#listeners.reset + 1] = fn end
function Map:OnRemove(fn) listeners.remove[#listeners.remove + 1] = fn end

local function Plain(value)
    return not issecretvalue(value)
end
-- Public unit tokens use allocation-free owned sequence numbers. Model/session
-- identity cancels reset or world changes; a read never cancels a pending write.
local function UnitOperation(unit)
    local version = unitOperations[unit]
    if version == nil then version = 1 else version = version + 1 end
    unitOperations[unit] = version
    return version, modelEpoch, private.environmentSession
end
local function MutationCurrent(unit, version, epoch, session)
    return unitOperations[unit] == version and modelEpoch == epoch and private.environmentSession == session
end
local function UnitRead(unit)
    local version = unitReads[unit]
    if version == nil then version = 1 else version = version + 1 end
    unitReads[unit] = version
    return version, modelEpoch, private.environmentSession, unitOperations[unit]
end
local function ReadCurrent(unit, version, epoch, session, mutation)
    return unitReads[unit] == version and unitOperations[unit] == mutation
        and modelEpoch == epoch and private.environmentSession == session
end

-------------------------------------------------------------------------------
-- Entities
-------------------------------------------------------------------------------
function Map:Reset()
    local operation = {}
    modelEpoch, scanOperation, unitOperations, unitReads = operation, nil, {}, {}
    for unit in pairs(self.entityByUnit) do self.entityByUnit[unit] = nil end
    for record in pairs(self.unitsByEntity) do self.unitsByEntity[record] = nil end
    for record in pairs(self.unitCountByEntity) do self.unitCountByEntity[record] = nil end
    for id in pairs(self.entities) do self.entities[id] = nil end
    for name in pairs(self.entityByName) do self.entityByName[name] = nil end
    self.entityCount = 0
    self.playerFaction = nil
    self.fullRosterProof=nil
    self.rosterDiscoveryRevision=self.rosterDiscoveryRevision+1
    ClearRosterPolicy()

    for index = 1, #listeners.reset do
        if modelEpoch ~= operation then break end
        listeners.reset[index]()

    end

    return modelEpoch == operation
end

-- Native scoreboard names remain whole. Exact unit/public keys are produced
-- by the same name owner; no bare-name association or realm normalization.
local function IsPlayerName(name,selfName)
    return selfName~=nil and name==selfName
end
function Map:EntityByName(name)
    return self.entityByName[name]
end

function Map:AddEntity(name, side, classToken)
    local epoch = modelEpoch
    assert(Names:IsPublicName(name),"BlitzFramesTwoForeverBeta: exact public roster name required")
    local record = self.entityByName[name]
    if record then
        if classToken and not record.classToken then
            record.classToken = classToken
        end
        return record, false
    end
    self.entityCount = self.entityCount + 1
    record = {
        id = self.entityCount, name = name,
        side = side, classToken = classToken,
    }
    self.entityByName[name] = record
    self.entities[record.id] = record
    self.unitsByEntity[record] = {}
    self.unitCountByEntity[record] = 0
    for index = 1, #listeners.entity do
        if modelEpoch ~= epoch or self.entities[record.id] ~= record then break end
        listeners.entity[index](record)
    end
    return record, true
end

-- One scan of the scoreboard adds anyone new and removes anyone gone: a
-- player missing from it has left. Only a whole answer removes: one that
-- lists us and whose every row reads (names turn secret as a match closes).
-- A partial, empty or unreadable one only adds. The roster is
-- polled, so most scans change nothing: the listeners hear only the
-- players whose native display role may have changed.
local function UnavailableRoster(self, Current)
    self.fullRosterProof=nil
    UpdateRosterPolicy()
    -- Retain identities for rendering, but revoke deductions based on a full
    -- current answer. Readers must hear failed answers as well as partial ones.
    for index = 1, #listeners.roster do
        if not Current() then return 0 end
        listeners.roster[index]()
    end
    return 0
end
local freeScans = {}
local function ScanScoreboardOwned(self, nativeAnswer, ParentCurrent, scratch)
    local source, epoch, session, operation = self.source, modelEpoch, private.environmentSession, {}
    scanOperation = operation
    local function Current()
        return scanOperation == operation and modelEpoch == epoch and self.source == source
            and private.environmentSession == session and ParentCurrent()
    end
    if not Current() then return 0, false end
    local changedRoles, seen = scratch.roles, scratch.seen
    local count = source.ScoreCount()
    if not Current() then return 0, false end
    if not Plain(count) or count==nil then
        return UnavailableRoster(self, Current)
    end
    assert(type(count)=="number" and count==count and count>=0 and count<math.huge and count%1==0,
        "BlitzFramesTwoForever: native scoreboard count must be a finite nonnegative integer")
    local playerFaction = self.playerFaction
    local selfName = source.Name("player")
    if not Current() then return 0, false end
    local initialRows
    if playerFaction == nil then
        -- Learn our faction from our own scoreboard row. An empty,
        -- filtered or unreadable answer cannot establish allegiance.
        -- Buffer this first answer so each native row is read only once.
        initialRows = {}
        for index = 1, count do
            local row = source.ScoreRow(index)
            if not Current() then return 0, false end
            initialRows[index] = row
            local fullName = row and row.name
            if playerFaction == nil and Plain(fullName) and type(fullName) == "string"
               and Plain(row.faction) and (row.faction == 0 or row.faction == 1) then
                if IsPlayerName(fullName, selfName) then playerFaction = row.faction end
            end
        end
        if not Plain(playerFaction) or (playerFaction ~= 0 and playerFaction ~= 1) then return UnavailableRoster(self, Current) end
        self.playerFaction = playerFaction
    end
    local listsUs, unreadable = false, false
    local friendlyCount,enemyCount,missingFriendly,missingEnemy=0,0,0,0
    local duplicate,invalidMembership=false,false
    local capacityRevision=private.battlegroundCapacityRevision
    local discoveryRevision=self.rosterDiscoveryRevision
    local roleWanted = BlitzBetaCore.Bars:Demand("role") or private.NameplateRolesLive()
    local added = 0
    for index = 1, count do
        local row
        if initialRows then row = initialRows[index] else row = source.ScoreRow(index) end
        if not Current() then return added, false end
        local fullName = row and row.name
        -- The cached roster can arrive before its faction fields on world
        -- entry. Unknown allegiance is not evidence that a player is enemy.
        if Plain(fullName) and type(fullName) == "string" and fullName ~= ""
           and Plain(row.faction) and type(row.faction) == "number" then
            local side = row.faction == playerFaction and "friendly" or "enemy"
            local record, new = self:AddEntity(fullName, side, Plain(row.classToken) and row.classToken or nil)
            if not Current() then return added, false end
            if seen[record] then duplicate=true else
                if side=="friendly" then friendlyCount=friendlyCount+1 else enemyCount=enemyCount+1 end
                if not Plain(record.classToken) or record.classToken==nil then
                    if side=="friendly" then missingFriendly=missingFriendly+1 else missingEnemy=missingEnemy+1 end
                end
            end
            if(row.faction~=0 and row.faction~=1)or record.side~=side then invalidMembership=true end
            if new then added = added + 1 end
            seen[record] = true
            if IsPlayerName(fullName, selfName) then listsUs = true end
            -- Display-only role, kept on the same named scoreboard record.
            -- Opaque values are passed intact to the texture selector.
            local roleAssigned, oldRole = nil, record.roleAssigned
            if roleWanted then roleAssigned = row.roleAssigned end
            if not (Plain(roleAssigned) and Plain(oldRole) and roleAssigned == oldRole) then
                record.roleAssigned = roleAssigned
                changedRoles[#changedRoles + 1] = record
            end
        else
            unreadable = true
        end
    end
    if listsUs and not unreadable then
        for id = 1, self.entityCount do
            local record = self.entities[id]
            if record and not seen[record] then self:RemoveEntity(record) end
            if not Current() then return added, false end
        end
    end
    if added > 0 then SweepOwned(self, Current) end
    if not Current() then return added, false end
    if #changedRoles > 0 then
        for index = 1, #listeners.role do
            listeners.role[index](changedRoles)
            if not Current() then return added, false end
        end
    end
    if nativeAnswer and listsUs and not unreadable and not duplicate and not invalidMembership
        and discoveryRevision==self.rosterDiscoveryRevision then
        self.fullRosterProof={domainID=session and session.domainID,epoch=session and session.sessionEpoch,
            instanceID=session and session.instanceID,capacityRevision=capacityRevision,
            friendly=friendlyCount,enemy=enemyCount,missingFriendly=missingFriendly,missingEnemy=missingEnemy}
    else self.fullRosterProof=nil end
    for index = 1, #listeners.roster do
        listeners.roster[index]()
        if not Current() then return added, false end
    end
    UpdateRosterPolicy()
    return added, true
end
local function ScanScoreboard(self, nativeAnswer, ParentCurrent)
    local scratch = table.remove(freeScans)
    if not scratch then scratch = {roles={},seen={}} end
    local added, complete = ScanScoreboardOwned(self, nativeAnswer, ParentCurrent, scratch)
    for i=#scratch.roles,1,-1 do scratch.roles[i]=nil end
    for record in pairs(scratch.seen) do scratch.seen[record]=nil end
    freeScans[#freeScans+1]=scratch

    return added,complete
end

local function OwnScan() return true end
function Map:ScanScoreboard(nativeAnswer)
    return BlitzBetaCore.Bars:UpdateRoster(ScanScoreboard, self, nativeAnswer, OwnScan)
end
-------------------------------------------------------------------------------
-- Units
-------------------------------------------------------------------------------
-- Which player does this unit name right now? Two reads, no write.
local function Resolve(self, unit, Current, version, epoch, session, mutation)
    local source = self.source
    local player = source.UnitIsPlayer(unit)
    if not Current(unit, version, epoch, session, mutation) then return nil end
    if not Plain(player) or player ~= true then return nil end
    local name = source.Name(unit)
    if not Current(unit, version, epoch, session, mutation) then return nil end
    if not Plain(name) or type(name) ~= "string" or name == ""  then
        return nil
    end
    local record=self:EntityByName(name)
    if record then return record end
    return nil,name
end
function Map:Resolve(unit)
    if not Plain(unit) or unit == nil then return nil end
    local version, epoch, session, mutation = UnitRead(unit)
    local record=Resolve(self, unit, ReadCurrent, version, epoch, session, mutation)
    return record
end

-- One BG acquisition owner; full current teams cancel its timers entirely.
local ROSTER_WAIT,ROSTER_EVERY=3,2
local function BG(session)return session and(session.venue=="battleground"or session.venue=="epicBattleground")end
local bgDomain,bgEpoch,bgInstance,bgVenue,bgReadyAt,bgEnded,bgRequestAt,bgRunning
local bgTimer,bgQueued,bgTimerToken,bgQueueToken=nil,nil,0,0
local function CancelTimer()
    bgTimerToken=bgTimerToken+1
    local timer=bgTimer;bgTimer=nil
    if timer then timer:Cancel()end
end
local function CancelQueued()
    bgQueueToken=bgQueueToken+1
    local timer=bgQueued;bgQueued=nil
    if timer then timer:Cancel()end
end
local function SameBG(session)
    return BG(session)and session.domainID==bgDomain and session.sessionEpoch==bgEpoch
        and session.instanceID==bgInstance and session.venue==bgVenue
end
-- All actual requests pass this boundary. The independent combat-drop request
-- remains immediate and subsumes only queued background work.
function Map:RequestScores()
    CancelQueued()
    if SameBG(private.environmentSession)and not bgEnded then bgRequestAt=GetTime()end
    self.source.RequestScores()
end
local function QueueBGRequest()
    if bgQueued or not Map.active or bgEnded or not SameBG(private.environmentSession)then return end
    local token=bgQueueToken
    local revision=private.battlegroundCapacityRevision
    local delay=bgRequestAt and math.max(0,bgRequestAt+ROSTER_EVERY-GetTime())or 0
    bgQueued=C_Timer.NewTimer(delay,function()
        if token~=bgQueueToken then return end
        bgQueued=nil
        if not Map.active or bgEnded or not SameBG(private.environmentSession)
            or revision~=private.battlegroundCapacityRevision then return end
        if Map.rosterRequestState~="FILLING"or InCombatLockdown()then return end
        Map:RequestScores()
    end)
end
local function ArmBG(delay)
    if bgTimer then return end
    local token=bgTimerToken
    bgTimer=C_Timer.NewTimer(delay,function()
        if token~=bgTimerToken then return end
        bgTimer=nil
        UpdateRosterPolicy()
        if Map.rosterRequestState=="FILLING"then QueueBGRequest() ArmBG(ROSTER_EVERY)end
    end)
end
ClearRosterPolicy=function()
    CancelTimer() CancelQueued()
    Map.rosterRequestState="OFF"
    Map.fullRosterProof=nil
    bgDomain,bgEpoch,bgInstance,bgVenue,bgReadyAt,bgEnded,bgRequestAt,bgRunning=nil,nil,nil,nil,nil,nil,nil,nil
end
local policySerial=0
UpdateRosterPolicy=function()
    policySerial=policySerial+1
    local serial=policySerial
    local session=private.environmentSession
    if not SameBG(session)or bgEnded or not Map.active
        or(session.phase~="entering"and session.phase~="running")then
        CancelTimer() CancelQueued() Map.rosterRequestState="OFF" return
    end
    local capacity,revision,completed=private.ReadBattlegroundCapacity()
    if completed then
        bgEnded=true
        CancelTimer() CancelQueued() Map.rosterRequestState="OFF" return
    end
    if capacity==nil then CancelTimer() CancelQueued() Map.rosterRequestState="PENDING_CAPACITY" return end
    local proof=Map.fullRosterProof
    local full=proof and proof.domainID==bgDomain and proof.epoch==bgEpoch
        and proof.instanceID==bgInstance and proof.capacityRevision==revision
        and proof.friendly==capacity and proof.enemy==capacity
    local ready=full and(proof.missingFriendly==0 or not BlitzBetaCore.Bars:Demand("bars","friendly"))
        and(proof.missingEnemy==0 or not BlitzBetaCore.Bars:Demand("bars","enemy"))
    if serial~=policySerial or not SameBG(private.environmentSession)or not Map.active or bgEnded
        or private.battlegroundCapacityRevision~=revision or Map.fullRosterProof~=proof then return end
    if ready then
        CancelTimer() CancelQueued() Map.rosterRequestState="SETTLED" return
    end
    local delay=bgReadyAt-GetTime()
    if delay>0 then
        Map.rosterRequestState="WAITING" ArmBG(delay)
    else
        local entering=Map.rosterRequestState~="FILLING"
        Map.rosterRequestState="FILLING"
        if entering then QueueBGRequest()end
        ArmBG(ROSTER_EVERY)
    end
end
DiscoverRoster=function()
    if not SameBG(private.environmentSession)or bgEnded then return end
    Map.fullRosterProof=nil
    Map.rosterDiscoveryRevision=Map.rosterDiscoveryRevision+1
    UpdateRosterPolicy()
    if Map.rosterRequestState=="FILLING"then QueueBGRequest()end
end
local previousCapacity=private.OnBattlegroundCapacityChanged
function private.OnBattlegroundCapacityChanged(value)
    if previousCapacity then previousCapacity(value)end
    if private.battlegroundCapacity~=value then return end
    Map.fullRosterProof=nil
    UpdateRosterPolicy()
end
ApplyRosterSession=function(value,recovery)
    if not BG(value)then
        if bgDomain~=nil then ClearRosterPolicy()end
        return
    end
    local running=value.phase=="running"
    local wasRunning=not recovery and bgRunning
    if not SameBG(value)then
        ClearRosterPolicy()
        bgDomain,bgEpoch,bgInstance,bgVenue=value.domainID,value.sessionEpoch,value.instanceID,value.venue
        bgReadyAt=GetTime()+(running and 0 or ROSTER_WAIT)
        bgEnded=false
    elseif wasRunning and not running then bgEnded=true end
    bgRunning=running
    UpdateRosterPolicy()
end
local previousSession=private.OnEnvironmentSessionCommitted
local sessionOperation
private.OnEnvironmentSessionCommitted=function(value)
    local operation={};sessionOperation=operation
    if previousSession then previousSession(value)end
    if sessionOperation~=operation or private.environmentSession~=value then return end
    ApplyRosterSession(value,false)
end

local function NotifyUnits(self, callbacks, record, unit, firstOrLast, epoch, units, bound)

    for index=1,#callbacks do
        if modelEpoch~=epoch or self.unitsByEntity[record]~=units
            or (self.entityByUnit[unit]==record)~=bound then break end
        callbacks[index](record, unit, firstOrLast)

    end

end
local function Attach(self, unit, record)
    local epoch,units=modelEpoch,self.unitsByEntity[record]
    self.entityByUnit[unit]=record
    units[unit]=true
    local count=self.unitCountByEntity[record]+1;self.unitCountByEntity[record]=count
    local first=count==1
    NotifyUnits(self,listeners.bind,record,unit,first,epoch,units,true)
end
local function Detach(self, unit, record)
    local epoch,units=modelEpoch,self.unitsByEntity[record]
    self.entityByUnit[unit]=nil
    units[unit]=nil
    local count=self.unitCountByEntity[record]-1;self.unitCountByEntity[record]=count
    local last=count==0
    NotifyUnits(self,listeners.unbind,record,unit,last,epoch,units,false)
end

-- The unit's own event said it changed: resolve and rewrite its binding.
function Map:Bind(unit)
    if self.active ~= true then return nil end
    local version, epoch, session = UnitOperation(unit)
    local record,missingName=Resolve(self, unit, MutationCurrent, version, epoch, session)
    if not MutationCurrent(unit, version, epoch, session) then return nil end
    if missingName then DiscoverRoster()end
    if not MutationCurrent(unit,version,epoch,session)then return nil end
    local current = self.entityByUnit[unit]
    if current == record then
        return record
    end
    if current then Detach(self, unit, current) end
    if not MutationCurrent(unit, version, epoch, session) then return nil end
    if record and self.entities[record.id] ~= record then record = nil end
    if record then Attach(self, unit, record) end
    return record
end

function Map:Unbind(unit)
    local version, epoch, session = UnitOperation(unit)
    local current = self.entityByUnit[unit]
    if current then Detach(self, unit, current) end
    return MutationCurrent(unit, version, epoch, session)
end

-- A player who left: their units let go, then the record. A player who
-- comes back is someone new, at the end of the arrival order.
function Map:RemoveEntity(record)
    local epoch, units = modelEpoch, self.unitsByEntity[record]
    if not units or self.entities[record.id] ~= record then return false end
    -- Withdraw identity before callbacks: an unbind listener cannot reacquire
    -- the retiring record, or make its successor lose the same-name lookup.
    self.entities[record.id] = nil
    self.entityByName[record.name] = nil

    for unit in pairs(units) do
        if modelEpoch ~= epoch or self.unitsByEntity[record] ~= units then

            return false
        end
        if self.entityByUnit[unit] == record then
            Detach(self, unit, record)

        end
    end
    if modelEpoch ~= epoch or self.unitsByEntity[record] ~= units then

        return false
    end
    self.unitsByEntity[record], self.unitCountByEntity[record] = nil, nil
    for index = 1, #listeners.remove do
        if modelEpoch ~= epoch then break end
        listeners.remove[index](record)

    end

    return modelEpoch == epoch
end

-- The verified read every effect uses: one UnitName, a pointer compare, and
-- a repair if the client recycled the unit without telling us.
function Map:EntityFor(unit)
    if not Plain(unit) or unit == nil then return nil end
    local version, epoch, session, mutation = UnitRead(unit)
    local record = self.entityByUnit[unit]
    if not record or self.entities[record.id] ~= record then return nil end
    local name = self.source.Name(unit)
    if not ReadCurrent(unit, version, epoch, session, mutation) or self.entityByUnit[unit] ~= record then return nil end
    -- A bound player's name turns secret as a match closes (health and power
    -- still tick on plates then): this read cannot verify, so it answers
    -- nothing and leaves the binding to the unit's own events.
    if name==nil then return nil end
    if name == record.name then return record end
    return self:Bind(unit)
end

-- Any unit that currently names the player, for reads that need one.
-- Deferred consumers can outlive a roster record; retirement has no unit.
function Map:AnyUnit(record)
    if self.entities[record.id] ~= record then return nil end
    return next(self.unitsByEntity[record])
end

function Map:UnitCount(record)
    return self.unitCountByEntity[record]
end

-------------------------------------------------------------------------------
-- Events and the safety sweep
-------------------------------------------------------------------------------
-- Owners whose target is a unit slot we track. Enemy nameplates changing
-- target are not our concern and do not touch the map.
local targetSlotByOwner = { player = "target", pet = "pettarget" }
-- Roster events verify these same public slots in the same order.
-- Share their construction with the target-event routing table.
local rosterUnits = {}
for index = 1, GROUP_CAPACITY do
    local owner = "raid" .. index
    local target = owner .. "target"
    targetSlotByOwner[owner] = target
    rosterUnits[#rosterUnits + 1] = owner
    rosterUnits[#rosterUnits + 1] = target
end
for index = 1, 4 do
    targetSlotByOwner["party" .. index] = "party" .. index .. "target"
end

-- Every slot the late-row pass walks, in a fixed array so it allocates nothing.
local sweepUnits = { "target", "focus", "pettarget" }
for index = 1, NAMEPLATE_CAPACITY do sweepUnits[#sweepUnits + 1] = "nameplate" .. index end
for index = 1, GROUP_CAPACITY do sweepUnits[#sweepUnits + 1] = "raid" .. index .. "target" end
-- An arena team is a party: what party1-4 target before the gates open (team targeting).
for index = 1, 4 do sweepUnits[#sweepUnits + 1] = "party" .. index .. "target" end
-- Friendlies are named by their own raid unit, which only changes with the roster.
for index = 1, GROUP_CAPACITY do sweepUnits[#sweepUnits + 1] = "raid" .. index end

SweepOwned = function(self, ParentCurrent)
    local source, epoch, session, operation = self.source, modelEpoch, private.environmentSession, {}
    sweepOperation = operation
    local function Current()
        return sweepOperation == operation and modelEpoch == epoch and self.source == source
            and private.environmentSession == session and ParentCurrent()
    end
    local repaired = 0
    for index = 1, #sweepUnits do
        if not Current() then return repaired end
        local unit = sweepUnits[index]
        local mutation = unitOperations[unit]
        local exists = source.UnitExists(unit)
        if not Current() then return repaired end
        if unitOperations[unit] == mutation then
            if Plain(exists) and exists == true then
                local record = self.entityByUnit[unit]
                if not record then
                    if self:Bind(unit) then repaired = repaired + 1 end
                else
                    local name = source.Name(unit)
                    if not Current() then return repaired end
                    if unitOperations[unit] == mutation and self.entityByUnit[unit] == record
                        and name~=nil and name ~= record.name then
                        self:Bind(unit)
                        repaired = repaired + 1
                    end
                end
            elseif self.entityByUnit[unit] then
                self:Unbind(unit)
                repaired = repaired + 1
            end
        end
    end
    return repaired
end
function Map:Sweep() return SweepOwned(self, OwnScan) end

local rosterEventOperation

function Map:HandleEvent(event, unit)
    if event ~= "PLAYER_ENTERING_WORLD" and self.active ~= true then return end
    if event == "NAME_PLATE_UNIT_ADDED" then
        if Plain(unit) and type(unit) == "string" then self:Bind(unit) end
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        if Plain(unit) and type(unit) == "string" then self:Unbind(unit) end
    elseif event == "UNIT_TARGET" then
        local slot = Plain(unit) and type(unit) == "string" and targetSlotByOwner[unit]
        if slot then self:Bind(slot) end
    elseif event == "PLAYER_TARGET_CHANGED" then
        self:Bind("target")
    elseif event == "PLAYER_FOCUS_CHANGED" then
        self:Bind("focus")
    elseif event == "GROUP_ROSTER_UPDATE" then
        local operation, epoch, session = {}, modelEpoch, private.environmentSession
        rosterEventOperation = operation
        for index = 1, #rosterUnits do
            if rosterEventOperation ~= operation or modelEpoch ~= epoch
                or private.environmentSession ~= session or self.active ~= true then break end
            self:Bind(rosterUnits[index])
        end
        if rosterEventOperation==operation and modelEpoch==epoch and private.environmentSession==session then DiscoverRoster()end
    elseif event == "UPDATE_BATTLEFIELD_SCORE" then
        self:ScanScoreboard(true)
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- Refresh the normal scoreboard when protected roster changes can commit.
        if BG(private.environmentSession) then self:RequestScores() end
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- No request here: arriving in a match schedules its own (above),
        -- clear of the join race.
        -- Reset precedes the owned first-world secure restoration. A later
        -- independent reset must not erase those restored bars.
        if self:Reset() == false then return end
        self.afterWorldReset()
        if private.environmentSession then ApplyRosterSession(private.environmentSession,true)end
    end
end

local frame = CreateFrame("Frame", "BlitzFramesTwoBetaMap")
Map.frame = frame
-- World entry always (the reset, and the wake-up path); the rest collects,
-- and is registered only while something needs the map.
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
local COLLECT_EVENTS = {
    "UPDATE_BATTLEFIELD_SCORE", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
    "UNIT_TARGET", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED",
    "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED",
}

-- The hub's gate (Workshop/collection-gating-map.md). Map.demand, set by the
-- layer above (Targets/Bars.lua), answers whether any bars or nameplate
-- feature needs players. The post-TOC demand owner is required. Stopping
-- unregisters collection and lets go of every unit; the roster schedule's
-- asks are skipped. Starting registers again and seeds at once -- asks for
-- the roster in a match and binds the units already there -- because
-- re-enabling fires no events for them. Authored samples do not use this owner.
local demandOperation, demandQuery, demandApplying, demandApplyingSession, demandDirty
local function RetireUnits(self, Current)
    local held = {}
    for unit, record in pairs(self.entityByUnit) do held[#held+1]={unit,record} end

    for _, pair in ipairs(held) do
        if not Current() then break end
        if self.entityByUnit[pair[1]] == pair[2] then
            self.Unbind(self, pair[1])

        end
    end

end
function Map:RefreshDemand()
    local query, session = {}, private.environmentSession
    demandQuery = query
    assert(type(self.demand) == "function", "BlitzFramesTwo Beta: map demand owner is required")
    local on = self.demand()
    if demandQuery ~= query or private.environmentSession ~= session then return end
    assert(type(on) == "boolean", "BlitzFramesTwo Beta: map demand must be boolean")
    if not demandDirty and on == self.active and (not demandApplying or demandApplyingSession == session) then UpdateRosterPolicy() return end
    if demandApplying and on == self.active and demandApplyingSession == session then return end
    local operation = {}; demandOperation = operation
    demandApplying, demandApplyingSession, demandDirty = true, session, true
    local function Current() return demandOperation == operation and private.environmentSession == session end
    self.active = on
    -- Collection retirement invalidates pending reads/writes before callbacks.
    if not on then
        modelEpoch,scanOperation,unitOperations,unitReads={},nil,{},{}
        self.fullRosterProof=nil
    end
    UpdateRosterPolicy()
    do (function()
        if not on then
            RetireUnits(self, Current)
        end
        for index = 1, #COLLECT_EVENTS do
            if not Current() then return end
            if on then frame:RegisterEvent(COLLECT_EVENTS[index]) else frame:UnregisterEvent(COLLECT_EVENTS[index]) end
            if not Current() then return end
        end
        if on then
            if BG(session)then DiscoverRoster()end
            if not Current() then return end
            self:Sweep()
        end
    end)() end

    if Current() then demandApplying, demandApplyingSession, demandDirty = false, nil, false end
end

-- At load the map collects (nothing is known yet, so nothing to seed); the
-- first demand check comes at core ready.
Map.active = true
for index = 1, #COLLECT_EVENTS do frame:RegisterEvent(COLLECT_EVENTS[index]) end
frame:SetScript("OnEvent", function(_, event, unit)
    Map:HandleEvent(event, unit)
end)