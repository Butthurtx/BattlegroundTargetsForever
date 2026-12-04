local _, core = ...
local IsSecret = issecretvalue
assert(type(IsSecret)=="function", "BlitzFramesTwo Beta: public material colours require the native secret checker")
local Art = core.modules.targets.BarArt
local Material = {}
core.modules.raidframes.Material = Material
-- A completed/failed native write can make this exact texture uncertain even
-- when a nested request has already published its own success. Keep its state
-- intact; the next genuine caller detects the changed marker and repaints.
local paints = setmetatable({}, {__mode="k"})
-- Compact Paper perimeter: its narrow rounding follows the small bar mask.
-- Padding/slice cells match the vector sources, independent of row size.
local ROOT = "Interface\\AddOns\\BattlegroundTargetsForever\\RaidFrames\\Textures\\"
Material.GLOW, Material.RIM = ROOT.."PaperGlowTight.tga", ROOT.."PaperRimThin.tga"
Material.SHADOW = ROOT.."PaperGlow.tga"
Material.PAPER_FILL = ROOT.."BarPaperFillBottomBaked.tga"
Material.CENTRE_LIGHT = ROOT.."PaperCentreLight.tga"
Material.PERIMETER_PADDING, Material.PERIMETER_SLICE = 10, 14

-- Battleground Targets Forever: raid bar/background textures and the drop
-- shadow, chosen in Global Settings. "default" keeps the Paper art; any other
-- name is a LibSharedMedia statusbar texture.
Material.TEXTURE_PATH = "core.shared.media.raidTexture"
Material.BACKGROUND_PATH = "core.shared.media.raidBackground"
Material.SHADOW_PATH = "core.shared.raidShadow"
local tracked = {fill=setmetatable({}, {__mode="k"}), background=setmetatable({}, {__mode="k"})}
local kindPath = {fill=Material.TEXTURE_PATH, background=Material.BACKGROUND_PATH}
local shadows = setmetatable({}, {__mode="k"})
local function SharedMedia()
    local stub = LibStub
    if issecretvalue(stub) or type(stub) ~= "table" or type(stub.GetLibrary) ~= "function" then return nil end
    local ok, library = pcall(stub.GetLibrary, stub, "LibSharedMedia-3.0", true)
    if ok and type(library) == "table" and type(library.Fetch) == "function" then return library end
end
local function Read(path)
    local Settings = core.facade and core.facade.Settings
    if not Settings then return nil end
    local ok, value = pcall(Settings.Get, Settings, path)
    if ok and not issecretvalue(value) then return value end
end
local function Asset(kind)
    local name = Read(kindPath[kind])
    if type(name) ~= "string" or name == "default" then return Material.PAPER_FILL end
    local media = SharedMedia()
    if not media then return Material.PAPER_FILL end
    local fetched, asset = pcall(media.Fetch, media, "statusbar", name, true)
    if fetched and not issecretvalue(asset)
        and (type(asset) == "string" and asset ~= "" or type(asset) == "number" and asset > 0) then
        return asset
    end
    return Material.PAPER_FILL
end
function Material.FillAsset() return Asset("fill") end
local function Paint(texture, asset)
    texture:SetTexture(asset, "CLAMP", "CLAMP", "LINEAR")
end
-- Registers a region that follows the selected raid texture of that kind.
function Material.Track(texture, kind)
    tracked[kind][texture] = true
    Paint(texture, Asset(kind))
    return texture
end
function Material.TrackFill(texture) return Material.Track(texture, "fill") end
function Material.TrackBackground(texture) return Material.Track(texture, "background") end
local function ShadowAlpha() return Read(Material.SHADOW_PATH) == false and 0 or 1 end
function Material.TrackShadow(texture)
    shadows[texture] = true
    texture:SetAlpha(ShadowAlpha())
    return texture
end
function Material.RefreshFills()
    for kind, set in pairs(tracked) do
        local asset = Asset(kind)
        for texture in pairs(set) do pcall(Paint, texture, asset) end
    end
    local alpha = ShadowAlpha()
    for texture in pairs(shadows) do pcall(texture.SetAlpha, texture, alpha) end
end
do
    local watched = {[Material.TEXTURE_PATH]=true, [Material.BACKGROUND_PATH]=true, [Material.SHADOW_PATH]=true}
    local previous = core.OnSettingsChanged
    core.OnSettingsChanged = function(generation, sections)
        if previous then previous(generation, sections) end
        if sections and not sections["core.shared"] then return end
        local paths = core.GetChangedSettingPaths and core.GetChangedSettingPaths(sections)
        if paths then
            local any = false
            for path in pairs(watched) do if paths[path] then any = true end end
            if not any then return end
        end
        Material.RefreshFills()
    end
    -- Shared media from other addons may register after these rows exist.
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_LOGIN")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:SetScript("OnEvent", function() Material.RefreshFills() end)
end

function Material.Texture(parent, layer, level)
    local texture = parent:CreateTexture(nil, layer, nil, level)
    texture:SetSnapToPixelGrid(false) texture:SetTexelSnappingBias(0)
    return texture
end

function Material.Mask(parent, relative, path, wrap)
    local mask = parent:CreateMaskTexture()
    mask:SetTexture(path or Art.MASK, wrap or "CLAMPTOBLACKADDITIVE", wrap or "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(relative)
    mask:SetSnapToPixelGrid(false) mask:SetTexelSnappingBias(0)
    return mask
end

function Material.Feathers(parent)
    return Material.Mask(parent, parent, Art.FEATHER, "CLAMPTOWHITE"),
        Material.Mask(parent, parent, Art.FEATHER_LEFT, "CLAMPTOWHITE")
end

function Material:Apply(row)
    local bar = row.bar
    local state = {fill=bar:GetStatusBarTexture()}
    Material.TrackFill(state.fill)
    state.fill:SetHorizTile(false) state.fill:SetVertTile(false)
    state.fill:SetDesaturated(true)
    state.shape = self.Mask(bar, row.content)
    state.right, state.left = self.Feathers(bar)
    -- Background and foreground have independent range fades, while the
    -- common visual host still owns zoom and entrance motion.
    local backdropHost = CreateFrame("Frame", nil, row.overlayHost)
    backdropHost:EnableMouse(false)
    backdropHost:SetAllPoints(row.content)
    backdropHost:SetFrameLevel(row.content:GetFrameLevel())
    state.backdropHost = backdropHost
    -- Keep the shape outside both fades so mask alpha cannot multiply them.
    state.backdropShape = self.Mask(row.overlayHost, row.content)
    state.backdrop = self.Texture(backdropHost, "BACKGROUND", -8)
    state.backdrop:SetAllPoints(row.content)
    -- The opaque baked surface includes the missing-health paper and light.
    Material.TrackBackground(state.backdrop)
    state.backdrop:SetDesaturated(true)
    state.backdrop:AddMaskTexture(state.backdropShape)
    state.fill:AddMaskTexture(state.shape)
    state.fill:AddMaskTexture(state.right) state.fill:AddMaskTexture(state.left)
    state.fill:SetSnapToPixelGrid(false) state.fill:SetTexelSnappingBias(0)
    return state
end

function Material:Layout(row, width)
    local state = row.material
    Art.AnchorFeathers(state.right, state.left, state.fill, width)
end

local function Component(value)
    assert(not IsSecret(value) and (value==nil or type(value)=="number"
        and value==value and value~=math.huge and value~=-math.huge),
        "BlitzFramesTwo Beta: material colour requires public finite RGB")
    -- Preserve the existing nil palette policy; its wider removal is separate.
    if value==nil then return .6 end
    return value
end

local function Recipe(row)
    local red,green,blue,dead=row.red,row.green,row.blue,row.dead
    red,green,blue=Component(red),Component(green),Component(blue)
    assert(not IsSecret(dead) and (dead==nil or type(dead)=="boolean"),
        "BlitzFramesTwo Beta: material death state must be public")
    return red,green,blue,dead
end

function Material:Colour(row)
    local state=row.material
    assert(not IsSecret(state) and type(state)=="table",
        "BlitzFramesTwo Beta: material colour requires its owned state")
    local backdrop=state.backdrop
    assert(not IsSecret(backdrop) and (type(backdrop)=="table" or type(backdrop)=="userdata"),
        "BlitzFramesTwo Beta: material colour requires its owned backdrop")
    local red,green,blue,dead=Recipe(row)
    local success=state.colourSuccess
    if success and success.backdrop==backdrop and success.paint==paints[backdrop]
        and success.red==red and success.green==green and success.blue==blue and success.dead==dead then return end

    local request,paint={},{}
    state.colourRequest=request
    state.colourSuccess=nil
    local function Current()
        -- Do not inspect a replacement owner's recipe after retirement.
        if row.material~=state or state.backdrop~=backdrop or state.colourRequest~=request then return false end
        local r,g,b,d=Recipe(row)
        return r==red and g==green and b==blue and d==dead
    end
    local attempted,accepted=false,false
    do (function()
        local trough=Art.TroughColour(red,green,blue,dead)
        if not Current() then return end
        local r,g,b=trough:GetRGBA()
        if not Current() then return end
        attempted=true
        -- This required native setter has a void result. Only throwing fails.
        backdrop:SetVertexColor(.06+r,.06+g,.06+b,1)
        accepted=Current()
    end)() end
    if attempted then paints[backdrop]=paint end
    if state.colourRequest==request then
        state.colourRequest=nil
        if accepted then
            state.colourSuccess={backdrop=backdrop,paint=paint,red=red,green=green,blue=blue,dead=dead}
        end
    end

end