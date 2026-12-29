-- Looted items at auction price (Auctionator): the auctionValue counter, and the line that shows it.
local CLOTH = "|cnIQ1:|Hitem:2589:0|h[Linen Cloth]|h|r"
local SWORD = "|cnIQ2:|Hitem:1234:0|h[Sword]|h|r"
local IDOL = "|cnIQ1:|Hitem:777:0|h[Idol]|h|r"

local function current(ns) return ns.Session:Current() end
local function stats(ns) return current(ns).stats end
local function runs(ns) return current(ns).runs end
local function looted(link, n) FireEvent("CHAT_MSG_LOOT", "You receive loot: " .. link .. (n and ("x" .. n) or "") .. ".") end

-- A stand-in for Auctionator's public API, strict about its arguments as the real one is.
-- `byLink` and `byID` map an item to its last scanned price.
local function auctionator(byLink, byID)
    local asked = { link = {}, id = {} }
    local function ask(kind, prices, want, caller, key)
        if type(caller) ~= "string" or caller == "" then error("Invalid callerID") end
        if type(key) ~= want then error("Usage") end
        table.insert(asked[kind], key)
        return prices and prices[key]
    end
    _G.Auctionator = { API = { v1 = {
        GetAuctionPriceByItemLink = function(c, link) return ask("link", byLink, "string", c, link) end,
        GetAuctionPriceByItemID = function(c, id) return ask("id", byID, "number", c, id) end,
    } } }
    return asked
end

local function vendor(m) m.itemPrice = { [CLOTH] = 13, [SWORD] = 900, [IDOL] = 5 } end
local function withAuction(byLink, byID, setup)
    return boot(function(m)
        vendor(m)
        if setup then setup(m) end
        auctionator(byLink or { [CLOTH] = 100, [SWORD] = 5000, [IDOL] = 400 }, byID)
    end)
end

---------------------------------------------------------------------------
-- Counting
---------------------------------------------------------------------------
test("without Auctionator nothing is recorded and the rest works as before", function()
    local ns = boot(vendor); ns.Session:StartRun("Farm"); looted(CLOTH, 4)
    eq(stats(ns).auctionValue, nil); eq(runs(ns)[1].stats.auctionValue, nil)
    eq(stats(ns).lootValue, 52); eq(ns.Stats.FarmValueAuction(stats(ns)), nil)
end)

test("half an Auctionator is the same as none", function()
    for _, half in ipairs({ true, {}, { API = 1 }, { API = {} }, { API = { v1 = false } }, { API = { v1 = {} } } }) do
        local ns = boot(function(m) vendor(m); _G.Auctionator = half end)
        looted(CLOTH)
        eq(stats(ns).auctionValue, nil); eq(stats(ns).lootValue, 13)
    end
end)

test("either of the two price functions is enough", function()
    local ns = withAuction({ [CLOTH] = 100 }); _G.Auctionator.API.v1.GetAuctionPriceByItemID = nil
    looted(CLOTH); eq(stats(ns).auctionValue, 100)
    ns = withAuction(nil, { [2589] = 70 }); _G.Auctionator.API.v1.GetAuctionPriceByItemLink = nil
    looted(CLOTH); eq(stats(ns).auctionValue, 70)
end)

test("a looted stack counts at auction price, beside the vendor value", function()
    local ns = withAuction(); ns.Session:StartRun("Farm"); looted(CLOTH, 4); looted(SWORD)
    eq(stats(ns).auctionValue, 5400); eq(stats(ns).lootValue, 952)
    eq(runs(ns)[1].stats.auctionValue, 5400)
    stats(ns).gold.loot, stats(ns).gold.quest, stats(ns).gold.mail = 10, 100, 50
    eq(ns.Stats.FarmValueAuction(stats(ns)), 5510); eq(ns.Stats.FarmValue(stats(ns)), 1062)
    eq(ns.Stats.GoldGains(stats(ns)), 160)
end)

test("the item ID is asked when the link finds nothing", function()
    local ns = withAuction({}, { [2589] = 70 }); looted(CLOTH, 2); eq(stats(ns).auctionValue, 140)
end)

test("an item with no auction price counts at vendor price", function()
    local ns = withAuction({}); looted(CLOTH, 4); eq(stats(ns).auctionValue, 52)
end)

test("an item a vendor won't buy still has its auction price", function()
    local ns = withAuction({ [CLOTH] = 100 }, nil, function(m) m.itemPrice[CLOTH] = 0 end)
    looted(CLOTH, 3); eq(stats(ns).auctionValue, 300); eq(stats(ns).lootValue, 0)
end)

test("bind on pickup, quest and account bound items count at vendor price", function()
    for _, set in ipairs({ { "itemBind", 1 }, { "itemBind", 4 }, { "itemBind", 7 }, { "itemBind", 8 }, { "itemClass", 12 } }) do
        local ns = withAuction(nil, nil, function(m) m[set[1]] = { [IDOL] = set[2] } end)
        looted(IDOL, 2); eq(stats(ns).auctionValue, 10, set[1] .. " " .. set[2])
    end
end)

test("bind on equip and bind on use items can be auctioned", function()
    for _, bind in ipairs({ 0, 2, 3 }) do
        local ns = withAuction(nil, nil, function(m) m.itemBind = { [SWORD] = bind }; m.itemClass = { [SWORD] = 2 } end)
        looted(SWORD); eq(stats(ns).auctionValue, 5000)
    end
end)

test("a price function that raises an error counts as no price", function()
    local ns = withAuction()
    local boom = function() error("Contact the maintainer of TacoSeshTracker") end
    _G.Auctionator.API.v1.GetAuctionPriceByItemLink, _G.Auctionator.API.v1.GetAuctionPriceByItemID = boom, boom
    looted(CLOTH, 4); eq(stats(ns).auctionValue, 52); eq(stats(ns).lootValue, 52)
end)

test("a hidden or odd price counts as no price", function()
    local ns = withAuction()
    for i, odd in ipairs({ mock.secret(), "100", true, {}, -5, 0, 0.4, 0 / 0, math.huge }) do
        local give = function() return odd end
        _G.Auctionator.API.v1.GetAuctionPriceByItemLink, _G.Auctionator.API.v1.GetAuctionPriceByItemID = give, give
        looted(CLOTH); eq(stats(ns).auctionValue, 13 * i, "odd price " .. i)
    end
end)

test("hidden bind information doesn't break pricing", function()
    local ns = withAuction(nil, nil, function(m)
        local hidden = mock.secret()
        m.itemBind, m.itemClass = { [CLOTH] = hidden }, { [CLOTH] = hidden }
    end)
    looted(CLOTH); eq(stats(ns).auctionValue, 100)
end)

test("an item is priced once, when looted, and never again", function()
    local prices = { [CLOTH] = 100 }
    local ns = withAuction(prices); looted(CLOTH)
    prices[CLOTH] = 999; FireEvent("GET_ITEM_INFO_RECEIVED", 2589, true)
    eq(stats(ns).auctionValue, 100)
    looted(CLOTH); eq(stats(ns).auctionValue, 1099)
end)

test("bought, mailed and quest reward items have no auction value", function()
    local ns = withAuction()
    FireEvent("CHAT_MSG_LOOT", "You receive item: " .. SWORD .. ".")
    FireEvent("CHAT_MSG_LOOT", "You receive item: " .. CLOTH .. "x5.")
    eq(stats(ns).auctionValue, 0); eq(stats(ns).loot.count, 6)
end)

test("an item that loads late counts for the session and run it was looted in", function()
    local ns = withAuction(nil, nil, function(m) m.itemPrice = nil end)
    ns.Session:StartRun("Farm"); looted(CLOTH, 2); local run = runs(ns)[1]
    eq(stats(ns).auctionValue, 0)
    ns.Session:NewSession(); mock.itemPrice = { [CLOTH] = 13 }; FireEvent("GET_ITEM_INFO_RECEIVED", 2589, true)
    eq(stats(ns).auctionValue, 0); eq(ns.char.sessions[1].stats.auctionValue, 200); eq(run.stats.auctionValue, 200)
end)

test("a run left and resumed keeps its auction value, and ends with what it had when left", function()
    local ns = withAuction()
    local function zone(inside)
        mock.inInstance, mock.instanceType, mock.instanceName = inside, inside and "party" or "none", inside and "Deadmines" or nil
        FireEvent("PLAYER_ENTERING_WORLD", false, false)
    end
    zone(true); looted(CLOTH); zone(false); looted(CLOTH)
    eq(runs(ns)[1].statsAtLeave.auctionValue, 100)
    Tick(30); zone(true); looted(CLOTH); eq(runs(ns)[1].stats.auctionValue, 300)
    zone(false); looted(CLOTH); Tick(700)
    eq(runs(ns)[1].stats.auctionValue, 300); eq(stats(ns).auctionValue, 400)
end)

---------------------------------------------------------------------------
-- Records, and Auctionator coming and going
---------------------------------------------------------------------------
test("older records stay unknown instead of becoming zero", function()
    local ns = withAuction(); local st = stats(ns)
    st.auctionValue = nil
    ns.Stats.Repair(st); eq(st.auctionValue, nil)
    eq(ns.Stats.Copy(st).auctionValue, nil); eq(ns.Stats.FarmValueAuction(st), nil)
    looted(CLOTH); eq(st.auctionValue, nil); eq(st.lootValue, 13)
    eq(ns.Stats.Repair(nil).auctionValue, nil)
end)

test("repair and copy keep a number and drop anything else", function()
    local ns = boot(); local st = stats(ns)
    st.auctionValue = 30; eq(ns.Stats.Repair(st).auctionValue, 30); eq(ns.Stats.Copy(st).auctionValue, 30)
    st.auctionValue = "x"; ns.Stats.Repair(st); eq(st.auctionValue, nil)
end)

test("a session that began without Auctionator stays unrecorded after it appears", function()
    local ns = boot(vendor); looted(CLOTH)
    auctionator({ [CLOTH] = 100 })
    ns = relog(0); looted(CLOTH); eq(stats(ns).auctionValue, nil)
    ns.Session:StartRun("Farm"); looted(CLOTH)
    eq(stats(ns).auctionValue, nil); eq(runs(ns)[1].stats.auctionValue, 100)
    ns.Session:NewSession(); looted(CLOTH); eq(stats(ns).auctionValue, 100)
end)

test("a session that began with Auctionator counts at vendor price once it is gone", function()
    local ns = withAuction(); looted(CLOTH)
    _G.Auctionator = nil
    ns = relog(0); looted(CLOTH); eq(stats(ns).auctionValue, 113)
    ns.Session:StartRun("Farm"); looted(CLOTH)
    eq(stats(ns).auctionValue, 126); eq(runs(ns)[1].stats.auctionValue, nil)
    ns.Session:NewSession(); eq(stats(ns).auctionValue, nil)
end)

test("saved records from a session with Auctionator keep their value across a relog", function()
    local ns = withAuction(); ns.Session:StartRun("Farm"); looted(CLOTH, 2); ns.Session:StopRun()
    ns = relog(3600)
    eq(ns.char.sessions[1].stats.auctionValue, 200); eq(ns.char.sessions[1].runs[1].stats.auctionValue, 200)
    eq(stats(ns).auctionValue, 0)
end)

---------------------------------------------------------------------------
-- The setting and the lines
---------------------------------------------------------------------------
test("the setting is on by default and only hides the line", function()
    local ns = withAuction()
    eq(ns.db.settings.showAuctionValue, true)
    ns.db.settings.showAuctionValue = false
    looted(CLOTH); eq(stats(ns).auctionValue, 100)
end)

local function hover(ns)
    local f = ns.LiveWindow.frame
    ns.LiveTooltip:Hide(); ns.LiveTooltip:Show(f)
    return tipCard(ns, "gold")
end

local function breakdown(ns)
    local e = { record = current(ns), session = current(ns), kind = "session", current = true }
    local out, tips = {}, {}
    for _, row in ipairs(ns.HistorySubject.Breakdown(ns.HistorySubject.Of(nil, e), { tab = "gold" }, 60)) do
        out[#out + 1] = plain(table.concat({ row.text or "", row.value or "", row.rate or "" }, " | "))
        tips[#tips + 1] = row.tip and table.concat(row.tip, " ") or ""
    end
    return table.concat(out, "\n"), table.concat(tips, "\n")
end

local function farmed(setup)
    local ns = withAuction({ [CLOTH] = 10000 }, nil, setup)
    looted(CLOTH, 2); Tick(1800, true); ns.Session:Tick()
    return ns
end

test("the hover panel shows the auction line directly under farm value, per hour", function()
    local text = hover(farmed())
    ok(text:find("Farm value | 26 | 52c/hr\nFarm value (auction) | 2 | 4g/hr", 1, true), text)
end)

test("history shows the auction section directly under farm value, and says what it is", function()
    local text, tips = breakdown(farmed())
    ok(text:find("Items (vendor) | 26 | 52/hr\nFarm value (auction) | 2 | \nItems (auction) | 2 | 4/hr", 1, true), text)
    ok(tips:find("last scanned", 1, true) and tips:find("auction house cut", 1, true) and tips:find("estimate", 1, true), tips)
end)

test("the setting off hides the line in both places", function()
    local ns = farmed(); ns.db.settings.showAuctionValue = false
    ok(not hover(ns):find("auction", 1, true)); ok(not breakdown(ns):find("auction", 1, true))
    ok(breakdown(ns):find("Farm value", 1, true))
end)

test("a recorded value still shows after Auctionator is gone", function()
    local ns = farmed(); _G.Auctionator = nil
    ok(hover(ns):find("Farm value (auction)", 1, true)); ok(breakdown(ns):find("Farm value (auction)", 1, true))
end)

test("an unrecorded value is hidden without Auctionator", function()
    local ns = boot(vendor); looted(CLOTH, 2)
    ok(not hover(ns):find("auction", 1, true)); ok(not breakdown(ns):find("auction", 1, true))
end)

test("an unrecorded value says so in history only, when Auctionator is there", function()
    local ns = farmed(); stats(ns).auctionValue = nil
    stats(ns).gold.loot = 5
    ok(not hover(ns):find("auction", 1, true))
    local text = breakdown(ns)
    ok(text:find("Farm value (auction) |  | \nNot recorded for this session.", 1, true), text)
end)

test("loot worth something only at auction still shows", function()
    local ns = farmed(function(m) m.itemPrice[CLOTH] = 0 end)
    ok(hover(ns):find("Farm value (auction) | 2 ", 1, true), hover(ns))
    ok(breakdown(ns):find("Farm value (auction) | 2 ", 1, true))
end)

test("a gold card with every line has room for the auction line", function()
    local ns = farmed()
    local g = stats(ns).gold
    g.loot, g.vendor, g.quest, g.mail, g.other, g.spent, g.repairs = 100, 200, 300, 400, 500, 90, 40
    local text = hover(ns)
    for _, part in ipairs({ "Mail", "Other", "Repairs", "Other spending", "Net", "Farm value |", "Farm value (auction)" }) do
        ok(text:find(part, 1, true), part .. " missing:\n" .. text)
    end
end)

local function auctionLine(ns)
    for _, line in ipairs(ns.LiveTooltip.cards.gold.lines) do
        if line.label:IsShown() and line.label:GetText() == "Farm value (auction)" then return line end
    end
end

local function top(fs) return fs._points[#fs._points][3] end

test("the auction line shows the whole amount and its whole name, in any theme", function()
    local ns = farmed()
    local g = stats(ns).gold
    g.loot = 100
    for _, amount in ipairs({ 1, 14899, 999899, 12345678, 4000000000 }) do
        stats(ns).auctionValue = amount
        for _, theme in ipairs(ns.Theme:List()) do
            ns.Theme:SetTheme(theme.key)
            hover(ns)
            local line = auctionLine(ns)
            local where = theme.key .. " " .. amount
            ok(line, "no auction line: " .. where)
            ok(not line.label:IsTruncated(), "name cut: " .. where)
            eq(line.value:GetText(), ns.Format.CoinMoney(amount + 100, false, 11), where)
            ok(not line.value:IsTruncated(), "amount cut: " .. where)
            ok(line.rate:IsShown() and line.rate:GetText():find("/hr", 1, true), "no rate: " .. where)
            eq(top(line.value), top(line.rate), "amount and rate part: " .. where)
        end
    end
end)

test("a long auction line puts its amount and rate under the name, and the card grows to fit", function()
    local ns = farmed()
    stats(ns).auctionValue = 5
    hover(ns)
    local line, card = auctionLine(ns), ns.LiveTooltip.cards.gold.frame
    eq(top(line.label), top(line.value))
    local height = card._height
    stats(ns).auctionValue = 12345678
    hover(ns)
    line = auctionLine(ns)
    ok(top(line.value) < top(line.label), "amount should be on the next row")
    ok(card._height > height, "card didn't grow")
    stats(ns).auctionValue = 5
    hover(ns)
    line = auctionLine(ns)
    eq(top(line.label), top(line.value)); eq(card._height, height)
end)

test("the Big number menu offers it, usable only with Auctionator", function()
    local ns = boot(); eq(ns.LiveWindow:PinUsable("auction", current(ns)), false)
    ns = withAuction(); eq(ns.LiveWindow:PinUsable("auction", current(ns)), true)
    local last = ns.LiveWindow.HERO_CHOICES[#ns.LiveWindow.HERO_CHOICES]
    eq(last.key, "auction"); eq(last.text, "Farm value (auction)")
end)

test("hovering an auction row in history explains the estimate", function()
    local ns = farmed()
    stats(ns).gold.loot = 5
    ns.History:Toggle(); ns.History:SetTab("gold")
    local found
    for _, frame in ipairs(mock.frames) do
        local item = rawget(frame, "item")
        if item and item.text == "Items (auction)" then
            frame:GetScript("OnEnter")(frame); found = table.concat(mock.tooltip, " ")
        end
    end
    ok(found and found:find("last scanned", 1, true), tostring(found))
end)

test("the settings page turns the line off and on", function()
    local ns = farmed()
    local entry
    for _, e in ipairs(ns.Options.entries) do
        if e.key == "showAuctionValue" then entry = e end
    end
    ok(entry, "no settings entry")
    eq(entry.type, "checkbox"); eq(entry.default, true); eq(entry.get(), true)
    ok(entry.tooltip:find("Auctionator", 1, true) and entry.tooltip:find("estimate", 1, true))
    local told
    ns:On("SETTING_CHANGED", function(key) told = key end)
    entry.set(false)
    eq(ns.db.settings.showAuctionValue, false); eq(told, "showAuctionValue"); eq(entry.get(), false)
    ok(not hover(ns):find("auction", 1, true))
    entry.set(true); ok(hover(ns):find("auction", 1, true))
end)

test("changing the setting redraws an open history window", function()
    local ns = farmed()
    stats(ns).gold.loot = 5
    ns.History:Toggle(); ns.History:SetTab("gold")
    local function shown()
        for _, frame in ipairs(mock.frames) do
            local item = rawget(frame, "item")
            if frame:IsVisible() and item and item.text == "Items (auction)" then return true end
        end
        return false
    end
    eq(shown(), true)
    for _, e in ipairs(ns.Options.entries) do
        if e.key == "showAuctionValue" then e.set(false) end
    end
    eq(shown(), false)
end)

---------------------------------------------------------------------------
-- Sessions that drop off the history (Totals.lua)
---------------------------------------------------------------------------
test("archived sessions keep their auction value, and say how many had none", function()
    local ns = boot(vendor); looted(CLOTH, 2); stats(ns).gold.loot = 7
    ns.Session:NewSession() -- began without Auctionator
    auctionator({ [CLOTH] = 100 })
    ns.Session:NewSession(); looted(CLOTH, 2); stats(ns).gold.loot, stats(ns).gold.quest = 10, 5
    ns.Session:NewSession()
    ns.Totals.Trim(ns.char, 0)
    local total = ns.Totals.ForCharacter(ns.char)
    eq(total.stats.auctionValue, 200); eq(total.farmValueAuction, 215)
    eq(total.farmValue, 33 + 41)
    eq((ns.Totals.Known(total, "auctionValue")), 1); eq((ns.Totals.Known(total, "farmValueAuction")), 1)
    local saved = next(ns.char.archive.days)
    eq(ns.char.archive.days[saved].counts.auctionValue, 200)
    ns = relog(0)
    eq(ns.Totals.ForCharacter(ns.char).farmValueAuction, 215)
end)

test("totals that never saw an auction value have none", function()
    local ns = boot(vendor); looted(CLOTH); ns.Session:NewSession(); ns.Totals.Trim(ns.char, 0)
    local total = ns.Totals.ForCharacter(ns.char)
    eq(total.stats.auctionValue, nil); eq(total.farmValueAuction, nil)
end)
