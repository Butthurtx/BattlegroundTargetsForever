-- Lazy landscape pages, shared controls and synthetic previews. Workshop A53.
local _, core = ...
local private = core.modules.nameplates
local UI, OWNER, COMMON = BlitzBetaCore.UI, "nameplates", "nameplates.common."
local LEFT, RIGHT = 36, 1394
local SIDES, SIDE_LABELS = { "left", "right" }, { "Left", "Right" }
local GROW_DIRECTIONS = { "center", "left", "right" }
local BORDERS, BORDER_LABELS = { "none", "solid", "closeHalo" }, { "None", "Solid", "Glow" }
local PVP_ONLY_HEADERS = {
    [COMMON .. "teamTargeting.mode"] = true,
    [COMMON .. "enemyRole.enabled"] = true,
    [COMMON .. "objective.enabled"] = true,
}

local function Note(page, x, y, text, width, height)
    UI:At(page, x, y)
    local note = UI:Note(page, text)
    note:SetSize(width or 390, height or 40) note:SetWordWrap(true)
    note:SetTextColor(0.90, 0.84, 0.66, 1)
    return note
end

local function Heading(page, x, y, text)
    UI:At(page, x, y, 390)
    return UI:Header(page, text)
end

local function Header(page, x, y, text, path, choices, labels)
    UI:Condition(page, nil)
    local label = Heading(page, x, y, text)
    local restriction
    if PVP_ONLY_HEADERS[core.NameplateOriginalPaths[path] or path] then
        -- Independent explanatory copy stays blue when the feature is off.
        restriction = core.NewMenuCopy(page, "Only Active in PvP Zones",
            {kind="menu",size=14,flags="",fit="single",public=true,width=function()return restriction:GetWidth()end},true)
        restriction:SetPoint("BOTTOMLEFT", label, "TOPLEFT", 0, 8)
        restriction:SetSize(390, 22)
        restriction:SetWordWrap(false)
        restriction:SetJustifyH("LEFT")
        restriction:SetTextColor(0.30, 0.64, 1.00, 1)
    end
    label:SetWidth(300) label:SetWordWrap(false)
    local band = label._headerBand
    if band and band.rule then
        band.rule:ClearAllPoints()
        band.rule:SetPoint("TOPLEFT", 0, -32)
    end
    UI:At(page, x, y + 3, 390)
    local toggle
    if choices then toggle=UI:Choice(page,"",OWNER,path,choices,labels)
    else toggle=UI:Checkbox(page,"",OWNER,path,nil,true)end
    local replaced=toggle._optionRegions[1]
    core.MenuScene:Include(core.MenuScene:Of(replaced),replaced,false)
    replaced:Hide()
    toggle._optionRegions[1] = label
    toggle._headerBand = label._headerBand
    toggle._pvpOnlyNotice = restriction
    return toggle
end

local function Enabled(page, path)
    UI:Condition(page, { { path = path, equals = true } })
end

local function Venue(page)
    local venue=page._nameplateVenue
    assert(not issecretvalue(venue)and(venue=="battleground"or venue=="epicBattleground"),
        "BlitzFramesTwo Beta: explicit nameplate option venue required")
    return venue
end
local function Prefix(page)
    local venue=Venue(page)
    return venue=="epicBattleground" and "nameplates.epicBattleground." or COMMON
end

local function Slider(page, x, y, text, key, minimum, maximum, step, width)
    UI:At(page, x, y, width or 390)
    return UI:Slider(page, text, OWNER, Prefix(page) .. key, minimum, maximum, step)
end

local function Choice(page, x, y, text, key, choices, labels)
    UI:At(page, x, y, 390)
    return UI:Choice(page, text, OWNER, Prefix(page) .. key, choices, labels)
end

local function Growth(page,x,y,prefix)
    -- Directional words have their own keyed menu copy: e.g. Russian uses
    -- “to the left” here, rather than the positional “on the left”.
    Choice(page,x,y,"Grow Direction",prefix..".growDirection",GROW_DIRECTIONS,
        { "Expand From Centre", BlitzBetaCore.Locale:GetMenu("ICON_GROW_LEFT"), BlitzBetaCore.Locale:GetMenu("ICON_GROW_RIGHT") })
end

local ART_STYLES, ART_LABELS = { "square", "circle" }, { "Square", "Circle" }

-- Border Style and Art Style are toggles (the author's intent). A toggle on
-- these pages has its label on the left and its button at the column's right
-- edge; on the Border Style row the colour box sits between them, just left
-- of the button (author, 2026-09-28: Border Style > Colour > Toggle). Placed
-- from the page in game: its centre on the label's, its right edge 20 short of
-- the button.
local COLOUR_WIDTH, COLOUR_X, COLOUR_Y = 122, 188, -1
local function Border(page, x, y, text, key, colourKey, colourText)
    UI:At(page, x, y, 390)
    UI:Choice(page, text, OWNER, Prefix(page) .. key, BORDERS, BORDER_LABELS)
    UI:At(page, x + COLOUR_X, y + COLOUR_Y, COLOUR_WIDTH)
    local colour = UI:Colour(page, colourText or "Colour", OWNER, Prefix(page) .. colourKey, COLOUR_WIDTH)
    local feature = key == "offensive.borderStyle" and "offensive"
        or key == "defensive.borderStyle" and "defensive"
        or key == "dispellable.borderStyle" and "dispellable"
    if feature then
        UI:EnableWhen(colour, { { path = Prefix(page) .. feature .. ".enabled", equals = true } })
    end
end

local function ArtStyle(page, x, y, prefix)
    UI:At(page, x, y, 390)
    UI:Choice(page, "Art Style", OWNER, Prefix(page) .. prefix .. ".artStyle", ART_STYLES, ART_LABELS)
end

local function Offsets(page, x, y, prefix)
    UI:At(page, x, y, 390)
    UI:Slider(page, "X Offset", OWNER, Prefix(page) .. prefix .. ".offsetX", -200, 200, 2)
    UI:At(page, x, y - 56, 390)
    UI:Slider(page, "Y Offset", OWNER, Prefix(page) .. prefix .. ".offsetY", -200, 200, 2)
end

local function IconOptions(page, x, y, prefix, name)
    Slider(page, x, y, name .. " Icon Size", prefix .. ".iconSize", 12, 64, 2, 180)
    Slider(page, x + 210, y, "Countdown Size", prefix .. ".countdownSize", 6, 32, 1, 180)
    if prefix=="debuffs" then Growth(page,x,y-60,prefix)
    else
        Choice(page,x,y-60,name.." Placement",prefix..".placement",
            SIDES,SIDE_LABELS)
    end
    Border(page, x, y - 105, "Border Style", prefix .. ".borderStyle", prefix .. ".colour")
    ArtStyle(page, x, y - 150, prefix)
    Offsets(page, x, y - 203, prefix)
end

-- Nameplate icons and auras follow the supported PvP/outdoor contexts (author,
-- 2026-09-30): said above the preview on every page, larger, in the headings'
-- gold (red, then blue, were hard to read), and never greyed (built with no
-- condition).
local PVP_ONLY_COLOUR = { 1.00, 0.92, 0.72 }
local PVP_ONLY_TOP = -246 -- fixed notice position; the preview can move independently.

local function Preview(page)
    local venue=Venue(page)
    UI:Condition(page, nil)
    UI:At(page, 654, -360)
    local preview = UI:NameplatePreview(page)
    preview:ClearAllPoints() preview:SetPoint("TOP", page, "TOP", 0, -360)
    page._nameplatePreview = preview
    local pvpOnly;pvpOnly = core.NewMenuCopy(page, "Nameplate icons and auras are disabled inside PvE instances.",
        {kind="menu",size=16,flags="",fit="single",public=true,width=function()return pvpOnly:GetWidth()end},true)
    pvpOnly:SetTextColor(PVP_ONLY_COLOUR[1], PVP_ONLY_COLOUR[2], PVP_ONLY_COLOUR[3], 1)
    pvpOnly:SetWidth(700) pvpOnly:SetJustifyH("CENTER") pvpOnly:SetWordWrap(false)
    pvpOnly:ClearAllPoints() pvpOnly:SetPoint("BOTTOM", page, "TOP", 0, PVP_ONLY_TOP)
    page._pvpOnly = pvpOnly
    UI:At(page, 760, -804)
    local button = UI:TestModeButton(page,venue)
    -- Level with the Targets pages' Test Mode (author, 2026-09-29): its
    -- bottom 850 below the window's top (their pane starts 90 down, the
    -- button ends 760 below that; UI/VenueMedia.lua). This page fills the
    -- window.
    button:ClearAllPoints() button:SetPoint("BOTTOM", page, "TOP", 0, -850)
    page._nameplateTestButton = button
end

local function BuildSettings(page)
    Preview(page)
    page._sectionEnablePath = nil
    local indicatorsX, styleX = LEFT, RIGHT
    local roleY = -490
    local targetPath=Prefix(page).."teamTargeting.mode"
    local tracking=Header(page,indicatorsX,-120,"Target Tracking",targetPath,
        {"off","team","enemy"},{"Off","Team Targeting","Enemy Targeting"})
    UI:Help(tracking,"Target Tracking","Team Targeting shows teammates targeting this enemy. Enemy Targeting shows the enemy's selected target, or their spell's recipient while casting. Spells without a reported recipient show no target.",390)
    UI:Condition(page,{{path=targetPath,equals="enemy"}})
    Choice(page,indicatorsX,-184,"Display Style","teamTargeting.style",
        {"icon","name","both"},{"Icon","Name","Both"})
    UI:Condition(page,{{path=targetPath,notEquals="off"}})
    Slider(page,indicatorsX,-250,"Target Indicator Size","teamTargeting.iconSize",4,16,1,180)
    UI:Condition(page,{{path=targetPath,equals="enemy"},
        {path=Prefix(page).."teamTargeting.style",notEquals="icon"}})
    Slider(page,indicatorsX+210,-250,"Target Name Size","teamTargeting.nameSize",6,24,1,180)
    UI:Condition(page,{{path=targetPath,notEquals="off"}})
    Slider(page,indicatorsX,-322,"X Offset","teamTargeting.offsetX",-200,200,2)
    Slider(page,indicatorsX,-392,"Y Offset","teamTargeting.offsetY",-200,200,2)
    Header(page, indicatorsX, roleY, "Show Enemy Role", Prefix(page) .. "enemyRole.enabled")
    Enabled(page, Prefix(page) .. "enemyRole.enabled")
    Choice(page, indicatorsX, roleY - 58, "Role Filter", "enemyRole.mode",
        { "healer", "all" }, { "Healer Only", "All Roles" })
    Choice(page, indicatorsX, roleY - 110, "Healer Icon Colour", "enemyRole.healerColour",
        { "red", "green" }, { "Red", "Green" })
    Slider(page, indicatorsX, roleY - 176, "Role Icon Size", "enemyRole.iconSize", 8, 64, 1)
    Slider(page, indicatorsX, roleY - 246, "X Offset", "enemyRole.offsetX", -200, 200, 2)
    Slider(page, indicatorsX, roleY - 316, "Y Offset", "enemyRole.offsetY", -200, 200, 2)
    UI:Condition(page, nil)
    -- Shared styling follows module intent, independently of this page's headers.
    page._sectionEnablePath = nil
    page._requiresModule = "nameplates"
    Heading(page, styleX, -120, "Global Icon Settings")
    Slider(page, styleX, -178, "Icon Padding", "padding", 0, 20, 1)
    Slider(page, styleX, -248, "Cooldown Swipe Alpha", "swipeAlpha", 0, 1, 0.05)
    local choice = Choice(page, styleX, -318, "Countdown Type", "countdownMode",
        { "new", "legacy" }, { "New", "Legacy" })
    UI:Help(choice, "Countdown Type", "Applies to all nameplate countdowns. New: show numbers only in the final 5 seconds. Legacy: show numbers throughout the duration.")
    page._requiresModule = nil
    page._sectionEnablePath = nil
    UI:Condition(page,nil)
end

local function BuildAuras(page)
    Preview(page)
    page._sectionEnablePath = nil
    Header(page, LEFT, -120, "Offensive Cooldowns", Prefix(page) .. "offensive.enabled")
    Enabled(page, Prefix(page) .. "offensive.enabled")
    IconOptions(page, LEFT, -178, "offensive", "Offensive")
    -- Retain the section gap after both full-width offset sliders.
    Header(page, LEFT, -533, "Defensive Cooldowns", Prefix(page) .. "defensive.enabled")
    Enabled(page, Prefix(page) .. "defensive.enabled")
    IconOptions(page, LEFT, -591, "defensive", "Defensive")
    Header(page, RIGHT, -120, "Debuffs", Prefix(page) .. "debuffs.enabled")
    Enabled(page, Prefix(page) .. "debuffs.enabled")
    IconOptions(page, RIGHT, -178, "debuffs", "Debuff")
    Header(page, RIGHT, -533, "Active Crowd Control", Prefix(page) .. "activeCC.enabled")
    Enabled(page, Prefix(page) .. "activeCC.enabled")
    -- No reload note: switching a group off gives Blizzard's own icons back at
    -- once (Plates/NativeAuras.lua; checked in game by the author, 2026-09-30).
    IconOptions(page, RIGHT, -615, "activeCC", "CC")
    UI:Condition(page, nil)
end

local function BuildAuras2(page)
    Preview(page)
    page._sectionEnablePath = nil
    Header(page, LEFT, -120, "Dispellable Auras", Prefix(page) .. "dispellable.enabled")
    Enabled(page, Prefix(page) .. "dispellable.enabled")
    Note(page, LEFT, -166, "Shows purgeable buffs inside the nameplate, starting from its centre.")
    Choice(page, LEFT, -218, "Buff Filter", "dispellable.filter", { "all", "filtered" }, { "All Purgeable", "Stealable Only" })
    UI:At(page, LEFT, -263, 390)
    local duration = UI:Checkbox(page, "30 Seconds or Less", OWNER, Prefix(page) .. "dispellable.shortDuration")
    UI:Help(duration, "30 Seconds or Less", "Only show buffs with a total duration of 30 seconds or less. Permanent buffs are hidden.")
    UI:At(page, LEFT, -305, 390)
    local raidCombat = UI:Checkbox(page, "Healing + Raid Spells Filter", OWNER, Prefix(page) .. "dispellable.raidInCombatOnly")
    UI:Help(raidCombat, "Healing + Raid Spells Filter", "Only show buffs Blizzard flags for raid frames during combat.")
    Slider(page, LEFT, -365, "Icon Size", "dispellable.iconSize", 12, 64, 2, 180)
    Slider(page, LEFT + 210, -365, "Countdown Size", "dispellable.countdownSize", 6, 32, 1, 180)
    Growth(page,LEFT,-425,"dispellable")
    Border(page, LEFT, -470, "Border Style", "dispellable.borderStyle", "dispellable.colour")
    ArtStyle(page, LEFT, -515, "dispellable")
    Offsets(page, LEFT, -568, "dispellable")
    if page._nameplateVenue~="battleground" then UI:Condition(page,nil) return end
    -- Objective icons (author, 2026-09-30): an aura group's options, with a
    -- text size for the stacks (the Targets pages' name) and BlitzBorder, the
    -- bars' own look, as a separate border style (the default; its colour is the
    -- objective's own, so the colour box serves the other styles).
    UI:Condition(page, nil)
    Header(page, RIGHT, -120, "Objective Icons", Prefix(page) .. "objective.enabled")
    Enabled(page, Prefix(page) .. "objective.enabled")
    Slider(page, RIGHT, -178, "Objective Icon Size", "objective.iconSize", 12, 64, 2, 180)
    Slider(page, RIGHT + 210, -178, "Objective Text Size", "objective.textSize", 6, 24, 1, 180)
    UI:At(page, RIGHT, -238, 390)
    UI:Choice(page, "Border Style", OWNER, Prefix(page) .. "objective.borderStyle",
        { "none", "solid", "closeHalo", "blitzBorder" }, { "None", "Solid", "Glow", "BlitzBorder" })
    UI:At(page, RIGHT + COLOUR_X, -238 + COLOUR_Y, COLOUR_WIDTH)
    local colour = UI:Colour(page, "Colour", OWNER, Prefix(page) .. "objective.colour", COLOUR_WIDTH)
    UI:EnableWhen(colour, { { path = Prefix(page) .. "objective.enabled", equals = true } })
    ArtStyle(page, RIGHT, -283, "objective")
    Offsets(page, RIGHT, -336, "objective")
    UI:Condition(page, nil)
end

UI:RegisterConstructor(OWNER, "nameplates.ui.enemy", BuildSettings)
UI:RegisterConstructor(OWNER, "nameplates.ui.auras", BuildAuras)
UI:RegisterConstructor(OWNER, "nameplates.ui.auras2", BuildAuras2)

UI:RegisterConstructor(OWNER,"nameplates.ui.dueling",core.BuildUIDuelingPlaceholder)
