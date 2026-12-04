-- Independent nameplate settings and option tabs; native plates are owned in Plates/.
local _, private = ...
private = private.modules.nameplates

local sections = { "nameplates.common", "nameplates.epicBattleground" }
local generations = { "settings.nameplates.common", "settings.nameplates.epicBattleground" }
local nameplatesTabs = {}
for index, key in ipairs({ "enemy", "auras", "auras2" }) do
    nameplatesTabs[index] = {
        ownerID = "nameplates", hostFeatureID = "nameplates", hostSurfaceKind = "plate",
        subTabID = key, fragmentID = "nameplates." .. key,
        routeOrder = 100 * index, fragmentOrder = 100,
        labelKey = "TAB_ENEMY_NAMEPLATES",
        constructorID = "nameplates.ui." .. key,
        reads = sections, writes = sections, generationSet = generations,
    }
end

nameplatesTabs[#nameplatesTabs+1]={ownerID="nameplates",hostFeatureID="nameplates",hostSurfaceKind="plate",
    subTabID="dueling",fragmentID="nameplates.dueling",routeOrder=500,fragmentOrder=100,
    labelKey="Dueling",constructorID="nameplates.ui.dueling",reads={},writes={},generationSet={}}
for index,key in ipairs({"enemy","auras","auras2"}) do
    nameplatesTabs[#nameplatesTabs+1]={ownerID="nameplates",hostFeatureID="nameplates",hostSurfaceKind="plate",
        subTabID=index==1 and "epicBattleground" or "epicBattleground."..key,fragmentID="nameplates.epicBattleground."..key,
        routeOrder=800+index*100,fragmentOrder=100,labelKey="TAB_ENEMY_NAMEPLATES",
        constructorID="nameplates.ui."..key,reads=sections,writes={"nameplates.epicBattleground"},generationSet=generations}
end
private.descriptor = {
    id = "nameplates", addonName = "BlitzFramesTwoForever", version = "2.1.0",
    api = { major = 1, minMinor = 27 }, kind = "hostFeature",
    conflicts = {},
    settings = private.settings, tabs = nameplatesTabs,
    channels = {}, drivers = {}, demand = { rules = {} },
}
