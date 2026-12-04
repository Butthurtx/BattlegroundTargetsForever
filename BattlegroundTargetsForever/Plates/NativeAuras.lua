-- Native aura-row ownership follows enabled replacement categories and context.
-- Individual plate visibility, identities and overlay readiness do not change
-- global CVars. Only successful native bitfield writes suppress Blizzard's rows.
local _, private = ...

-- Player and NPC aura rows use the same owned bit positions. Dispellable shows
-- only selected buffs, so it deliberately does not replace Blizzard's Buff row.
local REPLACEMENTS = {
    { weight=1, features={ "offensive", "defensive" } },
    { weight=2, features={ "debuffs" } },
    { weight=4, features={ "activeCC" } },
}

local function ReplacementReady(replacement)
    local wanted=false
    for _,feature in ipairs(replacement.features) do
        if private.NameplateCommonLive(feature) then
            wanted=true
            if not private.PlateAuras:ReplacementReady(feature) then return false end
        end
    end
    return wanted
end
function private.GetNativeAuraOverrideMask(kind)
    if kind~=nil and kind~="player" and kind~="npc" then return 0 end
    if private.PlateShowcase and private.PlateShowcase:IsRunning() then return 0 end
    if not private.PlateAuras:NativeReady() then return 0 end
    local mask=0
    for _,replacement in ipairs(REPLACEMENTS) do
        if ReplacementReady(replacement) then mask=mask+replacement.weight end
    end
    return mask
end
function private.NativeAuraReplacementDemand(kind)
    return private.GetNativeAuraOverrideMask(kind)~=0
end

local previousSettings = private.OnSettingsChanged
private.OnSettingsChanged = function(generation, sections)
    if previousSettings then previousSettings(generation, sections) end
    if sections and not sections["nameplates.common"] and not sections["nameplates.epicBattleground"] then return end
    if private.SyncNativeAuraCVars then private.SyncNativeAuraCVars() end
end
