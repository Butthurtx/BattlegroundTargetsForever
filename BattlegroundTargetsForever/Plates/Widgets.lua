-- Plate widgets: target indicators and objective icons with immediate packing.
-- Ordinary plate decorations, never native AuraButtons. Reference: Workshop A53.
local _, private = ...
-- Shared team-marker colours survive custom bar retirement. Reference: Workshop A53.
local colours = {
    DRUID = { 1, 0.49, 0.04 }, HUNTER = { 0.67, 0.83, 0.45 },
    MAGE = { 0.25, 0.78, 0.92 }, PALADIN = { 0.96, 0.55, 0.73 },
    PRIEST = { 1, 1, 1 }, ROGUE = { 1, 0.96, 0.41 }, SHAMAN = { 0, 0.44, 0.87 },
    WARLOCK = { 0.53, 0.53, 0.93 }, WARRIOR = { 0.78, 0.61, 0.43 },
    -- Retail-only classes
    DEATHKNIGHT = { 0.77, 0.12, 0.23 }, DEMONHUNTER = { 0.64, 0.19, 0.79 },
    EVOKER = { 0.20, 0.58, 0.50 }, MONK = { 0, 1, 0.60 },
}
local function TeamClassColour(class)
    assert(not issecretvalue(class) and type(class) == "string" and colours[class],
        "BlitzFramesTwo Beta: public teammate class colour is required")
    local colour = colours[class]
    return colour[1], colour[2], colour[3]
end
local pools = setmetatable({}, { __mode = "k" })
-- Shared public text resource primitive, qualified independently of Targets
-- feature state. Layout records recipes; only an actual draw acquires fonts.
local Text = assert(private.modules.targets.TargetsText,
    "BlitzFramesTwo Beta: selected public text owner is required")
local function TextCurrent(widget, operation)
    return widget.textOperation == operation and widget.textShown == true
        and (not widget.textPool or widget.textPool.textEnabled == true)
end
local function BeginText(widget)
    local operation = {}; widget.textOperation = operation
    widget.textShown = true
    return operation
end
local function StopText(widget)
    if widget.textShown ~= true then return true end
    local operation = {}; widget.textOperation, widget.textShown = operation, false
    Text:Retire(widget)
    return widget.textOperation == operation
end
local function PaintLabel(widget, kind, region, text, size, operation)
    if not TextCurrent(widget, operation) then return false end
    if text == "" then
        Text:Cancel(widget, kind, region)
        if not TextCurrent(widget, operation) then return false end
        if not region._plateTextBlank then
            region._plateTextBlank = true
            region:SetText("")
        end
    else
        region._plateTextBlank = false
        local _, status = Text:Paint(widget, kind, region, text, widget.textFont, nil, size, "OUTLINE")
        if status == "cancelled" then return false end
    end
    return TextCurrent(widget, operation)
end
local function RetireTextHosts(hosts)
    local entries, indices = {}, {}
    for index, host in ipairs(hosts) do
        host.textOperation, host.textShown = {}, false
        entries[index], indices[index] = host, index
    end
    -- Invalidate EVERY old text record before first provider unsubscribe.
    Text:RetirePool({entries=entries, entryIndices=indices})
end
local function RetirePoolText(pool)
    RetireTextHosts({pool,pool.objective})
end
function private.BeginPlateWidgetText(root)
    local pool = assert(pools[root], "BlitzFramesTwo Beta: plate widgets are required")
    local lease = {}; pool.textLease, pool.textEnabled = lease, false
    RetirePoolText(pool)
    return lease
end
function private.ActivatePlateWidgetText(root, lease)
    local pool = pools[root]
    if pool.textLease ~= lease then return false end
    pool.textEnabled = true
    return true
end
function private.PlateWidgetTextCurrent(root, lease)
    local pool = assert(pools[root], "BlitzFramesTwo Beta: plate widgets are required")
    return pool.textLease == lease and pool.textEnabled == true
end
function private.SuspendPlateWidgetText(root)
    local pool = pools[root]
    if not pool then return end
    local lease = {}; pool.textLease, pool.textEnabled = lease, false
    RetirePoolText(pool)
    return lease
end
local TEAM_DIAMOND = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\TeamTargetDiamond2.blp"
local function Decoration(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetFrameLevel(parent.cooldown:GetFrameLevel() + 2)
    frame:SetAllPoints(parent)
    -- The border style's art (Plates/IconBase.lua StylePlateBorder).
    frame.border = frame:CreateTexture(nil, "OVERLAY")
    frame.border:SetPoint("CENTER", parent, "CENTER", 0, 0)
    return frame
end

local function NewIcon(parent, preview)
    local widget = CreateFrame("Frame", nil, parent)
    -- Body/text use levels below +10. In-bar offsets must stay above health. A55.
    widget:SetFrameLevel(parent:GetFrameLevel() + 10)
    widget:SetSize(28, 28)
    widget:Hide()
    widget.icon = widget:CreateTexture(nil, "ARTWORK")
    widget.icon:SetAllPoints(widget)
    widget.cooldown = CreateFrame("Cooldown", nil, widget, "CooldownFrameTemplate")
    widget.cooldown:SetAllPoints(widget)
    widget.cooldown:SetDrawEdge(false)
    widget.cooldown:SetDrawSwipe(true)
    widget.cooldown:SetReverse(true)
    widget.cooldown:SetHideCountdownNumbers(false)
    widget.base = private.NewPlateIconBase(widget, widget.icon, widget.cooldown)
    widget.half = Decoration(widget)
    widget.countdownArt = private.NewPlateCountdown(widget, widget.cooldown, false, preview)
    if preview then widget.previewCount = widget.countdownArt.text end
    return widget
end

-- The objective icon: an enemy carrier's flag in the Paper art, with its stack count on the bars' dark badge. Its
-- border is an aura icon's (Thin, Bold, Glow with its colour) or BlitzBorder,
-- the bars' own look: the pulsing glow and the light show in the objective's
-- colour, under the icon. Battlegrounds only (Plates/Surface.lua draws it).
local targets = private.modules.targets
local function NewObjective(root, preview)
    local widget = NewIcon(root, preview)
    widget.glow = widget:CreateTexture(nil, "BACKGROUND")
    widget.glow:SetTexture(targets.OBJECTIVE_GLOW_TEXTURE)
    widget.glow:SetBlendMode("ADD")
    widget.glow:SetPoint("CENTER", widget, "CENTER", 0, 0)
    widget.glow:Hide()
    local pulse = widget.glow:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.45) fade:SetToAlpha(0.28) fade:SetDuration(1.2) fade:SetSmoothing("IN_OUT")
    widget.glowPulse = pulse
    local rootName = root:GetName()
    widget.show = targets.NewLightShow(widget, rootName and rootName .. "LightShowobjective" or nil)
    widget.show.texture:SetDrawLayer("BACKGROUND", 1)
    widget.show.texture:SetPoint("CENTER", widget, "CENTER", 0, 0)
    widget.show.texture:Hide()
    local layer = CreateFrame("Frame", nil, widget)
    layer:SetAllPoints(widget) layer:SetFrameLevel(widget.cooldown:GetFrameLevel() + 3)
    widget.stackBack = layer:CreateTexture(nil, "OVERLAY")
    widget.stackBack:SetTexture(targets.OBJECTIVE_STACK_BACK)
    widget.stackBack:SetVertexColor(0, 0, 0, 1)
    widget.stackBack:SetAlpha(targets.OBJECTIVE_STACK_BACK_ALPHA)
    widget.stackBack:Hide()
    widget.stackText = layer:CreateFontString(nil, "OVERLAY", "GameFontNormal", 1)
    widget.stackText._plateTextBlank = true
    widget.stackText:SetText("")
    widget.stackText:SetPoint("CENTER", widget, "CENTER", 0, 0)
    widget.stackText:SetJustifyH("CENTER")
    widget.stackText:SetTextColor(1, 1, 1, 1)
    widget.stackText:SetShadowColor(0, 0, 0, 1) widget.stackText:SetShadowOffset(1, -1)
    widget.stackBack:SetPoint("CENTER", widget.stackText, "CENTER", 0, 0)
    return widget
end

-- The glow and light show off, their groups stopped (a hidden region's group
-- keeps playing); a group not playing is left alone.
local function StopGlow(widget)
    if widget.glowPulse:IsPlaying() then widget.glowPulse:Stop() end
    widget.glow:Hide()
    if widget.show.group:IsPlaying() then widget.show.group:Stop() end
    widget.show.texture:Hide()
end
local function StopObjective(widget)
    if not StopText(widget) then return end
    widget:Hide()
    StopGlow(widget)
end

function private.PreparePlateWidgets(root, preview)
    if pools[root] then return end
    local pool = {preview = preview == true}
    pool.objective = NewObjective(root, preview)
    root._plateObjective = pool.objective
    -- Role artwork is born on its own ordinary layer. It must remain above
    -- the complete objective tree without reparenting a secret sprite later.
    pool.header = CreateFrame("Frame", nil, root)
    pool.header:SetAllPoints(root)
    pool.header:SetFrameLevel(root:GetFrameLevel() + 30)
    pool.header:EnableMouse(false)
    root._plateHeader = pool.header
    local labels = CreateFrame("Frame", nil, root)
    labels:SetAllPoints(root) labels:SetFrameLevel(root:GetFrameLevel() + 15) labels:EnableMouse(false)
    pool.team = { icons = {}, classes = {} }
    for index = 1, 8 do
        local icon = labels:CreateTexture(nil, "OVERLAY")
        icon:SetTexture(TEAM_DIAMOND, "CLAMP", "CLAMP", "TRILINEAR") icon:SetSize(6, 6)
        icon:SetSnapToPixelGrid(false) icon:SetTexelSnappingBias(0)
        icon:Hide() pool.team.icons[index] = icon
    end
    root._plateTeamTargeting = pool.team
    local target = CreateFrame("Frame", nil, labels)
    target:EnableMouse(false);target:Hide()
    target.icon=target:CreateTexture(nil,"OVERLAY")
    target.icon:SetTexture(TEAM_DIAMOND,"CLAMP","CLAMP","TRILINEAR")
    target.icon:SetSnapToPixelGrid(false);target.icon:SetTexelSnappingBias(0)
    target.label=target:CreateFontString(nil,"OVERLAY","GameFontNormal")
    target.label:SetWordWrap(false);target.label:SetJustifyH("RIGHT")
    target.label:SetTextColor(1,1,1,1)
    target.label:SetShadowColor(0,0,0,0.45);target.label:SetShadowOffset(1,-1)
    pool.enemyTarget=target
    pool.textEnabled, pool.textLease = false, {}
    pool.objective.textPool = pool
    pools[root] = pool
end

function private.PlateWidgetsReady(root)
    return pools[root] ~= nil
end

local function StyleDecoration(frame, size, style, red, green, blue, shape, borderSize)
    frame:ClearAllPoints() frame:SetPoint("CENTER", frame:GetParent(), "CENTER", 0, 0)
    frame:SetSize(size, size)
    private.StylePlateBorder(frame.border, borderSize, style, red, green, blue, shape)

end

local function StyleObjective(widget, values, prefix)
    local operation, paint = {}, widget.textOperation
    local lease = widget.textPool and widget.textPool.textLease
    widget.styleOperation = operation
    local function Current()
        return widget.styleOperation == operation and (not widget.textPool or widget.textPool.textLease == lease)
    end
    prefix = prefix or "nameplates.common.objective"
    local outer = private.PlateIconLayoutSize(values, prefix)
    local visualSize = private.PlateIconVisualSize(values, prefix)
    widget.textFont, widget.stackTextSize = values["core.shared.media.font"], values[prefix .. ".textSize"]
    widget:SetSize(outer, outer)
    if not Current() then return end
    local shape = values[prefix .. ".artStyle"]
    private.StylePlateIconBase(widget.base, visualSize, shape)
    if not Current() then return end
    local style = values[prefix .. ".borderStyle"]
    widget.blitzBorder = style == "blitzBorder"
    local textSize = values[prefix .. ".textSize"]
    StyleDecoration(widget.half, visualSize, widget.blitzBorder and "none" or style,
        values[prefix .. ".colourRed"], values[prefix .. ".colourGreen"], values[prefix .. ".colourBlue"],
        shape, private.PlateIconBorderSize(values, prefix))
    if not Current() then return end
    local glowSize = visualSize * targets.OBJECTIVE_RAY_SCALE
    widget.glow:SetSize(glowSize, glowSize)
    widget.show.texture:SetSize(glowSize, glowSize)
    widget.stackBack:SetSize(textSize * 2.2, textSize * 2.2)
    if not Current() then return end
    if widget.textShown and widget.textOperation == paint then
        PaintLabel(widget, "stack", widget.stackText, widget.stackPublicText, textSize, paint)
    end
end

local function StyleIcon(widget, values, key)
    widget.textFont = values["core.shared.media.font"]
    local prefix = "nameplates.common." .. key
    local outer = private.PlateIconLayoutSize(values, prefix)
    local visualSize = private.PlateIconVisualSize(values, prefix)
    widget:SetSize(outer, outer)
    local shape = values[prefix .. ".artStyle"]
    private.StylePlateIconBase(widget.base, visualSize, shape)
    private.StylePlateIconSwipe(widget.cooldown, values["nameplates.common.swipeAlpha"], shape)
    StyleDecoration(widget.half, visualSize, values[prefix .. ".borderStyle"],
        values[prefix .. ".colourRed"], values[prefix .. ".colourGreen"], values[prefix .. ".colourBlue"],
        shape, private.PlateIconBorderSize(values, prefix))
    private.StylePlateCountdown(widget.countdownArt, visualSize,
        values[prefix .. ".countdownSize"], values["nameplates.common.countdownMode"])
end

-- Cold UI examples share decoration code, never live slots or source handles.
function private.NewPlateExampleIcon(parent) return NewIcon(parent, true) end
private.StylePlateExampleIcon = StyleIcon

function private.PaintPlateExampleTimer(widget, seconds, size, hidden)
    -- Native percentage-preview pattern: pause BEFORE replacing the interval.
    -- Keep its start positive even in the first hour; no running fake timer. A53.
    local now = GetTime()
    local duration = math.min(100, now)
    widget.cooldown:Pause()
    widget.cooldown:SetCooldown(now - duration * 0.4, duration)
    widget.cooldown:Show()
    widget.cooldown:SetHideCountdownNumbers(true)
    private.facade.Media:ApplyBuiltinFont(widget.previewCount, size, false)
    widget.previewCount:SetText(seconds) widget.previewCount:SetTextColor(1, 1, 1, 1)
    widget.previewCount:SetShown(not hidden)
end

-- Every invocation owns the complete shared header/packing continuation. A
-- retained settings proxy or reused root alone is not an ownership boundary.
local function WidgetAffinity(root, pool)
    local values, layout, textLease = pool.values, pool.layoutOperation, pool.textLease
    local mount, venue, generation = root.mountLease, root.nameplateSettingsVenue, private.settingsSnapshotGeneration
    local header, objective = pool.header, pool.objective
    local function PureAffinity()
        return pools[root] == pool
            and pool.values == values and pool.layoutOperation == layout and pool.textLease == textLease
            and root.mountLease == mount and root.nameplateSettingsVenue == venue
            and private.settingsSnapshotGeneration == generation
            and pool.header == header and pool.objective == objective
    end
    local function Affinity()
        if not PureAffinity() then return false end
        -- ConfigureWidgets legitimately runs before Take assigns a mount.
        if mount == nil then return true end
        local current = private.facade.Plates:IsCurrent(root, mount)
        return current and PureAffinity() -- sample validity may invoke user code
    end
    return Affinity
end

local function HeaderOwner(root, pool)
    local operation = {}; pool.headerOperation = operation
    local Shared, role = WidgetAffinity(root, pool), root._plateRole
    local function Affinity()
        if root._plateRole ~= role then return false end
        local current = Shared()
        return current and root._plateRole == role
    end
    local function Current()
        if pool.headerOperation ~= operation then return false end
        local current = Affinity()
        return current and pool.headerOperation == operation
    end
    return Current, Affinity, operation
end

local function PackingOwner(root, pool)
    local operation = {}; pool.packingOperation = operation
    pool.headerOperation = {} -- a new side intent retires an older centered layout
    local Shared = WidgetAffinity(root, pool)
    local function Current()
        if pool.packingOperation ~= operation then return false end
        local current = Shared()
        return current and pool.packingOperation == operation
    end
    return Current, operation
end

local function LayoutHeader(root, pool, force, Current)
    if not Current() then return false end
    local values = pool.values
    if not values then return true end -- allocation-only pool, not configured yet
    local level = root:GetFrameLevel()
    if not Current() then return false end
    level = level + 30
    if force or pool.headerLevel ~= level then
        pool.headerLevel = nil -- partial failure must not claim a committed level
        pool.header:SetFrameLevel(level)
        if not Current() then return false end
        -- A pooled plate can be reparented/raised after these frames exist.
        -- Restore the entire objective tree above the plate.
        local objective = pool.objective
        objective:SetFrameLevel(level + 1)
        if not Current() then return false end
        objective.cooldown:SetFrameLevel(level + 2)
        if not Current() then return false end
        objective.base.layer:SetFrameLevel(level + 3)
        if not Current() then return false end
        objective.half:SetFrameLevel(level + 4)
        if not Current() then return false end
        local stackParent = objective.stackText:GetParent()
        if not Current() then return false end
        stackParent:SetFrameLevel(level + 5)
        if not Current() then return false end
        objective.countdownArt.layer:SetFrameLevel(level + 6)
        if not Current() then return false end
        pool.headerLevel = level
    end
    local gap = values["nameplates.common.padding"]
    -- The centre pair owns its own anchor and offsets.
    local mode = values["nameplates.common.enemyRole.mode"]
    local roleEnabled = mode == "all" or mode == "healer"
    local both = roleEnabled and pool.objectiveShown
    local roleSize = private.PlateRoleIconSize(values["nameplates.common.enemyRole.iconSize"])
    local objSize = private.PlateIconLayoutSize(values, "nameplates.common.objective")
    local roleX = both and -(objSize + gap) / 2 or 0
    local objX = both and (roleSize + gap) / 2 or 0
    local rx, ry = roleX + values["nameplates.common.enemyRole.offsetX"],
        gap + roleSize / 2 + values["nameplates.common.enemyRole.offsetY"]
    local ox, oy = objX + values["nameplates.common.objective.offsetX"],
        gap + values["nameplates.common.debuffs.offsetY"] + values["nameplates.common.objective.offsetY"]
    if not Current() then return false end
    local role = root._plateRole
    if role then
        role:ClearAllPoints()
        if not Current() then return false end
        role:SetPoint("CENTER", root, "TOP", rx, ry)
        if not Current() then return false end
    end
    pool.objective:ClearAllPoints()
    if not Current() then return false end
    pool.objective:SetPoint("BOTTOM", root, "TOP", ox, oy)
    return Current()
end

local function RunHeader(root, pool, force)
    local Current, Affinity, operation = HeaderOwner(root, pool)
    local completed = LayoutHeader(root, pool, force, Current)
    if completed then operation.completed = true end
    return completed, Affinity
end

function private.LayoutPlateHeader(root, force)
    local pool = assert(pools[root], "BlitzFramesTwo Beta: plate widgets are required")
    local completed, Affinity = RunHeader(root, pool, force)
    local function ReadyAffinity()
        local current = Affinity()
        return current and pool.headerOperation.completed == true
    end
    return completed, ReadyAffinity
end

local function PositionChain(root, pool)
    local Current, operation = PackingOwner(root, pool)
    if not Current() then return false end
    local values = pool.values
    if not values then
        if not Current() then return false end
        operation.completed = true
        return true
    end
    local headerDone = RunHeader(root, pool, false)
    if not Current() then return false end
    -- A completed newer centered header may supersede this child without
    -- taking ownership of the still-current, independent side placement.
    if not headerDone and pool.headerOperation.completed ~= true then return false end
    pool.leftOffset,pool.rightOffset=0,0
    if private.PlateAuras then private.PlateAuras:Layout(root, 0, 0) end
    if not Current() then return false end
    if root.auraSamples and root.auraSamples.attached then private.PlateAuraSamples:Refresh(root) end
    if not Current() then return false end
    operation.completed = true
    return true
end

function private.PlateWidgetOffsets(root)
    local pool=pools[root]
    return pool and pool.leftOffset or 0,pool and pool.rightOffset or 0
end

-- 2.1: packing is immediate; there is no reconciler to wake.
local function QueuePacking(root)
    local pool = pools[root]
    if pool.preview then return true end
    return PositionChain(root, pool)
end

local function PackingReady(pool)
    if pool.preview then return true end
    local operation = pool.packingOperation
    return operation ~= nil and operation.completed == true
end

function private.LayoutPlateWidgets(root, view)
    local pool, values = pools[root], view.values
    if not pool then error("BlitzBetaCore: plate widgets not prepared", 2) end
    local operation, lease = {}, pool.textLease
    pool.layoutOperation = operation
    local function Current() return pool.layoutOperation == operation and pool.textLease == lease end
    pool.values = values
    local team = pool.team
    local mode=values["nameplates.common.teamTargeting.mode"]
    assert(mode=="off"or mode=="team"or mode=="enemy","BlitzFramesTwo Beta: target mode required")
    team.enabled = mode=="team"
    local teamSize = values["nameplates.common.teamTargeting.iconSize"]
    local x, y = values["nameplates.common.teamTargeting.offsetX"],
        values["nameplates.common.teamTargeting.offsetY"]
    for index = 1, 8 do
        local icon = team.icons[index]
        icon:SetSize(teamSize, teamSize)
        icon:ClearAllPoints()
        icon:SetPoint("TOPRIGHT", root, "TOPRIGHT", x - 1 - ((index - 1) % 4) * (teamSize + 1),
            y - 1 - math.floor((index - 1) / 4) * (teamSize + 1))
        if not team.enabled then icon:Hide() team.classes[index] = nil end
    end
    local target=pool.enemyTarget
    target.operation={};target.mode=mode
    target.style=values["nameplates.common.teamTargeting.style"]
    target.nameSize=values["nameplates.common.teamTargeting.nameSize"]
    assert(target.style=="icon"or target.style=="name"or target.style=="both",
        "BlitzFramesTwo Beta: target style required")
    target:Hide();target.icon:Hide();target.label:Hide()
    target:ClearAllPoints();target:SetPoint("TOPRIGHT",root,"TOPRIGHT",x-1,y-1)
    local both=target.style=="both"
    local width=target.style=="icon"and teamSize or 140+(both and teamSize+3 or 0)
    target:SetSize(width,math.max(teamSize,target.nameSize+4))
    target.icon:ClearAllPoints();target.icon:SetSize(teamSize,teamSize)
    target.label:ClearAllPoints();target.label:SetSize(0,target.nameSize+4)
    -- Keep opaque text in native geometry: its right edge is fixed, and the
    -- diamond follows its natural left edge without a Lua width query.
    target.label:SetPoint("RIGHT",target,"RIGHT",0,0)
    if both then target.icon:SetPoint("RIGHT",target.label,"LEFT",-3,0)
    else target.icon:SetPoint("LEFT",target,"LEFT",0,0)end
    private.facade.Media:ApplyBuiltinFont(target.label,target.nameSize,true)
    if not Current()then return end
    pool.objectiveEnabled = values["nameplates.common.objective.enabled"] == true
    if not pool.objectiveEnabled then
        StopObjective(pool.objective) pool.objectiveShown = false
        if not Current() then return end
    end
    StyleObjective(pool.objective, values)
    if not Current() then return end
    if not PositionChain(root, pool) or not Current() then return end
end

-- @hot
function private.ClearPlateWidgets(root)
    local pool = pools[root]
    if not pool then return true end
    local lease = private.SuspendPlateWidgetText(root)
    if pool.textLease ~= lease then return false end
    for index = 1, 8 do pool.team.icons[index]:Hide() pool.team.classes[index] = nil end
    pool.enemyTarget.operation={}
    pool.enemyTarget:Hide();pool.enemyTarget.icon:Hide();pool.enemyTarget.label:Hide()
    StopObjective(pool.objective) pool.objectiveShown = false
    pool.leftOffset, pool.rightOffset = 0, 0
    return pool.textLease==lease
end

function private.HidePlateWidgets(root)
    if private.ClearPlateWidgets(root) then root:Hide() end
end

-- Plain class tokens only; layout is owned above, never by the destination.
-- Fixed2x4 pool shared by samples/live; no per-frame animation. Workshop A53.
function private.DrawPlateTeamTargeting(root, classes)
    local pool = assert(pools[root], "BlitzFramesTwo Beta: team widgets are required")
    local team, operation = pool.team, {}
    team.operation = operation
    local Affinity, enabled = WidgetAffinity(root, pool), team.enabled
    local function Current()
        if team.operation ~= operation or pool.team ~= team or team.enabled ~= enabled then return false end
        local current = Affinity()
        return current and team.operation == operation and pool.team == team and team.enabled == enabled
    end
    for index = 1, 8 do
        if not Current() then return false end
        local class = enabled and classes and classes[index] or nil
        if team.classes[index] ~= class then
            local icon = team.icons[index]
            -- Invalidate the success cache before a fallible native paint.
            team.classes[index] = operation
            if class then
                local r, g, b = TeamClassColour(class)
                icon:SetVertexColor(r, g, b, 1)
                if not Current() then return false end
                icon:Show()
            else icon:Hide() end
            if not Current() then return false end
            team.classes[index] = class
        end
    end
    return Current()
end

-- Independent raw native target display; no roster-name/class lookup, public
-- text cache, text-width read or generic team-marker fallback.
function private.ClearPlateEnemyTarget(root)
    local pool=assert(pools[root],"BlitzFramesTwo Beta: target widgets required")
    local target=pool.enemyTarget
    local operation={};target.operation=operation
    target:Hide()
    return target.operation==operation
end
function private.PlateEnemyTargetReady(root)
    local pool=pools[root]
    return pool~=nil and pool.enemyTarget.mode=="enemy"and pool.textEnabled==true
end
function private.DrawPlateEnemyTarget(root,name,class,exists)
    local pool=assert(pools[root],"BlitzFramesTwo Beta: target widgets required")
    local target,operation=pool.enemyTarget,{}
    target.operation=operation
    local affinity=WidgetAffinity(root,pool)
    local function Current()
        return target.operation==operation and pool.textEnabled==true
            and target.mode=="enemy"and affinity()and target.operation==operation
    end
    if not Current()then return false end
    assert(issecretvalue(exists)or type(exists)=="boolean",
        "BlitzFramesTwo Beta: native target-existence boolean required")
    local icon=target.style=="icon"or target.style=="both"
    local text=target.style=="name"or target.style=="both"
    if icon then
        local colour
        if issecretvalue(class)or class~=nil then colour=C_ClassColor.GetClassColor(class)end
        if not Current()then return false end
        assert(not issecretvalue(colour),"BlitzFramesTwo Beta: native class colour object required")
        if colour==nil then target.icon:Hide()
        else
            local r,g,b=colour:GetRGB()
            if not Current()then return false end
            target.icon:SetVertexColor(r,g,b,1)
            if not Current()then return false end
            target.icon:Show()
        end
    else target.icon:Hide()end
    if not Current()then return false end
    if text then
        target.label:SetText(name)
        if not Current()then return false end
        target.label:Show()
    else
        target.label:Hide()
    end
    if not Current()then return false end
    target:SetAlphaFromBoolean(exists,1,0)
    if not Current()then return false end
    target:Show()
    return Current()
end

-- One shared visual, independent of nameplate packing or raid placement.
-- Its public classification is 0-2 for faction and neutral flags.
local function PaintObjective(widget, classification, stacks)
    if classification == nil then StopObjective(widget) return end
    local operation = BeginText(widget)
    widget.stackPublicText = stacks and tostring(stacks) or ""
    local texture = targets.PAPER_OBJECTIVE_ICONS[classification]
    if not texture then error("BlitzFramesTwoBeta: no objective art for " .. tostring(classification), 2) end
    widget.icon:SetTexture(texture, "CLAMP", "CLAMP", "LINEAR")
    if not TextCurrent(widget, operation) then return end
    widget.icon:SetSnapToPixelGrid(false)
    widget.icon:SetTexelSnappingBias(0)
    if not PaintLabel(widget, "stack", widget.stackText, widget.stackPublicText, widget.stackTextSize, operation) then return end
    widget.stackBack:SetShown(stacks ~= nil)
    if widget.blitzBorder then
        local colour = targets.OBJECTIVE_GLOW_COLOUR[classification]
        widget.glow:SetVertexColor(colour[1], colour[2], colour[3], 1)
        widget.show.texture:SetVertexColor(colour[1], colour[2], colour[3], 1)
        widget.glow:Show() widget.show.texture:Show()
        if not widget.glowPulse:IsPlaying() then widget.glowPulse:Play() end
        if not widget.show.group:IsPlaying() then widget.show.group:Play(false, widget.show.phase) end
    else
        StopGlow(widget)
    end
    widget:Show()
end

private.ObjectiveIcon = {
    Create = NewObjective,
    Style = StyleObjective,
    Draw = PaintObjective,
    Stop = StopObjective,
}

-- Nameplates alone own the side-chain's enabled state and packing changes.
function private.DrawPlateObjective(root, classification, stacks)
    local pool = pools[root]
    local operation, Shared = {}, WidgetAffinity(root, pool)
    pool.objectiveOperation = operation
    local function Current()
        if pool.objectiveOperation ~= operation then return false end
        local current = Shared()
        return current and pool.objectiveOperation == operation
    end
    if not Current() then return false end
    local shown = pool.objectiveEnabled and classification ~= nil
    local changed = pool.objectiveShown ~= shown
    if changed then pool.objectiveShown = shown end
    local headerReady = pool.headerOperation and pool.headerOperation.completed == true
    if changed or not PackingReady(pool) or (pool.preview and not headerReady) then
        QueuePacking(root)
        if not Current() or not PackingReady(pool) then return false end
        if pool.preview then
            local done = RunHeader(root, pool)
            if not Current() or (not done and pool.headerOperation.completed ~= true) then return false end
        end
    end
    if not shown then StopObjective(pool.objective) return Current() end
    PaintObjective(pool.objective, classification, stacks)
    return Current()
end

