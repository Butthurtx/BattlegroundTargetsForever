-- One real unit LoC acquisition boundary for raid lockouts.
-- Missing exposure is unknown; native API errors never become empty scans.
local _,core=...
local api=C_LossOfControl
assert(type(issecretvalue)=="function" and type(UnitExists)=="function"
    and api and type(api.GetActiveLossOfControlDataCountByUnit)=="function"
    and type(api.GetActiveLossOfControlDataByUnit)=="function"
    and type(api.GetActiveLossOfControlDuration)=="function",
    "BlitzFramesTwoBeta: native unit loss-of-control APIs are required")
local NativeLoC={}
core.NativeLoC=NativeLoC

local function Present(unit)
    if issecretvalue(unit) or unit==nil then return false end
    assert(type(unit)=="string" and unit~="",
        "BlitzFramesTwoBeta: LoC requires a public unit token")
    local exists=UnitExists(unit)
    if issecretvalue(exists) or exists==nil then return false end
    assert(type(exists)=="boolean","BlitzFramesTwoBeta: invalid native unit existence")
    return exists
end

local function Integer(value,message,minimum)
    if issecretvalue(value) or value==nil then return nil end
    assert(type(value)=="number" and value==value and value<math.huge
        and value>=minimum and value%1==0,message)
    return value
end

local function Index(index)
    return Integer(index,"BlitzFramesTwoBeta: invalid public LoC index",1)
end

local function Entry(unit,index)
    local data=api.GetActiveLossOfControlDataByUnit(unit,index)
    if issecretvalue(data) or data==nil then return nil end
    assert(type(data)=="table","BlitzFramesTwoBeta: invalid native LoC entry")
    local priority=Integer(data.priority,"BlitzFramesTwoBeta: invalid native LoC priority",0)
    if priority==nil then return nil end
    return priority,data
end

function NativeLoC:Count(unit)
    if not Present(unit) then return nil end
    return Integer(api.GetActiveLossOfControlDataCountByUnit(unit),
        "BlitzFramesTwoBeta: invalid native LoC count",0)
end

function NativeLoC:Duration(unit,index)
    if not Present(unit) then return nil end
    index=Index(index)
    if index==nil then return nil end
    local duration=api.GetActiveLossOfControlDuration(unit,index)
    -- The handle is public; its contents may be restricted. A whole missing
    -- or restricted handle cannot be indexed by a curve consumer.
    if issecretvalue(duration) or duration==nil then return nil end
    local kind=type(duration)
    assert((kind=="userdata" or kind=="table")
        and type(duration.EvaluateTotalDuration)=="function",
        "BlitzFramesTwoBeta: invalid native LoC duration handle")
    return duration
end

function NativeLoC:FindPriority(unit,wanted)
    assert(Integer(wanted,"BlitzFramesTwoBeta: invalid requested LoC priority",0)~=nil,
        "BlitzFramesTwoBeta: requested LoC priority must be public")
    local count=self:Count(unit)
    if count==nil then return false end
    for index=1,count do
        local priority,data=Entry(unit,index)
        if priority==nil then return false end
        if priority==wanted then
            local icon=data.iconTexture
            if not issecretvalue(icon) then
                if icon==nil then return false end
                assert(type(icon)=="number","BlitzFramesTwoBeta: invalid native LoC icon")
            end
            local duration=self:Duration(unit,index)
            if duration==nil then return false end
            return true,index,icon,duration
        end
    end
    return true
end
