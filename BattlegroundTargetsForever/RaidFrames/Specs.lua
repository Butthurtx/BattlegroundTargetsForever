-- Battleground Targets Forever: spec (talent tree) icons for our own side.
-- Ported from CK Spec Icon. Points per tree come from C_Traits group currency
-- the way Forever's talent window reads them; allies are read from the
-- inspect config after a throttled NotifyInspect queue. The tree with the
-- most points wins; a tie for first (or no points) means no spec icon, and
-- the raid frame keeps its role icon. Enemies can't be inspected on Forever,
-- so this covers our own faction only.
local _,core=...
local module=core.modules.raidframes
local Specs={}
module.Specs=Specs

local GAP,TIMEOUT,MAX_AGE=1.5,4,300

local cache={}      -- [guid]={icon=fileID|nil, at=time}
local pending       -- {guid,unit,at}
local lastRequest=-math.huge
local playerIcon
local playerGUID

local function Secret(v) return issecretvalue(v) end
local function Num(v) if Secret(v) or type(v)~="number" then return nil end return v end

local function GuidOf(unit)
    local ok,g=pcall(UnitGUID,unit)
    if not ok or g==nil or Secret(g) then return nil end
    return g
end

local function InspectConfigID()
    local c=Constants and Constants.TraitConsts
    return (c and c.INSPECT_TRAIT_CONFIG_ID) or -1
end

local function TreeFor(configID,unit)
    local info=C_Traits.GetConfigInfo(configID)
    local treeID=info and info.treeIDs and info.treeIDs[1]
    if treeID then return treeID end
    if unit and GetInspectSpecialization and C_ClassTalents and C_ClassTalents.GetTraitTreeForSpec then
        local specID=Num(GetInspectSpecialization(unit))
        if specID and specID>0 then return C_ClassTalents.GetTraitTreeForSpec(specID) end
    end
end

-- {{icon,points},...} or nil when anything can't be read.
local function ReadTrees(configID,unit)
    if not (configID and C_Traits and C_Traits.GetGroupCurrencyInfo) then return nil end
    local ok,trees=pcall(function()
        local treeID=TreeFor(configID,unit)
        if not treeID then return nil end
        local displays=C_Traits.GetGroupDisplayInfoByTreeID(treeID)
        if not displays or #displays==0 then return nil end
        local ids={}
        for i,d in ipairs(displays) do ids[i]=d.groupID end
        local groups=C_Traits.GetGroupCurrencyInfo(configID,ids) or {}
        local out={}
        for i,d in ipairs(displays) do
            local spent=0
            for _,g in ipairs(groups) do
                if g.traitNodeGroupID==d.groupID then
                    local c=g.currencyInfos and g.currencyInfos[1]
                    if c then spent=Num(c.spent) end
                    break
                end
            end
            if spent==nil then return nil end
            out[i]={icon=d.icon,points=spent}
        end
        return out
    end)
    if ok then return trees end
end

-- Icon of the tree with the most points; nil on no points or a tie.
local function Pick(trees)
    if not trees then return nil end
    local best,bestPoints,tie=nil,0,false
    for _,t in ipairs(trees) do
        if t.points>bestPoints then best,bestPoints,tie=t,t.points,false
        elseif t.points==bestPoints and t.points>0 then tie=true end
    end
    if tie or not best then return nil end
    if Secret(best.icon) then return nil end
    return best.icon
end

local function GroupUnits()
    local out={}
    local raid=IsInRaid()
    local prefix,n=raid and "raid" or "party",raid and 40 or 4
    for i=1,n do
        local u=prefix..i
        if UnitExists(u) then
            local g=GuidOf(u)
            if g and g~=playerGUID then out[#out+1]=u end
        end
    end
    return out
end

-- Spec icon for a raid-frame unit, or nil (unknown, tie, not readable).
function Specs:Icon(unit)
    if type(unit)~="string" then return nil end
    local g=GuidOf(unit)
    if not g then return nil end
    if g==playerGUID then return playerIcon end
    local c=cache[g]
    return c and c.icon
end

local function Repaint()
    local Runtime,Renderer=module.Runtime,module.Renderer
    if not (Runtime and Runtime.active and Renderer) then return end
    for _,row in ipairs(Runtime.rows) do
        if row.listening and row.roleSetting then
            pcall(Renderer.Role,Renderer,row,row.roleAssigned,row.roleSetting)
        end
    end
end

local function RefreshPlayer()
    playerGUID=GuidOf("player")
    local icon
    if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        local ok,configID=pcall(C_ClassTalents.GetActiveConfigID)
        if ok and configID and not Secret(configID) then icon=Pick(ReadTrees(configID)) end
    end
    if icon~=playerIcon then playerIcon=icon Repaint() end
end

local function Blocked()
    if InCombatLockdown() then return true end
    if InspectFrame and InspectFrame:IsShown() then return true end
    local Runtime=module.Runtime
    return not (Runtime and Runtime.active)
end

local function Tick()
    local now=GetTime()
    if pending then
        if now-pending.at<TIMEOUT then return end
        pending=nil
    end
    if now-lastRequest<GAP or Blocked() then return end
    for _,u in ipairs(GroupUnits()) do
        local g=GuidOf(u)
        local c=g and cache[g]
        if g and (not c or now-c.at>MAX_AGE) and UnitIsConnected(u) then
            local ok,can=pcall(CanInspect,u,false)
            if ok and can==true then
                pending={guid=g,unit=u,at=now}
                lastRequest=now
                NotifyInspect(u)
                return
            end
        end
    end
end

local function OnReady(guid)
    if guid==nil or Secret(guid) then return end
    local unit
    for _,u in ipairs(GroupUnits()) do
        if GuidOf(u)==guid then unit=u break end
    end
    if pending and pending.guid==guid then pending=nil end
    if not unit then return end
    local trees=ReadTrees(InspectConfigID(),unit)
    if trees then
        local icon=Pick(trees)
        local old=cache[guid]
        cache[guid]={icon=icon,at=GetTime()}
        if not old or old.icon~=icon then Repaint() end
    end
end

local function Prune()
    local keep={}
    for _,u in ipairs(GroupUnits()) do
        local g=GuidOf(u)
        if g then keep[g]=true end
    end
    for g in pairs(cache) do if not keep[g] then cache[g]=nil end end
    if pending and not keep[pending.guid] then pending=nil end
end

function Specs:Debug()
    local lines={"player: "..tostring(playerIcon or "no icon")}
    for _,u in ipairs(GroupUnits()) do
        local g=GuidOf(u)
        local c=g and cache[g]
        lines[#lines+1]=string.format("%s %s: %s",u,tostring(UnitName(u)),
            c and tostring(c.icon or "no icon (tie/none)") or "not read")
    end
    if pending then lines[#lines+1]="waiting on "..tostring(pending.unit) end
    return lines
end

local frame=CreateFrame("Frame")
for _,e in ipairs({"PLAYER_ENTERING_WORLD","GROUP_ROSTER_UPDATE","INSPECT_READY",
    "TRAIT_CONFIG_UPDATED","PLAYER_TALENT_UPDATE","PLAYER_SPECIALIZATION_CHANGED"}) do
    if not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e) then
        frame:RegisterEvent(e)
    end
end
frame:SetScript("OnEvent",function(_,event,arg)
    if event=="INSPECT_READY" then OnReady(arg)
    elseif event=="GROUP_ROSTER_UPDATE" then Prune()
    elseif event=="PLAYER_SPECIALIZATION_CHANGED" then
        if type(arg)=="string" and not Secret(arg) and arg~="player" then
            local g=GuidOf(arg)
            if g then cache[g]=nil end
        else RefreshPlayer() end
    elseif event=="PLAYER_ENTERING_WORLD" then Prune() RefreshPlayer()
    else RefreshPlayer() end
end)
C_Timer.NewTicker(0.5,function() pcall(Tick) end)

SLASH_BTFSPEC1="/btfspec"
SlashCmdList.BTFSPEC=function()
    for _,line in ipairs(Specs:Debug()) do
        DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffBTF spec|r: "..line)
    end
end
