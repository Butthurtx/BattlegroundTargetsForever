local _, private = ...
local UI = private.facade.UI

-- The authored rules use two linear gradients, not a stretched glow asset.
-- Build once with the owning page/tooltip; no regions or colours on hover.
local function RuleHalves(parent, layer, clear, peak)
    local left = parent:CreateTexture(nil, layer)
    local right = parent:CreateTexture(nil, layer)
    left:SetColorTexture(1, 1, 1, 1)
    right:SetColorTexture(1, 1, 1, 1)
    left:SetHeight(1)
    right:SetHeight(1)
    left:SetGradient("HORIZONTAL", clear, peak)
    right:SetGradient("HORIZONTAL", peak, clear)
    return left, right
end

function private.AddUIDoubleRule(parent, y)
    local clear = CreateColor(0.85, 0.66, 0.22, 0)
    for index = 1, 2 do
        local left, right = RuleHalves(parent, "ARTWORK", clear,
            CreateColor(0.85, 0.66, 0.22, index == 1 and 0.55 or 0.22))
        local offset = y - (index - 1) * 3
        left:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, offset)
        left:SetPoint("TOPRIGHT", parent, "TOP", 0, offset)
        right:SetPoint("TOPLEFT", parent, "TOP", 0, offset)
        right:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, offset)
    end
end

function private.AddUIKeybindRule(label)
    local Scene=assert(private.MenuScene,"BlitzFramesTwo Beta: keybind menu scene required")
    local scene=Scene:Of(label)
    Scene:ReadPublic(scene,label)
    local parent = label:GetParent()
    assert(Scene:Of(parent)==scene,"BlitzFramesTwo Beta: keybind parent ownership mismatch")
    local rule = CreateFrame("Frame", nil, parent)
    Scene:Bind(scene,rule)
    rule:SetFrameLevel(math.max(parent:GetFrameLevel() - 1, 1))
    rule:SetSize(1, 1)
    rule:EnableMouse(false)
    rule:SetPoint("TOP", label, "BOTTOM", 0, -3)
    local left, right = RuleHalves(rule, "BACKGROUND",
        CreateColor(0.95, 0.78, 0.34, 0),
        CreateColor(0.95, 0.78, 0.34, 0.65 * 0.85))
    left:SetPoint("TOPLEFT", rule, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMRIGHT", rule, "BOTTOM", 0, 0)
    right:SetPoint("TOPLEFT", rule, "TOP", 0, 0)
    right:SetPoint("BOTTOMRIGHT", rule, "BOTTOMRIGHT", 0, 0)
    rule.leftHalf, rule.rightHalf = left, right
    rule._menuScene,rule._menuLabel=scene,label
    Scene:AddGeometry(scene,function(_,current)
        Scene:ReadPublic(scene,label)
        if not current()then return end
        local width=label:GetUnboundedStringWidth()
        if not current()then return end
        assert(not issecretvalue(width)and type(width)=="number"and width==width
            and width>=0 and width<math.huge,"BlitzFramesTwo Beta: public keybind width required")
        if rule._menuHeading then
            local budget=assert(rule._menuHeadingWidth,
                "BlitzFramesTwo Beta: authored keybind heading width required")
            local full=math.min(math.ceil(width)+4,budget)
            local previous=label:GetWidth()
            if not current()then return end
            if previous~=full then label:SetWidth(full)end
            if not current()then return end
        end
        local previous=rule:GetWidth()
        if not current()then return end
        if previous~=width*1.25 then rule:SetWidth(width*1.25)end
    end)
    return rule
end

-- A60: shared heading treatment for key captures and interaction switches.
-- Scope is explicit: a profile-backed choice must not claim account ownership.
local headingOwners=setmetatable({}, {__mode="k"})
local function ApplyHeading(control,label,Scene,scene,owner,request)
    local function current()
        return owner.current==request and owner.pending==nil and owner.latest==request.accountWide and request.lease()
    end
    if not current()then return false,"cancelled"end
    local rule=control._bindingRule
    if not rule then
        rule=private.AddUIKeybindRule(label)
        control._bindingRule=rule
        control._optionRegions[#control._optionRegions+1]=rule
    end
    if not current()then return false,"superseded"end
    assert(rule._menuScene==scene and rule._menuLabel==label,
        "BlitzFramesTwo Beta: keybind rule ownership mismatch")
    if not owner.headingStyled then
        local width=label:GetWidth()
        assert(not issecretvalue(width)and type(width)=="number"and width>0 and width<math.huge,
            "BlitzFramesTwo Beta: public keybind heading budget required")
        if not Scene:Geometry(scene,function(mutationCurrent)
            if not current()or not mutationCurrent()then return end
            rule._menuHeading=true
            rule._menuHeadingWidth=width
            label:SetWordWrap(false)
            if not current()or not mutationCurrent()then return end
            label:SetTextColor(1,.92,.72,1)
        end)then return false,"cancelled"end
        if not current()then return false,"superseded"end
        Scene:SetPolicy(scene,label,{kind="menu",size=private.OPTION_TEXT_SIZE,flags="",fit="single",public=true,width=function()return width end})
        if not current()then return false,"superseded"end
        owner.headingStyled=true
    end
    if request.accountWide and not control._bindingScope then
        local scope,status=private.NewMenuCopy(label:GetParent(),"Account Wide",
            {kind="menu",size=10,flags="",fit="none",public=true},true)
        if scope==nil then return false,status end
        -- Publish before any later native call. Reentrant requests are queued
        -- by this same owner and cannot allocate a second account copy.
        control._bindingScope=scope
        control._optionRegions[#control._optionRegions+1]=scope
    end
    if not current()then return false,"superseded"end
    local scope=control._bindingScope
    if scope then
        assert(Scene:Of(scope)==scene,"BlitzFramesTwo Beta: account copy ownership mismatch")
        if request.accountWide and not owner.scopeStyled then
            scope:SetPoint("LEFT",label,"RIGHT",14,0)
            if not current()then return false,"superseded"end
            scope:SetTextColor(.65,.63,.59)
            if not current()then return false,"superseded"end
            owner.scopeStyled=true
        end
        Scene:Include(scene,scope,request.accountWide)
        if not current()then return false,"superseded"end
        scope:SetShown(request.accountWide)
        if not current()then return false,"superseded"end
    end
    return true,"applied"
end
function UI:KeybindHeading(control,label,accountWide)
    assert(self==UI and not issecretvalue(accountWide)and type(accountWide)=="boolean",
        "BlitzFramesTwo Beta: explicit keybind label/account scope required")
    local Scene=assert(private.MenuScene,"BlitzFramesTwo Beta: keybind menu scene required")
    local scene=Scene:Of(label)
    assert(Scene:Of(control)==scene,"BlitzFramesTwo Beta: keybind control ownership mismatch")
    Scene:ReadPublic(scene,label)
    local owner=headingOwners[control]
    if not owner then owner={scene=scene,label=label};headingOwners[control]=owner end
    assert(owner.scene==scene and owner.label==label,"BlitzFramesTwo Beta: keybind heading owner mismatch")
    local request={accountWide=accountWide,lease=Scene:CaptureLease(scene)}
    owner.latest=accountWide
    if owner.busy then
        if owner.current and owner.current.accountWide==accountWide and owner.current.lease()then owner.pending=nil
        else owner.pending=request end
        return label,false,"deferred"
    end
    owner.pending,owner.busy=request,true
    local applied,status
    do (function()
        while owner.pending do
            local nextRequest=owner.pending;owner.pending=nil;owner.current=nextRequest
            applied,status=ApplyHeading(control,label,Scene,scene,owner,nextRequest)
        end
    end)() end
    owner.current,owner.pending,owner.busy=nil,nil,false

    return label,applied,status
end

-- One art-construction owner for both treatments. Reserve it before any native
-- allocation; a reentrant/failed constructor is a real failure requiring the
-- constructing view to hide/dispose, never a partially cached successful band.
local function ReadHeader(current,object,method,...)
    if not current()then return false end
    local a,b,c,d,e=object[method](object,...)
    if not current()then return false end
    return true,a,b,c,d,e
end
local function WriteHeader(current,object,method,...)
    if not current()then return false end
    object[method](object,...)
    return current()
end
local function PublicCoordinate(value)
    assert(not issecretvalue(value)and type(value)=="number"and value==value
        and value>-math.huge and value<math.huge,"BlitzFramesTwo Beta: finite public header coordinate required")
    return value
end
local function PublicDimension(value)
    assert(PublicCoordinate(value)>=0,"BlitzFramesTwo Beta: nonnegative public header dimension required")
    return value
end
function private.OwnUIHeader(target,label,clickable,key,kind,build)
    assert(not issecretvalue(clickable)and type(clickable)=="boolean"
        and not issecretvalue(key)and(key==false or type(key)=="string"),
        "BlitzFramesTwo Beta: explicit header label, interaction and authored icon key required")
    local Scene=assert(private.MenuScene,"BlitzFramesTwo Beta: header scene required")
    local scene=Scene:Of(label)
    assert(Scene:Of(target)==scene,"BlitzFramesTwo Beta: header target ownership mismatch")
    Scene:ReadPublic(scene,label)
    local owner=target._uiHeaderDecoration
    if owner then
        assert(owner.scene==scene and owner.label==label and owner.clickable==clickable
            and owner.key==key and owner.kind==kind,"BlitzFramesTwo Beta: header ownership changed")
        assert(not owner.building,"BlitzFramesTwo Beta: header construction reentered")
        return owner.band
    end
    assert(target._headerBand==nil,"BlitzFramesTwo Beta: unknown header art owner")
    owner={scene=scene,target=target,label=label,clickable=clickable,key=key,kind=kind,building=true}
    target._uiHeaderDecoration=owner
    local current=Scene:CaptureLease(scene)
    local band = (function()
        local valid,parent=ReadHeader(current,target,"GetParent")
        assert(valid and Scene:Of(parent)==scene,"BlitzFramesTwo Beta: header parent ownership required")
        owner.parent=parent
        local made=build(owner,current,ReadHeader,WriteHeader)
        assert(current(),"BlitzFramesTwo Beta: header construction cancelled")
        return made
    end)()
    owner.building=false

    owner.band=band;target._headerBand=band
    return band
end

function UI:DecorateHeader(target,label,clickable,key)
    assert(self==UI,"BlitzFramesTwo Beta: header UI receiver required")
    return private.OwnUIHeader(target,label,clickable,key,"adaptive",function(owner,current,Read,Write)
        if owner.parent._uiTargetsSheetPane then
            return private.BuildMinimalHeaderArt(owner,current,Read,Write)
        end
        local Scene=private.MenuScene
        local function write(object,method,...)
            assert(Write(current,object,method,...),"BlitzFramesTwo Beta: header construction cancelled")
        end
        local function read(object,method,...)
            local ok,value=Read(current,object,method,...)
            assert(ok,"BlitzFramesTwo Beta: header construction cancelled")
            return value
        end
        local parent=owner.parent
        assert(current(),"BlitzFramesTwo Beta: header construction cancelled")
        local band=CreateFrame("Frame",nil,parent)
        assert(current(),"BlitzFramesTwo Beta: header construction cancelled")
        Scene:Bind(owner.scene,band)
        local level=read(target==label and parent or target,"GetFrameLevel")
        write(band,"SetFrameLevel",math.max(PublicDimension(level)-1,1))
        write(band,"SetSize",1,1)
        local visual=CreateFrame("Frame",nil,band)
        Scene:Bind(owner.scene,visual)
        visual:SetSize(1,1)visual:SetPoint("CENTER")visual:EnableMouse(false)
        band:HookScript("OnSizeChanged",function(_,w,h)visual:SetSize(w,h)end)
        if clickable then private.BindUIFeedbackVisual(band,visual)end
        band.parts={}
        for index=1,4 do
            local line=read(visual,"CreateTexture",nil,"BACKGROUND")
            write(line,"SetTexture","Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga")
            band.parts[index]=line
        end
        band.platform=read(visual,"CreateTexture",nil,"BACKGROUND")
        write(band.platform,"SetTexture","Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga")
        band.rest={CreateColor(.95,.78,.34,0),CreateColor(.95,.78,.34,.65*.85),
            CreateColor(.52,.40,.16,.26),CreateColor(.20,.15,.07,0)}
        function band:Tint(hover)
            local lease=Scene:CaptureLease(owner.scene)
            local c=self.rest
            if not Write(lease,self.parts[1],"SetGradient","HORIZONTAL",c[1],c[2])then return false end
            if not Write(lease,self.parts[2],"SetGradient","HORIZONTAL",c[2],c[1])then return false end
            if not Write(lease,self.parts[3],"SetGradient","HORIZONTAL",c[1],c[2])then return false end
            if not Write(lease,self.parts[4],"SetGradient","HORIZONTAL",c[2],c[1])then return false end
            if not Write(lease,self.platform,"SetGradient","VERTICAL",c[3],c[4])then return false end
            if target._setToggleHover then target._setToggleHover(hover)end
            if clickable then private.SetUIFeedback(band,hover,false)end
            return lease()
        end
        assert(current()and band:Tint(false)and current(),"BlitzFramesTwo Beta: header construction cancelled")
        write(band,"EnableMouse",clickable)
        if clickable then
            for _,part in ipairs(band.parts)do
                private.BindUIFeedbackColour(band,part,"GetVertexColor","SetVertexColor")
            end
            private.BindUIFeedbackColour(band,band.platform,"GetVertexColor","SetVertexColor")
            local halo=visual:CreateTexture(nil,"BACKGROUND")
            halo:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\nav_glow.tga")
            halo:SetAllPoints(visual)halo:SetBlendMode("ADD")
            private.BindUIFeedbackPaint(band,function(state)halo:SetAlpha(state.look.glow)end)
            write(band,"SetScript","OnMouseUp",function()private.SetUIFeedback(band,band._feedback.hovered,false)end)
            write(band,"HookScript","OnHide",function()private.ResetUIFeedback(band)end)
            write(band,"SetScript","OnEnter",function()band:Tint(target:IsEnabled())end)
            write(band,"SetScript","OnLeave",function()band:Tint(target:IsEnabled()and target:IsMouseOver())end)
            write(band,"SetScript","OnMouseDown",function()if target:IsEnabled()then private.SetUIFeedback(band,true,true);target:Click()end end)
            write(target,"HookScript","OnEnter",function()band:Tint(target:IsEnabled())end)
            write(target,"HookScript","OnLeave",function()band:Tint(target:IsEnabled()and band:IsMouseOver())end)
            write(target,"HookScript","OnHide",function()band:Tint(false)end)
            write(target,"HookScript","OnDisable",function()private.ResetUIFeedback(band)end)
            private.FeedbackMotion:Refresh(band._feedback)
        end
        write(label,"SetTextColor",1,.92,.72,1)
        label._headerPlatform=band.platform
        Scene:AddMetrics(owner.scene,function(_,affine)
            Scene:ReadPublic(owner.scene,label)
            local ok,width=Read(affine,label,"GetStringWidth");if not ok then return end
            width=PublicDimension(width)
            local ok,height=Read(affine,label,"GetStringHeight");if not ok then return end
            height=PublicDimension(height)
            local extent=0
            if target._togglePill then
                local ok,_,_,_,gap=Read(affine,label,"GetPoint",1);if not ok then return end
                local ok,targetWidth=Read(affine,target,"GetWidth");if not ok then return end
                extent=PublicCoordinate(gap)+PublicDimension(targetWidth)/2+17
            end
            -- Preserve the caller's natural/wrapped constraint. Measuring and
            -- then changing label width would invalidate the height just read.
            width=width+extent
            local centre=-extent/2
            if not Write(affine,band,"ClearAllPoints")then return end
            if not Write(affine,band,"SetPoint","CENTER",label,"CENTER",centre,0)then return end
            if not Write(affine,band,"SetSize",width*1.2,height+16)then return end
            for index=1,4 do
                local line=band.parts[index]
                if not Write(affine,line,"ClearAllPoints")then return end
                if not Write(affine,line,"SetSize",width*.55,1)then return end
                local upper,left=index<=2,index%2==1
                if not Write(affine,line,"SetPoint",(upper and "BOTTOM"or"TOP")..(left and"RIGHT"or"LEFT"),
                    visual,"CENTER",0,upper and height/2+4 or -height/2-4)then return end
            end
            local platform=band.platform
            if not Write(affine,platform,"ClearAllPoints")then return end
            if not Write(affine,platform,"SetSize",width*1.2,16)then return end
            if not Write(affine,platform,"SetPoint","TOP",visual,"CENTER",0,-height/2+12)then return end
            if not Write(affine,platform,"SetVertexOffset",1,width*.24,0)then return end
            Write(affine,platform,"SetVertexOffset",3,-width*.24,0)
        end)
        return band
    end)
end