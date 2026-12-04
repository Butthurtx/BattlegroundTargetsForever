-- Lockdown is the sole owner of combat-lock state. Regen events update only a
-- plain latch; this isolated owner publishes the authoritative view later.
local _, private = ...

-- Immediate protection at native write/readability boundaries. A published
-- view or regen latch alone can lag an entering-world combat transition.
function private.IsCombatLockedNow()
    return InCombatLockdown() == true
end

local function ImmutableLockdownError()
    error("BlitzBetaCore: immutable core.lockdown view", 2)
end

-- @hot
local function NewLockdownView(locked, generation)
    local backing = { -- @hot-allow(table): immutable view allocated only when lock state changes
        locked = locked,
        generation = generation,
    }
    return setmetatable({}, { -- @hot-allow(table): immutable proxy allocated with its changed view
        __index = backing,
        __newindex = ImmutableLockdownError,
        __metatable = false,
    })
end

-- @hot
local function LockdownRun(ctx)
    local locked = private.lockedLatch
    if locked == nil then locked = InCombatLockdown() == true end
    local current = private.lockdownView
    if current and current.locked == locked then return end
    local probe = private.facade.ProbeSeam.channels["core.lockdown"]
    ctx:StagePublish("core.lockdown",
        NewLockdownView(locked, probe.generation + 1))
end

private.RegisterCoreChannel({
    id = "core.lockdown",
    owner = "core",
    writer = "core.lockdown",
    domain = "perSession",
    capacity = 1,
    keyType = "none",
    fields = {
        { name = "locked", type = "boolean", required = true },
        { name = "generation", type = "integer", required = true },
    },
    meta = {},
})

private.RegisterCoreDriver({
    id = "core.lockdown",
    kind = "tier0",
    reads = {},
    writes = { "core.lockdown" },
    invalidateOn = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" },

    debtKeys = {},
    run = LockdownRun,
})

-- @hot
private.channelCommitHooks["core.lockdown"] = function(value)
    private.lockdownView = value
    if not value.locked then
        -- Chrome can have run before this first publication. It owns no debt,
        -- so waking debt owners alone cannot construct the login minimap entry.
        private.WakeDriver("core.gui.chrome")
        private.WakeDebtOwners()
    end
end

-- Preserve earlier cold owners (including the initial binding publication).
local priorReady = private.OnCoreReady
function private.OnCoreReady()
    if priorReady then priorReady() end
    private.WakeDriver("core.lockdown")
end
