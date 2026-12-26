-- Time spent away from the keyboard: counted beside the played time, and left out of the rates.
local function cur(ns) return ns.Session:Current() end
local function run(ns) return ns.Session:ActiveRun() end

local function setAway(v)
    mock.away = v
    FireEvent("PLAYER_FLAGS_CHANGED", "player")
end

local function enter(name, kind)
    mock.inInstance, mock.instanceType, mock.instanceName = true, kind or "party", name
    FireEvent("ZONE_CHANGED_NEW_AREA")
end

local function leave()
    mock.inInstance, mock.instanceType, mock.instanceName = false, "none", nil
    FireEvent("ZONE_CHANGED_NEW_AREA")
end

test("away and back between two heartbeats", function()
    local ns = boot()
    Tick(10); setAway(true)
    Tick(20); setAway(false)
    Tick(30)
    eq(cur(ns).played, 60); eq(cur(ns).away, 20); eq(ns.Stats.Active(cur(ns)), 40)
end)

test("away across heartbeats", function()
    local ns = boot()
    Tick(50); setAway(true)
    Tick(150); setAway(false)
    Tick(100)
    eq(cur(ns).played, 300); eq(cur(ns).away, 150)
end)

test("another player's flag changes nothing", function()
    local ns = boot()
    Tick(10); FireEvent("PLAYER_FLAGS_CHANGED", "party1"); Tick(50)
    eq(cur(ns).played, 60); eq(cur(ns).away, 0)
end)

test("a change without an event is picked up at the heartbeat", function()
    local ns = boot()
    mock.away = true
    Tick(60); eq(cur(ns).away, 0)
    Tick(60); eq(cur(ns).away, 60)
end)

test("away at login, logout and reload", function()
    local ns = boot(function(m) m.away = true end)
    Tick(90)
    ns = relog(300)
    eq(cur(ns).played, 90); eq(cur(ns).away, 90)
    Tick(30); ns = relog(0)
    eq(cur(ns).played, 120); eq(cur(ns).away, 120)
    setAway(false); Tick(60)
    eq(cur(ns).played, 180); eq(cur(ns).away, 120)
end)

test("logged out while away, back at the keyboard at login", function()
    local ns = boot()
    Tick(60); setAway(true); Tick(30)
    ns = relog(300, function() mock.away = false end)
    setAway(false); Tick(60)
    eq(cur(ns).played, 150); eq(cur(ns).away, 30)
end)

test("the session and the run count their own away time", function()
    local ns = boot()
    setAway(true); Tick(60); setAway(false)
    enter("Deadmines"); Tick(60)
    setAway(true); Tick(30); setAway(false)
    eq(cur(ns).away, 90); eq(run(ns).away, 30); eq(run(ns).played, 90)
end)

test("a session and a run started while away begin away", function()
    local ns = boot()
    setAway(true); Tick(60)
    ns.Session:NewSession(); Tick(60)
    eq(ns.char.sessions[1].away, 60); eq(cur(ns).away, 60)
    ns.Session:StartRun("Farm", "manual"); Tick(60)
    eq(cur(ns).away, 120); eq(run(ns).away, 60)
    local r = run(ns)
    ns.Session:StopRun(); Tick(60)
    eq(r.played, 60); eq(r.away, 60); eq(cur(ns).away, 180)
end)

test("a run that was left keeps the away time it had then", function()
    local ns = boot()
    enter("Deadmines"); Tick(60)
    setAway(true); Tick(60)
    local r = run(ns)
    leave(); Tick(300)
    enter("Wailing Caverns")
    eq(r.played, 120); eq(r.away, 60); eq(r.awayAtLeave, nil); eq(cur(ns).away, 360)
end)

test("coming back to a run in its grace period keeps the away time outside", function()
    local ns = boot()
    enter("Deadmines"); Tick(60); leave()
    setAway(true); Tick(60); setAway(false)
    enter("Deadmines"); Tick(60)
    eq(run(ns).played, 180); eq(run(ns).away, 60); eq(run(ns).awayAtLeave, nil)
end)

test("a continued battleground run that turns out to be another match gives its away time back", function()
    local ns = boot(function(m)
        m.inInstance, m.instanceType, m.instanceName, m.mapID = true, "pvp", "Warsong Gulch", 489
        m.matchState, m.matchDuration = 3, 100
    end)
    Tick(60); setAway(true); Tick(60)
    local old = run(ns)
    ns = relog(60, function() mock.matchState, mock.matchDuration = 0, 0 end)
    old = cur(ns).runs[1]
    Tick(30)
    mock.matchState, mock.matchDuration = 3, 5
    FireEvent("PVP_MATCH_STATE_CHANGED")
    ok(run(ns) ~= old, "another match")
    eq(old.played, 120); eq(old.away, 60); eq(cur(ns).away, 90)
end)

test("a hidden flag keeps the last known state", function()
    local ns = boot()
    setAway(mock.secret()); Tick(60)
    eq(cur(ns).away, 0)
    setAway(true); setAway(mock.secret()); Tick(120)
    eq(cur(ns).away, 120)
    setAway(false); Tick(60)
    eq(cur(ns).away, 120); eq(cur(ns).played, 240)
end)

test("a flag that was hidden at login counts as not away", function()
    local ns = boot(function(m) m.away = true end)
    Tick(60)
    ns = relog(0, function() end); eq(cur(ns).away, 60)
    mock.away = mock.secret()
    ns = relog(0); Tick(60)
    eq(cur(ns).played, 120); eq(cur(ns).away, 60)
end)

test("a hidden unit in the event does no harm", function()
    local ns = boot()
    mock.away = true
    FireEvent("PLAYER_FLAGS_CHANGED", mock.secret()); Tick(60)
    eq(cur(ns).away, 60)
end)

local SIGNS = {
    ["moving"] = function() FireEvent("PLAYER_STARTED_MOVING") end,
    ["casting"] = function() FireEvent("UNIT_SPELLCAST_SENT", "player", "", "Cast-1", 133) end,
    ["jumping"] = function() Jump() end,
    ["the game's own message"] = function() FireEvent("CHAT_MSG_SYSTEM", CLEARED_AFK) end,
}
for name, sign in pairs(SIGNS) do
    test("while the flag is hidden, " .. name .. " ends the away time", function()
        local ns = boot()
        setAway(true); setAway(mock.secret()); Tick(30)
        sign(); Tick(60); ns.Session:Tick()
        eq(cur(ns).played, 90); eq(cur(ns).away, 30)
    end)

    test("while the flag can be read, " .. name .. " doesn't overrule it", function()
        local ns = boot()
        setAway(true); Tick(30)
        sign(); Tick(60); ns.Session:Tick()
        eq(cur(ns).away, 90)
    end)
end

test("while the flag is hidden, the game's message starts the away time", function()
    for _, text in ipairs({ "You are now Away.", "You are now Away: lunch" }) do
        local ns = boot()
        setAway(mock.secret()); Tick(30)
        FireEvent("CHAT_MSG_SYSTEM", text); Tick(60); ns.Session:Tick()
        eq(cur(ns).played, 90); eq(cur(ns).away, 60)
    end
end)

test("other and hidden messages mean nothing", function()
    local ns = boot()
    setAway(mock.secret())
    FireEvent("CHAT_MSG_SYSTEM", "Gildor has come online."); FireEvent("CHAT_MSG_SYSTEM", mock.secret())
    Tick(60)
    eq(cur(ns).away, 0)
end)

test("a client without UnitIsAFK causes no error and no away time", function()
    local ns = boot()
    _G.UnitIsAFK = nil
    FireEvent("PLAYER_FLAGS_CHANGED", "player"); Tick(60)
    eq(cur(ns).played, 60); eq(cur(ns).away, 0)
end)

test("gains while away still count", function()
    local ns = boot()
    setAway(true); Tick(60)
    ns:Fire("XP", "kill", 120); ns:Fire("GOLD", "loot", 55)
    eq(cur(ns).stats.xp.kill, 120); eq(cur(ns).stats.gold.loot, 55)
end)

test("rates and time to level leave the away time out", function()
    local ns = boot(function(m) m.xpMax = 10000 end)
    Tick(1800); ns:Fire("XP", "kill", 1000)
    local before = ns.LiveWindow:XPInfo(cur(ns))
    setAway(true); Tick(1800); setAway(false)
    local after = ns.LiveWindow:XPInfo(cur(ns))
    eq(after.rate, 2000); eq(after.rate, before.rate); eq(after.ttl, before.ttl)
    ok(ns.Format.Summary(cur(ns)):find("1,000 XP (2k/hr)", 1, true), ns.Format.Summary(cur(ns)))
    ok(table.concat(ns.MinimapButton:TooltipLines(), "\n"):find("XP/hr: 2,000", 1, true))
end)

test("active time: missing, broken and oversized away values", function()
    local Stats = boot().Stats
    eq(Stats.Active({ played = 600 }), 600)
    eq(Stats.Active({ played = 600, away = "x" }), 600)
    eq(Stats.Active({ played = 600, away = -50 }), 600)
    eq(Stats.Active({ played = 600, away = 900 }), 0)
    eq(Stats.Active({}), 0)
end)

-- Two sessions of ten and sixty minutes; `away` is the second one's.
local function history(away)
    local ns = boot()
    local D, S, entries = ns.HistoryData, ns.Stats, {}
    D.S = ns.HistorySubject
    for i, minutes in ipairs({ 10, 60 }) do
        local st = S.New(); S.AddXP(st, "kill", 1000)
        local rec = { played = minutes * 60, start = mock.clock, away = i == 2 and away or nil, stats = st }
        entries[i] = { kind = "session", record = rec, session = rec }
    end
    return D, entries
end
local Q = { tab = "xp", perHour = true, scope = "sessions" }

test("old records without away time keep their numbers", function()
    local D, e = history(nil)
    eq(D.Value(e[2], Q), 1000); eq(D.Usual(e, Q), 2000 * 3600 / 4200); eq(D.IsShort(e[2], Q), false)
    eq(e[2].record.away, nil)
end)

test("the usual, the values and the ten minute rule go by active time", function()
    local D, e = history(1800)
    eq(D.Value(e[2], Q), 2000); eq(D.Usual(e, Q), 2000 * 3600 / 2400); eq(D.IsShort(e[2], Q), false)
    D, e = history(3300)
    eq(D.IsShort(e[2], Q), true)
end)

test("a session continued from before away time was recorded starts counting when it happens", function()
    local ns = boot()
    Tick(60); cur(ns).away = nil
    ns = relog(0)
    Tick(60); eq(cur(ns).away, nil)
    setAway(true); Tick(60)
    eq(cur(ns).away, 60)
end)

test("a session spent entirely away has no rate and breaks nothing", function()
    local ns = boot()
    setAway(true); Tick(1200)
    ns:Fire("XP", "kill", 500); ns:Fire("GOLD", "loot", 500); ns:Fire("HONOR", 50)
    eq(ns.Stats.Active(cur(ns)), 0)
    eq(ns.LiveWindow:XPInfo(cur(ns)).rate, nil)
    ns.LiveWindow:Refresh()
    ns.History:Toggle()
    ns.Session:NewSession(); Tick(60); ns.Session:NewSession()
    local e, S = ns.HistoryData.Entries(ns.char, true), ns.HistorySubject
    for _, x in ipairs(e) do
        local info = S.Record(S.Of(nil, x), Q, ns.HistoryData.Peers(e, x, Q))
        ok(info.title)
    end
    eq(ns.HistoryData.Usual(e, Q), nil)
end)

-- What the windows say about it.
local function header(ns) ns.LiveWindow:Refresh(); return (plain(ns.LiveWindow.lines.time:GetText()):gsub("%s+", " "):gsub("^ ", "")) end
local function record(ns, e) return ns.HistorySubject.Record(ns.HistorySubject.Of(nil, e), Q, {}) end
local function played(ns, e) local r = record(ns, e); return plain(r.second), plain(r.first) end

test("the live window notes away time beside the clock", function()
    local ns = boot()
    Tick(600); eq(header(ns), "10m")
    setAway(true); eq(header(ns), "AFK 10m")
    ok(ns.LiveWindow.lines.time:GetText():find(ns.Theme:Code("semantic.capLive") .. "AFK", 1, true), "amber")
    Tick(30); setAway(false); eq(header(ns), "10m")
    setAway(true); Tick(690); setAway(false)
    eq(header(ns), "12min AFK 22m")
    ns.LiveWindow:SetCompact(true); eq(header(ns), "12min AFK 22m")
end)

test("the note gives way when the top line is too full, but not while away", function()
    local ns = boot()
    setAway(true); Tick(720); setAway(false)
    local L = ns.LiveWindow.lines
    L.header.GetStringWidth = function() return 150 end
    eq(header(ns), "12m")
    setAway(true); eq(header(ns), "AFK 12m")
end)

test("the AFK time is worded in minutes, and hours from an hour up", function()
    local ns = boot()
    local Away = ns.Format.Away
    eq(Away({}), nil); eq(Away({ away = 59 }), nil)
    eq(Away({ away = 60 }), "1min AFK"); eq(Away({ away = 360 }), "6min AFK")
    eq(Away({ away = 3599 }), "59min AFK"); eq(Away({ away = 3600 }), "1h 0min AFK")
    eq(Away({ away = 3900 }), "1h 5min AFK")
    eq(ns.Format.Played({ played = 7560, away = 3900 }), "2h 6m, 1h 5min AFK")
end)

test("a long AFK note fits the top line or gives way, in every theme", function()
    for _, key in ipairs({ "default", "classic", "blizzard" }) do
        for _, t in ipairs({ { away = 3900, played = 7560, kept = true }, { away = 46740, played = 359940 } }) do
            local ns = boot()
            ns.Theme:SetTheme(key)
            local s, L = ns.Session:Current(), ns.LiveWindow.lines
            s.away, s.played = t.away, t.played
            ns.LiveWindow:Refresh(); ns.LiveWindow:Refresh()
            local shown, header_ = header(ns), L.header._points[1]
            local beside = header_[1] == "TOPLEFT" and L.header:GetStringWidth() or 0
            if shown:find("AFK", 1, true) then
                ok(beside + 20 + L.time:GetStringWidth() <= 204, key .. " overflows: " .. shown)
            end
            if t.kept then ok(shown:find("1h 5min AFK", 1, true), key .. ": " .. shown) end
        end
    end
end)

test("the hover, the minimap button and the history name the away time", function()
    local ns = boot()
    Tick(3600); setAway(true); Tick(720); setAway(false)
    ns:Fire("DEATH"); ns:Fire("XP", "kill", 500)
    ns.LiveTooltip:Show(ns.LiveWindow.frame)
    ok(tipText(ns):find("Played 1h 12m, 12min AFK, 1 death", 1, true), tipText(ns))
    ok(table.concat(ns.MinimapButton:TooltipLines(), "\n"):find("Time: 1h 12m, 12min AFK", 1, true))
    local e = ns.HistoryData.Entries(ns.char, true)[1]
    local second, first = played(ns, e)
    eq(second, "Played 1h 12m, 12min AFK, 1 death"); ok(first:find("level 20", 1, true), first)
    ok(ns.HistoryData.BarLines(e, Q)[2]:find("1h 12m, 12min AFK", 1, true))
    local H = ns.History; H:Toggle()
    eq(plain(H.record.second:GetText()), "Played 1h 12m, 12min AFK, 1 death")
    local bar = H.chart.bars[1]; bar:GetScript("OnEnter")(bar)
    ok(plain(table.concat(mock.tooltip, "\n")):find("1h 12m, 12min AFK", 1, true), table.concat(mock.tooltip, "\n"))
end)

test("no away time is named when there was under a minute, or it wasn't recorded", function()
    local ns = boot()
    local e = ns.HistoryData.Entries(ns.char, true)[1]
    Tick(600)
    for _, away in ipairs({ 0, 59, "none" }) do
        cur(ns).away = tonumber(away)
        local second, first = played(ns, e)
        eq(second, "Played 10m"); ok(first:find("level 20", 1, true), first); eq(header(ns), "10m")
        eq(ns.MinimapButton:TooltipLines()[2], "Time: 10m")
    end
end)

test("a long session with little active time says which minutes are too few", function()
    local D, e = history(3300)
    eq(plain(D.Compare(e[2], Q, e)), "Under 10 active minutes, too short to compare")
    eq(D.BarLines(e[2], Q)[4], "Under 10 active minutes, so it doesn't set the scale.")
end)

test("away time changes no rate anywhere on screen", function()
    -- Every number an hour that the windows and the chat line show, after 30 active minutes.
    local function rates(away)
        local ns = boot(function(m) m.honor = { quantity = 100, maxQuantity = 15000 } end)
        Tick(1800)
        ns:Fire("XP", "kill", 1000); ns:Fire("GOLD", "loot", 50000); ns:Fire("HONOR", 300)
        ns:Fire("HONOR_KILL", 7); ns:Fire("REP", 72, "Stormwind", 450); ns:Fire("KILL", "C-1")
        ns.Stats.AddLootValue(cur(ns).stats, 20000)
        if away then setAway(true); Tick(1800); setAway(false) end
        local out, L = {}, ns.LiveWindow.lines
        local function add(name, text) out[#out + 1] = name .. ": " .. plain(text) end
        for _, hero in ipairs({ "xp", "gold", "honor", "rep", "farm" }) do
            ns.db.settings.live.hero = hero
            ns.LiveWindow:Refresh()
            for _, name in ipairs({ "hero", "ttl", "honorRate", "repRate", "gold" }) do add(hero .. " " .. name, L[name]:GetText()) end
            add(hero .. " compact", ns.LiveWindow:CompactRate(cur(ns)))
        end
        ns.LiveTooltip:Show(ns.LiveWindow.frame)
        for _, key in ipairs(tipCards(ns)) do add("tip " .. key, tipCard(ns, key)) end
        for i, line in ipairs(ns.MinimapButton:TooltipLines()) do if i ~= 2 then add("minimap", line) end end
        add("chat", (ns.Format.Summary(cur(ns)):gsub("^.-, ", "")))
        ns.History:Toggle()
        for _, button in pairs(ns.History.tabs or {}) do
            if type(button) == "table" and button.value then add("tab", button.value:GetText()) end
        end
        return out
    end
    local without, with = rates(false), rates(true)
    ok(#without > 35, "found " .. #without)
    eq(table.concat(with, "\n"), table.concat(without, "\n"))
end)

test("a run left while away that times out keeps what it had when it was left", function()
    local ns = boot()
    enter("Deadmines"); Tick(60); setAway(true); Tick(60)
    local r = run(ns)
    leave(); Tick(720)
    eq(run(ns), nil); eq(r.played, 120); eq(r.away, 60)
end)

test("a run left before away time was recorded still closes without any", function()
    local ns = boot()
    enter("Deadmines"); Tick(60); leave()
    local r = run(ns)
    r.away, r.awayAtLeave, cur(ns).away = nil, nil, nil
    setAway(true); Tick(720)
    eq(run(ns), nil); eq(r.played, 60); eq(r.away, nil)
end)

test("the honor and reputation pair and the run cards leave the away time out", function()
    local function shown(away)
        local ns = boot(function(m)
            m.inInstance, m.instanceType, m.instanceName, m.mapID = true, "pvp", "Warsong Gulch", 489
            m.matchState, m.matchDuration = 3, 100
        end)
        Tick(1800); ns:Fire("HONOR", 300); ns:Fire("REP", 890, "Silverwing Sentinels", 450)
        if away then setAway(true); Tick(1800); setAway(false) end
        ns.LiveWindow:Refresh()
        local L = ns.LiveWindow.lines
        ok(L.hero2:IsShown(), "a pair")
        ns.History:Toggle()
        ns.History:SetTab("honor")
        local card = listText(ns.HistoryDetails.runs)
        ok(card:find("/hr", 1, true), card)
        return plain(L.hero:GetText()) .. ", " .. plain(L.hero2:GetText()) .. ", " .. card:match("%S+/hr")
    end
    eq(shown(true), shown(false))
end)

test("the rate beside a total leaves the away time out", function()
    local D, e = history(1800)
    local info = D.S.Record(D.S.Of(nil, e[2]), { tab = "xp", perHour = false, scope = "sessions" }, e)
    ok(plain(info.amount):find("2,000/hr", 1, true), info.amount)
end)
