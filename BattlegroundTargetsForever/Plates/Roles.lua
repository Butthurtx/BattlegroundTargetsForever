local addonName, private = ...
local Map, Plates = BlitzBetaCore.Map, BlitzBetaCore.Plates
local PREFIX = "nameplates.common.enemyRole."
local ART = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\"
local SHEETS = {
    red = { all = ART .. "RoleIconsPaper6500Red.blp", healer = ART .. "RoleIconsPaper6500HealerRed.blp" },
    green = { all = ART .. "RoleIconsPaper6500.blp", healer = ART .. "RoleIconsPaper6500Healer.blp" },
}
local attached = {} -- overlay -> exact attachment, not just the reusable record
assert(type(issecretvalue) == "function", "BlitzFramesTwo Beta: native secret predicate is required")

local function Paint(root, owner)
    if attached[root] ~= owner then return false end
    local operation, record, lease = {}, owner.record, owner.lease
    owner.paint, root._plateRolePaint = operation, operation
    local generation, session, venue = private.settingsSnapshotGeneration,
        private.environmentSession, root.nameplateSettingsVenue
    local sessionVenue = session and session.venue
    local headerAffinity
    local function PureCurrent()
        return attached[root] == owner and owner.paint == operation
            and root._plateRolePaint == operation and root.record == record
            and root.mountLease == lease and root.nameplateSettingsVenue == venue
            and private.settingsSnapshotGeneration == generation
            and private.environmentSession == session and (not session or session.venue == sessionVenue)
    end
    local function Current()
        if not PureCurrent() then return false end
        local current
        if headerAffinity then current = headerAffinity()
        else current = Plates:IsCurrent(root, lease) end
        if not current or not PureCurrent() then return false end
        return private.PlateWidgetTextCurrent(root, lease.fontLease) and PureCurrent()
    end
    local icon, unpublished
    local function Hide()
        if not Current() then return false end
        local held = root._plateRole
        if held then held:Hide() end
        return Current()
    end
    local function Run()
        if not Current() then return false end
        local mode = private.GetNameplateSetting(PREFIX .. "mode", venue)
        if not Current() then return false end
        if record.npc or record.side ~= "enemy" or (mode ~= "healer" and mode ~= "all") then return Hide() end
        local live = record.showcase or private.NameplateRolesLive()
        if not Current() then return false end
        if not live then return Hide() end
        local role = record.showcase and (mode == "all" and 2 or 4) or record.roleAssigned
        if not issecretvalue(role) and type(role) ~= "number" then return Hide() end
        -- BTF: 0 (no role) or any other value has no sprite cell.
        if not issecretvalue(role) and role ~= 2 and role ~= 4 and role ~= 8 then return Hide() end
        icon = root._plateRole
        if not icon then
            icon = root._plateHeader:CreateTexture(nil, "OVERLAY", nil, 7)
            unpublished = icon
            if not Current() then return false end
            icon:SetSnapToPixelGrid(false)
            if not Current() then return false end
            icon:SetTexelSnappingBias(0)
            if not Current() then return false end
            root._plateRole, root._plateRoleSheet, unpublished = icon, nil, nil
        end
        assert(type(icon.SetSpriteSheetCell) == "function", "BlitzFramesTwo Beta: native role sprite sink is required")
        local nominal = private.GetNameplateSetting(PREFIX .. "iconSize", venue)
        if not Current() then return false end
        local size = private.PlateRoleIconSize(nominal)
        local colour = private.GetNameplateSetting(PREFIX .. "healerColour", venue)
        if not Current() then return false end
        icon:SetSize(size * 2, size * 2)
        if not Current() then return false end
        local completed, affinity = private.LayoutPlateHeader(root)
        assert(type(completed) == "boolean" and type(affinity) == "function",
            "BlitzFramesTwo Beta: header completion and attachment affinity are required")
        headerAffinity = affinity
        -- A newer geometry invocation cancels old geometry, not this still-owned
        -- role payload. All shared mount/layout/text/settings/role identities
        -- must remain current through every following native return.
        if not Current() then return false end
        icon:SetAlpha(1)
        if not Current() then return false end
        local sheet = SHEETS[colour][mode]
        if root._plateRoleSheet ~= sheet then
            root._plateRoleSheet = nil
            icon:SetTexture(sheet, "CLAMP", "CLAMP", "TRILINEAR")
            if not Current() then return false end
            root._plateRoleSheet = sheet
        end
        icon:SetSpriteSheetCell(1, 1, 16)
        if not Current() then return false end
        icon:SetSpriteSheetCell(role, 1, 16)
        if not Current() then return false end
        icon:Show()
        return Current()
    end
    local result = Run()
    -- An unpublished texture belongs only to this attempt, even after supersession.
    if unpublished then
        unpublished.Hide(unpublished)

    end

    return result
end

Plates:OnAttach(function(record, root)
    local owner = { record = record, lease = root.mountLease }
    attached[root] = owner
    Paint(root, owner)
end)
Plates:OnDetach(function(record, root)
    local owner = attached[root]
    if not owner or owner.record ~= record then return end
    attached[root] = nil
    root._plateRolePaint = {}
    local icon = root._plateRole
    if icon then icon:Hide() end
end)
Map:OnRole(function(changed)
    for index = 1, #changed do
        local record = changed[index]
        Plates:EachOverlay(record, function(root)
            local owner = attached[root]
            if owner and owner.record == record then Paint(root, owner) end
        end)
    end
end)

local refreshOperation
local function Refresh()
    local operation = {}; refreshOperation = operation
    local generation, session = private.settingsSnapshotGeneration, private.environmentSession
    local venue = session and session.venue
    local function Current()
        return refreshOperation == operation and private.settingsSnapshotGeneration == generation
            and private.environmentSession == session and (not session or session.venue == venue)
    end
    -- Demand changes already refresh the shared scoreboard. Only repaint here
    -- so enabling nameplate roles does not collect the same data twice.
    for root, owner in pairs(attached) do
        Paint(root, owner)
        if not Current() then return end
    end
end
local previousSettings = private.OnSettingsChanged
private.OnSettingsChanged = function(generation, sections)
    if previousSettings then previousSettings(generation, sections) end
    if not sections or sections["nameplates.common"] or sections["nameplates.epicBattleground"] then Refresh() end
end
local previousSession = private.OnEnvironmentSessionCommitted
private.OnEnvironmentSessionCommitted = function(value)
    if previousSession then previousSession(value) end
    Refresh()
end