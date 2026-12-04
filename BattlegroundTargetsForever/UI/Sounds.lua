-- Core-owned UI sound family. Playback is lazy and rate-limited; the volume
-- setting selects a separately baked asset because PlaySoundFile has no gain
-- argument.
local _, private = ...

local UI = private.facade.UI or {}
private.facade.UI = UI
local Settings = private.facade.Settings
local lastPlay = {}
local minimumGap = {
    TabSelect = 0.25,
    PanelOpen = 0.65,
    PanelClose = 0.45,
    Toggle = 0.16,
    ButtonClick = 0.12,
    SliderTick = 0.10,
}

function UI:PlaySound(name)
    if self ~= UI or not private.ready
       or Settings:Get("core.shared.uiSoundEnabled") ~= true then
        return
    end
    local volume = Settings:Get("core.shared.uiSoundVolume") or 1
    local step = math.floor(volume * 5 + 0.5) * 20
    if step <= 0 then return end
    if step > 100 then step = 100 end
    name = minimumGap[name] and name or "ButtonClick"
    local now = GetTime()
    local previous = lastPlay[name]
    if previous and now - previous < minimumGap[name] then return end
    lastPlay[name] = now
    PlaySoundFile("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\"
        .. name .. "_" .. step .. ".ogg", "SFX")
end
