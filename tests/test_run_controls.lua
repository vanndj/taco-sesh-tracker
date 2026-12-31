-- Play, pause and stop for manual runs: the run's clock and totals, the buttons and the rename box.

local function cur(ns) return ns.Session:Current() end
local function run(ns) return ns.Session:ActiveRun() end

-- With Auctionator there, so auction value is recorded too.
local function auctionator()
    Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function() return nil end } } }
end

local function farm(name)
    local ns = boot(auctionator)
    ns.Session:StartRun(name or "Herbs", "manual")
    return ns
end

local function enter(name, kind)
    mock.inInstance, mock.instanceType, mock.instanceName = true, kind or "party", name
    FireEvent("PLAYER_ENTERING_WORLD")
end

-- One of everything a run counts.
local function earn(ns)
    ns:Fire("XP", "kill", 100); ns:Fire("GOLD", "loot", 50); ns:Fire("REPAIR", 5); ns:Fire("DEATH")
    ns:Fire("LOOT", "[a]", 2, 3); ns:Fire("KILL", "C-1")
    local sets = ns.Session:Sets()
    ns:Fire("LOOT_VALUE", 7, sets); ns:Fire("AUCTION_VALUE", 9, sets)
    ns:Fire("HONOR", 11); ns:Fire("HONOR_KILL", 1); ns:Fire("KILLING_BLOW", 1); ns:Fire("RANK_POINTS", 3)
    ns:Fire("REP", 1, "Booty Bay", 13); ns:Fire("JUMP", 1)
end

local function check(ns, st, n, who)
    local S = ns.Stats
    eq(S.TotalXP(st), 100 * n, who .. " xp"); eq(st.gold.loot, 50 * n, who .. " gold"); eq(st.gold.repairs, 5 * n, who .. " repairs")
    eq(st.deaths, n, who .. " deaths"); eq(st.loot.count, 2 * n, who .. " loot"); eq(st.kills, n, who .. " kills")
    eq(st.lootValue, 7 * n, who .. " loot value"); eq(st.auctionValue, 9 * n, who .. " auction value")
    eq(st.honor, 11 * n, who .. " honor"); eq(st.honorKills, n, who .. " honorable kills")
    eq(st.killingBlows, n, who .. " killing blows"); eq(st.rankPoints, 3 * n, who .. " rank points")
    eq(st.rep[1].net, 13 * n, who .. " reputation"); eq(st.jumps, n, who .. " jumps")
end

---------------------------------------------------------------------------
-- The clock and the totals
---------------------------------------------------------------------------
test("what is earned while paused counts for the session and not the run", function()
    local ns = farm()
    Tick(100); earn(ns)
    ns.Session:PauseRun()
    Tick(200); earn(ns)
    ns.Session:ResumeRun()
    Tick(50); earn(ns)
    ns.Session:Tick()
    eq(run(ns).played, 150); eq(cur(ns).played, 350)
    check(ns, run(ns).stats, 2, "run")
    check(ns, cur(ns).stats, 3, "session")
    eq(run(ns).paused, nil)
end)

test("pause and resume split the time at the click, not at the heartbeat", function()
    local ns = farm()
    Tick(30); ns.Session:PauseRun()
    Tick(45); ns.Session:ResumeRun()
    Tick(10); ns.Session:StopRun()
    eq(cur(ns).runs[1].played, 40); eq(cur(ns).played, 85)
end)

test("the zone counts what happens while paused as it always does", function()
    local ns = farm()
    ns.Session:PauseRun()
    Tick(60); ns:Fire("KILL", "C-1")
    local kills, played = 0, 0
    for _, z in pairs(cur(ns).zones) do kills, played = kills + (z.kills or 0), played + (z.played or 0) end
    eq(kills, 1); eq(played, 60)
end)

test("a price that arrives late goes where the item was looted", function()
    local ns = farm()
    local link = "|Hitem:5|h[Herb]|h"
    mock.itemPrice = {}
    FireEvent("CHAT_MSG_LOOT", "You receive loot: " .. link .. ".")
    ns.Session:PauseRun()
    mock.itemPrice[link] = 10
    FireEvent("GET_ITEM_INFO_RECEIVED", 5)
    eq(run(ns).stats.lootValue, 10); eq(cur(ns).stats.lootValue, 10)
    mock.itemPrice[link] = nil
    FireEvent("CHAT_MSG_LOOT", "You receive loot: " .. link .. ".")
    ns.Session:ResumeRun()
    mock.itemPrice[link] = 10
    FireEvent("GET_ITEM_INFO_RECEIVED", 5)
    eq(run(ns).stats.lootValue, 10, "looted while paused"); eq(cur(ns).stats.lootValue, 20)
end)

test("time away while paused is not the run's", function()
    local ns = farm()
    Tick(60); ns.Session:PauseRun()
    mock.away = true; FireEvent("PLAYER_FLAGS_CHANGED", "player")
    Tick(600)
    ns.Session:ResumeRun()
    Tick(30)
    mock.away = false; FireEvent("PLAYER_FLAGS_CHANGED", "player")
    Tick(10); ns.Session:Tick()
    eq(run(ns).played, 100); eq(run(ns).away, 30); eq(cur(ns).away, 630)
    ok(run(ns).away <= run(ns).played)
end)

test("a battleground can't be paused, and a run only once", function()
    local ns = boot()
    eq(ns.Session:PauseRun(), nil); eq(ns.Session:ResumeRun(), nil)
    enter("Warsong Gulch", "pvp")
    eq(ns.Session:PauseRun(), nil); eq(run(ns).paused, nil)
    ns.Session:StartRun("Herbs", "manual")
    eq(ns.Session:ResumeRun(), nil)
    eq(ns.Session:PauseRun(), run(ns)); eq(ns.Session:PauseRun(), nil); eq(run(ns).paused, true)
    eq(ns.Session:ResumeRun(), run(ns)); eq(run(ns).paused, nil)
end)

test("a reload and a short relog keep a run paused", function()
    local ns = farm()
    Tick(60); ns.Session:PauseRun()
    ns = relog(0)
    eq(run(ns).paused, true)
    Tick(60)
    ns = relog(600)
    eq(run(ns).paused, true)
    Tick(60); ns.Session:Tick()
    eq(run(ns).played, 60); eq(cur(ns).played, 180)
end)

test("a session that timed out closes its paused run cleanly", function()
    local ns = farm()
    Tick(60); ns.Session:PauseRun(); Tick(60)
    local seen = ns.char.lastSeen
    ns = relog(45 * 60)
    local r = ns.char.sessions[1].runs[1]
    eq(r.paused, nil); eq(r.played, 60); eq(r.stop, seen); eq(run(ns), nil)
end)

test("stopping, a new session and a dungeon each end a paused run", function()
    local ns = farm()
    Tick(60); ns.Session:PauseRun(); Tick(60)
    ns.Session:StopRun()
    local r = cur(ns).runs[1]
    eq(r.paused, nil); eq(r.played, 60); eq(r.stop, mock.clock)

    ns.Session:StartRun("Ore", "manual"); ns.Session:PauseRun()
    ns.Session:NewSession()
    eq(ns.char.sessions[1].runs[2].paused, nil); ok(ns.char.sessions[1].runs[2].stop); eq(run(ns), nil)

    for _, case in ipairs({ { "The Deadmines", "party", "dungeon" }, { "Warsong Gulch", "pvp", "battleground" } }) do
        ns.Session:StartRun("Fish", "manual"); ns.Session:PauseRun()
        local manual = run(ns)
        enter(case[1], case[2])
        eq(manual.paused, nil); ok(manual.stop); eq(run(ns).kind, case[3]); eq(run(ns).paused, nil)
        mock.inInstance, mock.instanceType = false, "none"
        FireEvent("PLAYER_ENTERING_WORLD")
    end
end)

test("saved data without the field loads unchanged and a bad one is dropped", function()
    local ns = farm()
    Tick(60)
    ns = relog(0)
    eq(run(ns).paused, nil); Tick(10); ns.Session:Tick(); eq(run(ns).played, 70)
    for _, bad in ipairs({ "yes", 1, {}, false }) do
        run(ns).paused = bad
        ns = relog(0)
        eq(run(ns).paused, nil)
    end
    enter("Warsong Gulch", "pvp")
    run(ns).paused = true
    ns = relog(0)
    eq(run(ns).paused, nil, "not on a battleground run")
    cur(ns).runs[1].paused = true
    ns = relog(0)
    eq(cur(ns).runs[1].paused, nil, "not on a closed run")
end)

test("outside the runs includes what was paused", function()
    local ns = farm()
    Tick(100); ns:Fire("XP", "kill", 10)
    ns.Session:PauseRun(); Tick(200); ns:Fire("XP", "kill", 40)
    ns.Session:StopRun()
    local rest = ns.HistorySubject.Outside({ record = cur(ns) }, { tab = "xp" })
    eq(rest.n, 40); eq(rest.played, 200)
end)

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------
local function say(text)
    mock.printed = {}
    SlashCmdList.TACOSESH(text)
    return table.concat(mock.printed, "\n")
end

test("/taco run pause and resume, with a message when they don't apply", function()
    local ns = boot()
    ok(say("run pause"):find("No run is active.", 1, true)); ok(say("run resume"):find("No run is active.", 1, true))
    enter("Warsong Gulch", "pvp")
    ok(say("run pause"):find("A battleground run can't be paused.", 1, true))
    ok(say("run RESUME"):find("A battleground run can't be paused.", 1, true))
    say("run Herbs")
    ok(say("run resume"):find("The run isn't paused.", 1, true))
    Tick(720)
    ok(say("run Pause"):find("Run paused: Herbs (12m).", 1, true)); eq(run(ns).paused, true)
    ok(say("run pause"):find("The run is already paused.", 1, true))
    ok(say("run resume"):find("Run resumed: Herbs.", 1, true)); eq(run(ns).paused, nil)
    local help = say("help")
    ok(help:find("/taco run pause", 1, true)); ok(help:find("/taco run resume", 1, true))
end)

---------------------------------------------------------------------------
-- The live window
---------------------------------------------------------------------------
local function window(ns) ns.LiveWindow:Refresh(); return ns.LiveWindow, ns.LiveWindow.lines end
local function buttons(ns) local LW = ns.LiveWindow; return LW.playButton, LW.pauseButton, LW.stopButton, LW.nameButton end

local function shown(ns)
    local play, pause, stop, name = buttons(ns)
    local out = {}
    for _, b in ipairs({ { "play", play }, { "pause", pause }, { "stop", stop }, { "name", name } }) do
        if b[2]:IsVisible() then out[#out + 1] = b[1] end
    end
    return table.concat(out, " ")
end

test("play starts a run named after the zone, at once", function()
    local ns = boot(function(m) m.zoneText = "Elwynn Forest" end)
    local LW = window(ns)
    eq(shown(ns), "play")
    local height = LW.frame._height
    LW.playButton:Click("LeftButton")
    eq(run(ns).name, "Elwynn Forest"); eq(run(ns).kind, "manual")
    ok(not (LW.nameBox and LW.nameBox:IsShown()))
    eq(shown(ns), "pause stop name")
    ok(LW.frame._height > height, "the badge line")
    eq(LW.frame._height, height + 19, "only the badge is added")
end)

test("play takes the map's zone, and Manual run when the zone is unknown or hidden", function()
    local ns = boot(function(m)
        m.uiMap, m.zoneText = 1429, "Northshire"
        m.maps[1429] = { "Elwynn Forest", 3, 1 }
    end)
    window(ns).playButton:Click("LeftButton")
    eq(run(ns).name, "Elwynn Forest")
    for _, text in ipairs({ "", "secret" }) do
        ns = boot()
        mock.zoneText = text == "secret" and mock.secret() or text
        window(ns).playButton:Click("LeftButton")
        eq(run(ns).name, "Manual run")
    end
end)

test("pause, resume and stop work from the badge", function()
    local ns = farm()
    local LW, L = window(ns)
    Tick(720); LW:Refresh()
    eq(plain(L.runTime:GetText()), "12m")
    ok(plain(L.run:GetText()):find("Herbs", 1, true))
    LW.pauseButton:Click("LeftButton")
    eq(run(ns).paused, true)
    eq(plain(L.runTime:GetText()), "Paused 12m")
    ok(L.runTime:GetText():find(ns.Theme:Code("controls.pauseIcon"), 1, true), "amber")
    ok(L.run:GetText():find(ns.Theme:Code("text.liveMuted") .. "Herbs", 1, true), "greyed")
    eq(LW.pauseButton.play:IsShown(), true); eq(LW.pauseButton.pause:IsShown(), false)
    eq(shown(ns), "pause stop name")
    Tick(60); LW:Refresh(); eq(plain(L.runTime:GetText()), "Paused 12m")
    LW.pauseButton:Click("LeftButton")
    eq(run(ns).paused, nil); eq(plain(L.runTime:GetText()), "12m")
    eq(LW.pauseButton.pause:IsShown(), true); eq(LW.pauseButton.play:IsShown(), false)
    LW.stopButton:Click("LeftButton")
    eq(run(ns), nil); eq(shown(ns), "play")
end)

test("dungeon and raid runs have pause and stop, a battleground has no buttons", function()
    for _, case in ipairs({ { "The Deadmines", "party", "pause stop" }, { "Molten Core", "raid", "pause stop" }, { "Warsong Gulch", "pvp", "" } }) do
        for _, compact in ipairs({ false, true }) do
            local ns = boot()
            ns.LiveWindow:SetCompact(compact)
            enter(case[1], case[2])
            local _, L = window(ns)
            eq(shown(ns), case[3], case[1])
            if not compact and case[3] == "" then
                local p = L.runTime._points[1]
                eq(p[1], "RIGHT"); eq(p[2], -3, "the time sits where it did")
            end
        end
    end
end)

test("leaving a manual run for a dungeon leaves nothing of its pause, and a battleground puts the badge back", function()
    local ns = farm()
    ns.Session:PauseRun()
    window(ns)
    enter("The Deadmines")
    local _, L = window(ns)
    eq(shown(ns), "pause stop")
    ok(not L.run:GetText():find(ns.Theme:Code("text.liveMuted"), 1, true))
    enter("Warsong Gulch", "pvp"); window(ns)
    eq(shown(ns), ""); eq(L.runTime._points[1][2], -3)
end)

test("a command or an event updates the buttons at once", function()
    local ns = boot()
    say("run Herbs"); eq(shown(ns), "pause stop name")
    say("run pause"); eq(plain(ns.LiveWindow.lines.runTime:GetText()), "Paused 0s")
    say("run stop"); eq(shown(ns), "play")
end)

test("the buttons take right clicks, hover and drags like the rest of the window", function()
    local ns = farm()
    local LW = window(ns)
    local menus, toggles = 0, 0
    LW.OpenMenu = function() menus = menus + 1 end
    ns.History.Toggle = function() toggles = toggles + 1 end
    for _, b in ipairs({ LW.pauseButton, LW.stopButton, LW.nameButton, LW.playButton }) do
        b:Click("RightButton")
        mock.cursor = { 600, 500 }
        b:GetScript("OnMouseDown")(b)
        mock.cursor = { 700, 500 }
        b:Click("LeftButton")
        ok(b:GetScript("OnDragStart") and b:GetScript("OnDragStop"))
    end
    eq(menus, 4); eq(toggles, 0)
    eq(run(ns).paused, nil, "a drag is not a click"); eq(run(ns).name, "Herbs")
    ok(not (LW.nameBox and LW.nameBox:IsShown()))
end)

test("each button says what it does on hover", function()
    local ns = boot()
    local LW = window(ns)
    local function tip(b)
        b:GetScript("OnEnter")(b)
        local text = table.concat(mock.tooltip, "\n")
        eq(GameTooltip:IsShown(), true)
        ok(not (ns.LiveTooltip.frame and ns.LiveTooltip.frame:IsShown()), "the window's tooltip stays away")
        b:GetScript("OnLeave")(b)
        eq(GameTooltip:IsShown(), false)
        return text
    end
    eq(tip(LW.playButton), "Start a run")
    LW.playButton:Click("LeftButton")
    eq(tip(LW.pauseButton), "Pause: what you earn now counts for the session, not the run")
    eq(tip(LW.stopButton), "Stop and save the run")
    eq(tip(LW.nameButton), "Click to rename")
    LW.pauseButton:GetScript("OnEnter")(LW.pauseButton)
    LW.pauseButton._over = true
    LW.pauseButton:Click("LeftButton")
    eq(table.concat(mock.tooltip, "\n"), "Resume", "the open tooltip follows the click")
end)

test("the colors of the buttons come from the theme, in every theme", function()
    local ns = boot()
    local LW = ns.LiveWindow
    for _, t in ipairs(ns.Theme:List()) do
        ns.Theme:SetTheme(t.key)
        for _, path in ipairs({ "controls.playIcon", "controls.pauseIcon", "controls.stopIcon" }) do
            ok(ns.Theme:Get(path), t.key .. " " .. path)
        end
    end
    ns.Theme:SetTheme("default")
    local r, g, b = ns.Theme:Color("controls.stopIcon")
    local c = LW.stopButton.square._color
    eq(c[1], r); eq(c[2], g); eq(c[3], b)
end)

test("a long name gives way to the time and the buttons", function()
    for _, compact in ipairs({ false, true }) do
        local ns = farm("A very long name for a herb farm run indeed")
        ns.LiveWindow:SetCompact(compact)
        for _, paused in ipairs({ false, true }) do
            if paused then ns.Session:PauseRun() end
            local LW, L = window(ns)
            if compact then
                local used = L.compactLeft:GetStringWidth() + 6 + L.compactRight:GetStringWidth() + 36
                ok(used <= 204, "compact " .. tostring(paused) .. " " .. used)
                ok(plain(L.compactLeft:GetText()):find("...", 1, true))
                eq(L.compactRight._points[1][2], -44)
            else
                local used = 3 + L.run._width + 4 + L.runTime:GetStringWidth() + 31
                ok(used <= 208, "full " .. tostring(paused) .. " " .. used)
            end
        end
    end
end)

test("compact view: play when idle, and the buttons without another line", function()
    local ns = boot()
    local LW = ns.LiveWindow
    LW:SetCompact(true)
    eq(shown(ns), "play")
    local height = LW.frame._height
    LW.playButton:Click("LeftButton")
    eq(shown(ns), "pause stop name"); eq(LW.frame._height, height)
    Tick(720)
    LW.pauseButton:Click("LeftButton")
    ok(plain(LW.lines.compactLeft:GetText()):find("Paused 12m", 1, true), LW.lines.compactLeft:GetText())
    LW.stopButton:Click("LeftButton")
    eq(shown(ns), "play"); eq(LW.lines.compactRight._points[1][2], -8)
end)

test("compact view: stop stays clear of the size grip in the corner", function()
    local ns = farm()
    ns.LiveWindow:SetCompact(true)
    local LW = window(ns)
    local p = LW.stopButton._points[1]
    eq(p[1], "TOPRIGHT")
    ok(-p[2] >= 14, "the grip reaches 14 from the right edge, stop ends " .. -p[2] .. " from it")
end)

test("the minimize button sits right of the clock, and play left of it", function()
    local ns = boot()
    local LW, L = window(ns)
    local function anchor() return LW.compactButton._points[1] end
    eq(anchor()[1], "TOPRIGHT"); eq(LW.playButton._points[1][2], L.time); eq(LW.playButton._points[1][3], "LEFT")
    local x, y = anchor()[2], anchor()[3]
    LW.playButton:Click("LeftButton")
    eq(anchor()[2], x); eq(anchor()[3], y)
end)

test("compact view: the minimize button ends above stop, with room between them", function()
    for _, key in ipairs({ "default", "classic", "blizzard", "mage" }) do
        local ns = farm()
        ns.Theme:SetTheme(key)
        ns.LiveWindow:SetCompact(true)
        local LW = window(ns)
        local b = LW.compactButton
        local bottom = b._points[1][3] - b._height
        ok(bottom > LW.stopButton._points[1][3], key .. " " .. bottom .. " " .. LW.stopButton._points[1][3])
    end
end)

-- The header row from the left: title, play, the time line, the minimize button.
local function headerRow(ns)
    local LW, L = window(ns)
    local b = LW.compactButton
    local art = ns.Theme:ArtSpec("frame.liveArt")
    local plate = art and type(art.title) == "table" and ns.Theme.POINTS[art.title.point]
    local used = (plate and 0 or L.header:GetStringWidth()) + L.time:GetStringWidth() + 3 + b._width
    if LW.playButton:IsShown() then used = used + LW.playButton._width + 3 end
    return used, LW.width - 2 * (art and art.side or 8)
end

test("a long session time, AFK and play share the header without overlapping", function()
    for _, key in ipairs({ "default", "classic", "blizzard", "forever", "mage" }) do
        for _, compact in ipairs({ false, true }) do
            for _, wide in ipairs({ 1, 1.4 }) do
                local ns = boot(function(m) m.atlases = setmetatable({}, { __index = function()
                    return { file = "a", leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1 }
                end }) end)
                ns.Theme:SetTheme(key)
                ns.LiveWindow:SetCompact(compact)
                local L = ns.LiveWindow.lines
                for _, fs in ipairs({ L.header, L.time }) do
                    fs.GetStringWidth = function(self)
                        local text = plain(self:GetText() or "")
                        return #text * 0.55 * 10 * wide
                    end
                end
                mock.away = true; FireEvent("PLAYER_FLAGS_CHANGED", "player")
                Tick(720)
                mock.away = false; FireEvent("PLAYER_FLAGS_CHANGED", "player")
                ns.Session:Current().played = 45240
                local label = key .. (compact and " compact " or " full ") .. wide
                local used, room = headerRow(ns)
                ok(used <= room, label .. " " .. used .. " > " .. room)
                ok(plain(L.time:GetText()):find("12h 34m", 1, true), label)
                mock.away = true; FireEvent("PLAYER_FLAGS_CHANGED", "player")
                used, room = headerRow(ns)
                -- The live "AFK" is a state and always shows; it fits at the usual font widths.
                if wide == 1 then ok(used <= room, label .. " away " .. used .. " > " .. room) end
                L.header.GetStringWidth, L.time.GetStringWidth = nil, nil
                mock.away = false; FireEvent("PLAYER_FLAGS_CHANGED", "player")
            end
        end
    end
end)

test("the AFK note makes room for the play button", function()
    local ns = boot()
    local LW, L = window(ns)
    mock.away = true; FireEvent("PLAYER_FLAGS_CHANGED", "player")
    Tick(720)
    mock.away = false; FireEvent("PLAYER_FLAGS_CHANGED", "player")
    LW:Refresh()
    ok(plain(L.time:GetText()):find("12min AFK", 1, true))
    local need = L.time:GetStringWidth()
    L.header.GetStringWidth = function() return 204 - 21 - need - 5 end
    LW:Refresh()
    ok(not plain(L.time:GetText()):find("AFK", 1, true), "no room beside play")
    ns.Session:StartRun("Herbs", "manual")
    LW:Refresh()
    ok(plain(L.time:GetText()):find("12min AFK", 1, true), "room without it")
end)

test("locked and scaled windows keep working buttons", function()
    local ns = boot()
    local LW = ns.LiveWindow
    LW:SetLocked(true)
    for _, scale in ipairs({ 0.6, 1.5 }) do
        LW:SetScale(scale)
        window(ns).playButton:Click("LeftButton")
        ok(run(ns))
        LW.stopButton:Click("LeftButton")
        eq(run(ns), nil)
    end
end)

test("the tooltip and the minimap button say a run is paused", function()
    local ns = farm()
    Tick(720)
    ns.LiveTooltip:Show(ns.LiveWindow.frame)
    ok(tipText(ns):find("Click the run's name to rename it", 1, true), tipText(ns))
    ok(table.concat(ns.MinimapButton:TooltipLines(), "\n"):find("Run: Herbs (12m)", 1, true))
    ns.Session:PauseRun()
    ns.LiveTooltip:Refresh()
    ok(tipText(ns):find("Run paused.", 1, true), tipText(ns))
    ok(table.concat(ns.MinimapButton:TooltipLines(), "\n"):find("Run: Herbs (12m, paused)", 1, true))
end)

---------------------------------------------------------------------------
-- Renaming
---------------------------------------------------------------------------
local function rename(ns)
    window(ns).nameButton:Click("LeftButton")
    return ns.LiveWindow.nameBox
end

local function enterKey(box) box.edit:GetScript("OnEnterPressed")(box.edit) end

local function recent(box)
    local names = {}
    for _, b in ipairs(box.recent) do
        if b:IsShown() then names[#names + 1] = b.label:GetText() end
    end
    return table.concat(names, ",")
end

test("clicking the name opens a rename box with the name filled in and selected", function()
    local ns = boot()
    for _, name in ipairs({ "Ore", "Fish", "Skins" }) do ns.Session:StartRun(name, "manual"); ns.Session:StopRun() end
    ns.Session:StartRun("Herbs", "manual")
    local box = rename(ns)
    eq(box:IsShown(), true); eq(box.header:GetText(), "Name this run"); eq(box.start.label:GetText(), "Save")
    eq(box.edit:GetText(), "Herbs"); eq(box.edit:HasFocus(), true); eq(box.edit._highlighted, true)
    eq(recent(box), "Skins,Fish,Ore")
end)

test("Enter, Save and a recent name rename the run and nothing else", function()
    local ns = farm()
    Tick(300); ns:Fire("KILL", "C-1"); ns.Session:PauseRun()
    local r = run(ns)
    local start, played, kills = r.start, r.played, r.stats.kills
    local box = rename(ns)
    box.edit:SetText("  Mageroyal  ")
    enterKey(box)
    eq(run(ns), r); eq(r.name, "Mageroyal"); eq(box:IsShown(), false); eq(box.edit:HasFocus(), false)
    eq(r.start, start); eq(r.played, played); eq(r.stats.kills, kills); eq(r.paused, true); eq(#cur(ns).runs, 1)
    ok(plain(ns.LiveWindow.lines.run:GetText()):find("Mageroyal", 1, true))
    box = rename(ns); box.edit:SetText("stop"); box.start:Click()
    eq(r.name, "stop"); eq(run(ns), r)
    ns.Session:StopRun(); ns.Session:StartRun("Ore", "manual")
    box = rename(ns)
    box.recent[1]:Click()
    eq(run(ns).name, "stop"); eq(#cur(ns).runs, 2)
end)

test("Escape, Cancel and an empty name leave the name alone", function()
    local ns = farm()
    local box = rename(ns)
    box.edit:SetText("x"); box.edit:GetScript("OnEscapePressed")(box.edit)
    eq(box:IsShown(), false); eq(run(ns).name, "Herbs")
    box = rename(ns); eq(box.edit:GetText(), "Herbs"); box.edit:SetText("x"); box.cancel:Click()
    eq(run(ns).name, "Herbs")
    box = rename(ns); box.edit:SetText("  "); enterKey(box)
    eq(box:IsShown(), true); eq(box.start:IsEnabled(), false); eq(run(ns).name, "Herbs")
end)

test("pausing keeps the box open, and the run ending closes it", function()
    local enders = {
        function(ns) ns.Session:StopRun() end,
        function(ns) ns.Session:NewSession() end,
        function(ns) ns.Session:StartRun("Deadmines", "dungeon") end,
        function(ns) ns.Session:StartRun("Ore", "manual") end,
    }
    for i, finish in ipairs(enders) do
        local ns = farm()
        local r = run(ns)
        local box = rename(ns)
        box.edit:SetText("Other")
        ns.Session:PauseRun()
        eq(box:IsShown(), true, "pause"); eq(box.edit:GetText(), "Other")
        finish(ns)
        eq(box:IsShown(), false, "ender " .. i)
        enterKey(box)
        eq(r.name, "Herbs", "ender " .. i); ok(not (run(ns) and run(ns).name == "Other"))
    end
end)

test("a long name from the command is not cut by the box", function()
    local name = string.rep("ab", 30)
    local ns = farm(name)
    local box = rename(ns)
    ok(box.edit._maxLetters >= #name)
    enterKey(box)
    eq(run(ns).name, name)
end)

---------------------------------------------------------------------------
-- Names in other alphabets, and clicks that come in twos
---------------------------------------------------------------------------
test("a long name of accented or other letters is cut at whole letters in compact view", function()
    for _, letter in ipairs({ "\195\169", "\208\187", "\230\163\174" }) do
        local ns = farm("Ab" .. string.rep(letter, 40))
        ns.LiveWindow:SetCompact(true)
        for _, paused in ipairs({ false, true }) do
            if paused then ns.Session:PauseRun() end
            -- A loop that never ends fails here instead of hanging the run.
            local L = ns.LiveWindow.lines
            local set, n = L.compactLeft.SetText, 0
            L.compactLeft.SetText = function(self, text)
                n = n + 1
                ok(n < 500, "the cut never ends")
                return set(self, text)
            end
            ns.LiveWindow:Refresh()
            L.compactLeft.SetText = set
            local text = plain(L.compactLeft:GetText())
            local name = text:match("^(.-)%.%.%.")
            ok(name, text)
            eq(name, "Ab" .. string.rep(letter, (#name - 2) / #letter), "whole letters")
            if paused and text:find("Paused", 1, true) then
                local letters = select(2, name:gsub("[^\128-\191]", ""))
                ok(letters >= 6, "kept " .. letters .. " letters: " .. text)
            end
        end
    end
end)

test("a second click right after a run button does nothing to the window", function()
    local ns = boot()
    local LW = window(ns)
    local toggles = 0
    ns.History.Toggle = function() toggles = toggles + 1 end
    local function clickWindow()
        LW.frame:GetScript("OnMouseDown")(LW.frame)
        LW.frame:GetScript("OnMouseUp")(LW.frame, "LeftButton")
    end
    -- The minimize button never moves, so it works right after a run button.
    LW.playButton:Click("LeftButton")
    LW.compactButton:Click("LeftButton")
    eq(TacoSeshDB.settings.live.compact, true)
    LW.compactButton:Click("LeftButton")
    eq(TacoSeshDB.settings.live.compact, false)
    -- Stop, then whatever is under the cursor once the badge is gone.
    Tick(1)
    LW.stopButton:Click("LeftButton")
    clickWindow(); eq(toggles, 0)
    Tick(1)
    clickWindow(); eq(toggles, 1)
    LW.compactButton:Click("LeftButton")
    eq(TacoSeshDB.settings.live.compact, true)
end)

test("renaming starts at the front of the name, and its tooltip doesn't come back over the box", function()
    local ns = farm()
    local LW = window(ns)
    local box = rename(ns)
    eq(box.edit._cursor, 0)
    box.cancel:Click()
    LW.nameButton._over = true
    LW.nameButton:GetScript("OnEnter")(LW.nameButton)
    LW.nameButton:Click("LeftButton")
    eq(GameTooltip:IsShown(), false)
end)
