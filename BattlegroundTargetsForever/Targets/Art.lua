-- Stable art-family resolver. Every returned path is constructed once at file
-- load; the hot renderer only performs table lookups and passes plain values.
local _, private = ...
private = private.modules.targets

local ROOT = "Interface\\AddOns\\BattlegroundTargetsForever\\Targets\\Textures\\"
-- Canonical target families use fixed class art and authored bar recipes.
local CLASS_NAME = {
    DRUID = "Druid", HUNTER = "Hunter", MAGE = "Mage", PALADIN = "Paladin", PRIEST = "Priest",
    ROGUE = "Rogue", SHAMAN = "Shaman", WARLOCK = "Warlock", WARRIOR = "Warrior",
    -- Retail-only classes (their art ships in Targets/Textures too)
    DEATHKNIGHT = "DeathKnight", DEMONHUNTER = "DemonHunter", EVOKER = "Evoker", MONK = "Monk",
}
-- Approved paper bars: 512 x 77 content, packed into 1024 x 128 textures
-- with a one-pixel extruded edge. Bake once with premultiplied-alpha Lanczos;
-- the renderer uses bilinear sampling and preserves the baked class colour.
private.ClassBarArtwork = {}
for token, name in pairs(CLASS_NAME) do
    private.ClassBarArtwork[token] = {
        texture = ROOT .. "ClassBars/" .. name .. ".tga",
        width = 512, height = 77,
        left = 1 / 1024, right = 513 / 1024,
        top = 1 / 128, bottom = 78 / 128,
        -- Full class cast: every design reserves text/objective space and
        -- uses clipped corners. Preserve its complete baked composition.
        bakedFades = true,
        beveled = true,
    }
end

-- Class artwork is independent of native role display.
local CHARACTER_HEIGHT = { PRIEST=68, WARRIOR=69, DRUID=70, HUNTER=71, MAGE=70, PALADIN=69,
    ROGUE=70, SHAMAN=72, WARLOCK=69, DEATHKNIGHT=70, DEMONHUNTER=70, EVOKER=69, MONK=69 }
local OBJECT_HEIGHT = { PRIEST=69, WARRIOR=69, DRUID=70, HUNTER=73, MAGE=70, PALADIN=70,
    ROGUE=70, SHAMAN=72, WARLOCK=69, DEATHKNIGHT=70, DEMONHUNTER=71, EVOKER=69, MONK=70 }
-- Approved AnimLabs tuning: foreground art and surrounding paper opacity.
local BAR_OPACITY = {
    iconBar = {
        PRIEST = { 0.30, 0.40 },
        WARRIOR = { 0.20, 0.40 },
        DRUID = { 0.20, 0.20 },
        HUNTER = { 0.20, 0.17 },
        MAGE = { 0.20, 0.17 },
        PALADIN = { 0.20, 0.12 },
        ROGUE = { 0.30, 0.17 },
        SHAMAN = { 0.20, 0.17 },
        WARLOCK = { 0.20, 0.20 },
        DEATHKNIGHT = { 0.20, 0.23 }, DEMONHUNTER = { 0.20, 0.25 },
        EVOKER = { 0.20, 0.10 }, MONK = { 0.25, 0.17 },
    },
    characterBar = {
        PRIEST = { 0.30, 0.60 },
        WARRIOR = { 0.30, 0.70 },
        DRUID = { 0.30, 0.20 },
        HUNTER = { 0.30, 0.25 },
        MAGE = { 0.30, 0.25 },
        PALADIN = { 0.30, 0.25 },
        ROGUE = { 0.30, 0.25 },
        SHAMAN = { 0.30, 0.25 },
        WARLOCK = { 0.30, 0.25 },
        DEATHKNIGHT = { 0.30, 0.25 }, DEMONHUNTER = { 0.30, 0.25 },
        EVOKER = { 0.30, 0.25 }, MONK = { 0.30, 0.25 },
    },
}
local CHARACTER_BARS, OBJECT_BARS = {}, {}
local function Artwork(folder, paperFolder, name, height, opacity)
    return {texture=ROOT..folder.."/"..name..".tga", width=512, height=height,
        left=1/1024, right=513/1024, top=1/128, bottom=(height+1)/128,
        -- Bar Art 1, Bar Art 2 and Full Art share the rounded Paper ends.
        transparent=true, beveled=false,
        paperTexture=ROOT..paperFolder.."/"..name..".tga",
        artOpacity=opacity[1], paperOpacity=opacity[2]}
end
for token, name in pairs(CLASS_NAME) do
    CHARACTER_BARS[token] = Artwork("TransparentCharacters", "CharacterPaper", name, CHARACTER_HEIGHT[token], BAR_OPACITY.characterBar[token])
    OBJECT_BARS[token] = Artwork("TransparentObjects", "ObjectPaper", name, OBJECT_HEIGHT[token], BAR_OPACITY.iconBar[token])
end

function private.ResolveTargetArtType(configured, family)
    if configured == "icon" and (family == "characterBar" or family == "iconBar") then
        return "artwork"
    end
    return configured
end

function private.ResolveTargetBarArtwork(classToken, family)
    assert(family == "legacy" or family == "paper" or family == "iconBar"
        or family == "characterBar" or family == "fullArt",
        "BlitzFramesTwo Beta: invalid target bar-art family")
    local images = (family == "characterBar" or family == "fullArt") and CHARACTER_BARS
        or family == "iconBar" and OBJECT_BARS or private.ClassBarArtwork
    return images[classToken]
end

-- Fixed Paper class artwork.
local PAPER_CLASS_ART = {}
for token, name in pairs(CLASS_NAME) do
    PAPER_CLASS_ART[token] = ROOT .. "PaperClass" .. name .. ".blp"
end

local LEGACY_SHEET =
    "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\ClassSheet.blp"

-- @hot
function private.ResolveTargetArt(classToken, family)
    assert(family == "legacy" or family == "paper" or family == "iconBar"
        or family == "characterBar" or family == "fullArt",
        "BlitzFramesTwo Beta: invalid target art family")
    if family == "characterBar" or family == "iconBar" then
        local asset = private.ResolveTargetBarArtwork(classToken, family)
        return asset.texture, asset.left, asset.right, asset.top, asset.bottom, true
    end
    -- Full Art keeps the external Paper class icon; its character bar is
    -- applied separately without reclaiming the icon's width.
    if family == "fullArt" then family = "paper" end
    if family == "legacy" then
        local coords = CLASS_ICON_TCOORDS[classToken]
        if not coords then
            error("BlitzBetaTargetsBeta: missing legacy class icon cell", 2)
        end
        local left, right, top, bottom =
            coords[1], coords[2], coords[3], coords[4]
        local xTrim = (right - left) * 0.07
        local yTrim = (bottom - top) * 0.07
        return LEGACY_SHEET, left + xTrim, right - xTrim,
            top + yTrim, bottom - yTrim, false
    end
    local texture = PAPER_CLASS_ART[classToken]
    if not texture then
        error("BlitzBetaTargetsBeta: missing class art", 2)
    end
    -- Fixed class image, untrimmed.
    return texture, 0, 1, 0, 1, true
end

private.TargetArtRoot = ROOT

