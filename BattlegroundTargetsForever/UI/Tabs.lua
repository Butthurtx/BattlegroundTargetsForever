-- Authored tab skin from legacy UI/Framework.lua. Decoration only: no data,
-- settings storage, event listeners or per-frame Lua animation.
local _, private = ...
local ROOT = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\"
local palettesByKind = {}

local function Palette(active,sub)
    local value = active and 0.14 or 0.08
    return {
        CreateColor(value, value, value, 0.55), CreateColor(value, value, value, 0.40),
        CreateColor(0.85, 0.92, 1, active and 0.10 or 0.03), CreateColor(0.85, 0.92, 1, 0),
        CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, active and 0.07 or 0.05),
        CreateColor(1, 0.93, 0.70, active and 0.16 or 0.08), CreateColor(1, 0.93, 0.70, 0),
        CreateColor(1, 0.93, 0.70, (active or sub) and 0.07 or 0.04), CreateColor(1, 0.93, 0.70, 0),
        CreateColor(0.85, 0.66, 0.22, active and (sub and 0.30 or 0.22) or 0.06), CreateColor(0.85, 0.66, 0.22, 0),
        CreateColor(0.85, 0.66, 0.22, 0), CreateColor(0.85, 0.66, 0.22, active and (sub and 0.16 or 0.12) or 0.06),
    }
end

local function PixelFree(region)
    region:SetSnapToPixelGrid(false)
    region:SetTexelSnappingBias(0)
end

function private.StyleUITab(button, label, sub, disabled)
    button:RegisterForClicks("LeftButtonDown")
    local visual=private.NewUIFeedbackVisual(button,button:GetWidth(),button:GetHeight())
    label:SetParent(visual)label:ClearAllPoints()label:SetPoint("CENTER",visual,"CENTER",0,sub and 0 or 1)
    private.BindUIFeedbackColour(button,label,"GetTextColor","SetTextColor")
    local kind = sub and "sub" or "main"
    local palettes = palettesByKind[kind]
    if not palettes then
        palettes = {Palette(false,sub),Palette(true,sub)}
        palettesByKind[kind] = palettes
    end
    local mask = visual:CreateMaskTexture()
    mask:SetTexture(ROOT .. (sub and "SubTabRoundMask.tga" or "TabRoundMask.tga"),
        "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(visual)
    PixelFree(mask)
    local fixedMask=button:CreateMaskTexture()
    fixedMask:SetTexture(ROOT..(sub and "SubTabRoundMask.tga"or"TabRoundMask.tga"),"CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
    fixedMask:SetAllPoints(button)PixelFree(fixedMask)
    local function Layer(layer, level, fraction, edge,fixed)
        local owner=fixed and button or visual
        local texture = owner:CreateTexture(nil, layer, nil, level)
        texture:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga")
        if fraction then
            texture:SetPoint(edge .. "LEFT", owner, edge .. "LEFT", 0, 0)
            texture:SetPoint(edge .. "RIGHT", owner, edge .. "RIGHT", 0, 0)
            texture:SetHeight(button:GetHeight() * fraction)
        else
            texture:SetAllPoints(owner)
        end
        texture:AddMaskTexture(fixed and fixedMask or mask)
        PixelFree(texture)
        return texture
    end
    local face = Layer("BACKGROUND", 0)
    face:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\RaidHealthFill.tga")
    local sheen = Layer("ARTWORK", 2)
    local glass = Layer("ARTWORK", 1, 0.55, "TOP")
    local bloom = Layer("ARTWORK", 0, 0.50, "BOTTOM")
    bloom:SetBlendMode("ADD")
    local ambient = Layer("ARTWORK", 0)
    ambient:SetBlendMode("ADD")
    local recess = Layer("ARTWORK", -1, 0.45, "BOTTOM")
    recess:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.35), CreateColor(0, 0, 0, 0))
    local selected = Layer("OVERLAY",7,2/3,"BOTTOM",true)
    local tail = Layer("OVERLAY",7,1/3,"TOP",true)
    local shade = visual:CreateTexture(nil, "BACKGROUND", nil, -8)
    shade:SetTexture(ROOT .. (sub and "SubTabShade.tga" or "TabShade.tga"))
    shade:SetVertexColor(0, 0, 0, 1)
    shade:SetPoint("TOPLEFT", visual, "TOPLEFT", -2, 2)
    shade:SetPoint("BOTTOMRIGHT", visual, "BOTTOMRIGHT", 2, -2)
    PixelFree(shade)
    local active = false
    local painted
    local function Paint()
        local c = palettes[active and 2 or 1]
        if painted == c then return end
        face:SetGradient("VERTICAL", c[1], c[2])
        sheen:SetGradient("VERTICAL", c[3], c[4])
        glass:SetGradient("VERTICAL", c[5], c[6])
        bloom:SetGradient("VERTICAL", c[7], c[8])
        ambient:SetGradient("VERTICAL", c[9], c[10])
        selected:SetGradient("VERTICAL", c[11], c[12])
        tail:SetGradient("VERTICAL", c[13], c[14])
        glass:SetShown(active)
        bloom:SetShown(active)
        ambient:SetShown(active)
        selected:SetShown(active)
        tail:SetShown(active)
        recess:SetShown(not active)
        recess:SetAlpha(1)
        shade:SetAlpha(active and (sub and 0.36 or 0.40)
            or (sub and 0.12 or 0.14))
        local text = disabled and 0.38 or active and 1 or 0.50
        label:SetTextColor(text, text, text, 1)
        painted = c
    end
    function button:SetSelected(on)
        active = not disabled and on == true
        Paint(false)
    end
    button._tabFace, button._tabShade = face, shade
    button._selected, button._label = selected, label
    button:SetSelected(false)
    if disabled then
        button:Disable()
        button:EnableMouse(false)
        face:SetDesaturated(true)
        face:SetAlpha(0.55)
        return
    end
    for _,region in ipairs({face,sheen,glass,bloom,ambient,recess})do
        private.BindUIFeedbackColour(button,region,"GetVertexColor","SetVertexColor")
    end
    local glow=visual:CreateTexture(nil,"BACKGROUND")
    glow:SetTexture(ROOT.."Home\\nav_glow.tga")glow:SetAllPoints(visual)glow:SetBlendMode("ADD")
    private.BindUIFeedbackPaint(button,function(state)glow:SetAlpha(state.look.glow)end)
    local hovered,pressed=false,false
    local function Refresh()Paint(hovered)private.SetUIFeedback(button,hovered,pressed)end
    local function Rest()hovered,pressed=false,false;Refresh()end
    button:SetScript("OnEnter",function()hovered=true;Refresh()end)
    button:SetScript("OnLeave",Rest)
    button:SetScript("OnMouseDown",function()pressed=true;Refresh()end)
    button:SetScript("OnMouseUp",function()pressed=false;Refresh()end)
    button:HookScript("OnHide",Rest)
    button:HookScript("OnDisable",function()hovered,pressed=false,false;private.ResetUIFeedback(button)end)
    private.facade.UI:OnDeactivate(button,Rest)
    Refresh()
end
