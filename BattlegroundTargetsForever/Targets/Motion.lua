-- Native gameplay effects retain their own status/entrance contracts.
local _, core = ...
local private = core.modules.targets

local DEATH_DRAIN_HOLD, DEATH_DRAIN_TIME = 0.35, 0.28
local WAITING_TEXT_PULSE_RATE, WAITING_TEXT_PULSE_MIN = 0.28, 0.30

-------------------------------------------------------------------------------
-- Light show: flaring rays behind an icon -- the objective icon (both art
-- families) and the death marker. Baked into a flipbook
-- (Workshop/ObjectiveRays/make_lightshow.py replays the lab's "light show,
-- halfway" with medium beams: 16 x 16 frames, 256 at 30 fps, an exact 8.5 s
-- loop, white), drawn and tinted like the glow under the icon. One texture
-- and one group per icon (it was eight native flares each); every show
-- starts at its own point in the loop, so carriers never flare in step. A
-- flipbook only changes texture coordinates, so it needs no wait for the
-- bar's load-in.
-------------------------------------------------------------------------------
-- 64px cells, BC3 alpha: the same 256-frame grid and timing.
local LIGHT_SHOW = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\User\\ObjectiveLightShow64.blp"
local SHOW_GRID, SHOW_FRAMES, SHOW_FPS = 16, 256, 30
local SHOW_LOOP = SHOW_FRAMES / SHOW_FPS
local showSerial = 0
local NO_SHOW = {}

-- An icon's show (key "objective" or "dead") as a list, for the provider
-- to resize and tint with the glow.
function private.LightShowFlares(entry, key)
    return entry.lightShows and entry.lightShows[key] or NO_SHOW
end

-- One show's texture and group on a host, unsized and unplaced: the bars'
-- below, and a nameplate's objective icon (Plates/Widgets.lua), which sizes,
-- places and tints it.
function private.NewLightShow(host, name)
    local texture = host:CreateTexture(name, "ARTWORK")
    texture:SetTexture(LIGHT_SHOW)
    texture:SetTexCoord(0, 1 / SHOW_GRID, 0, 1 / SHOW_GRID)
    texture:SetBlendMode("ADD")
    local group = texture:CreateAnimationGroup()
    group:SetLooping("REPEAT")
    local book = group:CreateAnimation("FlipBook")
    book:SetFlipBookRows(SHOW_GRID) book:SetFlipBookColumns(SHOW_GRID)
    book:SetFlipBookFrames(SHOW_FRAMES) book:SetDuration(SHOW_LOOP)
    showSerial = showSerial + 1
    return { texture = texture, group = group, phase = ((showSerial * 0.618) % 1) * SHOW_LOOP }
end

local function NewShow(entry, key, icon, glow)
    local show = private.NewLightShow(entry.statusHost, entry.statusHost:GetName() .. "LightShow" .. key)
    show.texture:SetSize(glow:GetWidth(), glow:GetHeight())
    show.texture:SetPoint("CENTER", icon, "CENTER", 0, 0)
    show.texture:SetVertexColor(glow:GetVertexColor())
    return show
end

-- key names the show; icon is what it centres on; glow is the glow under it
-- (its size and colour).
function private.NativeLightShow(entry, key, icon, glow, on)
    local shows = entry.lightShows and entry.lightShows[key]
    if not on then
        for _, show in ipairs(shows or NO_SHOW) do
            show.group:Stop()
            show.texture:Hide()
        end
        return
    end
    if not shows then
        shows = { NewShow(entry, key, icon, glow) }
        entry.lightShows = entry.lightShows or {}
        entry.lightShows[key] = shows
    end
    local show = shows[1]
    if not show.group:IsPlaying() then
        show.texture:Show()
        show.group:Play(false, show.phase)
    end
end

-------------------------------------------------------------------------------
-- Death drain: the ghost bar holds, then collapses leftward and fades.
-------------------------------------------------------------------------------
function private.NativeDeathDrain(entry, onFinished)
    local g = entry.drainGroup
    if not g then
        g = entry.healthGhost:CreateAnimationGroup()
        local collapse = g:CreateAnimation("Scale")
        collapse:SetStartDelay(DEATH_DRAIN_HOLD) collapse:SetDuration(DEATH_DRAIN_TIME)
        collapse:SetScaleFrom(1, 1) collapse:SetScaleTo(0.001, 1)
        collapse:SetOrigin("LEFT", 0, 0) collapse:SetSmoothing("IN")
        local fade = g:CreateAnimation("Alpha")
        fade:SetStartDelay(DEATH_DRAIN_HOLD) fade:SetDuration(DEATH_DRAIN_TIME)
        fade:SetFromAlpha(1) fade:SetToAlpha(0) fade:SetSmoothing("IN")
        entry.drainGroup = g
    end
    g:Stop()
    g:SetScript("OnFinished", function()
        entry.healthGhost:Hide()
        entry.healthGhost:SetAlpha(1)
        if onFinished then onFinished() end
    end)
    entry.healthGhost:SetWidth(entry.appliedWidth or 1)
    entry.healthGhost:SetAlpha(1)
    entry.healthGhost:Show()
    g:Play()
end

function private.NativeDeathDrainStop(entry)
    if entry.drainGroup then entry.drainGroup:Stop() end
    entry.healthGhost:SetAlpha(1)
end

-------------------------------------------------------------------------------
-- Waiting text: a slow brightness bounce while a column is empty.
-------------------------------------------------------------------------------
function private.NativeWaitingPulse(label, on)
    local g = label.pulseGroup
    if not on and not g then
        label:SetAlpha(1)
        return
    end
    if not g then
        g = label:CreateAnimationGroup()
        g:SetLooping("BOUNCE")
        local pulse = g:CreateAnimation("Alpha")
        pulse:SetDuration(1 / WAITING_TEXT_PULSE_RATE / 2) pulse:SetSmoothing("IN_OUT")
        pulse:SetFromAlpha(1) pulse:SetToAlpha(WAITING_TEXT_PULSE_MIN)
        label.pulseGroup = g
    end
    if on then
        if not g:IsPlaying() then g:Play() end
    else
        g:Stop()
        label:SetAlpha(1)
    end
end
