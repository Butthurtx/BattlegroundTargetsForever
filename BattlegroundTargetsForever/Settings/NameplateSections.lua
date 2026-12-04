-- Project section gates only into owned runtime/sample copies. Saved child
-- choices survive disabling a page. Reference: Workshop A53, modern sections.
local _, private = ...
private.NameplateEpicPaths={}
private.NameplateOriginalPaths={}
function private.NameplateSettingsVenue(session)
    local current=session or private.environmentSession
    local venue=type(current)=="string" and current or current and current.venue
    if venue=="epicBattleground" then return venue end
    return "battleground"
end
function private.NameplateSettingPath(path,venue)
    venue=venue or private.NameplateSettingsVenue()
    assert(venue=="battleground" or venue=="epicBattleground",
        "BlitzFramesTwoBeta: functional nameplate venue required")
    if venue=="epicBattleground" and path:match("^nameplates%.common%.") then
        return assert(private.NameplateEpicPaths[path],"BlitzFramesTwoBeta: missing Epic nameplate path")
    end
    return path
end
local venueValues={}
function private.NameplateSettingsValues(venue)
    if not venueValues[venue] then
        venueValues[venue]=setmetatable({},{__index=function(_,path)return private.GetNameplateSetting(path,venue)end})
    end
    return venueValues[venue]
end
-- Main headers define configured page/module intent. Live demand below still
-- applies the existing venue rules independently.
local groups = {
    ["nameplates"] = { "nameplates.common.teamTargeting.mode", "nameplates.common.enemyRole.enabled" },
    ["nameplates.auras"] = { "nameplates.common.offensive.enabled", "nameplates.common.defensive.enabled", "nameplates.common.debuffs.enabled", "nameplates.common.activeCC.enabled" },
    ["nameplates.auras2"] = { "nameplates.common.dispellable.enabled", "nameplates.common.objective.enabled" },
}
private.NameplateHeaderGroups = groups

-- A disabled role header projects its retained mode off.
function private.GetNameplateSetting(path,venue)
    venue=venue or private.NameplateSettingsVenue()
    local mapped=private.NameplateSettingPath(path,venue)
    if mapped=="nameplates.epicBattleground.objective.enabled" then return false end
    if path=="nameplates.common.enemyRole.mode" and private.GetStoredSetting(
        private.NameplateSettingPath("nameplates.common.enemyRole.enabled",venue))==false then return false end
    return private.GetStoredSetting(mapped)
end

function private.ResolveNameplateSectionValues(values)
    if values["nameplates.epicBattleground.objective.enabled"]~=nil then
        values["nameplates.epicBattleground.objective.enabled"]=false
    end
    for _,prefix in ipairs({"nameplates.common.","nameplates.epicBattleground."}) do
        if values[prefix.."enemyRole.enabled"]==false and values[prefix.."enemyRole.mode"]~=nil then
            values[prefix.."enemyRole.mode"]=false
        end
    end

end

-- Live collection is limited to supported battlegrounds and outdoor auras.
local LIVE_COMMON = { "defensive", "offensive", "activeCC", "debuffs", "dispellable", "teamTargeting" }
local WORLD_AURAS = { defensive=true, offensive=true, activeCC=true, debuffs=true, dispellable=true }
local function WorldAuraContext()
    local session = private.environmentSession
    return private.nameplateAuraOpenWorld == true and session ~= nil
        and session.venue == "none" and session.phase == "inactive"
end
local function MatchVenue()
    local session = private.environmentSession
    local venue = session and session.venue
    if venue == "battleground" or venue == "epicBattleground" then return venue end
    return nil
end
-- Aura groups also run on eligible outdoor player plates. Team targeting
-- remains in supported battlegrounds.
function private.NameplateCommonLive(feature)
    if true then return false end -- Battleground Targets Forever: Nameplate Auras removed.
    local venue = MatchVenue()
    if venue == nil then
        if not WORLD_AURAS[feature] or not WorldAuraContext() then return false end
    end
    if feature=="teamTargeting" then
        return private.GetNameplateSetting("nameplates.common.teamTargeting.mode")=="team"
    end
    return private.GetNameplateSetting("nameplates.common." .. feature .. ".enabled") == true
end

-- Direct aura-only plates need none of the roster or role collectors. Outdoors
-- this serves players and NPCs; in matches it supplements the player map with NPCs.
-- Native target presentation needs plates, not scoreboard identity/roster.
function private.NameplateEnemyTargetLive()
    if true then return false end -- Battleground Targets Forever: Nameplate Auras removed.
    local venue=MatchVenue()
    return venue~=nil
        and private.GetNameplateSetting("nameplates.common.teamTargeting.mode")=="enemy"
end

function private.NameplateAuraDemand()
    if true then return false end -- Battleground Targets Forever: Nameplate Auras removed.
    for feature in pairs(WORLD_AURAS) do
        if private.NameplateCommonLive(feature) then return true end
    end
    return false
end

function private.OpenWorldNameplateAuraDemand()
    if true then return false end -- Battleground Targets Forever: Nameplate Auras removed.
    return WorldAuraContext() and private.NameplateAuraDemand()
end
-- Held-objective icons are supported only in normal battlegrounds.
function private.NameplateObjectivesLive()
    if true then return false end -- Battleground Targets Forever: Nameplate Auras removed.
    local venue = MatchVenue()
    return venue == "battleground"
        and private.GetNameplateSetting("nameplates.common.objective.enabled") == true
end

-- Display-only roles share the existing scoreboard scan with the bar icons.
-- A nameplate role consumer can run with every bar consumer switched off.
function private.NameplateRolesLive()
    if true then return false end -- Battleground Targets Forever: Nameplate Auras removed.
    if not MatchVenue() then return false end
    local mode = private.GetNameplateSetting("nameplates.common.enemyRole.mode")
    return mode == "healer" or mode == "all"
end

function private.NameplateLiveDemand()
    if true then return false end -- Battleground Targets Forever: Nameplate Auras removed.
    -- This is the PvP map's demand gate; outdoor aura demand stays separate.
    local venue = MatchVenue()
    if not venue then return false end
    if private.NameplateObjectivesLive() then return true end
    if private.NameplateRolesLive() then return true end
    for index = 1, #LIVE_COMMON do
        if private.NameplateCommonLive(LIVE_COMMON[index]) then return true end
    end
    return false
end

-- Menu intent follows the independently saved normal and Epic headers.
function private.NameplatePageEnabled(pageID,venue)
    if true then return false end -- Battleground Targets Forever: Nameplate Auras removed.
    venue=venue or "battleground"
    if venue=="dueling" then return false end
    for _,path in ipairs(groups[pageID] or {}) do
        local available=true
        if path=="nameplates.common.objective.enabled" then available=venue=="battleground"
        end
        if available then
            local value=private.GetDesiredSetting(private.NameplateSettingPath(path,venue))
            if path=="nameplates.common.teamTargeting.mode" then
                if value=="team" or value=="enemy" then return true end
            elseif value==true then return true end
        end
    end
    return false
end

function private.NameplateModuleEnabled(venue)
    if true then return false end -- Battleground Targets Forever: Nameplate Auras removed.
    if not private.candidateByID.nameplates then return false end
    if venue then
        for pageID in pairs(groups) do if private.NameplatePageEnabled(pageID,venue) then return true end end
    else
        for _,mode in ipairs({"battleground","epicBattleground"}) do
            for pageID in pairs(groups) do if private.NameplatePageEnabled(pageID,mode) then return true end end
        end
    end
    return false
end
