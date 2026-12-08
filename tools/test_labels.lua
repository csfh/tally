-- Tally's bar labels (Labels.lua) and the main bar's view cycled by a left click (View.lua), against a stub of the
-- game's tracking bars.
--   lua5.1 tools/test_labels.lua

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local passed, failed = 0, 0
local function check(ok, what)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end
end
local function is(got, want, what)
    check(got == want, ("%s: got %s, wanted %s"):format(what, tostring(got), tostring(want)))
end
local DASH = "\226\128\148"

-- the game, as far as Tally sees it
local game = { now = 1000, level = 42, xp = 5000, max = 20000, money = 0, tickers = {}, frames = {} }
game.watched = { factionID = 72, name = "Stormwind", reaction = 5, currentReactionThreshold = 9000,
    nextReactionThreshold = 21000, currentStanding = 16347 }

local function NewFontString()
    local t = { text = "", shown = true, points = {} }
    function t.GetFont(_) return "Fira.ttf", 10, "OUTLINE" end
    function t:SetFont(...) self.font = { ... } end
    function t.GetTextColor(_) return 1, 1, 1, 1 end
    function t.SetTextColor(_) end
    function t:SetJustifyH(j) self.justify = j end
    function t:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function t:SetText(s) self.text = s end
    function t:SetShown(on) self.shown = on and true or false end
    function t:IsShown() return self.shown end
    return t
end

-- a frame: events, scripts (and hooked ones), shown state, children
local function NewFrame(kind, parent)
    local f = { kind = kind, parent = parent, shown = true, events = {}, scripts = {}, hooks = {}, level = 1 }
    f.made = {}
    game.frames[#game.frames + 1] = f
    function f:RegisterEvent(e) self.events[e] = true end
    function f:UnregisterEvent(e) self.events[e] = nil end
    function f:SetScript(name, fn) self.scripts[name] = fn end
    function f:HookScript(name, fn) self.hooks[name] = fn end
    function f.SetAllPoints(_) end
    function f:SetFrameStrata(s) self.strata = s end
    function f:SetAlpha(a) self.alpha = a end
    function f:SetFrameLevel(n) self.level = n end
    function f:GetFrameLevel() return self.level end
    function f.EnableMouse(_) end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:SetShown(on) self.shown = on and true or false end
    function f:IsShown() return self.shown end
    function f.CreateTexture()
        return { SetAtlas = function() end, SetAllPoints = function() end, SetColorTexture = function() end }
    end
    function f:CreateFontString()
        local s = NewFontString()
        self.made[#self.made + 1] = s
        return s
    end
    function f:SetStatusBarTexture(t) self.texture = t end
    function f:SetMinMaxValues(a, b) self.min, self.max = a, b end
    function f:SetValue(v) self.value = v end
    function f:SetStatusBarColor(...) self.colour = { ... } end
    return f
end
local function fire(event, ...)
    for _, f in ipairs(game.frames) do
        if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end

-- a game bar: Update writes the text the game's way, the text is shown by the game's rule, a click reaches its hook
local function NewBar(kind)
    local bar = NewFrame("Frame")
    bar.StatusBar = NewFrame("StatusBar", bar)
    bar.OverlayFrame = NewFrame("Frame", bar)
    bar.OverlayFrame.Text = NewFontString()
    function bar:SetBarText(s) self.OverlayFrame.Text:SetText(s) end
    function bar:UpdateTextVisibility() self.OverlayFrame.Text:SetShown(game.showText) end
    if kind == "xp" then
        function bar:Update() self:SetBarText(("XP: %d/%d"):format(game.xp, game.max)) end
    else
        function bar:Update() self:SetBarText("game text") end
    end
    return bar
end
local function click(bar, button) bar.hooks.OnMouseUp(bar, button or "LeftButton") end

local styled, coloured = {}, {}
local env = {
    GetTime = function() return game.now end,
    UnitLevel = function() return game.level end,
    UnitXP = function() return game.xp end,
    UnitXPMax = function() return game.max end,
    GetXPExhaustion = function() return game.rested end,
    GetMoney = function() return game.money end,
    LEVEL = "Level",
    C_Reputation = {
        GetWatchedFactionData = function() return game.watched end,
        IsFactionParagonForCurrentPlayer = function(id) return game.paragon == id end,
        GetFactionParagonInfo = function() return game.paragonValue, 10000, nil, game.paragonPending end,
        IsMajorFaction = function(id) return game.major == id end,
    },
    C_MajorFactions = { GetMajorFactionData = function() return game.renown end },
    C_GossipInfo = { GetFriendshipReputation = function() return game.friend or { friendshipFactionID = 0 } end },
    C_Timer = { NewTicker = function(s, fn) game.tickers[#game.tickers + 1] = { s, fn } end },
    StatusTrackingBarInfo = { BarsEnum = { Reputation = 1, Experience = 4 } },
    EditModeManagerFrame = { IsEditModeActive = function() return game.editMode end },
    EventRegistry = { RegisterCallback = function(_, event, fn)
        game.callbacks = game.callbacks or {}
        game.callbacks[event] = fn
    end },
    CreateFrame = function(kind, _, parent) return NewFrame(kind, parent) end,
    hooksecurefunc = function(t, name, post)
        local orig = t[name]
        t[name] = function(...) orig(...); post(...) end
    end,
}
setmetatable(env, { __index = _G })

local xpBar, repBar, honorBar = NewBar("xp"), NewBar("rep"), NewBar("xp")
repBar.shown, honorBar.shown = false, false -- the main container shows the experience bar
local main = NewFrame("Frame")
main.bars = { [1] = repBar, [2] = honorBar, [4] = xpBar }
env.MainStatusTrackingBarContainer = main
env.StatusTrackingBarManager = { barContainers = { main } }

local ns = {
    Style = function(text, _, mono) styled[text] = mono and "mono" or "sans" end,
    TEXT_Y = -1,
    FILL = "UI-HUD-CoolDownManager-Bar",
    Colour = function(atlas) coloured[#coloured + 1] = atlas; return 1, 1, 1 end,
}
for _, file in ipairs({ "Labels.lua", "View.lua" }) do
    local chunk = assert(loadfile(here .. "/../src/" .. file))
    setfenv(chunk, env)
    chunk("Tally", ns)
end
local L = ns.Labels

--------------------------------------------------------------------------------
-- pure
--------------------------------------------------------------------------------

is(L.Short(950), "950", "under a thousand: as it is")
is(L.Short(12345), "12.3K", "thousands: one decimal, capital K")
is(L.Short(20000), "20K", "... no .0")
is(L.Short(123456), "123K", "from a hundred thousand: no decimal")
is(L.Short(999999), "999K", "never rounded up into the next unit")
is(L.Short(1250000), "1.2M", "millions: M")
is(L.Short(3e9), "3B", "billions: B")
is(L.Short(-11322), "-11.3K", "negative")
is(L.Number(0), DASH, "Number: nothing is the em dash")
is(L.Number(0.4), DASH, "... and so is less than one")
is(L.Number(-11322), "-11.3K", "... otherwise Short")

is(L.Gold(-34500), "-3.45", "gold: two decimals under 100g")
is(L.Gold(523000), "52.3", "... trailing zero dropped")
is(L.Gold(100000), "10", "... and the point with it")
is(L.Gold(3129900), "312", "... whole under 1000g")
is(L.Gold(12345678), "1.2K", "... short above")
is(L.Gold(99), DASH, "... under a hundredth of a gold: the dash")
is(L.Gold(-99999), "-9.99", "... cut, not rounded")

is(L.Gold(2900), "0.29", "... 0.29g exactly (a float would say 0.28)")
local wrong
for c = 1, 99999 do
    local want = string.format("%d.%02d", math.floor(c / 100), c % 100):gsub("0+$", ""):gsub("%.$", "")
    if c < 10000 and L.Gold(c * 100) ~= want then wrong = wrong or c end
end
is(wrong, nil, "... every hundredth under 100g reads exactly")
wrong = nil
for k = 10, 999 do
    local want = (string.format("%d.%d", math.floor(k / 10), k % 10):gsub("%.0$", "")) .. "K"
    if L.Short(k * 100) ~= want then wrong = wrong or k end
end
is(wrong, nil, "Short: every tenth of a K under 100K reads exactly")

is(L.PerHour(1000, 1800), 2000, "per hour")
is(L.PerHour(1000, 5), 60000, "never over less than a minute")
local t = { gained = 0 }
L.XPSeen(t, 10, 100, 1000)
L.XPSeen(t, 10, 400, 1000)
is(t.gained, 300, "experience gained adds up")
L.XPSeen(t, 11, 50, 1200)
is(t.gained, 950, "a level-up counts the rest of the old level")
local m = { gained = 0 }
L.MoneySeen(m, 5000, 10)
is(m.gained, 0, "money: the first reading is the start")
is(m.t, 10, "... and when")
L.MoneySeen(m, 8000, 20)
L.MoneySeen(m, 2000, 30)
L.MoneySeen(m, 2500, 40)
is(m.gained, 3500, "... rises add up, spending is not taken off")

local MODES = { "experience", "reputation", "gold" }
local all = function() return true end
is(L.NextMode(MODES, "experience", all), "reputation", "cycle: the next")
is(L.NextMode(MODES, "gold", all), "experience", "... round again")
is(L.NextMode(MODES, nil, all), "experience", "... from nothing: the first")
is(L.NextMode(MODES, "experience", function(x) return x ~= "reputation" end), "gold", "... skipping one not there")
is(L.NextMode(MODES, "gold", function(x) return x == "gold" end), "gold", "... the only one: itself")
is(L.NextMode(MODES, "gold", function() return false end), nil, "... none: nil")

--------------------------------------------------------------------------------
-- the labels on the game's bars
--------------------------------------------------------------------------------

local xpLeft, xpRight = xpBar.OverlayFrame.made[1], xpBar.OverlayFrame.made[2]
is(#xpBar.OverlayFrame.made, 2, "two labels made on the experience bar")
is(xpLeft.points[1][1], "LEFT", "the left one at the bar's left end")
is(xpLeft.points[1][2], xpBar.StatusBar, "... on the bar")
is(xpLeft.points[1][4], 12, "... a little in")
is(xpLeft.points[1][5], -1, "... as low as the middle one")
is(xpRight.points[1][1], "RIGHT", "the right one at the right end")
is(xpRight.justify, "RIGHT", "... right-aligned")
is(styled[xpLeft], "sans", "the left label (text) in Fira Sans")
is(styled[xpRight], "mono", "the right label (a number) in Fira Mono")
is(styled[xpBar.OverlayFrame.Text], "mono", "the middle label (a number) in Fira Mono")
is(styled[honorBar.OverlayFrame.Text], nil, "other bars' text is left as Tally.lua styled it")

xpBar:Update()
is(xpLeft.text, "Level 42", "left: the level")
is(xpBar.OverlayFrame.Text.text, "-15K", "middle: what is left to the level")
is(xpRight.text, DASH, "right: no gain yet is the dash")
game.now, game.xp = game.now + 1800, 9000
xpBar:Update()
is(xpBar.OverlayFrame.Text.text, "-11K", "... after a gain")
is(xpRight.text, "8K", "right: 4000 in half an hour is 8K an hour")
game.level, game.xp, game.max = 43, 1000, 22000
xpBar:Update()
is(xpLeft.text, "Level 43", "a level up: the new level")
is(xpRight.text, "32K", "... and the rest of the old level counts")

local repLeft, repRight = repBar.OverlayFrame.made[1], repBar.OverlayFrame.made[2]
repBar:Update()
is(repLeft.text, "Stormwind", "reputation left: the faction")
is(repBar.OverlayFrame.Text.text, "-4.6K", "middle: what is left to the next standing, from the game's numbers")
game.watched.currentStanding = 18347
game.now = game.now + 1800
repBar:Update()
is(repRight.text, "2K", "right: 2000 in an hour since the faction was first seen")
game.watched.nextReactionThreshold = 9000 -- capped: nothing to the next
repBar:Update()
is(repBar.OverlayFrame.Text.text, DASH, "capped: the dash")
game.watched = nil
repBar:Update()
check(repBar.OverlayFrame.Text.text == "" and repLeft.text == "" and repRight.text == "", "no faction watched: blank")
honorBar:Update()
is(honorBar.OverlayFrame.Text.text, "XP: 1000/22000", "the honor bar keeps the game's text")
is(#honorBar.OverlayFrame.made, 0, "... and gets no labels")

-- the reputation reading for each kind of faction
local function watch()
    return { factionID = 72, name = "Stormwind", reaction = 5, currentReactionThreshold = 9000,
        nextReactionThreshold = 21000, currentStanding = 16347 }
end
game.watched = watch()
local r = L.read.reputation()
is(r.value .. "/" .. r.max, "7347/12000", "standard: within the standing")
is(r.atlas, "UI-HUD-ExperienceBar-Fill-Reputation-Faction-Green", "... in the standing's colour")
game.watched.reaction = 3
is(L.read.reputation().atlas, "UI-HUD-ExperienceBar-Fill-Reputation-Faction-Orange", "... unfriendly: orange")
game.paragon, game.paragonValue = 72, 23500
r = L.read.reputation()
is(r.value .. "/" .. r.max, "3500/10000", "paragon: the value in its cycle")
game.paragonPending = true
is(L.read.reputation().middle, DASH, "... a reward waiting: nothing left, the dash")
game.paragon, game.paragonPending = nil, nil
game.major, game.renown = 72, { renownLevel = 4, renownLevelThreshold = 2500, renownReputationEarned = 100 }
game.watched.currentStanding = 1200
game.watched.currentReactionThreshold = 0
r = L.read.reputation()
is(r.max, 2500, "renown: the level's size")
is(r.atlas, "UI-HUD-ExperienceBar-Fill-Reputation-Faction-Blue", "... in blue")
game.major, game.renown = nil, nil
game.friend = { friendshipFactionID = 9, reactionThreshold = 100, nextThreshold = 600, standing = 350 }
r = L.read.reputation()
is(r.value .. "/" .. r.max, "250/500", "friendship: within the rank")
game.friend.nextThreshold = nil
r = L.read.reputation()
is(r.value .. "/" .. r.max, "1/1", "... the top rank: a full bar")
game.friend = nil
game.watched = watch()

--------------------------------------------------------------------------------
-- the view on the main bar
--------------------------------------------------------------------------------

-- the view: the frame Tally made on the main container, with its fill and its words
local view, fill, words
for _, f in ipairs(game.frames) do
    if f.parent == main and f.kind == "Frame" then view = f end
end
for _, f in ipairs(game.frames) do
    if f.parent == view and f.kind == "StatusBar" then fill = f end
    if f.parent == view and f.kind == "Frame" then words = f end
end
check(view and fill and words, "a view is laid over the main bar")
is(view.strata, "LOW", "... at the game's bars' strata, under the container's border")
is(words.strata, "MEDIUM", "... its words above the border, as the game's text is")
check(words.level > main.level, "... over the container (and its border)")
is(fill.texture, "UI-HUD-CoolDownManager-Bar", "... with Tally's fill")
local vLeft, vMiddle, vRight = words.made[1], words.made[2], words.made[3]
check(not view.shown, "hidden until the saved view is known")

env.TallyDB = { mode = "gold" }
fire("ADDON_LOADED", "Other")
check(not view.shown, "another addon's ADDON_LOADED: still waiting")
fire("ADDON_LOADED", "Tally")
check(view.shown, "Tally's: shown")
check(xpBar.alpha == 0 and repBar.alpha == 0 and honorBar.alpha == 0, "... the game's bars faded out under it")
is(vLeft.text, "Gold", "the saved view: gold")
is(vMiddle.text, "-10", "before the first PLAYER_ENTERING_WORLD: a whole 10g to go")
is(vRight.text, DASH, "... and no rate")
is(styled[vMiddle], "mono", "the numbers in Fira Mono")
is(styled[vLeft], "sans", "the name in Fira Sans")
is(coloured[#coloured], "Tally-Gold", "in gold")

game.money = 1000000 -- 100g
fire("PLAYER_ENTERING_WORLD")
is(vMiddle.text, "-10", "the purse when the world is entered is the start, not a gain")
game.money = 1035000
game.now = game.now + 1800
fire("PLAYER_MONEY")
is(vMiddle.text, "-6.5", "3.5g gained: 6.5g to the next 10g")
is(fill.value .. "/" .. fill.max, "35000/100000", "... the bar a third full")
is(vRight.text, "7", "... 3.5g in half an hour is 7g an hour")
game.money = 985000
fire("PLAYER_MONEY")
is(vMiddle.text, "-6.5", "spending takes nothing off")
game.money = 1065000
fire("PLAYER_MONEY")
is(fill.value, 15000, "past 10g the bar starts again")
is(vMiddle.text, "-8.5", "... 8.5g to the next")

-- clicks
click(xpBar)
is(vLeft.text, "Level 43", "a left click: on to experience")
is(env.TallyDB.mode, "experience", "... kept")
is(coloured[#coloured], "UI-HUD-ExperienceBar-Fill-Experience", "... in the experience colour")
game.rested = 500
fire("UPDATE_EXHAUSTION")
is(coloured[#coloured], "UI-HUD-ExperienceBar-Fill-Rested", "rested: the rested colour")
click(xpBar, "RightButton")
is(vLeft.text, "Level 43", "a right click: nothing")
game.editMode = true
click(xpBar)
is(vLeft.text, "Level 43", "in Edit Mode: nothing")
game.editMode = false
click(repBar)
is(vLeft.text, "Stormwind", "the next: reputation (a click on whichever game bar is shown)")
is(fill.value .. "/" .. fill.max, "7347/12000", "... its standing")
click(xpBar)
is(vLeft.text, "Gold", "then gold")
game.watched = nil
click(xpBar)
click(xpBar)
is(vLeft.text, "Gold", "no faction watched: reputation is skipped")
is(env.TallyDB.mode, "gold", "... round to gold again")

-- a chosen view that goes away and comes back
game.watched = watch()
click(xpBar)
click(xpBar)
is(vLeft.text, "Stormwind", "reputation chosen")
game.watched = nil
fire("UPDATE_FACTION")
is(vLeft.text, "Gold", "the faction no longer watched: the next there is")
is(env.TallyDB.mode, "reputation", "... reputation stays the choice")
game.watched = watch()
fire("UPDATE_FACTION")
is(vLeft.text, "Stormwind", "watched again: back to reputation")

-- Edit Mode: the view steps aside for the game's bar
game.callbacks["EditMode.Enter"]()
check(not view.shown, "Edit Mode open: the view is hidden")
check(xpBar.alpha == 1 and repBar.alpha == 1, "... and the game's bars back")
fire("PLAYER_MONEY")
check(not view.shown, "... and stays hidden on updates")
game.callbacks["EditMode.Exit"]()
check(view.shown, "Edit Mode closed: back")
is(xpBar.alpha, 0, "... the game's bars faded again")

-- the words follow the shown game bar's text
game.showText = false
repBar:UpdateTextVisibility()
check(words.shown, "a hidden game bar's text changes nothing")
xpBar:UpdateTextVisibility()
check(not words.shown, "the shown bar's text hidden (off hover): the view's words too")
game.showText = true
xpBar:UpdateTextVisibility()
check(words.shown, "... and shown with it")

-- the rates fall while idle
is(#game.tickers, 2, "slow tickers refresh the labels and the view")

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
