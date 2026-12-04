-- BlitzBetaCore bootstrap owns the public facade and startup event boundary.
-- Hidden target objects may be prepared before the core publishes readiness.
local ADDON, private = ...

local facade = {}
BlitzBetaCore = facade
private.facade = facade
private.addonName = ADDON
private.displayName = "Battleground Targets Forever"
private.state = "CORE_BOOTSTRAP"
private.ready = false
private.loadedAddons = {}
private.driverFinalizers = {}

facade.API_MAJOR = 1
facade.API_MINOR = 27
facade.ProbeSeam = {
    api = { major = 1, minor = 9 },
    dataVersions = {},
    drivers = {},
    channels = {},
    registrations = {},
    settings = {},
    live = nil,
    plan = { generation = 0, dirtyGeneration = 0 },
}

function facade:IsReady()
    return private.ready == true
end

function facade:GetState()
    return private.state
end

function private.Say(message)
    print("|cff4DA3FF" .. private.displayName .. "|r " .. message)
end

local bootstrap = CreateFrame("Frame", "BlitzBetaCoreBootstrapEventFrame")
private.bootstrapFrame = bootstrap

bootstrap:RegisterEvent("ADDON_LOADED")
bootstrap:RegisterEvent("PLAYER_LOGIN")
bootstrap:RegisterEvent("PLAYER_ENTERING_WORLD")
bootstrap:RegisterEvent("PLAYER_LOGOUT")
bootstrap:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGOUT" then
        -- A failed/unfinished startup has no committed store to settle. Keep
        -- its loaded raw save intact; never initialize/reset it during logout.
        if private.db ~= nil then private.SettleMediaPreviewsForSave() end
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        private.worldEntered=true
        -- Every world entry still reaches the runtime/Test Mode boundary.
    end
    local name = ...
    if event == "ADDON_LOADED" then
        if type(name) == "string" then private.loadedAddons[name] = true end
        if name == ADDON then
            private.rawDB = BlitzFramesTwoForeverDB
            private.InitializeRuntimeState()
            -- First, before anything draws text: the saved language is in.
            private.SelectLanguage()
            assert(type(private.PrepareTargetsLivePool)=="function"
                and type(private.PrepareRaidFramePool)=="function"
                and type(private.PrepareNameplatePool)=="function",
                "BlitzFramesTwo Beta: early preparation owners are required")
            private.PrepareTargetsLivePool()
            private.PrepareRaidFramePool()
            private.PrepareNameplatePool()
        end
    elseif event == "PLAYER_LOGIN" then
        private.loginSeen = true
    end
    if private.HandleBootstrapEvent then private.HandleBootstrapEvent(event, ...) end
end)

private.state = "CORE_COLLECTING"
