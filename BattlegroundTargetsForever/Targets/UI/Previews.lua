local _,core=...
local private=core.modules.targets
local UI = BlitzBetaCore.UI
local Settings = BlitzBetaCore.Settings

-- The size controls' reach. Preview fitting uses the saved geometry below,
-- so Test Mode edits are reflected when the retained menu returns.
private.BAR_LIMITS = { width = 400, height = 100, epicHeight = 70, spacing = 10 }
-- Embedded specimens have eight units, independently of the live roster.
local PREVIEW_ROWS, HEADING_ROOM = 8, 42

-- Match the provider's centred bar/art footprint, role-owned Ping dock and
-- Epic layout miniature. Friendly geometry/art can inherit Enemy settings.
function private.PreviewFitBox(venue, role)
    role = role or "enemy"
    local prefix = "targets." .. venue .. "."
    local owner = role == "friendly" and Settings:Get(prefix .. "friendly.useEnemySettings") and "enemy" or role
    local geometry = Settings:Get(prefix .. owner .. ".barGeometry")
    local art = private.ResolveTargetArtType(Settings:Get(prefix .. owner .. ".classArtType"),
        Settings:Get("core.shared.artFamily"))
    local height = geometry.height
    local width = geometry.width + (art == "artwork" and height + 4 or 0)
    local pingEnabled=Settings:Get(prefix .. role .. ".pingEnabled")
    local columns=venue=="battleground"and Settings:Get(prefix .. owner .. ".layout")=="columns"and 2 or 1
    local rows=venue=="dueling" and 1 or math.ceil(PREVIEW_ROWS/columns)
    local span=private.TargetsColumnSpan(width,height,art~="icon",pingEnabled,columns,
        private.TargetsObjectiveReach(Settings:Get(prefix .. role .. ".objectiveOffsetX")))
    local half = (width + span + (art == "icon" and height + 4 or 0)) / 2
    local dock,vertical=0,0
    if pingEnabled then
        local zoom=Settings:Get(prefix .. role .. ".pingZoom")
        local borderSize=private.TargetsPingBorderSize(height)
        dock=math.max(height*zoom+10,4+height*.5+borderSize*zoom*.5)
        vertical=(borderSize*zoom-height)*.5
    end
    if venue == "epicBattleground" then
        dock = math.max(dock, 28 + private.ColumnMiniatureWidth(
            private.TargetsEpicColumns(Settings:Get(prefix .. owner .. ".layout"))))
    end
    return (half + dock) * 2, HEADING_ROOM + rows * (height + geometry.spacing) - geometry.spacing + vertical*2
end
local wanted
local embeddedRecords={}
local closeHooked,closing
local intent={}
local testHandle,testVenue,testWanted

local function SuspendEmbedded(record,Current)
    if not Current()then return false end
    local handle=record.handle
    record.canvas._blitzPreviewSuspended=true
    private.SuspendTargetsTextCanvas(record.canvas)
    if not Current()then return false end
    if handle and record.handle==handle then record.refreshOnShow=true end
    return true
end

local function ApplyEmbedded()
    local turn=intent
    local function Current()return intent==turn end
    local function Drop(record)
        record.handle,record.refreshOnShow=nil,nil
        BlitzBetaCore.TestMode:DetachPreview(record.canvas)
        return Current()
    end
    if closing then
        closing=nil
        for _,record in ipairs(embeddedRecords)do
            if record.handle and not Drop(record)then return end
        end
    end
    local desired=wanted
    if desired then
        local active=core.IsUIPageActive(desired.page)
        if not Current()or wanted~=desired then return end
        if not active then wanted,desired=nil,nil end
    end
    for _,record in ipairs(embeddedRecords)do
        if (record~=desired or record.refreshOnShow)and record.handle then
            if not Drop(record)then return end
        end
    end
    if desired and not desired.handle then
        local pending={};desired.handle=pending
        desired.canvas._blitzPreviewSuspended=nil
        local handle = BlitzBetaCore.TestMode.AttachPreview(BlitzBetaCore.TestMode, desired.canvas, desired.venue, desired.canvas._blitzPreviewRole)

        -- Publish only into this still-owned pending slot. Departure can
        -- cancel an unreturned backend handle; a successor owns a new slot.
        if desired.handle==pending then desired.handle=handle end
        if not Current()or wanted~=desired then return end
    end
    if desired and desired.handle then desired.canvas:SetAlpha(1)end
end

local function CloseEmbedded()
    local turn={};intent=turn
    closing,wanted=true,nil
    for _,record in ipairs(embeddedRecords)do
        if not SuspendEmbedded(record,function()return intent==turn end)then return end
    end
    UI:Defer("targets.embeddedPreview",ApplyEmbedded)
end

-- Core owns the suite intent and retires it on instance/combat entry; this
-- part only follows what it was told. No session poll. Reference: Workshop A57.
-- 2.1: test mode is a scripted world behind the map and client seams,
-- drawn by the real effects. Start and Stop are the whole interface.
local function ApplyTest()
    if testHandle and testVenue ~= testWanted then
        BlitzBetaCore.TestMode:Stop()
        testHandle, testVenue = nil, nil
    end
    if testWanted and not testHandle then
        testVenue = testWanted
        testHandle = BlitzBetaCore.TestMode:Start(testVenue)
    end
end

-- Either enabled role can test its venue; idempotent per intent. A57/A60.
UI:RegisterTestParticipant("targets", function(active, venue)
    local eligible = active and Settings:Get("targets." .. venue .. ".enabled")
        and (Settings:Get("targets." .. venue .. ".enemy.enabled")
            or Settings:Get("targets." .. venue .. ".friendly.enabled"))
    local target = eligible and venue or nil
    if target == testWanted then return end
    testWanted = target
    if not target then ApplyTest() return end
    UI:Defer("targets.testMode", ApplyTest)
end)

local function BindCanvas(page, venue, role, canvas, scenario)
    UI:PreparePreviewPage(page)
    canvas._blitzPreviewRole = role
    local record = { page = page, canvas = canvas, venue = venue,
        scenario = scenario or "targets.ui." .. venue .. "." .. role }
    SuspendEmbedded(record,function()return true end)
    canvas:SetAlpha(0)
    embeddedRecords[#embeddedRecords + 1] = record
    if not closeHooked then UI:OnClose(CloseEmbedded) closeHooked = true end
    local function Show()
        local turn={};intent=turn
        local function Current()return intent==turn end
        if not SuspendEmbedded(record,Current)then return end
        canvas:SetAlpha(0)
        if not Current()then return end
        wanted=record
        UI:Defer("targets.embeddedPreview",ApplyEmbedded)
    end
    local function Hide()
        local turn=intent
        if wanted==record then turn={};intent=turn;wanted=nil end
        if not SuspendEmbedded(record,function()return intent==turn end)then return end
        UI:Defer("targets.embeddedPreview",ApplyEmbedded)
    end
    UI:OnDeactivate(page,Hide,function(_,current)if current()then Show()end end)
    if core.IsUIPageActive(page)then Show()end
    return canvas
end

function private.BuildTargetsPreview(page, venue, role)
    UI:Condition(page, nil)
    -- Fixed menu anchor, independently scaled live-size specimen. A53/A60.
    local Scene=core.MenuScene
    local scene=Scene:Of(page)
    local anchor=CreateFrame("Frame",nil,page);Scene:Bind(scene,anchor)
    -- Epic now has the layout switch above its preview too.
    anchor:SetPoint("TOP", page, "TOP", 0, (venue=="battleground"or venue=="epicBattleground")and -210 or -100)
    anchor:SetSize(350, 410)
    local canvas=CreateFrame("Frame",nil,anchor);Scene:Bind(scene,canvas)
    canvas:SetPoint("TOP", anchor, "TOP", 0, 0)
    canvas:SetSize(350, 410)
    page._targetsPreviewCanvas = canvas
    UI:At(page, 730, -640)
    local button = UI:TestModeButton(page, venue)
    button:SetSize(300, 46)
    button:ClearAllPoints()
    button:SetPoint("TOP", page, "TOP", 0, -640)
    -- Core's venue media sets it level with the Bar Texture picker once built.
    page._testModeButton = button
    return BindCanvas(page, venue, role, canvas)
end