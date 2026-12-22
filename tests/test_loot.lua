local GREEN = "|cff1eff00|Hitem:2:0|h[Green Thing]|h|r"
local GREY  = "|cff9d9d9d|Hitem:3:0|h[Grey Thing]|h|r"
local function loot(ns) local log = {}; ns:On("LOOT", function(l, q, qual) log[#log+1] = { l, q, qual } end); return log end

test("single and multiple loot messages", function()
    local ns = boot(); local log = loot(ns)
    FireEvent("CHAT_MSG_LOOT", "You receive loot: " .. GREY .. ".")
    FireEvent("CHAT_MSG_LOOT", "You receive loot: " .. GREEN .. "x3.")
    FireEvent("CHAT_MSG_LOOT", "You receive item: " .. GREEN .. ".")
    eq(#log, 3)
    eq(log[1][2], 1); eq(log[1][3], 0)
    eq(log[2][1], GREEN); eq(log[2][2], 3); eq(log[2][3], 2)
end)

test("other players' loot is ignored", function()
    local ns = boot(); local log = loot(ns)
    FireEvent("CHAT_MSG_LOOT", "Bob receives loot: " .. GREEN .. ".")
    eq(#log, 0)
end)

test("GetItemInfo quality wins over link color", function()
    local ns = boot(function(m) m.itemQuality = { [GREY] = 4 } end); local log = loot(ns)
    FireEvent("CHAT_MSG_LOOT", "You receive loot: " .. GREY .. ".")
    eq(log[1][3], 4)
end)

test("pattern escapes magic characters", function()
    local ns = boot()
    eq(ns.Loot.BuildPattern("You receive loot: %s."), "^You receive loot: (.+)%.$")
end)

test("loot before login is ignored", function()
    local ns = boot(nil, { noLogin = true }); local log = loot(ns)
    FireEvent("CHAT_MSG_LOOT", "You receive loot: " .. GREY .. ".")
    eq(#log, 0)
end)

test("quality is read from the client's named link colors", function()
    local ns = boot(); local log = loot(ns)
    for q = 0, 5 do
        FireEvent("CHAT_MSG_LOOT", "You receive loot: |cnIQ" .. q .. ":|Hitem:" .. q .. ":0|h[Thing]|h|r.")
        eq(log[q + 1][3], q)
    end
end)

test("a green with a named link color is kept as notable, a white is not", function()
    local ns = boot()
    local green = "|cnIQ2:|Hitem:7909:0|h[Aquamarine]|h|r"
    FireEvent("CHAT_MSG_LOOT", "You receive loot: " .. green .. "x2.")
    FireEvent("CHAT_MSG_LOOT", "You receive loot: |cnIQ1:|Hitem:2589:0|h[Linen Cloth]|h|r.")
    local st = ns.Session:Current().stats
    eq(st.loot.count, 3); eq(#st.loot.notable, 1); eq(st.loot.notable[1], green)
end)
