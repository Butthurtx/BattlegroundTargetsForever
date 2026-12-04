-- Whole-manifest planner. It evaluates one pinned session/settings snapshot,
-- swaps a complete eligibility plan, and never calls an owner runner inline.
local _, private = ...

local seamPlan = private.facade.ProbeSeam.plan
local planBuffers = {
    {
        generation = 0, sessionEpoch = 0, venue = "none",
        drivers = {},
    },
    {
        generation = 0, sessionEpoch = 0, venue = "none",
        drivers = {},
    },
}
local activeBuffer = 1
private.activePlan = planBuffers[activeBuffer]

local function Contains(array, wanted)
    for index = 1, #array do
        if array[index] == wanted then return true end
    end
    return false
end

local function RuleMatches(rule, session, views)
    local phases = rule.when.phases
    if phases then
        if not Contains(phases, session.phase) then return false end
    elseif session.phase ~= "running" then
        return false
    end
    if not Contains(rule.when.venues, session.venue) then return false end
    local predicates = rule.when.settingsAll
    for index = 1, #predicates do
        local predicate = predicates[index]
        local found = false
        for _, view in pairs(views) do
            if view.domainID == session.domainID
               and view.sessionEpoch == session.sessionEpoch then
                local value = view.values[predicate.settingPath]
                if value ~= nil then
                    if value ~= predicate.equals then return false end
                    found = true
                    break
                end
            end
        end
        if not found then return false end
    end
    return true
end

local function StoredSetting(path, session)
    for _, view in pairs(private.settingsViews) do
        -- Off-venue copies of common leaves are not current demand. Workshop A55.
        if view.domainID == session.domainID and view.sessionEpoch == session.sessionEpoch then
            local value = view.values[path]
            if value ~= nil then return value end
        end
    end
end

local function CoreRuleMatches(rule, session)
    if session.phase ~= "running"
       or not Contains(rule.when.venues, session.venue) then
        return false
    end
    for index = 1, #rule.when.settingsAll do
        local predicate = rule.when.settingsAll[index]
        if StoredSetting(predicate.settingPath, session) ~= predicate.equals then
            return false
        end
    end
    return true
end

local function AddAll(target, source)
    for index = 1, #source do target[source[index]] = true end
end

local function SameSet(left, right)
    for key in pairs(left) do if not right[key] then return false end end
    for key in pairs(right) do if not left[key] then return false end end
    return true
end

local function SamePlan(left, right)
    return left.sessionEpoch == right.sessionEpoch
        and left.venue == right.venue
        and SameSet(left.drivers, right.drivers)
end

local function ClearSet(values)
    for key in pairs(values) do values[key] = nil end
end

local function BuildPlan(session)
    local candidateBuffer = activeBuffer == 1 and 2 or 1
    local plan = planBuffers[candidateBuffer]
    plan.generation = private.activePlan.generation
    plan.sessionEpoch = session.sessionEpoch
    plan.venue = session.venue
    ClearSet(plan.drivers)
    local views = private.settingsViews
    local candidates = private.registry.candidates
    for candidateIndex = 1, #candidates do
        local candidate = candidates[candidateIndex]
        if not candidate.collision then
            local rules = candidate.descriptor.demand.rules
            for ruleIndex = 1, #rules do
                local rule = rules[ruleIndex]
                if RuleMatches(rule, session, views) then
                    AddAll(plan.drivers, rule.armDrivers)
                end
            end
        end
    end
    local coreRules = private.coreDemandRules
    for ruleIndex = 1, #coreRules do
        local rule = coreRules[ruleIndex]
        if CoreRuleMatches(rule, session) then
            AddAll(plan.drivers, rule.armDrivers)
        end
    end
    return plan, candidateBuffer
end

local function ApplyRegistrationStates(plan)
    local candidates = private.registry.candidates
    for index = 1, #candidates do
        local candidate = candidates[index]
        if not candidate.collision then
            local active = false
            for driverID in pairs(candidate.ids.drivers) do
                if plan.drivers[driverID] then active = true break end
            end
            private.SetRegistrationState(candidate,
                active and "ACTIVE" or "READY_DORMANT", nil)
        end
    end
end

local function ApplyDriverEligibility(plan)
    for driverID, runtime in pairs(private.driverRuntimeByID) do
        if driverID:sub(1, 5) ~= "core." then
            if plan.drivers[driverID] then
                if runtime.probe.state ~= "DIRTY"
                   and runtime.probe.state ~= "RUNNING" then
                    runtime.probe.state = "ELIGIBLE_DORMANT"
                end
            elseif private.IsFrozenDebtOwner(driverID) then
                -- A frozen-epoch owner is outside ordinary demand but remains
                -- independently eligible until its exact teardown debt clears.
            elseif runtime.probe.state ~= "BLOCKED_COLLISION" then
                private.CancelDriverWork(driverID)
            end
        end
    end
end

-- @hot
local function PlanRun(ctx)
    local session = ctx:Read("core.session")
    local candidate, candidateBuffer = BuildPlan(session)
    if SamePlan(candidate, private.activePlan) then return end
    candidate.generation = private.activePlan.generation + 1
    ctx:StagePlan(candidate, candidateBuffer)
end

function private.CommitPlanStage(candidate, candidateBuffer)
    activeBuffer = candidateBuffer
    private.activePlan = candidate
    seamPlan.generation = candidate.generation
    ApplyRegistrationStates(candidate)
    ApplyDriverEligibility(candidate)
end

private.RegisterCoreDriver({
    id = "core.plan",
    kind = "infrastructure",
    reads = { "core.session" },
    writes = {},
    invalidateOn = {},

    debtKeys = {},
    run = PlanRun,
})

function private.OnEnvironmentSessionCommitted()
    seamPlan.dirtyGeneration = seamPlan.dirtyGeneration + 1
    private.WakeDriver("core.settings.commit")
end

function private.OnSettingsSnapshotCommitted()
    private.WakeDriver("core.plan")
end
