-- The history window's top row: a range of days, a type of run or a place, all characters, and what all of that
-- adds up to.
local DAY = 86400
local ALT, OTHER = "Alt-Stormrage", "Bank-Stormrage"

local function text(fs) return plain(fs:GetText()) end
local function hover(frame) frame:GetScript("OnEnter")(frame); return plain(table.concat(mock.tooltip, "\n")) end
local function has(s, what) ok(s:find(what, 1, true), "no \"" .. what .. "\" in:\n" .. s) end
local function hasNot(s, what) ok(not s:find(what, 1, true), "\"" .. what .. "\" in:\n" .. s) end

-- Midnight at the start of today, in local time.
local function midnight()
    local now = time()
    return now - tonumber(date("%H", now)) * 3600 - tonumber(date("%M", now)) * 60 - tonumber(date("%S", now))
end

-- A closed session of one hour. `f`: honor, xp, runs, and anything else for the record.
local function session(ns, start, f)
    f = f or {}
    local s = { start = start, stop = start + 3600, played = f.played or 3600, away = 0, startLevel = 20, endLevel = 20, stats = ns.Stats.New(), runs = f.runs or {} }
    s.stats.honor, s.stats.xp.kill, s.stats.gold.loot, s.stats.gold.mail = f.honor or 0, f.xp or 0, f.gold or 0, f.mail or 0
    for id, net in pairs(f.rep or {}) do s.stats.rep[id] = { name = "Faction " .. id, net = net } end
    return s
end

local function run(ns, name, kind, honor)
    local r = { name = name, kind = kind, start = time(), stop = time() + 1800, played = 1800, away = 0, stats = ns.Stats.New() }
    r.stats.honor = honor or 0
    return r
end

local function character(ns, key, class, sessions)
    local char = { class = class, level = 30, sessions = sessions or {} }
    TacoSeshDB.characters[key] = char
    return char
end

-- The window opened on honor, with these sessions.
local function open(ns, sessions)
    for i, s in ipairs(sessions or {}) do ns.char.sessions[i] = s end
    ns.History:Toggle(); ns.History:SetTab("honor")
    ns.History.ns = ns
    return ns.History
end

local function records(H, kind)
    local list = {}
    for _, e in ipairs(H:Entries()) do if e.kind == (kind or "session") then list[#list + 1] = e.record end end
    return list
end

local function names(H)
    local list = {}
    for _, bar in ipairs(H.chart.bars) do if bar:IsVisible() then list[#list + 1] = bar.entry.record.name or "session" end end
    return table.concat(list, ", ")
end

-- How many the "Showing" line says there are, and the big number of the left column (switch to totals first).
local function count(H) return text(H.bar.steps.range.label) end
local function number(H) eq(H.record.number:IsVisible(), true, "no number"); return text(H.record.number) end
local function totals(H) H:SetPerHour(false); return H end
local function choose(H, record) return H:SelectEntry(H:View().byRecord[record]) end

-- All rows of the middle column, also those scrolled out of sight, as "text=value".
local function page(H)
    local all = {}
    for i, row in ipairs(H.ns.HistorySubject.Breakdown(H.sub, H.q)) do all[i] = plain(row.text) .. "=" .. plain(row.value or "") end
    return table.concat(all, "\n")
end
-- The row named `name`, and the one after it.
local function rowsAt(H, name)
    local rows = H.ns.HistorySubject.Breakdown(H.sub, H.q)
    for i, row in ipairs(rows) do if row.text == name then return row, rows[i + 1] end end
end

-- What a menu offers when it is clicked: { text, func, title }.
local function menuOf(button)
    local items = {}
    MenuUtil = { CreateContextMenu = function(_, build)
        build(nil, {
            CreateButton = function(_, t, fn) items[#items + 1] = { text = plain(t), func = fn } end,
            CreateTitle = function(_, t) items[#items + 1] = { text = plain(t), title = true } end,
        })
    end }
    button:Click()
    MenuUtil = nil
    return items
end
local function pick(button, what)
    for _, item in ipairs(menuOf(button)) do
        if item.text == what then item.func(); return end
    end
    error("not in the menu: " .. what, 2)
end
local function menuText(button)
    local list = {}
    for i, item in ipairs(menuOf(button)) do list[i] = (item.title and "#" or "") .. item.text end
    return table.concat(list, "\n")
end

-- Everything saved, as text, to see that reading changes nothing.
local function dump(v, seen)
    if type(v) ~= "table" then return tostring(v) end
    local keys, out = {}, {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for i, k in ipairs(keys) do out[i] = tostring(k) .. "=" .. dump(v[k]) end
    return "{" .. table.concat(out, ",") .. "}"
end

---------------------------------------------------------------------------
-- Days
---------------------------------------------------------------------------
test("without a filter there is no button to clear one", function()
    local ns = boot(); local H = open(ns, { session(ns, time() - DAY, { honor = 50 }) })
    eq(text(H.bar.range.label), "All time"); eq(text(H.bar.what.label), "Everything"); eq(H.bar.clear:IsVisible(), false)
    H.bar.back.range:Click(); eq(H.sub.kind, "range"); eq(H.bar.clear:IsVisible(), false) -- showing all of it is no filter
    pick(H.bar.range, "7 days")
    eq(H.bar.clear:IsVisible(), true); eq(text(H.bar.clear.label), "Clear filter"); eq(text(H.bar.range.label), "7 days")
    H.bar.clear:Click()
    eq(H.bar.clear:IsVisible(), false); eq(text(H.bar.range.label), "All time")
end)

test("each range starts and ends at midnight", function()
    local ns = boot(); local zero = midnight(); local all = {}
    -- One second to either side of the first midnight of each range; near noon a clock change can't matter.
    local function daysAgo(n)
        local noon = zero + DAY / 2 - n * DAY
        return noon - tonumber(date("%H", noon)) * 3600 - tonumber(date("%M", noon)) * 60 - tonumber(date("%S", noon))
    end
    for _, n in ipairs({ 0, 6, 29 }) do
        all[#all + 1] = session(ns, daysAgo(n), { honor = 1 })
        all[#all + 1] = session(ns, daysAgo(n) - 1, { honor = 1 })
    end
    local H = totals(open(ns, all))
    for range, want in pairs({ today = 1, week = 3, month = 5, all = 6 }) do
        H:SetRange(range)
        eq(#records(H), want + 1, range) -- and the one being played
        eq(number(H), tostring(want), range); has(count(H), "(" .. (want + 1) .. " sessions)")
    end
end)

test("a session past midnight counts on the day it started, and its runs with it", function()
    local ns = boot(); local late = session(ns, midnight() - 600, { honor = 5 })
    late.runs[1] = run(ns, "Stratholme", "dungeon", 5) -- started today
    local H = open(ns, { late })
    H:SetRange("today"); eq(#records(H), 1); eq(#records(H, "run"), 0); has(hover(H.bar.range), "A session counts on the day it started.")
    H:SetRange("week"); eq(#records(H), 2); eq(#records(H, "run"), 1)
end)

-- The hours before pass at once; the window refreshes through the last minute as it does in the game.
local function pastMidnight()
    Tick(math.floor(midnight() + DAY - time()) - 60, true)
    for _, t in ipairs(mock.tickers) do t.next = mock.now + t.interval end
    Tick(61)
end

test("a range moves on at midnight while the window is open", function()
    local ns = boot(); local s = session(ns, midnight(), { honor = 5 }); local H = open(ns, { s })
    H:SetRange("today"); eq(#records(H), 2)
    pastMidnight()
    eq(#records(H), 0); eq(H.selected, nil); eq(H.bar.clear:IsVisible(), true)
    eq(H.body:IsVisible(), false); eq(text(H.nothingTitle), "No sessions started today. The one you are playing began before that.")
end)

test("a range gives rates over the time each figure was recorded in", function()
    local ns = boot(); local a, b = session(ns, time() - 2 * DAY, { honor = 100 }), session(ns, time() - DAY, { honor = 200 })
    a.stats.deaths, b.stats.deaths = nil, 4
    ns.Session:Current().stats.deaths = nil
    local H = open(ns, { b, a }); H:SetRange("week")
    eq(text(H.record.title), "7 days"); has(text(H.record.first), "3 sessions"); eq(text(H.record.second), "Played 2h 0m, 4 deaths")
    eq(number(H), "150"); eq(text(H.record.amount), "+300 in total in 2 of 3")
    has(page(H), "Rates are over the 2 of 3 sessions that earned honor.")
    local row, note = rowsAt(H, "Deaths")
    eq(row.value, "4"); eq(note.text, "Recorded in 1 of 3 sessions.")
    eq(row.rate, "4/hr") -- over the hour it was recorded in, not over the two that earned honor
end)

test("gold totals keep mail apart and list repairs only when there were any", function()
    local ns = boot(); local s = session(ns, time() - DAY, { gold = 10000, mail = 5000 }); s.stats.gold.spent = 2000
    local H = open(ns, { s }); H:SetTab("gold"); H:SetRange("week")
    hasNot(page(H), "Repairs="); has(page(H), "Mail="); has(page(H), "Spent="); hasNot(page(H), "Other spending=")
    s.stats.gold.repairs = 500; H:Refresh(); has(page(H), "Repairs="); has(page(H), "Other spending=")
    s.stats.gold.repairs = nil; H:Refresh(); hasNot(page(H), "Repairs="); has(page(H), "Spent=")
    has(page(H), "Can include repairs from older sessions.")
end)

test("the auction value shows for the sessions that have it, and goes with its setting", function()
    local ns = boot(); local a, b = session(ns, time() - DAY), session(ns, time() - 2 * DAY)
    a.stats.lootValue, a.stats.auctionValue, b.stats.lootValue = 100, 900, 100
    ns.Session:Current().stats.auctionValue = nil
    local H = open(ns, { a, b }); H:SetTab("gold"); H:SetRange("week")
    local head, items = rowsAt(H, "Farm value (auction)")
    local worth = plain(ns.HistoryData.Full("gold", 900))
    eq(plain(head.value), worth); eq(items.text, "Items (auction)"); eq(plain(items.value), worth)
    has(page(H), "Items (auction)=" .. worth .. "\nRecorded in 1 of 3 sessions.=")
    ns.db.settings.showAuctionValue = false; eq(rowsAt(H, "Farm value (auction)"), nil)
end)

---------------------------------------------------------------------------
-- Types and places
---------------------------------------------------------------------------
local function withPlaces()
    local ns = boot(); local now = time()
    local H = open(ns, {
        session(ns, now - DAY, { honor = 90, runs = { run(ns, "Warsong Gulch", "battleground", 40), run(ns, "Stratholme", "dungeon", 1) } }),
        session(ns, now - 10 * DAY, { honor = 90, runs = { run(ns, "Alterac Valley", "battleground", 60), run(ns, "Molten Core", "raid", 2), run(ns, "Herbs", "manual", 3) } }),
        session(ns, now - 60 * DAY, { honor = 90, runs = { run(ns, "Warsong Gulch", "battleground", 80), run(ns, "Naxxramas", "raid", 7) } }),
        session(ns, now - 61 * DAY, { honor = 90 }),
    })
    return ns, H
end

test("the place menu lists the types and places the character has been to", function()
    local ns, H = withPlaces()
    eq(menuText(H.bar.what), table.concat({ "Everything", "#Dungeons", "All dungeons", "Stratholme", "#Raids", "All raids", "Molten Core", "Naxxramas",
        "#Battlegrounds", "All battlegrounds", "Alterac Valley", "Warsong Gulch", "#Manual runs", "All manual runs", "Herbs" }, "\n"))
end)

test("a type shows its runs and their totals", function()
    local ns, H = withPlaces()
    pick(H.bar.what, "All battlegrounds")
    eq(H.q.scope, "runs"); eq(names(H), "Warsong Gulch, Alterac Valley, Warsong Gulch"); eq(#records(H), 3)
    eq(number(H), "120"); eq(text(H.record.amount), "+180 in total"); has(count(H), "(3 runs)"); eq(text(H.bar.clear.label), "Clear filter")
    totals(H); eq(number(H), "180")
    for what, want in pairs({ ["All dungeons"] = "Stratholme", ["All raids"] = "Naxxramas, Molten Core", ["All manual runs"] = "Herbs" }) do
        pick(H.bar.what, what); eq(names(H), want)
    end
end)

test("a place and a range work together", function()
    local ns, H = withPlaces(); totals(H)
    pick(H.bar.what, "Warsong Gulch"); eq(names(H), "Warsong Gulch, Warsong Gulch"); eq(number(H), "120")
    pick(H.bar.range, "30 days"); eq(names(H), "Warsong Gulch"); eq(number(H), "40"); has(count(H), "(1 run)")
    pick(H.bar.what, "All raids"); eq(names(H), "Molten Core")
    pick(H.bar.range, "All time"); eq(names(H), "Naxxramas, Molten Core")
    pick(H.bar.what, "Everything"); eq(#records(H), 5)
end)

test("nothing that fits says why, and one click clears it", function()
    local ns, H = withPlaces(); H:SetWhat("raid"); H:SetRange("week")
    eq(H.selected, nil); eq(H.body:IsVisible(), false); eq(text(H.nothingTitle), "No raid runs in the last 7 days.")
    eq(H.content:IsShown(), true); eq(H.deleteButton:IsVisible(), false); eq(H.shareButton:IsVisible(), false); eq(H.bar.pick:IsVisible(), false)
    H:DeleteSelected(); H:ShareMenu(); H:SetScope("runs"); H:SetScope("sessions"); H:ScrollChart(1); H:Step(1); H:Step(-1); H:SetPerHour(false); Tick(2)
    for _, tab in ipairs(ns.HistoryData.TABS) do H:SetTab(tab); hover(H.tabs[tab]); hover(H.bar.steps.range) end
    eq(#ns.char.sessions, 4); eq(#mock.chatSent, 0)
    H.bar.clear:Click()
    eq(H.body:IsVisible(), true); eq(#records(H), 5); eq(H.sub.kind, "range"); eq(H.bar.clear:IsVisible(), false)
end)

test("your usual and best times stay those of the whole history", function()
    local ns, H = withPlaces(); H:SetWhat("battleground", { kind = "battleground", name = "Warsong Gulch" }); H:SetRange("week")
    H:SelectEntry(H:View().runs[1])
    eq(H.selected.record.stats.honor, 40); eq(text(H.record.lines[1]), "33% below your usual Warsong Gulch")
end)

test("the filter lasts while the window is open", function()
    local ns, H = withPlaces(); H:SetWhat("battleground"); H:SetRange("month")
    H:SetTab("gold"); H:SetTab("honor"); eq(names(H), "Alterac Valley, Warsong Gulch"); Tick(2); ns:Fire("SESSION_CHANGED"); eq(names(H), "Alterac Valley, Warsong Gulch")
    H:Toggle(); H:Toggle(); eq(H.bar.clear:IsVisible(), false); eq(#records(H), 5); eq(H.filter.range, "all"); eq(H.filter.kind, nil)
end)

test("a filter stays on through every theme", function()
    local ns, H = withPlaces(); H:SetWhat("battleground"); H:SetRange("month")
    for _, key in ipairs({ "forever", "blizzard", "classic", "alliance", "horde", "default" }) do
        ns.Theme:SetTheme(key)
        eq(H.bar.clear:IsVisible(), true, key); eq(names(H), "Alterac Valley, Warsong Gulch", key); eq(text(H.bar.range.label), "30 days", key)
    end
end)

---------------------------------------------------------------------------
-- The session being played
---------------------------------------------------------------------------
test("the running session keeps counting under a filter", function()
    local ns = boot(); local H = totals(open(ns, { session(ns, time() - 3 * DAY, { honor = 100 }) }))
    local s = ns.Session:Current(); H:SetRange("today")
    s.stats.honor = 30; Tick(1); eq(number(H), "30")
    H:SetRange("week"); eq(number(H), "130"); s.stats.honor = 50; Tick(1); eq(number(H), "150")
    H:SetWhat("dungeon"); eq(H.selected, nil); eq(H.q.tab, "honor")
    ns.Session:StartRun("Stratholme", "dungeon"); local r = ns.Session:ActiveRun(); r.stats.honor = 20; Tick(1)
    eq(number(H), "20"); has(count(H), "(1 run)"); r.stats.honor = 25; Tick(1); eq(number(H), "25")
    ns.Session:StopRun(); Tick(60); ns.Session:NewSession(); eq(number(H), "25"); has(count(H), "(1 run)") -- the closed one counts once
end)

test("a match counts once, also before the running session knows how it ended", function()
    local ns = boot(); local H = open(ns); H:SetWhat("battleground")
    ns.Session:StartRun("Warsong Gulch", "battleground"); local r = ns.Session:ActiveRun(); r.stats.honor = 20
    ns.Session:StopRun(); r.result = "split"; Tick(1); has(count(H), "(1 run)"); r.result = "left"; Tick(1); has(count(H), "(1 run)")
end)

test("the refresh keeps the lists while nothing in them changes", function()
    local ns, H = withPlaces(); H:SetRange("month"); local view, made = H.view, mock.created
    Tick(5); eq(H.view, view); eq(mock.created, made)
    ns.Session:StartRun("Stratholme", "dungeon"); ok(H.view ~= view)
end)

---------------------------------------------------------------------------
-- All characters
---------------------------------------------------------------------------
local function withAlts()
    local ns = boot(); local now = time()
    character(ns, ALT, "MAGE", {
        session(ns, now - 2 * DAY, { honor = 300, rep = { [7] = 40 }, runs = { run(ns, "Stratholme", "dungeon", 30) } }),
        session(ns, now - 40 * DAY, { honor = 100, rep = { [8] = 5 } }),
    })
    character(ns, OTHER, "WARRIOR")
    local H = open(ns, {
        session(ns, now - DAY, { honor = 50, rep = { [7] = 10 }, runs = { run(ns, "Stratholme", "dungeon", 10) } }),
        session(ns, now - 3 * DAY, { honor = 150 }),
    })
    pick(H.bar.character, "All characters"); H:SetTab("honor")
    return ns, H, TacoSeshDB.characters[ALT]
end

test("all characters: sessions by date, each with its owner, and one total", function()
    local ns, H, alt = withAlts(); local own = ns.char.sessions
    eq(text(H.bar.character.label), "All characters"); eq(H.bar.clear:IsVisible(), false)
    local list = records(H); eq(#list, 5)
    for i, want in ipairs({ ns.Session:Current(), own[1], alt.sessions[1], own[2], alt.sessions[2] }) do eq(list[i], want, i) end
    totals(H); eq(number(H), "600"); has(count(H), "(5 sessions)"); eq(text(H.chart.heading), "4 of 5 sessions earned honor")
    H:SetPerHour(true); choose(H, alt.sessions[1]); has(text(H.bar.steps.session.label), "Alt")
    eq(text(H.record.lines[1]), "50% above Alt's usual") -- 200 an hour, not the 150 of everyone
    for _, bar in ipairs(H.chart.bars) do
        if bar:IsVisible() then has(hover(bar), bar.entry.record == alt.sessions[1] and "Alt" or bar.entry.name) end
    end
end)

test("all characters: the same dungeon is one place, and reputation stays by faction", function()
    local ns, H = withAlts(); totals(H)
    H:SetWhat("dungeon", { kind = "dungeon", name = "Stratholme" }); eq(names(H), "Stratholme, Stratholme"); eq(number(H), "40"); has(count(H), "(2 runs)")
    local n = 0; for _, item in ipairs(menuOf(H.bar.what)) do if item.text == "Stratholme" then n = n + 1 end end; eq(n, 1)
    H:SetWhat(); H:SetTab("rep"); H:SetFaction(7); eq(number(H), "50"); has(text(H.record.amount), "Faction 7")
    H:SetFaction(8); eq(number(H), "5"); has(text(H.record.amount), "Faction 8")
    has(listText(H.breakdown), "Faction 7 | +50"); has(listText(H.breakdown), "Faction 8 | +5")
end)

test("all characters: gold says that mail between them can't be told apart", function()
    local ns, H = withAlts(); ns.char.sessions[1].stats.gold.mail = 100; H:SetTab("gold"); H:Refresh()
    local note = "Mail can include gold sent between your own characters."
    has(page(H), note); has(listText(H.breakdown), note)
    H:SetCharacter(ns.playerKey); has(page(H), "Mail="); hasNot(page(H), note)
end)

test("all characters: delete names the owner and removes the right session", function()
    local ns, H, alt = withAlts(); local popup
    StaticPopup_Show = function(which, _, _, data) popup = { info = StaticPopupDialogs[which], data = data } end
    local gone, kept = alt.sessions[1], alt.sessions[2]
    H:SetRange("week"); choose(H, gone); H.deleteButton:Click(); has(popup.info.text, "Delete Alt's session of ")
    choose(H, ns.char.sessions[1]) -- something else is selected by the time it is confirmed
    popup.info.OnAccept(nil, popup.data)
    eq(#alt.sessions, 1); eq(alt.sessions[1], kept); eq(#ns.char.sessions, 2); eq(H.selected.record, ns.char.sessions[1]); eq(#records(H), 3)
    choose(H, ns.Session:Current()); eq(H.deleteButton:IsEnabled(), false); H:DeleteRecord(ns.Session:Current()); ok(ns.char.current)
    StaticPopup_Show = nil
end)

test("deleting under a filter goes on with the next one that fits the days", function()
    local ns, H = withPlaces(); local s = { unpack(ns.char.sessions) }
    H:SetRange("month"); choose(H, s[1]); H:DeleteSelected()
    eq(ns.char.sessions[1], s[2]); eq(H.selected.record, s[2]); eq(H.filter.range, "month")
    -- With an activity there are only runs to open: the way to delete leads through the whole session.
    H:SetWhat("raid"); eq(H.deleteButton:IsVisible(), false); H:SelectEntry(H:View().runs[1]); eq(H.deleteButton:IsVisible(), false)
    H.sessionButton:Click(); eq(H.selected.record, s[2]); H:DeleteSelected()
    eq(#ns.char.sessions, 2); eq(ns.char.sessions[1], s[3]); eq(H.filter.kind, nil)
    H:SetRange("all"); H:SetWhat("raid"); H:SelectEntry(H:View().runs[1]); H.sessionButton:Click(); H:DeleteSelected()
    eq(#ns.char.sessions, 1); H:SetWhat("raid"); eq(H.selected, nil); eq(text(H.nothingTitle), "No raid runs yet.")
end)

test("switching characters keeps the filter", function()
    local ns, H, alt = withAlts(); H:SetRange("week"); eq(#records(H), 4)
    pick(H.bar.character, "Alt  Level 30, 2 sessions"); eq(#records(H), 1); eq(H:Entries()[1].name, nil); eq(H.filter.range, "week")
    eq(text(H.bar.range.label), "7 days")
    pick(H.bar.character, "Bank  Level 30, no sessions"); eq(H.content:IsShown(), false); has(text(H.emptyTitle), "No sessions for this character yet")
    H:SetCharacter(ns.playerKey); eq(H.content:IsShown(), true); eq(#records(H), 3)
end)

test("damaged characters and records are left out, and nothing saved changes", function()
    local ns = boot(function(mock)
        TacoSeshDB = { characters = { [ALT] = { class = 5, level = "x", sessions = { 7, { start = "soon", played = "long", stats = {}, runs = { false, { name = 4, stats = {} } } }, {} } },
            ["Broken-"] = "text", [3] = { sessions = {} }, [OTHER] = { sessions = "none", archive = { days = 4, places = { x = 3 } } } } }
    end)
    local H = open(ns, { session(ns, time() - DAY, { honor = 50 }) })
    character(ns, "New-", nil, "none"); TacoSeshDB.characters["Late-"] = 5
    local before = dump(TacoSeshDB)
    H:SetCharacter("*"); H:SetTab("honor")
    for _, range in ipairs({ "today", "week", "month", "all" }) do
        H:SetRange(range)
        for _, kind in ipairs({ "dungeon", "raid", "battleground", "manual" }) do H:SetWhat(kind); menuOf(H.bar.what); hover(H.bar.steps.range) end
        H:SetWhat()
        for _, tab in ipairs(ns.HistoryData.TABS) do H:SetTab(tab); H:SetScope("runs"); H:SetScope("sessions") end
    end
    H:SetTab("honor"); totals(H); eq(number(H), "50")
    TacoSeshDB.settings.historyTab = nil -- all it may save
    eq(dump(TacoSeshDB), before)
end)

---------------------------------------------------------------------------
-- The archive
---------------------------------------------------------------------------
-- An alt whose sessions are all in the archive: two days of them, with two runs.
local function archived()
    local ns = boot()
    local alt = character(ns, ALT, "MAGE", {
        session(ns, time() - 3 * DAY, { honor = 70, runs = { run(ns, "Stratholme", "dungeon", 5) } }),
        session(ns, time() - 50 * DAY, { honor = 30, runs = { run(ns, "Stratholme", "dungeon", 5) } }),
    })
    ns.Totals.Trim(alt, 0); eq(#alt.sessions, 0)
    local H = open(ns)
    return ns, H, alt
end

test("a character with only an archive shows its totals and says there are no bars", function()
    local ns, H = archived(); H:SetCharacter(ALT); H:SetTab("honor"); totals(H)
    eq(H.content:IsShown(), true); eq(H.empty:IsShown(), false); eq(H.body:IsVisible(), true); eq(number(H), "100"); has(count(H), "(2 sessions)")
    eq(text(H.chart.empty), "Only archived sessions here: their totals are kept, but not a bar for each")
    eq(H.bar.clear:IsVisible(), false) -- there is no filter to clear
    H:SetRange("week"); eq(number(H), "70"); has(count(H), "(1 session)"); eq(H.chart.empty:IsVisible(), true); eq(H.bar.clear:IsVisible(), true)
end)

test("a range without anything of an archive-only character isn't called no sessions yet", function()
    local ns, H = archived(); H:SetCharacter(ALT); H:SetRange("today")
    eq(H.content:IsShown(), true); eq(H.empty:IsShown(), false); eq(H.body:IsVisible(), false); eq(text(H.nothingTitle), "No sessions today.")
    eq(H.bar.clear:IsVisible(), true)
end)

test("archived places can be picked, and say they have no dates or bars", function()
    local ns, H = archived(); H:SetCharacter(ALT); has(menuText(H.bar.what), "Stratholme")
    pick(H.bar.what, "Stratholme"); eq(text(H.nothingTitle), "Only in the archive: 2 Stratholme runs, counted without amounts or bars.")
    H:SetRange("week"); eq(text(H.nothingTitle), "No Stratholme runs in the last 7 days. Older ones in the archive have no dates.")
end)

test("archived sessions count in the totals of all characters", function()
    local ns, H = archived(); ns.char.sessions[1] = session(ns, time() - DAY, { honor = 1, runs = { run(ns, "Stratholme", "dungeon", 9) } })
    H:SetCharacter("*"); H:SetTab("honor"); totals(H); eq(number(H), "101"); has(count(H), "(4 sessions)")
    local note = "2 archived sessions: in the amounts, but not in the rates or the bars."
    has(page(H), note); has(hover(H.record.host), note)
    H:SetWhat("dungeon"); eq(number(H), "9"); has(count(H), "(1 run)")
    note = "2 older runs in the archive: only counted, without amounts or bars."
    has(page(H), note); has(hover(H.record.host), note)
end)

test("another character without bars is no filter to clear", function()
    local ns, H = archived(); H:SetCharacter(ALT); eq(H.bar.clear:IsVisible(), false)
    H:SetRange("week"); eq(text(H.bar.clear.label), "Clear filter"); H.bar.clear:Click(); eq(H.bar.clear:IsVisible(), false)
end)

---------------------------------------------------------------------------
-- What changes on its own
---------------------------------------------------------------------------
test("a type of run offers only the factions its runs earned", function()
    local ns = boot(); local s = session(ns, time() - DAY, { rep = { [1] = 9, [2] = 5 }, runs = { run(ns, "Stratholme", "dungeon") } })
    s.runs[1].stats.rep[2] = { name = "Faction 2", net = 5 }
    local H = open(ns, { s }); choose(H, s); H:SetTab("rep"); eq(H.q.faction, 1)
    H:SetWhat("dungeon"); totals(H); eq(H.q.faction, 2); eq(#H.chart.factions, 1); eq(number(H), "5"); has(text(H.record.amount), "Faction 2")
    eq(names(H), "Stratholme")
    H:SetScope("sessions"); eq(H.q.scope, "runs"); eq(H.q.faction, 2); H:ClearFilter(); eq(#H.chart.factions, 2)
end)

test("a match split over two runs isn't counted as two in the notes", function()
    local ns = boot(); local a, b = run(ns, "Warsong Gulch", "battleground", 5), run(ns, "Warsong Gulch", "battleground", 5)
    a.result, a.stats.deaths, b.result, b.stats.deaths = "split", nil, "win", 2
    local H = open(ns, { session(ns, time() - DAY, { runs = { a, b } }) }); H:SetWhat("battleground"); totals(H)
    has(count(H), "(1 run)"); eq(number(H), "10")
    hasNot(page(H), "2 runs"); has(page(H), "Not recorded in all of these runs.")
end)

test("a price that arrives after its session was closed still counts", function()
    local ns = boot(); local s = session(ns, time() - DAY); s.stats.lootValue = 0; local H = open(ns, { s }); H:SetTab("gold"); H.bar.back.range:Click()
    eq(H.sub.total.farmValue, 0); s.stats.lootValue = 500; Tick(1); eq(H.sub.total.farmValue, 500)
    eq(plain(rowsAt(H, "Items (vendor)").value), plain(ns.HistoryData.Full("gold", 500)))
end)

test("the open session's today becomes yesterday at midnight, also for another character", function()
    local ns = boot(); local s = session(ns, midnight()); character(ns, ALT, "MAGE", { s }); local H = open(ns); H:SetCharacter(ALT); choose(H, s)
    has(text(H.bar.steps.session.label), "today"); has(text(H.record.first), "Today")
    pastMidnight(); has(text(H.bar.steps.session.label), "yesterday"); has(text(H.record.first), "Yesterday")
end)

test("a session with a damaged start is left out of a range in the list as in the totals", function()
    local ns = boot(); local s = session(ns, time() - DAY); s.start, s.stop = tostring(s.start), nil
    character(ns, ALT, "MAGE", { s }); local H = open(ns); H:SetCharacter(ALT)
    H:SetRange("week"); eq(#records(H), 0); has(count(H), "(no sessions)"); H:SetRange("all"); eq(#records(H), 1); has(count(H), "(1 session)")
end)

test("opening reputation under a filter picks a faction the filter offers", function()
    local ns = boot(); local s = session(ns, time() - DAY, { rep = { [1] = 100, [2] = 5 }, runs = { run(ns, "Stratholme", "dungeon") } })
    s.runs[1].stats.rep[2] = { name = "Faction 2", net = 5 }
    local H = open(ns, { s }); H:SetWhat("dungeon"); H:SelectEntry(H:View().runs[1]); H:SetTab("rep"); totals(H)
    eq(H.q.faction, 2); eq(text(H.chart.faction.label), "Faction 2"); eq(number(H), "5"); has(text(H.record.amount), "Faction 2")
    H:ClearFilter(); H:SetTab("honor"); H:SetTab("rep"); eq(H.q.faction, 1) -- without one, the top faction of all of it
    choose(H, s); eq(H.q.faction, 1) -- and of the session
end)

test("other spending says when older sessions didn't record repairs apart", function()
    local ns = boot(); local a, b = session(ns, time() - DAY), session(ns, time() - 2 * DAY)
    a.away, b.away, a.stats.gold.spent, b.stats.gold.spent = 600, nil, 300, 400
    local H = open(ns, { a, b }); H:SetTab("gold"); H:SetRange("week")
    local row, next = rowsAt(H, "Spent"); ok(row); eq(next.text, "Net")
    b.stats.gold.repairs = nil; H:Refresh(); row, next = rowsAt(H, "Spent"); eq(next.text, "Can include repairs from older sessions.")
end)

test("away time says when older sessions didn't record it", function()
    local ns = boot(); local a, b = session(ns, time() - DAY), session(ns, time() - 2 * DAY)
    a.away, b.away = 600, nil
    local H = open(ns, { a, b }); H:SetTab("gold"); H:SetRange("week")
    has(text(H.record.second), "10min AFK")
    local function said() mock.tooltip = {}; return hover(H.record.host) .. "\n" .. page(H) end
    has(said(), "2 of 3 sessions")
    b.away = 0; H:Refresh(); hasNot(said(), "3 of 3 sessions")
end)

test("another character's damaged session list doesn't stop a delete", function()
    for _, damaged in ipairs({ 5, true }) do
        local ns = boot(); local s = session(ns, time() - DAY); local H = open(ns, { s })
        for i = 1, 20 do character(ns, "Broken" .. i .. "-", nil, damaged) end
        H:SetCharacter("*"); choose(H, s); H:DeleteSelected(); eq(#ns.char.sessions, 0)
    end
end)

test("a session with an impossible start has no date, and errors nowhere", function()
    for _, start in ipairs({ 1e300, -5, 0 / 0, math.huge, "soon" }) do
        local ns = boot(); local s = session(ns, time() - DAY, { honor = 5, runs = { run(ns, "Stratholme", "dungeon", 5) } })
        s.start, s.stop, s.runs[1].start = start, nil, start
        character(ns, ALT, "MAGE", { s }); local H = open(ns, { session(ns, time() - DAY, { honor = 5 }) }); local popup
        for _, key in ipairs({ "*", ALT }) do
            H:SetCharacter(key); H:SetTab("honor"); eq(records(H)[#records(H)], s) -- after those with a date
            choose(H, s); has(text(H.bar.steps.session.label), "No date"); has(menuText(H.bar.steps.session.pick), "No date  Stratholme")
            has(text(H.record.first), "No date"); has(text(H.chart.days[1]), "No date"); has(hover(H.chart.bars[1]), "No date, ")
            H:SetScope("runs"); has(hover(H.chart.bars[1]), "No date, ")
            H:SetRange("month"); eq(H.view.byRecord[s], nil); H:ClearFilter()
        end
        StaticPopup_Show = function(which) popup = StaticPopupDialogs[which].text end
        H:SetCharacter("*"); choose(H, s); H:DeleteSelected(); StaticPopup_Show = nil
        has(popup, "Delete Alt's session and all its runs?")
    end
end)

test("a session with an impossible start goes by when it ended", function()
    local ns = boot(); local s = session(ns, midnight() - DAY / 2); s.start = 1e300
    character(ns, ALT, "MAGE", { s, session(ns, time() - 5 * DAY) }); local H = open(ns, { session(ns, time() - 3 * DAY) })
    H:SetCharacter("*"); eq(records(H)[2], s); choose(H, s); has(text(H.bar.steps.session.label), "yesterday")
    has(text(H.record.first), date("%H:%M", s.stop)); H:SetRange("today"); eq(H.view.byRecord[s], nil); H:SetRange("week"); ok(H.view.byRecord[s])
end)
