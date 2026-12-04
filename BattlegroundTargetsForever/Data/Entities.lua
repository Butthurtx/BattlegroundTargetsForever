-- Opaque per-domain, per-session entity identity. Public code can compare a
-- handle by identity, but cannot inspect, forge, serialize, or reuse it across
-- a session boundary.
local _, private = ...

local entityState = setmetatable({}, { __mode = "k" })
local entitiesByDomain = setmetatable({}, { __mode = "k" })
local entityMeta = { __metatable = false }
local nextSerial = 0

-- @hot
function private.InternEntity(domainID, sessionEpoch, fullName)
    if type(domainID) ~= "table" or type(sessionEpoch) ~= "number"
       or type(fullName) ~= "string" or fullName == "" then
        error("BlitzBetaCore: invalid entity evidence", 2)
    end
    local byEpoch = entitiesByDomain[domainID]
    if not byEpoch then
        byEpoch = {} -- @hot-allow(table): one intern map per newly observed domain
        entitiesByDomain[domainID] = byEpoch
    end
    local byName = byEpoch[sessionEpoch]
    if not byName then
        byName = {} -- @hot-allow(table): one intern map per new session epoch
        byEpoch[sessionEpoch] = byName
    end
    -- Source owners normalize shape before interning. The scoreboard already
    -- supplies its canonical Name or exact full name form, so copying/lowercasing
    -- it here would allocate on every stable scan for no identity gain.
    local normalizedName = fullName
    local handle = byName[normalizedName]
    if handle then return handle end

    nextSerial = nextSerial + 1
    handle = setmetatable({}, entityMeta) -- @hot-allow(table): one opaque handle per new entity/session
    byName[normalizedName] = handle
    entityState[handle] = { -- @hot-allow(table): private identity paired with the new handle
        domainID = domainID,
        sessionEpoch = sessionEpoch,
        serial = nextSerial,
        normalizedName = normalizedName,
    }
    return handle
end

-- @hot
function private.IsEntityFor(entityID, domainID, sessionEpoch)
    local state = entityState[entityID]
    return state ~= nil and state.domainID == domainID
        and state.sessionEpoch == sessionEpoch
end

-- Internal only. Later token/sink owners use this to reject stale or foreign
-- handles before touching a source or widget.
-- @hot
function private.GetEntityState(entityID)
    return entityState[entityID]
end

function private.RetireDomainEntities(domainID)
    local byEpoch = entitiesByDomain[domainID]
    if byEpoch then
        for _, byName in pairs(byEpoch) do
            for _, handle in pairs(byName) do entityState[handle] = nil end
        end
        entitiesByDomain[domainID] = nil
    end
end

-- @hot
function private.ValidateEntityChannel(channelID, value, driverID)
    if channelID ~= "core.scoreRoster" then return end
    if driverID ~= "core.scoreRoster"
       or type(value.rows) ~= "table"
       or type(value.count) ~= "number"
       or value.count % 1 ~= 0 or value.count < 0
       or value.count > private.channelDescriptors[channelID].capacity
       or value.validCount ~= value.count
       or type(value.sourceCount) ~= "number"
       or type(value.invalidCount) ~= "number"
       or value.sourceCount ~= value.validCount + value.invalidCount
       or type(value.sessionEpoch) ~= "number" then
        error("BlitzBetaCore: invalid score roster envelope", 2)
    end
    for index = 1, value.count do
        local row = value.rows[index]
        if type(row) ~= "table"
           or not private.IsEntityFor(
               row.entityID, value.domainID, value.sessionEpoch)
           or type(row.fullName) ~= "string" or row.fullName == ""
           or type(row.classToken) ~= "string" or row.classToken == ""
           or (row.side ~= "friendly" and row.side ~= "enemy")
           or type(row.presenceGeneration) ~= "number"
           or row.presenceGeneration % 1 ~= 0
           or row.talentSpec ~= nil or row.guid ~= nil or row.GUID ~= nil then
            error("BlitzBetaCore: invalid score roster row", 2)
        end
        for prior = 1, index - 1 do
            if value.rows[prior].entityID == row.entityID then
                error("BlitzBetaCore: duplicate score roster entity", 2)
            end
        end
    end
end
