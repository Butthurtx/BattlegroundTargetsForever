-- Account-wide binding choices. The saved table is private; consumers pin a
-- session publication so secure reconciliation sees one complete generation.
local _, private = ...

local Settings = private.facade.Settings
-- Cycle Enemies Up / Down are not here: their keys live in Blizzard's Key
-- Bindings (Bindings.xml) and are read below with the native pings.
local IDS = {
    "peek", "ping",
    "macro1", "macro2", "macro3", "macro4",
}
local known = {}
local pending = {}
local revision = 0
local lastDomainID
local lastSessionEpoch = -1
local nativeDirty = true
local nativeKeys = {}
local nativePrimaryFields, nativeSecondaryFields = {}, {}
private.nativePingActions = {
    "TOGGLEPINGLISTENER", "PINGATTACK", "PINGWARNING", "PINGONMYWAY", "PINGASSIST",
}
for index = 1, #private.nativePingActions do
    nativePrimaryFields[index] = "nativePing" .. index
    nativeSecondaryFields[index] = "nativePingAlt" .. index
end
-- The two cycle keys: our own native actions, published as cycleUp /
-- cycleUpAlt and cycleDown / cycleDownAlt (Key 1 and Key 2).
private.nativeCycleActions = { cycleUp = "BLITZFRAMESTWOBETA_CYCLEUP", cycleDown = "BLITZFRAMESTWOBETA_CYCLEDOWN" }
local CYCLE_FIELDS = { "cycleUp", "cycleDown" }
private.nativeShortcutActions = { dispellable = "BLITZFRAMESTWOBETA_TOGGLEDISPELLABLE" }
local NATIVE_FIELDS = { "cycleUp", "cycleDown", "toggleDispellable" }
local NATIVE_ACTIONS = {
    cycleUp = private.nativeCycleActions.cycleUp,
    cycleDown = private.nativeCycleActions.cycleDown,
    toggleDispellable = private.nativeShortcutActions.dispellable,
}

-- A bound shortcut reserves its disabled container before combat. Native
-- binding keys remain in the client's binding set, never in addon profiles.
function private.DispellableShortcutBound()
    if not private.ready then
        local action = private.nativeShortcutActions.dispellable
        local first, second = GetBindingKey(action, nil, C_KeyBindings.GetBindingContextForAction(action))
        return first ~= nil or second ~= nil
    end
    return nativeKeys.toggleDispellable ~= nil or nativeKeys.toggleDispellableAlt ~= nil
end

-- This changes the real master switch. Pending intent makes repeated key
-- presses before the next settings commit alternate correctly, even in combat.
local dispellableShortcutIntent
function private.facade:ToggleDispellableAuras()
    if self ~= private.facade or not private.ready then return end
    local own={};dispellableShortcutIntent=own
    local test=private.IsSuiteTestWanted()
    if dispellableShortcutIntent~=own then return nil,"superseded"end
    local testVenue=test and private.GetSuiteTestVenue() or nil
    if dispellableShortcutIntent~=own then return nil,"superseded"end
    if testVenue=="dueling" then return nil,"unavailable_venue" end
    local venue=private.NameplateSettingsVenue(testVenue)
    if dispellableShortcutIntent~=own then return nil,"superseded"end
    local path=private.NameplateSettingPath("nameplates.common.dispellable.enabled",venue)
    if dispellableShortcutIntent~=own then return nil,"superseded"end
    local desired=private.GetDesiredSetting(path)
    if dispellableShortcutIntent~=own then return nil,"superseded"end
    assert(not issecretvalue(desired)and type(desired)=="boolean",
        "BlitzFramesTwo Beta: canonical dispellable shortcut state required")
    local enabled=not desired
    local tx,reason=Settings:BeginProfileCommand("nameplates","Dispellable aura shortcut")
    if dispellableShortcutIntent~=own then return nil,"superseded"end
    if tx==nil then return nil,reason end
    tx:Set(path,enabled)
    if dispellableShortcutIntent~=own then return nil,"superseded"end
    -- This canonical unguarded command has a normal void/nil success return.
    -- False is an explicit rejection, never a notification of success.
    local accepted,reason=tx:Commit()
    if dispellableShortcutIntent~=own then return nil,"superseded"end
    assert(not issecretvalue(accepted)and(accepted==nil or accepted==false),
        "BlitzFramesTwo Beta: unguarded shortcut receipt required")
    if accepted==false then return nil,reason end
    private.ShowDispellableToggleNotice(enabled)
    if dispellableShortcutIntent~=own then return nil,"superseded"end
    return enabled
end

-- WoW reports canonical keys, independent of the mouse and client language.
-- Check either direction's two native slots, including modifier prefixes.
local function MouseWheelKey(key)
    local input = type(key) == "string" and key:match("[^-]+$")
    return input == "MOUSEWHEELUP" or input == "MOUSEWHEELDOWN"
end

function private.HasGlobalCycleWheelBinding(bindings)
    bindings = bindings or private.publishedChannels["core.bindings"]
    if not bindings then return false end
    for _, field in ipairs(CYCLE_FIELDS) do
        if MouseWheelKey(bindings[field]) or MouseWheelKey(bindings[field .. "Alt"]) then return true end
    end
    return false
end

function private.InvalidateNativePingBindings()
    nativeDirty = true
    private.WakeDriver("core.bindings")
end

for index = 1, #IDS do known[IDS[index]] = true end

local function ValidKey(key)
    return key == false or key == nil
        or (type(key) == "string" and key ~= "" and #key <= 64
            and not key:find("[%c]"))
end

function Settings:GetAccountKey(id)
    if self ~= Settings or not known[id] or not private.db then
        error("BlitzBetaCore settings: invalid binding read", 2)
    end
    local value = private.db.account.bindings[id]
    return value ~= false and value or nil
end

function Settings:SetAccountKey(id, key)
    if self ~= Settings or not known[id] or not ValidKey(key) then
        error("BlitzBetaCore settings: invalid binding write", 2)
    end
    pending[id] = key or false
    private.WakeDriver("core.bindings")
end

-- @hot
local function BindingsRun(ctx)
    local session = ctx:Read("core.session")
    if not session then return end
    local changed = revision == 0 or lastDomainID ~= session.domainID
        or lastSessionEpoch ~= session.sessionEpoch
    -- Native keys are event-invalidated, not copied into addon SavedVariables.
    if nativeDirty then
        nativeDirty = false
        for index, action in ipairs(private.nativePingActions) do
            local context = C_KeyBindings.GetBindingContextForAction(action)
            local first, second = GetBindingKey(action, nil, context)
            local a, b = nativePrimaryFields[index], nativeSecondaryFields[index]
            if nativeKeys[a] ~= first or nativeKeys[b] ~= second then changed = true end
            nativeKeys[a], nativeKeys[b] = first, second
        end
        for _, field in ipairs(NATIVE_FIELDS) do
            local action = NATIVE_ACTIONS[field]
            local first, second = GetBindingKey(action, nil, C_KeyBindings.GetBindingContextForAction(action))
            local alternate = field .. "Alt"
            if nativeKeys[field] ~= first or nativeKeys[alternate] ~= second then changed = true end
            nativeKeys[field], nativeKeys[alternate] = first, second
        end
    end
    for id, value in pairs(pending) do
        if private.db.account.bindings[id] ~= value then
            private.db.account.bindings[id] = value
            changed = true
        end
        pending[id] = nil
    end
    if not changed then return end
    revision = revision + 1
    lastDomainID = session.domainID
    lastSessionEpoch = session.sessionEpoch
    local draft = ctx:Draft("core.bindings")
    for index = 1, #IDS do
        local id = IDS[index]
        local value = private.db.account.bindings[id]
        draft[id] = value ~= false and value or nil
    end
    for index = 1, #private.nativePingActions do
        local a, b = nativePrimaryFields[index], nativeSecondaryFields[index]
        draft[a], draft[b] = nativeKeys[a], nativeKeys[b]
    end
    for _, field in ipairs(NATIVE_FIELDS) do
        draft[field], draft[field .. "Alt"] = nativeKeys[field], nativeKeys[field .. "Alt"]
    end
    draft.domainID = session.domainID
    draft.sessionEpoch = session.sessionEpoch
    draft.revision = revision
    ctx:StagePublish("core.bindings", draft)
end

local descriptor = {
    id = "core.bindings", owner = "core", writer = "core.bindings",
    domain = "perSession", capacity = 0, keyType = "none", fields = {},
    meta = {
        { name = "domainID", type = "DomainID", required = true },
        { name = "sessionEpoch", type = "integer", required = true },
        { name = "revision", type = "integer", required = true },
        { name = "cycleUp", type = "string", required = false },
        { name = "cycleUpAlt", type = "string", required = false },
        { name = "cycleDown", type = "string", required = false },
        { name = "cycleDownAlt", type = "string", required = false },
        { name = "toggleDispellable", type = "string", required = false },
        { name = "toggleDispellableAlt", type = "string", required = false },
        { name = "peek", type = "string", required = false },
        { name = "ping", type = "string", required = false },
        { name = "macro1", type = "string", required = false },
        { name = "macro2", type = "string", required = false },
        { name = "macro3", type = "string", required = false },
        { name = "macro4", type = "string", required = false },
    },
}
for index = 1, #private.nativePingActions do
    descriptor.meta[#descriptor.meta + 1] = { name = "nativePing" .. index, type = "string", required = false }
    descriptor.meta[#descriptor.meta + 1] = { name = "nativePingAlt" .. index, type = "string", required = false }
end
private.RegisterCoreChannel(descriptor)

private.RegisterCoreDriver({
    id = "core.bindings", kind = "infrastructure",
    reads = { "core.session" }, writes = { "core.bindings" },
    invalidateOn = {},
    debtKeys = {}, run = BindingsRun,
})

-- Core infrastructure owners are not ordinary demand-plan dependants. Wake
-- the declared GUI reader after publication so a capture label does not rely
-- on whether its deferred callback happened before this frame's commit.
private.channelCommitHooks["core.bindings"] = function()
    private.InvalidateNativeBindingLabels()
    private.WakeDriver("core.gui.construct")
    if private.OnNativeBindingsChanged then private.OnNativeBindingsChanged() end
end

local priorReady = private.OnCoreReady
function private.OnCoreReady()
    if priorReady then priorReady() end
    -- The Key Bindings section's names: ours in the menus' language, the
    -- section by the addon's name.
    local Locale = private.facade.Locale
    BINDING_HEADER_BLITZFRAMESTWOBETA = "Battleground Targets Forever"
    BINDING_NAME_BLITZFRAMESTWOBETA_CYCLEUP = Locale:Resolve("Cycle Enemies Up (Non Mouseover)")
    BINDING_NAME_BLITZFRAMESTWOBETA_CYCLEDOWN = Locale:Resolve("Cycle Enemies Down (Non Mouseover)")
    BINDING_NAME_BLITZFRAMESTWOBETA_TOGGLEDISPELLABLE = Locale:Resolve("Toggle Dispellable Auras")
    private.WakeDriver("core.bindings")
end

