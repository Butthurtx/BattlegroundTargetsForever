local _, core = ...
local UI,Settings=core.facade.UI,core.facade.Settings
local active,events
local sizers,sizeControls={},{}
local Stop,ApplyValue

local function Number(value)
    assert(not issecretvalue(value) and type(value)=="number" and value==value
        and value~=math.huge and value~=-math.huge,
        "BlitzFramesTwo Beta: invalid Test Mode size number")
    return value
end
local function Source(read)
    local width,height,key=read()
    width,height=Number(width),Number(height)
    assert(not issecretvalue(key) and type(key)=="string" and key~="",
        "BlitzFramesTwo Beta: invalid Test Mode size source")
    return width,height,key
end
local function Screen()
    return Number(UIParent:GetEffectiveScale()),Number(UIParent:GetWidth()),Number(UIParent:GetHeight())
end
local function ReadSize(read)
    local width,height,key=Source(read)
    if active and key==active.key and Settings:GetActiveProfile()==active.profile then
        return active.expectedWidth,active.expectedHeight,key
    end
    return width,height,key
end
local function RefreshSizeControls()
    for _,slider in ipairs(sizeControls) do
        if core.IsUIPageActive(slider)then slider:_refreshOptionValue()end
    end
end
local function SameSource(drag)
    local width,height,key=Source(drag.sizer.spec.read)
    return Settings:GetActiveProfile()==drag.profile and key==drag.key
        and width==drag.baseWidth and height==drag.baseHeight
end
local function SameScreen(owner)
    local scale,width,height=Screen()
    return scale==owner.scale and width==owner.screenWidth and height==owner.screenHeight
end
local function Valid(drag)
    local s=drag.sizer
    return s.enabled and s.root:IsVisible() and s.anchor and s.anchor:IsVisible()
        and core.IsUIPageActive(drag.input)
        and core.IsSuiteTestWanted() and not InCombatLockdown()
        and SameSource(drag) and SameScreen(drag)
end
local function CancelValue(slider)
    local pending=slider._testPendingValue
    slider._testPendingValue=nil
    if pending then pending.timer:Cancel() end
end
local function CancelDetail(drag)
    drag.detailToken=nil
    local timer=drag.detailTimer
    drag.detailTimer=nil
    if timer then timer:Cancel() end
end
local function Retire(drag)
    active=nil
    drag.input._testResizeDown=nil
    CancelDetail(drag)
    events:UnregisterAllEvents()
end
local function Invoke(slider,callback,...)
    local result=callback(...)
    return result
end
local function FindSizer(key)
    for _,sizer in ipairs(sizers) do
        if sizer.enabled then
            local _,_,source=Source(sizer.spec.read)
            if source==key then return sizer end
        end
    end
end
local function Detail(drag)
    drag.previewed=true
    drag.sizer.spec.preview(drag.expectedWidth,drag.expectedHeight,true)
    if active~=drag then return end
    drag.lastDetailAt=Number(GetTime())
    drag.sizer:Refresh()
end
local function QueueDetail(drag)
    if drag.detailToken then return end
    local token={}
    drag.detailToken=token
    local delay=math.max(0,drag.lastDetailAt+1/30-Number(GetTime()))
    drag.detailTimer=C_Timer.NewTimer(delay,function()
        if active~=drag or drag.detailToken~=token then return end
        drag.detailToken,drag.detailTimer=nil,nil
        Invoke(drag.input,function()
            if not Valid(drag) then Stop(false) return end
            Detail(drag)
        end)
    end)
end
ApplyValue=function(drag,value)
    if not Valid(drag) then Stop(false) return end
    local width,height=drag.expectedWidth,drag.expectedHeight
    if drag.input._testDimension=="width" then width=value else height=value end
    if width==drag.expectedWidth and height==drag.expectedHeight then return end
    drag.expectedWidth,drag.expectedHeight=width,height
    local now=Number(GetTime())
    if now-drag.lastDetailAt>=1/30 then
        CancelDetail(drag)
        Detail(drag)
    else
        drag.previewed=true
        drag.sizer.spec.preview(width,height,false)
        if active~=drag then return end
        QueueDetail(drag)
        drag.sizer:Refresh()
    end
    RefreshSizeControls()
end
local function Rounded(slider,value)
    value=Number(value)
    return math.max(slider._testMinimum,math.min(slider._testMaximum,
        math.floor(value/slider._testStep+.5)*slider._testStep))
end
Stop=function(save)
    local drag=active
    if not drag then return end
    -- A native release samples the final input; interruptions retain the preview.
    if save and not InCombatLockdown()then
        ApplyValue(drag,Rounded(drag.input,drag.input:GetValue()))
    end
    if active~=drag then return end
    Retire(drag)
    if drag.previewed then
        local commit=SameSource(drag)and(drag.expectedWidth~=drag.baseWidth or drag.expectedHeight~=drag.baseHeight)
        if commit then drag.sizer.spec.write(drag.expectedWidth,drag.expectedHeight)end
        drag.sizer.spec.finish(commit)
        drag.sizer:Refresh()
    end
    RefreshSizeControls()
end
core.StopUITestResize=Stop

local function Start(sizer,slider,current)
    if active or not sizer.enabled or not sizer.root:IsVisible() or not sizer.anchor
        or not sizer.anchor:IsVisible() or not core.IsSuiteTestWanted() or InCombatLockdown() then return end
    local width,height,key=Source(sizer.spec.read)
    local scale,screenWidth,screenHeight=Screen()
    if not current()then return end
    assert(scale>0,"BlitzFramesTwo Beta: invalid Test Mode UI scale")
    if not events then
        events=CreateFrame("Frame")
        events:SetScript("OnEvent",function()
            if active then Invoke(active.input,Stop,false) end
        end)
    end
    if not current()then return end
    active={sizer=sizer,input=slider,profile=Settings:GetActiveProfile(),key=key,
        baseWidth=width,baseHeight=height,expectedWidth=width,expectedHeight=height,
        scale=scale,screenWidth=screenWidth,screenHeight=screenHeight,lastDetailAt=Number(GetTime())-1}
    for _,event in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_ENTERING_WORLD","UI_SCALE_CHANGED","DISPLAY_SIZE_CHANGED","GROUP_ROSTER_UPDATE"}) do
        events:RegisterEvent(event)
        if not current()then Stop(false)return end
    end
end
local function PendingCurrent(slider,pending)
    local width,height,key=Source(slider._testSizeRead)
    return core.IsUIPageActive(slider)and slider:IsEnabled()and SameScreen(pending)
        and Settings:GetActiveProfile()==pending.profile and key==pending.key
        and width==pending.width and height==pending.height
end
local function DirectValue(slider,pending)
    if not PendingCurrent(slider,pending) then return end
    local width,height=pending.width,pending.height
    if slider._testDimension=="width" then width=pending.value else height=pending.value end
    slider._testSizeWrite(width,height)
end
local function FlushValue(slider)
    local pending=slider._testPendingValue
    if not pending then return end
    CancelValue(slider)
    if active and active.input==slider then
        if PendingCurrent(slider,pending) then ApplyValue(active,pending.value) end
    else DirectValue(slider,pending) end
end
local function QueueValue(slider,value)
    local pending=slider._testPendingValue
    if pending then
        if PendingCurrent(slider,pending) then pending.value=value return end
        CancelValue(slider)
    end
    local width,height,key=Source(slider._testSizeRead)
    local scale,screenWidth,screenHeight=Screen()
    pending={value=value,width=width,height=height,key=key,profile=Settings:GetActiveProfile(),
        scale=scale,screenWidth=screenWidth,screenHeight=screenHeight}
    slider._testPendingValue=pending
    pending.timer=C_Timer.NewTimer(0,function()
        if slider._testPendingValue~=pending then return end
        slider._testPendingValue=nil
        Invoke(slider,function() DirectValue(slider,pending) end)
    end)
end

function UI:TestSizeSlider(page,label,read,write,field,minimum,maximum,step)
    assert(self==UI and type(read)=="function" and type(write)=="function"
        and (field=="width" or field=="height") and Number(step)>0,
        "BlitzFramesTwo Beta: invalid Test Mode size slider")
    local slider=core.BuildUISlider(page,label,minimum,maximum,step)
    slider._testDimension,slider._testSizeRead,slider._testSizeWrite=field,read,write
    slider._testMinimum,slider._testMaximum,slider._testStep=Number(minimum),Number(maximum),step
    local function Refresh(self)
        if active and not SameSource(active) then Stop(false) end
        local width,height=ReadSize(read)
        local value=field=="width" and width or height
        local pending=self._testPendingValue
        if pending then
            if PendingCurrent(self,pending) then value=pending.value else CancelValue(self) end
        end
        self._initializing=true
        self:SetValue(value) self._updateFill()
        core.UpdateUISliderReadout(self,value)
        self._initializing=nil
    end
    slider:SetScript("OnValueChanged",function(self,value)
        local epoch=self._optionEpoch
        local function Current()return core.IsUIOptionInputCurrent(self,epoch)end
        if self._initializing or not Current()then return end
        Invoke(self,function()
            value=Rounded(self,value)
            core.UpdateUISliderReadout(self,value)
            if not Current()then return end
            self._updateFill()
            if not Current()then return end
            local width,height,key=ReadSize(read)
            if not Current()then return end
            if value==(field=="width" and width or height) then
                CancelValue(self)
                return
            end
            if active and (active.input~=self or active.key~=key) then Stop(false) end
            if active and active.input==self then ApplyValue(active,value)
            elseif self._testResizeDown then
                local pending={value=value,width=width,height=height,key=key,profile=Settings:GetActiveProfile()}
                pending.scale,pending.screenWidth,pending.screenHeight=Screen()
                DirectValue(self,pending)
            else QueueValue(self,value) end
        end)
    end)
    slider:HookScript("OnMouseDown",function(_,button)
        if button~="LeftButton" then return end
        local epoch=slider._optionEpoch
        local function Current()return core.IsUIOptionInputCurrent(slider,epoch)end
        Invoke(slider,function()
            if not slider:IsEnabled()or not Current()then return end
            local pending=slider._testPendingValue
            if pending and not PendingCurrent(slider,pending) then
                CancelValue(slider)
                slider:_refreshOptionValue()
                return
            end
            if not Current()then return end
            slider._testResizeDown=true
            if active and active.input~=slider then Stop(false) end
            if not Current()then return end
            local _,_,key=Source(read)
            if not Current()then return end
            local sizer=FindSizer(key)
            if not Current()then return end
            if sizer then Start(sizer,slider,Current) end
            if Current()then FlushValue(slider)end
        end)
    end)
    slider:HookScript("OnMouseUp",function(_,button)
        if button~="LeftButton" then return end
        Invoke(slider,function()
            FlushValue(slider)
            if active and active.input==slider then Stop(true) end
            slider._testResizeDown=nil
        end)
    end)
    local function Cancel()
        Invoke(slider,function()
            CancelValue(slider)
            slider._testResizeDown=nil
            if active and active.input==slider then Stop(false) end
        end)
    end
    slider:HookScript("OnHide",Cancel)
    slider:HookScript("OnDisable",Cancel)
    UI:OnDeactivate(slider,Cancel)
    sizeControls[#sizeControls+1]=slider
    core.RegisterUIValueControl(slider,function(self) Invoke(self,Refresh,self) end)
    Invoke(slider,Refresh,slider)
    return slider
end

function UI:TestGroupSizer(spec)
    assert(self==UI and type(spec)=="table" and spec.slidersOnly==true
        and type(spec.read)=="function" and type(spec.write)=="function"
        and type(spec.preview)=="function" and type(spec.finish)=="function",
        "BlitzFramesTwo Beta: invalid Test Mode slider sizer")
    local root=CreateFrame("Frame",nil,UIParent)
    root:SetFrameStrata("FULLSCREEN") root:EnableMouse(false) root:Hide()
    root:SetSize(1,1)
    local sizer={root=root,spec=spec,enabled=false}
    sizers[#sizers+1]=sizer
    root:HookScript("OnHide",function()
        if active and active.sizer==sizer then Invoke(active.input,Stop,false) end
    end)
    function sizer:Refresh(anchor)
        if anchor and anchor~=self.anchor then
            self.anchor=anchor
            self.root:ClearAllPoints() self.root:SetPoint("TOPLEFT",anchor,"TOPLEFT",0,0)
        end
        local width,height=ReadSize(self.spec.read)
        self.width,self.height=width,height
    end
    function sizer:SetActive(on,anchor)
        self.enabled=on==true
        if not self.enabled and active and active.sizer==self then Invoke(active.input,Stop,false) end
        if self.enabled then self:Refresh(anchor) end
        self.root:SetShown(self.enabled)
    end
    return sizer
end