-- Jumps: counted per session and per run, with a lifetime total and best streak per character.
local function session(ns) return ns.Session:Current().stats end
local function mine(ns) return ns.db.jumpers["Player-1"] end

---------------------------------------------------------------------------
-- Counting
---------------------------------------------------------------------------
test("a jump counts in the session, the run and the lifetime total", function()
    local ns = boot(); ns.Session:StartRun("Farm", "manual")
    Jump(3)
    eq(session(ns).jumps, 3); eq(ns.Session:ActiveRun().stats.jumps, 3); eq(mine(ns).jumps, 3)
end)

test("the game's own jump still runs: the hook only follows it", function()
    boot(); Jump(2)
    eq(mock.jumps, 2)
end)

for _, case in ipairs({ { "falling", "falling" }, { "swimming", "swimming" }, { "flying", "flying" },
    { "onTaxi", "on a taxi" }, { "inVehicle", "in a vehicle" } }) do
    test("pressing jump while " .. case[2] .. " does not count", function()
        local ns = boot()
        mock[case[1]] = true; Jump()
        eq(session(ns).jumps, 0); eq(mine(ns).jumps, 0)
        mock[case[1]] = false; Jump()
        eq(session(ns).jumps, 1)
    end)
end

test("jumps before login are not counted and break nothing", function()
    local ns = boot(nil, { noLogin = true })
    Jump()
    FireEvent("PLAYER_LOGIN"); FireEvent("PLAYER_ENTERING_WORLD", true, false)
    eq(session(ns).jumps, 0); eq(mine(ns).jumps, 0)
end)

test("without the hook API the addon still loads and counts nothing", function()
    local ns = boot(function() _G.hooksecurefunc = nil end)
    Jump()
    eq(session(ns).jumps, 0)
end)

test("jumps after a run ends count for the session only", function()
    local ns = boot(); ns.Session:StartRun("Farm", "manual")
    Jump(2); local run = ns.Session:ActiveRun(); ns.Session:StopRun()
    Jump(3, 2)
    eq(run.stats.jumps, 2); eq(session(ns).jumps, 5)
end)

test("a dungeon's jumps belong to its run", function()
    local ns = boot()
    mock.inInstance, mock.instanceType, mock.instanceName = true, "party", "The Deadmines"
    FireEvent("ZONE_CHANGED_NEW_AREA")
    Jump(4, 2)
    eq(ns.Session:ActiveRun().name, "The Deadmines"); eq(ns.Session:ActiveRun().stats.jumps, 4)
end)

test("a dungeon left and closed keeps only the jumps made inside it", function()
    local ns = boot()
    mock.inInstance, mock.instanceType, mock.instanceName = true, "party", "The Deadmines"
    FireEvent("ZONE_CHANGED_NEW_AREA")
    local run = ns.Session:ActiveRun()
    Jump(2, 1)
    mock.inInstance, mock.instanceType, mock.instanceName = false, "none", nil
    FireEvent("ZONE_CHANGED_NEW_AREA")
    Jump(3, 1); ns.Session:StopRun()
    eq(run.stats.jumps, 2); eq(run.stats.jumpStreak, 2); eq(session(ns).jumps, 5); eq(session(ns).jumpStreak, 5)
end)

---------------------------------------------------------------------------
-- Streaks
---------------------------------------------------------------------------
test("jumps within 1.5 seconds of each other make a streak", function()
    local ns = boot()
    Jump(4, 1.5)
    eq(session(ns).jumpStreak, 4); eq(mine(ns).bestStreak, 4)
end)

test("a longer gap starts a new streak and the best one is kept", function()
    local ns = boot()
    Jump(3, 1); Tick(1.6); Jump(2, 1)
    eq(ns.Jumps:CurrentStreak(), 2)
    eq(session(ns).jumpStreak, 3); eq(mine(ns).bestStreak, 3)
    Tick(5); eq(ns.Jumps:CurrentStreak(), 0)
end)

test("a run's best streak counts only the jumps made in it", function()
    local ns = boot()
    Jump(3, 1); ns.Session:StartRun("Farm", "manual"); Tick(1); Jump(2, 1)
    eq(ns.Session:ActiveRun().stats.jumpStreak, 2); eq(session(ns).jumpStreak, 5)
end)

test("a filtered press does not break a streak", function()
    local ns = boot()
    Jump(2, 1); Tick(0.5); mock.falling = true; Jump(); mock.falling = false; Tick(0.5); Jump()
    eq(session(ns).jumpStreak, 3)
end)

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
test("the lifetime total is kept by GUID and survives a relog", function()
    local ns = boot(); Jump(5, 2)
    eq(ns.char.guid, "Player-1")
    ns = relog(60); Jump(2, 2)
    eq(mine(ns).jumps, 7); eq(session(ns).jumps, 7)
end)

test("a renamed character keeps its lifetime jumps", function()
    boot(); Jump(5, 2)
    mock.playerName = "Vannrenamed"
    local ns = relog(4000)
    eq(mine(ns).jumps, 5); eq(ns.Jumps:Mine(), mine(ns))
end)

test("saved data from before jumps loads cleanly", function()
    local ns = boot(function()
        local old = { xp = { kill = 5, quest = 0, other = 0 }, gold = { loot = 0, vendor = 0, quest = 0, mail = 0, other = 0, spent = 0 },
            kills = 1, loot = { count = 0, notable = {} }, honor = 0, honorKills = 0, killingBlows = 0, rankPoints = 0, rep = {} }
        _G.TacoSeshDB = { version = 2, characters = { ["Vann-Stormrage"] = { class = "MAGE", level = 20,
            sessions = { { start = 1, stop = 100, played = 99, stats = old, runs = { { name = "X", kind = "manual", start = 1, stop = 50, played = 49, stats = {} } } } },
        } } }
    end)
    local s = ns.char.sessions[1]
    eq(s.stats.jumps, 0); eq(s.stats.jumpStreak, 0); eq(s.runs[1].stats.jumps, 0)
    Jump(); eq(mine(ns).jumps, 1)
    ns.History:Toggle(); ns.History:Select(2); ns.History:SetTab("jumps")
    ok(listText(ns.History.breakdown):find("No jumps in this session.", 1, true), listText(ns.History.breakdown))
end)

test("damaged jump counts in a saved record are repaired", function()
    local ns = boot(function()
        _G.TacoSeshDB = { characters = { ["Vann-Stormrage"] = { class = "MAGE", level = 20, sessions = { { start = 1, stop = 100, played = 99,
            stats = { jumps = 3.7, jumpStreak = 9 }, runs = { { name = "X", kind = "manual", start = 1, played = 9, stats = { jumps = -4, jumpStreak = -1 } } } } } } } }
    end)
    local s = ns.char.sessions[1]
    eq(s.stats.jumps, 3); eq(s.stats.jumpStreak, 3); eq(s.runs[1].stats.jumps, 0); eq(s.runs[1].stats.jumpStreak, 0)
end)

test("a damaged lifetime record is repaired", function()
    local ns = boot(function() _G.TacoSeshDB = { jumpers = { ["Player-1"] = { jumps = "x", bestStreak = "inf" } } } end)
    Jump(); eq(mine(ns).jumps, 1); eq(mine(ns).bestStreak, 1)
end)

---------------------------------------------------------------------------
-- Where they show
---------------------------------------------------------------------------
test("the history window has a Jumps tab with the record's and the lifetime numbers", function()
    local ns = boot(function() _G.TacoSeshDB = { jumpers = { ["Player-1"] = { jumps = 1000, bestStreak = 30 } } } end)
    ns.Session:Current().played = 3600
    Jump(6, 1)
    local H = ns.History
    H:Toggle(); H:SetTab("jumps"); H:Refresh()
    eq(plain(H.tabs.jumps.name:GetText()), "Jumps")
    eq(plain(H.tabs.jumps.value:GetText()), "6/hr")
    eq(listText(H.breakdown), "This session\nJumps | 6 | 6/hr\nBest streak | 6") -- lifetime is about all time
    eq(plain(H.record.number:GetText()), "6")
    H:GoRange()
    eq(listText(H.breakdown), "Jumps\nJumps | 6 | 6/hr\nBest streak | 6\nLifetime\nJumps | 1,006\nBest streak | 30")
end)

test("another character's lifetime numbers come from its GUID", function()
    local ns = boot()
    ns.db.characters["Alt-Stormrage"] = { class = "HUNTER", guid = "Player-2",
        sessions = { { start = 1, stop = 100, played = 3600, stats = ns.Stats.New(), runs = {} } } }
    ns.db.jumpers["Player-2"] = { jumps = 9, bestStreak = 3 }
    local H = ns.History
    H:Toggle(); H:SetCharacter("Alt-Stormrage"); H:SetTab("jumps")
    eq(listText(H.breakdown), "No jumps in this session.\nLifetime\nJumps | 9\nBest streak | 3")
    H:Select(1); eq(listText(H.breakdown), "No jumps in this session.")
end)

test("the gold tab's rate fits: one coin", function()
    local ns = boot(); local st = ns.Session:Current()
    st.played, st.stats.gold.loot = 3600, 451234
    ns.History:Toggle(); ns.History:Refresh()
    eq(plain(ns.History.tabs.gold.value:GetText()), "45g/hr")
end)

test("a character without a GUID on file shows no lifetime numbers", function()
    local ns = boot()
    ns.db.characters["Alt-Stormrage"] = { class = "HUNTER", sessions = { { start = 1, stop = 100, played = 3600, stats = ns.Stats.New(), runs = {} } } }
    ns.db.characters["Alt-Stormrage"].sessions[1].stats.jumps = 4
    local H = ns.History
    H:Toggle(); H:SetCharacter("Alt-Stormrage"); H:SetTab("jumps")
    eq(listText(H.breakdown), "Jumps\nJumps | 4 | 4/hr\nBest streak | 0")
    H:Select(1); eq(listText(H.breakdown), "This session\nJumps | 4 | 4/hr\nBest streak | 0")
end)

test("the live tooltip has a Jumps card once there are jumps", function()
    local ns = boot(); ns.Session:Current().played = 3600
    local f = ns.LiveWindow.frame
    Tick(1); f:GetScript("OnEnter")(f)
    ok(not tipText(ns):find("Jumps"))
    Jump(3, 1); ns.LiveTooltip:Refresh()
    eq(tipCard(ns, "jumps"), "Jumps | 3\n3/hr | The only session with jumps\nBest streak | 3\nLifetime | 3\nBest ever | 3")
end)
