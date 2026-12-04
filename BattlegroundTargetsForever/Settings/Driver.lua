-- Session publication wakes this isolated owner. It resolves the complete
-- context-bound immutable view before the planner may observe the new session.
local _, private = ...

-- @hot
local function SettingsCommitRun(ctx)
    local session = ctx:Read("core.session")
    assert(ctx:GetDomainID()==private.liveDomainID,
        "BlitzFramesTwo Beta: settings driver requires the live domain")
    local stage=private.StageSettingsCommit(session)
    ctx:StageSettingsViews(stage)
end

private.RegisterCoreDriver({
    id = "core.settings.commit",
    kind = "consumer",
    reads = { "core.settings.desired", "core.session" },
    writes = {},
    invalidateOn = {},

    debtKeys = {},
    run = SettingsCommitRun,
})
