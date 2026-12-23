-- Taco Sesh Tracker: the numbers and wording behind the history window. Pure functions, no
-- frames. Nothing here changes a saved record.
--
-- An entry is { kind = "session" or "run", record, session, current }.
-- A query `q` is what the window is set to: { tab, faction, perHour, scope = "sessions" or "runs", session }.
-- `session` keeps the runs scope to the runs of that one session.
local _, ns = ...
local D = {}
ns.HistoryData = D

local Stats, Format = ns.Stats, ns.Format

D.MAX_BARS = 16
D.SHORT = 600 -- seconds; an hourly rate over less than this is mostly luck
D.TABS = { "xp", "honor", "gold", "rep", "loot", "jumps" }

-- Color codes from the theme, read again when it changes.
local GREEN, RED, GREY, ACCENT
local function loadCodes()
    GREEN, RED, GREY = ns.Theme:Code("semantic.positive"), ns.Theme:Code("semantic.negative"), ns.Theme:Code("text.muted")
    ACCENT = ns.Theme:Code("text.labelActive") -- what stands out without being better or worse
    D.GREEN, D.RED, D.GREY, D.ACCENT = GREEN, RED, GREY, ACCENT
end
loadCodes()
ns:On("THEME_CHANGED", loadCodes)

local TEXT = {
    xp = { name = "Experience", unit = "XP", earned = "XP", none = "experience" },
    honor = { name = "Honor", unit = "honor", earned = "honor", none = "honor" },
    gold = { name = "Gold earned", unit = "earned", earned = "gold", none = "gold earned" },
    rep = { name = "Reputation", unit = "rep", earned = "this rep", none = "reputation" },
    loot = { name = "Loot", unit = "items", earned = "loot", none = "loot" },
    jumps = { name = "Jumps", unit = "jumps", earned = "jumps", none = "jumps" },
}
D.TEXT = TEXT

local KINDS = {
    battleground = { name = "Battleground", title = "Battlegrounds" },
    dungeon = { name = "Dungeon", title = "Dungeons" },
    raid = { name = "Raid", title = "Raids" },
    manual = { name = "Manual run" },
}

local function round(n) return math.floor(n + 0.5) end

local function kindOf(record) return KINDS[record.kind] or KINDS.manual end

-- The kind of a run, or of a place; "manual" for anything unknown.
function D.KindOf(record) return KINDS[record.kind] and record.kind or "manual" end

local function played(record) return tonumber(record.played) or 0 end

-- Whether it is being played now: the current session, or a run of it that isn't closed.
function D.IsLive(e)
    if e.kind == "session" then return e.current == true end
    return type(ns.char) == "table" and e.session == ns.char.current and not e.record.stop
end

-- When it began, or 0 when no usable time was saved; a session without a start goes by its end,
-- as in Totals.DayOf.
local function startOf(e)
    local time = ns.Totals.Time
    return time(e.record.start) or time(e.session.start) or time(e.session.stop) or 0
end
D.Start = startOf

-- Whose records these are: "Your", or "Vann's" while all characters are shown (entries with a `name`).
local function whose(e, start) return e.name and e.name .. "'s" or start and "Your" or "your" end

-- The owner of an entry in the class color, while all characters are shown. `name`: a shortened one.
function D.Who(e, name)
    return D.ClassColor(e.class) .. (name or e.name) .. "|r"
end

-- Color code of a class, white when it isn't known.
function D.ClassColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not c then return ns.Theme:Code("text.value") end
    return string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255)
end

---------------------------------------------------------------------------
-- Records
---------------------------------------------------------------------------
-- A character's sessions, the open one first and then newest to oldest, each followed by its runs.
-- `archives` on the list holds the archive of sessions no longer in it (Totals.lua), if there is one.
function D.Entries(char, isOwn)
    local list = {}
    if type(char) ~= "table" then return list end
    local function add(session, current)
        if type(session) ~= "table" or type(session.stats) ~= "table" then return end
        list[#list + 1] = { kind = "session", record = session, session = session, current = current }
        local runs = type(session.runs) == "table" and session.runs or {}
        for i = 1, #runs do
            if type(runs[i]) == "table" and type(runs[i].stats) == "table" then
                list[#list + 1] = { kind = "run", record = runs[i], session = session, current = false }
            end
        end
    end
    add(char.current, isOwn == true)
    local sessions = type(char.sessions) == "table" and char.sessions or {}
    for i = 1, #sessions do add(sessions[i], false) end
    list.archives = { type(char.archive) == "table" and char.archive or nil }
    return list
end

local function className(class)
    if type(class) ~= "string" or class == "" then return "" end
    return type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[class] or class:sub(1, 1):upper() .. class:sub(2):lower()
end

-- Characters with the same name get their class behind it, or else their level, or both; a number is
-- the last resort. `title` leaves the level out, for where it is shown anyway;
-- `short` is the name alone, for where there is no room.
local function tellApart(same)
    local function apart(textOf)
        local seen = {}
        for _, c in ipairs(same) do
            local text = textOf(c)
            if seen[text] then return false end
            seen[text] = true
        end
        return true
    end
    local function level(c) return c.level and "level " .. c.level or "" end
    local function class(c) return className(c.class) end
    local function both(c) return level(c) .. (c.level and class(c) ~= "" and " " or "") .. class(c) end
    local function mark(name, text) return text == "" and name or name .. " (" .. text .. ")" end
    local textOf = apart(class) and class or apart(level) and level or apart(both) and both
    for i, c in ipairs(same) do
        local name = c.name
        c.name = mark(name, textOf and textOf(c) or tostring(i))
        c.title = textOf == level and name or textOf == both and mark(name, class(c)) or c.name
    end
end

-- Every character with saved data, by name: { key, name, title, short, class, level, count, info }.
function D.Characters(characters)
    local list, names = {}, {}
    for key, char in pairs(characters) do
        if type(char) == "table" and type(key) == "string" then
            local name = ns.Characters.Name(key, char)
            local count = (type(char.sessions) == "table" and #char.sessions or 0) + (type(char.current) == "table" and 1 or 0)
            local info = count == 0 and "no sessions" or (count .. (count == 1 and " session" or " sessions"))
            local level = tonumber(char.level)
            list[#list + 1] = { key = key, name = name, title = name, short = name, class = char.class, level = level, count = count,
                info = (level and ("Level " .. level .. ", ") or "") .. info }
        end
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)
    for _, c in ipairs(list) do
        names[c.name] = names[c.name] or {}
        table.insert(names[c.name], c)
    end
    for _, same in pairs(names) do
        if #same > 1 then tellApart(same) end
    end
    return list
end

-- { id, name } of every faction that changed in any session or run, by name.
function D.Factions(entries)
    local seen, list = {}, {}
    for _, e in ipairs(entries) do
        for id, f in pairs(e.record.stats.rep) do
            if f.net ~= 0 and not seen[id] then
                seen[id] = true
                list[#list + 1] = { id = id, name = f.name }
            end
        end
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    return list
end

local AUTOMATIC = { dungeon = true, raid = true, battleground = true }

local function words(xp) return xp.quest >= xp.kill and "Questing" or "Hunting" end

-- The dungeons, raids and battlegrounds of a session: one or two places by name (and how often, for
-- one), more by their kinds. nil without any. Also their active time and XP.
local function automaticRuns(r)
    local places, kinds, seen = {}, {}, {}
    local count, active, quest, kill, other = 0, 0, 0, 0, 0
    for _, run in ipairs(type(r.runs) == "table" and r.runs or {}) do
        if type(run) == "table" and AUTOMATIC[run.kind] then
            local name = tostring(run.name or KINDS[run.kind].name):match("^%s*(.-)%s*$")
            if not seen[name] then
                seen[name], places[#places + 1] = true, name
            end
            if not seen[KINDS[run.kind]] then
                seen[KINDS[run.kind]] = true
                kinds[#kinds + 1] = #kinds == 0 and KINDS[run.kind].title or KINDS[run.kind].title:lower()
            end
            -- A match split over two runs counts once: for the run it ended in.
            if run.result ~= "split" then count = count + 1 end
            active = active + Stats.Active(run)
            local xp = type(run.stats) == "table" and run.stats.xp
            if type(xp) == "table" then
                quest, kill, other = quest + (tonumber(xp.quest) or 0), kill + (tonumber(xp.kill) or 0), other + (tonumber(xp.other) or 0)
            end
        end
    end
    if #places == 0 then return nil end
    local text
    if #places == 1 then
        text = places[1] .. (count > 1 and (" x" .. count) or "")
    elseif #places == 2 then
        text = places[1] .. " + " .. places[2]
    else
        text = table.concat(kinds, " + ")
    end
    return text, active, { quest = quest, kill = kill, other = other }, #places > 2
end

-- What a session was about, or a run's name. The one name a session has, wherever it is shown.
function D.Title(e)
    local r = e.record
    if e.kind == "run" then return tostring(r.name or "Run") end
    local first, last = tonumber(r.startLevel), tonumber(r.endLevel)
    local up = first and last and last > first
    local xp = r.stats.xp
    local runs, active, inside, byKind = automaticRuns(r)
    if runs then
        -- Mostly something else: that comes first.
        local outside = { quest = xp.quest - inside.quest, kill = xp.kill - inside.kill, other = xp.other - inside.other }
        if active * 2 < Stats.Active(r) and outside.quest + outside.kill + outside.other > 0 then
            return words(outside) .. " + " .. (byKind and runs:lower() or runs)
        end
        return runs
    end
    if Stats.TotalXP(r.stats) > 0 then return words(xp) .. (up and (", reached level " .. last) or "") end
    if up then return "Reached level " .. last end
    local level = first or last
    return level and ("Level " .. level) or "Session"
end

local NO_DATE = "No date"

-- "Sat, Dec 27"
function D.Day(e)
    local t = startOf(e)
    if t == 0 then return NO_DATE end
    return date("%a, %b ", t) .. tonumber(date("%d", t))
end

-- "Sat, Dec 27, 12:30"
local function dayAndTime(e)
    local t = startOf(e)
    return D.Day(e) .. (t > 0 and ", " .. date("%H:%M", t) or "")
end

-- A session in the picker and its list: the day and start time, what it was about and how long it took.
local function pickerParts(e)
    local t, now = startOf(e), time()
    local noonBefore = now - (tonumber(date("%H", now)) + 12) * 3600 -- around noon, so a clock change can't move the day
    local on = date("%Y%j", t)
    local day = on == date("%Y%j", now) and "Today" or on == date("%Y%j", noonBefore) and "Yesterday" or D.Day(e)
    if t > 0 then day = day .. " " .. date("%H:%M", t) end
    return day, D.Title(e), Format.Duration(e.record.played)
end

-- The selected session, in the picker. `name`: the owner's name, shortened to fit; `title`: the
-- same for what it was about.
function D.PickerText(e, name, title)
    local day, about, length = pickerParts(e)
    return "Session: " .. (e.who and D.Who(e, name) .. ", " or "") .. day .. ", " .. (title or about) .. ", " .. length
end

-- A row of the open list.
function D.MenuText(e, hex)
    local day, title, length = pickerParts(e)
    return (e.who and e.who .. "  " or "") .. GREY .. day .. "|r  |cff" .. hex .. title .. "|r  " .. GREY .. length .. "|r"
end

---------------------------------------------------------------------------
-- Amounts
---------------------------------------------------------------------------
-- Where a tab's amount came from, in the order the bars are stacked. Their colors are the
-- theme's bars.parts.
local PARTS = {
    xp = { "Quests", "Kills", "Other" },
    honor = { "Honor" },
    gold = { "Vendor", "Quests", "Looted" },
    rep = { "Reputation" },
    loot = { "Items" },
    jumps = { "Jumps" },
}
local SOURCES = { xp = { "quest", "kill", "other" }, gold = { "vendor", "quest", "loot" } }

function D.Amount(stats, tab, faction)
    if tab == "xp" then return Stats.TotalXP(stats) end
    if tab == "honor" then return stats.honor end
    if tab == "gold" then return Stats.Earned(stats) end
    if tab == "loot" then return stats.loot.count end
    if tab == "jumps" then return stats.jumps end
    local f = faction and stats.rep[faction]
    return f and f.net or 0
end
local Amount = D.Amount

-- { text, color, amount } per source. Without `stats`, just the names and colors.
function D.Parts(stats, tab, faction)
    local list = {}
    for i, name in ipairs(PARTS[tab]) do
        local source = SOURCES[tab] and SOURCES[tab][i]
        list[i] = { text = name, color = ns.Theme:RGB("bars.parts." .. tab .. "." .. i),
            amount = stats and (source and stats[tab][source] or Amount(stats, tab, faction)) or 0 }
    end
    return list
end

-- What a record's bar shows: the amount per hour (nil under a minute of play) or in total.
function D.Value(e, q)
    local n = Amount(e.record.stats, q.tab, q.faction)
    if q.perHour then return Stats.PerHour(n, Stats.Active(e.record)) end
    return n
end
local Value = D.Value

function D.IsShort(e, q)
    return q.perHour and Stats.Active(e.record) < D.SHORT
end

-- Why a record is short: the time away can make a long one short.
local function under10(e)
    return played(e.record) < D.SHORT and "Under 10 minutes" or "Under 10 active minutes"
end

---------------------------------------------------------------------------
-- Text of a number
---------------------------------------------------------------------------
-- In full: "1,234", or money with coin icons. Losses are red.
function D.Full(tab, v, size)
    if v == nil then return Format.NONE end
    local text = tab == "gold" and Format.CoinMoney(round(v), false, size) or Format.Number(v)
    return round(v) < 0 and (RED .. text .. "|r") or text
end

-- To fit over a bar: "3.3k", "13g", "5.3g", "45s".
function D.Short(tab, v)
    if v == nil then return Format.NONE end
    v = round(v)
    if tab ~= "gold" then return Format.Short(v) end
    local a = math.abs(v)
    if a >= 99500 then return (v < 0 and "-" or "") .. round(a / 10000) .. "g" end
    if a >= 9950 then return (string.format("%s%.1f", v < 0 and "-" or "", math.floor(a / 1000 + 0.5) / 10):gsub("%.0$", "")) .. "g" end
    if a >= 100 then return round(v / 100) .. "s" end
    return v == 0 and "0" or (v .. "c")
end

-- An amount with its sign, green or red.
function D.Signed(tab, v)
    local text = tab == "gold" and Format.CoinMoney(v, true) or Format.Signed(v)
    return (v < 0 and RED or GREEN) .. text .. "|r"
end

-- "811/hr", from an amount and the time it took. `fmt` gets the rounded rate.
local function perHour(amount, record, fmt)
    local rate = Stats.PerHour(amount, Stats.Active(record))
    return rate and (fmt(round(rate)) .. "/hr") or Format.NONE
end

function D.Ordinal(n)
    local teen = n % 100 > 10 and n % 100 < 14
    return n .. (not teen and ({ "st", "nd", "rd" })[n % 10] or "th")
end

---------------------------------------------------------------------------
-- The chart
---------------------------------------------------------------------------
local function inScope(e, q)
    if q.session and e.session ~= q.session then return false end
    return e.kind == (q.scope == "runs" and "run" or "session")
end

-- The records that get a bar, newest first; how many there are in all; and how many earned the stat.
-- A single session's runs all get one, earned or not. Runs are saved oldest first inside their session.
function D.Pool(entries, q)
    local bars, total, earned = {}, 0, 0
    local function take(e)
        total = total + 1
        local has = Amount(e.record.stats, q.tab, q.faction) ~= 0
        if not has and not q.session then return end
        if has then earned = earned + 1 end
        if Value(e, q) then bars[#bars + 1] = e end
    end
    local i = 1
    while i <= #entries do
        local last = i
        while q.scope == "runs" and entries[last + 1] and entries[last + 1].session == entries[i].session do last = last + 1 end
        for j = last, i, -1 do
            if inScope(entries[j], q) then take(entries[j]) end
        end
        i = last + 1
    end
    return bars, total, earned
end

-- How many of the newest bars to skip so that `focus`, or else its date, is in view.
function D.FirstOffset(bars, focus)
    if not focus then return 0 end
    local at
    for i, e in ipairs(bars) do
        if e.record == focus.record then at = i; break end
    end
    if not at then
        at = #bars + 1
        for i, e in ipairs(bars) do
            if startOf(e) < startOf(focus) then at = i; break end
        end
    end
    if at <= D.MAX_BARS then return 0 end
    return math.min(at - 5, math.max(0, #bars - D.MAX_BARS))
end

-- Lowest and highest value the chart covers, always including zero. Short records only count
-- when there is nothing else in view.
function D.Scale(bars, q)
    local lo, hi, shortLo, shortHi = 0, 0, 0, 0
    for _, e in ipairs(bars) do
        local v = Value(e, q) or 0
        if D.IsShort(e, q) then
            shortLo, shortHi = math.min(shortLo, v), math.max(shortHi, v)
        else
            lo, hi = math.min(lo, v), math.max(hi, v)
        end
    end
    if lo == 0 and hi == 0 then return shortLo, shortHi end
    -- A short one alone on its side of zero still needs some room there.
    if lo == 0 then lo = math.max(shortLo, -hi / 4) end
    if hi == 0 then hi = math.min(shortHi, -lo / 4) end
    return lo, hi
end

-- The word after "earned"; without a faction there is no "this rep" to speak of.
local function earnedWord(q)
    return q.tab == "rep" and not q.faction and "reputation" or TEXT[q.tab].earned
end

-- "7 of 29 earned honor", when some have no bar.
function D.EarnedNote(q, total, earned)
    if earned == 0 or earned == total then return nil end
    return earned .. " of " .. total .. " earned " .. earnedWord(q)
end

-- Why there are no bars. `part`: the chart covers a filter or all characters, not one character's whole history.
function D.EmptyChart(q, total, earned, part)
    local runs = q.scope == "runs"
    if part and total == 0 then return "No dungeon or battleground runs here" end
    if total == 0 then return runs and "No dungeon or battleground runs yet" or "No sessions yet" end
    if earned > 0 or q.session then return "Less than a minute of active play, too soon for a rate" end
    if part then
        local what = runs and "run" or "session"
        return (total == 1 and "This " .. what .. " hasn't earned " or "None of these " .. total .. " " .. what .. "s earned ") .. earnedWord(q)
    end
    if total == 1 then return "Your only " .. (runs and "run" or "session") .. " hasn't earned " .. earnedWord(q) end
    return "None of your " .. total .. (runs and " runs" or " sessions") .. " earned " .. earnedWord(q)
end

-- One label per day, left to right: { text, count } where count is its number of bars.
function D.Days(bars)
    local groups = {}
    local lastKey, lastMonth
    for _, e in ipairs(bars) do
        local t = startOf(e)
        local key, month = "", nil
        if t > 0 then key, month = date("%Y-%m-%d", t), date("%b", t) end
        if key == lastKey then
            groups[#groups].count = groups[#groups].count + 1
        else
            groups[#groups + 1] = { count = 1, month = month, day = tostring(tonumber(date("%d", t))), named = month ~= lastMonth }
            lastKey, lastMonth = key, month
        end
    end
    for _, g in ipairs(groups) do
        g.text = not g.month and NO_DATE or (g.named or g.count > 1) and (g.month .. " " .. g.day) or g.day
    end
    return groups
end

function D.BarLines(e, q)
    local r = e.record
    local lines = {
        D.Title(e),
        dayAndTime(e) .. ", " .. Format.Played(r),
        TEXT[q.tab].name .. ": " .. D.Full(q.tab, Value(e, q)) .. (q.perHour and "/hr" or ""),
    }
    if D.IsShort(e, q) then lines[4] = under10(e) .. ", so it doesn't set the scale." end
    if e.who then table.insert(lines, 2, e.who) end
    return lines
end

-- The run to open when the chart switches to runs: the session's first with this stat, else the
-- newest with it, else the newest.
function D.PickRun(entries, e, q)
    local newest, newestWith
    for _, x in ipairs(entries) do
        if x.kind == "run" then
            local has = Amount(x.record.stats, q.tab, q.faction) ~= 0
            if has and e and x.session == e.session then return x end
            -- Later runs of the same session are newer than the ones before them.
            if not newest or newest.session == x.session then newest = x end
            if has and (not newestWith or newestWith.session == x.session) then newestWith = x end
        end
    end
    return newestWith or newest
end

---------------------------------------------------------------------------
-- Places. A run's place is its instance or battleground: the map ID where one is saved,
-- otherwise the name. A dungeon with wings is one place per wing.
---------------------------------------------------------------------------
local function trimmed(name) return (tostring(name or "Run"):match("^%s*(.-)%s*$")) end

local function mapOf(r)
    if r.kind == "battleground" then return tonumber(r.mapID) end
    if r.kind ~= "dungeon" and r.kind ~= "raid" then return nil end
    return type(r.bosses) == "table" and tonumber(r.bosses.map) or nil
end

local function killsOf(r)
    local list = {}
    local kills = type(r.bosses) == "table" and r.bosses.kills
    for _, kill in pairs(type(kills) == "table" and kills or {}) do
        if type(kill) == "table" and type(kill.name) == "string" then list[#list + 1] = kill end
    end
    return list
end

-- The wings a run was in, sorted; nil when that isn't known. Bosses killed during the run tell
-- best (the saved wing is cleared on leaving some instances), then that, then what was dead before.
local function wingsOf(r)
    if type(r.bosses) ~= "table" then return nil end
    local timed, before, seen = {}, {}, {}
    for _, kill in ipairs(killsOf(r)) do
        local into = tonumber(kill.at) and timed or before
        if type(kill.wing) == "string" and not seen[kill.wing] then
            seen[kill.wing] = true
            into[#into + 1] = kill.wing
        elseif type(kill.wing) == "string" and into == timed then
            -- Seen first on a kill without a time.
            for i, wing in ipairs(before) do
                if wing == kill.wing then table.remove(before, i); timed[#timed + 1] = wing; break end
            end
        end
    end
    local list = #timed > 0 and timed or type(r.bosses.wing) == "string" and { r.bosses.wing } or before
    if #list == 0 then return nil end
    table.sort(list)
    return list
end

local function wingKey(r)
    local wings = wingsOf(r)
    return wings and table.concat(wings, " and ") or nil
end

-- What tells a run's place: { kind, map, name, wing }. The archive's places have these fields too.
function D.Place(r)
    return { kind = r.kind, map = mapOf(r), name = trimmed(r.name), wing = wingKey(r) }
end

local function samePlace(a, b)
    if a.kind ~= b.kind then return false end
    if a.map and b.map then
        if a.map ~= b.map then return false end
    elseif a.name:lower() ~= b.name:lower() then
        return false
    end
    return a.wing == b.wing
end
D.SamePlace = samePlace

-- The archived places of all characters `entries` cover.
local function archivedPlaces(entries)
    local list = {}
    for _, archive in ipairs(entries.archives or {}) do
        for _, p in pairs(type(archive.places) == "table" and archive.places or {}) do list[#list + 1] = p end
    end
    return list
end

local function hasWings(map)
    local data = map and ns.BossData[map]
    for _, boss in ipairs(data and data.bosses or {}) do
        if boss.wing then return true end
    end
    return false
end

-- "Deadmines", "Scarlet Monastery (Armory)", of a place as from D.Place.
function D.PlaceLabel(place)
    if place.wing then return place.name .. " (" .. place.wing .. ")" end
    if hasWings(place.map) then return place.name .. " (wing unknown)" end
    return place.name
end

function D.PlaceName(e) return D.PlaceLabel(D.Place(e.record)) end

-- A match the player was in from its start to its result, without dropping out in between:
-- time offline isn't in `played`.
local function wholeMatch(r)
    if r.result ~= "win" and r.result ~= "loss" and r.result ~= "draw" then return false end
    local began, joined, stop = tonumber(r.matchStart), tonumber(r.start), tonumber(r.stop)
    if r.partial or not (began and joined and stop) then return false end
    local drift = ns.Session.MATCH_DRIFT
    return joined - began <= drift and stop - joined - played(r) <= drift
end

-- One instance cleared during the run: every boss that is always there died in it, none was dead
-- before, and there was no reset in between. The last boss alone says nothing about the time.
local function fullClear(r)
    local b = type(r.bosses) == "table" and r.bosses or {}
    local data = b.map and ns.BossData[b.map]
    if not data or b.unsure or (tonumber(b.since) or 0) > 0 then return false end
    local wings = wingsOf(r)
    if not wings and hasWings(b.map) then return false end
    local dead, inRun = {}, {}
    for _, kill in ipairs(killsOf(r)) do
        if not tonumber(kill.at) then return false end
        dead[kill.name] = true
    end
    for _, wing in ipairs(wings or {}) do inRun[wing] = true end
    local needed = 0
    for _, boss in ipairs(data.bosses) do
        if (not boss.wing or inRun[boss.wing]) and not (boss.rare or boss.optional or boss.faction) then
            if not dead[boss.name] then return false end
            needed = needed + 1
        end
    end
    return needed > 0
end

-- Whether a run's played time is that of the whole thing. A manual run never tells.
function D.Finished(e)
    local r = e.record
    if e.kind ~= "run" or not r.stop or played(r) <= 0 then return false end
    if r.kind == "battleground" then return wholeMatch(r) end
    if r.kind == "dungeon" or r.kind == "raid" then return fullClear(r) end
    return false
end

-- The selected run's place over all of the character's runs, archived ones included: { name, runs, timed, best,
-- average }, and { wins, losses, draws } for a battleground. nil for a session.
function D.PlaceSummary(entries, e)
    if e.kind ~= "run" then return nil end
    local out = { name = D.PlaceName(e), runs = 0, timed = 0 }
    local pvp = e.record.kind == "battleground"
    if pvp then out.wins, out.losses, out.draws = 0, 0, 0 end
    local sum, place = 0, D.Place(e.record)
    for _, x in ipairs(entries) do
        -- A match split over two runs counts once: for the run it ended in.
        if x.kind == "run" and x.record.result ~= "split" and samePlace(place, D.Place(x.record)) then
            out.runs = out.runs + 1
            if D.Finished(x) then
                local t = played(x.record)
                out.timed, sum = out.timed + 1, sum + t
                out.best = math.min(out.best or t, t)
            end
            local field = pvp and ({ win = "wins", loss = "losses", draw = "draws" })[x.record.result]
            if field then out[field] = out[field] + 1 end
        end
    end
    for _, p in ipairs(archivedPlaces(entries)) do
        if samePlace(place, p) then
            out.runs, out.timed, sum = out.runs + p.runs, out.timed + p.timed, sum + p.time
            if p.best then out.best = math.min(out.best or p.best, p.best) end
            for _, field in ipairs(pvp and { "wins", "losses", "draws" } or {}) do out[field] = out[field] + (p[field] or 0) end
        end
    end
    if out.timed > 0 then out.average = sum / out.timed end
    return out
end

-- The bosses killed in a run, in kill order: { name, at }, `at` nil when the time isn't known.
-- nil without any.
function D.BossKills(e)
    local r = e.record
    if e.kind ~= "run" or (r.kind ~= "dungeon" and r.kind ~= "raid") then return nil end
    local kills = killsOf(r)
    if #kills == 0 then return nil end
    table.sort(kills, function(a, b)
        local on, other = tonumber(a.on) or 0, tonumber(b.on) or 0
        if on ~= other then return on < other end
        local at, after = tonumber(a.at) or -1, tonumber(b.at) or -1
        if at ~= after then return at < after end
        return a.name < b.name
    end)
    local list = {}
    for i, kill in ipairs(kills) do list[i] = { name = kill.name, at = tonumber(kill.at) } end
    return list
end

-- "3:10", "1:15:00"
local function clock(sec)
    sec = round(sec)
    local h, m, s = math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60
    if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
    return string.format("%d:%02d", m, s)
end

-- The first rows of D.RunPage: what is known of this run alone. `s` is its D.PlaceSummary, `line`
-- adds a row.
local function thisRun(e, s, line)
    local r, st = e.record, e.record.stats
    local pvp = r.kind == "battleground"
    local result = r.result ~= nil and Format.Result(r, GREY) or ""
    if result == "" then
        result = D.IsLive(e) and "In progress" or not pvp and D.Finished(e) and "Full clear" or ""
    end
    if result ~= "" then line("Result", result) end
    if played(r) > 0 then line("Length", clock(played(r))) end
    -- A finished run is one of the timed ones itself: there has to be another.
    if D.Finished(e) and s.timed > 1 then
        local d = round(played(r)) - round(s.average) -- as the two read on the page
        line("Against your average", d == 0 and "same" or clock(math.abs(d)) .. (d < 0 and " faster" or " slower"))
    end
    local began = ns.Totals.Time(r.start)
    if began and began > 0 then line("Started", date("%H:%M", began)) end
    if pvp then
        -- Neither has an "unknown": a record without the count holds zero.
        if st.honorKills > 0 then line("Honorable kills", Format.Number(st.honorKills)) end
        if st.killingBlows > 0 then line("Killing blows", Format.Number(st.killingBlows)) end
    end
    if st.deaths then line("Deaths", Format.Number(st.deaths)) end
end

-- Rows of the middle column's second page, in the form of D.Breakdown: the run itself, the bosses
-- killed in it, then its place over all runs. `wide`: the value takes the right edge. A heading with
-- `owned` names its owner, like D.Record's status. nil for a session.
function D.RunPage(entries, e)
    local s = D.PlaceSummary(entries, e)
    if not s then return nil end
    local kind = e.record.kind
    local pvp, instance = kind == "battleground", kind == "dungeon" or kind == "raid"
    local rows = {}
    local function head(text) rows[#rows + 1] = { head = true, text = text } end
    local function line(text, value) rows[#rows + 1] = { text = text, value = value, wide = true } end
    local function note(text) rows[#rows + 1] = { note = true, text = text } end

    head(pvp and "This match" or "This run")
    thisRun(e, s, line)
    if (pvp or instance) and not D.Finished(e) then
        note("This " .. (pvp and "match" or "run") .. " isn't in the times below.")
    end
    if instance then
        head("Bosses")
        local kills = D.BossKills(e)
        for _, kill in ipairs(kills or {}) do line(kill.name, kill.at and clock(kill.at) or Format.NONE) end
        if not kills then note("No boss kills recorded.") end
    end

    local function all(owner) return "All " .. owner .. " " .. s.name .. " runs" end
    head(all(whose(e)))
    if e.name then
        local row = rows[#rows]
        row.owner, row.short = e.name, e.short
        row.owned = function(name) return all(name .. "'s") end
    end
    line("Runs", Format.Number(s.runs))
    if pvp then
        line("Won / lost", s.wins .. " / " .. s.losses)
        if s.draws > 0 then line("Drawn", Format.Number(s.draws)) end
        local known = s.wins + s.losses + s.draws
        if known < s.runs then note("Won, lost or drawn: " .. Format.Number(known) .. " of " .. Format.Number(s.runs) .. ".") end
    end
    if not (pvp or instance) then
        note("A manual run doesn't tell if it was finished.")
        return rows
    end
    local shortest, average = pvp and "Shortest match" or "Best time", pvp and "Average match" or "Average time"
    if s.timed == 0 then
        line(shortest, GREY .. "not recorded|r")
    else
        line("Finished", Format.Number(s.timed))
        line(shortest, clock(s.best))
        line(average, clock(s.average))
    end
    return rows
end

---------------------------------------------------------------------------
-- Comparing
---------------------------------------------------------------------------
-- The character's records to hold `e` against that have the stat, `e` included: all sessions
-- for a session, the runs of the same place for a run.
function D.Peers(entries, e, q)
    local list, place = {}, D.Place(e.record)
    for _, x in ipairs(entries) do
        if x.kind == e.kind and (e.kind == "session" or samePlace(place, D.Place(x.record)))
            and Amount(x.record.stats, q.tab, q.faction) ~= 0 then
            list[#list + 1] = x
        end
    end
    return list
end

-- The average of the peers and how many it covers; nil with fewer than two. Per hour, longer
-- ones weigh more. The chart's line and the percentage both come from here.
function D.Usual(peers, q)
    local sum, time, n = 0, 0, 0
    for _, e in ipairs(peers) do
        if Value(e, q) then
            sum, time, n = sum + Amount(e.record.stats, q.tab, q.faction), time + Stats.Active(e.record), n + 1
        end
    end
    if n < 2 then return nil, n end
    return q.perHour and sum * 3600 / time or sum / n, n
end

-- "82% above usual", or for a run "82% above your usual Deadmines"; why there is no
-- percentage; nil when one would mean nothing.
function D.Compare(e, q, peers)
    if D.IsShort(e, q) then return GREY .. under10(e) .. ", too short to compare|r" end
    local usual, v = D.Usual(peers, q), Value(e, q)
    local run = e.kind == "run"
    if not usual then
        if not run then return GREY .. "First one recorded|r" end
        return GREY .. "No other " .. D.PlaceName(e) .. " run with " .. TEXT[q.tab].earned .. " yet|r"
    end
    if usual <= 0 or v < 0 then return nil end
    local percent = round((v / usual - 1) * 100)
    local yours = run and (whose(e) .. " usual " .. D.PlaceName(e)) or e.name and whose(e) .. " usual" or "usual"
    if percent == 0 then return GREEN .. "Right at " .. ((run or e.name) and yours or "your usual") .. "|r" end
    if percent < 0 then return RED .. -percent .. "% below " .. yours .. "|r" end
    return GREEN .. percent .. "% above " .. yours .. "|r"
end

local function noun(e)
    return e.kind == "run" and (D.PlaceName(e) .. " runs") or "sessions"
end

-- "2nd best of 5 sessions with honor", in the better half only.
function D.Rank(e, q, peers)
    if D.IsShort(e, q) then return nil end
    local v = Value(e, q)
    if not v or v <= 0 then return nil end
    local count, rank = 0, 1
    for _, x in ipairs(peers) do
        if not D.IsShort(x, q) then
            count = count + 1
            if Value(x, q) > v then rank = rank + 1 end
        end
    end
    if count < 2 or (rank > 1 and rank > count / 2) then return nil end
    return (rank == 1 and whose(e, true) .. " best" or (e.name and whose(e) .. " " or "") .. (D.Ordinal(rank) .. " best")) .. " of " .. count .. " " .. noun(e)
        .. " with " .. TEXT[q.tab].earned .. (count < #peers and ", 10 min or longer" or "")
end

-- Explains the dashed line.
function D.UsualLines(e, q, peers)
    local usual, n = D.Usual(peers, q)
    return {
        whose(e, true) .. " usual: " .. D.Full(q.tab, usual) .. (q.perHour and " an hour." or "."),
        "The average of the " .. n .. " " .. noun(e) .. " that earned " .. TEXT[q.tab].earned .. "."
            .. (q.perHour and " Longer ones count for more." or "") .. " The rest don't pull it down.",
    }
end

---------------------------------------------------------------------------
-- The selected record
---------------------------------------------------------------------------
function D.FirstTab(e)
    if e then
        for _, tab in ipairs(D.TABS) do
            if tab == "rep" then
                if Stats.TopRep(e.record.stats) then return tab end
            elseif Amount(e.record.stats, tab) > 0 then
                return tab
            end
        end
    end
    return "xp"
end

local function levels(r)
    local first, last = tonumber(r.startLevel) or tonumber(r.endLevel), tonumber(r.endLevel)
    if not first then return "" end
    return ", level " .. first .. (last and last > first and (" to " .. last) or "")
end

-- Texts of the left column. Without the stat there is no number, and nothing after it.
function D.Record(e, q, peers)
    local r, tab = e.record, q.tab
    local out = { title = D.Title(e) }
    if e.kind == "run" then
        out.status = kindOf(r).name .. ", " .. D.Day(e)
    else
        out.status = e.current and (ACCENT .. "Playing now|r") or dayAndTime(e)
    end
    out.played = "Played " .. Format.Played(r) .. (e.kind == "session" and levels(r) or "")
    if e.who then
        local rest = out.status
        out.status = e.who .. ", " .. rest
        out.owned = function(name) return D.Who(e, name) .. ", " .. rest end -- the same with a shortened name
    end
    local deaths = Format.Deaths(r.stats.deaths)
    if deaths then out.played = out.played .. ", " .. deaths end

    local n = Amount(r.stats, tab, q.faction)
    if n == 0 then return out end
    out.number = D.Full(tab, Value(e, q))
    out.unit = TEXT[tab].unit .. (q.perHour and " / hr" or "")
    local what = tab == "rep" and r.stats.rep[q.faction].name or tab == "gold" and "earned" or q.perHour and "in total" or ""
    local other = q.perHour and D.Signed(tab, n) or perHour(n, r, function(v) return D.Full(tab, v) end)
    out.second = other .. (what ~= "" and (" " .. GREY .. what .. "|r") or "")
    local net = Stats.NetGold(r.stats)
    if tab == "gold" and net ~= n then out.net = D.Signed("gold", net) .. GREY .. " net, with mail and spending|r" end
    out.compare = D.Compare(e, q, peers)
    out.rank = D.Rank(e, q, peers)
    return out
end

-- { name, win, total } of each battleground over all of the character's matches won or lost,
-- archived ones included, the most played first.
function D.WinRates(entries)
    local byName, list = {}, {}
    local function count(name, wins, losses)
        if wins + losses == 0 then return end
        local x = byName[name]
        if not x then
            x = { name = name, win = 0, total = 0 }
            byName[name], list[#list + 1] = x, x
        end
        x.win, x.total = x.win + wins, x.total + wins + losses
    end
    for _, e in ipairs(entries) do
        local r = e.record
        if e.kind == "run" and r.kind == "battleground" then
            count(tostring(r.name or "Battleground"), r.result == "win" and 1 or 0, r.result == "loss" and 1 or 0)
        end
    end
    for _, p in ipairs(archivedPlaces(entries)) do
        if p.kind == "battleground" then count(p.name, p.wins or 0, p.losses or 0) end
    end
    table.sort(list, function(a, b)
        if a.total ~= b.total then return a.total > b.total end
        return a.name < b.name
    end)
    return list
end

-- Said on hover over the auction rows.
D.AUCTION_TIP = { "Farm value (auction)", "Loot at Auctionator's last scanned prices,",
    "before the auction house cut: an estimate.", "Items without one count at vendor price." }

-- Rows of the middle column: { head = true, text, value } for a heading, { note = true, text },
-- or a line with text, color, share, value, rate, and `faction` or `link` when it can be clicked.
-- `lifetime` is the character's lifetime jumps record, if it has one (see Jumps.lua).
-- `entries` are the character's records, for the win rates over all matches.
function D.Breakdown(e, q, maxLevel, lifetime, entries)
    local st, tab = e.record.stats, q.tab
    local rows = {}
    local function head(text, value) rows[#rows + 1] = { head = true, text = text, value = value } end
    local function note(text) rows[#rows + 1] = { note = true, text = text } end
    local function line(text, value, rate) rows[#rows + 1] = { text = text, value = value, rate = rate } end
    local function count(text, n) line(text, Format.Number(n), perHour(n, e.record, Format.Number)) end
    local function nothing(extra)
        note("No " .. TEXT[tab].none .. " in this " .. (e.kind == "run" and "run" or "session") .. "." .. (extra or ""))
    end
    local function sources(total, fmt)
        for _, part in ipairs(D.Parts(st, tab)) do
            if part.amount ~= 0 then
                rows[#rows + 1] = { text = part.text, color = part.color, share = round(part.amount / total * 100) .. "%",
                    value = D.Full(tab, part.amount), rate = perHour(part.amount, e.record, fmt) }
            end
        end
    end

    if tab == "xp" then
        local total = Amount(st, tab)
        if total == 0 then
            local level = tonumber(e.session.startLevel)
            nothing(level and maxLevel and level >= maxLevel and (" You were already level " .. level .. ".") or nil)
            return rows
        end
        head("Where it came from")
        sources(total, Format.Short)
        head("Also")
        count("Mobs killed", st.kills)
    elseif tab == "honor" then
        local matches = Stats.Matches(e.kind == "run" and { e.record } or e.record.runs)
        local fought = matches.played + matches.left + matches.unknown > 0
        if not fought and not Stats.HasHonor(st) and st.rankPoints <= 0 then nothing() return rows end
        head("Player kills")
        count("Honorable kills", st.honorKills)
        if st.killingBlows > 0 then count("Killing blows", st.killingBlows) end
        if not st.deaths then
            line("Deaths", GREY .. "not recorded|r")
        elseif st.deaths > 0 then
            count("Deaths", st.deaths)
        end
        if st.rankPoints > 0 then count("Rank Points", st.rankPoints) end
        if fought and e.kind == "run" then
            head("Battleground", Format.Result(e.record, GREY))
        elseif fought then
            local text = Format.Matches(matches, ", ")
            if matches.left > 0 then text = text .. (text ~= "" and ", " or "") .. matches.left .. " left early" end
            head("Battlegrounds", text)
            if matches.winRuns > 0 then line("Honor per win", Format.Number(matches.winHonor / matches.winRuns)) end
            if matches.lossRuns > 0 then line("Honor per loss", Format.Number(matches.lossHonor / matches.lossRuns)) end
        end
        if matches.left > 0 then note("A match you leave isn't a loss.") end
        if matches.unknown > 0 and matches.played + matches.left == 0 then
            note(matches.old > 0 and "Played before results were saved." or "The game didn't say who won.")
        end
        local rates = fought and D.WinRates(entries or {}) or {}
        if #rates > 0 then head(e.name and "All of " .. whose(e) .. " matches" or "All your matches", "won") end
        for _, x in ipairs(rates) do
            line(x.name, x.win .. " of " .. x.total, round(x.win / x.total * 100) .. "%")
        end
    elseif tab == "gold" then
        local g, total = st.gold, Amount(st, tab)
        if total == 0 then
            nothing()
        else
            head("Earned", D.Full(tab, total))
            sources(total, function(v) return D.Full(tab, v) end)
        end
        local extra = g.mail ~= 0 or g.other ~= 0 or g.spent ~= 0
        if extra then
            head("Not counted as earned")
            if g.mail ~= 0 then line("Mail", D.Full(tab, g.mail)) end
            if g.other ~= 0 then line("Other", D.Full(tab, g.other)) end
            local repairs = g.repairs or 0
            if repairs > 0 then line("Repairs", D.Full(tab, -repairs)) end
            if g.spent ~= repairs then line(repairs > 0 and "Other spending" or "Spent", D.Full(tab, repairs - g.spent)) end
        end
        if extra or total ~= 0 then
            line("Net", D.Signed(tab, Stats.NetGold(st)))
            rows[#rows].total = true
        end
        local function farm(name, part, value, sum, tip)
            if not value then
                if total ~= 0 then
                    head(name)
                    note("Not recorded for this " .. (e.kind == "run" and "run" or "session") .. ".")
                end
            elseif value > 0 then
                head(name, D.Full(tab, sum))
                rows[#rows].tip = tip
                line(part, D.Full(tab, value), perHour(value, e.record, function(v) return D.Full(tab, v) end))
                rows[#rows].tip = tip
            end
        end
        farm("Farm value", "Items (vendor)", st.lootValue, Stats.FarmValue(st))
        -- An unknown value is only worth a mention while Auctionator is there to record it.
        if ns.db.settings.showAuctionValue and (st.auctionValue or ns.Auction.Available()) then
            farm("Farm value (auction)", "Items (auction)", st.auctionValue, Stats.FarmValueAuction(st), D.AUCTION_TIP)
        end
    elseif tab == "rep" then
        local list = Stats.RepList(st)
        if #list == 0 then nothing() return rows end
        head("Factions")
        for _, f in ipairs(list) do
            line(f.name, D.Signed(tab, f.net), perHour(f.net, e.record, Format.Number))
            rows[#rows].faction, rows[#rows].on = f.id, f.id == q.faction
        end
    elseif tab == "jumps" then
        if st.jumps == 0 then
            nothing()
        else
            head(e.kind == "run" and "This run" or "This session")
            count("Jumps", st.jumps)
            line("Best streak", Format.Number(st.jumpStreak))
        end
        if lifetime then
            head("Lifetime")
            line("Jumps", Format.Number(lifetime.jumps))
            line("Best streak", Format.Number(lifetime.bestStreak))
        end
    else
        local items = st.loot.notable
        if st.loot.count == 0 and #items == 0 then nothing() return rows end
        head("Notable items", #items > 0 and Format.Number(#items) or nil)
        for _, link in ipairs(items) do
            line(tostring(link))
            rows[#rows].link = link
        end
        if #items == 0 then note("Nothing green or better.") end
    end
    return rows
end
