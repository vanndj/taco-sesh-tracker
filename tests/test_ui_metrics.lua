-- Battleground results, deaths, repairs and farm value on the live window, its tooltip and history.
local function setup(m)
    m.level = 60
    m.honor = { quantity = 14380, maxQuantity = 25000 }
end
local function world() FireEvent("PLAYER_ENTERING_WORLD", false, false) end
local function enterBG()
    mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID = true, "pvp", "Alterac Valley", 30
    mock.matchState, mock.matchDuration, mock.winner, mock.side = 3, 10, nil, 0
    world()
end
local function leave()
    mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID = false, "none", nil, nil
    mock.matchState, mock.matchDuration = 0, 0
    world()
end
local function finish(winner)
    mock.matchState, mock.winner = 5, winner
    FireEvent("PVP_MATCH_COMPLETE", winner, 600)
end
-- Plays whole matches: { honor, winner } each. The player is Horde (0).
local function play(ns, list)
    for _, m in ipairs(list) do
        enterBG(); Tick(900); ns:Fire("HONOR", m[1]); finish(m[2]); leave(); Tick(60)
    end
end
local function live(ns) ns.LiveWindow:Refresh(); return ns.LiveWindow.lines end
local function makeOld(r)
    r.stats.deaths, r.stats.lootValue, r.stats.gold.repairs = nil, nil, nil
    for _, run in ipairs(r.runs or {}) do run.scored, run.result = nil, nil; makeOld(run) end
end
local function tip(ns, key)
    ns.LiveWindow.frame:GetScript("OnEnter")(ns.LiveWindow.frame)
    return key and tipCard(ns, key) or tipText(ns)
end
local function history(ns, tab)
    local H = ns.History
    if not (H.frame and H.frame:IsShown()) then H:Toggle() end
    H:SetTab(tab)
    return H
end
local function text(fs) return plain(fs:GetText()) end
local function has(s, part) ok(s:find(part, 1, true), "no '" .. part .. "' in:\n" .. s) end
local function hasNot(s, part) ok(not s:find(part, 1, true), "'" .. part .. "' in:\n" .. s) end

---------------------------------------------------------------------------
-- Live window
---------------------------------------------------------------------------
test("a session with nothing to tell looks as before", function()
    local ns = boot(setup); local L = live(ns)
    eq(L.deaths:IsShown(), false); eq(text(L.notable), "")
    eq(L.loot._points[#L.loot._points][2], L.kills)
end)

test("deaths stand between kills and loot once there are any", function()
    local ns = boot(setup); FireEvent("PLAYER_DEAD"); local L = live(ns)
    eq(L.deaths:IsShown(), true); eq(text(L.deaths):match("%d+"), "1")
    eq(L.loot._points[#L.loot._points][2], L.deaths)
    ns.LiveWindow:SetCompact(true); eq(L.deaths:IsShown(), false)
end)

test("the badge and the bottom row show how matches went", function()
    local ns = boot(setup); ns.Session:Current().stats.loot.notable = { "[Sword]" }
    enterBG(); Tick(60); local L = live(ns)
    eq(L.runCount:IsShown(), false); eq(text(L.notable), "1 notable") -- no result yet
    finish(0); L = live(ns)
    eq(L.runCount:IsShown(), true); eq(text(L.runCount), "Won"); eq(text(L.notable), "1 won")
    leave(); Tick(30); eq(text(live(ns).notable), "1 won") -- between two matches
    enterBG(); Tick(60); eq(live(ns).runCount:IsShown(), false); finish(1)
    eq(text(live(ns).runCount), "Lost"); eq(text(L.notable), "1 won 1 lost")
    leave(); ns.Session:StartRun("Farm"); eq(text(live(ns).notable), "") -- the manual run's own, none yet
end)

test("a long record is shortened when the row is full", function()
    local ns = boot(setup); local st = ns.Session:Current().stats
    play(ns, { { 100, 0 }, { 100, 1 }, { 100, 255 } })
    eq(text(live(ns).notable), "1 won 1 lost 1 draw")
    st.kills, st.killingBlows, st.deaths, st.loot.count = 1234, 250, 12, 1500
    eq(text(live(ns).notable), "1-1-1")
end)

-- Where the notable text hangs: after the loot count, or at the right edge.
local function beside(L)
    local p = L.notable._points
    eq(#p, 1, "one point")
    if p[1][1] == "TOPRIGHT" then return false end
    eq(p[1][1], "LEFT"); eq(p[1][2], L.loot); eq(p[1][3], "RIGHT"); eq(p[1][4], 6); eq(p[1][5], 0)
    return true
end

test("notable loot sits after the loot count, a match record at the right edge", function()
    local ns = boot(setup); local L = live(ns)
    eq(beside(L), true) -- empty
    ns.Session:Current().stats.loot.notable = { "[Sword]" }
    eq(beside(live(ns)), true)
    FireEvent("PLAYER_DEAD"); eq(beside(live(ns)), true)
    enterBG(); Tick(60); finish(0); eq(beside(live(ns)), false)
    leave(); Tick(30); eq(beside(live(ns)), false)
    ns.Session:StartRun("Farm"); eq(beside(live(ns)), true)
    ns.Session:StopRun(); enterBG(); Tick(60); finish(1); eq(beside(live(ns)), false)
end)

test("notable loot is cut to its number when the row is full, in every theme", function()
    for _, key in ipairs({ "default", "classic", "blizzard" }) do
        local ns = boot(setup); ns.Theme:SetTheme(key)
        local st = ns.Session:Current().stats
        for i = 1, 80 do st.loot.notable[i] = "[Item]" end
        st.kills, st.deaths, st.loot.count = 12345, 12, 1234
        local L = live(ns)
        eq(text(L.notable), "80 notable", key)
        local function row()
            return L.kills:GetStringWidth() + 8 + L.deaths:GetStringWidth() + 8 + L.loot:GetStringWidth()
                + 6 + L.notable:GetStringWidth()
        end
        ok(row() <= 204, key .. ": " .. row())
        st.killingBlows = 250
        eq(text(live(ns).notable), "80", key)
        ok(L.notable:GetText():find(ns.Theme:Code("semantic.positive"), 1, true), "green")
        ok(row() <= 204, key .. ": " .. row()); eq(beside(L), true)
        st.killingBlows = 0
        eq(text(live(ns).notable), "80 notable", key)
    end
end)

test("a full row with no notable loot causes no error", function()
    local ns = boot(setup); local st = ns.Session:Current().stats
    local L = ns.LiveWindow.lines
    local get = L.notable.GetText
    L.notable.GetText = function(self) local t = get(self); if t ~= "" then return t end end -- as the client does
    st.kills, st.killingBlows, st.deaths, st.loot.count = 123456, 23456, 1234, 123456
    ns.LiveWindow:Refresh()
end)

test("the compact line names the result", function()
    local ns = boot(setup); ns.LiveWindow:SetCompact(true); enterBG(); Tick(840); finish(0)
    has(text(live(ns).compactLeft), "Alterac Valley Won  14m")
end)

test("farm value as the big number keeps gold an hour in its row", function()
    local ns = boot(setup); local s = ns.Session:Current(); s.played = 3600
    TacoSeshDB.settings.live.hero = "farm"
    s.stats.gold.loot, s.stats.gold.vendor, s.stats.lootValue = 80000, 50000, 150000
    local L = live(ns)
    eq(ns.LiveWindow:HeroStat(s), "farm"); has(text(L.heroUnit), "farm / hr"); has(L.hero:GetText(), "23|T")
    eq(text(L.ttlLabel), "farm value"); has(L.ttl:GetText(), "23|T"); has(L.gold:GetText(), "13|T")
    eq(ns.LiveWindow:CompactRate(s), "23g farm/hr")
    s.stats.lootValue = nil -- a session from before
    eq(ns.LiveWindow:PinUsable("farm", s), false); eq(ns.LiveWindow:HeroStat(s), "gold"); live(ns)
end)

---------------------------------------------------------------------------
-- Tooltip
---------------------------------------------------------------------------
test("the tooltip's honor card tells how matches went and what they paid", function()
    local ns = boot(setup); play(ns, { { 300, 0 }, { 320, 0 }, { 255, 1 } })
    local card = tip(ns, "honor")
    has(card, "Battlegrounds | 2 won, 1 lost"); has(card, "Honor per win | 310"); has(card, "Honor per loss | 255")
    hasNot(tip(ns), "death")
    FireEvent("PLAYER_DEAD"); has(tip(ns), ", 1 death\n"); Tick(60); FireEvent("PLAYER_DEAD"); has(tip(ns), ", 2 deaths\n")
end)

test("without results the honor card has no battleground lines", function()
    local ns = boot(setup); ns.Session:Current().stats.honor = 10
    hasNot(tip(ns, "honor"), "Battlegrounds"); hasNot(tip(ns, "honor"), "Honor per")
end)

test("the gold card splits repairs from other spending and ends with farm value", function()
    local ns = boot(setup); local s = ns.Session:Current(); s.played = 3600
    local g = s.stats.gold
    g.vendor, g.quest, g.loot, g.mail, g.other, g.spent, g.repairs = 41000, 18000, 8600, 797, 300, 14500, 9000
    s.stats.lootValue = 100000
    local card = tip(ns, "gold")
    has(card, "Repairs | 90"); has(card, "Other spending | 55"); hasNot(card, "Spent"); has(card, "Net"); has(card, "Farm value | 12 66 | 12g/hr")
    g.repairs, s.stats.lootValue = 0, 0; card = tip(ns, "gold")
    has(card, "Spent | 1 45"); hasNot(card, "Repairs"); hasNot(card, "Farm value")
    g.repairs, s.stats.lootValue = nil, nil; card = tip(ns, "gold")
    has(card, "Spent | 1 45"); hasNot(card, "Farm value")
    g.repairs = 14500; hasNot(tip(ns, "gold"), "Other spending")
end)

test("loot worth something gets a gold card before any gold is earned", function()
    local ns = boot(setup); ns.Session:Current().stats.lootValue = 500; has(tip(ns, "gold"), "Farm value | 5")
end)

---------------------------------------------------------------------------
-- History
---------------------------------------------------------------------------
test("history's honor tab shows results, honor per win and loss, and every match's win rate", function()
    local ns = boot(setup); play(ns, { { 300, 0 }, { 200, 1 } }); ns.Session:NewSession()
    play(ns, { { 310, 0 }, { 290, 0 } }); FireEvent("PLAYER_DEAD")
    local H = history(ns, "honor"); local rows = listText(H.breakdown)
    has(rows, "Deaths | 1 |"); has(rows, "Battlegrounds | 2 won"); has(rows, "Honor per win | 300"); hasNot(rows, "per loss")
    H.breakdown.offset = 4; H.breakdown:Draw(); rows = listText(H.breakdown)
    has(rows, "Matches with a result | won"); has(rows, "Alterac Valley | 2 of 2 | 100%") -- this session's
    has(text(H.record.first), ", level 60"); has(text(H.record.second), ", 1 death"); has(listText(H.runs), "15m  Won")
    H:GoRange(); H.breakdown.offset = 4; H.breakdown:Draw(); rows = listText(H.breakdown)
    has(rows, "Matches with a result | won"); has(rows, "Alterac Valley | 3 of 4 | 75%") -- every match
end)

test("a match left early is tagged and counts as neither", function()
    local ns = boot(setup); play(ns, { { 300, 0 } }); enterBG(); ns:Fire("HONOR", 20); Tick(360); leave()
    local H = history(ns, "honor"); local rows = listText(H.breakdown)
    has(rows, "Battlegrounds | 1 won, 1 left early"); has(rows, "A match you leave isn't a loss."); has(listText(H.runs), "6m  Left |")
    H.breakdown.offset = 5; H.breakdown:Draw(); has(listText(H.breakdown), "Alterac Valley | 1 of 1 | 100%")
end)

test("a session from before says what wasn't recorded", function()
    local ns = boot(setup); play(ns, { { 300, 0 } })
    local s = ns.Session:Current(); s.stats.gold.loot, s.stats.gold.spent, s.stats.honorKills = 500, 100, 5; makeOld(s)
    local H = history(ns, "honor"); local rows = listText(H.breakdown)
    has(rows, "Deaths | not recorded"); has(rows, "Played before results were saved."); has(listText(H.runs), "15m  no result")
    hasNot(rows, "Matches with a result"); hasNot(text(H.record.second), "death")
    H = history(ns, "gold"); rows = listText(H.breakdown)
    has(rows, "Spent | -1"); hasNot(rows, "Repairs"); has(rows, "Farm value\nNot recorded for this session.")
end)

test("a single battleground run shows its own result", function()
    local ns = boot(setup); play(ns, { { 300, 0 }, { 200, 1 } })
    local H = history(ns, "honor"); H:SelectEntry(H:Entries()[3], true)
    local rows = listText(H.breakdown); has(rows, "Battleground | Lost"); hasNot(rows, "Honor per")
end)

test("history's gold tab splits repairs and adds farm value", function()
    local ns = boot(setup); local s = ns.Session:Current(); s.played = 3600
    s.stats.gold.loot, s.stats.gold.vendor, s.stats.gold.spent, s.stats.gold.repairs = 80000, 120000, 50400, 38400
    s.stats.lootValue = 194000
    local rows = listText(history(ns, "gold").breakdown)
    has(rows, "Repairs | -3 84"); has(rows, "Other spending | -1 20"); has(rows, "Farm value | 27 40"); has(rows, "Items (vendor) | 19 40 | 19 40/hr")
end)

test("a dungeon run's card counts deaths", function()
    local ns = boot(setup); ns.Session:StartRun("Blackrock Spire", "dungeon"); Tick(2580); FireEvent("PLAYER_DEAD"); Tick(5); FireEvent("PLAYER_DEAD")
    has(listText(history(ns, "gold").runs), "43m  2 deaths")
end)
