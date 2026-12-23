local _, core = ...
local Map, Bars, Client = BlitzBetaCore.Map, BlitzBetaCore.Bars, BlitzBetaCore.Client
local Range = {}
BlitzBetaCore.Range = Range

-- Candidate player spells are accepted only through native learned-spell/range
-- metadata. Forever spell/rank eligibility still needs native validation.
-- No eligible candidate remains explicitly unavailable, never another mode.
local PROBES = {
    -- WoW Forever spells first, then Retail (Midnight) ones; only spells the
    -- player knows are used (Client.RangeSpell checks the spellbook).
    DEATHKNIGHT = {47541,49576,45524,77575},
    DEMONHUNTER = {185123,204021,183752,185245,204157},
    DRUID = {5176,8921,6795,190984,93402},
    EVOKER = {362969,361469,355913},
    HUNTER = {75,3044,2764,466930,185358,193455},
    MAGE = {116,133,118,44425,30451,44614},
    MONK = {117952,115546,116670,115078},
    PALADIN = {20473,20271,853,62124,275779},
    PRIEST = {585,589,8092,17,2061},
    ROGUE = {2094,1752,2764,185565,36554,185763},
    SHAMAN = {403,8042,370,188196,188389},
    WARLOCK = {686,5782,172,232670},
    WARRIOR = {355,5246,57755,100},
}
function Range.Probe()
    local _, class = Client.UnitClass("player")
    -- an unknown or hidden class has no probe: range by ability stays unavailable
    if issecretvalue(class) or type(class) ~= "string" or not PROBES[class] then return nil end
    for _, spellID in ipairs(PROBES[class]) do
        local name, yards = Client.RangeSpell(spellID)
        if name then return name, yards end
    end
    -- No eligible spell is a real unavailable state, never Nameplate mode.
end

local function IsPlate(unit) return unit:match("^nameplate%d+$") ~= nil end
local function Plated(record)
    local units = Map.unitsByEntity[record]
    if not units then return false end -- retired record
    for unit in pairs(units) do if IsPlate(unit) then return true end end
    return false
end
local active = false
local function RefreshPresence()
    local wanted = BlitzBetaCore:IsReady() and Bars:Demand("range")
    if wanted == active then return end
    active = wanted
    for record in pairs(Bars:Records()) do
        if record.side == "enemy" then
            local out
            if active then out = not Plated(record) end
            Bars:SetIntel(record, "outOfRange", out)
        end
    end
end

local TICK = 0.05
local PROBE_EVENTS = {"SPELLS_CHANGED"}
local ticker = CreateFrame("Frame", "BlitzBetaRangeAbility")
local events = CreateFrame("Frame", "BlitzBetaRangeProbe")
local plates, watching, running, elapsed = {}, false, false, 0
local probe, epoch = nil, 0
local function Wanted()
    local session = core.environmentSession
    return BlitzBetaCore:IsReady() and session and session.venue == "battleground"
        and Bars:Demand("rangeAbility")
end
local Tick
local function Run()
    local wanted = next(plates) ~= nil
    if wanted == running then return end
    running, elapsed = wanted, 0
    ticker:SetScript("OnUpdate", wanted and Tick or nil)
end
local function Clear()
    epoch, probe = epoch + 1, nil
    local own = epoch
    for unit in pairs(plates) do plates[unit] = nil end
    Run()
    for record in pairs(Bars:Records()) do
        Bars:SetAbilityRange(record, nil)
        if epoch ~= own then return nil end
    end
    return own
end
local function Stop()
    watching = false
    for _, event in ipairs(PROBE_EVENTS) do events:UnregisterEvent(event) end
    Clear()
end
-- Native errors propagate directly from the active collector.
local function Guard(fn, ...)

    fn(...)

end
local function Ask(unit, held)
    local record = held.record
    local own, session, name = epoch, core.environmentSession, probe
    local captured = Bars:CaptureAbilityRange(record)
    if epoch ~= own or plates[unit] ~= held or core.environmentSession ~= session then return end
    if not captured then plates[unit] = nil; Run(); return end
    if not watching or not name or not Wanted() or Map.entityByUnit[unit] ~= record then return end
    local value = Client.SpellInRange(name, unit)
    if epoch ~= own or probe ~= name or plates[unit] ~= held
        or core.environmentSession ~= session or not Wanted()
        or Map.entityByUnit[unit] ~= record or Map.unitsByEntity[record] ~= held.units
        or Bars:CaptureAbilityRange(record) ~= captured then return end
    Bars:SetAbilityRange(record, value, captured)
end
local function Poll()
    if not Wanted() then Stop(); return end
    for unit, held in pairs(plates) do Ask(unit, held) end
end
Tick = function(_, delta)
    elapsed = elapsed + delta
    if elapsed < TICK then return end
    elapsed = 0
    Guard(Poll)
end
local function Track(record)
    if not watching or not probe then return end
    local own = epoch
    for unit, held in pairs(plates) do if held.record == record then plates[unit] = nil end end
    if watching and probe and Wanted() and Bars:CaptureAbilityRange(record) then
        local units = Map.unitsByEntity[record]
        if units then
            for unit in pairs(units) do
                if IsPlate(unit) and Map.entityByUnit[unit] == record then
                    local held = {record = record, units = units}
                    plates[unit] = held
                    Ask(unit, held)
                    if epoch ~= own then return end
                end
            end
        end
    end
    if not Plated(record) then Bars:SetAbilityRange(record, nil) end
    Run()
end
local function Collect()
    if not Wanted() then
        if watching or running then Stop() end
        return
    end
    -- Cancel old observations before querying metadata or starting a new spell.
    local own = Clear()
    if not own then return end
    if not Wanted() then Stop(); return end
    if not watching then
        watching = true
        events:RegisterEvent("SPELLS_CHANGED")
    end
    local session = core.environmentSession
    local name = Range.Probe()
    if epoch ~= own or core.environmentSession ~= session or not Wanted() then return end
    probe = name
    if probe then for record in pairs(Bars:Records()) do Track(record) end end
end
events:SetScript("OnEvent", function() Guard(Collect) end)
Bars:OnDemandChange(function() Guard(function() RefreshPresence(); Collect() end) end)
Map:OnBind(function(record, unit)
    if record.side ~= "enemy" or not IsPlate(unit) then return end
    Guard(function()
        if active then Bars:SetIntel(record, "outOfRange", false) end
        Track(record)
    end)
end)
Map:OnUnbind(function(record, unit)
    if record.side ~= "enemy" or not IsPlate(unit) then return end
    Guard(function()
        plates[unit] = nil
        if watching then Bars:SetAbilityRange(record, nil) end
        if active then Bars:SetIntel(record, "outOfRange", not Plated(record)) end
        Track(record)
    end)
end)
Bars:OnAssign(function(record)
    if record.side ~= "enemy" then return end
    Guard(function()
        if active then Bars:SetIntel(record, "outOfRange", not Plated(record)) end
        Track(record)
    end)
end)
Bars:OnRelease(function(record) Guard(Track, record) end)
Map:OnReset(function() Guard(Collect) end)