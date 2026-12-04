-- One aura-button recipe for nameplates, raid units and authored previews.
-- Native containers supply icon/duration data; this code only supplies art.
local _, core = ...
local Icons = {}
core.AuraIcons = Icons
Icons.Filters = {
    defensive = {"HELPFUL|BIG_DEFENSIVE", "HELPFUL|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE"},
    offensive = {"HELPFUL|IMPORTANT|!BIG_DEFENSIVE|!EXTERNAL_DEFENSIVE"},
}

-- Blizzard's custom provider creates ten buttons and acquires from the end
-- of that pool. Fixed group caps only need its final N buttons decorated.
-- Released assignments return before replacements are acquired. All styling
-- still runs in initializeFrame, before native access restrictions apply.
-- Match FrameCreationBatchSize in Blizzard_AuraContainerShared.lua and the
-- provider's LIFO order. Use only for fixed caps; later allocations are fully
-- styled, but increasing an existing group's cap would require a new group.
local NATIVE_GROUP_BATCH_SIZE = 10
function Icons:GroupInitializer(maxFrameCount, initializeFrame)
    local surplus = math.max(0, NATIVE_GROUP_BATCH_SIZE - maxFrameCount)
    return function(button)
        button:EnableMouse(false)
        if surplus > 0 then surplus = surplus - 1 return end
        initializeFrame(button)
    end
end

function Icons:Create(button, native, hideCountdown, preview, suppressCountdown)
    local record = {button=button, native=native==true, suppressCountdown=suppressCountdown==true}
    preview = not record.native and preview ~= false
    button:SetFlattensRenderLayers(false)
    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetAllPoints(button)
    local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cooldown:SetAllPoints(button) cooldown:SetDrawEdge(false) cooldown:SetDrawSwipe(true)
    cooldown:SetReverse(true) cooldown:SetHideCountdownNumbers(hideCountdown==true or record.suppressCountdown)
    if native then button:SetIcon(icon) button:SetDurationCooldown(cooldown) end
    record.icon, record.cooldown = icon, cooldown
    if not record.suppressCountdown then
        record.countdownArt = core.NewPlateCountdown(button, cooldown, native, preview)
        if preview then record.previewCount = record.countdownArt.text end
    end
    record.base = core.NewPlateIconBase(button, icon, cooldown)
    record.border = record.base.layer:CreateTexture(nil, "OVERLAY")
    record.border:SetPoint("CENTER", button, "CENTER")
    if record.native then core.PreparePlateBorder(record.border) end
    return record
end

-- Compile only canonical preferences. Native dispel tint and categories that
-- suppress numeric text are explicit caller-owned presentation policies, not
-- missing preference values or alternate countdown appearances.
local function PublicNumber(value, minimum, maximum, message)
    assert(not issecretvalue(value) and type(value)=="number" and value==value
        and value>=minimum and value<=maximum,message)
    return value
end
local function Preference(values,path,minimum,maximum)
    return PublicNumber(values[path],minimum,maximum,
        "BlitzFramesTwo Beta: aura style requires canonical preference "..path)
end

function Icons:CompileStyle(values, prefix, common, policy)
    assert(type(values)=="table" and type(prefix)=="string" and type(common)=="string"
        and type(policy)=="table" and (policy.colour=="preference" or policy.colour=="nativeDispel")
        and (policy.countdown=="preference" or policy.countdown=="suppressed"),
        "BlitzFramesTwo Beta: aura style requires its explicit presentation policy")
    local shape,borderStyle=values[prefix..".artStyle"],values[prefix..".borderStyle"]
    assert(not issecretvalue(shape) and (shape=="square" or shape=="circle"),
        "BlitzFramesTwo Beta: aura style requires its canonical art choice")
    assert(not issecretvalue(borderStyle) and (borderStyle=="none" or borderStyle=="solid" or borderStyle=="closeHalo"),
        "BlitzFramesTwo Beta: aura style requires its canonical border choice")
    Preference(values,prefix..".iconSize",12,64)
    local style={
        shape=shape,borderStyle=borderStyle,
        layoutSize=core.PlateIconLayoutSize(values,prefix),
        visualSize=core.PlateIconVisualSize(values,prefix),
        borderSize=core.PlateIconBorderSize(values,prefix),
        swipeAlpha=Preference(values,common..".swipeAlpha",0,1),
        suppressCountdown=policy.countdown=="suppressed",
    }
    if policy.colour=="nativeDispel" then
        -- Native AddDispelTypeTexture supplies tint. No colour leaf exists.
        style.red,style.green,style.blue=1,1,1
    else
        style.red=Preference(values,prefix..".colourRed",0,1)
        style.green=Preference(values,prefix..".colourGreen",0,1)
        style.blue=Preference(values,prefix..".colourBlue",0,1)
    end
    if not style.suppressCountdown then
        style.countdownSize=Preference(values,prefix..".countdownSize",6,32)
        local mode=values[common..".countdownMode"]
        assert(not issecretvalue(mode) and (mode=="new" or mode=="legacy"),
            "BlitzFramesTwo Beta: aura style requires its canonical countdown appearance")
        style.countdownMode=mode
    end
    return style
end

local STYLE_FIELDS={"shape","borderStyle","layoutSize","visualSize","borderSize",
    "red","green","blue","swipeAlpha","suppressCountdown","countdownSize","countdownMode"}
function Icons:SameStyle(left,right)
    if left==right then return true end
    if not left or not right then return false end
    for _,key in ipairs(STYLE_FIELDS) do if left[key]~=right[key] then return false end end
    return true
end

-- Everything in a recipe except its sizes. A field added to STYLE_FIELDS is
-- art unless it is named here, so an unknown difference takes the full style.
local SIZE_FIELDS={layoutSize=true,visualSize=true,borderSize=true,countdownSize=true}
local ART_FIELDS={}
for _,key in ipairs(STYLE_FIELDS) do if not SIZE_FIELDS[key] then ART_FIELDS[#ART_FIELDS+1]=key end end
function Icons:SameArt(left,right)
    if not left or not right then return false end
    for _,key in ipairs(ART_FIELDS) do if left[key]~=right[key] then return false end end
    return true
end

-- Give an icon another recipe's sizes. The caller proves with SameArt, against
-- the recipe this icon last took in full, that its art is already this one's:
-- the skin, swipe, border art and tint, countdown binding and any native
-- dispel registration stay exactly as that style left them.
function Icons:Resize(record, style)
    if record.native and not record.button:CanBeAccessedInContext() then
        record.stale = true return false
    end
    assert(type(style)=="table" and style.suppressCountdown==record.suppressCountdown,
        "BlitzFramesTwo Beta: aura icon requires its matching compiled style")
    assert(record.base.shape==style.shape,
        "BlitzFramesTwo Beta: an aura icon is resized only within its styled shape")
    record.button:SetSize(style.layoutSize, style.layoutSize)
    core.SizePlateIconBase(record.base, style.visualSize)
    core.SizePlateBorder(record.border, style.borderSize, style.borderStyle, style.shape)
    if not record.suppressCountdown then
        core.SizePlateCountdown(record.countdownArt, style.countdownSize)
    end
    return true
end

function Icons:Style(record, style)
    if record.native and not record.button:CanBeAccessedInContext() then
        record.stale = true return false
    end
    record.stale = nil
    assert(type(style)=="table" and style.suppressCountdown==record.suppressCountdown,
        "BlitzFramesTwo Beta: aura icon requires its matching compiled style")
    local shape,borderStyle=style.shape,style.borderStyle
    -- Layout owns the full footprint. Borderless and close-rim artwork fill
    -- that footprint; Solid retains its selected inner image size.
    local layoutSize, visualSize = style.layoutSize, style.visualSize
    record.button:SetSize(layoutSize, layoutSize)
    core.StylePlateIconBase(record.base, visualSize, shape)
    core.StylePlateIconSwipe(record.cooldown, style.swipeAlpha, shape)
    local alpha=core.StylePlateBorder(record.border,style.borderSize,borderStyle,
        style.red,style.green,style.blue,shape)
    if borderStyle=="none" then
        assert(alpha==nil,"BlitzFramesTwo Beta: borderless aura style must not return a visible border")
        record.borderAlpha=1 -- Neutral multiplier; the selected border is hidden.
    else
        record.borderAlpha=PublicNumber(alpha,0,1,
            "BlitzFramesTwo Beta: aura border recipe requires its public alpha")
    end
    if record.suppressCountdown then
        -- These categories own a native duration swipe with no numeric text.
        record.cooldown:SetHideCountdownNumbers(true)
    else
        core.StylePlateCountdown(record.countdownArt, visualSize,
            style.countdownSize,style.countdownMode)
    end
    return true
end
