local _, private = ...
local UI, Settings, Locale = private.facade.UI, private.facade.Settings, private.facade.Locale
local active, openWheel, openIntent -- One visible popup/input owner.
local ROOT = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\"
local ROWS, ROW_HEIGHT, MID = 9, 42, 5
local Scene=assert(private.MenuScene,"BlitzFramesTwo Beta: media menu scenes required")
local function Bind(parent,frame)
    Scene:Bind(Scene:Of(parent),frame)
    frame._uiInputGate=parent._uiInputGate
    return frame
end
local function InputOpeningCurrent(wheel,opening)
    if not opening or not wheel.chromeReady or opening~=wheel.opening then return false end
    local header=wheel.header
    local current=private.IsUIOptionInputCurrent(header,opening.headerEpoch)
    return current and wheel.chromeReady and opening==wheel.opening
        and opening.headerEpoch==header._optionEpoch
end

local function Wrap(wheel, index)
    return (index - 1) % #wheel.list + 1
end

local function Wake(wheel, opening)
    local now = GetTime()
    if wheel.opening ~= opening or not opening or not opening.active
       or openIntent ~= opening or openWheel ~= wheel or opening.db ~= private.db then return end
    active = wheel
    wheel.lastTime = now
    private.WakeDriver("core.gui.media")
end

local function AcceptedDesired(wheel)
    local attempt = wheel.mediaAdmission
    if attempt then
        if attempt.receipt.accepted then return attempt.value end
        return attempt.expectedValue
    end
    return wheel.applied
end

local function Apply(wheel, name, current, intent)
    if not current() then return false end
    local opening = wheel.opening
    local attempt = { value=name, expectedValue=AcceptedDesired(wheel), receipt={} }
    wheel.mediaAdmission = attempt
    local accepted, reason = Settings:WriteMediaPreview(wheel.path, name,
        attempt.expectedValue, opening.profile, opening.db, attempt.receipt, opening, intent)
    if not current() then return false end
    if not accepted then
        assert(reason == "input_changed", "BlitzFramesTwo Beta: invalid media queue receipt")
        return false
    end
    -- Last accepted desired choice; it need not be published yet.
    wheel.applied=name
    if wheel.mediaAdmission == attempt then wheel.mediaAdmission = nil end
    return true
end

local function OpeningCurrent(wheel, opening)
    local function Same()
        return opening ~= nil and opening.active and wheel.opening == opening
            and openIntent == opening and openWheel == wheel
            and private.db == opening.db and wheel.profile == opening.profile
    end
    if not Same() then return false end
    local visible = wheel:IsVisible()
    if not visible or not Same() then return false end
    local profile = Settings:GetActiveProfile()
    return Same() and profile == opening.profile
end

local function VisibleOpeningCurrent(wheel, opening)
    local function Same()
        return opening ~= nil and opening.active and wheel.opening == opening
            and openIntent == opening and openWheel == wheel
    end
    if not Same() then return false end
    local shown = wheel:IsShown()
    return shown and Same()
end

local function Call(current, callback, ...)
    if not current() then return false end
    callback(...)
    return current()
end

local function SampleCurrent(wheel, sample)
    local row = sample.row
    local function Same()
        return row.sampleOwner == sample and row.text == sample.label
            and row.item == sample.item and wheel.mediaKind == sample.kind
            and wheel.list[sample.item] == sample.name
    end
    if not Same() or not OpeningCurrent(wheel, sample.opening) then return false end
    return Same()
end

local function ChoiceCurrent(wheel, choice, sample)
    local function Same()
        return choice ~= nil and wheel.choice == choice and wheel.selected == choice.index
            and wheel.list[choice.index] == choice.name
            and sample ~= nil and wheel.rows[MID].sampleOwner == sample
            and sample.item == choice.index and sample.name == choice.name
    end
    if not Same() or not SampleCurrent(wheel, sample) then return false end
    return Same()
end

local function SetConfirmEnabled(wheel, enabled, current)
    local previous=wheel.confirmPoseRequest
    if not current() or wheel.confirmPoseRequest~=previous then return false end
    local opening = wheel.opening
    local press=wheel.press
    if not enabled and press and press.opening==opening and press.kind=="confirm" then
        press.consumed=true
        wheel.press=nil
    end
    if wheel.confirmPoseOpening == opening and wheel.confirmEnabled == enabled
       and (not previous or not previous.inFlight) then return true end
    local request={inFlight=true}
    wheel.confirmPoseRequest=request
    local function OwnsPose()
        return wheel.confirmPoseRequest==request and current() and wheel.confirmPoseRequest==request
    end
    if not Call(OwnsPose, wheel.confirm.SetEnabled, wheel.confirm, enabled) then return false end
    if not Call(OwnsPose, wheel.confirm.SetAlpha, wheel.confirm, enabled and 1 or 0.35) then return false end
    local over=wheel.confirm:IsMouseOver()
    if not OwnsPose() then return false end
    local feedbackPress=wheel.press
    local function OwnsFeedback()
        return wheel.press==feedbackPress and OwnsPose() and wheel.press==feedbackPress
    end
    wheel.confirm:PaintFeedback(enabled and over,
        enabled and feedbackPress~=nil and feedbackPress.kind=="confirm",OwnsFeedback,opening)
    if not OwnsPose() then return false end
    wheel.confirmPoseOpening, wheel.confirmEnabled = opening, enabled
    request.inFlight=false
    return true
end

local function CanConfirm(wheel, receipt)
    local function Same()
        return wheel.chromeReady and receipt ~= nil and wheel.choiceReceipt == receipt
            and receipt.sample.available == true and wheel.applied == receipt.choice.name
            and wheel.confirmEnabled == true and wheel.confirmPoseOpening == wheel.opening
    end
    if not Same() or not ChoiceCurrent(wheel, receipt.choice, receipt.sample) then return false end
    return Same()
end

local function TryApplyCurrentChoice(wheel, paintCurrent)
    local choice, sample = wheel.choice, wheel.rows[MID].sampleOwner
    local function Current()
        return (not paintCurrent or paintCurrent()) and ChoiceCurrent(wheel, choice, sample)
            and (not paintCurrent or paintCurrent())
    end
    if not Current() then return end
    if sample.available ~= true then
        wheel.choiceReceipt = nil
        SetConfirmEnabled(wheel, false, Current)
        return
    end
    local receipt = wheel.choiceReceipt
    if not receipt or receipt.choice ~= choice or receipt.sample ~= sample then
        if not Apply(wheel, choice.name, Current, "preview") then
            if Current() then wheel:Hide() end
            return
        end
        if not Current() then return end
        wheel.choiceReceipt = { choice=choice, sample=sample }
    end
    SetConfirmEnabled(wheel, true, Current)
end

local QueueShownSamplePaint
local function PaintRows(wheel)
    local opening = wheel.opening
    if not OpeningCurrent(wheel, opening) then return end
    if wheel.paintedPosition == wheel.pos then return end
    local paint = {}
    wheel.paintOwner = paint
    local function Current()
        return wheel.paintOwner == paint and OpeningCurrent(wheel, opening)
            and wheel.paintOwner == paint
    end
    local selected = Wrap(wheel, math.floor(wheel.pos + 0.5))
    if selected ~= wheel.selected then
        wheel.selected = selected
        wheel.choice = { index=selected, name=wheel.list[selected] }
        wheel.choiceReceipt = nil
        if not SetConfirmEnabled(wheel, false, Current) then return end
        if not Call(Current, UI.PlaySound, UI, "SliderTick") then return end
    end
    for index = 1, ROWS do
        if not Current() then return end
        local row = wheel.rows[index]
        local raw = math.floor(wheel.pos + 0.5) + index - MID
        local offset = raw - wheel.pos
        local item = Wrap(wheel, raw)
        local chosen = item == selected
        local scale = math.max(0.35, 1.5 - 0.70 * offset * offset)
        if not Call(Current, row.SetScale, row, scale) then return end
        if not Call(Current, row.SetAlpha, row, math.max(0.12, 1 - 0.34 * offset * offset)) then return end
        if not Call(Current, row.ClearAllPoints, row) then return end
        if not Call(Current, row.SetPoint, row, "CENTER", wheel.barrel, "CENTER", 0, -offset * ROW_HEIGHT / scale) then return end
        row.item = item
        if row.paintedItem ~= item then
            row.pendingSample = nil
            local sample = { opening=opening, row=row, label=row.text,
                kind=wheel.mediaKind, item=item, name=wheel.list[item] }
            row.sampleOwner = sample
            local function CurrentSample()
                return Current() and SampleCurrent(wheel, sample) and Current()
            end
            local available, pending = private.PaintMediaSample(sample.label, sample.kind,
                sample.name, false, CurrentSample)
            if not Current() or not CurrentSample() then return end
            sample.available = available
            row.paintedItem = item
            if pending == "pending" then QueueShownSamplePaint(wheel, sample) end
        end
        if not Current() then return end
        if row.paintedSelection ~= chosen or row.paintedName ~= wheel.list[item] then
            if wheel.list[item] == "default" then
                if chosen then row.text:SetTextColor(1, 0.56, 0.44, 1)
                else row.text:SetTextColor(0.88, 0.42, 0.32, 1) end
            elseif chosen then row.text:SetTextColor(1, 0.90, 0.58, 1)
            else row.text:SetTextColor(1, 1, 1, 1) end
            if not Current() then return end
            row.paintedSelection, row.paintedName = chosen, wheel.list[item]
        end
    end
    if not Current() then return end
    wheel.paintedPosition = wheel.pos
    TryApplyCurrentChoice(wheel, Current)
end

local function Number(value)
    assert(not issecretvalue(value) and type(value)=="number" and value==value
        and value~=math.huge and value~=-math.huge,
        "BlitzFramesTwo Beta: invalid native media input number")
    return value
end
local function Invoke(wheel,callback,...)
    local result=callback(...)
    return result
end

QueueShownSamplePaint = function(wheel, sample)
    if not SampleCurrent(wheel, sample) then return end
    local row = sample.row
    local entry = { row=row, sample=sample }
    row.pendingSample = entry
    local token = wheel.samplePaintToken
    if token then
        token.entries[#token.entries+1] = entry
        return
    end
    token = { entries={entry} }
    local opening = sample.opening
    wheel.samplePaintToken = token
    C_Timer.After(0, function()
        -- A closed/replaced opening has no authority over this retained wheel.
        if wheel.samplePaintToken ~= token then return end
        Invoke(wheel, function()
            -- Retire before any fallible read/paint. This callback never retries.
            wheel.samplePaintToken = nil
            if not OpeningCurrent(wheel, opening) then return end
            for index = 1, #token.entries do
                local pending = token.entries[index]
                local row, sample = pending.row, pending.sample
                if not OpeningCurrent(wheel, opening) then return end
                if row.pendingSample == pending and row.paintedItem == sample.item
                   and SampleCurrent(wheel, sample) then
                    row.pendingSample = nil
                    local function Current() return SampleCurrent(wheel, sample) end
                    local available = private.PaintMediaSample(sample.label, sample.kind, sample.name, true, Current)
                    if not Current() then return end
                    sample.available = available
                    if row == wheel.rows[MID] then TryApplyCurrentChoice(wheel) end
                    if not Current() then return end
                end
            end
        end)
    end)
end

local function DragCurrent(wheel, opening, owner)
    return owner ~= nil and wheel.dragOwner == owner and wheel.dragging
        and OpeningCurrent(wheel, opening) and wheel.dragOwner == owner
end

local function RetireDrag(wheel, opening, owner)
    if wheel.opening == opening and wheel.dragOwner == owner then
        wheel.dragging, wheel.dragOwner = false, nil
        if active == wheel then active = nil end
    end
end

local function DragValue(wheel,value,opening,owner)
    if not DragCurrent(wheel, opening, owner) then return end
    value=Number(value)
    if not DragCurrent(wheel, opening, owner) then return end
    local distance=wheel.nativeAtPress-value
    wheel.dragMoved=math.max(wheel.dragMoved,math.abs(distance)*ROW_HEIGHT)
    wheel.pos=Wrap(wheel,wheel.dragStart+distance)
    PaintRows(wheel)
end

local function BeginDrag(wheel,opening,press)
    local function Current()
        return wheel.press == press and not press.consumed and OpeningCurrent(wheel, opening)
            and wheel.press == press and not press.consumed
    end
    if not Current() or wheel.dragging then return false end
    local pad=wheel.pad
    local _,cursor=GetCursorPosition()
    if not Current() then return false end
    cursor=Number(cursor)
    if not Current() then return false end
    local top=pad:GetTop()
    if not Current() then return false end
    top=Number(top)
    local scale=pad:GetEffectiveScale()
    if not Current() then return false end
    scale=Number(scale)
    local texture=pad:GetThumbTexture()
    if not Current() then return false end
    local thumb=texture:GetHeight()
    if not Current() then return false end
    thumb=Number(thumb)
    if not Current() then return false end
    assert(scale>0,"BlitzFramesTwo Beta: invalid media input scale")
    -- Native vertical Slider values increase downwards. The full native track
    -- extends beyond the viewport; its hit rectangle remains the visible pad.
    -- One press establishes a relative offset; no cursor/button watcher runs.
    wheel.nativeAtPress=(top-thumb/2-cursor/scale)/ROW_HEIGHT
    wheel.dragStart,wheel.dragMoved=wheel.pos,0
    wheel.dragging,wheel.lastWasDrag=true,false
    wheel.dragOwner=press
    if active==wheel then active=nil end
    return true
end

local function EndDrag(wheel,opening,owner)
    if not DragCurrent(wheel, opening, owner) then RetireDrag(wheel,opening,owner) return true end
    local value = wheel.pad:GetValue()
    if not DragCurrent(wheel, opening, owner) then RetireDrag(wheel,opening,owner) return true end
    DragValue(wheel,value,opening,owner)
    if not DragCurrent(wheel, opening, owner) then RetireDrag(wheel,opening,owner) return true end
    wheel.lastWasDrag=wheel.dragMoved>4
    wheel.dragging,wheel.dragOwner=false,nil
    wheel.target=Wrap(wheel,math.floor(wheel.pos+.5))
    Wake(wheel,opening)
    return wheel.lastWasDrag
end

-- @hot
local function MediaRun(ctx)
    local wheel = active
    if not wheel then return end
    local opening = wheel.opening
    if not OpeningCurrent(wheel, opening) then
        if active==wheel and wheel.opening==opening then active=nil end
        return
    end
    local now = GetTime()
    if not OpeningCurrent(wheel, opening) then return end
    local elapsed = now - wheel.lastTime
    wheel.lastTime = now
    if wheel.dragging then active=nil return end
    local distance=wheel.target-wheel.pos
    local count=#wheel.list
    if distance>count/2 then distance=distance-count
    elseif distance<-count/2 then distance=distance+count end
    wheel.pos=math.abs(distance)<.002 and wheel.target
        or Wrap(wheel,wheel.pos+distance*math.min(1,elapsed*14))
    PaintRows(wheel)
    if not OpeningCurrent(wheel, opening) then return end
    if wheel.pos~=wheel.target then ctx:StageNextFrame()
    else active=nil end
end

private.RegisterCoreDriver({
    id = "core.gui.media", kind = "consumer", reads = {}, writes = {},
    invalidateOn = {},debtKeys = {},
    run = function(ctx)
        local wheel=active
        if wheel then return Invoke(wheel,MediaRun,ctx) end
    end,
})

local function StyleSurface(wheel)
    wheel:SetBackdrop({ bgFile = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga",
        edgeFile = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\TooltipBorder.tga", edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    wheel:SetBackdropColor(0.11, 0.13, 0.15, 0.97)
    wheel:SetBackdropBorderColor(0.25, 0.25, 0.25, 0.80)
    local art = wheel:CreateTexture(nil, "BACKGROUND", nil, 0)
    art:SetTexture(ROOT .. "PanelBG_16x9_RGBA.tga")
    art:SetPoint("TOPLEFT", 3, -3)
    art:SetPoint("BOTTOMRIGHT", -3, 3)
    art:SetDesaturated(true)
    art:SetAlpha(0.22)
end

local function DimRegion(region, on, current, opening)
    if not current() then return false end
    if on then
        if region._mediaDimmed == nil then
            local alpha = region:GetAlpha()
            if not current() then return false end
            region._mediaDimmed = alpha
        end
        region._mediaDimOwner = opening
        if region.IsMouseEnabled then
            if region._mediaMouseEnabled == nil then
                local enabled = region:IsMouseEnabled()
                if not current() then return false end
                region._mediaMouseEnabled = enabled
            end
            if not Call(current, region.EnableMouse, region, false) then return false end
        end
        return Call(current, region.SetAlpha, region, 0)
    elseif region._mediaDimOwner == opening then
        local function OwnsRegion()
            return current() and region._mediaDimOwner == opening
        end
        if not Call(OwnsRegion, region.SetAlpha, region, region._mediaDimmed) then return current() end
        region._mediaDimmed = nil
        if region._mediaMouseEnabled ~= nil then
            if not Call(OwnsRegion, region.EnableMouse, region, region._mediaMouseEnabled) then return current() end
            region._mediaMouseEnabled = nil
        end
        region._mediaDimOwner = nil
    end
    return current()
end

local function Dim(header, on, current, opening)
    -- A newer opening may reenter any native setter; it owns the remaining pose.
    local seen = {}
    for _, region in pairs(header.dimRegions or {}) do
        if not seen[region] then
            seen[region] = true
            if not DimRegion(region, on, current, opening) then return false end
        end
    end
    if seen[header] then return current() end
    return DimRegion(header, on, current, opening)
end

local function BuildWheel(header,kind,path,constructionCurrent)
    assert(type(constructionCurrent)=="function","BlitzFramesTwo Beta: current media construction required")
    local wheel
    local result = (function()
    wheel=CreateFrame("Frame",nil,header:GetParent(),"BackdropTemplate")
    wheel:Hide();wheel._uiBranchInactive=true
    wheel.header,wheel.chromeReady=header,false
    local function PaintChrome(Current)
        if not Current()then return end
        wheel:SetAlpha(wheel.chromeReady and 1 or 0)
        if not Current()then return end
        wheel:EnableKeyboard(wheel.chromeReady)
        for _,control in ipairs({wheel,wheel.pad,wheel.footer,wheel.revert,wheel.confirm,wheel.blocker})do
            if not Current()then return end
            control:EnableMouse(wheel.chromeReady)
        end
    end
    wheel._menuEntry=private.NewMenuEntry(wheel,Scene:Of(header),function()end,false,{
        cold=function(Current)if Current()then wheel.chromeReady=false;PaintChrome(Current)end end,
        ready=function(Current)if Current()then wheel.chromeReady=true;PaintChrome(Current)end end,
        depart=function(Current)
            if not Current()then return end
            wheel.chromeReady=false
            private.SetUIBranchActive(wheel,false,Current)
            PaintChrome(Current)
        end,
        failed=function(Current,cause)if Current()then Invoke(wheel,function()error(cause,0)end)end end,
    })
    wheel:SetSize(380, ROWS * ROW_HEIGHT + 54)
    wheel:SetFrameStrata("FULLSCREEN_DIALOG")
    wheel:SetFrameLevel(100)
    wheel:SetFixedFrameLevel(true)
    wheel:EnableMouse(true)
    wheel:EnableMouseWheel(true)
    wheel:Hide()
    StyleSurface(wheel)
    wheel.mediaKind, wheel.path, wheel.rows = kind, path, {}
    local function Script(frame,event,callback)
        frame:SetScript(event,function(...) return Invoke(wheel,callback,...) end)
    end
    local function InputScript(frame,event,callback)
        Script(frame,event,function(...)
            local opening=wheel.opening
            if not InputOpeningCurrent(wheel,opening)then return end
            return callback(opening,...)
        end)
    end
    local barrel = Bind(wheel,CreateFrame("Frame",nil,wheel))
    barrel:SetPoint("TOP", 0, -10)
    barrel:SetSize(360, ROWS * ROW_HEIGHT)
    wheel.barrel = barrel
    local function Scroll(opening, _, delta)
        if not OpeningCurrent(wheel,opening) or wheel.dragging then return end
        delta=Number(delta)
        if not OpeningCurrent(wheel,opening) then return end
        wheel.target = Wrap(wheel, wheel.target - delta)
        Wake(wheel,opening)
    end
    local function Start(opening, _, button)
        if button and button ~= "LeftButton" then return end
        wheel.BeginPress("barrel",opening)
    end
    local function Stop(opening, self, button)
        local press=wheel.press
        if button and button ~= "LeftButton" then return end
        wheel.ReleasePress(self.item and self or nil,opening,press)
    end
    local function SelectRow(explicit,opening)
        if not OpeningCurrent(wheel,opening) then return end
        -- One unscaled input sheet spans the gaps between scaled rows. Use
        -- their geometry only for a click; a drag never selects/dismisses. A60.
        local _, cursor = GetCursorPosition()
        if not OpeningCurrent(wheel,opening) then return end
        cursor=Number(cursor)
        if not OpeningCurrent(wheel,opening) then return end
        local nearest, distance = explicit, nil
        for index = 1, ROWS do
            local row = wheel.rows[index]
            local over=false
            if not explicit then
                over=row:IsMouseOver()
                if not OpeningCurrent(wheel,opening) then return end
            end
            if over then
                local _, y = row:GetCenter()
                if not OpeningCurrent(wheel,opening) then return end
                y=Number(y)
                local scale=row:GetEffectiveScale()
                if not OpeningCurrent(wheel,opening) then return end
                scale=Number(scale)
                if not OpeningCurrent(wheel,opening) then return end
                local delta = math.abs(cursor - y * scale)
                if not distance or delta < distance then nearest, distance = row, delta end
            end
        end
        if nearest then
            if not OpeningCurrent(wheel,opening) then return end
            if nearest.item == wheel.selected then wheel:Hide()
            else wheel.target = nearest.item Wake(wheel,opening) end
        end
    end
    InputScript(wheel,"OnMouseWheel", Scroll)
    -- The native Slider is the sole barrel press/motion/release owner. Rows
    -- and their layout host never start a Lua-only drag behind that owner.
    barrel:EnableMouseWheel(false)
    barrel:EnableMouse(false)
    local pad = Bind(wheel,CreateFrame("Slider",nil,wheel))
    pad:SetOrientation("VERTICAL")
    pad:SetValueStep(0)
    pad:SetObeyStepOnDrag(false)
    pad:SetThumbTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga")
    local thumb=pad:GetThumbTexture()
    thumb:SetSize(1,1) thumb:SetAlpha(0)
    pad:SetFrameLevel(wheel:GetFrameLevel()+3)
    pad:EnableMouse(true) pad:EnableMouseWheel(true)
    local function LayoutInput()
        local scale=Number(pad:GetEffectiveScale())
        assert(scale>0,"BlitzFramesTwo Beta: invalid media input scale")
        local height=Number(UIParent:GetHeight())*Number(UIParent:GetEffectiveScale())/scale*2
        local visible=Number(wheel:GetHeight())-36
        assert(height>visible,"BlitzFramesTwo Beta: media input viewport is too small")
        pad:SetSize(wheel:GetWidth(),height)
        pad:ClearAllPoints()
        pad:SetPoint("CENTER",wheel,"TOP",0,-visible/2)
        local inset=(height-visible)/2
        pad:SetHitRectInsets(0,0,inset,inset)
        pad:SetMinMaxValues(0,(height-thumb:GetHeight())/ROW_HEIGHT)
    end
    InputScript(pad,"OnMouseDown",Start)
    InputScript(pad,"OnMouseUp",Stop)
    InputScript(pad,"OnMouseWheel",Scroll)
    InputScript(pad,"OnValueChanged",function(opening,_,value)
        local owner=wheel.dragOwner
        DragValue(wheel,value,opening,owner)
    end)
    wheel.LayoutInput=LayoutInput
    wheel.pad = pad
    for index = 1, ROWS do
        local row = Bind(barrel,CreateFrame("Button",nil,barrel))
        row:SetSize(360, ROW_HEIGHT)
        row:SetFrameLevel(wheel:GetFrameLevel() + 2)
        -- Dynamic sample text/font belong exclusively to PaintMediaSample.
        row.text=row:CreateFontString(nil,"OVERLAY")
        row.text:SetPoint("CENTER")
        -- Disable input after construction; scaled rows are visual hit geometry
        -- for a discrete click, while the unscaled Slider owns native input.
        row:EnableMouseWheel(false)
        row:EnableMouse(false)
        wheel.rows[index] = row
    end
    local footer = Bind(wheel,CreateFrame("Frame",nil,wheel))
    footer:SetPoint("BOTTOMLEFT", 0, 0)
    footer:SetPoint("BOTTOMRIGHT", 0, 0)
    footer:SetHeight(36)
    footer:SetFrameLevel(wheel:GetFrameLevel() + 4)
    footer:EnableMouse(true)
    wheel.footer = footer
    local function Finish(confirmed, feedback, opening, receipt, release)
        local function Current()
            return (not release or wheel.releasing==release) and VisibleOpeningCurrent(wheel,opening)
                and (not confirmed or CanConfirm(wheel,receipt))
                and VisibleOpeningCurrent(wheel,opening)
                and (not release or wheel.releasing==release)
        end
        if not Current() then return end
        if feedback then
            UI:PlaySound("ButtonClick")
            if not Current() then return end
        end
        if confirmed then
            -- Sound can replace the desired setting. Revalidate afterwards;
            -- this accepted no-op is deliberately separate from preview work.
            if not Apply(wheel,receipt.choice.name,Current,"confirm") then
                if VisibleOpeningCurrent(wheel,opening) then wheel:Hide() end
                return
            end
            if not Current() then return end
            if private.GetDesiredSetting(wheel.path) ~= receipt.choice.name then return end
        end
        wheel.confirmed=confirmed
        wheel:Hide()
    end
    local function Button(text, point, x, kind)
        local button = Bind(footer,CreateFrame("Button",nil,footer,"BackdropTemplate"))
        button:SetSize(110, 20)
        button:SetPoint(point, x, 12)
        private.StyleUIChromeButton(button,private.NewUIChromeLabel(button,text,private.OPTION_TEXT_SIZE,function()return button:GetWidth()-8 end,true),"manual")
        function button:PaintFeedback(hovered, pressed, current, opening)
            if not current() then return false end
            if self._mediaFeedbackOwner == opening and self._mediaHovered == hovered
               and self._mediaPressed == pressed then return true end
            if not Call(current,private.SetUIFeedback,self,hovered,pressed)then return false end
            self._mediaFeedbackOwner,self._mediaHovered,self._mediaPressed=opening,hovered,pressed
            return true
        end
        button:PaintFeedback(false,false,function()return wheel.opening==nil end,nil)
        button:EnableMouse(true)
        button:RegisterForClicks("LeftButtonUp")
        InputScript(button,"OnEnter", function(opening,self)
            local press=wheel.press
            local function Current()
                return wheel.press==press and VisibleOpeningCurrent(wheel,opening) and wheel.press==press
            end
            self:PaintFeedback(true,press and press.kind==kind or false,Current,opening)
        end)
        InputScript(button,"OnLeave", function(opening,self)
            local press=wheel.press
            self:PaintFeedback(false,false,function()
                return wheel.press==press and VisibleOpeningCurrent(wheel,opening) and wheel.press==press
            end,opening)
        end)
        button:HookScript("OnHide", function(self)
            local opening=wheel.opening
            Invoke(wheel,function()
                self:PaintFeedback(false,false,function()return wheel.opening==opening end,opening)
            end)
        end)
        InputScript(button,"OnMouseDown", function(opening,_,mouseButton)
            if not mouseButton or mouseButton == "LeftButton" then
                local press=wheel.BeginPress(kind,opening)
                if press then
                    button:PaintFeedback(true,true,function()
                        return wheel.press==press and VisibleOpeningCurrent(wheel,opening)
                            and wheel.press==press
                    end,opening)
                end
            end
        end)
        InputScript(button,"OnClick", function(opening,_,mouseButton)
            local press=wheel.press
            if (not mouseButton or mouseButton == "LeftButton")
               and press and press.kind==kind then wheel.ReleasePress(nil,opening,press) end
        end)
        InputScript(button,"OnMouseUp", function(opening,_,mouseButton)
            local press=wheel.press
            if not mouseButton or mouseButton == "LeftButton" then
                local function Current()
                    return wheel.press==press and VisibleOpeningCurrent(wheel,opening) and wheel.press==press
                end
                if not Current() then return end
                local over=button:IsMouseOver()
                if not Current() then return end
                button:PaintFeedback(over,false,Current,opening)
                if not Current() then return end
                wheel.ReleasePress(nil,opening,press)
            end
        end)
        return button
    end
    wheel.revert = Button("Revert", "BOTTOMLEFT", 22, "revert")
    wheel.confirm = Button("Confirm", "BOTTOMRIGHT", -22, "confirm")
    local pressRegions={{wheel.confirm,"confirm"},{wheel.revert,"revert"},
        {wheel.footer,"footer"},{wheel,"barrel"}}
    -- Native child press/release/hover scripts are the sole input authority.
    function wheel.BeginPress(kind,opening)
        local function Current()
            return wheel.press==nil and wheel.releasing==nil and not wheel.dragging
                and VisibleOpeningCurrent(wheel,opening)
                and wheel.press==nil and wheel.releasing==nil and not wheel.dragging
        end
        if not Current()or not InputOpeningCurrent(wheel,opening)then return end
        if not kind then
            for _,entry in ipairs(pressRegions) do
                local over=entry[1]:IsMouseOver()
                if not Current() then return end
                if over then kind=entry[2] break end
            end
            if not kind then kind="outside" end
        end
        assert(kind=="barrel" or kind=="confirm" or kind=="revert"
            or kind=="footer" or kind=="outside","BlitzFramesTwo Beta: invalid media press kind")
        local receipt=wheel.choiceReceipt
        if kind=="confirm" and not CanConfirm(wheel,receipt) then return end
        if not Current() then return end
        if kind=="confirm" and wheel.choiceReceipt~=receipt then return end
        local press={opening=opening,kind=kind,receipt=kind=="confirm" and receipt or nil}
        wheel.press=press
        if kind=="barrel" and not BeginDrag(wheel,opening,press) then
            if wheel.opening==opening and wheel.press==press then wheel.press=nil end
            return
        end
        if not VisibleOpeningCurrent(wheel,opening) or wheel.press~=press then return end
        wheel.lastWasDrag=false
        return press
    end
    local function ReleaseBody(row,opening,press)
        local function Current()
            return wheel.releasing==press and VisibleOpeningCurrent(wheel,opening)
                and wheel.releasing==press
        end
        local kind=press.kind
        if kind == "barrel" then
            if EndDrag(wheel,opening,press) or not Current() then return end
            local over=wheel.footer:IsMouseOver()
            if not Current() or over then return end
            SelectRow(row,opening)
        elseif kind == "confirm" or kind == "revert" then
            local over=wheel[kind]:IsMouseOver()
            if not Current() then return end
            if over then Finish(kind=="confirm",true,opening,press.receipt,press) end
        elseif kind == "outside" then
            local over=wheel:IsMouseOver()
            if not Current() then return end
            if not over then Finish(false,false,opening,nil,press) end
        end
    end
    function wheel.ReleasePress(row,opening,press)
        if not press or press.opening~=opening or press.consumed or wheel.press~=press
           or wheel.releasing~=nil or not VisibleOpeningCurrent(wheel,opening)
           or wheel.press~=press or wheel.releasing~=nil then return end
        press.consumed=true
        wheel.releasing=press
        wheel.press=nil
        ReleaseBody(row,opening,press)
        if wheel.opening==opening and wheel.releasing==press then wheel.releasing=nil end
    end
    wheel:EnableKeyboard(true)
    wheel:SetPropagateKeyboardInput(true)
    InputScript(wheel,"OnKeyDown", function(opening,self,key)
        if not VisibleOpeningCurrent(wheel,opening) then return end
        self:SetPropagateKeyboardInput(key ~= "ESCAPE")
        if not VisibleOpeningCurrent(wheel,opening) then return end
        if key == "ESCAPE" then Finish(false,false,opening) end
    end)
    local blocker = Bind(wheel,CreateFrame("Button",nil,wheel))
    blocker:SetFrameStrata("FULLSCREEN_DIALOG")
    blocker:SetFrameLevel(99)
    blocker:SetFixedFrameLevel(true)
    blocker:SetAllPoints(UIParent)
    blocker:Hide()
    InputScript(blocker,"OnMouseDown", function(opening,_,button)
        if button == "LeftButton" then wheel.BeginPress(nil,opening) end
    end)
    InputScript(blocker,"OnMouseUp", Stop)
    InputScript(blocker,"OnClick", function(opening)
        local press=wheel.press
        wheel.ReleasePress(nil,opening,press)
    end)
    wheel.blocker = blocker
    Script(wheel,"OnShow",function()
        for _,event in ipairs({"UI_SCALE_CHANGED","DISPLAY_SIZE_CHANGED","PLAYER_REGEN_DISABLED","PLAYER_ENTERING_WORLD"}) do
            wheel:RegisterEvent(event)
        end
    end)
    Script(wheel,"OnEvent",function() wheel:Hide() end)
    Script(wheel,"OnHide", function()
        local opening = wheel.opening
        local profile, confirmed = wheel.profile, wheel.confirmed
        local expected = AcceptedDesired(wheel)
        wheel.mediaAdmission = nil
        local db = opening and opening.db
        local function Same() return wheel.opening == opening end
        if opening then opening.active=false; opening.previous=nil end
        wheel.samplePaintToken, wheel.paintOwner = nil, nil
        wheel.choice, wheel.choiceReceipt = nil, nil
        if wheel.press then wheel.press.consumed=true end
        wheel.dragging,wheel.confirmed,wheel.lastWasDrag,wheel.press,wheel.dragOwner,wheel.releasing=false,nil,false,nil,nil,nil
        for index = 1, ROWS do
            wheel.rows[index].sampleOwner, wheel.rows[index].pendingSample = nil, nil
        end
        -- Settle the exact Store-owned journal before native cleanup can fail.
        -- Store owns the durable baseline; an old popup never finds a new DB
        -- by name or supplies a guessed original after profile replacement.
        do (function()
            if not confirmed and opening and profile ~= nil and expected ~= nil then
                local accepted, reason = Settings:WriteMediaPreview(wheel.path, nil, expected,
                    profile, db, {}, opening, "restore")
                assert(accepted or reason == "input_changed", "BlitzFramesTwo Beta: invalid media restore receipt")
            end
        end)() end
        do (function()
            if not Same()then return end
            wheel._menuEntry:Depart()
            if not Same()then return end
            if not Call(Same, wheel.UnregisterAllEvents, wheel) then return end
            if active == wheel then active = nil end
            if openWheel == wheel then openWheel = nil end
            if not Call(Same, blocker.Hide, blocker) then return end
            if not Dim(header, false, Same, opening) then return end
            if not SetConfirmEnabled(wheel,false,Same) then return end
            if not Same() then return end
            wheel.mediaAdmission = nil
        end)() end

    end)
    if not constructionCurrent()then return nil end
    return wheel
    end)()
    if result==nil then
        if wheel then
            if wheel._menuEntry then wheel._menuEntry:Dispose()end
            wheel:Hide()
        end
        return nil,"superseded"
    end
    return result
end

-- Full DB replacement is an ownership event even when no setting path changes.
-- It bypasses path-filtered header refresh without broad UI work or polling.
private.RegisterMediaPreviewDatabaseObserver(function(previousDB)
    local wheel = openWheel
    local opening = wheel and wheel.opening
    if not opening or opening.db ~= previousDB then return end
    Invoke(wheel, function()
        if wheel.opening ~= opening then return end
        wheel:Hide()
        if wheel.opening ~= opening then return end
        opening.active = false
        wheel.samplePaintToken = nil
        if active == wheel then active = nil end
        if openWheel == wheel then openWheel = nil end
    end)
end)

function private.CreateMediaPicker(pane, anchor, kind, pathOverride, labelFormat)
    local path = pathOverride or (kind == "font" and "core.shared.media.font" or "core.shared.media.texture")
    local header = Bind(pane,CreateFrame("Button",nil,pane))
    header:SetPoint("CENTER", anchor, "LEFT", 375,
        kind == "statusbar" and private.FontSelectionAvailable() and -60 or 0)
    local minimal=pane._uiTargetsSheetPane==true
    header:SetSize(minimal and 390 or 120,minimal and 30 or 22)
    local recipe={kind="mixed",size=private.OPTION_TEXT_SIZE,flags="",public=true,
        fit=minimal and "single"or"none"}
    if minimal then recipe.width=function()return header:GetWidth()-42 end end
    header.text=private.NewMenuCopy(header,"",recipe,true)
    header.text:SetPoint("CENTER")
    if minimal then private.StyleMinimalButton(header,header.text)end
    if not minimal then
        Scene:AddMetrics(Scene:Of(header),function(_,Current)
            if not Current()then return end
            local width=header.text:GetStringWidth()
            if not Current()then return end
            assert(not issecretvalue(width)and type(width)=="number"and width==width
                and width>=0 and width<math.huge,"BlitzFramesTwo Beta: public media header width required")
            header:SetSize(math.max(120,width+10),22)
        end)
    end
    UI:DecorateHeader(header,header.text,true,false)
    if minimal then header._headerBand.rule:Hide()end
    header.mediaKind = kind
    local function Relabel()
        local value = Settings:Get(path)
        header.text:SetText(string.format(Locale:Resolve(labelFormat or (kind == "font" and "Bar Font: %s" or "Bar Texture: %s")),
            value == "default" and Locale:Resolve("Default") or value))
        if header.wheel and header.wheel:IsShown()
           and (header.wheel.profile ~= Settings:GetActiveProfile()
               or not header.wheel.opening or header.wheel.opening.db ~= private.db) then header.wheel:Hide() end
    end
    private.RegisterUIValueControl(header, Relabel, path)
    UI:OnDeactivate(pane, function() if header.wheel then header.wheel:Hide() end end)
    Relabel()
    header:SetScript("OnClick", function()
        local epoch=header._optionEpoch
        local function HeaderCurrent()return private.IsUIOptionInputCurrent(header,epoch)end
        if not HeaderCurrent()then return end
        if not header.wheel then
            local wheel = BuildWheel(header, kind, path, HeaderCurrent)

            header.wheel=wheel
        end
        if not header.wheel or not HeaderCurrent()then return end
        local wheel = header.wheel
        if wheel:IsShown() then wheel:Hide() return end
        local previous = openWheel
        local opening = { active=true, db=private.db, phase="reserved",headerEpoch=epoch,
            previous=previous and previous.opening }
        wheel.opening = opening
        wheel.profile, wheel.original, wheel.applied = nil, nil, nil
        wheel.mediaAdmission = nil
        wheel.samplePaintToken, wheel.paintOwner = nil, nil
        openWheel, openIntent = wheel, opening
        local function SetupCurrent()
            return wheel.opening == opening and opening.active
                and openIntent == opening and openWheel == wheel and private.db == opening.db
                and HeaderCurrent()
        end
        Invoke(wheel,function()
            if previous and previous ~= wheel then
                if not Call(SetupCurrent, previous.Hide, previous) then return end
            end
            opening.phase = "setup"
            opening.previous = nil
            local profile = Settings:GetActiveProfile()
            if not SetupCurrent() then return end
            opening.profile, wheel.profile = profile, profile
            local original = private.GetDesiredSetting(path)
            if not SetupCurrent() then return end
            wheel.original, wheel.applied = original, original
            local list = kind == "font" and private.facade.Media:ListFonts(original)
                or private.facade.Media:ListStatusBars(original)
            if not SetupCurrent() then return end
            wheel.list = list
            wheel.target = 1
            for index = 1, #list do
                if list[index] == original then wheel.target = index break end
            end
            wheel.pos, wheel.selected = wheel.target, wheel.target
            wheel.choice = { index=wheel.selected, name=list[wheel.selected] }
            wheel.choiceReceipt = nil
            wheel.dragging, wheel.lastWasDrag, wheel.confirmed = false, false, nil
            wheel.press,wheel.dragOwner,wheel.releasing,wheel.paintedPosition,wheel.paintOwner=nil,nil,nil,nil,nil
            for index = 1, ROWS do
                local row = wheel.rows[index]
                row.paintedItem, row.sampleOwner, row.pendingSample = nil, nil, nil
            end
            if not Call(SetupCurrent, wheel.ClearAllPoints, wheel) then return end
            if pane._uiTargetsSheetPane then
                local x = private.TargetsPanelX(1370)
                if not Call(SetupCurrent, wheel.SetPoint, wheel, "TOPLEFT", pane, "TOPLEFT", x, -70) then return end
            else
                if not Call(SetupCurrent, wheel.SetPoint, wheel, "TOP", pane._optionsHeader, "TOP", 0, 16) then return end
            end
            if not Call(SetupCurrent, wheel.SetPropagateKeyboardInput, wheel, true) then return end
            wheel._menuEntry:Prepare()
            if not SetupCurrent()then return end
            if not Call(SetupCurrent, wheel.Show, wheel) then return end
            private.SetUIBranchActive(wheel,true,SetupCurrent,function(armed)
                Invoke(wheel,function()if armed()then wheel._menuEntry:Show(false,function()end)end end)
            end)
            if not SetupCurrent()then return end
            if not Dim(header, true, SetupCurrent, opening) then return end
            if not Call(SetupCurrent, wheel.LayoutInput) then return end
            if not Call(SetupCurrent, wheel.blocker.Show, wheel.blocker) then return end
            if not SetConfirmEnabled(wheel, false, SetupCurrent) then return end
            PaintRows(wheel)
            if not SetupCurrent() then return end
            Wake(wheel,opening)
        end)
        opening.previous = nil
        -- A superseded setup may still own this hidden/partly shown wheel,
        -- but it cannot borrow another wheel's input or shared dimming pose.
        if wheel.opening == opening and opening.active and not SetupCurrent() then
            opening.active=false
            wheel.samplePaintToken=nil
            if openWheel==wheel then openWheel=nil end
            wheel:Hide()
        end
    end)
    return header
end