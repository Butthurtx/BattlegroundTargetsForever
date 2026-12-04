local _, private = ...
local NAV_WIDTH = 192

local function TargetsRoute(venue)
    return venue=="dueling" and "targets.dueling" or venue == "epicBattleground" and "targets.epicBattleground" or "targets"
end

-- Mouse-down clicks can arrive before the deferred page switch. Preserve
-- the latest requested venue/role, including a second click in that frame.
local function RequestedNavigation(host)
    local route = private.pendingGUIOpen
    local queued = route == "targets" or route == "targets.epicBattleground" or route=="targets.dueling"
    if not queued then route = TargetsRoute(host.venue) end
    -- Battleground Targets Forever: Friendly Bars are gone; always enemy.
    return route, 1
end

-- Main-tab entry only; direct sub-tab requests remain authoritative. A60.
function private.FirstEnabledUITargetsPage()
    for index = 1, 3, 2 do
        local epic, role = index > 2, (index - 1) % 2 + 1
        local prefix = epic and "targets.epicBattleground" or "targets.battleground"
        if private.GetDesiredSetting(prefix .. ".enabled") and
            private.GetDesiredSetting(prefix .. (role == 1 and ".enemy.enabled" or ".friendly.enabled")) then
            return epic and "targets.epicBattleground" or "targets", role, true
        end
    end
    return "targets", 1, false
end

-- Mirror the left36-unit inset for the390-wide right column. Workshop A60.
function private.TargetsPanelX(x)
    return x == 1370 and (private.UI_HOME_LAYOUT.pageWidth - 36 - 390) or x
end

-- One retained two-role underline, outside independently fading venue pages.
function private.SyncUITargetsNavigation(page, silent)
    local host = page._targetsNavigation
    if not host then return end
    if not page._uiTargetsRole then return end
    -- Battleground Targets Forever: only Enemy Bars, centred.
    host.buttons[1]:Show() if host.buttons[2] then host.buttons[2]:Hide() end
    host.visibleButtonCount=1;host.layoutSubtabs()
    local index = 1
    local first = host.selected == nil
    host.page, host.selected, host.venue = page, index, page._uiTargetsSheet
    private.SetUIHomeVenue(host.venue)
    for _, button in ipairs(host.buttons) do button:Paint() end
    -- Dueling has no role subtab; venue motion keeps its own selected state.
    host.venueSelector:Paint(silent)
    host.line:Show()
    if first or silent or not host:IsVisible() then private.SnapUITween(host.tween, index)
    else private.SetUITween(host.tween, index, 0.25) end
end

function private.ClearUITargetsNavigation(panel)
    local host = panel and panel._targetsNavigation
    if not host then return end
    host.page, host.selected, host.venue = nil, nil, nil
    private.SetUIHomeVenue(nil)
    private.SnapUITween(host.tween, host.tween.target)
    host.line:Hide()
    for _, button in ipairs(host.buttons) do button:Paint() end
    host.venueSelector:Paint(true)
end

function private.SetUITargetsPresentation(panel, home, destination)
    assert(destination=="targets" or destination=="nameplates" or destination=="raidframes"
        or destination=="profiles" or destination=="keybindings",
        "BlitzBetaCore UI: explicit landscape destination is required")
    local targets = destination == "targets" or destination == "nameplates" or destination == "raidframes"
    if not targets then private.SetUIHomeVenue(nil) end
    panel._landscapeDestination = destination
    if not targets and not home._utilityDecor then
        home._utilityDecor = private.BuildMinimalTargetsDecor(home, true)
    end
    if home._utilityDecor then home._utilityDecor:SetShown(not targets) end
    if home._targetsDecor then home._targetsDecor:SetShown(targets) end
    if panel._targetsNavigation then panel._targetsNavigation:SetShown(destination == "targets") end
    if panel._nameplatesNavigation then panel._nameplatesNavigation:SetShown(destination == "nameplates") end
    if panel._raidframesNavigation then panel._raidframesNavigation:SetShown(destination == "raidframes") end
    if panel._targetsPresentation then return end
    panel._targetsPresentation = true
    panel:ClearAllPoints()
    panel:EnableMouse(false)
    local host = panel._pageHost
    host:ClearAllPoints()
    -- Only soft column feathers; Home owns the visible canvas.
    if not home._targetsDecor then
        home._targetsDecor = private.BuildMinimalTargetsDecor(home)
        local function Sync()
            local visible = panel._targetsPresentation == true and panel:IsShown()
            local columns = panel._landscapeDestination == "targets" or panel._landscapeDestination == "nameplates" or panel._landscapeDestination == "raidframes"
            home._targetsDecor:SetShown(visible and columns)
            if home._utilityDecor then home._utilityDecor:SetShown(visible and not columns) end
        end
        panel:HookScript("OnShow", Sync)
        panel:HookScript("OnHide", Sync)
    end
    home._targetsDecor:SetShown(panel:IsShown() and targets)
    panel:SetParent(home)
    panel:SetFrameLevel(home._targetsDecor:GetFrameLevel() + 3)
    panel:SetScale(1)
    local layout = private.UI_HOME_LAYOUT
    panel:SetSize(layout.pageWidth, layout.pageHeight)
    panel:SetPoint("TOPLEFT", home, "TOPLEFT", (layout.width-layout.pageWidth)/2, -layout.pageTop)
    panel:SetBackdropBorderColor(0, 0, 0, 0)
    host:SetAllPoints(panel)
end

local function Text(parent, value, size, x, y)
    local label=private.NewMenuCopy(parent,value,{kind="menu",size=size,flags="",fit="none",public=true},true)
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    return label
end

local function NavLine(parent)
    return private.NewUINavigationLine(parent)
end

-- Venue changes retain the current subtab. One shared capsule and a finite
-- selection slide present the existing routes without changing saved settings.
function private.BuildUIVenueSelector(host, onSelect, compact, choices)
    local Scene=private.MenuScene
    local scene=Scene:Of(host)
    local lease=Scene:CaptureLease(scene)
    assert(not issecretvalue(compact)and type(compact)=="boolean"
        and not issecretvalue(onSelect)and type(onSelect)=="function",
        "BlitzFramesTwo Beta: explicit venue selector policy required")
    local visible=host:IsVisible()
    assert(not issecretvalue(visible)and visible==false,
        "BlitzFramesTwo Beta: venue selector must be built under a hidden owner")
    assert(host._venueSelectorConstruction==nil and host.venueSelector==nil,
        "BlitzFramesTwo Beta: venue selector already constructed or failed")
    local owner={scene=scene,status="building",labels={}}
    host._venueSelectorConstruction=owner
    local selector
    do (function()
    assert(not issecretvalue(choices)and(choices==nil or type(choices)=="table"),
        "BlitzFramesTwo Beta: public authored venue choices required")
    local specs=choices or {
        { "Dueling", "dueling" },
        { "Battlegrounds", "battleground" },
        { "Epic Battlegrounds", "epicBattleground" },
    }
    assert(not issecretvalue(specs)and type(specs)=="table"and getmetatable(specs)==nil
        and #specs>=1 and #specs<=3,"BlitzFramesTwo Beta: authored venue choices required")
    local seen,count={},0
    for key in pairs(specs)do
        assert(not issecretvalue(key)and type(key)=="number"and key%1==0 and key>=1 and key<=#specs,
            "BlitzFramesTwo Beta: dense venue choice list required")
        count=count+1
    end
    assert(count==#specs,"BlitzFramesTwo Beta: dense venue choice list required")
    for _,spec in ipairs(specs)do
        assert(not issecretvalue(spec)and type(spec)=="table"and getmetatable(spec)==nil
            and not issecretvalue(spec[1])and type(spec[1])=="string"
            and not issecretvalue(spec[2])and type(spec[2])=="string"
            and not seen[spec[2]],"BlitzFramesTwo Beta: unique public venue choices required")
        seen[spec[2]]=true
    end
    local function Bind(frame)Scene:Bind(scene,frame)return frame end
    local width,height=compact and 410 or 440,compact and 44 or 52
    local slotWidth=width/#specs
    selector=Bind(CreateFrame("Frame",nil,host))
    selector:SetSize(width,height)
    -- Keep the existing row centre at sixteen units below the navigation top.
    selector:SetPoint("TOPLEFT", host, "TOPLEFT", 2, 10)
    selector:EnableMouse(false)
    selector.buttons = {}
    local outer=Bind(private.NewUIPill(selector,width,height))
    outer:SetPoint("CENTER") selector.outer=outer
    local selection=Bind(private.NewUIPill(outer,slotWidth-24,height,true))
    selection:Hide() selector.selection=selection
    local slide=private.NewUITween(selection,slotWidth/2,function(x)
        selection:ClearAllPoints()
        selection:SetPoint("CENTER",selector,"LEFT",x,0)
    end)
    selector.tween=slide
    selector.dividers={}
    for index=1,#specs-1 do
        local divider=selector:CreateTexture(nil,"ARTWORK")
        divider:SetColorTexture(.50,.55,.60,.65)
        divider:SetSize(1.2,24)
        divider:SetPoint("CENTER",selector,"LEFT",index*slotWidth,0)
        divider:SetSnapToPixelGrid(false) divider:SetTexelSnappingBias(0)
        selector.dividers[index]=divider
    end
    for index, spec in ipairs(specs) do
        local venue = spec[2]
        local pill=Bind(CreateFrame("Button",nil,selector))
        pill:SetSize(slotWidth,height)
        pill:SetPoint("LEFT",selector,"LEFT",(index-1)*slotWidth,0)
        -- All text/feedback stays above the shared moving artwork.
        pill:SetFrameLevel(selection:GetFrameLevel()+1)
        pill:EnableMouse(true) pill:RegisterForClicks("LeftButtonDown")
        pill:SetEnabled(true)
        pill._targetsVenue = venue
        local visual=private.NewUIFeedbackVisual(pill,slotWidth,height)
        visual:SetFrameLevel(pill:GetFrameLevel()+1)
        assert(lease(),"BlitzFramesTwo Beta: venue selector construction cancelled")
        local label=private.NewMenuCopy(visual,spec[1],{kind="menu",public=true,flags="",
            size=compact and 13 or #specs==2 and 18 or 14,fit="single",minSize=compact and 8 or nil,
            width=function()return(slotWidth-24)/1.06 end},true)
        owner.labels[#owner.labels+1]=label
        label:SetSize(slotWidth-24,height-12) label:SetPoint("CENTER")
        label:SetWordWrap(false) label:SetJustifyH("CENTER") label:SetJustifyV("MIDDLE")
        local glow = visual:CreateTexture(nil, "BACKGROUND")
        glow:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\nav_glow.tga")
        glow:SetBlendMode("ADD")
        glow:SetPoint("TOPLEFT", visual, "TOPLEFT", -12, 12)
        glow:SetPoint("BOTTOMRIGHT", visual, "BOTTOMRIGHT", 12, -12)
        private.BindUIFeedbackPaint(pill,function(state)glow:SetAlpha(state.look.glow)end)
        private.BindUIFeedbackColour(pill,label,"GetTextColor","SetTextColor")
        local hovered, pressed = false, false
        function pill:Paint()
            local active = host.venue == venue
            self._venueActive=active
            glow:SetAlpha(pill._feedback.look.glow)
            local r, g, b = active and 1 or .68, active and .80 or .69, active and .44 or .71
            if not self:IsEnabled() then r,g,b=.38,.40,.43 end
            label:SetTextColor(r, g, b, 1)
            private.SetUIFeedback(self, hovered, pressed)
        end
        local function Rest() hovered, pressed = false, false pill:Paint() end
        pill:SetScript("OnEnter", function() if pill:IsEnabled() then hovered = true pill:Paint() end end)
        pill:SetScript("OnLeave", Rest)
        pill:SetScript("OnMouseDown", function(_, button)
            if button == "LeftButton" and pill:IsEnabled() then pressed = true pill:Paint() end
        end)
        pill:SetScript("OnMouseUp", function(_, button)
            if button == "LeftButton" then pressed = false pill:Paint() end
        end)
        pill:HookScript("OnHide", Rest)
        pill:HookScript("OnDisable",function()Rest();private.ResetUIFeedback(pill)end)
        pill:SetScript("OnClick", function()
            if not pill:IsEnabled() or not private.IsUIPageActive(pill) then return end
            onSelect(venue)
        end)
        pill._resetResizeFeedback = Rest
        pill._label,pill.glow=label,glow
        selector.buttons[index] = pill
        pill:Paint()
    end
    function selector:Paint(silent)
        local index
        for ordinal,spec in ipairs(specs) do
            if host.venue==spec[2] then index=ordinal break end
        end
        if index then
            local target=(index-.5)*slotWidth
            if self.selected and not silent and selection:IsVisible() then
                private.SetUITween(slide,target,.25)
            else private.SnapUITween(slide,target) end
            self.selected=host.venue
            selection:Show()
        else
            private.SnapUITween(slide,slide.target)
            selection:Hide() self.selected=nil
        end
        for _,button in ipairs(self.buttons) do button:Paint() end
    end
    selector:HookScript("OnHide",function() private.SnapUITween(slide,slide.target) end)
    selector:HookScript("OnShow",function() selector:Paint(true) end)
    selector:Paint(true)
    assert(lease(),"BlitzFramesTwo Beta: venue selector construction cancelled")
    end)() end

    owner.status="built"
    host.venueSelector=selector
    return selector
end

local function BuildNavigation(panel,openTab,context)
    assert(type(context)=="table","BlitzFramesTwo Beta: explicit sheet construction context required")
    return private.NewUISheetNavigation(panel,context.home,context.current,
        function(host,scene,current,Copy,Bind)
    local function CanInput(frame)
        local state=host._navigationState
        if state.phase~="built"or not state.ready then return false end
        local active=private.IsUIPageActive(frame)
        return active and state.phase=="built"and state.ready
    end
    local UI = private.facade.UI

    host:SetAllPoints(panel)
    host:SetFrameLevel(panel:GetFrameLevel() + 50)
    host:EnableMouse(false)
    host._uiTargetsSheetPane = true -- Reuse settings/style ownership, no extra route.
    host._uiTargetsNavigation = true
    private.BuildMinimalNavigationScrim(host, 2 * NAV_WIDTH)
    host.buttons, host.switches = {}, {}

    private.BuildUIVenueSelector(host,function(venue)
        if not CanInput(host)then return end
        local _,role=RequestedNavigation(host)
        local current=openTab(TargetsRoute(venue))
        if current and current()then private.pendingGUITargetsRole=role end
    end,false)
    local line = NavLine(host._navigationContent)
    host.line = line
    line:Hide()
    host.tween = private.NewUITween(host, 1, function(value)
        private.PaintUISubtabUnderline(host, value)
    end)
    host:HookScript("OnHide", function() private.SnapUITween(host.tween, host.tween.target) end)
    for index = 1, 2 do
        local role = index
        local button = Bind(CreateFrame("Button",nil,host._navigationContent))
        button:SetSize(NAV_WIDTH, 32)
        button:RegisterForClicks("LeftButtonDown")
        button._targetsNavIndex, button._targetsNavRole = index, role
        local visual = private.NewUIFeedbackVisual(button,NAV_WIDTH,32)
        local label = Copy(visual,role==1 and"Enemy Bars"or"Friendly Bars",22,"single",function()return 240 end)
        label:SetWidth(240)
        label:SetPoint("TOP", visual, "TOP", 0, 0)
        label:SetWordWrap(false) label:SetJustifyH("CENTER")
        label:SetJustifyV("TOP")
        local glow = visual:CreateTexture(nil, "BACKGROUND")
        glow:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\nav_glow.tga")
        glow:SetBlendMode("ADD")
        glow:SetSize(NAV_WIDTH + 36, 64) glow:SetPoint("CENTER", visual, "CENTER", 0, 0)
        private.BindUIFeedbackPaint(button,function(state)
            glow:SetAlpha(state.look.glow) glow:SetShown(state.look.glow>0)
        end)

        button.titleGlow = glow
        -- Persistent selection is distinct from transient pointer feedback. A60.
        local selectedGlow = button:CreateTexture(nil, "BACKGROUND")
        selectedGlow:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\nav_glow.tga")
        selectedGlow:SetBlendMode("ADD") selectedGlow:SetSize(NAV_WIDTH+36,64)selectedGlow:SetPoint("CENTER",button,"CENTER")
        button.selectedGlow = selectedGlow
        button._label = label
        local status = Copy(button,"Disabled",16,"single",function()return 140 end)
        status:SetWidth(140) status:SetJustifyH("CENTER") status:SetWordWrap(false)
        status:SetTextColor(.90, .84, .66, 1)
        button._disabledCaption = status
        private.BindUIFeedbackColour(button,label,"GetTextColor","SetTextColor")
        local hovered, pressed = false, false
        function button:Paint()
            if host.venue==nil then return end
            local active = host.selected == index
            local prefix = "targets." .. (host.venue or "battleground")
            self._targetsNavRoute = TargetsRoute(host.venue)
            self._targetsActive = active
            local enabled = private.GetDesiredSetting(prefix .. ".enabled") == true
                and private.GetDesiredSetting(prefix .. (role == 1 and ".enemy.enabled" or ".friendly.enabled")) == true
            selectedGlow:SetShown(active)
            selectedGlow:SetAlpha(enabled and 0.65 or 0.30)
            status:SetShown(not enabled)
            if self._statusShown~=(not enabled)then
                self._statusShown=not enabled;host:NavigationChanged()
            end
            if not enabled then
                -- Disabled frames remain navigable; underline still marks the page. A60.
                label:SetTextColor(0.38, 0.38, 0.38, 0.75)
            else
                label:SetTextColor((active and 1 or .80),(active and .80 or .81),(active and .44 or .82),1)
            end
            private.SetUIFeedback(self, hovered, pressed)
        end
        local function Release() hovered, pressed = false, false button:Paint() end
        button:SetScript("OnEnter", function()if CanInput(button)then hovered=true;button:Paint()end end)
        button:SetScript("OnLeave", Release) button:SetScript("OnHide", Release)
        button:SetScript("OnMouseDown", function(_, mouseButton)
            if mouseButton=="LeftButton"and button:IsEnabled()and CanInput(button) then pressed = true button:Paint() end
        end)
        button:SetScript("OnMouseUp", function(_, mouseButton)
            if mouseButton == "LeftButton" then pressed = false button:Paint() end
        end)
        UI:OnDeactivate(button, Release)
        button:HookScript("OnDisable",function()Release();private.ResetUIFeedback(button)end)
        button:SetScript("OnClick", function()
            if not CanInput(button)then return end
            local route = RequestedNavigation(host)
            local current=openTab(route)
            -- The route and role belong to the same exact queued request.
            if current and current()then private.pendingGUITargetsRole=role end
        end)
        private.RegisterUIValueControl(button, function(_, sections)
            local prefix = "targets." .. (host.venue or "battleground")
            if not sections or sections[prefix] then button:Paint() end
        end)
        button:Paint()
        host.buttons[index] = button
    end
    host.layoutSubtabs=private.BindUICentredSubtabs(host,false)

        end,context.onState)
end

-- The Live Preview header's line on each pane (the preview's size caption
-- sits on it too, UI/VenueMedia.lua).
private.LIVE_PREVIEW_HEADER = { top = -60, height = 28 }

function private.BuildUITargetsSheet(page,openTab,panel,context)
    -- Navigation is retained; each page constructs its own Enable Bars header.
    local navigation=panel._targetsNavigation
    if navigation==nil then
        local status
        navigation,status=BuildNavigation(panel,openTab,context)
        if navigation==nil then return false,status end
        panel._targetsNavigation=navigation
    end
    page._targetsNavigation=navigation
    for index, pane in ipairs(page._venuePanes) do
        local sheet=page._uiTargetsSheet
        local normal=sheet=="battleground"or sheet=="epicBattleground"
        if normal then
            local role=index==1 and "enemy"or"friendly"
            private.NewUITargetsLayoutSelector(pane,false,role,function()return sheet,pane end,sheet)
        end
        local header = normal and {top=-170,height=28}or private.LIVE_PREVIEW_HEADER
        local group=CreateFrame("Frame",nil,pane)
        local Scene=private.MenuScene;local scene=Scene:Of(pane);Scene:Bind(scene,group)
        group:SetPoint("TOP", pane, "TOP", 0, header.top)
        group:SetHeight(header.height)
        local title = Text(pane, "Live Preview", 20, 0, 0)
        title:SetWordWrap(false)
        title:SetNonSpaceWrap(false)
        title:SetHeight(28) title:SetJustifyV("MIDDLE")
        local band = private.DecorateMinimalHeader(title,title,false,"Live Preview")
        title:ClearAllPoints()
        title:SetPoint("LEFT", group, "LEFT", 34, 0)
        band:ClearAllPoints()
        band:SetPoint("TOP", pane, "TOP", 0, header.top)
        band.icon:ClearAllPoints()
        band.icon:SetPoint("RIGHT", title, "LEFT", -8, 0)
        -- Measure the whole glyph/gap/text group, never the label alone. A60.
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
        group.title, group.icon = title, band.icon
        pane._previewHeader = group
        private.BindUIModuleControl(group, "targets", { title, band })
    end
end

function private.BuildUIDuelingPlaceholder(page)
    private.facade.UI:Condition(page,nil)
    local text=private.NewMenuCopy(page,"TBD",{kind="menu",size=30,flags="",fit="none",public=true},true)
    text:SetSize(640,80);text:SetPoint("TOP",page,"TOP",0,-250)
    text:SetJustifyH("CENTER");text:SetJustifyV("MIDDLE")
    page._duelingPlaceholder=text
end