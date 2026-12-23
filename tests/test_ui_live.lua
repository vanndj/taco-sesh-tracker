local GOLD_ICON = "UI%-GoldIcon"
local SILVER_ICON = "UI%-SilverIcon"

test("live window shows session stats", function()
    local ns = boot()
    local s = ns.Session:Current()
    s.played = 3600; s.stats.xp.kill = 14820; s.stats.gold.loot = 41200; s.stats.kills = 212
    s.stats.loot.count = 87; s.stats.loot.notable = { "a", "b", "c" }
    mock.xp = 4630; mock.xpMax = 9263
    ns.LiveWindow:Refresh()
    local L = ns.LiveWindow.lines
    eq(L.hero:GetText(), "14,820"); eq(L.heroUnit:GetText(), "XP / hr")
    eq(L.ttlLabel:GetText(), "to level 21"); eq(L.ttl:GetText(), "18m")
    eq(L.barText:GetText(), "4,630 / 9,263 (49%)"); eq(ns.LiveWindow.bar:IsShown(), true)
    ok(L.gold:GetText():find("^4|T.-" .. GOLD_ICON .. ".-|t 12|T.-" .. SILVER_ICON))
    ok(L.net:GetText():find("Net"))
    ok(L.kills:GetText():find("212$")); ok(L.loot:GetText():find("87$"))
    ok(L.notable:GetText():find("3 notable"))
    ok(L.time:GetText():find("1h 0m$"))
    eq(ns.LiveWindow.badge:IsShown(), false)
end)

test("rates show — under a minute and the run badge appears with a run", function()
    local ns = boot()
    ns.Session:StartRun("The Deadmines", "dungeon")
    ns.LiveWindow:Refresh()
    local L = ns.LiveWindow.lines
    eq(L.hero:GetText(), "—"); eq(L.ttl:GetText(), "—")
    eq(L.notable:GetText(), "")
    ok(ns.LiveWindow.badge:IsShown()); ok(L.run:GetText():find("The Deadmines$"))
    ok(L.run:GetText():find("INV_Misc_Key_10")); eq(L.runTime:GetText(), "0s")
    ns.Session:StopRun()
    ns.LiveWindow:Refresh()
    eq(ns.LiveWindow.badge:IsShown(), false)
end)

test("toggle hides, shows and saves the setting", function()
    local ns = boot()
    ns.LiveWindow:Toggle(); eq(TacoSeshDB.settings.live.shown, false); eq(ns.LiveWindow.frame:IsShown(), false)
    ns.LiveWindow:Toggle(); eq(TacoSeshDB.settings.live.shown, true)
end)

-- Extras
test("max level puts gold per hour in the hero spot and hides the xp bar", function()
    local ns = boot(function(m) m.level = 60 end)
    local s = ns.Session:Current()
    s.played = 3600; s.stats.gold.loot = 41200
    ns.LiveWindow:Refresh()
    local L = ns.LiveWindow.lines
    ok(L.hero:GetText():find(GOLD_ICON)); eq(L.heroUnit:GetText(), "gold / hr")
    eq(L.ttlLabel:GetText(), "net"); ok(L.ttl:GetText():find("%+4|T"))
    eq(L.gold:IsShown(), false); eq(L.net:IsShown(), false)
    eq(ns.LiveWindow.bar:IsShown(), false)
end)

test("gold per hour is smaller than the other big numbers, coins included", function()
    local ns = boot(function(m) m.level = 60 end)
    local s = ns.Session:Current()
    s.played = 3600; s.stats.gold.loot = 80300
    ns.LiveWindow:Refresh()
    local L = ns.LiveWindow.lines
    eq(L.hero._fontSize, 14)
    ok(L.hero:GetText():find("^8|T.-" .. GOLD_ICON .. ":11:11:.-|t 3|T.-" .. SILVER_ICON .. ":11:11:.-|t$"))
    mock.level = 20; ns.LiveWindow:Refresh()
    eq(L.heroUnit:GetText(), "XP / hr"); eq(L.hero._fontSize, 20)
    mock.level = 60; ns.LiveWindow:Refresh()
    eq(L.hero._fontSize, 14)
end)

test("live window refreshes itself every second and the tooltip lists sources", function()
    local ns = boot()
    ns:Fire("GOLD", "vendor", 250)
    Tick(61)
    ok(ns.LiveWindow.lines.net:GetText():find("%+2|T.-" .. SILVER_ICON .. ".-|t 50|T"))
    ns.LiveWindow.frame:GetScript("OnEnter")(ns.LiveWindow.frame)
    ok(tipCard(ns, "gold"):find("Vendor"))
end)

test("net loss shows in red with a minus sign", function()
    local ns = boot()
    ns.Session:Current().stats.gold.spent = 500
    ns.LiveWindow:Refresh()
    ok(ns.LiveWindow.lines.net:GetText():find("|cffff7f7f%-5|T"))
end)

test("coin money keeps the two largest units", function()
    local ns = boot()
    local F = ns.Format
    ok(F.CoinMoney(41295):find("^4|T.-" .. GOLD_ICON .. ".-|t 12|T.-" .. SILVER_ICON .. ".-|t$"))
    ok(F.CoinMoney(0):find("^0|T.-UI%-CopperIcon"))
    ok(F.CoinMoney(100, true):find("^%+1|T.-" .. SILVER_ICON))
    ok(F.CoinMoney(-100, true):find("^%-1|T"))
    eq(F.Money(41295), "4g 12s"); eq(F.Money(0), "0c"); eq(F.Money(-250), "-2s 50c")
end)

test("live window scale is clamped and saved", function()
    local ns = boot()
    local LW = ns.LiveWindow
    LW:SetScale(3); eq(TacoSeshDB.settings.live.scale, 1.5); eq(LW.frame._scale, 1.5)
    LW:SetScale(0.1); eq(TacoSeshDB.settings.live.scale, 0.6); eq(LW.frame._scale, 0.6)
end)

test("live window scale is restored after a reload", function()
    local ns = boot()
    ns.LiveWindow:SetScale(1.2)
    ns = relog(0)
    eq(ns.LiveWindow.frame:GetScale(), 1.2)
end)

test("saved data without a scale gets 1", function()
    local ns = boot(function() TacoSeshDB = { settings = { live = { shown = true } } } end)
    eq(TacoSeshDB.settings.live.scale, 1); eq(ns.LiveWindow.frame:GetScale(), 1)
end)

test("scaling keeps the top left corner in place", function()
    local ns = boot()
    local LW = ns.LiveWindow
    LW.frame._left, LW.frame._top = 300, 700
    LW:SetScale(1.25)
    local p = LW.frame._points[1]
    eq(p[1], "TOPLEFT"); eq(p[2], UIParent); eq(p[3], "BOTTOMLEFT"); eq(p[4], 240); eq(p[5], 560)
    local saved = TacoSeshDB.settings.live.point
    eq(saved[1], "TOPLEFT"); eq(saved[3], 240); eq(saved[4], 560)
end)

test("dragging the grip scales by the cursor movement", function()
    local ns = boot()
    local LW = ns.LiveWindow
    LW.frame._left, LW.frame._top = 300, 700
    mock.cursor = { 600, 500 }
    LW:StartGrip()
    mock.cursor = { 655, 500 }
    LW:DragGrip()
    eq(LW.frame:GetScale(), 1.25)
    LW:StopGrip()
    eq(LW.frame:GetScript("OnUpdate"), nil)
end)

test("the size grip shows on hover and never while locked", function()
    local ns = boot()
    local LW = ns.LiveWindow
    local f = LW.frame
    local function item(text)
        for _, it in ipairs(LW:MenuItems()) do if it.text == text then return it end end
    end
    eq(LW.grip:IsShown(), false)
    f._over = true; f:GetScript("OnEnter")(f)
    eq(LW.grip:IsShown(), true)
    item("Lock position").func()
    eq(LW.grip:IsShown(), false)
    f:GetScript("OnEnter")(f)
    eq(LW.grip:IsShown(), false)
    item("Unlock position").func()
    eq(LW.grip:IsShown(), true)
    f._over = nil; f:GetScript("OnLeave")(f)
    eq(LW.grip:IsShown(), false)
end)

test("Reset size returns the window to full size", function()
    local ns = boot()
    local LW = ns.LiveWindow
    LW:SetScale(1.4)
    for _, it in ipairs(LW:MenuItems()) do if it.text == "Reset size" then it.func() end end
    eq(LW.frame:GetScale(), 1); eq(TacoSeshDB.settings.live.scale, 1)
end)

test("the EasyMenu fallback lists Reset size", function()
    local ns = boot()
    local captured
    _G.EasyMenu = function(menu) captured = menu end
    _G.MenuUtil = nil
    ns.LiveWindow:OpenMenu(ns.LiveWindow.frame)
    local found = false
    for _, e in ipairs(captured) do if e.text == "Reset size" then found = true end end
    ok(found)
    _G.EasyMenu = nil
end)

-- New session
test("the menu lists New session right after the run item, with and without a run", function()
    local ns = boot()
    local function labels()
        local items = ns.LiveWindow:MenuItems()
        return items[1].text, items[2].text
    end
    local run, new = labels()
    eq(run, "Start manual run"); eq(new, "New session")
    ns.Session:StartRun("Mageroyal farm", "manual")
    run, new = labels()
    eq(run, "Stop run"); eq(new, "New session")
end)

test("New session in the menu closes the session into history and starts another", function()
    local ns = boot()
    local old = ns.Session:Current()
    local started = old.start
    mock.clock = mock.clock + 60
    ns.LiveWindow:MenuItems()[2].func()
    local now = ns.Session:Current()
    ok(now ~= old, "a new session")
    ok(now.start > started, "started later")
    eq(#ns.char.sessions, 1); eq(ns.char.sessions[1], old)
end)

-- Compact view
local function compactItem(LW)
    for _, item in ipairs(LW:MenuItems()) do
        if item.text == "Compact view" or item.text == "Full view" then return item end
    end
end

test("compact view toggles from the menu", function()
    local ns = boot()
    local LW = ns.LiveWindow
    local item = compactItem(LW)
    eq(item.text, "Compact view")
    item.func()
    eq(TacoSeshDB.settings.live.compact, true)
    eq(compactItem(LW).text, "Full view")
    compactItem(LW).func()
    eq(TacoSeshDB.settings.live.compact, false)
    eq(compactItem(LW).text, "Compact view")
end)

test("compact view toggles from the header button; right click opens the menu", function()
    local ns = boot()
    local LW = ns.LiveWindow
    LW.compactButton:Click("LeftButton")
    eq(TacoSeshDB.settings.live.compact, true)
    LW.compactButton:Click("LeftButton")
    eq(TacoSeshDB.settings.live.compact, false)
    local opened
    LW.OpenMenu = function() opened = true end
    LW.compactButton:Click("RightButton")
    eq(opened, true)
    eq(TacoSeshDB.settings.live.compact, false)
end)

test("the compact button shows only while the mouse is over the window", function()
    local ns = boot()
    local LW = ns.LiveWindow
    local f = LW.frame
    f._over = true
    f:GetScript("OnEnter")(f)
    eq(LW.compactButton:IsShown(), true)
    f._over = nil
    f:GetScript("OnLeave")(f)
    eq(LW.compactButton:IsShown(), false)
end)

test("compact line outside a run is the rate, and the rest is hidden", function()
    local ns = boot()
    local LW = ns.LiveWindow
    local s = ns.Session:Current()
    s.played = 3600; s.stats.xp.kill = 14820
    local full = LW.frame._height
    LW:SetCompact(true)
    local L = LW.lines
    eq(plain(L.compactLeft:GetText()), "14.8k XP/hr")
    eq(plain(L.compactRight:GetText()), "")
    eq(L.hero:IsShown(), false); eq(LW.bar:IsShown(), false); eq(LW.divider:IsShown(), false)
    eq(L.kills:IsShown(), false); eq(L.loot:IsShown(), false); eq(LW.badge:IsShown(), false)
    eq(LW.frame._height, 42)
    LW:SetCompact(false)
    eq(LW.frame._height, full)
    eq(L.hero:IsShown(), true); eq(LW.divider:IsShown(), true); eq(L.kills:IsShown(), true)
    eq(L.compactLeft:IsShown(), false)
end)

test("compact gold rate reads in whole gold", function()
    local ns = boot()
    local LW = ns.LiveWindow
    local s = ns.Session:Current()
    s.played = 3600; s.stats.gold.loot = 120000
    TacoSeshDB.settings.live.hero = "gold"
    LW:SetCompact(true)
    eq(plain(LW.lines.compactLeft:GetText()), "12g/hr")
end)

test("compact line in a dungeon shows the run, boss count and rate", function()
    local ns = boot()
    local LW = ns.LiveWindow
    mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID = true, "party", "Zul'Farrak", 209
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
    ns.Session:Current().played = 3600; ns.Session:Current().stats.xp.kill = 14820
    LW:SetCompact(true)
    local L = LW.lines
    local left = plain(L.compactLeft:GetText())
    ok(left:find("Zul'Farrak", 1, true)); ok(left:find("0/8", 1, true)); ok(left:find("%d+[sm]$"))
    eq(plain(L.compactRight:GetText()), "14.8k XP/hr")
    for _, row in ipairs(ns.BossList.rows) do eq(row.frame:IsVisible(), false) end
    eq(LW.badge:IsShown(), false)
    eq(LW.frame._height, 42)
end)

test("compact view survives a reload", function()
    local ns = boot()
    ns.LiveWindow:SetCompact(true)
    ns = relog(0)
    eq(TacoSeshDB.settings.live.compact, true)
    eq(ns.LiveWindow.frame._height, 42)
end)

test("the EasyMenu fallback lists the compact view", function()
    local ns = boot()
    local captured
    _G.MenuUtil = nil
    _G.EasyMenu = function(menu) captured = menu end
    ns.LiveWindow:OpenMenu(ns.LiveWindow.frame)
    local found
    for _, e in ipairs(captured) do if e.text == "Compact view" then found = true end end
    eq(found, true)
end)

test("leaving from the grip or the arrow hides both, and the ticker catches a missed leave", function()
    local ns = boot()
    local LW = ns.LiveWindow
    local f = LW.frame
    f._over = true; LW.grip:GetScript("OnEnter")(LW.grip)
    eq(LW.grip:IsShown(), true); eq(LW.compactButton:IsShown(), true)
    f._over = nil; LW.grip:GetScript("OnLeave")(LW.grip)
    eq(LW.grip:IsShown(), false); eq(LW.compactButton:IsShown(), false)
    f._over = true; LW.compactButton:GetScript("OnEnter")(LW.compactButton)
    f._over = nil; LW.compactButton:GetScript("OnLeave")(LW.compactButton)
    eq(LW.grip:IsShown(), false); eq(LW.compactButton:IsShown(), false)
    f._over = true; f:GetScript("OnEnter")(f); f._over = nil -- a menu covered the window, no leave
    Tick(1); eq(LW.grip:IsShown(), false); eq(LW.compactButton:IsShown(), false)
end)

test("a grip drag stops when the window hides or the button is already up", function()
    local ns = boot()
    local LW = ns.LiveWindow
    local f = LW.frame
    f._left, f._top = 300, 700
    mock.cursor = { 600, 500 }; LW:StartGrip()
    mock.cursor = { 655, 500 }; LW:DragGrip(); eq(f:GetScale(), 1.25)
    LW:Toggle()
    eq(rawget(f._scripts, "OnUpdate"), nil); eq(LW.gripStartX, nil)
    LW:Toggle()
    mock.cursor = { 600, 500 }; LW:StartGrip()
    _G.IsMouseButtonDown = function() return false end
    mock.cursor = { 700, 500 }; LW:DragGrip()
    eq(LW.gripStartX, nil); eq(rawget(f._scripts, "OnUpdate"), nil)
    _G.IsMouseButtonDown = nil
    mock.cursor = { 600, 500 }
end)

test("a right click on the grip opens the menu and a loss shows red in compact view", function()
    local ns = boot()
    local LW = ns.LiveWindow
    local menus = 0
    LW.OpenMenu = function() menus = menus + 1 end
    LW.grip:GetScript("OnMouseUp")(LW.grip, "RightButton"); eq(menus, 1)
    local s = ns.Session:Current()
    s.played = 3600; s.stats.rep[1] = { name = "Booty Bay", net = -5 }
    TacoSeshDB.settings.live.hero = "rep"
    LW:SetCompact(true)
    ok(LW.lines.compactLeft:GetText():find("^|cffff7f7f%-5 rep/hr|r$"), LW.lines.compactLeft:GetText())
end)

-- Hiding

test("hiding says once how to get the window back, showing says nothing", function()
    local ns = boot()
    ns.LiveWindow:Toggle()
    eq(#mock.printed, 1)
    ok(mock.printed[1]:find("/taco live", 1, true))
    ok(mock.printed[1]:find("minimap button", 1, true))
    mock.printed = {}
    ns.LiveWindow:Toggle()
    eq(#mock.printed, 0)
end)

test("the menu's Hide and /taco live print the same line", function()
    local ns = boot()
    local hide
    for _, item in ipairs(ns.LiveWindow:MenuItems()) do if item.text == "Hide" then hide = item.func end end
    hide()
    local first = mock.printed[1]
    ns.LiveWindow:Toggle()
    mock.printed = {}
    SlashCmdList.TACOSESH("live")
    eq(#mock.printed, 1); eq(mock.printed[1], first)
end)

test("a hidden minimap button isn't offered as the way back", function()
    local ns = boot(function() TacoSeshDB = { settings = { minimap = { hide = true } } } end)
    ns.LiveWindow:Toggle()
    ok(mock.printed[1]:find("/taco live", 1, true))
    ok(not mock.printed[1]:find("minimap", 1, true))
end)

-- Naming a manual run

local function menuItem(ns, text)
    for _, item in ipairs(ns.LiveWindow:MenuItems()) do if item.text == text then return item end end
end

local function openBox(setup)
    local ns = boot(setup)
    menuItem(ns, "Start manual run").func()
    return ns, ns.LiveWindow.nameBox
end

local function pressEnter(box) box.edit:GetScript("OnEnterPressed")(box.edit) end

local function closed(box)
    eq(box:IsShown(), false, "box shown")
    eq(box.edit:HasFocus(), false, "keyboard focus")
end

test("Start manual run opens a focused name box that doesn't grab focus by itself", function()
    local ns, box = openBox()
    eq(box:IsShown(), true); eq(box.edit:HasFocus(), true)
    eq(box.edit._autoFocus, false); eq(box.edit._maxLetters, 32)
    eq(#mock.printed, 0); eq(ns.Session:ActiveRun(), nil)
end)

test("Enter starts the run with the trimmed name and closes the box", function()
    local ns, box = openBox()
    box.edit:SetText("  Mageroyal farm  ")
    pressEnter(box)
    eq(ns.Session:ActiveRun().name, "Mageroyal farm"); eq(ns.Session:ActiveRun().kind, "manual")
    ok(mock.printed[1]:find("Run started: Mageroyal farm.", 1, true))
    closed(box)
end)

test("the Start button starts the run", function()
    local ns, box = openBox()
    box.edit:SetText("Herbs")
    box.start:Click()
    eq(ns.Session:ActiveRun().name, "Herbs"); closed(box)
end)

test("Escape and Cancel close the box without a run", function()
    local ns, box = openBox()
    box.edit:SetText("Herbs")
    box.edit:GetScript("OnEscapePressed")(box.edit)
    closed(box); eq(ns.Session:ActiveRun(), nil)
    menuItem(ns, "Start manual run").func()
    eq(box.edit:GetText(), "", "a new box is empty")
    box.cancel:Click()
    closed(box); eq(ns.Session:ActiveRun(), nil)
end)

test("an empty name or only spaces starts nothing", function()
    local ns, box = openBox()
    for _, text in ipairs({ "", "    " }) do
        box.edit:SetText(text)
        eq(box.start:IsEnabled(), false)
        pressEnter(box)
        box.start:Click()
        eq(ns.Session:ActiveRun(), nil); eq(box:IsShown(), true)
    end
    box.edit:SetText("x")
    eq(box.start:IsEnabled(), true)
end)

test("a run named stop is started, not a stop command", function()
    local ns, box = openBox()
    box.edit:SetText("stop")
    pressEnter(box)
    eq(ns.Session:ActiveRun().name, "stop")
end)

test("opening the box twice keeps one box and what was typed", function()
    local ns, box = openBox()
    box.edit:SetText("Herbs")
    local made = mock.created
    menuItem(ns, "Start manual run").func()
    eq(ns.LiveWindow.nameBox, box); eq(mock.created, made)
    eq(box.edit:GetText(), "Herbs"); eq(box.edit:HasFocus(), true)
end)

test("a run that started by itself is closed by Start, as /taco run does", function()
    local ns, box = openBox()
    ns.Session:StartRun("The Deadmines", "dungeon")
    box.edit:SetText("Herbs")
    pressEnter(box)
    local runs = ns.Session:Current().runs
    eq(#runs, 2); ok(runs[1].stop); eq(ns.Session:ActiveRun().name, "Herbs")
end)

test("hiding the live window closes the box and frees the keyboard", function()
    local ns, box = openBox()
    ns.LiveWindow:Toggle()
    closed(box)
end)

test("the box sits under the window, or above it when there is no room below", function()
    local ns, box = openBox()
    eq(box._points[1][1], "TOPLEFT"); eq(box._points[1][3], "BOTTOMLEFT")
    box.cancel:Click()
    ns.LiveWindow.frame._bottom = 10
    menuItem(ns, "Start manual run").func()
    eq(box._points[1][1], "BOTTOMLEFT"); eq(box._points[1][3], "TOPLEFT")
end)

test("the live tooltip stays away while a name is typed", function()
    local ns = openBox()
    ns.LiveWindow:HoverEnter()
    eq(#tipCards(ns), 0)
    ok(not (ns.LiveTooltip.frame and ns.LiveTooltip.frame:IsShown()))
end)

test("the box can be opened in every theme and follows a theme change", function()
    local ns, box = openBox()
    for _, t in ipairs(ns.Theme:List()) do
        ns.Theme:SetTheme(t.key)
        eq(box:IsShown(), true); ok(box._height > 0, t.key)
    end
end)

local function shownRecent(box)
    local names = {}
    for _, b in ipairs(box.recent) do
        if b:IsShown() then names[#names + 1] = b.label:GetText() end
    end
    return table.concat(names, ",")
end

local function manualRuns(ns, ...)
    for _, name in ipairs({ ... }) do
        ns.Session:StartRun(name, "manual"); Tick(60); ns.Session:StopRun()
    end
end

test("the box lists the last three manual run names, newest first, each once", function()
    local ns = boot()
    manualRuns(ns, "Ore", "Herbs", "Fish", "Skins", "Herbs")
    ns.Session:StartRun("The Deadmines", "dungeon"); ns.Session:StopRun()
    menuItem(ns, "Start manual run").func()
    local box = ns.LiveWindow.nameBox
    eq(shownRecent(box), "Herbs,Skins,Fish"); eq(box.recentLabel:IsShown(), true)
end)

test("recent names come from earlier sessions too", function()
    local ns = boot()
    manualRuns(ns, "Ore")
    ns.Session:NewSession()
    manualRuns(ns, "Herbs")
    menuItem(ns, "Start manual run").func()
    eq(shownRecent(ns.LiveWindow.nameBox), "Herbs,Ore")
end)

test("with no manual runs the box has no recent list and is shorter", function()
    local ns, box = openBox()
    eq(shownRecent(box), ""); eq(box.recentLabel:IsShown(), false)
    local short = box._height
    box.cancel:Click()
    manualRuns(ns, "Ore")
    menuItem(ns, "Start manual run").func()
    ok(box._height > short)
    eq(shownRecent(box), "Ore")
end)

test("clicking a recent name starts that run and closes the box", function()
    local ns = boot()
    manualRuns(ns, "Ore", "stop")
    menuItem(ns, "Start manual run").func()
    local box = ns.LiveWindow.nameBox
    box.recent[1]:Click()
    eq(ns.Session:ActiveRun().name, "stop"); closed(box)
end)

test("the edit box has a font before it gets text, and follows the theme's", function()
    GameFontHighlightSmall = nil
    local ns = boot()
    local object = { GetFont = function() return "game.ttf", 10, "" end }
    GameFontHighlightSmall = object
    menuItem(ns, "Start manual run").func()
    local edit = ns.LiveWindow.nameBox.edit
    eq(edit._fontObject, object); eq(edit:GetFont(), "game.ttf"); eq(edit:GetJustifyH(), "LEFT")
    ns.Theme:SetTheme("classic")
    eq(edit:GetFont(), ns.Theme:FontFile("live") or "game.ttf")
    ns.Theme:SetTheme("default")
    eq(edit:GetFont(), "game.ttf")
    GameFontHighlightSmall = nil
end)

test("Start is greyed until there is a name", function()
    local ns, box = openBox()
    local dim = ns.Theme:Get("controls.disabledAlpha")
    eq(box.start:GetAlpha(), dim)
    box.edit:SetText("Ore")
    eq(box.start:GetAlpha(), 1)
end)

test("where the art places the title, the field takes the title's row", function()
    local ns, box = openBox()
    local plainTop = -box.edit._points[1][3]
    box.cancel:Click()
    local art = { parts = { { color = { 0, 0, 0, 1 } } }, title = { point = "TOP", y = 8 } }
    TacoSeshThemes.default.frame.liveArt = art
    ns.Theme:ApplyTheme()
    menuItem(ns, "Start manual run").func()
    TacoSeshThemes.default.frame.liveArt = false
    eq(box.header._points[1][1], "TOP")
    eq(-box.edit._points[1][3], plainTop - 14)
end)

test("the box moves above the window once the window is near the bottom", function()
    local ns, box = openBox()
    ns.LiveWindow.frame._bottom = 10
    ns.LiveWindow:Refresh()
    eq(box._points[1][3], "TOPLEFT")
end)

test("a run that starts by itself closes the box, and keeps running", function()
    local ns, box = openBox()
    box.edit:SetText("herbs")
    local run = ns.Session:StartRun("Deadmines", "dungeon")
    closed(box); eq(ns.Session:ActiveRun(), run); eq(run.stop, nil)
end)
