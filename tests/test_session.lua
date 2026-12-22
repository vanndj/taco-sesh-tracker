local function cur(ns) return ns.Session:Current() end

test("first login starts a session with no stats", function()
    local ns = boot()
    local s = cur(ns)
    eq(s.start, mock.clock); eq(s.startLevel, 20); eq(ns.Stats.TotalXP(s.stats), 0)
end)

test("events are added to the current session", function()
    local ns = boot()
    ns:Fire("XP", "kill", 120); ns:Fire("GOLD", "loot", 55); ns:Fire("KILL", "C-1")
    ns:Fire("LOOT", "[x]", 2, 2)
    local st = cur(ns).stats
    eq(st.xp.kill, 120); eq(st.gold.loot, 55); eq(st.kills, 1); eq(st.loot.count, 2); eq(#st.loot.notable, 1)
    FireEvent("PLAYER_LEVEL_UP", 21)
    eq(cur(ns).endLevel, 21)
end)

test("heartbeat adds played time and lastSeen", function()
    local ns = boot()
    Tick(60); Tick(60)
    eq(cur(ns).played, 120); eq(ns.char.lastSeen, mock.clock)
end)

test("relog within 30 minutes continues; logged-out time not counted", function() -- Review Focus 2
    local ns = boot()
    Tick(120)
    local start = cur(ns).start
    ns = relog(20 * 60)
    eq(cur(ns).start, start)
    eq(cur(ns).played, 120)
    Tick(60); eq(cur(ns).played, 180)
end)

test("relog after 30 minutes closes the old session at lastSeen", function()
    local ns = boot()
    Tick(120); local seen = ns.char.lastSeen
    ns = relog(31 * 60)
    eq(#ns.char.sessions, 1); eq(ns.char.sessions[1].stop, seen)
    eq(cur(ns).start, mock.clock)
end)

test("/reload keeps the session and adds no income or time", function() -- Review Focus 1
    local ns = boot(function(m) m.money = 5000 end)
    Tick(60)
    ns = relog(0)
    FireEvent("PLAYER_MONEY")
    eq(ns.Stats.GoldGains(cur(ns).stats), 0); eq(cur(ns).played, 60); eq(#ns.char.sessions, 0)
end)

test("NewSession closes the current one", function()
    local ns = boot(); Tick(60)
    ns.Session:NewSession()
    eq(#ns.char.sessions, 1); eq(cur(ns).played, 0)
end)

test("history is capped at 200, newest first", function()
    local ns = boot()
    for i = 1, 205 do Tick(1); ns.Session:NewSession() end
    eq(#ns.char.sessions, 200)
    ok(ns.char.sessions[1].stop > ns.char.sessions[200].stop)
end)

test("durations never go negative", function()
    local ns = boot(); mock.clock = mock.clock - 500
    ns.Session:Tick()
    eq(cur(ns).played, 0)
end)

-- Extra: time between heartbeats is counted when logging out (not lost).
test("logout adds the partial minute since the last heartbeat", function()
    local ns = boot()
    Tick(90)
    ns = relog(5)
    eq(cur(ns).played, 90)
end)

---------------------------------------------------------------------------
-- Damaged saved data in the open session must not stop the login
---------------------------------------------------------------------------
-- Logs in again `away` seconds later, with `damage` done to the saved character first.
local function loginDamaged(kind, away, damage)
    local ns = boot()
    ns.Session:StartRun("Deadmines", kind); ns.Session:StopRun()
    Tick(60)
    ns.Session:StartRun("Stockade", kind)
    Tick(60)
    ns.char.current.runs[2].leftAt = mock.clock -- as a logout inside it leaves it
    ns.char.current.runs[2].playedAtLeave = ns.char.current.runs[2].played
    local db, clock, key = TacoSeshDB, mock.clock + away, ns.char
    damage(key.current, key)
    return (boot(function(m) TacoSeshDB = db; m.clock = clock end))
end

local AWAY = { short = 5 * 60, long = 2 * 3600 }

test("a damaged time in a run doesn't stop the login", function()
    for _, field in ipairs({ "start", "stop", "leftAt", "playedAtLeave" }) do
        for _, bad in ipairs({ "junk", {}, true }) do
            for _, kind in ipairs({ "dungeon", "manual", "battleground" }) do
                for name, away in pairs(AWAY) do
                    for _, i in ipairs({ 1, 2 }) do
                        local what = field .. " " .. type(bad) .. " in run " .. i .. ", " .. kind .. ", " .. name
                        local ns = loginDamaged(kind, away, function(s) s.runs[i][field] = bad end)
                        ok(cur(ns), what)
                        eq(#ns.char.sessions, name == "long" and 1 or 0, what)
                        local run = (ns.char.sessions[1] or cur(ns)).runs[i]
                        ok(run[field] == nil or type(run[field]) == "number", what)
                        eq(ns.char.lastSeen, mock.clock, what)
                        Tick(700); ns.Session:NewSession()
                    end
                end
            end
        end
    end
end)

test("a time saved as text is read as a number", function()
    local ns = loginDamaged("manual", AWAY.short, function(s) s.runs[2].start = "1000" end)
    eq(cur(ns).runs[2].start, 1000)
end)

test("runs that aren't records are dropped and the active run stays the same one", function()
    for name, away in pairs(AWAY) do
        for _, bad in ipairs({ "junk", 7, true }) do
            local what = tostring(bad) .. ", " .. name
            local ns = loginDamaged("manual", away, function(s)
                s.runs = { bad, s.runs[1], bad, s.runs[2], bad }
                s.activeRun = 4
            end)
            local s = ns.char.sessions[1] or cur(ns)
            eq(#s.runs, 2, what)
            eq(s.runs[1].name, "Deadmines", what); eq(s.runs[2].name, "Stockade", what)
            if name == "short" then eq(ns.Session:ActiveRun(), s.runs[2], what) end
        end
    end
end)

test("an active run that points at nothing is cleared", function()
    for name, away in pairs(AWAY) do
        for _, active in ipairs({ 1, 9, "junk", true }) do
            local ns = loginDamaged("manual", away, function(s)
                s.runs = { "junk", s.runs[2] }
                s.activeRun = active
            end)
            eq(ns.Session:ActiveRun(), nil, tostring(active) .. ", " .. name)
            eq(#(ns.char.sessions[1] or cur(ns)).runs, 1)
        end
    end
end)

local function dump(v)
    if type(v) ~= "table" then return tostring(v) end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local out = {}
    for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. dump(v[k]) end
    return "{" .. table.concat(out, ",") .. "}"
end

test("healthy runs come through a login unchanged", function()
    local before
    local ns = loginDamaged("manual", 0, function(s)
        local stats = s.runs[2].stats
        s.runs[2].visit = { start = 900, played = 40, away = 5, earlier = 20, stats = stats,
            before = { at = 800, played = 30, away = 2, stats = stats, wing = "Armory" } }
        before = dump(s.runs)
    end)
    eq(dump(cur(ns).runs), before)
    eq(cur(ns).activeRun, 2)
end)

test("a damaged last-seen time doesn't stop the login", function()
    for _, bad in ipairs({ "junk", {}, true }) do
        local ns = loginDamaged("manual", AWAY.short, function(_, char) char.lastSeen = bad end)
        eq(#ns.char.sessions, 1, type(bad))
        eq(ns.char.lastSeen, mock.clock, type(bad))
    end
end)

test("a damaged run name doesn't stop the login", function()
    for _, bad in ipairs({ {}, true, false }) do
        for name, away in pairs(AWAY) do
            local ns = loginDamaged("manual", away, function(s) s.runs[2].name = bad end)
            eq((ns.char.sessions[1] or cur(ns)).runs[2].name, "Run", type(bad) .. ", " .. name)
        end
    end
end)
