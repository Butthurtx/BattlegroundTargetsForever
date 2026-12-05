local _, core = ...
local UI = core.facade.UI
local OWNER = "raidframes"
local function Path(page,path)
    if page._raidVenue=="dueling" then return (path:gsub("^raidframes%.","raidframes.duel.")) end
    return page._raidVenue=="epicBattleground" and path:gsub("^raidframes%.","raidframes.epic.") or path
end

local function Header(page,x,y,title,path,enableParent)
    UI:Condition(page,nil)
    page._requiresModule=nil
    UI:At(page,x,y,390)
    local label=UI:Header(page,title)
    label:SetWidth(300) label:SetWordWrap(false)
    local band=label._headerBand
    if band and band.rule then
        band.rule:ClearAllPoints() band.rule:SetPoint("TOPLEFT",0,-32)
    end
    UI:At(page,x,y+3,390)
    local toggle=UI:Checkbox(page,"",OWNER,path,enableParent,true)
    toggle._optionRegions[1]:Hide() toggle._optionRegions={label} toggle._headerBand=band
    page._requiresModule=OWNER
    return toggle
end

local function Global(page)
    core.BuildUIRaidFramesPreview(page)
    local PREFIX=Path(page,"raidframes.auras.")
    UI:Condition(page, nil)
    page._requiresModule=OWNER
    local frameX, styleX = 36, 1394
    UI:At(page, styleX, -90, 390)
    UI:Header(page, "Global Icon Settings")
    UI:At(page, styleX, -148, 390)
    UI:Slider(page, "Icon Padding", OWNER, PREFIX .. "padding", 0, 20, 1)
    UI:At(page, styleX, -218, 390)
    UI:Slider(page, "Cooldown Swipe Alpha", OWNER, PREFIX .. "swipeAlpha", 0, 1, .05)
    UI:At(page, styleX, -288, 390)
    local choice = UI:Choice(page, "Countdown Type", OWNER, PREFIX .. "countdownMode",
        {"new", "legacy"}, {"New", "Legacy"})
    UI:Help(choice, "Countdown Type", "New: show numbers only in the final 5 seconds. Legacy: show numbers throughout the duration.")
    -- Battleground Targets Forever: raid bar/background textures and shadow.
    if core.CreateMediaPicker then
        page._requiresModule=nil
        local _,_,_,_,choiceY=choice:GetPoint(1)
        local headerY=(choiceY or -288)-choice:GetHeight()-34
        UI:At(page, styleX, headerY, 390)
        local appearance=UI:Header(page, "Bar Appearance")
        local pickers={
            core.CreateMediaPicker(page, appearance, "font", "core.shared.media.raidFont"),
            core.CreateMediaPicker(page, appearance, "statusbar", "core.shared.media.raidTexture"),
            core.CreateMediaPicker(page, appearance, "statusbar", "core.shared.media.raidBackground", "Background Texture: %s"),
        }
        local y=headerY-58
        for _,picker in ipairs(pickers) do
            picker:ClearAllPoints()
            picker:SetPoint("TOPLEFT", page, "TOPLEFT", styleX, y)
            y=y-picker:GetHeight()-18
        end
        UI:At(page, styleX, y+6, 390)
        local shadow=UI:Checkbox(page, "Frame Shadow", "core", "core.shared.raidShadow")
        UI:Help(shadow, "Frame Shadow", "Shows the soft dark shadow behind each raid frame.")
        local dim={appearance}
        if appearance._headerBand then dim[#dim+1]=appearance._headerBand end
        for _,control in ipairs(page._optionControls or {}) do
            local _,_,_,x=control:GetPoint(1)
            if x and x>=1370 then
                dim[#dim+1]=control
                if control._headerBand then dim[#dim+1]=control._headerBand end
                for _,region in ipairs(control._optionRegions or {}) do dim[#dim+1]=region end
            end
        end
        for _,picker in ipairs(pickers) do
            dim[#dim+1]=picker
            if picker._headerBand then dim[#dim+1]=picker._headerBand end
        end
        for _,picker in ipairs(pickers) do
            picker.dimRegions=dim
            picker._disabledAlpha=0.10
        end
        page._requiresModule=OWNER
    end
    page._raidEnabled=Header(page,frameX,-90,"Custom Raid Frames",Path(page,"raidframes.common.enabled"))
    -- Shared across venue pages, and editable before custom frames are enabled.
    page._requiresModule=nil
    -- Performance Mode removed: Blizzard frames are now faded, never parked.
    page._requiresModule=OWNER
    UI:Condition(page,{{path=Path(page,"raidframes.common.enabled"),equals=true}})
    UI:At(page, frameX, -148, 390)
    UI:Choice(page, "Role Icons", OWNER, Path(page,"raidframes.common.showRoleIcons"),
        {"none", "small", "large"}, {"None", "Small", "Large"})
    UI:At(page, frameX, -213, 390)
    local spec=UI:Checkbox(page, "Show Spec Instead of Role", OWNER, Path(page,"raidframes.common.showSpecIcons"))
    UI:Help(spec,"Spec Icons","Show each ally's talent spec icon in place of the role icon once it is known (read out of combat by inspecting). Enemies can't be inspected on Forever.")
    UI:At(page, frameX, -278, 390)
    UI:Choice(page, "Power Bars", OWNER, Path(page,"raidframes.common.powerMode"),
        {"none", "healer", "all"}, {"None", "Healer Only", "All"})
    UI:Condition(page,nil) page._requiresModule=nil
end

UI:RegisterConstructor("raidframes", "raidframes.ui.global", Global)
local function AuraGroup(page,x,y,key,title)
    local path=Path(page,"raidframes.auras."..key..".")
    Header(page,x,y,title,path.."enabled")
    UI:Condition(page,{{path=path.."enabled",equals=true}})
    UI:At(page,x,y-58,180)
    UI:Slider(page,"Icon Size",OWNER,path.."iconSize",12,64,2)
    if key~="healing" then
        UI:At(page,x+210,y-58,180)
        UI:Slider(page,"Countdown Size",OWNER,path.."countdownSize",6,32,1)
    end
    UI:At(page,x,y-118,390)
    UI:Choice(page,"Art Style",OWNER,path.."artStyle",{"square","circle"},{"Square","Circle"})
    UI:At(page,x,y-158,390)
    local cooldown=key=="offensive" or key=="defensive"
    UI:Choice(page,"Border Style",OWNER,path.."borderStyle",
        {"none","solid","closeHalo"},{"None","Solid","Glow"})
    if cooldown then
        UI:Condition(page,{{path=path.."enabled",equals=true},
            {path=path.."borderStyle",notEquals="none"}})
    end
    UI:At(page,x+188,y-159,122)
    UI:Colour(page,"Colour",OWNER,path.."colour",122)
    if cooldown then UI:Condition(page,{{path=path.."enabled",equals=true}}) end
    UI:At(page,x,y-201,390)
    UI:Slider(page,"X Offset",OWNER,path.."offsetX",-200,200,2)
    UI:At(page,x,y-257,390)
    UI:Slider(page,"Y Offset",OWNER,path.."offsetY",-200,200,2)
end

local function Debuffs(page,x,y)
    local path=Path(page,"raidframes.auras.debuffs.")
    local tiers={
        {title="Normal Debuffs",size="iconSize",shape="artStyle",enabled="normalEnabled",filter=true},
        {title="Important Debuffs",size="importantIconSize",shape="importantArtStyle",enabled="importantEnabled"},
        {title="Crowd Control Debuffs",size="bigIconSize",countdown="bigCountdownSize",shape="bigArtStyle",enabled="ccEnabled"},
    }
    local top,last=y,nil
    for _,tier in ipairs(tiers) do
        local toggle=Header(page,x,top,tier.title,path..tier.enabled,path.."enabled")
        UI:Help(toggle,tier.title,tier.enabled=="ccEnabled"
            and "Shows crowd control and interrupts. Disabling this tier stops its aura and loss-of-control tracking."
            or "Shows this debuff tier independently. Disabled tiers stop tracking auras.")
        UI:Condition(page,{{path=path.."enabled",equals=true},{path=path..tier.enabled,equals=true}})
        UI:At(page,x,top-58,180)
        UI:Slider(page,"Icon Size",OWNER,path..tier.size,12,64,2)
        if tier.countdown then
            UI:At(page,x+210,top-58,180)
            UI:Slider(page,"Countdown Size",OWNER,path..tier.countdown,6,32,1)
        end
        UI:At(page,x,top-118,390)
        last=UI:Choice(page,"Art Style",OWNER,path..tier.shape,{"square","circle"},{"Square","Circle"})
        if tier.filter then
            UI:At(page,x,top-160,390)
            local filter=UI:Choice(page,"Filter",OWNER,path.."normalFilter",{"all","dispellable"},{"No Filter","Dispellable Only"})
            UI:Help(filter,"Normal Debuffs","Dispellable Only shows debuffs your character can dispel. Important and crowd control settings are independent.")
            last=filter
        end
        local _,_,_,_,lastY=last:GetPoint(1)
        top=lastY-last:GetHeight()-60
    end
    local conditions={}
    for _,tier in ipairs(tiers) do conditions[#conditions+1]={path=path..tier.enabled,equals=true} end
    UI:Condition(page,conditions,true)
    local _,_,_,_,lastY=last:GetPoint(1)
    local styleY=lastY-last:GetHeight()-20
    UI:At(page,x,styleY,390)
    UI:Choice(page,"Border Style",OWNER,path.."borderStyle",{"none","solid","closeHalo"},{"None","Solid","Glow"})
    UI:At(page,x,styleY-50,390)
    UI:Slider(page,"X Offset",OWNER,path.."offsetX",-200,200,2)
    UI:At(page,x,styleY-106,390)
    UI:Slider(page,"Y Offset",OWNER,path.."offsetY",-200,200,2)
    UI:At(page,x,styleY-162,390)
    local position=UI:Choice(page,"Overall Debuff Position",OWNER,path.."position",{"inside","outside"},{"Inside Frame","Outside Frame"})
    UI:Help(position,"Overall Debuff Position","Inside Frame: debuffs sit in the frame's bottom-left corner. Outside Frame: debuffs sit outside the frame, starting at its bottom-right corner. Outside Frame applies to the single-column layout only; with groups side by side the debuffs stay inside.")
end

local function Auras(page)
    core.BuildUIRaidFramesPreview(page)
    AuraGroup(page,36,-90,"offensive","Offensive Cooldowns")
    AuraGroup(page,36,-492,"defensive","Defensive Cooldowns")
    AuraGroup(page,1394,-90,"healing","Healing Buffs")
    UI:Condition(page,nil) page._requiresModule=nil
end

UI:RegisterConstructor(OWNER,"raidframes.ui.auras",Auras)
local function Objectives(page)
    core.BuildUIRaidFramesPreview(page)
    Debuffs(page,36,-90)
    if page._raidVenue~="battleground" then UI:Condition(page,nil) page._requiresModule=nil return end
    local path=Path(page,"raidframes.objectives.")
    local x=1394
    local toggle=Header(page,x,-90,"Objective Icons",path.."enabled")
    UI:Help(toggle,"Objective Icons","Marks friendly flag carriers. Stack counts appear when their timing is known.")
    UI:Condition(page,{{path=path.."enabled",equals=true}})
    UI:At(page,x,-148,180)
    UI:Slider(page,"Icon Size",OWNER,path.."iconSize",12,64,2)
    UI:At(page,x+210,-148,180)
    UI:Slider(page,"Stack Count Size",OWNER,path.."textSize",6,24,1)
    UI:At(page,x,-208,390)
    UI:Choice(page,"Art Style",OWNER,path.."artStyle",{"square","circle"},{"Square","Circle"})
    UI:At(page,x,-253,390)
    UI:Choice(page,"Border Style",OWNER,path.."borderStyle",{"none","solid","closeHalo","blitzBorder"},{"None","Solid","Glow","BlitzBetaArt"})
    UI:Condition(page,{{path=path.."enabled",equals=true},{path=path.."borderStyle",notEquals="blitzBorder"}})
    UI:At(page,x+188,-254,122)
    local colour=UI:Colour(page,"Colour",OWNER,path.."colour",122)
    UI:Help(colour,"Colour","Solid and Glow use this colour. BlitzBetaArt uses the objective's own colour for its animated glow.")
    UI:Condition(page,{{path=path.."enabled",equals=true}})
    UI:At(page,x,-308,390)
    UI:Slider(page,"X Offset",OWNER,path.."offsetX",-200,200,2)
    UI:At(page,x,-364,390)
    UI:Slider(page,"Y Offset",OWNER,path.."offsetY",-200,200,2)
    UI:Condition(page,nil) page._requiresModule=nil
end
UI:RegisterConstructor(OWNER,"raidframes.ui.objectives",Objectives)

