-- Mirrors of Core-owned choices continue the Targets appearance section.
-- The feature never owns or copies these settings.
local _, private = ...
local UI, Locale = private.facade.UI, private.facade.Locale

-- Media selectors are rows within Bar Appearance. Keep equal gaps between
-- these buttons, and reserve the existing footer position for the preview.
local MEDIA_ROW_GAP = 18
local FOOTER_BOTTOM = -760

-- Each art row: its shape toggle left of its style toggle, on one line
-- (author, 2026-09-28). A toggle's button is drawn at its column's right
-- edge, so this column ends 24 short of the (three-way, 64) style button,
-- and the two rows' shape toggles line up. The Targets sheet moves
-- the style column (x 1370) to its right edge; this column moves with it.
local SHAPE_X = -(64 + 24)
local function ArtShape(pane, y, path)
    local x = pane._uiTargetsSheetPane and private.TargetsPanelX(1370) or 1370
    UI:At(pane, x + SHAPE_X, y, 280)
    return UI:Choice(pane, "", "core", path, { "square", "circle" }, { "Square", "Circle" })
end

local function BuildVenueMedia(page)
    local panes = page._venuePanes
    if not panes then error("BlitzBetaCore UI: venue panes were not constructed", 2) end
    local lowestEdge = FOOTER_BOTTOM
    for index, pane in ipairs(panes) do
        -- Shared values, but this mirror follows the displayed frame set. A60.
        local section = "targets." .. page._uiTargetsSheet
        local on = { { path = section .. ".enabled", equals = true },
            { path = section .. (index == 1 and ".enemy.enabled" or ".friendly.enabled"), equals = true } }
        -- These are shared art choices. An inheriting friendly pane shows
        -- them read-only alongside its other inherited appearance controls.
        local appearance = { on[1], on[2] }
        if index == 2 then
            appearance[#appearance + 1] = { path = section .. ".friendly.useEnemySettings", equals = false }
        end
        UI:Condition(pane, appearance)
        local appearanceY = assert(pane._barAppearanceY, "Targets appearance section position missing")
        UI:At(pane, 1370, appearanceY, 390)
        UI:Header(pane, "Bar Appearance")
        -- Battleground Targets Forever: one row lower for CC on Class Icon.
        local iconY, objectiveY = appearanceY - 202, appearanceY - 250
        UI:At(pane, 1370, iconY, 280)
        local iconStyle = UI:Choice(pane, "Icon Art Style", "core", "core.shared.artFamily",
            { "legacy", "paper", "iconBar", "characterBar", "fullArt" },
            { "Legacy", "Paper", "Bar Art 1", "Bar Art 2", "Full Art" })
        ArtShape(pane, iconY, "core.shared.artShape")
        -- Battleground Targets Forever: a duel has no objective icon.
        local objectiveStyle = iconStyle
        if page._uiTargetsSheet ~= "dueling" then
            UI:At(pane, 1370, objectiveY, 280)
            objectiveStyle = UI:Choice(pane, "Objective Art Style", "core", "core.shared.objectiveArtFamily",
                { "legacy", "polygon", "paper" }, { "Legacy", "Polygon", "Paper" })
            ArtShape(pane, objectiveY, "core.shared.objectiveArtShape")
        end
        -- The authored media controls live in Enemy Bars; their shared values
        -- still apply to both roles and both venues.
        if index == 1 then
            pane._mediaPickers = {}
            if private.FontSelectionAvailable() then
                pane._mediaPickers[#pane._mediaPickers + 1] =
                    private.CreateMediaPicker(pane, pane._pingHeader, "font")
            end
            pane._mediaPickers[#pane._mediaPickers + 1] =
                private.CreateMediaPicker(pane, pane._pingHeader, "statusbar")
            local dim = { pane._optionsHeader, pane._optionsHeader._headerBand }
            for _, control in ipairs(pane._optionControls or {}) do
                local _, _, _, x = control:GetPoint(1)
                if x and (x >= 1370 or x < 450) then
                    dim[#dim + 1] = control
                    if control._headerBand then dim[#dim + 1] = control._headerBand end
                    for _, region in ipairs(control._optionRegions) do dim[#dim + 1] = region end
                end
            end
            local _, _, _, _, mediaY = objectiveStyle:GetPoint(1)
            mediaY = mediaY - objectiveStyle:GetHeight() - MEDIA_ROW_GAP
            for _, picker in ipairs(pane._mediaPickers) do
                picker:ClearAllPoints()
                picker:SetPoint("TOPLEFT", pane, "TOPLEFT", private.TargetsPanelX(1370), mediaY)
                mediaY = mediaY - picker:GetHeight() - MEDIA_ROW_GAP
                dim[#dim + 1] = picker
                dim[#dim + 1] = picker._headerBand
                picker.dimRegions = dim
                picker._disabledAlpha = 0.10
                UI:EnableWhen(picker, on)
            end
            -- Battleground Targets Forever: background texture, the soft
            -- shadow and the raid style, in the left column under Ping.
            local lookY = (pane._pingY or -503) - 214
            local background = private.CreateMediaPicker(pane, pane._pingHeader, "statusbar",
                "core.shared.media.targetsBackground", "Background Texture: %s")
            background:ClearAllPoints()
            background:SetPoint("TOPLEFT", pane, "TOPLEFT", 36, lookY)
            dim[#dim + 1] = background
            dim[#dim + 1] = background._headerBand
            background.dimRegions = dim
            background._disabledAlpha = 0.10
            UI:EnableWhen(background, on)
            pane._mediaPickers[#pane._mediaPickers + 1] = background
            UI:At(pane, 36, lookY - 42, 390)
            local shadow = UI:Checkbox(pane, "Frame Shadow", "core", "core.shared.targetsShadow")
            UI:Help(shadow, "Frame Shadow", "Shows the soft dark shadow behind the Targets frames.")
            -- Battleground Targets Forever: enemy bars in the raid-frame style.
            UI:At(pane, 36, lookY - 84, 390)
            local raidStyle = UI:Checkbox(pane, "Raid Frame Style", "targets", section .. ".enemy.raidStyle")
            UI:Help(raidStyle, "Raid Frame Style",
                "Draws enemy bars like your raid frames: raid bar and background textures, the raid frame shadow, a centred name and no class icon. Debuffs and crowd control follow the Raid Frames Debuffs settings and sit outside the bar on its left, growing leftwards. The game only gives an enemy's auras while their nameplate is shown or you target or focus them.")
        end
        UI:Condition(pane, nil)
    end
    -- Keep Test Mode and the preview stable between the longer enemy pane
    -- and the shorter friendly pane, regardless of their section positions.
    for _, pane in ipairs(panes) do
        local test = pane._testModeButton
        test:ClearAllPoints()
        test:SetPoint("BOTTOM", pane, "TOP", 0, lowestEdge)
    end
    -- The preview fills the space between the option columns, down to just
    -- above Test Mode, fitting the current saved bar size (never above live
    -- size). Re-measure after Test Mode edits; the caption states that size
    -- against live, beside the Live Preview title, with the header's rule
    -- widened to run under it. Motion.lua RefreshUIPreviewScales applies it.
    local left, right = 36 + 390, private.TargetsPanelX(1370)
    for index, pane in ipairs(panes) do
        local canvas = pane._targetsPreviewCanvas
        local venue, role = page._uiTargetsSheet, index == 1 and "enemy" or "friendly"
        local function Measure() return private.modules.targets.PreviewFitBox(venue, role) end
        local boxWidth, boxHeight = Measure()
        local anchor = canvas:GetParent()
        local _, _, _, _, top = anchor:GetPoint(1)
        local test = pane._testModeButton
        -- The title's face, soft shadow and colour, as it sits beside it.
        local Scene=private.MenuScene;local scene=Scene:Of(anchor)
        local caption=private.NewMenuCopy(anchor,"",{kind="menu",size=14,flags="",fit="none",public=true},true)
        caption:SetTextColor(0.90, 0.84, 0.66, 1)
        caption:SetJustifyH("LEFT")
        caption:SetWordWrap(false)
        canvas._uiPreviewFit = {
            width = right - left - 48,
            height = top - (lowestEdge + test:GetHeight()) - 16,
            boxWidth = boxWidth, boxHeight = boxHeight,
            measure = Measure,
            caption = function(scale, ratio)
                if ratio >= 0.995 then
                    caption:SetText(Locale:Resolve("1:1 Live Size"))
                else
                    caption:SetText(string.format(Locale:Resolve("%d%% of Live Size"), math.floor(ratio * 100 + 0.5)))
                end
            end,
        }
        Scene:AddMetrics(scene,function(_,Current)
            if not Current()then return end
            local title=pane._previewHeader.title
            local titleWidth=title:GetUnboundedStringWidth()
            if not Current()then return end
            local captionWidth=caption:GetUnboundedStringWidth()
            if not Current()then return end
            assert(not issecretvalue(titleWidth)and type(titleWidth)=="number"and titleWidth==titleWidth
                and titleWidth>=0 and titleWidth<math.huge and not issecretvalue(captionWidth)
                and type(captionWidth)=="number"and captionWidth==captionWidth and captionWidth>=0
                and captionWidth<math.huge,"BlitzFramesTwo Beta: public preview caption metrics required")
            titleWidth=titleWidth+2
            caption:ClearAllPoints();if not Current()then return end
            caption:SetPoint("LEFT",title,"RIGHT",14,0);if not Current()then return end
            local captionEnd=-(titleWidth+34)/2+34+titleWidth+14+captionWidth
            local band=title._headerBand;local rule=band.rule
            rule:ClearAllPoints();if not Current()then return end
            rule:SetPoint("TOP",band,"TOP",0,-28);if not Current()then return end
            rule:SetWidth(math.max(390,(captionEnd+16)*2))
        end)
    end
    private.RefreshUIPreviewScales()
end

for _, route in ipairs({
    { id = "bars", order = 200, label = "TAB_BATTLEGROUNDS" },
    { id = "epicBattleground", order = 300, label = "TAB_EPIC_BATTLEGROUND" },
    { id = "dueling", order = 350, label = "Dueling" },
}) do
    private.RegisterCoreTab({
        ownerID = "core", hostFeatureID = "targets", hostSurfaceKind = "targets",
        subTabID = route.id, routeOrder = route.order, labelKey = route.label,
        fragmentID = "core.media." .. route.id, fragmentOrder = 200,
        constructorID = "core.ui.media." .. route.id,
        reads = { "core.shared", "targets." .. (route.id == "bars" and "battleground" or route.id) },
        writes = { "core.shared" },
        generationSet = { "settings.core.shared",
            "settings.targets." .. (route.id == "bars" and "battleground" or route.id) },
    }, BuildVenueMedia)
end
