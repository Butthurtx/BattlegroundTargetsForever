local _,core=...
assert(core.StatusBarMaterials==nil,"BlitzFramesTwo Beta: material owner already exists")
assert(type(issecretvalue)=="function"and type(CreateFrame)=="function",
    "BlitzFramesTwo Beta: public material/event APIs are required")
local Materials={}
core.StatusBarMaterials=Materials
local owners=setmetatable({},{__mode="k"})
local bars=setmetatable({},{__mode="kv"})
local interests=setmetatable({},{__mode="k"})
local stateKey={}
local subscription,eventFrame,listening
local providerEpoch,discoveryEpoch={},{}
local Refresh,SyncProvider,Retire,Revoke,StopIfIdle
local function Fault(message)error("BlitzFramesTwo Beta: "..message,3)end
local function Receiver(self)
    if issecretvalue(self)or self~=Materials then Fault("invalid material receiver")end
end
local function State(owner)
    if issecretvalue(owner)or type(owner)~="table"or owners[owner]~=true then Fault("invalid material owner")end
    return assert(rawget(owner,stateKey),"BlitzFramesTwo Beta: material state is required")
end
local function PublicObject(value)
    if issecretvalue(value)or type(value)~="table"and type(value)~="userdata"then Fault("public native material object is required")end
end
local function PublicKey(value)
    if issecretvalue(value)or type(value)~="string"or value==""then Fault("explicit public material key is required")end
end
local function Texture(bar)
    local texture=bar:GetStatusBarTexture()
    PublicObject(texture)
    assert(type(texture.SetTexture)=="function","BlitzFramesTwo Beta: native material Texture:SetTexture is required")
    return texture
end
local function Success(value)
    if issecretvalue(value)or type(value)~="boolean"then Fault("native material setter must return public boolean")end
    return value
end
local function Owned(record)
    local state=record.state
    return state.active and state.records[record.bar]==record and bars[record.bar]==record
end
local function CurrentState(state)
    if not state.active then return false end
    local epoch=state.epoch
    local current = state.isCurrent()
    local owned=state.active and state.epoch==epoch

    if not owned then return false end
    if issecretvalue(current)or type(current)~="boolean"then
        Retire(state)Fault("material lifetime predicate must be public boolean")
    end
    if not current then Retire(state)return false end
    return state.active and state.epoch==epoch
end
local function Current(record)
    return Owned(record)and CurrentState(record.state)and Owned(record)
end
local function CleanupSubscription(old)
    if old then old.library.UnregisterAllCallbacks(old.owner)end
end
StopIfIdle=function()
    if next(interests)~=nil then return end
    local old=subscription
    subscription,providerEpoch,discoveryEpoch=nil,{},{}

    if listening then listening=false;eventFrame.UnregisterEvent(eventFrame, "ADDON_LOADED")end
    CleanupSubscription(old)

end
Revoke=function(state)
    state.active=false;state.epoch={}
    for _,record in pairs(state.records)do
        record.attempt=nil;interests[record]=nil
    end
end
Retire=function(state)
    Revoke(state)
    StopIfIdle()
end

local function Matches(record,token,epoch)
    return record.attempt==token and Current(record)and record.attempt==token
        and(record.requested=="default"or providerEpoch==epoch)
end

local function Lookup()
    local stub=LibStub
    if issecretvalue(stub) then Fault("material provider identity must be public") end
    if stub==nil then return nil,nil end
    assert(type(stub)=="table" and type(stub.GetLibrary)=="function",
        "BlitzFramesTwo Beta: selected materials require the LibStub library interface")
    local library,minor=stub:GetLibrary("LibSharedMedia-3.0",true)
    if issecretvalue(library) or issecretvalue(minor) then Fault("material library version must be public") end
    if library==nil then return nil,nil end
    assert(type(library)=="table" and type(minor)=="number" and minor==minor
        and minor>=0 and minor<math.huge and minor%1==0
        and type(library.Fetch)=="function" and type(library.GetGlobal)=="function"
        and type(library.RegisterCallback)=="function" and type(library.UnregisterAllCallbacks)=="function",
        "BlitzFramesTwo Beta: selected materials require the complete shared-media interface")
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
    if issecretvalue(kind) or issecretvalue(key)then Fault("material provider events require public keys")end
    if kind~="statusbar"then return end
    -- Genuine source delivery is an ownership boundary before any provider
    -- query. Upstream assignments can expire before fallible release cleanup.
    local pending=Snapshot()

    for i=1,#pending do
        Current(pending[i])

    end
    StopIfIdle()

    if subscription~=candidate or next(interests)==nil then return end
    local records={}
    local globalKey
    if event=="LibSharedMedia_Registered"then
        local value = (function()
            local key=candidate.library:GetGlobal("statusbar")
            if subscription~=candidate then return nil end
            if issecretvalue(key)or key~=nil and type(key)~="string"then
                Fault("material provider override must be public")
            end
            return key
        end)()

        globalKey=value
        if subscription~=candidate then return end
    end
    for record in pairs(interests)do
        if event=="LibSharedMedia_SetGlobal"or record.requested==key or globalKey==key then
            records[#records+1]=record
        end
    end
    Update(records)
end
local function Discover()
    if next(interests)==nil then StopIfIdle()return end
    if not eventFrame then
        eventFrame=CreateFrame("Frame","BlitzBetaStatusBarMaterialEvents")
        eventFrame:SetScript("OnEvent",function(_,event)
            if event~="ADDON_LOADED"then Fault("unexpected runtime material event")end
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
local function Asset(value)
    if issecretvalue(value)then Fault("material provider asset must be public")end
    if type(value)=="string"and value~=""then return value end
    if type(value)=="number"and value>0 and value<math.huge and value%1==0 then return value end
end
Refresh=function(record,force)
    local token,epoch={},providerEpoch
    record.attempt=token
    local function CurrentCall()return Matches(record,token,epoch)end
    local function Call(fn,...)
        if not CurrentCall()then return false end
        fn(...)
        return CurrentCall()
    end
    do (function()
        if not CurrentCall()then return end
        local desired=record.desired
        local asset,status=desired.defaultAsset,"ready"
        if desired.requested~="default"then
            local provider=subscription
            if provider then
                asset=provider.library:Fetch("statusbar",desired.requested,true)
                if not CurrentCall()then return end
                asset=Asset(asset)
                status=asset~=nil and "ready"or"unavailable"
            else asset,status=nil,"provider_pending"end
        end
        if not CurrentCall()then return end
        if not force and record.settled and record.effective==asset
            and record.variant==desired.variant and record.resolution==status then return end
        if asset==nil then
            local texture=Texture(record.bar)
            if not CurrentCall()then return end
            local cleared=Success(texture:SetTexture(nil))
            if not CurrentCall()then return end
            assert(cleared,"BlitzFramesTwo Beta: native material withdrawal failed")
            record.texture,record.effective,record.ready,record.status=texture,nil,false,status
        else
            local accepted=Success(record.bar:SetStatusBarTexture(asset))
            if not CurrentCall()then return end
            local texture=Texture(record.bar)
            if not CurrentCall()then return end
            if not accepted then
                local cleared=Success(texture:SetTexture(nil))
                if not CurrentCall()then return end
                assert(cleared,"BlitzFramesTwo Beta: refused material could not be withdrawn")
                record.texture,record.effective,record.ready,record.status=texture,asset,false,"unavailable"
                if desired.requested=="default"then Fault("required fixed material was refused")end
            else
                record.texture,record.effective,record.ready,record.status=texture,asset,true,"ready"
            end
        end
        if not CurrentCall()then return end
        record.desired.applied(record.bar,record.texture,Call,CurrentCall,record.ready and asset or nil)
        if not CurrentCall()then return end
        record.variant,record.resolution,record.settled=desired.variant,status,true
    end)() end

    return CurrentCall()
end

function Materials:NewOwner(isCurrent)
    Receiver(self)
    assert(type(isCurrent)=="function","BlitzFramesTwo Beta: material lifetime is required")
    local owner={}
    owners[owner]=true
    rawset(owner,stateKey,{isCurrent=isCurrent,active=false,records={},epoch={},initializing=0})
    return owner
end

-- Resource initialization has no selected image or provider interest. A fresh
-- StatusBar returns nil before assignment on70575: own an empty Texture first.
function Materials:Initialize(owner,bar)
    Receiver(self)
    local state=State(owner)
    PublicObject(bar)
    assert(type(bar.CreateTexture)=="function"and type(bar.SetStatusBarTexture)=="function"
        and type(bar.GetStatusBarTexture)=="function","BlitzFramesTwo Beta: native material bar APIs are required")
    local previous=bars[bar]
    assert(previous==nil or previous.state==state,"BlitzFramesTwo Beta: material bar belongs to another owner")
    if previous then
        assert(not previous.initializing,"BlitzFramesTwo Beta: reentrant material initialization")
        return previous.texture
    end
    local record={state=state,bar=bar,initializing=true,ready=false,status="not_requested"}
    state.records[bar]=record;bars[bar]=record
    state.initializing=state.initializing+1
    local created
    local result = (function()
        created=bar:CreateTexture(nil,"ARTWORK")
        PublicObject(created)
        local accepted=Success(bar:SetStatusBarTexture(created))
        assert(accepted,"BlitzFramesTwo Beta: native empty material resource was refused")
        return Texture(bar)
    end)()
    state.initializing=state.initializing-1
    record.initializing=false

    record.texture=result
    return result
end

-- Planning is pure while inactive. No library lookup, selected-image load or
-- hidden preview subscription is admitted until explicit presentation activation.
function Materials:Plan(owner,bar,defaultAsset,requested,variant,applied)
    Receiver(self)
    local state=State(owner)
    PublicObject(bar);PublicKey(defaultAsset);PublicKey(requested);PublicKey(variant)
    assert(type(applied)=="function","BlitzFramesTwo Beta: material style continuation is required")
    local record=assert(state.records[bar],"BlitzFramesTwo Beta: material bar must be initialized")
    assert(bars[bar]==record and not record.initializing,"BlitzFramesTwo Beta: material bar ownership/readiness changed")
    local old=record.desired
    local changed=not old or old.defaultAsset~=defaultAsset or old.requested~=requested or old.variant~=variant
    local desired={defaultAsset=defaultAsset,requested=requested,variant=variant,applied=applied}
    record.desired=desired
    record.requested=requested
    if changed then record.settled=false end
    if not state.active then return true,false,"inactive"end
    if not Current(record)or record.desired~=desired then return false end
    if not changed and record.settled then return true,record.ready,record.status end
    if requested~="default"then
        interests[record]=true
        SyncProvider();Discover()
    else interests[record]=nil end
    if not Current(record)or record.desired~=desired then StopIfIdle()return false end
    local current=Refresh(record,false)
    StopIfIdle()
    return current,record.ready,record.status
end

function Materials:Activate(owner)
    Receiver(self)
    local state=State(owner)
    assert(not state.initializing or state.initializing==0,"BlitzFramesTwo Beta: material activation during initialization")
    if state.active then return CurrentState(state)end
    state.active=true;state.epoch={}
    local activation=state.epoch
    if not CurrentState(state)or state.epoch~=activation then return false end
    local records={}
    for _,record in pairs(state.records)do
        if record.desired then
            records[#records+1]=record
            if record.requested~="default"then interests[record]=true end
        end
    end
    if next(interests)~=nil then SyncProvider();Discover()end
    for i=1,#records do
        if state.epoch~=activation or not state.active then return false end
        if not Refresh(records[i],true)then return false end
    end
    StopIfIdle()
    return state.active and state.epoch==activation
end

function Materials:Retire(owner)
    Receiver(self)
    Retire(State(owner))
end

-- Bulk presenters revoke every old material before font/native cleanup can
-- reenter. Flushing only releases idle subscriptions; it cannot retire a
-- successor activated by that cleanup.
function Materials:Revoke(owner)
    Receiver(self)
    Revoke(State(owner))
end
function Materials:FlushRetirements()
    Receiver(self)
    StopIfIdle()
end