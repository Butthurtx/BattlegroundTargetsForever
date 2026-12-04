-- Native text bindings, not timer inspection. Reference: Workshop A53 countdown.
local _, private = ...
local templates

assert(C_DurationUtil and type(C_DurationUtil.CreateDurationTextBinding)=="function"
    and type(C_DurationUtil.CreateDuration)=="function" and C_CurveUtil
    and type(C_CurveUtil.CreateColorCurve)=="function" and C_StringUtil
    and type(C_StringUtil.CreateNumericRuleFormatter)=="function"
    and Enum and Enum.DurationTextBindingProperty and Enum.NumericRuleFormatRounding
    and Enum.LuaCurveType and type(CreateColor)=="function",
    "BlitzFramesTwo Beta: native plate duration text APIs are required")

local function Templates()
    if templates then return templates end
    local formatter = C_StringUtil.CreateNumericRuleFormatter()
    formatter:AddBreakpoint({ threshold = 0, step = 1, rounding = Enum.NumericRuleFormatRounding.Up, format = "%d" })
    -- Drawn on plates in the client's font, so in the client's language (a menu
    -- language the client lacks would draw boxes there).
    local Locale = private.facade.Locale
    formatter:AddBreakpoint({ threshold = 60, format = Locale:Get("MINUTES"),
        components = { { div = 60, step = 1, rounding = Enum.NumericRuleFormatRounding.Up } } })
    formatter:AddBreakpoint({ threshold = 3600, format = Locale:Get("HOURS"),
        components = { { div = 3600, step = 1, rounding = Enum.NumericRuleFormatRounding.Up } } })
    templates = {}
    for _, mode in ipairs({ "new", "legacy" }) do
        local curve = C_CurveUtil.CreateColorCurve()
        curve:SetType(Enum.LuaCurveType.Step)
        curve:AddPoint(0, CreateColor(1, 1, 1, 1))
        if mode == "new" then curve:AddPoint(5.000001, CreateColor(1, 1, 1, 0)) end
        local binding = C_DurationUtil.CreateDurationTextBinding()
        binding:SetFormatter(formatter)
        binding:SetTextColorCurve(curve, Enum.DurationTextBindingProperty.RemainingDuration)
        binding:SetExpiredText("") binding:SetZeroDurationText("")
        binding:SetUpdateInterval(0.05) binding:SetEnabled(false)
        templates[mode] = { binding = binding }
    end
    return templates
end

function private.NewPlateCountdown(parent, cooldown, native, preview)
    assert(not native or type(parent.SetDurationText)=="function",
        "BlitzFramesTwo Beta: native aura duration-text sink is required")
    local layer = CreateFrame("Frame", nil, parent)
    layer:SetAllPoints(parent) layer:SetFrameLevel(cooldown:GetFrameLevel() + 4)
    layer:EnableMouse(false)
    local text = layer:CreateFontString(nil, "OVERLAY")
    text:SetTextColor(1, 1, 1, 1) text:SetShadowColor(0, 0, 0, 0)
    text:SetJustifyH("CENTER") text:SetWordWrap(false)
    local record = { layer = layer, text = text, parent = parent,
        cooldown = cooldown, native = native, preview = preview, running = false }
    if not native and not preview then
        -- Only our ordinary trinket widget; never hook a native aura button.
        layer:HookScript("OnHide", function()
            if record.binding then record.binding:SetEnabled(false) end
        end)
        layer:HookScript("OnShow", function()
            if record.binding then record.binding:SetEnabled(record.running) end
        end)
    end
    return record
end

-- The text has one font owner. A size change alone restates nothing else:
-- its anchor, appearance and native duration binding stay as styled.
function private.SizePlateCountdown(record, size)
    private.facade.Media:ApplyBuiltinFont(record.text, size, false)
end

function private.StylePlateCountdown(record, _iconSize, size, mode)
    assert(mode=="new" or mode=="legacy","BlitzFramesTwo Beta: invalid countdown appearance")
    -- Original text-only appearance; keep the accepted native timing. A53.
    private.SizePlateCountdown(record, size)
    record.text:ClearAllPoints()
    record.text:SetPoint("CENTER", record.parent, "CENTER", 0, 0)
    if record.preview then record.mode = mode return end
    record.cooldown:SetHideCountdownNumbers(true)
    if record.mode == mode then return end
    local options = Templates()[mode]
    if record.native then
        -- Container copies configuration and owns the secret duration/lifecycle.
        record.parent:SetDurationText(record.text, options)
    else
        if not record.binding then
            record.binding = C_DurationUtil.CreateDurationTextBinding()
            record.duration = C_DurationUtil.CreateDuration()
        end
        record.binding:Assign(options.binding)
        record.binding:SetFontString(record.text)
        record.binding:SetDuration(record.currentDuration or record.duration)
        record.binding:SetEnabled(record.running and record.layer:IsVisible())
    end
    record.mode = mode
end

-- Duration handles are forwarded, never inspected or compared. BG times plain.
-- @hot
function private.DrawPlateCountdown(record, hasDurationObject, durationObject, expiresAt, duration)
    if not record.binding then return end
    if hasDurationObject then
        record.currentDuration = durationObject
        record.binding:SetDuration(durationObject)
        record.running = true
    elseif expiresAt > 0 then
        record.duration:SetTimeFromEnd(expiresAt, duration)
        record.currentDuration = record.duration
        record.binding:SetDuration(record.duration)
        record.running = true
    else
        record.duration:Reset()
        record.currentDuration = record.duration
        record.binding:SetDuration(record.duration)
        record.running = false
    end
    record.binding:SetEnabled(record.running and record.layer:IsVisible())
    record.binding:UpdateFontString()
end

function private.ClearPlateCountdown(record)
    if not record.binding then return end
    record.running = false
    record.binding:SetEnabled(false)
    record.duration:Reset() record.currentDuration = record.duration
    record.binding:SetDuration(record.duration)
    record.text:SetText("")
end
