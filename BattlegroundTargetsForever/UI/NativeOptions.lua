-- Native Settings is a launcher only; BF2's existing route owns its options.
local _, private = ...
local UI = private.facade.UI
local previousReady = assert(private.OnCoreReady,
    "BlitzFramesTwo: native settings launcher requires the UI readiness owner")

function private.OnCoreReady()
    previousReady()

    local canvas = CreateFrame("Frame")
    canvas:Hide()
    local button = CreateFrame("Button", nil, canvas,"BackdropTemplate")
    button:SetSize(320, 32)
    button:SetPoint("TOPLEFT", canvas, "TOPLEFT", 20, -20)
    -- The native panel follows the client's language and native font.
    local label=button:CreateFontString(nil,"OVERLAY","GameFontNormal")
    label:SetText("Battleground Targets Forever: "..OPTIONS)
    private.StyleUIChromeButton(button,label,"standalone")
    button:SetScript("OnClick", function()
        -- Preserve Blizzard's unapplied-settings confirmation. If it keeps
        -- Settings open, the user must settle those edits before opening BF2.
        SettingsPanel:Close(true)
        if SettingsPanel:IsShown() then return end
        UI:Open()
    end)

    local category = Settings.RegisterCanvasLayoutCategory(canvas, "Battleground Targets Forever")
    Settings.RegisterAddOnCategory(category)
end
