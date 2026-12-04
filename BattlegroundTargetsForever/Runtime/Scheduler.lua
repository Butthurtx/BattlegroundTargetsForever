local _, private = ...

local frameRuntime = setmetatable({}, { __mode = "k" })
local contextRuntime = setmetatable({}, { __mode = "k" })
local readViewState = setmetatable({}, { __mode = "k" })
local runtimeByID = {}
private.driverRuntimeByID = runtimeByID
assert(type(private.driverFinalizers)=="table" and type(private.channelCommitHooks)=="table",
    "BlitzBetaCore: bootstrap/registry driver owners are required")
private.settingsAcknowledgements = {}

local freezeInfrastructure = {
    ["core.environment"] = true,
    ["core.lockdown"] = true,
    ["core.settings.commit"] = true,
    ["core.plan"] = true,
}

local contextMethods = {}
local readViewMethods = {}
local contextMeta = {
    __index = contextMethods,
    __newindex = function()
        error("BlitzBetaCore: immutable RunContext", 2)
    end,
    __metatable = false,
}
local readViewMeta = {
    __index = function(view, key)
        local method = readViewMethods[key]
        if method then return method end
        local state = readViewState[view]
        local runtime = state and state.runtime
        if not runtime or not runtime.inRun
           or state.invocationSerial ~= runtime.invocationSerial then
            error("BlitzBetaCore: inactive or retained ReadView", 2)
        end
        return state.value[key]
    end,
    __newindex = function()
        error("BlitzBetaCore: immutable ReadView", 2)
    end,
    __metatable = false,
}

-- @hot
local function ActiveReadView(view)
    local state = readViewState[view]
    local runtime = state and state.runtime
    if not runtime or not runtime.inRun
       or state.invocationSerial ~= runtime.invocationSerial then
        error("BlitzBetaCore: inactive or retained ReadView", 3)
    end
    return state
end

-- @hot
function readViewMethods:GetGeneration()
    return ActiveReadView(self).generation
end

-- @hot
function readViewMethods:GetSessionEpoch()
    local state = ActiveReadView(self)
    return state.value.sessionEpoch or state.runtime.sessionEpoch
end

-- @hot
function readViewMethods:GetCount()
    local state = ActiveReadView(self)
    return state.value.count or 1
end

-- @hot
function readViewMethods:GetMeta(name)
    local state = ActiveReadView(self)
    local meta = state.descriptor.meta
    for index = 1, #meta do
        if meta[index].name == name then return state.value[name] end
    end
    error("BlitzBetaCore: undeclared channel metadata", 2)
end

-- @hot
function readViewMethods:ReadAt(index, output)
    local state = ActiveReadView(self)
    local value = state.value
    local count = value.count or 1
    if type(index) ~= "number" or index % 1 ~= 0
       or index < 1 or index > count or type(output) ~= "table" then
        return false
    end
    local source = value.rows and value.rows[index] or value
    local fields = state.descriptor.fields
    for fieldIndex = 1, #fields do
        local name = fields[fieldIndex].name
        output[name] = source[name]
    end
    return true
end

-- @hot
function readViewMethods:ReadKey(keyHandle, output)
    local state = ActiveReadView(self)
    local value = state.value
    local rows = value.rows
    if not rows or type(output) ~= "table" then return false end
    local keyType = state.descriptor.keyType
    local keyName = keyType == "EntityID" and "entityID"
        or keyType == "TokenID" and "tokenID"
    if not keyName then return false end
    for index = 1, value.count do
        local source = rows[index]
        if source[keyName] == keyHandle then
            local fields = state.descriptor.fields
            for fieldIndex = 1, #fields do
                local name = fields[fieldIndex].name
                output[name] = source[name]
            end
            return true
        end
    end
    return false
end

local function FrameName(driverID)
    local suffix = driverID:gsub("[^A-Za-z0-9]", " ")
        :gsub("(%w)(%w*)", function(first, rest)
            return first:upper() .. rest
        end):gsub(" ", "")
    return "BlitzBetaCoreDriver" .. suffix
end

local function NewDraft(schema)
    local draft = {}
    if schema and schema.capacity > 0 then
        local rows = {}
        draft.rows = rows
        draft.count = 0
        for index = 1, schema.capacity do rows[index] = {} end
    end
    return draft
end

local function NewRuntime(probe, descriptor)
    local runtime = {
        probe = probe,
        descriptor = descriptor,
        reads = {},
        writeSlot = {},
        stagedValues = {},
        stagedPresent = {},
        stageCount = 0,
        resolvedDebts = {},
        resolvedDebtCount = 0,
        drafts = {},
        settingsReadSlot = {},
        pinnedSettings = {},
        pinnedSettingsPresent = {},
        settingsReadCount = 0,
        channelReadSlot = {},
        channelViews = {},
        channelReadCount = 0,
        invocationSerial = 0,
        acknowledgements = {},
        inRun = false,
        workSerial = 0,
    }
    for index = 1, #descriptor.reads do
        local sourceID = descriptor.reads[index]
        runtime.reads[sourceID] = true
        if sourceID:sub(1, 5) == "view." then
            runtime.settingsReadCount = runtime.settingsReadCount + 1
            runtime.settingsReadSlot[sourceID] = runtime.settingsReadCount
        else
            runtime.channelReadCount = runtime.channelReadCount + 1
            runtime.channelReadSlot[sourceID] = runtime.channelReadCount
            local view = setmetatable({}, readViewMeta)
            runtime.channelViews[runtime.channelReadCount] = view
            readViewState[view] = {}
        end
    end
    for index = 1, #descriptor.writes do
        local channelID = descriptor.writes[index]
        runtime.writeSlot[channelID] = index
        local schema = private.channelDescriptors[channelID]
        runtime.drafts[channelID] = {
            NewDraft(schema), NewDraft(schema),
        }
    end
    local context = setmetatable({}, contextMeta)
    runtime.context = context
    contextRuntime[context] = runtime
    private.settingsAcknowledgements[descriptor.id] = runtime.acknowledgements
    return runtime
end

local function Terminal(runtime)
    local state=runtime.probe.state
    return state=="BLOCKED_COLLISION" or state=="REJECTED" or state=="RETIRED"
end

local function RuntimeMayDispatch(runtime)
    if Terminal(runtime) then return false end
    if not private.freezeLatched then return true end
    local session = private.environmentSession
    if not session or session.domainID ~= private.freezeDomainID
       or session.sessionEpoch ~= private.freezeSessionEpoch then
        return true
    end
    local driverID = runtime.descriptor.id
    if freezeInfrastructure[driverID] then return true end
    return private.IsFrozenDebtOwner(driverID) == true
end

-- @hot
local function ActiveRuntime(context)
    local runtime = contextRuntime[context]
    if not runtime or not runtime.inRun or runtime.probe.state ~= "RUNNING" then
        error("BlitzBetaCore: inactive or foreign RunContext", 3)
    end
    return runtime
end

-- @hot
function contextMethods:Draft(channelID)
    local runtime = ActiveRuntime(self)
    local buffers = runtime.drafts[channelID]
    if not buffers then
        error("BlitzBetaCore: undeclared draft " .. tostring(channelID), 2) -- @hot-allow(concat,string): invariant failure only
    end
    if private.publishedChannels[channelID] == buffers[1] then
        return buffers[2]
    end
    return buffers[1]
end

-- @hot
function contextMethods:Read(sourceID)
    local runtime = ActiveRuntime(self)
    if not runtime.reads[sourceID] then
        error("BlitzBetaCore: undeclared read " .. tostring(sourceID), 2) -- @hot-allow(concat,string): invariant failure only
    end
    local channel = private.publishedChannels[sourceID]
    if channel then
        local probe=private.facade.ProbeSeam.channels[sourceID]
        local descriptor = private.channelDescriptors[sourceID]
        local view = runtime.channelViews[runtime.channelReadSlot[sourceID]]
        local state = readViewState[view]
        state.runtime = runtime
        state.invocationSerial = runtime.invocationSerial
        state.value = channel
        state.descriptor = descriptor
        state.generation = probe.generation
        return view
    end
    local settings = private.settingsViews
    local view = settings and settings[sourceID]
    if view then
        if view.domainID ~= runtime.domainID
           or view.sessionEpoch ~= runtime.sessionEpoch then
            error("BlitzBetaCore: stale settings view " .. sourceID, 2) -- @hot-allow(concat): invariant failure only
        end
        local slot = runtime.settingsReadSlot[sourceID]
        if slot then
            runtime.pinnedSettings[slot] = view
            runtime.pinnedSettingsPresent[slot] = true
        end
    end
    return view
end

-- @hot
function contextMethods:GetDriverID()
    return ActiveRuntime(self).descriptor.id
end

-- @hot
function contextMethods:GetDomainID()
    return ActiveRuntime(self).domainID
end

-- @hot
function contextMethods:GetSessionEpoch()
    return ActiveRuntime(self).sessionEpoch
end

-- @hot
function contextMethods:StagePublish(channelID, value)
    local runtime = ActiveRuntime(self)
    local slot = runtime.writeSlot[channelID]
    if not slot then
        error("BlitzBetaCore: undeclared write " .. tostring(channelID), 2) -- @hot-allow(concat,string): invariant failure only
    end
    if value == nil then value = self:Draft(channelID) end
    if not runtime.stagedPresent[slot] then
        runtime.stageCount = runtime.stageCount + 1
        runtime.stagedPresent[slot] = true
    end
    runtime.stagedValues[slot] = value
end

-- @hot
function contextMethods:StageSettingsViews(stage)
    local runtime = ActiveRuntime(self)
    if runtime.descriptor.id ~= "core.settings.commit" then
        error("BlitzBetaCore: settings stage from foreign owner", 2)
    end
    if type(stage) ~= "table" then
        error("BlitzBetaCore: invalid settings stage", 2)
    end
    runtime.settingsStage = stage
end

-- @hot
function contextMethods:StagePlan(plan, bufferIndex)
    local runtime = ActiveRuntime(self)
    if runtime.descriptor.id ~= "core.plan" then
        error("BlitzBetaCore: plan stage from foreign owner", 2)
    end
    runtime.planStage = plan
    runtime.planBufferIndex = bufferIndex
end

-- @hot
function contextMethods:StageNextFrame()
    local runtime=ActiveRuntime(self)
    if runtime.descriptor.kind~="consumer" then
        error("BlitzBetaCore: invalid next-frame continuation",2)
    end
    runtime.stagedNextFrame=true
end

-- @hot
function contextMethods:GetDebt(key)
    local runtime = ActiveRuntime(self)
    return private.GetDebtForOwner(
        runtime.descriptor.id, key)
end

-- @hot
function contextMethods:StageDebtResolved(debtView)
    local runtime = ActiveRuntime(self)
    private.StageDebtResolution(runtime, debtView)
end

-- @hot
local function ResetStaging(runtime)
    for index = 1, #runtime.descriptor.writes do
        runtime.stagedValues[index] = nil
        runtime.stagedPresent[index] = nil
    end
    runtime.stageCount = 0
    runtime.settingsStage = nil
    runtime.planStage = nil
    runtime.planBufferIndex = nil
    runtime.stagedNextFrame = nil
    for index = 1, runtime.settingsReadCount do
        runtime.pinnedSettings[index] = nil
        runtime.pinnedSettingsPresent[index] = nil
    end
    private.ResetDebtResolutions(runtime)
end

-- @hot
local function CommitChannel(channelID, value, runtime)
    local channels = private.publishedChannels
    local probe = private.facade.ProbeSeam.channels[channelID]
    if not probe then error("BlitzBetaCore: missing channel " .. channelID, 2) end -- @hot-allow(concat): invariant failure only
    private.ValidateChannelWriter(
        runtime.descriptor.id, channelID, value)
    local noChange = private.channelNoChangeHooks[channelID]
    if probe.active and noChange and noChange(
        value, channels[channelID]) then
        return
    end
    channels[channelID] = value
    probe.generation = probe.generation + 1
    local session = private.environmentSession
    probe.sessionEpoch = value.sessionEpoch
        or (session and session.sessionEpoch) or probe.sessionEpoch
    probe.count = value.count or 1
    probe.active = true
    local commitHook = private.channelCommitHooks[channelID]
    if commitHook then commitHook(value) end
    private.AutoOweForPublication(
        channelID, probe.generation)
    if channelID == "core.session" and value.phase then
        private.AutoOweForPhase(
            channelID, value.phase, probe.generation)
    end
    if private.OnChannelPublished then
        private.OnChannelPublished(
            channelID, probe.generation)
    end
    if private.WakePublishedDependants then
        private.WakePublishedDependants(
            channelID, runtime.descriptor.id)
    end
end

local function OwnsInvocation(runtime)
    return runtime.inRun and runtime.activeWorkSerial==runtime.workSerial
        and RuntimeMayDispatch(runtime)
end

-- @hot
local function CommitStaging(runtime)
    local writes = runtime.descriptor.writes
    for index = 1, #writes do
        if not OwnsInvocation(runtime) then return false end
        if runtime.stagedPresent[index] then
            CommitChannel(writes[index], runtime.stagedValues[index], runtime)
            runtime.stagedValues[index] = nil
            runtime.stagedPresent[index] = nil
        end
    end
    if not OwnsInvocation(runtime) then return false end
    if runtime.settingsStage then
        private.CommitSessionSettings(runtime.settingsStage)
        runtime.settingsStage = nil
    end
    if not OwnsInvocation(runtime) then return false end
    if runtime.planStage then
        private.CommitPlanStage(runtime.planStage, runtime.planBufferIndex)
        runtime.planStage = nil
        runtime.planBufferIndex = nil
    end
    if not OwnsInvocation(runtime) then return false end
    private.CommitDebtResolutions(runtime)
    runtime.stageCount = 0
    return OwnsInvocation(runtime)
end

-- Cancellation invalidates queued/staged work without revoking an active
-- RunContext underneath its synchronous owner. The wrapper seals it on return.
function private.CancelDriverWork(driverID)
    local runtime=runtimeByID[driverID]
    if not runtime then return false end
    runtime.workSerial=runtime.workSerial+1
    runtime.wakeAfterRun=nil
    if not runtime.inRun and not Terminal(runtime) then runtime.probe.state="READY_DORMANT" end

    if not runtime.inRun then ResetStaging(runtime) end
    runtime.probe.frame.Hide(runtime.probe.frame)

    return true
end

local function ExecuteInvocation(runtime,frame)
    runtime.invocationSerial=runtime.invocationSerial+1
    runtime.activeWorkSerial=runtime.workSerial
    runtime.inRun=true
    runtime.probe.state="RUNNING"
    -- Native Hide can deliver a real reentrant wake; inRun owns it already.
    frame:Hide()
    ResetStaging(runtime)
    local session=private.environmentSession
    runtime.domainID=session and session.domainID
    runtime.sessionEpoch=session and session.sessionEpoch or 0
    if not OwnsInvocation(runtime) then return false end
    runtime.probe.runnerCell.fn(runtime.context)
    if not OwnsInvocation(runtime) or not CommitStaging(runtime) then return false end
    local finalizer=private.driverFinalizers[runtime.descriptor.id]
    if finalizer then finalizer() end
    if not OwnsInvocation(runtime) then return false end
    local again=runtime.wakeAfterRun or runtime.stagedNextFrame
    runtime.wakeAfterRun,runtime.stagedNextFrame=nil,nil
    -- Keep the invocation sealed through native queueing; reentrant requests
    -- coalesce, and no inline runner can enter before this wrapper returns.
    if again then frame:Show() end
    if not OwnsInvocation(runtime) then return false end
    local shown=frame:IsShown()
    local acknowledgements=runtime.acknowledgements
    for index=1,runtime.settingsReadCount do
        if runtime.pinnedSettingsPresent[index] then
            local view=runtime.pinnedSettings[index]
            acknowledgements[view.viewID]=view
        end
    end
    runtime.wakeAfterRun,runtime.stagedNextFrame=nil,nil
    runtime.inRun,runtime.activeWorkSerial=false,nil
    runtime.probe.successfulGeneration=runtime.probe.successfulGeneration+1
    runtime.probe.state=shown and "DIRTY" or "READY_DORMANT"
    return true
end

-- One physical frame remains the client error boundary; only explicit dirty
-- work runs. Direct errors leave the failed invocation sealed and unacknowledged.
local function RunFrame(frame)
    if not frame:IsShown() then return end
    local runtime=assert(frameRuntime[frame],"BlitzBetaCore: foreign driver frame")
    if runtime.probe.state~="DIRTY" or not RuntimeMayDispatch(runtime) then
        private.CancelDriverWork(runtime.descriptor.id)
        return
    end
    local completed = ExecuteInvocation(runtime, frame)

    if not completed then
        runtime.inRun,runtime.activeWorkSerial=false,nil
        runtime.wakeAfterRun,runtime.stagedNextFrame=nil,nil
        if not Terminal(runtime) then runtime.probe.state="READY_DORMANT" end
        ResetStaging(runtime)

    end
end

local function PrepareOne(prepared, driverID, probe, descriptor)
    local frame = CreateFrame("Frame", FrameName(driverID))
    local runtime = NewRuntime(probe, descriptor)
    runtime.frame = frame
    frame:Hide()
    prepared[#prepared + 1] = {
        id = driverID,
        probe = probe,
        frame = frame,
        runtime = runtime,
    }
end

function private.PrepareDriverFrames(candidates, collisions)
    local prepared = {}
    for driverID, descriptor in pairs(private.coreDrivers) do
        PrepareOne(prepared, driverID,
            private.facade.ProbeSeam.drivers[driverID], descriptor)
    end
    for index = 1, #candidates do
        local candidate = candidates[index]
        if not collisions[candidate] then
            for driverID, probe in pairs(candidate.probes.drivers) do
                PrepareOne(prepared, driverID, probe,
                    candidate.ids.drivers[driverID])
            end
        end
    end
    return prepared
end

function private.CommitDriverFrames(prepared)
    for index = 1, #prepared do
        local item = prepared[index]
        item.frame:SetScript("OnUpdate", RunFrame)
        frameRuntime[item.frame] = item.runtime
        runtimeByID[item.id] = item.runtime
        item.probe.frame = item.frame
        item.probe.state = "READY_DORMANT"
    end
    local dependants = {}
    for _, runtime in pairs(runtimeByID) do
        for index = 1, #runtime.descriptor.reads do
            local sourceID = runtime.descriptor.reads[index]
            local list = dependants[sourceID]
            if not list then list = {}; dependants[sourceID] = list end
            list[#list + 1] = runtime
        end
    end
    private.channelDependants = dependants
end

function private.LatchLiveFreeze(domainID, sessionEpoch)
    local session = private.environmentSession
    if not session or session.domainID ~= domainID
       or session.sessionEpoch ~= sessionEpoch
       or (session.phase ~= "running" and session.phase ~= "entering") then
        return false
    end
    if private.freezeLatched then
        return private.freezeDomainID == domainID
            and private.freezeSessionEpoch == sessionEpoch
    end
    private.freezeLatched = true
    private.freezeDomainID = domainID
    private.freezeSessionEpoch = sessionEpoch
    for _, runtime in pairs(runtimeByID) do
        if not RuntimeMayDispatch(runtime) then
            private.CancelDriverWork(runtime.descriptor.id)
        end
    end
    return true
end

function private.IsLiveFreezeLatched(domainID, sessionEpoch)
    return private.freezeLatched == true
        and private.freezeDomainID == domainID
        and private.freezeSessionEpoch == sessionEpoch
end

function private.ClearLiveFreeze(domainID, sessionEpoch)
    if not private.IsLiveFreezeLatched(domainID, sessionEpoch) then
        error("BlitzBetaCore: stale live freeze clear", 2)
    end
    private.freezeLatched = nil
    private.freezeDomainID = nil
    private.freezeSessionEpoch = nil
end

local function WakeRuntime(runtime)
    if not runtime or not RuntimeMayDispatch(runtime) then return false end
    if runtime.inRun then
        runtime.wakeAfterRun=true
        return true
    end
    runtime.probe.state="DIRTY"
    if not runtime.probe.frame:IsShown() then runtime.probe.frame:Show() end
    return true
end

-- @hot
function private.WakeDriver(driverID)
    return WakeRuntime(runtimeByID[driverID])
end

-- First world entry has a short opportunity to arm secure targets before
-- combat lockdown resumes. Run only these two infrastructure owners inline,
-- through the ordinary staging/commit wrapper; never drain the whole engine.
-- The caller owns the once-per-login boundary, not a retry or polling loop.
function private.InitializeWorldEntryDrivers()
    if not private.ready or InCombatLockdown() then return false end
    for _, id in ipairs({ "core.environment", "core.bindings" }) do
        local runtime = runtimeByID[id]
        if runtime.inRun then error("BlitzBetaCore: reentrant world-entry initialization", 2) end
        local previousInvocation = runtime.invocationSerial
        WakeRuntime(runtime)
        RunFrame(runtime.frame)
        if runtime.invocationSerial == previousInvocation then return false end
    end
    return true
end

function private.WakeUnacknowledgedSettingsDrivers(...)
    assert(select("#",...)==0,"BlitzBetaCore: settings wake is live-only")
    local settings = private.settingsViews
    for _, runtime in pairs(runtimeByID) do
        local driverID = runtime.descriptor.id
        local plan = private.activePlan
        local eligible=driverID:sub(1,5)~="core." and plan and plan.drivers[driverID]
        if not eligible and driverID:sub(1, 5) == "core." then eligible = true end
        if eligible then
            for index = 1, #runtime.descriptor.reads do
                local sourceID = runtime.descriptor.reads[index]
                if sourceID:sub(1, 5) == "view." then
                    local view = settings and settings[sourceID]
                    if view and runtime.acknowledgements[sourceID] ~= view then
                        WakeRuntime(runtime)
                        break
                    end
                end
            end
        end
    end
end

function private.IsSettingsViewAcknowledged(driverID, viewID, view)
    local acknowledgements = private.settingsAcknowledgements[driverID]
    return acknowledgements ~= nil and acknowledgements[viewID] == view
end

function private.WakePublishedDependants(channelID, writerID, ...)
    assert(select("#",...)==0,"BlitzBetaCore: publication wake is live-only")
    if channelID == "core.session" or channelID == "core.lockdown" then return end
    local dependants = private.channelDependants
    local list = dependants and dependants[channelID]
    if not list then return end
    local plan = private.activePlan
    for index = 1, #list do
        local runtime = list[index]
        local driverID = runtime.descriptor.id
        local eligible=driverID:sub(1,5)~="core." and plan and plan.drivers[driverID]
        if eligible and driverID ~= writerID then private.WakeDriver(driverID) end
    end
end