-- Shared strings and the one localization boundary for every release package.
-- Two languages, on purpose:
--   the menus' (options, tooltips, dialogs, notices): the player's choice in
--     the language control (BlitzFramesTwoForeverLanguage), else the client's. Menu
--     copy passes through Locale:Resolve by its English source.
--   the match's (words drawn on bars and plates): always the client's, so the
--     game's own fonts, which draw every player name and secret value, draw
--     them too. Match copy passes through Locale:Get by key.
-- UI/Locales/<code>.lua (generated from Workshop/translations) hand over their
-- tables at load; once the addon's saved variables are in (its ADDON_LOADED),
-- the one or two languages in use are built and the rest are dropped.
-- English is the canonical source language; saved choices are never repaired.
local _, private = ...

local english = {
    WAITING_ENEMIES = "Waiting For Enemies To Join Scoreboard",
    WAITING_ALLIES = "Waiting For Allies To Join Scoreboard",
    DEAD = "DEAD",
    MINUTES = "%dm", HOURS = "%dh",
    ICON_GROW_LEFT = "Left", ICON_GROW_RIGHT = "Right",
    NAMEPLATE_RANGE = "Nameplate Range (%syd)", ABILITY_RANGE = "%s (%syd)",
}

-- The languages the control offers, in its order, each in its own name.
-- Battleground Targets Forever: English, German, French, Spanish and
-- Ukrainian. Ukrainian is a menu choice only (WoW has no Ukrainian client).
local LANGUAGES = {
    { code = "enUS", name = "English" }, { code = "deDE", name = "Deutsch" },
    { code = "frFR", name = "Français" }, { code = "esES", name = "Español" },
    { code = "ukUA", name = "Українська" },
}
local NAMES = {}
for _, language in ipairs(LANGUAGES) do NAMES[language.code] = language.name end
-- Every game client language: fonts still ask about the client's own code.
local CLIENT_CODES = { enUS=true, deDE=true, frFR=true, esES=true, esMX=true, itIT=true,
    ptBR=true, ruRU=true, koKR=true, zhCN=true, zhTW=true, ukUA=true }

-- The client's language as the copy's language: English (UK) and any client
-- without its own copy read English; Spanish (Mexico) reads Spanish; Russian
-- reads Ukrainian.
local CLIENT = GetLocale() == "enGB" and "enUS" or GetLocale()
CLIENT = ({ esMX = "esES", ruRU = "ukUA" })[CLIENT] or CLIENT
if not NAMES[CLIENT] then CLIENT = "enUS" end

local builders = {}
local menuCode
local sourceTranslations, menuKeyed, matchKeyed = {}, {}, {}
local Locale = {}
private.facade.Locale = Locale

-- Each UI/Locales file, at load: a function that builds its tables. Nothing is
-- built until the languages in use are known.
function Locale:Provide(code, builder)
    if self ~= Locale or not NAMES[code] or code == "enUS" or type(builder) ~= "function"
       or builders == nil or builders[code] then
        error("BlitzBetaCore Locale: invalid language file for " .. tostring(code), 2)
    end
    builders[code] = builder
end

local function Build(code)
    if code == "enUS" then return { menu = {}, keyed = {} } end
    local builder = builders[code]
    if not builder then error("BlitzBetaCore Locale: no language file for " .. code, 3) end
    local tables = builder()
    if type(tables) ~= "table" or type(tables.menu) ~= "table" or type(tables.keyed) ~= "table" then
        error("BlitzBetaCore Locale: the " .. code .. " file built no tables", 3)
    end
    for key in pairs(tables.keyed) do
        if not english[key] then error("BlitzBetaCore Locale: unknown key " .. tostring(key) .. " for " .. code, 3) end
    end
    return tables
end

-- The addon's ADDON_LOADED (Bootstrap.lua): its saved variables are in.
function private.SelectLanguage()
    if menuCode then error("BlitzBetaCore Locale: the language was already chosen", 2) end
    local saved = BlitzFramesTwoForeverLanguage
    if saved == "ruRU" then saved = "ukUA" end
    if saved ~= nil and not (type(saved)=="string" and NAMES[saved]
        and (saved == "enUS" or builders[saved])) then
        -- A choice of a language this addon no longer offers: follow the client.
        saved = nil
    end
    BlitzFramesTwoForeverLanguage = saved
    menuCode = saved or CLIENT
    local menuTables = Build(menuCode)
    local matchTables = CLIENT == menuCode and menuTables or Build(CLIENT)
    sourceTranslations, menuKeyed, matchKeyed = menuTables.menu, menuTables.keyed, matchTables.keyed
    builders = nil
end

local function Ready()
    if not menuCode then error("BlitzBetaCore Locale: used before the addon loaded its settings", 3) end
end

-- The menus' language (the choice, or the client's).
function Locale:Code()
    Ready()
    return menuCode
end

-- The saved choice: a language code, or nil for the game's language.
function Locale:Chosen()
    return BlitzFramesTwoForeverLanguage
end

-- The languages the control offers: { code, name } in order.
function Locale:Languages()
    return LANGUAGES
end

-- One canonical domain for callers that need an explicit language recipe.
-- This query is available cold; it does not select/build a language.
function Locale:IsSupported(code)
    assert(type(issecretvalue)=="function",
        "BlitzFramesTwo Beta: public language input checks are required")
    if issecretvalue(self) or self~=Locale or issecretvalue(code)
       or type(code)~="string" then
        error("BlitzFramesTwo Beta: language query requires public canonical input",2)
    end
    return NAMES[code]~=nil or CLIENT_CODES[code]==true
end

-- Saves a choice; it applies after a reload, when the menus are built again.
-- Choosing the client's own language clears the choice: the menus follow the
-- client again.
function Locale:Choose(code)
    if self ~= Locale or (code ~= nil and not NAMES[code]) then
        error("BlitzBetaCore Locale: no language " .. tostring(code), 2)
    end
    BlitzFramesTwoForeverLanguage = code ~= CLIENT and code or nil
end

-- Match copy by key, in the client's language.
function Locale:Get(key)
    if self ~= Locale or type(key) ~= "string" then
        error("BlitzBetaCore Locale: invalid lookup", 2)
    end
    Ready()
    local value = matchKeyed[key] or english[key]
    if not value then error("BlitzBetaCore Locale: unknown key " .. key, 2) end
    return value
end

-- A keyed string shown in the menus (the range note), in the menus' language.
function Locale:GetMenu(key)
    if self ~= Locale or type(key) ~= "string" then
        error("BlitzBetaCore Locale: invalid lookup", 2)
    end
    Ready()
    local value = menuKeyed[key] or english[key]
    if not value then error("BlitzBetaCore Locale: unknown key " .. key, 2) end
    return value
end

-- Menu copy by its English source, in the menus' language.
function Locale:Resolve(text)
    if self ~= Locale or type(text) ~= "string" then
        error("BlitzBetaCore Locale: invalid source string", 2)
    end
    Ready()
    return sourceTranslations[text] or text
end
