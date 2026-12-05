-- One reversible lease owner for Blizzard's raid/party containers.
-- Visibility controls the existing performance policy; clipping keeps the
-- alternative host logically visible without touching any stock child state.
--
-- Battleground Targets Forever: in battlegrounds the stock containers are no
-- longer reparented. SetParent fires their OnShow/OnHide under this addon's
-- taint, so every later health/range update of theirs ran tainted and threw
-- on secret values (CompactUnitFrame oldR / maxHealth / checkedRange) until
-- /reload. In a battleground they are instead (C methods only):
--   * faded to alpha 0 with their members (Showcase's SetGroupFramesHidden);
--   * dropped to the BACKGROUND strata, so our frames win the mouse;
--   * covered by an addon-owned shield that eats clicks and mouseover.
-- Duels keep the hidden-host lease below, unchanged.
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

-- Battleground lease: fade + strata + shield, no reparenting.
local function Shield(frame)
    local shield=CreateFrame("Frame",nil,UIParent)
    shield:SetFrameStrata("BACKGROUND")
    shield:SetFrameLevel(9000)
    shield:EnableMouse(true)
    shield:SetAllPoints(frame)
    shield:Hide()
    return shield
end
local function FadeLease(frame)
    local ok,strata=pcall(frame.GetFrameStrata,frame)
    if not ok or issecretvalue(strata) or type(strata)~="string" then strata=nil end
    local held={frame=frame,strata=strata,fade=true}
    pcall(frame.SetFrameStrata,frame,"BACKGROUND")
    held.shield=Shield(frame)
    held.shield:Show()
    return held
end
local function FadeRelease(held)
    if held.shield then held.shield:Hide() held.shield:ClearAllPoints() end
    if held.strata then pcall(held.frame.SetFrameStrata,held.frame,held.strata) end
end

-- Blizzard's target/mouseover border (selectionHighlight) is declared with
-- ignoreParentAlpha, so the container's alpha 0 never reaches it: it was left
-- floating where the invisible stock frame sits. A post-hook (taint safe)
-- zeroes it on every highlight update of a member of a faded container.
local muted=setmetatable({},{__mode="k"})
local function Leased(frame)
    for _=1,5 do
        if type(frame)~="table" or type(frame.GetParent)~="function" then return false end
        local ok,parent=pcall(frame.GetParent,frame)
        if not ok then return false end
        for _,held in pairs(Native.leases) do
            if held.fade and held.frame==parent then return true end
        end
        frame=parent
    end
    return false
end
local function Mute(frame)
    local highlight=type(frame)=="table" and frame.selectionHighlight
    if type(highlight)~="table" then return end
    if Native.hidden and Leased(frame) then
        muted[highlight]=true
        pcall(highlight.SetAlpha,highlight,0)
    elseif muted[highlight] then
        muted[highlight]=nil
        pcall(highlight.SetAlpha,highlight,1)
    end
end
local hookedHighlight
local function HookHighlight()
    if hookedHighlight or type(CompactUnitFrame_UpdateSelectionHighlight)~="function" then return end
    hookedHighlight=true
    hooksecurefunc("CompactUnitFrame_UpdateSelectionHighlight",Mute)
end
HookHighlight()

local function MuteNow(on)
    HookHighlight()
    local scan={}
    for index=1,40 do scan[#scan+1]=_G["CompactRaidFrame"..index] end
    for group=1,8 do for index=1,5 do scan[#scan+1]=_G["CompactRaidGroup"..group.."Member"..index] end end
    for index=1,5 do scan[#scan+1]=_G["CompactPartyFrameMember"..index] end
    for _,frame in ipairs(scan) do pcall(Mute,frame) end
    if not on then
        for highlight in pairs(muted) do pcall(highlight.SetAlpha,highlight,1) end
        wipe(muted)
    end
end

-- Duel lease returned: the original hand-back, unchanged.
function Native:ReturnHost(held,key,intent)
    held.frame:SetParent(held.parent)
    RestorePoints(held.frame,held.points)
    local frame,points,was=held.frame,held.points,held.duel
    if was then Trace("native %s returned at %s", key, Where(frame)) end
    -- The stock layout may run once more on its next frames.
    for _,delay in ipairs({0,0.2,1}) do
        C_Timer.After(delay,function()
            if self.leases[key] then return end
            RestorePoints(frame,points)
            if was and delay==1 then Trace("native %s after 1s at %s", key, Where(frame)) end
        end)
    end
    return self.intent==intent
end

function Native:Update(enabled)
    assert(not InCombatLockdown(),"BlitzFramesTwoForever: native frame handover requires out of combat")
    -- Battleground Targets Forever: in a duel the stock containers go to the
    -- hidden host (so nothing of theirs shows, other addons' pieces included);
    -- the fade also covers icons pinned to them from outside (MiniAuras).
    -- Returning them, only their anchors are put back: calling the stock
    -- layout from here tainted the stock unit frames, so it is never called.
    -- In a battleground they are faded in place instead (see the top).
    local duel=enabled and core.duelActive and module.Layout:SizeProfile()=="duel"
    local fade=enabled and not duel
    self:SetDuelFade(duel)
    local intent={};self.intent=intent
    local frames={{key="raid",frame=CompactRaidFrameContainer},
        {key="party",frame=PartyFrame or CompactPartyFrame}}
    for _,item in ipairs(frames) do
        local held=self.leases[item.key]
        if held and (not enabled or item.frame and item.frame~=held.frame
                or (held.fade and not fade) or (not held.fade and fade)) then
            self.leases[item.key]=nil
            if held.fade then FadeRelease(held)
            elseif not self:ReturnHost(held,item.key,intent) then return false end
            held=nil
        end
        if fade and item.frame and not held then
            self.leases[item.key]=FadeLease(item.frame)
        elseif duel and item.frame then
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
    -- Battleground fade: our own flag, so the duel fade above is left alone.
    local wasHidden=self.hidden
    self.hidden=fade and true or nil
    if module.SetGroupFramesHidden then
        if self.hidden then module.SetGroupFramesHidden(true)
        elseif wasHidden and not self.duelFaded then module.SetGroupFramesHidden(false) end
    end
    if self.hidden or wasHidden then MuteNow(self.hidden==true) end
    return true
end
