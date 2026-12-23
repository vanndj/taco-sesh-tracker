-- The history window's four rules, by clicking through it: the top row decides what is covered, the "Showing"
-- line names the one thing every number is about, and only the moves change that.
local DAY = 86400
local ALT = "Alt-Stormrage"

local function text(fs) return plain(fs:GetText()) end
local function hover(frame) frame:GetScript("OnEnter")(frame); return plain(table.concat(mock.tooltip, "\n")) end
local function has(s, what) ok(s:find(what, 1, true), "no \"" .. what .. "\" in:\n" .. s) end
local function hasNot(s, what) ok(not s:find(what, 1, true), "\"" .. what .. "\" in:\n" .. s) end

-- A closed session of `min` minutes, `ago` days back, with { name, kind, honor, min } as runs.
local function session(ns, f)
    local start = time() - (f.ago or 1) * DAY
    local s = { start = start, stop = start + (f.min or 60) * 60, played = (f.min or 60) * 60, away = 0, startLevel = 20, endLevel = 20, stats = ns.Stats.New(), runs = {} }
    s.stats.honor, s.stats.xp.kill = f.honor or 0, f.xp or 0
    for i, r in ipairs(f.runs or {}) do
        s.runs[i] = { name = r[1], kind = r[2], start = start + i, stop = start + i + (r[4] or 30) * 60, played = (r[4] or 30) * 60, away = 0, stats = ns.Stats.New() }
        s.runs[i].stats.honor = r[3] or 0
    end
    return s
end

local AV, WSG, DM = "Alterac Valley", "Warsong Gulch", "The Deadmines"

-- The window open on honor. The session being played is empty, so it opens on the newest closed one.
local function open(list)
    local ns = boot()
    for i, f in ipairs(list or {
        { ago = 1, honor = 1000, runs = { { AV, "battleground", 300 }, { WSG, "battleground", 400 }, { DM, "dungeon", 0 } } },
        { ago = 3, honor = 500, min = 120, runs = { { AV, "battleground", 100 } } },
        { ago = 9, honor = 90, min = 180 },
        { ago = 40, honor = 0, xp = 70 },
    }) do ns.char.sessions[i] = session(ns, f) end
    ns.db.settings.historyTab = "honor"
    ns.History:Toggle()
    return ns.History, ns
end

local STEPS = { "range", "session", "run" }

-- What the line says: what is shown, in brackets, and then the ways back in parentheses, left to right.
local function line(H)
    local parts = {}
    for _, key in ipairs(STEPS) do
        local b = H.bar.steps[key]
        if b:IsVisible() then parts[#parts + 1] = "[" .. text(b.label) .. "]" end
    end
    for _, key in ipairs({ "session", "range" }) do
        local b = H.bar.back[key]
        if b:IsVisible() then parts[#parts + 1] = "(" .. text(b.label) .. ")" end
    end
    return table.concat(parts, " ")
end

local function bars(H)
    local list = {}
    for _, bar in ipairs(H.chart.bars) do if bar:IsVisible() then list[#list + 1] = bar end end
    return list
end
local function barOf(H, record)
    for _, bar in ipairs(bars(H)) do if bar.entry.record == record then return bar end end
    error("no bar for it", 2)
end
local function card(H, what)
    for _, row in ipairs(H.runs.rows) do if row:IsVisible() and text(row.label) == what then return row end end
    error("no card " .. what .. " in:\n" .. listText(H.runs), 2)
end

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
    for _, item in ipairs(menuOf(button)) do if item.func and item.text:find(what, 1, true) then return item.func() end end
    error("not in the menu: " .. what, 2)
end

-- Rule 2 and 3: one step is lit, and the bars, the tabs, the big number, the lists and the buttons are about it.
local function check(H, ns, kind, record)
    local lit = {}
    for _, key in ipairs(STEPS) do
        local b = H.bar.steps[key]
        if b:IsVisible() and b.fill:IsShown() then lit[#lit + 1] = key end
    end
    eq(table.concat(lit, ","), kind, "lit"); eq(H.sub.kind, kind); eq(H.sub.record, record); eq(H.selected and H.selected.record, record)
    local scope = H.sub.unit == "run" and "runs" or kind == "range" and H.q.scope or "sessions"
    eq(H.q.scope, scope, "scope")
    for _, bar in ipairs(bars(H)) do eq(bar.entry.kind, scope == "runs" and "run" or "session", "bars") end
    -- The number, told from the records themselves.
    local n, secs, S = 0, 0, ns.Stats
    if record then
        n, secs = record.stats.honor, S.Active(record)
    else
        for _, e in ipairs(H.sub.unit == "run" and H.view.runs or H.view.sessions) do
            local honor = e.record.stats.honor
            if honor ~= 0 then n, secs = n + honor, secs + S.Active(e.record) end
        end
    end
    local value = H.q.perHour and secs > 0 and n * 3600 / secs or n
    local want = ns.HistoryData.Short("honor", value) .. (H.q.perHour and n ~= 0 and "/hr" or "")
    eq(text(H.tabs.honor.value), n == 0 and "none" or plain(want), "tab")
    if n ~= 0 and H.q.tab == "honor" then eq(text(H.record.number), plain(ns.HistoryData.Full("honor", value)), "number") end
    eq(H.shareButton:IsVisible(), record ~= nil, "share"); eq(H.deleteButton:IsVisible(), kind == "session", "delete")
    eq(H.sessionButton:IsVisible(), kind == "run" and H.filter.kind ~= nil, "whole session")
end

---------------------------------------------------------------------------
test("the window opens on the newest session, and all it shows is about that", function()
    local H, ns = open()
    check(H, ns, "session", ns.char.sessions[1])
    eq(#bars(H), 3); ok(line(H):find("^%[yesterday "), line(H)); has(line(H), "] (Back to all time)")
    eq(text(H.record.title), ns.HistoryData.Title(H.selected)); has(listText(H.runs), AV); has(listText(H.runs), "Outside the runs")
end)

test("a way back goes to all of it, a bar to a session, a card to a run, and back again", function()
    local H, ns = open(); local s = ns.char.sessions
    H.bar.back.range:Click(); check(H, ns, "range"); eq(line(H), "[All time (5 sessions)]"); has(listText(H.runs), "Places by honor per hour")
    barOf(H, s[2]):Click(); check(H, ns, "session", s[2])
    card(H, AV):Click(); check(H, ns, "run", s[2].runs[1]); eq(#bars(H), 3)
    H.bar.back.session:Click(); check(H, ns, "session", s[2])
    H.bar.back.range:Click(); check(H, ns, "range")
end)

test("tabs, per hour or in total, and breakdown or zones leave the subject alone", function()
    local H, ns = open(); local s = ns.char.sessions
    for _, move in ipairs({ function() H.bar.back.range:Click() return "range" end, function() barOf(H, s[1]):Click() return "session", s[1] end,
        function() card(H, WSG):Click() return "run", s[1].runs[2] end }) do
        local kind, record = move()
        local was = line(H)
        for _, tab in ipairs(ns.HistoryData.TABS) do H.tabs[tab]:Click(); check(H, ns, kind, record); eq(line(H), was) end
        H.tabs.honor:Click()
        H.chart.mode.total:Click(); check(H, ns, kind, record); eq(line(H), was)
        H.chart.mode.hour:Click(); check(H, ns, kind, record)
        for _, page in ipairs({ kind == "run" and "run" or "zones", "breakdown" }) do H.pages[page]:Click(); check(H, ns, kind, record); eq(line(H), was) end
    end
end)

test("changing the top row always shows all of it", function()
    local H, ns = open(); local s = ns.char.sessions
    barOf(H, s[1]):Click(); pick(H.bar.range, "7 days"); check(H, ns, "range"); eq(line(H), "[7 days (3 sessions)]")
    barOf(H, s[2]):Click(); pick(H.bar.what, "All battlegrounds"); check(H, ns, "range"); has(line(H), "3 runs"); eq(#bars(H), 3)
    barOf(H, s[2].runs[1]):Click(); check(H, ns, "run", s[2].runs[1]); eq(H.bar.steps.session:IsVisible(), false)
    pick(H.bar.what, WSG); check(H, ns, "range"); eq(#bars(H), 1)
    H.bar.clear:Click(); check(H, ns, "range"); eq(line(H), "[All time (5 sessions)]"); eq(H.bar.clear:IsVisible(), false)
end)

test("Sessions and Runs move the open one along, and the line shows it", function()
    local H, ns = open(); local s = ns.char.sessions
    H.chart.scope.runs:Click(); check(H, ns, "run", s[1].runs[1])
    H.chart.scope.sessions:Click(); check(H, ns, "session", s[1])
    barOf(H, s[3]):Click(); eq(H.chart.scope.runs:IsEnabled(), false); has(hover(H.chart.scope.runs), "This session has no runs."); check(H, ns, "session", s[3])
    H.bar.back.range:Click(); H.chart.scope.runs:Click(); eq(H.q.scope, "runs"); eq(#bars(H), 3); eq(H.sub.kind, "range")
    pick(H.bar.what, "All battlegrounds"); eq(H.chart.scope.sessions:IsEnabled(), false); has(hover(H.chart.scope.sessions), "Pick Everything")
end)

test("a place in the list becomes the activity; a run leads back to its whole session", function()
    local H, ns = open(); local s = ns.char.sessions
    H.bar.back.range:Click(); card(H, AV):Click(); check(H, ns, "range"); eq(H.filter.place.name, AV); eq(#bars(H), 2)
    has(listText(H.runs), "These runs, newest first")
    for _, row in ipairs(H.runs.rows) do if row:IsVisible() and row.item.entry and row.item.entry.record == s[2].runs[1] then row:Click() break end end
    check(H, ns, "run", s[2].runs[1])
    H.sessionButton:Click(); check(H, ns, "session", s[2]); eq(H.filter.kind, nil)
end)

test("Older and Newer step what the line names, and are greyed at the ends", function()
    local H, ns = open(); local s = ns.char.sessions
    H.bar.older:Click(); check(H, ns, "session", s[2]); H.bar.newer:Click(); check(H, ns, "session", s[1])
    H.bar.newer:Click(); check(H, ns, "session", ns.char.current); eq(H.bar.newer:IsEnabled(), false); has(hover(H.bar.newer), "newest session")
    barOf(H, s[1]):Click(); card(H, AV):Click(); H.bar.older:Click(); eq(H.sub.kind, "run")
    H.bar.back.range:Click(); eq(H.bar.older:IsEnabled(), false); has(hover(H.bar.older), "Pick Today, 7 days or 30 days")
    pick(H.bar.range, "7 days"); eq(H.bar.newer:IsEnabled(), false); H.bar.older:Click()
    check(H, ns, "range"); eq(H.filter.back, 1); eq(#bars(H), 1); has(line(H), "(1 session)")
    H.bar.newer:Click(); eq(H.filter.back, nil); eq(#bars(H), 2)
    H.bar.older:Click(); pick(H.bar.range, "7 days"); eq(H.filter.back, nil)
end)

test("the menus of the steps pick a session or a run", function()
    local H, ns = open(); local s = ns.char.sessions
    eq(#menuOf(H.bar.steps.session.pick), 5)
    menuOf(H.bar.steps.session.pick)[3].func(); check(H, ns, "session", s[2])
    eq(#menuOf(H.bar.steps.session), 5) -- the name opens it too
    card(H, AV):Click(); ok(#menuOf(H.bar.steps.run) > 0); H.bar.back.session:Click()
    H.bar.back.range:Click(); eq(text(H.bar.pick.label), "Pick a session"); menuOf(H.bar.pick)[2].func(); check(H, ns, "session", s[1])
    card(H, WSG):Click(); pick(H.bar.steps.run.pick, DM); check(H, ns, "run", s[1].runs[3])
    pick(H.bar.what, "All battlegrounds"); eq(text(H.bar.pick.label), "Pick a run"); pick(H.bar.pick, WSG); check(H, ns, "run", s[1].runs[2])
end)

test("another character or all of them: the days stay, the activity goes", function()
    local H, ns = open()
    local alt = { class = "ROGUE", level = 30, sessions = { session(ns, { ago = 2, honor = 700 }) } }
    TacoSeshDB.characters[ALT] = alt
    pick(H.bar.range, "7 days"); pick(H.bar.what, "All battlegrounds")
    pick(H.bar.character, "Alt"); check(H, ns, "range"); eq(line(H), "[7 days (1 session)]"); eq(H.filter.kind, nil)
    pick(H.bar.character, "All characters"); check(H, ns, "range"); eq(line(H), "[7 days (4 sessions)]"); eq(text(H.bar.character.label), "All characters")
    barOf(H, alt.sessions[1]):Click(); check(H, ns, "session", alt.sessions[1]); has(line(H), "Alt")
end)

test("nothing fits: the line stays, the rest gives way to wider choices", function()
    local H, ns = open({ { ago = 9, honor = 90, runs = { { AV, "battleground", 50 } } } })
    pick(H.bar.what, AV); pick(H.bar.range, "Today")
    eq(line(H), "[Today, Alterac Valley (no runs)]"); eq(H.body:IsVisible(), false); eq(H.nothing:IsVisible(), true); eq(H.bar.pick:IsVisible(), false)
    ok(text(H.nothingTitle) ~= ""); eq(text(H.wider[1].label), "All time: 1 run"); eq(text(H.wider[2].label), "Today, everything: 1 session")
    H.wider[1]:Click(); check(H, ns, "range"); eq(H.body:IsVisible(), true); eq(#bars(H), 1); eq(H.filter.place.name, AV)
end)

test("a character without any history only has the character dropdown", function()
    local H, ns = open()
    TacoSeshDB.characters[ALT] = { class = "ROGUE", level = 1, sessions = {} }
    pick(H.bar.character, "Alt")
    eq(H.content:IsVisible(), false); eq(H.empty:IsVisible(), true); eq(H.bar.character:IsVisible(), true)
    for _, b in ipairs({ H.bar.range, H.bar.what, H.bar.export, H.bar.clear }) do eq(b:IsVisible(), false) end
    pick(H.bar.character, "Vann"); check(H, ns, "range")
end)

test("archived sessions alone still show their totals", function()
    local H, ns = open()
    ns.Totals.Trim(ns.char, 0); ns.char.current = nil
    H:Refresh()
    eq(H.sub.kind, "range"); eq(H.body:IsVisible(), true); eq(#bars(H), 0); has(line(H), "(4 sessions)")
    has(text(H.record.amount), "1,590"); has(text(H.chart.empty), "Only archived sessions here")
end)

test("a deleted session gives way to the next one, and a run that no longer fits to all of them", function()
    local H, ns = open(); local s = ns.char.sessions
    local gone, following = s[1], s[2]
    H:DeleteRecord(gone); check(H, ns, "session", following)
    card(H, AV):Click(); ns.char.sessions[1].runs = {}; H:Refresh(); check(H, ns, "range")
end)

test("the second-by-second refresh keeps the subject and only moves the session being played", function()
    local H, ns = open(); local s = ns.char.sessions
    ns.char.current.stats.honor = 50; Tick(120)
    H.bar.back.range:Click(); Tick(3); check(H, ns, "range")
    barOf(H, s[2]):Click(); Tick(3); check(H, ns, "session", s[2])
    card(H, AV):Click(); Tick(3); check(H, ns, "run", s[2].runs[1])
end)

test("one usual is only named beside the chart when it is that of every bar in view", function()
    local H, ns = open()
    eq(text(H.chart.usual.label), "usual"); ok(H.chart.usual:IsVisible())
    TacoSeshDB.characters[ALT] = { class = "ROGUE", level = 30, sessions = { session(ns, { ago = 2, honor = 700 }) } } -- its only one: no usual
    pick(H.bar.character, "All characters")
    eq(text(H.chart.usual.label) .. " " .. text(H.chart.usual.value) .. " " .. text(H.chart.usual.third), "dashes: usual per character")
    -- With one open, it is that one's.
    barOf(H, ns.char.sessions[1]):Click(); eq(text(H.chart.usual.label), "usual"); has(hover(H.chart.usual), "Vann's usual")
end)

test("the runs of a whole type say their day, a period without runs says so, and one session is one", function()
    local H, ns = open()
    pick(H.bar.what, "All battlegrounds"); barOf(H, ns.char.sessions[1].runs[1]):Click(); has(listText(H.runs), WSG .. " | " .. ns.HistoryData.MonthDay(time() - DAY) .. "  30m")
    H.bar.clear:Click(); pick(H.bar.range, "7 days"); H.bar.older:Click()
    has(listText(H.runs), "No dungeons or battlegrounds in this time."); has(hover(H.bar.steps.range), "about this session.")
    H.tabs.jumps:Click(); has(text(H.record.none), "in this session.")
end)

test("the parts in use are never hidden for a moment by the refresh: that would lose a click", function()
    local H, ns = open()
    local b, hidden = H.bar, 0
    local function watch(list)
        hidden = 0
        for _, part in ipairs(list) do ok(part:IsVisible()); part:SetScript("OnHide", function() hidden = hidden + 1 end) end
        ns.char.current.stats.honor = ns.char.current.stats.honor + 5; Tick(5); eq(hidden, 0)
        for _, part in ipairs(list) do part:SetScript("OnHide", nil) end
    end
    watch({ b.steps.session, b.steps.session.pick, b.back.range, b.older })
    card(H, AV):Click()
    watch({ b.back.session, b.back.range, b.steps.run, b.steps.run.pick, b.older })
    b.back.range:Click()
    watch({ b.steps.range, b.pick, b.older })
end)

test("the left column ends above the button to the whole session", function()
    local H = open(); pick(H.bar.what, "All battlegrounds"); barOf(H, H:View().runs[1].record):Click()
    eq(H.record.host._height, 174); eq(H.record.host._points[1][3] - 174, H.sessionButton._points[1][3] + 5)
    H.bar.back.range:Click(); eq(H.record.host._height, 204)
end)

test("all characters at one place: the dashes are per character", function()
    local H, ns = open()
    local function at(ago, honor) return session(ns, { ago = ago, honor = honor, runs = { { AV, "battleground", honor } } }) end
    TacoSeshDB.characters[ALT] = { class = "ROGUE", level = 30, sessions = { at(2, 700), at(4, 900) } }
    pick(H.bar.character, "All characters"); pick(H.bar.what, AV)
    eq(text(H.chart.usual.third), "character"); ok(H.chart.usual:IsVisible())
end)

---------------------------------------------------------------------------
-- The "Showing" line: what is shown comes first and alone, the ways back are at the other end.
local function x(frame) return frame._points[1][2] end
local function right(frame) return x(frame) + frame._width end

-- Nothing on the line starts before the lit part, and everything else starts after it.
local function onlyShown(H, kind)
    local lit = H.bar.steps[kind]
    ok(lit:IsVisible(), kind .. " is not shown"); eq(x(lit), 62, kind .. ": right after Showing")
    local arrow = lit.pick
    local stop = arrow and right(arrow) or right(lit)
    for _, f in ipairs(mock.frames) do
        if f._parent == H.bar.line and f ~= lit and f ~= arrow and f:IsVisible() then
            ok(x(f) >= stop, kind .. ": something at " .. x(f) .. " before " .. stop)
        end
    end
    -- The ways back stay clear of it and of Older.
    for _, key in ipairs({ "session", "range" }) do
        local b = H.bar.back[key]
        if b:IsVisible() then
            ok(x(b) >= stop + 12, kind .. ": " .. key .. " starts at " .. x(b) .. ", the lit part ends at " .. stop)
            ok(right(b) <= x(H.bar.older) - 12, kind .. ": " .. key .. " ends at " .. right(b))
            ok(b.label:GetStringWidth() <= b.label._width, kind .. ": cut: " .. text(b.label))
        end
    end
    local s, r = H.bar.back.session, H.bar.back.range
    if s:IsVisible() and r:IsVisible() then ok(right(s) < x(r), "the ways back overlap") end
end

test("each state says only what is shown, and the ways back are beside Older", function()
    local H, ns = open(); local s = ns.char.sessions
    local when = ns.HistoryData.WhenInside
    local function entry(record) return H:View().byRecord[record] end
    H.bar.back.range:Click(); onlyShown(H, "range"); eq(line(H), "[All time (5 sessions)]")
    eq(x(H.bar.pick), right(H.bar.steps.range) + 8)
    barOf(H, s[1]):Click(); onlyShown(H, "session")
    eq(line(H), "[" .. when(entry(s[1])) .. ", " .. ns.HistoryData.Title(entry(s[1])) .. ", 1h 0m] (Back to all time)")
    local at = right(H.bar.back.range)
    card(H, AV):Click(); onlyShown(H, "run")
    eq(line(H), "[" .. when(entry(s[1].runs[1])) .. ", " .. AV .. ", 30m] (Back to session) (Back to all time)")
    eq(right(H.bar.back.range), at, "the way back to the range does not move")
    has(hover(H.bar.back.session), "Back to the whole session"); has(hover(H.bar.back.range), "Back to all 5 sessions")
    H.bar.back.session:Click(); check(H, ns, "session", s[1])
    H.bar.older:Click(); eq(right(H.bar.back.range), at)
    pick(H.bar.what, "All battlegrounds"); barOf(H, s[1].runs[1]):Click(); onlyShown(H, "run")
    eq(line(H), "[" .. when(entry(s[1].runs[1])) .. ", " .. AV .. ", 30m] (Back to all time)")
    has(hover(H.bar.back.range), "Back to all 3 runs")
    pick(H.bar.what, AV); barOf(H, s[1].runs[1]):Click(); onlyShown(H, "run"); has(line(H), AV)
end)

test("the way back is named after the days, and one session is one", function()
    local H, ns = open()
    local function session1()
        local list = H:View().sessions
        H:SelectEntry(list[#list])
    end
    for range, label in pairs({ week = "Back to 7 days", month = "Back to 30 days", all = "Back to all time" }) do
        H:SetRange(range); session1(); eq(text(H.bar.back.range.label), label)
    end
    H:SetRange("week"); H:Step(1); session1()
    eq(text(H.bar.back.range.label), "Back to " .. ns.HistoryFilter.RangeText(H.filter))
    eq(hover(H.bar.back.range), "Back to 1 session")
    H:SetRange("today"); H:Step(1); session1(); eq(text(H.bar.back.range.label), "Back to yesterday")
    H.bar.back.range:Click(); eq(H.sub.kind, "range"); eq(H.filter.back, 1)
    ns.char.current.stats.honor = 5; H:SetRange("today"); session1(); eq(text(H.bar.back.range.label), "Back to today")
end)

test("long names and places leave room for the ways back in every theme", function()
    local long = "The Extraordinarily Long Winded Catacombs of Testing Under the Burning Mountain"
    local ns = boot(function(m) m.playerName = "Bramblewick Longbottom-Thistlewood" end)
    ns.char.sessions[1] = session(ns, { ago = 20, honor = 100, runs = { { long, "dungeon", 50 }, { long, "dungeon", 50 } } })
    ns.char.sessions[2] = session(ns, { ago = 21, honor = 100 })
    TacoSeshDB.characters[ALT] = { class = "ROGUE", level = 30, sessions = {} }
    local H = ns.History; H:Toggle(); H:SetCharacter("*"); H:SetTab("honor")
    local s = ns.char.sessions[1]
    for _, theme in ipairs(ns.Theme:List()) do
        ns.Theme:SetTheme(theme.key); H:GoRange(); onlyShown(H, "range")
        H:SelectEntry(H:View().byRecord[s]); onlyShown(H, "session")
        H:SelectEntry(H:View().byRecord[s.runs[1]]); onlyShown(H, "run")
        ok(H.bar.steps.run.label:IsTruncated(), theme.key .. ": long enough to be cut")
        has(hover(H.bar.steps.run), long)
        H:SetRange("month"); H:SelectEntry(H:View().byRecord[s.runs[1]]); onlyShown(H, "run")
        H:SetRange("all")
    end
end)

test("a font too wide for the ways back still tells them apart", function()
    local H = open(); card(H, AV):Click()
    for _, key in ipairs({ "session", "range" }) do H.bar.back[key].label:SetFont("wide.ttf", 24) end
    H:Redraw()
    eq(text(H.bar.back.session.label), "Session"); eq(text(H.bar.back.range.label), "All time")
    has(hover(H.bar.back.session), "Back to session"); has(hover(H.bar.back.range), "Back to all time")
end)
