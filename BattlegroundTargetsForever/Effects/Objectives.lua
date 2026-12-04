local _, private = ...
local Map = BlitzBetaCore.Map
local Bars = BlitzBetaCore.Bars
local Client = BlitzBetaCore.Client
local Clock=assert(private.Clock,"BlitzFramesTwoBeta: objectives require the native clock owner")
assert(type(issecretvalue)=="function","BlitzFramesTwoBeta: native secret contract is required")

local slotsByInstance = {
    -- Inherited WSG recipe; actual current token order remains a native gate.
    [489] = { [1] = 1, [2] = 0 },
    -- Every admitted native carrier position has the same neutral flag kind.
    -- This does not claim that all five positions have been observed here.
    [2997] = { [1] = 2, [2] = 2, [3] = 2, [4] = 2, [5] = 2 },
}
-- Fixed inherited WSG presentation interval, still native-pending. Darkspear
-- has no stack/clock recipe; never infer a pickup origin or EotS rules for it.
local stackIntervals = { [489] = 30 }
local CARRIER_UNITS = { "arena1", "arena2", "arena3", "arena4", "arena5" }

local carriers = {}       -- record -> { classification, stacks }
local modelRevision=0
local modelDomainID,modelSessionEpoch
local pendingDeadline
local listening,flagListening,worldEntered=false,false,false
local stackInterval
local Pace,ResetModel,CancelDeadline
local scanOperation,venueOperation
local scanGeneration=0

-- Icon consumers share this cache without requiring a target bar. The bars
-- keep theirs through Bars:SetIntel, which holds nothing without a bar.
local Objectives = {}
local changeListeners = {}
BlitzBetaCore.Objectives = Objectives
function Objectives:Carrier(record)
    local carrier = carriers[record]
    if carrier then return carrier.classification, carrier.stacks end
end
function Objectives:OnChange(fn) changeListeners[#changeListeners+1] = fn end
local function DrawPlates(record)
    local plates=assert(BlitzBetaCore.Plates,"BlitzFramesTwoBeta: objective plate display owner is required")
    local revision,carrier,scan=modelRevision,carriers[record],scanOperation
    local function Current()
        return modelRevision==revision and carriers[record]==carrier and scanOperation==scan
    end
    plates.DrawObjective(plates, record)

    for index=1,#changeListeners do
        if not Current() then break end
        changeListeners[index](record)

    end

end
local function ClearCarrier(record)
    if not carriers[record] then return false end
    local revision=modelRevision
    carriers[record] = nil
    Bars:SetIntel(record, "classification", nil)
    if modelRevision~=revision or carriers[record]~=nil then return true end
    Bars:SetIntel(record, "stacks", nil)
    if modelRevision~=revision or carriers[record]~=nil then return true end
    DrawPlates(record)
    return true
end
local instanceID, slots
local flagClock, SyncClock
local function PublicNumber(value)
    return not issecretvalue(value) and type(value)=="number"
        and value==value and math.abs(value)<math.huge
end
local function Now()
    local now=Client.GetTime()
    assert(PublicNumber(now),"BlitzFramesTwoBeta: objectives require public finite time")
    return now
end

-- Only this exact model generation may lose its pending work on failure.
-- Reentrant replacement epochs retain their own timer and original state.
local function CallModel(revision,fn,...)
    local generation,session,deadline=scanGeneration,private.environmentSession,pendingDeadline
    local a, b = fn(...)

    return a,b
end

local function ActiveSession(session)
    return session and (session.phase=="entering" or session.phase=="running")
        and session.venue=="battleground"
end
local function ModelCurrent()
    local session=private.environmentSession
    return ActiveSession(session) and session.domainID==modelDomainID
        and session.sessionEpoch==modelSessionEpoch
end

local function Venue()
    local session=private.environmentSession
    -- A native instance can arrive before its authoritative live session.
    -- Retain explicit reload intent until that real publication is usable.
    if not ActiveSession(session) then return nil end
    local domainID=session.domainID
    local sessionEpoch=session.sessionEpoch
    local operation,revision={},modelRevision
    venueOperation=operation
    local id=CallModel(revision,Client.InstanceID)
    if venueOperation~=operation or modelRevision~=revision
        or private.environmentSession~=session or session.domainID~=domainID
        or session.sessionEpoch~=sessionEpoch or not ActiveSession(session) then return nil end
    if issecretvalue(id) or id==nil then return nil end
    assert(PublicNumber(id) and id>=0 and id%1==0,"BlitzFramesTwoBeta: invalid native objective instance")
    local changed=id~=instanceID or domainID~=modelDomainID or sessionEpoch~=modelSessionEpoch
    if changed then
        local previousRevision=modelRevision
        ResetModel()
        if modelRevision~=previousRevision+1 or venueOperation~=operation
            or private.environmentSession~=session then return nil end
        modelDomainID,modelSessionEpoch=domainID,sessionEpoch
        instanceID=id
        slots=slotsByInstance[id]
        stackInterval=stackIntervals[id]
    end
    revision=modelRevision
    SyncClock()
    if modelRevision~=revision or venueOperation~=operation
        or private.environmentSession~=session then return nil end
    return revision
end

-- Compare against the same public boundary arithmetic used for scheduling.
-- This avoids rounding a decimal origin's exact boundary to the prior count.
local function CountAt(origin,interval,now)
    if origin==nil or interval==nil then return nil end
    assert(PublicNumber(origin) and origin<=now and PublicNumber(interval) and interval>0,
        "BlitzFramesTwoBeta: invalid objective clock origin/rate")
    local count=math.floor((now-origin)/interval)
    if now>=origin+(count+1)*interval then count=count+1 end
    if count>0 and now<origin+count*interval then count=count-1 end
    return count
end
local function Stacks(now)
    if stackInterval==nil then return nil end
    return CountAt(flagClock:ClockStart(),stackInterval,now)
end

local function PaintTick(revision,generation,session,now)
    local function Current()
        return modelRevision==revision and scanGeneration==generation
            and private.environmentSession==session and ModelCurrent()
    end
    if not Current() then return end
    for record,carrier in pairs(carriers) do
        local stacks=Stacks(now)
        Bars:SetIntel(record,"stacks",stacks)
        if not Current() then return end
        if carriers[record]==carrier and carrier.stacks~=stacks then
            carrier.stacks=stacks
            DrawPlates(record)
            if not Current() then return end
        end
    end
    Pace(now)
end
local function Tick()
    local revision,generation,session,deadline=modelRevision,scanGeneration,private.environmentSession,pendingDeadline
    do (function()
        if not ModelCurrent() then CancelDeadline() return end
        local now=Now()
        PaintTick(revision,generation,session,now)
    end)() end

end
flagClock=private.NewFlagClock(Tick)

function CancelDeadline()
    local retired=pendingDeadline
    pendingDeadline=nil
    if retired then retired.clock:Cancel() end
end

-- Publish the empty model before notifying renderers. A reentrant new epoch
-- can replace it without later writes from this retired owner.
function ResetModel()
    modelRevision=modelRevision+1
    scanOperation=nil
    local revision=modelRevision
    local retired=carriers
    carriers={}

    local function Cleanup(fn,...)
        fn(...)

    end
    instanceID,slots,stackInterval=nil,nil,nil
    modelDomainID,modelSessionEpoch=nil,nil
    Cleanup(CancelDeadline)
    if modelRevision==revision then Cleanup(flagClock.Stop,flagClock) end
    for record in pairs(retired) do
        if modelRevision~=revision then break end
        if not carriers[record] then
            Cleanup(Bars.SetIntel,Bars,record,"classification",nil)
            if modelRevision==revision and not carriers[record] then
                Cleanup(Bars.SetIntel,Bars,record,"stacks",nil)
            end
        end
        if modelRevision==revision then Cleanup(DrawPlates,record) end
    end

end

local function ScanObserved(operation,revision)
    local sourceSlots,sourceInterval=slots,stackInterval
    local function Current()
        return scanOperation==operation and modelRevision==revision and ModelCurrent()
            and slots==sourceSlots and stackInterval==sourceInterval
    end
    if not sourceSlots then Pace() return end
    local seen,confirmedFlags={},{}
    local function Boolean(value)
        if issecretvalue(value) or value==nil then return nil end
        assert(type(value)=="boolean","BlitzFramesTwoBeta: invalid native objective unit state")
        return value
    end
    -- Unknown player/carrier observations cannot prove absence. A readable
    -- positive holder still supplies its classification independently.
    local dead=Client.UnitIsDeadOrGhost("player")
    if not Current() then return end
    local whole=Boolean(dead)==false
    for ordinal=1,#CARRIER_UNITS do
        local classification=sourceSlots[ordinal]
        if classification~=nil then
            local unit=CARRIER_UNITS[ordinal]
            local exists=Client.UnitExists(unit)
            if not Current() then return end
            exists=Boolean(exists)
            if exists==nil then whole=false
            elseif exists then
                local record=Map:Resolve(unit)
                if not Current() then return end
                local carrierDead
                if record then
                    carrierDead=Client.UnitIsDeadOrGhost(unit)
                    if not Current() then return end
                    carrierDead=Boolean(carrierDead)
                    if carrierDead==nil then whole=false end
                end
                if record and carrierDead==true then
                    ClearCarrier(record)
                    if not Current() then return end
                elseif record then
                    seen[record]=true
                    if sourceInterval~=nil then confirmedFlags[classification]=record end
                    local carrier=carriers[record]
                    if not carrier then
                        carrier={classification=classification}
                        carriers[record]=carrier
                        Bars:SetIntel(record,"classification",classification)
                        if not Current() then return end
                        DrawPlates(record)
                        if not Current() then return end
                    elseif carrier.classification~=classification then
                        carrier.classification=classification
                        Bars:SetIntel(record,"classification",classification)
                        if not Current() then return end
                        DrawPlates(record)
                        if not Current() then return end
                    end
                else whole=false end
            end
        end
    end
    if not Current() then return end
    for record,carrier in pairs(carriers) do
        local replacement=confirmedFlags[carrier.classification]
        if not seen[record] and (whole or (replacement and replacement~=record)) then
            ClearCarrier(record)
            if not Current() then return end
        end
    end
    Tick()
end
local function Scan()
    scanGeneration=scanGeneration+1
    local generation=scanGeneration
    local revision=Venue()
    if revision==nil or scanGeneration~=generation then return end
    local operation={}
    scanOperation=operation
    CallModel(revision, ScanObserved, operation, revision)
    if scanOperation==operation then scanOperation=nil end

end

local frame = CreateFrame("Frame", "BlitzFramesTwoBetaObjectives")
local EVENTS = { "ARENA_OPPONENT_UPDATE", "UPDATE_BATTLEFIELD_SCORE" }
local FLAG_EVENTS = { "UPDATE_UI_WIDGET", "PVP_MATCH_STATE_CHANGED", "PVP_MATCH_ACTIVE", "PVP_MATCH_COMPLETE",
    "CHAT_MSG_BG_SYSTEM_ALLIANCE", "CHAT_MSG_BG_SYSTEM_HORDE" }
local reloadResume, worldToken
local ordinaryEvents={events=EVENTS,on=false,dirty=false,applying=false}
local flagEvents={events=FLAG_EVENTS,on=false,dirty=false,applying=false}

-- Logical delivery is withdrawn before a fallible native registration pass.
-- A refused removal remains dirty until the next genuine refresh. Reentrant
-- replacements own their own pass; the retired loop never continues over it.
local function Subscriptions(owner,on,withdraw)
    local session=private.environmentSession
    local domain,epoch=session and session.domainID,session and session.sessionEpoch
    if owner.on==on and (not owner.dirty or owner.applying
        and owner.session==session and owner.domain==domain and owner.epoch==epoch) then return true,owner.on and not owner.dirty end
    local operation={}
    owner.operation,owner.on,owner.dirty,owner.applying=operation,on,true,true
    owner.session,owner.domain,owner.epoch=session,domain,epoch
    withdraw()
    local function Current()
        local current=private.environmentSession
        return owner.operation==operation and current==session
            and (current and current.domainID)==domain and (current and current.sessionEpoch)==epoch
    end
    do (function()
        for _,event in ipairs(owner.events) do
            if not Current() then return end
            if on then frame:RegisterEvent(event) else frame:UnregisterEvent(event) end
        end
    end)() end

    if not Current() then return false end
    owner.dirty,owner.applying=false,false
    return true,on
end

-- Carrier collection remains demand-driven. The new model subscribes only
-- in a live two-flag venue; preview/Test Mode never reads the real widget.
function SyncClock()
    local revision,session=modelRevision,private.environmentSession
    local id = listening and worldEntered and ModelCurrent() and instanceID or nil
    local on = id == 489
    local current, active = Subscriptions(flagEvents, on, function() flagListening=false end)

    if not current or modelRevision~=revision or private.environmentSession~=session then return end
    flagListening=active
    if not on then
        flagClock:Stop()
        return
    end
    if flagClock:InstanceID() ~= id then
        flagClock:Start(id, reloadResume)
        reloadResume = nil
    end
end

-- One pending known transition. No native carrier/widget/mode query runs
-- from this callback: it updates the admitted public model and its sinks.
local function NextBoundary(origin,interval,now)
    local count=CountAt(origin,interval,now)
    if count==nil then return nil end
    local at=origin+(count+1)*interval
    assert(PublicNumber(at) and at>now,"BlitzFramesTwoBeta: objective boundary must advance")
    return at
end
local function ScheduleTransition(now)
    if not listening or not worldEntered or stackInterval==nil or not ModelCurrent() then CancelDeadline() return end
    now=now or Now()
    local revision,domainID,sessionEpoch=modelRevision,modelDomainID,modelSessionEpoch
    local generation,session=scanGeneration,private.environmentSession
    local nextAt
    if next(carriers)~=nil then
        nextAt=NextBoundary(flagClock:ClockStart(),stackInterval,now)
    end
    if nextAt==nil then CancelDeadline() return end
    local previous=pendingDeadline
    if previous and previous.at==nextAt and previous.revision==modelRevision
        and previous.domainID==modelDomainID and previous.sessionEpoch==modelSessionEpoch then return end
    CancelDeadline()
    if modelRevision~=revision or modelDomainID~=domainID or modelSessionEpoch~=sessionEpoch
        or scanGeneration~=generation or private.environmentSession~=session then return end
    local receipt={at=nextAt,revision=revision,domainID=domainID,sessionEpoch=sessionEpoch}
    receipt.clock=Clock:NewDeadline(function(epoch)
        if pendingDeadline~=receipt or epoch~=receipt or modelRevision~=receipt.revision then return end
        pendingDeadline=nil
        if not listening or not worldEntered or not ModelCurrent() then return end
        local at=Now()
        if modelRevision~=receipt.revision or modelDomainID~=receipt.domainID
            or modelSessionEpoch~=receipt.sessionEpoch or not ModelCurrent() then return end
        if at<receipt.at then Pace(at) return end
        Tick()
    end)
    pendingDeadline=receipt
    receipt.clock.Arm(receipt.clock, nextAt, receipt)

    -- Native post-create hooks can reenter before Arm exposes its handle.
    -- Release this retired object's handle once it is actually available.
    if pendingDeadline~=receipt or modelRevision~=receipt.revision
        or modelDomainID~=receipt.domainID or modelSessionEpoch~=receipt.sessionEpoch
        or scanGeneration~=generation or private.environmentSession~=session or not ModelCurrent() then
        if pendingDeadline==receipt then pendingDeadline=nil end
        receipt.clock:Cancel()
    end
end
function Pace(now)
    local revision,generation,session,deadline=modelRevision,scanGeneration,private.environmentSession,pendingDeadline
    ScheduleTransition(now)

end

-- Heard only while real bars or objective icons are wanted.
-- Stopping withdraws carriers and clocks. Reload-only WSG recovery remains
-- owned by FlagClock; ordinary reactivation cannot replay missed pickups.
local function Wanted()
    local session=private.environmentSession
    -- Pending context cannot revoke explicit reload intent. No native carrier
    -- read is possible until Venue receives an actual normal-BG publication.
    if session and not ActiveSession(session)
        and not(session.venue=="none"and session.phase=="entering")then return false end
    return BlitzBetaCore:IsReady()
        and (Bars:Demand("bars") or private.NameplateObjectivesLive()
            or private.RaidFrameObjectivesLive())
end
local function Refresh()
    local revision,session=modelRevision,private.environmentSession
    local on = Wanted()
    if modelRevision~=revision or private.environmentSession~=session then return end
    local was=listening
    local current, active = Subscriptions(ordinaryEvents, on, function() listening=false end)

    if not current or modelRevision~=revision or private.environmentSession~=session then return end
    listening=active
    if on and not active then return end
    if on==was then SyncClock() Pace() return end
    if on then Scan() return end
    local revision=modelRevision+1
    ResetModel()
    if modelRevision~=revision then return end
    SyncClock()
    reloadResume = nil
end
Bars:OnDemandChange(function() Refresh() end)

-- World entry is the sole reload signal. Defer this one lifecycle pass so
-- Map's world reset can run before our initial carrier scan, in either event
-- handler order. This is not a ticker or a combat/readiness retry loop.
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function(_, event, first, second)
    if event == "PLAYER_ENTERING_WORLD" then
        worldEntered = true
        local revision=modelRevision+1
        ResetModel()
        if modelRevision~=revision then return end
        local caches = private.db and private.db.account and private.db.account.caches
        reloadResume = second == true and caches and caches.flagClock or nil
        if caches then caches.flagClock = nil end
        local token = {}
        worldToken = token
        C_Timer.After(0, function()
            if worldToken ~= token then return end
            Refresh()
            if listening then Scan() end
        end)
    elseif event == "PLAYER_LOGOUT" then
        local caches = private.db and private.db.account and private.db.account.caches
        if caches then
            if ModelCurrent() then caches.flagClock=flagClock:Snapshot()
            else caches.flagClock=nil end
        end
    elseif event == "ARENA_OPPONENT_UPDATE" or event == "UPDATE_BATTLEFIELD_SCORE" then
        if listening then Scan() end
    elseif listening and flagListening and ModelCurrent() then
        -- Payload text is never inspected. Only the native channel is evidence.
        flagClock:Observe(event,first)
    end
end)

local function AssignCarrier(revision,record)
    local carrier=carriers[record]
    if not carrier then return end
    local now=Now()
    if modelRevision~=revision or carriers[record]~=carrier then return end
    Bars:SetIntel(record,"classification",carrier.classification)
    if modelRevision~=revision or carriers[record]~=carrier then return end
    Bars:SetIntel(record,"stacks",Stacks(now))
end
Bars:OnAssign(function(record) CallModel(modelRevision,AssignCarrier,modelRevision,record) end)
-- Reuse the shared event-driven death collector. Objective icons on plates
-- or raid frames also need this when no battleground bar draws the holder.
BlitzBetaCore.Death:Interest(function(record) return carriers[record] ~= nil end, Wanted)
BlitzBetaCore.Death:OnChange(function(record,dead)
    local revision=modelRevision
    if dead==true and ClearCarrier(record) and modelRevision==revision then
        Pace()
    end
end)
Map:OnRemove(function(record)
    local revision=modelRevision
    if ClearCarrier(record) and modelRevision==revision then
        Pace()
    end
end)
Map:OnReset(function() ResetModel() end)

local previousSession=private.OnEnvironmentSessionCommitted
private.OnEnvironmentSessionCommitted=function(value)
    if private.environmentSession~=value then return end

    if previousSession then previousSession(value) end
    do (function()
        if private.environmentSession~=value then return end
        Refresh()
        if private.environmentSession~=value then return end
        if not ModelCurrent() then
            CancelDeadline()
            if private.environmentSession==value and listening and worldEntered and ActiveSession(value) then Scan() end
            return
        end
        if private.environmentSession==value and listening and worldEntered then Tick() end
    end)() end

end