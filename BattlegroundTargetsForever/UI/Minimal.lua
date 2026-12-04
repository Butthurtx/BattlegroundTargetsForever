-- Retained Targets presentation and shared switch art. No setting ownership or live sampling.
-- Reference: Workshop A60 (Minimal 2).
local _, private = ...
local ROOT = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\Minimal\\"
local UV = {
    RegularToggleOn = { 84 / 128, 40 / 64 }, RegularToggleOff = { 84 / 128, 40 / 64 },
    RegularToggleWideOn = { 1, 40 / 64 }, RegularToggleWideOff = { 1, 40 / 64 },
    RegularCompactOn = { 68 / 128, 1 }, RegularCompactOff = { 68 / 128, 1 },
    RegularCompactWideOn = { 1, 1 }, RegularCompactWideOff = { 1, 1 },
    NavigationRegularTrackOn = { 160 / 256, 1 }, NavigationRegularTrackOff = { 160 / 256, 1 },
    NavigationKnobOn = { 48 / 64, 48 / 64 }, NavigationKnobOff = { 48 / 64, 48 / 64 },
    SliderTrack = { 780 / 1024, 20 / 32 }, SliderFill = { 780 / 1024, 1 },
    SliderKnob = { 48 / 64, 48 / 64 }, Field = { 780 / 1024, 60 / 64 },
    Test = { 600 / 1024, 92 / 128 },
    Rule = { 780 / 1024, 17 / 32 }, Scrim = { 1, 1390 / 2048 }, NavigationScrim = { 1, 1 },
}
private.MINIMAL_SLIDER_FILL_U = 780 / 1024

-- Tint the white action artwork with the selected submenu's gold. Keep its
-- source pixels/alpha intact and preserve the existing pressed brightness.
function private.TintUIActionIcon(icon, brightness)
    icon:SetVertexColor(brightness,.80*brightness,.44*brightness,1)
end

-- Retain circular ends and the authored highlight at different pill widths.
-- Short selections sample one centre column and mirror the matching end cap.
function private.NewUIPill(parent,width,height,selection)
    local pill=CreateFrame("Frame",nil,parent)
    pill:SetSize(width,height) pill:EnableMouse(false)
    local scale=height/96
    local cap,padding=48*scale,16*scale
    local slices=selection and {{0,64/512},{63.5/512,64.5/512},{64/512,0}}
        or {{0,64/512},{64/512,448/512},{448/512,1}}
    pill.art={}
    for index,uv in ipairs(slices) do
        local art=pill:CreateTexture(nil,"BACKGROUND")
        art:SetTexture(ROOT.."TwinPillActive.tga","CLAMP","CLAMP","TRILINEAR")
        art:SetTexCoord(uv[1],uv[2],0,1)
        art:SetSize(index==2 and width-2*cap or cap+padding,128*scale)
        art:SetPoint(index==3 and "RIGHT" or "LEFT",pill,index==3 and "RIGHT" or "LEFT",
            index==1 and -padding or index==2 and cap or padding,0)
        art:SetSnapToPixelGrid(false) art:SetTexelSnappingBias(0)
        pill.art[index]=art
    end
    return pill
end



-- Shared dark chrome for the compact test window and its world instructions.
function private.StyleUITestBackdrop(frame)
    frame:SetBackdrop({bgFile="Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga",
        edgeFile="Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\TooltipBorder.tga",edgeSize=12,
        insets={left=4,right=4,top=4,bottom=4}})
    frame:SetBackdropColor(.045,.052,.065,1)
    frame:SetBackdropBorderColor(.55,.43,.24,.8)
end

function private.SetMinimalTexture(texture, name)
    local uv = UV[name]
    texture:SetTexture(ROOT .. name .. ".tga", "CLAMP", "CLAMP", "TRILINEAR")
    texture:SetTexCoord(0, uv and uv[1] or 52 / 64, 0, uv and uv[2] or 52 / 64)
    texture:SetVertexColor(1, 1, 1, 1)
    texture:SetSnapToPixelGrid(false)
    texture:SetTexelSnappingBias(0)
end

-- Three slices preserve circular halo ends on long choices too. The opaque
-- track covers the interior: only a soft rim remains. Existing art, Workshop A60.
local function ToggleHover(button, art, width, height)
    local cap, total = (height + 12) / 2, width + 12
    local pieces = {}
    for index = 1, 3 do
        local glow = art:CreateTexture(nil, "BACKGROUND")
        glow:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\ToggleGlow.tga", "CLAMP", "CLAMP", "TRILINEAR")
        glow:SetBlendMode("ADD") glow:SetVertexColor(1, 0.88, 0.55, 1)
        glow:SetSnapToPixelGrid(false) glow:SetTexelSnappingBias(0)
        local left = index == 1 and 0 or index == 2 and 28 / 92 or 64 / 92
        local right = index == 1 and 28 / 92 or index == 2 and 64 / 92 or 1
        glow:SetTexCoord(left, right, 0, 1)
        glow:SetSize(index == 2 and total - 2 * cap or cap, height + 12)
        glow:SetPoint("LEFT", art, "LEFT", -6 + (index == 1 and 0 or index == 2 and cap or total - cap), 0)
        pieces[index] = glow
    end
    private.BindUIFeedbackVisual(button,art)
    -- These four explicitly authored track/knob regions are white sources;
    -- checked/choice alpha and travel remain with their separate state owner.
    for _,region in ipairs({button._toggleOff,button._toggleOn,button._toggleKnobOff,button._toggleKnobOn})do
        private.BindUIFeedbackColour(button,region,"GetVertexColor","SetVertexColor")
    end
    private.BindUIFeedbackPaint(button,function(state)
        for _,glow in ipairs(pieces)do glow:SetAlpha(state.look.glow)end
    end)
    local hovered,pressed=false,false
    local function Paint()private.SetUIFeedback(button,hovered,pressed)end
    button._setToggleHover=function(hover)
        hovered=hover==true and button:IsEnabled()and private.IsUIPageActive(button)
        if not hovered then pressed=false end
        Paint()
    end
    local function Reset()hovered,pressed=false,false;private.ResetUIFeedback(button)end
    button:HookScript("OnHide",Reset)
    button:HookScript("OnDisable",Reset)
    local page=button:GetParent()
    page:HookScript("OnHide",Reset)
    private.facade.UI:OnDeactivate(page,Reset)
    button:HookScript("OnMouseDown",function(_,key)
        if key=="LeftButton"and button:IsEnabled()and private.IsUIPageActive(button)then
            pressed=true;Paint()
        end
    end)
    button:HookScript("OnMouseUp",function()pressed=false;Paint()end)
    Reset()
end

local function RegularSwitch(button, width, height)
    local pill = CreateFrame("Frame", nil, button)
    pill:SetSize(width, height)
    pill:SetPoint("CENTER")
    button._togglePill = pill
    local off = pill:CreateTexture(nil, "ARTWORK")
    local on = pill:CreateTexture(nil, "ARTWORK", nil, 1)
    -- Width-specific tracks extend the middle without stretching round caps. A60.
    local prefix = height == 20 and "RegularToggle" or "RegularCompact"
    if width == 64 then prefix = prefix .. "Wide" end
    private.SetMinimalTexture(off, prefix .. "Off")
    private.SetMinimalTexture(on, prefix .. "On")
    off:SetAllPoints(pill) on:SetAllPoints(pill)
    button._toggleOff, button._toggleOn = off, on
    local knob = CreateFrame("Frame", nil, pill)
    knob:SetSize(height * 0.75, height * 0.75)
    local knobOff = knob:CreateTexture(nil, "ARTWORK")
    local knobOn = knob:CreateTexture(nil, "ARTWORK", nil, 1)
    private.SetMinimalTexture(knobOff, "NavigationKnobOff")
    private.SetMinimalTexture(knobOn, "NavigationKnobOn")
    knobOff:SetAllPoints(knob) knobOn:SetAllPoints(knob)
    button._toggleKnobOff, button._toggleKnobOn = knobOff, knobOn
    local function Paint(value, lit)
        lit = lit or value
        off:SetAlpha(1 - lit) on:SetAlpha(lit)
        knobOff:SetAlpha(1 - lit) knobOn:SetAlpha(lit)
        off:SetShown(lit < 1) on:SetShown(lit > 0)
        knobOff:SetShown(lit < 1) knobOn:SetShown(lit > 0)
        -- Both colour states share one moving centre; text never scales. A60.
        knob:ClearAllPoints()
        knob:SetPoint("CENTER", pill, "LEFT", height / 2 + (width - height) * value, 0)
    end
    ToggleHover(button, pill, width, height)
    return Paint
end

local function NavigationToggle(button)
    local art = CreateFrame("Frame", nil, button)
    art:SetSize(70, 28) art:SetPoint("CENTER")
    local off = art:CreateTexture(nil, "ARTWORK")
    local on = art:CreateTexture(nil, "ARTWORK", nil, 1)
    private.SetMinimalTexture(off, "NavigationRegularTrackOff")
    private.SetMinimalTexture(on, "NavigationRegularTrackOn")
    off:SetAllPoints(art) on:SetAllPoints(art)
    local knob = CreateFrame("Frame", nil, art)
    knob:SetSize(21, 21)
    local knobOff = knob:CreateTexture(nil, "ARTWORK")
    local knobOn = knob:CreateTexture(nil, "ARTWORK", nil, 1)
    private.SetMinimalTexture(knobOff, "NavigationKnobOff")
    private.SetMinimalTexture(knobOn, "NavigationKnobOn")
    knobOff:SetAllPoints(knob) knobOn:SetAllPoints(knob)
    button._toggleOff,button._toggleOn,button._toggleKnobOff,button._toggleKnobOn=off,on,knobOff,knobOn
    ToggleHover(button, art, 70, 28)
    return function(value)
        off:SetAlpha(1 - value) on:SetAlpha(value)
        off:SetShown(value < 1) on:SetShown(value > 0)
        knobOff:SetAlpha(1 - value) knobOn:SetAlpha(value)
        knobOff:SetShown(value < 1) knobOn:SetShown(value > 0)
        -- Knob-free tracks and one moving centre avoid endpoint ghosts. A60.
        knob:ClearAllPoints()
        knob:SetPoint("CENTER", art, "LEFT", 20 + 30 * value, -0.5)
    end
end

-- Approved 2.5:1 header switch, displayed at 63x25.2 (90% of 70x28). The separate
-- track/knob pixels retain their colour; horizontal geometry follows the ratio.
local function HeaderSwitch(button)
    local width, height = 63, 25.2
    local art = CreateFrame("Frame", nil, button)
    art:SetSize(width, height) art:SetPoint("CENTER")
    button._togglePill = art
    local function Image(parent, name, knob, level)
        local texture = parent:CreateTexture(nil, "ARTWORK", nil, level or 0)
        texture:SetTexture(ROOT .. "RectangleToggle" .. name .. ".tga", "CLAMP", "CLAMP", "TRILINEAR")
        if knob then texture:SetTexCoord(5/128,123/128,26/128,102/128)
        else texture:SetTexCoord(8/256,248/256,24/128,104/128) end
        texture:SetAllPoints(parent) texture:SetVertexColor(1,1,1,1)
        texture:SetSnapToPixelGrid(false) texture:SetTexelSnappingBias(0)
        return texture
    end
    local off, on = Image(art,"TrackOff"), Image(art,"TrackOn",false,1)
    local knob = CreateFrame("Frame", nil, art)
    knob:SetSize(height * 118/80 * 2.5/3, height * 76/80) knob:EnableMouse(false)
    local knobOff, knobOn = Image(knob,"KnobOff",true), Image(knob,"KnobOn",true,1)
    button._toggleOff, button._toggleOn = off, on
    button._toggleKnobOff, button._toggleKnobOn = knobOff, knobOn
    ToggleHover(button, art, width, height)
    return function(value)
        off:SetAlpha(1-value) on:SetAlpha(value)
        knobOff:SetAlpha(1-value) knobOn:SetAlpha(value)
        off:SetShown(value<1) on:SetShown(value>0)
        knobOff:SetShown(value<1) knobOn:SetShown(value>0)
        local inset = height/40 * 2.5/3
        local travel = width - 2*inset - height*118/80*2.5/3
        knob:ClearAllPoints() knob:SetPoint("TOPLEFT",art,"TOPLEFT",inset+travel*value,-height/40)
    end
end

function private.StyleUIToggle(button)
    button:RegisterForClicks("LeftButtonDown")
    -- Switch styles share the same reversible motion owner. A60.
    local minimal = button:GetParent()._uiTargetsSheetPane
    local parent = button:GetParent()
    local Paint = button._uiHeaderToggle and HeaderSwitch(button)
        or (parent._uiTargetsNavigation or parent._uiNavigationToggle) and NavigationToggle(button)
        or RegularSwitch(button, minimal and 42 or 34, minimal and 20 or 16)
    local tween = private.NewUITween(button, 0, Paint)
    local function Render()
        private.SetUITween(tween, button:GetChecked() == true and 1 or 0, 0.25)
    end
    local original = button.SetChecked
    button.SetChecked = function(self, checked) original(self, checked) Render() end
    button._toggleTween, button._renderToggle = tween, Render
    button:SetScript("OnEnter", function() button._setToggleHover(button:IsEnabled()) end)
    button:SetScript("OnLeave", function() button._setToggleHover(false) end)
    button:HookScript("OnHide", function() button._setToggleHover(false) end)
    Render()
end

function private.StyleUIChoice(button, count, offFirst, width, height)
    button:RegisterForClicks("LeftButtonDown")
    -- Native readback can be64.00001/19.99999 on a scaled, cold Epic pane.
    -- Authored dimensions select the sprite, never floating equality. A60.
    local Paint = RegularSwitch(button, width, height)
    -- Every choice keeps a stop; only genuine none/zero states look disabled.
    return function(position, hovered)
        Paint((position - 1) / math.max(count - 1, 1), offFirst and math.min(1, position - 1) or 1)
        button._setToggleHover(hovered)
    end
end

local ICONS = {
    ["Enable Bars"] = "enable-bars-minimal",
    ["Bar Sizes"] = "sizing-diamond", ["Bar Options"] = "bar-options-gear",
    ["Raid Frame Sizes"] = "sizing-diamond",
    ["Live Preview"] = "live-preview-eye", ["Bar Appearance"] = "bar-appearance-brush",
    ["Name"] = "name-spec-t", ["Enemy Ping Assist"] = "ping-assist-reticle",
    ["Friendly Ping Assist"] = "ping-assist-reticle",
    ["Use Enemy Bar Settings"] = "use-enemy-duplicate",
    ["Epic Battleground Bar Options"] = "epic-crossed-swords",
}
function private.BuildMinimalHeaderArt(owner,current,Read,Write)
        local target,label,clickable,key=owner.target,owner.label,owner.clickable,owner.key
        local function write(object,method,...)
            assert(Write(current,object,method,...),"BlitzFramesTwo Beta: header construction cancelled")
        end
        local function read(object,method,...)
            local ok,value=Read(current,object,method,...)
            assert(ok,"BlitzFramesTwo Beta: header construction cancelled")
            return value
        end
        local function texture(region,name,u,v)
            write(region,"SetTexture",ROOT..name..".tga","CLAMP","CLAMP","TRILINEAR")
            write(region,"SetTexCoord",0,u,0,v)
            write(region,"SetVertexColor",1,1,1,1)
            write(region,"SetSnapToPixelGrid",false)
            write(region,"SetTexelSnappingBias",0)
        end
        assert(current(),"BlitzFramesTwo Beta: header construction cancelled")
        local band=CreateFrame("Frame",nil,owner.parent)
        assert(current(),"BlitzFramesTwo Beta: header construction cancelled")
        private.MenuScene:Bind(owner.scene,band)
        write(band,"EnableMouse",false)
        local rule=read(band,"CreateTexture",nil,"BACKGROUND")
        texture(rule,"Rule",UV.Rule[1],UV.Rule[2])
        write(rule,"SetSize",390,8.53);write(rule,"SetPoint","TOPLEFT",0,-28)
        band.rule=rule
        if clickable then
            assert(target._feedback,"BlitzFramesTwo: interactive header feedback required")
            private.BindUIFeedbackPaint(target,function(state)
                rule:SetAlpha(.7+.3*state.look.glow/private.FeedbackMotion.hoverGlow)
            end)
            private.FeedbackMotion:Refresh(target._feedback)
        else rule:SetAlpha(.7)end
        function band:Tint(hover)
            local lease=private.MenuScene:CaptureLease(owner.scene)
            if target._setToggleHover then target._setToggleHover(hover)end
            return lease()
        end
        assert(current()and band:Tint(false)and current(),"BlitzFramesTwo Beta: header construction cancelled")
        if clickable then
            write(target,"HookScript","OnEnter",function()band:Tint(target:IsEnabled())end)
            write(target,"HookScript","OnLeave",function()band:Tint(false)end)
            write(target,"HookScript","OnHide",function()band:Tint(false)end)
        end
        write(band,"SetPoint","TOPLEFT",target,"TOPLEFT",target._togglePill and -348 or 0,0)
        write(band,"SetSize",390,37)
        write(label,"SetTextColor",.90,.84,.66,1)
        local iconName=key~=false and ICONS[key]
        if iconName then
            local icon=read(band,"CreateTexture",nil,"ARTWORK")
            texture(icon,iconName,52/64,52/64)
            write(icon,"SetSize",26,26);write(icon,"SetPoint","RIGHT",band,"TOPLEFT",-8,-12)
            band.icon=icon
        end
        return band
end
function private.DecorateMinimalHeader(target,label,clickable,key)
    return private.OwnUIHeader(target,label,clickable,key,"minimal",private.BuildMinimalHeaderArt)
end

function private.BuildMinimalNavigationScrim(host, width)
    -- Row-specific broad shoulders avoid compressing the tall column feather.
    -- Paint on the landscape itself, above its scene textures but below every
    -- child control. Even the feather reaching into the main navigation must
    -- remain behind its text; a lowered child of the raised nav is insufficient.
    local home = host:GetParent():GetParent()
    local art = home:CreateTexture(nil, "BACKGROUND", nil, 7)
    private.SetMinimalTexture(art, "NavigationScrim")
    art:SetAlpha(0.89)
    art:SetPoint("CENTER", host, "TOP", 0, -44)
    art:SetSize(width + 260, 320)
    -- The shared landscape outlives each navigation row, including while the
    -- menu is folded for Test Mode. Follow the row's effective visibility.
    host:HookScript("OnShow", function() art:Show() end)
    host:HookScript("OnHide", function() art:Hide() end)
    art:SetShown(host:IsVisible())
    host._navigationScrim = art
end

-- Each page's column backings, fitted to its own controls (measured in game
-- with a since-removed /bfscrim, 2026-09-27): { x, width, bottom } per column in home units,
-- the top shared at SCRIM_TOP so the backings never stack onto the navigation
-- backing. Margins are the Battleground enemy page's: 146 left, 154 right and
-- 116 below the controls. The three-column pages sit 20 apart, so they keep
-- their x and only fit their bottoms. A page not listed takes the default.
local SCRIM_TOP = -214
local SCRIM_DEFAULT = {
    [2] = { { -60, 690, -1098 }, { 1270, 690, -1098 } },
    [3] = { { -40, 650, -1098 }, { 630, 650, -1098 }, { 1290, 650, -1098 } },
}
local SCRIM_PAGES = {
    targets = { { -60, 690, -1098 }, { 1298, 690, -1053 } },
    ["targets.epicBattleground"] = { { -60, 690, -1098 }, { 1298, 690, -1053 } },
    nameplates = { { -96, 726, -1006 }, { 1298, 690, -1054 } },
    ["nameplates.auras"] = { { -96, 726, -1012 }, { 1298, 690, -1012 } },
    ["nameplates.auras2"] = { { -96, 726, -698 } },
    keybindings = { { -40, 650, -966 }, { 630, 650, -1066 }, { 1290, 650, -1157 } },
}
local scrimDecors, scrimPage = {}, nil

local function LayScrims(decor, count)
    -- Three-column layouts are the utility pages', the rest the two-column's.
    local layout = SCRIM_PAGES[scrimPage]
    if not layout or (#layout == 3) ~= (count == 3) then layout = SCRIM_DEFAULT[count] end
    for index = 1, count do
        local art, column = decor[index], layout[index]
        art:SetShown(column ~= nil)
        if column then
            art:ClearAllPoints()
            art:SetPoint("TOPLEFT", column[1] + (private.UI_HOME_LAYOUT.width - 1920) / 2, SCRIM_TOP)
            art:SetSize(column[2], SCRIM_TOP - column[3])
        end
    end
end

-- The options shell selected a page: its backings follow.
function private.SetUIScrimPage(pageID)
    scrimPage = pageID
    for count, decor in pairs(scrimDecors) do LayScrims(decor, count) end
end

function private.BuildMinimalTargetsDecor(home, utility)
    local decor = CreateFrame("Frame", utility and "BlitzFramesTwoBetaUtilityDecor" or "BlitzFramesTwoBetaDecor", home)
    decor:SetAllPoints(home)
    decor:SetFrameLevel(home:GetFrameLevel() + 1)
    decor:EnableMouse(false)
    -- The backings' feathers may reach past the menu's edges; the menu cuts them.
    decor:SetClipsChildren(true)
    local count = utility and 3 or 2
    for index = 1, count do
        local art = decor:CreateTexture(nil, "BACKGROUND")
        private.SetMinimalTexture(art, "Scrim")
        art:SetAlpha(0.89) -- Fade only the backing, never its controls. A60.
        decor[index] = art
    end
    scrimDecors[count] = decor
    LayScrims(decor, count)
    return decor
end

local function PaintPreviewFocus(focus, value)
    -- The asset includes 40% muting: fully cover sharp scenery at rest. A60.
    focus:SetAlpha(math.min(1, value / 0.40))
    focus:SetShown(value > 0)
end

-- The same finite home tween paints only visible preview layers. Workshop A60.
function private.PaintUITargetsPreviewTone(home, value)
    local layers = home.previewFocusLayers
    if not layers then return end
    for index = 1, #layers do
        local focus = layers[index]
        if focus:GetParent():IsVisible() then
            PaintPreviewFocus(focus, value)
        end
    end
end

function private.BindUITargetsPreviewStyle(canvas)
    if canvas then private.RegisterUIPreviewScale(canvas) end
    local home = canvas
    while home and not home.backgroundTone do home = home:GetParent() end
    if not home then return end
    -- Optional cold presentation seam on the existing canvas handoff. A60.
    canvas._blitzStylePreviewShade = function(shade, role)
        if role ~= canvas._blitzPreviewRole or shade._blitzPreviewFocus then return end
        private.SetMinimalTexture(shade.texture, "Scrim")
        shade.texture:SetAlpha(0.65) -- Preview-only: blur already quiets the scene. A60.
        if shade.texture.SetTextureSliceMargins then shade.texture:SetTextureSliceMargins(0, 0, 0, 0) end
        -- Below the side scrims and every settings/preview widget, even if wide.
        shade:SetFrameLevel(home:GetFrameLevel())
        shade:SetFixedFrameLevel(true)
        local focus = shade:CreateTexture(nil, "BACKGROUND", nil, -1)
        focus:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\PreviewLandscape.tga")
        focus:SetAllPoints(home.landscape)
        focus:SetTexCoord(0, 1, 0, 1)
        focus:SetSnapToPixelGrid(false) focus:SetTexelSnappingBias(0)
        local mask = shade:CreateMaskTexture()
        mask:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Home\\PreviewFocusMask.tga",
            "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetPoint("TOPLEFT", shade, "TOPLEFT", -32, 32)
        mask:SetPoint("BOTTOMRIGHT", shade, "BOTTOMRIGHT", 32, -32)
        mask:SetSnapToPixelGrid(false) mask:SetTexelSnappingBias(0)
        focus:AddMaskTexture(mask)
        local function SyncTone()
            -- A low child level must survive hide/re-show and parent restacking. A60.
            local level = home:GetFrameLevel()
            if shade:GetFrameLevel() ~= level then
                shade:SetFixedFrameLevel(false)
                shade:SetFrameLevel(level)
                shade:SetFixedFrameLevel(true)
            end
            PaintPreviewFocus(focus, home.backgroundTone.value)
        end
        shade:HookScript("OnShow", SyncTone)
        SyncTone()
        shade._blitzPreviewFocus, shade._blitzPreviewFocusMask = focus, mask
        home.previewFocusLayers = home.previewFocusLayers or {}
        home.previewFocusLayers[#home.previewFocusLayers + 1] = focus
    end
end
