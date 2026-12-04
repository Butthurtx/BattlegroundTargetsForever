-- Battleground Targets Forever: media shipped with the addon, registered with
-- LibSharedMedia so the shipped profile looks the same for everyone.
local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
if not LSM then return end
local ROOT = "Interface\\AddOns\\BattlegroundTargetsForever\\Media\\"
LSM:Register("statusbar", "Vibrant", ROOT .. "Vibrant.tga")
