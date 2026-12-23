-- Taco Sesh Tracker: what the history window covers: one character or all of them, a range of days,
-- a type of run or one place. It picks the records and works out the totals; pure functions, and
-- nothing here changes a saved record.
--
-- A filter is { range = "all", "today", "week" or "month", kind = nil or a run's kind, place = nil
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

-- The first and last day of a range, as in Totals.Day; nothing for all time. Counted from around
-- noon, so a clock change can't skip a day.
function F.Days(range)
    local days = tableOf(find(F.RANGES, range)).days
    if not days then return nil, nil end
    local now = time()
    local noon = now + (12 - tonumber(date("%H", now))) * 3600
    return T.Day(noon - (days - 1) * 86400), T.Day(now)
end

function F.RangeText(filter) return find(F.RANGES, filter.range).text end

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
    local from, to = F.Days(filter.range)
    local sig = { spec.all or false, spec.key or false, filter.range, filter.kind or false, filter.place or false, from or false, to or false,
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
    local v = { signature = sig, all = spec.all, filter = filter, chars = {}, own = {}, blocks = {}, entries = {}, sessions = {},
        byRecord = {}, position = {}, cache = {} }
    v.from, v.to = F.Days(filter.range)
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
    end
    return v
end

-- The records the window covers:
--   entries: as from HistoryData.Entries, only what fits the filter; sessions: the sessions among them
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
    if not c or c.key ~= key or c.session ~= q.session then
        c = { key = key, session = q.session }
        c.bars, c.total, c.earned = D.Pool(q.session and v.blocks[q.session] or v.entries, q)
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

-- The factions of a view, and with `totals` also those only the archive knows. With a type or a
-- place, those of its runs: the rest of their sessions isn't in the totals.
function F.Factions(v, totals)
    local parts = {}
    for _, e in ipairs(v.live or {}) do
        for id, f in pairs(e.record.stats.rep) do parts[#parts + 1] = f.net ~= 0 and id or 0 end
    end
    local key = table.concat(parts, "|") .. (totals and "+" or "")
    local c = v.cache.factions
    if not c or c.key ~= key then
        local entries = totals and { { record = { stats = totals.stats } } } or {}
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

local function closedTotals(v)
    local c = { parts = {}, archived = 0, archivedRuns = 0, runs = 0, bySession = 0 }
    for _, x in ipairs(v.chars) do
        c.archived = c.archived + T.ForCharacter({ archive = x.char.archive }, v.from, v.to).sessions
    end
    if v.filter.kind then
        local records = {}
        for _, e in ipairs(v.entries) do
            if e.kind == "session" then
                c.bySession = c.bySession + 1
            else
                if e.record.result ~= "split" then c.runs = c.runs + 1 end -- it counts for the run it ended in
                if not (v.live and e.session == v.live[1].record) then records[#records + 1] = e.record end
            end
        end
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

-- Where a stat's amount is in a counter set, for Totals.Known.
local PATHS = {
    xp = { "xp.kill", "xp.quest", "xp.other" }, gold = { "gold.loot", "gold.vendor", "gold.quest" },
    honor = { "honor" }, loot = { "loot.count" }, jumps = { "jumps" },
}

-- In how many sessions or runs all of `paths` were recorded, and their active time.
local function known(total, paths)
    local n, active = total.sessions, total.active
    for _, path in ipairs(paths or {}) do
        local sessions, seconds = T.Known(total, path)
        if sessions < n then n, active = sessions, seconds end
    end
    return n, active
end

local function unitOf(total) return total.runs and "run" or "session" end

local function countText(total)
    return plural(total.runs or total.sessions, unitOf(total))
end

-- The rate the strip shows, worked out like "your usual" (HistoryData.Usual): over the active time
-- of only the sessions, or with a type or place the runs, that earned the stat. Returns their number,
-- amount and active time; nil when an archived day holds the stat for several sessions, which doesn't
-- tell which of them earned it.
local function earners(v, q)
    local count, sum, active = 0, 0, 0
    local function take(amount, seconds)
        if amount == 0 or not Stats.PerHour(amount, seconds) then return false end
        sum, active = sum + amount, active + seconds
        return true
    end
    local kind = v.filter.kind and "run" or "session"
    local list = {}
    for _, e in ipairs(v.entries) do
        if e.kind == kind then list[#list + 1] = e end
    end
    -- Oldest first: a match split over two runs counts once, for the run it ended in, when either earned it.
    if v.filter.kind then table.sort(list, function(x, y) return D.Start(x) < D.Start(y) end) end
    local carried = {} -- by character: an earlier part of the match earned it
    for _, e in ipairs(list) do
        local earned = take(D.Amount(e.record.stats, q.tab, q.faction), Stats.Active(e.record))
        local match = e.kind == "run" and e.record.kind == "battleground"
        if match and e.record.result == "split" then
            carried[e.char] = carried[e.char] or earned
        else
            if earned or match and e.record.partial and carried[e.char] then count = count + 1 end
            if match then carried[e.char] = false end
        end
    end
    if v.filter.kind then return count, sum, active end -- the archive's runs have no amounts
    for _, x in ipairs(v.chars) do
        for day, total in pairs(tableOf(tableOf(x.char.archive).days)) do
            if type(total) == "table" and (not v.from or day ~= T.NO_DAY and day >= v.from and day <= v.to) then
                -- Read as saved (Totals.lua repairs it at login): the strip is redrawn every second.
                local faction = q.tab == "rep" and tableOf(total.rep)[q.faction]
                local amount = faction and faction.net or 0
                for _, path in ipairs(PATHS[q.tab] or {}) do amount = amount + (tableOf(total.counts)[path] or 0) end
                -- A faction that nets to nothing over a day can still have been earned in one of its sessions.
                if total.sessions == 1 then
                    if take(amount, total.active) then count = count + 1 end
                elseif amount ~= 0 or faction then
                    return nil
                end
            end
        end
    end
    return count, sum, active
end

-- The parts of the line, and the all-play rate when the line shows the other one.
local function lineParts(v, total, q)
    local grey = D.GREY
    local n = D.Amount(total.stats, q.tab, q.faction)
    local sessions, active = known(total, PATHS[q.tab])
    local parts = { played = Format.Duration(total.played) .. grey .. " played|r", count = countText(total) }
    if total.sessions > 0 and sessions == 0 then
        parts.amount = grey .. D.TEXT[q.tab].name .. " not recorded|r"
    elseif n == 0 then
        parts.amount = grey .. "No " .. D.TEXT[q.tab].none .. "|r"
    else
        local faction = q.tab == "rep" and total.stats.rep[q.faction]
        local amount = D.Full(q.tab, n) .. " " .. grey
        parts.amount = amount .. (faction and faction.name or D.TEXT[q.tab].unit) .. "|r"
        if faction then parts.short = amount .. "rep|r" end
        local all = Stats.PerHour(n, active)
        local count, sum, time = earners(v, q)
        local of = total.runs or total.sessions
        if count and count > 0 and count < of then
            parts.rate = D.Full(q.tab, Stats.PerHour(sum, time)) .. grey .. "/hr in " .. Format.Number(count) .. " of " .. countText(total) .. "|r"
            parts.count, parts.other = nil, all
        elseif count and count > 0 then
            parts.rate = D.Full(q.tab, Stats.PerHour(sum, time)) .. grey .. "/hr|r"
        elseif all then
            -- Unknown who earned it, or only too little play to give a rate of their own.
            parts.rate = D.Full(q.tab, all) .. grey .. "/hr over all play|r"
            parts.unknown = not count
        end
    end
    return parts
end

local function join(parts)
    local list = {}
    for _, key in ipairs({ "amount", "rate", "played", "count" }) do list[#list + 1] = parts[key] end
    return table.concat(list, "   ")
end

-- The line of totals in the window's filter strip. With `fits(text)`, it gives up the time played,
-- then the count, then the faction's name until it fits.
function F.Line(v, total, q, fits)
    local parts = lineParts(v, total, q)
    local text = join(parts)
    for _, drop in ipairs({ "played", "count", "amount" }) do
        if not fits or fits(text) then break end
        parts[drop] = drop == "amount" and (parts.short or parts.amount) or nil
        text = join(parts)
    end
    return text
end

local MAIL = "Mail can include gold sent between your own characters."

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
        notes[1] = plural(total.archived, "archived session") .. ": in these totals, but without bars."
    end
    return notes
end

-- The tooltip of that line.
function F.LineTip(v, total, q)
    local lines = { (v.all and "All characters, " or "") .. F.RangeText(v.filter):lower():gsub("^%l", string.upper)
        .. (v.filter.kind and ", " .. F.WhatText(v.filter) or ""), F.Line(v, total, q) }
    local parts = lineParts(v, total, q)
    if parts.other then lines[#lines + 1] = "Over all play: " .. D.Full(q.tab, parts.other) .. "/hr" end
    if parts.unknown then lines[#lines + 1] = "The archive doesn't tell which sessions earned it, so the rate is over all play." end
    for _, note in ipairs(F.Notes(v, total)) do lines[#lines + 1] = note end
    if v.all and q.tab == "gold" then lines[#lines + 1] = MAIL end
    lines[#lines + 1] = "A session counts on the day it started, even past midnight."
    return lines
end

-- Rows of the middle column's totals page, in the form of HistoryData.Breakdown.
function F.TotalsPage(v, total, q)
    local st, tab, rows = total.stats, q.tab, {}
    local function head(text, value) rows[#rows + 1] = { head = true, text = text, value = value } end
    local function note(text) rows[#rows + 1] = { note = true, tall = true, text = text } end
    local function hourly(n, active, key)
        local rate = Stats.PerHour(n, active)
        return rate and D.Full(key, rate) .. "/hr" or Format.NONE
    end
    -- For a figure that fewer than all of them recorded.
    local function partly(sessions)
        if sessions >= total.sessions then return end
        -- A match split over two sessions is one run in two records.
        rows[#rows + 1] = { note = true, text = total.runs and total.runs ~= total.sessions and "Not recorded in all of these runs."
            or "Recorded in " .. sessions .. " of " .. plural(total.sessions, unitOf(total)) .. "." }
    end
    -- A figure with its rate over the time it was recorded in, and how much of it that is.
    local function figure(text, n, paths, key, tip)
        local sessions, active = known(total, paths)
        if sessions == 0 and total.sessions > 0 then
            rows[#rows + 1] = { text = text, value = D.GREY .. "not recorded|r" }
            return
        end
        rows[#rows + 1] = { text = text, value = D.Full(key, n), rate = hourly(n, active, key), tip = tip }
        partly(sessions)
    end

    head(F.RangeText(v.filter), countText(total))
    rows[#rows + 1] = { text = "Played", value = Format.Duration(total.played), wide = true }
    if (total.away or 0) >= 60 then
        rows[#rows + 1] = { text = "Away", value = Format.Duration(total.away), wide = true }
        partly(T.Known(total, "away"))
    end
    if total.runs then rows[#rows + 1] = { text = "In sessions", value = Format.Number(total.bySession), wide = true } end
    for _, text in ipairs(F.Notes(v, total)) do note(text) end
    note("Rates here are over all play.")

    local n = D.Amount(st, tab, q.faction)
    if tab == "rep" then
        head("Factions")
        for _, f in ipairs(Stats.RepList(st)) do
            rows[#rows + 1] = { text = f.name, value = D.Signed(tab, f.net), rate = hourly(f.net, total.active, tab), faction = f.id, on = f.id == q.faction }
        end
        if rows[#rows].head then rows[#rows + 1] = { note = true, text = "No reputation." } end
    else
        local parts = D.Parts(st, tab)
        head(D.TEXT[tab].name)
        figure("Total", n, PATHS[tab], tab)
        if #parts > 1 and n ~= 0 then
            local _, active = known(total, PATHS[tab])
            for _, part in ipairs(parts) do
                if part.amount ~= 0 then
                    rows[#rows + 1] = { text = part.text, color = part.color, share = math.floor(part.amount / n * 100 + 0.5) .. "%",
                        value = D.Full(tab, part.amount), rate = hourly(part.amount, active, tab) }
                end
            end
        end
    end
    if tab == "gold" then
        local g = st.gold
        head("Not counted as earned")
        if g.mail ~= 0 or v.all then figure("Mail", g.mail, { "gold.mail" }, tab) end
        if v.all then note(MAIL) end
        if g.other ~= 0 then figure("Other", g.other, { "gold.other" }, tab) end
        if g.spent ~= 0 then
            local repairs = g.repairs or 0
            local apart = T.Known(total, "gold.repairs") >= total.sessions
            if repairs ~= 0 or not apart then figure("Repairs", -repairs, { "gold.repairs" }, tab) end
            if g.spent ~= repairs then
                figure("Other spending", repairs - g.spent, { "gold.spent" }, tab)
                if not apart then rows[#rows + 1] = { note = true, text = "Can include repairs from older " .. unitOf(total) .. "s." } end
            end
        end
        rows[#rows + 1] = { text = "Net", value = D.Signed(tab, Stats.NetGold(st)), total = true }
        figure("Farm value", total.farmValue or 0, { "farmValue" }, tab)
        if ns.db.settings.showAuctionValue and total.farmValueAuction then
            figure("Farm value (auction)", total.farmValueAuction, { "farmValueAuction" }, tab, D.AUCTION_TIP)
        end
    end

    head("Also")
    for _, key in ipairs(D.TABS) do
        local amount = key ~= tab and key ~= "rep" and D.Amount(st, key) or 0
        if amount ~= 0 then figure(D.TEXT[key].name, amount, PATHS[key], key) end
    end
    if st.kills > 0 then figure("Mobs killed", st.kills, { "kills" }, "xp") end
    if st.honorKills > 0 then figure("Honorable kills", st.honorKills, { "honorKills" }, "xp") end
    figure("Deaths", st.deaths or 0, { "deaths" }, "xp")
    return rows
end

---------------------------------------------------------------------------
-- Wording and choices
---------------------------------------------------------------------------
-- Why nothing in the history fits the filter.
function F.EmptyReason(v, total)
    local filter = v.filter
    local range = find(F.RANGES, filter.range)
    if filter.kind then
        local what = filter.place and D.PlaceLabel(filter.place) or find(F.KINDS, filter.kind).name
        if not v.from then
            if total.archivedRuns > 0 then
                return "Only in the archive: " .. plural(total.archivedRuns, what .. " run") .. ", counted without amounts or bars."
            end
            return "No " .. what .. " runs" .. (v.all and " on any character" or "") .. " yet."
        end
        return "No " .. what .. " runs " .. range.during .. "."
            .. (total.archivedRuns > 0 and total.archived > 0 and " Older ones in the archive have no dates." or "")
    end
    if total.sessions > 0 then
        return "Only in the archive: the totals of " .. plural(total.sessions, "session") .. " are kept, but not a bar for each."
    end
    if v.live and v.from then return "No sessions started " .. range.during .. ". The one you are playing began before that." end
    return "No sessions " .. (range.during or "yet") .. "."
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
