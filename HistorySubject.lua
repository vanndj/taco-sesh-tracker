-- Taco Sesh Tracker: the subject of the history window, which is the one thing all its numbers are
-- about: a range (every session, or every run of the activity picked, that a view of HistoryFilter
-- covers), one session, or one run. Pure functions; nothing here changes a saved record.
--
-- A subject is { kind = "range", "session" or "run", unit = "session" or "run", stats, played, away }, with
-- `entry` and `record` for a session or run, and `view`, `total` (HistoryFilter.Totals) and `count` for a range.
--
-- The rate of a range is worked out like "your usual": over the active time of only the sessions or runs
-- that earned the stat. Archived days don't tell which of their sessions did, so their amounts count and
-- their time doesn't; the texts say so.
--
-- The window redraws every second. What the closed sessions add up to is kept with the view
-- (v.cache), and only the session being played is added again each time.
local _, ns = ...
local S = {}
ns.HistorySubject = S

local Stats, Format, D, F, T = ns.Stats, ns.Format, ns.HistoryData, ns.HistoryFilter, ns.Totals

local function round(n) return math.floor(n + 0.5) end
local function tableOf(v) return type(v) == "table" and v or {} end
local Stat = D.Stat -- what a query is about: its tab, or the gold tab's measure
local function plural(n, word) return Format.Number(n) .. " " .. word .. (n == 1 and "" or "s") end
S.Plural = plural

---------------------------------------------------------------------------
-- The subject
---------------------------------------------------------------------------
-- Of entry `e`, or of everything the view covers. Without a view, an entry stands alone.
function S.Of(v, e)
    if e then
        local r = e.record
        return { kind = e.kind, unit = e.kind, entry = e, record = r, view = v, stats = r.stats, played = tonumber(r.played) or 0,
            away = tonumber(r.away) or 0, count = 1 }
    end
    local total = F.Totals(v)
    return { kind = "range", unit = v.unit, view = v, total = total, stats = total.stats, played = total.played, away = total.away or 0,
        count = total.runs or total.sessions }
end

-- "this session", "these runs", in a sentence such as "No honor in these runs."
local function this(sub)
    if sub.kind ~= "range" then return "this " .. sub.kind end
    if sub.count == 1 then return "this " .. sub.unit end
    return "these " .. sub.unit .. "s"
end

---------------------------------------------------------------------------
-- Adding up the records of a view
---------------------------------------------------------------------------
-- Stats that are no tab: how to read them from a record's counters, and from a Totals.lua total. nil: not recorded.
local READ = {
    kills = function(st) return st.kills end,
    farm = function(st, total) if total then return total.farmValue end return Stats.FarmValue(st) end,
    auction = function(st, total) if total then return total.farmValueAuction end return Stats.FarmValueAuction(st) end,
    lootValue = function(st) return st.lootValue end,
    auctionValue = function(st) return st.auctionValue end,
}
-- Where a stat's amount is in a counter set, for Totals.Known.
local PATHS = {
    xp = { "xp.kill", "xp.quest", "xp.other" }, gold = { "gold.loot", "gold.vendor", "gold.quest" }, honor = { "honor" },
    loot = { "loot.count" }, jumps = { "jumps" }, kills = { "kills" }, farm = { "farmValue" }, auction = { "farmValueAuction" },
    lootValue = { "lootValue" }, auctionValue = { "auctionValue" },
}

-- `stat`: one of HistoryData.TABS or READ. nil: not recorded.
local function amountOf(stats, stat, faction, total)
    local read = READ[stat]
    if read then return read(stats, total) end
    return D.Amount(stats, stat, faction)
end

-- count: records; known: how many of them recorded the stat, 0 included; earned: how many have any of it; all: their amount; sum, time: the amount and active
-- time of those with a rate of their own (HistoryData.Usual leaves out the others too). carried: by character, whether
-- the part of a match still waiting for its end earned the stat; last: whether the match before did. carriedKnown and
-- lastKnown: the same for having recorded it.
local function newTally() return { count = 0, known = 0, earned = 0, all = 0, sum = 0, time = 0, rated = 0, carried = {}, last = {}, carriedKnown = {}, lastKnown = {} } end

local function copyTally(t)
    local c = { count = t.count, known = t.known, earned = t.earned, all = t.all, sum = t.sum, time = t.time, rated = t.rated }
    for _, field in ipairs({ "carried", "last", "carriedKnown", "lastKnown" }) do
        c[field] = {}
        for k, v in pairs(t[field]) do c[field][k] = v end
    end
    return c
end

-- Adds an entry. Take them oldest first: a match split over two runs counts once, for the run it ended
-- in, when either part earned the stat.
local function take(t, e, stat, faction)
    local r = e.record
    local n = amountOf(r.stats, stat, faction)
    local known = n ~= nil
    n = n or 0
    if n ~= 0 then
        t.all = t.all + n
        local active = Stats.Active(r)
        if Stats.PerHour(n, active) then t.sum, t.time, t.rated = t.sum + n, t.time + active, t.rated + 1 end
    end
    if e.kind == "run" and r.kind == "battleground" then
        local char = e.char or ""
        local before, last = t.carried[char], t.last[char]
        if r.result == "split" then
            if r.partial and before == nil and last ~= nil then -- what came after the end of the one before
                if n ~= 0 and not last then t.earned, t.last[char] = t.earned + 1, true end
                if known and not t.lastKnown[char] then t.known, t.lastKnown[char] = t.known + 1, true end
            else
                t.carried[char] = before or n ~= 0
                t.carriedKnown[char] = t.carriedKnown[char] or known
            end
            return
        end
        known = known or t.carriedKnown[char] == true
        t.carried[char], t.carriedKnown[char] = nil, nil
        if before then n = 1 end
        t.last[char], t.lastKnown[char] = n ~= 0, known
    end
    t.count, t.known = t.count + 1, t.known + (known and 1 or 0)
    if n ~= 0 then t.earned = t.earned + 1 end
end

-- A copy to read, where a match whose end isn't in the view, such as one played past midnight, counts too.
local function settled(t)
    local c = copyTally(t)
    for char, earned in pairs(t.carried) do
        c.count, c.known, c.earned = c.count + 1, c.known + (t.carriedKnown[char] and 1 or 0), c.earned + (earned and 1 or 0)
    end
    c.carried, c.carriedKnown = {}, {}
    return c
end

local function isLive(v, e) return v.live ~= nil and e.session == v.live[1].record end

-- The entries of the session being played that are in the view, of one kind.
local function liveOf(v, kind)
    local list = {}
    for _, e in ipairs(v.live or {}) do
        if e.kind == kind and v.byRecord[e.record] then list[#list + 1] = e end
    end
    return list
end

local function listOf(v, kind) return kind == "run" and v.runs or v.sessions end

-- Something worked out once for a view.
local function kept(v, key, make)
    local value = v.cache[key]
    if value == nil then
        value = make()
        v.cache[key] = value
    end
    return value
end

-- The tally of all sessions, or runs, of a view.
function S.Tally(v, kind, stat, faction)
    local closed = kept(v, "tally|" .. kind .. "|" .. stat .. "|" .. tostring(stat == "rep" and faction), function()
        local t, list = newTally(), listOf(v, kind)
        for i = #list, 1, -1 do
            if not isLive(v, list[i]) then take(t, list[i], stat, faction) end
        end
        return t
    end)
    local live = liveOf(v, kind)
    if #live == 0 then return settled(closed) end
    local t = copyTally(closed)
    for _, e in ipairs(live) do take(t, e, stat, faction) end
    return settled(t)
end

---------------------------------------------------------------------------
-- Measuring
---------------------------------------------------------------------------
-- How much of a stat the subject earned:
--   n: the amount; known: whether it was recorded at all; rate: per hour of active time, nil under a minute
--   count, of: how many of its sessions or runs earned it (of those with a bar, for a range)
--   rated: how many of a range make up the rate; mean: per one that earned it; time: the active time behind the rate; archived: how much of n is in the archive
function S.Measure(sub, stat, faction)
    if sub.kind ~= "range" then
        local n = amountOf(sub.stats, stat, faction)
        local time = Stats.Active(sub.record)
        return { n = n or 0, known = n ~= nil, rate = n and Stats.PerHour(n, time), count = (n or 0) ~= 0 and 1 or 0, of = 1,
            mean = n, time = time, archived = 0 }
    end
    local t, total = S.Tally(sub.view, sub.unit, stat, faction), sub.total
    local n = amountOf(total.stats, stat, faction, total)
    local known = n ~= nil or total.sessions == 0 -- there are none that could have recorded it
    for _, path in ipairs(PATHS[stat] or {}) do
        if total.sessions > 0 and T.Known(total, path) == 0 then known = false end
    end
    n = n or 0
    -- Only a session that has just begun recorded it, and looted nothing yet: that says nothing about the others.
    if n == 0 and t.known < t.count and (stat == "farm" or stat == "auction") then known = false end
    return { n = n, known = known, rate = t.rated > 0 and Stats.PerHour(t.sum, t.time) or nil, count = t.earned, of = t.count, rated = t.rated,
        mean = t.earned > 0 and t.all / t.earned or nil, time = t.time, archived = n - t.all }
end

-- The number to show for a measure: per hour (nil when there is no rate) or in total.
function S.Value(m, q)
    if q.perHour then return m.rate end
    return m.n
end

-- The faction the reputation numbers are about. On the reputation tab the chosen one stays as long as the range
-- offers it (`offered`, from HistoryFilter.Factions); on another tab the subject has to have earned it.
function S.Faction(sub, q, offered)
    local chosen, top = q.faction, Stats.TopRep(sub.stats)
    if q.tab ~= "rep" then
        local f = chosen and sub.stats.rep[chosen]
        return f and f.net ~= 0 and chosen or top and top.id or nil
    end
    local has = {}
    for _, f in ipairs(offered) do has[f.id] = true end
    if has[chosen or 0] then return chosen end
    return top and has[top.id] and top.id or offered[1] and offered[1].id or nil
end

local function factionName(sub, faction)
    local f = faction and sub.stats.rep[faction]
    if f then return f.name end
    for _, x in ipairs(sub.view and F.Factions(sub.view) or {}) do if x.id == faction then return x.name end end
    return nil
end

-- What the subject has none of: "Frostwolf Clan reputation", "honor".
local function noneOf(sub, q)
    local name = q.tab == "rep" and factionName(sub, q.faction)
    return name and name .. " reputation" or D.TEXT[Stat(q)].none
end

-- "that earned it", or "with a farm value above 0", after a number of records.
local function thatHave(stat) return D.TEXT[stat].have and "with " .. D.TEXT[stat].have .. " above 0" or "that earned it" end

-- What the gold tab can measure in a view, for bars of `scope`: gold earned and farm value, and farm value at auction prices
-- when something in it recorded that and the setting shows it.
function S.GoldMeasures(v, scope)
    local list = { "gold", "farm" }
    if not ns.db.settings.showAuctionValue then return list end
    local kind = scope == "runs" and "run" or "session"
    local known = kept(v, "auction|" .. kind, function()
        for _, e in ipairs(listOf(v, kind)) do if e.record.stats.auctionValue then return true end end
        -- The archive too, when the totals are of the same kind as the bars.
        return v.unit == kind and T.Known(F.Totals(v), "auctionValue") > 0
    end)
    for _, e in ipairs(liveOf(v, kind)) do known = known or e.record.stats.auctionValue ~= nil end
    if known then list[3] = "auction" end
    return list
end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------
-- What a tab says about the subject: its number, a second text, and the lines of its tooltip.
function S.TabText(sub, q, tab, faction)
    local stat = tab == "gold" and q.gold or tab
    local m = S.Measure(sub, stat, faction)
    local name = tab == "rep" and m.n ~= 0 and factionName(sub, faction)
    local tip = { D.TEXT[stat].name .. (name and ": " .. name or "") }
    if not m.known then
        tip[2] = "Not recorded in " .. this(sub)
        return D.GREY .. "not recorded|r", "", tip
    end
    if m.n == 0 and m.count == 0 then
        tip[2] = "None in " .. this(sub)
        return D.GREY .. "none|r", "", tip
    end
    tip[2] = m.rate and D.Full(stat, m.rate) .. " an hour" .. (m.count < m.of and " in the " .. m.count .. " of " .. plural(m.of, sub.unit) .. " " .. thatHave(stat) or "")
        or "No rate yet"
    tip[3] = D.Full(stat, m.n) .. " in total"
    if m.archived ~= 0 then tip[#tip + 1] = D.Full(stat, m.archived) .. " of it in archived sessions, which have no rate" end
    local notable = 0
    if tab == "loot" then
        for _, item in ipairs(S.Notable(sub)) do notable = notable + item.count end
        if notable > 0 then tip[#tip + 1] = Format.Number(notable) .. " notable" end
    end
    local v = S.Value(m, q)
    if v == nil then return Format.NONE, "", tip end
    local text = (v < 0 and D.RED or ns.Theme:Code("text.value")) .. D.Short(stat, v) .. "|r"
    if q.perHour then text = text .. D.GREY .. "/hr|r" elseif tab == "loot" then text = text .. D.GREY .. (v == 1 and " item|r" or " items|r") end
    return text, notable > 0 and D.ACCENT .. Format.Number(notable) .. " notable|r" or "", tip
end

---------------------------------------------------------------------------
-- The usual
---------------------------------------------------------------------------
-- Groups the runs of a character by place. Runs of one place share a table.
local function placeOf(v, e)
    local places = kept(v, "places", function() return { byRecord = {}, byKey = {}, lists = {} } end)
    local live = isLive(v, e) -- its wing can still change
    local found = not live and places.byRecord[e.record]
    if found then return found end
    local place = D.Place(e.record)
    local key = table.concat({ e.char or "", tostring(place.kind), tostring(place.map or place.name:lower()), place.wing or "" }, "|")
    found = places.byKey[key]
    if not found then
        local list = places.lists[e.char or ""] or {}
        places.lists[e.char or ""] = list
        for _, x in ipairs(list) do if D.SamePlace(x.place, place) then found = x end end
        if not found then
            found = { place = place, text = D.PlaceLabel(place) }
            list[#list + 1] = found
        end
        places.byKey[key] = found
    end
    if not live then places.byRecord[e.record] = found end
    return found
end

local function usualOfTally(t, q)
    if q.perHour then return t.rated >= 2 and t.sum * 3600 / t.time or nil end
    return t.sessions >= 2 and t.all / t.sessions or nil
end

-- Like take, for HistoryData.Usual: every record with the stat is one, also the parts of a split match.
local function takePeer(t, e, q)
    local n = D.Amount(e.record.stats, Stat(q), q.faction)
    if not n or n == 0 then return end
    t.all, t.sessions = t.all + n, t.sessions + 1
    local active = Stats.Active(e.record)
    if Stats.PerHour(n, active) then t.sum, t.time, t.rated = t.sum + n, t.time + active, t.rated + 1 end
end

-- The usual a bar is held against: that of its character's sessions, or of the runs of its place. The same as
-- HistoryData.Usual over HistoryData.Peers, which is about one record; nil with fewer than two.
function S.UsualOf(v, e, q)
    local group = e.kind == "run" and placeOf(v, e) or nil
    local id = table.concat({ "usual", e.kind, tostring(e.char), Stat(q), tostring(q.tab == "rep" and q.faction) }, "|")
    local function new() return { all = 0, sessions = 0, sum = 0, time = 0, rated = 0 } end
    local closed = kept(v, id, function()
        local by = {}
        for _, x in ipairs(v.own[e.char]) do
            if x.kind == e.kind and not isLive(v, x) then
                local key = x.kind == "run" and placeOf(v, x) or "all"
                by[key] = by[key] or new()
                takePeer(by[key], x, q)
            end
        end
        return by
    end)
    local t = closed[group or "all"] or new()
    if v.live and v.live[1].char == e.char then
        local with
        for _, x in ipairs(v.live) do
            if x.kind == e.kind and (e.kind == "session" or placeOf(v, x) == group) then
                if not with then
                    with = {}
                    for k, n in pairs(t) do with[k] = n end
                end
                takePeer(with, x, q)
            end
        end
        t = with or t
    end
    return usualOfTally(t, q)
end

-- The view of the same characters and activity over another time: `days` as in a filter.
local function otherView(v, name, range, back)
    return kept(v, name, function()
        return F.View(nil, { all = v.all, key = v.key, filter = { range = range, back = back, kind = v.filter.kind, place = v.filter.place } })
    end)
end

-- Filters that cover more than a view that nothing fits, as { text, filter }: only those with something in them.
function S.Wider(v)
    return kept(v, "wider", function()
        local list, f = {}, v.filter
        local function add(filter)
            local other = F.View(nil, { all = v.all, key = v.key, filter = filter })
            local n = #listOf(other, other.unit)
            if n > 0 then
                local what = filter.kind and "" or f.kind and ", everything" or ""
                list[#list + 1] = { text = F.RangeText(filter) .. what .. ": " .. plural(n, other.unit), filter = filter }
            end
        end
        if f.range ~= "all" then add({ range = "all", kind = f.kind, place = f.place }) end
        if f.kind then add({ range = f.range, back = f.back }) end
        if #list == 0 and f.range ~= "all" and f.kind then add(F.New()) end
        return list
    end)
end

---------------------------------------------------------------------------
-- Left column
---------------------------------------------------------------------------
-- "20% above your usual"; green is better, red is worse, and the same is neither.
local function verdict(v, usual, what)
    if not v or not usual or usual <= 0 or v < 0 then return nil end
    local percent = round((v / usual - 1) * 100)
    if percent == 0 then return "Right at " .. what end
    if percent < 0 then return D.RED .. Format.Number(-percent) .. "% below " .. what .. "|r" end
    return D.GREEN .. Format.Number(percent) .. "% above " .. what .. "|r"
end

-- "7 days, Alterac Valley"
function S.RangeName(filter) return F.RangeText(filter) .. (filter.kind and ", " .. F.WhatText(filter) or "") end

-- ", Nov 10 to Dec 22": from the first to the last day it has anything of, archived days included.
local function datesOf(sub)
    local v = sub.view
    local days = kept(v, "dates|" .. sub.unit, function()
        local first, last
        local function add(day)
            if type(day) ~= "string" or day == T.NO_DAY then return end
            first, last = (not first or day < first) and day or first, (not last or day > last) and day or last
        end
        for _, e in ipairs(listOf(v, sub.unit)) do add(T.DayOf(e.session)) end
        for _, c in ipairs(sub.unit == "session" and v.chars or {}) do
            for day in pairs(tableOf(tableOf(c.char.archive).days)) do
                if not v.from or type(day) == "string" and day >= v.from and day <= v.to then add(day) end
            end
        end
        return { first = first, last = last }
    end)
    if not days.first then return "" end
    local function noon(day)
        local y, m, d = day:match("^(%d+)-(%d+)-(%d+)$")
        return y and time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 })
    end
    local a, b = noon(days.first), noon(days.last)
    if not a or not b then return "" end
    if days.first ~= days.last then return ", " .. D.MonthDay(a) .. " to " .. D.MonthDay(b) end
    local text = D.DayText({ record = { start = a }, session = {} })
    return ", " .. (text:gsub("^Today", "today"):gsub("^Yesterday", "yesterday"))
end

-- What a range's rate is held against: its character's usual, and the same time before it.
local function rangeLines(sub, q, m, add)
    local v, filter, unit, stat = sub.view, sub.view.filter, sub.unit, Stat(q)
    local that = D.TEXT[stat].have and " that has one" or " that earned it"
    if v.all then
        add(D.GREY .. "Your usual is kept for each character.|r")
    else
        local own = #(v.own[v.key] or {})
        if filter.range == "all" then
            if not q.perHour and m.mean then add(D.Full(stat, m.mean) .. D.GREY .. " for each " .. unit .. that .. "|r") end
            local first = listOf(v, unit)[1]
            local usual = first and S.UsualOf(v, first, q)
            local mixed = filter.kind and not filter.place
            -- The parts of a split match are bars of their own, so in total the two can differ.
            if m.count > 1 and (mixed or usual and math.abs(usual - ((q.perHour and m.rate or m.mean) or 0)) < 0.5) then
                add(D.GREY .. (filter.kind and not filter.place and "Each dash is the usual of its place." or q.scope == "runs" and not filter.kind and "This is your usual for a session."
                    or "This is your usual: the dashed line.") .. "|r")
            elseif not filter.kind and own > 0 and #v.sessions == 1 then
                add(D.GREY .. "Your usual shows after your second session.|r")
            end
        else
            local whole = S.Measure(S.Of(otherView(v, "whole", "all")), stat, q.faction)
            local name = filter.kind and " " .. (filter.place and F.WhatText(filter) or F.KindName(filter.kind) .. " run") or ""
            local mine, usual = q.perHour and m.rate or not q.perHour and m.mean, q.perHour and whole.rate or not q.perHour and whole.mean
            local text = (q.perHour and whole.rated or whole.count) > 1 and verdict(mine or nil, usual or nil, "your usual" .. name)
            if text then add((q.perHour and "" or D.Full(stat, m.mean) .. D.GREY .. " for each " .. unit .. ",|r ") .. text) end
        end
    end
    if filter.range ~= "all" then
        local earlier = S.Of(otherView(v, "before", filter.range, (filter.back or 0) + 1))
        local before = S.Measure(earlier, stat, q.faction)
        local when = F.BeforeText(filter)
        local was = S.Value(before, q)
        if filter.kind and earlier.total.archived > 0 and earlier.total.archivedRuns > 0 then
            add(D.GREY .. "Archived runs have no dates to compare with.|r")
        elseif not q.perHour and filter.range == "today" and (filter.back or 0) == 0 and before.n ~= 0 then
            add(D.Full(stat, before.n) .. " " .. D.GREY .. when .. "|r") -- today isn't over: no percentage
        elseif not before.known and earlier.total.sessions > 0 then
            add(D.GREY .. "Not recorded in " .. when .. "|r")
        elseif before.n == 0 then
            add(D.GREY .. (q.tab == "rep" and "None of this" or "No " .. D.TEXT[stat].earned) .. " in " .. when .. "|r")
        else
            local text = verdict(S.Value(m, q), was, when)
            if text then add(text) end
        end
    end
end

-- The best session or run of a range: the highest bar, short ones left out. nil with fewer than two bars.
function S.Best(v, kind, q)
    if #listOf(v, kind) < 2 then return nil end
    local function better(best, e)
        local n = D.Value(e, q)
        if n and n > 0 and not D.IsShort(e, q) and (not best or n > D.Value(best, q)) then return e end
        return best
    end
    local best = kept(v, table.concat({ "best", kind, Stat(q), tostring(q.tab == "rep" and q.faction), tostring(q.perHour) }, "|"), function()
        local top
        for _, e in ipairs(listOf(v, kind)) do
            if not isLive(v, e) then top = better(top, e) end
        end
        return top or false
    end) or nil
    for _, e in ipairs(liveOf(v, kind)) do best = better(best, e) end
    return best
end

-- What the numbers of a range leave out, in sentences.
function S.Notes(sub)
    local notes = {}
    for i, text in ipairs(F.Notes(sub.view, sub.total)) do notes[i] = text end
    local known = T.Known(sub.total, "away")
    if sub.away >= 60 and known < sub.total.sessions then
        notes[#notes + 1] = "AFK time: recorded in " .. Format.Number(known) .. " of " .. plural(sub.total.sessions, sub.unit) .. "."
    end
    return notes
end

-- The texts of the left column: title, first and second line; without the stat `none`, else value (for
-- `number`), unit, amount, net, `lines` to put under them, and for a range `best`, { entry, text }.
-- `owned(name)` is the first line with its owner's name shortened. `peers` are from HistoryData.Peers.
function S.Record(sub, q, peers)
    local tab, stat, e = q.tab, Stat(q), sub.entry
    local m, farm = S.Measure(sub, stat, q.faction), D.TEXT[stat].have ~= nil
    local earned = farm and Stats.Earned(sub.stats) or 0
    local out = { lines = {} }
    if sub.kind == "range" then
        out.title = S.RangeName(sub.view.filter)
        out.first = plural(sub.count, sub.unit) .. datesOf(sub)
        out.second = "Played " .. Format.Played(sub)
    else
        local r = sub.record
        out.title = D.Title(e)
        local rest
        if e.kind == "run" then
            rest = (e.who and "" or D.KindName(r) .. ", ") .. D.WhenInside(e)
        else
            rest = (e.current and D.ACCENT .. "Playing now|r, since " .. date("%H:%M", D.Start(e)) or e.who and D.WhenInside(e) or D.When(e)) .. (e.who and "" or D.Levels(r))
        end
        out.first = (e.who and e.who .. ", " or "") .. rest
        if e.who then out.owned = function(name) return D.Who(e, name) .. ", " .. rest end end
        out.second = "Played " .. Format.Played(r)
    end
    local deaths = Format.Deaths(sub.stats.deaths)
    if deaths then out.second = out.second .. ", " .. deaths end

    if not m.known then
        out.none = D.TEXT[stat].name .. ": not recorded in " .. this(sub) .. "."
            .. (earned ~= 0 and " Pick " .. D.TEXT.gold.name .. " to see what " .. (sub.count == 1 and "it" or "they") .. " made." or "")
        return out
    elseif m.n == 0 and m.count == 0 then
        out.none = "No " .. noneOf(sub, q) .. " in " .. this(sub) .. "."
        return out
    end
    out.value = S.Value(m, q)
    out.number = D.Full(stat, out.value)
    out.unit = q.perHour and D.TEXT[stat].unit .. " / hr" or D.TEXT[stat].whole or D.TEXT[stat].unit
    local what = tab == "rep" and factionName(sub, q.faction) or stat == "gold" and (q.perHour and "earned" or "") or q.perHour and "in total" or ""
    out.amount = (q.perHour and (farm and D.Full(stat, m.n) or D.Signed(tab, m.n)) or m.rate and D.Full(stat, m.rate) .. "/hr" or "No rate yet") .. (what ~= "" and " " .. D.GREY .. what .. "|r" or "")
        .. (m.count < m.of and D.GREY .. " in " .. Format.Number(m.count) .. " of " .. Format.Number(m.of) .. "|r" or "")
    local net = Stats.NetGold(sub.stats)
    if farm then
        if earned ~= 0 then out.net = D.Full("gold", earned) .. D.GREY .. " gold earned|r" end -- beside it, never part of it
    elseif tab == "gold" and net ~= m.n then out.net = D.Signed("gold", net) .. D.GREY .. " net, with mail and spending|r"
    end
    local function add(text) if text then out.lines[#out.lines + 1] = text end end
    if e then
        local all = e.kind == "session" and sub.view and sub.view.own[e.char]
        local alone = all and not D.IsShort(e, q)
        for _, x in ipairs(alone and all or {}) do alone = alone and (x.kind ~= "session" or x.record == e.record) end
        add(alone and D.GREY .. "Your usual shows after your second session.|r" or D.Compare(e, q, peers or {}))
        local rank = D.Rank(e, q, peers or {})
        add(rank and D.GREY .. rank .. "|r")
    else
        rangeLines(sub, q, m, add)
        local best = S.Best(sub.view, sub.unit, q)
        if best then
            out.best = { entry = best, text = D.GREY .. "Best:|r " .. D.When(best) .. ", " .. D.Short(stat, D.Value(best, q)) .. (q.perHour and "/hr" or "") }
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Middle column: where it came from
---------------------------------------------------------------------------
-- The counters behind a range's rate, as a total of Totals.lua: those of the sessions or runs that earned the stat.
local function earners(sub, stat, faction)
    if sub.kind ~= "range" then return sub end
    local v = sub.view
    local function sumOf(list)
        local rated = {}
        for _, e in ipairs(list) do
            local n = amountOf(e.record.stats, stat, faction) or 0
            if n ~= 0 and Stats.PerHour(n, Stats.Active(e.record)) then rated[#rated + 1] = e.record end
        end
        return T.ForCharacter({ sessions = rated })
    end
    local closed = kept(v, "earners|" .. stat .. "|" .. tostring(stat == "rep" and faction), function()
        local list = {}
        for _, e in ipairs(listOf(v, sub.unit)) do if not isLive(v, e) then list[#list + 1] = e end end
        return sumOf(list)
    end)
    local live = liveOf(v, sub.unit)
    if #live == 0 then return closed end
    local rated = sumOf(live)
    return rated.sessions == 0 and closed or T.Combine({ closed, rated })
end

local NUMERIC = { "win", "loss", "draw", "left", "unknown", "old", "winRuns", "winHonor", "lossRuns", "lossHonor", "played" }

-- Stats.Matches of the subject's runs.
local function matchesOf(sub)
    if sub.kind == "run" then return Stats.Matches({ sub.record }) end
    if sub.kind == "session" then return Stats.Matches(sub.record.runs) end
    local v = sub.view
    local function count(list)
        local records = {}
        for i, e in ipairs(list) do records[i] = e.record end
        return Stats.Matches(records)
    end
    local closed = kept(v, "matches", function()
        local list = {}
        for _, e in ipairs(v.runs) do if not isLive(v, e) then list[#list + 1] = e end end
        local m = count(list)
        -- As in winRatesOf. The archive has no honor by match.
        for _, p in ipairs(v.from and {} or F.ArchivedPlaces(v)[1].places) do
            if p.kind == "battleground" then
                local win, loss, draw = tonumber(p.wins) or 0, tonumber(p.losses) or 0, tonumber(p.draws) or 0
                m.win, m.loss, m.draw, m.played = m.win + win, m.loss + loss, m.draw + draw, m.played + win + loss + draw
            end
        end
        return m
    end)
    local live = liveOf(v, "run")
    if #live == 0 then return closed end
    local m = count(live)
    for _, k in ipairs(NUMERIC) do m[k] = m[k] + closed[k] end
    return m
end

-- Won of played for each battleground (HistoryData.WinRates). The archive's matches have no dates.
local function winRatesOf(sub)
    if sub.kind == "session" then
        local list = {}
        for i, r in ipairs(tableOf(sub.record.runs)) do if type(r) == "table" then list[#list + 1] = { kind = "run", record = r, i = i } end end
        return D.WinRates(list)
    end
    local v, key = sub.view, {}
    for i, e in ipairs(liveOf(v, "run")) do key[i] = tostring(e.record.result) end
    key = table.concat(key, "|")
    local c = v.cache.winRates
    if not c or c.key ~= key then
        local list = {}
        for i, e in ipairs(v.runs) do list[i] = e end
        if not v.from then list.archives = F.ArchivedPlaces(v) end
        c = { key = key, list = D.WinRates(list) }
        v.cache.winRates = c
    end
    return c.list
end

-- The notable items, { link, count }, most often looted first and then newest first. The archive doesn't keep them.
function S.Notable(sub)
    local list, byLink = {}, {}
    local function add(items, n)
        for _, item in ipairs(items) do
            local link = n and item.link or item
            local x = byLink[link]
            if not x then
                x = { link = link, count = 0 }
                byLink[link], list[#list + 1] = x, x
            end
            x.count = x.count + (n and item.count or 1)
        end
    end
    if sub.kind ~= "range" then
        add(tableOf(sub.stats.loot).notable or {})
        return list
    end
    local v = sub.view
    for _, e in ipairs(liveOf(v, sub.unit)) do add(tableOf(e.record.stats.loot).notable or {}) end
    add(kept(v, "notable", function()
        local inner, by = {}, {}
        for _, e in ipairs(listOf(v, sub.unit)) do
            if not isLive(v, e) then
                for _, link in ipairs(tableOf(e.record.stats.loot).notable or {}) do
                    if not by[link] then
                        by[link] = { link = link, count = 0 }
                        inner[#inner + 1] = by[link]
                    end
                    by[link].count = by[link].count + 1
                end
            end
        end
        return inner
    end), true)
    local at = {}
    for i, x in ipairs(list) do at[x] = i end
    table.sort(list, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return at[a] < at[b]
    end)
    return list
end

local MAIL = "Mail can include gold sent between your own characters."

-- Rows of the middle column: { head = true, text, value } for a heading, { note = true, text } (`tall`: two
-- lines), or a line with text, color, share, value, rate, and `faction` or `link` when it can be clicked.
-- `lifetime` is the character's lifetime jumps record, for the range of all time (see Jumps.lua).
function S.Breakdown(sub, q, maxLevel, lifetime)
    local tab, stat, st, range = q.tab, Stat(q), sub.stats, sub.kind == "range"
    local rows = {}
    local m = S.Measure(sub, stat, q.faction)
    local function head(text, value) rows[#rows + 1] = { head = true, text = text, value = value } end
    local function note(text) rows[#rows + 1] = { note = true, tall = #text > 48, text = text } end
    local function line(text, value, rate) rows[#rows + 1] = { text = text, value = value, rate = rate } end
    local function hourly(n, time, fmt)
        local rate = Stats.PerHour(n, time)
        return rate and fmt(round(rate)) .. "/hr" or Format.NONE
    end
    local function full(v) return D.Full(tab, v) end
    -- For a figure that wasn't recorded in all of them.
    local function partly(total, path)
        local sessions = range and T.Known(total, path) or 1
        if range and sessions > 0 and sessions < total.sessions then
            note(sub.unit == "run" and "Not recorded in all of these runs." or "Recorded in " .. Format.Number(sessions) .. " of " .. plural(total.sessions, "session") .. ".")
        end
    end
    -- What the rates of a range leave out.
    local function over(own, about)
        if range and own.count > 0 and own.count < own.of then
            note("Rates are over the " .. Format.Number(own.count) .. " of " .. plural(own.of, sub.unit) .. " " .. D.ThatEarned(about) .. ".")
        end
    end
    local function basis()
        if not range then return end
        if tab ~= "gold" then over(m, q) end -- the gold tab has more than one measure: a note for each
        for _, text in ipairs(F.Notes(sub.view, sub.total)) do note(text) end
    end
    local function nothing(extra)
        note("No " .. D.TEXT[stat].none .. " in " .. this(sub) .. "." .. (extra or ""))
    end
    if not m.known and tab ~= "gold" then
        head(D.TEXT[tab].name)
        note("Not recorded in " .. this(sub) .. ".")
        return rows
    end

    -- The records behind the rates of a measure, and their active time. The amounts are of all of them.
    local function basisOf(own, name)
        return tab ~= "rep" and (own.n ~= 0 or own.count > 0) and earners(sub, name) or sub, range and own.time or Stats.Active(sub.record or {})
    end
    local rated, time = basisOf(m, stat)
    local function count(text, path)
        local n = st[path] or 0
        local hours = time
        if range and time > 0 and rated.counts then hours = math.min(time, select(2, T.Known(rated, path))) end -- where it was recorded
        line(text, Format.Number(n), hourly(rated.stats[path] or 0, hours, Format.Number))
    end
    local function sources(total, fmt, from, active)
        local own = D.Parts((from or rated).stats, tab)
        for i, part in ipairs(D.Parts(st, tab)) do
            if part.amount ~= 0 then
                rows[#rows + 1] = { text = part.text, color = part.color, share = round(part.amount / total * 100) .. "%",
                    value = full(part.amount), rate = hourly(own[i].amount, active or time, fmt) }
            end
        end
    end

    if tab == "xp" then
        if m.n == 0 then
            local level = sub.entry and tonumber(sub.entry.session.startLevel)
            nothing(level and maxLevel and level >= maxLevel and " You were already level " .. level .. "." or nil)
            return rows
        end
        head("Where it came from", Format.Number(m.n))
        sources(m.n, Format.Short)
        head("Also")
        count("Mobs killed", "kills")
        basis()
    elseif tab == "honor" then
        local matches = matchesOf(sub)
        local fought = matches.played + matches.left + matches.unknown > 0
        if not fought and not Stats.HasHonor(st) and st.rankPoints <= 0 then nothing() return rows end
        if range and m.n == 0 then time = 0 end
        head("Player kills")
        count("Honorable kills", "honorKills")
        if st.killingBlows > 0 then count("Killing blows", "killingBlows") end
        if not st.deaths then
            line("Deaths", D.GREY .. "not recorded|r")
        elseif st.deaths > 0 then
            count("Deaths", "deaths")
            if range then partly(sub.total, "deaths") end
        end
        if st.rankPoints > 0 then count("Rank Points", "rankPoints") end
        if fought and sub.kind == "run" then
            head("Battleground", Format.Result(sub.record, D.GREY))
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
        local rates = sub.kind ~= "run" and fought and winRatesOf(sub) or {}
        if #rates > 0 then head("Matches with a result", "won") end
        for _, x in ipairs(rates) do line(x.name, x.win .. " of " .. x.total, round(x.win / x.total * 100) .. "%") end
        basis()
    elseif tab == "gold" then
        local g = st.gold
        -- The farm value that was picked, with its parts. Never added to what follows.
        local function picked(part, path, tip)
            if m.known and m.n == 0 then return nothing() end
            head(D.TEXT[stat].name, m.known and full(m.n) or nil)
            rows[#rows].tip = tip
            if not m.known then return note("Not recorded in " .. this(sub) .. ".") end
            local names = D.Parts(nil, stat)
            local own = D.Parts(rated.stats, stat)
            local function item(text, color, amount, hour)
                if amount ~= 0 then rows[#rows + 1] = { text = text, color = color, value = full(amount), rate = hourly(hour, time, function(v) return D.Short(stat, v) end), tip = tip } end
            end
            local items = st[path] or 0
            item(part, names[1].color, items, own[1].amount)
            local whole = not range or T.Known(sub.total, path) == sub.total.sessions
            if whole then
                item(names[2].text, names[2].color, g.quest, own[2].amount)
                item(names[3].text, names[3].color, g.loot, own[3].amount)
            else -- the coin of the others isn't in it, and how much of it was from quests isn't known
                item(g.quest == 0 and names[3].text or "Coin and quests", names[3].color, m.n - items, own[2].amount + own[3].amount)
            end
            if range then partly(sub.total, path) end
            over(m, q)
        end
        if stat == "farm" then picked("Items (vendor)", "lootValue", D.FARM_TIP) end
        if stat == "auction" then picked("Items (auction)", "auctionValue", D.AUCTION_TIP) end

        local earned = stat == "gold" and m or S.Measure(sub, "gold")
        if earned.n ~= 0 then
            head(stat == "gold" and "Earned" or D.TEXT.gold.name, full(earned.n))
            if stat == "gold" then sources(earned.n, full) else sources(earned.n, full, basisOf(earned, "gold")) end
        elseif stat == "gold" then
            nothing()
        end
        local extra = g.mail ~= 0 or g.other ~= 0 or g.spent ~= 0
        if extra then
            head("Not counted as earned")
            if g.mail ~= 0 then line("Mail", full(g.mail)) end
            if g.mail ~= 0 and range and sub.view.all then note(MAIL) end
            if g.other ~= 0 then line("Other", full(g.other)) end
            local repairs = g.repairs or 0
            if repairs > 0 then line("Repairs", full(-repairs)) end
            if g.spent ~= repairs then
                line(repairs > 0 and "Other spending" or "Spent", full(repairs - g.spent))
                if range and T.Known(sub.total, "gold.repairs") < sub.total.sessions then note("Can include repairs from older " .. sub.unit .. "s.") end
            end
        end
        if extra or earned.n ~= 0 then
            line("Net", D.Signed(tab, Stats.NetGold(st)))
            rows[#rows].total = true
        end
        if earned.n ~= 0 then over(earned, { tab = "gold" }) end
        local function farm(name, part, whole, path, tip)
            if whole == stat then return end -- it is on top
            local items = S.Measure(sub, path)
            if not items.known then
                if earned.n ~= 0 then
                    head(name)
                    note("Not recorded " .. (range and "in " or "for ") .. this(sub) .. ".")
                end
            elseif items.n > 0 then
                head(name, full(S.Measure(sub, whole).n))
                rows[#rows].tip = tip
                line(part, full(items.n), items.rate and full(items.rate) .. "/hr" or Format.NONE)
                rows[#rows].tip = tip
                if range then partly(sub.total, path) end
            end
        end
        farm("Farm value", "Items (vendor)", "farm", "lootValue", D.FARM_TIP)
        -- An unknown value is only worth a mention while Auctionator is there to record it.
        if ns.db.settings.showAuctionValue and (st.auctionValue or ns.Auction.Available()) then
            farm("Farm value (auction)", "Items (auction)", "auction", "auctionValue", D.AUCTION_TIP)
        end
        basis()
    elseif tab == "rep" then
        local list = Stats.RepList(st)
        if #list == 0 then nothing() return rows end
        head("Factions")
        for _, f in ipairs(list) do
            local own = S.Measure(sub, "rep", f.id)
            line(f.name, D.Signed(tab, f.net), own.rate and Format.Number(own.rate) .. "/hr" or Format.NONE)
            rows[#rows].faction, rows[#rows].on = f.id, f.id == q.faction
        end
        basis()
    elseif tab == "jumps" then
        if m.n == 0 then
            nothing()
        else
            head(range and "Jumps" or sub.kind == "run" and "This run" or "This session")
            count("Jumps", "jumps")
            line("Best streak", Format.Number(st.jumpStreak))
        end
        if lifetime then
            head("Lifetime")
            line("Jumps", Format.Number(lifetime.jumps))
            line("Best streak", Format.Number(lifetime.bestStreak))
        end
        basis()
    else
        local items, n = S.Notable(sub), 0
        if m.n == 0 and #items == 0 then nothing() return rows end
        for _, item in ipairs(items) do n = n + item.count end
        head("Notable items", n > 0 and Format.Number(n) or nil)
        for _, item in ipairs(items) do
            rows[#rows + 1] = { text = tostring(item.link), link = item.link, share = item.count > 1 and "x" .. item.count or nil }
        end
        if n == 0 then note("Nothing green or better.") end
        if range and sub.unit == "session" and sub.total.archived > 0 then note("Items of archived sessions aren't kept.") end
        basis()
    end
    return rows
end

---------------------------------------------------------------------------
-- Right column
---------------------------------------------------------------------------
-- The places of a view's runs, best first by the open stat: { place, text, kind, runs, played, m (as S.Measure) }.
function S.Places(v, q)
    local stat = Stat(q)
    local closed = kept(v, "ranked|" .. stat .. "|" .. tostring(q.tab == "rep" and q.faction), function() return { by = {} } end)
    local function add(by, e)
        local place = D.Place(e.record)
        local key
        for k, x in pairs(by) do
            if D.SamePlace(x.place, place) then key = k; break end
        end
        key = key or #by + 1
        local x = by[key]
        if not x then
            x = { place = place, text = D.PlaceLabel(place), kind = D.KindOf(place), played = 0, tally = newTally() }
            by[key] = x
        end
        x.played = x.played + (tonumber(e.record.played) or 0)
        take(x.tally, e, stat, q.faction)
    end
    if not closed.done then
        for i = #v.runs, 1, -1 do
            if not isLive(v, v.runs[i]) then add(closed.by, v.runs[i]) end
        end
        closed.done = true
    end
    local by, live = closed.by, liveOf(v, "run")
    if #live > 0 then
        by = {}
        for i, x in ipairs(closed.by) do
            by[i] = { place = x.place, text = x.text, kind = x.kind, played = x.played, tally = copyTally(x.tally) }
        end
        for _, e in ipairs(live) do add(by, e) end
    end
    local list = {}
    for i, x in ipairs(by) do
        local t = settled(x.tally)
        list[i] = { place = x.place, text = x.text, kind = x.kind, runs = t.count, played = x.played,
            m = { n = t.all, known = t.known > 0, rate = t.rated > 0 and Stats.PerHour(t.sum, t.time) or nil, count = t.earned, of = t.count } }
    end
    table.sort(list, function(a, b)
        if a.m.known ~= b.m.known then return a.m.known end
        local x, y = S.Value(a.m, q) or 0, S.Value(b.m, q) or 0
        if x ~= y then return x > y end
        if a.runs ~= b.runs then return a.runs > b.runs end
        return a.text < b.text
    end)
    return list
end

-- What a session holds beside its runs, such as questing, travel and town: { n, played }. nil without any.
-- `n` is nil when the session or one of its runs didn't record the stat.
function S.Outside(e, q)
    local n, played = D.Amount(e.record.stats, Stat(q), q.faction), tonumber(e.record.played) or 0
    for _, r in ipairs(tableOf(e.record.runs)) do
        if type(r) == "table" and type(r.stats) == "table" then
            local own = D.Amount(r.stats, Stat(q), q.faction)
            n, played = n and own and n - own or nil, played - (tonumber(r.played) or 0)
        end
    end
    if played < 60 and (n or 0) == 0 then return nil end
    return { n = n, played = math.max(0, played) }
end

---------------------------------------------------------------------------
-- The chart
---------------------------------------------------------------------------
-- "30 sessions", "7 of 30 sessions earned honor": what the bars are. `sub` is what the window shows.
-- The second value is their tally, and the third "7 of 30 sessions", for when there is little room.
function S.ChartLabel(sub, q)
    local v, kind = sub.view, q.scope == "runs" and "run" or "session"
    local t = S.Tally(v, kind, Stat(q), q.faction)
    local have = D.TEXT[Stat(q)].have and t.known or t.earned -- a farm value of 0 is one too
    if have < t.count then
        local text = Format.Number(have) .. " of " .. plural(t.count, kind)
        return text .. " " .. D.GREY .. D.EarnedText(q, have) .. "|r", t, text
    end
    return plural(t.count, kind) .. (kind == "run" and not v.filter.kind and sub.kind == "range" and " " .. D.GREY .. "in these sessions|r" or ""), t, plural(t.count, kind)
end

-- The tooltip of a bar: the record, its usual, and how it compares with the open one when they can be compared.
function S.BarLines(sub, e, q)
    local lines, open = D.BarLines(e, q), sub.entry
    local usual = S.UsualOf(sub.view, e, q)
    if usual then
        lines[#lines + 1] = "Usual" .. (e.kind == "run" and " " .. D.PlaceName(e) or "") .. ": " .. D.Full(Stat(q), usual) .. (q.perHour and "/hr" or "")
    end
    if not open or open.record == e.record or open.kind ~= e.kind then return lines end
    if e.kind == "run" and not D.SamePlace(D.Place(e.record), D.Place(open.record)) then return lines end
    local v, other = D.Value(e, q), D.Value(open, q)
    if v and other and v >= 0 and other > 0 and not D.IsShort(e, q) and not D.IsShort(open, q) then
        local percent = round((v / other - 1) * 100)
        lines[#lines + 1] = percent == 0 and "Same as the open " .. e.kind
            or Format.Number(math.abs(percent)) .. "% " .. (percent > 0 and "above" or "below") .. " the open " .. e.kind
    end
    return lines
end

---------------------------------------------------------------------------
-- Moving
---------------------------------------------------------------------------
-- The session or run next to `e` in its list: 1 for older, -1 for newer; nil at the end.
function S.Next(v, e, way)
    local list = listOf(v, e.kind)
    for i, x in ipairs(list) do
        if x.record == e.record then return list[i + way] end
    end
end
