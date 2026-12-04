local _, private = ...

local UI = private.facade.UI
local Settings = private.facade.Settings
local Locale = private.facade.Locale
local pages = {}
local pageByID = {}
local constructors = {}
local coreTabFragments = {}
local resolvedTabRoutes = {}
local visibleOptionControls = {}
local deferredUI = {}
local panel
local home
local pageHost
local routeHost
local currentPage
function private.GetUICurrentPage() return currentPage end
local handoffShield
local shellConstruction={phase="cold"}
local routeOperation={}
local minimapButton
local testParticipants = {}
local ROOT = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\"
local PANEL_WIDTH = 1620
local PANEL_HEIGHT = 1120
-- Full landscape window and its retained content viewport. Keep these in
-- one place so extra footer space survives route changes and Test Mode folds.
private.UI_HOME_LAYOUT = { width=2048, height=1152, pageWidth=1820, pageTop=202, paneTop=90 }
private.UI_HOME_LAYOUT.pageHeight = private.UI_HOME_LAYOUT.height - private.UI_HOME_LAYOUT.pageTop - 18
local COLUMN_WIDTH = 490
local CONTENT_TOP = -12
local TRACK_OFF = { 0.18, 0.17, 0.15 }
local TRACK_ON = { 0.85, 0.66, 0.22 }
local KNOB_ON = { 1.00, 0.96, 0.85 }
local LABEL = { 0.80, 0.78, 0.74 }
local HOVER = { 1.00, 0.92, 0.72 }
-- Hint text: the label's warm hue, one step quieter.
local HINT = { 0.66, 0.62, 0.55 }
local HOST_LABELS = { targets = "Targets", nameplates = "Nameplate Auras",
    raidframes = "Raid Frames", keybindings = "Keybinds", profiles = "Profiles" }
local HOST_ORDERS = { targets = 200, nameplates = 10000, raidframes = 20000,
    keybindings = 25000, profiles = 40000 }
local FEATURE_HOSTS = { { "targets", "targets" }, { "nameplates", "plate" }, { "raidframes", "raid" } }

local function OptionsShown()
    return (panel and panel:IsShown()) or (home and home:IsShown())
end

local function CanonicalID(value)
    return type(value) == "string" and value:match(
        "^[a-z][A-Za-z0-9%.]*$") and not value:find("%.%.")
        and value:sub(-1) ~= "." and not value:find("%.[^a-z]")
end

function UI:RegisterConstructor(ownerID, constructorID, callback)
    if self ~= UI or private.state ~= "CORE_COLLECTING"
       or not CanonicalID(ownerID) or not CanonicalID(constructorID)
       or type(callback) ~= "function" or constructors[constructorID] then
        error("BlitzBetaCore UI: invalid constructor registration", 2)
    end
    constructors[constructorID] = { ownerID = ownerID, callback = callback }
end

-- Cold test participant: told the suite intent, applies through its own
-- owner, never handed a mock or frame here. Reference: Workshop A57.
function UI:RegisterTestParticipant(ownerID, callback)
    if self ~= UI or private.state ~= "CORE_COLLECTING"
       or not CanonicalID(ownerID) or type(callback) ~= "function"
       or testParticipants[ownerID] then
        error("BlitzBetaCore UI: invalid test participant registration", 2)
    end
    testParticipants[ownerID] = callback
end
private.testParticipants = testParticipants

function private.RegisterCoreTab(record, callback)
    if private.state ~= "CORE_COLLECTING" or type(record) ~= "table"
       or type(callback) ~= "function" then
        error("BlitzBetaCore UI: invalid Core tab fragment", 2)
    end
    local copied = private.ValidateCoreTabRecord(record)
    UI:RegisterConstructor(copied.ownerID, copied.constructorID, callback)
    coreTabFragments[#coreTabFragments + 1] = copied
end

local function RouteKey(tab)
    return tab.hostFeatureID .. "\031" .. tab.subTabID
end

local function AddResolvedFragment(routes, tab)
    local registered = constructors[tab.constructorID]
    if not registered or registered.ownerID ~= tab.ownerID then
        error("BlitzBetaCore UI: missing constructor " .. tab.constructorID, 2)
    end
    local key = RouteKey(tab)
    local route = routes[key]
    if not route then
        route = {
            hostFeatureID = tab.hostFeatureID,
            hostSurfaceKind = tab.hostSurfaceKind,
            subTabID = tab.subTabID,
            routeOrder = tab.routeOrder,
            labelKey = tab.labelKey,
            disabled = tab.disabled == true,
            fragments = {},
        }
        routes[key] = route
    elseif route.hostSurfaceKind ~= tab.hostSurfaceKind
       or route.routeOrder ~= tab.routeOrder
       or route.labelKey ~= tab.labelKey
       or route.disabled ~= (tab.disabled == true) then
        error("BlitzBetaCore UI: mismatched composite route " .. key, 2)
    end
    route.fragments[#route.fragments + 1] = {
        fragmentID = tab.fragmentID,
        fragmentOrder = tab.fragmentOrder,
        callback = registered.callback,
    }
end

function private.PrepareTabRoutes(candidates, collisions)
    local routes = {}
    local hosts = {}
    for index = 1, #candidates do
        local candidate = candidates[index]
        -- A24: a live collision does not hide independently owned settings.
        hosts[candidate.descriptor.id] = true
        local tabs = candidate.descriptor.tabs
        for tabIndex = 1, #tabs do
            AddResolvedFragment(routes, tabs[tabIndex])
        end
    end
    -- One shared Profiles destination, including Nameplates-only installs.
    -- Reference: Workshop A53. Host selection carries no tracking demand.
    local profileHost = hosts.targets and "targets"
        or hosts.nameplates and "nameplates" or hosts.raidframes and "raidframes"
    for index = 1, #coreTabFragments do
        local tab = coreTabFragments[index]
        if hosts[tab.hostFeatureID]
            and (tab.fragmentID ~= "core.profiles" or tab.hostFeatureID == profileHost) then
            AddResolvedFragment(routes, tab)
        end
    end
    for ownerID in pairs(testParticipants) do
        if not hosts[ownerID] then
            error("BlitzBetaCore UI: test participant has no installed host", 2)
        end
    end
    local list = {}
    for _, route in pairs(routes) do
        table.sort(route.fragments, function(left, right)
            if left.fragmentOrder ~= right.fragmentOrder then
                return left.fragmentOrder < right.fragmentOrder
            end
            return left.fragmentID < right.fragmentID
        end)
        list[#list + 1] = route
    end
    table.sort(list, function(left, right)
        if left.hostFeatureID ~= right.hostFeatureID then
            return left.hostFeatureID < right.hostFeatureID
        end
        if left.routeOrder ~= right.routeOrder then
            return left.routeOrder < right.routeOrder
        end
        return left.subTabID < right.subTabID
    end)
    resolvedTabRoutes = list
end

local function NextY(page, height)
    local y = page._nextY
    page._nextY = y - height
    page._contentBottom = math.min(page._contentBottom or 0, page._nextY)
    return y
end

local function PageX(page)
    return page._columnX or 12
end

function UI:Column(page, index)
    if self ~= UI or type(index) ~= "number" then
        error("BlitzBetaCore UI: invalid column", 2)
    end
    page._columnX = 12 + index * COLUMN_WIDTH
    page._nextY = page._sectionTop or CONTENT_TOP
    page._controlWidth = nil
end

-- Explicit coordinates preserve authored layouts under the extra route row.
function UI:At(page, x, y, width)
    if page._uiTargetsSheetPane then x = private.TargetsPanelX(x) end
    page._columnX, page._nextY, page._controlWidth = x, y, width
    return page
end

function UI:Section(page)
    if self ~= UI or not page then
        error("BlitzBetaCore UI: invalid section", 2)
    end
    page._sectionTop = (page._contentBottom or CONTENT_TOP) - 16
    UI:Column(page, 0)
end

-- Authored menu-copy recipes. Canonical validation/application lives in the
-- required model; no face, size or fitting policy comes from native readback.
local OPTION_TEXT_SIZE = 15
private.OPTION_TEXT_SIZE = OPTION_TEXT_SIZE
local function MenuPolicy(size,fit,width)
    return{kind="menu",size=size,flags="",fit=fit,public=true,width=width}
end
local function Caption(parent,source,policy)
    local create=assert(private.NewMenuCopy,"BlitzFramesTwo Beta: managed menu copy required")
    return create(parent,source,policy,true)
end
local function BindChild(parent,child)
    local Scene=assert(private.MenuScene,"BlitzFramesTwo Beta: explicit menu scene required")
    Scene:Bind(Scene:Of(parent),child)
    child._uiInputGate=parent._uiInputGate
    return child
end

function UI:Header(page, text)
    local width=page._controlWidth or (COLUMN_WIDTH-28)
    local label;label = Caption(page,text,MenuPolicy(24,"single",function()return label:GetWidth()end))
    label:SetWidth(width) label:SetWordWrap(false)
    label:SetTextColor(HOVER[1], HOVER[2], HOVER[3], 1)
    label:SetPoint("TOPLEFT", page, "TOPLEFT", PageX(page), NextY(page, 31))
    UI:DecorateHeader(label,label,false,text)
    if page._requiresModule then private.BindUIDecoration(page, label) end
    return label
end

-- The keybind pages' blue explanations are read, not glanced at: larger than a
-- note (author, 2026-09-30).
private.KEYBIND_NOTE_SIZE = 14

function UI:Note(page, text)
    local label;label=Caption(page,text,MenuPolicy(11,"wrap",function()return label:GetWidth()end))
    label:SetTextColor(0.48, 0.68, 0.92, 1)
    label:SetPoint("TOPLEFT", page, "TOPLEFT", PageX(page), NextY(page, 46))
    label:SetWidth(COLUMN_WIDTH - 28)
    label:SetHeight(34)
    if page._uiNameplatesSheet then private.BindUIDecoration(page, label) end
    return label
end

function private.NewUICanvas(page, width, height, unframed)
    if not page or type(width) ~= "number"
       or type(height) ~= "number" or width <= 0 or height <= 0 then
        error("BlitzBetaCore UI: invalid preview canvas", 2)
    end
    local y = NextY(page, height + 12)
    local frame=BindChild(page,CreateFrame("Frame",nil,page,not unframed and "BackdropTemplate"or nil))
    frame:SetSize(width, height)
    frame:SetPoint("TOPLEFT", page, "TOPLEFT", PageX(page), y)
    -- A53 floating examples retain layout bookkeeping without canvas chrome.
    if unframed then return frame end
    frame:SetBackdrop({
        bgFile = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga",
        edgeFile = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga", edgeSize = 1,
    })
    frame:SetBackdropColor(0.012, 0.017, 0.026, 0.82)
    frame:SetBackdropBorderColor(0.12, 0.17, 0.24, 0.95)
    local wash = frame:CreateTexture(nil, "BACKGROUND")
    wash:SetTexture(ROOT .. "PanelBG_16x9_RGBA.tga")
    wash:SetAllPoints(frame)
    wash:SetAlpha(0.12)
    return frame
end

function UI:Canvas(page, width, height)
    if self ~= UI then error("BlitzBetaCore UI: invalid preview canvas", 2) end
    return private.NewUICanvas(page, width, height, false)
end

-- A feature route may reproduce its own shipped vocabulary beneath Core's
-- installed-module route tabs.  The panes are constructed with the route (and
-- therefore remain lazy at login), but only the selected pane is visible.
-- This is deliberately presentation-only: it creates no settings or demand
-- graph of its own.
function UI:LocalTabs(page, labels)
    if self ~= UI or not page or type(labels) ~= "table" or #labels < 2 then
        error("BlitzBetaCore UI: invalid local tabs", 2)
    end
    local owner=page._uiRouteOwner
    assert(owner and type(owner.Refresh)=="function"and type(owner.Fail)=="function"
        and type(owner.SelectPane)=="function","BlitzFramesTwo Beta: owned local-pane route required")
    local Scene=private.MenuScene
    local compact = page._uiTargetsSheet ~= nil
    local layout = private.UI_HOME_LAYOUT
    local y, x = 0, 0
    local host
    if not compact then
        host = CreateFrame("Frame", nil, page)
        BindChild(page,host)
        page._uiLocalTabs = host
        host:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
        host:SetSize(PANEL_WIDTH - 32, 32)
        private.AttachUILocalTabDrop(page, host)
    end
    local panes = {}
    page._uiLocalPanes=panes
    local buttons = {}
    local selectedIndex
    local buttonWidth = host and math.floor(host:GetWidth() / #labels)
    local Select
    local selectionOperation={}
    local function ApplySelection(index,silent,current)
        if not current()then return end
        if index == selectedIndex then return end
        selectedIndex = index
        page._uiSelectedPane=panes[index]
        if page._uiSelectedPane then page._uiSelectedPane._presentationStarted=false end
        owner.pane,owner.paneSilent=page._uiSelectedPane,silent==true
        if compact then page._uiTargetsRole = index end
        for candidate = 1, #panes do
            if not current()then return end
            local selected = candidate == index
            if buttons[candidate] then buttons[candidate]:SetSelected(selected, silent) end
            if not current()then return end
            if not selected then
                if silent then
                    private.StopUIPageTransition(panes[candidate])
                    if not current()then return end
                    panes[candidate]._menuEntry:Hide()
                elseif panes[candidate]:IsShown()then private.ExitUIPage(panes[candidate])end
                if not current()then return end
            end
        end
        local pane = panes[index]
        if not pane then owner:SelectPane(nil,silent);return end
        if not silent and page:IsVisible() then private.PrepareUIPageEnter(pane) end
        if not current()then return end
        pane:Show()
        if not current()then return end
        owner:SelectPane(pane,silent)
        if not current()then return end
        if compact and not silent then private.SyncUITargetsNavigation(page) end
        if not current()then return end
        if not silent then UI:PlaySound("TabSelect") end
    end
    Select=function(index,silent)
        local operation={};selectionOperation=operation
        local request,activation=owner.current,owner.activation
        local function Current()
            return selectionOperation==operation and owner.current==request and owner.activation==activation
                and owner.phase~="failed"and request()
        end
        local wasSelecting=owner.selecting;owner.selecting=true
        ApplySelection(index, silent, Current)
        owner.selecting=wasSelecting

        owner:Refresh()
    end
    for index = 1, #labels do
        local tabIndex = index
        if host then
            local button = BindChild(host,CreateFrame("Button",nil,host))
            button:SetSize(buttonWidth, 32)
            button:SetPoint("LEFT", host, "LEFT", (index - 1) * buttonWidth, 0)
            local label=Caption(button,labels[index],MenuPolicy(14,"single",function()return button:GetWidth()-8 end))
            label:SetPoint("CENTER", button, "CENTER", 0, 0)
            label:SetJustifyH("CENTER")
            private.StyleUITab(button, label, true)
            button:SetScript("OnClick",function()
                if page._uiInputGate()then Select(tabIndex)end
            end)
            buttons[index] = button
        end

        local pane = CreateFrame("Frame", nil, page)
        pane._uiLocalPane = true
        if compact then pane._uiTargetsSheetPane = true end
        pane:SetPoint("TOPLEFT", page, "TOPLEFT", x, compact and -layout.paneTop or y - 34)
        pane:SetSize(compact and layout.pageWidth or PANEL_WIDTH - 32, compact and layout.pageHeight - layout.paneTop or 760)
        pane._nextY = CONTENT_TOP
        pane._columnX = 12
        pane:Hide();pane._uiBranchInactive=true
        pane._uiInputGate=function()return owner:InputCurrent()and owner.pane==pane end
        pane._menuEntry=private.NewMenuEntry(pane,Scene:Of(page),function()end,false,{
            cold=function(current)if current()then pane._entryReady=false;owner:Refresh()end end,
            ready=function(current)if current()then pane._entryReady=true;owner:Refresh()end end,
            depart=function(current)
                if not current()then return end
                pane._entryReady,pane._entryStarted,pane._presentationStarted=false,false,false
                private.SetUIBranchActive(pane,false,current)
                owner:Refresh()
            end,
            failed=function(current,cause)if current()then owner:Fail(cause)end end,
        })
        panes[index] = pane
    end
    if compact then page._selectUITargetsRole = Select end
    page._nextY = math.min(page._nextY, compact and -layout.pageHeight or y - 820)
    page._resetLocalTabs = function() Select(nil, true) end
    page:HookScript("OnHide", function()
        -- Folding Test Mode temporarily hides the parent options panel.
        -- Keep its selected pane's shown bit so expansion restores that tab.
        if not (panel and panel._uiTestModeFolded) then page._resetLocalTabs() end
    end)
    page._ensureLocalTab = function(silent)
        if not selectedIndex then Select(1, silent) end
    end
    return panes, Select
end

local function SetPixelFree(region)
    if region.SetSnapToPixelGrid then region:SetSnapToPixelGrid(false) end
    if region.SetTexelSnappingBias then region:SetTexelSnappingBias(0) end
end

local function StyleToggle(button)
    return private.StyleUIToggle(button)
end

local function Commit(ownerID, path, value, reason)
    local tx = Settings:Begin(ownerID, reason)
    tx:Set(path, value)
    tx:Commit()
end

local function SetOptionEnabled(control, enabled)
    if control._unavailable then enabled = false end
    if control._optionEnabled == enabled then return end
    if control.SetEnabled then
        control:SetEnabled(enabled)
    elseif enabled and control.Enable then
        control:Enable()
    elseif not enabled and control.Disable then
        control:Disable()
    end
    if not control._enableTween then
        control._enableTween = private.NewUITween(control, 1, function(alpha)
            if control._mediaDimmed ~= nil then control._mediaDimmed = alpha end
            control:SetAlpha(control._mediaDimmed ~= nil and 0 or alpha)
            local band = control._headerBand
            if band then
                if band._mediaDimmed ~= nil then band._mediaDimmed = alpha end
                band:SetAlpha(band._mediaDimmed ~= nil and 0 or alpha)
            end
            local regions = control._optionRegions
            if regions then
                for index = 1, #regions do
                    local region = regions[index]
                    if region._mediaDimmed ~= nil then region._mediaDimmed = alpha end
                    region:SetAlpha(region._mediaDimmed ~= nil and 0 or alpha)
                end
            end
        end)
    end
    private.SetUITween(control._enableTween, enabled and 1 or control._disabledAlpha or 0.05, 0.25)
    if not enabled and control._dropdownPopup then
        control._dropdownPopup:Hide()
    end
    if not enabled and control._resetResizeFeedback then control._resetResizeFeedback() end
    if not enabled and control._feedback then private.ResetUIFeedback(control)end
    if not enabled and control.wheel then control.wheel:Hide() end
    if control._bindingControl then
        if not enabled then control._cancelCapture() end
    end
    control._optionEnabled = enabled
end

local function OptionValue(path)
    return Settings:Get(path)
end

-- A condition holds when its path equals `equals`, or with `notEquals`,
-- when it is anything else (a mode other than off).
local function Holds(condition)
    local value = OptionValue(condition.path)
    if condition.notEquals ~= nil then return value ~= condition.notEquals end
    return value == condition.equals
end

local function EvaluateOptionRule(rule)
    local module = rule.control._requiresModule
    if module == "nameplates" and not private.NameplateModuleEnabled(rule.control._nameplateSettingsVenue) then return false end
    if module == "raidframes" and not private.RaidFrameModuleEnabled(rule.control._raidSettingsVenue) then return false end
    if module == "targets" then
        local _, _, enabled = private.FirstEnabledUITargetsPage()
        if not enabled then return false end
    end
    if rule.control._sectionEnablePath and not Settings:Get(rule.control._sectionEnablePath) then return false end
    if #rule.conditions == 0 then return true end
    if rule.matchAny then
        for index = 1, #rule.conditions do
            if Holds(rule.conditions[index]) then return true end
        end
        return false
    end
    for index = 1, #rule.conditions do
        if not Holds(rule.conditions[index]) then return false end
    end
    return true
end

local function RuleChanged(rule, sections, paths)
    if not sections then return true end
    if rule.control._requiresOverlapping and (paths and paths[rule.control._refreshPath]
       or not paths and sections[rule.control._refreshSection]) then return true end
    local module = rule.control._requiresModule
    if module then
        local prefix = module .. "."
        for section in pairs(sections) do
            if section:sub(1, #prefix) == prefix then return true end
        end
    end
    local gate = rule.control._sectionEnablePath
    if gate and (paths and paths[gate] or not paths and sections[private.GetSettingSection(gate)]) then return true end
    for index = 1, #rule.conditions do
        local path = rule.conditions[index].path
        if paths and paths[path] or not paths and sections[private.GetSettingSection(path)] then return true end
    end
    return false
end

local function RefreshOptionControl(control, sections, paths)
    if not private.IsUIPageActive(control) then visibleOptionControls[control] = nil return end
    if control._refreshOptionValue and (not sections or not control._refreshSection
        or sections[control._refreshSection])
        and (not paths or not control._refreshPath or paths[control._refreshPath]
            or control._refreshParentPath and paths[control._refreshParentPath]) then
        control:_refreshOptionValue(sections, paths)
    end
    local rule = control._optionEnableRule
    if rule and RuleChanged(rule, sections, paths) then
        SetOptionEnabled(control, EvaluateOptionRule(rule))
    end
end

local function TrackOptionControl(control)
    if control._optionTracked then return end
    control._optionTracked = true
    control._optionEpoch={}
    if private.IsUIPageActive(control) then visibleOptionControls[control] = true end
    UI:OnDeactivate(control,function(self)self._optionEpoch={};visibleOptionControls[self]=nil end,function(self,current)
        self._optionEpoch={}
        if private.IsUIPageActive(self)and current()then
            visibleOptionControls[self]=true
            RefreshOptionControl(self)
        end
    end)
end

local function OptionInputCurrent(control,epoch)
    if control._optionEpoch~=epoch or control._optionEnabled==false or control._unavailable==true then return false end
    local active=private.IsUIPageActive(control)
    local gate=control._uiInputGate
    if active and gate~=nil then
        assert(not issecretvalue(gate)and type(gate)=="function",
            "BlitzFramesTwo Beta: explicit public control input gate required")
        active=gate()
        assert(not issecretvalue(active)and type(active)=="boolean",
            "BlitzFramesTwo Beta: control input readiness must be public boolean")
    end
    return active and control._optionEpoch==epoch
end

private.IsUIOptionInputCurrent=OptionInputCurrent

local function RegisterOptionValueControl(control, refresh, path)
    control._refreshOptionValue = refresh
    control._refreshSection = path and private.GetSettingSection(path)
    control._refreshPath = path
    TrackOptionControl(control)
    return control
end

-- Core-owned cold constructors share the exact chrome/value-refresh owners.
private.RegisterUIValueControl = RegisterOptionValueControl
private.RefreshUIOptionControl = RefreshOptionControl

function private.RefreshOptionControls(sections, profilesChanged, paths)
    for control in pairs(visibleOptionControls) do
        RefreshOptionControl(control, sections, paths)
    end
    if profilesChanged and private.RefreshProfilesPage then private.RefreshProfilesPage() end
    private.RefreshSuiteTestParts()
end

function UI:Condition(page, conditions, matchAny)
    if self ~= UI or not page
       or (conditions ~= nil and type(conditions) ~= "table") then
        error("BlitzBetaCore UI: invalid condition group", 2)
    end
    page._enableConditions = conditions
    page._enableMatchAny = matchAny == true
end

function UI:EnableWhen(control, conditions, matchAny)
    if self ~= UI or not control or type(conditions) ~= "table" then
        error("BlitzBetaCore UI: invalid control condition", 2)
    end
    local rule = {
        control = control, conditions = conditions,
        matchAny = matchAny == true,
    }
    control._optionEnableRule = rule
    TrackOptionControl(control)
    SetOptionEnabled(control, EvaluateOptionRule(rule))
    return control
end

local function AttachPageConditions(page, control, ...)
    control._optionRegions = { ... }
    control._uiInputGate=page._uiInputGate
    TrackOptionControl(control)
    local click=control:GetScript("OnClick")
    assert(not issecretvalue(click)and(click==nil or type(click)=="function"),
        "BlitzFramesTwo Beta: native option click script must be public function or absent")
    if click then
        control:SetScript("OnClick",function(self,...)
            local epoch=self._optionEpoch
            if not OptionInputCurrent(self,epoch)then return end
            return click(self,...)
        end)
    end
    control._sectionEnablePath = page._sectionEnablePath
    control._requiresModule = page._requiresModule
    control._raidSettingsVenue = page._raidVenue
    control._nameplateSettingsVenue=page._nameplateVenue
    if page._uiTargetsSheetPane then control._disabledAlpha = 0.10 end
    page._optionControls = page._optionControls or {}
    page._optionControls[#page._optionControls + 1] = control
    if page._enableConditions or page._sectionEnablePath or page._requiresModule or control._requiresOverlapping then
        UI:EnableWhen(control, page._enableConditions or {}, page._enableMatchAny)
    end
    return control
end

-- Passive notes/rules use the same cold condition owner, never an input layer.
-- FontStrings have no visibility scripts of their own. References: A53/A60.
function private.BindUIDecoration(page, label)
    local owner = CreateFrame("Frame", nil, page)
    owner:SetSize(1, 1) owner:SetPoint("TOPLEFT") owner:EnableMouse(false)
    AttachPageConditions(page, owner, label, label._headerBand)
    label._conditionOwner = owner
end

function private.BindUIModuleControl(control, module, regions)
    control._requiresModule, control._disabledAlpha = module, 0.10
    control._optionRegions = regions
    UI:EnableWhen(control, {})
end

-- A toggle and its label, as every checkbox row places them: the toggle
-- after the label's column on the sheet pages, before it elsewhere.
local function NewToggleRow(page, labelText, header)
    local y = NextY(page, 28)
    local button = BindChild(page,CreateFrame("CheckButton",nil,page))
    button:SetSize(page._controlWidth and 32 or 34, page._controlWidth and 32 or 24)
    if page._uiTargetsSheetPane then button:SetSize(42, 32) end
    if header then button._uiHeaderToggle = true button:SetSize(63,32) end
    button:SetPoint("TOPLEFT", page, "TOPLEFT", PageX(page), y)
    StyleToggle(button)
    local label;label=Caption(page,labelText,MenuPolicy(OPTION_TEXT_SIZE,"single",function()return label:GetWidth()end))
    label:SetPoint("LEFT", button, "RIGHT", 5, 0)
    local labelWidth = page._controlWidth or (COLUMN_WIDTH - 70)
    label:SetWidth(labelWidth)
    label:SetTextColor(LABEL[1], LABEL[2], LABEL[3], 1)
    -- Clicks and hover on the toggle itself only (author, 2026-09-28): the
    -- label used to be clickable too, so hover lit up far from the toggle.
    button:SetHitRectInsets(0, 0, 0, 0)
    if page._uiTargetsSheetPane then
        button:ClearAllPoints()
        local offset = 390 - button:GetWidth()
        button:SetPoint("TOPLEFT", page, "TOPLEFT", PageX(page) + offset, y)
        label:ClearAllPoints()
        label:SetPoint("LEFT", button, "LEFT", -offset, 0)
        label:SetWidth(header and 300 or 330)
    end
    return button, label
end

function UI:Checkbox(page, labelText, ownerID, path, enableParent, header)
    local button, label = NewToggleRow(page, labelText, header)
    button:SetChecked(OptionValue(path) == true
        and (not enableParent or Settings:Get(enableParent) == true))
    button:SetScript("OnClick", function(self)
        local epoch=self._optionEpoch
        self._renderToggle()
        if not OptionInputCurrent(self,epoch)then return end
        local checked=self:GetChecked()==true
        if not OptionInputCurrent(self,epoch)then return end
        local tx=Settings:Begin(ownerID,"options checkbox")
        tx:Set(path,checked)
        if enableParent and checked then tx:Set(enableParent,true)end
        tx:Commit()
        UI:PlaySound("Toggle")
    end)
    -- A parent/profile update must also refresh nonselected frame-set switches. A60.
    button._refreshParentPath = enableParent
    RegisterOptionValueControl(button, function(self)
        self:SetChecked(OptionValue(path) == true
            and (not enableParent or Settings:Get(enableParent) == true))
    end, path)
    return AttachPageConditions(page, button, label)
end

-- A toggle for a feature not available yet (author, 2026-09-29): shown off
-- and greyed but readable, never interactive, no setting behind it; it stays
-- greyed whatever its section's switch says.
local UNAVAILABLE_ALPHA = 0.45
function UI:UnavailableCheckbox(page, labelText)
    local button, label = NewToggleRow(page, labelText)
    button:SetChecked(false)
    button:EnableMouse(false)
    button._unavailable = true
    local control = AttachPageConditions(page, button, label)
    -- Attaching already disabled it at the page's own fade; apply ours.
    button._disabledAlpha, button._optionEnabled = UNAVAILABLE_ALPHA, nil
    SetOptionEnabled(button, false)
    return control
end

function UI:Choice(page, labelText, ownerID, path, choices, choiceLabels)
    local y = NextY(page, 47)
    local x = PageX(page)
    local label;label=Caption(page,labelText,MenuPolicy(OPTION_TEXT_SIZE,"single",function()return label:GetWidth()end))
    label:SetWidth(page._controlWidth or (COLUMN_WIDTH - 112))
    label:SetTextColor(LABEL[1], LABEL[2], LABEL[3], 1)
    local button = BindChild(page,CreateFrame("Button",nil,page))
    local minimal = page._uiTargetsSheetPane == true
    local width = #choices <= 2 and (minimal and 42 or 34) or 64
    button:SetSize(width, minimal and 20 or 16)
    button:SetPoint("TOPLEFT", page, "TOPLEFT", x, y - 28)
    label:SetPoint("LEFT", button, "RIGHT", 8, 0)
    -- Clicks and hover on the toggle itself only (author, 2026-09-28).
    button:SetHitRectInsets(0, 0, 0, 0)
    local painter = private.StyleUIChoice(button, #choices, choices[1] == "none" or choices[1] == 0,
        width, minimal and 20 or 16)
    local valueText;valueText=Caption(page,"",MenuPolicy(OPTION_TEXT_SIZE,"single",function()return valueText:GetWidth()end))
    valueText:SetPoint("BOTTOM", button, "TOP", 0, 3)
    valueText:SetWidth(170)
    valueText:SetJustifyH("CENTER")
    valueText:SetTextColor(LABEL[1], LABEL[2], LABEL[3], 1)
    if page._uiTargetsSheetPane then
        button:ClearAllPoints()
        -- Align the main label/knob with36-unit checkbox rows. A60.
        button:SetPoint("TOPLEFT", page, "TOPLEFT", x + 390 - width, y - 6)
        label:ClearAllPoints()
        label:SetPoint("LEFT", button, "LEFT", -(390 - width), 0)
        label:SetWidth(300)
        valueText:ClearAllPoints()
        valueText:SetPoint("BOTTOMRIGHT", button, "TOPRIGHT", 0, 0)
        valueText:SetWidth(260)
        valueText:SetJustifyH("RIGHT")
        valueText:SetTextColor(0.90, 0.84, 0.66, 1)
    end
    local current = Settings:Get(path)
    local hovered = false
    local function Paint(position)
        painter(position, hovered)
    end
    local initial = 1
    for index = 1, #choices do if choices[index] == current then initial = index break end end
    local tween = private.NewUITween(button, initial, Paint)
    local function Render()
        local selected = 1
        for index = 1, #choices do
            if choices[index] == current then selected = index break end
        end
        private.SetUITween(tween, selected, 0.25)
        valueText:SetText(Locale:Resolve(choiceLabels
            and choiceLabels[selected] or tostring(current)))
    end
    Render()
    button:SetScript("OnClick",function(self)
        local epoch=self._optionEpoch
        local nextIndex=1
        for index = 1, #choices do
            if choices[index] == current then
                nextIndex = index % #choices + 1
                break
            end
        end
        current = choices[nextIndex]
        Render()
        if not OptionInputCurrent(self,epoch)then return end
        Commit(ownerID,path,current,"options choice")
        UI:PlaySound("Toggle")
    end)
    RegisterOptionValueControl(button, function()
        current = Settings:Get(path)
        Render()
    end, path)
    button:SetScript("OnEnter", function() hovered = button:IsEnabled() Paint(tween.value) end)
    button:SetScript("OnLeave", function() hovered = false Paint(tween.value) end)
    button:HookScript("OnHide", function() hovered = false Paint(tween.value) end)
    UI:OnDeactivate(page, function() hovered = false Paint(tween.value) end)
    button._choiceTween = tween
    return AttachPageConditions(page, button, label, valueText)
end

-- labels: optional, the text shown for each choice (else the choice itself). `labels.verbatim = true` says they
-- are the game's own text, already in the client's language, and are shown as they are.
function UI:Dropdown(page, labelText, ownerID, path, choices, labels)
    local verbatimPublic=true
    if labels and labels.verbatim then
        assert(not issecretvalue(labels.public)and type(labels.public)=="boolean",
            "BlitzFramesTwo Beta: explicit dropdown verbatim public policy required")
        verbatimPublic=labels.public
    end
    if self ~= UI or not page or type(choices) ~= "table"
       or #choices < 1 or (labels ~= nil and #labels ~= #choices) then
        error("BlitzBetaCore UI: invalid dropdown", 2)
    end
    local function Shown(choice)
        if labels then
            for index = 1, #choices do
                if choices[index] == choice then return labels[index] end
            end
        end
        return tostring(choice)
    end
    local y = NextY(page, 54)
    local x = PageX(page)
    local label;label=Caption(page,labelText,MenuPolicy(OPTION_TEXT_SIZE,"single",function()return label:GetWidth()end))
    label:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
    label:SetWidth(page._uiTargetsSheetPane and page._controlWidth or COLUMN_WIDTH - 28)
    label:SetTextColor(LABEL[1], LABEL[2], LABEL[3], 1)
    local button = BindChild(page,CreateFrame("Button",nil,page,"BackdropTemplate"))
    button:SetSize(page._controlWidth or (COLUMN_WIDTH - 56), 25)
    button:SetPoint("TOPLEFT", page, "TOPLEFT", x, y - 22)
    local minimal=page._uiLandscapePage or page._uiTargetsSheetPane or page._uiMinimalActions
    local field=page._uiLandscapePage or page._uiTargetsSheetPane
    local caption=private.NewUIChromeLabel(button,"",OPTION_TEXT_SIZE,
        function()return button:GetWidth()-(field and 42 or 8)end,verbatimPublic)
    if page._uiLandscapePage then private.StyleMinimalButton(button,caption)
    else private.StyleUIChromeButton(button,caption)end

    local Scene=private.MenuScene
    local state={phase="building",request={},wanted=false,ready=false,rows={}}
    local popup,entry
    local current=Settings:Get(path)
    local first=1
    local visibleRows=math.min(10,#choices)
    local function Cleanup(fn,...)
        fn(...)

    end
    local function Fail(cause)
        if state.phase=="failed"then return end
        state.phase,state.error,state.request,state.wanted,state.ready="failed",cause,{},false,false
        if entry then Cleanup(entry.Dispose,entry)end
        if popup then Cleanup(popup.Hide,popup)end
    end
    local function Live()
        if state.phase=="failed"then error(state.error,0)end
        assert(state.phase=="built","BlitzFramesTwo Beta: complete dropdown required")
    end
    local function Paint(Current)
        if not Current()then return end
        popup:SetAlpha(state.ready and 1 or 0)
        if not Current()then return end
        popup:EnableMouse(state.ready)
        for _,row in ipairs(state.rows)do
            if not Current()then return end
            row:EnableMouse(state.ready)
        end
    end
    local function SetShown(target,text)
        if labels and labels.verbatim then target:SetVerbatimText(text)else target:SetText(text)end
    end
    local function RenderButton()SetShown(button,Shown(current))end
    local function RenderRows(Current)
        local maximumFirst=math.max(1,#choices-visibleRows+1)
        first=math.max(1,math.min(first,maximumFirst))
        for rowIndex=1,visibleRows do
            if not Current()then return false end
            local row=state.rows[rowIndex]
            local index=first+rowIndex-1
            row._choiceIndex=index
            -- The fixed visible-row count and clamped first guarantee every
            -- authored row has a choice, including explicit false/zero values.
            SetShown(row,Shown(choices[index]))
            if not Current()then return false end
            row._selected:SetShown(choices[index]==current)
        end
        return Current()
    end
    local function Close()
        local request={};state.request=request;state.wanted,state.ready=false,false
        if entry then
            entry.Hide(entry)

        end
        return function()return state.request==request end,request
    end
    local function RowCurrent(request,epoch)
        if state.phase~="built"or state.request~=request or not state.wanted or not state.ready then return false end
        if not OptionInputCurrent(button,epoch)or not popup:IsVisible()then return false end
        return state.request==request and state.ready and button._optionEpoch==epoch
    end
    local function Guard(request,callback)
        local a, b = callback()

        return a,b
    end
    local function Open(recentre)
        Live()
        local epoch=button._optionEpoch
        if not OptionInputCurrent(button,epoch)then return end
        local request={};state.request=request;state.wanted,state.ready=true,false
        local function Current()
            return state.phase=="built"and state.request==request and state.wanted
                and OptionInputCurrent(button,epoch)and state.request==request
        end
        return Guard(request,function()
            entry:Prepare()
            if not Current()then return end
            if recentre then
                for index=1,#choices do
                    if choices[index]==current then first=math.max(1,index-math.floor(visibleRows/2));break end
                end
            end
            if not RenderRows(Current)then return end
            popup:Show()
            if not Current()then return end
            private.SetUIBranchActive(popup,true,Current,function(armed)
                Guard(request,function()
                    if armed()then entry:Show(false,function()end)end
                end)
            end)
        end)
    end
    do (function()
        popup=CreateFrame("Frame",nil,page,"BackdropTemplate")
        popup:Hide();popup._uiBranchInactive=true
        entry=private.NewMenuEntry(popup,Scene:Of(page),function()end,false,{
            cold=function(lease)if lease()then state.ready=false;Paint(lease)end end,
            ready=function(lease)if lease()then state.ready=true;Paint(lease)end end,
            depart=function(lease)
                if not lease()then return end
                state.ready=false
                private.SetUIBranchActive(popup,false,lease)
                Paint(lease)
            end,
            failed=function(lease,cause)if lease()then Fail(cause)end end,
        })
        popup:SetPoint("TOPLEFT",button,"BOTTOMLEFT",0,-2)
        popup:SetSize(button:GetWidth(),8+visibleRows*22)
        popup:SetFrameStrata("TOOLTIP")
        popup:SetFrameLevel(button:GetFrameLevel()+20)
        popup:SetBackdrop({
            bgFile=ROOT.."Blizzard\\White.tga",edgeFile=ROOT.."Blizzard\\TooltipBorder.tga",edgeSize=8,
            insets={left=2,right=2,top=2,bottom=2},
        })
        popup:SetBackdropColor(0.11,0.13,0.15,0.99)
        popup:SetBackdropBorderColor(0.38,0.35,0.30,0.95)
        popup:EnableMouse(false);popup:EnableMouseWheel(true)
        for rowIndex=1,visibleRows do
            local row=BindChild(popup,CreateFrame("Button",nil,popup,"BackdropTemplate"))
            row:SetPoint("TOPLEFT",popup,"TOPLEFT",4,-4-(rowIndex-1)*22)
            row:SetPoint("TOPRIGHT",popup,"TOPRIGHT",-4,-4-(rowIndex-1)*22)
            row:SetHeight(21)
            row:EnableMouse(false)
            row:SetWidth(button:GetWidth()-8)
            row._dropdownLabel=private.NewUIChromeLabel(row,"",OPTION_TEXT_SIZE,function()return row:GetWidth()-8 end,verbatimPublic)
            private.StyleUIChromeButton(row,row._dropdownLabel)
            row._actionVisual:SetBackdrop(nil)
            row._selected=row:CreateTexture(nil,"BACKGROUND")
            row._selected:SetColorTexture(0.85,0.66,0.22,0.18);row._selected:SetAllPoints(row)
            row:SetScript("OnClick",function(self)
                local request,epoch=state.request,button._optionEpoch
                if not RowCurrent(request,epoch)then return end
                Guard(request,function()
                    local value=choices[self._choiceIndex]
                    local closed,closedRequest=Close()
                    if not closed()or not OptionInputCurrent(button,epoch)then return end
                    Guard(closedRequest,function()
                        Commit(ownerID,path,value,"options dropdown")
                        if not closed()or not OptionInputCurrent(button,epoch)then return end
                        current=Settings:Get(path)
                        if not closed()or not OptionInputCurrent(button,epoch)then return end
                        RenderButton()
                        UI:PlaySound("Toggle")
                    end)
                end)
            end)
            state.rows[rowIndex]=row
        end
        popup:SetScript("OnMouseWheel",function(_,delta)
            local request,epoch=state.request,button._optionEpoch
            if not RowCurrent(request,epoch)then return end
            Guard(request,function()
                assert(not issecretvalue(delta)and type(delta)=="number"and delta==delta
                    and delta~=math.huge and delta~=-math.huge and delta==math.floor(delta),
                    "BlitzFramesTwo Beta: public integral dropdown wheel delta required")
                first=first-delta
                Open(false)
            end)
        end)
        button:SetScript("OnClick",function()
            Live()
            if state.wanted and popup:IsShown()then Close()else Open(true)end
            UI:PlaySound("ButtonClick")
        end)
        RenderButton()
        RegisterOptionValueControl(button,function()
            current=Settings:Get(path)
            local epoch=button._optionEpoch
            RenderButton()
            if button._optionEpoch~=epoch then return end
            if state.wanted then
                if OptionInputCurrent(button,epoch)then Open(false)else Close()end
            end
        end,path)
        UI:OnDeactivate(button,Close)
        AttachPageConditions(page,button,label)
        state.phase="built"
        popup._dropdownState=state;popup._menuEntry=entry
        button._dropdownPopup=popup
    end)() end

    return button
end

local function SliderValueFormat(step)
    local places, scaled = 0, step
    while places < 6 and math.abs(scaled - math.floor(scaled + 0.5)) > 0.0000001 do
        places, scaled = places + 1, scaled * 10
    end
    return "%." .. places .. "f"
end

local function UpdateSliderReadout(slider, value)
    slider._valueText:SetText(string.format(slider._valueFormat, value*(slider._valueMultiplier or 1)))
end

local function BuildSlider(page, labelText, minimum, maximum, step)
    local minimal = page._uiTargetsSheetPane or page._uiMinimalSliders
    local compact=page._uiCompactSliders==true
    local y = NextY(page, 48)
    local label;label=Caption(page,labelText,MenuPolicy(OPTION_TEXT_SIZE,"single",function()return label:GetWidth()end))
    label:SetTextColor(LABEL[1], LABEL[2], LABEL[3], 1)
    local x = PageX(page)
    label:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
    local width = page._controlWidth or 410
    -- A narrow slider (two to a row) reads two digits: its label takes the
    -- room a wide one keeps for "100%", on one line.
    local narrow = width < 300
    label:SetWidth(width - (compact and 64 or narrow and 36 or 74))
    if narrow then label:SetWordWrap(false) end
    local valueWidth=compact and 52 or 64
    local valueText;valueText=Caption(page,"",MenuPolicy(OPTION_TEXT_SIZE,"single",function()return valueText:GetWidth()end))
    valueText:SetTextColor(LABEL[1], LABEL[2], LABEL[3], 1)
    valueText:SetPoint("TOPLEFT", page, "TOPLEFT", x + width - valueWidth, y)
    valueText:SetWidth(valueWidth)
    valueText:SetJustifyH("RIGHT")
    local slider = BindChild(page,CreateFrame("Slider", nil, page))
    slider._valueFormat = SliderValueFormat(step)
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(width, 16)
    slider:SetPoint("TOPLEFT", page, "TOPLEFT", x, y - 22)
    slider:SetMinMaxValues(minimum, maximum)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    local track = slider:CreateTexture(nil, "ARTWORK", nil, 0)
    track:SetTexture(ROOT .. "SliderTrack.tga")
    track:SetVertexColor(TRACK_OFF[1], TRACK_OFF[2], TRACK_OFF[3], 0.95)
    track:SetPoint("LEFT", slider, "LEFT", 0, 0)
    track:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
    track:SetHeight(16)
    SetPixelFree(track)
    local fill = slider:CreateTexture(nil, "ARTWORK", nil, 1)
    fill:SetTexture(ROOT .. "SliderTrack.tga")
    fill:SetVertexColor(TRACK_ON[1], TRACK_ON[2], TRACK_ON[3], 0.75)
    fill:SetPoint("LEFT", slider, "LEFT", 0, 0)
    fill:SetHeight(16)
    SetPixelFree(fill)
    local sheen = slider:CreateTexture(nil, "ARTWORK", nil, 2)
    sheen:SetTexture(ROOT .. "SliderTrack.tga")
    sheen:SetAllPoints(track)
    sheen:SetGradient("VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.22))
    SetPixelFree(sheen)
    local glow = slider:CreateTexture(nil, "BACKGROUND")
    glow:SetTexture(ROOT .. "SliderGlow.tga")
    glow:SetBlendMode("ADD")
    glow:SetPoint("TOPLEFT", track, "TOPLEFT", -6, 6)
    glow:SetPoint("BOTTOMRIGHT", track, "BOTTOMRIGHT", 6, -6)
    glow:SetVertexColor(1, 0.93, 0.70, 0.06)
    SetPixelFree(glow)
    local thumb = slider:CreateTexture(nil, "ARTWORK", nil, 3)
    thumb:SetTexture(ROOT .. "ToggleKnob.tga")
    thumb:SetVertexColor(KNOB_ON[1], KNOB_ON[2], KNOB_ON[3], 1)
    thumb:SetSize(12, 12)
    SetPixelFree(thumb)
    local thumbSheen = slider:CreateTexture(nil, "ARTWORK", nil, 4)
    thumbSheen:SetTexture(ROOT .. "ToggleKnob.tga")
    thumbSheen:SetAllPoints(thumb)
    thumbSheen:SetGradient("VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.35))
    SetPixelFree(thumbSheen)
    slider._trackSheen, slider._thumbSheen = sheen, thumbSheen
    if minimal then
        private.SetMinimalTexture(track, "SliderTrack")
        private.SetMinimalTexture(fill, "SliderFill")
        private.SetMinimalTexture(thumb, "SliderKnob")
        local knob=compact and 20 or 24
        track:SetHeight(compact and 10 or 12) fill:SetHeight(compact and 8 or 9.6) thumb:SetSize(knob,knob)
        -- Native travel must not reserve the visual knob's transparent halo.
        -- A narrow thumb carries the unchanged artwork through both ends. A60.
        sheen:Hide() thumbSheen:Hide()
    end
    -- Native thumb travel remains fixed; only this separate artwork scales.
    local travel=slider:CreateTexture(nil,"ARTWORK")
    travel:SetColorTexture(1,1,1,0)travel:SetSize(minimal and 1 or 12,16)
    slider:SetThumbTexture(travel)
    local knobSize=minimal and (compact and 20 or 24)or 12
    local handle=CreateFrame("Frame",nil,slider)
    handle:SetSize(knobSize,knobSize)handle:SetPoint("CENTER",travel,"CENTER")
    private.BindUIFeedbackVisual(slider,handle)
    thumb:SetParent(handle)thumb:ClearAllPoints()thumb:SetAllPoints(handle)thumb:Show()
    thumbSheen:SetParent(handle)
    slider._travelThumb=travel
    for _,region in ipairs({track,fill,thumb,thumbSheen})do
        private.BindUIFeedbackColour(slider,region,"GetVertexColor","SetVertexColor")
    end
    private.BindUIFeedbackPaint(slider,function(state)
        glow:SetVertexColor(1,.88,.55,1)glow:SetAlpha(state.look.glow)
    end)
    local function UpdateFill()
        local lo, hi = slider:GetMinMaxValues()
        local fraction = hi > lo and (slider:GetValue() - lo) / (hi - lo) or 0
        if fraction <= 0 then fill:Hide() return end
        local halfThumb = minimal and 0.5 or 6
        local width = halfThumb + (slider:GetWidth() - halfThumb * 2) * fraction
        fill:Show()
        fill:SetWidth(width)
        fill:SetTexCoord(0, width / slider:GetWidth() * (minimal and private.MINIMAL_SLIDER_FILL_U or 1), 0, 1)
    end
    slider:SetScript("OnSizeChanged", UpdateFill)
    slider._sliderGlow,slider._sliderThumb=glow,thumb
    local hovered,pressed=false,false
    local function PaintFeedback()private.SetUIFeedback(slider,hovered,pressed)end
    local function ResetHover()hovered,pressed=false,false;private.ResetUIFeedback(slider)end
    slider:HookScript("OnEnter",function()if slider:IsEnabled()then hovered=true;PaintFeedback()end end)
    slider:HookScript("OnLeave",function()hovered,pressed=false,false;PaintFeedback()end)
    slider:HookScript("OnMouseDown",function(_,key)if key=="LeftButton"then pressed=true;PaintFeedback()end end)
    slider:HookScript("OnMouseUp",function()pressed=false;PaintFeedback()end)
    slider:HookScript("OnHide",ResetHover)
    slider:HookScript("OnDisable",ResetHover)
    page:HookScript("OnHide",ResetHover)
    UI:OnDeactivate(page,ResetHover)
    ResetHover()
    slider._updateFill = UpdateFill
    slider._valueText = valueText
    return AttachPageConditions(page, slider, label, valueText)
end

private.BuildUISlider=BuildSlider
private.UpdateUISliderReadout=UpdateSliderReadout

function UI:Slider(
    page, labelText, ownerID, path, minimum, maximum, step, onChanged)
    local slider = BuildSlider(page, labelText, minimum, maximum, step)
    slider._initializing = true
    slider:SetValue(Settings:Get(path))
    slider._updateFill()
    UpdateSliderReadout(slider, slider:GetValue())
    slider._initializing = nil
    slider:SetScript("OnValueChanged", function(self, value)
        local initializing,epoch=self._initializing,self._optionEpoch
        local function Current()return OptionInputCurrent(self,epoch)end
        if not initializing and not Current()then return end
        local rounded = math.floor(value / step + 0.5) * step
        UpdateSliderReadout(self, rounded)
        if not initializing and not Current()then return end
        self._updateFill()
        if initializing or not Current()then return end
        local desired=private.GetDesiredSetting(path)
        if not Current()then return end
        if rounded ~= desired then
            Commit(ownerID, path, rounded, "options slider")
            if not Current()then return end
            if onChanged then onChanged(rounded) end
            if Current()then UI:PlaySound("SliderTick")end
        end
    end)
    RegisterOptionValueControl(slider, function(self)
        self._initializing = true
        self:SetValue(Settings:Get(path))
        self._updateFill()
        UpdateSliderReadout(self, self:GetValue())
        self._initializing = nil
        if onChanged then onChanged(self:GetValue()) end
    end, path)
    return slider
end

function UI:RecordSlider(
    page, labelText, ownerID, path, field, minimum, maximum, step)
    local slider = BuildSlider(page, labelText, minimum, maximum, step)
    local function Path() return type(path)=="function" and path() or path end
    local record = Settings:Get(Path())
    slider._initializing = true
    slider:SetValue(record[field])
    slider._updateFill()
    UpdateSliderReadout(slider, record[field])
    slider._initializing = nil
    slider:SetScript("OnValueChanged", function(self, value)
        local initializing,epoch=self._initializing,self._optionEpoch
        local function Current()return OptionInputCurrent(self,epoch)end
        if not initializing and not Current()then return end
        local rounded = math.floor(value / step + 0.5) * step
        UpdateSliderReadout(self, rounded)
        if not initializing and not Current()then return end
        self._updateFill()
        if initializing or not Current()then return end
        local currentPath=Path()
        if not Current()then return end
        local desired=private.GetDesiredSetting(currentPath)
        if not Current()then return end
        if rounded ~= desired[field] then
            local nextRecord = private.CopyDesiredSetting(currentPath)
            if not Current()then return end
            nextRecord[field] = rounded
            Commit(ownerID, currentPath, nextRecord, "options record slider")
            if Current()then UI:PlaySound("SliderTick")end
        end
    end)
    RegisterOptionValueControl(slider, function(self)
        local nextRecord = Settings:Get(Path())
        self._initializing = true
        self:SetValue(nextRecord[field])
        self._updateFill()
        UpdateSliderReadout(self, nextRecord[field])
        self._initializing = nil
    end, type(path)=="string" and path or nil)
    return slider
end

function UI:Button(page, labelText, callback, width, designedSize)
    local y = NextY(page, 33)
    local button = BindChild(page,CreateFrame("Button",nil,page,"BackdropTemplate"))
    button:SetSize(width or 180, 25)
    button:SetPoint("TOPLEFT", page, "TOPLEFT", PageX(page), y)
    local captionSize=designedSize
    if captionSize==nil then
        captionSize=OPTION_TEXT_SIZE
    end
    private.StyleUIChromeButton(button, private.NewUIChromeLabel(button,labelText,captionSize,
        function()return button:GetWidth()-(page._uiTargetsSheetPane and not page._uiLandscapePage and not page._uiMinimalActions and 42 or 8)end,true))
    button:SetScript("OnClick",function(...)
        local epoch=button._optionEpoch
        UI:PlaySound("ButtonClick")
        if OptionInputCurrent(button,epoch)then callback(...)end
    end)
    return AttachPageConditions(page, button, button._label)
end

local function StyleEditBox(edit)
    local visual=private.NewUIFeedbackVisual(edit,edit:GetWidth(),edit:GetHeight())
    edit:SetBackdrop(nil)
    visual:SetBackdrop({
        bgFile = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga",
        edgeFile = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\TooltipBorder.tga",
        edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    visual:SetBackdropColor(0.11, 0.11, 0.11, 0.88)
    visual:SetBackdropBorderColor(0.35, 0.35, 0.35, 0.95)
    private.BindUIFeedbackColour(edit,visual,"GetBackdropColor","SetBackdropColor")
    private.BindUIFeedbackColour(edit,visual,"GetBackdropBorderColor","SetBackdropBorderColor")
    function edit:SetBackdropColor(...)visual:SetBackdropColor(...)end
    function edit:SetBackdropBorderColor(...)visual:SetBackdropBorderColor(...)end
    edit:SetTextColor(1, 1, 1, 1)
    edit:SetTextInsets(8, 8, 3, 3)
    private.AttachUITextFeedback(edit,visual,function()return edit._optionEpoch~=nil and OptionInputCurrent(edit,edit._optionEpoch)end)
    local Scene=assert(private.MenuScene,"BlitzFramesTwo Beta: input font scene required")
    local scene=Scene:Of(edit)
    Scene:RegisterFont(scene,edit,{kind="menu",size=OPTION_TEXT_SIZE,flags="",fit="none",public=false},true)
    UI:OnDeactivate(edit, function(self) self:ClearFocus() end)
    edit:HookScript("OnEditFocusGained", function(self)
        self:SetBackdropColor(0.15, 0.15, 0.15, 0.94)
        self:SetBackdropBorderColor(0.78, 0.61, 0.26, 1)
    end)
    edit:HookScript("OnEditFocusLost", function(self)
        self:SetBackdropColor(0.11, 0.11, 0.11, 0.88)
        self:SetBackdropBorderColor(0.35, 0.35, 0.35, 0.95)
    end)
end

function UI:EditBox(page, labelText, width, maxLetters)
    local y = NextY(page, 48)
    local label;label=Caption(page,labelText,MenuPolicy(OPTION_TEXT_SIZE,"single",function()return label:GetWidth()end))
    label:SetWidth(width or 260) label:SetWordWrap(false)
    label:SetTextColor(LABEL[1], LABEL[2], LABEL[3], 1)
    local x = PageX(page)
    label:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
    local edit = BindChild(page,CreateFrame("EditBox",nil,page,"BackdropTemplate"))
    edit:SetSize(width or 260, 24)
    edit:SetPoint("TOPLEFT", page, "TOPLEFT", x, y - 20)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(maxLetters or 48)
    StyleEditBox(edit)
    return AttachPageConditions(page, edit, label)
end

function UI:TextArea(
    page, labelText, width, height, maxLetters, settingsPath)
    local boxHeight = height or 70
    local y = NextY(page, boxHeight + 38)
    local label;label=Caption(page,labelText,MenuPolicy(OPTION_TEXT_SIZE,"single",function()return label:GetWidth()end))
    label:SetWidth(width or 650) label:SetWordWrap(false)
    label:SetTextColor(LABEL[1], LABEL[2], LABEL[3], 1)
    local x = PageX(page)
    label:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
    local edit = BindChild(page,CreateFrame("EditBox",nil,page,"BackdropTemplate"))
    edit:SetSize(width or 650, boxHeight)
    edit:SetPoint("TOPLEFT", page, "TOPLEFT", x, y - 20)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(maxLetters or 1023)
    if edit.SetMultiLine then edit:SetMultiLine(true) end
    StyleEditBox(edit)
    if settingsPath then
        edit:SetText(Settings:Get(settingsPath))
        RegisterOptionValueControl(edit, function(self)
            if not self:HasFocus() then
                self:SetText(Settings:Get(settingsPath))
            end
        end, settingsPath)
    end
    return AttachPageConditions(page, edit, label)
end

function UI:Number(page, labelText, ownerID, path, minimum, maximum, step)
    if self ~= UI or type(minimum) ~= "number" or type(maximum) ~= "number"
       or type(step) ~= "number" or step <= 0 or maximum < minimum then
        error("BlitzBetaCore UI: invalid number box", 2)
    end
    local edit = UI:EditBox(page, labelText, 118, 16)
    edit:SetNumeric(false)
    edit:SetText(tostring(Settings:Get(path)))
    local function CommitValue(self)
        local value = tonumber(self:GetText())
        if not value then
            self:SetText(tostring(Settings:Get(path)))
            return
        end
        value = math.max(minimum, math.min(maximum,
            math.floor(value / step + 0.5) * step))
        self:SetText(tostring(value))
        Commit(ownerID, path, value, "options number")
    end
    edit:SetScript("OnEnterPressed", function(self)
        CommitValue(self)
        self:ClearFocus()
    end)
    edit:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(Settings:Get(path)))
        self:ClearFocus()
    end)
    edit:HookScript("OnEditFocusLost", CommitValue)
    RegisterOptionValueControl(edit, function(self)
        if not self:HasFocus() then
            self:SetText(tostring(Settings:Get(path)))
        end
    end, path)
    return edit
end

-- The macro card's surface: an inset plate with the tooltip border; on the
-- landscape pages the darker, quieter plate without the panel art. Shared by
-- the macro editors and the keybind boxes beside them.
local MACRO_PLATE = {
    bgFile = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga",
    edgeFile = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\TooltipBorder.tga", edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}
local function MacroPlateColour(frame, landscape)
    if landscape then
        frame:SetBackdropColor(0.025, 0.032, 0.043, 0.75)
        frame:SetBackdropBorderColor(0.45, 0.48, 0.51, 0.45)
    else
        frame:SetBackdropColor(0.11, 0.13, 0.15, 0.97)
        frame:SetBackdropBorderColor(0.25, 0.25, 0.25, 0.80)
    end
end
local function StyleMacroPlate(frame, landscape)
    frame:SetBackdrop(MACRO_PLATE)
    MacroPlateColour(frame, landscape)
    if landscape then return end
    local art = frame:CreateTexture(nil, "BACKGROUND", nil, 0)
    art:SetTexture(ROOT .. "PanelBG_16x9_RGBA.tga")
    art:SetPoint("TOPLEFT", 3, -3)
    art:SetPoint("BOTTOMRIGHT", -3, 3)
    art:SetDesaturated(true)
    art:SetAlpha(0.22)
end

-- A block of note text on the macro card's plate, so it reads over the page
-- art. The plate takes the note's place (aligned with the other elements) and
-- the text moves inside it, keeping its size and line length.
function UI:NoteBackdrop(note)
    assert(self==UI,"BlitzFramesTwo Beta: note backdrop UI receiver required")
    local Scene=private.MenuScene
    local scene=Scene:Of(note)
    local page=note:GetParent()
    assert(Scene:Of(page)==scene,"BlitzFramesTwo Beta: note backdrop parent scene required")
    local pad=10
    local function Number(value,positive)
        assert(not issecretvalue(value)and type(value)=="number"and value==value
            and value~=math.huge and value~=-math.huge and(positive and value>0 or not positive and value>=0),
            "BlitzFramesTwo Beta: finite public note geometry required")
        return value
    end
    local point,relative,relativePoint,x,y=note:GetPoint(1)
    local width=Number(note:GetWidth(),true)+pad*2
    local height=Number(note:GetHeight(),false)+pad*2
    local plate=BindChild(page,CreateFrame("Frame",nil,page,"BackdropTemplate"))
    StyleMacroPlate(plate,page._uiLandscapePage==true)
    plate:SetPoint(point,relative,relativePoint,x,y);plate:SetSize(width,height)
    note:SetParent(plate);note:ClearAllPoints();note:SetPoint("TOPLEFT",plate,"TOPLEFT",pad,-pad)
    Scene:AddGeometry(scene,function(_,Current)
        if not Current()then return end
        local requested=width
        plate:SetWidth(requested)
        if not Current()then return end
        note:SetWidth(requested-pad*2)
        if Current()then note:SetHeight(0)end
    end)
    Scene:AddMetrics(scene,function(_,Current)
        if not Current()then return end
        local measured=note:GetStringHeight()
        if not Current()then return end
        local measuredHeight=math.ceil(Number(measured,false))
        note:SetHeight(measuredHeight)
        if Current()then plate:SetHeight(measuredHeight+pad*2)end
    end)
    -- Desired width only. The same scene owns cold/ready geometry and the real
    -- later font/text layout before any height measurement.
    function plate:FitWidth(requested)
        assert(self==plate,"BlitzFramesTwo Beta: note backdrop receiver required")
        Number(requested,true)
        assert(requested>pad*2,"BlitzFramesTwo Beta: note backdrop interior width required")
        return Scene:Geometry(scene,function(Current)if Current()then width=requested end end)
    end
    return plate
end

function UI:MacroEditor(page,ownerID,path,byteLimit)
    assert(self==UI and not issecretvalue(ownerID)and type(ownerID)=="string"
        and not issecretvalue(path)and type(path)=="string"
        and not issecretvalue(byteLimit)and type(byteLimit)=="number"and byteLimit>0 and byteLimit%1==0,
        "BlitzFramesTwo Beta: explicit macro editor contract required")
    local Scene=private.MenuScene
    local parent=Scene:Of(page)
    local route=assert(page._uiRouteOwner,"BlitzFramesTwo Beta: macro route owner required")
    assert(type(route.Fail)=="function"and type(page._uiInputGate)=="function",
        "BlitzFramesTwo Beta: macro route/input owner required")
    local birthActivation,birthRequest=route.activation,route.current
    local state={draft={},action={},revision={},cleanup={},dirty=false}
    local box=CreateFrame("Frame",nil,page,"BackdropTemplate");box:Hide()
    local body,save,counter,entry,cancelParentMetrics
    local Refresh,Count,Load,SetValue
    local remainingFormat,savedCaption
    local function Public(value,kind)
        assert(not issecretvalue(value)and type(value)==kind,"BlitzFramesTwo Beta: public macro metadata required")
        return value
    end
    local function Raw(life)
        return life~=nil and state.life==life and not state.failed and life.lease()
            and route.activation==life.activation and route.current==life.request
    end

    local function Run(op,fn)
        local a, b = fn()

        return a,b
    end
    local function Op(life)
        local op={life=life,epoch=body._optionEpoch,draft=state.draft,revision=state.revision}
        function op:Raw()
            return Raw(life)and body._optionEpoch==self.epoch
                and(self.inputControl==nil or self.inputControl._optionEpoch==self.inputEpoch)and state.draft==self.draft
                and state.revision==self.revision
                and(self.action and state.action==self or not self.action and(self.admission==nil or state.admission==self.admission))
        end
        function op:Current(input)
            if not self:Raw()then return false end
            local ready=life.current()
            if not ready or not self:Raw()then return false end
            if input then
                local enabled=OptionInputCurrent(body,self.epoch)
                if not enabled or not self:Raw()then return false end
            end
            return self:Raw()
        end
        return op
    end
    local function InputOp(life,control)
        local op=Op(life)
        -- Reserve ordering before reentrant readiness/native queries. This
        -- pending admission never replaces an already accepted action.
        local admission={};state.admission=admission;op.admission=admission
        return Run(op,function()
            if not op:Current(true)then return end
            local epoch=control._optionEpoch
            local enabled=OptionInputCurrent(control,epoch)
            if not enabled or not op:Current(true)or control._optionEpoch~=epoch then return end
            op.inputControl,op.inputEpoch=control,epoch
            return op
        end)
    end
    local function Accept(op)
        if not op:Current(true)then return false end
        state.action=op;op.action=true;op.admission=nil
        return true
    end
    local function Read(op,object,method,...)
        if not op:Current(false)then return false end
        local a,b=object[method](object,...)
        if not op:Current(false)then return false end
        return true,a,b
    end
    local function Write(op,object,method,...)
        if not op:Current(false)then return false end
        object[method](object, ...)

        return op:Current(false)
    end
    local function Retire(current)
        if not current()then return end
        local life=state.life
        local primary=state.failed
        state.life=nil;state.writing=nil;state.pending=nil;state.draft={};state.action={};state.revision={}
        local closing={};state.cleanup=closing
        local function Current()return current()and state.life==nil and state.cleanup==closing end

        local function Clean(fn)
            if not Current()then return end
            fn();
        end
        if body then
            Clean(function()body:ClearFocus()end)
            -- Native input can be revoked during partial construction,
            -- before its required decorative owner has been allocated.
            Clean(function()if body._feedback then private.ResetUIFeedback(body)end end)
            Clean(function()body:EnableKeyboard(false)end)
            Clean(function()body:EnableMouse(false)end)
        end
        Clean(function()box:EnableMouse(false)end)
        if save then Clean(function()save._unavailable=true;SetOptionEnabled(save,false)end)end

    end
    do (function()
        -- Locale selection applies after reload. Resolve these immutable
        -- format recipes once; a character notification needs no locale query.
        remainingFormat=Public(Locale:Resolve("%d left"),"string")
        savedCaption=Public(Locale:Resolve("Saved"),"string")
        box._uiMinimalActions=page._uiLandscapePage==true
        box:SetSize(330,104);box:SetPoint("TOPLEFT",page,"TOPLEFT",PageX(page),NextY(page,116))
        StyleMacroPlate(box,page._uiLandscapePage==true)
        entry=private.NewMenuEntry(box,parent,function()end,false,{
            cold=function(Current)Retire(Current)end,
            depart=function(Current)Retire(Current)end,
            ready=function(Current)
                if state.failed then error(state.failed.cause,0)end
                local life={current=Current,lease=entry:CaptureLease(),activation=route.activation,request=route.current}
                state.life=life;state.dirty=false;state.profile=nil
                Refresh()
                local op=Op(life)
                Run(op,function()
                    if not op:Current(false)then return end
                    if not Write(op,body,"EnableKeyboard",true)then return end
                    if not Write(op,body,"EnableMouse",true)then return end
                    if not Write(op,box,"EnableMouse",true)then return end
                    Count(op)
                end)
            end,
            failed=function(Current,errorValue)
                if Current()then
                    local life=state.life or state.opening
                    state.failed={cause=errorValue}
                    if life and route.activation==life.activation and route.current==life.request then route.Fail(route, errorValue)end
                end
            end,
        })
        local first;first=Caption(box,"/cleartarget",MenuPolicy(11,"single",function()return first:GetWidth()end));first:SetPoint("TOPLEFT",10,-8)
        local second;second=Caption(box,"/targetexact <this player>",MenuPolicy(11,"single",function()return second:GetWidth()end));second:SetPoint("TOPLEFT",first,"BOTTOMLEFT",0,-2)
        local last;last=Caption(box,"/targetlasttarget",MenuPolicy(11,"single",function()return last:GetWidth()end));last:SetPoint("BOTTOMLEFT",10,8)
        for _,line in ipairs({first,second,last})do
            line:SetWidth(310) line:SetWordWrap(false)
            line:SetTextColor(HOVER[1],HOVER[2],HOVER[3],1)
        end
        local scroll=BindChild(box,CreateFrame("ScrollFrame",nil,box,"UIPanelScrollFrameTemplate"))
        scroll:SetPoint("TOPLEFT",second,"BOTTOMLEFT",0,-4);scroll:SetSize(286,46)
        assert(not issecretvalue(scroll.ScrollBar)and(type(scroll.ScrollBar)=="table"or type(scroll.ScrollBar)=="userdata"),
            "BlitzFramesTwo Beta: native macro scrollbar required")
        scroll.ScrollBar:Hide()
        body=BindChild(scroll,CreateFrame("EditBox",nil,scroll));body:SetMultiLine(true);body:SetAutoFocus(false)
        -- Unlimited editing preserves descriptor-valid existing text. The
        -- explicit byte budget is enforced on Save, never by native truncation.
        body:SetMaxLetters(0);body:SetWidth(282);body:EnableKeyboard(false);body:EnableMouse(false)
        Scene:RegisterFont(entry.scene,body,{kind="game",size=11,flags="",fit="none",public=false},true)
        scroll:SetScrollChild(body)
        local bodyVisual=CreateFrame("Frame",nil,scroll)
        bodyVisual:SetSize(286,46)bodyVisual:SetPoint("CENTER",scroll,"CENTER")
        private.BindUIFeedbackVisual(body,bodyVisual)
        private.AttachUITextFeedback(body,bodyVisual,function()
            local life=state.life
            return Raw(life)and Op(life):Current(true)
        end,box)
        -- Native content, canonical menu font. Counter edits must not dirty the
        -- scene and revoke text-input readiness/focus on every character.
        counter=box:CreateFontString(nil,"OVERLAY");Scene:Bind(entry.scene,counter)
        Scene:RegisterFont(entry.scene,counter,{kind="menu",size=11,flags="",fit="none",public=false},true)
        counter:SetPoint("BOTTOMRIGHT",-10,8);counter:SetJustifyH("RIGHT");counter:SetTextColor(HOVER[1],HOVER[2],HOVER[3],1)
        save=BindChild(box,CreateFrame("Button",nil,box,"BackdropTemplate"));save:SetSize(64,20);save:SetPoint("BOTTOMRIGHT",-70,6)
        private.StyleUIChromeButton(save,private.NewUIChromeLabel(save,"Save",OPTION_TEXT_SIZE,function()return save:GetWidth()-8 end,true))
        Count=function(op)
            if not op:Current(false)then return end
            local value=Public(state.value,"string")
            local text
            if state.saved then text=savedCaption
            else text=string.format(remainingFormat,byteLimit-#value)end
            if not op:Current(false)then return end
            if not Write(op,counter,"SetText",text)then return end
            save._unavailable=#value>byteLimit
            local rule=save._optionEnableRule
            local enabled=true
            if rule then enabled=EvaluateOptionRule(rule)end
            if op:Current(false)then SetOptionEnabled(save,enabled)end
        end
        SetValue=function(op,value)
            if not op:Current(false)then return false end
            Public(value,"string")
            state.value=value;state.dirty=false;state.saved=false;state.draft={};state.revision={}
            op.draft,op.revision=state.draft,state.revision
            local writing={op=op,value=value};state.writing=writing
            local wrote=Write(op,body,"SetText",value)
            if state.writing==writing then state.writing=nil end
            return wrote
        end
        Load=function(op,profile)
            local good,value=Read(op,Settings,"Get",path);if not good then return end;Public(value,"string")
            local good,after=Read(op,Settings,"GetActiveProfile");if not good then return end;Public(after,"string")
            if after~=profile then return end
            state.profile=profile
            if SetValue(op,value)and op:Current(false)then Count(op)end
        end
        Refresh=function(_,sections,paths)
            local life=state.life;if not Raw(life)then return end
            local op=Op(life)
            Run(op,function()
                local good,profile=Read(op,Settings,"GetActiveProfile");if not good then return end;Public(profile,"string")
                if state.pending and state.pending.profile==profile then
                    local good,published=Read(op,Settings,"Get",path);if not good then return end;Public(published,"string")
                    local authoritative=paths~=nil and paths[path]==true
                        or paths==nil and sections~=nil and sections[private.GetSettingSection(path)]==true
                    if published~=state.pending.value and not authoritative then Count(op);return end
                    state.pending=nil
                    if state.dirty then Count(op)else Load(op,profile)end
                    return
                end
                if state.profile~=profile then state.pending=nil;Load(op,profile)
                elseif not state.dirty then Load(op,profile)
                elseif op:Current(false)then Count(op)end
            end)
        end
        body:SetScript("OnTextChanged",function(_,userInput)
            local life=state.life;if not Raw(life)then return end
            local op=Op(life)
            Run(op,function()
                Public(userInput,"boolean")
                -- A native buffer notification can arrive while an owned font
                -- relayout is pending. It records a draft, never a backend edit.
                local epoch=body._optionEpoch;local value=body:GetText()
                if not op:Raw()or body._optionEpoch~=epoch then return end
                Public(value,"string")
                local writing=state.writing
                if not userInput and writing and writing.value==value and writing.op:Raw()then return end
                state.value=value;state.dirty=true;state.saved=false;state.draft={};state.revision={};state.action={}
                Count(Op(life))
            end)
        end)
        local function Focus()
            local life=state.life;if not Raw(life)then return end
            local op=InputOp(life,body);if not op then return end
            Run(op,function()
                if Accept(op)and Write(op,body,"SetFocus")then Count(op)end
            end)
        end
        body:SetScript("OnMouseDown",Focus);box:SetScript("OnMouseDown",Focus)
        body:SetScript("OnEscapePressed",function()
            local life=state.life;if not Raw(life)then return end
            local op=InputOp(life,body);if not op then return end
            Run(op,function()
                local good,profile=Read(op,Settings,"GetActiveProfile");if not good then return end;Public(profile,"string")
                if profile~=state.profile or not Accept(op)then return end
                Load(op,profile)
                if op:Current(true)then Write(op,body,"ClearFocus")end
            end)
        end)
        save:SetScript("OnClick",function()
            local life=state.life;if not Raw(life)then return end
            local op=InputOp(life,save);if not op then return end
            Run(op,function()
                local good,value=Read(op,body,"GetText");if not good then return end;Public(value,"string")
                if #value>byteLimit then return end
                value=value:gsub("^%s+",""):gsub("%s+$","")
                local profile=state.profile
                local good,guard,reason=Read(op,Settings,"CaptureInputGuard",ownerID,profile)
                if not good then return end
                if guard==nil then Public(reason,"string");assert(reason=="input_changed","BlitzFramesTwo Beta: macro input rejection required");return end
                Public(guard,"table")
                local good,tx,reason=Read(op,Settings,"Begin",ownerID,"mouse-over macro body",guard)
                if not good then return end
                if tx==nil then Public(reason,"string");assert(reason=="input_changed","BlitzFramesTwo Beta: macro transaction rejection required");return end
                Public(tx,"table")
                if not op:Current(true)then return end
                tx:Set(path,value) -- Lua staging only; it has no native resource effect.
                if not op:Current(true)then return end
                local good,accepted,reason=Read(op,tx,"Commit");if not good then return end
                Public(accepted,"boolean")
                if not accepted then Public(reason,"string");assert(reason=="input_changed","BlitzFramesTwo Beta: macro commit rejection required");return end
                assert(not issecretvalue(reason)and reason==nil,"BlitzFramesTwo Beta: accepted macro commit carries rejection")
                local good,active=Read(op,Settings,"GetActiveProfile");if not good then return end;Public(active,"string")
                if active~=profile or not Accept(op)then return end
                if not SetValue(op,value)then return end
                state.pending={profile=profile,value=value}
                if not Write(op,body,"ClearFocus")then return end
                state.saved=true;Count(op)
            end)
        end)
        RegisterOptionValueControl(body,Refresh,path)
        AttachPageConditions(page,body);AttachPageConditions(page,save)
        save._unavailable=true;SetOptionEnabled(save,false);box:EnableMouse(false)
        Scene:AddMetrics(parent,function(_,Current)
            if not Current()then return end
            if state.failed then error(state.failed.cause,0)end
            -- Parent native OnShow precedes its Scene activation. Its genuine
            -- layout boundary starts/rearms this child; no readiness polling.
            state.opening={activation=route.activation,request=route.current}
            entry:Show(false,function()end)
        end)
        Scene:AddMetrics(entry.scene,function(_,Current)
            local life=state.life
            if not Raw(life)or not Current()or not Raw(life)or state.value==nil then return end
            -- After the native visibility/layout boundary, snapshot the latest
            -- draft. Formatting is pure Lua over immutable locale recipes; no
            -- further native query can make this scalar snapshot obsolete.
            local op=Op(life)
            Run(op,function()
                local value=Public(state.value,"string")
                local text
                if state.saved then text=savedCaption
                else text=string.format(remainingFormat,byteLimit-#value)end
                if not op:Raw()then return end
                counter.SetText(counter, text)

            end)
        end)
        box.body,box.save,box.counter=body,save,counter
    end)() end

    return box
end

-- The stock picker is one shared native resource. Every requested opening is
-- deferred once, so an older stock Okay/Cancel continuation cannot hide it.
local colourRegistration,colourPhysical,colourRequested,colourAdmission,colourAccepted
local colourNativeEpoch={}
local colourNativeReads=0
local function ColourSetupStamp(picker)
    -- Stock Setup creates this public table before invoking a swatch. Its
    -- identity dates that Setup without inspecting any RGB/opacity contents.
    local stamp=picker.previousValues
    assert(not issecretvalue(stamp)and(stamp==nil or type(stamp)=="table"),
        "BlitzFramesTwo Beta: native colour setup stamp required")
    return stamp
end
local function ColourPicker(requireReady)
    local picker=ColorPickerFrame
    assert(not issecretvalue(picker)and(type(picker)=="table"or type(picker)=="userdata"),
        "BlitzFramesTwo Beta: native colour picker required")
    if colourRegistration then
        assert(colourRegistration.frame==picker,"BlitzFramesTwo Beta: native colour picker identity changed")
        -- Admission may reenter while native hooks are registering. It only
        -- borrows identity; deferred Setup requires completed registration.
        assert(not requireReady or colourRegistration.phase=="ready",
            "BlitzFramesTwo Beta: native colour registration is not ready")
        return picker
    end
    local registration={frame=picker,phase="registering"};colourRegistration=registration
    do (function()
        picker:HookScript("OnHide",function()
            local own=colourPhysical
            if own then own:Hidden()end
        end)
        hooksecurefunc(picker,"SetupColorPickerAndShow",function()
            if colourPhysical==nil and colourRequested==nil and colourNativeReads==0 then return end
            local epoch={};colourNativeEpoch=epoch
            local pending=colourRequested -- Snapshot before old cleanup can reenter.
            local own=colourPhysical
            if own then own:Observe()end
            if pending and colourRequested==pending and not pending.installed and not pending.retired then
                local stamp=ColourSetupStamp(picker)
                if colourNativeEpoch~=epoch or pending.retired or colourRequested~=pending then return end
                -- A request made inside this Setup already observed its fresh
                -- stamp. Only a genuinely later Setup supersedes that request.
                if stamp~=pending.nativeSetup then pending:Observe()end
            end
        end)
    end)() end

    registration.phase="ready"
    return picker
end

function UI:Colour(page,label,ownerID,prefix,width)
    assert(self==UI and not issecretvalue(ownerID)and type(ownerID)=="string"
        and not issecretvalue(prefix)and type(prefix)=="string",
        "BlitzFramesTwo Beta: explicit colour contract required")
    if width==nil then width=150 end -- Authored optional control geometry.
    assert(not issecretvalue(width)and type(width)=="number"and width>0 and width<math.huge,
        "BlitzFramesTwo Beta: colour width required")
    local Scene=private.MenuScene
    local route=assert(page._uiRouteOwner,"BlitzFramesTwo Beta: colour route required")
    assert(type(route.Fail)=="function"and type(page._uiInputGate)=="function",
        "BlitzFramesTwo Beta: colour failure/input owner required")
    local state={}
    local button=UI:Button(page,label,function()end,width);button:SetHeight(28)
    local scene=Scene:Of(button)
    local function RootOwn(own)return route.activation==own.activation and route.current==own.request end
    local function Raw(own)
        return not own.retired and state.session==own and colourRequested==own
            and button._optionEpoch==own.epoch and own.lease()and RootOwn(own)
    end
    local function Input(own)
        if not Raw(own)then return false end
        local enabled=OptionInputCurrent(button,own.epoch)
        if not enabled or not Raw(own)then return false end
        local rule=button._optionEnableRule
        if rule then
            local allowed=EvaluateOptionRule(rule)
            if not allowed or not Raw(own)then return false end
        end
        return Raw(own)
    end
    local function NativeOwn(own)
        local epoch=colourNativeEpoch
        -- Owed retirement may have cleared the active pointers already. Keep
        -- observing native replacement while borrowing its ownership metadata.
        colourNativeReads=colourNativeReads+1
        local info = (function()return own.picker:GetExtraInfo()end)()
        colourNativeReads=colourNativeReads-1

        if colourNativeEpoch~=epoch then return false end
        -- Only our public token grants ownership. Foreign opaque metadata is
        -- never compared/keyed or used as colour data; relinquish our lease.
        if issecretvalue(info)then return false end
        return info==own.token
    end

    local function Retire(own,intent,primary,alreadyHidden)
        if own.retired then return end
        own.retired=true
        if state.session==own then state.session=nil end
        if colourRequested==own then colourRequested=nil end
        if colourPhysical==own then colourPhysical=nil end

        local function Attempt(fn,native)
            fn()

        end
        if own.edit then
            Attempt(function()
                local accepted,reason
                if intent=="confirm"then accepted,reason=own.edit:Confirm()
                else accepted,reason=own.edit:Cancel()end
                assert(not issecretvalue(accepted)and type(accepted)=="boolean",
                    "BlitzFramesTwo Beta: explicit colour settlement required")
                if not accepted then assert(not issecretvalue(reason)and reason=="input_changed","BlitzFramesTwo Beta: colour rejection required")
                else assert(not issecretvalue(reason)and reason==nil,"BlitzFramesTwo Beta: accepted colour settlement carries rejection")end
            end)
        end
        if own.picker and not alreadyHidden then
            Attempt(function()
                if NativeOwn(own)then colourNativeEpoch={};own.picker:Hide()end
            end,true)
        end

    end
    local function Run(own,fn)
        local a, b = fn()

        return a,b
    end
    local function Active(own)
        if not Input(own)then return false end
        local current=own.edit:IsCurrent()
        assert(not issecretvalue(current)and type(current)=="boolean","BlitzFramesTwo Beta: colour lease state required")
        return current and Input(own)
    end
    local function Refresh()
        local own=state.session
        if not own then return end
        Run(own,function()
            if not Active(own)then Retire(own,"cancel")return end
            if own.installed and not NativeOwn(own)then Retire(own,"cancel")end
        end)
    end
    local function Open()
        -- Mint admission before sound/readiness queries; a rejected attempt
        -- does not replace the accepted session or its native callbacks.
        local admission={};state.admission=admission;colourAdmission=admission
        local epoch=button._optionEpoch;local lease=Scene:CaptureLease(scene)
        local activation,request=route.activation,route.current
        local function Current()
            if state.admission~=admission or colourAdmission~=admission or button._optionEpoch~=epoch
                or route.activation~=activation or route.current~=request or not lease()then return false end
            local enabled=OptionInputCurrent(button,epoch)
            return enabled and state.admission==admission and colourAdmission==admission
                and button._optionEpoch==epoch and route.activation==activation and route.current==request and lease()
        end
        local own
        do (function()
            UI:PlaySound("ButtonClick")
            if not Current()then return end
            local picker=ColourPicker(false)
            if not Current()then return end
            local nativeSetup=ColourSetupStamp(picker)
            if not Current()then return end
            local previous=colourRequested
            if previous then previous:Close()end
            if not Current()then return end
            local profile=Settings:GetActiveProfile()
            if not Current()then return end
            assert(not issecretvalue(profile)and type(profile)=="string","BlitzFramesTwo Beta: colour profile required")
            local edit,red,green,blue=Settings:BeginColourEdit(ownerID,prefix,profile)
            if edit==nil then
                assert(not issecretvalue(red)and red=="input_changed","BlitzFramesTwo Beta: colour opening rejection required")
                return
            end
            local accepted={}
            own={edit=edit,token={},epoch=epoch,lease=lease,picker=picker,nativeSetup=nativeSetup,
                activation=activation,request=request,accepted=accepted}
            if not Current()then Retire(own,"cancel")return end
            state.session,colourRequested,colourAccepted=own,own,accepted
            function own:Close()return Run(self,function()Retire(self,"cancel")end)end
            function own:Observe()
                if self.retired then return end
                return Run(self,function()if not NativeOwn(self)then Retire(self,"cancel")end end)
            end
            function own:Hidden()
                if self.retired then return end
                return Run(self,function()
                    if Active(self)and NativeOwn(self)then Retire(self,"confirm",nil,true)
                    else Retire(self,"cancel",nil,true)end
                end)
            end
            UI:Defer("native-colour-picker",function()
                if own.retired then return end
                Run(own,function()
                    if not Active(own)then Retire(own,"cancel")return end
                    own.picker=ColourPicker(true)
                    if not Active(own)then Retire(own,"cancel")return end
                    -- Cleanup/Store admission can itself invoke a later
                    -- foreign Setup while no root physical owner exists yet.
                    -- Fence that entire interval before replacing the widget.
                    local stamp=ColourSetupStamp(own.picker)
                    if not Active(own)or stamp~=own.nativeSetup then Retire(own,"cancel")return end
                    own.installed=true;colourPhysical=own;colourNativeEpoch={}
                    local info={r=red,g=green,b=blue,hasOpacity=false,extraInfo=own.token}
                    info.swatchFunc=function()
                        if own.retired then return end
                        Run(own,function()
                            if not Active(own)or not NativeOwn(own)then Retire(own,"cancel")return end
                            local r,g,b=own.picker:GetColorRGB()
                            if not Active(own)or not NativeOwn(own)then return end
                            local accepted,reason=own.edit:Preview(r,g,b)
                            if own.retired then return end
                            assert(not issecretvalue(accepted)and type(accepted)=="boolean","BlitzFramesTwo Beta: colour preview receipt required")
                            if not accepted then assert(not issecretvalue(reason)and reason=="input_changed","BlitzFramesTwo Beta: colour preview rejection required");Retire(own,"cancel")
                            else assert(not issecretvalue(reason)and reason==nil,"BlitzFramesTwo Beta: accepted colour preview carries rejection")end
                        end)
                    end
                    info.cancelFunc=function()
                        if own.retired then return end
                        Run(own,function()Retire(own,"cancel")end)
                    end
                    own.picker.SetupColorPickerAndShow(own.picker, info)

                    if own.retired then
                        -- Setup may continue with Show after its synchronous
                        -- swatch callback retired this session. Hide only that
                        -- exact old native token, never the pending successor.
                        if NativeOwn(own)then colourNativeEpoch={};own.picker:Hide()end
                    elseif not Active(own)or not NativeOwn(own)then Retire(own,"cancel")end
                end)
            end)
        end)() end

    end
    button:SetScript("OnClick",Open)
    RegisterOptionValueControl(button,Refresh,nil)
    UI:OnDeactivate(button,function()
        state.admission=nil
        local own=state.session
        if own then own:Close()end
    end)
    return button
end

function UI:Help(control,title,body,width)
    assert(self==UI and not issecretvalue(title)and type(title)=="string"
        and not issecretvalue(body)and type(body)=="string",
        "BlitzFramesTwo Beta: public authored help copy required")
    if width==nil then width=350 end -- Authored default card, never a saved-value substitute.
    assert(not issecretvalue(width)and type(width)=="number"and width==width
        and width>28 and width<math.huge,"BlitzFramesTwo Beta: help width required")
    local Scene=private.MenuScene
    local parent=Scene:Of(control)
    assert(type(control.IsEnabled)=="function","BlitzFramesTwo Beta: enabled help control required")
    local lease=Scene:CaptureLease(parent)
    local card,entry,text
    do (function()
        card=CreateFrame("Frame",nil,UIParent,"BackdropTemplate")
        card:Hide()
        card._uiOwner=control
        entry=private.NewMenuEntry(card,parent,function(_,current,Read,Write)
            local ok,scale=Read(current,control,"GetEffectiveScale");if not ok then return end
            local ok,uiScale=Read(current,UIParent,"GetEffectiveScale");if not ok then return end
            assert(not issecretvalue(scale)and type(scale)=="number"and scale>0 and scale<math.huge
                and not issecretvalue(uiScale)and type(uiScale)=="number"and uiScale>0 and uiScale<math.huge,
                "BlitzFramesTwo Beta: public help scale required")
            if not Write(current,card,"SetScale",scale/uiScale)then return end
            Write(current,text,"SetHeight",0)
        end,function(_,current,Read,Write)
            local ok,height=Read(current,text,"GetStringHeight");if not ok then return end
            assert(not issecretvalue(height)and type(height)=="number"and height==height
                and height>=0 and height<math.huge,"BlitzFramesTwo Beta: public help height required")
            height=58+math.max(34,math.ceil(height))
            local ok,previous=Read(current,card,"GetHeight");if not ok then return end
            if previous~=height then Write(current,card,"SetHeight",height)end
        end,{
            cold=function(current,_,Write)Write(current,card,"SetAlpha",0)end,
            ready=function(current,_,Write)Write(current,card,"SetAlpha",1)end,
            depart=function(current,_,_,Write)Write(current,card,"SetAlpha",0)end,
        })
        card._menuEntry=entry
        card:SetClampedToScreen(true);card:EnableMouse(false);card:SetWidth(width)
        card:SetPoint("BOTTOM",control,"TOP",0,12);card:SetFrameStrata("TOOLTIP")
        card:SetBackdrop({bgFile="Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga",
            edgeFile="Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\TooltipBorder.tga",edgeSize=12,
            insets={left=3,right=3,top=3,bottom=3}})
        card:SetBackdropColor(.11,.13,.15,.97);card:SetBackdropBorderColor(.25,.25,.25,.80)
        local art=card:CreateTexture(nil,"BACKGROUND")
        art:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\PanelBG_16x9_RGBA.tga")
        art:SetPoint("TOPLEFT",card,"TOPLEFT",3,-3);art:SetPoint("BOTTOMRIGHT",card,"BOTTOMRIGHT",-3,3)
        art:SetDesaturated(true);art:SetAlpha(.22)
        local head=Caption(card,title,MenuPolicy(14,"single",function()return card:GetWidth()-28 end))
        head:SetPoint("TOPLEFT",card,"TOPLEFT",14,-14);head:SetPoint("TOPRIGHT",card,"TOPRIGHT",-14,-14)
        head:SetJustifyH("CENTER");head:SetTextColor(1,.92,.72)
        private.AddUIDoubleRule(card,-33)
        text=Caption(card,body,MenuPolicy(14,"wrap",function()return card:GetWidth()-28 end))
        text:SetPoint("TOPLEFT",card,"TOPLEFT",14,-44);text:SetPoint("TOPRIGHT",card,"TOPRIGHT",-14,-44)
        text:SetWordWrap(true);text:SetSpacing(3);text:SetTextColor(.80,.78,.74)
        card.body=text
        local function Hide()entry:Hide()end
        control:HookScript("OnEnter",function()
            local enabled=control:IsEnabled()
            assert(not issecretvalue(enabled)and type(enabled)=="boolean",
                "BlitzFramesTwo Beta: help enabled state must be public")
            if enabled then entry:Show(true,function()end)end
        end)
        control:HookScript("OnLeave",Hide);control:HookScript("OnDisable",Hide)
        UI:OnDeactivate(control,Hide)
        assert(lease(),"BlitzFramesTwo Beta: help construction cancelled")
    end)() end

    control.helpTip=card
    return control
end

local function ModifiedBindingKey(key,Current)
    if not Current()then return nil end
    assert(not issecretvalue(key)and type(key)=="string","BlitzFramesTwo Beta: public binding key required")
    if key=="LSHIFT"or key=="RSHIFT"or key=="LCTRL"or key=="RCTRL"or key=="LALT"or key=="RALT"then return nil end
    local prefix=""
    for _,part in ipairs({{IsControlKeyDown,"CTRL-"},{IsAltKeyDown,"ALT-"},{IsShiftKeyDown,"SHIFT-"}})do
        if not Current()then return nil end
        local held=part[1]()
        if not Current()then return nil end
        assert(not issecretvalue(held)and type(held)=="boolean","BlitzFramesTwo Beta: public native modifier state required")
        if held then prefix=prefix..part[2]end
    end
    return prefix..key
end

local activeBindingCapture
local bindingCaptureIntent={}
local bindingAdmission={}
function UI:Binding(page, labelText, bindingID, caption, native)
    assert(self==UI and not issecretvalue(labelText)and type(labelText)=="string"
        and not issecretvalue(bindingID)and type(bindingID)=="string"and bindingID~=""
        and not issecretvalue(caption)and type(caption)=="string"
        and not issecretvalue(native)and(native==nil or type(native)=="table"and getmetatable(native)==nil),
        "BlitzFramesTwo Beta: explicit binding constructor contract required")
    if native then
        for _,method in ipairs({"read","begin","cancel","write"})do
            assert(not issecretvalue(native[method])and type(native[method])=="function",
                "BlitzFramesTwo Beta: native binding adapter method required")
        end
    end
    local y = NextY(page, 136)
    local label;label=Caption(page,labelText,MenuPolicy(OPTION_TEXT_SIZE,"single",function()return label:GetWidth()end))
    label:SetWidth(page._controlWidth or (COLUMN_WIDTH-70)) label:SetWordWrap(false)
    local x = PageX(page)
    label:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
    label:SetTextColor(1, 0.92, 0.72)
    local rule = private.AddUIKeybindRule(label)
    local button = BindChild(page,CreateFrame("Button",nil,page,"BackdropTemplate"))
    button:SetSize(100, 30)
    button:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -12)
    private.StyleUIChromeButton(button, private.NewUIChromeLabel(button,"",OPTION_TEXT_SIZE,
        function()return button:GetWidth()-(page._uiTargetsSheetPane and not page._uiLandscapePage and not page._uiMinimalActions and 42 or 8)end,true))
    -- The macro card's plate instead of the button art; the hover glow stays,
    -- and a press darkens the plate.
    if button._minimalArt then button._minimalArt:Hide() end
    local landscape = page._uiLandscapePage == true
    button:SetBackdrop(nil)
    local bindingVisual=button._actionVisual
    StyleMacroPlate(bindingVisual,landscape)
    -- Minimal chrome has no backdrop colour bindings; the plate declares them.
    if button._minimalArt then
        private.BindUIFeedbackColour(button,bindingVisual,"GetBackdropColor","SetBackdropColor")
        private.BindUIFeedbackColour(button,bindingVisual,"GetBackdropBorderColor","SetBackdropBorderColor")
    end
    local mode=Caption(page,caption,MenuPolicy(11,"wrap",function()return 220 end))
    mode:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -7)
    mode:SetWidth(220)
    mode:SetWordWrap(true)
    local hint=Caption(page,"click to bind  |  Esc cancels",{kind="mixed",size=11,flags="",fit="none",public=false})
    -- It can name the binding a key would replace (the game's name for it).
    hint:SetPoint("TOPLEFT", mode, "BOTTOMLEFT", 0, -4)
    hint:SetTextColor(HINT[1], HINT[2], HINT[3], 1)
    -- A native row with no caption (the pings') puts its hint under the key.
    if native and caption==""then
        private.MenuScene:Include(private.MenuScene:Of(mode),mode,false)
        mode:Hide()
        hint:ClearAllPoints()
        hint:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -6)
    end
    local armGlow = button:CreateTexture(nil, "OVERLAY", nil, 6)
    armGlow:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga")
    armGlow:SetAllPoints(button)
    armGlow:SetBlendMode("ADD")
    armGlow:SetVertexColor(0.80, 0.22, 0.16, 0.25)
    armGlow:Hide()
    -- Wheel delivery follows the hovered native frame. While this row owns
    -- capture, cover the settings window without taking mouse clicks or keys.
    -- Parenting to the key button also withdraws this area on page retirement.
    local wheelCapture=CreateFrame("Frame",nil,button)
    wheelCapture:Hide()
    wheelCapture:SetAllPoints(assert(private.shell,"BlitzFramesTwo Beta: binding shell required"))
    wheelCapture:SetFrameStrata("FULLSCREEN_DIALOG")
    wheelCapture:EnableMouse(false)
    local route=assert(page._uiRouteOwner,"BlitzFramesTwo Beta: binding route owner required")
    local state={refresh={},cleanup={}}
    local constructing=true
    local Refresh,Stop
    local function ViewCurrent(epoch)
        if button._optionEpoch~=epoch then return false end
        return private.IsUIPageActive(button)and button._optionEpoch==epoch
    end
    local function Raw(own)return own~=nil and state.capture==own and own.active end
    local function Input(own)
        return Raw(own)and activeBindingCapture==button and bindingCaptureIntent==own.intent
            and OptionInputCurrent(button,own.epoch)and Raw(own)and bindingCaptureIntent==own.intent
    end
    local function Guard(own,fn)
        local a = fn()

        return a
    end
    Refresh=function()
        if state.capture then return end
        local epoch=button._optionEpoch
        if not constructing and not ViewCurrent(epoch)then return end
        local request={};state.refresh=request

        local function Current()return state.capture==nil and state.refresh==request and(constructing or ViewCurrent(epoch))end
        do (function()
            local key
            if native then key=native.read()else key=Settings:GetAccountKey(bindingID)end
            if not Current()then return end
            assert(not issecretvalue(key)and(key==nil or type(key)=="string"),"BlitzFramesTwo Beta: public native/account key required")
            if key==nil then
                local text=Locale:Resolve("Not Bound")
                if Current()then button:SetText(text)end
            elseif Current()then button:SetVerbatimText(key)end
        end)() end

    end
    Stop=function()
        local closingIntent=bindingCaptureIntent
        local own=state.capture
        state.capture=nil
        if own then own.active=false end
        button._capturing=nil
        if activeBindingCapture==button then activeBindingCapture=nil end
        local closing={};state.cleanup=closing
        local function Current()return state.capture==nil and state.cleanup==closing end
        local function Clean(fn)
            if not Current()then return end
            fn()

        end
        if native and own then Clean(native.cancel)end
        Clean(function()button:EnableKeyboard(false)end)
        Clean(function()button:EnableMouseWheel(false)end)
        Clean(function()wheelCapture:EnableMouseWheel(false)end)
        Clean(function()wheelCapture:Hide()end)
        -- The ending key is still in native dispatch. Disabled keyboard capture
        -- needs no propagation reset; keep that captured key out of the game.
        Clean(function()button:SetPropagateKeyboardInput(false)end)
        Clean(function()armGlow:Hide()end)
        if own and Current()and ViewCurrent(own.epoch)and bindingCaptureIntent==closingIntent then
            Clean(function()
                local text=Locale:Resolve("click to bind  |  Esc cancels")
                if Current()and ViewCurrent(own.epoch)then hint:SetText(text)end
            end)
            Clean(Refresh)
        elseif own and Current()and ViewCurrent(own.epoch)then
            -- A newer accepted capture superseded this cleanup. A fresh event
            -- projection may update idle labels; old cleanup does not query.
            Clean(private.InvalidateNativeBindingLabels)
        end
    end
    local function Finish(own,key)
        if not Input(own)then return end
        if native then
            -- NativeSlot mutation/journal is a separate required next batch;
            -- this layer owns input admission and the exact returned outcome.
            local accepted,message=native.write(key,function()return Input(own)end)
            if not Input(own)then return end
            assert(not issecretvalue(accepted)and type(accepted)=="boolean","BlitzFramesTwo Beta: native binding acceptance boolean required")
            if not accepted then
                assert(not issecretvalue(message)and type(message)=="string","BlitzFramesTwo Beta: native binding rejection text required")
                hint:SetText(message);return
            end
        else
            Settings:SetAccountKey(bindingID,key) -- void queued account API
            if not Input(own)then return end
        end
        Stop()
        if bindingCaptureIntent==own.intent and ViewCurrent(own.epoch)then UI:PlaySound("Toggle")end
    end
    RegisterOptionValueControl(button,Refresh)
    UI:TrackNativeBindingControl(button)
    button._cancelCapture=function()return Stop()end
    button._bindingControl=true
    button:SetScript("OnClick",function(self)
        local epoch=self._optionEpoch
        local previousAdmission=bindingAdmission
        if not OptionInputCurrent(self,epoch)or bindingAdmission~=previousAdmission then return end
        if state.capture then
            bindingAdmission={};bindingCaptureIntent={}
            return Stop()
        end
        local admission={epoch=epoch,activation=route.activation,request=route.current,intent=bindingCaptureIntent}
        bindingAdmission=admission
        local function Admitted()return bindingAdmission==admission and OptionInputCurrent(self,epoch)end
        if native then
            local combat = (function()
                local value=InCombatLockdown()
                if not Admitted()then return false end
                assert(not issecretvalue(value)and type(value)=="boolean","BlitzFramesTwo Beta: public binding combat state required")
                return value
            end)()

            if not Admitted()then return end
            if combat then
                local text=Locale:Resolve("Cannot change bindings in combat")
                if Admitted()then hint:SetText(text)end
                return
            end
        end
        if not Admitted()then return end
        local intent={};bindingCaptureIntent=intent
        if activeBindingCapture then activeBindingCapture._cancelCapture()end
        if bindingCaptureIntent~=intent or not OptionInputCurrent(self,epoch)then return end
        local own={active=true,epoch=epoch,intent=intent,activation=route.activation,request=route.current}
        state.capture=own;self._capturing=own;activeBindingCapture=self
        return Guard(own,function()
            if native then
                native.begin(function()return Input(own)end)
                if not Input(own)then return end
            end
            self:EnableKeyboard(true)
            if not Input(own)then return end
            wheelCapture:EnableMouseWheel(true)
            if not Input(own)then return end
            wheelCapture:Show()
            if not Input(own)then return end
            armGlow:Show()
            if not Input(own)then return end
            local text=Locale:Resolve("Press a key")
            if not Input(own)then return end
            self:SetText(text)
            if not Input(own)then return end
            text=Locale:Resolve("Esc cancels  |  Backspace clears")
            if Input(own)then hint:SetText(text)end
        end)
    end)
    button:SetScript("OnKeyDown",function(self,key)
        local own=state.capture;if not own then return end
        return Guard(own,function()
            if not Input(own)then if Raw(own)then Stop()end;return end
            assert(not issecretvalue(key)and type(key)=="string","BlitzFramesTwo Beta: public captured keyboard key required")
            self:SetPropagateKeyboardInput(false)
            if not Input(own)then return end
            if key=="ESCAPE"then return Stop()end
            if key=="BACKSPACE"or key=="DELETE"then return Finish(own,nil)end
            local modified=ModifiedBindingKey(key,function()return Input(own)end)
            if Input(own)and modified~=nil then return Finish(own,modified)end
        end)
    end)
    wheelCapture:SetScript("OnMouseWheel",function(_,delta)
        local own=state.capture;if not own then return end
        return Guard(own,function()
            if not Input(own)then if Raw(own)then Stop()end;return end
            assert(not issecretvalue(delta)and type(delta)=="number"and delta==delta and delta~=math.huge and delta~=-math.huge,
                "BlitzFramesTwo Beta: finite public captured wheel delta required")
            if delta==0 then return end
            local modified=ModifiedBindingKey(delta>0 and"MOUSEWHEELUP"or"MOUSEWHEELDOWN",function()return Input(own)end)
            if Input(own)then return Finish(own,modified)end
        end)
    end)
    button:HookScript("OnMouseDown",function(_,mouseButton)
        local own=state.capture;if not own then return end
        return Guard(own,function()
            if not Input(own)then if Raw(own)then Stop()end;return end
            assert(not issecretvalue(mouseButton)and type(mouseButton)=="string","BlitzFramesTwo Beta: public captured mouse button required")
            local key
            if mouseButton=="MiddleButton"then key="BUTTON3"
            elseif mouseButton=="Button4"then key="BUTTON4"
            elseif mouseButton=="Button5"then key="BUTTON5"end
            if key==nil then return end
            local modified=ModifiedBindingKey(key,function()return Input(own)end)
            if Input(own)then return Finish(own,modified)end
        end)
    end)
    -- Installing native input scripts precedes the final idle-input reset.
    -- Only an admitted capture enables keyboard and wheel input.
    Stop()
    UI:OnDeactivate(button,function()Stop()end)
    button._bindingTitle,button._bindingHint,button._bindingRule=label,hint,rule
    constructing=false
    Refresh()
    return AttachPageConditions(page,button,label,button._label,rule,mode,hint)
end

local function BuildProfilesPage(page)
    private.BuildProfilesPage(page)
end

for _, host in ipairs(FEATURE_HOSTS) do
    private.RegisterCoreTab({
        ownerID = "core", hostFeatureID = host[1],
        hostSurfaceKind = host[2], subTabID = "profiles",
        fragmentID = "core.profiles", routeOrder = 600, fragmentOrder = 100,
        labelKey = "TAB_PROFILES", constructorID = "core.ui." .. host[1] .. ".profiles",
        reads = {}, writes = {}, generationSet = {},
    }, BuildProfilesPage)
end

-- Stable venue navigation and changing subtabs have separate lifetimes.
-- Each part owns its readiness alpha; the route retains aggregate input/shield.
function private.NewUISheetNavigation(panel,home,buildCurrent,build,onState)
    local Scene=assert(private.MenuScene,"BlitzFramesTwo Beta: sheet scene required")
    assert(type(buildCurrent)=="function"and type(build)=="function"and type(onState)=="function",
        "BlitzFramesTwo Beta: explicit sheet construction/state callbacks required")
    local function CurrentBuild()
        local current=buildCurrent()
        assert(not issecretvalue(current)and type(current)=="boolean",
            "BlitzFramesTwo Beta: public sheet construction intent required")
        return current
    end
    if not CurrentBuild()then return nil,"superseded"end
    local parent=Scene:Of(home)
    assert(home._menuEntry and home._menuEntry.scene==parent,
        "BlitzFramesTwo Beta: explicit Home sheet parent required")
    local owner={phase="building",ready=false,venueReady=false,contentReady=false}
    local host,entry,content,contentEntry
    local function Dispose()
        if contentEntry then contentEntry:Dispose()end
        if entry then entry:Dispose()end
        if host then host:Hide()end
    end
    local function Failure(cause)
        if owner.phase=="failed"then return end
        owner.phase,owner.error,owner.ready="failed",cause,false
        Dispose()
    end
    local function Part(frame,parentScene,key)
        return private.NewMenuEntry(frame,parentScene,function()end,false,{
            cold=function(current)
                if not current()then return end
                owner[key]=false;owner.ready=false
                frame:SetAlpha(0)
                if current()then onState(host,"cold",current)end
            end,
            ready=function(current)
                if not current()then return end
                owner[key]=true;owner.ready=owner.venueReady and owner.contentReady
                frame:SetAlpha(1)
                if current()then onState(host,"ready",current)end
            end,
            depart=function(current)
                if not current()then return end
                owner[key]=false;owner.ready=false
                frame._navigationStarted,frame._navigationLease=false,nil
                private.SetUIBranchActive(frame,false,current)
                if current()then onState(host,"depart",current)end
            end,
            failed=function(current,cause)
                if not current()then return end
                onState(host,"failed",current,cause)
                Failure(cause)
            end,
        })
    end
    local built=(function()
        host=CreateFrame("Frame",nil,panel)
        host:Hide();host._uiBranchInactive=true;host._navigationState=owner
        entry=Part(host,parent,"venueReady");host._menuEntry=entry
        content=CreateFrame("Frame",nil,host)
        content:Hide();content:SetAllPoints(host);content:EnableMouse(false)
        content._uiBranchInactive=true
        contentEntry=Part(content,entry.scene,"contentReady");content._menuEntry=contentEntry
        host._navigationContent=content;host._navigationParts={host,content}
        function host:NavigationChanged()
            assert(self==host,"BlitzFramesTwo Beta: navigation owner required")
            if owner.phase=="built"then onState(host,"changed",entry:CaptureLease())end
        end
        host._navigationLabels={}
        local function Bind(frame)Scene:Bind(contentEntry.scene,frame);return frame end
        local function Copy(parent,source,size,fit,width)
            local label=private.NewMenuCopy(parent,source,{kind="menu",public=true,size=size,
                flags="",fit=fit,width=width},true)
            host._navigationLabels[#host._navigationLabels+1]=label
            return label
        end
        build(host,contentEntry.scene,CurrentBuild,Copy,Bind)
        return CurrentBuild()
    end)()
    if not built then
        owner.phase="cancelled";Dispose();return nil,"superseded"
    end
    owner.phase="built"
    return host,"built"
end

local function DefaultFeaturePage()
    for index = 1, #FEATURE_HOSTS do
        local id = FEATURE_HOSTS[index][1]
        local record = pageByID[id]
        if record and not record.unavailable and not record.disabled then return record end
    end
end

local activeRouteOwner
local function NavigationState(host,status,current,cause)
    local owner=activeRouteOwner
    if not owner or owner.navigation~=host or not owner:Current()or not current()then return end
    if status=="failed"then owner:Fail(cause)return end
    if status=="changed"then owner.navigationDirty=true;owner:Refresh();return end
    if owner:Current()then owner:Refresh()end
end
local function NavigationMembership(host,current)
    local labels={}
    for _,label in ipairs(host._navigationLabels)do labels[#labels+1]=label end
    local content=host._navigationContent
    local desired,changed={},false
    local previous=host._navigationMembership or{}
    for _,label in ipairs(labels)do
        local node,shown=label,true
        while node and node~=content do
            if not current()then return false end
            local visible=node:IsShown()
            if not current()then return false end
            assert(not issecretvalue(visible)and type(visible)=="boolean",
                "BlitzFramesTwo Beta: public navigation membership required")
            if not visible then shown=false;break end
            node=node:GetParent()
        end
        if shown then assert(node==content,"BlitzFramesTwo Beta: navigation label outside owner")end
        desired[label]=shown
        if previous[label]~=shown then changed=true end
    end
    if changed and content._navigationStarted then content._menuEntry:Depart()end
    if not current()then return false end
    for label,included in pairs(desired)do
        private.MenuScene:Include(content._menuEntry.scene,label,included)
        if not current()then return false end
    end
    host._navigationMembership=desired
    return true
end
local function NewRouteOwner(record,requestCurrent)
    local owner={record=record,phase="building",current=requestCurrent}
    function owner:Current()
        return self.phase~="failed"and activeRouteOwner==self and currentPage==self.page
            and self.active and self.current()
    end
    function owner:InputCurrent()
        return self:Current()and self.presented and self.ready and not private.IsUIPageEntering(self.page)
            and(not self.navigation or self.navigation._navigationState.ready)
            and(not self.pane or self.pane._entryReady and not private.IsUIPageEntering(self.pane))
    end
    function owner:Dispose()
        local function Clean(fn,...)
            fn(...)

        end
        local page=self.page
        if page then
            for _,pane in ipairs(page._uiLocalPanes or{})do Clean(pane._menuEntry.Dispose,pane._menuEntry)end
            if page._menuEntry then Clean(page._menuEntry.Dispose,page._menuEntry)end
            Clean(page.Hide,page)
        end
        if self.scroll then Clean(self.scroll.Hide,self.scroll)end
    end
    function owner:Fail(cause)
        if self.phase=="failed"then return end
        local failureCurrent,failureActivation=self.current,self.activation
        local wasCurrent=failureCurrent()and(self.phase=="building"or self:Current())
        self.phase,self.error,self.active="failed",cause,false
        self.starting,self.refreshing=false,false
        self:Dispose()
        if wasCurrent and self.current==failureCurrent and self.activation==failureActivation and failureCurrent()then
            UI.Close(UI)

        end
    end
    function owner:GuardActivation(activation,current,callback)
        local a, b, c = callback()

        return a,b,c
    end
    function owner:SelectPane(pane,silent)
        self.pane,self.paneSilent=pane,silent==true
        self:Refresh()
    end
    function owner:StartNavigation(Current)
        local activation,request=self.activation,self.current
        local navigation=self.navigation
        if not navigation then return end
            if navigation._navigationState.phase=="failed"then error(navigation._navigationState.error,0)end
            assert(navigation._navigationState.phase=="built","BlitzFramesTwo Beta: complete navigation required")
            for _,button in ipairs(navigation.buttons)do
                if not Current()then return end
                button:Paint()
            end
            if not NavigationMembership(navigation,Current)then return end
            -- Parent first: changing subtab membership never retires the venue part.
            for _,part in ipairs(navigation._navigationParts)do
                if not Current()then return end
                if part._navigationLease and not part._navigationLease()then part._navigationStarted=false end
                if part._navigationStarted and not part._navigationLease
                    and not part._navigationArmCurrent()then part._navigationStarted=false end
                if not part._navigationStarted then
                    part._menuEntry:Prepare()
                    if not Current()then return end
                    part._navigationStarted=true;part._navigationArmCurrent=Current
                    part:Show()
                    if not Current()then return end
                    private.SetUIBranchActive(part,true,Current,function(armed)
                        self:GuardActivation(activation,request,function()
                            if not armed()then return end
                            local _,_,lease=part._menuEntry:Show(false,function()end)
                            if Current()then part._navigationLease=lease end
                        end)
                    end)
                end
            end

    end
    function owner:Refresh()
        if self.phase~="built"or not self:Current()or self.starting or self.selecting then return end
        if self.refreshing then self.refreshAgain=true;return end
        self.refreshing=true
        local refreshActivation,refreshCurrent=self.activation,self.current
        do (function()
            repeat
                self.refreshAgain=false
                if not self:Current()or not self.page:IsVisible()then return end
                if self.navigationDirty then
                    self.navigationDirty=false
                    local activation=self.activation
                    self:StartNavigation(function()return self:Current()and self.activation==activation end)
                end
                if not self:Current()then return end
                local pane=self.pane
                if self.ready and pane and not pane._entryStarted then
                    local activation=self.activation
                    local function Current()return self:Current()and self.activation==activation and self.pane==pane end
                    private.PrepareUIPageEnter(pane)
                    if not Current()then return end
                    pane._menuEntry:Prepare()
                    if not Current()then return end
                    pane._entryStarted=true
                    pane:Show()
                    if not Current()then return end
                    private.SetUIBranchActive(pane,true,Current,function(armed)
                        self:GuardActivation(refreshActivation,refreshCurrent,function()
                            if not armed()then return end
                            pane._menuEntry:Show(false,function()end)
                        end)
                    end)
                end
                if not self:Current()then return end
                local navigationReady=not self.navigation or self.navigation._navigationState.ready
                local paneReady=not pane or pane._entryReady
                if self.ready and navigationReady and paneReady then
                    if pane and not pane._presentationStarted then
                        pane._presentationStarted=true
                        if self.presented and not self.paneSilent then private.PlayUIPageTransition(pane)
                        else private.StopUIPageTransition(pane)end
                        if not self:Current()then return end
                    end
                    if not self.presented then
                        self.presented=true
                        if self.resume then private.StopUIPageTransition(self.page)
                        else private.PlayUIPageTransition(self.page)end
                        if not self:Current()then return end
                    end
                end
                private.UpdateUIHandoffShield()
            until not self.refreshAgain
        end)() end
        self.refreshing=false

    end
    local function Show(self,current,silent,explicit,targetRole,activation)
        self.current,self.activation,self.active=current,activation,true
        local function Current()return self:Current()and self.activation==activation end
        self.starting=true;self.presented=false;self.resume=explicit==false
        private.PrepareUIPageEnter(self.page)
        if not Current()then self.starting=false;return end
        self.page._menuEntry:Prepare()
        if not Current()then self.starting=false;return end
        if explicit and self.page._resetLocalTabs then self.page._resetLocalTabs()end
        if not Current()then self.starting=false;return end
        if targetRole and self.page._selectUITargetsRole then self.page._selectUITargetsRole(targetRole,true)
        elseif explicit and self.page._ensureLocalTab then self.page._ensureLocalTab(true)end
        if not Current()then self.starting=false;return end
        local page=self.page
        if page._uiTargetsSheet then private.SyncUITargetsNavigation(page,silent)end
        if page._uiNameplatesSheet then private.SyncUINameplatesNavigation(page,silent)end
        if page._uiRaidFramesSheet then private.SyncUIRaidFramesNavigation(page,silent)end
        if not Current()then self.starting=false;return end
        self.navigation=page._targetsNavigation or page._nameplatesNavigation or page._raidframesNavigation
        local navigation=self.navigation
        self:StartNavigation(Current)
        if not Current()then self.starting=false;return end
        self.scroll:SetFrameLevel(40);self.scroll:Show();page:Show()
        if not Current()then self.starting=false;return end
        private.SetUIBranchActive(page,true,Current,function(armed)
            self:GuardActivation(activation,current,function()
                if not armed()then return end
                page._menuEntry:Show(false,function()end)
            end)
        end)
        self.starting=false
        self:Refresh()
    end
    function owner:Show(current,silent,explicit,targetRole)
        assert(type(current)=="function","BlitzFramesTwo Beta: current route activation required")
        local activation={}
        return self:GuardActivation(activation,current,function()
            return Show(self,current,silent,explicit,targetRole,activation)
        end)
    end
    return owner
end
local function ConstructRoute(record,current)
    if record._routeOwner then
        if record._routeOwner.phase=="failed"then error(record._routeOwner.error,0)end
        assert(record._routeOwner.phase=="built","BlitzFramesTwo Beta: route construction reentry")
        return record.frame,record._routeOwner
    end
    local owner=NewRouteOwner(record,current)
    record._routeOwner=owner
    local e = (function()
        local Scene=private.MenuScene
        local scroll=CreateFrame("ScrollFrame",nil,routeHost);owner.scroll=scroll
        scroll:Hide();Scene:Bind(Scene:Of(home),scroll)
        scroll:SetPoint("TOPLEFT",routeHost,"TOPLEFT",0,0)
        scroll:SetPoint("BOTTOMRIGHT",routeHost,"BOTTOMRIGHT",0,0)
        local page=CreateFrame("Frame",nil,scroll);owner.page=page
        page:Hide();page._uiBranchInactive=true;page._uiRoutePage=true;page._uiRouteOwner=owner
        page._uiInputGate=function()return owner:InputCurrent()end
        page._menuEntry=private.NewMenuEntry(page,Scene:Of(home),function()end,false,{
            cold=function(lease)if lease()then owner.ready=false;owner:Refresh()end end,
            ready=function(lease)if lease()then owner.ready=true;owner:Refresh()end end,
            depart=function(lease)
                if not lease()then return end
                owner.ready=false
                private.SetUIBranchActive(page,false,lease)
                owner:Refresh()
            end,
            failed=function(lease,cause)if lease()then owner:Fail(cause)end end,
        })
        if panel._targetsPresentation and(record.id=="targets"or record.id=="targets.epicBattleground"or record.id=="targets.dueling")then
            page._uiTargetsSheet=record.id=="targets.dueling"and"dueling"or record.id=="targets"and"battleground"or"epicBattleground"
        end
        if record.id=="profiles"or record.id=="keybindings"then page._uiLandscapePage,page._uiTargetsSheetPane=true,true end
        if record.id=="nameplates"or record.parentID=="nameplates"then
            page._uiNameplatesSheet=record.id;page._nameplateVenue=private.NameplatesRoute(record.id)or"battleground"
            page._uiLandscapePage,page._uiTargetsSheetPane=true,true
        end
        if record.id=="raidframes"or record.parentID=="raidframes"then
            page._uiRaidFramesSheet=record.id;page._raidVenue=private.RaidFramesRoute(record.id)or"battleground"
            page._uiLandscapePage,page._uiTargetsSheetPane=true,true
        end
        page._uiScroll=scroll;page:SetSize(private.UI_HOME_LAYOUT.pageWidth,760);page._nextY=CONTENT_TOP
        scroll:SetScrollChild(page)
        record.build(page)
        if not current()then return end
        local context={home=home,current=current,onState=NavigationState}
        if page._uiTargetsSheet then private.BuildUITargetsSheet(page,function(id)return UI:Open(id)end,panel,context)end
        if page._uiNameplatesSheet then private.BuildUINameplatesSheet(page,function(id)return UI:Open(id)end,panel,context)end
        if page._uiRaidFramesSheet then private.BuildUIRaidFramesSheet(page,function(id)return UI:Open(id)end,panel,context)end
        if not current()then return end
        page:SetHeight(math.max(private.UI_HOME_LAYOUT.pageHeight,page._uiMinimumContentHeight or 0))
        return current()
    end)()

    if not e then
        owner.phase,owner.active="cancelled",false
        owner:Dispose()
        if record._routeOwner==owner then record._routeOwner=nil end
        return nil
    end
    owner.phase="built"
    record.frame,record.scroll=owner.page,owner.scroll
    return owner.page,owner
end

local function SelectPage(pageID,silent,explicit,targetRole,routeCurrent)
    assert(type(routeCurrent)=="function","BlitzFramesTwo Beta: explicit route request required")
    if not routeCurrent()then return end
    local record = pageByID[pageID] or DefaultFeaturePage()
    if record and record.unavailable then record = DefaultFeaturePage() end
    if not record then return end
    if record.disabled then return end
    if record._routeOwner and record._routeOwner.phase=="failed"then error(record._routeOwner.error,0)end
    private.SetUIScrimPage(record.id)
    if not routeCurrent()then return end
    if currentPage and currentPage==record.frame then
        local owner=record._routeOwner
        assert(owner and owner.phase=="built","BlitzFramesTwo Beta: current route owner required")
        owner.current,owner.active=routeCurrent,true
        activeRouteOwner=owner
        if not owner.ready or not owner.presented then
            owner:Show(routeCurrent,silent,explicit,targetRole)
            return
        end
        -- On reopen the prepared parent owns the entrance; selecting its
        -- default role must not also start a nested pane animation.
        if targetRole and currentPage._selectUITargetsRole then currentPage._selectUITargetsRole(targetRole, silent)
        elseif explicit and currentPage._ensureLocalTab then currentPage._ensureLocalTab(silent) end
        if currentPage._uiTargetsSheet then private.SyncUITargetsNavigation(currentPage, silent) end
        if currentPage._uiNameplatesSheet then private.SyncUINameplatesNavigation(currentPage, silent) end
        if currentPage._uiRaidFramesSheet then private.SyncUIRaidFramesNavigation(currentPage, silent) end
        if not routeCurrent()then return end
        owner:Refresh()
        return
    end
    local departing = currentPage
    local page,owner=ConstructRoute(record,routeCurrent)
    if not page or not routeCurrent()then return end
    -- Construct the incoming page hidden before starting either envelope.
    -- Cold construction time must not consume the outgoing fade's budget.
    if departing then
        departing._uiScroll:SetFrameLevel(20)
        private.ExitUIPage(departing)
        if not routeCurrent()then return end
    end
    currentPage,activeRouteOwner=page,owner
    private.db.account.chrome.lastMainTab=record.id
    if record.campaignID then private.db.account.news.tabNewSeen[record.campaignID]=true end
    routeHost:SetAllPoints(pageHost)
    if not routeCurrent()then return end
    owner:Show(routeCurrent,silent,explicit,targetRole)
    if not routeCurrent()then return end
    private.UpdateUIHandoffShield()
    if not silent then UI:PlaySound("TabSelect")end
end

function private.UpdateUIHandoffShield()
    if not handoffShield then return end
    local owner=activeRouteOwner
    local pending=owner and owner:Current()and(not owner.presented or not owner.ready or private.IsUIPageEntering(currentPage)
        or owner.navigation and not owner.navigation._navigationState.ready
        or owner.pane and(not owner.pane._entryReady or private.IsUIPageEntering(owner.pane)))
    local shown=panel:IsVisible()and(private.HasUIPageDeparture()or pending)
    if shown then
        handoffShield:ClearAllPoints()
        handoffShield:SetPoint("TOPLEFT", routeHost, "TOPLEFT", 0,
            currentPage and (currentPage._uiTargetsSheet or currentPage._uiNameplatesSheet or currentPage._uiRaidFramesSheet) and -90
                or currentPage and currentPage._uiLocalTabs and -34 or 0)
        handoffShield:SetPoint("BOTTOMRIGHT", routeHost, "BOTTOMRIGHT", 0, 0)
    end
    handoffShield:SetShown(shown)
end

local function CleanSlate(current)
    if not current()then return end
    -- Clear shown bits before the panel's OnShow can resume an old preview.
    -- Only visit cached pages; a clean opening never constructs a route.
    currentPage = nil
    for index = 1, #pages do
        local record = pages[index]
        if record.frame then
            private.StopUIPageTransition(record.frame)
            if not current()then return end
            record.frame._menuEntry:Hide()
            if not current()then return end
            record.scroll:Hide()
            if not current()then return end
            if record.frame._resetLocalTabs then record.frame._resetLocalTabs()end
            if not current()then return end
        end
    end
    private.ClearUITargetsNavigation(panel)
    private.ClearUINameplatesNavigation(panel)
    private.ClearUIRaidFramesNavigation(panel)
    private.db.account.chrome.lastMainTab = nil
    private.UpdateUIHandoffShield()
end

local function OpenTab(pageID,mainOnly)
    local current=UI:Open(pageID)
    if not current or not current()then return end
    -- The first venue shares its host's ID; main clicks select only the host.
    -- Reference: Workshop A50, explicit venue selection follow-up.
    private.pendingGUIUserTab=mainOnly and "main"or true
    return current
end

local function BuildMinimapTooltip()
    local tip = CreateFrame("Frame", "BlitzBetaCoreMinimapTooltip", UIParent, "BackdropTemplate")
    tip:Hide();tip:SetAlpha(0);tip:EnableMouse(false)
    tip:SetFrameStrata("TOOLTIP")
    tip:SetSize(250, 110)
    local entry,current,entryLife,failure,StartLife
    local unsubscribing=false
    local title,body,combatNote
    local function Current(life)
        if life==nil or current~=life then return false end
        local visible=tip:IsVisible()
        if current~=life then return false end
        assert(not issecretvalue(visible)and type(visible)=="boolean",
            "BlitzFramesTwo Beta: tooltip visibility must be public")
        return visible
    end
    local function Call(life,fn,...)
        if not Current(life)then return false end
        fn(...)
        return Current(life)
    end
    local function Read(life,fn,...)
        if not Current(life)then return false end
        local value=fn(...)
        if not Current(life)then return false end
        return true,value
    end
    local function Unsubscribe()
        -- A replacement Show waits for the exact native clear to return.
        if unsubscribing then return end
        unsubscribing=true
        tip.UnregisterAllEvents(tip)
        unsubscribing=false
        local life=current

        if life and life.waitingForUnsubscribe then
            life.waitingForUnsubscribe=nil
            StartLife(life)
        end

    end
    local function Retire(life)
        if current~=life then return end
        current=nil
        entry.Depart(entry)

        -- A Show born during departure now owns these same fixed events.
        -- Only an unclaimed frame may clear them; in-clear reentry waits above.
        if current==nil then Unsubscribe()end

    end
    local function Protected(life,work)
        local result = work()

        return result
    end
    local function Locked(life)
        local read,value=Read(life,InCombatLockdown)
        if not read then return false end
        assert(not issecretvalue(value)and(value==nil or type(value)=="boolean"),
            "BlitzFramesTwo Beta: native tooltip lockdown must be public")
        return true,value==true
    end
    local function Metric(value)
        assert(not issecretvalue(value)and type(value)=="number"and value==value
            and value>=0 and value<math.huge,"BlitzFramesTwo Beta: public tooltip metric required")
        return math.max(12,math.ceil(value))
    end
    do (function()
        tip:SetBackdrop({ bgFile = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga",
            edgeFile = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\TooltipBorder.tga", edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        tip:SetBackdropColor(0.11,0.13,0.15,0.97)
        tip:SetBackdropBorderColor(0.25,0.25,0.25,0.80)
        local art=tip:CreateTexture(nil,"BACKGROUND")
        art:SetTexture(ROOT.."PanelBG_16x9_RGBA.tga")
        art:SetPoint("TOPLEFT",tip,"TOPLEFT",3,-3)
        art:SetPoint("BOTTOMRIGHT",tip,"BOTTOMRIGHT",-3,3)
        art:SetDesaturated(true);art:SetAlpha(.22)
        entry=private.NewMenuEntry(tip,nil,function(_,Lease,_,Write)
            local life=entryLife
            return Protected(life,function()
            local function Live()return Lease()and Current(life)end
            if not Write(Live,body,"SetWidth",222)then return end
            if not Write(Live,body,"SetHeight",0)then return end
            if life.locked then
                if not Write(Live,combatNote,"SetWidth",222)then return end
                Write(Live,combatNote,"SetHeight",0)
            end
            end)
        end,function(_,Lease,ReadValue,Write)
            local life=entryLife
            return Protected(life,function()
            local function Live()return Lease()and Current(life)end
            local valid,height=ReadValue(Live,body,"GetStringHeight")
            if not valid then return end
            height=Metric(height)
            if not Write(Live,body,"SetHeight",height)then return end
            height=58+height
            if life.locked then
                local measured,noteHeight=ReadValue(Live,combatNote,"GetStringHeight")
                if not measured then return end
                noteHeight=Metric(noteHeight)
                if not Write(Live,combatNote,"SetHeight",noteHeight)then return end
                height=height+8+noteHeight
            end
            local measured,old=ReadValue(Live,tip,"GetHeight")
            if measured and old~=height then Write(Live,tip,"SetHeight",height)end
            end)
        end,{
            cold=function(Lease,_,Write)Write(Lease,tip,"SetAlpha",0)end,
            ready=function(Lease,_,Write)
                local life=entryLife
                return Protected(life,function()
                local function Live()return Lease()and Current(life)end
                if not Write(Live,tip,"EnableDrawLayer","OVERLAY")then return end
                for _,label in ipairs({title,body,combatNote})do
                    if not Write(Live,label,"SetDrawLayer","OVERLAY",7)then return end
                end
                if not Write(Live,title,"SetAlpha",1)then return end
                if not Write(Live,title,"Show")then return end
                if not Write(Live,body,"SetAlpha",life.locked and .5 or 1)then return end
                if not Write(Live,body,"Show")then return end
                if not Write(Live,combatNote,"SetAlpha",1)then return end
                if not Write(Live,combatNote,"SetShown",life.locked)then return end
                Write(Live,tip,"SetAlpha",1)
                end)
            end,
            depart=function(Lease,_,_,Write)Write(Lease,tip,"SetAlpha",0)end,
            failed=function(Lease,why)
                local life=entryLife
                if Lease()and current==life then
                    -- Retire logical work and still discharge physical hide
                    -- custody, preserving this first required failure.
                    Protected(life,function()error(why,0)end)
                end
            end,
        })
        local recipe={kind="menu",size=14,flags="",fit="none",public=true}
        title=private.NewMenuCopy(tip,"",{kind="menu",size=14,flags="",fit="single",public=true,
            width=function()return title:GetWidth()end},true)
        title:SetPoint("TOPLEFT",tip,"TOPLEFT",14,-14)
        title:SetWidth(222);title:SetHeight(20)
        title:SetJustifyH("LEFT");title:SetJustifyV("TOP")
        title:SetTextColor(HOVER[1],HOVER[2],HOVER[3],1)
        private.AddUIDoubleRule(tip,-33)
        body=private.NewMenuCopy(tip,"",recipe,true)
        body:SetJustifyH("LEFT");body:SetJustifyV("TOP")
        body:SetWidth(222);body:SetPoint("TOPLEFT",tip,"TOPLEFT",14,-44)
        body:SetSpacing(4);body:SetWordWrap(true)
        body:SetTextColor(LABEL[1],LABEL[2],LABEL[3],1)
        combatNote=private.NewMenuCopy(tip,"",recipe,false)
        combatNote:SetJustifyH("LEFT");combatNote:SetJustifyV("TOP")
        combatNote:SetWidth(222);combatNote:SetPoint("TOPLEFT",body,"BOTTOMLEFT",0,-8)
        combatNote:SetWordWrap(true);combatNote:SetTextColor(.80,.78,.74)
        combatNote:Hide()
        tip.body,tip.combatNote=body,combatNote
        local function Present(life,locked)
            life.locked=locked;tip.combatLocked=locked;entryLife=life
            if not Call(life,private.MenuScene.Include,private.MenuScene,entry.scene,combatNote,locked)then return end
            entry:Show(true,function(Lease)
                local function Live()return Lease()and Current(life)end
                local copy={
                    {title,private.displayName},
                    {body,"|cffffffffLeft-Click:|r Open Settings","|cffffffffRight-Click:|r Size and Layout (Test Mode)"},
                    {combatNote,"Unavailable during combat"},
                }
                for _,item in ipairs(copy)do
                    if not Live()then return end
                    local text=Locale:Resolve(item[2])
                    if not Live()then return end
                    if item[3]then
                        local second=Locale:Resolve(item[3])
                        if not Live()then return end
                        text=text.."\n"..second
                    end
                    if not Call(life,item[1].SetText,item[1],text)then return end
                end
            end)
        end
        local function RefreshCombat(life)
            return Protected(life,function()
                local read,locked=Locked(life)
                if read and life.locked~=locked then
                    -- A genuine combat transition owns a new presentation;
                    -- an older callback/error cannot retire that successor.
                    local successor={};current=successor
                    Protected(successor,function()Present(successor,locked)end)
                end
            end)
        end
        StartLife=function(life)
            local complete=Protected(life,function()
                for _,event in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED"})do
                    if not Call(life,tip.RegisterEvent,tip,event)then return false end
                end
                local read,locked=Locked(life)
                if not read then return false end
                Present(life,locked)
                return Current(life)
            end)
            if not complete and current==life then Retire(life)end
            if current==nil then Unsubscribe()end
        end
        tip:SetScript("OnEvent",function()
            local life=current
            if life then return RefreshCombat(life)end
        end)
        tip:SetScript("OnHide",function()
            local life=current
            if life==nil then return end
            return Protected(life,function()
                local visible=tip:IsVisible()
                if current~=life then return end
                assert(not issecretvalue(visible)and type(visible)=="boolean",
                    "BlitzFramesTwo Beta: tooltip visibility must be public")
                if not visible then Retire(life)end
            end)
        end)
        tip:HookScript("OnShow",function()

            local life={};current=life
            if unsubscribing then life.waitingForUnsubscribe=true return end
            StartLife(life)
        end)
        function tip:RefreshCombat()
            local life=current
            if life then RefreshCombat(life)end
        end
    end)() end

    return tip
end
-- One native proxy follows the initial cursor grab; only real geometry events
-- project it onto the minimap circle. No held cursor/button sampler exists.
local function NewMinimapMovement(button,tip,place)
    local map=Minimap
    local owner={}
    local function Number(value)
        assert(not issecretvalue(value) and type(value)=="number" and value==value
            and value~=math.huge and value~=-math.huge,
            "BlitzFramesTwo Beta: minimap movement requires public finite geometry")
        return value
    end
    local function Visible(frame)
        local value=frame:IsVisible()
        assert(not issecretvalue(value) and type(value)=="boolean",
            "BlitzFramesTwo Beta: minimap visibility must be public")
        return value
    end
    local proxy=CreateFrame("Frame",nil,UIParent)
    proxy:SetSize(1,1) proxy:EnableMouse(false) proxy:SetMovable(true)
    proxy:SetDontSavePosition(true) proxy:Hide()
    local projection=CreateFrame("Frame",nil,nil)
    projection:EnableMouse(false) projection:Hide()
    local events=CreateFrame("Frame")
    local function Geometry()
        return Number(UIParent:GetEffectiveScale()),Number(UIParent:GetWidth()),Number(UIParent:GetHeight()),
            Number(map:GetEffectiveScale()),Number(map:GetWidth()),Number(map:GetHeight())
    end
    local function Current(drag,allowHidden)
        if drag.cancelled or not Settings:IsInputGuardCurrent(drag.guard)
            or Settings:GetActiveProfile()~=drag.profile or private.db~=drag.db
            or private.db.account.chrome~=drag.chrome
            or Number(drag.chrome.minimapAngle)~=drag.savedAngle
            or Minimap~=map or UIParent~=drag.uiParent then return false end
        local session=private.environmentSession
        if session~=drag.session or session.domainID~=drag.domainID or session.sessionEpoch~=drag.epoch then return false end
        local parent=button:GetParent()
        assert(not issecretvalue(parent),"BlitzFramesTwo Beta: minimap parent must be public")
        if parent~=map then return false end
        local us,uw,uh,ms,mw,mh=Geometry()
        return us==drag.uiScale and uw==drag.uiWidth and uh==drag.uiHeight
            and ms==drag.mapScale and mw==drag.mapWidth and mh==drag.mapHeight
            and (not drag.proxyScale or Number(proxy:GetEffectiveScale())==drag.proxyScale)
            and (allowHidden or Visible(button) and Visible(map))
    end
    local function NativeAngle(drag)
        local px,py=proxy:GetCenter()
        local mx,my=map:GetCenter()
        px,py,mx,my=Number(px),Number(py),Number(mx),Number(my)
        local scale=drag.proxyScale/drag.mapScale
        return math.deg(math.atan2(py*scale-my,px*scale-mx))
    end
    function owner:Stop(save,allowHidden)
        local drag=self.drag
        if not drag then return end
        self.drag=nil self.finishing=drag

        do (function() projection:SetScript("OnSizeChanged",nil) end)() end
        do (function() projection:Hide() end)() end
        do (function() projection:ClearAllPoints() end)() end
        do (function() proxy:StopMovingOrSizing() end)() end

        do
do (function()
                if save and Current(drag,allowHidden) then
                    local value=NativeAngle(drag)
                    if Current(drag,allowHidden) then
                        local accepted,reason=Settings:WriteMinimapAngle(value,drag.savedAngle,drag.chrome,drag.guard)
                        assert(accepted or reason=="input_changed",
                            "BlitzFramesTwo Beta: minimap placement commit must report its outcome")
                    end
                end
            end)() end
            do (function() proxy:Hide() end)() end
            do (function() proxy:ClearAllPoints() end)() end
end
        do (function() place(Number(private.db.account.chrome.minimapAngle)) end)() end
        self.finishing=nil
        do (function() events:UnregisterAllEvents() end)() end

    end
    function owner:Cancel()
        if self.finishing then self.finishing.cancelled=true end
        self:Stop(false)
    end
    local function Invoke(fn,drag)
        fn()

    end
    local function Owns(drag)
        if owner.drag~=drag then return false end
        if not Current(drag) then
            if owner.drag==drag then owner:Cancel() end
            return false
        end
        return owner.drag==drag
    end
    function owner:CheckOwner()
        local drag=self.drag
        Invoke(function()
            if drag and not Current(drag) and self.drag==drag then self:Cancel() end
            if self.finishing and not Current(self.finishing,true) then self.finishing.cancelled=true end
        end,drag)
    end
    events:SetScript("OnEvent",function() Invoke(function() owner:Cancel() end,owner.drag) end)
    function owner:Start()
        if self.drag or self.finishing or not Visible(button) or not Visible(map)
            or not private.environmentSession then return end
        local session=private.environmentSession
        local profile=Settings:GetActiveProfile()
        local guard=Settings:CaptureInputGuard("core",profile)
        if not guard then return end
        local us,uw,uh,ms,mw,mh=Geometry()
        assert(us>0 and uw>0 and uh>0 and ms>0 and mw>0 and mh>0,
            "BlitzFramesTwo Beta: minimap geometry is not ready")
        local drag={guard=guard,profile=profile,db=private.db,chrome=private.db.account.chrome,
            savedAngle=Number(private.db.account.chrome.minimapAngle),uiParent=UIParent,
            session=session,domainID=session.domainID,epoch=session.sessionEpoch,
            uiScale=us,uiWidth=uw,uiHeight=uh,mapScale=ms,mapWidth=mw,mapHeight=mh}
        local cx,cy=GetCursorPosition() -- One event-bound grab, never a held query.
        cx,cy=Number(cx),Number(cy)
        if not Current(drag) or self.drag or self.finishing then return end
        self.drag=drag
        Invoke(function()
            for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_LEAVING_WORLD","LOADING_SCREEN_ENABLED",
                "ZONE_CHANGED_NEW_AREA","UI_SCALE_CHANGED","DISPLAY_SIZE_CHANGED"}) do
                events:RegisterEvent(event)
                if not Owns(drag) then return end
            end
            if not Owns(drag) then return end
            tip:Hide()
            if not Owns(drag) then return end
            proxy:SetScale(1)
            if not Owns(drag) then return end
            drag.proxyScale=Number(proxy:GetEffectiveScale())
            assert(drag.proxyScale>0,"BlitzFramesTwo Beta: native minimap proxy scale is required")
            if not Owns(drag) then return end
            proxy:ClearAllPoints()
            if not Owns(drag) then return end
            proxy:SetPoint("CENTER",nil,"BOTTOMLEFT",cx/drag.proxyScale,cy/drag.proxyScale)
            if not Owns(drag) then return end
            proxy:Show()
            if not Owns(drag) then return end
            proxy:StartMoving()
            if not Owns(drag) then return end
            projection:SetScale(us)
            if not Owns(drag) then return end
            drag.projectionScale=Number(projection:GetEffectiveScale())
            assert(drag.projectionScale>0,"BlitzFramesTwo Beta: native minimap projection scale is required")
            if not Owns(drag) then return end
            projection:ClearAllPoints()
            if not Owns(drag) then return end
            projection:SetPoint("BOTTOMLEFT",nil,"BOTTOMLEFT",-uw-uh-8192,-uw-uh-8192)
            if not Owns(drag) then return end
            projection:SetPoint("TOPRIGHT",proxy,"TOPLEFT",0,0)
            if not Owns(drag) then return end
            projection:Show()
            if not Owns(drag) then return end
            local function Project()
                if not Owns(drag) then return end
                local scale=Number(projection:GetEffectiveScale())
                if not Owns(drag) then return end
                if scale~=drag.projectionScale then owner:Cancel() return end
                local value=NativeAngle(drag)
                if not Owns(drag) then return end
                place(value)
                Owns(drag)
            end
            projection:SetScript("OnSizeChanged",function()
                if owner.drag~=drag then return end
                Invoke(Project,drag)
            end)
            if not Owns(drag) then return end
            Project()
        end,drag)
    end
    button:HookScript("OnMouseUp",function(_,key) if key=="LeftButton" then owner:Stop(true) end end)
    map:HookScript("OnSizeChanged",function() owner:CheckOwner() end)
    local previousSettings=private.OnSettingsChanged
    private.OnSettingsChanged=function(generation,sections)
        owner:CheckOwner()
        if previousSettings then previousSettings(generation,sections) end
    end
    local previousSession=private.OnEnvironmentSessionCommitted
    private.OnEnvironmentSessionCommitted=function(value)
        owner:CheckOwner()
        if previousSession then previousSession(value) end
    end
    return owner
end

local function BuildMinimapButton()
    if minimapButton then return end
    local button = CreateFrame("Button", "BlitzBetaCoreMinimapButton", Minimap)
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    local visual=private.NewStandaloneFeedbackVisual(button,32,32)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    local angle = private.db.account.chrome.minimapAngle
    local tip = BuildMinimapTooltip()
    -- Battleground Targets Forever: follows the minimap's real size and
    -- shape (as LibDBIcon does), so square minimaps (GW2 UI) keep the button
    -- on their edge instead of inside the map.
    local function Square()
        local shape = type(GetMinimapShape) == "function" and GetMinimapShape() or "ROUND"
        return shape == "SQUARE"
    end
    local function Place()
        button:ClearAllPoints()
        local radians = math.rad(angle)
        local c, s = math.cos(radians), math.sin(radians)
        local half = (Minimap:GetWidth() or 140) / 2 + 5
        local radius = half
        if Square() then radius = half / math.max(math.abs(c), math.abs(s)) end
        button:SetPoint("CENTER", Minimap, "CENTER", c * radius, s * radius)
    end
    Place()
    local movement=NewMinimapMovement(button,tip,function(value)
        if angle~=value then angle=value Place() end
    end)
    local border = visual:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\MinimapBorder.tga")
    border:SetPoint("TOPLEFT")
    -- The round tracking ring only belongs on a button sitting on a round
    -- minimap: not on a square one, and not once a button collector (GW2 UI's
    -- addon flyout, which skins only the button's own regions) has taken it.
    local function Collected()
        if button:GetParent() ~= Minimap then return true end
        local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("GW2_UI")
        return loaded == true
    end
    local function RefreshBorder()
        border:SetShown(not Square() and not Collected())
    end
    RefreshBorder()
    button:HookScript("OnShow", RefreshBorder)
    button:HookScript("OnEnter", RefreshBorder)
    local icon = visual:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\MinimapIcon.tga")
    icon:SetPoint("CENTER")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    private.BindUIFeedbackColour(button,icon,"GetVertexColor","SetVertexColor")
    private.BindUIFeedbackColour(button,border,"GetVertexColor","SetVertexColor")
    local highlight=visual:CreateTexture(nil,"ARTWORK")
    highlight:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\MinimapHighlight.tga")
    highlight:SetAllPoints(visual)highlight:SetBlendMode("ADD")
    private.BindUIFeedbackPaint(button,function(state)highlight:SetAlpha((Square() or Collected()) and 0 or state.look.glow)end)
    button:SetScript("OnClick", function(_, mouseButton)
        if InCombatLockdown() then return end
        if mouseButton == "RightButton" then
            -- One Test Mode entry; the mini panel owns venue selection.
            if private.IsSuiteTestWanted() then
                UI:Close()
            else
                private.pendingUITestModeSection="targets"
                private.ToggleSuiteTest()
                if private.IsSuiteTestWanted() then
                    UI:PlaySound("PanelOpen")
                end
            end
        elseif private.IsSuiteTestWanted() then
            -- Left-click leaves the world test and opens ordinary settings.
            UI:Open()
        elseif OptionsShown() then
            UI:Close()
        else
            UI:Open()
        end
    end)
    button:SetScript("OnDragStart",function() movement:Start() end)
    button:SetScript("OnDragStop",function() movement:Stop(true) end)
    button:SetScript("OnEnter", function(self)
        if movement.drag then return end
        tip:ClearAllPoints()
        local cx = self:GetCenter()
        if cx and cx > UIParent:GetWidth() / 2 then
            tip:SetPoint("TOPRIGHT", self, "TOPLEFT", -8, 0)
        else
            tip:SetPoint("TOPLEFT", self, "TOPRIGHT", 8, 0)
        end
        tip:RefreshCombat()
        tip:Show()
    end)
    button:SetScript("OnLeave", function() tip:Hide() end)
    button:SetScript("OnHide", function()
        movement.Stop(movement, true, true)
        tip.Hide(tip)

    end)
    local hovered,pressed=false,false
    local function Feedback()private.SetUIFeedback(button,hovered,pressed)end
    button:HookScript("OnEnter",function()hovered=true;Feedback()end)
    button:HookScript("OnLeave",function()hovered,pressed=false,false;Feedback()end)
    button:HookScript("OnMouseDown",function()pressed=true;Feedback()end)
    button:HookScript("OnMouseUp",function()pressed=false;Feedback()end)
    button:HookScript("OnHide",function()hovered,pressed=false,false;private.ResetUIFeedback(button)end)
    private.FeedbackMotion:Refresh(button._feedback)
    minimapButton = button
end

-- Battleground Targets Forever: build the button right at login, so minimap
-- button collectors (GW2 UI's addon flyout scans the Minimap's children a
-- second after entering the world) find it on their first pass.
do
    local early = CreateFrame("Frame")
    early:RegisterEvent("PLAYER_LOGIN")
    early:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        local ok = pcall(BuildMinimapButton)
        if ok and minimapButton then
            local shown = private.db and private.db.account and private.db.account.chrome
                and private.db.account.chrome.minimapShown
            minimapButton:SetShown(shown ~= false)
        end
    end)
end

local function GUIChromeRun(ctx)
    local lockdown = ctx:Read("core.lockdown")
    if not lockdown or lockdown.locked then return end
    assert(Minimap and type(Minimap.GetCenter)=="function",
        "BlitzFramesTwo Beta requires the native Minimap after UI readiness")
    BuildMinimapButton()
    local shown = private.db.account.chrome.minimapShown
    if minimapButton:IsShown() ~= shown then minimapButton:SetShown(shown) end
end

private.RegisterCoreDriver({
    id = "core.gui.chrome", kind = "reconciler",
    reads = { "core.lockdown" }, writes = {},
    invalidateOn = { "PLAYER_ENTERING_WORLD" },
debtKeys = {}, run = GUIChromeRun,
})

local function CompositeBuilder(fragments)
    return function(page)
        for fragmentIndex = 1, #fragments do
            fragments[fragmentIndex].callback(page)
        end
    end
end

local function MaterializeResolvedPages()
    local firstRouteByHost = {}
    for index = 1, #resolvedTabRoutes do
        local route = resolvedTabRoutes[index]
        -- Presentation does not create a new settings/demand owner.
        -- Reference: Workshop A50.
        local promoted = (route.subTabID == "profiles"
            or route.hostFeatureID == "targets" and route.subTabID == "keybindings")
            and route.subTabID or nil
        local first = not promoted and firstRouteByHost[route.hostFeatureID] == nil
        if first then firstRouteByHost[route.hostFeatureID] = route end
        local pageID = promoted or first and route.hostFeatureID
            or route.hostFeatureID .. "." .. route.subTabID
        local parentID
        if not first and not promoted then parentID = route.hostFeatureID end
        if pageByID[pageID] then
            error("BlitzBetaCore UI: duplicate materialized page " .. pageID, 2)
        end
        local fragments = route.fragments
        local record = {
            id = pageID,
            hostFeatureID = route.hostFeatureID,
            label = HOST_LABELS[promoted or route.hostFeatureID] or route.hostFeatureID,
            disabled = route.disabled,
            parentID = parentID,
            order = promoted and HOST_ORDERS[promoted]
                or first and HOST_ORDERS[route.hostFeatureID] or route.routeOrder,
            campaignID = route.hostFeatureID == "targets" and route.subTabID ~= "profiles"
                and "targets.beta.0.1." .. route.subTabID or nil,
            build = CompositeBuilder(fragments),
        }
        pages[#pages + 1] = record
        pageByID[pageID] = record
        if promoted then
            pageByID[route.hostFeatureID .. "." .. route.subTabID] = record
            if promoted == "profiles" then pageByID["targets.additionalOptions"] = record end
        end
    end
    if DefaultFeaturePage() then
        for index = 1, #FEATURE_HOSTS do
            local id = FEATURE_HOSTS[index][1]
            if not pageByID[id] then
                local record = { id = id, label = HOST_LABELS[id],
                    order = HOST_ORDERS[id], unavailable = true }
                pages[#pages + 1] = record
                pageByID[id] = record
            end
        end
    end
end

local function BuildShell()
    if shellConstruction.phase=="built"then return end
    assert(shellConstruction.phase=="cold","BlitzFramesTwo Beta: shell construction reentry")
    shellConstruction.phase="building"
    do (function()
    MaterializeResolvedPages()
    table.sort(pages, function(left, right)
        if left.order ~= right.order then return left.order < right.order end
        return left.id < right.id
    end)
    local shell = private.shell
    shell:SetAllPoints(UIParent)
    panel = CreateFrame("Frame", "BlitzBetaCoreOptions", shell,
        "BackdropTemplate")
    panel:Hide()
    panel:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
    panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    panel:SetFrameStrata("DIALOG")
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    panel:SetClampedToScreen(true)
    panel:SetBackdrop({
        bgFile = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga",
        edgeFile = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\TooltipBorder.tga",
        edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    panel:SetBackdropColor(0, 0, 0, 0)
    panel:SetBackdropBorderColor(0.25, 0.25, 0.25, 0.80)
    -- One hidden content viewport; Home owns visible chrome and navigation.
    pageHost = CreateFrame("Frame", nil, panel)
    pageHost:SetAllPoints(panel)
    panel._pageHost = pageHost
    routeHost = CreateFrame("Frame", nil, pageHost)
    routeHost:SetAllPoints(pageHost)
    handoffShield = CreateFrame("Frame", "BlitzBetaCorePageHandoffShield", routeHost)
    handoffShield:SetFrameLevel(routeHost:GetFrameLevel() + 500)
    handoffShield:EnableMouse(true)
    handoffShield:EnableMouseWheel(true)
    handoffShield:SetScript("OnMouseWheel", function() end)
    handoffShield:Hide()
    panel:HookScript("OnHide",function()handoffShield:Hide()end)
    panel:HookScript("OnShow",function()
        local owner=activeRouteOwner
        if owner and owner.phase=="built"and owner.current()and currentPage==owner.page then
            owner:Show(owner.current,true,false)
        end
    end)
    for _, record in ipairs(pages) do
        if record.parentID and not pageByID[record.parentID] then
            error("BlitzBetaCore UI: sub-tab has no host", 2)
        end
    end
    private.WakeDriver("core.gui.chrome")
    end)() end

    shellConstruction.phase="built"
end

local function EnsureHome()
    if not home then home=private.NewUIHome(private.shell,pageByID,OpenTab)end
    local Scene=assert(private.MenuScene,"BlitzFramesTwo Beta: Home route scene required")
    local scene=Scene:Of(home)
    Scene:Bind(scene,panel)
    Scene:Bind(scene,pageHost)
    Scene:Bind(scene,routeHost)
    return home
end

local testPresentation={active=false}
function private.SetUISuiteTestPresentation(active,immediate,closeReason)
    if active and not testPresentation.active then
        testPresentation.restoreMenu=(home and home:IsVisible()) or (panel and panel:IsVisible())
    end
    -- Only an explicit Disable Test Mode action may restore the old page.
    -- Automatic retirement and explicit window closes must stay hidden.
    local closeToHidden=not active and testPresentation.active
        and (not testPresentation.restoreMenu or closeReason~="restore")
    testPresentation.active=active
    if not active then testPresentation.restoreMenu=nil end
    if closeToHidden then
        private.pendingUITestModeSection=nil
        private.pendingGUIOpen,private.pendingGUIUserTab,private.pendingGUITargetsRole=nil,nil,nil
        if home then home:SetTestModePanel(false,panel,true,false) end
        if panel then panel:Hide() end
        if home then home:HideMenu() end
        if private.shell then private.shell:Hide() end
        -- Window/minimap closes play their sound in UI:Close; automatic
        -- retirement stays silent. A Disable action has no window-close call.
        if closeReason=="restore" then UI:PlaySound("PanelClose") end
        return
    end
    if active and not (home and home:IsVisible()) then
        -- A minimap shortcut can start testing before the options have ever
        -- been built, or after they were closed. Open the control window
        -- without UI:Open, which deliberately retires an existing test.
        UI:Defer("core.testPanel.open",function()
            if not private.IsSuiteTestWanted() or not private.CanUseSuiteTest() then return end
            BuildShell()
            EnsureHome()
            if panel:GetParent()~=home then panel:Hide() end
            private.shell:Show()
            local _,_,current=home:ShowMenu(false)
            if not current or not current()then return end
            home:SetTestModePanel(true,panel,true)
        end)
        return
    end
    if not active then private.pendingUITestModeSection=nil end
    if home then home:SetTestModePanel(active,panel,immediate) end
end

-- @hot
local function GUIConstructRun(ctx)
    if not private.pendingGUIOpen and not next(deferredUI) then return end
    local lockdown = ctx:Read("core.lockdown")
    -- The authoritative lockdown publication wakes this owner on unlock.
    -- Missing initial publication and combat are readiness states, not timers.
    if not lockdown or lockdown.locked then return end
    if private.pendingGUIOpen then
        local request=routeOperation
        local function CurrentRoute()return routeOperation==request end
        local pageID = private.pendingGUIOpen
        local mainOnly = private.pendingGUIUserTab == "main"
        -- Battleground Targets Forever: Friendly Bars are gone; enemy only.
        local targetRole = private.pendingGUITargetsRole and 1 or nil
        private.pendingGUIOpen, private.pendingGUIUserTab, private.pendingGUITargetsRole = nil, nil, nil
        BuildShell()
        if not CurrentRoute()then return end
        local wasOpen = OptionsShown()
        if not CurrentRoute()then return end
        -- Canonicalize the requested route before choosing its modern host.
        -- Existing user alias/default policy is independent of presentation.
        if pageID ~= true then
            local record = pageByID[pageID]
            if not record or record.unavailable then record = DefaultFeaturePage() end
            if record then pageID = record.id end
        end
        -- Read current intent at handoff, without eagerly constructing pages.
        -- Explicit sub-tabs (including disabled ones) still win. Workshop A60.
        if mainOnly and pageID == "targets" then
            pageID, targetRole = private.FirstEnabledUITargetsPage()
        elseif mainOnly and pageID == "nameplates" then
            pageID = private.FirstEnabledUINameplatesPage()
        elseif mainOnly and pageID == "raidframes" then
            pageID = private.FirstEnabledUIRaidFramesPage()
        end
        local targetRoute = (pageID == "targets" or pageID == "targets.epicBattleground" or pageID=="targets.dueling"
            or private.NameplatesRoute(pageID)~=nil
            or private.RaidFramesRoute(pageID)~=nil
            or pageID == "profiles" or pageID == "keybindings")
            and pageByID[pageID] and not pageByID[pageID].unavailable
            and not pageByID[pageID].disabled
        if pageID ~= true and pageByID[pageID] and pageByID[pageID].disabled then
            -- Reject before switching canvases: a disabled link must not tear
            -- down the current landscape page. Deferred work still runs. A60.
        elseif pageID == true then
            -- Separate canvas; resetting/hiding cached pages retires their input
            -- and preview work before showing the unselected home. Workshop A59.
            CleanSlate(CurrentRoute)
            if not CurrentRoute()then return end
            panel:Hide()
            if not CurrentRoute()then return end
            EnsureHome()
            private.shell:Show()
            local _,_,current=home:ShowMenu(true)
            if not CurrentRoute()or not current or not current()then return end
            local homeCurrent=current
            current=function()return CurrentRoute()and homeCurrent()end
            home:SetDestination(nil)
            if not current()then return end
            if not wasOpen then UI:PlaySound("PanelOpen")end
        elseif targetRoute then
            EnsureHome()
            local opening = not panel:IsVisible() or not panel._targetsPresentation
            if opening or mainOnly then CleanSlate(CurrentRoute)end
            if not CurrentRoute()then return end
            if not panel._targetsPresentation then panel:Hide() end
            local destination = (pageID == "profiles" or pageID == "keybindings") and pageID or "targets"
            if private.NameplatesRoute(pageID)~=nil then
                destination = "nameplates"
            end
            if pageID == "raidframes" or pageByID[pageID].parentID == "raidframes" then destination = "raidframes" end
            private.SetUITargetsPresentation(panel, home, destination)
            private.shell:Show()
            local _,_,current=home:ShowMenu(false)
            if not CurrentRoute()or not current or not current()then return end
            local homeCurrent=current
            current=function()return CurrentRoute()and homeCurrent()end
            home:SetDestination(destination)
            if not current()then return end
            panel:Show()
            if not current()then return end
            SelectPage(pageID,not wasOpen,true,targetRole,current)
            if not current()then return end
            if not wasOpen then UI:PlaySound("PanelOpen")end
        else
            error("BlitzBetaCore UI: required modern route is not materialized", 2)
        end
    end
    if private.RefreshSuiteTestPresentation then private.RefreshSuiteTestPresentation() end
    for key,request in pairs(deferredUI)do
        local finished = request.callback(ctx)
        if (finished~=false)and deferredUI[key]==request then deferredUI[key]=nil end

        -- False parks this exact request. Direct errors stop before removal;
        -- newer requests keep their own authority.
    end
end

private.RegisterCoreDriver({
    id = "core.gui.construct", kind = "reconciler",
    reads = { "core.lockdown", "core.session", "core.bindings" }, writes = {}, invalidateOn = {},

    debtKeys = {}, run = GUIConstructRun,
})

-- Runtime/Lockdown installs its publisher after this file in the TOC.
-- Attach after every cold owner exists, then wake only actual pending UI work
-- after the authoritative native unlock publication. There is no retry clock.
local previousReadyForUnlock=private.OnCoreReady
function private.OnCoreReady()
    if previousReadyForUnlock then previousReadyForUnlock() end
    local previous=private.channelCommitHooks["core.lockdown"]
    assert(type(previous)=="function","BlitzFramesTwo Beta requires the lockdown publication owner")
    private.channelCommitHooks["core.lockdown"]=function(value)
        previous(value)
        if not value.locked and (private.pendingGUIOpen or next(deferredUI)) then
            private.WakeDriver("core.gui.construct")
        end
    end
end

function UI:Defer(key, callback)
    if self ~= UI or not private.ready or type(key) ~= "string"
       or type(callback) ~= "function" then
        error("BlitzBetaCore UI: invalid deferred action", 2)
    end
    deferredUI[key]={callback=callback}
    private.WakeDriver("core.gui.construct")
end

function UI:Open(pageID)
    if self ~= UI or not private.ready then
        error("BlitzBetaCore UI: unavailable", 2)
    end
    local request={};routeOperation=request
    if private.RetireSuiteTest then private.RetireSuiteTest() end
    if routeOperation~=request then return false,"superseded"end
    -- Resolve after BuildShell has materialized the cold route records. A
    -- pre-construction lookup would discard a valid first-open destination.
    -- True is the cold clean-slate request, distinct from every explicit route.
    private.pendingGUIOpen = type(pageID) == "string" and pageID ~= "" and pageID or true
    private.pendingGUIUserTab = nil
    private.pendingGUITargetsRole = nil
    private.WakeDriver("core.gui.construct")
    if routeOperation~=request then return false,"superseded"end
    return function()return routeOperation==request end,"queued"
end

function UI:Close()
    if self ~= UI then error("BlitzBetaCore UI: foreign receiver", 2) end
    -- Retiring a test can hide the whole window immediately. Capture intent
    -- first so an X/minimap close still produces exactly one close sound.
    local request={};routeOperation=request
    local wasOpen=OptionsShown()or(private.IsSuiteTestWanted and private.IsSuiteTestWanted())
    if routeOperation~=request then return end
    if private.RetireSuiteTest then private.RetireSuiteTest()end
    if routeOperation~=request then return end
    private.pendingGUIOpen, private.pendingGUIUserTab, private.pendingGUITargetsRole = nil, nil, nil
    if wasOpen then UI:PlaySound("PanelClose")end
    if routeOperation~=request then return end
    if panel then panel:Hide()end
    if routeOperation~=request then return end
    if home then home:HideMenu()end
    if routeOperation~=request then return end
    if private.shell then private.shell:Hide()end
end

function UI:OnClose(callback)
    if self ~= UI or not panel or type(callback) ~= "function" then
        error("BlitzBetaCore UI: close subscription requires constructed options", 2)
    end
    -- A60: presentation mounts may hide the panel without closing options.
    -- Only the suite shell's close retires cached embedded preview authority.
    UI:OnDeactivate(private.shell, callback)
end

function private.PrepareShell()
    local shell = CreateFrame("Frame", "BlitzBetaCoreShell", UIParent)
    shell:SetSize(1, 1)
    shell:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    shell:Hide()
    return shell
end

SLASH_BLITZBETACORE1 = "/bf2"
SLASH_BLITZBETACORE2 = "/bft"
SLASH_BLITZBETACORE3 = "/btf"
SlashCmdList.BLITZBETACORE = function(message)
    local route = message and message:match("^%s*(.-)%s*$") or ""
    if route == "debug" and private.PrintDuelDebug then private.PrintDuelDebug() return end
    UI:Open(route)
end

BlitzBetaCore_OpenCompartment = function()
    UI:Open()
end