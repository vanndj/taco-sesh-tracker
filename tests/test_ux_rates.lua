-- Gold per hour is gold earned everywhere, the rate of a range matches "your usual", and the
-- dashed usual line shows its value.
local DAY = 86400

local function text(fs) return plain(fs:GetText()) end
local function hover(frame) frame:GetScript("OnEnter")(frame); return plain(table.concat(mock.tooltip, "\n")) end
local function has(s, what) ok(s:find(what, 1, true), "no \"" .. what .. "\" in:\n" .. s) end
local function hasNot(s, what) ok(not s:find(what, 1, true), "\"" .. what .. "\" in:\n" .. s) end

-- A closed session of one hour, `ago` days back.
local function session(ns, ago, f)
    f = f or {}
    local start = mock.clock - ago * DAY
    local s = { start = start, stop = start + 3600, played = f.played or 3600, away = 0, startLevel = 20, endLevel = 20,
        stats = ns.Stats.New(), runs = {} }
    s.stats.honor, s.stats.gold.loot, s.stats.xp.kill = f.honor or 0, f.gold or 0, f.xp or 0
    for id, net in pairs(f.rep or {}) do s.stats.rep[id] = { name = "Frostwolf Clan", net = net } end
    return s
end

local function open(ns, tab, sessions)
    for i, s in ipairs(sessions) do ns.char.sessions[i] = s end
    ns.History:Toggle(); ns.History:SetTab(tab); ns.History:GoRange()
    return ns.History
end

local function count(H) return text(H.bar.steps.range.label) end
local function number(H) eq(H.record.number:IsVisible(), true, "no number"); return text(H.record.number) end
local function amount(H) return text(H.record.amount) end

---------------------------------------------------------------------------
-- Gold per hour
---------------------------------------------------------------------------
-- 6g looted and 23g spent in an hour.
local function spender(level)
    local ns = boot(function(m) m.level = level or 60 end)
    local s = ns.Session:Current()
    s.played = 3600; s.stats.gold.loot, s.stats.gold.spent = 60000, 230000
    return ns, s
end

test("the big gold number is what was earned, with the net beside it as an amount", function()
    local ns = spender()
    ns.LiveWindow:Refresh()
    local L = ns.LiveWindow.lines
    ok(L.hero:GetText():find("^6|T"), L.hero:GetText()); eq(L.ttlLabel:GetText(), "net"); ok(L.ttl:GetText():find("%-17|T"), L.ttl:GetText())
end)

test("the gold row under another big number is what was earned too", function()
    local ns = spender(20)
    ns.LiveWindow:Refresh()
    local L = ns.LiveWindow.lines
    ok(L.gold:GetText():find("^6|T"), L.gold:GetText()); ok(plain(L.net:GetText()):find("Net -17", 1, true), L.net:GetText())
end)

test("the compact view's gold rate is what was earned", function()
    local ns, s = spender()
    eq(ns.LiveWindow:CompactRate(s), "6g/hr")
end)

test("the minimap tooltip's gold rate is what was earned, and the net is an amount", function()
    local ns = spender()
    local lines = table.concat(ns.MinimapButton:TooltipLines(), "\n")
    has(lines, "Gold/hr: 6g"); has(lines, "Net gold: -17g"); hasNot(lines, "Gold/hr: -")
end)

test("a shared message calls the net amount net", function()
    local ns, s = spender()
    has(ns.Format.Summary(s), "-17g net,")
end)

---------------------------------------------------------------------------
-- The rate of a range
---------------------------------------------------------------------------
test("a range's rate is over the sessions that earned the stat, and says how many", function()
    local ns = boot()
    local H = open(ns, "honor", { session(ns, 1, { honor = 600 }), session(ns, 2, { honor = 300 }), session(ns, 3), session(ns, 4) })
    -- 900 honor in 2 of the 5 sessions (the one being played has none), 2h of play between those two.
    eq(number(H), "450"); eq(amount(H), "+900 in total in 2 of 5"); eq(text(H.record.second), "Played 4h 0m")
    has(count(H), "(5 sessions)"); has(plain(table.concat(H.tabs.honor.lines, "\n")), "450 an hour in the 2 of 5 sessions that earned it")
    has(listText(H.breakdown), "Rates are over the 2 of 5 sessions that earned honor.")
    hasNot(listText(H.breakdown) .. hover(H.record.host), "all play")
end)

test("a range's rate agrees with your usual", function()
    local ns = boot()
    local H = open(ns, "honor", { session(ns, 1, { honor = 600 }), session(ns, 2, { honor = 300 }), session(ns, 3) })
    eq(text(H.chart.usual.value), "450"); eq(number(H), "450")
    H:Select(2)
    eq(text(H.chart.usual.value), "450")
end)

test("when every session earned it, the rate doesn't say how many", function()
    local ns = boot()
    local H = open(ns, "honor", { session(ns, 1, { honor = 600 }), session(ns, 2, { honor = 300 }) })
    ns.Session:Current().stats.honor = 100; ns.Session:Current().played = 3600; H:Refresh()
    eq(number(H), "333"); eq(amount(H), "+1,000 in total"); has(count(H), "(3 sessions)")
    hasNot(listText(H.breakdown), "Rates are over")
end)

local function archived(ns, sessions, honor)
    ns.char.archive = { days = { ["2023-01-02"] = { sessions = sessions, played = sessions * 3600, active = sessions * 3600,
        counts = { honor = honor }, missing = {}, rep = {} } }, places = {} }
end

local ARCHIVE_NOTE = " archived sessions: in the amounts, but not in the rates or the bars."

test("an archived day counts in the amount and not in the rate, and says so", function()
    local ns = boot()
    archived(ns, 3, 300)
    local H = open(ns, "honor", { session(ns, 1, { honor = 600 }), session(ns, 2) })
    eq(number(H), "600"); eq(amount(H), "+900 in total in 1 of 3"); has(count(H), "(6 sessions)")
    has(hover(H.record.host), "3" .. ARCHIVE_NOTE); has(listText(H.breakdown), "3" .. ARCHIVE_NOTE)
    has(plain(table.concat(H.tabs.honor.lines, "\n")), "300 of it in archived sessions, which have no rate")
end)

test("an archived day without the stat, or with one session, is still counted right", function()
    local ns = boot()
    archived(ns, 3, 0)
    local H = open(ns, "honor", { session(ns, 1, { honor = 600 }), session(ns, 2) })
    eq(number(H), "600"); eq(amount(H), "+600 in total in 1 of 3"); has(count(H), "(6 sessions)")
    hasNot(plain(table.concat(H.tabs.honor.lines, "\n")), "of it in archived sessions")
    archived(ns, 1, 300); H:Refresh()
    eq(number(H), "600"); eq(amount(H), "+900 in total in 1 of 3"); has(count(H), "(4 sessions)")
    has(hover(H.record.host), "1 archived session: in the amounts, but not in the rates or the bars.")
end)

test("with a type of run the rate is over the runs that earned it", function()
    local ns = boot()
    local s = session(ns, 1, { honor = 600 })
    for i, honor in ipairs({ 600, 0, 0 }) do
        local r = { name = "Alterac Valley", kind = "battleground", start = s.start + i, stop = s.start + i + 1800, played = 1800, away = 0, stats = ns.Stats.New() }
        r.stats.honor = honor; s.runs[i] = r
    end
    local H = open(ns, "honor", { s })
    H:SetWhat("battleground")
    eq(number(H), "1,200"); eq(amount(H), "+600 in total in 1 of 3"); has(count(H), "(3 runs)")
end)

test("a long faction name keeps the amount and the rate, apart from the time played", function()
    local ns = boot()
    local s = session(ns, 1, { rep = { [1] = 27846 } })
    local long = "The League of Extraordinarily Long Faction Names"
    s.stats.rep[1].name = long
    local H = open(ns, "rep", { s, session(ns, 2) })
    eq(number(H), "27,846"); eq(amount(H), "+27,846 " .. long .. " in 1 of 3"); hasNot(amount(H), "played")
    eq(text(H.record.second), "Played 2h 0m")
    ok(H.record.amount:GetStringWidth() > H.record.amount._width, "the line isn't cut, so this tests nothing")
    has(hover(H.record.host), "+27,846 " .. long .. " in 1 of 3")
end)

test("a range's page says what its rates are over, and the exported text says they are over all play", function()
    local ns = boot()
    local H = open(ns, "honor", { session(ns, 1, { honor = 600 }), session(ns, 2) })
    has(listText(H.breakdown), "Rates are over the 1 of 3 sessions that earned honor.")
    local out = ns.Export.Make(ns.Export.Collect(ns.Export.Spec()), "text")
    has(table.concat(out.lines, "\n"), "Rates are over all play.")
end)

---------------------------------------------------------------------------
-- The usual line
---------------------------------------------------------------------------
local function honorChart(rates)
    local ns = boot()
    for i, honor in ipairs(rates) do ns.char.sessions[i] = session(ns, i, { honor = honor }) end
    local H = ns.History
    H:Toggle(); H:Select(2); H:SetTab("honor")
    return ns, H
end

test("the usual line's value is a text of its own, so it shows without word wrap", function()
    local _, H = honorChart({ 300, 100 })
    local u = H.chart.usual
    eq(u:IsShown(), true); eq(text(u.label), "usual"); eq(text(u.value), "200"); eq(u.value:IsShown(), true)
    for _, fs in ipairs({ u.label, u.value }) do hasNot(fs:GetText(), "\n") end
    ok(u.value._width > 0 and u.value:GetStringWidth() <= u.value._width)
end)

test("a usual above every bar on screen stays in view", function()
    local rates = {}
    for i = 1, 16 do rates[i] = 10 end
    for i = 17, 20 do rates[i] = 900 end
    local _, H = honorChart(rates)
    eq(H.chart.line:IsShown(), true); eq(H.chart.usual:IsShown(), true); eq(text(H.chart.usual.value), "188")
    local tallest = 0
    for _, bar in ipairs(H.chart.bars) do
        if bar:IsShown() then
            for _, part in ipairs(bar.parts) do if part:IsShown() then tallest = math.max(tallest, part._height) end end
            eq(bar.broken:IsShown(), false)
        end
    end
    ok(tallest < 90 / 2, "the bars make room for the line: " .. tallest)
end)

test("a bar with the highest value keeps its label when the usual is higher still", function()
    local rates = {}
    for i = 1, 16 do rates[i] = i == 3 and 20 or 10 end
    rates[17] = 900
    local _, H = honorChart(rates)
    local labelled = {}
    for _, bar in ipairs(H.chart.bars) do if bar:IsShown() and bar.value:IsShown() then labelled[text(bar.value)] = true end end
    ok(labelled["20"], "the highest bar has lost its label")
end)

test("a usual under zero and a selected loss still draw", function()
    local ns = boot()
    for i, net in ipairs({ -500, -100, 50 }) do ns.char.sessions[i] = session(ns, i, { rep = { [1] = net } }) end
    local H = ns.History
    H:Toggle(); H:Select(2); H:SetTab("rep")
    eq(H.chart.line:IsShown(), true); eq(text(H.chart.usual.value), "-183")
    ok(H.chart.zero > 0)
end)

---------------------------------------------------------------------------
-- Who earned it
---------------------------------------------------------------------------
test("earners too short for a rate give none, not one over all play", function()
    local ns = boot()
    local H = open(ns, "honor", { session(ns, 1, { honor = 10, played = 50 }), session(ns, 2, { played = 36000 }) })
    eq(number(H), "—"); eq(amount(H), "+10 in total in 1 of 3"); eq(plain(H.tabs.honor.value:GetText()), "—")
    hasNot(listText(H.breakdown) .. hover(H.record.host), "all play")
end)

-- One match split by a new session (`first` and `second` honor) and another match of two hours.
local function splitMatch(ns, first, second, other)
    local function part(s, played, honor, result, partial)
        local r = { name = "Alterac Valley", kind = "battleground", start = s.start, stop = s.start + played, played = played, away = 0,
            stats = ns.Stats.New(), result = result, partial = partial }
        r.stats.honor = honor; s.runs[#s.runs + 1] = r
    end
    local newer, older, oldest = session(ns, 1), session(ns, 2), session(ns, 3)
    part(oldest, 7200, other, "win")
    part(older, 1800, first, "split")
    part(newer, 600, second, "win", true)
    return open(ns, "honor", { newer, older, oldest })
end

test("a split match counts when either of its parts earned the stat", function()
    local ns = boot()
    local H = splitMatch(ns, 600, 0, 0)
    H:SetWhat("battleground")
    eq(number(H), "1,200"); eq(amount(H), "+600 in total in 1 of 2"); has(count(H), "(2 runs)")
end)

test("a split match whose two parts earned it counts once", function()
    local ns = boot()
    local H = splitMatch(ns, 300, 100, 0)
    H:SetWhat("battleground")
    eq(number(H), "600"); eq(amount(H), "+400 in total in 1 of 2"); has(count(H), "(2 runs)")
end)
