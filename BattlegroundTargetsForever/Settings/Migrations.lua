-- Battleground Targets Forever: one-time changes to an existing profile,
-- remembered in BattlegroundTargetsForeverState so a later choice stands.
local _, private = ...

local function Run()
    local Settings = private.facade and private.facade.Settings
    if not Settings or not private.db or InCombatLockdown() then return false end
    BattlegroundTargetsForeverState = type(BattlegroundTargetsForeverState) == "table"
        and BattlegroundTargetsForeverState or {}
    local state = BattlegroundTargetsForeverState

    -- 2.5.9: Epic enemy bars fade out of range the way ordinary battleground
    -- bars do. Epic shipped with Range Check Off, so turn it on once, with the
    -- ordinary battleground's fade.
    if not state.epicRangeV1 then
        local epic = "targets.epicBattleground.enemy."
        if Settings:Get(epic .. "rangeMode") == "off" then
            local opacity = Settings:Get("targets.battleground.enemy.rangeOpacity")
            local tx = Settings:Begin("targets", "Epic range check on")
            tx:Set(epic .. "rangeMode", "nameplate")
            if type(opacity) == "number" then tx:Set(epic .. "rangeOpacity", opacity) end
            tx:Commit()
        end
        state.epicRangeV1 = true
    end
    return true
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function(self)
    local tries = 0
    local function Try()
        tries = tries + 1
        local ok, done = pcall(Run)
        if ok and done then self:UnregisterAllEvents() return end
        if tries < 10 then C_Timer.After(2, Try) end
    end
    C_Timer.After(1, Try)
end)
