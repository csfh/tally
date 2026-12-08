-- Labels: the experience and reputation bars say three things instead of the game's one line.
--
--   left     text: "Level 42", or the watched faction's name
--   middle   how far to the next level or standing, as a negative number: -11.3K
--   right    the rate per hour this session: 5.2K
--
-- Numbers are short, with a capital K, M or B, in Fira Mono Bold; a number that comes to nothing (no gain yet,
-- nothing left to the next standing) is an em dash instead of 0. The game's own text (bar.OverlayFrame.Text) is the
-- middle label, so it keeps the game's place and its rule for showing: always if "Show text" (the xpBarText setting)
-- is on, otherwise on hover. The left and right labels are shown and hidden with it. Other bars (honor, artifact
-- power, house favor) keep the game's text.
--
-- The rates count from when Tally loaded (a /reload starts again), never over less than a minute, so one early kill
-- does not read as a huge rate. Experience adds up each gain (a level-up counts what was left of the old level).
-- Reputation compares the faction's whole progress with where it stood when Tally first saw it, so gains made while
-- another faction was watched count too.
--
-- Gold (for the main bar's gold view, View.lua) counts gains only, from the first PLAYER_ENTERING_WORLD: money spent is
-- not taken off, so the rate never goes below nothing. It is written in gold: two decimals under 100 (3.45), whole
-- under 1000 (312), short above (1.2K), cut not rounded.
--
-- The readings (Labels.read.experience/reputation/gold) give what a bar shows: its three labels, its fill (value of
-- max) and the game's fill atlas for its colour. The pure parts are on Tally.Labels for the tests.

local _, Tally = ...
local Labels = {}
Tally.Labels = Labels

Labels.MIN_ELAPSED = 60 -- seconds: a rate is never taken over less
Labels.TICK = 10        -- seconds between refreshes, so a rate falls while you are idle
Labels.INSET = 12       -- the left and right labels' distance from the bar's ends
Labels.GOLD_CYCLE = 100000 -- copper: the gold view's bar fills over 10g, then starts again

--------------------------------------------------------------------------------
-- Pure
--------------------------------------------------------------------------------

local DASH = "\226\128\148" -- (U+2014, the em dash)
Labels.DASH = DASH

local UNITS = { { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }

-- 950 -> "950", 12345 -> "12.3K", 20000 -> "20K", 123456 -> "123K", -11322 -> "-11.3K". Cut, not rounded up, so a
-- number never reads as the next unit (999999 is "999K", not "1000K").
function Labels.Short(n)
    local sign = n < 0 and "-" or ""
    n = math.abs(n)
    for _, unit in ipairs(UNITS) do
        if n >= unit[1] then
            local text
            if n >= unit[1] * 100 then
                text = tostring(math.floor(n / unit[1]))
            else
                local tenths = math.floor(n / (unit[1] / 10)) -- (whole tenths, so no float lands a hair under)
                text = (string.format("%d.%d", math.floor(tenths / 10), tenths % 10):gsub("%.0$", ""))
            end
            return sign .. text .. unit[2]
        end
    end
    return sign .. tostring(math.floor(n))
end


-- A number for a label: Short, or the em dash for one that comes to nothing.
function Labels.Number(n)
    local text = Labels.Short(n)
    if text == "0" or text == "-0" then
        return DASH
    end
    return text
end

-- An amount over `elapsed` seconds, per hour (never over less than MIN_ELAPSED).
function Labels.PerHour(amount, elapsed)
    return amount * 3600 / math.max(elapsed, Labels.MIN_ELAPSED)
end

-- Gold, from copper: -34500 -> "-3.45", 523000 -> "52.3", 3120000 -> "312", 12345678 -> "1.2K"; nothing -> the dash.
function Labels.Gold(copper)
    local abs = math.abs(copper)
    local sign = copper < 0 and "-" or ""
    local text
    if abs < 100 * 10000 then
        local hundredths = math.floor(abs / 100) -- (whole hundredths of a gold, so no float lands a hair under)
        text = string.format("%d.%02d", math.floor(hundredths / 100), hundredths % 100):gsub("0+$", ""):gsub("%.$", "")
    elseif abs < 1000 * 10000 then
        text = tostring(math.floor(abs / 10000))
    else
        text = Labels.Short(math.floor(abs / 10000))
    end
    if text == "0" then
        return DASH
    end
    return sign .. text
end

-- Money seen now (copper, at time `now`): adds any rise since last time to `track.gained`. The first reading is the
-- start: it counts nothing.
function Labels.MoneySeen(track, copper, now)
    if track.last == nil then
        track.last, track.t = copper, now
        return
    end
    if copper > track.last then
        track.gained = track.gained + (copper - track.last)
    end
    track.last = copper
end

-- The mode after `current` in `modes` that `available(mode)` allows, going round; `current` itself if it is the only
-- one; nil if none is.
function Labels.NextMode(modes, current, available)
    local at = 0
    for i, mode in ipairs(modes) do
        if mode == current then at = i end
    end
    for step = 1, #modes do
        local mode = modes[(at + step - 1) % #modes + 1]
        if available(mode) then
            return mode
        end
    end
    return nil
end

-- Experience seen now: adds the gain since last time to `track.gained`. A level-up counts what was left of the old
-- level plus what is had of the new one.
function Labels.XPSeen(track, level, xp, max)
    if track.level then
        if level > track.level then
            track.gained = track.gained + (track.max - track.xp) + xp
        elseif level == track.level and xp > track.xp then
            track.gained = track.gained + (xp - track.xp)
        end
    end
    track.level, track.xp, track.max = level, xp, max
end

--------------------------------------------------------------------------------
-- The game
--------------------------------------------------------------------------------

local start = GetTime()
local xpTrack = { gained = 0 }
local moneyTrack = { gained = 0 }
local repStart = {} -- [factionID .. kind] = { progress = whole progress when first seen, t = when }
local moneyReady = false -- (GetMoney is only trusted from the first PLAYER_ENTERING_WORLD)

-- Money now, once the game has said it: called on its events, and by the gold view before it reads.
function Labels.seeMoney()
    if moneyReady then
        Labels.MoneySeen(moneyTrack, GetMoney(), GetTime())
    end
end

local money = CreateFrame("Frame")
money:RegisterEvent("PLAYER_ENTERING_WORLD")
money:RegisterEvent("PLAYER_MONEY")
money:SetScript("OnEvent", function()
    moneyReady = true
    Labels.seeMoney()
end)

-- A faction's whole progress, as one number that only goes up as you gain: the kind of bar it is shown on, and the
-- amount. Standard and friendship standings are whole already; paragon's value adds up over its cycles; renown is
-- counted as levels times the level's size, plus what is earned in the level.
-- The friendship standing of a faction, or nil when it is not a friendship.
local function Friendship(id)
    local friend = C_GossipInfo and C_GossipInfo.GetFriendshipReputation and C_GossipInfo.GetFriendshipReputation(id)
    if friend and (friend.friendshipFactionID or 0) > 0 then
        return friend
    end
end

local function RepProgress(watched)
    local id, rep = watched.factionID, C_Reputation
    if rep.IsFactionParagonForCurrentPlayer and rep.IsFactionParagonForCurrentPlayer(id) then
        local value = rep.GetFactionParagonInfo(id)
        return "paragon", value
    end
    if rep.IsMajorFaction and rep.IsMajorFaction(id) and C_MajorFactions then
        local data = C_MajorFactions.GetMajorFactionData(id)
        if data then
            return "renown", data.renownLevel * data.renownLevelThreshold + data.renownReputationEarned
        end
    end
    local friend = Friendship(id)
    if friend then
        return "friend", friend.standing
    end
    return "standing", watched.currentStanding
end

local GAME = "UI-HUD-ExperienceBar-Fill-"
local BLUE = GAME .. "Reputation-Faction-Blue"
local BY_REACTION = { "Red", "Red", "Orange", "Yellow", "Green", "Green", "Green", "Green" }

-- Where a faction stands in its current level, as the game's reputation bar shows it (ReputationStatusBarMixin:Update,
-- branch for branch): value, max, and the game's fill atlas. A capped standing is a full bar.
local function RepLevel(watched)
    local id, rep = watched.factionID, C_Reputation
    local reaction, blue = watched.reaction, false
    local min, max, value = watched.currentReactionThreshold, watched.nextReactionThreshold, watched.currentStanding
    if rep.IsFactionParagonForCurrentPlayer and rep.IsFactionParagonForCurrentPlayer(id) then
        local current, threshold, _, pending = rep.GetFactionParagonInfo(id)
        min, max = 0, threshold
        if current and threshold then value = current % threshold end
        if pending and threshold then value = value + threshold end
        blue = rep.IsMajorFaction and rep.IsMajorFaction(id) or false
    elseif rep.IsMajorFaction and rep.IsMajorFaction(id) and C_MajorFactions then
        local data = C_MajorFactions.GetMajorFactionData(id)
        min, max = 0, data and data.renownLevelThreshold or 0
        blue = true
    else
        local friend = Friendship(id)
        if friend then
            if friend.nextThreshold then
                min, max, value = friend.reactionThreshold, friend.nextThreshold, friend.standing
            else
                min, max, value = 0, 1, 1
            end
            reaction = 5
        end
    end
    max, value = (max or 0) - (min or 0), (value or 0) - (min or 0)
    if max <= 0 then
        max, value = 1, 1
    end
    local atlas = blue and BLUE or (GAME .. "Reputation-Faction-" .. (BY_REACTION[reaction] or "Green"))
    return value, max, atlas
end

-- What a bar shows, or nil when there is nothing to show: { left, middle, right, value, max, atlas }.
Labels.read = {}

function Labels.read.experience()
    local level, xp, max = UnitLevel("player"), UnitXP("player"), UnitXPMax("player")
    if not max or max <= 0 then
        return nil
    end
    Labels.XPSeen(xpTrack, level, xp, max)
    local rested = type(GetXPExhaustion) == "function" and (GetXPExhaustion() or 0) > 0
    return {
        left = (LEVEL or "Level") .. " " .. level,
        middle = Labels.Number(math.min(xp - max, 0)),
        right = Labels.Number(Labels.PerHour(xpTrack.gained, GetTime() - start)),
        value = xp, max = max,
        atlas = GAME .. (rested and "Rested" or "Experience"),
    }
end

function Labels.read.reputation()
    local watched = C_Reputation and C_Reputation.GetWatchedFactionData()
    if not watched or (watched.factionID or 0) == 0 then
        return nil
    end
    local now = GetTime()
    local kind, progress = RepProgress(watched)
    local rate
    if progress then
        local key = watched.factionID .. kind
        local first = repStart[key]
        if not first then
            first = { progress = progress, t = now }
            repStart[key] = first
        end
        rate = Labels.Number(Labels.PerHour(progress - first.progress, now - first.t))
    end
    local value, max, atlas = RepLevel(watched)
    return {
        left = watched.name,
        middle = Labels.Number(-math.max(max - value, 0)),
        right = rate,
        value = value, max = max, atlas = atlas,
    }
end

function Labels.read.gold()
    Labels.seeMoney()
    local cycle = Labels.GOLD_CYCLE
    local inCycle = moneyTrack.gained % cycle
    local rate = moneyTrack.t and Labels.Gold(Labels.PerHour(moneyTrack.gained, GetTime() - moneyTrack.t)) or DASH
    return {
        left = "Gold",
        middle = Labels.Gold(inCycle - cycle),
        right = rate,
        value = inCycle, max = cycle,
        atlas = "Tally-Gold",
    }
end

local labelled = {} -- [bar] = { read = a Labels.read function, left = FontString, right = FontString }

local function Relabel(bar)
    local labels = labelled[bar]
    local shows = labels.read() or {}
    bar.OverlayFrame.Text:SetText(shows.middle or "")
    labels.left:SetText(shows.left or "")
    labels.right:SetText(shows.right or "")
end

local function FollowShown(bar)
    local labels, shown = labelled[bar], bar.OverlayFrame.Text:IsShown()
    labels.left:SetShown(shown)
    labels.right:SetShown(shown)
end

-- One of a bar's side labels, styled as Tally styles the game's text (`mono` for numbers).
function Labels.Side(parent, anchor, text, point, mono)
    local label = parent:CreateFontString(nil, "OVERLAY")
    label:SetFont(text:GetFont()) -- (Tally.lua has styled the game's text already)
    Tally.Style(label, nil, mono)
    label:SetTextColor(text:GetTextColor())
    label:SetJustifyH(point == "CENTER" and "CENTER" or point)
    local x = (point == "LEFT" and Labels.INSET) or (point == "RIGHT" and -Labels.INSET) or 0
    label:SetPoint(point, anchor, point, x, Tally.TEXT_Y)
    return label
end

local function Label(bar, read)
    local overlay = bar and bar.OverlayFrame
    if not (overlay and overlay.Text and overlay.CreateFontString and bar.StatusBar and bar.Update) then
        return
    end
    labelled[bar] = {
        read = read,
        left = Labels.Side(overlay, bar.StatusBar, overlay.Text, "LEFT"),
        right = Labels.Side(overlay, bar.StatusBar, overlay.Text, "RIGHT", true),
    }
    Tally.Style(overlay.Text, nil, true) -- the middle label is a number too
    hooksecurefunc(bar, "Update", Relabel)
    if bar.SetBarText then hooksecurefunc(bar, "SetBarText", Relabel) end -- (the game writing its text elsewhere)
    if bar.UpdateTextVisibility then hooksecurefunc(bar, "UpdateTextVisibility", FollowShown) end
    Relabel(bar)
    FollowShown(bar)
end

local bars = StatusTrackingBarInfo and StatusTrackingBarInfo.BarsEnum or { Reputation = 1, Experience = 4 }
local manager = StatusTrackingBarManager
local containers = (manager and manager.barContainers)
    or { MainStatusTrackingBarContainer, SecondaryStatusTrackingBarContainer }

for _, container in pairs(containers) do
    if type(container) == "table" and container.bars then
        Label(container.bars[bars.Experience], Labels.read.experience)
        Label(container.bars[bars.Reputation], Labels.read.reputation)
    end
end

if next(labelled) and C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(Labels.TICK, function()
        for bar in pairs(labelled) do Relabel(bar) end
    end)
end
