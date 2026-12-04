-- Atomic cold registration (Core API v1 section 3.2). This file validates a
-- complete descriptor into private candidate storage. It never materializes a
-- driver, widget, source or tab constructor.
local _, private = ...
local BlitzBetaCore = private.facade

local type, pairs, ipairs = type, pairs, ipairs
local rawget, getmetatable = rawget, getmetatable
local floor, huge = math.floor, math.huge

-- One public-value domain for descriptor defaults and canonical saved/input
-- placement records. Secret anchors never reach a table lookup or comparison.
local NATIVE_ANCHORS = {
    TOPLEFT=true, TOP=true, TOPRIGHT=true,
    LEFT=true, CENTER=true, RIGHT=true,
    BOTTOMLEFT=true, BOTTOM=true, BOTTOMRIGHT=true,
}
local function IsNativeAnchor(value)
    return not issecretvalue(value) and type(value)=="string" and NATIVE_ANCHORS[value]==true
end
private.IsNativeAnchor = IsNativeAnchor

local candidates = {}
local candidateByID = {}
private.candidates = candidates
private.candidateByID = candidateByID
private.coreDrivers = {}
private.coreChannels = {}
private.publishedChannels = {}
private.channelDescriptors = {}
private.channelNoChangeHooks = {}
private.channelCommitHooks = {}
private.coreDemandRules = {}

local claimed = {
    settingsOwners = {}, sections = {}, paths = {},
    channels = {}, drivers = {}, debts = {}, tabs = {},
}

local knownSurfaceKinds = { targets = true, plate = true, raid = true }
local coreSources = {
    ["core.session"] = true,
    ["core.lockdown"] = true,
    ["core.scoreRoster"] = true,
    ["core.groupRoster"] = true,
    ["core.plates"] = true,
    ["core.tokens"] = true,
    ["core.vitals"] = true,
    ["core.power"] = true,
    ["core.entityStatus"] = true,
    ["core.loc"] = true,
    ["core.casts"] = true,
    ["core.bgChat"] = true,
    ["core.gui.route.desired"] = true,
    ["core.settings.desired"] = true,
    ["core.bindings"] = true,
}

local handleState = setmetatable({}, { __mode = "k" })
local handleMethods = {}
local handleMeta = { __index = handleMethods, __metatable = false }

function handleMethods:GetState()
    local state = handleState[self]
    if not state then error("BlitzBetaCore: foreign RegistrationHandle", 2) end
    return state.state
end

function handleMethods:GetReason()
    local state = handleState[self]
    if not state then error("BlitzBetaCore: foreign RegistrationHandle", 2) end
    return state.reason
end

local function Reject(path, message)
    error("BlitzBetaCore registration " .. path .. ": " .. message, 3)
end

local function IsFinite(value)
    return type(value) == "number" and value == value
        and value ~= huge and value ~= -huge
end

local function CheckID(value, path)
    if type(value) ~= "string" or not value:match("^[a-z][A-Za-z0-9%.]*$")
       or value:find("%.%.") or value:sub(-1) == "."
       or value:find("%.[^a-z]") then
        Reject(path, "expected a canonical dot-separated ID")
    end
end

local function CheckOwnedID(value, ownerID, path)
    CheckID(value, path)
    if value ~= ownerID and value:sub(1, #ownerID + 1) ~= ownerID .. "." then
        Reject(path, "is outside owner namespace " .. ownerID)
    end
end

local function CheckKeys(record, allowed, required, path)
    if type(record) ~= "table" or getmetatable(record) ~= nil then
        Reject(path, "expected a plain table")
    end
    for key in pairs(record) do
        if not allowed[key] then
            Reject(path, "unknown field " .. tostring(key))
        end
    end
    for key in pairs(required) do
        if rawget(record, key) == nil then
            Reject(path, "missing field " .. key)
        end
    end
end

local function CheckArray(value, path)
    if type(value) ~= "table" or getmetatable(value) ~= nil then
        Reject(path, "expected an array")
    end
    local count = #value
    for key in pairs(value) do
        if type(key) ~= "number" or key < 1 or key > count
           or floor(key) ~= key then
            Reject(path, "expected dense one-based array keys")
        end
    end
    return count
end

local function CheckStringArray(value, path, allowEmpty)
    local count = CheckArray(value, path)
    if not allowEmpty and count == 0 then Reject(path, "must not be empty") end
    local seen = {}
    for index = 1, count do
        local item = value[index]
        if type(item) ~= "string" or item == "" then
            Reject(path .. "[" .. index .. "]", "expected a non-empty string")
        end
        if seen[item] then Reject(path, "duplicate value " .. item) end
        seen[item] = true
    end
    return count
end

local function CheckPlain(value, path, active)
    if issecretvalue and issecretvalue(value) then
        Reject(path, "secret value in cold data")
    end
    local kind = type(value)
    if kind == "nil" or kind == "boolean" or kind == "number"
       or kind == "string" then
        return
    end
    if kind ~= "table" or getmetatable(value) ~= nil then
        Reject(path, "expected plain data")
    end
    if value.GetObjectType then Reject(path, "frame or region in cold data") end
    active = active or {}
    if active[value] then Reject(path, "cyclic table") end
    active[value] = true
    for key, item in pairs(value) do
        CheckPlain(key, path .. ".key", active)
        CheckPlain(item, path .. "." .. tostring(key), active)
    end
    active[value] = nil
end

local function Clone(value, copies, active)
    if type(value) ~= "table" then return value end
    copies = copies or {}
    active = active or {}
    if active[value] then Reject("descriptor", "cyclic table") end
    if copies[value] then return copies[value] end
    local out = {}
    copies[value] = out
    active[value] = true
    for key, item in pairs(value) do
        out[Clone(key, copies, active)] = Clone(item, copies, active)
    end
    active[value] = nil
    return out
end

local leafKeys = {
    path = true, type = true, default = true, validate = true, range = true,
    choices = true,
    export = true, affectsDemand = true, affectsGeometry = true,
}
local leafRequired = {
    path = true, type = true, default = true, validate = true,
    export = true, affectsDemand = true, affectsGeometry = true,
}
local leafTypes = {
    boolean = true, integer = true, number = true, string = true,
    enum = true, colour = true, key = true, list = true, record = true,
    placement = true,
}
local leafValidators = {
    boolean = true,
    numberRange = true,
    integerRange = true,
    integerChoice = true,
    stringChoice = true,
    stringLength = true,
    targetsBarGeometry = true,
    framePlacement = true,
}

local function CheckRange(range, path)
    CheckKeys(range, { min = true, max = true },
        { min = true, max = true }, path)
    if not IsFinite(range.min) or not IsFinite(range.max)
       or range.min > range.max then
        Reject(path, "invalid numeric range")
    end
end

local function CheckLeafValue(leaf, value, path)
    if leaf.validate == "boolean" then
        if leaf.type ~= "boolean" or type(value) ~= "boolean" then
            Reject(path, "invalid boolean value")
        end
    elseif leaf.validate == "integerRange" then
        if leaf.type ~= "integer" or type(value) ~= "number"
           or floor(value) ~= value then
            Reject(path, "expected an integer")
        end
        CheckRange(leaf.range, path .. ".range")
        if value < leaf.range.min or value > leaf.range.max then
            Reject(path, "outside declared range")
        end
    elseif leaf.validate == "numberRange" then
        if leaf.type ~= "number" or not IsFinite(value) then
            Reject(path, "expected a finite number")
        end
        CheckRange(leaf.range, path .. ".range")
        if value < leaf.range.min or value > leaf.range.max then
            Reject(path, "outside declared range")
        end
    elseif leaf.validate == "integerChoice" then
        if leaf.type ~= "integer" or type(value) ~= "number"
           or floor(value) ~= value then
            Reject(path, "expected an integer")
        end
        local count = CheckArray(leaf.choices, path .. ".choices")
        if count == 0 then Reject(path .. ".choices", "must not be empty") end
        local found = false
        for index = 1, count do
            local choice = leaf.choices[index]
            if type(choice) ~= "number" or floor(choice) ~= choice then
                Reject(path .. ".choices", "expected integer choices")
            end
            for prior = 1, index - 1 do
                if leaf.choices[prior] == choice then
                    Reject(path .. ".choices", "duplicate choice")
                end
            end
            if choice == value then found = true end
        end
        if not found then Reject(path, "not an allowed choice") end
    elseif leaf.validate == "stringChoice" then
        if (leaf.type ~= "enum" and leaf.type ~= "string")
           or type(value) ~= "string" then
            Reject(path, "expected a string choice")
        end
        local count = CheckArray(leaf.choices, path .. ".choices")
        if count == 0 then Reject(path .. ".choices", "must not be empty") end
        local found = false
        for index = 1, count do
            local choice = leaf.choices[index]
            if type(choice) ~= "string" or choice == "" then
                Reject(path .. ".choices", "expected string choices")
            end
            for prior = 1, index - 1 do
                if leaf.choices[prior] == choice then
                    Reject(path .. ".choices", "duplicate choice")
                end
            end
            if choice == value then found = true end
        end
        if not found then Reject(path, "not an allowed choice") end
    elseif leaf.validate == "stringLength" then
        if leaf.type ~= "string" or type(value) ~= "string" then
            Reject(path, "expected a string")
        end
        CheckRange(leaf.range, path .. ".range")
        if #value < leaf.range.min or #value > leaf.range.max then
            Reject(path, "outside declared string length")
        end
    elseif leaf.validate == "targetsBarGeometry" then
        if leaf.type ~= "record" then Reject(path, "expected record type") end
        CheckKeys(value,
            { width = true, height = true, spacing = true },
            { width = true, height = true, spacing = true }, path)
        CheckKeys(leaf.range,
            { width = true, height = true, spacing = true },
            { width = true, height = true, spacing = true }, path .. ".range")
        for _, name in ipairs({ "width", "height", "spacing" }) do
            CheckRange(leaf.range[name], path .. ".range." .. name)
            if not IsFinite(value[name]) or value[name] < leaf.range[name].min
               or value[name] > leaf.range[name].max then
                Reject(path .. "." .. name, "outside declared range")
            end
        end
    elseif leaf.validate == "framePlacement" then
        if leaf.type ~= "placement" then
            Reject(path, "expected placement type")
        end
        CheckKeys(value,
            { point = true, relativePoint = true, x = true, y = true },
            { point = true, relativePoint = true, x = true, y = true }, path)
        CheckKeys(leaf.range, { x = true, y = true },
            { x = true, y = true }, path .. ".range")
        if not IsNativeAnchor(value.point) or not IsNativeAnchor(value.relativePoint) then
            Reject(path, "placement points must be one of the nine uppercase native anchors")
        end
        for _, name in ipairs({ "x", "y" }) do
            CheckRange(leaf.range[name], path .. ".range." .. name)
            if not IsFinite(value[name]) or value[name] < leaf.range[name].min
               or value[name] > leaf.range[name].max then
                Reject(path .. "." .. name, "outside declared range")
            end
        end
    else
        Reject(path .. ".validate", "unknown validator " .. tostring(leaf.validate))
    end
end

local function CheckLeaf(leaf, sectionID, path)
    CheckKeys(leaf, leafKeys, leafRequired, path)
    if type(leaf.path) ~= "string"
       or leaf.path:sub(1, #sectionID + 1) ~= sectionID .. "." then
        Reject(path .. ".path", "leaf is outside its section")
    end
    if not leafTypes[leaf.type] then Reject(path .. ".type", "unknown leaf type") end
    if not leafValidators[leaf.validate] then
        Reject(path .. ".validate", "unknown validator")
    end
    if type(leaf.export) ~= "boolean"
       or type(leaf.affectsDemand) ~= "boolean"
       or type(leaf.affectsGeometry) ~= "boolean" then
        Reject(path, "export/demand/geometry flags must be boolean")
    end
    CheckPlain(leaf.default, path .. ".default")
    CheckLeafValue(leaf, leaf.default, path .. ".default")
end

local function CheckSettings(settings, addonID, localIDs)
    CheckKeys(settings,
        { ownerID = true, schemaVersion = true, sections = true },
        { ownerID = true, schemaVersion = true, sections = true },
        "settings")
    CheckOwnedID(settings.ownerID, addonID, "settings.ownerID")
    if settings.ownerID ~= addonID then
        Reject("settings.ownerID", "must equal addon id")
    end
    if type(settings.schemaVersion) ~= "number"
       or floor(settings.schemaVersion) ~= settings.schemaVersion
       or settings.schemaVersion < 1 then
        Reject("settings.schemaVersion", "expected a positive integer")
    end
    if type(settings.sections) ~= "table"
       or getmetatable(settings.sections) ~= nil then
        Reject("settings.sections", "expected a section map")
    end
    for sectionID, leaves in pairs(settings.sections) do
        CheckOwnedID(sectionID, addonID, "settings.sections key")
        if localIDs.sections[sectionID] then
            Reject("settings.sections", "duplicate section " .. sectionID)
        end
        localIDs.sections[sectionID] = true
        local count = CheckArray(leaves, "settings.sections." .. sectionID)
        for index = 1, count do
            local leafPath = "settings.sections." .. sectionID
                .. "[" .. index .. "]"
            CheckLeaf(leaves[index], sectionID, leafPath)
            local settingPath = leaves[index].path
            if localIDs.paths[settingPath] then
                Reject("settings", "duplicate path " .. settingPath)
            end
            localIDs.paths[settingPath] = true
            localIDs.leaves[settingPath] = leaves[index]
        end
    end
end

local tabKeys = {
    ownerID = true, hostFeatureID = true, hostSurfaceKind = true,
    subTabID = true, fragmentID = true, routeOrder = true,
    fragmentOrder = true, labelKey = true, constructorID = true,
    reads = true, writes = true, generationSet = true,
}
local tabAllowed = Clone(tabKeys)
tabAllowed.disabled = true

local function CheckTabs(tabs, addonID, localIDs)
    local count = CheckArray(tabs, "tabs")
    if count == 0 then Reject("tabs", "host feature must declare a route") end
    for index = 1, count do
        local tab = tabs[index]
        local path = "tabs[" .. index .. "]"
        CheckKeys(tab, tabAllowed, tabKeys, path)
        if tab.disabled ~= nil and type(tab.disabled) ~= "boolean" then
            Reject(path .. ".disabled", "expected boolean")
        end
        CheckOwnedID(tab.ownerID, addonID, path .. ".ownerID")
        if tab.ownerID ~= addonID then Reject(path .. ".ownerID", "must equal addon id") end
        CheckID(tab.hostFeatureID, path .. ".hostFeatureID")
        CheckID(tab.hostSurfaceKind, path .. ".hostSurfaceKind")
        if not knownSurfaceKinds[tab.hostSurfaceKind] then
            Reject(path .. ".hostSurfaceKind", "unknown surface kind")
        end
        CheckID(tab.subTabID, path .. ".subTabID")
        CheckID(tab.fragmentID, path .. ".fragmentID")
        CheckID(tab.constructorID, path .. ".constructorID")
        if type(tab.labelKey) ~= "string" or tab.labelKey == "" then
            Reject(path .. ".labelKey", "required")
        end
        if not IsFinite(tab.routeOrder) or not IsFinite(tab.fragmentOrder) then
            Reject(path, "invalid order")
        end
        CheckStringArray(tab.reads, path .. ".reads", true)
        CheckStringArray(tab.writes, path .. ".writes", true)
        CheckStringArray(tab.generationSet, path .. ".generationSet", true)
        local key = tab.hostFeatureID .. "\031" .. tab.subTabID
            .. "\031" .. tab.fragmentID
        if localIDs.tabs[key] then Reject(path, "duplicate tab fragment") end
        localIDs.tabs[key] = true
    end
end

function private.ValidateCoreTabRecord(record)
    local localIDs = { tabs = {} }
    CheckTabs({ record }, record and record.ownerID or "core", localIDs)
    return Clone(record)
end

local channelKeys = {
    id = true, owner = true, writer = true, domain = true, capacity = true,
    keyType = true, fields = true, meta = true,
}
local fieldKeys = { name = true, type = true, required = true }
local fieldTypes={integer=true,number=true,string=true,boolean=true,
    DomainID=true,EntityID=true,TokenID=true}
local channelKeyTypes={none=true,EntityID=true,TokenID=true}

local function CheckFields(fields, path)
    local count = CheckArray(fields, path)
    local names = {}
    for index = 1, count do
        local field = fields[index]
        local itemPath = path .. "[" .. index .. "]"
        CheckKeys(field, fieldKeys, fieldKeys, itemPath)
        if type(field.name) ~= "string" or field.name == ""
           or not fieldTypes[field.type]
           or type(field.required) ~= "boolean" then
            Reject(itemPath, "invalid field descriptor")
        end
        if names[field.name] then Reject(path, "duplicate field " .. field.name) end
        names[field.name] = true
    end
end

local function CheckChannels(channels, addonID, localIDs)
    local count = CheckArray(channels, "channels")
    for index = 1, count do
        local channel = channels[index]
        local path = "channels[" .. index .. "]"
        CheckKeys(channel, channelKeys, channelKeys, path)
        CheckOwnedID(channel.id, addonID, path .. ".id")
        CheckOwnedID(channel.owner, addonID, path .. ".owner")
        CheckOwnedID(channel.writer, addonID, path .. ".writer")
        if channel.owner ~= addonID then Reject(path .. ".owner", "must equal addon id") end
        if channel.domain ~= "perSession" then
            Reject(path .. ".domain", "M1 channels are perSession")
        end
        if type(channel.capacity) ~= "number"
           or floor(channel.capacity) ~= channel.capacity
           or channel.capacity < 0 then
            Reject(path .. ".capacity", "expected a nonnegative integer")
        end
        if not channelKeyTypes[channel.keyType] then
            Reject(path .. ".keyType", "unsupported channel key type")
        end
        CheckFields(channel.fields, path .. ".fields")
        CheckFields(channel.meta, path .. ".meta")
        if localIDs.channels[channel.id] then Reject(path, "duplicate channel id") end
        localIDs.channels[channel.id] = channel
    end
end

local driverKeys = {
    id = true, kind = true, reads = true, writes = true,
    invalidateOn = true,
    run = true, debtKeys = true,
}
local debtKeys = {
    key = true, desiredChannel = true, autoOweOnPublish = true,
    phaseOverrideChannel = true, autoOweOnPhase = true,
    eligibleForFrozenEpoch = true,
}

local function CheckDrivers(drivers, addonID, localIDs)
    local count = CheckArray(drivers, "drivers")
    for index = 1, count do
        local driver = drivers[index]
        local path = "drivers[" .. index .. "]"
        CheckKeys(driver, driverKeys, driverKeys, path)
        CheckOwnedID(driver.id, addonID, path .. ".id")
        if driver.kind ~= "consumer" and driver.kind ~= "reconciler" then
            Reject(path .. ".kind", "public addons may own consumers or reconcilers only")
        end
        CheckStringArray(driver.reads, path .. ".reads", true)
        CheckStringArray(driver.writes, path .. ".writes", true)
        CheckStringArray(driver.invalidateOn, path .. ".invalidateOn", true)
        if type(driver.run) ~= "function" then
            Reject(path .. ".run", "expected a function")
        end
        if localIDs.drivers[driver.id] then Reject(path, "duplicate driver id") end
        localIDs.drivers[driver.id] = driver
        local debtCount = CheckArray(driver.debtKeys, path .. ".debtKeys")
        for debtIndex = 1, debtCount do
            local debt = driver.debtKeys[debtIndex]
            local debtPath = path .. ".debtKeys[" .. debtIndex .. "]"
            CheckKeys(debt, debtKeys,
                { key = true, desiredChannel = true }, debtPath)
            CheckOwnedID(debt.key, addonID, debtPath .. ".key")
            CheckID(debt.desiredChannel, debtPath .. ".desiredChannel")
            if localIDs.debts[debt.key] then
                Reject(debtPath, "duplicate debt key")
            end
            localIDs.debts[debt.key] = true
            for _, key in ipairs({ "autoOweOnPublish", "eligibleForFrozenEpoch" }) do
                if debt[key] ~= nil and type(debt[key]) ~= "boolean" then
                    Reject(debtPath .. "." .. key, "expected boolean")
                end
            end
            if debt.phaseOverrideChannel ~= nil then
                CheckID(debt.phaseOverrideChannel,
                    debtPath .. ".phaseOverrideChannel")
            end
            if debt.autoOweOnPhase ~= nil
               and type(debt.autoOweOnPhase) ~= "string" then
                Reject(debtPath .. ".autoOweOnPhase", "expected phase string")
            end
        end
    end
end

local function CheckDriverLinks(localIDs)
    local views = {}
    for sectionID in pairs(localIDs.sections) do
        views["view." .. sectionID] = true
    end
    for driverID, driver in pairs(localIDs.drivers) do
        for _, writeID in ipairs(driver.writes) do
            local channel = localIDs.channels[writeID]
            if channel then
                if channel.writer ~= driverID then
                    Reject("drivers." .. driverID, "does not own " .. writeID)
                end
            else
                Reject("drivers." .. driverID, "unknown write source " .. writeID)
            end
        end
        for _, readID in ipairs(driver.reads) do
            if not coreSources[readID] and not localIDs.channels[readID]
               and not views[readID] then
                Reject("drivers." .. driverID, "unknown read source " .. readID)
            end
        end
        for _, debt in ipairs(driver.debtKeys) do
            if not coreSources[debt.desiredChannel]
               and not localIDs.channels[debt.desiredChannel] then
                Reject("drivers." .. driverID,
                    "unknown debt desired source " .. debt.desiredChannel)
            end
            if debt.phaseOverrideChannel
               and not coreSources[debt.phaseOverrideChannel]
               and not localIDs.channels[debt.phaseOverrideChannel] then
                Reject("drivers." .. driverID,
                    "unknown debt phase source " .. debt.phaseOverrideChannel)
            end
        end
    end
    for channelID, channel in pairs(localIDs.channels) do
        if not localIDs.drivers[channel.writer] then
            Reject("channels." .. channelID,
                "writer is not a registered driver")
        end
    end
end

local function CheckPredicateValue(leaf, value, path)
    CheckPlain(value, path .. ".equals")
    if leaf.type == "boolean" and type(value) ~= "boolean" then
        Reject(path .. ".equals", "does not match setting type")
    elseif leaf.type == "integer" then
        if type(value) ~= "number" or floor(value) ~= value then
            Reject(path .. ".equals", "does not match setting type")
        end
        if leaf.range and (value < leaf.range.min or value > leaf.range.max) then
            Reject(path .. ".equals", "outside setting range")
        end
    elseif leaf.type == "number" and type(value) ~= "number" then
        Reject(path .. ".equals", "does not match setting type")
    elseif leaf.type == "string" or leaf.type == "enum" or leaf.type == "key" then
        if type(value) ~= "string" then
            Reject(path .. ".equals", "does not match setting type")
        end
        if leaf.choices then
            local found = false
            for index = 1, #leaf.choices do
                if leaf.choices[index] == value then found = true break end
            end
            if not found then Reject(path .. ".equals", "outside setting choices") end
        end
    end
end

local function CheckDemand(demand, localIDs)
    CheckKeys(demand, { rules = true }, { rules = true }, "demand")
    local count = CheckArray(demand.rules, "demand.rules")
    local ruleIDs = {}
    for index = 1, count do
        local rule = demand.rules[index]
        local path = "demand.rules[" .. index .. "]"
        CheckKeys(rule,
            { id = true, when = true,
              armDrivers = true },
            { id = true, when = true,
              armDrivers = true }, path)
        CheckID(rule.id, path .. ".id")
        if ruleIDs[rule.id] then Reject(path, "duplicate rule id") end
        ruleIDs[rule.id] = true
        CheckKeys(rule.when,
            { venues = true, phases = true, settingsAll = true,
              },
            { venues = true, settingsAll = true }, path .. ".when")
        CheckStringArray(rule.when.venues, path .. ".when.venues", false)
        if rule.when.phases ~= nil then
            local phaseCount = CheckStringArray(
                rule.when.phases, path .. ".when.phases", false)
            local seenPhases = {}
            for phaseIndex = 1, phaseCount do
                local phase = rule.when.phases[phaseIndex]
                if phase ~= "entering" and phase ~= "running" then
                    Reject(path .. ".when.phases", "unsupported phase")
                end
                if seenPhases[phase] then
                    Reject(path .. ".when.phases", "duplicate phase")
                end
                seenPhases[phase] = true
            end
        end
        local predicateCount = CheckArray(rule.when.settingsAll,
            path .. ".when.settingsAll")
        for predicateIndex = 1, predicateCount do
            local predicate = rule.when.settingsAll[predicateIndex]
            local predicatePath = path .. ".when.settingsAll["
                .. predicateIndex .. "]"
            CheckKeys(predicate, { settingPath = true, equals = true },
                { settingPath = true, equals = true }, predicatePath)
            local leaf = localIDs.leaves[predicate.settingPath]
            if not leaf then
                Reject(predicatePath, "unknown setting path")
            end
            CheckPredicateValue(leaf, predicate.equals, predicatePath)
        end
        CheckStringArray(rule.armDrivers, path .. ".armDrivers", true)
        for _, driverID in ipairs(rule.armDrivers) do
            if not localIDs.drivers[driverID] then
                Reject(path, "unknown driver " .. driverID)
            end
        end

    end
end

local topKeys = {
    id = true, addonName = true, version = true, api = true, kind = true,
    conflicts = true, settings = true, tabs = true,
    channels = true, drivers = true, demand = true,
}

local function ValidateDescriptor(descriptor)
    CheckKeys(descriptor, topKeys, topKeys, "descriptor")
    CheckID(descriptor.id, "descriptor.id")
    if type(descriptor.addonName) ~= "string"
       or not descriptor.addonName:match("^Blitz") then
        Reject("descriptor.addonName", "expected a Blitz addon name")
    end
    if type(descriptor.version) ~= "string"
       or not descriptor.version:match("^%d+%.%d+%.%d+$") then
        Reject("descriptor.version", "expected semantic version x.y.z")
    end
    CheckKeys(descriptor.api,
        { major = true, minMinor = true, maxMinor = true },
        { major = true, minMinor = true }, "descriptor.api")
    if descriptor.api.major ~= BlitzBetaCore.API_MAJOR then
        Reject("descriptor.api.major", "incompatible API major")
    end
    if type(descriptor.api.minMinor) ~= "number"
       or floor(descriptor.api.minMinor) ~= descriptor.api.minMinor
       or descriptor.api.minMinor > BlitzBetaCore.API_MINOR then
        Reject("descriptor.api.minMinor", "Core minor is too old")
    end
    if descriptor.api.maxMinor ~= nil
       and (type(descriptor.api.maxMinor) ~= "number"
       or floor(descriptor.api.maxMinor) ~= descriptor.api.maxMinor
       or BlitzBetaCore.API_MINOR > descriptor.api.maxMinor) then
        Reject("descriptor.api.maxMinor", "Core minor is too new")
    end
    if descriptor.kind ~= "hostFeature" then
        Reject("descriptor.kind", "public addon kind must be hostFeature")
    end
    CheckStringArray(descriptor.conflicts, "descriptor.conflicts", true)

    local localIDs = {
        sections = {}, paths = {}, leaves = {}, channels = {}, drivers = {},
        debts = {}, tabs = {},
    }
    CheckSettings(descriptor.settings, descriptor.id, localIDs)
    CheckTabs(descriptor.tabs, descriptor.id, localIDs)
    CheckChannels(descriptor.channels, descriptor.id, localIDs)
    CheckDrivers(descriptor.drivers, descriptor.id, localIDs)
    CheckDriverLinks(localIDs)
    CheckDemand(descriptor.demand, localIDs)
    return localIDs
end

local function ClaimList(localIDs, settingsOwner)
    local list = {
        settingsOwners = { settingsOwner }, sections = {}, paths = {},
        channels = {}, drivers = {}, debts = {},
        tabs = {},
    }
    for kind in pairs(list) do
        if kind ~= "settingsOwners" then
            for id in pairs(localIDs[kind]) do
                list[kind][#list[kind] + 1] = id
            end
        end
    end
    return list
end

local function CheckClaims(claims)
    for kind, list in pairs(claims) do
        for _, id in ipairs(list) do
            if claimed[kind][id] then
                Reject("descriptor", "duplicate " .. kind .. " id " .. id)
            end
        end
    end
end

local function CommitClaims(claims, addonID)
    for kind, list in pairs(claims) do
        for _, id in ipairs(list) do claimed[kind][id] = addonID end
    end
end

local function BuildProbeRecords(candidate)
    local records = {
        registration = candidate.probe,
        drivers = {}, channels = {}, settings = {},
    }
    for driverID, driver in pairs(candidate.ids.drivers) do
        records.drivers[driverID] = {
            id = driverID,
            owner = candidate.descriptor.id,
            kind = driver.kind,
            frame = nil,
            runnerCell = { fn = driver.run },
            state = "REGISTERED",
            domainID = nil,
            successfulGeneration = 0,
        }
    end
    for channelID, channel in pairs(candidate.ids.channels) do
        records.channels[channelID] = {
            id = channelID,
            owner = channel.owner,
            writer = channel.writer,
            generation = 0,
            sessionEpoch = 0,
            count = 0,
            active = false,
        }
    end
    for sectionID in pairs(candidate.ids.sections) do
        records.settings[sectionID] = {
            sectionID = sectionID,
            generation = 0,
            activeViewGeneration = 0,
            resolveGeneration = 0,
        }
    end
    return records
end

local function CommitProbeRecords(records)
    local seam = BlitzBetaCore.ProbeSeam
    seam.registrations[records.registration.id] = records.registration
    for id, record in pairs(records.drivers) do seam.drivers[id] = record end
    for id, record in pairs(records.channels) do seam.channels[id] = record end
    for id, record in pairs(records.settings) do seam.settings[id] = record end
end

function private.RegisterCoreChannel(descriptor)
    CheckKeys(descriptor, channelKeys, channelKeys, "core channel")
    CheckID(descriptor.id, "core channel.id")
    CheckID(descriptor.owner, "core channel.owner")
    CheckID(descriptor.writer, "core channel.writer")
    if descriptor.id:sub(1, 5) ~= "core." or descriptor.owner ~= "core" then
        Reject("core channel", "must use the Core namespace and owner")
    end
    if not channelKeyTypes[descriptor.keyType] then
        Reject("core channel.keyType", "unsupported channel key type")
    end
    if private.coreChannels[descriptor.id] or claimed.channels[descriptor.id]
       or BlitzBetaCore.ProbeSeam.channels[descriptor.id] then
        Reject("core channel", "duplicate channel id " .. descriptor.id)
    end
    CheckFields(descriptor.fields, "core channel.fields")
    CheckFields(descriptor.meta, "core channel.meta")
    local copied = Clone(descriptor)
    private.coreChannels[copied.id] = copied
    private.channelDescriptors[copied.id] = copied
    BlitzBetaCore.ProbeSeam.channels[copied.id] = {
        id = copied.id,
        owner = copied.owner,
        writer = copied.writer,
        generation = 0,
        sessionEpoch = 0,
        count = 0,
        active = false,
    }
end

function private.RegisterCoreDriver(descriptor)
    CheckKeys(descriptor, driverKeys, driverKeys, "core driver")
    CheckID(descriptor.id, "core driver.id")
    if descriptor.id:sub(1, 5) ~= "core." then
        Reject("core driver.id", "must use the Core namespace")
    end
    if descriptor.kind ~= "tier0" and descriptor.kind ~= "consumer"
       and descriptor.kind ~= "reconciler"
       and descriptor.kind ~= "infrastructure" then
        Reject("core driver.kind", "invalid Core driver kind")
    end
    CheckStringArray(descriptor.reads, "core driver.reads", true)
    CheckStringArray(descriptor.writes, "core driver.writes", true)
    CheckStringArray(descriptor.invalidateOn, "core driver.invalidateOn", true)
    if type(descriptor.run) ~= "function" then
        Reject("core driver.run", "expected a function")
    end
    CheckArray(descriptor.debtKeys, "core driver.debtKeys")
    if private.coreDrivers[descriptor.id] or claimed.drivers[descriptor.id]
       or BlitzBetaCore.ProbeSeam.drivers[descriptor.id] then
        Reject("core driver", "duplicate driver id " .. descriptor.id)
    end
    local copied = Clone(descriptor)
    private.coreDrivers[copied.id] = copied
    BlitzBetaCore.ProbeSeam.drivers[copied.id] = {
        id = copied.id,
        owner = "core",
        kind = copied.kind,
        frame = nil,
        runnerCell = { fn = copied.run },
        state = "REGISTERED",
        domainID = nil,
        successfulGeneration = 0,
    }
    if private.RegisterCoreDebtDefinitions then
        private.RegisterCoreDebtDefinitions(copied)
    end
end

-- Core-owned capabilities use the same data-only demand spelling as feature
-- registrations. They are collected before ready and evaluated by core.plan;
-- no Start/Stop callback or predicate function can hide in the manifest.
function private.RegisterCoreDemandRule(rule)
    CheckKeys(rule, {
        id = true, when = true,
        armDrivers = true,
    }, {
        id = true, when = true,
        armDrivers = true,
    }, "core demand rule")
    CheckID(rule.id, "core demand rule.id")
    CheckKeys(rule.when, { venues = true, settingsAll = true },
        { venues = true, settingsAll = true }, "core demand rule.when")
    CheckStringArray(rule.when.venues,
        "core demand rule.when.venues", false)
    CheckArray(rule.when.settingsAll,
        "core demand rule.when.settingsAll")
    for index = 1, #rule.when.settingsAll do
        CheckKeys(rule.when.settingsAll[index], {
            settingPath = true, equals = true,
        }, {
            settingPath = true, equals = true,
        }, "core demand rule.when.settingsAll")
        if type(rule.when.settingsAll[index].settingPath) ~= "string" then
            Reject("core demand rule.when.settingsAll",
                "settingPath must be a string")
        end
    end
    CheckStringArray(rule.armDrivers,
        "core demand rule.armDrivers", true)
    for index = 1, #private.coreDemandRules do
        if private.coreDemandRules[index].id == rule.id then
            Reject("core demand rule.id", "duplicate id " .. rule.id)
        end
    end
    private.coreDemandRules[#private.coreDemandRules + 1] = Clone(rule)
end

function BlitzBetaCore:RegisterAddon(descriptor)
    if private.state ~= "CORE_COLLECTING" then
        Reject("descriptor", "registration unavailable while Core is "
            .. tostring(private.state))
    end
    ValidateDescriptor(descriptor)
    if candidateByID[descriptor.id] then
        Reject("descriptor.id", "duplicate addon id " .. descriptor.id)
    end
    -- Keep no caller-owned table in a committed candidate. Validate the
    -- private copy so stored indexes point only at copied data.
    local copied = Clone(descriptor)
    local localIDs = ValidateDescriptor(copied)
    local claims = ClaimList(localIDs, copied.settings.ownerID)
    CheckClaims(claims)

    local handle = setmetatable({}, handleMeta)
    local probe = {
        id = copied.id,
        state = "REGISTERED",
        reason = nil,
        handle = handle,
    }
    local candidate = {
        descriptor = copied,
        handle = handle,
        probe = probe,
        ids = localIDs,
        hostMainTabID = copied.id,
    }
    candidate.probes = BuildProbeRecords(candidate)
    handleState[handle] = { state = "REGISTERED", reason = nil }
    CommitClaims(claims, copied.id)
    candidates[#candidates + 1] = candidate
    candidateByID[copied.id] = candidate
    for channelID, channel in pairs(localIDs.channels) do
        private.channelDescriptors[channelID] = channel
    end
    if private.RegisterCandidateSettingLeaves then
        private.RegisterCandidateSettingLeaves(candidate)
    end
    if private.RegisterCandidateDebts then
        private.RegisterCandidateDebts(candidate)
    end
    CommitProbeRecords(candidate.probes)
    return handle
end

function private.GetRegistrationCandidate(handle)
    local state = handleState[handle]
    if not state then error("BlitzBetaCore: foreign RegistrationHandle", 2) end
    for index = 1, #candidates do
        if candidates[index].handle == handle then return candidates[index], state end
    end
    error("BlitzBetaCore: RegistrationHandle candidate missing", 2)
end

function BlitzBetaCore:InvalidateDriver(registrationHandle, driverID, ...)
    if self ~= BlitzBetaCore or not private.ready or type(driverID) ~= "string"
       or select("#",...)~=0 then
        error("BlitzBetaCore: invalid live driver invalidation", 2)
    end
    local candidate, state = private.GetRegistrationCandidate(registrationHandle)
    if not candidate.ids.drivers[driverID]
       or (state.state ~= "ACTIVE" and state.state ~= "READY_DORMANT") then
        error("BlitzBetaCore: foreign or unavailable driver invalidation", 2)
    end
    return private.WakeDriver(driverID)
end

function private.SetRegistrationState(candidate, state, reason)
    local handle = handleState[candidate.handle]
    if not handle then error("BlitzBetaCore: missing RegistrationHandle state", 2) end
    handle.state, handle.reason = state, reason
    candidate.probe.state, candidate.probe.reason = state, reason
end
