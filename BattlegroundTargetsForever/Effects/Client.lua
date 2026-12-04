-- The effects' real native client API owner. Authored Test Mode renders
-- separate public samples and cannot replace game observations.
local _, private = ...

local function MatchStateCode(value)
    return not issecretvalue(value) and type(value)=="number" and value==value
        and value>=0 and value<math.huge and value%1==0
end

local Client = {
    UnitExists = function(unit) return UnitExists(unit) end,
    UnitIsPlayer = function(unit) return UnitIsPlayer(unit) end,
    UnitClass = function(unit) return UnitClass(unit) end,
    -- A raid (a battleground) or a party (an arena): whose targets are the team's (Effects/TeamTargets.lua).
    InRaid = function() return IsInRaid() == true end,
    UnitHealth = function(unit) return UnitHealth(unit) end,
    UnitHealthMax = function(unit) return UnitHealthMax(unit) end,
    UnitGetTotalAbsorbs = function(unit) return UnitGetTotalAbsorbs(unit) end,
    UnitPower = function(unit) return UnitPower(unit) end,
    UnitPowerMax = function(unit) return UnitPowerMax(unit) end,
    UnitPowerType = function(unit) return UnitPowerType(unit) end,
    UnitIsDeadOrGhost = function(unit) return UnitIsDeadOrGhost(unit) end,
    InstanceID = function()
        local _, kind, _, _, _, _, _, instanceID = GetInstanceInfo()
        if kind ~= "pvp" then return nil end
        if issecretvalue(instanceID) or type(instanceID) ~= "number" then return nil end
        return instanceID
    end,
    GetTime = function() return GetTime() end,
    -- Metadata is public player spellbook data, never a hostile-unit result.
    RangeSpell = function(spellID)
        local known = C_SpellBook.IsSpellKnownOrInSpellBook(spellID, Enum.SpellBookSpellBank.Player, true)
        assert(not issecretvalue(known) and type(known) == "boolean",
            "BlitzFramesTwoBeta: public player spellbook membership required")
        if not known then return nil end
        local info = C_Spell.GetSpellInfo(spellID)
        assert(not issecretvalue(info), "BlitzFramesTwoBeta: public player spell metadata required")
        if info == nil then return nil end
        assert(type(info) == "table",
            "BlitzFramesTwoBeta: public player spell metadata required")
        local name, minimum, maximum = info.name, info.minRange, info.maxRange
        assert(not issecretvalue(name) and type(name) == "string" and name ~= ""
            and not issecretvalue(minimum) and type(minimum) == "number"
            and not issecretvalue(maximum) and type(maximum) == "number"
            and minimum >= 0 and maximum >= 0 and maximum < math.huge,
            "BlitzFramesTwoBeta: valid player spell range metadata required")
        if minimum ~= 0 or maximum <= 0 then return nil end
        return name, maximum
    end,
    -- Raw nullable boolean. Restricted results belong only in native sinks.
    SpellInRange = function(name, unit) return C_Spell.IsSpellInRange(name, unit) end,
    MatchComplete = function()
        assert(type(issecretvalue)=="function" and type(C_PvP)=="table"
            and type(C_PvP.GetActiveMatchState)=="function"
            and type(Enum)=="table" and type(Enum.PvPMatchState)=="table",
            "BlitzFramesTwoBeta: native match completion API and enum are required")
        local states=Enum.PvPMatchState
        local inactive,waiting,startup=states.Inactive,states.Waiting,states.StartUp
        local engaged,postround,complete=states.Engaged,states.PostRound,states.Complete
        assert(MatchStateCode(inactive) and MatchStateCode(waiting) and MatchStateCode(startup)
            and MatchStateCode(engaged) and MatchStateCode(postround) and MatchStateCode(complete)
            and complete~=inactive and complete~=waiting and complete~=startup
            and complete~=engaged and complete~=postround,
            "BlitzFramesTwoBeta: native match completion enum is required")
        local state=C_PvP.GetActiveMatchState()
        if issecretvalue(state) or state==nil then return nil end
        assert(MatchStateCode(state) and (state==inactive or state==waiting or state==startup
            or state==engaged or state==postround or state==complete),
            "BlitzFramesTwoBeta: invalid native match state")
        return state==complete
    end,
}
BlitzBetaCore.Client = Client

