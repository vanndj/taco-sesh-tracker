local function capture(ns)
    local log = {}
    ns:On("GOLD", function(s, n) log[#log + 1] = "gold:" .. s .. ":" .. n end)
    ns:On("XP", function(s, n) log[#log + 1] = "xp:" .. s .. ":" .. n end)
    return log
end
local function money(n) mock.money = n; FireEvent("PLAYER_MONEY") end
-- The client has no event of its own for a closing mailbox: MAIL_CLOSED never fires.
local function closeMail() FireEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 17) end
local function xp(v, lvl) mock.xp = v; if lvl then mock.level = lvl end; FireEvent("PLAYER_XP_UPDATE", "player") end

test("existing gold and xp at login are not income", function()
    local ns = boot(function(m) m.money = 100000; m.xp = 400 end)
    local log = capture(ns)
    money(100000); xp(400)
    eq(#log, 0)
end)

test("gold context priority: merchant > mail > quest > loot > other", function()
    local ns = boot(); local log = capture(ns)
    FireEvent("MERCHANT_SHOW"); FireEvent("LOOT_OPENED"); money(100); FireEvent("MERCHANT_CLOSED")
    FireEvent("MAIL_SHOW"); money(300); closeMail()
    FireEvent("QUEST_TURNED_IN", 1, 0, 0); money(600)
    Tick(3); money(1000) -- quest window over, loot still open
    FireEvent("LOOT_CLOSED"); Tick(1); money(1100)
    eq(table.concat(log, ","), "gold:vendor:100,gold:mail:200,gold:quest:300,gold:loot:400,gold:other:100")
end)

test("losses are spent in any context", function()
    local ns = boot(function(m) m.money = 1000 end); local log = capture(ns)
    FireEvent("MERCHANT_SHOW"); money(400)
    eq(log[1], "gold:spent:600")
end)

test("loot window grace is 0.5 seconds", function()
    local ns = boot(); local log = capture(ns)
    FireEvent("LOOT_OPENED"); FireEvent("LOOT_CLOSED"); Tick(0.4); money(50)
    eq(log[1], "gold:loot:50")
end)

test("xp sources: quest within 2s, kill within 2s, else other", function()
    local ns = boot(); local log = capture(ns)
    FireEvent("QUEST_TURNED_IN", 1, 500, 0); xp(500)
    Tick(3); ns:Fire("KILL", "Creature-1"); Tick(1); xp(560)
    Tick(5); xp(600)
    eq(table.concat(log, ","), "xp:quest:500,xp:kill:60,xp:other:40")
end)

test("xp across a level-up uses the previous max", function()
    local ns = boot(function(m) m.xp = 900; m.xpMax = 1000 end); local log = capture(ns)
    mock.xpMax = 1200; xp(150, 21)
    eq(log[1], "xp:other:250")
end)

test("two levels in one update counts only the new level's xp", function()
    local ns = boot(function(m) m.xp = 900 end); local log = capture(ns)
    xp(150, 22)
    eq(log[1], "xp:other:150")
end)

test("no xp at max level", function()
    local ns = boot(function(m) m.level = 60; m.maxLevel = 60 end); local log = capture(ns)
    xp(50)
    eq(#log, 0); ok(ns.Attribution:IsMaxLevel())
end)

test("events before PLAYER_LOGIN are ignored", function() -- Review Focus 5
    local ns = boot(nil, { noLogin = true }); local log = capture(ns)
    money(500); xp(100); FireEvent("LOOT_OPENED")
    eq(#log, 0)
    FireEvent("PLAYER_LOGIN"); money(500)
    eq(#log, 0)
end)

-- Extra: the client may report the new level a moment after the XP has wrapped.
test("level-up seen before UnitLevel updates still counts once", function()
    local ns = boot(function(m) m.xp = 900; m.xpMax = 1000 end); local log = capture(ns)
    FireEvent("PLAYER_LEVEL_UP", 21)
    mock.xpMax = 1200; xp(150) -- UnitLevel still says 20
    mock.level = 21; xp(150)
    eq(table.concat(log, ","), "xp:other:250")
end)

test("group-shared coin counts as loot (share message first)", function()
    local ns = boot(function(m) m.group = { { name = "Bob" } } end); local log = capture(ns)
    FireEvent("CHAT_MSG_MONEY", "Your share of the loot is 12 Copper.")
    money(12)
    eq(log[1], "gold:loot:12")
end)

test("group-shared coin counts as loot (share message second)", function()
    local ns = boot(function(m) m.group = { { name = "Bob" } } end); local log = capture(ns)
    money(12)
    FireEvent("CHAT_MSG_MONEY", "Your share of the loot is 12 Copper.")
    Tick(2)
    eq(table.concat(log, ","), "gold:loot:12")
end)

test("in a group, unexplained gold still lands in other after a moment", function()
    local ns = boot(function(m) m.group = { { name = "Bob" } } end); local log = capture(ns)
    money(30); Tick(2)
    eq(table.concat(log, ","), "gold:other:30")
end)

test("gold looted after a visit to the mailbox is loot, not mail", function()
    local ns = boot(function(m) m.group = { { name = "Bob" } } end); local log = capture(ns)
    FireEvent("MAIL_SHOW"); money(100); closeMail()
    Tick(60)
    FireEvent("LOOT_OPENED"); money(150); FireEvent("LOOT_CLOSED")
    Tick(60)
    money(162); FireEvent("CHAT_MSG_MONEY", "Your share of the loot is 12 Copper.")
    Tick(60)
    FireEvent("QUEST_TURNED_IN", 1, 0, 0); money(200)
    eq(table.concat(log, ","), "gold:mail:100,gold:loot:50,gold:loot:12,gold:quest:38")
end)

test("closing another window leaves the mailbox open", function()
    local ns = boot(); local log = capture(ns)
    FireEvent("MAIL_SHOW"); FireEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 5); money(100)
    eq(log[1], "gold:mail:100")
end)

test("mail gold that arrives just after the mailbox closed is still mail", function()
    local ns = boot(); local log = capture(ns)
    FireEvent("MAIL_SHOW"); closeMail(); Tick(0.5); money(100)
    Tick(1); money(130)
    eq(table.concat(log, ","), "gold:mail:100,gold:other:30")
end)

test("a loading screen closes the mailbox and the vendor", function()
    local ns = boot(); local log = capture(ns)
    FireEvent("MERCHANT_SHOW"); FireEvent("MAIL_SHOW")
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
    FireEvent("LOOT_OPENED"); money(100)
    eq(log[1], "gold:loot:100")
end)
