local _,core=...
local module=core.modules.raidframes
local Source=assert(core.NativeLoC,"BlitzFramesTwoBeta: raid lockouts require the native LoC owner")
local Controls={}
module.Controls=Controls
local PRIORITY=2

local function Clear(state,availability)
    state.refreshSerial=state.refreshSerial+1
    state.renderSerial=state.renderSerial+1
    local active=state.active
    state.active=false
    state.availability=availability
    if not active then return end
    -- Retire authority before direct cleanup; a native error stops this release.

    local function Run(fn,...)
        fn(...)

    end
    Run(state.record.button.Hide,state.record.button)
    Run(state.record.cooldown.Clear,state.record.cooldown)
    Run(core.ClearPlateCountdown,state.record.countdownArt)
    Run(module.Auras.ControlLayout,module.Auras,state.row,state)

end

local function Scope(row)
    local session=core.environmentSession
    if not session then return nil end
    local owner=row.auraOwner
    assert(not issecretvalue(owner) and (owner==nil or type(owner)=="string"),
        "BlitzFramesTwoBeta: raid LoC owner must be public binding metadata")
    return session,owner
end

local function BindingMatches(state,row)
    if issecretvalue(row.unit) or state.unit~=row.unit then return false end
    local session,owner=Scope(row)
    return session~=nil and state.domainID==session.domainID
        and state.sessionEpoch==session.sessionEpoch
        and (owner==nil or state.owner==owner)
end

local function OwnsBinding(state,binding)
    if state.binding~=binding or state.unit==nil then return false end
    local matches = BindingMatches(state, state.row)

    if not matches then
        Controls:Detach(state.row)
        return false
    end
    return true
end

local function Current(state,binding,refresh,render)
    if state.refreshSerial~=refresh or (render~=nil and state.renderSerial~=render) then return false end
    return OwnsBinding(state,binding)
end

function Controls:Prepare(row,allocating)
    local pool=row.raidAuras
    if not pool or not pool.groups.debuffs then return end
    local state=pool.control
    if not state then
        local button=CreateFrame("Frame",nil,pool.host,"DisableUntrustedLayoutScriptsTemplate")
        button:EnableMouse(false) button:Hide()
        local record=core.AuraIcons:Create(button,false,nil,false)
        record.control=true record.raidRow=row record.sampleDispelType="None"
        state={row=row,record=record,active=false,availability="detached",
            refreshSerial=0,renderSerial=0}
        pool.control=state
        button:SetScript("OnEvent",function()
            -- Native unit registration routes this row. Never inspect/key the
            -- event's restricted unit or effect-index payload.
            Controls:Refresh(row)
        end)
    end
    if not allocating then
        module.Auras:StyleControl(state.record)
        assert(state.record.countdownArt and state.record.countdownArt.binding,
            "BlitzFramesTwoBeta: raid LoC requires its prepared native countdown")
    end
end

function Controls:Refresh(row)
    local state=row.raidAuras and row.raidAuras.control
    if not state or not state.unit then return end
    if not BindingMatches(state,row) then self:Attach(row,true) return end
    local binding=state.binding
    state.refreshSerial=state.refreshSerial+1
    local refresh=state.refreshSerial
    local known, index, icon, duration = Source.FindPriority(Source, state.unit, PRIORITY)

    if not Current(state,binding,refresh) then return end
    if not known then
        -- Unexposed metadata does not prove absence. A same-owner native
        -- duration may finish itself; no stale owner survives a rebind.
        state.availability="unknown"
        return
    end
    if not index then Clear(state,"absent") return end
    local changed=not state.active
    state.active=true
    state.availability="available"
    state.renderSerial=state.renderSerial+1
    local render=state.renderSerial
    do (function()
        if changed then module.Auras:ControlLayout(row,state) end
        if not Current(state,binding,refresh,render) then return end
        state.record.button:Show()
        if not Current(state,binding,refresh,render) then return end
        state.record.icon:SetTexture(icon)
        if not Current(state,binding,refresh,render) then return end
        state.record.cooldown:SetScript("OnCooldownDone",function()
            -- Only this native duration's completed presentation may clear it.
            -- Clear invalidates the token before explicitly clearing cooldowns.
            if state.renderSerial==render and state.active and OwnsBinding(state,binding) then
                Clear(state,"expired")
            end
        end)
        state.record.cooldown:SetCooldownFromDurationObject(duration)
        if not Current(state,binding,refresh,render) then return end
        core.DrawPlateCountdown(state.record.countdownArt,true,duration,0,0)
    end)() end

end

function Controls:Attach(row,enabled)
    local state=row.raidAuras and row.raidAuras.control
    if not state then return end
    if not enabled then self:Detach(row) return end
    local unit=row.unit
    if issecretvalue(unit) then
        self:Detach(row)
        error("BlitzFramesTwoBeta: raid LoC requires a public bound token",2)
    end
    if unit==nil then self:Detach(row) return end
    assert(type(unit)=="string" and unit~="","BlitzFramesTwoBeta: invalid raid LoC token")
    local session,owner=Scope(row)
    if not session then self:Detach(row) state.availability="pending" return end
    if not BindingMatches(state,row) then
        self:Detach(row)
        state.binding={}
        state.unit,state.owner=unit,owner
        state.domainID,state.sessionEpoch=session.domainID,session.sessionEpoch
        do (function()
            state.record.button:RegisterUnitEvent("LOSS_OF_CONTROL_ADDED",unit)
            state.record.button:RegisterUnitEvent("LOSS_OF_CONTROL_UPDATE",unit)
        end)() end

    end
    self:Refresh(row)
end

function Controls:Detach(row)
    local state=row.raidAuras and row.raidAuras.control
    if not state then return end
    state.binding,state.unit,state.owner=nil,nil,nil
    state.domainID,state.sessionEpoch=nil,nil
    state.record.button.UnregisterAllEvents(state.record.button)
    Clear(state, "detached")

end