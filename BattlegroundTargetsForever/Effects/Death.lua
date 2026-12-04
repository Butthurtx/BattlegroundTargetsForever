local _, core = ...
local Map, Bars = BlitzBetaCore.Map, BlitzBetaCore.Bars
local Vitals = assert(BlitzBetaCore.Vitals, "BlitzFramesTwoBeta: Death requires the shared vitals owner")
local Clock = assert(core.Clock, "BlitzFramesTwoBeta: Death requires the native clock owner")
assert(type(Vitals.MarkDead)=="function" and type(Vitals.Revive)=="function"
    and type(Vitals.ReleaseDeath)=="function",
    "BlitzFramesTwoBeta: Death requires observed-vitals and neutral-release owners")
assert(type(UnitIsDeadOrGhost)=="function" and type(UnitExists)=="function" and type(GetTime)=="function"
    and type(issecretvalue)=="function" and C_PvP
    and type(C_PvP.IsSoloRBG)=="function" and type(C_PvP.IsRatedBattleground)=="function"
    and Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate~=nil,
    "BlitzFramesTwoBeta: native death and PvP context APIs are required")
local IMMEDIATE=Enum.StatusBarInterpolation.Immediate
local Death={}
BlitzBetaCore.Death=Death
local listeners,interests,demands={},{},{}
local observations={}
local listening,leaving=false,false
local domainID,sessionEpoch
local frame=CreateFrame("Frame","BlitzFramesTwoBetaDeath")
local UNIT_EVENTS={"UNIT_HEALTH","UNIT_FLAGS"}
local MATCH_VENUES={arena=true,battleground=true,epicBattleground=true,arenaBrawl=true}

function Death:OnChange(callback) listeners[#listeners+1]=callback end
function Death:Interest(interested,demand)
    interests[#interests+1]=interested
    demands[#demands+1]=demand
end

local function Watched(record)
    if Bars:IsDrawn(record) then return true end
    for index=1,#interests do if interests[index](record) then return true end end
    return false
end

local function CurrentEpoch(state)
    local session=core.environmentSession
    return not leaving and session~=nil and MATCH_VENUES[session.venue]==true
        and (session.phase=="entering" or session.phase=="running")
        and state.domainID==session.domainID and state.sessionEpoch==session.sessionEpoch
end

local function Changed(record,dead,state)
    for index=1,#listeners do
        if observations[record]~=state or not CurrentEpoch(state) then return end
        listeners[index](record,dead)
    end
end

local function Listen(on)
    if listening==on then return end
    listening=on
    for _,event in ipairs(UNIT_EVENTS) do
        if on then frame:RegisterEvent(event) else frame:UnregisterEvent(event) end
    end
end

local function ClearPrediction(record,state)
    state.prediction=nil

    if state.deadline then state.deadline.Cancel(state.deadline) end
    Bars.SetIntel(Bars, record, "respawnDeadline", nil)

end

local function CleanupRecord(record,state)
    ClearPrediction(record, state)
    Bars.SetStatus(Bars, record, nil)

    if state.dead then Vitals.ReleaseDeath(Vitals, record) end

end

local function Forget(record)
    local state=observations[record]
    observations[record]=nil
    if state then CleanupRecord(record,state) end
end

local function Release()
    -- Invalidate callbacks before direct native cancellations. A native error
    -- propagates immediately and stops this release.
    local previous=observations
    observations={}
    domainID,sessionEpoch=nil,nil

    for record,state in pairs(previous) do
        CleanupRecord(record, state)

    end

end

local function RespawnDuration()
    local solo=C_PvP.IsSoloRBG()
    if issecretvalue(solo) or solo==nil then return nil end
    assert(type(solo)=="boolean","BlitzFramesTwoBeta: invalid native Solo RBG state")
    if solo then return 17 end
    local rated=C_PvP.IsRatedBattleground()
    if issecretvalue(rated) or rated==nil then return nil end
    assert(type(rated)=="boolean","BlitzFramesTwoBeta: invalid native rated BG state")
    if rated then return 25 end
end

local function PublishPrediction(record,state)
    local prediction=state.prediction
    if prediction and prediction.expiresAt<=GetTime() then
        ClearPrediction(record,state)
        return
    end
    Bars:SetIntel(record,"respawnDeadline",prediction)
end

local function StartPrediction(record,state)
    local duration=RespawnDuration()
    if duration==nil then return end
    local prediction={expiresAt=GetTime()+duration,duration=duration}
    state.prediction=prediction
    state.deadline=Clock:NewDeadline(function(epoch)
        if observations[record]~=state or not state.dead or epoch~=state.sessionEpoch
            or not CurrentEpoch(state) then return end
        -- Completion ends only the derived clock. It is not a native alive
        -- observation and must not refill health/power or clear observed DEAD.
        state.prediction=nil
        Bars:SetIntel(record,"respawnDeadline",nil)
    end)
    state.deadline.Arm(state.deadline, prediction.expiresAt, state.sessionEpoch)

end

local function PaintDeath(record)
    Bars:EachEntry(record,function(entry)
        local health,ghost=entry.healthHost,entry.healthGhost
        -- Opaque native values go directly to native sinks; no health reads
        -- are tested, compared or used in Lua arithmetic.
        ghost:SetMinMaxValues(health:GetMinMaxValues())
        ghost:SetValue(health:GetInterpolatedValue(),IMMEDIATE)
        health:SetValue(0,IMMEDIATE)
    end)
    Vitals:MarkDead(record)
end

local function Observe(record,unit)
    if not listening or not Watched(record) then return end
    local exists=UnitExists(unit)
    if issecretvalue(exists) or exists==nil then return end
    assert(type(exists)=="boolean","BlitzFramesTwoBeta: invalid native unit existence")
    if not exists then return end
    local dead=UnitIsDeadOrGhost(unit)
    if issecretvalue(dead) or dead==nil then return end
    assert(type(dead)=="boolean","BlitzFramesTwoBeta: invalid native death state")
    local previous=observations[record]
    if previous and not CurrentEpoch(previous) then Forget(record) previous=nil end
    if previous and previous.dead==dead then
        if dead then
            Bars:SetStatus(record,"DEAD")
            if observations[record]==previous and CurrentEpoch(previous) then PublishPrediction(record,previous) end
        end
        return
    end
    local state={dead=dead,domainID=domainID,sessionEpoch=sessionEpoch}
    observations[record]=state
    if previous then ClearPrediction(record,previous) end
    if observations[record]~=state or not CurrentEpoch(state) then return end
    if dead then
        PaintDeath(record)
        if observations[record]~=state or not CurrentEpoch(state) then return end
        Bars:SetStatus(record,"DEAD")
        if observations[record]~=state or not CurrentEpoch(state) then return end
        Changed(record,true,state)
        if observations[record]~=state or not CurrentEpoch(state) then return end
        -- Only an observed alive->dead transition establishes the model start.
        -- First sight already dead has unknown death time, including on bind.
        if previous and not previous.dead then StartPrediction(record,state) end
        PublishPrediction(record,state)
    else
        Bars:SetStatus(record,nil)
        if observations[record]~=state or not CurrentEpoch(state) then return end
        if previous and previous.dead then
            -- These methods must read genuine direct-unit data or preserve an
            -- explicit unknown/last observation. No timer/release calls them.
            Vitals:Revive(record,unit)
            if observations[record]~=state or not CurrentEpoch(state) then return end
            Changed(record,false,state)
        end
    end
end

local function Wanted()
    if not BlitzBetaCore:IsReady() or leaving then return false end
    local session=core.environmentSession
    if not session or not MATCH_VENUES[session.venue]
        or (session.phase~="entering" and session.phase~="running") then return false end
    if Bars:Demand("bars") then return true end
    for index=1,#demands do if demands[index]() then return true end end
    return false
end

local function Refresh()
    local session=core.environmentSession
    local wanted=Map.entityCount>0 and Wanted()
    local sameEpoch=session and domainID==session.domainID and sessionEpoch==session.sessionEpoch
    if not wanted or not sameEpoch then
        Listen(false)
        Release()
        if not wanted then return end
    end
    if listening then return end
    domainID,sessionEpoch=session.domainID,session.sessionEpoch
    Listen(true)
    -- One event-born initial pass; new bindings/events update individual units.
    for _,record in pairs(Map.entities) do
        local unit=Map:AnyUnit(record)
        if unit then Observe(record,unit) end
    end
end

Map:OnEntity(Refresh)
Bars:OnDemandChange(Refresh)
Map:OnBind(function(record,unit) Observe(record,unit) end)
Map:OnRemove(Forget)
Bars:OnAssign(function(record)
    if not listening then return end
    local unit=Map:AnyUnit(record)
    if unit then Observe(record,unit) end
    local state=observations[record]
    if state and state.dead then
        Bars:SetStatus(record,"DEAD")
        PublishPrediction(record,state)
    end
end)
Map:OnReset(function() Listen(false) Release() end)

frame:RegisterEvent("PLAYER_LEAVING_WORLD")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent",function(_,event,unit)
    if event=="PLAYER_LEAVING_WORLD" then
        leaving=true
        Listen(false)
        Release()
        return
    elseif event=="PLAYER_ENTERING_WORLD" then
        -- The context/map owner reactivates through its committed callbacks.
        -- Do not seed old map associations before that world-entry boundary.
        leaving=false
        return
    end
    if not listening or issecretvalue(unit) or type(unit)~="string" then return end
    local record=Map:EntityFor(unit)
    if record then Observe(record,unit) end
end)

local previousSession=core.OnEnvironmentSessionCommitted
function core.OnEnvironmentSessionCommitted(session)
    if previousSession then previousSession(session) end
    Refresh()
end