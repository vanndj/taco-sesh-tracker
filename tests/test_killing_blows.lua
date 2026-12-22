-- Killing blows on players: the client's lifetime statistic, or the scoreboard without one.
local COMPLETE = 5
local function stats(ns) return ns.Session:Current().stats end
local function enterBG()
    mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID = true, "pvp", "Alterac Valley", 30
    mock.matchState, mock.matchDuration = 3, 60
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
end
local function finish()
    mock.matchState = COMPLETE
    FireEvent("PVP_MATCH_COMPLETE", 0, 600)
    Tick(10)
end

test("killing blows count from the login baseline, in the session and the run", function()
    local ns = boot(function(m) m.killingBlows = 900 end); enterBG()
    FireEvent("CRITERIA_UPDATE"); eq(stats(ns).killingBlows, 0)
    mock.killingBlows = 901; FireEvent("PARTY_KILL", "Player-9", "Player-8"); FireEvent("CRITERIA_UPDATE")
    mock.killingBlows = 903; FireEvent("PLAYER_PVP_KILLS_CHANGED", "player")
    eq(stats(ns).killingBlows, 3); eq(ns.Session:ActiveRun().stats.killingBlows, 3)
end)

test("a lifetime total that loads late is a baseline, not a gain", function()
    local ns = boot(function(m) m.killingBlows = 0 end)
    mock.killingBlows = 900; FireEvent("CRITERIA_UPDATE"); eq(stats(ns).killingBlows, 0)
    mock.killingBlows = 901; FireEvent("CRITERIA_UPDATE"); eq(stats(ns).killingBlows, 1)
end)

test("a small lifetime total that loads late is a baseline too", function()
    local ns = boot(function(m) m.killingBlows = 0 end)
    mock.killingBlows = 15; FireEvent("CRITERIA_UPDATE"); eq(stats(ns).killingBlows, 0)
    mock.killingBlows = 16; FireEvent("CRITERIA_UPDATE"); eq(stats(ns).killingBlows, 1)
end)

test("a character's first killing blow counts", function()
    local ns = boot(function(m) m.killingBlows = 0 end)
    mock.killingBlows = 1; FireEvent("CRITERIA_UPDATE"); eq(stats(ns).killingBlows, 1)
end)

test("a statistic that only updates after the match counts in full", function()
    local ns = boot(function(m) m.killingBlows = 900 end); enterBG()
    mock.killingBlows = 925; FireEvent("CRITERIA_UPDATE"); eq(stats(ns).killingBlows, 25)
end)

test("blows taken from the scoreboard are not counted again when the statistic catches up", function()
    for _, case in ipairs({ { 0, 7, 7 }, { 0, 1, 1 }, { 900, 905, 5 } }) do
        local ns = boot(function(m) m.killingBlows = case[1] end); enterBG()
        if case[1] > 0 then mock.killingBlows = nil end
        mock.score = { killingBlows = case[3] }; finish(); eq(stats(ns).killingBlows, case[3])
        mock.killingBlows = case[2]; FireEvent("CRITERIA_UPDATE"); eq(stats(ns).killingBlows, case[3])
        mock.killingBlows = case[2] + 2; FireEvent("CRITERIA_UPDATE"); eq(stats(ns).killingBlows, case[3] + 2)
    end
end)

test("the tooltip lists killing blows with honor even at zero", function()
    local ns = boot(); local s = ns.Session:Current(); s.played, s.stats.honor, s.stats.honorKills = 3600, 400, 61
    ns.LiveWindow:ShowTooltip(ns.LiveWindow.frame); ok(tipCard(ns, "honor"):find("Killing blows | 0 | 0/hr", 1, true))
end)

test("a killing blow without honor still shows in history", function()
    local ns = boot(); ns.Session:Current().stats.killingBlows = 1
    ns.History:Toggle(); ns.History:SetTab("honor")
    ok(listText(ns.History.breakdown):find("Killing blows | 1", 1, true))
end)

test("a reload does not count killing blows again", function()
    local ns = boot(function(m) m.killingBlows = 900 end)
    mock.killingBlows = 902; FireEvent("CRITERIA_UPDATE")
    ns = relog(0); FireEvent("PLAYER_ENTERING_WORLD", false, true); FireEvent("CRITERIA_UPDATE")
    eq(stats(ns).killingBlows, 2)
end)

test("secret totals are skipped and caught up later", function()
    local ns = boot(function(m) m.killingBlows = 900 end)
    mock.secrets = { [901] = true }; mock.killingBlows = 901; FireEvent("CRITERIA_UPDATE"); eq(stats(ns).killingBlows, 0)
    mock.killingBlows = 902; FireEvent("CRITERIA_UPDATE"); eq(stats(ns).killingBlows, 2)
end)

test("without the statistic the scoreboard is read once the match is over", function()
    local ns = boot(); enterBG(); mock.score = { killingBlows = 7 }
    FireEvent("CRITERIA_UPDATE"); Tick(5); eq(stats(ns).killingBlows, 0)
    finish(); eq(stats(ns).killingBlows, 7); eq(ns.Session:ActiveRun().stats.killingBlows, 7)
    finish(); eq(stats(ns).killingBlows, 7)
end)

test("a statistic stuck at zero also falls back to the scoreboard", function()
    local ns = boot(function(m) m.killingBlows = 0 end); enterBG(); mock.score = { killingBlows = 4 }
    finish(); eq(stats(ns).killingBlows, 4)
end)

test("the scoreboard is left alone when the statistic works", function()
    local ns = boot(function(m) m.killingBlows = 900 end); enterBG()
    mock.killingBlows = 902; FireEvent("CRITERIA_UPDATE"); mock.score = { killingBlows = 5 }
    finish(); eq(stats(ns).killingBlows, 2)
end)

test("a secret or missing scoreboard counts nothing", function()
    local ns = boot(); enterBG(); finish(); eq(stats(ns).killingBlows, 0)
    mock.secrets = { [7] = true }; mock.score = { killingBlows = 7 }; finish(); eq(stats(ns).killingBlows, 0)
end)

test("a client without the killing blow APIs loads fine", function()
    local ns = boot(function(m)
        GetAchievementCriteriaInfoByID = nil; C_PvP.GetScoreInfoByPlayerGuid = nil
        m.missingEvents = { CRITERIA_UPDATE = true }
    end)
    enterBG(); finish(); ok(ns.ready); eq(stats(ns).killingBlows, 0)
end)

test("killing blows are repaired, copied and only go up", function()
    local Stats = boot().Stats; local s = Stats.New()
    s.killingBlows = nil; Stats.Repair(s); eq(s.killingBlows, 0)
    Stats.AddKillingBlows(s, 3); Stats.AddKillingBlows(s, -1); eq(Stats.Copy(s).killingBlows, 3)
end)

test("killing blows show beside the sword, in the tooltip, history and share line", function()
    local ns = boot(); local s = ns.Session:Current(); s.played = 3600
    local L = ns.LiveWindow.lines
    ns.LiveWindow:Refresh(); ok(not L.kills:GetText():find("KB"))
    s.stats.honorKills = 1; ns.History:Toggle(); ns.History:SetTab("honor") -- at zero, history leaves them out
    ok(listText(ns.History.breakdown):find("Honorable kills")); ok(not listText(ns.History.breakdown):find("Killing"))
    ns.History:Toggle()
    s.stats.killingBlows, s.stats.honorKills, s.stats.honor = 12, 61, 400
    ns.LiveWindow:Refresh(); ok(L.kills:GetText():find("0  12|cff%x+ KB|r"), L.kills:GetText())
    ns.LiveWindow:ShowTooltip(ns.LiveWindow.frame); ok(tipCard(ns, "honor"):find("Killing blows | 12 | 12/hr", 1, true))
    ns.History:Toggle(); ns.History:SetTab("honor")
    ok(listText(ns.History.breakdown):find("Killing blows | 12 | 12/hr", 1, true))
    ok(ns.Format.Summary(s):find("61 HK, 12 KB", 1, true), ns.Format.Summary(s))
end)

test("after a new session in a match the scoreboard only adds the blows since then", function()
    local ns = boot(); enterBG(); ns:Fire("KILLING_BLOW", 3); ns.Session:NewSession()
    ns:Fire("KILLING_BLOW", 1); ns.Session:NewSession()
    mock.score = { killingBlows = 6 }; finish()
    eq(stats(ns).killingBlows, 2); eq(ns.Session:ActiveRun().stats.killingBlows, 2)
end)
