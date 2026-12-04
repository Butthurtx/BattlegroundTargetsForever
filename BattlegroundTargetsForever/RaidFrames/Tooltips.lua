-- Blizzard owns tooltip contents and visible refresh; this owner only routes
-- current live raid buttons and retires their hover callback on lifecycle changes.
local _,core=...
local module=core.modules.raidframes
local Tooltips={}
module.Tooltips=Tooltips
assert(type(UnitFrame_OnEnter)=="function" and type(UnitFrame_OnLeave)=="function"
    and GameTooltip and type(GameTooltip.IsOwned)=="function",
    "BlitzFramesTwo: native raid unit tooltip handlers are required")

local function Live(row,unit)
    return module.Runtime.active and row.listening==true and unit~=nil
        and row.unit==unit and row.frame.unit==unit and row.positionHost:IsVisible()
end

local function Dismiss(row,fade)
    local state=row.unitTooltip
    state.serial=state.serial+1
    state.hovered=false
    row.frame.UpdateTooltip=nil
    if GameTooltip:IsOwned(row.frame) then
        if fade then UnitFrame_OnLeave(row.frame) else GameTooltip:Hide() end
    end
end

function Tooltips:Enter(row)
    local state=row.unitTooltip
    local unit=row.unit
    if not Live(row,unit) then Dismiss(row,false) return end
    state.serial=state.serial+1
    state.hovered=true
    local serial=state.serial
    UnitFrame_OnEnter(row.frame)
    -- Native tooltip hooks can retire or rebind the row synchronously. A newer
    -- hover invocation owns its own callback and must not be cleared here.
    if state.serial~=serial then
        -- A native handler can finish publishing its callback after a nested
        -- leave/hide. Clear that late write, but preserve a newer live hover.
        if not state.hovered then Dismiss(row,false) end
        return
    end
    if not Live(row,unit) then Dismiss(row,false) end
end

function Tooltips:Refresh(row)
    if row.unitTooltip.hovered and GameTooltip:IsOwned(row.frame) then
        self:Enter(row)
    end
end

function Tooltips:Hide(row)
    Dismiss(row,false)
end

function Tooltips:Register(row)
    assert(row.unitTooltip==nil,"BlitzFramesTwo: duplicate raid tooltip registration")
    row.unitTooltip={serial=0,hovered=false}
    row.frame:HookScript("OnEnter",function() self:Enter(row) end)
    row.frame:HookScript("OnLeave",function() Dismiss(row,true) end)
    row.frame:HookScript("OnHide",function() self:Hide(row) end)
end
