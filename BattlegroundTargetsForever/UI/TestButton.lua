local _, private = ...
local UI, Settings, Locale = private.facade.UI, private.facade.Settings, private.facade.Locale

local VENUES = { dueling=true,battleground = true, epicBattleground = true }
local wanted = false
local venue = "battleground"
local barRole = "enemy"
local applied = nil            -- venue the participants were told; nil while off
local closeReason             -- retained through cleanup/value-control callbacks
local buttons = {}

function private.IsSuiteTestWanted()
    return wanted
end

function private.GetSuiteTestVenue() return venue end
function private.GetSuiteTestBarRole() return barRole end

local function TargetsEligible(testVenue)
    local prefix = "targets." .. testVenue
    return Settings:Get(prefix .. ".enabled") and (Settings:Get(prefix .. ".enemy.enabled")
        or Settings:Get(prefix .. ".friendly.enabled"))
end

local function RefreshButtons(immediate)
    for index = 1, #buttons do
        local entry = buttons[index]
        local label=Locale:Resolve(wanted and "Close Size and Layout" or "Size and Layout")
        if entry.button:GetText()~=label then entry.button:SetText(label) end
        local enabled = entry.venue == nil or TargetsEligible(entry.venue)
        if entry.nameplates then enabled = private.NameplateModuleEnabled(entry.venue or "battleground") end
        if entry.raidframes then enabled = private.RaidFrameModuleEnabled(entry.venue or "battleground") end
        entry.button:SetEnabled(enabled)
        entry.button:SetAlpha(enabled and 1 or 0.10)
        if not enabled and entry.button._resetResizeFeedback then entry.button._resetResizeFeedback() end
    end
    private.RefreshSuiteTestPresentation(immediate)
end

function private.RefreshSuiteTestPresentation(immediate)
    -- Value-control callbacks supply their frame as the first argument.
    -- Only an explicit true is an instruction to skip the fold animation.
    if private.SetUISuiteTestPresentation then
        private.SetUISuiteTestPresentation(wanted,immediate==true,closeReason)
    end
end

local function Notify()
    for _, callback in pairs(private.testParticipants) do callback(applied ~= nil, venue) end
end

local function Close(immediate,reason)
    closeReason = reason
    if private.StopUITestResize then private.StopUITestResize(false) end
    wanted = false
    if applied then
        applied = nil
        Notify()
    end
    RefreshButtons(immediate)
end

function private.CanUseSuiteTest()
    local session = private.environmentSession
    return session ~= nil and not private.quiesceLatched and not private.IsCombatLockedNow()
        and (session.phase == "inactive" or session.venue ~= "none"
            and (session.phase == "entering" or session.phase == "running"))
end

function private.RetireSuiteTest(reason)
    if wanted then Close(true,reason)
    else
        if reason=="combat" then closeReason=reason end
        private.RefreshSuiteTestPresentation(true)
    end
end

function private.RefreshSuiteTestParts()
    RefreshButtons()
    if applied then Notify() end
end

function private.ToggleSuiteTest(requested, requestedRole, reason)
    if wanted then Close(nil,reason) return end
    if not private.CanUseSuiteTest() then return end
    if requested then venue = requested end
    if requestedRole then barRole=requestedRole end
    closeReason = nil
    wanted = true
    local target=venue
    if applied ~= target then
        applied = target
        Notify()
    end
    RefreshButtons()
end

-- Venue selection changes the retained test scene without closing the panel
-- or changing which settings page Disable Test Mode returns to.
function private.SelectSuiteTestVenue(requested)
    if not VENUES[requested] then error("BlitzBetaCore UI: invalid Test Mode venue",2) end
    if not wanted or requested==venue or not private.CanUseSuiteTest() then return false end
    if private.StopUITestResize then private.StopUITestResize(false) end
    venue, applied = requested, requested
    Notify()
    RefreshButtons()
    return true
end

-- Shared move hint above world Test Mode bars and raid frames. The native
-- anchor follows dragging, and the parent's visibility owns its lifetime.
function UI:TestMoveNote(parent, anchor)
    local note = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    note:Hide()
    note:SetAlpha(0)
    note:SetFrameStrata("MEDIUM")
    note:SetSize(330, 28)
    private.StyleUITestBackdrop(note)
    note:SetPoint("BOTTOM", anchor, "TOP", 0, 12)
    note:EnableMouse(false)
    local entry,failure,inputLease
    note._uiInputGate=function()
        local lease=inputLease
        return lease~=nil and lease()
    end
    do (function()
    local function Metric(value)
        assert(not issecretvalue(value)and type(value)=="number"and value==value
            and value>=0 and value<math.huge,"BlitzFramesTwo Beta: public world hint metric required")
        return value
    end
    local text
    -- This world surface has no logical relationship to the settings Home.
    entry=private.NewMenuEntry(note,nil,function(_,Current,Read,Write)
        local valid,width=Read(Current,text,"GetUnboundedStringWidth")
        if not valid then return end
        width=math.max(280,math.min(560,math.ceil(Metric(width))+24))
        local current,old=Read(Current,note,"GetWidth")
        if not current then return end
        old=Metric(old)
        if old~=width and not Write(Current,note,"SetWidth",width)then return end
        Write(Current,text,"SetWidth",width-16)
    end,function(_,Current,Read,Write)
        local valid,height=Read(Current,text,"GetStringHeight")
        if not valid then return end
        height=math.max(12,math.ceil(Metric(height)))+16
        local current,old=Read(Current,note,"GetHeight")
        if not current then return end
        old=Metric(old)
        if old~=height then Write(Current,note,"SetHeight",height)end
    end,{
        failed=function(Current,cause)
            if Current()then failure={cause=cause}end
        end,
        cold=function(Current,_,Write)
            if Current()then inputLease=nil;note._moveNoteReady=false;Write(Current,note,"SetAlpha",0)end
        end,
        ready=function(Current,_,Write)
            if Write(Current,note,"SetAlpha",1)then inputLease=Current;note._moveNoteReady=true end
        end,
        depart=function(Current,_,_,Write)
            if Current()then inputLease=nil;note._moveNoteReady=false;Write(Current,note,"SetAlpha",0)end
        end,
    })
    text=private.NewMenuCopy(note,"",{kind="menu",size=12,flags="",fit="none",public=true},true)
    text:SetPoint("TOPLEFT",note,"TOPLEFT",8,-5)
    text:SetPoint("BOTTOMRIGHT",note,"BOTTOMRIGHT",-8,5)
    -- Retain the complete movement sentence from the existing translations.
    local instruction=Locale:Resolve(
        "Hold |cffd9a838Ctrl|r & Drag To Move.\nOnly |cffd9a838out of combat|r.")
    text:SetText(instruction:match("^[^\n]+"))
    text:SetJustifyH("CENTER") text:SetJustifyV("MIDDLE") text:SetWordWrap(true)
    text:SetTextColor(0.88, 0.86, 0.82, 1)
    text:SetShadowColor(0, 0, 0, 1) text:SetShadowOffset(1, -1)
    note.text = text
    note._menuEntry=entry
    UI:OnDeactivate(note,function()end,function()
        if failure then note.Hide(note);error(failure.cause,0)end
        entry:Show(false,function()end)
    end)
    end)() end

    return note
end

function UI:TestModeButton(page, buttonVenue)
    if self ~= UI or (buttonVenue ~= nil and not VENUES[buttonVenue]) then
        error("BlitzBetaCore UI: invalid Test Mode button", 2)
    end
    local button=UI:Button(page,"Size and Layout",function()
        private.ToggleSuiteTest(buttonVenue,page._testBarRole,"restore")
    end,360)
    local Scene=private.MenuScene
    Scene:SetPolicy(Scene:Of(button),button._label,{kind="menu",size=22,flags="",
        fit="single",public=true,width=function()return button:GetWidth()-16 end})
    if page._uiTargetsSheetPane then
        button:SetSize(300, 46)
        if page._targetsPreviewCanvas then private.BindUITargetsPreviewStyle(page._targetsPreviewCanvas) end
        private.SetMinimalTexture(button._minimalArt, "Test")
        button._label:SetJustifyH("CENTER")
        button._label:ClearAllPoints()
        button._label:SetPoint("CENTER")
        button._uiBakedChrome = true
    end
    local shade=button:CreateTexture(nil,"BACKGROUND",nil,-8)
    private.SetMinimalTexture(shade,"Scrim")
    shade:SetPoint("TOPLEFT",button,"TOPLEFT",-40,32)
    shade:SetPoint("BOTTOMRIGHT",button,"BOTTOMRIGHT",40,-60)
    shade:SetAlpha(.89)
    local note=private.NewMenuCopy(button,"(Test Mode)",{kind="menu",size=16,flags="",
        fit="single",public=true,width=function()return button:GetWidth()-16 end},true)
    note:SetPoint("TOPLEFT",button,"BOTTOMLEFT",8,-4)
    note:SetPoint("TOPRIGHT",button,"BOTTOMRIGHT",-8,-4)
    note:SetHeight(24)
    note:SetJustifyH("CENTER")
    note:SetTextColor(1,1,1,1)
    buttons[#buttons + 1] = { button = button, venue = buttonVenue,
        nameplates = page._uiNameplatesSheet ~= nil, raidframes = page._uiRaidFramesSheet ~= nil }
    private.RegisterUIValueControl(button, RefreshButtons)
    RefreshButtons()
    return button
end