local _, core = ...
local Clock = {}
core.Clock = Clock

assert(type(issecretvalue)=="function" and type(GetTime)=="function",
    "BlitzFramesTwoBeta: native clock requires public-time APIs")
assert(C_DurationUtil and type(C_DurationUtil.CreateDuration)=="function"
    and type(C_DurationUtil.CreateDurationTextBinding)=="function"
    and C_StringUtil and type(C_StringUtil.CreateNumericRuleFormatter)=="function"
    and Enum and Enum.NumericRuleFormatRounding
    and Enum.NumericRuleFormatRounding.Up~=nil
    and C_Timer and type(C_Timer.NewTimer)=="function",
    "BlitzFramesTwoBeta: native duration text and cancellable timers are required")

local function PublicTime(value)
    return not issecretvalue(value) and type(value)=="number"
        and value==value and math.abs(value)<math.huge
end

local formatter
local function SecondsFormatter()
    if not formatter then
        local nextFormatter=C_StringUtil.CreateNumericRuleFormatter()
        nextFormatter:AddBreakpoint({threshold=0,step=1,
            rounding=Enum.NumericRuleFormatRounding.Up,format="%d"})
        formatter=nextFormatter
    end
    return formatter
end

local Countdown={}
Countdown.__index=Countdown

local function UpdateCountdown(self)
    -- Clear releases this font to authored presentation. An inactive binding
    -- must not repaint it when the host later becomes visible.
    if not self.active then return end
    local revision=self.revision
    local visible=self.host:IsVisible()
    if self.revision~=revision or not self.active then return end
    assert(not issecretvalue(visible) and type(visible)=="boolean",
        "BlitzFramesTwoBeta: countdown visibility requires an owned ordinary host")
    self.binding:SetEnabled(visible)
    if self.revision~=revision or not self.active then return end
    self.binding:UpdateFontString()
end

function Clock:NewCountdown(fontString,visibilityHost)
    local duration=C_DurationUtil.CreateDuration()
    assert(type(duration.SetTimeFromEnd)=="function" and type(duration.Reset)=="function",
        "BlitzFramesTwoBeta: native duration methods are required")
    local binding=C_DurationUtil.CreateDurationTextBinding()
    for _,method in ipairs({"SetEnabled","SetFormatter","SetFontString","SetDuration",
        "SetExpiredText","SetZeroDurationText","SetUpdateInterval","UpdateFontString"}) do
        assert(type(binding[method])=="function",
            "BlitzFramesTwoBeta: native duration binding requires "..method)
    end
    binding:SetEnabled(false)
    binding:SetFormatter(SecondsFormatter())
    binding:SetExpiredText("")
    binding:SetZeroDurationText("")
    binding:SetUpdateInterval(.05)
    binding:SetFontString(fontString)
    binding:SetDuration(duration)
    local owner=setmetatable({binding=binding,duration=duration,host=visibilityHost,
        active=false,revision=0},Countdown)
    visibilityHost:HookScript("OnHide",function() binding:SetEnabled(false) end)
    visibilityHost:HookScript("OnShow",function()
        local revision=owner.revision
        UpdateCountdown(owner)

    end)
    return owner
end

function Countdown:Start(expiresAt,seconds)
    assert(PublicTime(expiresAt) and PublicTime(seconds) and seconds>0,
        "BlitzFramesTwoBeta: countdown requires a public deadline and positive duration")
    if self.active and self.expiresAt==expiresAt and self.seconds==seconds then return end
    self.revision=self.revision+1
    local revision=self.revision
    self.active,self.expiresAt,self.seconds=false,nil,nil
    do (function()
        self.binding:SetEnabled(false)
        if self.revision~=revision then return end
        self.duration:SetTimeFromEnd(expiresAt,seconds)
        if self.revision~=revision then return end
        self.binding:SetDuration(self.duration)
        if self.revision~=revision then return end
        self.active=true
        UpdateCountdown(self)
    end)() end

    if self.revision==revision then self.expiresAt,self.seconds=expiresAt,seconds end
end

function Countdown:Clear()
    self.revision=self.revision+1
    local revision=self.revision
    self.active,self.expiresAt,self.seconds=false,nil,nil
    self.binding:SetEnabled(false)
    if self.revision~=revision then return end
    self.duration:Reset()
    if self.revision~=revision then return end
    self.binding:UpdateFontString()
end

local Deadline={}
Deadline.__index=Deadline

function Clock:NewDeadline(callback)
    assert(type(callback)=="function","BlitzFramesTwoBeta: deadline requires its owner callback")
    return setmetatable({callback=callback,serial=0},Deadline)
end

function Deadline:Cancel()
    local timer=self.timer
    self.serial=self.serial+1
    self.timer,self.epoch=nil,nil
    if timer then timer:Cancel() end
end

function Deadline:Arm(expiresAt,epoch)
    assert(PublicTime(expiresAt) and not issecretvalue(epoch) and epoch~=nil,
        "BlitzFramesTwoBeta: deadline requires public time and an owner epoch")
    self:Cancel()
    local serial=self.serial
    self.epoch=epoch
    local timer = C_Timer.NewTimer(math.max(0,expiresAt-GetTime()), function()
        if self.serial~=serial then return end
        self.timer,self.epoch=nil,nil
        self.serial=self.serial+1
        self.callback(epoch)
    end)

    if not timer or type(timer.Cancel)~="function" then
        self.serial=self.serial+1
        self.epoch=nil
        error("BlitzFramesTwoBeta: native timer must support cancellation",2)
    end
    self.timer=timer
end