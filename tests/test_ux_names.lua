-- One name per session: the "Showing" line, left column, chart hover, share text and export.
local DAY = 86400

local function text(fs) return plain(fs:GetText()) end
local function hover(frame) frame:GetScript("OnEnter")(frame); return plain(table.concat(mock.tooltip, "\n")) end
local function has(s, what) ok(s:find(what, 1, true), "no \"" .. what .. "\" in:\n" .. s) end

local function run(ns, name, kind, played, xp, result)
    local r = { name = name, kind = kind, start = mock.clock, stop = mock.clock, played = played or 600, away = 0, stats = ns.Stats.New(), result = result }
    r.stats.xp.kill = xp or 0
    return r
end

-- A session of `played` seconds with these runs. `f`: quest and kill XP, l1, l2, start.
local function session(ns, played, runs, f)
    f = f or {}
    local start = f.start or mock.clock - DAY
    local s = { start = start, stop = start + played, played = played, away = 0, startLevel = f.l1 or 20, endLevel = f.l2 or f.l1 or 20,
        stats = ns.Stats.New(), runs = runs or {} }
    s.stats.xp.quest, s.stats.xp.kill = f.quest or 0, f.kill or 0
    for _, r in ipairs(s.runs) do s.stats.xp.kill = s.stats.xp.kill + r.stats.xp.kill end
    return s
end

local function titleOf(build)
    local ns = boot()
    return ns.HistoryData.Title({ kind = "session", record = build(ns) })
end

local function av(ns, ...) return run(ns, "Alterac Valley", "battleground", ...) end
local function mines(ns, ...) return run(ns, "Deadmines", "dungeon", ...) end
local function stockade(ns, ...) return run(ns, "Stockade", "dungeon", ...) end

test("one place is named, with the number of runs there", function()
    eq(titleOf(function(ns) return session(ns, 700, { av(ns) }) end), "Alterac Valley")
    eq(titleOf(function(ns) return session(ns, 2000, { av(ns), av(ns), av(ns) }) end), "Alterac Valley x3")
end)

test("a match split over two runs counts once", function()
    eq(titleOf(function(ns) return session(ns, 1200, { av(ns, 600, 0, "split"), av(ns, 600, 0, "win") }) end), "Alterac Valley")
end)

test("two places are both named, more are told by their kinds", function()
    eq(titleOf(function(ns) return session(ns, 1200, { mines(ns), stockade(ns) }) end), "Deadmines + Stockade")
    eq(titleOf(function(ns) return session(ns, 1800, { mines(ns), stockade(ns), run(ns, "Gnomeregan", "dungeon") }) end), "Dungeons")
    eq(titleOf(function(ns) return session(ns, 1800, { mines(ns), stockade(ns), av(ns) }) end), "Dungeons + battlegrounds")
end)

test("mostly something else: that comes first", function()
    eq(titleOf(function(ns) return session(ns, 10800, { mines(ns, 1200, 100) }, { quest = 500 }) end), "Questing + Deadmines")
    eq(titleOf(function(ns) return session(ns, 10800, { mines(ns, 1200, 100) }, { kill = 500 }) end), "Hunting + Deadmines")
    eq(titleOf(function(ns) return session(ns, 10800, { mines(ns), stockade(ns), av(ns) }, { quest = 500 }) end), "Questing + dungeons + battlegrounds")
end)

test("no XP outside the runs, or runs for half of the time, leaves the runs alone", function()
    eq(titleOf(function(ns) return session(ns, 10800, { mines(ns, 1200, 100) }) end), "Deadmines")
    eq(titleOf(function(ns) return session(ns, 2400, { mines(ns, 1200, 100) }, { quest = 500 }) end), "Deadmines")
    -- Time away doesn't count: 20 of 30 active minutes.
    eq(titleOf(function(ns)
        local s = session(ns, 10800, { mines(ns, 1200, 100) }, { quest = 500 }); s.away = 9000
        return s
    end), "Deadmines")
end)

test("without automatic runs: what was done, and the level reached", function()
    eq(titleOf(function(ns) return session(ns, 600, {}, { quest = 5 }) end), "Questing")
    eq(titleOf(function(ns) return session(ns, 600, { run(ns, "Herbs", "manual") }, { kill = 5 }) end), "Hunting")
    eq(titleOf(function(ns) return session(ns, 600, {}, { quest = 5, l1 = 22, l2 = 23 }) end), "Questing, reached level 23")
    eq(titleOf(function(ns) return session(ns, 600, {}, { l1 = 22, l2 = 23 }) end), "Reached level 23")
    eq(titleOf(function(ns) return session(ns, 600, {}) end), "Level 20")
end)

-- Three battlegrounds and half an hour in town, from today 20:11.
local function evening(ns)
    local now = mock.clock
    local start = now - tonumber(date("%H", now)) * 3600 - tonumber(date("%M", now)) * 60 - tonumber(date("%S", now)) + 20 * 3600 + 11 * 60
    return session(ns, 5640, { av(ns, 1240), av(ns, 1240), av(ns, 1240) }, { start = start })
end

local function opened(build)
    local ns = boot()
    mock.clock = mock.clock - tonumber(date("%H", mock.clock)) * 3600 + 23 * 3600
    ns.char.sessions[1] = build(ns)
    local H = ns.History
    H:Toggle(); H:Select(2)
    return ns, H
end

test("the session step says it is a session, and when it started", function()
    local _, H = opened(evening)
    local step = H.bar.steps.session
    eq(text(step.label), "Session: today 20:11, Alterac Valley x3, 1h 34m")
    eq(step.full, nil); eq(step.label:IsTruncated(), false)
end)

test("the open list has the start time without the prefix", function()
    local ns, H = opened(evening)
    local menu = mock.installMenu()
    H.bar.steps.session.pick:Click()
    local row = plain(menu.entries[2].text)
    ok(row:find("Today 20:11", 1, true) and row:find("Alterac Valley x3", 1, true), row)
    ok(not row:find("Session:", 1, true), row)
end)

local FIRST = "Blackrock Depths of Very Great Length Under the Burning Mountain of the Dark Iron"
local SECOND = "Lower Blackrock Spire and Far Beyond the Uppermost Halls of the Black Dragonflight"

test("a name that doesn't fit is cut in the line, and is whole on hover, in every theme", function()
    local ns, H = opened(function(ns)
        local s = evening(ns)
        s.runs = { run(ns, FIRST, "dungeon", 2000), run(ns, SECOND, "dungeon", 2000) }
        return s
    end)
    local title = FIRST .. " + " .. SECOND
    for _, theme in ipairs(ns.Theme:List()) do
        ns.Theme:SetTheme(theme.key)
        local step, key = H.bar.steps.session, theme.key
        ok(step.label:IsTruncated(), key .. ": long enough to be cut")
        ok(step.label._width + 16 == step._width, key .. ": the label stays in the step")
        has(hover(step), "Session: today 20:11, " .. title); has(hover(step), title .. ", 1h 34m")
        ok(step._points[1][2] + step._width + 19 <= H.bar.older._points[1][2], key .. ": the step ends before Older")
        if H.record.title:GetStringWidth() > 2 * H.record.title._width then has(hover(H.record.host), title) end
        for tab, b in pairs(H.tabs) do ok(b.value:GetStringWidth() <= b.value._width, key .. ": the " .. tab .. " tab") end
        local cards = 0
        for _, row in ipairs(H.runs.rows) do
            if row:IsVisible() and row.item.entry then
                cards = cards + 1
                ok(row.label._points[1][2] + row.label._width <= row.value._points[1][2], key .. ": the card's name")
                has(hover(row), row.item.entry.record.name)
            end
        end
        eq(cards, 2, key)
    end
end)

test("the count of a long place is whole on hover", function()
    local long = "The Temple of the Very Long Name Beneath the Deep Green Swamp of Endless Sorrows"
    local _, H = opened(function(ns)
        local s = evening(ns)
        s.runs = { run(ns, long, "dungeon", 2000), run(ns, long, "dungeon", 2000), run(ns, long, "dungeon", 1000) }
        return s
    end)
    local step = H.bar.steps.session
    ok(step.label:IsTruncated()); has(hover(step), long .. " x3, 1h 34m")
end)

test("the steps leave room for Older and Newer, and the top row for Export", function()
    local _, H = opened(evening)
    local b = H.bar
    local pick = b.steps.session.pick
    ok(pick._points[1][2] + pick._width <= b.older._points[1][2], "the steps end at " .. (pick._points[1][2] + pick._width))
    ok(b.older._points[1][2] + b.older._width <= b.newer._points[1][2]); ok(b.newer._points[1][2] + b.newer._width <= 780)
    ok(b.character._points[1][2] + b.character._width < b.range._points[1][2]); ok(b.range._points[1][2] + b.range._width < b.what._points[1][2])
    ok(b.what._points[1][2] + b.what._width < b.export._points[1][2])
end)

test("the left column, chart hover, share text and export use the same name", function()
    local ns, H = opened(evening)
    eq(text(H.record.title), "Alterac Valley x3")
    for _, bar in ipairs(H.chart.bars) do
        if bar:IsShown() and bar.entry.record == ns.char.sessions[1] then has(hover(bar), "Alterac Valley x3") end
    end
    shareTo(H, "Say")
    ok(mock.chatSent[1].msg:find("^Taco Sesh — Alterac Valley x3: 1h34m"), mock.chatSent[1].msg)
    local out = ns.Export.Make(ns.Export.Collect(ns.Export.Spec()), "sessions")
    has(table.concat(out.lines, "\n"), "\tAlterac Valley x3\t")
end)

local function longNamed(daysAgo)
    local ns = boot(function(m) m.playerName = "Bramblewick Longbottom-Thistlewood" end)
    mock.clock = mock.clock - tonumber(date("%H", mock.clock)) * 3600 + 23 * 3600
    ns.char.sessions[1] = evening(ns)
    ns.char.sessions[1].start = mock.clock - daysAgo * DAY
    return ns, ns.History
end

test("a long character name stays in its dropdown, and the session step stays whole", function()
    local ns, H = longNamed(9)
    H:Toggle(); H:Select(2)
    for _, theme in ipairs(ns.Theme:List()) do
        ns.Theme:SetTheme(theme.key)
        local c, step = H.bar.character, H.bar.steps.session
        ok(c._width <= 194, theme.key .. ": the dropdown is " .. c._width)
        has(hover(c), "Bramblewick Longbottom-Thistlewood  Level 20")
        eq(step.label:IsTruncated(), false, theme.key); ok(text(step.label):find("^Session: .+, Alterac Valley x3, 1h 34m$"), text(step.label))
    end
end)

test("an older session is told by its day and time", function()
    local ns, H = longNamed(20)
    H:Toggle(); H:Select(2)
    local label = H.bar.steps.session.label
    ok(label:GetStringWidth() <= label._width, "too wide: " .. text(label))
    local e = H.selected
    eq(text(label), "Session: " .. ns.HistoryData.When(e) .. ", Alterac Valley x3, 1h 34m")
    local t = ns.char.sessions[1].start
    ok(text(label):find(date("%b ", t) .. tonumber(date("%d", t)) .. " ", 1, true), text(label))
end)

test("with all characters the name gives way, also when the client measures a cut text as cut", function()
    local ns, H = longNamed(20)
    TacoSeshDB.characters["Alt-Stormrage"] = { class = "MAGE", level = 10, sessions = {} }
    H:Toggle()
    local label = H.bar.steps.session.label
    local measure = label.GetStringWidth
    label.GetStringWidth = function(self)
        local w = measure(self)
        if (self._width or 0) > 0 then return math.min(w, self._width) end
        return w
    end
    H:SetCharacter("*"); H:SelectEntry(H:View().byRecord[ns.char.sessions[1]])
    ok(measure(label) <= label._width, "too wide: " .. text(label))
    ok(text(label):find("^Bramble.*Alterac Valley x3, 1h 34m$"), text(label))
end)
