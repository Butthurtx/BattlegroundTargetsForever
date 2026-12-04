-- Forever public identity is one exact full string. Display text may remain
-- opaque and is joined only by native sinks. Actual scoreboard/unit equality
-- and native split/combined shapes are verification gates, not inferred here.
local _,core=...
assert(type(UnitName)=="function"and type(issecretvalue)=="function"
    and type(Constants)=="table"and type(Constants.CharacterNameSeparatorConsts)=="table"
    and type(C_StringUtil)=="table"and type(C_StringUtil.WrapString)=="function",
    "BlitzFramesTwoForeverBeta: native full-name APIs and separator are required")
local separator=Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR
assert(not issecretvalue(separator)and type(separator)=="string"and separator~="",
    "BlitzFramesTwoForeverBeta: public native surname separator is required")
local Names={}
core.NativeNames=Names
function Names:IsPublicName(value)
    return not issecretvalue(value)and type(value)=="string"and value~=""and not value:find("[%c]")
end
function Names:PublicFull(given,surname)
    if issecretvalue(given)or issecretvalue(surname)then return nil end
    if given==nil then return nil end
    assert(type(given)=="string"and(surname==nil or type(surname)=="string"),
        "BlitzFramesTwoForeverBeta: invalid public native name observation")
    if given==""then return nil end
    if surname==nil or surname==""then return given end
    return given..separator..surname
end
function Names:PublicUnit(unit)
    return self:PublicFull(UnitName(unit))
end
function Names:Display(given,surname)
    if not issecretvalue(given)and given==nil then return nil end
    if not issecretvalue(surname)and surname==nil then surname=""end
    local suffix=C_StringUtil.WrapString(surname,separator,nil)
    return C_StringUtil.WrapString(given,nil,suffix)
end
function Names:DisplayUnit(unit)
    return self:Display(UnitName(unit))
end
