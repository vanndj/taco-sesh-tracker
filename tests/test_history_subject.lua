-- HistorySubject: what the history window says about a range, a session or a run. No frames involved.
local DAY = 86400
local function has(s, what) ok(s:find(what, 1, true), "no \"" .. what .. "\" in:\n" .. s) end
local function hasNot(s, what) ok(not s:find(what, 1, true), "\"" .. what .. "\" in:\n" .. s) end
local function near(a, b) ok(a and math.abs(a - b) < 0.001, tostring(a) .. " is not " .. tostring(b)) end

local function fill(ns, r, f)
    local st = r.stats
    for _, k in ipairs({ "xp", "gold" }) do for name, n in pairs(f[k] or {}) do st[k][name] = n end end
    for id, net in pairs(f.rep or {}) do st.rep[id] = { name = "Faction " .. id, net = net } end
    for _, k in ipairs({ "honor", "honorKills", "kills", "jumps", "rankPoints" }) do st[k] = f[k] or 0 end
    st.deaths, st.lootValue = f.deaths or 0, f.lootValue
    st.loot.count, st.loot.notable = f.loot or 0, f.notable or {}
    return r
end

-- A closed session of `min` minutes, `ago` days back; its runs take the fields of a run too.
local function session(ns, f)
    local start = time() - (f.ago or 0) * DAY
    local s = { start = start, stop = start + (f.min or 60) * 60, played = (f.min or 60) * 60, away = f.away or 0, startLevel = 60, endLevel = 60,
        stats = ns.Stats.New(), runs = {}, zones = f.zones }
    for i, r in ipairs(f.runs or {}) do
        s.runs[i] = fill(ns, { name = r[1], kind = r[2], start = start + i, stop = start + i + (r.min or 60) * 60, played = (r.min or 60) * 60, away = 0,
            result = r.result, partial = r.partial, stats = ns.Stats.New() }, r)
    end
    return fill(ns, s, f)
end

-- The window's view of closed sessions, newest first. `open`: the one being played counts too, else it is taken out.
local function view(list, filter, open)
    local ns = boot()
    for i, f in ipairs(list) do ns.char.sessions[i] = session(ns, f) end
    if not open then ns.char.current = nil end
    return ns, ns.HistorySubject, ns.HistoryFilter.View(nil, { key = ns.playerKey, filter = filter or ns.HistoryFilter.New() })
end

local function q(tab, o)
    local t = { tab = tab, perHour = true, scope = "sessions" }
    for k, v in pairs(o or {}) do t[k] = v end
    return t
end

local function rows(list)
    local out = {}
    for i, row in ipairs(list) do
        local parts = {}
        for _, k in ipairs({ "text", "share", "time", "value", "rate" }) do if row[k] and row[k] ~= "" then parts[#parts + 1] = plain(row[k]) end end
        out[i] = table.concat(parts, " | ")
    end
    return table.concat(out, "\n")
end

local function lines(list) return plain(table.concat(list, "\n")) end

---------------------------------------------------------------------------
test("a range's rate is over the sessions that earned the stat, and says how many", function()
    local ns, S, v = view({ { honor = 1000 }, { ago = 1, min = 300 }, { ago = 2, honor = 500, min = 120 } })
    local sub = S.Of(v); local m = S.Measure(sub, "honor")
    eq(sub.kind, "range"); eq(m.n, 1500); eq(m.rate, 500); eq(m.count, 2); eq(m.of, 3); eq(m.mean, 750); eq(m.archived, 0)
    eq(S.Value(m, q("honor")), 500); eq(S.Value(m, q("honor", { perHour = false })), 1500)
    near(m.rate, ns.HistoryData.Usual(ns.HistoryData.Peers(v.entries, v.entries[1], q("honor")), q("honor"))) -- the same as the usual
    local r = S.Record(sub, q("honor"))
    eq(r.title, "All time"); has(r.first, "3 sessions, "); eq(r.second, "Played 8h 0m"); eq(r.number, "500"); eq(plain(r.amount), "+1,500 in total in 2 of 3")
end)

test("time away is left out of a range's rate and in its played time", function()
    local _, S, v = view({ { honor = 1000, min = 120, away = 3600 } })
    eq(S.Measure(S.Of(v), "honor").rate, 1000); eq(S.Record(S.Of(v), q("honor")).second, "Played 2h 0m, 1h 0min AFK")
end)

test("a stat nobody earned is none, and one nobody recorded isn't zero", function()
    local _, S, v = view({ { gold = { loot = 5 } }, { ago = 1 } })
    local sub = S.Of(v)
    eq(plain((S.TabText(sub, q("gold"), "honor"))), "none"); eq(S.Record(sub, q("honor")).none, "No honor in these sessions.")
    local _, _, tip = S.TabText(sub, q("gold"), "honor"); eq(tip[2], "None in these sessions")
    has(rows(S.Breakdown(sub, q("gold"))), "Not recorded in these sessions.") -- farm value: no session has it
    eq(S.Measure(sub, "lootValue").known, false)
end)

test("tabs: per hour and in total, of a range, a session and a run", function()
    local _, S, v = view({ { honor = 1000, loot = 30, notable = { "[A]", "[B]" }, runs = { { "Warsong Gulch", "battleground", min = 30, honor = 800 } } }, { ago = 1, honor = 500 } })
    local function tab(e, perHour, name)
        local text, extra = S.TabText(S.Of(v, e), q("xp", { perHour = perHour }), name or "honor")
        return plain(text) .. (extra ~= "" and " " .. plain(extra) or "")
    end
    eq(tab(nil, true), "750/hr"); eq(tab(nil, false), "1.5k"); eq(tab(v.sessions[1], true), "1k/hr"); eq(tab(v.sessions[1], false), "1k")
    eq(tab(v.runs[1], true), "1.6k/hr"); eq(tab(v.runs[1], false), "800")
    eq(tab(nil, true, "loot"), "30/hr 2 notable"); eq(tab(nil, false, "loot"), "30 items 2 notable")
end)

test("a match split over two runs counts once, for the run it ended in", function()
    local _, S, v = view({ { runs = { { "Warsong Gulch", "battleground", min = 10, honor = 100, result = "split" }, { "Warsong Gulch", "battleground", min = 10, result = "win", partial = true } } } },
        { range = "all", kind = "battleground" })
    local sub = S.Of(v); local m = S.Measure(sub, "honor")
    eq(sub.unit, "run"); eq(sub.count, 1); eq(m.of, 1); eq(m.count, 1); eq(m.n, 100); eq(m.rate, 600)
    eq(plain((S.ChartLabel(sub, q("honor", { scope = "runs" })))), "1 run")
end)

test("archived sessions count in the amounts, not in the rates, and the texts say so", function()
    local ns, S, v = view({ { honor = 1000 }, { ago = 9, honor = 300 }, { ago = 10 } })
    ns.Totals.Trim(ns.char, 1); eq(#ns.char.sessions, 1)
    v = ns.HistoryFilter.View(nil, { key = ns.playerKey, filter = ns.HistoryFilter.New() })
    local sub = S.Of(v); local m = S.Measure(sub, "honor")
    eq(m.n, 1300); eq(m.archived, 300); eq(m.rate, 1000); eq(m.count, 1); eq(m.of, 1); eq(sub.count, 3)
    local _, _, tip = S.TabText(sub, q("honor"), "honor"); has(table.concat(tip, "\n"), "300 of it in archived sessions, which have no rate")
    has(rows(S.Breakdown(sub, q("honor"))), "2 archived sessions: in the amounts, but not in the rates or the bars.")
    ns.Totals.Trim(ns.char, 0)
    v = ns.HistoryFilter.View(nil, { key = ns.playerKey, filter = ns.HistoryFilter.New() }); sub = S.Of(v)
    local r = S.Record(sub, q("honor")); eq(r.number, "—"); eq(plain(r.amount), "+1,300 in total")
    eq(S.Record(sub, q("honor", { perHour = false })).number, "1,300")
end)

test("the dates of a range take the archived days in", function()
    local ns, S = view({ { honor = 1 }, { ago = 40, honor = 1 } })
    ns.Totals.Trim(ns.char, 1)
    local v = ns.HistoryFilter.View(nil, { key = ns.playerKey, filter = ns.HistoryFilter.New() })
    eq(S.Record(S.Of(v), q("honor")).first, "2 sessions, " .. ns.HistoryData.MonthDay(time() - 40 * DAY) .. " to " .. ns.HistoryData.MonthDay(time()))
    v = ns.HistoryFilter.View(nil, { key = ns.playerKey, filter = { range = "week" } })
    eq(S.Record(S.Of(v), q("honor")).first, "1 session, today")
end)

test("the session being played counts on, without adding the others up again", function()
    local ns, S, v = view({ { ago = 1, honor = 500 } }, nil, true)
    local F, spec = ns.HistoryFilter, { key = ns.playerKey, filter = ns.HistoryFilter.New() }
    eq(S.Measure(S.Of(v), "honor").count, 1)
    local closed = v.cache["tally|honor"] or v.cache["tally|session|honor|false"]; ok(closed)
    local cur = ns.char.current; cur.played, cur.stats.honor = 3600, 1500
    v = F.View(v, spec); local m = S.Measure(S.Of(v), "honor")
    eq(m.count, 2); eq(m.n, 2000); eq(m.rate, 1000); eq(v.cache["tally|session|honor|false"], closed); eq(closed.count, 1)
end)

---------------------------------------------------------------------------
test("the usual of each bar is that of its own place, the same as the one it is compared with", function()
    local ns, S, v = view({ { runs = { { "Deadmines", "dungeon", honor = 100 }, { "Stockade", "dungeon", honor = 900 }, { "Deadmines", "dungeon", honor = 300, min = 120 } } },
        { ago = 1, honor = 5 }, { ago = 2, honor = 15 } })
    local D = ns.HistoryData
    for _, perHour in ipairs({ true, false }) do
        for _, scope in ipairs({ "runs", "sessions" }) do
            local query = q("honor", { scope = scope, perHour = perHour })
            for _, e in ipairs(scope == "runs" and v.runs or v.sessions) do
                eq(S.UsualOf(v, e, query), (D.Usual(D.Peers(v.own[e.char], e, query), query)), D.Title(e))
            end
        end
    end
    near(S.UsualOf(v, v.runs[1], q("honor", { scope = "runs" })), 400 / 3); eq(S.UsualOf(v, v.runs[2], q("honor", { scope = "runs" })), nil)
end)

test("the usual is about everything, whatever the filter", function()
    local ns, S, v = view({ { honor = 100 }, { ago = 20, honor = 300 } }, { range = "week" })
    eq(#v.sessions, 1); eq(S.UsualOf(v, v.sessions[1], q("honor")), 200)
    has(lines(S.Record(S.Of(v), q("honor")).lines), "50% below your usual")
end)

test("the usual follows the session being played", function()
    local ns, S, v = view({ { ago = 1, honor = 100 }, { ago = 2, honor = 100 } }, nil, true)
    local cur = ns.char.current; cur.played, cur.stats.honor = 3600, 400
    eq(S.UsualOf(v, v.sessions[1], q("honor")), 200); cur.stats.honor = 700; eq(S.UsualOf(v, v.sessions[2], q("honor")), 300)
end)

test("a range is held against the time before it", function()
    local _, S, v = view({ { ago = 1, honor = 300 }, { ago = 8, honor = 100 }, { ago = 30, honor = 100 } }, { range = "week" })
    has(lines(S.Record(S.Of(v), q("honor")).lines), "200% above the 7 days before")
    _, S, v = view({ { ago = 1, honor = 300 } }, { range = "week" }); has(lines(S.Record(S.Of(v), q("honor")).lines), "No honor in the 7 days before")
    _, S, v = view({ { honor = 300 }, { ago = 1, honor = 600 } }, { range = "today" }); has(lines(S.Record(S.Of(v), q("honor")).lines), "50% below the day before")
end)

test("the best of a range, short ones left out", function()
    local ns, S, v = view({ { honor = 100 }, { ago = 1, honor = 300 }, { ago = 2, honor = 200, min = 5 } })
    eq(S.Best(v, "session", q("honor")).record.stats.honor, 300); eq(S.Best(v, "session", q("jumps")), nil)
    local best = S.Record(S.Of(v), q("honor")).best; eq(best.entry, v.sessions[2]); has(plain(best.text), "Best: Yesterday"); has(plain(best.text), ", 300/hr")
    local cur = ns.char.current; eq(cur, nil)
    _, S, v = view({ { honor = 100 } }); eq(S.Record(S.Of(v), q("honor")).best, nil)
end)

---------------------------------------------------------------------------
test("a range's breakdown: amounts of all, rates over those that earned it", function()
    local _, S, v = view({ { xp = { quest = 3000, kill = 1000 }, kills = 60 }, { ago = 1, kills = 500 } })
    eq(rows(S.Breakdown(S.Of(v), q("xp"), 60)), "Where it came from | 4,000\nQuests | 75% | 3,000 | 3k/hr\nKills | 25% | 1,000 | 1k/hr\nAlso\nMobs killed | 560 | 60/hr\nRates are over the 1 of 2 sessions that earned XP.")
end)

test("a range's honor: its battlegrounds, honor per win, and won of played", function()
    local function bg(name, result, honor) return { name, "battleground", min = 20, result = result, honor = honor } end
    local _, S, v = view({ { honor = 900, honorKills = 90, deaths = 3, runs = { bg("Warsong Gulch", "win", 600), bg("Warsong Gulch", "loss", 200) } }, { ago = 1, honor = 100, runs = { bg("Arathi Basin", "win", 100) } } })
    local all = rows(S.Breakdown(S.Of(v), q("honor")))
    has(all, "Player kills\nHonorable kills | 90 | 45/hr\nDeaths | 3 | 2/hr\nBattlegrounds | 2 won, 1 lost\nHonor per win | 350\nHonor per loss | 200\nMatches with a result | won\nWarsong Gulch | 1 of 2 | 50%\nArathi Basin | 1 of 1 | 100%")
    local one = rows(S.Breakdown(S.Of(v, v.sessions[1]), q("honor"))); has(one, "Battlegrounds | 1 won, 1 lost"); has(one, "Warsong Gulch | 1 of 2"); hasNot(one, "Arathi")
    has(rows(S.Breakdown(S.Of(v, v.runs[1]), q("honor"))), "Battleground | Lost")
end)

test("a range's gold and loot: everything together, the same item once", function()
    local _, S, v = view({ { gold = { vendor = 30000, mail = 500 }, loot = 4, notable = { "[A]", "[B]" }, lootValue = 100 }, { ago = 1, gold = { loot = 10000 }, loot = 2, notable = { "[A]" } } })
    local gold = plain(rows(S.Breakdown(S.Of(v), q("gold"))))
    has(gold, "Earned | 4\nVendor | 75% | 3 | 1 50/hr\nLooted | 25% | 1 | 50/hr\nNot counted as earned\nMail | 5\nNet | +4 5"); has(gold, "Recorded in 1 of 2 sessions.")
    eq(rows(S.Breakdown(S.Of(v), q("loot"))), "Notable items | 3\n[A] | x2\n[B]")
end)

test("each faction of a range has the rate of the sessions that earned it", function()
    local _, S, v = view({ { rep = { [1] = 100 } }, { ago = 1, rep = { [1] = 300, [2] = 50 } }, { ago = 2, min = 600 } })
    eq(rows(S.Breakdown(S.Of(v), q("rep", { faction = 1 }))), "Factions\nFaction 1 | +400 | 200/hr\nFaction 2 | +50 | 50/hr\nRates are over the 2 of 3 sessions that earned this rep.")
end)

test("lifetime jumps are for the range of all time only", function()
    local _, S, v = view({ { jumps = 10 } })
    has(rows(S.Breakdown(S.Of(v), q("jumps"), 60, { jumps = 99, bestStreak = 7 })), "Lifetime\nJumps | 99"); hasNot(rows(S.Breakdown(S.Of(v), q("jumps"), 60)), "Lifetime")
end)

---------------------------------------------------------------------------
test("places are ranked by the open stat, per hour or in total", function()
    local _, S, v = view({ { runs = { { "Deadmines", "dungeon", honor = 100, min = 30 }, { "Stockade", "dungeon", honor = 150 } } }, { ago = 1, runs = { { "deadmines", "dungeon", min = 60 }, { "Farm", "manual" } } } })
    local function list(query)
        local out = {}
        for i, p in ipairs(S.Places(v, query)) do out[i] = p.text .. " " .. p.runs .. " " .. tostring(S.Value(p.m, query)) end
        return table.concat(out, ", ")
    end
    eq(list(q("honor")), "deadmines 2 200, Stockade 1 150, Farm 1 nil"); eq(list(q("honor", { perHour = false })), "Stockade 1 150, deadmines 2 100, Farm 1 0")
end)

test("what a session holds outside its runs makes up the rest of it", function()
    local _, S, v = view({ { min = 100, gold = { vendor = 700, loot = 300 }, runs = { { "Deadmines", "dungeon", min = 60, gold = { loot = 300 } } } }, { ago = 1, runs = { { "Farm", "manual" } } } })
    local out = S.Outside(v.sessions[1], q("gold")); eq(out.n, 700); eq(out.played, 2400); eq(S.Outside(v.sessions[2], q("gold")), nil)
end)

test("the faction chosen stays on the reputation tab, and gives way where it wasn't earned", function()
    local ns, S, v = view({ { rep = { [1] = 5, [2] = 9 } }, { ago = 1, rep = { [2] = 5 } } })
    local offered = ns.HistoryFilter.Factions(v)
    eq(S.Faction(S.Of(v, v.sessions[2]), q("rep", { faction = 1 }), offered), 1); eq(S.Faction(S.Of(v, v.sessions[2]), q("xp", { faction = 1 }), offered), 2)
    eq(S.Faction(S.Of(v), q("rep"), offered), 2); eq(S.Faction(S.Of(v), q("rep", { faction = 77 }), offered), 2)
end)

test("a bar's tooltip compares it with the open one of the same kind and place", function()
    local _, S, v = view({ { honor = 100, runs = { { "Deadmines", "dungeon", honor = 50 }, { "Stockade", "dungeon", honor = 50 } } }, { ago = 1, honor = 150, runs = { { "Deadmines", "dungeon", honor = 25 } } } })
    has(lines(S.BarLines(S.Of(v, v.sessions[1]), v.sessions[2], q("honor"))), "Usual: 125/hr\n50% above the open session")
    hasNot(lines(S.BarLines(S.Of(v), v.sessions[2], q("honor"))), "the open"); hasNot(lines(S.BarLines(S.Of(v, v.sessions[1]), v.sessions[1], q("honor"))), "the open")
    local runs = q("honor", { scope = "runs" })
    has(lines(S.BarLines(S.Of(v, v.runs[2]), v.runs[3], runs)), "50% below the open run"); hasNot(lines(S.BarLines(S.Of(v, v.runs[1]), v.runs[2], runs)), "the open")
end)

test("the chart's label", function()
    local _, S, v = view({ { honor = 5, runs = { { "Deadmines", "dungeon", honor = 5 } } }, { ago = 1 } })
    eq(plain((S.ChartLabel(S.Of(v), q("honor")))), "1 of 2 sessions earned honor"); eq(plain((S.ChartLabel(S.Of(v), q("honor", { scope = "runs" })))), "1 run in these sessions")
end)

---------------------------------------------------------------------------
test("earlier periods: their days, their name, and whether there is one", function()
    local ns, S, v = view({ { ago = 9, honor = 5 } }, { range = "week", back = 1 })
    local F, M = ns.HistoryFilter, ns.HistoryData.MonthDay
    eq(#v.sessions, 1); ok(F.RangeText(v.filter):find("^" .. M(time() - 13 * DAY) .. " %- "), F.RangeText(v.filter))
    eq(F.RangeText({ range = "today", back = 1 }), "Yesterday"); eq(F.RangeText({ range = "today", back = 2 }), date("%a, ", time() - 2 * DAY) .. M(time() - 2 * DAY))
    eq(F.HasOlder(v), false); eq(F.HasOlder(F.View(nil, { key = ns.playerKey, filter = { range = "week" } })), true); eq(F.HasOlder(F.View(nil, { key = ns.playerKey, filter = F.New() })), false)
end)

---------------------------------------------------------------------------
test("zones of a range by XP leave out sessions at the cap, archived days too", function()
    local ns = boot()
    ns.db.zoneNames[1], ns.db.zoneNames[2] = "Durotar", "Mulgore"
    ns.char.current = nil
    ns.char.sessions[1] = session(ns, { xp = { kill = 1000 }, zones = { [1] = "3600 0 1000" } })
    ns.char.sessions[2] = session(ns, { ago = 1, zones = { [1] = "3600 0 0" } })
    ns.char.sessions[3] = session(ns, { ago = 2, xp = { kill = 10 } }) -- its zones weren't recorded
    local function page(query)
        return rows(ns.HistoryZones.Page(ns.HistorySubject.Of(ns.HistoryFilter.View(nil, { key = ns.playerKey, filter = ns.HistoryFilter.New() })), query))
    end
    local want = "XP per hour by zone\nRecorded in 1 of 2 sessions that earned XP.\nOnly the sessions that earned XP are counted.\nDurotar | 1h 0m | 1,000"
    eq(page(q("xp")), want); ns.Totals.Trim(ns.char, 0); eq(page(q("xp")), want)
    has(page(q("xp", { perHour = false })), "XP by zone"); has(page(q("gold")), "Farm value per hour by zone\nRecorded in 2 of 3 sessions."); has(page(q("gold")), "Durotar | 2h 0m | not recorded")
end)

test("looking at any subject changes nothing saved", function()
    local ns, S, v = view({ { honor = 5, xp = { kill = 5 }, gold = { loot = 5 }, rep = { [1] = 5 }, loot = 1, notable = { "[A]" }, runs = { { "Deadmines", "dungeon", honor = 5 } } }, { ago = 9 } }, { range = "week" })
    local function dump(t, seen) if type(t) ~= "table" then return tostring(t) end local keys, out = {}, {} for k in pairs(t) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end) for i, k in ipairs(keys) do out[i] = tostring(k) .. "=" .. dump(t[k]) end return "{" .. table.concat(out, ",") .. "}" end
    local before = dump(ns.char)
    for _, e in ipairs({ false, v.sessions[1], v.runs[1] }) do
        local sub = S.Of(v, e or nil)
        for _, tab in ipairs(ns.HistoryData.TABS) do
            local query = q(tab, { faction = 1 }); S.Record(sub, query, {}); S.Breakdown(sub, query, 60); S.TabText(sub, query, tab, 1); S.Places(v, query)
            if sub.kind ~= "run" and ns.HistoryZones.Has(tab) then ns.HistoryZones.Page(sub, query) end
        end
    end
    eq(dump(ns.char), before)
end)

test("the count of a range is that of its totals, archive and open session included", function()
    local ns = view({ { runs = { { "Warsong Gulch", "battleground", result = "split" }, { "Warsong Gulch", "battleground", result = "win", partial = true } } },
        { ago = 5, runs = { { "Stratholme", "dungeon" } } }, { ago = 9 }, { ago = 40 } }, nil, true)
    ns.Totals.Trim(ns.char, 2)
    local F = ns.HistoryFilter
    for _, range in ipairs({ "today", "week", "month", "all" }) do
        for _, kind in ipairs({ "", "battleground", "dungeon", "raid" }) do
            local v = F.View(nil, { key = ns.playerKey, filter = { range = range, kind = kind ~= "" and kind or nil } })
            local total = F.Totals(v)
            eq(F.Count(v), kind ~= "" and total.runs or total.sessions, range .. kind)
        end
    end
end)

---------------------------------------------------------------------------
-- From the review: archive, splits and usuals
---------------------------------------------------------------------------
local WG = "Warsong Gulch"
local function match(result, honor, o)
    local r = { WG, "battleground", min = 30, honor = honor, result = result }
    for k, v in pairs(o or {}) do r[k] = v end
    return r
end
local function again(ns, filter) return ns.HistoryFilter.View(nil, { key = ns.playerKey, filter = filter }) end

test("a period of runs isn't held against one with archived runs, which have no dates", function()
    local list = {}
    for i, ago in ipairs({ 1, 8, 9 }) do list[i] = { ago = ago, honor = 300, runs = { match("win", 300) } } end
    local filter = { range = "week", kind = "battleground" }
    local ns, S, v = view(list, filter); local total = q("honor", { perHour = false, scope = "runs" })
    has(lines(S.Record(S.Of(v), total).lines), "50% below the 7 days before")
    ns.Totals.Trim(ns.char, 2); v = again(ns, filter)
    local text = lines(S.Record(S.Of(v), total).lines); has(text, "Archived runs have no dates"); hasNot(text, "7 days before")
end)

test("a stat only the archive has still says why it has no rate", function()
    local ns, S = view({ { ago = 9, honor = 300 } }); ns.Totals.Trim(ns.char, 0)
    has(rows(S.Breakdown(S.Of(again(ns, { range = "all" })), q("honor"))), "1 archived session: in the amounts")
end)

test("the battleground results of all time take the archive in, like the win rates under them", function()
    local ns, S = view({ { honor = 1, runs = { match("win", 1) } }, { ago = 2, honor = 1, runs = { match("win", 1) } }, { ago = 3, honor = 1, runs = { match("loss", 1) } } })
    ns.Totals.Trim(ns.char, 1)
    local text = rows(S.Breakdown(S.Of(again(ns, { range = "all" })), q("honor"))); has(text, "Battlegrounds | 2 won, 1 lost"); has(text, WG .. " | 2 of 3")
    ns.Totals.Trim(ns.char, 0); has(rows(S.Breakdown(S.Of(again(ns, { range = "all" })), q("honor"))), "2 won, 1 lost")
end)

test("a usual is only named when there is one, and only when it is that number", function()
    local _, S, v = view({ { honor = 100 }, { ago = 1, honor = 5, min = 0.5 } })
    eq(S.UsualOf(v, v.sessions[1], q("honor")), nil); hasNot(lines(S.Record(S.Of(v), q("honor")).lines), "your usual")
    local _, S2, w = view({ { honor = 100 }, { ago = 8, honor = 5, min = 0.5 } }, { range = "week" })
    hasNot(lines(S2.Record(S2.Of(w), q("honor")).lines), "your usual")
    local filter = { range = "all", kind = "battleground", place = { kind = "battleground", name = WG } }
    local _, S3, x = view({ { runs = { match("split", 100), match("win", 200, { partial = true }), match("win", 300) } } }, filter)
    local text = lines(S3.Record(S3.Of(x), q("honor", { perHour = false, scope = "runs" })).lines)
    has(text, "300 for each run that earned it"); hasNot(text, "the dashed line")
end)

test("the amounts of a range are of all its sessions, only the rates of those that earned the stat", function()
    local _, S, v = view({ { honor = 100, honorKills = 2 }, { ago = 1, honorKills = 50, deaths = 7 } })
    local text = rows(S.Breakdown(S.Of(v), q("honor"))); has(text, "Honorable kills | 52 | 2/hr"); has(text, "Deaths | 7 | 0/hr"); has(text, "Rates are over the 1 of 2 sessions")
end)

test("a match split over midnight counts on both days, and once over both", function()
    local list = { { runs = { match("win", 0, { partial = true }) } }, { ago = 1, runs = { match("split", 300) } } }
    for back, want in pairs({ [0] = 1, [1] = 1 }) do
        local ns, S, v = view(list, { range = "today", back = back > 0 and back or nil, kind = "battleground" })
        eq(ns.HistoryFilter.Count(v), want); eq(S.Of(v).count, want); eq(S.Measure(S.Of(v), "honor").of, want); eq(S.Places(v, q("honor"))[1].runs, 1)
    end
    local ns, S, v = view(list, { range = "all", kind = "battleground" }); eq(ns.HistoryFilter.Count(v), 1); eq(S.Measure(S.Of(v), "honor").of, 1)
end)

test("today in total has no percentage: it isn't over", function()
    local _, S, v = view({ { honor = 100 }, { ago = 1, honor = 300 } }, { range = "today" })
    local text = lines(S.Record(S.Of(v), q("honor", { perHour = false })).lines); has(text, "300 the day before"); hasNot(text, "the day before%")
    has(lines(S.Record(S.Of(v), q("honor")).lines), "67% below the day before")
end)

test("reputation won and lost again is a rate of zero, not an unknown one", function()
    local _, S, v = view({ { rep = { [1] = 50 } }, { ago = 1, rep = { [1] = -50 } } })
    eq(S.Measure(S.Of(v), "rep", 1).rate, 0)
end)

test("a match cut after its end counts once too", function()
    local ns, S, v = view({ { runs = { match("win", 0), match("split", 20, { partial = true }), match("win", 7) } } }, { range = "all", kind = "battleground" })
    local m = S.Measure(S.Of(v), "honor"); eq(m.of, 2); eq(m.count, 2); eq(m.n, 27); eq(ns.HistoryFilter.Count(v), 2)
end)
