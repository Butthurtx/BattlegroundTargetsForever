-- Three navigable pages with centred section titles.
local _, private = ...
local UI = private.facade.UI
local ROOT = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\"
local WIDTH = 192
local SPECS = {
    { "raidframes", "Global Settings" },
    { "raidframes.auras", "Buffs" },
    { "raidframes.objectives", "Debuffs & Objectives" },
}

local function Route(venue,index)
    if venue=="dueling" then
        return index==1 and "raidframes.dueling" or "raidframes.dueling."..(index==2 and "auras" or "objectives")
    end
    if venue=="epicBattleground" then
        return index==1 and "raidframes.epicBattleground" or "raidframes.epicBattleground."..(index==2 and "auras" or "objectives")
    end
    return SPECS[index][1]
end
function private.RaidFramesRoute(pageID)
    for _,venue in ipairs({"battleground","epicBattleground","dueling"}) do
        for index=1,#SPECS do if Route(venue,index)==pageID then return venue,index end end
    end
end
local function Requested(host)
    local venue,index=private.RaidFramesRoute(private.pendingGUIOpen)
    return venue or host.venue or "battleground",index or host.selected or 1
end
function private.FirstEnabledUIRaidFramesPage()
    for _,venue in ipairs({"battleground","epicBattleground"}) do
        for index,spec in ipairs(SPECS) do
            if private.RaidFramePageEnabled(spec[1],venue) then return Route(venue,index) end
        end
    end
    return "raidframes"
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

    host:SetAllPoints(panel) host:SetFrameLevel(panel:GetFrameLevel() + 50)
    host:EnableMouse(false)
    host._uiTargetsSheetPane, host._uiTargetsNavigation = true, true
    private.BuildMinimalNavigationScrim(host, #SPECS * WIDTH)
    host.buttons = {}
    private.BuildUIVenueSelector(host,function(venue)
        if not CanInput(host)then return end
        local _,index=Requested(host)
        openTab(Route(venue,index))
    end,false)

    host.line = private.NewUINavigationLine(host._navigationContent)
    host.tween = private.NewUITween(host, 1, function(value)
        private.PaintUISubtabUnderline(host, value)
    end)
    host:HookScript("OnHide", function() private.SnapUITween(host.tween, host.tween.target) end)
    for index, spec in ipairs(SPECS) do
        local button = Bind(CreateFrame("Button",nil,host._navigationContent))
        button:SetSize(WIDTH, 32)
        button:RegisterForClicks("LeftButtonDown")
        button._raidframesNavRoute = spec[1]
        local visual=private.NewUIFeedbackVisual(button,WIDTH,32)
        local label = Copy(visual,spec[2],22,"none")
        label:SetPoint("TOP", visual, "TOP", 0, 0)
        label:SetWordWrap(false) label:SetJustifyH("CENTER")
        label:SetJustifyV("TOP")
        button._label = label
        local glow = visual:CreateTexture(nil, "BACKGROUND")
        glow:SetTexture(ROOT .. "nav_glow.tga") glow:SetBlendMode("ADD")
        glow:SetSize(WIDTH + 36, 64) glow:SetPoint("CENTER")
        private.BindUIFeedbackPaint(button,function(state) glow:SetAlpha(state.look.glow) end)

        button.titleGlow = glow
        local selected = button:CreateTexture(nil, "BACKGROUND")
        selected:SetTexture(ROOT .. "nav_glow.tga") selected:SetBlendMode("ADD")
        selected:SetSize(WIDTH+36,64)selected:SetPoint("CENTER",button,"CENTER")
        local status = Copy(button,"Disabled",16,"single",function()return 140 end)
        status:SetWidth(140) status:SetJustifyH("CENTER") status:SetWordWrap(false)
        status:SetTextColor(.90, .84, .66, 1)
        button._disabledCaption = status
        private.BindUIFeedbackColour(button,label,"GetTextColor","SetTextColor")
        local hovered, pressed = false, false
        local captionSource=spec[2]
        function button:Paint()
            if host.venue==nil then return end
            local source=host.venue~="battleground" and index==3 and "Debuffs" or spec[2]
            if captionSource~=source then captionSource=source;label:SetText(private.facade.Locale:Resolve(source))end
            local enabled = private.RaidFramePageEnabled(spec[1],host.venue or "battleground")
            local active = host.selected == index
            selected:SetShown(active)
            selected:SetAlpha(enabled and .65 or .30)
            status:SetShown(not enabled)
            if self._statusShown~=(not enabled)then
                self._statusShown=not enabled;host:NavigationChanged()
            end
            if not enabled then
                label:SetTextColor(.38, .38, .38, .75)
            else
                label:SetTextColor((active and 1 or .80),(active and .80 or .81),(active and .44 or .82),1)
            end
            private.SetUIFeedback(self, hovered, pressed)
        end
        private.RegisterUIValueControl(button, function(_, sections)
            if private.modules.raidframes.Venues:Sections(sections) then button:Paint() end
        end)
        button:SetScript("OnClick",function()
            if not CanInput(button)then return end
            local venue=Requested(host)
            openTab(Route(venue,index))
        end)
        button:SetScript("OnEnter", function()if CanInput(button)then hovered=true;button:Paint()end end)
        local function Release() hovered, pressed = false, false button:Paint() end
        button:SetScript("OnLeave", Release) button:SetScript("OnHide", Release)
        button:SetScript("OnMouseDown", function(_, mouseButton)
            if mouseButton=="LeftButton"and button:IsEnabled()and CanInput(button) then pressed = true button:Paint() end
        end)
        button:SetScript("OnMouseUp", function(_, mouseButton)
            if mouseButton == "LeftButton" then pressed = false button:Paint() end
        end)
        UI:OnDeactivate(button, Release)
        button:HookScript("OnDisable",function()Release();private.ResetUIFeedback(button)end)
        host.buttons[index] = button
        button:Paint()
    end
    host.layoutSubtabs=private.BindUICentredSubtabs(host,false)

        end,context.onState)
end

function private.SyncUIRaidFramesNavigation(page, silent)
    local host = page._raidframesNavigation
    if not host then return end
    local venue,index=private.RaidFramesRoute(page._uiRaidFramesSheet)
    if not venue then return end
    local first=host.selected==nil
    host.venue,host.selected=venue,index host.line:SetShown(true)
    private.SetUIHomeVenue(venue)
    if first or silent then private.SnapUITween(host.tween,index)
    else private.SetUITween(host.tween,index,.25) end
    host.visibleButtonCount=#SPECS
    for _,button in ipairs(host.buttons) do button:SetShown(true);button:Paint() end
    host.layoutSubtabs()
    host.venueSelector:Paint(first or silent)
end

function private.ClearUIRaidFramesNavigation(panel)
    local host = panel and panel._raidframesNavigation
    if not host then return end
    host.selected,host.venue = nil,nil host.line:Hide()
    private.SetUIHomeVenue(nil)
    private.SnapUITween(host.tween, host.tween.target)
    for _, button in ipairs(host.buttons) do button:Paint() end
    host.venueSelector:Paint(true)
end

function private.BuildUIRaidFramesSheet(page,openTab,panel,context)
    local navigation=panel._raidframesNavigation
    if navigation==nil then
        local status
        navigation,status=Navigation(panel,openTab,context)
        if navigation==nil then return false,status end
        panel._raidframesNavigation=navigation
    end
    page._raidframesNavigation=navigation
end
