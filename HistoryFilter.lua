-- Taco Sesh Tracker: what the history window covers: one character or all of them, a range of days,
-- a type of run or one place. It picks the records and works out the totals; pure functions, and
-- nothing here changes a saved record.
--
-- A filter is { range = "all", "today", "week" or "month", back = how many such ranges ago (nil: now), kind = nil or a run's kind, place = nil
-- or a place as from HistoryData.Place }. A session counts on the day it started, and its runs with it.
--
-- The window redraws every second, so a view (F.View) is kept until something in it changes. Its
-- entries point at the saved records, so amounts read through them are always current. Only the
-- session being played changes by itself: what depends on its amounts is checked by a short text
-- of the facts that matter (liveKey), and the totals of all the other sessions are kept.
local _, ns = ...
local F = {}
ns.HistoryFilter = F

local Stats, Format, D, T = ns.Stats, ns.Format, ns.HistoryData, ns.Totals

F.ALL = "*" -- in place of a character's key: all of them

-- `during` ends sentences such as "No sessions in the last 7 days."
F.RANGES = {
    { key = "today", text = "Today", days = 1, during = "today" },
    { key = "week", text = "7 days", days = 7, during = "in the last 7 days" },
    { key = "month", text = "30 days", days = 30, during = "in the last 30 days" },
    { key = "all", text = "All time" },
}
F.KINDS = {
    { key = "dungeon", title = "Dungeons", all = "All dungeons", name = "dungeon" },
    { key = "raid", title = "Raids", all = "All raids", name = "raid" },
    { key = "battleground", title = "Battlegrounds", all = "All battlegrounds", name = "battleground" },
    { key = "manual", title = "Manual runs", all = "All manual runs", name = "manual" },
}

local function find(list, key)
    for _, x in ipairs(list) do if x.key == key then return x end end
end

local function tableOf(v) return type(v) == "table" and v or {} end

local function plural(n, word) return Format.Number(n) .. " " .. word .. (n == 1 and "" or "s") end

function F.New() return { range = "all" } end

function F.Active(filter) return filter.range ~= "all" or filter.kind ~= nil end

-- Around noon of the first and last day of a filter, so a clock change can't skip a day; nothing for all time.
local function noons(filter)
    local days = tableOf(find(F.RANGES, filter.range)).days
    if not days then return nil, nil end
    local now = time()
    local noon = now + (12 - tonumber(date("%H", now))) * 3600
    local last = noon - (filter.back or 0) * days * 86400
    return last - (days - 1) * 86400, last, days
end

-- The first and last day of a filter, as in Totals.Day; nothing for all time.
function F.Days(filter)
    local first, last = noons(filter)
    return T.Day(first), T.Day(last)
end

-- "7 days"; for an earlier range its dates: "Dec 9 - 15", or "Yesterday" and "Sat, Dec 20" for a day.
function F.RangeText(filter)
    local back = filter.back or 0
    local first, last, days = noons(filter)
    if not first or back == 0 then return find(F.RANGES, filter.range).text end
    if days == 1 then return back == 1 and "Yesterday" or date("%a, ", last) .. D.MonthDay(last) end
    return D.MonthDay(first) .. " - " .. (date("%b", first) == date("%b", last) and tostring(tonumber(date("%d", last))) or D.MonthDay(last))
end

-- The time of the same length before a filter's, in a sentence: "the 7 days before".
function F.BeforeText(filter)
    local days = find(F.RANGES, filter.range).days
    return days == 1 and "the day before" or "the " .. days .. " days before"
end

-- Whether the characters of a view have anything from before its first day.
function F.HasOlder(v)
    if not v.from then return false end
    for _, c in ipairs(v.chars) do
        for _, e in ipairs(v.own[c.key]) do
            local day = e.kind == "session" and T.DayOf(e.record)
            if day and day ~= T.NO_DAY and day < v.from then return true end
        end
        for day in pairs(tableOf(tableOf(c.char.archive).days)) do
            if type(day) == "string" and day ~= T.NO_DAY and day < v.from then return true end
        end
    end
    return false
end

-- "dungeon", of a filter's kind.
function F.KindName(kind) return find(F.KINDS, kind).name end

-- "Everything", "All raids", "Deadmines".
function F.WhatText(filter)
    if filter.place then return D.PlaceLabel(filter.place) end
    return filter.kind and find(F.KINDS, filter.kind).all or "Everything"
end

---------------------------------------------------------------------------
-- The view
---------------------------------------------------------------------------
local function matches(filter, record)
    if filter.place then return D.SamePlace(filter.place, D.Place(record)) end
    return D.KindOf(record) == filter.kind
end

local function inRange(v, session)
    if not v.from then return true end
    local day = T.DayOf(session)
    return day ~= T.NO_DAY and day >= v.from and day <= v.to
end

-- Everything that decides which records are in a view, as a list to compare.
local function signature(spec)
    local filter, own = spec.filter, ns.char
    local from, to = F.Days(filter)
    local sig = { spec.all or false, spec.key or false, filter.range, filter.back or 0, filter.kind or false, filter.place or false, from or false, to or false,
        T.Day(time()) or false } -- "Today" turns into "Yesterday"
    local function add(key, char)
        local sessions = tableOf(char.sessions)
        local current = tableOf(char.current)
        for _, x in ipairs({ key, char, char.name or false, char.surname or false, char.class or false, char.level or false, char.current or false, #tableOf(current.runs), #sessions, sessions[1] or false, sessions[#sessions] or false }) do
            sig[#sig + 1] = x
        end
        -- Just after a session is closed, its last match can get a result and its loot a price.
        local function late(record)
            local stats = tableOf(tableOf(record).stats)
            sig[#sig + 1], sig[#sig + 2], sig[#sig + 3] = tableOf(record).result or false, stats.lootValue or false, stats.auctionValue or false
        end
        late(sessions[1])
        for _, run in ipairs(tableOf(tableOf(sessions[1]).runs)) do late(run) end
    end
    local characters = tableOf(ns.db and ns.db.characters)
    if spec.all then
        for key, char in pairs(characters) do
            if type(key) == "string" and type(char) == "table" then add(key, char) end
        end
    elseif type(characters[spec.key]) == "table" then
        add(spec.key, characters[spec.key])
    end
    -- A run in progress can turn out to be in another wing, and a match stopped by hand counts only
    -- once it is known that no later run took it over.
    if filter.kind and own and type(own.current) == "table" then
        for _, run in ipairs(tableOf(own.current.runs)) do
            sig[#sig + 1] = type(run) == "table" and matches(filter, run)
            sig[#sig + 1] = tableOf(run).result or false
        end
    end
    return sig
end

local function same(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end

local function build(spec, sig)
    local filter = spec.filter
    local v = { signature = sig, all = spec.all, filter = filter, chars = {}, own = {}, blocks = {}, entries = {}, sessions = {}, runs = {},
        key = spec.key, unit = filter.kind and "run" or "session", byRecord = {}, position = {}, cache = {} }
    v.from, v.to = F.Days(filter)
    local characters = tableOf(ns.db and ns.db.characters)
    local order = {}
    for _, c in ipairs(D.Characters(characters)) do
        if spec.all or c.key == spec.key then
            local char = characters[c.key]
            local isOwn = char == ns.char
            local own = D.Entries(char, isOwn)
            v.chars[#v.chars + 1] = { key = c.key, name = c.name, char = char }
            v.own[c.key] = own
            v.any = v.any or #own > 0 or next(tableOf(tableOf(char.archive).days)) ~= nil
            local block
            for _, e in ipairs(own) do
                e.char = c.key
                if spec.all then e.name, e.short, e.class, e.who = c.name, c.short, c.class, D.ClassColor(c.class) .. c.name .. "|r" end
                if e.kind == "session" then
                    block = {}
                    v.blocks[e.record] = block
                    order[#order + 1] = { block = block, start = D.Start(e), at = #order, current = e.current }
                    if e.current then v.live = block end
                end
                block[#block + 1] = e
            end
        end
    end
    -- One character's sessions stay in the order they are saved in.
    if spec.all then
        table.sort(order, function(a, b)
            if a.current ~= b.current then return a.current end
            if a.start ~= b.start then return a.start > b.start end
            return a.at < b.at
        end)
    end
    for _, o in ipairs(order) do
        local block, taken = o.block, nil
        if inRange(v, block[1].record) then
            if filter.kind then
                taken = { block[1] }
                for i = 2, #block do
                    if matches(filter, block[i].record) then taken[#taken + 1] = block[i] end
                end
                if #taken == 1 then taken = nil end
            else
                taken = block
            end
        end
        for _, e in ipairs(taken or {}) do
            v.entries[#v.entries + 1], v.byRecord[e.record] = e, e
            if e.kind == "session" then
                v.sessions[#v.sessions + 1] = e
                v.position[e.record] = #v.sessions
            end
        end
        -- Runs are saved oldest first inside their session.
        for i = #(taken or {}), 2, -1 do v.runs[#v.runs + 1] = taken[i] end
    end
    return v
end

-- The records the window covers:
--   entries: as from HistoryData.Entries, only what fits the filter; sessions: the sessions among them;
--     runs: the runs among them, newest first
--   unit: "run" when a type or place is picked, else "session": what the filter is about
--   byRecord, position: a record's entry, and a session's place in `sessions`
--   own[key]: all entries of a character, whatever the filter: what "your usual" is about
--   any: whether these characters have any session at all, kept or archived, whatever the filter
--   blocks[session]: a session's entry and those of all its runs; live: that of the session being played
-- An entry has `char`, its character's key, and with all characters also `name`, `who` (in color),
-- `class` and `short` (see HistoryData.Characters).
-- spec: { all, key, filter }. Gives `old` back while nothing in it changed.
function F.View(old, spec)
    local sig = signature(spec)
    if old and same(old.signature, sig) then return old end
    return build(spec, sig)
end

-- What about the session being played can change a list: which stats it has, and if it has a rate yet.
local function liveKey(v, q, e)
    local parts = {}
    for i, x in ipairs(v.live or {}) do
        parts[i] = (D.Amount(x.record.stats, q.tab, q.faction) ~= 0 and "+" or "-") .. (D.Value(x, q) and "+" or "-")
            .. (e and e.kind == "run" and x.kind == "run" and D.PlaceLabel(D.Place(x.record)) or "")
    end
    return table.concat({ q.tab, tostring(q.faction), tostring(q.perHour), q.scope, table.concat(parts, "/") }, "|")
end

-- HistoryData.Pool for a view.
function F.Pool(v, q)
    local c, key = v.cache.pool, liveKey(v, q)
    if not c or c.key ~= key then
        c = { key = key }
        c.bars, c.total, c.earned = D.Pool(v.entries, q)
        v.cache.pool = c
    end
    return c.bars, c.total, c.earned
end

-- HistoryData.Peers: always from all records of the character `e` belongs to.
function F.Peers(v, e, q)
    local c, key = v.cache.peers, liveKey(v, q, e)
    if not c or c.key ~= key or c.record ~= e.record then
        c = { key = key, record = e.record, list = D.Peers(v.own[e.char], e, q) }
        v.cache.peers = c
    end
    return c.list
end

-- The factions of a view, those only the archive knows included. With a type or a place, those of its
-- runs: the rest of their sessions isn't in the totals.
function F.Factions(v)
    local parts = {}
    for _, e in ipairs(v.live or {}) do
        for id, f in pairs(e.record.stats.rep) do parts[#parts + 1] = f.net ~= 0 and id or 0 end
    end
    local key = table.concat(parts, "|")
    local c = v.cache.factions
    if not c or c.key ~= key then
        local entries = { { record = { stats = F.Totals(v).stats } } }
        for _, e in ipairs(v.entries) do
            if e.kind == "run" or not v.filter.kind then entries[#entries + 1] = e end
        end
        c = { key = key, list = D.Factions(entries) }
        v.cache.factions = c
    end
    return c.list
end

---------------------------------------------------------------------------
-- Totals
---------------------------------------------------------------------------
-- The totals of a list of records, whatever their days.
local function sumOf(records) return T.ForCharacter({ sessions = records }) end

-- How many sessions of a view are in the archive.
local function archivedCount(v)
    if not v.cache.archived then
        local n = 0
        for _, x in ipairs(v.chars) do
            if type(x.char.archive) == "table" then n = n + T.ForCharacter({ archive = x.char.archive }, v.from, v.to).sessions end
        end
        v.cache.archived = n
    end
    return v.cache.archived
end

-- How many runs a list has, newest first. A match split over several counts once, when they are all in the list;
-- the part that is "split" can be the one before the end or what came after it. See take in HistorySubject.
local function countRuns(list)
    local n, open, seen = 0, {}, {}
    for i = #list, 1, -1 do
        local r, char = list[i].record, list[i].char or ""
        local match = r.kind == "battleground"
        if match and r.result == "split" then
            if not open[char] and not (r.partial and seen[char]) then open[char], n = true, n + 1 end
        else
            if not (match and open[char]) then n = n + 1 end
            if match then open[char], seen[char] = nil, true end
        end
    end
    return n
end

-- How many sessions, or runs, a view covers: as in F.Totals, without adding anything up.
function F.Count(v)
    if not v.filter.kind then return #v.sessions + archivedCount(v) end
    return countRuns(v.runs)
end

local function closedTotals(v)
    local c = { parts = {}, archived = archivedCount(v), archivedRuns = 0, runs = 0, bySession = 0 }
    if v.filter.kind then
        local records = {}
        for _, e in ipairs(v.entries) do
            if e.kind == "session" then
                c.bySession = c.bySession + 1
            else
                if not (v.live and e.session == v.live[1].record) then records[#records + 1] = e.record end
            end
        end
        c.runs = countRuns(v.runs)
        c.parts[1] = sumOf(records)
        for _, x in ipairs(v.chars) do
            for _, p in pairs(tableOf(tableOf(x.char.archive).places)) do
                local fits = type(p) == "table" and (v.filter.place and D.SamePlace(v.filter.place, p) or not v.filter.place and D.KindOf(p) == v.filter.kind)
                if fits then c.archivedRuns = c.archivedRuns + (tonumber(p.runs) or 0) end
            end
        end
    else
        for i, x in ipairs(v.chars) do c.parts[i] = T.ForCharacter(x.char, v.from, v.to) end
    end
    return c
end

-- A view's totals, as from Totals.ForCharacter, archive included. With a type or a place they are
-- those of its runs: `runs` is how many, in `bySession` sessions, and `archivedRuns` how many of the
-- archive are only counted. `archived` is the number of archived sessions in the range.
function F.Totals(v)
    local c = v.cache.totals
    if not c then
        c = closedTotals(v)
        c.sum = T.Combine(c.parts)
        v.cache.totals = c
    end
    local live = {}
    if v.live and v.filter.kind then
        for _, e in ipairs(v.live) do
            if e.kind == "run" and v.byRecord[e.record] then live[#live + 1] = e.record end
        end
    elseif v.live and inRange(v, v.live[1].record) then
        live[1] = v.live[1].record
    end
    local total = T.Combine(#live > 0 and { c.sum, sumOf(live) } or { c.sum })
    total.archived, total.archivedRuns = c.archived, c.archivedRuns
    if v.filter.kind then total.runs, total.bySession = c.runs, c.bySession end
    return total
end

-- The archived days in a view's range, as saved (see Totals.lua). A type or place has none: the archive
-- only counts its runs.
function F.ArchivedDays(v)
    local list = {}
    for _, c in ipairs(v.filter.kind and {} or v.chars) do
        for day, total in pairs(tableOf(tableOf(c.char.archive).days)) do
            if type(total) == "table" and (not v.from or day ~= T.NO_DAY and day >= v.from and day <= v.to) then list[#list + 1] = total end
        end
    end
    return list
end

-- The archives of a view's characters with only the places that fit its filter, for HistoryData.WinRates.
function F.ArchivedPlaces(v)
    local filter, places = v.filter, {}
    for _, c in ipairs(v.chars) do
        for _, p in pairs(tableOf(tableOf(c.char.archive).places)) do
            if type(p) == "table" and (not filter.kind or filter.place and D.SamePlace(filter.place, p) or not filter.place and D.KindOf(p) == filter.kind) then
                places[#places + 1] = p
            end
        end
    end
    return { { places = places } }
end

-- What the totals leave out or can't show as bars.
function F.Notes(v, total)
    local notes = {}
    if total.runs then
        if total.archivedRuns > 0 and total.archived > 0 then
            if v.from then
                notes[1] = "Older runs in the archive have no dates, so they aren't counted here."
            else
                notes[1] = plural(total.archivedRuns, "older run") .. " in the archive: only counted, without amounts or bars."
            end
        end
    elseif total.archived > 0 then
        notes[1] = plural(total.archived, "archived session") .. ": in the amounts, but not in the rates or the bars."
    end
    return notes
end

---------------------------------------------------------------------------
-- Wording and choices
---------------------------------------------------------------------------
-- Why nothing in the history fits the filter.
function F.EmptyReason(v, total)
    local filter = v.filter
    local range = find(F.RANGES, filter.range)
    local during = (filter.back or 0) > 0 and "in " .. F.RangeText(filter) or range.during
    if (filter.back or 0) > 0 and range.days == 1 then during = filter.back == 1 and "yesterday" or "on " .. F.RangeText(filter) end
    if filter.kind then
        local what = filter.place and D.PlaceLabel(filter.place) or find(F.KINDS, filter.kind).name
        if not v.from then
            if total.archivedRuns > 0 then
                return "Only in the archive: " .. plural(total.archivedRuns, what .. " run") .. ", counted without amounts or bars."
            end
            return "No " .. what .. " runs" .. (v.all and " on any character" or "") .. " yet."
        end
        return "No " .. what .. " runs " .. during .. "."
            .. (total.archivedRuns > 0 and total.archived > 0 and " Older ones in the archive have no dates." or "")
    end
    if total.sessions > 0 then
        return "Only in the archive: the totals of " .. plural(total.sessions, "session") .. " are kept, but not a bar for each."
    end
    if v.live and v.from and (filter.back or 0) == 0 then return "No sessions started " .. during .. ". The one you are playing began before that." end
    return "No sessions " .. (during or "yet") .. "."
end

-- The places that can be picked, by type: { kind (of F.KINDS), places = { { place, text } } }, only
-- types there are runs of. From all runs of the view's characters, archived ones included.
function F.Places(v)
    local byKind = {}
    local function add(place)
        local kind = D.KindOf(place)
        local list = byKind[kind] or {}
        byKind[kind] = list
        for _, x in ipairs(list) do if D.SamePlace(x.place, place) then return end end
        list[#list + 1] = { place = place, text = D.PlaceLabel(place) }
    end
    for _, c in ipairs(v.chars) do
        for _, e in ipairs(v.own[c.key]) do
            if e.kind == "run" then add(D.Place(e.record)) end
        end
        for _, p in pairs(tableOf(tableOf(c.char.archive).places)) do
            if type(p) == "table" and type(p.name) == "string" then add({ kind = p.kind, map = p.map, name = p.name, wing = p.wing }) end
        end
    end
    local groups = {}
    for _, kind in ipairs(F.KINDS) do
        local places = byKind[kind.key]
        if places then
            table.sort(places, function(a, b) return a.text < b.text end)
            groups[#groups + 1] = { kind = kind, places = places }
        end
    end
    return groups
end
