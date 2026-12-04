local _,private=...
local UI=private.facade.UI
local ROOT="Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\"
local SIZE,TIME,ASPECT=11,1.10,.662
local ARRIVE=6+SIZE*1.40*ASPECT/2
local TRAVEL=1.60*SIZE

function UI:NewTag(anchor,...)
    assert(self==UI and select("#",...)==0 and not issecretvalue(anchor)
        and(type(anchor)=="table"or type(anchor)=="userdata"),
        "BlitzFramesTwo Beta: explicit managed marker anchor required")
    local Scene=private.MenuScene
    local scene=Scene:Of(anchor)
    local construction=Scene:CaptureLease(scene)
    Scene:ReadPublic(scene,anchor)
    if anchor._newTag then
        local owner=anchor._newTag._markerOwner
        assert(owner and owner.scene==scene and owner.anchor==anchor,
            "BlitzFramesTwo Beta: marker cache owner changed")
        assert(not owner.building,"BlitzFramesTwo Beta: marker construction reentered")
        return anchor._newTag
    end
    local parent=anchor:GetParent()
    assert(construction()and Scene:Of(parent)==scene,
        "BlitzFramesTwo Beta: marker parent scene required")
    local tag=CreateFrame("Frame",nil,parent)
    tag:Hide();tag:SetAlpha(0)
    Scene:Bind(scene,tag)
    local owner={scene=scene,anchor=anchor,groups={},building=true}
    tag._markerOwner=owner
    anchor._newTag=tag
    local arm,armIntent,run,action,paintLease
    local desiredAlpha
    local function Current(own)
        if action~=own or run~=own or arm~=own.arm then return false end
        local current=own.current()and own.arm.current()
            and(not own.preparing or own.layoutCurrent())
        return current and action==own and run==own and arm==own.arm
    end
    local function Stop(own)
        action=own;run=nil;paintLease=nil

        local function Attempt(fn)
            if action~=own then return end
            fn()

        end
        for _,record in ipairs(owner.groups)do
            Attempt(function()record.first:SetScript("OnFinished",nil)end)
            Attempt(function()record.first:Stop()end)
            Attempt(function()record.loop:Stop()end)
            Attempt(function()record.texture:SetAlpha(0)end)
        end
        Attempt(function()tag:SetAlpha(0)end)

        return action==own
    end
    local function Guard(own,fn)
        local a, b = fn()

        return a,b
    end
    local function Group(texture,repeatLoop)
        local group=texture:CreateAnimationGroup()
        local record={group=group}
        group:SetLooping(repeatLoop and "REPEAT"or"NONE")
        record.move=group:CreateAnimation("Translation")
        record.grow=group:CreateAnimation("Scale")
        record.fade=group:CreateAnimation("Alpha")
        record.grow:SetOrigin("CENTER",0,0)
        record.grow:SetScaleTo(1,1)
        record.fade:SetToAlpha(0)
        return record
    end
    local function Configure(record,phase,current)
        local function Write(object,method,...)
            if not current()then return false end
            object[method](object,...)
            return current()
        end
        local duration=TIME*(1-phase)
        if not Write(record.move,"SetDuration",duration)then return false end
        if not Write(record.move,"SetOffset",-TRAVEL*(1-phase),0)then return false end
        if not Write(record.grow,"SetDuration",duration)then return false end
        local scale=(.62+.78*phase)/1.40
        if not Write(record.grow,"SetScaleFrom",scale,scale)then return false end
        if not Write(record.fade,"SetDuration",duration)then return false end
        return Write(record.fade,"SetFromAlpha",1-phase)
    end
    do (function()
        desiredAlpha=anchor:GetAlpha()
        assert(construction(),"BlitzFramesTwo Beta: marker construction cancelled")
        tag:SetSize(1,1);tag:SetPoint("CENTER",anchor,"CENTER",0,0);tag:EnableMouse(false)
        local text=private.NewMenuCopy(tag,"NEW",{kind="menu",size=18,flags="OUTLINE",fit="none",public=true},false)
        text:SetTextColor(.35,.65,1);text:SetWordWrap(false)
        text:SetPoint("LEFT",anchor,"RIGHT",ARRIVE+SIZE*1.40*ASPECT/2+TRAVEL+2,0)
        tag.text,tag.anchor=text,anchor
        tag.chevrons={}
        for index=1,3 do
            local texture=tag:CreateTexture(nil,"OVERLAY")
            texture:SetTexture(ROOT.."RevealChevron.tga")
            texture:SetSnapToPixelGrid(false);texture:SetTexelSnappingBias(0)
            texture:SetRotation(math.pi);texture:SetVertexColor(.35,.65,1)
            texture:SetSize(SIZE*1.40,SIZE*1.40);texture:SetAlpha(0)
            local record={texture=texture}
            owner.groups[index]=record;tag.chevrons[index]=texture
            record.initial=Group(texture,false);record.first=record.initial.group
            record.repeating=Group(texture,true);record.loop=record.repeating.group
            assert(Configure(record.repeating,0,construction),"BlitzFramesTwo Beta: marker construction cancelled")
        end
        Scene:AddMetrics(scene,function(_,MetricsCurrent)
            local captured=arm
            if not captured or not MetricsCurrent()then return end
            local stopped={}
            local value = Stop(stopped)

            if not value or arm~=captured or not MetricsCurrent()then return end
            local own={arm=captured,current=Scene:CaptureLease(scene),layoutCurrent=MetricsCurrent,preparing=true}
            run,action=own,own
            Guard(own,function()
                Scene:ReadPublic(scene,anchor)
                local width=anchor:GetUnboundedStringWidth()
                if not Current(own)then return end
                assert(not issecretvalue(width)and type(width)=="number"and width==width
                    and width>=0 and width<math.huge,"BlitzFramesTwo Beta: public marker anchor width required")
                anchor:SetWidth(width);if not Current(own)then return end
                local now=GetTime();if not Current(own)then return end
                assert(not issecretvalue(now)and type(now)=="number"and now==now
                    and now>=0 and now<math.huge,"BlitzFramesTwo Beta: public marker start time required")
                for index,record in ipairs(owner.groups)do
                    if not Current(own)then return end
                    local phase=(now/TIME+(index-1)/3)%1
                    record.texture:ClearAllPoints();if not Current(own)then return end
                    record.texture:SetPoint("CENTER",anchor,"RIGHT",ARRIVE+TRAVEL*(1-phase),0)
                    if not Current(own)then return end
                    if not Configure(record.initial,phase,function()return Current(own)end)then return end
                    local completed=false
                    record.first:SetScript("OnFinished",function()
                        if completed or not Current(own)then return end
                        completed=true
                        Guard(own,function()
                            record.texture:ClearAllPoints();if not Current(own)then return end
                            record.texture:SetPoint("CENTER",anchor,"RIGHT",ARRIVE+TRAVEL,0)
                            if not Current(own)then return end
                            record.texture:SetAlpha(1);if not Current(own)then return end
                            record.loop:Play()
                        end)
                    end)
                    if not Current(own)then return end
                    record.texture:SetAlpha(1);if not Current(own)then return end
                    record.first:Play();if not Current(own)then return end
                end
                if not Current(own)then return end
                own.preparing=false;own.layoutCurrent=nil
                paintLease=function()return Current(own)end
                if Current(own)then tag:SetAlpha(desiredAlpha)end
            end)
        end)
        local function Arm(current)
            if not current()then return end
            local own={current=current};arm,armIntent=own,own
            Scene.Include(Scene, scene, text, true)

        end
        UI:OnDeactivate(tag,function()
            local retired={};arm,armIntent=nil,retired
            local stopped={}
            Stop(stopped)

            if armIntent==retired then Scene.Include(Scene, scene, text, false)end

        end,function(_,current)Arm(current)end)
        local nativeAlpha=anchor.SetAlpha
        anchor.SetAlpha=function(self,alpha)
            local lease=Scene:CaptureLease(scene)
            local own,captured={},action;owner.alphaRequest=own;desiredAlpha=alpha
            do (function()
                nativeAlpha(self,alpha)
                if owner.alphaRequest==own and lease()and action==captured and paintLease and paintLease()then
                    tag:SetAlpha(desiredAlpha)
                end
            end)() end

        end
        tag:Show()
        if not arm and private.IsUIPageActive(tag)then
            Arm(function()return private.IsUIPageActive(tag)end)
        end
        assert(construction(),"BlitzFramesTwo Beta: marker construction cancelled")
    end)() end
    owner.building=false

    return tag
end