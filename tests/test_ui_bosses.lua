local function enter(name, map)
    mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID = true, "party", name or "Zul'Farrak", map or 209
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
end
local function leave()
    mock.inInstance, mock.instanceType, mock.mapID = false, "none", nil
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
end
local function kill(id, name) FireEvent("ENCOUNTER_END", id, name or "Boss", 1, 5, 1, {}) end
local function inside(name, map)
    local ns = boot()
    enter(name, map)
    return ns, ns.LiveWindow, ns.LiveWindow.lines
end

-- Presses and releases the mouse over the window; `over`: the cursor is on the run badge.
local function click(LW, over, button, dx)
    LW.badge._over = over
    LW.frame:GetScript("OnMouseDown")(LW.frame, button or "LeftButton")
    mock.cursor = { 600 + (dx or 0), 500 }
    LW.frame:GetScript("OnMouseUp")(LW.frame, button or "LeftButton")
    mock.cursor = { 600, 500 }
end

-- The lines on screen from the top: a row (marker, name, tag, time) or a fold line ("+" closed,
-- "-" open, then its text).
local function shown(ns)
    local found = {}
    local function at(frame) return frame._points[1][3] end
    for _, row in ipairs(ns.BossList.rows) do
        if row.frame:IsVisible() then
            local mark = row.alive:IsShown() and "o" or row.dead:IsShown() and "v" or row.star:IsShown() and "*" or "?"
            found[#found + 1] = { at(row.frame), mark .. " " .. row.name:GetText() .. (row.tag:IsShown() and " [Rare]" or "")
                .. (row.time:IsShown() and " " .. row.time:GetText() or "") }
        end
    end
    for _, fold in ipairs(ns.BossList.folds) do
        if fold.frame:IsVisible() then
            local sign = fold.open:IsShown() and "-" or fold.closed:IsShown() and "+" or "?"
            found[#found + 1] = { at(fold.frame), sign .. " " .. fold.label:GetText() }
        end
    end
    table.sort(found, function(a, b) return a[1] > b[1] end)
    local out = {}
    for i, line in ipairs(found) do out[i] = line[2] end
    return out
end

-- The visible fold lines of a kind ("killed" or "rares"), from the top.
local function folds(ns, kind)
    local out = {}
    for _, fold in ipairs(ns.BossList.folds) do
        if fold.frame:IsVisible() and fold.kind == kind then out[#out + 1] = fold.frame end
    end
    table.sort(out, function(a, b) return a._points[1][3] > b._points[1][3] end)
    return out
end
local function toggle(ns, kind) folds(ns, kind)[1]:Click("LeftButton") end

test("the list opens under the badge with a shape for each state", function()
    local ns, LW, L = inside()
    Tick(60 * 14); kill(595)
    FireEvent("CHAT_MSG_COMBAT_XP_GAIN", "Zerillis dies, you gain 300 experience.")
    local rows = shown(ns)
    eq(#rows, 9); eq(rows[1], "o Theka the Martyr"); eq(rows[7], "o Gahz'rilla")
    eq(rows[8], "+ 2 killed"); eq(rows[9], "+ 2 rares")
    toggle(ns, "killed"); toggle(ns, "rares")
    rows = shown(ns)
    eq(#rows, 13); eq(rows[8], "- 2 killed"); eq(rows[9], "v Antu'sul 14m"); eq(rows[10], "v Zerillis [Rare] 14m")
    eq(rows[11], "- 2 rares"); eq(rows[12], "* Dustwraith [Rare]"); eq(rows[13], "* Sandarr Dunereaver [Rare]")
    eq(plain(L.run:GetText()), "Zul'Farrak"); eq(plain(L.runCount:GetText()), "1/8")
    eq(L.runTime:GetText(), "14m"); eq(LW.foldOpen:IsShown(), true); eq(LW.foldClosed:IsShown(), false)
end)

test("a kill shows at once, and one from before you came has no time", function()
    local ns = boot()
    mock.locks[595] = true
    enter()
    eq(shown(ns)[8], "+ 1 killed")
    toggle(ns, "killed"); eq(shown(ns)[9], "v Antu'sul")
    kill(596); eq(shown(ns)[7], "- 2 killed"); eq(shown(ns)[9], "v Theka the Martyr 0s")
end)

test("the count turns green when every boss is dead", function()
    local ns, _, L = inside()
    for _, id in ipairs({ 593, 594, 595, 596, 597, 598, 599 }) do kill(id) end
    ok(L.runCount:GetText():find("|cffffd1007/8", 1, true))
    kill(600); ok(L.runCount:GetText():find("|cff1eff008/8", 1, true))
end)

test("a click on the badge folds the list, remembers it and leaves history closed", function()
    local ns, LW, L = inside()
    local toggled = 0
    ns.History.Toggle = function() toggled = toggled + 1 end
    local open = LW.frame._height
    click(LW, true)
    eq(#shown(ns), 0); eq(plain(L.runCount:GetText()), "0/8"); eq(toggled, 0)
    eq(LW.foldOpen:IsShown(), false); eq(LW.foldClosed:IsShown(), true)
    eq(TacoSeshDB.settings.live.bossesFolded, true)
    local folded = LW.frame._height
    eq(open - folded, 9 * 14 + 4 + 2 + 5)
    ns = relog(0); eq(#shown(ns), 0); eq(ns.LiveWindow.frame._height, folded)
    click(ns.LiveWindow, true); eq(#shown(ns), 9); eq(TacoSeshDB.settings.live.bossesFolded, false)
end)

test("clicks elsewhere, right-clicks and drags on the badge keep working", function()
    local ns, LW = inside()
    local toggled, menus = 0, 0
    ns.History.Toggle = function() toggled = toggled + 1 end
    LW.OpenMenu = function() menus = menus + 1 end
    click(LW, false); eq(toggled, 1)
    click(LW, true, "RightButton"); eq(menus, 1)
    click(LW, true, "LeftButton", 40); eq(toggled, 1)
    eq(#shown(ns), 9); eq(rawget(LW.badge, "_mouse"), nil) -- the badge leaves the mouse to the window
end)

test("a badge without a list opens history as before", function()
    local ns = boot()
    local toggled = 0
    ns.History.Toggle = function() toggled = toggled + 1 end
    ns.Session:StartRun("Herb farm", "manual"); ns.LiveWindow:Refresh()
    click(ns.LiveWindow, true)
    eq(toggled, 1); eq(TacoSeshDB.settings.live.bossesFolded, false)
end)

test("the window gets its old height back outside and the badge its old look", function()
    local ns, LW, L = inside()
    local open = LW.frame._height
    leave(); LW:Refresh()
    eq(#shown(ns), 0); eq(open - LW.frame._height, 9 * 14 + 4 + 2 + 5)
    ok(L.run:GetText():find("INV_Misc_Key_10")); eq(L.runCount:IsShown(), false)
    eq(LW.foldOpen:IsShown(), false); eq(LW.foldClosed:IsShown(), false)
    enter(); LW:Refresh(); eq(#shown(ns), 9); eq(LW.frame._height, open)
    leave(); Tick(700); eq(LW.badge:IsShown(), false); eq(#shown(ns), 0)
end)

test("wings get headings until the wing is known", function()
    local ns, LW = inside("Scarlet Monastery", 189)
    local function headings()
        local out = {}
        for _, fs in ipairs(ns.BossList.headings) do if fs:IsVisible() then out[#out + 1] = fs:GetText() end end
        return table.concat(out, ",")
    end
    eq(headings(), "Graveyard,Library,Armory,Cathedral"); eq(#shown(ns), 8); eq(shown(ns)[3], "+ 3 rares")
    local all = LW.frame._height
    kill(446); eq(headings(), ""); eq(table.concat(shown(ns), ","), "o Arcanist Doan,+ 1 killed")
    ok(LW.frame._height < all)
end)

test("long names are cut before they reach the count, the tag or the time", function()
    local ns, LW, L = inside("The Extraordinarily Long Name of a Dungeon Nobody Remembers", 209)
    ns.BossData[209].bosses[9].name = "A Rare With a Name That Goes On and On Forever"
    FireEvent("CHAT_MSG_COMBAT_XP_GAIN", "A Rare With a Name That Goes On and On Forever dies, you gain 3 experience.")
    local badge = 3 + 11 + L.run._width + 8 + L.runCount:GetStringWidth() + 8 + L.runTime:GetStringWidth() + 3
    ok(badge <= 220 - 12, "badge is " .. badge); ok(L.run:IsTruncated())
    toggle(ns, "killed")
    local row = ns.BossList.rows[9]
    ok(14 + row.name._width + row.tag._width + row.time._width + 8 <= 204); ok(row.name:IsTruncated())
end)

test("an unknown dungeon keeps the plain badge until a boss dies", function()
    local ns, LW, L = inside("Mystery Hole", 9999)
    LW:Refresh(); eq(L.runCount:IsShown(), false); ok(L.run:GetText():find("INV_Misc_Key_10"))
    kill(4242, "Surprise Guest")
    eq(table.concat(shown(ns)), "+ 1 killed")
    toggle(ns, "killed"); eq(table.concat(shown(ns), ","), "- 1 killed,v Surprise Guest 0s"); eq(plain(L.runCount:GetText()), "1")
end)

test("the tooltip says what a click on the dungeon's name does", function()
    local ns, LW = inside()
    LW:ShowTooltip(LW.frame)
    ok(tipText(ns):find("Click the dungeon's name to hide its bosses", 1, true))
    click(LW, true); ok(tipText(ns):find("Click the dungeon's name to show its bosses", 1, true))
    leave(); LW:Refresh(); ok(not tipText(ns):find("dungeon's name", 1, true))
end)

test("a row and the badge keep nothing from what they showed before", function()
    local ns, LW, L = inside()
    kill(595); toggle(ns, "killed")
    local name = ns.BossList.rows[8].name
    local dead = table.concat(name._textColor, ",")
    FireEvent("CHAT_MSG_SYSTEM", "Zul'Farrak has been reset.")
    ok(table.concat(name._textColor, ",") ~= dead)
    ns.Session:ActiveRun().name = "The Extraordinarily Long Name of a Dungeon Nobody Remembers"
    LW:Refresh(); ok(L.run._width > 0)
    -- A manual run's name has its own width, for its buttons: none of the dungeon's is left.
    ns.Session:StartRun("Herb farm", "manual"); LW:Refresh(); eq(L.run._width, math.ceil(L.run:GetStringWidth()) + 2)
end)

test("the window stays put at its top edge after it was dragged", function()
    local ns, LW = inside()
    local f = LW.frame
    f._left, f._top = 300, 700
    f:GetScript("OnDragStop")(f)
    local p = f._points[1]
    eq(#f._points, 1); eq(p[1], "TOPLEFT"); eq(p[3], "BOTTOMLEFT"); eq(p[4], 300); eq(p[5], 700)
    eq(table.concat(TacoSeshDB.settings.live.point, " "), "TOPLEFT BOTTOMLEFT 300 700")
end)

test("rows are made once and reused", function()
    local ns, LW = inside()
    kill(595); toggle(ns, "killed"); toggle(ns, "rares")
    LW:Refresh()
    local made = mock.created
    for _ = 1, 5 do
        click(LW, true); kill(595); LW:Refresh()
        click(LW, true); FireEvent("CHAT_MSG_COMBAT_XP_GAIN", "Zerillis dies, you gain 300 experience.")
        toggle(ns, "killed"); toggle(ns, "rares"); toggle(ns, "killed"); toggle(ns, "rares")
    end
    eq(mock.created, made)
end)

test("a hidden window doesn't redraw on a kill", function()
    local ns, LW = inside()
    LW:Toggle()
    local drawn = 0
    LW.Layout = function() drawn = drawn + 1 end
    kill(595); eq(drawn, 0)
end)

test("killed bosses and living rares fold into one line each", function()
    local ns = inside()
    kill(595); FireEvent("CHAT_MSG_COMBAT_XP_GAIN", "Zerillis dies, you gain 300 experience.")
    local rows = shown(ns)
    eq(#rows, 9)
    for i = 1, 7 do eq(rows[i]:sub(1, 2), "o ") end
    eq(rows[8], "+ 2 killed"); eq(rows[9], "+ 2 rares")
    eq(#folds(ns, "killed"), 1); eq(#folds(ns, "rares"), 1)
    local fold = ns.BossList.folds[1]
    eq(fold.dead:IsShown(), true); eq(fold.star:IsShown(), false)
    fold = ns.BossList.folds[2]
    eq(fold.dead:IsShown(), false); eq(fold.star:IsShown(), true)
end)

test("a fold line opens and closes, for every wing, and is remembered", function()
    local ns, LW = inside()
    eq(TacoSeshDB.settings.live.bossKilledOpen, false); eq(TacoSeshDB.settings.live.bossRaresOpen, false)
    Tick(60 * 3); kill(595)
    local height = LW.frame._height
    toggle(ns, "killed")
    eq(TacoSeshDB.settings.live.bossKilledOpen, true); eq(shown(ns)[9], "v Antu'sul 3m")
    eq(LW.frame._height, height + 14)
    toggle(ns, "killed")
    eq(TacoSeshDB.settings.live.bossKilledOpen, false); eq(#shown(ns), 9); eq(LW.frame._height, height)
    toggle(ns, "rares"); eq(TacoSeshDB.settings.live.bossRaresOpen, true); eq(#shown(ns), 12)
    toggle(ns, "killed")
    ns = relog(0)
    eq(shown(ns)[8], "- 1 killed"); eq(shown(ns)[9], "v Antu'sul 3m"); eq(shown(ns)[10], "- 3 rares"); eq(#shown(ns), 13)
    toggle(ns, "rares"); eq(TacoSeshDB.settings.live.bossRaresOpen, false); eq(#shown(ns), 10)
end)

test("saved settings from before the fold lines keep them closed", function()
    local ns = boot(function(m)
        TacoSeshDB = { settings = { live = { shown = true } } }
    end)
    ns.db.settings.live.bossKilledOpen, ns.db.settings.live.bossRaresOpen = nil, nil
    enter(); kill(595)
    eq(shown(ns)[8], "+ 1 killed"); eq(#shown(ns), 9)
    toggle(ns, "killed"); eq(ns.db.settings.live.bossKilledOpen, true)
end)

test("a fold line takes clicks without opening history, and passes the rest to the window", function()
    local ns, LW = inside()
    kill(595)
    local toggled, menus, entered, left, dragged, dropped = 0, 0, 0, 0, 0, 0
    ns.History.Toggle = function() toggled = toggled + 1 end
    LW.OpenMenu = function(_, owner) menus = menus + 1; eq(owner, LW.frame) end
    local f = folds(ns, "killed")[1]
    f:Click("LeftButton"); eq(toggled, 0); eq(menus, 0)
    f:Click("RightButton"); eq(toggled, 0); eq(menus, 1); eq(TacoSeshDB.settings.live.bossKilledOpen, true)
    LW.HoverEnter = function() entered = entered + 1 end
    LW.HoverLeave = function() left = left + 1 end
    LW.frame:SetScript("OnDragStart", function() dragged = dragged + 1 end)
    LW.frame:SetScript("OnDragStop", function() dropped = dropped + 1 end)
    f:GetScript("OnEnter")(f); f:GetScript("OnLeave")(f)
    f:GetScript("OnDragStart")(f); f:GetScript("OnDragStop")(f)
    eq(entered, 1); eq(left, 1); eq(dragged, 1); eq(dropped, 1)
end)

local function headings(ns)
    local out = {}
    for _, fs in ipairs(ns.BossList.headings) do if fs:IsVisible() then out[#out + 1] = fs:GetText() end end
    return table.concat(out, ",")
end

test("Blackrock Spire shows each wing's living bosses and one line for its rares", function()
    local ns, LW = inside("Blackrock Spire", 229)
    eq(headings(ns), "Lower Spire,Upper Spire")
    local rows = shown(ns)
    eq(#rows, 15 + 2); eq(#folds(ns, "killed"), 0)
    eq(rows[1], "o Highlord Omokk"); eq(rows[8], "o Overlord Wyrmthalak"); eq(rows[9], "+ 7 rares")
    eq(rows[10], "o Pyroguard Emberseer"); eq(rows[16], "o General Drakkisath"); eq(rows[17], "+ 1 rare")
    toggle(ns, "rares")
    rows = shown(ns)
    eq(#rows, 15 + 2 + 8); eq(rows[9], "- 7 rares"); eq(rows[10], "* Spirestone Butcher [Rare]")
    eq(rows[25], "* Jed Runewatcher [Rare]")
end)

test("a wing where everything died keeps its heading over its killed line", function()
    local ns = inside("Blackrock Spire", 229)
    kill(4242, "Surprise Guest")
    eq(headings(ns), "Lower Spire,Upper Spire,Other")
    local rows = shown(ns)
    eq(rows[#rows], "+ 1 killed"); eq(#rows, 15 + 2 + 1)
end)

test("a list drawn without bosses hides its fold lines too", function()
    local ns, LW = inside()
    kill(595)
    eq(#folds(ns, "killed"), 1)
    ns.BossList:Draw(LW.frame, nil, 0, 8, 204)
    eq(#shown(ns), 0); eq(#folds(ns, "killed"), 0); eq(#folds(ns, "rares"), 0)
end)

test("fold lines are made once and reused", function()
    local ns, LW = inside("Blackrock Spire", 229)
    kill(4242, "Surprise Guest"); toggle(ns, "rares"); toggle(ns, "killed"); LW:Refresh()
    local made = mock.created
    for _ = 1, 5 do toggle(ns, "rares"); toggle(ns, "killed"); click(LW, true); click(LW, true); LW:Refresh() end
    eq(mock.created, made)
end)

test("the compact view drops the tooltip's hint about the dungeon's name", function()
    local ns, LW = inside()
    LW:SetCompact(true)
    LW:ShowTooltip(LW.frame)
    ok(not tipText(ns):find("dungeon's name", 1, true))
    LW:SetCompact(false)
    ok(tipText(ns):find("Click the dungeon's name", 1, true))
end)

test("a press on a fold line that moves the window doesn't open the line", function()
    local ns = inside()
    kill(595)
    local f = folds(ns, "killed")[1]
    f:GetScript("OnMouseDown")(f, "LeftButton")
    mock.cursor = { 640, 500 }
    f:Click("LeftButton")
    mock.cursor = { 600, 500 }
    eq(TacoSeshDB.settings.live.bossKilledOpen, false)
    f:GetScript("OnMouseDown")(f, "LeftButton"); f:Click("LeftButton")
    eq(TacoSeshDB.settings.live.bossKilledOpen, true)
end)

test("leaving the window from a fold line hides the grip, not the minimize button", function()
    local ns, LW = inside()
    kill(595)
    local f = folds(ns, "killed")[1]
    LW.frame._over = true; f:GetScript("OnEnter")(f)
    eq(LW.grip:IsShown(), true); eq(LW.compactButton:IsShown(), true)
    LW.frame._over = nil; f:GetScript("OnLeave")(f)
    eq(LW.grip:IsShown(), false); eq(LW.compactButton:IsShown(), true)
end)

test("a death nobody hovered over shows in the list at once", function()
    local ns = inside()
    FireEvent("UNIT_DIED", "Creature-0-4170-209-18-10081-00005A1B2C")
    eq(shown(ns)[9], "+ 1 killed")
end)
