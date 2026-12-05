local _,core=...
local private=core.modules.targets
local Bars=BlitzBetaCore.Bars
assert(type(SLASH_PING1)=='string'and type(issecretvalue)=='function'
    and type(InCombatLockdown)=='function'
    and type(ClearOverrideBindings)=='function'and type(SetOverrideBindingClick)=='function',
    'BlitzFramesTwo Beta: native secure command APIs are required')
assert(type(Bars.CaptureAssignment)=='function'and type(Bars.IsAssignmentCurrent)=='function',
    'BlitzFramesTwo Beta: secure commands require exact bar assignments')
local PING=SLASH_PING1
local PING_TYPES={Attack='1',Warning='2',OnMyWay='3',Assist='4'}
local NATIVE_PINGS={PING..' [@target]',PING..' [@target] 1',PING..' [@target] 2',PING..' [@target] 3',PING..' [@target] 4'}
local MACRO,CONFIG_FIELDS={}, {'rightClickPing','clearTargetOnLeftClick','leftAction','rightAction','ping','mouseoverOnly'}
for i=1,9 do
    local prefix='macro'..i
    MACRO[i]={key='macroKey'..i,alternate='macroAltKey'..i,proxy='macroProxyName'..i,
        has=prefix..'-hastarget',none=prefix..'-notarget',body='body'..i,binding='key'..i,altBinding='alternate'..i}
    CONFIG_FIELDS[#CONFIG_FIELDS+1]='body'..i;CONFIG_FIELDS[#CONFIG_FIELDS+1]='key'..i;CONFIG_FIELDS[#CONFIG_FIELDS+1]='alternate'..i
end
local CYCLE_KEYS={'cycleUp','cycleUpAlt','cycleDown','cycleDownAlt'}
local CYCLE_PROXY={cycleUp='cycleUp',cycleUpAlt='cycleUp',cycleDown='cycleDown',cycleDownAlt='cycleDown'}
local states,dirtyEntries,dirtyPools={},{},{}
local frame=CreateFrame('Frame','BlitzFramesTwoBetaCommands')
local scheduled,flushing=nil,false
local Flush,Request
local function Context()local s=core.environmentSession;if s then return s.domainID,s.sessionEpoch end end
local function Plain(value)return not issecretvalue(value)end
local function Bool(path)
    local value=core.GetStoredSetting(path)
    assert(Plain(value)and type(value)=='boolean','BlitzFramesTwo Beta: canonical command boolean is required: '..path)
    return value
end
local function Key(value)
    assert(Plain(value)and(value==nil or type(value)=='string'and value~=''),
        'BlitzFramesTwo Beta: public key binding or explicit unbound state is required')
    return value
end
local function Bindings()
    local value=core.publishedChannels['core.bindings']
    if value==nil then return end
    assert(Plain(value)and type(value)=='table'and Plain(value.domainID)and value.domainID~=nil
        and Plain(value.sessionEpoch)and type(value.sessionEpoch)=='number'and value.sessionEpoch%1==0
        and Plain(value.revision)and type(value.revision)=='number'and value.revision>=1
        and value.revision<math.huge and value.revision%1==0,
        'BlitzFramesTwo Beta: canonical binding publication metadata is required')
    local domain,epoch=Context()
    if value.domainID~=domain or value.sessionEpoch~=epoch then return end
    return value
end
local function SameConfig(a,b)
    if a==b then return true end
    if not a or not b then return false end
    for _,key in ipairs(CONFIG_FIELDS)do if a[key]~=b[key]then return false end end
    return true
end
local function ReadConfig(role,venue,bindings)
    local prefix='targets.'..venue..'.'..role
    local left,right=core.GetStoredSetting(prefix..'.pingLeftAction'),core.GetStoredSetting(prefix..'.pingRightAction')
    assert(Plain(left)and Plain(right)and PING_TYPES[left]and PING_TYPES[right],
        'BlitzFramesTwo Beta: canonical ping actions are required')
    local config={rightClickPing=role=='enemy'and Bool('targets.common.rightClickPing'),
        clearTargetOnLeftClick=Bool('targets.common.clearTargetOnLeftClick'),leftAction=left,rightAction=right,
        ping=Key(bindings.ping),mouseoverOnly=Bool('targets.common.cycleMouseoverOnly')and not core.HasGlobalCycleWheelBinding(bindings)}
    for i,macro in ipairs(MACRO)do
        local body,key,alternate
        if i<=4 then
            body=core.GetStoredSetting('targets.common.customMacro'..i)
            assert(Plain(body)and type(body)=='string','BlitzFramesTwo Beta: canonical custom macro text is required')
            key=Key(bindings['macro'..i])
        else body=NATIVE_PINGS[i-4];key=Key(bindings['nativePing'..(i-4)]);alternate=Key(bindings['nativePingAlt'..(i-4)])end
        if body==''then key,alternate=nil,nil end
        if not key and not alternate then body=''end -- intentional unbound command
        config[macro.body],config[macro.binding],config[macro.altBinding]=body,key,alternate
    end
    return config
end
local function Pending()return next(dirtyEntries)~=nil or next(dirtyPools)~=nil end
Request=function()
    if scheduled or not Pending()or InCombatLockdown()then return end
    local job={};scheduled=job
    frame.SetScript(frame, 'OnUpdate', function(self)
        if scheduled~=job then return end
        scheduled=nil
        self.SetScript(self, 'OnUpdate', nil)

        if scheduled==nil then Flush()end
    end)

end
local function QueuePool(state)dirtyPools[state]={}end
local function RetirePoolCommands(state,CurrentOwner)
    state.keysInvalid,state.cycleInvalid=true,true

    local function Cleanup(fn,...)
        if not CurrentOwner()then return end
        fn(...);
    end
    local proxies=state.pool.proxies
    Cleanup(ClearOverrideBindings,proxies.cycleUp)
    for _,proxy in ipairs({proxies.cycleUp,proxies.cycleDown})do
        Cleanup(proxy.SetAttribute,proxy,'targetCount',0)
        Cleanup(proxy.SetAttribute,proxy,'macrotext',nil)
    end

    return CurrentOwner()
end
local function QueueEntry(entry,state)
    local request={state=state};dirtyEntries[entry]=request
    if entry.role=='enemy'then QueuePool(state)end
    if not InCombatLockdown()then
        local intent,domain,epoch=state.intent,Context()
        local root,ping=entry.secureRoot,entry.pingRoot
        local function Owned()
            local d,e=Context()
            return dirtyEntries[entry]==request and states[state.pool]==state and state.intent==intent
                and entry.pool==state.pool and entry.secureRoot==root and entry.pingRoot==ping and d==domain and e==epoch
        end
        local lease=Bars:CaptureAssignment(entry)
        if not Owned()then return end
        local record=lease and lease.record;local old=state.installed[entry]
        local retire=not state.ready or state.invalid[entry]or old and(not record or old.name~=record.name
            or old.role~=record.side or old.cycleIndex~=(record.side=='enemy'and entry.roleOrdinal or nil))
        if retire then

            local function Cleanup(fn,...)
                if not Owned()then return end
                fn(...);
            end
            state.invalid[entry]=true
            Cleanup(private.ClearTargetsCommandHover,entry)
            Cleanup(root.Hide,root)
            Cleanup(private.SetTargetsPingArtwork,entry,nil,Owned)
            if entry.role=='enemy'then
                local poolToken=dirtyPools[state]
                Cleanup(RetirePoolCommands,state,function()return Owned()and dirtyPools[state]==poolToken end)
            end

        end
    end
    Request()
end

local function ReadPoolConfig(state,view)
    local bindings=Bindings()
    local revision=bindings and bindings.revision
    local domain,epoch=Context()
    local enemy,friendly
    if bindings then enemy=ReadConfig('enemy',view.venue,bindings);friendly=ReadConfig('friendly',view.venue,bindings)end
    local a,b=not SameConfig(state.enemy,enemy),not SameConfig(state.friendly,friendly)
    local changed=state.publication~=bindings or state.revision~=revision or state.domain~=domain or state.epoch~=epoch
        or state.ready~=(bindings~=nil)or a or b or state.view~=view
    if changed then state.intent={}end
    state.view,state.publication,state.revision,state.domain,state.epoch=view,bindings,revision,domain,epoch
    state.ready=bindings~=nil
    if a then state.enemy=enemy end;if b then state.friendly=friendly end
    local cycleChanged=changed and not state.ready or state.mouseoverOnly~=(enemy and enemy.mouseoverOnly)
    for _,field in ipairs(CYCLE_KEYS)do
        local key=bindings and Key(bindings[field])
        if state[field]~=key then state[field]=key;cycleChanged=true end
    end
    state.mouseoverOnly=enemy and enemy.mouseoverOnly
    if cycleChanged then QueuePool(state)end
    return a,b
end
local function State(pool)
    local state=states[pool]
    if not state then state={pool=pool,installed={},invalid={},names={},wantedNames={},intent={},cycleTouched=0};states[pool]=state end
    local view=Bars:View()
    if view and state.view~=view then ReadPoolConfig(state,view)end
    return state
end
-- Early: a bar is clickable from the moment a player claims it, before it
-- is painted at its turn in the load-in.
Bars:OnAssign(function(_,entry,surface)
    if surface.pool==Bars:Pool()then QueueEntry(entry,State(surface.pool))end
end,true)
Bars:OnRelease(function(_,entry,surface)
    local state=states[surface.pool]
    if state then QueueEntry(entry,state)end -- retirement does not require a live view/publication
end)

function private.RequestTargetsCommandEntry(entry)
    local pool=entry.pool
    if pool.previewCanvas or pool.authored then return end
    local state=states[pool]
    if not state then return end -- untouched prebuilt roots have no commands
    if not state.installed[entry]and not state.invalid[entry]and not Bars:EntityFor(entry)then return end
    QueueEntry(entry,state)
end
local function RefreshConfiguration()
    local pool,view=Bars:Pool(),Bars:View()
    if not pool or not view then return end
    local state=states[pool]
    if not state then return end
    local enemy,friendly=ReadPoolConfig(state,view)

    local function Attempt(fn,...)
        fn(...)

    end
    if enemy or friendly then
        for record,entry in pairs(Bars.entryByEntity)do
            if record.side=='enemy'and enemy or record.side=='friendly'and friendly then Attempt(QueueEntry,entry,state)end
        end
    end
    Attempt(Request)

end
local function Current(work)
    local function Pure()
        local domain,epoch=Context()
        if dirtyEntries[work.entry]~=work.request or states[work.state.pool]~=work.state
            or work.state.intent~=work.intent or work.entry.pool~=work.state.pool
            or work.entry.secureRoot~=work.root or work.entry.pingRoot~=work.ping
            or domain~=work.domain or epoch~=work.epoch then return false end
        if work.install then
            local value=core.publishedChannels['core.bindings']
            if not work.state.ready or value~=work.publication or value.revision~=work.revision
                or value.domainID~=domain or value.sessionEpoch~=epoch then return false end
        end
        return not work.lease or work.lease.record==work.record and work.record.side==work.side
    end
    if not Pure()then return false end
    local active
    if work.lease then active=Bars:IsAssignmentCurrent(work.lease)
    else active=Bars:CaptureAssignment(work.entry)==nil end
    return active and Pure()
end

local function Set(work,object,key,value)
    if not Current(work)then return false end
    object:SetAttribute(key,value)
    return Current(work)
end
local function Call(work,object,method,...)
    if not Current(work)then return false end
    local value=object[method](object,...)
    return Current(work),value
end
-- Texts that depend on whether the player has a target are installed in
-- both forms; the secure pre-click bodies (Provider.lua) choose at the click.
local function Install(work,config)
    local record,entry,root,pool=work.record,work.entry,work.root,work.state.pool
    local fullName=record.name
    if not Set(work,root,'*type1','macro')or not Set(work,root,'*macrotext1',(config.clearTargetOnLeftClick and'/cleartarget\n'or'')..'/targetexact '..fullName)
        or not Set(work,root,'targetName',fullName)then return end
    local action=config.rightClickPing and PING..' [@target]'or'/focus [@target,exists]'
    local has='/cleartarget\n/targetexact '..fullName..'\n'..action..'\n/targetlasttarget'
    local none='/targetexact '..fullName..'\n'..action..'\n/cleartarget'
    if not Set(work,root,'*type2','macro')or not Set(work,root,'pingmacro-hastarget',has)
        or not Set(work,root,'pingmacro-notarget',none)then return end
    local targetLine='/targetexact '..fullName
    local hp='/cleartarget\n'..targetLine..'\n'..PING..' [@target] '
    local np=targetLine..'\n'..PING..' [@target] '
    local h1,n1=hp..PING_TYPES[config.leftAction]..'\n/targetlasttarget',np..PING_TYPES[config.leftAction]..'\n/cleartarget'
    local h2,n2=hp..PING_TYPES[config.rightAction]..'\n/targetlasttarget',np..PING_TYPES[config.rightAction]..'\n/cleartarget'
    local ping=work.ping
    if not Set(work,ping,'*type1','macro')or not Set(work,ping,'*type2','macro')
        or not Set(work,ping,'dock1-hastarget',h1)or not Set(work,ping,'dock1-notarget',n1)
        or not Set(work,ping,'dock2-hastarget',h2)or not Set(work,ping,'dock2-notarget',n2)then return end
    for i,macro in ipairs(MACRO)do
        local body=config[macro.body]
        local proxyName
        if body~=''then proxyName=private.GetTargetsMacroProxyName(entry.surfaceSlotID,i);if not Current(work)then return end;assert(Plain(proxyName)and type(proxyName)=='string','BlitzFramesTwo Beta: installed macro proxy name is required')end
        if not Set(work,root,macro.key,config[macro.binding])or not Set(work,root,macro.alternate,config[macro.altBinding])
            or not Set(work,root,macro.proxy,proxyName)
            or not Set(work,root,macro.has,body~=''and'/cleartarget\n'..targetLine..'\n'..body..'\n/targetlasttarget'or nil)
            or not Set(work,root,macro.none,body~=''and targetLine..'\n'..body..'\n/cleartarget'or nil)then return end
    end
    -- One bit per slot that carries a key: the hover snippets (Provider.lua)
    -- touch only those.
    local mask=0
    for i,macro in ipairs(MACRO)do
        if config[macro.binding]or config[macro.altBinding]then mask=mask+2^(i-1)end
    end
    if not Set(work,root,'macroMask',mask)then return end
    local cycleIndex=record.side=='enemy'and entry.roleOrdinal or nil
    if not Set(work,root,'pingKey',config.ping)
        or not Set(work,root,'cycleUpButton',config.mouseoverOnly and pool.proxies.cycleUp.secureName or nil)
        or not Set(work,root,'cycleDownButton',config.mouseoverOnly and pool.proxies.cycleDown.secureName or nil)
        or not Set(work,root,'cycleIndex',cycleIndex)then return end
    if not private.SetTargetsPingArtwork(entry,config.leftAction,function()return Current(work)end)then return end
    local current,shown=Call(work,root,'IsShown');if not current then return end
    if not shown and not Call(work,root,'Show')then return end
    if not Current(work)then return end
    private.RefreshTargetsCommandHover(entry)
    if not Current(work)then return end
    return{name=record.name,fullName=fullName,role=record.side,slot=entry.surfaceSlotID,cycleIndex=cycleIndex,config=config}
end
local ROOT_FIELDS={'*type1','*macrotext1','*type2','*macrotext2','targetName','cycleIndex','pingmacro-hastarget','pingmacro-notarget','cycleUpButton','cycleDownButton','pingKey','macroMask'}
local DOCK_FIELDS={'*type1','*type2','*macrotext1','*macrotext2','dock1-hastarget','dock1-notarget','dock2-hastarget','dock2-notarget'}
local function Clear(work)
    if not Current(work)then return false end
    private.ClearTargetsCommandHover(work.entry)
    Call(work, work.root, 'Hide')
    if not private.SetTargetsPingArtwork(work.entry,nil,function()return Current(work)end)then return false end

    if not Current(work)then return false end
    for _,field in ipairs(ROOT_FIELDS)do if not Set(work,work.root,field,nil)then return false end end
    for _,field in ipairs(DOCK_FIELDS)do if not Set(work,work.ping,field,nil)then return false end end
    for _,macro in ipairs(MACRO)do
        for _,field in ipairs({macro.key,macro.alternate,macro.proxy,macro.has,macro.none})do if not Set(work,work.root,field,nil)then return false end end
    end
    return Current(work)
end
local function SameEntry(old,record,entry,config)
    return old and old.name==record.name and old.role==record.side
        and old.slot==entry.surfaceSlotID and old.cycleIndex==(record.side=='enemy'and entry.roleOrdinal or nil)
        and SameConfig(old.config,config)
end
local function PoolCurrent(state,token,intent,domain,epoch)
    local d,e=Context()
    return states[state.pool]==state and dirtyPools[state]==token and state.intent==intent and domain==d and epoch==e
end
local function PaintPool(state,token)
    local intent,domain,epoch=state.intent,Context()
    local function CurrentPool()return PoolCurrent(state,token,intent,domain,epoch)end
    local function Put(proxy,key,value)
        if not CurrentPool()then return false end;proxy:SetAttribute(key,value);return CurrentPool()
    end
    local active=state.pool==Bars:Pool()and state.ready
    if not CurrentPool()then return end
    local ready=active
    for entry in pairs(state.invalid)do if entry.role=='enemy'then ready=false;break end end
    for entry,request in pairs(dirtyEntries)do if request.state==state and entry.role=='enemy'then ready=false;break end end
    local wanted=ready and state.wantedNames or{}
    local count=#wanted;local names=state.names;local changed=state.cycleInvalid or count~=#names
    if not changed then for i=1,count do if names[i]~=wanted[i]then changed=true;break end end end
    local proxies=state.pool.proxies
    if changed then
        state.cycleInvalid=true;state.cycleTouched=math.max(state.cycleTouched,count,#names)
        local currentIndex=proxies.cycleUp:GetAttribute('targetIndex')
        if not CurrentPool()then return end
        assert(Plain(currentIndex)and type(currentIndex)=='number','BlitzFramesTwo Beta: initialized secure cycle cursor is required')
        local selected=names[currentIndex];local cursor=1
        if selected then for i=1,count do if wanted[i]==selected then cursor=i;break end end end
        for _,proxy in ipairs({proxies.cycleUp,proxies.cycleDown})do
            if not Put(proxy,'targetCount',0)or not Put(proxy,'macrotext',nil)then return end
            for i=1,state.cycleTouched do if not Put(proxy,'targetCmd'..i,wanted[i]and'/targetexact '..wanted[i]or nil)then return end end
            if not Put(proxy,'targetIndex',cursor)then return end
        end
        for _,proxy in ipairs({proxies.cycleUp,proxies.cycleDown})do if not Put(proxy,'targetCount',count)then return end end
        if not CurrentPool()then return end
        local snapshot={};for i=1,count do snapshot[i]=wanted[i]end
        state.names=snapshot;state.cycleInvalid=false;state.pool.boundTargetCount=count
    end
    local installed=state.installedKeys
    local wantedKeys,same={},not state.keysInvalid
    for _,field in ipairs(CYCLE_KEYS)do
        local key=active and count>0 and state[field]or nil
        if key and state.mouseoverOnly and key:find('MOUSEWHEEL',1,true)then key=nil end
        wantedKeys[field]=key
        if not installed or installed[field]~=key then same=false end
    end
    if same then return true end
    state.keysInvalid=true
    ClearOverrideBindings(proxies.cycleUp)
    if not CurrentPool()then return end
    for _,field in ipairs(CYCLE_KEYS)do
        local key=wantedKeys[field]
        if key then SetOverrideBindingClick(proxies.cycleUp,true,key,proxies[CYCLE_PROXY[field]].secureName,'LeftButton')end
        if not CurrentPool()then return end
    end
    state.installedKeys=wantedKeys;state.keysInvalid=false
    return true
end
local function FlushBody()
    local entries,pools={},{}
    for entry,request in pairs(dirtyEntries)do entries[#entries+1]={entry,request}end
    for state,token in pairs(dirtyPools)do pools[#pools+1]={state,token}end

    for _,item in ipairs(entries)do
        local entry,request=item[1],item[2];local state=request.state
        if dirtyEntries[entry]==request then
            local domain,epoch=Context();local intent=state.intent
            local lease=Bars:CaptureAssignment(entry)
            local active=state.pool==Bars:Pool()
            local work={entry=entry,request=request,state=state,intent=intent,domain=domain,epoch=epoch,
                lease=lease,record=lease and lease.record,side=lease and lease.record.side,root=entry.secureRoot,ping=entry.pingRoot,
                publication=state.publication,revision=state.revision}
            do (function()
                if not Current(work)then return end
                local record=active and work.record
                local old=state.installed[entry];local name
                if record and state.ready then
                    local config=assert(state[record.side],'BlitzFramesTwo Beta: current command configuration is required')
                    work.install=true
                    if not Current(work)then return end
                    if state.invalid[entry]or not SameEntry(old,record,entry,config)then
                        state.invalid[entry]=true
                        local snapshot=Install(work,config)
                        if not snapshot or not Current(work)then return end
                        state.installed[entry]=snapshot;state.invalid[entry]=nil
                    else
                        local current,shown=Call(work,work.root,'IsShown');if not current then return end
                        if not shown then
                            state.invalid[entry]=true
                            if not Call(work,work.root,'Show')then return end
                            private.RefreshTargetsCommandHover(entry)
                            if not Current(work)then return end
                            state.invalid[entry]=nil
                        end
                    end
                    name=state.installed[entry].fullName
                elseif old or state.invalid[entry]then
                    state.invalid[entry]=true
                    if not Clear(work)then return end
                    state.installed[entry]=nil;state.invalid[entry]=nil
                end
                if not Current(work)then return end
                if entry.role=='enemy'then state.wantedNames[entry.roleOrdinal]=name end
                dirtyEntries[entry]=nil
            end)() end

        end
    end
    for _,item in ipairs(pools)do
        local state,token=item[1],item[2]
        if dirtyPools[state]==token then
            local intent,domain,epoch=state.intent,Context()
            local result = PaintPool(state, token)
            if result and dirtyPools[state]==token then dirtyPools[state]=nil end

        end
    end

end
Flush=function()
    if flushing or not Pending()or InCombatLockdown()then return end
    flushing=true
    local ok,err=pcall(FlushBody)
    flushing=false
    if not ok then geterrorhandler()(err) end

end
frame:RegisterEvent('PLAYER_REGEN_ENABLED')
frame:SetScript('OnEvent',function()Request()end)
function private.FlushTargetsStartupCommands()
    if InCombatLockdown()then return end
    scheduled=nil
    frame.SetScript(frame, 'OnUpdate', nil)

    Flush()
end
local previousBindings=core.channelCommitHooks['core.bindings']
core.channelCommitHooks['core.bindings']=function(value)
    if previousBindings then previousBindings(value)end
    RefreshConfiguration()

end
local previousSettings=core.OnSettingsChanged
core.OnSettingsChanged=function(generation,sections)
    if previousSettings then previousSettings(generation, sections)end
    local view=Bars:View();
    if not sections or sections['targets.common']or view and sections['targets.'..view.venue]then RefreshConfiguration()end

end
local previousSession=core.OnEnvironmentSessionCommitted
local currentDomain,currentEpoch=Context()
core.OnEnvironmentSessionCommitted=function(session)
    if core.environmentSession~=session then return end
    local changed=currentDomain~=session.domainID or currentEpoch~=session.sessionEpoch
    currentDomain,currentEpoch=session.domainID,session.sessionEpoch

    local function Attempt(fn,...)
        fn(...)

    end
    if changed then
        for _,state in pairs(states)do
            if core.environmentSession~=session then break end
            state.intent={};state.ready=false;QueuePool(state)
            local entries={}
            for entry in pairs(state.installed)do entries[entry]=true end
            for entry in pairs(state.invalid)do entries[entry]=true end
            for entry in pairs(entries)do
                if core.environmentSession~=session then break end
                Attempt(QueueEntry,entry,state)
            end
        end
    end
    if core.environmentSession==session and previousSession then Attempt(previousSession,session)end
    if core.environmentSession==session then Attempt(RefreshConfiguration);Attempt(Request)end

end