-- Desired menu content is separate from native font/layout readiness. Callers
-- invalidate their MenuScopes owner BEFORE visible mutations, then commit these
-- exact descriptors. Apply belongs in font-ready schedule admission, BEFORE
-- queuing the native layout boundary that will read the resulting text metrics.
-- This model neither schedules work nor owns focus, input, alpha or fonts.
local _,private=...
local Fits=assert(private.MenuFitting,"BlitzFramesTwo Beta: canonical menu descriptors are required")
assert(type(issecretvalue)=="function"and type(Fits.Snapshot)=="function",
    "BlitzFramesTwo Beta: menu text descriptor APIs are required")
assert(private.MenuText==nil,"BlitzFramesTwo Beta: menu text model already exists")
local Text={};private.MenuText=Text
local batches=setmetatable({}, {__mode="k"})
local snapshots=setmetatable({}, {__mode="k"})
local claims=setmetatable({}, {__mode="kv"})
local batchKey,snapshotKey={},{}
local function Fault(message)error("BlitzFramesTwo Beta: "..message,3)end
local function Receiver(self)if issecretvalue(self)or self~=Text then Fault("invalid menu text receiver")end end
local function Handle(key,state)
    local handle=setmetatable({}, {__metatable=false,__newindex=function()Fault("immutable menu text handle")end})
    rawset(handle,key,state);return handle
end
local function Batch(batch)
    if issecretvalue(batch)or type(batch)~="table"or batches[batch]~=true then Fault("invalid menu text batch")end
    return rawget(batch,batchKey)
end
local function Live(state)if state.disposed then Fault("menu text batch is disposed")end end
local function Region(region)
    if issecretvalue(region)or type(region)~="table"and type(region)~="userdata"then Fault("menu text region must be public")end
end
local function Record(state,region)
    Region(region)
    return assert(state.map[region],"BlitzFramesTwo Beta: unowned menu text region")
end
local function Snapshot(snapshot)
    if issecretvalue(snapshot)or type(snapshot)~="table"or snapshots[snapshot]~=true then Fault("invalid menu text snapshot")end
    return rawget(snapshot,snapshotKey)
end
local function Copy(request)
    return {region=request.region,kind=request.kind,size=request.size,flags=request.flags,
        fit=request.fit,public=request.public,width=request.width,revision=request.revision,minSize=request.minSize}
end
local function Desired(region,policy)
    if issecretvalue(policy)or type(policy)~="table"or getmetatable(policy)~=nil then Fault("menu text policy must be plain")end
    local request={}
    for k,v in pairs(policy)do
        if issecretvalue(k)or k=="region"or k=="revision"then Fault("menu text owns region and revision")end
        request[k]=v
    end
    request.region,request.revision=region,{}
    return Fits:Snapshot({request})[1]
end
local function Public(value)
    if issecretvalue(value)or type(value)~="string"and type(value)~="number"and value~=nil then
        Fault("public menu text must be a public string, number or nil")
    end
end
local function Dirty(state,record,text)
    record.request.revision={}
    if text then record.textVersion={}end
    if record.included then state.epoch={}end
end
function Text:NewBatch()
    Receiver(self)
    local batch=Handle(batchKey,{records={},map={},epoch={},operation={}});batches[batch]=true;return batch
end
local function Register(batch,region,policy,managed,included)
    local state=Batch(batch);Live(state);Region(region)
    if issecretvalue(included)or type(included)~="boolean"then Fault("explicit menu text membership required")end
    assert(claims[region]==nil,"BlitzFramesTwo Beta: menu text region already owned")
    local operation={};state.operation=operation
    local request=Desired(region,policy)
    if state.disposed or state.operation~=operation then return false,"cancelled"end
    assert(claims[region]==nil,"BlitzFramesTwo Beta: menu text region already owned")
    if not managed then assert(request.fit=="none","BlitzFramesTwo Beta: input font regions cannot be fitted")end
    local sink
    if managed then sink=region.SetText;assert(type(sink)=="function","BlitzFramesTwo Beta: native menu text sink required")end
    local record={region=region,request=request,included=included,managed=managed,sink=sink}
    state.records[#state.records+1]=record;state.map[region]=record;claims[region]=batch
    if included then state.epoch={}end
    return true
end
function Text:RegisterLabel(batch,region,policy,included)Receiver(self)return Register(batch,region,policy,true,included)end
function Text:RegisterFont(batch,region,policy,included)Receiver(self)return Register(batch,region,policy,false,included)end
function Text:SetText(batch,region,value)
    Receiver(self)
    local state=Batch(batch);Live(state);local record=Record(state,region)
    state.operation={}
    assert(record.managed,"BlitzFramesTwo Beta: input text remains native-owned")
    if record.request.public then
        Public(value)
        if record.hasText and record.value==value then return false,record.included end
    end
    record.value,record.hasText=value,true
    Dirty(state,record,true)
    return true,record.included
end
function Text:SetPolicy(batch,region,policy)
    Receiver(self)
    local state=Batch(batch);Live(state);local record=Record(state,region)
    local operation={};state.operation=operation
    local request=Desired(region,policy)
    if state.disposed or state.operation~=operation then return false,"cancelled"end
    if not record.managed then assert(request.fit=="none","BlitzFramesTwo Beta: input font regions cannot be fitted")end
    if request.public and record.hasText then Public(record.value)end
    record.request=request
    -- Font policy changes preserve native content; only its fit/layout recipe
    -- needs a new revision. A still-unapplied desired value keeps its own token.
    Dirty(state,record,false)
    return record.included
end
function Text:Touch(batch,region)
    Receiver(self)
    local state=Batch(batch);Live(state);local record=Record(state,region)
    state.operation={}
    Dirty(state,record,false)
    return record.included
end
function Text:Include(batch,region,included)
    Receiver(self)
    local state=Batch(batch);Live(state);local record=Record(state,region)
    state.operation={}
    if issecretvalue(included)or type(included)~="boolean"then Fault("explicit menu text membership required")end
    if record.included==included then return false end
    record.included=included;state.epoch={};return true
end
function Text:ReadPublic(batch,region)
    Receiver(self)
    local state=Batch(batch);Live(state);local record=Record(state,region)
    assert(record.managed and record.request.public,"BlitzFramesTwo Beta: only public desired captions can be read")
    return record.value
end
function Text:Snapshot(batch)
    Receiver(self)
    local state=Batch(batch);Live(state);local entries={}
    for _,record in ipairs(state.records)do
        if record.included then entries[#entries+1]={record=record,request=Copy(record.request),
            hasText=record.hasText,value=record.value,textVersion=record.textVersion}end
    end
    local snapshot=Handle(snapshotKey,{batch=setmetatable({batch},{__mode="v"}),epoch=state.epoch,entries=entries})
    snapshots[snapshot]=true;return snapshot
end
local function Current(snapshot)
    local batch=snapshot.batch[1]
    if not batch or batches[batch]~=true then return false end
    local state=rawget(batch,batchKey)
    return not state.disposed and state.epoch==snapshot.epoch
end
function Text:IsCurrent(snapshot)Receiver(self)return Current(Snapshot(snapshot))end
function Text:Requests(snapshot)
    Receiver(self)
    local state=Snapshot(snapshot);local requests={}
    for i,entry in ipairs(state.entries)do requests[i]=Copy(entry.request)end
    return requests
end
function Text:Apply(snapshot,isCurrent)
    Receiver(self)
    local state=Snapshot(snapshot)
    if issecretvalue(isCurrent)or type(isCurrent)~="function"then Fault("menu text render lease required")end
    local function Active()
        if not Current(state)then return false end
        local active=isCurrent()
        if issecretvalue(active)or type(active)~="boolean"then Fault("menu text render lease must be public boolean")end
        return Current(state)and active
    end
    for _,entry in ipairs(state.entries)do
        if not Active()then return false end
        local record=entry.record
        if entry.hasText and not rawequal(record.appliedText,entry.textVersion)then
            -- Opaque values are used ONLY as a native sink argument, never
            -- compared, keyed, formatted, measured or read back by this model.
            record.sink(record.region,entry.value)
            if not Active()then return false end
            record.appliedText=entry.textVersion
        end
    end
    return Active()
end
function Text:Dispose(batch)
    Receiver(self)
    local state=Batch(batch)
    state.disposed,state.epoch,state.operation=true,{},{}
    for _,record in ipairs(state.records)do
        if claims[record.region]==batch then claims[record.region]=nil end
        record.value,record.sink=nil,nil
    end
    state.records,state.map={},{}
end
