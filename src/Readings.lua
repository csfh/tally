-- Readings: what each of Tally's four states says about the character, and which state the bar shows.
--
-- Nothing here touches the game. The glue (Bar.lua) reads the game's numbers into a snapshot and hands it in; what
-- comes back is plain data to draw. A number the game would not give (a secret value in combat, or no such thing on
-- this client) is nil in the snapshot, and nil means "no data": that state is skipped, never an error.
--
--   snapshot = {
--       now = seconds (a clock that only goes forward), money = copper,
--       xp = { cur, total, level, rested },                  nil at max level or with experience off
--       reputation = { name, standing, lo, hi, label, nextLabel, color },  the watched faction; nil if none
--                                                            (standing within lo..hi; label the standing's name,
--                                                            nextLabel the one above it; color {r,g,b} the standing's
--                                                            colour, optional)
--       honor = { points, cap }                              honor as a currency (the Forever client): the points held
--             | { cur, total, level },                       and the cap (nil if none); or, with no such currency, honor
--                                                            levels (UnitHonor); nil if honor is not in play
--   }
--
--   local readings = Readings.new(settings)       settings.goldStep: gold per fill of the Gold bar (default 10)
--   readings.read(key, snapshot)                  -> reading, or nil when that state has no data
--   readings.pick(snapshot, enabled, remembered)  -> the state to show now: the remembered one if it is switched on
--                                                    and has data, else the first that is, else nil
--   readings.step(snapshot, enabled, current, d)  -> the next switched-on state with data, d = 1 or -1, or nil
--   readings.observe(snapshot)                    take in a fresh snapshot: the honor and reputation sessions count what
--                                                    was earned since the last one. Call it once per snapshot, before
--                                                    reading (read itself changes nothing, so it may be called any number
--                                                    of times). A session starts at the first snapshot that has the state.
--   readings.resetGold(snapshot)                  start the Gold session now (it lives in memory only)
--   readings.resetSession(snapshot, key)          the same for "gold", "honor" or "reputation" (any other key: nothing)
--   readings.resetAll(snapshot)                   all three
--
--   reading = { key, color = {r,g,b}, label, percent, numbers, extra, fill (0..1, nil for none), rested (0..1, nil),
--               details = { { left, right }, ... } for the tooltip (nil for none) }
--   Honor and reputation say in `extra` the rate an hour and the time to go once a session is a minute old (before
--   that, how much is left: "10k to Honored"), and in `details` the session, what is left to the cap (or the next
--   standing) and how long that takes at this rate. Honor counts only what is
--   earned (spending it is not a loss); reputation is the net change, a loss being real.
--   Readings.KEYS    the states in the order they cycle      Readings.NONE   the reading for "nothing to show"
--   Readings.format  comma, percent and money, as the bar writes them
--
-- `enabled` is the page's switches, { xp = false } turns one off; a state not named is on.

local _, Tally = ...
local Readings = {}
Tally.Readings = Readings

local floor, abs, min, max = math.floor, math.abs, math.min, math.max

Readings.KEYS = { "xp", "reputation", "honor", "gold" }

local WARMUP = 30        -- seconds of a Gold session before a rate is shown
local RATE_WARMUP = 60   -- the same for honor and reputation, which arrive in lumps: a rate sooner would be a guess
local DEFAULT_STEP = 10  -- gold the Gold bar fills in, then starts over
local COPPER_PER_GOLD = 10000

local COLORS = {
    xp = { 0.58, 0.0, 0.55 },
    reputation = { 0.0, 0.6, 0.1 },
    honor = { 1.0, 0.24, 0.0 },
    gold = { 1.0, 0.82, 0.0 },
}

Readings.NONE = { key = "none", color = { 0.5, 0.5, 0.5 }, label = "No data", percent = "", numbers = "" }

--------------------------------------------------------------------------------
-- Writing numbers
--------------------------------------------------------------------------------

local function comma(n)
    local text = string.format("%d", floor(abs(n) + 0.5))
    local count
    repeat text, count = text:gsub("^(%d+)(%d%d%d)", "%1,%2") until count == 0
    return (n < 0 and "-" or "") .. text
end

-- Worked out as cur * 100 / total: through cur / total the share picks up floating point dust, and floor then reads 29
-- of 100 as 28 (29 / 100 * 100 is 28.999999999999996).
local function percent(cur, total)
    return total > 0 and string.format("%d%%", floor(cur * 100 / total)) or "0%"
end

-- copper as "12g 34s", "34s 5c" or "5c", with a sign if asked for ("+12g 34s"). Less than a copper is nothing, and
-- nothing has no minus: a loss of half a copper reads "0c", not "-0c".
local function money(copper, signed)
    local rest = floor(abs(copper))
    local sign = copper < 0 and rest > 0 and "-" or (signed and "+" or "")
    local gold, silver = floor(rest / COPPER_PER_GOLD), floor(rest % COPPER_PER_GOLD / 100)
    local text
    if gold > 0 then
        text = string.format("%sg %ds", comma(gold), silver)
    elseif silver > 0 then
        text = string.format("%ds %dc", silver, rest % 100)
    else
        text = string.format("%dc", rest % 100)
    end
    return sign .. text
end

-- 1234 as "1.2k", 25000 as "25k", 1500000 as "1.5m": short enough for the bar's centre. Signed if asked for.
local function compact(n, signed)
    local value, unit = floor(abs(n) + 0.5), ""
    if value >= 1000000 then value, unit = value / 1000000, "m" elseif value >= 1000 then value, unit = value / 1000, "k" end
    local text = unit == "" and string.format("%d", floor(value + 0.5)) or string.format("%.1f", value):gsub("%.0$", "")
    local sign = n < 0 and floor(abs(n) + 0.5) > 0 and "-" or (signed and "+" or "")
    return sign .. text .. unit
end

-- seconds as "45m", "3h 20m" or "2d 6h"; under a minute is "<1m", and a week or more is "7d+" (not an estimate worth more)
local function duration(seconds)
    if seconds < 60 then return "<1m" end
    local minutes = floor(seconds / 60)
    local hours = floor(minutes / 60)
    if hours >= 168 then return "7d+" end
    if hours >= 48 then return string.format("%dd %dh", floor(hours / 24), hours % 24) end
    if hours >= 1 then return string.format("%dh %dm", hours, minutes % 60) end
    return string.format("%dm", minutes)
end

Readings.format = { comma = comma, percent = percent, money = money, compact = compact, duration = duration }

--------------------------------------------------------------------------------
-- The four states
--------------------------------------------------------------------------------

local function number(value) return type(value) == "number" and value or nil end

local MIDDLE_DOT = "\194\183" -- UTF-8, "·"

local function readXP(snapshot)
    local xp = snapshot.xp
    local cur, total = xp and number(xp.cur), xp and number(xp.total)
    if not (cur and total) then return nil end
    local rested = number(xp.rested)
    local ahead = rested and rested > 0 and total > 0 and min(1, (cur + rested) / total) or nil
    return {
        label = xp.level and string.format("XP %s LV %d", MIDDLE_DOT, xp.level) or "XP",
        percent = percent(cur, total),
        numbers = comma(cur) .. " / " .. comma(total),
        extra = (rested and rested > 0) and ("+" .. comma(rested) .. " rested") or nil,
        fill = total > 0 and cur / total or 0,
        rested = ahead,
    }
end

-- A session for honor or reputation is { start = clock, last = the value seen last, gained = earned since start } (and
-- name = the faction, for reputation). Its rate an hour, once it is old enough to mean something.
local function ratePerHour(session, now)
    local elapsed = session and session.start and number(now) and now - session.start
    if not (elapsed and elapsed >= RATE_WARMUP) then return nil end
    return session.gained / elapsed * 3600
end

-- The rate on the bar ("+1.2k/hr"), or nothing: no rate yet, or none worth the room (nothing earned).
local function rateNote(rate)
    if not rate or floor(abs(rate) + 0.5) == 0 then return nil end
    return compact(rate, true) .. "/hr"
end

-- 340 as "+340", -12 as "-12", and nothing (or a loss that rounds to nothing) as "+0": never "-0"
local function signed(n)
    local whole = floor(abs(n) + 0.5)
    return (n < 0 and whole > 0 and "-" or "+") .. comma(whole)
end

-- What the bar says beside the percent: the rate and how long what is left takes at it ("+1.2k/hr · 8h 35m"); before
-- there is a rate, how much is left ("10k to Honored"), so there is always something to read; nothing if neither.
local function barNote(rate, left, goal)
    local note = rateNote(rate)
    if note then
        if left and left > 0 and rate > 0 then note = note .. " " .. MIDDLE_DOT .. " " .. duration(left / rate * 3600) end
        return note
    end
    if left and left > 0 then return compact(left) .. " to " .. goal end
end

-- The tooltip's lines for a session: what it earned, the rate, and how long what is left takes at this rate.
-- `left` is how much there is to go (nil for nothing to go towards), `goal` what it is the way to.
local function sessionDetails(session, snapshot, left, goal)
    if not (session and session.start) then return nil end
    local rate = ratePerHour(session, snapshot.now)
    local details = {
        { "Session", signed(session.gained) },
        { "Rate", rate and (signed(rate) .. " /hr") or "--" },
    }
    if left and left > 0 then
        details[#details + 1] = { "To " .. goal, comma(left) }
        if rate and rate > 0 then details[#details + 1] = { goal .. " in", duration(left / rate * 3600) } end
    end
    return details
end

local function readReputation(snapshot, session)
    local rep = snapshot.reputation
    if not (rep and type(rep.name) == "string" and rep.name ~= "") then return nil end
    -- a standing or threshold the game would not give is no data: without it the faction would read as maxed
    local standing, lo, hi = number(rep.standing), number(rep.lo), number(rep.hi)
    if not (standing and lo and hi) then return nil end
    local label = "REP " .. MIDDLE_DOT .. " " .. rep.name
    if rep.label then label = label .. " " .. MIDDLE_DOT .. " " .. rep.label end
    local cur, total = standing - lo, hi - lo
    local color = rep.color and { rep.color[1], rep.color[2], rep.color[3] } or nil
    -- a session that is another faction's is not this one's
    if session and session.name ~= rep.name then session = nil end
    local rate = ratePerHour(session, snapshot.now)
    local extra = barNote(rate, total > 0 and total - cur or nil, rep.nextLabel or "next")
    if total <= 0 then
        return { label = label, percent = "", numbers = "Maxed", fill = 1, color = color, extra = extra,
            details = sessionDetails(session, snapshot) }
    end
    local goal = rep.nextLabel or "next standing"
    return {
        label = label,
        percent = percent(cur, total),
        numbers = comma(cur) .. " / " .. comma(total),
        fill = cur / total,
        color = color,
        extra = extra,
        details = sessionDetails(session, snapshot, total - cur, goal),
    }
end

local function readHonor(snapshot, session)
    local honor = snapshot.honor
    local points = honor and number(honor.points)
    if points then -- honor as a currency: no level to fill towards, only a cap if the game gives one
        local cap = number(honor.cap)
        cap = cap and cap > 0 and cap or nil
        local full = cap and points >= cap
        return {
            label = "HONOR",
            percent = cap and percent(points, cap) or "",
            numbers = comma(points) .. (cap and (" / " .. comma(cap)) or ""),
            fill = cap and min(1, points / cap) or nil,
            extra = full and "AT CAP" or barNote(ratePerHour(session, snapshot.now), cap and cap - points, "cap"),
            details = sessionDetails(session, snapshot, cap and cap - points, "cap"),
        }
    end
    local cur, total = honor and number(honor.cur), honor and number(honor.total)
    if not (cur and total and total > 0) then return nil end
    return {
        label = honor.level and string.format("HONOR %s LV %d", MIDDLE_DOT, honor.level) or "HONOR",
        percent = percent(cur, total),
        numbers = comma(cur) .. " / " .. comma(total),
        fill = cur / total,
    }
end

local READ = { xp = readXP, reputation = readReputation, honor = readHonor }

--------------------------------------------------------------------------------
-- The module
--------------------------------------------------------------------------------

function Readings.new(settings)
    local session = {} -- the Gold session: money and time at its start
    local honorSession, repSession -- the honor and reputation sessions (see ratePerHour); nil until there is data

    local function goldStep()
        local step = settings and number(settings.goldStep)
        return (step and step > 0 and step or DEFAULT_STEP) * COPPER_PER_GOLD
    end

    local function readGold(snapshot)
        local now, current = number(snapshot.now), number(snapshot.money)
        if not (now and current) then return nil end
        local net = current - (session.money or current)
        local elapsed = now - (session.time or now)
        local step = goldStep()
        return {
            label = "GOLD/HR",
            percent = elapsed >= WARMUP and (money(net / elapsed * 3600, true) .. " /hr") or "--",
            numbers = "session " .. money(net, true),
            fill = net > 0 and (net % step) / step or 0,
        }
    end

    local function enabledIn(enabled, key) return enabled == nil or enabled[key] ~= false end

    local readings = {}

    function readings.resetGold(snapshot)
        session.money, session.time = number(snapshot.money), number(snapshot.now)
    end

    -- A session starts at the first snapshot that has its state (login may come before the game knows its honor or
    -- its watched faction), and goes on from there: honor counts what went up (spending it is not a loss), reputation
    -- the net change. A different watched faction is a session of its own.
    function readings.observe(snapshot)
        local now = number(snapshot.now)
        if not now then return end
        local points = snapshot.honor and number(snapshot.honor.points)
        if points then
            if not honorSession then
                honorSession = { start = now, last = points, gained = 0 }
            else
                honorSession.gained = honorSession.gained + max(0, points - honorSession.last)
                honorSession.last = points
            end
        end
        local rep = snapshot.reputation
        local standing = rep and type(rep.name) == "string" and rep.name ~= "" and number(rep.standing)
        if standing then
            if not (repSession and repSession.name == rep.name) then
                repSession = { start = now, last = standing, gained = 0, name = rep.name }
            else
                repSession.gained = repSession.gained + (standing - repSession.last)
                repSession.last = standing
            end
        end
    end

    function readings.resetSession(snapshot, key)
        if key == "gold" then
            readings.resetGold(snapshot)
        elseif key == "honor" then
            honorSession = nil
            readings.observe(snapshot)
        elseif key == "reputation" then
            repSession = nil
            readings.observe(snapshot)
        end
    end

    function readings.resetAll(snapshot)
        for _, key in ipairs({ "gold", "honor", "reputation" }) do readings.resetSession(snapshot, key) end
    end

    function readings.read(key, snapshot)
        local read = key == "gold" and readGold or READ[key]
        local reading = read and read(snapshot, key == "honor" and honorSession or key == "reputation" and repSession or nil)
        if not reading then return nil end
        reading.key = key
        reading.color = reading.color or { COLORS[key][1], COLORS[key][2], COLORS[key][3] }
        reading.fill = reading.fill and max(0, min(1, reading.fill)) or nil
        return reading
    end

    local function usable(key, snapshot, enabled)
        return enabledIn(enabled, key) and readings.read(key, snapshot) ~= nil
    end

    function readings.pick(snapshot, enabled, remembered)
        if remembered and usable(remembered, snapshot, enabled) then return remembered end
        for _, key in ipairs(Readings.KEYS) do
            if usable(key, snapshot, enabled) then return key end
        end
    end

    function readings.step(snapshot, enabled, current, direction)
        local count = #Readings.KEYS
        local at = 1
        for i, key in ipairs(Readings.KEYS) do if key == current then at = i end end
        for _ = 1, count - 1 do
            at = (at - 1 + direction) % count + 1
            local key = Readings.KEYS[at]
            if usable(key, snapshot, enabled) then return key end
        end
    end

    return readings
end
