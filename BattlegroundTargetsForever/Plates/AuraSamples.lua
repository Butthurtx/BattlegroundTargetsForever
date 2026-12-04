-- Illustrative aura icons for the showcase. Aura groups are native
-- containers that read the client, so nothing can put a fake aura on a
-- plate; a showcase overlay (test mode, preview) shows these instead, styled
-- from the same options and placed at the same fixed anchors as live rows.
local _, private = ...
local Samples = {}
private.PlateAuraSamples = Samples

local ART = private.StaticArt.icons
local ROOT = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\"
local examples = {
    { key = "defensive", icon = ART[135936] },
    { key = "offensive", icon = ART[136224] },
    { key = "activeCC", icon = ART[136071] },
    { key = "debuffs", icon = ART[136207] },
    { key = "debuffs", icon = ART[136206] },
}
local debuffCount=0
for _,example in ipairs(examples) do
    if example.key=="debuffs" then
        example.debuffIndex=debuffCount
        debuffCount=debuffCount+1
    end
end
-- Public, authored examples only. Duration is the original buff duration,
-- not its remaining countdown; the same painter serves preview and Test Mode.
local dispelExamples = {
    { icon = "DispelMagicRenew", duration = 15, remaining = 12, stealable = true },
    { icon = "DispelMagicRejuvenation", duration = 12, remaining = 3, stealable = true },
    { icon = "DispelMagicShield", duration = 15, remaining = 8, stealable = true },
    { icon = "DispelMagicIntellect", duration = 3600, remaining = 35, stealable = true },
}
local values = {}

local function Build(root)
    local icons, dispels = {}, {}
    for index = 1, #examples do
        icons[index] = private.NewPlateExampleIcon(root)
        icons[index].icon:SetTexture(examples[index].icon)
        icons[index].cooldown:SetReverse(true)
    end
    for index = 1, #dispelExamples do
        local widget = private.NewPlateExampleIcon(root)
        widget.icon:SetTexture(ROOT .. dispelExamples[index].icon .. ".blp")
        widget.cooldown:SetReverse(true) widget.cooldown:SetHideCountdownNumbers(true)
        dispels[index] = widget
    end
    return { icons = icons, dispels = dispels }
end

local function Paint(root, set)
    local gap=values["nameplates.common.padding"]
    local left,right=private.PlateWidgetOffsets(root)
    local hasLeft,hasRight
    for index = 1, #examples do
        local key, widget = examples[index].key, set.icons[index]
        local prefix = "nameplates.common." .. key
        private.StylePlateExampleIcon(widget, values, key)
        local seconds = key == "activeCC" and 3 or 35
        private.PaintPlateExampleTimer(widget, seconds, values[prefix .. ".countdownSize"],
            values["nameplates.common.countdownMode"] == "new" and seconds > 5)
        local enabled = values[prefix .. ".enabled"] widget:SetShown(enabled)
        if enabled then
            local size = private.PlateIconLayoutSize(values, prefix)
            local x, y = values[prefix .. ".offsetX"], values[prefix .. ".offsetY"]
            widget:ClearAllPoints()
            if key=="debuffs" then
                local growth=values[prefix..".growDirection"]
                local ordinal=examples[index].debuffIndex
                local distance=(growth=="center" and ordinal-(debuffCount-1)/2
                    or ordinal*(growth=="left" and -1 or 1))*(size+gap)
                widget:SetPoint("BOTTOMLEFT",root,"TOPLEFT",x+distance,gap+y)
            elseif values[prefix .. ".placement"] == "left" then
                if hasLeft then left=left+gap end
                widget:SetPoint("RIGHT", root, "LEFT", -5 - left + x, y) left,hasLeft=left+size,true
            else
                if hasRight then right=right+gap end
                widget:SetPoint("LEFT", root, "RIGHT", 5 + right + x, y) right,hasRight=right+size,true
            end
        end
    end
    local size = private.PlateIconLayoutSize(values, "nameplates.common.dispellable")
    local dispelGap=private.PlateIconSpacing(values,"nameplates.common","nameplates.common.dispellable")
    local stealable = values["nameplates.common.dispellable.filter"] == "filtered"
    local shortDuration = values["nameplates.common.dispellable.shortDuration"]
    local visible = 0
    for index = 1, #set.dispels do
        local widget = set.dispels[index]
        local example = dispelExamples[index]
        private.StylePlateExampleIcon(widget, values, "dispellable")
        widget:ClearAllPoints()
        local seconds = example.remaining
        private.PaintPlateExampleTimer(widget, seconds, values["nameplates.common.dispellable.countdownSize"],
            values["nameplates.common.countdownMode"] == "new" and seconds > 5)
        local shown = values["nameplates.common.dispellable.enabled"]
            and (not stealable or example.stealable)
            and (not shortDuration or (example.duration > 0 and example.duration <= 30))
        widget:SetShown(shown)
        if shown then visible = visible + 1 end
    end
    local growth=values["nameplates.common.dispellable.growDirection"]
    local start=growth=="center" and -(visible-1)*(size+dispelGap)/2 or 0
    local step=(size+dispelGap)*(growth=="left" and -1 or 1)
    local ordinal=0
    for _,widget in ipairs(set.dispels) do
        -- These are authored preview frames, not native aura assignments.
        if widget:IsShown() then
            widget:SetPoint("CENTER",root,"CENTER",values["nameplates.common.dispellable.offsetX"]+start+ordinal*step,
                values["nameplates.common.dispellable.offsetY"])
            ordinal=ordinal+1
        end
    end
end

function Samples:Refresh(root)
    local set = root.auraSamples
    if not set or not set.attached then return end
    private.CollectNameplateSampleValues(values,root.nameplateSettingsVenue)
    Paint(root, set)
end

function Samples:Attach(root)
    local set = root.auraSamples
    if not set then
        set = Build(root)
        root.auraSamples = set
    end
    set.attached = true
    self:Refresh(root)
end

function Samples:Detach(root)
    local set = root.auraSamples
    if not set or not set.attached then return end
    set.attached = false
    for index = 1, #set.icons do set.icons[index]:Hide() end
    for index = 1, #set.dispels do set.dispels[index]:Hide() end
end
