-- Account runtime state is independent of profiles and exports. Validate the complete
-- saved owner before any writer can publish or replace a recovery journal.
local _, core = ...
local state

local function Refuse(where)
    error("BlitzFramesTwo Beta: invalid saved runtime state at " .. where, 0)
end
local function Finite(value)
    return type(value)=="number" and value==value and math.abs(value)<math.huge
end
local function Number(value) return Finite(value) and value>=0 end
local function Count(value) return Number(value) and value==math.floor(value) end
local function Plain(value) return type(value)=="table" and getmetatable(value)==nil end
local function Fields(value, allowed, where)
    if not Plain(value) then Refuse(where) end
    for key in pairs(value) do if not allowed[key] then Refuse(where) end end
end
local function Lease(value, where)
    Fields(value,{version=true,held=true,original=true},where)
    if value.version~=1 or not Count(value.held) or value.held>7
        or not Count(value.original) or value.original>7 then Refuse(where) end
    for _,weight in ipairs({1,2,4}) do
        if value.original%(weight*2)>=weight and value.held%(weight*2)<weight then Refuse(where) end
    end
end
function core.InitializeRuntimeState()
    if state then error("BlitzFramesTwo Beta: runtime state was already initialized",2) end
    local saved=BlitzFramesTwoForeverRuntime
    if saved~=nil then
        Fields(saved,{nameplateAuraCVars=true,nameplateNpcAuraCVars=true,languageSetupHighlight=true,languageSetupState=true},"root")
        if saved.languageSetupState~=nil and saved.languageSetupState~="pending"
            and saved.languageSetupState~="completed" then Refuse("languageSetupState")end
        for _,key in ipairs({"nameplateAuraCVars","nameplateNpcAuraCVars"}) do
            if saved[key]~=nil then Lease(saved[key],key) end
        end
        if saved.languageSetupHighlight~=nil and type(saved.languageSetupHighlight)~="boolean" then
            Refuse("languageSetupHighlight")
        end
    end
    -- Publish only after all fields validate. Nil is a fresh installation.
    state=saved or {}
    BlitzFramesTwoForeverRuntime=state
end

function core.RuntimeState()
    assert(state,"BlitzFramesTwo Beta: runtime state used before validation")
    return state
end

-- Only the successfully validated initial-store origin may seed this status.
-- Preserve pending when that user's first defaults have since been saved.
function core.InitializeLanguageSetup(hadSavedSettings)
    assert(not issecretvalue(hadSavedSettings)and type(hadSavedSettings)=="boolean",
        "BlitzFramesTwo: validated initial settings origin required")
    local account=core.RuntimeState()
    if account.languageSetupState==nil then
        account.languageSetupState=hadSavedSettings and "completed"or "pending"
    end
end
