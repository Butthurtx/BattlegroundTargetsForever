local _, private = ...
local Native = assert(private.FontRequests, "BlitzFramesTwo Beta: font requester is required")
local Describe = assert(private.DescribeMenuFont, "BlitzFramesTwo Beta: menu font policy is required")
assert(type(issecretvalue)=="function" and type(Describe)=="function"
    and type(Native.NewOwner)=="function" and type(Native.Bind)=="function"
    and type(Native.Retire)=="function", "BlitzFramesTwo Beta: menu font ownership APIs are required")
assert(private.MenuFonts==nil, "BlitzFramesTwo Beta: menu font cohorts already exist")
local Menu = {}
private.MenuFonts = Menu
local cohorts = setmetatable({}, {__mode="k"})
local claims = setmetatable({}, {__mode="kv"})
local stateKey = {}
local initializer,constructing

local function Fault(message) error("BlitzFramesTwo Beta: "..message,3) end
local function Receiver(self)
    if issecretvalue(self) or self~=Menu then Fault("invalid menu font receiver") end
end
local function State(cohort)
    if issecretvalue(cohort) or type(cohort)~="table" or cohorts[cohort]~=true then
        Fault("invalid menu font cohort")
    end
    return assert(rawget(cohort,stateKey),"BlitzFramesTwo Beta: missing menu font state")
end
local function Owned(commit)
    local cohort=commit.cohort[1]
    if not cohort or cohorts[cohort]~=true then return nil end
    local state=rawget(cohort,stateKey)
    if state and state.active and state.current==commit then return state end
end
local function CancelNative(commit)
    local owner=commit.owner
    commit.owner=nil
    if owner then Native:Retire(owner) end
end
local function Stop(commit)
    for _,entry in ipairs(commit.entries)do
        if claims[entry.region]==commit then claims[entry.region]=nil end
    end
    CancelNative(commit)
end
local function Retire(state)
    local commit=state.current
    state.active,state.current,state.operation=false,nil,{}
    if commit then Stop(commit) end
end
local function Failure(commit,cause)
    local state=Owned(commit)
    if not state or commit.status=="failed" then return end
    commit.status="failed"
    -- Revoke all request/claim authority before the synchronous observer. Its
    -- errors are secondary to the original exception being propagated.
    Stop(commit)
    if Owned(commit)==state then
        state.onFontState(commit.receipt, false, "failed", cause)
    end
end
local function Guard(commit,fn)
    local result = fn()

    return result
end
local function Current(commit)
    local state=Owned(commit)
    if not state or commit.status=="failed" or commit.status=="invalidated" then return false end
    local current = state.isCurrent()

    if Owned(commit)~=state or commit.status=="failed" or commit.status=="invalidated" then return false end
    if issecretvalue(current) or type(current)~="boolean" then
        Failure(commit)
        Fault("menu font lifetime must return a public boolean")
    end
    if not current then Retire(state) return false end
    return Owned(commit)==state
end
local function Notify(commit,ready,status)
    if not Current(commit) then return false end
    if commit.status==status then return true end
    commit.status=status
    local state=Owned(commit)
    state.onFontState(commit.receipt,ready,status)
    return Current(commit)
end
local function Finish(commit)
    if not Current(commit) then return false end
    for _,entry in ipairs(commit.entries)do if not entry.ready then return false end end
    return Notify(commit,true,"ready")
end
local function Plain(value,description)
    if issecretvalue(value) or type(value)~="table" or getmetatable(value)~=nil then
        Fault(description.." must be a public plain table")
    end
end
-- A loose custom font must first be associated with a native FontObject.
-- This scratch region never displays menu copy or changes an actual label's
-- inherited style. Its void setter initializes an asset, not label readiness:
-- the original FontRequests binding below still has to succeed independently.
local function InitializeAsset(entry,current)
    if not current()then return false end
    if not initializer then
        assert(not constructing,"BlitzFramesTwo Beta: reentered menu font initializer construction")
        constructing=true
        local host
        local result = (function()
            assert(type(CreateFrame)=="function"and type(CreateFont)=="function",
                "BlitzFramesTwo Beta: native menu FontObject APIs are required")
            host=CreateFrame("Frame",nil,UIParent)
            host:Hide()
            local scratch=host:CreateFontString(nil,"OVERLAY")
            local font=CreateFont("BlitzFramesTwoBetaMenuFontInitializer")
            assert(not issecretvalue(font)and(type(font)=="table"or type(font)=="userdata")
                and type(scratch.SetFontObject)=="function"and type(font.SetFont)=="function",
                "BlitzFramesTwo Beta: native menu font initialization sinks are required")
            scratch:SetFontObject(font)
            return {host=host,scratch=scratch,font=font,recipes={}}
        end)()
        constructing=false

        initializer=result
    end
    if not current()then return false end
    local bySize=initializer.recipes[entry.face]
    local byFlags=bySize and bySize[entry.size]
    if byFlags and byFlags[entry.flags]then return true end
    local setter=initializer.font.SetFont
    if not current()then return false end
    assert(type(setter)=="function","BlitzFramesTwo Beta: native menu FontObject SetFont is required")
    setter(initializer.font,entry.face,entry.size,entry.flags)
    if not current()then return false end
    -- A nested independent cohort can initialize another recipe while this
    -- native setter runs. Merge its cache, never replace its completed entries.
    bySize=initializer.recipes[entry.face]
    if not bySize then bySize={} initializer.recipes[entry.face]=bySize end
    byFlags=bySize[entry.size]
    if not byFlags then byFlags={} bySize[entry.size]=byFlags end
    byFlags[entry.flags]=true
    return true
end
local function Snapshot(cohort,requests)
    Plain(requests,"menu font batch")
    local count=0
    for key in pairs(requests)do
        if issecretvalue(key) or type(key)~="number" or key<1 or key%1~=0 then
            Fault("menu font batch must be a dense nonempty array")
        end
        count=count+1
    end
    if count==0 or count~=#requests then Fault("menu font batch must be a dense nonempty array") end
    local entries,map={},{}
    for index=1,count do
        local item=requests[index]
        Plain(item,"menu font request")
        for key in pairs(item)do
            if issecretvalue(key) or (key~="region" and key~="kind" and key~="size" and key~="flags") then
                Fault("unknown menu font request field")
            end
        end
        local region=item.region
        if issecretvalue(region) or type(region)~="table" and type(region)~="userdata" then
            Fault("menu font request requires a public native region")
        end
        if map[region] then Fault("duplicate menu font region") end
        local claimed=claims[region]
        if claimed and claimed.cohort[1]~=cohort then Fault("menu font region belongs to another cohort") end
        local recipe=Describe(item.kind,item.size,item.flags)
        local entry={region=region,face=recipe.face,size=recipe.size,flags=recipe.flags,ready=false}
        entries[index],map[region]=entry,entry
    end
    return entries,map
end
local function Receipt()
    return setmetatable({}, {__metatable=false,__newindex=function()Fault("immutable menu font receipt")end})
end

function Menu:NewCohort(isCurrent,onFontState)
    Receiver(self)
    if issecretvalue(isCurrent) or issecretvalue(onFontState)
        or type(isCurrent)~="function" or type(onFontState)~="function" then
        Fault("menu font cohort requires lifetime and state callbacks")
    end
    local cohort=setmetatable({}, {__metatable=false,__newindex=function()Fault("immutable menu font cohort")end})
    rawset(cohort,stateKey,{active=true,isCurrent=isCurrent,onFontState=onFontState})
    cohorts[cohort]=true
    return cohort
end

function Menu:IsCurrent(cohort,receipt)
    Receiver(self)
    local state=State(cohort)
    if issecretvalue(receipt) or type(receipt)~="table" then Fault("menu font receipt must be public") end
    -- Affinity only, including a failed receipt while its caller closes gates.
    -- This is not native visibility, font readiness or completed layout.
    return state.active and state.current~=nil and state.current.receipt==receipt
end

function Menu:Retire(cohort)
    Receiver(self)
    Retire(State(cohort))
end

function Menu:Invalidate(cohort)
    Receiver(self)
    local state=State(cohort)
    if not state.active then return end
    state.operation={}
    local commit=state.current
    if not commit or commit.status=="invalidated" or commit.status=="failed" then return end
    Guard(commit,function()
        -- Retain claims and exact applied recipes, but no request may act on
        -- the old intent while the caller prepares a replacement snapshot.
        commit.status="invalidated"
        CancelNative(commit)
        if Owned(commit)==state then state.onFontState(commit.receipt,false,"invalidated") end
    end)
end

function Menu:Commit(cohort,requests)
    Receiver(self)
    local state=State(cohort)
    if not state.active then return false,"cancelled",nil end
    local operation={}
    state.operation=operation
    -- Pure canonical policy snapshot: malformed input cannot retire or rewrite
    -- a previously valid batch. Reentrant newer commits retain authority.
    local entries,map=Snapshot(cohort,requests)
    if not state.active or state.operation~=operation then return false,"cancelled",nil end
    local previous=state.current
    local active = state.isCurrent()

    if not state.active or state.operation~=operation then return false,"cancelled",nil end
    if issecretvalue(active) or type(active)~="boolean" then
        if previous then Failure(previous,active) else Retire(state)end
        Fault("menu font lifetime must return a public boolean")
    end
    if not active then Retire(state) return false,"cancelled",nil end
    -- A lifetime callback may have claimed a region for a different cohort.
    for _,entry in ipairs(entries)do
        local claimed=claims[entry.region]
        if claimed and claimed.cohort[1]~=cohort then Fault("menu font region belongs to another cohort") end
    end
    local commit={cohort=setmetatable({cohort},{__mode="v"}),receipt=Receipt(),entries=entries,map=map,status="new"}
    if previous and previous.status~="failed" then
        for _,entry in ipairs(entries)do
            local old=previous.map[entry.region]
            if old and old.ready and old.face==entry.face and old.size==entry.size and old.flags==entry.flags then
                entry.ready=true
            end
        end
    end
    state.current=commit
    for _,entry in ipairs(entries)do claims[entry.region]=commit end
    Guard(commit,function()
        if previous then Stop(previous) end
        if not Current(commit) then return end
        local allReady=true
        for _,entry in ipairs(entries)do if not entry.ready then allReady=false break end end
        if allReady then Finish(commit) return end
        if not Notify(commit,false,"pending") then return end
        commit.owner=Native:NewOwner(function()return Current(commit)end,function(region,ready,status)
            Guard(commit,function()
                if not Current(commit) then return end
                assert(not issecretvalue(ready) and not issecretvalue(status) and ready==true and status=="ready",
                    "BlitzFramesTwo Beta: required menu font completion must be ready")
                local entry=assert(commit.map[region],"BlitzFramesTwo Beta: unknown menu font completion")
                entry.ready=true
                Finish(commit)
            end)
        end,function(_,cause)Failure(commit,cause)end)
        for _,entry in ipairs(entries)do
            if not Current(commit) then return end
            if not entry.ready then
                local getter=entry.region.GetObjectType
                if not Current(commit) then return end
                assert(type(getter)=="function","BlitzFramesTwo Beta: menu font native type API is required")
                local kind=getter(entry.region)
                if not Current(commit) then return end
                assert(not issecretvalue(kind) and (kind=="FontString" or kind=="EditBox"),
                    "BlitzFramesTwo Beta: menu font sink must be FontString or EditBox")
                if not InitializeAsset(entry,function()return Current(commit)end)then return end
                local ready=Native:Bind(commit.owner,entry.region,entry.face,entry.size,entry.flags,true)
                if not Current(commit) then return end
                entry.ready=ready
            end
        end
        Finish(commit)
    end)
    if not Owned(commit) then return false,"cancelled",commit.receipt end
    return commit.status=="ready",commit.status,commit.receipt
end