-- Shared static icon skin; preserve secret texture/atlas passthrough. Workshop A53.
local _, private = ...
-- The icon skin (15% corners, a soft frame with a fading outline), shared
-- with the bars' legacy icons (Targets/Provider.lua); art from
-- Workshop/Icons/make_frame_variants.py --ship.
local FRAME = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\IconSkinFrame.tga"
local MASK = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\IconSkinMask.tga"
local SWIPE = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\CooldownGoldSkin.tga"
-- The Circle art style (author, 2026-09-28, chosen in the lab): the bars'
-- round skin (IconCircleMask, IconCircleFrame drawn 1.5 times the icon, a
-- soft halo reaching past it), a round cooldown swipe (the client does not
-- mask cooldowns) and the borders drawn round. DR's corner marker is clipped
-- by the icon's mask, so on a circle it is a straight-cut tab.
local ROOT = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\"
local SKINS = {
    square = { mask = MASK, frame = FRAME, frameScale = 1, swipe = SWIPE },
    circle = { mask = ROOT .. "IconCircleMask.tga", frame = ROOT .. "IconCircleFrame.tga", frameScale = 1.5,
        swipe = ROOT .. "CooldownGoldCircle.tga" },
}
local function Skin(shape)
    return SKINS[shape] or error("BlitzFramesTwoBeta: unknown plate icon art style " .. tostring(shape), 3)
end

-- Solid uses the selected square and matching circular renders at full
-- strength, neutralising their blue masters for custom/native dispel tint.
-- BlitzGlow retains the five baked colours on native raid dispels, including
-- their white rim. Circle Solid's rim, shading and glow are baked into its
-- one texture; both shapes keep their existing icon and layout bounds.
local BORDER_ROOT = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\PlateBorder"
private.PLATE_BORDER_CANVAS = 1.7
local BLITZ_ROOT = ROOT .. "Blizzard\\User\\AuraBlitzGlow\\"
-- Full 128px artwork plus authored mip levels: the GPU blends downsampled
-- borders with TRILINEAR. The lossless TGA masters remain bundled for Labs.
-- Crop, padding, layout and visible border bounds stay fixed.
local BLITZ_UV = { left=0, right=1, top=0, bottom=1 }
private.PLATE_BLITZGLOW_DISPEL_ASSETS = {}
for kind, colour in pairs({Magic="blue",Curse="purple",Poison="green",Disease="orange",None="red"}) do
    private.PLATE_BLITZGLOW_DISPEL_ASSETS[kind] = {asset=BLITZ_ROOT .. colour .. ".blp", texCoords=BLITZ_UV}
end
local BORDERS = {
    square = {
        solid = { BLITZ_ROOT .. "blue.blp", 1, rendered = true, uv = BLITZ_UV, layoutExtra = .16 },
        blitzglow = { BLITZ_ROOT .. "blue.blp", 1, rendered = true, uv = BLITZ_UV, layoutExtra = .16 },
        closeHalo = { BORDER_ROOT .. "Line.tga", 1, scale = 1.60,
            halo = BORDER_ROOT .. "Glow.tga", layoutExtra = 0 },
    },
    circle = {
        solid = { BLITZ_ROOT .. "circle-blue.blp", 1, rendered = true, uv = BLITZ_UV, layoutExtra = .12 },
        blitzglow = { BORDER_ROOT .. "CircleGlow.tga", 1, layoutExtra = .12 },
        closeHalo = { BORDER_ROOT .. "CircleLine.tga", 1, scale = 1.60,
            halo = BORDER_ROOT .. "CircleGlow.tga", layoutExtra = 0 },
    },
}
local borderStates = setmetatable({}, { __mode = "k" })
local noBorderLayers = {}

local function BorderState(edge)
    local state = borderStates[edge]
    if not state then
        local single = {edge}
        state = {single=single, active=single}
        borderStates[edge] = state
    end
    return state
end

-- Native aura buttons prepare this companion during their construction,
-- before Blizzard applies secret aspects. Ordinary icons create it only
-- when a style needs its soft edge. Both inherit their owner's visibility
-- and alpha; the companion keeps its public 60% softness multiplier.
function private.PreparePlateBorder(edge)
    local state = BorderState(edge)
    if not state.halo then
        local halo = edge:GetParent():CreateTexture(nil, "OVERLAY", nil, -1)
        halo:SetPoint("CENTER", edge, "CENTER", 0, 0)
        halo:SetSnapToPixelGrid(false) halo:SetTexelSnappingBias(0)
        halo:Hide()
        edge:SetDrawLayer("OVERLAY", 0)
        state.halo, state.double = halo, {edge,halo}
    end
    return state.halo
end

-- Each cached list stays unchanged when styles switch, allowing native
-- dispel consumers to remove the exact list they previously registered.
function private.PlateBorderLayers(edge)
    return BorderState(edge).active
end

function private.SetPlateBorderAlpha(edge, multiplier)
    -- Only public style multipliers belong here. Secret DR stage alpha
    -- remains on the existing half/full parent frames and is inherited.
    edge:SetAlpha(multiplier)
    local state = borderStates[edge]
    if state and state.halo then state.halo:SetAlpha(multiplier * .60) end
end

function private.SetPlateBorderColour(edge, red, green, blue, alpha)
    if alpha == nil then alpha = 1 end
    edge:SetVertexColor(red, green, blue, alpha)
    local state = borderStates[edge]
    if state and state.halo then state.halo:SetVertexColor(red, green, blue, alpha) end
end

local function Borderless(style)
    return style == "none" or style == "blitzBorder"
end

-- Close Halo's crisp rim sits on the image edge. Like borderless artwork it
-- fills the expanded footprint; Solid keeps its selected inner image size.
local function ExpandedIcon(style)
    return Borderless(style) or style == "closeHalo"
end

-- Each icon owns its outer layout bounds. Expanded artwork grows by 15% for
-- squares and 12% for circles. Half and immune DR share one appearance choice,
-- independent of secret state; soft halos never add spacing.
function private.PlateIconLayoutSize(values, prefix)
    local size = values[prefix .. ".iconSize"]
    local style = values[prefix .. ".borderStyle"]
    local expanded = ExpandedIcon(style)
    local artStyle = values[prefix .. ".artStyle"]
    local shape = BORDERS[artStyle]
    local border = shape and shape[expanded and "solid" or style]
    -- Contact follows the visible rim of each shape. The soft outer halos
    -- overlap naturally when neighboring border frames have zero padding.
    local fraction = style == "default" and (artStyle == "circle" and .12 or .16)
        or expanded and artStyle == "square" and .15 or (border and border.layoutExtra)
    local extra = fraction and math.floor(size * fraction + .5) or 0
    return size + extra
end

-- Paper roles are circular borderless artwork too. Their slider uses the
-- same nominal size as objectives; transparent sprite padding is separate.
function private.PlateRoleIconSize(size)
    return size + math.floor(size * BORDERS.circle.solid.layoutExtra + .5)
end

function private.PlateIconVisualSize(values, prefix)
    if ExpandedIcon(values[prefix .. ".borderStyle"]) then
        return private.PlateIconLayoutSize(values, prefix)
    end
    return values[prefix .. ".iconSize"]
end

-- The close rim follows the expanded image rather than the old inner size.
-- All native auras, authored samples, DR and objectives share this rule.
function private.PlateIconBorderSize(values, prefix)
    if values[prefix .. ".borderStyle"] == "closeHalo" then
        return private.PlateIconVisualSize(values, prefix)
    end
    return values[prefix .. ".iconSize"]
end

function private.PlateIconOutset(values, prefix)
    return (private.PlateIconLayoutSize(values, prefix) - private.PlateIconVisualSize(values, prefix)) / 2
end

function private.PlateIconSpacing(values, common)
    return values[common .. ".padding"]
end

local HALO_SCALE = 1.72
local function EdgeScale(border)
    return border.scale or private.PLATE_BORDER_CANVAS
end

-- Resize a border that already carries this style and shape. Its art,
-- sampling, tint, alpha, visibility and any native dispel binding belong to
-- the style that drew it and are not restated.
function private.SizePlateBorder(texture, size, style, shape)
    Skin(shape)
    local border = BORDERS[shape][style]
    if not border then
        if style ~= "none" and style ~= "default" then error("BlitzFramesTwoBeta: unknown plate border style " .. tostring(style), 2) end
        return
    end
    if border.halo then
        local state = assert(borderStates[texture], "BlitzFramesTwoBeta: a plate border is resized only after its style")
        state.halo:SetSize(size * HALO_SCALE, size * HALO_SCALE)
    end
    local scale = EdgeScale(border)
    texture:SetSize(size * scale, size * scale)
end

-- Style the edge and any cached companion without inspecting aura data.
-- Glow preserves the Labs recipe: a 1.60x line and 1.72x halo at 60% alpha.
function private.StylePlateBorder(texture, size, style, red, green, blue, shape)
    Skin(shape)
    local border = BORDERS[shape][style]
    if not border and style ~= "none" and style ~= "default" then error("BlitzFramesTwoBeta: unknown plate border style " .. tostring(style), 2) end
    local state = BorderState(texture)
    state.active = border and state.single or noBorderLayers
    if border and border.halo then
        local halo = private.PreparePlateBorder(texture)
        state.active = state.double
        halo:SetTexture(border.halo, "CLAMP", "CLAMP", "LINEAR")
        halo:SetBlendMode("BLEND") halo:SetDesaturated(false)
        halo:SetTexCoord(0, 1, 0, 1)
        halo:SetSize(size * HALO_SCALE, size * HALO_SCALE)
        halo:Show()
    elseif state.halo then
        state.halo:Hide()
    end
    texture:SetShown(border ~= nil)
    if not border then return end
    texture:SetTexture(border[1], "CLAMP", "CLAMP", border.rendered and "TRILINEAR" or "LINEAR")
    if border.rendered and not state.freeSampling then
        texture:SetSnapToPixelGrid(false) texture:SetTexelSnappingBias(0)
        state.freeSampling = true
    end
    texture:SetBlendMode("BLEND")
    texture:SetDesaturated(border.rendered == true)
    if border.uv then
        local uv = border.uv
        texture:SetTexCoord(uv.left, uv.right, uv.top, uv.bottom)
    else
        texture:SetTexCoord(0, 1, 0, 1)
    end
    local scale = EdgeScale(border)
    texture:SetSize(size * scale, size * scale)
    private.SetPlateBorderColour(texture, red, green, blue, border[2])
    private.SetPlateBorderAlpha(texture, 1)
    return border[2]
end

function private.NewPlateIconBase(parent, icon, cooldown)
    local mask = parent:CreateMaskTexture()
    mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "LINEAR")
    mask:SetAllPoints(parent)
    mask:SetSnapToPixelGrid(false) mask:SetTexelSnappingBias(0)
    icon:AddMaskTexture(mask)
    icon:SetSnapToPixelGrid(false) icon:SetTexelSnappingBias(0)
    -- Enlarge beneath a fixed mask: no reads/overwrites of a native atlas's UVs.
    icon:ClearAllPoints() icon:SetPoint("CENTER", parent, "CENTER", 0, 0)
    local layer = CreateFrame("Frame", nil, parent)
    layer:SetAllPoints(parent) layer:EnableMouse(false)
    layer:SetFrameLevel(cooldown:GetFrameLevel() + 1)
    local texture = layer:CreateTexture(nil, "ARTWORK", nil, -1)
    texture:SetTexture(FRAME, "CLAMP", "CLAMP", "LINEAR")
    texture:SetPoint("CENTER", parent, "CENTER", 0, 0)
    texture:SetSnapToPixelGrid(false) texture:SetTexelSnappingBias(0)
    return { layer = layer, texture = texture, mask = mask, icon = icon, parent = parent, cooldown = cooldown,
        shape = "square" }
end

-- The icon is drawn larger than its fixed mask by this fill ratio.
local ICON_FILL = 0.84

-- shape: the icon type's art style, "square" or "circle".
function private.StylePlateIconBase(base, size, shape)
    local skin = Skin(shape)
    if base.shape ~= shape then
        base.mask:SetTexture(skin.mask, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "LINEAR")
        base.texture:SetTexture(skin.frame, "CLAMP", "CLAMP", "LINEAR")
        base.shape, base.size = shape, nil
    end
    if base.size ~= size then
        base.mask:ClearAllPoints() base.mask:SetPoint("CENTER", base.parent, "CENTER", 0, 0)
        base.mask:SetSize(size, size)
        base.texture:ClearAllPoints() base.texture:SetPoint("CENTER", base.parent, "CENTER", 0, 0)
        base.texture:SetSize(size * skin.frameScale, size * skin.frameScale)
        base.cooldown:ClearAllPoints() base.cooldown:SetPoint("CENTER", base.parent, "CENTER", 0, 0)
        base.cooldown:SetSize(size, size)
        base.icon:SetSize(size / ICON_FILL, size / ICON_FILL)
        base.size = size
    end
end

-- Resize a base that StylePlateIconBase has already skinned and centred in
-- its current shape. Only the four sizes change; the anchors it set stay.
function private.SizePlateIconBase(base, size)
    assert(base.size, "BlitzFramesTwoBeta: a plate icon base is resized only after its style")
    if base.size == size then return end
    local skin = Skin(base.shape)
    base.mask:SetSize(size, size)
    base.texture:SetSize(size * skin.frameScale, size * skin.frameScale)
    base.cooldown:SetSize(size, size)
    base.icon:SetSize(size / ICON_FILL, size / ICON_FILL)
    base.size = size
end

function private.StylePlateIconSwipe(cooldown, alpha, shape)
    -- Charcoal first: 84% black / 16% baked gold, NOT reduced opacity. A53.
    cooldown:SetSwipeTexture(Skin(shape).swipe, 0.16, 0.16, 0.16, alpha)
end
