-- Share to chat asks where, New session asks first, and the loot labels fit.
local DAY = 86400

local function has(s, what) ok(s:find(what, 1, true), "no \"" .. what .. "\" in:\n" .. s) end

local function history(setup, build)
    local ns = boot(setup)
    local s = ns.Session:Current()
    s.played = 600; s.stats.kills = 3
    if build then build(ns) end
    local H = ns.History
    H:Toggle()
    return ns, H
end

-- The Share button's menu: its heading lines joined, and its choices.
local function shareMenu(H)
    local menu = mock.installMenu()
    H.shareButton:Click()
    local heading, choices, byText = {}, {}, {}
    for _, e in ipairs(menu.entries) do
        if e.title then
            heading[#heading + 1] = e.text
        else
            choices[#choices + 1] = plain(e.text)
        end
    end
    return table.concat(heading, " "), table.concat(choices, ", "), menu
end

local function pick(H, what)
    local items = {}
    MenuUtil = { CreateContextMenu = function(_, build)
        build(nil, { CreateButton = function(_, t, fn) items[plain(t)] = fn end, CreateTitle = function() end })
    end }
    H.shareButton:Click()
    MenuUtil = nil
    ok(items[what], "not in the menu: " .. what)
    items[what]()
end

test("Share to chat opens a menu with the exact message and posts nothing", function()
    local ns, H = history()
    local message = ns.Format.Summary(ns.Session:Current())
    local heading, choices = shareMenu(H)
    eq(#mock.chatSent, 0); eq(heading, message); eq(choices, "Say")
end)

test("only channels that are available are offered", function()
    local _, H = history(function(m) m.group = { { name = "Bob" } }; m.guild = true end)
    local _, choices = shareMenu(H)
    eq(choices, "Party, Guild, Say")
    mock.raid = true
    _, choices = shareMenu(H)
    eq(choices, "Raid, Party, Guild, Say")
    mock.group, mock.raid, mock.guild, mock.instanceGroup = {}, false, false, true
    _, choices = shareMenu(H)
    eq(choices, "Instance, Say")
end)

test("picking a channel posts the message shown", function()
    local ns, H = history(function(m) m.guild = true end)
    pick(H, "Guild")
    eq(#mock.chatSent, 1); eq(mock.chatSent[1].chatType, "GUILD"); eq(mock.chatSent[1].msg, ns.Format.Summary(ns.Session:Current()))
end)

test("a long message is shown over several lines, and stays within the chat limit", function()
    local _, H = history(nil, function(ns)
        local s = ns.Session:Current()
        s.stats.xp.kill, s.stats.honor, s.stats.honorKills, s.stats.killingBlows, s.stats.gold.loot = 123456, 98765, 4321, 1234, 99999999
        s.stats.rep[1] = { name = string.rep("Very Long Faction Name ", 6), net = 12345 }
    end)
    local heading = shareMenu(H)
    local menu = mock.installMenu(); H.shareButton:Click()
    local lines = 0
    for _, e in ipairs(menu.entries) do
        if e.title then lines = lines + 1; ok(#e.text <= 60, "too wide a line: " .. e.text) end
    end
    ok(lines > 1)
    pick(H, "Say")
    ok(#mock.chatSent[1].msg <= 255); eq(heading, mock.chatSent[1].msg)
end)

test("a session from another day says its date", function()
    local ns, H = history(nil, function(ns)
        local s = { start = mock.clock - 3 * DAY, stop = mock.clock - 3 * DAY + 600, played = 600, away = 0, stats = ns.Stats.New(), runs = {} }
        s.stats.kills = 3; ns.char.sessions[1] = s
    end)
    local t = mock.clock - 3 * DAY
    local day = date("%b ", t) .. tonumber(date("%d", t))
    H:Select(2); shareTo(H, "Say")
    has(mock.chatSent[1].msg, "Taco Sesh — " .. day .. ": 10m")
    H:Select(1); shareTo(H, "Say")
    ok(mock.chatSent[2].msg:find("^Taco Sesh: 10m") or not mock.chatSent[2].msg:find(day, 1, true), mock.chatSent[2].msg)
end)

test("a run from another day says its date after its name", function()
    local ns, H = history(nil, function(ns)
        local start = mock.clock - 3 * DAY
        local s = { start = start, stop = start + 600, played = 600, away = 0, stats = ns.Stats.New(), runs = {} }
        s.runs[1] = { name = "Deadmines", kind = "dungeon", start = start, stop = start + 600, played = 600, away = 0, stats = ns.Stats.New() }
        ns.char.sessions[1] = s
    end)
    H:Select(3); shareTo(H, "Say")
    local t = mock.clock - 3 * DAY
    has(mock.chatSent[1].msg, "Taco Sesh — Deadmines, " .. date("%b ", t) .. tonumber(date("%d", t)) .. ": 10m")
end)

test("the typed command posts at once", function()
    boot(); local menu = mock.installMenu()
    SlashCmdList.TACOSESH("share")
    eq(#mock.chatSent, 1); eq(#menu.entries, 0)
end)

test("sharing and exporting look alike", function()
    local _, H = history()
    local r, g, b = unpack(H.shareButton.fill._color)
    local r2, g2, b2 = unpack(H.bar.export.fill._color)
    eq(r, r2); eq(g, g2); eq(b, b2)
end)

---------------------------------------------------------------------------
-- New session
---------------------------------------------------------------------------
local function popups()
    local open
    StaticPopup_Show = function(which, _, _, data)
        open = { which = which, data = data }
        return open
    end
    return function() return open end, function() local p = open; open = nil; StaticPopupDialogs[p.which].OnAccept(p, p.data) end
end

test("a new session asks first after ten minutes of play", function()
    local ns = boot()
    local shown, accept = popups()
    Tick(600)
    SlashCmdList.TACOSESH("new")
    eq(#ns.char.sessions, 0); eq(shown().which, "TACOSESH_NEW_SESSION")
    local words = StaticPopupDialogs.TACOSESH_NEW_SESSION.text
    has(words, "closes the current"); has(words, "can't be undone")
    accept(); eq(#ns.char.sessions, 1)
end)

test("a short session without a run starts anew at once", function()
    local ns = boot()
    local shown = popups()
    Tick(599)
    SlashCmdList.TACOSESH("new")
    eq(shown(), nil); eq(#ns.char.sessions, 1)
end)

test("a run in progress always asks", function()
    local ns = boot()
    local shown = popups()
    ns.Session:StartRun("Farm", "manual")
    SlashCmdList.TACOSESH("new")
    ok(shown()); eq(#ns.char.sessions, 0)
end)

test("the menu and the key binding ask the same way", function()
    local ns = boot()
    local shown = popups()
    Tick(700)
    TacoSesh_Binding("new")
    eq(shown().which, "TACOSESH_NEW_SESSION"); eq(#ns.char.sessions, 0)
    StaticPopup_Show = function(which) ns.asked = which end
    for _, item in ipairs(ns.LiveWindow:MenuItems()) do
        if item.text == "New session" then item.func() end
    end
    eq(ns.asked, "TACOSESH_NEW_SESSION"); eq(#ns.char.sessions, 0)
end)

test("an accepted question doesn't close a session that began since", function()
    local ns = boot()
    local _, accept = popups()
    Tick(700)
    SlashCmdList.TACOSESH("new")
    ns.Session:NewSession()
    accept(); eq(#ns.char.sessions, 1)
end)

test("automatic new sessions don't ask", function()
    local ns = boot()
    local shown = popups()
    Tick(700)
    ns = relog(3600)
    eq(shown(), nil); eq(#ns.char.sessions, 1)
end)

---------------------------------------------------------------------------
-- Labels
---------------------------------------------------------------------------
test("the loot values have labels that fit", function()
    local ns, H = history(nil, function(ns) ns.Session:Current().stats.lootValue = 26 end)
    H:SetTab("gold")
    local rows = listText(H.breakdown)
    has(rows, "Items (vendor) | "); ok(not rows:find("Loot at", 1, true), rows)
    ns.Auction.Available = function() return true end
    ns.Session:Current().stats.auctionValue = 30; H:Refresh()
    local found = false
    for _, row in ipairs(ns.HistorySubject.Breakdown(ns.HistorySubject.Of(nil, { kind = "session", record = ns.Session:Current(), session = ns.Session:Current() }), { tab = "gold", perHour = true })) do
        found = found or row.text == "Items (auction)"
    end
    ok(found)
end)

test("a run being played has no date, even past midnight", function()
    local ns = boot()
    ns.Session:StartRun("Farm", "manual")
    local r = ns.Session:ActiveRun()
    r.start = mock.clock - 2 * DAY
    ok(ns.ShareMessage(r, "Farm"):find("^Taco Sesh — Farm: "), ns.ShareMessage(r, "Farm"))
end)

test("a very long run name is cut before any number", function()
    local ns = boot()
    local s = ns.Session:Current()
    s.played = 600; s.stats.kills = 3
    local message = ns.Format.Summary(s, string.rep("é", 200))
    ok(#message <= 255); has(message, "...: 10m, +0c net, 3 kills")
    ok(message:find("é%.%.%.: "), "cut inside a letter: " .. message)
end)

test("a question answered too late says why nothing happened", function()
    local ns = boot()
    local _, accept = popups()
    Tick(700)
    SlashCmdList.TACOSESH("new")
    ns.Session:NewSession(); mock.printed = {}
    accept()
    has(table.concat(mock.printed, "\n"), "already started")
end)
