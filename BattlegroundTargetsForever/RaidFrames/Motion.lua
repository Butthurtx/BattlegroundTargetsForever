-- Raid hover light and Lua linear zoom/press. Visual hosts
-- are independent of the fixed secure raid buttons throughout combat.
local _, core = ...
local module = core.modules.raidframes
local Feedback = core.FeedbackMotion
local Motion = {}
module.Motion = Motion

-- Battleground Targets Forever: hover keeps only the zoom. The rim, the halo
-- glow and the additive light stay hidden.
local function PaintHoverCue(row)
    row.glowFrame:SetAlpha(0)
    row.approachHaloHost:SetAlpha(0)
end

local function PaintSelectedOverlay(row)
    row.selectionFrame:SetAlphaFromBoolean(row.selected, 1, 0)
end

local function PaintGlow(row)
    -- Opacity has its own short tail; press darkening remains immediate.
    row.highlight:SetAlpha(0)
    row.feedbackShade:SetAlpha(1-row.motion.brightness)
    PaintHoverCue(row)
end

local function Place(row, shift)
    local host,parent=row.overlayHost,row.positionHost
    -- Raid owns this anchor. Moving/resizing its parent preserves the resting
    -- relation; a replacement host needs the original reset.
    if row.entranceAnchorHost==host
        and row.entranceAnchorParent==parent and row.entranceAnchorShift==shift then return end
    row.entranceAnchorHost,row.entranceAnchorParent,row.entranceAnchorShift=nil,nil,nil
    host:ClearAllPoints()
    host:SetPoint("CENTER", parent, "CENTER", shift, 0)
    if row.overlayHost==host and row.positionHost==parent then
        row.entranceAnchorHost,row.entranceAnchorParent,row.entranceAnchorShift=host,parent,shift
    end
end

function Motion:Prepare(row)
    row.motion=Feedback:New(row.overlayHost,Feedback.COMBAT,function() PaintGlow(row) end)
    self:Reset(row)
end

local function Retarget(row)
    Feedback:Set(row.motion,row.hovered,row.pressed)
    PaintGlow(row)
end

function Motion:Hover(row, hovered)
    if row.hovered == hovered then return end
    row.hovered = hovered
    if not hovered then row.pressed = false end
    Retarget(row)
end

function Motion:Press(row, pressed)
    pressed = pressed and row.hovered or false
    if row.pressed == pressed then return end
    row.pressed = pressed
    Retarget(row)
end

function Motion:Selection(row, selected)
    row.selected = selected
    PaintSelectedOverlay(row)
    -- An unhovered row can still be finishing its opacity tail.
    PaintHoverCue(row)
end

function Motion:Reset(row)
    if row.motion then
        Feedback:Reset(row.motion)
    end
    row.hovered, row.pressed, row.selected = false, false, false
    PaintGlow(row)
    -- Reset establishes all three outputs even on newly constructed hosts.
    PaintSelectedOverlay(row)
end

function Motion:FinishEntrance(row)
    Place(row, 0)
    row.overlayHost:SetAlpha(1) row.textHost:SetAlpha(1)
end

function Motion:Stop(row)
    self:FinishEntrance(row)
    self:Reset(row)
end
