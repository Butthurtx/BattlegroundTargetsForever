local _, private = ...
local UI,Settings,Locale = private.facade.UI,private.facade.Settings,private.facade.Locale
local COMPACT_SCALE = 2/3
local VENUE_ROW = 54
local COMPACT_WIDTH, COMPACT_HEIGHT, RAID_HEIGHT = 368*1.25,744+VENUE_ROW,550+VENUE_ROW
local COLUMN_WIDTH,ROW=288,42
local COLUMN_X=(COMPACT_WIDTH-COLUMN_WIDTH)/2
local RAID_ROW,PROFILE_PADDING,PROFILE_GAP=52,12,8
local DUEL_EXTRA=2*ROW+10 -- Battleground Targets Forever: duel banner rows
local DURATION = .25
local menuOwner

-- A bracket boundary updates an already-open editor; it never constructs
-- a menu or schedules idle work when the user is not viewing it.
function private.RefreshUIRaidSizeProfile()
    if menuOwner and menuOwner:IsVisible() then
        private.RefreshOptionControls({["raidframes.common"]=true},false)
    end
end

function private.AttachUITestPanel(home)
    menuOwner=home
    local fullWidth, fullHeight = home:GetWidth(), home:GetHeight()
    local state = {active=false,intent={},request={},presented=false}
    local Reconcile,Present,RetireGroups
    home._testPanel = state
    local Scene=private.MenuScene
    local function Bind(parent,frame)
        Scene:Bind(Scene:Of(parent),frame)
        return frame
    end
    local function Copy(parent,value,size,fit,width)
        local recipe={kind="menu",public=true,size=size,flags="",fit=fit,width=width}
        local label=private.NewMenuCopy(parent,value,recipe,true)
        label._miniRecipe=recipe
        local record=state._miniConstruction
        if record then
            local group=assert(record.byScene[Scene:Of(parent)],"BlitzFramesTwo Beta: explicit mini copy group required")
            group.labels[#group.labels+1]=label
        end
        label:SetWordWrap(fit=="wrap")
        return label
    end
    local function CanInput(frame)
        local intent=state.intent
        if not state.active or not state.aggregateReady or state.tween.value~=1 then return false end
        local active=private.IsUIPageActive(frame)
        return active and state.active and state.aggregateReady and state.intent==intent
    end
    local constructionFields={"body","backing","button","venueSelector","sections",
        "barHeading","raidHeading","barCaption","targetsComingSoon","barPanes","roleButtons",
        "raidOptions","raidProfilePill","raidProfileSelection","raidProfileSelectionTween",
        "raidProfileButtons","raidPanes","raidNotice","tabPill","tabSelection","tabTween",
        "tabs","RefreshControls","SelectMode","raidPane","raidProfileVenue","raidProfileSelectionButton"}
    local function FailConstruction(record,cause)
        if record.phase=="failed"then return end
        record.phase,record.error="failed",cause
        local function Clean(callback,...)
            callback(...)

        end
        for i=#record.groups,1,-1 do
            local entry=record.groups[i].entry
            if entry then Clean(entry.Dispose,entry)end
        end
        for i=#record.frames,1,-1 do Clean(record.frames[i].Hide,record.frames[i])end
        for _,key in ipairs(constructionFields)do state[key]=nil end
        state.active,state.intent,state.presented=false,{},false
        Clean(private.StopUITestResize,false)
        Clean(private.SnapUITween,state.tween,0)
        Clean(private.RetireSuiteTest)
    end
    local function Construct(record,callback)
        if record.phase=="failed"then error(record.error,0)end
        local building=record.phase=="building"
        local a, b = (function()
            local lease=Scene:CaptureLease(Scene:Of(home))
            local x,y=callback()
            if building then assert(lease(),"BlitzFramesTwo Beta: mini construction cancelled")
            elseif not lease()then return false,"cancelled"end
            return x,y
        end)()

        return a,b
    end

    -- UI chrome belongs to the account, independently of feature profiles.
    -- Normalised screen positions survive reloads and different UI scales.
    local function ValidPosition(position)
        return type(position)=="table" and type(position.x)=="number" and type(position.y)=="number"
            and position.x==position.x and position.y==position.y
            and math.abs(position.x)<math.huge and math.abs(position.y)<math.huge
    end
    local function Saved(key)
        local position=private.db.account.chrome[key]
        if ValidPosition(position) then return {x=position.x,y=position.y} end
    end
    state.fullPosition,state.miniPosition=Saved("menuPosition"),Saved("testPanelPosition")
    local function Current(check)return check==nil or check()end
    local function Screen(check)
        if not Current(check)then return end
        local width=UIParent:GetWidth();if not Current(check)then return end
        local height=UIParent:GetHeight();if not Current(check)then return end
        local scale=home:GetEffectiveScale();if not Current(check)then return end
        local parentScale=UIParent:GetEffectiveScale();if not Current(check)then return end
        local ratio=scale/parentScale
        if width>0 and height>0 and ratio>0 then return width,height,ratio end
    end
    local function ReadPosition(check)
        local width,height,ratio=Screen(check)
        if not Current(check)then return end
        local left=home:GetLeft();if not Current(check)then return end
        local top=home:GetTop();if not Current(check)then return end
        if width and left and top then return {x=left*ratio/width,y=top*ratio/height} end
    end
    local function Remember(mini,position)
        position=position or ReadPosition()
        if not ValidPosition(position) then return end
        local key=mini and "testPanelPosition" or "menuPosition"
        private.db.account.chrome[key]={x=position.x,y=position.y}
        if mini then state.miniPosition=position else state.fullPosition=position end
    end
    local function FullPosition(check)
        if not Current(check)then return end
        if not state.fullPosition then
            local width,height,ratio=Screen(check)
            if not Current(check)then return end
            local position=ReadPosition(check)
            if not Current(check)then return end
            state.fullPosition=position or (width and {x=(width-fullWidth*ratio)/(2*width),
                y=(height+fullHeight*ratio)/(2*height)}) or {x=0,y=1}
        end
        return state.fullPosition
    end
    local function MiniHeight()
        if state.mode=="raidframes" then return RAID_HEIGHT end
        return private.GetSuiteTestVenue()=="dueling" and COMPACT_HEIGHT+DUEL_EXTRA or COMPACT_HEIGHT
    end
    local function Corner(position,width,height,screenWidth,screenHeight,ratio)
        return math.max(0,math.min(position.x*screenWidth,math.max(0,screenWidth-width*ratio))),
            math.max(math.min(height*ratio,screenHeight),math.min(position.y*screenHeight,screenHeight))
    end
    local function Anchor(left,top,ratio,check)
        if not Current(check)then return end
        home:ClearAllPoints()
        if not Current(check)then return end
        home:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",left/ratio,top/ratio)
    end
    local function PositionAt(value,check)
        local width,height,ratio=Screen(check)
        if not width or not Current(check)then return end
        local full=FullPosition(check)
        if not Current(check)then return end
        local mini=state.miniPosition or full
        local fullX,fullY=Corner(full,fullWidth,fullHeight,width,height,ratio)
        local miniX,miniY=Corner(mini,COMPACT_WIDTH,MiniHeight(),width,height,ratio)
        Anchor(fullX+(miniX-fullX)*value,fullY+(miniY-fullY)*value,ratio,check)
    end
    local function PinTopLeft()
        home:StopMovingOrSizing()
        local position=ReadPosition()
        local width,height,ratio=Screen()
        if position and width then Anchor(position.x*width,position.y*height,ratio) end
    end

    local function Contents(shown)
        home:SetNavigationShown(shown)
    end

    local function HideOptions()
        local panel = state.options
        if panel and panel:GetParent()==home and panel:IsShown() then
            state.restoreOptions = true
            panel._uiTestModeFolded = true
            panel:Hide()
        end
    end

    local function Restore(request)
        request=request or state.request
        if state.request~=request then return end
        if state.active or state.tween.value~=0 or not state.contentsHidden then return end
        state.contentsHidden = nil
        if state.options then state.options._uiTestModeFolded = nil end
        Contents(true)
        if state.request~=request then return end
        if state.restoreOptions and home:IsVisible() and state.options
            and state.options:GetParent()==home then state.options:Show() end
        state.restoreOptions = nil
        private.RefreshUIPreviewScales()
        -- Battleground Targets Forever: return to the page of the venue and
        -- section that were being edited.
        local route = state.returnRoute
        state.returnRoute = nil
        if route and home:IsVisible() then UI:Open(route) end
    end

    local function FitBackdrop(check)
        if not Current(check)then return end
        -- The scenery is authored at 16:9. Fill a narrower control window
        -- by cropping its sides, preserving the image's proportions.
        local width=home:GetWidth();if not Current(check)then return end
        local height=home:GetHeight();if not Current(check)then return end
        local ratio=width/height
        local left,right,top,bottom=0,1,0,1
        if ratio<16/9 then
            local span=ratio/(16/9)
            left,right=(1-span)/2,(1+span)/2
        elseif ratio>16/9 then
            local span=(16/9)/ratio
            top,bottom=(1-span)/2,(1+span)/2
        end
        local function Fit(texture)
            if texture and Current(check)then texture:SetTexCoord(left,right,top,bottom)end
        end
        Fit(home.clearLandscape) Fit(home.landscape) Fit(home.backgroundFocus)
        for _,entry in pairs(home.destinationScenes) do Fit(entry.texture) end
    end

    local function Paint(value)
        local request,paint=state.request,{}
        state.paint=paint
        local function CurrentPaint()return state.request==request and state.paint==paint end
        local function Write(object,method,...)
            if not CurrentPaint()then return false end
            object[method](object,...)
            return CurrentPaint()
        end
        if not Write(home,"SetSize",value==1 and COMPACT_WIDTH or fullWidth+(COMPACT_WIDTH-fullWidth)*value,
            value==1 and MiniHeight()or fullHeight+(MiniHeight()-fullHeight)*value)then return end
        PositionAt(value,CurrentPaint)
        if not CurrentPaint()then return end
        FitBackdrop(CurrentPaint)
        if not CurrentPaint()then return end
        local closeScale = 1+(COMPACT_SCALE-1)*value
        if not Write(home.title,"SetScale",1-.32*value)then return end
        if not Write(home.close,"SetScale",closeScale)then return end
        if not Write(home.title,"ClearAllPoints")then return end
        if not Write(home.title,"SetPoint","TOPLEFT",home,"TOPLEFT",60-40*value,-62+46*value)then return end
        if not Write(home,"SetMiniBackdropVisible",value==1)then return end
        if state.backing then
            if not Write(state.backing,"SetShown",value>0)then return end
            if not Write(state.backing,"SetAlpha",value)then return end
        end
        if state.body then
            local record=state._miniConstruction
            if not Write(state.body,"SetScale",1)then return end
            for _,group in ipairs(record.groups)do
                if group~=record.body and not Write(group.frame,"SetAlpha",group.presented and 1 or 0)then return end
            end
            if not Write(state.body,"SetAlpha",state.presented and math.max(0,(value-.65)/.35)or 0)then return end
            if not Write(state.body,"SetShown",record.phase=="built"and(state.active or value>0))then return end
            if not Write(record.shield,"SetShown",not state.active or not state.aggregateReady or value~=1)then return end
        end
        if value==0 and not state.active and state.contentsHidden then
            UI:Defer("core.testPanel.restore",function()Restore(request)end)
        end
    end
    state.tween = private.NewUITween(home,0,Paint)

    local function Build()
        local existing=state._miniConstruction
        if existing then
            if existing.phase=="built"then return end
            if existing.phase=="failed"then error(existing.error,0)end
            error("BlitzFramesTwo Beta: reentrant mini construction",0)
        end
        local record={phase="building",groups={},frames={},byScene={},availability={}}
        state._miniConstruction=record
        local function Group(frame,parent)
            frame:Hide();frame:SetAlpha(0)
            record.frames[#record.frames+1]=frame
            local group={frame=frame,parentScene=Scene:Of(parent),parent=parent._miniGroup,ready=false,presented=false,labels={},included={}}
            frame._uiBranchInactive=true
            record.groups[#record.groups+1]=group
            group.entry=private.NewMenuEntry(frame,group.parentScene,function()end,false,{
                failed=function(current,cause)
                    if current()then FailConstruction(record,cause)end
                end,
                cold=function(current)
                    if not current()then return end
                    group.ready=false
                    if Present then Present(record)end
                end,
                ready=function(current)
                    if current()then group.ready=true;if Present then Present(record)end end
                end,
                depart=function(current)
                    if not current()then return end
                    group.ready,group.entered=false,false
                    private.SetUIBranchActive(frame,false,current)
                    if Present then Present(record)end
                end,
            })
            group.scene=group.entry.scene
            record.byScene[group.scene]=group
            frame._miniGroup=group
            return frame
        end
        return Construct(record,function()
        local backing=CreateFrame("Frame",nil,home,"BackdropTemplate")
        record.frames[#record.frames+1]=backing
        backing:SetAllPoints(home) backing:SetFrameLevel(home:GetFrameLevel())
        backing:EnableMouse(false)
        private.StyleUITestBackdrop(backing)
        backing:Hide() state.backing=backing
        local body=Group(CreateFrame("Frame",nil,home),home)
        record.body=body._miniGroup
        body:SetAllPoints(home) body:SetFrameLevel(home:GetFrameLevel()+10)
        body:EnableMouse(false) body._uiMinimalActions=true body:Hide()
        state.body=body
        local shield=Bind(body,CreateFrame("Button",nil,body))
        shield:SetAllPoints(body);shield:SetFrameLevel(body:GetFrameLevel()+1000)
        shield:EnableMouse(true);shield:EnableMouseWheel(true)
        shield:SetScript("OnMouseDown",function()end);shield:SetScript("OnMouseWheel",function()end)
        record.shield=shield
        UI:At(body,0,0)
        local button=UI:Button(body,"Close Size and Layout",function() if CanInput(state.button)then private.ToggleSuiteTest(nil,nil,"restore")end end,288,18)
        button:SetSize(288,44)
        button:ClearAllPoints() button:SetPoint("BOTTOM",body,"BOTTOM",0,16)
        state.button=button
        -- This fixed-width row keeps its fitted captions when mode changes
        -- resize the body vertically. It owns no mode-dependent membership.
        local venueHost=Group(CreateFrame("Frame",nil,body),body)
        venueHost:SetSize(410,44);venueHost:SetPoint("TOP",body,"TOP",0,-64)
        venueHost:EnableMouse(false)
        record.venueGroup=venueHost._miniGroup
        venueHost.venue=private.GetSuiteTestVenue()
        private.BuildUIVenueSelector(venueHost,function(venue)
            if CanInput(body)and private.SelectSuiteTestVenue(venue)then UI:PlaySound("TabSelect") end
        end,true)
        local venueSelector=venueHost.venueSelector
        venueSelector:ClearAllPoints()
        venueSelector:SetPoint("TOP",venueHost,"TOP",0,0)
        venueHost:Show()
        state.venueSelector=venueSelector
        local sections={}
        for _,key in ipairs({"targets","raidframes"}) do
            local section=Group(CreateFrame("Frame",nil,body),body)
            section:SetAllPoints(body) section:EnableMouse(false) section:Hide()
            sections[key]=section
        end
        state.sections=sections
        local bgSection,raidSection=sections.targets,sections.raidframes
        local function Heading(parent,text)
            local title=Copy(parent,text,20,"single",function()return COLUMN_WIDTH end)
            title:SetSize(COLUMN_WIDTH,27) title:SetPoint("TOPLEFT",parent,"TOPLEFT",COLUMN_X,-166-VENUE_ROW)
            title:SetJustifyH("LEFT") title:SetWordWrap(false)
            local band=private.DecorateMinimalHeader(title,title,false,text)
            band:SetSize(COLUMN_WIDTH,31) band.rule:SetSize(COLUMN_WIDTH,7.2)
            band.rule:ClearAllPoints() band.rule:SetPoint("TOPLEFT",band,"TOPLEFT",0,-24)
            if band.icon then
                band.icon:SetSize(22,22) band.icon:ClearAllPoints()
                band.icon:SetPoint("RIGHT",band,"TOPLEFT",-6,-10)
            end
            return title
        end
        state.barHeading=Heading(bgSection,"Bar Sizes")
        state.raidHeading=Heading(raidSection,"Raid Frame Sizes")
        local caption=Copy(bgSection,"Battlegrounds",11,"single",function()return COLUMN_WIDTH end)
        caption:SetSize(COLUMN_WIDTH,16) caption:SetPoint("TOPLEFT",bgSection,"TOPLEFT",COLUMN_X,-148-VENUE_ROW)
        caption:SetTextColor(.78,.77,.73,1) caption:SetWordWrap(false)
        state.barCaption=caption
        local placeholder=Group(CreateFrame("Frame",nil,body),body)
        placeholder:SetAllPoints(body);placeholder:EnableMouse(false)
        local comingSoon=Copy(placeholder,"TBD",24,"wrap",function()return COLUMN_WIDTH end)
        comingSoon:SetSize(COLUMN_WIDTH,70)
        comingSoon:SetPoint("TOPLEFT",placeholder,"TOPLEFT",COLUMN_X,-216-VENUE_ROW)
        comingSoon:SetJustifyH("CENTER") comingSoon:SetJustifyV("MIDDLE")
        placeholder:Hide() state.targetsComingSoon=comingSoon
        local function Percent(slider)
            slider._valueFormat,slider._valueMultiplier="%d%%",100
            slider:_refreshOptionValue() return slider
        end
        local function Pane(parent,y,height)
            local pane=Group(CreateFrame("Frame",nil,parent),parent)
            pane:SetSize(COLUMN_WIDTH,height) pane:SetPoint("TOPLEFT",parent,"TOPLEFT",COLUMN_X,y)
            pane._uiMinimalSliders,pane._uiCompactSliders=true,true
            pane:Hide() return pane
        end
        local function BindAvailability(parent,controls,inputs,readState,x,y)
            local note=Copy(parent,"",22,"wrap",function()return COLUMN_WIDTH end)
            note:SetSize(COLUMN_WIDTH,120) note:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y)
            note:SetTextColor(.90,.84,.66,1) note:SetWordWrap(true)
            note:SetJustifyH("CENTER") note:SetJustifyV("TOP")
            local current
            local function Refresh()
                local enabled,inherited=readState()
                local mode=not enabled and "disabled" or inherited and "inherited" or "editable"
                -- Desired availability remains authoritative even if a prior
                -- native Hide retired this group's lifecycle.
                controls:SetShown(mode=="editable")
                note:SetShown(mode~="editable")
                if current==mode then return end
                -- Refresh native input gates before hiding their group.
                -- Hiding cancels a held size edit through its existing OnHide.
                for _,control in ipairs(inputs) do
                    local rule=control._optionEnableRule
                    if rule then UI:EnableWhen(control,rule.conditions,rule.matchAny) end
                end
                controls:SetShown(mode=="editable")
                if mode=="disabled" then note:SetText(Locale:Resolve("Currently Disabled"))
                elseif mode=="inherited" then note:SetText(Locale:Resolve("Use Enemy Bar Settings Active")) end
                note:SetShown(mode~="editable")
                current=mode
                if record.phase=="built"and state.active then state.RefreshControls()end
            end
            local watcher=Bind(parent,CreateFrame("Frame",nil,parent)) watcher:SetSize(1,1) watcher:EnableMouse(false)
            private.RegisterUIValueControl(watcher,Refresh)
            record.availability[#record.availability+1]={parent=parent,refresh=Refresh}
            Refresh()
            return note
        end
        local bgPanes={} state.barPanes=bgPanes
        local function BarPane(venue,role)
            local id=venue.."."..role
            if bgPanes[id] then return bgPanes[id] end
            local pane=Pane(bgSection,-244-VENUE_ROW,venue=="dueling" and 420+DUEL_EXTRA or 420)
            local prefix="targets."..venue
            local controls=Group(CreateFrame("Frame",nil,pane),pane)
            controls:SetAllPoints(pane) controls:EnableMouse(false)
            controls._uiMinimalSliders,controls._uiCompactSliders=true,true
            pane.controls=controls
            local own={{path=prefix..".enabled",equals=true},{path=prefix.."."..role..".enabled",equals=true}}
            if role=="friendly" then own[#own+1]={path=prefix..".friendly.useEnemySettings",equals=false} end
            UI:Condition(controls,own)
            local function Path()
                return prefix.."."..role..".barGeometry"
            end
            local function Read()
                local path=Path() local geometry=private.GetDesiredSetting(path)
                return geometry.width,geometry.height,path
            end
            local function Write(width,height)
                if role=="friendly" and private.GetDesiredSetting(prefix..".friendly.useEnemySettings") then return end
                local path=Path() local geometry=private.CopyDesiredSetting(path)
                geometry.width,geometry.height=width,height
                local tx=Settings:Begin("targets","Test Mode size slider") tx:Set(path,geometry) tx:Commit()
            end
            UI:At(controls,0,0,COLUMN_WIDTH)
            pane.width=UI:TestSizeSlider(controls,"Bar Width",Read,Write,"width",100,400,5)
            UI:At(controls,0,-ROW,COLUMN_WIDTH)
            pane.height=UI:TestSizeSlider(controls,"Bar Height",Read,Write,"height",16,venue=="epicBattleground" and 70 or 100,1)
            UI:At(controls,0,-ROW*2,COLUMN_WIDTH)
            pane.spacing=UI:RecordSlider(controls,"Bar Spacing","targets",Path,"spacing",0,10,1)
            pane.textSizes={}
            local duel=venue=="dueling"
            local texts={{"Name Text Size","nameTextSize",6,20},{"Heading Text Size","headingTextSize",8,20}}
            if not duel then texts[3]={"Objective Text Size","objectiveTextSize",8,30} end
            for index,spec in ipairs(texts) do
                UI:At(controls,0,-ROW*(index+2),COLUMN_WIDTH)
                pane.textSizes[spec[2]]=UI:Slider(controls,spec[1],"targets",prefix.."."..role.."."..spec[2],spec[3],spec[4],1)
            end
            pane.objectiveOffsets={}
            if duel then
                -- Battleground Targets Forever: a duel has no objective; the
                -- class/CC icon gets its own size and position instead.
                for index,spec in ipairs({{"Class Icon Size","classIconSize",8,120},
                    {"Class Icon X Offset","classIconOffsetX",-300,300},{"Class Icon Y Offset","classIconOffsetY",-300,300}}) do
                    UI:At(controls,0,-ROW*(index+4),COLUMN_WIDTH)
                    pane.objectiveOffsets[spec[2]]=UI:Slider(controls,spec[1],"targets",prefix.."."..role.."."..spec[2],spec[3],spec[4],1)
                end
            else
            -- Battleground Targets Forever: move the objective icon, e.g. outside the bar.
            for index,spec in ipairs({{"Objective X Offset","objectiveOffsetX"},{"Objective Y Offset","objectiveOffsetY"}}) do
                UI:At(controls,0,-ROW*(index+5),COLUMN_WIDTH)
                pane.objectiveOffsets[spec[2]]=UI:Slider(controls,spec[1],"targets",prefix.."."..role.."."..spec[2],-200,200,1)
            end
            end
            if role=="enemy" then
                UI:Condition(controls,{{path=prefix..".enabled",equals=true},{path=prefix..".enemy.enabled",equals=true},
                    {path=prefix..".enemy.rangeMode",notEquals="off"}})
                UI:At(controls,0,-ROW*(duel and 8 or 9),COLUMN_WIDTH)
                pane.opacity=Percent(UI:Slider(controls,"Out of Range Opacity","targets",prefix..".enemy.rangeOpacity",0,1,.05))
                if duel then
                    -- The duel countdown and winner banner, previewed on screen.
                    UI:Condition(controls,own)
                    UI:At(controls,0,-ROW*9-10,COLUMN_WIDTH)
                    pane.bannerScale=Percent(UI:Slider(controls,"Banner Size","targets","targets.dueling.bannerScale",.5,2.5,.05))
                    for index,spec in ipairs({{"Banner X Offset","bannerOffsetX"},{"Banner Y Offset","bannerOffsetY"}}) do
                        UI:At(controls,0,-ROW*(9+index)-10,COLUMN_WIDTH)
                        UI:Slider(controls,spec[1],"targets","targets.dueling."..spec[2],-1200,1200,5)
                    end
                end
            end
            pane.notice=BindAvailability(pane,controls,controls._optionControls,function()
                return private.GetDesiredSetting(prefix..".enabled") and private.GetDesiredSetting(prefix.."."..role..".enabled"),
                    role=="friendly" and private.GetDesiredSetting(prefix..".friendly.useEnemySettings")
            end,0,-ROW)
            if role=="friendly" then pane.inheritNote=pane.notice end
            bgPanes[id]=pane return pane
        end
        local roleButtons={} state.roleButtons=roleButtons
        for index,role in ipairs({"enemy","friendly"}) do
            local tab=Bind(bgSection,CreateFrame("Button",nil,bgSection))
            tab:SetSize(136,20) tab:SetPoint("TOPLEFT",bgSection,"TOPLEFT",COLUMN_X+(index-1)*152,-208-VENUE_ROW)
            tab:RegisterForClicks("LeftButtonDown") local visual=private.NewUIFeedbackVisual(tab,136,20)
            local label=Copy(visual,role=="enemy"and"Enemy Bars"or"Friendly Bars",14,"single",function()return 136/1.05 end)
            label:SetAllPoints(visual) label:SetJustifyH("CENTER") label:SetJustifyV("MIDDLE") label:SetWordWrap(false)
            private.BindUIFeedbackColour(tab,label,"GetTextColor","SetTextColor")
            local glow=visual:CreateTexture(nil,"BACKGROUND")
            glow:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\nav_glow.tga")
            glow:SetAllPoints(visual)glow:SetBlendMode("ADD")
            private.BindUIFeedbackPaint(tab,function(feedback)glow:SetAlpha(feedback.look.glow)end)
            local hovered,pressed=false,false
            function tab:Paint()
                local selected=state.role==role
                label:SetTextColor(selected and 1 or .78,selected and .80 or .78,
                    selected and .44 or .76,1)
                private.SetUIFeedback(tab,hovered,pressed)
            end
            local function Rest() hovered,pressed=false,false tab:Paint() end
            tab:SetScript("OnEnter",function() if CanInput(tab)then hovered=true tab:Paint()end end)
            tab:SetScript("OnLeave",Rest) tab:HookScript("OnHide",Rest);UI:OnDeactivate(tab,Rest);tab:HookScript("OnDisable",function()Rest();private.ResetUIFeedback(tab)end)
            tab:SetScript("OnMouseDown",function(_,key) if key=="LeftButton"and CanInput(tab)then pressed=true tab:Paint() end end)
            tab:SetScript("OnMouseUp",function() pressed=false tab:Paint() end)
            tab:SetScript("OnClick",function()
                if not CanInput(tab)then return end
                private.StopUITestResize(false) state.role=role state.RefreshControls() UI:PlaySound("ButtonClick")
            end)
            roleButtons[role]=tab
        end
        local raidOptions=Group(CreateFrame("Frame",nil,raidSection),raidSection)
        raidOptions:SetAllPoints(raidSection) raidOptions:EnableMouse(false)
        state.raidOptions=raidOptions
        -- The outer capsule groups the choices; a shorter matching capsule
        -- marks the selected size. Three slices preserve the rounded ends.
        local profilePill=Bind(raidOptions,private.NewUIPill(raidOptions,COLUMN_WIDTH,38))
        profilePill:SetPoint("TOPLEFT",raidSection,"TOPLEFT",COLUMN_X,-210-VENUE_ROW)
        state.raidProfilePill=profilePill
        local selectionWidth=(COLUMN_WIDTH-2*PROFILE_PADDING-3*PROFILE_GAP)/4
        local profileSelection=Bind(profilePill,private.NewUIPill(profilePill,selectionWidth,38,true))
        profileSelection:Hide()
        state.raidProfileSelection=profileSelection
        local profileSlide=private.NewUITween(profileSelection,0,function(x)
            profileSelection:ClearAllPoints()
            profileSelection:SetPoint("CENTER",profilePill,"LEFT",x,0)
        end)
        state.raidProfileSelectionTween=profileSlide
        profileSelection:HookScript("OnHide",function()
            private.SnapUITween(profileSlide,profileSlide.target)
        end)
        local profileButtons={} state.raidProfileButtons=profileButtons
        local profileOrder={"eight","medium","large","epic","duel"}
        for index,spec in ipairs({{"eight","8"},{"medium","10"},{"large","15"},{"epic","40"},{"duel","1"}}) do
            local tab=Bind(profilePill,CreateFrame("Button",nil,profilePill))
            local width=(COLUMN_WIDTH-2*PROFILE_PADDING-2*PROFILE_GAP)/3
            tab:SetSize(width,24)
            tab:SetPoint("TOPLEFT",profilePill,"TOPLEFT",PROFILE_PADDING+(index-1)*(width+PROFILE_GAP),-7)
            tab:RegisterForClicks("LeftButtonDown") local visual=private.NewUIFeedbackVisual(tab,width,24)
            local label=Copy(visual,spec[2],15,"single",function()return tab:GetWidth()/1.05 end)
            label:SetAllPoints(visual) label:SetJustifyH("CENTER") label:SetJustifyV("MIDDLE")
            label:SetWordWrap(false)
            private.BindUIFeedbackColour(tab,label,"GetTextColor","SetTextColor")
            local glow=visual:CreateTexture(nil,"BACKGROUND")
            glow:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\nav_glow.tga")
            glow:SetAllPoints(visual)glow:SetBlendMode("ADD")
            private.BindUIFeedbackPaint(tab,function(feedback)glow:SetAlpha(feedback.look.glow)end)
            local hovered,pressed=false,false
            function tab:Paint()
                local selected=private.modules.raidframes.Layout:SizeProfile()==spec[1]
                label:SetTextColor(selected and 1 or .65,
                    selected and .80 or .67,
                    selected and .44 or .71,1)
                private.SetUIFeedback(tab,hovered,pressed)
            end
            local function Rest() hovered,pressed=false,false tab:Paint() end
            tab:SetScript("OnEnter",function() if CanInput(tab)then hovered=true tab:Paint()end end)
            tab:SetScript("OnLeave",Rest) tab:HookScript("OnHide",Rest);UI:OnDeactivate(tab,Rest);tab:HookScript("OnDisable",function()Rest();private.ResetUIFeedback(tab)end)
            tab:SetScript("OnMouseDown",function(_,key) if key=="LeftButton"and CanInput(tab)then pressed=true tab:Paint() end end)
            tab:SetScript("OnMouseUp",function() pressed=false tab:Paint() end)
            tab:SetScript("OnClick",function()
                if not CanInput(tab)then return end
                private.modules.raidframes.Layout:SelectTestProfile(spec[1])
                UI:PlaySound("ButtonClick")
            end)
            UI:EnableWhen(tab,{{path=private.modules.raidframes.Venues:Path("raidframes.common.enabled",
                private.modules.raidframes.Venues:ForProfile(spec[1])),equals=true}})
            tab._optionRegions={label}
            profileButtons[spec[1]]=tab
        end
        local venues=private.modules.raidframes.Venues
        local raidPanes={} state.raidPanes=raidPanes
        local raidInputs={}
        for _,venue in ipairs({"battleground","epicBattleground","dueling"}) do
            local raid=Pane(raidOptions,-274-VENUE_ROW,RAID_ROW*4)
            raid._raidVenue=venue
            raidPanes[venue]=raid
            UI:Condition(raid,{{path=venues:Path("raidframes.common.enabled",venue),equals=true}})
            local function RaidProfile()
                local layout=private.modules.raidframes.Layout
                local selected=layout:SizeProfile()
                if private.GetSuiteTestVenue()==venue and layout:TestProfileAllowed(selected) then return selected end
                return venues:UIProfile(venue)
            end
            local function RaidRead()
                local layout=private.modules.raidframes.Layout
                local profile=RaidProfile()
                local width,height=layout:Size(true,profile)
                return width,height,layout:SizeKey(profile)
            end
            local function RaidWrite(width,height) private.modules.raidframes.Layout:WriteSize(width,height,RaidProfile()) end
            UI:At(raid,0,0,COLUMN_WIDTH)
            raid.width=UI:TestSizeSlider(raid,"Width",RaidRead,RaidWrite,"width",60,200,1)
            UI:At(raid,0,-RAID_ROW,COLUMN_WIDTH)
            raid.height=UI:TestSizeSlider(raid,"Height",RaidRead,RaidWrite,"height",24,160,1)
            UI:At(raid,0,-RAID_ROW*2,COLUMN_WIDTH)
            raid.spacing=UI:Slider(raid,"Spacing","raidframes",venues:Path("raidframes.common.spacing",venue),0,20,1)
            UI:At(raid,0,-RAID_ROW*3,COLUMN_WIDTH)
            raid.opacity=Percent(UI:Slider(raid,"Out of Range Opacity","raidframes",venues:Path("raidframes.common.rangeOpacity",venue),0,1,.05))
            raid:Hide()
            for _,control in ipairs(raid._optionControls) do raidInputs[#raidInputs+1]=control end
        end
        for _,control in pairs(profileButtons) do raidInputs[#raidInputs+1]=control end
        state.raidNotice=BindAvailability(raidSection,raidOptions,raidInputs,function()
            return venues:Desired("raidframes.common.enabled",private.GetSuiteTestVenue())
        end,COLUMN_X,-286-VENUE_ROW)

        -- Shared capsule artwork surrounds the retained icons and labels.
        -- Only the inner selection moves; tab hover/click feedback stays put.
        local nav=Bind(body,CreateFrame("Frame",nil,body))
        nav:SetSize(COLUMN_WIDTH,64) nav:SetPoint("TOP",body,"TOP",0,-76-VENUE_ROW) nav:EnableMouse(false)
        state.tabs={}
        local outer=Bind(nav,private.NewUIPill(nav,COLUMN_WIDTH,64))
        outer:SetPoint("CENTER")
        local selectedPill=Bind(outer,private.NewUIPill(outer,112,64,true))
        selectedPill:Hide()
        local selection=private.NewUITween(selectedPill,1,function(value)
            selectedPill:ClearAllPoints()
            selectedPill:SetPoint("CENTER",nav,"TOPLEFT",68+(value-1)*152,-32)
        end)
        selectedPill:HookScript("OnHide",function()
            private.SnapUITween(selection,selection.target)
        end)
        local divider=outer:CreateTexture(nil,"ARTWORK")
        divider:SetColorTexture(.50,.55,.60,.65)
        divider:SetSize(1.2,36) divider:SetPoint("CENTER")
        divider:SetSnapToPixelGrid(false) divider:SetTexelSnappingBias(0)
        state.tabPill,state.tabSelection,state.tabTween=outer,selectedPill,selection
        for index,spec in ipairs({{"targets","Targets"},{"raidframes","Raid Frames"}}) do
            local tab=Bind(nav,CreateFrame("Button",nil,nav))
            tab:SetSize(136,64) tab:SetPoint("TOPLEFT",nav,"TOPLEFT",(index-1)*152,0)
            tab:SetFrameLevel(selectedPill:GetFrameLevel()+1)
            tab:RegisterForClicks("LeftButtonDown")
            local visual=private.NewUIFeedbackVisual(tab,136,64)
            local icon=visual:CreateTexture(nil,"ARTWORK")
            icon:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\nav_"..spec[1]..".tga")
            icon:SetSize(48,48) icon:SetPoint("TOP",visual,"TOP",0,0)
            icon:SetSnapToPixelGrid(false) icon:SetTexelSnappingBias(0)
            local label=Copy(visual,spec[2],14,"single",function()return 136/1.05 end)
            label:SetSize(136,20) label:SetPoint("TOP",visual,"TOP",0,-44)
            label:SetJustifyH("CENTER") label:SetWordWrap(false)
            private.BindUIFeedbackColour(tab,icon,"GetVertexColor","SetVertexColor")
            private.BindUIFeedbackColour(tab,label,"GetTextColor","SetTextColor")
            local glow=visual:CreateTexture(nil,"BACKGROUND")
            glow:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\nav_glow.tga")
            glow:SetAllPoints(visual)glow:SetBlendMode("ADD")
            private.BindUIFeedbackPaint(tab,function(feedback)glow:SetAlpha(feedback.look.glow)end)
            local hovered,pressed=false,false
            function tab:Paint()
                local selected=state.mode==spec[1]
                local r,g,b=selected and 1 or .65,selected and .80 or .67,
                    selected and .44 or .71
                icon:SetVertexColor(r,g,b,1) label:SetTextColor(r,g,b,1)
                private.SetUIFeedback(tab,hovered,pressed)
            end
            local function Rest() hovered,pressed=false,false tab:Paint() end
            tab:SetScript("OnEnter",function() if CanInput(tab)then hovered=true tab:Paint()end end)
            tab:SetScript("OnLeave",Rest) tab:HookScript("OnHide",Rest);UI:OnDeactivate(tab,Rest);tab:HookScript("OnDisable",function()Rest();private.ResetUIFeedback(tab)end)
            tab:SetScript("OnMouseDown",function(_,key) if key=="LeftButton"and CanInput(tab)then pressed=true tab:Paint()end end)
            tab:SetScript("OnMouseUp",function()pressed=false tab:Paint()end)
            tab:SetScript("OnClick",function() if not CanInput(tab)then return end;state.SelectMode(spec[1]);UI:PlaySound("TabSelect")end)
            state.tabs[spec[1]]=tab
        end
        local function RefreshNow()
            local venue=private.GetSuiteTestVenue()
            venueHost.venue=venue
            venueSelector:Paint()
            if false then
                state.raidPane=nil
                for _,pane in pairs(raidPanes) do pane:Hide() end
                for _,pane in pairs(bgPanes) do pane:Hide() end
                for _,section in pairs(sections) do section:Hide() end
                for _,tab in pairs(roleButtons) do tab:Hide() end
                for _,tab in pairs(profileButtons) do tab:Hide() end
                profilePill:Hide();profileSelection:Hide()
                caption:Hide();state.barHeading:Hide();state.raidHeading:Hide()
                placeholder:Show()
                state.raidProfileSelectionButton=nil
                state.raidProfileVenue=nil
                for _,tab in pairs(state.tabs) do tab:Paint() end
                local index=state.mode=="raidframes" and 2 or 1
                if state.active and selectedPill:IsVisible() then private.SetUITween(selection,index,.25)
                else private.SnapUITween(selection,index) end
                selectedPill:Show()
                return
            end
            placeholder:Hide();profilePill:Show();state.raidHeading:Show()
            state.raidPane=raidPanes[venue]
            for key,pane in pairs(raidPanes) do pane:SetShown(key==venue) end
            state.role="enemy" -- Battleground Targets Forever: no Friendly Bars.
            local selected=BarPane(venue,state.role)
            for _,pane in pairs(bgPanes) do pane:SetShown(pane==selected) end
            caption:Show();state.barHeading:Show()
            caption:SetText(Locale:Resolve(venue=="epicBattleground" and "Epic Battlegrounds"
                or venue=="dueling" and "Dueling" or "Battlegrounds"))
            for role,tab in pairs(roleButtons) do tab:SetShown(role=="enemy");tab:Paint() end
            local profileVenueChanged=state.raidProfileVenue~=venue
            if profileVenueChanged then
                state.raidProfileVenue=venue
                local count=venue=="battleground" and 3 or 1
                local width=(COLUMN_WIDTH-2*PROFILE_PADDING-(count-1)*PROFILE_GAP)/count
                local selectedWidth=count==3 and width or selectionWidth
                profileSelection:SetWidth(selectedWidth)
                profileSelection.art[2]:SetWidth(selectedWidth-profileSelection:GetHeight())
                local index=0
                for _,key in ipairs(profileOrder) do
                    local tab=profileButtons[key]
                    local shown=private.modules.raidframes.Layout:TestProfileAllowed(key)
                    if shown then
                        tab:SetWidth(width) tab._actionVisual:SetWidth(width)
                        tab:ClearAllPoints()
                        tab:SetPoint("TOPLEFT",profilePill,"TOPLEFT",PROFILE_PADDING+index*(width+PROFILE_GAP),-7)
                        tab._raidProfileCenter=PROFILE_PADDING+index*(width+PROFILE_GAP)+width/2
                        index=index+1
                    end
                    tab:SetShown(shown)
                end
            end
            local selected=profileButtons[private.modules.raidframes.Layout:SizeProfile()]
            if selected and selected:IsShown() then
                -- Visible size changes slide from the current position, including
                -- rapid reversals. Opening or changing venues settles immediately.
                if state.active and state.raidProfileSelectionButton and not profileVenueChanged
                    and profileSelection:IsVisible() then
                    private.SetUITween(profileSlide,selected._raidProfileCenter,.25)
                else private.SnapUITween(profileSlide,selected._raidProfileCenter) end
                state.raidProfileSelectionButton=selected
                profileSelection:Show()
            else
                profileSelection:Hide()
                state.raidProfileSelectionButton=nil
            end
            for _,tab in pairs(profileButtons) do if tab:IsShown() then tab:Paint() end end
            for key,section in pairs(sections) do section:SetShown(state.mode==key) end
            for _,tab in pairs(state.tabs) do tab:Paint() end
            local index=state.mode=="raidframes" and 2 or 1
            if state.active and selectedPill:IsVisible() then private.SetUITween(selection,index,.25)
            else private.SnapUITween(selection,index) end
            selectedPill:Show()
            for _,owner in ipairs(record.availability)do
                if owner.parent:IsVisible()then owner.refresh()end
            end
            -- The duel set is taller (banner rows): follow the venue's height.
            if state.active and state.tween.value==1 and not state.tween.started then Paint(1) end
        end
        function state.RefreshControls()
            if record.phase~="built"then return end
            if record.refreshing then record.refreshAgain=true;return end
            return Construct(record,function()
                record.refreshing=true
                repeat
                    record.refreshAgain=false
                    RefreshNow()
                    if state.active then Reconcile(record)end
                until not record.refreshAgain
                record.refreshing=false
                Present(record)
            end)
        end
        function state.SelectMode(mode)
            if state.mode~=mode then
                private.StopUITestResize(false)
                if state.active then PinTopLeft() end
            end
            state.mode=mode state.RefreshControls()
            if state.active then Paint(state.tween.value) end
        end
        local watcher=Bind(body,CreateFrame("Frame",nil,body)) watcher:SetSize(1,1) watcher:EnableMouse(false)
        private.RegisterUIValueControl(watcher,state.RefreshControls)
        record.phase="built"
        end)
    end

    local function MiniCurrent(record,intent)
        if record.phase~="built"or not state.active or state.intent~=intent then return false end
        local visible=home:IsVisible()
        return visible and record.phase=="built"and state.active and state.intent==intent
            and state.homeLease and state.homeLease()
    end
    RetireGroups=function(record)
        state.aggregateReady=false
        for _,group in ipairs(record.groups)do group.wanted=false;group.intent={}end

        for i=#record.groups,1,-1 do
            local group=record.groups[i];group.entered,group.ready=false,false
            group.entry.Depart(group.entry)

        end

    end
    Present=function(record)
        if record.phase~="built"or record.refreshing then return end
        if state.active then
            local ready=true
            for _,group in ipairs(record.groups)do
                -- Navigation stays painted while another content group fits.
                -- Snapshots survive inactive folding; input still needs all groups.
                group.presented=group.wanted==true and group.ready==true
                if group.wanted and not group.ready then ready=false end
            end
            state.aggregateReady=ready
            state.presented=record.body.presented
        end
        Paint(state.tween.value)
    end
    local function LabelShown(group,label)
        local node=label
        while node and node~=group.frame do
            if not node:IsShown()then return false end
            node=node:GetParent()
        end
        assert(node==group.frame,"BlitzFramesTwo Beta: mini label outside explicit group")
        return true
    end
    Reconcile=function(record)
        local intent=state.intent
        local function Current()return MiniCurrent(record,intent)end
        if not Current()then return end
        -- Declare the entire wanted cohort before any synchronous ready signal.
        for _,group in ipairs(record.groups)do
            local wanted=(group==record.body or group.parent and group.parent.wanted)
                and(group==record.body or group.frame:IsShown())
            group.wanted=wanted==true
        end
        for i=#record.groups,1,-1 do
            local group=record.groups[i]
            if not group.wanted and group.entered then
                group.intent={};group.entered,group.ready=false,false
                group.entry:Depart()
                if not Current()then return end
            end
        end
        for _,group in ipairs(record.groups)do
            local labels={}
            for _,label in ipairs(group.labels)do labels[#labels+1]=label end
            for _,control in ipairs(group.frame._optionControls or{})do
                control._uiInputGate=function()return CanInput(control)end
                for _,label in ipairs(control._optionRegions)do labels[#labels+1]=label end
            end
            if group==record.venueGroup then
                for _,button in ipairs(state.venueSelector.buttons)do labels[#labels+1]=button._label end
            end
            local membership={};local changed=false
            for _,label in ipairs(labels)do
                local included=group.wanted and LabelShown(group,label)
                membership[label]=included
                if group.included[label]~=included then changed=true end
            end
            if changed and group.entered then
                group.intent={};group.entered,group.ready=false,false
                group.entry:Depart()
                if not Current()then return end
            end
            for label,included in pairs(membership)do
                Scene:Include(group.scene,label,included)
                if not Current()then return end
            end
            group.included=membership
            if group.wanted and not group.entered then
                group.intent={};local entryIntent=group.intent
                local function EntryCurrent()return Current()and group.wanted and group.intent==entryIntent end
                group.entered=true
                if not group.entry:Prepare()or not EntryCurrent()then return end
                -- Native Show precedes logical arm. Pending work still sees the
                -- inactive flag until old cleanup has completed.
                group.frame:Show()
                if not EntryCurrent()then return end
                private.SetUIBranchActive(group.frame,true,EntryCurrent,function(armed)
                    if not armed()then return end
                    Construct(record,function()
                        local _,status,lease=group.entry:Show(false,function()end)
                        if not EntryCurrent()then return end
                        assert(lease and lease(),"BlitzFramesTwo Beta: mini entry superseded before activation")
                        group.entryLease=lease
                    end)
                end)
                if not Current()then return end
            end
        end
    end

    function home:SetTestModePanel(active,options,immediate,restoreOptions)
        -- GUI construction refreshes inactive presentation before draining the
        -- queued unfold restoration. That idempotent refresh still belongs to
        -- the same request; a transition, new panel or forced close supersedes it.
        local request=state.request
        if active or state.active or restoreOptions==false
            or options~=nil and options~=state.options then request={} end
        state.request=request
        local function CurrentRequest()return state.request==request end
        local construction=state._miniConstruction
        if active and construction and construction.phase=="failed"then error(construction.error,0)end
        state.options = options or state.options
        -- A forced close must not reveal options during the final unfold.
        if not active and restoreOptions==false then state.restoreOptions=nil end
        if not active and state.active and restoreOptions~=false then
            local venue,page=private.GetSuiteTestVenue(),private.GetUICurrentPage and private.GetUICurrentPage()
            local route
            if state.mode=="raidframes" then
                if not(page and page._uiRaidFramesSheet and page._raidVenue==venue)then
                    route=venue=="dueling"and"raidframes.dueling"or venue=="epicBattleground"
                        and"raidframes.epicBattleground"or"raidframes"
                end
            elseif not(page and page._uiTargetsSheet==venue)then
                route=venue=="dueling"and"targets.dueling"or venue=="epicBattleground"
                    and"targets.epicBattleground"or"targets"
            end
            state.returnRoute=route
        elseif active then state.returnRoute=nil end
        if state.active==active then
            -- Opening another route while testing can show the options again.
            -- Fold it back without replaying the resize or rebuilding controls.
            if active then
                HideOptions()
                FitBackdrop()
                if private.pendingUITestModeSection and state.SelectMode then
                    state.SelectMode(private.pendingUITestModeSection) private.pendingUITestModeSection=nil
                elseif state.RefreshControls then state.RefreshControls() end
                if not CurrentRequest()then return end
            end
            if immediate and state.tween.started then
                private.SnapUITween(state.tween,active and 1 or 0)
                if not active then Restore() end
            end
            return
        end
        -- Do not mistake an interrupted transition for a newly moved menu.
        -- Endpoints stay fixed when the direction reverses halfway through.
        if not state.tween.started then
            if state.active and state.tween.value==1 then Remember(true)
            elseif not state.active and state.tween.value==0 and not state.contentsHidden then Remember(false) end
        end
        PinTopLeft()
        if not CurrentRequest()then return end
        state.dragging=nil
        if active and not state.miniPosition then Remember(true,{x=FullPosition().x,y=FullPosition().y}) end
        state.active,state.intent = active,{}
        if active then
            state.homeLease=home._menuEntry:CaptureLease()
            state.mode=private.pendingUITestModeSection or (state.options and state.options._landscapeDestination=="raidframes" and "raidframes" or "targets")
            private.pendingUITestModeSection=nil
            Build()
            state.role=private.GetSuiteTestBarRole()
            state.RefreshControls()
            if not CurrentRequest()then return end
            -- A quick click during the menu entrance still keeps the full
            -- title visible. The original navigation is retained, then hidden.
            private.FinishUITween(home.navigationEntrance)
            if not CurrentRequest()then return end
            private.FinishUITween(home.entrance)
            if not CurrentRequest()then return end
            if home._utilityCatcher._menu then home._utilityCatcher._menu:Hide() end
            if not CurrentRequest()then return end
            HideOptions()
            if not CurrentRequest()then return end
            state.contentsHidden = true
            Contents(false)
            if not CurrentRequest()then return end
        elseif construction and construction.phase=="built"then
            RetireGroups(construction)
            if not CurrentRequest()then return end
        end
        if state.button then state.button:SetEnabled(active) end
        -- Combat/instance retirement and a hidden menu settle immediately.
        -- They never schedule a resize that could linger into gameplay.
        local session = private.environmentSession
        immediate = immediate or not home:IsVisible() or private.IsCombatLockedNow()
            or session and session.venue~="none"
        if not active and state.tween.value==0 then private.SnapUITween(state.tween,0)
        else private.SetUITween(state.tween,active and 1 or 0,immediate and 0 or DURATION) end
        if not active and not state.tween.started then Restore() end
    end

    function home:RefreshTestPanelPosition()
        if not home:IsShown() or state.dragging then return end
        PositionAt(state.tween.value)
    end
    -- Native dragging stays free of Lua frame polling. Save only its final
    -- position, then re-anchor without moving the other window's endpoint.
    home:SetScript("OnDragStart",function()
        if state.tween.started then
            private.SnapUITween(state.tween,state.active and 1 or 0)
            if not state.active then Restore() end
        end
        state.dragging=true
        home:StartMoving()
    end)
    home:SetScript("OnDragStop",function()
        home:StopMovingOrSizing()
        state.dragging=nil
        Remember(state.active)
        PositionAt(state.active and 1 or 0)
    end)
    home:HookScript("OnShow",function() home:RefreshTestPanelPosition() end)

    home:HookScript("OnHide",function()
        state.request={}
        -- Hiding the mini window retires its world test too, including
        -- callers that hide the home directly instead of using UI:Close.
        if state.dragging then Remember(state.active) state.dragging=nil end
        if not state.active and not state.tween.started and not state.contentsHidden then Remember(false) end
        if state.active then private.RetireSuiteTest() end
        if not state.active and not state.tween.started and not state.contentsHidden then return end
        if state.active or state.tween.started then PinTopLeft() end
        state.active,state.restoreOptions,state.intent = false,nil,{}
        local record=state._miniConstruction
        if record and record.phase=="built"then RetireGroups(record)end
        state.presented=false
        private.SnapUITween(state.tween,0)
        Restore()
    end)
end