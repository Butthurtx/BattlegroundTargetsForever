-- Battleground Targets Forever: Blizzard's raid/party containers step aside
-- while our raid frames are mounted, WITHOUT ever being reparented or laid
-- out by addon code. Moving them (SetParent) fires their OnShow/OnHide, and
-- calling their layout functions re-installs their OnEvent/OnUpdate scripts,
-- all under this addon's taint: every later health/range update of theirs
-- then ran tainted and threw on secret values until /reload.
--
-- Instead (C methods only, no Blizzard Lua runs from here):
--   * alpha 0 on the containers and members (Showcase's SetGroupFramesHidden,
--     which also keeps them faded when the game lifts an alpha);
--   * the containers drop to the BACKGROUND strata, so our own frames
--     (MEDIUM) always win the mouse where the two overlap;
--   * an addon-owned shield on top of each container eats clicks and
--     mouseover, so the invisible secure buttons can't be clicked by mistake.
-- Mount and unmount run out of combat only (Runtime asserts it).
local _,core=...
local module=core.modules.raidframes
local Native={leases={}}
module.NativeFrames=Native

-- Blizzard frames now keep running while hidden; the old "Performance Mode"
-- (park them in a hidden host) is gone. Kept so saved settings still load.
function Native:PerformanceMode() return false end
function Native:NeedsReload() return false end

local function Shield(frame)
    local shield=CreateFrame("Frame",nil,UIParent)
    shield:SetFrameStrata("BACKGROUND")
    shield:SetFrameLevel(9000)
    shield:EnableMouse(true)
    shield:SetAllPoints(frame)
    shield:Hide()
    return shield
end

local function Lease(frame)
    local ok,strata=pcall(frame.GetFrameStrata,frame)
    if not ok or issecretvalue(strata) or type(strata)~="string" then strata=nil end
    local held={frame=frame,strata=strata}
    pcall(frame.SetFrameStrata,frame,"BACKGROUND")
    held.shield=Shield(frame)
    held.shield:Show()
    return held
end

local function Release(held)
    if held.shield then held.shield:Hide() held.shield:ClearAllPoints() end
    if held.strata then pcall(held.frame.SetFrameStrata,held.frame,held.strata) end
end

local function Fade(on)
    if module.SetGroupFramesHidden then module.SetGroupFramesHidden(on) end
end

-- Kept for callers: the duel fade is now the general fade.
function Native:SetDuelFade(on)
    self.duelFaded=on and true or nil
end

function Native:Update(enabled)
    assert(not InCombatLockdown(),"BlitzFramesTwoForever: native frame handover requires out of combat")
    local duel=enabled and core.duelActive and module.Layout:SizeProfile()=="duel"
    self:SetDuelFade(duel)
    local frames={{key="raid",frame=CompactRaidFrameContainer},
        {key="party",frame=PartyFrame},
        {key="compactParty",frame=CompactPartyFrame}}
    for _,item in ipairs(frames) do
        local held=self.leases[item.key]
        if held and (not enabled or held.frame~=item.frame) then
            self.leases[item.key]=nil
            Release(held)
            held=nil
        end
        if enabled and type(item.frame)=="table" and not held then
            self.leases[item.key]=Lease(item.frame)
        end
    end
    self.hidden=enabled and true or nil
    Fade(self.hidden==true)
    return true
end
