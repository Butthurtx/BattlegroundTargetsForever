local _, private = ...
local UI = private.facade.UI
local active = {}
local pendingLayouts = {}
local pageTransitions = {}
local pageStates = {}
local deactivationHooks = {}

function private.NewUITween(owner, initial, paint)
    return { owner = owner, value = initial, target = initial, paint = paint }
end

-- Hidden/reset controls and route handoffs must not replay stale motion. A60.
function private.SnapUITween(tween, value)
    active[tween] = nil
    tween.value, tween.target, tween.started = value, value, nil
    tween.paint(value)
    tween.painted = true
end

function private.SetUITween(tween, target, duration)
    if tween.target == target and tween.started and (duration == nil or duration > 0) then return end
    tween.target = target
    if (duration ~= nil and duration <= 0) or not tween.owner:IsVisible() or tween.value == target then
        local needsPaint = not tween.painted or tween.value ~= target
        tween.value, tween.started = target, nil
        if needsPaint then tween.paint(target) tween.painted = true end
        active[tween] = nil
        return
    end
    tween.from, tween.started = tween.value, GetTime()
    tween.duration = duration or 0.25
    active[tween] = true
    private.WakeDriver("core.gui.motion")
end

-- Explicit feedback hosts share the same finite engine as combat controls.
-- Menu scenes retain font/fit ownership; input bounds never scale.
local function BindFeedbackVisual(button,visual)
    assert(button._feedback==nil and visual~=button,"BlitzFramesTwo: explicit single visual owner required")
    visual:EnableMouse(false) visual._fitZoom=private.FeedbackMotion.hover
    local paints={}
    button._feedbackPaints=paints
    button._feedback=private.FeedbackMotion:New(visual,private.FeedbackMotion.NONCOMBAT,function(cleanup)
        local state=button._feedback
        local revision=state.revision
        for _,paint in ipairs(paints)do
            if revision~=state.revision then return end
            paint(state)
            if not cleanup and not private.FeedbackMotion:Admit(state,revision)then return end
        end
    end)
    UI:OnDeactivate(button,function()
        if button._resetResizeFeedback then button._resetResizeFeedback()end
        private.ResetUIFeedback(button)
    end)
    return visual
end

function private.BindUIFeedbackVisual(button,visual)
    local Scene=assert(private.MenuScene,"BlitzFramesTwo: feedback scene required")
    Scene:Bind(Scene:Of(button),visual)
    return BindFeedbackVisual(button,visual)
end

-- Native Settings/minimap and the font-request-owned reload notice explicitly
-- have no menu scene. Their feedback still uses the same engine and preset.
function private.NewStandaloneFeedbackVisual(button,width,height)
    local visual=CreateFrame("Frame",nil,button,"BackdropTemplate")
    visual:SetSize(width,height)visual:SetPoint("CENTER")
    BindFeedbackVisual(button,visual)
    button._actionVisual=visual
    button:HookScript("OnSizeChanged",function(_,w,h)visual:SetSize(w,h)end)
    return visual
end

function private.NewUIFeedbackVisual(button,width,height)
    local visual=CreateFrame("Frame",nil,button,"BackdropTemplate")
    visual:SetSize(width,height) visual:SetPoint("CENTER")
    private.BindUIFeedbackVisual(button,visual)
    button._navigationVisual,button._actionVisual=visual,visual
    button:HookScript("OnSizeChanged",function(_,w,h)visual:SetSize(w,h)end)
    return visual
end

function private.BindUIFeedbackPaint(button,paint)
    assert(button._feedback,"BlitzFramesTwo: feedback visual must be declared first")
    button._feedbackPaints[#button._feedbackPaints+1]=paint
    button._feedback.initialPainted=false
end

-- An artwork channel, never another tween/job. Its value is relative to the
-- shared hover peak so existing authored gradients retain their base colours.
function private.NewUIFeedbackGlow(button,paint)
    local channel={value=private.FeedbackMotion.glowRest,paint=paint}
    private.BindUIFeedbackPaint(button,function(state)
        channel.value=state.look.glow/private.FeedbackMotion.hoverGlow
        paint(channel.value)
    end)
    return channel
end

function private.SetUIFeedback(button,hovered,pressed)
    private.FeedbackMotion:Set(button._feedback,hovered,pressed)
end

-- Explicit authored UI colours retain one base value when selection/theme
-- writers change them. Brightness is RGB multiplication, never input alpha.
function private.BindUIFeedbackColour(button,region,getter,setter)
    local native=region[setter]
    local r,g,b,a=region[getter](region)
    local function Public(red,green,blue,alpha)
        assert(not issecretvalue(red)and type(red)=="number"
            and not issecretvalue(green)and type(green)=="number"
            and not issecretvalue(blue)and type(blue)=="number"
            and not issecretvalue(alpha)and type(alpha)=="number",
            "BlitzFramesTwo: authored public feedback colour required")
    end
    Public(r,g,b,a)
    local function Paint(state)native(region,r*state.brightness,g*state.brightness,b*state.brightness,a)end
    region[setter]=function(self,red,green,blue,alpha)
        assert(self==region,"BlitzFramesTwo: feedback colour receiver mismatch")
        if alpha==nil then alpha=1 end
        Public(red,green,blue,alpha)
        r,g,b,a=red,green,blue,alpha
        Paint(button._feedback)
    end
    private.BindUIFeedbackPaint(button,Paint)
end

function private.ResetUIFeedback(button)
    if button._clearFeedbackInput then button._clearFeedbackInput()end
    private.FeedbackMotion:Reset(button._feedback)
end

-- Explicit native text-entry adapter. Never scales the EditBox, caret,
-- selection, font or scroll content; only its declared decorative branch.
function private.AttachUITextFeedback(edit,visual,allowed,extraInput)
    assert(edit._feedback and edit._feedback.host==visual,"BlitzFramesTwo: explicit text feedback host required")
    assert(not issecretvalue(allowed)and type(allowed)=="function","BlitzFramesTwo: explicit text input admission required")
    -- Child presentation keeps inherited visibility/availability alpha, but
    -- its entire backplate layer sits below the native edit text and caret.
    local function Layer()
        local level=edit:GetFrameLevel()
        assert(not issecretvalue(level)and type(level)=="number"and level>=1,
            "BlitzFramesTwo: positive public text-input layer required")
        visual:SetFrameLevel(level-1)
    end
    Layer()edit:HookScript("OnShow",Layer)
    private.BindUIFeedbackColour(edit,edit,"GetTextColor","SetTextColor")
    local halo=visual:CreateTexture(nil,"BACKGROUND")
    halo:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\nav_glow.tga")
    halo:SetAllPoints(visual)halo:SetBlendMode("ADD")
    private.BindUIFeedbackPaint(edit,function(state)halo:SetAlpha(state.look.glow)end)
    local pointers,pressed={},false
    edit._clearFeedbackInput=function()pointers={};pressed=false end
    local function Hovered()return pointers[edit]==true or extraInput~=nil and pointers[extraInput]==true end
    local function Reset()private.ResetUIFeedback(edit)end
    edit._feedback.current,edit._feedback.revoke=allowed,Reset
    local function Paint()
        local state=edit._feedback
        if not private.FeedbackMotion:Admit(state,state.revision)then return end
        private.SetUIFeedback(edit,Hovered(),pressed)
    end
    local function BindPointer(input)
        input:HookScript("OnEnter",function()pointers[input]=true;Paint()end)
        input:HookScript("OnLeave",function()pointers[input]=nil;if not Hovered()then pressed=false end;Paint()end)
        input:HookScript("OnMouseDown",function(_,key)if key=="LeftButton"then pressed=true;Paint()end end)
        input:HookScript("OnMouseUp",function()pressed=false;Paint()end)
        input:HookScript("OnHide",Reset)
        UI:OnDeactivate(input,Reset)
    end
    BindPointer(edit)
    if extraInput~=nil then BindPointer(extraInput)end
    edit:HookScript("OnEditFocusLost",Reset)
    private.FeedbackMotion:Refresh(edit._feedback)
end

-- The selected and hover marks share the main tabs' native sampling and
-- authored 3:1 canvas. Callers dim only the transient hover mark.
function private.NewUINavigationLine(parent)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\nav_line.tga")
    line:SetTexCoord(0, .75, 0, 1)
    line:SetSize(208, 208 / 3)
    line:SetAlpha(1) line:SetVertexColor(1, 1, 1, 1)
    line:SetSnapToPixelGrid(false) line:SetTexelSnappingBias(0)
    return line
end

-- Tab positions are measured once during menu layout. Selection moves along
-- those cached centres and keeps one fixed vertical position.
function private.PaintUISubtabUnderline(host, value)
    local first = math.max(1, math.floor(value))
    local last = math.min(first + 1, #host.buttons)
    local before, after = host.buttons[first], host.buttons[last]
    local x = before and before._navX or 0
    local nextX = after and after._navX or x
    local width = before and before._underlineWidth or 210
    local nextWidth = after and after._underlineWidth or width
    local progress = value - first
    host.line:ClearAllPoints()
    host.line:SetPoint("CENTER", host, "TOP", x + (nextX - x) * progress, -30)
    width = width + (nextWidth - width) * progress
    host.line:SetSize(width, width / 3)
end

function private.BindUICentredSubtabs(host, reserveVenue)
    assert(not issecretvalue(reserveVenue) and type(reserveVenue)=="boolean",
        "BlitzFramesTwo Beta: explicit navigation span policy required")
    local Scene=assert(private.MenuScene,"BlitzFramesTwo Beta: navigation scene required")
    local scene=Scene:Of(host._navigationContent)
    local function Layout(_,current)
        local function Read(object,method)
            if not current()then return false end
            local value=object[method](object)
            if not current()then return false end
            assert(not issecretvalue(value)and type(value)=="number"and value==value
                and value>=0 and value<math.huge,
                "BlitzFramesTwo Beta: public finite navigation metric required")
            return true,value
        end
        local function Write(object,method,...)
            if not current()then return false end
            object[method](object,...)
            return current()
        end
        local count=host.visibleButtonCount or #host.buttons
        assert(not issecretvalue(count)and type(count)=="number"and count%1==0
            and count>=0 and count<=#host.buttons,
            "BlitzFramesTwo Beta: explicit navigation membership required")
        local total=math.max(0,count-1)*32
        for index=1,count do
            local button=host.buttons[index]
            local ok,unbounded=Read(button._label,"GetUnboundedStringWidth");if not ok then return end
            local ok,stringWidth=Read(button._label,"GetStringWidth");if not ok then return end
            local ok,nativeWidth=Read(button._label,"GetWidth");if not ok then return end
            local textWidth=math.ceil(math.max(unbounded,stringWidth,nativeWidth))+2
            if reserveVenue then
                -- These captions declare single-line fitting and a native
                -- width bound; unbounded text must not expand that box again.
                textWidth=math.ceil(math.min(math.max(unbounded,stringWidth),nativeWidth))+2
            end
            button._titleWidth=textWidth
            local width=textWidth+16
            local ok,oldWidth=Read(button,"GetWidth");if not ok then return end
            if oldWidth~=width and not Write(button,"SetWidth",width)then return end
            local ok,visualWidth=Read(button._navigationVisual,"GetWidth");if not ok then return end
            if visualWidth~=width and not Write(button._navigationVisual,"SetWidth",width)then return end
            local ok,glowWidth=Read(button.titleGlow,"GetWidth");if not ok then return end
            if glowWidth~=width+36 and not Write(button.titleGlow,"SetWidth",width+36)then return end
            button._underlineWidth=math.max(96,textWidth+24)
            if not Write(button._disabledCaption,"ClearAllPoints")then return end
            if not Write(button._disabledCaption,"SetPoint","BOTTOM",button,"TOP",0,-59)then return end
            total=total+width
        end
        local left=-total/2
        if reserveVenue and count>0 then
            local ok,hostWidth=Read(host,"GetWidth");if not ok then return end
            local ok,venueWidth=Read(host.venueSelector,"GetWidth");if not ok then return end
            local minimum=-hostWidth/2+venueWidth+26
            assert(total<=hostWidth-venueWidth-28,
                "BlitzFramesTwo Beta: fitted navigation exceeds its reserved span")
            left=math.max(left,minimum)
        end
        for index=1,count do
            local button=host.buttons[index]
            local ok,width=Read(button,"GetWidth");if not ok then return end
            button._navX=left+width/2
            if not Write(button,"ClearAllPoints")then return end
            if not Write(button,"SetPoint","TOP",host,"TOP",button._navX,0)then return end
            left=left+width+32
        end
        host._navigationWidth=total
        if not Write(host._navigationScrim,"SetWidth",total+260)then return end
        if current()then host.tween.paint(host.tween.value)end
    end
    -- Captions declare their22px recipe; the scene owns native font/layout
    -- readiness and dirty text. No eager metric or native-font normalization.
    Scene:AddMetrics(scene,Layout)
    return function()return Scene:Geometry(scene,function()end)end
end

-- Open/selected palette transitions retain their historical state contract.
-- They do not own pointer scale, pressed brightness or transient highlights.
function private.SetUIStateTint(tween,target)
    tween.linear=true
    private.SetUITween(tween,target,target>tween.value and .04 or .06)
end

function private.FinishUITween(tween)
    active[tween] = nil
    tween.value, tween.target, tween.started = 1, 1, nil
    tween.paint(1)
    tween.painted = true
end

local function CancelTween(tween)
    active[tween] = nil
    tween.started = nil
end

function private.RestartUITween(tween, duration)
    active[tween] = nil
    tween.value, tween.target, tween.started = 0, 0, nil
    tween.paint(0)
    tween.painted = true
    private.SetUITween(tween, 1, duration)
end

local function CancelLayoutRequest(record,request)
    if not request then return end
    request.callback=nil
    if record.request==request then record.request=nil end
    if pendingLayouts[record]==request then pendingLayouts[record]=nil end
end

local function LayoutRequest(record,request,work)
    local result = work()

    return result
end

-- One declaration per scene owner; scheduling only replaces finite receipts.
-- Both typography and existing layout fits share the same native-turn queue.
function private.NewUILayoutScheduler(owner)
    assert(type(issecretvalue)=="function" and not issecretvalue(owner)
        and (type(owner)=="table" or type(owner)=="userdata")
        and type(owner.HookScript)=="function" and type(UI.OnDeactivate)=="function"
        and type(private.IsUIPageActive)=="function" and type(private.WakeDriver)=="function",
        "BlitzFramesTwo Beta: owned UI layout APIs are required")
    local record={owner=owner,deliver=function(request)
        local callback=request.callback
        request.callback=nil
        if callback then callback() end
    end}
    local function Visible()
        local visible=private.IsUIPageActive(owner)
        assert(not issecretvalue(visible) and type(visible)=="boolean",
            "BlitzFramesTwo Beta: UI layout visibility must be public boolean")
        return visible
    end
    UI:OnDeactivate(owner,function()
        local request=record.request
        if not request then return end
        LayoutRequest(record,request,function()
            local visible=Visible()
            if record.request==request and not visible then CancelLayoutRequest(record,request) end
        end)
    end)
    return function(callback)
        assert(not issecretvalue(callback) and type(callback)=="function",
            "BlitzFramesTwo Beta: UI layout callback must be public function")
        CancelLayoutRequest(record,record.request)
        local request={record=record,callback=callback}
        record.request=request
        local status="cancelled"
        local function Cancel()CancelLayoutRequest(record,request)end
        LayoutRequest(record,request,function()
            local visible=Visible()
            if record.request~=request then return end
            if not visible then Cancel()return end
            request.waiting=true
            pendingLayouts[record]=request
            local admitted=private.WakeDriver("core.gui.motion")
            if record.request~=request then return end
            assert(not issecretvalue(admitted) and type(admitted)=="boolean",
                "BlitzFramesTwo Beta: UI layout admission must be public boolean")
            -- Freeze and not-yet-committed runtime are legitimate deferral.
            -- Retain this one owned intent for a genuine admitted wake or
            -- cancellation, without another queue, timer or retry loop.
            status=admitted and "pending" or "deferred"
        end)
        return Cancel,status
    end
end

function private.AttachUILayoutFit(owner, fit)
    local record={owner=owner,deliver=function()fit(true)end}
    local function Request()
        local request={record=record}
        record.request=request
        pendingLayouts[record]=nil
        return LayoutRequest(record,request,function()
            local visible=private.IsUIPageActive(owner)
            if record.request~=request or not visible then return end
            fit(false)
            if record.request~=request then return end
            visible=private.IsUIPageActive(owner)
            if record.request~=request then return end
            if not visible then record.request=nil return end
            request.waiting=true
            pendingLayouts[record]=request
            private.WakeDriver("core.gui.motion")
        end)
    end
    owner:HookScript("OnShow",Request)
    UI:OnDeactivate(owner,function()
        local request=record.request
        local visible=private.IsUIPageActive(owner)
        if record.request==request and not visible then
            record.request=nil
            if pendingLayouts[record]==request then pendingLayouts[record]=nil end
        end
    end)
    if private.IsUIPageActive(owner) then Request() end
    return Request
end

-- @hot
local function MotionRun(ctx)
    local now = GetTime()
    local running = false
    -- A finite snapshot keeps a nested Show/request out of its predecessor's
    -- pass. Each receipt is dequeued before native reads/callbacks, so failure
    -- cannot repeat that job or discard a newer request for the same owner.
    local layouts={}
    for _,request in pairs(pendingLayouts) do layouts[#layouts+1]=request end
    for _,request in ipairs(layouts) do
        local record=request.record
        if pendingLayouts[record]==request then
            pendingLayouts[record]=nil
            LayoutRequest(record,request,function()
            if record.request==request then
                local visible=private.IsUIPageActive(record.owner)
                if record.request==request then
                    if not visible then
                        record.request=nil
                    elseif request.waiting then
                        -- A same-frame wake is not native text layout. A49.
                        request.waiting=nil
                        pendingLayouts[record]=request
                        running=true
                    else
                        record.request=nil
                        record.deliver(request)
                    end
                end
            end
            end)
        end
    end
    for tween in pairs(active) do
        local progress = tween.owner:IsVisible()
            and math.min(1, (now - tween.started) / tween.duration) or 1
        local eased = tween.linear and progress
            or progress * progress * (3 - 2 * progress)
        tween.value = progress == 1 and tween.target
            or tween.from + (tween.target - tween.from) * eased
        tween.paint(tween.value)
        tween.painted = true
        if progress == 1 then
            active[tween] = nil
            tween.started = nil
        else
            running = true
        end
    end
    -- Paint/hide callbacks can enqueue work beyond this pass's iterator. A60.
    if running or next(active) or next(pendingLayouts) then ctx:StageNextFrame() end
end

private.RegisterCoreDriver({
    id = "core.gui.motion", kind = "consumer",
    reads = {}, writes = {}, invalidateOn = {},
debtKeys = {}, run = MotionRun,
})

local function Clamp(value)
    return math.max(0, math.min(1, value))
end

function private.AttachUILocalTabDrop(page, host)
    local tween = private.NewUITween(page, 1, function(progress)
        local y = 32 * (1 - progress) * (1 - progress)
        host:ClearAllPoints()
        host:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
    end)
    tween.linear = true
    host._dropTween = tween
    page:HookScript("OnShow", function() private.RestartUITween(tween, 0.25) end)
    page:HookScript("OnHide", function() private.FinishUITween(tween) end)
end

local function Descendant(frame, ancestor)
    while frame do
        if frame == ancestor then return true end
        frame = frame:GetParent()
    end
    return false
end

-- A28: async providers can create children while a page's native animation
-- is already running. Its scale must not transform the bars' own entrance.
-- Declare the branch cold, so first construction and reuse have one policy.
function UI:PreparePreviewPage(page)
    if self ~= UI or not page or not page.GetParent or page:IsVisible() then
        error("BlitzBetaCore UI: preview page must be declared during cold construction", 2)
    end
    local root = page
    while root and not root._uiRoutePage do root = root:GetParent() end
    if not root then error("BlitzBetaCore UI: preview page is outside a route", 2) end
    local frame = page
    while frame do
        frame._uiPreviewBranch = true
        if frame == root then break end
        frame = frame:GetParent()
    end
end

-- Cancel only menu scaling; the sample keeps its live owner's UI-unit scale.
-- Native plate ratios are supplied as plain measurements by Feeds/Plates. A53.
-- A fitted preview (_uiPreviewFit: its space in the parent's units and the
-- largest content it can show) takes the one scale that fits that content
-- in the space, never above live size, and its caption is told the result.
local scaledPreviews={}
local function PreviewNumber(value)
    assert(not issecretvalue(value)and type(value)=="number"and value==value
        and value>0 and value<math.huge,"BlitzFramesTwo Beta: public positive preview geometry required")
    return value
end
local function PreviewFit(frame)
    local fit=frame._uiPreviewFit
    assert(not issecretvalue(fit)and(fit==nil or type(fit)=="table"),
        "BlitzFramesTwo Beta: public preview fit model required")
    return fit
end
local function RefreshPreview(frame,record,work)
    local epoch,fit=record.epoch,PreviewFit(frame)
    local function Current()
        if scaledPreviews[frame]~=record or record.epoch~=epoch or record.work~=work or not record.active
            or PreviewFit(frame)~=fit then return false end
        local active=private.IsUIPageActive(frame)
        assert(not issecretvalue(active)and type(active)=="boolean",
            "BlitzFramesTwo Beta: public preview lifetime required")
        return active and record.epoch==epoch and record.work==work and record.active and PreviewFit(frame)==fit
    end
    local function Number(object,method)
        if not Current()then return false end
        local value=object[method](object)
        if not Current()then return false end
        return true,PreviewNumber(value)
    end
    if not Current()then return end
    local valid,uiScale=Number(UIParent,"GetEffectiveScale")
    if not valid then return end
    local parent=frame:GetParent()
    if not Current()then return end
    assert(not issecretvalue(parent)and(type(parent)=="table"or type(parent)=="userdata"),
        "BlitzFramesTwo Beta: preview parent required")
    local valid,parentScale=Number(parent,"GetEffectiveScale")
    if not valid then return end
    local live=uiScale/parentScale
    local scale=live
    if fit~=nil then
        assert(not issecretvalue(fit.measure)and type(fit.measure)=="function"
            and not issecretvalue(fit.caption)and type(fit.caption)=="function","BlitzFramesTwo Beta: explicit fitted preview model required")
        local width,height=fit.measure()
        if not Current()then return end
        width,height=PreviewNumber(width),PreviewNumber(height)
        local limitWidth,limitHeight=PreviewNumber(fit.width),PreviewNumber(fit.height)
        if not Current()then return end
        fit.boxWidth,fit.boxHeight=width,height
        scale=math.min(live,limitWidth/width,limitHeight/height)
    end
    local valid,currentScale=Number(frame,"GetScale")
    if not valid then return end
    if currentScale~=scale then frame:SetScale(scale)end
    if not Current()then return end
    if fit~=nil then fit.caption(scale,scale/live)end
end
local function RefreshOwnedPreview(frame,record)
    local epoch,work=record.epoch,{}
    record.work=work
    RefreshPreview(frame, record, work)

end
function private.RefreshUIPreviewScales()
    for frame,record in pairs(scaledPreviews)do
        if record.active then RefreshOwnedPreview(frame,record)end
    end
end
function private.RegisterUIPreviewScale(frame)
    local previous=scaledPreviews[frame]
    if previous then
        return
    end
    local record={epoch={},active=false};scaledPreviews[frame]=record
    do (function()
    UI:OnDeactivate(frame,function()
        record.epoch,record.active={},false
    end,function(_,current)
        if not current()then return end
        record.epoch,record.active={},true
        RefreshOwnedPreview(frame,record)
    end)
    local initialEpoch=record.epoch
    local active=private.IsUIPageActive(frame)
    assert(not issecretvalue(active)and type(active)=="boolean",
        "BlitzFramesTwo Beta: public initial preview lifetime required")
    if record.epoch~=initialEpoch then return end
    record.active=active
    if active then RefreshOwnedPreview(frame,record)end
    end)() end

end

function private.IsUIPageActive(frame)
    local visible=frame:IsVisible()
    assert(not issecretvalue(visible)and type(visible)=="boolean",
        "BlitzFramesTwo Beta: public UI visibility required")
    if not visible then return false end
    if frame._uiOwner and not private.IsUIPageActive(frame._uiOwner) then return false end
    while frame do
        if frame._uiExiting or frame._uiBranchInactive then return false end
        frame = frame:GetParent()
    end
    return true
end

local function Deactivate(record,epoch)
    if not record.active or epoch and record.epoch~=epoch then return end
    record.active,record.epoch=false,{}
    record.callback(record.owner)
end
local branchTransaction
local Arm
local function ArmNow(record,expected,current)
    if expected and record.epoch~=expected or current and not current()then return end
    local epoch={}
    record.epoch,record.active=epoch,false
    local active=private.IsUIPageActive(record.owner)
    assert(not issecretvalue(active)and type(active)=="boolean",
        "BlitzFramesTwo Beta: public UI lifetime state required")
    if record.epoch~=epoch or current and not current()then return end
    record.active=active
    if active and record.onArm then
        record.onArm(record.owner,function()
            if record.epoch~=epoch or not record.active or current and not current()then return false end
            local visible=private.IsUIPageActive(record.owner)
            return visible and record.epoch==epoch and record.active and(not current or current())
        end)
    end
end

Arm=function(record,expected)
    if branchTransaction then
        branchTransaction.queue[#branchTransaction.queue+1]={kind="arm",record=record,epoch=expected or record.epoch}
        return
    end
    return ArmNow(record,expected)
end

function UI:OnDeactivate(owner, callback, onArm)
    if self ~= UI or not owner or not owner.HookScript or type(callback) ~= "function"
        or issecretvalue(onArm)or onArm~=nil and type(onArm)~="function"then
        error("BlitzBetaCore UI: invalid deactivation subscription", 2)
    end
    local record = { owner=owner,callback=callback,onArm=onArm,epoch={},
        active=private.IsUIPageActive(owner) }
    deactivationHooks[#deactivationHooks + 1] = record
    owner:HookScript("OnShow",function()Arm(record)end)
    owner:HookScript("OnHide",function()
        local epoch=record.epoch
        -- An OnHide script may Show/rearm the same frame before its native
        -- hooks run. This old event has no authority over that visible life.
        local active = (function()
            local active=private.IsUIPageActive(owner)
            assert(not issecretvalue(active)and type(active)=="boolean",
                "BlitzFramesTwo Beta: public native hide lifetime required")
            return active
        end)()

        if not active then Deactivate(record,epoch)end
    end)
end

local function DeactivateBranch(frame)
    for index = 1, #deactivationHooks do
        local record = deactivationHooks[index]
        if record.active and Descendant(record.owner, frame) then Deactivate(record) end
    end
end

-- Logical input/lifetime only. The caller retains all alpha/transition
-- ownership. Reentrant activation waits until captured old cleanup is finished.
function private.SetUIBranchActive(frame,active,current,onArmed)
    assert(not issecretvalue(frame)and(type(frame)=="table"or type(frame)=="userdata")
        and not issecretvalue(active)and type(active)=="boolean"
        and not issecretvalue(current)and type(current)=="function"
        and not issecretvalue(onArmed)and(onArmed==nil or type(onArmed)=="function"),
        "BlitzFramesTwo Beta: explicit guarded UI branch intent required")
    local function Current()
        local valid=current()
        assert(not issecretvalue(valid)and type(valid)=="boolean",
            "BlitzFramesTwo Beta: UI branch intent must be public boolean")
        return valid
    end
    if not Current()then return false,"cancelled"end
    local request={kind="branch",frame=frame,active=active,current=Current,onArmed=onArmed}
    if not active then frame._uiBranchInactive=true end
    if branchTransaction then
        branchTransaction.queue[#branchTransaction.queue+1]=request
        return false,"deferred"
    end
    local transaction={queue={request},index=1}
    branchTransaction=transaction

    local function Apply(item)
        if item.kind=="arm"then return ArmNow(item.record,item.epoch)end
        -- Retirement accepted before reentry must release old work completely.
        -- Activation is latest-intent guarded and never runs inside old cleanup.
        if item.active and not item.current()then return end
        local captured={}
        for i=1,#deactivationHooks do
            local record=deactivationHooks[i]
            captured[i]={record=record,epoch=record.epoch}
        end
        if item.active then item.frame._uiBranchInactive=false end
        local retiring={}
        for _,old in ipairs(captured)do
            if item.active and not item.current()then break end
            local record=old.record
            if record.epoch==old.epoch then
                local descendant = Descendant(record.owner, item.frame)
                if descendant and record.epoch==old.epoch then
                    if item.active then
                        if not record.active then ArmNow(record, old.epoch, item.current)end
                    elseif record.active then
                        local epoch={}
                        record.active,record.epoch=false,epoch
                        retiring[#retiring+1]={record=record,epoch=epoch}
                    end
                end
            end
        end
        for _,old in ipairs(retiring)do
            local record=old.record
            if record.epoch==old.epoch then record.callback(record.owner)end
        end
        if item.active and item.current()and item.onArmed then item.onArmed(item.current)end
    end
    while transaction.index<=#transaction.queue do
        local item=transaction.queue[transaction.index];transaction.index=transaction.index+1
        Apply(item)
    end
    branchTransaction=nil
    return request.current(),request.active and"active"or"inactive"
end

function private.IsUIPageEntering(frame)
    assert(not issecretvalue(frame)and(type(frame)=="table"or type(frame)=="userdata"),
        "BlitzFramesTwo Beta: owned page transition required")
    local state=pageTransitions[frame]
    return frame._uiEntering==true or state~=nil and state.started~=nil and not state.exiting
end

function private.HasUIPageDeparture()
    for frame in pairs(pageTransitions) do
        if frame._uiExiting and frame:IsVisible() then return true end
    end
    return false
end

local function UpdateShield()
    if private.UpdateUIHandoffShield then private.UpdateUIHandoffShield() end
end

local function Envelope(state, progress)
    local eased = state.exiting and progress * progress or 1 - (1 - progress) ^ 2
    return state.fromAlpha + ((state.exiting and 0 or 1) - state.fromAlpha) * eased
end

local function CurrentAlpha(frame)
    local state = frame._uiTransition
    if not state or not state.started then return frame:GetAlpha() end
    return Envelope(state, Clamp((GetTime() - state.started) / state.duration))
end

function private.StopUIPageTransition(frame, preserveAlpha)
    local alpha = preserveAlpha and CurrentAlpha(frame) or 1
    local state = frame._uiTransition
    if state then
        CancelTween(state.tween)
        if state.group then state.group:Stop() end
        state.started, state.group, state.exiting = nil, nil, nil
    end
    frame._uiExiting, frame._uiEntering = nil, nil
    frame:SetAlpha(alpha)
    pageTransitions[frame] = nil
    UpdateShield()
end

local function FinishDeparture(frame)
    private.StopUIPageTransition(frame)
    frame:Hide()
    if frame._uiScroll then frame._uiScroll:Hide() end
end

-- @hot
local function PaintPage(state, progress)
    local frame = state.frame
    if progress == 1 then
        if state.exiting then FinishDeparture(frame)
        else private.StopUIPageTransition(frame) end
    else
        frame:SetAlpha(Envelope(state, progress))
    end
end

local function PageState(frame)
    local state = frame._uiTransition
    if not state then
        state = { frame = frame }
        state.tween = private.NewUITween(frame, 0, function(progress) PaintPage(state, progress) end)
        state.tween.linear = true
        frame._uiTransition = state
        pageStates[#pageStates + 1] = state
        frame._pageFade = state.tween
        frame:HookScript("OnHide", function()
            local leaving = frame._uiExiting
            private.StopUIPageTransition(frame)
            -- A parent's effective hide must also retire a departing pane's
            -- own shown bit, or it would reappear on the next panel open.
            if leaving then frame:Hide() end
        end)
    end
    return state
end

-- Pages fade by the tween (PaintPage), never a native Alpha group: a
-- native fade starting on an ancestor made the client restore its
-- descendants' alpha a frame later, undoing a SetAlpha made meanwhile
-- (probed in game 2026-09-25 on a preview bar; controls that paint their
-- own alpha, such as button hovers, sit under every page). Only the
-- expansion is native. Original main pages have NO expansion; A28 also
-- excludes async preview branches from local-pane scaling.
local function Expands(frame)
    return not frame._uiRoutePage and not frame._uiPreviewBranch
end

local function NativeExpansion(frame, state)
    local key = state.exiting and "_pageExitExpansion" or "_pageExpansion"
    local group = frame[key]
    if not group then
        group = frame:CreateAnimationGroup()
        group.scale = group:CreateAnimation("Scale")
        group.scale:SetDuration(state.duration)
        group.scale:SetSmoothing(state.exiting and "IN" or "OUT")
        group.scale:SetOrigin("CENTER", 0, 0)
        frame[key] = group
    end
    group:Stop()
    group.scale:SetScaleFrom(1, state.exiting and 1 or 0.85)
    group.scale:SetScaleTo(1, state.exiting and 0.85 or 1)
    -- No OnFinished Hide callback. Only the current reusable clock record
    -- can commit completion, so an old native completion has no authority.
    return group
end

local function StartPage(frame, exiting, alpha)
    local state = PageState(frame)
    state.exiting = exiting
    state.fromAlpha = alpha
    state.duration = frame._uiRoutePage and (exiting and 0.1 or 0.2)
        or (exiting and 0.3 or 0.5)
    state.started = GetTime()
    frame._uiExiting, frame._uiEntering = exiting or nil, nil
    if Expands(frame)then
        assert(type(frame.CreateAnimationGroup)=="function",
            "BlitzFramesTwo Beta: native page scale animation is required")
        state.group = NativeExpansion(frame, state)
        state.group:Play()
    end
    pageTransitions[frame] = state
    private.RestartUITween(state.tween, state.duration)
    UpdateShield()
end

function private.PrepareUIPageEnter(frame)
    if frame._uiExiting then FinishDeparture(frame) end
    private.StopUIPageTransition(frame)
    frame._uiEntering = true
    frame:SetAlpha(0)
end

function private.PlayUIPageTransition(frame)
    if not frame:IsVisible() then return end
    for index = 1, #pageStates do
        local other = pageStates[index].frame
        if pageTransitions[other] and (Descendant(frame, other) or Descendant(other, frame)) then
            if other._uiExiting and Descendant(other, frame) then FinishDeparture(other)
            else private.StopUIPageTransition(other) end
        end
    end
    frame:SetAlpha(0)
    StartPage(frame, false, 0)
end

function private.ExitUIPage(frame)
    if not frame:IsVisible() then FinishDeparture(frame) return end
    local alpha = CurrentAlpha(frame)
    -- Hide can run another page's cleanup. Iterate the cold stable registry,
    -- not a pairs cursor across the active map that those callbacks mutate.
    for index = 1, #pageStates do
        local other = pageStates[index].frame
        if pageTransitions[other] and other ~= frame then
            if Descendant(frame, other) then
                -- Selecting a local tab during its route's entrance transfers
                -- the visible alpha into the outgoing pane before settling
                -- the ancestor; otherwise that pane flashes fully lit.
                alpha = alpha * CurrentAlpha(other)
                private.StopUIPageTransition(other)
            elseif other._uiExiting and (other:GetParent() == frame:GetParent()
                or (other._uiRoutePage and frame._uiRoutePage)) then
                FinishDeparture(other)
            elseif Descendant(other, frame) then
                if other._uiExiting then FinishDeparture(other)
                else private.StopUIPageTransition(other, true) end
            end
        end
    end
    private.StopUIPageTransition(frame, true)
    frame._uiExiting = true
    DeactivateBranch(frame)
    if alpha <= 0 then FinishDeparture(frame) return end
    StartPage(frame, true, alpha)
end