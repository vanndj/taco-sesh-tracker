-- The gold tab's measure in History: gold earned, farm value, or farm value at auction prices.
local DAY = 86400
local function text(fs) return plain(fs:GetText()) end
local function has(s, what) ok(s:find(what, 1, true), "no \"" .. what .. "\" in:\n" .. s) end
local function hasNot(s, what) ok(not s:find(what, 1, true), "\"" .. what .. "\" in:\n" .. s) end
local function hover(frame) mock.tooltip = {}; frame:GetScript("OnEnter")(frame); return plain(table.concat(mock.tooltip, "\n")) end

-- A closed session with one run of an hour. f: coin, quest, vendor, items (false: not recorded), auction, min, place, runMin.
local function session(ns, ago, f)
    local start = time() - ago * DAY
    local function stats()
        local st = ns.Stats.New()
        st.gold.loot, st.gold.quest, st.gold.vendor = f.coin or 0, f.quest or 0, f.vendor or 0
        st.lootValue, st.auctionValue = f.items or nil, f.auction
        return st
    end
    local played = (f.min or 60) * 60
    return { start = start, stop = start + played, played = played, away = 0, startLevel = 60, endLevel = 60, stats = stats(),
        runs = { { name = f.place or "Farming", kind = "manual", start = start, stop = start + played, played = played, away = 0, stats = stats() } } }
end

-- Newest first: 40g and 20g an hour in farm value, 1g and 3g earned, then one that didn't record it: 30g earned.
local MIXED = { { coin = 10000, items = 390000 }, { coin = 30000, items = 170000 }, { coin = 300000, items = false } }

local function open(list, setup)
    local ns = boot(function(m) m.level = 60 end)
    for i, f in ipairs(list) do ns.char.sessions[i] = session(ns, i, f) end
    if setup then setup(ns) end
    ns.History:Toggle(); ns.History:SetTab("gold")
    return ns, ns.History
end

local function record(H)
    local r, out = H.record, {}
    for _, fs in ipairs({ r.none, r.number, r.unit, r.amount, r.net, r.lines[1], r.lines[2], r.lines[3], r.best.label }) do
        if fs:IsVisible() and text(fs) ~= "" then out[#out + 1] = text(fs) end
    end
    return table.concat(out, "\n")
end

local function bars(H)
    local n = 0
    for _, bar in ipairs(H.chart.bars) do if bar:IsVisible() then n = n + 1 end end
    return n
end

local function menu(H)
    local names, fns, api = {}, {}, MenuUtil
    MenuUtil = { CreateContextMenu = function(_, build)
        build(nil, { CreateButton = function(_, t, fn) names[#names + 1] = plain(t); fns[plain(t)] = fn end, CreateTitle = function() end })
    end }
    H.chart.gold:Click()
    MenuUtil = api
    return table.concat(names, ", "), fns
end

test("the amount of a record without the measure is unknown, not zero", function()
    local ns = boot(); local D, st = ns.HistoryData, ns.Stats.New()
    st.gold.loot, st.gold.quest, st.gold.vendor, st.lootValue, st.auctionValue = 5, 7, 100, nil, nil
    local e = { kind = "session", record = { played = 3600, stats = st }, session = {} }
    eq(D.Amount(st, "gold"), 112); eq(D.Amount(st, "farm"), nil); eq(D.Amount(st, "auction"), nil)
    for _, perHour in ipairs({ true, false }) do
        eq(D.Value(e, { tab = "gold", gold = "farm", perHour = perHour }), nil)
        eq(D.Value(e, { tab = "gold", perHour = perHour }), 112)
    end
    st.lootValue, st.auctionValue = 30, 90
    eq(D.Amount(st, "farm"), 42); eq(D.Amount(st, "auction"), 102)
    local sum = 0
    for _, part in ipairs(D.Parts(st, "farm")) do sum = sum + part.amount end
    eq(sum, 42)
end)

test("sessions start on gold earned and runs on farm value; each remembers its own", function()
    local ns, H = open(MIXED)
    H:GoRange(); eq(H.q.gold, "gold"); eq(text(H.tabs.gold.name), "Gold earned"); eq(text(H.chart.gold.label), "Gold earned"); eq(bars(H), 3)
    H:SetScope("runs"); eq(H.q.gold, "farm"); eq(text(H.tabs.gold.name), "Farm value"); eq(bars(H), 2)
    eq(text(H.chart.heading), "2 of 3 runs have a farm value")
    H:SetGold("gold"); eq(bars(H), 3)
    H:SetScope("sessions"); H:SetGold("farm"); eq(text(H.tabs.gold.name), "Farm value"); eq(bars(H), 2)
    H:SetScope("runs"); eq(H.q.gold, "gold")
    ns = relog(0); H = ns.History; H:Toggle(); H:GoRange()
    eq(H.q.gold, "farm"); H:SetScope("runs"); eq(H.q.gold, "gold") -- kept across a reload, like the tab
end)

test("a broken saved choice counts as none", function()
    local _, H = open(MIXED, function(ns) ns.db.settings.historyGoldRuns, ns.db.settings.historyGoldSessions = 7, "x" end)
    H:GoRange(); eq(H.q.gold, "gold"); H:SetScope("runs"); eq(H.q.gold, "farm")
end)

test("the tab, the number, the usual, Best and the rank go by the measure; an unrecorded run is no part of it", function()
    local _, H = open(MIXED)
    H:SetWhat("manual", { kind = "manual", name = "Farming" })
    eq(text(H.tabs.gold.value), "30g/hr"); has(hover(H.tabs.gold), "2 of 3 runs with a farm value above 0")
    local r = record(H); has(r, "30\nfarm / hr"); has(r, "60 in total in 2 of 3"); has(r, "34 gold earned"); has(r, ", 40g/hr")
    eq(H.chart.usualValue, 300000); has(hover(H.chart.usual), "with a farm value above 0")
    H:SetGold("gold"); r = record(H)
    has(r, "11 33\nearned / hr"); has(r, ", 30g/hr"); eq(math.floor(H.chart.usualValue), 113333)
    H:SetGold("farm"); eq(H.chart.usualValue, 300000); has(record(H), ", 40g/hr") -- never the other's
    H:SelectEntry(H.view.runs[1]); r = record(H)
    has(r, "40\nfarm / hr"); has(r, "33% above your usual Farming"); has(r, "Your best of 2 Farming runs with farm value")
end)

test("a run without the measure says so and how to go on; no bar, no zero, no error", function()
    local _, H = open(MIXED)
    H:SelectEntry(H.view.runs[3])
    eq(H.q.gold, "farm"); eq(text(H.tabs.gold.value), "not recorded")
    eq(record(H), "Farm value: not recorded in this run. Pick Gold earned to see what it made.")
    has(listText(H.runs), "not recorded"); hasNot(listText(H.runs), "none"); eq(bars(H), 2)
    H:SetPerHour(false); eq(text(H.tabs.gold.value), "not recorded")
    H:SetGold("gold"); has(record(H), "30\nearned\n30/hr")
end)

test("nothing recorded at all: the chart says so", function()
    local _, H = open({ MIXED[3], MIXED[3] })
    H:GoRange(); H:SetScope("runs"); eq(bars(H), 0); eq(text(H.chart.empty), "None of these 2 runs have a farm value")
    has(text(H.tabs.gold.value), "not recorded")
end)

test("the breakdown puts the measure first and its parts add up", function()
    local _, H = open({ { coin = 10000, quest = 20000, vendor = 50000, items = 370000 } })
    H:SelectEntry(H.view.runs[1])
    has(listText(H.breakdown), "Farm value | 40\nItems (vendor) | 37 | 37g/hr\nQuests | 2 | 2g/hr\nLooted coin | 1 | 1g/hr\nGold earned | 8\nVendor | 63% | 5 | 5/hr")
    H:SetGold("gold")
    local rows = listText(H.breakdown); ok(rows:find("^Earned | 8\n"), rows); has(rows, "Farm value | 40\nItems (vendor) | 37 | 37/hr")
end)

test("a range with unrecorded runs: coin of those stays out of the parts", function()
    local ns, H = open(MIXED)
    H:SetWhat("manual")
    local list = ns.HistorySubject.Breakdown(H.sub, H.q)
    eq(plain(list[1].text .. " " .. list[1].value), "Farm value 60")
    eq(plain(list[2].value), "56"); eq(list[3].text, "Looted coin"); eq(plain(list[3].value), "4")
    has(listText(H.breakdown), "Not recorded in all of these runs.")
end)

test("auction can be picked only when something covered recorded it, and the setting is on", function()
    local ns, H = open(MIXED); H:GoRange()
    eq((menu(H)), "Gold earned, Farm value")
    ns, H = open({ { coin = 10000, items = 90000, auction = 490000 }, { coin = 10000, items = 90000 } }); H:GoRange(); H:SetScope("runs")
    local names, fns = menu(H); eq(names, "Gold earned, Farm value, Farm value (auction)")
    fns["Farm value (auction)"](); eq(H.q.gold, "auction"); eq(text(H.tabs.gold.name), "At auction"); eq(text(H.tabs.gold.value), "50g/hr")
    eq(text(H.chart.heading), "1 of 2 runs has an auction value"); has(listText(H.breakdown), "Farm value (auction) | 50\nItems (auction) | 49")
    ns.db.settings.showAuctionValue = false; ns:Fire("SETTING_CHANGED", "showAuctionValue")
    eq(H.q.gold, "farm"); eq((menu(H)), "Gold earned, Farm value"); eq(ns.db.settings.historyGoldRuns, "auction")
    ns.db.settings.showAuctionValue = true; ns:Fire("SETTING_CHANGED", "showAuctionValue"); eq(H.q.gold, "auction")
end)

test("the lists on the right follow the measure", function()
    local list = { { coin = 90000, items = 10000, place = "Herbs" }, { coin = 10000, items = 390000, place = "Ogres" }, { coin = 10000, items = false, place = "Old" } }
    local _, H = open(list); H:GoRange()
    has(listText(H.runs), "Places by gold per hour\nHerbs | 1 run | 9g/hr")
    H:SetScope("runs"); has(listText(H.runs), "Places by farm value per hour\nOgres | 1 run | 40g/hr\nHerbs | 1 run | 10g/hr\nOld | 1 run | not recorded")
    H:SetPerHour(false); has(listText(H.runs), "Places by farm value\nOgres | 1 run | 40g")
end)

test("what a session holds beside its runs, when one of them didn't record it", function()
    local ns, H = open(MIXED)
    local S, e = ns.HistorySubject, H.view.sessions[2]
    eq(e.record, ns.char.sessions[1])
    e.record.played, e.record.stats.lootValue = 7200, 500000
    eq(S.Outside(e, { tab = "gold", gold = "farm" }).n, 110000)
    e.record.runs[1].stats.lootValue = nil
    eq(S.Outside(e, { tab = "gold", gold = "farm" }).n, nil); eq(S.Outside(e, { tab = "gold" }).n, 0)
    H:SelectEntry(e); H:SetGold("farm"); has(listText(H.runs), "Outside the runs | 1h 0m | not recorded")
end)

test("This run has its farm value, and the average and best of its place", function()
    local list = { MIXED[1], MIXED[2], MIXED[3], { coin = 0, items = 900000, min = 5 } }
    local ns, H = open(list); H:SelectEntry(H.view.runs[1])
    local function page(e)
        local out = {}
        for _, row in ipairs(ns.HistoryData.RunPage(H.view.own[e.char], e)) do out[#out + 1] = plain(row.text .. (row.value and " | " .. row.value or "")) end
        return table.concat(out, "\n")
    end
    local p = page(H.view.runs[1])
    has(p, "Farm value | 40\n"); has(p, "Average farm value | 72g/hr\nBest farm value | 40g/hr\nFarm value recorded in 3 of 4 runs.") -- 5 minutes: in the average, never the best
    has(page(H.view.runs[3]), "Farm value | not recorded")
    ns.Session:StartRun("Warsong Gulch", "battleground"); H:Refresh()
    hasNot(page(H.view.runs[1]), "arm value")
end)

test("a day-archived range has the farm value of archived sessions in its total, and not in its rate", function()
    local ns, H = open(MIXED, function(ns)
        for i = 1, 2 do ns.char.sessions[#ns.char.sessions + 1] = session(ns, 5, { coin = 10000, quest = 5000, items = i == 1 and 85000 or false, auction = i == 1 and 200000 or nil }) end
        ns.Totals.Trim(ns.char, 3)
    end)
    H:GoRange(); eq(H.q.gold, "gold"); has(record(H), "+37 earned") -- 34g and 2 x 1.5g
    has((menu(H)), "Farm value (auction)") -- only the archive has it
    H:SetGold("farm"); local r = record(H); has(r, "30\nfarm / hr"); has(r, "70 in total")
    has(hover(H.tabs.gold), "10 of it in archived sessions, which have no rate")
    local rows = listText(H.breakdown); has(rows, "Farm value | 70\nItems (vendor) | 64 50"); has(rows, "Coin and quests | 5 50")
    H:SetPerHour(false); eq(text(H.tabs.gold.value), "70g")
    H:SetGold("auction"); eq(text(H.tabs.gold.value), "21g"); eq(bars(H), 0)
end)

test("an earlier period without the measure is not called empty", function()
    local ns, H = open({ { coin = 10000, items = 90000 } }, function(ns) ns.char.sessions[2] = session(ns, 9, { coin = 5, items = false }) end)
    H:SetRange("week"); H:SetGold("farm"); has(record(H), "Not recorded in the 7 days before")
end)

test("all characters: the measure and each one's own usual", function()
    local ns, H = open(MIXED, function(ns)
        ns.db.characters["Alt-X"] = { name = "Alt", class = "MAGE", level = 60, sessions = { session(ns, 1, { items = 100000 }), session(ns, 2, { items = 300000 }) } }
    end)
    H:SetCharacter("*"); H:SetGold("farm"); eq(bars(H), 4); eq(text(H.chart.heading), "5 of 6 sessions have a farm value")
    eq(text(H.tabs.gold.value), "25g/hr")
    for _, e in ipairs(H.view.sessions) do
        if e.char == "Alt-X" then eq(ns.HistorySubject.UsualOf(H.view, e, H.q), 200000) end
    end
end)

test("going from a session to its runs opens the first one with a farm value", function()
    local _, H = open({ { coin = 10000, items = 90000 } }, function(ns)
        local s = ns.char.sessions[1]; local r = session(ns, 1, { coin = 50000, items = false }).runs[1]
        table.insert(s.runs, 1, r)
    end)
    H:Select(2); H:SetScope("runs"); eq(H.selected.record.stats.lootValue, 90000)
end)

test("recorded zeros are not called unrecorded, nor is a time without runs", function()
    local _, H = open({ { coin = 0, items = 0 }, MIXED[3], MIXED[1] }); H:GoRange(); H:SetScope("runs")
    eq(text(H.chart.heading), "2 of 3 runs have a farm value"); eq(bars(H), 1)
    local ns; ns, H = open({ { coin = 0, items = 0 }, { coin = 0, items = 0 } }); H:GoRange(); H:SetScope("runs")
    eq(text(H.chart.heading), "2 runs in these sessions"); eq(text(H.chart.empty), "No farm value above 0 in these 2 runs")
    ns, H = open({}, function(n) n.char.sessions[1] = session(n, 20, MIXED[1]) end)
    H:SetRange("week"); H:SetWhat("manual"); eq(text(H.tabs.gold.value), "none")
end)

test("a match split over two runs counts once, as recorded when either part was", function()
    local function match(parts)
        local _, H = open({ {} }, function(ns)
            local s = ns.char.sessions[1]; s.runs = {}
            for i, p in ipairs(parts) do
                local r = session(ns, 1, { items = p.items, auction = p.auction, place = "Warsong Gulch" }).runs[1]
                r.kind, r.result, r.partial = "battleground", p.result, i > 1 or nil
                r.start = r.start + i * 3600; s.runs[i] = r
            end
        end)
        H:SetWhat("battleground"); return H
    end
    local H = match({ { items = 90000, result = "split" }, { items = false, result = "win" } })
    eq(text(H.chart.heading), "1 run"); eq(bars(H), 1)
    H = match({ { items = false, result = "split" } })
    eq(text(H.chart.heading), "0 of 1 run have a farm value"); eq(text(H.chart.empty), "This run doesn't have a farm value"); eq(text(H.tabs.gold.value), "not recorded")
end)

test("auction prices of a session alone are not offered for its runs", function()
    local _, H = open({ { coin = 1, items = 9, auction = 90 } }, function(ns) ns.char.sessions[1].runs[1].stats.auctionValue = nil end)
    H:GoRange(); has((menu(H)), "auction"); H:SetScope("runs"); hasNot((menu(H)), "auction")
end)

test("zones on the gold tab: by farm value, or at auction prices when that is picked", function()
    local ns, H = open({ MIXED[1] }, function(ns)
        local s = ns.char.sessions[1]; s.stats.auctionValue = 700000
        s.zones = { [1] = "1800 0 0 0 0 10000 300000 100000", [2] = "1800 0 0 0 0 0 100000 600000" }
        ns.db.zoneNames[1], ns.db.zoneNames[2] = "Durotar", "Mulgore"
    end)
    H:Select(2); H.pages.zones:Click()
    has(listText(H.breakdown), "Farm value per hour by zone\nDurotar")
    H:SetGold("auction"); has(listText(H.breakdown), "Farm value (auction) per hour by zone\nMulgore | 30m | 120")
    H:GoRange(); has(listText(H.breakdown), "Farm value (auction) per hour by zone\nMulgore")
end)

test("the chart's line of controls never overlaps, in every theme and with wide letters", function()
    for _, scale in ipairs({ 1, 1.2, 1.35 }) do
        local ns = boot(function(m) m.level = 60 end)
        local make = ns.Theme.FontString
        ns.Theme.FontString = function(self, parent, layer, key)
            local fs = make(self, parent, layer, key)
            local width = fs.GetStringWidth
            fs.GetStringWidth = function(f) return width(f) * scale end
            return fs
        end
        for i = 1, 40 do ns.char.sessions[i] = session(ns, i, { coin = 10000, quest = 100, vendor = 100, items = i > 1 and 90000 or false, auction = i > 2 and 100000 or nil }) end
        local H = ns.History; H:Toggle(); H:SetTab("gold"); H:GoRange(); H:SetScope("runs")
        for _, theme in ipairs(ns.Theme:List()) do
            ns.Theme:SetTheme(theme.key)
            for _, gold in ipairs({ "gold", "farm", "auction" }) do
                H:SetGold(gold); eq(H.q.gold, gold)
                local C, what = H.chart, theme.key .. " " .. gold .. " " .. scale
                local x = C.heading._points[1][2] + C.heading._width
                ok(C.heading:GetStringWidth() <= C.heading._width, what .. ": heading cut")
                ok(C.gold._points[1][2] >= x, what .. ": the picker is on the heading")
                ok(C.gold.label:GetStringWidth() <= C.gold.label._width, what .. ": picker cut")
                x = C.gold._points[1][2] + C.gold._width
                for _, key in ipairs(C.legend) do
                    if key:IsShown() then
                        ok(key._points[1][2] >= x, what .. ": legend overlaps")
                        ok(key.label:GetStringWidth() <= key.label._width, what .. ": legend cut")
                        x = key._points[1][2] + 13 + key.label._width
                    end
                end
                ok(x <= C.controlsLeft, what .. ": ends at " .. x .. ", past " .. C.controlsLeft)
                local tab = H.tabs.gold.name
                ok(tab:GetStringWidth() <= tab._width, what .. ": tab name cut")
            end
        end
    end
end)
