-- Battleground Targets Forever: on-screen duel banner.
-- "Duel starts in 3, 2, 1" and "Winner: <name>", large, centred near the top.
-- Read from the game's own system chat lines (the client's language), only
-- for the player's own duel with another player.
local _, core = ...
local Locale, Settings = core.facade.Locale, core.facade.Settings

local Banner = {}
core.DuelBanner = Banner

-- Temporary trace, saved in BattlegroundTargetsForeverDebug (read after /reload).
local function Trace(...)
    local ok, line = pcall(string.format, ...)
    if not ok then line = tostring((...)) end
    BattlegroundTargetsForeverDebug = type(BattlegroundTargetsForeverDebug) == "table"
        and BattlegroundTargetsForeverDebug or {}
    local log = BattlegroundTargetsForeverDebug
    log[#log + 1] = date("%H:%M:%S") .. " " .. line
    while #log > 300 do table.remove(log, 1) end
end
core.DuelTrace = Trace

-- A Blizzard format string ("%1$s has defeated %2$s in a duel") as a Lua
-- pattern with captures, and which capture is the winner.
local function Pattern(format)
    if type(format) ~= "string" or format == "" then return nil end
    local order, index = {}, 0
    local function Capture(position, kind)
        index = index + 1
        order[index] = tonumber(position) or index
        return kind == "d" and "\1" or "\2"
    end
    local pattern = format:gsub("%%(%d)%$([sd])", Capture)
    pattern = pattern:gsub("%%([sd])", function(kind) return Capture(nil, kind) end)
    pattern = pattern:gsub("([%(%)%.%[%]%*%+%-%?%^%$%%])", "%%%1")
    pattern = pattern:gsub("\1", "(%%d+)"):gsub("\2", "(.+)")
    return "^" .. pattern .. "$", order
end

local countdown, countdownOrder = Pattern(_G.DUEL_COUNTDOWN)
local knockout, knockoutOrder = Pattern(_G.DUEL_WINNER_KNOCKOUT)
local retreat, retreatOrder = Pattern(_G.DUEL_WINNER_RETREAT)

local function Captures(message, pattern, order)
    if not pattern then return nil end
    local found = { message:match(pattern) }
    if #found == 0 then return nil end
    local byPosition = {}
    for index, value in ipairs(found) do byPosition[order[index] or index] = value end
    return byPosition
end

local function Short(name)
    return type(name) == "string" and (name:match("^([^%-]+)") or name) or ""
end

-------------------------------------------------------------------------------
-- Class colours: the player, or the opponent seen on a unit (target, focus,
-- mouseover, nameplates) during the duel.
-------------------------------------------------------------------------------
local opponentName, opponentClass

local function Public(value)
    return value ~= nil and not issecretvalue(value) and value or nil
end

-- Forever names are "Given Surname" (UnitName returns the surname second):
-- compare whole names, or given names when one side has no surname.
local function Given(name)
    return type(name) == "string" and name:match("^[^%s%-]+") or name
end
local function Same(a, b)
    if type(a) ~= "string" or type(b) ~= "string" then return false end
    if a == b then return true end
    if a:find("[%s%-]") and b:find("[%s%-]") then return false end
    return Given(a) == Given(b)
end

local function UnitInfo(unit)
    if not UnitExists(unit) or not UnitIsPlayer(unit) then return nil end
    local name = Public(core.NativeNames:PublicUnit(unit))
    local _, class = UnitClass(unit)
    class = Public(class)
    if type(name) ~= "string" or type(class) ~= "string" then return nil end
    return name, class
end

local function EachUnit(callback)
    for _, unit in ipairs({ "target", "focus", "mouseover", "softenemy" }) do
        local ok, stop = pcall(callback, unit)
        if ok and stop then return end
    end
    if C_NamePlate and C_NamePlate.GetNamePlates then
        local ok, plates = pcall(C_NamePlate.GetNamePlates)
        if ok and type(plates) == "table" then
            for _, plate in ipairs(plates) do
                local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
                if type(unit) == "string" then
                    local done, stop = pcall(callback, unit)
                    if done and stop then return end
                end
            end
        end
    end
end

-- At the countdown: the player who challenged us (DUEL_REQUESTED), seen on
-- any unit, or else the player's target (whom we challenged).
local challenger
-- BTF: UnitIsUnit can be secret on Forever; only a readable false counts.
local function NotPlayer(unit)
    local ok, same = pcall(UnitIsUnit, unit, "player")
    return ok and not issecretvalue(same) and same == false
end
local function RememberOpponent()
    local found, foundClass
    if challenger then
        local wanted = challenger
        EachUnit(function(unit)
            local name, class = UnitInfo(unit)
            if name and Same(name, wanted) and NotPlayer(unit) then
                found, foundClass = name, class
                return true
            end
        end)
    end
    if not found then
        local name, class = UnitInfo("target")
        if name and NotPlayer("target") then found, foundClass = name, class end
    end
    if found then opponentName, opponentClass = found, foundClass end
    return found
end

-------------------------------------------------------------------------------
-- The live duel: a session of its own (Runtime/Environment.lua) with the
-- opponent as the one enemy on the Map, and the player's duel raid frame.
-------------------------------------------------------------------------------
local duelRecord
local function Report(ok, err)
    if not ok then geterrorhandler()(err) end
    return ok
end
local function RefreshRaidFrames()
    local raid = core.modules and core.modules.raidframes
    if raid and raid.Runtime then Report(pcall(raid.Runtime.Refresh, raid.Runtime)) end
end
local function StartDuel()
    if core.duelActive then return end
    core.duelActive = true
    local name = RememberOpponent()
    Trace("duel start: opponent=%s class=%s challenger=%s combat=%s", tostring(name), tostring(opponentClass),
        tostring(challenger), tostring(InCombatLockdown()))
    local Map = core.Map
    if name and Map and core.NativeNames:IsPublicName(name) then
        local ok, record = pcall(Map.AddEntity, Map, name, "enemy", opponentClass)
        if Report(ok, record) and record then
            duelRecord = record
            if Map.active then Report(pcall(Map.Sweep, Map)) end
        end
    end
    core.WakeDriver("core.environment")
    RefreshRaidFrames()
    C_Timer.After(5, function()
        if core.duelActive and core.DuelDebugSnapshot then core.DuelDebugSnapshot("duel") end
    end)
end
local function EndDuel()
    challenger = nil
    if not core.duelActive then return end
    Trace("duel end")
    core.duelActive = false
    core.WakeDriver("core.environment")
    RefreshRaidFrames()
    -- The stock group frames come back even if the raid runtime stays parked.
    local raid = core.modules and core.modules.raidframes
    if raid and raid.NativeFrames then pcall(raid.NativeFrames.SetDuelFade, raid.NativeFrames, false) end
end
local previousSession = core.OnEnvironmentSessionCommitted
core.OnEnvironmentSessionCommitted = function(value, ...)
    Trace("session %s/%s", tostring(value and value.venue), tostring(value and value.phase))
    if previousSession then previousSession(value, ...) end
    -- The duel's session has gone: retire its opponent.
    if duelRecord and not core.duelActive and value and value.venue ~= "dueling" then
        local record = duelRecord
        duelRecord = nil
        if core.Map then pcall(core.Map.RemoveEntity, core.Map, record) end
    end
end

-- The player's own name and class never change: read them once, out of
-- combat, so the winner line can be coloured even if reads turn secret.
local ownName, ownClass
local function CacheOwn()
    if ownName and ownClass then return end
    local name, class = UnitInfo("player")
    if name then ownName, ownClass = name, class end
end

local function ClassOf(name)
    CacheOwn()
    local own, ownClass = ownName, ownClass
    if own and Same(name, own) then return ownClass end
    local found
    EachUnit(function(unit)
        local unitName, class = UnitInfo(unit)
        if unitName and Same(unitName, name) then found = class return true end
    end)
    if found then return found end
    if opponentName and Same(opponentName, name) then return opponentClass end
end

local function Coloured(name, class)
    local colour = class and ((C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class))
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]))
    if colour and colour.WrapTextInColorCode then return colour:WrapTextInColorCode(name) end
    if colour and colour.colorStr then return "|c" .. colour.colorStr .. name .. "|r" end
    return name
end

local function WinnerText(name)
    local short = Short(name)
    return string.format(Locale:Resolve("Winner: %s"), Coloured(short, ClassOf(short)))
end

-------------------------------------------------------------------------------
-- Display
-------------------------------------------------------------------------------
local frame = CreateFrame("Frame", "BattlegroundTargetsForeverDuelBanner", UIParent)
frame:SetSize(800, 160)
frame:SetPoint("TOP", UIParent, "TOP", 0, -150)
frame:SetFrameStrata("HIGH")
frame:EnableMouse(false)
frame:Hide()

local caption = frame:CreateFontString(nil, "OVERLAY")
caption:SetFont(STANDARD_TEXT_FONT, 26, "OUTLINE")
caption:SetPoint("TOP", frame, "TOP", 0, 0)
caption:SetTextColor(1, .86, .52, 1)
caption:SetShadowColor(0, 0, 0, 1)
caption:SetShadowOffset(2, -2)

local number = frame:CreateFontString(nil, "OVERLAY")
number:SetFont(STANDARD_TEXT_FONT, 72, "THICKOUTLINE")
number:SetPoint("TOP", caption, "BOTTOM", 0, -6)
number:SetTextColor(1, .96, .86, 1)
number:SetShadowColor(0, 0, 0, 1)
number:SetShadowOffset(3, -3)

local shownAt, holdFor, fadeFor, popFor = 0, 0, .35, .25
frame:SetScript("OnUpdate", function(self)
    local elapsed = GetTime() - shownAt
    -- The number pops in, then everything fades out at the end.
    local pop = math.min(1, elapsed / popFor)
    number:SetScale(1.6 - .6 * pop)
    local alpha = 1
    if elapsed > holdFor then alpha = 1 - (elapsed - holdFor) / fadeFor end
    if alpha <= 0 then self:Hide() return end
    self:SetAlpha(alpha)
end)

-- Size and position from the Dueling settings (Size and Layout).
local TOP_Y = -150
local function Read(path, default)
    local ok, value = pcall(Settings.Get, Settings, path)
    if ok and not issecretvalue(value) and type(value) == "number" then return value end
    return default
end
local function ApplyPlacement()
    local scale = math.max(.5, math.min(2.5, Read("targets.dueling.bannerScale", 1)))
    local x, y = Read("targets.dueling.bannerOffsetX", 0), Read("targets.dueling.bannerOffsetY", 0)
    frame:SetScale(scale)
    frame:ClearAllPoints()
    frame:SetPoint("TOP", UIParent, "TOP", x / scale, (TOP_Y + y) / scale)
end
Banner.ApplyPlacement = ApplyPlacement

local captionFace
local function Show(captionText, numberText, hold)
    ApplyPlacement()
    -- The menus' language face (Tenor Sans writes Ukrainian on any client).
    if not captionFace then
        local ok, code = pcall(Locale.Code, Locale)
        captionFace = ok and core.LanguageFace and core.LanguageFace(code) or STANDARD_TEXT_FONT
        caption:SetFont(captionFace, 30, "OUTLINE")
    end
    caption:SetText(captionText or "")
    number:SetText(numberText or "")
    number:SetShown(numberText ~= nil and numberText ~= "")
    shownAt, holdFor = GetTime(), hold
    frame:SetAlpha(1)
    frame:Show()
end

-------------------------------------------------------------------------------
-- The player's own duel
-------------------------------------------------------------------------------
local ownDuelUntil = 0
local function OwnDuel()
    return GetTime() <= ownDuelUntil
end

-------------------------------------------------------------------------------
-- Size and Layout preview: a looping simulated duel (3, 2, 1, winner).
-------------------------------------------------------------------------------
local previewTicker, previewStep
local PREVIEW_CYCLE = 7
local function PreviewTick()
    previewStep = (previewStep + 1) % PREVIEW_CYCLE
    if previewStep <= 2 then
        Show(Locale:Resolve("Duel starts in"), tostring(3 - previewStep), .75)
    elseif previewStep == 3 then
        Show(WinnerText(UnitName("player")), nil, 2.4)
    end
end
local function StartPreview()
    if previewTicker then return end
    previewStep = -1
    PreviewTick()
    previewTicker = C_Timer.NewTicker(1, PreviewTick)
end
local function StopPreview()
    if not previewTicker then return end
    previewTicker:Cancel()
    previewTicker = nil
    frame:Hide()
end
-- Ride along the Targets test participant (each participant needs a host
-- feature; the banner belongs to Targets' Dueling set).
local participants = core.testParticipants
local targetsParticipant = participants and participants.targets
if participants and targetsParticipant then
    participants.targets = function(active, venue, ...)
        if active and venue == "dueling" then StartPreview() else StopPreview() end
        return targetsParticipant(active, venue, ...)
    end
end

local previousSettings = core.OnSettingsChanged
function core.OnSettingsChanged(generation, sections)
    if previousSettings then previousSettings(generation, sections) end
    if not sections or sections["targets.dueling"] then ApplyPlacement() end
end

local function OnSystemMessage(message)
    if issecretvalue(message) then Trace("system message: secret") return end
    if type(message) ~= "string" then return end
    if message:find("%d") and (message:lower():find("duel") or message:lower():find("дуел")) then
        Trace("system message: %s", message)
    end
    local count = Captures(message, countdown, countdownOrder)
    if count then
        StopPreview()
        -- Only the duellists see the countdown: it is ours.
        ownDuelUntil = math.huge
        StartDuel()
        Show(Locale:Resolve("Duel starts in"), tostring(count[1]), .75)
        return
    end
    CacheOwn()
    local player = ownName or Public(core.NativeNames:PublicUnit("player"))
    local winner, loser
    local result = Captures(message, knockout, knockoutOrder)
    if result then winner, loser = result[1], result[2]
    else
        result = Captures(message, retreat, retreatOrder)
        if result then winner, loser = result[1], result[2] end
    end
    if not winner then return end
    -- Duels nearby print the same line, even while ours runs: show it only
    -- when the player or the player's opponent is named in it.
    local mine
    if player then
        mine = Same(winner, player) or Same(loser, player)
            or (opponentName ~= nil and (Same(winner, opponentName) or Same(loser, opponentName)))
    else
        mine = OwnDuel()
    end
    if not mine then
        Trace("winner line of another duel ignored: %s / %s", tostring(winner), tostring(loser))
        return
    end
    ownDuelUntil = 0
    Show(WinnerText(winner), nil, 3)
end

-------------------------------------------------------------------------------
-- /btf debug: what the duel and the bars can see right now.
-------------------------------------------------------------------------------
local function Text(value)
    if issecretvalue(value) then return "<secret>" end
    return tostring(value)
end
-- Shown in its own window (chat replacements can swallow addon messages).
local debugFrame
local function DebugWindow(lines)
    if not debugFrame then
        local frame = CreateFrame("Frame", "BattlegroundTargetsForeverDebugWindow", UIParent, "BackdropTemplate")
        frame:SetSize(760, 420)
        frame:SetPoint("CENTER")
        frame:SetFrameStrata("FULLSCREEN_DIALOG")
        frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        frame:SetBackdropColor(0, 0, 0, .9)
        frame:SetBackdropBorderColor(.85, .66, .22, 1)
        frame:EnableMouse(true)
        frame:SetMovable(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", frame.StartMoving)
        frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
        local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
        local text = frame:CreateFontString(nil, "OVERLAY")
        text:SetFont(STANDARD_TEXT_FONT, 13, "")
        text:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -12)
        text:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -30, 12)
        text:SetJustifyH("LEFT")
        text:SetJustifyV("TOP")
        text:SetTextColor(1, 1, 1, 1)
        frame.text = text
        debugFrame = frame
    end
    debugFrame.text:SetText(table.concat(lines, "\n"))
    debugFrame:Show()
end

function core.PrintDuelDebug(reason)
    local lines = { "Battleground Targets Forever: debug (" .. date("%H:%M:%S") .. ", " .. tostring(reason or "manual") .. ")" }
    local function Say(...) lines[#lines + 1] = string.format(...) end
    local session = core.environmentSession
    Say("session %s/%s, duel=%s, combat=%s", Text(session and session.venue), Text(session and session.phase),
        Text(core.duelActive), Text(InCombatLockdown()))
    Say("opponent %s (%s), challenger %s", Text(opponentName), Text(opponentClass), Text(challenger))
    local Map = core.Map
    if Map then
        local count = 0
        for _, record in pairs(Map.entities) do
            count = count + 1
            if count <= 6 then
                local units = {}
                for unit in pairs(Map.unitsByEntity[record] or {}) do units[#units + 1] = Text(unit) end
                Say("  %s %s [%s]: %s", Text(record.side), Text(record.name), Text(record.classToken),
                    #units > 0 and table.concat(units, ",") or "no unit")
            end
        end
        Say("map active=%s, entities=%d, bars demand=%s", Text(Map.active), count,
            Text(BlitzBetaCore.Bars and BlitzBetaCore.Bars:Demand("bars")))
    end
    local function Unit(unit)
        if not UnitExists(unit) then return end
        local name, realm = UnitName(unit)
        local resolved = Map and Map:Resolve(unit)
        Say("  %s: name=%s realm=%s player=%s hp=%s/%s map=%s", unit, Text(name), Text(realm),
            Text(UnitIsPlayer(unit)), Text(UnitHealth(unit)), Text(UnitHealthMax(unit)),
            Text(resolved and resolved.name))
    end
    Unit("target")
    if C_NamePlate and C_NamePlate.GetNamePlates then
        local listed = 0
        for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
            local unit = plate.namePlateUnitToken
            if listed < 8 and type(unit) == "string" then
                listed = listed + 1
                Unit(unit)
            end
        end
    end
    if core.EnemyAuras and core.EnemyAuras.DebugLines then
        local ok, list = pcall(core.EnemyAuras.DebugLines)
        if ok then
            for _, line in ipairs(list) do lines[#lines + 1] = line end
        else Say("  cc icon: debug failed: %s", tostring(list)) end
    end
    local raid = core.modules and core.modules.raidframes
    local runtime, layout = raid and raid.Runtime, raid and raid.Layout
    local raidOk, raidErr = pcall(function()
    if runtime and layout then
        -- The first shown raid rows: unit and aura containers.
        local listed = 0
        for _, row in ipairs(runtime.rows or {}) do
            if listed < 2 and row.frame and row.frame:IsVisible() then
                listed = listed + 1
                local pool = row.raidAuras
                local parts = {}
                if pool then
                    for key, group in pairs(pool.groups or {}) do
                        local function One(name, c, latch)
                            if not c then return end
                            local drawn = 0
                            for _, child in ipairs({ c:GetChildren() }) do
                                local ok, vis = pcall(child.IsVisible, child)
                                if ok and not issecretvalue(vis) and vis == true then drawn = drawn + 1 end
                            end
                            parts[#parts + 1] = string.format("%s[%s %s %s %d]", name, Text(latch and latch.boundUnit),
                                Text(latch and latch.boundEnabled), Text(c:IsVisible()), drawn)
                        end
                        if group.tiers then
                            for tierKey, tier in pairs(group.tiers) do One(key .. "." .. tierKey, tier.container, tier) end
                        else One(key, group.container, group) end
                    end
                end
                Say("  raid row %s: unit=%s listening=%s auras=%s %s", Text(row.index), Text(row.unit),
                    Text(row.listening), Text(pool ~= nil), table.concat(parts, " "))
                -- What the game itself reports for this unit, per filter.
                local game = {}
                for _, filter in ipairs({ "HELPFUL", "HELPFUL|BIG_DEFENSIVE", "HELPFUL|EXTERNAL_DEFENSIVE",
                    "HELPFUL|IMPORTANT", "HELPFUL|PLAYER|RAID_IN_COMBAT", "HARMFUL" }) do
                    local ok, has = pcall(function()
                        return C_UnitAuras.GetAuraDataByIndex(row.unit, 1, filter) ~= nil
                    end)
                    game[#game + 1] = filter .. "=" .. (ok and tostring(has) or "error")
                end
                Say("    game auras: %s same=%s", table.concat(game, " "), Text(UnitIsUnit(row.unit, "player")))
            end
        end
        local shown = 0
        for _, row in ipairs(runtime.rows or {}) do if row.frame and row.frame:IsVisible() then shown = shown + 1 end end
        Say("raid active=%s mounted=%s venue=%s profile=%s allowed=%s ready=%s root=%s rows=%d",
            Text(runtime.active), Text(runtime.mounted), Text(runtime.settingsVenue), Text(layout.profile),
            Text(layout.instanceAllowed), Text(layout.liveReady), Text(runtime.root and runtime.root:IsVisible()), shown)
    end
    end)
    if not raidOk then Say("raid: debug failed: %s", tostring(raidErr)) end
    if reason then
        for _, line in ipairs(lines) do Trace("%s", line) end
    else
        DebugWindow(lines)
    end
end

-- Temporary diagnostics: one snapshot a few seconds into a duel.
local lastSnapshot = 0
local function Snapshot(reason)
    if GetTime() - lastSnapshot < 60 and reason ~= "duel" then return end
    lastSnapshot = GetTime()
    local ok, err = pcall(core.PrintDuelDebug, reason)
    if not ok then Trace("debug failed: %s", tostring(err)) end
end
core.DuelDebugSnapshot = Snapshot
SLASH_BATTLEGROUNDTARGETSDEBUG1 = "/btfdebug"
SlashCmdList.BATTLEGROUNDTARGETSDEBUG = function()
    local ok, err = pcall(core.PrintDuelDebug)
    if not ok then DebugWindow({ "debug failed:", tostring(err) }) end
end

local events = CreateFrame("Frame")
events:RegisterEvent("CHAT_MSG_SYSTEM")
events:RegisterEvent("DUEL_FINISHED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(events.RegisterEvent, events, "DUEL_REQUESTED")
events:SetScript("OnEvent", function(_, event, message)
    if event == "CHAT_MSG_SYSTEM" then
        local ok, err = pcall(OnSystemMessage, message)
        if not ok then Trace("error: %s", tostring(err)) end
        if not ok and not Banner.reported then
            Banner.reported = true
            geterrorhandler()(err)
        end
    elseif event == "DUEL_FINISHED" then
        -- The winner line can arrive just after; keep the duel ours briefly.
        if ownDuelUntil == math.huge then ownDuelUntil = GetTime() + 5 end
        EndDuel()
    elseif event == "DUEL_REQUESTED" then
        if not issecretvalue(message) and type(message) == "string" then challenger = message end
    elseif event == "PLAYER_ENTERING_WORLD" then
        EndDuel()
        CacheOwn()
    end
end)
