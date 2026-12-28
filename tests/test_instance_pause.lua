-- Pause, play and stop in a dungeon or raid: every coin, kill and second counts once, whatever is paused
-- while the player is in, out, dead or reloading.
local ANTUSUL, THEKA = 595, 596
local MAP = { ["Hyjal Summit"] = 2981, ["Zul'Farrak"] = 209, ["Molten Core"] = 409, Uldaman = 70 }

local function cur(ns) return ns.Session:Current() end
local function run(ns) return ns.Session:ActiveRun() end
local function runs(ns) return cur(ns).runs end

local function quiet()
    for _, t in ipairs(mock.tickers) do if t.interval < 60 then t:Cancel() end end
end
local function enter(name, kind)
    name = name or "Zul'Farrak"
    mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID = true, kind or "party", name, MAP[name]
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
end
local function leave()
    mock.inInstance, mock.instanceType, mock.mapID = false, "none", nil
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
end
local function reset() FireEvent("CHAT_MSG_SYSTEM", "Zul'Farrak has been reset.") end
local function kill(id, name) FireEvent("ENCOUNTER_END", id, name or "Boss", 1, 5, 1, {}) end
local function inside(name, kind)
    local ns = boot()
    enter(name, kind)
    return ns
end
local function clear(ns)
    for _, boss in ipairs(ns.BossData[209].bosses) do
        if boss.encounter and not boss.rare then Tick(10); kill(boss.encounter, boss.name) end
    end
end
local function entry(ns, r) return { kind = "run", record = r, session = cur(ns) } end
local function finished(ns, r) return ns.HistoryData.Finished(entry(ns, r)) end
local function result(ns, r) return ns.HistoryData.ResultText(entry(ns, r)) end
local function page(ns, r)
    local out = {}
    local entries = ns.HistoryData.Entries(ns.char, true)
    for _, e in ipairs(entries) do
        if e.record == r then
            for _, row in ipairs(ns.HistoryData.RunPage(entries, e)) do out[#out + 1] = plain((row.text or "") .. (row.value and " | " .. row.value or "")) end
        end
    end
    return table.concat(out, "\n")
end
local function say(text) mock.printed = {}; SlashCmdList.TACOSESH(text); return table.concat(mock.printed, "\n") end

---------------------------------------------------------------------------
-- The pause itself
---------------------------------------------------------------------------
test("dungeon and raid runs can be paused, a battleground can't", function()
    for _, c in ipairs({ { "Zul'Farrak", "party" }, { "Molten Core", "raid" } }) do
        local ns = inside(c[1], c[2])
        Tick(100); eq(ns.Session:PauseRun(), run(ns)); eq(run(ns).paused, true); eq(ns.Session:PauseRun(), nil)
        Tick(200); ns:Fire("XP", "kill", 5); ns.Session:Tick()
        eq(run(ns).played, 100); eq(cur(ns).zones.instance.played, 200); eq(cur(ns).zones.instance.xp, 5)
        eq(ns.Session:ResumeRun(), run(ns)); Tick(10); ns.Session:Tick(); eq(run(ns).played, 110); eq(run(ns).wasPaused, true)
    end
    local ns = inside("Warsong Gulch", "pvp")
    eq(ns.Session:PauseRun(), nil); eq(run(ns).paused, nil)
    ok(say("run pause"):find("A battleground run can't be paused.", 1, true)); ok(say("run resume"):find("A battleground run can't be paused.", 1, true))
end)

test("a death inside and the way back keep the pause", function()
    local ns = inside()
    Tick(100); ns.Session:PauseRun(); FireEvent("PLAYER_DEAD"); mock.ghost = true; leave(); Tick(60)
    enter(); mock.ghost = false; FireEvent("PLAYER_UNGHOST"); Tick(40); ns.Session:Tick()
    eq(run(ns).paused, true); eq(run(ns).played, 100); eq(run(ns).stats.deaths, 0); eq(#runs(ns), 1)
end)

test("bosses still tick off while paused, with the run's time", function()
    local ns = inside()
    Tick(100); ns.Session:PauseRun(); Tick(500); kill(ANTUSUL, "Antu'sul"); Tick(200); kill(THEKA, "Theka the Martyr")
    local list = ns.Bosses:List(run(ns))
    eq(list.killed, 2)
    local kills = run(ns).bosses.kills
    eq(kills["e" .. ANTUSUL].at, 100); eq(kills["e" .. THEKA].at, 100)
    local order = ns.HistoryData.BossKills(entry(ns, run(ns)))
    eq(order[1].name, "Antu'sul"); eq(order[2].name, "Theka the Martyr")
end)

test("a boss that dies again while paused starts the list over, as unpaused; the same report twice doesn't", function()
    local ns = inside()
    Tick(100); ns.Session:PauseRun(); Tick(5); kill(ANTUSUL); Tick(5); kill(ANTUSUL); kill(THEKA)
    eq(ns.Bosses:List(run(ns)).killed, 2)
    Tick(100); kill(ANTUSUL)
    eq(ns.Bosses:List(run(ns)).killed, 1)
end)

---------------------------------------------------------------------------
-- Records
---------------------------------------------------------------------------
test("a paused full clear is a full clear, but its time doesn't count", function()
    local ns = inside()
    clear(ns); ns.Session:StopRun(); leave(); reset()
    enter(); Tick(5); ns.Session:PauseRun(); Tick(500); ns.Session:ResumeRun(); clear(ns); ns.Session:StopRun()
    local a, b = runs(ns)[1], runs(ns)[2]
    eq(finished(ns, a), true); eq(finished(ns, b), false); eq(result(ns, a), ", full clear"); eq(result(ns, b), ", full clear")
    local entries = ns.HistoryData.Entries(ns.char, true)
    local s = ns.HistoryData.PlaceSummary(entries, entry(ns, a))
    eq(s.runs, 2); eq(s.timed, 1); eq(s.best, a.played); eq(s.average, a.played)
    local text = page(ns, b)
    ok(text:find("Result | Full clear", 1, true), text); ok(text:find("Paused, so its time doesn't count.", 1, true), text)
    ok(not text:find("average |", 1, true) or not text:find("Against your average", 1, true), text)
    ok(not page(ns, a):find("Paused", 1, true))
    -- And in the archive.
    ns.Session.HISTORY_CAP = 0; ns.Session:NewSession()
    for _, p in pairs(ns.char.archive.places) do eq(p.runs, 2); eq(p.timed, 1); eq(p.best, a.played) end
end)

test("cleared while paused from the first second is still a full clear", function()
    local ns = inside()
    ns.Session:PauseRun(); clear(ns); ns.Session:StopRun()
    eq(runs(ns)[1].played, 0); eq(result(ns, runs(ns)[1]), ", full clear"); eq(finished(ns, runs(ns)[1]), false)
end)

test("a paused run that wasn't cleared keeps its boss count", function()
    local ns = inside()
    kill(ANTUSUL); ns.Session:PauseRun(); ns.Session:ResumeRun(); Tick(60); ns.Session:StopRun()
    ok(result(ns, runs(ns)[1]):find("^, 1 of %d bosses$"), result(ns, runs(ns)[1]))
end)

test("a pause after leaving for good says nothing about the clear before it", function()
    for _, finish in ipairs({ function() Tick(700) end, function(ns) ns.Session:StopRun() end, reset }) do
        local ns = inside()
        clear(ns); leave(); ns.Session:PauseRun(); Tick(20); finish(ns)
        eq(finished(ns, runs(ns)[1]), true)
    end
end)

test("after a split only the paused part is left out", function()
    local ns = inside()
    ns.Session:PauseRun(); Tick(30); ns.Session:ResumeRun(); clear(ns); leave(); Tick(70); enter(); clear(ns); ns.Session:StopRun()
    eq(#runs(ns), 2); eq(finished(ns, runs(ns)[1]), false); eq(finished(ns, runs(ns)[2]), true); eq(runs(ns)[2].wasPaused, nil)
end)

---------------------------------------------------------------------------
-- Stop, then play again
---------------------------------------------------------------------------
test("play inside a dungeon or raid starts a run of it, and outside a manual one", function()
    for _, c in ipairs({ { "Zul'Farrak", "party", "dungeon" }, { "Molten Core", "raid", "raid" }, { "Warsong Gulch", "pvp", "manual" }, { "Arena", "arena", "manual" } }) do
        local ns = inside(c[1], c[2])
        ns.LiveWindow:Refresh()
        if run(ns) then ns.LiveWindow.stopButton:Click("LeftButton") end
        if run(ns) then ns.Session:StopRun() end -- no buttons in a battleground
        ns.LiveWindow:Refresh(); eq(ns.LiveWindow.playButton:IsVisible(), true)
        mock.printed = {}
        ns.LiveWindow.playButton:Click("LeftButton")
        eq(run(ns).kind, c[3]); if c[3] ~= "manual" then eq(run(ns).name, c[1]); ok(table.concat(mock.printed):find("Run started: " .. c[1], 1, true)) end
    end
end)

test("a run that joined midway has the earlier kills without times, and is no full clear and no record", function()
    for _, before in ipairs({ true, false }) do
        local ns = inside()
        if before then Tick(10); kill(ANTUSUL) end
        Tick(300); ns.Session:StopRun(); Tick(20); ns.Session:StartHere()
        eq(#runs(ns), 2); eq(run(ns).played, 0); eq(ns.Bosses:List(run(ns)).killed, before and 1 or 0)
        if before then eq(run(ns).bosses.kills["e" .. ANTUSUL].at, nil); eq(runs(ns)[1].bosses.kills["e" .. ANTUSUL].at, 10) end
        Tick(100) -- the way things go: the rest dies
        for _, boss in ipairs(ns.BossData[209].bosses) do
            if boss.encounter and not boss.rare and not (before and boss.encounter == ANTUSUL) then Tick(10); kill(boss.encounter, boss.name) end
        end
        ns.Session:StopRun()
        eq(finished(ns, runs(ns)[2]), false, tostring(before)); eq(result(ns, runs(ns)[2]), "", tostring(before))
        eq(runs(ns)[1].openInstance, nil)
    end
end)

test("so is one played after a reload, a new session or a manual run in between", function()
    for i, way in ipairs({
        function(ns) ns.Session:StopRun(); return relog(0) end,
        function(ns) ns.Session:StopRun(); return relog(300) end,
        function(ns) ns.Session:StopRun(); ns.Session:NewSession(); return ns end,
        function(ns) ns.Session:StopRun(); ns.Session:StartHere(); ns.Session:NewSession(); return ns end,
        function(ns) say("run Herbs"); say("run stop"); ns.Session:StartHere(); return ns end,
        function(ns) ns.Session:StopRun(); FireEvent("ZONE_CHANGED_NEW_AREA"); return ns end,
    }) do
        local ns = inside()
        Tick(300); ns = way(ns)
        if not run(ns) then ns.Session:StartHere() end
        eq(run(ns).kind, "dungeon", "way " .. i); clear(ns)
        local r = run(ns); ns.Session:StopRun()
        eq(finished(ns, r), false, "way " .. i); eq(result(ns, r), "", "way " .. i)
    end
end)

test("stopped, out and back in: a clear of what may be the same instance doesn't count, one of a new instance does", function()
    -- Nothing had died, and no reset was seen: it may be the same instance.
    local ns = inside(); Tick(300); ns.Session:StopRun(); leave(); Tick(20); enter(); clear(ns)
    local r = run(ns); ns.Session:StopRun(); eq(finished(ns, r), false)
    -- A reset was seen.
    ns = inside(); Tick(300); ns.Session:StopRun(); leave(); reset(); enter(); clear(ns)
    r = run(ns); ns.Session:StopRun(); eq(finished(ns, r), true)
    -- All had died, and dies again: it was reset.
    ns = inside(); clear(ns); ns.Session:StopRun(); leave(); Tick(20); enter(); clear(ns)
    r = run(ns); ns.Session:StopRun(); eq(finished(ns, r), true)
    -- Another dungeon has nothing to do with it.
    ns = inside("Uldaman"); Tick(300); ns.Session:StopRun(); leave(); enter(); clear(ns)
    r = run(ns); ns.Session:StopRun(); eq(finished(ns, r), true)
end)

test("a run after a reset that ended the one before counts in full", function()
    local ns = inside(); Tick(300); leave(); reset(); enter(); clear(ns)
    local r = run(ns); ns.Session:StopRun(); eq(r.partial, nil); eq(finished(ns, r), true)
end)

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
test("old records count as before, and damaged marks don't matter", function()
    local ns = inside(); clear(ns); ns.Session:StopRun()
    local r = runs(ns)[1]
    r.wasPaused, r.pausedFor, r.partial, r.openInstance = nil, nil, nil, nil
    eq(finished(ns, r), true)
    for _, bad in ipairs({ "yes", 1, {}, false, "100" }) do
        ns = inside(); Tick(100); kill(ANTUSUL); leave(); Tick(20); enter(); Tick(10)
        r = run(ns); FireEvent("PLAYER_LOGOUT")
        r.paused, r.wasPaused, r.pausedFor, r.openInstance = bad, bad, bad, bad
        r.visit.wasPaused, r.visit.pausedFor, r.visit.before.wasPaused, r.visit.before.pausedFor = bad, bad, bad, bad
        ns.ready = false; ns = relog(0); eq(run(ns).paused, nil); eq(run(ns).wasPaused, nil); eq(run(ns).openInstance, nil)
        Tick(300); kill(ANTUSUL); ns.Session:NewSession(); ns = relog(0)
    end
end)

test("a run paused in an older version is marked", function()
    local ns = boot(); ns.Session:StartRun("Herbs", "manual"); ns.Session:PauseRun()
    run(ns).wasPaused, run(ns).pausedFor = nil, nil
    ns = relog(0); eq(run(ns).paused, true); eq(run(ns).wasPaused, true)
end)

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function press(LW, over)
    LW.badge._over = over
    LW.frame:GetScript("OnMouseDown")(LW.frame, "LeftButton"); LW.frame:GetScript("OnMouseUp")(LW.frame, "LeftButton")
    LW.badge._over = false
end

test("the dungeon's line: pause, stop and the fold side by side", function()
    local ns = inside()
    local LW, L = ns.LiveWindow, ns.LiveWindow.lines
    local toggles = 0
    ns.History.Toggle = function() toggles = toggles + 1 end
    Tick(720); LW:Refresh()
    eq(LW.pauseButton:IsVisible() and LW.stopButton:IsVisible(), true); eq(LW.nameButton:IsVisible(), false); eq(LW.playButton:IsVisible(), false)
    eq(plain(L.run:GetText()), "Zul'Farrak"); eq(plain(L.runCount:GetText()), "0/8"); eq(plain(L.runTime:GetText()), "12m")
    LW.pauseButton:Click("LeftButton")
    eq(run(ns).paused, true); eq(plain(L.runTime:GetText()), "Paused 12m"); eq(LW.foldOpen:IsShown(), true, "the click folds nothing")
    ok(L.run:GetText():find(ns.Theme:Code("text.liveMuted"), 1, true)); ok(L.runTime:GetText():find(ns.Theme:Code("controls.pauseIcon"), 1, true))
    Tick(1); press(LW, true); eq(LW.foldClosed:IsShown(), true)
    LW.pauseButton:Click("LeftButton"); eq(run(ns).paused, nil); eq(LW.foldClosed:IsShown(), true)
    press(LW, true); eq(LW.foldClosed:IsShown(), true, "a double click's second click")
    Tick(1); LW.stopButton:Click("LeftButton"); eq(run(ns), nil); eq(LW.playButton:IsVisible(), true); eq(toggles, 0)
end)

test("outside for a moment, the line, the buttons and the run's numbers stay", function()
    local ns = inside()
    ns:Fire("XP", "kill", 700); leave(); Tick(120); ns.LiveWindow:Refresh()
    local LW = ns.LiveWindow
    eq(LW:Shown(), run(ns)); eq(LW.badge:IsShown(), true); eq(LW.pauseButton:IsVisible(), true)
    LW.pauseButton:Click("LeftButton"); eq(plain(LW.lines.runTime:GetText()), "Paused 2m")
    Tick(700); LW:Refresh(); eq(LW:Shown(), cur(ns)); eq(LW.playButton:IsVisible(), true)
end)

test("everything on the line fits, in every theme and with a wide font; the word goes before the count", function()
    for _, name in ipairs({ "Zul'Farrak", "Temple of Atal'Hakkar" }) do
        local ns = inside(); quiet(); run(ns).name = name; mock.instanceName = name
        local LW, L = ns.LiveWindow, ns.LiveWindow.lines
        ns.Session:Tick(); run(ns).played = 4320; clear(ns); run(ns).played = 4320; run(ns).stats.xp.kill = 17784; ns.Session:PauseRun()
        for _, t in ipairs(ns.Theme:List()) do
            ns.Theme:SetTheme(t.key)
            for _, wide in ipairs({ 0.85, 1, 1.2 }) do
                local old = {}
                for _, k in ipairs({ "run", "runTime", "runCount", "compactLeft", "compactRight" }) do
                    local fs = L[k]; old[k] = rawget(fs, "GetStringWidth"); local base = fs.GetStringWidth
                    fs.GetStringWidth = function(self) return base(self) * wide end
                end
                local label = name .. " " .. t.key .. " " .. wide
                LW:SetCompact(false)
                local used = 14 + L.run._width + 8 + L.runCount:GetStringWidth() + 8 + L.runTime:GetStringWidth() + 3 + 30
                ok(used <= 208, label .. ": " .. used); eq(plain(L.runCount:GetText()), "8/8", label); ok(plain(L.runTime:GetText()):find("1h 12m", 1, true), label)
                ok(L.run._width >= 40, label .. ": name " .. L.run._width)
                LW:SetCompact(true)
                local text = plain(L.compactLeft:GetText())
                ok(text:find("8/8", 1, true) and text:find("1h 12m", 1, true), label .. ": " .. text)
                ok(L.compactLeft:GetStringWidth() + 6 + L.compactRight:GetStringWidth() + 36 <= 204, label .. ": " .. text)
                eq(LW.pauseButton:IsVisible() and LW.stopButton:IsVisible(), true); eq(LW.nameButton:IsVisible(), false)
                for k, f in pairs(old) do L[k].GetStringWidth = f end
                for _, k in ipairs({ "run", "runTime", "runCount", "compactLeft", "compactRight" }) do if not old[k] then L[k].GetStringWidth = nil end end
            end
        end
    end
end)

local function past(ns, name, kind, map)
    local s = { start = mock.clock - 86400, stop = mock.clock - 82800, played = 3600, startLevel = 20, endLevel = 20, stats = ns.Stats.New(), runs = {} }
    local x = { name = name, kind = kind, start = s.start, stop = s.stop, played = 3600, away = 0, stats = ns.Stats.New(), bosses = { map = map, kills = {} } }
    x.stats.xp.kill = 1000; s.runs[1] = x
    table.insert(ns.char.sessions, 1, s)
end

test("the tooltip is about the dungeon run, against earlier runs of the place, and keeps the fold hint", function()
    local ns = boot(function(m) m.level = 20 end); past(ns, "Zul'Farrak", "dungeon", 209)
    ns:Fire("XP", "kill", 9000); Tick(600); enter(); Tick(3600); ns:Fire("XP", "kill", 2000)
    ns.LiveTooltip:Show(ns.LiveWindow.frame)
    local tip = tipText(ns)
    ok(tip:find("^Zul'Farrak | Played 1h 0m\nSession played 1h 10m\n"), tip); ok(tip:find("Experience | +2,000\n2,000/hr | 33% above usual", 1, true), tip)
    ok(tip:find("Click the dungeon's name to hide its bosses", 1, true), tip); ok(not tip:find("rename", 1, true), tip)
    ns.Session:PauseRun(); ns.LiveTooltip:Refresh(); tip = tipText(ns)
    ok(tip:find("Run paused. Click its name to hide its bosses", 1, true), tip)
    leave(); ns.LiveTooltip:Refresh(); tip = tipText(ns); ok(tip:find("Run paused$"), tip)
end)

---------------------------------------------------------------------------
-- Farming an instance over and over
---------------------------------------------------------------------------
-- Coin, and an item worth half as much.
local function loot(ns, copper)
    ns:Fire("GOLD", "loot", copper); ns:Fire("LOOT", "[Pelt]", 1, 3); ns:Fire("LOOT_VALUE", copper / 2, ns.Session:Sets())
end
local GOLD = { tab = "gold", perHour = true, scope = "runs" }
local function runEntries(ns)
    local out, all = {}, ns.HistoryData.Entries(ns.char, true)
    for _, e in ipairs(all) do if e.kind == "run" then out[#out + 1] = e end end
    return out, all
end

test("stop and play over and over in one instance: each is its own run, next to the automatic ones", function()
    local ns = inside() -- an automatic one
    Tick(600); loot(ns, 1000)
    for i = 2, 4 do
        ns.Session:StopRun(); Tick(30); loot(ns, 7) -- between runs: the session's
        ns.Session:StartHere(); Tick(600 * i); loot(ns, 1000 * i); ns.Session:Tick()
    end
    ns.Session:StopRun(); leave(); reset(); enter(); Tick(600); loot(ns, 5000); ns.Session:StopRun()
    local want, total = { 1000, 2000, 3000, 4000, 5000 }, 0
    eq(#runs(ns), 5)
    for i, r in ipairs(runs(ns)) do
        eq(r.stats.gold.loot, want[i]); eq(ns.Stats.FarmValue(r.stats), want[i] * 1.5); eq(r.stats.loot.count, 1); eq(r.played, ({ 600, 1200, 1800, 2400, 600 })[i]); eq(r.kind, "dungeon")
        total = total + r.stats.gold.loot
    end
    eq(cur(ns).stats.gold.loot, total + 3 * 7)
    local list, all = runEntries(ns)
    eq(#ns.HistoryData.Peers(all, list[1], GOLD), 5)
    eq(ns.HistoryData.PlaceSummary(all, list[3]).runs, 5)
    for _, e in ipairs(list) do eq(ns.HistoryData.PlaceName(e), ns.HistoryData.PlaceName(list[1])) end
end)

test("partial and paused runs count in the gold per hour, with the pause left out of their clock", function()
    local ns = inside()
    Tick(1200); loot(ns, 12000); ns.Session:StopRun() -- 36000 an hour, nothing killed
    ns.Session:StartHere(); Tick(600); ns.Session:PauseRun(); Tick(3000); loot(ns, 999); ns.Session:ResumeRun(); Tick(600); loot(ns, 24000)
    ns.Session:StopRun() -- 72000 an hour, joined midway and paused
    local list, all = runEntries(ns)
    local D, a, b = ns.HistoryData, list[1], list[2]
    if a.record.wasPaused then a, b = b, a end
    eq(b.record.partial, true); eq(b.record.wasPaused, true); eq(b.record.played, 1200)
    eq(D.Value(a, GOLD), 36000); eq(D.Value(b, GOLD), 72000)
    local peers = D.Peers(all, a, GOLD)
    eq(#peers, 2); eq((D.Usual(peers, GOLD)), 54000)
    ok(D.Rank(b, GOLD, peers):find("^Your best of 2 "), D.Rank(b, GOLD, peers))
    eq(D.PlaceSummary(all, a).timed, 0)
end)

test("a stopped run stays stopped inside, through reloads, relogs and zone events, until the player has been out", function()
    for i, stay in ipairs({
        function() return relog(0) end,
        function() return relog(300) end,
        function(ns) FireEvent("ZONE_CHANGED_NEW_AREA"); return ns end,
        function() return relog(0) end,
        function(ns) ns.Session:NewSession(); ns.Session:NewSession(); ns.Session:CheckInstance(); return ns end,
    }) do
        local ns = inside()
        Tick(300); loot(ns, 100); ns.Session:StopRun(); Tick(10)
        ns = stay(ns); FireEvent("PLAYER_ENTERING_WORLD", false, true); Tick(50); loot(ns, 9)
        ns = stay(ns); Tick(50); ns.Session:Tick()
        eq(run(ns), nil, "way " .. i)
        leave(); Tick(5); enter()
        eq(run(ns) and run(ns).kind, "dungeon", "way " .. i); eq(run(ns).played, 0)
    end
    -- Offline for long is a new session, with its own run.
    local ns = inside(); Tick(300); ns.Session:StopRun(); ns = relog(3600)
    eq(run(ns).kind, "dungeon")
    -- Another dungeon isn't the stopped one.
    ns = inside(); Tick(300); ns.Session:StopRun(); enter("Uldaman"); eq(run(ns).name, "Uldaman")
end)

test("a manual run started inside goes on through a reload and zone events", function()
    local ns = inside()
    Tick(300); say("run Herbs"); Tick(20); FireEvent("ZONE_CHANGED_NEW_AREA"); ns = relog(0); Tick(20); ns.Session:Tick()
    eq(run(ns).name, "Herbs"); eq(run(ns).played, 40)
end)

test("the farm loop: out, reset, in; each run has its own gold and the card starts from zero", function()
    for i, way in ipairs({
        function() leave(); Tick(60); reset(); Tick(20); enter() end,
        function(ns) ns.Session:StopRun(); Tick(10); leave(); Tick(50); reset(); Tick(20); enter() end,
        function(ns) leave(); Tick(60); ns.Session:StopRun(); reset(); Tick(20); enter() end,
        function(ns) leave(); Tick(60); ns.Session:StopRun(); Tick(20); reset(); enter() end,
        function() leave(); Tick(60); enter(); reset() end, -- the message comes late
        function(ns) ns.Session:PauseRun(); leave(); Tick(60); reset(); enter() end,
    }) do
        local ns = inside()
        for n = 1, 3 do
            Tick(900); kill(ANTUSUL); loot(ns, 1000 * n); ns.Session:Tick()
            way(ns)
            eq(#runs(ns), n + 1, "way " .. i)
            local r = run(ns)
            eq(r.played, 0, "way " .. i); eq(r.stats.gold.loot, 0); eq(r.paused, nil); eq(ns.Bosses:List(r).killed, 0)
            ns.LiveWindow:Refresh()
        end
        for n = 1, 3 do eq(runs(ns)[n].played, 900, "way " .. i); eq(runs(ns)[n].stats.gold.loot, 1000 * n) end
        clear(ns); local r = run(ns); ns.Session:StopRun(); eq(finished(ns, r), true, "way " .. i)
    end
end)

test("a new session inside goes on with the pause, and a run that was ever paused keeps its mark", function()
    for _, resumed in ipairs({ false, true }) do
        local ns = inside()
        Tick(100); ns.Session:PauseRun(); Tick(500)
        if resumed then ns.Session:ResumeRun() end
        ns.Session:NewSession(); Tick(50); loot(ns, 100); ns.Session:Tick()
        local r = run(ns)
        eq(r.paused, not resumed or nil); eq(r.played, resumed and 50 or 0); eq(r.stats.gold.loot, resumed and 100 or 0)
        eq(cur(ns).played, 50); eq(cur(ns).stats.gold.loot, 100)
        ns.Session:ResumeRun(); clear(ns); ns.Session:StopRun()
        eq(result(ns, r), ", full clear"); eq(finished(ns, r), false)
    end
    -- Playing again after a stop is a fresh start.
    local ns = inside(); ns.Session:PauseRun(); ns.Session:StopRun(); ns.Session:StartHere()
    eq(run(ns).paused, nil); eq(run(ns).wasPaused, nil)
end)

local function die() FireEvent("PLAYER_DEAD"); mock.ghost = true; leave() end
test("dying and running back after a stop doesn't start a run; being raised outside is a trip out", function()
    local ns = inside(); kill(ANTUSUL); ns.Session:StopRun(); die(); Tick(60)
    FireEvent("ZONE_CHANGED_NEW_AREA"); enter(); eq(run(ns), nil); mock.ghost = false; FireEvent("PLAYER_UNGHOST"); eq(run(ns), nil)
    ns.Session:StartHere(); eq(run(ns).partial, true); eq(ns.Bosses:List(run(ns)).killed, 1)
    -- Stopped on the way back.
    ns = inside(); kill(ANTUSUL); die(); ns.Session:StopRun(); enter(); eq(run(ns), nil); mock.ghost = false
    -- Raised by the spirit healer.
    ns = inside(); kill(ANTUSUL); ns.Session:StopRun(); die(); Tick(5); mock.ghost = false; FireEvent("PLAYER_UNGHOST")
    enter(); eq(run(ns).kind, "dungeon"); eq(run(ns).partial, nil)
end)

local function others(ns)
    for _, boss in ipairs(ns.BossData[209].bosses) do
        if boss.encounter and not boss.rare and boss.encounter ~= ANTUSUL then Tick(100); kill(boss.encounter, boss.name) end
    end
end
test("a run after a stop and a trip out is no clear when its bosses died in two instances", function()
    for i, way in ipairs({
        function() end,
        function() return relog(0) end,
        function(ns) ns.Session:StopRun(); leave(); Tick(20); enter(); return ns end, -- remembered through a run that killed nothing
    }) do
        local ns = inside(); kill(ANTUSUL); Tick(300); ns.Session:StopRun(); leave(); Tick(20); enter()
        ns = way(ns) or ns
        others(ns); leave(); Tick(60); enter(); Tick(100); kill(ANTUSUL)
        local r = run(ns); ns.Session:StopRun(); eq(finished(ns, r), false, "way " .. i); eq(result(ns, r):find("full clear"), nil, "way " .. i)
    end
    -- The boss died before any trip: the instance was new, so a later trip doesn't matter.
    local ns = inside(); kill(ANTUSUL); Tick(300); ns.Session:StopRun(); leave(); Tick(20); enter()
    Tick(10); kill(ANTUSUL); leave(); Tick(20); enter(); others(ns)
    local r = run(ns); ns.Session:StopRun(); eq(finished(ns, r), true)
end)

test("out for more than half an hour after a stop, the instance is a new one", function()
    for _, c in ipairs({ { 1700, false }, { 1900, true } }) do
        local ns = inside(); Tick(300); ns.Session:StopRun(); leave(); Tick(c[1]); FireEvent("ZONE_CHANGED_NEW_AREA"); enter(); clear(ns)
        local r = run(ns); ns.Session:StopRun(); eq(finished(ns, r), c[2], c[1])
    end
end)

test("the ghost flag may come after the zone change", function()
    for _, stopped in ipairs({ true, false }) do
        local ns = inside(); kill(ANTUSUL)
        if stopped then ns.Session:StopRun() end
        FireEvent("PLAYER_DEAD"); mock.dead.player = true; leave()
        mock.ghost, mock.dead.player = true, nil; FireEvent("PLAYER_ALIVE"); Tick(60); enter()
        if stopped then eq(run(ns), nil) else eq(run(ns).visit, nil); eq(#runs(ns), 1) end
    end
end)

test("a body from the run before a stop is no kill with a time; a death is", function()
    for _, body in ipairs({ true, false }) do
        local ns = inside("Hyjal Summit");
        local bosses = ns.BossData[2981].bosses
        local function die(b) if b.encounter then kill(b.encounter, b.name) else ns.Bosses:OnDeadCreature(b.npc, nil, "died") end end
        Tick(100); die(bosses[1]); Tick(100); ns.Session:StopRun(); leave(); Tick(20); enter("Hyjal Summit"); Tick(5)
        if body then ns.Bosses:OnDeadCreature(bosses[1].npc, nil, "target") else die(bosses[1]) end
        for i = 2, #bosses do Tick(100); die(bosses[i]) end
        local r = run(ns); ns.Session:StopRun(); eq(finished(ns, r), not body)
    end
end)
