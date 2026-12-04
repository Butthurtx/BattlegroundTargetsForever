local _, private = ...
local UI, Settings = private.facade.UI, private.facade.Settings

local samplePaths

function private.CollectNameplateSampleValues(values,venue)
    if not samplePaths then
        samplePaths = {}
        for path in pairs(private.candidateByID.nameplates.ids.leaves) do samplePaths[#samplePaths + 1] = path end
    end
    for index = 1, #samplePaths do local path = samplePaths[index] values[path] = Settings:Get(path) end
    venue=venue or private.NameplateSettingsVenue()
    for _,leaf in ipairs(private.modules.nameplates.descriptor.settings.sections["nameplates.common"]) do
        values[leaf.path]=private.GetNameplateSetting(leaf.path,venue)
    end

    values["core.shared.media.texture"] = Settings:Get("core.shared.media.texture")
    values["core.shared.media.font"] = Settings:Get("core.shared.media.font")
    private.ResolveNameplateSectionValues(values)
    return values
end

-- One canvas holds the scene at a time: the visible page's.
local records = {}
local wanted
local closeHooked, closing

local intent = {}
local function ApplyEmbedded()
    local turn = intent
    local Showcase = private.PlateShowcase
    if closing then
        closing = nil
        for _, record in ipairs(records) do
            if record.attached then
                record.attached = nil
                Showcase:DetachPreview(record.plate)
                if intent ~= turn then return end
            end
        end
    end
    local desired = wanted
    if desired then
        local visible = desired.page:IsVisible()
        if intent ~= turn or wanted ~= desired then return end
        if not visible then wanted, desired = nil, nil end
    end
    for _, record in ipairs(records) do
        if record ~= desired and record.attached then
            record.attached = nil
            Showcase:DetachPreview(record.plate)
            if intent ~= turn then return end
        end
    end
    if desired and desired.attached and desired.refreshOnShow then
        desired.attached = nil
        Showcase:DetachPreview(desired.plate)
        if intent ~= turn then return end
    end
    if desired and not desired.attached then
        desired.refreshOnShow = nil
        local attached={};desired.attached=attached
        local root = Showcase.AttachPreview(Showcase, desired.plate, desired.venue, function()return intent==turn and wanted==desired and desired.attached==attached end)

        if intent ~= turn or wanted ~= desired then
            -- A departure during construction may have preceded publication
            -- of its overlay. Retire that text now, before deferred teardown.
            if desired.attached==attached then BlitzBetaCore.Plates:SuspendSamplePresentation(desired.plate)end
            return
        end
        if not root then desired.attached = nil return end
        desired.refresh()
    end
end

local function Suspend(record,Current)
    if not Current()then return false end
    local attached=record.attached
    if attached then
        record.refreshOnShow=true
        BlitzBetaCore.Plates:SuspendSamplePresentation(record.plate)
        if not Current()or record.attached~=attached then return false end
    end
    return Current()
end
local function CloseEmbedded()
    local turn={};intent=turn
    closing,wanted=true,nil
    for _,record in ipairs(records)do
        if not Suspend(record,function()return intent==turn end)then return end
    end
    UI:Defer("nameplates.embeddedPreview",ApplyEmbedded)
end

function private.NewNameplateExample(page)
    local canvas = private.NewUICanvas(page, 512, 200, true)
    local plate=private.NewSamplePlate(canvas)
    private.MenuScene:Bind(private.MenuScene:Of(canvas),plate)
    plate:SetPoint("LEFT", canvas, "LEFT", 6, 0)
    if page._uiNameplatesSheet then
        plate:ClearAllPoints() plate:SetPoint("CENTER", canvas, "CENTER", 0, 0)
    end
    -- No name on the preview's plate (author, 2026-09-30: "Showcase" was not needed).
    plate:SetSampleClass(private.PlateShowcase.record.classToken)
    private.RegisterUIPreviewScale(plate)
    canvas._platePreviewRoot = plate
    local function Refresh()
        plate:RefreshArt(Settings:Get("core.shared.media.texture"))
        local root = BlitzBetaCore.Plates:OverlayForSample(plate)
        if root then private.PlateAuraSamples:Refresh(root) end
    end
    private.RegisterUIValueControl(canvas, Refresh)
    if page._uiNameplatesSheet then canvas._nameplateSettingsVenue=page._nameplateVenue private.BindUIModuleControl(canvas, "nameplates") end
    UI:PreparePreviewPage(page)
    local record = { page = page, canvas = canvas, plate = plate, refresh = Refresh,venue=page._nameplateVenue or "battleground" }
    records[#records + 1] = record
    if not closeHooked then UI:OnClose(CloseEmbedded) closeHooked = true end
    local function Show()
        intent = {}
        wanted = record
        UI:Defer("nameplates.embeddedPreview", ApplyEmbedded)
    end
    local function Hide()
        local turn=intent
        if wanted==record then turn={};intent=turn;wanted=nil end
        -- Departing a different cached page does not replace the current
        -- desired preview's intent or invalidate its renderer lease.
        if not Suspend(record,function()return intent==turn end)then return end
        UI:Defer("nameplates.embeddedPreview",ApplyEmbedded)
    end
    UI:OnDeactivate(page,Hide,function(_,current)if current()then Show()end end)
    if private.IsUIPageActive(page)then Show()end
    Refresh()
    return canvas
end

function UI:NameplatePreview(page)
    if self ~= UI then error("BlitzBetaCore UI: foreign Nameplates preview caller", 2) end
    return private.NewNameplateExample(page)
end

-- The Test Mode button's nameplate holder: the showcase on attackable real plates.
local testWanted = false
local testVenue="battleground"
local function ApplyTest()
    -- Retirement may happen before this deferred start gets its turn.
    if testWanted then private.PlateShowcase:Start(testVenue) end
end

UI:RegisterTestParticipant("nameplates", function(active,venue)
    testWanted=active and venue~="dueling"
    if testWanted then
        testVenue=private.NameplateSettingsVenue(venue)
        testWanted=private.NameplateModuleEnabled(testVenue)
    end
    if not testWanted then
        -- Only authored widgets are released here. Cleanup cannot wait for
        -- the menu construction driver, which is suspended during combat.
        private.PlateShowcase:Stop()
        return
    end
    UI:Defer("nameplates.testMode", ApplyTest)
end)