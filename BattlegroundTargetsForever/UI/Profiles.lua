local _, private = ...
local UI, Settings, Locale = private.facade.UI, private.facade.Settings, private.facade.Locale
local Scene=assert(private.MenuScene,"BlitzFramesTwo Beta: Profiles scene required")
local pageFrame
local function PublicString(value)
    assert(not issecretvalue(value)and type(value)=="string","BlitzFramesTwo Beta: public profile text required")
    return value
end
local function Bind(parent,frame)
    Scene:Bind(Scene:Of(parent),frame)
    frame._uiInputGate=parent._uiInputGate
    return frame
end
local function Text(parent,text,x,y,size,kind)
    local label=private.NewMenuCopy(parent,text,{kind=kind,size=size,flags="",fit="none",public=true},true)
    label:SetTextColor(1,1,1,1);label:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y)
    return label
end
local function NewOwner(page)
    local route=assert(page._uiRouteOwner,"BlitzFramesTwo Beta: Profiles route owner required")
    local owner={page=page,route=route,revision={},action={},resources={}}
    function owner:Raw(life)
        return life~=nil and self.life==life and life.active and route.activation==life.activation and route.current==life.request
    end
    function owner:Fail(life,cause)
        if self:Raw(life)then route.Fail(route, cause)end
    end
    function owner:FailRetired(life,cause)
        if life and self.life==nil and route.activation==life.activation and route.current==life.request then
            route.Fail(route, cause)
        end
    end
    function owner:Visible(life,input)
        if not self:Raw(life)then return false end
        local live=life.current()
        if not live or not self:Raw(life)then return false end
        if input then
            local enabled=route:InputCurrent()
            if not enabled or not self:Raw(life)then return false end
        end
        return self:Raw(life)
    end
    function owner:Op(frame,passive)
        local life=self.life
        local session=frame~=page and frame._profilesSession or nil
        local op={life=life,frame=frame,session=session,revision=self.revision}
        if not passive then
            if frame==page then self.action=op elseif session then session.action=op end
        end
        function op:Raw()
            return owner:Raw(life)and(passive or owner.revision==self.revision)
                and(self.dialog==nil or self.dialog._profilesIntent==self.dialogIntent)
                and(self.draftBox==nil or self.draftBox._profilesDraft==self.draft)
                and(self.draft==nil or self.draftBox~=nil or session~=nil and session.draft==self.draft)
                and(frame==page and(passive or owner.action==self)or frame~=page and session~=nil
                    and frame._profilesSession==session and session.active and(passive or session.action==self))
        end
        function op:Current(input)
            if not self:Raw()then return false end
            local live=life.current()
            if not live or not self:Raw()then return false end
            if input then
                if owner.constructing and owner.constructing~=self then return false end
                if session and not session.ready then return false end
                local enabled=route:InputCurrent()
                if not enabled or not self:Raw()then return false end
            end
            return self:Raw()
        end
        return op
    end
    function owner:Run(op,fn)
        local a, b = fn()
        local partialConstruction=self.constructing==op
        if partialConstruction then self.constructing=nil end

        return a,b
    end
    function owner:Write(op,object,method,...)
        if not op:Current(false)then return false end
        object[method](object, ...)

        return op:Current(false)
    end
    function owner:Read(op,object,method,...)
        if not op:Current(false)then return false end
        local a,b=object[method](object,...)
        if not op:Current(false)then return false end
        return true,a,b
    end
    function owner:Result(op,label,accepted,reason)
        if not op:Current(true)then return false end
        assert(not issecretvalue(accepted)and type(accepted)=="boolean","BlitzFramesTwo Beta: profile acceptance boolean required")
        local text=""
        if accepted then assert(not issecretvalue(reason)and reason==nil,"BlitzFramesTwo Beta: accepted profile operation cannot carry a rejection")
        else text=Locale:Resolve(PublicString(reason))end
        if not op:Current(true)then return false end
        return self:Write(op,label,"SetText",text)and accepted
    end
    function owner:CanOperate(op,label)
        if not op:Current(true)then return false end
        local combat=InCombatLockdown()
        if not op:Current(true)then return false end
        assert(not issecretvalue(combat)and type(combat)=="boolean","BlitzFramesTwo Beta: public combat state required")
        local text=""
        if combat then text=Locale:Resolve("Profile operations are unavailable in combat.")end
        if not op:Current(true)then return false end
        return self:Write(op,label,"SetText",text)and not combat and op:Current(true)
    end
    UI:OnDeactivate(page,function()
        local life=owner.life;if life then life.active=false end
        owner.life,owner.action=nil,{}
        -- Revoke first. Each dialog owns guarded focus/drag/native cleanup.

        for _,resource in ipairs(owner.resources)do
            if owner.life~=nil then break end
            do (function()
                if resource.close then resource.close()else resource.frame:Hide()end
            end)() end

        end

    end,function(_,current)
        owner.life={active=true,current=current,activation=route.activation,request=route.current}
        owner.action,owner.revision={},{}
    end)
    return owner
end
local function Button(parent,text,x,y,callback,width,height)
    local owner=assert(parent._profilesOwner)
    local button=Bind(parent,CreateFrame("Button",nil,parent,"BackdropTemplate"))
    button:SetSize(width,height);button:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y)
    private.StyleUIChromeButton(button,private.NewUIChromeLabel(button,text,13,function()return button:GetWidth()-8 end,true))
    button:SetScript("OnClick",function()
        local op=owner:Op(parent)
        return owner:Run(op,function()
            if not op:Current(true)then return end
            UI:PlaySound("ButtonClick")
            if op:Current(true)then callback(op)end
        end)
    end)
    return button
end
-- Native edit input is disabled while its scene has no required font/layout.
-- Native text remains native; the scene owns only its explicit font policy.
local function NativeInput(owner,box)
    local life,retirement
    local function Enable(Current)
        if not Current()then return end
        box:EnableMouse(true)
        if Current()then box:EnableKeyboard(true)end
    end
    box:EnableMouse(false);box:EnableKeyboard(false)
    UI:OnDeactivate(box,function()
        life=nil
        local retired={};retirement=retired

        local function Clean(fn)
            if life~=nil or retirement~=retired then return end
            fn()

        end
        Clean(function()box:ClearFocus()end)
        Clean(function()box:EnableMouse(false)end)
        Clean(function()box:EnableKeyboard(false)end)

    end,function(_,current)
        retirement={}

        life={current=current,root=owner.life}
    end)
    Scene:AddMetrics(Scene:Of(box),function(_,MetricsCurrent)
        local own=life
        if not own then return end
        local function Current()
            return life==own and owner:Raw(own.root)and own.current()and MetricsCurrent()and life==own
        end
        do (function()if Current()then Enable(Current)end end)() end

    end)
end
local function Input(parent,x,y)
    local box=Bind(parent,CreateFrame("EditBox",nil,parent))
    box:SetSize(390,34);box:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y)
    box:SetAutoFocus(false);box:SetMaxLetters(48)
    Scene:RegisterFont(Scene:Of(box),box,{kind="game",size=13,flags="",fit="none",public=false},true)
    box:SetTextInsets(12,12,0,0)
    local visual=private.NewUIFeedbackVisual(box,390,34)
    local art=visual:CreateTexture(nil,"BACKGROUND");private.SetMinimalTexture(art,"Test");art:SetAllPoints(visual)
    private.BindUIFeedbackColour(box,art,"GetVertexColor","SetVertexColor")
    private.AttachUITextFeedback(box,visual,function()return parent._profilesOwner:Op(parent,true):Current(true)end)
    box._profilesDraft={}
    box:SetScript("OnTextChanged",function()box._profilesDraft={}end)
    box:SetScript("OnEscapePressed",function(self)self:ClearFocus()end)
    NativeInput(parent._profilesOwner,box)
    return box
end
local function Dialog(page,name,width,height)
    local owner=page._profilesOwner
    local frame=CreateFrame("Frame",name,UIParent,"BackdropTemplate")
    local resource={frame=frame};owner.resources[#owner.resources+1]=resource
    frame._profilesCleaning=0
    frame._uiMinimalActions,frame._uiOwner,frame._profilesOwner=true,page,owner
    frame:SetSize(width,height);frame:SetPoint("CENTER");frame:SetFrameStrata("FULLSCREEN_DIALOG");frame:SetFrameLevel(200)
    frame:SetClampedToScreen(true)
    frame:SetBackdrop({bgFile="Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga",
        edgeFile="Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\TooltipBorder.tga",edgeSize=14,
        insets={left=4,right=4,top=4,bottom=4}})
    frame:SetBackdropColor(0.05,0.05,0.05,0.95);frame:SetBackdropBorderColor(0.25,0.25,0.25,0.80)
    frame:EnableMouse(true);frame:SetMovable(true);frame:RegisterForDrag("LeftButton")
    frame:Hide();UISpecialFrames[#UISpecialFrames+1]=name
    frame._uiInputGate=function()
        local session=frame._profilesSession
        if not session or not session.active or not session.ready then return false end
        return owner:Visible(session.life,true)and frame._profilesSession==session and session.active and session.ready
    end
    local function Cleanup()
        frame._profilesCleaning=frame._profilesCleaning+1
        local session=frame._profilesSession
        local life=owner.life
        if session then life=session.life;session.active,session.ready=false,false end
        frame._profilesSession=nil
        local closing={};frame._profilesClosing=closing
        local function Current()return frame._profilesSession==nil and frame._profilesClosing==closing end

        local function Clean(fn)
            if not Current()then return end
            fn()

        end
        Clean(function()if frame.editBox then frame.editBox:ClearFocus()end end)
        Clean(function()frame:StopMovingOrSizing()end)
        Clean(function()if frame._menuEntry then frame._menuEntry:Hide()else frame:Hide()end end)
        frame._profilesCleaning=frame._profilesCleaning-1

        return Current()
    end
    local function Close()
        frame._profilesIntent={}
        return Cleanup()
    end
    frame._profilesClose,frame._profilesClean=Close,Cleanup
    resource.close=Close
    frame._menuEntry=private.NewMenuEntry(frame,Scene:Of(page),function()end,false,{
        cold=function(current)if current()then frame:SetAlpha(0)end end,
        ready=function(current)
            local session=frame._profilesSession
            if not session or not session.active or not current()then return end
            local op=owner:Op(frame,true)
            owner:Run(op,function()
                if not op:Current(false)or not current()then return end
                if frame.editBox then
                    if not owner:Write(op,frame.editBox,"SetText",session.initialText)or not current()then return end
                end
                session.ready=true
                if not owner:Write(op,frame,"SetAlpha",1)or not current()then return end
                if frame.editBox then
                    if not owner:Write(op,frame.editBox,"SetFocus")or not current()then return end
                    if session.mode=="export"then owner:Write(op,frame.editBox,"HighlightText")end
                end
            end)
        end,
        depart=function(current)if current()then frame:SetAlpha(0)end end,
        failed=function(current,cause)
            local session=frame._profilesSession
            if session and current()then owner:Fail(session.life,cause)end
        end,
    })
    UI:OnDeactivate(frame,function()if frame._profilesCleaning==0 then Close()end end)
    frame:SetScript("OnDragStart",function()
        local op=owner:Op(frame)
        owner:Run(op,function()if op:Current(true)then owner:Write(op,frame,"StartMoving")end end)
    end)
    frame:SetScript("OnDragStop",function()
        local op=owner:Op(frame)
        owner:Run(op,function()if op:Current(false)then owner:Write(op,frame,"StopMovingOrSizing")end end)
    end)
    frame.title=Text(frame,"",0,0,16,"mixed");frame.title:ClearAllPoints();frame.title:SetPoint("TOP",0,-14)
    frame.errorText=Text(frame,"",16,-height+48,11,"menu");frame.errorText:SetWidth(width-32);frame.errorText:SetTextColor(1,0.3,0.3,1)
    return frame
end
local function AdmitDialog(op,dialog)
    local intent={}
    dialog._profilesIntent=intent
    op.dialog,op.dialogIntent=dialog,intent
end
local function ShowDialog(op,dialog,session,paint)
    local owner=dialog._profilesOwner
    if not op:Current(true)then return end
    dialog._profilesClean()
    if not op:Current(true)then return end
    session.active,session.ready,session.life,session.draft=true,false,op.life,{}
    dialog._profilesSession=session
    local function Current()return op:Current(true)and dialog._profilesSession==session and session.active end
    if not Current()then return end
    paint(Current)
    if not Current()then return end
    owner:Write(op,dialog._menuEntry,"Show",true,function()end)
end
local function Confirm(page,operation,op)
    assert(operation=="delete"or operation=="reset","BlitzFramesTwo Beta: explicit confirmation operation required")
    local owner=page._profilesOwner
    local dialog=page.confirmation
    if dialog then AdmitDialog(op,dialog)end
    local read,target=owner:Read(op,Settings,"GetActiveProfile");if not read then return end
    PublicString(target)
    if not owner:CanOperate(op,page.message)then return end
    if not dialog then
        owner.constructing=op;dialog=Dialog(page,"BlitzBetaCoreProfileConfirmation",420,175)
        if not op:Current(true)then return end
        dialog:SetFrameLevel(250)
        dialog.body=Text(dialog,"",20,-50,12,"mixed");dialog.body:SetWidth(380);dialog.body:SetHeight(66);dialog.body:SetJustifyH("CENTER");dialog.body:SetWordWrap(true)
        dialog.accept=Button(dialog,"",274,-135,function(action)
            local session=action.session
            if not owner:CanOperate(action,dialog.errorText)then return end
            local accepted,reason
            if session.operation=="delete"then accepted,reason=Settings:DeleteProfile(session.target)
            elseif session.operation=="reset"then accepted,reason=Settings:ResetProfile(session.target)
            else error("BlitzFramesTwo Beta: invalid confirmation session",0)end
            if owner:Result(action,dialog.errorText,accepted,reason)and action:Current(true)then dialog._profilesClose()end
        end,130,26)
        dialog.cancel=Button(dialog,"Cancel",136,-135,function()dialog._profilesClose()end,130,26)
        if not op:Current(true)then return end
        page.confirmation=dialog;owner.constructing=nil;AdmitDialog(op,dialog)
    end
    local title,body,accept
    if operation=="delete"then title,accept="Delete Profile","Delete";body='Permanently delete the profile "%s"?\n\nEvery setting stored in it is lost. This cannot be undone.'
    else title,accept="Reset Profile","Reset";body='Reset every registered setting in "%s" to its default?\n\nAccount keys and uninstalled addon settings are retained. This cannot be undone.'end
    title,body,accept=Locale:Resolve(title),string.format(Locale:Resolve(body),target),Locale:Resolve(accept)
    if not op:Current(true)then return end
    ShowDialog(op,dialog,{target=target,operation=operation},function(Current)
        for _,item in ipairs({{dialog.errorText,""},{dialog.title,title},{dialog.body,body},{dialog.accept,accept}})do
            if not Current()then return end
            if not owner:Write(op,item[1],"SetText",item[2])then return end
        end
    end)
end
local function ProfileNames(names)
    assert(not issecretvalue(names)and type(names)=="table","BlitzFramesTwo Beta: public profile list required")
    for _,name in ipairs(names)do PublicString(name)end
    return names
end
local function Share(page,mode,op)
    assert(mode=="export"or mode=="import","BlitzFramesTwo Beta: explicit share mode required")
    local owner=page._profilesOwner
    local dialog=page.shareDialog
    if dialog then AdmitDialog(op,dialog)end
    local target,encoded,title
    if mode=="export"then
        local read;read,target=owner:Read(op,Settings,"GetActiveProfile");if not read then return end;PublicString(target)
        read,encoded=owner:Read(op,Settings,"ExportProfile",target);if not read then return end;PublicString(encoded)
        assert(encoded:sub(1,6)=="BF2F7:"and#encoded<=100000,"BlitzFramesTwo Beta: valid beta export required")
        title=string.format(Locale:Resolve("Export: %s"),target)
    else encoded="";title=Locale:Resolve("Import Profile")end
    if not op:Current(true)then return end
    if not dialog then
        owner.constructing=op;dialog=Dialog(page,"BlitzBetaCoreProfileDialog",540,320)
        if not op:Current(true)then return end
        local scroll=Bind(dialog,CreateFrame("ScrollFrame","BlitzBetaCoreProfileDialogScroll",dialog,"UIPanelScrollFrameTemplate"))
        scroll:SetPoint("TOPLEFT",16,-44);scroll:SetPoint("BOTTOMRIGHT",-32,60)
        local edit=Bind(dialog,CreateFrame("EditBox",nil,scroll));edit:SetMultiLine(true);edit:SetMaxLetters(100000)
        Scene:RegisterFont(Scene:Of(edit),edit,{kind="game",size=12,flags="",fit="none",public=false},true)
        edit:SetWidth(490);edit:SetAutoFocus(false);scroll:SetScrollChild(edit);scroll:EnableMouse(true)
        dialog.editBox=edit
        edit:SetScript("OnEscapePressed",function()dialog._profilesClose()end)
        scroll:HookScript("OnMouseDown",function(_,button)
            if button~="LeftButton"then return end
            local action=owner:Op(dialog)
            owner:Run(action,function()if action:Current(true)then owner:Write(action,edit,"SetFocus")end end)
        end)
        -- Existing native focus proxy runs before feedback admission.
        local visual=CreateFrame("Frame",nil,scroll)
        visual:SetSize(490,216)visual:SetPoint("CENTER",scroll,"CENTER")
        private.BindUIFeedbackVisual(edit,visual)
        private.AttachUITextFeedback(edit,visual,function()return owner:Op(dialog,true):Current(true)end,scroll)
        NativeInput(owner,edit)
        dialog.accept=Button(dialog,"Close",404,-282,function(action)
            local session=action.session
            if session.mode=="export"then dialog._profilesClose();return end
            assert(session.mode=="import","BlitzFramesTwo Beta: invalid import session")
            action.draft=session.draft
            local read,text=owner:Read(action,edit,"GetText");if not read then return end;PublicString(text)
            local names;read,names=owner:Read(action,Settings,"ListProfiles");if not read then return end
            local used={};for _,name in ipairs(ProfileNames(names))do used[name]=true end
            local name,suffix="Imported",2
            while used[name]do name="Imported ("..suffix..")";suffix=suffix+1 end
            if not owner:CanOperate(action,dialog.errorText)then return end
            local accepted,reason=Settings:ImportProfile(name,text,true)
            if owner:Result(action,dialog.errorText,accepted,reason)and action:Current(true)then dialog._profilesClose()end
        end,120,26)
        dialog.cancel=Button(dialog,"Cancel",276,-282,function()dialog._profilesClose()end,120,26)
        edit:SetScript("OnTextChanged",function()
            local session=dialog._profilesSession
            if not session or not session.active then return end
            if session.mode=="import"then session.draft={};return end
            if session.mode~="export"or session.restoring then return end
            local action=owner:Op(dialog,true)
            owner:Run(action,function()
                if not action:Current(false)then return end
                local read,text=owner:Read(action,edit,"GetText");if not read then return end
                PublicString(text)
                if text~=session.initialText then
                    session.restoring=true
                    do (function()
                        if owner:Write(action,edit,"SetText",session.initialText)then owner:Write(action,edit,"HighlightText")end
                    end)() end
                    session.restoring=false

                end
            end)
        end)
        if not op:Current(true)then return end
        page.shareDialog=dialog;owner.constructing=nil;AdmitDialog(op,dialog)
    end
    local caption=Locale:Resolve(mode=="export"and"Close"or"Import")
    if not op:Current(true)then return end
    ShowDialog(op,dialog,{mode=mode,target=target,initialText=encoded},function(Current)
        for _,item in ipairs({{dialog.errorText,""},{dialog.title,title},{dialog.accept,caption}})do
            if not Current()then return end
            if not owner:Write(op,item[1],"SetText",item[2])then return end
        end
        if Current()then owner:Write(op,dialog.cancel,"SetShown",mode~="export")end
    end)
end

-- Native GenerateMenu includes secure generator calls followed by unconditional
-- registration/selection callbacks. Own the complete required native helper.
local function ProfileDropdown(page,dropdown)
    local route=assert(page._uiRouteOwner,"BlitzFramesTwo Beta: Profiles route owner required")
    assert(type(route.InputCurrent)=="function"and type(route.Fail)=="function",
        "BlitzFramesTwo Beta: Profiles route lifetime required")
    local nativeGenerate=assert(dropdown.GenerateMenu,"BlitzFramesTwo Beta: native dropdown generation required")
    local nativeOpen=assert(dropdown.OpenMenu,"BlitzFramesTwo Beta: native dropdown opening required")
    local nativeClose=assert(dropdown.CloseMenu,"BlitzFramesTwo Beta: native dropdown closing required")
    assert(type(dropdown.OverrideText)=="function"and type(MenuResponse.Open)=="number",
        "BlitzFramesTwo Beta: native dropdown text/response contracts required")
    local state={latestOpen={},latestMenu={}}
    local function RawOwns(life)
        return life~=nil and state.life==life and life.active and route.activation==life.activation and route.current==life.request
    end
    local function Owns(life)
        if not RawOwns(life)then return false end
        local current=life.request()
        return current and RawOwns(life)
    end

    local function Current(life)
        local menu,refresh=state.latestMenu,state.refresh
        local current = (function()
            if not Owns(life)then return false end
            local live=life.current()
            return live and Owns(life)
        end)()

        return current
    end

    local function Guard(life,request,fn)
        local a = fn()

        return a
    end
    local function Input(life)
        local menu,refresh=state.latestMenu,state.refresh
        local current = (function()
            if not Current(life)or not state.ready then return false end
            local enabled=route:InputCurrent()
            return enabled and Current(life)and state.ready
        end)()

        return current
    end
    local function PublicString(value)
        assert(not issecretvalue(value)and type(value)=="string",
            "BlitzFramesTwo Beta: public profile name required")
        return value
    end
    local function Snapshot(life,request)
        local name=Settings:GetActiveProfile()
        if not Current(life)or state.latestMenu~=request then return end
        PublicString(name)
        local names=Settings:ListProfiles()
        if not Current(life)or state.latestMenu~=request then return end
        assert(not issecretvalue(names)and type(names)=="table","BlitzFramesTwo Beta: public profile list required")
        local found=false
        for _,candidate in ipairs(names)do PublicString(candidate);if candidate==name then found=true end end
        assert(found,"BlitzFramesTwo Beta: active profile missing from canonical list")
        return{name=name,names=names}
    end
    local function OpenCurrent(open)
        return state.latestOpen==open and Input(open.life)
    end
    local DrainOpen
    function dropdown:GenerateMenu()
        local opening=state.opening
        local life=state.life
        if not Current(life)then
            if opening then opening.cancelled=true end
            return
        end
        local request={life=life};state.latestMenu,state.pendingMenu=request,request
        if state.generating then return end
        repeat
            local nextRequest=state.pendingMenu;state.pendingMenu=nil;state.generating=nextRequest
            do (function()
                nextRequest.snapshot=Snapshot(nextRequest.life,nextRequest)
                if nextRequest.snapshot then nextRequest.painting=true;nativeGenerate(self)end
                if Current(nextRequest.life)and state.latestMenu==nextRequest and nextRequest.snapshot then
                    self:SetVerbatimText(nextRequest.snapshot.name)
                end
            end)() end
            if state.generating==nextRequest then state.generating=nil end

        until not Current(state.life)or state.pendingMenu==nil
        if opening and not OpenCurrent(opening)then opening.cancelled=true end
        if not state.opening then DrainOpen()end
    end
    DrainOpen=function()
        if state.opening or state.generating then return end
        while state.pendingOpen do
            local opening=state.pendingOpen;state.pendingOpen=nil
            if OpenCurrent(opening)then
                state.opening=opening
                nativeOpen(dropdown)
                if opening.cancelled or not OpenCurrent(opening)then nativeClose(dropdown)end
                if state.opening==opening then state.opening=nil end

            end
        end
    end
    function dropdown:OpenMenu()
        local life=state.life
        if not Input(life)then return end
        local opening={life=life};state.latestOpen,state.pendingOpen=opening,opening
        return DrainOpen()
    end
    function dropdown:CloseMenu()
        state.latestOpen,state.pendingOpen={},nil
        local life=state.life
        return Guard(life,nil,function()return nativeClose(self)end)
    end
    dropdown:Hide();dropdown:SetEnabled(false)
    dropdown:OverrideText("") -- sole face projection below is explicitly verbatim
    dropdown:SetupMenu(function(_,root)
        local request=state.generating
        if not request or not request.snapshot then return end
        local life=request.life
        local function Owned()return Current(life)and state.latestMenu==request end
        local function Callback(fn)
            local a = fn()

            return a
        end
        Callback(function()
            for _,name in ipairs(request.snapshot.names)do
                if not Owned()then return end
                local item=root:CreateRadio(name,function()
                    return Callback(function()return Owned()and request.snapshot.name==name end)
                end,function()
                    return Callback(function()
                        if not Owned()or not Input(life)or not dropdown:IsMenuOpen()then return MenuResponse.Open end
                        local op=page._profilesOwner:Op(page)
                        if not page._profilesOwner:CanOperate(op,page.message)or not Owned()then return MenuResponse.Open end
                        local accepted,reason=Settings:SelectProfile(name,false)
                        if not Owned()or not op:Current(true)then return MenuResponse.Open end
                        page._profilesOwner:Result(op,page.message,accepted,reason)
                        if not Owned()or not op:Current(true)then return MenuResponse.Open end
                    end)
                end)
                if not Owned()then return end
                item:SetCanSelect(function()return Callback(function()return Owned()and Input(life)and dropdown:IsMenuOpen()end)end)
            end
        end)
    end)
    UI:OnDeactivate(page,function()
        local life=state.life
        if life then life.active=false end
        state.life,state.ready,state.latestOpen,state.pendingOpen=nil,false,{},nil
        local retired={};state.retirement=retired

        local function Clean(fn)
            if state.life~=nil or state.retirement~=retired then return end
            fn()

        end
        Clean(function()dropdown:SetEnabled(false)end)
        Clean(function()dropdown:Hide()end)
        Clean(function()dropdown:CloseMenu()end)

    end,function(_,current)
        state.retirement={}
        state.life={active=true,current=current,activation=route.activation,request=route.current}
        state.ready=false
    end)
    Scene:AddMetrics(Scene:Of(page),function(_,MetricsCurrent)
        local life=state.life
        if not Current(life)or not MetricsCurrent()then return end
        Guard(life,nil,function()
            state.ready=true
            dropdown:Show()
            if not Current(life)or not MetricsCurrent()then return end
            dropdown:SetEnabled(true)
        end)
    end)
    function state:Refresh()
        local life=self.life
        if not RawOwns(life)then return end
        local request={};self.refresh=request
        page._profilesOwner.revision={}
        Guard(life,request,function()
            if not Current(life)or self.refresh~=request then return end
            local name=Settings:GetActiveProfile()
            if not Current(life)or self.refresh~=request then return end
            PublicString(name)
            dropdown.SetVerbatimText(dropdown, name)

            if not Current(life)or self.refresh~=request then return end
            if page.profileName~=name then
                page.profileName=name
                if page:IsVisible()and Current(life)and self.refresh==request then private.PlayUIPageTransition(page)end
            end
            if Current(life)and self.refresh==request and self.ready then dropdown:GenerateMenu()end
        end)
    end
    return state
end

function private.RefreshProfilesPage()
    if not pageFrame then return end
    return pageFrame._profilesDropdown:Refresh()
end

function private.BuildProfilesPage(page)
    page._profilesOwner=NewOwner(page)
    local owner=page._profilesOwner
    local buildRequest,buildActivation=owner.route.current,owner.route.activation
    page._contentBottom=-730
    page._profilesHeader=Text(page,"Active Profile",715,-42,24,"menu")
    page._profilesHeader:SetWidth(390);page._profilesHeader:SetJustifyH("CENTER");page._profilesHeader:SetTextColor(0.90,0.84,0.66)
    page.message=Text(page,"",560,-150,13,"menu")
    page.message:SetWidth(700);page.message:SetJustifyH("CENTER");page.message:SetTextColor(1,0.3,0.3,1)
    local dropdown=Bind(page,CreateFrame("DropdownButton","BlitzBetaCoreProfileDropdown",page,"WowStyle1DropdownTemplate"))
    dropdown:SetPoint("TOPLEFT",page,"TOPLEFT",715,-90);dropdown:SetSize(390,36)
    for _,region in ipairs({dropdown:GetRegions()})do region:Hide()end
    dropdown.Arrow:Hide()
    -- Background is an optional template art region, not a rendering backend.
    if dropdown.Background then dropdown.Background:Hide()end
    private.StyleMinimalButton(dropdown,private.NewUIChromeLabel(dropdown,"",13,function()return dropdown:GetWidth()-42 end,true))
    page._profilesDropdown=ProfileDropdown(page,dropdown);page.dropdown=dropdown
    local function Header(text,x,y)UI:At(page,x,y,390);return UI:Header(page,text)end
    local function Submit(op,box,kind)
        local version=box._profilesDraft
        op.draftBox,op.draft=box,version
        local read,text=owner:Read(op,box,"GetText");if not read or box._profilesDraft~=version then return end
        local name=PublicString(text):match("^%s*(.-)%s*$")
        local source;read,source=owner:Read(op,Settings,"GetActiveProfile");if not read then return end
        PublicString(source)
        if not owner:CanOperate(op,page.message)then return end
        local accepted,reason
        if kind=="create"then accepted,reason=Settings:CreateProfile(name,source,true)
        elseif kind=="rename"then accepted,reason=Settings:RenameProfile(source,name)
        else error("BlitzFramesTwo Beta: explicit profile input operation required",0)end
        if owner:Result(op,page.message,accepted,reason)and op:Current(true)and box._profilesDraft==version then
            owner:Write(op,box,"SetText","")
        end
    end
    Header("New Profile",120,-250);page.createInput=Input(page,120,-300)
    page.createButton=Button(page,"Create",120,-352,function(op)Submit(op,page.createInput,"create")end,220,38)
    Header("Rename Current Profile",120,-465);page.renameInput=Input(page,120,-515)
    page.renameButton=Button(page,"Rename",120,-567,function(op)Submit(op,page.renameInput,"rename")end,220,38)
    Header("Delete Current Profile",715,-250)
    page.deleteButton=Button(page,"Delete Profile",715,-310,function(op)Confirm(page,"delete",op)end,220,38)
    Header("Reset Current Profile",715,-465)
    page.resetButton=Button(page,"Reset to Defaults",715,-525,function(op)Confirm(page,"reset",op)end,220,38)
    Header("Share Profile",1310,-250)
    page.exportButton=Button(page,"Export",1310,-310,function(op)Share(page,"export",op)end,220,38)
    page.importButton=Button(page,"Import",1310,-368,function(op)Share(page,"import",op)end,220,38)
    if owner.route.current==buildRequest and owner.route.activation==buildActivation and buildRequest()
        and owner.route.current==buildRequest and owner.route.activation==buildActivation then pageFrame=page end
end
