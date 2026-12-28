-- Taking the history out of the game: the tables, the summary (Export.lua) and their box (UI/ExportBox.lua).
local DAY = 86400
local ALT = "Alt-Stormrage"

local function has(s, what) ok(s:find(what, 1, true), "no \"" .. what .. "\" in:\n" .. s) end
local function hasNot(s, what) ok(not s:find(what, 1, true), "\"" .. what .. "\" in:\n" .. s) end
local function printed() return table.concat(mock.printed, "\n") end

-- 2023-11-14 at noon, in local time.
local function noon()
    local now = 1700000000
    return now + (12 - tonumber(date("%H", now))) * 3600 - tonumber(date("%M", now)) * 60 - tonumber(date("%S", now))
end

local function fill(st, f)
    st.xp.kill, st.xp.quest = f.xp or 0, f.quest or 0
    st.gold.loot, st.gold.vendor, st.gold.mail, st.gold.spent = f.gold or 0, f.vendor or 0, f.mail or 0, f.spent or 0
    st.lootValue, st.auctionValue = f.lootValue or 0, f.auctionValue
    st.kills, st.deaths, st.honor, st.honorKills, st.killingBlows = f.kills or 0, f.deaths or 0, f.honor or 0, f.honorKills or 0, f.blows or 0
    st.jumps, st.loot.count = f.jumps or 0, f.items or 0
    return st
end

local function session(ns, start, f)
    f = f or {}
    return { start = start, stop = start + 3600, played = f.played or 3600, away = f.away or 0, startLevel = f.from or 20, endLevel = f.to or 20,
        stats = fill(ns.Stats.New(), f), runs = f.runs or {} }
end

local function run(ns, name, kind, start, f)
    f = f or {}
    return { name = name, kind = kind, start = start, stop = not f.open and start + 1800 or nil, played = f.played or 1800, away = f.away or 0,
        result = f.result, stats = fill(ns.Stats.New(), f) }
end

-- Logged in at noon with these saved sessions, newest first, and nothing earned in the open one.
local function start(sessions)
    local ns = boot(function(m) m.clock = noon() end)
    for i, s in ipairs(sessions and sessions(ns, noon()) or {}) do ns.char.sessions[i] = s end
    return ns
end

local function export() SlashCmdList.TACOSESH("export") end
local function pick(ns, format) ns.ExportBox.box.switch[format]:Click() end
local function note(ns) return ns.ExportBox.box.note:GetText() end

-- A tab-separated text the way a spreadsheet reads it, quotes included.
local function parse(text)
    local rows, row, i = {}, {}, 1
    while true do
        local cell
        if text:sub(i, i) == '"' then
            local from = i + 1
            local at = from
            while true do
                at = assert(text:find('"', at, true), "a quote is never closed")
                if text:sub(at + 1, at + 1) ~= '"' then break end
                at = at + 2
            end
            cell, i = text:sub(from, at - 1):gsub('""', '"'), at + 1
        else
            local stop = text:find("[\t\n]", i) or #text + 1
            cell, i = text:sub(i, stop - 1), stop
        end
        row[#row + 1] = cell
        local mark = text:sub(i, i)
        if mark ~= "\t" then rows[#rows + 1], row = row, {} end
        if mark == "" then return rows end
        assert(mark == "\t" or mark == "\n", "text after a quoted cell")
        i = i + 1
    end
end

-- Rows as { [title] = cell }, from all parts put together.
local function rowsOf(text)
    local cells, rows = parse(text), {}
    for n = 2, #cells do
        eq(#cells[n], #cells[1], "cells in row " .. n)
        rows[n - 1] = {}
        for i, title in ipairs(cells[1]) do rows[n - 1][title] = cells[n][i] end
    end
    return rows, cells[1]
end
local function rows(ns) return rowsOf(table.concat(ns.ExportBox.parts or {}, "\n")) end

local function check(row, expected)
    for title, cell in pairs(expected) do eq(row[title], cell, title) end
end

local function dump(v)
    if type(v) ~= "table" then return tostring(v) end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for i, k in ipairs(keys) do keys[i] = tostring(k) .. "=" .. dump(v[k]) end
    return "{" .. table.concat(keys, ",") .. "}"
end

---------------------------------------------------------------------------
-- Tables
---------------------------------------------------------------------------
test("every column of a session", function()
    local ns = start(function(ns, t)
        return { session(ns, t - DAY, { played = 4500, away = 900, from = 20, to = 21, xp = 1000, quest = 500, gold = 12345, vendor = 5000,
            mail = 10000, spent = 2500, lootValue = 1000, auctionValue = 7655, kills = 12, deaths = 1, honor = 30, honorKills = 4, blows = 2,
            items = 9, jumps = 77, runs = { run(ns, "Deadmines", "dungeon", t - DAY), run(ns, "Herbs", "manual", t - DAY + 1800) } }) }
    end)
    export()
    local list, header = rows(ns)
    eq(#list, 2, "the open session is there too")
    check(list[1], { Character = "Vann", Date = "2023-11-13", Start = "2023-11-13 12:00", Type = "Session", About = "Deadmines", Result = "",
        Sessions = "1", Runs = "2", ["Played (min)"] = "75", ["Away (min)"] = "15", ["Start level"] = "20", ["End level"] = "21",
        XP = "1500", ["XP per hour"] = "1500", ["Gold earned (g)"] = "1.7345", ["Gold earned per hour (g)"] = "1.7345",
        ["Mail and other gold (g)"] = "1", ["Gold spent (g)"] = "0.25", ["Net gold (g)"] = "2.4845", ["Farm value (g)"] = "1.3345",
        ["Farm value per hour (g)"] = "1.3345", ["Farm value, auction (g)"] = "2", ["Farm value, auction per hour (g)"] = "2", Kills = "12",
        Deaths = "1", Honor = "30", ["Honor per hour"] = "30", ["Honorable kills"] = "4", ["Killing blows"] = "2", ["Items looted"] = "9", Jumps = "77" })
    eq(#header, 31, "a column without a check here")
    hasNot(ns.ExportBox.parts[1], "|")
end)

test("the text summary names the AFK time", function()
    local ns = start(function(ns, t) return { session(ns, t - DAY, { played = 7200, away = 3900 }) } end)
    export(); pick(ns, "text")
    has(ns.ExportBox.parts[1], " played (1h 5min AFK)\n")
end)

test("the open session is in progress, and too short for a rate", function()
    local ns = start()
    export()
    local list = rows(ns)
    eq(#list, 1)
    check(list[1], { Result = "In progress", XP = "0", ["XP per hour"] = "", ["Farm value, auction (g)"] = "", ["Played (min)"] = "0" })
end)

test("every column of each type of run", function()
    local ns = start(function(ns, t)
        local at = t - DAY
        local dungeon = run(ns, "Deadmines", "dungeon", at, { xp = 600, gold = 10000, kills = 40, deaths = 2 })
        return { session(ns, at, { from = 30, to = 30, runs = { dungeon,
            run(ns, "Molten Core", "raid", at + 60), run(ns, "Warsong Gulch", "battleground", at + 120, { result = "win", honor = 200, blows = 3, honorKills = 11 }),
            run(ns, "Warsong Gulch", "battleground", at + 180, { result = "loss" }), run(ns, "Warsong Gulch", "battleground", at + 240, { result = "draw" }),
            run(ns, "Warsong Gulch", "battleground", at + 300, { result = "left" }), run(ns, "Warsong Gulch", "battleground", at + 360, { result = "split" }),
            run(ns, "Warsong Gulch", "battleground", at + 420), run(ns, "Herbs", "manual", at + 480, { jumps = 5 }) } }) }
    end)
    export(); pick(ns, "runs")
    local list, header = rows(ns)
    eq(#list, 9); eq(#header, 30)
    check(list[1], { Character = "Vann", Start = "2023-11-13 12:00", ["Session start"] = "2023-11-13 12:00", Type = "Dungeon", ["Place or run"] = "Deadmines",
        ["Played (min)"] = "30", ["Start level"] = "30", ["End level"] = "30", XP = "600", ["XP per hour"] = "1200", ["Gold earned (g)"] = "1",
        ["Gold earned per hour (g)"] = "2", Kills = "40", Deaths = "2", Result = "" })
    check(list[2], { Type = "Raid", ["Place or run"] = "Molten Core", Start = "2023-11-13 12:01", ["Session start"] = "2023-11-13 12:00" })
    check(list[3], { Type = "Battleground", Result = "Won", Honor = "200", ["Honor per hour"] = "400", ["Killing blows"] = "3", ["Honorable kills"] = "11" })
    for i, result in ipairs({ "Lost", "Draw", "Left early", "Continued in another run", "" }) do eq(list[3 + i].Result, result) end
    check(list[9], { Type = "Manual run", ["Place or run"] = "Herbs", Jumps = "5" })
    has(note(ns), "8 runs."); has(note(ns), "row for each part")
end)

test("a cleared dungeon says so, and a run still going too", function()
    local ns = start(function(ns, t)
        local r = run(ns, "Deadmines", "dungeon", t - DAY)
        ns.HistoryData.FullClear = function(e) return e.record == r end
        return { session(ns, t - DAY, { runs = { r, run(ns, "Deadmines", "dungeon", t - DAY + 60) } }) }
    end)
    SlashCmdList.TACOSESH("run Herbs")
    export(); pick(ns, "runs")
    local list = rows(ns)
    eq(list[1].Result, "Full clear"); eq(list[2].Result, ""); eq(list[3].Result, "In progress")
end)

test("a run's level is only known when its session had one", function()
    local ns = start(function(ns, t) return { session(ns, t - DAY, { from = 20, to = 22, runs = { run(ns, "Deadmines", "dungeon", t - DAY) } }) } end)
    export(); pick(ns, "runs")
    check(rows(ns)[1], { ["Start level"] = "", ["End level"] = "" })
end)

test("what wasn't recorded is empty, not zero", function()
    local ns = start(function(ns, t)
        local s = session(ns, t - DAY, { gold = 10000 })
        s.away, s.startLevel, s.endLevel, s.stats.deaths, s.stats.lootValue, s.stats.auctionValue = nil, nil, nil, nil, nil, nil
        return { s }
    end)
    export()
    check(rows(ns)[1], { ["Away (min)"] = "", ["Start level"] = "", ["End level"] = "", Deaths = "", ["Farm value (g)"] = "", ["Farm value per hour (g)"] = "",
        ["Farm value, auction (g)"] = "", ["Gold earned (g)"] = "1", Kills = "0" })
end)

test("odd characters stay in their cell, and nothing starts a formula", function()
    local names = {
        { "a\tb\nc\r\nd", "a b c d" }, { '"Big" farm', '"Big" farm' }, { '6" pole', '6" pole' }, { "=1+1", "'=1+1" }, { "+5", "'+5" }, { "-5", "'-5" },
        { "@SUM(A1)", "'@SUM(A1)" }, { "  =1", "'=1" }, { "\t=1", "'=1" }, { "|cffff0000=1|r", "'=1" }, { "|cffff0000Red|r |TInterface\\Icons\\X:12|tfarm", "Red farm" },
        { "|Hitem:1|h[Sword]|h", "[Sword]" }, { "a || b | c", "a / b / c" }, { '="x"', "'=\"x\"" }, { "\239\188\1571", "'\239\188\1571" }, { "Kräuter à – 草", "Kräuter à – 草" },
    }
    local ns = start(function(ns, t)
        local runs = {}
        for i, n in ipairs(names) do runs[i] = run(ns, n[1], "manual", t - DAY + i * 60) end
        return { session(ns, t - DAY, { runs = runs }) }
    end)
    export(); pick(ns, "runs")
    local list = rows(ns)
    eq(#list, #names)
    for i, n in ipairs(names) do eq(list[i]["Place or run"], n[2]) end
    hasNot(ns.ExportBox.parts[1], "|")
    pick(ns, "text")
    hasNot(ns.ExportBox.parts[1], "|"); hasNot(ns.ExportBox.parts[1], "\t")
end)

test("rows are oldest first, and those without a date last", function()
    local ns = start(function(ns, t)
        local odd = session(ns, t, { xp = 3 })
        odd.start, odd.stop = 0 / 0, nil
        return { session(ns, t - DAY, { xp = 2 }), odd, session(ns, t - 3 * DAY, { xp = 1 }) }
    end)
    export()
    local list = rows(ns)
    eq(list[1].XP, "1"); eq(list[2].XP, "2"); eq(list[3].Result, "In progress")
    check(list[4], { XP = "3", Date = "", Start = "" })
end)

test("damaged records leave cells empty and break nothing", function()
    local ns = start(function(ns, t)
        local a, b = session(ns, t - DAY, { gold = 10000 }), session(ns, t - 2 * DAY, { xp = 5 })
        a.stats.xp.kill, a.stats.kills, a.stats.honor, a.played, a.endLevel = "many", 0 / 0, math.huge, -5, {}
        b.stats.gold, b.runs = 5, { "junk", { name = {}, kind = 7, stats = ns.Stats.New() }, { name = "No stats" } }
        return { a, b, "junk", { start = t } }
    end)
    export()
    local list = rows(ns)
    eq(#list, 3)
    check(list[2], { About = "Session", XP = "", ["XP per hour"] = "", Kills = "", Honor = "", ["Played (min)"] = "", ["End level"] = "", ["Gold earned (g)"] = "1", ["Gold earned per hour (g)"] = "" })
    check(list[1], { XP = "5", ["Gold earned (g)"] = "", ["Net gold (g)"] = "" })
    pick(ns, "runs")
    check(rows(ns)[1], { Type = "Manual run", Start = "" })
    pick(ns, "text"); has(ns.ExportBox.parts[1], "Latest sessions:")
end)

---------------------------------------------------------------------------
-- Which records
---------------------------------------------------------------------------
local function two(ns, t)
    TacoSeshDB.characters[ALT] = { name = "Bramblewick", surname = "Longbottom-Thistlewood", class = "HUNTER", level = 40,
        sessions = { session(ns, t - 2 * DAY, { xp = 7, runs = { run(ns, "Uldaman", "dungeon", t - 2 * DAY) } }) } }
    return { session(ns, t - DAY, { xp = 5, runs = { run(ns, "Deadmines", "dungeon", t - DAY), run(ns, "Herbs", "manual", t - DAY + 60) } }), session(ns, t - 20 * DAY, { xp = 9 }) }
end

test("one character or all of them, as history has it", function()
    local ns = start(two)
    export()
    eq(#rows(ns), 3); eq(ns.ExportBox.box.info:GetText(), "Vann, all time")
    ns.History:Toggle(); ns.History:SetCharacter(ns.HistoryFilter.ALL)
    ns.History.bar.export:Click()
    local list = rows(ns)
    eq(#list, 4); eq(list[2].Character, "Bramblewick Longbottom-Thistlewood"); eq(list[3].Character, "Vann")
    eq(ns.ExportBox.box.info:GetText(), "All 2 characters, all time"); has(note(ns), "4 sessions.")
    ns.History:SetCharacter(ALT); export()
    eq(#rows(ns), 1); eq(ns.ExportBox.box.info:GetText(), "Bramblewick Longbottom-Thistlewood, all time")
end)

test("with the filter, and without it once history is closed", function()
    local ns = start(two)
    ns.History:Toggle(); ns.History:SetRange("week"); export()
    eq(#rows(ns), 2); has(ns.ExportBox.box.info:GetText(), "7 days")
    ns.History:SetWhat("dungeon"); export()
    eq(ns.ExportBox.format, "runs", "a type is about its runs")
    local list = rows(ns)
    eq(#list, 1); eq(list[1]["Place or run"], "Deadmines"); has(ns.ExportBox.box.info:GetText(), "All dungeons")
    pick(ns, "sessions")
    eq(#rows(ns), 1); has(note(ns), "1 session with such a run, each in full.")
    ns.History:Toggle(); export()
    eq(#rows(ns), 3, "history forgets its filter when it closes"); eq(ns.ExportBox.box.info:GetText(), "Vann, all time")
end)

test("nothing that fits: it says why, with nothing to copy", function()
    local ns = start(two)
    ns.History:Toggle(); ns.History:SetWhat("raid"); export()
    local box = ns.ExportBox.box
    for _, format in ipairs({ "sessions", "runs", "text" }) do
        pick(ns, format)
        eq(ns.ExportBox.parts, nil); eq(box.edit:GetText(), ""); eq(box.edit:HasFocus(), false); eq(box.hint:GetText(), "")
        eq(note(ns), "No raid runs yet.")
    end
end)

test("a character without any session", function()
    local ns = start(function() TacoSeshDB.characters[ALT] = { class = "HUNTER", level = 1 }; return {} end)
    ns.History:Toggle(); ns.History:SetCharacter(ALT); export()
    eq(note(ns), "No sessions yet.")
    ns.History:SetCharacter(ns.playerKey); export(); pick(ns, "runs")
    eq(note(ns), "No runs in these sessions.")
end)

test("archived sessions are one row per day, with only what is known of it", function()
    local ns = start(function(ns, t)
        local a, b, c = session(ns, t - 9 * DAY, { xp = 100, gold = 10000, deaths = 1 }), session(ns, t - 9 * DAY + 60, { xp = 50 }), session(ns, t - 30 * DAY, { xp = 1 })
        b.stats.deaths = nil
        ns.char.sessions = { a, b, c }
        ns.Totals.Trim(ns.char, 0)
        return { session(ns, t - DAY) }
    end)
    export()
    local list = rows(ns)
    eq(#list, 4)
    check(list[2], { Character = "Vann", Type = "Archived day", Date = "2023-11-05", Start = "", About = "", Sessions = "2", Runs = "", XP = "150", ["XP per hour"] = "75",
        ["Played (min)"] = "120", ["Away (min)"] = "0", Deaths = "", ["Gold earned (g)"] = "1", ["Farm value (g)"] = "1", ["Start level"] = "" })
    has(note(ns), "2 sessions."); has(note(ns), "3 archived sessions as 2 rows, one per day.")
    pick(ns, "runs"); eq(note(ns), "No runs in these sessions. Runs of 3 archived sessions weren't kept.")
    pick(ns, "text"); has(note(ns), "3 archived sessions in the totals.")
    has(ns.ExportBox.parts[1], "5 sessions, "); has(ns.ExportBox.parts[1], "Deaths: 1, recorded in 4 of 5 sessions")
    ns.History:Toggle(); ns.History:SetRange("week"); export(); pick(ns, "sessions")
    eq(#rows(ns), 2, "out of range")
end)

test("with a type, archived runs are said to be left out", function()
    local ns = start(function(ns, t)
        ns.char.sessions = { session(ns, t - 9 * DAY, { runs = { run(ns, "Deadmines", "dungeon", t - 9 * DAY) } }) }
        ns.Totals.Trim(ns.char, 0)
        return { session(ns, t - DAY, { runs = { run(ns, "Deadmines", "dungeon", t - DAY) } }) }
    end)
    ns.History:Toggle(); ns.History:SetWhat("dungeon"); export()
    eq(#rows(ns), 1); has(note(ns), "1 older run in the archive")
end)

test("exporting changes no saved data", function()
    local ns = start(two)
    Tick(90)
    local before = dump(TacoSeshDB)
    ns.History:Toggle(); ns.History:SetCharacter(ns.HistoryFilter.ALL)
    export(); pick(ns, "runs"); pick(ns, "text"); pick(ns, "sessions")
    eq(dump(TacoSeshDB), before)
end)

test("it is made on a click or the command, not when history refreshes", function()
    local ns = start(two)
    local made, collect = 0, ns.Export.Collect
    ns.Export.Collect = function(...) made = made + 1; return collect(...) end
    ns.History:Toggle(); Tick(5); ns.History:Refresh()
    eq(made, 0)
    ns.History.bar.export:Click(); Tick(5); ns.History:Refresh()
    eq(made, 1)
end)

---------------------------------------------------------------------------
-- The summary
---------------------------------------------------------------------------
test("the summary has the totals and the newest sessions", function()
    local ns = start(function(ns, t)
        return { session(ns, t - DAY, { played = 7200, xp = 12000, gold = 30000, spent = 10000, kills = 1, deaths = 2, honor = 50,
            runs = { run(ns, "Warsong Gulch", "battleground", t - DAY, { result = "win" }) } }), session(ns, t - 2 * DAY, { quest = 500 }) }
    end)
    export(); pick(ns, "text")
    local text = ns.ExportBox.parts[1]
    has(text, "Taco Sesh, Vann, all time\n3 sessions, 3h 0m played\nRates are over all play.\nXP: 12,500 (4,167/hr)\nGold earned: 3g (1g/hr)\nNet gold: 2g\n")
    has(text, "Battlegrounds: 1 won")
    has(text, "\n\nLatest sessions:\n- 2023-11-14 12:00 ")
    has(text, "- 2023-11-13 12:00 Hunting + Warsong Gulch, 2h 0m: 12,000 XP, 3g, 50 honor, 1 kill, 2 deaths\n- 2023-11-12 12:00 Questing, 1h 0m: 500 XP")
    hasNot(text, "Jumps"); hasNot(text, "more")
    has(note(ns), "Totals and the latest 3 of 3 sessions.")
end)

test("the summary stays short enough for one message, and says how many it leaves out", function()
    local ns = start(function(ns, t)
        local list, long = {}, ("Very long name "):rep(20)
        for i = 1, 60 do list[i] = session(ns, t - i * DAY, { xp = 5, runs = { run(ns, long, "manual", t - i * DAY) } }) end
        return list
    end)
    export(); pick(ns, "text")
    has(ns.ExportBox.parts[1], "- and 51 more")
    ns.History:Toggle(); ns.History:SetWhat("manual"); export(); pick(ns, "text")
    local text = ns.ExportBox.parts[1]
    ok(#text <= 2000, #text .. " bytes"); has(text, "Latest runs:")
    local left = tonumber(text:match("%- and (%d+) more$"))
    ok(left and left > 50); has(note(ns), "the latest " .. 60 - left .. " of 60 runs")
end)

test("a split match is one run in the summary, however many rows it has", function()
    local ns = start(function(ns, t)
        local old = run(ns, "Warsong Gulch", "battleground", t - DAY - 3600, { result = "split" })
        old.stats.deaths = nil
        return { session(ns, t - DAY, { runs = { run(ns, "Warsong Gulch", "battleground", t - DAY, { result = "win", deaths = 1 }) } }),
            session(ns, t - DAY - 3600, { runs = { old } }) }
    end)
    ns.History:Toggle(); ns.History:SetWhat("battleground"); export(); pick(ns, "text")
    local text = ns.ExportBox.parts[1]
    has(text, "\n1 run, "); has(text, "Deaths: 1, not recorded in all of them"); has(note(ns), "the latest 1 of 1 run.")
    local _, listed = text:gsub("\n%- ", "")
    eq(listed, 1)
end)

test("the summary lists sessions without a date after the others", function()
    local ns = start(function(ns, t)
        local odd = session(ns, t, { xp = 3 })
        odd.start, odd.stop = nil, nil
        return { odd, session(ns, t - DAY, { xp = 2 }) }
    end)
    export(); pick(ns, "text")
    local text = ns.ExportBox.parts[1]
    ok(text:find("No date", 1, true) > text:find("2023-11-13", 1, true), text)
end)

test("the summary's match results say when the archive isn't in them", function()
    local ns = start(function(ns, t)
        local function won(at) return session(ns, at, { runs = { run(ns, "Warsong Gulch", "battleground", at, { result = "win" }) } }) end
        ns.char.sessions = { won(t - 9 * DAY) }
        ns.Totals.Trim(ns.char, 0)
        return { won(t - DAY) }
    end)
    export(); pick(ns, "text")
    has(ns.ExportBox.parts[1], "Battlegrounds: 1 won, archived sessions left out")
end)

---------------------------------------------------------------------------
-- Large exports
---------------------------------------------------------------------------
local function large(ns, t)
    local function many(offset)
        local list = {}
        for i = 1, 200 do
            local at = t - i * DAY + offset
            local runs = {}
            for r = 1, 3 do runs[r] = run(ns, "Deadmines", "dungeon", at + r * 600, { xp = i, kills = r }) end
            list[i] = session(ns, at, { xp = i * 10, runs = runs })
        end
        return list
    end
    for c = 1, 4 do TacoSeshDB.characters["Tester" .. c .. "-Stormrage"] = { class = "MAGE", level = 30, sessions = many(c) } end
    return many(0)
end

test("a large history comes in parts of whole rows, with nothing missing", function()
    local ns = start(large)
    ns.History:SetCharacter(ns.HistoryFilter.ALL)
    export()
    local X = ns.ExportBox
    for _, want in ipairs({ { "sessions", 1001 }, { "runs", 3000 } }) do
        pick(ns, want[1])
        ok(#X.parts > 1)
        for i, part in ipairs(X.parts) do
            ok(#part <= ns.Export.PART, "part " .. i)
            eq(part:find("Character\t", 1, true) == 1, i == 1, "the header is only in the first part")
        end
        eq(#rows(ns), want[2])
    end
end)

test("the parts are gone through one by one, each selected", function()
    local ns = start(large)
    export(); pick(ns, "runs")
    local X, box = ns.ExportBox, ns.ExportBox.box
    ok(#X.parts > 1)
    eq(box.count:GetText(), "Part 1 of " .. #X.parts); eq(box.count:IsShown(), true); eq(box.back:IsEnabled(), false)
    has(box.hint:GetText(), "Copy every part")
    box.edit._highlighted = nil
    box.next:Click()
    eq(X.part, 2); eq(box.edit:GetText(), X.parts[2]); ok(box.edit._highlighted); eq(box.edit:HasFocus(), true)
    has(box.hint:GetText(), "under the last row of part 1"); eq(box.back:IsEnabled(), true)
    for _ = 1, #X.parts do box.next:Click() end
    eq(X.part, #X.parts); eq(box.next:IsEnabled(), false)
    pick(ns, "text"); eq(box.count:IsShown(), false)
end)

test("a text field that holds less gets smaller parts", function()
    local ns = start(large)
    export()
    local box, set = ns.ExportBox.box, ns.ExportBox.box.edit.SetText
    box.edit.SetText = function(self, text) set(self, text:sub(1, 9000)) end
    pick(ns, "runs")
    ok(#ns.ExportBox.parts[1] <= 9000); eq(box.edit:GetText(), ns.ExportBox.parts[1]); eq(#rows(ns), 600)
    box.edit.SetText = function(self, text) set(self, text:sub(1, 50)) end
    pick(ns, "sessions")
    has(note(ns), "isn't complete")
end)

---------------------------------------------------------------------------
-- The box
---------------------------------------------------------------------------
test("it opens with the text selected, and typing doesn't change it", function()
    local ns = start(two)
    export()
    local box = ns.ExportBox.box
    eq(box:IsShown(), true); eq(box.edit:HasFocus(), true); ok(box.edit._highlighted); has(box.hint:GetText(), "Press Ctrl+C")
    has(box.hint:GetText(), "Google Sheets")
    box.edit._text = "x"; box.edit:GetScript("OnTextChanged")(box.edit, true)
    eq(box.edit:GetText(), ns.ExportBox.parts[1])
    box.edit:GetScript("OnKeyDown")(box.edit, "W")
    eq(box.edit:HasFocus(), false); has(box.hint:GetText(), "Click the text")
    pick(ns, "text"); eq(box.edit:HasFocus(), true); has(box.hint:GetText(), "Discord")
end)

test("the picked format is kept for the next time", function()
    local ns = start(two)
    export(); pick(ns, "text"); ns.ExportBox:Close(); export()
    eq(ns.ExportBox.format, "text")
end)

test("closing it lets go of the text", function()
    local ns = start(two)
    export()
    local box = ns.ExportBox.box
    for _, close in ipairs({ function() box.close:Click() end, function() box:Hide() end, function() box.edit:GetScript("OnEscapePressed")(box.edit) end }) do
        export(); close()
        eq(box:IsShown(), false); eq(box.edit:HasFocus(), false); eq(box.edit:GetText(), ""); eq(ns.ExportBox.parts, nil)
    end
    pick(ns, "runs") -- hidden: nothing to do
    eq(box.edit:GetText(), "")
    local found
    for _, n in ipairs(UISpecialFrames) do found = found or n == "TacoSeshExport" end
    ok(found, "Escape without focus")
end)

-- As with Alt-Z: the client runs OnHide of a frame whose parent is hidden, and leaves it marked as shown.
test("hiding the whole interface closes it, instead of leaving it empty", function()
    local ns = start(two)
    export()
    local box = ns.ExportBox.box
    box:GetScript("OnHide")(box)
    eq(box:IsShown(), false)
    export(); eq(box:IsShown(), true); eq(#rows(ns), 3)
end)

test("a fight closes it, and it doesn't open during one", function()
    local ns = start(two)
    export(); FireEvent("PLAYER_REGEN_DISABLED")
    eq(ns.ExportBox.box:IsShown(), false)
    mock.combat = true; export()
    eq(ns.ExportBox.box:IsShown(), false); has(printed(), "export box doesn't open during a fight")
end)

test("every theme lays the box out, also while it is open", function()
    local ns = start(large)
    TacoSeshDB.characters[ALT] = { name = "Bramblewick", surname = ("Longbottom"):rep(4), class = "HUNTER", level = 40, sessions = { session(ns, noon() - DAY) } }
    ns.History:Toggle(); export(); pick(ns, "runs")
    local X, box, seen = ns.ExportBox, ns.ExportBox.box, 0
    local function top(region) return -region._points[1][3] end
    for _, theme in ipairs(ns.Theme:List()) do
        local text = box.edit:GetText()
        ns.Theme:SetTheme(theme.key)
        eq(box:IsShown(), true, theme.key); eq(box.edit:GetText(), text, theme.key); eq(X.format, "runs")
        local last = 0
        for _, region in ipairs({ box.switch.runs, box.info, box.note, box.field, box.hint, box.close }) do
            ok(top(region) > last, theme.key .. " rows overlap"); last = top(region)
        end
        ok(last < box._height, theme.key)
        ok(box.switch.text._points[1][2] + box.switch.text._width < box.back._points[1][2], theme.key .. ": the switch meets the parts")
        ok(box.next._points[1][2] + box.next._width <= box._width, theme.key)
        seen = seen + 1
    end
    ok(seen > 10, "expected every theme")
end)

test("the Export button stays at the end of the top row, whatever is picked there", function()
    local ns = start(two)
    ns.History:Toggle()
    local bar = ns.History.bar
    local x = bar.export._points[1][2]
    local function stays()
        eq(bar.export:IsVisible(), true); eq(bar.export._points[1][2], x)
        if bar.clear:IsVisible() then ok(bar.clear._points[1][2] + bar.clear._width <= x, "Clear filter reaches into Export") end
    end
    stays()
    ns.History:GoRange(); stays()
    ns.History:SetRange("month"); eq(bar.clear:IsVisible(), true); stays()
    ns.History:SetWhat("dungeon"); stays()
    ns.History:SetCharacter(ns.HistoryFilter.ALL); stays()
end)

test("/taco help lists /taco export", function()
    boot(); SlashCmdList.TACOSESH("help"); has(printed(), "/taco export")
end)

---------------------------------------------------------------------------
-- What changes while the box is open
---------------------------------------------------------------------------
test("a session that ends while the box is open counts once", function()
    local ns = start(function(ns, t) return { session(ns, t - DAY, { xp = 100 }) } end)
    ns.Stats.AddXP(ns.char.current.stats, "kill", 1000); Tick(60)
    export()
    local box = ns.ExportBox.box
    local before = box.edit:GetText()
    SlashCmdList.TACOSESH("new"); Tick(60)
    eq(box.edit:GetText(), before, "the text being copied stays"); ok(box.edit._highlighted)
    pick(ns, "text")
    local text = ns.ExportBox.parts[1]
    has(text, "\n3 sessions, "); has(text, "XP: 1,100 "); has(note(ns), "latest 3 of 3 sessions")
    local _, playing = text:gsub("%(in progress%)", "")
    eq(playing, 1)
    pick(ns, "sessions")
    local list = rows(ns)
    eq(#list, 3); check(list[2], { XP = "1000", Result = "" }); check(list[3], { XP = "0", Result = "In progress" })
end)

test("a session deleted while the box is open is gone at the next pick", function()
    local ns = start(two)
    ns.History:Toggle(); export()
    local box = ns.ExportBox.box
    local before = box.edit:GetText()
    ns.History:DeleteRecord(ns.char.sessions[1])
    eq(box.edit:GetText(), before)
    pick(ns, "text"); has(ns.ExportBox.parts[1], "\n2 sessions, "); has(ns.ExportBox.parts[1], "XP: 9 "); has(note(ns), "2 of 2")
    pick(ns, "sessions"); eq(#rows(ns), 2)
end)

test("a character or filter picked while the box is open is followed at the next pick, and kept when history closes", function()
    local ns = start(two)
    ns.History:Toggle(); export()
    local X, box = ns.ExportBox, ns.ExportBox.box
    local before, info = box.edit:GetText(), box.info:GetText()
    ns.History:SetCharacter(ALT); ns.History:SetWhat("dungeon")
    eq(box.edit:GetText(), before); eq(box.info:GetText(), info, "the scope belongs to the text shown")
    pick(ns, "runs")
    eq(#rows(ns), 1); eq(rows(ns)[1]["Place or run"], "Uldaman"); has(box.info:GetText(), "Bramblewick"); has(box.info:GetText(), "All dungeons"); has(note(ns), "1 run.")
    ns.History:Toggle()
    pick(ns, "text"); has(X.parts[1], "All dungeons"); has(X.parts[1], "\n1 run, ")
end)

test("the arrows stay within the text they belong to", function()
    local ns = start(large)
    export(); pick(ns, "runs")
    local X = ns.ExportBox
    local parts = X.parts
    ns.History:DeleteRecord(ns.char.sessions[200]); X.box.next:Click()
    eq(X.parts, parts); eq(X.box.edit:GetText(), parts[2])
end)

---------------------------------------------------------------------------
-- A match in more than one run
---------------------------------------------------------------------------
local function enterMatch()
    mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID = true, "pvp", "Warsong Gulch", 489
    mock.matchState, mock.matchDuration = 3, 60
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
end
local function play(ns, seconds, honor)
    Tick(seconds); mock.matchDuration = mock.matchDuration + seconds
    ns:Fire("HONOR", honor)
end
local function finish()
    mock.matchState, mock.winner = 5, 1
    FireEvent("PVP_MATCH_COMPLETE", 1)
end
local function summary(ns)
    if not (ns.History.frame and ns.History.frame:IsShown()) then ns.History:Toggle() end
    ns.History:SetWhat("battleground"); export(); pick(ns, "text")
    return ns.ExportBox.parts[1]
end

test("a match split by a new session is one line with all of it", function()
    local ns = start()
    enterMatch(); play(ns, 600, 100)
    SlashCmdList.TACOSESH("new"); play(ns, 300, 20)
    SlashCmdList.TACOSESH("new"); play(ns, 300, 3); finish()
    local text = summary(ns)
    has(text, "\n1 run, 20m played\n"); has(text, "Honor: 123 ")
    has(text, "\n- 2023-11-14 12:00 Warsong Gulch (won), 20m: 123 honor")
end)

test("so is one split after it was over, with the next match apart", function()
    local ns = start()
    enterMatch(); play(ns, 600, 100); finish()
    SlashCmdList.TACOSESH("new"); play(ns, 120, 20)
    mock.matchState, mock.matchDuration, mock.winner = 3, 60, nil
    FireEvent("PLAYER_ENTERING_WORLD", false, false); play(ns, 300, 7); finish()
    local text = summary(ns)
    has(text, "\n2 runs, 17m played\n"); has(text, "Honor: 127 ")
    has(text, "Warsong Gulch (won), 12m: 120 honor"); has(text, "Warsong Gulch (won), 5m: 7 honor")
end)

test("and one with a manual run in the middle, which isn't part of it", function()
    local ns = start()
    enterMatch(); play(ns, 600, 100)
    SlashCmdList.TACOSESH("run Herbs"); play(ns, 60, 1000)
    SlashCmdList.TACOSESH("run stop"); FireEvent("ZONE_CHANGED_NEW_AREA"); play(ns, 300, 20); finish()
    has(summary(ns), "Warsong Gulch (won), 15m: 120 honor")
end)

test("an unfinished match stopped by hand isn't joined to the match before it", function()
    local ns = start(function(ns, t)
        local at = t - DAY
        local runs = { run(ns, "Warsong Gulch", "battleground", at, { result = "win", honor = 1 }), run(ns, "Warsong Gulch", "battleground", at + 60, { result = "split", honor = 2 }),
            run(ns, "Warsong Gulch", "battleground", at + 120, { result = "loss", honor = 4 }) }
        runs[2].partial, runs[3].partial = true, true
        return { session(ns, at, { runs = runs }) }
    end)
    local text = summary(ns)
    has(text, "(won), 1h 0m: 3 honor"); has(text, "(lost), 30m: 4 honor")
end)
