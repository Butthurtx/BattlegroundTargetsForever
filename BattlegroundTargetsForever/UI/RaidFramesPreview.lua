local _, private = ...
local UI = private.facade.UI
local Settings, Locale = private.facade.Settings, private.facade.Locale
-- Compact single-line navigation frees space above the same preview bottom.
local ROUTE_OFFSET = -18
local PREVIEW_HEIGHT = 500 - ROUTE_OFFSET

local function NewLayoutSelector(page,compact,policy)
    local Scene=private.MenuScene
    local parentScene=Scene:Of(page)
    assert(not issecretvalue(page._uiInputGate)and type(page._uiInputGate)=="function",
        "BlitzFramesTwo Beta: explicit selector parent input gate required")
    assert(not issecretvalue(compact)and(compact==nil or compact==false
        or compact==true or compact=="small"or compact=="floating"),
        "BlitzFramesTwo Beta: public selector presentation required")
    local floating=compact=="floating"
    local button=CreateFrame("Button",nil,page,floating and "BackdropTemplate" or nil)
    button:Hide();button:SetAlpha(0);button:EnableMouse(false)
    local entry,scene,Layout,inputLease,failure,armRequest,armCancel
    do (function()
    local function Number(value)
        assert(not issecretvalue(value)and type(value)=="number"and value==value
            and value>=0 and value<math.huge,"BlitzFramesTwo Beta: public layout-selector metric required")
        return value
    end
    local small=compact=="small"
    local height=floating and 52 or small and 40 or compact and 46 or 72
    local width=320
    if floating then width=Number(page:GetWidth())end
    button:SetSize(width,height) button:SetPoint("TOP",page,"TOP",0,compact and -178 or -(90 + ROUTE_OFFSET))
    entry=private.NewMenuEntry(button,parentScene,function()end,function(_,Current,Read,Write)
        Layout(Current,Read,Write)
    end,{
        failed=function(Current,cause)if Current()then failure={cause=cause}end end,
        cold=function(Current,_,Write)
            if not Current()then return end
            inputLease=nil
            if Write(Current,button,"EnableMouse",false)then Write(Current,button,"SetAlpha",0)end
        end,
        ready=function(Current,_,Write)
            if not Write(Current,button,"SetAlpha",1)then return end
            if Write(Current,button,"EnableMouse",true)then inputLease=Current end
        end,
        depart=function(Current,_,_,Write)
            if not Current()then return end
            inputLease=nil
            if Write(Current,button,"EnableMouse",false)then Write(Current,button,"SetAlpha",0)end
        end,
    })
    scene=entry.scene
    button:RegisterForClicks("LeftButtonDown")
    local visual=private.NewUIFeedbackVisual(button,width,height)
    Scene:Bind(scene,visual)
    if floating then
        private.StyleUITestBackdrop(visual)
        function button:SetBackdropBorderColor(...)visual:SetBackdropBorderColor(...)end
        private.BindUIFeedbackColour(button,visual,"GetBackdropColor","SetBackdropColor")
        private.BindUIFeedbackColour(button,visual,"GetBackdropBorderColor","SetBackdropBorderColor")
    end
    local iconHeight=floating and 34 or small and 28 or compact and 36 or 60
    local iconWidth=iconHeight*(floating and 510/480 or 16/9)
    local iconHost=CreateFrame("Frame",nil,visual)
    Scene:Bind(scene,iconHost)
    iconHost:SetSize(iconWidth,iconHeight) iconHost:EnableMouse(false)
    iconHost:SetPoint("RIGHT",visual,"RIGHT",-12,0)
    local texture="Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\Minimal\\SwitchLayout.tga"
    local function Artwork(layer)
        local image=iconHost:CreateTexture(nil,layer)
        image:SetTexture(texture,"CLAMP","CLAMP","TRILINEAR") image:SetAllPoints(iconHost)
        if floating then image:SetTexCoord(780/2048,1290/2048,300/1024,780/1024)
        else image:SetTexCoord(460/2048,1596/2048,218/1024,857/1024) end
        image:SetSnapToPixelGrid(false) image:SetTexelSnappingBias(0)
        return image
    end
    local icon=Artwork("ARTWORK")
    local highlight=Artwork("OVERLAY") highlight:SetBlendMode("ADD")
    private.TintUIActionIcon(highlight,1)
    local function Limit()
        if floating then
            local width=Number(page:GetWidth())-iconWidth-14-24
            assert(width>0,"BlitzFramesTwo Beta: positive selector content width required")
            return width
        end
        return small and (288-iconWidth-44)or compact and 282 or 440
    end
    local title=private.NewMenuCopy(visual,"Switch Layout",{kind="menu",
        size=floating and 16 or small and 16 or compact and 18 or 24,
        flags="",fit="single",public=true,width=Limit},true)
    title:SetSize(180,32) title:SetJustifyV("MIDDLE")
    title:SetTextColor(.90,.84,.66,1)
    title:SetWordWrap(false)
    title:SetPoint("LEFT",visual,"LEFT",12,0)
    local glow=visual:CreateTexture(nil,"BACKGROUND")
    glow:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\nav_glow.tga")
    glow:SetBlendMode("ADD")
    glow:SetPoint("TOPLEFT",visual,"TOPLEFT",floating and -6 or -16,floating and 6 or 18)
    glow:SetPoint("BOTTOMRIGHT",visual,"BOTTOMRIGHT",floating and 6 or 16,floating and -6 or -18)
    Layout=function(Current,Read,Write)
        local valid,measured=Read(Current,title,"GetUnboundedStringWidth");if not valid then return end
        measured=Number(measured)
        local limit=Limit();if not Current()then return end
        local width=math.min(limit,math.ceil(measured*1.10)+16)
        local valid,old=Read(Current,title,"GetWidth");if not valid then return end
        if Number(old)~=width and not Write(Current,title,"SetWidth",width)then return end
        local span=width+20+iconWidth+24
        if floating then
            local valid,value=Read(Current,page,"GetWidth");if not valid then return end
            span=Number(value)
        end
        local valid,old=Read(Current,button,"GetWidth");if not valid then return end
        if Number(old)~=span and not Write(Current,button,"SetWidth",span)then return end
        local valid,old=Read(Current,visual,"GetWidth");if not valid then return end
        if Number(old)~=span and not Write(Current,visual,"SetWidth",span)then return end
        if floating then
            if not Write(Current,title,"ClearAllPoints")then return end
            if not Write(Current,title,"SetPoint","LEFT",visual,"LEFT",(span-width-14-iconWidth)/2,0)then return end
            if not Write(Current,iconHost,"ClearAllPoints")then return end
            Write(Current,iconHost,"SetPoint","LEFT",title,"RIGHT",14,0)
        end
    end
    private.BindUIFeedbackPaint(button,function(state)
        highlight:SetAlpha(state.look.highlight)
        glow:SetAlpha(state.look.glow)
    end)
    private.BindUIFeedbackColour(button,icon,"GetVertexColor","SetVertexColor")
    private.BindUIFeedbackColour(button,title,"GetTextColor","SetTextColor")
    local hovered,pressed=false,false
    local function Paint()
        private.TintUIActionIcon(icon,1)
        private.SetUIFeedback(button,hovered,pressed)
        highlight:SetAlpha(button._feedback.look.highlight)
        glow:SetAlpha(button._feedback.look.glow)
        title:SetTextColor(.90,.84,.66,1)
    end
    local function Rest() hovered,pressed=false,false Paint() end
    local function Refresh() policy.Refresh(button) end
    local function CanInput()
        local lease=inputLease
        if not lease then return false end
        if not lease()then return false end
        local gate=page._uiInputGate
        assert(not issecretvalue(gate)and type(gate)=="function",
            "BlitzFramesTwo Beta: explicit selector parent input gate required")
        local allowed=gate()
        assert(not issecretvalue(allowed)and type(allowed)=="boolean",
            "BlitzFramesTwo Beta: public selector parent input readiness required")
        if not allowed or inputLease~=lease or not lease()then return false end
        local enabled=button:IsEnabled()
        assert(not issecretvalue(enabled)and type(enabled)=="boolean",
            "BlitzFramesTwo Beta: public selector enabled state required")
        return enabled and inputLease==lease and lease()
    end
    local function SuiteEligible(lease)
        local wanted=private.IsSuiteTestWanted()
        assert(not issecretvalue(wanted)and type(wanted)=="boolean",
            "BlitzFramesTwo Beta: public selector suite intent required")
        if not wanted or inputLease~=lease or not lease()then return false end
        local allowed=private.CanUseSuiteTest()
        assert(not issecretvalue(allowed)and type(allowed)=="boolean",
            "BlitzFramesTwo Beta: public selector suite eligibility required")
        return allowed and inputLease==lease and lease()
    end
    button:SetScript("OnClick",function()
        if not CanInput()then return end
        local lease=inputLease
        local function Current()
            if inputLease~=lease or not CanInput()then return false end
            return not floating or SuiteEligible(lease)
        end
        if not Current()or not policy.Select(Current)then return end
        if Current()then UI:PlaySound("Toggle")end
    end)
    button:SetScript("OnEnter",function() if CanInput()then hovered=true Paint()end end)
    button:SetScript("OnLeave",Rest)
    button:SetScript("OnMouseDown",function(_,mouseButton)
        if mouseButton=="LeftButton" and CanInput()then pressed=true Paint()end
    end)
    button:SetScript("OnMouseUp",function(_,mouseButton)if mouseButton=="LeftButton"and CanInput()then pressed=false Paint()end end)
    button._layoutIcon,button._layoutHighlight=icon,highlight
    button._label=title
    button._resetResizeFeedback=Rest
    button._menuEntry=entry
    button._optionRegions,button._disabledAlpha=floating and {title,iconHost} or {title},.1
    private.RegisterUIValueControl(button,Refresh)
    Rest() Refresh()
    local Schedule=private.NewUILayoutScheduler(button)
    UI:OnDeactivate(button,function()
        armRequest=nil
        local cancel=armCancel;armCancel=nil
        if cancel then cancel()end
        Rest()
    end,function(_,Current)
        local own={};armRequest=own
        local cancel,status=Schedule(function()
            if armRequest~=own or not Current()then return end
            armRequest,armCancel=nil,nil
            if failure then button.Hide(button);error(failure.cause,0)end
            entry:Show(false,function()end)
        end)
        if armRequest==own and Current()then armCancel=cancel else cancel()end
        if status=="cancelled"and armRequest==own then armRequest=nil;armCancel=nil;cancel()end
    end)
    if floating then page:HookScript("OnSizeChanged",function()
        if not failure then Scene:Geometry(scene,function()end)end
    end)end
    button:Show()
    page._layoutButton=button
    end)() end

    return button
end

-- Each feature supplies its canonical setting policy; artwork, feedback and
-- scene/input lifetime have one owner for both menu and world presentations.
function private.NewUIRaidLayoutSelector(page,compact)
    local floating=compact=="floating"
    if not floating then
        assert(not issecretvalue(page._raidVenue)and(page._raidVenue=="battleground"or page._raidVenue=="epicBattleground"),
            "BlitzFramesTwo Beta: explicit selector venue required")
    end
    local venues=private.modules.raidframes.Venues
    local profile
    if not compact then profile=venues:UIProfile(page._raidVenue)end
    return NewLayoutSelector(page,compact,{
        Refresh=function(button)
            local venue=floating and venues:Current()or page._raidVenue
            local path=venues:Path("raidframes.common.enabled",venue)
            if button._raidEnablePath~=path then
                button._raidEnablePath=path
                UI:EnableWhen(button,{{path=path,equals=true}})
            end
        end,
        Select=function(Current)
            local venue=floating and venues:Current()or page._raidVenue
            if not Current()then return false end
            local layout=private.modules.raidframes.Layout
            local mode=layout:Mode(true,profile)
            if not Current()then return false end
            if floating and venues:Current()~=venue then return false end
            if not Current()then return false end
            local single=venue=="battleground"
            local epic=venue=="epicBattleground"
            assert(not issecretvalue(mode)and(mode=="tall"or mode=="wide"or (single or epic) and mode=="single"
                or epic and mode=="blocks"),"BlitzFramesTwo Beta: explicit selector layout mode required")
            local nextMode
            if epic then
                -- Battleground Targets Forever: one column, then groups of five
                -- side by side, then four groups to a band (the older wide
                -- layout moves on to the column).
                nextMode=mode=="single"and"tall"or mode=="tall"and"blocks"or"single"
            else
                nextMode=mode=="tall"and"wide"or mode=="wide"and single and"single"or"tall"
            end
            layout:WriteMode(nextMode,profile)
            return true
        end,
    })
end

-- Battleground Targets Forever: one selector per venue. Ordinary
-- battlegrounds switch one column / columns; Epic cycles one column, groups
-- of five side by side and four groups to a band.
function private.NewUITargetsLayoutSelector(page,compact,role,Resolve,ownVenue)
    assert(role=="enemy"or role=="friendly","BlitzFramesTwo Beta: explicit bar layout role required")
    assert(type(Resolve)=="function","BlitzFramesTwo Beta: explicit bar layout context required")
    ownVenue=ownVenue or "battleground"
    assert(ownVenue=="battleground"or ownVenue=="epicBattleground","BlitzFramesTwo Beta: explicit bar layout venue required")
    local epic=ownVenue=="epicBattleground"
    local prefix="targets."..ownVenue.."."
    local path=prefix..role..".layout"
    local conditions={{path=prefix.."enabled",equals=true},{path=prefix..role..".enabled",equals=true}}
    if role=="friendly"then conditions[#conditions+1]={path=prefix..role..".useEnemySettings",equals=false}end
    return NewLayoutSelector(page,compact,{
        Refresh=function(button)UI:EnableWhen(button,conditions)end,
        Select=function(Current)
            local venue,context=Resolve()
            if venue~=ownVenue or not Current()then return false end
            if role=="friendly"and private.GetDesiredSetting(prefix..role..".useEnemySettings")then return false end
            if not Current()then return false end
            local mode=private.GetDesiredSetting(path)
            if not Current()then return false end
            assert(not issecretvalue(mode)and(mode=="single"or mode=="columns"or epic and mode=="blocks"),
                "BlitzFramesTwo Beta: explicit bar layout mode required")
            local currentVenue,currentContext=Resolve()
            if venue~=currentVenue or context~=currentContext or not Current()then return false end
            local nextMode
            if epic then nextMode=mode=="single"and"columns"or mode=="columns"and"blocks"or"single"
            else nextMode=mode=="single"and"columns"or"single" end
            local tx=Settings:Begin("targets","Switch bar layout")
            tx:Set(path,nextMode)
            tx:Commit()
            return true
        end,
    })
end

function private.BuildUIRaidFramesPreview(page)
    local Scene=private.MenuScene
    local scene=Scene:Of(page)
    local constructionCurrent=Scene:CaptureLease(scene)
    local venues=private.modules.raidframes.Venues
    local venue=page._raidVenue
    assert(not issecretvalue(venue)and(venue=="battleground"or venue=="epicBattleground"or venue=="dueling"),
        "BlitzFramesTwo Beta: explicit raid preview venue required")
    local profile=venues:UIProfile(venue)
    local values=venues:Values(venue)
    local samples=private.modules.raidframes.Samples
    -- Battleground Targets Forever: a duel shows one frame, no layout switch.
    if venue~="dueling" then private.NewUIRaidLayoutSelector(page) end
    assert(constructionCurrent(),"BlitzFramesTwo Beta: raid preview construction cancelled")
    local notice=private.NewMenuCopy(page,
        "Custom raid frames and auras are disabled inside PvE instances.",
        {kind="menu",size=16,flags="",fit="none",public=true},true)
    notice:SetTextColor(0.30,0.64,1.00,1)
    notice:SetWidth(700) notice:SetJustifyH("CENTER") notice:SetWordWrap(true)
    notice:SetPoint("BOTTOM",page,"TOP",0,-(198+ROUTE_OFFSET))
    page._pveNotice=notice

    local header=CreateFrame("Frame",nil,page)
    Scene:Bind(scene,header)
    header:SetPoint("TOP",page,"TOP",0,-(217+ROUTE_OFFSET)) header:SetHeight(28)
    local title=private.NewMenuCopy(page,"Live Preview",
        {kind="menu",size=20,flags="",fit="none",public=true},false)
    title:SetPoint("LEFT",header,"LEFT",34,0)
    title:SetHeight(28) title:SetWordWrap(false) title:SetJustifyV("MIDDLE")
    local band=private.DecorateMinimalHeader(title,title,false,"Live Preview")
    band:ClearAllPoints() band:SetPoint("TOP",page,"TOP",0,-(217+ROUTE_OFFSET))
    band.icon:ClearAllPoints() band.icon:SetPoint("RIGHT",title,"LEFT",-8,0)
    header.title,header.icon=title,band.icon
    page._previewHeader=header
    local scaleCaption=private.NewMenuCopy(page,"",
        {kind="menu",size=14,flags="",fit="none",public=true},false)
    scaleCaption:SetTextColor(.90,.84,.66,1)
    scaleCaption:SetJustifyH("LEFT") scaleCaption:SetWordWrap(false)
    scaleCaption:SetPoint("LEFT",title,"RIGHT",14,0)
    page._previewScaleCaption=scaleCaption
    local function Number(value,positive)
        assert(not issecretvalue(value)and type(value)=="number"and value==value
            and value<math.huge and(positive and value>0 or not positive and value>=0),
            "BlitzFramesTwo Beta: public raid preview geometry required")
        return value
    end
    local headerWanted=false
    Scene:AddMetrics(scene,function(_,Current)
        if not Current()or not headerWanted then return end
        Scene:ReadPublic(scene,title);Scene:ReadPublic(scene,scaleCaption)
        local width=title:GetUnboundedStringWidth()
        if not Current()then return end
        local captionWidth=scaleCaption:GetUnboundedStringWidth()
        if not Current()then return end
        width,captionWidth=math.ceil(Number(width,false))+2,math.ceil(Number(captionWidth,false))+2
        title:SetWidth(width);if not Current()then return end
        scaleCaption:SetWidth(captionWidth);if not Current()then return end
        local total=34+width+14+captionWidth
        header:SetWidth(total);if not Current()then return end
        band.rule:ClearAllPoints();if not Current()then return end
        band.rule:SetPoint("TOP",band,"TOP",0,-28);if not Current()then return end
        band.rule:SetWidth(math.max(390,total+32))
    end)

    local anchor=CreateFrame("Frame",nil,page)
    Scene:Bind(scene,anchor)
    anchor:SetSize(880,PREVIEW_HEIGHT) anchor:SetPoint("TOP",page,"TOP",0,-(277+ROUTE_OFFSET))
    anchor:Hide()
    local preview=samples:Create(anchor,4)
    assert(constructionCurrent(),"BlitzFramesTwo Beta: raid preview construction cancelled")
    preview.sizeProfile=profile
    preview.followLayout=true
    if venue=="dueling" then preview.settingsVenue="dueling";samples:SetCount(preview,1) end
    for _,row in ipairs(preview.rows)do row.frame:SetMouseClickEnabled(true)end
    local canvas=preview.canvas
    Scene:Bind(scene,canvas)
    canvas:SetPoint("TOP",anchor,"TOP",0,0)
    local operation,committed,admissionRequest
    local function Current(own)
        if operation~=own then return false end
        local active=private.IsUIPageActive(page)
        return active and operation==own
    end
    local function Retire(own,stop)
        if operation~=own then return false end
        committed=nil;preview.previewVisible=false;headerWanted=false
        local cancelled=false
        local function Attempt(callback)
            if operation~=own then return end
            callback()

        end
        Attempt(function()private.SetUIBranchActive(canvas,false,function()return operation==own end)end)
        Attempt(function()anchor:Hide()end)
        Attempt(function()Scene:Include(scene,title,false)end)
        Attempt(function()Scene:Include(scene,scaleCaption,false)end)
        Attempt(function()header:Hide()end)
        Attempt(function()title:Hide()end)
        Attempt(function()band:Hide()end)
        Attempt(function()scaleCaption:Hide()end)
        Attempt(function()
            if stop then
                local stopped=samples:Stop(preview)
                if operation~=own then return end
                assert(not issecretvalue(stopped)and type(stopped)=="boolean",
                    "BlitzFramesTwo Beta: raid preview stop result required")
                cancelled=not stopped
            else samples:SuspendText(preview)end
        end)

        return operation==own and not cancelled
    end
    local function Guard(own,callback)
        local a, b = callback()

        return a,b
    end
    local function CommittedCurrent(value)
        if committed~=value or not Current(value.operation)then return false end
        if preview._sampleLife~=value.life or preview._sampleOperation~=value.sampleOperation then
            Retire(value.operation,false)
            return false
        end
        return true
    end
    canvas._uiPreviewFit={width=880,height=PREVIEW_HEIGHT,
        measure=function()
            local value=committed
            assert(value,"BlitzFramesTwo Beta: committed raid preview geometry required")
            return Guard(value.operation,function()
                if not CommittedCurrent(value)then return end
                return value.width,value.height
            end)
        end,
        caption=function(_,ratio)
            local value=committed
            if not value then return end
            Guard(value.operation,function()
                if not CommittedCurrent(value)then return end
                Number(ratio,true)
                preview.liveRatio=ratio
                scaleCaption:SetText(ratio>=.995 and Locale:Resolve("1:1 Live Size")
                    or string.format(Locale:Resolve("%d%% of Live Size"),math.floor(ratio*100+.5)))
            end)
        end,
    }
    local function Refresh(_,sections,paths)
        local request,previous={},operation
        admissionRequest=request
        local function AdmissionCurrent()return admissionRequest==request and operation==previous end
        local admitted, resolved = (function()
            local active=private.IsUIPageActive(page)
            if not AdmissionCurrent()or not active then return false end

            local relevant=venues:Sections(sections)
            if not AdmissionCurrent()then return false end
            if not relevant and not(sections and sections["core.shared"])then return false end
            local selected=venues:Relevant(paths,venue)
            if not AdmissionCurrent()then return false end
            if selected and not next(selected)then return false end
            return true,selected
        end)()

        if not AdmissionCurrent()or not admitted then return false end
        paths=resolved
        local own={};operation=own;preview.refreshOperation=own
        return Guard(own,function()
            local entering=preview.previewVisible~=true
            private.SetUIBranchActive(canvas,false,function()return Current(own)end)
            if not Current(own)then return false end
            committed=nil
            local enabled=values["raidframes.common.enabled"]
            assert(not issecretvalue(enabled)and type(enabled)=="boolean",
                "BlitzFramesTwo Beta: public raid preview enable setting required")
            headerWanted=enabled
            Scene:Include(scene,title,enabled);if not Current(own)then return false end
            Scene:Include(scene,scaleCaption,enabled);if not Current(own)then return false end
            header:SetShown(enabled);if not Current(own)then return false end
            title:SetShown(enabled);if not Current(own)then return false end
            band:SetShown(enabled);if not Current(own)then return false end
            scaleCaption:SetShown(enabled);if not Current(own)then return false end
            if not enabled then return Retire(own,true)end
            local colours=samples:ColourChanges(paths)
            if not Current(own)then return false end
            local rendered
            if colours and not entering then rendered=samples:RefreshColours(preview,colours)
            else
                local geometry=samples:GeometryChanges(paths)
                if not Current(own)then return false end
                if geometry and not entering then rendered=samples:RefreshGeometry(preview,geometry)
                else rendered=samples:Refresh(preview)end
            end
            if not Current(own)then return false end
            assert(not issecretvalue(rendered)and type(rendered)=="boolean",
                "BlitzFramesTwo Beta: raid preview renderer result required")
            if not rendered then Retire(own,false);return false end
            local life,sampleOperation=preview._sampleLife,preview._sampleOperation
            assert(life and sampleOperation,"BlitzFramesTwo Beta: successful sample lifetime required")
            local width,height=canvas:GetSize()
            if not Current(own)then return false end
            if preview._sampleLife~=life or preview._sampleOperation~=sampleOperation then
                Retire(own,false);return false
            end
            width,height=Number(width,true),Number(height,true)
            local value={operation=own,life=life,sampleOperation=sampleOperation,width=width,height=height}
            committed=value
            preview.previewVisible=true
            canvas:Show();if not CommittedCurrent(value)then return false end
            anchor:Show();if not CommittedCurrent(value)then return false end
            private.SetUIBranchActive(canvas,true,function()return Current(own)end)
            return CommittedCurrent(value)
        end)
    end
    preview.Refresh=Refresh
    UI:OnDeactivate(page,function()
        local own={};admissionRequest=nil;operation=own;preview.refreshOperation=nil
        Retire(own,false)
    end,function(_,current)
        if current()then Refresh()end
    end)
    page._raidPreview=preview
    private.RegisterUIPreviewScale(canvas)
    -- Watch the page even while its optional preview is hidden.
    local watcher=CreateFrame("Frame",nil,page)
    Scene:Bind(scene,watcher)
    watcher:SetSize(1,1) watcher:SetPoint("TOPLEFT") watcher:EnableMouse(false)
    private.RegisterUIValueControl(watcher,Refresh)
    Refresh()
    UI:At(page,760,-804)
    local button=UI:TestModeButton(page,venue)
    button:ClearAllPoints()
    button:SetPoint("BOTTOM",page,"TOP",0,-850)
    page._testModeButton=button
end