local _, private = ...

local type, pairs = type, pairs
local IsNativeAnchor = assert(private.IsNativeAnchor,
    "BlitzFramesTwo Beta: canonical native anchor domain is required before settings")

local Settings = {}
private.facade.Settings = Settings
local transactionState = setmetatable({}, { __mode = "k" })
local inputGuards = setmetatable({}, { __mode = "k" })
local transactionMethods = {}
local transactionMeta = {
    __index = transactionMethods, __metatable = false,
}
local pendingValues = {}
local pendingRevision = 0
local pendingOwner
local pendingProfileRequest
local pendingProfileRevision = 0
-- Only the two media leaves can have a temporary opening-owned value. Their
-- durable projection lives here until the ordinary queue actually publishes it.
local mediaPaths = { "core.shared.media.font", "core.shared.media.texture", "core.shared.media.raidTexture",
    "core.shared.media.raidBackground", "core.shared.media.targetsBackground", "core.shared.media.raidFont" }
local mediaJournals = {}
local mediaOwners = setmetatable({}, { __mode = "k" })
local mediaEpoch = 0
local colourEpoch=0
local colourEdits=setmetatable({}, {__mode="k"})
local colourGroups,colourByPath,colourMethods={},{},{}
local RetireColour,ProjectColourProfile,RetirePublishedColours,AdoptPermanentColourIntent
local settingsSaving = false
local mediaDatabaseObserver
local settingSpec
local initialStore
local initialStoreExisting
local profileTrie
local previousProfileTrie, previousVersions, previousLayoutTrie, previousLayoutVersions, previousFeedbackTrie, previousFeedbackVersions
local previousUnifiedTrie,previousUnifiedVersions,previousZoomVersions
local previousStealthTrie,previousStealthVersions
local expectedVersions = { core = 1 }
local Names=assert(private.NativeNames,"BlitzFramesTwoForeverBeta: settings require the full-name owner")
local pathParts = {}
-- Existing settings callbacks forward the same section-set object. Keep
-- optional leaf metadata beside it without changing the callback contract.
local changedPathsBySections = setmetatable({}, { __mode = "k" })
function private.GetChangedSettingPaths(sections)
    return sections and changedPathsBySections[sections] or nil
end

-- A60: retain public paths and transaction ownership, but these interaction
-- choices follow account bindings, not profile copies/imports/resets.
local accountBindingPaths = {
    ["targets.common.rightClickPing"] = "rightClickPing",
    ["targets.common.clearTargetOnLeftClick"] = "clearTargetOnLeftClick",
    ["targets.common.cycleMouseoverOnly"] = "cycleMouseoverOnly",
}

local coreSettingsProbe = {
    sectionID = "core.shared",
    generation = 0,
    activeViewGeneration = 0,
    resolveGeneration = 0,
}
private.facade.ProbeSeam.settings["core.shared"] = coreSettingsProbe

local function StoreError(message)
    error("BlitzBetaCore settings: " .. message, 3)
end

local function NewBaseStore()
    return {
        formatID = "BlitzFramesTwoForeverBeta",
        formatVersion = 1,
        schemaVersions = { core = 1 },
        account = {
            chrome = {
                minimapShown = true,
                minimapAngle = -117,
                lastMainTab = "targets",
                lastSubTabByHost = {},
            },
            bindings = {},
            news = { tabNewSeen = {} },
            caches = {},
        },
        profiles = {
            Default = {
                core = {
                    shared = {
                        artFamily = "paper",
                        artShape = "square",
                        objectiveArtFamily = "paper",
                        objectiveArtShape = "circle",
                        media = { font = "default", texture = "default", raidTexture = "default",
                            raidBackground = "default", targetsBackground = "default", raidFont = "default" },
                        raidShadow = true,
                        targetsShadow = true,
                        optionsScale = 0.90,
                        uiSoundEnabled = true,
                        uiSoundVolume = 1,
                    },
                },
            },
        },
        activeProfile = "Default",
        activeProfileByCharacter = {},
    }
end

local function CopyPlain(value, copies, active, path)
    if issecretvalue(value) then
        StoreError(path .. " contains a secret value")
    end
    if type(value) ~= "table" then
        if type(value)=="function" or type(value)=="userdata" or type(value)=="thread"
            or type(value)=="number" and (value~=value or value==math.huge or value==-math.huge) then
            StoreError(path.." contains a non-plain scalar")
        end
        return value
    end
    if getmetatable(value) ~= nil then StoreError(path .. " has a metatable") end
    copies = copies or {}
    active = active or {}
    if active[value] then StoreError(path .. " is cyclic") end
    if copies[value] then return copies[value] end
    local result = {}
    copies[value] = result
    active[value] = true
    for key, item in pairs(value) do
        result[CopyPlain(key, copies, active, path .. ".key")] =
            CopyPlain(item, copies, active, path .. ".value")
    end
    active[value] = nil
    return result
end

local function PathParts(path)
    local cached = pathParts[path]
    if cached then return cached end
    local pieces = {}
    for piece in path:gmatch("[^.]+") do pieces[#pieces + 1] = piece end
    pathParts[path] = pieces
    return pieces
end

local function ResolvePath(root, path, create)
    local pieces = PathParts(path)
    local cursor = root
    for index = 1, #pieces do
        local key = pieces[index]
        if index == #pieces then return cursor, key end
        local nextValue = cursor[key]
        if nextValue == nil and create then
            nextValue = {}
            cursor[key] = nextValue
        elseif type(nextValue) ~= "table" or getmetatable(nextValue) ~= nil then
            StoreError(path .. " crosses a non-table value")
        end
        cursor = nextValue
    end
    StoreError("empty setting path")
end

local function GetPath(profile, path)
    local parent, key = ResolvePath(profile, path, false)
    return parent[key]
end

local function InitialCharacterKey()
    return Names:PublicUnit("player")
end

-- Public early-construction reads are supplied by the canonical cold owner below.
local InitialStore,InitialProfile
function private.ReadInitialSettings(paths,...)
    if select("#",...)~=0 or type(paths)~="table" or getmetatable(paths)~=nil then
        StoreError("initial settings requires an explicit path array")
    end
    local count=#paths
    for key in pairs(paths) do
        if type(key)~="number" or key%1~=0 or key<1 or key>count then
            StoreError("initial settings requires an explicit path array")
        end
    end
    for index=1,count do
        if type(paths[index])~="string" or not settingSpec[paths[index]] then
            StoreError("unknown initial setting path")
        end
    end
    local store=InitialStore()
    local name,_,reason=InitialProfile(store)
    if not name then return nil,reason end
    local result={}
    for index=1,count do
        local path=paths[index]
        local binding=accountBindingPaths[path]
        local value
        if binding then value=store.account.bindings.targets[binding]
        else value=GetPath(store.profiles[name],path) end
        result[path]=CopyPlain(value,nil,nil,path)
    end
    return result
end

function private.GetStoredSetting(path)
    local key = accountBindingPaths[path]
    if key then return private.db.account.bindings.targets[key] end
    return GetPath(private.db.profiles[private.activeProfile], path)
end

-- Core UI only: inspect the effective pending plain value without exposing a
-- mutable store record through the public settings facade.
function private.GetDesiredSetting(path)
    if settingsSaving then return private.GetStoredSetting(path) end
    local value = pendingValues[path]
    if value ~= nil then return value end
    return private.GetStoredSetting(path)
end

function private.CopyDesiredSetting(path)
    return CopyPlain(private.GetDesiredSetting(path), nil, nil, path)
end

local function EqualPlain(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for key, value in pairs(a) do
        if not EqualPlain(value, b[key]) then return false end
    end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end

function private.RegisterMediaPreviewDatabaseObserver(callback)
    if type(callback) ~= "function" or mediaDatabaseObserver ~= nil then
        StoreError("invalid media database observer")
    end
    mediaDatabaseObserver = callback
end

local function RetireMediaJournal(journal)
    journal.active, journal.retired = false, true
    if mediaJournals[journal.path] == journal then mediaJournals[journal.path] = nil end
    mediaEpoch = mediaEpoch + 1
end

local function CurrentMediaJournal(path)
    local journal = mediaJournals[path]
    if journal and journal.db == private.db and journal.profile == private.activeProfile then
        return journal
    end
end

local function ProjectMediaProfile(profile, name)
    for index = 1, #mediaPaths do
        local path = mediaPaths[index]
        local journal = mediaJournals[path]
        if journal and journal.db == private.db and journal.profile == name then
            local parent, key = ResolvePath(profile, path, false)
            parent[key] = journal.durable
        end
    end
    ProjectColourProfile(profile,name)
end

local function ProjectMediaDatabase(db)
    for name, profile in pairs(db.profiles) do ProjectMediaProfile(profile, name) end
end

local function RetirePublishedMedia()
    for index = 1, #mediaPaths do
        local journal = CurrentMediaJournal(mediaPaths[index])
        if journal and not journal.active
           and EqualPlain(private.GetStoredSetting(journal.path), journal.durable) then
            RetireMediaJournal(journal)
        end
    end
end

local function AdoptPermanentMediaIntent(path, value)
    local journal = CurrentMediaJournal(path)
    if not journal then return end
    -- An explicit ordinary write is newer intent even when it writes the same
    -- scalar. Keep its projection while an older temporary value is published.
    journal.active, journal.durable, journal.value = false, value, value
    mediaEpoch = mediaEpoch + 1
end

local function ShallowCopy(value)
    local copy = {}
    for key, item in pairs(value) do copy[key] = item end
    return copy
end

local function PatchPath(profile, path, value, copies)
    local original, copy = profile, copies[profile]
    local pieces = PathParts(path)
    for index = 1, #pieces - 1 do
        local key = pieces[index]
        original = original[key]
        local child = copies[original]
        if not child then child = ShallowCopy(original) copies[original] = child end
        copy[key], copy = child, child
    end
    copy[pieces[#pieces]] = value
end

function Settings:Get(path)
    if self ~= Settings or not settingSpec[path] then
        StoreError("invalid settings read")
    end
    return CopyPlain(private.GetStoredSetting(path), nil, nil, path)
end

function Settings:GetActiveProfile()
    if self ~= Settings then StoreError("invalid Settings receiver") end
    return private.activeProfile
end

function Settings:ListProfiles()
    if self ~= Settings then StoreError("invalid Settings receiver") end
    local names = {}
    for name in pairs(private.db.profiles) do names[#names + 1] = name end
    table.sort(names)
    return names
end

local function QueueProfile(kind, name, source, perCharacter, profile, activate)
    if settingsSaving or pendingProfileRequest or pendingOwner then
        return false, "Settings are still applying. Please try again."
    end
    if type(name) ~= "string" or name == "" or #name > 48 or name:find("[%c]") then
        return false, "Use a profile name of 1 to 48 characters."
    end
    local profiles = private.db.profiles
    if kind == "create" or kind == "import" or kind == "rename" then
        if profiles[name] then return false, "A profile with that name already exists." end
    elseif not profiles[name] then return false, "That profile no longer exists." end
    if (kind == "create" or kind == "rename") and not profiles[source] then
        return false, "The source profile no longer exists."
    end
    if kind == "delete" and name == "Default"
       or kind == "rename" and source == "Default" then
        return false, "Default is the permanent recovery profile; create a copy first."
    end
    pendingProfileRevision = pendingProfileRevision + 1
    pendingProfileRequest = {
        kind = kind, name = name, source = source,
        perCharacter = perCharacter == true,
        profile = profile,
        activate = activate == true,
        revision = pendingProfileRevision,
    }
    private.WakeDriver("core.settings.commit")
    return true
end

function Settings:CreateProfile(name, copyFrom, activate)
    if self ~= Settings then StoreError("invalid Settings receiver") end
    return QueueProfile("create", name, copyFrom or private.activeProfile, false, nil, activate)
end

function Settings:SelectProfile(name, perCharacter)
    if self ~= Settings then StoreError("invalid Settings receiver") end
    return QueueProfile("select", name, nil, perCharacter)
end

function Settings:DeleteProfile(name)
    if self ~= Settings then StoreError("invalid Settings receiver") end
    return QueueProfile("delete", name, nil, false)
end

function Settings:RenameProfile(oldName, newName)
    if self ~= Settings then StoreError("invalid Settings receiver") end
    return QueueProfile("rename", newName, oldName, false)
end

function Settings:ResetProfile(name)
    if self ~= Settings then StoreError("invalid Settings receiver") end
    return QueueProfile("reset", name, nil, false)
end

settingSpec = {
    ["core.shared.artFamily"] = {
        owner = "core", kind = "choice",
        choices = { legacy = true, paper = true,
            characterBar = true, iconBar = true, fullArt = true },
        sectionID = "core.shared",
    },
    ["core.shared.objectiveArtFamily"] = {
        owner = "core", kind = "choice",
        choices = { polygon = true, legacy = true, paper = true },
        sectionID = "core.shared",
    },
    -- Each family's skin: square, or circle (the round mask and halo).
    ["core.shared.artShape"] = {
        owner = "core", kind = "choice",
        choices = { square = true, circle = true },
        sectionID = "core.shared",
    },
    ["core.shared.objectiveArtShape"] = {
        owner = "core", kind = "choice",
        choices = { square = true, circle = true },
        sectionID = "core.shared",
    },
    ["core.shared.media.font"] = {
        owner = "core", kind = "string", maxLength = 128,
        sectionID = "core.shared",
    },
    ["core.shared.media.texture"] = {
        owner = "core", kind = "string", maxLength = 128,
        sectionID = "core.shared",
    },
    -- Battleground Targets Forever: raid-frame bar texture, independent of Targets.
    ["core.shared.media.raidTexture"] = {
        owner = "core", kind = "string", maxLength = 128,
        sectionID = "core.shared",
    },
    ["core.shared.media.raidFont"] = {
        owner = "core", kind = "string", maxLength = 128,
        sectionID = "core.shared",
    },
    ["core.shared.media.raidBackground"] = {
        owner = "core", kind = "string", maxLength = 128,
        sectionID = "core.shared",
    },
    ["core.shared.media.targetsBackground"] = {
        owner = "core", kind = "string", maxLength = 128,
        sectionID = "core.shared",
    },
    ["core.shared.raidShadow"] = {
        owner = "core", kind = "boolean", sectionID = "core.shared",
    },
    ["core.shared.targetsShadow"] = {
        owner = "core", kind = "boolean", sectionID = "core.shared",
    },
    ["core.shared.optionsScale"] = {
        owner = "core", kind = "number", min = 0.5, max = 1.0,
        sectionID = "core.shared",
    },
    ["core.shared.uiSoundEnabled"] = {
        owner = "core", kind = "boolean", sectionID = "core.shared",
    },
    ["core.shared.uiSoundVolume"] = {
        owner = "core", kind = "number", min = 0, max = 1,
        sectionID = "core.shared",
    },
}

function private.GetSettingSection(path)
    local spec = settingSpec[path]
    if not spec then StoreError("unknown UI setting dependency: " .. tostring(path)) end
    return spec.sectionID
end

function private.RegisterCandidateSettingLeaves(candidate)
    if profileTrie then StoreError("settings registration after canonical initialization") end
    expectedVersions[candidate.descriptor.settings.ownerID]=candidate.descriptor.settings.schemaVersion
    local ownerID = candidate.descriptor.settings.ownerID
    for sectionID, leaves in pairs(candidate.descriptor.settings.sections) do
        for index = 1, #leaves do
            local leaf = leaves[index]
            if settingSpec[leaf.path] then
                StoreError("duplicate transaction setting " .. leaf.path)
            end
            settingSpec[leaf.path] = {
                owner = ownerID,
                leaf = leaf,
                sectionID = sectionID,
                demand = leaf.affectsDemand,
                colourComponent=leaf.type=="number"and leaf.range~=nil
                    and leaf.range.min==0 and leaf.range.max==1
                    and(leaf.path:sub(-3)=="Red"or leaf.path:sub(-5)=="Green"or leaf.path:sub(-4)=="Blue"),
            }
        end
    end
end

local function IsFinite(value)
    return type(value) == "number" and value == value
        and value ~= math.huge and value ~= -math.huge
end

local function PlainExactKeys(value, keys)
    if type(value) ~= "table" or getmetatable(value) ~= nil then return false end
    for key in pairs(value) do
        if not keys[key] then return false end
    end
    for key in pairs(keys) do
        if value[key] == nil then return false end
    end
    return true
end

local geometryKeys = { width = true, height = true, spacing = true }
local placementKeys = {
    point = true, relativePoint = true, x = true, y = true,
}

local function ValidLeafValue(leaf, value)
    if leaf.validate == "boolean" then return type(value) == "boolean" end
    if leaf.validate == "integerRange" then
        return type(value) == "number" and value % 1 == 0
            and value >= leaf.range.min and value <= leaf.range.max
    end
    if leaf.validate == "numberRange" then
        return IsFinite(value) and value >= leaf.range.min
            and value <= leaf.range.max
    end
    if leaf.validate == "integerChoice" then
        if type(value) ~= "number" or value % 1 ~= 0 then return false end
        for index = 1, #leaf.choices do
            if leaf.choices[index] == value then return true end
        end
        return false
    end
    if leaf.validate == "stringChoice" then
        if type(value) ~= "string" then return false end
        for index = 1, #leaf.choices do
            if leaf.choices[index] == value then return true end
        end
        return false
    end
    if leaf.validate == "stringLength" then
        return type(value) == "string" and #value >= leaf.range.min
            and #value <= leaf.range.max
    end
    if leaf.validate == "targetsBarGeometry" then
        if not PlainExactKeys(value, geometryKeys) then return false end
        for key in pairs(geometryKeys) do
            local range = leaf.range[key]
            if not IsFinite(value[key]) or value[key] < range.min
               or value[key] > range.max then
                return false
            end
        end
        return true
    end
    if leaf.validate == "framePlacement" then
        return PlainExactKeys(value, placementKeys)
            and IsNativeAnchor(value.point)
            and IsNativeAnchor(value.relativePoint)
            and IsFinite(value.x) and value.x >= leaf.range.x.min
            and value.x <= leaf.range.x.max
            and IsFinite(value.y) and value.y >= leaf.range.y.min
            and value.y <= leaf.range.y.max
    end
    return false
end

local function ValidSettingValue(spec, value)
    if spec.leaf then return ValidLeafValue(spec.leaf, value) end
    if spec.kind == "boolean" then return type(value) == "boolean" end
    if spec.kind == "string" then
        return type(value) == "string" and value ~= ""
            and #value <= spec.maxLength and not value:find("[%c]")
    end
    if spec.kind == "side" then
        return value == "left" or value == "right"
            or value == "topright" or value == "none"
    end
    if spec.kind == "choice" then
        return type(value) == "string" and spec.choices[value] == true
    end
    if spec.kind == "integer" then
        return type(value) == "number" and value % 1 == 0
            and (spec.min == nil or value >= spec.min)
            and (spec.max == nil or value <= spec.max)
    end
    return IsFinite(value)
        and (spec.min == nil or value >= spec.min)
        and (spec.max == nil or value <= spec.max)
end

-- Whether a setting takes a value: an import checks each value before it
-- sets it, since a transaction's Set stops on one it does not take.
function private.ValidSetting(path, value)
    local spec = settingSpec[path]
    if not spec then StoreError("unknown setting " .. tostring(path)) end
    return ValidSettingValue(spec, value)
end

local function EncodeProfileValue(value)
    local kind = type(value)
    if kind == "boolean" then return value and "b1" or "b0" end
    if kind == "number" then
        local text = tostring(value)
        return "n" .. #text .. ":" .. text
    end
    if kind == "string" then return "s" .. #value .. ":" .. value end
    if kind ~= "table" or getmetatable(value) ~= nil then
        StoreError("profile export contains an unsupported value")
    end
    local keys = {}
    for key in pairs(value) do
        if type(key) ~= "string" then
            StoreError("profile export contains a non-string key")
        end
        keys[#keys + 1] = key
    end
    table.sort(keys)
    local output = { "t", tostring(#keys), ":" }
    for index = 1, #keys do
        local key = keys[index]
        output[#output + 1] = EncodeProfileValue(key)
        output[#output + 1] = EncodeProfileValue(value[key])
    end
    return table.concat(output)
end

local function DecodeLength(text, position)
    local colon = text:find(":", position, true)
    if not colon then return nil, nil, "Malformed profile import." end
    local digits = text:sub(position, colon - 1)
    if #digits > 6 or not digits:match("^%d+$") then
        return nil, nil, "Malformed profile import length."
    end
    local count = tonumber(digits)
    return count, colon + 1
end

-- Complete profiles include independent normal and Epic settings. Keep the
-- parser bounded while admitting the full registered settings tree.
local PROFILE_IMPORT_NODE_LIMIT = 4096
local function DecodeProfileValue(text, position, depth, budget)
    if depth > 20 or budget.count >= PROFILE_IMPORT_NODE_LIMIT then
        return nil, nil, "Profile import exceeds safety limits."
    end
    budget.count = budget.count + 1
    local kind = text:sub(position, position)
    position = position + 1
    if kind == "b" then
        local value = text:sub(position, position)
        if value ~= "0" and value ~= "1" then
            return nil, nil, "Malformed profile boolean."
        end
        return value == "1", position + 1
    end
    if kind == "n" or kind == "s" then
        local length, reason
        length, position, reason = DecodeLength(text, position)
        if reason then return nil, nil, reason end
        local finish = position + length - 1
        if finish > #text then return nil, nil, "Truncated profile import." end
        local value = text:sub(position, finish)
        if kind == "n" then
            value = tonumber(value)
            if not IsFinite(value) then return nil, nil, "Invalid profile number." end
        end
        return value, finish + 1
    end
    if kind ~= "t" then return nil, nil, "Unknown profile value type." end
    local count, reason
    count, position, reason = DecodeLength(text, position)
    if reason then return nil, nil, reason end
    if count > 1000 then return nil, nil, "Profile table is too large." end
    local value = {}
    for _ = 1, count do
        local key
        key, position, reason = DecodeProfileValue(
            text, position, depth + 1, budget)
        if reason then return nil, nil, reason end
        if type(key) ~= "string" or value[key] ~= nil then
            return nil, nil, "Invalid profile table key."
        end
        value[key], position, reason = DecodeProfileValue(
            text, position, depth + 1, budget)
        if reason then return nil, nil, reason end
    end
    return value, position
end

-- One cold schema and one validated initial snapshot. No caller supplies defaults.
local function AccountPath(path)
    return accountBindingPaths[path] ~= nil
end

local function CheckPlainTable(value,path)
    if issecretvalue(value) or type(value)~="table" or getmetatable(value)~=nil then
        StoreError(path.." must be a plain table")
    end
end
local function CheckKeys(value,allowed,path)
    CheckPlainTable(value,path)
    for key in pairs(value) do
        if issecretvalue(key) or type(key)~="string" or not allowed[key] then
            StoreError("unknown field in "..path)
        end
    end
end
local function PlainID(value)
    return not issecretvalue(value) and type(value)=="string" and value~=""
        and #value<=128 and not value:find("[%c]")
end
local function Finite(value)
    return not issecretvalue(value) and IsFinite(value)
end
local function ProfileName(value)
    return PlainID(value) and #value<=48
end
local function BindingKey(value)
    return value==nil or value==false or PlainID(value) and #value<=64
end
-- Battleground Targets Forever: the shipped profile (Settings/ShippedProfile.lua).
local function Shipped(path)
    local node=private.ShippedProfile
    for part in path:gmatch("[^.]+") do
        if type(node)~="table" then return nil end
        node=node[part]
    end
    return node
end
local function FreshProfile()
    local profile=CopyPlain(NewBaseStore().profiles.Default,nil,nil,"profile defaults")
    for path,spec in pairs(settingSpec) do
        if spec.leaf and not AccountPath(path) then
            local parent,key=ResolvePath(profile,path,true)
            parent[key]=CopyPlain(spec.leaf.default,nil,nil,path)
        end
    end
    -- Core leaves have no descriptor default: take the shipped values too.
    for path in pairs(settingSpec) do
        if not AccountPath(path) then
            local value=Shipped(path)
            if value~=nil then
                local parent,key=ResolvePath(profile,path,true)
                parent[key]=CopyPlain(value,nil,nil,path)
            end
        end
    end
    return profile
end
local function AddProfileLeaf(trie,path,spec)
    local node=trie
    for part in path:gmatch("[^.]+") do
        if node.spec then StoreError("overlapping profile leaf "..path) end
        local child=node[part]
        if not child then child={} node[part]=child end
        node=child
    end
    if next(node) then StoreError("overlapping profile leaf "..path) end
    node.spec=spec
end
-- Exact Targets3-to-4 history removes old zoom choices before the new schema restores defaults.
local function RemovePingZoom(profile)
    -- Called only on a private copy after complete historical validation.
    for _,venue in ipairs({"battleground","epicBattleground"})do
        for _,role in ipairs({"enemy","friendly"})do
            profile.targets[venue][role].pingZoom=nil
        end
    end
end
local function DefaultPingZoom(profile)
    -- Only fully validated historical data reaches this one-time upgrade.
    for _,venue in ipairs({"battleground","epicBattleground"})do
        for _,role in ipairs({"enemy","friendly"})do
            local path="targets."..venue.."."..role..".pingZoom"
            profile.targets[venue][role].pingZoom=settingSpec[path].leaf.default
        end
    end
end
-- Only fully validated known historical schemas reach this removal.
local function RemoveStealthOptions(profile)
    for _,venue in ipairs({"battleground","epicBattleground"})do
        profile.targets[venue].enemy.stealthReveal=nil
    end
    profile.targets.epicBattleground.enemy.stealthAnimation=nil
end
local function FreezeSchema()
    if profileTrie then return end
    -- Battleground Targets Forever: every descriptor default becomes the
    -- shipped profile's value, so fresh installs and resets look the same.
    for path,spec in pairs(settingSpec) do
        if spec.leaf and not AccountPath(path) then
            local value=Shipped(path)
            if value~=nil and type(value)==type(spec.leaf.default) then
                spec.leaf.default=CopyPlain(value,nil,nil,path)
            end
        end
    end
    profileTrie,previousProfileTrie,previousLayoutTrie,previousFeedbackTrie,previousUnifiedTrie={},{},{},{},{}
    previousStealthTrie={}
    for path,spec in pairs(settingSpec) do
        if not AccountPath(path) then
            AddProfileLeaf(profileTrie,path,spec)
            AddProfileLeaf(previousStealthTrie,path,spec)
            if not path:match("^targets%.%a+%.%a+%.pingZoom$")then
                AddProfileLeaf(previousUnifiedTrie,path,spec)
            end
            AddProfileLeaf(previousFeedbackTrie,path,spec)
            local layout=path=="targets.battleground.enemy.layout" or path=="targets.battleground.friendly.layout"
            if not layout then
                AddProfileLeaf(previousLayoutTrie,path,spec)
                if path~="raidframes.common.performanceMode" then AddProfileLeaf(previousProfileTrie,path,spec) end
            end
        end
    end
    -- Exact historical boolean leaves are validation-only: no live defaults,
    -- UI controls, demand or runtime consumers remain for these options.
    for _,trie in ipairs({previousProfileTrie,previousLayoutTrie,previousFeedbackTrie,
        previousUnifiedTrie,previousStealthTrie})do
        for _,path in ipairs({"targets.battleground.enemy.stealthReveal",
            "targets.epicBattleground.enemy.stealthReveal",
            "targets.epicBattleground.enemy.stealthAnimation"})do
            AddProfileLeaf(trie,path,{kind="boolean"})
        end
    end
    assert(expectedVersions.targets==7,"BlitzFramesTwoForever: current Targets schema is required")
    previousStealthVersions=CopyPlain(expectedVersions,nil,nil,"previous stealth schema")
    previousStealthVersions.targets=6
    assert(expectedVersions.raidframes==3 and settingSpec["raidframes.common.performanceMode"],
        "BlitzFramesTwoForever: performance-mode schema is required")
    previousVersions=CopyPlain(expectedVersions,nil,nil,"previous schema")
    previousVersions.raidframes=2
    previousVersions.targets=2
    previousLayoutVersions=CopyPlain(expectedVersions,nil,nil,"previous layout schema")
    previousLayoutVersions.targets=2
    previousFeedbackVersions=CopyPlain(expectedVersions,nil,nil,"previous feedback schema")
    previousFeedbackVersions.targets=3
    previousUnifiedVersions=CopyPlain(expectedVersions,nil,nil,"previous unified schema")
    previousUnifiedVersions.targets=4
    previousZoomVersions=CopyPlain(expectedVersions,nil,nil,"previous zoom schema")
    previousZoomVersions.targets=5
end
local function ProfileValid(value,node,path)
    if node.spec then
        if not ValidSettingValue(node.spec,value) then return false,"invalid setting "..path end
        return true
    end
    if issecretvalue(value) or type(value)~="table" or getmetatable(value)~=nil then
        return false,path.." must be a plain table"
    end
    for key in pairs(value) do
        if issecretvalue(key) or type(key)~="string" or not node[key] then
            return false,"unknown profile field in "..path
        end
    end
    for key,child in pairs(node) do
        if value[key]==nil then return false,"missing profile field "..path.."."..key end
        local valid,reason=ProfileValid(value[key],child,path.."."..key)
        if not valid then return false,reason end
    end
    return true
end
local function ValidateProfileTree(value,node,path)
    local valid,reason=ProfileValid(value,node,path)
    if not valid then StoreError(reason) end
end
-- Exact known additions, after complete validation of each prior tree.
-- Callers validate the complete old tree before modifying their private copy.
local function UpgradePerformanceMode(profile)
    profile.raidframes.common.performanceMode=true
end
local function UpgradeBarLayouts(profile)
    profile.targets.battleground.enemy.layout="single"
    profile.targets.battleground.friendly.layout="single"
end
-- Runtime-owned reload journals are optional until their native owners write
-- them. Validate their exact current shape; never fill, migrate or discard it.
local function ValidateFlagMap(value,booleanValues,complete,path)
    CheckPlainTable(value,path)
    for flag,item in pairs(value) do
        if (flag~=0 and flag~=1) or (booleanValues and type(item)~="boolean")
            or (not booleanValues and not Finite(item)) then StoreError("invalid flag journal map "..path) end
    end
    if complete and (value[0]==nil or value[1]==nil) then StoreError("incomplete flag journal map "..path) end
end
local function ValidateFlagClockJournal(value)
    CheckKeys(value,{version=true,instanceID=true,at=true,wall=true,duration=true,started=true,
        clockStart=true,resetAt=true,carried=true,ground=true,home=true,absentSince=true},"account.caches.flagClock")
    if value.version~=1 or not Finite(value.instanceID) or value.instanceID<=0 or value.instanceID%1~=0
        or not Finite(value.at) or not Finite(value.wall)
        or value.duration~=nil and not Finite(value.duration)
        or value.started~=nil and type(value.started)~="boolean"
        or value.clockStart~=nil and not Finite(value.clockStart)
        or value.resetAt~=nil and not Finite(value.resetAt) then StoreError("invalid flag clock journal") end
    ValidateFlagMap(value.carried,true,true,"flag carried")
    ValidateFlagMap(value.home,true,true,"flag home")
    ValidateFlagMap(value.ground,false,false,"flag ground")
    ValidateFlagMap(value.absentSince,false,false,"flag absentSince")
end
local function ValidateAccount(account)
    CheckKeys(account,{chrome=true,bindings=true,news=true,caches=true},"account")
    local chrome=account.chrome
    CheckKeys(chrome,{minimapShown=true,minimapAngle=true,lastMainTab=true,lastSubTabByHost=true,
        menuPosition=true,testPanelPosition=true},"account.chrome")
    if type(chrome.minimapShown)~="boolean" or not Finite(chrome.minimapAngle)
        or chrome.lastMainTab~=nil and not PlainID(chrome.lastMainTab) then StoreError("invalid account chrome") end
    CheckPlainTable(chrome.lastSubTabByHost,"account.chrome.lastSubTabByHost")
    for host,page in pairs(chrome.lastSubTabByHost) do
        if not PlainID(host) or not PlainID(page) then StoreError("invalid saved UI route") end
    end
    for _,key in ipairs({"menuPosition","testPanelPosition"}) do
        local position=chrome[key]
        if position~=nil then
            CheckKeys(position,{x=true,y=true},"account.chrome."..key)
            if not Finite(position.x) or not Finite(position.y) then StoreError("invalid menu position") end
        end
    end
    local bindings=account.bindings
    CheckKeys(bindings,{targets=true,peek=true,ping=true,macro1=true,macro2=true,macro3=true,macro4=true},"account.bindings")
    for _,id in ipairs({"peek","ping","macro1","macro2","macro3","macro4"}) do
        if not BindingKey(bindings[id]) then StoreError("invalid account key "..id) end
    end
    CheckKeys(bindings.targets,{rightClickPing=true,clearTargetOnLeftClick=true,cycleMouseoverOnly=true},"account.bindings.targets")
    for path,key in pairs(accountBindingPaths) do
        local spec=settingSpec[path]
        if not spec or not ValidSettingValue(spec,bindings.targets[key]) then StoreError("invalid account binding option "..key) end
    end
    CheckKeys(account.news,{tabNewSeen=true},"account.news")
    for _,key in ipairs({"tabNewSeen"}) do
        local map=account.news[key]
        CheckPlainTable(map,"account.news."..key)
        for id,value in pairs(map) do
            if not PlainID(id) or type(value)~="boolean" then
                StoreError("invalid account news")
            end
        end
    end
    CheckKeys(account.caches,{flagClock=true},"account.caches")
    if account.caches.flagClock~=nil then ValidateFlagClockJournal(account.caches.flagClock) end

end
local function ValidateStore(store,versions,trie)
    CheckKeys(store,{formatID=true,formatVersion=true,schemaVersions=true,account=true,
        profiles=true,activeProfile=true,activeProfileByCharacter=true},"BetaDB")
    if store.formatID~="BlitzFramesTwoForeverBeta" or store.formatVersion~=1 then StoreError("unsupported beta settings format") end
    CheckPlainTable(store.schemaVersions,"schemaVersions")
    for id,version in pairs(versions) do
        if store.schemaVersions[id]~=version then StoreError("unsupported beta schema "..id) end
    end
    for id in pairs(store.schemaVersions) do if not versions[id] then StoreError("unknown beta schema") end end
    CheckPlainTable(store.profiles,"profiles")
    if not store.profiles.Default then StoreError("missing Default profile") end
    for name,profile in pairs(store.profiles) do
        if not ProfileName(name) then StoreError("invalid profile name") end
        ValidateProfileTree(profile,trie,"profiles."..name)
    end
    if not ProfileName(store.activeProfile) or not store.profiles[store.activeProfile] then StoreError("invalid active profile") end
    CheckPlainTable(store.activeProfileByCharacter,"activeProfileByCharacter")
    for character,name in pairs(store.activeProfileByCharacter) do
        if not PlainID(character) or not Names:IsPublicName(character)
            or not ProfileName(name) or not store.profiles[name] then StoreError("invalid character profile assignment") end
    end
    ValidateAccount(store.account)
end
-- Battleground Targets Forever: profiles saved before the raid bar texture
-- existed receive its default once, before strict schema validation.
local function DeepCopy(value)
    if type(value)~="table" then return value end
    local copy={}
    for key,item in pairs(value) do copy[key]=DeepCopy(item) end
    return copy
end
-- Battleground Targets Forever: the Dueling sets start as a copy of the
-- profile's current battleground values (Targets and Raid Frames).
local function FillDueling(profile)
    local targets=profile.targets
    if not issecretvalue(targets) and type(targets)=="table" and targets.dueling==nil
        and type(targets.battleground)=="table" then
        targets.dueling=DeepCopy(targets.battleground)
    end
    local dueling=not issecretvalue(targets) and type(targets)=="table" and targets.dueling
    if type(dueling)=="table" then
        if dueling.bannerScale==nil then dueling.bannerScale=1 end
        if dueling.bannerOffsetX==nil then dueling.bannerOffsetX=0 end
        if dueling.bannerOffsetY==nil then dueling.bannerOffsetY=0 end
        for _,role in ipairs({"enemy","friendly"}) do
            local section=dueling[role]
            if type(section)=="table" then
                if section.classIconSize==nil then
                    local geometry=section.barGeometry
                    local height=type(geometry)=="table" and tonumber(geometry.height) or 26
                    section.classIconSize=math.max(8,math.min(120,math.floor(height+.5)))
                end
                if section.classIconOffsetX==nil then section.classIconOffsetX=0 end
                if section.classIconOffsetY==nil then section.classIconOffsetY=0 end
            end
        end
    end
    local raid=profile.raidframes
    if not issecretvalue(raid) and type(raid)=="table" and raid.duel==nil then
        local duel={}
        if type(raid.common)=="table" then
            duel.common={}
            for _,key in ipairs({"enabled","showRoleIcons","showSpecIcons","powerMode","spacing","rangeOpacity"}) do
                duel.common[key]=DeepCopy(raid.common[key])
            end
        end
        if type(raid.auras)=="table" then duel.auras=DeepCopy(raid.auras) end
        if type(raid.objectives)=="table" then duel.objectives=DeepCopy(raid.objectives) end
        raid.duel=duel
    end
end
local function FillRaidTexture(profile)
    if issecretvalue(profile) or type(profile)~="table" then return end
    local core=profile.core
    if issecretvalue(core) or type(core)~="table" then return end
    local shared=core.shared
    if issecretvalue(shared) or type(shared)~="table" then return end
    local media=shared.media
    if issecretvalue(media) or type(media)~="table" then return end
    for _,key in ipairs({"raidTexture","raidBackground","targetsBackground","raidFont"}) do
        if media[key]==nil then media[key]="default" end
    end
    for _,key in ipairs({"raidShadow","targetsShadow"}) do
        if shared[key]==nil then shared[key]=true end
    end
    local raid=profile.raidframes
    if not issecretvalue(raid) and type(raid)=="table" then
        for _,root in ipairs({raid, raid.epic}) do
            local auras=type(root)=="table" and root.auras
            local debuffs=type(auras)=="table" and auras.debuffs
            if type(debuffs)=="table" and debuffs.position==nil then debuffs.position="inside" end
        end
        -- Battleground Targets Forever: spec icons (added later) start on.
        for _,root in ipairs({raid, raid.epic, raid.duel}) do
            local common=type(root)=="table" and root.common
            if type(common)=="table" and common.showSpecIcons==nil then common.showSpecIcons=true end
        end
        -- Battleground Targets Forever: the duel frame has its own size and anchor.
        local common=raid.common
        if type(common)=="table" then
            local sizes,positions=common.sizes,common.positions
            if type(sizes)=="table" and sizes.duel==nil then
                local small=type(sizes.small)=="table" and sizes.small or {}
                sizes.duel={custom=true,width=small.width or 145,height=small.height or 85,layout="tall"}
            end
            if type(positions)=="table" and positions.duel==nil then
                positions.duel={tall={custom=true,x=-411,y=9},wide={custom=true,x=-411,y=9}}
            end
            -- Epic's one-column and four-to-a-band layouts start where its
            -- current layout stands.
            local epic=type(positions)=="table" and positions.epic
            if type(epic)=="table" then
                local from=type(epic.wide)=="table" and epic.wide or {}
                for _,mode in ipairs({"single","blocks"}) do
                    if epic[mode]==nil then
                        epic[mode]={custom=from.custom==true,x=from.x or -420,y=from.y or 100}
                    end
                end
            end
        end
    end
    local targets=profile.targets
    if not issecretvalue(targets) and type(targets)=="table" then
        for _,venue in ipairs({"battleground","epicBattleground"}) do
            for _,role in ipairs({"enemy","friendly"}) do
                local section=type(targets[venue])=="table" and targets[venue][role]
                if type(section)=="table" then
                    if section.objectiveOffsetX==nil then section.objectiveOffsetX=0 end
                    if section.objectiveOffsetY==nil then section.objectiveOffsetY=0 end
                    if section.raidStyle==nil then section.raidStyle=false end
                    if section.ccOnIcon==nil then section.ccOnIcon=true end
                    if venue=="epicBattleground" and section.layout==nil then section.layout="single" end
                    -- Friendly Bars are removed from Battleground Targets Forever.
                    if role=="friendly" then section.enabled=false end
                end
            end
        end
    end
    FillDueling(profile)
end
InitialStore=function()
    if initialStore then return initialStore end
    FreezeSchema()
    local raw=private.rawDB
    if issecretvalue(raw) then StoreError("BetaDB contains a secret value") end
    if raw==nil then raw=BlitzFramesTwoForeverDB end
    if issecretvalue(raw) then StoreError("BetaDB contains a secret value") end
    local staged
    local hadSavedSettings=raw~=nil
    if raw==nil then
        staged=NewBaseStore()
        staged.profiles.Default=FreshProfile()
        staged.schemaVersions=CopyPlain(expectedVersions,nil,nil,"schema defaults")
        local account=staged.account
        account.bindings.targets={}
        for path,key in pairs(accountBindingPaths) do
            local spec=settingSpec[path]
            if not spec or not spec.leaf then StoreError("missing account binding schema "..path) end
            account.bindings.targets[key]=CopyPlain(spec.leaf.default,nil,nil,path)
        end
    else
        staged=CopyPlain(raw,nil,nil,"BetaDB")
        if type(staged.profiles)=="table" then
            for _,profile in pairs(staged.profiles) do FillRaidTexture(profile) end
        end
        if type(staged.schemaVersions)=="table" and staged.schemaVersions.raidframes==2 then
            ValidateStore(staged,previousVersions,previousProfileTrie)
            for _,profile in pairs(staged.profiles) do UpgradePerformanceMode(profile) end
            staged.schemaVersions.raidframes=3
        end
        if type(staged.schemaVersions)=="table" and staged.schemaVersions.targets==2 then
            ValidateStore(staged,previousLayoutVersions,previousLayoutTrie)
            for _,profile in pairs(staged.profiles) do UpgradeBarLayouts(profile) end
            staged.schemaVersions.targets=3
        end
        if type(staged.schemaVersions)=="table" and staged.schemaVersions.targets==3 then
            ValidateStore(staged,previousFeedbackVersions,previousFeedbackTrie)
            for _,profile in pairs(staged.profiles)do RemovePingZoom(profile)end
            staged.schemaVersions.targets=4
        end
        if type(staged.schemaVersions)=="table" and staged.schemaVersions.targets==4 then
            ValidateStore(staged,previousUnifiedVersions,previousUnifiedTrie)
            for _,profile in pairs(staged.profiles)do DefaultPingZoom(profile)end
            staged.schemaVersions.targets=5
        end
        if type(staged.schemaVersions)=="table" and staged.schemaVersions.targets==5 then
            ValidateStore(staged,previousZoomVersions,previousStealthTrie)
            for _,profile in pairs(staged.profiles)do DefaultPingZoom(profile)end
            staged.schemaVersions.targets=6
        end
        if type(staged.schemaVersions)=="table" and staged.schemaVersions.targets==6 then
            ValidateStore(staged,previousStealthVersions,previousStealthTrie)
            for _,profile in pairs(staged.profiles)do RemoveStealthOptions(profile)end
            staged.schemaVersions.targets=7
        end
    end
    ValidateStore(staged,expectedVersions,profileTrie)
    initialStoreExisting=hadSavedSettings
    initialStore=staged
    return staged
end
InitialProfile=function(store)
    local key=InitialCharacterKey()
    if key then return store.activeProfileByCharacter[key] or store.activeProfile,key end
    local profile=store.activeProfile
    for _,assigned in pairs(store.activeProfileByCharacter) do
        if assigned~=profile then return nil,nil,"pending_identity" end
    end
    return profile
end

function Settings:ExportProfile(name)
    if self ~= Settings then StoreError("invalid Settings receiver") end
    name = name or private.activeProfile
    local profile = private.db.profiles[name]
    if type(profile) ~= "table" then StoreError("unknown export profile") end
    -- Profile data never contains account-owned choices. The same canonical
    -- schema also governs export; invalid data is refused before encoding.
    ValidateProfileTree(profile,profileTrie,"profile export")
    local exported = CopyPlain(profile, nil, nil, "profile export")
    ProjectMediaProfile(exported, name)
    return "BF2F7:" .. EncodeProfileValue(exported)
end

function Settings:ImportProfile(name, encoded, activate)
    if self ~= Settings then StoreError("invalid Settings receiver") end
    if type(encoded) ~= "string" or #encoded > 100000 then
        return false, "Profile import has trailing or invalid data."
    end
    local version=encoded:sub(1,6)
    if version~="BF2F1:" and version~="BF2F2:" and version~="BF2F3:" and version~="BF2F4:" and version~="BF2F5:" and version~="BF2F6:" and version~="BF2F7:" then return false,"Profile import has trailing or invalid data." end
    local decoded, position, reason = DecodeProfileValue(
        encoded, 7, 0, { count = 0 })
    if reason then return false, reason end
    if position ~= #encoded + 1 or type(decoded) ~= "table" then
        return false, "Profile import has trailing or invalid data."
    end
    FillRaidTexture(decoded)
    -- The prefix selects one exact schema; never retry another interpretation.
    local trie
    if version=="BF2F1:" then trie=previousProfileTrie
    elseif version=="BF2F2:" then trie=previousLayoutTrie
    elseif version=="BF2F3:" then trie=previousFeedbackTrie
    elseif version=="BF2F4:" then trie=previousUnifiedTrie
    elseif version=="BF2F5:" or version=="BF2F6:" then trie=previousStealthTrie
    else trie=profileTrie end
    local valid,reason=ProfileValid(decoded,trie,"profile import")
    if not valid then return false,reason end
    local canonical=CopyPlain(decoded,nil,nil,"profile import")
    if version=="BF2F1:" then UpgradePerformanceMode(canonical) end
    if version=="BF2F1:" or version=="BF2F2:" then UpgradeBarLayouts(canonical)end
    if version=="BF2F1:" or version=="BF2F2:" or version=="BF2F3:" then RemovePingZoom(canonical)end
    if version~="BF2F6:" and version~="BF2F7:" then DefaultPingZoom(canonical)end
    if version~="BF2F7:" then RemoveStealthOptions(canonical)end
    ValidateProfileTree(canonical,profileTrie,"canonical profile import")
    return QueueProfile("import", name, nil, false, canonical, activate)
end

local function InputGuardCurrent(guard)
    local state=inputGuards[guard]
    if not state then StoreError("invalid settings input guard") end
    return not settingsSaving and not state.used and private.activeProfile==state.profile
        and pendingProfileRequest==nil and pendingOwner==nil
        and pendingProfileRevision==state.profileRevision
        and pendingRevision==state.revision
end

-- A held input must not write into a profile/settings revision selected while
-- it was in flight. These opaque tokens observe the queue as well as the
-- published identity; no caller can turn a pending profile into a new target.
function Settings:CaptureInputGuard(ownerID, expectedProfile)
    if self~=Settings or type(ownerID)~="string" or ownerID==""
        or type(expectedProfile)~="string" or expectedProfile=="" then
        StoreError("invalid settings input guard request")
    end
    if settingsSaving or private.activeProfile~=expectedProfile or pendingProfileRequest or pendingOwner then
        return nil,"input_changed"
    end
    local guard=setmetatable({}, {__metatable=false})
    inputGuards[guard]={ownerID=ownerID,profile=expectedProfile,
        profileRevision=pendingProfileRevision,revision=pendingRevision}
    return guard
end

function Settings:IsInputGuardCurrent(guard)
    if self~=Settings then StoreError("invalid Settings receiver") end
    return InputGuardCurrent(guard)
end

-- One held chrome input consumes its token and writes only its exact account
-- leaf. A replaced profile/queue/account owner is a cancellation, never a new target.
function Settings:WriteMinimapAngle(value,expectedAngle,expectedChrome,inputGuard)
    if self~=Settings or not Finite(value) or not Finite(expectedAngle)
        or issecretvalue(expectedChrome) or type(expectedChrome)~="table"
        or issecretvalue(inputGuard) then StoreError("invalid minimap placement command") end
    local state=inputGuards[inputGuard]
    if not state or state.ownerID~="core" then StoreError("invalid minimap placement input guard") end
    local current=InputGuardCurrent(inputGuard)
    state.used=true
    if not current or private.db.account.chrome~=expectedChrome then return false,"input_changed" end
    if not Finite(expectedChrome.minimapAngle) then StoreError("invalid canonical minimap angle") end
    if expectedChrome.minimapAngle~=expectedAngle then return false,"input_changed" end
    expectedChrome.minimapAngle=value
    return true
end

function Settings:Begin(ownerID, reason, inputGuard)
    if self ~= Settings or type(ownerID) ~= "string"
       or type(reason) ~= "string" or reason == "" then
        StoreError("invalid settings transaction")
    end
    if inputGuard~=nil then
        local state=inputGuards[inputGuard]
        if not state or state.ownerID~=ownerID then StoreError("invalid transaction input guard") end
        if not InputGuardCurrent(inputGuard) then return nil,"input_changed" end
    end
    local tx = setmetatable({}, transactionMeta)
    transactionState[tx] = { ownerID = ownerID, values = {}, committed = false,
        inputGuard=inputGuard, db=private.db, profile=private.activeProfile }
    return tx
end

-- A genuine command may coalesce with pending values in the current profile,
-- but cannot enter or follow a profile replacement. This is the SAME settings
-- transaction/queue, with explicit command affinity instead of a held UI guard.
function Settings:BeginProfileCommand(ownerID,reason)
    if issecretvalue(self)or self~=Settings or issecretvalue(ownerID)or issecretvalue(reason)then
        StoreError("public profile command receiver and inputs required")
    end
    local tx=Settings:Begin(ownerID,reason)
    local state=transactionState[tx]
    if settingsSaving or pendingProfileRequest~=nil or state.db==nil then
        state.committed=true;transactionState[tx]=nil
        return nil,"input_changed"
    end
    state.profileCommandRevision=pendingProfileRevision
    return tx
end

local function ProfileCommandCurrent(state)
    return pendingProfileRequest==nil and state.profileCommandRevision==pendingProfileRevision
        and state.db==private.db and state.profile==private.activeProfile
end

function transactionMethods:Set(path, value)
    local state = transactionState[self]
    local spec = settingSpec[path]
    if not state or state.committed or not spec
       or spec.owner ~= state.ownerID or not ValidSettingValue(spec, value) then
        StoreError("invalid transaction setting")
    end
    state.values[path] = CopyPlain(value, nil, nil, path)
    return self
end

local function QueuePendingValue(path, value)
    if EqualPlain(private.GetDesiredSetting(path), value) then return false end
    pendingValues[path] = value
    return true
end

local function WakePendingOwner(ownerID, admission)
    pendingOwner = ownerID
    pendingRevision = pendingRevision + 1
    if admission then rawset(admission, "accepted", true) end
    private.WakeDriver("core.settings.commit")
end

-- One temporary RGB triplet uses the ordinary canonical queue. These leases
-- survive their own rapid swatches, never a profile replacement or newer colour
-- intent. The UI owns the shared native picker; Store alone owns preference data.
local function ColourState(edit)
    if issecretvalue(edit)or type(edit)~="table"or not colourEdits[edit]then
        StoreError("invalid colour edit")
    end
    return colourEdits[edit]
end
local function ColourCurrent(journal)
    if journal.retired or not journal.active or settingsSaving
        or journal.db~=private.db or journal.profile~=private.activeProfile
        or pendingProfileRequest~=nil or journal.profileRevision~=pendingProfileRevision then return false end
    for index=1,3 do
        local path=journal.paths[index]
        if colourByPath[path]~=journal or private.GetDesiredSetting(path)~=journal.value[index]then return false end
    end
    return true
end
RetireColour=function(journal)
    if journal.retired then return end
    journal.active,journal.retired=false,true
    for index=1,3 do
        local path=journal.paths[index]
        if colourByPath[path]==journal then colourByPath[path]=nil end
    end
    colourGroups[journal]=nil;colourEpoch=colourEpoch+1
end
ProjectColourProfile=function(profile,name)
    for journal in pairs(colourGroups)do
        if journal.db==private.db and journal.profile==name then
            for index=1,3 do
                local parent,key=ResolvePath(profile,journal.paths[index],false)
                parent[key]=journal.durable[index]
            end
        end
    end
end
RetirePublishedColours=function()
    local retire={}
    for journal in pairs(colourGroups)do
        if not journal.active then
            local complete=true
            for index=1,3 do
                if private.GetStoredSetting(journal.paths[index])~=journal.durable[index]then complete=false end
            end
            if complete then retire[#retire+1]=journal end
        end
    end
    for _,journal in ipairs(retire)do RetireColour(journal)end
end
AdoptPermanentColourIntent=function(path,value)
    local journal=colourByPath[path]
    if not journal or journal.db~=private.db or journal.profile~=private.activeProfile then return end
    -- An explicit permanent component edit supersedes this RGB edit, even a
    -- same-value write. Other components keep their current desired values.
    if journal.active then
        for index=1,3 do journal.durable[index]=journal.value[index]end
    end
    journal.active=false
    for index=1,3 do
        if journal.paths[index]==path then journal.durable[index],journal.value[index]=value,value end
    end
    colourEpoch=colourEpoch+1
end
function Settings:BeginColourEdit(ownerID,prefix,expectedProfile)
    if self~=Settings or issecretvalue(ownerID)or type(ownerID)~="string"
        or issecretvalue(prefix)or type(prefix)~="string"or prefix==""
        or issecretvalue(expectedProfile)or type(expectedProfile)~="string"or expectedProfile==""then
        StoreError("invalid colour edit request")
    end
    if settingsSaving or private.activeProfile~=expectedProfile or pendingProfileRequest then return nil,"input_changed"end
    local paths,opening={},{}
    for index,suffix in ipairs({"Red","Green","Blue"})do
        local path=prefix..suffix;local spec=settingSpec[path]
        if not spec or spec.owner~=ownerID or not spec.leaf or spec.leaf.type~="number"
            or not spec.leaf.range or spec.leaf.range.min~=0 or spec.leaf.range.max~=1 then
            StoreError("invalid canonical colour path")
        end
        local previous=colourByPath[path]
        if previous and previous.active then return nil,"input_changed"end
        local value=private.GetDesiredSetting(path)
        if issecretvalue(value)or not ValidSettingValue(spec,value)then StoreError("invalid canonical colour value")end
        paths[index],opening[index]=path,value
    end
    -- All contracts and values are checked before retiring a prior settled
    -- lease or publishing any new ownership.
    for index=1,3 do local previous=colourByPath[paths[index]];if previous then RetireColour(previous)end end
    local journal={db=private.db,profile=expectedProfile,profileRevision=pendingProfileRevision,
        paths=paths,value={opening[1],opening[2],opening[3]},durable=opening,active=true,ownerID=ownerID}
    local edit=setmetatable({}, {__index=colourMethods,__newindex=function()StoreError("immutable colour edit")end,__metatable=false})
    colourEdits[edit]=journal;colourGroups[journal]=true
    for index=1,3 do colourByPath[paths[index]]=journal end
    colourEpoch=colourEpoch+1
    return edit,opening[1],opening[2],opening[3]
end
function colourMethods:IsCurrent()return ColourCurrent(ColourState(self))end
local function QueueColour(journal,values)
    local changed=false
    for index=1,3 do
        if QueuePendingValue(journal.paths[index],values[index])then changed=true end
        journal.value[index]=values[index]
    end
    colourEpoch=colourEpoch+1
    RetirePublishedColours()
    if changed then WakePendingOwner(journal.ownerID)end
    return true
end
function colourMethods:Preview(red,green,blue)
    local journal=ColourState(self)
    if not ColourCurrent(journal)then return false,"input_changed"end
    local values={red,green,blue}
    for index=1,3 do
        local value=values[index]
        if issecretvalue(value)or not ValidSettingValue(settingSpec[journal.paths[index]],value)then StoreError("invalid colour preview value")end
    end
    return QueueColour(journal,values)
end
function colourMethods:Confirm()
    local journal=ColourState(self)
    if not ColourCurrent(journal)then return false,"input_changed"end
    for index=1,3 do journal.durable[index]=journal.value[index]end
    journal.active=false;colourEpoch=colourEpoch+1;RetirePublishedColours()
    return true
end
function colourMethods:Cancel()
    local journal=ColourState(self)
    if not ColourCurrent(journal)then return false,"input_changed"end
    journal.active=false
    return QueueColour(journal,journal.durable)
end

function transactionMethods:Commit()
    local state = transactionState[self]
    if not state or state.committed then
        StoreError("stale settings transaction")
    end
    if settingsSaving then
        state.committed = true
        transactionState[self] = nil
        return false, "input_changed"
    end
    if state.profileCommandRevision~=nil and not ProfileCommandCurrent(state)then
        state.committed=true;transactionState[self]=nil
        return false,"input_changed"
    end
    -- Check before touching any pending value. A rejected held input is a
    -- cancelled edit, not a partial write or a transaction on the next profile.
    if state.inputGuard then
        local current=InputGuardCurrent(state.inputGuard)
        inputGuards[state.inputGuard].used=true
        if not current then
            state.committed=true
            transactionState[self]=nil
            return false,"input_changed"
        end
    end
    -- A permanent media edit cannot follow a queued profile operation into its
    -- replacement DB. Reject the entire edit before changing queue or journals.
    for index = 1, #mediaPaths do
        if state.values[mediaPaths[index]] ~= nil
           and (pendingProfileRequest ~= nil or state.db ~= private.db
               or state.profile ~= private.activeProfile) then
            state.committed = true
            transactionState[self] = nil
            return false, "input_changed"
        end
    end
    -- Permanent RGB commands have the same profile/database affinity as media,
    -- including an unopened colour group. Reject before adopting any journal
    -- or queuing any other field in this transaction.
    for path in pairs(state.values)do
        if settingSpec[path].colourComponent and(pendingProfileRequest~=nil
            or state.db~=private.db or state.profile~=private.activeProfile)then
            state.committed=true;transactionState[self]=nil
            return false,"input_changed"
        end
    end
    local changed = false
    for path, value in pairs(state.values) do
        AdoptPermanentMediaIntent(path, value)
        AdoptPermanentColourIntent(path,value)
        if QueuePendingValue(path, value) then changed = true end
    end
    RetirePublishedMedia();RetirePublishedColours()
    state.committed = true
    transactionState[self] = nil
    if not changed then return state.inputGuard and true or nil end
    WakePendingOwner(state.ownerID)
    -- Native publication wake may reenter a later committed profile. Do not
    -- announce that old receipt in its successor or undo already accepted data.
    if state.profileCommandRevision~=nil and not ProfileCommandCurrent(state)then
        return false,"input_changed"
    end
    if state.inputGuard then return true end
end

-- Barrel previews coalesce in the ordinary queue, but may never retarget a
-- pending profile or overwrite a newer desired choice. Acceptance is a queue
-- receipt, not publication or native font/texture readiness.
function Settings:WriteMediaPreview(path, value, expectedValue, expectedProfile, expectedDB, admission, owner, intent)
    if issecretvalue(path) or issecretvalue(value) or issecretvalue(expectedValue)
       or issecretvalue(expectedProfile) or issecretvalue(expectedDB)
       or issecretvalue(admission) or issecretvalue(owner) or issecretvalue(intent) then
        StoreError("media preview requires public input")
    end
    local knownMedia = false
    for index = 1, #mediaPaths do if mediaPaths[index] == path then knownMedia = true end end
    if self ~= Settings or not knownMedia
       or type(expectedProfile) ~= "string" or expectedProfile == ""
       or type(expectedDB) ~= "table" or type(admission) ~= "table"
       or getmetatable(admission) ~= nil or next(admission) ~= nil
       or type(owner) ~= "table" or getmetatable(owner) ~= nil
       or (intent ~= "preview" and intent ~= "confirm" and intent ~= "restore") then
        StoreError("invalid media preview command")
    end
    local spec = settingSpec[path]
    if not spec or spec.owner ~= "core"
       or (intent == "restore" and value ~= nil)
       or (intent ~= "restore" and not ValidSettingValue(spec, value))
       or not ValidSettingValue(spec, expectedValue) then
        StoreError("invalid media preview value")
    end
    if settingsSaving or private.db ~= expectedDB or private.activeProfile ~= expectedProfile
       or pendingProfileRequest ~= nil
       or not EqualPlain(private.GetDesiredSetting(path), expectedValue) then
        return false, "input_changed"
    end
    local journal = mediaOwners[owner]
    if journal then
        if journal.retired or not journal.active or mediaJournals[path] ~= journal
           or journal.path ~= path or journal.db ~= expectedDB
           or journal.profile ~= expectedProfile or journal.value ~= expectedValue then
            return false, "input_changed"
        end
    elseif intent == "preview" then
        local previous = mediaJournals[path]
        local durable = expectedValue
        if previous then
            if previous.db == expectedDB and previous.profile == expectedProfile then
                durable = previous.durable
            end
            RetireMediaJournal(previous)
        end
        journal = { path=path, db=expectedDB, profile=expectedProfile,
            durable=durable, active=true, value=expectedValue }
        mediaOwners[owner], mediaJournals[path] = journal, journal
    else
        return false, "input_changed"
    end
    if intent == "restore" then
        value, journal.active = journal.durable, false
    elseif intent == "confirm" then
        if value ~= expectedValue then return false, "input_changed" end
        journal.durable, journal.active = value, false
    end
    journal.value = value
    mediaEpoch = mediaEpoch + 1
    local changed = QueuePendingValue(path, value)
    RetirePublishedMedia()
    if changed then WakePendingOwner("core", admission)
    else rawset(admission, "accepted", true) end
    return true
end

-- PLAYER_LOGOUT is a terminal save boundary, not a settings/UI commit. Keep
-- the existing canonical object: other logout owners still write its caches.
function private.SettleMediaPreviewsForSave()
    if settingsSaving then return end
    local db = private.db
    if db == nil then return end
    if issecretvalue(db) or issecretvalue(private.rawDB)
       or issecretvalue(BlitzFramesTwoForeverDB) or type(db) ~= "table"
       or db ~= private.rawDB or db ~= BlitzFramesTwoForeverDB then
        StoreError("media save requires the canonical database")
    end
    local writes = {}
    for index = 1, #mediaPaths do
        local path = mediaPaths[index]
        local journal = mediaJournals[path]
        if journal then
            if journal.db ~= db or journal.profile ~= private.activeProfile
               or issecretvalue(journal.durable)
               or not ValidSettingValue(settingSpec[path], journal.durable) then
                StoreError("stale or invalid media save journal")
            end
            local profile = db.profiles[journal.profile]
            if type(profile) ~= "table" or getmetatable(profile) ~= nil then
                StoreError("media save profile is unavailable")
            end
            local parent, key = ResolvePath(profile, path, false)
            writes[#writes + 1] = { parent=parent, key=key, value=journal.durable }
        end
    end
    for journal in pairs(colourGroups)do
        if journal.db~=db or journal.profile~=private.activeProfile then StoreError("stale colour save journal")end
        local profile=db.profiles[journal.profile]
        if type(profile)~="table"or getmetatable(profile)~=nil then StoreError("colour save profile is unavailable")end
        for index=1,3 do
            local path,value=journal.paths[index],journal.durable[index]
            if issecretvalue(value)or not ValidSettingValue(settingSpec[path],value)then StoreError("invalid colour save journal")end
            local parent,key=ResolvePath(profile,path,false)
            writes[#writes+1]={parent=parent,key=key,value=value}
        end
    end
    -- Preflight all preview targets before any scalar changes. No native cleanup,
    -- driver wake, profile operation, notification or journal retirement here.
    for index = 1, #writes do
        local write = writes[index]
        write.parent[write.key] = write.value
    end
    settingsSaving = true
end

local function ImmutableWrite()
    error("BlitzBetaCore: immutable settings view", 2)
end

local function ReadOnlyRecord(values)
    return setmetatable({}, {
        __index = values,
        __newindex = ImmutableWrite,
        __metatable = false,
    })
end

local function FreezeValue(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local backing = {}
    local proxy = ReadOnlyRecord(backing)
    seen[value] = proxy
    for key, item in pairs(value) do
        backing[key] = FreezeValue(item, seen)
    end
    return proxy
end

local function Flatten(value, prefix, output)
    if type(value) ~= "table" then
        output[prefix] = value
        return
    end
    for key, item in pairs(value) do
        local child = prefix == "" and tostring(key)
            or prefix .. "." .. tostring(key)
        Flatten(item, child, output)
    end
end

local function SectionValue(profile, sectionID)
    local parent, key = ResolvePath(profile, sectionID, false)
    local value = parent[key]
    if type(value) ~= "table" then
        StoreError(sectionID .. " is not a section table")
    end
    return value
end

local function BuildView(candidate, sectionID, profile, profileName,
        domainID, sessionEpoch, changedSections, accountBindings)
    local values = {}
    local coreGeneration = coreSettingsProbe.generation
    if coreGeneration == 0 then coreGeneration = 1 end
    if changedSections and changedSections["core.shared"] then
        coreGeneration = coreGeneration + 1
    end
    local generations = { ["settings.core.shared"] = coreGeneration }
    Flatten(SectionValue(profile, "core.shared"), "core.shared", values)

    local ownerID = candidate.descriptor.settings.ownerID
    local commonID = ownerID .. ".common"
    if candidate.ids.sections[commonID] then
        Flatten(SectionValue(profile, commonID), commonID, values)
        local commonGeneration = candidate.probes.settings[commonID].generation
        if commonGeneration == 0 then commonGeneration = 1 end
        if changedSections and changedSections[commonID] then
            commonGeneration = commonGeneration + 1
        end
        generations["settings." .. commonID] = commonGeneration
    end
    if sectionID ~= commonID then
        Flatten(SectionValue(profile, sectionID), sectionID, values)
    end
    if ownerID == "targets" then
        local bindings = accountBindings or private.db.account.bindings.targets
        for path, key in pairs(accountBindingPaths) do values[path] = bindings[key] end
    end
    if ownerID == "nameplates" then private.ResolveNameplateSectionValues(values) end
    local sectionGeneration = candidate.probes.settings[sectionID].generation
    if sectionGeneration == 0 then sectionGeneration = 1 end
    if changedSections and changedSections[sectionID] then
        sectionGeneration = sectionGeneration + 1
    end
    generations["settings." .. sectionID] = sectionGeneration

    local venue = sectionID:match("%.([^.]+)$") or "none"
    local backing = {
        viewID = "view." .. sectionID,
        domainID = domainID,
        sessionEpoch = sessionEpoch,
        venue = venue,
        profileName = profileName,
        generations = FreezeValue(generations),
        values = FreezeValue(values),
    }
    return ReadOnlyRecord(backing)
end

local function PrepareStore()
    local staged=InitialStore()
    local name,key,reason=InitialProfile(staged)
    if not name then StoreError("initial profile unavailable: "..reason) end
    return staged,staged.schemaVersions,staged.profiles[name],name,staged.account,key
end

function private.StageInitialSettings(candidates, collisions, domainID)
    local staged, versions, profile, profileName, account, characterKey =
        PrepareStore()
    local views = {}
    local updates = { ["core.shared"] = coreSettingsProbe }
    for index = 1, #candidates do
        local candidate = candidates[index]
        if versions[candidate.descriptor.settings.ownerID]~=candidate.descriptor.settings.schemaVersion then
            StoreError("unsupported beta candidate schema")
        end
        for sectionID in pairs(candidate.ids.sections) do
            views["view." .. sectionID] = BuildView(
                candidate, sectionID, profile, profileName, domainID, 0, nil,
                account.bindings.targets)
            updates[sectionID] = candidate.probes.settings[sectionID]
        end
    end
    return {
        db = staged,
        profileName = profileName,
        characterKey = characterKey,
        views = views,
        probeUpdates = updates,
    }
end

function private.CommitInitialSettings(stage)
    if settingsSaving then return false, "saving" end
    private.InitializeLanguageSetup(initialStoreExisting)
    BlitzFramesTwoForeverDB = stage.db
    private.rawDB = stage.db
    private.db = stage.db
    private.activeProfile = stage.profileName
    private.characterKey = stage.characterKey
    private.settingsViews = stage.views
    private.settingsSnapshotGeneration = 1
    for _, probe in pairs(stage.probeUpdates) do
        probe.generation = 1
        probe.activeViewGeneration = 1
        probe.resolveGeneration = 1
    end
end

local venueSectionSuffix = {
    arena = ".arena",
    battleground = ".battleground",
    epicBattleground = ".epicBattleground",
    dueling = ".dueling",
}

local function ExpectedGeneration(sectionID, changed)
    local probe = private.facade.ProbeSeam.settings[sectionID]
    local generation = probe and probe.generation or 0
    if generation == 0 then generation = 1 end
    return generation + (changed and changed[sectionID] and 1 or 0)
end

local function CurrentView(view, session, profileName, sectionID, commonID, changed)
    return view and view.domainID == session.domainID
        and view.sessionEpoch == session.sessionEpoch and view.profileName == profileName
        and view.generations["settings.core.shared"] == ExpectedGeneration("core.shared", changed)
        and view.generations["settings." .. commonID] == ExpectedGeneration(commonID, changed)
        and view.generations["settings." .. sectionID] == ExpectedGeneration(sectionID, changed)
end

function private.StageSessionSettings(
    session, profileOverride, changedSections,
    profileNameOverride, accountBindings)
    assert(session and session.domainID==private.liveDomainID,
        "BlitzFramesTwo Beta: settings require the live session")
    assert(session.venue=="none" or session.venue=="arenaBrawl" or venueSectionSuffix[session.venue],
        "BlitzFramesTwo Beta: unsupported settings venue")
    local current = private.settingsViews
    local views = current or {}
    local updates = {}
    local suffix = venueSectionSuffix[session.venue]
    local profile = profileOverride
        or private.db.profiles[private.activeProfile]
    local profileName = profileNameOverride or private.activeProfile
    local candidates = private.registry.candidates
    if suffix then
        for index = 1, #candidates do
            local candidate = candidates[index]
            if not candidate.collision then
                for sectionID in pairs(candidate.ids.sections) do
                    if sectionID:sub(-#suffix) == suffix
                       or sectionID == candidate.descriptor.settings.ownerID .. ".common" then
                        local viewID = "view." .. sectionID
                        if not CurrentView(views[viewID], session, profileName, sectionID,
                            candidate.descriptor.settings.ownerID .. ".common", changedSections) then
                            if views == current then views = ShallowCopy(current) end
                            views[viewID] = BuildView(
                                candidate, sectionID, profile, profileName,
                                session.domainID, session.sessionEpoch, changedSections,
                                accountBindings)
                            updates[#updates + 1] = candidate.probes.settings[sectionID]
                        end
                    end
                end
            end
        end

    end
    -- Aura settings are a declared view even outside PvP. Keep its ordinary
    -- profile-owned values current after edits and session changes.
    local sectionID, commonID = "raidframes.auras", "raidframes.common"
    for index = 1, #candidates do
        local candidate = candidates[index]
        if candidate.descriptor.settings.ownerID == "raidframes"
           and candidate.ids.sections[sectionID]
           and not candidate.collision then
            local viewID = "view." .. sectionID
            if not CurrentView(views[viewID], session, profileName,
                sectionID, commonID, changedSections) then
                if views == current then views = ShallowCopy(current) end
                views[viewID] = BuildView(candidate, sectionID, profile,
                    profileName, session.domainID, session.sessionEpoch,
                    changedSections, accountBindings)
                updates[#updates + 1] = candidate.probes.settings[sectionID]
            end
            break
        end
    end
    return {
        views = views,
        updates = updates,
        generation = private.settingsSnapshotGeneration + (#updates > 0 and 1 or 0),
    }
end

function private.StageSettingsCommit(session)
    if settingsSaving then return {} end
    if pendingProfileRequest then
        local request = pendingProfileRequest
        local journalEpoch = mediaEpoch
        local rgbEpoch=colourEpoch
        local sourceDB = private.db
        if type(mediaDatabaseObserver) ~= "function" then StoreError("media database observer is required") end
        local stagedDB = CopyPlain(sourceDB, nil, nil, "BlitzFramesTwoForeverDB")
        ProjectMediaDatabase(stagedDB)
        local profiles = stagedDB.profiles
        local nextProfile = private.activeProfile
        if request.kind == "create" then
            if profiles[request.name] or not profiles[request.source] then
                StoreError("profile create source/name is unavailable")
            end
            profiles[request.name] = CopyPlain(
                profiles[request.source], nil, nil, "profile copy")
        elseif request.kind == "import" then
            if profiles[request.name] or type(request.profile) ~= "table" then
                StoreError("profile import name is unavailable")
            end
            profiles[request.name] = CopyPlain(
                request.profile, nil, nil, "profile import")
        elseif request.kind == "select" then
            if not profiles[request.name] then
                StoreError("selected profile is unavailable")
            end
            if request.perCharacter then
                if not private.characterKey then
                    StoreError("character profile key is unavailable")
                end
                stagedDB.activeProfileByCharacter[private.characterKey] =
                    request.name
            else
                stagedDB.activeProfile = request.name
                if private.characterKey then
                    stagedDB.activeProfileByCharacter[private.characterKey] = nil
                end
            end
            nextProfile = request.name
        elseif request.kind == "rename" then
            if request.source == "Default" or not profiles[request.source] or profiles[request.name] then
                StoreError("profile rename source/name is unavailable")
            end
            profiles[request.name], profiles[request.source] = profiles[request.source], nil
            if stagedDB.activeProfile == request.source then stagedDB.activeProfile = request.name end
            for character, name in pairs(stagedDB.activeProfileByCharacter) do
                if name == request.source then stagedDB.activeProfileByCharacter[character] = request.name end
            end
            if nextProfile == request.source then nextProfile = request.name end
        elseif request.kind == "reset" then
            local profile = profiles[request.name]
            if not profile then StoreError("reset profile is unavailable") end
            profiles[request.name]=FreshProfile()
        elseif request.kind == "delete" then
            if request.name == "Default" or not profiles[request.name] then
                StoreError("profile cannot be deleted")
            end
            profiles[request.name] = nil
            if stagedDB.activeProfile == request.name then
                stagedDB.activeProfile = "Default"
            end
            for character, profileName in pairs(
                stagedDB.activeProfileByCharacter) do
                if profileName == request.name then
                    stagedDB.activeProfileByCharacter[character] = nil
                end
            end
            if nextProfile == request.name then nextProfile = "Default" end
        else
            StoreError("unknown profile request")
        end
        if request.activate then
            stagedDB.activeProfile = request.name
            if private.characterKey then stagedDB.activeProfileByCharacter[private.characterKey] = nil end
            nextProfile = request.name
        end
        local profileChanged = nextProfile ~= private.activeProfile
            or request.kind == "reset" and request.name == private.activeProfile
        local changed = {}
        local changedPaths = {}
        if profileChanged then
            for sectionID in pairs(private.facade.ProbeSeam.settings) do
                changed[sectionID] = true
            end
        else
            for index = 1, #mediaPaths do
                local path = mediaPaths[index]
                if not EqualPlain(private.GetStoredSetting(path), GetPath(profiles[nextProfile], path)) then
                    changed["core.shared"], changedPaths[path] = true, true
                end
            end
        end
        if not profileChanged then
            for journal in pairs(colourGroups)do
                if journal.db==sourceDB and journal.profile==nextProfile then
                    for index=1,3 do
                        local path=journal.paths[index]
                        if private.GetStoredSetting(path)~=GetPath(profiles[nextProfile],path)then
                            changed[settingSpec[path].sectionID],changedPaths[path]=true,true
                        end
                    end
                end
            end
        end
        local stage = private.StageSessionSettings(
            session, profiles[nextProfile], changed, nextProfile)
        stage.db = stagedDB
        stage.changedSections = changed
        stage.affectsDemand = profileChanged
        stage.profileName = nextProfile
        stage.profileRevision = request.revision
        stage.changedPaths = not profileChanged and changedPaths or nil
        stage.mediaEpoch = journalEpoch
        stage.colourEpoch=rgbEpoch
        stage.mediaSourceDB = sourceDB
        return stage
    end
    if not pendingOwner then return private.StageSessionSettings(session) end
    local profile = private.db.profiles[private.activeProfile]
    local copies
    local accountPatch
    local changed = {}
    local changedPaths = {}
    local affectsDemand = false
    for path, value in pairs(pendingValues) do
        local current = private.GetStoredSetting(path)
        if not EqualPlain(current, value) then
            local accountKey = accountBindingPaths[path]
            if accountKey then
                accountPatch = accountPatch or ShallowCopy(private.db.account.bindings.targets)
                accountPatch[accountKey] = value
            else
                if not copies then copies = { [profile] = ShallowCopy(profile) } end
                PatchPath(profile, path, value, copies)
            end
            local spec = settingSpec[path]
            local sectionID = spec.sectionID
            changed[sectionID] = true
            changedPaths[path] = true
            if spec.demand then affectsDemand = true end
        end
    end
    local stage = private.StageSessionSettings(
        session, copies and copies[profile] or profile, changed, nil, accountPatch)
    stage.profilePatch = copies and copies[profile]
    stage.accountBindingPatch = accountPatch
    stage.changedSections = changed
    stage.changedPaths = changedPaths
    stage.affectsDemand = affectsDemand
    stage.pendingRevision = pendingRevision
    stage.mediaEpoch = mediaEpoch
    stage.colourEpoch=colourEpoch
    return stage
end

local function PublishSettingsCommit(stage, changedStore)
    private.WakeUnacknowledgedSettingsDrivers()
    if private.OnSettingsSnapshotCommitted
       and (stage.affectsDemand == nil or stage.affectsDemand) then
        private.OnSettingsSnapshotCommitted(stage.generation)
    end
    -- Every stored change is an event for the bars, demand or not.
    if private.OnSettingsChanged and changedStore then
        changedPathsBySections[stage.changedSections] = stage.changedPaths
        private.OnSettingsChanged(stage.generation, stage.changedSections)
    end
    if private.RefreshOptionControls and changedStore then
        private.RefreshOptionControls(stage.changedSections, stage.profileRevision ~= nil, stage.changedPaths)
    end
end

function private.CommitSessionSettings(stage)
    -- Any already-staged or later event-born work is cancelled at unload.
    -- It must not republish a temporary value over the terminal projection.
    if settingsSaving then return false, "saving" end
    if stage.mediaEpoch ~= nil and stage.mediaEpoch ~= mediaEpoch then
        StoreError("stale media journal stage")
    end
    if stage.colourEpoch~=nil and stage.colourEpoch~=colourEpoch then StoreError("stale colour journal stage")end
    if stage.db and stage.mediaSourceDB ~= private.db then StoreError("stale media database stage") end
    local previousDB = private.db
    local changedStore = stage.db or stage.profilePatch or stage.accountBindingPatch
    if changedStore then
        if stage.db then
            private.db = stage.db
            private.rawDB = stage.db
            BlitzFramesTwoForeverDB = stage.db
        elseif stage.profilePatch then
            private.db.profiles[private.activeProfile] = stage.profilePatch
        end
        if stage.accountBindingPatch then
            private.db.account.bindings.targets = stage.accountBindingPatch
        end
        if stage.profileName then private.activeProfile = stage.profileName end
        if stage.profileRevision == pendingProfileRevision then
            pendingProfileRequest = nil
        end
    end
    if changedStore then
        for sectionID in pairs(stage.changedSections) do
            local probe = private.facade.ProbeSeam.settings[sectionID]
            if not probe then
                StoreError("missing settings generation owner " .. sectionID)
            end
            probe.generation = probe.generation + 1
        end
    end
    if stage.pendingRevision == pendingRevision then
        for path in pairs(pendingValues) do pendingValues[path] = nil end
        pendingOwner = nil
    end
    private.settingsViews = stage.views
    private.settingsSnapshotGeneration = stage.generation
    if stage.db then
        for index = 1, #mediaPaths do
            local journal = mediaJournals[mediaPaths[index]]
            if journal then RetireMediaJournal(journal) end
        end
        local retired={};for journal in pairs(colourGroups)do retired[#retired+1]=journal end
        for _,journal in ipairs(retired)do RetireColour(journal)end
    else
        RetirePublishedMedia();RetirePublishedColours()
    end
    for index = 1, #stage.updates do
        local probe = stage.updates[index]
        probe.activeViewGeneration = probe.activeViewGeneration + 1
        probe.resolveGeneration = probe.resolveGeneration + 1
    end
    if stage.db then
        mediaDatabaseObserver(previousDB)

    end
    PublishSettingsCommit(stage, changedStore)
end
