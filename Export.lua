-- Taco Sesh Tracker: the history as text to take out of the game (UI/ExportBox.lua shows it). Two
-- tables for a spreadsheet, one of sessions and one of runs, and a short summary to read. They are
-- apart because a session's amounts hold those of its runs: in one table every sum would count twice.
--
-- A new column is one line in COLUMNS. Nothing here changes a saved record. What wasn't recorded, or
-- can't be read in damaged data, is an empty cell and never zero.
local _, ns = ...
local E = {}
ns.Export = E

local Stats, Format, D, T, F = ns.Stats, ns.Format, ns.HistoryData, ns.Totals, ns.HistoryFilter

E.PART = 40000       -- bytes of a table put in the text field at once; more is offered in parts
E.TEXT_LIMIT = 1900  -- bytes of the summary; a Discord message holds 2,000 characters
E.LATEST = 10        -- sessions or runs listed in the summary

E.FORMATS = {
    { key = "sessions", text = "Sessions" },
    { key = "runs", text = "Runs" },
    { key = "text", text = "Text" },
}

local function tableOf(v) return type(v) == "table" and v or {} end

local function plural(n, word) return Format.Number(n) .. " " .. word .. (n == 1 and "" or "s") end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------
-- v as an ordinary number: not NaN or infinite, which damaged data can hold.
local function number(v)
    v = tonumber(v)
    return v and v == v and v > -math.huge and v < math.huge and v or nil
end

local function amount(v)
    v = number(v)
    return v and v >= 0 and v or nil
end

-- A saved text on one line, without color codes, icons and links. A "|" left over would start such a
-- code in the text field. No %c or %s: they can match a part of a letter like "à".
function E.Clean(text)
    if type(text) ~= "string" and type(text) ~= "number" then return "" end
    text = tostring(text):gsub("[%z\1-\31\127]", " "):gsub("||", "\1")
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", "")
        :gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("[|\1]", "/")
    return (text:gsub(" +", " "):match("^ ?(.-) ?$"))
end

-- What a spreadsheet takes for the start of a formula; the last four are the wide forms of the same signs.
local FORMULA = { ["="] = true, ["+"] = true, ["-"] = true, ["@"] = true,
    ["\239\188\157"] = true, ["\239\188\139"] = true, ["\239\188\141"] = true, ["\239\188\160"] = true }

local function textCell(v)
    local text = E.Clean(v)
    if FORMULA[text:sub(1, 1)] or FORMULA[text:sub(1, 3)] then text = "'" .. text end
    if text:find('"', 1, true) then text = '"' .. text:gsub('"', '""') .. '"' end
    return text
end

-- A text of the addon's own, with nothing in it to look out for.
local function plainCell(v) return v end

-- A number with up to `places` decimals and no thousands separators.
local function numberCell(places)
    local fmt = "%." .. places .. "f"
    return function(v)
        if v == 0 then return "0" end
        local text = fmt:format(v)
        if places > 0 then text = text:gsub("%.?0+$", "") end
        return text == "-0" and "0" or text
    end
end

local whole, tenths, coins = numberCell(0), numberCell(1), numberCell(4)
local function minutes(v) return v and tenths(v / 60) or "" end
local function gold(v) return v and coins(v / 10000) or "" end

---------------------------------------------------------------------------
-- Rows. x = { entry, or `archive` for one archived day; name, day, at, played, away, active }, and in
-- the summary `others`, the rows with the other parts of a split match.
---------------------------------------------------------------------------
local split = {} -- by path: its parts
local function partsOf(path)
    local group, name = path:match("^(.-)%.(.+)$")
    split[path] = { group or path, name }
    return split[path]
end

-- A counter by its path, such as "gold.loot"; nil when it isn't known.
local function count(x, path)
    if x.archive then
        -- Known in only some of the day's sessions, the sum is not that of the day.
        return not tableOf(x.archive.missing)[path] and number(tableOf(x.archive.counts)[path]) or nil
    end
    local parts = split[path] or partsOf(path)
    local v = x.entry.record.stats[parts[1]]
    if parts[2] then v = tableOf(v)[parts[2]] end
    return number(v)
end

local function sum(x, ...)
    local total = 0
    for i = 1, select("#", ...) do
        local n = count(x, (select(i, ...)))
        if not n then return nil end
        total = total + n
    end
    return total
end

-- The same with the other parts of a split match; nil when one of them doesn't know it.
local function withParts(x, of)
    local total = of(x)
    for _, other in ipairs(x.others or {}) do
        local n = of(other)
        total = total and n and total + n
    end
    return total
end

local function xp(x) return sum(x, "xp.kill", "xp.quest", "xp.other") end
local function earned(x) return sum(x, "gold.loot", "gold.vendor", "gold.quest") end
local function spent(x) return count(x, "gold.spent") end
local function net(x)
    local gains, cost = sum(x, "gold.loot", "gold.vendor", "gold.quest", "gold.mail", "gold.other"), spent(x)
    return gains and cost and gains - cost
end
local function farm(x) return sum(x, "gold.loot", "gold.quest", "lootValue") end
local function farmAuction(x) return sum(x, "gold.loot", "gold.quest", "auctionValue") end
local function honor(x) return count(x, "honor") end

local function counter(path) return function(x) return count(x, path) end end
local function hourly(of)
    return function(x)
        local n = of(x)
        return n and x.active and Stats.PerHour(n, x.active)
    end
end

local function recordOf(x) return x.entry and x.entry.record or {} end

local function clock(t)
    t = T.Time(t)
    return t and date("%Y-%m-%d %H:%M", t)
end

local TYPES = { dungeon = "Dungeon", raid = "Raid", battleground = "Battleground", manual = "Manual run" }
local RESULTS = { win = "Won", loss = "Lost", draw = "Draw", left = "Left early", split = "Continued in another run" }

local function typeOf(x)
    if x.archive then return "Archived day" end
    return x.entry.kind == "run" and TYPES[D.KindOf(x.entry.record)] or "Session"
end

-- The wording of a damaged record can fail; its other cells still count.
local function titleOf(e)
    local done, title = pcall(e.kind == "run" and D.PlaceName or D.Title, e)
    return done and title or e.kind == "run" and "Run" or "Session"
end

local function isLive(e)
    if e.kind == "session" then return e.current == true end
    return e.session == tableOf(ns.char).current and not e.record.stop
end

local function resultOf(x)
    local e = x.entry
    if not e then return nil end
    local match = e.kind == "run" and e.record.kind == "battleground"
    if match and RESULTS[e.record.result] then return RESULTS[e.record.result] end -- also while still inside
    if isLive(e) then return "In progress" end
    if match or e.kind ~= "run" then return nil end
    local done, finished = pcall(D.Finished, e)
    return done and finished and "Full clear" or nil
end

local function countsAsRun(record) return record.result ~= "split" end -- a split match counts for the run it ended in

local function runCount(x)
    if x.archive then return nil end
    local n = 0
    for _, run in ipairs(tableOf(recordOf(x).runs)) do
        if type(run) == "table" and countsAsRun(run) then n = n + 1 end
    end
    return n
end

-- A run doesn't save its level. It is known when the session had only one.
local function level(field)
    return function(x)
        if not x.entry then return nil end
        local s = x.entry.session
        if x.entry.kind == "run" and number(s.startLevel) ~= number(s.endLevel) then return nil end
        return amount(s[field])
    end
end

-- { title, value(x), cell }, and "sessions" or "runs" for a column only that table has.
local COLUMNS = {
    { "Character", function(x) return x.name end, textCell },
    { "Date", function(x) return x.day ~= T.NO_DAY and x.day end, plainCell },
    { "Start", function(x) return clock(recordOf(x).start) end, plainCell },
    { "Session start", function(x) return clock(x.entry.session.start) end, plainCell, "runs" },
    { "Type", typeOf, plainCell },
    { "About", function(x) return x.entry and titleOf(x.entry) end, textCell, "sessions" },
    { "Place or run", function(x) return titleOf(x.entry) end, textCell, "runs" },
    { "Result", resultOf, plainCell },
    { "Sessions", function(x) return x.archive and x.archive.sessions or 1 end, whole, "sessions" },
    { "Runs", runCount, whole, "sessions" },
    { "Played (min)", function(x) return x.played end, minutes },
    { "Away (min)", function(x) return x.away end, minutes },
    { "Start level", level("startLevel"), whole },
    { "End level", level("endLevel"), whole },
    { "XP", xp, whole },
    { "XP per hour", hourly(xp), whole },
    { "Gold earned (g)", earned, gold },
    { "Gold earned per hour (g)", hourly(earned), gold },
    { "Mail and other gold (g)", function(x) return sum(x, "gold.mail", "gold.other") end, gold },
    { "Gold spent (g)", spent, gold },
    { "Net gold (g)", net, gold },
    { "Farm value (g)", farm, gold },
    { "Farm value per hour (g)", hourly(farm), gold },
    { "Farm value, auction (g)", farmAuction, gold },
    { "Farm value, auction per hour (g)", hourly(farmAuction), gold },
    { "Kills", counter("kills"), whole },
    { "Deaths", counter("deaths"), whole },
    { "Honor", honor, whole },
    { "Honor per hour", hourly(honor), whole },
    { "Honorable kills", counter("honorKills"), whole },
    { "Killing blows", counter("killingBlows"), whole },
    { "Items looted", counter("loot.count"), whole },
    { "Jumps", counter("jumps"), whole },
}

local function columnsOf(format)
    local list = {}
    for _, c in ipairs(COLUMNS) do
        if not c[4] or c[4] == format then list[#list + 1] = c end
    end
    return list
end

local function rowOf(e, name)
    local r = e.record
    local played, away = amount(r.played), amount(r.away)
    return { entry = e, name = name, day = T.Day(D.Start(e)) or T.NO_DAY, at = D.Start(e), played = played, away = away,
        active = played and Stats.Active({ played = played, away = away }) }
end

-- The archive's days in the view's range, as rows. A type or place leaves them out: the archive only
-- counts its runs.
local function archivedDays(v)
    local list, sessions = {}, 0
    for _, c in ipairs(v.filter.kind and {} or v.chars) do
        for day, total in pairs(tableOf(tableOf(c.char.archive).days)) do
            if type(total) == "table" and (not v.from or day ~= T.NO_DAY and day >= v.from and day <= v.to) then
                list[#list + 1] = { archive = total, name = c.name, day = day, at = 0, played = amount(total.played),
                    away = count({ archive = total }, "away"), active = amount(total.active) }
                sessions = sessions + (amount(total.sessions) or 0)
            end
        end
    end
    return list, sessions
end

---------------------------------------------------------------------------
-- What is exported
---------------------------------------------------------------------------
-- What the history window shows. A filter only lasts while it is open; the character stays.
function E.Spec()
    local H = ns.History
    local open = H.frame ~= nil and H.frame:IsShown()
    return { all = H.all, key = H:CharacterKey(), filter = open and H.filter or F.New() }
end

-- The records of `spec` (see HistoryFilter.View), for the functions below.
function E.Collect(spec)
    local v = F.View(nil, spec)
    local s = { view = v, names = {} }
    for _, c in ipairs(v.chars) do s.names[c.key] = c.name end
    s.archive, s.archived = archivedDays(v)
    return s
end

local function rowsOf(s, format)
    local rows = {}
    if format == "sessions" then
        for i, x in ipairs(s.archive) do rows[i] = x end
    end
    local kind = format == "runs" and "run" or "session"
    for _, e in ipairs(s.view.entries) do
        if e.kind == kind then rows[#rows + 1] = rowOf(e, s.names[e.char]) end
    end
    for i, x in ipairs(rows) do x.i = i end
    -- Oldest first, as a chart reads; without a date last.
    table.sort(rows, function(a, b)
        if a.day ~= b.day then return a.day < b.day end
        if a.at ~= b.at then return a.at < b.at end
        if a.name ~= b.name then return a.name < b.name end
        return a.i < b.i
    end)
    return rows
end

-- A table's lines, the header first, and its number of rows.
function E.Table(s, format)
    local columns, rows = columnsOf(format), rowsOf(s, format)
    local lines, cells = {}, {}
    local texts = {} -- the same names come back in many rows
    local function cellOf(cell, v)
        if cell ~= textCell then return cell(v) end
        if not texts[v] then texts[v] = textCell(v) end
        return texts[v]
    end
    for i, c in ipairs(columns) do cells[i] = c[1] end
    lines[1] = table.concat(cells, "\t")
    for n, x in ipairs(rows) do
        for i, c in ipairs(columns) do
            local v = c[2](x)
            cells[i] = v and cellOf(c[3], v) or ""
        end
        lines[n + 1] = table.concat(cells, "\t")
    end
    return lines, #rows
end

-- The lines as texts of up to `limit` bytes, always of whole lines. Only the first has the header, so
-- the parts can be pasted under each other.
function E.Parts(lines, limit)
    local parts, from, size = {}, 1, 0
    for i, line in ipairs(lines) do
        if i > from and size + #line + 1 > limit then
            parts[#parts + 1] = table.concat(lines, "\n", from, i - 1)
            from, size = i, 0
        end
        size = size + #line + 1
    end
    parts[#parts + 1] = table.concat(lines, "\n", from)
    return parts
end

---------------------------------------------------------------------------
-- The summary
---------------------------------------------------------------------------
-- "Ada Tester, all time", "All 5 characters, 7 days, Deadmines".
local function scope(s)
    local v = s.view
    local who = v.all and "All " .. plural(#v.chars, "character") or E.Clean(tableOf(v.chars[1]).name)
    return (who ~= "" and who .. ", " or "") .. F.RangeText(v.filter):gsub("^All", "all")
        .. (v.filter.kind and ", " .. E.Clean(F.WhatText(v.filter)) or "")
end

local function totalLines(s, total)
    local st, lines = total.stats, {}
    -- `path` tells in how many it was recorded, and in how much time.
    local function add(name, n, path, fmt, rated)
        local known, active = T.Known(total, path)
        if n == 0 or known == 0 then return end
        local rate = rated and Stats.PerHour(n, active)
        lines[#lines + 1] = name .. ": " .. fmt(n) .. (rate and " (" .. fmt(rate) .. "/hr)" or "")
            .. (known >= total.sessions and "" or total.runs and ", not recorded in all of them" -- a split match is one run in two records
                or ", recorded in " .. known .. " of " .. plural(total.sessions, "session"))
    end
    add("XP", Stats.TotalXP(st), "xp.kill", Format.Number, true)
    add("Gold earned", D.Amount(st, "gold"), "gold.loot", Format.Money, true)
    add("Net gold", Stats.NetGold(st), "gold.spent", Format.Money)
    add("Farm value", total.farmValue or 0, "farmValue", Format.Money, true)
    if ns.db.settings.showAuctionValue then
        add("Farm value (auction)", total.farmValueAuction or 0, "farmValueAuction", Format.Money, true)
    end
    add("Honor", st.honor, "honor", Format.Number, true)
    add("Honorable kills", st.honorKills, "honorKills", Format.Number)
    add("Killing blows", st.killingBlows, "killingBlows", Format.Number)
    add("Mobs killed", st.kills, "kills", Format.Number)
    add("Deaths", st.deaths or 0, "deaths", Format.Number)
    add("Jumps", st.jumps, "jumps", Format.Number)
    local runs = {}
    for _, e in ipairs(s.view.entries) do if e.kind == "run" then runs[#runs + 1] = e.record end end
    local matches = E.Clean(Format.Matches(Stats.Matches(runs), ", "))
    if matches ~= "" then lines[#lines + 1] = "Battlegrounds: " .. matches .. (s.archived > 0 and ", archived sessions left out" or "") end
    return lines
end

local function itemLine(x, all)
    local e, parts = x.entry, {}
    local function add(n, text) if n and n ~= 0 then parts[#parts + 1] = text(n) end end
    local function sumOf(of) return withParts(x, of) end
    add(sumOf(xp), function(n) return Format.Number(n) .. " XP" end)
    add(sumOf(earned), function(n) return Format.Money(n) end)
    add(sumOf(honor), function(n) return Format.Number(n) .. " honor" end)
    add(sumOf(counter("kills")), function(n) return plural(n, "kill") end)
    add(sumOf(counter("deaths")), Format.Deaths)
    local result = resultOf(x)
    local played = sumOf(function(part) return part.played end)
    local first = x.others and x.others[1] -- a match began with its first part
    if not first or first.at > x.at then first = x end
    return "- " .. (clock(first.entry.record.start) or x.day ~= T.NO_DAY and x.day or "No date") .. " " .. (all and E.Clean(x.name) .. ", " or "")
        .. E.Clean(titleOf(e)) .. (result and " (" .. result:lower() .. ")" or "") .. (played and ", " .. Format.Duration(played) or "")
        .. (#parts > 0 and ": " .. table.concat(parts, ", ") or "")
end

-- Gives the run a split match counts for the match's other parts, as `others`. A part made by a new
-- session or run is `partial`; it goes on with the match of the character's battleground run before it.
-- The run that counts comes last, or when the match was already over at the split, first.
local function joinMatches(rows)
    local open = {} -- by character: { parts, owner } of the last match
    for _, x in ipairs(rows) do
        local r = x.entry and x.entry.kind == "run" and x.entry.record
        if r and r.kind == "battleground" then
            local match, counts = open[x.entry.char], countsAsRun(r)
            local goesOn = r.partial and match and not (counts and match.owner)
                and D.SamePlace(D.Place(match.last.entry.record), D.Place(r))
            if not goesOn then
                match = { parts = {} }
                open[x.entry.char] = match
            end
            match.last = x
            if counts then
                match.owner, x.others = x, match.parts
            else
                match.parts[#match.parts + 1] = x
            end
        end
    end
end

-- The newest sessions, or with a type or place the newest runs; those without a date last.
local function latest(s)
    local rows = rowsOf(s, s.view.filter.kind and "runs" or "sessions")
    joinMatches(rows)
    local list, undated = {}, {}
    for i = #rows, 1, -1 do
        local x = rows[i]
        if x.entry and countsAsRun(x.entry.record) then
            local into = x.day == T.NO_DAY and undated or list
            into[#into + 1] = x
        end
    end
    for _, x in ipairs(undated) do list[#list + 1] = x end
    return list
end

-- The summary's lines, and how many of the newest it lists of how many.
function E.Summary(s)
    local v = s.view
    local total = F.Totals(v)
    local lines = { "Taco Sesh, " .. scope(s),
        plural(total.runs or total.sessions, total.runs and "run" or "session") .. ", " .. Format.Duration(total.played) .. " played"
            .. ((total.away or 0) >= 60 and " (" .. Format.Duration(total.away) .. " away)" or "") }
    for _, line in ipairs(totalLines(s, total)) do lines[#lines + 1] = line end
    local list, shown = latest(s), 0
    if #list == 0 then return lines, 0, 0 end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Latest " .. (v.filter.kind and "runs" or "sessions") .. ":"
    local size = 40 -- for the last line
    for _, line in ipairs(lines) do size = size + #line + 1 end
    for i = 1, math.min(#list, E.LATEST) do
        local line = itemLine(list[i], v.all)
        size = size + #line + 1
        if size > E.TEXT_LIMIT then break end
        lines[#lines + 1], shown = line, i
    end
    if shown < #list then lines[#lines + 1] = "- and " .. Format.Number(#list - shown) .. " more" end
    return lines, shown, #list
end

---------------------------------------------------------------------------
-- An export
---------------------------------------------------------------------------
local function runsNotKept(s)
    return s.archived > 0 and "Runs of " .. plural(s.archived, "archived session") .. " weren't kept." or nil
end

local function notes(s, format, rows)
    local v, list = s.view, {}
    local function add(text) list[#list + 1] = text end
    if format == "text" then
        add(rows.all == 0 and "Totals only."
            or "Totals and the latest " .. rows.shown .. " of " .. plural(rows.all, v.filter.kind and "run" or "session") .. ".")
        if s.archived > 0 then add(plural(s.archived, "archived session") .. " in the totals.") end
    elseif format == "sessions" then
        add(plural(#v.sessions, "session") .. (v.filter.kind and " with such a run, each in full." or "."))
        if s.archived > 0 then add(plural(s.archived, "archived session") .. " as " .. plural(#s.archive, "row") .. ", one per day.") end
    else
        local runs = 0
        for _, e in ipairs(v.entries) do if e.kind == "run" and countsAsRun(e.record) then runs = runs + 1 end end
        add(plural(runs, "run") .. ".")
        if rows.count > runs then add("A match split over two sessions has a row for each part.") end
        add(runsNotKept(s))
    end
    if v.filter.kind then
        for _, note in ipairs(F.Notes(v, F.Totals(v))) do add(note) end
    end
    return list
end

-- One format of a collection: { lines, header, scope, note }. Without `lines` there is nothing to
-- export, and `note` says why.
function E.Make(s, format)
    local v, out = s.view, { scope = scope(s) }
    local lines, rows = nil, {}
    if format == "text" then
        if #v.entries > 0 or #s.archive > 0 then lines, rows.shown, rows.all = E.Summary(s) end
    else
        lines, rows.count = E.Table(s, format)
        if rows.count == 0 then lines = nil end
    end
    if lines then
        out.lines, out.note = lines, table.concat(notes(s, format, rows), " ")
    elseif #v.entries > 0 then
        out.note = "No runs in these sessions." .. (runsNotKept(s) and " " .. runsNotKept(s) or "")
    else
        out.note = F.EmptyReason(v, F.Totals(v))
    end
    return out
end
