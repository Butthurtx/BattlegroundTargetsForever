local _, private = ...
local Native = assert(private.FontRequests, "BlitzFramesTwo Beta: native font request owner is required")
local Describe = assert(private.DescribeRuntimeFont, "BlitzFramesTwo Beta: explicit runtime font policy is required")
assert(type(issecretvalue)=="function" and type(CreateFrame)=="function",
    "BlitzFramesTwo Beta: runtime font event/public-input APIs are required")
assert(private.RuntimeFonts==nil, "BlitzFramesTwo Beta: runtime font provider owner already exists")
local Fonts = {}
private.RuntimeFonts = Fonts
local owners = setmetatable({}, {__mode="k"})
local interests = setmetatable({}, {__mode="k"})
local regions = setmetatable({}, {__mode="kv"})
local stateKey = {}
local subscription, eventFrame, listening
local providerEpoch, discoveryEpoch = {}, {}
local RetireState, Refresh, SyncProvider, StopIfIdle

local function Fault(message) error("BlitzFramesTwo Beta: "..message,3) end
local function Receiver(self)
    if issecretvalue(self) or self~=Fonts then Fault("invalid runtime font receiver") end
end
local function State(owner)
    if issecretvalue(owner) or type(owner)~="table" or owners[owner]~=true then
        Fault("invalid runtime font owner")
    end
    return assert(rawget(owner,stateKey),"BlitzFramesTwo Beta: missing runtime font owner state")
end
local function PublicRegion(region)
    if issecretvalue(region) or type(region)~="table" and type(region)~="userdata" then
        Fault("runtime fonts require a public native region")
    end
end
local function Owned(record)
    local owner=record.owner[1]
    if not owner or owners[owner]~=true then return nil end
    local state=rawget(owner,stateKey)
    if not state or not state.active or not record.live
        or state.records[record.region]~=record or regions[record.region]~=record then return nil end
    return state
end
local function CurrentOwner(state)
    if not state.active then return false end
    local current = state.isCurrent()

    if issecretvalue(current) or type(current)~="boolean" then
        RetireState(state)
        Fault("runtime font predicate must return a public boolean")
    end
    if not current then RetireState(state) return false end
    return state.active
end
local function Current(record)
    local state=Owned(record)
    return state~=nil and CurrentOwner(state) and Owned(record)==state
end
local function Drop(state,record)
    record.live,record.attempt=false,nil
    interests[record]=nil
    if regions[record.region]==record then regions[record.region]=nil end
    if state.records[record.region]==record then state.records[record.region]=nil end
    Native:Cancel(state.native,record.region)
end
local function CleanupSubscription(old)
    if old then old.library.UnregisterAllCallbacks(old.owner) end
end
StopIfIdle=function()
    if next(interests)~=nil then return end
    local old=subscription
    subscription,providerEpoch,discoveryEpoch=nil,{},{}

    if listening then
        listening=false
        eventFrame.UnregisterEvent(eventFrame, "ADDON_LOADED")
    end
    CleanupSubscription(old)

end
RetireState=function(state)
    if not state.active then return end
    state.active=false
    local records=state.records
    state.records={}
    for _,record in pairs(records)do
        record.live,record.attempt=false,nil
        interests[record]=nil
        if regions[record.region]==record then regions[record.region]=nil end
    end
    Native.Retire(Native, state.native)
    state.isCurrent,state.onComplete=nil,nil
    StopIfIdle()

end

local function Matches(record,token,epoch)
    return Current(record) and record.attempt==token
        and (not record.key or providerEpoch==epoch)
end
local function Notify(record,token,epoch)
    if record.binding or not Matches(record,token,epoch) then return end
    local state=Owned(record)
    state.onComplete(record.region, record.ready, record.status)

    Matches(record,token,epoch)
end

local function Lookup()
    local stub=LibStub
    if issecretvalue(stub) then Fault("font provider identity must be public") end
    if stub==nil then return nil,nil end
    assert(type(stub)=="table" and type(stub.GetLibrary)=="function",
        "BlitzFramesTwo Beta: selected fonts require the LibStub library interface")
    local library,minor=stub:GetLibrary("LibSharedMedia-3.0",true)
    if issecretvalue(library) or issecretvalue(minor) then Fault("font library version must be public") end
    if library==nil then return nil,nil end
    assert(type(library)=="table" and type(minor)=="number" and minor==minor
        and minor>=0 and minor<math.huge and minor%1==0
        and type(library.Fetch)=="function" and type(library.GetGlobal)=="function"
        and type(library.RegisterCallback)=="function" and type(library.UnregisterAllCallbacks)=="function",
        "BlitzFramesTwo Beta: selected fonts require the complete shared-media interface")
    return library,minor
end
local function Snapshot()
    local records={}
    for record in pairs(interests)do records[#records+1]=record end
    return records
end
local function Update(records)

    for index=1,#records do
        local record=records[index]
        do (function()if Current(record)then Refresh(record,true)end end)() end

    end
    StopIfIdle()

end
local function MediaEvent(candidate,event,kind,key)
    if subscription~=candidate or next(interests)==nil then return end
    if issecretvalue(kind) or issecretvalue(key)then Fault("font provider events require public keys")end
    if kind~="font"then return end
    local records={}
    local globalKey
    if event=="LibSharedMedia_Registered"then
        local value = (function()
            local key=candidate.library:GetGlobal("font")
            if subscription~=candidate then return nil end
            if issecretvalue(key)or key~=nil and type(key)~="string"then
                Fault("font provider override must be public")
            end
            return key
        end)()

        globalKey=value
        if subscription~=candidate then return end
    end
    for record in pairs(interests)do
        if event=="LibSharedMedia_SetGlobal"or record.key==key or globalKey==key then
            records[#records+1]=record
        end
    end
    Update(records)
end
local function Discover()
    if next(interests)==nil then StopIfIdle()return end
    if not eventFrame then
        eventFrame=CreateFrame("Frame","BlitzBetaRuntimeFontEvents")
        eventFrame:SetScript("OnEvent",function(_,event)
            if event~="ADDON_LOADED"then Fault("unexpected runtime font event")end
            if next(interests)==nil then StopIfIdle()return end
            -- Lifetime expiry is checked at this genuine discovery boundary,
            -- even when the library tuple has not changed. Never repaint an
            -- unchanged provider merely to retire abandoned interests.
            local records=Snapshot()

            for index=1,#records do
                Current(records[index])

            end
            StopIfIdle()

            if next(interests)==nil then return end
            if SyncProvider()then Update(Snapshot())end
        end)
    end
    if not listening then
        listening=true
        eventFrame:RegisterEvent("ADDON_LOADED")
    end
end
SyncProvider=function()
    -- Lookup itself may invoke an addon hook. Reserve discovery before it;
    -- an older result cannot replace a subscription established by reentry.
    local operation={}
    discoveryEpoch=operation
    local result = (function()
        local library,minor=Lookup()
        if discoveryEpoch~=operation or next(interests)==nil then return false end
        local old=subscription
        if old and old.library==library and old.minor==minor or not old and not library then return false end
        subscription,providerEpoch=nil,{}
        local epoch=providerEpoch
        CleanupSubscription(old)
        -- A cleanup hook may have established a genuinely newer subscription.
        if providerEpoch~=epoch or discoveryEpoch~=operation then return false end
        if not library then return true end
        local candidate={library=library,minor=minor,owner={}}
        subscription=candidate
        do (function()
            library.RegisterCallback(candidate.owner,"LibSharedMedia_Registered",function(event,kind,key)
                MediaEvent(candidate,event,kind,key)
            end)
            if subscription~=candidate then return end
            library.RegisterCallback(candidate.owner,"LibSharedMedia_SetGlobal",function(event,kind,key)
                MediaEvent(candidate,event,kind,key)
            end)
        end)() end

        if subscription~=candidate then CleanupSubscription(candidate)end
        return true
    end)()

    return result
end
Refresh=function(record,notify)
    local token,epoch={},providerEpoch
    record.attempt=token
    do (function()
        if not Matches(record,token,epoch)then return end
        local beforeFace,beforeReady,beforeStatus=record.effective,record.ready,record.status
        local function Completed()
            if notify and (beforeFace~=record.effective or beforeReady~=record.ready
                or beforeStatus~=record.status)then Notify(record,token,epoch)end
        end
        local face=record.face
        if record.key then
            local candidate=subscription
            if not candidate then
                local state=Owned(record)
                Native:Cancel(state.native,record.region)
                if not Matches(record,token,epoch)then return end
                record.effective,record.ready,record.status=nil,false,"provider_pending"
                Completed()
                return
            end
            face=candidate.library:Fetch("font",record.key,true)
            if not Matches(record,token,epoch)then return end
            if issecretvalue(face)then Fault("font provider asset must be public")end
            if type(face)~="string"or face==""then
                local state=Owned(record)
                Native:Cancel(state.native,record.region)
                if not Matches(record,token,epoch)then return end
                record.effective,record.ready,record.status=nil,false,"unavailable"
                Completed()
                return
            end
        end
        if not Matches(record,token,epoch)then return end
        local state=Owned(record)
        if record.effective~=face or notify and record.status=="unavailable"then
            Native:Cancel(state.native,record.region)
        end
        if not Matches(record,token,epoch)then return end
        record.effective=face
        local ready,status=Native:Bind(state.native,record.region,face,record.size,record.flags,record.required)
        if not Matches(record,token,epoch)then return end
        record.ready,record.status=ready,status
        Completed()
    end)() end

end

function Fonts:NewOwner(isCurrent,onComplete)
    Receiver(self)
    if issecretvalue(isCurrent)or issecretvalue(onComplete)
        or type(isCurrent)~="function"or type(onComplete)~="function"then
        Fault("runtime font owner requires explicit lifetime/completion callbacks")
    end
    local owner=setmetatable({}, {__metatable=false,__newindex=function()Fault("immutable runtime font owner")end})
    local state={active=true,records={},isCurrent=isCurrent,onComplete=onComplete}
    rawset(owner,stateKey,state)
    owners[owner]=true
    state.native=Native:NewOwner(function()return CurrentOwner(state)end,function(region,ready,status)
        local record=state.records[region]
        if not record then return end
        local token,epoch=record.attempt,providerEpoch
        if not Matches(record,token,epoch)then return end
        record.ready,record.status=ready,status
        Notify(record,token,epoch)
    end)
    return owner
end
function Fonts:Retire(owner)
    Receiver(self)
    RetireState(State(owner))
end
function Fonts:Cancel(owner,region)
    Receiver(self)
    PublicRegion(region)
    local state=State(owner)
    local record=state.records[region]
    if record then Drop(state,record)end
    StopIfIdle()
end
function Fonts:Bind(owner,region,requested,name,size,flags)
    Receiver(self)
    PublicRegion(region)
    if issecretvalue(requested)or issecretvalue(name)or issecretvalue(size)or issecretvalue(flags)
        or type(requested)~="string"or requested==""
        or name~=nil and type(name)~="string"
        or type(size)~="number"or size~=size or size<6 or size>96 or type(flags)~="string"then
        Fault("runtime font bind requires public explicit recipe input")
    end
    local state=State(owner)
    if not state.active then return false,"cancelled"end
    local previous=state.records[region]
    if previous and previous.requested==requested and previous.name==name
        and previous.size==size and previous.flags==flags then
        if not Current(previous)then return false,"cancelled"end
        -- A required next-turn refusal raises in the native owner before its
        -- success callback. Read that owner's cached receipt on a later real
        -- presenter call; this does not resolve media or repeat a native setter.
        if previous.status=="pending"then
            local token,epoch=previous.attempt,providerEpoch
            local ready, status = Native.Bind(Native, state.native, region, previous.effective, previous.size, previous.flags, previous.required)

            if not Matches(previous,token,epoch)then return false,"cancelled"end
            previous.ready,previous.status=ready,status
            if status=="failed"then interests[previous]=nil;StopIfIdle()end
        end
        return previous.ready,previous.status
    end
    local record={owner=setmetatable({owner},{__mode="v"}),region=region,
        requested=requested,name=name,size=size,flags=flags,live=true,binding=true,
        ready=false,status="new"}
    local token={}
    record.attempt=token
    local priorRegion=regions[region]
    local priorState=priorRegion and Owned(priorRegion)
    state.records[region]=record
    regions[region]=record
    do (function()
        if previous then Drop(state,previous)end
        if priorRegion and priorRegion~=previous and priorState then Drop(priorState,priorRegion)end
        if not Current(record)then return end
        local face,required,key=Describe(requested,name)
        if not Current(record)then return end
        if issecretvalue(face)or issecretvalue(required)or issecretvalue(key)
            or type(required)~="boolean"
            or not (type(face)=="string"and face~=""and key==nil
                or face==nil and required==false and type(key)=="string"and key~="")then
            Fault("invalid runtime font policy result")
        end
        record.face,record.required,record.key=face,required,key
        if key then
            interests[record]=true
            Discover()
            if not Current(record)then return end
            if SyncProvider()then Update(Snapshot())end
        end
        if Current(record)and record.status=="new"then Refresh(record,false)end
        StopIfIdle()
    end)() end
    record.binding=false

    if not Current(record)then return false,"cancelled"end
    return record.ready,record.status
end