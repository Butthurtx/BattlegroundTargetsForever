local _,core=...
local Map,Bars=BlitzBetaCore.Map,BlitzBetaCore.Bars
local Vitals={}
assert(BlitzBetaCore.Vitals==nil,"BlitzFramesTwo Beta: vitals owner already exists")
BlitzBetaCore.Vitals=Vitals
local native={exists=UnitExists,maximum=UnitHealthMax,health=UnitHealth,
    powerType=UnitPowerType,powerMaximum=UnitPowerMax,power=UnitPower,absorb=UnitGetTotalAbsorbs}
for _,key in ipairs({"exists","maximum","health","powerType","powerMaximum","power","absorb"})do
    assert(type(native[key])=="function","BlitzFramesTwo Beta: native vitals API is required: "..key)
end
assert(type(issecretvalue)=="function"and Enum and Enum.StatusBarInterpolation
    and Enum.StatusBarInterpolation.Immediate~=nil and Enum.StatusBarInterpolation.ExponentialEaseOut~=nil,
    "BlitzFramesTwo Beta: native vitals interpolation and public-value APIs are required")
local SNAP,EASE=Enum.StatusBarInterpolation.Immediate,Enum.StatusBarInterpolation.ExponentialEaseOut
local COLOURS={MANA={.31,.45,.85},RAGE={.78,.25,.25},ENERGY={.90,.86,.36},FOCUS={.85,.55,.28},
    RUNIC_POWER={.35,.65,.85},LUNAR_POWER={.30,.52,.90},MAELSTROM={.20,.60,1},INSANITY={.55,.30,.80},
    FURY={.79,.26,.99},PAIN={1,.61,0},ESSENCE={.20,.80,.80}}
local STARTS_FULL={MANA=true,ENERGY=true,FOCUS=true,ESSENCE=true}
local CLASS_POWER={WARRIOR="RAGE",ROGUE="ENERGY",HUNTER="MANA",MAGE="MANA",PALADIN="MANA",
    WARLOCK="MANA",PRIEST="MANA",SHAMAN="MANA",DRUID="MANA"}
-- Retail (Midnight): hunters use Focus, and the classes Forever does not have
local RETAIL=(select(4,GetBuildInfo())or 0)>=100000
local SPEC_POWER={}
if RETAIL then
    CLASS_POWER.HUNTER="FOCUS"
    CLASS_POWER.DEATHKNIGHT,CLASS_POWER.DEMONHUNTER,CLASS_POWER.EVOKER,CLASS_POWER.MONK="RUNIC_POWER","FURY","MANA","ENERGY"
    SPEC_POWER={[102]="LUNAR_POWER",[103]="ENERGY",[104]="RAGE",[105]="MANA",
        [256]="MANA",[257]="MANA",[258]="INSANITY",[262]="MAELSTROM",[263]="MANA",[264]="MANA",
        [268]="ENERGY",[269]="ENERGY",[270]="MANA"}
end
function Vitals:PowerPresentationColour(token)
    assert(not issecretvalue(token)and type(token)=="string"and COLOURS[token],
        "BlitzFramesTwo Beta: unsupported native primary resource colour")
    return COLOURS[token]
end
local states={}
local gates={health=false,power=false,absorb=false}
local channelNames={"health","power","absorb"}
local frame=CreateFrame("Frame","BlitzFramesTwoBetaVitals")
local events={"UNIT_HEALTH","UNIT_MAXHEALTH","UNIT_POWER_UPDATE","UNIT_MAXPOWER","UNIT_DISPLAYPOWER","UNIT_ABSORB_AMOUNT_CHANGED"}
-- Private event descriptions are read-only; observations never enter them.
local eventReads={}
for _,event in ipairs(events)do
    eventReads[event]={health=event=="UNIT_HEALTH"or event=="UNIT_MAXHEALTH",power=event=="UNIT_POWER_UPDATE"or event=="UNIT_MAXPOWER"or event=="UNIT_DISPLAYPOWER",absorb=event=="UNIT_ABSORB_AMOUNT_CHANGED"or event=="UNIT_MAXHEALTH"}
end
local NO_OBSERVATIONS={}
local registration,registrationQuery,applying,applyingDomain,applyingEpoch,dirty
local Refresh,Acquire,Restore
local function Context()
    local session=core.environmentSession
    if session then return session.domainID,session.sessionEpoch end
end
local function Direct(unit)return unit~=nil and(unit=="target"or not unit:match("target$"))end
local function Current(state)
    local domain,epoch=Context()
    return states[state.record]==state and state.active and state.domain==domain and state.epoch==epoch
        and Map.entities[state.record.id]==state.record and Map.unitsByEntity[state.record]==state.units
end
local function State(record)
    if Map.entities[record.id]~=record then return end
    local domain,epoch=Context()
    if domain==nil or epoch==nil then return end
    local state=states[record]
    if not state then
        state={record=record,active=true,domain=domain,epoch=epoch,units=Map.unitsByEntity[record],
            tokens={},reads={},samples={},predictions={},targets={}}
        states[record]=state
    end
    if Current(state)then return state end
end
local function Source(state)
    local unit=state.source
    if unit and state.units[unit]and Map.entityByUnit[unit]==state.record then return unit end
    state.source=nil
    for candidate in pairs(state.units)do
        if Direct(candidate)and Map.entityByUnit[candidate]==state.record then
            if not state.tokens[candidate]then state.tokens[candidate]={}end
            state.source=candidate;return candidate
        end
    end
end
local function UnitToken(state,unit)
    if not Direct(unit)or not state.units[unit]or Map.entityByUnit[unit]~=state.record then return end
    local token=state.tokens[unit]
    if not token then token={};state.tokens[unit]=token end
    return token
end
local function Assigned(state,lease)
    if not Current(state)or not lease or lease.record~=state.record then return false end
    local yes=Bars:IsAssignmentCurrent(lease)
    return yes and Current(state)
end
local function Each(state,destination,callback)
    if not Current(state)then return end
    if destination then
        if Assigned(state,destination)then callback(destination.entry,destination.surface,destination)end
        return
    end
    Bars:EachEntry(state.record,function(entry,surface)
        if not Current(state)then return end
        local lease=Bars:CaptureAssignment(entry)
        if Assigned(state,lease)then callback(entry,surface,lease)end
    end)
end
local function Eligible(channel,entry,surface)
    return channel=="health"or(channel=="power"and entry.powerWanted==true)
        or(channel=="absorb"and Bars.DrawsAbsorbs(surface.view))
end
local function ReadTargets(state,channel,destination)
    local targets={}
    Each(state,destination,function(entry,surface,lease)
        if Eligible(channel,entry,surface)then targets[#targets+1]=lease end
    end)
    return targets
end
local function Presentation(state,channel)
    local prediction=state.predictions[channel]
    if prediction then return prediction end
    return state.samples[channel]
end
local function PowerPrediction(state,reviving)
    local sample=state.samples.power
    local token
    if sample then token=sample.token
    else
        local record=state.record
        token=record.spec and SPEC_POWER[record.spec.specID]
        if token==nil then token=CLASS_POWER[record.classToken]end
    end
    local full=token~=nil and STARTS_FULL[token]==true
    -- Generated resources retain their last reading on revival. Before first
    -- sight their public presentation is empty, as in the previous live model.
    if reviving and not full then return nil end
    local colour=token and COLOURS[token]or COLOURS.MANA
    return {maximum=1,value=full and 1 or 0,colour=colour,token=token,predicted=true}
end
local function Paint(state,channel,sample,snap,destination)
    local dead=state.dead==true
    local function Valid(lease)
        return Assigned(state,lease)and gates[channel]and Eligible(channel,lease.entry,lease.surface)
            and Presentation(state,channel)==sample and(state.dead==true)==dead
    end
    Each(state,destination,function(entry,surface,lease)
        if not gates[channel]or not Eligible(channel,entry,surface)or not Valid(lease)then return end
        if channel=="health"then
            local host=entry.healthHost
            -- A full unknown enemy bar is presentation only, never an observation.
            local placeholder=not dead and not sample and state.record.side=="enemy"
            if dead or placeholder then host:SetMinMaxValues(0,1)
            elseif sample then host:SetMinMaxValues(0,sample.maximum)
            else entry.healthKnown=false;host:Hide();return end
            if not Valid(lease)then return end
            if dead then host:SetValue(0,SNAP)
            elseif placeholder then host:SetValue(1,SNAP)
            else host:SetValue(sample.value,snap and SNAP or EASE)end
            if not Valid(lease)then return end
            entry.healthKnown=dead or sample~=nil and not sample.predicted;host:Show()
        elseif channel=="power"then
            local host=entry.powerHost
            if not sample then entry.powerKnown=false;host:Hide();return end
            host:SetMinMaxValues(0,sample.maximum)
            if not Valid(lease)then return end
            host:SetValue(sample.value)
            if not Valid(lease)then return end
            local c=sample.colour;host:SetStatusBarColor(c[1],c[2],c[3],1)
            if not Valid(lease)then return end
            -- This view flag means a resource presentation is available. The
            -- model's predicted payload never enters the native sample cache.
            entry.powerKnown=true;host:SetShown(entry.powerWanted==true)
        else
            -- Unknown shield observation withdraws its image, never creates a
            -- zero observation. Confirmed death is a separate public zero.
            if sample and not dead then
                entry.absorbHost:SetMinMaxValues(0,sample.maximum)
                if not Valid(lease)then return end
                entry.absorbHost:SetValue(sample.value,snap and SNAP or EASE)
                if not Valid(lease)then return end
                entry.absorbEdge:SetAlpha(sample.value)
                if not Valid(lease)then return end
                entry.absorbFill:SetAlpha(sample.value)
                if not Valid(lease)then return end
                if entry.barArtworkAbsorbHost then entry.barArtworkAbsorbHost:SetAlpha(sample.value)end
            else
                if dead then entry.absorbHost:SetValue(0,SNAP);if not Valid(lease)then return end end
                entry.absorbEdge:SetAlpha(0)
                if not Valid(lease)then return end
                entry.absorbFill:SetAlpha(0)
                if not Valid(lease)then return end
                if entry.barArtworkAbsorbHost then entry.barArtworkAbsorbHost:SetAlpha(0)end
            end
        end
    end)
end
Restore=function(state,channel,destination)
    if not Current(state)then return end
    if channel=="power"and not state.samples.power and not state.predictions.power then
        state.predictions.power=PowerPrediction(state,false)
    end
    Paint(state,channel,Presentation(state,channel),true,destination)
end
Acquire=function(state,unit,wanted,snap,destination,observed)
    observed=observed or NO_OBSERVATIONS
    if not Current(state)then return observed end
    -- A retained assignment can already have every requested sample. There
    -- is then no read operation or target snapshot to construct.
    if not wanted.health and not wanted.power and not wanted.absorb then return observed end
    if observed==NO_OBSERVATIONS then observed={}end
    local token=UnitToken(state,unit)
    if not token then return observed end
    local ops,targets={},{}
    for _,channel in ipairs(channelNames)do
        if wanted[channel]and gates[channel]and(channel~="absorb"or not state.dead)then
            local op={};state.reads[channel]=op;ops[channel]=op
            targets[channel]=ReadTargets(state,channel,destination)
            if not Current(state)or state.reads[channel]~=op then ops[channel]=nil end
        end
    end
    local function Binding()
        return Current(state)and state.tokens[unit]==token and state.units[unit]and Map.entityByUnit[unit]==state.record
    end
    local function Reading(channel)
        if not Binding()or not gates[channel]or state.reads[channel]~=ops[channel]then return false end
        for _,lease in ipairs(targets[channel])do
            if Assigned(state,lease)and gates[channel]and Eligible(channel,lease.entry,lease.surface)
                and Binding()and state.reads[channel]==ops[channel]then return true end
        end
        return false
    end
    if next(ops)==nil or not Binding()then return observed end
    local any=false
    for _,channel in ipairs(channelNames)do if ops[channel]and Reading(channel)then any=true end end
    if not any then return observed end
    local exists=native.exists(unit)
    if not Binding()or issecretvalue(exists)or exists==nil then return observed end
    assert(type(exists)=="boolean","BlitzFramesTwo Beta: invalid native vitals unit existence")
    if not exists then return observed end
    local maximum,readMaximum
    local function Maximum()
        if not readMaximum then
            maximum=native.maximum(unit)
            readMaximum=true
        end
        return maximum
    end

    for _,channel in ipairs(channelNames)do
        if ops[channel]and Reading(channel)then
            do (function()
                local sample
                if channel=="health"then
                    local maximum=Maximum()
                    if not Reading(channel)then return end
                    local value=native.health(unit)
                    if not Reading(channel)then return end
                    sample={maximum=maximum,value=value}
                elseif channel=="power"then
                    local _,token=native.powerType(unit)
                    if not Reading(channel)or issecretvalue(token)or token==nil then return end
                    local colour=Vitals:PowerPresentationColour(token)
                    local maximum=native.powerMaximum(unit)
                    if not Reading(channel)then return end
                    local value=native.power(unit)
                    if not Reading(channel)then return end
                    sample={maximum=maximum,value=value,colour=colour,token=token}
                else
                    local maximum=Maximum()
                    if not Reading(channel)or state.dead then return end
                    local value=native.absorb(unit)
                    if not Reading(channel)or state.dead then return end
                    sample={maximum=maximum,value=value}
                end
                local first=state.samples[channel]==nil
                state.predictions[channel]=nil
                state.samples[channel]=sample;observed[channel]=true
                Paint(state,channel,sample,snap or first,destination)
            end)() end

        end
    end

    return observed
end
local ALL={health=true,power=true,absorb=true}
function Vitals:MarkDead(record)
    local state=State(record)
    if not state or state.dead then return end
    state.dead=true;state.predictions.health=nil;state.samples.absorb=nil;state.reads={}
    Restore(state, "health")
    Restore(state, "absorb")

end
function Vitals:ReleaseDeath(record)
    local state=states[record]
    if not state or not Current(state)then return end
    self:Revive(record)
end
function Vitals:Revive(record,unit)
    local state=State(record)
    if not state then return end
    state.dead=nil;state.reads={}
    state.predictions.health={maximum=1,value=1,predicted=true}
    local power=PowerPrediction(state,true)
    if power then state.predictions.power=power end
    local observed={}
    Acquire(state, unit, {health=true,power=true}, true, nil, observed)

    for _,channel in ipairs({"health","power"})do
        if Current(state)and not observed[channel]then
            Restore(state, channel)

        end
    end

end
local function RetireStates()
    local old=states;states={}
    for _,state in pairs(old)do state.active=false;state.reads={};state.tokens={};state.targets={}end
end
local function Same(a,b)return a.health==b.health and a.power==b.power and a.absorb==b.absorb end
local function EventWanted(event,on)
    if event=="UNIT_MAXHEALTH"then return on.health or on.absorb end
    if event=="UNIT_HEALTH"then return on.health end
    if event=="UNIT_ABSORB_AMOUNT_CHANGED"then return on.absorb end
    return on.power
end
Refresh=function()
    local query,domain,epoch={},Context();registrationQuery=query
    local function Queried()local d,e=Context();return registrationQuery==query and d==domain and e==epoch end
    local on={health=false,power=false,absorb=false}
    local ready=BlitzBetaCore:IsReady()
    if not Queried()then return end
    if ready and next(Map.entities)~=nil then
        on.health=Bars:Demand("bars")
        if not Queried()then return end
        on.power=Bars:Demand("power")
        if not Queried()then return end
        on.absorb=Bars:Demand("absorb")
        if not Queried()then return end
    end
    local previous=gates
    if Same(on,previous)and(not dirty or applying and applyingDomain==domain and applyingEpoch==epoch)then return end
    local operation={};registration=operation;gates=on;applying=true;dirty=true
    applyingDomain,applyingEpoch=domain,epoch
    local function CurrentRegistration()local d,e=Context();return registration==operation and d==domain and e==epoch end
    for _,state in pairs(states)do
        for _,channel in ipairs(channelNames)do if not on[channel]then state.reads[channel]=nil end end
    end
    do (function()
        for _,event in ipairs(events)do
            if not CurrentRegistration()then return end
            if EventWanted(event,on)then frame:RegisterEvent(event)else frame:UnregisterEvent(event)end
            if not CurrentRegistration()then return end
        end
    end)() end

    if not CurrentRegistration()then return end
    applying,dirty=false,false
    local wanted={health=on.health and not previous.health,power=on.power and not previous.power,absorb=on.absorb and not previous.absorb}

    for record in pairs(Bars:Records())do
        if not CurrentRegistration()then break end
        local state=State(record)
        if state then
            do (function()
                local observed=Acquire(state,Source(state),wanted,true)
                for _,channel in ipairs(channelNames)do
                    if not CurrentRegistration()or not Current(state)then return end
                    if wanted[channel]and not observed[channel]then Restore(state,channel)end
                end
            end)() end

        end
    end

end
frame:SetScript("OnEvent",function(_,event,unit)
    if not EventWanted(event,gates)or issecretvalue(unit)or type(unit)~="string"or not Direct(unit)then return end
    local record=Map:EntityFor(unit)
    local state=record and State(record)
    if not state then return end
    local wanted=eventReads[event]
    Acquire(state,unit,wanted,false)
end)
Map:OnEntity(Refresh)
Map:OnReset(function()RetireStates();Refresh()end)
Map:OnRemove(function(record)
    local state=states[record];states[record]=nil
    if state then state.active=false;state.reads={};state.tokens={};state.targets={}end
    Refresh()
end)
Map:OnBind(function(record,unit)
    if not Direct(unit)then return end
    local state=State(record)
    if not state then return end
    state.tokens[unit]={}
    if not state.source then state.source=unit;Acquire(state,unit,ALL,true)end
end)
Map:OnUnbind(function(record,unit)
    local state=states[record]
    if not state then return end
    state.tokens[unit]=nil
    if state.source==unit then state.source=nil;Source(state)end
end)
Bars:OnDemandChange(Refresh)
Bars:OnAssign(function(record,entry,_,retained)
    local state=State(record)
    if not state then return end
    local lease=Bars:CaptureAssignment(entry)
    if not Assigned(state,lease)then return end
    state.targets[entry]={lease=lease,power=entry.powerWanted==true}
    if retained then
        local missing={health=not state.dead and state.samples.health==nil,
            power=state.samples.power==nil,absorb=not state.dead and state.samples.absorb==nil}
        local observed=Acquire(state,Source(state),missing,true,lease)
        for _,channel in ipairs(channelNames)do
            if not Assigned(state,lease)then return end
            if not observed[channel]then Restore(state,channel,lease)end
        end
        return
    end
    local observed=Acquire(state,Source(state),ALL,true,lease)
    for _,channel in ipairs(channelNames)do
        if not Assigned(state,lease)then return end
        if not observed[channel]then Restore(state,channel,lease)end
    end
end)
Bars:OnPaint(function(record,entry)
    local state=states[record]
    if not state or not Current(state)then return end
    local previous=state.targets[entry]
    if not previous or not Assigned(state,previous.lease)then return end
    local wanted=entry.powerWanted==true
    if previous.power==wanted then return end
    previous.power=wanted
    if wanted then
        local observed=Acquire(state,Source(state),{power=true},true)
        if not observed.power then Restore(state,"power")end
    end
end)
Bars:OnRelease(function(record,entry)
    local state=states[record]
    local target=state and state.targets[entry]
    if not target then return end
    local active=Bars:IsAssignmentCurrent(target.lease)
    if state.targets[entry]==target and not active then state.targets[entry]=nil end
end)
Bars:OnStatus(function(record,status)if status=="DEAD"then Vitals:MarkDead(record)end end)
local domain,epoch=Context()
local predecessor=core.OnEnvironmentSessionCommitted
core.OnEnvironmentSessionCommitted=function(session)
    if core.environmentSession~=session then return end
    local d,e=Context()
    if d~=domain or e~=epoch then domain,epoch=d,e;RetireStates()end

    if predecessor then predecessor(session); end
    if core.environmentSession==session then
        Refresh();
    end

end