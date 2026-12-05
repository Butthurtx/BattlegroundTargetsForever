-- Environment is the sole owner of venue/session client reads. Events only
-- invalidate it; this runner executes on its own later display frame.
local _, private = ...

local function ImmutableSessionError()
    error("BlitzBetaCore: immutable core.session view", 2)
end

local function PublicNumber(value,label,positive)
    if issecretvalue(value) or value==nil then return nil end
    assert(type(value)=="number" and value==value and math.abs(value)<math.huge
        and value%1==0 and value>=0,"BlitzFramesTwo Beta: invalid native "..label)
    if positive and value==0 then return nil end
    return value
end

-- Forever has ordinary/Epic battlegrounds only. Resolve the current map's
-- native listing capacity; there is no roster-count/raw-max substitute.
local function BattlegroundCapacity(instanceID)
    if instanceID==nil then return nil end
    assert(type(GetNumBattlegroundTypes)=="function" and type(C_PvP.GetBattlegroundInfo)=="function",
        "BlitzFramesTwoForever: native battleground list APIs are required")
    local count=PublicNumber(GetNumBattlegroundTypes(),"battleground type count")
    if count==nil then return nil end
    local capacity,pending
    for index=1,count do
        local info=C_PvP.GetBattlegroundInfo(index)
        if issecretvalue(info) then pending=true
        elseif info~=nil then
            assert(type(info)=="table","BlitzFramesTwo Beta: invalid native battleground information")
            local mapID=info.mapID
            if issecretvalue(mapID) then pending=true
            else
                mapID=PublicNumber(mapID,"battleground map ID",true)
                if mapID==instanceID then
                    local value=PublicNumber(info.maxPlayers,"battleground capacity",true)
                    if value==nil then pending=true
                    else
                        assert(capacity==nil or capacity==value,
                            "BlitzFramesTwo Beta: conflicting native battleground capacities")
                        capacity=value
                    end
                end
            end
        end
    end
    if pending then return nil end
    return capacity
end

local function InstanceKind()
    assert(type(GetInstanceInfo)=="function" and type(issecretvalue)=="function",
        "BlitzFramesTwoForever: native instance APIs are required")
    local _,kind=GetInstanceInfo()
    if issecretvalue(kind) or kind==nil then return nil end
    assert(type(kind)=="string" and kind~="","BlitzFramesTwoForever: invalid native instance kind")
    return kind
end

-- Battleground Targets Forever: the restyled raid frames are used in
-- battlegrounds only. Everywhere else Blizzard's own raid/party frames stay.
-- (IsRaidFrameInstanceAllowed below keeps its meaning for nameplates and the
-- Test Mode preview.)
function private.IsRaidFrameBattlegroundAllowed()
    local kind=InstanceKind()
    if kind==nil then return nil,nil end
    -- Battleground Targets Forever: the player's own duel, out in the world.
    if kind~="pvp" and private.duelActive then return true,kind end
    return kind=="pvp",kind
end

-- Eligibility is independent of roster/layout availability.
function private.IsRaidFrameInstanceAllowed()
    local kind=InstanceKind()
    if kind==nil then return nil,nil end
    return kind=="none" or kind=="pvp",kind
end

-- One public native capacity owner, independent of session-view replacement.
-- Missing metadata remains pending; no catalogue or roster-count substitute.
private.battlegroundCapacityRevision=0
local capacityCandidateSession,capacityCandidateValue,capacityCandidateComplete
local function CommitCapacity(session,value,complete)
    if private.environmentSession~=session then return end
    local bg=session.venue=="battleground" or session.venue=="epicBattleground"
    if not bg or(session.phase~="entering" and session.phase~="running")then value,complete=nil,nil end
    local previous=private.battlegroundCapacity
    if previous and previous.domainID==session.domainID and previous.epoch==session.sessionEpoch
        and previous.instanceID==session.instanceID and previous.venue==session.venue
        and previous.value==value and previous.complete==complete then return end
    private.battlegroundCapacityRevision=private.battlegroundCapacityRevision+1
    local record={domainID=session.domainID,epoch=session.sessionEpoch,instanceID=session.instanceID,
        venue=session.venue,value=value,complete=complete,revision=private.battlegroundCapacityRevision}
    private.battlegroundCapacity=record
    if private.OnBattlegroundCapacityChanged then private.OnBattlegroundCapacityChanged(record) end
end
function private.ReadBattlegroundCapacity()
    local session,record=private.environmentSession,private.battlegroundCapacity
    if not session or not record or record.domainID~=session.domainID
        or record.epoch~=session.sessionEpoch or record.instanceID~=session.instanceID
        or record.venue~=session.venue
        or(session.phase~="entering" and session.phase~="running")then return nil end
    return record.value,record.revision,record.complete
end

function private.ReadRaidFrameLayoutContext()
    local kind=InstanceKind()
    if kind==nil then return nil end
    if kind~="pvp" and private.duelActive then return 1 end -- a duel: the player alone
    if kind~="pvp" then return 0 end -- Outside BGs, ordinary group sizing remains primary.
    return private.ReadBattlegroundCapacity()
end

function private.ReadRaidFrameGroupSize()
    assert(type(GetNumGroupMembers)=="function" and type(issecretvalue)=="function",
        "BlitzFramesTwo Beta: native group-size APIs are required")
    local count=PublicNumber(GetNumGroupMembers(),"group size")
    if count==nil then return nil end
    return count==0 and 1 or math.min(40,count)
end

-- Hidden preparation may use the known common recipe outside PvP. This does
-- not grant live eligibility; an unavailable native venue never selects one.
local ReadEnvironment
function private.ReadNameplatePreparationVenue()
    local venue,_,_,pending=ReadEnvironment()
    if pending~=nil then return nil end
    if venue=="epicBattleground" then return venue end
    return "battleground"
end

-- @hot
function private.NewSessionView(
    domainID, venue, phase, sessionEpoch, generation, instanceID)
    local backing = { -- @hot-allow(table): immutable session record allocated only on an actual session-state transition
        domainID = domainID,
        venue = venue,
        phase = phase,
        sessionEpoch = sessionEpoch,
        generation = generation,
        instanceID = instanceID,
    }
    return setmetatable({}, { -- @hot-allow(table): immutable proxy and metatable allocated only with the transition record
        __index = backing,
        __newindex = ImmutableSessionError,
        __metatable = false,
    })
end

-- Battleground Targets Forever: a battleground missing from the queue list
-- (Alterac Valley entered as a group never left "capacity pending", so the
-- raid frames never mounted) falls back to the instance's own player cap.
local function InstanceCapacity()
    local ok,_,_,_,_,maxPlayers=pcall(GetInstanceInfo)
    if not ok or issecretvalue(maxPlayers) or type(maxPlayers)~="number" or maxPlayers<=0 then return nil end
    return maxPlayers
end

-- An unexposed field is availability pending, never a normal/Epic guess.
-- Required APIs are called directly; the removed arena API does not exist in
-- the current client. GetInstanceInfo's public instance kind owns that route.
ReadEnvironment=function()
    assert(type(GetInstanceInfo)=="function" and type(issecretvalue)=="function",
        "BlitzFramesTwo Beta: native instance APIs are required")
    local _,kind,_,_,_,_,_,instanceID=GetInstanceInfo()
    if issecretvalue(kind) or kind==nil then return "none","entering",nil,"instance" end
    assert(type(kind)=="string" and kind~="","BlitzFramesTwo Beta: invalid native instance kind")
    instanceID=PublicNumber(instanceID,"instance ID")
    if kind~="pvp" then
        -- Battleground Targets Forever: an own duel is a session of its own.
        if private.duelActive then return "dueling","running",instanceID end
        return "none","inactive"
    end
    assert(C_PvP and type(C_PvP.GetActiveMatchState)=="function"
        and Enum and Enum.PvPMatchState and type(Enum.PvPMatchState.Engaged)=="number"
        and type(Enum.PvPMatchState.Complete)=="number",
        "BlitzFramesTwo Beta: native match-state APIs are required")
    local match=PublicNumber(C_PvP.GetActiveMatchState(),"match state")
    if match==nil then return "none","entering",instanceID,"match" end
    local phase=match==Enum.PvPMatchState.Engaged and "running" or "entering"
    local capacity=BattlegroundCapacity(instanceID)
    if capacity==nil then capacity=InstanceCapacity() end
    if capacity==nil then return "none","entering",instanceID,"capacity" end
    return capacity>=35 and "epicBattleground" or "battleground",phase,instanceID,nil,capacity,match==Enum.PvPMatchState.Complete
end

-- /btfenv: what the venue detection reads right now.
SLASH_BTFENV1="/btfenv"
SlashCmdList.BTFENV=function()
    local function Say(text) DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffBTF env|r: "..text) end
    local name,kind,_,_,maxPlayers,_,_,instanceID=GetInstanceInfo()
    local function Show(v) return issecretvalue(v) and "SECRET" or tostring(v) end
    Say(("instance %s kind=%s maxPlayers=%s id=%s"):format(Show(name),Show(kind),Show(maxPlayers),Show(instanceID)))
    local okList,listed=pcall(BattlegroundCapacity,PublicNumber(instanceID,"instance ID"))
    Say("queue-list capacity: "..(okList and tostring(listed) or ("error "..tostring(listed))))
    local ok,venue,phase,id,pending,capacity=pcall(ReadEnvironment)
    if ok then Say(("venue=%s phase=%s pending=%s capacity=%s"):format(tostring(venue),tostring(phase),tostring(pending),tostring(capacity)))
    else Say("read error "..tostring(venue)) end
    local raid=private.modules and private.modules.raidframes
    local layout=raid and raid.Layout
    if layout then
        Say(("raid frames: allowed=%s pending=%s profile=%s capacity=%s"):format(tostring(layout.instanceAllowed),
            tostring(layout.contextPending),tostring(layout.profile),tostring(layout.groupCapacity)))
    end
    local runtime=raid and raid.Runtime
    if runtime then Say(("runtime: configured=%s active=%s mounted=%s"):format(tostring(runtime.configured),
        tostring(runtime.active),tostring(runtime.mounted))) end
end

local availabilityReason
local availabilityListening=false
local function CommitAvailability()
    local session=private.environmentSession
    local previous=private.environmentAvailabilityPending
    if availabilityReason~=nil then
        if not availabilityListening then
            private.bootstrapFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
            availabilityListening=true
        end
        if not previous or previous.domainID~=session.domainID
            or previous.sessionEpoch~=session.sessionEpoch or previous.reason~=availabilityReason then
            private.environmentAvailabilityPending={domainID=session.domainID,
                sessionEpoch=session.sessionEpoch,reason=availabilityReason}
        end
    else
        if availabilityListening then
            private.bootstrapFrame:UnregisterEvent("GROUP_ROSTER_UPDATE")
            availabilityListening=false
        end
        private.environmentAvailabilityPending=nil
    end
end

local rescanAfterRetirement = false

-- @hot
local function EnvironmentRun(ctx)
    local current = private.environmentSession
    local venue, phase, instanceID, nativeCapacity, nativeComplete
    availabilityReason=nil
    if current.phase == "tearingDown" then
        venue, phase = "none", "inactive"
    elseif current.phase == "frozen" then
        if private.HasFrozenDebts() then return end
        venue, phase = current.venue, "tearingDown"
    elseif private.IsLiveFreezeLatched(
        current.domainID, current.sessionEpoch) then
        venue, phase = current.venue, "frozen"
    else
        venue, phase, instanceID, availabilityReason, nativeCapacity, nativeComplete = ReadEnvironment()
        -- Leaving early must pay the same cleanup debts as match completion.
        -- Preserve the old epoch until its owners retire. Reference: Workshop A53.
        if (current.phase == "running" or current.phase == "entering")
           and (current.venue == "battleground" or current.venue == "epicBattleground"
               or current.venue == "dueling")
           and (venue ~= current.venue or phase == "inactive" or instanceID ~= current.instanceID) then
            rescanAfterRetirement = true
            private.LatchLiveFreeze(current.domainID, current.sessionEpoch)
            venue, phase, instanceID = current.venue, "frozen", current.instanceID
        end
    end
    if current.venue == venue and current.phase == phase
       and current.instanceID == instanceID then
        capacityCandidateSession,capacityCandidateValue,capacityCandidateComplete=current,nativeCapacity,nativeComplete
        return
    end

    local epoch = current.sessionEpoch
    if phase ~= "inactive"
       and (current.phase == "inactive" or current.venue ~= venue) then
        epoch = epoch + 1
    end
    local nextSession = private.NewSessionView(
        current.domainID, venue, phase, epoch,
        current.generation + 1, instanceID)
    capacityCandidateSession,capacityCandidateValue,capacityCandidateComplete=nextSession,nativeCapacity,nativeComplete
    ctx:StagePublish("core.session", nextSession)
end

private.RegisterCoreChannel({
    id = "core.session",
    owner = "core",
    writer = "core.environment",
    domain = "perSession",
    capacity = 1,
    keyType = "none",
    fields = {
        { name = "domainID", type = "DomainID", required = true },
        { name = "venue", type = "string", required = true },
        { name = "phase", type = "string", required = true },
        { name = "sessionEpoch", type = "integer", required = true },
        { name = "generation", type = "integer", required = true },
        { name = "instanceID", type = "integer", required = false },
    },
    meta = {},
})

private.RegisterCoreDriver({
    id = "core.environment",
    kind = "tier0",
    reads = {},
    writes = { "core.session" },
    invalidateOn = {
        "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PVP_MATCH_ACTIVE",
        "PVP_MATCH_STATE_CHANGED", "PVP_MATCH_COMPLETE",
    },

    debtKeys = {},
    run = EnvironmentRun,
})

-- @hot
private.channelCommitHooks["core.session"] = function(value,...)
    assert(select("#",...)==0,"BlitzBetaCore: environment publication is live-only")
    private.environmentSession = value
    -- Re-stamp retained keys for the new live epoch before secure assignment.
    private.WakeDriver("core.bindings")
    if value.phase == "inactive"
       and private.IsLiveFreezeLatched(value.domainID, value.sessionEpoch) then
        private.ClearLiveFreeze(value.domainID, value.sessionEpoch)
    end
    if private.OnEnvironmentSessionCommitted then
        private.OnEnvironmentSessionCommitted(value)
    end
end

-- @hot
private.driverFinalizers["core.environment"] = function()
    CommitAvailability()
    if capacityCandidateSession==private.environmentSession then
        CommitCapacity(capacityCandidateSession,capacityCandidateValue,capacityCandidateComplete)
    end
    private.quiesceLatched = false
    local session = private.environmentSession
    if session and session.phase == "inactive" and rescanAfterRetirement then
        rescanAfterRetirement = false
        private.WakeDriver("core.environment")
    end
    if session and (session.phase == "tearingDown"
       or (session.phase == "frozen" and not private.HasFrozenDebts())) then
        private.WakeDriver("core.environment")
    end
end

function private.OnLiveDebtResolved()
    local session = private.environmentSession
    if session and session.phase == "frozen"
       and not private.HasFrozenDebts() then
        private.WakeDriver("core.environment")
    end
end
