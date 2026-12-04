-- Battleground Targets Forever: debuffs and crowd control on raid-style enemy
-- bars. Mirrors the raid frames' "Outside Frame" debuffs: the chain's
-- bottom-right corner sits on the bar's bottom-left corner and grows left.
-- Settings are the raid frames' own Debuffs settings for the same venue.
--
-- The game gives an enemy's auras only through a live unit token. This uses
-- the enemy's nameplate, or target/focus, whichever the map has bound; with
-- none of them the icons stay empty. Native aura containers draw the auras,
-- so secret aura data is only displayed, never read.
local _, core = ...
local Map, Bars = BlitzBetaCore.Map, BlitzBetaCore.Bars
local Icons = core.AuraIcons
local raid = core.modules.raidframes
assert(Map and Bars and Icons and raid and raid.Venues,
    "Battleground Targets Forever: enemy auras need the map, bars, icons and raid settings")

local EnemyAuras = {}
core.EnemyAuras = EnemyAuras

local COMMON = "raidframes.auras"
local PREFIX = COMMON .. ".debuffs"
local MAX_ICONS = 3
-- Nearest the bar first, as on the raid frames.
local TIERS = {
    { key = "big", enabled = "ccEnabled", filter = "HARMFUL|CROWD_CONTROL",
      policy = { colour = "nativeDispel", countdown = "preference" } },
    { key = "important", enabled = "importantEnabled", filter = "HARMFUL|!CROWD_CONTROL|IMPORTANT",
      policy = { colour = "nativeDispel", countdown = "suppressed" } },
    { key = "normal", enabled = "normalEnabled", filter = "HARMFUL|!CROWD_CONTROL|!IMPORTANT",
      policy = { colour = "nativeDispel", countdown = "suppressed" } },
}
local TIER_LEAVES = { iconSize = "IconSize", countdownSize = "CountdownSize", artStyle = "ArtStyle" }

local pools = setmetatable({}, { __mode = "k" })
local revision = 1

local function TierValues(tier, source)
    if tier.key == "normal" then return source end
    return setmetatable({}, { __index = function(_, path)
        local leaf = path:sub(#PREFIX + 2)
        if path:sub(1, #PREFIX + 1) == PREFIX .. "." and TIER_LEAVES[leaf] then
            return source[PREFIX .. "." .. tier.key .. TIER_LEAVES[leaf]]
        end
        return source[path]
    end })
end

local function Public(value)
    return not issecretvalue(value) and value or nil
end

local function IsAuraUnit(unit)
    return unit == "target" or unit == "focus" or unit:match("^nameplate%d+$") ~= nil
end

-- A nameplate first: it follows the enemy without the player's choices.
local function BestUnit(record)
    local units = record and Map.unitsByEntity[record]
    if not units then return "none" end
    local fallback
    for unit in pairs(units) do
        if not issecretvalue(unit) and type(unit) == "string" and IsAuraUnit(unit) then
            if unit:match("^nameplate") then return unit end
            if unit == "target" or not fallback then fallback = unit end
        end
    end
    return fallback or "none"
end

local function NewContainer(host)
    local c = CreateFrame("AuraContainer", nil, host, "CustomAuraContainerTemplate")
    assert(type(c.AddAuraGroup) == "function",
        "Battleground Targets Forever: native aura containers are required")
    c:SetEditModePreviewEnabled(false)
    c:Hide()
    c:SetEnabled(false)
    c:SetUnit("none")
    c:SetSize(1, 1)
    c:EnableMouse(false)
    return c
end

local function TierStyle(pool, tier)
    local values = TierValues(tier, pool.values)
    return Icons:CompileStyle(values, PREFIX, COMMON, tier.policy)
end

local function NewPool(entry, venue)
    local values = raid.Venues:Values(venue)
    local host = CreateFrame("Frame", nil, entry.overlayHost)
    host:EnableMouse(false)
    host:SetAllPoints(entry.overlayHost)
    host:SetFrameLevel(entry.statusHost:GetFrameLevel() + 5)
    host:SetFlattensRenderLayers(true)
    local pool = { entry = entry, host = host, venue = venue, values = values, tiers = {}, unit = "none" }
    for index, spec in ipairs(TIERS) do
        local tier = { key = spec.key, spec = spec, records = {}, unit = "none", enabled = false,
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0,
                elementSpacingX = 0, elementSpacingY = 0, lineSpacing = 0 } }
        tier.container = NewContainer(host)
        tier.style = TierStyle(pool, spec)
        local suppress = spec.policy.countdown == "suppressed"
        tier.container:AddAuraGroup(spec.key, spec.filter, {
            maxFrameCount = MAX_ICONS,
            sortMethod = AuraContainerSortMethod.AuraInstanceIDOnly,
            layout = tier.layout,
            initializeFrame = Icons:GroupInitializer(MAX_ICONS, function(button)
                -- Styling runs here, before native access restrictions apply.
                button:SetMouseClickEnabled(false)
                button:SetMouseMotionEnabled(true)
                button:SetTooltipAnchorPoint("ANCHOR_LEFT", 0, 0)
                local record = Icons:Create(button, true, nil, nil, suppress)
                Icons:Style(record, tier.style)
                tier.records[#tier.records + 1] = record
            end),
        })
        pool.tiers[index] = tier
    end
    pools[entry] = pool
    entry.btfEnemyAuras = pool
    return pool
end

local function TierEnabled(pool, spec)
    local values = pool.values
    return values[PREFIX .. ".enabled"] == true and values[PREFIX .. "." .. spec.enabled] == true
end

-- Sizes, art, gaps and the mirrored chain, from the raid Debuffs settings.
local function Layout(pool)
    if pool.revision == revision then return end
    local values = pool.values
    local offsetX = Public(values[PREFIX .. ".offsetX"]) or 0
    local offsetY = Public(values[PREFIX .. ".offsetY"]) or 0
    local gap = core.PlateIconSpacing(values, COMMON) or 0
    local previous
    for _, tier in ipairs(pool.tiers) do
        local tierValues = TierValues(tier.spec, values)
        local size = core.PlateIconLayoutSize(tierValues, PREFIX)
        local style = TierStyle(pool, tier.spec)
        if not Icons:SameStyle(tier.style, style) then
            tier.style = style
            for _, record in ipairs(tier.records) do Icons:Style(record, style) end
        else
            for _, record in ipairs(tier.records) do
                if record.stale then Icons:Style(record, style) end
            end
        end
        local layout = tier.layout
        layout.elementWidth, layout.elementHeight = size, size
        layout.elementSpacing, layout.elementSpacingX, layout.elementSpacingY = gap, gap, gap
        layout.lineSpacing = gap
        local c = tier.container
        c:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
        c:SetFlowLayoutAnchorPoint("BOTTOMRIGHT")
        c:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Left, AnchorUtil.FlowDirection.Up)
        c:SetFlowLayoutMaximumLineSize(MAX_ICONS * size + (MAX_ICONS - 1) * gap)
        c:SetAuraGroupLayout(tier.key, layout)
        c:ClearAllPoints()
        if previous then
            c:SetPoint("BOTTOMRIGHT", previous, "BOTTOMLEFT", -gap, 0)
        else
            c:SetPoint("BOTTOMRIGHT", pool.host, "BOTTOMLEFT", -offsetX, offsetY)
        end
        tier.wanted = TierEnabled(pool, tier.spec)
        if tier.wanted then previous = c end
    end
    pool.revision = revision
end

-- A unit set from addon code only marks the container dirty; hiding and
-- showing it re-arms the native parse (as MiniCC does). Also needed when a
-- nameplate token now names another player.
local function Bounce(container)
    if container:IsShown() then container:Hide() container:Show() end
end

local function Bind(pool, unit, active, rebound)
    for _, tier in ipairs(pool.tiers) do
        local enabled = active and unit ~= "none" and tier.wanted == true
        local bound = enabled and unit or "none"
        if tier.unit ~= bound then
            tier.container:SetUnit(bound)
            tier.unit = bound
            Bounce(tier.container)
        elseif rebound and bound ~= "none" then
            tier.container:SetUnit("none")
            tier.container:SetUnit(bound)
            Bounce(tier.container)
        end
        if tier.enabled ~= enabled then
            tier.container:SetEnabled(enabled)
            tier.container:SetShown(enabled)
            tier.enabled = enabled
        end
    end
    pool.host:SetShown(active and unit ~= "none")
    pool.unit = unit
end

local function Release(entry)
    local pool = pools[entry]
    if pool then Bind(pool, "none", false) end
end

-- One bar: build on first need, follow its settings, bind its enemy's unit.
local function Refresh(record, entry, surface, rebound)
    local view = surface and surface.view
    local active = view ~= nil and record ~= nil and record.side == "enemy" and Bars.RaidStyle(view, "enemy")
    local pool = pools[entry]
    if not active then
        if pool then Bind(pool, "none", false) end
        return
    end
    if pool and pool.venue ~= view.venue then
        pool.venue, pool.values, pool.revision = view.venue, raid.Venues:Values(view.venue), nil
    end
    pool = pool or NewPool(entry, view.venue)
    pool.surface = surface
    Layout(pool)
    Bind(pool, BestUnit(record), true, rebound)
end

-------------------------------------------------------------------------------
-- Crowd control over the class icon: while the enemy is under any crowd
-- control, its icon (with its countdown) covers the class icon. Styled like
-- the raid frames' Crowd Control debuffs. Same unit rule as above.
-------------------------------------------------------------------------------
local CC_POLICY = { colour = "nativeDispel", countdown = "preference" }
local CC_TIER = TIERS[1]
-- The CC icon is styled at one fixed size, then the whole container is scaled
-- and placed so its picture covers the class icon exactly: it follows the class
-- icon's position (X/Y) and size together.
local CC_BASE = 32
local function CCValues(values)
    local tier = TierValues(CC_TIER, values)
    return setmetatable({}, { __index = function(_, path)
        if path == PREFIX .. ".iconSize" then return CC_BASE end
        return tier[path]
    end })
end
local ccIcons = setmetatable({}, { __mode = "k" })

local function NewCC(entry, venue)
    local values = raid.Venues:Values(venue)
    local state = { entry = entry, venue = venue, values = values, unit = "none", enabled = false,
        records = {}, layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0,
            elementSpacingX = 0, elementSpacingY = 0, lineSpacing = 0 } }
    state.style = Icons:CompileStyle(CCValues(values), PREFIX, COMMON, CC_POLICY)
    local c = NewContainer(entry.artHost)
    c:SetFrameLevel(entry.artHost:GetFrameLevel() + 6)
    c:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
    c:SetFlowLayoutAnchorPoint("TOPLEFT")
    c:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Down)
    c:SetPoint("TOPLEFT", entry.artHost, "TOPLEFT", 0, 0)
    c:AddAuraGroup("cc", CC_TIER.filter, {
        maxFrameCount = 1,
        sortMethod = AuraContainerSortMethod.AuraInstanceIDOnly,
        layout = state.layout,
        initializeFrame = Icons:GroupInitializer(1, function(button)
            button:SetMouseClickEnabled(false)
            button:SetMouseMotionEnabled(false)
            local record = Icons:Create(button, true)
            Icons:Style(record, state.style)
            state.records[#state.records + 1] = record
        end),
    })
    state.container = c
    ccIcons[entry] = state
    return state
end

local function LayoutCC(state)
    local art = state.entry.artHost
    local size = Public(art:GetHeight())
    if type(size) ~= "number" or size <= 0 then return false end
    if state.revision ~= revision then
        local style = Icons:CompileStyle(CCValues(state.values), PREFIX, COMMON, CC_POLICY)
        if not Icons:SameStyle(state.style, style) then
            state.style = style
            for _, record in ipairs(state.records) do Icons:Style(record, style) end
        end
        state.revision = revision
        state.size = nil
    end
    if state.size ~= size then
        state.size = size
        local style, c = state.style, state.container
        local cell, picture = style.layoutSize, style.visualSize
        -- Scale the container so the picture is the class icon's size; the
        -- border margin around it sits outside, centred on the class icon.
        c:SetScale(size / picture)
        local margin = (cell - picture) / 2
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", art, "TOPLEFT", -margin, margin)
        local layout = state.layout
        layout.elementWidth, layout.elementHeight = cell, cell
        c:SetFlowLayoutMaximumLineSize(cell)
        c:SetAuraGroupLayout("cc", layout)
    end
    return true
end

local function BindCC(state, unit, rebound)
    local enabled = unit ~= "none"
    local bound = enabled and unit or "none"
    if state.unit ~= bound then
        state.container:SetUnit(bound)
        state.unit = bound
        Bounce(state.container)
    elseif rebound and bound ~= "none" then
        state.container:SetUnit("none")
        state.container:SetUnit(bound)
        Bounce(state.container)
    end
    if state.enabled ~= enabled then
        state.container:SetEnabled(enabled)
        state.container:SetShown(enabled)
        state.enabled = enabled
    end
end

local function RefreshCC(record, entry, surface, rebound)
    local view = surface and surface.view
    local active = view ~= nil and record ~= nil and record.side == "enemy"
        and not Bars.RaidStyle(view, "enemy") and entry.artHost ~= nil
        and core.facade.Settings:Get("targets." .. view.venue .. ".enemy.ccOnIcon") ~= false
    local state = ccIcons[entry]
    if not active then
        if state then BindCC(state, "none") end
        return
    end
    if state and state.venue ~= view.venue then
        state.venue, state.values, state.revision = view.venue, raid.Venues:Values(view.venue), nil
    end
    state = state or NewCC(entry, view.venue)
    state.surface = surface
    if not LayoutCC(state) then BindCC(state, "none") return end
    BindCC(state, BestUnit(record), rebound)
end

-- Battleground Targets Forever: for the debug trace (Runtime/DuelBanner.lua).
function EnemyAuras.DebugLines()
    local function S(v) if issecretvalue(v) then return "<secret>" end return tostring(v) end
    local lines, count = {}, 0
    for entry, state in pairs(ccIcons) do
        count = count + 1
        if count <= 10 then
            local c = state.container
            local shownOk, shown = pcall(c.IsShown, c)
            local visibleOk, visible = pcall(c.IsVisible, c)
            local art = entry.artHost
            if state.unit ~= "none" then
                -- What the game reports for this unit, and what the container drew.
                local buttons, drawn, where = 0, 0, ""
                local function Rect(frame)
                    local ok, l, b, w, h = pcall(frame.GetRect, frame)
                    if not ok or issecretvalue(l) or issecretvalue(b) or issecretvalue(w) or l == nil then return "?" end
                    return string.format("%.0f,%.0f %.0fx%.0f", l, b, w, h)
                end
                for _, child in ipairs({ c:GetChildren() }) do
                    buttons = buttons + 1
                    local ok, vis = pcall(child.IsVisible, child)
                    if ok and issecretvalue(vis) then
                        where = where .. " secretvis"
                    elseif ok and vis == true then
                        drawn = drawn + 1
                        where = where .. " button@" .. Rect(child)
                    end
                end
                where = where .. " art@" .. Rect(art) .. " bar@" .. Rect(entry.overlayHost)
                local auraOk, aura = pcall(C_UnitAuras.GetAuraDataByIndex, state.unit, 1, "HARMFUL|CROWD_CONTROL")
                local anyOk, any = pcall(C_UnitAuras.GetAuraDataByIndex, state.unit, 1, "HARMFUL")
                lines[#lines + 1] = string.format("  cc icon: unit=%s enabled=%s shown=%s visible=%s size=%s art=%s"
                    .. " buttons=%d drawn=%d gameCC=%s gameDebuff=%s alpha=%s",
                    tostring(state.unit), tostring(state.enabled), S(shownOk and shown),
                    S(visibleOk and visible), tostring(state.size), S(art and art:IsVisible()),
                    buttons, drawn, auraOk and tostring(aura ~= nil) or ("error " .. tostring(aura)),
                    anyOk and tostring(any ~= nil) or ("error " .. tostring(any)), S(c:GetEffectiveAlpha())) .. where
            end
        end
    end
    if count == 0 then lines[1] = "  cc icon: none created (no enemy bar painted with CC on Class Icon)" end
    return lines
end

local function Safe(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and not EnemyAuras.reported then
        EnemyAuras.reported = true
        geterrorhandler()(err)
    end
end

Bars:OnPaint(function(record, entry, surface)
    Safe(Refresh, record, entry, surface)
    Safe(RefreshCC, record, entry, surface)
end)
Bars:OnRelease(function(_, entry)
    Safe(Release, entry)
    local state = ccIcons[entry]
    if state then Safe(BindCC, state, "none") end
end)

local function Rebind(record)
    if record.side ~= "enemy" then return end
    Bars:EachEntry(record, function(entry, surface)
        Safe(Refresh, record, entry, surface, true)
        Safe(RefreshCC, record, entry, surface, true)
    end)
end
Map:OnBind(function(record) Rebind(record) end)
Map:OnUnbind(function(record) Rebind(record) end)

-- Raid Debuffs settings do not repaint Targets bars: restyle the pools here.
local previousSettings = core.OnSettingsChanged
core.OnSettingsChanged = function(generation, sections)
    if previousSettings then previousSettings(generation, sections) end
    if sections and not (sections["raidframes.auras"] or sections["raidframes.epic.auras"]) then return end
    revision = revision + 1
    for entry, state in pairs(ccIcons) do
        Safe(function()
            local record = Bars:EntityFor(entry)
            if record and state.surface then RefreshCC(record, entry, state.surface)
            else BindCC(state, "none") end
        end)
    end
    for entry, pool in pairs(pools) do
        Safe(function()
            local record = Bars:EntityFor(entry)
            if record and pool.surface then Refresh(record, entry, pool.surface)
            else Bind(pool, "none", false) end
        end)
    end
end
