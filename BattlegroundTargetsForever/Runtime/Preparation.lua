-- One finite queue for optional, unclaimed preparation. Live unit binding
-- never enters this queue: consumers complete needed work synchronously.
local _,private=...
local jobs,order={},{}
local worker,loading
local MAX_STEPS,FRAME_MS=4,1
assert(type(GetTimePreciseSec)=="function", "BlitzFramesTwo Beta: native precise preparation clock is required")
local function Clock() return GetTimePreciseSec()*1000 end

local function Sleep()
    worker:Hide()
    if not next(jobs) then worker:UnregisterAllEvents() end
end
local function Wake()
    if not next(jobs) or not private.worldEntered or loading or InCombatLockdown() then Sleep()
    else worker:Show() end
end
local function Remove(key,job)
    if jobs[key]~=job then return end
    jobs[key]=nil
    for i=#order,1,-1 do if order[i]==key then table.remove(order,i) end end
end
local function Pump()
    -- A failed preparation step must surface once rather than repeat on
    -- every display frame. Successful work explicitly wakes the worker.
    worker:Hide()
    if not private.worldEntered or loading or InCombatLockdown() then Sleep() return end
    local started=Clock()
    for _=1,MAX_STEPS do
        local key=order[1]
        if not key then break end
        table.remove(order,1)
        order[#order+1]=key
        local job=jobs[key]
        local done=job.step()
        if done then Remove(key,job) end
        if Clock()-started>=FRAME_MS then break end
    end
    Wake()
end
local function EnsureWorker()
    if worker then return end
    worker=CreateFrame("Frame", "BlitzBetaCorePreparation")
    worker:Hide()
    worker:SetScript("OnUpdate",Pump)
    worker:SetScript("OnEvent",function(_,event)
        if event=="PLAYER_ENTERING_WORLD" then private.worldEntered=true
        elseif event=="LOADING_SCREEN_ENABLED" then loading=true
        elseif event=="LOADING_SCREEN_DISABLED" then loading=false end
        Wake()
    end)
end

function private.QueuePreparation(key,step)
    assert(type(key)=="string" and type(step)=="function","invalid preparation job")
    EnsureWorker()
    if not jobs[key] then order[#order+1]=key end
    jobs[key]={step=step}
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","LOADING_SCREEN_ENABLED","LOADING_SCREEN_DISABLED","PLAYER_REGEN_ENABLED"}) do
        worker:RegisterEvent(event)
    end
    Wake()
end

function private.CancelPreparation(key)
    if not worker then return end
    local job=jobs[key]
    if job then Remove(key,job) end
    Wake()
end
