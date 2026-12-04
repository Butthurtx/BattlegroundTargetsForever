-- One-time account language setup: only a validated fresh-store origin enters
-- pending. Existing users are completed without opening this chooser.
local _,private=...
local UI,Locale,Scene=private.facade.UI,private.facade.Locale,private.MenuScene
local ROOT="Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\"

function private.AttachUILanguageSetup(home)
    assert(home._languageSetup==nil,"BlitzFramesTwo: language setup already attached")
    local owner={};home._languageSetup=owner
    local parentCurrent,inputCurrent,staged,stage,click
    local rows={}
    local modal=CreateFrame("Frame",nil,home)
    modal:Hide()
    modal:SetAllPoints(UIParent)
    modal:SetFrameLevel(home:GetFrameLevel()+200)
    modal:EnableMouse(true)
    modal:EnableMouseWheel(true)
    modal:SetScript("OnMouseWheel",function()end)
    local dim=modal:CreateTexture(nil,"BACKGROUND")
    dim:SetAllPoints(modal);dim:SetColorTexture(0,0,0,.65)
    local panel=CreateFrame("Frame",nil,modal,"BackdropTemplate")
    panel:SetSize(600,440);panel:SetPoint("CENTER",home,"CENTER",0,0)
    panel._uiMinimalActions=true
    panel:SetBackdrop({bgFile="Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga",
        edgeFile="Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\TooltipBorder.tga",
        edgeSize=12,insets={left=3,right=3,top=3,bottom=3}})
    panel:SetBackdropColor(.11,.13,.15,.99)
    panel:SetBackdropBorderColor(.38,.35,.30,.95)
    local blocker=CreateFrame("Button",nil,modal)
    blocker:SetAllPoints(modal);blocker:SetFrameLevel(modal:GetFrameLevel()+1000)
    blocker:EnableMouse(true);blocker:EnableMouseWheel(true)
    blocker:SetScript("OnMouseWheel",function()end)
    local confirm,cancel,entry
    local function Disarm()
        click=nil
        confirm:SetAttribute("type",nil)
        confirm:SetAttribute("macrotext",nil)
    end
    local function Input(enabled)
        inputCurrent=nil
        Disarm()
        for _,row in ipairs(rows)do
            row:SetEnabled(enabled)
            if not enabled then private.ResetUIFeedback(row)end
        end
        confirm:SetEnabled(enabled);cancel:SetEnabled(enabled)
        modal:EnableKeyboard(enabled)
    end
    entry=private.NewMenuEntry(modal,Scene:Of(home),function()end,false,{
        cold=function(current)
            Input(false)
            if not current()then return end
            modal:SetAlpha(0);blocker:Show()
        end,
        ready=function(current)
            if not current()or not parentCurrent or not parentCurrent()then return end
            if InCombatLockdown()then entry:Hide();return end
            Input(true)
            if not current()or not parentCurrent or not parentCurrent()then return end
            inputCurrent=current
            modal:SetAlpha(1);blocker:Hide()
        end,
        depart=function()Input(false)end,
    })
    for _,frame in ipairs({panel,blocker})do Scene:Bind(entry.scene,frame)end
    local function Bind(frame)Scene:Bind(entry.scene,frame);return frame end
    local function Copy(source,size,width,fit)
        local label=private.NewMenuCopy(panel,source,{kind="menu",size=size,flags="",
            fit=fit,public=true,width=function()return width end},true)
        label:SetWidth(width);label:SetJustifyH("CENTER");label:SetWordWrap(fit=="wrap")
        return label
    end
    local title=Copy("Language",24,540,"single")
    title:SetPoint("TOP",panel,"TOP",0,-24)
    local help=Copy("The language of this window, its tooltips and notices. The interface reloads to change it.",15,530,"wrap")
    help:SetPoint("TOP",title,"BOTTOM",0,-12);help:SetHeight(48)
    local selected=panel:CreateTexture(nil,"ARTWORK")
    selected:SetSize(256,32);selected:SetPoint("BOTTOM",panel,"BOTTOM",0,71)
    local function Allowed()
        return parentCurrent and parentCurrent()and inputCurrent and inputCurrent()
            and not InCombatLockdown()
    end
    local function PaintRow(row)
        local chosen=row.code==staged
        local hover=row.hover.value
        row.selectedFill:SetColorTexture(1,.85,.50,chosen and .16 or 0)
        row.fill:SetColorTexture(1,.85,.50,hover*.10)
        row.image:SetVertexColor(chosen and 1 or .80+hover*.20,
            chosen and .92 or .80+hover*.12,chosen and .72 or .80-hover*.08,1)
    end
    local function Paint()
        selected:SetTexture(ROOT.."lang_name_"..staged..".tga")
        for _,row in ipairs(rows)do
            row.mark:SetShown(row.code==staged)
            PaintRow(row)
        end
    end
    for index,language in ipairs(Locale:Languages())do
        local row=Bind(CreateFrame("Button",nil,panel))
        row.code=language.code;row:SetSize(270,34)
        row:SetPoint("TOPLEFT",panel,"TOPLEFT",20+((index-1)%2)*290,-112-math.floor((index-1)/2)*36)
        local visual=private.NewUIFeedbackVisual(row,270,34)
        row.selectedFill=row:CreateTexture(nil,"BACKGROUND");row.selectedFill:SetAllPoints(row)
        row.fill=visual:CreateTexture(nil,"BACKGROUND");row.fill:SetAllPoints(visual)
        row.image=visual:CreateTexture(nil,"ARTWORK")
        row.image:SetTexture(ROOT.."lang_name_"..language.code..".tga")
        row.image:SetSize(256,32);row.image:SetPoint("CENTER")
        row.mark=row:CreateTexture(nil,"OVERLAY")
        row.mark:SetSize(2,24);row.mark:SetPoint("LEFT",row,"LEFT",4,0)
        row.mark:SetColorTexture(1,.78,.35,.9)
        row.hover=private.NewUIFeedbackGlow(row,function()PaintRow(row)end)
        private.ResetUIFeedback(row)
        row:RegisterForClicks("LeftButtonUp")
        row:SetScript("OnClick",function()
            if stage~="choosing"or not Allowed()then return end
            Disarm();staged=row.code;Paint()
        end)
        row:SetScript("OnEnter",function()
            if stage=="choosing"and Allowed()then private.SetUIFeedback(row,true,false)end
        end)
        row:SetScript("OnLeave",function()private.SetUIFeedback(row,false,false)end)
        row:HookScript("OnHide",function()private.ResetUIFeedback(row)end)
        row:HookScript("OnMouseDown",function()
            if stage=="choosing"and Allowed()then private.SetUIFeedback(row,true,true)end
        end)
        row:HookScript("OnMouseUp",function()private.SetUIFeedback(row,row._feedback.hovered,false)end)
        private.BindUIFeedbackColour(row,row.image,"GetVertexColor","SetVertexColor")
        rows[#rows+1]=row
    end
    local function Action(source,x,template)
        local button=Bind(CreateFrame("Button",nil,panel,template))
        button:SetSize(220,38);button:SetPoint("BOTTOM",panel,"BOTTOM",x,22)
        local label=private.NewUIChromeLabel(button,source,16,function()return 196 end,true)
        private.StyleUIChromeButton(button,label)
        button:RegisterForClicks("LeftButtonUp")
        return button
    end
    confirm=Action("Select",-120,"InsecureActionButtonTemplate")
    cancel=Action("Cancel",120,nil)
    confirm:SetAttribute("useOnKeyDown",false)

    -- Highlight has its own finite native animation. It never changes the
    -- selector's alpha or keeps a Lua watcher alive after the three pulses.
    local selector=home.utilities.language
    local halo=CreateFrame("Frame",nil,selector)
    halo:SetAllPoints(selector);halo:EnableMouse(false);halo:Hide()
    local glow=halo:CreateTexture(nil,"OVERLAY")
    glow:SetTexture(ROOT.."nav_glow.tga");glow:SetAllPoints(halo)
    glow:SetBlendMode("ADD");glow:SetAlpha(0)
    local animation=glow:CreateAnimationGroup()
    animation:SetLooping("NONE")
    for i=1,6 do
        local alpha=animation:CreateAnimation("Alpha")
        alpha:SetOrder(i);alpha:SetDuration(.5)
        alpha:SetFromAlpha(i%2==1 and 0 or 1)
        alpha:SetToAlpha(i%2==1 and 1 or 0)
    end
    local pulse
    local function StopPulse()
        pulse=nil;animation:Stop();halo:Hide()
    end
    local function Highlight(current)
        StopPulse()
        if not current()or not selector:IsVisible()then return false end
        local own={};pulse=own
        animation:SetScript("OnFinished",function()
            if pulse~=own then return end
            pulse=nil;halo:Hide()
        end)
        halo:Show()
        if not current()then StopPulse();return false end
        animation:Play()
        if not current()then StopPulse();return false end
        return true
    end
    local function SetStage(nextStage)
        Disarm();stage=nextStage
        local choosing=nextStage=="choosing"
        title:SetText(Locale:Resolve(choosing and "Language"or "Confirm"))
        confirm:SetText(choosing and "Select"or "Confirm")
        panel:SetHeight(choosing and 440 or 256)
        selected:SetSize(choosing and 256 or 384,choosing and 32 or 48)
        if choosing then selected:SetVertexColor(1,1,1,1)
        else selected:SetVertexColor(1,.78,.35,1)end
        for _,row in ipairs(rows)do row:SetShown(choosing)end
        -- Managed text/geometry changes invalidate the scene's current lease
        -- until its existing font/layout queue is ready. No second entry opens.
    end
    confirm:SetScript("PreClick",function(_,button,down)
        Disarm()
        if button~="LeftButton"or down or not Allowed()then return end
        local own={code=staged,stage=stage,current=inputCurrent};click=own
        if own.stage=="confirming"and own.code~=Locale:Code()then
            confirm:SetAttribute("macrotext","/reload")
            confirm:SetAttribute("type","macro")
        end
        if click~=own or not Allowed()then Disarm()end
    end)
    -- Preserve the template's native OnClick. Like the existing language menu,
    -- this post-hook saves the confirmed choice before the requested teardown.
    confirm:HookScript("OnClick",function(_,button,down)
        local own=click
        if not own or button~="LeftButton"or down or own.current~=inputCurrent
            or own.code~=staged or own.stage~=stage or not Allowed()then Disarm();return end
        if own.stage=="choosing"then SetStage("confirming");return end
        assert(own.stage=="confirming","BlitzFramesTwo: invalid language confirmation stage")
        local changed=own.code~=Locale:Code()
        local current=parentCurrent
        if changed then
            Locale:Choose(own.code)
            private.RuntimeState().languageSetupHighlight=true
        end
        private.RuntimeState().languageSetupState="completed"
        entry:Hide()
        if not changed then Highlight(current)end
    end)
    local function Cancel()
        if not Allowed()then return end
        if stage=="confirming"then SetStage("choosing")
        else
            private.RuntimeState().languageSetupState="completed"
            entry:Hide()
        end
    end
    cancel:SetScript("OnClick",Cancel)
    modal:SetScript("OnKeyDown",function(_,key)
        modal:SetPropagateKeyboardInput(key~="ESCAPE")
        if key=="ESCAPE"then Cancel()end
    end)
    modal:SetScript("OnEvent",function(_,event)
        if event=="PLAYER_REGEN_DISABLED"then entry:Hide()end
    end)
    modal:HookScript("OnShow",function()modal:RegisterEvent("PLAYER_REGEN_DISABLED")end)
    modal:HookScript("OnHide",function()
        modal:UnregisterEvent("PLAYER_REGEN_DISABLED");Input(false);staged,stage=nil,nil
    end)
    selector:HookScript("OnHide",StopPulse)
    function owner:Depart()
        inputCurrent,parentCurrent=nil,nil
        entry:Hide();StopPulse()
    end
    function owner:Ready(current)
        if not current()then return end
        parentCurrent=current
        local runtime=private.RuntimeState()
        if runtime.languageSetupHighlight then
            if Highlight(current)then runtime.languageSetupHighlight=nil end
            return
        end
        if runtime.languageSetupState~="pending"or InCombatLockdown()then return end
        staged=Locale:Code();SetStage("choosing");Paint()
        if home._utilityCatcher._menu then home._utilityCatcher._menu:Hide()end
        entry:Show(true,function()end)
    end
    home:HookScript("OnHide",function()owner:Depart()end)
end

-- Only an owned language-change reload reopens the menu for its selector cue.
-- New-user setup waits for the user's first ordinary options opening.
local previousReady=assert(private.OnCoreReady,"BlitzFramesTwo: language setup requires core-ready owner")
function private.OnCoreReady()
    previousReady()
    if private.RuntimeState().languageSetupHighlight then UI:Open()end
end
