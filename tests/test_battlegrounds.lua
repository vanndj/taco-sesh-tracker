local WSG, AB = 489, 529

-- A loading screen: PLAYER_ENTERING_WORLD with both flags false.
local function world(isLogin, isReload) FireEvent("PLAYER_ENTERING_WORLD", isLogin or false, isReload or false) end
local function place(name, kind, mapID)
    mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID = true, kind, name, mapID
end
local function enterBG(name, mapID) place(name or "Warsong Gulch", "pvp", mapID or WSG); world() end
local function outside() mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID = false, "none", nil, nil end
local function leave() outside(); world() end
local function match(state, duration) mock.matchState, mock.matchDuration = state, duration end
local function runs(ns) return ns.Session:Current().runs end
-- Log out, wait, log back in: PLAYER_LOGIN, then the world appears. `state` and `duration`
-- are the match found on the way back.
local function back(seconds, _, state, duration)
    return relog(seconds, state and function() match(state, duration) end)
end

test("entering a battleground starts a run named after it", function()
    local ns = boot(); enterBG()
    local run = ns.Session:ActiveRun()
    eq(run.kind, "battleground"); eq(run.name, "Warsong Gulch"); eq(run.mapID, WSG); eq(#runs(ns), 1)
end)

test("leaving ends the run at that moment, with no grace", function()
    local ns = boot(); enterBG(); ns:Fire("KILL", "C-1"); Tick(300); leave()
    local run = runs(ns)[1]
    eq(ns.Session:ActiveRun(), nil); eq(run.stop, mock.clock); eq(run.played, 300); eq(run.stats.kills, 1)
    Tick(60); enterBG(); eq(#runs(ns), 2)
end)

test("an arena after a battleground ends the run and starts none", function()
    local ns = boot(); enterBG(); Tick(60); place("Nagrand Arena", "arena", 559); world()
    eq(ns.Session:ActiveRun(), nil); eq(#runs(ns), 1)
end)

test("zone events inside the battleground keep the run", function()
    local ns = boot(); enterBG(); Tick(5); world(); Tick(60); FireEvent("ZONE_CHANGED_NEW_AREA")
    eq(#runs(ns), 1); eq(runs(ns)[1].stop, nil)
end)

test("straight from one match into the next of the same map starts a new run", function()
    local ns = boot(); enterBG(); Tick(600); enterBG()
    eq(#runs(ns), 2); eq(runs(ns)[1].played, 600); ok(runs(ns)[1].stop); eq(ns.Session:ActiveRun(), runs(ns)[2])
end)

test("straight into a different battleground starts one new run", function()
    local ns = boot(); enterBG(); Tick(600)
    place("Arathi Basin", "pvp", AB); FireEvent("ZONE_CHANGED_NEW_AREA"); world()
    eq(#runs(ns), 2); eq(runs(ns)[2].name, "Arathi Basin")
end)

test("a battleground replaces a manual run, and a dungeon replaces a battleground", function()
    local ns = boot(); ns.Session:StartRun("Farm", "manual"); Tick(30); enterBG(); Tick(30)
    place("The Deadmines", "party", 36); world()
    local r = runs(ns)
    eq(#r, 3); ok(r[1].stop); ok(r[2].stop); eq(r[3].kind, "dungeon")
end)

test("a dungeon left for a battleground ends when it was left", function()
    local ns = boot(); place("The Deadmines", "party", 36); world(); Tick(100); leave(); Tick(50); enterBG()
    eq(runs(ns)[1].played, 100); eq(runs(ns)[2].kind, "battleground")
end)

-- Match state: 1 waiting, 2 start-up, 3 engaged, 5 complete.
test("the match start is remembered once the match is under way", function()
    local ns = boot(); match(1, 0); enterBG(); eq(ns.Session:ActiveRun().matchStart, nil)
    Tick(90); match(3, 1); FireEvent("PVP_MATCH_STATE_CHANGED"); local start = mock.clock - 1
    Tick(120); match(3, 121); FireEvent("PVP_MATCH_STATE_CHANGED")
    eq(ns.Session:ActiveRun().matchStart, start)
    FireEvent("PVP_MATCH_COMPLETE", 0, 120); eq(ns.Session:ActiveRun().matchDone, true)
end)

test("/reload in a match continues the run", function()
    local ns = boot(); match(3, 10); enterBG(); ns:Fire("HONOR", 50); Tick(300); match(3, 310)
    ns = back(0, true)
    local run = ns.Session:ActiveRun()
    eq(#runs(ns), 1); eq(run.leftAt, nil); eq(run.stats.honor, 50); eq(run.played, 300)
    Tick(60); ns:Fire("HONOR", 5); eq(run.played, 360); eq(run.stats.honor, 55)
end)

test("/reload continues when the match state is not loaded yet, or the calls are missing", function()
    local ns = boot(); match(3, 10); enterBG(); Tick(300); ns = back(0, true, 0, 0); eq(#runs(ns), 1)
    ns = boot(function() C_PvP = nil end); enterBG(); Tick(300)
    C_PvP = nil; ns = back(0, true); eq(#runs(ns), 1); eq(ns.Session:ActiveRun().leftAt, nil)
end)

test("a different match is still noticed when its state loads late", function()
    for _, late in ipairs({ { 1, 0 }, { 3, 100 } }) do
        local ns = boot(); match(3, 10); enterBG(); ns:Fire("HONOR", 50); Tick(300); local left = mock.clock
        ns = back(240, false, 0, 0); eq(#runs(ns), 1)
        match(late[1], late[2]); FireEvent("PVP_MATCH_STATE_CHANGED")
        eq(#runs(ns), 2); eq(runs(ns)[1].stop, left); eq(runs(ns)[1].played, 300); eq(runs(ns)[1].stats.honor, 50)
        eq(ns.Session:ActiveRun(), runs(ns)[2]); eq(runs(ns)[2].mapID, WSG)
        FireEvent("PVP_MATCH_STATE_CHANGED"); Tick(120); eq(#runs(ns), 2)
    end
end)

test("the same match is confirmed when its state or running time loads late", function()
    local ns = boot(); match(3, 10); enterBG(); Tick(300); ns = back(0, true, 3, 0); eq(#runs(ns), 1)
    Tick(10); match(3, 320); Tick(60); eq(#runs(ns), 1); eq(runs(ns)[1].leftAt, nil)
    match(3, 500); Tick(60); eq(#runs(ns), 1) -- settled: not compared again
end)

test("a match that ends before it could be confirmed stays one run", function()
    local ns = boot(); match(3, 10); enterBG(); Tick(300); ns = back(0, true, 3, 0)
    FireEvent("PVP_MATCH_COMPLETE", 0, 400); FireEvent("PVP_MATCH_STATE_CHANGED"); eq(#runs(ns), 1)
    match(5, 400); FireEvent("PVP_MATCH_STATE_CHANGED"); eq(#runs(ns), 1); eq(runs(ns)[1].matchDone, true)
end)

test("secret match values count as unreadable", function()
    local ns = boot(); match(3, 10); enterBG(); Tick(300)
    mock.secrets = { [2] = true, [7] = true }; ns = back(0, true, 2, 7)
    eq(#runs(ns), 1)
end)

test("a disconnect and return to the same match continues; the time away does not count", function()
    local ns = boot(); match(3, 10); enterBG(); Tick(300); ns = back(240, false, 3, 310 + 240)
    eq(#runs(ns), 1); eq(ns.Session:ActiveRun().played, 300)
end)

test("returning to a different match of the same map starts a new run", function()
    local ns = boot(); match(3, 10); enterBG(); Tick(300); local left = mock.clock
    ns = back(240, false, 3, 100)
    eq(#runs(ns), 2); eq(runs(ns)[1].stop, left); eq(runs(ns)[1].played, 300)
end)

test("returning to a match that has not begun, after one that had, starts a new run", function()
    local ns = boot(); match(3, 10); enterBG(); Tick(300); ns = back(240, false, 1, 0); eq(#runs(ns), 2)
    ns = boot(); match(5, 900); enterBG(); FireEvent("PVP_MATCH_COMPLETE", 0, 900); Tick(20)
    ns = back(60, false, 3, 30); eq(#runs(ns), 2)
end)

test("returning after more than 10 minutes starts a new run", function()
    local ns = boot(); enterBG(); Tick(300); local left = mock.clock; ns = back(11 * 60)
    eq(#runs(ns), 2); eq(runs(ns)[1].stop, left)
end)

test("logging in outside ends the run when the player was last seen", function()
    local ns = boot(); enterBG(); ns:Fire("HONOR", 50); Tick(300); local left = mock.clock
    outside(); ns = back(120)
    local run = runs(ns)[1]
    eq(ns.Session:ActiveRun(), nil); eq(run.stop, left); eq(run.played, 300); eq(run.stats.honor, 50)
    ns:Fire("HONOR", 10); eq(run.stats.honor, 50)
end)

test("after a crash in a battleground the run ends when the player was last seen", function()
    local ns = boot(); enterBG(); Tick(300); local seen = ns.char.lastSeen
    local fire = FireEvent
    FireEvent = function(e, ...) if e ~= "PLAYER_LOGOUT" then fire(e, ...) end end
    outside(); ns = back(120)
    FireEvent = fire
    eq(ns.Session:ActiveRun(), nil); eq(runs(ns)[1].stop, seen)
end)

test("a dungeon run is not touched by an unknown battleground answer", function()
    local ns = boot(); place("The Deadmines", "party", 36); world(); Tick(30)
    mock.inInstance, mock.instanceType = false, "pvp"; world()
    eq(ns.Session:ActiveRun().kind, "dungeon"); ok(ns.Session:ActiveRun().leftAt)
end)

test("rewards that arrive just after leaving go to the match that was left", function()
    local ns = boot(); enterBG(); ns:Fire("HONOR", 100); Tick(300); leave(); Tick(3)
    ns:Fire("HONOR", 250); ns:Fire("HONOR_KILL", 1); ns:Fire("RANK_POINTS", 20); ns:Fire("REP", 890, "Silverwing Sentinels", 35)
    ns:Fire("XP", "other", 9); ns:Fire("GOLD", "other", 9); ns:Fire("KILL"); ns:Fire("LOOT", "[a]", 1, 3)
    local st, all = runs(ns)[1].stats, ns.Session:Current().stats
    eq(st.honor, 350); eq(st.honorKills, 1); eq(st.rankPoints, 20); eq(st.rep[890].net, 35)
    eq(ns.Stats.TotalXP(st), 0); eq(ns.Stats.GoldGains(st), 0); eq(st.kills, 0); eq(st.loot.count, 0)
    eq(all.honor, 350); eq(all.rep[890].net, 35)
end)

test("rewards after the window go to the session only", function()
    local ns = boot(); enterBG(); Tick(300); leave(); Tick(6); ns:Fire("HONOR", 250)
    eq(runs(ns)[1].stats.honor, 0); eq(ns.Session:Current().stats.honor, 250)
end)

test("another instance, a manual run or a new session ends the window", function()
    local function left() local ns = boot(); enterBG(); Tick(300); leave(); return ns, runs(ns)[1] end
    local ns, run = left(); place("Nagrand Arena", "arena", 559); world(); ns:Fire("HONOR", 10); eq(run.stats.honor, 0)
    ns, run = left(); ns.Session:StartRun("Farm", "manual"); ns:Fire("HONOR", 10); eq(run.stats.honor, 0)
    eq(ns.Session:ActiveRun().stats.honor, 10)
    ns, run = left(); ns.Session:NewSession(); ns:Fire("HONOR", 10); eq(run.stats.honor, 0)
    ns, run = left(); enterBG(); ns:Fire("HONOR", 10); eq(run.stats.honor, 0); eq(ns.Session:ActiveRun().stats.honor, 10)
end)

test("a run stopped by hand gets no late rewards", function()
    local ns = boot(); enterBG(); Tick(300); ns.Session:StopRun(); leave(); ns:Fire("HONOR", 10)
    eq(runs(ns)[1].stats.honor, 0)
end)

test("honor earned in a dungeon's grace period is trimmed with the rest", function()
    local ns = boot(); place("The Deadmines", "party", 36); world(); ns:Fire("HONOR", 5); ns:Fire("REP", 72, "Stormwind", 10)
    Tick(60); leave(); ns:Fire("HONOR", 50); ns:Fire("REP", 72, "Stormwind", 90); ns:Fire("HONOR_KILL", 1)
    for _ = 1, 11 do Tick(60) end
    local st = runs(ns)[1].stats
    eq(ns.Session:ActiveRun(), nil); eq(st.honor, 5); eq(st.honorKills, 0); eq(st.rep[72].net, 10)
    eq(ns.Session:Current().stats.rep[72].net, 100)
end)

-- New session during a match
test("a new session in a match starts a run for the same match at once", function()
    local ns = boot(); match(3, 100); enterBG(); Tick(60); match(3, 160); ns:Fire("HONOR", 50)
    ns.Session:NewSession()
    local old, run = ns.char.sessions[1], ns.Session:ActiveRun()
    eq(old.runs[1].stop, mock.clock); eq(old.runs[1].stats.honor, 50)
    ok(run, "no run"); eq(run.name, "Warsong Gulch"); eq(run.mapID, WSG); eq(run.matchStart, mock.clock - 160)
    eq(run.stats.honor, 0)
    Tick(30); match(3, 190); ns = back(0, true)
    eq(#runs(ns), 1); eq(ns.Session:ActiveRun().leftAt, nil) -- a reload still knows it is the same match
end)

test("honor and reputation just after a new session in a match go to the new run only, once", function()
    local ns = boot(); match(3, 100); enterBG(); Tick(60); ns.Session:NewSession()
    ns:Fire("HONOR", 50); ns:Fire("REP", 890, "Silverwing Sentinels", 35)
    local old, run = ns.char.sessions[1], ns.Session:ActiveRun()
    eq(run.stats.honor, 50); eq(run.stats.rep[890].net, 35)
    eq(ns.Session:Current().stats.honor, 50); eq(ns.Session:Current().stats.rep[890].net, 35)
    eq(old.stats.honor, 0); eq(old.runs[1].stats.honor, 0); eq(old.runs[1].stats.rep[890], nil)
end)

test("a new session just after leaving a match drops the late rewards from the old run", function()
    local ns = boot(); enterBG(); Tick(60); leave(); ns.Session:NewSession(); ns:Fire("HONOR", 50)
    eq(ns.Session:ActiveRun(), nil); eq(ns.char.sessions[1].runs[1].stats.honor, 0)
    eq(ns.Session:Current().stats.honor, 50)
end)

test("a new session keeps what was known of the match while it can't be read", function()
    local ns = boot(); match(3, 100); enterBG(); local start = mock.clock - 100
    match(nil, nil); ns.Session:NewSession()
    eq(ns.Session:ActiveRun().matchStart, start); eq(ns.Session:ActiveRun().matchDone, nil)
    match(5, 0); FireEvent("PVP_MATCH_COMPLETE", 0, 120); match(nil, nil); ns.Session:NewSession()
    eq(ns.Session:ActiveRun().matchDone, true)
end)
