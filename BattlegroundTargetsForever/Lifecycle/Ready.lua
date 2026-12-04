-- Atomic ready boundary. Preparation may allocate and validate, but the final
-- publication tail only swaps staged records and sets ready last.
local _, private = ...

local candidates = private.candidates
local seam = private.facade.ProbeSeam

local sessionProbe = seam.channels["core.session"]

local function IsLoaded(addonName)
    if private.loadedAddons[addonName] then return true end
    return C_AddOns.IsAddOnLoaded(addonName) == true
end

local function FindConflict(candidate)
    local conflicts = candidate.descriptor.conflicts
    for index = 1, #conflicts do
        if IsLoaded(conflicts[index]) then return conflicts[index] end
    end
end

function private.NewDomainID()
    return setmetatable({}, {
        __newindex = function()
            error("BlitzBetaCore: immutable DomainID", 2)
        end,
        __metatable = false,
    })
end

local function CheckCompositeRoutes()
    local routes = {}
    for index = 1, #candidates do
        local candidate = candidates[index]
        local tabs = candidate.descriptor.tabs
        for tabIndex = 1, #tabs do
            local tab = tabs[tabIndex]
            local routeID = tab.hostFeatureID .. "\031" .. tab.subTabID
            local route = routes[routeID]
            if not route then
                routes[routeID] = {
                    routeOrder = tab.routeOrder,
                    labelKey = tab.labelKey,
                    hostSurfaceKind = tab.hostSurfaceKind,
                }
            elseif route.routeOrder ~= tab.routeOrder
               or route.labelKey ~= tab.labelKey
               or route.hostSurfaceKind ~= tab.hostSurfaceKind then
                error("BlitzBetaCore: mismatched composite tab route "
                    .. tab.hostFeatureID .. "." .. tab.subTabID, 2)
            end
        end
    end
end

local function PrepareReady()
    local collisions = {}
    for index = 1, #candidates do
        local candidate = candidates[index]
        local conflict = FindConflict(candidate)
        if conflict then collisions[candidate] = conflict end
    end
    CheckCompositeRoutes()
    private.PrepareTabRoutes(candidates, collisions)

    local domainID = private.NewDomainID()
    local session = private.NewSessionView(domainID, "none", "inactive", 0, 1)
    local settings = private.StageInitialSettings(
        candidates, collisions, domainID)
    private.PrepareRuntimeEvents()
    local shell = private.PrepareShell()
    local driverFrames = private.PrepareDriverFrames(candidates,collisions)
    return {
        collisions = collisions,
        domainID = domainID,
        session = session,
        settings = settings,
        shell = shell,
        driverFrames = driverFrames,
        registry = { generation = 1, candidates = candidates },
    }
end

local function CommitReady(stage)
    private.CommitInitialSettings(stage.settings)
    private.registry = stage.registry
    private.liveDomainID = stage.domainID
    private.initialSession = stage.session
    private.publishedChannels["core.session"] = stage.session
    private.environmentSession = stage.session
    seam.live = stage.domainID
    private.shell = stage.shell
    private.CommitDriverFrames(stage.driverFrames)

    sessionProbe.generation = 1
    sessionProbe.sessionEpoch = 0
    sessionProbe.count = 1
    sessionProbe.active = true

    for index = 1, #candidates do
        local candidate = candidates[index]
        local conflict = stage.collisions[candidate]
        candidate.collision = conflict
        if conflict then
            private.SetRegistrationState(candidate, "BLOCKED_COLLISION",
                "CONFLICT_" .. conflict)
            for _, probe in pairs(candidate.probes.drivers) do
                probe.state = "BLOCKED_COLLISION"
            end
        else
            private.SetRegistrationState(candidate, "READY_DORMANT", nil)
        end
    end

    private.state = "CORE_READY"
    private.ready = true
    if private.OnCoreReady then private.OnCoreReady() end
    private.WakeDriver("core.gui.chrome")

    for index = 1, #candidates do
        local candidate = candidates[index]
        if candidate.collision and not candidate.collisionMessageShown then
            candidate.collisionMessageShown = true
            private.Say(string.format(private.facade.Locale:Resolve(
                "%s live tracking is disabled while %s is loaded; options remain available."),
                candidate.descriptor.addonName, candidate.collision))
        end
    end
end

local function FinalizeReady()
    if private.state ~= "CORE_COLLECTING" then
        error("BlitzBetaCore: PLAYER_LOGIN reached from " .. private.state, 2)
    end
    private.ready = false
    private.state = "CORE_FAILED"
    CommitReady(PrepareReady())
end

local function BlockLateConflict(addonName)
    for index = 1, #candidates do
        local candidate = candidates[index]
        if not candidate.collision then
            local conflicts = candidate.descriptor.conflicts
            for conflictIndex = 1, #conflicts do
                if conflicts[conflictIndex] == addonName then
                    candidate.collision = addonName
                    private.SetRegistrationState(candidate, "BLOCKED_COLLISION",
                        "CONFLICT_" .. addonName)
                    for _, probe in pairs(candidate.probes.drivers) do
                        probe.state = "BLOCKED_COLLISION"
                    end
                    seam.plan.dirtyGeneration = seam.plan.dirtyGeneration + 1
                    private.WakeDriver("core.plan")
                    if not candidate.collisionMessageShown then
                        candidate.collisionMessageShown = true
                        private.Say(string.format(private.facade.Locale:Resolve(
                            "%s live tracking is disabled while %s is loaded; options remain available."),
                            candidate.descriptor.addonName, addonName))
                    end
                    break
                end
            end
        end
    end
end

function private.HandleBootstrapEvent(event, ...)
    local name = ...
    if event == "PLAYER_LOGIN" then
        FinalizeReady()
    elseif event == "ADDON_LOADED" and private.ready and type(name) == "string" then
        BlockLateConflict(name)
    elseif private.ready then
        private.HandleRuntimeEvent(event, ...)
    end
end
