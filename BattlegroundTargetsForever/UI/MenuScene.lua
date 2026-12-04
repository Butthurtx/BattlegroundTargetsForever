local _,private=...
local Text=assert(private.MenuText,"BlitzFramesTwo Beta: menu text model required")
local Scopes=assert(private.MenuScopes,"BlitzFramesTwo Beta: menu scopes required")
local UI=assert(private.facade.UI,"BlitzFramesTwo Beta: UI owner required")
assert(type(issecretvalue)=="function"and type(private.NewUILayoutScheduler)=="function"
    and type(private.IsUIPageActive)=="function"and type(UI.OnDeactivate)=="function",
    "BlitzFramesTwo Beta: menu scene lifecycle/layout APIs required")
assert(private.MenuScene==nil,"BlitzFramesTwo Beta: menu scenes already exist")
local Scene={};private.MenuScene=Scene
local registry=setmetatable({}, {__mode="k"});local stateKey={}
local Commit,Queue,Deactivate,Dispose,Start
local retirement
local function Fault(s)error("BlitzFramesTwo Beta: "..s,3)end
local function Receiver(self)if issecretvalue(self)or self~=Scene then Fault("invalid menu scene receiver")end end
local function State(scene)
    if issecretvalue(scene)or type(scene)~="table"or registry[scene]~=true then Fault("invalid menu scene")end
    return rawget(scene,stateKey)
end
local function Live(state)if state.disposed then Fault("menu scene is disposed")end end
local function Frame(frame)
    if issecretvalue(frame)or type(frame)~="table"and type(frame)~="userdata"then Fault("menu scene frame must be public")end
end
local function Owns(life)return life.active and life.state.life==life and not life.state.disposed end
local function Visible(state)
    local visible=private.IsUIPageActive(state.frame)
    if issecretvalue(visible)or type(visible)~="boolean"then Fault("menu scene visibility must be public boolean")end
    return visible
end
local function Active(life)
    if not Owns(life)or not Visible(life.state)then return false end
    if life.parent and not Active(life.parent)then return false end
    return Owns(life)
end
local function Current(life)return Active(life)and life.snapshot~=nil and Text:IsCurrent(life.snapshot)end
local function Signal(life,ready,status,cause)
    if not Owns(life)then return end
    life.ready,life.status=ready,status
    if life.signalReady==ready and life.signalStatus==status then return end
    life.signalReady,life.signalStatus=ready,status
    life.state.onState(life.state.scene,life.ticket,ready,status,cause)
end
-- One synchronous retirement transaction. Reentrant activation is an explicit
-- latest intent, deferred until ALL captured old cohort claims are released.
-- No claim error is caught/retried, no timer or alternate backend is involved.
local function Collect(transaction,scene,operation)
    local function collect(node)
        local state=State(node)
        state.operation=node==scene and operation or {}
        transaction.pending[node]=nil
        local life=state.life;state.life=nil
        if life and not transaction.seen[life]then
            transaction.seen[life]=true;life.active,life.ready=false,false
            transaction.queue[#transaction.queue+1]=life
        end
        for child in pairs(state.children)do collect(child)end
    end
    collect(scene)
end
local function RetireLife(transaction,life)
    local pending=life.pending;life.pending=nil
    local scope=life.scope;life.scope=nil
    if scope then Scopes:Dispose(scope)end
    if pending and pending.cancel then pending.cancel()end
    local layout=life.layout;life.layout=nil
    if layout then layout.cancel()end
end
local function Next(transaction)
    for scene,request in pairs(transaction.pending)do
        local parent=State(scene).parent;local waiting=false
        while parent do
            if transaction.pending[parent]then waiting=true;break end
            parent=State(parent).parent
        end
        if not waiting then return scene,request end
    end
end
local function Drain(transaction)
    local index=1
    while true do
        while index<=#transaction.queue do RetireLife(transaction,transaction.queue[index]);index=index+1 end
        local scene,request=Next(transaction)
        if not scene then break end
        transaction.pending[scene]=nil
        local state=State(scene)
        if not state.disposed and state.operation==request.operation then
            local a, b, c = Start(request)
            do
request.ready,request.status,request.ticket=a,b,c
end
        end
    end
    retirement=nil
end
local function Transaction(scene,operation,request)
    local outer=retirement==nil
    local transaction=retirement or{queue={},seen={},pending={}}
    retirement=transaction
    Collect(transaction,scene,operation)
    if request then transaction.pending[scene]=request end
    if outer then Drain(transaction)end
    return not outer
end
local function Guard(life,fn)
    local intent=life.intent
    local a, b, c = fn()

    return a,b,c
end
local function CancelLayout(life)
    local job=life.layout;life.layout=nil
    if job then job.cancel()end
end
local function Layout(life,callback)
    CancelLayout(life)
    local job={active=true,intent=life.intent};life.layout=job
    function job.cancel()
        job.active=false
        if life.layout==job then life.layout=nil end
        local cancel=job.cancelStage;job.cancelStage=nil
        if cancel then cancel()end
    end
    local function current()
        if not job.active or life.layout~=job or life.intent~=job.intent then return false end
        local active=Current(life)
        return active and job.active and life.layout==job and life.intent==job.intent
    end
    -- This call is inside MenuFitting's guarded font-ready admission. Staging
    -- text here ensures it receives a real later native layout before metrics.
    if not Text:Apply(life.snapshot,function()return current()end)then
        job.cancel();return job.cancel
    end
    local cancel,status=life.state.layoutSchedule(function()
        Guard(life,function()
            if not current()then return end
            life.state.inGeometry=life
            local jobs={}
            for i,record in ipairs(life.state.geometryJobs)do jobs[i]=record end
            local metrics={}
            for i,record in ipairs(life.state.metricJobs)do metrics[i]=record end
            do (function()
                life.state.geometry(life.state.scene,current)
                if not current()then return end
                for _,record in ipairs(jobs)do
                    if not current()then return end
                    if record.active then record.callback(life.state.scene,current)end
                    if not current()then return end
                end
            end)() end
            if life.state.inGeometry==life then life.state.inGeometry=nil end

            if not current()then return end
            local nextCancel,nextStatus=life.state.layoutSchedule(function()
                Guard(life,function()
                    if not current()then return end
                    -- Public text metrics follow a real native turn after ALL
                    -- geometry writers; callbacks retain this exact job lease.
                    for _,record in ipairs(metrics)do
                        if record.active then record.callback(life.state.scene,current)end
                        if not current()then return end
                    end
                    life.layout=nil;job.active=false;job.cancelStage=nil
                    life.geometryIntent=job.intent
                    callback()
                end)
            end)
            if not current()then nextCancel()return end
            job.cancelStage=nextCancel
            if nextStatus=="cancelled"then job.cancel()end
        end)
    end)
    if not current()then cancel()else job.cancelStage=cancel end
    if status=="cancelled"then job.cancel()end
    return job.cancel
end
local function TouchAll(state)
    for _,region in ipairs(state.regions)do Text:Touch(state.batch,region)end
end
local function Dirty(state)
    local life=state.life
    if not life or not Owns(life)then return end
    life.intent={}
    Guard(life,function()
        life.ready=false
        CancelLayout(life)
        Scopes:Invalidate(life.scope)
        if Owns(life)then Queue(life)end
    end)
end
Commit=function(life)
    return Guard(life,function()
        if not Active(life)then return false,"cancelled",life.ticket end
        CancelLayout(life)
        life.snapshot=Text:Snapshot(life.state.batch)
        local requests=Text:Requests(life.snapshot)
        Signal(life,false,"pending")
        if not Current(life)then return false,"cancelled",life.ticket end
        if #requests==0 then
            -- Honest empty UI membership: no native font result is invented.
            Scopes:Deactivate(life.scope);life.started=false;life.empty=true
            Layout(life,function()Signal(life,true,"ready")end)
            return life.ready,life.status,life.ticket
        end
        life.empty=false
        local ready,status,receipt=Scopes:Commit(life.scope,requests)
        if not Current(life)then return false,"cancelled",life.ticket end
        if status=="inactive"then
            life.started=true
            ready,status,receipt=Scopes:Activate(life.scope)
        end
        if not Owns(life)then return false,"cancelled",life.ticket end
        life.fitReceipt=receipt
        return life.ready,life.status,life.ticket
    end)
end
Queue=function(life)
    if life.pending or not Owns(life)then return end
    local job={};life.pending=job
    local cancel,status=life.state.commitSchedule(function()
        Guard(life,function()
            if life.pending~=job or not Owns(life)then return end
            life.pending=nil
            Commit(life)
        end)
    end)
    if life.pending~=job or not Owns(life)then cancel()return end
    job.cancel=cancel
    if status=="cancelled"then life.pending=nil;cancel()end
end
function Scene:Bind(scene,frame)
    Receiver(self)
    local state=State(scene);Live(state);Frame(frame)
    local old=frame._uiMenuScene
    if issecretvalue(old)or old~=nil and old~=scene then Fault("menu scene frame already bound")end
    frame._uiMenuScene=scene;state.bindings[frame]=true
end
function Scene:Of(frame)
    Receiver(self);Frame(frame)
    local scene=frame._uiMenuScene;Live(State(scene));return scene
end
function Scene:New(frame,parent,onState,geometry,layoutAffectsFit)
    Receiver(self);Frame(frame)
    if issecretvalue(onState)or type(onState)~="function"or issecretvalue(geometry)or type(geometry)~="function"
        or issecretvalue(layoutAffectsFit)or type(layoutAffectsFit)~="boolean"
        or type(frame.HookScript)~="function"or type(frame.IsVisible)~="function"or type(frame.GetParent)~="function"then
        Fault("explicit menu scene frame, signals, geometry and coupling required")
    end
    if issecretvalue(parent)then Fault("menu scene parent must be public")end
    if parent~=nil then Live(State(parent))end
    local bound=frame._uiMenuScene
    if issecretvalue(bound)or bound~=nil then Fault("menu scene frame already bound")end
    local state={frame=frame,parent=parent,onState=onState,geometry=geometry,coupled=layoutAffectsFit,
        children=setmetatable({}, {__mode="k"}),bindings=setmetatable({}, {__mode="k"}),regions={},geometryJobs={},metricJobs={},operation={}}
    local scene=setmetatable({}, {__metatable=false,__newindex=function()Fault("immutable menu scene")end})
    rawset(scene,stateKey,state);registry[scene]=true;state.scene=scene
    do (function()
        state.batch=Text:NewBatch()
        state.commitSchedule=private.NewUILayoutScheduler(frame)
        state.layoutSchedule=private.NewUILayoutScheduler(frame)
        self:Bind(scene,frame)
        if parent then Live(State(parent));State(parent).children[scene]=true end
        UI:OnDeactivate(frame,function()if not state.disposed then Deactivate(scene)end end)
        frame:HookScript("OnSizeChanged",function(_,width,height)
            if state.disposed then return end
            local function changed()
                if issecretvalue(width)or issecretvalue(height)or type(width)~="number"or type(height)~="number"
                    or width~=width or height~=height or width<0 or height<0 or width==math.huge or height==math.huge then
                    Fault("menu scene size must be public finite dimensions")
                end
                if state.inGeometry and Owns(state.inGeometry)then return end
                TouchAll(state);Dirty(state)
            end
            if state.life then Guard(state.life,changed)else changed()end
        end)
    end)() end

    return scene
end
local function Register(scene,region,policy,included,fontOnly)
    local state=State(scene);Live(state)
    Frame(region)
    local bound=region._uiMenuScene
    if issecretvalue(bound)or bound~=nil and bound~=scene then Fault("menu scene region already bound")end
    local ok,status
    if fontOnly then ok,status=Text:RegisterFont(state.batch,region,policy,included)
    else ok,status=Text:RegisterLabel(state.batch,region,policy,included)end
    if not ok then return ok,status end
    Scene:Bind(scene,region);state.regions[#state.regions+1]=region
    if included then if state.coupled then TouchAll(state)end;Dirty(state)end
    return true
end
function Scene:RegisterLabel(scene,region,policy,included)Receiver(self)return Register(scene,region,policy,included,false)end
function Scene:RegisterFont(scene,region,policy,included)Receiver(self)return Register(scene,region,policy,included,true)end
function Scene:SetText(scene,region,value)
    Receiver(self);local state=State(scene);Live(state)
    local changed,included=Text:SetText(state.batch,region,value)
    if changed and included then if state.coupled then TouchAll(state)end;Dirty(state)end
    return changed
end
function Scene:SetPolicy(scene,region,policy)
    Receiver(self);local state=State(scene);Live(state)
    local included=Text:SetPolicy(state.batch,region,policy)
    if included then if state.coupled then TouchAll(state)end;Dirty(state)end
end
function Scene:Include(scene,region,included)
    Receiver(self);local state=State(scene);Live(state)
    if Text:Include(state.batch,region,included)then if state.coupled then TouchAll(state)end;Dirty(state)end
end
function Scene:ReadPublic(scene,region)Receiver(self)return Text:ReadPublic(State(scene).batch,region)end
-- Construction affinity includes an explicitly inactive scene. It is NOT
-- font/render readiness and survives desired-data edits, never a new lifetime.
function Scene:CaptureLease(scene)
    Receiver(self);local state=State(scene);Live(state)
    local operation,life=state.operation,state.life
    return function()
        return not state.disposed and state.operation==operation and state.life==life
            and(life==nil or Owns(life))
    end
end
local function AddLayoutCallback(scene,callback,field)
    local state=State(scene);Live(state)
    if issecretvalue(callback)or type(callback)~="function"then Fault("menu layout callback required")end
    local record={active=true,callback=callback}
    state[field][#state[field]+1]=record
    TouchAll(state);Dirty(state)
    return function()
        if not record.active then return false end
        record.active,record.callback=false,nil
        if state.disposed then return false end
        for i,owned in ipairs(state[field])do
            if owned==record then table.remove(state[field],i)break end
        end
        TouchAll(state);Dirty(state);return true
    end
end
function Scene:AddGeometry(scene,callback)
    Receiver(self);return AddLayoutCallback(scene,callback,"geometryJobs")
end
function Scene:AddMetrics(scene,callback)
    Receiver(self);return AddLayoutCallback(scene,callback,"metricJobs")
end

function Scene:Geometry(scene,fn)
    Receiver(self);local state=State(scene);Live(state)
    if issecretvalue(fn)or type(fn)~="function"then Fault("menu scene geometry callback required")end
    local life=state.life
    if not life then
        local operation,mutation=state.operation,{};state.mutation=mutation
        local function current()
            return not state.disposed and state.life==nil and state.operation==operation and state.mutation==mutation
        end
        fn(current)
        if not current()then return false end
        TouchAll(state);return true
    end
    local intent={};life.intent=intent;life.ready=false
    local function current()return Owns(life)and life.intent==intent end
    return Guard(life,function()
        CancelLayout(life)
        Scopes:Invalidate(life.scope)
        if not current()then return false end
        local previous=state.inGeometry;state.inGeometry=life
        fn(current)
        if state.inGeometry==life then state.inGeometry=previous end

        if not current()then return false end
        TouchAll(state);Dirty(state);return true
    end)
end
Start=function(request)
    local scene,operation=request.scene,request.operation
    local state=State(scene)
    if state.disposed or state.operation~=operation then return false,"cancelled",request.ticket end
    local parent=state.parent and State(state.parent).life
    if state.parent and(not parent or not Active(parent))then return false,"cancelled",request.ticket end
    if state.disposed or state.operation~=operation then return false,"cancelled",request.ticket end
    local ticket=request.ticket
    local life={state=state,parent=parent,active=true,ready=false,ticket=ticket,intent={}};state.life,state.ticket=life,ticket
    return Guard(life,function()
        life.scope=Scopes:NewScope(function()return Current(life)end,function(callback)return Layout(life,callback)end,
            function(receipt,ready,status,cause)
                if not Owns(life)then return end
                if status=="failed"and life.snapshot and not Text:IsCurrent(life.snapshot)then return end
                life.fitReceipt=receipt
                -- Cached retained fonts need no fitting/metric pass, but a
                -- membership commit still requires its own native geometry.
                if ready and life.geometryIntent~=life.intent then
                    Layout(life,function()Signal(life,true,status,cause)end)
                else Signal(life,ready,status,cause)end
            end)
        if not Owns(life)then Scopes:Dispose(life.scope)return false,"cancelled",ticket end
        return Commit(life)
    end)
end
function Scene:Activate(scene)
    Receiver(self);local state=State(scene);Live(state)
    local operation={};state.operation=operation
    local ticket=setmetatable({}, {__metatable=false,__newindex=function()Fault("immutable menu scene ticket")end})
    state.ticket=ticket
    local request={scene=scene,operation=operation,ticket=ticket}
    local deferred=Transaction(scene,operation,request)
    if deferred then return false,"deferred",ticket end
    return request.ready==true,request.status or"cancelled",ticket
end
Deactivate=function(scene)
    local state=State(scene);local operation={};state.operation=operation
    Transaction(scene,operation)
end
function Scene:Deactivate(scene)Receiver(self)return Deactivate(scene)end
Dispose=function(scene)
    local state=State(scene)
    if state.disposed then return end
    state.disposed=true
    Deactivate(scene)
    local children={};for child in pairs(state.children)do children[#children+1]=child end
    for _,child in ipairs(children)do Dispose(child)end
    if state.batch then Text:Dispose(state.batch)end
    if state.parent then State(state.parent).children[scene]=nil end
    for frame in pairs(state.bindings)do if frame._uiMenuScene==scene then frame._uiMenuScene=nil end end
    for _,record in ipairs(state.geometryJobs)do record.active,record.callback=false,nil end
    for _,record in ipairs(state.metricJobs)do record.active,record.callback=false,nil end
    state.bindings,state.regions,state.children,state.geometryJobs,state.metricJobs={},{},{},{},{}
end
function Scene:Dispose(scene)Receiver(self)return Dispose(scene)end
function Scene:IsCurrent(scene,ticket)
    Receiver(self);local state=State(scene)
    if issecretvalue(ticket)or type(ticket)~="table"then Fault("menu scene ticket must be public")end
    return not state.disposed and state.ticket==ticket
end
function Scene:IsReady(scene,ticket)
    Receiver(self);local state=State(scene)
    if not self:IsCurrent(scene,ticket)then return false end
    local life=state.life
    if not life or not Owns(life)or not life.ready or not Text:IsCurrent(life.snapshot)then return false end
    return life.empty or life.fitReceipt~=nil and Scopes:IsReady(life.scope,life.fitReceipt)
end