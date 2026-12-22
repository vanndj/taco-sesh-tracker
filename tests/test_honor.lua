local HONOR = 1792
local function withHonor(m) m.honor = { quantity = 6000, maxQuantity = 25000 } end
local function stats(ns) return ns.Session:Current().stats end
local function currency(quantity, change, id)
    mock.honor.quantity = quantity
    FireEvent("CURRENCY_DISPLAY_UPDATE", id or HONOR, quantity, change)
end

test("an honor gain counts in the session and the run", function()
    local ns = boot(withHonor); ns.Session:StartRun("World PvP", "manual")
    currency(6120, 120)
    eq(stats(ns).honor, 120); eq(ns.Session:ActiveRun().stats.honor, 120)
end)

test("honor held before login never counts", function()
    local ns = boot(withHonor); currency(6000, nil)
    eq(stats(ns).honor, 0)
end)

test("spending honor takes nothing away, and earning after it still counts", function()
    local ns = boot(withHonor)
    currency(6100, 100); currency(1100, -5000); currency(1150, 50)
    eq(stats(ns).honor, 150)
end)

test("without a change amount the difference from the last balance counts", function()
    local ns = boot(withHonor)
    currency(6100, nil); currency(5100, nil); currency(5175, nil)
    eq(stats(ns).honor, 175)
end)

test("a first balance with no baseline is only recorded", function()
    local ns = boot(); mock.honor = { quantity = 900, maxQuantity = 25000 }
    currency(900, nil); eq(stats(ns).honor, 0)
    currency(950, nil); eq(stats(ns).honor, 50)
end)

test("the same gain reported twice counts once", function()
    local ns = boot(withHonor); currency(6100, 100); currency(6100, 100)
    eq(stats(ns).honor, 100)
end)

test("honor lost to the cap does not count", function()
    local ns = boot(function(m) m.honor = { quantity = 25000, maxQuantity = 25000 } end)
    currency(25000, 200)
    eq(stats(ns).honor, 0)
end)

test("other currencies and empty updates are ignored", function()
    local ns = boot(withHonor)
    FireEvent("CURRENCY_DISPLAY_UPDATE", 1901, 500, 500); FireEvent("CURRENCY_DISPLAY_UPDATE")
    eq(stats(ns).honor, 0)
end)

test("secret currency values are never used", function()
    local ns = boot(withHonor)
    mock.secrets = { [777] = true, [4242] = true }
    FireEvent("CURRENCY_DISPLAY_UPDATE", 4242, 1, 1)
    FireEvent("CURRENCY_DISPLAY_UPDATE", HONOR, 777, 777); eq(stats(ns).honor, 0)
    FireEvent("CURRENCY_DISPLAY_UPDATE", HONOR, 777, 30); eq(stats(ns).honor, 30)
    FireEvent("CURRENCY_DISPLAY_UPDATE", HONOR, 6080, nil); eq(stats(ns).honor, 80)
end)

test("a reload or re-log does not count honor again", function()
    local ns = boot(withHonor); currency(6100, 100)
    ns = relog(0); FireEvent("PLAYER_ENTERING_WORLD", false, true); currency(6100, nil)
    eq(stats(ns).honor, 100)
    mock.honor.quantity = 6500
    ns = relog(600); FireEvent("PLAYER_ENTERING_WORLD", true, false); currency(6510, nil)
    eq(stats(ns).honor, 110)
end)

test("values that load between login and the world are a baseline, not a gain", function()
    local ns = boot(function(m)
        m.honor = { quantity = 0, maxQuantity = 25000 }; m.rank = { level = 0, earned = 0 }
    end, { noWorld = true })
    currency(6000, nil); currency(6000, 6000)
    mock.pvpKills = 9; FireEvent("PLAYER_PVP_KILLS_CHANGED", "player")
    mock.rank = { level = 3, earned = 40 }; FireEvent("UPDATE_FACTION")
    FireEvent("PLAYER_ENTERING_WORLD", true, false)
    currency(6000, nil); FireEvent("PLAYER_PVP_KILLS_CHANGED", "player"); FireEvent("UPDATE_FACTION")
    eq(stats(ns).honor, 0); eq(stats(ns).honorKills, 0); eq(stats(ns).rankPoints, 0)
    currency(6010, 10); eq(stats(ns).honor, 10)
end)

test("two gains whose events both carry the final balance are both counted", function()
    local ns = boot(withHonor); currency(6150, 100); currency(6150, 50)
    eq(stats(ns).honor, 150)
end)

test("a gain cut short by the cap counts only what fit", function()
    local ns = boot(function(m) m.honor = { quantity = 24950, maxQuantity = 25000 } end)
    currency(25000, 200); eq(stats(ns).honor, 50)
end)

test("honorable kills count from the login baseline", function()
    local ns = boot(function(m) m.pvpKills = 12 end)
    FireEvent("PLAYER_PVP_KILLS_CHANGED", "player"); eq(stats(ns).honorKills, 0)
    mock.pvpKills = 14; FireEvent("PLAYER_PVP_KILLS_CHANGED", "player"); FireEvent("PLAYER_PVP_KILLS_CHANGED", "player")
    eq(stats(ns).honorKills, 2)
end)

test("the daily reset of the kill counter loses nothing", function()
    local ns = boot(function(m) m.pvpKills = 40 end)
    mock.pvpKills = 3; FireEvent("PLAYER_PVP_KILLS_CHANGED", "player")
    eq(stats(ns).honorKills, 3)
end)

test("secret kill counts are skipped", function()
    local ns = boot(function(m) m.pvpKills = 40 end)
    mock.secrets = { [41] = true }; mock.pvpKills = 41; FireEvent("PLAYER_PVP_KILLS_CHANGED", "player")
    eq(stats(ns).honorKills, 0)
    mock.pvpKills = 42; FireEvent("PLAYER_PVP_KILLS_CHANGED", "player"); eq(stats(ns).honorKills, 2)
end)

test("rank points count across a rank-up", function()
    local ns = boot(function(m) m.rank = { level = 2, earned = 900 } end)
    mock.rank = { level = 3, earned = 50 }
    FireEvent("UPDATE_FACTION"); FireEvent("MAJOR_FACTION_RENOWN_LEVEL_CHANGED", 2800, 3, 2)
    eq(stats(ns).rankPoints, 150)
end)

test("a new season starts a new rank point baseline", function()
    local ns = boot(function(m) m.rank = { level = 5, earned = 0 } end)
    mock.rank = { level = 0, earned = 20 }; FireEvent("UPDATE_FACTION"); eq(stats(ns).rankPoints, 0)
    mock.rank = { level = 0, earned = 70 }; FireEvent("UPDATE_FACTION"); eq(stats(ns).rankPoints, 50)
end)

test("the cap is read from the client", function()
    local ns = boot(withHonor)
    local q, max = ns.Honor:Cap(); eq(q, 6000); eq(max, 25000)
    mock.honor = { quantity = 6000, maxQuantity = 0 }; eq(ns.Honor:Cap(), nil)
    mock.honor = nil; eq(ns.Honor:Cap(), nil)
    mock.secrets = { [5] = true }; mock.honor = { quantity = 5, maxQuantity = 25000 }; eq(ns.Honor:Cap(), nil)
end)

test("a client without the honor APIs or events loads fine", function()
    local ns = boot(function(m)
        C_CurrencyInfo, GetPVPSessionStats, C_MajorFactions = nil, nil, nil
        m.missingEvents = { CURRENCY_DISPLAY_UPDATE = true, PLAYER_PVP_KILLS_CHANGED = true, MAJOR_FACTION_RENOWN_LEVEL_CHANGED = true }
    end)
    FireEvent("UPDATE_FACTION")
    ok(ns.ready); eq(ns.Honor:Cap(), nil); eq(stats(ns).honor, 0)
end)

test("events before login are ignored", function()
    local ns = boot(withHonor, { noLogin = true })
    currency(6100, 100); FireEvent("PLAYER_PVP_KILLS_CHANGED", "player"); FireEvent("PLAYER_LOGIN")
    eq(stats(ns).honor, 0)
end)
