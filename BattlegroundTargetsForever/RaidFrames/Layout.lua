-- Public grid/size geometry shared by secure rows, authored samples and UI.
-- Instance and roster boundaries supply capacity; no timer runs.
local _,core=...
local Settings=core.facade.Settings
local Layout={contextPending=true,liveReady=false}
core.modules.raidframes.Layout=Layout
local PROFILES={
    small={label="2|3",capacity=3}, eight={label="8",capacity=8}, medium={label="10",capacity=10},
    large={label="15",capacity=15}, epic={label="40",capacity=40},
    duel={label="1",capacity=1},
}
for key,profile in pairs(PROFILES) do
    profile.path="raidframes.common.sizes."..key.."."
    profile.width,profile.height,profile.custom=profile.path.."width",profile.path.."height",profile.path.."custom"
    profile.keys={tall="raidframes.common."..key..".tall",
        wide="raidframes.common."..key..".wide"}
    -- Eight owns the shared non-epic orientation; sizes and anchors stay independent.
    profile.layout=(key=="epic" or key=="duel") and profile.path.."layout" or "raidframes.common.sizes.eight.layout"
    profile.positions={}
    for _,mode in ipairs({"tall","wide"}) do
        profile.positions[mode]="raidframes.common.positions."..key.."."..mode.."."
    end
    if key~="duel" then
        profile.keys.single="raidframes.common."..key..".single"
        profile.positions.single="raidframes.common.positions."..key..".single."
    end
    -- Battleground Targets Forever: Epic's groups of five, four to a band.
    if key=="epic" then
        profile.keys.blocks="raidframes.common.epic.blocks"
        profile.positions.blocks="raidframes.common.positions.epic.blocks."
    end
end

function Layout:Rows(capacity,mode)
    -- Reserve the full secure column, so a combat join cannot wrap at an
    -- older8/10/15 roster boundary before protected geometry can refresh.
    if mode=="single" then return 40 end
    local wide=mode=="wide"
    if capacity<=3 then return wide and 1 or math.max(1,capacity) end
    if capacity<=8 then return wide and 2 or 4 end
    if capacity<=10 then return wide and 2 or 5 end
    if capacity<=15 then return wide and 3 or 5 end
    -- Battleground Targets Forever: Epic groups of five (side by side, or
    -- four to a band in "blocks"); the older wide layout keeps rows of eight.
    if mode=="tall" or mode=="blocks" then return 5 end
    return wide and 5 or 8
end

-- Groups per band in the "blocks" layout.
Layout.BLOCK_GROUPS=4

-- Battleground Targets Forever: Epic's groups of five stand apart, as the
-- Epic targets' columns do: a gap between groups side by side and, in
-- "blocks", between the two bands. Half a bar's height, at least 6.
function Layout:Gaps(mode,profile,height)
    if profile~="epic" or (mode~="tall" and mode~="blocks") then return 0,0 end
    local gap=math.max(6,math.floor((height or 0)*.5+.5))
    return gap,mode=="blocks" and gap or 0
end

-- Pixel offset of a grid cell from the top-left (y grows downward).
function Layout:Point(index,stride,mode,width,height,spacing,profile)
    local x,y=self:Cell(index,stride,mode)
    local gx,gy=self:Gaps(mode,profile,height)
    local band=mode=="blocks" and math.floor(y/stride) or 0
    return x*(width+spacing)+x*gx,y*(height+spacing)+band*gy,x,y
end

-- Pixel size of the whole grid.
function Layout:Extent(count,stride,mode,width,height,spacing,profile)
    local columns,rows=self:Bounds(count,stride,mode)
    local gx,gy=self:Gaps(mode,profile,height)
    local bands=mode=="blocks" and math.ceil(rows/stride) or 1
    return columns*width+(columns-1)*(spacing+gx),rows*height+(rows-1)*spacing+(bands-1)*gy,columns,rows
end

-- A line follows the selected orientation: a column vertically, a row horizontally.
function Layout:Stride(capacity,mode)
    local rows=self:Rows(capacity,mode)
    return mode=="wide" and math.ceil(capacity/rows) or rows
end

function Layout:Cell(index,stride,mode)
    local line=math.floor((index-1)/stride)
    local slot=(index-1)%stride
    if mode=="blocks" then
        local per=self.BLOCK_GROUPS
        return line%per,math.floor(line/per)*stride+slot
    end
    if mode=="wide" then return slot,line end
    return line,slot
end

function Layout:Bounds(count,stride,mode)
    local slots=math.min(count,stride)
    local lines=math.ceil(count/stride)
    if mode=="blocks" then
        local per=self.BLOCK_GROUPS
        local bands=math.ceil(lines/per)
        local rest=count-(bands-1)*per*stride
        return math.min(lines,per),(bands-1)*stride+math.min(stride,rest)
    end
    if mode=="wide" then return slots,lines end
    return lines,slots
end

function Layout:RefreshContext()
    local operation={}
    self.contextOperation=operation
    self.liveReady,self.contextPending=false,false
    local function Current()return self.contextOperation==operation end
    local allowed,kind=core.IsRaidFrameBattlegroundAllowed()
    if not Current() then return false,"superseded" end
    self.instanceAllowed,self.instanceKind=allowed,kind
    if allowed~=true then
        self.liveReady,self.contextPending=false,allowed==nil
        return false,allowed==nil and "pending_context" or "inactive"
    end
    local fixed=core.ReadRaidFrameLayoutContext()
    if not Current() then return false,"superseded" end
    if fixed==nil then self.liveReady,self.contextPending=false,true return false,"pending_context" end
    local actual=fixed>0 and fixed or core.ReadRaidFrameGroupSize()
    if not Current() then return false,"superseded" end
    if actual==nil then self.liveReady,self.contextPending=false,true return false,"pending_context" end
    local profile
    if actual<=5 then profile="small"
    elseif actual<=8 then profile="eight"
    elseif actual<=10 then profile="medium"
    elseif actual<=15 then profile="large"
    else profile="epic" end
    -- Battleground Targets Forever: the duel frame (the player alone).
    if core.duelActive and kind~="pvp" then actual,profile=1,"duel" end
    self.fixedCapacity,self.groupCapacity,self.profile=fixed,actual,profile
    self.liveReady,self.contextPending=true,false
    return true
end

function Layout:AutomaticProfile()
    return self.profile
end

function Layout:SizeProfile()
    if core.IsSuiteTestWanted() and self.testProfile then return self.testProfile end
    return self:AutomaticProfile()
end

function Layout:TestCapacity()
    local key=self:SizeProfile()
    if key==nil then return nil end
    if key=="small" and self.fixedCapacity==2 then return 2 end
    return PROFILES[key].capacity
end

local function Stored(path) return Settings:Get(path) end
local function Desired(path) return core.GetDesiredSetting(path) end
function Layout:Size(desired,key)
    key=key or self:SizeProfile()
    if key==nil then return nil,nil end
    local profile=PROFILES[key]
    local Read=desired and Desired or Stored
    if key~="medium" and Read(profile.custom) then
        return Read(profile.width),Read(profile.height)
    end
    -- Ten keeps the former shared default dimensions. Eight is copied once during
    -- settings materialization; untouched larger/smaller sizes still inherit.
    return Read("raidframes.common.width"),Read("raidframes.common.height")
end

function Layout:Mode(desired,key)
    key=key or self:SizeProfile()
    if key==nil then return nil end
    return (desired and Desired or Stored)(PROFILES[key].layout)
end

function Layout:SizeKey(key)
    key=key or self:SizeProfile()
    if key==nil then return nil end
    return PROFILES[key].keys[self:Mode(true,key)]
end

function Layout:Position(desired,key,mode)
    key=key or self:SizeProfile()
    if key==nil then return nil,nil end
    local Read=desired and Desired or Stored
    local path=PROFILES[key].positions[mode or self:Mode(desired,key)]
    if Read(path.."custom") then return Read(path.."x"),Read(path.."y") end
    return Read("raidframes.common.offsetX"),Read("raidframes.common.offsetY")
end

function Layout:WritePosition(x,y,key,mode,inputGuard)
    assert(inputGuard,"BlitzFramesTwo Beta: raid placement requires its original input guard")
    key=key or self:SizeProfile()
    if key==nil then return false,"pending_context" end
    local path=PROFILES[key].positions[mode or self:Mode(true,key)]
    local tx,reason=Settings:Begin("raidframes","Ctrl-drag raid placement",inputGuard)
    if not tx then return false,reason end
    tx:Set(path.."x",x) tx:Set(path.."y",y) tx:Set(path.."custom",true)
    return tx:Commit()
end

function Layout:WriteMode(mode,key)
    key=key or self:SizeProfile()
    if key==nil then return false,"pending_context" end
    if mode==self:Mode(true,key) then return end
    core.StopUITestResize(false)
    core.modules.raidframes.Positioning:Stop(true)
    local tx=Settings:Begin("raidframes","Raid frame layout profile")
    tx:Set(PROFILES[key].layout,mode)
    tx:Commit()
end

function Layout:WriteSize(width,height,key)
    key=key or self:SizeProfile()
    if key==nil then return false,"pending_context" end
    local path=key=="medium" and "raidframes.common." or PROFILES[key].path
    local tx=Settings:Begin("raidframes","Raid frame size profile")
    tx:Set(path.."width",width) tx:Set(path.."height",height)
    if key~="medium" then tx:Set(path.."custom",true) end
    tx:Commit()
end

function Layout:LiveCapacity()
    if core.IsSuiteTestWanted() and self.testProfile then return self:TestCapacity() end
    local key=self:SizeProfile()
    if self.groupCapacity==nil or key==nil then return nil end
    return math.max(self.groupCapacity,PROFILES[key].capacity)
end

function Layout:LiveRows(mode)
    local capacity=self:LiveCapacity()
    if capacity~=nil then return self:Rows(capacity,mode) end
end
function Layout:LiveStride(mode)
    local capacity=self:LiveCapacity()
    if capacity~=nil then return self:Stride(capacity,mode) end
end

function Layout:TestProfileAllowed(key)
    if not PROFILES[key] then return false end
    if core.GetSuiteTestVenue()=="dueling" then return key=="duel" end
    if core.GetSuiteTestVenue()=="epicBattleground" then return key=="epic" end
    return key=="eight" or key=="medium" or key=="large"
end

-- Suite mode changes are event driven. Settle the old profile's held edits
-- before selecting the new specimen; no settings are reset or copied here.
function Layout:SetTestVenue(venue)
    local current=self:SizeProfile()
    local key,profile
    if venue=="epicBattleground" or venue=="dueling" then
        local own=venue=="dueling" and "duel" or "epic"
        if current~="epic" and current~="duel" then self.normalTestProfile=self.testProfile end
        key,profile=own,own
    elseif current==nil or current=="epic" or current=="small" or current=="duel" then
        profile=self.normalTestProfile
        key=profile or self:AutomaticProfile()
        if key==nil or key=="epic" or key=="small" then key,profile="eight","eight" end
    end
    if not key then return end
    if key==current then self.testProfile=profile return false end
    core.StopUITestResize(false)
    core.modules.raidframes.Positioning:Stop(true)
    local changed=key~=self:SizeProfile()
    self.testProfile=profile
    return changed
end

function Layout:SelectTestProfile(key)
    if not self:TestProfileAllowed(key) or not core.IsSuiteTestWanted() or not core.CanUseSuiteTest()
        or not core.modules.raidframes.Venues:Get("raidframes.common.enabled") then return end
    if key==self:SizeProfile() then return end
    core.StopUITestResize(false)
    core.modules.raidframes.Positioning:Stop(true)
    self.testProfile=key
    local module=core.modules.raidframes
    module.Runtime:RefreshGeometry({size=true,layout=true,position=true})
    module.Showcase:Refresh({size=true,layout=true,position=true})
    core.RefreshOptionControls({["raidframes.common"]=true},false)
    core.RefreshUIPreviewScales()
end

function Layout:ClearTestProfile()
    self.normalTestProfile=nil
    if not self.testProfile then return end
    self.testProfile=nil
    local runtime=core.modules.raidframes.Runtime
    if not self.liveReady then runtime:Refresh() return end
    if core.modules.raidframes.Venues:ForProfile(self:SizeProfile())~=runtime.settingsVenue then runtime:Refresh()
    else runtime:RefreshGeometry({size=true,layout=true}) end
end
