local _,core=...
local module=core.modules.raidframes
local Renderer=module.Renderer
assert(type(UnitGUID)=="function" and type(UnitExists)=="function"
    and type(issecretvalue)=="function" and type(Renderer.Selection)=="function",
    "BlitzFramesTwo Beta: native GUID selection APIs and renderer are required")
local Selection={}
module.Selection=Selection
local runtime
local byGUID,guidByRow,unitByRow,unknown={},{},{},{}
local initialized,targetKnown,targetGUID,selectedRows,dirty=false,false,nil,nil,true
local revision=0
local function Begin()revision=revision+1;return revision end
local function Current(operation)return operation==revision end

local function Eligible(row) return row.listening and row.unit~=nil end
local function ReadTarget(operation)
    local value=UnitGUID("target")
    if not Current(operation)then return nil,false,false end
    if issecretvalue(value) then return nil,false,true end
    if value==nil then
        local exists=UnitExists("target")
        if not Current(operation)then return nil,false,false end
        if issecretvalue(exists) or exists==nil then return nil,false,true end
        assert(type(exists)=="boolean","BlitzFramesTwo Beta: invalid native target existence")
        return nil,exists==false,true
    end
    assert(type(value)=="string" and value~="","BlitzFramesTwo Beta: invalid public target GUID")
    return value,true,true
end
local function Paint(row,guid,known,operation)
    if not Current(operation)then return false end
    local member=guidByRow[row]
    -- false here is withdrawal of a visual cue, never an invented GUID or
    -- a published observation that an unavailable identity does not match.
    Renderer:Selection(row,known and member~=nil and member==guid or false)
    return Current(operation)
end
local function Project(guid,known,operation)
    for _,row in ipairs(runtime.rows) do
        if Eligible(row) and not Paint(row,guid,known,operation)then return false end
    end
    return Current(operation)
end
local function Run(callback,...)
    local operation=Begin()
    callback(operation, ...)

end
local function Remove(row)
    local guid=guidByRow[row]
    if guid then
        local members=byGUID[guid]
        members[row]=nil
        if not next(members) then byGUID[guid]=nil end
    end
    unknown[row]=nil
    guidByRow[row],unitByRow[row]=nil,nil
end

function Selection:Initialize(owner)
    Begin()
    runtime=owner
end

function Selection:Reset()
    Begin()
    for key in pairs(byGUID) do byGUID[key]=nil end
    for row in pairs(guidByRow) do guidByRow[row]=nil end
    for row in pairs(unitByRow) do unitByRow[row]=nil end
    for row in pairs(unknown) do unknown[row]=nil end
    initialized,targetKnown,targetGUID,selectedRows,dirty=false,false,nil,nil,true
end

function Selection:Forget(row)
    Begin()
    if unitByRow[row]~=nil then Remove(row) dirty=true end
end

-- Binding/roster callbacks own this maintenance, never an all-row scan in
-- the ordinary target-change path. Index sets tolerate transient aliases
-- and every callback order during secure header swaps.
local function Track(row,operation)
    if not Current(operation)then return false end
    if not Eligible(row) then
        if unitByRow[row]~=nil then Remove(row);dirty=true end
        return true
    end
    local unit=row.unit
    local value=UnitGUID(unit)
    if not Current(operation) or row.unit~=unit or not Eligible(row)then return false end
    local readable=not issecretvalue(value) and value~=nil
    if readable then
        assert(type(value)=="string" and value~="","BlitzFramesTwo Beta: invalid public friendly GUID")
    end
    local guid=readable and value or nil
    if unitByRow[row]==row.unit and guidByRow[row]==guid
        and (unknown[row]==true)==not readable then return true end
    Remove(row)
    unitByRow[row]=row.unit
    if readable then
        local members=byGUID[guid]
        if not members then members={} byGUID[guid]=members end
        members[row]=true guidByRow[row]=guid
    else unknown[row]=true end
    dirty=true
    return true
end

local function RefreshRow(operation,row)
    dirty=true
    if not Track(row,operation)then return end
    if not Eligible(row) then return end
    -- Target and roster notifications can interleave. Read the current target
    -- through the same GUID boundary instead of relying on a previous event.
    local guid,known,current=ReadTarget(operation)
    if current then Paint(row,guid,known,operation)end
end
function Selection:RefreshRow(row)
    Run(RefreshRow,row)
end

local function Dispatch(operation)
    if not Current(operation)then return end
    if not runtime.active then
        initialized,dirty=false,true
        return
    end
    local visible=runtime.root:IsVisible()
    if not Current(operation)then return end
    if not visible then
        initialized,dirty=false,true
        return
    end
    -- A partial roster callback can leave other same-token occupants stale.
    -- Refresh every binding before projecting the current indexed state.
    if dirty then
        for _,row in ipairs(runtime.rows) do if not Track(row,operation)then return end end
    end
    local guid,known,current=ReadTarget(operation)
    if not current then return end
    local nextRows=known and guid and byGUID[guid] or nil
    local previousRows=selectedRows
    local complete=not initialized or dirty
    local changed=targetKnown~=known or targetGUID~=guid
    if complete or changed then
        -- Until every sink commits, a newer nested event must project all
        -- views: it cannot trust a partially published old/new-row update.
        initialized=false
    end
    if complete then
        if not Project(guid,known,operation)then return end
    elseif changed then
        if previousRows then
            for row in pairs(previousRows) do
                if (not nextRows or not nextRows[row])and not Paint(row,guid,known,operation)then return end
            end
        end
        if nextRows then
            for row in pairs(nextRows) do
                if (not previousRows or not previousRows[row])and not Paint(row,guid,known,operation)then return end
            end
        end
    end
    -- A clean withdrawn projection is cacheable, but unknown identity remains
    -- explicitly distinct from a confirmed no-target observation.
    targetKnown,targetGUID,selectedRows,initialized,dirty=known,guid,nextRows,true,false
end

function Selection:TargetChanged()
    Run(Dispatch)
end

local function Reconcile(operation)
    for _,row in ipairs(runtime.rows) do if not Track(row,operation)then return end end
    -- This sweep owns binding validation; avoid repeating it in TargetChanged.
    if dirty then initialized=false end
    dirty=false
    Dispatch(operation)
end
function Selection:Reconcile()
    Run(Reconcile)
end