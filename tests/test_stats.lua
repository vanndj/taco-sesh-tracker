local function S() return boot().Stats end
local function F() return boot().Format end

test("counters add by source", function()
    local Stats = S(); local s = Stats.New()
    Stats.AddXP(s, "kill", 100); Stats.AddXP(s, "quest", 50)
    Stats.AddGold(s, "loot", 500); Stats.AddGold(s, "vendor", 300); Stats.AddGold(s, "spent", 200)
    Stats.AddKill(s); Stats.AddKill(s)
    eq(Stats.TotalXP(s), 150); eq(Stats.GoldGains(s), 800); eq(Stats.NetGold(s), 600); eq(s.kills, 2)
end)

test("notable loot respects quality and the 50 cap", function()
    local Stats = S(); local s = Stats.New()
    Stats.AddLoot(s, "[Grey]", 3, 0, 2)
    for i = 1, 55 do Stats.AddLoot(s, "[Green"..i.."]", 1, 2, 2) end
    eq(s.loot.count, 58); eq(#s.loot.notable, 50)
end)

test("per hour is nil under 60 seconds", function()
    local Stats = S()
    eq(Stats.PerHour(100, 59), nil)
    eq(Stats.PerHour(100, 1800), 200)
end)

test("formatting", function()
    local Fm = F()
    eq(Fm.Duration(45), "45s"); eq(Fm.Duration(720), "12m"); eq(Fm.Duration(4320), "1h 12m")
    eq(Fm.Money(49500), "4g 95s"); eq(Fm.Money(1203), "12s 3c"); eq(Fm.Money(0), "0c")
    eq(Fm.SignedMoney(49500), "+4g 95s"); eq(Fm.SignedMoney(-200), "-2s")
    eq(Fm.Number(14820), "14,820"); eq(Fm.Short(14820), "14.8k"); eq(Fm.Short(950), "950")
    eq(Fm.Rate(nil, Fm.Number), "—"); eq(Fm.Rate(14819.6, Fm.Number), "14,820")
end)
