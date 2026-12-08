-- Page: Tally's page in the game's Settings, and its line in the Addon Compartment. Tally has nothing to set: the
-- page says what it changes.

-- A page in the game's Settings (Options > AddOns), drawn like the game's own: the title, the divider under it, then
-- short sections, each a gold heading over white text.
local page = CreateFrame("Frame")
page:Hide()

local title = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
title:SetPoint("TOPLEFT", 7, -22)
title:SetText("Tally")

local divider = page:CreateTexture(nil, "ARTWORK")
divider:SetAtlas("Options_HorizontalDivider", true)
divider:SetPoint("TOP", 0, -50)

local last -- the lowest line so far

-- A line under the last (or under the divider), as wide as the page. `template` is one of the game's font objects.
local function Line(template, text, gap)
    local line = page:CreateFontString(nil, "ARTWORK", template)
    line:SetJustifyH("LEFT")
    if last then
        line:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -(gap or 4))
    else
        line:SetPoint("TOPLEFT", 7, -70)
    end
    line:SetPoint("RIGHT", page, "RIGHT", -24, 0)
    line:SetText(text)
    last = line
    return line
end

Line("GameFontHighlight",
    "Tally changes how the game's experience and reputation bars look. There is nothing to set.")
Line("GameFontNormal", "Ticks", 18)
Line("GameFontHighlight", "Gone: the bar is one piece, not cut into segments.", 6)
Line("GameFontNormal", "Fill", 18)
Line("GameFontHighlight", "The game's cooldown bar texture, in each bar's own colour (experience, rested, " ..
    "reputation by standing, honor, artifact power) made a little calmer, so the white text reads better.", 6)
Line("GameFontNormal", "Click", 18)
Line("GameFontHighlight", "Left-click the main bar to cycle it between experience, reputation and gold. Gold fills " ..
    "the bar with what you gain this session, 10g at a time, then starts again; the middle says how much is left to " ..
    "the next 10g and the right how much you gain an hour. Spending is not taken off. A view with nothing to show " ..
    "(no faction watched) is skipped. Your choice is kept per character.", 6)
Line("GameFontNormal", "Text", 18)
Line("GameFontHighlight", "Fira Sans Bold (from Swatch), outlined, with a shadow. The experience and reputation " ..
    "bars say three things: on the left the level or the faction, in the middle how far is left to the next level " ..
    "or standing (-11.3K), on the right how much you gain an hour this session (5.2K); numbers in Fira Mono, " ..
    "a dash for none. They show when the game " ..
    "shows the bar's text: always if Show Text is on, otherwise when you point at the bar.", 6)

local category
if Settings and Settings.RegisterCanvasLayoutCategory then
    category = Settings.RegisterCanvasLayoutCategory(page, "Tally")
    Settings.RegisterAddOnCategory(category)
end

--------------------------------------------------------------------------------
-- The line in the game's Addon Compartment (the TOC names these three): a click opens this page, hovering says what
-- the addon does (its Notes).
--------------------------------------------------------------------------------

-- The game will not open its Settings for an addon in combat (ShowUIPanel refuses and says an addon was blocked), so a
-- click in combat opens the page once combat ends.
local combatWait
local function openWhenFree(id)
    if not (InCombatLockdown and InCombatLockdown() == true) then return Settings.OpenToCategory(id) end
    if not combatWait then
        combatWait = CreateFrame("Frame")
        combatWait:SetScript("OnEvent", function(self)
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            if self.id then Settings.OpenToCategory(self.id) end
        end)
    end
    combatWait.id = id
    combatWait:RegisterEvent("PLAYER_REGEN_ENABLED")
    print("|cff55ff55Tally|r settings open when combat ends")
end

function Tally_OnAddonCompartmentClick()
    if category then openWhenFree(category:GetID()) end
end

function Tally_OnAddonCompartmentEnter(addonName, button)
    local meta = C_AddOns and C_AddOns.GetAddOnMetadata
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    GameTooltip:SetText(meta and meta(addonName, "Title") or addonName)
    local notes = meta and meta(addonName, "Notes")
    if notes then GameTooltip:AddLine(notes, 1, 1, 1, true) end
    GameTooltip:Show()
end

function Tally_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end
