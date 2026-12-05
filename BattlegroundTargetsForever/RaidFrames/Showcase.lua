local _, core = ...
local module = core.modules.raidframes
local UI, Settings = core.facade.UI, core.facade.Settings
local Showcase = {}
module.Showcase = Showcase

-- The legend observes the existing Positioning publisher. Its own binding
-- capability is revoked before native cleanup; old callbacks never adopt a new
-- binding or invent a coordinate before the first publication.
local function PublicNumber(value)
    assert(not issecretvalue(value)and type(value)=="number"and value==value
        and value~=math.huge and value~=-math.huge,
        "BlitzFramesTwo Beta: public finite raid legend geometry required")
    return value
end
local function Coordinates(x,y)
    assert(not issecretvalue(x)and not issecretvalue(y),
        "BlitzFramesTwo Beta: public raid legend coordinates required")
    if x==nil and y==nil then return false end
    PublicNumber(x);PublicNumber(y)
    return true
end
local function PositionCurrent(self,life)
    return life~=nil and life.active and self._positionLife==life
        and self.positionBinding==life.binding and self._intent==life.intent
        and self.active and self.wanted and life.current()
end
local function RetirePosition(self,life)
    if self._positionLife~=life then return false end
    self._positionLife,self.positionBinding=nil,nil
    self.positionX,self.positionY=nil,nil
    if life then
        life.active=false;life.work={}
        if life.binding.onPositionChanged==life.callback then
            life.binding.onPositionChanged=nil
        end
    end
    local readout=self.positionReadout
    if readout then
        readout:Hide()
    end
    return self._positionLife==nil
end
local function PositionGuard(self,life,work,callback)
    local a, b, c = callback()

    return a,b,c
end
function Showcase:UpdatePosition(life,x,y,force)
    if not PositionCurrent(self,life)then return false end
    local work={current=life.current,controls=self._controlsOperation};life.work=work
    local function Current()return life.work==work and life.current==work.current
        and self._controlsOperation==work.controls and PositionCurrent(self,life)end
    return PositionGuard(self,life,work,function()
        local published=Coordinates(x,y)
        if not Current()then return false end
        if not force and life.published==published and self.positionX==x and self.positionY==y then return true end
        self.positionX,self.positionY=x,y
        life.published=published
        local readout=self.positionReadout
        local Scene=core.MenuScene
        Scene:Include(readout._menuEntry.scene,readout.label,published)
        if not Current()then return false end
        if not published then
            readout.label:SetText("")
            if not Current()then return false end
            readout:Hide()
            return Current()
        end
        local model=readout.geometry
        if not model or model.life~=life or model.current~=life.current
            or model.controls~=self._controlsOperation then return true end
        local format=model.stacked and "X: %d\nY: %d"or"X: %d   Y: %d"
        readout.label:SetText(string.format(format,x,y))
        if not Current()then return false end
        readout:Show()
        return Current()
    end)
end
function Showcase:SizePositionReadout(life,width)
    if not PositionCurrent(self,life)then return false end
    local work={current=life.current,controls=self._controlsOperation};life.work=work
    local function Current()return life.work==work and life.current==work.current
        and self._controlsOperation==work.controls and PositionCurrent(self,life)end
    return PositionGuard(self,life,work,function()
        width=PublicNumber(width)
        assert(width>16,"BlitzFramesTwo Beta: positive raid legend content width required")
        local readout=self.positionReadout
        local old=readout.geometry
        if old and old.life==life and old.current==life.current and old.controls==work.controls
            and old.width==width then return true end
        local model={life=life,current=life.current,controls=work.controls,width=width,stacked=width<140}
        local accepted=core.MenuScene:Geometry(readout._menuEntry.scene,function(GeometryCurrent)
            if Current()and GeometryCurrent()then readout.geometry=model end
        end)
        if not accepted or not Current()then return false end
        if life.published~=nil then return self:UpdatePosition(life,self.positionX,self.positionY,true)end
        return Current()
    end)
end

function Showcase:StopPositionReadout()
    return RetirePosition(self,self._positionLife)
end

local function ControlOperation(self,parent)
    assert(not issecretvalue(parent)and type(parent)=="function",
        "BlitzFramesTwo Beta: explicit raid controls scope required")
    local intent,refresh,previous=self._intent,self._refreshOperation,self._controlsOperation
    local active=parent()
    assert(not issecretvalue(active)and type(active)=="boolean",
        "BlitzFramesTwo Beta: public raid controls scope required")
    if not active or not self.active or not self.wanted or self._intent~=intent
        or self._refreshOperation~=refresh or self._controlsOperation~=previous then return nil end
    local own={intent=intent,refresh=refresh}
    self._controlsOperation=own
    function own.current()
        if self._controlsOperation~=own or self._intent~=own.intent
            or self._refreshOperation~=own.refresh or not self.active or not self.wanted then return false end
        local active=parent()
        assert(not issecretvalue(active)and type(active)=="boolean",
            "BlitzFramesTwo Beta: public raid controls scope required")
        return active and self._controlsOperation==own and self._intent==own.intent
            and self._refreshOperation==own.refresh and self.active and self.wanted
    end
    return own
end
local function ControlRead(own,object,method,...)
    if not own.current()then return false end
    local a,b,c=object[method](object,...)
    if not own.current()then return false end
    return true,a,b,c
end
local function ControlWrite(own,object,method,...)
    if not own.current()then return false end
    object[method](object,...)
    return own.current()
end
local function ControlsGuard(self,own,callback)
    local a, b, c = callback()

    return a,b,c
end
local function DisposeConstructed(frame)
    if not frame then return end

    frame.Hide(frame)

    if frame._menuEntry then
        frame._menuEntry.Dispose(frame._menuEntry)

    end

end
local function NewPositionReadout(self,note,own)
    local readout,entry
    do (function()
        readout=CreateFrame("Frame",nil,note,"BackdropTemplate")
        readout:Hide();readout:SetAlpha(0)
        readout:SetSize(180,28);readout:SetClampedToScreen(true);readout:EnableMouse(false)
        core.StyleUITestBackdrop(readout)
        entry=core.NewMenuEntry(readout,core.MenuScene:Of(note),function(_,GeometryCurrent)
            local model=readout.geometry
            local function Owned()
                return model~=nil and readout.geometry==model and self._positionLife==model.life
                    and model.life.active and model.life.current==model.current
                    and self._controlsOperation==model.controls and self._intent==model.life.intent
            end
            local function Current()return Owned()and GeometryCurrent()and PositionCurrent(self,model.life)end
            do (function()
                assert(model~=nil,"BlitzFramesTwo Beta: explicit raid legend geometry required")
                if not Current()or readout.appliedGeometry==model then return end
                readout.label:SetWordWrap(model.stacked)
                if not Current()then return end
                readout:SetSize(model.width,model.stacked and 40 or 28)
                if not Current()then return end
                readout.label:SetSize(model.width-16,model.stacked and 32 or 20)
                if Current()then readout.appliedGeometry=model end
            end)() end

        end,false,{
            cold=function(Current,_,Write)
                if Current()then readout.ready=false;Write(Current,readout,"SetAlpha",0)end
            end,
            ready=function(Current,_,Write)
                if Write(Current,readout,"SetAlpha",1)then readout.ready=true end
            end,
            depart=function(Current,_,_,Write)
                if Current()then readout.ready=false;Write(Current,readout,"SetAlpha",0)end
            end,
            failed=function(Current,cause)
                if Current()then
                    readout.failure={cause=cause}
                    if self.positionReadout==readout then
                        local life=self._positionLife
                        self._controlsFailure={cause=cause}
                        RetirePosition(self, life)
                        if life and self._intent==life.intent then self.Stop(self)end
                    end
                end
            end,
        })
        readout._menuEntry=entry
        local label=core.NewMenuCopy(readout,"",{kind="menu",size=14,flags="",fit="none",public=true},false)
        label:SetSize(164,20);label:SetPoint("CENTER")
        label:SetJustifyH("CENTER");label:SetJustifyV("MIDDLE");label:SetWordWrap(false)
        label:SetTextColor(.95,.86,.65,1)
        readout.label=label
        local Schedule=core.NewUILayoutScheduler(readout)
        local pending,cancel,latest
        local function Guard(arm,callback)
            callback()

        end
        UI:OnDeactivate(readout,function()
            pending=nil
            local old=cancel;cancel=nil
            if old then old()end
        end,function(_,Current)
            local arm={life=self._positionLife};latest,pending=arm,arm
            Guard(arm,function()
                local stop,status=Schedule(function()
                    Guard(arm,function()
                        if pending~=arm or not Current()then return end
                        pending,cancel=nil,nil
                        if readout.failure then error(readout.failure.cause,0)end
                        if self.positionReadout~=readout or not PositionCurrent(self,arm.life)
                            or not arm.life.published then entry:Hide();return end
                        entry:Show(false,function()end)
                    end)
                end)
                if pending==arm and Current()then cancel=stop else stop()end
                if status=="cancelled"and pending==arm then pending,cancel=nil,nil;stop()end
            end)
        end)
    end)() end

    if not own.current()then DisposeConstructed(readout);return nil end
    return readout
end

function Showcase:Stop()
    local stopped={}
    self._intent,self._refreshOperation=stopped,nil
    self._controlsOperation,self._liveControlsOperation={},{}
    self.wanted,self.active,self.venue=false,false,nil

    local function Attempt(callback,...)
        if self._intent~=stopped then return end
        callback(...)

    end
    -- Revoke pending labels before direct control cleanup. A native error
    -- stops this operation; each callback still checks the current owner.
    if self.samples then Attempt(module.Samples.SuspendText,module.Samples,self.samples) end
    Attempt(self.StopPositionReadout,self)
    if self.moveNote then Attempt(self.moveNote.Hide,self.moveNote) end
    if self.drag then Attempt(module.Positioning.SetActive,module.Positioning,self.drag,false) end
    -- The sizer still settles its old held projection through finish(false).
    if self.sizer then Attempt(self.sizer.SetActive,self.sizer,false) end
    if self.samples then Attempt(module.Samples.Stop,module.Samples,self.samples) end
    if self.events then Attempt(self.events.UnregisterAllEvents,self.events) end

    return self._intent==stopped
end

function Showcase:SizeControls(anchor,Current)
    assert(not issecretvalue(Current)and type(Current)=="function",
        "BlitzFramesTwo Beta: explicit raid size-control scope required")
    local controls,intent,refresh=self._controlsOperation,self._intent,self._refreshOperation
    local result = (function()
    local active=Current()
    assert(not issecretvalue(active)and type(active)=="boolean",
        "BlitzFramesTwo Beta: public size-control scope required")
    if not active then return false end
    if self._controlsFailure then error(self._controlsFailure.cause,0)end
    if not self.sizer then
        local created=UI:TestGroupSizer({slidersOnly=true,minWidth=60,maxWidth=200,minHeight=24,maxHeight=160,
            read=function()
                local width,height=module.Layout:Size(true)
                return width,height,module.Layout:SizeKey()
            end,
            preview=function(width,height,details)
                local life,set=self._positionLife,self.samples
                local controls,intent,refresh=self._controlsOperation,self._intent,self._refreshOperation
                local positionCurrent=life and life.current
                local function Current()
                    return self._controlsOperation==controls and self._intent==intent
                        and self._refreshOperation==refresh
                end
                local sampleLife=set and set._sampleLife
                module.Runtime:PreviewResize(width,height,details)
                if Current()and self.samples==set and set and set._sampleLife==sampleLife and set.canvas:IsShown()then
                    module.Samples:PreviewResize(set,width,height,details)
                end
                if Current()and self._positionLife==life and life and life.current==positionCurrent then
                    self:SizePositionReadout(life,width)
                end
            end,
            finish=function(pending)
                local life,set=self._positionLife,self.samples
                local controls,intent,refresh=self._controlsOperation,self._intent,self._refreshOperation
                local positionCurrent=life and life.current
                local function Current()
                    return self._controlsOperation==controls and self._intent==intent
                        and self._refreshOperation==refresh
                end
                local sampleLife=set and set._sampleLife
                module.Runtime:FinishResize(pending)
                if Current()and self.samples==set and set and set._sampleLife==sampleLife then
                    for _,row in ipairs(set.rows)do row.resizeDetailsSuspended=nil end
                    if not pending and set.canvas:IsShown()then module.Samples:RefreshGeometry(set,{size=true})end
                end
                if Current()and self._positionLife==life and life and life.current==positionCurrent and PositionCurrent(self,life)then
                    local width=module.Layout:Size(true)
                    if Current()and self._positionLife==life and life.current==positionCurrent then self:SizePositionReadout(life,width)end
                end
            end,
            write=function(width,height)
                module.Layout:WriteSize(width,height)
            end,
        })
        if not Current()then created:SetActive(false);return false end
        self.sizer=created
    end
    if not Current()then return false end
    self.sizer:SetActive(true,anchor)
    return Current()
    end)()

    return result
end

-- The layout control follows the group's native anchor with the
-- existing movement hint. Its backdrop and input lifetime belong to Test Mode.
function Showcase:MoveControls(anchor,binding,Current)
    local own=ControlOperation(self,Current)
    if not own then return false end
    return ControlsGuard(self,own,function()
        if not own.current()then return false end
        if self._controlsFailure then error(self._controlsFailure.cause,0)end
        assert(not issecretvalue(binding)and type(binding)=="table"and getmetatable(binding)==nil,
            "BlitzFramesTwo Beta: owned position binding required")
        if not self.moveNote then
            local note,selector
            do (function()
                note=UI:TestMoveNote(UIParent,anchor)
                if not ControlWrite(own,note,"SetFrameStrata","FULLSCREEN")then return end
                selector=core.NewUIRaidLayoutSelector(note,"floating")
                if not own.current()then return end
                if not ControlWrite(own,selector,"ClearAllPoints")then return end
                ControlWrite(own,selector,"SetPoint","BOTTOM",note,"TOP",0,6)
            end)() end

            if not own.current()then DisposeConstructed(note);return false end
            assert(selector~=nil,"BlitzFramesTwo Beta: completed raid world selector required")
            self.moveNote,self.layoutButton=note,selector
            UI:OnDeactivate(note,function()
                if self.moveNote==note then RetirePosition(self,self._positionLife)end
            end)
            if not own.current()then return false end
        end
        assert(self.layoutButton~=nil,"BlitzFramesTwo Beta: raid controls cache incomplete")
        -- Battleground Targets Forever: the duel frame has no layout to switch.
        local switchable=module.Venues:Current()~="dueling"
        if self.layoutButton:IsShown()~=switchable then
            if not ControlWrite(own,self.layoutButton,"SetShown",switchable)then return false end
        end
        if not self.positionReadout then
            local readout=NewPositionReadout(self,self.moveNote,own)
            if not readout or not own.current()then return false end
            self.positionReadout=readout
        end
        local readout=self.positionReadout
        if readout.failure then error(readout.failure.cause,0)end
        local profile=Settings:GetActiveProfile()
        if not own.current()then return false end
        local sizeKey=module.Layout:SizeKey()
        if not own.current()then return false end
        assert(not issecretvalue(profile)and type(profile)=="string"and profile~=""
            and not issecretvalue(sizeKey)and type(sizeKey)=="string"and sizeKey~="",
            "BlitzFramesTwo Beta: public raid legend profile required")
        local life=self._positionLife
        if life and(life.binding~=binding or life.intent~=self._intent or life.anchor~=anchor
            or life.profile~=profile or life.sizeKey~=sizeKey)then
            RetirePosition(self,life)
            if not own.current()then return false end
            life=nil
        end
        if not life then
            life={binding=binding,intent=self._intent,anchor=anchor,profile=profile,
                sizeKey=sizeKey,active=true,current=own.current}
            life.callback=function(x,y)return self:UpdatePosition(life,x,y,false)end
            self._positionLife,self.positionBinding=life,binding
            binding.onPositionChanged=life.callback
        else life.current=own.current end
        if self.moveAnchor~=anchor then
            if not ControlWrite(own,self.moveNote,"ClearAllPoints")then return false end
            if not ControlWrite(own,self.moveNote,"SetPoint","BOTTOM",anchor,"TOP",0,12)then return false end
            local valid,level=ControlRead(own,anchor,"GetFrameLevel");if not valid then return false end
            level=PublicNumber(level)
            if not ControlWrite(own,self.moveNote,"SetFrameLevel",level+30)then return false end
            if not ControlWrite(own,readout,"ClearAllPoints")then return false end
            if not ControlWrite(own,readout,"SetPoint","TOPLEFT",anchor,"BOTTOMLEFT",0,-6)then return false end
            self.moveAnchor=anchor
        end
        assert(self.sizer~=nil,"BlitzFramesTwo Beta: raid legend sizer required")
        if not self:SizePositionReadout(life,self.sizer.width)or not own.current()then return false end
        if not self:UpdatePosition(life,binding.x,binding.y,true)or not own.current()then return false end
        if not ControlWrite(own,self.moveNote,"Show")then return false end
        return own.current()
    end)
end

-- Battleground Targets Forever: the duel frame is always the authored
-- sample, even in a group; the group's own frames stay hidden meanwhile.
local function DuelTest()
    return core.IsSuiteTestWanted() and core.GetSuiteTestVenue()=="dueling"
end
module.DuelTest=DuelTest

function Showcase:RefreshLiveControls()
    if not self.active or not self.wanted or DuelTest() then return false end
    -- Runtime geometry/roster callbacks follow the authored settings refresh.
    -- They do not own its current solo controls. Group transitions retire that
    -- owner through Refresh before admitting the separate live binding.
    local life=self._positionLife
    if self.samples and life and life.binding==self.drag
        and life.anchor==self.samples.canvas and PositionCurrent(self,life)then return false end
    local token,intent,refresh={},self._intent,self._refreshOperation
    self._liveControlsOperation=token
    local function Current()
        return self._liveControlsOperation==token and self._intent==intent
            and self._refreshOperation==refresh and self.active and self.wanted
    end
    local own=ControlOperation(self,Current)
    if not own then return false end
    return ControlsGuard(self,own,function()
        local grouped=IsInRaid()
        if not own.current()then return false end
        assert(not issecretvalue(grouped)and type(grouped)=="boolean",
            "BlitzFramesTwo Beta: public raid controls group state required")
        if not grouped then
            grouped=IsInGroup()
            if not own.current()then return false end
            assert(not issecretvalue(grouped)and type(grouped)=="boolean",
                "BlitzFramesTwo Beta: public raid controls group state required")
        end
        if not grouped or not module.Layout.liveReady then
            self:StopPositionReadout()
            if not own.current()then return false end
            if self.sizer then
                self.sizer:SetActive(false)
                if not own.current()then return false end
            end
            if self.moveNote then ControlWrite(own,self.moveNote,"Hide")end
            return false
        end
        local runtime=module.Runtime
        assert(runtime~=nil,"BlitzFramesTwo Beta: raid runtime required for controls")
        local occupied=0
        if runtime.active then
            for _,row in ipairs(runtime.rows)do
                assert(not issecretvalue(row.listening)and(row.listening==nil or type(row.listening)=="boolean"),
                    "BlitzFramesTwo Beta: public raid controls listener state required")
                if row.listening then occupied=PublicNumber(row.index)end
            end
        end
        if occupied>0 then
            if not self.liveBounds then
                local bounds=CreateFrame("Frame",nil,runtime.visualRoot)
                if not ControlWrite(own,bounds,"EnableMouse",false)then bounds:Hide();return false end
                self.liveBounds=bounds
            end
            local base=runtime.rows[1]
            local columns,rows=module.Layout:Bounds(occupied,runtime.stride,runtime.layout)
            if not own.current()then return false end
            columns,rows=PublicNumber(columns),PublicNumber(rows)
            local gridWidth,gridHeight,spacing=PublicNumber(base._gridWidth),PublicNumber(base._gridHeight),PublicNumber(base._gridSpacing)
            local width,height=module.Layout:Extent(occupied,runtime.stride,runtime.layout,
                gridWidth,gridHeight,spacing,module.Layout:SizeProfile())
            if not ControlWrite(own,self.liveBounds,"ClearAllPoints")then return false end
            if not ControlWrite(own,self.liveBounds,"SetPoint","TOPLEFT",runtime.visualRoot,"TOPLEFT",0,0)then return false end
            if not ControlWrite(own,self.liveBounds,"SetSize",width,height)then return false end
            self.liveCount,self.liveRows=occupied,rows
            if not self:SizeControls(self.liveBounds,own.current)or not own.current()then return false end
            return self:MoveControls(self.liveBounds,runtime.drag,Current)and Current()
        end
        self:StopPositionReadout()
        if not own.current()then return false end
        if self.sizer then
            self.sizer:SetActive(false)
            if not own.current()then return false end
        end
        if self.moveNote then ControlWrite(own,self.moveNote,"Hide")end
        return own.current()
    end)
end

function Showcase:Refresh(geometry)
    if not self.wanted or not module.Venues:Get("raidframes.common.enabled")
        or not core.IsRaidFrameInstanceAllowed() or not core.CanUseSuiteTest() then
        self:Stop() return false
    end
    local intent,operation=self._intent,{}
    self._refreshOperation=operation
    self.active=true
    local function Current()
        return self._intent==intent and self._refreshOperation==operation
            and self.wanted and self.active
    end
    local ready,reason=module.Layout:RefreshContext()
    if reason=="superseded" then return false end
    if not Current() then return false end
    if geometry and geometry.layout and self.sizer then core.StopUITestResize(false) end
    if not Current() then return false end
    if not self.events then
        self.events=CreateFrame("Frame")
        self.events:SetScript("OnEvent",function(_,event)
            if event=="ZONE_CHANGED_NEW_AREA" and core.IsRaidFrameInstanceAllowed() then return end
            if event=="GROUP_ROSTER_UPDATE" then self:Refresh() else self:Stop() end
        end)
    end
    for _,event in ipairs({"GROUP_ROSTER_UPDATE","PLAYER_REGEN_DISABLED","PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA"}) do
        self.events:RegisterEvent(event)
        if not Current() then return false end
    end
    if (IsInRaid() or IsInGroup()) and not DuelTest() then
        if self.drag then module.Positioning:SetActive(self.drag,false) end
        if not Current() then return false end
        if self.samples then module.Samples:Stop(self.samples) end
        if not Current() then return false end
        if not ready then self:RefreshLiveControls() return false end
        self:RefreshLiveControls()
        return Current()
    end
    if not self.samples then
        local created=module.Samples:Create(UIParent,4)
        if not Current() or self.samples~=nil then module.Samples:Stop(created) return false end
        self.samples=created
        self.samples.followLayout=true
        self.samples.canvas:SetFrameStrata("FULLSCREEN")
        if not Current() then return false end
        self.samples.canvas:Hide()
        if not Current() then return false end
        self.drag=module.Positioning:Bind(self.samples.canvas,self.samples.rows,true)
        if not Current() then return false end
    end
    local set=self.samples
    local venue=module.Venues:ForProfile(module.Layout:SizeProfile())
    if set.settingsVenue~=venue then geometry=nil set.settingsVenue=venue end
    local countChanged=module.Samples:SetCount(set,module.Layout:TestCapacity())
    if countChanged==false or not Current() or self.samples~=set then return false end
    module.Positioning:SetRows(self.drag,set.rows)
    if not Current() then return false end
    local entering=not set.canvas:IsShown()
    local rendered
    if geometry and not entering and not countChanged then rendered=module.Samples:RefreshGeometry(set,geometry)
    else rendered=module.Samples:Refresh(set) end
    if not rendered or not Current() or self.samples~=set then return false end
    module.Positioning:Place(self.drag,set.offsetX,set.offsetY)
    if not Current() then return false end
    set.canvas:Show()
    if not Current() then return false end
    local controls=ControlOperation(self,Current)
    if not controls then return false end
    if not self:SizeControls(set.canvas,controls.current)or not controls.current()then return false end
    if not self:MoveControls(set.canvas,self.drag,Current)or not Current()then return false end
    module.Positioning:SetActive(self.drag,true)
    if not Current() then return false end
    if entering and not module.Samples:Enter(set) then return false end
    return Current()
end

-- Battleground Targets Forever: the game's own party/raid frames step aside
-- (alpha only: no protected calls, nothing to taint) while the duel frame is
-- being sized; they come back as they were.
local GROUP_FRAMES={"CompactPartyFrame","PartyFrame","CompactRaidFrameContainer"}
local hiddenGroupFrames
-- The game re-sets a member's alpha (range fading); keep it faded and
-- remember the latest value for the restore.
local hooked,refading=setmetatable({},{__mode="k"}),false
local function Refade(object,alpha)
    if refading or not hiddenGroupFrames or hiddenGroupFrames[object]==nil then return end
    if not issecretvalue(alpha) and type(alpha)=="number" and alpha~=0 then hiddenGroupFrames[object]=alpha end
    refading=true
    pcall(object.SetAlpha,object,0)
    refading=false
end
local function Fade(object)
    if type(object)~="table" or type(object.GetAlpha)~="function" then return end
    if hiddenGroupFrames[object]~=nil then
        -- Already ours: put it back to zero if something lifted it unseen.
        local ok,alpha=pcall(object.GetAlpha,object)
        if not ok or issecretvalue(alpha) or alpha~=0 then
            refading=true
            pcall(object.SetAlpha,object,0)
            refading=false
        end
        return
    end
    local ok,alpha=pcall(object.GetAlpha,object)
    if ok and not issecretvalue(alpha) and type(alpha)=="number" then
        hiddenGroupFrames[object]=alpha
        if not hooked[object] then
            hooked[object]=true
            pcall(hooksecurefunc,object,"SetAlpha",Refade)
            -- Range fading in a live duel goes through the boolean setter.
            if type(object.SetAlphaFromBoolean)=="function" then
                pcall(hooksecurefunc,object,"SetAlphaFromBoolean",function(self)
                    if refading or not hiddenGroupFrames or hiddenGroupFrames[self]==nil then return end
                    refading=true
                    pcall(self.SetAlpha,self,0)
                    refading=false
                end)
            end
        end
        pcall(object.SetAlpha,object,0)
    end
end
-- Other addons (e.g. BetterBlizzFrames' health background) can add pieces
-- that ignore the parent's alpha: fade those too.
local function FadeDetached(frame,depth)
    if depth>4 or type(frame)~="table" then return end
    local function Each(...)
        for index=1,select("#",...) do
            local child=select(index,...)
            if type(child)=="table" then
                local ok,ignores=pcall(child.IsIgnoringParentAlpha,child)
                if ok and ignores==true then Fade(child) end
                if type(child.GetChildren)=="function" then FadeDetached(child,depth+1) end
            end
        end
    end
    if type(frame.GetRegions)=="function" then Each(frame:GetRegions()) end
    if type(frame.GetChildren)=="function" then Each(frame:GetChildren()) end
end
-- Other addons' icons pinned to a faded member (e.g. MiniAuras) go too.
local function FadePinned()
    for index=1,80 do
        local container=_G["MiniAuras_Container_"..index]
        if type(container)=="table" and type(container.GetPoint)=="function" then
            local ok,_,relative=pcall(container.GetPoint,container,1)
            if ok and relative~=nil and hiddenGroupFrames[relative]~=nil then Fade(container) end
        end
    end
end
-- Members can appear (or be rebuilt) after the fade began: scan again.
local function FadeScan()
    if not hiddenGroupFrames then return end
    local members={}
    for _,name in ipairs(GROUP_FRAMES) do members[#members+1]=_G[name] end
    for index=1,5 do members[#members+1]=_G["CompactPartyFrameMember"..index] end
    for index=1,40 do members[#members+1]=_G["CompactRaidFrame"..index] end
    for _,frame in ipairs(members) do
        if type(frame)=="table" then
            Fade(frame)
            pcall(FadeDetached,frame,0)
        end
    end
    -- The member's own pieces (its dark background, BetterBlizzFrames' health
    -- background, the selection highlight, the bars) are faded one by one
    -- too, so nothing shows even if the game lifts the member's alpha.
    for index=1,5 do
        local member=_G["CompactPartyFrameMember"..index]
        if type(member)=="table" then
            for _,key in ipairs({"background","bbfHealthBackground","selectionHighlight","healthBar","powerBar",
                "TempMaxHealthLoss","aggroHighlight"}) do
                if type(member[key])=="table" then Fade(member[key]) end
            end
            for _,suffix in ipairs({"Background","SelectionHighlight","HealthBar","PowerBar","TempMaxHealthLoss"}) do
                local piece=_G["CompactPartyFrameMember"..index..suffix]
                if type(piece)=="table" then Fade(piece) end
            end
            local ok,regions=pcall(function() return {member:GetRegions()} end)
            if ok then for _,region in ipairs(regions) do Fade(region) end end
        end
    end
    pcall(FadePinned)
end
local fadeTicker
local function SetGroupFramesHidden(hidden)
    if hidden then
        if hiddenGroupFrames then FadeScan() return end
        hiddenGroupFrames={}
        FadeScan()
        if not fadeTicker then fadeTicker=C_Timer.NewTicker(0.5,FadeScan) end
    elseif hiddenGroupFrames then
        if fadeTicker then fadeTicker:Cancel() fadeTicker=nil end
        local restore=hiddenGroupFrames
        hiddenGroupFrames=nil
        for frame,alpha in pairs(restore) do pcall(frame.SetAlpha,frame,alpha) end
    end
end
module.SetGroupFramesHidden=SetGroupFramesHidden

UI:RegisterTestParticipant("raidframes", function(active,venue)
    SetGroupFramesHidden(active and venue=="dueling" or module.NativeFrames.duelFaded==true or module.NativeFrames.hidden==true)
    if not active or not module.Venues:Get("raidframes.common.enabled",venue)
        or not core.IsRaidFrameInstanceAllowed() or not core.CanUseSuiteTest() then
        Showcase:Stop() module.Layout:ClearTestProfile() return
    end
    -- Option refreshes repeat the suite intent. Its own settings and event
    -- callbacks already update an active holder. A changed suite venue also
    -- selects its matching raid specimen while retaining the same row pool.
    if Showcase.wanted and Showcase.venue==venue then return end
    local intent={}
    Showcase._intent=intent
    Showcase.wanted, Showcase.venue = true, venue
    local changed=module.Layout:SetTestVenue(venue)
    if Showcase._intent~=intent then return end
    UI:Defer("raidframes.testMode", function()
        if Showcase._intent~=intent or not Showcase.wanted then return end
        local geometry=changed and {size=true,layout=true,position=true} or nil
        if changed then
            -- The real frames are Test Mode's subject only in a group. Alone
            -- they stay hidden and the samples need nothing from them, so a
            -- profile of another venue leaves their rows with the layout and
            -- auras they have (RaidFrames/Runtime.lua, OnProfileVenue); the
            -- open editor is still told, as their refresh told it. A profile
            -- of their own venue is followed as before: no aura pass.
            if IsInRaid() or IsInGroup() or module.Runtime:OnProfileVenue() then module.Runtime:Refresh()
            else core.RefreshUIRaidSizeProfile() end
        end
        if Showcase._intent~=intent or not Showcase.wanted then return end
        Showcase:Refresh(geometry)
    end)
end)

local previousSettings = core.OnSettingsChanged
function core.OnSettingsChanged(generation, sections)
    if previousSettings then previousSettings(generation, sections) end
    if module.Venues:Sections(sections) or sections and sections["core.shared"] then
        local paths=module.Venues:Relevant(core.GetChangedSettingPaths and core.GetChangedSettingPaths(sections),core.GetSuiteTestVenue())
        if paths and not next(paths) then return end
        local colours=module.Samples:ColourChanges(paths)
        if colours then
            if Showcase.active and Showcase.samples then module.Samples:RefreshColours(Showcase.samples,colours) end
        else Showcase:Refresh(module.Samples:GeometryChanges(paths)) end
    end
end