-- Keyed latest-desired debt. Records contain only owner/source/generation and
-- live domain identity; no closure, frame, payload, or settings view enters it.
local _, private = ...

local definitionsBySource = {}
local definitionsByPhase = {}
local definitionByKey = {}
local board = {}
local debtState = setmetatable({}, { __mode = "k" })
local debtBoardByView = setmetatable({}, { __mode = "k" })
private.debtBoard = board

local function LiveOnly(...)
    assert(select("#",...)==0,"BlitzBetaCore: debt/publication ownership is live-only")
end

local function ImmutableDebtError()
    error("BlitzBetaCore: immutable DebtView", 2)
end

local function RegisterDefinition(ownerID, definition)
    if definitionByKey[definition.key] then
        error("BlitzBetaCore: duplicate debt key " .. definition.key, 2)
    end
    local normalized = {
        key = definition.key,
        ownerID = ownerID,
        desiredChannel = definition.desiredChannel,
        autoOweOnPublish = definition.autoOweOnPublish == true,
        phaseOverrideChannel = definition.phaseOverrideChannel,
        autoOweOnPhase = definition.autoOweOnPhase,
        eligibleForFrozenEpoch = definition.eligibleForFrozenEpoch == true,
    }
    definitionByKey[normalized.key] = normalized
    if normalized.autoOweOnPublish then
        local list = definitionsBySource[normalized.desiredChannel]
        if not list then list = {}; definitionsBySource[normalized.desiredChannel] = list end
        list[#list + 1] = normalized
    end
    if normalized.autoOweOnPhase then
        local list = definitionsByPhase[normalized.autoOweOnPhase]
        if not list then
            list = {}
            definitionsByPhase[normalized.autoOweOnPhase] = list
        end
        list[#list + 1] = normalized
    end
end

function private.RegisterCandidateDebts(candidate)
    for driverID, driver in pairs(candidate.ids.drivers) do
        for index = 1, #driver.debtKeys do
            RegisterDefinition(driverID, driver.debtKeys[index])
        end
    end
end

function private.RegisterCoreDebtDefinitions(driver)
    for index = 1, #driver.debtKeys do
        RegisterDefinition(driver.id, driver.debtKeys[index])
    end
end

-- @hot
local function NewDebtView(
    definition, generation, session, ownerBoard, desiredChannel)
    local backing = { -- @hot-allow(table): one immutable debt record per changed desired generation
        key = definition.key,
        ownerID = definition.ownerID,
        desiredChannel = desiredChannel or definition.desiredChannel,
        desiredGeneration = generation,
        domainID = session and session.domainID,
        sessionEpoch = session and session.sessionEpoch or 0,
    }
    local view = setmetatable({}, { -- @hot-allow(table): proxy/metatable allocated with the changed debt record
        __index = backing,
        __newindex = ImmutableDebtError,
        __metatable = false,
    })
    debtState[view] = backing
    debtBoardByView[view] = ownerBoard
    return view
end

local function WakeDefinition(definition)
    if private.lockdownView and not private.lockdownView.locked then
        private.WakeDriver(definition.ownerID)
    end
end

-- @hot
function private.AutoOweForPublication(channelID, generation, ...)
    LiveOnly(...)
    local definitions = definitionsBySource[channelID]
    if not definitions then return end
    local ownerBoard = board
    local session = private.environmentSession
    for index = 1, #definitions do
        local definition = definitions[index]
        local prior = ownerBoard[definition.key]
        if prior and prior.desiredChannel == channelID
           and prior.desiredGeneration > generation then
            error("BlitzBetaCore: stale debt generation", 2)
        end
        if not prior or prior.desiredGeneration ~= generation
           or prior.desiredChannel ~= channelID then
            ownerBoard[definition.key] = NewDebtView(
                definition, generation, session, ownerBoard)
        end
        WakeDefinition(definition)
    end
end

-- @hot
function private.AutoOweForPhase(
    channelID, phase, generation, ...)
    LiveOnly(...)
    local definitions = definitionsByPhase[phase]
    if not definitions then return end
    local ownerBoard = board
    local session = private.environmentSession
    for index = 1, #definitions do
        local definition = definitions[index]
        local source = definition.phaseOverrideChannel
            or definition.desiredChannel
        if source == channelID then
            -- A phase override deliberately replaces ordinary debt even though
            -- the two source generations are unrelated counters.
            ownerBoard[definition.key] = NewDebtView(
                definition, generation, session, ownerBoard, channelID)
        end
    end
    for index = 1, #definitions do
        local definition = definitions[index]
        local source = definition.phaseOverrideChannel
            or definition.desiredChannel
        if source == channelID then WakeDefinition(definition) end
    end
end

function private.OweDeclaredDebt(
    key, desiredChannel, generation, ...)
    LiveOnly(...)
    local definition = definitionByKey[key]
    local session = private.environmentSession
    if not definition or definition.desiredChannel ~= desiredChannel
       or type(generation) ~= "number" then
        error("BlitzBetaCore: invalid declared debt request", 2)
    end
    local ownerBoard = board
    local prior = ownerBoard[key]
    if prior and prior.desiredChannel == desiredChannel
       and prior.desiredGeneration > generation then
        error("BlitzBetaCore: stale declared debt request", 2)
    end
    if not prior or prior.desiredChannel ~= desiredChannel
       or prior.desiredGeneration ~= generation then
        ownerBoard[key] = NewDebtView(
            definition, generation, session, ownerBoard, desiredChannel)
    end
    WakeDefinition(definition)
end

-- @hot
function private.GetDebtForOwner(ownerID, key, ...)
    LiveOnly(...)
    local definition = definitionByKey[key]
    if not definition or definition.ownerID ~= ownerID then
        error("BlitzBetaCore: foreign or undeclared debt key", 3)
    end
    return board[key]
end

-- @hot
function private.StageDebtResolution(runtime, debtView)
    local state = debtState[debtView]
    local ownerBoard = debtBoardByView[debtView]
    if not state or state.ownerID ~= runtime.descriptor.id
       or ownerBoard ~= board
       or ownerBoard[state.key] ~= debtView then
        error("BlitzBetaCore: stale or foreign DebtView", 3)
    end
    runtime.resolvedDebtCount = runtime.resolvedDebtCount + 1
    runtime.resolvedDebts[runtime.resolvedDebtCount] = debtView
end

-- @hot
function private.ResetDebtResolutions(runtime)
    local count = runtime.resolvedDebtCount or 0
    for index = 1, count do runtime.resolvedDebts[index] = nil end
    runtime.resolvedDebtCount = 0
end

-- @hot
function private.CommitDebtResolutions(runtime)
    local count = runtime.resolvedDebtCount or 0
    for index = 1, count do
        local view = runtime.resolvedDebts[index]
        local state = debtState[view]
        local ownerBoard = debtBoardByView[view]
        if ownerBoard ~= board
           or ownerBoard[state.key] ~= view then
            error("BlitzBetaCore: DebtView replaced before commit", 2)
        end
        ownerBoard[state.key] = nil
        runtime.resolvedDebts[index] = nil
        if private.OnLiveDebtResolved then
            private.OnLiveDebtResolved(state.key)
        end
    end
    runtime.resolvedDebtCount = 0
end

-- @hot
function private.WakeDebtOwners(...)
    LiveOnly(...)
    for _, view in pairs(board) do
        local definition = definitionByKey[view.key]
        if definition then private.WakeDriver(view.ownerID) end
    end
end

function private.HasFrozenDebts(...)
    LiveOnly(...)
    for _, view in pairs(board) do
        if view.desiredChannel == "core.session" then return true end
    end
    return false
end

function private.IsFrozenDebtOwner(ownerID, ...)
    LiveOnly(...)
    for _, view in pairs(board) do
        local definition = definitionByKey[view.key]
        if view.ownerID == ownerID and view.desiredChannel == "core.session"
           and definition then
            return true
        end
    end
    return false
end

local opaqueFieldTypes = {
    DomainID = true, EntityID = true, TokenID = true,
}

local function ValidDeclaredField(value, fieldType)
    if fieldType == "integer" then
        return type(value) == "number" and value == value
            and value ~= math.huge and value ~= -math.huge
            and value % 1 == 0
    end
    if fieldType == "number" then
        return type(value) == "number" and value == value
            and value ~= math.huge and value ~= -math.huge
    end
    if fieldType == "string" or fieldType == "boolean" then
        return type(value) == fieldType
    end
    if opaqueFieldTypes[fieldType] then return type(value) == "table" end
    return false
end

local function ValidateDeclaredShape(descriptor, channelID, value)
    local rows = value.rows
    local count
    if rows ~= nil then
        count = value.count
        if type(rows) ~= "table" or type(count) ~= "number"
           or count % 1 ~= 0 or count < 0 or count > descriptor.capacity then
            error("BlitzBetaCore: invalid declared channel envelope "
                .. channelID, 3) -- @hot-allow(concat): invariant failure only
        end
    else
        count = 1
        if descriptor.capacity > 1 then
            error("BlitzBetaCore: missing declared channel rows "
                .. channelID, 3) -- @hot-allow(concat): invariant failure only
        end
    end
    for index = 1, count do
        local row = rows and rows[index] or value
        if type(row) ~= "table" then
            error("BlitzBetaCore: missing declared channel row "
                .. channelID, 3) -- @hot-allow(concat): invariant failure only
        end
        for fieldIndex = 1, #descriptor.fields do
            local field = descriptor.fields[fieldIndex]
            local fieldValue = row[field.name]
            if (fieldValue == nil and field.required)
               or (fieldValue ~= nil
                   and not ValidDeclaredField(fieldValue, field.type)) then
                error("BlitzBetaCore: invalid declared channel field "
                    .. channelID .. "." .. field.name, 3) -- @hot-allow(concat): invariant failure only
            end
        end
    end
    for metaIndex = 1, #descriptor.meta do
        local field = descriptor.meta[metaIndex]
        local fieldValue = value[field.name]
        if (fieldValue == nil and field.required)
           or (fieldValue ~= nil
               and not ValidDeclaredField(fieldValue, field.type)) then
            error("BlitzBetaCore: invalid declared channel metadata "
                .. channelID .. "." .. field.name, 3) -- @hot-allow(concat): invariant failure only
        end
    end
end

-- @hot
function private.ValidateChannelWriter(driverID, channelID, value, ...)
    LiveOnly(...)
    local descriptor = private.channelDescriptors[channelID]
    if not descriptor or descriptor.writer ~= driverID then
        error("BlitzBetaCore: invalid channel writer for " .. channelID, 3) -- @hot-allow(concat): invariant failure only
    end
    if type(value) ~= "table" then
        error("BlitzBetaCore: channel publication must be a table", 3)
    end
    ValidateDeclaredShape(descriptor, channelID, value)
    if private.ValidateEntityChannel then
        private.ValidateEntityChannel(
            channelID, value, driverID)
    end
    if private.ValidateTokenChannel then
        private.ValidateTokenChannel(
            channelID, value, driverID)
    end
    if private.ValidatePlateChannel then
        private.ValidatePlateChannel(channelID, value, driverID)
    end
    if private.ValidateVitalsChannel then
        private.ValidateVitalsChannel(
            channelID, value, driverID)
    end
    if private.ValidatePowerChannel then
        private.ValidatePowerChannel(
            channelID, value, driverID)
    end
    if private.ValidateEntityStatusChannel then
        private.ValidateEntityStatusChannel(
            channelID, value, driverID)
    end
    if private.ValidateGroupRosterChannel then
        private.ValidateGroupRosterChannel(
            channelID, value, driverID)
    end
    if private.ValidateArenaRosterChannel then
        private.ValidateArenaRosterChannel(
            channelID, value, driverID)
    end
    if private.ValidateCastsChannel then
        private.ValidateCastsChannel(
            channelID, value, driverID)
    end
    if private.ValidateBGChatChannel then
        private.ValidateBGChatChannel(
            channelID, value, driverID)
    end
    if private.ValidateLoCChannel then
        private.ValidateLoCChannel(
            channelID, value, driverID)
    end
    if private.ValidateDRBGChannel then
        private.ValidateDRBGChannel(
            channelID, value, driverID)
    end
end
