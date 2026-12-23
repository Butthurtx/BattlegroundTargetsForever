local _,core=...
local Names=assert(core.NativeNames,"BlitzFramesTwoForeverBeta: authored names require the full-name owner")
local Bars=BlitzBetaCore.Bars
assert(type(Bars.AttachAuthoredScene)=="function" and type(Bars.DetachAuthoredScene)=="function"
    and type(Bars.SelectAuthoredScene)=="function",
    "BlitzFramesTwoBeta: Test Mode requires the authored presentation owner")
local TestMode={}
BlitzBetaCore.TestMode=TestMode

local POWER={WARRIOR="RAGE",ROGUE="ENERGY",HUNTER="MANA",PALADIN="MANA",
    PRIEST="MANA",DRUID="MANA",MAGE="MANA",SHAMAN="MANA",WARLOCK="MANA",
    DEATHKNIGHT="RUNIC_POWER",DEMONHUNTER="FURY",MONK="ENERGY",EVOKER="MANA"}
-- Roles belong only to these authored presentation specimens, not class inference.
local ENEMIES={
    {name="Korak",role="TANK",classToken="WARRIOR",health=92,power=64,plate=true,
        targetedBy={2,3},classification=0,stacks=4,target=true},
    {name="Thalis",role="DAMAGER",classToken="MAGE",health=0,power=40,plate=true,
        status="DEAD",respawnText="17"},
    {name="Ashon",role="DAMAGER",classToken="DRUID",health=25,power=88,absorb=40,plate=true,
        classification=1,stacks=7,targetedBy={1}},
    {name="Nyxar",role="DAMAGER",classToken="ROGUE",health=100,power=100},
    {name="Varen",role="HEALER",classToken="PRIEST",health=58,power=33},
    {name="Fenix",role="DAMAGER",classToken="HUNTER",health=84,power=70,
        classification=2,targetedBy={6}},
    {name="Mirel",role="DAMAGER",classToken="SHAMAN",health=100,power=100,plate=true},
    {name="Dravos",role="DAMAGER",classToken="WARLOCK",health=18,power=52,plate=true,
        targetedBy={5}},
}
local FRIENDS={
    {name="Aldric",role="HEALER",classToken="PALADIN",health=100,power=90},
    {name="Brynn",role="HEALER",classToken="PRIEST",health=77,power=45},
    {name="Cael",role="DAMAGER",classToken="ROGUE",health=63,power=80},
    {name="Bob",role="DAMAGER",classToken="DRUID",health=95,power=100},
    {name="Elowen",role="DAMAGER",classToken="MAGE",health=41,power=22},
    {name="Faelan",role="TANK",classToken="WARRIOR",health=88,power=60},
    {name="Gwyn",role="HEALER",classToken="DRUID",health=100,power=100},
    {name="Hale",role="HEALER",classToken="SHAMAN",health=70,power=75},
}
local FILLER={
    {"WARRIOR","DAMAGER"},{"PALADIN","DAMAGER"},{"HUNTER","DAMAGER"},
    {"ROGUE","DAMAGER"},{"PRIEST","DAMAGER"},{"SHAMAN","HEALER"},
    {"MAGE","DAMAGER"},{"WARLOCK","DAMAGER"},{"DRUID","DAMAGER"},
    {"PALADIN","HEALER"},{"SHAMAN","DAMAGER"},
}
local FIRST={"Ar","Bel","Cor","Dun","El","Fen","Gar","Hal","Is","Jor"}
local LAST={"wyn","dor","ith","ak","ra","mir","os","et"}
local scenes,sceneByRow={},{}

local function Row(sample,side)
    local row={name=Names:PublicFull(sample.name,"Example"),side=side,classToken=sample.classToken,
        role=sample.role,health=sample.health,power=sample.power,
        powerType=assert(POWER[sample.classToken]),outOfRange=side=="enemy" and sample.plate~=true,
        absorb=sample.absorb,status=sample.status,respawnText=sample.respawnText,
        classification=sample.classification,stacks=sample.stacks}
    if sample.targetedBy then
        local team={total=#sample.targetedBy}
        for index,ordinal in ipairs(sample.targetedBy) do
            team["class"..index]=FRIENDS[ordinal].classToken
        end
        row.team=team
    end
    return row
end

local function Filler(index,side)
    local enemy=side=="enemy"
    local kind=FILLER[(index+(enemy and 0 or 7))%#FILLER+1]
    local serial=index+(enemy and 0 or 40)
    return {name=Names:PublicFull(FIRST[serial%#FIRST+1]..LAST[math.floor(serial/#FIRST)%#LAST+1],"Example"),
        side=side,classToken=kind[1],role=kind[2],
        health=30+(index*37)%71,power=20+(index*53)%81,powerType=assert(POWER[kind[1]]),
        outOfRange=enemy and index%3==0}
end

local function Scene(venue)
    local scene=scenes[venue]
    if scene then return scene end
    scene={enemies={},friends={},playerFaction=1}
    local size=venue=="epicBattleground" and 40 or venue=="dueling" and 1 or 8
    for index=1,size do
        local enemy=index<=#ENEMIES and Row(ENEMIES[index],"enemy") or Filler(index,"enemy")
        local friend=index<=#FRIENDS and Row(FRIENDS[index],"friendly") or Filler(index,"friendly")
        if venue=="dueling" then
            -- Battleground Targets Forever: a duel has no objectives or team marks.
            enemy.classification,enemy.stacks,enemy.team=nil,nil,nil
            friend.classification,friend.stacks,friend.team=nil,nil,nil
        end
        scene.enemies[index],scene.friends[index]=enemy,friend
        sceneByRow[enemy],sceneByRow[friend]=scene,scene
        if index<=#ENEMIES and ENEMIES[index].target then scene.initialTarget=enemy end
    end
    scenes[venue]=scene
    return scene
end

local button,previews=nil,{}
local closing=false

local function Venue(venue)
    assert(venue=="battleground" or venue=="epicBattleground" or venue=="dueling",
        "BlitzFramesTwoBeta: unsupported authored Targets venue")
end

local function Scope()
    local environment=core.environmentSession
    if not environment then return nil end
    local venue,phase=environment.venue,environment.phase
    assert(venue=="none" or venue=="arena" or venue=="arenaBrawl"
        or venue=="battleground" or venue=="epicBattleground" or venue=="dueling",
        "BlitzFramesTwoBeta: invalid committed preview venue")
    if phase=="frozen" or phase=="tearingDown" or venue=="none" and phase=="entering" then return nil end
    assert(venue=="none" and phase=="inactive" or venue~="none" and (phase=="entering" or phase=="running"),
        "BlitzFramesTwoBeta: invalid committed preview environment")
    return {environment=environment,domainID=environment.domainID,sessionEpoch=environment.sessionEpoch,
        venue=venue,phase=phase}
end

local function ScopeCurrent(scope)
    local environment=core.environmentSession
    return scope~=nil and environment~=nil and environment==scope.environment and environment.domainID==scope.domainID
        and environment.sessionEpoch==scope.sessionEpoch and environment.venue==scope.venue
        and environment.phase==scope.phase
end

local function SameContext(left,right)
    return left~=nil and right~=nil and left.domainID==right.domainID
        and left.sessionEpoch==right.sessionEpoch and left.venue==right.venue
end

local function SceneActive(scene)
    if button and button.handle and button.scene==scene then return true end
    for _,record in pairs(previews) do if record.handle and record.scene==scene then return true end end
    return false
end

function TestMode:SelectTarget(row)
    if closing or InCombatLockdown() or issecretvalue(row) then return false end
    if row~=nil then
        local scene=sceneByRow[row]
        if not scene or not SceneActive(scene) then return false end
        Bars:SelectAuthoredScene(scene,row)
        return true
    end
    local changed=false
    for _,scene in pairs(scenes) do
        if SceneActive(scene) then Bars:SelectAuthoredScene(scene,nil) changed=true end
    end
    return changed
end

function TestMode:Start(venue)
    if closing or InCombatLockdown() then return false end
    Venue(venue)
    local scope=Scope()
    if not scope then self:Stop() return false end
    -- Battleground Targets Forever: a duel specimen is always authored.
    local live=scope.venue~="none" and venue~="dueling"
    if button and button.venue==venue and button.live==live and ScopeCurrent(button.scope) then return true end
    self:Stop()
    if button or not ScopeCurrent(scope) then return false end
    local scene=not live and Scene(venue) or nil
    local owned={venue=venue,live=live,scope=scope,scene=scene}
    button=owned
    if live then
        Bars.SetElevated(Bars, true)

        if button~=owned or not ScopeCurrent(scope) then
            if button==owned then self:Stop() end
            return false
        end
    else
        local handle = Bars.AttachAuthoredScene(Bars, nil, venue, nil, scene)

        if not handle then if button==owned then button=nil end
            error("BlitzFramesTwoBeta: authored Test Mode attach failed",2) end
        if button~=owned or not ScopeCurrent(scope) then
            if button==owned then button=nil end
            assert(Bars:DetachAuthoredScene(handle),"BlitzFramesTwoBeta: lost canceled authored Test Mode handle")
            return false
        end
        owned.handle=handle
    end
    return true
end

function TestMode:Stop()
    local owned=button
    if not owned then return end
    button=nil
    if owned.live then Bars:SetElevated(false)
    elseif owned.handle then
        assert(Bars:DetachAuthoredScene(owned.handle),"BlitzFramesTwoBeta: lost authored Test Mode handle")
    end
end

local function ReleasePreview(canvas,owned)
    local handle,live=owned.handle,owned.live
    owned.handle,owned.scene,owned.scope,owned.live=nil,nil,nil,nil
    owned.status="pending"
    if not handle then return end
    owned.releasing=true
    do (function()
        if live then assert(Bars:DetachPreview(handle),"BlitzFramesTwoBeta: lost live target preview")
        else assert(Bars:DetachAuthoredScene(handle),"BlitzFramesTwoBeta: lost authored target preview") end
    end)() end
    owned.releasing=nil

end

local function RealizePreview(canvas,owned)
    if closing or previews[canvas]~=owned then return end
    if owned.attaching or owned.releasing then owned.refreshNeeded=true return end
    local scope=Scope()
    if not scope or InCombatLockdown() then ReleasePreview(canvas,owned) return end
    local live=scope.venue~="none"
    if owned.handle and owned.live==live and SameContext(owned.scope,scope) then
        owned.scope=scope
        return
    end
    ReleasePreview(canvas,owned)
    if previews[canvas]~=owned or closing then return end
    -- Cleanup callbacks can publish a new real environment. Read the current
    -- public context, never assume the pre-cleanup venue is still available.
    scope=Scope()
    if not scope or InCombatLockdown() then return end
    live=scope.venue~="none"
    local scene=not live and Scene(owned.venue) or nil
    owned.live,owned.scene,owned.scope=live,scene,scope
    owned.status,owned.attaching="constructing",true
    local handle
    if live then handle=Bars:AttachPreview(canvas,owned.venue,owned.role)
    else handle=Bars:AttachAuthoredScene(canvas,owned.venue,owned.role,scene) end
    owned.attaching=nil
    if not handle then if previews[canvas]==owned then previews[canvas]=nil end
        error("BlitzFramesTwoBeta: target preview attach failed",2) end
    if previews[canvas]~=owned or closing or not ScopeCurrent(scope) or InCombatLockdown() then
        if live then Bars:DetachPreview(handle)
        else assert(Bars:DetachAuthoredScene(handle),"BlitzFramesTwoBeta: lost canceled authored target preview") end
        owned.live,owned.scene,owned.scope=nil,nil,nil
        owned.status="pending"
        -- A real commit during this construction owns this one continuation.
        -- Plain unavailable context waits for its next commit; no timer retries.
        if previews[canvas]==owned and owned.refreshNeeded and not closing then
            owned.refreshNeeded=nil
            RealizePreview(canvas,owned)
        end
        return
    end
    owned.handle,owned.status,owned.refreshNeeded=handle,"active",nil
end

function TestMode:AttachPreview(canvas,venue,role)
    if closing or InCombatLockdown() then return nil end
    Venue(venue)
    assert(canvas~=nil and (role==nil or role=="enemy" or role=="friendly"),
        "BlitzFramesTwoBeta: invalid target preview request")
    local owned=previews[canvas]
    if owned and (owned.venue~=venue or owned.role~=role) then self:DetachPreview(canvas) owned=nil end
    if not owned then
        owned={venue=venue,role=role,status="pending"}
        previews[canvas]=owned
    end
    RealizePreview(canvas, owned)

    -- The UI retains desired ownership even before an environment is usable.
    -- Only owned.handle represents a constructed renderer surface.
    return previews[canvas]==owned and owned or nil
end

function TestMode:DetachPreview(canvas)
    local owned=previews[canvas]
    if not owned then return false end
    previews[canvas]=nil
    ReleasePreview(canvas,owned)
    return true
end

function TestMode:StopAll()
    if closing then return end
    closing=true

    local function Run(fn,...)
        fn(...)

    end
    Run(self.Stop,self)
    -- Release owned holders directly; a native error stops this operation.
    local pending={}
    for canvas in pairs(previews) do pending[#pending+1]=canvas end
    for _,canvas in ipairs(pending) do Run(self.DetachPreview,self,canvas) end
    closing=false

end

local previousSession=core.OnEnvironmentSessionCommitted
core.OnEnvironmentSessionCommitted=function(value)
    if previousSession then
        previousSession(value)

    end
    if closing then return end
    local scope=Scope()
    if button then
        if SameContext(button.scope,scope) then button.scope=scope
        else
            core.RetireSuiteTest("world")
            TestMode.Stop(TestMode)

        end
    end
    local pending={}
    for canvas in pairs(previews) do pending[#pending+1]=canvas end

    for _,canvas in ipairs(pending) do
        local owned=previews[canvas]
        if owned then
            RealizePreview(canvas, owned)

        end
    end

end

local guard=CreateFrame("Frame","BlitzFramesTwoBetaTestMode")
guard:RegisterEvent("PLAYER_REGEN_DISABLED")
guard:RegisterEvent("LOADING_SCREEN_ENABLED")
guard:RegisterEvent("PLAYER_ENTERING_WORLD")
guard:SetScript("OnEvent",function(_,event)
    core.RetireSuiteTest(event=="PLAYER_REGEN_DISABLED" and "combat" or "world")
    TestMode.StopAll(TestMode)

end)