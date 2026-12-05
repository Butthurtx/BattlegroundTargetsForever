-- Raid-only custom frames. Public settings; live values go to native widgets.
local _, core = ...
local module = core.modules.raidframes
local sections = { "raidframes.common", "raidframes.auras", "raidframes.objectives" }
local tabs = {}
for index, key in ipairs({ "global", "auras", "objectives" }) do
    tabs[index] = {
        ownerID = "raidframes", hostFeatureID = "raidframes", hostSurfaceKind = "raid",
        subTabID = key, fragmentID = "raidframes." .. key,
        routeOrder = index * 100, fragmentOrder = 100,
        labelKey = index == 1 and "GLOBAL SETTINGS" or index == 2 and "AURAS" or "DEBUFFS & OBJECTIVES",
        constructorID = "raidframes.ui." .. key,
        reads = sections, writes = sections,
        generationSet = { "settings.raidframes.common", "settings.raidframes.auras", "settings.raidframes.objectives" },
    }
end
module.descriptor = {
    id = "raidframes", addonName = "BlitzFramesTwoForever", version = "2.3.0",
    api = { major = 1, minMinor = 27 }, kind = "hostFeature", conflicts = {},
    settings = {
        ownerID = "raidframes", schemaVersion = 3,
        sections = { ["raidframes.common"] = {
            { path = "raidframes.common.enabled", type = "boolean", default = false,
              validate = "boolean", export = true, affectsDemand = false, affectsGeometry = false },
            { path = "raidframes.common.performanceMode", type = "boolean", default = true,
              validate = "boolean", export = true, affectsDemand = false, affectsGeometry = false },
            { path = "raidframes.common.layout", type = "enum", default = "tall",
              validate = "stringChoice", choices = { "tall", "wide" },
              export = true, affectsDemand = false, affectsGeometry = true },
            { path = "raidframes.common.showRoleIcons", type = "enum", default = "small",
              validate = "stringChoice", choices = { "none", "small", "large" },
              export = true, affectsDemand = false, affectsGeometry = false },
            -- BTF: our side's spec (talent tree) icon in place of the role icon.
            { path = "raidframes.common.showSpecIcons", type = "boolean", default = true,
              validate = "boolean", export = true, affectsDemand = false, affectsGeometry = false },
            { path = "raidframes.common.powerMode", type = "enum", default = "healer",
              validate = "stringChoice", choices = { "none", "healer", "all" },
              export = true, affectsDemand = false, affectsGeometry = false },
            { path = "raidframes.common.width", type = "integer", default = 100,
              validate = "integerRange", range = { min = 60, max = 200 },
              export = true, affectsDemand = false, affectsGeometry = true },
            { path = "raidframes.common.height", type = "integer", default = 40,
              validate = "integerRange", range = { min = 24, max = 160 },
              export = true, affectsDemand = false, affectsGeometry = true },
            { path = "raidframes.common.spacing", type = "integer", default = 3,
              validate = "integerRange", range = { min = 0, max = 20 },
              export = true, affectsDemand = false, affectsGeometry = true },
            { path = "raidframes.common.rangeOpacity", type = "number", default = .35,
              validate = "numberRange", range = { min = 0, max = 1 },
              export = true, affectsDemand = false, affectsGeometry = false },
            { path = "raidframes.common.offsetX", type = "integer", default = -420,
              validate = "integerRange", range = { min = -2000, max = 2000 },
              export = true, affectsDemand = false, affectsGeometry = true },
            { path = "raidframes.common.offsetY", type = "integer", default = 100,
              validate = "integerRange", range = { min = -1200, max = 1200 },
              export = true, affectsDemand = false, affectsGeometry = true },
        } },
    },
    tabs = tabs, channels = {}, drivers = {},
    demand = { rules = {} },
}

-- Configured menu intent shares the live runtime's overall frame gate.
-- Individual aura choices are retained while Custom Raid Frames is off.
module.HeaderGroups = {
    ["raidframes"] = {"raidframes.common.enabled"},
    ["raidframes.auras"] = {"raidframes.auras.offensive.enabled",
        "raidframes.auras.defensive.enabled", "raidframes.auras.healing.enabled"},
    ["raidframes.objectives"] = {"raidframes.auras.debuffs.normalEnabled",
        "raidframes.auras.debuffs.importantEnabled", "raidframes.auras.debuffs.ccEnabled",
        "raidframes.objectives.enabled"},
}
function core.RaidFrameModuleEnabled(venue)
    return core.candidateByID.raidframes ~= nil
        and (venue and module.Venues:Desired("raidframes.common.enabled",venue)==true
            or not venue and (module.Venues:Desired("raidframes.common.enabled","battleground")==true
                or module.Venues:Desired("raidframes.common.enabled","epicBattleground")==true))
end
function core.RaidFramePageEnabled(pageID,venue)
    venue=venue or "battleground"
    if not core.RaidFrameModuleEnabled(venue) then return false end
    for _, path in ipairs(module.HeaderGroups[pageID] or {}) do
        local tier = path:match("^raidframes%.auras%.debuffs%.")
        if not (venue~="battleground" and path=="raidframes.objectives.enabled")
            and module.Venues:Desired(path,venue) == true
            and (not tier or module.Venues:Desired("raidframes.auras.debuffs.enabled",venue) == true) then
            return true
        end
    end
    return false
end

-- Ten keeps the established width/height. Eight copies the former shared
-- profile once, then remains independent. Other untouched sizes inherit ten.
for _,key in ipairs({"small","eight","large","epic","duel"}) do
    local prefix="raidframes.common.sizes."..key.."."
    local common=module.descriptor.settings.sections["raidframes.common"]
    common[#common+1]={path=prefix.."custom",type="boolean",default=key=="eight",
        validate="boolean",export=true,affectsDemand=false,affectsGeometry=true}
    common[#common+1]={path=prefix.."width",type="integer",default=100,
        validate="integerRange",range={min=60,max=200},export=true,affectsDemand=false,affectsGeometry=true}
    common[#common+1]={path=prefix.."height",type="integer",default=40,
        validate="integerRange",range={min=24,max=160},export=true,affectsDemand=false,affectsGeometry=true}
    common[#common+1]={path=prefix.."layout",type="enum",default=key=="epic" and "wide" or "tall",
        validate="stringChoice",choices={"tall","wide"},export=true,affectsDemand=false,affectsGeometry=true}
end

-- Each orientation has its own anchor. Untouched anchors inherit the legacy
-- placement without tying subsequent moves in different profiles together.
for _,key in ipairs({"small","eight","medium","large","epic","duel"}) do
    for _,mode in ipairs({"tall","wide"}) do
        local prefix="raidframes.common.positions."..key.."."..mode.."."
        local common=module.descriptor.settings.sections["raidframes.common"]
        common[#common+1]={path=prefix.."custom",type="boolean",default=false,
            validate="boolean",export=true,affectsDemand=false,affectsGeometry=true}
        common[#common+1]={path=prefix.."x",type="integer",default=-420,
            validate="integerRange",range={min=-2000,max=2000},export=true,affectsDemand=false,affectsGeometry=true}
        common[#common+1]={path=prefix.."y",type="integer",default=100,
            validate="integerRange",range={min=-1200,max=1200},export=true,affectsDemand=false,affectsGeometry=true}
    end
end

local auras = {}
module.descriptor.settings.sections["raidframes.auras"] = auras
local function Aura(key, kind, default, minimum, maximum, choices)
    local leaf = {path="raidframes.auras."..key, type=kind, default=default,
        validate=kind=="boolean" and "boolean" or kind=="enum" and "stringChoice"
            or kind=="integer" and "integerRange" or "numberRange",
        export=true, affectsDemand=false, affectsGeometry=false}
    if choices then leaf.choices=choices end
    if minimum then leaf.range={min=minimum,max=maximum} end
    auras[#auras+1]=leaf
end
local defaultPlacements = {offensive="topright",defensive="topright",debuffs="bottomleft",healing="bottomright"}
-- Current menu choices only; this independent beta has no old-style import.
for _, key in ipairs({"offensive","defensive","debuffs","healing"}) do
    Aura(key..".enabled", "boolean", true)
    Aura(key..".iconSize", "integer", 18, 12, 64)
    Aura(key..".countdownSize", "integer", 10, 6, 32)
    Aura(key..".artStyle", "enum", "square", nil, nil, {"square","circle"})
    Aura(key..".placement", "enum", defaultPlacements[key], nil, nil, {defaultPlacements[key]})
    Aura(key..".borderStyle","enum","solid",nil,nil,{"none","solid","closeHalo"})
    if key~="debuffs" then
        for _, channel in ipairs({"Red","Green","Blue"}) do Aura(key..".colour"..channel, "number", 0, 0, 1) end
    end
    Aura(key..".offsetX", "integer", 0, -200, 200)
    Aura(key..".offsetY", "integer", 0, -200, 200)
end
Aura("debuffs.importantIconSize", "integer", 24, 12, 64)
Aura("debuffs.importantCountdownSize", "integer", 12, 6, 32)
Aura("debuffs.importantArtStyle", "enum", "square", nil, nil, {"square","circle"})
Aura("debuffs.bigIconSize", "integer", 28, 12, 64)
Aura("debuffs.bigCountdownSize", "integer", 12, 6, 32)
Aura("debuffs.bigArtStyle", "enum", "square", nil, nil, {"square","circle"})
-- The old enabled leaf remains an import/API compatibility parent. Menus
-- expose each tier independently and automatically enable that parent.
for _, tier in ipairs({"normalEnabled","importantEnabled","ccEnabled"}) do
    Aura("debuffs."..tier, "boolean", true)
end
Aura("debuffs.normalFilter", "enum", "all", nil, nil, {"all","dispellable"})
Aura("padding", "integer", 4, 0, 20)
Aura("swipeAlpha", "number", .6, 0, 1)
Aura("countdownMode", "enum", "legacy", nil, nil, {"new","legacy"})
-- Battleground Targets Forever: debuffs inside the frame (bottom-left) or
-- outside it, their bottom-left corner on the frame's bottom-right corner.
Aura("debuffs.position", "enum", "inside", nil, nil, {"inside","outside"})

local objectives = {}
module.descriptor.settings.sections["raidframes.objectives"] = objectives
local function Objective(key,kind,default,minimum,maximum,choices)
    local leaf={path="raidframes.objectives."..key,type=kind,default=default,
        validate=kind=="boolean" and "boolean" or kind=="enum" and "stringChoice"
            or kind=="integer" and "integerRange" or "numberRange",
        export=true,affectsDemand=key=="enabled",affectsGeometry=false}
    if choices then leaf.choices=choices end
    if minimum then leaf.range={min=minimum,max=maximum} end
    objectives[#objectives+1]=leaf
end
Objective("enabled","boolean",true)
Objective("iconSize","integer",18,12,64)
Objective("textSize","integer",10,6,24)
Objective("artStyle","enum","square",nil,nil,{"square","circle"})
Objective("placement","enum","topleft",nil,nil,{"topleft"})
Objective("borderStyle","enum","blitzBorder",nil,nil,{"none","solid","closeHalo","blitzBorder"})
for _,channel in ipairs({"Red","Green","Blue"}) do Objective("colour"..channel,"number",1,0,1) end
Objective("offsetX","integer",0,-200,200)
Objective("offsetY","integer",0,-200,200)

-- Separate Epic options begin as a one-time copy of the established profile.
-- Old size/layout/position paths already distinguish forty players and remain authoritative.
local scopedCommon={enabled=true,showRoleIcons=true,showSpecIcons=true,powerMode=true,spacing=true,rangeOpacity=true}
for _,section in ipairs({"common","auras","objectives"}) do
    local sectionID="raidframes.epic."..section
    local leaves={}
    for _,leaf in ipairs(module.descriptor.settings.sections["raidframes."..section]) do
        local suffix=leaf.path:match("^raidframes%.common%.(.+)$")
        if section~="common" or scopedCommon[suffix] then
            local copy={}
            for key,value in pairs(leaf) do copy[key]=value end
            copy.path=leaf.path:gsub("^raidframes%.","raidframes.epic.")
            leaves[#leaves+1]=copy
            module.Venues.paths[leaf.path]=copy.path
            module.Venues.originals[copy.path]=leaf.path
        end
    end
    module.descriptor.settings.sections[sectionID]=leaves
end
for index,key in ipairs({"global","auras","objectives"}) do
    local base=tabs[index]
    local reads={"raidframes.common","raidframes.epic.common","raidframes.epic.auras","raidframes.epic.objectives"}
    tabs[#tabs+1]={ownerID="raidframes",hostFeatureID="raidframes",hostSurfaceKind="raid",
        subTabID=index==1 and "epicBattleground" or "epicBattleground."..key,
        fragmentID="raidframes.epic."..key,routeOrder=300+index*100,fragmentOrder=100,
        labelKey=base.labelKey,constructorID=base.constructorID,reads=reads,writes=reads,
        generationSet={"settings.raidframes.common","settings.raidframes.epic.common",
            "settings.raidframes.epic.auras","settings.raidframes.epic.objectives"}}
end

-- Battleground Targets Forever: a separate Dueling set, copied like the Epic
-- one (same leaves, under raidframes.duel.*). Saved profiles start it as a
-- copy of their current battleground values (Settings/Store.lua).
module.Venues.duelPaths,module.Venues.duelOriginals={},{}
for _,section in ipairs({"common","auras","objectives"}) do
    local leaves={}
    for _,leaf in ipairs(module.descriptor.settings.sections["raidframes."..section]) do
        local suffix=leaf.path:match("^raidframes%.common%.(.+)$")
        if section~="common" or scopedCommon[suffix] then
            local copy={}
            for key,value in pairs(leaf) do copy[key]=value end
            copy.path=(leaf.path:gsub("^raidframes%.","raidframes.duel."))
            leaves[#leaves+1]=copy
            module.Venues.duelPaths[leaf.path]=copy.path
            module.Venues.duelOriginals[copy.path]=leaf.path
            module.Venues.originals[copy.path]=leaf.path
        end
    end
    module.descriptor.settings.sections["raidframes.duel."..section]=leaves
end

for index,key in ipairs({"global","auras","objectives"}) do
    local base=tabs[index]
    local reads={"raidframes.common","raidframes.duel.common","raidframes.duel.auras","raidframes.duel.objectives"}
    tabs[#tabs+1]={ownerID="raidframes",hostFeatureID="raidframes",hostSurfaceKind="raid",
        subTabID=index==1 and "dueling" or "dueling."..key,
        fragmentID="raidframes.duel."..key,routeOrder=800+index*10,fragmentOrder=100,
        labelKey=index==1 and "Dueling" or base.labelKey,constructorID=base.constructorID,reads=reads,writes=reads,
        generationSet={"settings.raidframes.common","settings.raidframes.duel.common",
            "settings.raidframes.duel.auras","settings.raidframes.duel.objectives"}}
end

-- Append after the Epic copies: only ordinary battlegrounds gain the
-- third mode and its own per-size positions. Existing presets stay intact.
local common=module.descriptor.settings.sections["raidframes.common"]
for _,leaf in ipairs(common) do
    if leaf.path=="raidframes.common.sizes.eight.layout" then
        leaf.choices={"tall","wide","single"}
    end
    -- Battleground Targets Forever: Epic has one column, groups side by side
    -- and groups four to a band ("wide" stays valid for older profiles).
    if leaf.path=="raidframes.common.sizes.epic.layout" then
        leaf.choices={"tall","wide","single","blocks"}
    end
end
local extraPositions={}
for _,key in ipairs({"small","eight","medium","large","epic"}) do
    extraPositions[#extraPositions+1]="raidframes.common.positions."..key..".single."
end
extraPositions[#extraPositions+1]="raidframes.common.positions.epic.blocks."
for _,prefix in ipairs(extraPositions) do
    common[#common+1]={path=prefix.."custom",type="boolean",default=false,
        validate="boolean",export=true,affectsDemand=false,affectsGeometry=true}
    common[#common+1]={path=prefix.."x",type="integer",default=-420,
        validate="integerRange",range={min=-2000,max=2000},export=true,affectsDemand=false,affectsGeometry=true}
    common[#common+1]={path=prefix.."y",type="integer",default=100,
        validate="integerRange",range={min=-1200,max=1200},export=true,affectsDemand=false,affectsGeometry=true}
end
