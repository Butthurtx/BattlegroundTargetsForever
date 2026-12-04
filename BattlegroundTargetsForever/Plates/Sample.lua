local _, private = ...
local WIDTH, HEIGHT = 216, 24

function private.NewSamplePlate(parent)
    local art = private.modules.targets.BarArt
    local plate = CreateFrame("Frame", nil, parent)
    plate:SetSize(WIDTH, HEIGHT)
    local Materials=assert(private.StatusBarMaterials,"BlitzFramesTwo Beta: sample material owner is required")
    local materialLease,materialCurrent,materialEpoch
    local materialOwner=Materials:NewOwner(function()
        if materialLease==nil then return false end
        return materialCurrent()
    end)
    function plate:BeginMaterials(lease,Current)
        assert(not issecretvalue(lease)and type(lease)=="table"and type(Current)=="function",
            "BlitzFramesTwo Beta: sample material mount owner is required")
        Materials:Revoke(materialOwner)
        materialLease,materialCurrent,materialEpoch=lease,Current,{}
        local epoch=materialEpoch
        local current = Materials.Activate(Materials, materialOwner)

        return current and materialLease==lease and materialEpoch==epoch
    end
    function plate:RevokeMaterials(lease)
        if materialLease~=lease then return end
        materialLease,materialCurrent=nil,nil
        Materials:Revoke(materialOwner)
    end
    plate:HookScript("OnHide",function()
        local lease,epoch=materialLease,materialEpoch
        if lease==nil then return end
        local visible = (function()
            local shown=plate:IsVisible()
            assert(not issecretvalue(shown)and type(shown)=="boolean",
                "BlitzFramesTwo Beta: sample material visibility must be public")
            return shown
        end)()

        if materialLease==lease and materialEpoch==epoch and not visible then Materials:Retire(materialOwner)end
    end)
    plate:HookScript("OnShow",function()
        if materialLease~=nil then plate:BeginMaterials(materialLease,materialCurrent)end
    end)
    local unitFrame = CreateFrame("Frame", nil, plate)
    unitFrame:SetAllPoints(plate)

    -- The bar's body, under the rounded mask.
    local shape = unitFrame:CreateMaskTexture()
    shape:SetTexture(art.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    shape:SetAllPoints(unitFrame)
    local backdrop = unitFrame:CreateTexture(nil, "BACKGROUND")
    backdrop:SetAllPoints(unitFrame)
    art.Backdrop(backdrop)
    backdrop:AddMaskTexture(shape)
    local sheen = unitFrame:CreateTexture(nil, "BACKGROUND", nil, 1)
    sheen:SetAllPoints(unitFrame)
    art.Sheen(sheen)
    sheen:AddMaskTexture(shape)

    local health = CreateFrame("StatusBar", nil, unitFrame)
    health:SetAllPoints(unitFrame)
    health:SetMinMaxValues(0, 1)
    health:SetValue(0.85)
    Materials:Initialize(materialOwner,health)
    local mask = health:CreateMaskTexture()
    mask:SetTexture(art.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(health)
    local cap = art.CapWidth(WIDTH)
    local trough = health:CreateTexture(nil, "BACKGROUND")
    trough:SetPoint("TOPLEFT", health, "TOPLEFT", 0, 0)
    trough:SetPoint("BOTTOMRIGHT", health, "BOTTOMRIGHT", -cap, 0)
    trough:AddMaskTexture(mask)
    local troughCap = health:CreateTexture(nil, "BACKGROUND", nil, 1)
    troughCap:SetTexture("Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Blizzard\\White.tga")
    troughCap:SetPoint("TOPRIGHT", health, "TOPRIGHT", 0, 0)
    troughCap:SetPoint("BOTTOMLEFT", health, "BOTTOMRIGHT", -cap, 0)
    troughCap:AddMaskTexture(mask)
    -- The fill's soft ends.
    local feather = health:CreateMaskTexture()
    feather:SetTexture(art.FEATHER, "CLAMPTOWHITE", "CLAMPTOWHITE")
    local featherLeft = health:CreateMaskTexture()
    featherLeft:SetTexture(art.FEATHER_LEFT, "CLAMPTOWHITE", "CLAMPTOWHITE")
    for _, edge in ipairs({ feather, featherLeft }) do
        edge:SetSnapToPixelGrid(false)
        edge:SetTexelSnappingBias(0)
    end

    unitFrame.healthBar = health
    plate.UnitFrame, plate.health = unitFrame, health
    plate.trough, plate.troughCap, plate.mask = trough, troughCap, mask
    plate.feather, plate.featherLeft = feather, featherLeft

    -- The fill follows the shared media choice, as the bars' does; a new
    -- fill texture takes the masks and soft ends again.
    function plate:RefreshArt(textureMedia)
        return Materials:Plan(materialOwner,self.health,art.FILL,textureMedia,"sample",
            function(_,fill,Call)
                if fill~=self.maskedFill then
                    self.maskedFill=fill
                    if not Call(fill.AddMaskTexture,fill,self.mask)then return end
                    if not Call(fill.AddMaskTexture,fill,self.feather)then return end
                    if not Call(fill.AddMaskTexture,fill,self.featherLeft)then return end
                    if not art.AnchorMaterialFeathers(self.feather,self.featherLeft,fill,Call)then return end
                end
                if not Call(fill.SetSnapToPixelGrid,fill,false)then return end
                Call(fill.SetTexelSnappingBias,fill,0)
            end)
    end

    function plate:SetSampleClass(classToken)
        local colour = RAID_CLASS_COLORS[classToken]
        local trough = art.TROUGH[classToken]
        self.health:SetStatusBarColor(colour.r, colour.g, colour.b, 1)
        self.trough:SetColorTexture(trough.left:GetRGBA())
        self.troughCap:SetGradient("HORIZONTAL", trough.left, trough.right)
    end

    -- Resource only: the current preview configures its explicit recipe.
    return plate
end