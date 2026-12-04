-- Retained Dueling/Battlegrounds/Epic navigation, using the common pill art.
local _,private=...
local UI=private.facade.UI
local ROOT="Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\"
local specs={
    {"nameplates","Global Settings"},{"nameplates.auras","Auras"},
    {"nameplates.auras2","Dispels & Objectives"},
}
local function Route(venue,index)
    if venue=="dueling" then return "nameplates.dueling" end
    if venue=="epicBattleground" then
        local prefix="nameplates."..venue
        return index==1 and prefix or prefix.."."..({"","auras","auras2"})[index]
    end
    return specs[index][1]
end
function private.NameplatesRoute(pageID)
    if pageID=="nameplates.dueling" then return "dueling",1 end
    for _,venue in ipairs({"battleground","epicBattleground"}) do
        for index=1,#specs do if Route(venue,index)==pageID then return venue,index end end
    end
end
local function Requested(host)
    local venue,index=private.NameplatesRoute(private.pendingGUIOpen)
    return venue or host.venue or "battleground",index or host.selected or 1
end
function private.FirstEnabledUINameplatesPage()
    for _,venue in ipairs({"battleground","epicBattleground"}) do
        for index,spec in ipairs(specs) do if private.NameplatePageEnabled(spec[1],venue) then return Route(venue,index) end end
    end
    return "nameplates"
end
local function Navigation(panel,openTab,context)
    assert(type(context)=="table","BlitzFramesTwo Beta: explicit sheet construction context required")
    return private.NewUISheetNavigation(panel,context.home,context.current,
        function(host,scene,current,Copy,Bind)
    local function CanInput(frame)
        local state=host._navigationState
        if state.phase~="built"or not state.ready then return false end
        local active=private.IsUIPageActive(frame)
        return active and state.phase=="built"and state.ready
    end

    -- Keep natural centering until the section captions reach the venue pill.
    host:SetAllPoints(panel)
    host:SetFrameLevel(panel:GetFrameLevel()+50) host:EnableMouse(false)
    host._uiTargetsSheetPane,host._uiTargetsNavigation=true,true
    private.BuildMinimalNavigationScrim(host,#specs*192)
    host.buttons={}
    private.BuildUIVenueSelector(host,function(venue)
        if not CanInput(host)then return end
        local _,index=Requested(host)
        openTab(Route(venue,index))
    end,false)
    host.venueSelector:ClearAllPoints()
    host.venueSelector:SetPoint("TOPLEFT",panel,"TOPLEFT",2,10)
    host.line=private.NewUINavigationLine(host._navigationContent)
    host.tween=private.NewUITween(host,1,function(value)private.PaintUISubtabUnderline(host,value)end)
    host:HookScript("OnHide",function()private.SnapUITween(host.tween,host.tween.target)end)
    for index,spec in ipairs(specs) do
        local button=Bind(CreateFrame("Button",nil,host._navigationContent))
        button:SetSize(192,32) button:RegisterForClicks("LeftButtonDown") button._nameplatesNavRoute=spec[1]
        local visual=private.NewUIFeedbackVisual(button,192,32)
        local label=Copy(visual,spec[2],22,"single",function()return 240 end)
        label:SetPoint("TOP",visual,"TOP",0,0)
        label:SetWidth(240)
        label:SetWordWrap(false) label:SetJustifyH("CENTER") label:SetJustifyV("TOP") button._label=label
        local glow=visual:CreateTexture(nil,"BACKGROUND")
        glow:SetTexture(ROOT.."nav_glow.tga") glow:SetBlendMode("ADD")
        glow:SetSize(228,64) glow:SetPoint("CENTER")
        private.BindUIFeedbackPaint(button,function(state)glow:SetAlpha(state.look.glow)end)
        button.titleGlow=glow
        local selected=button:CreateTexture(nil,"BACKGROUND")
        selected:SetTexture(ROOT.."nav_glow.tga") selected:SetBlendMode("ADD") selected:SetSize(228,64)selected:SetPoint("CENTER",button,"CENTER")
        button.selectedGlow=selected
        local status=Copy(button,"Disabled",16,"single",function()return 140 end)
        status:SetWidth(140) status:SetJustifyH("CENTER") status:SetWordWrap(false) status:SetTextColor(.90,.84,.66,1)
        button._disabledCaption=status
        private.BindUIFeedbackColour(button,label,"GetTextColor","SetTextColor")
        local hovered,pressed=false,false
        function button:Paint()
            local venue=host.venue
            if venue==nil or venue=="dueling" then return end
            local enabled=private.NameplatePageEnabled(spec[1],venue)
            local active=host.selected==index selected:SetShown(active) selected:SetAlpha(enabled and .65 or .30) status:SetShown(not enabled)
            if button._statusShown~=(not enabled)then
                button._statusShown=not enabled;host:NavigationChanged()
            end
            if not enabled then label:SetTextColor(.38,.38,.38,.75)
            else label:SetTextColor((active and 1 or .80),(active and .80 or .81),(active and .44 or .82),1) end
            private.SetUIFeedback(button,hovered,pressed)
        end
        local function Rest()hovered,pressed=false,false button:Paint()end
        button:SetScript("OnClick",function()if not CanInput(button)then return end;local venue=Requested(host);openTab(Route(venue,index))end)
        button:SetScript("OnEnter",function()if CanInput(button)then hovered=true;button:Paint()end end)
        button:SetScript("OnLeave",Rest)button:SetScript("OnHide",Rest)
        button:SetScript("OnMouseDown",function(_,key)if key=="LeftButton"and CanInput(button)then pressed=true button:Paint()end end)
        button:SetScript("OnMouseUp",function(_,key)if key=="LeftButton"then pressed=false button:Paint()end end)
        UI:OnDeactivate(button,Rest)
        button:HookScript("OnDisable",function()Rest();private.ResetUIFeedback(button)end)
        private.RegisterUIValueControl(button,function(_,sections)
            if not sections or sections["nameplates.common"] or sections["nameplates.epicBattleground"] then button:Paint()end
        end)
        host.buttons[index]=button button:Paint()
    end
    host.layoutSubtabs=private.BindUICentredSubtabs(host,true)

        end,context.onState)
end

function private.SyncUINameplatesNavigation(page,silent)
    local host=page._nameplatesNavigation if not host then return end
    local venue,index=private.NameplatesRoute(page._uiNameplatesSheet) if not venue then return end
    local first=host.selected==nil
    local count=venue=="dueling" and 0 or #specs
    local countChanged=host.visibleButtonCount~=count
    host.visibleButtonCount=count
    host.venue,host.selected=venue,index host.line:SetShown(venue~="dueling")
    private.SetUIHomeVenue(venue)
    for ordinal,button in ipairs(host.buttons)do button:SetShown(ordinal<=count) button:Paint()end
    host.layoutSubtabs()
    if first or silent or countChanged then private.SnapUITween(host.tween,index)else private.SetUITween(host.tween,index,.25)end
    host.venueSelector:Paint(first or silent)
end
function private.ClearUINameplatesNavigation(panel)
    local host=panel and panel._nameplatesNavigation if not host then return end
    host.selected,host.venue=nil,nil host.line:Hide() private.SnapUITween(host.tween,host.tween.target)
    private.SetUIHomeVenue(nil)
    for _,button in ipairs(host.buttons)do button:Paint()end
    host.venueSelector:Paint(true)
end
function private.BuildUINameplatesSheet(page,openTab,panel,context)
    local navigation=panel._nameplatesNavigation
    if navigation==nil then
        local status
        navigation,status=Navigation(panel,openTab,context)
        if navigation==nil then return false,status end
        panel._nameplatesNavigation=navigation
    end
    page._nameplatesNavigation=navigation
    if page._nameplateVenue=="dueling" then return end
    local group=CreateFrame("Frame",nil,page)
    local Scene=private.MenuScene;local scene=Scene:Of(page);Scene:Bind(scene,group)
    group:SetPoint("TOP", page, "TOP", 0, -265) group:SetHeight(28)
    local title=private.NewMenuCopy(page,"Live Preview",{kind="menu",size=20,flags="",fit="none",public=true},true)
    title:SetPoint("LEFT", group, "LEFT", 34, 0)
    title:SetHeight(28) title:SetWordWrap(false) title:SetJustifyV("MIDDLE")
    title:SetNonSpaceWrap(false)
    local band = private.DecorateMinimalHeader(title,title,false,"Live Preview")
    band:ClearAllPoints() band:SetPoint("TOP", page, "TOP", 0, -265)
    band.icon:ClearAllPoints() band.icon:SetPoint("RIGHT", title, "LEFT", -8, 0)
    Scene:AddMetrics(scene,function(_,current)
        if not current()then return end
        local measured=title:GetUnboundedStringWidth()
        if not current()then return end
        assert(not issecretvalue(measured)and type(measured)=="number"and measured==measured
            and measured>=0 and measured<math.huge,"BlitzFramesTwo Beta: public preview header metric required")
        local width=math.ceil(measured)+2
        title:SetWidth(width);if not current()then return end
        group:SetWidth(width+34)
    end)
    group.title, group.icon = title, band.icon page._previewHeader = group
    group._nameplateSettingsVenue=page._nameplateVenue
    private.BindUIModuleControl(group, "nameplates", { title, band })
end
