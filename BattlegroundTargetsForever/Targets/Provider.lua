local core = select(2, ...)
local private = core.modules.targets
local Feedback=core.FeedbackMotion
local Positioning = private.Positioning
local Materials=assert(core.StatusBarMaterials,"BlitzFramesTwo Beta: material owner is required")

local ROOT = "Interface\\AddOns\\BattlegroundTargetsForever\\Targets\\Textures\\"
-- Art the bars share with plates and the UI lives in the addon's common folder.
local SHARED = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\"
local HEALTH_TEXTURE = ROOT .. "BarFillSmooth.tga"
local PAPER_FILL = ROOT .. "BarPaperFill.tga"
local PAPER_DETAIL_MASK = ROOT .. "BarPaperDetailMask.tga"
local POWER_TEXTURE = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\RaidHealthFill.tga"
local BAR_MASK = ROOT .. "BarRoundMask.tga"
local BEVEL_MASK = ROOT .. "BarBevelMask.tga"
local POWER_MASK = ROOT .. "BarPowerMask.tga"
local EDGE_FEATHER = ROOT .. "BarEdgeFeatherGuard.tga"
local EDGE_FEATHER_LEFT = ROOT .. "BarEdgeFeatherGuardLeft.tga"
-- The feather sits 25 units past the fill's end; its fade (texels 16-64 of
-- 128 across 48 units) would reach 0 a unit past it, under the bar's
-- rounded edge. At 24 the darkest two pixels of the fade showed as a black
-- line at the end of a full bar (measured from a screenshot: 1 unit is
-- about those 2 pixels); 25 ends where the fade is still about a third.
-- A mirrored copy of the file shades the fill's left end the same way (the
-- client does not draw a mask with flipped texture coordinates).
local EDGE_FEATHER_OFFSET = 25
-- The legacy icons (class art, objective, death) wear the nameplate
-- icons' skin: its rounded mask and black frame (Plates/IconBase.lua).
local ICON_MASK = SHARED .. "IconSkinMask.tga"
local ICON_FRAME = SHARED .. "IconSkinFrame.tga"
-- The Circle shape (Art Style; was Polygon Rounded): a softened circle under a soft black halo, whose frame
-- reaches a quarter of the icon past each side (Workshop/Icons/make_frame_variants.py).
local ICON_ROUND_MASK = SHARED .. "IconCircleMask.tga"
local ICON_ROUND_FRAME = SHARED .. "IconCircleFrame.tga"
local ICON_ROUND_REACH = 0.25

-- An icon's skin frame over it: the square skin on the icon; the round halo
-- past it by a quarter of the icon each side. Again whenever the icon resizes.
local function FitSkinFrame(round, frame, icon)
    frame:ClearAllPoints()
    if not round then frame:SetAllPoints(icon) return end
    local x, y = icon:GetWidth() * ICON_ROUND_REACH, icon:GetHeight() * ICON_ROUND_REACH
    frame:SetPoint("TOPLEFT", icon, "TOPLEFT", -x, y)
    frame:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", x, -y)
end
local DEAD_TEXTURE = ROOT .. "ObjDeath.blp"
local HOVER_GLOW = ROOT .. "BarGlow.tga"
local BEVEL_GLOW = ROOT .. "BarBevelGlow.tga"
local HOVER_RIM = ROOT .. "BarRoundRim.tga"
local BEVEL_RIM = ROOT .. "BarBevelRim.tga"
local PING_ART = {
    Attack=ROOT.."PaperPingAttack.tga", Warning=ROOT.."PaperPingWarning.tga",
    OnMyWay=ROOT.."PaperPingOnMyWay.tga", Assist=ROOT.."PaperPingAssist.tga",
}
-- The objective and death icons' glow: a soft glow under the icon (drawn
-- OBJECTIVE_RAY_SCALE times its size) and flaring single rays over it
-- (Targets/Motion.lua light show), which never reach far past the icon.
-- The light coming off the icon: brightest at its edge, easing out over
-- about a third of an icon, drawn at the rays' size so the two line up.
local OBJECTIVE_GLOW = ROOT .. "ObjectiveGlow.tga"
-- Absorb shields: a still glass fill over the absorbed stretch, in the
-- class colour, and a white line where it ends (no animation). The amount
-- is secret: an absorb StatusBar from the health fill's end takes it by
-- passthrough and eases its invisible fill; a mask on that fill reveals a
-- full-bar-width glass texture over just the absorbed stretch (revealed,
-- never stretched), and the line is centred on the fill's end, both inside
-- the bar's shape. Art: Workshop/Absorb/make_absorb_static.py FillInnerGlow.
local ABSORB_EDGE = ROOT .. "AbsorbGlassEdge.tga"
local ABSORB_FILL = ROOT .. "AbsorbInnerGlow.tga"
local WHITE_TEXTURE = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga"
-- Approved AnimLab Centre glow: warm light over the whole hovered bar.
local HOVER_CENTRE_TEXTURE = "Interface\\AddOns\\BattlegroundTargetsForever\\RaidFrames\\Textures\\PaperCentreLight.tga"
local OBJECTIVE_RAY_SCALE = 2.4
local TIMER_BACK = ROOT .. "ObjTimerBacking.tga"
local TEAM_DIAMOND = SHARED .. "TeamTargetDiamond2.blp"
-- The power strip occupies the bottom; the single name line is centred
-- in the remaining text area without changing the user-selected font size.
local POWER_HEIGHT_RATIO = .09
-- The stack count over an objective icon (and its backing disc) is a little
-- see-through in range, so an animated icon under it still reads; at full
-- strength out of range, where the range fade already dims the whole bar.
local STACK_ALPHA_IN_RANGE, STACK_BACK_ALPHA = 0.92, 0.85
local DEATH_DRAIN_TAIL_COLOUR = CreateColor(0.55, 0.06, 0.04, 0.25)
local DEATH_DRAIN_EDGE_COLOUR = CreateColor(1.00, 0.28, 0.16, 0.85)
-- Polygon objective and death icons: full square art, skinned (mask and
-- frame) like the Legacy icons (Workshop/Icons/make_objective_art.py).
local OBJECTIVE_ICONS = {
    [0] = ROOT .. "ObjFlagHorde.blp",
    [1] = ROOT .. "ObjFlagAlliance.blp",
    [2] = ROOT .. "ObjFlagNeutral.blp",
}
-- Paper's (Workshop/Icons/make_paper_art.py), drawn as Polygon's are.
local PAPER_OBJECTIVE_ICONS = {
    [0] = ROOT .. "PaperObjFlagHorde.blp",
    [1] = ROOT .. "PaperObjFlagAlliance.blp",
    [2] = ROOT .. "PaperObjFlagNeutral.blp",
}
local PAPER_DEAD_TEXTURE = ROOT .. "PaperObjDeath.blp"
-- Packaged copies retain Legacy's pixels while avoiding the Blizzard icon
-- loader implicated by ACCESS_VIOLATION reports during artwork changes.
local LEGACY_DEAD_TEXTURE = ROOT .. "LegacyObjDeath.blp"
local LEGACY_OBJECTIVE_ICONS = {
    [0] = ROOT .. "LegacyObjFlagHorde.blp",
    [1] = ROOT .. "LegacyObjFlagAlliance.blp",
    [2] = ROOT .. "LegacyObjFlagNeutral.blp",
}
local OBJECTIVE_FAMILIES = {
    polygon=OBJECTIVE_ICONS,legacy=LEGACY_OBJECTIVE_ICONS,paper=PAPER_OBJECTIVE_ICONS,
}
local OBJECTIVE_GLOW_COLOUR = {
    [0] = { 1.00, 0.36, 0.30 }, [1] = { 0.28, 0.46, 1.00 },
    [2] = { 0.82, 1.00, 0.29 },
}
-- The plates' objective icons draw the same art, colours, glow and stack
-- backing (Plates/Widgets.lua, author 2026-09-30: BlitzBorder is the bars' look).
private.PAPER_OBJECTIVE_ICONS, private.OBJECTIVE_GLOW_COLOUR = PAPER_OBJECTIVE_ICONS, OBJECTIVE_GLOW_COLOUR
private.OBJECTIVE_GLOW_TEXTURE, private.OBJECTIVE_RAY_SCALE = OBJECTIVE_GLOW, OBJECTIVE_RAY_SCALE
private.OBJECTIVE_STACK_BACK, private.OBJECTIVE_STACK_BACK_ALPHA = TIMER_BACK, STACK_BACK_ALPHA
local TEAM_COLOUR = {
    DRUID = { 1.00, 0.49, 0.04 }, HUNTER = { 0.67, 0.83, 0.45 }, MAGE = { 0.25, 0.78, 0.92 },
    PALADIN = { 0.96, 0.55, 0.73 },
    PRIEST = { 1.00, 1.00, 1.00 }, ROGUE = { 1.00, 0.96, 0.41 },
    SHAMAN = { 0.00, 0.44, 0.87 }, WARLOCK = { 0.53, 0.53, 0.93 },
    WARRIOR = { 0.78, 0.61, 0.43 },
    -- Retail-only classes
    DEATHKNIGHT = { 0.77, 0.12, 0.23 }, DEMONHUNTER = { 0.64, 0.19, 0.79 },
    EVOKER = { 0.20, 0.58, 0.50 }, MONK = { 0.00, 1.00, 0.60 },
}
-- Original1.1.1e miniature sample order; synthetic decoration only. A35/A60.
local MINI_CLASSES = { "WARRIOR", "MAGE", "DRUID", "ROGUE", "PRIEST",
    "HUNTER", "SHAMAN", "WARLOCK", "PALADIN" }
local TROUGH_GRADIENT = {}
local DEAD_TROUGH_GRADIENT = {}
for classToken, colour in pairs(TEAM_COLOUR) do
    local red = colour[1] * 0.16
    local green = colour[2] * 0.16
    local blue = colour[3] * 0.16
    TROUGH_GRADIENT[classToken] = {
        left = CreateColor(red, green, blue, 0.60),
        right = CreateColor(red * 0.7, green * 0.7, blue * 0.7, 0.60),
    }
    local luminance = (0.30 * colour[1] + 0.59 * colour[2]
        + 0.11 * colour[3]) * 0.16 * 0.55
    DEAD_TROUGH_GRADIENT[classToken] = {
        left = CreateColor(luminance, luminance, luminance, 0.60),
        right = CreateColor(luminance * 0.7, luminance * 0.7,
            luminance * 0.7, 0.60),
    }
end
local TEAM_FIELDS = {
    "class1", "class2", "class3", "class4", "class5",
    "class6", "class7", "class8", "class9",
}
local PREVIEW_ROLE_CAPACITY = 8
local ROLE_CAPACITY = 40
local COLUMN_LAYOUT = { gapHeight = 0.5, miniWidth = 28, miniHeight = 2.5, miniSpacing = 1 }

local WAITING_PORTRAIT_ASPECT = 0.52
local WAITING_PORTRAIT_SCALE = 0.72
local WAITING_SHADE_ALPHA = 0.50
local WAITING_TEXT_SCALE = 0.88

local WAITING_TEXT_TOP = 4
local WAITING_TEXT_GAP = 8
local WAITING_PAD_BOTTOM = 10
local SHADE_SIZES = { 12, 16, 20, 24, 28, 32, 40, 48 }
local SHADE_TEXTURES = {
    [12] = ROOT .. "ColumnShadeSlice12.tga",
    [16] = ROOT .. "ColumnShadeSlice16.tga",
    [20] = ROOT .. "ColumnShadeSlice20.tga",
    [24] = ROOT .. "ColumnShadeSlice24.tga",
    [28] = ROOT .. "ColumnShadeSlice28.tga",
    [32] = ROOT .. "ColumnShadeSlice32.tga",
    [40] = ROOT .. "ColumnShadeSlice40.tga",
    [48] = ROOT .. "ColumnShadeSlice48.tga",
}
local providerHandle
local livePool
local preparedLivePool
local poolBySlot = setmetatable({}, { __mode = "k" })
local poolByDomain = setmetatable({}, { __mode = "k" })
local retiredMockPools = {}
local CardHover = {}
local Authored = { serial = 0, retired = {}, constructing = {}, roleFlags = {HEALER=4,TANK=2,DAMAGER=8} }
local AUTHORED_WORLD = {}

local function RevokeEntryMaterials(entry)
    entry.materialWanted,entry.materialExposed=false,false
    entry.materialAssignment=nil
    entry.materialRequestOperation={}
    Materials:Revoke(entry.materialOwner)
end
local function FinishPresentationRetirement(fn,...)
    fn(...)
    Materials.FlushRetirements(Materials)

end
local function RetireEntryPresentation(entry)
    RevokeEntryMaterials(entry)
    FinishPresentationRetirement(private.TargetsText.Retire,private.TargetsText,entry)
end
local function ActivateEntryMaterials(entry)
    local operation=entry.materialRequestOperation
    local result = Materials.Activate(Materials, entry.materialOwner)

    return result and entry.materialRequestOperation==operation
end

local function RevokePoolText(pool)
    pool.headingTextOperation,pool.waitingTextOperation=nil,nil
    for _,index in ipairs(pool.entryIndices)do
        local entry=pool.entries[index]
        RevokeEntryMaterials(entry)
        entry.presentationTextOperation=nil
        entry.objectiveTextOperation,entry.teamTextOperation=nil,nil
    end
end

function private.SuspendTargetsTextCanvas(canvas)
    local pools={}
    for _,pool in pairs(poolByDomain)do
        if pool.previewCanvas==canvas then
            pool.bindingTextOperation=nil
            RevokePoolText(pool)
            pools[#pools+1]=pool
        end
    end
    FinishPresentationRetirement(private.TargetsText.RetirePools,private.TargetsText,pools)
end

local function PingArtworkVisible(entry)
    return entry.pingEnabled==true and entry.pingTextureValid==true and entry.pingAction~=nil
end

local function PaintPingVisibility(entry,Current)
    if not Current()then return false end
    local visible=PingArtworkVisible(entry)
    entry.pingVisibilityValid=false
    for _,texture in ipairs({entry.pingIcon,entry.pingHighlight,entry.pingGlow,entry.pingRim})do
        if not Current()then return false end
        texture:SetShown(PingArtworkVisible(entry))
    end
    if not Current()then return false end
    if PingArtworkVisible(entry)~=visible then return false end
    entry.pingVisibilityValid=true
    return true
end

-- Live callers publish only an installed primary action. Nil is explicit
-- command retirement, never a substitute/default ping selection.
function private.SetTargetsPingArtwork(entry,action,isCurrent)
    assert(not issecretvalue(action)and(action==nil or type(action)=="string"and PING_ART[action]),
        "BlitzFramesTwo: canonical primary ping action required")
    assert(not issecretvalue(isCurrent)and type(isCurrent)=="function",
        "BlitzFramesTwo: current ping artwork owner required")
    local function Owned(epoch)
        if entry.pingArtEpoch~=epoch then return false end
        local current=isCurrent()
        if entry.pingArtEpoch~=epoch then return false end
        assert(not issecretvalue(current)and type(current)=="boolean",
            "BlitzFramesTwo: public ping artwork lifetime required")
        return current
    end
    if not Owned(entry.pingArtEpoch)then return false end
    local epoch={};entry.pingArtEpoch=epoch
    local function Current()return Owned(epoch)end
    if entry.pingTextureValid and entry.pingAction==action then
        if entry.pingVisibilityValid then return Current()end
    else
        entry.pingTextureValid,entry.pingVisibilityValid=false,false
        entry.pingIcon:SetTexture(action and PING_ART[action]or nil,"CLAMP","CLAMP","TRILINEAR")
        if not Current()then return false end
        entry.pingAction,entry.pingTextureValid=action,true
    end
    return PaintPingVisibility(entry,Current)
end

local function RefreshPreviewPingArtwork(entry,view,isCurrent)
    local pool=entry.pool
    if not(pool.previewCanvas or pool.authored)then return true end
    local request={};entry.previewPingArtRequest=request
    local function Current()
        if entry.pool~=pool or pool.retired or entry.previewPingArtRequest~=request then return false end
        local current=isCurrent()
        if entry.pool~=pool or pool.retired or entry.previewPingArtRequest~=request then return false end
        assert(not issecretvalue(current)and type(current)=="boolean",
            "BlitzFramesTwo: public preview ping lifetime required")
        return current
    end
    local action=core.GetStoredSetting("targets."..view.venue.."."..entry.role..".pingLeftAction")
    if not Current()then return false end
    assert(not issecretvalue(action)and type(action)=="string"and PING_ART[action],
        "BlitzFramesTwo: canonical preview primary ping action required")
    return private.SetTargetsPingArtwork(entry,action,Current)
end

-- The active preview surface owns configuration updates independently of
-- geometry. Live slots receive artwork only from installed secure commands.
function private.RefreshTargetsPreviewPingArtwork(pool,view,isCurrent)
    assert(pool.previewCanvas or pool.authored,"BlitzFramesTwo: explicit preview ping owner required")
    assert(not issecretvalue(isCurrent)and type(isCurrent)=="function",
        "BlitzFramesTwo: current preview ping owner required")
    for _,index in ipairs(pool.entryIndices)do
        if not isCurrent()then return false end
        if not RefreshPreviewPingArtwork(pool.entries[index],view,isCurrent)then return false end
    end
    return isCurrent()
end

local function PaintPingFeedback(entry)
    local state=entry.pingMotion
    local tint=state.brightness
    entry.pingIcon:SetVertexColor(tint,tint,tint,1)
    entry.pingHighlight:SetVertexColor(tint,.90*tint,.70*tint,1)
    entry.pingGlow:SetVertexColor(.90*tint,.88*tint,.72*tint,1)
    entry.pingRim:SetVertexColor(.96*tint,.90*tint,.74*tint,1)
    entry.pingGlow:SetAlpha(state.look.glow*.60)
    entry.pingRim:SetAlpha(state.look.highlight*.28)
    entry.pingHighlight:SetAlpha(state.look.highlight)
    entry.pingGlow:SetShown(PingArtworkVisible(entry))
    entry.pingRim:SetShown(PingArtworkVisible(entry))
end

local function ApplyPingFeedback(entry)
    Feedback:Set(entry.pingMotion,entry.pingHovered,entry.pingPressed)
    Feedback:Refresh(entry.pingMotion)
end

local function ResetPingFeedback(entry)
    entry.pingHovered,entry.pingPressed=nil,nil
    Feedback:Reset(entry.pingMotion)
end

-- @hot
-- Battleground Targets Forever: Epic's layouts as a column policy: every
-- (bars per column) and continuous (true: all columns side by side, a number:
-- that many columns to a band, false: the older pairs of columns).
function private.TargetsEpicColumns(layout)
    if layout=="columns" then return 5,true end
    if layout=="blocks" then return 5,4 end
    return 0,false
end
local function EpicColumns(view,role)
    local prefix="targets.epicBattleground."
    if role=="friendly" and view.values[prefix.."friendly.useEnemySettings"] then role="enemy" end
    return private.TargetsEpicColumns(view.values[prefix..role..".layout"])
end

local function NormalColumns(view,role)
    -- Battleground Targets Forever: a duel has one opponent, one column.
    if view.venue=="dueling" then return 0,false end
    local prefix="targets.battleground."
    if role=="friendly" and view.values[prefix.."friendly.useEnemySettings"] then role="enemy" end
    if view.values[prefix..role..".layout"]=="single" then return 0,false end
    local capacity=view.layoutCapacity
    assert(not issecretvalue(capacity)and type(capacity)=="number"and capacity>0
        and capacity<=40 and capacity==math.floor(capacity),
        "BlitzFramesTwo: balanced bars require a known layout capacity")
    local columns=math.ceil(capacity/5)
    return math.ceil(capacity/columns),true
end

local function EnemyGeometry(view)
    local values = view.values
    if view.venue == "epicBattleground" then
        return values["targets.epicBattleground.enemy.barGeometry.width"],
            values["targets.epicBattleground.enemy.barGeometry.height"],
            values["targets.epicBattleground.enemy.barGeometry.spacing"],
            values["targets.epicBattleground.enemy.placement.point"],
            values["targets.epicBattleground.enemy.placement.relativePoint"],
            values["targets.epicBattleground.enemy.placement.x"],
            values["targets.epicBattleground.enemy.placement.y"],
            EpicColumns(view,"enemy")
    end
    local nonEpic="targets."..view.venue.."."
    local every,continuous=NormalColumns(view,"enemy")
    return values[nonEpic.."enemy.barGeometry.width"],
        values[nonEpic.."enemy.barGeometry.height"],
        values[nonEpic.."enemy.barGeometry.spacing"],
        values[nonEpic.."enemy.placement.point"],
        values[nonEpic.."enemy.placement.relativePoint"],
        values[nonEpic.."enemy.placement.x"],
        values[nonEpic.."enemy.placement.y"], every,continuous
end

-- @hot
local function FriendlyGeometry(view)
    local values = view.values
    local width, height, spacing, columnEvery
    if view.venue == "epicBattleground" then
        if values["targets.epicBattleground.friendly.useEnemySettings"] then
            width = values["targets.epicBattleground.enemy.barGeometry.width"]
            height = values["targets.epicBattleground.enemy.barGeometry.height"]
            spacing = values["targets.epicBattleground.enemy.barGeometry.spacing"]
            columnEvery = values[
                "targets.epicBattleground.enemy.columnEvery"]
        else
            width = values["targets.epicBattleground.friendly.barGeometry.width"]
            height = values["targets.epicBattleground.friendly.barGeometry.height"]
            spacing = values[
                "targets.epicBattleground.friendly.barGeometry.spacing"]
            columnEvery = values[
                "targets.epicBattleground.friendly.columnEvery"]
        end
        local every,continuous=EpicColumns(view,"friendly")
        return width, height, spacing,
            values["targets.epicBattleground.friendly.placement.point"],
            values["targets.epicBattleground.friendly.placement.relativePoint"],
            values["targets.epicBattleground.friendly.placement.x"],
            values["targets.epicBattleground.friendly.placement.y"],
            every,continuous
    end
    local nonEpic="targets."..view.venue.."."
    if values[nonEpic.."friendly.useEnemySettings"] then
        width = values[nonEpic.."enemy.barGeometry.width"]
        height = values[nonEpic.."enemy.barGeometry.height"]
        spacing = values[nonEpic.."enemy.barGeometry.spacing"]
    else
        width = values[nonEpic.."friendly.barGeometry.width"]
        height = values[nonEpic.."friendly.barGeometry.height"]
        spacing = values[nonEpic.."friendly.barGeometry.spacing"]
    end
    local every,continuous=NormalColumns(view,"friendly")
    return width, height, spacing,
        values[nonEpic.."friendly.placement.point"],
        values[nonEpic.."friendly.placement.relativePoint"],
        values[nonEpic.."friendly.placement.x"],
        values[nonEpic.."friendly.placement.y"], every,continuous
end

local function RoleAccessorySettings(view, role)
    local values = view.values
    local venue = view.venue
    -- Lock state and the Ping dock were deliberately never part of legacy's
    -- friendly "Use Enemy Bar Settings" fold. They remain role-owned while
    -- presentation geometry and artwork may inherit from the enemy group.
    local prefix = "targets." .. venue .. "." .. role
    return values[prefix .. ".pingEnabled"],values[prefix .. ".pingZoom"]
end

local function RoleArtType(view, role)
    local values = view.values
    local prefix = "targets." .. view.venue
    -- Battleground Targets Forever: raid-style enemy bars carry no class art.
    if role == "enemy" and values[prefix .. ".enemy.raidStyle"] == true then return "none" end
    local useEnemy = role == "enemy" or values[prefix .. ".friendly.useEnemySettings"]
    return private.ResolveTargetArtType(
        values[prefix .. "." .. (useEnemy and "enemy" or "friendly") .. ".classArtType"],
        values["core.shared.artFamily"])
end

local function RoleHidesArt(view, role)
    return RoleArtType(view, role) ~= "icon"
end

local function ArtworkExtraWidth(view, role, height)
    -- Artwork fills the external icon and its gap without changing the
    -- user's configured bar width. None only hides the icon.
    return RoleArtType(view, role) == "artwork" and height + 4 or 0
end

local function ColumnSlot(index, every, continuous)
    assert(not issecretvalue(every) and type(every)=="number" and every>=0 and every==math.floor(every),
        "BlitzFramesTwo Beta: Targets column policy is required")
    if every == 0 then return 0, index - 1, 0 end
    if continuous==true then return math.floor((index-1)/every),(index-1)%every,0 end
    local perBlock = every * (type(continuous)=="number" and continuous or 2)
    local block = math.floor((index - 1) / perBlock)
    local within = (index - 1) % perBlock
    return math.floor(within / every),
        block * every + (within % every), block
end

-- Battleground Targets Forever: how far an objective icon moved out of the
-- bar's right edge (Objective X Offset) reaches past it.
local function ObjectiveReach(offsetX)
    if issecretvalue(offsetX) or type(offsetX) ~= "number" then return 0 end
    return math.max(0, offsetX - 6)
end
private.TargetsObjectiveReach = ObjectiveReach
local function ColumnGap(height, hideArt, pingEnabled, reach)
    local art = hideArt and 0 or height + 4
    -- The next bar's external icon consumes space to its left. Artwork
    -- integrated into the bar already contributes to the resolved width.
    -- Reserve the resting Ping icon on the right; hover stays an overlay
    -- rather than moving either column while the pointer crosses a bar.
    local ping = pingEnabled and height + 4 or 0
    -- The objective icon moved outside keeps clear of the next column, with
    -- the same gap on its right (to the next class icon) as on its left
    -- (to its own bar's end).
    reach = reach or 0
    if reach > 0 then
        local side = math.max(2, reach - height)
        return art + math.max(ping + height * COLUMN_LAYOUT.gapHeight, reach + side)
    end
    return art + ping + height * COLUMN_LAYOUT.gapHeight
end

-- Same padded sliced hover art as bars; geometry and preview use one size.
function private.TargetsPingBorderSize(height)
    local size=height+20
    return size,math.min(18,size*.5)
end

-- The focused specimen and its fit box share the exact distance between
-- the first and last column; no second approximation of art/Ping gaps.
function private.TargetsColumnSpan(width,height,hideArt,pingEnabled,columns,reach)
    return (columns-1)*(width+ColumnGap(height,hideArt,pingEnabled,reach))
end

function private.ColumnMiniatureWidth(every,continuous)
    if every <= 0 then return COLUMN_LAYOUT.miniWidth end
    local columns=continuous==true and math.ceil(40/every) or type(continuous)=="number" and continuous or 2
    return COLUMN_LAYOUT.miniWidth * columns + COLUMN_LAYOUT.miniHeight * COLUMN_LAYOUT.gapHeight * (columns-1)
end

function private.RefreshTargetsTestSizers(pool,view)
    if pool.previewCanvas then return end
    if view then pool.sizeView=view else view=pool.sizeView end
    if not view then return end
    if not pool.moveNotesWanted and not pool.sizeHandles then return end
    pool.sizeHandles=pool.sizeHandles or {}
    for _,role in ipairs({"enemy","friendly"}) do
        local count=role=="enemy" and pool.moveNoteEnemies or pool.moveNoteFriendlies
        local on=pool.moveNotesWanted and count and count>0 and core.IsSuiteTestWanted()
        local selector=pool.layoutButtons and pool.layoutButtons[role]
        local switchable=view.venue=="battleground"or view.venue=="epicBattleground"
        -- One floating selector per venue: drop one built for the other.
        if selector and selector._targetsVenue~=view.venue then
            selector:Hide()
            pool.layoutButtons[role]=nil
            selector=nil
        end
        if on and switchable and not selector then
            local side=role
            local note=side=="enemy"and pool.enemyMoveNote or pool.friendlyMoveNote
            selector=core.NewUITargetsLayoutSelector(note,"floating",side,function()
                local current=private.Bars:ViewOfPool(pool)
                if current then return current.venue,current end
            end,view.venue)
            selector._targetsVenue=view.venue
            selector:ClearAllPoints();selector:SetPoint("BOTTOM",note,"TOP",0,6)
            pool.layoutButtons=pool.layoutButtons or {}
            pool.layoutButtons[side]=selector
        end
        if selector then selector:SetShown(on and switchable)end
        local sizer=pool.sizeHandles[role]
        if on and not sizer then
            local side=role
            local function Current()
                return pool.resizeView or private.Bars:ViewOfPool(pool) or pool.sizeView or view
            end
            local function Path()
                local venue=Current().venue
                local prefix="targets."..venue
                local source=side=="friendly" and core.GetDesiredSetting(prefix..".friendly.useEnemySettings") and "enemy" or side
                return prefix.."."..source..".barGeometry"
            end
            sizer=BlitzBetaCore.UI:TestGroupSizer({slidersOnly=true,
                minWidth=100,maxWidth=400,widthStep=5,minHeight=16,
                maxHeight=Current().venue=="epicBattleground" and 70 or 100,
                read=function()
                    local path=Path()
                    local geometry=core.GetDesiredSetting(path)
                    return geometry.width,geometry.height,path
                end,
                preview=function(width,height,details)
                    private.PreviewTargetsResize(pool,Path(),width,height,details)
                end,
                finish=function(pending) private.FinishTargetsResize(pool,pending) end,
                write=function(width,height)
                    local path=Path()
                    local geometry=core.GetDesiredSetting(path)
                    local tx=BlitzBetaCore.Settings:Begin("targets","Test Mode group sizing")
                    tx:Set(path,{width=width,height=height,spacing=geometry.spacing})
                    tx:Commit()
                end,
            })
            pool.sizeHandles[role]=sizer
        end
        if sizer then
            sizer.spec.maxHeight=view.venue=="epicBattleground" and 70 or 100
            local first=pool.entries[role=="enemy" and 1 or ROLE_CAPACITY+1]
            sizer:SetActive(on,first.homeHost)
        end
    end
end

local function ShadeSize(height)
    local target = height * 0.75
    local best = SHADE_SIZES[1]
    for index = 2, #SHADE_SIZES do
        local candidate = SHADE_SIZES[index]
        if math.abs(candidate - target) < math.abs(best - target) then
            best = candidate
        end
    end
    return best
end

-- Sole writer of the visual root's point: the non-secure visual half of an
-- entry, and homeHost beside it (a drag moves both; the column heading is
-- anchored to the first bar's homeHost).
local function PositionOverlay(entry)
    if not entry.appliedPoint or not entry.appliedRelativeFrame then return end
    local x,y=entry.appliedX,entry.appliedY
    entry.positionHost:ClearAllPoints()
    entry.positionHost:SetPoint(
        entry.appliedPoint, entry.appliedRelativeFrame, entry.appliedRelativePoint, x, y)
    entry.homeHost:ClearAllPoints()
    entry.homeHost:SetPoint(entry.appliedPoint, entry.appliedRelativeFrame, entry.appliedRelativePoint, x, y)
end

-- Large uses four diamonds in two rows; Small keeps the original 3x3.
-- The collector still counts every teammate, including overflow.
-- Battleground Targets Forever: one row on the bar's right side, centred
-- vertically, growing right to left. The objective slot is kept free unless
-- the objective icon was moved out of the bar.
function private.LayoutTargetsTeam(entry, height)
    local large = entry.teamTargetingMode == "large"
    local diamondGap = math.max(1, height * 0.04)
    local diamondSize = math.max(large and 4 or 3, height * (large and 0.50 or 0.36))
    local objectiveOut = (entry.objectiveOffsetX or 0) >= height + 6
    local right = objectiveOut and -6 or -(math.max(1, height) + 13)
    local relative, anchor = entry.overlayHost, "RIGHT"
    if entry.teamBesideObjective and not objectiveOut then
        -- The baked artwork occupies the middle of these bars. Use the
        -- reserved objective slot on its right; a hidden icon keeps its slot.
        relative, anchor, right = entry.objectiveTexture, "LEFT", -7
    end
    entry.teamCapacity = large and 4 or 9
    for index = 1, 9 do
        local diamond = entry.teamDiamonds[index]
        diamond:SetSize(diamondSize, diamondSize)
        diamond:ClearAllPoints()
        diamond:SetPoint("RIGHT", relative, anchor, right - (index - 1) * (diamondSize + diamondGap), 0)
    end
    entry.teamOverflow:ClearAllPoints()
    entry.teamOverflow:SetPoint("RIGHT", relative, anchor,
        right - entry.teamCapacity * (diamondSize + diamondGap), 0)
end

-- Off-screen rescue (as the 1.x addon did; author, 2026-09-29): a saved
-- placement whose first bar lies wholly off the screen (dragged on a bigger
-- display, say) draws at the default placement instead. The saved value is
-- kept; a drag starts from where the stack is drawn (native release).
local ANCHOR=Positioning.anchors
local defaultPlacements
local function DefaultPlacement(path)
    if not defaultPlacements then
        defaultPlacements = {}
        for _, leaves in pairs(private.descriptor.settings.sections) do
            for _, leaf in ipairs(leaves) do
                if leaf.type == "placement" then defaultPlacements[leaf.path] = leaf.default end
            end
        end
    end
    return defaultPlacements[path] or error("BlitzBetaTargetsBeta: no default placement " .. tostring(path), 2)
end
local function OnScreen(point, relativePoint, x, y, width, height)
    local on, at = ANCHOR[point], ANCHOR[relativePoint]
    if not on or not at then error("BlitzBetaTargetsBeta: unknown placement point", 2) end
    local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
    local left = at[1] * screenWidth + x - on[1] * width
    local bottom = at[2] * screenHeight + y - on[2] * height
    return left < screenWidth and left + width > 0 and bottom < screenHeight and bottom + height > 0
end

local function ApplyEntryGeometry(entry, view, quick)
    view=entry.pool and entry.pool.resizeView or view
    local width, height, spacing, point, relativePoint, x, y, columnEvery, continuous
    if entry.role == "enemy" then
        width, height, spacing, point, relativePoint, x, y, columnEvery, continuous =
            EnemyGeometry(view)
    else
        width, height, spacing, point, relativePoint, x, y, columnEvery, continuous =
            FriendlyGeometry(view)
    end
    assert(ANCHOR[point] and ANCHOR[relativePoint], "BlitzFramesTwo Beta: unknown Targets placement anchor")
    local extraWidth = ArtworkExtraWidth(view, entry.role, height)
    width = width + extraWidth
    local relativeFrame = UIParent
    local displayScale = 1
    local previewCanvas = entry.pool and entry.pool.previewCanvas
    if previewCanvas then
        point, relativePoint = "TOPLEFT", "TOPLEFT"
        relativeFrame = previewCanvas
        x = (entry.role == "enemy" and 70 or 790) - extraWidth
        y = -62
        displayScale = view.venue == "epicBattleground" and 0.68 or 0.90
        if previewCanvas._blitzPreviewRole then
            -- Centre bar+art using the same footprint as names/headings. A60.
            point, relativePoint = "TOP", "TOP"
            x = RoleHidesArt(view, entry.role) and 0 or (height + 4) / 2
            y, displayScale = -42, 1
            if view.venue=="epicBattleground"then
                -- Epic keeps its single-column specimen and separate miniature.
                columnEvery = 0
            else
                local columns=columnEvery>0 and math.ceil(PREVIEW_ROLE_CAPACITY/columnEvery)or 1
                local accessoryPing=RoleAccessorySettings(view,entry.role)
                x=x-private.TargetsColumnSpan(width,height,RoleHidesArt(view,entry.role),
                    accessoryPing,columns,
                    ObjectiveReach(view.values["targets."..view.venue.."."..entry.role..".objectiveOffsetX"]))/2
            end
        end
    else
        local rescued
        -- Grow into the former icon space on the left, preserving the right
        -- edge for left-, centre-, and right-anchored saved placements alike.
        x = x - extraWidth * (1 - ANCHOR[point][1])
        if not OnScreen(point, relativePoint, x, y, width, height) then
            rescued = DefaultPlacement("targets." .. view.venue .. "." .. entry.role .. ".placement")
            point, relativePoint, x, y = rescued.point, rescued.relativePoint, rescued.x, rescued.y
            x = x - extraWidth * (1 - ANCHOR[point][1])
        end
        entry.pool.rescued = entry.pool.rescued or {}
        entry.pool.rescued[entry.role] = rescued
    end
    if not previewCanvas then
        local factor=ANCHOR[point]
        local base={point=point,relativePoint=relativePoint,x=x+extraWidth*(1-factor[1]),y=y}
        local path="targets."..view.venue.."."..entry.role..".placement"
        local binding,reason=Positioning:Configure(entry.pool,entry.role,base,width,height,extraWidth,path,view)
        if not binding then
            assert(reason=="superseded","BlitzFramesTwo Beta: Targets geometry requires its current owner")
            return false
        end
        relativeFrame=binding.root
        point,relativePoint,x,y="TOPLEFT","TOPLEFT",0,0
    end
    local pingEnabled,pingZoom = RoleAccessorySettings(view, entry.role)
    local column, row, block = ColumnSlot(entry.roleOrdinal, columnEvery, continuous)
    local xOffset = column * (
        width + ColumnGap(height, RoleHidesArt(view, entry.role), pingEnabled,
            ObjectiveReach(view.values["targets." .. view.venue .. "." .. entry.role .. ".objectiveOffsetX"])))
    local yOffset = row * (height + spacing)
        -- Row spacing already sits at the boundary; replace it with the
        -- exact bottom-to-top block gap rather than adding it a second time.
        + block * (height * COLUMN_LAYOUT.gapHeight - spacing)
    local appliedX = x + xOffset
    local appliedY = y - yOffset
    if (quick or not entry.resizeDetailPending) and not entry.geometryInvalid and entry.appliedWidth == width
       and entry.appliedHeight == height
       and entry.appliedSpacing == spacing
       and entry.appliedPoint == point
       and entry.appliedRelativePoint == relativePoint
       and entry.appliedRelativeFrame == relativeFrame
       and entry.appliedDisplayScale == displayScale
       and entry.appliedX == appliedX
       and entry.appliedY == appliedY
       and entry.appliedPingEnabled == pingEnabled
       and entry.appliedPingZoom == pingZoom then
        return
    end
    -- A failed write leaves the old cache unusable even if the next desired
    -- layout happens to match it. Record success only after the whole apply.
    local invalid = entry.geometryInvalid
    local held = entry.pool and entry.pool.resizeView ~= nil
    local bodyChanged = invalid or entry.appliedWidth ~= width or entry.appliedHeight ~= height
    local scaleChanged = invalid or entry.appliedDisplayScale ~= displayScale
    local pingChanged = invalid or entry.appliedPingEnabled ~= pingEnabled or entry.appliedPingZoom ~= pingZoom
    local positionChanged = invalid or entry.appliedPoint ~= point or entry.appliedRelativePoint ~= relativePoint
        or entry.appliedRelativeFrame ~= relativeFrame or entry.appliedX ~= appliedX or entry.appliedY ~= appliedY
    local resize = bodyChanged or scaleChanged or pingChanged or entry.resizeDetailPending
        or entry.appliedSpacing ~= spacing
    entry.geometryInvalid = true
    if resize then
        if bodyChanged then
            entry.positionHost:SetSize(width, height)
            entry.homeHost:SetSize(width, height)
            entry.overlayHost:SetSize(width, height)
            -- Hover/press owns the overlay scale, including across geometry changes.
        end
        if scaleChanged then
            entry.positionHost:SetScale(displayScale)
            entry.homeHost:SetScale(displayScale)
            entry.secureRoot:SetScale(displayScale)
        end
        local pingSize = height
        local pingExtent = pingEnabled and pingSize * pingZoom + 10 or 0
        if bodyChanged or pingChanged or entry.appliedSpacing ~= spacing then
            entry.secureRoot:SetSize(width + pingExtent, height + spacing)
        end
        if not quick then
            local detailWidth = not held or entry.detailWidth ~= width
            local detailHeight = not held or entry.detailHeight ~= height
            if not held then
                entry.healthHost:SetAllPoints(entry.overlayHost)
                entry.healthGhost:ClearAllPoints()
                entry.healthGhost:SetPoint("TOPLEFT", entry.overlayHost, "TOPLEFT", 0, 0)
                entry.healthGhost:SetPoint("BOTTOMLEFT", entry.overlayHost, "BOTTOMLEFT", 0, 0)
                entry.backdrop:SetAllPoints(entry.overlayHost)
                entry.sheen:SetAllPoints(entry.overlayHost)
                entry.textHost:SetAllPoints(entry.overlayHost)
                entry.statusHost:SetAllPoints(entry.overlayHost)
                entry.artHost:ClearAllPoints()
                entry.artHost:SetPoint("RIGHT", entry.overlayHost, "LEFT",
                    -4 + (entry.classIconOffsetX or 0), entry.classIconOffsetY or 0)
                entry.objectiveTexture:ClearAllPoints()
                entry.objectiveTexture:SetPoint("RIGHT", entry.overlayHost, "RIGHT",
                    -6 + (entry.objectiveOffsetX or 0), entry.objectiveOffsetY or 0)
                entry.objectiveGlow:ClearAllPoints()
                entry.objectiveGlow:SetPoint("CENTER", entry.objectiveTexture, "CENTER", 0, 0)
                entry.pingIcon:ClearAllPoints()
                entry.pingVisual:SetPoint("CENTER",entry.overlayHost,"RIGHT",4+pingSize/2,0)
                entry.pingIcon:SetPoint("CENTER",entry.pingVisual,"CENTER",0,0)
                entry.pingHighlight:ClearAllPoints()
                entry.pingHighlight:SetPoint("CENTER", entry.pingIcon, "CENTER", 0, 0)
                entry.pingGlow:ClearAllPoints()
                entry.pingGlow:SetPoint("CENTER", entry.pingIcon, "CENTER", 0, 0)
                entry.accessoryHost:ClearAllPoints()
                entry.accessoryHost:SetPoint("LEFT", entry.overlayHost, "RIGHT", 4, 0)
            end
            if detailWidth then
                entry.healthGhost:SetWidth(width)
                local rampWidth = private.BarArt.CapWidth(width)
                entry.healthBackground:ClearAllPoints()
                entry.healthBackground:SetPoint("TOPLEFT", entry.healthHost, "TOPLEFT", 0, 0)
                entry.healthBackground:SetPoint("BOTTOMRIGHT", entry.healthHost, "BOTTOMRIGHT", -rampWidth, 0)
                entry.healthBackgroundCap:ClearAllPoints()
                entry.healthBackgroundCap:SetPoint("TOPRIGHT", entry.healthHost, "TOPRIGHT", 0, 0)
                entry.healthBackgroundCap:SetPoint("BOTTOMLEFT", entry.healthHost, "BOTTOMRIGHT", -rampWidth, 0)
                entry.pingRoot:ClearAllPoints()
                entry.pingRoot:SetPoint("LEFT", entry.secureRoot, "LEFT", width + 4, 0)
            end
            if detailHeight then
                local artSize = entry.classIconSize or height
                entry.artHost:SetSize(artSize, artSize)
                FitSkinFrame(entry.artRound == true, entry.artFrame, entry.artHost)
                entry.accessoryHost:SetSize(math.max(1, height - 2), height)
                private.LayoutTargetsTeam(entry, height)
            end
            -- The presentation pass owns labels/objectives during a held
            -- resize; ordinary layout still prepares unused slots as before.
            if not held then
                if entry.resizeDetailPending or entry.appliedWidth ~= width or entry.appliedHeight ~= height then
                    entry.nameText:SetWidth(width - 12)
                    entry.nameText:SetHeight(height)
                end
                local objectiveSize = math.max(1, height)
                entry.objectiveTexture:SetSize(objectiveSize, objectiveSize)
                FitSkinFrame(entry.objectiveRound == true, entry.objectiveFrame, entry.objectiveTexture)
                entry.objectiveGlow:SetSize(objectiveSize * OBJECTIVE_RAY_SCALE, objectiveSize * OBJECTIVE_RAY_SCALE)
                for _, flare in ipairs(private.LightShowFlares(entry, "objective")) do
                    flare.texture:SetSize(objectiveSize * OBJECTIVE_RAY_SCALE, objectiveSize * OBJECTIVE_RAY_SCALE)
                end
            end
            if detailHeight or pingChanged then
                entry.pingIcon:SetSize(pingSize, pingSize)
                entry.pingHighlight:SetSize(pingSize, pingSize)
                local borderSize,borderSlice=private.TargetsPingBorderSize(pingSize)
                entry.pingGlow:SetSize(borderSize,borderSize)
                entry.pingGlow:SetTextureSliceMargins(borderSlice,borderSlice,borderSlice,borderSlice)
                entry.pingRim:SetTextureSliceMargins(borderSlice,borderSlice,borderSlice,borderSlice)
                entry.pingRoot:SetSize(pingSize, pingSize)
                entry.pingVisual:SetSize(pingSize,pingSize)
                if entry.previewPing then entry.previewPing:SetSize(pingSize,pingSize)end
                entry.pingEnabled = pingEnabled == true
                if entry.previewPing then entry.previewPing:SetShown(entry.pingEnabled) end
                if entry.pingEnabled then
                    if entry.authored then entry.pingRoot:Hide() else entry.pingRoot:Show() end
                else
                    ResetPingFeedback(entry)
                    entry.pingRoot:Hide()
                end
                local pool,epoch=entry.pool,entry.pingArtEpoch
                if not PaintPingVisibility(entry,function()
                    return entry.pool==pool and not pool.retired and entry.pingArtEpoch==epoch
                end)then return false end
            end
            entry.detailWidth, entry.detailHeight = width, height
        end
    end
    if positionChanged then
        entry.secureRoot:ClearAllPoints()
        if previewCanvas then
            entry.secureRoot:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        else
            entry.secureRoot:SetPoint("TOPLEFT", relativeFrame, "TOPLEFT", appliedX, appliedY)
        end
    end
    entry.appliedPoint = point
    entry.appliedRelativePoint = relativePoint
    entry.appliedRelativeFrame = relativeFrame
    entry.appliedX = appliedX
    entry.appliedY = appliedY
    if positionChanged then PositionOverlay(entry) end
    Feedback:SetHoverScale(entry.pingMotion,pingZoom)
    entry.appliedWidth = width
    -- BTF: health end fades match the raid frames (short, width-scaled).
    if entry.edgeFeather and entry.edgeFeatherLeft and entry.healthTexture then
        pcall(private.BarArt.AnchorFeathers, entry.edgeFeather, entry.edgeFeatherLeft, entry.healthTexture, width)
    end
    entry.appliedHeight = height
    entry.appliedSpacing = spacing
    entry.appliedDisplayScale = displayScale
    entry.appliedPingEnabled = pingEnabled
    entry.appliedPingZoom = pingZoom
    entry.geometryInvalid = nil
    entry.resizeDetailPending=quick or nil
    CardHover.Refresh(entry)
    ApplyPingFeedback(entry)
end

function private.PreviewTargetsResize(pool,path,width,height,details)
    if InCombatLockdown() then return end
    local view=private.Bars:ViewOfPool(pool) or pool.sizeView
    if not view then return end
    if not pool.resizeView then
        -- A drag's passes leave out what only an ordinary layout sets, so a
        -- sample bar still waiting for its turn after a paced pool layout
        -- has its inner layout finished before the drag takes hold.
        local paced=pool.pacedGeometryView
        if paced then
            for _,index in ipairs(pool.entryIndices) do
                local entry=pool.entries[index]
                local count=entry.role=="enemy" and pool.moveNoteEnemies or pool.moveNoteFriendlies
                if entry.resizeDetailPending and entry.roleOrdinal<=count
                    and ApplyEntryGeometry(entry,paced)==false then return false end
            end
        end
        pool.resizeBaseView=view
        pool.resizeValues={}
        pool.resizeView=setmetatable({values=setmetatable(pool.resizeValues,{__index=view.values})},{__index=view})
    end
    pool.resizeValues[path..".width"],pool.resizeValues[path..".height"]=width,height
    local source=path:match("^targets%.%a+%.(%a+)%.barGeometry$")
    local roles={ [source]=true }
    if source=="enemy" and view.values["targets."..view.venue..".friendly.useEnemySettings"] then roles.friendly=true end
    for _,index in ipairs(pool.entryIndices) do
        local entry=pool.entries[index]
        local count=entry.role=="enemy" and pool.moveNoteEnemies or pool.moveNoteFriendlies
        if roles[entry.role] and entry.roleOrdinal<=count
            and ApplyEntryGeometry(entry,pool.resizeView,not details)==false then return false end
    end
    private.RefreshTargetsResizeBackdrop(pool,pool.resizeView,roles)
    if details then private.Bars:RefreshResize(pool,roles) end
    private.RefreshTargetsTestSizers(pool,pool.resizeView)
end

function private.FinishTargetsResize(pool,pending)
    local view=pool.resizeBaseView
    pool.resizeView,pool.resizeValues,pool.resizeBaseView=nil,nil,nil
    if not view then return end
    pool.sizeView=view
    pool.geometryInvalid=true
    if pending then return end -- Final settings apply prepares every slot once.
    if InCombatLockdown() then
        pool.pendingGeometryView=view
        pool.pendingGeometryGeneration=view.generations["settings.targets."..view.venue]
        return
    end
    private.ApplyTargetsPoolGeometry(pool,view,view.generations["settings.targets."..view.venue])
    private.Bars:RefreshResize(pool,{enemy=true,friendly=true})
end

local function LayoutHeading(frame, fontSize)
    local lower = 9
    local upper = lower + fontSize + 9
    frame._text:ClearAllPoints()
    -- Include the one-pixel rule centres, not just their bottom anchors. A60.
    frame._text:SetPoint("CENTER", frame, "BOTTOM", 0, (lower + upper + 1) / 2)
    frame._text:SetHeight(fontSize + 3)
    local function Place(rule, y)
        for index = 1, #rule do
            local line = rule[index]
            line:ClearAllPoints()
            if line._side == "left" then
                line:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0,
                    y + line._dy)
                line:SetPoint("BOTTOMRIGHT", frame, "BOTTOM", 0,
                    y + line._dy)
            else
                line:SetPoint("BOTTOMLEFT", frame, "BOTTOM", 0,
                    y + line._dy)
                line:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0,
                    y + line._dy)
            end
        end
    end
    Place(frame.ruleBottom, lower)
    Place(frame.ruleTop, upper)
    frame.ruleGlow:ClearAllPoints()
    frame.ruleGlow:SetPoint("LEFT", frame, "BOTTOMLEFT", 0, lower + 0.5)
    frame.ruleGlow:SetPoint("RIGHT", frame, "BOTTOMRIGHT", 0, lower + 0.5)
    for index, plate in ipairs(frame.headingPlates) do
        plate:ClearAllPoints()
        plate:SetPoint("BOTTOMLEFT", frame, index == 1 and "BOTTOMLEFT" or "BOTTOM", 0, lower - 2)
        plate:SetPoint("BOTTOMRIGHT", frame, index == 1 and "BOTTOM" or "BOTTOMRIGHT", 0, lower - 2)
        plate:SetHeight(upper - lower + 4)
    end
end

local function PositionRoleHeading(frame, count)
    frame._count = count
    local band=type(frame._continuous)=="number" and frame._continuous or 2
    local steps=frame._every>0 and count>frame._every
        and (frame._continuous==true and math.floor((count-1)/frame._every)
            or math.min(band,math.ceil(count/frame._every))-1)or 0
    local step=steps*frame._columnStep
    local width, x = frame._barWidth + step, (step - frame._artWidth) / 2
    if frame._spanWidth == width and frame._spanX == x then return end
    frame:SetSize(width, 64)
    frame._text:SetWidth(width)
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOM", frame._firstBar, "TOP", x, 0)
    frame._spanWidth, frame._spanX = width, x
end

local function ConfigureRoleHeading(frame, bar, width, height, art, every, pingEnabled, continuous)
    frame._firstBar, frame._barWidth, frame._artWidth = bar, width, art
    frame._every, frame._columnStep = every or 0, width + ColumnGap(height, art == 0, pingEnabled)
    frame._continuous=continuous
    PositionRoleHeading(frame, frame._count or 0)
end

local function ApplyHeadingGeometry(pool, view)
    local enemyWidth, enemyHeight, _, _, _, _, _, enemyEvery, enemyContinuous =
        EnemyGeometry(view)
    local friendlyWidth, friendlyHeight, _, _, _, _, _, friendlyEvery, friendlyContinuous = FriendlyGeometry(view)
    enemyWidth = enemyWidth + ArtworkExtraWidth(view, "enemy", enemyHeight)
    friendlyWidth = friendlyWidth + ArtworkExtraWidth(view, "friendly", friendlyHeight)
    local enemyBar = pool.entries[1].homeHost
    local friendlyBar = pool.entries[ROLE_CAPACITY + 1].homeHost
    local enemyArt = RoleHidesArt(view, "enemy") and 0 or enemyHeight + 4
    local friendlyArt = RoleHidesArt(view, "friendly")
        and 0 or friendlyHeight + 4
    -- Epic's specimen stays single-column beside its layout miniature.
    -- Normal specimens and world/live headings follow their actual columns.
    if view.venue=="epicBattleground"and pool.previewCanvas and pool.previewCanvas._blitzPreviewRole then
        enemyEvery, friendlyEvery = 0, 0
    end
    ConfigureRoleHeading(pool.enemyHeading, enemyBar, enemyWidth, enemyHeight, enemyArt, enemyEvery,
        RoleAccessorySettings(view, "enemy"),enemyContinuous)
    ConfigureRoleHeading(pool.friendlyHeading, friendlyBar, friendlyWidth, friendlyHeight, friendlyArt, friendlyEvery,
        RoleAccessorySettings(view, "friendly"),friendlyContinuous)
end

local function LayoutColumnMiniature(pool, view)
    local mini = pool.columnMiniature
    if not mini then return end
    local Geometry = mini.role == "enemy" and EnemyGeometry or FriendlyGeometry
    local width, height, _, _, _, _, _, every, continuous = Geometry(view)
    width = width + ArtworkExtraWidth(view, mini.role, height)
    local count = every > 0 and 40 or 20
    mini.every, mini.count = every, count
    mini:ClearAllPoints()
    local art = RoleHidesArt(view, mini.role) and 0 or height + 4
    mini:SetPoint("TOPLEFT", pool.previewCanvas, "TOP", (width + art) / 2 + 28, -42)
    mini:SetSize(private.ColumnMiniatureWidth(every,continuous), 1)
    for index = 1, 40 do
        local bar = mini.bars[index]
        local column, row, block = ColumnSlot(index, every, continuous)
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", mini, "TOPLEFT",
            column * (COLUMN_LAYOUT.miniWidth + COLUMN_LAYOUT.miniHeight * COLUMN_LAYOUT.gapHeight),
            -(row * (COLUMN_LAYOUT.miniHeight + COLUMN_LAYOUT.miniSpacing)
                + block * (COLUMN_LAYOUT.miniHeight * COLUMN_LAYOUT.gapHeight - COLUMN_LAYOUT.miniSpacing)))
        bar:SetShown(index <= count)
    end
end

local function ApplyPoolGeometryNow(pool, view, geometryGeneration)
    pool.geometryInvalid = true
    -- Test Mode's bars on the screen arrive one a frame (Targets/Bars.lua).
    -- Once every entry has had one full layout, a new layout (another venue,
    -- an edit) sizes and places all of them here and leaves each entry's
    -- inner layout pending, as a size drag does; the entry finishes it at
    -- its own turn (private.FinishTargetsEntryGeometry). Live bars and
    -- options previews are laid out whole, as before.
    local world = pool.authored and not pool.previewCanvas
    local paced = world and pool.detailsLaidOut or nil
    for _, index in ipairs(pool.entryIndices) do
        if ApplyEntryGeometry(pool.entries[index],view,paced)==false then return false end
    end
    pool.pacedGeometryView = paced and view or nil
    if world then pool.detailsLaidOut = true end
    ApplyHeadingGeometry(pool, view)
    LayoutColumnMiniature(pool, view)
    pool.appliedGeometryGeneration = geometryGeneration
    pool.appliedGeometryVenue = view.venue
    pool.appliedLayoutCapacity=view.layoutCapacity
    pool.appliedArtFamily = view.values["core.shared.artFamily"]
    pool.appliedScreenWidth, pool.appliedScreenHeight = UIParent:GetWidth(), UIParent:GetHeight()
    pool.geometryInvalid = nil
    private.RefreshTargetsTestSizers(pool,view)
    if pool.previewCanvas and pool.previewCanvas._uiPreviewFit then core.RefreshUIPreviewScales() end
end

-- Generations count per venue section, so two venues can share a number:
-- the live pool, built at login for a battleground, would take an epic
-- battleground's first session as already laid out. Venue and generation.
-- The screen too: a size changed since (resolution or UI scale) lays the
-- bars out again at the next session, Test Mode's start included, so the
-- off-screen rescue sees the screen they are drawn on.
local function GeometryCurrent(pool, view, geometryGeneration)
    return not pool.geometryInvalid and pool.appliedGeometryGeneration == geometryGeneration
        and pool.appliedGeometryVenue == view.venue
        and pool.appliedLayoutCapacity==view.layoutCapacity
        and pool.appliedArtFamily == view.values["core.shared.artFamily"]
        and pool.appliedScreenWidth == UIParent:GetWidth()
        and pool.appliedScreenHeight == UIParent:GetHeight()
end

-- Geometry belongs to the same protected pool across sessions. Keep only
-- the latest requested layout during combat; the existing combat-drop event
-- applies it. Matching the applied layout also cancels an older request.
local pendingPoolGeometry = {}
local function ClearPendingGeometry(pool)
    pendingPoolGeometry[pool] = nil
    pool.pendingGeometryView, pool.pendingGeometryGeneration = nil, nil
end
local function ApplyPoolGeometry(pool, view, geometryGeneration)
    if pool.previewCanvas and not pool.authored then
        if not private.RefreshTargetsPreviewPingArtwork(pool,view,function()return not pool.retired end)then return false end
    end
    if GeometryCurrent(pool, view, geometryGeneration) then
        ClearPendingGeometry(pool)
        return true
    end
    pool.pendingGeometryView, pool.pendingGeometryGeneration = view, geometryGeneration
    pendingPoolGeometry[pool] = true
    if InCombatLockdown() then return false end
    if ApplyPoolGeometryNow(pool,view,geometryGeneration)==false then return false end
    ClearPendingGeometry(pool)
    return true
end

-- The inner layout of one entry that a paced pool layout left pending.
function private.FinishTargetsEntryGeometry(surfaceSlotID)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then error("BlitzBetaTargetsBeta: geometry slot mismatch", 2) end
    local view = entry.pool.pacedGeometryView
    if view and entry.resizeDetailPending then ApplyEntryGeometry(entry, view) end
end

local function BuildWaiting(prefix, role, pool)
    local frame = CreateFrame("Frame", prefix .. role .. "Waiting", UIParent)
    frame:SetFrameStrata("MEDIUM")
    frame:Hide()
    local label = frame:CreateFontString(
        prefix .. role .. "WaitingText", "OVERLAY", "GameFontNormal")
    label:SetTextColor(1, 1, 1, 0.92)
    label:SetShadowColor(0, 0, 0, 0.9)
    label:SetShadowOffset(1, -1)
    label:SetJustifyH("CENTER")
    label:SetJustifyV("MIDDLE")
    frame.label = label
    -- Empty columns have no visible secure bar to drag. Use this plain
    -- caption as the handle for the same column placement, never a preview.
    if not pool.previewCanvas then
        local entry = pool.entries[role == "Enemy" and 1 or ROLE_CAPACITY + 1]
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", function(self) Positioning:Start(entry,self) end)
        frame:SetScript("OnDragStop", function() Positioning:Release(entry) end)
        frame:SetScript("OnMouseUp", function(_, button)
            if button == "LeftButton" then Positioning:Release(entry) end
        end)
        frame:SetScript("OnHide", function(self)
            Positioning:HostHidden(pool,self)
        end)
    end
    return frame
end

local function BuildHeading(prefix, role, allocationOnly)
    local frame = CreateFrame("Frame", prefix .. role .. "Heading", UIParent)
    frame:SetSize(300, 24)
    frame:Hide()
    local text = frame:CreateFontString(
        prefix .. role .. "HeadingText", "OVERLAY", "GameFontNormal")
    text:SetWidth(300)
    text:SetHeight(24)
    text:SetJustifyH("CENTER")
    text:SetJustifyV("MIDDLE")
    text:SetShadowColor(0, 0, 0, 1)
    text:SetShadowOffset(1, -1)
    -- The pool presentation/preparation lifetime binds its selected face.
    frame._text = text
    frame.ruleTop = {}
    frame.ruleBottom = {}
    local glow = frame:CreateTexture(nil, "OVERLAY")
    glow:SetTexture(ROOT .. "HeadingUnderline.tga", "CLAMP", "CLAMP", "TRILINEAR")
    glow:SetTexCoord(0, 1, 0, 90 / 128)
    glow:SetHeight(24) glow:SetAlpha(0.60)
    glow:SetSnapToPixelGrid(false) glow:SetTexelSnappingBias(0)
    frame.ruleGlow = glow
    for sideIndex = 1, 2 do
        local side = sideIndex == 1 and "left" or "right"
        local top = frame:CreateTexture(nil, "OVERLAY")
        local bottom = frame:CreateTexture(nil, "OVERLAY")
        top:SetHeight(1)
        bottom:SetHeight(1)
        top:SetColorTexture(1, 1, 1, 1)
        bottom:SetColorTexture(1, 1, 1, 1)
        local from = side == "left"
            and CreateColor(0.85, 0.66, 0.22, 0)
            or CreateColor(0.85, 0.66, 0.22, 0.55)
        local to = side == "left"
            and CreateColor(0.85, 0.66, 0.22, 0.55)
            or CreateColor(0.85, 0.66, 0.22, 0)
        top:SetGradient("HORIZONTAL", from, to)
        top:SetAlpha(0.40)
        bottom:SetGradient("HORIZONTAL", from, to)
        bottom:SetAlpha(0) -- Geometry stays authoritative; authored plain glow draws the rule. A60.
        top._side, top._dy = side, 0
        bottom._side, bottom._dy = side, 0
        frame.ruleTop[#frame.ruleTop + 1] = top
        frame.ruleBottom[#frame.ruleBottom + 1] = bottom
    end
    -- Quiet centre charcoal, fading sideways; text stays native/localizable.
    -- The supplied reference has no solid gold trapezoid. A60.
    frame.headingPlates = {}
    for index = 1, 2 do
        local plate = frame:CreateTexture(nil, "ARTWORK", nil, -1)
        plate:SetColorTexture(1, 1, 1, 1)
        plate:SetGradient("HORIZONTAL",
            CreateColor(0.025, 0.027, 0.030, index == 1 and 0 or 0.55),
            CreateColor(0.025, 0.027, 0.030, index == 1 and 0.55 or 0))
        frame.headingPlates[index] = plate
    end
    frame.headingPlate = frame.headingPlates[1]
    LayoutHeading(frame, 13)
    return frame, text
end

-- Battleground Targets Forever: Targets background texture and the soft
-- shadow behind each frame group, chosen in Bar Appearance.
local TargetsLook = {backdrops=setmetatable({}, {__mode="k"}), shades=setmetatable({}, {__mode="k"})}
local RAID_SHADOW = "Interface\\AddOns\\BattlegroundTargetsForever\\RaidFrames\\Textures\\PaperGlow.tga"
private.TargetsLook = TargetsLook
local function LookSetting(path)
    local Settings = core.facade and core.facade.Settings
    if not Settings then return nil end
    local ok, value = pcall(Settings.Get, Settings, path)
    if ok and not issecretvalue(value) then return value end
end
local function BackgroundAsset(path)
    local name = LookSetting(path or "core.shared.media.targetsBackground")
    if type(name) ~= "string" or name == "default" then return nil end
    local stub = LibStub
    if issecretvalue(stub) or type(stub) ~= "table" or type(stub.GetLibrary) ~= "function" then return nil end
    local ok, media = pcall(stub.GetLibrary, stub, "LibSharedMedia-3.0", true)
    if not ok or type(media) ~= "table" or type(media.Fetch) ~= "function" then return nil end
    local fetched, asset = pcall(media.Fetch, media, "statusbar", name, true)
    if fetched and not issecretvalue(asset)
        and (type(asset) == "string" and asset ~= "" or type(asset) == "number" and asset > 0) then
        return asset
    end
end
local function PaintBackdrop(texture, asset)
    if asset then texture:SetTexture(asset, "CLAMP", "CLAMP", "LINEAR")
    else texture:SetColorTexture(1, 1, 1, 1) end
    texture:SetGradient("VERTICAL",
        CreateColor(0.03, 0.03, 0.04, 1),
        CreateColor(0.24, 0.24, 0.26, 1))
end
local function ShadeAlpha(frame)
    if frame and frame._btfRaidHidden then return 0 end
    return LookSetting("core.shared.targetsShadow") == false and 0 or 1
end
local function EntryBackground(entry)
    return BackgroundAsset(entry and entry.raidLook and "core.shared.media.raidBackground" or nil)
end
function TargetsLook.TrackBackdrop(texture, entry)
    TargetsLook.backdrops[texture] = entry or true
    PaintBackdrop(texture, EntryBackground(entry))
end
function TargetsLook.TrackShade(frame)
    TargetsLook.shades[frame] = true
    frame:SetAlpha(ShadeAlpha(frame))
end
function TargetsLook.Refresh()
    for texture, entry in pairs(TargetsLook.backdrops) do
        pcall(PaintBackdrop, texture, EntryBackground(type(entry) == "table" and entry or nil))
    end
    for frame in pairs(TargetsLook.shades) do pcall(frame.SetAlpha, frame, ShadeAlpha(frame)) end
end
-- Raid-style enemy bars: raid textures, a soft shadow behind each bar (the
-- raid frames' own, following its Frame Shadow switch) and no group shade.
function TargetsLook.ApplyRaidLook(entry, on)
    on = on == true
    if on and not entry.raidShadow then
        local shadow = entry.overlayHost:CreateTexture(nil, "BACKGROUND", nil, -8)
        shadow:SetTexture(RAID_SHADOW, "CLAMP", "CLAMP", "LINEAR")
        shadow:SetVertexColor(0, 0, 0, .38)
        shadow:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
        shadow:SetTextureSliceMargins(14, 14, 14, 14)
        shadow:SetPoint("TOPLEFT", entry.overlayHost, "TOPLEFT", -10, 10)
        shadow:SetPoint("BOTTOMRIGHT", entry.overlayHost, "BOTTOMRIGHT", 10, -10)
        shadow:SetSnapToPixelGrid(false) shadow:SetTexelSnappingBias(0)
        local material = core.modules.raidframes and core.modules.raidframes.Material
        if material and material.TrackShadow then material.TrackShadow(shadow) end
        entry.raidShadow = shadow
    end
    if entry.raidShadow then entry.raidShadow:SetShown(on) end
    if entry.raidLook ~= on then
        entry.raidLook = on
        if entry.backdrop then pcall(PaintBackdrop, entry.backdrop, EntryBackground(entry)) end
    end
    local pool = entry.pool
    local shade = pool and pool.enemyShade
    if shade and shade._btfRaidHidden ~= on then
        shade._btfRaidHidden = on
        shade:SetAlpha(ShadeAlpha(shade))
    end
end
do
    local watched = {["core.shared.media.targetsBackground"]=true, ["core.shared.targetsShadow"]=true,
        ["core.shared.media.raidBackground"]=true}
    local previous = core.OnSettingsChanged
    core.OnSettingsChanged = function(generation, sections)
        if previous then previous(generation, sections) end
        if sections and not sections["core.shared"] then return end
        local paths = core.GetChangedSettingPaths and core.GetChangedSettingPaths(sections)
        if paths then
            local any = false
            for path in pairs(watched) do if paths[path] then any = true end end
            if not any then return end
        end
        TargetsLook.Refresh()
    end
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_LOGIN")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:SetScript("OnEvent", function() TargetsLook.Refresh() end)
end

local function BuildRoleShade(prefix, role)
    local frame = CreateFrame("Frame", prefix .. role .. "Shade", UIParent)
    frame:SetFrameLevel(0)
    frame:Hide()
    local texture = frame:CreateTexture(nil, "BACKGROUND")
    texture:SetAllPoints(frame)
    texture:SetVertexColor(0, 0, 0, 1)
    texture:SetAlpha(0.60)
    texture:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    frame.texture = texture
    TargetsLook.TrackShade(frame)
    return frame
end

local function LayoutRoleShade(pool, role, count)
    local shade = role == "enemy" and pool.enemyShade or pool.friendlyShade
    if not shade or count <= 0 then
        if shade then shade:Hide() end
        return
    end
    local offset = role == "enemy" and 0 or ROLE_CAPACITY
    local first = pool.entries[offset + 1]
    local totalWidth = first.appliedWidth
    local totalHeight = first.appliedHeight
    for ordinal = 2, math.min(count, ROLE_CAPACITY) do
        local entry = pool.entries[offset + ordinal]
        local right = (entry.appliedX - first.appliedX)
            + (entry.appliedWidth)
        local bottom = (first.appliedY - entry.appliedY)
            + (entry.appliedHeight)
        if right > totalWidth then totalWidth = right end
        if bottom > totalHeight then totalHeight = bottom end
    end
    local height = first.appliedHeight
    local art = first.artHost:IsShown() and height + 4 or 0
    local feather = ShadeSize(height)
    if shade._blitzPreviewFocus then
        feather = math.max(64, feather)
        local point, relative, relativePoint, x, y = shade:GetPoint(1)
        -- Native anchors resize the Core mask; unchanged bounds need no writes. A60.
        if point == "TOPLEFT" and relative == first.homeHost and relativePoint == "TOPLEFT"
           and x == -art - feather and y == feather
           and shade:GetParent() == pool.previewCanvas
           and shade:GetScale() == (first.appliedDisplayScale or 1)
           and shade:GetWidth() == totalWidth + art + feather * 2
           and shade:GetHeight() == totalHeight + feather * 2 then
            if not shade:IsShown() then shade:Show() end
            return
        end
    end
    local parent = pool.previewCanvas or UIParent
    if shade:GetParent() ~= parent then shade:SetParent(parent) end
    shade:SetScale(first.appliedDisplayScale or 1)
    shade:ClearAllPoints()
    -- Where the first bar rests.
    shade:SetPoint("TOPLEFT", first.homeHost, "TOPLEFT",
        -art - feather, feather)
    shade:SetSize(
        totalWidth + art + feather * 2,
        totalHeight + feather * 2)
    if not shade._blitzPreviewFocus and shade._roleFeather~=feather then
        shade.texture:SetTexture(SHADE_TEXTURES[feather])
        shade.texture:SetAlpha(0.60)
        shade.texture:SetTextureSliceMargins(
            feather, feather, feather, feather)
        shade._roleFeather=feather
    end
    shade:Show()
end

function private.RefreshTargetsResizeBackdrop(pool,view,roles)
    ApplyHeadingGeometry(pool,view)
    for role in pairs(roles) do
        LayoutRoleShade(pool,role,role=="enemy" and pool.moveNoteEnemies or pool.moveNoteFriendlies)
    end
end

local function HideWaiting(pool)
    if not pool then return end
    local operation={};pool.waitingTextOperation=operation
    private.TargetsText:Retire(pool,"waiting")
    if pool.waitingTextOperation~=operation then return end
    if pool.waiting then
        pool.enemyShade:Hide()
        pool.friendlyShade:Hide()
    end
    pool.enemyWaiting:Hide()
    pool.friendlyWaiting:Hide()
    pool.waiting = nil
end

local function LayoutWaitingRole(pool, view, role, shown, textSize)
    local operation=pool.waitingTextOperation
    local waiting = role == "enemy"
        and pool.enemyWaiting or pool.friendlyWaiting
    local shade = role == "enemy" and pool.enemyShade or pool.friendlyShade
    if not shown then
        private.TargetsText:Cancel(pool,"waiting",waiting.label)
        if pool.waitingTextOperation~=operation then return end
        waiting:Hide()
        shade:Hide()
        return
    end
    local offset = role == "enemy" and 0 or ROLE_CAPACITY
    local entry = pool.entries[offset + 1]
    local width = entry.appliedWidth
    local height = entry.appliedHeight
    local art = RoleHidesArt(view, role) and 0 or height + 4
    local feather = ShadeSize(height)
    if shade._blitzPreviewFocus then feather = math.max(64, feather) end
    local labelSize = textSize * WAITING_TEXT_SCALE
    local panelHeight = WAITING_TEXT_TOP + labelSize + 2
        + WAITING_TEXT_GAP
        + width * WAITING_PORTRAIT_SCALE / WAITING_PORTRAIT_ASPECT
        + WAITING_PAD_BOTTOM
    waiting:SetParent(pool.previewCanvas or UIParent)
    waiting:SetScale(entry.appliedDisplayScale)
    waiting:ClearAllPoints()
    waiting:SetPoint("TOPLEFT", entry.overlayHost, "TOPLEFT", 0, 0)
    waiting:SetSize(width, panelHeight)
    waiting.label:ClearAllPoints()
    waiting.label:SetPoint("CENTER", waiting, "CENTER", -art / 2, 0)
    waiting.label:SetWidth(width - 8)
    waiting.label:SetHeight(panelHeight)
    local _,fontStatus=private.TargetsText:Paint(pool,"waiting",waiting.label,BlitzBetaCore.Locale:Get(
        role == "enemy" and "WAITING_ENEMIES" or "WAITING_ALLIES"),
        BlitzBetaCore.Settings:Get("core.shared.media.font"),nil,labelSize,"")
    if fontStatus=="cancelled"or pool.waitingTextOperation~=operation then return end
    waiting.label:SetAlpha(1)
    waiting:Show()

    local parent = pool.previewCanvas or UIParent
    if shade:GetParent() ~= parent then shade:SetParent(parent) end
    shade:SetScale(entry.appliedDisplayScale)
    shade:ClearAllPoints()
    shade:SetPoint("TOPLEFT", waiting, "TOPLEFT", -art - feather, feather)
    shade:SetSize(width + art + feather * 2, panelHeight + feather * 2)
    if not shade._blitzPreviewFocus then
        shade.texture:SetTexture(SHADE_TEXTURES[feather])
        shade.texture:SetAlpha(WAITING_SHADE_ALPHA)
        -- The occupied-group painter must restore its own alpha/material.
        shade._roleFeather=nil
        shade.texture:SetTextureSliceMargins(
            feather, feather, feather, feather)
    end
    shade:Show()
end

private.TargetSelection = {
    curve = .8,
    cells = {{1,1},{2,1},{3,1},{1,2},{3,2},{1,3},{2,3},{3,3}},
    halo = {0,18,46,64}, rim = {9,18,46,55},
}

-- Approved BG prototype: unchanged artwork in explicitly sized UI pieces.
-- Build only on first selection; hover, target changes and resizing reuse it.
-- Raid frames retain BarArt.CreateSelection and its native alpha path.
function private.TargetSelection:Refresh(entry)
    local frame = entry.selectionFrame
    -- Battleground Targets Forever: a duel has one target; no selection frame.
    local shown = entry.targeted and not entry.noSelection
    frame:SetAlpha(shown and 1 or 0)
    if not shown then return end
    local width, height = entry.appliedWidth, entry.appliedHeight
    local artShown = entry.artHost:IsShown()
    local shape = entry.beveledBar and "Bevel" or "Round"
    local pieces = entry.selectionPieces
    if not pieces then
        pieces = {halo={}, rim={}}
        entry.selectionPieces = pieces
        for _, key in ipairs({"halo", "rim"}) do
            for _, cell in ipairs(self.cells) do
                local texture = frame:CreateTexture(nil, "OVERLAY", nil, key=="halo" and 0 or 1)
                texture:SetBlendMode(key=="halo" and "ADD" or "BLEND")
                if key=="halo" then texture:SetVertexColor(1, .74, .28, .82*.75)
                else texture:SetVertexColor(1, 1, 1, 1) end
                texture:SetSnapToPixelGrid(false) texture:SetTexelSnappingBias(0)
                pieces[key][#pieces[key]+1] = {texture=texture, column=cell[1], row=cell[2]}
            end
        end
    end
    if pieces.width==width and pieces.height==height
       and pieces.artShown==artShown and pieces.shape==shape then return end
    local left = artShown and height+4 or 0
    local total = width+left
    local limit = math.min((total-1)/16, (height-1)/16)
    local scale = math.min(self.curve, limit)
    local inset = .5*math.min(1, limit)
    local stem = SHARED.."SelectionBG"..shape
    for _, key in ipairs({"halo", "rim"}) do
        local coords = self[key]
        local padding = (key=="halo" and 10.5 or 1.5)*scale-inset
        local corner = (key=="halo" and 18 or 9)*scale
        local xs = {0, corner, total+2*padding-corner, total+2*padding}
        local ys = {0, corner, height+2*padding-corner, height+2*padding}
        for _, part in ipairs(pieces[key]) do
            local t, col, row = part.texture, part.column, part.row
            if pieces.shape~=shape then
                t:SetTexture(stem..(key=="halo" and "Halo.tga" or "RimMedium.tga"),
                    "CLAMP", "CLAMP", "LINEAR")
                t:SetTexCoord(coords[col]/64, coords[col+1]/64, coords[row]/64, coords[row+1]/64)
            end
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", frame, "TOPLEFT", xs[col]-left-padding, padding-ys[row])
            local w, h = math.max(0, xs[col+1]-xs[col]), math.max(0, ys[row+1]-ys[row])
            t:SetSize(w, h) t:SetShown(w>0 and h>0)
        end
    end
    pieces.width, pieces.height, pieces.artShown, pieces.shape = width, height, artShown, shape
end

local function RefreshCardGlow(entry)
    local glow = entry.cardGlow
    -- An allocated/hidden slot has no geometry until its first owned layout.
    if entry.appliedHeight==nil then return end
    local cue,halo=entry.cardMotion.look.highlight,entry.cardMotion.look.glow
    local alpha = entry.targeted and 0 or cue
    private.TargetSelection:Refresh(entry)
    -- Battleground Targets Forever: hover keeps only the zoom, as on the raid
    -- frames. The halo glow and the light rim stay hidden.
    entry.approachHaloHost:SetAlpha(0)
    if entry.paintedGlowAlpha ~= 0 then
        entry.glowFrame:SetAlpha(0)
        entry.paintedGlowAlpha = 0
    end
    if true then
        glow:Hide()
        entry.cardRim:Hide()
        return
    end
    -- The glow's shape depends only on the bar's height and whether its art
    -- shows: laid out when those change, not on every hover. Pointer and
    -- target events switch the glow immediately, independently of zoom.
    local height = entry.appliedHeight
    local artShown = entry.artHost:IsShown()
    if entry.glowLayoutHeight ~= height or entry.glowLayoutArt ~= artShown then
        entry.glowLayoutHeight, entry.glowLayoutArt = height, artShown
        local pad = 10
        local leftExtent = 0
        if artShown then
            -- Wrap the square art footprint and its four-unit gap to the bar.
            leftExtent = height + 4
        end
        local drawnHeight = height + pad * 2
        local margin = math.min(18, drawnHeight * 0.5)
        glow:SetTextureSliceMargins(margin, margin, margin, margin)
        entry.cardRim:SetTextureSliceMargins(margin, margin, margin, margin)
        glow:ClearAllPoints()
        glow:SetPoint("TOPLEFT", entry.overlayHost, "TOPLEFT",
            -pad - leftExtent, pad)
        glow:SetPoint("BOTTOMRIGHT", entry.overlayHost, "BOTTOMRIGHT",
            pad, -pad)
    end
    if entry.paintedGlowAlpha ~= alpha then
        entry.glowFrame:SetAlpha(alpha)
        entry.paintedGlowAlpha = alpha
    end
    glow:Show()
    entry.cardRim:Show()
end

local function BuildSecureProxy(name, clicks, secondClick)
    -- Keep the action template's OnClick. ClickTemplate would replace it
    -- with _onclick dispatch; State handles target changes without doing so.
    local proxy = CreateFrame(
        "Button", name, UIParent,
        "SecureActionButtonTemplate,SecureHandlerStateTemplate")
    proxy:Hide()
    assert(type(proxy.RegisterForClicks) == "function", "BlitzFramesTwo Beta: secure click registration is required")
    if secondClick then proxy:RegisterForClicks(clicks, secondClick)
    else proxy:RegisterForClicks(clicks) end
    proxy:SetAttribute("type", "macro")
    proxy:SetAttribute("type1", "macro")
    proxy:SetAttribute("useOnKeyDown", true)
    proxy.secureName = name
    return proxy
end

local function PaintCardLight(entry)
    -- Battleground Targets Forever: no additive hover light on the bar.
    entry.highlight:Hide()
    entry.feedbackShade:SetAlpha(1-entry.cardMotion.brightness)
    entry.feedbackArtShade:SetAlpha(1-entry.cardMotion.brightness)
end

local function ApplyCardFeedback(entry)
    Feedback:Set(entry.cardMotion,entry.hovered,entry.pressed or entry.keyPressed)
    PaintCardLight(entry)
    RefreshCardGlow(entry)
end

function CardHover.Event(entry,hovered)
    entry.hovered=hovered==true
    if not hovered then entry.pressed,entry.keyPressed=nil,nil end
    ApplyCardFeedback(entry)
end

-- A native motion-only region owns the unzoomed card footprint. The secure
-- root still owns clicks and hover command leases, including its spacing.
-- Boundary reads repair stationary-pointer Show/reflow/rebind transitions;
-- no cursor query is retained by the animation driver or a timer.
function CardHover.Refresh(entry)
    local gate = entry.cardHoverGate
    CardHover.Event(entry, gate:IsVisible() and gate:IsMouseOver() == true)
end

function CardHover.Build(entry)
    local gate = CreateFrame("Frame", nil, entry.positionHost)
    gate:Hide()
    gate:SetAllPoints(entry.positionHost)
    gate:SetFrameLevel(entry.statusHost:GetFrameLevel() + 1)
    gate:SetMouseMotionEnabled(true)
    gate:SetPropagateMouseMotion(true)
    entry.cardHoverGate = gate
    gate:SetScript("OnEnter", function() CardHover.Event(entry, true) end)
    gate:SetScript("OnLeave", function() CardHover.Event(entry, false) end)
    gate:SetScript("OnHide", function() CardHover.Event(entry, false) end)
    gate:SetScript("OnShow", function() CardHover.Refresh(entry) end)
    entry.overlayHost:HookScript("OnShow", function() gate:Show() end)
    entry.overlayHost:HookScript("OnHide", function() gate:Hide() end)
    entry.positionHost:HookScript("OnSizeChanged", function()
        CardHover.Refresh(entry)
    end)
    entry.secureRoot:HookScript("OnShow", function()
        CardHover.Refresh(entry)
    end)
    entry.secureRoot:HookScript("OnAttributeChanged", function(_, name)
        if not issecretvalue(name) and name == "targetName" then
            CardHover.Refresh(entry)
        end
    end)
    -- Native mouse-script installation enables clicks. Finish this motion-only
    -- gate after its scripts so the secure body retains clicks and dragging.
    gate:SetMouseClickEnabled(false)
    gate:SetShown(entry.overlayHost:IsShown())
end

-- Preview input uses canonical resting geometry beneath the untransformed
-- position owner. It never inherits card or ping feedback scale.
local function BuildPreviewPing(entry)
    local ping=CreateFrame("Frame",nil,entry.positionHost)
    ping:Hide()
    ping:SetFrameLevel(entry.statusHost:GetFrameLevel()+1)
    ping:SetPoint("LEFT",entry.positionHost,"RIGHT",4,0)
    ping:EnableMouse(true)
    for script,handler in pairs(entry.pingScripts)do ping:SetScript(script,handler)end
    entry.previewPing=ping
end

-- Authored specimens use ordinary input regions. Their hidden roots have no
-- action template, state driver, macro proxy, override binding or live click.
function Authored.Input(entry)
    local gate = entry.cardHoverGate
    gate:SetMouseClickEnabled(true)
    gate:RegisterForDrag("LeftButton")
    gate:SetScript("OnMouseDown", function(_, button)
        if not entry.authoredRow or InCombatLockdown() then return end
        entry.pressed = entry.hovered and true or nil
        ApplyCardFeedback(entry)

        if not IsControlKeyDown() then
            if button == "LeftButton" then
                BlitzBetaCore.TestMode:SelectTarget(entry.authoredRow)
            elseif button == "RightButton" then
                BlitzBetaCore.TestMode:SelectTarget(nil)
            end
        end
    end)
    gate:SetScript("OnMouseUp", function(_,button)
        if button=="LeftButton" then Positioning:Release(entry) end
        entry.pressed = nil
        ApplyCardFeedback(entry)

    end)
    gate:SetScript("OnDragStart", function() Positioning:Start(entry,gate) end)
    gate:SetScript("OnDragStop", function() Positioning:Release(entry) end)
    gate:HookScript("OnHide",function() Positioning:HostHidden(entry.pool,gate) end)
    if not entry.previewPing then BuildPreviewPing(entry)end
end

-- Commands whose text depends on whether the player has a target (restore
-- it afterwards, or clear) carry both texts. The secure pre-click bodies
-- choose with this conditional at the moment of the click or key press; no
-- frame follows target existence in advance.
local function BuildPoolProxies(prefix)
    assert(type(SecureHandlerWrapScript) == "function" and type(SecureHandlerSetFrameRef) == "function",
        "BlitzFramesTwo Beta: secure proxy wrappers and frame references are required")
    local proxies = {
        cycleUp = BuildSecureProxy(prefix .. "CycleUp", "AnyDown"),
        cycleDown = BuildSecureProxy(prefix .. "CycleDown", "AnyDown"),
        macros = {},
    }
    proxies.cycleUp:SetAttribute("direction", -1)
    proxies.cycleDown:SetAttribute("direction", 1)
    for _, proxy in ipairs({proxies.cycleUp, proxies.cycleDown}) do
        proxy:SetAttribute("targetCount", 0)
        proxy:SetAttribute("targetIndex", 1)
    end
    local cycleSnippet = [[
        -- Hover wheel clicks use a separate mouse button from global cycle
        -- keys. Reject a leftover hover binding before it can target anyone.
        if button == "MiddleButton" then
            local owner = self:GetAttribute("direction") == -1
                and self or self:GetFrameRef("peer")
            local hovered = owner:GetAttribute("commandHoverFrame")
            local route = self:GetAttribute("direction") == -1
                and "cycleUpButton" or "cycleDownButton"
            if not hovered or not hovered:GetAttribute("commandHoverActive")
                or owner:GetAttribute("commandHoverOwner") ~= hovered:GetName()
                or hovered:GetFrameRef("cycleUp") ~= owner
                or hovered:GetAttribute(route) ~= self:GetName()
                or not hovered:IsVisible() or not hovered:IsUnderMouse() then
                if hovered then hovered:RunAttribute("_onleave") end
                self:SetAttribute("macrotext", nil)
                return
            end
        end
        local count = self:GetAttribute("targetCount")
        if count == 0 then self:SetAttribute("macrotext", nil) return end
        local index = self:GetAttribute("targetIndex")
        index = index + self:GetAttribute("direction")
        if index < 1 then index = count elseif index > count then index = 1 end
        self:SetAttribute("targetIndex", index)
        local peer = self:GetFrameRef("peer")
        peer:SetAttribute("targetIndex", index)
        self:SetAttribute("macrotext", self:GetAttribute("targetCmd" .. index))
    ]]
    do
        assert(type(SecureHandlerWrapScript) == "function", "BlitzFramesTwo Beta: secure script wrapper is required")
        SecureHandlerWrapScript(
            proxies.cycleUp, "OnClick", proxies.cycleUp, cycleSnippet)
        SecureHandlerWrapScript(
            proxies.cycleDown, "OnClick", proxies.cycleDown, cycleSnippet)
    end
    do
        assert(type(SecureHandlerSetFrameRef) == "function", "BlitzFramesTwo Beta: secure frame references are required")
        SecureHandlerSetFrameRef(
            proxies.cycleUp, "peer", proxies.cycleDown)
        SecureHandlerSetFrameRef(
            proxies.cycleDown, "peer", proxies.cycleUp)
    end
    for index = 1, 9 do
        proxies.macros[index] = BuildSecureProxy(
            prefix .. "Macro" .. tostring(index), "AnyDown", "AnyUp")
        -- The hovered bar's two texts are on the proxy (its _onenter); the
        -- key press takes the one for the target as it stands.
        SecureHandlerWrapScript(proxies.macros[index], "OnClick", proxies.macros[index], [[
            self:SetAttribute("macrotext", self:GetAttribute(
                "macro-" .. SecureCmdOptionParse("[@target,exists] hastarget; notarget")))
        ]])
        do
        assert(type(proxies.macros[index].HookScript) == "function", "BlitzFramesTwo Beta: native command hooks are required")
            proxies.macros[index]:HookScript("OnClick", function(self, _, down)
                local entry = self.pool and self.pool.hoveredEntry
                if down then
                    self.pressedEntry = entry
                    if entry then
                        entry.keyPressed = true
                        ApplyCardFeedback(entry)

                    end
                else
                    entry = self.pressedEntry
                    self.pressedEntry = nil
                    if entry then
                        entry.keyPressed = nil
                        ApplyCardFeedback(entry)

                    end
                end
            end)
        end
    end
    return proxies
end

-- The enemy bar's look, one recipe shared with the nameplate preview's sample
-- plate (Plates/Sample.lua), so the two cannot drift apart: the fill and its
-- rounded mask, the shaded backdrop, the sheen, the class-tinted trough
-- darkening over its last tenth (the cap), and the fill's soft ends.
private.BarArt = {
    FILL = HEALTH_TEXTURE, MASK = BAR_MASK,
    PAPER_FILL = PAPER_FILL, BEVEL_MASK = BEVEL_MASK,
    GLOW = HOVER_GLOW, RIM = HOVER_RIM, BEVEL_GLOW = BEVEL_GLOW, BEVEL_RIM = BEVEL_RIM,
    ABSORB_FILL = ABSORB_FILL, ABSORB_EDGE = ABSORB_EDGE,
    DEATH_TAIL = DEATH_DRAIN_TAIL_COLOUR, DEATH_EDGE = DEATH_DRAIN_EDGE_COLOUR,
    FEATHER = EDGE_FEATHER, FEATHER_LEFT = EDGE_FEATHER_LEFT,
    TROUGH = TROUGH_GRADIENT, CAP_SHARE = 0.10,
}

-- Approved selection: continuous medium rim, Edge 100%, Halo 75%, Gold / White.
-- Keep it separate from the warm hover cue, including secret raid selection.
function private.BarArt.ShapeSelection(halo, rim, shape)
    local stem = shape and ("SelectionBG"..(shape=="bevel" and "Bevel" or "Round"))
        or "SelectionContinuous"
    halo:SetTexture(SHARED..stem.."Halo.tga", "CLAMP", "CLAMP", "LINEAR")
    rim:SetTexture(SHARED..stem.."RimMedium.tga", "CLAMP", "CLAMP", "LINEAR")
    local margin = shape and 18 or 14
    halo:SetTextureSliceMargins(margin, margin, margin, margin)
    rim:SetTextureSliceMargins(margin, margin, margin, margin)
end

function private.BarArt.CreateSelection(parent,level,anchor,shape)
    assert(type(issecretvalue)=="function" and type(CreateFrame)=="function"
        and type(Enum)=="table" and type(Enum.UITextureSliceMode)=="table",
        "BlitzFramesTwo Beta: native selection texture slicing is required")
    local stretched=Enum.UITextureSliceMode.Stretched
    assert(not issecretvalue(stretched) and type(stretched)=="number" and stretched==stretched
        and stretched>=0 and stretched<math.huge and stretched%1==0,
        "BlitzFramesTwo Beta: native stretched texture member is required")
    local frame
    local halo, rim = (function()
    frame = CreateFrame("Frame", nil, parent)
    frame:EnableMouse(false) frame:SetAllPoints(parent)
    frame:SetIgnoreParentAlpha(true) frame:SetFrameLevel(level)
    local halo = frame:CreateTexture(nil, "OVERLAY", nil, 0)
    local rim = frame:CreateTexture(nil, "OVERLAY", nil, 1)
    private.BarArt.ShapeSelection(halo, rim, shape)
    for _, texture in ipairs({halo, rim}) do
        assert(type(texture.SetTextureSliceMode)=="function",
            "BlitzFramesTwo Beta: native selection texture slicing is required")
        texture:SetTextureSliceMode(stretched)
        texture:SetSnapToPixelGrid(false) texture:SetTexelSnappingBias(0)
        texture:SetAllPoints(anchor)
    end
    halo:SetBlendMode("ADD") halo:SetVertexColor(1, .74, .28, .82*.75)
    rim:SetBlendMode("BLEND") rim:SetVertexColor(1, 1, 1, 1)
    frame:SetAlpha(0)
    return halo,rim
    end)()

    return frame,halo,rim
end

function private.BarArt.Backdrop(texture, opaque)
    if opaque then texture:SetColorTexture(1, 1, 1, 1)
    else texture:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\RaidHealthFill.tga") end
    texture:SetGradient("VERTICAL",
        CreateColor(0.03, 0.03, 0.04, 1),
        CreateColor(0.24, 0.24, 0.26, opaque and 1 or 0.88))
end

function private.BarArt.RangeBackdropOpacity(opacity)
    -- Double the public foreground opacity, capped at fully opaque.
    return math.min(1, opacity * 2)
end

function private.BarArt.Sheen(texture)
    texture:SetColorTexture(1, 1, 1, 1)
    texture:SetGradient("VERTICAL",
        CreateColor(0.85, 0.92, 1, 0.06),
        CreateColor(0.85, 0.92, 1, 0))
end

function private.BarArt.CapWidth(width)
    return math.max(2, width * private.BarArt.CAP_SHARE)
end

function private.BarArt.PaperDepth(texture)
    texture:SetColorTexture(1, 1, 1, 1)
    texture:SetGradient("VERTICAL", CreateColor(0, 0, 0, .106), CreateColor(0, 0, 0, .012))
end

function private.BarArt.SurfaceLighting(texture, kind, backdrop)
    texture:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Targets\\Textures\\"
        .. (kind == "bottom" and "BarBottomLighting.tga" or "BarAngledLighting.tga"),
        "CLAMP", "CLAMP", "LINEAR")
    texture:SetBlendMode("BLEND")
    texture:SetVertexColor(1, 1, 1, 1)
    texture:SetAlpha(backdrop and .22 or 1)
    texture:SetSnapToPixelGrid(false) texture:SetTexelSnappingBias(0)
end

function private.BarArt.TroughColour(red, green, blue, dead)
    if dead then
        local shade = (.30 * red + .59 * green + .11 * blue) * .16 * .55
        red, green, blue = shade, shade, shade
    else
        red, green, blue = red * .16, green * .16, blue * .16
    end
    return CreateColor(red, green, blue, .60), CreateColor(red * .7, green * .7, blue * .7, .60)
end

function private.BarArt.AnchorFeathers(right, left, healthTexture, compactWidth)
    -- Compact raid frames use a half-width fade for a clearer health edge.
    -- Enemy/plate callers keep the original profile.
    local scale = compactWidth and math.min(1, compactWidth / 300) * .5 or 1
    right:ClearAllPoints()
    right:SetWidth(48 * scale)
    right:SetPoint("TOPRIGHT", healthTexture, "TOPRIGHT", EDGE_FEATHER_OFFSET * scale, 2 * scale)
    right:SetPoint("BOTTOMRIGHT", healthTexture, "BOTTOMRIGHT", EDGE_FEATHER_OFFSET * scale, -2 * scale)
    left:ClearAllPoints()
    left:SetWidth(48 * scale)
    left:SetPoint("TOPLEFT", healthTexture, "TOPLEFT", -EDGE_FEATHER_OFFSET * scale, 2 * scale)
    left:SetPoint("BOTTOMLEFT", healthTexture, "BOTTOMLEFT", -EDGE_FEATHER_OFFSET * scale, -2 * scale)
end

-- Active material continuations gate every feather anchor individually;
-- constructor/raid helpers above retain their existing fixed geometry policy.
function private.BarArt.AnchorMaterialFeathers(right,left,texture,Call,compactWidth)
    -- BTF: with a width, use the raid frames' short end fade (see AnchorFeathers).
    local scale = type(compactWidth)=="number" and compactWidth>0 and math.min(1, compactWidth / 300) * .5 or 1
    if not Call(right.ClearAllPoints,right)then return false end
    if not Call(right.SetWidth,right,48*scale)then return false end
    if not Call(right.SetPoint,right,"TOPRIGHT",texture,"TOPRIGHT",EDGE_FEATHER_OFFSET*scale,2*scale)then return false end
    if not Call(right.SetPoint,right,"BOTTOMRIGHT",texture,"BOTTOMRIGHT",EDGE_FEATHER_OFFSET*scale,-2*scale)then return false end
    if not Call(left.ClearAllPoints,left)then return false end
    if not Call(left.SetWidth,left,48*scale)then return false end
    if not Call(left.SetPoint,left,"TOPLEFT",texture,"TOPLEFT",-EDGE_FEATHER_OFFSET*scale,2*scale)then return false end
    return Call(left.SetPoint,left,"BOTTOMLEFT",texture,"BOTTOMLEFT",-EDGE_FEATHER_OFFSET*scale,-2*scale)
end

local function AnchorEdgeFeathers(entry, healthTexture)
    private.BarArt.AnchorFeathers(entry.edgeFeather, entry.edgeFeatherLeft, healthTexture)
    -- The absorb starts where the health fill ends.
    entry.absorbHost:ClearAllPoints()
    entry.absorbHost:SetPoint("TOPLEFT", healthTexture, "TOPRIGHT", 0, 0)
    entry.absorbHost:SetPoint("BOTTOMLEFT", healthTexture, "BOTTOMRIGHT", 0, 0)
end

local function BuildEntry(prefix, index, role, roleOrdinal, allocationOnly, authored)
    local base = prefix .. (role == "enemy" and "Enemy" or "Friendly")
        .. tostring(roleOrdinal)
    local rootTemplate, pingTemplate
    if not authored then
        rootTemplate = "SecureActionButtonTemplate,SecureHandlerStateTemplate,SecureHandlerEnterLeaveTemplate,SecureHandlerShowHideTemplate"
        pingTemplate = "SecureActionButtonTemplate,SecureHandlerStateTemplate"
    end
    local entry = {
        authored = authored == true,
        positionOwnerRevision = 0,
        index = index,
        role = role,
        roleOrdinal = roleOrdinal,
        secureName = base .. "Secure",
        secureRoot = CreateFrame(
            "Button", base .. "Secure", UIParent,
            rootTemplate),
        positionHost = CreateFrame("Frame", base .. "Position", UIParent),
        homeHost = CreateFrame("Frame", base .. "Home", UIParent),
    }
    -- Translation/display scale live on an unzoomed owner. The card itself
    -- expands about its centre, exactly like legacy bar.visual; its screen
    -- offsets must never be multiplied by hover/press scale.
    entry.overlayHost = CreateFrame("Frame", base .. "Overlay", entry.positionHost)
    entry.overlayHost:SetPoint("CENTER", entry.positionHost, "CENTER", 0, 0)
    if allocationOnly then
        entry.positionHost:Hide()
        entry.homeHost:Hide()
    end
    entry.secureRoot:Hide()
    entry.pingRoot = CreateFrame(
        "Button", base .. "PingSecure", entry.secureRoot,
        pingTemplate)
    if allocationOnly then entry.pingRoot:Hide() end
    if not authored then
    entry.pingRoot:RegisterForClicks("LeftButtonDown", "RightButtonDown")
    entry.pingRoot:SetAttribute("useOnKeyDown", true)
    entry.secureRoot:RegisterForDrag("LeftButton")
    end
    -- Independent range fades share the whole card's load-in fade and hover zoom.
    entry.backdropHost = CreateFrame("Frame", base .. "BackdropHost", entry.overlayHost)
    entry.backdropHost:SetAllPoints(entry.overlayHost)
    entry.contentHost = CreateFrame("Frame", base .. "Content", entry.overlayHost)
    entry.contentHost:SetAllPoints(entry.overlayHost)
    entry.healthHost = CreateFrame(
        "StatusBar", base .. "Health", entry.contentHost)
    -- Battleground Targets Forever: icons (class/spirit/CC/objective and the
    -- accessory) sit beside the content, so only the bar fades out of range.
    entry.accessoryHost = CreateFrame(
        "Frame", base .. "Accessory", entry.overlayHost)
    entry.healthGhost = CreateFrame(
        "StatusBar", base .. "HealthGhost", entry.contentHost)
    entry.powerHost = CreateFrame(
        "StatusBar", base .. "Power", entry.contentHost)
    entry.textHost = CreateFrame("Frame", base .. "Text", entry.contentHost)
    entry.artHost = CreateFrame("Frame", base .. "Art", entry.overlayHost)
    entry.statusHost = CreateFrame("Frame", base .. "Status", entry.overlayHost)
    -- The absorb's width source (its fill invisible) and the frame its glass
    -- draws in: over the health, under the power strip and text.
    entry.absorbHost = CreateFrame("StatusBar", base .. "Absorb", entry.contentHost)
    entry.absorbHost:SetStatusBarTexture(WHITE_TEXTURE)
    entry.absorbHost:GetStatusBarTexture():SetAlpha(0)
    entry.absorbHost:SetMinMaxValues(0, 1)
    entry.absorbHost:SetValue(0)
    entry.absorbArtHost = CreateFrame("Frame", base .. "AbsorbArt", entry.contentHost)
    entry.absorbArtHost:SetAllPoints(entry.overlayHost)
    local healthLevel = entry.healthHost:GetFrameLevel()
    entry.healthGhost:SetFrameLevel(healthLevel + 1)
    entry.artHost:SetFrameLevel(healthLevel + 2)
    entry.absorbArtHost:SetFrameLevel(healthLevel + 2)
    entry.powerHost:SetFrameLevel(healthLevel + 3)
    entry.textHost:SetFrameLevel(healthLevel + 5)
    entry.statusHost:SetFrameLevel(healthLevel + 6)
    entry.accessoryHost:SetFrameLevel(healthLevel + 6)
    entry.backdrop = entry.backdropHost:CreateTexture(
        base .. "Backdrop", "BACKGROUND")
    private.BarArt.Backdrop(entry.backdrop, true)
    TargetsLook.TrackBackdrop(entry.backdrop, entry)
    entry.sheen = entry.backdropHost:CreateTexture(
        base .. "Sheen", "BACKGROUND", nil, 1)
    private.BarArt.Sheen(entry.sheen)
    -- Allocate empty native resources without profile lookup, image loading
    -- or provider interest. Actual presentation activates the explicit recipe.
    entry.materialOwner=Materials:NewOwner(function()
        local pool=entry.pool
        if not(entry.materialWanted==true and entry.materialExposed==true
            and pool~=nil and not pool.retired
            and not(pool.previewCanvas and pool.previewCanvas._blitzPreviewSuspended))then return false end
        local assignment=entry.materialAssignment
        if assignment==nil then return false end
        if pool.authored then
            if entry.authoredLease~=assignment then return false end
            local surface=assignment.surface
            return surface.active==true and surface.pool==pool
                and(not surface.canvas or not surface.canvas._blitzPreviewSuspended and surface.canvas:IsVisible())
        end
        -- Release and sessionBusy revoke this authoritative association before
        -- fallible text/position cleanup. No source event can repaint a released
        -- occupant even if that earlier cleanup prevents Clear/Hide from running.
        return private.Bars:EntityFor(entry)==assignment
    end)
    entry.healthTexture=Materials:Initialize(entry.materialOwner,entry.healthHost)
    entry.healthGhostTexture=Materials:Initialize(entry.materialOwner,entry.healthGhost)
    entry.powerTexture=Materials:Initialize(entry.materialOwner,entry.powerHost)
    -- Construction is not a native observation. The effects owner supplies
    -- observed fills or the full, still-unknown enemy-health placeholder.
    entry.healthKnown, entry.powerKnown = false, false
    entry.healthHost:Hide()
    entry.powerHost:Hide()
    entry.healthBackground = entry.backdropHost:CreateTexture(
        base .. "HealthBackground", "BACKGROUND", nil, 2)
    entry.healthBackground:SetColorTexture(0.1, 0.1, 0.1, 0.3)
    entry.healthBackground:SetAllPoints(entry.healthHost)
    entry.healthBackgroundCap = entry.backdropHost:CreateTexture(
        base .. "HealthBackgroundCap", "BACKGROUND", nil, 3)
    entry.healthBackgroundCap:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga")
    entry.powerBackground = entry.powerHost:CreateTexture(
        base .. "PowerBackground", "BACKGROUND")
    entry.powerBackground:SetColorTexture(0, 0, 0, 0.5)
    entry.powerBackground:SetAllPoints(entry.powerHost)
    entry.powerHost:Hide()
    entry.healthGhost:Hide()
    entry.artTexture = entry.artHost:CreateTexture(base .. "ArtTexture", "ARTWORK")
    entry.artTexture:SetAllPoints(entry.artHost)
    entry.artFrame = entry.artHost:CreateTexture(base .. "ArtFrame", "ARTWORK", nil, 2)
    entry.artFrame:SetTexture(ICON_FRAME)
    entry.artFrame:SetAllPoints(entry.artHost)
    entry.deadTexture = entry.statusHost:CreateTexture(base .. "Dead", "ARTWORK", nil, 1)
    entry.deadTexture:SetTexture(DEAD_TEXTURE)
    entry.deadFrame = entry.statusHost:CreateTexture(base .. "DeadFrame", "ARTWORK", nil, 2)
    entry.deadFrame:SetTexture(ICON_FRAME)
    entry.deadFrame:SetAllPoints(entry.deadTexture)
    entry.deadFrame:Hide()
    entry.deadGlow = entry.statusHost:CreateTexture(
        base .. "DeadGlow", "ARTWORK")
    entry.deadGlow:SetTexture(OBJECTIVE_GLOW)
    entry.deadGlow:SetTexCoord(0, 1, 0, 1)
    entry.deadGlow:SetVertexColor(1, 1, 1, 0.65)
    entry.deadGlow:SetBlendMode("ADD")
    do
        -- The objective glow's pulse (the death marker shares its look).
        local group = entry.deadGlow:CreateAnimationGroup()
        group:SetLooping("BOUNCE")
        local pulse = group:CreateAnimation("Alpha")
        pulse:SetFromAlpha(0.45)
        pulse:SetToAlpha(0.28)
        pulse:SetDuration(1.2)
        pulse:SetSmoothing("IN_OUT")
        entry.deadGlowAnimation = group
    end
    -- Keep the in-bar light above health/artwork and shields, beneath labels.
    -- The shared soft strip follows resizing and hover zoom.
    entry.highlight = CreateFrame("Frame", base .. "Highlight", entry.overlayHost)
    entry.highlight:SetAllPoints(entry.overlayHost)
    entry.highlight:SetFrameLevel(healthLevel + 3)
    entry.highlight:SetAlpha(Feedback.hoverHighlight*Feedback.glowRest)
    -- Hover/target borders keep their normal brightness as the card dims.
    entry.highlight:SetIgnoreParentAlpha(true)
    entry.highlightMask = entry.highlight:CreateMaskTexture()
    entry.highlightMask:SetTexture(BAR_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    entry.highlightMask:SetAllPoints(entry.overlayHost)
    entry.highlightMask:SetSnapToPixelGrid(false)
    entry.highlightMask:SetTexelSnappingBias(0)
    local light = entry.highlight:CreateTexture(nil, "ARTWORK")
    light:SetTexture(HOVER_CENTRE_TEXTURE, "CLAMP", "CLAMP", "LINEAR")
    light:SetAllPoints(entry.highlight) light:SetBlendMode("ADD")
    light:SetVertexColor(1, .90, .70, 1)
    light:AddMaskTexture(entry.highlightMask)
    light:SetSnapToPixelGrid(false) light:SetTexelSnappingBias(0)
    entry.highlightLight = light
    entry.glowFrame = CreateFrame("Frame", base .. "GlowFrame", entry.overlayHost)
    entry.glowFrame:SetIgnoreParentAlpha(true)
    entry.glowFrame:SetAllPoints(entry.overlayHost)
    entry.glowFrame:SetFrameLevel(entry.statusHost:GetFrameLevel() + 5)
    -- Halo brightness is independent of the fine hover rim.
    entry.approachHaloHost = CreateFrame("Frame", base .. "ApproachHaloFrame", entry.overlayHost)
    entry.approachHaloHost:SetIgnoreParentAlpha(true)
    entry.approachHaloHost:SetAllPoints(entry.overlayHost)
    entry.approachHaloHost:SetFrameLevel(entry.glowFrame:GetFrameLevel()-1)
    entry.approachHaloHost:SetAlpha(0)
    entry.cardGlow = entry.approachHaloHost:CreateTexture(
        base .. "CardGlow", "OVERLAY")
    entry.cardGlow:SetTexture(HOVER_GLOW)
    entry.cardGlow:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    entry.cardGlow:SetBlendMode("ADD")
    entry.cardGlow:SetVertexColor(0.90, 0.88, 0.72, 0.60)
    -- A fine rim over the soft halo, sharing its layout, range-independent
    -- alpha and immediate hover/selection feedback.
    entry.cardRim = entry.glowFrame:CreateTexture(
        base .. "CardRim", "OVERLAY", nil, 1)
    entry.cardRim:SetTexture(HOVER_RIM, "CLAMP", "CLAMP", "LINEAR")
    entry.cardRim:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    entry.cardRim:SetAllPoints(entry.cardGlow)
    entry.cardRim:SetBlendMode("ADD")
    entry.cardRim:SetVertexColor(0.96, 0.90, 0.74, 0.28)
    entry.cardRim:SetSnapToPixelGrid(false)
    entry.cardRim:SetTexelSnappingBias(0)
    entry.selectionFrame = CreateFrame("Frame", nil, entry.overlayHost)
    entry.selectionFrame:EnableMouse(false)
    entry.selectionFrame:SetAllPoints(entry.overlayHost)
    entry.selectionFrame:SetIgnoreParentAlpha(true)
    entry.selectionFrame:SetFrameLevel(entry.glowFrame:GetFrameLevel()+1)
    entry.selectionFrame:SetAlpha(0)
    entry.feedbackShade,entry.feedbackShadeMask=Feedback:CreateShade(
        entry.contentHost,entry.overlayHost,BAR_MASK,entry.statusHost:GetFrameLevel()+1)
    entry.feedbackArtShade,entry.feedbackArtShadeMask=Feedback:CreateShade(
        entry.artHost,entry.artHost,ICON_MASK,entry.statusHost:GetFrameLevel()+1)
    entry.cardMotion=Feedback:New(entry.overlayHost,Feedback.COMBAT,function()
        PaintCardLight(entry)
        RefreshCardGlow(entry)
    end)
    entry.pingVisual=CreateFrame("Frame",nil,entry.statusHost)
    entry.pingVisual:EnableMouse(false)
    entry.pingGlow = entry.pingVisual:CreateTexture(
        base .. "PingGlow", "ARTWORK")
    entry.pingGlow:SetTexture(HOVER_GLOW,"CLAMP","CLAMP","LINEAR")
    entry.pingGlow:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    entry.pingGlow:SetVertexColor(.90,.88,.72,1)
    entry.pingGlow:SetBlendMode("ADD")
    entry.pingGlow:SetSnapToPixelGrid(false)
    entry.pingGlow:SetTexelSnappingBias(0)
    entry.pingGlow:SetAlpha(Feedback.hoverGlow*Feedback.glowRest*.60)
    entry.pingRim=entry.pingVisual:CreateTexture(base.."PingRim","OVERLAY",nil,2)
    entry.pingRim:SetTexture(HOVER_RIM,"CLAMP","CLAMP","LINEAR")
    entry.pingRim:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    entry.pingRim:SetAllPoints(entry.pingGlow)
    entry.pingRim:SetBlendMode("ADD")
    entry.pingRim:SetVertexColor(.96,.90,.74,1)
    entry.pingRim:SetSnapToPixelGrid(false)
    entry.pingRim:SetTexelSnappingBias(0)
    entry.pingRim:SetAlpha(Feedback.hoverHighlight*Feedback.glowRest*.28)
    entry.pingIcon = entry.pingVisual:CreateTexture(
        base .. "Ping", "OVERLAY")
    entry.pingHighlight = entry.pingVisual:CreateTexture(
        base .. "PingHighlight", "OVERLAY", nil, 1)
    entry.pingHighlight:SetTexture(HOVER_CENTRE_TEXTURE,"CLAMP","CLAMP","LINEAR")
    entry.pingHighlight:SetBlendMode("ADD")
    entry.pingHighlight:SetSnapToPixelGrid(false)
    entry.pingHighlight:SetTexelSnappingBias(0)
    local pingHighlightMask=entry.pingVisual:CreateMaskTexture()
    pingHighlightMask:SetTexture(ICON_MASK,"CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
    pingHighlightMask:SetAllPoints(entry.pingHighlight)
    pingHighlightMask:SetSnapToPixelGrid(false)
    pingHighlightMask:SetTexelSnappingBias(0)
    entry.pingHighlight:AddMaskTexture(pingHighlightMask)
    entry.pingHighlight:SetAlpha(0)
    entry.pingMotion=Feedback:New(entry.pingVisual,Feedback.COMBAT,function()PaintPingFeedback(entry)end)
    entry.nameText = entry.textHost:CreateFontString(
        base .. "Name", "OVERLAY", "GameFontNormal")
    entry.objectiveTexture = entry.statusHost:CreateTexture(
        base .. "ObjectiveTexture", "ARTWORK", nil, 1)
    entry.objectiveFrame = entry.statusHost:CreateTexture(
        base .. "ObjectiveFrame", "ARTWORK", nil, 2)
    entry.objectiveFrame:SetTexture(ICON_FRAME)
    entry.objectiveFrame:SetAllPoints(entry.objectiveTexture)
    entry.objectiveFrame:Hide()
    entry.objectiveGlow = entry.statusHost:CreateTexture(
        base .. "ObjectiveGlow", "ARTWORK")
    entry.objectiveGlow:SetTexture(OBJECTIVE_GLOW)
    entry.objectiveGlow:SetTexCoord(0, 1, 0, 1)
    entry.objectiveGlow:SetVertexColor(1, 0.88, 0.38, 1)
    entry.objectiveGlow:SetBlendMode("ADD")
    do
        local group = entry.objectiveGlow:CreateAnimationGroup()
        group:SetLooping("BOUNCE")
        local pulse = group:CreateAnimation("Alpha")
        pulse:SetFromAlpha(0.45)
        pulse:SetToAlpha(0.28)
        pulse:SetDuration(1.2)
        pulse:SetSmoothing("IN_OUT")
        entry.objectiveGlowAnimation = group
    end
    entry.objectiveStackBack = entry.statusHost:CreateTexture(
        base .. "ObjectiveStackBack", "OVERLAY")
    entry.objectiveStackBack:SetTexture(TIMER_BACK)
    entry.objectiveStackBack:SetVertexColor(0, 0, 0, 1)
    entry.objectiveStackText = entry.statusHost:CreateFontString(
        base .. "ObjectiveStack", "OVERLAY", "GameFontNormal")
    entry.objectiveStackText:SetPoint(
        "CENTER", entry.objectiveTexture, "CENTER", 0, 0)
    entry.objectiveStackText:SetJustifyH("CENTER")
    entry.objectiveStackText:SetTextColor(1, 1, 1, 1)
    entry.objectiveStackText:SetShadowColor(0, 0, 0, 1)
    entry.objectiveStackText:SetShadowOffset(1, -1)
    entry.objectiveStackBack:SetPoint(
        "CENTER", entry.objectiveStackText, "CENTER", 0, 0)
    entry.objectiveStackBack:Hide()
    entry.deadTimerBack = entry.statusHost:CreateTexture(
        base .. "DeadTimerBack", "OVERLAY")
    entry.deadTimerBack:SetTexture(TIMER_BACK)
    entry.deadTimerBack:SetVertexColor(0, 0, 0, 1)
    entry.deadTimerText = entry.statusHost:CreateFontString(
        base .. "DeadTimer", "OVERLAY", "GameFontNormal")
    entry.deadTimerText:SetJustifyH("CENTER")
    entry.deadTimerText:SetTextColor(1, 1, 1, 1)
    entry.deadTimerText:SetShadowColor(0, 0, 0, 1)
    entry.deadTimerText:SetShadowOffset(1, -1)
    entry.respawnClock = core.Clock:NewCountdown(entry.deadTimerText, entry.overlayHost)
    entry.teamDiamonds = {}
    for teamIndex = 1, 9 do
        local diamond = entry.statusHost:CreateTexture(
            base .. "Team" .. tostring(teamIndex), "OVERLAY")
        diamond:SetTexture(TEAM_DIAMOND, "CLAMP", "CLAMP", "TRILINEAR")
        diamond:SetSnapToPixelGrid(false) diamond:SetTexelSnappingBias(0)
        diamond:Hide()
        entry.teamDiamonds[teamIndex] = diamond
    end
    entry.teamOverflow = entry.statusHost:CreateFontString(
        base .. "TeamOverflow", "OVERLAY", "GameFontNormal")
    entry.teamOverflow:SetJustifyH("RIGHT")
    entry.teamOverflow:SetTextColor(1, 1, 1, 0.9)
    entry.teamOverflow:SetShadowColor(0, 0, 0, 1)
    entry.teamOverflow:SetShadowOffset(1, -1)
    do
        entry.absorbShape = entry.absorbArtHost:CreateMaskTexture()
        entry.absorbShape:SetTexture(BAR_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        entry.absorbShape:SetAllPoints(entry.overlayHost)
        -- With no absorb the line is at alpha 0 (the absorb effect sets it
        -- from the amount): a zero fill is hidden, not shrunk, so the line's
        -- anchor alone cannot say there is no shield. The texture carries
        -- the alpha, not its frame: on a reused preview bar the client lost
        -- the frame's SetAlpha(1) (probed in game 2026-09-25).
        entry.absorbReveal = entry.absorbArtHost:CreateMaskTexture()
        entry.absorbReveal:SetTexture(WHITE_TEXTURE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        entry.absorbReveal:SetAllPoints(entry.absorbHost:GetStatusBarTexture())
        -- The fill's alpha follows the line's (the absorb effect writes both).
        entry.absorbFill = entry.absorbArtHost:CreateTexture(base .. "AbsorbFill", "ARTWORK", nil, -1)
        entry.absorbFill:SetAlpha(0)
        entry.absorbFill:SetTexture(ABSORB_FILL)
        entry.absorbFill:SetPoint("LEFT", entry.overlayHost, "LEFT", 0, 0)
        entry.absorbFill:AddMaskTexture(entry.absorbReveal)
        entry.absorbFill:AddMaskTexture(entry.absorbShape)
        entry.absorbEdge = entry.absorbArtHost:CreateTexture(base .. "AbsorbEdge", "ARTWORK")
        entry.absorbEdge:SetAlpha(0)
        entry.absorbEdge:SetTexture(ABSORB_EDGE)
        entry.absorbEdge:SetBlendMode("ADD")
        entry.absorbEdge:SetPoint("CENTER", entry.absorbHost:GetStatusBarTexture(), "RIGHT", 0, 0)
        entry.absorbEdge:AddMaskTexture(entry.absorbShape)
        entry.healthMask = entry.healthHost:CreateMaskTexture()
        entry.healthMask:SetTexture(BAR_MASK, "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE")
        entry.healthMask:SetAllPoints(entry.healthHost)
        if entry.healthTexture then
            entry.healthTexture:AddMaskTexture(entry.healthMask)
        end
        entry.healthGhostMask = entry.healthGhost:CreateMaskTexture()
        entry.healthGhostMask:SetTexture(BAR_MASK, "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE")
        entry.healthGhostMask:SetAllPoints(entry.overlayHost)
        entry.healthGhostTexture:AddMaskTexture(entry.healthGhostMask)
        entry.visualMask = entry.overlayHost:CreateMaskTexture()
        entry.visualMask:SetTexture(BAR_MASK, "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE")
        entry.visualMask:SetAllPoints(entry.overlayHost)
        entry.backdrop:AddMaskTexture(entry.visualMask)
        entry.sheen:AddMaskTexture(entry.visualMask)
        -- The in-bar hover light owns its shape mask; the perimeter stays separate.
        entry.healthBackground:AddMaskTexture(entry.visualMask)
        entry.healthBackgroundCap:AddMaskTexture(entry.visualMask)
        entry.edgeFeather = entry.healthHost:CreateMaskTexture()
        entry.edgeFeather:SetTexture(EDGE_FEATHER, "CLAMPTOWHITE",
            "CLAMPTOWHITE")
        entry.edgeFeatherLeft = entry.healthHost:CreateMaskTexture()
        entry.edgeFeatherLeft:SetTexture(EDGE_FEATHER_LEFT, "CLAMPTOWHITE",
            "CLAMPTOWHITE")
        AnchorEdgeFeathers(entry, entry.healthTexture)
        -- Transparent outer guard keeps the CLAMPTOWHITE boundary outside
        -- the fill during fractional hover zoom. Fade still spans 24 units.
        -- Fill and mask also share unsnapped coordinates. A55/A60.
        entry.edgeFeather:SetSnapToPixelGrid(false)
        entry.edgeFeather:SetTexelSnappingBias(0)
        entry.edgeFeatherLeft:SetSnapToPixelGrid(false)
        entry.edgeFeatherLeft:SetTexelSnappingBias(0)
        if entry.healthTexture then
            entry.healthTexture:AddMaskTexture(entry.edgeFeather)
            entry.healthTexture:AddMaskTexture(entry.edgeFeatherLeft)
            entry.healthTexture:SetSnapToPixelGrid(false)
            entry.healthTexture:SetTexelSnappingBias(0)
        end
    end
    do
        entry.artMask = entry.artHost:CreateMaskTexture()
        entry.artMask:SetTexture(ICON_MASK, "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE")
        entry.artMask:SetAllPoints(entry.artHost)
        entry.artTexture:AddMaskTexture(entry.artMask)
    end
    do
        entry.objectiveMask = entry.statusHost:CreateMaskTexture()
        entry.objectiveMask:SetTexture(ICON_MASK, "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE")
        entry.objectiveMask:SetAllPoints(entry.objectiveTexture)
        entry.deadMask = entry.statusHost:CreateMaskTexture()
        entry.deadMask:SetTexture(ICON_MASK, "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE")
        entry.deadMask:SetAllPoints(entry.deadTexture)
        -- Both art families wear the skin.
        entry.objectiveTexture:AddMaskTexture(entry.objectiveMask)
        entry.deadTexture:AddMaskTexture(entry.deadMask)
    end
    do
        entry.powerMask = entry.powerHost:CreateMaskTexture()
        entry.powerMask:SetTexture(POWER_MASK, "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE")
        entry.powerMask:SetAllPoints(entry.powerHost)
        entry.powerEdgeFeather = entry.powerHost:CreateMaskTexture()
        entry.powerEdgeFeather:SetTexture(EDGE_FEATHER, "CLAMPTOWHITE", "CLAMPTOWHITE")
        entry.powerEdgeFeatherLeft = entry.powerHost:CreateMaskTexture()
        entry.powerEdgeFeatherLeft:SetTexture(EDGE_FEATHER_LEFT, "CLAMPTOWHITE", "CLAMPTOWHITE")
        for _, mask in ipairs({ entry.powerEdgeFeather, entry.powerEdgeFeatherLeft }) do
            mask:SetSnapToPixelGrid(false)
            mask:SetTexelSnappingBias(0)
        end
        local powerTexture = entry.powerHost:GetStatusBarTexture()
        entry.powerTexture = powerTexture
        if powerTexture then
            -- Anchor to the native fill so secret amounts need no Lua reads.
            private.BarArt.AnchorFeathers(entry.powerEdgeFeather, entry.powerEdgeFeatherLeft, powerTexture)
            powerTexture:AddMaskTexture(entry.powerMask)
            powerTexture:AddMaskTexture(entry.powerEdgeFeather)
            powerTexture:AddMaskTexture(entry.powerEdgeFeatherLeft)
            powerTexture:SetSnapToPixelGrid(false)
            powerTexture:SetTexelSnappingBias(0)
        end
        entry.powerBackground:AddMaskTexture(entry.powerMask)
    end
    entry.overlayHost:Hide()
    entry.nameText:SetPoint("CENTER", entry.textHost, "CENTER", 0, 0)
    entry.nameText:SetJustifyH("CENTER")
    entry.nameText:SetShadowColor(0, 0, 0, 0.45)
    entry.nameText:SetShadowOffset(1, -1)
    entry.deadTexture:Hide()
    entry.deadGlow:Hide()
    entry.highlight:Hide()
    entry.cardGlow:Hide()
    entry.cardRim:Hide()
    entry.pingGlow:Hide()
    entry.pingRim:Hide()
    entry.pingIcon:Hide()
    entry.pingHighlight:Hide()
    entry.objectiveTexture:Hide()
    entry.objectiveGlow:Hide()
    private.NativeLightShow(entry, "objective", nil, nil, false)
    if entry.objectiveGlowAnimation
       and entry.objectiveGlowAnimation:IsPlaying() then
        entry.objectiveGlowAnimation:Stop()
    end
    entry.objectiveStackText:Hide()
    entry.deadTimerBack:Hide()
    entry.deadTimerText:Hide()
    entry.teamOverflow:Hide()
    if not authored then
    assert(type(entry.secureRoot.RegisterForClicks) == "function", "BlitzFramesTwo Beta: secure click registration is required")
    entry.secureRoot:RegisterForClicks("LeftButtonDown", "RightButtonDown")
    -- These buttons accept down clicks regardless of the global cast setting.
    entry.secureRoot:SetAttribute("useOnKeyDown", true)
    entry.secureRoot:SetAttribute("_onenter", [[
        self:RunAttribute("_onleave")
        local owner = self:GetFrameRef("cycleUp")
        local previous = owner:GetAttribute("commandHoverFrame")
        if previous then previous:RunAttribute("_onleave") end
        local up = self:GetAttribute("cycleUpButton")
        local down = self:GetAttribute("cycleDownButton")
        local ping = self:GetAttribute("pingKey")
        -- One bit per macro slot that carries a key (the command install
        -- sets it): only those slots are touched.
        local mask = self:GetAttribute("macroMask") or 0
        owner:SetAttribute("commandHoverOwner", self:GetName())
        owner:SetAttribute("commandHoverFrame", self)
        -- 2: this hover sets bindings, which its leave must clear.
        self:SetAttribute("commandHoverActive", (up or down or ping or mask > 0) and 2 or 1)
        if up then
            self:SetBindingClick(true, "MOUSEWHEELUP", up, "MiddleButton")
        end
        if down then
            self:SetBindingClick(true, "MOUSEWHEELDOWN", down, "MiddleButton")
        end
        if ping then
            self:SetBindingClick(true, ping, self:GetName(), "RightButton")
        end
        if mask > 0 then
            -- The shared owner records which proxies this bar fills, so
            -- the leave empties exactly those.
            owner:SetAttribute("commandHoverMask", mask)
            -- Native mirrors first; explicit user macros keep precedence. A60.
            for ordinal = 1, 9 do
                local index = ordinal <= 5 and ordinal + 4 or ordinal - 5
                if mask % 2 ^ index >= 2 ^ (index - 1) then
                    local key = self:GetAttribute("macroKey" .. index)
                    local alternate = self:GetAttribute("macroAltKey" .. index)
                    local proxy = self:GetFrameRef("macro" .. index)
                    local proxyName = self:GetAttribute("macroProxyName" .. index)
                    -- Both texts; the proxy's own pre-click body picks one.
                    proxy:SetAttribute("macro-hastarget",
                        self:GetAttribute("macro" .. index .. "-hastarget"))
                    proxy:SetAttribute("macro-notarget",
                        self:GetAttribute("macro" .. index .. "-notarget"))
                    if key then self:SetBindingClick(true, key, proxyName, "LeftButton") end
                    if alternate then self:SetBindingClick(true, alternate, proxyName, "LeftButton") end
                end
            end
        end
    ]])
    entry.secureRoot:SetAttribute("_onleave", [[
        local active = self:GetAttribute("commandHoverActive")
        if active then
            -- Only a hover that set bindings has any to clear.
            if active == 2 then self:ClearBindings() end
            self:SetAttribute("commandHoverActive", nil)
        end
        local owner = self:GetFrameRef("cycleUp")
        if owner:GetAttribute("commandHoverOwner") ~= self:GetName() then return end
        owner:SetAttribute("commandHoverOwner", nil)
        owner:SetAttribute("commandHoverFrame", nil)
        -- Exactly the proxies the enter filled.
        local mask = owner:GetAttribute("commandHoverMask")
        if mask then
            for index = 1, 9 do
                if mask % 2 ^ index >= 2 ^ (index - 1) then
                    local proxy = self:GetFrameRef("macro" .. index)
                    proxy:SetAttribute("macro-hastarget", nil)
                    proxy:SetAttribute("macro-notarget", nil)
                    proxy:SetAttribute("macrotext", nil)
                end
            end
            owner:SetAttribute("commandHoverMask", nil)
        end
    ]])
    -- A hide can report OnLeave with motion=false, which the native enter/
    -- leave template skips. Release hover commands in the secure hide path.
    entry.secureRoot:SetAttribute("_onhide", [[self:RunAttribute("_onleave")]])
    else
        entry.secureRoot:EnableMouse(false)
        entry.pingRoot:EnableMouse(false)
    end
    do
        assert(type(entry.secureRoot.HookScript) == "function", "BlitzFramesTwo Beta: native command hooks are required")
        entry.secureRoot:HookScript("OnEnter", function()
            entry.pool.hoveredEntry = entry
            entry.rootHovered = true
        end)
        entry.secureRoot:HookScript("OnLeave", function()
            private.ClearTargetsCommandHover(entry)
            if entry.pool.hoveredEntry == entry then
                entry.pool.hoveredEntry = nil
            end
            entry.rootHovered = nil
            entry.pressed = nil
            entry.keyPressed = nil
            ApplyCardFeedback(entry)
            RefreshCardGlow(entry)

        end)
        entry.secureRoot:HookScript("OnHide", function()
            entry.rootHovered=nil
            if entry.pool.hoveredEntry == entry then
                entry.pool.hoveredEntry = nil
            end
            entry.hovered = nil
            entry.rootHovered = nil
            entry.pressed = nil
            entry.keyPressed = nil


            Feedback:Reset(entry.cardMotion)

            PaintCardLight(entry)
            ResetPingFeedback(entry)
            ApplyCardFeedback(entry)

            entry.highlight:Hide()
            RefreshCardGlow(entry)
        end)
        entry.secureRoot:HookScript("OnMouseDown", function(_,button)
            entry.pressed = entry.hovered and true or nil
            ApplyCardFeedback(entry)

        end)
        entry.secureRoot:HookScript("OnHide", function(self) Positioning:HostHidden(entry.pool,self) end)
        entry.secureRoot:HookScript("OnMouseUp", function(_,button)
            if button=="LeftButton" then Positioning:Release(entry) end
            entry.pressed = nil
            ApplyCardFeedback(entry)

        end)
        entry.secureRoot:HookScript("OnDragStart", function()
            Positioning:Start(entry,entry.secureRoot)
        end)
        entry.secureRoot:HookScript("OnDragStop", function()
            Positioning:Release(entry)
        end)
    end
    -- Store our own callbacks for the visual-only preview hit region; do not
    -- rely on native GetScript returning appended hooks. Reference: A60.
    entry.pingScripts = {
        OnEnter = function()
            entry.pool.pingPointerEntry=entry
            entry.pingHovered=true
            ApplyPingFeedback(entry)
        end,
        OnLeave = function()
            if entry.pool.pingPointerEntry==entry then entry.pool.pingPointerEntry=nil end
            entry.pingHovered,entry.pingPressed=nil,nil
            ApplyPingFeedback(entry)
        end,
        OnMouseDown = function()
            entry.pingPressed=entry.pingHovered==true
            ApplyPingFeedback(entry)
        end,
        OnMouseUp = function()
            entry.pingPressed=nil
            ApplyPingFeedback(entry)
        end,
        OnHide = function()
            if entry.pool.pingPointerEntry==entry then entry.pool.pingPointerEntry=nil end
            ResetPingFeedback(entry)
        end,
    }
    do
        assert(type(entry.pingRoot.HookScript) == "function", "BlitzFramesTwo Beta: native command hooks are required")
        for script, handler in pairs(entry.pingScripts) do entry.pingRoot:HookScript(script, handler) end
    end
    entry.overlayHost:HookScript("OnHide",function()
        local operation=entry.materialRequestOperation
        entry.materialExposed=false
        Materials:Revoke(entry.materialOwner)
        local visible = (function()
            local shown=entry.overlayHost:IsVisible()
            assert(not issecretvalue(shown)and type(shown)=="boolean",
                "BlitzFramesTwo Beta: public material visibility is required")
            return shown
        end)()

        if entry.materialRequestOperation~=operation then return end
        if visible then
            entry.materialExposed=true
            ActivateEntryMaterials(entry)
        else Materials:Retire(entry.materialOwner)end
    end)
    entry.overlayHost:HookScript("OnShow",function()
        if not entry.materialWanted or entry.materialExposed then return end
        local pool=entry.pool
        if not pool or pool.retired or pool.previewCanvas and pool.previewCanvas._blitzPreviewSuspended then return end
        entry.materialRequestOperation={}
        Materials:Revoke(entry.materialOwner)
        entry.materialExposed=true
        ActivateEntryMaterials(entry)
    end)
    private.PlanTargetsMaterials(entry,"default")
    CardHover.Build(entry)
    return entry
end

local function BindPoolSlots(pool, handle, domainID)
    local operation={};pool.bindingTextOperation=operation
    RevokePoolText(pool)
    FinishPresentationRetirement(private.TargetsText.RetirePool,private.TargetsText,pool)
    if pool.bindingTextOperation~=operation then return end
    Positioning:RetirePool(pool)
    for _, index in ipairs(pool.entryIndices) do
        local entry = pool.entries[index]
        entry.slotRecord = entry.slotRecord or {
            index = index, role = entry.role, roleOrdinal = entry.roleOrdinal,
            hosts = { overlay = entry.overlayHost, accessory = entry.accessoryHost, art = entry.artHost,
                health = entry.healthHost, healthGhost = entry.healthGhost,
                power = entry.powerHost },
        }
        entry.surfaceSlotID = entry.slotRecord
        poolBySlot[entry.surfaceSlotID] = entry
    end
    poolByDomain[domainID] = pool
end

local function BuildPool(
    prefix, handle, domainID, view, geometryGeneration, previewCanvas, worldTest, allocationOnly, authored)
    assert(not InCombatLockdown(), "BlitzBetaTargetsBeta: protected pool construction during combat")
    local pool = {
        entries = {}, providerHandle = handle, domainID = domainID,
        entryIndices = {},
        previewCanvas = previewCanvas,
        allocationOnly = allocationOnly,
        authored = authored == true,
    }
    if not authored then
        pool.proxies = BuildPoolProxies(prefix)
        for index = 1, 9 do pool.proxies.macros[index].pool = pool end
        pool.proxies.cycleUp.pool, pool.proxies.cycleDown.pool = pool, pool
    end
    -- Embedded specimens stay eight rows even when the shared scene has
    -- forty players; the epic column miniature is separate from these bars.
    local roleCapacity = previewCanvas and PREVIEW_ROLE_CAPACITY or ROLE_CAPACITY
    for roleOrdinal = 1, roleCapacity do
        pool.entries[roleOrdinal] = BuildEntry(
            prefix, roleOrdinal, "enemy", roleOrdinal, allocationOnly, authored)
        pool.entries[ROLE_CAPACITY + roleOrdinal] = BuildEntry(
            prefix, ROLE_CAPACITY + roleOrdinal, "friendly", roleOrdinal, allocationOnly, authored)
        pool.entryIndices[#pool.entryIndices + 1] = roleOrdinal
        pool.entryIndices[#pool.entryIndices + 1] = ROLE_CAPACITY + roleOrdinal
    end
    pool.enemyHeading, pool.enemyHeadingText =
        BuildHeading(prefix, "Enemy", allocationOnly)
    pool.friendlyHeading, pool.friendlyHeadingText =
        BuildHeading(prefix, "Friendly", allocationOnly)
    if worldTest or not previewCanvas then
        pool.enemyMoveNote = BlitzBetaCore.UI:TestMoveNote(UIParent, pool.enemyHeading._text)
        pool.friendlyMoveNote = BlitzBetaCore.UI:TestMoveNote(UIParent, pool.friendlyHeading._text)
        pool.moveNotesWanted = worldTest == true
        pool.moveNoteEnemies, pool.moveNoteFriendlies = 0, 0
    end
    pool.enemyShade = BuildRoleShade(prefix, "Enemy")
    pool.friendlyShade = BuildRoleShade(prefix, "Friendly")
    pool.enemyWaiting = BuildWaiting(prefix, "Enemy", pool)
    pool.friendlyWaiting = BuildWaiting(prefix, "Friendly", pool)
    do
        -- World tests sit above the DIALOG settings shell. Embedded/live pools
        -- start at MEDIUM; their applied elevation is owned by this pool, so
        -- mounting a normal session does not rewrite protected strata.
        local strata = worldTest and "FULLSCREEN" or "MEDIUM"
        for _, frame in ipairs({ pool.enemyHeading, pool.friendlyHeading,
            pool.enemyShade, pool.friendlyShade, pool.enemyWaiting, pool.friendlyWaiting,
            pool.enemyMoveNote, pool.friendlyMoveNote }) do
            frame:SetFrameStrata(strata)
        end
        for _, index in ipairs(pool.entryIndices) do
            local entry = pool.entries[index]
            entry.positionHost:SetFrameStrata(strata)
            entry.secureRoot:SetFrameStrata(strata)
        end
        pool.appliedElevated = worldTest == true
    end
    if previewCanvas then
        if view.venue == "epicBattleground" and previewCanvas._blitzPreviewRole then
            -- Forty cold textures reuse the live column resolver, not a second
            -- mock. No rebuilds on column/texture/height changes. A35/A60.
            local mini = CreateFrame("Frame", nil, previewCanvas)
            mini:EnableMouse(false)
            mini.bars = {}
            for index = 1, 40 do
                local bar = mini:CreateTexture(nil, "ARTWORK")
                bar:SetSize(COLUMN_LAYOUT.miniWidth, COLUMN_LAYOUT.miniHeight)
                bar:SetTexture(HEALTH_TEXTURE)
                local colour = TEAM_COLOUR[MINI_CLASSES[(index - 1) % #MINI_CLASSES + 1]]
                bar:SetVertexColor(colour[1], colour[2], colour[3], 0.9)
                mini.bars[index] = bar
            end
            mini:Hide()
            mini.role = previewCanvas._blitzPreviewRole
            pool.columnMiniature = mini
        end
        pool.enemyHeading:SetParent(previewCanvas)
        pool.friendlyHeading:SetParent(previewCanvas)
        pool.enemyShade:SetParent(previewCanvas)
        pool.friendlyShade:SetParent(previewCanvas)
        if previewCanvas._blitzStylePreviewShade then
            previewCanvas._blitzStylePreviewShade(pool.enemyShade, "enemy")
            previewCanvas._blitzStylePreviewShade(pool.friendlyShade, "friendly")
        end
        pool.enemyWaiting:SetParent(previewCanvas)
        pool.friendlyWaiting:SetParent(previewCanvas)
        for _, index in ipairs(pool.entryIndices) do
            pool.entries[index].positionHost:SetParent(previewCanvas)
            pool.entries[index].homeHost:SetParent(previewCanvas)
            local entry = pool.entries[index]
            -- The motion-only gate is already fixed under positionHost.
            -- Embedded specimens have no live command input; only feedback.
            if not authored then
                local gate=entry.cardHoverGate
                gate:SetMouseClickEnabled(true)
                gate:SetScript("OnMouseDown",function()
                    entry.pressed=entry.hovered==true
                    ApplyCardFeedback(entry)
                end)
                gate:SetScript("OnMouseUp",function()
                    entry.pressed=nil
                    ApplyCardFeedback(entry)
                end)
                gate:HookScript("OnHide",function()CardHover.Event(entry,false)end)
            end
            BuildPreviewPing(entry)
        end
    end
    for _, index in ipairs(pool.entryIndices) do
        pool.entries[index].pool = pool
    end
    if authored then
        for _, index in ipairs(pool.entryIndices) do Authored.Input(pool.entries[index]) end
    end
    if not allocationOnly then ApplyPoolGeometry(pool, view, geometryGeneration) end
    if not authored then
    for _, index in ipairs(pool.entryIndices) do
        local entry = pool.entries[index]
        do
        assert(type(SecureHandlerSetFrameRef) == "function", "BlitzFramesTwo Beta: secure frame references are required")
            SecureHandlerSetFrameRef(entry.secureRoot,
                "cycleUp", pool.proxies.cycleUp)
            SecureHandlerSetFrameRef(entry.secureRoot,
                "cycleDown", pool.proxies.cycleDown)
            for macroIndex = 1, 9 do
                SecureHandlerSetFrameRef(entry.secureRoot,
                    "macro" .. tostring(macroIndex),
                    pool.proxies.macros[macroIndex])
            end
        end
        do
        assert(type(SecureHandlerWrapScript) == "function", "BlitzFramesTwo Beta: secure script wrapper is required")
            SecureHandlerWrapScript(entry.secureRoot, "OnClick",
                entry.secureRoot, [[
                    if button == "LeftButton" then
                        local index = self:GetAttribute("cycleIndex")
                        if index then
                            local up = self:GetFrameRef("cycleUp")
                            local down = self:GetFrameRef("cycleDown")
                            up:SetAttribute("targetIndex", index)
                            down:SetAttribute("targetIndex", index)
                        end
                    elseif button == "RightButton" then
                        -- The right click (and the hover ping key, which
                        -- clicks it) takes the text for the target as it stands.
                        self:SetAttribute("*macrotext2", self:GetAttribute(
                            "pingmacro-" .. SecureCmdOptionParse("[@target,exists] hastarget; notarget")))
                    end
                ]])
            -- The ping button's two texts, chosen the same way.
            SecureHandlerWrapScript(entry.pingRoot, "OnClick",
                entry.pingRoot, [[
                    local suffix = "-" .. SecureCmdOptionParse("[@target,exists] hastarget; notarget")
                    self:SetAttribute("*macrotext1", self:GetAttribute("dock1" .. suffix))
                    self:SetAttribute("*macrotext2", self:GetAttribute("dock2" .. suffix))
                ]])
        end
    end
    end
    if not allocationOnly then BindPoolSlots(pool, handle, domainID) end
    return pool
end

-- 2.1: the pool is its own provider. No surface registry, no leases; the
-- bars layer addresses entries by the slot record the pool hands out.
local function EnsureLiveHandle()
    if not providerHandle then providerHandle = {} end
end

-- Own ADDON_LOADED can allocate the fixed pool before player identity and
-- the final profile are available. Nothing here publishes slots or starts
-- native state drivers; the normal login path activates the same objects.
function private.PrepareTargetsLivePool()
    local existing = livePool or preparedLivePool
    if existing then return #existing.entryIndices end
    if InCombatLockdown() then return 0, "deferred" end
    assert(not private.targetsPoolConstructionPending,
        "BlitzBetaTargetsBeta: interrupted live pool construction; reload before retrying")
    -- Leave this marker set if allocation throws after creating named frames.
    -- A later login callback must not silently construct their names twice.
    private.targetsPoolConstructionPending = true
    preparedLivePool = BuildPool("BlitzBetaTargetsBeta", nil, nil, nil, nil, nil, nil, true)
    private.targetsPoolConstructionPending = nil
    return #preparedLivePool.entryIndices
end

function private.TargetsLivePoolPreparationInfo()
    local pool = livePool or preparedLivePool
    return pool and #pool.entryIndices or 0
end

do
local core=select(2,...)
local PREPARATION_KEY="targets.live-pool"

local function PreparationCurrent(work,view,geometryGeneration)
    local generations=view.generations
    return work and work.venue==view.venue and work.generation==geometryGeneration
        and work.layoutCapacity==view.layoutCapacity
        and work.sharedGeneration==generations["settings.core.shared"]
        and work.commonGeneration==generations["settings.targets.common"]
        and work.profile==BlitzBetaCore.Settings:GetActiveProfile()
        and work.screenWidth==UIParent:GetWidth() and work.screenHeight==UIParent:GetHeight()
end

local function PreparationWork(pool,view,geometryGeneration)
    local operation={};pool.preparationOperation=operation
    local previous=pool.preparationWork
    local function Current()return pool.preparationOperation==operation and pool.preparationWork==previous end
    local result = (function()
        local current=PreparationCurrent(previous,view,geometryGeneration)
        if not Current()then return end
        if current then return previous end
        private.TargetsText:Retire(previous)
        if not Current()then return end
        local generations=view.generations
        local work={venue=view.venue,generation=geometryGeneration,
            layoutCapacity=view.layoutCapacity,
            sharedGeneration=generations["settings.core.shared"],
            commonGeneration=generations["settings.targets.common"],
            profile=BlitzBetaCore.Settings:GetActiveProfile(),screenWidth=UIParent:GetWidth(),screenHeight=UIParent:GetHeight(),
            entry=1,texture=BlitzBetaCore.Settings:Get("core.shared.media.texture"),
            font=BlitzBetaCore.Settings:Get("core.shared.media.font")}
        if not Current()then return end
        pool.preparationWork=work
        return work
    end)()

    return result
end

local function PrepareEntryMedia(entry,textureMedia)
    private.PlanTargetsMaterials(entry,textureMedia)
end

local function WithdrawPreparation(pool,work)
    if work~=nil and pool.preparationWork~=work then return false end
    pool.preparationWork=nil;pool.preparationOperation={}
    return true
end

local function PreparePoolStep(pool,view,work)
    local function Current()return pool.preparationWork==work end
    if not Current()then return true end
    if work.done then return true end
    if not work.headings then
        private.TargetsText:Paint(work,"preparation",pool.enemyHeadingText,"",work.font,nil,13,"")
        if not Current()then return true end
        private.TargetsText:Paint(work,"preparation",pool.friendlyHeadingText,"",work.font,nil,13,"")
        if not Current()then return true end
        work.headings=true
        return false
    end
    local index=pool.entryIndices[work.entry]
    if index then
        local entry=pool.entries[index]
        PrepareEntryMedia(entry,work.texture)
        if not Current()then return true end
        if ApplyEntryGeometry(entry,view)==false then return false end
        if not Current()then return true end
        entry.homeHost:Show()
        if not Current()then return true end
        work.entry=work.entry+1
        return false
    end
    ApplyHeadingGeometry(pool,view)
    if not Current()then return true end
    pool.appliedGeometryGeneration=work.generation
    pool.appliedGeometryVenue=view.venue
    pool.appliedLayoutCapacity=view.layoutCapacity
    pool.appliedArtFamily=view.values["core.shared.artFamily"]
    pool.appliedScreenWidth,pool.appliedScreenHeight=UIParent:GetWidth(),UIParent:GetHeight()
    pool.geometryInvalid=nil
    private.TargetsText:Retire(work)
    if not Current()then return true end
    work.done=true
    return true
end

local function GuardedPreparationStep(pool,view,work)
    -- Session activation must wait until this finite preparation callback has
    -- unwound; its first font lookup can publish a real environment change.
    local previous = private.targetsPoolPreparationActive
    private.targetsPoolPreparationActive = true
    local result = PreparePoolStep(pool, view, work)
    private.targetsPoolPreparationActive = previous

    return result
end

-- Only the unused pool is eligible for pacing. Its structural objects are
-- already allocated; no player has been assigned, exposed or subscribed here.
function private.QueueTargetsLivePoolPreparation(view,geometryGeneration)
    if livePool then return true end
    if InCombatLockdown() then return false end
    if not preparedLivePool then private.PrepareTargetsLivePool() end
    local pool=preparedLivePool
    if not pool then return false end
    if not PreparationWork(pool,view,geometryGeneration)then return false end
    core.QueuePreparation(PREPARATION_KEY,function()
        if pool~=preparedLivePool then return true end
        local work=PreparationWork(pool,view,geometryGeneration)
        if not work then return true end
        return GuardedPreparationStep(pool,view,work)
    end)
    return true
end

function private.CancelTargetsLivePoolPreparation()

    local function Attempt(fn,...)
        fn(...);
    end
    local pool=preparedLivePool
    local work=pool and pool.preparationWork
    if pool then WithdrawPreparation(pool,work)end
    Attempt(core.CancelPreparation,PREPARATION_KEY)
    if pool then
        Attempt(private.TargetsText.Retire,private.TargetsText,work)
    end

end

function private.ActivatePreparedTargetsPool(pool,handle,domainID,view,geometryGeneration)
    assert(not InCombatLockdown(),"BlitzBetaTargetsBeta: protected pool activation during combat")
    local work
    local result = (function()
        -- A genuine match completes the same finite structural preparation.
        core.CancelPreparation(PREPARATION_KEY)
        work=PreparationWork(pool,view,geometryGeneration)
        if not work then return false end
        while not GuardedPreparationStep(pool,view,work)do end
        if pool.preparationWork~=work then return false end
        private.TargetsText:Retire(work)
        if pool.preparationWork~=work then return false end
        Positioning:RetirePool(pool)
        if pool.preparationWork~=work then return false end
        pool.providerHandle,pool.domainID=handle,domainID
        ApplyPoolGeometry(pool,view,geometryGeneration)
        if pool.preparationWork~=work then return false end
        BindPoolSlots(pool,handle,domainID)
        if pool.preparationWork~=work then return false end
        pool.allocationOnly=nil
        return true
    end)()

    return result
end
end

local function EnsureLivePool(ctx, session, view, geometryGeneration)
    if not livePool then
        -- Bars retains the desired session and retries its mount on combat
        -- drop. Do not leave a partially constructed protected pool behind.
        if InCombatLockdown() then return nil end
        if preparedLivePool then
            local pool=preparedLivePool
            if not private.ActivatePreparedTargetsPool(pool, providerHandle, session.domainID, view, geometryGeneration)then return nil end
            if preparedLivePool~=pool then return nil end
            livePool, preparedLivePool = pool, nil
        else
            assert(not private.targetsPoolConstructionPending,
                "BlitzBetaTargetsBeta: interrupted live pool construction; reload before retrying")
            private.targetsPoolConstructionPending = true
            livePool = BuildPool(
                "BlitzBetaTargetsBeta", providerHandle, session.domainID, view,
                geometryGeneration)
            private.targetsPoolConstructionPending = nil
        end
    elseif livePool.domainID ~= session.domainID then
        Positioning:RetirePool(livePool)
        poolByDomain[livePool.domainID] = nil
        livePool.domainID = session.domainID
        poolByDomain[session.domainID] = livePool
    end
    if livePool.venue~=session.venue then Positioning:RetirePool(livePool) end
    livePool.venue = session.venue
    ApplyPoolGeometry(livePool, view, geometryGeneration)
    return livePool
end

-- 2.1: the bars layer owns the pool directly; no reconciler, no channels.
function private.EnsureTargetsLivePool(session, view, geometryGeneration)
    EnsureLiveHandle()
    return EnsureLivePool(nil, session, view, geometryGeneration)
end

-- A bar's secure button is protected: it shows or hides only out of combat.
-- Hidden in combat (leaving a match mid-fight, a bar released in a fight),
-- it waits for the combat drop; its bar's visible parts hide at once. After
-- the drop each hidden entry requests command reconciliation, so a bar given
-- to someone in the meantime shows its button again.
local pendingSecureHides = {}

-- Hover bindings and the pool's macro payloads are installed by the secure
-- enter snippet. A command change under a stationary pointer must refresh
-- that same state; changing only the bar's attributes leaves copied macros
-- stale. The shared owner prevents a released neighbour from clearing them.
function private.RefreshTargetsCommandHover(entry)
    if InCombatLockdown() then return end
    local root, pool = entry.secureRoot, entry.pool
    -- The visual leave hook may already have dropped hoveredEntry while
    -- the secure non-motion leave was skipped. Reconcile that stale owner.
    if pool.hoveredEntry ~= entry or not root:IsVisible() or not root:IsMouseOver() then
        private.ClearTargetsCommandHover(entry)
        return
    end
    local owner = pool.proxies.cycleUp
    if owner:GetAttribute("commandHoverOwner") ~= root:GetName() then return end
    SecureHandlerExecute(root, [[self:RunAttribute("_onenter")]])
end

function private.ClearTargetsCommandHover(entry)
    if InCombatLockdown() then return end
    local root = entry.secureRoot
    if not root:GetAttribute("commandHoverActive") then return end
    SecureHandlerExecute(root, [[self:RunAttribute("_onleave")]])
end

local function HideSecure(entry)
    if InCombatLockdown() then
        if entry.secureRoot:IsShown() then pendingSecureHides[entry] = true end
        return
    end
    pendingSecureHides[entry] = nil
    private.ClearTargetsCommandHover(entry)
    if entry.secureRoot:IsShown() then
        entry.secureRoot:Hide()
        private.RequestTargetsCommandEntry(entry)
    end
end
local secureDrop = CreateFrame("Frame", "BlitzFramesTwoBetaSecureHides")
secureDrop:RegisterEvent("PLAYER_REGEN_ENABLED")
secureDrop:SetScript("OnEvent", function()
    if InCombatLockdown() then return end
    for entry in pairs(pendingSecureHides) do
        pendingSecureHides[entry] = nil
        private.ClearTargetsCommandHover(entry)
        if entry.secureRoot:IsShown() then
            entry.secureRoot:Hide()
            private.RequestTargetsCommandEntry(entry)
        end
    end
    for pool in pairs(pendingPoolGeometry) do
        ApplyPoolGeometry(pool, pool.pendingGeometryView, pool.pendingGeometryGeneration)
    end
end)

local function HidePool(pool)
    local operation={};pool.bindingTextOperation=operation
    RevokePoolText(pool)
    FinishPresentationRetirement(private.TargetsText.RetirePool,private.TargetsText,pool)
    if pool.bindingTextOperation~=operation then return end
    Positioning:RetirePool(pool)
    ClearPendingGeometry(pool)
    if pool.sizeHandles then
        for _,sizer in pairs(pool.sizeHandles) do sizer:SetActive(false) end
    end
    if pool.columnMiniature then pool.columnMiniature:Hide() end
    pool.hoveredEntry, pool.pingPointerEntry = nil, nil
    for _, index in ipairs(pool.entryIndices) do
        local entry = pool.entries[index]
        ResetPingFeedback(entry)
        entry.respawnDeadline = nil
        entry.respawnClock:Clear()
        private.NativeDeathDrainStop(entry)
        private.NativeLightShow(entry, "objective", nil, nil, false)
        private.NativeLightShow(entry, "dead", nil, nil, false)
        if entry.objectiveGlowAnimation then entry.objectiveGlowAnimation:Stop() end
        if entry.deadGlowAnimation then entry.deadGlowAnimation:Stop() end
        HideSecure(entry)
        entry.overlayHost:Hide()
        -- The root too: a shown frame with hidden children is still native
        -- upkeep every frame (measured: 80 roots were 40% of the idle cost).
        entry.positionHost:Hide()
    end
    private.NativeWaitingPulse(pool.enemyWaiting.label, false)
    private.NativeWaitingPulse(pool.friendlyWaiting.label, false)
    pool.enemyHeading:Hide()
    pool.friendlyHeading:Hide()
    if pool.enemyMoveNote then
        pool.enemyMoveNote:Hide() pool.friendlyMoveNote:Hide()
        pool.moveNoteEnemies, pool.moveNoteFriendlies = 0, 0
    end
    pool.enemyShade:Hide()
    pool.friendlyShade:Hide()
    HideWaiting(pool)
end

-- A preview pool draws inside an options canvas. Its domain key is its own
-- table so poolByDomain keeps it apart from the live pool; retired pools are
-- kept per canvas and reused.
local previewSerial = 0
function private.BuildTargetsPreviewPool(view, canvas, geometryGeneration)
    EnsureLiveHandle()
    local cached = retiredMockPools[canvas]
    if cached then
        retiredMockPools[canvas] = cached.nextRetired
        cached.nextRetired = nil
        cached.retired, cached.initialRevealComplete = nil, nil
        for _, index in ipairs(cached.entryIndices) do
            local entry = cached.entries[index]
            entry.keyPressed, entry.rootHovered, entry.pressed = nil, nil, nil

        end
        cached.venue = view.venue
        ApplyPoolGeometry(cached, view, geometryGeneration)
        BindPoolSlots(cached, cached.providerHandle, cached.domainID)
        return cached
    end
    previewSerial = previewSerial + 1
    local key = {}
    BuildPool("BlitzFramesTwoBetaPreview" .. previewSerial, key, key, view, geometryGeneration, canvas)
    local pool = poolByDomain[key]
    pool.venue = view.venue
    return pool
end

function private.ApplyTargetsPoolGeometry(pool, view, geometryGeneration)
    return ApplyPoolGeometry(pool, view, geometryGeneration)
end

function private.RetireTargetsPreviewPool(pool)
    HidePool(pool)
    pool.retired = true
    poolByDomain[pool.domainID] = nil
    for _, index in ipairs(pool.entryIndices) do
        local entry = pool.entries[index]
        poolBySlot[entry.surfaceSlotID] = nil
        entry.surfaceSlotID = nil
    end
    pool.nextRetired = retiredMockPools[pool.previewCanvas]
    retiredMockPools[pool.previewCanvas] = pool
end

-- Dedicated authored pools never register secure actions or live assignments.
-- They share only the owned geometry/art constructor with real target bars.
function private.BuildTargetsAuthoredPool(view, canvas, geometryGeneration)
    assert(not InCombatLockdown(), "BlitzFramesTwoBeta: authored construction during combat")
    local key = canvas or AUTHORED_WORLD
    assert(not Authored.constructing[key], "BlitzFramesTwoBeta: interrupted authored construction; reload required")
    Authored.constructing[key] = true
    local pool = Authored.retired[key]
    Authored.retired[key] = nil
    do (function()
        if pool then
            pool.retired, pool.initialRevealComplete = nil, nil
        else
            Authored.serial = Authored.serial + 1
            local id = {}
            pool = BuildPool("BlitzFramesTwoBetaAuthored" .. Authored.serial, id, id,
                view, geometryGeneration, canvas, canvas == nil, true, true)
        end
        pool.venue = view.venue
        BindPoolSlots(pool, pool.providerHandle, pool.domainID)
        ApplyPoolGeometry(pool, view, geometryGeneration)
    end)() end

    Authored.constructing[key] = nil
    return pool
end

function private.RetireTargetsAuthoredPool(pool)
    assert(pool.authored, "BlitzFramesTwoBeta: foreign authored pool")
    if pool.retired then return end
    pool.retired = true
    HidePool(pool); 
    local function Cleanup(fn, object)
        fn(object)

    end
    -- All hosts here are ordinary frames: immediate retirement is safe even
    -- at combat entry. Keep cleaning after an individual native refusal.
    for _, index in ipairs(pool.entryIndices) do
        local entry = pool.entries[index]
        Cleanup(entry.overlayHost.Hide, entry.overlayHost)
        Cleanup(entry.positionHost.Hide, entry.positionHost)
        Cleanup(entry.respawnClock.Clear, entry.respawnClock)
        entry.authoredScene, entry.authoredRow, entry.authoredRespawnText = nil, nil, nil
        if entry.surfaceSlotID then poolBySlot[entry.surfaceSlotID] = nil end
        entry.surfaceSlotID = nil
    end
    poolByDomain[pool.domainID] = nil
    local key = pool.previewCanvas or AUTHORED_WORLD

    assert(Authored.retired[key] == nil, "BlitzFramesTwoBeta: authored pool cache collision")
    Authored.retired[key] = pool
end

-- A released bar hides, the same way HidePool hides every bar on leave.
function private.HideTargetsEntry(surfaceSlotID)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then return end
    local operation={};entry.presentationTextOperation=operation
    entry.objectiveTextOperation,entry.teamTextOperation=nil,nil
    RetireEntryPresentation(entry)
    if entry.presentationTextOperation~=operation then return end
    Positioning:Changing(entry)
    ResetPingFeedback(entry)
    entry.respawnDeadline = nil
    entry.respawnClock:Clear()
    private.NativeDeathDrainStop(entry)
    private.NativeLightShow(entry, "objective", nil, nil, false)
    private.NativeLightShow(entry, "dead", nil, nil, false)
    if entry.objectiveGlowAnimation then entry.objectiveGlowAnimation:Stop() end
    if entry.deadGlowAnimation then entry.deadGlowAnimation:Stop() end

    if entry.pool.hoveredEntry == entry then entry.pool.hoveredEntry = nil end
    if entry.pool.pingPointerEntry == entry then entry.pool.pingPointerEntry = nil end
    HideSecure(entry)
    entry.overlayHost:Hide()
    entry.positionHost:Hide()
end

-- The live pool's move notes follow Test Mode's lift (Bars:SetElevated).
-- Plain frames: shown, raised and hidden in combat too.
function private.SetTargetsMoveNotes(pool, on)
    if not pool.enemyMoveNote then error("BlitzBetaTargetsBeta: a pool without move notes", 2) end
    pool.moveNotesWanted = on == true
    local strata = on and "FULLSCREEN" or "MEDIUM"
    pool.enemyMoveNote:SetFrameStrata(strata)
    pool.friendlyMoveNote:SetFrameStrata(strata)
    pool.enemyMoveNote:SetShown(pool.moveNotesWanted and pool.moveNoteEnemies > 0)
    pool.friendlyMoveNote:SetShown(pool.moveNotesWanted and pool.moveNoteFriendlies > 0)
    local view=private.Bars:ViewOfPool(pool)
    if view then private.RefreshTargetsTestSizers(pool,view) end
end

function private.HideTargetsLivePool()
    if livePool then HidePool(livePool) end
end

function private.GetTargetsMacroProxyName(surfaceSlotID, index)
    local entry = poolBySlot[surfaceSlotID]
    local pool = entry and entry.pool
    local proxy = pool and pool.proxies.macros[index]
    if not proxy then
        error("BlitzBetaTargetsBeta: macro proxy/slot mismatch", 2)
    end
    return proxy.secureName
end

local function ApplyTroughState(entry, state)
    if entry.appliedTroughState == state then return end
    local gradient
    if state == "dead" then
        gradient = DEAD_TROUGH_GRADIENT[entry.classToken]
    else
        gradient = TROUGH_GRADIENT[entry.classToken]
        entry.healthHost:SetStatusBarColor(
            entry.classRed, entry.classGreen, entry.classBlue, 1)
    end
    if gradient then
        local red, green, blue, alpha = gradient.left:GetRGBA()
        entry.healthBackground:SetColorTexture(red, green, blue, alpha)
        entry.healthBackgroundCap:SetGradient(
            "HORIZONTAL", gradient.left, gradient.right)
    end
    entry.appliedTroughState = state
end

local function ApplyArtworkTextWash(entry, dead)
    local red, green, blue = entry.classRed, entry.classGreen, entry.classBlue
    if entry.paintedTextWashRed == red and entry.paintedTextWashGreen == green
        and entry.paintedTextWashBlue == blue and entry.paintedTextWashDead == dead then
        return
    end
    entry.paintedTextWashRed, entry.paintedTextWashGreen, entry.paintedTextWashBlue = red, green, blue
    entry.paintedTextWashDead = dead
    if dead then
        local luminance = .30 * red + .59 * green + .11 * blue
        red, green, blue = luminance, luminance, luminance
    end
    entry.barTextWashFront:SetVertexColor(red, green, blue, 1)
    entry.barTextWashBack:SetVertexColor(red * .15, green * .15, blue * .15, 1)
    entry.barTextFadeFront:SetGradient("HORIZONTAL",
        CreateColor(red, green, blue, 1), CreateColor(red, green, blue, 0))
    entry.barTextFadeBack:SetGradient("HORIZONTAL",
        CreateColor(red * .15, green * .15, blue * .15, 1),
        CreateColor(red * .15, green * .15, blue * .15, 0))
end

local function ApplyBarArtworkState(entry, dead)
    if not entry.barArtworkFront then return end
    local asset = entry.barArtworkAsset
    local transparent = asset ~= nil and asset.transparent == true
    local opacity = transparent and asset.artOpacity or 1
    entry.barArtworkFront:SetAlpha(opacity)
    local dim = transparent and 1 or .15
    entry.barArtworkBack:SetVertexColor(dim, dim, dim, 1)
    -- Vertex colour writes alpha too; apply the selected fade after tinting.
    entry.barArtworkBack:SetAlpha(transparent and opacity * .15 or 1)
    entry.barArtworkBack:SetDrawLayer("BACKGROUND", transparent and 4 or 2)
    entry.barArtworkFront:SetShown(asset ~= nil and not dead and opacity > 0)
    entry.barArtworkBack:SetShown(asset ~= nil and opacity > 0)
    entry.barArtworkFront:SetDesaturated(dead)
    entry.barArtworkBack:SetDesaturated(dead)
    if entry.barPaperFront then
        local paperOpacity = transparent and asset.paperOpacity or 0
        entry.barPaperFront:SetAlpha(paperOpacity)
        entry.barPaperBack:SetAlpha(paperOpacity * .15)
        entry.barPaperFront:SetShown(transparent and not dead and paperOpacity > 0)
        entry.barPaperBack:SetShown(transparent and paperOpacity > 0)
        entry.barPaperFront:SetDesaturated(dead)
        entry.barPaperBack:SetDesaturated(dead)
        entry.barPaperDepth:SetShown(transparent and not dead)
    end
    if entry.barArtworkAbsorbHost then
        local paperOpacity = transparent and asset.paperOpacity or 0
        entry.barArtworkAbsorbHost:SetShown(transparent and not dead and entry.drawsAbsorbs == true
            and (opacity > 0 or paperOpacity > 0))
        entry.barArtworkAbsorb:SetAlpha(opacity)
        entry.barArtworkAbsorb:SetShown(transparent and opacity > 0)
        entry.barArtworkAbsorb:SetDesaturated(dead)
        entry.barPaperAbsorb:SetAlpha(paperOpacity)
        entry.barPaperAbsorb:SetShown(paperOpacity > 0)
        entry.barPaperAbsorb:SetDesaturated(dead)
    end
    local textWash = asset ~= nil and not asset.bakedFades and not transparent
    entry.barTextWashFront:SetShown(textWash and not dead)
    entry.barTextWashBack:SetShown(textWash)
    entry.barTextFadeFront:SetShown(textWash and not dead)
    entry.barTextFadeBack:SetShown(textWash)
    if textWash then ApplyArtworkTextWash(entry, dead) end
    entry.paintedBarArtworkDead = dead
end

-- The whole card's alpha is its composite alpha times the load-in fade the
-- bars layer paints (private.ApplyTargetsArrival below; nil at rest).
local function ApplyCompositeVisual(entry, loadAlpha)
    -- Allocation/clear can precede the first owned presentation. Until its
    -- identity and palette arrive, there is no class-dependent paint to do.
    if entry.fullName == nil and entry.classToken == nil then return end
    local generation = entry.rangePaintGeneration
    local status = entry.presentationStatus
    local rangeAlpha = entry.rangeAlpha or 1
    -- The backdrop gets double the foreground opacity, capped at 100%. Entrance
    -- animation can still fade both together through the whole-card host.
    local backdropAlpha = private.BarArt.RangeBackdropOpacity(rangeAlpha)
    local contentAlpha = rangeAlpha
    local alpha = loadAlpha or 1
    if entry.paintedCompositeAlpha ~= alpha then
        entry.overlayHost:SetAlpha(alpha * (entry.arrivalAlpha or 1))
        if entry.rangePaintGeneration ~= generation then return end
        entry.paintedCompositeAlpha = alpha
    end
    ApplyCardFeedback(entry)
    if entry.rangePaintGeneration ~= generation then return end
    -- The stack no longer inherits the content's range fade.
    local stackAlpha = STACK_ALPHA_IN_RANGE
    if entry.abilityRangeSecret then
        -- Only public configured numbers are calculated here. The restricted
        -- condition goes straight to native sinks, never Lua branching/math.
        local opacity = entry.abilityRangeOpacity
        local farStack = STACK_ALPHA_IN_RANGE
        entry.paintedBackdropAlpha, entry.paintedContentAlpha, entry.paintedStackAlpha = nil, nil, nil
        entry.backdropHost:SetAlphaFromBoolean(entry.abilityInRange, 1, private.BarArt.RangeBackdropOpacity(opacity))
        if entry.rangePaintGeneration ~= generation then return end
        entry.contentHost:SetAlphaFromBoolean(entry.abilityInRange, 1, opacity)
        if entry.rangePaintGeneration ~= generation then return end
        local stack = C_CurveUtil.EvaluateColorValueFromBoolean(
            entry.abilityInRange, STACK_ALPHA_IN_RANGE, farStack)
        if entry.rangePaintGeneration ~= generation then return end
        entry.objectiveStackText:SetAlpha(stack)
        if entry.rangePaintGeneration ~= generation then return end
        local back = C_CurveUtil.EvaluateColorValueFromBoolean(
            entry.abilityInRange, STACK_BACK_ALPHA * STACK_ALPHA_IN_RANGE, STACK_BACK_ALPHA * farStack)
        if entry.rangePaintGeneration ~= generation then return end
        entry.objectiveStackBack:SetAlpha(back)
        if entry.rangePaintGeneration ~= generation then return end
    else
        if entry.paintedBackdropAlpha ~= backdropAlpha then
            entry.backdropHost:SetAlpha(backdropAlpha)
            if entry.rangePaintGeneration ~= generation then return end
            entry.paintedBackdropAlpha = backdropAlpha
        end
        if entry.paintedContentAlpha ~= contentAlpha then
            entry.contentHost:SetAlpha(contentAlpha)
            if entry.rangePaintGeneration ~= generation then return end
            entry.paintedContentAlpha = contentAlpha
        end
        if entry.paintedStackAlpha ~= stackAlpha then
            entry.objectiveStackText:SetAlpha(stackAlpha)
            if entry.rangePaintGeneration ~= generation then return end
            entry.objectiveStackBack:SetAlpha(STACK_BACK_ALPHA * stackAlpha)
            if entry.rangePaintGeneration ~= generation then return end
            entry.paintedStackAlpha = stackAlpha
        end
    end
    local healthAlpha = entry.barArtworkAsset and not entry.barArtworkAsset.transparent and 0 or 1
    local artAlpha = 0.90
    if status == "DEAD" then
        artAlpha = 0.55
    end
    ApplyTroughState(entry, status == "DEAD" and "dead" or "alive")
    if entry.paintedHealthAlpha ~= healthAlpha or entry.paintedHealthTexture ~= entry.healthTexture then
        entry.healthHost:SetAlpha(1)
        if entry.healthTexture then entry.healthTexture:SetAlpha(healthAlpha) end
        entry.powerHost:SetAlpha(1)
        entry.paintedHealthAlpha, entry.paintedHealthTexture = healthAlpha, entry.healthTexture
    end
    if entry.paintedArtAlpha ~= artAlpha then
        entry.artTexture:SetAlpha(artAlpha)
        entry.artFrame:SetAlpha(artAlpha)
        entry.paintedArtAlpha = artAlpha
    end
    local dead = status == "DEAD"
    if entry.barArtworkFront and entry.paintedBarArtworkDead ~= dead then
        -- A dead bar has no current-health artwork. Keep its foreground out
        -- of the renderer while the native reveal mask has zero width,
        -- including during fractional hover scaling.
        ApplyBarArtworkState(entry, dead)
    end
    if entry.paintedArtDead ~= dead then
        entry.artTexture:SetDesaturated(dead)
        entry.paintedArtDead = dead
    end
end

-- Range opacity changes immediately, during a load-in fade too.
local function PaintRange(entry, outOfRange, opacity, observed, inRange)
    entry.rangePaintGeneration = (entry.rangePaintGeneration or 0) + 1
    local generation = entry.rangePaintGeneration
    entry.abilityRangeSecret = observed == true and issecretvalue(inRange)
    entry.abilityInRange = inRange
    entry.abilityRangeOpacity = opacity
    if entry.abilityRangeSecret then
        entry.rangeAlpha = 1
    else
        entry.rangeAlpha = (outOfRange or observed == true and inRange == false) and opacity or 1
    end
    ApplyCompositeVisual(entry, 1)
end

local function SetDeadMarkerShown(entry, shown)
    entry.deadFrame:SetShown(shown)
    if shown then
        entry.deadTexture:Show()
        entry.deadGlow:Show()
        private.NativeLightShow(entry, "dead", entry.deadTexture, entry.deadGlow, true)
        if entry.deadGlowAnimation
           and not entry.deadGlowAnimation:IsPlaying() then
            entry.deadGlowAnimation:Play()
        end
    else
        entry.deadTexture:Hide()
        entry.deadGlow:Hide()
        private.NativeLightShow(entry, "dead", nil, nil, false)
        if entry.deadGlowAnimation
           and entry.deadGlowAnimation:IsPlaying() then
            entry.deadGlowAnimation:Stop()
        end
    end
end
function private.ShowTargetsEntry(surfaceSlotID)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then error("BlitzBetaTargetsBeta: reveal slot mismatch", 2) end
    local pool=entry.pool
    if pool.retired or pool.previewCanvas and pool.previewCanvas._blitzPreviewSuspended then return end
    local operation={};entry.materialRequestOperation=operation
    entry.materialExposed=false
    Materials:Revoke(entry.materialOwner)
    local assignment = (function()
        if pool.authored then return entry.authoredLease end
        return private.Bars:EntityFor(entry)
    end)()

    if entry.materialRequestOperation~=operation then return end
    if assignment==nil then
        RevokeEntryMaterials(entry)
        Materials:FlushRetirements()
        return
    end
    entry.materialAssignment=assignment
    entry.materialWanted,entry.materialExposed=true,true
    if not ActivateEntryMaterials(entry)then return end
    entry.positionHost:Show()
    entry.overlayHost:Show()
    ApplyCompositeVisual(entry, 1)
    entry.overlayHost:SetAlpha((entry.paintedCompositeAlpha or 1) * (entry.arrivalAlpha or 1))
end

-- The load-in fade of a live bar, painted by the bars layer at the raid
-- auras' pace (Targets/Bars.lua): 0 as the bar takes its turn, 1 at rest.
-- Alpha only; nothing is moved.
function private.ApplyTargetsArrival(surfaceSlotID, alpha)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then error("BlitzBetaTargetsBeta: load-in slot mismatch", 2) end
    entry.arrivalAlpha = alpha < 1 and alpha or nil
    entry.overlayHost:SetAlpha((entry.paintedCompositeAlpha or 1) * alpha)
end

-- @hot
function private.ApplyTargetsTargeted(surfaceSlotID, targeted)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then error("BlitzBetaTargetsBeta: target glow slot mismatch", 2) end
    entry.targeted = targeted == true
    RefreshCardGlow(entry)
end

-- An icon's skin shape: the square skin, or the round one (Art Style's
-- Circle, any family). key remembers the shape applied, so an unchanged one
-- costs a comparison.
local function SkinShape(entry, key, mask, frame, icon, shape)
    if shape ~= "square" and shape ~= "circle" then
        error("BlitzBetaTargetsBeta: unknown icon shape " .. tostring(shape), 2)
    end
    local round = shape == "circle"
    if entry[key] == round then return end
    entry[key] = round
    if key=="artRound" then
        entry.feedbackArtShadeMask:SetTexture(round and ICON_ROUND_MASK or ICON_MASK,"CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
    end
    mask:SetTexture(round and ICON_ROUND_MASK or ICON_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    frame:SetTexture(round and ICON_ROUND_FRAME or ICON_FRAME)
    FitSkinFrame(round, frame, icon)
end

-- @hot
-- One element each, so an effect can change what it changed and nothing
-- else. Presentation composes them; assignment is the only caller of that.
local function ApplyArtworkShape(entry, beveled)
    if entry.beveledBar == beveled then return end
    entry.beveledBar = beveled
    local texture = beveled and BEVEL_MASK or BAR_MASK
    entry.feedbackShadeMask:SetTexture(texture,"CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
    for _, mask in ipairs({ entry.healthMask, entry.visualMask, entry.healthGhostMask,
        entry.absorbShape, entry.highlightMask, entry.barArtworkAbsorbShape }) do
        mask:SetTexture(texture, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    end
    -- Cut the power strip against the full bar silhouette, so its lower
    -- corners cannot fill back in the chamfers on the artwork above it.
    entry.powerMask:SetTexture(beveled and BEVEL_MASK or POWER_MASK,
        "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    entry.powerMask:ClearAllPoints()
    entry.powerMask:SetAllPoints(beveled and entry.overlayHost or entry.powerHost)
    entry.cardGlow:SetTexture(beveled and BEVEL_GLOW or HOVER_GLOW)
    entry.cardRim:SetTexture(beveled and BEVEL_RIM or HOVER_RIM,
        "CLAMP", "CLAMP", "LINEAR")
    private.TargetSelection:Refresh(entry)
end

local function ApplyArtworkFill(entry)
    local asset=entry.barArtworkAsset
    local paper=asset~=nil and asset.transparent==true
    return Materials:Plan(entry.materialOwner,entry.healthHost,
        paper and PAPER_FILL or HEALTH_TEXTURE,paper and "default"or entry.healthTextureMedia,
        paper and "paper"or"normal",function(_,texture,Call,Current,material)
            if texture~=entry.healthTexture then
                entry.healthTexture=texture
                entry.paintedHealthAlpha=nil
                if not private.BarArt.AnchorMaterialFeathers(entry.edgeFeather,entry.edgeFeatherLeft,texture,Call,entry.appliedWidth)then return end
                if not Call(entry.absorbHost.ClearAllPoints,entry.absorbHost)then return end
                if not Call(entry.absorbHost.SetPoint,entry.absorbHost,"TOPLEFT",texture,"TOPRIGHT",0,0)then return end
                if not Call(entry.absorbHost.SetPoint,entry.absorbHost,"BOTTOMLEFT",texture,"BOTTOMRIGHT",0,0)then return end
                if entry.barArtworkReveal and not Call(entry.barArtworkReveal.SetAllPoints,entry.barArtworkReveal,texture)then return end
                if not Call(texture.AddMaskTexture,texture,entry.healthMask)then return end
                if not Call(texture.AddMaskTexture,texture,entry.edgeFeather)then return end
                if not Call(texture.AddMaskTexture,texture,entry.edgeFeatherLeft)then return end
            end
            if paper and not Call(function()
                local accepted=texture:SetTexture(PAPER_FILL,"CLAMP","CLAMP","LINEAR")
                assert(not issecretvalue(accepted)and accepted==true,"BlitzFramesTwo Beta: required paper sampling was refused")
            end)then return end
            if not Call(texture.SetDesaturated,texture,paper)then return end
            if not Call(texture.SetDrawLayer,texture,"ARTWORK",paper and -2 or 0)then return end
            if not Call(texture.SetSnapToPixelGrid,texture,false)then return end
            if not Call(texture.SetTexelSnappingBias,texture,0)then return end
            local alpha=entry.barArtworkAsset and not entry.barArtworkAsset.transparent and 0 or 1
            if not Call(texture.SetAlpha,texture,alpha)then return end
            if entry.barPaperDepth and not Call(entry.barPaperDepth.SetAllPoints,entry.barPaperDepth,texture)then return end
            local pool=entry.pool
            local mini=pool and pool.columnMiniature
            if mini and entry.role==mini.role and entry.roleOrdinal==1 then
                for _,bar in ipairs(mini.bars)do if not Call(bar.SetTexture,bar,material)then return end end
                if Current()then mini.texture=material end
            end
        end)
end

function private.PlanTargetsMaterials(entry,textureMedia)
    entry.healthTextureMedia=textureMedia
    local current=ApplyArtworkFill(entry)
    if not current then return false end
    current=Materials:Plan(entry.materialOwner,entry.healthGhost,HEALTH_TEXTURE,textureMedia,"ghost",
        function(_,texture,Call)
            if texture~=entry.healthGhostTexture then
                entry.healthGhostTexture=texture
                if not Call(texture.AddMaskTexture,texture,entry.healthGhostMask)then return end
            end
            Call(texture.SetGradient,texture,"HORIZONTAL",DEATH_DRAIN_TAIL_COLOUR,DEATH_DRAIN_EDGE_COLOUR)
        end)
    if not current then return false end
    return Materials:Plan(entry.materialOwner,entry.powerHost,POWER_TEXTURE,"default","power",
        function(_,texture,Call)
            if texture~=entry.powerTexture then
                entry.powerTexture=texture
                if not private.BarArt.AnchorMaterialFeathers(entry.powerEdgeFeather,entry.powerEdgeFeatherLeft,texture,Call)then return end
                if not Call(texture.AddMaskTexture,texture,entry.powerMask)then return end
                if not Call(texture.AddMaskTexture,texture,entry.powerEdgeFeather)then return end
                if not Call(texture.AddMaskTexture,texture,entry.powerEdgeFeatherLeft)then return end
            end
            if not Call(texture.SetSnapToPixelGrid,texture,false)then return end
            Call(texture.SetTexelSnappingBias,texture,0)
        end)
end

local function CreateAbsorbArtwork(entry)
    -- Native shield geometry selects the covered stretch. Its visibility is
    -- passed to the parent, leaving each layer's selected opacity public and
    -- independent of the possibly secret shield amount. Keep the glass above.
    local host = CreateFrame("Frame", nil, entry.contentHost)
    entry.barArtworkAbsorbHost = host
    host:SetAllPoints(entry.healthHost)
    host:SetFrameLevel(entry.healthHost:GetFrameLevel() + 1)
    host:SetAlpha(entry.absorbEdge:GetAlpha())
    local fill = entry.absorbHost:GetStatusBarTexture()
    entry.barArtworkAbsorbReveal = host:CreateMaskTexture()
    entry.barArtworkAbsorbReveal:SetTexture(WHITE_TEXTURE,
        "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    entry.barArtworkAbsorbReveal:SetAllPoints(fill)
    entry.barArtworkAbsorbShape = host:CreateMaskTexture()
    entry.barArtworkAbsorbShape:SetTexture(entry.beveledBar and BEVEL_MASK or BAR_MASK,
        "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    entry.barArtworkAbsorbShape:SetAllPoints(entry.healthHost)
    entry.barPaperAbsorbMask = host:CreateMaskTexture()
    entry.barPaperAbsorbMask:SetTexture(PAPER_DETAIL_MASK,
        "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    entry.barPaperAbsorbMask:SetAllPoints(entry.healthHost)
    entry.barArtworkAbsorbFeather = host:CreateMaskTexture()
    entry.barArtworkAbsorbFeather:SetTexture(EDGE_FEATHER, "CLAMPTOWHITE", "CLAMPTOWHITE")
    entry.barArtworkAbsorbFeather:SetWidth(48)
    entry.barArtworkAbsorbFeather:SetPoint("TOPRIGHT", fill, "TOPRIGHT", EDGE_FEATHER_OFFSET, 2)
    entry.barArtworkAbsorbFeather:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", EDGE_FEATHER_OFFSET, -2)
    entry.barPaperAbsorb = host:CreateTexture(nil, "ARTWORK", nil, 0)
    entry.barArtworkAbsorb = host:CreateTexture(nil, "ARTWORK", nil, 1)
    entry.barPaperAbsorb:AddMaskTexture(entry.barPaperAbsorbMask)
    entry.barArtworkAbsorb:AddMaskTexture(entry.barArtworkAbsorbShape)
    for _, texture in ipairs({ entry.barPaperAbsorb, entry.barArtworkAbsorb }) do
        texture:SetAllPoints(entry.healthHost)
        texture:AddMaskTexture(entry.barArtworkAbsorbReveal)
        texture:AddMaskTexture(entry.barArtworkAbsorbFeather)
    end
    for _, region in ipairs({ entry.barArtworkAbsorbReveal, entry.barArtworkAbsorbShape,
        entry.barPaperAbsorbMask, entry.barArtworkAbsorbFeather, entry.barPaperAbsorb, entry.barArtworkAbsorb }) do
        region:SetSnapToPixelGrid(false)
        region:SetTexelSnappingBias(0)
    end
end

function private.LayoutBarArtwork(entry, asset)
    local width, height = entry.appliedWidth, entry.appliedHeight
    local assetChanged = entry.paintedBarArtworkAsset ~= asset
    if asset and (assetChanged or entry.paintedBarArtworkWidth ~= width
        or entry.paintedBarArtworkHeight ~= height) then
        -- Uniform cover scaling: trim top/bottom symmetrically on wide bars;
        -- on narrow bars keep the right-hand subject and trim the left.
        -- Crop only inside the packed content UVs, excluding texture padding.
        local left, right, top, bottom = asset.left, asset.right, asset.top, asset.bottom
        if width / height >= asset.width / asset.height then
            local visible = asset.width * height / width / asset.height
            local trim = (bottom - top) * (1 - visible) / 2
            top, bottom = top + trim, bottom - trim
        else
            local visible = asset.height * width / height / asset.width
            left = right - (right - left) * visible
        end
        -- Translate the existing image left by 5% without changing its scale:
        -- original image x=55..100% is visible at bar x=50..95%. Everything
        -- left of the midpoint stays plain, so don't render that hidden art.
        local artStart, artWidth = .50, .45
        if asset.bakedFades or asset.transparent then
            -- Preserve the approved composition and subject placement by
            -- showing the complete cover crop.
            artStart, artWidth = 0, 1
        else
            left = left + (right - left) * .55
        end
        for _, texture in ipairs({ entry.barArtworkBack, entry.barArtworkFront, entry.barArtworkAbsorb }) do
            if assetChanged then texture:SetTexture(asset.texture, "CLAMP", "CLAMP", "LINEAR") end
            texture:SetTexCoord(left, right, top, bottom)
            texture:ClearAllPoints()
            texture:SetPoint("TOPLEFT", entry.healthHost, "TOPLEFT", width * artStart, 0)
            texture:SetPoint("BOTTOMLEFT", entry.healthHost, "BOTTOMLEFT", width * artStart, 0)
            texture:SetWidth(width * artWidth)
        end
        if asset.transparent then
            for _, texture in ipairs({ entry.barPaperBack, entry.barPaperFront, entry.barPaperAbsorb }) do
                if assetChanged then texture:SetTexture(asset.paperTexture, "CLAMP", "CLAMP", "LINEAR") end
                texture:SetTexCoord(left, right, top, bottom)
            end
        end
        entry.paintedBarArtworkAsset = asset
        entry.paintedBarArtworkWidth, entry.paintedBarArtworkHeight = width, height
        entry.barTextWashFront:SetWidth(width)
        entry.barTextWashBack:SetWidth(width)
        for _, texture in ipairs({ entry.barTextFadeBack, entry.barTextFadeFront }) do
            texture:ClearAllPoints()
            texture:SetPoint("TOPLEFT", entry.healthHost, "TOPLEFT", width * .50, 0)
            texture:SetPoint("BOTTOMLEFT", entry.healthHost, "BOTTOMLEFT", width * .50, 0)
            texture:SetWidth(width * .15)
        end
        if assetChanged then entry.paintedBarArtworkDead = nil end
    end
end

local function ApplyBarArtwork(entry, asset)
    entry.barArtworkAsset = asset
    ApplyArtworkShape(entry, asset ~= nil and asset.beveled == true)
    if asset and not entry.barArtworkFront then
        -- The cropped image stays fixed. Native fill geometry reveals only its
        -- current-health portion, including when the health value is secret.
        entry.barArtworkReveal = entry.healthHost:CreateMaskTexture()
        entry.barArtworkReveal:SetTexture(WHITE_TEXTURE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        entry.barArtworkReveal:SetAllPoints(entry.healthTexture)
        -- Match the lab and the native fill: fractional UI/hover scaling
        -- must not snap this clipping boundary independently of the feather.
        entry.barArtworkReveal:SetSnapToPixelGrid(false)
        entry.barArtworkReveal:SetTexelSnappingBias(0)
        entry.barArtworkBack = entry.healthHost:CreateTexture(nil, "BACKGROUND", nil, 2)
        entry.barArtworkFront = entry.healthHost:CreateTexture(nil, "ARTWORK", nil, 1)
        for _, texture in ipairs({ entry.barArtworkBack, entry.barArtworkFront }) do
            texture:SetSnapToPixelGrid(false)
            texture:SetTexelSnappingBias(0)
            texture:AddMaskTexture(entry.healthMask)
        end
        entry.barArtworkBack:SetVertexColor(.15, .15, .15, 1)
        entry.barArtworkFront:SetVertexColor(1, 1, 1, 1)
        -- Three masks maximum: bar shape, native health reveal, and
        -- moving right-edge fade. The supplied art already softens the left.
        entry.barArtworkFront:AddMaskTexture(entry.barArtworkReveal)
        entry.barArtworkFront:AddMaskTexture(entry.edgeFeather)
        -- A plain full-width base keeps the left half clear and fills the
        -- right edge exposed by shifting the art left. Fade art in at 50-65%.
        -- Separate current/empty-health copies keep the native health edge.
        entry.barTextWashBack = entry.healthHost:CreateTexture(nil, "BACKGROUND", nil, 1)
        entry.barTextWashFront = entry.healthHost:CreateTexture(nil, "ARTWORK", nil, 0)
        entry.barTextFadeBack = entry.healthHost:CreateTexture(nil, "BACKGROUND", nil, 3)
        entry.barTextFadeFront = entry.healthHost:CreateTexture(nil, "ARTWORK", nil, 2)
        for _, texture in ipairs({ entry.barTextWashBack, entry.barTextWashFront,
            entry.barTextFadeBack, entry.barTextFadeFront }) do
            texture:SetTexture(HEALTH_TEXTURE, "CLAMP", "CLAMP", "LINEAR")
            texture:SetSnapToPixelGrid(false)
            texture:SetTexelSnappingBias(0)
            texture:AddMaskTexture(entry.healthMask)
        end
        for _, texture in ipairs({ entry.barTextWashBack, entry.barTextWashFront }) do
            texture:SetPoint("TOPLEFT", entry.healthHost, "TOPLEFT")
            texture:SetPoint("BOTTOMLEFT", entry.healthHost, "BOTTOMLEFT")
        end
        for _, texture in ipairs({ entry.barTextWashFront, entry.barTextFadeFront }) do
            texture:AddMaskTexture(entry.barArtworkReveal)
            texture:AddMaskTexture(entry.edgeFeather)
        end
    end
    if asset and asset.transparent and not entry.barPaperFront then
        -- Combine the bevel silhouette and the quarter-width paper fade in
        -- one mask, retaining the native three-mask limit on foregrounds.
        entry.barPaperMask = entry.healthHost:CreateMaskTexture()
        entry.barPaperMask:SetTexture(PAPER_DETAIL_MASK,
            "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        entry.barPaperMask:SetAllPoints(entry.healthHost)
        entry.barPaperMask:SetSnapToPixelGrid(false)
        entry.barPaperMask:SetTexelSnappingBias(0)
        entry.barPaperBack = entry.healthHost:CreateTexture(nil, "BACKGROUND", nil, 3)
        entry.barPaperFront = entry.healthHost:CreateTexture(nil, "ARTWORK", nil, 0)
        for _, texture in ipairs({ entry.barPaperBack, entry.barPaperFront }) do
            texture:SetAllPoints(entry.healthHost)
            texture:SetSnapToPixelGrid(false)
            texture:SetTexelSnappingBias(0)
            texture:AddMaskTexture(entry.barPaperMask)
        end
        entry.barPaperFront:AddMaskTexture(entry.barArtworkReveal)
        entry.barPaperFront:AddMaskTexture(entry.edgeFeather)
        -- Paper grain stays class-tinted; restore the native vertical depth
        -- independently of subject/paper opacity and secret health amounts.
        entry.barPaperDepth = entry.healthHost:CreateTexture(nil, "ARTWORK", nil, -1)
        entry.barPaperDepth:SetTexture(WHITE_TEXTURE, "CLAMP", "CLAMP", "LINEAR")
        entry.barPaperDepth:AddMaskTexture(entry.healthMask)
        entry.barPaperDepth:AddMaskTexture(entry.edgeFeather)
        entry.barPaperDepth:AddMaskTexture(entry.edgeFeatherLeft)
        entry.barPaperDepth:SetGradient("VERTICAL",
            CreateColor(0, 0, 0, .106), CreateColor(0, 0, 0, .012))
        entry.barPaperDepth:SetSnapToPixelGrid(false)
        entry.barPaperDepth:SetTexelSnappingBias(0)
    end
    if asset and asset.transparent and entry.drawsAbsorbs and not entry.barArtworkAbsorbHost then
        CreateAbsorbArtwork(entry)
        entry.paintedBarArtworkAsset = nil
    end
    ApplyArtworkFill(entry)
    private.LayoutBarArtwork(entry, asset)
    ApplyBarArtworkState(entry, entry.presentationStatus == "DEAD")
    entry.healthBackground:SetShown(asset == nil or asset.transparent == true)
    entry.healthBackgroundCap:SetShown(asset == nil or asset.transparent == true)
    entry.paintedHealthAlpha = nil
end

local function ApplyArt(entry, classToken, artFamily, artShape, classArtType, height)
    local texture, left, right, top, bottom, customArt = private.ResolveTargetArt(classToken, artFamily)
    local fullArt = classArtType == "icon" and artFamily == "fullArt"
    local asset = (classArtType == "artwork" or fullArt) and private.ResolveTargetBarArtwork(classToken, artFamily) or nil
    local cached = entry.artAppearance
    -- Fixed class art and validated appearance inputs only.
    local same = cached and cached.texture == texture
        and cached.left == left and cached.right == right and cached.top == top and cached.bottom == bottom
        and cached.family == artFamily and cached.shape == artShape and cached.kind == classArtType
        and cached.custom == customArt and cached.asset == asset
        and cached.width == entry.appliedWidth and cached.height == height
        and cached.media == entry.healthTextureMedia and cached.absorbs == entry.drawsAbsorbs
    if not same then
        local artworkChanged = (entry.classArtType == "artwork") ~= (classArtType == "artwork")
        local besideObjective = fullArt or classArtType == "artwork"
            and (artFamily == "characterBar" or artFamily == "iconBar")
        local teamAnchorChanged = entry.teamBesideObjective ~= besideObjective
        entry.classArtType = classArtType
        entry.teamBesideObjective = besideObjective
        if artworkChanged or teamAnchorChanged then private.LayoutTargetsTeam(entry, height) end
        entry.hideClassArt = classArtType ~= "icon"
        ApplyBarArtwork(entry, asset)
        entry.customArt = customArt
        SkinShape(entry, "artRound", entry.artMask, entry.artFrame, entry.artHost, artShape)
        entry.artTexture:SetTexture(texture, "CLAMP", "CLAMP",
            artFamily == "legacy" and "TRILINEAR" or "LINEAR")
        entry.artTexture:SetSnapToPixelGrid(false)
        entry.artTexture:SetTexelSnappingBias(0)
        entry.paintedArtAlpha, entry.paintedArtDead = nil, nil
        entry.artTexture:SetTexCoord(left, right, top, bottom)
        entry.artHost:SetShown(not entry.hideClassArt)
        entry.artAppearance = {texture=texture,left=left,right=right,top=top,bottom=bottom,
            family=artFamily,shape=artShape,kind=classArtType,custom=customArt,asset=asset,
            width=entry.appliedWidth,height=height,media=entry.healthTextureMedia,absorbs=entry.drawsAbsorbs}
    end
end

function private.LayoutDeadMarker(entry, height)
    local deadSize = math.max(1, height)
    entry.deadTexture:SetSize(deadSize, deadSize)
    FitSkinFrame(entry.deadRound == true, entry.deadFrame, entry.deadTexture)
    entry.deadTexture:ClearAllPoints()
    -- Battleground Targets Forever: the death icon shares the objective
    -- icon's slot, including its X/Y offset.
    entry.deadTexture:SetPoint("CENTER", entry.objectiveTexture, "CENTER", 0, 0)
    entry.deadGlow:SetSize(
        deadSize * OBJECTIVE_RAY_SCALE, deadSize * OBJECTIVE_RAY_SCALE)
    for _, flare in ipairs(private.LightShowFlares(entry, "dead")) do
        flare.texture:SetSize(deadSize * OBJECTIVE_RAY_SCALE, deadSize * OBJECTIVE_RAY_SCALE)
    end
    entry.deadGlow:ClearAllPoints()
    entry.deadGlow:SetPoint("CENTER", entry.deadTexture, "CENTER", 0, 0)
end

local function ApplyStatus(entry, status)
    local height = entry.appliedHeight
    local objectiveArtFamily = entry.objectiveArtFamily
    local priorStatus = entry.presentationStatus
    local dead = status == "DEAD"
    entry.presentationStatus = status
    if dead then
        local legacyObjective = objectiveArtFamily == "legacy"
        entry.objectiveArtFamily = objectiveArtFamily
        SkinShape(entry, "deadRound", entry.deadMask, entry.deadFrame, entry.deadTexture, entry.objectiveArtShape)
        if objectiveArtFamily == "paper" then
            entry.deadTexture:SetTexture(PAPER_DEAD_TEXTURE, "CLAMP", "CLAMP", "LINEAR")
            entry.deadTexture:SetSnapToPixelGrid(false)
            entry.deadTexture:SetTexelSnappingBias(0)
        else
            entry.deadTexture:SetTexture(
                legacyObjective and LEGACY_DEAD_TEXTURE or DEAD_TEXTURE)
        end
        entry.deadTexture:SetTexCoord(
            legacyObjective and 0.07 or 0,
            legacyObjective and 0.93 or 1,
            legacyObjective and 0.07 or 0,
            legacyObjective and 0.93 or 1)
        private.LayoutDeadMarker(entry, height)
        if entry.authored then
            -- A fixed dead specimen is a render state, not an observed death
            -- transition. No native drain or respawn timeline is synthesized.
            entry.deathDrainAt = nil
            private.NativeDeathDrainStop(entry)
            SetDeadMarkerShown(entry, not entry.hasObjective)
        elseif priorStatus ~= "DEAD" then
            entry.deathDrainAt = true
            SetDeadMarkerShown(entry, false)
            private.NativeDeathDrain(entry, function()
                entry.deathDrainAt = nil
                SetDeadMarkerShown(entry, entry.presentationStatus == "DEAD" and not entry.hasObjective)
            end)
        elseif not entry.deathDrainAt then
            SetDeadMarkerShown(entry, not entry.hasObjective)
        end
    else
        entry.deathDrainAt = nil
        private.NativeDeathDrainStop(entry)
        entry.healthGhost:Hide()
        SetDeadMarkerShown(entry, false)
    end
end

function private.ApplyTargetsStatus(surfaceSlotID, status)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then error("BlitzBetaTargetsBeta: status host/slot mismatch", 2) end
    ApplyStatus(entry, status)
    ApplyCompositeVisual(entry, 1)

end

function private.LayoutTargetsPresentation(entry, style, applyMedia, widthOnly, width, height)
    width, height = width or style.width, height or style.height
    local nameTextSize = style.nameSize
    local showPower, showAbsorb = style.power, style.absorbs
    entry.powerWanted = showPower
    local classArtType, artFamily = style.kind, style.family
    local fontMedia, textureMedia = style.font, style.texture
    local labelAlignment, roleIconMode = style.alignment, style.roleIcon
    local displayName = entry.displayName
    if widthOnly then
        local left = labelAlignment == "left" or classArtType == "artwork"
            or (classArtType == "icon" and artFamily == "fullArt")
        local nameWidth = left and math.max(1, width - entry.appliedLabelX - height - 12) or width - 8
        entry.nameText:SetWidth(nameWidth)
        entry.absorbHost:SetWidth(width)
        entry.absorbFill:SetSize(width, height)
        if showPower then entry.powerHost:SetSize(width, height * POWER_HEIGHT_RATIO) end
        return
    end
    local powerHeight = height * POWER_HEIGHT_RATIO
    local textArea = showPower and height - powerHeight or height
    local textLift = showPower and powerHeight / 2 or 0
    entry.nameText:SetTextColor(1, 1, 1, 1)
    entry.nameText:SetWidth(width - 8)
    entry.nameText:SetHeight(height)
    if applyMedia then
        if not private.PlanTargetsMaterials(entry,textureMedia)then return end
        entry.paintedHealthAlpha=nil
    end
    -- Middle preserves the full icon-and-bar composition's centre. Left
    -- uses the tested inset inside the health bar, clear of a role badge.
    local leftAligned = labelAlignment == "left" or classArtType == "artwork"
        or (classArtType == "icon" and artFamily == "fullArt")
    local labelAnchor = leftAligned and "LEFT" or "CENTER"
    -- Battleground Targets Forever: Middle centres the name on the bar itself.
    local labelX = 0
    if leftAligned then
        labelX = 8
        if roleIconMode == "small" or roleIconMode == "large" then
            labelX = math.max(labelX, height * .1 + height * (roleIconMode == "large" and .6 or .4) + math.max(3, height * .08))
        end
        -- Keep names clear of the role badge and the objective/death slot.
        local textWidth = math.max(1, width - labelX - height - 12)
        entry.nameText:SetWidth(textWidth)
    end
    entry.nameText:SetJustifyH(labelAnchor)
    entry.appliedLabelX, entry.appliedNameTextSize = labelX, nameTextSize
    entry.appliedTextArea, entry.appliedTextLift = textArea, textLift

    entry.nameText:ClearAllPoints()
    entry.nameText:SetPoint(labelAnchor, entry.textHost, labelAnchor, labelX, textLift)
    RefreshCardGlow(entry)
    entry.absorbHost:SetWidth(width)
    entry.absorbEdge:SetSize(height * 0.5, height)
    entry.absorbFill:SetSize(width, height)
    entry.absorbArtHost:SetShown(showAbsorb)
    if showPower then
        entry.powerHost:ClearAllPoints()
        entry.powerHost:SetPoint(
            "BOTTOMLEFT", entry.overlayHost, "BOTTOMLEFT", 0, 0)
        entry.powerHost:SetSize(width, powerHeight)
        entry.powerHost:SetShown(entry.powerKnown == true)
    else
        entry.powerHost:Hide()
    end
    local objectiveSize = math.max(1, height)
    entry.objectiveSize = objectiveSize
    entry.objectiveTexture:SetSize(objectiveSize, objectiveSize)
    FitSkinFrame(entry.objectiveRound == true, entry.objectiveFrame, entry.objectiveTexture)
    entry.objectiveTexture:ClearAllPoints()
    entry.objectiveTexture:SetPoint(
        "RIGHT", entry.overlayHost, "RIGHT", -6 + (entry.objectiveOffsetX or 0), entry.objectiveOffsetY or 0)
    entry.objectiveGlow:SetSize(
        objectiveSize * OBJECTIVE_RAY_SCALE,
        objectiveSize * OBJECTIVE_RAY_SCALE)
    for _, flare in ipairs(private.LightShowFlares(entry, "objective")) do
        flare.texture:SetSize(objectiveSize * OBJECTIVE_RAY_SCALE, objectiveSize * OBJECTIVE_RAY_SCALE)
    end
    entry.presentationPowerShown = showPower
end

function private.ApplyTargetsPresentation(
    surfaceSlotID, fullName, classToken, red, green, blue, width, height,
    nameTextSize, artFamily, artShape, classArtType, showPower, status,
    fontMedia, textureMedia, objectiveArtFamily, objectiveArtShape, showAbsorb, roleIconMode,
    labelAlignment)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then
        error("BlitzBetaTargetsBeta: presentation host/slot mismatch", 2)
    end
    local displayName = fullName
    local operation={};entry.presentationTextOperation=operation
    entry.pool.bindingTextOperation=nil
    if entry.pool.previewCanvas and entry.pool.previewCanvas._blitzPreviewSuspended then
        RetireEntryPresentation(entry)
        return
    end
    local nameChanged = entry.displayName ~= displayName
    local style = entry.presentationStyle
    -- Dragging changes geometry, while the default font/texture recipe stays
    -- the same. Avoid re-installing those resources on every detail pass of
    -- every visible card (up to eighty in an epic BG test).
    local reuseResizeMedia=entry.pool and entry.pool.resizeView and style and not nameChanged
        and fontMedia=="default" and textureMedia=="default"
        and style.font==fontMedia and style.texture==textureMedia
        and style.nameSize==nameTextSize
    -- Resource availability is event-owned; unchanged row data does not reload media.
    local styleChanged = not style or style.width ~= width or style.height ~= height
        or style.nameSize ~= nameTextSize
        or style.family ~= artFamily or style.kind ~= classArtType or style.power ~= showPower
        or style.font ~= fontMedia or style.texture ~= textureMedia or style.roleIcon ~= roleIconMode
        or style.alignment ~= labelAlignment or style.objectiveFamily ~= objectiveArtFamily
        or style.objectiveShape ~= objectiveArtShape or style.absorbs ~= showAbsorb
    if entry.fullName~=fullName then private.TargetsText:Retire(entry,"name")end
    if entry.presentationTextOperation~=operation then return end
    entry.fullName = fullName
    entry.displayName = displayName
    local _,fontStatus=private.TargetsText:Paint(entry,"name",entry.nameText,
        displayName,fontMedia,displayName,nameTextSize,"")
    if fontStatus=="cancelled"or entry.presentationTextOperation~=operation then return end
    if entry.classToken ~= classToken then
        entry.appliedTroughState = nil
    end
    entry.classToken = classToken
    entry.classRed = red
    entry.classGreen = green
    entry.classBlue = blue
    entry.healthTextureMedia = textureMedia
    entry.drawsAbsorbs = showAbsorb == true
    entry.absorbFill:SetVertexColor(red, green, blue)
    local absorbAlpha = entry.absorbEdge:GetAlpha()
    entry.absorbEdge:SetVertexColor(red, green, blue)
    entry.absorbEdge:SetAlpha(absorbAlpha)
    ApplyArt(entry, classToken, artFamily, artShape, classArtType, height)
    if styleChanged then
        local nextStyle = {width=width,height=height,nameSize=nameTextSize,
            family=artFamily,kind=classArtType,power=showPower,font=fontMedia,texture=textureMedia,
            roleIcon=roleIconMode,alignment=labelAlignment,objectiveFamily=objectiveArtFamily,
            objectiveShape=objectiveArtShape,absorbs=showAbsorb}
        private.LayoutTargetsPresentation(entry, nextStyle, not reuseResizeMedia)
        entry.presentationStyle = nextStyle
    end
    entry.presentationWidth, entry.presentationHeight = width, height
    entry.objectiveArtFamily, entry.objectiveArtShape = objectiveArtFamily, objectiveArtShape
    ApplyStatus(entry, status)
    ApplyCompositeVisual(entry, 1)

end

-- Battleground Targets Forever: switches one bar between its own look and the
-- raid-frame look.
function private.ApplyTargetsRaidLook(surfaceSlotID, on)
    local entry = poolBySlot[surfaceSlotID]
    if entry then TargetsLook.ApplyRaidLook(entry, on) end
end

-- Battleground Targets Forever: objective icon offset from its right-edge slot.
function private.SetTargetsObjectiveOffset(surfaceSlotID, x, y)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then return end
    x = (not issecretvalue(x) and type(x) == "number") and x or 0
    y = (not issecretvalue(y) and type(y) == "number") and y or 0
    if entry.objectiveOffsetX == x and entry.objectiveOffsetY == y then return end
    entry.objectiveOffsetX, entry.objectiveOffsetY = x, y
    entry.objectiveTexture:ClearAllPoints()
    entry.objectiveTexture:SetPoint("RIGHT", entry.overlayHost, "RIGHT", -6 + x, y)
    if entry.appliedHeight and entry.teamDiamonds then private.LayoutTargetsTeam(entry, entry.appliedHeight) end
end

-- Battleground Targets Forever: an independent class/CC icon (duels). Nil
-- size follows the bar height, as everywhere else.
function private.SetTargetsClassIcon(surfaceSlotID, size, x, y)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then return end
    size = (not issecretvalue(size) and type(size) == "number" and size > 0) and size or nil
    x = (not issecretvalue(x) and type(x) == "number") and x or 0
    y = (not issecretvalue(y) and type(y) == "number") and y or 0
    if entry.classIconSize == size and (entry.classIconOffsetX or 0) == x and (entry.classIconOffsetY or 0) == y then return end
    entry.classIconSize, entry.classIconOffsetX, entry.classIconOffsetY = size, x, y
    entry.artHost:ClearAllPoints()
    entry.artHost:SetPoint("RIGHT", entry.overlayHost, "LEFT", -4 + x, y)
    local artSize = size or entry.appliedHeight
    if artSize then
        entry.artHost:SetSize(artSize, artSize)
        FitSkinFrame(entry.artRound == true, entry.artFrame, entry.artHost)
    end
end

function private.SetTargetsSelectionHidden(surfaceSlotID, hidden)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then return end
    hidden = hidden == true
    if entry.noSelection == hidden then return end
    entry.noSelection = hidden
    if entry.selectionFrame then private.TargetSelection:Refresh(entry) end
end

-- A held size adjustment changes layout only. Ordinary data events still
-- paint immediately through their normal paths, including during a drag.
function private.ResizeTargetsPresentation(surfaceSlotID)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then error("BlitzBetaTargetsBeta: resize host/slot mismatch", 2) end
    local style = entry.presentationStyle
    if not style then return end
    local width, height = entry.appliedWidth, entry.appliedHeight
    local heightChanged = style.height ~= height
    if style.width == width and not heightChanged then return end
    private.LayoutTargetsPresentation(entry, style, false, not heightChanged, width, height)
    style.width, style.height = width, height
    if entry.barArtworkAsset then private.LayoutBarArtwork(entry, entry.barArtworkAsset) end
    if entry.artAppearance then entry.artAppearance.width, entry.artAppearance.height = width, height end
    if heightChanged then
        if entry.presentationStatus == "DEAD" then private.LayoutDeadMarker(entry, height) end
        private.LayoutTargetsRespawn(entry)
    end
    entry.presentationWidth, entry.presentationHeight = width, height
end

-- @hot
function private.ClearTargetsPresentation(surfaceSlotID, preserveStyle)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then
        error("BlitzBetaTargetsBeta: presentation host/slot mismatch", 2)
    end
    local operation={};entry.presentationTextOperation=operation
    entry.objectiveTextOperation,entry.teamTextOperation=nil,nil
    RetireEntryPresentation(entry)
    if entry.presentationTextOperation~=operation then return end
    entry.nameText:SetText("")
    if not preserveStyle then
        ApplyBarArtwork(entry, nil)
        entry.artAppearance, entry.presentationStyle = nil, nil
    end
    SetDeadMarkerShown(entry, false)
    entry.hasObjective = nil
    entry.healthGhost:Hide()
    entry.targeted = nil
    Feedback:Reset(entry.cardMotion)

    PaintCardLight(entry)
    ResetPingFeedback(entry)

    RefreshCardGlow(entry)
    ApplyCardFeedback(entry)
    private.NativeDeathDrainStop(entry)
    -- Not the load-in fade: the bars layer owns it and puts a released bar
    -- back at rest itself.
    entry.deathDrainAt = nil
    entry.healthKnown, entry.powerKnown = false, false
    entry.healthHost:Hide()
    entry.powerHost:Hide()

    entry.rangePaintGeneration = (entry.rangePaintGeneration or 0) + 1
    entry.abilityRangeSecret, entry.abilityInRange, entry.abilityRangeOpacity = false, nil, nil
    entry.paintedBackdropAlpha, entry.paintedContentAlpha, entry.paintedStackAlpha = nil, nil, nil
    entry.rangeAlpha = 1
    -- Clearing is a paint invalidation, including same-class reassignment.
    -- ApplyCompositeVisual below remains the sole colour writer.
    entry.appliedTroughState = nil
    -- Reassignment invalidates observations. Effects restore this player's own
    -- cache or show the unknown enemy-health placeholder; unobserved power hides.
    entry.absorbHost:SetMinMaxValues(0, 1)
    entry.absorbHost:SetValue(0)
    entry.absorbEdge:SetAlpha(0)
    entry.absorbFill:SetAlpha(0)
    if entry.barArtworkAbsorbHost then entry.barArtworkAbsorbHost:SetAlpha(0) end
    entry.objectiveTexture:Hide()
    entry.objectiveFrame:Hide()
    entry.objectiveGlow:Hide()
    private.NativeLightShow(entry, "objective", nil, nil, false)
    if entry.objectiveGlowAnimation
       and entry.objectiveGlowAnimation:IsPlaying() then
        entry.objectiveGlowAnimation:Stop()
    end
    entry.objectiveStackText:Hide()
    entry.objectiveStackBack:Hide()
    entry.respawnDeadline = nil
    entry.authoredRespawnText = nil
    entry.respawnClock:Clear()
    entry.deadTimerBack:Hide()
    entry.deadTimerText:Hide()
    for index = 1, 9 do entry.teamDiamonds[index]:Hide() end
    entry.teamOverflow:Hide()
    entry.presentationStatus = nil
    ApplyCompositeVisual(entry, 1)
end

-- One synchronous native paint intent. Existing TargetsText owns font/text
-- readiness; this guard only fences its caller's native continuation/cleanup.
local function CounterPaint(entry,field,kind,region,back,paint)
    local operation={};entry[field]=operation
    local assignment=entry.presentationTextOperation
    local function Current()
        return entry[field]==operation and entry.presentationTextOperation==assignment
    end
    local function Call(fn,...)
        if not Current()then return false end
        local a,b,c=fn(...)
        return Current(),a,b,c
    end
    local function Write(object,method,...)
        if not Current()then return false end
        local fn=object[method]
        if not Current()then return false end
        return Call(fn,object,...)
    end
    local cause = paint(Current, Call, Write)

    return Current()and cause~=false
end

-- @hot
local function ApplyObjective(entry, classification, stacks, textSize, objectiveArtFamily, objectiveArtShape)
    assert(not issecretvalue(classification)and not issecretvalue(stacks),
        "BlitzFramesTwoForeverBeta: public objective model recipe required")
    local stackText
    if classification~=nil and stacks~=nil then
        assert(not issecretvalue(stacks)and type(stacks)=="number"and stacks==stacks
            and stacks>=0 and stacks<math.huge and stacks%1==0,
            "BlitzFramesTwo Beta: public objective model count required")
        stackText=tostring(stacks)
    end
    return CounterPaint(entry,"objectiveTextOperation","objectiveStack",entry.objectiveStackText,entry.objectiveStackBack,
        function(Current,Call,Write)
        entry.hasObjective=classification~=nil
        if classification~=nil then
            local legacyObjective=objectiveArtFamily=="legacy"
            if not Call(SkinShape,entry,"objectiveRound",entry.objectiveMask,entry.objectiveFrame,entry.objectiveTexture,objectiveArtShape)then return end
            assert(not issecretvalue(objectiveArtFamily)and type(objectiveArtFamily)=="string",
                "BlitzFramesTwoForeverBeta: public objective family required")
            local family=assert(OBJECTIVE_FAMILIES[objectiveArtFamily],"BlitzFramesTwoForeverBeta: unknown objective family")
            local texture=assert(family[classification],"BlitzFramesTwoForeverBeta: required objective art unavailable")
            if not Write(entry.objectiveTexture,"SetTexture",texture,"CLAMP","CLAMP",objectiveArtFamily=="paper"and"LINEAR"or"TRILINEAR")then return end
            if not Write(entry.objectiveTexture,"SetSnapToPixelGrid",false)then return end
            if not Write(entry.objectiveTexture,"SetTexelSnappingBias",0)then return end
            local glowColour=assert(OBJECTIVE_GLOW_COLOUR[classification],"BlitzFramesTwoForeverBeta: required objective glow unavailable")
            local red,green,blue=glowColour[1],glowColour[2],glowColour[3]
            if not Write(entry.objectiveGlow,"SetVertexColor",red,green,blue,1)then return end
            local valid,flares=Call(private.LightShowFlares,entry,"objective")
            if not valid then return end
            for _,flare in ipairs(flares)do
                if not Write(flare.texture,"SetVertexColor",red,green,blue,1)then return end
            end
            if not Write(entry.objectiveTexture,"SetTexCoord",legacyObjective and .07 or 0,legacyObjective and .93 or 1,legacyObjective and .07 or 0,legacyObjective and .93 or 1)then return end
            if stackText~=nil then
                local stackSize=math.max(8,textSize)
                local valid,ready,status=Call(private.TargetsText.Paint,private.TargetsText,entry,"objectiveStack",entry.objectiveStackText,stackText,"default",nil,stackSize,"OUTLINE")
                if not valid then return end
                assert(not issecretvalue(ready)and type(ready)=="boolean"and not issecretvalue(status)
                    and(status=="ready"or status=="pending"or status=="failed"or status=="cancelled"),
                    "BlitzFramesTwo Beta: canonical counter font receipt required")
                if status=="cancelled"then return false end
                if status=="failed"then
                    -- Required failure was already raised by the canonical
                    -- next-turn owner. Keep its failed cache, never retry it.
                    if not Write(entry.objectiveStackText,"Hide")then return end
                    if not Write(entry.objectiveStackBack,"Hide")then return end
                else
                    if not Write(entry.objectiveStackBack,"SetSize",stackSize*2.20,stackSize*2.20)then return end
                    if not Write(entry.objectiveStackBack,"Show")then return end
                    if not Write(entry.objectiveStackText,"Show")then return end
                end
            else
                if not Call(private.TargetsText.Cancel,private.TargetsText,entry,"objectiveStack",entry.objectiveStackText)then return end
                if not Write(entry.objectiveStackText,"SetText","")then return end
                if not Write(entry.objectiveStackText,"Hide")then return end
                if not Write(entry.objectiveStackBack,"Hide")then return end
            end
            if not Write(entry.objectiveTexture,"Show")then return end
            if not Write(entry.objectiveFrame,"Show")then return end
            if not Write(entry.objectiveGlow,"Show")then return end
            if not Call(private.NativeLightShow,entry,"objective",entry.objectiveTexture,entry.objectiveGlow,true)then return end
            if entry.objectiveGlowAnimation then
                local valid,playing=Write(entry.objectiveGlowAnimation,"IsPlaying")
                if not valid then return end
                if not playing then Write(entry.objectiveGlowAnimation,"Play")end
            end
        else
            if not Call(private.TargetsText.Cancel,private.TargetsText,entry,"objectiveStack",entry.objectiveStackText)then return end
            if not Write(entry.objectiveStackText,"SetText","")then return end
            if not Write(entry.objectiveStackText,"Hide")then return end
            if not Write(entry.objectiveStackBack,"Hide")then return end
            if not Write(entry.objectiveTexture,"Hide")then return end
            if not Write(entry.objectiveFrame,"Hide")then return end
            if not Write(entry.objectiveGlow,"Hide")then return end
            if not Call(private.NativeLightShow,entry,"objective",nil,nil,false)then return end
            if entry.objectiveGlowAnimation then
                local valid,playing=Write(entry.objectiveGlowAnimation,"IsPlaying")
                if not valid then return end
                if playing then Write(entry.objectiveGlowAnimation,"Stop")end
            end
        end
        Call(SetDeadMarkerShown,entry,entry.presentationStatus=="DEAD"
            and not entry.deathDrainAt and not entry.hasObjective)
    end)
end

function private.LayoutTargetsRespawn(entry)
    if entry.authored then
        if entry.authoredRespawnText == nil then return end
    elseif entry.respawnDeadline == nil then return end
    entry.deadTimerText:ClearAllPoints()
    if entry.hasObjective then
        entry.deadTimerText:SetPoint("CENTER", entry.objectiveTexture, "CENTER", 0, 0)
    elseif entry.deadTexture:IsShown() then
        entry.deadTimerText:SetPoint("CENTER", entry.deadTexture, "CENTER", 0, 0)
    else
        entry.deadTimerText:SetPoint("CENTER", entry.objectiveTexture, "CENTER", 0, 0)
    end
end

local function ApplyRespawn(entry, respawnDeadline, textSize)
    assert(not issecretvalue(respawnDeadline)
        and (respawnDeadline == nil or (type(respawnDeadline) == "table"
            and getmetatable(respawnDeadline) == nil)),
        "BlitzFramesTwoBeta: respawn requires the owned public deadline descriptor")
    if respawnDeadline ~= nil then
        entry.respawnClock:Start(respawnDeadline.expiresAt, respawnDeadline.duration)
        entry.respawnDeadline = respawnDeadline
        local timerSize = math.max(8, textSize)
        BlitzBetaCore.Media:ApplyBuiltinFont(entry.deadTimerText, timerSize, true)
        private.LayoutTargetsRespawn(entry)
        entry.deadTimerBack:SetSize(timerSize * 2.20, timerSize * 2.20)
        entry.deadTimerBack:SetAlpha(0.85)
        entry.deadTimerBack:ClearAllPoints()
        entry.deadTimerBack:SetPoint(
            "CENTER", entry.deadTimerText, "CENTER", 0, 0)
        entry.deadTimerBack:Show()
        entry.deadTimerText:Show()
    else
        entry.respawnDeadline = nil
        entry.respawnClock:Clear()
        entry.deadTimerBack:Hide()
        entry.deadTimerText:Hide()
    end
end

local function ApplyTeam(entry,teamRow,textSize,teamMode)
    return CounterPaint(entry,"teamTextOperation","teamOverflow",entry.teamOverflow,nil,function(Current,Call,Write)
        teamMode=teamMode or "small"
        if teamMode=="none"then teamRow=nil end
        if entry.teamTargetingMode~=teamMode then
            entry.teamTargetingMode=teamMode
            if not Call(private.LayoutTargetsTeam,entry,entry.appliedHeight)then return end
        end
        local shown=0
        for index=1,9 do
            local classToken=teamMode~="none"and index<=entry.teamCapacity and teamRow and teamRow[TEAM_FIELDS[index]]
            local diamond=entry.teamDiamonds[index]
            local colour=classToken and TEAM_COLOUR[classToken]
            if colour then
                if not Write(diamond,"SetVertexColor",colour[1],colour[2],colour[3],1)then return end
                if not Write(diamond,"Show")then return end
                shown=shown+1
            elseif not Write(diamond,"Hide")then return end
        end
        local extra=(teamRow and teamRow.total or shown)-shown
        if extra>0 then
            local valid,ready,status=Call(private.TargetsText.Paint,private.TargetsText,entry,"teamOverflow",entry.teamOverflow,"+"..extra,"default",nil,math.max(7,textSize-2),"")
            if not valid then return end
            assert(not issecretvalue(ready)and type(ready)=="boolean"and not issecretvalue(status)
                and(status=="ready"or status=="pending"or status=="failed"or status=="cancelled"),
                "BlitzFramesTwo Beta: canonical counter font receipt required")
            if status=="cancelled"then return false end
            if status=="failed"then
                Write(entry.teamOverflow,"Hide")
                return
            end
            Write(entry.teamOverflow,"Show")
        else
            if not Call(private.TargetsText.Cancel,private.TargetsText,entry,"teamOverflow",entry.teamOverflow)then return end
            if not Write(entry.teamOverflow,"SetText","")then return end
            Write(entry.teamOverflow,"Hide")
        end
    end)
end

function private.ApplyTargetsObjective(surfaceSlotID, classification, stacks, textSize, objectiveArtFamily,
        objectiveArtShape)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then error("BlitzBetaTargetsBeta: objective host/slot mismatch", 2) end
    if not ApplyObjective(entry, classification, stacks, textSize, objectiveArtFamily, objectiveArtShape)then return end
    -- The timer anchors to the objective when there is one.
    if entry.authored then
        private.ApplyTargetsAuthoredRespawn(surfaceSlotID, entry.authoredRespawnText, textSize)
    else
        ApplyRespawn(entry, entry.respawnDeadline, textSize)
    end
    ApplyCompositeVisual(entry, 1)
end

function private.ApplyTargetsRespawn(surfaceSlotID, respawnDeadline, textSize)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then error("BlitzBetaTargetsBeta: respawn host/slot mismatch", 2) end
    ApplyRespawn(entry, respawnDeadline, textSize)
end

function private.ApplyTargetsTeam(surfaceSlotID, teamRow, textSize, teamMode)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then error("BlitzBetaTargetsBeta: team host/slot mismatch", 2) end
    if not ApplyTeam(entry, teamRow, textSize, teamMode)then return end
end

function private.ApplyTargetsRange(surfaceSlotID, outOfRange, rangeOpacity, observed, inRange)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then error("BlitzBetaTargetsBeta: range host/slot mismatch", 2) end
    PaintRange(entry, outOfRange, rangeOpacity, observed, inRange)

end

-- Spell observations only change range alpha; feedback owns its finite jobs.
function private.ApplyTargetsAbilityRange(surfaceSlotID, outOfRange, rangeOpacity, observed, inRange)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then error("BlitzBetaTargetsBeta: ability range host/slot mismatch", 2) end
    PaintRange(entry, outOfRange, rangeOpacity, observed, inRange)
end

function private.ApplyTargetsIntelligence(
    surfaceSlotID, classification, stacks, teamRow,
    outOfRange, rangeOpacity, textSize, respawnDeadline, fontMedia,
    objectiveArtFamily, objectiveArtShape, teamMode, observed, inRange)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then
        error("BlitzBetaTargetsBeta: intelligence host/slot mismatch", 2)
    end
    if not ApplyObjective(entry, classification, stacks, textSize, objectiveArtFamily, objectiveArtShape)then return end
    ApplyRespawn(entry, respawnDeadline, textSize)
    if not ApplyTeam(entry, teamRow, textSize, teamMode)then return end
    PaintRange(entry, outOfRange, rangeOpacity, observed, inRange)

end

function private.ApplyTargetsHeadings(
    domainID, enemyCount, friendlyCount, enemyShown, friendlyShown,
    enemyTextSize, friendlyTextSize)
    local pool = poolByDomain[domainID]
    if not pool then return end
    local operation={};pool.headingTextOperation=operation;pool.bindingTextOperation=nil
    if pool.previewCanvas and pool.previewCanvas._blitzPreviewSuspended then
        private.TargetsText:Retire(pool,"heading")
        return
    end
    local role = pool.previewCanvas and pool.previewCanvas._blitzPreviewRole
    local showEnemy = enemyShown and role ~= "friendly"
    local showFriendly = friendlyShown and role ~= "enemy"
    if pool.previewCanvas and pool.previewCanvas._blitzHideHeading then
        showEnemy,showFriendly=false,false
    end
    if not showEnemy then private.TargetsText:Cancel(pool,"heading",pool.enemyHeadingText)end
    if pool.headingTextOperation~=operation then return end
    if not showFriendly then private.TargetsText:Cancel(pool,"heading",pool.friendlyHeadingText)end
    if pool.headingTextOperation~=operation then return end
    PositionRoleHeading(pool.enemyHeading, enemyCount)
    PositionRoleHeading(pool.friendlyHeading, friendlyCount)
    local mini = pool.columnMiniature
    if mini then
        local enemy = mini.role == "enemy"
        mini:SetShown((enemy and enemyCount or friendlyCount) > 0)
        local first = pool.entries[enemy and 1 or ROLE_CAPACITY + 1]
        local texture = first.healthHost:GetStatusBarTexture():GetTexture()
        if mini.texture ~= texture then
            for index = 1, 40 do mini.bars[index]:SetTexture(texture) end
            mini.texture = texture
        end
    end
    LayoutRoleShade(pool, "enemy", enemyCount)
    LayoutRoleShade(pool, "friendly", friendlyCount)
    if pool.enemyMoveNote then
        pool.moveNoteEnemies, pool.moveNoteFriendlies = enemyCount, friendlyCount
        pool.enemyMoveNote:SetShown(pool.moveNotesWanted and enemyCount > 0)
        pool.friendlyMoveNote:SetShown(pool.moveNotesWanted and friendlyCount > 0)
        private.RefreshTargetsTestSizers(pool,private.Bars:ViewOfPool(pool) or pool.sizeView)
    end
    if not showEnemy and not showFriendly then
        pool.enemyHeading:Hide()
        pool.friendlyHeading:Hide()
        return
    end
    -- Headings share the roster's confirmed faction, including test scenes.
    local faction
    if pool.authored then faction = pool.authoredFaction
    else faction = BlitzBetaCore.Map.playerFaction end
    local friendlyLabel
    local enemyLabel
    if faction == 0 then
        friendlyLabel = FACTION_HORDE or "Horde"
        enemyLabel = FACTION_ALLIANCE or "Alliance"
    elseif faction == 1 then
        friendlyLabel = FACTION_ALLIANCE or "Alliance"
        enemyLabel = FACTION_HORDE or "Horde"
    else
        friendlyLabel = FRIENDLY or "Friendly"
        enemyLabel = ENEMY or "Enemy"
    end
    LayoutHeading(pool.enemyHeading, enemyTextSize)
    LayoutHeading(pool.friendlyHeading, friendlyTextSize)
    local locale = GetLocale()
    local separator = (locale == "ruRU" or locale == "zhCN"
        or locale == "zhTW" or locale == "koKR") and "-" or "·"
    local selected=BlitzBetaCore.Settings:Get("core.shared.media.font")
    if showEnemy then
        local _,fontStatus=private.TargetsText:Paint(pool,"heading",pool.enemyHeadingText,
            enemyLabel .. " " .. separator .. " |cffd9a838" .. enemyCount .. "|r",
            selected,nil,enemyTextSize,"")
        if fontStatus=="cancelled"or pool.headingTextOperation~=operation then return end
    end
    if showFriendly then
        local _,fontStatus=private.TargetsText:Paint(pool,"heading",pool.friendlyHeadingText,
            friendlyLabel .. " " .. separator .. " |cffd9a838" .. friendlyCount .. "|r",
            selected,nil,friendlyTextSize,"")
        if fontStatus=="cancelled"or pool.headingTextOperation~=operation then return end
    end
    pool.enemyHeadingText:SetTextColor(1, 1, 1, 1)
    pool.friendlyHeadingText:SetTextColor(1, 1, 1, 1)
    if showEnemy then pool.enemyHeading:Show()
    else pool.enemyHeading:Hide() end
    if showFriendly then pool.friendlyHeading:Show()
    else pool.friendlyHeading:Hide() end
end

local function ProviderSettings(view)
    local values = view.values
    local prefix = "targets." .. view.venue
    local parentEnabled = values[prefix .. ".enabled"]
    local enemyEnabled = parentEnabled
        and values[prefix .. ".enemy.enabled"]
    local friendlyEnabled = parentEnabled
        and values[prefix .. ".friendly.enabled"]
    local enemyCapacity = enemyEnabled
        and values[prefix .. ".enemy.requestedCapacity"] or 0
    local friendlyCapacity = friendlyEnabled
        and values[prefix .. ".friendly.requestedCapacity"] or 0
    local generation = view.generations["settings." .. prefix]
    local headings = values["targets.common.showHeadings"]
    local enemyHeading = headings and enemyEnabled
        and not values[prefix .. ".enemy.hideFactionInfo"]
    local useEnemy = values[prefix .. ".friendly.useEnemySettings"]
    local friendlyHidden = useEnemy
        and values[prefix .. ".enemy.hideFactionInfo"]
        or values[prefix .. ".friendly.hideFactionInfo"]
    local friendlyHeading = headings and friendlyEnabled
        and not friendlyHidden
    local friendlyTextSize = useEnemy
        and values[prefix .. ".enemy.headingTextSize"]
        or values[prefix .. ".friendly.headingTextSize"]
    return enemyCapacity, friendlyCapacity, generation,
        enemyHeading, friendlyHeading,
        values[prefix .. ".enemy.headingTextSize"],
        friendlyTextSize
end

-- The waiting state belongs to each committed empty role, not to gates.
-- A populated enemy column may coexist with a still-empty friendly column.
function private.ApplyTargetsWaiting(domainID, view, enemyCount, friendlyCount)
    local pool = poolByDomain[domainID]
    if not pool then return end
    local operation={};pool.waitingTextOperation=operation;pool.bindingTextOperation=nil
    if pool.previewCanvas and pool.previewCanvas._blitzPreviewSuspended then
        private.TargetsText:Retire(pool,"waiting")
        return
    end
    local enemyCapacity, friendlyCapacity, _, _, _, enemySize, friendlySize =
        ProviderSettings(view)
    local enemyWaiting = enemyCapacity > 0 and enemyCount == 0
    local friendlyWaiting = friendlyCapacity > 0 and friendlyCount == 0
    if pool.previewCanvas and pool.previewCanvas._blitzPreviewRole then
        enemyWaiting = enemyWaiting and pool.previewCanvas._blitzPreviewRole == "enemy"
        friendlyWaiting = friendlyWaiting and pool.previewCanvas._blitzPreviewRole == "friendly"
    end
    -- Hiding a waiting caption must not also hide a populated role's shade.
    if enemyWaiting then
        LayoutWaitingRole(pool, view, "enemy", true, enemySize)
    else
        private.TargetsText:Cancel(pool,"waiting",pool.enemyWaiting.label)
        if pool.waitingTextOperation~=operation then return end
        pool.enemyWaiting:Hide()
    end
    if pool.waitingTextOperation~=operation then return end
    if friendlyWaiting then
        LayoutWaitingRole(pool, view, "friendly", true, friendlySize)
    else
        private.TargetsText:Cancel(pool,"waiting",pool.friendlyWaiting.label)
        if pool.waitingTextOperation~=operation then return end
        pool.friendlyWaiting:Hide()
    end
    if pool.waitingTextOperation~=operation then return end
    pool.waiting = enemyWaiting or friendlyWaiting
    private.NativeWaitingPulse(pool.enemyWaiting.label, enemyWaiting)
    private.NativeWaitingPulse(pool.friendlyWaiting.label, friendlyWaiting)
end

-- Public authored values are render recipes, never unit observations. These
-- methods accept only the dedicated ordinary pools and invoke no collectors.
function Authored.Number(value, minimum, maximum)
    assert(not issecretvalue(value) and type(value) == "number" and value == value
        and value >= minimum and value <= maximum,
        "BlitzFramesTwoBeta: invalid authored presentation number")
    return value
end

function private.ApplyTargetsAuthoredValues(surfaceSlotID, row, roleMode, drawsAbsorb)
    local entry = assert(poolBySlot[surfaceSlotID], "BlitzFramesTwoBeta: authored value slot missing")
    assert(entry.authored, "BlitzFramesTwoBeta: authored values on a live entry")
    local health = Authored.Number(row.health, 0, 100)
    local power = Authored.Number(row.power, 0, 100)
    entry.healthHost:SetMinMaxValues(0, 100)
    entry.healthHost:SetValue(health, Enum.StatusBarInterpolation.Immediate)
    entry.healthKnown = true
    entry.healthHost:Show()
    local colour = BlitzBetaCore.Vitals:PowerPresentationColour(row.powerType)
    entry.powerHost:SetMinMaxValues(0, 100)
    entry.powerHost:SetValue(power)
    entry.powerHost:SetStatusBarColor(colour[1], colour[2], colour[3], 1)
    entry.powerKnown = true
    entry.powerHost:SetShown(entry.powerWanted == true)
    local alpha, amount = 0, 0
    if drawsAbsorb and row.absorb ~= nil then
        amount = Authored.Number(row.absorb, 0, 100)
        alpha = amount > 0 and 1 or 0
    end
    entry.absorbHost:SetMinMaxValues(0, 100)
    entry.absorbHost:SetValue(amount, Enum.StatusBarInterpolation.Immediate)
    entry.absorbEdge:SetAlpha(alpha)
    entry.absorbFill:SetAlpha(alpha)
    if entry.barArtworkAbsorbHost then entry.barArtworkAbsorbHost:SetAlpha(alpha) end
    if roleMode == "none" then
        if entry.authoredRoleIcon then entry.authoredRoleIcon:Hide() end
    else
        assert(roleMode == "small" or roleMode == "large", "BlitzFramesTwoBeta: invalid authored role mode")
        local flag = Authored.roleFlags[row.role]
        assert(flag, "BlitzFramesTwoBeta: invalid authored role")
        local texture = entry.authoredRoleIcon
        if not texture then
            texture = entry.statusHost:CreateTexture(nil, "OVERLAY", nil, 7)
            texture:SetSnapToPixelGrid(false)
            texture:SetTexelSnappingBias(0)
            texture:SetTexture(SHARED .. "RoleIconsPaper6500.blp", "CLAMP", "CLAMP", "TRILINEAR")
            entry.authoredRoleIcon = texture
        end
        local height = entry.appliedHeight
        local medallion, inset = height * (roleMode == "large" and .60 or .40), height / 10
        texture:SetSize(medallion * 2, medallion * 2)
        texture:ClearAllPoints()
        texture:SetPoint("CENTER", entry.healthHost, "LEFT", inset + medallion / 2, 0)
        texture:SetSpriteSheetCell(1, 1, 16)
        texture:SetSpriteSheetCell(flag, 1, 16)
        texture:Show()
    end
end

-------------------------------------------------------------------------------
-- Battleground Targets Forever: preview of "CC on Class Icon". Random enemies
-- in the preview fall under a random crowd control for its real length, shown
-- over their class icon with the cooldown swipe, then break free again.
-------------------------------------------------------------------------------
local PREVIEW_CC = {
    { icon = "Interface\\Icons\\Spell_Shadow_Possession", duration = 8 },   -- Fear
    { icon = "Interface\\Icons\\Spell_Nature_Polymorph", duration = 8 },    -- Polymorph
    { icon = "Interface\\Icons\\Ability_Rogue_KidneyShot", duration = 5 },  -- Kidney Shot
    { icon = "Interface\\Icons\\Spell_Holy_SealOfMight", duration = 6 },    -- Hammer of Justice
    { icon = "Interface\\Icons\\Ability_Sap", duration = 8 },               -- Sap
    { icon = "Interface\\Icons\\Spell_Frost_FrostNova", duration = 8 },     -- Frost Nova
    { icon = "Interface\\Icons\\Spell_Shadow_DeathCoil", duration = 3 },    -- Death Coil
    { icon = "Interface\\Icons\\Ability_Gouge", duration = 4 },             -- Gouge
}
local previewCC = setmetatable({}, { __mode = "k" })
local previewTicker

local function PreviewCCFrame(entry)
    local frame = entry.previewCC
    if frame then return frame end
    frame = CreateFrame("Frame", nil, entry.artHost)
    frame:EnableMouse(false)
    frame:SetAllPoints(entry.artHost)
    frame:SetFrameLevel(entry.artHost:GetFrameLevel() + 6)
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetAllPoints(frame)
    frame.icon:SetTexCoord(.08, .92, .08, .92)
    frame.mask = frame:CreateMaskTexture()
    frame.mask:SetAllPoints(frame)
    frame.icon:AddMaskTexture(frame.mask)
    frame.cooldown = CreateFrame("Cooldown", nil, frame, "CooldownFrameTemplate")
    frame.cooldown:SetAllPoints(frame)
    frame.cooldown:SetDrawEdge(false)
    frame.cooldown:SetReverse(true)
    frame.cooldown:SetHideCountdownNumbers(false)
    frame.border = frame:CreateTexture(nil, "OVERLAY", nil, 7)
    frame:Hide()
    entry.previewCC = frame
    return frame
end

local function PreviewShape(frame, round)
    if frame.round ~= round then
        frame.round = round
        frame.mask:SetTexture(round and ICON_ROUND_MASK or ICON_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        frame.border:SetTexture(round and ICON_ROUND_FRAME or ICON_FRAME)
        frame.cooldown:SetSwipeTexture(round and ICON_ROUND_MASK or "Interface\\Buttons\\WHITE8X8")
        frame.cooldown:SetUseCircularEdge(round)
    end
    FitSkinFrame(round, frame.border, frame)
end

local function StepPreviewCC()
    local now, any = GetTime(), false
    for entry, state in pairs(previewCC) do
        local frame = entry.previewCC
        if state.enabled and frame then
            any = true
            if now >= state.nextAt then
                if state.showing then
                    state.showing = false
                    frame:Hide()
                    state.nextAt = now + 1 + math.random() * 3
                elseif math.random() < 0.55 then
                    local spell = PREVIEW_CC[math.random(#PREVIEW_CC)]
                    frame.icon:SetTexture(spell.icon)
                    frame.cooldown:SetCooldown(now, spell.duration)
                    frame:Show()
                    state.showing = true
                    state.nextAt = now + spell.duration
                else
                    state.nextAt = now + 1 + math.random() * 2
                end
            end
        end
    end
    if not any and previewTicker then previewTicker:Cancel() previewTicker = nil end
end

function private.ApplyTargetsPreviewCC(surfaceSlotID, enabled)
    local entry = poolBySlot[surfaceSlotID]
    if not entry then return end
    local state = previewCC[entry]
    if not enabled then
        if state then state.enabled, state.showing = false, false end
        if entry.previewCC then entry.previewCC:Hide() end
        return
    end
    local frame = PreviewCCFrame(entry)
    PreviewShape(frame, entry.artRound == true)
    if not state then
        state = { nextAt = GetTime() + math.random() * 2 }
        previewCC[entry] = state
    end
    state.enabled = true
    if not previewTicker then previewTicker = C_Timer.NewTicker(0.25, StepPreviewCC) end
end

function private.ApplyTargetsAuthoredRespawn(surfaceSlotID, text, textSize)
    local entry = assert(poolBySlot[surfaceSlotID], "BlitzFramesTwoBeta: authored respawn slot missing")
    assert(entry.authored and not issecretvalue(text) and (text == nil or text == "17"),
        "BlitzFramesTwoBeta: invalid authored fixed respawn text")
    entry.respawnDeadline = nil
    entry.respawnClock:Clear()
    entry.authoredRespawnText = text
    if text == nil then
        entry.deadTimerText:Hide()
        entry.deadTimerBack:Hide()
        return
    end
    local size = math.max(8, textSize)
    BlitzBetaCore.Media:ApplyBuiltinFont(entry.deadTimerText, size, true)
    entry.deadTimerText:SetText(text)
    private.LayoutTargetsRespawn(entry)
    entry.deadTimerBack:SetSize(size * 2.20, size * 2.20)
    entry.deadTimerBack:SetAlpha(.85)
    entry.deadTimerBack:ClearAllPoints()
    entry.deadTimerBack:SetPoint("CENTER", entry.deadTimerText, "CENTER", 0, 0)
    entry.deadTimerBack:Show()
    entry.deadTimerText:Show()
end

