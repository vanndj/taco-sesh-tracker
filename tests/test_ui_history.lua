local function withHistory()
    local ns = boot()
    ns.Session:StartRun("The Deadmines", "dungeon"); ns.Session:StopRun()
    Tick(60); ns.Session:NewSession()
    return ns
end

-- Saved sessions, newest first; `fill(stats, i, record)` sets what each earned. One hour each,
-- a day apart, the newest one day old. The session being played has earned nothing.
local function withSaved(n, fill)
    local ns = boot()
    for i = 1, n do
        local r = { start = mock.clock - i * 86400, played = 3600, startLevel = 20, endLevel = 20, stats = ns.Stats.New(), runs = {} }
        r.stop = r.start + 3600
        if fill then fill(r.stats, i, r, ns) end
        ns.char.sessions[i] = r
    end
    return ns, ns.History
end

local function run(ns, name, kind, honor, played)
    local r = { name = name, kind = kind, start = mock.clock, played = played or 1800, stats = ns.Stats.New() }
    r.stats.honor = honor or 0
    return r
end

local function text(fs) return plain(fs:GetText()) end

-- The records of the bars on screen, left to right.
local function shownBars(H)
    local list = {}
    for _, bar in ipairs(H.chart.bars) do if bar:IsVisible() then list[#list + 1] = bar end end
    return list
end
local function hover(frame) frame:GetScript("OnEnter")(frame); return plain(table.concat(mock.tooltip, "\n")) end
local function wheel(frame, delta) frame:GetScript("OnMouseWheel")(frame, delta) end

-- The lines under the big number in the left column.
local function lines(H)
    local list = {}
    for _, fs in ipairs(H.record.lines) do if fs:IsShown() then list[#list + 1] = text(fs) end end
    return table.concat(list, "\n")
end

local function clock(r) return date("%H:%M", r.start) end

local function cards(H)
    local list = {}
    for _, row in ipairs(H.runs.rows) do if row:IsVisible() and row.item.entry then list[#list + 1] = row end end
    return list
end

test("entries list current session first, then history with runs", function()
    local ns = withHistory()
    local e = ns.History:Entries()
    eq(e[1].kind, "session"); eq(e[1].current, true)
    eq(e[2].kind, "session"); eq(e[3].kind, "run"); eq(e[3].record.name, "The Deadmines")
end)

test("details include gold sources and notable items", function()
    local ns = withHistory(); local H = ns.History
    local old = ns.char.sessions[1]
    old.stats.gold.vendor = 500; old.stats.loot.notable = { "[Shiny Sword]" }; old.stats.loot.count = 1
    H:Toggle(); H:Select(2)
    H:SetTab("gold"); ok(listText(H.breakdown):find("Vendor | 100% | 5 |", 1, true), listText(H.breakdown))
    H:SetTab("loot"); eq(listText(H.breakdown), "Notable items | 1\n[Shiny Sword]"); eq(text(H.tabs.loot.value), "60/hr"); eq(text(H.tabs.loot.extra), "1 notable")
    H:SetPerHour(false); eq(text(H.tabs.loot.value), "1 item")
end)

test("the current session cannot be deleted; a closed one can", function() -- Review Focus 4
    local ns = withHistory()
    ns.History:Select(1); ns.History:DeleteSelected(); ns.History:DeleteRecord(ns.Session:Current())
    ok(ns.Session:Current()); eq(#ns.char.sessions, 1)
    ns.History:Select(2); ns.History:DeleteSelected()
    eq(#ns.char.sessions, 0)
end)

test("share sends the selected session or run", function()
    local ns = withHistory(); local H = ns.History
    H:Toggle(); H:Select(3); shareTo(H, "Say"); ok(mock.chatSent[1].msg:find("The Deadmines"))
    H:Select(2); local menu = mock.installMenu(); H.shareButton:Click(); eq(#mock.chatSent, 1)
    ok(menu.entries[1].text:find("^Taco Sesh — The Deadmines: 1m"), menu.entries[1].text); eq(menu.entries[#menu.entries].text, "Say")
end)

test("another character's history can be shown", function()
    local ns = withHistory()
    TacoSeshDB.characters["Alt-Stormrage"] = { class = "MAGE", level = 10, sessions = {} }
    ns.History:SetCharacter("Alt-Stormrage")
    eq(#ns.History:Entries(), 0)
end)

test("delete is off for the current session and hidden for runs", function()
    local ns = withHistory(); local H = ns.History
    H:Toggle()
    H:Select(1); eq(H.deleteButton:IsShown(), true); eq(H.deleteButton:IsEnabled(), false); ok(hover(H.deleteButton):find("playing can't be deleted"))
    H:Select(3); eq(H.deleteButton:IsShown(), false)
    H:Select(2); eq(H.deleteButton:IsShown(), true); eq(H.deleteButton:IsEnabled(), true)
end)

-- As in the game: showing a popup that is already open cancels the first one and reuses it.
local function popups()
    local open
    StaticPopup_Show = function(which, _, _, data)
        local info = StaticPopupDialogs[which]
        if open and info.OnCancel then info.OnCancel(open, open.data, "override") end
        open = { which = which, data = data }
        return open
    end
    return function() local popup = open; open = nil; StaticPopupDialogs[popup.which].OnAccept(popup, popup.data) end, function() return open end
end

test("delete asks for confirmation when popups exist", function()
    local ns = withHistory()
    local accept, open = popups()
    ns.History:Select(2); ns.History:DeleteSelected()
    eq(#ns.char.sessions, 1); eq(open().which, "TACOSESH_DELETE_SESSION")
    accept(); eq(#ns.char.sessions, 0)
end)

test("asking to delete twice still deletes the last one asked about", function()
    local ns, H = withSaved(3); local a, b, c = unpack(ns.char.sessions); local accept = popups()
    H:Toggle(); H:Select(2); H.deleteButton:Click(); H.deleteButton:Click(); H:Select(3); H.deleteButton:Click()
    H:Select(4); accept(); eq(#ns.char.sessions, 2); eq(ns.char.sessions[1], a); eq(ns.char.sessions[2], c); eq(H.selected.record, c)
end)

test("history window toggles and closes with escape", function()
    local ns = withHistory()
    ns.History:Toggle(); eq(ns.History.frame:IsShown(), true); eq(ns.History.frame:GetName(), "TacoSeshHistory")
    local found = false
    for _, n in ipairs(UISpecialFrames) do if n == "TacoSeshHistory" then found = true end end
    ok(found)
    ns.History:Toggle(); eq(ns.History.frame:IsShown(), false)
end)

---------------------------------------------------------------------------
test("opens on the newest session, the first time on the first stat it earned", function()
    local ns, H = withSaved(3, function(st) st.honor = 5 end)
    ns.Session:Current().stats.honor = 4; H:Toggle()
    eq(H.selected.record, ns.Session:Current()); eq(H.q.tab, "honor")
    ns.Session:Current().stats.xp.kill = 50; Tick(1); eq(H.q.tab, "honor") -- stays put while playing
end)

test("each tab switches the chart and the breakdown", function()
    local ns, H = withSaved(5, function(st, i)
        if i <= 2 then st.xp.kill = 100 end
        if i <= 3 then st.honor, st.honorKills = 10, 1 end
        if i <= 4 then st.gold.vendor = 100 end
        if i == 1 or i == 5 then st.rep[1] = { name = "Argent Dawn", net = 5 } end
        st.loot.count = i
    end)
    H:Toggle(); H:Select(2)
    for tab, want in pairs({ xp = { 2, "Where it came from", "2 of 6 sessions earned XP" }, honor = { 3, "Player kills", "3 of 6 sessions earned honor" },
        gold = { 4, "Earned", "4 of 6 sessions earned gold" }, rep = { 2, "Factions", "2 of 6 sessions earned this rep" }, loot = { 5, "Notable items", "5 of 6 sessions earned loot" } }) do
        H.tabs[tab]:Click()
        eq(#shownBars(H), want[1], tab); ok(listText(H.breakdown):find("^" .. want[2]), tab); eq(text(H.chart.heading), want[3], tab)
        eq(H.tabs[tab].active:IsShown(), true); eq(H.tabs.xp.active:IsShown(), tab == "xp")
    end
end)

test("bars run oldest to newest, and clicking one selects it", function()
    local ns, H = withSaved(3, function(st, i) st.honor = i * 10 end)
    H:Toggle(); H:Select(1); H:SetTab("honor"); local b = shownBars(H)
    eq(b[1].entry.record, ns.char.sessions[3]); eq(b[3].entry.record, ns.char.sessions[1])
    eq(b[1].on:IsShown(), false); eq(H.chart.arrow:IsShown(), false) -- the open session has no bar
    b[1]:Click(); eq(H.selected.record, ns.char.sessions[3]); eq(b[1].on:IsShown(), true); eq(H.chart.arrow:IsShown(), true)
    eq(text(b[1].value), "30"); eq(b[2].value:IsShown(), false); eq(text(H.record.number), "30"); ok(lines(H):find("Your best of 3 sessions with honor", 1, true), lines(H))
end)

test("bars are stacked by source", function()
    local ns, H = withSaved(1, function(st) st.xp.quest, st.xp.kill = 750, 250 end)
    H:Toggle(); H:Select(2); H:SetTab("xp"); local b = shownBars(H)[1]
    eq(b.parts[1]._height, 67.5); eq(b.parts[2]._height, 22.5); eq(b.parts[3]:IsShown(), false); eq(H.chart.legend[3]:IsShown(), true)
    H:SetTab("honor"); eq(H.chart.legend[1]:IsShown(), false)
end)

test("clicking a run switches the chart to runs, and the session's step goes back", function()
    local ns, H = withSaved(2, function(st) st.honor = 50 end)
    local first = ns.char.sessions[1]
    first.runs = { run(ns, "Alterac Valley", "battleground", 40), run(ns, "Stratholme", "dungeon") }
    H:Toggle(); H:Select(2); H:SetTab("honor")
    local at = clock(first.runs[1])
    local list = "Runs in this session | 2\nAlterac Valley | " .. at .. "  30m | 80/hr\nStratholme | " .. at .. "  30m | none\nOutside the runs | 0s | 10 in total"
    eq(listText(H.runs), list)
    cards(H)[1]:Click(); eq(H.q.scope, "runs"); eq(H.selected.record.name, "Alterac Valley"); eq(text(H.chart.heading), "1 of 2 runs earned honor"); eq(#shownBars(H), 1)
    eq(listText(H.runs), list); eq(cards(H)[1].item.on, true); eq(cards(H)[2].item.on, false)
    H.bar.back.session:Click(); eq(H.q.scope, "sessions"); eq(H.selected.record, first); eq(#shownBars(H), 2)
end)

test("the toggles switch scope and mode", function()
    local ns, H = withSaved(2, function(st) st.honor, st.honorKills = 50, 1 end)
    ns.char.sessions[2].played = 7200
    ns.char.sessions[1].runs = { run(ns, "Stratholme", "dungeon"), run(ns, "Alterac Valley", "battleground", 40) }
    H:Toggle(); H:Select(2); H:SetTab("honor")
    H.chart.scope.runs:Click(); eq(H.selected.record.name, "Alterac Valley"); H.chart.scope.sessions:Click(); eq(H.selected.record, ns.char.sessions[1])
    eq(text(H.record.number), "50"); H:Select(5); eq(text(H.record.number), "25"); H.chart.mode.total:Click(); eq(text(H.record.number), "50")
    eq(text(H.record.unit), "honor"); ok(lines(H):find("^Right at your usual"), lines(H)); eq(H.chart.mode.total.active:IsShown(), true)
    H.chart.mode.hour:Click(); eq(text(H.record.number), "25")
end)

test("runs of a range without any run says so", function()
    local ns, H = withSaved(1, function(st) st.honor = 5 end)
    H:Toggle(); H:Select(2); H:SetTab("honor"); H.chart.scope.runs:Click() -- greyed on a session without runs
    eq(H.selected.record, ns.char.sessions[1]); eq(H.q.scope, "sessions")
    H:GoRange(); H.chart.scope.runs:Click(); eq(H.q.scope, "runs")
    eq(text(H.chart.empty), "No dungeon or battleground runs here"); eq(#shownBars(H), 0)
    H.chart.scope.sessions:Click(); eq(#shownBars(H), 1); eq(H.chart.empty:IsShown(), false)
end)

test("more than 16 sessions scroll by wheel and arrows; the track shows only then", function()
    local ns, H = withSaved(40, function(st) st.honor = 5 end)
    H:Toggle(); H:Select(1); H:SetTab("honor"); local all = ns.char.sessions
    eq(#shownBars(H), 16); eq(H.chart.track:IsShown(), true); eq(shownBars(H)[16].entry.record, all[1])
    wheel(H.chart.plot, -1); eq(shownBars(H)[16].entry.record, all[5]); wheel(H.chart.plot, 1); wheel(H.chart.plot, 1); eq(shownBars(H)[16].entry.record, all[1])
    H.chart.older:Click(); eq(shownBars(H)[16].entry.record, all[9])
    for _ = 1, 9 do H.chart.older:Click() end; eq(shownBars(H)[1].entry.record, all[40])
    H.chart.newer:Click(); eq(shownBars(H)[16].entry.record, all[17])
    for i = 17, 40 do all[i] = nil end
    H:Refresh(); eq(H.chart.track:IsShown(), false); eq(#shownBars(H), 16)
end)

test("selection, tab, toggles and scroll survive refreshes", function()
    local ns, H = withSaved(40, function(st, i, r, ns)
        st.honor = 5; for k = 1, 30 do st.rep[k] = { name = "Faction " .. k, net = 100 - k } end
        for k = 1, 9 do r.runs[k] = { name = "Run " .. k, kind = "dungeon", start = r.start, played = 600, stats = ns.Stats.New() } end
    end)
    H:Toggle(); H:SelectEntry(H:Entries()[12]); H:SetTab("rep"); H:SetFaction(7); H:SetPerHour(false); H.chart.older:Click()
    wheel(H.breakdown.frame, -1); wheel(H.runs.frame, -1); wheel(H.runs.frame, -1)
    local function state()
        return table.concat({ tostring(H.selected.record), H.q.tab, tostring(H.q.faction), tostring(H.q.perHour), H.q.scope,
            tostring(shownBars(H)[1].entry.record), listText(H.breakdown), listText(H.runs) }, "/")
    end
    local before = state()
    H:Refresh(); eq(state(), before); Tick(5); eq(state(), before)
    ns:Fire("RUN_CHANGED"); ns:Fire("SESSION_CHANGED"); eq(state(), before)
    ns.Session:Current().stats.rep[7] = { name = "Faction 7", net = 1 } -- a new bar at the newest end
    Tick(1); eq(state(), before)
end)

test("closing the current session keeps it selected", function()
    local ns, H = withSaved(1); local s = ns.Session:Current(); s.stats.honor = 5; Tick(60)
    H:Toggle(); ns.Session:NewSession(); eq(H.selected.record, s); eq(H.selected.current, false); eq(H.deleteButton:IsEnabled(), true)
end)

test("after a delete the next session in the list is selected", function()
    local ns, H = withSaved(3); local a, b, c = unpack(ns.char.sessions)
    H:Toggle(); H:Select(3); eq(H.selected.record, b); H.deleteButton:Click(); eq(H.selected.record, c)
    H.deleteButton:Click(); eq(H.selected.record, a) -- it was the last one
end)

test("a refresh makes no new frames", function()
    local ns, H = withSaved(60, function(st, i, r, ns)
        st.honor, st.xp.kill, st.gold.loot, st.loot.count = i, i, i, 60
        for k = 1, 50 do st.loot.notable[k] = "[Item " .. k .. "]"; st.rep[k] = { name = "F" .. k, net = k } end
        r.runs[1] = { name = "Run", kind = "dungeon", start = r.start, played = 600, stats = ns.Stats.New() }
    end)
    H:Toggle(); local made = mock.created
    for _, tab in ipairs({ "xp", "honor", "gold", "rep", "loot" }) do H:SetTab(tab); H.chart.older:Click(); H:Select(3); H:Select(2) end
    H:SetPerHour(false); Tick(3); H:SetCharacter("nobody"); H:SetCharacter(ns.playerKey); eq(mock.created, made)
end)

test("the usual line agrees with the percentage, and explains itself", function()
    local ns, H = withSaved(2, function(st, i) st.honor = i == 1 and 300 or 100 end)
    H:Toggle(); H:Select(2); H:SetTab("honor")
    eq(text(H.chart.usual.value), "200"); ok(lines(H):find("^50%% above usual"), lines(H)); ok(hover(H.chart.usual):find("Your usual: 200 an hour", 1, true))
    ns.char.sessions[2].stats.honor = 0; H:Refresh(); eq(H.chart.usual:IsShown(), false); eq(H.chart.line:IsShown(), false)
end)

test("a short session is drawn at full height with a break", function()
    local ns, H = withSaved(2, function(st, i, r) st.honor = 100; if i == 1 then r.played = 300 end end)
    H:Toggle(); H:Select(3); H:SetTab("honor"); local b = shownBars(H)
    eq(b[1].broken:IsShown(), false); eq(b[2].broken:IsShown(), true); eq(text(b[2].value), "1.2k"); eq(b[2].parts[1]._height, 90); ok(b[1].parts[1]._height < 90) -- the usual, above the long one, is in the scale
    ok(b[2].stack:GetAlpha() < b[1].stack:GetAlpha()); ok(hover(b[2]):find("doesn't set the scale"))
end)

test("a reputation loss hangs below the zero line", function()
    local ns, H = withSaved(2, function(st, i) st.rep[1] = { name = "Booty Bay", net = i == 1 and -100 or 300 } end)
    H:Toggle(); H:Select(2); H:SetTab("rep"); local b = shownBars(H)
    local function near(a, b) ok(math.abs(a - b) < 0.001, a .. " is not " .. b) end
    near(b[1].parts[1]._height, 67.5); near(b[2].parts[1]._height, 22.5); near(H.chart.zero, 22.5); eq(text(b[2].value), "-100")
    ok(b[2].parts[1]._color[1] > 0.6 and b[2].parts[1]._color[2] < 0.4); eq(lines(H), "") -- a loss has no percentage and no rank
end)

test("clicking a faction or picking one from the menu switches the chart", function()
    local ns, H = withSaved(2, function(st, i)
        st.rep[1] = { name = "Argent Dawn", net = 50 }; if i == 1 then st.rep[2] = { name = "Booty Bay", net = 90 } end
    end)
    H:Toggle(); H:Select(2); H.tabs.rep:Click(); eq(H.q.faction, 2); eq(#shownBars(H), 1); eq(text(H.chart.faction.label), "Booty Bay")
    for _, row in ipairs(H.breakdown.rows) do if row:IsVisible() and text(row.label) == "Argent Dawn" then row:Click(); break end end
    eq(H.q.faction, 1); eq(#shownBars(H), 2)
    H.chart.faction:Click(); eq(H.q.faction, 2) -- no menu API: the next one
    H:SetTab("xp"); eq(H.chart.faction:IsShown(), false)
end)

test("items show their tooltip and link to chat on shift-click", function()
    local ns, H = withSaved(1, function(st) st.loot.count = 50; for i = 1, 50 do st.loot.notable[i] = "[Item " .. i .. "]" end end)
    H:Toggle(); H:Select(2); H:SetTab("loot"); local row = H.breakdown.rows[2]
    ok(hover(row):find("item [Item 1]", 1, true))
    local linked; ChatFrameUtil = { InsertLink = function(l) linked = l end }
    IsModifiedClick = function() return false end; row:Click(); eq(linked, nil)
    IsModifiedClick = function(what) return what == "CHATLINK" end; row:Click(); eq(linked, "[Item 1]")
    ChatFrameUtil = nil; ChatEdit_InsertLink = function(l) linked = l end; wheel(H.breakdown.frame, -1); row:Click(); eq(linked, "[Item 2]")
    ChatEdit_InsertLink, IsModifiedClick = nil, nil
    for _ = 1, 60 do wheel(H.breakdown.frame, -1) end; ok(listText(H.breakdown):find("%[Item 50%]$"))
end)

test("an open tooltip follows the refresh", function()
    local ns, H = withSaved(0); local s = ns.Session:Current(); s.played, s.stats.honor = 3600, 100
    H:Toggle(); local bar = shownBars(H)[1]; ok(hover(bar):find("Honor: 100/hr", 1, true))
    s.stats.honor = 200; H:Refresh(); ok(GameTooltip:IsOwned(bar)); ok(table.concat(mock.tooltip, "\n"):find("Honor: 200/hr", 1, true))
    bar:GetScript("OnLeave")(bar); eq(GameTooltip:IsShown(), false); H:Refresh(); eq(GameTooltip:IsShown(), false)
end)

test("text that is cut off shows in full in a tooltip", function()
    local ns, H = withSaved(1)
    ns.char.sessions[1].runs = { run(ns, ("Very long farm name "):rep(5), "manual") }
    H:Toggle(); H:Select(2); ok(hover(H.runs.rows[2]):find(("Very long farm name "):rep(5), 1, true))
    H:Select(3); ok(hover(H.record.host):find(("Very long farm name "):rep(5), 1, true))
    H:Select(2); GameTooltip:Hide(); hover(H.record.host); eq(GameTooltip:IsShown(), false)
end)

test("the character menu lists everyone with their session count", function()
    local ns, H = withSaved(2)
    TacoSeshDB.characters["Alt-"] = { class = "HUNTER", level = 10, sessions = {} }
    local items = {}
    MenuUtil = { CreateContextMenu = function(_, build) build(nil, { CreateButton = function(_, t, fn) items[#items + 1] = { t = plain(t), fn = fn } end }) end }
    H:Toggle(); eq(text(H.bar.character.label), "Vann  Level 20"); H.bar.character:Click()
    eq(items[1].t, "All characters"); eq(items[2].t, "Alt  Level 10, no sessions"); eq(items[3].t, "Vann  Level 20, 3 sessions")
    items[2].fn(); eq(H:CharacterKey(), "Alt-"); eq(text(H.bar.character.label), "Alt  Level 10")
    MenuUtil = nil; H.bar.character:Click(); eq(H:CharacterKey(), ns.playerKey) -- no menu API: the next one
    EasyMenu = function(menu) items = menu end; H.bar.character:Click(); eq(#items, 3); items[2].func(); eq(H:CharacterKey(), "Alt-")
end)

test("a character without sessions gets the empty message", function()
    local ns, H = withSaved(2); TacoSeshDB.characters["Alt-"] = { sessions = {} }
    H:Toggle(); eq(H.content:IsShown(), true); eq(H.empty:IsShown(), false)
    H:SetCharacter("Alt-"); eq(H.content:IsShown(), false); eq(H.empty:IsShown(), true); H:ShareMenu(); eq(#mock.chatSent, 0)
    H:DeleteSelected(); H:SetTab("gold"); H:SetScope("runs"); H:ScrollChart(1); H:SetCharacter(ns.playerKey); eq(H.content:IsShown(), true); eq(H.q.scope, "sessions")
end)

test("the tooltip of a tab names the faction and gives both numbers", function()
    local ns, H = withSaved(1, function(st) st.rep[1] = { name = "Argent Dawn", net = 1260 } end)
    ns.char.sessions[1].played = 7200; H:Toggle(); H:Select(2)
    eq(hover(H.tabs.rep), "Reputation: Argent Dawn\n630 an hour\n1,260 in total")
end)

test("the runs toggle still works once a first run has started", function()
    local ns, H = withSaved(0); H:Toggle(); H:SetTab("honor"); H.chart.scope.runs:Click(); eq(H.selected.kind, "session"); eq(H.q.scope, "sessions")
    ns.Session:StartRun("Alterac Valley", "battleground"); local r = ns.Session:ActiveRun(); r.played, r.stats.honor = 1200, 50
    H:Refresh(); H.chart.scope.runs:Click(); eq(H.selected.record, r); eq(#shownBars(H), 1); eq(H.chart.arrow:IsShown(), true)
    H:GoRange(); H.chart.scope.runs:Click(); eq(H.q.scope, "runs"); eq(#shownBars(H), 1)
end)

test("clicking the open tab keeps the chart's place and the faction", function()
    local ns, H = withSaved(40, function(st) st.rep[1] = { name = "A", net = 9 }; st.rep[2] = { name = "B", net = 5 } end)
    H:Toggle(); H:Select(2); H:SetTab("rep"); H:SetFaction(2); H.chart.older:Click(); local first = shownBars(H)[1].entry.record
    H.tabs.rep:Click(); eq(H.q.faction, 2); eq(shownBars(H)[1].entry.record, first)
end)

test("the window can be dragged by its bars and rows", function()
    local ns, H = withSaved(1, function(st) st.honor = 5 end); H:Toggle(); H:Select(2); H:SetTab("honor")
    local moving = 0; H.frame.StartMoving = function() moving = moving + 1 end; H.frame.StopMovingOrSizing = function() moving = moving + 10 end
    for _, f in ipairs({ shownBars(H)[1], H.breakdown.rows[1], H.runs.rows[1], H.record.host }) do
        f:GetScript("OnDragStart")(f); f:GetScript("OnDragStop")(f)
    end
    eq(moving, 44)
end)

-- Three sessions with runs; the middle one has two, one of them without honor.
local function withRuns()
    local ns, H = withSaved(3, function(st) st.honor = 50 end)
    local s = ns.char.sessions
    s[1].runs = { run(ns, "Warsong Gulch", "battleground", 10) }
    s[2].runs = { run(ns, "Stratholme", "dungeon"), run(ns, "Alterac Valley", "battleground", 40) }
    s[3].runs = { run(ns, "Arathi Basin", "battleground", 90) }
    H:Toggle(); H:Select(4); H:SetTab("honor")
    eq(H.selected.record, s[2])
    return ns, H, s
end
local function names(H)
    local list = {}
    for i, bar in ipairs(shownBars(H)) do list[i] = bar.entry.record.name end
    return table.concat(list, ", ")
end

test("a run opened from its session shows all runs of the range, with the open one lit", function()
    local ns, H, s = withRuns()
    cards(H)[2]:Click()
    eq(names(H), "Arathi Basin, Alterac Valley, Warsong Gulch"); eq(text(H.chart.heading), "3 of 4 runs earned honor")
    local b = shownBars(H)
    eq(b[2].on:IsShown(), true); eq(b[1].on:IsShown(), false); eq(H.chart.arrow:IsShown(), true); eq(H.chart.scope.runs.active:IsShown(), true)
    b[1]:Click(); eq(H.selected.record, s[3].runs[1]); eq(names(H), "Arathi Basin, Alterac Valley, Warsong Gulch"); eq(shownBars(H)[1].on:IsShown(), true)
    H:SetPerHour(false); Tick(2); eq(names(H), "Arathi Basin, Alterac Valley, Warsong Gulch"); eq(text(shownBars(H)[1].value), "90")
    H:SetTab("gold"); eq(#shownBars(H), 0); eq(text(H.chart.empty), "None of these 4 runs have a farm value")
    H:SetGold("gold"); eq(text(H.chart.empty), "None of these 4 runs earned gold")
end)

test("a run of under a minute opened from its session says why it has no bar", function()
    local ns, H = withSaved(1, function(st) st.honor = 5 end)
    ns.char.sessions[1].runs = { run(ns, "Stratholme", "dungeon", 3, 20) }
    H:Toggle(); H:Select(2); H:SetTab("honor"); cards(H)[1]:Click()
    eq(#shownBars(H), 0); eq(text(H.chart.empty), "Less than a minute of active play, too soon for a rate")
end)

test("the chart is not stuck on a session that was deleted or left behind", function()
    local ns, H, s = withRuns()
    cards(H)[1]:Click(); ns.History:DeleteRecord(s[2])
    eq(H.sub.kind, "range"); eq(H.q.scope, "sessions"); H.chart.scope.runs:Click(); eq(names(H), "Arathi Basin, Warsong Gulch")
    shownBars(H)[1]:Click(); H:SetCharacter(ns.playerKey); eq(H.sub.kind, "range"); H:SetTab("honor"); H.chart.scope.runs:Click(); eq(#shownBars(H), 2)
end)

---------------------------------------------------------------------------
-- Older, Newer and the menus of the "Showing" line
---------------------------------------------------------------------------
test("the arrows step through every session, also those without the stat", function()
    local ns, H = withSaved(3, function(st, i) if i ~= 2 then st.honor = 50 end end)
    H:Toggle(); H:Select(1); H:SetTab("honor"); local all, p = ns.char.sessions, H.bar
    eq(p.newer:IsEnabled(), false); eq(p.older:IsEnabled(), true)
    for i = 1, 3 do p.older:Click(); eq(H.selected.record, all[i]); eq(H.q.tab, "honor") end
    eq(p.older:IsEnabled(), false); eq(p.newer:IsEnabled(), true); p.older:Click(); eq(H.selected.record, all[3])
    p.newer:Click(); eq(H.selected.record, all[2]); p.newer:Click(); p.newer:Click(); eq(H.selected.record, ns.Session:Current())
end)

test("with a run open the arrows step through the runs, also into other sessions", function()
    local ns, H = withSaved(3, function(st) st.honor = 50 end)
    local all = ns.char.sessions
    all[2].runs = { run(ns, "Alterac Valley", "battleground", 40), run(ns, "Stratholme", "dungeon") }
    all[3].runs = { run(ns, "Arathi Basin", "battleground", 90) }
    H:Toggle(); H:SetTab("honor"); H.bar.older:Click(); eq(H.selected.record, all[2])
    cards(H)[2]:Click(); eq(H.selected.record, all[2].runs[2])
    H.bar.older:Click(); eq(H.selected.record, all[2].runs[1]); eq(H.q.scope, "runs")
    H.bar.older:Click(); eq(H.selected.record, all[3].runs[1]); eq(#shownBars(H), 2)
    eq(H.bar.older:IsEnabled(), false); eq(hover(H.bar.older), "This is the oldest run here")
    H.bar.back.session:Click(); eq(H.selected.record, all[3]); eq(H.q.scope, "sessions")
end)

test("the session menu lists them all and opens one", function()
    local ns, H = withSaved(3, function(st, i) if i == 1 then st.xp.kill = 5 end end)
    local s = ns.char.sessions
    s[2].runs = { run(ns, "Blackrock Spire", "dungeon"), run(ns, "Blackrock Spire", "dungeon") }
    s[3].runs = { run(ns, "Blackrock Spire", "dungeon"), run(ns, "Stratholme", "dungeon") }
    local items = {}
    MenuUtil = { CreateContextMenu = function(_, build) items = {}; build(nil, { CreateButton = function(_, t, fn) items[#items + 1] = { t = plain(t), fn = fn } end }) end }
    H:Toggle(); H:Select(1); local step = H.bar.steps.session
    ok(text(step.label):find("^today %d%d:%d%d, Level 20"), text(step.label)); step.pick:Click(); eq(#items, 4)
    ok(items[1].t:find("^Today %d%d:%d%d  Level 20")); ok(items[2].t:find("^Yesterday %d%d:%d%d  Hunting  1h")); ok(items[3].t:find("Blackrock Spire x2", 1, true)); ok(items[4].t:find("Blackrock Spire + Stratholme", 1, true))
    ok(items[3].t:find("^" .. ns.HistoryData.Day(H:Entries()[3]):gsub("%p", "%%%0")))
    items[3].fn(); eq(H.selected.record, s[2]); ok(text(step.label):find("Blackrock Spire x2, 1h", 1, true), text(step.label))
    step.pick:Click(); local gone = items[4].fn; ns.History:DeleteRecord(s[3]); gone(); eq(H.selected.record, s[2]) -- deleted while the menu was open
    MenuUtil = nil
end)

test("picking an old session scrolls the chart to it, or to its date", function()
    local ns, H = withSaved(40, function(st, i) if i ~= 30 then st.honor = 5 end end)
    H:Toggle(); H:SetTab("honor"); local s = ns.char.sessions
    local function pick(record) H:SelectEntry(H:View().byRecord[record]) end
    local function shows(record) for _, b in ipairs(shownBars(H)) do if b.entry.record == record then return true end end return false end
    pick(s[35]); eq(shows(s[35]), true); pick(s[1]); eq(shows(s[1]), true)
    pick(s[30]); eq(H.selected.record, s[30]); eq(shows(s[29]), true); eq(shows(s[31]), true)
    local function first() return shownBars(H)[1].entry.record end
    local before = first(); wheel(H.chart.plot, 1); local after = first(); ok(after ~= before); Tick(2); eq(first(), after) -- scrolling away still works
end)

test("a run with a damaged name doesn't break the session's step", function()
    local ns, H = withSaved(1); ns.char.sessions[1].runs = { run(ns, {}, "dungeon") }
    H:Toggle(); ok(text(H.bar.steps.session.label):find("^yesterday "), text(H.bar.steps.session.label))
end)

local function withRuns()
    return withSaved(1, function(st, i, r, ns)
        st.honor = 200
        r.runs[1] = run(ns, "Deadmines", "dungeon", 100)
        r.runs[2] = run(ns, "Deadmines", "dungeon", 300)
        r.runs[1].bosses = { map = 36, since = 0, kills = { e2741 = { name = "Rhahk'Zor", at = 65, on = 65 } } }
        r.runs[1].stop, r.runs[2].stop = r.stop, r.stop
    end)
end

test("a run has a second page for its place and bosses", function()
    local ns, H = withRuns()
    H:Toggle(); H:Select(2); H:SetTab("honor")
    eq(H.pages.breakdown:IsShown(), true); eq(H.pages.zones:IsShown(), true); eq(H.pages.run:IsShown(), false) -- a session
    H:Select(3)
    eq(H.pages.breakdown:IsShown(), true); eq(H.pages.run:IsShown(), true); eq(H.pages.breakdown.active:IsShown(), true); eq(H.pages.zones:IsShown(), false)
    ok(listText(H.breakdown):find("^Player kills"), listText(H.breakdown))
    H.pages.run:Click()
    eq(H.pages.run.active:IsShown(), true); ok(listText(H.breakdown):find("^This run"), listText(H.breakdown))
    ok(listText(H.breakdown):find("Rhahk'Zor | 1:05", 1, true), listText(H.breakdown))
    -- Longer than the area: the lifetime figures are a scroll away.
    ok(not listText(H.breakdown):find("Best time", 1, true), listText(H.breakdown)); eq(H.breakdown.thumb:IsShown(), true)
    H.breakdown.frame:GetScript("OnMouseWheel")(H.breakdown.frame, -20)
    ok(listText(H.breakdown):find("Best time", 1, true), listText(H.breakdown))
    H:Select(4); ok(listText(H.breakdown):find("^This run"), listText(H.breakdown)) -- the choice stays, from the top
    H:SetTab("xp"); ok(listText(H.breakdown):find("^This run"))
    H:Select(2); eq(H.pages.run:IsShown(), false); ok(not listText(H.breakdown):find("^This run"))
    H:Select(3); eq(H.pages.run.active:IsShown(), true)
    H:Toggle(); H:Toggle(); H:Select(3); eq(H.pages.breakdown.active:IsShown(), true) -- a fresh window starts on the breakdown
end)

test("a long owner is shortened in the heading over all of a place's runs", function()
    local ns, H = withRuns()
    ns.char.name = "Bartholomew Featherstonehaugh the Unrelenting"
    H:Toggle(); H:SetCharacter("*"); H:Select(3); H.pages.run:Click()
    H.breakdown.frame:GetScript("OnMouseWheel")(H.breakdown.frame, -20)
    local head
    for _, row in ipairs(H.breakdown.rows) do
        if row:IsShown() and text(row.label):find("^All ") then head = row end
    end
    ok(head, listText(H.breakdown))
    ok(text(head.label):find("...'s Deadmines runs", 1, true), text(head.label)); eq(head.label:IsTruncated(), false)
    ok(hover(head):find(ns.char.name, 1, true), hover(head))
end)

test("a run's comparison names the place and may take two lines", function()
    local ns, H = withRuns()
    H:Toggle(); H:Select(3); H:SetTab("honor")
    ok(lines(H):find("^50%% below your usual Deadmines"), lines(H)); eq(text(H.chart.usual.value), "400")
    ok(H.record.lines[1]._height >= 15)
    ns.char.sessions[1].runs[1].name = "Scarlet Monastery"; ns.char.sessions[1].runs[1].bosses = { map = 189, kills = {} }
    H:Refresh(); eq(text(H.record.lines[1]), "No other Scarlet Monastery (wing unknown) run with honor yet")
    eq(H.record.lines[1]._height, 30); eq(H.chart.usual:IsShown(), false)
end)
