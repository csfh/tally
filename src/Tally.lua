-- Tally: changes how the game's experience and reputation bars look.
--
-- Fill: the game picks each bar's fill by atlas (StatusBar:SetBarTexture -> SetStatusBarTexture: experience, rested,
-- reputation by standing, honor, artifact power). After each pick Tally puts in the game's cooldown bar fill
-- (UI-HUD-CoolDownManager-Bar, Blizzard_CooldownViewer/CooldownViewer.xml), tinted with that fill's colour at 80% of
-- its saturation and brightness, so the white text reads better. A fill it does not know stays the game's.
--
-- Ticks: the game's divider frames (StatusBarDividerTemplate, atlas ui-hud-experiencebar-divider), drawn by
-- StatusTrackingBarContainerMixin:UpdateDividers into each tracking bar container's HorizontalDividersPool. They are
-- redrawn on every layout change (Edit Mode, gamepad UI), so Tally hides them after each redraw. It only hides frames:
-- no game value or function is replaced, and the pool itself is never written to.
--
-- Text: each bar's words (bar.OverlayFrame.Text) in Fira Sans Bold, Swatch's font from LibSharedMedia, at the game's
-- own size, outlined, with a shadow. Where the client does not know the font's file yet (Swatch was added without a
-- restart), the game's font stays and only the outline and the shadow are set. The game sets the words 1 px above the
-- bar's centre (StatusTrackingBarTemplate.xml); Tally sets them on the fill's centre and 1 px lower. Fira's line box
-- should be centred on its capitals (cap height 693 of 1000, box centre 335 above the baseline), but the game draws it
-- higher: a screenshot (2026-12-06) at 2.55 screen px a unit had the digits' centre 2.5 px above the fill's, so 1 unit.

local _, Tally = ...
Tally = Tally or {} -- (the tests load this file alone)

local TEXT_Y = -1 -- below the fill's centre, measured (see above)

local FILL = "UI-HUD-CoolDownManager-Bar"
local SATURATION, BRIGHTNESS = 0.8, 0.8

-- The colour of each of the game's fills. Reputation by standing: the game's own faction colours where the client
-- has them (FACTION_BAR_COLORS' FACTION_*_COLOR), else their classic values. Experience and rested: the classic bar's.
local GAME = "UI-HUD-ExperienceBar-Fill-"
local COLOURS = {
    [GAME .. "Experience"] = { 0.58, 0.0, 0.55 },
    [GAME .. "Rested"] = { 0.0, 0.39, 0.88 },
    [GAME .. "Reputation-Faction-Red"] = { "FACTION_RED_COLOR", 0.8, 0.3, 0.22 },
    [GAME .. "Reputation-Faction-Orange"] = { "FACTION_ORANGE_COLOR", 0.75, 0.27, 0.0 },
    [GAME .. "Reputation-Faction-Yellow"] = { "FACTION_YELLOW_COLOR", 0.9, 0.7, 0.0 },
    [GAME .. "Reputation-Faction-Green"] = { "FACTION_GREEN_COLOR", 0.0, 0.6, 0.1 },
    [GAME .. "Reputation-Faction-Blue"] = { 0.0, 0.39, 0.88 }, -- (renown and paragon: the game's blue bar)
    [GAME .. "Honor"] = { 0.9, 0.35, 0.05 },
    [GAME .. "ArtifactPower"] = { 0.9, 0.8, 0.5 },
    ["Tally-Gold"] = { 0.95, 0.72, 0.15 }, -- (the gold view's own: View.lua)
}

-- The colour for one of the game's fills, muted, or nil for a fill Tally does not know.
local function Colour(asset)
    local entry = type(asset) == "string" and COLOURS[asset]
    if not entry then
        return nil
    end
    local r, g, b
    if type(entry[1]) == "string" then
        local colour = _G[entry[1]]
        if type(colour) == "table" and colour.GetRGB then
            r, g, b = colour:GetRGB()
        else
            r, g, b = entry[2], entry[3], entry[4]
        end
    else
        r, g, b = entry[1], entry[2], entry[3]
    end
    local grey = 0.299 * r + 0.587 * g + 0.114 * b
    local function mute(c) return (grey + (c - grey) * SATURATION) * BRIGHTNESS end
    return mute(r), mute(g), mute(b)
end

Tally.Colour, Tally.FILL = Colour, FILL

local restyling = false

-- After the game puts in a fill (or, at load, for the one it already has): Tally's fill in that fill's colour.
local function Restyle(statusBar, asset)
    if restyling then
        return
    end
    local r, g, b = Colour(asset)
    if not r then
        return
    end
    restyling = true
    statusBar:SetStatusBarTexture(FILL)
    statusBar:SetStatusBarColor(r, g, b)
    restyling = false
end

local function HideTicks(container)
    local pool = container.HorizontalDividersPool
    if not pool then
        return
    end
    for divider in pool:EnumerateActive() do
        divider:Hide()
    end
end

-- A bar's text in Tally's look: Swatch's Fira Sans Bold (or, with `mono`, Fira Mono Bold) at the game's size,
-- outlined, with a shadow. (Labels.lua uses it too.)
Tally.Style = Swatch.Style
Tally.TEXT_Y = TEXT_Y

local function StyleText(bar)
    local text = bar.OverlayFrame and bar.OverlayFrame.Text
    if not text then
        return
    end
    Tally.Style(text)
    text:ClearAllPoints()
    text:SetPoint("CENTER", bar.StatusBar or bar.OverlayFrame, "CENTER", 0, TEXT_Y)
end

local manager = StatusTrackingBarManager
local containers = (manager and manager.barContainers)
    or { MainStatusTrackingBarContainer, SecondaryStatusTrackingBarContainer }

for _, container in pairs(containers) do
    if type(container) == "table" then
        if container.UpdateDividers then
            hooksecurefunc(container, "UpdateDividers", HideTicks)
            HideTicks(container) -- the first draw ran at the container's OnLoad, before Tally loaded
        end
        for _, bar in pairs(container.bars or {}) do
            StyleText(bar)
            local statusBar = bar.StatusBar
            if statusBar and statusBar.SetStatusBarTexture then
                hooksecurefunc(statusBar, "SetStatusBarTexture", Restyle)
                local texture = statusBar:GetStatusBarTexture()
                Restyle(statusBar, texture and texture:GetAtlas()) -- the fill the game put in before Tally loaded
            end
        end
    end
end
