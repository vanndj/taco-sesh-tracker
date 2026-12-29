local AD, SG, BB = 529, 730, 21

local function setup(level)
    return function(m)
        m.level = level or 60
        m.honor = { quantity = 8640, maxQuantity = 25000 }
        m.factions = {
            [AD] = { name = "Argent Dawn", standing = 5180, reaction = 5, low = 3000, high = 9000 },
            [SG] = { name = "Stormpike Guard", standing = 14400, reaction = 6, low = 9000, high = 21000 },
            [BB] = { name = "Booty Bay", standing = 500 },
        }
    end
end
local function enterBG(name)
    mock.inInstance, mock.instanceType, mock.instanceName = true, "pvp", name or "Warsong Gulch"
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
end
local function session(ns, played) local s = ns.Session:Current(); s.played = played or 3600; return s end
local function plain(t)
    return (tostring(t or ""):gsub("|T.-|t%s?", ""):gsub("|A.-|a", "<pin>"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local function refresh(ns) ns.LiveWindow:Refresh(); return ns.LiveWindow.lines end
local function shown(ns) -- the visible rows between the bar and the divider, top to bottom
    refresh(ns)
    local out = {}
    for _, row in ipairs(ns.LiveWindow.visibleRows) do
        local net = row.left == ns.LiveWindow.lines.repName and " " .. ns.LiveWindow.lines.repNet:GetText() or ""
        out[#out + 1] = plain(row.left:GetText() .. net) .. " | " .. plain(row.right:GetText())
    end
    return out
end

test("a leveling session shows only what it always did", function()
    local ns = boot(setup(20)); session(ns)
    local rows = shown(ns)
    eq(#rows, 1); ok(rows[1]:find("/hr | Net")); eq(ns.LiveWindow.frame._height, 104)
    eq(ns.LiveWindow.lines.heroUnit:GetText(), "XP / hr")
    ns.LiveWindow:ShowTooltip(ns.LiveWindow.frame)
    local tip = tipText(ns)
    ok(not tip:find("Honor")); ok(not tip:find("Reputation"))
end)

test("the big number is automatic: xp, gold at max level, honor in a battleground", function()
    local ns = boot(setup(20)); local s = session(ns)
    eq(ns.LiveWindow:HeroStat(s), "xp")
    enterBG(); eq(ns.LiveWindow:HeroStat(s), "honor")
    mock.inInstance, mock.instanceType = false, "none"; FireEvent("PLAYER_ENTERING_WORLD", false, false)
    eq(ns.LiveWindow:HeroStat(s), "xp"); mock.level = 60; eq(ns.LiveWindow:HeroStat(s), "gold")
end)

test("a pin wins over automatic, and falls back when it has nothing to show", function()
    local ns = boot(setup(60)); local s = session(ns); local live = TacoSeshDB.settings.live
    eq(live.hero, "auto")
    live.hero = "xp"; eq(ns.LiveWindow:HeroStat(s), "gold")
    live.hero = "honor"; eq(ns.LiveWindow:HeroStat(s), "gold"); s.stats.honor = 5; eq(ns.LiveWindow:HeroStat(s), "honor")
    live.hero = "rep"; eq(ns.LiveWindow:HeroStat(s), "gold")
    eq(plain(refresh(ns).heroUnit:GetText()), "gold / hr")
    ns:Fire("REP", AD, "Argent Dawn", 10); eq(ns.LiveWindow:HeroStat(s), "rep"); eq(live.hero, "rep")
    eq(plain(refresh(ns).heroUnit:GetText()), "rep / hr <pin>")
    live.hero = "gold"; enterBG(); eq(ns.LiveWindow:HeroStat(s), "gold")
    live.hero = "nonsense"; eq(ns.LiveWindow:HeroStat(s), "honor")
end)

test("honor as the big number", function()
    local ns = boot(setup()); enterBG(); local s = session(ns, 4200); s.stats.honor, s.stats.honorKills = 2310, 34
    local L = refresh(ns)
    eq(L.hero:GetText(), "1,980"); eq(L.heroUnit:GetText(), "honor / hr")
    eq(L.ttlLabel:GetText(), "to cap"); eq(L.ttl:GetText(), "8h 15m")
    eq(L.barText:GetText(), "8,640 / 25,000 (34%)")
    local c = ns.LiveWindow.bar._color; eq(c[1], 0.64); eq(c[2], 0.14); eq(c[3], 0.12)
    eq(ns.LiveWindow.bar._max, 25000); eq(ns.LiveWindow.bar._value, 8640)
    local rows = shown(ns)
    eq(rows[1], "Gained +2,310 | 34 honorable kills"); ok(rows[2]:find("Net")); eq(#rows, 2)
    s.stats.honorKills = 1; eq(shown(ns)[1], "Gained +2,310 | 1 honorable kill")
end)

-- Alterac Valley an hour and a half into the session, with reputation earned in the match.
local function alterac(m)
    local ns = boot(function(x) setup()(x); if m then m(x) end end)
    ns:Fire("REP", AD, "Argent Dawn", 5000) -- a farm earlier in the session
    enterBG("Alterac Valley"); local s = session(ns, 5400); mock.honor = { quantity = 11900, maxQuantity = 25000 }
    ns:Fire("HONOR", 2700); ns:Fire("HONOR_KILL", 41)
    return ns, s
end

test("a battleground that pays reputation shows both rates as big numbers", function()
    local ns = alterac(); local L, LW = refresh(ns), ns.LiveWindow
    eq(L.hero2:IsShown(), false); eq(L.ttlLabel:GetText(), "to cap"); eq(L.ttl:IsShown(), true); eq(LW.bar2:IsShown(), false)
    ns:Fire("REP", SG, "Stormpike Guard", 1125); refresh(ns)
    eq(L.hero:GetText(), "1,800"); eq(L.heroUnit:GetText(), "honor / hr"); eq(L.hero2:GetText(), "750"); eq(L.hero2Unit:GetText(), "rep / hr")
    eq(L.hero2:IsShown(), true); eq(L.hero._fontSize, L.hero2._fontSize); eq(L.ttlLabel:IsShown(), false); eq(L.ttl:IsShown(), false)
    eq(L.barText:GetText(), "11,900 / 25,000 (47%)"); eq(L.barText2:GetText(), "Stormpike Guard: 5,400 / 12,000")
    eq(LW.bar2._color[1], 0.6); eq(LW.bar2._value, 5400); eq(LW.bar2:IsShown(), true)
    local rows = shown(ns)
    eq(#rows, 3); eq(rows[1], "Honor +2,700  41 HK | cap 7h 16m"); eq(rows[2], "Rep +1,125 | Revered 8h 48m"); ok(rows[3]:find("Net"))
    eq(LW.frame._height, 104 + 19 + 16 + 28) -- the run badge, a second bar and two more rows
end)

test("leaving the battleground goes back to one number", function()
    local ns = alterac(); ns:Fire("REP", SG, "Stormpike Guard", 1125); refresh(ns)
    mock.inInstance, mock.instanceType = false, "none"; FireEvent("PLAYER_ENTERING_WORLD", false, false)
    local L = refresh(ns)
    eq(L.heroUnit:GetText(), "gold / hr"); eq(L.hero2:IsShown(), false); eq(L.hero2Unit:IsShown(), false)
    eq(ns.LiveWindow.bar2:IsShown(), false); eq(L.ttl:IsShown(), true)
end)

test("an honor pin keeps the pair; any other pin is one number", function()
    local ns = alterac(); ns:Fire("REP", SG, "Stormpike Guard", 1125); local live = TacoSeshDB.settings.live
    live.hero = "honor"; eq(refresh(ns).hero2:IsShown(), true); eq(plain(ns.LiveWindow.lines.heroUnit:GetText()), "honor / hr <pin>")
    live.hero = "rep"; local L = refresh(ns); eq(L.hero2:IsShown(), false); ok(L.barText:GetText():find("^Argent Dawn"))
    live.hero = "gold"; eq(refresh(ns).hero2:IsShown(), false)
end)

test("the pair at the cap, at Exalted, on a loss and when unreadable", function()
    local ns, s = alterac(); ns:Fire("REP", SG, "Stormpike Guard", 1125); local LW = ns.LiveWindow
    mock.honor.quantity = 25000
    mock.factions[SG] = { name = "Stormpike Guard", standing = 42500, reaction = 8, low = 42000, high = 42999 }
    FireEvent("UPDATE_FACTION"); s.stats.rep[SG].net = 1125
    local rows = shown(ns)
    ok(rows[1]:find("| cap reached$")); eq(rows[2], "Rep +1,125 | Exalted"); eq(LW.lines.barText2:GetText(), "Stormpike Guard: Exalted")
    s.stats.rep[SG].net = -300; mock.factions[SG] = { name = "Stormpike Guard", standing = 14400, reaction = 6, low = 9000, high = 21000 }
    eq(shown(ns)[2], "Rep -300 | Revered —"); ok(LW.lines.hero2:GetText():find("|cffff7f7f%-200"))
    mock.factions[SG] = nil; mock.honor = nil; rows = shown(ns)
    eq(LW.bar:IsShown(), false); eq(LW.bar2:IsShown(), false); eq(LW.lines.hero2:IsShown(), true)
    ok(rows[1]:find("| cap —$")); eq(rows[2], "Rep -300 | —")
end)

test("two big numbers too wide for the window are both shortened", function()
    local ns, s = alterac(); ns:Fire("REP", SG, "Stormpike Guard", 450); s.played = 3600; s.stats.honor = 12300
    local L = refresh(ns); eq(L.hero:GetText(), "12.3k"); eq(L.hero2:GetText(), "450")
end)

test("full honor says to spend it", function()
    local ns = boot(setup()); enterBG(); session(ns).stats.honor = 100; mock.honor.quantity = 25000
    local L = refresh(ns)
    eq(L.ttlLabel:GetText(), "cap reached"); eq(plain(L.ttl:GetText()), "Spend it")
    eq(L.barText:GetText(), "25,000 / 25,000 (100%)"); ok(ns.LiveWindow.bar._color[1] > 0.7)
end)

test("an unreadable cap hides the bar; no rate shows a dash", function()
    local ns = boot(setup()); enterBG(); session(ns, 40)
    eq(refresh(ns).hero:GetText(), "—"); eq(ns.LiveWindow.lines.ttl:GetText(), "—"); eq(ns.LiveWindow.bar:IsShown(), true)
    mock.honor = nil; session(ns, 3600).stats.honor = 50
    eq(refresh(ns).ttl:GetText(), "—"); eq(ns.LiveWindow.bar:IsShown(), false)
end)

test("reputation as the big number", function()
    local ns = boot(setup()); local s = session(ns, 7200); TacoSeshDB.settings.live.hero = "rep"
    ns:Fire("REP", AD, "Argent Dawn", 1240)
    local L = refresh(ns)
    eq(L.hero:GetText(), "620"); eq(L.ttlLabel:GetText(), "to Honored"); eq(L.ttl:GetText(), "6h 9m")
    eq(L.barText:GetText(), "Argent Dawn: 2,180 / 6,000 (36%)"); eq(ns.LiveWindow.bar._color[1], 0.5)
    eq(shown(ns)[1], "Gained +1,240 | Friendly")
    s.stats.rep[AD].net = -100
    eq(shown(ns)[1], "Lost -100 | Friendly"); eq(L.ttl:GetText(), "—"); eq(plain(L.hero:GetText()), "-50")
end)

test("exalted has nothing to count down to", function()
    local ns = boot(setup()); session(ns); TacoSeshDB.settings.live.hero = "rep"
    mock.factions[AD] = { name = "Argent Dawn", standing = 42500, reaction = 8, low = 42000, high = 42999 }
    FireEvent("UPDATE_FACTION")
    local L = refresh(ns)
    eq(L.ttlLabel:GetText(), "standing"); eq(plain(L.ttl:GetText()), "Exalted")
    eq(L.barText:GetText(), "Argent Dawn: Exalted"); eq(ns.LiveWindow.bar._value, ns.LiveWindow.bar._max)
end)

test("an unreadable standing hides the bar", function()
    local ns = boot(setup()); session(ns); TacoSeshDB.settings.live.hero = "rep"
    ns:Fire("REP", 12345, "Secret Society", 10)
    eq(refresh(ns).ttl:GetText(), "—"); eq(ns.LiveWindow.bar:IsShown(), false); eq(shown(ns)[1], "Gained +10 | ")
end)

test("a bar text too long for the window loses its percentage", function()
    local ns = boot(setup()); session(ns); TacoSeshDB.settings.live.hero = "rep"
    mock.factions[AD].name = "Theramore Expedition Force"; ns:Fire("REP", AD, "Theramore Expedition Force", 10)
    eq(refresh(ns).barText:GetText(), "Theramore Expedition Force: 2,180 / 6,000"); ok(ns.LiveWindow.lines.barText._width > 0)
    TacoSeshDB.settings.live.hero = "auto"; refresh(ns); mock.level = 20; refresh(ns)
    eq(ns.LiveWindow.lines.barText._width, 0)
end)

test("honor, reputation and gold rows follow in order when they aren't the big number", function()
    local ns = boot(setup(20)); local s = session(ns, 5400); s.stats.honor, s.stats.honorKills = 2700, 41
    ns:Fire("REP", SG, "Stormpike Guard", 1125); ns:Fire("REP", BB, "Booty Bay", -25)
    local rows = shown(ns)
    eq(#rows, 3); eq(rows[1], "Honor +2,700  41 HK | 1,800/hr"); eq(rows[2], "Stormpike Guard +1,125 | 750/hr"); ok(rows[3]:find("Net"))
    eq(ns.LiveWindow.frame._height, 104 + 28)
    mock.level = 60; rows = shown(ns); eq(#rows, 2); ok(rows[2]:find("Stormpike"))
    enterBG(); rows = shown(ns); eq(#rows, 3); ok(rows[1]:find("^Gained")); ok(rows[2]:find("Stormpike")); ok(rows[3]:find("Net"))
    eq(ns.LiveWindow.lines.hero2:IsShown(), false) -- reputation from before this match: still one number
end)

test("a reputation loss is red", function()
    local ns = boot(setup()); session(ns, 2700); ns:Fire("REP", BB, "Booty Bay", -125)
    eq(shown(ns)[1], "Booty Bay -125 | -167/hr"); ok(ns.LiveWindow.lines.repNet:GetText():find("|cffff7f7f%-125"))
end)

test("a long faction name is cut to leave room for the numbers", function()
    local ns = boot(setup()); session(ns); ns:Fire("REP", 2799, "Theramore Expeditionary Force", 1125); refresh(ns)
    local w = ns.LiveWindow.lines.repName._width
    ok(w > 0 and w < 204)
    ns.Session:Current().stats.rep = {}; ns:Fire("REP", BB, "Booty Bay", 5); refresh(ns)
    eq(ns.LiveWindow.lines.repName._width, 0)
end)

test("the run badge shows the battleground icon of the player's side", function()
    local ns = boot(setup()); enterBG(); ok(refresh(ns).run:GetText():find("INV_BannerPVP_02"))
    mock.faction = "Horde"; ok(refresh(ns).run:GetText():find("INV_BannerPVP_01"))
end)

test("the menu offers the big number choices and marks the current one", function()
    local ns = boot(setup(20))
    local function choices()
        for _, item in ipairs(ns.LiveWindow:MenuItems()) do if item.choices then return item.choices, item.text end end
    end
    local list, title = choices()
    eq(title, "Big number"); eq(#list, 7); eq(list[6].text, "Farm value"); eq(list[7].text, "Farm value (auction)"); eq(list[1].text, "Automatic"); eq(list[5].text, "Reputation")
    eq(list[1].checked(), true); eq(list[3].checked(), false)
    list[3].func(); eq(TacoSeshDB.settings.live.hero, "gold"); eq(list[3].checked(), true); eq(list[1].checked(), false)
    ok(plain(ns.LiveWindow.lines.heroUnit:GetText()):find("gold / hr <pin>"))
end)

test("the menu uses a radio submenu, or plain marked items on an older client", function()
    local ns = boot(setup(20)); local radios, buttons = {}, {}
    session(ns).stats.honor = 5
    MenuUtil = { CreateContextMenu = function(_, build)
        local root = { CreateTitle = function() end }
        function root:CreateButton(text)
            buttons[#buttons + 1] = text
            local entry = { CreateRadio = function(_, label, isSelected, setSelected)
                radios[#radios + 1] = { label, isSelected, setSelected }
                return { SetEnabled = function() end }
            end }
            function entry:CreateButton() return entry end
            return entry
        end
        build(nil, root)
    end }
    ns.LiveWindow:OpenMenu({})
    eq(#radios, 22) -- seven for the big number, one per theme
    eq(radios[1][2](), true); radios[4][3](); eq(TacoSeshDB.settings.live.hero, "honor")
    ok(table.concat(buttons, ","):find("Big number"))
    MenuUtil = nil; local menu
    EasyMenu = function(m) menu = m end
    ns.LiveWindow:OpenMenu({})
    local marked = {}
    for _, item in ipairs(menu) do
        if item.checked and item.text:find("^Big number") then marked[#marked + 1] = item.text end
    end
    eq(#marked, 1); eq(marked[1], "Big number: Honor")
    for _, item in ipairs(menu) do if item.text == "Big number: XP" then item.func() end end
    eq(TacoSeshDB.settings.live.hero, "xp")
end)

local function heroChoices(ns)
    local out = {}
    for _, item in ipairs(ns.LiveWindow:MenuItems()) do
        if item.text == "Big number" then for _, c in ipairs(item.choices) do out[c.text] = c end end
    end
    return out
end
local function greyed(ns)
    local choices, out = heroChoices(ns), {}
    for _, c in ipairs(ns.LiveWindow.HERO_CHOICES) do
        if choices[c.text].disabled then out[#out + 1] = c.text end
    end
    return table.concat(out, ",")
end

test("XP is greyed at max level only", function()
    local ns = boot(setup(20)); local s = session(ns); s.stats.honor, s.stats.auctionValue = 5, 0; ns:Fire("REP", AD, "Argent Dawn", 10)
    eq(greyed(ns), "")
    mock.level = 60; eq(greyed(ns), "XP")
end)

test("Honor and Reputation are greyed until this session earns some", function()
    local ns = boot(setup(20)); local s = session(ns); s.stats.auctionValue = 0
    eq(greyed(ns), "Honor,Reputation")
    s.stats.honor = 5; eq(greyed(ns), "Reputation")
    ns:Fire("REP", AD, "Argent Dawn", 10); eq(greyed(ns), "")
end)

test("a greyed pin shows Automatic as selected and is kept", function()
    local ns = boot(setup(60)); local s = session(ns); local live = TacoSeshDB.settings.live
    for _, hero in ipairs({ "xp", "honor", "rep", "nonsense" }) do
        live.hero = hero
        local choices = heroChoices(ns)
        eq(choices.Automatic.checked(), true)
        for text, c in pairs(choices) do if text ~= "Automatic" then eq(c.checked(), false) end end
        eq(live.hero, hero)
    end
    live.hero = "honor"; s.stats.honor = 5
    local choices = heroChoices(ns)
    eq(choices.Honor.checked(), true); eq(choices.Automatic.checked(), false)
end)

test("a choice greyed when the menu opened stays unselected while it is open", function()
    local ns = boot(setup(60)); local s = session(ns); TacoSeshDB.settings.live.hero = "honor"
    local choices = heroChoices(ns)
    s.stats.honor = 5
    eq(choices.Honor.checked(), false); eq(choices.Automatic.checked(), true)
end)

test("the menu and the big number agree on which pins can show", function()
    local ns = boot(setup(20)); local s = session(ns); local live = TacoSeshDB.settings.live
    local function check()
        local choices = heroChoices(ns)
        for _, c in ipairs(ns.LiveWindow.HERO_CHOICES) do
            if c.key ~= "auto" then
                live.hero = c.key
                local hero, pinned = ns.LiveWindow:HeroStat(s)
                eq(pinned, not choices[c.text].disabled)
                eq(choices[c.text].checked(), pinned)
                if pinned then eq(hero, c.key) end
            end
        end
    end
    check(); mock.level = 60; check()
    s.stats.honor = 5; check()
    ns:Fire("REP", AD, "Argent Dawn", 10); check()
end)

test("the game's menu greys the choices and keeps them grey in a theme font", function()
    local ns = boot(setup(60)); session(ns)
    local menu = mock.installMenu()
    local function entry(text)
        for _, d in ipairs(menu.entries) do if d.text == text then return d end end
    end
    for _, key in ipairs({ "default", "classic" }) do
        ns.Theme:SetTheme(key)
        ns.LiveWindow:OpenMenu(ns.LiveWindow.frame)
        for _, text in ipairs({ "XP", "Honor", "Reputation" }) do
            eq(entry(text).enabled, false); eq(entry(text).frame.fontString.color[1], 0.5)
        end
        for _, text in ipairs({ "Automatic", "Gold", "Big number" }) do eq(entry(text).enabled, nil) end
        menu.close()
    end
    eq(#mock.disallowed, 0)
    MenuUtil = nil
end)

test("the EasyMenu fallback greys them too", function()
    local ns = boot(setup(60)); session(ns); local menu
    EasyMenu = function(m) menu = m end
    ns.LiveWindow:OpenMenu({})
    EasyMenu = nil
    local disabled = {}
    for _, item in ipairs(menu) do
        if item.disabled then eq(item.disabled, 1); disabled[#disabled + 1] = item.text end
    end
    eq(table.concat(disabled, ","), "Big number: XP,Big number: Honor,Big number: Reputation,Big number: Farm value (auction)")
end)

test("the tooltip has honor and reputation cards once earned", function()
    local ns = boot(setup()); local s = session(ns, 5400); mock.honor.quantity = 11900
    s.stats.honor, s.stats.honorKills = 2700, 41
    ns:Fire("REP", SG, "Stormpike Guard", 1125); ns:Fire("REP", 87, "Bloodsail Buccaneers", -25)
    ns.LiveWindow:ShowTooltip(ns.LiveWindow.frame)
    eq(tipCard(ns, "honor"), "Honor | +2,700\n1,800/hr | The only session with honor\n11,900 / 25,000 | Cap in 7h 16m\n"
        .. "Honorable kills | 41 | 27/hr\nKilling blows | 0 | 0/hr")
    eq(tipCard(ns, "rep"), "Stormpike Guard | +1,125\n750/hr | The only session with this rep\nHonored 5,400 / 12,000 | Revered in 8h 48m\n"
        .. "Bloodsail Buccaneers | -25 | -17/hr")
    s.stats.rankPoints = 150; mock.honor.quantity = 25000; ns.LiveWindow:Refresh()
    local tip = tipCard(ns, "honor")
    ok(tip:find("Rank Points | 150 | 100/hr", 1, true), tip); ok(tip:find("25,000 / 25,000 | Cap reached", 1, true), tip)
end)

test("the tooltip stops at six factions", function()
    local ns = boot(setup()); session(ns)
    for i = 1, 9 do ns:Fire("REP", 100 + i, "Faction " .. i, 100 - i) end
    ns.LiveWindow:ShowTooltip(ns.LiveWindow.frame)
    local tip = tipCard(ns, "rep")
    ok(tip:find("Faction 6 ")); ok(not tip:find("Faction 7 ")); ok(tip:find("and 3 more"))
end)

---------------------------------------------------------------------------
-- History
---------------------------------------------------------------------------
local function record(fields)
    local ns = boot(setup()); local s = session(ns, 5400)
    for k, v in pairs(fields or {}) do s.stats[k] = v end
    return ns, s
end
local function open(ns, tab) ns.History:Toggle(); if tab then ns.History:SetTab(tab) end; return ns.History end

test("a battleground's card shows its icon, length and honor per hour", function()
    local ns = boot(setup()); enterBG(); local run = ns.Session:ActiveRun(); run.played = 1440; run.stats.honor = 790
    local s = session(ns, 1440); s.stats.honor = 790 -- the session holds what its runs earned
    ns.Session:StartRun("Farm", "manual"); local H = open(ns, "honor")
    local at = date("%H:%M", run.start)
    eq(listText(H.runs), "Runs in this session | 2\nWarsong Gulch | " .. at .. "  24m | 2k/hr\nFarm | " .. date("%H:%M", ns.Session:ActiveRun().start) .. "  0s | none")
    local banner; for _, path in ipairs(mock.textures) do banner = banner or tostring(path):find("INV_BannerPVP_02") end; ok(banner)
end)

test("the tabs show the session's main rates", function()
    local ns, s = record({ honor = 2970 }); s.stats.gold.loot = 180000; s.stats.xp.kill = 5400
    ns:Fire("REP", 890, "Silverwing Sentinels", 90); s.stats.loot.count = 46
    local H = open(ns); local function tab(k) return plain(H.tabs[k].value:GetText()) end
    eq(tab("xp"), "3.6k/hr"); eq(tab("honor"), "2k/hr"); eq(tab("gold"), "12g/hr"); eq(tab("rep"), "60/hr"); eq(tab("loot"), "31/hr")
    H:SetPerHour(false); eq(tab("xp"), "5.4k"); eq(tab("honor"), "3k"); eq(tab("gold"), "18g"); eq(tab("rep"), "90"); eq(tab("loot"), "46 items")
end)

test("honor and reputation details only when earned", function()
    local ns, s = record(); local H = open(ns)
    for _, k in ipairs({ "honor", "rep" }) do eq(plain(H.tabs[k].value:GetText()), "none") end
    H:SetTab("honor"); eq(listText(H.breakdown), "No honor in this session.")
    H:SetTab("rep"); eq(listText(H.breakdown), "No reputation in this session.")
    s.played = 1440; s.stats.honor, s.stats.honorKills, s.stats.rankPoints = 780, 11, 150; s.stats.gold.loot = 1000
    ns:Fire("REP", 890, "Silverwing Sentinels", 70)
    H:SetTab("honor"); eq(plain(H.record.number:GetText()), "1,950"); eq(plain(H.record.amount:GetText()), "+780 in total")
    eq(listText(H.breakdown), "Player kills\nHonorable kills | 11 | 28/hr\nRank Points | 150 | 375/hr")
    H:SetTab("rep"); eq(listText(H.breakdown), "Factions\nSilverwing Sentinels | +70 | 175/hr")
    H:SetTab("gold"); eq(listText(H.breakdown), "Earned | 10\nLooted | 100% | 10 | 25/hr\nNet | +10")
end)

test("factions scroll when there are too many to fit", function()
    local ns = record(); for i = 1, 30 do ns:Fire("REP", 100 + i, "Faction " .. i, 100 - i) end
    local H = open(ns, "rep"); local t = listText(H.breakdown)
    ok(t:find("^Factions\nFaction 1 ")); ok(t:find("Faction 6 ")); ok(not t:find("Faction 30"))
    for _ = 1, 40 do H.breakdown.frame:GetScript("OnMouseWheel")(H.breakdown.frame, -1) end
    t = listText(H.breakdown); ok(t:find("^Factions\n")); ok(t:find("Faction 30 ")); ok(not t:find("Faction 1 "))
end)

---------------------------------------------------------------------------
-- Share line
---------------------------------------------------------------------------
test("the share line adds honor and the top faction", function()
    local ns, s = record({ honor = 2700, honorKills = 41 }); s.stats.gold.loot = 4500; s.stats.kills = 37
    ns:Fire("REP", SG, "Stormpike Guard", 1125); ns:Fire("REP", BB, "Booty Bay", -25)
    eq(ns.Format.Summary(s), "Taco Sesh: 1h30m, +45s net, 37 kills, 2,700 honor (1.8k/hr, 41 HK), +1,125 Stormpike Guard (750/hr)")
    s.played = 30; eq(ns.Format.Summary(s), "Taco Sesh: 30s, +45s net, 37 kills, 2,700 honor (41 HK), +1,125 Stormpike Guard")
    s.stats.honorKills = 0; ok(ns.Format.Summary(s):find("2,700 honor, +1,125", 1, true))
end)

test("a share line too long for chat drops reputation first", function()
    local ns, s = record({ honor = 2700, honorKills = 41 }); ns:Fire("REP", SG, "Stormpike Guard", 1125)
    local msg = ns.Format.Summary(s, ("x"):rep(170)); ok(#msg <= 255); ok(msg:find("honor")); ok(not msg:find("Stormpike"))
    msg = ns.Format.Summary(s, ("x"):rep(210)); ok(#msg <= 255); ok(not msg:find("honor")); ok(msg:find("kills"))
end)

test("Classic leaves room around both framed bars of a pair", function()
    local ns = alterac(); local LW = ns.LiveWindow
    ns:Fire("REP", SG, "Stormpike Guard", 1125); refresh(ns)
    eq(LW.bar2:IsShown(), true)
    local function y(bar) return bar._points[1][3] end
    local height, y1, y2 = LW.frame._height, y(LW.bar), y(LW.bar2)
    ns.Theme:SetTheme("classic"); refresh(ns)
    -- 6 more above the header, 3 below the divider, 7 at the bottom, and 3 above and below each bar.
    eq(LW.frame._height, height + 16 + 12, "room around each bar")
    eq(y(LW.bar), y1 - 9); eq(y(LW.bar2), y2 - 15)
    ns.Theme:SetTheme("default"); refresh(ns)
    eq(LW.frame._height, height); eq(y(LW.bar), y1); eq(y(LW.bar2), y2)
end)
