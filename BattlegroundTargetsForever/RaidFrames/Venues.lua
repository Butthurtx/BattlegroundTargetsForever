-- Public saved options, resolved at existing context/settings boundaries.
-- Geometry already has separate size/orientation anchors; those paths stay put.
local _,core=...
local module=core.modules.raidframes
local Settings=core.facade.Settings
local Venues={paths={},originals={}}
module.Venues=Venues
function Venues:ForProfile(key)
    return key=="epic" and "epicBattleground" or key=="duel" and "dueling" or "battleground"
end
function Venues:UIProfile(venue)
    return venue=="epicBattleground" and "epic" or venue=="dueling" and "duel" or "eight"
end
function Venues:Owner(path)
    if path:match("^raidframes%.duel%.") then return "dueling" end
    return path:match("^raidframes%.epic%.") and "epicBattleground" or "battleground"
end
function Venues:Current()
    if core.IsSuiteTestWanted() then
        local venue=core.GetSuiteTestVenue()
        if venue=="battleground" or venue=="epicBattleground" or venue=="dueling" then return venue end
    end
    return module.Runtime and module.Runtime.settingsVenue
        or (core.environmentSession and core.environmentSession.venue=="epicBattleground"
            and "epicBattleground" or "battleground")
end
function Venues:Path(path,venue)
    assert(venue=="battleground" or venue=="epicBattleground" or venue=="dueling","BlitzFramesTwoBeta: functional raid venue required")
    if venue=="dueling" then return self.duelPaths and self.duelPaths[path] or path end
    if venue=="epicBattleground" and self.paths[path] then return self.paths[path] end
    return path
end
function Venues:Get(path,venue)
    venue=venue or self:Current()
    if path=="raidframes.objectives.enabled" and venue~="battleground" then return false end
    return Settings:Get(self:Path(path,venue))
end
function Venues:Desired(path,venue) return core.GetDesiredSetting(self:Path(path,venue or self:Current())) end
local views={}
function Venues:Values(venue)
    venue=venue or self:Current()
    if not views[venue] then
        views[venue]=setmetatable({},{__index=function(_,path) return self:Get(path,venue) end})
    end
    return views[venue]
end
function Venues:Row(row)
    if row and row.settingsVenue then return row.settingsVenue end
    return row and row.sizeProfile and self:ForProfile(row.sizeProfile) or self:Current()
end
-- Size/anchor paths predate the venue split. Each mode owns its geometry;
-- eight's dimensions are an icon-scaling baseline only for normal profiles.
local function SharedGeometry(path,venue)
    local profile=path:match("^raidframes%.common%.sizes%.(%a+)%.%a+$")
    if profile then
        if profile=="epic" then return venue=="epicBattleground" end
        if profile=="duel" then return venue=="dueling" end
        if venue=="epicBattleground" or venue=="dueling" then return false end
        return true
    end
    profile=path:match("^raidframes%.common%.positions%.(%a+)%.")
    if profile then
        if profile=="duel" or venue=="dueling" then return profile=="duel" and venue=="dueling" end
        return (profile=="epic")== (venue=="epicBattleground")
    end
    if path=="raidframes.common.layout" then return venue~="epicBattleground" end
    return true
end
function Venues:Relevant(paths,venue)
    if not paths then return end
    local result={}
    for path in pairs(paths) do
        local original=self.originals[path]
        if original then
            if self:Owner(path)==venue then result[original]=true end
        elseif self.paths[path] then
            if venue=="battleground" then result[path]=true end
        elseif (path:match("^raidframes%.") and SharedGeometry(path,venue))
            or path:match("^core%.shared%.") then result[path]=true end
    end
    return result
end
function Venues:Sections(sections)
    return not sections or sections["raidframes.common"] or sections["raidframes.auras"]
        or sections["raidframes.objectives"] or sections["raidframes.epic.common"]
        or sections["raidframes.epic.auras"] or sections["raidframes.epic.objectives"]
        or sections["raidframes.duel.common"] or sections["raidframes.duel.auras"]
        or sections["raidframes.duel.objectives"]
end
