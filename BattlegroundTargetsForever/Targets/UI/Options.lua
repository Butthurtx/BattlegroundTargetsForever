local _, core = ...
local private = core.modules.targets

local UI = BlitzBetaCore.UI
local LABEL_ALIGNMENTS = { "left", "middle" }
local TEAM_TARGET_MODES = { "none", "small", "large" }
local TEAM_TARGET_LABELS = { "None", "Small", "Large" }
local ROLE_ICON_MODES = { "none", "small", "large" }
local ROLE_ICON_LABELS = { "None", "Small", "Large" }
local CLASS_ART_TYPES = { "none", "icon" }
local CLASS_ART_LABELS = { "None", "Icon" }
local POWER_MODES = { "none", "all" }
local RANGE_MODES = { "off", "nameplate", "ability" }
local EPIC_RANGE_MODES = { "off", "nameplate" }
local ENEMY_PINGS = { "Attack", "Warning", "Assist", "OnMyWay" }
local FRIENDLY_PINGS = { "Assist", "OnMyWay" }
-- The game names its own pings (the ping keybindings): the dropdowns show those names, in the client's language.
local PING_BINDING = { Attack = "PINGATTACK", Warning = "PINGWARNING", Assist = "PINGASSIST", OnMyWay = "PINGONMYWAY" }
local function PingLabels(choices)
    local labels = { verbatim = true, public = false }
    for index, choice in ipairs(choices) do labels[index] = GetBindingName(PING_BINDING[choice]) end
    return labels
end
-- Section headings follow the final control, including on shorter Friendly
-- and Epic panes. Checkbox hit boxes are taller than their visible pills.
local SECTION_GAP = 30
local BAR_SECTION_GAP = SECTION_GAP + 40 / 3
local HEADER_ROW_GAP, BAR_ROW_GAP = 58, 48
local function SectionAfter(control, gap)
    local _, _, _, _, y = control:GetPoint(1)
    local height = control:GetHeight()
    if control._togglePill then height = (height + control._togglePill:GetHeight()) / 2 end
    return y - height - (gap or SECTION_GAP)
end
local NAMEPLATE_RANGE_CAP = 60
-- A bar's macro holds 255 bytes; the lines around the body (/cleartarget,
-- /targetexact <name>, /targetlasttarget: Targets/Secure.lua) take 45 plus a
-- name of up to 48, leaving 162. 160 to be safe (author, 2026-09-30).
local MACRO_BODY_CAP = 160
local function CopyPolicy(region,kind,size,fit)
    local policy={kind=kind,size=size,flags="",fit=fit,public=true}
    if fit~="none"then policy.width=function()return region:GetWidth()end end
    local Scene=core.MenuScene
    Scene:SetPolicy(Scene:Of(region),region,policy)
end
local function HeaderToggle(page,x,y,text,path,parent)
    UI:At(page,x,y,390)
    local label=UI:Header(page,text)
    label:SetWidth(300) label:SetWordWrap(false)
    local band=label._headerBand
    if band and band.rule then
        band.rule:ClearAllPoints() band.rule:SetPoint("TOPLEFT",0,-32)
    end
    UI:At(page,x,y+3,390)
    local toggle=UI:Checkbox(page,"","targets",path,parent,true)
    local replaced=toggle._optionRegions[1]
    core.MenuScene:Include(core.MenuScene:Of(replaced),replaced,false)
    replaced:Hide() toggle._optionRegions={label} toggle._headerBand=band
    return toggle
end
local function EnableBars(page,prefix,parent)
    UI:Condition(page,nil)
    page._requiresModule=nil
    page._enableBars=HeaderToggle(page,36,-8,"Enable Bars",prefix..".enabled",parent..".enabled")
    page._requiresModule="targets"
end
local function RangeNote(page,rangeCheck,prefix)
    local Scene=core.MenuScene
    local scene=Scene:Of(page)
    local label=rangeCheck._optionRegions[1]
    local note=UI:Note(page,"")
    Scene:SetPolicy(scene,note,{kind="mixed",size=11,flags="",fit="single",public=true,width=function()return note:GetWidth()end})
    Scene:Include(scene,note,false)
    note:Hide();note:SetWidth(200);note:SetHeight(16);note:SetWordWrap(false);note:SetJustifyH("CENTER")
    local watcher=CreateFrame("Frame",nil,page)
    Scene:Bind(scene,watcher)
    watcher:SetSize(1,1);watcher:SetPoint("TOPLEFT");watcher:EnableMouse(false)
    local life,intent,work,visible
    local function Owns(own)
        if life~=own or intent~=own then return false end
        local current=own.current()
        return current and life==own and intent==own
    end
    local function Current(own,request)
        return work==request and Owns(own)and work==request
    end
    local function Retire(own)
        if intent~=own then return false end
        life,work,visible=nil,nil,false

        local function Attempt(fn)
            if intent~=own then return end
            fn()

        end
        Attempt(function()watcher:UnregisterAllEvents()end)
        Attempt(function()Scene:Include(scene,note,false)end)
        Attempt(function()note:Hide()end)

        return intent==own
    end
    local function Guard(own,request,metrics,fn)
        local a = fn()

        return a
    end
    local function Refresh(own)
        if not own or life~=own or intent~=own then return false end
        local request={};work=request
        return Guard(own,request,false,function()
            if not Current(own,request)then return false end

            local mode=core.facade.Settings:Get(prefix..".rangeMode")
            if not Current(own,request)then return false end
            assert(not issecretvalue(mode)and(mode=="off"or mode=="nameplate"
                or mode=="ability"and(prefix=="targets.battleground.enemy"or prefix=="targets.dueling.enemy")),
                "BlitzFramesTwo Beta: explicit range-note mode required")
            local text=""
            local wanted=mode=="nameplate"
            if wanted then
                local raw=C_CVar.GetCVar("nameplateMaxDistance")
                if not Current(own,request)then return false end
                assert(not issecretvalue(raw)and type(raw)=="string",
                    "BlitzFramesTwo Beta: public native nameplate distance required")
                local distance=tonumber(raw)
                assert(distance and distance>=0 and distance<math.huge,
                    "BlitzFramesTwo Beta: invalid native nameplate distance")
                local template=core.facade.Locale:GetMenu("NAMEPLATE_RANGE")
                if not Current(own,request)then return false end
                assert(not issecretvalue(template)and type(template)=="string",
                    "BlitzFramesTwo Beta: public range-note translation required")
                text=string.format(template,math.min(distance,NAMEPLATE_RANGE_CAP))
            end
            if mode=="ability"then
                wanted=true
                local name,yards=BlitzBetaCore.Range.Probe()
                if not Current(own,request)then return false end
                if name then
                    local template=core.facade.Locale:GetMenu("ABILITY_RANGE")
                    if not Current(own,request)then return false end
                    text=string.format(template,name,yards)
                else
                    text=core.facade.Locale:Resolve("Not Available")
                    if not Current(own,request)then return false end
                end
            end
            visible=wanted
            note:SetText(text);if not Current(own,request)then return false end
            Scene:Include(scene,note,wanted);if not Current(own,request)then return false end
            note:SetShown(wanted)
            return Current(own,request)
        end)
    end
    Scene:AddMetrics(scene,function(_,MetricsCurrent)
        local own=life
        if not own or not visible then return end
        local request=work
        Guard(own,request,MetricsCurrent,function()
            if not Current(own,request)or not MetricsCurrent()then return end
            Scene:ReadPublic(scene,label)
            if not Current(own,request)or not MetricsCurrent()then return end
            local text=label:GetText()
            if not Current(own,request)or not MetricsCurrent()then return end
            assert(not issecretvalue(text)and type(text)=="string"and text~="",
                "BlitzFramesTwo Beta: public range caption required")
            local prefixText=text:match("^(.*)[%z\1-\127\194-\244][\128-\191]*$")
            assert(prefixText,"BlitzFramesTwo Beta: valid public UTF8 range caption required")
            local areas=label:CalculateScreenAreaFromCharacterSpan(#prefixText+1,#text+1)
            if not Current(own,request)or not MetricsCurrent()then return end
            assert(not issecretvalue(areas)and type(areas)=="table"and#areas==1,
                "BlitzFramesTwo Beta: single public range glyph rectangle required")
            local rect=areas[1]
            assert(not issecretvalue(rect)and type(rect)=="table",
                "BlitzFramesTwo Beta: public range glyph rectangle required")
            local left,width=rect.left,rect.width
            assert(not issecretvalue(left)and type(left)=="number"and left==left and left>-math.huge and left<math.huge
                and not issecretvalue(width)and type(width)=="number"and width==width and width>=0 and width<math.huge,
                "BlitzFramesTwo Beta: public finite range glyph geometry required")
            local _,_,_,labelX=label:GetPoint(1)
            if not Current(own,request)or not MetricsCurrent()then return end
            assert(not issecretvalue(labelX)and type(labelX)=="number"and labelX==labelX
                and labelX>-math.huge and labelX<math.huge,"BlitzFramesTwo Beta: public range-label anchor required")
            note:ClearAllPoints()
            if not Current(own,request)or not MetricsCurrent()then return end
            -- Battleground Targets Forever: the note sits on its own line under
            -- the Range Check label, so long captions never overlap it.
            note:SetJustifyH("LEFT")
            note:SetWidth(300)
            note:SetPoint("TOPLEFT",label,"BOTTOMLEFT",0,-4)
        end)
    end)
    local function Arm(current)

        local own={current=current};life,intent,work=own,own,nil
        Guard(own,false,false,function()
            if not Owns(own)then Retire(own);return end
            watcher:SetScript("OnEvent",function(_,event,name)
                local refresh=Guard(own,false,false,function()
                    if not Owns(own)then return false end
                    assert(not issecretvalue(event)and type(event)=="string",
                        "BlitzFramesTwo Beta: public native range-note event required")
                    if event=="CVAR_UPDATE"then
                        assert(not issecretvalue(name)and type(name)=="string",
                            "BlitzFramesTwo Beta: public native CVar event required")
                        return name:lower()=="nameplatemaxdistance"
                    end
                    assert(event=="SPELLS_CHANGED",
                        "BlitzFramesTwo Beta: unexpected range-note event")
                    return true
                end)
                if refresh then Refresh(own)end
            end)
            if not Owns(own)then return end
            watcher:RegisterEvent("CVAR_UPDATE")
            if prefix=="targets.battleground.enemy"or prefix=="targets.dueling.enemy"then
                if not Owns(own)then return end
                watcher:RegisterEvent("SPELLS_CHANGED")
                if not Owns(own)then return end
            end
        end)
        Refresh(own)
    end
    UI:OnDeactivate(watcher,function()
        local own={};intent=own
        Retire(own)

    end,function(_,current)Arm(current)end)
    core.RegisterUIValueControl(watcher,function()return Refresh(life)end,prefix..".rangeMode")
    if core.IsUIPageActive(watcher)then Arm(function()return core.IsUIPageActive(watcher)end)end
    return note,watcher
end

local function BuildVenuePage(page, venue, title, epic)
    UI:Column(page, 0)
    UI:Condition(page, nil)
    local panes = UI:LocalTabs(page, { "Enemy Bars", "Friendly Bars" })
    page._venuePanes = panes
    local section = "targets." .. venue
    local enemyPrefix = section .. ".enemy"
    local friendlyPrefix = section .. ".friendly"
    for index, pane in ipairs(panes) do
        local enemy = index == 1
        pane._testBarRole=enemy and "enemy" or "friendly"
        local prefix = enemy and enemyPrefix or friendlyPrefix
        local on = { { path = section .. ".enabled", equals = true },
            { path = prefix .. ".enabled", equals = true } }
        local own = { on[1], on[2] }
        if not enemy then
            own[#own + 1] = { path = prefix .. ".useEnemySettings", equals = false }
        end
        EnableBars(pane,prefix,section)
        UI:Condition(pane, on)
        local inherit
        if not enemy then
            inherit=HeaderToggle(pane,1370,-8,"Use Enemy Bar Settings",prefix..".useEnemySettings")
        end
        UI:Condition(pane, own)
        local optionsY = enemy and -8 or SectionAfter(inherit, BAR_SECTION_GAP + 20)
        UI:At(pane, 1370, optionsY, 390)
        local optionsHeader = UI:Header(pane, "Bar Options")
        pane._optionsHeader = optionsHeader
        local lastOption
        UI:At(pane, 1370, optionsY - HEADER_ROW_GAP, 290)
        if enemy then
            lastOption = UI:Choice(pane,"Power Bars","targets",prefix..".powerMode",POWER_MODES,
                {"None","All Enemies"})
        else
            lastOption = UI:Checkbox(pane, "Power Bars", "targets", prefix .. ".powerEnabled")
        end
        if enemy then
            UI:At(pane, 1370, optionsY - HEADER_ROW_GAP - BAR_ROW_GAP, 320)
            local rangeCheck = UI:Choice(pane, "Range Check", "targets", prefix .. ".rangeMode",
                epic and EPIC_RANGE_MODES or RANGE_MODES,
                epic and { "Off", "Nameplate (Low CPU Usage)" }
                    or { "Off", "Nameplate (Low CPU Usage)", "Ability (Higher CPU Usage)" })
            -- Nameplate: in range means the player has a nameplate; the cut
            -- is the client's nameplate distance, from its cvar. On
            -- the Range Check row, centred between the middle of the label's
            -- last letter and the toggle's left edge (measured, any language).
            UI:At(pane,1400,optionsY-HEADER_ROW_GAP-BAR_ROW_GAP-22,300)
            RangeNote(pane,rangeCheck,prefix)
            -- The range note takes its own line under the Range Check row.
            local NOTE = 22
            if not epic then
                UI:At(pane, 1370, optionsY - HEADER_ROW_GAP - 2 * BAR_ROW_GAP - NOTE, 320)
                UI:Choice(pane, "Show Team Targeting", "targets", prefix .. ".teamTargeting", TEAM_TARGET_MODES, TEAM_TARGET_LABELS)
                UI:At(pane, 1370, optionsY - HEADER_ROW_GAP - 3 * BAR_ROW_GAP - NOTE, 320)
                lastOption = UI:Choice(pane, "Role Icons", "targets", prefix .. ".showRoleIcons", ROLE_ICON_MODES, ROLE_ICON_LABELS)
            else
                UI:At(pane, 1370, optionsY - HEADER_ROW_GAP - 2 * BAR_ROW_GAP - NOTE, 320)
                lastOption = UI:Choice(pane, "Role Icons", "targets", prefix .. ".showRoleIcons", ROLE_ICON_MODES, ROLE_ICON_LABELS)
            end

        else
            UI:At(pane, 1370, optionsY - HEADER_ROW_GAP - BAR_ROW_GAP, 320)
            lastOption = UI:Choice(pane, "Role Icons", "targets", prefix .. ".showRoleIcons", ROLE_ICON_MODES, ROLE_ICON_LABELS)
        end
        -- Battleground Targets Forever: Epic's columns follow the layout
        -- switch above the preview, as in ordinary battlegrounds.
        -- Core's media fragment continues this same appearance section.
        -- Battleground Targets Forever: right under Bar Options.
        pane._barAppearanceY = SectionAfter(lastOption, BAR_SECTION_GAP)
        UI:Condition(pane, own)
        UI:At(pane, 1370, pane._barAppearanceY - HEADER_ROW_GAP, 330)
        UI:Choice(pane, "Class Art Type", "targets", prefix .. ".classArtType", CLASS_ART_TYPES, CLASS_ART_LABELS)
        UI:At(pane, 1370, pane._barAppearanceY - HEADER_ROW_GAP - BAR_ROW_GAP, 340)
        UI:Checkbox(pane, "Hide Faction and Player Number", "targets", prefix .. ".hideFactionInfo")
        if enemy then
            -- Battleground Targets Forever: crowd control over the class icon.
            UI:At(pane, 1370, pane._barAppearanceY - HEADER_ROW_GAP - 2 * BAR_ROW_GAP, 340)
            local cc = UI:Checkbox(pane, "CC on Class Icon", "targets", prefix .. ".ccOnIcon")
            UI:Help(cc, "CC on Class Icon",
                "Replaces the class icon with the icon of any crowd control on this enemy. Needs the enemy's nameplate, or the enemy as your target or focus.")
        end
        UI:Condition(pane, own)
        -- Battleground Targets Forever: Name sits right under Enable Bars.
        local nameY = -98
        UI:At(pane, 36, nameY, 390)
        UI:Header(pane, "Name")
        UI:At(pane, 36, nameY - HEADER_ROW_GAP, 280)
        local textPosition = UI:Choice(pane, "Text Position", "targets", prefix .. ".labelAlignment", LABEL_ALIGNMENTS,
            { "Left", "Middle" })
        UI:Condition(pane, on)
        local pingY = SectionAfter(textPosition, BAR_SECTION_GAP)
        pane._pingY = pingY
        local ping=HeaderToggle(pane,36,pingY,enemy and "Enemy Ping Assist"or"Friendly Ping Assist",prefix..".pingEnabled")
        pane._pingHeader=ping
        UI:Condition(pane, { on[1], on[2], { path = prefix .. ".pingEnabled", equals = true } })
        UI:At(pane, 36, pingY - HEADER_ROW_GAP, 180)
        UI:Dropdown(pane, "Ping Left Click", "targets", prefix .. ".pingLeftAction", enemy and ENEMY_PINGS or FRIENDLY_PINGS,
            PingLabels(enemy and ENEMY_PINGS or FRIENDLY_PINGS))
        UI:At(pane, 246, pingY - HEADER_ROW_GAP, 180)
        UI:Dropdown(pane, "Ping Right Click", "targets", prefix .. ".pingRightAction", enemy and ENEMY_PINGS or FRIENDLY_PINGS,
            PingLabels(enemy and ENEMY_PINGS or FRIENDLY_PINGS))
        UI:At(pane, 36, pingY - 144, 390)
        UI:Slider(pane, "Ping Hover Zoom", "targets", prefix .. ".pingZoom", 1, 3, 0.01)
        private.BuildTargetsPreview(pane, venue, enemy and "enemy" or "friendly")
    end
end

local function BuildTargetsPage(page)
    BuildVenuePage(page, "battleground", "Battleground", false)
end

-- Battleground Targets Forever: Dueling, its own copy of the battleground set.
local function BuildDuelingPage(page)
    BuildVenuePage(page, "dueling", "Dueling", false)
end

local function BuildEpicPage(page)
    BuildVenuePage(page, "epicBattleground", "Epic Battleground", true)
end

local function BuildInteractionPage(page)
    UI:Condition(page, nil)
    UI:At(page, 86, -42)
    UI:Header(page, "Targets Keybindings")
    UI:At(page, 86, -112, 300)
    local clearTarget = UI:Choice(page, "Left Click Clears Target", "targets",
        "targets.common.clearTargetOnLeftClick", { false, true }, { "Disabled", "Enabled" })
    local clearTitle = clearTarget._optionRegions[1]
    clearTitle:ClearAllPoints()
    clearTitle:SetPoint("TOPLEFT", page, "TOPLEFT", 86, -112)
    UI:KeybindHeading(clearTarget,clearTitle,true)
    clearTarget:ClearAllPoints()
    clearTarget:SetPoint("TOPLEFT", clearTitle, "BOTTOMLEFT", 0, -32)
    clearTarget:SetHitRectInsets(0, 0, 0, 0)
    UI:At(page, 430, -112, 160)
    local rightClick = UI:Choice(page, "Right Click", "targets", "targets.common.rightClickPing",
        { false, true }, { "Focus", "Ping" })
    local rightTitle = rightClick._optionRegions[1]
    rightTitle:ClearAllPoints()
    rightTitle:SetPoint("TOPLEFT", page, "TOPLEFT", 430, -112)
    UI:KeybindHeading(rightClick,rightTitle,true)
    rightClick:ClearAllPoints()
    rightClick:SetPoint("TOPLEFT", rightTitle, "BOTTOMLEFT", 0, -32)
    rightClick:SetHitRectInsets(0, 0, 0, 0)
    UI:At(page, 146, -194, 250)
    local clearNote = UI:Note(page, "When enabled, failed targeting\n(including stealth)\nleaves no target.")
    local clearValue = clearTarget._optionRegions[2]
    clearNote:ClearAllPoints()
    -- This caption is right-aligned to the toggle; its right edge stays fixed
    -- when the font fitter changes its width.
    clearNote:SetPoint("TOPLEFT", clearValue, "TOPRIGHT",
        60 - clearTarget:GetWidth(), 0)
    clearNote:SetWidth(250)
    clearNote:SetHeight(72)
    clearNote:SetWordWrap(true)
    clearNote:SetJustifyV("TOP")
    clearNote:SetTextColor(0.30, 0.64, 1.00)
    CopyPolicy(clearNote,"menu",core.KEYBIND_NOTE_SIZE,"wrap")
    UI:At(page, 86, -284, 460)
    local wheel = UI:Checkbox(page, "Cycle Frames Using Scrollwheel (Mouseover Only)", "targets",
        "targets.common.cycleMouseoverOnly")
    local wheelTitle = wheel._optionRegions[1]
    wheelTitle:ClearAllPoints()
    wheelTitle:SetPoint("TOPLEFT", page, "TOPLEFT", 86, -284)
    UI:KeybindHeading(wheel,wheelTitle,true)
    wheel:ClearAllPoints()
    wheel:SetPoint("TOPLEFT", wheelTitle, "BOTTOMLEFT", 0, -20)
    wheel:SetHitRectInsets(0, 0, 0, 0)
    UI:At(page, 146, -318, 450)
    local wheelNote = UI:Note(page, "Overrides mousewheel bindings only while hovering a bar.")
    wheelNote:SetWidth(450)
    wheelNote:SetHeight(40)
    wheelNote:SetWordWrap(true)
    wheelNote:SetTextColor(0.30, 0.64, 1.00)
    CopyPolicy(wheelNote,"menu",core.KEYBIND_NOTE_SIZE,"wrap")
    UI:At(page, 146, -364, 450)
    local wheelAssigned = UI:Note(page, "Mousewheel already assigned to cycling globally")
    wheelAssigned:ClearAllPoints()
    wheelAssigned:SetPoint("TOPLEFT", wheelNote, "BOTTOMLEFT", 0, -6)
    wheelAssigned:SetWidth(450)
    wheelAssigned:SetHeight(40)
    wheelAssigned:SetWordWrap(true)
    wheelAssigned:SetTextColor(1.00, 0.82, 0.40)
    CopyPolicy(wheelAssigned,"menu",core.KEYBIND_NOTE_SIZE,"wrap")
    local warningScene=core.MenuScene:Of(wheelAssigned)
    core.MenuScene:Include(warningScene,wheelAssigned,false)
    wheelAssigned:Hide()
    local wheelWork
    local function WarningOwns(request,epoch)
        return wheelWork==request and wheel._optionEpoch==epoch
    end
    local function WarningCurrent(request,epoch)
        if not WarningOwns(request,epoch)then return false end
        local active=core.IsUIPageActive(wheel)
        return active and WarningOwns(request,epoch)
    end
    local function HideWarning(request,epoch)

        local function Attempt(fn)
            if not WarningOwns(request,epoch)then return end
            fn()

        end
        Attempt(function()core.MenuScene:Include(warningScene,wheelAssigned,false)end)
        Attempt(function()wheelAssigned:Hide()end)

    end
    wheel._disabledAlpha = 0.45
    wheel._refreshOptionValue = function(self)
        local request,epoch={},self._optionEpoch;wheelWork=request
        do (function()
            if not WarningCurrent(request,epoch)then return end

            local enabled=core.facade.Settings:Get("targets.common.cycleMouseoverOnly")
            if not WarningCurrent(request,epoch)then return end
            assert(not issecretvalue(enabled)and type(enabled)=="boolean",
                "BlitzFramesTwo Beta: public mouseover-wheel setting required")
            local globalWheel=core.HasGlobalCycleWheelBinding()
            if not WarningCurrent(request,epoch)then return end
            assert(not issecretvalue(globalWheel)and type(globalWheel)=="boolean",
                "BlitzFramesTwo Beta: public global-wheel binding state required")
            self._unavailable=globalWheel
            self:SetChecked(enabled and not globalWheel)
            if not WarningCurrent(request,epoch)then return end
            core.MenuScene:Include(warningScene,wheelAssigned,globalWheel)
            if not WarningCurrent(request,epoch)then return end
            wheelAssigned:SetShown(globalWheel)
        end)() end

    end
    UI:OnDeactivate(wheel,function()
        local request,epoch={},wheel._optionEpoch;wheelWork=request
        HideWarning(request, epoch)

    end)
    UI:EnableWhen(wheel, {})
    UI:TrackNativeBindingControl(wheel)
    local lastCycleBinding
    for index = 1, 2 do
        UI:At(page, 86, -428 - (index - 1) * 140)
        -- Blizzard's Key Bindings hold these keys (Bindings.xml): a key already
        -- doing something else asks before it changes hands.
        local key = UI:NativeBinding(page, index == 1
            and "Cycle Enemies Up (Non Mouseover)" or "Cycle Enemies Down (Non Mouseover)",
            core.nativeCycleActions[index == 1 and "cycleUp" or "cycleDown"],
            index == 1 and "Steps your target up the enemy frames" or "Steps your target down the enemy frames")
        UI:KeybindHeading(key,key._bindingTitle,true)
        lastCycleBinding = key
    end
    UI:At(page, 86, -724)
    local shortcuts = UI:Header(page, "Shortcuts")
    shortcuts:ClearAllPoints()
    shortcuts:SetPoint("TOPLEFT", lastCycleBinding._bindingHint, "BOTTOMLEFT", 0, -42)
    UI:At(page, 86, -772)
    local dispellable = UI:NativeBinding(page, "Toggle Dispellable Auras",
        core.nativeShortcutActions.dispellable, "Turns nameplate dispellable auras on or off, including in combat.")
    dispellable._bindingTitle:ClearAllPoints()
    dispellable._bindingTitle:SetPoint("TOPLEFT", shortcuts, "BOTTOMLEFT", 0, -28)
    UI:KeybindHeading(dispellable,dispellable._bindingTitle,true)
    -- Dedicated middle column leaves the right for native ping bindings. A60.
    UI:At(page, 660, -42)
    local macroTitle = UI:Header(page, "Custom Mouseover Macros")
    macroTitle:ClearAllPoints()
    macroTitle:SetPoint("TOPLEFT", page, "TOPLEFT", 660, -42)
    macroTitle:SetJustifyH("LEFT")
    macroTitle._headerBand:ClearAllPoints()
    macroTitle._headerBand:SetPoint("TOPLEFT", macroTitle, "TOPLEFT", 0, 0)
    UI:At(page, 660, -90, 520)
    local macroSub = UI:Note(page, "Custom Mouseover Macros do not replace your in-game keybinds; they are only active while hovering over an enemy or friendly bar frame.")
    macroSub:ClearAllPoints()
    macroSub:SetPoint("TOPLEFT", page, "TOPLEFT", 660, -90)
    macroSub:SetWidth(520)
    macroSub:SetHeight(36)   -- refitted to its text by the plate (FitWidth)
    macroSub:SetWordWrap(true)
    macroSub:SetJustifyH("LEFT")
    macroSub:SetTextColor(0.30, 0.64, 1.00)
    CopyPolicy(macroSub,"menu",core.KEYBIND_NOTE_SIZE,"wrap")
    local macroPlate = UI:NoteBackdrop(macroSub)
    UI:At(page, 660, -158, 520)
    local examples = UI:Note(page, BlitzBetaCore.Locale:Resolve("Examples (use spell names in your client's language):")
        .. "\n" .. SLASH_PING1 .. " [@target]\n/cast [@target] SpellNameHere\n/focus")
    examples:ClearAllPoints()
    -- Under the explanation's plate, which grows with its text.
    examples:SetPoint("TOPLEFT", macroPlate, "BOTTOMLEFT", 0, -12)
    examples:SetWidth(520)
    examples:SetHeight(70)
    examples:SetJustifyH("LEFT")
    -- Our heading over the game's own /ping command: a face that writes both languages.
    CopyPolicy(examples,"mixed",14,"wrap")
    examples:SetTextColor(1.00, 0.92, 0.72)   -- the header gold
    for index = 1, 4 do
        local path = "targets.common.customMacro" .. tostring(index)
        local y = -230 - (index - 1) * 140
        UI:At(page, 0, y)
        local editor = UI:MacroEditor(page, "targets", path, MACRO_BODY_CAP)
        editor:ClearAllPoints()
        editor:SetPoint("TOPLEFT", page, "TOPLEFT", 660, y)
        UI:At(page, 0, y)
        local binding = UI:Binding(page, "Mouseover Macro " .. tostring(index) .. " Key",
            "macro" .. tostring(index), "Runs this macro on the hovered bar")
        binding._bindingTitle:ClearAllPoints()
        binding._bindingTitle:SetPoint("TOPLEFT", editor, "TOPRIGHT", 24, 0)
        binding._bindingTitle:SetWidth(180)
        binding._bindingTitle:SetWordWrap(true)
        binding._bindingHint:SetWidth(180)
        -- The explanation's plate ends where a macro row does: the editor,
        -- the gap, then its key box.
        if index == 1 then macroPlate:FitWidth(editor:GetWidth() + 24 + binding:GetWidth()) end
    end
    UI:NativePingBindings(page)
end

UI:RegisterConstructor("targets","targets.ui.dueling",BuildDuelingPage)
UI:RegisterConstructor("targets", "targets.ui.bars", BuildTargetsPage)
UI:RegisterConstructor("targets", "targets.ui.epicBattleground", BuildEpicPage)
UI:RegisterConstructor("targets", "targets.ui.keybindings", BuildInteractionPage)