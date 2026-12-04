local _, private = ...
local Fonts=assert(private.MenuFonts,"BlitzFramesTwo Beta: menu font cohorts are required")
local Describe=assert(private.DescribeMenuFont,"BlitzFramesTwo Beta: menu font policy is required")
assert(type(issecretvalue)=="function" and type(Describe)=="function",
    "BlitzFramesTwo Beta: menu fitting public-input APIs are required")
assert(private.MenuFitting==nil,"BlitzFramesTwo Beta: menu fitting owner already exists")
local Fits={}
private.MenuFitting=Fits
local owners=setmetatable({}, {__mode="k"})
local stateKey={}
local Current,Failure,StartFonts,Schedule,Measure
local function Fault(message)error("BlitzFramesTwo Beta: "..message,3)end
local function Receiver(self)
    if issecretvalue(self)or self~=Fits then Fault("invalid menu fitting receiver")end
end
local function State(owner)
    if issecretvalue(owner)or type(owner)~="table"or owners[owner]~=true then Fault("invalid menu fitting owner")end
    return assert(rawget(owner,stateKey),"BlitzFramesTwo Beta: missing menu fitting state")
end
local function Owned(record)
    local owner=record.owner[1]
    if not owner or owners[owner]~=true then return nil end
    local state=rawget(owner,stateKey)
    if state and state.active and state.current==record then return state end
end
local function Stop(record,fonts)
    local cancel=record.cancel
    record.cancel,record.layout=nil,nil

    if fonts and record.cohort then
        Fonts.Retire(Fonts, record.cohort)

    end
    if cancel then
        cancel()

    end

end
local function Retire(state)
    local record=state.current
    state.active,state.current,state.cohort,state.operation=false,nil,nil,{}
    if record then Stop(record,true)end
end
Failure=function(record,cause)
    local state=Owned(record)
    if not state or record.status=="failed"then return end
    record.status="failed"
    if state.cohort==record.cohort then state.cohort=nil end
    Stop(record, true)
    if Owned(record)==state then state.onState(record.receipt, false, "failed", cause)end
end
local function Guard(record,fn)
    local result = fn()

    return result
end
Current=function(record)
    local state=Owned(record)
    if not state or record.status=="failed"or record.status=="invalidated"then return false end
    local active = state.isCurrent()

    if Owned(record)~=state or record.status=="failed"or record.status=="invalidated"then return false end
    if issecretvalue(active)or type(active)~="boolean"then Failure(record)Fault("menu fitting lifetime must return public boolean")end
    if not active then Retire(state)return false end
    return Owned(record)==state
end
local function Notify(record,ready,status)
    if not Current(record)then return false end
    if record.status==status then return true end
    record.status=status
    Owned(record).onState(record.receipt,ready,status)
    return Current(record)
end
local function Plain(value,name)
    if issecretvalue(value)or type(value)~="table"or getmetatable(value)~=nil then Fault(name.." must be a public plain table")end
end
local function Snapshot(requests,copyDesired)
    Plain(requests,"menu fitting batch")
    local n=0
    for key in pairs(requests)do
        if issecretvalue(key)or type(key)~="number"or key<1 or key%1~=0 then Fault("menu fitting batch must be dense")end
        n=n+1
    end
    if n==0 or n~=#requests then Fault("menu fitting batch must be dense and nonempty")end
    local entries,map,desired={},{},copyDesired and {}or nil
    for i=1,n do
        local x=requests[i];Plain(x,"menu fitting request")
        for key in pairs(x)do
            if issecretvalue(key)or (key~="region"and key~="kind"and key~="size"and key~="flags"
                and key~="fit"and key~="public"and key~="width"and key~="revision"and key~="minSize")then Fault("unknown menu fitting field")end
        end
        if issecretvalue(x.region)or type(x.region)~="table"and type(x.region)~="userdata"
            or issecretvalue(x.fit)or issecretvalue(x.public)or issecretvalue(x.width)or issecretvalue(x.revision)
            or type(x.public)~="boolean"or type(x.revision)~="table"
            or (x.fit~="none"and x.fit~="single"and x.fit~="wrap")
            or x.fit~="none"and(not x.public or type(x.width)~="function")
            or x.fit=="none"and x.width~=nil then Fault("explicit public/opaque fitting policy and revision required")end
        if map[x.region]then Fault("duplicate menu fitting region")end
        local recipe=Describe(x.kind,x.size,x.flags)
        if issecretvalue(x.minSize)or x.minSize~=nil and(type(x.minSize)~="number"
            or x.minSize%1~=0 or x.minSize<6 or x.minSize>recipe.size or x.fit=="none")then
            Fault("menu fitting minimum must be a public whole size within its fitted recipe")
        end
        local entry={region=x.region,kind=x.kind,designed=recipe.size,size=recipe.size,face=recipe.face,flags=recipe.flags,
            mode=x.fit,public=x.public,width=x.width,revision=x.revision,floor=x.minSize or math.max(6,math.ceil(recipe.size*0.7))}
        entries[i],map[x.region]=entry,entry
        if desired then desired[i]={region=x.region,kind=x.kind,size=x.size,flags=x.flags,
            fit=x.fit,public=x.public,width=x.width,revision=x.revision,minSize=x.minSize}end
    end
    return entries,map,desired
end
local function Number(value,name,nonnegative)
    if issecretvalue(value)or type(value)~="number"or value~=value or value==math.huge or value==-math.huge
        or nonnegative and value<0 then Fault(name.." must be public finite number")end
    return value
end
local function Getter(record,entry,key)
    local fn=entry.region[key]
    if not Current(record)then return nil end
    assert(type(fn)=="function","BlitzFramesTwo Beta: menu fitting native metric API is required")
    local result=fn(entry.region)
    if not Current(record)then return nil end
    return result
end
Measure=function(record,step)
    if not Current(record)or record.fontStep~=step then return end
    record.passes=record.passes+1
    assert(record.passes<=record.limit,"BlitzFramesTwo Beta: menu fitting exceeded finite size bound")
    local changes,settled={},{}
    for _,entry in ipairs(record.entries)do
        if not Current(record)then return end
        if not entry.settled then
            local over,width,metric=false,nil,nil
            if entry.mode~="none"then
                width=entry.width()
                if not Current(record)then return end
                if issecretvalue(width)then Fault("menu fitting width must be public finite number")end
                if width~=nil then Number(width,"menu fitting width",false)end
                if width and width>1 then
                    if entry.mode=="single"then
                        metric=Getter(record,entry,"GetUnboundedStringWidth")
                        if not Current(record)then return end
                        Number(metric,"menu text width",true)
                        over=metric>width+0.5
                    end
                    -- Native pixel/layout rounding can truncate a bounded
                    -- caption even when its unbounded width fits the budget.
                    if not over then
                        local truncated=Getter(record,entry,"IsTruncated")
                        if not Current(record)then return end
                        if issecretvalue(truncated)or type(truncated)~="boolean"then Fault("menu truncation must be public boolean")end
                        over=truncated
                    end
                end
            end
            if over and entry.size>entry.floor then
                local candidate=math.max(entry.floor,entry.size-1)
                if entry.mode=="single"and metric>width+0.5 then
                    candidate=math.max(entry.floor,math.min(candidate,math.floor(entry.size*width/metric)))
                end
                changes[entry]=candidate
            else settled[entry]=true end
        end
    end
    if not Current(record)then return end
    for entry in pairs(settled)do entry.settled=true end
    if next(changes)then
        for entry,size in pairs(changes)do entry.size=size end
        StartFonts(record)
    else Notify(record,true,"ready")end
end
Schedule=function(record,step)
    if step.scheduled or not Current(record)then return end
    step.scheduled=true
    local job={};record.layout=job
    local reference=setmetatable({record},{__mode="v"})
    local state=Owned(record)
    local cancel=state.scheduleLayout(function()
        local current=reference[1]
        if not current or current.layout~=job then return end
        if not job.registered then job.early=true;Fault("menu layout callback must run at a later layout boundary")end
        current.layout,current.cancel=nil,nil
        Guard(current,function()Measure(current,step)end)
    end)
    if issecretvalue(cancel)or type(cancel)~="function"then Fault("menu layout scheduling requires a public cancellation callback")end
    if not Owned(record)or record.fontStep~=step or record.layout~=job then cancel()return end
    record.cancel=cancel
    job.registered=true
    if job.early then Fault("menu layout callback must run at a later layout boundary")end
end
local function Cohort(state)
    if state.cohort then return state.cohort end
    local cohort
    cohort=Fonts:NewCohort(function()
        local record=state.current
        return record~=nil and record.cohort==cohort and Current(record)
    end,function(receipt,ready,status,cause)
        local record=state.current
        if not record or record.cohort~=cohort then return end
        local step=record.fontStep
        if not step or receipt==step.before then return end
        Guard(record,function()
            if not Current(record)or record.fontStep~=step or not Fonts:IsCurrent(cohort,receipt)then return end
            step.receipt,state.lastFontReceipt=receipt,receipt
            if status=="failed"then Failure(record,cause)return end
            if ready then
                local settled=true
                for _,entry in ipairs(record.entries)do if not entry.settled then settled=false break end end
                if settled then Notify(record,true,"ready")else Schedule(record,step)end
            end
        end)
    end)
    state.cohort=cohort
    return cohort
end
StartFonts=function(record)
    if not Current(record)then return end
    local state=Owned(record)
    record.cohort=Cohort(state)
    if not Current(record)then return end
    local step={before=state.lastFontReceipt}
    record.fontStep=step
    local requests={}
    for i,entry in ipairs(record.entries)do requests[i]={region=entry.region,kind=entry.kind,size=entry.size,flags=entry.flags}end
    Fonts:Commit(record.cohort,requests)
end

function Fits:NewOwner(isCurrent,scheduleLayout,onState)
    Receiver(self)
    if issecretvalue(isCurrent)or issecretvalue(scheduleLayout)or issecretvalue(onState)
        or type(isCurrent)~="function"or type(scheduleLayout)~="function"or type(onState)~="function"then
        Fault("menu fitting requires lifetime, owned layout scheduler and state callbacks")
    end
    local owner=setmetatable({}, {__metatable=false,__newindex=function()Fault("immutable menu fitting owner")end})
    rawset(owner,stateKey,{active=true,isCurrent=isCurrent,scheduleLayout=scheduleLayout,onState=onState})
    owners[owner]=true
    return owner
end
-- Pure complete desired input, shared by inactive logical menu scopes. It
-- validates canonical policy without applying fonts, reading metrics or layout.
function Fits:Snapshot(requests)
    Receiver(self)
    local _,_,desired=Snapshot(requests,true)
    return desired
end
function Fits:IsCurrent(owner,receipt)
    Receiver(self)
    local state=State(owner)
    if issecretvalue(receipt)or type(receipt)~="table"then Fault("menu fitting receipt must be public")end
    return state.active and state.current~=nil and state.current.receipt==receipt
end
function Fits:Retire(owner)Receiver(self)Retire(State(owner))end
function Fits:Invalidate(owner)
    Receiver(self)
    local state=State(owner)
    if not state.active then return end
    state.operation={}
    local record=state.current
    if not record or record.status=="invalidated"or record.status=="failed"then return end
    Guard(record,function()
        record.cacheReady=record.status=="ready"
        record.status="invalidated"
        local cancel=record.cancel
        record.cancel,record.layout=nil,nil

        if record.cohort then
            Fonts.Invalidate(Fonts, record.cohort)

        end
        if cancel then
            cancel()

        end

        if Owned(record)==state then state.onState(record.receipt,false,"invalidated")end
    end)
end
function Fits:Commit(owner,requests)
    Receiver(self)
    local state=State(owner)
    if not state.active then return false,"cancelled",nil end
    local operation={};state.operation=operation
    local entries,map=Snapshot(requests)
    if not state.active or state.operation~=operation then return false,"cancelled",nil end
    local previous=state.current
    local record={owner=setmetatable({owner},{__mode="v"}),receipt=setmetatable({}, {__metatable=false,
        __newindex=function()Fault("immutable menu fitting receipt")end}),entries=entries,map=map,status="new",passes=0,limit=1,cohort=state.cohort}
    local allSettled=true
    for _,entry in ipairs(entries)do
        local reusable=previous and (previous.status=="ready"or previous.status=="invalidated"and previous.cacheReady)
        local old=reusable and previous.map[entry.region]
        if old and old.settled and rawequal(old.revision,entry.revision) and old.kind==entry.kind and old.face==entry.face
            and old.designed==entry.designed and old.flags==entry.flags and old.mode==entry.mode
            and old.public==entry.public and old.width==entry.width and old.floor==entry.floor then entry.size,entry.settled=old.size,true
        else allSettled=false end
        record.limit=math.max(record.limit,math.ceil(entry.designed-entry.floor)+1)
    end
    state.current=record
    Guard(record,function()
        if previous then Stop(previous,false)end
        if not Current(record)then return end
        -- Reconcile full cohort membership even when every retained label is
        -- already fitted: removed regions must immediately lose their claims.
        -- Ready cached fonts need neither another native write nor layout pass.
        if allSettled or Notify(record,false,"pending")then StartFonts(record)end
    end)
    if not Owned(record)then return false,"cancelled",record.receipt end
    return record.status=="ready",record.status,record.receipt
end