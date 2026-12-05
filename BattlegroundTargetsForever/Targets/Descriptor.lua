-- Complete cold Targets descriptor. Core validates it atomically and no
-- runner, frame, source, or surface is materialized during registration.
local _, private = ...
private = private.modules.targets

local targetsSettings = {
    ownerID = "targets",
    schemaVersion = 7,
    sections = {
        ["targets.common"] = {
            {
                path = "targets.common.showHeadings",
                type = "boolean", default = true, validate = "boolean",
                export = true, affectsDemand = false, affectsGeometry = false,
            },
            {
                path = "targets.common.showStatuses",
                type = "boolean", default = true, validate = "boolean",
                export = true, affectsDemand = false, affectsGeometry = false,
            },
            {
                path = "targets.common.textSize",
                type = "integer", default = 12, validate = "integerRange",
                range = { min = 8, max = 32 },
                export = true, affectsDemand = false, affectsGeometry = false,
            },
            {
                path = "targets.common.cycleMouseoverOnly",
                type = "boolean", default = false, validate = "boolean",
                export = true, affectsDemand = false, affectsGeometry = false,
            },
            {
                path = "targets.common.rightClickPing",
                type = "boolean", default = false, validate = "boolean",
                export = true, affectsDemand = false, affectsGeometry = false,
            },
            {
                path = "targets.common.clearTargetOnLeftClick",
                type = "boolean", default = false, validate = "boolean",
                export = true, affectsDemand = false, affectsGeometry = false,
            },
            {
                path = "targets.common.entryAnimations",
                type = "boolean", default = true, validate = "boolean",
                export = true, affectsDemand = false, affectsGeometry = false,
            },
            {
                path = "targets.common.customMacro1",
                type = "string", default = "", validate = "stringLength",
                range = { min = 0, max = 1023 }, export = true,
                affectsDemand = false, affectsGeometry = false,
            },
            {
                path = "targets.common.customMacro2",
                type = "string", default = "", validate = "stringLength",
                range = { min = 0, max = 1023 }, export = true,
                affectsDemand = false, affectsGeometry = false,
            },
            {
                path = "targets.common.customMacro3",
                type = "string", default = "", validate = "stringLength",
                range = { min = 0, max = 1023 }, export = true,
                affectsDemand = false, affectsGeometry = false,
            },
            {
                path = "targets.common.customMacro4",
                type = "string", default = "", validate = "stringLength",
                range = { min = 0, max = 1023 }, export = true,
                affectsDemand = false, affectsGeometry = false,
            },
        },
        ["targets.battleground"] = {
            {
                path = "targets.battleground.enabled",
                type = "boolean", default = true, validate = "boolean",
                export = true, affectsDemand = true, affectsGeometry = false,
            },
            {
                path = "targets.battleground.enemy.enabled",
                type = "boolean", default = true, validate = "boolean",
                export = true, affectsDemand = true, affectsGeometry = false,
            },
            {
                path = "targets.battleground.enemy.showRoleIcons",
                type = "enum", default = "small", validate = "stringChoice",
                choices = { "none", "small", "large" },
                export = true, affectsDemand = true, affectsGeometry = false,
            },
            {
                path = "targets.battleground.enemy.teamTargeting",
                type = "enum", default = "small", validate = "stringChoice",
                choices = { "none", "small", "large" },
                export = true, affectsDemand = true, affectsGeometry = false,
            },
            {
                -- Ability polling is explicitly normal-BG only; Epic stays plate-owned.
                path = "targets.battleground.enemy.rangeMode",
                type = "enum", default = "nameplate", validate = "stringChoice",
                choices = { "off", "nameplate", "ability" },
                export = true, affectsDemand = true, affectsGeometry = false,
            },
            {
                path = "targets.battleground.enemy.rangeOpacity",
                type = "number", default = 0.15, validate = "numberRange",
                range = { min = 0, max = 1 },
                export = true, affectsDemand = false, affectsGeometry = false,
            },
            {
                path = "targets.battleground.enemy.requestedCapacity",
                type = "integer", default = 40, validate = "integerRange",
                range = { min = 1, max = 40 },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            {
                path = "targets.battleground.enemy.barGeometry",
                type = "record", validate = "targetsBarGeometry",
                default = { width = 235, height = 35, spacing = 3 },
                range = {
                    width = { min = 80, max = 600 },
                    height = { min = 8, max = 100 },
                    spacing = { min = 0, max = 30 },
                },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            {
                path = "targets.battleground.enemy.layout", type = "enum", default = "single",
                validate = "stringChoice", choices = { "single", "columns" },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            {
                path = "targets.battleground.enemy.placement",
                type = "placement", validate = "framePlacement",
                default = {
                    point = "TOPLEFT", relativePoint = "RIGHT",
                    x = -502, y = 68,
                },
                range = {
                    x = { min = -8192, max = 8192 },
                    y = { min = -8192, max = 8192 },
                },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            {
                path = "targets.battleground.friendly.enabled",
                type = "boolean", default = false, validate = "boolean",
                export = true, affectsDemand = true, affectsGeometry = false,
            },
            {
                path = "targets.battleground.friendly.requestedCapacity",
                type = "integer", default = 40, validate = "integerRange",
                range = { min = 1, max = 40 },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            {
                path = "targets.battleground.friendly.useEnemySettings",
                type = "boolean", default = false, validate = "boolean",
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            {
                path = "targets.battleground.friendly.barGeometry",
                type = "record", validate = "targetsBarGeometry",
                default = { width = 240, height = 35, spacing = 3 },
                range = {
                    width = { min = 80, max = 600 },
                    height = { min = 8, max = 100 },
                    spacing = { min = 0, max = 30 },
                },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            {
                path = "targets.battleground.friendly.layout", type = "enum", default = "single",
                validate = "stringChoice", choices = { "single", "columns" },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            {
                path = "targets.battleground.friendly.placement",
                type = "placement", validate = "framePlacement",
                default = {
                    point = "TOPLEFT", relativePoint = "LEFT",
                    x = 285, y = 68,
                },
                range = {
                    x = { min = -8192, max = 8192 },
                    y = { min = -8192, max = 8192 },
                },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
        },
        ["targets.epicBattleground"] = {
            {
                path = "targets.epicBattleground.enabled",
                type = "boolean", default = true, validate = "boolean",
                export = true, affectsDemand = true, affectsGeometry = false,
            },
            {
                path = "targets.epicBattleground.enemy.enabled",
                type = "boolean", default = true, validate = "boolean",
                export = true, affectsDemand = true, affectsGeometry = false,
            },
            {
                path = "targets.epicBattleground.enemy.showRoleIcons",
                type = "enum", default = "small", validate = "stringChoice",
                choices = { "none", "small", "large" },
                export = true, affectsDemand = true, affectsGeometry = false,
            },
            {
                path = "targets.epicBattleground.enemy.teamTargeting",
                type = "enum", default = "none", validate = "stringChoice",
                choices = { "none", "small", "large" },
                export = true, affectsDemand = true, affectsGeometry = false,
            },
            {
                -- Epic keeps Off/Nameplate only; no spell-range collector.
                path = "targets.epicBattleground.enemy.rangeMode",
                type = "enum", default = "nameplate", validate = "stringChoice",
                choices = { "off", "nameplate" },
                export = true, affectsDemand = true, affectsGeometry = false,
            },
            {
                path = "targets.epicBattleground.enemy.rangeOpacity",
                type = "number", default = 0.35, validate = "numberRange",
                range = { min = 0, max = 1 },
                export = true, affectsDemand = false, affectsGeometry = false,
            },
            {
                path = "targets.epicBattleground.enemy.requestedCapacity",
                type = "integer", default = 40, validate = "integerRange",
                range = { min = 1, max = 40 },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            {
                path = "targets.epicBattleground.enemy.barGeometry",
                type = "record", validate = "targetsBarGeometry",
                default = { width = 150, height = 20, spacing = 3 },
                range = {
                    width = { min = 80, max = 600 },
                    height = { min = 8, max = 70 },
                    spacing = { min = 0, max = 30 },
                },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            {
                path = "targets.epicBattleground.enemy.columnEvery",
                type = "integer", default = 10, validate = "integerChoice",
                choices = { 0, 5, 10, 20 },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            -- Battleground Targets Forever: Epic's one column, groups of five
            -- side by side, or four groups of five to a band.
            {
                path = "targets.epicBattleground.enemy.layout", type = "enum", default = "single",
                validate = "stringChoice", choices = { "single", "columns", "blocks" },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            {
                path = "targets.epicBattleground.enemy.placement",
                type = "placement", validate = "framePlacement",
                default = {
                    point = "TOPLEFT", relativePoint = "RIGHT",
                    x = -544, y = 168,
                },
                range = {
                    x = { min = -8192, max = 8192 },
                    y = { min = -8192, max = 8192 },
                },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            {
                path = "targets.epicBattleground.friendly.enabled",
                type = "boolean", default = false, validate = "boolean",
                export = true, affectsDemand = true, affectsGeometry = false,
            },
            {
                path = "targets.epicBattleground.friendly.requestedCapacity",
                type = "integer", default = 40, validate = "integerRange",
                range = { min = 1, max = 40 },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            {
                path = "targets.epicBattleground.friendly.useEnemySettings",
                type = "boolean", default = true, validate = "boolean",
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            {
                path = "targets.epicBattleground.friendly.barGeometry",
                type = "record", validate = "targetsBarGeometry",
                default = { width = 240, height = 18, spacing = 3 },
                range = {
                    width = { min = 80, max = 600 },
                    height = { min = 8, max = 70 },
                    spacing = { min = 0, max = 30 },
                },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            {
                path = "targets.epicBattleground.friendly.columnEvery",
                type = "integer", default = 0, validate = "integerChoice",
                choices = { 0, 5, 10, 20 },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            -- Battleground Targets Forever: Epic's one column, groups of five
            -- side by side, or four groups of five to a band.
            {
                path = "targets.epicBattleground.friendly.layout", type = "enum", default = "single",
                validate = "stringChoice", choices = { "single", "columns", "blocks" },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
            {
                path = "targets.epicBattleground.friendly.placement",
                type = "placement", validate = "framePlacement",
                default = {
                    point = "TOPLEFT", relativePoint = "LEFT",
                    x = 132, y = 168,
                },
                range = {
                    x = { min = -8192, max = 8192 },
                    y = { min = -8192, max = 8192 },
                },
                export = true, affectsDemand = false, affectsGeometry = true,
            },
        },
    },
}

-- Each venue owns its name and ping presentation defaults.
local function AddRolePresentation(
    sectionID, role, nameSize, headingSize,
    objectiveSize, powerDefault, options)
    local section = targetsSettings.sections[sectionID]
    local prefix = sectionID .. "." .. role
    section[#section + 1] = {
        path = prefix .. ".labelAlignment", type = "enum", default = "middle",
        validate = "stringChoice", choices = { "left", "middle" },
        export = true, affectsDemand = false, affectsGeometry = false,
    }
    section[#section + 1] = {
        path = prefix .. ".nameTextSize", type = "integer",
        default = nameSize, validate = "integerRange",
        range = { min = 6, max = 32 }, export = true,
        affectsDemand = false, affectsGeometry = false,
    }
    section[#section + 1] = {
        path = prefix .. ".headingTextSize", type = "integer",
        default = headingSize, validate = "integerRange",
        range = { min = 8, max = 32 }, export = true,
        affectsDemand = false, affectsGeometry = false,
    }
    section[#section + 1] = {
        path = prefix .. ".objectiveTextSize", type = "integer",
        default = objectiveSize, validate = "integerRange",
        range = { min = 8, max = 32 }, export = true,
        affectsDemand = false, affectsGeometry = false,
    }
    -- Battleground Targets Forever: crowd control drawn over the class icon.
    section[#section + 1] = {
        path = prefix .. ".ccOnIcon", type = "boolean", default = true,
        validate = "boolean", export = true,
        affectsDemand = false, affectsGeometry = false,
    }
    -- Battleground Targets Forever: enemy bars in the raid-frame style.
    section[#section + 1] = {
        path = prefix .. ".raidStyle", type = "boolean", default = false,
        validate = "boolean", export = true,
        affectsDemand = false, affectsGeometry = true,
    }
    -- Battleground Targets Forever: objective icon offset, e.g. outside the bar.
    for _, axis in ipairs({ "X", "Y" }) do
        section[#section + 1] = {
            path = prefix .. ".objectiveOffset" .. axis, type = "integer", default = 0,
            validate = "integerRange", range = { min = -200, max = 200 }, export = true,
            affectsDemand = false, affectsGeometry = true,
        }
    end
    section[#section + 1] = {
        path = prefix .. ".classArtType", type = "enum", default = "icon",
        -- Artwork remains a workshop experiment for this release.
        validate = "stringChoice", choices = { "none", "icon" }, export = true,
        affectsDemand = false, affectsGeometry = true,
    }
    section[#section + 1] = {
        path = prefix .. ".hideFactionInfo", type = "boolean", default = false,
        validate = "boolean", export = true,
        affectsDemand = false, affectsGeometry = false,
    }
    section[#section + 1] = {
        path = prefix .. ".frameLocked", type = "boolean", default = false,
        validate = "boolean", export = true,
        affectsDemand = false, affectsGeometry = false,
    }
    section[#section + 1] = {
        path = prefix .. ".pingEnabled", type = "boolean", default = false,
        validate = "boolean", export = true,
        affectsDemand = false, affectsGeometry = true,
    }
    section[#section + 1] = {
        path = prefix .. ".pingZoom", type = "number", default = 1.15,
        validate = "numberRange", range = { min = 1, max = 3 },
        export = true, affectsDemand = false, affectsGeometry = true,
    }
    section[#section + 1] = {
        path = prefix .. ".pingLeftAction", type = "enum",
        default = options.pingLeft,
        validate = "stringChoice",
        choices = role == "enemy"
            and { "Attack", "Warning", "Assist", "OnMyWay" }
            or { "Assist", "OnMyWay" },
        export = true, affectsDemand = false, affectsGeometry = false,
    }
    section[#section + 1] = {
        path = prefix .. ".pingRightAction", type = "enum",
        default = options.pingRight,
        validate = "stringChoice",
        choices = role == "enemy"
            and { "Attack", "Warning", "Assist", "OnMyWay" }
            or { "Assist", "OnMyWay" },
        export = true, affectsDemand = false, affectsGeometry = false,
    }
    if role == "enemy" then
        -- Enemy power is shown for all or none; no specialization inference.
        section[#section + 1] = {
            path = prefix .. ".powerMode", type = "enum",
            default = powerDefault, validate = "stringChoice",
            choices = { "none", "all" }, export = true,
            affectsDemand = true, affectsGeometry = false,
        }
    else
        section[#section + 1] = {
            path = prefix .. ".powerEnabled", type = "boolean",
            default = powerDefault, validate = "boolean", export = true,
            affectsDemand = true, affectsGeometry = false,
        }
        section[#section + 1] = {
            path = prefix .. ".showRoleIcons", type = "enum", default = "small",
            validate = "stringChoice", choices = { "none", "small", "large" },
            export = true, affectsDemand = true, affectsGeometry = false,
        }
    end
end

-- Default placements (author, 2026-09-29; refreshed 2026-09-30) hang off the
-- screen's side and its vertical middle, not its bottom-left corner, so a new
-- profile's stacks sit the same distance from the edge on any display: enemies
-- right, friendlies left (the epic friendlies were measured from the right and
-- would start off-screen on a narrower display). The author's own layout,
-- measured on a 2133 x 1200 UIParent; each venue's two stacks share one height
-- (68 and 168). A drag adds to the offsets and keeps the anchor.
AddRolePresentation("targets.battleground", "enemy", 9, 16, 16, "none",
    { pingLeft = "Warning", pingRight = "Attack" })
AddRolePresentation("targets.battleground", "friendly", 12, 12, 16, true,
    { pingLeft = "Assist", pingRight = "Assist" })
AddRolePresentation("targets.epicBattleground", "enemy", 12, 12, 15, "none",
    { pingLeft = "Attack", pingRight = "Warning" })
AddRolePresentation("targets.epicBattleground", "friendly", 12, 12, 16, true,
    { pingLeft = "Assist", pingRight = "Assist" })

-- Battleground Targets Forever: a separate Dueling set, a copy of every
-- ordinary-battleground leaf (enemy and friendly). Saved profiles start it as
-- a copy of their current battleground values (Settings/Store.lua).
do
    local leaves = {}
    for _, leaf in ipairs(targetsSettings.sections["targets.battleground"]) do
        local copy = {}
        for key, value in pairs(leaf) do copy[key] = value end
        copy.path = (leaf.path:gsub("^targets%.battleground%.", "targets.dueling."))
        leaves[#leaves + 1] = copy
    end
    -- The duel countdown/winner banner: size and position.
    leaves[#leaves + 1] = {
        path = "targets.dueling.bannerScale", type = "number", default = 1,
        validate = "numberRange", range = { min = 0.5, max = 2.5 }, export = true,
        affectsDemand = false, affectsGeometry = false,
    }
    for _, axis in ipairs({ "X", "Y" }) do
        leaves[#leaves + 1] = {
            path = "targets.dueling.bannerOffset" .. axis, type = "integer", default = 0,
            validate = "integerRange", range = { min = -1200, max = 1200 }, export = true,
            affectsDemand = false, affectsGeometry = false,
        }
    end
    -- The duel opponent's class/CC icon has its own size and offset.
    for _, role in ipairs({ "enemy", "friendly" }) do
        local prefix = "targets.dueling." .. role
        leaves[#leaves + 1] = {
            path = prefix .. ".classIconSize", type = "integer", default = 26,
            validate = "integerRange", range = { min = 8, max = 120 }, export = true,
            affectsDemand = false, affectsGeometry = true,
        }
        for _, axis in ipairs({ "X", "Y" }) do
            leaves[#leaves + 1] = {
                path = prefix .. ".classIconOffset" .. axis, type = "integer", default = 0,
                validate = "integerRange", range = { min = -300, max = 300 }, export = true,
                affectsDemand = false, affectsGeometry = true,
            }
        end
    end
    targetsSettings.sections["targets.dueling"] = leaves
end

local targetsTabs = {
    {ownerID="targets",hostFeatureID="targets",hostSurfaceKind="targets",subTabID="dueling",
        fragmentID="targets.dueling",routeOrder=350,fragmentOrder=100,labelKey="Dueling",
        constructorID="targets.ui.dueling",
        reads={"targets.common","targets.dueling"},writes={"targets.common","targets.dueling"},
        generationSet={"settings.targets.common","settings.targets.dueling"}},
    {
        ownerID = "targets", hostFeatureID = "targets",
        hostSurfaceKind = "targets", subTabID = "bars",
        fragmentID = "targets.bars", routeOrder = 200,
        fragmentOrder = 100, labelKey = "TAB_BATTLEGROUNDS",
        constructorID = "targets.ui.bars",
        reads = { "targets.common", "targets.battleground" },
        writes = { "targets.common", "targets.battleground" },
        generationSet = {
            "settings.targets.common", "settings.targets.battleground",
        },
    },
    {
        ownerID = "targets", hostFeatureID = "targets",
        hostSurfaceKind = "targets", subTabID = "epicBattleground",
        fragmentID = "targets.epicBattleground", routeOrder = 300,
        fragmentOrder = 100, labelKey = "TAB_EPIC_BATTLEGROUND",
        constructorID = "targets.ui.epicBattleground",
        reads = { "targets.common", "targets.epicBattleground" },
        writes = { "targets.common", "targets.epicBattleground" },
        generationSet = {
            "settings.targets.common",
            "settings.targets.epicBattleground",
        },
    },
    {
        ownerID = "targets", hostFeatureID = "targets",
        hostSurfaceKind = "targets", subTabID = "keybindings",
        fragmentID = "targets.keybindings", routeOrder = 450,
        fragmentOrder = 100, labelKey = "TAB_KEYBINDINGS",
        constructorID = "targets.ui.keybindings",
        reads = { "targets.common", "core.bindings" },
        writes = { "targets.common", "core.bindings" },
        generationSet = {
            "settings.targets.common", "settings.core.bindings",
        },
    },
}


-- Settings and option tabs register here; native data belongs to Map/Effects.
private.descriptor = {
    id = "targets",
    addonName = "BlitzFramesTwoForever",
    version = "0.1.0",
    api = { major = 1, minMinor = 26 },
    kind = "hostFeature",
    -- This is the BlitzFramesTwoForever folder now: the old addon cannot load beside it.
    conflicts = {},
    settings = targetsSettings,
    tabs = targetsTabs,
    channels = {},
    drivers = {},
    demand = { rules = {} },
}
