-- Native one-slot headers expose public roster tokens to the restricted
-- layout owner. No addon roster list or identity read enters secure sorting.
local _,core=...
local module=core.modules.raidframes
local Names=assert(core.NativeNames,"BlitzFramesTwoForeverBeta: sorting requires the full-name owner")
local Sorting={trackers={}}
module.Sorting=Sorting

local APPLY=[[
    if not self:GetAttribute("enabled") then return end
    local rows=blitzOrderRows
    local touched,force=...
    local header=blitzOrderHeader
    local playerTracker=blitzOrderPlayer
    local tankTracker=blitzOrderTank
    local damageTracker=blitzOrderDamage
    local noneTracker=blitzOrderNone
    local player=playerTracker:GetAttribute("unit")
    local tank=tankTracker:GetAttribute("unit")
    local damage=damageTracker:GetAttribute("unit")
    local none=noneTracker:GetAttribute("unit")
    local first,playerIndex,roleFirst=1,nil,1
    for index=1,40 do
        local row=rows[index]
        local unit=row:GetAttribute("unit")
        if unit then
            if unit==tank or unit==damage or unit==none then first=index end
            if unit==player then playerIndex,roleFirst=index,first end
        end
    end
    local stride=header:GetAttribute("unitsPerColumn") or 1
    local wide=header:GetAttribute("point")=="LEFT"
    local width=self:GetAttribute("width") or 1
    local height=self:GetAttribute("height") or 1
    local spacing=self:GetAttribute("spacing") or 0
    local blocks=self:GetAttribute("blocks") or 0
    local groupGap=self:GetAttribute("groupGap") or 0
    local bandGap=self:GetAttribute("bandGap") or 0
    for index=1,40 do
        local row=rows[index]
        local unit=row:GetAttribute("unit")
        if unit then
            local display=index
            if playerIndex and index>=roleFirst and index<=playerIndex then
                display=index==playerIndex and roleFirst or index+1
            end
            if force or index==touched or row:GetAttribute("blitz-display-index")~=display then
                local line=floor((display-1)/stride)
                local slot=(display-1)%stride
                local x=wide and slot or line
                local y=wide and line or slot
                local gapY=0
                if blocks>0 and not wide then
                    x=line%blocks
                    y=floor(line/blocks)*stride+slot
                    gapY=floor(line/blocks)*bandGap
                end
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT",header,"TOPLEFT",x*(width+spacing+groupGap),-(y*(height+spacing)+gapY))
            end
            if row:GetAttribute("blitz-display-index")~=display then
                row:SetAttribute("blitz-display-index",display)
            end
        end
        if row:GetAttribute("blitz-applied-unit")~=unit then
            row:SetAttribute("blitz-applied-unit",unit)
        end
    end
    -- These markers describe a completed, enabled ordering pass. A tracker
    -- notification while disabled must leave its previous marker untouched.
    playerTracker:SetAttribute("blitz-applied-unit",player)
    tankTracker:SetAttribute("blitz-applied-unit",tank)
    damageTracker:SetAttribute("blitz-applied-unit",damage)
    noneTracker:SetAttribute("blitz-applied-unit",none)
]]

local PLACE=[[
    if not self:GetAttribute("enabled") then return end
    local index=...
    local row=blitzOrderRows[index]
    local header=blitzOrderHeader
    local display=row:GetAttribute("blitz-display-index")
    local stride=header:GetAttribute("unitsPerColumn") or 1
    local wide=header:GetAttribute("point")=="LEFT"
    local width=self:GetAttribute("width") or 1
    local height=self:GetAttribute("height") or 1
    local spacing=self:GetAttribute("spacing") or 0
    local blocks=self:GetAttribute("blocks") or 0
    local groupGap=self:GetAttribute("groupGap") or 0
    local bandGap=self:GetAttribute("bandGap") or 0
    local gapY=0
    local line=floor((display-1)/stride)
    local slot=(display-1)%stride
    local x=wide and slot or line
    local y=wide and line or slot
    if blocks>0 and not wide then
        x=line%blocks
        y=floor(line/blocks)*stride+slot
        gapY=floor(line/blocks)*bandGap
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT",header,"TOPLEFT",x*(width+spacing+groupGap),-(y*(height+spacing)+gapY))
]]

local CHANGED=[[
    if name=="unit" and value~=self:GetAttribute("blitz-applied-unit") then
        local owner=self:GetFrameRef("ordering")
        if owner then owner:RunAttribute("apply-order") end
    end
]]

local CLEARED=[[
    if name=="unit" and not value and self:GetAttribute("blitz-display-index") then
        -- The header clears departed slots after assigning all remaining
        -- members. Reconcile once those old tokens have gone as well.
        self:SetAttribute("blitz-display-index",nil)
        self:GetFrameRef("ordering"):RunAttribute("apply-order")
    end
]]

local function Tracker(self,root,key,role)
    local header=CreateFrame("Frame","BlitzFramesTwoBetaRaidOrder"..key,root,"SecureGroupHeaderTemplate")
    header:Hide() header:UnregisterAllEvents()
    header:SetAttribute("_ignore",true)
    header:SetAlpha(0) header:EnableMouse(false)
    header:SetPoint("TOPLEFT",root,"TOPLEFT",0,0)
    header:SetAttribute("showRaid",true)
    header:SetAttribute("showParty",true)
    header:SetAttribute("showPlayer",true)
    header:SetAttribute("showSolo",false)
    header:SetAttribute("sortMethod","INDEX")
    header:SetAttribute("unitsPerColumn",1)
    header:SetAttribute("maxColumns",1)
    header:SetAttribute("templateType","Frame")
    header:SetAttribute("template","SecureHandlerAttributeTemplate")
    if role then header:SetAttribute("roleFilter",role) end
    local child=CreateFrame("Frame",nil,header,"SecureHandlerAttributeTemplate")
    child:SetSize(1,1) child:EnableMouse(false)
    child:SetAttribute("_onattributechanged",CHANGED)
    SecureHandlerSetFrameRef(child,"ordering",self.controller)
    header:SetAttribute("child1",child)
    SecureHandlerSetFrameRef(self.controller,key,child)
    self.trackers[#self.trackers+1]=header
    if key=="player" then self.playerHeader=header end
end

function Sorting:Build(root)
    self.controller=CreateFrame("Frame","BlitzFramesTwoBetaRaidOrdering",root,"SecureHandlerBaseTemplate")
    self.controller:SetAttribute("apply-order",APPLY)
    self.controller:SetAttribute("place-one",PLACE)
    -- Healers start the list. These three native leaders delimit every
    -- subsequent role; a fourth tracker follows the player's own raid token.
    Tracker(self,root,"player")
    for _,role in ipairs({"TANK","DAMAGER","NONE"}) do Tracker(self,root,role,role) end
end

function Sorting:Attach(header,rows)
    SecureHandlerSetFrameRef(self.controller,"header",header)
    for index,row in ipairs(rows) do
        SecureHandlerSetFrameRef(self.controller,"row"..index,row.frame)
        SecureHandlerSetFrameRef(row.frame,"ordering",self.controller)
        row.frame:SetAttribute("blitz-row-index",index)
        row.frame:SetAttribute("_onattributechanged",CLEARED)
        row.frame:SetAttribute("refreshUnitChange",[[
            local owner=self:GetFrameRef("ordering")
            local unit=self:GetAttribute("unit")
            if unit and unit==self:GetAttribute("blitz-applied-unit") and self:GetAttribute("blitz-display-index") then
                owner:RunAttribute("place-one",self:GetAttribute("blitz-row-index"))
            else
                owner:RunAttribute("apply-order",self:GetAttribute("blitz-row-index"))
            end
        ]])
    end
    -- The header, the four tracker children and the forty buttons keep their
    -- frame identity for this controller's life. Hold those references in its
    -- restricted environment, beside the frame references they are read from,
    -- so each ordering pass skips 85 lookups. Every unit, role and placement
    -- value is still read at the time of the pass.
    SecureHandlerExecute(self.controller, [[
        blitzOrderHeader = self:GetFrameRef("header")
        blitzOrderPlayer = self:GetFrameRef("player")
        blitzOrderTank = self:GetFrameRef("TANK")
        blitzOrderDamage = self:GetFrameRef("DAMAGER")
        blitzOrderNone = self:GetFrameRef("NONE")
        blitzOrderRows = newtable()
        for index=1,40 do
            blitzOrderRows[index] = self:GetFrameRef("row"..index)
        end
    ]])
end

function Sorting:Enable()
    if InCombatLockdown() then return end
    local names=Names:PublicUnit("player")
    if names==nil then return end
    if self.enabled and self.names==names then return end
    self.enabled,self.names=true,names
    self.controller:SetAttribute("enabled",true)
    self.playerHeader:SetAttribute("nameList",names)
    for _,header in ipairs(self.trackers) do
        header:RegisterEvent("GROUP_ROSTER_UPDATE")
        header:RegisterEvent("UNIT_NAME_UPDATE")
        header:SetAttribute("_ignore",nil)
        header:Show()
    end
end

function Sorting:Disable()
    if not self.controller then return end
    self.enabled=false
    self.controller:SetAttribute("enabled",false)
    for _,header in ipairs(self.trackers) do
        header:Hide() header:UnregisterAllEvents()
    end
end

function Sorting:Geometry(width,height,spacing,blocks,groupGap,bandGap)
    local owner=self.controller
    owner:SetAttribute("width",width)
    owner:SetAttribute("height",height)
    owner:SetAttribute("spacing",spacing)
    -- Battleground Targets Forever: groups per band, 0 when not banded.
    owner:SetAttribute("blocks",blocks or 0)
    -- Epic's gaps between groups and between bands.
    owner:SetAttribute("groupGap",groupGap or 0)
    owner:SetAttribute("bandGap",bandGap or 0)
end

function Sorting:RoleSort()
    for _,header in ipairs(self.trackers) do
        header:SetAttribute("blitz-roles",not header:GetAttribute("blitz-roles"))
    end
end
