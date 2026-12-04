local _, private = ...
local UI, Locale = private.facade.UI, private.facade.Locale

-- One passive world surface and native clock, allocated for genuine input.
-- A canonical finite world-layout handoff also works during combat; the
-- settings GUI's combat-gated deferred queue is deliberately not involved.
do
    local cache,intent
    local Cleanup
    local function Own(own)
        return own~=nil and intent==own and own.active and cache~=nil and cache.phase=="built"
    end
    local function StopClock(owner,own)
        if owner.clockOwner~=own then return end
        owner.clockOwner=nil
        owner.group:Stop()
    end
    local function Guard(own,fn)
        local a, b = fn()

        return a,b
    end
    Cleanup=function(own)
        if not own then return end
        own.active=false

        local function Attempt(fn)
            fn()

        end
        local cancel=own.cancel;own.cancel=nil
        if cancel then Attempt(cancel)end
        local owner=cache
        if owner and owner.entryOwner==own then
            Attempt(function()owner.entry:Depart()end)
            if owner.entryOwner==own then owner.entryOwner=nil end
            Attempt(function()StopClock(owner,own)end)
        end
        -- Logical retirement can fail after clearing entryOwner. Keep native
        -- frame custody separately until its required hide has been attempted.
        if owner and owner.frameOwner==own and(owner.entryOwner==nil or owner.entryOwner==own)then
            owner.frameOwner=nil
            Attempt(function()owner.frame:Hide()end)
        end

    end
    local function Build()
        local owner={phase="building"};cache=owner
        do (function()
            local frame=CreateFrame("Frame",nil,UIParent);owner.frame=frame
            frame:Hide();frame:SetAlpha(0)
            frame:SetSize(1500,100);frame:SetPoint("CENTER",UIParent,"CENTER",0,160)
            frame:SetFrameStrata("TOOLTIP");frame:EnableMouse(false)
            owner.entry=private.NewMenuEntry(frame,nil,function()end,false,{
                cold=function(Current,_,Write)Write(Current,frame,"SetAlpha",0)end,
                ready=function(Current,_,Write)
                    local own=owner.entryOwner
                    if not Own(own)then return end
                    local function Live()return Own(own)and Current()end
                    Guard(own,function()
                        if not Write(Live,owner.group,"Stop")then return end
                        local function Finished()
                            Guard(own,function()
                                if not Live()or owner.clockOwner~=own then return end
                                owner.clockOwner=nil
                                Cleanup(own)
                            end)
                        end
                        if not Write(Live,owner.group,"SetScript","OnFinished",Finished)then return end
                        if not Write(Live,owner.group,"SetScript","OnStop",Finished)then return end
                        if own.enabled then
                            if not Write(Live,owner.label,"SetTextColor",1,.82,.40,1)then return end
                        elseif not Write(Live,owner.label,"SetTextColor",.78,.80,.82,1)then return end
                        if not Write(Live,frame,"SetAlpha",1)then return end
                        owner.clockOwner=own
                        Write(Live,owner.group,"Play")
                    end)
                end,
                depart=function(Current,_,_,Write)
                    local own=owner.entryOwner
                    Guard(own,function()
                        if not Current()or owner.entryOwner~=own then return end
                        owner.entryOwner=nil
                        if own then own.active=false end

                        local function Attempt(fn)
                            fn()

                        end
                        Attempt(function()Write(Current,frame,"SetAlpha",0)end)
                        if own then Attempt(function()StopClock(owner,own)end)end

                    end)
                end,
                failed=function(Current,cause)
                    local own=owner.entryOwner
                    if Current()and own and intent==own then
                        owner.phase="failed";owner.failure={cause=cause}
                    end
                end,
            })
            local label=private.NewMenuCopy(frame,"",{kind="menu",size=55,flags="OUTLINE",fit="none",public=true},true)
            owner.label=label
            label:SetPoint("CENTER");label:SetJustifyH("CENTER");label:SetWordWrap(false)
            label:SetShadowColor(0,0,0,1);label:SetShadowOffset(1,-1)
            local group=frame:CreateAnimationGroup();owner.group=group
            group:SetLooping("NONE")
            local fade=group:CreateAnimation("Alpha")
            fade:SetFromAlpha(1);fade:SetToAlpha(0)
            fade:SetStartDelay(.65);fade:SetDuration(.35);fade:SetSmoothing("OUT")
            owner.schedule=private.NewUILayoutScheduler(UIParent)
            UI:OnDeactivate(UIParent,function()
                local own=intent
                if own and(owner.frameOwner==own or Own(own))then
                    Guard(own,function()Cleanup(own)end)
                end
            end)
            owner.phase="built"
        end)() end

        return owner
    end
    local function Schedule(own)
        if not Own(own)then return end
        Guard(own,function()
            local cancel,status=cache.schedule(function()
                own.cancel=nil
                if not Own(own)then return end
                Guard(own,function()
                    local text=Locale:Resolve(own.enabled and "Dispellable Auras: On"or "Dispellable Auras: Off")
                    if not Own(own)then return end
                    local owner=cache;owner.entryOwner,owner.frameOwner=own,own
                    owner.entry:Show(true,function(Current)
                        if Own(own)and Current()then owner.label:SetText(text)end
                    end)
                end)
            end)
            if Own(own)then
                assert(not issecretvalue(status)and(status=="pending"or status=="deferred"or status=="cancelled"),
                    "BlitzFramesTwo Beta: canonical world handoff receipt required")
                if status=="cancelled"then own.active=false;cancel()else own.cancel=cancel end
            else cancel()end
        end)
    end
    function private.ShowDispellableToggleNotice(enabled)
        assert(not issecretvalue(enabled)and type(enabled)=="boolean",
            "BlitzFramesTwo Beta: public dispellable notice state required")
        if cache and cache.phase=="failed"then error(cache.failure.cause,0)end
        local previous=intent
        local own={active=true,enabled=enabled};intent=own
        if cache and cache.phase=="building"then return end
        if not cache then
            Build()
            -- Shared construction can admit a newer genuine press. No caller
            -- receives a partial cached view; only its latest intent is served.
            Schedule(intent)
        else
            Guard(own,function()
                Cleanup(previous)
                if Own(own)then Schedule(own)end
            end)
        end
    end
end

local controls={}
local function RefreshLabels()
    local cohort={}
    for control in pairs(controls)do cohort[#cohort+1]=control end
    for _,control in ipairs(cohort)do
        if controls[control]and private.IsUIPageActive(control)then private.RefreshUIOptionControl(control)end
    end
end
function private.InvalidateNativeBindingLabels()
    if next(controls)~=nil then UI:Defer("nativePingLabels",RefreshLabels)end
end

-- One coalesced publication owner for native/account key labels and dependent
-- controls. Retired controls leave the active cohort; no hidden UI job is born.
function UI:TrackNativeBindingControl(control)
    assert(self==UI and not issecretvalue(control)and(type(control)=="table"or type(control)=="userdata")
        and type(control._refreshOptionValue)=="function","BlitzFramesTwo Beta: binding label control required")
    local tracked=control._nativeBindingLabelsTracked
    assert(not issecretvalue(tracked)and(tracked==nil or tracked==true),"BlitzFramesTwo Beta: binding label registration owned")
    if tracked then return end
    control._nativeBindingLabelsTracked=true
    local generation={}
    do (function()
        UI:OnDeactivate(control,function(self)
            generation={};controls[self]=nil
        end,function(self,Current)
            local own={};generation=own
            if Current()and generation==own then controls[self]=true end
        end)
        local own=generation
        local active=private.IsUIPageActive(control)
        if generation==own and active then controls[control]=true end
    end)() end

end

-- All native binding editors share one synchronous mutation resource. Capture
-- cancellation revokes input, not an already-owed restoration journal.
local nativeMutation
local function BindingPublic(value,kind,message)
    assert(not issecretvalue(value)and type(value)==kind,message)
    return value
end
local function BindingContext(context)
    assert(not issecretvalue(context)and(context==nil or(type(context)=="number"and context>=0 and context%1==0)),
        "BlitzFramesTwo Beta: public nullable binding context required")
    return context
end
local function BindingSet(value)
    assert(not issecretvalue(value)and(value==1 or value==2),"BlitzFramesTwo Beta: active account/character binding set required")
    return value
end
local function BindingKeys(...)
    local keys={};local absent=false
    for i=1,select('#',...)do
        local key=select(i,...)
        assert(not issecretvalue(key),"BlitzFramesTwo Beta: public binding key required")
        if key==nil then absent=true else
            assert(not absent and type(key)=="string"and key~="","BlitzFramesTwo Beta: ordered native binding keys required")
            for _,previous in ipairs(keys)do assert(previous~=key,"BlitzFramesTwo Beta: duplicate native binding key")end
            keys[#keys+1]=key
        end
    end
    return keys
end
local function SameKeys(a,b)
    if #a~=#b then return false end
    for i,key in ipairs(a)do if b[i]~=key then return false end end
    return true
end
local function CopyBindingRows(rows)
    local copy={}
    for i,row in ipairs(rows)do
        local keys={};for k,key in ipairs(row.keys)do keys[k]=key end
        copy[i]={action=row.action,keys=keys}
    end
    return copy
end
local function BindingKeyOwner(rows,key)
    for _,row in ipairs(rows)do for _,bound in ipairs(row.keys)do if key==bound then return row.action end end end
    return "" -- Native GetBindingAction's documented unbound state.
end
local function ProjectBinding(rows,key,action)
    local after=CopyBindingRows(rows)
    for _,row in ipairs(after)do
        for i=#row.keys,1,-1 do if row.keys[i]==key then table.remove(row.keys,i)end end
        if row.action==action then row.keys[#row.keys+1]=key end
    end
    return after
end
local function NativeSlot(action,slot)
    BindingPublic(action,"string","BlitzFramesTwo Beta: native action required")
    assert(action~=""and(slot==1 or slot==2),"BlitzFramesTwo Beta: native binding slot required")
    local session,confirmation
    local adapter={}
    local function Current(own)
        if session~=own then return false end
        local value=own.current()
        if session~=own then return false end
        return BindingPublic(value,"boolean","BlitzFramesTwo Beta: native capture authority required")
    end
    local function KeysAfter(guard,...)
        if not guard()then return nil end
        return BindingKeys(...)
    end
    local function Begin(current)
        assert(type(current)=="function","BlitzFramesTwo Beta: native capture owner required")
        local own={current=current}
        session,confirmation=own,nil
        local function Keep()
            if Current(own)then return true end
            if session==own then session=nil end
            return false
        end
        if not Keep()then return end
        local set=GetCurrentBindingSet()
        if not Keep()then return end
        set=BindingSet(set)
        local context=C_KeyBindings.GetBindingContextForAction(action)
        if not Keep()then return end
        context=BindingContext(context)
        local keys=KeysAfter(Keep,GetBindingKey(action,nil,context))
        if not keys then return end
        own.bindingSet,own.context,own.keys=set,context,keys
    end
    adapter.read=function()
        local context=C_KeyBindings.GetBindingContextForAction(action)
        local key=select(slot,GetBindingKey(action,nil,context))
        return key
    end
    adapter.begin=Begin
    adapter.cancel=function()session,confirmation=nil,nil end
    adapter.write=function(key,current)
        assert(type(current)=="function","BlitzFramesTwo Beta: native write owner required")
        assert(not issecretvalue(key)and(key==nil or(type(key)=="string"and key~="")),"BlitzFramesTwo Beta: public candidate key required")
        local own=session
        if not own or not Current(own)then return end
        local function Keep()
            if not Current(own)then return false end
            local value=current()
            if session~=own then return false end
            return BindingPublic(value,"boolean","BlitzFramesTwo Beta: native write authority required")
        end
        local function RejectChanged()
            Begin(current)
            return false,Locale:Resolve("Bindings changed. Press the key again.")
        end
        if nativeMutation then return false,Locale:Resolve("Bindings changed. Press the key again.")end
        local preparation=(function()
            if not Keep()then return end
            local combat=InCombatLockdown()
            if not Keep()then return end
            BindingPublic(combat,"boolean","BlitzFramesTwo Beta: combat state required")
            if combat then return {refusal=Locale:Resolve("Cannot change bindings in combat")}end
            local set=GetCurrentBindingSet()
            if not Keep()then return end
            set=BindingSet(set)
            local context=C_KeyBindings.GetBindingContextForAction(action)
            if not Keep()then return end
            context=BindingContext(context)
            local keys=KeysAfter(Keep,GetBindingKey(action,nil,context))
            if not keys then return end
            if set~=own.bindingSet or context~=own.context or not SameKeys(keys,own.keys)then return {changed=true}end
            local rows={{action=action,keys=keys}}
            local previous=""
            if key then
                previous=GetBindingAction(key,false,context)
                if not Keep()then return end
                BindingPublic(previous,"string","BlitzFramesTwo Beta: public conflicting action required")
            end
            if previous~=""and previous~=action then
                local conflict=KeysAfter(Keep,GetBindingKey(previous,nil,context))
                if not conflict then return end
                rows[2]={action=previous,keys=conflict}
                assert(BindingKeyOwner(rows,key)==previous,"BlitzFramesTwo Beta: conflicting key journal differs")
                if not confirmation or confirmation.key~=key or confirmation.action~=previous or not SameKeys(confirmation.keys,conflict)then
                    confirmation={key=key,action=previous,keys=conflict}
                    local name=GetBindingName(previous)
                    if not Keep()then return end
                    BindingPublic(name,"string","BlitzFramesTwo Beta: public binding name required")
                    return {refusal=string.format(Locale:Resolve("Press again to replace: %s"),name)}
                end
            else confirmation=nil end
            local desired={}
            for i=1,math.max(slot,#keys)do
                local value=keys[i]
                if i==slot then value=key elseif value==key then value=nil end
                if value then desired[#desired+1]=value end
            end
            return {rows=rows,desired=desired,context=context,bindingSet=set}
        end)()
        if not preparation then return end
        if preparation.refusal then return false,preparation.refusal end
        if preparation.changed then return RejectChanged()end
        if SameKeys(preparation.desired,preparation.rows[1].keys)then return true end
        local j={status="mutating",bindingSet=preparation.bindingSet,context=preparation.context,
            before=CopyBindingRows(preparation.rows),expected=CopyBindingRows(preparation.rows),keys={},
            restoration={memory="not-required",save="not-attempted"}}
        local known={}
        for _,row in ipairs(j.before)do
            for _,bound in ipairs(row.keys)do
                if not known[bound]then known[bound]=true;j.keys[#j.keys+1]=bound end
            end
        end
        if key and not known[key]then j.keys[#j.keys+1]=key end
        nativeMutation,adapter.journal,private.nativeBindingJournal=j,j,j
        local restoring=false
        local function Affinity()
            assert(nativeMutation==j,"BlitzFramesTwo Beta: native mutation ownership lost")
            if not restoring and not Keep()then return false end
            local set=GetCurrentBindingSet()
            assert(nativeMutation==j,"BlitzFramesTwo Beta: native mutation ownership lost")
            if not restoring and not Keep()then return false end
            assert(BindingSet(set)==j.bindingSet,"BlitzFramesTwo Beta: binding set changed during edit")
            local context=C_KeyBindings.GetBindingContextForAction(action)
            assert(nativeMutation==j,"BlitzFramesTwo Beta: native mutation ownership lost")
            if not restoring and not Keep()then return false end
            assert(BindingContext(context)==j.context,"BlitzFramesTwo Beta: binding context changed during edit")
            local combat=InCombatLockdown()
            assert(nativeMutation==j,"BlitzFramesTwo Beta: native mutation ownership lost")
            if not restoring and not Keep()then return false end
            assert(not BindingPublic(combat,"boolean","BlitzFramesTwo Beta: combat state required"),"BlitzFramesTwo Beta: combat interrupted binding edit")
            return true
        end
        local function Matches(rows)
            if not Affinity()then return nil end
            for _,row in ipairs(rows)do
                local keys=KeysAfter(Affinity,GetBindingKey(row.action,nil,j.context))
                if not keys then return nil end
                if not SameKeys(keys,row.keys)then return false end
            end
            for _,bound in ipairs(j.keys)do
                local owner=GetBindingAction(bound,false,j.context)
                if not Affinity()then return nil end
                BindingPublic(owner,"string","BlitzFramesTwo Beta: public key owner required")
                if owner~=BindingKeyOwner(rows,bound)then return false end
            end
            return true
        end
        local function Check(rows,message)
            local matches=Matches(rows)
            if matches==nil then return false end
            assert(matches,message)
            return true
        end
        local function Write(bound,command,rejection)
            if not Check(j.expected,"BlitzFramesTwo Beta: affected bindings changed outside edit")then return false,"cancelled"end
            local after=ProjectBinding(j.expected,bound,command)
            j.pending={before=j.expected,after=after}
            j.mutationAttempted=true
            local accepted=SetBinding(bound,command,j.context)
            if not Affinity()then return false,"cancelled"end
            BindingPublic(accepted,"boolean","BlitzFramesTwo Beta: SetBinding result required")
            if not accepted then
                if rejection then return false,"invalid_key"end
                error("BlitzFramesTwo Beta: native binding mutation refused",0)
            end
            if not Check(after,"BlitzFramesTwo Beta: native binding mutation result differs")then return false,"cancelled"end
            j.expected,j.pending=after,nil
            return true
        end
        local outcome=(function()
            if not Check(j.expected,"BlitzFramesTwo Beta: native binding baseline changed")then return "cancelled"end
            for _,bound in ipairs(j.before[1].keys)do
                local accepted,why=Write(bound,nil,false)
                if not accepted then return why end
            end
            for _,bound in ipairs(preparation.desired)do
                local accepted,why=Write(bound,action,bound==key)
                if not accepted then return why end
            end
            j.status="saving"
            if not Affinity()then return "cancelled"end
            j.saveAttempted=true
            SaveBindings(j.bindingSet)
            if not Affinity()then return "cancelled"end
            if not Check(j.expected,"BlitzFramesTwo Beta: native save changed affected bindings")then return "cancelled"end
            private.InvalidateNativePingBindings()
            if not Affinity()then return "cancelled"end
            if not Check(j.expected,"BlitzFramesTwo Beta: native publication changed affected bindings")then return "cancelled"end
            j.status="committed"
            return "committed"
        end)()
        if outcome=="committed"then nativeMutation=nil;return true end
        -- Refusal and cancelled authority are normal outcomes, not exceptions.
        -- Settle their journal directly; an actual error aborts immediately.
        assert(outcome=="cancelled"or outcome=="invalid_key","BlitzFramesTwo Beta: native binding outcome required")
        j.status,restoring="restoring",true
        j.restoration.memory="incomplete"
        if j.mutationAttempted or j.saveAttempted then
            if j.pending then
                if Matches(j.pending.after)then j.expected=j.pending.after
                elseif Matches(j.pending.before)then j.expected=j.pending.before
                else error("BlitzFramesTwo Beta: affected bindings changed outside edit",0)end
                j.pending=nil
            end
            assert(Matches(j.expected),"BlitzFramesTwo Beta: affected bindings changed outside edit")
            if not Matches(j.before)then
                for _,bound in ipairs(j.keys)do
                    if BindingKeyOwner(j.expected,bound)~=""then Write(bound,nil,false)end
                end
                for _,row in ipairs(j.before)do for _,bound in ipairs(row.keys)do Write(bound,row.action,false)end end
            end
            assert(Matches(j.before),"BlitzFramesTwo Beta: native restoration differs")
            j.restoration.memory="complete"
            if j.saveAttempted then
                j.restoration.save,j.restoration.memory="attempted","unverified"
                Affinity();SaveBindings(j.bindingSet);Affinity()
                assert(Matches(j.before),"BlitzFramesTwo Beta: native restoration save differs")
                j.restoration.save,j.restoration.memory="returned","complete"
            end
            j.restoration.memory="unverified"
            private.InvalidateNativePingBindings();Affinity()
            assert(Matches(j.before),"BlitzFramesTwo Beta: restoration publication changed affected bindings")
        end
        j.restoration.memory="complete"
        j.status="restored"
        nativeMutation=nil
        if outcome=="invalid_key"and Current(own)then return false,Locale:Resolve("This key cannot be bound")end
    end
    return adapter
end

-- A row for one of our own native actions (the cycle keys, Bindings.xml): its
-- Key 1, edited in Blizzard's Key Bindings like the pings' (author, 2026-09-30).
function UI:NativeBinding(page, labelText, action, caption)
    local button = UI:Binding(page, labelText, action, caption, NativeSlot(action, 1))
    return button
end

function UI:NativePingBindings(page)
    UI:At(page, 1250, -42, 470)
    UI:Header(page, "Native Mouseover Ping Controls")
    UI:At(page, 1250, -90, 470)
    local note = UI:Note(page, "Native mouseover macros share the same keybinds as your in-game ping keybinds and become active when hovering an enemy or friendly bar frame.")
    note:SetHeight(36) note:SetWordWrap(true)   -- two lines on its plate
    note:SetTextColor(0.30, 0.64, 1.00)
    private.MenuScene:SetPolicy(private.MenuScene:Of(note),note,
        {kind="menu",size=private.KEYBIND_NOTE_SIZE,flags="",fit="wrap",public=true,width=function()return note:GetWidth()end})
    local plate = UI:NoteBackdrop(note)
    for index, action in ipairs(private.nativePingActions) do
        local y = -195 - (index - 1) * 128
        UI:At(page, 1250, y, 470)
        -- Each ping's name: a 24 heading in the explanations' blue.
        -- The game's own name for the binding, already in the client's language: not passed through translation,
        -- and in the game's font (UI/Fonts.lua).
        local title = UI:Note(page, "")
        private.MenuScene:SetPolicy(private.MenuScene:Of(title),title,
            {kind="game",size=24,flags="",fit="none",public=false})
        title:SetText(GetBindingName(action))
        title:SetTextColor(0.30, 0.64, 1.00)
        for slot = 1, 2 do
            UI:At(page, 1250 + (slot - 1) * 235, y - 36, 210)
            local button = UI:Binding(page, slot == 1 and "Key 1" or "Key 2",
                action .. slot, "", NativeSlot(action, slot))
            button._nativePingIndex, button._nativePingSlot = index, slot
            -- The explanation's plate ends where Key 2 does.
            if index == 1 and slot == 2 then plate:FitWidth(235 + button:GetWidth()) end
            button._bindingHint:SetWidth(210)
            button._bindingHint:SetHeight(34)
            button._bindingHint:SetWordWrap(true)
        end
    end
end