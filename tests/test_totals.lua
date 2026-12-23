-- Totals: what is kept of sessions beyond the history cap, and totals over kept and archived ones.
local DAY = 1796000000 -- in November 2026

local function key(t) return date("%Y-%m-%d", t) end

local VC = { "Rhahk'Zor", "Sneed", "Gilnid", "Mr. Smite", "Captain Greenskin", "Edwin VanCleef" }

-- A closed session, `ago` days before DAY. `f` sets played, away, runs and counters by path.
local function session(ns, f)
    local st = ns.Stats.New()
    local start = DAY - (f.ago or 0) * 86400
    local s = { start = start, stop = start + (f.played or 600), played = f.played or 600, away = f.away or 0, stats = st, runs = f.runs or {} }
    if f.away == false then s.away = nil end
    for _, k in ipairs({ "honor", "kills", "jumps", "jumpStreak" }) do st[k] = f[k] or 0 end
    for _, k in ipairs({ "deaths", "lootValue" }) do
        if f[k] == false then st[k] = nil else st[k] = f[k] or 0 end
    end
    if f.repairs == false then st.gold.repairs = nil else st.gold.repairs = f.repairs or 0 end
    st.xp.kill, st.gold.loot, st.gold.mail, st.gold.spent = f.xp or 0, f.loot or 0, f.mail or 0, f.spent or 0
    for id, net in pairs(f.rep or {}) do st.rep[id] = { name = "Faction " .. id, net = net } end
    return s
end

local function deadmines(ns, minutes, unfinished)
    local r = { name = "Deadmines", kind = "dungeon", start = DAY, played = minutes * 60, stop = DAY + minutes * 60, stats = ns.Stats.New(),
        bosses = { map = 36, kills = {} } }
    for i, name in ipairs(VC) do
        if not (unfinished and i == 6) then r.bosses.kills[i] = { name = name, at = i } end
    end
    return r
end

local function warsong(ns, minutes, result)
    return { name = "Warsong Gulch", kind = "battleground", mapID = 489, start = DAY, matchStart = DAY, played = minutes * 60,
        stop = DAY + minutes * 60, result = result, scored = true, stats = ns.Stats.New() }
end

-- Closes `s` the way the addon does.
local function close(ns, s)
    ns.char.current = s
    ns.Session:Close(s, s.stop)
end

local function fresh(cap)
    local ns = boot()
    ns.Session.HISTORY_CAP = cap or ns.Session.HISTORY_CAP
    return ns, ns.Totals
end

local function days(char)
    local n = 0
    for _ in pairs(char.archive and char.archive.days or {}) do n = n + 1 end
    return n
end

---------------------------------------------------------------------------
test("nothing is archived up to 200 sessions; the 201st and later ones archive the oldest", function()
    local ns, T = fresh()
    for i = 1, 200 do close(ns, session(ns, { xp = i, ago = 300 - i })) end
    eq(#ns.char.sessions, 200); eq(ns.char.archive, nil)
    close(ns, session(ns, { xp = 201, ago = 0 }))
    eq(#ns.char.sessions, 200); eq(days(ns.char), 1)
    eq(T.ForCharacter(ns.char, nil, key(DAY - 299 * 86400)).stats.xp.kill, 1)
    for i = 202, 205 do close(ns, session(ns, { xp = i, ago = 0 })) end
    eq(#ns.char.sessions, 200); eq(days(ns.char), 5)
    local t = T.ForCharacter(ns.char)
    eq(t.sessions, 205); eq(t.stats.xp.kill, 205 * 206 / 2); eq(t.played, 205 * 600)
end)

test("the totals are the sum of all sessions ever closed", function()
    local ns, T = fresh(7)
    local want = { sessions = 0, played = 0, active = 0, xp = 0, mail = 0, spent = 0, net = 0, farm = 0, streak = 0, rep = 0 }
    for i = 1, 40 do
        local s = session(ns, { ago = math.floor((40 - i) / 3), played = 600 + i, away = i % 50, xp = i * 3, mail = i, spent = i * 2, loot = i * 5,
            lootValue = i * 7, jumps = i % 9, jumpStreak = i % 5, rep = { [59] = i % 2 == 0 and i or -i } })
        want.sessions, want.played, want.active = want.sessions + 1, want.played + s.played, want.active + ns.Stats.Active(s)
        want.xp, want.mail, want.spent = want.xp + s.stats.xp.kill, want.mail + s.stats.gold.mail, want.spent + s.stats.gold.spent
        want.net, want.farm = want.net + ns.Stats.NetGold(s.stats), want.farm + ns.Stats.FarmValue(s.stats)
        want.streak, want.rep = math.max(want.streak, s.stats.jumpStreak), want.rep + s.stats.rep[59].net
        close(ns, s)
    end
    eq(#ns.char.sessions, 7)
    local t = T.ForCharacter(ns.char)
    eq(t.sessions, want.sessions); eq(t.played, want.played); eq(t.active, want.active); eq(t.stats.xp.kill, want.xp)
    eq(t.stats.gold.mail, want.mail); eq(t.stats.gold.spent, want.spent); eq(ns.Stats.NetGold(t.stats), want.net)
    eq(t.farmValue, want.farm); eq(t.stats.jumpStreak, want.streak); eq(t.stats.rep[59].net, want.rep)
    eq(t.stats.rep[59].name, "Faction 59"); eq(#t.stats.loot.notable, 0)
end)

test("every counter of a new set is summed, and one added later needs no list", function()
    local ns, T = fresh(1)
    local function fill(set, n)
        for k, v in pairs(set) do
            if type(v) == "number" then set[k] = n elseif type(v) == "table" and k ~= "rep" and k ~= "notable" then fill(v, n) end
        end
    end
    local function check(got, set, path)
        for k, v in pairs(set) do
            if type(v) == "number" then eq(got[k], k == "jumpStreak" and 2 or 6, path .. k)
            elseif type(v) == "table" and k ~= "rep" and k ~= "notable" then check(got[k], v, path .. k .. ".") end
        end
    end
    for _ = 1, 3 do
        local s = session(ns, {}); fill(s.stats, 2); close(ns, s)
    end
    check(T.ForCharacter(ns.char).stats, ns.Stats.New(), "")
    local s = session(ns, {}); s.stats.later, s.stats.gold.later = 5, 6; close(ns, s)
    close(ns, session(ns, {}))
    local t = T.ForCharacter(ns.char)
    eq(t.stats.later, 5); eq(T.Known(t, "later"), 1); eq(t.stats.gold.later, 6); eq(T.Known(t, "gold.later"), 1); eq(t.sessions, 5)
end)

-- Unknown is not zero
test("a total tells how much of a counter is known, archived or not", function()
    for _, cap in ipairs({ 1, 2, 3, 10 }) do
        local ns, T = fresh(cap)
        close(ns, session(ns, { played = 100, deaths = false, lootValue = false, repairs = false, away = false, loot = 1000 }))
        close(ns, session(ns, { played = 200, deaths = 3, lootValue = 40, repairs = 5, away = 50, loot = 7 }))
        close(ns, session(ns, { played = 400, deaths = 0, lootValue = false, repairs = 2, away = false }))
        local t = T.ForCharacter(ns.char)
        eq(t.sessions, 3); eq(t.active, 650)
        eq(t.stats.deaths, 3); local n, active = T.Known(t, "deaths"); eq(n, 2); eq(active, 550)
        eq(t.stats.gold.repairs, 7); eq(T.Known(t, "gold.repairs"), 2)
        eq(t.stats.lootValue, 40); n, active = T.Known(t, "lootValue"); eq(n, 1); eq(active, 150)
        eq(t.farmValue, 47, "coin of sessions without a loot value stays out"); eq(T.Known(t, "farmValue"), 1)
        eq(t.away, 50); eq(T.Known(t, "away"), 1)
        eq(T.Known(t, "xp.kill"), 3); eq(T.Known(t, "no such counter"), 0)
    end
end)

test("a counter no session recorded stays unknown", function()
    for _, cap in ipairs({ 0, 10 }) do
        local ns, T = fresh(cap)
        for _ = 1, 2 do close(ns, session(ns, { deaths = false, lootValue = false, repairs = false, away = false })) end
        local t = T.ForCharacter(ns.char)
        eq(t.sessions, 2); eq(t.stats.deaths, nil); eq(t.stats.lootValue, nil); eq(t.stats.gold.repairs, nil)
        eq(t.away, nil); eq(t.farmValue, nil); eq(T.Known(t, "deaths"), 0); eq(t.stats.kills, 0)
    end
end)

-- Ranges
test("a range covers kept sessions, archived ones or both, ends included", function()
    local ns, T = fresh(3)
    for i = 6, 1, -1 do close(ns, session(ns, { ago = i, xp = 10 ^ (i - 1) })) end -- 6 to 4 days ago are archived
    local function xp(from, to)
        local t = T.ForCharacter(ns.char, from and key(DAY - from * 86400), to and key(DAY - to * 86400))
        return t.stats.xp.kill, t.sessions
    end
    eq(days(ns.char), 3)
    eq(xp(3, 1), 111); eq(xp(6, 4), 111000); eq(xp(5, 2), 11110); eq(xp(4, 4), 1000); eq(xp(2, 2), 10)
    eq(xp(nil, 5), 110000); eq(xp(2, nil), 11); eq(xp(), 111111); eq(select(2, xp(0, 0)), 0); eq(xp(1, 6), 0)
end)

test("a day split between kept and archived sessions adds up", function()
    local ns, T = fresh(2)
    for i = 1, 5 do close(ns, session(ns, { xp = i, jumps = 9, jumpStreak = i == 2 and 8 or 1 })) end
    local t = T.ForCharacter(ns.char, key(DAY), key(DAY))
    eq(t.sessions, 5); eq(t.stats.xp.kill, 15); eq(t.stats.jumpStreak, 8); eq(t.stats.jumps, 45)
end)

test("the running session counts only when asked for", function()
    local ns, T = fresh()
    ns:Fire("XP", "kill", 50); Tick(60)
    eq(T.ForCharacter(ns.char).sessions, 0)
    local t = T.ForCharacter(ns.char, nil, nil, true)
    eq(t.sessions, 1); eq(t.stats.xp.kill, 50); eq(t.played, 60)
    eq(T.ForCharacter(ns.char, "2000-01-01", "2000-01-02", true).sessions, 0)
end)

test("characters add up, without changing the parts", function()
    local ns, T = fresh(1)
    close(ns, session(ns, { xp = 5, deaths = false, rep = { [59] = 10 }, jumps = 5, jumpStreak = 4 })); close(ns, session(ns, { xp = 6, deaths = 1 }))
    local other = { sessions = { session(ns, { xp = 100, deaths = 2, rep = { [59] = -3, [70] = 1 }, jumps = 3, jumpStreak = 3, mail = 77 }) } }
    local a, b = T.ForCharacter(ns.char), T.ForCharacter(other)
    local t = T.Combine({ a, b })
    eq(t.sessions, 3); eq(t.stats.xp.kill, 111); eq(t.stats.deaths, 3); eq(T.Known(t, "deaths"), 2); eq(t.stats.jumpStreak, 4)
    eq(t.stats.rep[59].net, 7); eq(t.stats.rep[70].net, 1); eq(t.stats.gold.mail, 77)
    eq(a.stats.xp.kill, 11); eq(a.stats.rep[59].net, 10); eq(b.stats.xp.kill, 100); eq(T.Known(a, "deaths"), 1)
    eq(T.Combine({}).sessions, 0); eq(T.Combine({ t, T.ForCharacter(nil) }).stats.xp.kill, 111)
end)

test("reading totals changes no saved record", function()
    local ns, T = fresh(1)
    for i = 1, 3 do close(ns, session(ns, { xp = i, rep = { [59] = i } })) end
    local function dump(v)
        if type(v) ~= "table" then return tostring(v) end
        local keys, out = {}, {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        for i, k in ipairs(keys) do out[i] = tostring(k) .. "=" .. dump(v[k]) end
        return "{" .. table.concat(out, ",") .. "}"
    end
    local before = dump(ns.char)
    local t = T.ForCharacter(ns.char); T.Combine({ t, t })
    t.stats.rep[59].net = 1000; t.stats.xp.kill = 1000
    eq(dump(ns.char), before)
end)

-- Dates
test("a session past midnight counts on the day it started, across a clock change too", function()
    local ns, T = fresh(0)
    local change = os.time({ year = 2026, month = 11, day = 1, hour = 6 }) -- any moment will do
    local real = _G.date
    -- Clocks go back an hour at `change`: UTC-4 before, UTC-5 after.
    _G.date = function(fmt, t) return os.date("!" .. fmt, t - (t < change and 4 or 5) * 3600) end
    local midnight = change - (change - 4 * 3600) % 86400 -- the start of that day in UTC-4
    local function at(start, xp)
        local s = session(ns, { xp = xp, played = 7200 }); s.start, s.stop = start, start + 7200; close(ns, s)
    end
    at(midnight - 1800, 1); at(midnight + 60, 10); at(midnight + 86400 + 1800, 100); at(midnight + 86400 + 5400, 1000)
    local today, before, after = date("%Y-%m-%d", midnight), date("%Y-%m-%d", midnight - 60), date("%Y-%m-%d", midnight + 2 * 86400 - 3600)
    local function xp(d) return T.ForCharacter(ns.char, d, d).stats.xp.kill end
    eq(xp(before), 1); eq(xp(today), 110, "the day is 25 hours long"); eq(xp(after), 1000)
    _G.date = real
end)

test("a session without a start counts on the day it ended, or only without a range", function()
    for _, cap in ipairs({ 0, 5 }) do
        local ns, T = fresh(cap)
        local a, b = session(ns, { xp = 1 }), session(ns, { xp = 10 })
        a.start = nil; close(ns, a)
        close(ns, b); b.start, b.stop = nil, nil
        if cap == 0 then
            ns.char.archive = nil; ns.char.sessions = { b, a }; ns.Totals.Trim(ns.char, 0)
        end
        eq(T.ForCharacter(ns.char, key(DAY), key(DAY)).stats.xp.kill, 1)
        eq(T.ForCharacter(ns.char, "0000-00-00").stats.xp.kill, 1); eq(T.ForCharacter(ns.char, nil, "9999-99-99").stats.xp.kill, 1)
        eq(T.ForCharacter(ns.char).stats.xp.kill, 11)
    end
end)

---------------------------------------------------------------------------
-- Places
local function summary(ns, run)
    local D = ns.HistoryData
    local entries = D.Entries(ns.char, true)
    for _, e in ipairs(entries) do
        if e.record == run then return D.PlaceSummary(entries, e), D.RunPage(entries, e), entries, e end
    end
end

test("an archived best time still beats a kept one", function()
    local ns = fresh(1)
    close(ns, session(ns, { runs = { deadmines(ns, 20), deadmines(ns, 5, true) } }))
    close(ns, session(ns, { runs = { deadmines(ns, 40) } }))
    local kept = deadmines(ns, 30)
    close(ns, session(ns, { runs = { kept } }))
    local s, page, entries, e = summary(ns, kept)
    eq(s.runs, 4); eq(s.timed, 3); eq(s.best, 1200); eq(s.average, 1800)
    local figure = {}
    for _, row in ipairs(page) do if row.value then figure[row.text] = row.value end end
    eq(figure["Runs"], "4"); eq(figure["Best time"], "20:00")
    eq(figure["Against your average"], "same") -- archived runs are in the average too
    -- The chart and "your usual" stay on kept sessions.
    eq(#ns.HistoryData.Peers(entries, e, { tab = "xp" }), 0); eq(#entries, 2)
end)

test("archived runs match like kept ones: by map, name and wing", function()
    local ns = fresh(1)
    local german, nameless, other, wing = deadmines(ns, 10), deadmines(ns, 11), deadmines(ns, 1), deadmines(ns, 2)
    german.name = "Die Todesminen"; nameless.name, nameless.bosses = " deadmines ", nil
    other.bosses.map = 34; wing.bosses.kills[1].wing = "Armory"
    local kept = deadmines(ns, 30)
    local all = { german, nameless, other, wing, kept }
    ns.char.sessions = { session(ns, { runs = all }) }
    local want = {}
    for i, run in ipairs(all) do want[i] = summary(ns, run) end
    -- Every run archived except the one looked at.
    for i, run in ipairs(all) do
        local rest = {}
        for j, x in ipairs(all) do if j ~= i then rest[#rest + 1] = x end end
        ns.char.archive, ns.char.sessions = nil, { session(ns, { runs = { run } }), session(ns, { runs = rest }) }
        ns.Totals.Trim(ns.char, 1)
        local got = summary(ns, run)
        for _, k in ipairs({ "name", "runs", "timed", "best", "average" }) do eq(got[k], want[i][k], "run " .. i .. " " .. k) end
    end
end)

test("battlegrounds keep their results and match times; a split match counts once", function()
    local ns = fresh(1)
    close(ns, session(ns, { runs = { warsong(ns, 10, "win"), warsong(ns, 5, "split"), warsong(ns, 3, "left"), warsong(ns, 40, "draw") } }))
    close(ns, session(ns, { runs = { warsong(ns, 30, "loss") } }))
    local kept = warsong(ns, 20, "win"); close(ns, session(ns, { runs = { kept } }))
    local s, _, entries, e = summary(ns, kept)
    eq(s.runs, 5); eq(s.wins, 2); eq(s.losses, 1); eq(s.draws, 1); eq(s.timed, 4); eq(s.best, 600); eq(s.average, 1500)
    local rate = ns.HistoryData.WinRates(entries)[1]
    eq(rate.name, "Warsong Gulch"); eq(rate.win, 2); eq(rate.total, 3); eq(e.record, kept)
end)

test("manual runs are counted by name and have no times", function()
    local ns = fresh(1)
    local function farm(name) return { name = name, kind = "manual", start = DAY, stop = DAY + 60, played = 60, stats = ns.Stats.New() } end
    close(ns, session(ns, { runs = { farm("Farm"), farm(" farm "), farm("Fishing") } }))
    local kept = farm("FARM"); close(ns, session(ns, { runs = { kept } }))
    local s = summary(ns, kept); eq(s.runs, 3); eq(s.timed, 0); eq(s.best, nil)
end)

---------------------------------------------------------------------------
-- Saved data
test("a deleted session is not archived, and deleting leaves the archive alone", function()
    local ns, T = fresh(2)
    for i = 1, 3 do close(ns, session(ns, { ago = 3 - i, xp = 10 ^ (i - 1) })) end
    ns.History:DeleteRecord(ns.char.sessions[1])
    eq(#ns.char.sessions, 1); eq(T.ForCharacter(ns.char).stats.xp.kill, 11)
    for _, e in ipairs(ns.HistoryData.Entries(ns.char, true)) do ok(e.record ~= ns.char.archive) end
    ns.History:DeleteRecord(ns.char.archive); ns.History:DeleteRecord(ns.char.sessions[1])
    eq(#ns.char.sessions, 0); eq(T.ForCharacter(ns.char).stats.xp.kill, 1)
end)

test("the archive survives a reload and grows by days, not sessions", function()
    local ns = fresh(1)
    for i = 1, 50 do close(ns, session(ns, { ago = i % 2, xp = 1, runs = { deadmines(ns, 20) } })) end
    ns = relog(0)
    eq(ns.Totals.ForCharacter(ns.char).stats.xp.kill, 50); eq(days(ns.char), 2); eq(ns.db.version, 2)
    local n = 0
    for _, place in pairs(ns.char.archive.places) do n = n + 1; eq(place.runs, 49) end
    eq(n, 1)
end)

test("an older version's session without a newer counter makes that counter partly known", function()
    local ns, T = fresh(0)
    local s = session(ns, {}); s.stats.later = 5; close(ns, s)
    close(ns, session(ns, {}))
    eq(T.Known(T.ForCharacter(ns.char), "later"), 1)
end)

test("a damaged archive is repaired on load, and what is whole is kept", function()
    local good = { sessions = 2, played = 900, active = 800, counts = { ["xp.kill"] = 7, deaths = 1 }, missing = { deaths = { sessions = 1, active = 300 } },
        rep = { [59] = { name = "Argent Dawn", net = 5 } } }
    local ns = boot(function()
        _G.TacoSeshDB = { version = 2, characters = {
            ["Vann-Stormrage"] = { class = "MAGE", level = 20, sessions = {}, archive = {
                days = { ["2026-01-02"] = good, ["2026-01-03"] = 5, [7] = good, junk = good,
                    ["2026-01-04"] = { sessions = "x", played = {}, active = 1e9, counts = { ["xp.kill"] = "7", ["gold.loot"] = 0 / 0, kills = 3 },
                        missing = { kills = 9, deaths = { sessions = -4 } }, rep = { a = 1, [5] = 3, [6] = { net = 2 } } },
                    ["2026-01-05"] = {} },
                places = { a = 1, ["manual||farm|"] = { kind = "manual", name = "Farm", runs = "x", timed = 4, best = "q" },
                    ["dungeon|36|deadmines|"] = { kind = "dungeon", name = "Deadmines", map = 36, runs = 3, timed = 1, time = 600, best = 600 } } } },
            A = { archive = 5 }, B = { archive = {} }, C = { archive = { days = 3, places = "x" } }, D = 9,
            E = { sessions = 4, archive = { days = { ["2026-01-02"] = good } } } } }
    end)
    local T = ns.Totals
    local t = T.ForCharacter(ns.char, "2026-01-02", "2026-01-02")
    eq(t.sessions, 2); eq(t.stats.xp.kill, 7); eq(T.Known(t, "deaths"), 1); eq(select(2, T.Known(t, "deaths")), 500)
    eq(t.stats.rep[59].name, "Argent Dawn")
    t = T.ForCharacter(ns.char, "2026-01-04", "2026-01-04")
    eq(t.sessions, 1); eq(t.played, 0); eq(t.active, 0); eq(t.stats.kills, 3); eq(T.Known(t, "kills"), 0, "not known to be whole")
    eq(T.Known(t, "gold.loot"), 0); eq(t.stats.rep[6].name, "Faction 6"); eq(t.stats.rep[5], nil)
    for _, char in pairs(ns.db.characters) do T.ForCharacter(char, nil, nil, true) end
    eq(T.ForCharacter(ns.db.characters.E).sessions, 2)
    ns.char.sessions = {}
    local run = deadmines(ns, 20); ns.char.sessions[1] = session(ns, { runs = { run } })
    local s = summary(ns, run); eq(s.runs, 4); eq(s.best, 600); eq(s.average, 900)
    ns.Session.HISTORY_CAP = 0; close(ns, session(ns, { runs = { deadmines(ns, 10) } }))
    eq(#ns.char.sessions, 0); eq(T.ForCharacter(ns.char, key(DAY), key(DAY)).sessions, 2)
end)

test("damaged sessions can be archived without an error or a loss of the good parts", function()
    local ns, T = fresh(0)
    local stats = ns.Stats.New(); stats.xp.kill, stats.honor, stats.rep = 5, "x", { a = 1, [3] = 4, [4] = { net = 2 } }; stats.gold = 3
    ns.char.sessions = { 5, "x", false, {}, { stats = 3, runs = 4, start = "x" }, { start = 1e300, played = 0 / 0, away = "x" },
        { start = DAY, played = 60, stats = stats, runs = { 1, {}, { stats = {} }, { stats = {}, kind = {}, name = {}, played = "x" },
            { stats = {}, kind = "dungeon", stop = 5, played = 5, bosses = { map = 36, kills = 4 } }, { stats = {}, kind = "raid", bosses = 5 } } } }
    T.Trim(ns.char, 0)
    eq(#ns.char.sessions, 0)
    local t = T.ForCharacter(ns.char)
    eq(t.sessions, 4); eq(t.stats.xp.kill, 5); eq(t.stats.honor, 0); eq(T.Known(t, "honor"), 0); eq(t.stats.rep[4].net, 2)
    eq(T.ForCharacter(ns.char, key(DAY), key(DAY)).played, 60)
    eq(ns.Stats.NetGold(t.stats), 0)
end)

test("a session leaves the history at the moment it is in the archive, never one without the other", function()
    local ns, T = fresh(1)
    for i = 1, 3 do close(ns, session(ns, { xp = i, runs = { deadmines(ns, 20) } })) end
    local function state()
        local place = select(2, next(ns.char.archive.places))
        return #ns.char.sessions .. " " .. T.ForCharacter(ns.char).stats.xp.kill .. " " .. place.runs
    end
    eq(state(), "1 6 2")
    ns.char.sessions[2] = session(ns, { xp = 100, runs = { deadmines(ns, 20) } })
    local real = ns.HistoryData.Finished
    ns.HistoryData.Finished = function() error("stop here") end
    eq(pcall(T.Trim, ns.char, 1), false)
    eq(state(), "2 106 2", "an error half way leaves everything as it was")
    ns.HistoryData.Finished = real
    T.Trim(ns.char, 1); eq(state(), "1 106 3")
end)

test("a table where a number belongs is unknown, and stops neither closing nor reading", function()
    local ns, T = fresh(1)
    for _, damage in ipairs({ function(s) s.gold.loot = { x = 1 } end, function(s) s.gold.quest = { [""] = 1, [".."] = 1 } end,
        function(s) s.xp.kill = { x = 1 } end, function(s) s.kills = { x = { y = 2 } } end, function(s) s.gold = 3 end }) do
        local s = session(ns, { honor = 1 }); damage(s.stats); close(ns, s)
    end
    close(ns, session(ns, { xp = 5, loot = 7 }))
    ns.Session:StartSession(DAY); ns.Session:NewSession(); ok(ns.Session:Current())
    ns = relog(0); T = ns.Totals
    local t = T.ForCharacter(ns.char)
    eq(t.stats.honor, 5); eq(ns.Stats.TotalXP(t.stats), 5); eq(ns.Stats.NetGold(t.stats), 7); eq(t.stats.kills, 0)
    eq(T.Known(t, "xp.kill"), t.sessions - 1); eq(T.Known(t, "gold.loot"), t.sessions - 2)
end)

test("an archive saved with a path that can't be is repaired", function()
    local ns = boot(function()
        _G.TacoSeshDB = { version = 2, characters = { A = { archive = { days = { ["2026-01-02"] = { sessions = 1, played = 60, active = 60,
            counts = { ["xp.kill.x"] = 1, ["xp.kill."] = 1, [""] = 1, gold = 4, ["kills.x"] = 2, ["xp.quest"] = 3 } } } } } } }
    end)
    local t = ns.Totals.ForCharacter(ns.db.characters.A)
    eq(ns.Stats.TotalXP(t.stats), 3); eq(ns.Stats.NetGold(t.stats), 0); eq(t.stats.kills, 0)
end)

test("another character's last session, open until it logs in again, always counts", function()
    local ns, T = fresh()
    local alt = { sessions = { session(ns, { xp = 1 }) }, current = session(ns, { xp = 10 }) }
    eq(T.ForCharacter(alt).stats.xp.kill, 11); eq(T.ForCharacter(alt, nil, nil, true).stats.xp.kill, 11)
end)
