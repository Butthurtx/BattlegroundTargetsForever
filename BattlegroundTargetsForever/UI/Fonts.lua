local _, private = ...

local Media = {}
private.facade.Media = Media
local countdownFonts = {}
local countdownFontSerial = 0
-- Localised game text, including secret spec labels, uses the client's face.
-- Player names can use another alphabet: DescribeRuntimeFont selects their face.
local locale = GetLocale()
local localeFont = ({
    zhCN = "Fonts\\ARKai_T.ttf", zhTW = "Fonts\\bHEI00M.ttf",
    koKR = "Fonts\\2002.ttf", ruRU = "Fonts\\FRIZQT___CYR.ttf",
})[locale] or "Fonts\\FRIZQT__.TTF"

-- Cold, Core-owned choices; distinct keys preserve existing LSM selections.
-- Unmodified files and their distribution notices: Reference: Workshop A54.
local bundledRoot = "Interface\\AddOns\\BattlegroundTargetsForever\\Textures\\Fonts\\"
-- The house face: menus and titles (bundled; cleared for distribution).
local optima = bundledRoot .. "OptimaLTRegular.ttf"
local bundledNames = {
    "Blitz: Belagak", "Blitz: Resagnicto",
    "Blitz: Resagnicto Bold", "Blitz: Resagnicto Italic",
}
local bundledPaths = {
    ["Blitz: Belagak"] = bundledRoot .. "BelagakRegular-PVjgx.ttf",
    ["Blitz: Resagnicto"] = bundledRoot .. "Resagnicto-DGqR.ttf",
    ["Blitz: Resagnicto Bold"] = bundledRoot .. "Resagnictobold-A4pA.ttf",
    ["Blitz: Resagnicto Italic"] = bundledRoot .. "Resagnictoitalic-qBj5.ttf",
}

local function SharedMedia()
    if not LibStub then return nil end
    return LibStub("LibSharedMedia-3.0", true)
end

function private.FontSelectionAvailable()
    return locale == "enUS" or locale == "enGB"
end

-- The menus are drawn in the addon's own faces, in the menus' language (the
-- player's choice, UI/Locale.lua): the same look on every client, and a face
-- for every language on every client. Optima writes the Latin languages (their
-- accents and the middle dot: checked, 238 glyphs); Tenor Sans, in Optima's
-- spirit, writes Russian; Noto Sans KR/SC/TC write Korean and Chinese. All are
-- bundled with their licences (FONT-LICENSE-*.txt).
local LANGUAGE_FACES = {
    ruRU = bundledRoot .. "TenorSans-Regular.ttf",
    ukUA = bundledRoot .. "TenorSans-Regular.ttf",
    koKR = bundledRoot .. "NotoSansKR-Medium.ttf",
    zhCN = bundledRoot .. "NotoSansSC-Medium.ttf",
    zhTW = bundledRoot .. "NotoSansTC-Medium.ttf",
}
-- The face that writes a language (a code from Locale:Languages()).
function private.LanguageFace(code)
    return LANGUAGE_FACES[code] or optima
end

-- Two kinds of text (author, 2026-09-30). Our words (the menus' copy) are in
-- our face, in the menus' language. The game's words (anything the game hands
-- us, as on the bars and plates: ping names, profile names, macro bodies) are
-- in the game's font: only it surely writes the game's language (English menus
-- on a Russian client drew Cyrillic ping names in Optima: boxes). A line with
-- both (a profile name in one of our sentences) takes a face that writes both
-- languages: ours when it writes the game's alphabet, else ours for the game's
-- language when that writes the menus' alphabet. Korean with Chinese has no
-- such face; our words stay readable. Coverage: Workshop/translations/face-coverage.lua.
local SCRIPT_OF = { ruRU = "cyrillic", ukUA = "cyrillic", koKR = "hangul", zhCN = "han", zhTW = "han" }
local WRITES = {
    [optima] = { latin = true },
    [LANGUAGE_FACES.ruRU] = { latin = true, cyrillic = true },
    [LANGUAGE_FACES.koKR] = { latin = true, cyrillic = true, hangul = true },
    [LANGUAGE_FACES.zhCN] = { latin = true, cyrillic = true, han = true },
    [LANGUAGE_FACES.zhTW] = { latin = true, cyrillic = true, han = true },
}
local function BothFaceFor(menuCode)
    local menuFace = private.LanguageFace(menuCode)
    if WRITES[menuFace][SCRIPT_OF[locale] or "latin"] then return menuFace end
    local clientFace = private.LanguageFace(locale)
    if WRITES[clientFace][SCRIPT_OF[menuCode] or "latin"] then return clientFace end
    return menuFace
end

-- Pure desired recipes for the pending owned menu-font/fitting integration.
-- No native font or region state is evidence of the requested face.
local function MenuLanguage(code)
    assert(not issecretvalue(code) and type(code)=="string" and code~="",
        "BlitzFramesTwo Beta: UI font language must be public canonical data")
    local owner=private.facade.Locale
    assert(type(owner)=="table" and type(owner.IsSupported)=="function",
        "BlitzFramesTwo Beta: canonical UI language owner is required")
    local supported=owner:IsSupported(code)
    assert(not issecretvalue(supported) and type(supported)=="boolean",
        "BlitzFramesTwo Beta: canonical UI language result must be public boolean")
    assert(supported,"BlitzFramesTwo Beta: unsupported UI font language")
    return code
end
function private.DescribeMenuFont(kind,size,flags)
    assert(type(issecretvalue)=="function",
        "BlitzFramesTwo Beta: public UI font input checks are required")
    if issecretvalue(kind) or issecretvalue(size) or issecretvalue(flags)
       or (kind~="menu" and kind~="game" and kind~="mixed")
       or type(size)~="number" or size~=size or size<6 or size>96
       or type(flags)~="string" then
        error("BlitzFramesTwo Beta: explicit public UI font kind/size/flags required",2)
    end
    assert(not issecretvalue(locale) and type(locale)=="string",
        "BlitzFramesTwo Beta: public client font language is required")
    MenuLanguage(locale=="enGB" and "enUS" or locale)
    local face=localeFont
    if kind~="game" then
        local owner=private.facade.Locale
        assert(type(owner.Code)=="function",
            "BlitzFramesTwo Beta: canonical menu language owner is required")
        local menuCode=MenuLanguage(owner:Code())
        face=kind=="menu" and private.LanguageFace(menuCode) or BothFaceFor(menuCode)
    end
    return {kind=kind,face=face,size=size,flags=flags,required=true}
end

-- Cold item-change sink for barrel rows. Optional external media can be absent.
-- Required bundled samples get one shown-turn load completion, never another
-- face as a substitute. No font lookup on settled ticks.
function private.PaintMediaSample(label, kind, name, finalPaint, isCurrent)
    assert(type(isCurrent) == "function",
        "BlitzFramesTwo Beta: media sample ownership is required")
    if not isCurrent() then return false, "cancelled" end
    local isDefault = name == "default"
    local bundled = kind == "font" and bundledPaths[name]
    local path = bundled
    if not isDefault and not path then
        local media = SharedMedia()
        if not isCurrent() then return false, "cancelled" end
        path = media and media:Fetch(kind, name, true)
        if not isCurrent() then return false, "cancelled" end
    end
    local available = isDefault or type(path) == "string" and path ~= ""
    local size = isDefault and 21 or 18
    local function SetFace(face)
        if not isCurrent() then return false, "cancelled" end
        local ready = label:SetFont(face, size, "")
        if not isCurrent() then return false, "cancelled" end
        assert(type(ready) == "boolean",
            "BlitzFramesTwo Beta: FontString SetFont must return boolean readiness")
        return ready
    end
    local function Pending()
        label:SetText("")
        if not isCurrent() then return false, "cancelled" end
        return false, "pending"
    end
    if kind == "font" and not isDefault and available then
        local ready, status = SetFace(path)
        if status then return false, status end
        if not ready then
            if not finalPaint then return Pending() end
            if bundled then
                error("BlitzFramesTwo Beta: required bundled font unavailable: " .. name, 2)
            end
            available = false
        end
    end
    if kind ~= "font" or isDefault or not available then
        -- Default is our localized caption; diagnostics mix our words with
        -- media names. Neither caption certifies a refused selected face.
        local captionFace = private.DescribeMenuFont(isDefault and "menu" or "mixed", size, "").face
        local ready, status = SetFace(captionFace)
        if status then return false, status end
        if not ready then
            if not finalPaint then return Pending() end
            error("BlitzFramesTwo Beta: required media label font unavailable: " .. captionFace, 2)
        end
    end
    local Locale = private.facade.Locale
    local shown = isDefault and Locale:Resolve("Default") or name
    if not isCurrent() then return false, "cancelled" end
    local text = shown
    if not available then
        local format = Locale:Resolve("%s  (unavailable)")
        if not isCurrent() then return false, "cancelled" end
        text = string.format(format, shown)
    end
    label:SetText(text)
    if not isCurrent() then return false, "cancelled" end
    return available
end

-- Restore 1.xx's name-aware Blizzard faces. Custom media is safe only for
-- ASCII: accented Latin names also need the known western face, not a guess at
-- the glyph coverage of an arbitrary font.
-- These are already-readable identity names, never secret spec/aura text. WoW
-- Lua has no UTF-8 library; decode only the BMP scripts these faces support.
local function NameFace(name)
    if not name:find("[\128-\255]") then return localeFont, true end
    local cyrillic, han = false, false
    local index, length = 1, #name
    while index <= length do
        local byte = name:byte(index)
        local code, width
        if byte < 0x80 then
            code, width = byte, 1
        elseif byte < 0xE0 then
            code, width = (byte - 0xC0) * 0x40 + name:byte(index + 1) - 0x80, 2
        elseif byte < 0xF0 then
            code = ((byte - 0xE0) * 0x40 + name:byte(index + 1) - 0x80) * 0x40
                + name:byte(index + 2) - 0x80
            width = 3
        else
            width = 4
        end
        if code then
            if code >= 0x1100 and code <= 0x11FF
               or code >= 0x3130 and code <= 0x318F
               or code >= 0xA960 and code <= 0xA97F
               or code >= 0xAC00 and code <= 0xD7FF then
                return "Fonts\\2002.ttf"
            elseif code >= 0x2E80 and code <= 0x9FFF
               or code >= 0xF900 and code <= 0xFAFF then
                han = true
            elseif code >= 0x0400 and code <= 0x052F
               or code >= 0x1C80 and code <= 0x1C8F
               or code >= 0x2DE0 and code <= 0x2DFF
               or code >= 0xA640 and code <= 0xA69F then
                cyrillic = true
            end
        end
        index = index + width
    end
    if han then
        return locale == "zhTW" and "Fonts\\bHEI00M.ttf" or "Fonts\\ARKai_T.ttf"
    end
    if cyrillic then return "Fonts\\FRIZQT___CYR.ttf" end
    return "Fonts\\FRIZQT__.TTF"
end

-- Pure runtime policy; provider availability belongs to the runtime owner.
-- A missing selected external face must never become a client-font recipe.
function private.DescribeRuntimeFont(requested, name)
    assert(type(issecretvalue) == "function",
        "BlitzFramesTwo Beta: native public font input checks are required")
    if issecretvalue(requested) or issecretvalue(name)
       or type(requested) ~= "string" or requested == ""
       or name ~= nil and type(name) ~= "string" then
        error("BlitzFramesTwo Beta: runtime font policy requires public explicit input", 2)
    end
    if name ~= nil then
        local face, ascii = NameFace(name)
        if not ascii then return face, true, nil end
    end
    if not private.FontSelectionAvailable() or requested == "default" then
        return localeFont, true, nil
    end
    local bundled = bundledPaths[requested]
    if bundled then return bundled, true, nil end
    return nil, false, requested
end

-- The fixed Latin wordmark owns only its host's readiness. Home animates
-- the label's alpha independently; the existing alpha is never sampled.
function private.CreateUIWordmark(parent,size)
    assert(type(issecretvalue)=="function" and not issecretvalue(parent)
        and (type(parent)=="table" or type(parent)=="userdata")
        and not issecretvalue(size) and type(size)=="number" and size==size
        and size>=6 and size<=96,"BlitzFramesTwo Beta: invalid wordmark parent/size")
    local requests=assert(private.FontRequests,"BlitzFramesTwo Beta: wordmark font owner is required")
    local ui=private.facade.UI
    assert(type(private.IsUIPageActive)=="function" and type(ui)=="table"
        and type(ui.OnDeactivate)=="function","BlitzFramesTwo Beta: wordmark UI lifetime is required")
    local gate,logo,life,intent
    local preparing=true
    local function Active()
        local active=private.IsUIPageActive(parent)
        assert(not issecretvalue(active) and type(active)=="boolean",
            "BlitzFramesTwo Beta: wordmark visibility must be public")
        return active
    end
    local function Current(record)
        if preparing or life~=record or intent~=record.intent then return false end
        return Active() and life==record and intent==record.intent
    end
    local function CancelLife()
        local previous=life
        life=nil
        if previous then requests:Retire(previous.owner) end
    end
    local function Retire()
        intent=nil
        CancelLife()
    end
    local function Guard(operation,callback)
        local result = callback()

        return result
    end
    local function Alpha(record,ready)
        if not Current(record) then return false end
        local alpha=ready and 1 or 0
        if record.alpha==alpha then return true end
        record.alpha=nil
        local setter=gate.SetAlpha
        if not Current(record) then return false end
        assert(type(setter)=="function","BlitzFramesTwo Beta: wordmark alpha sink is required")
        setter(gate,alpha)
        if not Current(record) then return false end
        record.alpha=alpha
        return true
    end
    local function Start()
        if preparing then return false end
        local operation={}
        intent=operation
        return Guard(operation,function()
            CancelLife()
            if not Active() or intent~=operation then return false end
            local record={intent=operation}
            record.owner=requests:NewOwner(function()return Current(record)end,function(_,ready)
                Guard(operation,function()return Alpha(record,ready)end)
            end)
            life=record
            if not Alpha(record,false) then return false end
            gate:Show()
            if not Current(record) then return false end
            local ready=requests:Bind(record.owner,logo,optima,size,"",true)
            if not Current(record) then return false end
            return Alpha(record,ready) and ready
        end)
    end
    do (function()
        gate=CreateFrame("Frame",nil,parent)
        gate:SetAlpha(0) gate:SetAllPoints(parent)
        gate:EnableMouse(false) gate:SetClipsChildren(false)
        -- This template initializes the native text sink, never a visible
        -- substitute for the required Optima face behind the closed gate.
        logo=gate:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        logo:SetText("|cfff3f1ebBattleground |r|cfff0ad55Targets|r|cfff3f1eb Forever|r")
        logo:SetTextColor(1,1,1,1)
        logo:SetShadowColor(0,0,0,0) logo:SetShadowOffset(0,0)
        logo:SetWordWrap(false)
        ui:OnDeactivate(parent,Retire)
        parent:HookScript("OnShow",Start)
    end)() end

    preparing=false
    Start()
    return logo
end

local function ListMedia(kind, current)
    local result = { "default" }
    local seen = { default = true }
    local media = SharedMedia()
    local names = media and media:List(kind)
    if type(names) == "table" then
        for index = 1, #names do
            local name = names[index]
            if type(name) == "string" and not seen[name] then
                result[#result + 1] = name
                seen[name] = true
            end
        end
    end
    if kind == "font" then
        for index = 1, #bundledNames do
            local name = bundledNames[index]
            if not seen[name] then
                result[#result + 1] = name
                seen[name] = true
            end
        end
    end
    if type(current) == "string" and not seen[current] then
        result[#result + 1] = current
    end
    return result
end

function Media:ListFonts(current)
    if self ~= Media or (current ~= nil and type(current) ~= "string") then
        error("BlitzBetaCore: invalid font media list", 2)
    end
    -- Non-English clients intentionally expose only the glyph-safe default.
    if locale ~= "enUS" and locale ~= "enGB" then return { "default" } end
    return ListMedia("font", current)
end

function Media:ListStatusBars(current)
    if self ~= Media or (current ~= nil and type(current) ~= "string") then
        error("BlitzBetaCore: invalid status-bar media list", 2)
    end
    return ListMedia("statusbar", current)
end

local function BuiltinFont(size, plain)
    assert(type(issecretvalue)=="function",
        "BlitzFramesTwo Beta: native public countdown-font input checks are required")
    if issecretvalue(size) or issecretvalue(plain)
       or type(size) ~= "number" or size % 1 ~= 0
       or size < 6 or size > 32 or (plain ~= nil and type(plain) ~= "boolean") then
        error("BlitzBetaCore: invalid countdown font request", 2)
    end
    local requested = plain and "plain" or "default" -- Never use the bar-label face.
    local family = countdownFonts[requested]
    if not family then
        family = {}
        countdownFonts[requested] = family
    end
    local record = family[size]
    if record then return record end
    assert(type(CreateFont)=="function",
        "BlitzFramesTwo Beta: native countdown Font creation is required")
    countdownFontSerial = countdownFontSerial + 1
    local name = "BlitzBetaCoreCountdown" .. countdownFontSerial
    local font = CreateFont(name)
    assert(not issecretvalue(font) and (type(font)=="table" or type(font)=="userdata")
        and type(font.SetFont)=="function",
        "BlitzFramesTwo Beta: native countdown Font:SetFont is required")
    local face, flags = localeFont, plain and "" or "OUTLINE"
    -- Font:SetFont is void; FontString:SetFont has the boolean result.
    -- Native asset/height errors propagate before publishing this name.
    font:SetFont(face, size, flags)
    -- A failed named Font may remain registered. This receipt records a
    -- completed setter call, without inferring glyph readiness from a return.
    record = { name = name, font = font }
    family[size] = record
    return record
end

function Media:GetCountdownFontName(size, plain)
    assert(not issecretvalue(self) and self == Media,
        "BlitzFramesTwo Beta: countdown font owner is required")
    return BuiltinFont(size, plain).name
end

-- These regions have one font owner from construction onward. Never use a
-- direct SetFont on them: that local override survives SetFontObject. Native
-- text, duration, color and alpha writers retain their separate authority.
function Media:ApplyBuiltinFont(fontString, size, plain)
    assert(not issecretvalue(self) and self == Media
        and not issecretvalue(fontString)
        and (type(fontString)=="table" or type(fontString)=="userdata")
        and not issecretvalue(plain) and type(plain)=="boolean",
        "BlitzFramesTwo Beta: explicit builtin font sink/appearance required")
    assert(type(fontString.SetFontObject)=="function",
        "BlitzFramesTwo Beta: native FontString:SetFontObject is required")
    fontString:SetFontObject(BuiltinFont(size, plain).font)
end