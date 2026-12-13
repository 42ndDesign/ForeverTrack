-- luacheck config for ForeverTrack (WoW client Lua 5.1)
std = "lua51"
max_line_length = false
exclude_files = { ".luarocks", "lua_modules", ".lua" }
-- 542: empty if branch. The slash handler uses `elseif cmd == "on" then -- fall through`.
ignore = { "542" }

-- Globals the addon defines
globals = {
  "ForeverTrackDB",
  "SlashCmdList",
  "SLASH_FOREVERTRACK1",
  "SLASH_FOREVERTRACK2",
}

-- WoW API the addon reads. Add new API calls here; an unknown global fails CI,
-- which is how typos like UnitIsDeadOrGost get caught.
read_globals = {
  "C_CreatureInfo", "C_EventUtils", "C_Minimap", "C_Spell", "C_Timer",
  "CreateFrame", "GameTooltip", "UIParent", "Settings",
  "GetNumTrackingTypes", "GetTrackingInfo", "SetTracking",
  "GetShapeshiftForm", "GetSpellCooldown", "GetSpellInfo", "GetTime",
  "InCombatLockdown", "IsInInstance", "IsShiftKeyDown", "IsStealthed",
  "InterfaceOptions_AddCategory", "InterfaceOptionsFrame_OpenToCategory",
  "UnitCastingInfo", "UnitChannelInfo", "UnitClass", "UnitCreatureType",
  "UnitExists", "UnitIsDeadOrGhost", "UnitOnTaxi",
  "issecretvalue", "wipe",
}

-- The test harness fakes the client, so it sets those globals.
files["tests/"] = {
  allow_defined_top = true,
  self = false, -- fake frame methods ignore self
}
