-- Taco Sesh Tracker: totals over many sessions, and the archive of the ones that no longer fit in
-- the history (Session.HISTORY_CAP).
--
-- Everything here is a total: one session, one archived day, a range of days or several characters.
--   { sessions, played, active, counts = { ["gold.loot"] = 120, deaths = 3, away = 40, ... },
--     missing = { deaths = { sessions = 2, active = 900 } }, rep = { [factionID] = { name, net } } }
-- `counts` holds every number of a counter set by its path (see Stats.lua), so a new counter needs
-- no change here. A counter is unknown in some sessions: `missing` says in how many, and for how
-- much active time. One that isn't in `counts` at all is unknown in all of them.
--
-- A character's archive is char.archive = { days = { ["2026-12-21"] = total }, places = { [key] = place },
-- zones = { ["2026-12-21"] = ... } } (see Zones.lua).
-- Older versions of the addon ignore it. Notable items and boss kills are not kept.
local _, ns = ...
local T = ns:NewModule("Totals")
local Stats, D = ns.Stats, ns.HistoryData

T.NO_DAY = "unknown" -- the archive's day for sessions with no usable time

---------------------------------------------------------------------------
-- Reading saved values
---------------------------------------------------------------------------
-- v when it is an ordinary number: not NaN or infinite, which damaged data can hold.
local function number(v)
    return type(v) == "number" and v == v and v > -math.huge and v < math.huge and v or nil
end

local function positive(v) return math.max(0, number(v) or 0) end

local function tableOf(v) return type(v) == "table" and v or {} end

---------------------------------------------------------------------------
-- Totals
---------------------------------------------------------------------------
local function empty()
    return { sessions = 0, played = 0, active = 0, counts = {}, missing = {}, rep = {} }
end

-- Adds the total `from` to `into`.
local function add(into, from)
    local counts, missing = into.counts, into.missing
    local function gap(path, sessions, active)
        if sessions <= 0 then return end
        local m = missing[path] or { sessions = 0, active = 0 }
        m.sessions, m.active = m.sessions + sessions, m.active + active
        missing[path] = m
    end
    for path, n in pairs(from.counts) do
        if counts[path] == nil then
            gap(path, into.sessions, into.active) -- nothing so far had it
            counts[path] = n
        elseif Stats.MAXIMA[path] then
            counts[path] = math.max(counts[path], n)
        else
            counts[path] = counts[path] + n
        end
        local m = from.missing[path]
        if m then gap(path, m.sessions, m.active) end
    end
    for path in pairs(counts) do
        if from.counts[path] == nil then gap(path, from.sessions, from.active) end
    end
    into.sessions, into.played, into.active = into.sessions + from.sessions, into.played + from.played, into.active + from.active
    for id, f in pairs(from.rep) do
        local e = into.rep[id] or { net = 0 }
        e.name, e.net = f.name or e.name, e.net + f.net
        into.rep[id] = e
    end
    return into
end

-- Whether a path can hold a number: not one below a counter, or a group of counters itself, as in
-- damaged data. A path Stats.lua doesn't know may come from a newer version.
local SHAPE = Stats.New()
local function shaped(path)
    if ("." .. path .. "."):find("..", 1, true) then return false end -- an empty part
    local at = SHAPE
    for part in path:gmatch("[^%.]+") do
        if type(at) ~= "table" then return false end
        at = at[part]
        if at == nil then return true end
    end
    return type(at) == "number"
end

local fitting = {} -- by path: the same few come back for every session
local function fits(path)
    if fitting[path] == nil then fitting[path] = shaped(path) end
    return fitting[path]
end

-- Collects the numbers of a counter set by path. Lists, texts and reputation aren't counters.
local function collect(set, counts, prefix)
    for k, v in pairs(set) do
        if type(k) == "string" and not (prefix == "" and k == "rep") then
            if type(v) == "table" then
                collect(v, counts, prefix .. k .. ".")
            elseif number(v) and fits(prefix .. k) then
                counts[prefix .. k] = v
            end
        end
    end
    return counts
end

-- The counter set of a total: like that of a session, without notable items. What no session
-- recorded is nil where Stats.lua allows that.
local function toStats(total)
    local set = { rep = {} }
    for path, n in pairs(total.counts) do
        local at, last = set, path:match("[^%.]+$")
        for part in path:gmatch("([^%.]+)%.") do
            if type(at[part]) ~= "table" then at[part] = {} end
            at = at[part]
        end
        if last and at[last] == nil then at[last] = n end
    end
    set.away, set.farmValue, set.farmValueAuction = nil, nil, nil -- not counters of a set
    for id, f in pairs(total.rep) do set.rep[id] = { name = f.name, net = f.net } end
    return Stats.Repair(set)
end

local function repairRep(rep)
    local out = {}
    for id, f in pairs(tableOf(rep)) do
        if number(id) and type(f) == "table" and number(f.net) then
            out[id] = { name = type(f.name) == "string" and f.name or "Faction " .. id, net = f.net }
        end
    end
    return out
end

local function ofSession(s)
    local total = empty()
    total.sessions, total.played = 1, positive(s.played)
    total.active = Stats.Active({ played = total.played, away = number(s.away) })
    total.counts = collect(tableOf(s.stats), {}, "")
    total.rep = repairRep(tableOf(s.stats).rep)
    total.counts.away = number(s.away) and positive(s.away)
    -- Summed as such: over sessions that don't all know their loot's value, it can't be worked out
    -- from the sums of its parts.
    local counts = total.counts
    local set = { lootValue = counts.lootValue, auctionValue = counts.auctionValue,
        gold = { loot = counts["gold.loot"] or 0, quest = counts["gold.quest"] or 0 } }
    total.counts.farmValue, total.counts.farmValueAuction = Stats.FarmValue(set), Stats.FarmValueAuction(set)
    return total
end

---------------------------------------------------------------------------
-- Days
---------------------------------------------------------------------------
-- t when it is a time a session can have had; damaged data can hold others.
function T.Time(t)
    t = number(t)
    return t and t > 0 and t < 4102444800 and t or nil -- 2100; date() fails on absurd ones
end

-- The local date of a time, like "2026-12-21": what days are saved and compared by. nil when it isn't one.
function T.Day(t)
    t = T.Time(t)
    return t and date("%Y-%m-%d", t)
end

-- A session counts on the day it started, even when it went on past midnight.
local function dayOf(s) return T.Day(s.start) or T.Day(s.stop) or T.NO_DAY end
T.DayOf = dayOf

local function inRange(day, from, to)
    if not from and not to then return true end
    return day ~= T.NO_DAY and (not from or day >= from) and (not to or day <= to)
end

---------------------------------------------------------------------------
-- The archive
---------------------------------------------------------------------------
-- What the history says about a place, of the runs no longer in it:
-- { kind, map, name, wing (see HistoryData's Place), runs, timed, time, best, wins, losses, draws }.
local function placeKey(p)
    return table.concat({ tostring(p.kind), tostring(p.map or ""), p.name:lower(), p.wing or "" }, "|")
end

local PLACE_COUNTS = { "runs", "timed", "time", "wins", "losses", "draws" }

local function copyPlace(p)
    local c = { kind = p.kind, map = p.map, name = p.name, wing = p.wing, best = p.best }
    for _, k in ipairs(PLACE_COUNTS) do c[k] = p[k] end
    return c
end

local FIELD = { win = "wins", loss = "losses", draw = "draws" }

-- The places of `saved` that the session's runs change, as changed copies by key.
local function placesWith(saved, session)
    local changed = {}
    for _, e in ipairs(D.Entries({ sessions = { session } })) do
        local r = e.record
        if e.kind == "run" and r.result ~= "split" then -- a split match counts for the run it ended in
            local place = D.Place(r)
            if type(place.kind) ~= "string" then place.kind = nil end
            local key = placeKey(place)
            local p = changed[key]
            if not p then
                p = copyPlace(saved[key] or place)
                p.runs, p.timed, p.time = p.runs or 0, p.timed or 0, p.time or 0
                changed[key] = p
            end
            p.runs = p.runs + 1
            local t = number(tonumber(r.played))
            if t and D.Finished(e) then
                p.timed, p.time, p.best = p.timed + 1, p.time + t, math.min(p.best or t, t)
            end
            local field = r.kind == "battleground" and FIELD[r.result]
            if field then p[field] = (p[field] or 0) + 1 end
        end
    end
    return changed
end

-- Moves the oldest sessions beyond `cap` into the archive. All that could go wrong is done on copies
-- first; then the session is taken out and counted in one go, so it is never in both or in neither.
function T.Trim(char, cap)
    local list = char.sessions
    while #list > cap do
        local s = list[#list]
        if type(s) == "table" then
            local archive = type(char.archive) == "table" and char.archive or {}
            local days, places = tableOf(archive.days), tableOf(archive.places)
            local key = dayOf(s)
            local day = empty()
            if days[key] then add(day, days[key]) end
            add(day, ofSession(s))
            local changed = placesWith(places, s)
            local zones = tableOf(archive.zones)
            local zoneDay = ns.Zones.Archived(zones[key], s)

            days[key] = day
            for k, p in pairs(changed) do places[k] = p end
            if zoneDay then zones[key] = zoneDay end
            archive.days, archive.places, archive.zones = days, places, zones
            char.archive = archive
        end
        list[#list] = nil
    end
end

-- Adds the zones of a character's archived sessions, by day as in T.ForCharacter, to a sum of Zones.lua.
-- `only(day)` leaves out the archived days (counts, sessions) it is false for.
function T.ArchivedZones(sum, char, from, to, only)
    local archive = tableOf(tableOf(char).archive)
    for day, saved in pairs(tableOf(archive.zones)) do
        if type(day) == "string" and inRange(day, from, to) and (not only or only(tableOf(tableOf(archive.days)[day]))) then ns.Zones.AddArchived(sum, saved) end
    end
end

local function repairDay(day)
    local out = empty()
    out.sessions = math.max(1, math.floor(positive(day.sessions))) -- there was one, or there would be no day
    out.played = positive(day.played)
    out.active = math.min(out.played, number(day.active) and positive(day.active) or out.played)
    for path, n in pairs(tableOf(day.counts)) do
        if type(path) == "string" and number(n) and fits(path) then out.counts[path] = n end
    end
    for path, m in pairs(tableOf(day.missing)) do
        if out.counts[path] then
            -- When it can't be told how much is missing, nothing is known to be there.
            local n, active = number(tableOf(m).sessions), number(tableOf(m).active)
            out.missing[path] = { sessions = math.min(out.sessions, n and positive(n) or out.sessions),
                active = math.min(out.active, active and positive(active) or out.active) }
        end
    end
    out.rep = repairRep(day.rep)
    return out
end

local function repairPlace(p)
    if type(p.name) ~= "string" then return nil end
    local out = { name = p.name, kind = type(p.kind) == "string" and p.kind or nil, map = number(p.map),
        wing = type(p.wing) == "string" and p.wing or nil }
    for _, k in ipairs(PLACE_COUNTS) do out[k] = p[k] ~= nil and positive(p[k]) or nil end
    out.best = number(p.best)
    out.runs, out.timed, out.time = math.max(1, out.runs or 0), out.timed or 0, out.time or 0
    if not out.best or out.best <= 0 or out.timed <= 0 or out.time <= 0 then out.timed, out.time, out.best = 0, 0, nil end
    return out
end

local function repairArchive(archive)
    if type(archive) ~= "table" then return nil end
    local days, places = {}, {}
    for key, day in pairs(tableOf(archive.days)) do
        if type(day) == "table" and (key == T.NO_DAY or type(key) == "string" and key:find("^%d%d%d%d%-%d%d%-%d%d$")) then
            days[key] = repairDay(day)
        end
    end
    for key, p in pairs(tableOf(archive.places)) do
        places[key] = type(p) == "table" and repairPlace(p) or nil
    end
    archive.days, archive.places = days, places
    return archive
end

function T:OnInit()
    for _, char in pairs(ns.db.characters) do
        if type(char) == "table" and char.archive ~= nil then char.archive = repairArchive(char.archive) end
    end
end

---------------------------------------------------------------------------
-- For the windows
---------------------------------------------------------------------------
-- The fields to read of a total: sessions, played, active; `stats`, a counter set for
-- HistoryData.Amount, Stats.NetGold and the like; `away`, `farmValue` and `farmValueAuction`, nil when
-- unknown.
local function finish(total)
    total.stats = toStats(total)
    total.away, total.farmValue = total.counts.away, total.counts.farmValue
    total.farmValueAuction = total.counts.farmValueAuction
    return total
end

-- A character's totals from day `from` to day `to`, both included and as T.Day gives them; nil
-- leaves that end open. Each session is either still in the history or in the archive, never both.
-- `withCurrent` adds the session being played; another character's last session, which stays open
-- until that character logs in again, always counts. Sessions with no known day only count without a range.
function T.ForCharacter(char, from, to, withCurrent)
    local total = empty()
    char = tableOf(char)
    for day, saved in pairs(tableOf(tableOf(char.archive).days)) do
        if inRange(day, from, to) then add(total, saved) end
    end
    local function take(s)
        if type(s) == "table" and inRange(dayOf(s), from, to) then add(total, ofSession(s)) end
    end
    for _, s in pairs(tableOf(char.sessions)) do take(s) end
    if withCurrent or char ~= ns.char then take(char.current) end
    return finish(total)
end

-- The sum of several totals, such as those of all characters. Gold mailed from one's own character
-- to another can't be told from other mail: it is in the receiver's stats.gold.mail and in the
-- sender's stats.gold.spent. So show mail as a figure of its own, not as gold earned.
function T.Combine(totals)
    local total = empty()
    for _, t in ipairs(totals) do add(total, t) end
    return finish(total)
end

-- In how many of a total's sessions a counter was recorded, and their active time. 0 means "not
-- recorded", fewer than total.sessions "partly recorded". A rate of a partly recorded counter goes
-- by this active time. `path` is as in Stats.lua: "deaths", "gold.repairs"; also "away", "farmValue" and
-- "farmValueAuction".
function T.Known(total, path)
    if total.counts[path] == nil then return 0, 0 end
    local m = total.missing[path]
    if not m then return total.sessions, total.active end
    return total.sessions - m.sessions, total.active - m.active
end
