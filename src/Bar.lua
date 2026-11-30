-- Bar: the glue. Reads the game into a snapshot, asks Readings what to show, draws it with Build, lays the bar over the
-- stock status tracking bar, and takes the clicks.
--   left-click = next state, right-click = previous, shift-right-click on Gold per hour = reset its session.
--
-- The stock bar is only ever looked at: the bar is anchored to its main container (so it follows the container's Edit
-- Mode position and size) and covers it. Nothing of Blizzard's is hooked, hidden or changed. Its set of bars is closed
-- and its container hides itself when no stock bar applies (at max level with nothing watched), so the bar is its own
-- frame with its own visibility.

local _, Tally = ...
local Readings = Tally.Readings
local readable = Tally.readable

local LEVEL_ABOVE_STOCK = 10

local bar            -- the parts of the bar (Build.lua), once it exists
local readings       -- Readings.new(settings)
local current        -- the state shown now, nil for "No data"
local db

--------------------------------------------------------------------------------
-- The game, as a snapshot
--------------------------------------------------------------------------------

local function experienceOn()
    if IsXPUserDisabled and IsXPUserDisabled() then return false end
    if GameRulesUtil and GameRulesUtil.CanShowExperienceBar then
        return GameRulesUtil.CanShowExperienceBar() and true or false
    end
    local level, maximum = readable(UnitLevel("player")), readable(GetMaxPlayerLevel and GetMaxPlayerLevel())
    return level ~= nil and maximum ~= nil and level < maximum
end

local function watchedFaction()
    local data = C_Reputation and C_Reputation.GetWatchedFactionData and C_Reputation.GetWatchedFactionData()
    if type(data) ~= "table" then return nil end
    local name = readable(data.name)
    if type(name) ~= "string" or name == "" then return nil end
    local reaction = readable(data.reaction)
    local tint = reaction and FACTION_BAR_COLORS and FACTION_BAR_COLORS[reaction]
    return {
        name = name,
        standing = readable(data.currentStanding),
        lo = readable(data.currentReactionThreshold),
        hi = readable(data.nextReactionThreshold),
        label = reaction and _G["FACTION_STANDING_LABEL" .. reaction] or nil,
        color = tint and { tint.r, tint.g, tint.b } or nil,
    }
end

-- Honor, two ways. On the Forever (Classic-family) client honor is a currency, the Honor Points you hold (what the
-- Currency tab shows, read with C_CurrencyInfo.GetCurrencyInfo, see findHonorCurrency): the bar shows the points
-- and fills towards the currency's cap. That client also has the retail honor-level API (UnitHonor), but it stands at
-- level 1, 0 / 5,500 whatever you earn, so it is only the fallback for a client that has no honor currency.
local function honorNamed(name) return type(name) == "string" and name:find("[Hh]onor") ~= nil end

-- The Honor Points currency, and the id it was found under. On the Forever client it is 1792 (Constants HONOR_CURRENCY_ID:
-- Almanac's snapshot of the live client lists "Honor Points" as 1792, 2160 of 25,000), not the Classic id 1901. Both
-- ids are tried, 1792 first, and one is accepted only when the game answers with a currency named like honor; failing
-- that, whatever the Currency tab lists as honor. (The id is looked for rather than trusted: a wrong one reads as
-- "no honor".)
local function findHonorCurrency()
    local api = C_CurrencyInfo
    if not (api and api.GetCurrencyInfo) then return nil end
    local consts = _G.Constants and _G.Constants.CurrencyConsts
    local ids = { consts and consts.HONOR_CURRENCY_ID or 1792, consts and consts.CLASSIC_HONOR_CURRENCY_ID or 1901 }
    for _, id in ipairs(ids) do
        local ok, info = pcall(api.GetCurrencyInfo, id)
        if ok and type(info) == "table" and honorNamed(readable(info.name)) then return info, id end
    end
    if api.GetCurrencyListSize and api.GetCurrencyListInfo then
        local ok, size = pcall(api.GetCurrencyListSize)
        for index = 1, ok and type(size) == "number" and size or 0 do
            local listed, entry = pcall(api.GetCurrencyListInfo, index)
            if listed and type(entry) == "table" and not entry.isHeader and honorNamed(readable(entry.name)) then
                local id = readable(entry.currencyID)
                local full = id and select(2, pcall(api.GetCurrencyInfo, id))
                return type(full) == "table" and full or entry, id
            end
        end
    end
    return nil
end
Tally.findHonorCurrency = findHonorCurrency -- (for /tally honor and the tests)

local function honorCurrency()
    local info = findHonorCurrency()
    if not info then return nil end
    local points = readable(info.quantity)
    if type(points) ~= "number" or info.discovered == false then return nil end -- never earned any: nothing to show
    local cap = readable(info.maxQuantity)
    return { points = points, cap = type(cap) == "number" and cap > 0 and cap or nil }
end

local function honorInPlay()
    local points = honorCurrency()
    if points then return points end
    if UnitHonor and UnitHonorMax then
        local cur, total = readable(UnitHonor("player")), readable(UnitHonorMax("player"))
        if type(cur) == "number" and type(total) == "number" and total > 0 then
            return { cur = cur, total = total, level = UnitHonorLevel and readable(UnitHonorLevel("player")) or nil }
        end
    end
    return nil
end
Tally.honorInPlay = honorInPlay -- (for /tally honor and the tests)

-- Tally covers the stock main container exactly. The stock UI has a second one, SecondaryStatusTrackingBarContainer
-- (the reputation or honor bar when experience takes the main one), which Edit Mode lets you put anywhere: it is not
-- under Tally's bar, so it showed as an extra bar. While Tally is up, what the container draws is made see-through:
-- the bars inside it, its frame texture (BarFrameTexture) and the divider notches its pool makes. Their own alpha,
-- because the container's is what the stock fade animations drive, and the stock code never sets theirs. Nothing is
-- hidden, hooked or moved, and the page switch (or Edit Mode) gives it all back.
local function fade(part, alpha)
    if type(part) == "table" and part.SetAlpha then part:SetAlpha(alpha) end
end

local function tuckSecondary(hidden)
    local container = _G.SecondaryStatusTrackingBarContainer
    if type(container) ~= "table" then return end
    local alpha = hidden and 0 or 1
    if type(container.bars) == "table" then
        for _, stock in pairs(container.bars) do fade(stock, alpha) end
    end
    fade(container.BarFrameTexture, alpha)
    local dividers = container.HorizontalDividersPool
    if type(dividers) == "table" and dividers.EnumerateActive then
        for divider in dividers:EnumerateActive() do fade(divider, alpha) end
    end
end

local function secondaryHidden() return not (db and db.hideSecondary == false) end
Tally.tuckSecondary = function() tuckSecondary(secondaryHidden()) end -- (the page switch calls this)

function Tally.snapshot()
    local snapshot = { now = GetTime(), money = readable(GetMoney()) }
    if experienceOn() then
        snapshot.xp = {
            cur = readable(UnitXP("player")), total = readable(UnitXPMax("player")),
            level = readable(UnitLevel("player")), rested = GetXPExhaustion and readable(GetXPExhaustion()) or nil,
        }
    end
    snapshot.reputation = watchedFaction()
    snapshot.honor = honorInPlay()
    return snapshot
end

--------------------------------------------------------------------------------
-- Showing it
--------------------------------------------------------------------------------

function Tally.update()
    if not (bar and readings) then return end
    tuckSecondary(secondaryHidden() and bar.frame:IsShown())
    local snapshot = Tally.snapshot()
    current = readings.pick(snapshot, db.enabled, db.last)
    Tally.draw(bar, current and readings.read(current, snapshot) or Readings.NONE)
end

local function cycle(direction)
    if not readings then return end
    local key = readings.step(Tally.snapshot(), db.enabled, current, direction)
    if key then db.last = key end
    Tally.update()
end

function Tally.resetGold()
    if not readings then return end
    readings.resetGold(Tally.snapshot())
    Tally.update()
end

-- Over the stock main container if it can be read (it follows Edit Mode); otherwise a default place at the bottom.
local function place()
    local frame = bar.frame
    local container = _G.MainStatusTrackingBarContainer
    local width = container and container.GetWidth and container:GetWidth()
    frame:ClearAllPoints()
    if type(width) == "number" and width > 0 then
        frame:SetAllPoints(container)
    else
        frame:SetSize(_G.STATUS_BAR_CONTAINER_WIDTH or Tally.DEFAULT_SIZE[1],
            _G.STATUS_BAR_CONTAINER_HEIGHT or Tally.DEFAULT_SIZE[2])
        frame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 0)
    end
end

local function tooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(bar.label:GetText() or "", 1, 1, 1)
    GameTooltip:AddLine((bar.percent:GetText() or "") .. "   " .. (bar.numbers:GetText() or ""), 0.8, 0.8, 0.8)
    if (bar.extra:GetText() or "") ~= "" then GameTooltip:AddLine(bar.extra:GetText(), 0.7, 0.7, 0.78) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Left-click: next   Right-click: previous", 0.5, 0.5, 0.5)
    GameTooltip:AddLine("Shift-right-click (Gold/hr): reset session", 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

local function create()
    if bar then return end
    local container = _G.MainStatusTrackingBarContainer
    local level = (container and container.GetFrameLevel and container:GetFrameLevel() or 0) + LEVEL_ABOVE_STOCK
    bar = Tally.build(UIParent, level, "MEDIUM") -- as the stock container
    Tally.bar = bar
    Tally.offer(bar) -- (Atelier.lua)
    place()

    local frame = bar.frame
    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    frame:SetScript("OnClick", function(_, button)
        if button == "RightButton" and IsShiftKeyDown() and current == "gold" then
            Tally.resetGold()
        elseif button == "RightButton" then
            cycle(-1)
        else
            cycle(1)
        end
    end)
    frame:SetScript("OnEnter", tooltip)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Gold per hour changes with time: tick once a second, only while it is the state shown.
    local since = 0
    frame:SetScript("OnUpdate", function(_, elapsed)
        if current ~= "gold" then return end
        since = since + elapsed
        if since >= 1 then since = 0; Tally.update() end
    end)

    -- Edit Mode is how the stock bar is moved, and its selection frame sits under this one: step aside while it is
    -- open.
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("EditMode.Enter", function() frame:Hide(); tuckSecondary(false) end, Tally)
        EventRegistry:RegisterCallback("EditMode.Exit", function() place(); frame:Show(); Tally.update() end, Tally)
    end
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

local events = CreateFrame("Frame")
Tally.events = events
for _, event in ipairs({
    "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION",
    "PLAYER_LEVEL_UP", "UPDATE_FACTION", "HONOR_XP_UPDATE", "CURRENCY_DISPLAY_UPDATE", "PLAYER_MONEY", "ENABLE_XP_GAIN",
    "DISABLE_XP_GAIN", "PLAYER_MAX_LEVEL_UPDATE",
}) do
    pcall(events.RegisterEvent, events, event) -- an event this client lacks must not break the rest
end

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= "Tally" then return end
        db = Tally.db()
        readings = Readings.new(db)
    elseif not readings then
        return
    elseif event == "PLAYER_LOGIN" then
        create()
        readings.resetGold(Tally.snapshot())
        Tally.createMinimapButton() -- (Minimap.lua)
        Tally.registerSettings() -- (Page.lua)
        Tally.update()
    elseif event == "PLAYER_ENTERING_WORLD" then
        create()
        place() -- Edit Mode has laid the stock bar out by now
        Tally.update()
    else
        Tally.update()
    end
end)
