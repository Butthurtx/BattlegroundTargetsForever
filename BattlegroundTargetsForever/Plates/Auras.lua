local _, private = ...

local KEYS = { "defensive", "offensive", "activeCC", "dispellable", "debuffs" }
local Auras = {}
private.PlateAuras = Auras
assert(C_CVar and type(C_CVar.GetCVar)=="function" and type(issecretvalue)=="function",
    "BlitzFramesTwo Beta: native personal aura CVar reads are required")
local nativeReady, readyCategories = false, {}
local pools = {}
local poolConstruction={}
local personalPolicy,personalObserved,personalSettled,personalSerial=nil,false,false,0
local RefreshPersonalPolicy, UpdatePersonalWatch
local GROUP_IDS = { "primary", "secondary" }
local FILTERS = {
    private.AuraIcons.Filters.defensive,
    private.AuraIcons.Filters.offensive,
    { "HARMFUL|CROWD_CONTROL" },
    { "HELPFUL|RAID_PLAYER_DISPELLABLE" },
    { "HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY|!CROWD_CONTROL" },
}
local RAID_COMBAT_DISPELLABLE = "HELPFUL|RAID_PLAYER_DISPELLABLE|RAID_IN_COMBAT"
-- Authored native candidate filters: the container checks stealability and
-- total duration internally, without addon reads of restricted aura data.
local STEALABLE_CANDIDATES = { isStealable = true }
local SHORT_DISPELLABLE_CANDIDATES = { maxDuration = 30 }
local SHORT_STEALABLE_CANDIDATES = { isStealable = true, maxDuration = 30 }
local PERSONAL_DEBUFFS = { nameplateShowAll = false, nameplateShowPersonal = true }
local ALL_PERSONAL_DEBUFFS = { nameplateShowAll = false }

local values = setmetatable({}, { __index = function(_, path) return private.GetNameplateSetting(path) end })
local styles = {}
local STYLE_POLICY={colour="preference",countdown="preference"}

local PERSONAL_CVAR="nameplateShowAllPersonalAuras"
local function ReadPersonalPolicy()
    local value=C_CVar.GetCVar(PERSONAL_CVAR)
    if issecretvalue(value) or value==nil then return nil end
    assert(value=="0" or value=="1",
        "BlitzFramesTwo Beta: personal aura CVar requires a public0/1 value")
    if value=="1" then return ALL_PERSONAL_DEBUFFS end
    return PERSONAL_DEBUFFS
end
local function SameBinding(pool,serial)
    if pool.root.auras~=pool or pool.serial~=serial then return false end
    local binding=pool.binding
    if not binding then return pool.unit==nil end
    local session=private.environmentSession
    return pool.unit==binding.unit and pool.root.unit==binding.unit and pool.root.nativeLease==binding.nativeLease and binding.nativeLease.active==true
        and session==binding.session and session.domainID==binding.domainID and session.sessionEpoch==binding.epoch
end
local function OwnsPool(pool,serial)
    return pool.root.auras==pool and pool.serial==serial
end
local function Binding(pool,unit)
    local session=private.environmentSession
    if not session or session.domainID==nil or session.sessionEpoch==nil then return nil end
    local nativeLease=pool.root.nativeLease
    if not nativeLease or nativeLease.active~=true then return nil end
    return {unit=unit,nativeLease=nativeLease,session=session,domainID=session.domainID,epoch=session.sessionEpoch}
end
-- A construction result belongs to one public root/settings/session scope.
-- A nested constructor is a newer owner, never an alternate backend.
local function ConstructionScope(root)
    local session=private.environmentSession
    return {unit=root.unit,nativeLease=root.nativeLease,profile=private.activeProfile,
        generation=private.settingsSnapshotGeneration,session=session,
        domainID=session and session.domainID,epoch=session and session.sessionEpoch}
end
local function ConstructionScopeCurrent(root,scope)
    local session=private.environmentSession
    return root.unit==scope.unit and root.nativeLease==scope.nativeLease
        and (scope.nativeLease==nil or scope.nativeLease.active==true)
        and private.activeProfile==scope.profile and private.settingsSnapshotGeneration==scope.generation
        and session==scope.session and (session==nil
            or session.domainID==scope.domainID and session.sessionEpoch==scope.epoch)
end
local function CleanupContainer(pool,index,container)
    if not container then return end
    local function Owned()
        local published=pool.groups[index]
        return not published or published.container~=container
    end
    for _,method in ipairs({"SetEnabled","SetUnit","Hide"}) do
        if not Owned() then break end
        if method=="SetEnabled" then container:SetEnabled(false)
        elseif method=="SetUnit" then container:SetUnit("none")
        else container:Hide() end
    end
end

local function RetirePersonal(pool,serial,revision)
    local group=pool.groups[5]
    if not group then return end

    local function Current()
        return OwnsPool(pool,serial) and pool.groups[5]==group
            and (revision==nil or personalSerial==revision)
    end
    local function Call(fn)
        if not Current() then return false end
        fn()

        return Current()
    end
    if group.enabled~=false and Current() then
        group.enabled=nil
        if Call(function()group.container:SetEnabled(false)end) then group.enabled=false end
    end
    if group.boundUnit~="none" and Current() then
        group.boundUnit=nil
        if Call(function()group.container:SetUnit("none")end) then group.boundUnit="none" end
    end
    if group.shown~=false and Current() then
        group.shown=nil
        if Call(function()group.container:SetShown(false)end) then group.shown=false end
    end

end
local function ReleasePool(pool,serial)
    if not OwnsPool(pool,serial) then return end
    pool.serial=serial+1
    local release=pool.serial
    pool.unit,pool.binding=nil,nil

    local function Attempt(fn)
        if not OwnsPool(pool,release) then return false end
        fn()

        return OwnsPool(pool,release)
    end
    Attempt(function()pool.host:Hide()end)
    for _,group in pairs(pool.groups) do
        if not OwnsPool(pool,release) then break end
        if group.enabled~=false and OwnsPool(pool,release) then
            group.enabled=nil
            if Attempt(function()group.container:SetEnabled(false)end) then group.enabled=false end
        end
        if group.boundUnit~="none" and OwnsPool(pool,release) then
            group.boundUnit=nil
            if Attempt(function()group.container:SetUnit("none")end) then group.boundUnit="none" end
        end
    end
    if OwnsPool(pool,release) then pool.leftWanted,pool.rightWanted=0,0 end

end
local function Invoke(pool,serial,fn)
    fn()

end

-- Only the personal-debuff group consumes this policy. A current native CVar
-- event can update its retained containers without rebuilding any category.
local function ConfigurePersonal(pool,revision)
    local serial,group=pool.serial,pool.groups[5]
    if not group then return end
    local function Current()
        return revision==personalSerial and SameBinding(pool,serial) and pool.groups[5]==group
    end
    if revision~=personalSerial then return end
    if not Current() then RetirePersonal(pool,serial,revision) return end
    if personalPolicy==nil then RetirePersonal(pool,serial,revision) return end
    if not group.candidatesApplied or group.candidates~=personalPolicy then
        group.candidatesApplied,group.candidates=nil,nil
        group.container:SetAuraGroupCandidateFilters("primary",personalPolicy)
        if not Current() then return end
        group.candidatesApplied,group.candidates=true,personalPolicy
    end
    local enabled=pool.unit~=nil and values["nameplates.common.debuffs.enabled"]==true
    local unit=enabled and pool.unit or "none"
    if group.boundUnit~=unit then
        group.boundUnit=nil
        group.container:SetUnit(unit)
        if not Current() then return end
        group.boundUnit=unit
    end
    if group.enabled~=enabled then
        group.enabled=nil
        group.container:SetEnabled(enabled)
        if not Current() then return end
        group.enabled=enabled
    end
    if group.shown~=enabled then
        group.shown=nil
        group.container:SetShown(enabled)
        if not Current() then return end
        group.shown=enabled
    end
end
local function SyncNativeRows()
    if private.ready then private.SyncNativeAuraCVars() end
end
RefreshPersonalPolicy=function()
    personalSerial=personalSerial+1
    local revision=personalSerial
    local nextPolicy = ReadPersonalPolicy()
    if revision~=personalSerial then return end
    if personalObserved and personalSettled and personalPolicy==nextPolicy then return end
    do
personalPolicy,personalObserved,personalSettled=nextPolicy,true,false
end
    if revision==personalSerial then

        for pool in pairs(pools) do
            if revision~=personalSerial then break end
            ConfigurePersonal(pool, revision)

        end
        if revision==personalSerial then

            if revision==personalSerial then
                personalSettled=true
                SyncNativeRows()

            end
        end

end
end
local personalFrame=CreateFrame("Frame", "BlitzFramesTwoBetaPersonalAuraPolicy")
local personalWatching=false
personalFrame:SetScript("OnEvent",function(_,_,name)
    if not personalWatching or not private.ready or private.NameplateCommonLive("debuffs")~=true then return end
    if not issecretvalue(name) and type(name)=="string" and name:lower()==PERSONAL_CVAR:lower() then
        RefreshPersonalPolicy()
    end
end)
UpdatePersonalWatch=function()
    local wanted=private.ready and private.NameplateCommonLive("debuffs")==true
    if wanted and not personalWatching then
        personalFrame:RegisterEvent("CVAR_UPDATE")
        personalWatching=true
        RefreshPersonalPolicy()
    elseif not wanted and personalWatching then
        personalFrame:UnregisterEvent("CVAR_UPDATE")
        personalWatching=false
    end
end

-------------------------------------------------------------------------------
-- One button's style, from the kept code.
-------------------------------------------------------------------------------
-- The buttons are Blizzard's (the container's frame provider). After our
-- initializeFrame they carry DenyTaintedAccessWhenAurasAreSecret: while aura
-- information is secret, addon code may not touch them, in or out of combat
-- (Blizzard_AuraContainerUtil ApplyAccessRestrictions). A button that cannot
-- be touched now is left stale and styled at the next chance: the combat
-- drop, a zone change, or its plate attaching (Surface.lua, Auras:Attach).
local function CompileStyle(key)
    if styles[key] then return styles[key] end
    local style = private.AuraIcons:CompileStyle(values,"nameplates.common."..key,
        "nameplates.common",STYLE_POLICY)
    styles[key] = style
    return style
end

local function SetStyle(record, key, compiled)
    compiled = compiled or CompileStyle(key)
    if not record.stale and private.AuraIcons:SameStyle(record.appliedStyle, compiled) then return true end
    record.appliedStyle=nil
    local ok = private.AuraIcons:Style(record,compiled)
    if ok then record.appliedStyle = compiled end
    return ok
end

local function Initialize(group, button)
    local record = private.AuraIcons:Create(button, true, group.key=="dispellable")
    SetStyle(record, group.key,group.style)
    group.records[#group.records + 1] = record
end

-------------------------------------------------------------------------------
-- One overlay's containers.
-------------------------------------------------------------------------------

local function ApplyLayout(pool,index,source,prepared,current)
    local values = source or values
    local function Native(fn)
        if current and not current() then return false end
        fn()
        return current==nil or current()
    end
    if current and not current() then return false end
    local key,group=KEYS[index],prepared or pool.groups[index]
    local c, layout = group.container, group.layout
    local size = private.PlateIconLayoutSize(values, "nameplates.common." .. key)
    local gap = private.PlateIconSpacing(values, "nameplates.common", "nameplates.common." .. key)
    local growth=(key=="dispellable" or key=="debuffs") and values["nameplates.common."..key..".growDirection"]
    local left=growth and growth=="left" or not growth and values["nameplates.common."..key..".placement"]=="left"
    local above=key=="debuffs"
    if not group.layoutApplied or group.size ~= size or group.gap ~= gap
       or group.left ~= left or group.above ~= above then
        group.layoutApplied=nil
        layout.elementWidth, layout.elementHeight = size, size
        layout.elementSpacing, layout.elementSpacingX, layout.elementSpacingY, layout.lineSpacing = gap, gap, gap, gap
        if not Native(function()c:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)end) then return false end
        if not Native(function()c:SetFlowLayoutAnchorPoint(above and (left and "BOTTOMRIGHT" or "BOTTOMLEFT") or left and "TOPRIGHT" or "TOPLEFT")end) then return false end
        if not Native(function()c:SetFlowLayoutGrowthDirection(left and AnchorUtil.FlowDirection.Left or AnchorUtil.FlowDirection.Right,
            above and AnchorUtil.FlowDirection.Up or AnchorUtil.FlowDirection.Down)end) then return false end
        for filterIndex=1,#FILTERS[index] do
            if not Native(function()c:SetAuraGroupLayout(GROUP_IDS[filterIndex],layout)end) then return false end
        end
        group.layoutApplied, group.size, group.gap, group.left, group.above = true, size, gap, left, above
    end
    local candidates
    if key == "dispellable" then
        -- Native visibility classification, independent of the player's
        -- current combat state. Keep stealability/duration as extra filters.
        local filter = values["nameplates.common.dispellable.raidInCombatOnly"]
            and RAID_COMBAT_DISPELLABLE or FILTERS[index][1]
        if group.filter ~= filter then
            group.filter=nil
            if not Native(function()c:SetAuraGroupFilterString("primary",filter)end) then return false end
            group.filter=filter
        end
        local stealable = values["nameplates.common.dispellable.filter"] == "filtered"
        if values["nameplates.common.dispellable.shortDuration"] then
            candidates = stealable and SHORT_STEALABLE_CANDIDATES or SHORT_DISPELLABLE_CANDIDATES
        elseif stealable then
            candidates = STEALABLE_CANDIDATES
        end
    elseif key == "debuffs" then
        candidates = personalPolicy
    end
    if (key == "dispellable" or key == "debuffs" and candidates~=nil)
       and (not group.candidatesApplied or group.candidates ~= candidates) then
        group.candidatesApplied,group.candidates=nil,nil
        if not Native(function()c:SetAuraGroupCandidateFilters("primary",candidates)end) then return false end
        group.candidatesApplied,group.candidates=true,candidates
    end
    return current==nil or current()
end

local function NewGroup(pool,index,source,recipes)
    local values=source or values
    local key=KEYS[index]
    local receipt={serial=pool.serial,scope=ConstructionScope(pool.root)}
    pool.constructors[index]=receipt
    local container,group
    local function Current()
        return OwnsPool(pool,receipt.serial) and pool.constructors[index]==receipt
            and pool.groups[index]==nil and ConstructionScopeCurrent(pool.root,receipt.scope)
    end
    local function Native(fn)
        if not Current() then return false end
        fn()
        return Current()
    end
    local complete = (function()
        if not Current() then return false end
        if key=="debuffs" then RefreshPersonalPolicy() end
        if not Current() then return false end
        local style
        if recipes then style=assert(recipes[key],"BlitzFramesTwo Beta: prepared aura recipe is required")
        else style=CompileStyle(key) end
        if not Current() then return false end
        container=CreateFrame("AuraContainer",nil,pool.host,"CustomAuraContainerTemplate")
        if not Current() then return false end
        group={container=container,key=key,records={},layout={},style=style,
            boundUnit="none",enabled=false,shown=false}
        assert(type(container.AddAuraGroup)=="function",
            "BlitzFramesTwo Beta: native nameplate aura containers are required")
        if not Native(function()container:SetEditModePreviewEnabled(false)end) then return false end
        if not Native(function()container:Hide()end) then return false end
        if not Native(function()container:SetEnabled(false)end) then return false end
        if not Native(function()container:SetUnit("none")end) then return false end
        if not Native(function()container:SetSize(1,1)end) then return false end
        if not Native(function()container:SetIgnoreParentAlpha(true)end) then return false end
        if not Native(function()container:SetIgnoreParentScale(false)end) then return false end
        local size=private.PlateIconLayoutSize(values,"nameplates.common."..key)
        local gap=private.PlateIconSpacing(values,"nameplates.common","nameplates.common."..key)
        local layout=group.layout
        layout.elementWidth,layout.elementHeight=size,size
        layout.elementSpacing,layout.elementSpacingX,layout.elementSpacingY,layout.lineSpacing=gap,gap,gap,gap
        for filterIndex=1,#FILTERS[index] do
            local filter=key=="dispellable" and values["nameplates.common.dispellable.raidInCombatOnly"]
                and RAID_COMBAT_DISPELLABLE or FILTERS[index][filterIndex]
            if not Native(function()
                container:AddAuraGroup(GROUP_IDS[filterIndex],filter,{
                    maxFrameCount=key=="dispellable" and 4 or 5,
                    sortMethod=AuraContainerSortMethod.AuraInstanceIDOnly,
                    initializeFrame=private.AuraIcons:GroupInitializer(key=="dispellable" and 4 or 5,function(button)
                        -- Retained groups can allocate later. Only an obsolete
                        -- unpublished constructor loses its initialization owner.
                        if Current() or pool.root.auras==pool and pool.groups[index]==group then Initialize(group,button) end
                    end),layout=layout})
            end) then return false end
            if key=="dispellable" then group.filter=filter end
        end
        return ApplyLayout(pool,index,values,group,Current)
    end)()
    if not complete or not Current() then
        CleanupContainer(pool, index, container)
        if pool.constructors[index]==receipt then pool.constructors[index]=nil end

        return nil,"superseded"
    end
    pool.groups[index]=group
    pool.constructors[index]=nil
    nativeReady,readyCategories[key]=true,true
    return group
end

-- Containers sit left and right of the plate; the target and objective widgets
-- between them push the chain out by these offsets.
local function PlaceDispellable(pool, group)
    local prefix = "nameplates.common.dispellable"
    local size = private.PlateIconLayoutSize(values, prefix)
    local x, y = values[prefix..".offsetX"],values[prefix..".offsetY"]
    local growth = values[prefix .. ".growDirection"]
    -- The native layout owns its width; no aura count or bounds are read.
    if growth == "center" then group.container:SetPoint("CENTER", pool.host, "CENTER", x, y)
    elseif growth == "left" then group.container:SetPoint("RIGHT", pool.host, "CENTER", x + size / 2, y)
    else group.container:SetPoint("LEFT", pool.host, "CENTER", x - size / 2, y) end
end

local function LayoutChain(pool, leftOffset, rightOffset)
    local operation,scope={},ConstructionScope(pool.root)
    pool.layoutOperation=operation
    if pool.left == leftOffset and pool.right == rightOffset then return end
    pool.left,pool.right=nil,nil
    local serial=pool.serial
    local function Current()
        return OwnsPool(pool,serial) and pool.layoutOperation==operation
            and ConstructionScopeCurrent(pool.root,scope)
    end
    local function Native(fn)
        if not Current() then return false end
        fn()
        return Current()
    end
    local left, right, ly, ry = nil, nil, 0, 0
    for index = 1, #KEYS do
        local key,group=KEYS[index],pool.groups[index]
        -- Its centre row is independent of the side chains. Keep its public
        -- anchor ready while disabled so Attach can enable a reserved group.
        if group and (key == "dispellable" or values["nameplates.common." .. key .. ".enabled"]) then
            local c = group.container
            local prefix = "nameplates.common." .. key
            local size = private.PlateIconLayoutSize(values, prefix)
            local x, y = values[prefix..".offsetX"],values[prefix..".offsetY"]
            local gap = values["nameplates.common.padding"]
            if not Native(function()c:ClearAllPoints()end) then return end
            if key=="dispellable" then
                if not Native(function()PlaceDispellable(pool,group)end) then return end
            elseif key=="debuffs" then
                local growth=values[prefix..".growDirection"]
                -- Compensate for the anchor edge so a single icon stays
                -- at the same position in every growth direction.
                local anchorX=x+(growth=="center" and size/2 or growth=="left" and size or 0)
                c:SetPoint(growth=="center" and "BOTTOM" or growth=="left" and "BOTTOMRIGHT" or "BOTTOMLEFT",
                    pool.host,"TOPLEFT",anchorX,gap+y)
            elseif values[prefix .. ".placement"] == "left" then
                if left then
                    c:SetPoint("TOPRIGHT", left, "TOPLEFT", -gap + x, y - ly)
                else c:SetPoint("TOPRIGHT", pool.host, "LEFT", -5 - leftOffset + x, size / 2 + y) end
                left, ly = c, y
            else
                if right then
                    c:SetPoint("TOPLEFT", right, "TOPRIGHT", gap + x, y - ry)
                else c:SetPoint("TOPLEFT", pool.host, "RIGHT", 5 + rightOffset + x, size / 2 + y) end
                right, ry = c, y
            end
            if not Current() then return end
        end
    end
    if Current() then pool.left,pool.right=leftOffset,rightOffset end
end

-- Read validated public preferences without opening the settings store or
-- binding a unit. Ambiguous character profiles/categories wait for login.
-- Styles are shared across the early pool and applied in initializeFrame,
-- before native aura buttons acquire their access restrictions.
function Auras:InitialPreparation()
    local module = private.modules.nameplates
    local paths = {}
    for _, section in ipairs({"nameplates.common", "nameplates.epicBattleground"}) do
        for _, leaf in ipairs(module.descriptor.settings.sections[section]) do
            paths[#paths + 1] = leaf.path
        end
    end
    local initial, reason = private.ReadInitialSettings(paths)
    if not initial then return nil, reason end
    local enabled = {}
    for _, key in ipairs(KEYS) do
        local base = "nameplates.common." .. key .. ".enabled"
        enabled[base] = initial[base] == true
            or initial[private.NameplateEpicPaths[base]] == true
    end
    local venue = private.ReadNameplatePreparationVenue()
    if venue==nil then return nil,"pending_context" end
    local venuePaths = venue == "epicBattleground" and private.NameplateEpicPaths
    if venuePaths then
        for original, path in pairs(venuePaths) do initial[original] = initial[path] end
    end
    local recipes, wanted = {}, false
    local reserveDispellable = private.DispellableShortcutBound()
    for _, key in ipairs(KEYS) do
        local prefix = "nameplates.common." .. key
        local on = enabled[prefix .. ".enabled"] or key == "dispellable" and reserveDispellable
        initial[prefix .. ".enabled"] = on == true
        if on then
            recipes[key] = private.AuraIcons:CompileStyle(initial,prefix,"nameplates.common",STYLE_POLICY)
            wanted = true
        end
    end
    if wanted then return initial, recipes end
    return nil, "inactive"
end

function Auras:Wanted()
    for _, key in ipairs(KEYS) do
        if values["nameplates.common." .. key .. ".enabled"] == true then return true end
    end
    return false
end

-- Build an overlay's containers for the enabled categories and style them
-- from settings. Called again, it builds only what is missing.
function Auras:Prepare(root,source,recipes)
    local values=source or values
    local reserveDispellable=not source and private.DispellableShortcutBound()
    local pool=root.auras
    if not pool then
        local receipt={scope=ConstructionScope(root)}
        poolConstruction[root]=receipt
        local host
        local function Current()
            return root.auras==nil and poolConstruction[root]==receipt
                and ConstructionScopeCurrent(root,receipt.scope)
        end
        local complete = (function()
            if not Current() then return false end
            host=CreateFrame("Frame",nil,root)
            if not Current() then return false end
            host:SetAllPoints(root)
            if not Current() then return false end
            local level=root:GetFrameLevel()
            if not Current() then return false end
            host:SetFrameLevel(level+10)
            if not Current() then return false end
            host:Hide()
            return Current()
        end)()
        if not complete or not Current() then

            if host and (root.auras==nil or root.auras.host~=host) then host.Hide(host) end
            if poolConstruction[root]==receipt then poolConstruction[root]=nil end

            return false,"superseded"
        end
        pool={root=root,host=host,groups={},serial=0,constructors={}}
        root.auras=pool
        poolConstruction[root]=nil
        pools[pool]=true
    end
    local serial=pool.serial
    for index=1,#KEYS do
        if not OwnsPool(pool,serial) then return false,"superseded" end
        if not pool.groups[index] and (values["nameplates.common."..KEYS[index]..".enabled"]==true
            or KEYS[index]=="dispellable" and reserveDispellable) then
            local group,reason=NewGroup(pool,index,values,recipes)
            if not group then
                assert(reason=="superseded","BlitzFramesTwo Beta: aura construction must report its owner")
                return false,reason
            end
        end
    end
    return true
end

-- A master-switch edit needs no button styles, filters or other categories.
-- The container's public controls remain available while its aura buttons
-- deny addon access. Disabling also stops native dynamic event registrations.
function Auras:SyncDispellable(root)
    local enabled = values["nameplates.common.dispellable.enabled"] == true
    local pool = root.auras
    if enabled and (not pool or not pool.groups[4]) then
        local prepared,reason=self:Prepare(root)
        if not prepared then
            assert(reason=="superseded","BlitzFramesTwo Beta: dispellable construction must report its owner")
            return
        end
        pool=root.auras
    end
    local group = pool and pool.groups[4]
    if not group then return end
    local unit = enabled and root.unit or "none"
    if not enabled and group.enabled then group.container:SetEnabled(false) end
    if group.boundUnit ~= unit then group.container:SetUnit(unit) group.boundUnit = unit end
    if enabled and not group.enabled then
        group.container:ClearAllPoints()
        PlaceDispellable(pool, group)
        group.container:SetEnabled(true)
    end
    if group.shown ~= enabled then group.container:SetShown(enabled) group.shown = enabled end
    group.enabled = enabled
end

function Auras:OnlyDispellableEnableChanged(sections)
    local paths = private.GetChangedSettingPaths(sections)
    local selected=private.NameplateSettingPath("nameplates.common.dispellable.enabled")
    if not paths or not paths[selected] then return false end
    for path in pairs(paths) do
        if path~=selected then return false end
    end
    return true
end

-- Restyle every button and re-lay the chain; settings changed. Answers
-- false while any button could not be styled yet (see SetStyle).
function Auras:Restyle(root)
    local pool = root.auras
    if not pool then return true end
    local styled = true
    for index = 1, #KEYS do
        local group = pool.groups[index]
        if group then
            group.style=CompileStyle(group.key)
            for recordIndex = 1, #group.records do
                local record = group.records[recordIndex]
                SetStyle(record, group.key,group.style)
                if record.stale then styled = false end
            end
            ApplyLayout(pool, index)
        end
    end
    pool.stale = not styled
    pool.left, pool.right = nil, nil
    LayoutChain(pool, pool.leftWanted or 0, pool.rightWanted or 0)
    if pool.unit then self:Attach(root, pool.unit, true) end
    return not pool.stale
end

function Auras:Layout(root, leftOffset, rightOffset)
    local pool = root.auras
    if not pool then return end
    pool.leftWanted, pool.rightWanted = leftOffset, rightOffset
    LayoutChain(pool, leftOffset, rightOffset)
end

function Auras:Attach(root,unit,force)
    local pool=root.auras
    if not pool then
        return
    end
    assert(not issecretvalue(unit) and type(unit)=="string",
        "BlitzFramesTwo Beta: plate aura owner requires a public unit token")
    local binding=Binding(pool,unit)
    if not binding then
        local release=pool.serial+1
        ReleasePool(pool,pool.serial)
        if pool.serial==release and pool.binding==nil then pool.availability="pending_context" end
        return
    end
    local previousUnit=pool.unit
    pool.serial=pool.serial+1
    local serial=pool.serial
    pool.unit,pool.binding,pool.availability=unit,binding,"available"
    local function Current()
        if SameBinding(pool,serial) then return true end
        ReleasePool(pool,serial)
        return false
    end
    Invoke(pool,serial,function()
        if pool.groups[5] then RefreshPersonalPolicy() end
        if not Current() then return end
        if pool.stale then
            local styled=true
            for index=1,#KEYS do
                local group=pool.groups[index]
                for _,record in ipairs(group and group.records or {}) do
                    if record.stale then
                        SetStyle(record,group.key,group.style)
                        if not Current() then return end
                    end
                    if record.stale then styled=false end
                end
            end
            pool.stale=not styled
        end
        if previousUnit==unit and not force then
            return
        end
        for index=1,#KEYS do
            local group=pool.groups[index]
            if group then
                local enabled=values["nameplates.common."..KEYS[index]..".enabled"]==true
                    and (index~=5 or personalSettled and personalPolicy~=nil)
                local boundUnit=enabled and unit or "none"
                if group.boundUnit~=boundUnit then
                    group.boundUnit=nil
                    group.container:SetUnit(boundUnit)
                    if not Current() then return end
                    group.boundUnit=boundUnit
                end
                if group.enabled~=enabled then
                    group.enabled=nil
                    group.container:SetEnabled(enabled)
                    if not Current() then return end
                    group.enabled=enabled
                end
                if group.shown~=enabled then
                    group.shown=nil
                    group.container:SetShown(enabled)
                    if not Current() then return end
                    group.shown=enabled
                end
            end
        end
        LayoutChain(pool,pool.leftWanted or 0,pool.rightWanted or 0)
        if not Current() then return end
        pool.host:Show()
        if not Current() then return end
    end)
end

function Auras:Detach(root)
    local pool=root.auras
    if not pool then
        return
    end
    ReleasePool(pool,pool.serial)
end

function Auras:NativeReady() return nativeReady end
function Auras:ReplacementReady(key)
    return readyCategories[key]==true and (key~="debuffs" or personalSettled and personalPolicy~=nil)
end

-- Inspect only our own public unit/enable latches, never native aura state.
function Auras:Active(root, key)
    local pool = root.auras
    if not pool or pool.unit ~= root.unit then return false end
    for index = 1, #KEYS do
        local group = pool.groups[index]
        if KEYS[index] == key then
            return group ~= nil and group.enabled == true and group.boundUnit == root.unit
        end
    end
    return false
end

-- Invalidate before Surface's settings callback prepares or restyles a plate.
-- All overlays share public recipes; native aura assignments never invalidate them.
local previousSettings = private.OnSettingsChanged
private.OnSettingsChanged = function(generation, sections)
    local venue=private.NameplateSettingsVenue()
    local section=venue=="epicBattleground" and "nameplates.epicBattleground" or "nameplates.common"
    if (not sections or sections[section]) and not Auras:OnlyDispellableEnableChanged(sections) then styles={} end
    if previousSettings then previousSettings(generation, sections) end
end

-- Is this category's container built on this overlay?
function Auras:Built(root, key)
    local pool = root.auras
    if not pool then return false end
    for index = 1, #KEYS do
        if KEYS[index] == key then return pool.groups[index] ~= nil end
    end
    error("unknown aura category " .. tostring(key))
end

function Auras:InvalidateSettingsVenue() styles={} end

local previousReady=private.OnCoreReady
private.OnCoreReady=function()
    if previousReady then previousReady() end
    UpdatePersonalWatch()
end
local previousPolicySettings=private.OnSettingsChanged
private.OnSettingsChanged=function(generation,sections)
    if previousPolicySettings then previousPolicySettings(generation,sections) end
    if not sections or sections["nameplates.common"]
        or sections["nameplates.epicBattleground"] then UpdatePersonalWatch() end
end
local previousPolicySession=private.OnEnvironmentSessionCommitted
private.OnEnvironmentSessionCommitted=function(session)
    if previousPolicySession then previousPolicySession(session) end
    UpdatePersonalWatch()
end