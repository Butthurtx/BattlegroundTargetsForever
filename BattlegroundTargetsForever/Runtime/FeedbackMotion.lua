-- Finite interaction feedback. Presets describe controls, not combat state.
-- Inputs remain fixed; only an explicitly supplied ordinary visual host scales.
local _, core = ...
local Feedback = {
    COMBAT = {grow=0, shrink=0, clickGrow=0, clickShrink=0, glowIn=0, glowOut=0},
    NONCOMBAT = {grow=.040, shrink=.060, clickGrow=.040, clickShrink=.060, glowIn=.050, glowOut=.050},
    rest=1, hover=1.02, pressed=.98, brightness=.88,
    hoverHighlight=.32, hoverGlow=.62, glowRest=.05,
}
core.FeedbackMotion = Feedback

local function Moving(state)
    return state.at or state.look.at
end

-- A subscribed UI input lifetime may withdraw while a finite job runs.
-- Revocation resets owned presentation; it never selects another backend.
local function Current(state)
    if state.current==nil then return true end
    local current=state.current()
    assert(not issecretvalue(current)and type(current)=="boolean",
        "BlitzFramesTwo: public feedback admission required")
    return current
end

-- Admission can invoke native/owner callbacks. A stale result cannot
-- revoke or continue a successor installed during that callback.
function Feedback:Admit(state,revision)
    if revision~=state.revision then return false end
    local current=Current(state)
    if revision~=state.revision then return false end
    if not current then state.revoke();return false end
    return true
end

local function Paint(state,cleanup)
    local revision=state.revision
    if not cleanup and not Feedback:Admit(state,revision)then return end
    state.initialPainted=true
    -- Publish before native calls: a nested reset/retarget owns the successor.
    if state.painted~=state.value then
        state.painted=state.value
        state.host:SetScale(state.value)
    end
    if revision==state.revision then
        if not cleanup and not Feedback:Admit(state,revision)then return end
        if revision==state.revision then state.paint(cleanup)end
    end
end

local function Arm(state)
    if Moving(state)and state.host:IsVisible()then
        local revision=state.revision
        if Feedback:Admit(state,revision)then state.host:SetScript("OnUpdate",state.update)end
    end
end

function Feedback:New(host,preset,paint)
    assert(preset==self.COMBAT or preset==self.NONCOMBAT,
        "BlitzFramesTwo: explicit feedback preset required")
    local highlight,glow=self.hoverHighlight*self.glowRest,self.hoverGlow*self.glowRest
    local state={host=host,preset=preset,paint=paint,revision=0,
        hoverScale=self.hover,value=1,from=1,target=1,painted=1,hovered=false,pressed=false,brightness=1,
        look={highlight=highlight,glow=glow,targetHighlight=highlight,targetGlow=glow}}
    state.update=function()
        -- A native error propagates and leaves no automatic retry job.
        host:SetScript("OnUpdate",nil)
        local revision=state.revision
        if not Feedback:Admit(state,revision)then return end
        local now=GetTime()
        if state.at then
            local p=math.max(0,math.min(1,(now-state.at)/state.duration))
            state.value=p==1 and state.target or state.from+(state.target-state.from)*p
            if p==1 then state.at=nil end
        end
        local look=state.look
        if look.at then
            local p=math.max(0,math.min(1,(now-look.at)/look.duration))
            local eased=look.exiting and 1-(1-p)^3 or p
            look.highlight=p==1 and look.targetHighlight
                or look.fromHighlight+(look.targetHighlight-look.fromHighlight)*eased
            look.glow=p==1 and look.targetGlow or look.fromGlow+(look.targetGlow-look.fromGlow)*eased
            if p==1 then look.at=nil end
        end
        Paint(state)
        if revision==state.revision then Arm(state) end
    end
    host:HookScript("OnHide",function() self:Reset(state) end)
    return state
end

function Feedback:Set(state,hovered,pressed)
    hovered,pressed=hovered==true,pressed==true
    local target=pressed and self.pressed or hovered and state.hoverScale or self.rest
    local strength=(hovered or pressed) and 1 or self.glowRest
    local highlight,glow=self.hoverHighlight*strength,self.hoverGlow*strength
    local brightness=pressed and self.brightness or 1
    local look=state.look
    local leaving=state.hovered and not hovered
    state.hovered=hovered
    if state.target==target and look.targetHighlight==highlight
        and look.targetGlow==glow and state.brightness==brightness then
        if not state.initialPainted then Paint(state)end
        return
    end
    -- Leaving can clear a held mouse press; keyboard down/up without
    -- hover still uses the click contract.
    local click=state.pressed~=pressed and not leaving
    state.hovered,state.pressed,state.brightness=hovered,pressed,brightness
    state.revision=state.revision+1
    state.host:SetScript("OnUpdate",nil)
    local revision,now=state.revision,GetTime()
    if state.target~=target then
        local preset=state.preset
        local duration
        if click then duration=target>state.painted and preset.clickGrow or preset.clickShrink
        else duration=target>state.painted and preset.grow or preset.shrink end
        state.from,state.value,state.target,state.duration=state.painted,state.painted,target,duration
        if duration>0 and state.value~=target and state.host:IsVisible() then state.at=now
        else state.value,state.at=target,nil end
    end
    if look.targetHighlight~=highlight or look.targetGlow~=glow then
        look.fromHighlight,look.fromGlow=look.highlight,look.glow
        look.targetHighlight,look.targetGlow=highlight,glow
        look.exiting=not hovered and not pressed
        look.duration=look.exiting and state.preset.glowOut or state.preset.glowIn
        if look.duration>0 and state.host:IsVisible() then look.at=now
        else look.highlight,look.glow,look.at=highlight,glow,nil end
    end
    Paint(state)
    if revision==state.revision then Arm(state) end
end

-- Configuration belongs to this control; Reset retains it. No second animator.
function Feedback:SetHoverScale(state,scale)
    assert(not issecretvalue(scale)and type(scale)=="number"and scale==scale
        and scale>=1 and scale<=3,"BlitzFramesTwo: public hover scale in range1-3 required")
    if state.hoverScale==scale then return end
    state.hoverScale=scale
    self:Set(state,state.hovered,state.pressed)
end

function Feedback:Refresh(state)
    Paint(state)
end

function Feedback:Reset(state)
    state.revision=state.revision+1
    state.host:SetScript("OnUpdate",nil)
    state.value,state.from,state.target,state.at=1,1,1,nil
    state.hovered,state.pressed,state.brightness=false,false,1
    local look=state.look
    look.highlight,look.glow=self.hoverHighlight*self.glowRest,self.hoverGlow*self.glowRest
    look.targetHighlight,look.targetGlow,look.at=look.highlight,look.glow,nil
    Paint(state,true)
end

-- A masked black overlay darkens native unit content without reading its
-- secret colour/alpha or changing range/selection/status ownership.
function Feedback:CreateShade(parent,anchor,maskPath,level)
    local frame=CreateFrame("Frame",nil,parent)
    frame:EnableMouse(false) frame:SetFrameLevel(level) frame:SetAllPoints(anchor)
    local shade=frame:CreateTexture(nil,"OVERLAY")
    shade:SetAllPoints(anchor) shade:SetColorTexture(0,0,0,1)
    shade:SetSnapToPixelGrid(false) shade:SetTexelSnappingBias(0)
    local mask=frame:CreateMaskTexture()
    mask:SetTexture(maskPath,"CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(anchor) mask:SetSnapToPixelGrid(false) mask:SetTexelSnappingBias(0)
    shade:AddMaskTexture(mask) frame:SetAlpha(0)
    return frame,mask
end
