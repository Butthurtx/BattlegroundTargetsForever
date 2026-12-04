local _, private = ...
local UI, Media = private.facade.UI, private.facade.Media
local ROOT = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\"
local destinations = {
    { "targets", "Targets", "Module Inactive" },
    -- Battleground Targets Forever: Nameplate Auras removed.
    { "raidframes", "Raid\nFrames", "Module Inactive" },
    { "keybindings", "Keybinds", "Requires an installed addon with keybinds" },
    { "profiles", "Profiles", "Requires an installed Blitz addon" },
}
local sceneNames = { "AshmanesFall", "GrizzlyHills", "Hallowfall", "Ulduar" }
local sceneIndexes = { nameplates = 1, keybindings = 2, profiles = 3, raidframes = 4 }

local function Texture(parent, name, layer)
    local texture = parent:CreateTexture(nil, layer or "ARTWORK")
    texture:SetTexture(ROOT .. name .. ".tga")
    texture:SetSnapToPixelGrid(false) texture:SetTexelSnappingBias(0)
    return texture
end

local function Bind(parent,frame)
    private.MenuScene:Bind(private.MenuScene:Of(parent),frame)
    return frame
end
local function Text(parent,value,size,fit)
    local label
    local policy={kind="menu",size=size,flags="",fit=fit,public=true}
    if fit~="none"then policy.width=function()return label:GetWidth()end end
    label=private.NewMenuCopy(parent,value,policy,true)
    label:SetWordWrap(fit=="wrap")
    label:SetTextColor(.90,.93,1,1)
    label:SetShadowColor(0,0,0,.65);label:SetShadowOffset(1,-1)
    return label
end
local function ColdBlocker(parent)
    local shield=CreateFrame("Button",nil,parent)
    shield:SetAllPoints(parent);shield:SetFrameLevel(parent:GetFrameLevel()+1000)
    shield:EnableMouse(true);shield:EnableMouseWheel(true)
    shield:SetScript("OnMouseDown",function()end)
    shield:SetScript("OnMouseWheel",function()end)
    return shield
end
local function Include(label,included)
    local home=label._homeCopyOwner
    label._homeCopyIncluded=included
    local Scene=private.MenuScene
    Scene:Include(Scene:Of(label),label,included and not(home and home._contentsHidden))
    label:SetShown(included)
end
local function ContentCopy(home,label)
    label._homeCopyOwner,label._homeCopyIncluded=home,true
    home._contentCopies[#home._contentCopies+1]=label
    return label
end
local function Lease(home)
    local current=home._menuEntry:CaptureLease()
    return function()return current()end
end

-- Configured intent, not venue eligibility or an event-only maintenance owner.
-- Installed disabled modules remain navigable. Reference: Workshop A53.
-- The tiles answer for the venue tab being viewed (the open module's venue
-- selector); with no module open they answer for every venue together.
local viewedVenue
local venueRefreshers = {}
local function ModuleDisabled(id)
    if id == "nameplates" then return not private.NameplateModuleEnabled(viewedVenue) end
    if id == "raidframes" then return not private.RaidFrameModuleEnabled(viewedVenue) end
    if id ~= "targets" then return false end
    if not private.candidateByID.targets then return true end
    for _, venue in ipairs(viewedVenue and { viewedVenue } or { "battleground", "epicBattleground" }) do
        local prefix = "targets." .. venue
        if private.GetDesiredSetting(prefix .. ".enabled") and
            (private.GetDesiredSetting(prefix .. ".enemy.enabled") or private.GetDesiredSetting(prefix .. ".friendly.enabled")) then
            return false
        end
    end
    return true
end
function private.SetUIHomeVenue(venue)
    if viewedVenue == venue then return end
    viewedVenue = venue
    for index = 1, #venueRefreshers do venueRefreshers[index]() end
end

local function Navigation(home, spec, record, index, openTab)
    local button = Bind(home,CreateFrame("Button",nil,home))
    button:SetSize(148, 124)
    -- Middle destination (Raid Frames) shares the preview/window axis. A59.
    button:SetPoint("TOP", home, "TOP", (index - (#destinations + 1) / 2) * 148, -50)
    button:RegisterForClicks("LeftButtonDown")
    button._homeNavigationID = spec[1]
    local visual = private.NewUIFeedbackVisual(button,148,124)
    local icon = Texture(visual, "nav_" .. spec[1])
    icon:SetSize(88, 88) icon:SetPoint("CENTER", visual, "TOP", 0, -40)
    local twoLines=spec[2]:find("\n",1,true)~=nil
    local label=ContentCopy(home,Text(visual,spec[2],17,twoLines and"wrap"or"single"))
    label:SetPoint("TOP", visual, "TOP", 0, -74)
    -- A two-line name (its own break) gets a second line's height.
    label:SetSize(144, twoLines and 46 or 28)
    label:SetJustifyH("CENTER") label:SetWordWrap(twoLines)
    if index > 1 then
        local separator = button:CreateTexture(nil, "BACKGROUND")
        separator:SetColorTexture(0.50, 0.55, 0.60, 0.14)
        separator:SetSize(1, 32) separator:SetPoint("TOPLEFT", button, "TOPLEFT", 0, -22)
        button.separator = separator
    end
    button._label, button.icon = label, icon
    home.navigation[spec[1]] = button
    local hint
    if (spec[1] == "targets" or spec[1] == "raidframes") and spec[3] then
        -- Battleground Targets Forever: neighbours sit 148 apart now; keep
        -- each caption inside its own column.
        hint = ContentCopy(home,Text(button,spec[3],13,"single"))
        hint:SetPoint("BOTTOM", icon, "TOP", 0, 6)
        hint:SetSize(140, 24) hint:SetWordWrap(false) hint:SetJustifyH("CENTER")
        hint:SetTextColor(0.72, 0.68, 0.56, 1)
        button._requirement = hint
    end
    if not record or record.unavailable or record.disabled then
        icon:SetVertexColor(0.4, 0.4, 0.4, 0.75) label:SetTextColor(0.43, 0.43, 0.43, 0.75)
        if not hint then
            hint = ContentCopy(home,Text(button,spec[3] or "Not Available",9,"wrap"))
            hint:SetPoint("BOTTOM", icon, "TOP", 0, 6)
            hint:SetSize(144, 36) hint:SetWordWrap(true) hint:SetJustifyH("CENTER")
            hint:SetTextColor(0.72, 0.68, 0.56, 1)
            button._requirement = hint
        end
        -- A module that is not installed says so under Module Inactive,
        -- which stays level with the other tiles' Module Inactive.
        if spec[4] then
            local note = ContentCopy(home,Text(button,spec[4],12,"single"))
            note:SetPoint("TOP", hint, "BOTTOM", 0, 2)
            note:SetSize(170, 20) note:SetWordWrap(false) note:SetJustifyH("CENTER")
            note:SetTextColor(0.72, 0.68, 0.56, 1)
            button._requirementNote = note
        end
        button:Disable() button:EnableMouse(false)
        return
    end
    local glow = Texture(visual, "nav_glow", "BACKGROUND")
    glow:SetSize(140, 108) glow:SetPoint("CENTER", icon, "CENTER", 0, 0)
    glow:SetBlendMode("ADD")
    local selectedGlow=Texture(button,"nav_glow","BACKGROUND")
    selectedGlow:SetSize(140,108)selectedGlow:SetPoint("CENTER",button,"TOP",0,-40)
    selectedGlow:SetBlendMode("ADD")
    local tween,selection
    local pressed = false
    -- Selection keeps its gold; pointer feedback adds a brighter cream tint
    -- and broader halo through the same finite motion owner.
    local function PaintSelection(value)
        local hover=tween and tween.value or 0
        local tint=button._feedback.brightness
        selectedGlow:SetAlpha(value*.58)glow:SetAlpha(button._feedback.look.glow)
        if button._moduleDisabled then
            icon:SetVertexColor(.4*tint, .4*tint, .4*tint, .75)
            label:SetTextColor(.43*tint, .43*tint, .43*tint, .75)
        else
            local ir,ig,ib=.60+.40*value,.63+.13*value,.68-.26*value
            local lr,lg,lb=.65+.35*value,.67+.10*value,.71-.29*value
            icon:SetVertexColor((ir+(1-ir)*hover)*tint,(ig+(.94-ig)*hover)*tint,(ib+(.78-ib)*hover)*tint,1)
            label:SetTextColor((lr+(1-lr)*hover)*tint,(lg+(.94-lg)*hover)*tint,(lb+(.78-lb)*hover)*tint,1)
        end
    end
    tween=private.NewUIFeedbackGlow(button,function(value)
        PaintSelection(selection and selection.value or 0)
    end)
    selection=private.NewUITween(button,0,PaintSelection)
    if hint then
        local function Refresh()
            button._moduleDisabled = ModuleDisabled(spec[1])
            Include(hint,button._moduleDisabled)
            PaintSelection(selection.value)
        end
        private.RegisterUIValueControl(button, Refresh)
        venueRefreshers[#venueRefreshers + 1] = Refresh
        Refresh()
    end
    tween.paint(tween.value)
    private.SnapUITween(selection, 0)
    local function PaintAction()
        private.SetUIFeedback(button, button._hovered, pressed)
        PaintSelection(selection.value)
    end
    button:SetScript("OnEnter", function()
        button._hovered = true
        PaintAction()
    end)
    local function Release()
        button._hovered, pressed = false, false
        PaintAction()
    end
    button:HookScript("OnDisable",function()Release();private.ResetUIFeedback(button)end)
    button:SetScript("OnLeave", Release)
    button:SetScript("OnHide", Release)
    button:SetScript("OnMouseDown", function(_, mouseButton)
        if mouseButton == "LeftButton" and button:IsEnabled() then pressed = true PaintAction() end
    end)
    button:SetScript("OnMouseUp", function(_, mouseButton)
        if mouseButton == "LeftButton" then pressed = false PaintAction() end
    end)
    UI:OnDeactivate(button, Release)
    button:SetScript("OnClick", function()
        private.FinishUITween(home.navigationEntrance)
        openTab(record.id, true)
    end)
    button.glow = glow
    button.selection = selection
end

-------------------------------------------------------------------------------
-- UI Volume and UI Scale: an icon over its value, top right beside the close
-- button, laid out as the navigation. A click opens the rungs, each drawn a
-- size larger than the last; the rung chosen applies at once and the value
-- flashes gold. Hover lights them as the navigation and names them in a
-- tooltip; Esc or a click elsewhere closes the rungs. Volume previews its new
-- level with a click once the setting lands, and the speaker shows the level.
-- The Minimap Icon is account chrome, not a profile setting: it reads and
-- writes its own store, Shown or Hidden. So is the Language (UI/Locale.lua):
-- a titled list of every language in its own name; the one in use is lit (the
-- client's until another is chosen), and a choice reloads the interface, which
-- builds the menus again in it.
-------------------------------------------------------------------------------
local function MinimapShown()
    local shown=private.db.account.chrome.minimapShown
    assert(not issecretvalue(shown)and type(shown)=="boolean",
        "BlitzFramesTwo Beta: canonical minimap preference required")
    return shown
end
local function LanguageRungs()
    local rungs = {}
    for _, language in ipairs(private.facade.Locale:Languages()) do rungs[#rungs + 1] = language.code end
    return rungs
end
local function LanguageName(code)
    for _, language in ipairs(private.facade.Locale:Languages()) do
        if language.code == code then return language.name end
    end
end
local UTILITIES = {
    { id = "scale", title = "UI Scale", path = "core.shared.optionsScale",
      help = "The size of this window. The bars' preview shows its size against live.",
      rungs = { 0.6, 0.7, 0.8, 0.9, 1 }, sizes = { 11, 14, 17, 20, 24 } },
    { id = "volume", title = "UI Volume", path = "core.shared.uiSoundVolume",
      help = "The volume of this window's sounds. Off silences them.",
      rungs = { 0, 0.2, 0.4, 0.6, 0.8, 1 }, sizes = { 11, 12, 14, 17, 20, 24 } },
    { id = "minimap", title = "Minimap Icon",
      help = "Show or hide minimap icon. /bf2 or /bft to open options.",
      rungs = { true, false }, sizes = { 14, 14 },
      get = MinimapShown,
      set = function(shown)
          private.db.account.chrome.minimapShown = shown
          private.WakeDriver("core.gui.chrome")
      end },
    { id = "language", title = "Language", menuTitle = "Language",
      help = "The language of this window, its tooltips and notices. The interface reloads to change it.",
      menuWidth = 220, rungs = LanguageRungs(), sizes = {},
      get = function() return private.facade.Locale:Code() end,
      set = function(code)
          if InCombatLockdown() then
              private.Say(private.facade.Locale:Resolve("Unavailable during combat"))
              return
          end
          private.facade.Locale:Choose(code)
      end },
}
for _ in ipairs(UTILITIES[#UTILITIES].rungs) do table.insert(UTILITIES[#UTILITIES].sizes, 14) end
local GOLD = { 1.00, 0.92, 0.72 }
local REST = { 0.90, 0.93, 1.00 }

local function UtilityText(spec, value)
    if spec.id == "language" then return LanguageName(value) end
    if spec.id == "minimap" then return value and "Shown" or "Hidden" end
    if spec.id == "volume" and value <= 0 then return "Off" end
    return string.format("%d%%", math.floor(value * 100 + 0.5))
end

-- The language icons carry the region half of the code (DE FR ES MX IT BR RU KR CN TW), except English: UK, as
-- its copy is written in British spelling.
local function UtilityIcon(spec, value)
    if spec.id == "language" then
        local code = private.facade.Locale:Code()
        return "util_lang_" .. (code == "enUS" and "UK" or code:sub(3, 4))
    end
    if spec.id == "scale" then return "util_scale" end
    if spec.id == "minimap" then return value and "util_minimap_shown" or "util_minimap_hidden" end
    if value <= 0 then return "util_volume_off" end
    return value <= 0.4 and "util_volume_low" or "util_volume_high"
end

local function Utility(home, spec, anchor, catcher)
    local Settings = private.facade.Settings
    local button = Bind(home,CreateFrame("Button",nil,home))
    home.utilities[spec.id]=button -- Reserve ownership before dependent construction.
    button:SetSize(64, 70)
    button:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -8, 0)
    button:SetFrameLevel(home:GetFrameLevel() + 100)
    button:RegisterForClicks("LeftButtonDown")
    local visual=private.NewUIFeedbackVisual(button,64,70)
    local icon = Texture(visual, UtilityIcon(spec, 1))
    icon:SetSize(52, 52) icon:SetPoint("TOP", visual, "TOP", 0, 0)
    local glow = Texture(visual, "nav_glow", "BACKGROUND")
    glow:SetSize(64, 54) glow:SetPoint("CENTER", icon, "CENTER", 0, 0)
    glow:SetBlendMode("ADD")
    local value = ContentCopy(home,Text(visual,"",14,"single"))
    value:SetPoint("TOP", icon, "BOTTOM", 0, 10)
    value:SetSize(64, 18) value:SetJustifyH("CENTER") value:SetWordWrap(false)
    -- Match the main tabs: an open choice keeps its gold, while pointer
    -- hover adds the same cream tint and stronger halo to icon and value.
    local selectedGlow=Texture(button,"nav_glow","BACKGROUND")
    selectedGlow:SetSize(64,54)selectedGlow:SetPoint("CENTER",button,"TOP",0,-26)
    selectedGlow:SetBlendMode("ADD")
    local light, selection
    local function PaintSelection(v)
        local hover = light and light.value or 0
        local tint=button._feedback.brightness
        selectedGlow:SetAlpha(v*.58)glow:SetAlpha(button._feedback.look.glow)
        local ir, ig, ib = .60 + .40 * v, .63 + .13 * v, .68 - .26 * v
        local lr, lg, lb = .65 + .35 * v, .67 + .10 * v, .71 - .29 * v
        icon:SetVertexColor((ir+(1-ir)*hover)*tint,(ig+(.94-ig)*hover)*tint,(ib+(.78-ib)*hover)*tint,1)
        value:SetTextColor((lr+(1-lr)*hover)*tint,(lg+(.94-lg)*hover)*tint,(lb+(.78-lb)*hover)*tint,1)
    end
    light = private.NewUIFeedbackGlow(button,function() PaintSelection(selection and selection.value or 0) end)
    selection = private.NewUITween(button, 0, PaintSelection)
    private.ResetUIFeedback(button)
    private.SnapUITween(selection, 0)
    button.selection, button.glow = selection, glow

    local menu=CreateFrame("Frame",nil,home,"BackdropTemplate")
    button._menu=menu
    menu:Hide()
    local menuBlocker=ColdBlocker(menu)
    menu._menuEntry=private.NewMenuEntry(menu,private.MenuScene:Of(home),function()end,false,{
        cold=function(current)
            if not current()then return end
            menu:SetAlpha(0)
            if current()then menuBlocker:Show()end
        end,
        ready=function(current)
            if not current()then return end
            menu:SetAlpha(1)
            if current()then menuBlocker:Hide()end
        end,
        depart=function(current)
            if current()then menuBlocker:Show()end
        end,
    })
    private.MenuScene:Bind(menu._menuEntry.scene,menuBlocker)
    menu:SetFrameLevel(home:GetFrameLevel() + 120)
    menu:SetBackdrop({ bgFile = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga",
        edgeFile = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\TooltipBorder.tga", edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    menu:SetBackdropColor(0.11, 0.13, 0.15, 0.99)
    menu:SetBackdropBorderColor(0.38, 0.35, 0.30, 0.95)
    menu:SetPoint("TOP", button, "BOTTOM", 0, -6)
    menu:EnableMouse(true)
    menu:EnableKeyboard(true)
    local rows = {}
    local function Current()
        if spec.get then return spec.get() end
        return private.GetDesiredSetting(spec.path)
    end
    local function Same(a, b)
        if type(a) == "number" then return math.abs(a - b) < 0.001 end
        return a == b
    end
    local Refresh
    local function PaintRow(row)
        local chosen = Same(Current(), row._rung)
        local lit = chosen
        local r, g, b = lit and GOLD[1] or REST[1], lit and GOLD[2] or REST[2], lit and GOLD[3] or REST[3]
        local hover=row._feedbackGlow.value
        r,g,b=r+(1-r)*hover,g+(.94-g)*hover,b+(.78-b)*hover
        if row._image then row._image:SetVertexColor(r, g, b, 1) else row._text:SetTextColor(r, g, b, 1) end
        row._selectedFill:SetColorTexture(1,.92,.72,chosen and .10 or 0)
        row._fill:SetColorTexture(1,.92+.08*hover,.72+.28*hover,hover*.08)
    end
    local function Choose(rung)
        menu:Hide()
        if Same(Current(), rung) then
            if spec.id == "volume" then UI:PlaySound("ButtonClick") end
        elseif spec.set then
            spec.set(rung)
            Refresh()
            UI:PlaySound("Toggle")
        else
            button._previewPending = spec.id == "volume" or nil
            local tx = Settings:Begin("core", "home " .. spec.id)
            tx:Set(spec.path, rung)
            tx:Commit()
        end
        private.SnapUITween(selection, 1)
        private.SetUIStateTint(selection, 0)
        private.SetUIFeedback(button,button._hovered,false)
    end
    local y = -8
    if spec.menuTitle then
        -- A title over the choices, not one of them.
        local title = Text(menu,spec.menuTitle,14,"single")
        title:SetPoint("TOP", menu, "TOP", 0, y - 4)
        title:SetSize((spec.menuWidth or 120) - 16, 20) title:SetJustifyH("CENTER")
        title:SetTextColor(GOLD[1], GOLD[2], GOLD[3], 1)
        local rule = menu:CreateTexture(nil, "ARTWORK")
        rule:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.35)
        rule:SetSize((spec.menuWidth or 120) - 24, 1)
        rule:SetPoint("TOP", title, "BOTTOM", 0, -4)
        menu._title = title
        y = y - 32
    end
    for index, rung in ipairs(spec.rungs) do
        local size = spec.sizes[index]
        local row=Bind(menu,CreateFrame("Button",nil,menu,
            spec.id=="language"and"InsecureActionButtonTemplate"or nil))
        row:SetSize((spec.menuWidth or 120) - 8, size + 14)
        row:SetPoint("TOP", menu, "TOP", 0, y)
        y = y - (size + 14)
        local visual=Bind(row,private.NewUIFeedbackVisual(row,(spec.menuWidth or 120)-8,size+14))
        row._selectedFill=row:CreateTexture(nil,"BACKGROUND")
        row._selectedFill:SetAllPoints(row)
        local fill = visual:CreateTexture(nil,"BACKGROUND")
        fill:SetAllPoints(visual)
        local text, image
        if spec.id == "language" then
            -- A language's own name, never translated, drawn in the face that writes it and baked into an image
            -- (Workshop/translations/build_language_names.py): the list loads no other font, and a font used
            -- for the first time can draw blank until it has loaded.
            image = visual:CreateTexture(nil, "ARTWORK")
            image:SetTexture(ROOT .. "lang_name_" .. rung .. ".tga")
            image:SetSize(256, 32) image:SetPoint("CENTER", visual, "CENTER", 0, 0)
        else
            text = Text(visual,UtilityText(spec,rung),size,"single")
            text:SetAllPoints(visual) text:SetJustifyH("CENTER")
        end
        row._fill, row._text, row._image, row._rung = fill, text, image, rung
        if image then private.BindUIFeedbackColour(row,image,"GetVertexColor","SetVertexColor")
        else private.BindUIFeedbackColour(row,text,"GetTextColor","SetTextColor")end
        local channel=private.NewUIFeedbackGlow(row,function()PaintRow(row)end)
        row._feedbackGlow=channel
        local function PaintPointer()PaintRow(row)private.SetUIFeedback(row,row._hovered,row._pressed)end
        row:SetScript("OnEnter",function(self)self._hovered=true;PaintPointer()end)
        row:SetScript("OnLeave",function(self)self._hovered,self._pressed=nil,nil;PaintPointer()end)
        row:HookScript("OnMouseDown",function(self)self._pressed=true;PaintPointer()end)
        row:HookScript("OnMouseUp",function(self)self._pressed=nil;PaintPointer()end)
        row:HookScript("OnHide",function(self)self._hovered,self._pressed=nil,nil;private.ResetUIFeedback(row)end)
        if spec.id == "language" then
            -- Keep Blizzard's out-of-combat action handler and let a real
            -- mouse-up run /reload, using the same click path as Forever.
            row:RegisterForClicks("LeftButtonUp")
            row:SetAttribute("useOnKeyDown", false)
            if not Same(Current(), rung) then
                row:SetAttribute("type", "macro")
                row:SetAttribute("macrotext", "/reload")
            end
            -- The macro requests a reload; the post-hook saves the language
            -- before the client tears down this UI. Do not replace OnClick.
            row:HookScript("OnClick", function(_, mouseButton, down)
                if mouseButton == "LeftButton" and not down then Choose(rung) end
            end)
        else
            row:SetScript("OnClick", function() Choose(rung) end)
        end
        rows[#rows + 1] = row
    end
    menu:SetSize(spec.menuWidth or 120, -y + 8)
    menu:SetScript("OnKeyDown", function(self, key)
        self:SetPropagateKeyboardInput(key ~= "ESCAPE")
        if key == "ESCAPE" then self:Hide() end
    end)
    menu:SetScript("OnShow", function()
        private.SetUIStateTint(selection, 1)
        catcher._menu = menu
        catcher:Show()
        for _, row in ipairs(rows) do PaintRow(row) end
    end)
    menu:SetScript("OnHide", function()
        private.SetUIStateTint(selection, 0)
        if catcher._menu == menu then catcher._menu = nil catcher:Hide() end
        private.SetUIFeedback(button,button._hovered,false)
    end)

    function Refresh()
        local current = Current()
        icon:SetTexture(ROOT .. UtilityIcon(spec, current) .. ".tga")
        if spec.id == "language" then
            -- The language in use, in its own name (the menus are drawn in it).
            value:SetText(LanguageName(private.facade.Locale:Code()))
        else
            value:SetText(private.facade.Locale:Resolve(UtilityText(spec, current)))
        end
        if menu:IsShown()then for _,row in ipairs(rows)do PaintRow(row)end end
        -- The new volume, heard once it has landed.
        if button._previewPending then
            button._previewPending = nil
            UI:PlaySound("ButtonClick")
        end
    end
    if spec.path then
        private.RegisterUIValueControl(button, Refresh, spec.path)
    else
        button:HookScript("OnShow", Refresh)
    end
    Refresh()

    button:SetScript("OnEnter", function(self)
        self._hovered = true
        private.SetUIFeedback(button,true,false)
    end)
    button:SetScript("OnLeave", function(self)
        self._hovered = nil
        private.SetUIFeedback(button,false,false)
    end)
    button:HookScript("OnDisable",function(self)self._hovered=nil;private.ResetUIFeedback(button)end)
    button:SetScript("OnMouseDown",function(self)private.SetUIFeedback(button,self._hovered,true)end)
    button:SetScript("OnMouseUp",function(self)private.SetUIFeedback(button,self._hovered,false)end)
    button:HookScript("OnHide", function(self)
        self._hovered = nil
        menu:Hide()
        private.ResetUIFeedback(button)
        private.SnapUITween(selection, 0)
    end)
    button:SetScript("OnClick", function()
        if menu:IsShown() then menu:Hide() return end
        if catcher._menu then catcher._menu:Hide() end
        button.helpTip:Hide()
        local _,_,current=menu._menuEntry:Show(true,function()end)
        if not current or not current()then return end
        private.SetUIStateTint(selection, 1)   -- gold while its rungs are open
        if current()then UI:PlaySound("TabSelect")end
    end)
    -- The addon's own help card, opening below (the controls sit at the top
    -- edge), and never over the open rungs.
    UI:Help(button, spec.title, spec.help, 260)
    local tip = button.helpTip
    tip:ClearAllPoints()
    tip:SetPoint("TOP", button, "BOTTOM", 0, -12)
    button:HookScript("OnEnter", function() if menu:IsShown() then tip:Hide() end end)
    button._menu, button._icon, button._value = menu, icon, value
    return button
end

function private.NewUIHome(shell, records, openTab)
    local home
    local result = (function()
    home = CreateFrame("Frame", "BlitzFramesTwoBetaHome", shell)
    home.navigation,home.utilities,home._contentCopies={},{},{}
    home:Hide()
    home._menuCold=true
    local blocker=ColdBlocker(home)
    home._menuEntry=private.NewMenuEntry(home,nil,function(_,current)home:Fit(current)end,false,{
        cold=function(current)
            if not current()then return end
            home._languageSetup:Depart()
            if not current()then return end
            home._menuCold=true
            private.SnapUITween(home.entrance,0)
            if not current()then return end
            private.SnapUITween(home.navigationEntrance,0)
            if not current()then return end
            blocker:Show()
        end,
        ready=function(current)
            if not current()then return end
            home._menuCold=false
            blocker:Hide()
            if not current()then return end
            private.RestartUITween(home.navigationEntrance,.90)
            if not current()then return end
            private.RestartUITween(home.entrance,.20)
            if current()then home._languageSetup:Ready(current)end
        end,
        depart=function(current)
            if not current()then return end
            home._languageSetup:Depart()
            if not current()then return end
            blocker:Show()
            if not current()then return end
            for _,button in pairs(home.utilities)do
                if button._menu then button._menu:Hide()end
                if not current()then return end
                if button.helpTip then button.helpTip:Hide()end
                if not current()then return end
            end
        end,
    })
    private.MenuScene:Bind(home._menuEntry.scene,blocker)
    home:SetSize(private.UI_HOME_LAYOUT.width,private.UI_HOME_LAYOUT.height)
    home:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    home:SetFrameStrata("DIALOG") home:SetClampedToScreen(true)
    home:SetMovable(true) home:EnableMouse(true) home:RegisterForDrag("LeftButton")
    home:SetScript("OnDragStart", home.StartMoving)
    home:SetScript("OnDragStop", home.StopMovingOrSizing)
    -- A59: keep an opaque sharp base beneath the selected-scene crossfade.
    local clearLandscape = Texture(home, "LandscapeClear", "BACKGROUND")
    clearLandscape:SetDrawLayer("BACKGROUND", -2)
    clearLandscape:SetAllPoints(home)
    clearLandscape:SetTexCoord(0, 1, 0, 1)
    home.clearLandscape = clearLandscape
    local landscape = Texture(home, "Landscape", "BACKGROUND")
    landscape:SetAllPoints(home)
    -- Draw the authored 16:9 scenery whole. The larger window keeps the
    -- same proportions, including when fitted to a smaller display. A59.
    landscape:SetTexCoord(0, 1, 0, 1)
    home.landscape = landscape
    local sceneLayers, scene, sceneValue = {}, nil, 0
    home.destinationScenes = sceneLayers
    local function PaintScenes()
        if home._miniBackdropVisible then
            landscape:Hide() clearLandscape:Hide()
            for _,entry in pairs(sceneLayers) do entry.texture:Hide() end
            return
        end
        local total = 0
        for index = 1, #sceneNames do
            local entry = sceneLayers[index]
            if entry then total = total + entry.tween.value end
        end
        -- Convert scene weights into over-compositing alpha: no clear-scene
        -- flash between destinations or mid-transition reversal. Workshop A59.
        local baseWeight = sceneValue * math.max(0, 1 - total)
        local accumulated = 1 - sceneValue + baseWeight
        landscape:SetAlpha(accumulated > 0 and baseWeight / accumulated or 0)
        landscape:SetShown(baseWeight > 0)
        clearLandscape:SetShown(sceneValue < 1)
        for index = 1, #sceneNames do
            local entry = sceneLayers[index]
            if entry then
                local weight = sceneValue * entry.tween.value
                accumulated = accumulated + weight
                entry.texture:SetAlpha(accumulated > 0 and weight / accumulated or 0)
                entry.texture:SetShown(weight > 0)
            end
        end
    end
    scene = private.NewUITween(home, 0, function(value)
        sceneValue = value PaintScenes()
    end)
    private.SetUITween(scene, 0)
    home.backgroundScene = scene
    -- One reused image resource, a spatial mask and a finite alpha fade. A59.
    local tone = private.NewUITween(home, 0, function(value)
        local focus = home.backgroundFocus
        if focus then focus:SetAlpha(value) focus:SetShown(value > 0 and not home._miniBackdropVisible) end
        private.PaintUITargetsPreviewTone(home, value)
    end)
    private.SetUITween(tone, 0)
    home.backgroundTone = tone
    function home:SetMiniBackdropVisible(shown)
        if self._miniBackdropVisible==shown then return end
        self._miniBackdropVisible=shown
        PaintScenes()
        if self.backgroundFocus then self.backgroundFocus:SetShown(tone.value>0 and not shown) end
    end
    function home:SetDestination(id)
        local selected = sceneIndexes[id]
        if selected and not sceneLayers[selected] then
            local texture = Texture(home, sceneNames[selected], "BACKGROUND")
            texture:SetDrawLayer("BACKGROUND", selected + 1)
            texture:SetAllPoints(home)
            texture:SetTexCoord(0, 1, 0, 1)
            texture:SetAlpha(0) texture:Hide()
            sceneLayers[selected] = { texture = texture, tween = private.NewUITween(home, 0, PaintScenes) }
        end
        if id then
            for index = 1, #sceneNames do
                local entry = sceneLayers[index]
                if entry then private.SetUITween(entry.tween, index == selected and 1 or 0,
                    scene.value == 0 and 0 or 0.20) end
            end
        end
        private.SetUITween(scene, id and 1 or 0, 0.20)
        if id == "targets" and not self.backgroundFocus then
            local focus = Texture(self, "Landscape", "BACKGROUND")
            focus:SetDrawLayer("BACKGROUND", 1)
            focus:SetAllPoints(landscape)
            focus:SetTexCoord(0, 1, 0, 1)
            focus:SetDesaturated(true)
            local mask = self:CreateMaskTexture()
            mask:SetTexture(ROOT .. "FocusMask.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            -- Full-canvas mask: no MaskTexture UV crop dependency. Workshop A59.
            mask:SetAllPoints(focus)
            mask:SetSnapToPixelGrid(false) mask:SetTexelSnappingBias(0)
            focus:AddMaskTexture(mask)
            focus:SetAlpha(0) focus:Hide()
            self.backgroundFocus, self.backgroundFocusMask = focus, mask
        end
        private.SetUITween(tone, id == "targets" and 0.40 or 0, 0.20)
        for key, button in pairs(self.navigation) do
            button._selectedDestination = key == id
            if button.selection then
                private.SetUIStateTint(button.selection, key == id and 1 or 0)

            end
        end
        self:SelectNavigationUnderline(id)
    end
    home:HookScript("OnHide", function()
        private.SetUITween(tone, 0)
        private.SnapUITween(scene, 0)
        for index = 1, #sceneNames do
            local entry = sceneLayers[index]
            if entry then private.SnapUITween(entry.tween, 0) end
        end
    end)
    -- Header smoke edge and rounded border are baked; rebuild if nav moves. A59.
    -- Keep interactive feedback and this neutral hairline independent of the art.
    local rail = home:CreateTexture(nil, "ARTWORK")
    rail:SetColorTexture(0.50, 0.52, 0.54, 0.40)
    rail:SetSnapToPixelGrid(false) rail:SetTexelSnappingBias(0)
    rail:SetSize(772, 1.5) rail:SetPoint("TOP", home, "TOP", 0, -173.25)
    home.navigationRail = rail
    local title=Bind(home,CreateFrame("Frame",nil,home))
    -- The title at 43 (24 x 1.76, the step above the headers), its own
    -- width, no cap.
    local TITLE_SIZE = 32 -- Battleground Targets Forever: longer name
    title:SetPoint("TOPLEFT", home, "TOPLEFT", 60, -62)
    -- One native run preserves kerning; the house face (Optima). A59.
    local logo = private.CreateUIWordmark(title,TITLE_SIZE)
    logo:SetJustifyH("LEFT") logo:SetJustifyV("MIDDLE") logo:SetWordWrap(false)
    logo:SetPoint("TOPLEFT", title, "TOPLEFT", 0, -4)
    -- One anchor and no width: the line is as wide as its text. A width taken
    -- from GetStringWidth at build reads short (first render) and truncated it.
    logo:SetHeight(TITLE_SIZE)
    title:SetSize(640, TITLE_SIZE + 40)
    local version=C_AddOns.GetAddOnMetadata(private.addonName,"Version")
    assert(not issecretvalue(version)and type(version)=="string"and version~="",
        "BlitzFramesTwo Beta: current addon version metadata required")
    local versionText = Text(title,"v"..version,14,"none")
    versionText:SetPoint("TOPLEFT", title, "TOPLEFT", 0, -(4 + TITLE_SIZE + 8))
    versionText:SetTextColor(0.46, 0.49, 0.54, 1)
    -- Battleground Targets Forever: no byline; a plain hidden placeholder
    -- keeps the existing animation code unchanged.
    local author = title:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    author:SetPoint("LEFT", versionText, "RIGHT", 12, 0)
    author:SetTextColor(0.46, 0.49, 0.54, 1)
    author:Hide() -- Battleground Targets Forever: version only, no byline.
    title.logo, title.version, title.author = logo, versionText, author
    home.title = title
    -- Right-edge bear parked until a new placement is chosen. Workshop A59.
    for index, spec in ipairs(destinations) do Navigation(home, spec, records[spec[1]], index, openTab) end
    -- One retained selection mark slides between main tabs, like the subtab
    -- indicator. It does not scale or move with an individual hovered icon.
    local selectionLine=private.NewUINavigationLine(home)
    selectionLine:Hide()
    local selectionTween=private.NewUITween(home,3,function(value)
        local current=Lease(home)
        if not current()then return end
        selectionLine:ClearAllPoints()
        if not current()then return end
        selectionLine:SetPoint("CENTER",home,"TOP",(value-(#destinations+1)/2)*148,-174)
    end)
    home.navigationSelectionLine,home.navigationSelectionTween=selectionLine,selectionTween
    function home:SelectNavigationUnderline(id)
        local selected
        for index,spec in ipairs(destinations) do
            if spec[1]==id and self.navigation[id]:IsEnabled() then selected=index break end
        end
        if not selected then
            self.selectedNavigationIndex=nil selectionLine:Hide()
            private.SnapUITween(selectionTween,selectionTween.target)
            return
        end
        selectionLine:SetShown(not (self._testPanel and self._testPanel.contentsHidden))
        selectionLine:SetAlpha(self.navigation[id]._navigationVisual:GetAlpha())
        if not self.selectedNavigationIndex or not self:IsVisible() then
            private.SnapUITween(selectionTween,selected)
        else private.SetUITween(selectionTween,selected,.25) end
        self.selectedNavigationIndex=selected
    end
    home:HookScript("OnHide",function() private.SnapUITween(selectionTween,selectionTween.target) end)
    -- Deal each visual from its predecessor's settled position, then reveal
    -- the title. Hitboxes and hover zoom stay put throughout the chain.
    -- One finite retained tween, only on actual opening. Reference: A60 / A59.
    local function Progress(elapsed, start, duration)
        return math.max(0, math.min(1, (elapsed - start) / duration))
    end
    local cascade = private.NewUITween(home, 1, function(value)
        local current=Lease(home)
        if not current()then return end
        local elapsed = value * 0.90
        for index, spec in ipairs(destinations) do
            local button = home.navigation[spec[1]]
            local p = Progress(elapsed, (index - 1) * 0.11, 0.11)
            local visual = button._navigationVisual
            visual:ClearAllPoints()
            if not current()then return end
            visual:SetPoint("CENTER", button, "CENTER", index == 1 and 0 or -148 * (1 - p), 0)
            if not current()then return end
            visual:SetAlpha(p)
            if not current()then return end
            if index==home.selectedNavigationIndex then selectionLine:SetAlpha(p) end
            if not current()then return end
            if button.separator then button.separator:SetAlpha(p) end
            if not current()then return end
            if button._requirement then button._requirement:SetAlpha(p) end
            if not current()then return end
            if button._requirementNote then button._requirementNote:SetAlpha(p) end
            if not current()then return end
        end
        local p = Progress(elapsed, 0.55, 0.20)
        logo:SetAlpha(p)
        if not current()then return end
        logo:ClearAllPoints()
        if not current()then return end
        logo:SetPoint("TOPLEFT", title, "TOPLEFT", 0, -4 - 6 * (1 - p))
        if not current()then return end
        local byline = Progress(elapsed, 0.75, 0.15)
        versionText:SetAlpha(byline)
        if current()then author:SetAlpha(0)end
    end)
    cascade.linear = true
    home.navigationEntrance = cascade
    home:HookScript("OnHide", function() private.FinishUITween(cascade) end)

    local close = Bind(home,CreateFrame("Button", nil, home))
    close:SetSize(48, 48) close:SetPoint("TOPRIGHT", home, "TOPRIGHT", -16, -20)
    close:RegisterForClicks("LeftButtonDown")
    local closeVisual=private.NewUIFeedbackVisual(close,48,48)
    local cross=Texture(closeVisual,"close")
    cross:SetSize(64,64)cross:SetPoint("CENTER",closeVisual,"CENTER")
    local halo=Texture(closeVisual,"nav_glow","BACKGROUND")
    halo:SetAllPoints(closeVisual)halo:SetBlendMode("ADD")
    private.BindUIFeedbackPaint(close,function(state)
        local strength=state.look.glow/private.FeedbackMotion.hoverGlow
        cross:SetVertexColor(state.brightness,(1-.22*strength)*state.brightness,(1-.70*strength)*state.brightness,1)
        halo:SetAlpha(state.look.glow)
    end)
    local hovered,pressed=false,false
    local function PaintClose()
        private.SetUIFeedback(close,hovered,pressed)
    end
    local function ClearClose()hovered,pressed=false,false;PaintClose()end
    close:SetScript("OnEnter",function()hovered=true;PaintClose()end)
    close:SetScript("OnLeave",ClearClose)close:HookScript("OnHide",ClearClose)
    close:HookScript("OnMouseDown",function()pressed=true;PaintClose()end)
    close:HookScript("OnMouseUp",function()pressed=false;PaintClose()end)
    UI:OnDeactivate(close,ClearClose)
    private.FeedbackMotion:Refresh(close._feedback)
    close:SetScript("OnClick", function() UI:Close() end)
    home.close = close

    local function Fit(current)
        current=current or Lease(home)
        if not current()then return end
        local width=UIParent:GetWidth()
        if not current()then return end
        local height=UIParent:GetHeight()
        if not current()then return end
        assert(not issecretvalue(width)and type(width)=="number"and width==width and width<math.huge
            and not issecretvalue(height)and type(height)=="number"and height==height and height<math.huge,
            "BlitzFramesTwo Beta: public screen dimensions required")
        if width <= 0 or height <= 0 then return end
        -- Preserve the controls' authored scale on the larger 16:9 canvas.
        -- Screen fitting still keeps the full window inside the display.
        local requested = private.GetDesiredSetting("core.shared.optionsScale") * (1536 / 1920)
        local layout = private.UI_HOME_LAYOUT
        local fitted = math.min(requested, width * 0.96 / layout.width, height * 0.96 / layout.height)
        local previous=home:GetScale()
        if not current()then return end
        if previous~=fitted then home:SetScale(fitted)end
        if not current()then return end
        if home.RefreshTestPanelPosition then home:RefreshTestPanelPosition()end
        if not current()then return end
        private.RefreshUIPreviewScales()
    end
    home.Fit=function(_,current)return Fit(current)end
    function home:SetNavigationShown(shown)
        assert(not issecretvalue(shown)and type(shown)=="boolean",
            "BlitzFramesTwo Beta: public Home contents intent required")
        local current=Lease(self)
        self._contentsHidden=not shown
        for _,label in ipairs(self._contentCopies)do
            private.MenuScene:Include(self._menuEntry.scene,label,shown and label._homeCopyIncluded)
            if not current()then return end
        end
        self.navigationRail:SetShown(shown)
        if not current()then return end
        self.navigationSelectionLine:SetShown(shown and self.selectedNavigationIndex~=nil)
        if not current()then return end
        for _,group in ipairs({self.navigation,self.utilities})do
            for _,button in pairs(group)do
                button:SetShown(shown)
                if not current()then return end
            end
        end
    end
    -- UI Scale, UI Volume and the Minimap Icon beside the close button; a
    -- click anywhere else closes an open set of rungs.
    local catcher = CreateFrame("Button", nil, home)
    home._utilityCatcher = catcher
    catcher:Hide()
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameLevel(home:GetFrameLevel() + 110)
    catcher:SetScript("OnClick", function(self) if self._menu then self._menu:Hide() end end)
    home.utilities = {}
    local anchor = close
    for _, spec in ipairs(UTILITIES) do
        local button = Utility(home, spec, anchor, catcher)
        home.utilities[spec.id] = button
        anchor = button
    end
    home:HookScript("OnHide", function() if catcher._menu then catcher._menu:Hide() end end)
    private.RegisterUIValueControl(home, function() Fit() end, "core.shared.optionsScale")
    home:HookScript("OnShow", function() Fit() end)
    UIParent:HookScript("OnSizeChanged", function() if home:IsVisible() then Fit() end end)
    local entrance=private.NewUITween(home,1,function(value)home:SetAlpha(home._menuCold and 0 or value)end)
    home.entrance = entrance
    home:HookScript("OnHide",function()
        home._menuCold=true
        home:StopMovingOrSizing()
        private.FinishUITween(entrance)
    end)
    function home:ShowMenu(restart)
        return self._menuEntry:Show(restart,function(current)
            if current()then self:Fit(current)end
        end)
    end
    function home:HideMenu()return self._menuEntry:Hide()end
    private.AttachUITestPanel(home)
    private.AttachUILanguageSetup(home)
    return home
    end)()

    return result
end
