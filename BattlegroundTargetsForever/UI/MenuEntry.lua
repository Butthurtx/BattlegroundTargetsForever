local _,private=...
local Scene=assert(private.MenuScene,"BlitzFramesTwo Beta: entry scene required")
local UI=assert(private.facade.UI,"BlitzFramesTwo Beta: entry UI required")
assert(private.NewMenuEntry==nil,"BlitzFramesTwo Beta: menu entry owner already exists")
local function Read(current,object,method,...)
    if not current()then return false end
    local a,b,c,d,e=object[method](object,...)
    if not current()then return false end
    return true,a,b,c,d,e
end
local function Write(current,object,method,...)
    if not current()then return false end
    object[method](object,...)
    return current()
end
function private.NewMenuEntry(frame,parent,geometry,metrics,callbacks)
    assert(not issecretvalue(callbacks)and type(callbacks)=="table",
        "BlitzFramesTwo Beta: explicit entry callbacks required")
    local cold,ready,depart=callbacks.cold,callbacks.ready,callbacks.depart
    local failed=callbacks.failed
    assert(not issecretvalue(failed)and(failed==nil or type(failed)=="function"),
        "BlitzFramesTwo Beta: optional entry failure callback must be public function")
    assert(not issecretvalue(cold)and not issecretvalue(ready)and not issecretvalue(depart)
        and type(cold)=="function"and type(ready)=="function"and type(depart)=="function"
        and not issecretvalue(geometry)and type(geometry)=="function"
        and not issecretvalue(metrics)and(metrics==false or type(metrics)=="function"),
        "BlitzFramesTwo Beta: cold/ready/depart and explicit metrics policy required")
    local view,scene={},nil
    local operation,record={},nil
    local disposed,disposing=false,false
    local Retire
    local function Live()
        assert(not disposed and not disposing,"BlitzFramesTwo Beta: menu entry disposed")
    end
    local function Current(own,required)
        if disposed or record~=own or not own.active or operation~=own.operation then return false end
        if not required then return true end
        if own.ticket==nil or not Scene:IsReady(scene,own.ticket)then return false end
        local active=private.IsUIPageActive(frame)
        assert(not issecretvalue(active)and type(active)=="boolean",
            "BlitzFramesTwo Beta: menu entry visibility must be public")
        return active and not disposed and record==own and own.active
            and operation==own.operation and Scene:IsReady(scene,own.ticket)
    end
    local function Lease(own,required)return function()return Current(own,required)end end
    local function Guard(own,fn)
        local a, b, c = fn()

        return a,b,c
    end
    local function Cold(own)
        own.cold=true
        cold(Lease(own,false),Read,Write)
    end
    local function Signal(_,ticket,isReady,status,cause)
        local own=record
        if not own or not Current(own,false)or not own.started then return end
        if own.ticket~=nil and own.ticket~=ticket then return end
        own.ticket=ticket
        if status=="failed"then

            if failed then failed(Lease(own,false), cause)end
            do (function()if Current(own,false)then view:Hide()end end)() end

            return
        end
        if not isReady then
            if own.phase~="shown"then
                own.phase="pending"
                if not own.cold then Guard(own,function()Cold(own)end)end
            end
            return
        end
        if own.phase=="shown"then return end
        Guard(own,function()
            if not Current(own,true)then return end
            own.phase,own.cold="starting",false
            ready(Lease(own,true),Read,Write)
            if Current(own,true)then own.phase="shown"
            elseif Current(own,false)and not own.cold then own.phase="pending";Cold(own)end
        end)
    end
    Retire=function()
        local own=record
        if not own then return false end
        record=nil;own.active=false;operation={}
        local retired=operation
        own.retiredOperation=retired
        Scene.Deactivate(Scene, scene)
        depart(function()return not disposed and operation==retired end, own.phase=="shown", Read, Write)

        return true
    end
    do (function()
        scene=Scene:New(frame,parent,Signal,function(s,current)geometry(s,current,Read,Write)end,false)
        if metrics~=false then Scene:AddMetrics(scene,function(s,current)metrics(s,current,Read,Write)end)end
        UI:OnDeactivate(frame,function()if not disposed then Retire()end end)
    end)() end

    view.scene=scene
    function view:CaptureLease()
        assert(self==view,"BlitzFramesTwo Beta: invalid menu entry receiver")
        local captured=operation
        return function()return not disposed and operation==captured end
    end
    function view:Prepare()
        assert(self==view,"BlitzFramesTwo Beta: invalid menu entry receiver");Live()
        local previous=record
        Retire()
        if previous and operation~=previous.retiredOperation then return false end
        operation={}
        local own={active=true,operation=operation,phase="prepared",started=false}
        record=own
        Guard(own,function()Cold(own)end)
        return Current(own,false)
    end
    function view:Show(restart,afterShow)
        assert(self==view and not issecretvalue(restart)and type(restart)=="boolean"
            and type(afterShow)=="function","BlitzFramesTwo Beta: explicit menu show intent/refresh required")
        Live()
        if restart or record==nil or record.sceneLease and not record.sceneLease()then
            if not self:Prepare()then return false,"superseded"end
        end
        local own=record
        if not own then return false,"superseded"end
        return Guard(own,function()
            if not Current(own,false)then return false,"superseded"end
            frame:Show()
            if not Current(own,false)then return false,"superseded"end
            afterShow(Lease(own,false))
            if not Current(own,false)then return false,"superseded"end
            if not own.started then
                own.started=true
                local _,status,ticket=Scene:Activate(scene)
                if not Current(own,false)then return false,"superseded"end
                if own.ticket~=nil and own.ticket~=ticket then return false,"superseded"end
                own.ticket=ticket;own.sceneLease=Scene:CaptureLease(scene)
                if status=="cancelled"then self:Hide()return false,"cancelled"end
            end
            local ready=Current(own,true)
            if not Current(own,false)then return false,"superseded"end
            return ready,own.phase,Lease(own,false)
        end)
    end
    function view:Depart()
        assert(self==view,"BlitzFramesTwo Beta: invalid menu entry receiver")
        if disposed then return false end
        return Retire()
    end
    function view:Hide()
        assert(self==view,"BlitzFramesTwo Beta: invalid menu entry receiver")
        if disposed then return false end
        local previous=record
        Retire()
        if record~=nil or previous and operation~=previous.retiredOperation then return false end
        local hidden=operation
        frame:Hide()
        return not disposed and operation==hidden
    end
    function view:Dispose()
        assert(self==view,"BlitzFramesTwo Beta: invalid menu entry receiver")
        if disposed or disposing then return false end
        disposing=true
        Retire()
        disposed=true
        Scene.Dispose(Scene, scene)
        frame.Hide(frame)

        return true
    end
    return view
end