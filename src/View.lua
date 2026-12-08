-- View: a left click on the main tracking bar cycles what it shows: experience, reputation, gold.
--
-- Tally lays its own bar in the main container (MainStatusTrackingBarContainer): the game's bar background, the
-- cooldown bar fill in the view's colour, and the three labels (Labels.lua). It sits where the game's bars do, at LOW
-- strata under the container's border (BarFrameTexture, MEDIUM), with only its labels above the border, as the
-- game's text is. While it shows, the container's own bars are faded out (alpha 0; the game never sets their alpha),
-- and back when it steps aside. Nothing else of theirs is changed or called. The view is the container's child, so it
-- fades and hides with it, and it takes no mouse: hovering still reaches the game's bar beneath (its tooltip, and
-- showing the text), and the click is heard through a hook on each of the game's bars (OnMouseUp, left button only,
-- never in Edit Mode).
--
--   experience   the level, what is left to the next one, experience an hour (only while you can gain experience)
--   reputation   the watched faction (only while one is watched)
--   gold         the gold gained this session filling the bar over 10g and starting again, what is left to the next
--                10g, gold an hour (always)
--
-- In Edit Mode the view steps aside and the game's own bar is there to arrange. A view that is not there is skipped.
-- The view chosen is kept per character (TallyDB.mode). The labels show when the
-- game shows the bar's text (always with Show Text on, otherwise on hover), following the game's shown bar.

local _, Tally = ...
local Labels = Tally.Labels

local MODES = { "experience", "reputation", "gold" }

local manager = StatusTrackingBarManager
local container = MainStatusTrackingBarContainer or (manager and manager.barContainers and manager.barContainers[1])
local bars = StatusTrackingBarInfo and StatusTrackingBarInfo.BarsEnum or { Reputation = 1, Experience = 4 }
local under = container and container.bars and container.bars[bars.Experience]
if not (under and under.StatusBar and under.OverlayFrame and under.OverlayFrame.Text and under.HookScript) then
    return
end

local wanted -- the view chosen (saved, or clicked to); nil: the first there is
local mode   -- the view shown: the one chosen, or the next there is while that one is not

local function available(m)
    if not (m and Labels.read[m]) then
        return false
    end
    if m == "experience" then
        if GameRulesUtil and GameRulesUtil.CanShowExperienceBar then
            return GameRulesUtil.CanShowExperienceBar() and Labels.read.experience() ~= nil
        end
        return Labels.read.experience() ~= nil
    end
    return Labels.read[m]() ~= nil
end
Tally.viewAvailable = available -- (the tests)

local view = CreateFrame("Frame", nil, container)
view:SetAllPoints(under.StatusBar)
view:SetFrameStrata("LOW") -- (the game's bars' strata: under the container's border)
view:SetFrameLevel(under:GetFrameLevel() + 5)
view:EnableMouse(false)
view:Hide() -- (until the saved view is known: ADDON_LOADED)

local background = view:CreateTexture(nil, "BACKGROUND")
background:SetAtlas("UI-HUD-ExperienceBar-Background")
background:SetAllPoints()

local fill = CreateFrame("StatusBar", nil, view)
fill:SetAllPoints()
fill:SetStatusBarTexture(Tally.FILL)

local words = CreateFrame("Frame", nil, view)
words:SetAllPoints()
words:SetFrameStrata("MEDIUM") -- (above the border, as the game's text is)
words:SetFrameLevel(container:GetFrameLevel() + 5)

local text = under.OverlayFrame.Text
local labels = {
    left = Labels.Side(words, view, text, "LEFT"),
    middle = Labels.Side(words, view, text, "CENTER", true),
    right = Labels.Side(words, view, text, "RIGHT", true),
}

local editing = false -- Edit Mode is open: the game's own bar is shown, to arrange

-- The container's own bars out of sight while the view is shown, back when it is not.
local function Show(on)
    view:SetShown(on)
    for _, bar in pairs(container.bars) do
        if type(bar) == "table" and bar.SetAlpha then bar:SetAlpha(on and 0 or 1) end
    end
end

local function Refresh()
    if editing then
        Show(false)
        return
    end
    if available(wanted) then
        mode = wanted
    else
        mode = Labels.NextMode(MODES, wanted, available)
    end
    local shows = mode and Labels.read[mode]()
    if not shows then
        Show(false)
        return
    end
    Show(true)
    fill:SetMinMaxValues(0, shows.max)
    fill:SetValue(shows.value)
    local r, g, b = Tally.Colour(shows.atlas)
    if r then fill:SetStatusBarColor(r, g, b) end
    labels.left:SetText(shows.left or "")
    labels.middle:SetText(shows.middle or "")
    labels.right:SetText(shows.right or "")
end
Tally.refreshView = Refresh -- (the tests)

local function Cycle()
    wanted = Labels.NextMode(MODES, mode, available)
    if TallyDB then TallyDB.mode = wanted end
    Refresh()
end

-- The labels follow the game's shown bar's text: shown always with Show Text on, otherwise on hover.
local function FollowShown(bar)
    if bar:IsShown() then
        words:SetShown(bar.OverlayFrame.Text:IsShown())
    end
end

for _, bar in pairs(container.bars) do
    if type(bar) == "table" and bar.HookScript then
        bar:HookScript("OnMouseUp", function(_, button)
            if button ~= "LeftButton" then return end
            local editMode = EditModeManagerFrame
            if editMode and editMode.IsEditModeActive and editMode:IsEditModeActive() then return end
            Cycle()
        end)
        if bar.UpdateTextVisibility and bar.OverlayFrame and bar.OverlayFrame.Text then
            hooksecurefunc(bar, "UpdateTextVisibility", FollowShown)
            if bar:IsShown() then FollowShown(bar) end
        end
    end
end

if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("EditMode.Enter", function() editing = true; Refresh() end, view)
    EventRegistry:RegisterCallback("EditMode.Exit", function() editing = false; Refresh() end, view)
end

local loaded = false -- ADDON_LOADED has come: TallyDB is there
local events = CreateFrame("Frame")
for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP",
        "UPDATE_EXHAUSTION", "UPDATE_FACTION", "PLAYER_MONEY" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= "Tally" then return end
        self:UnregisterEvent("ADDON_LOADED")
        TallyDB = type(TallyDB) == "table" and TallyDB or {} -- (filled in by the game only now: SavedVariables)
        for _, m in ipairs(MODES) do
            if TallyDB.mode == m then wanted = m end
        end
        loaded = true
    end
    if loaded then Refresh() end
end)

if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(Labels.TICK, function()
        if loaded then Refresh() end -- so a rate falls while you are idle
    end)
end
