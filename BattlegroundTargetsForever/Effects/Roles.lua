local addonName,core=...
local Map,Bars=BlitzBetaCore.Map,BlitzBetaCore.Bars
assert(type(issecretvalue)=='function','BlitzFramesTwo Beta: native secret predicate is required')
local SHEET='Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\RoleIconsPaper6500.blp'
local textures=setmetatable({},{__mode='k'})
local assignments,operations={},setmetatable({},{__mode='k'})
local function Hide(texture,Current)
    if not texture or not Current()then return false end
    texture.SetTexture(texture, nil)

    if Current()then texture.Hide(texture)end

    return Current()
end
local function Paint(record,entry,surface)
    local operation={};operations[entry]=operation
    local lease=Bars:CaptureAssignment(entry)
    if operations[entry]~=operation or not lease or lease.record~=record or lease.surface~=surface then return end
    local owner={record=record,entry=entry,surface=surface,lease=lease,operation=operation}
    assignments[entry]=owner
    local generation,session=core.settingsSnapshotGeneration,core.environmentSession
    local domain,epoch=session and session.domainID,session and session.sessionEpoch
    local function Pure()
        local current=core.environmentSession
        return assignments[entry]==owner and operations[entry]==operation
            and core.settingsSnapshotGeneration==generation
            and(current==nil and domain==nil and epoch==nil
                or current~=nil and current.domainID==domain and current.sessionEpoch==epoch)
    end
    local function Current()
        if not Pure()then return false end
        local current=Bars:IsAssignmentCurrent(lease)
        return current and Pure()
    end
    local texture,unpublished=textures[entry],nil
    local function Run()
        if not Current()then return false end
        local venue=surface.view.venue
        if venue~='battleground'and venue~='epicBattleground'then return Hide(texture,Current)end
        local mode=Bars.RoleIconMode(surface.view,record.side)
        if not Current()then return false end
        assert(mode=='small'or mode=='large'or mode=='none','BlitzFramesTwo Beta: invalid bar role mode')
        owner.mode=mode
        if mode=='none'then return Hide(texture,Current)end
        local role=record.roleAssigned
        if not issecretvalue(role)then
            if role==nil then return Hide(texture,Current)end
            assert(type(role)=='number','BlitzFramesTwo Beta: invalid native scoreboard role')
            -- BTF: 0 (no role) or any other value has no sprite cell.
            if role~=2 and role~=4 and role~=8 then return Hide(texture,Current)end
        end
        if not texture then
            texture=entry.statusHost:CreateTexture(nil,'OVERLAY',nil,7);unpublished=texture
            if not Current()then return false end
            texture:SetSnapToPixelGrid(false)
            if not Current()then return false end
            texture:SetTexelSnappingBias(0)
            if not Current()then return false end
            textures[entry],unpublished=texture,nil
        end
        assert(type(texture.SetSpriteSheetCell)=='function','BlitzFramesTwo Beta: native role sprite sink is required')
        local height=entry.appliedHeight
        assert(not issecretvalue(height)and type(height)=='number'and height>0 and height<math.huge,
            'BlitzFramesTwo Beta: committed bar role height is required')
        local medallion,inset=height*(mode=='large'and .60 or .40),height/10
        texture:SetSize(medallion*2,medallion*2)
        if not Current()then return false end
        texture:ClearAllPoints()
        if not Current()then return false end
        texture:SetPoint('CENTER',entry.healthHost,'LEFT',inset+medallion/2,0) -- BTF: left, centred vertically
        if not Current()then return false end
        texture:SetTexture(SHEET,'CLAMP','CLAMP','TRILINEAR')
        if not Current()then return false end
        texture:SetSpriteSheetCell(1,1,16)
        if not Current()then return false end
        texture:SetSpriteSheetCell(role,1,16)
        if not Current()then return false end
        texture:Show()
        if not Current()then return false end
        owner.height=height
        return true
    end
    local result = Run()
    if unpublished then
        unpublished.Hide(unpublished)

    end

    return result
end
local function Retire(entry,owner)
    if assignments[entry]~=owner then return end
    local operation={};operations[entry]=operation;assignments[entry]=nil
    local texture=textures[entry]
    Hide(texture,function()return operations[entry]==operation and textures[entry]==texture end)
end
local function RetireAll()
    local retired={}
    -- Withdraw every old owner before any fallible native cleanup.
    for entry,owner in pairs(assignments)do
        local operation={};operations[entry]=operation;assignments[entry]=nil
        retired[#retired+1]={entry=entry,operation=operation,texture=textures[entry]}
    end

    for _,held in ipairs(retired)do
        Hide(held.texture, function()
            return operations[held.entry]==held.operation and textures[held.entry]==held.texture
        end)

    end

end
Bars:OnPaint(Paint)
Bars:OnResize(function(record,entry,surface)
    local owner=assignments[entry]
    if owner and owner.record==record and owner.surface==surface and owner.height~=entry.appliedHeight then Paint(record,entry,surface)end
end)
Bars:OnRelease(function(record,entry)
    local owner=assignments[entry]
    if not owner or owner.record~=record then return end
    local current=Bars:IsAssignmentCurrent(owner.lease)
    if assignments[entry]~=owner or current then return end
    Retire(entry,owner)
end)
Map:OnRole(function(changed)
    for i=1,#changed do
        local record=changed[i]
        Bars:EachEntry(record,function(entry,surface)Paint(record,entry,surface)end)
    end
end)
Map:OnReset(RetireAll)
Map:OnRemove(function(record)

    for entry,owner in pairs(assignments)do
        if owner.record==record then Retire(entry, owner); end
    end

end)
local previousSettings=core.OnSettingsChanged
core.OnSettingsChanged=function(generation,sections)
    local session=core.environmentSession
    if previousSettings then previousSettings(generation, sections)end

    for entry,owner in pairs(assignments)do
        if core.settingsSnapshotGeneration~=generation or core.environmentSession~=session then break end
        if not sections or sections['targets.'..owner.surface.view.venue]then
            Paint(owner.record, entry, owner.surface)

        end
    end

end
local previousSession=core.OnEnvironmentSessionCommitted
local currentSession=core.environmentSession
local currentDomain,currentEpoch=currentSession and currentSession.domainID,currentSession and currentSession.sessionEpoch
core.OnEnvironmentSessionCommitted=function(session)
    if core.environmentSession~=session then return end
    local changed=currentDomain~=session.domainID or currentEpoch~=session.sessionEpoch
    currentDomain,currentEpoch=session.domainID,session.sessionEpoch
    if changed then RetireAll()end

    if core.environmentSession==session and previousSession then previousSession(session)end

end