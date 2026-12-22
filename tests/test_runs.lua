local function enter(name, kind) mock.inInstance = true; mock.instanceType = kind or "party"; mock.instanceName = name; FireEvent("PLAYER_ENTERING_WORLD") end
local function leave() mock.inInstance = false; mock.instanceType = "none"; FireEvent("ZONE_CHANGED_NEW_AREA") end

test("manual run start/stop collects stats", function()
    local ns = boot()
    ns.Session:StartRun("Mageroyal farm", "manual")
    ns:Fire("GOLD", "loot", 100)
    ns.Session:StopRun()
    local r = ns.Session:Current().runs[1]
    eq(r.name, "Mageroyal farm"); eq(r.stats.gold.loot, 100); ok(r.stop)
    eq(ns.Session:Current().stats.gold.loot, 100); eq(ns.Session:ActiveRun(), nil)
end)

test("entering a dungeon starts a named run; raids too", function()
    local ns = boot()
    enter("The Deadmines"); eq(ns.Session:ActiveRun().kind, "dungeon")
    enter("Molten Core", "raid")
    local runs = ns.Session:Current().runs
    eq(#runs, 2); eq(runs[1].stop ~= nil, true); eq(runs[2].kind, "raid")
end)

test("arenas do not start runs", function()
    local ns = boot()
    enter("Nagrand Arena", "arena")
    eq(ns.Session:ActiveRun(), nil)
end)

test("leaving and re-entering within 10 minutes continues the run", function()
    local ns = boot()
    enter("The Deadmines"); Tick(300); leave(); Tick(240); enter("The Deadmines")
    eq(#ns.Session:Current().runs, 1); eq(ns.Session:ActiveRun().leftAt, nil)
    eq(ns.Session:ActiveRun().played, 540)
end)

test("not returning within 10 minutes ends the run at leftAt with played trimmed", function()
    local ns = boot()
    enter("The Deadmines"); Tick(300); leave()
    local left = mock.clock
    for i = 1, 11 do Tick(60) end
    local r = ns.Session:Current().runs[1]
    eq(ns.Session:ActiveRun(), nil); eq(r.stop, left); eq(r.played, 300)
end)

test("a dungeon replaces a manual run", function()
    local ns = boot()
    ns.Session:StartRun("Farm", "manual"); enter("Wailing Caverns")
    local runs = ns.Session:Current().runs
    eq(#runs, 2); ok(runs[1].stop); eq(runs[2].name, "Wailing Caverns")
end)

test("logging out in a dungeon and back within 10 minutes continues the run", function()
    local ns = boot()
    enter("The Deadmines"); Tick(120)
    ns = relog(5 * 60)
    eq(#ns.Session:Current().runs, 1); eq(ns.Session:ActiveRun().leftAt, nil)
end)

test("long disconnect in a dungeon closes session and run at lastSeen", function() -- Review Focus 3
    local ns = boot()
    enter("The Deadmines"); Tick(120); local seen = ns.char.lastSeen
    mock.inInstance = false
    ns = relog(45 * 60)
    local old = ns.char.sessions[1]
    eq(old.stop, seen); eq(old.runs[1].stop, seen); eq(ns.Session:ActiveRun(), nil)
end)

test("closing a session closes its run", function()
    local ns = boot(); enter("The Deadmines"); ns.Session:NewSession()
    ok(ns.char.sessions[1].runs[1].stop)
end)

-- Extras
test("a zone change inside the same dungeon keeps the run", function()
    local ns = boot()
    enter("The Deadmines"); Tick(60); FireEvent("ZONE_CHANGED_NEW_AREA")
    eq(#ns.Session:Current().runs, 1); eq(ns.Session:ActiveRun().leftAt, nil)
end)

test("logging out in a dungeon for 15 minutes ends the run at logout and starts a new one", function()
    local ns = boot()
    enter("The Deadmines"); Tick(120); local seen = ns.char.lastSeen
    ns = relog(15 * 60)
    local runs = ns.Session:Current().runs
    eq(#runs, 2); eq(runs[1].stop, seen); eq(runs[1].played, 120); eq(runs[2].name, "The Deadmines")
end)

test("events go to the run while it is active", function()
    local ns = boot()
    enter("The Deadmines"); ns:Fire("XP", "kill", 50); ns:Fire("KILL", "C-1")
    local r = ns.Session:ActiveRun()
    eq(r.stats.xp.kill, 50); eq(r.stats.kills, 1)
end)

test("a timed-out run drops stats earned after leaving", function()
    local ns = boot()
    enter("The Deadmines"); ns:Fire("XP", "kill", 100); ns:Fire("LOOT", "[a]", 1, 3); Tick(300); leave()
    ns:Fire("XP", "quest", 500); ns:Fire("LOOT", "[b]", 1, 3)
    for i = 1, 11 do Tick(60) end
    local r = ns.Session:Current().runs[1]
    eq(ns.Stats.TotalXP(r.stats), 100); eq(#r.stats.loot.notable, 1)
    eq(ns.Stats.TotalXP(ns.Session:Current().stats), 600)
end)

test("re-entering within grace keeps stats earned outside", function()
    local ns = boot()
    enter("The Deadmines"); Tick(60); leave(); ns:Fire("GOLD", "vendor", 200); Tick(60); enter("The Deadmines")
    eq(ns.Session:ActiveRun().stats.gold.vendor, 200)
end)

-- New session while inside an instance
local function newSessionInside(name, kind)
    local ns = boot()
    enter(name, kind); Tick(120); ns:Fire("KILL", "C-1")
    ns.Session:NewSession()
    return ns
end

for _, case in ipairs({ { "The Deadmines", "party", "dungeon" }, { "Molten Core", "raid", "raid" } }) do
    test("a new session inside a " .. case[3] .. " starts a fresh run there at once", function()
        local ns = newSessionInside(case[1], case[2])
        local old, run = ns.char.sessions[1], ns.Session:ActiveRun()
        eq(old.runs[1].stop, mock.clock); eq(old.runs[1].played, 120); eq(old.runs[1].stats.kills, 1)
        ok(run, "no run"); eq(run.name, case[1]); eq(run.kind, case[3])
        eq(#ns.Session:Current().runs, 1); eq(run.played, 0); eq(run.stats.kills, 0)
        Tick(60); ns:Fire("KILL", "C-2"); eq(run.played, 60); eq(run.stats.kills, 1); eq(old.stats.kills, 1)
        FireEvent("ZONE_CHANGED_NEW_AREA"); eq(#ns.Session:Current().runs, 1)
    end)
end

test("a new session in the open world starts no run", function()
    local ns = boot(); ns.Session:NewSession()
    eq(ns.Session:ActiveRun(), nil); eq(#ns.Session:Current().runs, 0)
end)

test("a new session ends a manual run and does not restart it", function()
    local ns = boot(); ns.Session:StartRun("Farm", "manual"); Tick(30); ns.Session:NewSession()
    ok(ns.char.sessions[1].runs[1].stop); eq(ns.Session:ActiveRun(), nil); eq(#ns.Session:Current().runs, 0)
end)

test("a new session soon after leaving a dungeon starts no run", function()
    local ns = boot()
    enter("The Deadmines"); Tick(300); leave(); local left = mock.clock; Tick(120); ns.Session:NewSession()
    local old = ns.char.sessions[1]
    eq(old.runs[1].stop, left); eq(old.runs[1].played, 300)
    eq(ns.Session:ActiveRun(), nil); eq(#ns.Session:Current().runs, 0)
end)
