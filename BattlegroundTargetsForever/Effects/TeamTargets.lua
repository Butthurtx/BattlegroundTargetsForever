local _,core=...
local Map,Bars=BlitzBetaCore.Map,BlitzBetaCore.Bars
assert(type(IsInRaid)=='function'and type(UnitClass)=='function'and type(issecretvalue)=='function',
    'BlitzFramesTwo Beta: native teammate association APIs are required')
local NativeRaid,NativeClass=IsInRaid,UnitClass
local TeamTargets={};BlitzBetaCore.TeamTargets=TeamTargets
local fields={};for i=1,9 do fields[i]='class'..i end
local teams,states={},{}
local on,dirty,applying=false,false,false
local registration,applyingDomain,applyingEpoch
local generation,query={},nil
local frame=CreateFrame('Frame','BlitzFramesTwoBetaTeamTargets')
local function Context()local s=core.environmentSession;if s then return s.domainID,s.sessionEpoch end end
local function Current(state,operation)
    local d,e=Context()
    return on and states[state.record]==state and state.generation==generation
        and state.domain==d and state.epoch==e and state.operation==operation
        and Map.entities[state.record.id]==state.record and Map.unitsByEntity[state.record]==state.units
end
function TeamTargets:Team(record)return teams[record]end
function TeamTargets:Showcase(record)
    local row={total=8}
    for i,token in ipairs({'MAGE','PRIEST','ROGUE','DRUID','WARRIOR','PALADIN','SHAMAN','WARLOCK'})do row[fields[i]]=token end
    teams[record]=row
end
local function Retire()
    generation={};states={}
    for record in pairs(teams)do if not record.showcase then teams[record]=nil end end
end
local function Candidate(unit)
    return unit=='target'or unit:match('^raid%d+target$')or unit:match('^party%d+target$')
end
local function Owner(unit,raid)
    if raid then return unit:match('^(raid%d+)target$')end
    if unit=='target'then return'player'end
    return unit:match('^(party%d+)target$')
end
local function Deliver(state,operation)
    if not Current(state,operation)then return end
    local row=teams[state.record]

    local intel=Bars:Intel(state.record)
    if intel and(intel.team~=row or not state.barsDelivered)then
        Bars.SetIntel(Bars, state.record, 'team', row)
        if Current(state,operation) then
state.barsDelivered=true
end
    end
    if Current(state,operation)and not state.platesDelivered then
        local plates=assert(BlitzBetaCore.Plates,'BlitzFramesTwo Beta: teammate plate display owner is required')
        plates.DrawTeam(plates, state.record)
        if Current(state,operation) then
state.platesDelivered=true
end
    end

end
local function Rebuild(record,changedUnit)
    if not on or record.showcase or Map.entities[record.id]~=record then return end
    local domain,epoch=Context()
    if domain==nil or epoch==nil then return end
    local previous,units,held=states[record],Map.unitsByEntity[record],generation
    local priorOperation=previous and previous.operation
    local raid=NativeRaid()
    local d,e=Context()
    if not on or generation~=held or d~=domain or e~=epoch or Map.entities[record.id]~=record
        or Map.unitsByEntity[record]~=units or states[record]~=previous
        or previous and previous.operation~=priorOperation then return end
    if issecretvalue(raid)or raid==nil then return end
    assert(type(raid)=='boolean','BlitzFramesTwo Beta: invalid native raid membership')
    -- Own-target glow is separate: in a raid only raidNtarget contributes.
    -- A noncontributing trigger never supersedes an actual team draft.
    if changedUnit and not Owner(changedUnit,raid)then return end
    local state=previous
    if not state or state.generation~=generation or state.domain~=domain or state.epoch~=epoch
        or state.units~=units then
        state={record=record,units=units,domain=domain,epoch=epoch,generation=generation}
        states[record]=state
    end
    local operation={};state.operation=operation
    local previousRow=teams[record]
    local row,total=nil,0
    for unit in pairs(state.units)do
        if Map.entityByUnit[unit]==record then
            local owner=Owner(unit,raid)
            if owner then
                total=total+1
                if total<=9 then
                    local _,token=NativeClass(owner)
                    if not Current(state,operation)then return end
                    local class
                    if not issecretvalue(token)and token~=nil then
                        assert(type(token)=='string','BlitzFramesTwo Beta: invalid native teammate class')
                        class=token
                    end
                    if not row and (not previousRow or previousRow[fields[total]]~=class)then
                        row={total=0}
                        -- The earlier observed prefix already matches. Copy it
                        -- only when this draft first needs a changed value.
                        for i=1,total-1 do row[fields[i]]=previousRow[fields[i]]end
                    end
                    if row then row[fields[total]]=class end
                end
            end
        end
    end
    if not Current(state,operation)then return end
    if not row and (not previousRow or previousRow.total~=total)then
        row={total=0}
        for i=1,math.min(total,9)do row[fields[i]]=previousRow[fields[i]]end
    end
    if row then
        row.total=total
        teams[record]=row;state.barsDelivered,state.platesDelivered=false,false
    end
    Deliver(state,operation)
end
local function RebuildAll()
    local captured,domain,epoch=generation,Context()

    for _,record in pairs(Map.entities)do
        local d,e=Context();if not on or generation~=captured or d~=domain or e~=epoch then break end
        Rebuild(record);
    end

end
local function Refresh()
    local operation,domain,epoch={},Context();query=operation
    local function Queried()local d,e=Context();return query==operation and d==domain and e==epoch end
    local wanted=BlitzBetaCore:IsReady()
    if not Queried()then return end
    if wanted then wanted=Bars:Demand('team');if not Queried()then return end
        if not wanted then wanted=core.NameplateCommonLive('teamTargeting');if not Queried()then return end end
    end
    assert(type(wanted)=='boolean','BlitzFramesTwo Beta: teammate demand must be public boolean')
    if wanted==on and(not dirty or applying and applyingDomain==domain and applyingEpoch==epoch)then return end
    local applyingOperation={};registration=applyingOperation
    local function CurrentRegistration()local d,e=Context();return registration==applyingOperation and d==domain and e==epoch end
    on=wanted;Retire();dirty,applying=true,true;applyingDomain,applyingEpoch=domain,epoch
    do (function()
        if wanted then frame:RegisterEvent('GROUP_ROSTER_UPDATE')else frame:UnregisterEvent('GROUP_ROSTER_UPDATE')end
    end)() end

    if not CurrentRegistration()then return end
    dirty,applying=false,false
    if on then RebuildAll()end
end
frame:SetScript('OnEvent',function()if on then RebuildAll()end end)
Bars:OnDemandChange(Refresh)
Map:OnBind(function(record,unit)if on and Candidate(unit)then Rebuild(record,unit)end end)
Map:OnUnbind(function(record,unit)if on and Candidate(unit)then Rebuild(record,unit)end end)
Bars:OnAssign(function(record,_,_,retained)
    if not on then return end
    local state=states[record]
    if retained and state and teams[record]and Current(state,state.operation)then
        state.barsDelivered=false;Deliver(state,state.operation)
    else Rebuild(record)end
end)
Map:OnRemove(function(record)states[record],teams[record]=nil,nil end)
Map:OnReset(function()Retire()end)
-- Selection remains independent of whether teammate markers are enabled.
Map:OnBind(function(record,unit)
    if unit=='target'and Map.entityByUnit.target==record then Bars:SetTargeted(record,true)end
end)
Map:OnUnbind(function(record,unit)
    if unit=='target'and Map.entityByUnit.target~=record then Bars:SetTargeted(record,false)end
end)
Bars:OnAssign(function(record,entry)
    local lease=Bars:CaptureAssignment(entry)
    if not lease or lease.record~=record then return end
    local target=Map:EntityFor('target')
    if target~=record or Map.entityByUnit.target~=record or Map.entities[record.id]~=record then return end
    local current=Bars:IsAssignmentCurrent(lease)
    if current and Map.entityByUnit.target==record then Bars:SetTargeted(record,true)end
end)
local predecessor=core.OnEnvironmentSessionCommitted
local currentDomain,currentEpoch=Context()
core.OnEnvironmentSessionCommitted=function(session)
    if core.environmentSession~=session then return end
    if currentDomain~=session.domainID or currentEpoch~=session.sessionEpoch then
        currentDomain,currentEpoch=session.domainID,session.sessionEpoch
        on=false;dirty=true;Retire()
    end
    if predecessor then predecessor(session)end
    if core.environmentSession==session then Refresh()end

end