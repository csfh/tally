-- Luacheck settings for Tally: from the addon's root, `luacheck src tools`.
std = "lua51"
max_line_length = 120
exclude_files = { "src/Libs/" }

globals = {
    "TallyDB",
    -- its line in the game's Addon Compartment (the TOC names these)
    "Tally_OnAddonCompartmentClick", "Tally_OnAddonCompartmentEnter", "Tally_OnAddonCompartmentLeave",
}

read_globals = { "InCombatLockdown",
    "Swatch", "StatusTrackingBarManager", "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer",
    "hooksecurefunc", "FACTION_RED_COLOR", "FACTION_ORANGE_COLOR", "FACTION_YELLOW_COLOR", "FACTION_GREEN_COLOR",
    "CreateFrame", "Settings", "C_AddOns", "GameTooltip",
    "StatusTrackingBarInfo", "UnitLevel", "UnitXP", "UnitXPMax", "GetTime", "LEVEL",
    "C_Reputation", "C_MajorFactions", "C_GossipInfo", "C_Timer",
    "GetMoney", "GetXPExhaustion", "EditModeManagerFrame", "GameRulesUtil", "EventRegistry",
}
