local _, core = ...
local private = core.modules.targets
local Fonts = assert(core.RuntimeFonts, "BlitzFramesTwo Beta: runtime font provider is required")
assert(private.TargetsText==nil, "BlitzFramesTwo Beta: Targets text owner already exists")
local Text, key = {}, {}
local regions=setmetatable({}, {__mode="kv"})
private.TargetsText = Text

local function Current(life,record)
    local lives=rawget(life.host,key)
    return lives~=nil and lives[life.kind]==life
        and (not record or life.records[record.region]==record and regions[record.region]==record)
end
local function DropRecords(life)
    for region,record in pairs(life.records)do
        if regions[region]==record then regions[region]=nil end
    end
    life.records={}
end
local function Retire(life)
    if not Current(life)then return end
    rawget(life.host,key)[life.kind]=nil
    DropRecords(life)
    Fonts:Retire(life.fonts)
end

local function Publish(life,record)
    if not Current(life,record)then return false end
    local text=""
    if record.ready then text=record.text end
    if record.painted and record.paintedText==text then return true end
    do (function()
        local setter=record.region.SetText
        if not Current(life,record)then return end
        assert(type(setter)=="function", "BlitzFramesTwo Beta: native Targets SetText is required")
        setter(record.region,text)
        if not Current(life,record)then return end
        record.painted=true
        record.paintedText=text
    end)() end

    return Current(life,record)
end
local function Life(host,kind)
    local lives=rawget(host,key)
    if not lives then lives={};rawset(host,key,lives)end
    local life=lives[kind]
    if life then return life end
    life={host=host,kind=kind,records={}}
    lives[kind]=life
    local owner = Fonts.NewOwner(Fonts, function()return Current(life)end, function(region,ready,status)
            local record=life.records[region]
            if not record or not Current(life,record)then return end
            record.ready,record.status=ready,status
            Publish(life,record)
        end)

    life.fonts=owner
    return life
end

function Text:Retire(host,kind)
    assert(self==Text, "BlitzFramesTwo Beta: invalid Targets text receiver")
    if not host then return end
    local lives=rawget(host,key)
    if not lives then return end
    if kind then
        local life=lives[kind]
        if life then Retire(life)end
        return
    end
    -- All old lifetimes lose authority before any fallible native cleanup.
    rawset(host,key,nil)

    for _,life in pairs(lives)do
        DropRecords(life)
        Fonts.Retire(Fonts, life.fonts)

    end

end

function Text:Cancel(host,kind,region)
    assert(self==Text, "BlitzFramesTwo Beta: invalid Targets text receiver")
    local lives=rawget(host,key)
    local life=lives and lives[kind]
    if not life or not life.records[region]then return end
    local record=life.records[region]
    life.records[region]=nil
    if regions[region]==record then regions[region]=nil end
    Fonts.Cancel(Fonts, life.fonts, region)

    if Current(life)and next(life.records)==nil then Retire(life)end

end

function Text:RetirePools(pools)
    assert(self==Text, "BlitzFramesTwo Beta: invalid Targets text receiver")
    local hosts={}
    for _,pool in ipairs(pools)do
        hosts[#hosts+1]=pool
        if pool.preparationWork then hosts[#hosts+1]=pool.preparationWork end
        for _,index in ipairs(pool.entryIndices)do hosts[#hosts+1]=pool.entries[index]end
    end
    local retired={}
    for _,host in ipairs(hosts)do
        local lives=rawget(host,key)
        rawset(host,key,nil)
        if lives then
            for _,life in pairs(lives)do DropRecords(life);retired[#retired+1]=life end
        end
    end

    for _,life in ipairs(retired)do
        Fonts.Retire(Fonts, life.fonts)

    end

end

function Text:RetirePool(pool)
    assert(self==Text, "BlitzFramesTwo Beta: invalid Targets text receiver")
    self:RetirePools({pool})
end

function Text:Paint(host,kind,region,text,requested,name,size,flags)
    assert(not issecretvalue(self)and not issecretvalue(host)
        and not issecretvalue(kind)and not issecretvalue(region)
        and self==Text and type(host)=="table" and type(kind)=="string",
        "BlitzFramesTwo Beta: invalid Targets text owner")
    assert(not issecretvalue(text)and type(text)=="string",
        "BlitzFramesTwo Beta: selected Targets text must be public")
    assert(not issecretvalue(requested)and not issecretvalue(name)
        and not issecretvalue(size)and not issecretvalue(flags),
        "BlitzFramesTwo Beta: selected Targets font recipe must be public")
    local life=Life(host,kind)
    local previous=life.records[region]
    local record=previous
    if not previous or previous.text~=text or previous.requested~=requested
        or previous.name~=name or previous.size~=size or previous.flags~=flags then
        record={life=life,region=region,text=text,requested=requested,name=name,size=size,flags=flags}
        life.records[region]=record
    elseif previous.status~="pending"then
        return previous.ready,previous.status
    end
    local previousRegion=regions[region]
    regions[region]=record
    local ready, status = (function()
        if previousRegion and previousRegion~=previous and previousRegion~=record then
            local old=previousRegion.life
            self:Cancel(old.host,old.kind,region)
        end
        if not Current(life,record)then return false,"cancelled"end
        return Fonts:Bind(life.fonts,region,requested,name,size,flags)
    end)()

    if not Current(life,record)then return false,"cancelled"end
    if status=="cancelled"then self:Cancel(host,kind,region);return false,status end
    record.ready,record.status=ready,status
    if not Publish(life,record)then return false,"cancelled"end
    return ready,status
end

