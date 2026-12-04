local _, private = ...
local Plates = BlitzBetaCore.Plates
local Showcase = {}
private.PlateShowcase = Showcase

Showcase.record = { name = private.NativeNames:PublicFull("Showcase","Example"), side = "enemy", classToken = "MAGE", showcase = true }
BlitzBetaCore.TeamTargets:Showcase(Showcase.record)

local previews = {}     -- sample plate -> exact desired holder

local running
function Showcase:Start(venue)
    venue=private.NameplateSettingsVenue(venue)
    if running and self.venue==venue then return end
    if running then self:Stop() end
    if running then return end
    self.venue=venue
    local owned = {}; running = owned
    do (function()
        if running == owned then Plates:Showcase(self.record) end
    end)() end

end

function Showcase:Stop()
    if not running then return end

    running = nil
    Plates.Showcase(Plates, nil)

end

function Showcase:IsRunning() return running ~= nil end

function Showcase:AttachPreview(plate, venue, isCurrent)
    assert(type(isCurrent)=="function", "BlitzFramesTwo Beta: preview intent owner is required")
    if previews[plate] then return previews[plate].root end
    local owned = {}; previews[plate] = owned
    local function Current()
        if previews[plate] ~= owned then return false end
        local current = isCurrent()
        assert(not issecretvalue(current) and type(current)=="boolean",
            "BlitzFramesTwo Beta: preview intent must return a public boolean")
        return current
    end
    local result = (function()
        if not Current() then return nil end
        local root=Plates:AttachSample(plate,self.record,private.NameplateSettingsVenue(venue),Current)
        if previews[plate] ~= owned then return nil end
        owned.root=root or Plates:OverlayForSample(plate)
        if not owned.root then return nil end
        -- A departed intent may retain deferred physical cleanup. Its text
        -- authority is cancelled now and cannot resume while that waits.
        if not Current() then Plates:SuspendSamplePresentation(plate) return nil end
        return owned.root
    end)()

    if not result and previews[plate] == owned and not owned.root then
        previews[plate]=nil
    end
    return result
end

function Showcase:DetachPreview(plate)
    local owned=previews[plate]
    if not owned then return end
    previews[plate] = nil
    Plates.DetachSample(Plates, plate)

end