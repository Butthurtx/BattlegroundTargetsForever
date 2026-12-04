local _,private=...
local Fits=assert(private.MenuFitting,"BlitzFramesTwo Beta: menu fitting is required")
assert(type(issecretvalue)=="function"and type(Fits.Snapshot)=="function"
    and type(Fits.NewOwner)=="function"and type(Fits.Commit)=="function"
    and type(Fits.Invalidate)=="function"and type(Fits.Retire)=="function"
    and type(Fits.IsCurrent)=="function","BlitzFramesTwo Beta: menu scope APIs are required")
assert(private.MenuScopes==nil,"BlitzFramesTwo Beta: menu scopes already exist")
local Scopes={}
private.MenuScopes=Scopes
local registry=setmetatable({}, {__mode="k"})
local stateKey={}
local function Fault(message)error("BlitzFramesTwo Beta: "..message,3)end
local function Receiver(self)
    if issecretvalue(self)or self~=Scopes then Fault("invalid menu scope receiver")end
end
local function State(scope)
    if issecretvalue(scope)or type(scope)~="table"or registry[scope]~=true then Fault("invalid menu scope")end
    return assert(rawget(scope,stateKey),"BlitzFramesTwo Beta: missing menu scope state")
end
local function Live(state)if state.disposed then Fault("menu scope is disposed")end end
local function Owns(life)return life.active and life.state.life==life end
local function Stop(life)
    if not life then return end
    local state=life.state
    if state.life==life then state.life=nil end
    life.active,life.ready=false,false
    local owner=life.owner;life.owner=nil
    if owner then Fits:Retire(owner)end
end
local function Guard(life,fn)
    local a, b, c = fn()

    return a,b,c
end
local function Commit(life,requests)
    return Guard(life,function()
        if not Owns(life)then return false,"cancelled",nil end
        local ready,status,receipt=Fits:Commit(life.owner,requests)
        if not Owns(life)then return false,"cancelled",receipt end
        if status=="cancelled"then Stop(life)end
        return ready,status,receipt
    end)
end
function Scopes:NewScope(isCurrent,scheduleLayout,onState)
    Receiver(self)
    if issecretvalue(isCurrent)or issecretvalue(scheduleLayout)or issecretvalue(onState)
        or type(isCurrent)~="function"or type(scheduleLayout)~="function"or type(onState)~="function"then
        Fault("menu scope requires explicit lifetime, layout and state callbacks")
    end
    local scope=setmetatable({}, {__metatable=false,__newindex=function()Fault("immutable menu scope")end})
    rawset(scope,stateKey,{isCurrent=isCurrent,schedule=scheduleLayout,onState=onState,operation={}})
    registry[scope]=true
    return scope
end
function Scopes:Commit(scope,requests)
    Receiver(self)
    local state=State(scope);Live(state)
    local operation={};state.operation=operation
    -- Validate and clone before touching the previous desired generation.
    local desired=Fits:Snapshot(requests)
    if state.disposed or state.operation~=operation then return false,"cancelled",nil end
    local life=state.life
    if life then
        life.ready=false
        Guard(life,function()Fits:Invalidate(life.owner)end)
    end
    if state.disposed or state.operation~=operation then return false,"cancelled",nil end
    state.requests=desired
    if not life or not Owns(life)then return false,"inactive",nil end
    return Commit(life,desired)
end
function Scopes:Activate(scope)
    Receiver(self)
    local state=State(scope);Live(state)
    assert(state.requests,"BlitzFramesTwo Beta: menu scope needs a complete desired batch")
    local operation={};state.operation=operation
    Stop(state.life)
    if state.disposed or state.operation~=operation then return false,"cancelled",nil end
    local life={state=state,active=true,ready=false};state.life=life
    return Guard(life,function()
        local owner=Fits:NewOwner(function()
            return Owns(life)and state.isCurrent()
        end,state.schedule,function(receipt,ready,status,cause)
            if not Owns(life)or not Fits:IsCurrent(life.owner,receipt)then return end
            life.receipt,life.ready,life.status=receipt,ready,status
            state.onState(receipt,ready,status,cause)
        end)
        if not Owns(life)then Fits:Retire(owner)return false,"cancelled",nil end
        life.owner=owner
        return Commit(life,state.requests)
    end)
end
function Scopes:Invalidate(scope)
    Receiver(self)
    local state=State(scope)
    state.operation={}
    local life=state.life
    if not life then return end
    life.ready=false
    Guard(life,function()Fits:Invalidate(life.owner)end)
end
function Scopes:Deactivate(scope)
    Receiver(self)
    local state=State(scope);state.operation={}
    Stop(state.life)
end
function Scopes:Dispose(scope)
    Receiver(self)
    local state=State(scope)
    state.operation,state.disposed,state.requests={},true,nil
    Stop(state.life)
end
local function Current(state,receipt)
    if issecretvalue(receipt)or type(receipt)~="table"then Fault("menu scope receipt must be public")end
    local life=state.life
    return life~=nil and Owns(life)and Fits:IsCurrent(life.owner,receipt)
end
function Scopes:IsCurrent(scope,receipt)Receiver(self)return Current(State(scope),receipt)end
function Scopes:IsReady(scope,receipt)
    Receiver(self)
    local state=State(scope)
    return Current(state,receipt)and state.life.ready==true
end