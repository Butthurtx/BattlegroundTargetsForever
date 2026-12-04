local _, private = ...
function private.NewFlagClock(onChange)
local HORDE, ALLIANCE = 0, 1
local FLAGS = { HORDE, ALLIANCE }
local FLAG_NAME = { [HORDE] = "Horde", [ALLIANCE] = "Alliance" }
local OWN_CHANNEL = { [HORDE] = "HORDE", [ALLIANCE] = "ALLIANCE" }
local FLAG_OF_CHANNEL = { HORDE = HORDE, ALLIANCE = ALLIANCE }
local OPPOSITE = { [HORDE] = ALLIANCE, [ALLIANCE] = HORDE }
local WIDGET_ID, RESET_DELAY, ABSENT_HOME = 1640, 0.75, 12.5
local db, session, state, reloadPending = {}, nil, nil, nil
local queue, scheduled = {}, nil
assert(type(issecretvalue)=="function" and type(GetTime)=="function" and type(time)=="function"
    and type(onChange)=="function" and C_Timer and type(C_Timer.After)=="function"
    and C_UIWidgetManager and type(C_UIWidgetManager.GetDoubleStateIconRowVisualizationInfo)=="function"
    and C_PvP and type(C_PvP.GetActiveMatchDuration)=="function"
    and type(C_PvP.GetActiveMatchState)=="function" and Enum and Enum.PvPMatchState,
    "BlitzFramesTwoBeta: native flag-clock inputs are required")
local matchStates=Enum.PvPMatchState
for _,key in ipairs({"Waiting","StartUp","Engaged","PostRound","Complete"}) do
    assert(type(matchStates[key])=="number","BlitzFramesTwoBeta: native match-state enum is required")
end
local function Secret(value) return issecretvalue(value) end
local operation
local function Current(ticket)
    return operation==ticket and state==ticket.owner and session==ticket.session
end
local function Native(ticket,fn,...)
    assert(ticket~=nil,"BlitzFramesTwoBeta: flag read requires an operation owner")
    local value=fn(...)
    return value
end
-- A native callback or sink may synchronously replace this clock or observe
-- newer evidence. Its completed operation supersedes the old continuation.
local function Run(owner,fn,...)
    if owner==nil or state~=owner then return end
    local ticket={owner=owner,session=session}
    operation=ticket
    local value = fn(ticket,...)
    if not Current(ticket)then return end
    if operation==ticket then operation=nil end
    return value
end
local function PublicTime(ticket,fn)
    local value=Native(ticket,fn)
    if not Current(ticket)then return end
    assert(not Secret(value) and type(value)=="number" and value==value and math.abs(value)<math.huge,
        "BlitzFramesTwoBeta: flag clock requires public finite time")
    return value
end
local function Now(ticket) return PublicTime(ticket,GetTime) end
local function Wall(ticket) return PublicTime(ticket,time) end
local function ReadCarried(ticket)
    local info=Native(ticket,C_UIWidgetManager.GetDoubleStateIconRowVisualizationInfo,WIDGET_ID)
    if not Current(ticket)then return end
    if Secret(info) or info==nil then return nil, "widget " .. WIDGET_ID .. " (flag icons) is not there" end
    assert(type(info)=="table","BlitzFramesTwoBeta: invalid native flag icon row")
    if Secret(info.shownState) or info.shownState ~= 1 then return nil, "the flag icon row is hidden or unsupported" end
    local carried = { [HORDE] = false, [ALLIANCE] = false }
    local function Scan(list, flag)
        if Secret(list) or list==nil then return false, "the flag icon list is missing or secret" end
        assert(type(list)=="table","BlitzFramesTwoBeta: invalid native flag icon list")
        for index = 1, #list do
            local icon = list[index]
            if Secret(icon) or icon==nil then return false, "the flag icon entry is missing or secret" end
            assert(type(icon)=="table","BlitzFramesTwoBeta: invalid native flag icon entry")
            local shown = icon.iconState
            if Secret(shown) then return false, "the flag icon states are secret" end
            if shown == 1 then
                carried[flag] = true
            elseif shown ~= 0 then
                return false, "the flag icon state is unsupported"
            end
        end
        return true
    end
    local okLeft, whyLeft = Scan(info.leftIcons, HORDE)
    if not okLeft then return nil, whyLeft end
    local okRight, whyRight = Scan(info.rightIcons, ALLIANCE)
    if not okRight then return nil, whyRight end
    return carried
end

-- Seconds the match clock reads, or nil if unknown.
local function MatchSeconds(ticket)
    local seconds=Native(ticket,C_PvP.GetActiveMatchDuration)
    if not Current(ticket)then return end
    if Secret(seconds) or seconds==nil then return nil end
    assert(type(seconds)=="number" and seconds==seconds and seconds>=0 and seconds<math.huge,
        "BlitzFramesTwoBeta: invalid native match duration")
    return seconds
end

local function MatchState(ticket)
    local value=Native(ticket,C_PvP.GetActiveMatchState)
    if not Current(ticket)then return end
    if Secret(value) or value==nil then return nil end
    assert(type(value)=="number" and value==value and value>=0 and value<math.huge and value%1==0,
        "BlitzFramesTwoBeta: invalid native match state")
    return value
end

-- A zero duration is not preparation evidence (observed on a live late join).
local function MatchStarted(ticket)
    local value, states = MatchState(ticket), matchStates
    if not Current(ticket)then return end
    if value == nil then return nil end
    if value == states.Waiting or value == states.StartUp then return false end
    if value == states.Engaged or value == states.PostRound or value == states.Complete then return true end
    return nil
end

local function NewState(trusted)
    return { carried = { [HORDE] = false, [ALLIANCE] = false }, ground = {}, warned = {},
        home = { [HORDE] = trusted, [ALLIANCE] = trusted }, observed = nil,
        clockStart = nil, trusted = trusted, over = false, fault = nil, lastStacks = nil, note = "",
        absentSince = {}, absenceTokens = {}, sequence = 0 }
end

local function CountOut()
    local count = 0
    for _, flag in ipairs(FLAGS) do
        if state.carried[flag] or state.ground[flag] then count = count + 1 end
    end
    return count
end

local function Draw(ticket) return Native(ticket,onChange) end
local TryRestore

local function CancelReset()
    state.resetAt, state.resetToken = nil, nil
end

local function Unknown(reason)
    state.trusted, state.clockStart, state.lastStacks = false, nil, nil
    CancelReset()
    state.note = "Clock unknown: " .. reason

    state.uncertain = reason
end

local function CommitReset(at)
    if not state.resetAt or at < state.resetAt then return end
    CancelReset()
    if not (state.home[HORDE] and state.home[ALLIANCE]) then return end
    state.clockStart, state.trusted, state.uncertain, state.lastStacks = nil, true, nil, nil
    state.note = "both home: clock reset"

end

local function UpdateClock(ticket,at)
    local out = CountOut()
    if state.home[HORDE] and state.home[ALLIANCE] then
        if not state.resetAt and (state.clockStart or not state.trusted) then
            state.resetAt = at + RESET_DELAY
            local owner, token = state, {}
            state.resetToken = token

            local now=Now(ticket)
            if not Current(ticket)then return end
            Native(ticket,C_Timer.After,math.max(0,state.resetAt-now),function()
                if state~=owner or owner.resetToken~=token or owner.over then return end
                Run(owner,function(ticket)
                    if #queue>0 then return end
                    local now=Now(ticket)
                    if not Current(ticket)then return end
                    CommitReset(now)
                    Draw(ticket)
                end)
            end)
        end
    else
        CancelReset()
        if state.trusted and out == 2 and not state.clockStart then
            state.clockStart = at

        end
    end
end

local Schedule, Push

-- Author-selected recovery rule: 12.5 continuously observed seconds without
-- a carrier imply that this flag's ground-return time has elapsed. This is
-- per flag, not evidence that the other flag is home or that its clock reset.
-- One deadline per absence episode; never a recurring widget poll.
local function WatchAbsence(ticket,carried, at)
    for _, flag in ipairs(FLAGS) do
        if carried[flag] then
            state.absentSince[flag], state.absenceTokens[flag] = nil, nil
        elseif not state.home[flag] or (state.observed and state.observed[flag]) then
            if not state.absentSince[flag] then state.absentSince[flag] = at end
            if not state.absenceTokens[flag] then
                local owner, token = state, {}
                state.absenceTokens[flag] = token
                local due = state.absentSince[flag] + ABSENT_HOME
                local now=Now(ticket)
                if not Current(ticket)then return end
                Native(ticket,C_Timer.After,math.max(0,due-now),function()
                    if state~=owner or owner.over or owner.absenceTokens[flag]~=token
                        or owner.home[flag] then return end
                    Run(owner,Push,"stability")
                end)
                if not Current(ticket)then return end
            end
        end
    end
end

local function ConfirmAbsentHomes(ticket,at)
    local changed = false
    for _, flag in ipairs(FLAGS) do
        local since = state.absentSince[flag]
        if since and at - since >= ABSENT_HOME and not state.carried[flag]
            and not state.home[flag] and not state.fault then
            state.home[flag], state.ground[flag] = true, nil
            state.note = "home after 12.5 seconds absent: " .. FLAG_NAME[flag]
            changed = true
        end
    end
    if changed then UpdateClock(ticket,at) end
end

-- Every event retains its snapshot and timestamp. Never use only the final net state.
-- A pickup claims its own line before another flag may claim it as a capture.
local function Resolve(ticket)
    local now, ops, chats = Now(ticket), {}, {}
    if not Current(ticket)then return end
    for _, item in ipairs(queue) do
        if item.channel and not item.used then
            item.claim, item.returnReserved = nil, nil
            chats[#chats + 1] = item
        end
        for _, op in ipairs(item.ops) do
            if not op.done then
                op.chat, op.mode = nil, nil
                ops[#ops + 1] = op
            end
        end
    end
    local function Claim(op, channel, mode)
        for _, chat in ipairs(chats) do
            if not chat.claim and not chat.returnReserved and chat.channel == channel
                and chat.at == op.at then
                op.chat, op.mode, chat.claim = chat, mode, op
                return true
            end
        end
    end
    -- Preserve channel order. A witnessed return immediately before a re-grab
    -- needs its own line as well as the pickup line; do not consume the former as
    -- pickup evidence and then call the latter an unexplained extra message.
    local function ReserveReturn(op, flag)
        local grounded = state.ground[flag] ~= nil
        for _, earlier in ipairs(ops) do
            if earlier == op then break end
            if earlier.flag == flag then grounded = earlier.mode == "drop" end
        end
        if grounded then
            local before, after
            for _, chat in ipairs(chats) do
                if not chat.claim and chat.channel == OWN_CHANNEL[flag]
                    and chat.at == op.at then
                    if chat.order < op.order and not before then before = chat
                    elseif before and chat.order > before.order then after = chat end
                end
            end
            if before and after then
                for _, sample in ipairs(queue) do
                    if sample.kind == "widget" and #sample.ops == 0
                        and sample.order < op.order and not sample.carried[flag]
                        and sample.at == before.at then
                        before.returnReserved = true
                        break
                    end
                end
            end
        end
    end
    for _, op in ipairs(ops) do
        if op.gain then ReserveReturn(op, op.flag) end
        Claim(op, OWN_CHANNEL[op.flag], op.gain and "pickup" or "drop")
    end
    for _, op in ipairs(ops) do
        if not op.gain and not op.chat then
            ReserveReturn(op, OPPOSITE[op.flag])
            Claim(op, OWN_CHANNEL[OPPOSITE[op.flag]], "capture")
        end
    end
    local function StillWidget(chat)
        for _, item in ipairs(queue) do
            if item.kind == "widget" and #item.ops == 0 and not item.returnUsed
                and item.at == chat.at then
                item.returnUsed = true
                return true
            end
        end
        return false
    end
    for _, item in ipairs(queue) do
        CommitReset(item.at)
        for _, op in ipairs(item.ops) do
            if not op.done then
                local flag, note = op.flag
                state.carried[flag] = op.gain
                state.home[flag], state.ground[flag], state.warned[flag] = false, nil, nil
                if op.gain then
                    note = "pickup " .. FLAG_NAME[flag]
                elseif op.mode == "drop" then
                    state.ground[flag] = op.at
                    note = "drop " .. FLAG_NAME[flag]
                elseif op.mode == "capture" and not state.carried[OPPOSITE[flag]]
                    and not state.ground[OPPOSITE[flag]] and not item.carried[OPPOSITE[flag]] then
                    state.home[HORDE], state.home[ALLIANCE] = true, true
                    note = "capture of the " .. FLAG_NAME[flag] .. " flag"
                else
                    Unknown("unexplained loss of the " .. FLAG_NAME[flag] .. " flag")
                    note = "loss " .. FLAG_NAME[flag] .. " unresolved"
                end
                op.done = true
                if op.chat then op.chat.used = true end
                state.note = note

                UpdateClock(ticket,op.at)

                if not Current(ticket)then return end
            end
        end
        if item.channel and not item.used and not item.claim then
            local flag = FLAG_OF_CHANNEL[item.channel]
            if state.ground[flag] and StillWidget(item) then
                local held = item.at - state.ground[flag]
                state.home[flag], state.ground[flag], state.warned[flag] = true, nil, nil
                state.note = "return " .. FLAG_NAME[flag]

                UpdateClock(ticket,item.at)

                if not Current(ticket)then return end
            else
                -- A line with no paired transition is not evidence of a reset or
                -- of lost flag history. Like unrecognised old-parser text, ignore it.

            end
            item.used = true
        end
    end
    queue = {}
    ConfirmAbsentHomes(ticket,now)
    if not Current(ticket)then return end
    CommitReset(now)
end

function Schedule(ticket)
    if scheduled or #queue == 0 then return end
    local owner, token = state, {}
    scheduled = token
    Native(ticket,C_Timer.After,0,function()
        if state~=owner or scheduled~=token or owner.over then return end
        Run(owner,function(ticket)
            scheduled=nil
            Resolve(ticket)
            if not Current(ticket)then return end
            Draw(ticket)
        end)
    end)
end

function Push(ticket,kind, channel)
    if not state or state.over then return end
    local at = Now(ticket)
    if not Current(ticket)then return end
    if kind == "complete" then
        Resolve(ticket)
        if not Current(ticket)then return end
        queue, scheduled = {}, nil
        CancelReset()
        state.over = true
        state.clockStart, state.lastStacks = nil, nil
        db.resume, reloadPending = nil, nil

        Draw(ticket)
        return
    end
    -- A delayed first widget may still establish preparation, but only before
    -- any running state or flag activity has been observed in this session.
    local preparing
    if state.preparationPending then
        local started = MatchStarted(ticket)
    if not Current(ticket)then return end
        if started == true or kind == "chat" then
            state.preparationPending = false
        else
            preparing = started == false
        end
    end
    local carried, problem = ReadCarried(ticket)
    if not Current(ticket)then return end
    if not carried then
        queue, scheduled = {}, nil
        Unknown("flag observation gap")
        state.observed, state.ground, state.home = nil, {}, {}
        state.absentSince, state.absenceTokens = {}, {}

        state.fault = problem
        Draw(ticket)
        return
    end

    state.fault = nil
    if reloadPending then TryRestore(ticket,carried);if not Current(ticket)then return end end
    if carried[HORDE] or carried[ALLIANCE] then
        state.preparationPending = false
    elseif state.preparationPending and preparing then
        -- Current explicit preparation + readable empty icons are positive
        -- evidence, not recovery of a clock whose in-match history was lost.
        queue, scheduled = {}, nil
        CancelReset()
        state.preparationPending, state.trusted = false, true
        state.home = { [HORDE] = true, [ALLIANCE] = true }
        state.ground, state.warned = {}, {}
        state.clockStart, state.lastStacks, state.uncertain = nil, nil, nil
        state.observed = nil
        state.note = "Fresh baseline: still in preparation"

    end
    WatchAbsence(ticket,carried, at)
    if not Current(ticket)then return end
    if not state.observed then
        state.observed, state.carried = carried, { [HORDE] = carried[HORDE], [ALLIANCE] = carried[ALLIANCE] }
        Draw(ticket)
        return
    end
    state.sequence = state.sequence + 1
    local item = { at = at, order = state.sequence, kind = kind, channel = channel, carried = carried, ops = {} }
    for _, gain in ipairs({ true, false }) do
        for _, flag in ipairs(FLAGS) do
            if carried[flag] ~= state.observed[flag] and carried[flag] == gain then
                item.ops[#item.ops + 1] = { flag = flag, gain = gain, at = at, order = item.order }
                if gain then
                    if state.resetAt then
                        if at < state.resetAt then
                            -- A .74 pickup cancels the .75 reset even if the
                            -- resolver itself is delivered after the deadline.
                            CancelReset()
                        elseif #queue == 0 then
                            CommitReset(at)
                        end
                        -- With older evidence queued, retain the elapsed reset:
                        -- Resolve commits it in arrival order before this pickup.
                    end
                end
            end
        end
    end
    state.observed = carried
    queue[#queue + 1] = item
    Schedule(ticket)
end

local function SaveResume(ticket)
    db.resume=nil
    if not session or not state or state.over then return end
    Resolve(ticket)
    if not Current(ticket)or not state.trusted or state.fault then return end
    local at=Now(ticket)
    if not Current(ticket)then return end
    local wall=Wall(ticket)
    if not Current(ticket)then return end
    local duration=MatchSeconds(ticket)
    if not Current(ticket)then return end
    local started=MatchStarted(ticket)
    if not Current(ticket)then return end
    local saved={version=1,instanceID=session.instanceID,at=at,wall=wall,
        duration=duration,started=started,clockStart=state.clockStart,
        resetAt=state.resetAt,carried={},ground={},home={},absentSince={}}
    for _,flag in ipairs(FLAGS)do
        saved.carried[flag],saved.ground[flag],saved.home[flag]=state.carried[flag],state.ground[flag],state.home[flag]
        saved.absentSince[flag]=state.absentSince[flag]
    end
    db.resume=saved
end

function TryRestore(ticket,carried)
    local saved = reloadPending
    if not saved then return false end
    local reason,now=nil,Now(ticket)
    if not Current(ticket)then return end
    if saved.version~=1 or saved.instanceID~=session.instanceID then
        reason="different map or snapshot version"
    elseif type(saved.at)~="number"or type(saved.wall)~="number"or now<saved.at then
        reason="stale snapshot or different time origin"
    else
        local wall=Wall(ticket)
        if not Current(ticket)then return end
        if wall<saved.wall then reason="stale snapshot or different time origin"
        else
            wall=Wall(ticket)
            if not Current(ticket)then return end
            if wall-saved.wall>45*60 then reason="stale snapshot or different time origin"end
        end
    end
    if not reason then
        local started=MatchStarted(ticket)
        if not Current(ticket)then return end
        if started==false and(saved.started==true or saved.clockStart)then reason="new preparation phase"end
    end
    if not reason then
        local match=MatchState(ticket)
        if not Current(ticket)then return end
        if match==Enum.PvPMatchState.Complete then reason="match complete"end
    end
    if not reason then
        local duration=MatchSeconds(ticket)
        if not Current(ticket)then return end
        if duration and duration>0 and saved.duration and duration<saved.duration then
            reason="match duration moved backwards"
        elseif type(saved.carried)~="table"or type(saved.home)~="table"or type(saved.ground)~="table"or type(saved.absentSince)~="table"then
            reason="incomplete snapshot"
        elseif carried then
            for _,flag in ipairs(FLAGS)do
                if carried[flag]~=saved.carried[flag]then reason="flag widgets changed during reload"end
            end
        end
    end
    if reason then
        reloadPending, db.resume = nil, nil

        return false
    end
    if not carried then return false end -- initial widget readiness: retry only on existing events
    reloadPending, db.resume = nil, nil
    state.trusted, state.preparationPending, state.fault = true, false, nil
    state.carried, state.home, state.ground = saved.carried, saved.home, saved.ground
    state.absentSince = saved.absentSince
    state.observed = carried
    state.clockStart, state.lastStacks, state.uncertain = saved.clockStart, nil, nil
    state.note = "Restored across reload (continuity assumed)"

    if saved.resetAt and state.home[HORDE] and state.home[ALLIANCE] then
        -- Recreate only the remaining part of an interrupted home grace period.
        UpdateClock(ticket,saved.resetAt - RESET_DELAY)
        if not Current(ticket)then return end
    end
    CommitReset(now)
    return true
end

local clock = {}
function clock:Stop()
    operation=nil
    session, state, reloadPending = nil, nil, nil
    queue, scheduled = {}, nil
    db.resume = nil
end
function clock:Start(instanceID, resume)
    self:Stop()
    session = { instanceID = instanceID }
    state=NewState(false)
    return Run(state,function(ticket)
    local carried, problem = ReadCarried(ticket)
    if not Current(ticket)then return end
    local started = MatchStarted(ticket)
    if not Current(ticket)then return end
    local anyCarried = carried ~= nil and (carried[HORDE] or carried[ALLIANCE])
    state.trusted=carried~=nil and not anyCarried and started==false
    state.home={ [HORDE]=state.trusted,[ALLIANCE]=state.trusted }
    state.preparationPending = not state.trusted and not anyCarried and started ~= true
    if carried then
        state.carried = { [HORDE] = carried[HORDE], [ALLIANCE] = carried[ALLIANCE] }
        state.observed = carried
    else
        state.fault = problem
    end
    reloadPending = resume
    TryRestore(ticket,carried)
    if not Current(ticket)then return end
    local match=MatchState(ticket)
    if not Current(ticket)then return end
    if match == matchStates.Complete then
        state.over = true
        return
    end
    if carried then
        local now=Now(ticket)
        if not Current(ticket)then return end
        WatchAbsence(ticket,carried,now)
    end
    end)
end
function clock:Observe(event, info)
    if not state then return end
    return Run(state,function(ticket)
    if event == "UPDATE_UI_WIDGET" then
        if not Secret(info) and type(info) == "table" and not Secret(info.widgetID)
            and info.widgetID == WIDGET_ID then Push(ticket,"widget") end
    elseif event == "CHAT_MSG_BG_SYSTEM_ALLIANCE" then
        Push(ticket,"chat", "ALLIANCE")
    elseif event == "CHAT_MSG_BG_SYSTEM_HORDE" then
        Push(ticket,"chat", "HORDE")
    elseif event == "PVP_MATCH_COMPLETE" then
        Push(ticket,"complete")
    elseif event == "PVP_MATCH_STATE_CHANGED" or event == "PVP_MATCH_ACTIVE" then
        local match=MatchState(ticket)
        if not Current(ticket)then return end
        if match == matchStates.Complete then
            Push(ticket,"complete")
        else
            Push(ticket,"matchState")
        end
    end
    end)
end
-- Public model origin only. Presentation rates/deadlines belong downstream;
-- inspecting this admitted origin never calls a native API or resolves evidence.
function clock:ClockStart()
    if not state or not state.trusted or state.over or state.fault then return nil end
    return state.clockStart
end
function clock:Snapshot()
    return Run(state,function(ticket)
        SaveResume(ticket)
        if not Current(ticket)then return end
        return db.resume
    end)
end
function clock:InstanceID() return session and session.instanceID end
return clock
end