-- Luacheck settings for Tally: from the addon's root, `luacheck --std lua51 src tools`.
-- Lua 5.1 is the client's language. Lines are not limited: the addon's calls and comments run long on purpose.
std = "lua51"
max_line_length = false

-- the names the addon itself sets: its saved settings and its slash command
globals = {
    "TallyDB",
    "SLASH_TALLY1",
    SlashCmdList = { fields = { TALLY = { read_only = false } } }, -- (the one field the addon adds)
}

-- the game's own names, which the addon only reads (the client's API, frames and globals; Atelier is another addon's)
read_globals = {
    "Atelier",
    "C_CurrencyInfo",
    "C_Reputation",
    "CreateFrame",
    "EventRegistry",
    "FACTION_BAR_COLORS",
    "GameRulesUtil",
    "GameTooltip",
    "GetCursorPosition",
    "GetMaxPlayerLevel",
    "GetMinimapShape",
    "GetMoney",
    "GetTime",
    "GetXPExhaustion",
    "IsShiftKeyDown",
    "IsXPUserDisabled",
    "LibStub",
    "Minimap",
    "MinimalSliderWithSteppersMixin",
    "Settings",
    "STANDARD_TEXT_FONT",
    "UIParent",
    "UnitHonor",
    "UnitHonorLevel",
    "UnitHonorMax",
    "UnitLevel",
    "UnitXP",
    "UnitXPMax",
    "issecretvalue",
}
