-- What a session earns in each zone: where time and earnings go, that everything adds up, the saved form
-- and the archive.
local ELWYNN, WESTFALL, DUROTAR, STORMWIND, CAVE, KINGDOMS = 37, 52, 1, 84, 40, 13
local MAPS = { [13] = { "Eastern Kingdoms", 2, 947 }, [12] = { "Kalimdor", 2, 947 }, [37] = { "Elwynn Forest", 3, 13 }, [52] = { "Westfall", 3, 13 },
    [84] = { "Stormwind City", 3, 13 }, [1] = { "Durotar", 3, 12 }, [40] = { "Jasperlode Mine", 5, 39 }, [39] = { "Fargodeep", 4, 37 } }
local FIELDS = { "played", "away", "xp", "kills", "deaths", "gold", "farm" }
local CLOTH = "|cffffffff|Hitem:2589:0|h[Linen Cloth]|h|r"

local function cur(ns) return ns.Session:Current() end

-- Stops the once-a-second tickers: there are no windows to draw.
local function quiet()
    for _, t in ipairs(mock.tickers) do if t.interval < 60 then t:Cancel() end end
end

-- Walks to a map, as the game tells it.
local function go(map)
    mock.uiMap, mock.zoneText = map, map and MAPS[map] and MAPS[map][1] or nil
    FireEvent("ZONE_CHANGED_NEW_AREA")
end

local function start(map, setup)
    return boot(function(m)
        m.maps, m.uiMap, m.zoneText = MAPS, map or ELWYNN, MAPS[map or ELWYNN][1]
        if setup then setup(m) end
    end)
end

local function enter(name, kind)
    mock.inInstance, mock.instanceType, mock.instanceName = true, kind or "party", name or "Deadmines"
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
end
local function leave()
    mock.inInstance, mock.instanceType, mock.instanceName = false, "none", nil
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
end

local function zones(ns, s)
    if not s then ns.Session:Tick() end -- what is counted up to now, not up to the last heartbeat
    return ns.Zones.OfSession(s or cur(ns))
end
local function get(ns, key, field, s)
    local rec = zones(ns, s)[key]
    return rec and (rec[field or "played"] or 0) or nil
end

-- The places of a session are its totals, with nothing left over.
local function adds(ns, s, label)
    local places = zones(ns, s)
    s = s or cur(ns)
    local sum, whole = {}, ns.Zones.Of(s)
    for key, rec in pairs(places) do
        ok(key ~= "rest", (label or "") .. " something was left over: " .. tostring(rec.played) .. "s, " .. tostring(rec.xp) .. " xp, " .. tostring(rec.farm) .. " farm")
        for _, f in ipairs(FIELDS) do sum[f] = (sum[f] or 0) + (rec[f] or 0) end
    end
    for _, f in ipairs(FIELDS) do eq(sum[f] or 0, whole[f] or 0, (label or "") .. " " .. f) end
end

local function dump(v)
    if type(v) ~= "table" then return tostring(v) end
    local parts = {}
    for k, x in pairs(v) do parts[#parts + 1] = tostring(k) .. "=" .. dump(x) end
    table.sort(parts)
    return "{" .. table.concat(parts, ",") .. "}"
end

---------------------------------------------------------------------------
-- Where it goes
---------------------------------------------------------------------------
test("time and earnings go to the zone they were made in", function()
    local ns = start()
    Tick(600); ns:Fire("XP", "kill", 100); ns:Fire("GOLD", "loot", 7); ns:Fire("GOLD", "vendor", 20); ns:Fire("KILL")
    go(WESTFALL); Tick(90); ns:Fire("XP", "quest", 50); ns:Fire("GOLD", "quest", 5); ns:Fire("GOLD", "mail", 1000); ns:Fire("GOLD", "spent", 3); ns:Fire("DEATH")
    go(ELWYNN); Tick(60)
    eq(get(ns, ELWYNN), 660); eq(get(ns, ELWYNN, "xp"), 100); eq(get(ns, ELWYNN, "gold"), 27); eq(get(ns, ELWYNN, "farm"), 7); eq(get(ns, ELWYNN, "kills"), 1)
    eq(get(ns, WESTFALL), 90); eq(get(ns, WESTFALL, "xp"), 50); eq(get(ns, WESTFALL, "gold"), 5); eq(get(ns, WESTFALL, "deaths"), 1)
    eq(ns.Zones.Name(ELWYNN), "Elwynn Forest"); eq(ns.Zones.Name(WESTFALL), "Westfall"); adds(ns)
end)

test("caves and buildings belong to their zone, and a city is one", function()
    local ns = start(CAVE); Tick(60); mock.zoneText = "Elwynn Forest"; go(ELWYNN); Tick(60); go(STORMWIND); Tick(100)
    eq(get(ns, ELWYNN), 120); eq(get(ns, STORMWIND), 100); eq(get(ns, CAVE), nil); adds(ns)
end)

test("time away is kept by zone", function()
    local ns = start()
    Tick(100); mock.away = true; FireEvent("PLAYER_FLAGS_CHANGED", "player"); Tick(200); go(WESTFALL); Tick(70)
    mock.away = false; FireEvent("PLAYER_FLAGS_CHANGED", "player"); Tick(60)
    eq(get(ns, ELWYNN), 300); eq(get(ns, ELWYNN, "away"), 200); eq(get(ns, WESTFALL), 130); eq(get(ns, WESTFALL, "away"), 70); adds(ns)
end)

test("the ghost's way back counts for the zone it is in", function()
    local ns = start()
    Tick(100); FireEvent("PLAYER_DEAD"); mock.ghost = true; Tick(80); FireEvent("PLAYER_UNGHOST"); mock.ghost = false
    eq(get(ns, ELWYNN, "deaths"), 1); ns.Session:Tick(); eq(get(ns, ELWYNN), 180); adds(ns)
end)

test("a flight is travel, whatever it flies over", function()
    local ns = start(); Tick(600)
    FireEvent("PLAYER_CONTROL_LOST"); mock.onTaxi = true -- the game may say so a moment late
    Tick(62); go(WESTFALL); Tick(100); mock.onTaxi = false; FireEvent("PLAYER_CONTROL_GAINED"); Tick(120)
    eq(get(ns, "travel"), 160); eq(get(ns, ELWYNN), 602); eq(get(ns, WESTFALL), 120); adds(ns)
end)

test("at sea there is no zone", function()
    local ns = start(); Tick(60); go(KINGDOMS); Tick(200); go(DUROTAR); Tick(60)
    eq(get(ns, "unknown"), 200); eq(get(ns, ELWYNN), 60); eq(get(ns, DUROTAR), 60); adds(ns)
end)

test("a zone crossed in under a minute without earning anything is travel", function()
    local ns = start(); Tick(300); go(WESTFALL); Tick(59); go(STORMWIND); Tick(20); ns:Fire("XP", "quest", 9); go(ELWYNN); Tick(60)
    eq(get(ns, "travel"), 59); eq(get(ns, WESTFALL), nil); eq(get(ns, STORMWIND), 20); adds(ns)
    local s = cur(ns); ns.Session:NewSession()
    eq(s.zones[WESTFALL], nil); eq(s.zones.travel, "59"); eq(s.zones[STORMWIND], "20 0 9"); eq(s.zones[ELWYNN], "360"); adds(ns, s)
end)

test("a map that lags behind the zone change is looked at again", function()
    local ns = start(); Tick(100)
    FireEvent("ZONE_CHANGED_NEW_AREA"); mock.uiMap, mock.zoneText = WESTFALL, "Westfall"
    Tick(200); eq(get(ns, ELWYNN), 102); eq(get(ns, WESTFALL), 198); adds(ns)
end)

---------------------------------------------------------------------------
-- Hidden or missing
---------------------------------------------------------------------------
test("a missing or hidden map keeps the zone only while the game still names it", function()
    for _, kind in ipairs({ "nil", "secret" }) do
        local ns = start(); Tick(100)
        mock.uiMap = kind == "secret" and mock.secret() or nil
        Tick(60); eq(get(ns, ELWYNN), 160)
        mock.zoneText = "Westfall"; FireEvent("ZONE_CHANGED_NEW_AREA"); Tick(100)
        eq(get(ns, "unknown"), 100); eq(get(ns, ELWYNN), 160); adds(ns)
    end
end)

test("nothing the game hides or leaves out raises an error", function()
    local ns = start(ELWYNN, function(m) m.uiMap, m.zoneText = m.secret(), m.secret() end); Tick(60); eq(get(ns, "unknown"), 60)
    local hidden = mock.secret(); UnitOnTaxi = function() return hidden end; Tick(60); adds(ns)
    mock.uiMap = ELWYNN; C_Map.GetMapInfo = function() return hidden end; Tick(60); adds(ns)
    C_Map.GetMapInfo = function() return { mapType = hidden, name = hidden, parentMapID = hidden } end; Tick(60); adds(ns)
    C_Map.GetMapInfo = function() return { mapType = 3, name = hidden } end; Tick(120); eq(ns.Zones.Name(ELWYNN), "Zone 37"); ok(get(ns, ELWYNN)); adds(ns)
    C_Map.GetMapInfo = nil; mock.uiMap = 99; Tick(60); C_Map, UnitOnTaxi, GetRealZoneText = nil, nil, nil; Tick(60); adds(ns)
    ns = boot(function() C_Map = nil end); Tick(60); eq(get(ns, "unknown"), 60); adds(ns)
end)

test("maps that point at each other end the search", function()
    local ns = start(ELWYNN, function(m) m.maps, m.uiMap = { [5] = { "a", 5, 6 }, [6] = { "b", 5, 5 } }, 5 end)
    Tick(60); eq(get(ns, "unknown"), 60)
end)

---------------------------------------------------------------------------
-- Instances
---------------------------------------------------------------------------
test("a dungeon counts for its run only", function()
    local ns = start(); Tick(60); ns:Fire("XP", "kill", 5); enter(); Tick(300); ns:Fire("XP", "kill", 40); ns:Fire("GOLD", "loot", 9)
    eq(get(ns, "runs"), 300); eq(get(ns, "runs", "xp"), 40); eq(get(ns, ELWYNN), 60); eq(get(ns, ELWYNN, "xp"), 5); adds(ns)
end)

test("a trip outside is the run's when the player returns, and the zone's when not", function()
    local ns = start(); enter(); Tick(300); leave(); Tick(100); ns:Fire("XP", "kill", 5); adds(ns, nil, "outside")
    enter(); Tick(60); adds(ns, nil, "back")
    eq(get(ns, "runs"), 460); eq(get(ns, "runs", "xp"), 5); eq(get(ns, ELWYNN), nil)
    leave(); go(WESTFALL); Tick(100); ns:Fire("XP", "kill", 7); go(ELWYNN); Tick(700)
    eq(ns.Session:ActiveRun(), nil); eq(get(ns, "runs"), 460); eq(get(ns, "runs", "xp"), 5)
    eq(get(ns, WESTFALL), 100); eq(get(ns, WESTFALL, "xp"), 7); eq(get(ns, ELWYNN), 700); adds(ns)
    eq(dump(cur(ns)):find("outside"), nil)
end)

test("the trip before a reset run goes to the zone", function()
    local ns = start(); mock.mapID = 209; enter("Zul'Farrak"); Tick(300); ns:Fire("XP", "kill", 50); leave(); Tick(100); ns:Fire("XP", "quest", 5)
    enter("Zul'Farrak"); Tick(60); ns:Fire("XP", "kill", 8); adds(ns, nil, "before")
    FireEvent("CHAT_MSG_SYSTEM", "Zul'Farrak has been reset.")
    eq(#cur(ns).runs, 2); eq(get(ns, "runs"), 360); eq(get(ns, "runs", "xp"), 58); eq(get(ns, ELWYNN), 100); eq(get(ns, ELWYNN, "xp"), 5); adds(ns, nil, "after")
    Tick(60); leave(); Tick(50); adds(ns, nil, "left again"); ns.Session:NewSession(); adds(ns, ns.char.sessions[1], "closed")
end)

test("inside an instance without its own run there is no zone", function()
    local ns = start(); enter("Arena", "arena"); Tick(100); leave(); enter(); Tick(60); ns.Session:StopRun(); Tick(40)
    ns.Session:StartRun("Herbs"); Tick(30); eq(get(ns, "instance"), 170); eq(get(ns, "runs"), 60); eq(get(ns, ELWYNN), nil); adds(ns)
end)

test("a manual run outside counts in its zone too", function()
    local ns = start(); ns.Session:StartRun("Herbs"); Tick(100); ns:Fire("GOLD", "loot", 4)
    eq(get(ns, ELWYNN), 100); eq(get(ns, ELWYNN, "farm"), 4); eq(get(ns, "runs"), nil); adds(ns)
end)

test("a battleground continued into another match keeps the sum", function()
    local ns = start(); mock.matchState, mock.matchDuration = 3, 10; enter("Warsong Gulch", "pvp"); Tick(300); ns:Fire("XP", "other", 20)
    mock.matchState, mock.matchDuration = 0, 0
    ns = relog(240); Tick(20); ns:Fire("XP", "other", 3); mock.matchState, mock.matchDuration = 3, 100; FireEvent("PVP_MATCH_STATE_CHANGED")
    eq(#cur(ns).runs, 2); eq(get(ns, "instance"), 20); eq(get(ns, "instance", "xp"), 3); adds(ns)
    Tick(60); leave(); Tick(60); eq(get(ns, ELWYNN), 60); adds(ns)
end)

---------------------------------------------------------------------------
-- Sessions
---------------------------------------------------------------------------
test("a reload and a short break go on in the same zones, a long one starts anew", function()
    local ns = start(); Tick(100); ns = relog(0); Tick(60); ns = relog(300); Tick(60); ns:Fire("XP", "kill", 4)
    eq(get(ns, ELWYNN), 220); eq(get(ns, ELWYNN, "xp"), 4); adds(ns)
    ns = relog(4000); eq(ns.char.sessions[1].zones[ELWYNN], "220 0 4"); adds(ns, ns.char.sessions[1]); eq(next(zones(ns)), nil)
end)

test("a reload outside a waiting run keeps what is not decided yet", function()
    for _, back in ipairs({ true, false }) do
        local ns = start(); enter(); Tick(300); leave(); Tick(50); ns:Fire("XP", "kill", 6); ns = relog(0); Tick(50); adds(ns)
        if back then enter(); Tick(10); eq(get(ns, "runs"), 410); eq(get(ns, ELWYNN), nil)
        else Tick(700); eq(get(ns, "runs"), 300); eq(get(ns, ELWYNN), 800); eq(get(ns, ELWYNN, "xp"), 6) end
        adds(ns)
    end
end)

test("a new session starts with empty zones, inside a dungeon too", function()
    local ns = start(); Tick(100); ns.HandleSlash("new"); Tick(60)
    eq(ns.char.sessions[1].zones[ELWYNN], "100"); eq(get(ns, ELWYNN), 60)
    enter(); Tick(60); ns.HandleSlash("new"); Tick(60); eq(get(ns, "runs"), 60); eq(get(ns, ELWYNN), nil); adds(ns); adds(ns, ns.char.sessions[1])
end)

---------------------------------------------------------------------------
-- Late prices
---------------------------------------------------------------------------
local function loot() FireEvent("CHAT_MSG_LOOT", "You receive loot: " .. CLOTH .. "x3.") end
local function price(n) mock.itemPrice = { [CLOTH] = n }; FireEvent("GET_ITEM_INFO_RECEIVED", 2589, true) end

test("loot priced late goes to the zone it was looted in", function()
    local ns = start(); Tick(100); loot(); go(WESTFALL); Tick(100); price(10)
    eq(get(ns, ELWYNN, "farm"), 30); eq(get(ns, WESTFALL, "farm"), 0); adds(ns)
end)

test("a late price finds its zone in a closed session, even one that was only crossed", function()
    local ns = start(); Tick(100); go(WESTFALL); Tick(10); loot(); go(ELWYNN); Tick(10); local s = cur(ns); ns.Session:NewSession(); price(10)
    eq(s.zones[WESTFALL], "0 0 0 0 0 0 30"); eq(s.zones.travel, "10"); eq(get(ns, WESTFALL, "farm", s), 30); eq(next(zones(ns)), nil); adds(ns, s)
end)

test("a late price follows a trip outside that became the zone's", function()
    for _, closed in ipairs({ false, true }) do
        local ns = start(); Tick(100); enter(); Tick(60); leave(); Tick(20); loot(); Tick(700)
        eq(ns.Session:ActiveRun(), nil); local s = cur(ns); if closed then ns.Session:NewSession() end
        price(10); eq(get(ns, ELWYNN, "farm", s), 30); adds(ns, s)
    end
end)

test("loot is kept at auction price only when the session has one", function()
    local function api() Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() return 50 end } } } end
    local ns = start(ELWYNN, api); Tick(100); mock.itemPrice = { [CLOTH] = 10 }; loot(); ns:Fire("GOLD", "loot", 2)
    eq(get(ns, ELWYNN, "farm"), 32); eq(get(ns, ELWYNN, "auction"), 152); eq(get(ns, ELWYNN, "auctionTime"), 100)
    local s = cur(ns); ns.Session:NewSession(); eq(s.zones[ELWYNN], "100 0 0 0 0 2 32 152")
    ns = start(); Tick(100); mock.itemPrice = { [CLOTH] = 10 }; loot(); eq(get(ns, ELWYNN, "farm"), 30); eq(zones(ns)[ELWYNN].auction, nil)
    s = cur(ns); ns.Session:NewSession(); eq(s.zones[ELWYNN], "100 0 0 0 0 0 30")
end)

---------------------------------------------------------------------------
-- Everything at once
---------------------------------------------------------------------------
test("whatever happens, zones and runs add up to the session", function()
    for seed = 1, 25 do
        local n = seed * 7919
        local function rnd(k) n = (n * 1103515245 + 12345) % 2147483648; return math.floor(n / 65536) % k + 1 end
        local ns = start(); mock.itemPrice = { [CLOTH] = 3 }; mock.mapID = 209
        quiet()
        local places, trail = { ELWYNN, WESTFALL, STORMWIND, CAVE, KINGDOMS, DUROTAR }, {}
        for i = 1, 60 do
            local what = rnd(15); trail[#trail + 1] = what
            if what <= 2 then go(places[rnd(#places)])
            elseif what == 3 then if mock.inInstance then leave() else enter(unpack(({ { "Zul'Farrak" }, { "Zul'Farrak" }, { "Onyxia's Lair", "raid" }, { "Warsong Gulch", "pvp" }, { "Arena", "arena" } })[rnd(5)])) end
                mock.matchState, mock.matchDuration = rnd(5), rnd(300); FireEvent("PVP_MATCH_STATE_CHANGED")
            elseif what == 4 then FireEvent("CHAT_MSG_SYSTEM", "Zul'Farrak has been reset.")
            elseif what == 5 then mock.away = not mock.away; FireEvent("PLAYER_FLAGS_CHANGED", "player")
            elseif what == 6 then ns = relog(({ 0, 60, 900 })[rnd(3)]); quiet()
            elseif what == 7 then if rnd(4) == 1 then ns.HandleSlash("new") end
            elseif what == 8 then mock.onTaxi = not mock.onTaxi and not mock.inInstance; FireEvent("PLAYER_CONTROL_LOST")
            elseif what == 9 then loot(); ns:Fire("KILL")
            elseif what == 10 then mock.now = mock.now + 3; FireEvent("PLAYER_DEAD"); FireEvent("PLAYER_ALIVE")
            elseif what == 11 then if ns.Session:ActiveRun() then ns.Session:StopRun() else ns.Session:StartRun("Herbs") end
            elseif what == 12 then if not ns.Session:PauseRun() then ns.Session:ResumeRun() end
            elseif what == 13 then if not ns.Session:ActiveRun() then ns.StartRunHere("Herbs") end
            else ns:Fire("XP", "kill", rnd(50)); ns:Fire("GOLD", ({ "loot", "vendor", "quest", "mail", "spent" })[rnd(5)], rnd(90)) end
            Tick(({ 1, 7, 45, 130, 400 })[rnd(5)])
            local label = "seed " .. seed .. " after " .. table.concat(trail, ",")
            adds(ns, cur(ns), label .. ", between heartbeats"); adds(ns, nil, label)
        end
        for _, s in ipairs(ns.char.sessions) do adds(ns, s, "closed, seed " .. seed) end
    end
end)

---------------------------------------------------------------------------
-- Old, damaged and mixed records
---------------------------------------------------------------------------
test("a session from before stays as it is, and one continued from before says what is missing", function()
    local ns = start(); Tick(500); ns:Fire("XP", "kill", 90); FireEvent("PLAYER_LOGOUT")
    ns.char.current.zones = nil; local old = { start = 1600000000, stop = 1600003600, played = 3600, stats = ns.Stats.New(), runs = {} }
    ns.char.sessions[1] = old; local before = dump(old)
    ns = relog(60); Tick(100); ns:Fire("XP", "kill", 10)
    eq(zones(ns, ns.char.sessions[1]), nil); eq(dump(ns.char.sessions[1]), before)
    eq(get(ns, "rest"), 500); eq(get(ns, "rest", "xp"), 90); eq(get(ns, ELWYNN), 100); eq(get(ns, ELWYNN, "xp"), 10)
end)

-- An older version keeps `zones` and `outside` as they are, and counts on without them.
test("time played in an older version in between is not recorded, and nothing counts twice", function()
    local ns = start(); Tick(100); enter(); Tick(60); leave(); Tick(50); local s = cur(ns); FireEvent("PLAYER_LOGOUT")
    local run = s.runs[1]; local stale = run.outside
    run.leftAt = run.leftAt + 40; run.played, run.playedAtLeave, s.played = run.played + 40, run.playedAtLeave + 90, s.played + 70
    ns.ready = false; ns = relog(0); ok(run.outside.zones ~= stale.zones); Tick(700)
    s = cur(ns); eq(get(ns, "rest"), 30); eq(get(ns, "runs"), 150); eq(get(ns, ELWYNN), 800)
end)

test("damaged zones never stop a login, a close or the archive", function()
    local bad = { 5, "x", { [ELWYNN] = 3 }, { [ELWYNN] = "a b" }, { [ELWYNN] = "nan 1" }, { [ELWYNN] = "-5" }, { [ELWYNN] = { played = "x" } }, { [ELWYNN] = "" }, { [ELWYNN] = "1e999" },
        { foo = "1 2", [1.5] = "3", [-1] = "3", [true] = "4", rest = "9", runs = "9" }, { [ELWYNN] = { played = {} }, [WESTFALL] = "50 0 2" } }
    for i, zone in ipairs(bad) do
        local ns = start(); Tick(100); FireEvent("PLAYER_LOGOUT")
        local s = cur(ns); s.zones = zone; s.runs[1] = { kind = "dungeon", name = "X", leftAt = mock.clock, outside = zone, visit = { outside = zone }, stats = 4 }; s.activeRun = 1
        ns.char.sessions[1] = { start = 1600000000, stop = 1600003600, played = 3600, zones = zone, runs = { 4 } }
        ns.char.archive = { days = {}, places = {}, zones = i % 2 == 0 and zone or { ["2020-01-01"] = { sessions = 1, zones = zone }, [5] = zone, ["2020-01-02"] = zone } }
        ns.ready = false; ns = relog(0); quiet(); Tick(700); enter(); Tick(10); leave(); Tick(700)
        ns.Session.HISTORY_CAP = 1; ns.Session:NewSession(); Tick(60); ns.Session:NewSession()
        eq(#ns.char.sessions, 1); adds(ns, ns.char.sessions[1]); eq(ns.Totals.ForCharacter(ns.char).sessions, 3, "case " .. i)
        ns.History:Toggle(); ns.History:GoRange(); ns.History.pages.zones:Click(); ns.History:Select(2); ns.History.pages.zones:Click()
    end
end)

test("damaged names don't matter", function()
    local ns = start(ELWYNN, function() _G.TacoSeshDB = { version = 2, zoneNames = "x" } end); eq(ns.Zones.Name(ELWYNN), "Elwynn Forest")
    ns.db.zoneNames[ELWYNN] = {}; eq(ns.Zones.Name(ELWYNN), "Zone 37")
end)

---------------------------------------------------------------------------
-- The archive, and joining a split character
---------------------------------------------------------------------------
local function archived(ns, from, to)
    local sum = ns.Zones.NewSum(); ns.Totals.ArchivedZones(sum, ns.char, from, to); return sum
end

test("the archive keeps the zones of each day", function()
    local ns = start(); ns.Session.HISTORY_CAP = 1
    for i = 1, 4 do
        Tick(100); ns:Fire("XP", "kill", i); if i == 2 then go(WESTFALL); Tick(200); go(ELWYNN) end
        enter(); Tick(30); leave(); if i == 3 then cur(ns).zones = nil end
        ns.Session:NewSession(); mock.clock = mock.clock + 86400; ns.Session.lastTick, cur(ns).start = mock.clock, mock.clock
    end
    local sum = archived(ns); eq(sum.sessions, 2); eq(sum.zones[ELWYNN].played, 200); eq(sum.zones[ELWYNN].xp, 3); eq(sum.zones[WESTFALL].played, 200); eq(sum.zones.runs.played, 60)
    eq(sum.zones[ELWYNN].farmTime, 200); eq(sum.zones[ELWYNN].auctionTime, nil)
    local day = ns.Totals.Day(mock.clock - 4 * 86400); sum = archived(ns, day, day); eq(sum.sessions, 1); eq(sum.zones[ELWYNN].xp, 1)
    local t = ns.Totals.ForCharacter(ns.char); eq(t.sessions, 4); eq(t.stats.xp.kill, 10)
end)

test("the archive's zones survive a visit to an older version", function()
    local ns = start(); ns.Session.HISTORY_CAP = 0; Tick(100); ns.Session:NewSession(); local before = dump(ns.char.archive.zones)
    -- What 0.21.0 does at login: days and places are made anew, the rest of the archive stays.
    for _, day in pairs(ns.char.archive.days) do day.zones = nil end
    ns = relog(0); eq(dump(ns.char.archive.zones), before); eq(archived(ns).zones[ELWYNN].played, 100)
end)

test("joining a split character keeps the zones of its sessions and its archive", function()
    local HOUR = 3600
    local function record(at, level, zone, open)
        local ns = boot(nil, { noLogin = true })
        return { start = at, stop = not open and at + HOUR or nil, played = HOUR, away = 0, startLevel = level, endLevel = level, stats = ns.Stats.New(), runs = {}, zones = zone }
    end
    local now = 1700000000
    local old = { class = "MAGE", level = 30, lastSeen = now - 90 * HOUR, sessions = { record(now - 200 * HOUR, 30, { [ELWYNN] = "3600" }) },
        current = record(now - 91 * HOUR, 30, { [WESTFALL] = { played = HOUR, xp = 7 } }, true),
        archive = { days = {}, places = {}, zones = { ["2023-01-01"] = { sessions = 1, zones = { [DUROTAR] = "50 0 3" } } } } }
    local new = { class = "MAGE", guid = "Player-1", owner = "Player-1", level = 30, lastSeen = now - 10 * HOUR, sessions = { record(now - 50 * HOUR, 30, { [STORMWIND] = "3600" }) } }
    local ns = start(ELWYNN, function(m)
        m.realm, m.playerName, m.level = "", "Corin", 30
        _G.TacoSeshDB = { version = 2, characters = { ["Corin-Stormrage"] = old, ["Corin-"] = new } }
    end)
    eq(#ns.char.sessions, 3); eq(ns.char.sessions[1].zones[STORMWIND], "3600"); eq(ns.char.sessions[2].zones[WESTFALL], "3600 0 7"); eq(ns.char.sessions[3].zones[ELWYNN], "3600")
    eq(archived(ns).zones[DUROTAR].xp, 3)
end)

test("a run's loot priced after the run was left for good isn't recorded by zone", function()
    local ns = start(); Tick(700); enter(); loot(); Tick(1); leave(); price(10); Tick(700)
    eq(get(ns, "rest", "farm"), 30); eq(get(ns, "rest"), 0); eq(get(ns, "runs"), 1)
end)

test("between two heartbeats the session has all the time its zones have", function()
    local ns = start(); Tick(119); FireEvent("PLAYER_CONTROL_LOST"); eq(cur(ns).played, 119); adds(ns, cur(ns))
end)
