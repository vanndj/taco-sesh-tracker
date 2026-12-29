-- The history window's controls: action buttons, scroll bars that can be dragged, which record and
-- stat it opens on, and short gold.
local function saved(n, fill, live)
    local ns = boot()
    for i = 1, n do
        local r = { start = mock.clock - i * 86400, played = 3600, startLevel = 20, endLevel = 20, stats = ns.Stats.New(), runs = {} }
        r.stop = r.start + 3600
        r.stats.xp.kill = 1000
        if fill then fill(r.stats, i, r, ns) end
        ns.char.sessions[i] = r
    end
    if live then live(ns.Session:Current(), ns) end
    return ns, ns.History
end

local function press(thumb) thumb:GetScript("OnMouseDown")(thumb, "LeftButton") end
local function release(thumb) thumb:GetScript("OnMouseUp")(thumb, "LeftButton") end
local function dragTo(thumb, dx, dy)
    mock.cursor = { mock.cursor[1] + dx, mock.cursor[2] + dy }
    local update = thumb:GetScript("OnUpdate")
    if update then update(thumb, 0.02) end
end

test("short gold has one decimal up to 9.9g, and is cut off, never rounded up", function()
    local D = boot().HistoryData
    for copper, want in pairs({ [9950] = "99s", [9949] = "99s", [10000] = "1g", [10400] = "1g", [10600] = "1g", [11000] = "1.1g", [53000] = "5.3g",
        [99499] = "9.9g", [99500] = "9.9g", [100000] = "10g", [126000] = "12g", [-53000] = "-5.3g", [-126000] = "-12g", [4500] = "45s", [7] = "7c", [0] = "0" }) do
        eq(D.Short("gold", copper), want, copper)
    end
end)

test("the wheel moves the chart four bars a notch", function()
    local _, H = saved(40)
    H:Toggle(); H:Select(2)
    local plot = H.chart.plot
    plot:GetScript("OnMouseWheel")(plot, -1); eq(H.chart.offset, 4)
    plot:GetScript("OnMouseWheel")(plot, 1); eq(H.chart.offset, 0)
end)

test("the chart's scroll bar can be dragged to the oldest bars and back", function()
    local _, H = saved(40)
    H:Toggle(); H:Select(2)
    local thumb = H.chart.track.thumb
    press(thumb); dragTo(thumb, -2000, 0); eq(H.chart.offset, 24)
    H:Tick() -- a refresh in between doesn't lose the grip
    dragTo(thumb, 4000, 0); eq(H.chart.offset, 0)
    dragTo(thumb, -4000, 0); release(thumb)
    eq(H.chart.offset, 24); eq(thumb:GetScript("OnUpdate"), nil)
end)

test("a drag ends when the button was released elsewhere or the window closes", function()
    local _, H = saved(40)
    H:Toggle(); H:Select(2)
    local thumb = H.chart.track.thumb
    IsMouseButtonDown = function() return true end
    press(thumb); dragTo(thumb, -20, 0); ok(thumb:GetScript("OnUpdate"))
    IsMouseButtonDown = function() return false end
    dragTo(thumb, -20, 0); eq(thumb:GetScript("OnUpdate"), nil)
    IsMouseButtonDown = nil
    press(thumb); thumb:GetScript("OnHide")(thumb); eq(thumb:GetScript("OnUpdate"), nil)
end)

test("a list's scroll bar can be dragged", function()
    local ns, H = saved(1, function(_, _, r, ns)
        for i = 1, 20 do r.runs[i] = { name = "Place " .. i, kind = "dungeon", start = r.start + i, stop = r.start + i + 60, played = 120, stats = ns.Stats.New() } end
    end)
    H:Toggle(); H:Select(2)
    local thumb = H.runs.thumb
    ok(thumb:IsVisible())
    press(thumb); dragTo(thumb, 0, -500); release(thumb)
    ok(listText(H.runs):find("Place 20", 1, true), listText(H.runs))
    press(thumb); dragTo(thumb, 0, 500); release(thumb)
    ok(listText(H.runs):find("Place 1 ", 1, true), listText(H.runs))
end)

test("Share and Export are filled buttons, unlike the switches", function()
    local ns, H = saved(2)
    H:Toggle(); H:Select(2)
    for _, key in ipairs({ "default", "forever", "alliance", "horde", "paladin" }) do
        ns.Theme:SetTheme(key)
        local r, g, b = ns.Theme:Color("controls.actionFill")
        for _, button in ipairs({ H.shareButton, H.bar.export }) do
            eq(button.fill._color[1], r, key); eq(button.fill._color[2], g, key); eq(button.fill._color[3], b, key)
        end
        local s = { ns.Theme:Color("controls.segmentFill") }
        ok(s[1] ~= r or s[2] ~= g or s[3] ~= b, key)
    end
end)

test("the window opens on the stat looked at last, also after a reload", function()
    local ns, H = saved(2, function(s) s.gold.loot = 20000; s.honor = 5 end)
    H:Toggle(); H:SetTab("gold"); H:Toggle()
    H:Toggle(); eq(H.q.tab, "gold")
    ns = relog(0); ns.History:Toggle(); eq(ns.History.q.tab, "gold")
end)

test("a damaged remembered stat is ignored", function()
    for _, bad in ipairs({ "junk", 7, true, {} }) do
        local ns, H = saved(1)
        ns.db.settings.historyTab = bad
        H:Toggle(); eq(H.q.tab, "xp")
    end
end)

test("another character keeps the stat", function()
    local ns, H = saved(1)
    TacoSeshDB.characters["Alt-Stormrage"] = { class = "MAGE", level = 10, sessions = { { start = 5, played = 60, stats = ns.Stats.New(), runs = {} } } }
    H:Toggle(); H:SetTab("jumps"); H:SetCharacter("Alt-Stormrage"); eq(H.q.tab, "jumps")
end)

test("an empty session that has just begun is skipped", function()
    local ns, H = saved(2)
    H:Toggle(); eq(H.selected.record, ns.char.sessions[1])
    H:Toggle(); ns.Session:Current().stats.jumps = 1
    H:Toggle(); eq(H.selected.record, ns.Session:Current())
end)

test("an empty session is opened when it is all there is, has a run or has gone on for a while", function()
    local ns, H = saved(0)
    H:Toggle(); eq(H.selected.record, ns.Session:Current())
    ns, H = saved(1, nil, function(s) s.played = 700 end)
    H:Toggle(); eq(H.selected.record, ns.Session:Current())
    ns, H = saved(1, nil, function(_, x) x.Session:StartRun("Herbs", "manual") end)
    H:Toggle(); eq(H.selected.record, ns.Session:Current())
end)

test("playing now and notable are in the accent color, not in the green of better", function()
    local ns, H = saved(1, nil, function(s) s.played = 700; s.stats.loot.count, s.stats.loot.notable = 4, { "[Shiny Sword]" } end)
    H:Toggle(); H:Select(1)
    local accent = ns.Theme:Code("text.labelActive")
    ok(H.record.first:GetText():find(accent .. "Playing now", 1, true), H.record.first:GetText())
    ok(H.tabs.loot.extra:GetText():find(accent .. "1 notable", 1, true), H.tabs.loot.extra:GetText())
end)

test("the note on a tab is shown whole or left to the tooltip", function()
    local ns = boot()
    local start = time() - 3600
    ns.char.sessions[1] = { start = start, stop = start + 3600, played = 3600, away = 0, startLevel = 20, endLevel = 20, stats = ns.Stats.New(), runs = {} }
    local loot = ns.char.sessions[1].stats.loot
    loot.count = 196
    for i = 1, 11 do loot.notable[i] = "|cff1eff00|Hitem:" .. i .. "|h[Thing]|h|r" end
    ns.db.settings.historyTab = "loot"
    local H = ns.History; H:Toggle(); H:Select(2)
    local b = H.tabs.loot
    local function check(what)
        if b.extra:IsShown() then
            ok(b.extra:GetStringWidth() <= b.extra._width, what .. ": the note is cut")
            ok(b.value._width + 4 + b.extra._width <= 125 - 37 - 6, what .. ": the note leaves the tab")
        end
        b:GetScript("OnEnter")(b); ok(plain(table.concat(mock.tooltip, "\n")):find("11 notable", 1, true), what .. ": the tooltip has it: " .. table.concat(mock.tooltip, "\n"))
    end
    for _, theme in ipairs(ns.Theme:List()) do ns.Theme:SetTheme(theme.key); check(theme.key) end
    eq(b.extra:IsShown(), false) -- "196/hr" and "11 notable" don't both fit
    loot.notable = { loot.notable[1] }; loot.count = 2; H:Refresh()
    eq(b.extra:IsShown(), true); eq(plain(b.extra:GetText()), "1 notable")
end)
