local _,core=...
local Names=assert(core.NativeNames,"BlitzFramesTwoForeverBeta: target text requires the full-name owner")
local Plates=BlitzBetaCore.Plates
local Indicator={}
core.PlateTargetIndicator=Indicator
local states={}
local EVENTS={"UNIT_TARGET","UNIT_SPELLCAST_START","UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_FAILED","UNIT_SPELLCAST_INTERRUPTED","UNIT_SPELLCAST_DELAYED",
    "UNIT_SPELLCAST_CHANNEL_START","UNIT_SPELLCAST_CHANNEL_UPDATE","UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_EMPOWER_START","UNIT_SPELLCAST_EMPOWER_UPDATE","UNIT_SPELLCAST_EMPOWER_STOP"}
local START={UNIT_SPELLCAST_START=true,UNIT_SPELLCAST_CHANNEL_START=true,UNIT_SPELLCAST_EMPOWER_START=true}
local STOP={UNIT_SPELLCAST_STOP=true,UNIT_SPELLCAST_FAILED=true,UNIT_SPELLCAST_INTERRUPTED=true,
    UNIT_SPELLCAST_CHANNEL_STOP=true,UNIT_SPELLCAST_EMPOWER_STOP=true}
local function Current(state,operation)
    local root=state.root
    if not state.active or states[root]~=state or root.mountLease~=state.lease
        or core.environmentSession~=state.session or root.unit~=state.unit
        or core.settingsSnapshotGeneration~=state.generation
        or operation and state.operation~=operation then return false end
    local current=Plates:IsCurrent(root,state.lease)
    return current and state.active and states[root]==state and state.operation==operation
        and core.environmentSession==state.session and core.settingsSnapshotGeneration==state.generation
end
local function Stop(root,state)
    state=state or states[root]
    if state and states[root]~=state then return end
    local intent=root.targetIndicatorIntent

    if state then
        state.active=false;states[root]=nil;state.frame.state=nil
        state.frame.UnregisterAllEvents(state.frame)

    end
    if states[root]==nil and root.targetIndicatorIntent==intent then
        core.ClearPlateEnemyTarget(root)

    end

end
local function Query(state)
    local operation={};state.operation=operation
    if not Current(state,operation)then return end
    local unit=state.unit
    local display=UnitShouldDisplaySpellTargetName(unit)
    if not Current(state,operation)then return end
    assert(not issecretvalue(display)and type(display)=="boolean",
        "BlitzFramesTwo Beta: public native cast-target display gate required")
    local style=core.GetNameplateSetting("nameplates.common.teamTargeting.style")
    if not Current(state,operation)then return end
    local text=style=="name"or style=="both"
    local icon=style=="icon"or style=="both"
    local name,class,exists
    if display then
        if text then name=UnitSpellTargetName(unit);if not Current(state,operation)then return end end
        if icon then class=UnitSpellTargetClass(unit);if not Current(state,operation)then return end end
        exists=true
    else
        -- These IDs are explicitly NeverSecret. A known active cast with no
        -- reported recipient has no target display, never a guessed victim.
        local cast=select(10,UnitCastingInfo(unit))
        if not Current(state,operation)then return end
        local channel=select(11,UnitChannelInfo(unit))
        if not Current(state,operation)then return end
        assert(not issecretvalue(cast)and not issecretvalue(channel),
            "BlitzFramesTwo Beta: public native cast bar IDs required")
        if cast~=nil or channel~=nil or state.casting then
            core.ClearPlateEnemyTarget(state.root)
            return
        end
        local target=unit.."target"
        exists=UnitExists(target)
        if not Current(state,operation)then return end
        if text then name=Names:DisplayUnit(target);if not Current(state,operation)then return end end
        if icon then local _,token=UnitClass(target);class=token;if not Current(state,operation)then return end end
    end
    if Current(state,operation)then core.DrawPlateEnemyTarget(state.root,name,class,exists)end
end
local function Guard(state,fn,...)
    fn(...)

end
local function HandleEvent(state,event)
    if START[event]then state.casting=true elseif STOP[event]then state.casting=false end
    Query(state)
end
local function OnEvent(frame,event)
    local state=frame.state
    if state and state.active then Guard(state,HandleEvent,state,event)end
end
function Indicator:Refresh(root)
    local intent={};root.targetIndicatorIntent=intent
    local generation,session=core.settingsSnapshotGeneration,core.environmentSession
    local function Owns()
        return root.targetIndicatorIntent==intent and core.settingsSnapshotGeneration==generation
            and core.environmentSession==session
    end
    local lease=Plates:Attachment(root)
    if not Owns()then return end
    if not lease then Stop(root);return end
    local venue=root.nameplateSettingsVenue or core.NameplateSettingsVenue()
    local mode=core.GetNameplateSetting("nameplates.common.teamTargeting.mode",venue)
    if not Owns()then return end
    if mode~="enemy"or not core.PlateEnemyTargetReady(root)then Stop(root);return end
    if lease.kind=="sample"or root.record.showcase then
        Stop(root)
        if not Owns()or not Plates:IsCurrent(root,lease)or not Owns()then return end
        core.DrawPlateEnemyTarget(root,Names:PublicFull("Miracle","Example"),"PRIEST",true)
        return
    end
    if not core.NameplateEnemyTargetLive()or root.nativeLease.npc==true then Stop(root);return end
    local state=states[root]
    if state and state.active and state.lease==lease and state.unit==root.unit
        and state.session==core.environmentSession and state.generation==core.settingsSnapshotGeneration
        and state.revision==root.plateWidgetRevision then return end
    Stop(root)
    if not Owns()or not Plates:IsCurrent(root,lease)or not Owns()then return end
    local frame=root.targetIndicatorEvents
    if not frame then
        frame=CreateFrame("Frame",nil,root)
        if not Owns()then return end
        root.targetIndicatorEvents=frame
        frame:SetScript("OnEvent",OnEvent)
        if not Owns()then return end
    end
    state={root=root,lease=lease,unit=root.unit,session=core.environmentSession,
        generation=core.settingsSnapshotGeneration,revision=root.plateWidgetRevision,frame=frame,active=true}
    states[root],frame.state=state,state
    Guard(state,function()
        for _,event in ipairs(EVENTS)do
            if states[root]~=state or not state.active then return end
            frame:RegisterUnitEvent(event,state.unit)
        end
        Query(state)
    end)
end
Plates:OnDetach(function(_,root)Stop(root)end)
local function RefreshAll()
    for index=1,40 do
        local root=Plates:OverlayForUnit("nameplate"..index)
        if root then Indicator:Refresh(root)end
    end
end
local beforeSettings=core.OnSettingsChanged
core.OnSettingsChanged=function(generation,sections)

    if beforeSettings then beforeSettings(generation, sections)end

    if core.settingsSnapshotGeneration==generation then RefreshAll()end

end
local beforeSession=core.OnEnvironmentSessionCommitted
core.OnEnvironmentSessionCommitted=function(session)

    if beforeSession then beforeSession(session)end

    if core.environmentSession==session then RefreshAll()end

end