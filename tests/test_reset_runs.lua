-- A dungeon or raid that was reset is a new run, even inside the 10-minute window.
local ANTUSUL, THEKA, UKORZ = 595, 596, 600
local MAP = { ["Zul'Farrak"] = 209, ["Scarlet Monastery"] = 189, ["Molten Core"] = 409 }

local function enter(name, kind)
    mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID = true, kind or "party", name, MAP[name]
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
end
local function leave()
    mock.inInstance, mock.instanceType, mock.mapID = false, "none", nil
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
end
local function reset(name) FireEvent("CHAT_MSG_SYSTEM", (name or "Zul'Farrak") .. " has been reset.") end
local function kill(id, name)
    FireEvent("ENCOUNTER_END", id, name or "Boss", 1, 5, 1, {})
    FireEvent("BOSS_KILL", id, name or "Boss")
end
local function runs(ns) return ns.Session:Current().runs end
local function active(ns) ns.Session:Tick(); return ns.Session:ActiveRun() end -- played is brought up to date
local function gold(ns, n) ns:Fire("GOLD", "loot", n) end
local function inside(name, kind)
    local ns = boot()
    enter(name or "Zul'Farrak", kind)
    return ns
end

test("clear, leave, reset, quick return: two runs, the first ends when it was left", function()
    local ns = inside()
    Tick(300); gold(ns, 100); kill(ANTUSUL)
    leave(); local left = mock.clock
    Tick(30); gold(ns, 5); reset()
    eq(active(ns), nil)
    Tick(20); enter("Zul'Farrak"); local back = mock.clock
    Tick(50); gold(ns, 7); kill(ANTUSUL)
    eq(#runs(ns), 2)
    local old, new = runs(ns)[1], active(ns)
    eq(old.stop, left); eq(old.played, 300); eq(old.stats.gold.loot, 100)
    eq(new.start, back); eq(new.played, 50); eq(new.stats.gold.loot, 7)
    eq(new.bosses.since, 0); eq(new.bosses.kills["e" .. ANTUSUL].at, 50)
    eq(ns.Session:Current().stats.gold.loot, 112); eq(ns.Session:Current().played, 400)
end)

test("without a reset a quick return continues the run", function()
    local ns = inside()
    Tick(100); kill(ANTUSUL); leave(); Tick(50); enter("Zul'Farrak"); Tick(10)
    eq(#runs(ns), 1); eq(active(ns).played, 160)
end)

test("another instance's reset changes nothing", function()
    local ns = inside()
    leave(); reset("Uldaman"); Tick(30); enter("Zul'Farrak")
    eq(#runs(ns), 1)
end)

test("a reset noticed after zoning in moves everything since entry to a new run", function()
    local ns = inside()
    Tick(100); gold(ns, 100); ns:Fire("XP", "kill", 40); kill(ANTUSUL); kill(THEKA)
    mock.away = true; FireEvent("PLAYER_FLAGS_CHANGED", "player"); Tick(10)
    mock.away = false; FireEvent("PLAYER_FLAGS_CHANGED", "player")
    leave(); local left = mock.clock
    -- On the way: none of this belongs to either run.
    Tick(40); gold(ns, 3); ns:Fire("REPAIR", 2); ns:Fire("DEATH")
    enter("Zul'Farrak"); local back = mock.clock
    Tick(30)
    gold(ns, 7); ns:Fire("XP", "quest", 9); ns:Fire("REPAIR", 1); ns:Fire("DEATH"); ns:Fire("KILL")
    ns:Fire("LOOT", "[Item]", 2, 3); ns:Fire("JUMP", 1); ns:Fire("REP", 1, "Faction", 25)
    ns:Fire("LOOT_VALUE", 11, ns.Session:Sets())
    mock.away = true; FireEvent("PLAYER_FLAGS_CHANGED", "player"); Tick(5)
    mock.away = false; FireEvent("PLAYER_FLAGS_CHANGED", "player")
    kill(UKORZ); Tick(65)
    eq(#runs(ns), 1)
    kill(ANTUSUL)
    eq(#runs(ns), 2)
    local old, new = runs(ns)[1], active(ns)
    eq(old.stop, left); eq(old.played, 110); eq(old.away, 10)
    eq(old.stats.gold.loot, 100); eq(old.stats.xp.kill, 40); eq(old.stats.deaths, 0); eq(old.stats.loot.count, 0)
    eq(old.bosses.kills["e" .. UKORZ], nil); ok(old.bosses.kills["e" .. THEKA]); ok(old.bosses.kills["e" .. ANTUSUL])
    eq(old.bosses.since, 0); eq(old.visit, nil)
    eq(new.start, back); eq(new.played, 100); eq(new.away, 5)
    local s = new.stats
    eq(s.gold.loot, 7); eq(s.xp.quest, 9); eq(s.xp.kill, 0); eq(s.gold.repairs, 1); eq(s.deaths, 1); eq(s.kills, 1)
    eq(s.loot.count, 2); eq(#s.loot.notable, 1); eq(s.jumps, 1); eq(s.rep[1].net, 25); eq(s.lootValue, 11)
    eq(new.bosses.since, 0); eq(new.bosses.kills["e" .. UKORZ].at, 35); eq(new.bosses.kills["e" .. ANTUSUL].at, 100)
    eq(new.bosses.kills["e" .. THEKA], nil)
    local session = ns.Session:Current().stats
    eq(session.gold.loot, 110); eq(session.deaths, 2); eq(session.gold.repairs, 3)
    gold(ns, 1); eq(new.stats.gold.loot, 8); eq(old.stats.gold.loot, 100)
end)

test("a reset message that only arrives inside splits the run too", function()
    local ns = inside()
    Tick(100); kill(ANTUSUL); leave(); Tick(30); enter("Zul'Farrak")
    Tick(5); gold(ns, 7); reset()
    eq(#runs(ns), 2); eq(active(ns).played, 5); eq(active(ns).stats.gold.loot, 7)
    eq(ns.Bosses:List(active(ns)).killed, 0); eq(active(ns).bosses.since, 0)
end)

test("a reset message inside with no earlier leave only starts the list over", function()
    local ns = inside()
    Tick(100); kill(ANTUSUL); reset()
    eq(#runs(ns), 1); eq(active(ns).bosses.since, 100)
end)

test("a repeat with a hidden ID splits nothing", function()
    local ns = inside()
    Tick(100); kill(ANTUSUL, "Antu'sul"); leave(); Tick(70); enter("Zul'Farrak")
    Tick(30); FireEvent("BOSS_KILL", mock.secret(), "Antu'sul")
    eq(#runs(ns), 1)
end)

-- Velratha is optional, 4242 isn't in the data: either way, nothing dies twice in one instance.
for label, id in pairs({ optional = 593, unlisted = 4242 }) do
    test("an " .. label .. " boss dying again splits the run and keeps the old kills", function()
        local ns = inside()
        Tick(100); kill(id, "Guest"); kill(ANTUSUL); leave(); Tick(70); enter("Zul'Farrak")
        Tick(30); kill(id, "Guest")
        eq(#runs(ns), 2); ok(runs(ns)[1].bosses.kills["e" .. ANTUSUL]); eq(runs(ns)[1].bosses.since, 0)
        eq(active(ns).played, 30)
    end)
end

local function clear(ns)
    for _, boss in ipairs(ns.BossData[209].bosses) do
        if boss.encounter and not boss.rare then Tick(10); kill(boss.encounter, boss.name) end
    end
end
local function finished(ns, i) return ns.HistoryData.Finished({ kind = "run", record = runs(ns)[i] }) end

test("both runs of a reset can count as full clears", function()
    local ns = inside()
    clear(ns); leave(); Tick(20); reset(); enter("Zul'Farrak"); clear(ns)
    ns.Session:StopRun()
    eq(finished(ns, 1), true); eq(finished(ns, 2), true)
end)

test("both runs count when the reset only shows after the return", function()
    local ns = inside()
    clear(ns); leave(); Tick(70); enter("Zul'Farrak"); clear(ns)
    ns.Session:StopRun()
    eq(finished(ns, 1), true); eq(finished(ns, 2), true)
end)

test("after two trips outside, the run before the split doesn't count: either trip may have had the reset", function()
    local ns = inside()
    clear(ns); leave(); Tick(60); enter("Zul'Farrak"); Tick(200); leave(); Tick(60); enter("Zul'Farrak")
    Tick(40); kill(ANTUSUL)
    eq(#runs(ns), 2); eq(finished(ns, 1), false)
end)

test("after two trips outside, the run after the split doesn't count either", function()
    local ns = inside()
    clear(ns); leave(); Tick(70); enter("Zul'Farrak"); Tick(1500) -- trash of the next instance
    leave(); Tick(60); enter("Zul'Farrak"); clear(ns); ns.Session:StopRun()
    eq(#runs(ns), 2); eq(finished(ns, 1), false); eq(finished(ns, 2), false)
    eq(runs(ns)[2].bosses.since, 0) -- kill times still count from the return
end)

-- Hyjal Summit: some bosses are only known by dying, without an encounter.
test("a boss seen dead again before the split moves to the new run", function()
    local ns = inside("Hyjal Summit", "party")
    local map, encounter, npcOnly = 2981
    for _, boss in ipairs(ns.BossData[map].bosses) do
        if boss.encounter and not encounter then encounter = boss end
        if not boss.encounter and boss.npc and not npcOnly then npcOnly = boss end
    end
    mock.mapID = map; FireEvent("ZONE_CHANGED")
    local key = "n" .. npcOnly.npc
    Tick(10); ns.Bosses:OnDeadCreature(npcOnly.npc, npcOnly.name); Tick(10); kill(encounter.encounter, encounter.name)
    leave(); Tick(70); enter("Hyjal Summit"); mock.mapID = map
    Tick(30); ns.Bosses:OnDeadCreature(npcOnly.npc, npcOnly.name)
    Tick(5); ns.Bosses:OnDeadCreature(npcOnly.npc, npcOnly.name)
    eq(#runs(ns), 1) -- the same body can be seen again: no proof of a reset
    Tick(65); kill(encounter.encounter, encounter.name)
    eq(#runs(ns), 2)
    eq(active(ns).bosses.kills[key].at, 30)
    eq(runs(ns)[1].bosses.kills[key].at, 10); eq(runs(ns)[1].bosses.kills[key].again, nil)
end)

test("an earlier trip before the repeated boss died casts no doubt", function()
    local ns = inside()
    leave(); Tick(20); enter("Zul'Farrak"); clear(ns); leave(); Tick(70); enter("Zul'Farrak"); Tick(10); kill(ANTUSUL)
    eq(#runs(ns), 2); eq(finished(ns, 1), true)
end)

test("a reset message that comes before the leave is noticed", function()
    local ns = inside()
    Tick(100); kill(ANTUSUL)
    mock.inInstance, mock.instanceType, mock.mapID = false, "none", nil
    local left = mock.clock
    reset()
    eq(active(ns), nil); eq(runs(ns)[1].stop, left); eq(runs(ns)[1].bosses.since, 0)
    enter("Zul'Farrak"); eq(#runs(ns), 2)
end)

test("logged out inside, back outside: a later reset still splits", function()
    local ns = inside()
    Tick(100); gold(ns, 100); kill(ANTUSUL)
    FireEvent("PLAYER_LOGOUT") -- still inside; by the next login the game says outside from the start
    mock.inInstance, mock.instanceType, mock.mapID = false, "none", nil
    ns = relog(120)
    Tick(20); enter("Zul'Farrak"); Tick(70); gold(ns, 7); kill(ANTUSUL)
    eq(#runs(ns), 2); eq(runs(ns)[1].played, 100); eq(active(ns).stats.gold.loot, 7)
end)

test("a reset after more than 10 minutes outside changes nothing further", function()
    local ns = inside()
    Tick(100); leave(); local left = mock.clock
    Tick(700); reset(); enter("Zul'Farrak")
    eq(#runs(ns), 2); eq(runs(ns)[1].stop, left); eq(runs(ns)[1].played, 100)
end)

test("a reset after a reload outside still ends the old run when it was left", function()
    local ns = inside()
    Tick(100); leave(); local left = mock.clock
    Tick(20); ns = relog(0); reset()
    eq(active(ns), nil); eq(runs(ns)[1].stop, left); eq(runs(ns)[1].played, 100)
    enter("Zul'Farrak"); eq(#runs(ns), 2)
end)

test("a reload and a relog after the return keep what a later split needs", function()
    local ns = inside()
    Tick(100); gold(ns, 100); kill(ANTUSUL); leave(); Tick(20); enter("Zul'Farrak")
    Tick(30); gold(ns, 7)
    ns = relog(0); ns = relog(120)
    Tick(30); gold(ns, 1); kill(ANTUSUL)
    eq(#runs(ns), 2)
    eq(runs(ns)[1].played, 100); eq(runs(ns)[1].stats.gold.loot, 100)
    eq(active(ns).played, 60); eq(active(ns).stats.gold.loot, 8)
end)

test("a relog inside is not a leave", function()
    local ns = inside()
    Tick(100); kill(ANTUSUL); ns = relog(300); Tick(30)
    kill(ANTUSUL)
    eq(#runs(ns), 1)
end)

test("two resets in a row make three runs", function()
    local ns = inside()
    for i = 1, 2 do
        Tick(100); kill(ANTUSUL); leave(); Tick(10); reset(); reset(); enter("Zul'Farrak")
    end
    Tick(40)
    eq(#runs(ns), 3); eq(runs(ns)[2].played, 100); eq(active(ns).played, 40)
end)

test("a death and corpse run continues the run", function()
    local ns = inside()
    Tick(100); kill(ANTUSUL); mock.ghost = true; leave(); Tick(60); enter("Zul'Farrak"); mock.ghost = false
    Tick(40); kill(THEKA)
    eq(#runs(ns), 1); eq(active(ns).played, 200)
end)

test("raised outside without zoning, a later reset still splits", function()
    local ns = inside()
    Tick(100); kill(ANTUSUL); mock.ghost = true; leave(); Tick(10); mock.ghost = false; FireEvent("PLAYER_UNGHOST")
    Tick(60); enter("Zul'Farrak"); Tick(30); kill(ANTUSUL)
    eq(#runs(ns), 2); eq(runs(ns)[1].played, 100)
end)

test("raised on zoning in, a corpse run is still no trip outside", function()
    local ns = inside()
    Tick(100); kill(ANTUSUL); mock.ghost = true; leave(); Tick(60); enter("Zul'Farrak"); mock.ghost = false
    FireEvent("PLAYER_UNGHOST")
    eq(#runs(ns), 1); eq(active(ns).visit, nil)
end)

test("damaged return bookkeeping doesn't break a later split", function()
    for _, where in ipairs({ "visit", "before" }) do
        for _, field in ipairs({ "start", "at", "played", "away", "earlier" }) do
            for _, bad in ipairs({ "100", "junk", {} }) do
                local ns = inside()
                Tick(100); kill(ANTUSUL); leave(); Tick(20); enter("Zul'Farrak"); Tick(10)
                local visit = runs(ns)[1].visit
                local t = where == "visit" and visit or visit.before
                t[field] = bad
                ns = relog(0); Tick(90); kill(ANTUSUL); active(ns); ns.Session:NewSession(); ns = relog(0)
            end
        end
    end
end)

test("a reset while a ghost outside still makes a new run", function()
    local ns = inside()
    Tick(100); mock.ghost = true; leave(); reset(); Tick(60); enter("Zul'Farrak"); mock.ghost = false
    eq(#runs(ns), 2); eq(runs(ns)[1].played, 100)
end)

test("a corpse run after the return leaves the split at the real leave", function()
    local ns = inside()
    Tick(100); kill(ANTUSUL); leave(); Tick(10); enter("Zul'Farrak")
    Tick(20); gold(ns, 4)
    mock.ghost = true; leave(); Tick(30); enter("Zul'Farrak"); mock.ghost = false
    Tick(20); kill(ANTUSUL)
    eq(#runs(ns), 2); eq(runs(ns)[1].played, 100); eq(active(ns).played, 70); eq(active(ns).stats.gold.loot, 4)
end)

test("Scarlet Monastery: another wing continues the run, a reset starts a new one", function()
    local ns = inside("Scarlet Monastery")
    Tick(100); leave(); Tick(20); enter("Scarlet Monastery")
    eq(#runs(ns), 1)
    Tick(100); leave(); reset("Scarlet Monastery"); enter("Scarlet Monastery")
    eq(#runs(ns), 2)
end)

test("raids follow the same rule", function()
    local ns = inside("Molten Core", "raid")
    Tick(100); leave(); reset("Molten Core"); Tick(30); enter("Molten Core", "raid")
    eq(#runs(ns), 2); eq(active(ns).kind, "raid")
end)

test("a new session after the return has nothing to split", function()
    local ns = inside()
    Tick(100); kill(ANTUSUL); leave(); Tick(10); enter("Zul'Farrak")
    ns.Session:NewSession()
    Tick(100); kill(ANTUSUL)
    eq(#runs(ns), 1)
end)

test("a new session outside, then a reset, starts fresh", function()
    local ns = inside()
    Tick(100); leave(); ns.Session:NewSession(); reset(); enter("Zul'Farrak")
    eq(#runs(ns), 1); eq(#ns.char.sessions[1].runs, 1)
end)

test("a closed run keeps no return bookkeeping", function()
    local ns = inside()
    leave(); Tick(10); enter("Zul'Farrak"); ns.Session:StopRun()
    local r = runs(ns)[1]
    eq(r.visit, nil); eq(r.zonedOut, nil); eq(r.leftWing, nil)
end)
