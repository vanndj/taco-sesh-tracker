-- Farm value on the live window and its tooltip: it leads in a run at the level cap.
local CLOTH = "|cnIQ1:|Hitem:2589:0|h[Linen Cloth]|h|r"
local function text(fs) return fs:IsShown() and plain(fs:GetText()) or "" end
local function has(s, what) ok(s:find(what, 1, true), "no \"" .. what .. "\" in:\n" .. s) end
local function hasNot(s, what) ok(not s:find(what, 1, true), "\"" .. what .. "\" in:\n" .. s) end

local function at(level) return function(m) m.level = level or 60; m.xp, m.xpMax = 100, 1000 end end

local function auctionator()
    _G.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() return 100 end } } }
end

-- 44g 67s 11c in 32m 28s: 82g 55s an hour.
local function fill(record, auction)
    local st = record.stats
    record.played, record.away = 1948, 0
    st.gold.loot, st.lootValue, st.auctionValue = 25015, 421696, auction
end

local function inRun(o)
    o = o or {}
    local ns = boot(function(m) at(o.level)(m); if o.auctionator then auctionator() end end)
    if o.pin then ns.db.settings.live.hero = o.pin end
    local run
    if o.kind ~= false then
        ns.Session:StartRun(o.name or "Farming", o.kind or "manual")
        run = ns.Session:ActiveRun()
        fill(run, o.auction)
    end
    fill(ns.Session:Current(), o.auction)
    ns.LiveWindow:Refresh()
    return ns, ns.LiveWindow.lines, run
end

local function tip(ns)
    ns.LiveWindow.frame:GetScript("OnEnter")(ns.LiveWindow.frame)
    return tipCard(ns, "gold")
end

test("farm value leads in a manual, dungeon or raid run at the cap, paused or not", function()
    for _, kind in ipairs({ "manual", "dungeon", "raid" }) do
        local ns, L, run = inRun({ kind = kind })
        eq(text(L.heroUnit), "farm / hr", kind); has(L.hero:GetText(), "82|T"); has(L.hero:GetText(), "55|T")
        eq(text(L.ttlLabel), "farm value"); has(L.ttl:GetText(), "44|T"); has(L.ttl:GetText(), "67|T")
        eq(text(L.coin), "Coin 2 50"); eq(text(L.items), "Items 42 16")
        eq(L.gold:IsShown(), false, "the gold row gives way"); eq(L.net:IsShown(), false)
        ns.Session:PauseRun(); eq(run.paused, true); ns.LiveWindow:Refresh()
        eq(text(L.heroUnit), "farm / hr", kind); has(L.hero:GetText(), "82|T")
    end
end)

test("leveling, outside a run and in a battleground nothing changes", function()
    local _, L = inRun({ level = 40 })
    eq(text(L.heroUnit), "XP / hr"); eq(L.gold:IsShown(), true); eq(L.coin:IsShown(), false)
    _, L = inRun({ kind = false })
    eq(text(L.heroUnit), "gold / hr"); eq(L.coin:IsShown(), false)
    _, L = inRun({ kind = "battleground" })
    has(text(L.heroUnit), "honor / hr"); eq(L.gold:IsShown(), true); eq(L.coin:IsShown(), false)
end)

test("a pin wins over farm value, and an unusable one gives way to it", function()
    local ns, L = inRun({ pin = "gold" })
    has(text(L.heroUnit), "gold / hr"); eq(L.coin:IsShown(), false)
    ns, L = inRun({ pin = "honor" })
    eq(ns.LiveWindow:HeroStat(ns.LiveWindow:Shown()), "farm"); eq(text(L.heroUnit), "farm / hr")
    ns, L = inRun({ pin = "farm" })
    has(L.heroUnit:GetText(), ":12:12|a"); eq(L.coin:IsShown(), true); eq(L.gold:IsShown(), false)
    ns, L = inRun({ pin = "farm", kind = false }) -- outside a run as before
    has(text(L.heroUnit), "farm / hr"); eq(L.coin:IsShown(), false); eq(L.gold:IsShown(), true)
end)

test("a run without a farm value shows gold an hour, never zero", function()
    local ns, L, run = inRun()
    run.stats.lootValue = nil; ns.LiveWindow:Refresh()
    eq(text(L.heroUnit), "gold / hr"); has(L.hero:GetText(), "4|T"); eq(L.coin:IsShown(), false)
    has(tip(ns), "Gold earned | 2 50"); hasNot(tip(ns), "Farm value")
end)

test("under a minute there is no rate, but coin and items count", function()
    local ns, L, run = inRun()
    run.played = 40; ns.LiveWindow:Refresh()
    eq(text(L.hero), "—"); eq(text(L.items), "Items 42 16")
end)

test("quest gold is on the coin side, and the row adds up to the total", function()
    local ns, L, run = inRun()
    run.stats.gold.loot, run.stats.gold.quest, run.stats.lootValue = 20000, 30000, 400000
    run.stats.gold.vendor = 990000 -- selling is not farming
    ns.LiveWindow:Refresh()
    eq(text(L.coin), "Coin + quests 5"); eq(text(L.items), "Items 40"); has(L.ttl:GetText(), "45|T")
end)

test("the coin and items row fits whatever the amounts, themes and fonts", function()
    local ns, L, run = inRun()
    for _, fs in ipairs({ L.coin, L.items }) do
        local width = fs.GetStringWidth
        fs.GetStringWidth = function(f) return width(f) * 1.35 end
    end
    for _, theme in ipairs(ns.Theme:List()) do
        ns.Theme:SetTheme(theme.key)
        for _, quest in ipairs({ 0, 1239999 }) do
            run.stats.gold.loot, run.stats.gold.quest, run.stats.lootValue = 9999999, quest, 99999999
            ns.LiveWindow:Refresh()
            local used = L.coin:GetStringWidth() + 6 + L.items:GetStringWidth()
            ok(used <= 204, theme.key .. ": " .. used .. " " .. text(L.coin) .. " " .. text(L.items))
            has(text(L.items), "Items ")
            has(text(L.coin), quest > 0 and "quests" or "Coin")
        end
    end
end)

test("the big farm value fits beside its total, pinned or not, with wide letters too", function()
    for _, pin in ipairs({ "auto", "farm", "auction" }) do
        for _, scale in ipairs({ 1, 1.2 }) do
            local ns, L = inRun({ pin = pin, auction = 582040 })
            for _, fs in ipairs({ L.hero, L.heroUnit, L.ttl, L.ttlLabel }) do
                local width = fs.GetStringWidth
                fs.GetStringWidth = function(f) return width(f) * scale end
            end
            for _, theme in ipairs(ns.Theme:List()) do
                ns.Theme:SetTheme(theme.key); ns.LiveWindow:Refresh()
                L.heroUnit:SetText((L.heroUnit:GetText():gsub(" |A.*|a", ""))) -- the pin is an icon, 16 wide
                local used = (pin == "auto" and 0 or 16) + L.hero:GetStringWidth() + 4 + L.heroUnit:GetStringWidth() + math.max(L.ttl:GetStringWidth(), L.ttlLabel:GetStringWidth())
                ok(used <= 204, theme.key .. " " .. pin .. " " .. scale .. ": " .. used)
            end
        end
    end
end)

local function choices(ns)
    local out = {}
    for _, item in ipairs(ns.LiveWindow:MenuItems()) do
        if item.text == "Big number" then for _, c in ipairs(item.choices) do out[c.text] = c end end
    end
    return out
end

test("the auction pin leads with auction prices and says so", function()
    local ns, L = inRun({ pin = "auction", auction = 582040 })
    has(text(L.heroUnit), "auction / hr"); eq(text(L.hero), "112g") -- 607055 in 1948 s; no room for its silver
    eq(text(L.ttlLabel), "at auction"); has(L.ttl:GetText(), "60|T"); eq(text(L.items), "Items 58 20"); eq(text(L.coin), "Coin 2 50")
    eq(L.gold:IsShown(), false)
    eq(choices(ns)["Farm value (auction)"].disabled, false); eq(choices(ns)["Farm value (auction)"].checked(), true)
    ns, L = inRun({ pin = "auction", auction = 582040, kind = false })
    has(text(L.heroUnit), "auction / hr"); eq(L.coin:IsShown(), true)
end)

test("vendor price leads on Automatic, also with Auctionator", function()
    local _, L = inRun({ auction = 582040, auctionator = true })
    eq(text(L.heroUnit), "farm / hr"); eq(text(L.items), "Items 42 16")
end)

test("the auction pin is greyed and falls back when not recorded, or while auction value is off", function()
    local ns, L = inRun({ pin = "auction" })
    eq(text(L.heroUnit), "farm / hr"); eq(choices(ns)["Farm value (auction)"].disabled, true); eq(choices(ns).Automatic.checked(), true)
    eq(ns.LiveWindow:PinUsable("auction", nil), false)
    ns, L = inRun({ pin = "auction", auction = 582040 })
    for _, entry in ipairs(ns.Options.entries) do
        if entry.key == "showAuctionValue" then
            entry.set(false); eq(text(L.heroUnit), "farm / hr"); eq(choices(ns)["Farm value (auction)"].disabled, true)
            entry.set(true); has(text(L.heroUnit), "auction / hr")
        end
    end
    eq(ns.db.settings.live.hero, "auction", "the pin is kept")
end)

test("the compact view says farm or auction, and gives the unit up last", function()
    local ns, L = inRun(); ns.LiveWindow:SetCompact(true)
    eq(text(L.compactRight), "82g farm/hr")
    ns, L = inRun({ pin = "auction", auction = 582040 }); ns.LiveWindow:SetCompact(true)
    eq(text(L.compactRight), "112g auction/hr")
    ns, L = inRun({ pin = "auction", auction = 582040, kind = "dungeon", name = "The Temple of Atal'Hakkar" })
    ns.LiveWindow:SetCompact(true); ns.Session:PauseRun()
    ns.Session:ActiveRun().played = 40000; ns.LiveWindow:Refresh()
    eq(text(L.compactRight), "5.4g/hr"); has(text(L.compactLeft), "11h")
end)

test("a rate reads the same on the live window and in History", function()
    local ns = boot(at(60)); local s = ns.Session:Current(); local D = ns.HistoryData
    ns.db.settings.live.hero = "gold"; s.played = 3600
    for copper, want in pairs({ [825531] = "82g", [829999] = "82g", [59900] = "5.9g", [99999] = "9.9g", [10000] = "1g", [9999] = "99s", [57] = "57c" }) do
        s.stats.gold.loot = copper
        eq(ns.LiveWindow:CompactRate(s), want .. "/hr"); eq(D.Short("gold", copper), want)
    end
end)

---------------------------------------------------------------------------
-- The tooltip's gold card
---------------------------------------------------------------------------
test("in a run at the cap the gold card leads with farm value; the rest are quiet lines", function()
    local ns, _, run = inRun({ auction = 582040 })
    run.stats.gold.vendor, run.stats.gold.spent = 10000, 20000
    local card = tip(ns)
    has(card, "Farm value | 44 67\n82 55/hr"); has(card, "Items (vendor) | 42 16"); has(card, "Looted coin | 2 50")
    has(card, "At auction prices | 60 70 | 112g/hr\nGold earned | 3 50 | 6.4g/hr\nNet | +1 50"); hasNot(card, "Quests")
    run.stats.gold.quest = 500; has(tip(ns), "Quests | 5")
    ns.db.settings.showAuctionValue = false; hasNot(tip(ns), "uction")
end)

test("leveling or outside a run the card stays as it was", function()
    local ns = inRun({ level = 40 }); has(tip(ns), "Gold earned | 2 50"); has(tip(ns), "Farm value | 44 67 | 82g/hr")
    ns = inRun({ kind = false }); has(tip(ns), "Gold earned | 2 50")
end)

test("the card compares farm value with the usual run of that place", function()
    local ns = boot(at(60)); local list = {}
    for i, items in ipairs({ 100000, 300000, false }) do
        local r = { name = "Farming", kind = "manual", start = mock.clock - 9000, stop = mock.clock - 5400, played = 3600, stats = ns.Stats.New() }
        r.stats.lootValue, r.stats.gold.loot, r.stats.gold.vendor = items or nil, items and 0 or 9000000, 0
        list[i] = r
    end
    ns.char.sessions[1] = { start = mock.clock - 9000, stop = mock.clock - 5400, played = 3600, stats = ns.Stats.New(), runs = list }
    ns.Session:StartRun("Farming", "manual")
    local run = ns.Session:ActiveRun(); run.played, run.stats.lootValue = 3600, 500000
    -- Usual with this one: 30g. The run that didn't record one is no part of it.
    has(tip(ns), "67% above usual")
end)
