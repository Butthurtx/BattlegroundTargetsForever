-- Runtime events retain no payload and run no source/model logic. They set the
-- quiesce latch and coalesce invalidation onto the owner's next frame.
local _, private = ...

local environmentEvents = {
    PLAYER_ENTERING_WORLD = true,
    ZONE_CHANGED_NEW_AREA = true,
    PVP_MATCH_ACTIVE = true,
    PVP_MATCH_STATE_CHANGED = true,
}

local lockdownEvents = {
    PLAYER_REGEN_DISABLED = true,
    PLAYER_REGEN_ENABLED = false,
}


function private.PrepareRuntimeEvents()
    private.bootstrapFrame:RegisterEvent("UPDATE_BINDINGS")
    for event in pairs(environmentEvents) do
        private.bootstrapFrame:RegisterEvent(event)
    end
    private.bootstrapFrame:RegisterEvent("PVP_MATCH_COMPLETE")
    private.bootstrapFrame:RegisterEvent("LOADING_SCREEN_ENABLED")
    private.bootstrapFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    private.bootstrapFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    private.bootstrapFrame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    private.bootstrapFrame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
end

-- 2.1: the feed adapters are gone. The live path (Map/, Effects/) owns its
-- own events on its own frames; this handler serves the UI and the session.
function private.HandleRuntimeEvent(event, ...)
    if not private.ready then return end
    if event=="GROUP_ROSTER_UPDATE" then
        -- This extra subscription exists only while native context data is
        -- pending. The real event invalidates that same current owner; no
        -- payload, synthetic event, timer or periodic request is involved.
        local pending=private.environmentAvailabilityPending
        local session=private.environmentSession
        if pending and session and pending.domainID==session.domainID
            and pending.sessionEpoch==session.sessionEpoch then
            private.WakeDriver("core.environment")
        end
        return
    end
    if event == "UPDATE_BINDINGS" then
        private.InvalidateNativePingBindings()
        return
    end
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_DISABLED"
        or event == "LOADING_SCREEN_ENABLED" then
        private.RetireSuiteTest(event=="PLAYER_REGEN_DISABLED" and "combat" or nil)
    end
    if event == "PVP_MATCH_COMPLETE" then
        local session = private.environmentSession
        if session and private.LatchLiveFreeze(
            session.domainID, session.sessionEpoch) then
            private.quiesceLatched = true
            private.WakeDriver("core.environment")
        end
        return
    end
    if environmentEvents[event] then
        private.quiesceLatched = true
        private.WakeDriver("core.environment")
        if event == "PLAYER_ENTERING_WORLD" then
            private.WakeDriver("core.gui.chrome")
        end
        return
    end
    if lockdownEvents[event] ~= nil then
        private.lockedLatch = lockdownEvents[event]
        private.WakeDriver("core.lockdown")
        return
    end
end
