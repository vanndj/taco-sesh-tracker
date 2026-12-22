-- Battleground results, deaths, repair costs and loot value: how they are recorded.
local CLOTH = "|cnIQ1:|Hitem:2589:0|h[Linen Cloth]|h|r"
local SWORD = "|cnIQ2:|Hitem:1234:0|h[Sword]|h|r"
local function current(ns) return ns.Session:Current() end
local function stats(ns) return current(ns).stats end
local function money(n) mock.money = n; FireEvent("PLAYER_MONEY") end
local function durability(cost) mock.repairCost = cost; FireEvent("UPDATE_INVENTORY_DURABILITY") end
local function looted(link, n) FireEvent("CHAT_MSG_LOOT", "You receive loot: " .. link .. (n and ("x" .. n) or "") .. ".") end
local function world() FireEvent("PLAYER_ENTERING_WORLD", false, false) end
local function enterBG(name, map)
    mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID = true, "pvp", name or "Alterac Valley", map or 30
    mock.matchState, mock.matchDuration, mock.winner, mock.side = 3, 10, nil, 0
    world()
end
local function leave()
    mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID = false, "none", nil, nil
    mock.matchState, mock.matchDuration, mock.winner = 0, 0, nil
    world()
end
local function finish(winner)
    mock.matchState, mock.winner = 5, winner
    FireEvent("PVP_MATCH_COMPLETE", winner, 600)
end
local function runs(ns) return current(ns).runs end
local function count(ns) return ns.Stats.Matches(runs(ns)) end
-- A saved record from before these numbers existed.
local function makeOld(st) st.deaths, st.lootValue, st.gold.repairs = nil, nil, nil end

---------------------------------------------------------------------------
-- Deaths
---------------------------------------------------------------------------
test("a death counts for the session and the run", function()
    local ns = boot(); FireEvent("PLAYER_DEAD"); eq(stats(ns).deaths, 1)
    enterBG(); Tick(5); FireEvent("PLAYER_DEAD"); Tick(30); FireEvent("PLAYER_DEAD")
    eq(stats(ns).deaths, 3); eq(runs(ns)[1].stats.deaths, 2)
end)

test("one death reported twice in a moment counts once, and feigning doesn't count", function()
    local ns = boot(); FireEvent("PLAYER_DEAD"); FireEvent("PLAYER_DEAD"); eq(stats(ns).deaths, 1)
    Tick(60); mock.feign = true; FireEvent("PLAYER_DEAD"); eq(stats(ns).deaths, 1)
end)

test("logging in dead is not another death, but the next one is", function()
    local ns = boot(); FireEvent("PLAYER_DEAD"); mock.dead.player = true
    ns = relog(60); Tick(5); FireEvent("PLAYER_DEAD"); eq(stats(ns).deaths, 1)
    mock.dead.player = false; FireEvent("PLAYER_ALIVE"); Tick(5); FireEvent("PLAYER_DEAD"); eq(stats(ns).deaths, 2)
end)

test("a ghost at login that comes back to life can die again", function()
    local ns = boot(function(m) m.ghost = true end)
    mock.ghost = false; FireEvent("PLAYER_UNGHOST"); Tick(5); FireEvent("PLAYER_DEAD"); eq(stats(ns).deaths, 1)
end)

---------------------------------------------------------------------------
-- Repairs
---------------------------------------------------------------------------
local function vendor(m) m.money, m.repairCost, m.canRepair = 2061987, 2455, true end

test("a single item's repair is told from other spending, whichever number moves first", function()
    for _, moneyFirst in ipairs({ true, false }) do
        local ns = boot(vendor); FireEvent("MERCHANT_SHOW")
        if moneyFirst then money(2061605); durability(2073) else durability(2073); money(2061605) end
        local g = stats(ns).gold
        eq(g.spent, 382); eq(g.repairs, 382); eq(ns.Stats.NetGold(stats(ns)), -382)
        money(2061505); eq(g.spent, 482); eq(g.repairs, 382)
    end
end)

test("repairing everything counts in full, also in the run", function()
    local ns = boot(vendor); ns.Session:StartRun("Farm"); FireEvent("MERCHANT_SHOW")
    mock.repairCost = 0; money(2061987 - 2455)
    eq(stats(ns).gold.repairs, 2455); eq(runs(ns)[1].stats.gold.repairs, 2455)
end)

test("buying things is not a repair, nor is a repair the guild bank paid", function()
    local ns = boot(vendor); FireEvent("MERCHANT_SHOW")
    money(2000000); eq(stats(ns).gold.repairs, 0)
    Tick(10); durability(0); Tick(10); money(1990000)
    eq(stats(ns).gold.repairs, 0); eq(stats(ns).gold.spent, 71987)
end)

test("the cost is only read at a vendor who repairs", function()
    local ns = boot(function(m) vendor(m); m.canRepair = false end); FireEvent("MERCHANT_SHOW")
    mock.repairCost = 0; money(2061000); eq(stats(ns).gold.repairs, 0)
    FireEvent("MERCHANT_CLOSED"); mock.canRepair = true
    Tick(10); FireEvent("MERCHANT_SHOW"); mock.repairCost = 500; FireEvent("UPDATE_INVENTORY_DURABILITY")
    FireEvent("MERCHANT_CLOSED"); mock.repairCost = 0; money(2060900); eq(stats(ns).gold.repairs, 0)
end)

test("a repair cost that can't be read counts nothing", function()
    local ns = boot(vendor); mock.repairCost = mock.secret(); FireEvent("MERCHANT_SHOW"); money(2061000)
    eq(stats(ns).gold.repairs, 0); eq(stats(ns).gold.spent, 987)
end)

---------------------------------------------------------------------------
-- Loot value
---------------------------------------------------------------------------
test("looted items count at vendor price, and selling them later changes nothing", function()
    local ns = boot(function(m) m.itemPrice = { [CLOTH] = 13, [SWORD] = 900 } end)
    looted(CLOTH, 4); looted(SWORD)
    FireEvent("LOOT_OPENED"); money(100); FireEvent("LOOT_CLOSED"); Tick(5)
    eq(stats(ns).lootValue, 952); eq(ns.Stats.FarmValue(stats(ns)), 1052)
    FireEvent("MERCHANT_SHOW"); money(1052)
    eq(stats(ns).gold.vendor, 952); eq(ns.Stats.FarmValue(stats(ns)), 1052)
end)

test("bought and received items have no loot value, but still count as items", function()
    local ns = boot(function(m) m.itemPrice = { [SWORD] = 900 } end)
    FireEvent("CHAT_MSG_LOOT", "You receive item: " .. SWORD .. ".")
    eq(stats(ns).lootValue, 0); eq(stats(ns).loot.count, 1)
end)

test("an item the client hasn't loaded yet is priced when it has", function()
    local ns = boot(); looted(CLOTH, 4); looted(CLOTH); eq(stats(ns).lootValue, 0)
    mock.itemPrice = { [CLOTH] = 13 }
    FireEvent("GET_ITEM_INFO_RECEIVED", 1234, true); eq(stats(ns).lootValue, 0)
    FireEvent("GET_ITEM_INFO_RECEIVED", 2589, true); eq(stats(ns).lootValue, 65)
    FireEvent("GET_ITEM_INFO_RECEIVED", 2589, true); eq(stats(ns).lootValue, 65)
end)

test("quest gold counts as farm value, mail doesn't", function()
    local ns = boot(); local st = stats(ns)
    st.gold.quest, st.gold.mail, st.gold.other, st.gold.loot = 100, 50, 25, 10
    eq(ns.Stats.FarmValue(st), 110)
end)

---------------------------------------------------------------------------
-- Records from before
---------------------------------------------------------------------------
test("older records stay unknown instead of becoming zero", function()
    local ns = boot(function(m) m.itemPrice = { [CLOTH] = 13 } end); makeOld(stats(ns))
    ns = relog(60)
    FireEvent("PLAYER_DEAD"); looted(CLOTH)
    ns.Stats.Repair(stats(ns))
    local st = stats(ns)
    eq(st.deaths, nil); eq(st.lootValue, nil); eq(st.gold.repairs, nil); eq(ns.Stats.FarmValue(st), nil)
    local copy = ns.Stats.Copy(st)
    eq(copy.deaths, nil); eq(copy.lootValue, nil); eq(copy.gold.repairs, nil)
    ns.Session:NewSession(); eq(stats(ns).deaths, 0)
end)

test("damaged values become unknown", function()
    local ns = boot(); local st = stats(ns)
    st.deaths, st.lootValue, st.gold.repairs = "x", {}, true
    ns.Stats.Repair(st)
    eq(st.deaths, nil); eq(st.lootValue, nil); eq(st.gold.repairs, nil)
end)

test("a copy keeps the new counters", function()
    local ns = boot(); local st = stats(ns); st.deaths, st.lootValue, st.gold.repairs = 2, 30, 4
    local c = ns.Stats.Copy(st); eq(c.deaths, 2); eq(c.lootValue, 30); eq(c.gold.repairs, 4)
end)

---------------------------------------------------------------------------
-- Match results
---------------------------------------------------------------------------
test("a finished match is won or lost by the player's side in it", function()
    local ns = boot()
    for _, c in ipairs({ { 0, 0, "win" }, { 1, 0, "loss" }, { 1, 1, "win" }, { 0, 1, "loss" }, { 255, 0, "draw" } }) do
        enterBG(); mock.side = c[2]; Tick(60); finish(c[1])
        local run = ns.Session:ActiveRun()
        eq(run.result, c[3]); eq(run.matchWinner, c[1]); eq(run.matchSide, c[2])
        leave(); eq(run.result, c[3]); Tick(30)
    end
    local m = count(ns); eq(m.win, 2); eq(m.loss, 2); eq(m.draw, 1); eq(m.left, 0)
end)

test("a winner named before the match is over is ignored", function()
    local ns = boot(); enterBG(); mock.winner = 1; FireEvent("PVP_MATCH_STATE_CHANGED"); Tick(120)
    eq(ns.Session:ActiveRun().result, nil)
    finish(0); eq(ns.Session:ActiveRun().result, "win")
end)

test("a winner that shows up late is still recorded", function()
    local ns = boot(); enterBG(); Tick(60); mock.side = nil; finish(0); eq(ns.Session:ActiveRun().result, nil)
    mock.side = 0; Tick(3); eq(ns.Session:ActiveRun().result, "win")
end)

test("the event's winner is used when the client's own can't be read", function()
    local ns = boot(); enterBG(); Tick(60)
    mock.matchState, mock.winner = 5, mock.secret()
    FireEvent("PVP_MATCH_COMPLETE", 0, 600); eq(ns.Session:ActiveRun().result, "win")
end)

test("a match whose winner can't be read has no result and isn't one left early", function()
    local ns = boot(); enterBG(); Tick(60); mock.side = nil; finish(nil); leave()
    eq(runs(ns)[1].result, nil); eq(count(ns).unknown, 1)
end)

test("a match left early is neither won nor lost", function()
    local ns = boot(); enterBG(); Tick(60); leave()
    eq(runs(ns)[1].result, "left"); local m = count(ns); eq(m.left, 1); eq(m.win + m.loss + m.draw, 0)
end)

test("going straight into another match leaves the first", function()
    local ns = boot(); enterBG(); Tick(60); enterBG(); eq(runs(ns)[1].result, "left"); eq(runs(ns)[2].result, nil)
end)

test("logging out of a match and not coming back leaves it", function()
    local ns = boot(); enterBG(); Tick(60)
    ns = relog(60, function() leave() end); eq(runs(ns)[1].result, "left")
end)

test("a reload keeps the match and its result", function()
    local ns = boot(); enterBG(); Tick(60); ns = relog(0); Tick(60); finish(0)
    eq(#runs(ns), 1); eq(runs(ns)[1].result, "win")
    ns = relog(0); eq(#runs(ns), 1); eq(runs(ns)[1].result, "win"); eq(count(ns).win, 1)
end)

test("a new session in the middle of a match counts the match once", function()
    local ns = boot(); enterBG(); Tick(60); ns.Session:NewSession(); Tick(60); finish(0)
    eq(ns.char.sessions[1].runs[1].result, "split"); eq(runs(ns)[1].result, "win"); eq(runs(ns)[1].partial, true)
    local m = count(ns); eq(m.win, 1); eq(m.winRuns, 0) -- only part of its honor is here
    m = ns.Stats.Matches(ns.char.sessions[1].runs); eq(m.win + m.left + m.unknown, 0)
end)

test("a new session on the results screen leaves the match with the old one", function()
    local ns = boot(); enterBG(); Tick(60); finish(0); ns.Session:NewSession(); Tick(120)
    FireEvent("PVP_MATCH_STATE_CHANGED")
    eq(ns.char.sessions[1].runs[1].result, "win"); eq(runs(ns)[1].result, "split"); eq(count(ns).win, 0)
    leave(); eq(runs(ns)[1].result, "split")
end)

test("honor per win and per loss", function()
    local ns = boot()
    for i, honor in ipairs({ 300, 320, 255 }) do
        enterBG(); Tick(60); ns:Fire("HONOR", honor); finish(i == 3 and 1 or 0); leave(); Tick(30)
    end
    local m = count(ns); eq(m.winHonor / m.winRuns, 310); eq(m.lossHonor / m.lossRuns, 255)
end)

test("runs from before have an unknown result, and other runs none", function()
    local ns = boot(); ns.Session:StartRun("Farm"); ns.Session:StopRun()
    runs(ns)[2] = { name = "Alterac Valley", kind = "battleground", matchDone = true, stop = 1, stats = ns.Stats.New() }
    local m = count(ns); eq(m.unknown, 1); eq(m.old, 1); eq(m.win, 0)
end)

---------------------------------------------------------------------------
-- One match, one result, whatever happens to its runs
---------------------------------------------------------------------------
-- Every result of the character, over all sessions.
local function all(ns)
    local list = {}
    for _, s in ipairs(ns.char.sessions) do for _, r in ipairs(s.runs) do list[#list + 1] = r end end
    for _, r in ipairs(runs(ns)) do list[#list + 1] = r end
    return ns.Stats.Matches(list)
end
local function zone() FireEvent("ZONE_CHANGED_NEW_AREA") end

test("two new sessions on the results screen still count the match once", function()
    local ns = boot(); enterBG(); Tick(60); finish(0); ns.Session:NewSession(); ns.Session:NewSession(); leave()
    eq(all(ns).win, 1)
end)

test("a winner that becomes readable after a new session isn't given to it", function()
    local ns = boot(); enterBG(); Tick(60); mock.side = nil; finish(0); ns.Session:NewSession()
    mock.side = 0; Tick(120); leave(); local m = all(ns); eq(m.win, 0); eq(m.unknown, 1)
end)

test("stopping the run on the results screen counts the match once", function()
    local ns = boot(); enterBG(); Tick(60); finish(0); ns.Session:StopRun(); zone(); leave(); eq(all(ns).win, 1)
    enterBG(); Tick(60); finish(0); ns.Session:StopRun(); ns = relog(0); Tick(60); leave(); eq(all(ns).win, 2)
    enterBG(); Tick(60); finish(0); ns.Session:StopRun(); ns.Session:NewSession(); leave(); eq(all(ns).win, 3)
end)

test("a run stopped in mid-match hands the match to the one that follows", function()
    local ns = boot(); enterBG(); Tick(60); ns.Session:StopRun(); zone(); Tick(60); mock.matchDuration = 130; finish(0); leave()
    local m = all(ns); eq(m.win, 1); eq(m.left, 0); eq(m.winRuns, 0)
end)

test("a run stopped in mid-match gets the result when none follows", function()
    local ns = boot(); enterBG(); Tick(60); ns.Session:StartRun("Farm"); Tick(60); finish(1); leave()
    eq(runs(ns)[1].result, "loss"); eq(runs(ns)[1].partial, true); eq(all(ns).loss, 1)
end)

test("a match left after its run was stopped is one left early", function()
    local ns = boot(); enterBG(); Tick(60); ns.Session:StopRun(); Tick(60); leave()
    eq(runs(ns)[1].result, "left")
    enterBG(); Tick(60); ns.Session:StopRun(); enterBG(); finish(0); leave()
    eq(runs(ns)[2].result, "left"); eq(runs(ns)[3].result, "win"); eq(runs(ns)[3].partial, nil)
end)

test("leaving a match early into a dungeon is leaving it early", function()
    local ns = boot(); enterBG(); Tick(60)
    mock.instanceType, mock.instanceName, mock.mapID, mock.matchState = "party", "The Deadmines", 36, 0; world()
    eq(runs(ns)[1].result, "left"); eq(runs(ns)[2].kind, "dungeon")
end)

test("a match from a session that ran out without a logout was left", function()
    local ns = boot(); enterBG(); Tick(60)
    ns.Session.OnLogout = function() end
    ns = relog(7200, function() leave() end)
    eq(ns.char.sessions[1].runs[1].result, "left")
end)

test("selling damaged gear isn't a repair, nor is what is bought after it", function()
    for _, event in ipairs({ true, false }) do
        local ns = boot(vendor); FireEvent("MERCHANT_SHOW")
        mock.repairCost = 0
        if event then FireEvent("UPDATE_INVENTORY_DURABILITY") end
        money(2062987); money(2061000); eq(stats(ns).gold.repairs, 0)
        Tick(30); money(2060000); eq(stats(ns).gold.repairs, 0)
    end
end)

test("buying right after the guild bank paid for repairs isn't a repair", function()
    local ns = boot(vendor); FireEvent("MERCHANT_SHOW")
    RepairAllItems(true); durability(0); money(2060000); eq(stats(ns).gold.repairs, 0)
    Tick(10); mock.repairCost = 300; FireEvent("UPDATE_INVENTORY_DURABILITY"); RepairAllItems(); durability(0); money(2059700)
    eq(stats(ns).gold.repairs, 300)
end)

test("an item priced late counts for the session and run it was looted in", function()
    local ns = boot(); ns.Session:StartRun("Farm"); looted(CLOTH, 2); local run = runs(ns)[1]
    ns.Session:NewSession(); mock.itemPrice = { [CLOTH] = 13 }; FireEvent("GET_ITEM_INFO_RECEIVED", 2589, true)
    eq(stats(ns).lootValue, 0); eq(ns.char.sessions[1].stats.lootValue, 26); eq(run.stats.lootValue, 26)
end)

test("a damaged older session doesn't stop a battleground from starting", function()
    local ns = boot(); ns.char.sessions[1] = { stats = ns.Stats.New() }; enterBG(); eq(#runs(ns), 1)
    leave(); ns.char.sessions[1].runs = { false, "x" }; enterBG(); eq(#runs(ns), 2)
end)
