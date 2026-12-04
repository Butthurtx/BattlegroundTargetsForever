-- Ornate Targets panels drawn from source-density atlases with intact alpha.
-- Sixteen retained pieces per frame (corners, centre and side ornaments,
-- stretched rails) over a rounded charcoal fill; the landscape no longer
-- carries baked panels. Geometry comes from UI/OrnateAtlas.lua, written by
-- Workshop/bake_ornate_a60.py. Reference: Workshop A60.
local _, private = ...
local ROOT = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\"

local function PixelFree(region)
    region:SetSnapToPixelGrid(false)
    region:SetTexelSnappingBias(0)
end

-- One atlas piece: a texture with the piece's UV window. Layer/sublayer keep
-- ornaments above rails where they meet.
local function Piece(parent, atlas, name, sublayer)
    local piece = atlas.pieces[name]
    local size = atlas.size
    local texture = parent:CreateTexture(nil, "ARTWORK", nil, sublayer or 0)
    texture:SetTexture(ROOT .. atlas.texture)
    texture:SetTexCoord(piece[1] / size, (piece[1] + piece[3]) / size,
        piece[2] / size, (piece[2] + piece[4]) / size)
    PixelFree(texture)
    return texture
end

-- Rounded charcoal body under a frame: the mockup's near-opaque interior with
-- the scene faintly through it. Sliced so the corner radius stays constant.
local function Fill(host, insets)
    local spec = private.ornateAtlas.fill
    local fill = host:CreateTexture(nil, "BACKGROUND", nil, 0)
    fill:SetTexture(ROOT .. spec.texture)
    if fill.SetTextureSliceMode and Enum and Enum.UITextureSliceMode then
        fill:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
        fill:SetTextureSliceMargins(spec.margin, spec.margin, spec.margin, spec.margin)
    end
    fill:SetVertexColor(spec.colour[1], spec.colour[2], spec.colour[3], spec.colour[4])
    fill:SetPoint("TOPLEFT", host, "TOPLEFT", insets[1], -insets[2])
    fill:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -insets[3], insets[4])
    PixelFree(fill)
    -- The mockup body lightens slightly toward its top edge.
    local sheen = host:CreateTexture(nil, "BACKGROUND", nil, 1)
    sheen:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga")
    sheen:SetPoint("TOPLEFT", fill, "TOPLEFT", 6, -2)
    sheen:SetPoint("TOPRIGHT", fill, "TOPRIGHT", -6, -2)
    sheen:SetHeight(math.max(8, (host:GetHeight() - insets[2] - insets[4]) * 0.45))
    sheen:SetGradient("VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.018))
    host.fill, host.sheen = fill, sheen
end

-- A sliced ornate frame: corners and ornaments at their stored pixel size in
-- home units, rails stretched between them. Sizes are the atlas's home
-- units; the caller places the host.
function private.NewOrnateFrame(parent, atlas)
    local host = CreateFrame("Frame", nil, parent)
    host:SetSize(atlas.width, atlas.height)
    host:SetPoint("TOPLEFT", parent, "TOPLEFT", atlas.x, -atlas.y)
    host:EnableMouse(false)
    Fill(host, atlas.fill)
    local b = atlas.bands
    local L, C, R, T, M, B = b.L, b.C, b.R, b.T, b.M, b.B
    local pieces = {}
    local function Add(name, sublayer)
        local texture = Piece(host, atlas, name, sublayer)
        pieces[name] = texture
        return texture
    end
    -- Top band
    local TL, TC, TR = Add("TL", 1), Add("TC", 2), Add("TR", 1)
    TL:SetSize(L, T) TL:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    TC:SetSize(C, T) TC:SetPoint("TOP", host, "TOP", 0, 0)
    TR:SetSize(R, T) TR:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
    local TLR, TRR = Add("TLR"), Add("TRR")
    TLR:SetHeight(T) TLR:SetPoint("TOPLEFT", TL, "TOPRIGHT", 0, 0) TLR:SetPoint("TOPRIGHT", TC, "TOPLEFT", 0, 0)
    TRR:SetHeight(T) TRR:SetPoint("TOPLEFT", TC, "TOPRIGHT", 0, 0) TRR:SetPoint("TOPRIGHT", TR, "TOPLEFT", 0, 0)
    -- Bottom band
    local BL, BC, BR = Add("BL", 1), Add("BC", 2), Add("BR", 1)
    BL:SetSize(L, B) BL:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
    BC:SetSize(C, B) BC:SetPoint("BOTTOM", host, "BOTTOM", 0, 0)
    BR:SetSize(R, B) BR:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
    local BLR, BRR = Add("BLR"), Add("BRR")
    BLR:SetHeight(B) BLR:SetPoint("BOTTOMLEFT", BL, "BOTTOMRIGHT", 0, 0) BLR:SetPoint("BOTTOMRIGHT", BC, "BOTTOMLEFT", 0, 0)
    BRR:SetHeight(B) BRR:SetPoint("BOTTOMLEFT", BC, "BOTTOMRIGHT", 0, 0) BRR:SetPoint("BOTTOMRIGHT", BR, "BOTTOMLEFT", 0, 0)
    -- Side ornaments and rails
    local ML, MR = Add("ML", 2), Add("MR", 2)
    ML:SetSize(L, M) ML:SetPoint("LEFT", host, "LEFT", 0, 0)
    MR:SetSize(R, M) MR:SetPoint("RIGHT", host, "RIGHT", 0, 0)
    local LUR, LLR, RUR, RLR = Add("LUR"), Add("LLR"), Add("RUR"), Add("RLR")
    LUR:SetWidth(L) LUR:SetPoint("TOPLEFT", TL, "BOTTOMLEFT", 0, 0) LUR:SetPoint("BOTTOMLEFT", ML, "TOPLEFT", 0, 0)
    LLR:SetWidth(L) LLR:SetPoint("TOPLEFT", ML, "BOTTOMLEFT", 0, 0) LLR:SetPoint("BOTTOMLEFT", BL, "TOPLEFT", 0, 0)
    RUR:SetWidth(R) RUR:SetPoint("TOPRIGHT", TR, "BOTTOMRIGHT", 0, 0) RUR:SetPoint("BOTTOMRIGHT", MR, "TOPRIGHT", 0, 0)
    RLR:SetWidth(R) RLR:SetPoint("TOPRIGHT", MR, "BOTTOMRIGHT", 0, 0) RLR:SetPoint("BOTTOMRIGHT", BR, "TOPRIGHT", 0, 0)
    host.pieces = pieces
    return host
end

-- A frame supplied as one painted texture (the help panel keeps its inner
-- cards, eye and button, so it is not sliced).
function private.NewOrnateStatic(parent, atlas)
    local host = CreateFrame("Frame", nil, parent)
    host:SetSize(atlas.width, atlas.height)
    host:SetPoint("TOPLEFT", parent, "TOPLEFT", atlas.x, -atlas.y)
    host:EnableMouse(false)
    Fill(host, atlas.fill)
    local art = host:CreateTexture(nil, "ARTWORK", nil, 1)
    art:SetTexture(ROOT .. atlas.texture)
    art:SetTexCoord(atlas.coords[1], atlas.coords[2], atlas.coords[3], atlas.coords[4])
    art:SetAllPoints(host)
    PixelFree(art)
    host.art = art
    return host
end

-- Everything the Targets sheet shows on the landscape besides its controls:
-- four panels, the options gear and the column divider. Built once, retained,
-- shown only in Targets presentation (TargetsSheet).
function private.BuildTargetsDecor(home)
    local atlas = private.ornateAtlas
    local decor = CreateFrame("Frame", "BlitzFramesTwoBetaDecor", home)
    decor:SetAllPoints(home)
    decor:SetFrameLevel(home:GetFrameLevel() + 1)
    decor:EnableMouse(false)
    decor:Hide()
    decor.sizes = private.NewOrnateFrame(decor, atlas.sizes)
    decor.options = private.NewOrnateFrame(decor, atlas.options)
    decor.preview = private.NewOrnateFrame(decor, atlas.preview)
    decor.help = private.NewOrnateStatic(decor, atlas.help)
    -- Same host as the fill: parent-frame artwork would sit underneath it. A60.
    local gear = decor.options:CreateTexture(nil, "ARTWORK", nil, 3)
    gear:SetTexture(ROOT .. atlas.gear.texture)
    gear:SetSize(atlas.gear.size, atlas.gear.size)
    gear:SetPoint("TOPLEFT", decor, "TOPLEFT", atlas.gear.x, -atlas.gear.y)
    PixelFree(gear)
    decor.gear = gear
    local divider = decor.options:CreateTexture(nil, "BACKGROUND", nil, 2)
    divider:SetTexture(ROOT .. atlas.divider.texture)
    divider:SetTexCoord(atlas.divider.coords[1], atlas.divider.coords[2], atlas.divider.coords[3], atlas.divider.coords[4])
    divider:SetSize(atlas.divider.width, atlas.divider.height)
    divider:SetPoint("TOPLEFT", decor, "TOPLEFT", atlas.divider.x, -atlas.divider.y)
    PixelFree(divider)
    decor.divider = divider
    return decor
end
