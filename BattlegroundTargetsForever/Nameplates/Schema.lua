-- Destination settings only; models and collection remain Core-owned.
-- Reference: Workshop A53. No original-addon settings are read or migrated.
local _, core = ...
local private = core.modules.nameplates

local sections = {
    ["nameplates.common"] = {},
    ["nameplates.epicBattleground"] = {},
}

local function Add(section, key, kind, default, minimum, maximum, choices, demand)
    local leaf = {
        path = section .. "." .. key, type = kind, default = default,
        validate = kind == "boolean" and "boolean"
            or kind == "enum" and "stringChoice"
            or kind == "integer" and "integerRange" or "numberRange",
        export = true, affectsDemand = demand == true,
        affectsGeometry = kind ~= "boolean",
    }
    if choices then leaf.choices = choices end
    if minimum then leaf.range = { min = minimum, max = maximum } end
    local list = sections[section]
    list[#list + 1] = leaf
end

local function Common(key, kind, default, minimum, maximum, choices, demand)
    Add("nameplates.common", key, kind, default, minimum, maximum, choices, demand)
end

local function Colour(prefix, red, green, blue)
    Common(prefix .. "Red", "number", red, 0, 1)
    Common(prefix .. "Green", "number", green, 0, 1)
    Common(prefix .. "Blue", "number", blue, 0, 1)
end

local function Offsets(prefix, y)
    Common(prefix .. ".offsetX", "integer", 0, -200, 200)
    Common(prefix .. ".offsetY", "integer", y or 0, -200, 200)
end

local sides = { "left", "right" }
-- Each header owns its enable setting in this fresh Forever schema.
Common("teamTargeting.mode", "enum", "off", nil, nil, { "off", "team", "enemy" }, true)
Common("teamTargeting.style", "enum", "icon", nil, nil, { "icon", "name", "both" })
Common("teamTargeting.nameSize", "integer", 12, 6, 24)
Common("teamTargeting.iconSize", "integer", 8, 4, 16)
Common("teamTargeting.offsetX", "integer", -20, -200, 200)
Common("teamTargeting.offsetY", "integer", 0, -200, 200)
Common("enemyRole.enabled", "boolean", false, nil, nil, nil, true)
Common("enemyRole.mode", "enum", "healer", nil, nil, { "healer", "all" }, true)
Common("enemyRole.healerColour", "enum", "red", nil, nil, { "red", "green" })
Common("enemyRole.iconSize", "integer", 18, 8, 64)
Offsets("enemyRole")
-- Fresh beta profiles accept only artwork offered by the current menu.
local borders = { "solid", "closeHalo", "none" }

-- A new profile's icons are the author's own (2026-09-28; sizes 2026-09-30).
local function Icon(prefix, size, side, border, red, green, blue, positions, art, offsetY)
    Common(prefix .. ".iconSize", "integer", size, 12, 64)
    Common(prefix .. ".placement", "enum", side, nil, nil, positions)
    Common(prefix .. ".borderStyle", "enum", border, nil, nil, borders)
    -- Square, or Circle: the round skin with its borders drawn round
    -- (Plates/IconBase.lua; author, 2026-09-28).
    Common(prefix .. ".artStyle", "enum", art or "square", nil, nil, { "square", "circle" })
    Colour(prefix .. ".colour", red, green, blue)
    Offsets(prefix, offsetY)
end

for _, feature in ipairs({ "defensive", "offensive", "activeCC", "dispellable" }) do
    Common(feature .. ".enabled", "boolean", false, nil, nil, nil, true)
end
Icon("defensive", 32, "left", "solid", 0.023529414087533951, 1, 0, sides)
Icon("offensive", 32, "left", "solid", 1, 0.035294119268655777, 0, sides)
Icon("activeCC", 32, "right", "solid", 0, 0.9647059440612793, 1, sides)
Common("debuffs.enabled", "boolean", false, nil, nil, nil, true)
Icon("debuffs", 22, "topleft", "none", 1, 0.094117656350135803, 0, { "left", "right", "topleft" }, "square", 2)
-- Native aura rows retain their configured direction.
local growthDirections = { "center", "left", "right" }
Common("debuffs.growDirection", "enum", "right", nil, nil, growthDirections)
Common("dispellable.growDirection", "enum", "center", nil, nil, growthDirections)
for _, key in ipairs({ "activeCC", "defensive", "offensive", "dispellable", "debuffs" }) do
    Common(key .. ".countdownSize", "integer", 12, 6, 32)
    Common(key .. ".countdownMode", "enum", "legacy", nil, nil, { "new", "legacy" })
end
-- Objective icons on enemy carriers' plates (author, 2026-09-30), battlegrounds
-- and Epics, under their own header in Objectives & Dispels: the Paper art and the
-- stack count; BlitzBorder by default, with the bars' own glow and light
-- in the objective's colour. The icon stays at Top Centre, sharing
-- the centred header with the role icon. Its old placement leaf remains
-- a validated menu preference.
Common("objective.enabled", "boolean", false, nil, nil, nil, true)
Common("objective.iconSize", "integer", 32, 12, 64)
Common("objective.textSize", "integer", 20, 6, 24)
Common("objective.placement", "enum", "topcenter", nil, nil, { "left", "right", "topcenter" })
Common("objective.borderStyle", "enum", "blitzBorder", nil, nil, { "solid", "closeHalo", "none", "blitzBorder" })
Common("objective.artStyle", "enum", "circle", nil, nil, { "square", "circle" })
Colour("objective.colour", 0, 0, 0)
Offsets("objective")
Common("dispellable.iconSize", "integer", 24, 12, 64)
-- The filtered choice requests native stealability.
Common("dispellable.filter", "enum", "all", nil, nil, { "all", "filtered" })
Common("dispellable.shortDuration", "boolean", false)
Common("dispellable.raidInCombatOnly", "boolean", false)
Common("dispellable.artStyle", "enum", "square", nil, nil, { "square", "circle" })
Common("dispellable.borderStyle", "enum", "none", nil, nil, borders)
Colour("dispellable.colour", 0, 1, 0.85490202903747559)
Offsets("dispellable")
Common("padding", "integer", 4, 0, 20)
Common("swipeAlpha", "number", 0.6, 0, 1)
Common("countdownMode", "enum", "legacy", nil, nil, { "new", "legacy" })

-- Normal/open-world controls and Epic controls are independently saved.
for _,leaf in ipairs(sections["nameplates.common"]) do
    local copy={}
    for key,value in pairs(leaf) do copy[key]=value end
    copy.path=leaf.path:gsub("^nameplates%.common%.","nameplates.epicBattleground.")
    sections["nameplates.epicBattleground"][#sections["nameplates.epicBattleground"]+1]=copy
    core.NameplateEpicPaths[leaf.path]=copy.path
    core.NameplateOriginalPaths[copy.path]=leaf.path
end
private.settings = {ownerID="nameplates",schemaVersion=2,sections=sections}
