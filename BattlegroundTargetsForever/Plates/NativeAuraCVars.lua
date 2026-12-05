local _, private = ...
assert(C_CVar and type(C_CVar.GetCVarBitfield)=="function"
    and type(C_CVar.SetCVarBitfield)=="function" and type(issecretvalue)=="function",
    "BlitzFramesTwo Beta: native aura CVar bitfield APIs are required")

local function NewLease(CVAR, JOURNAL, unitKind, frameName)
    local WEIGHTS = {1, 2, 4} -- Buffs, Personal Debuffs, player LoC / NPC Shared CC.
    local held, original, observed = 0, 0, nil
    local writing, closing, leaving, recovered = false, false, false, false
    local worldEntered = false
    local frame = CreateFrame("Frame", frameName)
    local cvarLower = CVAR:lower()

    local function Has(mask, weight) return mask % (weight * 2) >= weight end
    local function Set(mask, weight, on)
        if Has(mask, weight) == on then return mask end
        return mask + (on and weight or -weight)
    end
    local function Read()
        -- The raw CVar string is opaque, not a decimal mask. The stored
        -- journal uses our own three-bit numeric representation only.
        local mask = 0
        for index, weight in ipairs(WEIGHTS) do
            local on = C_CVar.GetCVarBitfield(CVAR, index)
            if issecretvalue(on) or on==nil then return nil end
            assert(type(on)=="boolean","BlitzFramesTwo Beta: invalid native aura CVar bit")
            if on then mask = mask + weight end
        end
        return mask
    end
    local function Save()
        local runtime = private.RuntimeState()
        if held == 0 then
            runtime[JOURNAL] = nil
            return
        end
        local saved = runtime[JOURNAL]
        if not saved or saved.held ~= held or saved.original ~= original then
            runtime[JOURNAL] = {version=1, held=held, original=original}
        end
    end
    local function Retry(on)
        if on and InCombatLockdown() then frame:RegisterEvent("PLAYER_REGEN_ENABLED")
        else frame:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    end

    local function Sync(wanted)
        if writing or held == 0 and wanted == 0 then return end
        local current = Read()
        if not current then Retry(true) return end
        local target = current
        for _, weight in ipairs(WEIGHTS) do
            if Has(held, weight) then
                -- Our synchronous CVar event is guarded; delayed own events match
                -- the read-back value. A different value is an external edit.
                if observed and Has(current, weight) ~= Has(observed, weight) then
                    original = Set(original, weight, Has(current, weight))
                end
            elseif Has(wanted, weight) then
                original = Set(original, weight, Has(current, weight))
                held = Set(held, weight, true)
            end
            if Has(held, weight) then
                target = Set(target, weight, not Has(wanted, weight) and Has(original, weight))
            end
        end
        -- Bounded recovery data lives outside settings/profiles and their exports.
        -- Keep it until release succeeds, including after a refused combat write.
        Save()
        local success = target == current
        -- BTF: a combat write may be refused with an error; wait for combat to end.
        if not success and InCombatLockdown() then Retry(true) return end
        if not success then
            writing = true
            local complete = true
            for index, weight in ipairs(WEIGHTS) do
                local on = Has(target, weight)
                if Has(current, weight) ~= on then
                    local result = C_CVar.SetCVarBitfield(CVAR, index, on)

                    -- Native CVar predicates may return nothing when a write
                    -- is refused. Keep ownership/journal for the next legal event.
                    if issecretvalue(result) or result~=nil and result~=true and result~=false then
                        writing = false
                        error("BlitzFramesTwo Beta: invalid native aura CVar write result",0)
                    end
                    if result ~= true then complete = false break end
                end
            end
            writing = false
            local actual = Read()
            success = complete and actual == target
            observed = actual
        else observed = current end
        if success then
            held = wanted
            for _, weight in ipairs(WEIGHTS) do
                if not Has(held, weight) then original = Set(original, weight, false) end
            end
            Save()
        end
        Retry(not success)
    end

    local function Recover()
        if recovered then return true end
        local saved = private.RuntimeState()[JOURNAL]
        if not saved then
            recovered = true
            return true
        end
        local current = Read()
        if not current then Retry(true) return false end
        held, original, observed = saved.held, saved.original, current
        -- Recover still-cleared bits after abnormal termination. Preserve bits
        -- explicitly enabled since then rather than undoing those preferences.
        for _, weight in ipairs(WEIGHTS) do
            if Has(held, weight) and Has(current, weight) then original = Set(original, weight, true) end
        end
        Sync(0)
        if held ~= 0 then return false end
        recovered = true
        return true
    end

    local function SyncContext()
        if writing or not private.ready then return end
        if not Recover() then return end
        -- With no active aura features, an idle NPC lease needs no context
        -- reads or CVar work. Players and NPCs share the allowed zone kinds.
        if unitKind == "npc" and held == 0
            and not private.NameplateAuraDemand() then return end
        local demand = false
        if not closing and not leaving and (worldEntered or private.worldEntered) then
            local _, kind = GetInstanceInfo()
            local allowed = kind == "pvp" or kind == "arena"
                or kind == "none" and private.OpenWorldNameplateAuraDemand()
            if allowed then demand = private.NativeAuraReplacementDemand(unitKind) end
        end
        Sync(demand and private.GetNativeAuraOverrideMask(unitKind) or 0)
    end

    frame:RegisterEvent("CVAR_UPDATE")
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("PLAYER_LEAVING_WORLD")
    frame:RegisterEvent("PLAYER_LOGOUT")
    frame:SetScript("OnEvent", function(_, event, name)
        if event == "CVAR_UPDATE" then
            if not issecretvalue(name) and type(name) == "string" and name:lower() == cvarLower and not writing then
                SyncContext()
            end
        elseif event == "PLAYER_LOGOUT" then
            closing = true
            if Recover() then Sync(0) end
        elseif event == "PLAYER_LEAVING_WORLD" then
            leaving = true
            SyncContext()
        elseif event == "PLAYER_ENTERING_WORLD" then
            worldEntered = true -- this frame may receive entry before bootstrap does
            leaving = false
            SyncContext()
        else SyncContext() end
    end)
    return SyncContext
end

local playerSync = NewLease("nameplateEnemyPlayerAuraDisplay", "nameplateAuraCVars",
    "player", "BlitzFramesTwoBetaNameplateAuraCVars")
local npcSync = NewLease("nameplateEnemyNpcAuraDisplay", "nameplateNpcAuraCVars",
    "npc", "BlitzFramesTwoBetaNpcNameplateAuraCVars")

function private.SyncNativeAuraCVars()
    playerSync()
    npcSync()
end

local previousReady = private.OnCoreReady
private.OnCoreReady = function()
    if previousReady then previousReady() end
    private.SyncNativeAuraCVars()
end
local previousSession = private.OnEnvironmentSessionCommitted
private.OnEnvironmentSessionCommitted = function(value)
    if previousSession then previousSession(value) end
    private.SyncNativeAuraCVars()
end