-- Tally against a stub of the game's tracking bars: the ticks hidden after every redraw, and the bars' text in
-- Fira Sans Bold, outlined, with a shadow.
--   lua5.1 tools/test_tally.lua

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local file = here .. "/../src/Tally.lua"
local passed, failed = 0, 0
local function check(ok, what)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end
end
local function is(got, want, what)
    check(got == want, ("%s: got %s, wanted %s"):format(what, tostring(got), tostring(want)))
end

local FIRA = "Interface\\AddOns\\Swatch\\Media\\Fonts\\FiraSans-Bold.ttf"

local function NewFrame()
    local f = { shown = false }
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    return f
end
local function NewPool()
    local p = { active = {}, inactive = {} }
    function p:Acquire() local f = table.remove(self.inactive) or NewFrame(); self.active[f] = true; return f end
    function p:ReleaseAll()
        for f in pairs(self.active) do f:Hide(); self.active[f] = nil; table.insert(self.inactive, f) end
    end
    function p:EnumerateActive() return next, self.active, nil end
    return p
end
-- (the shape of StatusTrackingBarContainerMixin:UpdateDividers, StatusTrackingManagerOverrides.lua:98)
local function UpdateDividers(self, n)
    if not self.HorizontalDividersPool then self.HorizontalDividersPool = NewPool() end
    self.HorizontalDividersPool:ReleaseAll()
    for _ = 1, n - 1 do self.HorizontalDividersPool:Acquire():Show() end
end
-- a bar's text, in the game's TextStatusBarText (Friz Quadrata 10, outlined, no shadow)
local function NewText()
    local t = { font = "Fonts\\FRIZQT__.TTF", size = 10, flags = "OUTLINE", shadow = { 0, 0, 0, 0 }, offset = { 0, 0 } }
    function t:GetFont() return self.font, self.size, self.flags end
    function t:SetFont(font, size, flags) self.font, self.size, self.flags = font, size, flags end
    function t:SetShadowColor(r, g, b, a) self.shadow = { r, g, b, a } end
    function t:SetShadowOffset(x, y) self.offset = { x, y } end
    function t:GetShadowOffset() return self.offset[1], self.offset[2] end
    t.points = { { "CENTER", nil, "CENTER", 0, 1 } } -- the game's: 1 px above the centre
    function t:ClearAllPoints() self.points = {} end
    function t:SetPoint(...) self.points[#self.points + 1] = { ... } end
    return t
end
-- a bar's fill, as the game's StatusBar has it: the texture it was given (a file or an atlas) and its colour
local function NewStatusBar(atlas)
    local b = { colour = { 1, 1, 1 }, sets = 0 }
    b.texture = { GetAtlas = function() return b.atlas end }
    function b:SetStatusBarTexture(asset) self.atlas = asset; self.sets = self.sets + 1 end
    function b:GetStatusBarTexture() return self.texture end
    function b:SetStatusBarColor(r, g, bl) self.colour = { r, g, bl } end
    b.atlas = atlas
    return b
end
local function NewContainer(bars)
    local c = { UpdateDividers = UpdateDividers, bars = {} }
    for i = 1, bars do
        local fill = i == 1 and "UI-HUD-ExperienceBar-Fill-Experience" or nil
        c.bars[i] = { OverlayFrame = { Text = NewText() }, StatusBar = NewStatusBar(fill) }
    end
    c.bars[bars + 1] = {} -- a bar without text: left alone
    c:UpdateDividers(20)
    return c
end
local function shownTicks(c)
    local n = 0
    for f in pairs(c.HorizontalDividersPool.active) do if f.shown then n = n + 1 end end
    return n
end

local function boot(lsm)
    _G.hooksecurefunc = function(t, name, post)
        local orig = t[name]
        t[name] = function(...) orig(...); post(...) end
    end
    _G.FACTION_GREEN_COLOR = { GetRGB = function() return 0.0, 0.6, 0.1 end }
    lsm.MediaType, lsm.LOCALE_BIT_western, lsm.LOCALE_BIT_ruRU, lsm.Register = { FONT = "font" }, 1, 2, function() end
    _G.LibStub = function() return lsm end
    local main, second = NewContainer(6), NewContainer(6)
    _G.StatusTrackingBarManager = { barContainers = { main, second } }
    assert(loadfile(here .. "/../../swatch/src/Swatch.lua"))("Swatch", {}) -- (Tally depends on it)
    dofile(file)
    return main, second
end

local fetched
local lsm = { Fetch = function(_, kind, name, noDefault)
    if kind == "font" and name == "Fira Sans Bold" then fetched = { kind, name, noDefault } end
    return (kind == "font" and name == "Fira Sans Bold") and FIRA or nil
end }

-- with Swatch's font known
local main, second = boot(lsm)
is(fetched[2], "Fira Sans Bold", "Swatch's font is asked for by name")
is(fetched[3], true, "... with no stand-in from LibSharedMedia")
is(shownTicks(main) + shownTicks(second), 0, "the ticks are hidden at load")
main:UpdateDividers(20); second:UpdateDividers(30)
is(shownTicks(main) + shownTicks(second), 0, "... and after a redraw")
for i, c in ipairs({ main, second }) do
    local text = c.bars[1].OverlayFrame.Text
    is(text.font, FIRA, "bar text in Fira Sans Bold (container " .. i .. ")")
    is(text.size, 10, "... at the game's size")
    is(text.flags, "OUTLINE", "... outlined")
    is(text.shadow[4], 1, "... with a black shadow")
    check(text.offset[1] == 1 and text.offset[2] == -1, "... down and right")
    is(#text.points, 1, "... with one anchor")
    local p = text.points[1]
    check(p[1] == "CENTER" and p[2] == c.bars[1].StatusBar and p[3] == "CENTER" and p[4] == 0 and p[5] == -1,
        "... on the fill's centre, 1 unit lower")
end
check(main.bars[6].OverlayFrame.Text.font == FIRA, "every bar's text")

-- the fill: the cooldown bar's, in the game fill's colour, muted
local FILL = "UI-HUD-CoolDownManager-Bar"
local function near(a, b) return math.abs(a - b) < 0.001 end
local function muted(r, g, b)
    local grey = 0.299 * r + 0.587 * g + 0.114 * b
    local function m(c) return (grey + (c - grey) * 0.8) * 0.8 end
    return m(r), m(g), m(b)
end
local xp = main.bars[1].StatusBar
is(xp.atlas, FILL, "the fill the game put in before Tally loaded is replaced")
local r, g, b = muted(0.58, 0.0, 0.55)
check(near(xp.colour[1], r) and near(xp.colour[2], g) and near(xp.colour[3], b),
    "... tinted the experience colour, muted")
local rep = main.bars[2].StatusBar
is(rep.atlas, nil, "a bar with no fill yet is left")
rep:SetStatusBarTexture("UI-HUD-ExperienceBar-Fill-Reputation-Faction-Green")
is(rep.atlas, FILL, "the game's reputation fill is replaced as it is put in")
r, g, b = muted(0.0, 0.6, 0.1)
check(near(rep.colour[1], r) and near(rep.colour[2], g) and near(rep.colour[3], b), "... in the game's green, muted")
check(rep.colour[2] < 0.6 * 0.81, "... darker than the game's")
rep:SetStatusBarTexture("UI-HUD-ExperienceBar-Fill-Reputation-Faction-Red")
r, g, b = muted(0.8, 0.3, 0.22)
check(near(rep.colour[1], r) and near(rep.colour[2], g) and near(rep.colour[3], b),
    "a standing with no colour from the client: the classic red, muted")
is(rep.sets, 4, "one call from the game and one of Tally's each time: no loop")
rep:SetStatusBarTexture("Some-Other-Atlas")
is(rep.atlas, "Some-Other-Atlas", "a fill Tally does not know stays the game's")

-- with the font's file not known yet (LibSharedMedia gives nil): the game's font, outlined and shadowed
main = boot({ Fetch = function() return nil end })
local text = main.bars[1].OverlayFrame.Text
is(text.font, "Fonts\\FRIZQT__.TTF", "unknown font file: the game's font stays")
is(text.flags, "OUTLINE", "... outlined")
is(text.shadow[4], 1, "... shadowed")

-- no manager and no containers: no error
_G.StatusTrackingBarManager, _G.MainStatusTrackingBarContainer, _G.SecondaryStatusTrackingBarContainer = nil, nil, nil
local ok = pcall(dofile, file)
check(ok, "no tracking bars: no error")

print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
