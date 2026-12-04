local _,private=...
assert(private.StyleUIChromeButton==nil and private.StyleMinimalButton==nil and private.NewUIChromeLabel==nil,
    "BlitzFramesTwo Beta: chrome owner already exists")
local Locale=assert(private.facade.Locale,"BlitzFramesTwo Beta: locale owner required")
assert(type(private.SetMinimalTexture)=="function"
    and type(private.NewUIFeedbackVisual)=="function","BlitzFramesTwo Beta: chrome construction owners required")
local LABEL={.80,.78,.74}

local function NewChromeLabel(button,labelText,size,width,verbatimPublic)
    assert(not issecretvalue(size)and type(size)=="number",
        "BlitzFramesTwo Beta: explicit chrome caption size required")
    assert(not issecretvalue(width)and type(width)=="function"and not issecretvalue(verbatimPublic)
        and type(verbatimPublic)=="boolean","BlitzFramesTwo Beta: explicit chrome width/publicness required")
    local Scene=assert(private.MenuScene,"BlitzFramesTwo Beta: chrome menu scene required")
    local NewLabel=assert(private.NewMenuLabel,"BlitzFramesTwo Beta: chrome native label factory required")
    local scene=Scene:Of(button)
    local function Recipe(kind,public)
        if public then return{kind=kind,size=size,flags="",fit="single",public=true,width=width}end
        return{kind=kind,size=size,flags="",fit="none",public=false}
    end
    local function Copy(text)
        assert(not issecretvalue(text)and(text==nil or type(text)=="string"),
            "BlitzFramesTwo Beta: chrome copy must be public authored text")
        if text==nil then return ""end
        return Locale:Resolve(text)
    end
    local initial=Copy(labelText)
    local label,status=NewLabel(button,Recipe("menu",true),true)
    if label==nil then return nil,status end
    do (function()
        label:SetWordWrap(false)
        Scene:SetText(scene,label,initial)
    end)() end

    local mode,intent="copy",{}
    local function SetMode(request,nextMode)
        if mode~=nextMode then
            mode=nextMode
            local recipe
            if nextMode=="copy"then recipe=Recipe("menu",true)
            else recipe=Recipe("game",verbatimPublic)end
            Scene.SetPolicy(Scene, scene, label, recipe)

        end
        return intent==request
    end
    function button:SetText(text)
        local value=Copy(text)
        local request={};intent=request
        -- Replace an opaque prior value BEFORE promoting the desired policy.
        Scene:SetText(scene,label,value)
        if intent==request then SetMode(request,"copy")end
    end
    function button:SetVerbatimText(text)
        if verbatimPublic then
            assert(not issecretvalue(text)and(text==nil or type(text)=="string"or type(text)=="number"),
                "BlitzFramesTwo Beta: public chrome caption required")
            if text==nil then text=""end
        end
        local request={};intent=request
        if verbatimPublic then
            Scene:SetText(scene,label,text)
            if intent==request then SetMode(request,"verbatim")end
        else
            -- Secret values go straight to the captured native sink only.
            if SetMode(request,"verbatim")then Scene:SetText(scene,label,text)end
        end
    end
    function button:GetText()return Scene:ReadPublic(scene,label)end
    return label
end

local function Visual(button,label,policy)
    local visual
    if policy=="standalone"then visual=private.NewStandaloneFeedbackVisual(button,button:GetWidth(),button:GetHeight())
    else visual=private.NewUIFeedbackVisual(button,button:GetWidth(),button:GetHeight())end
    label:SetParent(visual) label:ClearAllPoints()
    private.BindUIFeedbackColour(button,label,"GetTextColor","SetTextColor")
    return visual
end

local function BindPointer(button)
    local hovered,pressed=false,false
    local function Paint()private.SetUIFeedback(button,hovered,pressed)end
    local function Rest()hovered,pressed=false,false;Paint()end
    button:SetScript("OnEnter",function()if button:IsEnabled()then hovered=true;Paint()end end)
    button:SetScript("OnLeave",Rest)
    button:HookScript("OnMouseDown",function(_,key)
        if key=="LeftButton"and button:IsEnabled()then pressed=true;Paint()end
    end)
    button:HookScript("OnMouseUp",function()pressed=false;Paint()end)
    button:HookScript("OnHide",Rest)
    button:HookScript("OnDisable",function()hovered,pressed=false,false;private.ResetUIFeedback(button)end)
    private.facade.UI:OnDeactivate(button,function()hovered,pressed=false,false;private.ResetUIFeedback(button)end)
end

function private.StyleMinimalButton(button,label,action,policy)
    assert(policy==nil or policy=="standalone"or policy=="manual","BlitzFramesTwo: explicit feedback input policy required")
    assert(type(label.SetText)=="function","BlitzFramesTwo: owned chrome label required")
    if button.SetBackdrop then button:SetBackdrop(nil)end
    local visual=Visual(button,label,policy)
    local art=visual:CreateTexture(nil,"BACKGROUND")
    private.SetMinimalTexture(art,action and "Test"or"Field")
    art:SetAllPoints(visual)
    label:SetPoint("LEFT",visual,"LEFT",12,0)label:SetPoint("RIGHT",visual,"RIGHT",-30,0)
    label:SetJustifyH("LEFT")
    if action then label:ClearAllPoints()label:SetPoint("CENTER",visual,"CENTER")label:SetJustifyH("CENTER")end
    local glow=visual:CreateTexture(nil,"ARTWORK")
    glow:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\nav_glow.tga")
    glow:SetPoint("TOPLEFT",visual,"TOPLEFT",3,-3)glow:SetPoint("BOTTOMRIGHT",visual,"BOTTOMRIGHT",-3,3)
    glow:SetBlendMode("ADD")
    private.BindUIFeedbackColour(button,art,"GetVertexColor","SetVertexColor")
    private.BindUIFeedbackPaint(button,function(state)
        glow:SetAlpha(state.look.glow)art:SetAlpha(.8+.2*state.look.glow/private.FeedbackMotion.hoverGlow)
    end)
    button._label,button._minimalArt=label,art
    if policy~="manual"then BindPointer(button)end
    private.FeedbackMotion:Refresh(button._feedback)
end

local function StyleChromeButton(button, label,policy)
    assert(policy==nil or policy=="standalone"or policy=="manual","BlitzFramesTwo: explicit feedback input policy required")
    assert(not issecretvalue(label) and (type(label)=="table" or type(label)=="userdata")
        and type(label.SetText)=="function", "BlitzFramesTwo Beta: chrome requires an explicitly owned label")
    if button:GetParent()._uiLandscapePage or button:GetParent()._uiMinimalActions then
        return private.StyleMinimalButton(button, label, true,policy)
    end
    if button:GetParent()._uiTargetsSheetPane then
        return private.StyleMinimalButton(button, label,false,policy)
    end
    if button.SetBackdrop then button:SetBackdrop(nil)end
    local visual=Visual(button,label,policy)
    visual:SetBackdrop({bgFile="Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga",
        edgeFile="Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\TooltipBorder.tga",edgeSize=8,
        insets={left=2,right=2,top=2,bottom=2}})
    visual:SetBackdropColor(.11,.11,.11,.80)visual:SetBackdropBorderColor(.35,.35,.35,.95)
    private.BindUIFeedbackColour(button,visual,"GetBackdropColor","SetBackdropColor")
    private.BindUIFeedbackColour(button,visual,"GetBackdropBorderColor","SetBackdropBorderColor")
    function button:SetBackdropColor(...)visual:SetBackdropColor(...)end
    function button:SetBackdropBorderColor(...)visual:SetBackdropBorderColor(...)end
    label:SetPoint("CENTER", visual, "CENTER", 0, 0)
    label:SetJustifyH("CENTER")
    label:SetTextColor(LABEL[1], LABEL[2], LABEL[3], 1)
    local glow = visual:CreateTexture(nil, "OVERLAY", nil, 7)
    glow:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga")
    glow:SetBlendMode("ADD")
    glow:SetPoint("TOPLEFT", visual, "TOPLEFT", 0, 0)
    glow:SetPoint("BOTTOMRIGHT", visual, "BOTTOM", 0, 0)
    local glowRight = visual:CreateTexture(nil, "OVERLAY", nil, 7)
    glowRight:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga")
    glowRight:SetBlendMode("ADD")
    glowRight:SetPoint("TOPLEFT", visual, "TOP", 0, 0)
    glowRight:SetPoint("BOTTOMRIGHT", visual, "BOTTOMRIGHT", 0, 0)
    local clear = CreateColor(0.85, 0.66, 0.22, 0)
    local hoverGlow = CreateColor(0.85, 0.66, 0.22, 0.20)
    glow:SetGradient("HORIZONTAL", clear, hoverGlow)
    glowRight:SetGradient("HORIZONTAL", hoverGlow, clear)
    private.BindUIFeedbackPaint(button,function(state)
        glow:SetAlpha(state.look.glow)glowRight:SetAlpha(state.look.glow)
    end)
    local shadow = visual:CreateTexture(nil, "BACKGROUND", nil, -8)
    shadow:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga")
    shadow:SetPoint("TOPLEFT", visual, "BOTTOMLEFT", -2, 2)
    shadow:SetPoint("TOPRIGHT", visual, "BOTTOMRIGHT", 2, 2)
    shadow:SetHeight(5)
    shadow:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0.35))
    for _, left in ipairs({ true, false }) do
        local side = visual:CreateTexture(nil, "BACKGROUND", nil, -8)
        side:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga")
        side:SetWidth(3)
        if left then
            side:SetPoint("TOPRIGHT", visual, "TOPLEFT", 2, -3)
            side:SetPoint("BOTTOMRIGHT", visual, "BOTTOMLEFT", 2, 2)
            side:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0.20))
        else
            side:SetPoint("TOPLEFT", visual, "TOPRIGHT", -2, -3)
            side:SetPoint("BOTTOMLEFT", visual, "BOTTOMRIGHT", -2, 2)
            side:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, 0.20), CreateColor(0, 0, 0, 0))
        end
    end
    local top = visual:CreateTexture(nil, "OVERLAY")
    top:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga")
    top:SetVertexColor(1, 1, 1, 0.10)
    top:SetPoint("TOPLEFT", visual, "TOPLEFT", 2, -2)
    top:SetPoint("TOPRIGHT", visual, "TOPRIGHT", -2, -2)
    top:SetHeight(1)
    if policy~="manual"then BindPointer(button)end
    private.FeedbackMotion:Refresh(button._feedback)
    button._label = label
    return button
end

private.NewUIChromeLabel=NewChromeLabel
private.StyleUIChromeButton=StyleChromeButton
