local _, core = ...
local Fits=assert(core.MenuFitting,"BlitzFramesTwo Beta: owned menu fitting is required")
local Native=core.modules.raidframes.NativeFrames
local Prompt = {}
core.modules.raidframes.ReloadPrompt = Prompt
local popup, current
local operation={}
local PVE = {party=true, raid=true, scenario=true, none=true, arena=true} -- everywhere outside battlegrounds

local function Owns(life)return current==life and life.active end
local function Stop(life,hide)
    if not life then return end
    if current==life then current=nil end
    life.active=false
    local owner=life.owner
    life.owner=nil

    if owner then
        Fits.Retire(Fits, owner)

    end
    -- A successor created by old cleanup has its own presentation authority.
    if hide and current==nil then
        life.frame.Hide(life.frame)

    end

end
local function Hide()
    operation={}
    local life=current
    if life then Stop(life,true)
    elseif popup then popup:Hide()end
end

local function Text(frame,text,size)
    -- The template is construction style only. No text becomes visible or
    -- interactive until the required current font and layout have completed.
    local label=frame:CreateFontString(nil,"OVERLAY","GameFontNormal")
    label:SetText(core.facade.Locale:Resolve(text))
    label:SetTextColor(.88,.91,.96,1)
    label:SetJustifyH("LEFT")
    label:SetShadowColor(0,0,0,1)
    label:SetShadowOffset(1,-1)
    return label,{region=label,kind="menu",size=size,flags="",fit="none",public=true,revision={}}
end

local function Build()
    if popup then return popup end
    local frame = CreateFrame("Frame", "BlitzFramesTwoBetaRaidReloadPrompt", UIParent, "BackdropTemplate")
    frame:Hide()
    frame._uiMinimalActions = true
    frame:SetSize(420, 152)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 100)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetFrameLevel(200)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetBackdrop({
        bgFile="Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga",
        edgeFile="Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\TooltipBorder.tga",
        edgeSize=14, insets={left=4,right=4,top=4,bottom=4},
    })
    frame:SetBackdropColor(.05,.05,.05,.95)
    frame:SetBackdropBorderColor(.35,.30,.18,.90)

    local title,titleRequest = Text(frame, "Battleground Targets Forever", 12)
    title:SetPoint("TOP", frame, "TOP", 0, -14)
    title:SetTextColor(.92,.83,.58,1)
    local message,messageRequest = Text(frame, "Raid frames are disabled here. Please reload the interface.", 15)
    message:SetPoint("TOP", title, "BOTTOM", 0, -12)
    message:SetSize(372, 0)
    message:SetJustifyH("CENTER")
    message:SetWordWrap(true)

    local reload = CreateFrame("Button", nil, frame, "BackdropTemplate,InsecureActionButtonTemplate")
    reload:RegisterForClicks("LeftButtonUp")
    reload:SetAttribute("useOnKeyDown",false)
    reload:SetAttribute("type","macro")
    reload:SetAttribute("macrotext","/reload")
    reload:SetSize(160, 32)
    reload:SetPoint("BOTTOM", frame, "BOTTOM", 0, 15)
    local caption,captionRequest=Text(reload,"Reload",13)
    captionRequest.fit="single"
    captionRequest.width=function()return 152 end
    core.StyleUIChromeButton(reload, caption,"standalone")
    reload:HookScript("OnClick", function()
        core.facade.UI:PlaySound("ButtonClick")
    end)
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 1, 1)
    local native=close:GetNormalTexture()
    local visual=core.NewStandaloneFeedbackVisual(close,close:GetWidth(),close:GetHeight())
    local art=visual:CreateTexture(nil,"ARTWORK")
    art:SetTexture(native:GetTexture())art:SetTexCoord(native:GetTexCoord())art:SetAllPoints(visual)
    local nativeTextures={normal=native,pushed=close:GetPushedTexture(),
        highlight=close:GetHighlightTexture(),disabled=close:GetDisabledTexture()}
    for _,texture in pairs(nativeTextures)do texture:SetTexture(nil)end
    core.BindUIFeedbackColour(close,art,"GetVertexColor","SetVertexColor")
    local halo=visual:CreateTexture(nil,"BACKGROUND")
    halo:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\nav_glow.tga")
    halo:SetAllPoints(visual)halo:SetBlendMode("ADD")
    core.BindUIFeedbackPaint(close,function(state)halo:SetAlpha(state.look.glow)end)
    local hovered,pressed=false,false
    local function Paint()core.SetUIFeedback(close,hovered,pressed)end
    close:HookScript("OnEnter",function()hovered=true;Paint()end)
    close:HookScript("OnLeave",function()hovered,pressed=false,false;Paint()end)
    close:HookScript("OnMouseDown",function()pressed=true;Paint()end)
    close:HookScript("OnMouseUp",function()pressed=false;Paint()end)
    close:HookScript("OnHide",function()hovered,pressed=false,false;core.ResetUIFeedback(close)end)
    core.FeedbackMotion:Refresh(close._feedback)
    close:SetScript("OnClick", Hide)
    frame.title, frame.message, frame.reload, frame.close = title, message, reload, close
    frame.requests={titleRequest,messageRequest,captionRequest}
    frame.schedule=core.NewUILayoutScheduler(frame)
    frame:HookScript("OnHide",function()
        local life=current
        if life and life.frame==frame then Stop(life,false)end
    end)
    popup = frame
    return frame
end

local function Show(text)
    local intent={};operation=intent
    local previous=current
    if previous then Stop(previous,false)end
    if operation~=intent then return end
    local frame=Build()
    if operation~=intent then return end
    frame.message:SetText(core.facade.Locale:Resolve(text))
    if operation~=intent then return end
    local life={frame=frame,active=true};current=life
    do (function()
        frame:SetAlpha(0)
        if not Owns(life)then return end
        frame:EnableMouse(false)
        if not Owns(life)then return end
        frame.reload:SetEnabled(false)
        if not Owns(life)then return end
        frame.close:SetEnabled(false)
        if not Owns(life)then return end
        frame.message:SetHeight(0)
        if not Owns(life)then return end
        frame:Show()
        if not Owns(life)then return end
        life.owner=Fits:NewOwner(function()
            return Owns(life)and core.IsUIPageActive(frame)
        end,frame.schedule,function(receipt,ready,status)
            if not Owns(life)then return end
            life.receipt=receipt
            if status=="failed"then Stop(life,true)return end
            if not ready or not Fits:IsCurrent(life.owner,receipt)then return end
            local height=frame.message:GetStringHeight()
            if not Owns(life)then return end
            assert(not issecretvalue(height)and type(height)=="number"and height==height
                and height>=0 and height<math.huge,"BlitzFramesTwo Beta: public notice height is required")
            height=math.max(42,math.ceil(height))
            frame.message:SetHeight(height)
            if not Owns(life)then return end
            frame:SetHeight(height+110)
            if not Owns(life)then return end
            frame.reload:SetEnabled(true)
            if not Owns(life)then return end
            frame.close:SetEnabled(true)
            if not Owns(life)then return end
            frame:EnableMouse(true)
            if not Owns(life)then return end
            frame:SetAlpha(1)
        end)
        if not Owns(life)then return end
        Fits:Commit(life.owner,frame.requests)
    end)() end

end

function Prompt:Update(configured, allowed, kind, mounted)
    -- Battleground Targets Forever: never ask for a reload (the game's own
    -- frames are handed back by NativeFrames when ours unmount).
    self.armed,self.blocked,self.modeNotice=nil,nil,nil
    Hide()
    do return end
    -- A saved/profile preference cannot replace a strategy already used by
    -- protected stock objects, even after those objects have been handed back.
    if Native:NeedsReload() then
        self.armed,self.blocked=nil,nil
        if not self.modeNotice then
            self.modeNotice=true
            Show("Performance Mode changed. Please reload the interface.")
        end
        return
    end
    if self.modeNotice then self.modeNotice=nil;Hide() end
    if not Native:PerformanceMode() then
        self.armed,self.blocked=nil,nil
        Hide()
        return
    end
    if not configured then
        self.armed, self.blocked = nil, PVE[kind] or nil
        Hide()
        return
    end
    if allowed then
        self.blocked = nil
        self.armed = self.armed or mounted
        Hide()
        return
    end
    if PVE[kind] then
        local notify = not self.blocked and (self.armed or mounted)
        self.armed, self.blocked = nil, true
        -- Battleground Targets Forever: no reload prompt after leaving a
        -- battleground; the custom frames simply stay hidden outside it.
        local _ = notify
    elseif mounted then
        -- A transient unknown instance kind must not lose a pending handover.
        self.armed = true
    end
end
