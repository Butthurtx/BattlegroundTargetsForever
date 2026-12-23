local _, core = ...
local private = core.modules.targets
local Map = BlitzBetaCore.Map
assert(type(issecretvalue) == "function",
    "BlitzFramesTwo Beta: native secret-value predicate is required")

local Bars = {}
private.Bars = Bars
BlitzBetaCore.Bars = Bars

local ROLE_CAPACITY = 40
local CLASS_COLOUR = {
    DRUID = { 1.00, 0.49, 0.04 }, HUNTER = { 0.67, 0.83, 0.45 }, MAGE = { 0.25, 0.78, 0.92 },
    PALADIN = { 0.96, 0.55, 0.73 },
    PRIEST = { 1.00, 1.00, 1.00 }, ROGUE = { 1.00, 0.96, 0.41 },
    SHAMAN = { 0.00, 0.44, 0.87 }, WARLOCK = { 0.53, 0.53, 0.93 },
    WARRIOR = { 0.78, 0.61, 0.43 },
    -- Retail-only classes
    DEATHKNIGHT = { 0.77, 0.12, 0.23 }, DEMONHUNTER = { 0.64, 0.19, 0.79 },
    EVOKER = { 0.20, 0.58, 0.50 }, MONK = { 0.00, 1.00, 0.60 },
}

local listeners = { assign = {}, early = {}, release = {}, status = {}, paint = {}, resize = {} }
-- early: needed the moment a player claims a bar, not when the bar is
-- painted (the click commands). A bar that waits for its turn in the
-- load-in runs these at once and the rest at its turn.
function Bars:OnAssign(fn, early)
    listeners.assign[#listeners.assign + 1] = fn
    if early then listeners.early[fn] = true end
end
function Bars:OnPaint(fn) listeners.paint[#listeners.paint + 1] = fn end
function Bars:OnResize(fn) listeners.resize[#listeners.resize + 1] = fn end
function Bars:OnRelease(fn) listeners.release[#listeners.release + 1] = fn end
function Bars:OnStatus(fn) listeners.status[#listeners.status + 1] = fn end

-- The kept construction reads settings through a flattened view, where a
-- table-valued leaf such as barGeometry reads as barGeometry.width. The
-- store's path reader walks nested keys, so the view is that reader.
local values = setmetatable({}, { __index = function(_, path) return core.GetStoredSetting(path) end })
Bars.values = values
-- Geometry generations are per settings section, as the old view had them.
local generations = setmetatable({}, { __index = function(_, key)
    local sectionID = string.gsub(key, "^settings%.", "")
    local probe = core.facade.ProbeSeam.settings[sectionID]
    assert(probe and type(probe.generation) == "number",
        "BlitzFramesTwo Beta: canonical section generation is required")
    return probe.generation
end })

local session
local elevated = false
local elevationPool
local pendingSession, pendingSettings, pendingPrebuild, pendingLayoutCapacity
-- Per-entity presentation state the effects write: status (DEAD), objective,
-- stacks, team row, range and respawn. Shared by
-- every bar the player has.
local intel = {}
-- Drawing surfaces: { pool, view, role, canvas, entryByEntity, counts }.
local surfaces = {}
-- Authored presentation never enters live assignment/intel/demand ownership.
local authoredSurfaces, authoredSelections = {}, setmetatable({}, {__mode="k"})
local Authored = { canvasHooks = setmetatable({}, {__mode="k"}) }
local function SurfaceActive(surface)
    if not surface.active then return false end
    local canvas=surface.canvas
    return not canvas or not canvas._blitzPreviewSuspended and canvas:IsVisible()
end
local live
local entityByEntry = {}
-- A pool entry can be reused by another surface during a provider callback.
-- Association and paint have separate lifetimes: a repaint of this same
-- assignment must not cancel its initial placement/show.
local assignmentByEntry = {}
local function Assigned(lease)
    if not lease or assignmentByEntry[lease.entry] ~= lease or not lease.active then return false end
    local visible = SurfaceActive(lease.surface)
    return visible and assignmentByEntry[lease.entry] == lease and lease.active and lease.surface.active
end
function Bars:CaptureAssignment(entry)
    local lease=assignmentByEntry[entry]
    if Assigned(lease)then return lease end
end
function Bars:IsAssignmentCurrent(lease)return Assigned(lease)end
local function PaintCurrent(lease, operation)
    return Assigned(lease) and lease.paint == operation
end
local EMPTY = {}
Bars.entryByEntity = EMPTY   -- the live pool's map, for callers that poll bars
local BG_VENUES = {"battleground", "epicBattleground", "dueling"}
local function BarsEnabled(settings)
    for _, venue in ipairs(BG_VENUES) do
        local prefix = "targets." .. venue
        if settings[prefix .. ".enabled"] == true
            and (settings[prefix .. ".enemy.enabled"] == true or settings[prefix .. ".friendly.enabled"] == true) then
            return true
        end
    end
    return false
end

local function NewView(venue)
    return { venue = venue, values = values, generations = generations,
        domainID = core.liveDomainID, sessionEpoch = 0 }
end

-- Capacity is a geometry input captured at the live boundary, never a
-- per-entry query or the number of roster members currently visible.
local function CaptureLayoutCapacity(view)
    local capacity
    if view.venue=="battleground" and
        (values["targets.battleground.enemy.layout"]=="columns"
            or not values["targets.battleground.friendly.useEnemySettings"]
                and values["targets.battleground.friendly.layout"]=="columns") then
        capacity=core.ReadBattlegroundCapacity()
        if capacity==nil then return false end
    end
    view.layoutCapacity=capacity
    return true
end

local function MatchVenue(candidate)
    if not candidate then return nil end
    local venue = candidate.venue
    if venue ~= "battleground" and venue ~= "epicBattleground" and venue ~= "dueling" then return nil end
    if candidate.phase ~= "running" and candidate.phase ~= "entering" then return nil end
    return venue
end

-- The enable toggles are rendering gates: a disabled venue or role has no
-- bars. A preview surface draws one role and as many bars as its pool has.
local function Capacity(surface, role)
    if surface.role and surface.role ~= role then return 0 end
    local prefix = "targets." .. surface.view.venue
    if not values[prefix .. ".enabled"] or not values[prefix .. "." .. role .. ".enabled"] then return 0 end
    local requested = values[prefix .. "." .. role .. ".requestedCapacity"]
    local available = 0
    for ordinal = 1, ROLE_CAPACITY do
        if surface.pool.entries[role == "enemy" and ordinal or ROLE_CAPACITY + ordinal] then available = ordinal end
    end
    return math.min(requested, available)
end

-- Battleground Targets Forever: enemy bars drawn in the raid-frame style.
function Bars.RaidStyle(view, role)
    return role == "enemy" and values["targets." .. view.venue .. ".enemy.raidStyle"] == true
end

local function RolePresentation(view, role)
    local venue = view.venue
    if Bars.RaidStyle(view, role) then
        local prefix = "targets." .. venue .. ".enemy"
        local power = values[prefix .. ".powerMode"]
        return values[prefix .. ".nameTextSize"], "none", power, "middle"
    end
    local useEnemy = role == "enemy" or values["targets." .. venue .. ".friendly.useEnemySettings"]
    local prefix = "targets." .. venue .. "." .. (useEnemy and "enemy" or "friendly")
    -- Enemy power is all/none; friendly power is on/off.
    local power
    if useEnemy then
        power = values[prefix .. ".powerMode"]
    else
        power = values[prefix .. ".powerEnabled"] and "all" or "none"
    end
    return values[prefix .. ".nameTextSize"], private.ResolveTargetArtType(
            values[prefix .. ".classArtType"], values["core.shared.artFamily"]), power,
        values[prefix .. ".labelAlignment"]
end

-- Friendly presentation can inherit from a disabled enemy column too.
-- Use the same effective choice for collection, label space and the badge.
function Bars.RoleIconMode(view, role)
    local prefix = "targets." .. view.venue
    local useEnemy = role == "enemy" or values[prefix .. ".friendly.useEnemySettings"]
    return values[prefix .. "." .. (useEnemy and "enemy" or "friendly") .. ".showRoleIcons"]
end

-- Absorbs are not drawn in epic battlegrounds: forty bars would each play
-- the glass (its amount is secret, so it plays on every bar). Also read by
-- the absorb effect, which skips its reads there.
function Bars.DrawsAbsorbs(view)
    return view.venue ~= "epicBattleground"
end

-- Battleground Targets Forever: duels give the class/CC icon its own size
-- and offset; other venues keep it the bar's height, beside the bar.
function Bars.ApplyClassIcon(slot, view, role)
    private.SetTargetsSelectionHidden(slot, view.venue == "dueling")
    if view.venue == "dueling" then
        local prefix = "targets.dueling." .. role
        private.SetTargetsClassIcon(slot, values[prefix .. ".classIconSize"],
            values[prefix .. ".classIconOffsetX"], values[prefix .. ".classIconOffsetY"])
    else
        private.SetTargetsClassIcon(slot, nil, 0, 0)
    end
end

local function PresentationStatus(state)
    if not values["targets.common.showStatuses"] then return nil end
    return state and state.status or nil
end

-------------------------------------------------------------------------------
-- Demand: does any active surface have an enabled consumer for this data?
-- (Workshop/collection-gating-map.md.) The collectors' gates ask this.
--   * Enabled consumers, not populated bars: a role switched on still asks
--     for its roster while it is empty (otherwise the roster would wait for
--     bars and the bars for the roster).
--   * Active surfaces: the live bars and any options preview drawing live
--     players. A scene (Test Mode, a preview out of a match) is synthetic
--     and never asks the client for anything.
--   * Effective settings, as the bars read them: friendly bars with Use
--     Enemy Bar Settings take the enemy's power mode.
-------------------------------------------------------------------------------
local ROLES_BOTH = { "enemy", "friendly" }
local demandNeeds = {
    bars = function() return true end,
    power = function(view, role) return select(3, RolePresentation(view, role)) ~= "none" end,
    absorb = function(view) return Bars.DrawsAbsorbs(view) end,
    role = function(view, role)
        local mode = Bars.RoleIconMode(view, role)
        return mode == "small" or mode == "large"
    end,
    -- Both modes use plate lifetime; only normal-BG Ability asks a spell.
    range = function(view, role)
        return role == "enemy" and values["targets." .. view.venue .. ".enemy.rangeMode"] ~= "off"
    end,
    rangeAbility = function(view, role)
        return (view.venue == "battleground" or view.venue == "dueling") and role == "enemy"
            and values["targets." .. view.venue .. ".enemy.rangeMode"] == "ability"
    end,
    team = function(view, role)
        local mode = values["targets." .. view.venue .. ".enemy.teamTargeting"]
        return role == "enemy" and (mode == "small" or mode == "large")
    end,
}
function Bars:Demand(need,side)
    local test = demandNeeds[need]
    if not test then error("BlitzFramesTwoBeta: unknown demand " .. tostring(need), 2) end
    for _, surface in ipairs(surfaces) do
        local view = surface.view
        local prefix = "targets." .. view.venue
        if SurfaceActive(surface) and values[prefix .. ".enabled"] then
            for _, role in ipairs(ROLES_BOTH) do
                if(not surface.role or surface.role==role)and(not side or side==role)
                    and values[prefix .. "." .. role .. ".enabled"] and test(view, role) then return true end
            end
        end
    end
    return false
end

-- Demand may have changed (settings, session, a preview, core ready): the
-- map re-checks, then every collector that subscribed.
local demandListeners = {}
function Bars:OnDemandChange(fn) demandListeners[#demandListeners + 1] = fn end
local function DemandChanged()
    Map:RefreshDemand()
    for index = 1, #demandListeners do demandListeners[index]() end
end

function Bars:ViewOfPool(pool)
    for _, surface in ipairs(surfaces) do
        if surface.pool == pool then return surface.view end
    end
    for _, surface in pairs(authoredSurfaces) do
        if surface.pool == pool then return surface.view end
    end
    return nil
end

local function Paint(record, entry, surface)
    local lease = assignmentByEntry[entry]
    if not Assigned(lease) or lease.waiting or lease.surface ~= surface or lease.record ~= record then return end
    local operation = {}; lease.paint = operation
    local view = surface.view
    local role = record.side
    -- Paint at the actual committed size, not the not-yet-applied settings.
    local width, height = entry.appliedWidth, entry.appliedHeight
    local nameSize, classArtType, power, labelAlignment = RolePresentation(view, role)
    local showPower = power == "all"
    local colour = assert(CLASS_COLOUR[record.classToken],
        "BlitzFramesTwo Beta: admitted class palette is required")
    local artFamily = values["core.shared.artFamily"]
    local state = intel[record]
    local status = PresentationStatus(state)
    private.ApplyTargetsPresentation(
        entry.surfaceSlotID, record.name, record.classToken,
        colour[1], colour[2], colour[3], width, height,
        nameSize, artFamily, values["core.shared.artShape"], classArtType, showPower, status,
        values["core.shared.media.font"],
        values[Bars.RaidStyle(view, role) and "core.shared.media.raidTexture" or "core.shared.media.texture"],
        values["core.shared.objectiveArtFamily"], values["core.shared.objectiveArtShape"],
        Bars.DrawsAbsorbs(view),
        Bars.RoleIconMode(view, role),
        labelAlignment)
    if not PaintCurrent(lease, operation) then return end
    private.ApplyTargetsRaidLook(entry.surfaceSlotID, Bars.RaidStyle(view, role))
    if not PaintCurrent(lease, operation) then return end
    private.SetTargetsObjectiveOffset(entry.surfaceSlotID,
        values["targets." .. view.venue .. "." .. role .. ".objectiveOffsetX"],
        values["targets." .. view.venue .. "." .. role .. ".objectiveOffsetY"])
    Bars.ApplyClassIcon(entry.surfaceSlotID, view, role)
    for index = 1, #listeners.paint do
        if not PaintCurrent(lease, operation) then return end
        listeners.paint[index](record, entry, surface)
    end
    return PaintCurrent(lease, operation)
end

-- Rendering always honours the options; collection may run ahead of them.
function Bars:Option(role, key)
    local view = self:View()
    if not view then return nil end
    return values["targets." .. view.venue .. "." .. role .. "." .. key]
end

-- Each enemy view reads its own explicit range preference.
local function OutOfRange(record, surface, state)
    if record.side ~= "enemy" then return nil end
    local mode = values["targets." .. surface.view.venue .. "." .. record.side .. ".rangeMode"]
    if mode == "off" then return nil end
    assert(mode == "nameplate" or mode == "ability"
        and (surface.view.venue == "battleground" or surface.view.venue == "dueling"),
        "BlitzFramesTwoBeta: unsupported range mode")
    -- A selected target is readable, but can still be outside spell range.
    if mode == "nameplate" and state.targeted then return nil end
    local out = state.outOfRange
    if mode == "ability" and not out and state.abilityObserved then
        return nil, true, state.abilityInRange
    end
    return out or nil
end

local function PaintRange(record, entry, surface, state, abilityOnly)
    local out, observed, inRange = OutOfRange(record, surface, state)
    local opacity = values["targets." .. surface.view.venue .. ".enemy.rangeOpacity"]
    if abilityOnly then
        private.ApplyTargetsAbilityRange(entry.surfaceSlotID, out, opacity, observed == true, inRange)
    else
        private.ApplyTargetsRange(entry.surfaceSlotID, out, opacity, observed == true, inRange)
    end
end

local function Intelligence(record, entry, surface)
    if not SurfaceActive(surface) then return end
    local view = surface.view
    local state = intel[record]
    local prefix = "targets." .. view.venue .. "." .. record.side
    local teamMode = values[prefix .. ".teamTargeting"]
    local team = (teamMode == "small" or teamMode == "large") and state.team or nil
    local outOfRange, observed, inRange = OutOfRange(record, surface, state)
    private.ApplyTargetsIntelligence(
        entry.surfaceSlotID, state.classification, state.stacks, team,
        outOfRange, values["targets." .. view.venue .. ".enemy.rangeOpacity"],
        values[prefix .. ".objectiveTextSize"], state.respawnDeadline,
        values["core.shared.media.font"], values["core.shared.objectiveArtFamily"],
        values["core.shared.objectiveArtShape"], teamMode, observed == true, inRange)
end

local function Headings(surface)
    if not SurfaceActive(surface) then return end
    local operation = {}; surface.headingOperation = operation
    local view, pool, counts = surface.view, surface.pool, surface.counts
    local prefix = "targets." .. view.venue
    local headings = values["targets.common.showHeadings"] and values[prefix .. ".enabled"]
    local enemyShown = headings and values[prefix .. ".enemy.enabled"]
        and not values[prefix .. ".enemy.hideFactionInfo"]
    local useEnemy = values[prefix .. ".friendly.useEnemySettings"]
    local friendlyHidden = useEnemy and values[prefix .. ".enemy.hideFactionInfo"]
        or values[prefix .. ".friendly.hideFactionInfo"]
    local friendlyShown = headings and values[prefix .. ".friendly.enabled"] and not friendlyHidden
    local enemySize = values[prefix .. ".enemy.headingTextSize"]
    local friendlySize = useEnemy and enemySize or values[prefix .. ".friendly.headingTextSize"]
    private.ApplyTargetsHeadings(pool.domainID, counts.enemy, counts.friendly,
        enemyShown, friendlyShown, enemySize, friendlySize)
    if not SurfaceActive(surface) or surface.headingOperation ~= operation then return end
    private.ApplyTargetsWaiting(pool.domainID, view, counts.enemy, counts.friendly)
end

-- Paint a player onto an entry. Assignment is the only whole-bar paint.
-- turn: the bar waited for its turn in the load-in, so its early listeners
-- already ran when the player claimed it.
local function Dress(lease, retained, turn)
    local surface, record, entry = lease.surface, lease.record, lease.entry
    if Map.entities[record.id] ~= record then return end
    Paint(record, entry, surface)
    if not Assigned(lease) or Map.entities[record.id] ~= record then return end
    Intelligence(record, entry, surface)
    if not Assigned(lease) or Map.entities[record.id] ~= record then return end
    if intel[record].targeted then private.ApplyTargetsTargeted(entry.surfaceSlotID, true) end
    if not Assigned(lease) or Map.entities[record.id] ~= record then return end
    private.ShowTargetsEntry(entry.surfaceSlotID)
    for index = 1, #listeners.assign do
        if not Assigned(lease) or Map.entities[record.id] ~= record then return end
        local listener = listeners.assign[index]
        if not (turn and listeners.early[listener]) then listener(record, entry, surface, retained) end
    end
    return Assigned(lease) and Map.entities[record.id] == record
end

-- Bar load-in, as the raid frames' auras arrive (RaidFrames/Runtime.lua). A
-- player new to a live column claims the bar at once: the assignment, the
-- column count and the early listeners (the click commands). The bar is
-- painted and shown at its turn: one bar a frame, from the top of the
-- columns, never faster than the raid auras' ArrivalSpan, fading in over
-- their ArrivalFade. The bars own no timing: both numbers are the auras'.
-- Until its turn lease.waiting keeps every paint route off the bar, and the
-- turn paints the player's state as it then stands. A player who only
-- changes position is painted at once. One finite, event-born queue: Place
-- marks a lease, its turn or Release clears the mark, and the chain stops
-- once nothing waits and every fade has reached full opacity.
-- Test Mode's sample bars on the screen take their turns in this same queue
-- (Authored.Queue below): an item with a row is a sample bar, otherwise it
-- is a live lease.
local arrivals = { waiting = {}, fading = {}, due = 0, armed = false }
local StepArrivals
local function ArmArrivals()
    if arrivals.armed then return end
    arrivals.armed = true
    C_Timer.After(0, StepArrivals)
end
-- Still the bar this item was queued for, or the one it is fading in?
local function Arriving(item)
    if item.row then
        return item.surface.renderOperation == item.render and item.entry.authoredPending == item
            and SurfaceActive(item.surface)
    end
    return Assigned(item) and Map.entities[item.record.id] == item.record
end
local function Fading(item)
    if item.row then return item.surface.active and item.surface.renderOperation == item.render end
    return Assigned(item)
end
function StepArrivals()
    arrivals.armed = false
    local pace = assert(core.modules.raidframes and core.modules.raidframes.Auras,
        "BlitzFramesTwo Beta: the aura load-in pace owner is required")
    local now = GetTime()
    local lease
    for waiting in pairs(arrivals.waiting) do
        if not waiting.waiting or not Arriving(waiting) then
            arrivals.waiting[waiting], waiting.waiting = nil, nil
        elseif not lease or waiting.ordinal < lease.ordinal
            or waiting.ordinal == lease.ordinal and waiting.side == "enemy" then
            lease = waiting
        end
    end
    if lease and now < arrivals.due then lease = nil end
    if lease then
        arrivals.waiting[lease], lease.waiting = nil, nil
        if lease.row then lease.entry.authoredPending = nil end
        arrivals.due = now + pace.ArrivalSpan
        arrivals.fading[lease] = now
    end
    -- Arm the next step before any native work: an error in one bar must
    -- not strand the bars behind it or leave a fade unfinished.
    if next(arrivals.waiting) or next(arrivals.fading) then ArmArrivals() end
    if lease then
        private.ApplyTargetsArrival(lease.entry.surfaceSlotID, 0)
        if lease.row then Authored.Arrive(lease)
        elseif Assigned(lease) then Dress(lease, nil, true) end
    end
    for fading, started in pairs(arrivals.fading) do
        if not Fading(fading) then
            -- Released meanwhile: its owner already put the bar back at rest.
            arrivals.fading[fading] = nil
        else
            local progress = (now - started) / pace.ArrivalFade
            if progress >= 1 then arrivals.fading[fading] = nil progress = 1 end
            private.ApplyTargetsArrival(fading.entry.surfaceSlotID, progress)
        end
    end
end

-- A player takes an entry. arrives: new to the column, not merely moved.
local function Place(surface, record, entry, ordinal, arrives, retained)
    if not SurfaceActive(surface) then return end
    local lease = {surface=surface, record=record, entry=entry, active=true}
    assignmentByEntry[entry] = lease
    surface.counts[record.side] = math.max(surface.counts[record.side], ordinal)
    surface.entryByEntity[record] = entry
    entityByEntry[entry] = record
    intel[record] = intel[record] or { team = { total = 0 } }
    private.Positioning:Changing(entry)
    if not Assigned(lease) then return end
    -- Options previews draw at once, as they always have.
    if not arrives or surface.canvas ~= nil then return Dress(lease, retained) end
    lease.waiting, lease.ordinal, lease.side = true, ordinal, record.side
    arrivals.waiting[lease] = true
    ArmArrivals()
    -- The entry can still show the cleared bar of a player who moved on.
    if entry.positionHost:IsShown() then
        private.HideTargetsEntry(entry.surfaceSlotID)
        if not Assigned(lease) then return end
    end
    for index = 1, #listeners.assign do
        if not Assigned(lease) then return end
        local listener = listeners.assign[index]
        if listeners.early[listener] then listener(record, entry, surface, retained) end
    end
    return Assigned(lease)
end

local function StillDrawn(record)
    for _, surface in ipairs(surfaces) do
        if surface.active and surface.entryByEntity[record] then return true end
    end
    return false
end

-- Remove association before any fallible provider/native cleanup. An older
-- release may finish after a replacement has claimed the same entry.
local function Release(surface, record, entry, hide, retained)
    local lease = assignmentByEntry[entry]
    if not lease or not lease.active or lease.surface ~= surface or lease.record ~= record then return end
    lease.active, lease.paint = false, nil
    -- Out of the load-in too: a bar released while it waits is never painted
    -- for this player, and one released while it fades goes back to rest.
    local fading = arrivals.fading[lease] ~= nil
    arrivals.waiting[lease], arrivals.fading[lease], lease.waiting = nil, nil, nil
    if surface.entryByEntity[record] == entry then surface.entryByEntity[record] = nil end
    entityByEntry[entry] = nil
    local function Current() return assignmentByEntry[entry] == lease end
    do (function()
        if fading then
            private.ApplyTargetsArrival(entry.surfaceSlotID, 1)
            if not Current() then return end
        end
        private.TargetsText:Retire(entry)
        if not Current() then return end
        private.Positioning:Changing(entry)
        if not Current() then return end
        private.ClearTargetsPresentation(entry.surfaceSlotID, not hide)
        if not Current() then return end
        if hide then private.HideTargetsEntry(entry.surfaceSlotID) end
        for index = 1, #listeners.release do
            if not Current() then return end
            listeners.release[index](record, entry, surface)
        end
    end)() end
    if not retained and not StillDrawn(record) then intel[record] = nil end
    if Current() then assignmentByEntry[entry] = nil end

end

local function ReleaseAll(surface)
    local pending = {}
    for record, entry in pairs(surface.entryByEntity) do pending[#pending+1] = {record,entry} end

    for _, pair in ipairs(pending) do
        Release(surface, pair[1], pair[2], true)

    end
    surface.counts.enemy, surface.counts.friendly = 0, 0

end

-- A supported side retains authoritative roster arrival order.
local function Wanted(surface, role)
    local wanted, ordered = {}, {}
    local pending = false
    for id = 1, Map.entityCount do
        local record = Map.entities[id]
        if record and record.side == role then
            if issecretvalue(record.classToken) or record.classToken == nil then pending = true
            else
                assert(not issecretvalue(record.classToken) and CLASS_COLOUR[record.classToken],
                    "BlitzFramesTwo Beta: invalid public roster class")
                ordered[#ordered + 1] = record
            end
        end
    end
    surface.pendingClass[role] = pending or nil
    local capacity = Capacity(surface, role)
    for index = 1, math.min(#ordered, capacity) do wanted[index] = ordered[index] end
    return wanted
end

-- Bring one role's column to the wanted order by diffing positions: an entry
-- whose player is unchanged is not touched; one whose player changed is
-- painted for the new player; trailing entries beyond the wanted count are
-- released and hidden. Rules A, B and C. A player new to the column takes a
-- turn in the load-in wherever they land, Sort by Role included; players who
-- only moved are repainted in place. A scoreboard answer settles its complete
-- roster before the column reconciles. Its arrivals take their turns in the
-- load-in (above), top to bottom.
--
-- The live bars' secure buttons cannot change hands in combat, so a live
-- column that would change then is held for the combat drop; the map keeps
-- learning meanwhile, and the drop reconciles against all of it. The
-- secure install follows the assignments it makes.
local heldRoles = {}
local function Reconcile(surface, role, painted)
    if not SurfaceActive(surface) then return end
    if surface == live and InCombatLockdown() then
        heldRoles[role] = true
        return
    end
    surface.reconciles = surface.reconciles or {}
    local operation = {}; surface.reconciles[role] = operation
    local function Current()
        return SurfaceActive(surface) and surface.reconciles[role] == operation
    end
    local list = Wanted(surface, role)
    local retainedRecords, shownBefore = {}, {}
    for _, record in ipairs(list) do retainedRecords[record] = true end
    local base = role == "enemy" and 0 or ROLE_CAPACITY
    local pool = surface.pool
    local previousCount = surface.counts[role]
    surface.counts[role] = 0
    -- Shown before this moment: a player whose bar still waits for its turn
    -- is still arriving, wherever the column puts them meanwhile.
    for record, entry in pairs(surface.entryByEntity) do
        local lease = assignmentByEntry[entry]
        if record.side == role and not (lease and lease.waiting) then shownBefore[record] = true end
    end
    for ordinal = 1, #list do
        local record = list[ordinal]
        local entry = pool.entries[base + ordinal]
        local current = entityByEntry[entry]
        if current ~= record then
            if current then
                local previous = assignmentByEntry[entry]
                Release(previous.surface, current, entry, false, retainedRecords[current])
                if not Current() then return end
            end
            local elsewhere = surface.entryByEntity[record]
            if elsewhere then
                Release(surface, record, elsewhere, false, true)
                if not Current() then return end
            end
            -- New to the column (it takes its turn), not merely moved within it.
            Place(surface, record, entry, ordinal, not shownBefore[record], shownBefore[record])
            if not Current() then return end
            if painted then painted[entry] = record end
        else
            surface.counts[role] = ordinal
        end
    end
    -- Trailing entries hide whether or not they still hold anyone: a player
    -- who moved up already left theirs released but shown.
    for ordinal = #list + 1, previousCount do
        local entry = pool.entries[base + ordinal]
        local current = entityByEntry[entry]
        if current then
            local previous = assignmentByEntry[entry]
            Release(previous.surface, current, entry, true)
        else
            private.HideTargetsEntry(entry.surfaceSlotID)
        end
        if not Current() then return end
    end
    surface.counts[role] = #list
end

local function AssignAll(surface)
    Reconcile(surface, "enemy")
    if not SurfaceActive(surface) then return end
    Reconcile(surface, "friendly")
    Headings(surface)
end

local function RefreshEntry(record, entry, surface)
    local lease = assignmentByEntry[entry]
    if not Paint(record, entry, surface) or not Assigned(lease) then return end
    Intelligence(record, entry, surface)
end

-- Native answers and scripted rosters share this synchronous boundary.
-- Defer column reconciliation until the roster mutation completes;
-- assignments then seed the usual health/power/status effects. Individual
-- map changes outside a roster scope still reconcile at once.
local rosterUpdating = false
local pendingRoles = {}
local function ReconcileChangedRole(surface, role)
    if rosterUpdating then
        local roles = pendingRoles[surface]
        if not roles then roles = {} pendingRoles[surface] = roles end
        roles[role] = true
        return
    end
    Reconcile(surface, role)
    Headings(surface)
end

function Bars:UpdateRoster(populate, ...)
    -- A first-world or Test Mode scope may contain a native scoreboard scan.
    -- Only the outer owner flushes; nested work keeps the same error boundary.
    if rosterUpdating then return populate(...) end
    rosterUpdating = true
    local result = populate(...)
    rosterUpdating = false
    local changed = pendingRoles
    pendingRoles = {}
    -- Flush a completed population scope; a native error propagates before
    -- this point and never publishes successful completion.

    for _, surface in ipairs(surfaces) do
        local roles = changed[surface]
        if roles then
            if roles.enemy then Reconcile(surface, "enemy") end
            if roles.friendly then Reconcile(surface, "friendly") end
            Headings(surface)
        end
    end
    return result
end

-------------------------------------------------------------------------------
-- Lookups the effects use
-------------------------------------------------------------------------------
-- The live bar, or any bar if there is no live pool.
function Bars:EntryFor(record)
    if live and SurfaceActive(live) then return live.entryByEntity[record] end
    for _, surface in ipairs(surfaces) do
        local entry = surface.entryByEntity[record]
        if entry and SurfaceActive(surface) then return entry end
    end
    return nil
end

-- Every bar the player has, in every pool.
function Bars:EachEntry(record, fn)
    for _, surface in ipairs(surfaces) do
        local entry = surface.entryByEntity[record]
        local lease = entry and assignmentByEntry[entry]
        -- Not a bar still waiting for its turn in the load-in: that turn
        -- paints whatever the effects have recorded by then.
        if lease and lease.record == record and lease.surface == surface and not lease.waiting
            and Assigned(lease) then fn(entry, surface) end
    end
end

function Bars:EntityFor(entry)
    if Assigned(assignmentByEntry[entry]) then return entityByEntry[entry] end
end
-- Is anything drawing at all (live or preview)? Players with any bar are
-- exactly the keys of the shared state table.
function Bars:Drawing()
    for _, surface in ipairs(surfaces) do if SurfaceActive(surface) then return true end end
    return false
end
function Bars:Records() return intel end
function Bars:Count(role) return live and SurfaceActive(live) and live.counts[role] or 0 end
function Bars:Pool() return live and SurfaceActive(live) and live.pool or nil end
function Bars:View()
    if live and SurfaceActive(live) then return live.view end
    for _, surface in ipairs(surfaces) do if SurfaceActive(surface) then return surface.view end end
end
function Bars:Session() return session end
function Bars:Intel(record) return intel[record] end

local pools = {}
function Bars:Pools()
    for index = #pools, 1, -1 do pools[index] = nil end
    for _, surface in ipairs(surfaces) do
        if SurfaceActive(surface) then pools[#pools+1] = surface.pool end
    end
    for _, surface in pairs(authoredSurfaces) do
        if SurfaceActive(surface) then pools[#pools+1] = surface.pool end
    end
    return pools
end

-------------------------------------------------------------------------------
-- What the effects write
-------------------------------------------------------------------------------
-- A status change touches the banner, marker and ghost, nothing else.
local function ApplyStatus(record, entry)
    private.ApplyTargetsStatus(entry.surfaceSlotID, PresentationStatus(intel[record]))
end

function Bars:SetStatus(record, status)
    local state = intel[record]
    if not state or state.status == status then return end
    state.status = status
    self:EachEntry(record, function(entry) ApplyStatus(record, entry) end)
    for index = 1, #listeners.status do listeners.status[index](record, status) end
end

-- Your target: its bars hold the card glow (the hover glow) at full strength.
-- Held on the record and pushed to every bar showing the player; Place pushes
-- it to a bar drawn later.
function Bars:SetTargeted(record, targeted)
    local state = intel[record]
    if not state or (state.targeted == true) == (targeted == true) and not state.targetedDirty then return end
    local operation = {}; state.targetedOperation = operation
    state.targeted, state.targetedDirty = targeted == true or nil, true
    local function Current(lease)
        return lease and lease.record == record and assignmentByEntry[lease.entry] == lease
            and lease.active and lease.surface.active and intel[record] == state
            and state.targetedOperation == operation
    end
    self.EachEntry(self, record, function(entry, surface)
        local lease = assignmentByEntry[entry]
        if not Current(lease) then return end
        private.ApplyTargetsTargeted(entry.surfaceSlotID, targeted == true)
        if not Current(lease) then return end
        if values["targets." .. surface.view.venue .. "." .. record.side .. ".rangeMode"] == "nameplate" then
            if not Assigned(lease) or not Current(lease) then return end
            PaintRange(record, entry, surface, state)
        end
    end)

    if intel[record] == state and state.targetedOperation == operation then state.targetedDirty = nil end
end

-- Is the player drawn on any surface (live, test or preview)?
function Bars:IsDrawn(record) return StillDrawn(record) end

-- Collector eligibility and captured state exclude authored specimens, hidden
-- previews and other venues. A final release/reassignment invalidates the state.
function Bars:CaptureAbilityRange(record)
    if record.side ~= "enemy" or not intel[record] then return nil end
    for _, surface in ipairs(surfaces) do
        local entry = surface.entryByEntity[record]
        local lease = entry and assignmentByEntry[entry]
        if lease and lease.record == record and Assigned(lease)
            and demandNeeds.rangeAbility(surface.view, "enemy")
            and values["targets." .. surface.view.venue .. ".enabled"]
            and values["targets." .. surface.view.venue .. ".enemy.enabled"] then
            return intel[record]
        end
    end
end

function Bars:SetAbilityRange(record, value, captured)
    local state = intel[record]
    if not state or captured and captured ~= state then return end
    local secret = issecretvalue(value)
    assert(secret or value == nil or type(value) == "boolean",
        "BlitzFramesTwoBeta: nullable native spell-range boolean required")
    local observed = secret or value ~= nil
    if not state.abilityDirty and not secret and not issecretvalue(state.abilityInRange)
        and (state.abilityObserved == true) == observed and state.abilityInRange == value then return end
    state.abilityGeneration = (state.abilityGeneration or 0) + 1
    local generation = state.abilityGeneration
    state.abilityObserved, state.abilityInRange, state.abilityDirty = observed, value, true
    self:EachEntry(record, function(entry, surface)
        local lease = assignmentByEntry[entry]
        if intel[record] ~= state or state.abilityGeneration ~= generation or not Assigned(lease) then return end
        PaintRange(record, entry, surface, state, true)
    end)
    if intel[record] == state and state.abilityGeneration == generation then state.abilityDirty = nil end
end

-- One element per key: what changed is all that is redrawn.
local intelWriters = {
    classification = function(record, entry, surface, state)
        local prefix = "targets." .. surface.view.venue .. "." .. record.side
        private.ApplyTargetsObjective(entry.surfaceSlotID, state.classification, state.stacks,
            values[prefix .. ".objectiveTextSize"], values["core.shared.objectiveArtFamily"],
            values["core.shared.objectiveArtShape"])
    end,
    team = function(record, entry, surface, state)
        local prefix = "targets." .. surface.view.venue .. "." .. record.side
        local teamMode = values[prefix .. ".teamTargeting"]
        local team = (teamMode == "small" or teamMode == "large") and state.team or nil
        private.ApplyTargetsTeam(entry.surfaceSlotID, team, values[prefix .. ".objectiveTextSize"], teamMode)
    end,
    outOfRange = function(record, entry, surface, state)
        PaintRange(record, entry, surface, state)
    end,
    respawnDeadline = function(record, entry, surface, state)
        local prefix = "targets." .. surface.view.venue .. "." .. record.side
        private.ApplyTargetsRespawn(entry.surfaceSlotID, state.respawnDeadline, values[prefix .. ".objectiveTextSize"])
    end,
}
intelWriters.stacks = intelWriters.classification

function Bars:SetIntel(record, key, value)
    local state = intel[record]
    if not state then return end
    local dirty = state.intelDirty
    if state[key] == value and not (dirty and dirty[key]) then return end
    if not dirty then dirty = {}; state.intelDirty = dirty end
    local operations = state.intelOperations
    if not operations then operations = {}; state.intelOperations = operations end
    local operation = {}; operations[key] = operation
    state[key], dirty[key] = value, true
    local writer = intelWriters[key]
    local function Current(lease)
        return lease and lease.record == record and assignmentByEntry[lease.entry] == lease
            and lease.active and lease.surface.active and intel[record] == state and operations[key] == operation
    end
    self.EachEntry(self, record, function(entry, surface)
        local lease = assignmentByEntry[entry]
        if not Current(lease) then return end
        if writer then writer(record, entry, surface, state) else Intelligence(record, entry, surface) end
    end)

    if intel[record] == state and operations[key] == operation then dirty[key] = nil end
end

-------------------------------------------------------------------------------
-- Surfaces
-------------------------------------------------------------------------------
local function NewSurface(pool, view, role, canvas)
    local surface = { active = true, pool = pool, view = view, role = role, canvas = canvas,
        entryByEntity = {}, pendingClass = {}, counts = { enemy = 0, friendly = 0 } }
    surfaces[#surfaces + 1] = surface
    return surface
end

local function DropSurface(surface)
    surface.active = false
    for index = #surfaces, 1, -1 do
        if surfaces[index] == surface then table.remove(surfaces, index) end
    end
    ReleaseAll(surface)
end

-- Test mode lifts the live bars above the options window (DIALOG) so they
-- can be watched while settings change; popups and tooltips stay above.
local function ApplyElevation(pool)
    if pool.appliedElevated == elevated and not pool.elevationInvalid then return end
    if InCombatLockdown() then return end
    pool.elevationInvalid = true
    local strata = elevated and "FULLSCREEN" or "MEDIUM"
    for _, index in ipairs(pool.entryIndices) do
        local entry = pool.entries[index]
        entry.positionHost:SetFrameStrata(strata)
        entry.secureRoot:SetFrameStrata(strata)
    end
    for _, frame in ipairs({ pool.enemyHeading, pool.friendlyHeading, pool.enemyShade,
        pool.friendlyShade, pool.enemyWaiting, pool.friendlyWaiting, pool.columnMiniature }) do
        if frame then frame:SetFrameStrata(strata) end
    end
    pool.appliedElevated, pool.elevationInvalid = elevated, nil
end

function Bars:SetElevated(on)
    elevated = on == true
    if live then elevationPool = live.pool end
    -- Retain the pool across a combat-time Test Mode stop: even after its
    -- surface departs, its real layer change still belongs to combat end.
    if elevationPool then
        ApplyElevation(elevationPool)
        -- "Hold Ctrl and drag" over each heading while lifted; not protected.
        private.SetTargetsMoveNotes(elevationPool, elevated)
    end
end

-- Session callbacks may reenter while the one retained native pool is being
-- constructed or retired. Record only the latest real event intent, cancel old
-- presentation immediately, and finish it once on the next turn. No recurring
-- query or alternate pool constructor is involved.
local sessionIntent, sessionBusy, sessionTurn
local function Leave()
    heldRoles.enemy, heldRoles.friendly = nil, nil
    local departing = live
    live, session, Bars.entryByEntity = nil, nil, EMPTY
    if not departing then return end
    departing.active = false
    DropSurface(departing)
    private.HideTargetsLivePool()

end

local function CommitSession(intent)
    local candidate = intent.candidate
    local function Current() return sessionIntent == intent end
    local venue = MatchVenue(candidate)
    if not venue then
        Leave()
        if Current() then DemandChanged() end
        return
    end
    if session and live and live.active and session.domainID == candidate.domainID
       and session.sessionEpoch == candidate.sessionEpoch and live.view.venue == venue then
        session = candidate
        return
    end
    Leave()
    if not Current() then return end
    local view = NewView(venue)
    view.domainID, view.sessionEpoch = candidate.domainID, candidate.sessionEpoch
    if not CaptureLayoutCapacity(view) then
        pendingSession=candidate
        DemandChanged()
        return
    end
    local pool = private.EnsureTargetsLivePool(candidate, view, generations["settings.targets." .. venue])
    if not Current() then
        if pool then private.HideTargetsLivePool() end
        return
    end
    if not pool then
        -- Combat-ended owns the explicit cold locked construction request.
        pendingSession = candidate
        DemandChanged()
        return
    end
    elevationPool = pool
    ApplyElevation(pool)
    if not Current() then return end
    private.SetTargetsMoveNotes(pool, elevated)
    if not Current() then return end
    session = candidate
    local surface = NewSurface(pool, view, nil, nil)
    live, Bars.entryByEntity = surface, surface.entryByEntity
    AssignAll(surface)
    if Current() then DemandChanged() end
end

local RunSession
local function QueueSession()
    if sessionTurn then return end
    local turn = {}; sessionTurn = turn
    C_Timer.After(0, function()
        if sessionTurn ~= turn then return end
        sessionTurn = nil
        if private.targetsPoolPreparationActive then return end
        if sessionIntent then RunSession(sessionIntent)
        elseif pendingLayoutCapacity then Bars:RefreshLayoutCapacity()
        elseif pendingSettings and not InCombatLockdown() then Bars:OnSettings()
        elseif pendingPrebuild and not InCombatLockdown() then Bars:PrebuildLivePool() end
    end)

end
RunSession = function(intent)
    sessionBusy = true
    CommitSession(intent)

    sessionBusy = false
    if pendingLayoutCapacity then Bars:RefreshLayoutCapacity() end
    if sessionIntent ~= intent then
        QueueSession()

    end

    if sessionIntent == intent and not InCombatLockdown() then
        if pendingSettings then Bars:OnSettings() end
        if sessionIntent == intent and pendingPrebuild then Bars:PrebuildLivePool() end
    end
end
function Bars:OnSession(candidate)
    if sessionBusy or private.targetsPoolPreparationActive then
        local wanted = sessionIntent and sessionIntent.candidate
        if wanted == candidate or wanted and candidate and wanted.domainID == candidate.domainID
            and wanted.sessionEpoch == candidate.sessionEpoch and wanted.venue == candidate.venue
            and wanted.phase == candidate.phase then return end
    end
    local intent = {candidate=candidate}
    sessionIntent, pendingSession = intent, nil
    if sessionBusy or private.targetsPoolPreparationActive then
        if live and live.active then
            live.active = false
            session, Bars.entryByEntity = nil, EMPTY
            private.TargetsText:RetirePool(live.pool)
        end
        if not sessionBusy then QueueSession() end
        return
    end
    sessionTurn = nil
    RunSession(intent)
end

-- Which settings sections a surface draws from: shared media, the
-- Targets common section, and its own venue section.
local function Affected(surface, sections)
    if not sections then return true end
    return sections["core.shared"] or sections["targets.common"]
        or sections["targets." .. surface.view.venue] or false
end

-- Only decoration/presentation follows the lower-rate resize pass. Entity
-- ownership, health, objectives and all ordinary events keep their live paths.
function Bars:RefreshResize(pool,roles)
    for _,surface in ipairs(surfaces) do
        if surface.pool==pool and SurfaceActive(surface) then
            for record,entry in pairs(surface.entryByEntity) do
                local lease = assignmentByEntry[entry]
                -- A bar waiting for its turn is painted then, at the size it has then.
                if roles[record.side] and not (lease and lease.waiting) then
                    if pool.resizeView then
                        private.ResizeTargetsPresentation(entry.surfaceSlotID)
                        for index = 1, #listeners.resize do listeners.resize[index](record, entry, surface) end
                    else
                        RefreshEntry(record,entry,surface)
                    end
                end
            end
        end
    end
    for _, surface in pairs(authoredSurfaces) do
        if surface.pool == pool then Authored.Refresh(surface) end
    end
end

-- A column move/capacity edit changes no icon, font or unit data. Size edits
-- repaint only entries whose actual committed dimensions changed. Unknown
-- or mixed settings transactions keep the complete configuration route.
local GEOMETRY_LEAVES = {placement=true, barGeometry=true, columnEvery=true, requestedCapacity=true,layout=true}
local function GeometryChanges(sections)
    local paths = core.GetChangedSettingPaths and core.GetChangedSettingPaths(sections)
    if not paths or not next(paths) then return end
    local changed = {}
    for path in pairs(paths) do
        local venue, role, leaf = path:match("^targets%.(%a+)%.(%a+)%.(%a+)$")
        if (venue ~= "battleground" and venue ~= "epicBattleground" and venue ~= "dueling")
            or (role ~= "enemy" and role ~= "friendly") or not GEOMETRY_LEAVES[leaf] then return end
        local roles = changed[venue] or {}
        changed[venue] = roles
        roles[role] = true
        if role == "enemy" and (leaf == "barGeometry" or leaf=="layout") and values["targets." .. venue .. ".friendly.useEnemySettings"] then
            roles.friendly = true
        end
    end
    return changed
end

function Bars:OnSettings(sections)
    if sessionBusy or private.targetsPoolPreparationActive then
        pendingSettings = true
        if not sessionBusy then QueueSession() end
        return
    end
    if InCombatLockdown() then
        if not live and BarsEnabled(values) then pendingPrebuild = true end
        for _, surface in ipairs(surfaces) do
            if Affected(surface, sections) then pendingSettings = true break end
        end
        if next(authoredSurfaces) then pendingSettings = true end
        return
    end
    pendingSettings = nil
    if live and not CaptureLayoutCapacity(live.view) then pendingSettings=true;return end
    if not live then self:PrebuildLivePool() end
    local geometry = GeometryChanges(sections)
    for _, surface in ipairs(surfaces) do
        if surface.canvas and SurfaceActive(surface)and Affected(surface,sections)then
            if not private.RefreshTargetsPreviewPingArtwork(surface.pool,surface.view,function()return SurfaceActive(surface)end)then return end
            if not SurfaceActive(surface)then return end
        end
        local changedRoles = geometry and geometry[surface.view.venue]
        if SurfaceActive(surface) and Affected(surface, sections) and (not geometry or changedRoles and (not surface.role or changedRoles[surface.role])) then
            local venue = surface.view.venue
            if surface == live then
                local pool = private.EnsureTargetsLivePool(session, surface.view, generations["settings.targets." .. venue])
                if not SurfaceActive(surface) then return end
                surface.pool = pool
            else
                private.ApplyTargetsPoolGeometry(surface.pool, surface.view, generations["settings.targets." .. venue])
            end
            if not SurfaceActive(surface) then return end
            -- Positions first (capacity and enable), then repaint the stayers.
            local painted = {}
            if not geometry or changedRoles.enemy then Reconcile(surface, "enemy", painted) end
            if not geometry or changedRoles.friendly then Reconcile(surface, "friendly", painted) end
            for record, entry in pairs(surface.entryByEntity) do
                -- Reconcile already fully painted entrants and moved players.
                if painted[entry] ~= record and (not geometry or changedRoles[record.side]
                    and (entry.presentationWidth ~= entry.appliedWidth or entry.presentationHeight ~= entry.appliedHeight)) then
                    RefreshEntry(record, entry, surface)
                end
            end
            Headings(surface)
        end
    end
    for _, surface in pairs(authoredSurfaces) do
        if Affected(surface, sections) then
            private.ApplyTargetsPoolGeometry(surface.pool, surface.view,
                generations["settings.targets." .. surface.view.venue])
            Authored.Refresh(surface)
        end
    end
end

-- A preview draws one role of whatever the map holds inside an options
-- canvas. The scene behind it is test mode's business.
function Bars:AttachPreview(canvas, venue, role)
    -- A cancelled attach may not yet have returned its handle to TestMode.
    -- Its exact surface remains for that caller's cleanup; the replacement
    -- gets a new lifetime rather than borrowing the unreturned handle.
    for _, surface in ipairs(surfaces) do
        if surface.canvas == canvas then surface.active = false end
    end
    local view = NewView(venue)
    view.layoutCapacity=8 -- Embedded specimens have eight allocated rows.
    local pool = private.BuildTargetsPreviewPool(view, canvas, generations["settings.targets." .. venue])
    local surface = NewSurface(pool, view, role, canvas)
    AssignAll(surface)
    DemandChanged()
    return surface
end

function Bars:DetachPreview(handle)
    for _, surface in ipairs(surfaces) do
        if surface == handle and surface.canvas ~= nil then
            DropSurface(surface)
            private.RetireTargetsPreviewPool(surface.pool)

            DemandChanged()
            return true
        end
    end
    return false
end

Map:OnEntity(function(record)
    for _, surface in ipairs(surfaces) do
        ReconcileChangedRole(surface, record.side)
    end
end)
-- A player who left gives up their bar; everyone after moves up one, and
-- only their bars repaint. In combat the live column waits for the drop.
Map:OnRemove(function(record)
    for _, surface in ipairs(surfaces) do
        ReconcileChangedRole(surface, record.side)
    end
end)
Map:OnReset(function()
    for _, surface in ipairs(surfaces) do
        ReleaseAll(surface)
        Headings(surface)
    end
end)
-- A later genuine roster answer can expose a class on an existing entity.
-- Only sides still awaiting class metadata reconcile.
Map:OnRoster(function()
    for _, surface in ipairs(surfaces) do
        if surface.pendingClass.enemy then ReconcileChangedRole(surface, "enemy") end
        if surface.pendingClass.friendly then ReconcileChangedRole(surface, "friendly") end
    end
end)
local ROLES = { "enemy", "friendly" }
local combatDrop = CreateFrame("Frame", "BlitzFramesTwoBetaHeldColumns")
combatDrop:RegisterEvent("PLAYER_REGEN_ENABLED")
combatDrop:SetScript("OnEvent", function()
    if pendingSession then Bars:OnSession(pendingSession) end
    if pendingPrebuild then Bars:PrebuildLivePool() end
    if pendingSettings then Bars:OnSettings() end
    if elevationPool then ApplyElevation(elevationPool) end
    -- Provider's own regen callback may run before or after this one. A
    -- column must use its committed geometry before assignments resume.
    if live and live.pool.pendingGeometryView then
        private.ApplyTargetsPoolGeometry(live.pool, live.view,
            generations["settings.targets." .. live.view.venue])
    end
    if not live or not (heldRoles.enemy or heldRoles.friendly) then return end
    for _, role in ipairs(ROLES) do
        if heldRoles[role] then
            heldRoles[role] = nil
            Reconcile(live, role)
        end
    end
    Headings(live)
end)

-- Allocate fixed, hidden objects at our own ADDON_LOADED. The ready boundary
-- still selects the actual character profile and configures all protected
-- geometry/state processing before a match or Test Mode can use the pool.
function core.PrepareTargetsLivePool()
    local count = private.TargetsLivePoolPreparationInfo()
    if count > 0 then return count end
    local paths = {}
    for _, venue in ipairs(BG_VENUES) do
        for _, leaf in ipairs(private.descriptor.settings.sections["targets." .. venue]) do
            if leaf.path:match("%.enabled$") then paths[#paths + 1] = leaf.path end
        end
    end
    local initial, status = core.ReadInitialSettings(paths)
    if initial == nil then
        assert(status == "pending_identity", "BlitzFramesTwoBeta: invalid early settings state")
        return 0, status
    end
    if not BarsEnabled(initial) then return 0, "inactive" end
    return private.PrepareTargetsLivePool()
end

function Bars:PrebuildLivePool()
    if sessionBusy or private.targetsPoolPreparationActive then
        pendingPrebuild = true
        if not sessionBusy then QueueSession() end
        return
    end
    if live then pendingPrebuild = nil return end
    if not BarsEnabled(values) then
        pendingPrebuild = nil
        private.CancelTargetsLivePoolPreparation()
        return
    end
    local venue=MatchVenue(core.environmentSession) or "battleground"
    local view=NewView(venue)
    if not CaptureLayoutCapacity(view) then
        -- Keep allocation-only objects. An unknown geometry input must never
        -- enter the finite job or synchronous activation completion loop.
        pendingPrebuild=nil
        private.CancelTargetsLivePoolPreparation()
        return
    end
    local previousIntent = sessionIntent
    local ownsBusy = not sessionBusy
    if ownsBusy then sessionBusy = true end
    local prepared = private.QueueTargetsLivePoolPreparation(view, generations["settings.targets."..venue])
    if ownsBusy then
        sessionBusy = false
        if sessionIntent ~= previousIntent then
            QueueSession()

        end
    end

    if sessionIntent ~= previousIntent or live then return end
    if not prepared then pendingPrebuild = true return end
    pendingPrebuild = nil
    private.HideTargetsLivePool()
end
local priorReady = core.OnCoreReady
function core.OnCoreReady()
    if priorReady then priorReady() end
    Bars:PrebuildLivePool()
    DemandChanged()
end

-- Rebuild from the client's already-available scoreboard in the first world
-- callback, not from a saved roster and not on a later display frame. The
-- Map owns this callback AFTER retiring Test Mode and resetting its data.
local enteredWorld = false
Map.afterWorldReset = function()
    if enteredWorld or not core.ready then return end
    enteredWorld = true
    if InCombatLockdown() then return end
    if not core.InitializeWorldEntryDrivers() then return end
    local current = core.environmentSession
    if not MatchVenue(current) or not Bars:Demand("bars") then return end
    Bars:UpdateRoster(function() Map:ScanScoreboard() end)
    private.FlushTargetsStartupCommands()
end

-- The map collects while bars, nameplates or raid objective icons need players
-- (Workshop/collection-gating-map.md): re-checked when surfaces, the
-- session or settings change.
Map.demand = function()
    return Bars:Demand("bars") or core.NameplateLiveDemand()
        or (core.RaidFrameObjectivesLive and core.RaidFrameObjectivesLive())
end

function Bars:RefreshLayoutCapacity()
    if sessionBusy or private.targetsPoolPreparationActive then return end
    pendingLayoutCapacity=nil
    if pendingSession then
        Bars:OnSession(pendingSession)
    elseif live then
        local previous=live.view.layoutCapacity
        if CaptureLayoutCapacity(live.view) and previous~=live.view.layoutCapacity then
            private.ApplyTargetsPoolGeometry(live.pool,live.view,
                generations["settings.targets."..live.view.venue])
        end
    else Bars:PrebuildLivePool() end
    -- Settings may have waited for metadata even when its recovered value
    -- is unchanged. The normal settings owner must still finish that work.
    if pendingSettings and not InCombatLockdown() then Bars:OnSettings() end
end

local previousCapacity=core.OnBattlegroundCapacityChanged
function core.OnBattlegroundCapacityChanged(value)
    if previousCapacity then previousCapacity(value) end
    if core.battlegroundCapacity~=value then return end
    -- Coalesce only actual publications, outside native construction/geometry
    -- callbacks. This flag survives a first mount that has not published live.
    pendingLayoutCapacity=true
    QueueSession()
end

local previousSession = core.OnEnvironmentSessionCommitted
core.OnEnvironmentSessionCommitted = function(value)
    if previousSession then previousSession(value) end
    Bars:OnSession(value)
end
local previousSettings = core.OnSettingsChanged
core.OnSettingsChanged = function(generation, sections)
    if previousSettings then previousSettings(generation, sections) end
    Bars:OnSettings(sections)
    DemandChanged()
end

-------------------------------------------------------------------------------
-- Authored specimens: independent public presentation, never a live Map record.
-------------------------------------------------------------------------------
function Authored.Public(value, kind, label)
    assert(not issecretvalue(value) and type(value) == kind,
        "BlitzFramesTwoBeta: invalid authored " .. label)
    if kind == "table" then
        assert(getmetatable(value) == nil, "BlitzFramesTwoBeta: authored metatable")
    end
    return value
end

function Authored.Number(value, minimum, maximum, label)
    Authored.Public(value, "number", label)
    assert(value == value and math.abs(value) < math.huge and value >= minimum and value <= maximum,
        "BlitzFramesTwoBeta: authored number out of range: " .. label)
end

function Authored.Tree(value, active, visited)
    assert(not issecretvalue(value), "BlitzFramesTwoBeta: authored values must be public")
    local kind = type(value)
    assert(kind == "table" or kind == "string" or kind == "number" or kind == "boolean",
        "BlitzFramesTwoBeta: non-plain authored value")
    if kind == "number" then assert(value == value and math.abs(value) < math.huge, "BlitzFramesTwoBeta: nonfinite authored value") end
    if kind ~= "table" then return end
    assert(getmetatable(value) == nil and not active[value], "BlitzFramesTwoBeta: authored metatable/cycle")
    if visited[value] then return end
    active[value] = true
    for key, child in pairs(value) do
        Authored.Tree(key, active, visited)
        Authored.Tree(child, active, visited)
    end
    active[value], visited[value] = nil, true
end

function Authored.Keys(value, allowed)
    for key in pairs(value) do assert(allowed[key], "BlitzFramesTwoBeta: unknown authored field") end
end

function Authored.Validate(scene)
    Authored.Tree(scene, {}, {})
    Authored.Public(scene, "table", "scene")
    Authored.Keys(scene, {enemies=true,friends=true,initialTarget=true,playerFaction=true})
    Authored.Number(scene.playerFaction, 0, 1, "faction")
    assert(scene.playerFaction % 1 == 0, "BlitzFramesTwoBeta: authored faction must be an integer")
    local members = {}
    for _, definition in ipairs({{"enemies","enemy"},{"friends","friendly"}}) do
        local rows = Authored.Public(scene[definition[1]], "table", "rows")
        assert(#rows <= ROLE_CAPACITY, "BlitzFramesTwoBeta: too many authored rows")
        for key in pairs(rows) do
            assert(type(key) == "number" and key % 1 == 0 and key >= 1 and key <= #rows,
                "BlitzFramesTwoBeta: authored rows must be a dense array")
        end
        for index = 1, #rows do
            local row = Authored.Public(rows[index], "table", "row")
            Authored.Keys(row, {name=true,side=true,classToken=true,role=true,
                health=true,power=true,powerType=true,outOfRange=true,absorb=true,status=true,respawnText=true,
                classification=true,stacks=true,team=true})
            assert(not members[row], "BlitzFramesTwoBeta: duplicate authored row")
            members[row] = true
            Authored.Public(row.name, "string", "name")
            assert(row.name ~= "" and row.side == definition[2], "BlitzFramesTwoBeta: invalid authored identity")
            Authored.Public(row.classToken, "string", "class")
            assert(CLASS_COLOUR[row.classToken], "BlitzFramesTwoBeta: unsupported authored class")
            assert(row.role == "HEALER" or row.role == "TANK" or row.role == "DAMAGER",
                "BlitzFramesTwoBeta: invalid authored role")
            Authored.Public(row.powerType, "string", "power type")
            BlitzBetaCore.Vitals:PowerPresentationColour(row.powerType)
            Authored.Public(row.outOfRange, "boolean", "range")
            Authored.Number(row.health, 0, 100, "health")
            Authored.Number(row.power, 0, 100, "power")
            if row.absorb ~= nil then Authored.Number(row.absorb, 0, 100, "absorb") end
            if row.status ~= nil then assert(row.status == "DEAD", "BlitzFramesTwoBeta: invalid authored status") end
            if row.respawnText ~= nil then
                assert(row.status == "DEAD" and row.respawnText == "17", "BlitzFramesTwoBeta: invalid authored fixed timer")
            end
            if row.classification ~= nil then
                assert(row.classification == 0 or row.classification == 1 or row.classification == 2, "BlitzFramesTwoBeta: invalid authored objective")
            end
            if row.stacks ~= nil then Authored.Number(row.stacks, 0, 9999, "stacks") end
            if row.team ~= nil then
                local team = Authored.Public(row.team, "table", "team")
                local keys = {total=true}
                for index = 1,9 do
                    local key = "class" .. index
                    keys[key] = true
                    if team[key] ~= nil then assert(CLASS_COLOUR[team[key]], "BlitzFramesTwoBeta: invalid authored teammate class") end
                end
                Authored.Keys(team,keys)
                Authored.Number(team.total, 0, 40, "team count")
                assert(team.total % 1 == 0, "BlitzFramesTwoBeta: invalid authored team count")
                for index = 1,9 do
                    assert((index <= team.total) == (team["class"..index] ~= nil),
                        "BlitzFramesTwoBeta: incomplete authored team classes")
                end
            end
        end
    end
    if scene.initialTarget ~= nil then assert(members[scene.initialTarget], "BlitzFramesTwoBeta: foreign initial sample target") end
    return members
end

function Authored.Order(rows)
    local order = {}
    for index, row in ipairs(rows) do order[index] = {row=row,index=index} end
    return order
end

function Authored.Paint(surface, row, entry, render)
    local lease = {surface=surface, row=row}
    entry.authoredLease = lease
    local function Current()
        return SurfaceActive(surface) and surface.renderOperation == render and entry.authoredLease == lease
    end
    private.Positioning:Changing(entry)
    if not Current() then return end
    local view, slot = surface.view, entry.surfaceSlotID
    -- A paced pool layout leaves this entry's inner layout to this moment.
    private.FinishTargetsEntryGeometry(slot)
    if not Current() then return end
    local role = row.side
    local prefix = "targets." .. view.venue .. "." .. role
    local nameSize, artType, powerMode, alignment = RolePresentation(view, role)
    local showPower = powerMode == "all"
    local colour = CLASS_COLOUR[row.classToken]
    local selected = authoredSelections[surface.scene] == row
    local state = {status=row.status,outOfRange=row.outOfRange,targeted=selected}
    local fullName = row.name
    private.ClearTargetsPresentation(slot, true)
    if not Current() then return end
    entry.authoredScene, entry.authoredRow = surface.scene, row
    private.ApplyTargetsPresentation(slot, fullName, row.classToken, colour[1],colour[2],colour[3],
        entry.appliedWidth, entry.appliedHeight, nameSize,
        values["core.shared.artFamily"],values["core.shared.artShape"],artType,showPower,PresentationStatus(state),
        values["core.shared.media.font"],
        values[Bars.RaidStyle(view,role) and "core.shared.media.raidTexture" or "core.shared.media.texture"],
        values["core.shared.objectiveArtFamily"],values["core.shared.objectiveArtShape"],
        Bars.DrawsAbsorbs(view),Bars.RoleIconMode(view,role),alignment)
    if not Current() then return end
    private.ApplyTargetsRaidLook(slot,Bars.RaidStyle(view,role))
    if not Current() then return end
    private.SetTargetsObjectiveOffset(slot,values[prefix..".objectiveOffsetX"],values[prefix..".objectiveOffsetY"])
    Bars.ApplyClassIcon(slot,view,role)
    private.ApplyTargetsAuthoredValues(slot,row,Bars.RoleIconMode(view,role),Bars.DrawsAbsorbs(view))
    if not Current() then return end
    -- Battleground Targets Forever: simulated crowd control in the preview.
    private.ApplyTargetsPreviewCC(slot, role=="enemy" and not Bars.RaidStyle(view,role) and artType~="none"
        and values["targets."..view.venue..".enemy.ccOnIcon"]~=false)
    if not Current() then return end
    private.ApplyTargetsObjective(slot,row.classification,row.stacks,values[prefix..".objectiveTextSize"],
        values["core.shared.objectiveArtFamily"],values["core.shared.objectiveArtShape"])
    if not Current() then return end
    private.ApplyTargetsAuthoredRespawn(slot,row.respawnText,values[prefix..".objectiveTextSize"])
    if not Current() then return end
    local teamMode = values[prefix..".teamTargeting"]
    private.ApplyTargetsTeam(slot,row.team,values[prefix..".objectiveTextSize"],teamMode)
    if not Current() then return end
    private.ApplyTargetsRange(slot,OutOfRange(row,surface,state),values["targets."..view.venue..".enemy.rangeOpacity"])
    if not Current() then return end
    private.ApplyTargetsTargeted(slot,selected)
    if not Current() then return end
    private.ShowTargetsEntry(slot)
    return Current()
end

-- Test Mode's bars on the screen arrive like the live ones. A sample row not
-- yet on screen takes its turn in the load-in (Place above): one bar a frame
-- at the raid auras' pace, fading in. A row already drawn (a settings edit, a
-- re-sort) is repainted at once, so an edit never blinks. A newer render or a
-- detach ends the surface's part of the queue and leaves its bars at rest.
-- Sample bars inside the options window draw at once.
function Authored.EndArrivals(surface)
    for item in pairs(arrivals.waiting) do
        if item.row and item.surface == surface then
            arrivals.waiting[item], item.waiting = nil, nil
            if item.entry.authoredPending == item then item.entry.authoredPending = nil end
        end
    end
    for item in pairs(arrivals.fading) do
        if item.row and item.surface == surface then
            arrivals.fading[item] = nil
            private.ApplyTargetsArrival(item.entry.surfaceSlotID, 1)
        end
    end
end

function Authored.Queue(surface, row, entry, ordinal, side, render)
    local function Current() return SurfaceActive(surface) and surface.renderOperation == render end
    -- The entry can still show a row that moved on (a re-sort mid-arrival).
    if entry.authoredLease or entry.positionHost:IsShown() then
        entry.authoredLease = nil
        private.Positioning:Changing(entry)
        if not Current() then return end
        entry.authoredScene,entry.authoredRow = nil,nil
        private.ClearTargetsPresentation(entry.surfaceSlotID,true)
        if not Current() then return end
        private.HideTargetsEntry(entry.surfaceSlotID)
        if not Current() then return end
    end
    local item = {surface=surface, row=row, entry=entry, ordinal=ordinal, side=side, render=render, waiting=true}
    entry.authoredPending = item
    arrivals.waiting[item] = true
    ArmArrivals()
    return true
end

-- A queued sample bar's turn.
function Authored.Arrive(item)
    local surface, entry = item.surface, item.entry
    if Authored.Paint(surface, item.row, entry, item.render) then surface.entryByRow[item.row] = entry end
end

function Authored.Render(surface)
    if not SurfaceActive(surface) then return end
    local operation = {}; surface.renderOperation = operation
    local function Current() return SurfaceActive(surface) and surface.renderOperation == operation end
    Authored.EndArrivals(surface)
    if not Current() then return end
    if not private.RefreshTargetsPreviewPingArtwork(surface.pool,surface.view,Current)then return end
    local used, entries, counts = {}, {}, {enemy=0,friendly=0}
    -- On screen before this render (nil for a first render).
    local drawn = surface.entryByRow
    surface.pool.authoredFaction = surface.scene.playerFaction
    for _, definition in ipairs({{"enemies","enemy"},{"friends","friendly"}}) do
        local role = definition[2]
        local order = Authored.Order(surface.scene[definition[1]])
        local count = math.min(#order, Capacity(surface,role))
        counts[role] = count
        for index = 1,count do
            local entry = surface.pool.entries[role == "enemy" and index or ROLE_CAPACITY+index]
            local row = order[index].row
            used[entry] = true
            if surface.canvas == nil and not (drawn and drawn[row]) then
                if not Authored.Queue(surface,row,entry,index,role,operation) or not Current() then return end
            else
                if not Authored.Paint(surface,row,entry,operation) or not Current() then return end
                entries[row] = entry
            end
        end
    end
    for _, index in ipairs(surface.pool.entryIndices) do
        local entry = surface.pool.entries[index]
        -- An unused entry that shows nothing has nothing to clear.
        if not used[entry] and (entry.authoredLease or entry.positionHost:IsShown()) then
            entry.authoredLease = nil
            private.Positioning:Changing(entry)
            if not Current() then return end
            entry.authoredScene,entry.authoredRow = nil,nil
            private.ClearTargetsPresentation(entry.surfaceSlotID,true)
            if not Current() then return end
            private.HideTargetsEntry(entry.surfaceSlotID)
            if not Current() then return end
        end
    end
    surface.entryByRow, surface.counts = entries, counts
    Headings(surface)
    if not Current() then return end
    if surface.canvas == nil then private.SetTargetsMoveNotes(surface.pool,true) end
end

function Authored.Refresh(surface)
    Authored.Render(surface)

end

function Bars:AttachAuthoredScene(canvas,venue,role,scene)
    assert(self == Bars and core.ready == true and not InCombatLockdown(),
        "BlitzFramesTwoBeta: authored scene requires ready out-of-combat ownership")
    Authored.Public(venue,"string","venue")
    assert(not issecretvalue(role), "BlitzFramesTwoBeta: restricted authored role scope")
    assert(venue == "battleground" or venue == "epicBattleground" or venue == "dueling",
        "BlitzFramesTwoBeta: unsupported authored venue")
    assert(role == nil or role == "enemy" or role == "friendly", "BlitzFramesTwoBeta: invalid authored role scope")
    assert(not issecretvalue(canvas), "BlitzFramesTwoBeta: restricted authored canvas")
    if canvas ~= nil then
        assert((type(canvas) == "table" or type(canvas) == "userdata")
            and type(canvas.IsVisible) == "function" and type(canvas.HookScript) == "function",
            "BlitzFramesTwoBeta: authored canvas requires owned native frame methods")
    end
    local members = Authored.Validate(scene)
    for _, surface in pairs(authoredSurfaces) do
        if canvas == surface.canvas then surface.active = false end
    end
    local view = {venue=venue,values=values,generations=generations,
        layoutCapacity=math.max(#scene.enemies,#scene.friends)}
    local pool = private.BuildTargetsAuthoredPool(view,canvas,generations["settings.targets."..venue])
    local handle = {}
    local surface = {active=true,handle=handle,canvas=canvas,role=role,scene=scene,members=members,view=view,pool=pool,
        counts={enemy=0,friendly=0}}
    authoredSurfaces[handle] = surface
    do (function()
        if canvas and not Authored.canvasHooks[canvas] then
            canvas:HookScript("OnShow",function(self)
                for _, current in pairs(authoredSurfaces) do
                    if current.canvas == self then Authored.Refresh(current) end
                end
            end)
            Authored.canvasHooks[canvas] = true
        end
        if authoredSelections[scene] == nil then authoredSelections[scene] = scene.initialTarget or false end
        Authored.Refresh(surface)
    end)() end

    return handle
end

function Bars:DetachAuthoredScene(handle)
    assert(self == Bars, "BlitzFramesTwoBeta: invalid authored receiver")
    assert(not issecretvalue(handle), "BlitzFramesTwoBeta: restricted authored handle")
    local surface = authoredSurfaces[handle]
    if not surface then return false end
    authoredSurfaces[handle] = nil
    surface.active, surface.renderOperation = false, nil
    -- Out of the load-in before the pool is retired: a bar still fading in
    -- goes back to rest while its slot is still bound.
    Authored.EndArrivals(surface)
    for _, index in ipairs(surface.pool.entryIndices) do
        local entry = surface.pool.entries[index]
        if entry.authoredLease and entry.authoredLease.surface == surface then entry.authoredLease = nil end
    end
    local held = false
    for _, current in pairs(authoredSurfaces) do
        if current.scene == surface.scene then held = true break end
    end
    if not held then authoredSelections[surface.scene] = nil end
    private.RetireTargetsAuthoredPool(surface.pool)
    return true
end

function Bars:SelectAuthoredScene(scene,row)
    assert(self == Bars, "BlitzFramesTwoBeta: invalid authored receiver")
    Authored.Public(scene,"table","scene")
    assert(not issecretvalue(row), "BlitzFramesTwoBeta: restricted authored target")
    local found = false
    for _, surface in pairs(authoredSurfaces) do
        if surface.scene == scene then
            assert(row == nil or surface.members[row], "BlitzFramesTwoBeta: foreign authored target")
            found = true
        end
    end
    assert(found, "BlitzFramesTwoBeta: unowned authored scene")
    local previous = authoredSelections[scene]
    if previous == row or previous == false and row == nil then return end
    authoredSelections[scene] = row or false

    for _, surface in pairs(authoredSurfaces) do
        if surface.scene == scene and SurfaceActive(surface) then
            do (function()
            for _, change in ipairs({{previous,false},{row,true}}) do
                local changed,selected = change[1],change[2]
                local entry = changed and surface.entryByRow[changed]
                if entry then
                    local state = {outOfRange=changed.outOfRange,targeted=selected}
                    private.ApplyTargetsTargeted(entry.surfaceSlotID,selected)
                    private.ApplyTargetsRange(entry.surfaceSlotID,OutOfRange(changed,surface,state),
                        values["targets."..surface.view.venue..".enemy.rangeOpacity"])
                end
            end
            end)() end

        end
    end

end
