-- HistoryData: the numbers and wording behind the history window. No frames involved.
local DAY = 1796000000

-- A record. `f` sets minutes, days ago, levels and any stats.
local function rec(ns, f)
    local st = ns.Stats.New()
    local r = { start = DAY - (f.ago or 0) * 86400, played = (f.min or 60) * 60, stats = st, runs = f.runs or {},
        startLevel = f.l1 or 60, endLevel = f.l2 or f.l1 or 60, name = f.name, kind = f.kind }
    r.stop = not f.open and r.start + r.played or nil
    for _, k in ipairs({ "bosses", "mapID", "result", "partial", "matchStart" }) do r[k] = f[k] end
    for k, v in pairs(f.xp or {}) do st.xp[k] = v end
    for k, v in pairs(f.gold or {}) do st.gold[k] = v end
    for id, net in pairs(f.rep or {}) do st.rep[id] = { name = "Faction " .. id, net = net } end
    for _, k in ipairs({ "honor", "honorKills", "killingBlows", "rankPoints", "kills" }) do st[k] = f[k] or 0 end
    st.loot.count = f.loot or 0
    st.loot.notable = f.notable or {}
    return r
end

local function plain(s)
    return s and (s:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) or nil
end

-- Newest first. The first one is the session being played when `current` is set.
local function world(list, current)
    local ns = boot()
    local recs = {}
    for i, f in ipairs(list) do
        for j, run in ipairs(f.runs or {}) do f.runs[j] = rec(ns, run) end
        recs[i] = rec(ns, f)
    end
    local char = { sessions = recs }
    if current then char.current = table.remove(recs, 1) end
    ns.HistoryData.S = ns.HistorySubject
    return ns.HistoryData, ns.HistoryData.Entries(char, true), ns
end

local function q(tab, opts)
    local t = { tab = tab, perHour = true, scope = "sessions" }
    for k, v in pairs(opts or {}) do t[k] = v end
    return t
end

-- An entry as the subject of the window (HistorySubject.lua), on its own: without a view.
local function sub(D, e) return D.S.Of(nil, e) end
local function record(D, e, query, peers) return D.S.Record(sub(D, e), query, peers) end
local function breakdown(D, e, query, cap) return D.S.Breakdown(sub(D, e), query, cap) end

local function near(a, b) ok(a and math.abs(a - b) < 0.001, tostring(a) .. " is not " .. tostring(b)) end

local function rows(D, e, query, cap)
    local out = {}
    for i, row in ipairs(breakdown(D, e, query, cap)) do
        local parts = {}
        for _, k in ipairs({ "text", "share", "value", "rate" }) do
            if row[k] and row[k] ~= "" then parts[#parts + 1] = plain(row[k]) end
        end
        out[i] = table.concat(parts, " | ")
    end
    return table.concat(out, "\n")
end

---------------------------------------------------------------------------
test("entries: current session first, each session followed by its runs", function()
    local D, e = world({ { runs = { { name = "A", kind = "dungeon" }, { name = "B", kind = "raid" } } }, { ago = 1 } }, true)
    eq(#e, 4); eq(e[1].current, true); eq(e[2].record.name, "A"); eq(e[2].kind, "run"); eq(e[2].session, e[1].session)
    eq(e[3].record.name, "B"); eq(e[4].kind, "session"); eq(e[4].current, false)
    eq(#D.Entries(nil), 0); eq(#D.Entries({}), 0)
end)

test("amounts: gold earned leaves out mail, other and spending; reputation is one faction's", function()
    local D, e = world({ { xp = { kill = 5, quest = 6, other = 7 }, honor = 8, loot = 9, rep = { [1] = 10, [2] = -20 },
        gold = { loot = 1, vendor = 2, quest = 3, mail = 1000, other = 500, spent = 9000 } } })
    local st = e[1].record.stats
    eq(D.Amount(st, "xp"), 18); eq(D.Amount(st, "honor"), 8); eq(D.Amount(st, "gold"), 6); eq(D.Amount(st, "loot"), 9)
    eq(D.Amount(st, "rep", 1), 10); eq(D.Amount(st, "rep", 2), -20); eq(D.Amount(st, "rep", 3), 0); eq(D.Amount(st, "rep"), 0)
end)

-- Rule 1
test("only records with the stat get a bar, newest first", function()
    local D, e = world({ { honor = 5 }, { ago = 1 }, { ago = 2, honor = 7 } })
    local bars, total, earned = D.Pool(e, q("honor"))
    eq(#bars, 2); eq(total, 3); eq(earned, 2); eq(bars[1].record.stats.honor, 5); eq(bars[2].record.stats.honor, 7)
    eq(D.EarnedNote(q("honor"), total, earned), "2 of 3 earned honor"); eq(D.EarnedNote(q("honor"), 3, 3), nil)
    eq(D.EarnedNote(q("honor"), 3, 0), nil)
    eq(D.EarnedNote(q("xp"), 3, 1), "1 of 3 earned XP"); eq(D.EarnedNote(q("gold"), 3, 1), "1 of 3 earned gold")
    eq(D.EarnedNote(q("rep", { faction = 1 }), 3, 1), "1 of 3 earned this rep"); eq(D.EarnedNote(q("loot"), 3, 1), "1 of 3 earned loot")
end)

test("the runs pool mixes every kind, newest first", function()
    local D, e = world({ { runs = { { name = "A", kind = "dungeon", honor = 1 }, { name = "B", kind = "battleground", honor = 1 } } },
        { ago = 1, runs = { { name = "C", kind = "manual", honor = 1 }, { name = "D", kind = "raid" } } } })
    local bars, total, earned = D.Pool(e, q("honor", { scope = "runs" }))
    eq(total, 4); eq(earned, 3)
    eq(bars[1].record.name .. bars[2].record.name .. bars[3].record.name, "BAC")
end)

test("an empty chart says why", function()
    local D = world({})
    eq(D.EmptyChart(q("honor", { scope = "runs" }), 5, 0), "None of your 5 runs earned honor")
    eq(D.EmptyChart(q("honor", { scope = "runs" }), 0, 0), "No dungeon or battleground runs yet")
    eq(D.EmptyChart(q("rep"), 4, 0), "None of your 4 sessions earned reputation")
    eq(D.EmptyChart(q("honor"), 1, 0), "Your only session hasn't earned honor")
    eq(D.EmptyChart(q("honor"), 3, 1), "Less than a minute of active play, too soon for a rate")
end)

test("the chart opens around the selected record, or its date", function()
    local list = {}
    for i = 1, 40 do list[i] = { ago = i, honor = i % 10 == 0 and 0 or 5 } end
    local D, e = world(list)
    local bars = D.Pool(e, q("honor")) -- 36 of them
    eq(D.FirstOffset(bars, e[1]), 0); eq(D.FirstOffset(bars, e[9]), 0)
    eq(D.FirstOffset(bars, e[25]), 18) -- bar 23, four newer ones beside it
    eq(D.FirstOffset(bars, e[20]), 14) -- no bar of its own: the next older one is bar 19
    eq(D.FirstOffset(bars, e[40]), 20) -- nothing older: the oldest page
    eq(D.FirstOffset(bars, nil), 0); eq(D.FirstOffset({}, e[1]), 0)
end)

-- Rule 2
test("the runs toggle picks the session's first run with the stat, else the newest one", function()
    local D, e = world({ {}, { ago = 1, runs = { { name = "A", kind = "dungeon" }, { name = "B", kind = "dungeon", honor = 3 },
        { name = "C", kind = "dungeon", honor = 3 } } }, { ago = 2, runs = { { name = "D", kind = "raid", xp = { kill = 1 } } } } })
    eq(D.PickRun(e, e[2], q("honor")).record.name, "B") -- in this session
    eq(D.PickRun(e, e[1], q("honor")).record.name, "C") -- newest with it
    eq(D.PickRun(e, e[1], q("xp")).record.name, "D")
    eq(D.PickRun(e, e[1], q("loot")).record.name, "C") -- newest of all
    D, e = world({ {} }); eq(D.PickRun(e, e[1], q("honor")), nil)
end)

-- Rule 3
test("usual per hour is total amount over total time; in total it is the plain mean", function()
    local D, e = world({ { honor = 900, min = 60 }, { ago = 1, honor = 300, min = 180 }, { ago = 2, min = 600 } })
    local u, n = D.Usual(D.Peers(e, e[1], q("honor")), q("honor"))
    eq(u, 300); eq(n, 2)
    local t = q("honor", { perHour = false })
    eq(D.Usual(D.Peers(e, e[1], t), t), 600)
end)

test("the percentage uses the same usual as the line", function()
    local D, e = world({ { honor = 900, min = 60 }, { ago = 1, honor = 300, min = 180 } })
    local p = D.Peers(e, e[1], q("honor"))
    eq(D.Compare(e[1], q("honor"), p), "|cff1eff00200% above usual|r")
    eq(D.Compare(e[2], q("honor"), p), "|cffff7f7f67% below usual|r")
    local t = q("honor", { perHour = false }); eq(plain(D.Compare(e[1], t, p)), "50% above usual")
    D, e = world({ { honor = 60 }, { honor = 60, ago = 1 } })
    eq(plain(D.Compare(e[1], q("honor"), D.Peers(e, e[1], q("honor")))), "Right at your usual")
end)

test("the first one recorded has no usual", function()
    local D, e = world({ { honor = 60 }, { ago = 1 } }); local p = D.Peers(e, e[1], q("honor"))
    eq(D.Usual(p, q("honor")), nil); eq(plain(D.Compare(e[1], q("honor"), p)), "The only session with honor"); eq(D.Rank(e[1], q("honor"), p), nil)
end)

test("runs compare with runs of the same kind and place only", function()
    local D, e = world({ { honor = 5000, runs = { { name = "AV", kind = "battleground", honor = 100 },
        { name = "BRD", kind = "dungeon", honor = 900 }, { name = "AV", kind = "battleground", honor = 300 } } } })
    local u, n = D.Usual(D.Peers(e, e[2], q("honor")), q("honor")); eq(u, 200); eq(n, 2)
    eq(#D.Peers(e, e[3], q("honor")), 1); eq(#D.Peers(e, e[1], q("honor")), 1)
end)

test("hovering usual explains it", function()
    local D, e = world({ { honor = 445 }, { ago = 1, honor = 445 } })
    local p = D.Peers(e, e[1], q("honor"))
    eq(table.concat(D.UsualLines(e[1], q("honor"), p), " "), "Your usual: 445 an hour. The average of the 2 sessions that earned honor."
        .. " Longer ones count for more. The rest don't pull it down.")
    local t = table.concat(D.UsualLines(e[1], q("honor", { perHour = false }), p), " ")
    ok(t:find("Your usual: 445. The average", 1, true), t); ok(not t:find("Longer"))
end)

-- Rule 4
test("records under 10 minutes don't set the scale, except when alone", function()
    local D, e = world({ { honor = 400, min = 6 }, { ago = 1, honor = 800 }, { ago = 2, honor = 100 } })
    local lo, hi = D.Scale(D.Pool(e, q("honor")), q("honor")); eq(lo, 0); eq(hi, 800)
    eq(D.IsShort(e[1], q("honor")), true); eq(D.IsShort(e[1], q("honor", { perHour = false })), false); eq(D.IsShort(e[2], q("honor")), false)
    lo, hi = D.Scale({ e[1] }, q("honor")); near(hi, 4000)
    local t = q("honor", { perHour = false }); lo, hi = D.Scale({ e[1] }, t); eq(hi, 400)
end)

test("ten minutes exactly is long enough", function()
    local D, e = world({ { honor = 400, min = 10 } }); eq(D.IsShort(e[1], q("honor")), false)
end)

test("short records say so, but count in the usual", function()
    local D, e = world({ { honor = 400, min = 6 }, { ago = 1, honor = 400, min = 54 } })
    local p = D.Peers(e, e[1], q("honor")); local u, n = D.Usual(p, q("honor")); near(u, 800); eq(n, 2)
    eq(plain(D.Compare(e[1], q("honor"), p)), "Under 10 minutes, too short to compare"); eq(D.Rank(e[1], q("honor"), p), nil)
    ok(table.concat(D.BarLines(e[1], q("honor")), "\n"):find("Under 10 minutes, so it doesn't set the scale.", 1, true))
    ok(not table.concat(D.BarLines(e[2], q("honor")), "\n"):find("Under 10"))
end)

-- Rule 5
test("rank shows in the better half only, and says when short ones were left out", function()
    local D, e = world({ { honor = 500 }, { ago = 1, honor = 400 }, { ago = 2, honor = 300 }, { ago = 3, honor = 200 }, { ago = 4, honor = 100 } })
    local p = D.Peers(e, e[1], q("honor"))
    eq(D.Rank(e[1], q("honor"), p), "Your best of 5 sessions with honor"); eq(D.Rank(e[2], q("honor"), p), "2nd best of 5 sessions with honor")
    eq(D.Rank(e[3], q("honor"), p), nil)
    D, e = world({ { honor = 500 }, { ago = 1, honor = 400 }, { ago = 2, honor = 400, min = 5 } })
    p = D.Peers(e, e[1], q("honor")); eq(D.Rank(e[1], q("honor"), p), "Your best of 2 sessions with honor, 10 min or longer")
    local t = q("honor", { perHour = false }); eq(D.Rank(e[1], t, p), "Your best of 3 sessions with honor")
    D, e = world({ { honor = 500 }, { ago = 1, honor = 400, min = 5 } })
    eq(D.Rank(e[1], q("honor"), D.Peers(e, e[1], q("honor"))), nil) -- nothing left to rank against
end)

test("rank names the place of a run, and ordinals read right", function()
    for _, kind in ipairs({ "battleground", "dungeon", "raid", "manual" }) do
        local D, e = world({ { runs = { { name = "A", kind = kind, rep = { [1] = 9 } }, { name = "A", kind = kind, rep = { [1] = 5 } } } } })
        local query = q("rep", { faction = 1, scope = "runs" })
        eq(D.Rank(e[2], query, D.Peers(e, e[2], query)), "Your best of 2 A runs with this rep")
    end
    local D = world({})
    for n, text in pairs({ [1] = "1st", [2] = "2nd", [3] = "3rd", [4] = "4th", [11] = "11th", [12] = "12th", [13] = "13th",
        [21] = "21st", [102] = "102nd", [111] = "111th" }) do eq(D.Ordinal(n), text) end
end)

-- Rule 6
test("under a minute there is no rate, bar, comparison weight or rank", function()
    local D, e = world({ { honor = 50, min = 0.5 }, { ago = 1, honor = 100 }, { ago = 2, honor = 300 } })
    local bars, total, earned = D.Pool(e, q("honor")); eq(#bars, 2); eq(total, 3); eq(earned, 3)
    eq(D.Value(e[1], q("honor")), nil)
    local p = D.Peers(e, e[1], q("honor")); local u, n = D.Usual(p, q("honor")); eq(u, 200); eq(n, 2)
    local r = record(D, e[1], q("honor"), p); eq(r.number, "—"); eq(plain(r.amount), "+50 in total")
    local t = q("honor", { perHour = false }); bars = D.Pool(e, t); eq(#bars, 3); eq(D.Value(e[1], t), 50)
end)

-- Rule 7
test("the big number follows per hour or total, and the second line shows the other", function()
    local D, e = world({ { honor = 2310, min = 171 } }); local p = D.Peers(e, e[1], q("honor"))
    local r = record(D, e[1], q("honor"), p); eq(r.number, "811"); eq(r.unit, "honor / hr"); eq(plain(r.amount), "+2,310 in total")
    r = record(D, e[1], q("honor", { perHour = false }), p); eq(r.number, "2,310"); eq(r.unit, "honor"); eq(plain(r.amount), "811/hr")
end)

test("gold says earned and shows net when it differs", function()
    local D, e = world({ { gold = { vendor = 70000, spent = 350900 } }, { ago = 1, gold = { loot = 500 } } })
    local r = record(D, e[1], q("gold"), D.Peers(e, e[1], q("gold")))
    eq(r.unit, "earned / hr"); ok(r.number:find("^7|T")); eq(plain(r.amount), "+7 earned"); eq(plain(r.net), "-28 9 net, with mail and spending")
    eq(record(D, e[2], q("gold"), {}).net, nil)
end)

test("the reputation record names its faction", function()
    local D, e = world({ { rep = { [1] = -25, [2] = 90 } } })
    local r = record(D, e[1], q("rep", { faction = 2 }), {}); eq(plain(r.amount), "+90 Faction 2")
    r = record(D, e[1], q("rep", { faction = 1 }), {}); eq(r.number, "|cffff7f7f-25|r"); eq(plain(r.amount), "-25 Faction 1")
end)

test("a record without the stat shows no number", function()
    local D, e = world({ { l1 = 59, l2 = 60, min = 171 } }, true); local r = record(D, e[1], q("honor"), {})
    eq(r.number, nil); eq(r.amount, nil); eq(#r.lines, 0); eq(r.none, "No honor in this session.")
    ok(plain(r.first):find("^Playing now, since %d%d:%d%d, level 59 to 60$"), r.first); eq(r.second, "Played 2h 51m"); eq(r.title, "Reached level 60")
end)

test("a run shows its kind and date, and no level", function()
    local D, e = world({ { runs = { { name = "Alterac Valley", kind = "battleground", min = 31 } } } })
    local r = record(D, e[2], q("honor"), {}); eq(r.title, "Alterac Valley"); eq(r.second, "Played 31m")
    ok(r.first:find("^Battleground, %a+, %a+ %d+ %d%d:%d%d$"), r.first)
end)

-- Rule 8
test("the first tab is the first stat the session earned", function()
    local D, e = world({ { xp = { kill = 1 }, honor = 1 }, { honor = 1, gold = { loot = 1 } }, { gold = { loot = 1 }, rep = { [1] = 1 } },
        { rep = { [1] = -1 }, loot = 1, gold = { mail = 5 } }, { loot = 1 }, {} })
    eq(D.FirstTab(e[1]), "xp"); eq(D.FirstTab(e[2]), "honor"); eq(D.FirstTab(e[3]), "gold")
    eq(D.FirstTab(e[4]), "rep"); eq(D.FirstTab(e[5]), "loot"); eq(D.FirstTab(e[6]), "xp"); eq(D.FirstTab(nil), "xp")
end)

-- Rule 9
test("losses stretch the scale below zero and get no percentage", function()
    local D, e = world({ { rep = { [1] = -300 } }, { ago = 1, rep = { [1] = 500 } }, { ago = 2, rep = { [1] = -900 } } })
    local query = q("rep", { faction = 1 }); local lo, hi = D.Scale(D.Pool(e, query), query); eq(lo, -900); eq(hi, 500)
    local p = D.Peers(e, e[1], query); near(D.Usual(p, query), -700 / 3)
    eq(D.Compare(e[1], query, p), nil); eq(D.Compare(e[2], query, p), nil) -- the usual is below zero
    eq(D.Rank(e[1], query, p), nil); eq(D.Rank(e[2], query, p), "Your best of 3 sessions with this rep")
    D, e = world({ { rep = { [1] = -10 } }, { ago = 1, rep = { [1] = 500 } } })
    eq(D.Compare(e[1], query, D.Peers(e, e[1], query)), nil) -- a loss against a gain
    D, e = world({ { rep = { [1] = -10 } } }); lo, hi = D.Scale(D.Pool(e, query), query); eq(lo, -10); eq(hi, 0)
end)

test("a short record on the other side of zero gets some room, but not its own scale", function()
    local query = q("rep", { faction = 1 })
    local function scale(long, short) local D, e = world({ { rep = { [1] = long } }, { ago = 1, min = 5, rep = { [1] = short } } }); return D.Scale(D.Pool(e, query), query) end
    local lo, hi = scale(300, -100); eq(lo, -75); eq(hi, 300)
    lo, hi = scale(-400, 100); eq(lo, -400); eq(hi, 100)
    lo, hi = scale(300, -1); near(lo, -12); eq(hi, 300)
end)

-- Rule 10
test("titles", function()
    local bg, dungeon, raid, manual = { kind = "battleground", name = "AV" }, { kind = "dungeon", name = "D" }, { kind = "raid", name = "R" }, { kind = "manual", name = "M" }
    for _, c in ipairs({
        { { l1 = 59, l2 = 60, runs = { bg } }, "AV" }, { { l1 = 59, l2 = 60, xp = { kill = 5 } }, "Hunting, reached level 60" },
        { { runs = { bg, dungeon } }, "AV + D" }, { { runs = { dungeon } }, "D" }, { { runs = { raid } }, "R" },
        { { runs = { manual }, xp = { quest = 5, kill = 5 } }, "Questing" }, { { runs = { manual, bg } }, "AV" },
        { { xp = { quest = 1, kill = 5 } }, "Hunting" }, { { xp = { other = 5 } }, "Questing" }, { {}, "Level 60" },
    }) do
        local D, e = world({ c[1] }); eq(D.Title(e[1]), c[2])
    end
end)

test("records with missing fields still work", function()
    local D, e = world({ { honor = 5 } }); local r = e[1].record
    r.stop, r.startLevel, r.endLevel, r.runs, r.start, r.played = nil, nil, nil, nil, nil, nil
    e = D.Entries({ sessions = { r, "junk" } }); eq(#e, 1)
    eq(D.Title(e[1]), "Session"); eq(record(D, e[1], q("honor"), D.Peers(e, e[1], q("honor"))).second, "Played 0s")
    ok(D.BarLines(e[1], q("honor"))); eq(#breakdown(D, e[1], q("honor")) > 0, true); eq(#D.Pool(e, q("honor")), 0)
    r.endLevel = 12; eq(D.Title(e[1]), "Level 12"); eq(record(D, e[1], q("honor"), {}).first, "No date, level 12")
    r.start = 5; eq(r.stop, nil); eq(r.runs, nil) -- looking changes nothing
end)

---------------------------------------------------------------------------
test("experience breakdown: share, amount and rate per source, then mobs killed", function()
    local D, e = world({ { xp = { quest = 7500, kill = 2500 }, kills = 52, min = 120 }, { l1 = 60 }, { l1 = 30 } })
    eq(rows(D, e[1], q("xp"), 60), "Where it came from | 10,000\nQuests | 75% | 7,500 | 3.8k/hr\nKills | 25% | 2,500 | 1.2k/hr\nAlso\nMobs killed | 52 | 26/hr")
    eq(rows(D, e[2], q("xp"), 60), "No experience in this session. You were already level 60.")
    eq(rows(D, e[3], q("xp"), 60), "No experience in this session.")
end)

test("honor breakdown: killing blows and Rank Points only above zero", function()
    local D, e = world({ { honor = 5, honorKills = 148 }, { killingBlows = 21 }, { rankPoints = 150 }, {} })
    eq(rows(D, e[1], q("honor")), "Player kills\nHonorable kills | 148 | 148/hr")
    eq(rows(D, e[2], q("honor")), "Player kills\nHonorable kills | 0 | 0/hr\nKilling blows | 21 | 21/hr")
    eq(rows(D, e[3], q("honor")), "Player kills\nHonorable kills | 0 | 0/hr\nRank Points | 150 | 150/hr")
    eq(rows(D, e[4], q("honor")), "No honor in this session.")
end)

test("gold breakdown: what wasn't counted as earned, and the net", function()
    local D, e = world({ { gold = { vendor = 750000, loot = 250000, mail = 20000, spent = 40000 } }, { gold = { spent = 10000 } }, {} })
    local t = rows(D, e[1], q("gold")); ok(t:find("^Earned | 100\nVendor | 75%% | 75 | 75/hr\nLooted | 25%% | 25 | 25/hr\nNot counted as earned\nMail | 2\nSpent | %-4\nNet | %+98$"), t)
    eq(rows(D, e[2], q("gold")), "No gold earned in this session.\nNot counted as earned\nSpent | -1\nNet | -1")
    eq(rows(D, e[3], q("gold")), "No gold earned in this session.")
end)

test("reputation breakdown: every faction, most changed first, never summed", function()
    local D, e = world({ { rep = { [1] = 100, [2] = -300, [3] = 0 }, runs = { { name = "A", kind = "manual" } } } })
    eq(rows(D, e[1], q("rep", { faction = 1 })), "Factions\nFaction 2 | -300 | -300/hr\nFaction 1 | +100 | 100/hr")
    local r = breakdown(D, e[1], q("rep", { faction = 1 })); eq(r[3].faction, 1); eq(r[3].on, true); eq(r[2].on, false)
    eq(rows(D, e[2], q("rep")), "No reputation in this run.")
end)

test("loot breakdown lists notable items", function()
    local D, e = world({ { loot = 5, notable = { "[Sword]", "[Shield]" } }, { loot = 5 }, {} })
    eq(rows(D, e[1], q("loot")), "Notable items | 2\n[Sword]\n[Shield]"); eq(breakdown(D, e[1], q("loot"))[2].link, "[Sword]")
    eq(rows(D, e[2], q("loot")), "Notable items\nNothing green or better."); eq(rows(D, e[3], q("loot")), "No loot in this session.")
end)

test("bar sources and the chart's short numbers", function()
    local D, e = world({ { xp = { quest = 3, kill = 2 }, gold = { vendor = 5, quest = 6, loot = 7 } } })
    local p = D.Parts(e[1].record.stats, "xp"); eq(p[1].amount, 3); eq(p[2].amount, 2); eq(p[3].amount, 0)
    p = D.Parts(e[1].record.stats, "gold"); eq(p[1].text, "Vendor"); eq(p[2].text, "Quests"); eq(p[3].text, "Looted"); eq(p[3].amount, 7)
    eq(D.Short("gold", 126000), "12g"); eq(D.Short("gold", 4500), "45s"); eq(D.Short("gold", 7), "7c"); eq(D.Short("gold", 0), "0")
    eq(D.Short("honor", 3300), "3.3k"); eq(D.Short("rep", -811), "-811"); eq(D.Short("honor", nil), "—")
end)

test("day labels name the month first, on wide groups and when it changes", function()
    local D = world({})
    local function at(y, m, d, h) return { kind = "session", record = { start = os.time({ year = y, month = m, day = d, hour = h or 12 }) } } end
    local g = D.Days({ at(2026, 11, 29), at(2026, 11, 30), at(2026, 12, 1), at(2026, 12, 2), at(2026, 12, 3, 9), at(2026, 12, 3, 20) })
    eq(#g, 5); eq(g[1].text, "Nov 29"); eq(g[2].text, "30"); eq(g[3].text, "Dec 1"); eq(g[4].text, "2"); eq(g[5].text, "Dec 3"); eq(g[5].count, 2)
end)

test("bar tooltip: name, date and time, length, value", function()
    local D, e = world({ { honor = 2310, min = 171, l1 = 60 } }); local l = D.BarLines(e[1], q("honor"))
    eq(l[1], "Level 60"); ok(l[2]:find("^%a+, %a+ %d+, %d%d:%d%d, 2h 51m$"), l[2]); eq(l[3], "Honor: 811/hr")
    eq(D.BarLines(e[1], q("honor", { perHour = false }))[3], "Honor: 2,310")
end)

test("factions of every session and run, by name", function()
    local D, e = world({ { rep = { [5] = 1, [9] = 0 } }, { rep = { [5] = 2 }, runs = { { name = "A", kind = "raid", rep = { [2] = -4 } } } } })
    local f = D.Factions(e); eq(#f, 2); eq(f[1].id, 2); eq(f[2].name, "Faction 5")
end)

test("characters: no realm or dash in a name, and those with the same name told apart", function()
    local D = world({})
    local function names(characters)
        local out = {}
        for i, c in ipairs(D.Characters(characters)) do out[i] = c.name .. (c.title ~= c.name and "/" .. c.title or "") end
        return table.concat(out, ", ")
    end
    local list = D.Characters({ ["Zed-"] = { class = "MAGE", level = 3, sessions = { {} }, current = {} }, ["Ann-RealmOne"] = { sessions = {} },
        ["Bea-Two"] = { level = 9, sessions = { {} } }, broken = 5 })
    eq(#list, 3); eq(list[1].name, "Ann"); eq(list[2].name, "Bea"); eq(list[3].name, "Zed"); eq(list[3].count, 2)
    eq(list[1].info, "no sessions"); eq(list[2].info, "Level 9, 1 session"); eq(list[3].info, "Level 3, 2 sessions"); eq(list[3].class, "MAGE")
    local function ann(class, level, surname) return { name = "Ann", surname = surname, class = class, level = level } end
    eq(names({ a = ann("MAGE", 5, "Oak"), b = ann("MAGE", 5, "Elm"), ["Ann-X"] = {} }), "Ann, Ann Elm, Ann Oak")
    eq(names({ a = ann("MAGE", 5, "Oak"), b = ann("ROGUE", 5, "Oak") }), "Ann Oak (Mage), Ann Oak (Rogue)")
    eq(names({ a = ann("MAGE", 5), b = ann("MAGE", 9) }), "Ann (level 5)/Ann, Ann (level 9)/Ann")
    eq(names({ a = ann("MAGE", 5), b = ann("MAGE", 9), c = ann("ROGUE", 9) }), "Ann (level 5 Mage)/Ann (Mage), Ann (level 9 Mage)/Ann (Mage), Ann (level 9 Rogue)/Ann (Rogue)")
    eq(names({ a = ann("MAGE", 5), b = ann("MAGE", 5) }), "Ann (1), Ann (2)")
    eq(names({ ["Ann-"] = { class = 5, level = {}, name = 7, surname = {} }, ["Ann-B"] = {}, ["Player-9"] = { guid = "Player-9" } }), "Ann (1), Ann (2), Unknown name")
end)

---------------------------------------------------------------------------
-- Runs of the same place

-- A boss kill record: { name, at, wing }; `on` follows the order given.
local function kills(list)
    local out = {}
    for i, k in ipairs(list) do out["k" .. i] = { name = k[1], at = k[2], wing = k[3], on = k.on or k[2] or i } end
    return out
end
local function bosses(map, list, wing, since) return { map = map, wing = wing, since = since or 0, kills = kills(list or {}) } end

local function dungeon(name, map, f)
    f = f or {}
    f.name, f.kind = name, f.kind or "dungeon"
    if map and not f.bosses then f.bosses = bosses(map, f.kills, f.wing, f.since) end
    f.honor = f.honor or 100
    return f
end

-- Runs in the order given, all in one session: e[2] is the first of them.
local function runs(list) return world({ { runs = list } }) end

local function names(D, e, at)
    local out = {}
    for _, x in ipairs(D.Peers(e, e[at], q("honor", { scope = "runs" }))) do out[#out + 1] = x.record.name end
    return table.concat(out, ",")
end

-- Every boss of the Deadmines a clear can't go without.
local VC = { { "Rhahk'Zor", 100 }, { "Sneed", 200 }, { "Gilnid", 300 }, { "Mr. Smite", 400 }, { "Captain Greenskin", 500 },
    { "Edwin VanCleef", 900 } }

test("a run is compared with the same kind and place only", function()
    local D, e = runs({ dungeon("Deadmines", 36), dungeon("Stockade", 34), dungeon("Deadmines", 36),
        dungeon("Deadmines", 36, { kind = "raid" }), dungeon("Die Todesminen", 36) })
    eq(names(D, e, 2), "Deadmines,Deadmines,Die Todesminen") -- the map decides, not the name
    eq(names(D, e, 3), "Stockade")
end)

test("without a map on both sides the name decides", function()
    local D, e = runs({ dungeon("Deadmines"), dungeon("Deadmines", 36), dungeon("Stockade"),
        { name = "Warsong Gulch", kind = "battleground", honor = 1, mapID = 489 },
        { name = "Warsong Gulch", kind = "battleground", honor = 1 },
        { name = "Arathi Basin", kind = "battleground", honor = 1, mapID = 529 } })
    eq(names(D, e, 2), "Deadmines,Deadmines"); eq(names(D, e, 5), "Warsong Gulch,Warsong Gulch"); eq(names(D, e, 7), "Arathi Basin")
end)

test("manual runs match by name, ignoring case and outer spaces", function()
    local D, e = runs({ { name = "Farming", kind = "manual", honor = 1 }, { name = "  farming ", kind = "manual", honor = 1 },
        { name = "Fishing", kind = "manual", honor = 1 }, { kind = "manual", honor = 1 } })
    eq(names(D, e, 2), "Farming,  farming "); eq(#D.Peers(e, e[5], q("honor", { scope = "runs" })), 1)
end)

test("wings are kept apart, and an unknown wing only meets an unknown one", function()
    local function sm(f) return dungeon("Scarlet Monastery", 189, f) end
    local D, e = runs({ sm({ wing = "Armory" }), sm({ wing = "Cathedral" }), sm({ wing = "Armory" }), sm(), sm(),
        sm({ kills = { { "Herod", 300, "Armory" } } }), -- the wing was cleared on leaving, the kill still tells
        sm({ wing = "Library", kills = { { "Herod", nil, "Armory" }, { "Arcanist Doan", 200, "Library" } } }) })
    eq(#D.Peers(e, e[2], q("honor", { scope = "runs" })), 3); eq(#D.Peers(e, e[3], q("honor", { scope = "runs" })), 1)
    eq(#D.Peers(e, e[5], q("honor", { scope = "runs" })), 2); eq(#D.Peers(e, e[8], q("honor", { scope = "runs" })), 1)
    eq(D.PlaceName(e[2]), "Scarlet Monastery (Armory)"); eq(D.PlaceName(e[5]), "Scarlet Monastery (wing unknown)")
    eq(D.PlaceName(e[8]), "Scarlet Monastery (Library)")
end)

test("the comparison names the place, and says when there is nothing to compare with", function()
    local query = q("honor", { scope = "runs" })
    local D, e = runs({ dungeon("Deadmines", 36, { honor = 100 }), dungeon("Stockade", 34, { honor = 900 }),
        dungeon("Deadmines", 36, { honor = 300 }) })
    local p = D.Peers(e, e[4], query)
    eq(plain(D.Compare(e[4], query, p)), "50% above your usual Deadmines"); near(D.Usual(p, query), 200) -- the chart line
    eq(plain(D.Compare(e[2], query, D.Peers(e, e[2], query))), "50% below your usual Deadmines")
    eq(plain(D.Compare(e[3], query, D.Peers(e, e[3], query))), "No other Stockade run with honor yet")
    eq(D.UsualLines(e[4], query, p)[2]:match("2 Deadmines runs that earned honor") ~= nil, true)
    eq(D.Rank(e[4], query, p), "Your best of 2 Deadmines runs with honor")
    D, e = runs({ dungeon("Deadmines", 36), dungeon("Deadmines", 36) })
    eq(plain(D.Compare(e[2], query, D.Peers(e, e[2], query))), "Right at your usual Deadmines")
end)

test("only a finished run has a time", function()
    local function dm(f) f.kills = f.kills or VC; return dungeon("Deadmines", 36, f) end
    local D, e = runs({
        dm({}),
        dm({ kills = { { "Rhahk'Zor", 100 } } }),                        -- left before the last boss
        dm({ kills = { { "Rhahk'Zor" }, { "Sneed", 20 }, { "Gilnid", 30 }, { "Mr. Smite", 40 }, { "Captain Greenskin", 50 },
            { "Edwin VanCleef", 90 } } }),                              -- the first was dead before
        dm({ kills = { { "Edwin VanCleef" } } }),                        -- the last boss was dead before
        dm({ since = 600 }),                                             -- more than one instance
        dm({ open = true }),                                             -- still going
        { name = "Deadmines", kind = "dungeon", honor = 1 },             -- no boss data
        { name = "Farming", kind = "manual" },
    })
    local want = { true, false, false, false, false, false, false, false }
    eq(D.Finished(select(2, runs({ dm({ kills = { { "Edwin VanCleef", 90 } } }) }))[2]), false) -- came for the last boss only
    for i, v in ipairs(want) do eq(D.Finished(e[i + 1]), v, "run " .. i) end
    eq(D.Finished(e[1]), false) -- a session
end)

test("a wing is finished by its own last boss", function()
    local function sm(f) return dungeon("Scarlet Monastery", 189, f) end
    local D, e = runs({ sm({ kills = { { "Herod", 300, "Armory" } } }), sm({ kills = { { "Interrogator Vishas", 60, "Graveyard" } } }),
        sm({ kills = { { "Herod", 300, "Armory" }, { "High Inquisitor Fairbanks", 500, "Cathedral" } } }) })
    eq(D.Finished(e[2]), true); eq(D.Finished(e[3]), false); eq(D.Finished(e[4]), false)
end)

test("a battleground counts as a whole match with a result only", function()
    local function wsg(f)
        f.name, f.kind, f.mapID = "Warsong Gulch", "battleground", 489
        if f.matchStart == nil then f.matchStart = DAY + 90 end
        return f
    end
    local D, e = runs({ wsg({ result = "win" }), wsg({ result = "loss", partial = true }), wsg({ result = "split" }),
        wsg({ result = "left" }), wsg({}), wsg({ result = "win", matchStart = DAY - 600 }),
        wsg({ result = "draw", matchStart = DAY + 90 }), wsg({ result = "win", matchStart = false }) })
    for i, v in ipairs({ true, false, false, false, false, false, true, false }) do eq(D.Finished(e[i + 1]), v, "run " .. i) end
    local r = e[2].record
    r.stop = r.start + r.played + 400 -- offline for part of it
    eq(D.Finished(e[2]), false)
end)

test("the place summary counts every run and times the finished ones", function()
    local D, e = runs({ dungeon("Deadmines", 36, { kills = VC, min = 30 }), dungeon("Deadmines", 36, { kills = VC, min = 20 }),
        dungeon("Deadmines", 36, { min = 3, honor = 0 }), dungeon("Stockade", 34, { min = 1 }) })
    local s = D.PlaceSummary(e, e[2])
    eq(s.name, "Deadmines"); eq(s.runs, 3); eq(s.timed, 2); eq(s.best, 1200); eq(s.average, 1500); eq(s.wins, nil)
    s = D.PlaceSummary(e, e[5]); eq(s.runs, 1); eq(s.timed, 0); eq(s.best, nil); eq(s.average, nil)
    eq(D.PlaceSummary(e, e[1]), nil) -- a session
    local function wsg(r, m) return { name = "Warsong Gulch", kind = "battleground", result = r, min = m, matchStart = DAY + 90 } end
    D, e = runs({ wsg("win", 20), wsg("loss", 10), wsg("left", 2), wsg("win", 30), wsg("split", 5) }) -- split: counted once
    s = D.PlaceSummary(e, e[2]); eq(s.wins, 2); eq(s.losses, 1); eq(s.draws, 0); eq(s.best, 600); eq(s.average, 1200)
end)

test("bosses come in kill order, a kill without a time without one", function()
    local D, e = runs({ dungeon("Deadmines", 36, { kills = { { "Gilnid", 500 }, { "Rhahk'Zor", nil, on = 1 }, { "Sneed", 200 } } }) })
    local list = D.BossKills(e[2])
    eq(#list, 3); eq(list[1].name, "Rhahk'Zor"); eq(list[1].at, nil); eq(list[2].name, "Sneed"); eq(list[2].at, 200)
    eq(list[3].name, "Gilnid")
end)

test("runs without boss data and broken records give nothing", function()
    local D, e = runs({ { name = "Deadmines", kind = "dungeon" }, { kind = "dungeon" },
        { name = "Deadmines", kind = "dungeon", bosses = { kills = { x = "junk", y = { at = 3 } } } },
        { name = "Farming", kind = "manual" }, { kind = "battleground" } })
    for i = 2, 6 do eq(D.BossKills(e[i]), nil, "run " .. i); eq(D.Finished(e[i]), false); ok(D.PlaceSummary(e, e[i])) end
    eq(D.BossKills(e[1]), nil)
    local r = e[2].record; r.played, r.start, r.stop, r.name, r.kind = nil, nil, nil, nil, nil
    eq(D.PlaceName(e[2]), "Run"); ok(D.PlaceSummary(e, e[2]))
end)

local function runPage(D, e, x)
    local out = {}
    for i, row in ipairs(D.RunPage(e, x)) do out[i] = plain(row.text) .. (row.value and (" | " .. plain(row.value)) or "") end
    return table.concat(out, "\n")
end

local function at(min, after) return "Length | " .. min .. (after or "") .. "\nStarted | " .. date("%H:%M", DAY) end

local function warsong(f)
    f.name, f.kind, f.mapID = "Warsong Gulch", "battleground", 489
    f.matchStart = f.matchStart or DAY + 90
    return f
end

test("the run page leads with the match, then every run of the place", function()
    local D, e = runs({ warsong({ result = "win", min = 20, honorKills = 12, killingBlows = 3 }), warsong({ result = "loss", min = 30 }),
        warsong({ result = "left", min = 2 }), warsong({ min = 4 }) })
    e[2].record.stats.deaths = 2
    e[5].record.stats.deaths = nil -- from before deaths and results were recorded
    local place = "All your Warsong Gulch runs\nRuns | 4\nWon / lost | 1 / 1\nWon, lost or drawn: 2 of 4.\nFinished | 2\n"
        .. "Shortest match | 20:00\nAverage match | 25:00"
    eq(runPage(D, e, e[2]), "This match\nResult | Won\n" .. at("20:00", "\nAgainst your average | 5:00 faster")
        .. "\nHonorable kills | 12\nKilling blows | 3\nDeaths | 2\n" .. place)
    eq(runPage(D, e, e[3]), "This match\nResult | Lost\n" .. at("30:00", "\nAgainst your average | 5:00 slower")
        .. "\nDeaths | 0\n" .. place)
    eq(runPage(D, e, e[4]), "This match\nResult | Left early\n" .. at("2:00") .. "\nDeaths | 0\nThis match isn't in the times below.\n" .. place)
    eq(runPage(D, e, e[5]), "This match\n" .. at("4:00") .. "\nThis match isn't in the times below.\n" .. place)
    local rows = D.RunPage(e, e[2])
    eq(rows[2].value, "|cff1eff00Won|r"); eq(rows[4].value, "5:00 faster") -- a longer match isn't bad: no colour
end)

test("a match of average length is the same, a draw says so, and the only finished one has no average to beat", function()
    local D, e = runs({ warsong({ result = "draw", min = 20 }), warsong({ result = "win", min = 20 }) })
    eq(runPage(D, e, e[2]), "This match\nResult | Draw\n" .. at("20:00", "\nAgainst your average | same") .. "\nDeaths | 0\n"
        .. "All your Warsong Gulch runs\nRuns | 2\nWon / lost | 1 / 0\nDrawn | 1\nFinished | 2\nShortest match | 20:00\nAverage match | 20:00")
    D, e = runs({ warsong({ result = "win", min = 20 }), warsong({ result = "left", min = 3 }) })
    ok(not runPage(D, e, e[2]):find("Against", 1, true), runPage(D, e, e[2]))
end)

test("a run still being played says so", function()
    local D, e, ns = world({ { open = true, runs = { warsong({ open = true, min = 5 }), { name = "Farming", kind = "manual", open = true, min = 5 } } } }, true)
    ns.char.current = e[1].session
    eq(runPage(D, e, e[2]), "This match\nResult | In progress\n" .. at("5:00") .. "\nDeaths | 0\nThis match isn't in the times below.\n"
        .. "All your Warsong Gulch runs\nRuns | 1\nWon / lost | 0 / 0\nWon, lost or drawn: 0 of 1.\nShortest match | not recorded")
    eq(runPage(D, e, e[3]), "This run\nResult | In progress\n" .. at("5:00", "\nFarm value | 0") .. "\nDeaths | 0\n"
        .. "All your Farming runs\nRuns | 1\nA manual run doesn't tell if it was finished.")
    e[2].record.result = "loss" -- the match is over, still inside
    ok(runPage(D, e, e[2]):find("Result | Lost", 1, true), runPage(D, e, e[2]))
end)

test("part of a match that counts elsewhere has no result of its own and isn't counted", function()
    local D, e = runs({ warsong({ result = "split", min = 5 }), warsong({ result = "win", min = 20 }) })
    eq(runPage(D, e, e[2]), "This match\n" .. at("5:00") .. "\nDeaths | 0\nThis match isn't in the times below.\n"
        .. "All your Warsong Gulch runs\nRuns | 1\nWon / lost | 1 / 0\nFinished | 1\nShortest match | 20:00\nAverage match | 20:00")
end)

test("the run page of a dungeon: this run, its bosses, then every run", function()
    local D, e = runs({ dungeon("Deadmines", 36, { kills = VC, min = 30 }), dungeon("Deadmines", 36, { kills = VC, min = 20 }),
        dungeon("Deadmines", 36, { kills = { { "Sneed" }, { "Gilnid", 75 } } }) })
    local place = "All your Deadmines runs\nRuns | 3\nFinished | 2\nBest time | 20:00\nAverage time | 25:00"
    eq(runPage(D, e, e[2]), "This run\nResult | Full clear\n" .. at("30:00", "\nAgainst your average | 5:00 slower\nFarm value | 0") .. "\nDeaths | 0\n"
        .. "Bosses\nRhahk'Zor | 1:40\nSneed | 3:20\nGilnid | 5:00\nMr. Smite | 6:40\nCaptain Greenskin | 8:20\nEdwin VanCleef | 15:00\n" .. place)
    eq(runPage(D, e, e[4]), "This run\n" .. at("1:00:00", "\nFarm value | 0") .. "\nDeaths | 0\nThis run isn't in the times below.\n"
        .. "Bosses\nSneed | —\nGilnid | 1:15\n" .. place)
    eq(D.RunPage(e, e[1]), nil)
end)

test("the run page of a manual run, a dungeon without data, and a record without times", function()
    local D, e = runs({ { name = "Farming", kind = "manual", min = 75 }, { name = "Stockade", kind = "dungeon" } })
    eq(runPage(D, e, e[2]), "This run\n" .. at("1:15:00", "\nFarm value | 0") .. "\nDeaths | 0\n"
        .. "All your Farming runs\nRuns | 1\nA manual run doesn't tell if it was finished.")
    eq(runPage(D, e, e[3]), "This run\n" .. at("1:00:00", "\nFarm value | 0") .. "\nDeaths | 0\nThis run isn't in the times below.\n"
        .. "Bosses\nNo boss kills recorded.\nAll your Stockade runs\nRuns | 1\nBest time | not recorded")
    e[3].record.start, e[3].record.played = nil, nil
    eq(runPage(D, e, e[3]), "This run\nFarm value | 0\nDeaths | 0\nThis run isn't in the times below.\n"
        .. "Bosses\nNo boss kills recorded.\nAll your Stockade runs\nRuns | 1\nBest time | not recorded")
end)

test("another character's runs are named for them", function()
    local D, e = runs({ { name = "Stockade", kind = "dungeon" } })
    e[2].name, e[2].short = "Vann", "Vann"
    local rows = D.RunPage(e, e[2])
    local head = rows[#rows - 2]
    eq(head.text, "All Vann's Stockade runs"); eq(head.owner, "Vann"); eq(head.short, "Vann")
    eq(head.owned("Va..."), "All Va...'s Stockade runs")
end)

