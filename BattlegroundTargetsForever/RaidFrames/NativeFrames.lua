-- One reversible lease owner for Blizzard's raid/party containers.
-- Visibility controls the existing performance policy; clipping keeps the
-- alternative host logically visible without touching any stock child state.
local _,core=...
local module=core.modules.raidframes
local Settings=core.facade.Settings
local Native={leases={}}
module.NativeFrames=Native

function Native:PerformanceMode()
    if self.mode~=nil then return self.mode end
    return Settings:Get("raidframes.common.performanceMode")
end

function Native:NeedsReload()
    return self.mode~=nil and self.mode~=Settings:Get("raidframes.common.performanceMode")
end

local function Host(mode)
    local host=CreateFrame("Frame",nil,UIParent)
    host:EnableMouse(false)
    if mode then host:Hide()
    else
        host:SetSize(1,1)
        host:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",-4096,-4096)
        host:SetClipsChildren(true)
        host:Show()
    end
    return host
end

-- Battleground Targets Forever: the stock container keeps its own place.
-- Its anchors are read when it is leased and put back when it is returned,
-- since the game can re-anchor it while it sits in the hidden host.
local function SavePoints(frame)
    local points={}
    local ok,count=pcall(frame.GetNumPoints,frame)
    if not ok or issecretvalue(count) then return nil end
    for i=1,count do
        local okPoint,point,relativeTo,relativePoint,x,y=pcall(frame.GetPoint,frame,i)
        if not okPoint or issecretvalue(x) or issecretvalue(y) then return nil end
        points[#points+1]={point,relativeTo,relativePoint,x,y}
    end
    return #points>0 and points or nil
end
local function RestorePoints(frame,points)
    if not points or InCombatLockdown() then return end
    pcall(function()
        frame:ClearAllPoints()
        for _,p in ipairs(points) do frame:SetPoint(p[1],p[2],p[3],p[4],p[5]) end
    end)
end

function Native:SetDuelFade(on)
    if not module.SetGroupFramesHidden then return end
    if on then
        self.duelFaded=true
        module.SetGroupFramesHidden(true)
    elseif self.duelFaded then
        self.duelFaded=nil
        module.SetGroupFramesHidden(false)
    end
end

-- What the stock layout runs on its own after a loading screen, asked for
-- by name: a duel ends without one, so the returned containers are laid
-- out again here (each call only where this client has it).
local function Relayout(frame)
    if InCombatLockdown() or type(frame)~="table" then return end
    for _,method in ipairs({"ApplySystemAnchor","TryUpdate","UpdateLayout","Layout","RefreshMembers"}) do
        if type(frame[method])=="function" then pcall(frame[method],frame) end
    end
    for _,name in ipairs({"CompactRaidFrameContainer_TryUpdate","CompactRaidFrameManager_UpdateContainerBounds",
        "CompactRaidFrameManager_UpdateShown","CompactPartyFrame_UpdateVisibility"}) do
        local fn=_G[name]
        if type(fn)=="function" then
            if name:find("Manager") then pcall(fn,CompactRaidFrameManager) else pcall(fn,frame) end
        end
    end
end

-- Duel diagnostics: where a container stands (first anchor).
local function Where(frame)
    local ok,point,relative,relativePoint,x,y=pcall(frame.GetPoint,frame,1)
    if not ok or point==nil then return "none" end
    if issecretvalue(x) or issecretvalue(y) then return "secret" end
    local name=relative and relative.GetName and relative:GetName() or tostring(relative)
    return string.format("%s>%s:%s %.0f,%.0f",tostring(point),tostring(name),tostring(relativePoint),x or 0,y or 0)
end
local function Trace(...)
    if core.DuelTrace then pcall(core.DuelTrace,...) end
end

function Native:Update(enabled)
    assert(not InCombatLockdown(),"BlitzFramesTwoForever: native frame handover requires out of combat")
    -- Battleground Targets Forever: in a duel the stock containers go to the
    -- hidden host exactly as in a battleground (so nothing of theirs shows,
    -- other addons' pieces included); the fade also covers icons pinned to
    -- them from outside (MiniAuras). Returning them, they are laid out again.
    local duel=enabled and core.duelActive and module.Layout:SizeProfile()=="duel"
    self:SetDuelFade(duel)
    local intent={};self.intent=intent
    local frames={{key="raid",frame=CompactRaidFrameContainer},
        {key="party",frame=PartyFrame or CompactPartyFrame}}
    for _,item in ipairs(frames) do
        local held=self.leases[item.key]
        if held and (not enabled or item.frame and item.frame~=held.frame) then
            self.leases[item.key]=nil
            held.frame:SetParent(held.parent)
            RestorePoints(held.frame,held.points)
            Relayout(held.frame)
            local frame,points,key,was=held.frame,held.points,item.key,held.duel
            if was then Trace("native %s returned at %s", key, Where(frame)) end
            -- The stock layout may run once more on its next frames.
            for _,delay in ipairs({0,0.2,1}) do
                C_Timer.After(delay,function()
                    if self.leases[key] then return end
                    RestorePoints(frame,points)
                    Relayout(frame)
                    if was and delay==1 then Trace("native %s after 1s at %s", key, Where(frame)) end
                end)
            end
            if self.intent~=intent then return false end
            held=nil
        end
        if enabled and item.frame then
            if not held then
                held={frame=item.frame,parent=item.frame:GetParent(),points=SavePoints(item.frame),duel=duel}
                if duel then Trace("native %s leased at %s", item.key, Where(item.frame)) end
                if self.intent~=intent then return false end
                local mode=self:PerformanceMode()
                if not self.host then
                    local host=Host(mode)
                    if self.intent~=intent then return false end
                    self.host=host
                end
                -- Only acquiring a real stock object commits the session mode.
                -- Restoring parents later must not erase this fact.
                self.mode=mode
                self.leases[item.key]=held
            end
            local parent=held.frame:GetParent()
            if self.intent~=intent then return false end
            if parent~=self.host then
                held.frame:SetParent(self.host)
                if self.intent~=intent then return false end
            end
        end
    end
    return true
end
