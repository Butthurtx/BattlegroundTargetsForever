local _, core = ...
local module = core.modules.raidframes
local Material = module.Material
local Prediction = {}
local WHITE = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga"
assert(type(issecretvalue)=="function" and type(CreateFrame)=="function"
    and type(CreateUnitHealPredictionCalculator)=="function" and type(UnitGetDetailedHealPrediction)=="function"
    and type(Enum)=="table" and type(Enum.StatusBarInterpolation)=="table"
    and type(Enum.UnitMaximumHealthMode)=="table" and type(Enum.UnitIncomingHealClampMode)=="table"
    and type(Enum.UnitHealAbsorbMode)=="table",
    "BlitzFramesTwo Beta: native raid prediction APIs are required")
local function NativeCode(value)
    return not issecretvalue(value) and type(value)=="number" and value==value
        and value>=0 and value<math.huge and value%1==0
end
local SNAP,MAXIMUM,CLAMP,ABSORB=Enum.StatusBarInterpolation.Immediate,
    Enum.UnitMaximumHealthMode.Default,Enum.UnitIncomingHealClampMode.MissingHealth,
    Enum.UnitHealAbsorbMode.ReducedByIncomingHeals
assert(NativeCode(SNAP) and NativeCode(MAXIMUM) and NativeCode(CLAMP) and NativeCode(ABSORB),
    "BlitzFramesTwo Beta: native raid prediction policy members are required")
local calculator

local function Calculator()
    if not calculator then
        local prepared=CreateUnitHealPredictionCalculator()
        prepared:SetMaximumHealthMode(MAXIMUM)
        prepared:SetIncomingHealClampMode(CLAMP)
        prepared:SetIncomingHealOverflowPercent(1)
        prepared:SetHealAbsorbMode(ABSORB)
        assert(type(prepared.GetMaximumHealth)=="function" and type(prepared.GetIncomingHeals)=="function",
            "BlitzFramesTwo Beta: native raid prediction readers are required")
        calculator=prepared
    end
    return calculator
end

local geometryWrites=setmetatable({}, {__mode="k"})
local function Dimension(value)
    assert(not issecretvalue(value) and (value==nil or type(value)=="number"
        and value==value and value>0 and value<math.huge),
        "BlitzFramesTwo Beta: prediction geometry requires a public positive width")
    return value
end
local function GeometryObject(value,optional)
    assert(not issecretvalue(value) and (optional and value==nil
        or type(value)=="table" or type(value)=="userdata"),
        "BlitzFramesTwo Beta: prediction geometry requires its owned native objects")
    return value
end
local function AnchorDriver(driver,bar,width,current)
    if not current() then return false end
    driver:ClearAllPoints()
    if not current() then return false end
    driver:SetWidth(width)
    if not current() then return false end
    -- Native anchors follow the interpolated health edge without reading
    -- the health bar's value, percentage, texture width or screen position.
    local health=bar:GetStatusBarTexture()
    if not current() then return false end
    GeometryObject(health)
    driver:SetPoint("TOPLEFT",health,"TOPRIGHT",0,0)
    if not current() then return false end
    driver:SetPoint("BOTTOMLEFT",health,"BOTTOMRIGHT",0,0)
    return current()
end

function Prediction:Layout(row)
    local driver=GeometryObject(row.predictionBar,true)
    if driver==nil then return end
    local width=Dimension(row.appliedWidth)
    if width==nil then return end
    local bar=GeometryObject(row.bar)
    local success=row.predictionGeometrySuccess
    if success and success.driver==driver and success.bar==bar and success.width==width
        and geometryWrites[driver]==success.write then return end
    local request,write={},{}
    row.predictionGeometryRequest=request
    row.predictionGeometrySuccess=nil
    local function Current()
        if row.predictionGeometryRequest~=request then return false end
        return GeometryObject(row.predictionBar,true)==driver and GeometryObject(row.bar)==bar
            and Dimension(row.appliedWidth)==width
    end
    local complete = AnchorDriver(driver, bar, width, Current)
    -- A resumed older native write can make a nested success uncertain.
    -- Only a later genuine layout retries; never erase the newer record.
    geometryWrites[driver]=write
    if row.predictionGeometryRequest==request then
        row.predictionGeometryRequest=nil
        if complete then
            row.predictionGeometrySuccess={driver=driver,bar=bar,width=width,write=write}
        end
    end

end

local function Create(row)
    local receipt={}
    row._predictionConstruction=receipt
    local parent,frame,unit,bar=row.content,row.frame,row.unit,row.bar
    local driver,source,host,shape,reveal,fill
    local geometryWidth,geometrySuccess
    local function Current()
        return row._predictionConstruction==receipt and row.predictionBar==nil
            and row.content==parent and row.frame==frame and row.unit==unit and row.bar==bar
    end
    local complete = (function()
    local level = row.bar:GetFrameLevel()+1
    driver = CreateFrame("StatusBar", nil, row.content)
    driver:EnableMouse(false)
    driver:SetFrameLevel(level)
    driver:SetStatusBarTexture(WHITE)
    driver:SetMinMaxValues(0, 1)
    driver:SetValue(0, SNAP)
    source = driver:GetStatusBarTexture()
    source:SetAlpha(0)
    source:SetSnapToPixelGrid(false) source:SetTexelSnappingBias(0)
    host = CreateFrame("Frame", nil, row.content)
    host:EnableMouse(false)
    host:SetFrameLevel(level)
    host:SetAllPoints(row.content)
    shape = Material.Mask(host, row.content)
    reveal = Material.Mask(host, source, WHITE)
    fill = Material.Texture(host, "ARTWORK", 0)
    Material.TrackFill(fill)
    fill:SetAllPoints(row.content)
    fill:SetDesaturated(true)
    fill:SetVertexColor(.46, .92, .67)
    fill:SetAlpha(.25)
    fill:AddMaskTexture(shape) fill:AddMaskTexture(reveal)
    host:Hide()
    if not Current() then return false end
    geometryWidth=Dimension(row.appliedWidth)
    if geometryWidth~=nil then
        GeometryObject(bar)
        local function CurrentGeometry()
            return Current() and Dimension(row.appliedWidth)==geometryWidth
        end
        if not AnchorDriver(driver,bar,geometryWidth,CurrentGeometry) then return false end
        geometrySuccess={driver=driver,bar=bar,width=geometryWidth,write={}}
    end
        return Current() and Dimension(row.appliedWidth)==geometryWidth
    end)()
    if not complete then

        for index=1,2 do
            local owned
            if index==1 then owned=host else owned=driver end
            if owned and row.predictionHost~=owned and row.predictionBar~=owned then
                owned.Hide(owned)

            end
        end
        if row._predictionConstruction==receipt then row._predictionConstruction=nil end

        return false
    end
    row.predictionBar,row.predictionHost,row.predictionFill=driver,host,fill
    row.predictionShape,row.predictionReveal=shape,reveal
    if geometrySuccess then geometryWrites[driver]=geometrySuccess.write end
    row.predictionGeometrySuccess=geometrySuccess
    row._predictionConstruction=nil
    return true
end

function Prediction:Reset(row)
    row._predictionConstruction=nil
    -- This marker records only our own successful Show, never a heal value.
    row.predictionShownHost = nil
    if not row.predictionBar then return end
    row.predictionHost:Hide()
    row.predictionBar:SetMinMaxValues(0, 1)
    row.predictionBar:SetValue(0, SNAP)
end

function Prediction:Update(row, unit)
    -- Authored menu/Test/Labs examples never gather live healing data.
    -- Death and connection are already public row state, independent of
    -- restricted incoming-heal amounts.
    if row.sample or not unit or row.dead or row.connected == false then
        self:Reset(row)
        return
    end
    local values = Calculator()
    UnitGetDetailedHealPrediction(unit, "player", values)
    local maximum = values:GetMaximumHealth()
    local _, incoming = values:GetIncomingHeals()
    if not row.predictionBar and not Create(row) then return end
    row.predictionBar:SetMinMaxValues(0, maximum)
    row.predictionBar:SetValue(incoming, SNAP)
    -- A zero native fill has no visible mask area. Do not inspect incoming
    -- healing to decide whether to show, resize or recolour the artwork.
    -- Create/Reset/Update are the only writers of this private host state.
    -- Keep every native sample/value write; avoid only a repeated owned Show.
    if row.predictionShownHost ~= row.predictionHost then
        row.predictionHost:Show()
        row.predictionShownHost = row.predictionHost
    end
end

module.Prediction=Prediction