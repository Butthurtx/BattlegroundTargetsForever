local _, core = ...
local module = core.modules.raidframes
local Settings, Icons = core.facade.Settings, core.AuraIcons
local Venues=module.Venues
local Auras = {}
module.Auras = Auras
local COMMON = "raidframes.auras"
local KEYS = {"offensive","defensive","debuffs","healing"}
local DEBUFF_KEYS = {"bigDebuffs","importantDebuffs","debuffs"}
local GROUP_IDS = {"primary","secondary"}
local OFFENSIVE_GROUP_IDS = {"support","primary"}
local SUPPORT_SPELL_IDS = {[10060]=true,[29166]=true} -- Power Infusion, Innervate.
local SUPPORT_CANDIDATES = {includeSpellIDs=SUPPORT_SPELL_IDS}
local OTHER_OFFENSIVE_CANDIDATES = {excludeSpellIDs=SUPPORT_SPELL_IDS}
local SUPPORT_LIMIT = 2
local FILTERS = {
    -- The two support buffs lead the existing Offensive container, including
    -- when Blizzard does not mark them IMPORTANT. Both branches exclude
    -- native defensive categories, and the ID sets keep them disjoint.
    offensive={"HELPFUL|!BIG_DEFENSIVE|!EXTERNAL_DEFENSIVE",Icons.Filters.offensive[1]},
    defensive=Icons.Filters.defensive,
    -- Blizzard selects the player's raid-relevant buffs. Cooldowns belong
    -- to the top-right groups, so exclude their categories before the cap.
    -- No spell-ID candidates: those add UNIT_FLAGS/UNIT_FACTION refreshes.
    healing={"HELPFUL|PLAYER|RAID_IN_COMBAT|!IMPORTANT|!BIG_DEFENSIVE|!EXTERNAL_DEFENSIVE"},
}
local MAX_ICONS = {offensive=5,defensive=5,debuffs=3,bigDebuffs=3,importantDebuffs=3,healing=6}
-- Authored previews demonstrate a full row plus wrapping without allocating
-- all six live healing slots. Other sample categories retain three records.
local SAMPLE_ICON_LIMITS = {healing=4}
-- Blizzard permits identity filtering for never-secret lockout debuffs on
-- friendly units. Let the native container exclude them before its icon cap.
-- Any spell-ID candidate makes its whole container rebuild every aura on
-- each UNIT_FLAGS/UNIT_FACTION for the player and its unit (Blizzard
-- AppendCandidateFilterUnitEvents, FullAuraRefreshEvents). These lockouts
-- are neither CC nor personally dispellable, so only the unfiltered Normal
-- group carries the list. Dispellable Only uses RAID and no identity candidates.
local DEBUFF_CANDIDATES = {excludeSpellIDs={
    [57723]=true, -- Exhaustion
    [57724]=true, -- Sated
    [80354]=true, -- Temporal Displacement
    [95809]=true, -- Insanity
    [160455]=true, -- Fatigued
    [264689]=true, -- Fatigued
    [390435]=true, -- Exhaustion
}}
local NORMAL_FILTERS = {
    all="HARMFUL|!CROWD_CONTROL",
    dispellable="HARMFUL|!CROWD_CONTROL|RAID",
}
-- Disjoint branches within CC/Important implement their OR without duplicates.
-- RAID is the player's dispel filter; DISPELLABLE is independent of their kit.
-- HARMFUL|RAID is personally dispellable, hence also DISPELLABLE. Avoid
-- allocating native groups for contradictory RAID|!DISPELLABLE branches.
local DEBUFF_GROUPS = {
    {id="ccDispellable",key="bigDebuffs",filter="HARMFUL|CROWD_CONTROL|DISPELLABLE"},
    {id="ccOther",key="bigDebuffs",filter="HARMFUL|CROWD_CONTROL|!DISPELLABLE"},
    {id="important1",key="importantDebuffs",filter="HARMFUL|!CROWD_CONTROL|DISPELLABLE|IMPORTANT"},
    {id="important2",key="importantDebuffs",filter="HARMFUL|!CROWD_CONTROL|RAID|!IMPORTANT",bossOrRole=true},
    -- Normal debuffs are visible only when neither CC nor Important matches.
    -- One native group retains aura-instance order without a dispel-first split.
    {id="normal",key="debuffs",filter=NORMAL_FILTERS.all,lockouts=true},
}
local DEBUFF_SUPPRESSORS = {
    {id="suppressCC",key="bigDebuffs",filter="HARMFUL|CROWD_CONTROL"},
    {id="suppressImportant1",key="importantDebuffs",filter="HARMFUL|!CROWD_CONTROL|DISPELLABLE|IMPORTANT"},
    {id="suppressImportant2",key="importantDebuffs",filter="HARMFUL|!CROWD_CONTROL|RAID|!IMPORTANT",bossOrRole=true},
}
-- An example's icon and dispel type describe the same authored aura.
-- Authored examples use bundled files; no native art lookups or live unit reads.
local ART = core.StaticArt.icons
local EXAMPLES = {
    offensive={{icon=ART[136224]}},
    -- Layout specimens use supported-class icons; these do not assert native
    -- filter membership. The live filters below/above remain authoritative.
    defensive={{icon=ART[135936]},{icon=ART[135940]}}, -- Pain Suppression / Shield
    healing={
        {icon=core.StaticArt.healingBuffs[1]}, -- Renew
        {icon=core.StaticArt.healingBuffs[2]}, -- Rejuvenation
        {icon=core.StaticArt.healingBuffs[3]}, -- Power Word: Shield
    },
    debuffs={
        {icon=ART[136207],dispelType="Magic"}, -- Shadow Word: Pain
        {icon=ART[136138],dispelType="Curse"}, -- Curse of Weakness
        {icon=ART[132290],dispelType="Poison"}, -- Deadly Poison
    },
    importantDebuffs={
        {icon=ART[136207],dispelType="Magic"}, -- Shadow Word: Pain
        {icon=ART[136138],dispelType="Curse"}, -- Curse of Weakness
    },
    bigDebuffs={
        {icon=ART[136071],dispelType="Magic"}, -- Polymorph
        {icon=ART[136183],dispelType="Magic"}, -- Fear
        {icon=ART[132298],dispelType="None"}, -- Kidney Shot
    },
}
-- Three defensive specimens; Hale demonstrates two at once.
local SAMPLE_COUNTS = {
    offensive={1,1,1,1,1,1,1,1},
    defensive={1,1,0,0,0,0,0,2},
    debuffs={1,2,3,1,2,3,0,3}, -- Gwyn is the dead example.
    -- Two doubles and two singles, including the leading interrupt samples.
    bigDebuffs={0,1,0,0,2,0,0,0},
    importantDebuffs={1,1,0,0,1,1,0,0},
    healing={4,4,4,4,4,4,0,4},
}
local SAMPLE_CONTROL = {false,true,false,false,false,true,false,true}
-- Debuff borders always use native dispel colours. Each category's shape is
-- selected through its shared icon skin, including Big Debuffs and lockouts.
local valueSets={}
for _,venue in ipairs({"battleground","epicBattleground","dueling"}) do
    valueSets[venue]=Venues:Values(venue)
end
local function SettingsFor(row) return valueSets[Venues:Row(row)] end
local revisions={}
local function Revision(values) return revisions[values] or 1 end
local TIER_LEAVES={iconSize="IconSize",countdownSize="CountdownSize",artStyle="ArtStyle"}
local function TierValues(tier,source)
    source=source or SettingsFor(nil)
    return setmetatable({}, {__index=function(_,path)
        for leaf,suffix in pairs(TIER_LEAVES) do
            if path==COMMON..".debuffs."..leaf then
                return source[COMMON..".debuffs."..tier..suffix]
            end
        end
        return source[path]
    end})
end
local tiers={}
for _,source in pairs(valueSets) do
    tiers[source]={bigDebuffs=TierValues("big",source),importantDebuffs=TierValues("important",source)}
end
local function Prefix(key)
    return COMMON.."."..((key=="bigDebuffs" or key=="importantDebuffs") and "debuffs" or key)
end
local function Placement(key)
    if key=="debuffs" or key=="bigDebuffs" or key=="importantDebuffs" then return "bottomleft" end
    if key=="healing" then return "bottomright" end
    if key=="offensive" or key=="defensive" then return "topright" end
    error("Unknown raid aura placement: "..key)
end
local function Values(key,source)
    source=source or SettingsFor(nil)
    return tiers[source][key] or source
end
local TIER_ENABLE = {debuffs="normalEnabled",importantDebuffs="importantEnabled",bigDebuffs="ccEnabled"}
local function TierEnabled(key,source)
    source=source or SettingsFor(nil)
    return source[COMMON..".debuffs.enabled"]==true
        and source[COMMON..".debuffs."..TIER_ENABLE[key]]==true
end
local function CategoryEnabled(key,source)
    source=source or SettingsFor(nil)
    if key=="debuffs" then
        return TierEnabled("debuffs",source) or TierEnabled("importantDebuffs",source) or TierEnabled("bigDebuffs",source)
    end
    return source[Prefix(key)..".enabled"]==true
end
local function SuppressorEnabled(source)
    return TierEnabled("debuffs",source) and (TierEnabled("bigDebuffs",source) or TierEnabled("importantDebuffs",source))
end
-- A record's own category or debuff tier, exactly as its native sink is admitted.
local function Displayed(key,source)
    if TIER_ENABLE[key] then return TierEnabled(key,source) end
    return CategoryEnabled(key,source)
end
local function ConfigureDebuffGroups(group)
    local values=SettingsFor(group.row)
    local function Enabled(c,id,wanted)
        -- AddAuraGroup starts enabled. Keep the known initial state so the
        -- default configuration does not request redundant native rebuilds.
        if group[id]==nil then group[id]=true end
        if group[id]~=wanted then c:SetAuraGroupEnabled(id,wanted) group[id]=wanted end
    end
    if TierEnabled("debuffs",values) then
        local mode=values[COMMON..".debuffs.normalFilter"]
        if group.normalFilter~=mode then
            local c=group.tiers.debuffs.container
            c:SetAuraGroupFilterString("normal",NORMAL_FILTERS[mode])
            -- RAID cannot match these lockouts. Remove the identity candidates
            -- too, so Dispellable Only adds no UNIT_FLAGS/UNIT_FACTION feed.
            c:SetAuraGroupCandidateFilters("normal",mode=="all" and DEBUFF_CANDIDATES or nil)
            group.normalFilter=mode
        end
    end
    if SuppressorEnabled(values) then
        for _,entry in ipairs(DEBUFF_SUPPRESSORS) do
            Enabled(group.suppressor.container,entry.id,TierEnabled(entry.key,values))
        end
    end
end
local function SuppressCountdown(key)
    return key=="debuffs" or key=="importantDebuffs" or key=="healing"
end
local STYLE_POLICIES={
    offensive={colour="preference",countdown="preference"},
    defensive={colour="preference",countdown="preference"},
    healing={colour="preference",countdown="suppressed"},
    debuffs={colour="nativeDispel",countdown="suppressed"},
    importantDebuffs={colour="nativeDispel",countdown="suppressed"},
    bigDebuffs={colour="nativeDispel",countdown="preference"},
}
local styleRecipes={}
function Auras:InvalidateConfiguration(venue)
    for name,values in pairs(valueSets) do
        if not venue or venue==name then
            revisions[values]=Revision(values)+1
            styleRecipes[values]=nil
        end
    end
end
local function StyleRecipe(key,source,values)
    values=values or SettingsFor(nil)
    local recipes=styleRecipes[values]
    if not recipes then recipes={} styleRecipes[values]=recipes end
    if not source and recipes[key] then return recipes[key] end
    local result=Icons:CompileStyle(source or Values(key,values),Prefix(key),COMMON,STYLE_POLICIES[key])
    if not source then recipes[key]=result end
    return result
end

-- Only public saved appearance choices are needed to finish an icon's art.
-- Unknown/different assigned-profile values wait for the committed profile;
-- no settings view, spell book, live unit or readiness is published here.
function Auras:InitialStyles(venue)
    local paths = {}
    local section = venue == "epicBattleground" and "raidframes.epic.auras"
        or venue == "dueling" and "raidframes.duel.auras" or COMMON
    for _, leaf in ipairs(module.descriptor.settings.sections[section]) do
        paths[#paths + 1] = leaf.path
    end
    local saved, reason = core.ReadInitialSettings(paths)
    if not saved then return nil, reason end
    local initial = {}
    for path, value in pairs(saved) do initial[Venues.originals[path] or path] = value end
    local styles = {}
    for _, key in ipairs({"offensive", "defensive", "debuffs", "bigDebuffs", "importantDebuffs", "healing"}) do
        local source = key == "bigDebuffs" and TierValues("big", initial)
            or key == "importantDebuffs" and TierValues("important", initial) or initial
        styles[key] = StyleRecipe(key, source)
    end
    return styles
end

-- Inside anchors. Side anchors use vertical flow; upper/lower anchors use
-- horizontal flow. The container's outer anchor centres its native bounds;
-- icons start at a corner inside those bounds. No aura counts or sizes are read.
local POSITIONS = {
    topleft={"TOPLEFT",2,-2,"Right","Down"},
    top={"TOP",0,-2,"Right","Down",flowAnchor="TOPLEFT",centered=true},
    topright={"TOPRIGHT",-2,-2,"Left","Down"},
    right={"RIGHT",-2,0,"Left","Down",true,flowAnchor="TOPRIGHT"},
    bottomright={"BOTTOMRIGHT",-2,2,"Left","Up"},
    bottom={"BOTTOM",0,2,"Right","Up",flowAnchor="BOTTOMLEFT",centered=true},
    bottomleft={"BOTTOMLEFT",2,2,"Right","Up"},
    left={"LEFT",2,0,"Right","Down",true,flowAnchor="TOPLEFT"},
    center={"CENTER",0,0,"Right","Down",flowAnchor="TOPLEFT",centered=true},
}
-- Personal healing buffs always form horizontal rows of three. Side and
-- centre anchors start at the bottom row so the second row grows above it;
-- the three top placements retain their downward flow. Outer placement and
-- inter-category stacking still use POSITIONS without reading native auras.
local HEALING_FLOW = {
    right={"RIGHT",-2,0,"Left","Up",flowAnchor="BOTTOMRIGHT"},
    left={"LEFT",2,0,"Right","Up",flowAnchor="BOTTOMLEFT"},
    center={"CENTER",0,0,"Right","Up",flowAnchor="BOTTOMLEFT",centered=true},
}
local function FlowPosition(key,place)
    return key=="healing" and HEALING_FLOW[place] or POSITIONS[place]
end

local function Host(row,sample)
    local host=CreateFrame("Frame",nil,row.iconHost)
    host:EnableMouse(false) host:SetAllPoints(row.iconHost)
    -- Embedded samples keep their individual foreground layers inside the
    -- menu scroll frame; live native containers retain their own composite.
    host:SetFlattensRenderLayers(not sample)
    host:SetFrameLevel(row.textHost:GetFrameLevel()+10) host:Hide()
    return host
end

local function Style(record,key,styleValues,initialStyle)
    local values=SettingsFor(record.raidRow)
    local revision=Revision(values)
    if record.native and record.styleRevision==revision and record.styleScope==values and not record.stale then return true end
    local recipe=initialStyle or StyleRecipe(key,styleValues,values)
    if (record.native or record.control) and not record.stale and Icons:SameStyle(record.appliedStyle,recipe) then
        if not initialStyle then record.styleRevision,record.styleScope=revision,values end
        return true
    end
    -- Another venue's recipe usually differs from the one this icon carries
    -- only in its sizes. Resize it in place: its art, tint, countdown and
    -- native dispel binding are already this recipe's and are not restated.
    if (record.native or record.control) and not record.stale and Icons:SameArt(record.appliedStyle,recipe) then
        if not Icons:Resize(record,recipe) then return false end
        record.appliedStyle=recipe
        if record.native and not initialStyle then record.styleRevision,record.styleScope=revision,values end
        return true
    end
    if key~="debuffs" and key~="bigDebuffs" and key~="importantDebuffs" then
        local ok=Icons:Style(record,recipe)
        if ok then
            record.appliedStyle=recipe
            if record.native and not initialStyle then record.styleRevision,record.styleScope=revision,values end
        end
        return ok
    end
    if record.native and not record.button:CanBeAccessedInContext() then
        record.stale=true return false
    end
    -- Unbind before changing styles. A later native aura update must not
    -- restore a border after None was selected.
    if record.dispelBorderBound then
        for _,texture in ipairs(record.dispelBorderLayers) do
            record.button:RemoveDispelTypeTexture(texture)
        end
        record.dispelBorderBound=nil
        record.dispelBorderLayers=nil
    end
    if not Icons:Style(record,recipe) then return false end
    local style=recipe.borderStyle
    local blitz=style=="blitzglow"
    core.SetPlateBorderAlpha(record.border,record.borderAlpha)
    if style~="none" then
        -- CustomAsset selects the baked colour inside Blizzard's renderer.
        -- Disable the shared custom-colour recipe's desaturation so the
        -- chosen white rim and coloured halo pass through unchanged.
        if blitz then record.border:SetDesaturated(false) end
        if record.native then
            local options={
                style=blitz and Enum.CustomAuraButtonDispelTypeTextureStyle.CustomAsset
                    or Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
                customDispelAssetMap=blitz and core.PLATE_BLITZGLOW_DISPEL_ASSETS or nil,
                showWhenHarmful=true,showWhenHelpful=false,showWithoutDispelType=true,
            }
            local layers=core.PlateBorderLayers(record.border)
            record.dispelBorderLayers=layers
            record.dispelBorderBound=true
            for _,texture in ipairs(layers) do
                record.button:AddDispelTypeTexture(texture,options)
            end
        else
            -- Only authored examples use a public, known type in Lua.
            if blitz then
                local asset=core.PLATE_BLITZGLOW_DISPEL_ASSETS[record.sampleDispelType or "None"]
                    or core.PLATE_BLITZGLOW_DISPEL_ASSETS.None
                record.border:SetTexture(asset.asset,"CLAMP","CLAMP","TRILINEAR")
                record.border:SetVertexColor(1,1,1,1)
            else
                local colour=AuraUtil.GetAuraBorderColor(record.sampleDispelType or "None")
                local r,g,b=colour:GetRGB()
                core.SetPlateBorderColour(record.border,r,g,b,1)
            end
        end
    end
    record.appliedStyle=recipe
    if record.native and not initialStyle then record.styleRevision,record.styleScope=revision,values end
    return true
end

function Auras:StyleControl(record) return Style(record,"bigDebuffs") end

-- Native empty bounds are at least 1 px. Give populated flows that same 1 px
-- end padding, then subtract it when chaining: empty categories advance 0 px,
-- while populated categories advance their cells and trailing icon gap.
local function EndPadding(p,primary,start)
    local left,right,top,bottom=0,0,0,0
    if primary then
        if p[6] then
            if p[5]=="Up" then bottom,top=start or 0,1 else top,bottom=start or 0,1 end
        elseif p[4]=="Left" then right,left=start or 0,1
        else left,right=start or 0,1 end
    elseif p[6] then
        if p[4]=="Left" then left=1 else right=1 end
    elseif p[5]=="Up" then top=1 else bottom=1 end
    return left,right,top,bottom
end

local function FarPoint(p,primary)
    local point=p.flowAnchor or p[1]
    if (primary and not p[6]) or (not primary and p[6]) then
        return p[4]=="Left" and point:gsub("RIGHT","LEFT") or point:gsub("LEFT","RIGHT")
    end
    return p[5]=="Up" and point:gsub("BOTTOM","TOP") or point:gsub("TOP","BOTTOM")
end

local function Chain(frame,previous,p,primary)
    local x,y=0,0
    if (primary and not p[6]) or (not primary and p[6]) then x=p[4]=="Left" and 1 or -1
    else y=p[5]=="Up" and -1 or 1 end
    frame:ClearAllPoints()
    frame:SetPoint(p.flowAnchor or p[1],previous,FarPoint(p,primary),x,y)
end

-- LoC presence is public metadata. Its slot belongs to the CC category's
-- three-icon allowance; Important retains its separate three-icon allowance.
function Auras:ControlLayout(row,state)
    local values=SettingsFor(row)
    local bigValues=Values("bigDebuffs",values)
    local revision=Revision(values)
    local pool=row.raidAuras
    local group=pool and pool.groups.debuffs
    if not group or not group.ready then return end
    local p=POSITIONS[Placement("debuffs")]
    local tier=group.tiers.bigDebuffs
    local size=core.PlateIconLayoutSize(bigValues,Prefix("debuffs"))
    local gap=core.PlateIconSpacing(bigValues,COMMON,Prefix("debuffs"))
    local pitch=size+gap
    local active=TierEnabled("bigDebuffs",values) and state and state.active or false
    local record=state and state.record
    if group.controlRevision==revision and group.controlScope==values and group.controlGeneration==pool.layoutGeneration
        and group.controlActive==active and group.controlRecord==record then return end
    tier.container:SetFlowLayoutPadding(EndPadding(p,true,active and pitch or 0))
    tier.container:SetFlowLayoutMaximumLineSize((MAX_ICONS.bigDebuffs-(active and 1 or 0))*pitch)
    -- Kick presence is public LoC metadata. Native CC/Important suppression
    -- continues independently, including while this public slot is inactive.
    if group.normalSuppressed~=active then
        -- LoC presence is public. Hide our ordinary viewport parent rather
        -- than toggling native groups, which would fully rebuild their feed
        -- on both kick edges. Normal membership stays current underneath.
        group.tiers.debuffs.clip:SetAlpha(active and 0 or 1)
        group.normalSuppressed=active
    end
    if state then
        local anchor=p.flowAnchor or p[1]
        state.record.button:ClearAllPoints()
        state.record.button:SetPoint(anchor,tier.anchor,anchor,0,0)
    end
    group.controlRevision,group.controlGeneration=revision,pool.layoutGeneration
    group.controlActive,group.controlRecord,group.controlScope=active,record,values
end

local function LineLimit(key,size,gap)
    if key=="healing" then return 3*size+2*gap end
    -- Debuffs keep their capped row/column together, even on a narrow frame.
    if key=="debuffs" or key=="bigDebuffs" or key=="importantDebuffs" then return MAX_ICONS[key]*size+(MAX_ICONS[key]-1)*gap end
    -- Cooldowns form one continuous leftward row, independent of frame width.
    -- Two priority support buffs precede the existing five Offensive slots.
    -- Defensive retains its two disjoint five-icon native filters.
    if key=="offensive" then return (SUPPORT_LIMIT+MAX_ICONS[key])*(size+gap) end
    if key=="defensive" then return MAX_ICONS[key]*#FILTERS[key]*(size+gap) end
    error("Unknown raid aura layout category: "..key)
end

local function Position(frame,host,key,previous,placement,values)
    local prefix=Prefix(key)
    local place=placement or Placement(key)
    local p=POSITIONS[place]
    local x,y=values[prefix..".offsetX"],values[prefix..".offsetY"]
    frame:ClearAllPoints()
    -- Outside the frame only in the single-column layout; with groups side
    -- by side (tall/wide) the next column sits there, so debuffs stay inside.
    if prefix==COMMON..".debuffs" and values[COMMON..".debuffs.position"]=="outside"
        and (values==module.Venues:Values("dueling")
            or module.Layout:Mode(false,module.Layout:SizeProfile() or "eight")=="single") then
        frame:SetPoint("BOTTOMLEFT",host,"BOTTOMRIGHT",x,y)
        return {frame=frame,x=x,y=y,key=key},place
    end
    if previous then
        local gap=values[COMMON..".padding"]
        if previous.cooldown then
            -- Native empty bounds are 1 px. The same end marker on populated
            -- rows lets anchors cancel that bound without inspecting auras.
            frame:SetPoint("TOPRIGHT",previous.frame,"TOPLEFT",1+x-previous.x,y-previous.y)
        elseif p.centered and place=="bottom" then frame:SetPoint("BOTTOM",previous.frame,"TOP",x-previous.x,gap+y-previous.y)
        elseif p.centered or p[6] then frame:SetPoint("TOP",previous.frame,"BOTTOM",x-previous.x,-gap+y-previous.y)
        elseif p[4]=="Left" then frame:SetPoint("RIGHT",previous.frame,"LEFT",-gap+x-previous.x,y-previous.y)
        else frame:SetPoint("LEFT",previous.frame,"RIGHT",gap+x-previous.x,y-previous.y) end
    else frame:SetPoint(p[1],host,p[1],p[2]+x,p[3]+y) end
    return {frame=frame,x=x,y=y,key=key,cooldown=key=="offensive" or key=="defensive"},place
end

local function SetFlow(c,p)
    c:SetFlowLayoutAxis(p[6] and AnchorUtil.FlowLayoutAxis.Vertical or AnchorUtil.FlowLayoutAxis.Horizontal)
    c:SetFlowLayoutAnchorPoint(p.flowAnchor or p[1])
    c:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection[p[4]],AnchorUtil.FlowDirection[p[5]])
end

-- Each category has one uniform native cell size and its own three-icon
-- viewport. Overflow wraps far enough across the cross axis to retain the
-- entire first line's halo while hiding all later lines. Native bounds chain
-- categories tightly; Lua never reads their changing counts or dimensions.
local function DebuffViewport(group,p)
    local values=SettingsFor(group.row)
    local bigValues=Values("bigDebuffs",values)
    local largest,length=0,0
    local previous
    for _,key in ipairs(DEBUFF_KEYS) do
        local tier=group.tiers[key]
        local enabled=TierEnabled(key,values)
        tier.anchor:SetShown(enabled)
        local size=core.PlateIconLayoutSize(Values(key,values),Prefix(key))
        local gap=core.PlateIconSpacing(Values(key,values),COMMON,Prefix(key))
        local pitch=size+gap
        local body=MAX_ICONS[key]*size+(MAX_ICONS[key]-1)*gap
        local margin=math.ceil(math.max(size*.5,
            key=="bigDebuffs" and bigValues[Prefix(key)..".countdownSize"]*2 or 0))
        tier.size,tier.gap,tier.margin=size,gap,margin
        tier.anchor:SetSize(p[6] and size or body,p[6] and body or size)
        tier.clip:ClearAllPoints()
        tier.clip:SetPoint("TOPLEFT",tier.anchor,"TOPLEFT",-margin,margin)
        tier.clip:SetPoint("BOTTOMRIGHT",tier.anchor,"BOTTOMRIGHT",margin,-margin)
        if previous then Chain(tier.anchor,previous,p,true)
        else
            tier.anchor:ClearAllPoints()
            local point=p.flowAnchor or p[1]
            tier.anchor:SetPoint(point,group.anchor,point,0,0)
        end
        local c=tier.container
        SetFlow(c,p)
        c:SetFlowLayoutPadding(EndPadding(p,true,0))
        c:SetFlowLayoutMaximumLineSize(MAX_ICONS[key]*pitch)
        c:ClearAllPoints()
        local point=p.flowAnchor or p[1]
        c:SetPoint(point,tier.anchor,point,0,0)
        local layout={
            elementWidth=p[6] and size or pitch,
            elementHeight=p[6] and pitch or size,
            elementSpacing=0,elementSpacingX=0,elementSpacingY=0,
            groupSpacing=0,lineSpacing=2*margin+gap,
        }
        for index,entry in ipairs(DEBUFF_GROUPS) do
            if entry.key==key then
                layout.layoutIndex=index
                c:SetAuraGroupLayout(entry.id,layout)
            end
        end
        if enabled then
            previous=c
            largest,length=math.max(largest,size),math.max(length,body)
        end
    end
    -- Keep the original first-line alignment for top/centre placements.
    group.anchor:SetSize(math.max(1,p[6] and largest or length),math.max(1,p[6] and length or largest))

    -- A separate native-only presence container moves Normal across the
    -- cross axis whenever CC or an eligible Important aura exists. It has no
    -- visible artwork. Its empty 1 px native bound is cancelled by Chain.
    local normal=group.tiers.debuffs
    local suppressor=group.suppressor.container
    local span=normal.size+2*normal.margin+normal.gap
    SetFlow(suppressor,p)
    suppressor:SetFlowLayoutPadding(EndPadding(p,false,0))
    suppressor:SetFlowLayoutMaximumLineSize(math.huge)
    suppressor:ClearAllPoints()
    local point=p.flowAnchor or p[1]
    suppressor:SetPoint(point,normal.anchor,point,0,0)
    for index,entry in ipairs(DEBUFF_SUPPRESSORS) do
        suppressor:SetAuraGroupLayout(entry.id,{
            layoutIndex=index,elementWidth=p[6] and span or 1,
            elementHeight=p[6] and 1 or span,elementSpacing=0,groupSpacing=0,lineSpacing=0,
        })
    end
    if SuppressorEnabled(values) then Chain(normal.container,suppressor,p,false)
    else
        normal.container:ClearAllPoints()
        normal.container:SetPoint(point,normal.anchor,point,0,0)
    end
end

local function Layout(row,pool)
    local values=SettingsFor(row)
    local revision=Revision(values)
    local leading,place=module.Objectives:Leading(row)
    local frame=leading and leading.frame
    local x,y=leading and leading.x,leading and leading.y
    -- Icon sizes and line caps are fixed by configuration, independent of
    -- card width/height. Parent anchors follow the resized frame natively;
    -- resizing must not leave native relayout work for the next occupant.
    -- Never read a native container's secret count, bounds or visibility.
    local layoutMode=module.Layout:Mode(false,module.Layout:SizeProfile() or "eight")
    if pool.layoutRevision==revision and pool.layoutScope==values and pool.layoutObjective==frame
        and pool.layoutMode==layoutMode
        and pool.layoutObjectivePlace==place and pool.layoutObjectiveX==x
        and pool.layoutObjectiveY==y and pool.layoutObjectiveSize==row.objectiveBaseSize then return end
    local previous={}
    if leading then previous[place]=leading end
    for _,key in ipairs(KEYS) do
        local group=pool.groups[key]
        -- A category that is off in this venue keeps its sinks disabled,
        -- hidden and bound to "none". It is laid out by the pass that finds it
        -- on: turning it on is a configuration revision.
        if group and group.ready and CategoryEnabled(key,values) then
            local prefix=Prefix(key)
            local place=Placement(key)
            if key=="debuffs" then
                DebuffViewport(group,POSITIONS[place])
                previous[place]=Position(group.anchor,pool.host,key,previous[place],nil,values)
            else
                local p,size=FlowPosition(key,place),core.PlateIconLayoutSize(Values(key,values),prefix)
                local c,layout=group.container,group.layout
                local gap=core.PlateIconSpacing(Values(key,values),COMMON,prefix)
                layout.elementWidth,layout.elementHeight=size,size
                layout.elementSpacing,layout.elementSpacingX,layout.elementSpacingY,layout.lineSpacing=gap,gap,gap,gap
                if key=="offensive" or key=="defensive" then
                    -- Retain a complete trailing pitch in native bounds so
                    -- the following cooldown category also collapses when
                    -- this one is empty, using the same marker as debuffs.
                    layout.elementWidth=size+gap
                    layout.elementSpacing,layout.elementSpacingX,layout.elementSpacingY=0,0,0
                    layout.groupSpacing=0
                    c:SetFlowLayoutPadding(EndPadding(p,true,0))
                end
                c:SetFlowLayoutAxis(p[6] and AnchorUtil.FlowLayoutAxis.Vertical or AnchorUtil.FlowLayoutAxis.Horizontal)
                c:SetFlowLayoutAnchorPoint(p.flowAnchor or p[1])
                c:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection[p[4]],AnchorUtil.FlowDirection[p[5]])
                c:SetFlowLayoutMaximumLineSize(LineLimit(key,size,gap))
                local ids=key=="offensive" and OFFENSIVE_GROUP_IDS or GROUP_IDS
                for i=1,#FILTERS[key] do c:SetAuraGroupLayout(ids[i],layout) end
                previous[place]=Position(c,pool.host,key,previous[place],nil,values)
            end
        end
    end
    pool.layoutRevision,pool.layoutScope=revision,values
    pool.layoutMode=layoutMode
    pool.layoutObjective,pool.layoutObjectivePlace=frame,place
    pool.layoutObjectiveX,pool.layoutObjectiveY,pool.layoutObjectiveSize=x,y,row.objectiveBaseSize
    pool.layoutGeneration=(pool.layoutGeneration or 0)+1
end

-- Objective presence comes from the public carrier cache. Re-anchor existing
-- native containers only; their changing aura membership remains native.
function Auras:RefreshLayout(row)
    if not row.sample and not row.listening then return end
    local pool=row.raidAuras
    if not pool or not pool.ready then return end
    Layout(row,pool)
    self:ControlLayout(row,pool.control)
end

local function InitializeRecord(group,button,key)
    -- Keep native AuraButton hover/tooltip handling and independent click-through.
    -- Configure only displayed raid icons, before native restrictions apply.
    button:SetMouseClickEnabled(false)
    button:SetMouseMotionEnabled(true)
    button:SetTooltipAnchorPoint("ANCHOR_RIGHT",0,0)
    local record=Icons:Create(button,true,nil,nil,SuppressCountdown(key))
    record.category,record.raidRow=key,group.row
    if not group.allocating then Style(record,key)
    elseif group.initialStyles and group.initialStyles[key] then
        Style(record,key,nil,group.initialStyles[key])
    end
    group.records[#group.records+1]=record
end

local function HealingGroup(group)
    if group.ready then return true,0 end
    local c=group.container
    -- One native automatic group owns all six healing icons. Construction
    -- remains hidden, disabled and bound to "none" until actual attachment.
    c:AddAuraGroup(GROUP_IDS[1],FILTERS.healing[1],{
        maxFrameCount=MAX_ICONS.healing,
        sortMethod=AuraContainerSortMethod.AuraInstanceIDOnly,layout=group.layout,
        initializeFrame=Icons:GroupInitializer(MAX_ICONS.healing,function(button)
            InitializeRecord(group,button,"healing")
        end),
    })
    group.ready=true
    return true,1
end

local function NewContainer(parent)
    local c=CreateFrame("AuraContainer",nil,parent,"CustomAuraContainerTemplate")
    c:SetEditModePreviewEnabled(false)
    c:Hide()
    assert(type(c.AddAuraGroup)=="function",
        "BlitzFramesTwoBeta: native raid aura containers are required")
    c:SetEnabled(false) c:SetUnit("none") c:SetSize(1,1)
    c:EnableMouse(false)
    return c
end

local function NewGroup(pool,key,allocating)
    local values=SettingsFor(pool.row)
    if key=="debuffs" then
        local anchor=CreateFrame("Frame",nil,pool.host,"DisableUntrustedLayoutScriptsTemplate")
        anchor:EnableMouse(false)
        local group={anchor=anchor,records={},tiers={},nextFilter=1,key=key,allocating=allocating,row=pool.row}
        for _,tierKey in ipairs(DEBUFF_KEYS) do
            local tierAnchor=CreateFrame("Frame",nil,anchor,"DisableUntrustedLayoutScriptsTemplate")
            tierAnchor:EnableMouse(false)
            local clip=CreateFrame("Frame",nil,tierAnchor,"DisableUntrustedLayoutScriptsTemplate")
            clip:EnableMouse(false) clip:SetClipsChildren(true)
            local c=NewContainer(clip)
            group.tiers[tierKey]={anchor=tierAnchor,clip=clip,container=c,key=tierKey}
        end
        local suppressor=NewContainer(group.tiers.debuffs.clip)
        group.suppressor={container=suppressor}
        -- Public LoC metadata reserves space only in this CC container.
        group.container=group.tiers.bigDebuffs.container
        pool.groups[key]=group
        return group
    end
    local c=NewContainer(pool.host)
    local size=allocating and 1 or core.PlateIconLayoutSize(Values(key,values),Prefix(key))
    local gap=allocating and 0 or core.PlateIconSpacing(Values(key,values),COMMON,Prefix(key))
    local group={container=c,records={},nextFilter=1,
        layout={elementWidth=size,elementHeight=size,elementSpacing=gap,
            elementSpacingX=gap,elementSpacingY=gap,lineSpacing=gap},key=key,allocating=allocating,row=pool.row}
    pool.groups[key]=group
    return group
end

local function PrepareGroupStep(group,key)
    if key=="healing" then return HealingGroup(group) end
    if group.ready then return true,0 end
    if key=="debuffs" then
        local index=group.nextFilter
        local entry=DEBUFF_GROUPS[index] or DEBUFF_SUPPRESSORS[index-#DEBUFF_GROUPS]
        local tierEntry=index<=#DEBUFF_GROUPS
        local c=tierEntry and group.tiers[entry.key].container or group.suppressor.container
        local candidates=(entry.lockouts or entry.bossOrRole) and {isBossOrRoleAura=entry.bossOrRole,
            excludeSpellIDs=entry.lockouts and DEBUFF_CANDIDATES.excludeSpellIDs or nil} or nil
        c:AddAuraGroup(entry.id,entry.filter,{maxFrameCount=tierEntry and MAX_ICONS[entry.key] or 1,
            candidateFilters=candidates,sortMethod=AuraContainerSortMethod.AuraInstanceIDOnly,
            initializeFrame=Icons:GroupInitializer(tierEntry and MAX_ICONS[entry.key] or 1,function(button)
                if not tierEntry then button:SetAlpha(0) return end
                InitializeRecord(group,button,entry.key)
            end)})
        if entry.id=="normal" then group.normalFilter="all" end
        group.nextFilter=index+1
        group.ready=index==#DEBUFF_GROUPS+#DEBUFF_SUPPRESSORS
        return false,1
    end
    local c=group.container
    local index=group.nextFilter
    local ids=key=="offensive" and OFFENSIVE_GROUP_IDS or GROUP_IDS
    local support=key=="offensive" and index==1
    local limit=support and SUPPORT_LIMIT or MAX_ICONS[key]
    local candidates=key=="offensive" and (support and SUPPORT_CANDIDATES or OTHER_OFFENSIVE_CANDIDATES) or nil
    c:AddAuraGroup(ids[index],FILTERS[key][index],{maxFrameCount=limit,candidateFilters=candidates,
        sortMethod=AuraContainerSortMethod.AuraInstanceIDOnly,layout=group.layout,
        initializeFrame=Icons:GroupInitializer(limit,function(button)
            InitializeRecord(group,button,key)
        end)})
    group.nextFilter=index+1
    group.ready=index==#FILTERS[key]
    return false,1
end

-- Saved enable flags allocate hidden, unbound widgets. Certain appearance
-- values can be applied in initializeFrame and compared with the final login
-- recipe. Layout still waits for the committed profile. Group counts are
-- fixed; this owner reads neither live raid units nor the player's spell book.
function Auras:Preallocate(row,categories,styles)
    local pool=row.raidAuras
    for _,key in ipairs(KEYS) do
        if CategoryEnabled(key,categories) then
            if not pool then pool={host=Host(row),groups={},row=row} row.raidAuras=pool end
            local group=pool.groups[key] or NewGroup(pool,key,true)
            group.initialStyles=styles
            local ready
            repeat ready=PrepareGroupStep(group,key) until ready==true
            for _,record in ipairs(group.records) do
                local styleKey=record.category or key
                if styles and styles[styleKey] then Style(record,styleKey,nil,styles[styleKey]) end
            end
            group.initialStyles=nil
        end
    end
    if pool and pool.groups.debuffs and TierEnabled("bigDebuffs",categories) then
        module.Controls:Prepare(row,true)
        if styles and styles.bigDebuffs then Style(pool.control.record,"bigDebuffs",nil,styles.bigDebuffs) end
    end
end

-- Colour edits need no layout, font, duration or native group rebind. Only
-- the existing custom-colour categories participate; dispel tint stays native.
function Auras:RefreshColours(row,changes)
    local values=SettingsFor(row)
    local ok=true
    local recipes=styleRecipes[values]
    if recipes then for key in pairs(changes) do recipes[key]=nil end end
    local function Paint(pool)
        if not pool then return end
        for key in pairs(changes) do
            local group=pool.groups[key]
            if group then
                local prefix=Prefix(key)
                local r,g,b=values[prefix..".colourRed"],values[prefix..".colourGreen"],values[prefix..".colourBlue"]
                for _,record in ipairs(group.records) do
                    if record.native and not record.button:CanBeAccessedInContext() then
                        record.stale,pool.stale,ok=true,true,false
                    else
                        core.SetPlateBorderColour(record.border,r,g,b,record.borderAlpha or 1)
                        -- This tint belongs to no compiled recipe and to no
                        -- venue's revision. Forget both claims: the next
                        -- style pass applies its whole recipe, never a
                        -- resize and never a "still current" shortcut.
                        record.appliedStyle,record.styleRevision,record.styleScope=nil,nil,nil
                    end
                end
            end
        end
    end
    Paint(row.raidAuras)
    Paint(row.raidAuraSamples)
    return ok
end

function Auras:NeedsPreparation(row)
    local values=SettingsFor(row)
    local revision=Revision(values)
    local pool=row.raidAuras
    if not pool then
        for _,key in ipairs(KEYS) do
            if CategoryEnabled(key,values) then return true end
        end
        return false
    end
    return not pool.ready or pool.stale
        or pool.preparedRevision~=revision or pool.preparedScope~=values
end

-- Finish retained widgets using the committed profile before the header shows.
-- Binding completes a newly enabled category on its actual event. Native
-- initialization and styling precede access restrictions.
function Auras:Prepare(row)
    local values=SettingsFor(row)
    local revision=Revision(values)
    if not self:NeedsPreparation(row) then
        local pool=row.raidAuras
        if pool and pool.visibilityPending and row.listening and row.unit then self:Attach(row,true) end
        return not pool or not pool.visibilityPending
    end
    local pool=row.raidAuras
    for _,key in ipairs(KEYS) do
        if CategoryEnabled(key,values) then
            if not pool then pool={host=Host(row),groups={},row=row} row.raidAuras=pool end
            local group=pool.groups[key] or NewGroup(pool,key)
            group.allocating=nil
            local ready
            repeat ready=PrepareGroupStep(group,key) until ready==true
        end
    end
    if not pool then return true end
    pool.stale=false
    for _,key in ipairs(KEYS) do
        local group=pool.groups[key]
        if group and group.ready then
            -- Style only what this venue shows. A category or debuff tier that
            -- is off here stays disabled, hidden and bound to "none"; it takes
            -- this venue's look in the pass that finds it on. Until then its
            -- sink is marked, so a switch flipped while that pass is deferred
            -- cannot admit it carrying another venue's look. Records of one
            -- category or tier are allocated together.
            local category,displayed
            for _,record in ipairs(group.records) do
                local own=record.category or key
                if own~=category then
                    category,displayed=own,Displayed(own,values)
                    local sink=group.tiers and group.tiers[own] or group
                    sink.unprepared=not displayed and values or nil
                end
                if displayed and not Style(record,own) then pool.stale=true end
            end
        end
    end
    if pool.groups.debuffs and pool.groups.debuffs.ready then
        ConfigureDebuffGroups(pool.groups.debuffs)
        if TierEnabled("bigDebuffs",values) then module.Controls:Prepare(row) end
    end
    Layout(row,pool)
    self:ControlLayout(row,pool.control)
    -- Native tracking is ready even if an older, restricted button could
    -- not be restyled. Keep its feed live and retry only that presentation.
    pool.ready=true
    if row.listening and row.unit then self:Attach(row,true) end
    if not pool.stale then
        pool.preparedRevision,pool.preparedScope=revision,values
    end
    return not pool.stale and not pool.visibilityPending
end

-- The binding owns only public routing inputs. Unknown world visibility may
-- retain an existing native feed for that exact owner, but cannot start one.
local function Scope(row,retained)
    local session=assert(core.environmentSession,"BlitzFramesTwoBeta: raid aura session is required")
    assert(not issecretvalue(row.unit) and type(row.unit)=="string",
        "BlitzFramesTwoBeta: raid aura unit token must be public")
    assert(not issecretvalue(row.auraOwner) and (row.auraOwner==nil or type(row.auraOwner)=="string"),
        "BlitzFramesTwoBeta: raid aura owner must be public binding metadata")
    if retained and retained.unit==row.unit and retained.owner==row.auraOwner
        and retained.domainID==session.domainID and retained.epoch==session.sessionEpoch then return retained end
    return {unit=row.unit,owner=row.auraOwner,domainID=session.domainID,epoch=session.sessionEpoch}
end
local function SameScope(a,b)
    return a and b and a.unit==b.unit and a.owner==b.owner
        and a.domainID==b.domainID and a.epoch==b.epoch
end
local function CurrentScope(row,pool,binding,serial)
    local session=core.environmentSession
    return pool.binding==binding and pool.attachSerial==serial and row.listening==true
        and not issecretvalue(row.unit) and not issecretvalue(row.auraOwner)
        and session~=nil and binding.unit==row.unit and binding.owner==row.auraOwner
        and binding.domainID==session.domainID and binding.epoch==session.sessionEpoch
end
local function EachContainer(pool,fn)
    for _,group in pairs(pool.groups) do
        if group.tiers then
            for _,key in ipairs(DEBUFF_KEYS) do local tier=group.tiers[key] fn(tier.container,tier) end
            fn(group.suppressor.container,group.suppressor)
        else fn(group.container,group) end
    end
end
local function OwnsRelease(row,pool,serial)
    return row.raidAuras==pool and pool.attachSerial==serial and pool.binding==nil
end
-- Release only this invocation's sinks. Native cleanup can synchronously
-- attach a newer owner; a superseded release must stop before touching it.
local function ReleasePool(row,pool)
    pool.attachSerial=(pool.attachSerial or 0)+1
    local serial=pool.attachSerial
    pool.binding,pool.unit,pool.visible,pool.visibilityAvailability=nil,nil,nil,nil
    pool.visibilityPending=nil
    pool.shown=false

    local function Attempt(fn)
        if not OwnsRelease(row,pool,serial) then return false end
        fn()

        return OwnsRelease(row,pool,serial)
    end
    Attempt(function() pool.host:Hide() end)
    EachContainer(pool,function(c,latch)
        if not OwnsRelease(row,pool,serial) then return end
        latch.boundUnit,latch.boundEnabled="none",false
        if not Attempt(function() c:SetEnabled(false) end) then return end
        if not Attempt(function() c:SetUnit("none") end) then return end
        Attempt(function() c:Hide() end)
    end)
    if OwnsRelease(row,pool,serial) then
        for _,group in pairs(pool.groups) do group.boundUnit,group.boundEnabled="none",false end
    end

    return serial
end

-- A retained row moved to another public token in the same session. Each
-- sink holds the old token or "none", never this one, so unknown visibility
-- cannot borrow an admission, and SetUnit alone moves a live sink's native
-- registrations. Forget every cached write instead of releasing: this route
-- has no release to restate one a superseded attempt left unconfirmed.
local function ForgetWrite(_,latch) latch.boundUnit,latch.boundEnabled=nil,nil end
local function RetargetPool(pool,binding)
    pool.binding=binding
    pool.unit,pool.visible,pool.visibilityAvailability=nil,nil,nil
    pool.visibilityPending,pool.shown=nil,nil
    EachContainer(pool,ForgetWrite)
end

-- Explicit invocation arguments retain per-attempt authority without a hot closure.
local function ApplyNativeBinding(row,pool,binding,serial,values,force)
        assert(type(UnitIsVisible)=="function","BlitzFramesTwoBeta: native unit visibility API is required")
        local visible=UnitIsVisible(binding.unit)
        if issecretvalue(visible) or visible==nil then visible=nil
        else assert(type(visible)=="boolean","BlitzFramesTwoBeta: invalid native unit visibility") end
        if not CurrentScope(row,pool,binding,serial) then return end
        local availability=visible==nil and "pending" or "available"
        if pool.unit==binding.unit and pool.visible==visible and not force then return end
        local any,pending=false,false
        local function Bind(c,latch,wanted)
            if not CurrentScope(row,pool,binding,serial) then return end
            -- Unknown does not authorize a previously disabled native group.
            local enabled=wanted and (visible==true or visible==nil
                and latch.boundEnabled==true and latch.boundUnit==binding.unit) or false
            if wanted and visible==nil and not enabled then pending=true end
            local unit=enabled and binding.unit or "none"
            local changed=false
            if latch.boundUnit~=unit then
                c:SetUnit(unit)
                if not CurrentScope(row,pool,binding,serial) then return end
                latch.boundUnit=unit
                changed=true
            end
            if latch.boundEnabled~=enabled then
                c:SetEnabled(enabled)
                if not CurrentScope(row,pool,binding,serial) then return end
                c:SetShown(enabled)
                if not CurrentScope(row,pool,binding,serial) then return end
                latch.boundEnabled=enabled
                changed=true
            end
            -- Battleground Targets Forever: a container that was already
            -- shown when its unit arrived from addon code draws nothing until
            -- it is shown again (as for the enemy CC icons). The duel frame
            -- is bound this way outside instances.
            if changed and enabled and c:IsShown() then
                c:Hide() c:Show()
                if not CurrentScope(row,pool,binding,serial) then return end
            end
            any=any or enabled
        end
        -- A sink that was off when this venue was last prepared has not taken
        -- its look or layout. Its switch alone does not admit it; the
        -- preparation that finds it on clears the mark and attaches.
        for key,group in pairs(pool.groups) do
            if group.tiers then
                local groupEnabled=false
                for _,tierKey in ipairs(DEBUFF_KEYS) do
                    local tier=group.tiers[tierKey]
                    Bind(tier.container,tier,group.ready and TierEnabled(tierKey,values) and tier.unprepared~=values)
                    if not CurrentScope(row,pool,binding,serial) then return end
                    groupEnabled=groupEnabled or tier.boundEnabled==true
                end
                -- The suppressor only moves the Normal tier aside.
                Bind(group.suppressor.container,group.suppressor,group.ready and SuppressorEnabled(values)
                    and group.tiers.debuffs.unprepared~=values)
                if not CurrentScope(row,pool,binding,serial) then return end
                group.boundEnabled=groupEnabled
                group.boundUnit=groupEnabled and binding.unit or "none"
            else Bind(group.container,group,group.ready and CategoryEnabled(key,values) and group.unprepared~=values) end
            if not CurrentScope(row,pool,binding,serial) then return end
        end
        pool.unit,pool.visible,pool.visibilityAvailability=binding.unit,visible,availability
        pool.visibilityPending=pending or nil
        if pool.shown~=any then
            pool.host:SetShown(any)
            if not CurrentScope(row,pool,binding,serial) then return end
            pool.shown=any
        end
        if pending then
            module.Runtime:AuraVisibilityPending(row)
            if not CurrentScope(row,pool,binding,serial)then return end
        end
        module.Controls:Attach(row,TierEnabled("bigDebuffs",values))
end

-- Aura load-in. Live rows (Runtime) and Test Mode rows (Samples) bring each
-- row's auras in at its own turn, at this one pace, and fade them in. While a
-- live row waits for its turn (row.awaitingAuras, the runtime's mark) Attach
-- leaves it alone, so every route to a binding lands on that turn.
Auras.ArrivalSpan=0.5/40 -- forty rows arrive in half a second
Auras.ArrivalFade=0.2
function Auras:ArrivalAlpha(row,alpha)
    local pool=row.raidAuras
    if pool then pool.host:SetAlpha(alpha) end
end

function Auras:Attach(row,force)
    local values=SettingsFor(row)
    local pool=row.raidAuras
    if not pool or not pool.ready then return end
    if not row.listening then return self:Detach(row) end
    if not issecretvalue(row.unit) and row.unit==nil then return self:Detach(row) end
    if row.awaitingAuras then return end
    local binding = Scope(row, pool.binding)

    if not SameScope(pool.binding,binding) then
        local previous=pool.binding
        if previous and previous.unit~=binding.unit
            and previous.domainID==binding.domainID and previous.epoch==binding.epoch then
            RetargetPool(pool,binding)
        else
            -- A new person on the same token, a new session and a first or
            -- returning occupant all retire the old binding before
            -- visibility is acquired.
            local released=ReleasePool(row,pool)
            if not OwnsRelease(row,pool,released) then return end
            local currentScope = Scope(row, binding)

            if not OwnsRelease(row,pool,released) then return end
            if not SameScope(binding,currentScope) then self:Detach(row) return end
            pool.binding=binding
        end
    else binding=pool.binding end
    pool.attachSerial=(pool.attachSerial or 0)+1
    local serial=pool.attachSerial
    ApplyNativeBinding(row, pool, binding, serial, values, force)
    local current=pool.binding==binding and pool.attachSerial==serial

    if current and not CurrentScope(row,pool,binding,serial) then self:Detach(row) end
end

-- Same-token occupant changes retire their old binding before visibility is
-- acquired. Only a proven visible current binding requests native assignments.
function Auras:RefreshUnit(row)
    local pool=row.raidAuras
    if not row.listening or not row.unit or not pool or not pool.ready then return end
    local previous=pool.binding
    self:Attach(row)
    local binding,serial=pool.binding,pool.attachSerial
    if previous~=binding or pool.visible~=true or not CurrentScope(row,pool,binding,serial) then return end
    EachContainer(pool,function(c,latch)
        if CurrentScope(row,pool,binding,serial) and latch.boundEnabled and latch.boundUnit==binding.unit then
            c:UpdateAllAuras()
        end
    end)
end

function Auras:Detach(row)
    local pool=row.raidAuras
    local serial=pool and (pool.attachSerial or 0)+1

    local function Current()
        if pool then return OwnsRelease(row,pool,serial) end
        return row.raidAuras==nil
    end
    local function Attempt(fn)
        if not Current() then return false end
        fn()

        return Current()
    end
    -- Release invalidates before native calls. A nested Attach may take over
    -- at any cleanup boundary; do not then tear down its LoC/sample siblings.
    if pool then
        ReleasePool(row, pool)

    end
    if Current() then Attempt(function() module.Controls:Detach(row) end) end
    if Current() and row.raidAuraSamples then
        Attempt(function() row.raidAuraSamples.host:Hide() end)
    end

end

local function SampleGroup(set,key,index)
    local group=set.groups[key]
    if not group then
        group={container=CreateFrame("Frame",nil,set.host),records={}}
        group.container:EnableMouse(false)
    end
    for i=#group.records+1,SAMPLE_ICON_LIMITS[key] or 3 do
        local button=CreateFrame("Frame",nil,group.container) button:EnableMouse(false)
        local examples=EXAMPLES[key]
        local offset=(key=="bigDebuffs" or key=="defensive") and i-1 or index+i-2
        local example=examples[offset%#examples+1]
        local record=Icons:Create(button,false,nil,nil,SuppressCountdown(key))
        record.raidRow=set.row
        record.icon:SetTexture(example.icon)
        record.sampleDispelType=example.dispelType
        record.sampleExample=example
        group.records[i]=record
    end
    set.groups[key]=group
    set.icons[key]=group.records[1]
    return group
end

local function SampleLayers(record)
    -- Only ordinary authored frames. Reapply the complete stack after the UI
    -- raises/lowers a page; do not mutate restricted native aura buttons.
    local level=record.button:GetParent():GetFrameLevel()+1
    record.button:SetFrameLevel(level)
    record.icon:SetDrawLayer("ARTWORK",1)
    record.cooldown:SetFrameLevel(level+1)
    record.base.layer:SetFrameLevel(level+2)
    if record.countdownArt then record.countdownArt.layer:SetFrameLevel(level+5) end
end

-- Only these authored samples calculate counts and bounds in Lua. Live
-- containers calculate their changing bounds inside Blizzard's layout.
local function SampleLayout(row,group,key,count,index,leading,preserveTimers)
    local values=SettingsFor(row)
    local prefix=Prefix(key)
    local styleValues=Values(key,values)
    local p=FlowPosition(key,Placement(key))
    local size=core.PlateIconLayoutSize(styleValues,prefix)
    local gap=core.PlateIconSpacing(styleValues,COMMON,prefix)
    local pitch=size
    local limit=LineLimit(key,size,gap)
    local perLine=math.max(1,math.floor((limit+gap)/(pitch+gap)))
    leading=leading or 0
    count=math.min(count,MAX_ICONS[key]-leading)
    local total=count+leading
    local primary=math.max(1,math.min(total,perLine)*(pitch+gap)-gap)
    local cross=math.max(1,math.ceil(total/perLine)*(pitch+gap)-gap)
    group.container:SetSize(p[6] and cross or primary,p[6] and primary or cross)
    if key=="bigDebuffs" or key=="importantDebuffs" or key=="debuffs" or key=="offensive" or key=="defensive" then
        -- Match the native chain's trailing gap and 1 px empty-bound marker.
        primary=total*(size+gap)+1
        cross=math.max(1,total>0 and size or 0)
        group.container:SetSize(p[6] and cross or primary,p[6] and primary or cross)
    end
    for i,record in ipairs(group.records) do
        record.button:SetShown(i<=count)
        if i<=count then
            SampleLayers(record)
            Style(record,key,styleValues)
            if preserveTimers and record.sampleTimerReady then
                -- A size/count slider only repacks these paused specimens.
            elseif record.suppressCountdown then
                -- Authored examples retain a paused swipe without creating
                -- numeric countdown artwork for these timer-free categories.
                local now=GetTime()
                local duration=math.min(100,now)
                record.cooldown:Pause()
                record.cooldown:SetCooldown(now-duration*.4,duration)
                record.cooldown:Show()
            else
                local seconds=index%2==0 and 3 or 35
                core.PaintPlateExampleTimer(record,seconds,styleValues[prefix..".countdownSize"],
                    values[COMMON..".countdownMode"]=="new" and seconds>5)
            end
            record.sampleTimerReady=true
            local along,across=((i-1+leading)%perLine)*(pitch+gap),math.floor((i-1+leading)/perLine)*(pitch+gap)
            local x,y=p[6] and across or along,p[6] and along or across
            record.button:ClearAllPoints()
            local anchor=p.flowAnchor or p[1]
            record.button:SetPoint(anchor,group.container,anchor,p[4]=="Left" and -x or x,p[5]=="Up" and y or -y)
        end
    end
end

local function SampleControl(set,group,active,preserveTimers)
    local values=SettingsFor(set.row)
    local bigValues=Values("bigDebuffs",values)
    if not set.control then
        local button=CreateFrame("Frame",nil,group.container)
        button:EnableMouse(false)
        set.control=Icons:Create(button,false)
        set.control.icon:SetTexture(ART[132219]) -- Kick
        set.control.sampleDispelType="None"
        set.control.raidRow=set.row
    end
    local record=set.control
    record.button:SetShown(active)
    if not active then return end
    SampleLayers(record)
    -- From the stored values, like every other specimen: a preview repaints
    -- before the live rows' change handler invalidates the recipe cache, and
    -- a kept picture must never be one drawn from the previous recipe.
    Style(record,"bigDebuffs",bigValues)
    local p=POSITIONS[Placement("bigDebuffs")]
    local anchor=p.flowAnchor or p[1]
    record.button:ClearAllPoints() record.button:SetPoint(anchor,group.container,anchor,0,0)
    if not preserveTimers or not record.sampleTimerReady then
        core.PaintPlateExampleTimer(record,3,bigValues[Prefix("bigDebuffs")..".countdownSize"],false)
        record.sampleTimerReady=true
    end
end

-- The stored settings a specimen is drawn from: this module's sections and
-- the shared one. A canonical section generation moves whenever one of its
-- stored values does, before any change callback runs, so equal stamps mean
-- equal settings. The style recipe cache cannot stand in for this: previews
-- repaint before the live rows' change handler invalidates it.
local sampleSections
local function SampleSettingsStamp()
    if not sampleSections then
        sampleSections={"core.shared"}
        for sectionID in pairs(module.descriptor.settings.sections) do sampleSections[#sampleSections+1]=sectionID end
    end
    local stamp=0
    for _,sectionID in ipairs(sampleSections) do
        local probe=core.facade.ProbeSeam.settings[sectionID]
        assert(probe and type(probe.generation)=="number",
            "BlitzFramesTwo Beta: canonical section generation is required")
        stamp=stamp+probe.generation
    end
    return stamp
end

function Auras:Preview(row,index,preserveTimers)
    local values=SettingsFor(row)
    -- Repeat the authored specimens across every sizing row, without querying
    -- live units or allocating a second set when a profile is revisited.
    index=(index-1)%8+1
    local set=row.raidAuraSamples
    local leading,leadingPlace=module.Objectives:Leading(row)
    local objective=leading and leading.frame
    local objectiveX,objectiveY=leading and leading.x,leading and leading.y
    local hostLevel=row.textHost:GetFrameLevel()+10
    local stamp=SampleSettingsStamp()
    -- A row returning to view, such as one the larger test bracket retained,
    -- still holds exactly these specimens when nothing they are drawn from has
    -- moved since they were last drawn in full: its venue's values, the
    -- stored settings, the specimen it repeats, the objective leading its
    -- chain and the level its layers stand on.
    -- Its paused timers, art, anchors and layers are already this picture.
    local drawn=set and set.drawn
    if drawn and drawn.values==values and drawn.stamp==stamp and drawn.index==index
        and drawn.objective==objective
        and drawn.objectivePlace==leadingPlace and drawn.objectiveX==objectiveX
        and drawn.objectiveY==objectiveY and drawn.hostLevel==hostLevel
        and set.host:GetFrameLevel()==hostLevel then
        set.host:Show()
        return
    end
    if set then set.drawn=nil end
    local previous={}
    if leading then previous[leadingPlace]=leading end
    local previousDebuff
    if set then set.host:SetFrameLevel(hostLevel) end
    for _,key in ipairs({"offensive","defensive","bigDebuffs","importantDebuffs","debuffs","healing"}) do
        Prefix(key)
        local isDebuff=TIER_ENABLE[key]~=nil
        local enabled=(isDebuff and TierEnabled(key,values) or not isDebuff and CategoryEnabled(key,values))
            and not (row.sample and row.sample.dead)
        if enabled and not set then set={host=Host(row,true),icons={},groups={},row=row} row.raidAuraSamples=set end
        local group=set and set.groups[key]
        if enabled and not group then group=SampleGroup(set,key,index) end
        if group then
            group.container:SetShown(enabled)
            if enabled then
                group.container:SetFrameLevel(set.host:GetFrameLevel()+1)
                local suppressNormal=TierEnabled("bigDebuffs",values) and (SAMPLE_COUNTS.bigDebuffs[index]>0 or SAMPLE_CONTROL[index])
                    or TierEnabled("importantDebuffs",values) and SAMPLE_COUNTS.importantDebuffs[index]>0
                group.container:SetAlpha(key=="debuffs" and suppressNormal and 0 or 1)
                local leading=key=="bigDebuffs" and SAMPLE_CONTROL[index] and 1 or 0
                local count=SAMPLE_COUNTS[key][index]
                if key=="debuffs" then
                    local filtered=values[COMMON..".debuffs.normalFilter"]=="dispellable"
                    if filtered then count=math.min(count,1) end
                    for _,record in ipairs(group.records) do
                        -- One authored dispellable example illustrates the
                        -- filter; no live aura data is queried for previews.
                        local example=filtered and EXAMPLES.debuffs[1] or record.sampleExample
                        record.icon:SetTexture(example.icon)
                        record.sampleDispelType=example.dispelType
                    end
                end
                SampleLayout(row,group,key,count,index,leading,preserveTimers)
                if key=="bigDebuffs" then SampleControl(set,group,leading==1,preserveTimers) end
                local place=Placement(key)
                if isDebuff then
                    local p=POSITIONS[place]
                    if not previousDebuff then
                        if not set.debuffAnchor then
                            set.debuffAnchor=CreateFrame("Frame",nil,set.host)
                            set.debuffAnchor:EnableMouse(false)
                        end
                        local largest,length=0,0
                        for _,tierKey in ipairs(DEBUFF_KEYS) do
                            if TierEnabled(tierKey,values) then
                                local size=core.PlateIconLayoutSize(Values(tierKey,values),Prefix(tierKey))
                                local gap=core.PlateIconSpacing(Values(tierKey,values),COMMON,Prefix(tierKey))
                                largest,length=math.max(largest,size),math.max(length,3*size+2*gap)
                            end
                        end
                        set.debuffAnchor:SetSize(p[6] and largest or length,p[6] and length or largest)
                        previous[place]=Position(set.debuffAnchor,set.host,key,previous[place],nil,values)
                        local point=p.flowAnchor or p[1]
                        group.container:ClearAllPoints()
                        group.container:SetPoint(point,set.debuffAnchor,point,0,0)
                    else
                        Chain(group.container,previousDebuff,p,true)
                    end
                    previousDebuff=group.container
                else previous[place]=Position(group.container,set.host,key,previous[place],nil,values) end
            else
                for _,record in ipairs(group.records) do record.button:Hide() end
                if key=="bigDebuffs" and set.control then set.control.button:Hide() end
            end
        end
    end
    if set then
        set.host:Show()
        set.drawn={values=values,stamp=stamp,index=index,objective=objective,
            objectivePlace=leadingPlace,objectiveX=objectiveX,objectiveY=objectiveY,hostLevel=hostLevel}
    end
end

-- A preview owner may bring a row's specimens in after the row itself. Their
-- host's opacity is that owner's to set; drawing them never changes it.
function Auras:PreviewAlpha(row,alpha)
    local set=row.raidAuraSamples
    if set then set.host:SetAlpha(alpha) end
end
