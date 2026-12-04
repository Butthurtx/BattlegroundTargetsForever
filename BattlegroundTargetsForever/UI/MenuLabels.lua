local _,private=...
local Scene=assert(private.MenuScene,"BlitzFramesTwo Beta: menu scenes required")
local Fits=assert(private.MenuFitting,"BlitzFramesTwo Beta: menu fitting required")
assert(type(issecretvalue)=="function"and private.NewMenuLabel==nil,
    "BlitzFramesTwo Beta: menu label owner already exists or public API missing")

function private.NewMenuLabel(parent,policy,included)
    local scene=Scene:Of(parent)
    assert(not issecretvalue(policy)and type(policy)=="table"and getmetatable(policy)==nil
        and not issecretvalue(included)and type(included)=="boolean"
        and type(parent.CreateFontString)=="function",
        "BlitzFramesTwo Beta: explicit menu label parent/recipe/inclusion required")
    local request={region={},revision={}}
    for key,value in pairs(policy)do
        assert(not issecretvalue(key)and key~="region"and key~="revision",
            "BlitzFramesTwo Beta: menu label region/revision belongs to model")
        request[key]=value
    end
    -- Sole canonical validation before native allocation. The validated copy
    -- also fences caller mutation during native creation/style callbacks.
    local desired=Fits:Snapshot({request})
    local recipe=desired[1];recipe.region,recipe.revision=nil,nil
    local label=parent:CreateFontString(nil,"OVERLAY")
    assert(not issecretvalue(label)and(type(label)=="table"or type(label)=="userdata"),
        "BlitzFramesTwo Beta: native menu label required")
    local registered,status
    do (function()
        assert(type(label.Hide)=="function"and type(label.SetText)=="function"
            and type(label.SetFont)=="function","BlitzFramesTwo Beta: native label sinks required")
        label:SetTextColor(.88,.91,.96,1)
        label:SetJustifyH("LEFT")
        label:SetShadowColor(0,0,0,1)
        label:SetShadowOffset(1,-1)
        registered,status=Scene:RegisterLabel(scene,label,recipe,included)
    end)() end

    if not registered then label:Hide();return nil,status end
    return label
end

-- Final managed menu copy. The raw factory registers/captures native SetText
-- BEFORE these UI-facing methods are installed; native Apply cannot recurse.
assert(private.NewMenuCopy==nil,"BlitzFramesTwo Beta: managed menu copy already exists")
function private.NewMenuCopy(parent,source,policy,included)
    assert(not issecretvalue(source)and type(source)=="string",
        "BlitzFramesTwo Beta: public authored menu source required")
    local scene=Scene:Of(parent)
    local value=private.facade.Locale:Resolve(source)
    local label,status=private.NewMenuLabel(parent,policy,included)
    if label==nil then return nil,status end
    do (function()
        Scene:SetText(scene,label,value)
        function label:SetText(text)return Scene:SetText(scene,self,text)end
        function label:GetText()return Scene:ReadPublic(scene,self)end
    end)() end

    return label
end