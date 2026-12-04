local _, private = ...
assert(private.FontRequests == nil,
    "BlitzFramesTwo Beta: runtime font request owner already exists")
assert(type(issecretvalue) == "function" and type(C_Timer) == "table"
    and type(C_Timer.After) == "function",
    "BlitzFramesTwo Beta: native font readiness APIs are required")

local Requests = {}
private.FontRequests = Requests
local owners = setmetatable({}, { __mode = "k" })
local stateKey = {}

local function Fault(message)
    error("BlitzFramesTwo Beta: " .. message, 3)
end

local function Receiver(self)
    if issecretvalue(self) or self ~= Requests then Fault("invalid font request receiver") end
end

local function OwnerState(owner)
    if issecretvalue(owner) or type(owner) ~= "table" or owners[owner] ~= true then
        Fault("invalid font request owner")
    end
    return assert(rawget(owner, stateKey), "BlitzFramesTwo Beta: missing font owner state")
end

local function Region(region)
    if issecretvalue(region) or type(region) ~= "table" and type(region) ~= "userdata" then
        Fault("font requests require a public native region")
    end
end

local function CancelRecord(state, record)
    record.live, record.turn, record.status = false, nil, "cancelled"
    if state.records[record.region] == record then state.records[record.region] = nil end
end

local function RetireState(state)
    state.active = false
    local records = state.records
    state.records = {}
    for _, record in pairs(records) do
        record.live, record.turn, record.status = false, nil, "cancelled"
    end
end

local function Owned(record)
    local owner = record.owner[1]
    if not owner or owners[owner] ~= true then return nil end
    local state = rawget(owner, stateKey)
    if not state or not state.active or not record.live
       or state.records[record.region] ~= record then return nil end
    return state
end

local function Fail(record, err, retireOwner)
    record.turn = nil
    local state = Owned(record)
    if state then
        -- Publish terminal authority before fallible observer code or reentry.
        local observer = not record.failureNotified and state.onFailure
        record.status, record.failureNotified = "failed", true
        if retireOwner then RetireState(state) end
        if observer then observer(record.region, err) end
    end
    -- Notify directly, then report the explicit font contract violation.
    -- An observer error propagates immediately, with no catch or retry.
    error(err, 0)
end

local function Current(record)
    local state = Owned(record)
    if not state then return false end
    local current = state.isCurrent()

    -- A predicate may replace this request before returning or throwing.
    -- Neither its old false/invalid result nor its error owns that successor.
    if Owned(record) ~= state then return false end
    if issecretvalue(current) or type(current) ~= "boolean" then
        Fail(record, "BlitzFramesTwo Beta: font owner predicate must return a public boolean", true)
    end
    if not current then RetireState(state) return false end
    -- The predicate may have retired this owner or replaced this region's
    -- request. Its old true result cannot authorize that later request.
    return Owned(record) == state
end

local function Attempt(record, final)
    local ready, status = (function()
        if not Current(record) then return false, "cancelled" end
        local setter = record.region.SetFont
        if not Current(record) then return false, "cancelled" end
        assert(type(setter) == "function",
            "BlitzFramesTwo Beta: native FontString SetFont is required")
        local applied = setter(record.region, record.face, record.size, record.flags)
        if not Current(record) then return false, "cancelled" end
        if issecretvalue(applied) or type(applied) ~= "boolean" then
            Fault("FontString SetFont must return boolean readiness")
        end
        if applied then
            record.status = "ready"
            return true, "ready"
        end
        if not final then
            record.status = "pending"
            return false, "pending"
        end
        if record.required then Fault("required runtime font unavailable: " .. record.face) end
        record.status = "unavailable"
        return false, "unavailable"
    end)()

    return ready, status
end

local function Complete(record)
    do (function()
        local ready, status = Attempt(record, true)
        if status == "cancelled" or not Current(record) then return end
        local state = Owned(record)
        state.onComplete(record.region, ready, status)
        if not Current(record) then return end
    end)() end

end

local function NextTurn(record)
    local reference = setmetatable({ record }, { __mode = "v" })
    local token = {}
    record.turn = token
    do (function()
        C_Timer.After(0, function()
            local current = reference[1]
            if not current or current.turn ~= token then return end
            current.turn = nil
            Complete(current)
        end)
    end)() end

end

function Requests:NewOwner(isCurrent, onComplete, onFailure)
    Receiver(self)
    if issecretvalue(isCurrent) or issecretvalue(onComplete) or issecretvalue(onFailure)
       or type(isCurrent) ~= "function" or type(onComplete) ~= "function"
       or onFailure ~= nil and type(onFailure) ~= "function" then
        Fault("font owner requires lifetime/completion and optional failure callbacks")
    end
    local owner = setmetatable({}, {
        __metatable = false,
        __newindex = function() Fault("immutable font owner") end,
    })
    -- The caller owns this state, not the global weak registry. Timer callbacks
    -- retain only weak request references. Dropping an owner cannot keep a
    -- retired frame or its presentation closures alive through this component.
    rawset(owner, stateKey, { active=true, records={},
        isCurrent=isCurrent, onComplete=onComplete, onFailure=onFailure })
    owners[owner] = true
    return owner
end

function Requests:Retire(owner)
    Receiver(self)
    RetireState(OwnerState(owner))
end

function Requests:Cancel(owner, region)
    Receiver(self)
    Region(region)
    local state = OwnerState(owner)
    local record = state.records[region]
    if record then CancelRecord(state, record) end
end

function Requests:Bind(owner, region, face, size, flags, required)
    Receiver(self)
    Region(region)
    if issecretvalue(face) or issecretvalue(size) or issecretvalue(flags)
       or issecretvalue(required) or type(face) ~= "string" or face == ""
       or type(size) ~= "number" or size ~= size or size < 6 or size > 96
       or type(flags) ~= "string" or type(required) ~= "boolean" then
        Fault("font request requires an explicit public face/size/flags/requirement")
    end
    local state = OwnerState(owner)
    if not state.active then return false, "cancelled" end
    local previous = state.records[region]
    if previous and previous.face == face and previous.size == size
       and previous.flags == flags and previous.required == required then
        if not Current(previous) then return false, "cancelled" end
        return previous.status == "ready", previous.status
    end
    if previous then CancelRecord(state, previous) end
    local record = { region=region, face=face, size=size, flags=flags,
        required=required, live=true, status="new",
        owner=setmetatable({ owner }, { __mode="v" }) }
    state.records[region] = record
    local _, status = Attempt(record, false)
    if status == "pending" and Current(record) then NextTurn(record) end
    if not Current(record) then return false, "cancelled" end
    return record.status == "ready", record.status
end