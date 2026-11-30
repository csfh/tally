-- Offline smoke test for Tally's bar: the addon's files loaded in Tally.toc order into a stub game (so a file missing
-- from the toc fails here), then the real events fired and the clicks made. It checks what ends up on the parts and,
-- above all, that the stock bar is only ever looked at.
--   lua5.1 tally/tools/test_bar.lua        (from anywhere)

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local addon = here .. "/../src/"
local passed, failed = 0, 0

local function check(ok, what)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end
end
local function is(got, want, what)
    check(got == want, ("%s: got %s, wanted %s"):format(what, tostring(got), tostring(want)))
end

local W = dofile(here .. "/world.lua")
local last, count = W.last, W.count
local function boot(config) return W.boot(config, addon) end

local function shownFill(bar)
    for key, fill in pairs(bar.fills) do if fill.shown then return key, fill end end
end

local FACTION = { name = "Stormwind", reaction = 4, currentStanding = 9500, currentReactionThreshold = 9000,
    nextReactionThreshold = 21000 }

--------------------------------------------------------------------------------
-- Loading, and what is on screen after login
--------------------------------------------------------------------------------

local w = boot()
check(w.tally.Readings and w.tally.build and w.tally.draw and w.tally.MEDIA, "every file in the toc loaded")
w.boot()
local bar = w.tally.bar
check(bar ~= nil, "the bar exists after login")
is(bar.frame.kind, "Button", "the bar is a button")
is(bar.frame.parent, w.env.UIParent, "the bar is a child of UIParent, not of Blizzard's frames")
is(last(bar.frame, "SetFrameStrata")[1], "MEDIUM", "strata MEDIUM, as the stock container")
is(bar.frame.level, 13, "frame level ten above the stock container")
is(last(bar.frame, "SetAllPoints")[1], w.container, "anchored over the stock main container")
check(last(bar.frame, "RegisterForClicks") ~= nil, "it takes clicks")

is(bar.label.text, "XP \194\183 LV 12", "experience label")
is(bar.percent.text, "24%", "experience percent")
is(bar.numbers.text, "1,200 / 5,000", "experience numbers")
is(bar.extra.text, "+800 rested", "rested note")
local key, fill = shownFill(bar)
is(key, "xp", "only the experience fill shows")
is(fill.value, 0.24, "experience fill value")
check(bar.rested.shown and bar.rested.value == 0.4, "the rested ghost reaches past the fill")
check(bar.spark.shown, "the spark rides the fill's edge")
local anchor = last(bar.spark, "SetPoint")
check(anchor and anchor[1] == "CENTER" and anchor[2] == fill.edge and anchor[3] == "RIGHT",
    "anchored to the right edge of the shown fill's own texture")
local border = last(bar.overlay, "SetBackdropBorderColor")
check(border and border[1] == 0.58 and border[3] == 0.55, "the border is tinted with the state's colour")
is(last(fill, "SetStatusBarColor")[1], 0.58, "the fill is tinted with the state's colour")

-- Swatch media
is(last(fill, "SetStatusBarTexture")[1], "SATIN", "the fill uses Swatch Satin")
is(last(bar.face, "SetTexture")[1], "INSET", "the face uses Swatch Inset")
is(last(bar.overlay, "SetBackdrop")[1].edgeFile, "BEVEL", "the border uses Swatch Bevel")
is(last(bar.gloss, "SetTexture")[1], "SHEEN", "the gloss uses Swatch Sheen")
is(last(bar.spark, "SetTexture")[1], "GLINT", "the spark uses Swatch Glint")
is(last(bar.label, "SetFont")[1], "FIRA", "the text uses Fira Sans Bold")

local plain = boot({ noMedia = true })
plain.boot()
local plainBar = plain.tally.bar
is(last(plainBar.fills.xp, "SetStatusBarTexture")[1], "Interface\\TargetingFrame\\UI-StatusBar",
    "without Swatch's files the fill is a plain Blizzard texture")
check(last(plainBar.face, "SetColorTexture") ~= nil, "and the face a flat colour")
is(last(plainBar.label, "SetFont")[1], "STANDARD", "and the text the standard font")

--------------------------------------------------------------------------------
-- The stock bar is only looked at
--------------------------------------------------------------------------------

local touched = {}
for name in pairs(w.container.calls) do touched[#touched + 1] = name end
table.sort(touched)
is(table.concat(touched, ","), "GetFrameLevel,GetWidth", "the stock container is only ever read (width and level)")

--------------------------------------------------------------------------------
-- The stock second bar: made see-through while Tally is up, given back on request and in Edit Mode
--------------------------------------------------------------------------------

local function alphas(secondary)
    local list = {}
    for i, stock in ipairs(secondary.bars) do list[i] = (last(stock, "SetAlpha") or {})[1] end
    return table.concat(list, ",")
end
local sb = boot({ secondaryBars = 3 })
sb.boot()
is(alphas(sb.game.secondary), "0,0,0", "the stock second bar's bars are see-through while Tally is up")
is(last(sb.game.secondary.BarFrameTexture, "SetAlpha")[1], 0, "its frame texture is see-through too")
local allDividers = true
for _, divider in ipairs(sb.game.secondary.dividers) do allDividers = allDividers and last(divider, "SetAlpha")[1] == 0 end
check(allDividers, "and so is every divider notch")
is(count(sb.game.secondary, "SetAlpha"), 0, "and the container's own alpha (the stock fade) is never touched")
is(count(sb.game.secondary, "Hide"), 0, "nor is the container hidden")
sb.registered["EditMode.Enter"]()
is(alphas(sb.game.secondary), "1,1,1", "Edit Mode gives them back")
is(last(sb.game.secondary.BarFrameTexture, "SetAlpha")[1], 1, "frame texture too")
is(last(sb.game.secondary.dividers[1], "SetAlpha")[1], 1, "dividers too")
sb.registered["EditMode.Exit"]()
is(alphas(sb.game.secondary), "0,0,0", "and leaving Edit Mode takes them away again")
sb.env.TallyDB.hideSecondary = false
sb.tally.update()
is(alphas(sb.game.secondary), "1,1,1", "the page switch off: the stock bar is left as it was")
local plain = boot({}) -- no second container at all (a client without one): nothing to tuck, nothing breaks
plain.boot()
check(plain.tally.bar ~= nil, "no second container: the bar is still made")

--------------------------------------------------------------------------------
-- Clicking through the states
--------------------------------------------------------------------------------

local c = boot({ faction = FACTION, honor = 400, honorLevel = 3 })
c.boot()
local cb = c.tally.bar
is(cb.label.text, "XP \194\183 LV 12", "starts on experience")
c.click("LeftButton")
is(cb.label.text, "REP \194\183 Stormwind \194\183 Friendly", "left-click goes to reputation")
is(cb.numbers.text, "500 / 12,000", "reputation numbers")
is(last(select(2, shownFill(cb)), "SetStatusBarColor")[2], 0.7, "reputation uses the standing's colour")
c.click("LeftButton")
is(cb.label.text, "HONOR \194\183 LV 3", "left-click goes to honor")
c.click("LeftButton")
is(cb.label.text, "GOLD/HR", "left-click goes to gold")
c.click("LeftButton")
is(cb.label.text, "XP \194\183 LV 12", "left-click wraps to experience")

-- the Classic client has no UnitHonor: honor is the currency
local k = boot({ classicHonor = true, honorCurrency = { name = "Honor Points", quantity = 12500, maxQuantity = 75000, discovered = true } })
k.boot()
local kb = k.tally.bar
k.click("LeftButton") -- reputation has no faction here, so the next state with data is honor
is(kb.label.text, "HONOR", "classic honor: left-click goes to honor")
is(kb.numbers.text, "12,500 / 75,000", "classic honor: the points and the cap")
is(kb.percent.text, "16%", "classic honor: the percent of the cap")
-- an id Tally knows but a client that uses the other one (1901): still found
local classic = boot({ classicHonor = true, honorId = 1901, honorCurrency = { name = "Honor Points", quantity = 300, maxQuantity = 0, discovered = true } })
classic.boot()
is(classic.tally.honorInPlay().points, 300, "honor found under the Classic id 1901 too")
-- the real client (a screenshot of it): the honor-level API is there but stuck at level 1, 0 / 5,500, and the
-- currency says 2,160 of 25,000: the currency is what the bar shows
local real = boot({ honor = 0, honorLevel = 1, honorCurrency = { name = "Honor Points", quantity = 2160, maxQuantity = 25000, discovered = true } })
real.boot()
local honorNow = real.tally.honorInPlay()
is(honorNow.points, 2160, "both honor sources present: the currency wins (points), found under 1792 as on the real client")
is(honorNow.cap, 25000, "both honor sources present: the currency wins (cap)")
check(honorNow.cur == nil, "both honor sources present: not the stuck honor level")
local none = boot({ classicHonor = true, honorCurrency = { name = "Honor Points", quantity = 0, maxQuantity = 0, discovered = false } })
none.boot()
check(none.tally.honorInPlay() == nil, "classic honor never earned (not discovered): nothing to show")
local silent = boot({ classicHonor = true })
silent.boot()
check(silent.tally.honorInPlay() == nil, "classic honor the game does not answer for: nothing to show")
local uncapped = boot({ classicHonor = true, honorCurrency = { name = "Honor Points", quantity = 777, maxQuantity = 0, discovered = true } })
uncapped.boot()
is(uncapped.tally.honorInPlay().points, 777, "classic honor without a cap: the points")
check(uncapped.tally.honorInPlay().cap == nil, "classic honor without a cap: no cap")
-- an id Tally does not know: the currency is found by name in the Currency tab's list
local listed = boot({ classicHonor = true, honorCurrencyId = 4242, honorCurrency = { name = "Honor Points", quantity = 2160, maxQuantity = 25000, discovered = true },
    currencyList = { { isHeader = true, name = "Player vs. Player" }, { isHeader = false, name = "Honor Points", currencyID = 4242 } } })
listed.boot()
is(listed.tally.honorInPlay().points, 2160, "honor found by name in the currency list when its id is unknown")
-- a currency of the known id that is not honor (another client's numbering) is not taken for it
local other = boot({ classicHonor = true, honorCurrency = { name = "Darkmoon Prize Ticket", quantity = 5, maxQuantity = 0, discovered = true } })
other.boot()
check(other.tally.honorInPlay() == nil, "a currency under the honor id that is not named like honor is not honor")
c.click("RightButton")
is(cb.label.text, "GOLD/HR", "right-click goes back (and wraps)")
is(c.env.TallyDB.last, "gold", "the state is remembered in the saved settings")

--------------------------------------------------------------------------------
-- Gold per hour
--------------------------------------------------------------------------------

check(select(1, shownFill(cb)) == "gold", "the gold fill is the one shown")
is(cb.percent.text, "--", "no rate in the warm-up")
c.game.time = c.game.time + 3600
c.game.money = c.game.money + 600000
local onUpdate = cb.frame.scripts.OnUpdate
onUpdate(cb.frame, 0.4)
is(cb.percent.text, "--", "the bar does not redraw before a second has passed")
onUpdate(cb.frame, 0.7)
is(cb.percent.text, "+60g 0s /hr", "one second later it redraws with the rate")
is(cb.numbers.text, "session +60g 0s", "and the session total")
c.game.shift = true
c.click("RightButton")
is(cb.numbers.text, "session +0c", "shift-right-click on gold resets the session")
c.game.shift = false
c.tally.resetGold()
is(cb.numbers.text, "session +0c", "so does Tally.resetGold (the page's button and /tally reset)")
local ticks = count(cb.percent, "SetText")
c.click("LeftButton") -- off gold: the clock stops redrawing
local after = count(cb.percent, "SetText")
onUpdate(cb.frame, 5)
is(count(cb.percent, "SetText"), after, "off the gold state the once-a-second redraw does nothing")
check(after > ticks, "(a click redraws)")

--------------------------------------------------------------------------------
-- Nothing to show, max level, switches
--------------------------------------------------------------------------------

local m = boot({ xpDisabled = true })
m.boot()
is(m.tally.bar.label.text, "GOLD/HR", "with experience off and nothing else, the bar lands on gold")
m.env.TallyDB.enabled.gold = false
m.tally.update()
is(m.tally.bar.label.text, "No data", "with every enabled state empty the bar says so")
check(select(1, shownFill(m.tally.bar)) == nil and not m.tally.bar.spark.shown, "and shows no fill or spark")
m.tally.bar.frame.scripts.OnClick(m.tally.bar.frame, "LeftButton")
is(m.tally.bar.label.text, "No data", "clicking with nowhere to go changes nothing")
m.env.TallyDB.enabled.gold = true
m.env.TallyDB.enabled.xp = false
m.tally.update()
is(m.tally.bar.label.text, "GOLD/HR", "a switched-off state is skipped")

local secret = boot({})
secret.game.xp = secret.game.secret
secret.boot()
is(secret.tally.bar.label.text, "GOLD/HR", "a secret value is no data, not an error")

--------------------------------------------------------------------------------
-- Where the bar sits
--------------------------------------------------------------------------------

local noWidth = boot({ containerWidth = 0 })
noWidth.boot()
local nf = noWidth.tally.bar.frame
check(count(nf, "SetAllPoints") == 0, "a container with no size is not anchored to")
local size, point = last(nf, "SetSize"), last(nf, "SetPoint")
check(size and size[1] == 571 and size[2] == 17, "the default spot has the stock container's size")
check(point and point[1] == "BOTTOM" and point[2] == noWidth.env.UIParent, "and sits at the bottom of the screen")
local missing = boot({ noContainer = true })
missing.boot()
check(last(missing.tally.bar.frame, "SetPoint") ~= nil, "no container at all gets the default spot too")

-- Edit Mode: step aside, come back and look again
w.registered["EditMode.Enter"]()
check(not bar.frame.shown, "the bar hides while Edit Mode is open (its selection frame must stay clickable)")
local placed = count(bar.frame, "SetAllPoints")
w.registered["EditMode.Exit"]()
check(bar.frame.shown and count(bar.frame, "SetAllPoints") == placed + 1, "and returns, placed again, when it closes")
touched = {}
for name in pairs(w.container.calls) do touched[#touched + 1] = name end
table.sort(touched)
is(table.concat(touched, ","), "GetFrameLevel,GetWidth",
    "the stock container was still only read, through Edit Mode too")

-- events before the addon's own settings are ready must not error
local early = boot()
early.fire("PLAYER_LOGIN")
early.fire("PLAYER_MONEY")
check(early.tally.bar == nil, "events before ADDON_LOADED do nothing")

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
